package jsonstrict

import (
	"strings"
	"testing"
)

// A document cut inside its list. Two refusals stop it, the one of the closing bracket and the one of what follows the document: the
// test holds that one of them does, not which (cadrage-mutations.md, « Les 39 refus atteints sans effet »).
func TestCutListRefused(t *testing.T) {
	if _, err := Unmarshal([]byte("[1, 2]")); err != nil {
		t.Fatal(err)
	}
	for _, s := range []string{"[", "[1", "[1, 2"} {
		if v, err := Unmarshal([]byte(s)); err == nil || !strings.HasPrefix(err.Error(), "unreadable JSON: ") {
			t.Errorf("%q: refusal expected, got %v %v", s, v, err)
		}
	}
}

// Refusal never reached until then (cadrage-mutations.md, « 100 refus jamais atteints des lecteurs de formats »): Go's decoder replaces
// the bytes that are not UTF-8, it does not refuse them.
func TestInvalidUTF8Refused(t *testing.T) {
	if v, err := Unmarshal([]byte("\"\u00e9\"")); err != nil || v != "\u00e9" {
		t.Fatalf("%v %v", v, err)
	}
	if v, err := Unmarshal([]byte("\"\xe9\"")); err == nil || err.Error() != "unreadable JSON: invalid UTF-8" {
		t.Errorf("invalid UTF-8 expected, got %q %v", v, err)
	}
}
