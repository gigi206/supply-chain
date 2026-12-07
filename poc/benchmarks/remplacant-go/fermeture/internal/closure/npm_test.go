package closure

import (
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"closure/internal/common"
	"closure/internal/format/jsonstrict"
	"closure/internal/value"
)

func jsonObj(t *testing.T, s string) *value.Object {
	t.Helper()
	v, err := jsonstrict.Unmarshal([]byte(s))
	if err != nil {
		t.Fatal(err)
	}
	return v.(*value.Object)
}

// TestNpmTriplets: one value per field, the first positive one, or for negations only the first of the fixed order (never the
// host's); one empty triplet without platform entries (cadrage-npm-binaire.md, amendments of the design).
func TestNpmTriplets(t *testing.T) {
	p := jsonObj(t, `{"": {}, "node_modules/a": {"os": ["darwin"], "cpu": ["arm64"]},
		"node_modules/b": {"os": ["linux", "darwin"], "cpu": ["x64"], "libc": ["musl"]},
		"node_modules/c": {"os": ["!win32"]}, "node_modules/d": {"cpu": ["!x64", "!arm"]},
		"node_modules/e": {"os": ["darwin"], "cpu": ["arm64"]}, "node_modules/f": {}}`)
	got, err := NpmTriplets(p)
	want := [][3]string{{"", "arm64", ""}, {"darwin", "arm64", ""}, {"linux", "", ""}, {"linux", "x64", "musl"}}
	if err != nil || !reflect.DeepEqual(got, want) {
		t.Errorf("triplets: %v %v", got, err)
	}
	if got, _ := NpmTriplets(jsonObj(t, `{"": {}, "node_modules/x": {}}`)); !reflect.DeepEqual(got, [][3]string{{}}) {
		t.Errorf("no platform entry: %v", got)
	}
	all := []string{}
	for _, v := range npmOrder["libc"] {
		all = append(all, `"!`+v+`"`)
	}
	if _, err := NpmTriplets(jsonObj(t, `{"node_modules/x": {"libc": [`+strings.Join(all, ",")+`]}}`)); err == nil {
		t.Error("every value negated: accepted")
	}
	if _, err := NpmTriplets(jsonObj(t, `{"node_modules/x": {"os": [3]}}`)); err == nil {
		t.Error("unreadable os: accepted")
	}
}

func TestNpmAuthLineAndSRI(t *testing.T) {
	if l := NpmAuthLine("https://127.0.0.1:18483/prefixe/", "Yjpj"); l != "//127.0.0.1:18483/prefixe/:_auth=Yjpj" {
		t.Errorf("auth line: %s", l)
	}
	if l := NpmAuthLine("https://n.example.org/repository/npm", "Yjpj"); l != "//n.example.org/repository/npm/:_auth=Yjpj" {
		t.Errorf("auth line without final /: %s", l)
	}
	s, err := NpmSRI(common.Digests{{Alg: "sha256", Hex: "9d6515ba7b6278c7000000000000000000000000000000000000000000000000"}, {Alg: "sha1", Hex: "00"}})
	if err != nil || !strings.HasPrefix(s, "sha256-nWUVuntieMcAAAA") {
		t.Errorf("sri: %s %v", s, err)
	}
	if _, err := NpmSRI(common.Digests{{Alg: "md5", Hex: "00"}}); err == nil {
		t.Error("md5 only: accepted")
	}
}

func TestNpmGitSpec(t *testing.T) {
	for s, want := range map[string]bool{"github:chalk/chalk": true, "git+https://h/r.git#npm/x": true, "chalk/chalk": true,
		"https://github.com/m/m/archive/v1.tar.gz": true, "^4.2.3": false, "4.2.0": false, "npm:fecha@^4.2.2": false,
		"NPM:x@1": false, "file:../x": false, "": false, "*": false, ">=1.0.0 <2.0.0": false} {
		if npmGitSpec(s) != want {
			t.Errorf("%q: %v", s, !want)
		}
	}
}

