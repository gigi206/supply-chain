// Command closure is the replacement for Hermeto. It fetches a project's dependencies offline according to its lockfiles,
// checks each file against the lockfile, writes the SBOMs (CycloneDX 1.6, SPDX 2.3) with edges, scope and declared
// licenses, and prepares the offline build environment.
//
// Subcommands (the usage text below is still French):
//
//	fermeture fermer <sources> <sortie> '<paquets>' [--complement f.json] [--reglage f.json] [--roues] [--cache dossier]
//	fermeture proposer <sources> '<paquets>' [--cache dossier]
//	fermeture deballer <sortie> <dossier>
//	fermeture env <sortie> <dossier-de-travail> [--format sh|json]
//	fermeture injecter <sortie> <sources> '<paquets>'
//	fermeture lire <sources> '<paquets>'
package main

import (
	"fmt"
	"os"
)

func main() {
	if len(os.Args) < 2 {
		usage()
		os.Exit(64)
	}
	commands := map[string]func([]string) int{
		"lire":     cmdRead,
		"fermer":   cmdFetch,
		"proposer": cmdPropose,
		"deballer": cmdUnpack,
		"env":      cmdEnv,
		"injecter": cmdInject,
	}
	c, ok := commands[os.Args[1]]
	if !ok {
		usage()
		os.Exit(64)
	}
	os.Exit(c(os.Args[2:]))
}

func usage() {
	fmt.Fprintln(os.Stderr, `usage :
  fermeture fermer <sources> <sortie> '<paquets>' [--complement f.json] [--reglage f.json] [--roues] [--cache dossier]
  fermeture proposer <sources> '<paquets>' [--cache dossier]
  fermeture deballer <sortie> <dossier>
  fermeture env <sortie> <dossier-de-travail> [--format sh|json]
  fermeture injecter <sortie> <sources> '<paquets>'
  fermeture lire <sources> '<paquets>'`)
}
