package regproxy

import (
	"encoding/base64"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/closure"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// Chapter « mandataires » (cadrage-mandataires-identifiants.md, 2.1): the credentials of every type of proxy, written before
// the code. Canaries only.

const login, pass = "canari-login-7f3a", "canari-mdp-91bd"

var basic = base64.StdEncoding.EncodeToString([]byte(login + ":" + pass))

// source has a yarn 2+ project in "berry" and a yarn 1 project in "y1"; the other types need no file.
func source(t *testing.T) string {
	d := t.TempDir()
	for dir, lock := range map[string]string{"berry": "__metadata:\n  version: 8\n", "y1": "# yarn lockfile v1\n"} {
		os.MkdirAll(filepath.Join(d, dir), 0o755)
		os.WriteFile(filepath.Join(d, dir, "yarn.lock"), []byte(lock), 0o644)
		os.WriteFile(filepath.Join(d, dir, "package.json"), []byte("{}"), 0o644)
	}
	return d
}

func pkgs(types ...string) []lockfiles.Package {
	var r []lockfiles.Package
	for _, x := range types {
		p := lockfiles.Package{Type: x, Path: "."}
		switch x {
		case "yarn":
			p.Path = "berry"
		case "yarn1":
			p.Type, p.Path = "yarn", "y1"
		}
		r = append(r, p)
	}
	return r
}

func creds(px map[string]string, types ...string) Creds {
	c := NewCreds()
	for k, v := range px {
		c.Proxies[k] = v
	}
	for _, x := range types {
		c.Logins[x], c.Secrets[x] = login, pass
	}
	return c
}

var quiet = func(string, string, ...any) {}

func kind(err error) Kind {
	if e, ok := err.(*Error); ok {
		return e.Kind
	}
	if err != nil {
		return -1
	}
	return 0
}

func TestCredentials(t *testing.T) {
	src := source(t)
	all := map[string]string{"npm": "https://n.example.org/npm/", "pnpm": "https://n.example.org/npm/", "yarn": "https://n.example.org/npm/",
		"gomod": "https://n.example.org/go/", "bundler": "https://n.example.org/gems/", "pip": "https://n.example.org/pypi/simple/",
		"cargo": "https://n.example.org/cargo/"}
	// every type of the request keeps its credentials; pip keeps cargo's (its crates go through the cargo proxy)
	for _, c := range []struct {
		req  []string
		has  []string
		none []string
	}{
		{[]string{"npm"}, []string{"npm"}, []string{"gomod", "pip"}},
		{[]string{"gomod"}, []string{"gomod"}, []string{"npm"}},
		{[]string{"yarn"}, []string{"yarn"}, []string{"npm"}},
		{[]string{"pip"}, []string{"pip", "cargo"}, []string{"bundler"}},
		{[]string{"bundler", "pnpm"}, []string{"bundler", "pnpm"}, []string{"npm"}},
		{[]string{"cargo"}, []string{"cargo"}, []string{"pip"}},
		{[]string{"yarn1"}, nil, []string{"yarn"}},
	} {
		var logged []string
		a, err := Credentials(pkgs(c.req...), src, creds(all, "npm", "pnpm", "yarn", "gomod", "bundler", "pip", "cargo"),
			func(_, f string, x ...any) { logged = append(logged, f) })
		if err != nil {
			t.Errorf("%v: %v", c.req, err)
			continue
		}
		for _, x := range c.has {
			if a[x].Basic != basic || a[x].Login != login || a[x].Password != pass {
				t.Errorf("%v: %s: %+v", c.req, x, a[x])
			}
		}
		for _, x := range c.none {
			if _, ok := a[x]; ok {
				t.Errorf("%v: %s kept", c.req, x)
			}
		}
		if strings.Contains(strings.Join(logged, "\n"), "canari") {
			t.Errorf("%v: credentials in the log", c.req)
		}
	}
	for name, c := range map[string]struct {
		req  []string
		c    Creds
		kind Kind
	}{
		"login without password": {[]string{"npm"}, Creds{Proxies: all, Logins: map[string]string{"npm": login}, Secrets: map[string]string{}}, Invalid},
		"password without login": {[]string{"npm"}, Creds{Proxies: all, Logins: map[string]string{}, Secrets: map[string]string{"npm": pass}}, Invalid},
		"no proxy URL":           {[]string{"npm"}, creds(nil, "npm"), Invalid},
		"colon in the login":     {[]string{"npm"}, Creds{Proxies: all, Logins: map[string]string{"npm": "a:b"}, Secrets: map[string]string{"npm": pass}}, Invalid},
		"colon, type not requested": {[]string{"npm"}, Creds{Proxies: all, Logins: map[string]string{"gomod": "a:b"},
			Secrets: map[string]string{"gomod": pass}}, Invalid},
		"gomod, canonical GOPROXY": {[]string{"gomod"}, creds(map[string]string{"gomod": "https://proxy.golang.org,direct"}, "gomod"), Invalid},
		"gomod, blank in the password": {[]string{"gomod"}, Creds{Proxies: all, Logins: map[string]string{"gomod": login},
			Secrets: map[string]string{"gomod": "canari mdp"}}, Invalid},
		"npm and pnpm, one host, other credentials": {[]string{"npm", "pnpm"}, Creds{Proxies: all,
			Logins: map[string]string{"npm": login, "pnpm": login}, Secrets: map[string]string{"npm": pass, "pnpm": "canari-faux-2c5e"}}, Unsupported},
		"npm with, pnpm without, one host": {[]string{"npm", "pnpm"}, creds(all, "npm"), Unsupported},
		"npm and pnpm, same credentials":   {[]string{"npm", "pnpm"}, creds(all, "npm", "pnpm"), 0},
	} {
		_, err := Credentials(pkgs(c.req...), src, c.c, quiet)
		if kind(err) != c.kind {
			t.Errorf("%s: %v", name, err)
		}
		if err != nil && strings.Contains(err.Error(), "canari") {
			t.Errorf("%s: credentials in the refusal: %v", name, err)
		}
	}
}

// Wire gives each tool its credentials: npm's userconfig, yarn's settings, go's netrc, closure's client.
func TestWireCredentials(t *testing.T) {
	src := source(t)
	all := map[string]string{"npm": "https://n.example.org/npm/", "yarn": "https://n.example.org/npm/", "gomod": "https://n.example.org/go/",
		"pip": "https://n.example.org/repository/pypi/simple/", "cargo": "https://n.example.org/cargo/"}
	req := pkgs("npm", "yarn", "gomod", "pip")
	byHost, err := Plan(req, src, all, quiet)
	if err != nil {
		t.Fatal(err)
	}
	a, err := Credentials(req, src, creds(all, "npm", "yarn", "gomod", "pip", "cargo"), quiet)
	if err != nil {
		t.Fatal(err)
	}
	var o closure.Options
	c := network.New(nil)
	o.Net = c
	if err := Wire(&o, c, byHost, a, req, src, quiet); err != nil {
		t.Fatal(err)
	}
	if o.NpmAuth != basic || o.YarnAuth != basic || o.GoLogin != login || o.GoPassword != pass {
		t.Errorf("npm %q, yarn %q, go %q %q", o.NpmAuth, o.YarnAuth, o.GoLogin, o.GoPassword)
	}
	if o.NpmRegistry != "https://n.example.org/npm/" || o.GoProxy != "https://n.example.org/go/" {
		t.Errorf("registries: %q %q", o.NpmRegistry, o.GoProxy)
	}
	// nested prefixes with other credentials: pip's files prefix holds npm's base
	nested := map[string]string{"npm": "https://n.example.org/repository/npm/", "pip": "https://n.example.org/repository/simple/"}
	req = pkgs("npm", "pip")
	byHost, err = Plan(req, src, nested, quiet)
	if err != nil {
		t.Fatal(err)
	}
	a, err = Credentials(req, src, creds(nested, "pip"), quiet)
	if err != nil {
		t.Fatal(err)
	}
	o = closure.Options{}
	c = network.New(nil)
	o.Net = c
	if err := Wire(&o, c, byHost, a, req, src, quiet); kind(err) != Unsupported || strings.Contains(err.Error(), "canari") {
		t.Errorf("nested prefixes: %v", err)
	}
	// without credentials, nothing is given
	o = closure.Options{}
	c = network.New(nil)
	o.Net = c
	if err := Wire(&o, c, byHost, nil, req, src, quiet); err != nil || o.NpmAuth != "" || o.YarnAuth != "" || o.GoLogin != "" {
		t.Errorf("without credentials: %v %+v", err, o)
	}
}
