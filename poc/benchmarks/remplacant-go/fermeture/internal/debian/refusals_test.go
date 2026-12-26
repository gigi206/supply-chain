package debian

import (
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »).

func TestDuplicateFieldRefused(t *testing.T) {
	ps, err := ParseParagraphs(strings.NewReader("Package: a\nVersion: 1\n\nPackage: b\n"))
	if err != nil || len(ps) != 2 {
		t.Fatalf("one field per paragraph: %v %v", ps, err)
	}
	// deb822 names are case-insensitive
	for _, s := range []string{"SHA256: a\nSHA256: b\n", "Package: a\nSHA256: a\nsha256: b\n"} {
		if _, err := ParseParagraphs(strings.NewReader(s)); err == nil || !strings.Contains(err.Error(), "duplicate field") {
			t.Errorf("%q: duplicate field expected, got %v", s, err)
		}
	}
}

func TestClearsignedWithoutSignatureRefused(t *testing.T) {
	const signed = "-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA512\n\nSuite: stable\n"
	if s, err := ClearsignedText([]byte(signed + "-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n")); err != nil || s != "Suite: stable\n" {
		t.Fatalf("signed text: %q %v", s, err)
	}
	if s, err := ClearsignedText([]byte(signed)); err == nil || !strings.Contains(err.Error(), "no signature block") {
		t.Errorf("no signature block expected, got %q %v", s, err)
	}
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »).

func TestLineWithoutFieldNameRefused(t *testing.T) {
	for _, s := range []string{"Package: a\nno field here\n", "Package: a\n: x\n", "Package: a\nTwo words: x\n"} {
		if ps, err := ParseParagraphs(strings.NewReader(s)); err == nil || !strings.Contains(err.Error(), "no field name") {
			t.Errorf("%q: no field name expected, got %v %v", s, ps, err)
		}
	}
}

// After an architecture qualifier, nothing else reads the restriction.
func TestRelationRestrictionRefused(t *testing.T) {
	if r, err := ParseRelations("perl:any"); err != nil || len(r) != 1 {
		t.Fatalf("%v %v", r, err)
	}
	for _, s := range []string{"perl:any [amd64]", "perl:any <!nocheck>"} {
		if r, err := ParseRelations(s); err == nil || !strings.Contains(err.Error(), "architecture or profile restriction") {
			t.Errorf("%q: restriction expected, got %v %v", s, r, err)
		}
	}
}
