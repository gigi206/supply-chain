// porte : enveloppe de la porte de release. cosign vérifie les signatures, Kyverno juge, porte lit le rapport strictement et range les
// constats d'après des réglages revus. Bibliothèque standard seule.
package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"
)

const usage = `porte juger -kyverno bin -politiques dir -image dépôt@digest -cosign bin -cle f.pub -ca f.crt [-url u -revision r] [-reglages f.json]
porte juger -kyverno bin -politiques dir -entree f.json -image dépôt@digest [-heure RFC3339] [-reglages f.json]
porte juger -kyverno bin -politiques dir -brut f.json [-reglages f.json]
porte juger -kyverno bin -politiques dir -image dépôt@digest -scan f.json [-reglages f.json]      f.json : {digest, statements}, de scan-verifier.sh
  écrit le verdict en JSON ; code 0 : admis, 1 : refus, 3 : panne (refus aussi)
  -a-conclure f.json : l'écrit aussi là, et rend 0 sur un refus (les autres contrôles du Job tournent) ; à conclure ensuite
porte conclure -verdict f.json -image ref          code 0 si ce verdict admet cette image, 1 sinon, 3 s'il est illisible
porte references -brut f.json                      références à vérifier en plus de l'image (fermetures)
porte reglages -politiques dir -reglages f.json    contrôle d'un fichier de réglages, sans juger
`

type Options struct {
	Kyverno, Politiques, Entree, Image, Heure, Reglages, Brut, Cosign, Cle, CA, URL, Revision, AConclure, Verdict, Scan string
}

func main() {
	if len(os.Args) < 2 {
		fmt.Fprint(os.Stderr, usage)
		os.Exit(3)
	}
	var o Options
	fs := flag.NewFlagSet(os.Args[1], flag.ContinueOnError)
	for n, v := range map[string]*string{"kyverno": &o.Kyverno, "politiques": &o.Politiques, "entree": &o.Entree, "image": &o.Image, "heure": &o.Heure, "reglages": &o.Reglages, "brut": &o.Brut,
		"a-conclure": &o.AConclure, "scan": &o.Scan, "verdict": &o.Verdict, "cosign": &o.Cosign, "cle": &o.Cle, "ca": &o.CA, "url": &o.URL, "revision": &o.Revision} {
		fs.StringVar(v, n, "", "")
	}
	if fs.Parse(os.Args[2:]) != nil || fs.NArg() > 0 {
		os.Exit(3)
	}
	switch os.Args[1] {
	case "juger":
		v := juger(o)
		var b bytes.Buffer
		e := json.NewEncoder(&b)
		e.SetEscapeHTML(false)
		if err := e.Encode(v); err != nil {
			os.Exit(3)
		}
		if _, err := os.Stdout.Write(b.Bytes()); err != nil {
			os.Exit(3)
		}
		if o.AConclure != "" {
			if err := deposer(o.AConclure, b.Bytes()); err != nil {
				fmt.Fprintln(os.Stderr, "KO  ", err)
				os.Exit(3)
			}
		}
		switch {
		case v.Verdict == "admis", v.Verdict == "refus" && o.AConclure != "":
		case v.Verdict == "refus":
			os.Exit(1)
		default:
			os.Exit(3)
		}
	case "conclure":
		admis, err := conclure(o.Verdict, o.Image)
		if err != nil {
			fmt.Fprintln(os.Stderr, "KO  ", err)
			os.Exit(3)
		}
		if !admis {
			os.Exit(1)
		}
		fmt.Println("OK   admise")
	case "references":
		l, err := references(o.Brut)
		if err != nil {
			fmt.Fprintln(os.Stderr, "KO  ", err)
			os.Exit(3)
		}
		for _, x := range l {
			fmt.Println(x)
		}
	case "reglages":
		_, l, err := lireCodes(o.Politiques)
		if err == nil {
			_, err = lireReglages(o.Reglages, l)
		}
		if err != nil {
			fmt.Fprintln(os.Stderr, "KO  ", err)
			os.Exit(1)
		}
		fmt.Println("OK   réglages admis")
	default:
		fmt.Fprint(os.Stderr, usage)
		os.Exit(3)
	}
}

