package sbom

import "testing"

func TestIsExpression(t *testing.T) {
	for _, s := range []string{"MIT", "MIT OR Apache-2.0", "(MIT OR Apache-2.0) AND BSD-3-Clause", "Apache-2.0 WITH LLVM-exception",
		"GPL-2.0+", "GPL-3.0-or-later WITH GCC-exception-3.1"} {
		if !IsExpression(s) {
			t.Errorf("%s refused", s)
		}
	}
	for _, s := range []string{"MIT License", "BSD (3 clause)", "LicenseRef-file:LICENSE", "(MIT", "BSD", "GPLv2+", "LGPLv2+",
		"MIT or Apache-2.0", "GPL-2.0-only WITH Not-an-exception", "MIT AND", "MIT)"} {
		if IsExpression(s) {
			t.Errorf("%s accepted", s)
		}
	}
}

func TestMultipleLicensesNeverCombined(t *testing.T) {
	if l := cdxLicenses([]string{"MIT", "Apache-2.0"}); len(l) != 2 {
		t.Fatalf("CycloneDX: %v", l)
	}
	if d, c := spdxLicense([]string{"MIT", "Apache-2.0"}); d != "NOASSERTION" || c == "" {
		t.Fatalf("SPDX: %s %s", d, c)
	}
	if d, _ := spdxLicense([]string{"MIT OR Apache-2.0"}); d != "MIT OR Apache-2.0" {
		t.Fatalf("SPDX expression only: %s", d)
	}
}

func TestLicenseListIntact(t *testing.T) {
	if len(spdxLicenseIDs) != 729 || len(spdxExceptionIDs) != 85 || spdxLicenseIDs["GPL"] || !spdxLicenseIDs["GPL-1.0-or-later"] || !spdxLicenseIDs["ANTLR-PD"] {
		t.Fatalf("list damaged: %d licenses, %d exceptions", len(spdxLicenseIDs), len(spdxExceptionIDs))
	}
}
