package main

import (
	"errors"
	"fmt"
	"os"

	"fermeture/internal/commun"
	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// lire : lecture seule des verrous, sans réseau ; écrit pour chaque paquet ses entrées (forme de l'oracle) et ses
// arêtes, ou son refus. Sert au banc différentiel face à verrous.LECTEURS de fermer.py.
func commandeLire(args []string) int {
	if len(args) != 2 {
		fmt.Fprintln(os.Stderr, "usage : fermeture lire <sources> '<[{\"type\": …, \"path\": …}]>'")
		return 64
	}
	paquets, err := verrous.LirePaquets(args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, "REFUS :", err)
		return 1
	}
	sortie := []any{}
	for _, p := range paquets {
		o := valeur.NouvelObjet()
		o.Ajouter("type", p.Type)
		o.Ajouter("path", p.Chemin)
		l, err := verrous.Lecteurs[p.Type](args[0], p.Chemin, p.Options)
		if err != nil {
			var r *commun.Refus
			if !errors.As(err, &r) {
				o.Ajouter("genre", "illisible")
			} else {
				o.Ajouter("genre", "refus")
			}
			o.Ajouter("refus", err.Error())
		} else {
			es := []any{}
			for _, e := range l.Entrees {
				es = append(es, verrous.EntreeJSON(e))
			}
			o.Ajouter("entrees", es)
			as := []any{}
			for _, a := range l.Aretes {
				as = append(as, []any{noeudTexte(a.De), noeudTexte(a.Vers), a.Portee})
			}
			o.Ajouter("aretes", as)
		}
		sortie = append(sortie, o)
	}
	os.Stdout.Write(jsonstrict.Ecrire(sortie, jsonstrict.Options{Retrait: 1}))
	fmt.Println()
	return 0
}

func noeudTexte(n verrous.Noeud) string {
	if n.Racine {
		return "racine"
	}
	return n.Type + ":" + n.Nom + "@" + n.Version
}
