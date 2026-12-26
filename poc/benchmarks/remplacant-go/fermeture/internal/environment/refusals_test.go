package environment

import (
	"bytes"
	"compress/gzip"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/digest"
	"closure/internal/lockfiles"
)

// Refusals never reached until then (cadrage-mutations.md, « 83 refus jamais atteints de cinq paquets »): each input is sound but for the
// flaw under test.

func refusedWith(t *testing.T, what string, err error, part string) {
	t.Helper()
	if err == nil || !strings.Contains(err.Error(), part) {
		t.Errorf("%s: refusal holding %q expected, got %v", what, part, err)
	}
}

// put writes files under dir, name then content.
func put(t *testing.T, dir string, files ...string) {
	t.Helper()
	for i := 0; i < len(files); i += 2 {
		p := filepath.Join(dir, files[i])
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(files[i+1]), 0o644); err != nil {
			t.Fatal(err)
		}
	}
}

func TestAptSourcesRefused(t *testing.T) {
	const in, sig = "-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA256\n\n", "-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n"
	const good, dist = "Origin: Debian\nComponents: main\n", "deps/deb/base/dists/trixie/"
	for _, c := range []struct {
		what, part string
		files      []string
	}{
		{"sound", "", []string{dist + "InRelease", in + good + sig, dist + "main/x", ""}},
		{"no dists", "without dists/", []string{"deps/deb/base/pool/x", ""}},
		{"two paragraphs", "unreadable", []string{dist + "InRelease", in + good + "\nOrigin: Other\n" + sig, dist + "main/x", ""}},
		{"no component", "without any component", []string{dist + "InRelease", in + good + sig}},
	} {
		out := t.TempDir()
		put(t, out, c.files...)
		err := aptSources(out, t.TempDir(), &Environment{})
		if c.part == "" {
			if err != nil {
				t.Fatal(err)
			}
			continue
		}
		refusedWith(t, c.what, err, c.part)
	}
}

func TestDnfReposRefused(t *testing.T) {
	out := t.TempDir()
	put(t, out, "deps/rpm/x86_64/baseos/a.rpm", "text")
	err := dnfRepos(out, t.TempDir(), []File{{Path: "rpm/x86_64/baseos/a.rpm", SHA256: digest.SHA256([]byte("text"))}}, &Environment{})
	refusedWith(t, "text named .rpm", err, "not an rpm file")
}

func TestRecheckRefused(t *testing.T) {
	out := t.TempDir()
	put(t, out, "deps/pip/a.whl", "right", "deps/pip/empty", "")
	right, empty := digest.SHA256([]byte("right")), digest.SHA256(nil)
	for _, f := range []File{{Path: "pip/a.whl", SHA256: right}, {Path: "pip/empty", SHA256: empty}} {
		if _, err := recheck(out, f); err != nil {
			t.Fatal(err)
		}
	}
	_, err := recheck(out, File{Path: "pip/a.whl", SHA256: empty})
	refusedWith(t, "file changed after the fetch", err, "sha256 differs from closure.json")
	// a missing file is not an empty one
	_, err = recheck(out, File{Path: "pip/missing", SHA256: empty})
	refusedWith(t, "missing file", err, "pip/missing: open")
}

// A link is refused even when closure.json lists it: its target may change after the check.
func TestPnpmStoreLinkRefused(t *testing.T) {
	out := t.TempDir()
	put(t, out, "deps/pnpm/store/a", "a")
	fs := []File{{Path: "pnpm/store/a"}, {Path: "pnpm/store/b"}}
	if err := pnpmStore(out, fs); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("a", filepath.Join(out, "deps", "pnpm", "store", "b")); err != nil {
		t.Fatal(err)
	}
	refusedWith(t, "listed link", pnpmStore(out, fs), "neither a file nor a folder")
}

func TestPrepareNotEmptyRefused(t *testing.T) {
	out, work := t.TempDir(), t.TempDir()
	put(t, out, "closure.json", `{"files": []}`)
	if _, err := Prepare(out, t.TempDir()); err != nil {
		t.Fatal(err)
	}
	put(t, work, "left", "")
	_, err := Prepare(out, work)
	refusedWith(t, "work directory in use", err, "work directory not empty")
}

func TestInjectRefused(t *testing.T) {
	out, src := t.TempDir(), t.TempDir()
	const url = "https://registry.yarnpkg.com/a/-/a-1.0.0.tgz"
	const lock = "# yarn lockfile v1\n\n\na@^1.0.0:\n  version \"1.0.0\"\n  resolved \"" + url + "#0123\"\n"
	put(t, out, "deps/npm/a.tgz", "a", "closure.json", `{"files": [{"path": "npm/a.tgz", "url": "`+url+`", "sha256": "`+digest.SHA256([]byte("a"))+`"}]}`)
	put(t, src, "v1/yarn.lock", lock, "again/yarn.lock", lock, "again/yarn.lock.before-closure", "the original", "berry/yarn.lock", "__metadata:\n  version: 8\n")
	run := func(p string) ([]Injection, error) {
		return Inject(out, src, []lockfiles.Package{{Type: "yarn", Path: p}})
	}
	if r, err := run("v1"); err != nil || len(r) != 1 || r[0].Replaced != 1 {
		t.Fatalf("%v %v", r, err)
	}
	_, err := run("berry")
	refusedWith(t, "yarn 2+", err, "yarn 2+: injection not covered")
	_, err = run("again")
	refusedWith(t, "original already kept", err, "lockfile already rewritten?")
	if b, _ := os.ReadFile(filepath.Join(src, "again", "yarn.lock.before-closure")); string(b) != "the original" {
		t.Errorf("the original kept alongside was overwritten: %q", b)
	}
}

func TestUnpackCrateUnreadableRefused(t *testing.T) {
	err := unpackCrate([]byte("text, not a gzip stream"), "x-1.0.0", t.TempDir(), "abc")
	refusedWith(t, "not gzip", err, "x-1.0.0.crate: gzip")
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	z.Write(bytes.Repeat([]byte("not a tar "), 60))
	z.Close()
	err = unpackCrate(b.Bytes(), "x-1.0.0", t.TempDir(), "abc")
	refusedWith(t, "not a tar", err, "x-1.0.0.crate: archive/tar")
}