// TestNpmCopy: the copy holds the package.json files of the root and of the workspaces without scripts, the lockfile, the
// tarball of a file: entry, and nothing else (no .npmrc, no sources); git specs are emptied in package.json and lockfile.
func TestNpmCopy(t *testing.T) {
	src := t.TempDir()
	w := func(p, s string) {
		if err := os.MkdirAll(filepath.Dir(filepath.Join(src, p)), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(src, p), []byte(s), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	w("app/package.json", `{"name": "app", "scripts": {"preinstall": "touch x"}, "dependencies": {"g": "github:o/g", "r": "^1.0.0"}, "workspaces": ["ws"]}`)
	w("app/ws/package.json", `{"name": "ws", "scripts": {"prepare": "touch y"}, "devDependencies": {"g": "git+https://h/o/g.git#abc"}}`)
	w("app/.npmrc", "registry=https://evil.example.org/\n")
	w("app/index.js", "x")
	w("app/vendor/t.tgz", "tgz")
	w("app/package-lock.json", `{"lockfileVersion": 3, "packages": {"": {"name": "app", "dependencies": {"g": "github:o/g", "r": "^1.0.0"}},
		"ws": {"devDependencies": {"g": "git+https://h/o/g.git#abc"}}, "node_modules/ws": {"resolved": "ws", "link": true},
		"node_modules/t": {"resolved": "file:vendor/t.tgz"}}}`)
	root := filepath.Join(t.TempDir(), "src")
	c, err := makeNpmCopy(src, "app", root)
	if err != nil {
		t.Fatal(err)
	}
	c.emptySpecs()
	if err := c.write(); err != nil {
		t.Fatal(err)
	}
	var files []string
	_ = filepath.WalkDir(root, func(p string, d os.DirEntry, err error) error {
		if err == nil && !d.IsDir() {
			r, _ := filepath.Rel(root, p)
			files = append(files, r)
		}
		return nil
	})
	if want := []string{"app/package-lock.json", "app/package.json", "app/vendor/t.tgz", "app/ws/package.json"}; !reflect.DeepEqual(files, want) {
		t.Errorf("files of the copy: %v", files)
	}
	for _, f := range []string{"app/package.json", "app/ws/package.json", "app/package-lock.json"} {
		b, _ := os.ReadFile(filepath.Join(root, f))
		if strings.Contains(string(b), "scripts") || strings.Contains(string(b), "github:") || strings.Contains(string(b), "git+") {
			t.Errorf("%s: %s", f, b)
		}
		if f == "app/package.json" && !strings.Contains(string(b), `"r": "^1.0.0"`) {
			t.Errorf("registry spec changed: %s", b)
		}
	}
}

// TestNpmGitArchiveQuoted: the file:// URL of a local archive is percent-encoded (a space, "#" and "%" in the output path).
func TestNpmGitArchiveQuoted(t *testing.T) {
	if u := "file://" + common.Quote("/s o#r%t/0-abc.tgz", "/"); u != "file:///s%20o%23r%25t/0-abc.tgz" {
		t.Errorf("file URL: %s", u)
	}
}

func TestIsNpmByNpm(t *testing.T) {
	u := "https://registry.npmjs.org/a/-/a-1.0.0.tgz"
	c := "abc"
	emb := common.Embedded
	for name, x := range map[string]struct {
		e    common.Entry
		want bool
	}{
		"registre, package-lock": {common.Entry{Type: "npm", Source: "registry", URL: &u, Flat: true}, true},
		"https, package-lock":    {common.Entry{Type: "npm", Source: "url", URL: &u, Flat: true}, true},
		"yarn 1 ou pnpm":         {common.Entry{Type: "npm", Source: "registry", URL: &u}, false},
		"git":                    {common.Entry{Type: "npm", Source: "git", Commit: &c, Flat: true}, false},
		"incluse (inBundle)":     {common.Entry{Type: "npm", Source: "registry", Pattern: &emb, Flat: true}, false},
		"sans adresse":           {common.Entry{Type: "npm", Source: "registry", Flat: true}, false},
		"local":                  {common.Entry{Type: "npm", Source: "local", Flat: true}, false},
	} {
		if IsNpmByNpm(x.e) != x.want {
			t.Errorf("%s: %v", name, !x.want)
		}
	}
}

func TestNpmOutput(t *testing.T) {
	out := "npm error code E401\nnpm error at /o/.tmp-npm/0/src/x\nnpm error A complete log of this run can be found in: /o/.tmp-npm/0/cache/_logs/2026-x.log\n"
	if g := npmOutput(out, "/o/.tmp-npm/0"); g != "npm error code E401\nnpm error at <tmp>/src/x\n" {
		t.Errorf("%q", g)
	}
}

func TestSameOrigin(t *testing.T) {
	for _, c := range []struct {
		a, b string
		want bool
	}{{"https://n.example.org/autre/x.tgz", "https://n.example.org/repository/npm/", true},
		{"https://N.example.org:443/x", "https://n.example.org/repository/", true},
		{"https://n.example.org:8443/x", "https://n.example.org/repository/", false},
		{"https://m.example.org/x", "https://n.example.org/repository/", false}} {
		if sameOrigin(c.a, c.b) != c.want {
			t.Errorf("%s %s: %v", c.a, c.b, !c.want)
		}
	}
}

// TestNpmSpecsInstalled: Hermeto's rule empties the git spec of an installed package's dependency too (node_modules entry).
func TestNpmSpecsInstalled(t *testing.T) {
	c := &npmCopy{lock: jsonObj(t, `{"packages": {"": {"dependencies": {"a": "^1.0.0"}},
		"node_modules/a": {"version": "1.0.0", "dependencies": {"g": "github:o/g#abc", "r": "^2.0.0"}, "optionalDependencies": {"h": "https://h/x.tgz"}}}}`),
		pjs: map[string]*value.Object{}}
	c.emptySpecs()
	p := c.lock.Get("packages").(*value.Object).Get("node_modules/a").(*value.Object)
	d := p.Get("dependencies").(*value.Object)
	if d.Get("g") != "" || d.Get("r") != "^2.0.0" || p.Get("optionalDependencies").(*value.Object).Get("h") != "" {
		t.Errorf("installed package's specs: %v %v", d.Get("g"), d.Get("r"))
	}
}

func TestNpmURLCheck(t *testing.T) {
	for u, ok := range map[string]bool{"https://github.com/a/b.tgz": true, "https://codeload.github.com:443/a": true,
		"http://registry.npmjs.org/a/-/a-1.tgz": false, "https://u@h/a.tgz": false, "https://h:8443/a.tgz": false} {
		if (NpmURLCheck(u) == nil) != ok {
			t.Errorf("%s: %v", u, !ok)
		}
	}
}
