// Probe of the bench bench/diff_ini.py: reads each INI file given and writes one JSON line per file,
// {"fichier", "sections": [[name, [[key, value], …]], …], "defaut": [[key, value], …]} or {"fichier", "refus"}.
package main

import (
	"encoding/json"
	"fmt"
	"os"
	"unicode/utf8"

	"closure/internal/format/inistrict"
)

func main() {
	output := json.NewEncoder(os.Stdout)
	for _, f := range os.Args[1:] {
		line := map[string]any{"file": f}
		b, err := os.ReadFile(f)
		switch {
		case err != nil:
			line["refusal"] = err.Error()
		case !utf8.Valid(b):
			line["refusal"] = "invalid UTF-8"
		default:
			c, err := inistrict.Read(string(b))
			if err != nil {
				line["refusal"] = err.Error()
				break
			}
			sections := [][]any{}
			for _, s := range c.Sections() {
				pairs := [][]string{}
				for _, k := range c.Keys(s) {
					v, _ := c.Get(s, k)
					pairs = append(pairs, []string{k, v})
				}
				sections = append(sections, []any{s, pairs})
			}
			fallback := [][]string{}
			for _, k := range c.DefaultKeys() {
				v, _ := c.Get("DEFAULT", k)
				fallback = append(fallback, []string{k, v})
			}
			line["sections"], line["default"] = sections, fallback
		}
		if err := output.Encode(line); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	}
}
