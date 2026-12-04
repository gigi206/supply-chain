package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"closure/internal/environment"
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// cmdEnv prepares the offline build environment in a new work directory, writes closure.env
// (shell) and prints it (or JSON with --format json).
func cmdEnv(args []string) int {
	format := "sh"
	var rest []string
	for i := 0; i < len(args); i++ {
		if args[i] == "--format" && i+1 < len(args) {
			format = args[i+1]
			i++
			continue
		}
		rest = append(rest, args[i])
	}
	if len(rest) != 2 || (format != "sh" && format != "json") {
		fmt.Fprintln(os.Stderr, "usage : fermeture env <sortie> <dossier-de-travail> [--format sh|json]")
		return 64
	}
	e, err := environment.Prepare(rest[0], rest[1])
	if err != nil {
		return refusals(err)
	}
	var sh strings.Builder
	for _, v := range e.Variables {
		sh.WriteString("export " + v[0] + "='" + strings.ReplaceAll(v[1], "'", `'\''`) + "'\n")
	}
	for _, n := range e.Uncovered {
		sh.WriteString("# non couvert : " + n + "\n")
	}
	if err := os.WriteFile(filepath.Join(rest[1], "fermeture.env"), []byte(sh.String()), 0o644); err != nil {
		return refusals(err)
	}
	if format == "sh" {
		fmt.Print(sh.String())
		return 0
	}
	o := value.NewObject()
	vars := value.NewObject()
	for _, v := range e.Variables {
		vars.Set(v[0], v[1])
	}
	o.Add("variables", vars)
	o.Add("ecrits", value.List(e.Written))
	o.Add("non_couverts", value.List(e.Uncovered))
	os.Stdout.Write(jsonstrict.Marshal(o, jsonstrict.Options{Indent: 1}))
	fmt.Println()
	return 0
}

// cmdInject rewrites in place the npm and yarn 1 lockfiles to the closure's archives (originals kept).
func cmdInject(args []string) int {
	if len(args) != 3 {
		fmt.Fprintln(os.Stderr, "usage : fermeture injecter <sortie> <sources> '<paquets>'")
		return 64
	}
	packages, err := lockfiles.ReadPackages(args[2])
	if err != nil {
		return refusals(err)
	}
	r, err := environment.Inject(args[0], args[1], packages)
	if err != nil {
		return refusals(err)
	}
	for _, x := range r {
		fmt.Printf("%s : %d adresses réécrites\n", x.File, x.Replaced)
	}
	return 0
}
