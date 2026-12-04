// Sonde du banc banc/diff_toml.py : lit chaque fichier TOML donné et écrit une ligne JSON par fichier,
// {"fichier", "valeur"} ou {"fichier", "refus"}, sous une forme étiquetée que le banc compare à tomllib.
//
// Étiquettes : objet {"$o": [[clé, valeur], …]} (ordre du fichier), entier {"$i": décimal}, flottant {"$f": texte},
// date {"$d": forme isoformat() de Python : « T » entre date et heure, Z écrit +00:00, fraction sur 6 chiffres
// (tronquée au-delà, omise si nulle), « -00:00 » écrit +00:00}.
package main

import (
	"encoding/json"
	"fmt"
	"os"
	"regexp"
	"strconv"
	"strings"
	"unicode/utf8"

	"fermeture/internal/format/tomlstrict"
	"fermeture/internal/valeur"
)

func main() {
	sortie := json.NewEncoder(os.Stdout)
	for _, f := range os.Args[1:] {
		b, err := os.ReadFile(f)
		ligne := map[string]any{"fichier": f}
		switch {
		case err != nil:
			ligne["refus"] = err.Error()
		case !utf8.Valid(b):
			ligne["refus"] = "UTF-8 invalide"
		default:
			v, err := tomlstrict.Lire(string(b))
			if err != nil {
				ligne["refus"] = err.Error()
			} else {
				ligne["valeur"] = etiqueter(v)
			}
		}
		if err := sortie.Encode(ligne); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	}
}

func etiqueter(v any) any {
	switch x := v.(type) {
	case *valeur.Objet:
		paires := [][]any{}
		for _, k := range x.Cles() {
			paires = append(paires, []any{k, etiqueter(x.Get(k))})
		}
		return map[string]any{"$o": paires}
	case []any:
		r := make([]any, len(x))
		for i, e := range x {
			r[i] = etiqueter(e)
		}
		return r
	case valeur.Nombre:
		if x.Flottant {
			return map[string]any{"$f": x.Texte}
		}
		return map[string]any{"$i": x.Texte}
	case valeur.Date:
		return map[string]any{"$d": iso(x.Texte)}
	}
	return v
}

var (
	reDate  = regexp.MustCompile(`^(\d{4}-\d{2}-\d{2})(?:[Tt ](\d{2}:\d{2}:\d{2})(?:\.(\d+))?([Zz]|[+-]\d{2}:\d{2})?)?$`)
	reHeure = regexp.MustCompile(`^(\d{2}:\d{2}:\d{2})(?:\.(\d+))?$`)
)

func fraction(f string) string {
	if f == "" {
		return ""
	}
	if len(f) > 6 {
		f = f[:6]
	}
	f += strings.Repeat("0", 6-len(f))
	if n, _ := strconv.Atoi(f); n == 0 {
		return ""
	}
	return "." + f
}

func iso(t string) string {
	if m := reHeure.FindStringSubmatch(t); m != nil {
		return m[1] + fraction(m[2])
	}
	m := reDate.FindStringSubmatch(t)
	if m == nil {
		return "?" + t
	}
	if m[2] == "" {
		return m[1]
	}
	r := m[1] + "T" + m[2] + fraction(m[3])
	switch {
	case m[4] == "":
	case m[4] == "Z" || m[4] == "z" || m[4] == "-00:00" || m[4] == "+00:00":
		r += "+00:00"
	default:
		r += m[4]
	}
	return r
}
