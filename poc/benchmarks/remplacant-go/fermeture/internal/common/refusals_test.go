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

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »): Go's decoder skips the line
// breaks, Python's strict one refuses them. Only the length is looked at: four of them pass (known, cadrage-mutations.md).
func TestB64StrictLineBreakRefused(t *testing.T) {
	if b, err := B64Strict("QUJD"); err != nil || string(b) != "ABC" {
		t.Fatalf("%q %v", b, err)
	}
	for _, s := range []string{"QUJD\n", "QU\r\nJD"} {
		if b, err := B64Strict(s); err == nil || err.Error() != "length" {
			t.Errorf("%q: refusal of the length expected, got %q %v", s, b, err)
		}
	}
}
