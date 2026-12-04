package hermeto

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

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
	if err != nil || len(s.Hosts) != 1 {
		t.Fatalf("%v %v", s, err)
	}
	for in, c := range map[string]int{
		"npm:\n  proxy_url: https://proxy.example.org/\n": codeUnsupported,
		"goproxy_url: https://proxy.example.org\n":        codeUnsupported,
		"other: 1\n":             codeInvalid,
		"closure:\n  other: 1\n": codeInvalid,
	} {
		if _, err := readConfig(write(in)); code(err) != c {
			t.Errorf("%q: code %d (%v)", in, code(err), err)
		}
	}
	t.Setenv("HERMETO_NPM__PROXY_URL", "https://proxy.example.org/")
	if code(checkEnvironment()) != codeUnsupported {
		t.Error("proxy variable accepted")
	}
	t.Setenv("HERMETO_NPM__PROXY_URL", "")
	if err := checkEnvironment(); err != nil {
		t.Error(err)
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
	_, v, l, err := yarnGates(mk(good, "nodeLinker: node-modules\nenableScripts: false\n", ""), false)
	if err != nil || v != "4.18.0" || !l.sums[strings.Repeat("a", 128)] || len(l.conditional) != 1 || l.conditional[0] != "@s-b-linux-npm-2.0.0-" {
		t.Fatalf("%v %s %+v", err, v, l)
	}
	refused := map[string][3]string{
		"plugins":        {good, "plugins:\n  - path: x.cjs\n", ""},
		"yarnPath":       {good, "yarnPath: x.cjs\n", ""},
		"registry":       {good, "npmRegistryServer: https://example.org\n", ""},
		"no pin":         {`{"name": "p"}`, "", ""},
		"yarn 3":         {`{"name": "p", "packageManager": "yarn@3.6.4"}`, "", ""},
		"workspaces":     {`{"name": "p", "packageManager": "yarn@4.18.0", "workspaces": ["a"]}`, "", ""},
		"exec":           {good, "", "\n\"c@exec:./c.js\":\n  version: 0.0.0\n  resolution: \"c@exec:./c.js#./c.js::hash=0&locator=p\"\n"},
		"git":            {good, "", "\n\"d@https://example.org/d.git\":\n  version: 1.0.0\n  resolution: \"d@https://example.org/d.git#commit=0\"\n"},
		"patch over git": {good, "", "\n\"e@patch:e@x\":\n  version: 1.0.0\n  resolution: \"e@patch:e@https%3A//x#./p.patch\"\n"},
	}
	for name, c := range refused {
		if _, _, _, err := yarnGates(mk(c[0], c[1], c[2]), false); code(err) != codeUnsupported {
			t.Errorf("%s: %v", name, err)
		}
	}
	if _, _, _, err := yarnGates(mk(good, "", ""), true); code(err) != codeUnsupported {
		t.Error("workspaces option accepted")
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
		_, _, _, err := yarnGates(mk(good, "", extra), false)
		if code(err) != codeUnsupported && code(err) != codeRejected {
			t.Errorf("%s: accepted (%v)", name, err)
		}
	}
	crlf := mk(good, "", "\n\"c@exec:./c.js\":\n  version: 0.0.0\n  resolution: \"c@exec:./c.js#./c.js::hash=0&locator=p\"\n")
	b, _ := os.ReadFile(filepath.Join(crlf, "yarn.lock"))
	if err := os.WriteFile(filepath.Join(crlf, "yarn.lock"), []byte(strings.ReplaceAll(string(b), "\n", "\r\n")), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, _, _, err := yarnGates(crlf, false); code(err) != codeUnsupported && code(err) != codeRejected {
		t.Errorf("CRLF: accepted (%v)", err)
	}
}
