package common

import (
	"encoding/base64"
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »).
func TestSRIRefusals(t *testing.T) {
	mk := func(c byte) string {
		return "sha512-" + base64.StdEncoding.EncodeToString([]byte(strings.Repeat(string(c), 64)))
	}
	if h, err := SRI(mk('a') + " " + mk('a')); err != nil || len(h) != 1 {
		t.Fatalf("same digest twice: %v %v", h, err)
	}
	for v, part := range map[string]string{
		mk('a') + " " + mk('b'): "two different sha512 digests",
		"sha512-AAAAA":          "unreadable SRI digest", // not a base64 length; without this refusal, the hexadecimal size refuses it
	} {
		if h, err := SRI(v); err == nil || !strings.Contains(err.Error(), part) {
			t.Errorf("%s: refusal holding %q expected, got %v %v", v, part, h, err)
		}
	}
}
