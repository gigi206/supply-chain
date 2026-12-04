package sbom

import "testing"

func TestEstExpression(t *testing.T) {
	for _, s := range []string{"MIT", "MIT OR Apache-2.0", "(MIT OR Apache-2.0) AND BSD-3-Clause", "Apache-2.0 WITH LLVM-exception"} {
		if !EstExpression(s) {
			t.Errorf("%s refusée", s)
		}
	}
	for _, s := range []string{"MIT License", "BSD (3 clause)", "LicenseRef-fichier:LICENSE", "(MIT"} {
		if EstExpression(s) {
			t.Errorf("%s acceptée", s)
		}
	}
}

func TestLicencesMultiplesJamaisCombinees(t *testing.T) {
	if l := licencesCDX([]string{"MIT", "Apache-2.0"}); len(l) != 2 {
		t.Fatalf("CycloneDX : %v", l)
	}
	if d, c := licenceSPDX([]string{"MIT", "Apache-2.0"}); d != "NOASSERTION" || c == "" {
		t.Fatalf("SPDX : %s %s", d, c)
	}
	if d, _ := licenceSPDX([]string{"MIT OR Apache-2.0"}); d != "MIT OR Apache-2.0" {
		t.Fatalf("SPDX expression seule : %s", d)
	}
}
