package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"fermeture/internal/environnement"
	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// env : prépare l'environnement de construction hors réseau dans un dossier de travail neuf, écrit fermeture.env
// (shell) et l'affiche (ou du JSON avec --format json).
func commandeEnv(args []string) int {
	format := "sh"
	var reste []string
	for i := 0; i < len(args); i++ {
		if args[i] == "--format" && i+1 < len(args) {
			format = args[i+1]
			i++
			continue
		}
		reste = append(reste, args[i])
	}
	if len(reste) != 2 || (format != "sh" && format != "json") {
		fmt.Fprintln(os.Stderr, "usage : fermeture env <sortie> <dossier-de-travail> [--format sh|json]")
		return 64
	}
	e, err := environnement.Preparer(reste[0], reste[1])
	if err != nil {
		return refus(err)
	}
	var sh strings.Builder
	for _, v := range e.Variables {
		sh.WriteString("export " + v[0] + "='" + strings.ReplaceAll(v[1], "'", `'\''`) + "'\n")
	}
	for _, n := range e.NonCouverts {
		sh.WriteString("# non couvert : " + n + "\n")
	}
	if err := os.WriteFile(filepath.Join(reste[1], "fermeture.env"), []byte(sh.String()), 0o644); err != nil {
		return refus(err)
	}
	if format == "sh" {
		fmt.Print(sh.String())
		return 0
	}
	o := valeur.NouvelObjet()
	vars := valeur.NouvelObjet()
	for _, v := range e.Variables {
		vars.Poser(v[0], v[1])
	}
	o.Ajouter("variables", vars)
	o.Ajouter("ecrits", liste(e.Ecrits))
	o.Ajouter("non_couverts", liste(e.NonCouverts))
	os.Stdout.Write(jsonstrict.Ecrire(o, jsonstrict.Options{Retrait: 1}))
	fmt.Println()
	return 0
}

func liste(l []string) []any {
	r := make([]any, len(l))
	for i, s := range l {
		r[i] = s
	}
	return r
}

// injecter : réécrit sur place les verrous npm et yarn 1 vers les archives de la fermeture (originaux gardés).
func commandeInjecter(args []string) int {
	if len(args) != 3 {
		fmt.Fprintln(os.Stderr, "usage : fermeture injecter <sortie> <sources> '<paquets>'")
		return 64
	}
	paquets, err := verrous.LirePaquets(args[2])
	if err != nil {
		return refus(err)
	}
	r, err := environnement.Injecter(args[0], args[1], paquets)
	if err != nil {
		return refus(err)
	}
	for _, x := range r {
		fmt.Printf("%s : %d adresses réécrites\n", x.Fichier, x.Remplaces)
	}
	return 0
}
