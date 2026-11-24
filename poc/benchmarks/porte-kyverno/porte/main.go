// porte : enveloppe de la porte de release. cosign vérifie les signatures (à venir, jalon 3), Kyverno juge, porte lit le rapport
// strictement et range les constats d'après des réglages revus. Bibliothèque standard seule.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"os"
	"strings"
	"time"
)

const usage = `porte juger -kyverno bin -politiques dir -entree f.json -image dépôt@digest [-heure RFC3339] [-reglages f.json]
  écrit le verdict en JSON ; code 0 : admis, 1 : refus, 3 : panne (refus aussi)
porte reglages -politiques dir -reglages f.json    contrôle d'un fichier de réglages, sans juger
`

func main() {
	if len(os.Args) < 2 {
		fmt.Fprint(os.Stderr, usage)
		os.Exit(3)
	}
	fs := flag.NewFlagSet(os.Args[1], flag.ExitOnError)
	bin, dir, entree, image := fs.String("kyverno", "", ""), fs.String("politiques", "", ""), fs.String("entree", "", ""), fs.String("image", "", "")
	heure, reg := fs.String("heure", "", ""), fs.String("reglages", "", "")
	fs.Parse(os.Args[2:])
	switch os.Args[1] {
	case "juger":
		v := juger(*bin, *dir, *entree, *image, *heure, *reg)
		e := json.NewEncoder(os.Stdout)
		e.SetEscapeHTML(false)
		if err := e.Encode(v); err != nil {
			os.Exit(3)
		}
		switch v.Verdict {
		case "admis":
		case "refus":
			os.Exit(1)
		default:
			os.Exit(3)
		}
	case "reglages":
		_, l, err := lireCodes(*dir)
		if err == nil {
			_, err = lireReglages(*reg, l)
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

func juger(bin, dir, entree, image, heure, reg string) *Verdict {
	h := time.Now().UTC()
	panne := func(err error) *Verdict {
		return &Verdict{Image: image, Heure: h, Verdict: "panne", Motif: err.Error()}
	}
	if heure != "" {
		var err error
		if h, err = time.Parse(time.RFC3339, heure); err != nil {
			return panne(err)
		}
	}
	codes, l, err := lireCodes(dir)
	if err != nil {
		return panne(err)
	}
	r, err := lireReglages(reg, l)
	if err != nil {
		return panne(err)
	}
	if err := contrat(entree, image, heure); err != nil {
		return panne(err)
	}
	t, err := kyverno(context.Background(), bin, dir, entree, codes)
	if err != nil {
		return panne(err)
	}
	return r.Classer(l, t, image, h)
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
