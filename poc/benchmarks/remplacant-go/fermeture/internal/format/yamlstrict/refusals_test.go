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
