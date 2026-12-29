// Fausse base de sommes signée, pour la répétition de telecharger.sh : une seule ligne h1, une clé jetable créée au démarrage.
// Le paquet sumdb est celui livré dans Go (cmd/vendor), copié par la répétition. Usage : sommes <adresse> <module> <version> <h1> <fichier de la clé>
package main

import (
	"crypto/rand"
	"fmt"
	"net/http"
	"os"

	"sommes/sumdb"
	"sommes/sumdb/note"
)

func main() {
	skey, vkey, err := note.GenerateKey(rand.Reader, "sommes.test")
	if err != nil {
		panic(err)
	}
	if err := os.WriteFile(os.Args[5], []byte(vkey), 0o600); err != nil {
		panic(err)
	}
	s := sumdb.NewTestServer(skey, func(path, vers string) ([]byte, error) {
		if path != os.Args[2] || vers != os.Args[3] {
			return nil, fmt.Errorf("module inconnu : %s@%s", path, vers)
		}
		return []byte(fmt.Sprintf("%s %s %s\n%s %s/go.mod %s\n", path, vers, os.Args[4], path, vers, os.Args[4])), nil
	})
	panic(http.ListenAndServe(os.Args[1], sumdb.NewServer(s)))
}
