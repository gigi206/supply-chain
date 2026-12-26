package regproxy

import (
	"strings"
	"testing"

	"closure/internal/value"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): the names of the variables are case-insensitive, so one
// setting may be given twice; two values are refused, whichever the environment lists last. No value appears in the refusal.
func TestVariableGivenTwice(t *testing.T) {
	const twice = "given twice with different values"
	t.Setenv("HERMETO_NPM__PROXY_URL", "https://n.example.org/npm/")
	t.Setenv("hermeto_npm__proxy_url", "https://n.example.org/npm/")
	t.Setenv("HERMETO_NPM__PROXY_LOGIN", "canari-login-7f3a")
	t.Setenv("hermeto_npm__proxy_login", "canari-login-7f3a")
	if r, _, err := EnvironProxies(); err != nil || r["npm"] != "https://n.example.org/npm/" {
		t.Fatalf("same URL twice: %v %v", r, err)
	}
	if l, _, err := EnvironCredentials(); err != nil || l["npm"] != "canari-login-7f3a" {
		t.Fatalf("same login twice: %v", err)
	}
	t.Setenv("hermeto_npm__proxy_url", "https://n.example.org/other/")
	if r, _, err := EnvironProxies(); err == nil || !strings.Contains(err.Error(), twice) {
		t.Errorf("two URLs: %v %v", r, err)
	}
	t.Setenv("hermeto_npm__proxy_login", "canari-faux-2c5e")
	if _, _, err := EnvironCredentials(); err == nil || !strings.Contains(err.Error(), twice) || strings.Contains(err.Error(), "canari") {
		t.Errorf("two logins: %v", err)
	}
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »): an unknown section, even empty.
func TestUnknownSectionRefused(t *testing.T) {
	if _, err := ReadFile(value.Of("npm", value.NewObject()), "f", nil, nil); err != nil {
		t.Fatal(err)
	}
	for _, x := range []any{nil, value.NewObject()} {
		if _, err := ReadFile(value.Of("nmp", x), "f", nil, nil); err == nil || !strings.Contains(err.Error(), "unexpected key nmp") {
			t.Errorf("%v: unexpected key expected, got %v", x, err)
		}
	}
}
