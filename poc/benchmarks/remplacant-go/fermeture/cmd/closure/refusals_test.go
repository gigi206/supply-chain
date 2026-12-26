package main

import (
	"strings"
	"testing"
)

// Refusal never reached until then (cadrage-mutations.md, « 79 refus jamais atteints essayables sans outil ni réseau »).
func TestOptionWithoutFileRefused(t *testing.T) {
	for _, k := range []string{"--supplement", "--settings", "--cache", "--hermeto-config"} {
		if o, err := readOptions([]string{"src", k, "f"}); err != nil || o.supplement+o.settings+o.cache+o.hermetoConfig != "f" || len(o.rest) != 1 {
			t.Fatalf("%s: %+v %v", k, o, err)
		}
		if _, err := readOptions([]string{"src", k}); err == nil || !strings.Contains(err.Error(), k+" without a file") {
			t.Errorf("%s: refusal expected, got %v", k, err)
		}
	}
}
