package main

import (
	"fmt"
	"os"
	"sort"
	"strconv"
	"time"

	"fermeture/internal/fermeture"
	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/reseau"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// options extrait --complement f, --reglage f et --roues d'une liste d'arguments.
type options struct {
	complement, reglage, cache string
	roues                      bool
	reste                      []string
}

func lireOptions(args []string) (options, error) {
	var o options
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--roues":
			o.roues = true
		case "--complement", "--reglage", "--cache":
			if i+1 >= len(args) {
				return o, fmt.Errorf("%s sans fichier", args[i])
			}
			switch args[i] {
			case "--complement":
				o.complement = args[i+1]
			case "--reglage":
				o.reglage = args[i+1]
			default:
				o.cache = args[i+1]
			}
			i++
		default:
			o.reste = append(o.reste, args[i])
		}
	}
	return o, nil
}

// dateSPDX : SOURCE_DATE_EPOCH quand il est donné (constructions reproductibles), sinon l'horloge.
func dateSPDX() time.Time {
	if s := os.Getenv("SOURCE_DATE_EPOCH"); s != "" {
		if n, err := strconv.ParseInt(s, 10, 64); err == nil {
			return time.Unix(n, 0).UTC()
		}
	}
	return time.Now().UTC()
}

func refus(err error) int {
	fmt.Fprintln(os.Stderr, "REFUS :", err)
	return 1
}

// fermer : télécharge et contrôle la fermeture, écrit les SBOM et fermeture.json. Code 2 s'il reste des refus.
func commandeFermer(args []string) int {
	o, err := lireOptions(args)
	if err != nil || len(o.reste) != 3 {
		fmt.Fprintln(os.Stderr, "usage : fermeture fermer <sources> <sortie> '<paquets>' [--complement f.json] [--reglage f.json] [--roues] [--cache dossier]")
		return 64
	}
	src, sortie := o.reste[0], o.reste[1]
	paquets, err := verrous.LirePaquets(o.reste[2])
	if err != nil {
		return refus(err)
	}
	opts := fermeture.Options{Roues: o.roues, Date: dateSPDX()}
	if o.complement != "" {
		if opts.Complement, err = fermeture.LireComplement(o.complement); err != nil {
			return refus(err)
		}
	}
	if o.reglage != "" {
		if opts.Reglage, err = fermeture.LireReglage(o.reglage, src); err != nil {
			return refus(err)
		}
	}
	opts.Net = telechargeur(opts.Reglage.Hotes, o.cache)
	r, err := fermeture.Fermer(src, sortie, paquets, opts)
	if err != nil {
		return refus(err)
	}
	octets := 0
	for _, x := range r.F.Fichiers {
		octets += x.Taille
	}
	fmt.Printf("%d fichiers, %d octets, %d composants, %d arêtes, %d refusés\n", len(r.F.Fichiers), octets, len(r.Modele.Composants), len(r.Modele.Liens), len(r.F.Refus))
	rs := append([]fermeture.RefusPurl(nil), r.F.Refus...)
	sort.Slice(rs, func(i, j int) bool { return rs[i].Purl+rs[i].Raison < rs[j].Purl+rs[j].Raison })
	for i, x := range rs {
		if i == 20 {
			break
		}
		fmt.Println("REFUS", x.Purl, x.Raison)
	}
	if len(r.F.Refus) > 0 {
		return 2
	}
	return 0
}

// telechargeur : client limité aux hôtes revus, précédé du cache en lecture seule s'il est donné.
func telechargeur(hotes []string, cache string) reseau.Telechargeur {
	c := reseau.Nouveau(hotes)
	if cache == "" {
		return c
	}
	return reseau.AvecCache{Telechargeur: c, Dossier: cache}
}

// proposer : complément à relire, sur la sortie standard (confiance au premier relevé du registre).
func commandeProposer(args []string) int {
	o, err := lireOptions(args)
	if err != nil || len(o.reste) != 2 {
		fmt.Fprintln(os.Stderr, "usage : fermeture proposer <sources> '<paquets>' [--cache dossier]")
		return 64
	}
	paquets, err := verrous.LirePaquets(o.reste[1])
	if err != nil {
		return refus(err)
	}
	p, err := fermeture.Proposer(o.reste[0], paquets, telechargeur(nil, o.cache))
	if err != nil {
		return refus(err)
	}
	sortie := valeur.NouvelObjet()
	for _, k := range p.Cles {
		h := valeur.NouvelObjet()
		for _, x := range p.Valeur[k] {
			h.Poser(x.Alg, x.Hex)
		}
		sortie.Ajouter(k, h)
	}
	os.Stdout.Write(jsonstrict.Ecrire(sortie, jsonstrict.Options{Retrait: 1, TrierCle: true}))
	fmt.Println()
	fmt.Fprintf(os.Stderr, "%d proposées, %d sans registre\n", len(p.Cles), len(p.Refus))
	for i, x := range p.Refus {
		if i == 10 {
			break
		}
		fmt.Fprintln(os.Stderr, x.Purl, ":", x.Raison)
	}
	return 0
}

// deballer : à la construction, dépôts nus servis depuis la fermeture ; écrit le chemin du réglage git.
func commandeDeballer(args []string) int {
	if len(args) != 2 {
		fmt.Fprintln(os.Stderr, "usage : fermeture deballer <sortie> <dossier>")
		return 64
	}
	p, err := fermeture.Deballer(args[0], args[1])
	if err != nil {
		return refus(err)
	}
	fmt.Println(p)
	return 0
}
