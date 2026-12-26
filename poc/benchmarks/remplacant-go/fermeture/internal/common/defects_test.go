package common

import "testing"

// The seventeen defects (cadrage-dix-sept-defauts.md). Go's decoder skips line breaks, Python's (validate=True) refuses them.
func TestBase64LineBreaksRefused(t *testing.T) {
	if b, err := B64Strict("YWJj"); err != nil || string(b) != "abc" {
		t.Fatalf("%q %v", b, err)
	}
	for _, s := range []string{"YWJj\n\n\n\n", "YW\r\n\r\nJj", "\n\n\n\n"} {
		if b, err := B64Strict(s); err == nil {
			t.Errorf("%q read as %q", s, b)
		}
	}
}