// deposer : jamais par-dessus un verdict déjà là.
func deposer(f string, b []byte) error {
	x, err := os.OpenFile(f, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o644)
	if err != nil {
		return err
	}
	_, err = x.Write(b)
	return errors.Join(err, x.Close())
}

// conclure : le verdict déposé admet cette image, sans rien qui le contredise. Seul « admis » conclut.
func conclure(f, image string) (bool, error) {
	b, err := os.ReadFile(f)
	if err != nil {
		return false, err
	}
	var v Verdict
	d := json.NewDecoder(bytes.NewReader(b))
	d.DisallowUnknownFields()
	if err := d.Decode(&v); err != nil {
		return false, err
	}
	if _, err := d.Token(); err != io.EOF {
		return false, errors.New("verdict : texte après la valeur JSON")
	}
	if image == "" || v.Image != image {
		return false, fmt.Errorf("verdict d'une autre image : %.120q", v.Image)
	}
	if v.Verdict == "admis" && (len(v.Violations) > 0 || len(v.NonJugees) > 0 || v.Motif != "" || len(v.Succes) == 0) {
		return false, errors.New("verdict admis qui se contredit")
	}
	return v.Verdict == "admis", nil
}

func references(brut string) ([]string, error) {
	b, err := os.ReadFile(brut)
	if err != nil {
		return nil, err
	}
	r, err := lireBrut(b)
	if err != nil {
		return nil, err
	}
	return r.References()
}

// entreeDe : le fichier d'entrée de Kyverno, d'après l'une des quatre sources. Une seule horloge : celle du jugement.
func (o *Options) entreeDe(dossier string, v *Verdict) (fichier string, err error) {
	deposerEntree := func(e any) (string, error) {
		b, err := json.Marshal(e)
		if err != nil {
			return "", err
		}
		f := filepath.Join(dossier, "entree.json")
		return f, os.WriteFile(f, b, 0o600)
	}
	ecrire := func(r *Brut) (string, error) {
		e, err := r.construire()
		if err != nil {
			return "", err
		}
		return deposerEntree(e)
	}
	switch {
	case o.Cosign+o.Cle+o.CA != "":
		if o.Cosign == "" || o.Cle == "" || o.CA == "" || o.Entree+o.Brut+o.Scan+o.Heure != "" {
			return "", errors.New("-cosign, -cle et -ca vont ensemble, et fixent l'entrée et l'heure")
		}
		c, err := nouvelleCollecte(o.Cosign, o.Cle, o.CA, dossier)
		if err != nil {
			return "", err
		}
		source := map[string]map[string]string{}
		if o.URL+o.Revision != "" {
			source["git"] = map[string]string{"url": o.URL, "revision": o.Revision}
		}
		o.Heure = v.Heure.Format(time.RFC3339)
		r, vues, notes, err := c.collecter(context.Background(), o.Image, source, o.Heure)
		if err != nil {
			return "", err
		}
		v.Attestations, v.Alertes = vues, append(v.Alertes, notes...)
		return ecrire(r)
	case o.Brut != "":
		if o.Entree+o.Scan+o.Image+o.Heure+o.URL+o.Revision != "" {
			return "", errors.New("-brut fixe l'entrée, l'image, la source et l'heure")
		}
		b, err := os.ReadFile(o.Brut)
		if err != nil {
			return "", err
		}
		r, err := lireBrut(b)
		if err != nil {
			return "", err
		}
		o.Image, o.Heure = r.Appelant.Image, r.Horloge
		return ecrire(r)
	case o.Scan != "":
		if o.Entree+o.Heure+o.URL+o.Revision != "" {
			return "", errors.New("-scan fixe l'entrée et l'heure")
		}
		b, err := os.ReadFile(o.Scan)
		if err != nil {
			return "", err
		}
		o.Heure = v.Heure.Format(time.RFC3339)
		e, err := lireScan(b, o.Image, o.Heure)
		if err != nil {
			return "", err
		}
		return deposerEntree(e)
	}
	return o.Entree, nil
}

