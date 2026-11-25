package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"regexp"
	"sort"
	"strings"
	"time"
)

// Brut : ce que cosign a vérifié pour l'image jugée et pour ses fermetures, plus ce que l'appelant demande. Les énoncés sont ceux des
// enveloppes signées, sans retouche ; tout le reste vient de l'appelant, pas du registre.
type Brut struct {
	Appelant struct {
		Image  string                       `json:"image"`
		Source map[string]map[string]string `json:"source"`
	} `json:"appelant"`
	Horloge    string                       `json:"horloge"`
	Signatures []string                     `json:"signatures"`
	Enonces    []json.RawMessage            `json:"enonces"`
	Fermetures map[string][]json.RawMessage `json:"fermetures"`
}

type provenance struct {
	Enonce any   `json:"enonce"`
	Taches []any `json:"taches"`
}

type entree struct {
	Appelant struct {
		Digest string                       `json:"digest"`
		Depot  string                       `json:"depot"`
		Source map[string]map[string]string `json:"source"`
	} `json:"appelant"`
	Horloge     string                  `json:"horloge"`
	Signatures  []string                `json:"signatures"`
	Provenances []provenance            `json:"provenances"`
	Fermetures  map[string][]provenance `json:"fermetures"`
}

// lireUn : une seule valeur JSON, nombres gardés tels quels, rien après.
func lireUn(b []byte, v any) error {
	d := json.NewDecoder(bytes.NewReader(b))
	d.UseNumber()
	if err := d.Decode(v); err != nil {
		return err
	}
	if _, err := d.Token(); err != io.EOF {
		return errors.New("texte après la valeur JSON")
	}
	return nil
}

func objet(v any, cles ...string) any {
	for _, c := range cles {
		m, ok := v.(map[string]any)
		if !ok {
			return nil
		}
		v = m[c]
	}
	return v
}

// porteSujet : l'énoncé parle du digest attendu (cosign ne le vérifie pas, voir attestations). Un écart est une panne, pas un énoncé à
// ignorer.
func porteSujet(enonce any, digest string) bool {
	l, _ := objet(enonce, "subject").([]any)
	for _, s := range l {
		if x, ok := objet(s, "digest", "sha256").(string); ok && "sha256:"+x == digest {
			return true
		}
	}
	return false
}

// lireProvenance : l'énoncé, et les TaskRuns décodés de ses entrées pipelineTask. Un contenu illisible est une panne : l'ignorer
// retirerait une tâche du jugement.
func lireProvenance(b json.RawMessage, digest string) (provenance, error) {
	p := provenance{Taches: []any{}}
	if err := lireUn(b, &p.Enonce); err != nil {
		return p, fmt.Errorf("énoncé : %w", err)
	}
	if !porteSujet(p.Enonce, digest) {
		return p, fmt.Errorf("énoncé sans le sujet %.19s", digest)
	}
	deps, _ := objet(p.Enonce, "predicate", "buildDefinition", "resolvedDependencies").([]any)
	for _, d := range deps {
		m, ok := d.(map[string]any)
		if c, a := m["content"]; !ok || !a || m["name"] != "pipelineTask" {
			continue
		} else {
			t, _ := c.(string) // autre chose qu'un texte : vide, donc illisible
			x, err := base64.StdEncoding.DecodeString(t)
			if err != nil {
				return p, fmt.Errorf("contenu pipelineTask : %w", err)
			}
			var v any
			if err := lireUn(x, &v); err != nil {
				return p, fmt.Errorf("contenu pipelineTask : %w", err)
			}
			p.Taches = append(p.Taches, v)
		}
	}
	return p, nil
}

// lireScan : ce que scan-verifier.sh écrit ({digest, statements}), et rien d'autre. Une clé en double est une panne : le scan est jugé
// sur sa seule lecture, où la dernière valeur effacerait les autres.
func lireScan(b []byte, image, horloge string) (any, error) {
	var x any
	if err := lireUn(b, &x); err != nil {
		return nil, fmt.Errorf("scan : %w", err)
	}
	d := json.NewDecoder(bytes.NewReader(b))
	if err := sansDoublon(d); err != nil {
		return nil, fmt.Errorf("scan : %w", err)
	}
	m, _ := x.(map[string]any)
	digest, _ := m["digest"].(string)
	enonces, ok := m["statements"].([]any)
	if _, g, _ := strings.Cut(image, "@"); !ok || len(m) != 2 || "sha256:"+digest != g {
		return nil, errors.New("scan : {digest, statements} attendu, digest de l'image jugée")
	}
	return map[string]any{"appelant": map[string]any{"digest": digest}, "horloge": horloge, "statements": enonces}, nil
}

