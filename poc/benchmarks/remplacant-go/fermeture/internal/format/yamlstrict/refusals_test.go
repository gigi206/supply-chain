package yamlstrict

import (
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): a key twice in a flow mapping.
func TestFlowMappingDuplicateKeyRefused(t *testing.T) {
	if _, err := Read("a: {b: c, d: e}\n"); err != nil {
		t.Fatal(err)
	}
	for _, s := range []string{"a: {b: c, b: d}\n", "a: {b: c, \"b\": d}\n"} {
		if v, err := Read(s); err == nil || !strings.Contains(err.Error(), "duplicate key 'b'") {
			t.Errorf("%q: duplicate key expected, got %v %v", s, v, err)
		}
	}
}

// Refusals never reached until then (cadrage-mutations.md, « 100 refus jamais atteints des lecteurs de formats »). The oracle's
// reader (verrous/yaml_strict.py) refuses the same texts, for the same reasons.
func TestFlowAndBlockRefusals(t *testing.T) {
	for _, s := range []string{"a: {b: c}\n", "a: {b: \"c\", d: e}\n", "a: [\"b\", \"c\"]\n", "a: |\n  x\n\n  y\n", "a: |\n  l1\n    l2\n"} {
		if _, err := Read(s); err != nil {
			t.Errorf("%q: %v", s, err)
		}
	}
	for _, c := range [][2]string{
		{"a: {b:c}\n", "line 1: flow mapping: '{b:c}'"},
		{"a: {b: \"c\" d: e}\n", "line 1: flow mapping: '{b: \"c\" d: e}'"},
		{"a: [\"b\" \"c\"]\n", "line 1: flow sequence: '[\"b\" \"c\"]'"},
		{"a: |\n  x\n  \n  y\n", "block scalar: whitespace-only line"},
		{"a: |\n    l1\n  l2\n", "block scalar: indentation"},
		{"a: |\n  x\ty\n", "block scalar: tab"},
		{"a: |\n  x", "block scalar: end of file without a newline"},
	} {
		if v, err := Read(c[0]); err == nil || err.Error() != c[1] {
			t.Errorf("%q: %q expected, got %v %v", c[0], c[1], v, err)
		}
	}
}
