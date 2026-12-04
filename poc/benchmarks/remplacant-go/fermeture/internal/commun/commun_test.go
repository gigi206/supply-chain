package commun

import "testing"

// PURL relevées sur commun.purl de l'oracle, le 2026-12-04.
func TestPurlEgalOracle(t *testing.T) {
	e, err := NouvelleEntree("npm", "@a/b", "1.0.0+x", "url", Opts{URL: S("https://h/é f?x=1"), Hashes: Empreintes{{"sha256", "aaaa"}}})
	if err != nil {
		t.Fatal(err)
	}
	if p := Purl(e); p != "pkg:npm/%40a/b@1.0.0%2Bx?download_url=https://h/%C3%A9%20f%3Fx%3D1" {
		t.Fatalf("PURL : %s", p)
	}
	g, _ := NouvelleEntree("golang", "github.com/A/b", "v1.0.0", "git", Opts{Commit: S("cccccccccccccccccccccccccccccccccccccccc"), Depot: S("https://github.com/A/b")})
	if p := Purl(g); p != "pkg:golang/github.com/A/b@v1.0.0?vcs_url=git%2Bhttps://github.com/A/b%40cccccccccccccccccccccccccccccccccccccccc" {
		t.Fatalf("PURL git : %s", p)
	}
}

func TestEntreeSansEmpreintePrendUnMotif(t *testing.T) {
	e, _ := NouvelleEntree("npm", "x", "1", "registre", Opts{})
	if Val(e.Motif) != SansEmpreinte {
		t.Fatalf("motif : %v", e.Motif)
	}
	if _, err := NouvelleEntree("npm", "x", 1, "registre", Opts{}); err == nil {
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

func TestFusionGardeLaPorteeCommune(t *testing.T) {
	a, _ := NouvelleEntree("npm", "x", "1", "registre", Opts{Hashes: Empreintes{{"sha1", "b"}}, Props: []string{"dev"}})
	b, _ := NouvelleEntree("npm", "x", "1", "registre", Opts{Hashes: Empreintes{{"sha1", "b"}}})
	r := Fusion([]Entree{a, b})
	if len(r) != 1 || len(r[0].Props) != 0 {
		t.Fatalf("fusion : %+v", r)
	}
}

func TestDansRefuseLesRemontees(t *testing.T) {
	d := t.TempDir()
	if _, err := Dans(d, "../x"); err == nil {
		t.Fatal("remontée acceptée")
	}
	if _, err := Dans(d, "/etc"); err == nil {
		t.Fatal("chemin absolu hors des sources accepté")
	}
	if _, err := Dans(d, "a/../b"); err != nil {
		t.Fatalf("chemin intérieur refusé : %v", err)
	}
}