func juger(o Options) *Verdict {
	v := &Verdict{Image: o.Image, Heure: time.Now().UTC().Truncate(time.Second), Attestations: []Attestee{}, Alertes: []string{}}
	panne := func(err error) *Verdict {
		v.Image, v.Verdict, v.Motif = o.Image, "panne", err.Error()
		return v
	}
	d, err := os.MkdirTemp("", "porte")
	if err != nil {
		return panne(err)
	}
	defer os.RemoveAll(d)
	codes, l, err := lireCodes(o.Politiques)
	if err != nil {
		return panne(err)
	}
	r, err := lireReglages(o.Reglages, l)
	if err != nil {
		return panne(err)
	}
	// Ce qui a jugé : lu avant le jugement, des fichiers mêmes
	for f, x := range map[string]*string{o.Kyverno: &v.Juge.Kyverno, o.Cosign: &v.Juge.Cosign, o.Reglages: &v.Juge.Reglages} {
		if f != "" {
			if *x, err = empreinte(f); err != nil {
				return panne(err)
			}
		}
	}
	if v.Juge.Politiques, err = empreintePolitiques(o.Politiques, codes); err != nil {
		return panne(err)
	}
	entree, err := o.entreeDe(d, v)
	if err != nil {
		return panne(err)
	}
	if o.Heure != "" {
		if v.Heure, err = time.Parse(time.RFC3339, o.Heure); err != nil {
			return panne(err)
		}
	}
	if err := contrat(entree, o.Image, o.Heure); err != nil {
		return panne(err)
	}
	t, err := kyverno(context.Background(), o.Kyverno, o.Politiques, entree, codes)
	if err != nil {
		return panne(err)
	}
	w := r.Classer(l, t, o.Image, v.Heure)
	w.Juge, w.Attestations, w.Alertes = v.Juge, v.Attestations, append(v.Alertes, w.Alertes...)
	return w
}

func empreinte(f string) (string, error) {
	x, err := os.Open(f)
	if err != nil {
		return "", err
	}
	defer x.Close()
	h := sha256.New()
	if _, err := io.Copy(h, x); err != nil {
		return "", err
	}
	return fmt.Sprintf("sha256:%x", h.Sum(nil)), nil
}

// empreintePolitiques : codes.json et chaque politique attendue, par nom ; un fichier en trop n'est pas lu.
func empreintePolitiques(dossier string, codes map[string]Regle) (string, error) {
	noms := []string{"codes.json"}
	for n := range codes {
		noms = append(noms, n+".yaml")
	}
	sort.Strings(noms)
	h := sha256.New()
	for _, n := range noms {
		e, err := empreinte(filepath.Join(dossier, n))
		if err != nil {
			return "", err
		}
		fmt.Fprintf(h, "%s  %s\n", e, n)
	}
	return fmt.Sprintf("sha256:%x", h.Sum(nil)), nil
}

// contrat : l'entrée parle bien de l'image jugée, à l'heure donnée. Sans lui, une exception bornée à une image s'appliquerait au
// verdict d'une autre.
func contrat(entree, image, heure string) error {
	b, err := os.ReadFile(entree)
	if err != nil {
		return err
	}
	var e struct {
		Appelant struct {
			Digest string `json:"digest"`
		} `json:"appelant"`
		Horloge string `json:"horloge"`
	}
	if err := json.Unmarshal(b, &e); err != nil {
		return fmt.Errorf("entrée : %w", err)
	}
	depot, digest, _ := strings.Cut(image, "@")
	if !reDepot.MatchString(depot) || !reDigest.MatchString(digest) || "sha256:"+e.Appelant.Digest != digest {
		return errors.New("entrée : digest différent de l'image jugée, ou image sans digest")
	}
	if heure != "" && e.Horloge != heure {
		return errors.New("entrée : horloge différente de l'heure du jugement")
	}
	return nil
}
