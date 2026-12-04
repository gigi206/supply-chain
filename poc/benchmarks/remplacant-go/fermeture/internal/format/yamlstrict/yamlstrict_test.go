package yamlstrict

import (
	"testing"

	"closure/internal/format/jsonstrict"
)

// Expected values taken from verrous/yaml_strict.py (frozen oracle) on 2026-12-04; the differential bench
// (banc/diff_yaml.py) covers the corpus and its alterations.
func TestRead(t *testing.T) {
	cases := []struct{ text, value, refusals string }{
		{"---\na: 1\n", `{"a": "1"}`, ""},
		{"--- a: b\n", "", "ligne 1 : marqueur de document"},
		{"a: b\na: c\n", "", "ligne 2 : clé en double ou fusion 'a'"},
		{"a: &x b\n", "", "ligne 1 : construction non prévue : '&x b'"},
		{"a: >\n  x\n", "", "ligne 1 : construction non prévue : '>'"},
		{"<<: x\n", "", "ligne 1 : clé en double ou fusion '<<'"},
		{"a:\n  - b\n  - c: d\n    e: f\n", `{"a": ["b", {"c": "d", "e": "f"}]}`, ""},
		{"x@1.0.0, x@^1:\n  version: 1.10\n", `{"x@1.0.0, x@^1": {"version": "1.10"}}`, ""},
		{"a: \"\\u00e9\"\n", `{"a": "é"}`, ""},
		{"a: |\n  l1\n  l2\n", `{"a": "l1\nl2\n"}`, ""},
		{"a:\tb\n", `{"a": "b"}`, ""},
		{"\ta: b\n", "", "ligne 1 : tabulation"},
		{"a: [b, {c: d}]\n", `{"a": ["b", {"c": "d"}]}`, ""},
		{"", "null", ""},
	}
	for _, c := range cases {
		v, err := Read(c.text)
		if c.refusals != "" {
			if err == nil || err.Error() != c.refusals {
				t.Errorf("%q : refus attendu %q, reçu %v", c.text, c.refusals, err)
			}
			continue
		}
		if err != nil {
			t.Errorf("%q : refus inattendu %v", c.text, err)
			continue
		}
		if g := string(jsonstrict.Marshal(v, jsonstrict.Options{})); g != c.value {
			t.Errorf("%q : attendu %s, reçu %s", c.text, c.value, g)
		}
	}
}
