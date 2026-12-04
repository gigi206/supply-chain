package common

import "testing"

// PURLs taken from commun.purl of the oracle, on 2026-12-04.
func TestPurlEqualsOracle(t *testing.T) {
	e, err := NewEntry("npm", "@a/b", "1.0.0+x", "url", Opts{URL: S("https://h/é f?x=1"), Hashes: Digests{{"sha256", "aaaa"}}})
	if err != nil {
		t.Fatal(err)
	}
	if p := Purl(e); p != "pkg:npm/%40a/b@1.0.0%2Bx?download_url=https://h/%C3%A9%20f%3Fx%3D1" {
		t.Fatalf("PURL : %s", p)
	}
	g, _ := NewEntry("golang", "github.com/A/b", "v1.0.0", "git", Opts{Commit: S("cccccccccccccccccccccccccccccccccccccccc"), Repo: S("https://github.com/A/b")})
	if p := Purl(g); p != "pkg:golang/github.com/A/b@v1.0.0?vcs_url=git%2Bhttps://github.com/A/b%40cccccccccccccccccccccccccccccccccccccccc" {
		t.Fatalf("PURL git : %s", p)
	}
}

func TestEntryWithoutDigestGetsReason(t *testing.T) {
	e, _ := NewEntry("npm", "x", "1", "registre", Opts{})
	if Val(e.Pattern) != NoDigest {
		t.Fatalf("motif : %v", e.Pattern)
	}
	if _, err := NewEntry("npm", "x", 1, "registre", Opts{}); err == nil {
		t.Fatal("une version non textuelle doit être refusée")
	}
}

func TestSRI(t *testing.T) {
	h, err := SRI("sha512-" + "A" + "AAAA"[:3] + "=")
	if err == nil {
		t.Fatalf("SRI trop courte acceptée : %v", h)
	}
	if _, err := SRI("sha1-AAAAAAAAAAAAAAAAAAAAAAAAAAA="); err != nil {
		t.Fatalf("SRI sha1 juste refusée : %v", err)
	}
}

func TestMergeKeepsCommonScope(t *testing.T) {
	a, _ := NewEntry("npm", "x", "1", "registre", Opts{Hashes: Digests{{"sha1", "b"}}, Props: []string{"dev"}})
	b, _ := NewEntry("npm", "x", "1", "registre", Opts{Hashes: Digests{{"sha1", "b"}}})
	r := Merge([]Entry{a, b})
	if len(r) != 1 || len(r[0].Props) != 0 {
		t.Fatalf("fusion : %+v", r)
	}
}

func TestWithinRefusesParentEscapes(t *testing.T) {
	d := t.TempDir()
	if _, err := Within(d, "../x"); err == nil {
		t.Fatal("remontée acceptée")
	}
	if _, err := Within(d, "/etc"); err == nil {
		t.Fatal("chemin absolu hors des sources accepté")
	}
	if _, err := Within(d, "a/../b"); err != nil {
		t.Fatalf("chemin intérieur refusé : %v", err)
	}
}