// sansDoublon : aucune clé en double, dans aucun objet de la valeur que le décodeur va lire (déjà reconnue pour du JSON).
func sansDoublon(d *json.Decoder) error {
	t, err := d.Token()
	if err != nil {
		return err
	}
	g, ok := t.(json.Delim)
	if !ok {
		return nil
	}
	vues := map[any]bool{}
	for d.More() {
		if g == '{' {
			k, err := d.Token()
			if err != nil {
				return err
			}
			if vues[k] {
				return fmt.Errorf("clé en double : %.80q", k)
			}
			vues[k] = true
		}
		if err := sansDoublon(d); err != nil {
			return err
		}
	}
	_, err = d.Token()
	return err
}

func lireBrut(b []byte) (*Brut, error) {
	var r Brut
	d := json.NewDecoder(bytes.NewReader(b))
	d.DisallowUnknownFields()
	if err := d.Decode(&r); err != nil {
		return nil, fmt.Errorf("entrée brute : %w", err)
	}
	if _, err := d.Token(); err != io.EOF {
		return nil, errors.New("entrée brute : texte après la valeur JSON")
	}
	return &r, nil
}

// construire : l'entrée de Kyverno.
func (r *Brut) construire() (*entree, error) {
	depot, digest, _ := strings.Cut(r.Appelant.Image, "@")
	if !reDepot.MatchString(depot) || !reDigest.MatchString(digest) {
		return nil, errors.New("image sans digest, ou référence illisible")
	}
	if _, err := time.Parse(time.RFC3339, r.Horloge); err != nil {
		return nil, fmt.Errorf("horloge : %w", err)
	}
	for k, v := range r.Appelant.Source {
		if k != "git" || len(v) != 2 || v["url"] == "" || v["revision"] == "" {
			return nil, errors.New("source attendue : git, url et revision, ou rien")
		}
	}
	e := &entree{Horloge: r.Horloge, Signatures: append([]string{}, r.Signatures...), Provenances: []provenance{}, Fermetures: map[string][]provenance{}}
	e.Appelant.Digest, e.Appelant.Depot, e.Appelant.Source = strings.TrimPrefix(digest, "sha256:"), depot, r.Appelant.Source
	if e.Appelant.Source == nil {
		e.Appelant.Source = map[string]map[string]string{}
	}
	for _, b := range r.Enonces {
		p, err := lireProvenance(b, digest)
		if err != nil {
			return nil, err
		}
		e.Provenances = append(e.Provenances, p)
	}
	for ref, l := range r.Fermetures {
		_, g, _ := strings.Cut(ref, "@")
		if !reDigest.MatchString(g) {
			return nil, fmt.Errorf("fermeture sans digest : %.80q", ref)
		}
		e.Fermetures[ref] = []provenance{}
		for _, b := range l {
			p, err := lireProvenance(b, g)
			if err != nil {
				return nil, fmt.Errorf("fermeture : %w", err)
			}
			e.Fermetures[ref] = append(e.Fermetures[ref], p)
		}
	}
	return e, nil
}

// Référence d'une fermeture : comme la règle la lit (URI oci://, digest sha256). Seule une forme qu'un registre accepte est demandée.
var reURI = regexp.MustCompile(`\Aoci://([a-z0-9.-]+(?::[0-9]+)?(?:/[a-z0-9]+(?:[._-]+[a-z0-9]+)*)+)\z`)

// References : ce que l'enveloppe doit vérifier en plus de l'image, sans juger. Toute valeur {uri, digest} d'un résultat de tâche, dans
// tous les énoncés ; la règle exige ensuite celles dont elle a besoin, et refuse s'il en manque.
func (r *Brut) References() ([]string, error) {
	_, digest, _ := strings.Cut(r.Appelant.Image, "@")
	vues := map[string]bool{}
	for _, b := range r.Enonces {
		p, err := lireProvenance(b, digest)
		if err != nil {
			return nil, err
		}
		for _, t := range p.Taches {
			l, _ := objet(t, "status", "results").([]any)
			for _, x := range l {
				u, _ := objet(x, "value", "uri").(string)
				g, _ := objet(x, "value", "digest").(string)
				if m := reURI.FindStringSubmatch(u); m != nil && reDigest.MatchString(g) {
					vues[m[1]+"@"+g] = true
				}
			}
		}
	}
	l := []string{}
	for x := range vues {
		l = append(l, x)
	}
	sort.Strings(l)
	return l, nil
}
