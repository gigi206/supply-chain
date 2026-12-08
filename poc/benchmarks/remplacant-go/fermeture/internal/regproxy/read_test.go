package regproxy

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// Additif of 08/12/2026 (cadrage-mandataires-identifiants.md): a proxy URL holding credentials never appears in clear in a
// refusal (measured leak, before this test); closure fetch --hermeto-config reads Hermeto's file with tolerance.

func TestForRedactsCredentials(t *testing.T) {
	for _, c := range []struct{ typ, raw string }{
		{"npm", "https://canari-login-7f3a:canari-mdp-91bd@n.example.org/x/"},
		{"cargo", "https://canari-login-7f3a:canari-mdp-91bd@n.example.org/x/"},
		{"gomod", "https://canari-login-7f3a:canari-mdp-91bd@n.example.org/x/"},
		{"gomod", "https://canari-login-7f3a:canari-mdp-91bd@n.example.org/x/,direct"},
		{"pip", "https://canari-login-7f3a@n.example.org/simple/"},
	} {
		_, _, err := For(c.typ, c.raw)
		if err == nil {
			t.Errorf("%s %s: accepted", c.typ, c.raw)
			continue
		}
		if strings.Contains(err.Error(), "canari") {
			t.Errorf("%s: credentials in the refusal: %v", c.typ, err)
		}
		if !strings.Contains(err.Error(), "n.example.org") {
			t.Errorf("%s: the host is no longer named: %v", c.typ, err)
		}
	}
}

func TestReadSettingsTolerant(t *testing.T) {
	f := filepath.Join(t.TempDir(), "config.yaml")
	os.WriteFile(f, []byte(`closure:
  hosts:
  - dl.rockylinux.org
http:
  read_timeout: 30
nope: 1
gomod:
  proxy_url: https://n.example.org/go/
  environment_variables:
    A: b
  unknown_key: x
npm:
  proxy_url: https://n.example.org/npm/
  proxy_login: canari-login-7f3a
  proxy_password: canari-faux-2c5e
`), 0o644)
	t.Setenv("HERMETO_NPM__PROXY_PASSWORD", "canari-mdp-91bd")
	t.Setenv("HERMETO_NOPE__PROXY_URL", "https://n.example.org/nope/")
	var logged []string
	c, err := ReadSettings(f, func(_, format string, a ...any) { logged = append(logged, format) })
	if err != nil {
		t.Fatal(err)
	}
	if c.Proxies["npm"] != "https://n.example.org/npm/" || c.Proxies["gomod"] != "https://n.example.org/go/" ||
		c.Logins["npm"] != "canari-login-7f3a" || c.Secrets["npm"] != "canari-mdp-91bd" {
		t.Errorf("settings: %+v", c)
	}
	l := strings.Join(logged, "\n")
	for _, want := range []string{"closure", "ignored"} {
		if !strings.Contains(l, want) {
			t.Errorf("%q not logged: %s", want, l)
		}
	}
	if strings.Contains(l, "canari") {
		t.Error("credentials in the log")
	}
	// the keys read keep their checks
	os.WriteFile(f, []byte("npm:\n  proxy_url:\n    a: b\n"), 0o644)
	if _, err := ReadSettings(f, quiet); err == nil {
		t.Error("proxy_url of a wrong type accepted")
	}
	// variables only
	c, err = ReadSettings("", quiet)
	if err != nil || c.Secrets["npm"] != "canari-mdp-91bd" || c.Proxies["npm"] != "" {
		t.Errorf("variables only: %+v %v", c, err)
	}
}
