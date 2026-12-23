package main

import (
	"runtime/debug"
	"testing"
)

// TestNoOldDefaults: the go line of go.mod decides the GODEBUG defaults embedded in the binary. An old line keeps old ones even
// under a recent compiler (go 1.24 under Go 1.27.3: tlssha1=1, tlssecpmlkem=0). None may be embedded.
func TestNoOldDefaults(t *testing.T) {
	b, ok := debug.ReadBuildInfo()
	if !ok {
		t.Fatal("no build information")
	}
	for _, s := range b.Settings {
		if s.Key == "DefaultGODEBUG" && s.Value != "" {
			t.Errorf("old defaults embedded: %s", s.Value)
		}
	}
}
