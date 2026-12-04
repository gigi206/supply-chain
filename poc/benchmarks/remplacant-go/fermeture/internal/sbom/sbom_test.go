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
