package yamlstrict

import (
	"testing"

	"fermeture/internal/format/jsonstrict"
)

// Attendus relevés sur verrous/yaml_strict.py (oracle gelé) le 2026-12-04 ; le banc différentiel
// (banc/diff_yaml.py) couvre le corpus et ses altérations.
func TestLire(t *testing.T) {
	cas := []struct{ texte, valeur, refus string }{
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
	for _, c := range cas {
		v, err := Lire(c.texte)
		if c.refus != "" {
			if err == nil || err.Error() != c.refus {
				t.Errorf("%q : refus attendu %q, reçu %v", c.texte, c.refus, err)
			}
			continue
		}
		if err != nil {
			t.Errorf("%q : refus inattendu %v", c.texte, err)
			continue
		}
		if g := string(jsonstrict.Ecrire(v, jsonstrict.Options{})); g != c.valeur {
			t.Errorf("%q : attendu %s, reçu %s", c.texte, c.valeur, g)
		}
	}
}
