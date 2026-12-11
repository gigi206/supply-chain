package closure

import (
	"crypto/sha1"
	"crypto/sha256"
	"crypto/sha512"
	"encoding/hex"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"closure/internal/common"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// yarn 1 by the real yarn (cadrage-yarn1-binaire.md, owner's decisions of 11/12/2026: « corepack (Reco.) », « closure clone
// (Reco.) », « Refuser l'ancêtre (Reco.) », « Forme actuelle (Reco.) »; design and its additif of 18:12:46Z and 18:16:44Z).

func TestIsYarn1ByYarn(t *testing.T) {
	reg := common.Entry{Type: "npm", Source: "registry", Yarn1: true, URL: common.S("https://registry.yarnpkg.com/x/-/x-1.0.0.tgz")}
	url := common.Entry{Type: "npm", Source: "url", Yarn1: true, URL: common.S("https://example.org/x.tgz")}
	git := common.Entry{Type: "npm", Source: "git", Yarn1: true, Repo: common.S("https://github.com/a/b.git"), Commit: common.S(strings.Repeat("c", 40))}
	file := common.Entry{Type: "npm", Source: "file", Yarn1: true}
	flat := common.Entry{Type: "npm", Source: "registry", Flat: true, URL: common.S("https://registry.npmjs.org/x/-/x-1.0.0.tgz")}
	for _, c := range []struct {
		n string
		e common.Entry
		w bool
	}{{"registry", reg, true}, {"url", url, true}, {"git", git, false}, {"file", file, false}, {"package-lock", flat, false}} {
		if g := IsYarn1ByYarn(c.e); g != c.w {
			t.Errorf("%s: %v, want %v", c.n, g, c.w)
		}
	}
}

func writeJSON(t *testing.T, f, s string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(f), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(f, []byte(s), 0o644); err != nil {
		t.Fatal(err)
	}
}

// TestYarn1Ancestor: decision « Refuser l'ancêtre » — any ancestor directory of the copy (resolved path) holding a package.json or
// a yarn.json with a "workspaces" key is refused, whatever its form; the copy's own manifest is not an ancestor.
func TestYarn1Ancestor(t *testing.T) {
	cases := []struct {
		n     string
		files map[string]string
		bad   string // "" : admitted; else the refusal names this file
	}{
		{"none", nil, ""},
		{"parent without workspaces", map[string]string{"a/package.json": `{"name": "x"}`}, ""},
		{"copy's own workspaces", map[string]string{"a/b/copy/package.json": `{"workspaces": ["p"]}`}, ""},
		{"package.json array", map[string]string{"a/package.json": `{"workspaces": ["autre/*"]}`}, "a/package.json"},
		{"package.json object without packages", map[string]string{"a/package.json": `{"workspaces": {"x": 1}}`}, "a/package.json"},
		{"yarn.json", map[string]string{"a/b/yarn.json": `{"workspaces": {"nohoist": []}}`}, "a/b/yarn.json"},
		{"unreadable ancestor manifest", map[string]string{"a/package.json": `{"workspaces": [`}, "a/package.json"},
	}
	for _, c := range cases {
		root := t.TempDir()
		copyDir := filepath.Join(root, "a", "b", "copy")
		if err := os.MkdirAll(copyDir, 0o755); err != nil {
			t.Fatal(err)
		}
		for f, s := range c.files {
			writeJSON(t, filepath.Join(root, f), s)
		}
		err := Yarn1Ancestor(copyDir)
		if c.bad == "" && err != nil {
			t.Errorf("%s: refused: %v", c.n, err)
		}
		if c.bad != "" && (err == nil || !strings.Contains(err.Error(), filepath.Join(root, c.bad))) {
			t.Errorf("%s: %v, want a refusal naming %s", c.n, err, c.bad)
		}
	}
	// a link to the copy: the ancestors are those of the resolved path
	root := t.TempDir()
	real := filepath.Join(root, "monorepo", "c")
	if err := os.MkdirAll(real, 0o755); err != nil {
		t.Fatal(err)
	}
	writeJSON(t, filepath.Join(root, "monorepo", "package.json"), `{"workspaces": ["c"]}`)
	link := filepath.Join(root, "ailleurs", "lien")
	if err := os.MkdirAll(filepath.Dir(link), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(real, link); err != nil {
		t.Fatal(err)
	}
	if err := Yarn1Ancestor(link); err == nil || !strings.Contains(err.Error(), "monorepo") {
		t.Errorf("link: %v, want a refusal naming the resolved ancestor", err)
	}
}

// TestYarn1MirrorName: the name yarn 1.22.22 gives a file of its offline mirror (cli.js, TarballFetcher.getTarballMirrorPath
// l. 63411 and RE_URL_NAME_MATCH l. 63347; GitFetcher.getTarballMirrorPath l. 89731).
func TestYarn1MirrorName(t *testing.T) {
	c40 := strings.Repeat("a", 40)
	for _, c := range []struct {
		u   string
		git bool
		w   string
	}{
		{"https://registry.yarnpkg.com/ansi-align/-/ansi-align-3.0.1.tgz", false, "ansi-align-3.0.1.tgz"},
		{"https://registry.yarnpkg.com/@colors/colors/-/colors-1.6.0.tgz", false, "@colors-colors-1.6.0.tgz"},
		{"https://registry.npmjs.org/@scope%2fname/-/name-1.0.0.tgz", false, "@scope-name-1.0.0.tgz"},
		{"https://registry.yarnpkg.com/x/-/x-1.0.0.tgz#" + c40, false, "x-1.0.0.tgz"},
		{"https://github.com/sindresorhus/camelcase/archive/2f1e273f.tar.gz#" + c40, false, "2f1e273f.tar.gz"},
		{"https://github.com/taylorhakes/fecha.git#" + c40, true, "fecha.git-" + c40},
	} {
		g, err := Yarn1MirrorName(c.u, c.git)
		if err != nil || g != c.w {
			t.Errorf("%s: %q, %v; want %q", c.u, g, err, c.w)
		}
	}
	if _, err := Yarn1MirrorName("https://example.org", false); err == nil {
		t.Error("no file name: admitted")
	}
}

func TestYarn1Args(t *testing.T) {
	g := strings.Join(Yarn1Args("/c"), " ")
	w := "yarn@1.22.22 install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile --ignore-scripts --cache-folder /c"
	if g != w {
		t.Errorf("%s\nwant %s", g, w)
	}
}

// TestYarn1Environ: the whole environment of yarn (design, section 5); nothing else of the caller's.
func TestYarn1Environ(t *testing.T) {
	t.Setenv("YARN_REGISTRY", "https://canari.invalid/")
	t.Setenv("npm_config_registry", "https://canari.invalid/")
	t.Setenv("HTTPS_PROXY", "http://canari.invalid:3128")
	t.Setenv("COREPACK_ENABLE_NETWORK", "1")
	t.Setenv("SSL_CERT_FILE", "/etc/ca.pem")
	t.Setenv("COREPACK_HOME", "/opt/corepack")
	want := map[string]string{
		"PATH": "/node/bin", "HOME": "/h", "COREPACK_HOME": "/opt/corepack", "COREPACK_ENABLE_NETWORK": "0",
		"COREPACK_ENABLE_PROJECT_SPEC": "0", "COREPACK_ENABLE_DOWNLOAD_PROMPT": "0", "COREPACK_ENV_FILE": "0",
		"YARN_IGNORE_PATH": "true", "YARN_IGNORE_SCRIPTS": "true", "YARN_CACHE_FOLDER": "/c", "YARN_YARN_OFFLINE_MIRROR": "/m",
		"YARN_YARN_OFFLINE_MIRROR_PRUNING": "false", "YARN_NETWORK_TIMEOUT": "600000", "NODE_USE_SYSTEM_CA": "1", "SSL_CERT_FILE": "/etc/ca.pem",
	}
	check := func(env []string, want map[string]string) {
		got := map[string]string{}
		for _, kv := range env {
			k, v, _ := strings.Cut(kv, "=")
			if _, dup := got[k]; dup {
				t.Errorf("%s twice", k)
			}
			got[k] = v
		}
		for k, v := range want {
			if got[k] != v {
				t.Errorf("%s=%q, want %q", k, got[k], v)
			}
		}
		for k := range got {
			if _, ok := want[k]; !ok {
				t.Errorf("unexpected %s", k)
			}
		}
	}
	check(Yarn1Environ("/node/bin", "/h", "/c", "/m"), want)
	// without COREPACK_HOME nor SSL_CERT_FILE: corepack's default under the caller's HOME, no SSL_CERT_FILE
	os.Unsetenv("COREPACK_HOME")
	os.Unsetenv("SSL_CERT_FILE")
	t.Setenv("HOME", "/appelant")
	want["COREPACK_HOME"] = "/appelant/.cache/node/corepack"
	delete(want, "SSL_CERT_FILE")
	check(Yarn1Environ("/node/bin", "/h", "/c", "/m"), want)
}

func sums(b []byte) common.Digests {
	a, s := sha1.Sum(b), sha512.Sum512(b)
	return common.Digests{{Alg: "sha1", Hex: hex.EncodeToString(a[:])}, {Alg: "sha512", Hex: hex.EncodeToString(s[:])}}
}

// TestYarn1Wanted: the expected files of the mirror, deduplicated (an npm alias gives two blocks with one resolved); two different
// addresses under one mirror name are refused before yarn.
func TestYarn1Wanted(t *testing.T) {
	x := Yarn1Want{Name: "x-1.0.0.tgz", Address: "https://registry.yarnpkg.com/x/-/x-1.0.0.tgz", Hashes: sums([]byte("x"))}
	w, err := Yarn1Wanted([]Yarn1Want{x, x})
	if err != nil || len(w) != 1 {
		t.Errorf("alias: %d, %v", len(w), err)
	}
	y := x
	y.Address = "https://example.org/autre/x-1.0.0.tgz"
	if _, err := Yarn1Wanted([]Yarn1Want{x, y}); err == nil || !strings.Contains(err.Error(), "x-1.0.0.tgz") {
		t.Errorf("collision: %v", err)
	}
	z := x
	z.Hashes = sums([]byte("z"))
	if _, err := Yarn1Wanted([]Yarn1Want{x, z}); err == nil {
		t.Error("same address, other digests: admitted")
	}
}

// TestYarn1Match: control of yarn's mirror after yarn (design, section 6), all or nothing for the package.
func TestYarn1Match(t *testing.T) {
	reg, u, g := []byte("registre"), []byte("url"), []byte("git archive")
	s256 := sha256.Sum256(u)
	us := common.Digests{sums(u)[0], {Alg: "sha256", Hex: hex.EncodeToString(s256[:])}} // sha1 of the lockfile and the supplement
	want := []Yarn1Want{
		{Name: "r-1.0.0.tgz", Address: "https://registry.yarnpkg.com/r/-/r-1.0.0.tgz", Hashes: sums(reg)},
		{Name: "u.tar.gz", Address: "https://example.org/u.tar.gz", Hashes: us},
		{Name: "g.git-c", Address: "https://example.org/g.git", Git: g},
	}
	good := func() map[string][]byte { return map[string][]byte{"r-1.0.0.tgz": reg, "u.tar.gz": u, "g.git-c": g} }
	if m, err := Yarn1Match(good(), want); err != nil || len(m) != 3 {
		t.Fatalf("good: %d, %v", len(m), err)
	}
	for _, c := range []struct {
		n   string
		mod func(map[string][]byte, []Yarn1Want) []Yarn1Want
		msg string
	}{
		{"extra file", func(f map[string][]byte, w []Yarn1Want) []Yarn1Want { f["autre.tgz"] = []byte("?"); return w }, "autre.tgz"},
		{"missing", func(f map[string][]byte, w []Yarn1Want) []Yarn1Want { delete(f, "u.tar.gz"); return w }, "u.tar.gz"},
		{"registry changed", func(f map[string][]byte, w []Yarn1Want) []Yarn1Want { f["r-1.0.0.tgz"] = []byte("autre"); return w }, "r-1.0.0.tgz"},
		{"git changed", func(f map[string][]byte, w []Yarn1Want) []Yarn1Want { f["g.git-c"] = []byte("autre"); return w }, "g.git-c"},
		{"sha1 only, no supplement", func(f map[string][]byte, w []Yarn1Want) []Yarn1Want {
			w2 := append([]Yarn1Want(nil), w...)
			w2[1].Hashes = common.Digests{sums(u)[0]}
			return w2
		}, "u.tar.gz"},
	} {
		f := good()
		w := c.mod(f, want)
		if _, err := Yarn1Match(f, w); err == nil || !strings.Contains(err.Error(), c.msg) {
			t.Errorf("%s: %v", c.n, err)
		}
	}
}

// TestGemFailLabel: the refusal of a gem invocation names its gems (bounded), not the first one only (« Laisser nommé », bundler,
// corrected at this change of the tool).
func TestGemFailLabel(t *testing.T) {
	its := func(n int) []gemItem {
		var r []gemItem
		for i := 0; i < n; i++ {
			r = append(r, gemItem{File: "g" + string(rune('a'+i)) + "-1.0.gem"})
		}
		return r
	}
	if g := gemFailLabel(its(1)); g != "ga-1.0.gem" {
		t.Errorf("1: %q", g)
	}
	if g := gemFailLabel(its(3)); g != "the invocation of ga-1.0.gem, gb-1.0.gem, gc-1.0.gem" {
		t.Errorf("3: %q", g)
	}
	if g := gemFailLabel(its(8)); g != "the invocation of ga-1.0.gem, gb-1.0.gem, gc-1.0.gem, gd-1.0.gem, ge-1.0.gem and 3 more" {
		t.Errorf("8: %q", g)
	}
}

// TestYarn1WeakRefusedBeforeYarn: an entry for yarn whose only digest is weak (sha1 of resolved) and that the supplement does not
// complete is refused in launch, before yarn runs (design: every refusal before yarn); with the supplement it goes to yarn.
func TestYarn1WeakRefusedBeforeYarn(t *testing.T) {
	u := "https://github.com/a/b/archive/c.tar.gz"
	e := common.Entry{Type: "npm", Name: "b", Version: common.S("1.0.0"), Source: "url", Yarn1: true, URL: common.S(u),
		Hashes: common.Digests{{Alg: "sha1", Hex: strings.Repeat("a", 40)}}}
	f := NewClosure(t.TempDir(), nil, false, Settings{}, pipNet{}, "")
	if _, err := f.one(e); err == nil || !strings.Contains(err.Error(), "no strong digest") {
		t.Errorf("without supplement: %v", err)
	}
	f = NewClosure(t.TempDir(), map[string]common.Digests{u: {{Alg: "sha256", Hex: strings.Repeat("b", 64)}}}, false, Settings{}, pipNet{}, "")
	x, err := f.one(e)
	if err != nil || len(x) != 1 || len(x[0].Hashes) != 2 {
		t.Errorf("with supplement: %v, %v", x, err)
	}
}

// TestFetchYarn1 runs Fetch on a yarn.lock v1 with testYarn1Runner standing for yarn: an https entry under an alias (mkdirp for
// an archive named camelcase) is written with the name of its archive, as closure's client wrote it (the oracle's component);
// a changed archive in yarn's mirror refuses the package, nothing of it written.
func TestFetchYarn1(t *testing.T) {
	a := tgz(t, "camelcase", "8.0.0", "MIT")
	u := "https://github.com/a/camelcase/archive/c.tar.gz"
	s1 := sha1.Sum(a)
	s256 := sha256.Sum256(a)
	src := t.TempDir()
	os.WriteFile(filepath.Join(src, "package.json"), []byte(`{"name": "p", "version": "1.0.0", "dependencies": {"mkdirp": "`+u+`"}}`), 0o644)
	os.WriteFile(filepath.Join(src, "yarn.lock"), []byte("# yarn lockfile v1\n\n\n\"mkdirp@"+u+"\":\n  version \"8.0.0\"\n  resolved \""+
		u+"#"+hex.EncodeToString(s1[:])+"\"\n"), 0o644)
	sup := map[string]common.Digests{u: {{Alg: "sha256", Hex: hex.EncodeToString(s256[:])}}}
	run := func(b []byte) (*Result, string) {
		testYarn1Runner = func(mirror string, mine []common.Entry) error {
			for _, e := range mine {
				n, err := Yarn1MirrorName(common.Val(e.URL), false)
				if err != nil {
					return err
				}
				if err := os.WriteFile(filepath.Join(mirror, n), b, 0o644); err != nil {
					return err
				}
			}
			return nil
		}
		t.Cleanup(func() { testYarn1Runner = nil })
		out := filepath.Join(t.TempDir(), "output")
		r, err := Fetch(src, out, []lockfiles.Package{{Type: "yarn", Path: "."}}, Options{Supplement: sup, Net: falsy{network.New(nil), nil}, Date: time.Unix(0, 0)})
		if err != nil {
			t.Fatal(err)
		}
		bom, _ := os.ReadFile(filepath.Join(out, "bom.json"))
		return r, string(bom)
	}
	r, bom := run(a)
	if len(r.F.Refusal) != 0 {
		t.Fatalf("refusals: %+v", r.F.Refusal)
	}
	if !strings.Contains(bom, "pkg:npm/camelcase@8.0.0") || strings.Contains(bom, "pkg:npm/mkdirp@") {
		t.Errorf("component not named after its archive (camelcase)")
	}
	changed := append([]byte(nil), a...)
	changed[len(changed)/2] ^= 1
	r, _ = run(changed)
	if len(r.F.Refusal) == 0 || len(r.F.RefusedEntries) != 1 {
		t.Fatalf("changed archive: refusals %+v", r.F.Refusal)
	}
	for _, x := range r.F.Refusal {
		if !strings.Contains(x.Reason, "sha256 digest mismatch") && !strings.Contains(x.Reason, "sha1 digest mismatch") {
			t.Errorf("refusal without the control's reason: %+v", x)
		}
	}
}
