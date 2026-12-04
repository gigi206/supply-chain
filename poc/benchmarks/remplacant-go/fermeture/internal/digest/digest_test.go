package digest

import (
	"testing"

	"closure/internal/common"
)

func TestH1ModEqualsOracle(t *testing.T) {
	if h := H1Mod([]byte("module example\n")); h != "pQJVuflT/n6/3txQgy0qZqUbwhfdn4ejbooUmeHLdj0=" {
		t.Fatalf("h1: %s", h)
	}
}

func TestVerifyRequiresStrongDigest(t *testing.T) {
	b := []byte("x")
	s, _ := Hex("sha1", b)
	if _, err := Verify(b, common.Digests{{Alg: "sha1", Hex: s}}); err == nil {
		t.Fatal("sha1 alone accepted")
	}
	if _, err := Verify(b, common.Digests{{Alg: "sha256", Hex: SHA256(b)}}); err != nil {
		t.Fatal(err)
	}
	if _, err := Verify([]byte("y"), common.Digests{{Alg: "sha256", Hex: SHA256(b)}}); err == nil {
		t.Fatal("tampered file accepted")
	}
}
