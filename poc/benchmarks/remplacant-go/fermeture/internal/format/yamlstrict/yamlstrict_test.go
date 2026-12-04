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
		{"--- a: b\n", "", "line 1: document marker"},
		{"a: b\na: c\n", "", "line 2: duplicate key or merge 'a'"},
		{"a: &x b\n", "", "line 1: unexpected construct: '&x b'"},
		{"a: >\n  x\n", "", "line 1: unexpected construct: '>'"},
		{"<<: x\n", "", "line 1: duplicate key or merge '<<'"},
		{"a:\n  - b\n  - c: d\n    e: f\n", `{"a": ["b", {"c": "d", "e": "f"}]}`, ""},
		{"x@1.0.0, x@^1:\n  version: 1.10\n", `{"x@1.0.0, x@^1": {"version": "1.10"}}`, ""},
		{"a: \"\\u00e9\"\n", `{"a": "é"}`, ""},
		{"a: |\n  l1\n  l2\n", `{"a": "l1\nl2\n"}`, ""},
		{"a:\tb\n", `{"a": "b"}`, ""},
		{"\ta: b\n", "", "line 1: tab"},
		{"a: [b, {c: d}]\n", `{"a": ["b", {"c": "d"}]}`, ""},
		{"", "null", ""},
	}
	for _, c := range cases {
		v, err := Read(c.text)
		if c.refusals != "" {
			if err == nil || err.Error() != c.refusals {
				t.Errorf("%q: refusal expected %q, got %v", c.text, c.refusals, err)
			}
			continue
		}
		if err != nil {
			t.Errorf("%q: unexpected refusal %v", c.text, err)
			continue
		}
		if g := string(jsonstrict.Marshal(v, jsonstrict.Options{})); g != c.value {
			t.Errorf("%q: expected %s, got %s", c.text, c.value, g)
		}
	}
}
