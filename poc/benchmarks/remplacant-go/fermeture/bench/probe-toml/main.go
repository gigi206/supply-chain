// Probe of the bench bench/diff_toml.py: reads each TOML file given and writes one JSON line per file,
// {"fichier", "valeur"} or {"fichier", "refus"}, in a tagged form that the bench compares with tomllib.
//
// Tags: object {"$o": [[key, value], …]} (file order), integer {"$i": decimal}, float {"$f": text},
// date {"$d": Python isoformat() form: "T" between date and time, Z written +00:00, fraction on 6 digits
// (truncated beyond, omitted if zero), "-00:00" written +00:00}.
package main

import (
	"encoding/json"
	"fmt"
	"os"
	"regexp"
	"strconv"
	"strings"
	"unicode/utf8"

	"closure/internal/format/tomlstrict"
	"closure/internal/value"
)

func main() {
	output := json.NewEncoder(os.Stdout)
	for _, f := range os.Args[1:] {
		b, err := os.ReadFile(f)
		line := map[string]any{"file": f}
		switch {
		case err != nil:
			line["refusal"] = err.Error()
		case !utf8.Valid(b):
			line["refusal"] = "invalid UTF-8"
		default:
			v, err := tomlstrict.Read(string(b))
			if err != nil {
				line["refusal"] = err.Error()
			} else {
				line["value"] = label(v)
			}
		}
		if err := output.Encode(line); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	}
}

func label(v any) any {
	switch x := v.(type) {
	case *value.Object:
		pairs := [][]any{}
		for _, k := range x.Keys() {
			pairs = append(pairs, []any{k, label(x.Get(k))})
		}
		return map[string]any{"$o": pairs}
	case []any:
		r := make([]any, len(x))
		for i, e := range x {
			r[i] = label(e)
		}
		return r
	case value.Number:
		if x.Float {
			return map[string]any{"$f": x.Text}
		}
		return map[string]any{"$i": x.Text}
	case value.Date:
		return map[string]any{"$d": iso(x.Text)}
	}
	return v
}

var (
	reDate = regexp.MustCompile(`^(\d{4}-\d{2}-\d{2})(?:[Tt ](\d{2}:\d{2}:\d{2})(?:\.(\d+))?([Zz]|[+-]\d{2}:\d{2})?)?$`)
	reTime = regexp.MustCompile(`^(\d{2}:\d{2}:\d{2})(?:\.(\d+))?$`)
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
	if m := reTime.FindStringSubmatch(t); m != nil {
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
