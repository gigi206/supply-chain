package closure

import (
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/common"
	"closure/internal/lockfiles"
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
