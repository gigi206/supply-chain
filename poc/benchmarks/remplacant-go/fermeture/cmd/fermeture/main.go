// Commande fermeture : remplaçant de Hermeto. Récupère hors réseau les dépendances d'un projet d'après ses verrous,
// contrôle chaque fichier contre le verrou, écrit les SBOM (CycloneDX 1.6, SPDX 2.3) avec arêtes, portée et licences
// déclarées, et prépare l'environnement de construction hors réseau.
//
// Sous-commandes :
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
	commandes := map[string]func([]string) int{
		"lire":     commandeLire,
		"fermer":   commandeFermer,
		"proposer": commandeProposer,
		"deballer": commandeDeballer,
		"env":      commandeEnv,
		"injecter": commandeInjecter,
	}
	c, ok := commandes[os.Args[1]]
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
