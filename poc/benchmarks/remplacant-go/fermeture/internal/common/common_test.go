package common

import "testing"

// PURLs taken from the PURL function of the oracle (verrous/commun.py), on 2026-12-04.
func TestPurlEqualsOracle(t *testing.T) {
	e, err := NewEntry("npm", "@a/b", "1.0.0+x", "url", Opts{URL: S("https://h/é f?x=1"), Hashes: Digests{{"sha256", "aaaa"}}})
	if err != nil {
		t.Fatal(err)
	}
	if p := Purl(e); p != "pkg:npm/%40a/b@1.0.0%2Bx?download_url=https://h/%C3%A9%20f%3Fx%3D1" {
		t.Fatalf("PURL: %s", p)
	}
	g, _ := NewEntry("golang", "github.com/A/b", "v1.0.0", "git", Opts{Commit: S("cccccccccccccccccccccccccccccccccccccccc"), Repo: S("https://github.com/A/b")})
	if p := Purl(g); p != "pkg:golang/github.com/A/b@v1.0.0?vcs_url=git%2Bhttps://github.com/A/b%40cccccccccccccccccccccccccccccccccccccccc" {
		t.Fatalf("PURL git: %s", p)
	}
}

func TestEntryWithoutDigestGetsReason(t *testing.T) {
	e, _ := NewEntry("npm", "x", "1", "registry", Opts{})
	if Val(e.Pattern) != NoDigest {
		t.Fatalf("pattern: %v", e.Pattern)
	}
	if _, err := NewEntry("npm", "x", 1, "registry", Opts{}); err == nil {
		t.Fatal("a non-text version must be refused")
	}
}

func TestSRI(t *testing.T) {
	h, err := SRI("sha512-" + "A" + "AAAA"[:3] + "=")
	if err == nil {
		t.Fatalf("too-short SRI accepted: %v", h)
	}
	if _, err := SRI("sha1-AAAAAAAAAAAAAAAAAAAAAAAAAAA="); err != nil {
		t.Fatalf("valid sha1 SRI refused: %v", err)
	}
}

func TestMergeKeepsCommonScope(t *testing.T) {
	a, _ := NewEntry("npm", "x", "1", "registry", Opts{Hashes: Digests{{"sha1", "b"}}, Props: []string{"dev"}})
	b, _ := NewEntry("npm", "x", "1", "registry", Opts{Hashes: Digests{{"sha1", "b"}}})
	r := Merge([]Entry{a, b})
	if len(r) != 1 || len(r[0].Props) != 0 {
		t.Fatalf("merge: %+v", r)
	}
}

func TestWithinRefusesParentEscapes(t *testing.T) {
	d := t.TempDir()
	if _, err := Within(d, "../x"); err == nil {
		t.Fatal("path traversal accepted")
	}
	if _, err := Within(d, "/etc"); err == nil {
		t.Fatal("absolute path outside the sources accepted")
	}
	if _, err := Within(d, "a/../b"); err != nil {
		t.Fatalf("inner path refused: %v", err)
	}
}

// TestMergeKeepsBackends: the merge keeps the union of the backends of every copy of an entry (chapter C2).
func TestMergeKeepsBackends(t *testing.T) {
	a, _ := NewEntry("npm", "x", "1.0.0", "registry", Opts{URL: S("https://r/x.tgz"), Hashes: Digests{{"sha512", "aa"}}})
	b, c := a, a
	a.Backends, b.Backends = []string{"pnpm"}, []string{"npm"}
	c.Hashes = Digests{{"sha512", "bb"}}
	c.Backends = []string{"yarn"}
	r := Merge([]Entry{a, b, c})
	if len(r) != 2 || len(r[0].Backends) != 2 || r[0].Backends[0] != "npm" || r[0].Backends[1] != "pnpm" || len(r[1].Backends) != 1 || r[1].Backends[0] != "yarn" {
		t.Fatalf("merge: %+v", r)
	}
	if r := Merge([]Entry{{Type: "npm", Name: "y", Source: "local"}}); r[0].Backends != nil {
		t.Errorf("no backend: %v", r[0].Backends)
	}
}
