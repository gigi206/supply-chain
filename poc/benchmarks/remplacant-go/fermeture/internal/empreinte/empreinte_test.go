package empreinte

import (
	"testing"

	"fermeture/internal/commun"
)

func TestH1ModEgalOracle(t *testing.T) {
	if h := H1Mod([]byte("module exemple\n")); h != "FDShBfaHl2CFZLaQfB+/YEDdxdIINSwq6y9U2xEUI60=" {
		t.Fatalf("h1 : %s", h)
	}
}

func TestVerifierExigeUneEmpreinteForte(t *testing.T) {
	b := []byte("x")
	s, _ := Hex("sha1", b)
	if _, err := Verifier(b, commun.Empreintes{{Alg: "sha1", Hex: s}}); err == nil {
		t.Fatal("sha1 seul accepté")
	}
	if _, err := Verifier(b, commun.Empreintes{{Alg: "sha256", Hex: SHA256(b)}}); err != nil {
		t.Fatal(err)
	}
	if _, err := Verifier([]byte("y"), commun.Empreintes{{Alg: "sha256", Hex: SHA256(b)}}); err == nil {
		t.Fatal("fichier altéré accepté")
	}
}
