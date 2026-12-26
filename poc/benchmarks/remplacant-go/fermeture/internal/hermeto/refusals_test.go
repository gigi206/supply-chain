package hermeto

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/lockfiles"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): one address given by the supplements of two packages.
func TestSupplementsDisagree(t *testing.T) {
	src := t.TempDir()
	put := func(dir, sha string) {
		d := filepath.Join(src, dir)
		if err := os.MkdirAll(d, 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(d, SupplementName), []byte(`{"https://h.example/x.tgz": {"sha256": "`+strings.Repeat(sha, 64)+`"}}`), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	ps := []lockfiles.Package{{Type: "npm", Path: "a"}, {Type: "npm", Path: "b"}}
	put("a", "a")
	put("b", "a")
	if r, used, err := supplements(src, ps); err != nil || len(r) != 1 || len(used) != 2 {
		t.Fatalf("same digest twice: %v %v %v", r, used, err)
	}
	put("b", "b")
	if r, _, err := supplements(src, ps); code(err) != codeInvalid || !strings.Contains(err.Error(), "different digests by two supplements") {
		t.Errorf("two digests: %v %v", r, err)
	}
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »): a path that goes up, though it stays
// inside the sources.
func TestInputPathGoingUpRefused(t *testing.T) {
	src := t.TempDir()
	for _, d := range []string{"a", "b"} {
		if err := os.MkdirAll(filepath.Join(src, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := ParseInput(`{"type": "npm", "path": "b"}`, src); err != nil {
		t.Fatal(err)
	}
	if r, err := ParseInput(`{"type": "npm", "path": "a/../b"}`, src); code(err) != codeInvalid || !strings.Contains(err.Error(), "path must be relative") {
		t.Errorf("a/../b: %v %v", r, err)
	}
}
