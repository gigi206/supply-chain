package hermeto

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/lockfiles"
	"closure/internal/sbom"
)

func code(err error) int {
	var e *exitError
	if errors.As(err, &e) {
		return e.code
	}
	if err == nil {
		return 0
	}
	return -1
}

func TestParseInput(t *testing.T) {
	src := t.TempDir()
	for _, d := range []string{"web", "sub"} {
		if err := os.Mkdir(filepath.Join(src, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	ok := []struct {
		in    string
		types string
	}{
		{"gomod", "gomod"},
		{`{"type": "npm", "path": "web"}`, "npm"},
		{`[{"type": "gomod"}, {"type": "npm", "path": "web"}]`, "gomod npm"},
		{`{"packages": [{"type": "x-maven"}], "flags": ["cgo-disable"]}`, "maven"},
		{`[{"type": "rpm", "include_summary_in_sbom": true, "options": {"dnf": {"baseos": {"gpgcheck": 0}}}}]`, "rpm"},
		{`[{"type": "gomod"}, {"type": "gomod", "path": "."}]`, "gomod"},
	}
	for _, c := range ok {
		r, err := ParseInput(c.in, src)
		if err != nil {
			t.Fatalf("%s: %v", c.in, err)
		}
		var l []string
		for _, p := range r.Packages {
			l = append(l, p.Type)
		}
		if strings.Join(l, " ") != c.types {
			t.Errorf("%s: types %v", c.in, l)
		}
	}
	refused := []struct {
		in   string
		code int
	}{
		{`{"type": "gomod", "unknown": 1}`, codeInvalid},
		{`{"type": "maven"}`, codeInvalid},
		{`{"type": "gomod", "path": "../x"}`, codeInvalid},
		{`{"type": "gomod", "path": "absent"}`, codeInvalid},
		{`{"packages": []}`, codeInvalid},
		{`{"packages": [{"type": "gomod"}], "flags": ["other"]}`, codeInvalid},
		{`{"type": "x-uv"}`, codeUnsupported},
		{`{"type": "rpm", "options": {"ssl": {"client_cert": "c", "client_key": "k"}}}`, codeUnsupported},
		{`{"type": "rpm", "binary": {"arch": "x86_64"}}`, codeUnsupported},
		{`[{"type": "gomod"}, {"type": "gomod", "path": ".", "x": 1}]`, codeInvalid},
		{`{"type": "gomod"`, codeUsage},
	}
	for _, c := range refused {
		if _, err := ParseInput(c.in, src); code(err) != c.code {
			t.Errorf("%s: code %d (%v), %d expected", c.in, code(err), err, c.code)
		}
	}
}

func TestConfig(t *testing.T) {
	d := t.TempDir()
	write := func(s string) string {
		p := filepath.Join(d, "c.yaml")
		if err := os.WriteFile(p, []byte(s), 0o644); err != nil {
			t.Fatal(err)
		}
		return p
	}
	s, err := readConfig(write("closure:\n  hosts:\n  - dl.rockylinux.org\nhttp:\n  read_timeout: 30\n"))
	if err != nil || len(s.Settings.Hosts) != 1 {
		t.Fatalf("%v %v", s, err)
	}
	for in, c := range map[string]int{
		"npm:\n  proxy_login:\n    a: b\n":             codeInvalid,
		"pip:\n  proxy_password: [p]\n":                codeInvalid,
		"gomod:\n  environment_variables:\n    A: b\n": codeUnsupported,
		"npm:\n  proxy_url:\n    a: b\n":               codeInvalid,
		"other: 1\n":                                   codeInvalid,
		"closure:\n  other: 1\n":                       codeInvalid,
	} {
		if _, err := readConfig(write(in)); code(err) != c {
			t.Errorf("%q: code %d (%v)", in, code(err), err)
		}
	}
	// proxies: read from the file, goproxy_url moved to gomod unless gomod.proxy_url is set, the variable wins
	s, err = readConfig(write("npm:\n  proxy_url: https://f.example.org/npm/\ngoproxy_url: https://g.example.org/go/\n"))
	if err != nil || s.Proxies["npm"] != "https://f.example.org/npm/" || s.Proxies["gomod"] != "https://g.example.org/go/" {
		t.Fatalf("%v %v", s.Proxies, err)
	}
	s, _ = readConfig(write("gomod:\n  proxy_url: https://a.example.org/\ngoproxy_url: https://b.example.org/\n"))
	if s.Proxies["gomod"] != "https://a.example.org/" {
		t.Errorf("goproxy_url wins over gomod.proxy_url: %v", s.Proxies)
	}
	t.Setenv("hermeto_npm__proxy_url", "https://e.example.org/npm")
	env, _, err := environProxies()
	if err != nil || env["npm"] != "https://e.example.org/npm" {
		t.Fatalf("%v %v", env, err)
	}
	if m := mergeProxies(map[string]string{"npm": "https://f/", "pnpm": "https://p/"}, env); m["npm"] != env["npm"] || m["pnpm"] != "https://p/" {
		t.Errorf("merge: %v", m)
	}
	t.Setenv("hermeto_npm__proxy_url", "")
	t.Setenv("HERMETO_NPM__PROXY_LOGIN", "u")
	t.Setenv("hermeto_npm__proxy_password", "p")
	if env, _, err := environProxies(); err != nil || len(env) != 0 {
		t.Errorf("credentials taken as a proxy: %v %v", env, err)
	}
	if l, s, err := environCredentials(); err != nil || l["npm"] != "u" || s["npm"] != "p" {
		t.Errorf("credentials: %v %v", l, err)
	}
	t.Setenv("HERMETO_NPM__PROXY_LOGIN", "")
	t.Setenv("hermeto_npm__proxy_password", "")
	t.Setenv("HERMETO_NOPE__PROXY_URL", "https://x/")
	if env, ign, err := environProxies(); err != nil || len(env) != 0 || len(ign) != 1 {
		t.Errorf("unknown manager: %v %v %v", env, ign, err)
	}
	t.Setenv("HERMETO_NOPE__PROXY_URL", "")
	t.Setenv("HERMETO_HTTP__PROXY_URL", "https://x/")
	if code2(environProxies()) != codeInvalid {
		t.Error("http proxy accepted")
	}
}

func code2(_ map[string]string, _ []string, err error) int { return code(err) }

func TestProxyFor(t *testing.T) {
	for _, c := range []struct{ typ, raw, mark, base string }{
		{"npm", "https://Nexus.example.org:443/repository/npm-proxy", "https://nexus.example.org/repository/npm-proxy", "https://nexus.example.org/repository/npm-proxy/"},
		{"npm", "https://nexus.example.org:8443/repository/npm-proxy/", "https://nexus.example.org:8443/repository/npm-proxy/", "https://nexus.example.org:8443/repository/npm-proxy/"},
		{"bundler", "https://h.example.org", "https://h.example.org/", "https://h.example.org/"},
		{"gomod", " https://h.example.org/go ", "https://h.example.org/go", "https://h.example.org/go/"},
	} {
		p, ok, err := proxyFor(c.typ, c.raw)
		if err != nil || !ok || p.Mark != c.mark || p.Base != c.base {
			t.Errorf("%s %q: %v %v %v", c.typ, c.raw, p, ok, err)
		}
	}
	for _, raw := range []string{"https://proxy.golang.org,direct", "direct", "https://proxy.golang.org"} {
		if _, ok, err := proxyFor("gomod", raw); ok || err != nil {
			t.Errorf("gomod %q: canonical list taken as a proxy (%v)", raw, err)
		}
	}
	for typ, raw := range map[string]string{"npm": "http://h.example.org/", "pnpm": "https://u:p@h.example.org/", "yarn": "https://h.example.org/?a=b",
		"bundler": "https://h.example.org/a/../b/", "gomod": "https://h.example.org/go,direct", "cargo": "https://h.example.org/%2e%2e/x"} {
		if _, _, err := proxyFor(typ, raw); code(err) != codeUnsupported {
			t.Errorf("%s %q accepted (%v)", typ, raw, err)
		}
	}
}

func TestProxyPlan(t *testing.T) {
	d := t.TempDir()
	for _, x := range []string{"a", "b"} {
		os.MkdirAll(filepath.Join(d, x), 0o755)
	}
	os.WriteFile(filepath.Join(d, "b", "yarn.lock"), []byte("# yarn lockfile v1\n"), 0o644)
	os.WriteFile(filepath.Join(d, "b", "package.json"), []byte("{}"), 0o644)
	nolog := func(string, string, ...any) {}
	req := func(ts ...string) *Request {
		r := &Request{}
		for i, typ := range ts {
			r.Packages = append(r.Packages, lockfiles.Package{Type: typ, Path: []string{"a", "b"}[i%2]})
		}
		return r
	}
	all := map[string]string{"npm": "https://n.example.org/npm/", "pnpm": "https://n.example.org/npm/", "yarn": "https://n.example.org/npm/",
		"gomod": "https://n.example.org/go/", "bundler": "https://n.example.org/gems/", "pip": "https://n.example.org/pypi/simple/",
		"cargo": "https://n.example.org/cargo/"}
	// all seven variables, a request without pip or cargo: accepted; types not requested take nothing
	m, err := proxyPlan(req("gomod"), d, all, nolog)
	if err != nil || len(m) != 1 || m["proxy.golang.org"].Base != "https://n.example.org/go/" {
		t.Fatalf("%v %v", m, err)
	}
	if m, err := proxyPlan(req("rpm", "generic"), d, all, nolog); err != nil || len(m) != 0 {
		t.Fatalf("%v %v", m, err)
	}
	if m, err := proxyPlan(req("npm", "pnpm"), d, all, nolog); err != nil || len(m) != 2 {
		t.Fatalf("%v %v", m, err)
	}
	for name, c := range map[string]struct {
		r *Request
		p map[string]string
	}{
		"npm proxied, pnpm direct":   {req("npm", "pnpm"), map[string]string{"npm": "https://n.example.org/npm/"}},
		"npm and pnpm, two proxies":  {req("npm", "pnpm"), map[string]string{"npm": "https://n.example.org/a/", "pnpm": "https://n.example.org/b/"}},
		"npm proxied, yarn 1 direct": {req("npm", "yarn"), all},
	} {
		if _, err := proxyPlan(c.r, d, c.p, nolog); code(err) != codeUnsupported {
			t.Errorf("%s: %v", name, err)
		}
	}
	if m, err := proxyPlan(req("pip", "cargo"), d, map[string]string{"npm": "https://n.example.org/npm/"}, nolog); err != nil || len(m) != 0 {
		t.Errorf("pip and cargo without their proxy: %v %v", m, err)
	}
	// phase 2: pip takes pypi.org through its proxy and the crates of its sdists through the cargo proxy
	m, err = proxyPlan(req("pip"), d, all, nolog)
	if err != nil || m["pypi.org"].Kind != "pip" || m["static.crates.io"].Kind != "cargo" || m["static.crates.io"].Mark != "https://n.example.org/cargo/" {
		t.Errorf("pip: %v %v", m, err)
	}
	if m, err := proxyPlan(req("pip"), d, map[string]string{"pip": "https://n.example.org/pypi/simple/"}, nolog); err != nil || len(m) != 1 {
		t.Errorf("pip without a cargo proxy: %v %v", m, err)
	}
}

func TestShellQuoteLikePython(t *testing.T) {
	for in, out := range map[string]string{"": "''", "/cachi2/output/deps": "/cachi2/output/deps", "-s /a/b.xml": "'-s /a/b.xml'",
		"it's": `'it'"'"'s'`, "a=b,c:d@e%f+g": "a=b,c:d@e%f+g"} {
		if got := shellQuote(in); got != out {
			t.Errorf("%q: %s", in, got)
		}
	}
}

func TestMarkerIsPythonJSON(t *testing.T) {
	if sbom.HermetoMarker != `{"name": "hermeto:found_by", "value": "hermeto"}` {
		t.Fatal(sbom.HermetoMarker)
	}
}

func TestGenerateEnvFormats(t *testing.T) {
	o := t.TempDir()
	c := BuildConfig{Variables: [][2]string{{"B", Placeholder + "/x y"}, {"A", "1"}}}
	if err := os.WriteFile(filepath.Join(o, ".build-config.json"), c.json(), 0o644); err != nil {
		t.Fatal(err)
	}
	log := func(string, string, ...any) {}
	env, js := filepath.Join(o, "p.env"), filepath.Join(o, "p.json")
	if err := cmdGenerateEnv([]string{o, "--for-output-dir", "/cachi2/output", "--output", env}, log); err != nil {
		t.Fatal(err)
	}
	if err := cmdGenerateEnv([]string{o, "--for-output-dir", "/cachi2/output", "-o", js}, log); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(env); string(b) != "export A=1\nexport B='/cachi2/output/x y'\n" {
		t.Errorf("env: %q", b)
	}
	if b, _ := os.ReadFile(js); string(b) != `[{"name": "A", "value": "1"}, {"name": "B", "value": "/cachi2/output/x y"}]`+"\n" {
		t.Errorf("json: %q", b)
	}
	if code(cmdGenerateEnv([]string{o, "-o", filepath.Join(o, "p.txt")}, log)) != codeUnsupported {
		t.Error("suffix .txt accepted")
	}
	if code(cmdGenerateEnv([]string{o, "--for-output-dir", "/a b"}, log)) != codeUnsupported {
		t.Error("--for-output-dir with a space accepted")
	}
}

func TestPnpmOutsideRegistryRefused(t *testing.T) {
	src := t.TempDir()
	write := func(d, lock string) {
		if err := os.MkdirAll(filepath.Join(src, d), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(src, d, "pnpm-lock.yaml"), []byte(lock), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	write("reg", "packages:\n  a@1.0.0:\n    resolution: {integrity: sha512-AAAA}\n")
	write("url", "packages:\n  a@1.0.0:\n    resolution: {integrity: sha512-AAAA, tarball: https://example.org/a.tgz}\n")
	write("git", "packages:\n  a@git+https://example.org/a.git#0:\n    resolution: {commit: 0, repo: https://example.org/a.git, type: git}\n")
	if _, err := ParseInput(`{"type": "pnpm", "path": "reg"}`, src); err != nil {
		t.Fatal(err)
	}
	for _, d := range []string{"url", "git"} {
		if _, err := ParseInput(`{"type": "pnpm", "path": "`+d+`"}`, src); code(err) != codeUnsupported {
			t.Errorf("%s: %v", d, err)
		}
	}
}

func TestYarnGates(t *testing.T) {
	lock := "__metadata:\n  version: 8\n  cacheKey: 10c0\n\n" +
		"\"a@npm:^1.0.0\":\n  version: 1.0.0\n  resolution: \"a@npm:1.0.0\"\n  checksum: 10c0/" + strings.Repeat("a", 128) + "\n  languageName: node\n  linkType: hard\n\n" +
		"\"@s/b-linux@npm:2.0.0\":\n  version: 2.0.0\n  resolution: \"@s/b-linux@npm:2.0.0\"\n  conditions: os=linux\n  languageName: node\n  linkType: hard\n\n" +
		"\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  languageName: unknown\n  linkType: soft\n"
	mk := func(pkg, rc, extra string) string {
		d := t.TempDir()
		for n, c := range map[string]string{"package.json": pkg, "yarn.lock": lock + extra, ".yarnrc.yml": rc} {
			if err := os.WriteFile(filepath.Join(d, n), []byte(c), 0o644); err != nil {
				t.Fatal(err)
			}
		}
		return d
	}
	good := `{"name": "p", "packageManager": "yarn@4.18.0+sha512.abc"}`
	_, v, err := yarnGates(mk(good, "nodeLinker: node-modules\nenableScripts: false\n", ""), false)
	if err != nil || v != "4.18.0" {
		t.Fatalf("%v %s", err, v)
	}
	refused := map[string][3]string{
		"plugins":        {good, "plugins:\n  - path: x.cjs\n", ""},
		"yarnPath":       {good, "yarnPath: x.cjs\n", ""},
		"registry":       {good, "npmRegistryServer: https://example.org\n", ""},
		"no pin":         {`{"name": "p"}`, "", ""},
		"yarn 3":         {`{"name": "p", "packageManager": "yarn@3.6.4"}`, "", ""},
		"exec":           {good, "", "\n\"c@exec:./c.js\":\n  version: 0.0.0\n  resolution: \"c@exec:./c.js#./c.js::hash=0&locator=p\"\n"},
		"git":            {good, "", "\n\"d@https://example.org/d.git\":\n  version: 1.0.0\n  resolution: \"d@https://example.org/d.git#commit=0\"\n"},
		"patch over git": {good, "", "\n\"e@patch:e@x\":\n  version: 1.0.0\n  resolution: \"e@patch:e@https%3A//x#./p.patch\"\n"},
	}
	for name, c := range refused {
		if _, _, err := yarnGates(mk(c[0], c[1], c[2]), false); code(err) != codeUnsupported {
			t.Errorf("%s: %v", name, err)
		}
	}
	// a project with workspaces is served (chapter yarn 2+ workspaces): no gate on them any more
	if _, _, err := yarnGates(mk(`{"name": "p", "packageManager": "yarn@4.18.0", "workspaces": ["a"]}`, "", ""), false); err != nil {
		t.Errorf("workspaces: refused (%v)", err)
	}
	// ways to write an entry that a line-based gate would skip; each must be refused before yarn runs
	bypass := map[string]string{
		"single quotes": "\n'c@exec:./c.js':\n  version: 0.0.0\n  resolution: 'c@exec:./c.js#./c.js::hash=0&locator=p'\n",
		"no quotes":     "\nc@exec:./c.js:\n  version: 0.0.0\n  resolution: c@exec:./c.js#./c.js::hash=0&locator=p\n",
		"no blank line": "\"c@exec:./c.js\":\n  version: 0.0.0\n  resolution: \"c@exec:./c.js#./c.js::hash=0&locator=p\"\n",
		"archive url":   "\n\"f@npm:1.0.0\":\n  version: 1.0.0\n  resolution: \"f@npm:1.0.0::__archiveUrl=https%3A%2F%2Fexample.org%2Ff.tgz\"\n",
		"patch file":    "\n\"g@patch:g@npm%3A1.0.0#./.yarn/patches/g.patch::version=1.0.0&hash=ab&locator=p\":\n  version: 1.0.0\n  resolution: \"g@patch:g@npm%3A1.0.0#./.yarn/patches/g.patch::version=1.0.0&hash=ab&locator=p\"\n",
		"link":          "\n\"h@link:./x\":\n  version: 0.0.0\n  resolution: \"h@link:./x::locator=p%40workspace%3A.\"\n",
		"no resolution": "\n\"i@npm:1.0.0\":\n  version: 1.0.0\n",
		"flow style":    "\n\"j@exec:./j.js\": {version: 0.0.0, resolution: \"j@exec:./j.js#./j.js::hash=0&locator=p\"}\n",
	}
	for name, extra := range bypass {
		_, _, err := yarnGates(mk(good, "", extra), false)
		if code(err) != codeUnsupported && code(err) != codeRejected {
			t.Errorf("%s: accepted (%v)", name, err)
		}
	}
	crlf := mk(good, "", "\n\"c@exec:./c.js\":\n  version: 0.0.0\n  resolution: \"c@exec:./c.js#./c.js::hash=0&locator=p\"\n")
	b, _ := os.ReadFile(filepath.Join(crlf, "yarn.lock"))
	if err := os.WriteFile(filepath.Join(crlf, "yarn.lock"), []byte(strings.ReplaceAll(string(b), "\n", "\r\n")), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, _, err := yarnGates(crlf, false); code(err) != codeUnsupported && code(err) != codeRejected {
		t.Errorf("CRLF: accepted (%v)", err)
	}
}

// TestGenericNames: Hermeto's names under deps/generic (cadrage-generic.md, volet 1, G6): the lockfile's filename, subpath
// included, or the last name of the address, maven artifacts too; a name outside deps/generic or given twice is refused
// before anything is fetched.
func TestGenericNames(t *testing.T) {
	const sum = "sha256:7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e"
	maven := func(name, classifier string) string {
		s := "  - type: maven\n    checksum: \"" + sum + "\"\n    attributes:\n      repository_url: https://repo.example.org/m2\n" +
			"      group_id: org.example\n      artifact_id: x\n      version: \"1.0\"\n"
		if classifier != "" {
			s += "      classifier: " + classifier + "\n"
		}
		if name != "" {
			s += "    filename: " + name + "\n"
		}
		return s
	}
	url := func(u, name string) string {
		s := "  - download_url: " + u + "\n    checksum: \"" + sum + "\"\n"
		if name != "" {
			s += "    filename: " + name + "\n"
		}
		return s
	}
	names := func(t *testing.T, body string) (map[string]string, error) {
		d := t.TempDir()
		os.MkdirAll(filepath.Join(d, "p"), 0o755)
		os.WriteFile(filepath.Join(d, "p", "artifacts.lock.yaml"), []byte("metadata:\n  version: \"1.0\"\nartifacts:\n"+body), 0o644)
		return genericNames(d, []lockfiles.Package{{Type: "generic", Path: "p"}, {Type: "npm", Path: "."}})
	}
	m, err := names(t, url("https://example.org/a/x-1.0.tgz", "")+url("https://example.org/y.tgz", "outils/y.tgz")+
		maven("x.jar", "")+maven("", "sources"))
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]string{
		"https://example.org/a/x-1.0.tgz":                                 "x-1.0.tgz",
		"https://example.org/y.tgz":                                       "outils/y.tgz",
		"https://repo.example.org/m2/org/example/x/1.0/x-1.0.jar":         "x.jar",
		"https://repo.example.org/m2/org/example/x/1.0/x-1.0-sources.jar": "x-1.0-sources.jar",
	}
	if len(m) != len(want) {
		t.Errorf("names: %v", m)
	}
	for k, v := range want {
		if m[k] != v {
			t.Errorf("%s: %q, want %q", k, m[k], v)
		}
	}
	for _, c := range []struct{ body, why string }{
		{maven("../x.jar", ""), "outside deps/generic"},
		{maven("/x.jar", ""), "outside deps/generic"},
		{maven("a/../../x.jar", ""), "outside deps/generic"},
		{url("https://example.org/x.bin", "") + maven("x.bin", ""), "given twice"},
		{url("https://example.org/x.bin", "") + url("https://example.org/b/x.bin", ""), "given twice"},
		{maven("a/./x.jar", "") + url("https://example.org/x.bin", "a/x.jar"), "given twice"},
		{maven(".", ""), "given twice or empty"},
		{maven("./", ""), "given twice or empty"},
		{url("https://example.org/x.bin", "") + url("https://example.org/x.bin", "y.bin"), "download address given twice"},
		// chapter C14: a name that is the directory of another, maven names included (Hermeto fails while writing)
		{url("https://example.org/x.bin", "a") + url("https://example.org/y.bin", "a/x.bin"), "file name is also a directory: a"},
		{url("https://example.org/y.bin", "a/b/x.bin") + maven("a/b", ""), "file name is also a directory: a/b"},
		{url("https://example.org/y.bin", "a//b/x.bin") + url("https://example.org/x.bin", "a/b"), "file name is also a directory: a/b"},
	} {
		if _, err := names(t, c.body); code(err) != codeRejected || !strings.Contains(err.Error(), c.why) {
			t.Errorf("%q: %v (code %d), want code %d and %q", c.body, err, code(err), codeRejected, c.why)
		}
	}
	// a lockfile the reader refuses is left to the closure
	if m, err := names(t, url("ftp://example.org/x", "")); err != nil || len(m) != 0 {
		t.Errorf("refused lockfile: %v %v", m, err)
	}
}

// TestParseInputLockfile: the "lockfile" key of a generic package is followed (chapter C6, cadrage-c6-c2.md L3, L9): its form
// is refused at input (code 4), null is the default, two generic packages at one path with different lockfiles are refused
// as Hermeto does.
func TestParseInputLockfile(t *testing.T) {
	src := t.TempDir()
	if err := os.Mkdir(filepath.Join(src, "sous"), 0o755); err != nil {
		t.Fatal(err)
	}
	for in, want := range map[string]string{
		`{"type": "generic", "lockfile": "outils.lock.yaml"}`:                              "outils.lock.yaml",
		`{"type": "generic", "path": "sous", "lockfile": "lock/../a.yaml"}`:                "lock/../a.yaml",
		`{"type": "generic", "lockfile": null}`:                                            "",
		`{"type": "generic", "lockfile": "artifacts.lock.yaml"}`:                           "artifacts.lock.yaml",
		`[{"type": "generic"}, {"type": "generic", "path": "sous", "lockfile": "b.yaml"}]`: "",
	} {
		r, err := ParseInput(in, src)
		if err != nil || r.Packages[0].Options.Lockfile != want {
			t.Errorf("%s: %v %v, %q expected", in, r, err, want)
		}
	}
	for _, in := range []string{
		`{"type": "generic", "lockfile": ""}`,
		`{"type": "generic", "lockfile": 3}`,
		`{"type": "generic", "lockfile": "/abs/artifacts.lock.yaml"}`,
		`{"type": "generic", "lockfile": "../outils.lock.yaml"}`,
		`{"type": "generic", "path": "sous", "lockfile": "a/../../x.yaml"}`,
		`{"type": "generic", "lockfile": "a b.yaml"}`,
		`[{"type": "generic", "lockfile": "a.yaml"}, {"type": "generic", "lockfile": "b.yaml"}]`,
	} {
		if _, err := ParseInput(in, src); code(err) != codeInvalid {
			t.Errorf("%s: code %d (%v), %d expected", in, code(err), err, codeInvalid)
		}
	}
}

// TestParseInputWorkspaces: the workspaces option at the façade (cadrage-yarn-workspaces.md, points 5 and 6). Names go to yarn
// as arguments: a name that is not in the form of a package name, or starts with "-" or ".", is refused (code 4), as are the
// empty list and the forms Hermeto's model refuses; null stands for no option.
func TestParseInputWorkspaces(t *testing.T) {
	src := t.TempDir()
	for in, want := range map[string]string{
		`{"type": "yarn", "workspaces": ["app", "@s/x", "a.b_c~d"]}`: "app @s/x a.b_c~d",
		`{"type": "yarn", "workspaces": null}`:                       "",
		`{"type": "yarn"}`:                                           "",
	} {
		r, err := ParseInput(in, src)
		if err != nil || strings.Join(r.Packages[0].Options.Workspaces, " ") != want || r.Packages[0].Options.AWorkspaces != (want != "") {
			t.Errorf("%s: %+v %v, %q expected", in, r, err, want)
		}
	}
	for _, in := range []string{
		`{"type": "yarn", "workspaces": ["--all"]}`,
		`{"type": "yarn", "workspaces": ["app", "-x"]}`,
		`{"type": "yarn", "workspaces": [".hidden"]}`,
		`{"type": "yarn", "workspaces": ["a b"]}`,
		`{"type": "yarn", "workspaces": ["@s/-x"]}`,
		`{"type": "yarn", "workspaces": ["../x"]}`,
		`{"type": "yarn", "workspaces": []}`,
		`{"type": "yarn", "workspaces": "app"}`,
		`{"type": "yarn", "workspaces": [3]}`,
	} {
		if _, err := ParseInput(in, src); code(err) != codeInvalid {
			t.Errorf("%s: code %d (%v), %d expected", in, code(err), err, codeInvalid)
		}
	}
}

// TestYarnArgs: the yarn command of the prefetch, without and with the workspaces option.
func TestYarnArgs(t *testing.T) {
	if g := strings.Join(yarnArgs(nil), " "); g != "install --immutable --mode skip-build" {
		t.Errorf("no option: %s", g)
	}
	if g := strings.Join(yarnArgs([]string{"app", "@s/x"}), " "); g != "workspaces focus app @s/x" {
		t.Errorf("option: %s", g)
	}
}

// TestStripScripts: the "scripts" key leaves every package.json of the copy (root, workspaces, nested ones), the other keys stay
// in their order, and a package.json without scripts is left byte for byte.
func TestStripScripts(t *testing.T) {
	d := t.TempDir()
	files := map[string]string{
		"package.json":                  `{"name": "p", "scripts": {"postinstall": "x"}, "workspaces": ["packages/*"]}`,
		"packages/a/package.json":       `{"name": "a", "version": "1.0.0", "scripts": {"install": "x"}, "dependencies": {"b": "workspace:^"}}`,
		"packages/a/sub/w/package.json": `{"name": "w", "scripts": {"preinstall": "x"}}`,
		"packages/b/package.json":       `{"name": "b",  "version": "1.0.0"}`,
		"packages/b/package.json.orig":  `{"scripts": {"x": "y"}}`,
	}
	for f, text := range files {
		os.MkdirAll(filepath.Dir(filepath.Join(d, f)), 0o755)
		os.WriteFile(filepath.Join(d, f), []byte(text), 0o644)
	}
	if err := stripScripts(d); err != nil {
		t.Fatal(err)
	}
	for f, want := range map[string]string{
		"package.json":                  "{\n  \"name\": \"p\",\n  \"workspaces\": [\n    \"packages/*\"\n  ]\n}",
		"packages/a/package.json":       "{\n  \"name\": \"a\",\n  \"version\": \"1.0.0\",\n  \"dependencies\": {\n    \"b\": \"workspace:^\"\n  }\n}",
		"packages/a/sub/w/package.json": "{\n  \"name\": \"w\"\n}",
		"packages/b/package.json":       files["packages/b/package.json"],
		"packages/b/package.json.orig":  files["packages/b/package.json.orig"],
	} {
		b, _ := os.ReadFile(filepath.Join(d, f))
		if strings.TrimSpace(string(b)) != want {
			t.Errorf("%s: %q", f, b)
		}
	}
	bad := t.TempDir()
	os.WriteFile(filepath.Join(bad, "package.json"), []byte(`{"name": "p", "name": "q"}`), 0o644)
	if err := stripScripts(bad); code(err) != codeRejected {
		t.Errorf("duplicate keys: %v", err)
	}
}

// TestYarnBuiltGate: with the workspaces option, a dependenciesMeta "built: true" (in yarn.lock or in package.json) is refused
// before yarn runs, since workspaces focus has no --mode skip-build (cadrage-yarn-workspaces.md, additif, W13); "built: false"
// and the absence of the option are served.
func TestYarnBuiltGate(t *testing.T) {
	lock := func(meta string) string {
		return "__metadata:\n  version: 10\n  cacheKey: 10c0\n\n" +
			"\"a@npm:^1.0.0\":\n  version: 1.0.0\n  resolution: \"a@npm:1.0.0\"\n  checksum: 10c0/" + strings.Repeat("a", 128) + "\n  languageName: node\n  linkType: hard\n\n" +
			"\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  dependencies:\n    a: \"npm:^1.0.0\"\n" + meta + "  languageName: unknown\n  linkType: soft\n"
	}
	mk := func(pkg, lk string) string {
		d := t.TempDir()
		for n, c := range map[string]string{"package.json": pkg, "yarn.lock": lk} {
			if err := os.WriteFile(filepath.Join(d, n), []byte(c), 0o644); err != nil {
				t.Fatal(err)
			}
		}
		return d
	}
	plain := `{"name": "p", "packageManager": "yarn@4.18.0", "dependencies": {"a": "^1.0.0"}}`
	withMeta := func(b string) string {
		return `{"name": "p", "packageManager": "yarn@4.18.0", "dependencies": {"a": "^1.0.0"}, "dependenciesMeta": {"a": {"built": ` + b + `}}}`
	}
	lockMeta := func(b string) string { return "  dependenciesMeta:\n    a:\n      built: " + b + "\n" }
	for name, c := range map[string]struct {
		pkg, lock string
		focus     bool
		refused   bool
	}{
		"lock and package, focus":   {withMeta("true"), lock(lockMeta("true")), true, true},
		"lock only, focus":          {plain, lock(lockMeta("true")), true, true},
		"package only, focus":       {withMeta("true"), lock(""), true, true},
		"built false, focus":        {withMeta("false"), lock(lockMeta("false")), true, false},
		"no meta, focus":            {plain, lock(""), true, false},
		"lock and package, install": {withMeta("true"), lock(lockMeta("true")), false, false},
	} {
		_, _, err := yarnGates(mk(c.pkg, c.lock), c.focus)
		if c.refused && (code(err) != codeUnsupported || !strings.Contains(fmt.Sprint(err), "built: true")) {
			t.Errorf("%s: %v, refusal expected", name, err)
		}
		if !c.refused && err != nil {
			t.Errorf("%s: refused (%v)", name, err)
		}
	}
}

// TestProxyCredentials: Hermeto's rules for every type; the credentials of every requested type are kept, since the chapter
// « mandataires » (cadrage-mandataires-identifiants.md, 2.1: until then, npm only); a type not requested is ignored.
func TestProxyCredentials(t *testing.T) {
	req := func(types ...string) *Request {
		r := &Request{}
		for _, x := range types {
			r.Packages = append(r.Packages, lockfiles.Package{Type: x, Path: "."})
		}
		return r
	}
	quiet := func(string, string, ...any) {}
	cfg := func(px, lg, pw map[string]string) Config { return Config{Proxies: px, Logins: lg, Secrets: pw} }
	npmPx := map[string]string{"npm": "https://n.example.org/npm/"}
	a, err := proxyCredentials(req("npm"), ".", cfg(npmPx, map[string]string{"npm": "u"}, map[string]string{"npm": "pé"}), quiet)
	if err != nil || a["npm"].Basic != "dTpww6k=" {
		t.Errorf("npm: %+v %v", a, err)
	}
	for name, c := range map[string]struct {
		r    *Request
		cfg  Config
		code int
	}{
		"login sans mot de passe":  {req("npm"), cfg(npmPx, map[string]string{"npm": "u"}, nil), codeInvalid},
		"mot de passe sans login":  {req("npm"), cfg(npmPx, nil, map[string]string{"npm": "p"}), codeInvalid},
		"sans mandataire":          {req("npm"), cfg(nil, map[string]string{"npm": "u"}, map[string]string{"npm": "p"}), codeInvalid},
		"login à deux-points":      {req("npm"), cfg(npmPx, map[string]string{"npm": "u:v"}, map[string]string{"npm": "p"}), codeInvalid},
		"autre type demandé":       {req("gomod"), cfg(map[string]string{"gomod": "https://g/"}, map[string]string{"gomod": "u"}, map[string]string{"gomod": "p"}), 0},
		"gomod canonique":          {req("gomod"), cfg(map[string]string{"gomod": "https://proxy.golang.org"}, map[string]string{"gomod": "u"}, map[string]string{"gomod": "p"}), codeInvalid},
		"type non demandé, ignoré": {req("npm"), cfg(map[string]string{"gomod": "https://g/"}, map[string]string{"gomod": "u"}, map[string]string{"gomod": "p"}), 0},
	} {
		if _, err := proxyCredentials(c.r, ".", c.cfg, quiet); code(err) != c.code {
			t.Errorf("%s: code %d (%v)", name, code(err), err)
		}
	}
}

// TestParseInputWheels: pip's allow_binary and binary as Hermeto 0.64.0 reads them (cadrage-pip-binaire.md, decision
// « Refuser » and its conception): wheels only when every wheel of the lockfile is asked for, code 8 for a filter closure
// does not apply, code 4 for a form Hermeto refuses (PH6, PH6b), the whole form checked before the filter.
func TestParseInputWheels(t *testing.T) {
	src := t.TempDir()
	for _, d := range []string{"a", "b"} {
		if err := os.Mkdir(filepath.Join(src, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	pip := func(opts string) string { return `{"type": "pip"` + opts + `}` }
	all3 := `"arch": ":all:", "os": ":all:", "py_impl": ":all:"`
	wheels := map[string]bool{
		pip(``):                           false,
		pip(`, "binary": null`):           false,
		pip(`, "binary": {` + all3 + `}`): true,
		pip(`, "binary": {"arch": " :all: ", "os": ":all:,:all:", "py_impl": ":all:", "abi": ":all:", "packages": ":all:", "py_version": null, "platform": null}`): true,
		pip(`, "allow_binary": true, "binary": {` + all3 + `}`):                                                    true,
		pip(`, "allow_binary": false, "binary": {` + all3 + `}`):                                                   true,
		pip(`, "allow_binary": true, "binary": null`):                                                              true,
		`[` + pip(`, "path": "a", "allow_binary": true`) + `, ` + pip(`, "path": "b", "binary": {`+all3+`}`) + `]`: true,
		`[` + pip(`, "path": "a"`) + `, ` + pip(`, "path": "b", "allow_binary": "no"`) + `]`:                       false,
	}
	// PH6 and PH6b: the forms of allow_binary Hermeto reads as true or false
	for _, v := range []string{`true`, `1`, `1.0`, `"true"`, `"True"`, `"TRUE"`, `"1"`, `"yes"`, `"on"`, `"t"`, `"y"`, `"Yes"`, `"ON"`, `"T"`} {
		wheels[pip(`, "allow_binary": `+v)] = true
	}
	for _, v := range []string{`false`, `0`, `0.0`, `"false"`, `"0"`, `"no"`, `"off"`, `"f"`, `"n"`, `"No"`, `"OFF"`, `"F"`} {
		wheels[pip(`, "allow_binary": `+v)] = false
	}
	for in, w := range wheels {
		r, err := ParseInput(in, src)
		if err != nil {
			t.Errorf("%s: %v", in, err)
			continue
		}
		if r.Wheels != w {
			t.Errorf("%s: wheels %v, %v expected", in, r.Wheels, w)
		}
	}
	refused := map[string]int{
		// PH6: refused by Hermeto's validation
		pip(`, "allow_binary": 2`):       codeInvalid,
		pip(`, "allow_binary": null`):    codeInvalid,
		pip(`, "allow_binary": ""`):      codeInvalid,
		pip(`, "allow_binary": "x"`):     codeInvalid,
		pip(`, "allow_binary": " true"`): codeInvalid,
		pip(`, "allow_binary": [true]`):  codeInvalid,
		pip(`, "allow_binary": 1.5`):     codeInvalid,
		// the form of binary first (code 4), then the filter (code 8)
		pip(`, "binary": true`):                                                        codeInvalid,
		pip(`, "binary": []`):                                                          codeInvalid,
		pip(`, "binary": {"x": 1}`):                                                    codeInvalid,
		pip(`, "binary": {"x": 1, "arch": "x86_64"}`):                                  codeInvalid,
		pip(`, "binary": {"arch": 1}`):                                                 codeInvalid,
		pip(`, "binary": {"arch": " , "}`):                                             codeInvalid,
		pip(`, "binary": {"packages": null}`):                                          codeInvalid,
		pip(`, "binary": {}`):                                                          codeUnsupported,
		pip(`, "binary": {"packages": "rfc8785"}`):                                     codeUnsupported,
		pip(`, "binary": {"arch": ":all:", "os": ":all:"}`):                            codeUnsupported,
		pip(`, "binary": {"arch": "x86_64,:all:", "os": ":all:", "py_impl": ":all:"}`): codeUnsupported,
		pip(`, "binary": {` + all3 + `, "packages": ":all:,!cffi"}`):                   codeUnsupported,
		pip(`, "binary": {` + all3 + `, "abi": "abi3"}`):                               codeUnsupported,
		pip(`, "binary": {` + all3 + `, "py_version": 313}`):                           codeUnsupported,
		pip(`, "binary": {` + all3 + `, "platform": ".*"}`):                            codeUnsupported,
		// binary wins over allow_binary, which is still checked
		pip(`, "allow_binary": true, "binary": {}`):            codeUnsupported,
		pip(`, "allow_binary": "x", "binary": {` + all3 + `}`): codeInvalid,
		// a request where some pip packages only ask for wheels
		`[` + pip(`, "path": "a", "allow_binary": true`) + `, ` + pip(`, "path": "b"`) + `]`: codeUnsupported,
		// bundler: allow_binary read as for pip; any binary request still refused
		`{"type": "bundler", "allow_binary": "true"}`: codeUnsupported,
		`{"type": "bundler", "allow_binary": 1}`:      codeUnsupported,
		`{"type": "bundler", "allow_binary": "x"}`:    codeInvalid,
		`{"type": "bundler", "binary": {}}`:           codeUnsupported,
		// rpm unchanged
		`{"type": "rpm", "binary": {"arch": "x86_64"}}`: codeUnsupported,
	}
	for in, c := range refused {
		if _, err := ParseInput(in, src); code(err) != c {
			t.Errorf("%s: code %d (%v), %d expected", in, code(err), err, c)
		}
	}
	for _, in := range []string{`{"type": "bundler", "allow_binary": "no"}`, `{"type": "bundler", "allow_binary": 0}`,
		`{"type": "bundler", "binary": null}`, `{"type": "rpm", "binary": {"arch": ":all:"}}`} {
		if _, err := ParseInput(in, src); err != nil {
			t.Errorf("%s: %v", in, err)
		}
	}
}
