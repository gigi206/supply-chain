// Sonde du banc différentiel de yamlstrict : lit une liste JSON de textes (fichier en argument) et écrit, pour chacun,
// {"ok": valeur} ou {"refus": raison}, dans l'ordre, en JSON sur la sortie standard.
package main

import (
	"encoding/json"
	"fmt"
	"os"

	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/format/yamlstrict"
	"fermeture/internal/valeur"
)

func main() {
	b, err := os.ReadFile(os.Args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	var textes []string
	if err := json.Unmarshal(b, &textes); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	r := make([]any, 0, len(textes))
	for _, t := range textes {
		o := valeur.NouvelObjet()
		v, err := yamlstrict.Lire(t)
		if err != nil {
			if _, ok := err.(*yamlstrict.Illisible); !ok {
				o.Ajouter("autre", err.Error())
			} else {
				o.Ajouter("refus", err.Error())
			}
		} else {
			o.Ajouter("ok", v)
		}
		r = append(r, o)
	}
	os.Stdout.Write(jsonstrict.Ecrire(r, jsonstrict.Options{}))
}
