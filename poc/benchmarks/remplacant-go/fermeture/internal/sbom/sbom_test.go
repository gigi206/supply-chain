package sbom

import "testing"

func TestIsExpression(t *testing.T) {
	for _, s := range []string{"MIT", "MIT OR Apache-2.0", "(MIT OR Apache-2.0) AND BSD-3-Clause", "Apache-2.0 WITH LLVM-exception"} {
		if !IsExpression(s) {
			t.Errorf("%s refusée", s)
		}
	}
	for _, s := range []string{"MIT License", "BSD (3 clause)", "LicenseRef-fichier:LICENSE", "(MIT"} {
		if IsExpression(s) {
			t.Errorf("%s acceptée", s)
		}
	}
}

func TestMultipleLicensesNeverCombined(t *testing.T) {
	if l := cdxLicenses([]string{"MIT", "Apache-2.0"}); len(l) != 2 {
		t.Fatalf("CycloneDX : %v", l)
	}
	if d, c := spdxLicense([]string{"MIT", "Apache-2.0"}); d != "NOASSERTION" || c == "" {
		t.Fatalf("SPDX : %s %s", d, c)
	}
	if d, _ := spdxLicense([]string{"MIT OR Apache-2.0"}); d != "MIT OR Apache-2.0" {
		t.Fatalf("SPDX expression seule : %s", d)
	}
}
