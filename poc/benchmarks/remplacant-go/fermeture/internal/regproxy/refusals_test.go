package regproxy

import (
	"os"
	"path/filepath"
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

// Refusals never reached until then (cadrage-mutations.md, « 79 refus jamais atteints essayables sans outil ni réseau »): a setting
// written in the wrong form is refused, not read as absent (the closure would then be fetched without the proxy).
func TestFileSettingsRefused(t *testing.T) {
	npm := func(k string, v any) *value.Object { return value.Of("npm", value.Of(k, v)) }
	for _, d := range []*value.Object{npm("proxy_url", "https://n.example.org/npm/"), value.Of("goproxy_url", "https://n.example.org/go/"), value.Of("npm", nil)} {
		if _, err := ReadFile(d, "f", nil, nil); err != nil {
			t.Fatal(err)
		}
	}
	for part, d := range map[string]*value.Object{
		"goproxy_url: string expected": value.Of("goproxy_url", []any{"https://n.example.org/go/"}),
		"npm must be a mapping":        value.Of("npm", "https://n.example.org/npm/"),
		"npm: unexpected key proxyurl": npm("proxyurl", "https://n.example.org/npm/"),
	} {
		if c, err := ReadFile(d, "f", nil, nil); err == nil || !strings.Contains(err.Error(), part) || kind(err) != Invalid {
			t.Errorf("%s expected, got %v %v", part, c.Proxies, err)
		}
	}
}

// closure fetch --hermeto-config: a file that cannot be read is refused, not taken as empty.
func TestHermetoConfigUnreadableRefused(t *testing.T) {
	dir := t.TempDir()
	for _, c := range []struct{ name, text, part string }{
		{"sound", "npm:\n  proxy_url: https://n.example.org/npm/\n", ""},
		{"yaml", "npm: [\n", "--hermeto-config: "},
		{"list", "- npm\n", "--hermeto-config: mapping expected"},
		{"missing", "", "--hermeto-config: "},
	} {
		f := filepath.Join(dir, c.name)
		if c.text != "" {
			if err := os.WriteFile(f, []byte(c.text), 0o644); err != nil {
				t.Fatal(err)
			}
		}
		r, err := ReadSettings(f, quiet)
		if c.part == "" {
			if err != nil || r.Proxies["npm"] == "" {
				t.Fatalf("%v %v", r.Proxies, err)
			}
			continue
		}
		if err == nil || !strings.Contains(err.Error(), c.part) || kind(err) != Invalid {
			t.Errorf("%s: %q expected, got %v %v", c.name, c.part, r.Proxies, err)
		}
	}
}
