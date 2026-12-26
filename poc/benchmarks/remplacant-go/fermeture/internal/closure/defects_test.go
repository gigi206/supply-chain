package closure

import (
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"closure/internal/common"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// The seventeen defects (cadrage-dix-sept-defauts.md).

// A file of the PyPI index with an expected digest and an unreadable name entered whatever the settings; without an expected digest,
// the index may hold anything.
func TestPypiIndexFileUnreadable(t *testing.T) {
	a, b := strings.Repeat("a", 64), strings.Repeat("b", 64)
	files := func(sha, more string) ([]common.Entry, error) {
		net := fakeNet{"https://pypi.org/simple/x/": []byte(`{"files": [{"filename": "x-1.0.tar.gz", "url": "https://files.pythonhosted.org/packages/x-1.0.tar.gz", "hashes": {"sha256": "` + a +
			`"}}, {` + more + `"hashes": {"sha256": "` + sha + `"}}]}`)}
		e := func(s string) common.Entry {
			return entry(t, "pypi", "x", "1.0", "registry", common.Opts{Hashes: common.Digests{{Alg: "sha256", Hex: s}}})
		}
		return pypiFiles([]common.Entry{e(a), e(b)}, false, nil, net)
	}
	const url = `"url": "https://files.pythonhosted.org/packages/x-1.0-py3-none-any.whl", `
	for _, c := range [][2]string{{url, "index: unreadable filename"}, {url + `"filename": 3, `, "index: unreadable filename"}, {url + `"filename": "", `, "index: unreadable filename"},
		{`"filename": "x-1.0.zip", `, "index: unreadable url"}, {`"filename": "x-1.0.zip", "url": 3, `, "index: unreadable url"}} {
		_, err := files(b, c[0])
		refusal(t, err, c[1])
		if r, err := files(strings.Repeat("c", 64), c[0]); err != nil || len(r) != 1 {
			t.Errorf("%s without an expected digest: %v %v", c[0], r, err)
		}
	}
}

// Sources at the root hold every settings file.
func TestSettingsUnderRootSourcesRefused(t *testing.T) {
	f := put(t, filepath.Join(t.TempDir(), "settings.json"), `{}`)
	if _, err := ReadSettings(f, t.TempDir()); err != nil {
		t.Fatal(err)
	}
	_, err := ReadSettings(f, "/")
	refusal(t, err, "settings placed in the project sources")
}

// npm's package is all or nothing: the first archive is written, the second cannot be, none counts as fetched.
func TestNpmPackageAllOrNothing(t *testing.T) {
	a, b := tgz(t, "a", "1.0.0", "MIT"), tgz(t, "b", "1.0.0", "MIT")
	src := project(t, a, b)
	by := map[string]common.Entry{}
	archives := map[string][]byte{}
	for n, x := range map[string][]byte{"a": a, "b": b} {
		u := "https://registry.npmjs.org/" + n + "/-/" + n + "-1.0.0.tgz"
		e := entry(t, "npm", n, "1.0.0", "registry", common.Opts{URL: common.S(u), Hashes: sums(x)[1:]})
		e.Flat = true
		by[npmKey(e)], archives[u] = e, x
	}
	fakeNpm(t, archives)
	for _, blocked := range []string{"a", "b"} { // whatever the order
		f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
		if _, err := f.Write("npm/"+blocked+"-1.0.0.tgz", []byte("other"), "", nil, nil); err != nil {
			t.Fatal(err)
		}
		r, err := f.npmDownloads(src, []lockfiles.Package{{Type: "npm", Path: "."}}, by, Options{})
		if err != nil || len(r.failed) != 2 || len(r.written) != 0 || len(f.Refusal) != 1 {
			t.Errorf("%s blocked: written %v, failed %v, refusals %v, %v", blocked, r.written, r.failed, f.Refusal, err)
		}
	}
}

// entryRefused checks that an entry of a refused package stays in the SBOM, refused with the package's reason, once.
func entryRefused(t *testing.T, what string, r *Result, purl, why string) {
	t.Helper()
	listed, inSBOM := 0, 0
	for _, x := range r.F.Refusal {
		if x.Purl == purl && x.Reason == why {
			listed++
		}
	}
	for _, c := range r.Model.Components {
		if c.Purl == purl && slices.Contains(c.Props, [2]string{"supply-chain:not-closed", why}) {
			inSBOM++
		}
	}
	if listed != 1 || inSBOM != 1 {
		t.Errorf("%s: %s refused (%s) %d times in the list, %d in the SBOM: %+v", what, purl, why, listed, inSBOM, r.F.Refusal)
	}
}

// The modules of a package that go could not download left the SBOM without a word, unlike npm's or cargo's entries.
func TestGoModulesOfRefusedPackageReported(t *testing.T) {
	const m, x, y = "pkg:golang/example.org/m", "pkg:golang/example.org/x@v1.0.0", "pkg:golang/example.org/y@v1.0.0"
	const pack = "gomod: package " + m + " refused: "
	src := t.TempDir()
	h := " h1:" + strings.Repeat("A", 43) + "=\n"
	put(t, filepath.Join(src, "go.mod"), "module example.org/m\n\ngo 1.21\n\nrequire (\n\texample.org/x v1.0.0\n\texample.org/y v1.0.0\n)\n")
	sums := "example.org/x v1.0.0" + h + "example.org/x v1.0.0/go.mod" + h + "example.org/y v1.0.0/go.mod" + h
	put(t, filepath.Join(src, "go.sum"), sums+"example.org/y v1.0.0"+h)
	d := t.TempDir()
	t.Setenv("PATH", d)
	r := fetched(t, src, "gomod", Options{})
	for _, p := range []string{x, y} {
		entryRefused(t, "no go", r, p, pack+"gomod: go not found in PATH")
	}
	// go names the module at fault: its own reason, the package's for the other
	script(t, filepath.Join(d, "go"), `echo '{"Path": "example.org/x", "Version": "v1.0.0", "Error": "403 Forbidden"}'; exit 1`+"\n")
	r = fetched(t, src, "gomod", Options{})
	entryRefused(t, "failing go", r, x, "go mod download: 403 Forbidden")
	entryRefused(t, "failing go", r, y, pack+"go mod download: 403 Forbidden")
	if len(r.F.Refusal) != 2 {
		t.Errorf("failing go: %+v", r.F.Refusal)
	}
	put(t, filepath.Join(src, "go.sum"), sums) // y without its archive line: go does not run
	r = fetched(t, src, "gomod", Options{})
	entryRefused(t, "module without its archive line", r, x, pack+"another module of the package is refused, go did not run")
	entryRefused(t, "module without its archive line", r, y, "required by go.mod, no archive digest in go.sum")
}

func TestYarnEntriesOfRefusedPackageReported(t *testing.T) {
	const pack = "yarn 2+: package pkg:npm/p refused: "
	src := t.TempDir()
	put(t, filepath.Join(src, "package.json"), `{"name": "p", "packageManager": "yarn@4.18.0", "dependencies": {"x": "1.0.0", "y": "1.0.0"}}`)
	block := func(n, more string) string {
		return "\n\"" + n + "@npm:1.0.0\":\n  version: 1.0.0\n  resolution: \"" + n + "@npm:1.0.0\"\n" + more + "  languageName: node\n  linkType: hard\n"
	}
	sum := "  checksum: 10c0/" + strings.Repeat("a", 128) + "\n"
	lock := func(y string) {
		put(t, filepath.Join(src, "yarn.lock"), yarnLockHead+"\n\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  dependencies:\n    x: \"npm:1.0.0\"\n    y: \"npm:1.0.0\"\n  languageName: unknown\n  linkType: soft\n"+
			block("x", sum)+block("y", y))
	}
	fakeYarn(t, "4.18.0", "exit 1")
	lock(sum)
	r := fetched(t, src, "yarn", Options{})
	for _, p := range []string{"pkg:npm/x@1.0.0", "pkg:npm/y@1.0.0"} {
		entryRefused(t, "failing yarn", r, p, pack+"yarn install failed (exit status 1): ")
	}
	lock("  conditions: os=darwin\n") // no checksum, no supplement: yarn does not run
	r = fetched(t, src, "yarn", Options{})
	entryRefused(t, "entry without digest", r, "pkg:npm/x@1.0.0", pack+"another entry of yarn.lock is refused, yarn did not run")
	entryRefused(t, "entry without digest", r, "pkg:npm/y@1.0.0", "no digest, conditional package")
}

// A workspace is one run of go: the modules of its other members are refused with it.
func TestGoWorkspaceMembersRefusedTogether(t *testing.T) {
	src := t.TempDir()
	h := " h1:" + strings.Repeat("A", 43) + "=\n"
	put(t, filepath.Join(src, "go.work"), "go 1.21\n\nuse (\n\t./a\n\t./b\n)\n")
	for n, x := range map[string]string{"a": "x", "b": "y"} {
		put(t, filepath.Join(src, n, "go.mod"), "module example.org/"+n+"\n\ngo 1.21\n\nrequire example.org/"+x+" v1.0.0\n")
		put(t, filepath.Join(src, n, "go.sum"), "example.org/"+x+" v1.0.0"+h+"example.org/"+x+" v1.0.0/go.mod"+h)
	}
	t.Setenv("PATH", t.TempDir())
	r, err := Fetch(src, filepath.Join(t.TempDir(), "output"), []lockfiles.Package{{Type: "gomod", Path: "a"}, {Type: "gomod", Path: "b"}}, Options{Net: falsy{network.New(nil), nil}})
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range []string{"pkg:golang/example.org/x@v1.0.0", "pkg:golang/example.org/y@v1.0.0"} {
		n := 0
		for _, x := range r.F.RefusedEntries {
			if common.Purl(x.Entry) == p {
				n++
			}
		}
		if n != 1 {
			t.Errorf("%s refused %d times: %+v", p, n, r.F.Refusal)
		}
	}
}
