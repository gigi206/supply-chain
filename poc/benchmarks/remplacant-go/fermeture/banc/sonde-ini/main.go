// Sonde du banc banc/diff_ini.py : lit chaque fichier INI donné et écrit une ligne JSON par fichier,
// {"fichier", "sections": [[nom, [[clé, valeur], …]], …], "defaut": [[clé, valeur], …]} ou {"fichier", "refus"}.
package main

import (
	"encoding/json"
	"fmt"
	"os"
	"unicode/utf8"

	"fermeture/internal/format/inistrict"
)

func main() {
	sortie := json.NewEncoder(os.Stdout)
	for _, f := range os.Args[1:] {
		ligne := map[string]any{"fichier": f}
		b, err := os.ReadFile(f)
		switch {
		case err != nil:
			ligne["refus"] = err.Error()
		case !utf8.Valid(b):
			ligne["refus"] = "UTF-8 invalide"
		default:
			c, err := inistrict.Lire(string(b))
			if err != nil {
				ligne["refus"] = err.Error()
				break
			}
			sections := [][]any{}
			for _, s := range c.Sections() {
				paires := [][]string{}
				for _, k := range c.Cles(s) {
					v, _ := c.Get(s, k)
					paires = append(paires, []string{k, v})
				}
				sections = append(sections, []any{s, paires})
			}
			defaut := [][]string{}
			for _, k := range c.ClesDefaut() {
				v, _ := c.Get("DEFAULT", k)
				defaut = append(defaut, []string{k, v})
			}
			ligne["sections"], ligne["defaut"] = sections, defaut
		}
		if err := sortie.Encode(ligne); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	}
}
