package jsonstrict

import (
	"strings"
	"testing"
)

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »): a document cut inside its list.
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
