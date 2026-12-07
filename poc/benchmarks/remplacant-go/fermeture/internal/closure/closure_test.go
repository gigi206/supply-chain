package closure

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/sha512"
	"encoding/base64"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
	"closure/internal/network"
	"closure/internal/sbom"
)

// falsy is a fake network: addresses are served from a table; everything else is refused like a 404.
type falsy struct {
	network.Downloader
	files map[string][]byte
}

func (f falsy) Get(u, accept string) ([]byte, error) {
	if err := f.Check(u); err != nil {
		return nil, err
	}
	if b, ok := f.files[u]; ok {
		return b, nil
	}
	r := common.Refuse("%s: 404", u)
	r.Code = 404
	return nil, r
}

func tgz(t *testing.T, name, version, license string) []byte {
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	w := tar.NewWriter(z)
	pj := []byte(`{"name": "` + name + `", "version": "` + version + `", "license": "` + license + `"}`)
	w.WriteHeader(&tar.Header{Name: "package/package.json", Mode: 0o644, Size: int64(len(pj)), Typeflag: tar.TypeReg})
	w.Write(pj)
	w.Close()
	z.Close()
	return b.Bytes()
}

func sri(b []byte) string {
	s := sha512.Sum512(b)
	return "sha512-" + base64.StdEncoding.EncodeToString(s[:])
}

func project(t *testing.T, a, b []byte) string {
	src := t.TempDir()
	os.WriteFile(filepath.Join(src, "package.json"), []byte(`{"name": "p", "version": "1.0.0", "dependencies": {"a": "1.0.0"}, "devDependencies": {"b": "1.0.0"}}`), 0o644)
	lock := map[string]any{"name": "p", "version": "1.0.0", "lockfileVersion": 3, "packages": map[string]any{
		"":               map[string]any{"name": "p", "version": "1.0.0", "dependencies": map[string]any{"a": "1.0.0"}, "devDependencies": map[string]any{"b": "1.0.0"}},
		"node_modules/a": map[string]any{"version": "1.0.0", "resolved": "https://registry.npmjs.org/a/-/a-1.0.0.tgz", "integrity": sri(a)},
		"node_modules/b": map[string]any{"version": "1.0.0", "resolved": "https://registry.npmjs.org/b/-/b-1.0.0.tgz", "integrity": sri(b), "dev": true},
	}}
	j, _ := json.Marshal(lock)
	os.WriteFile(filepath.Join(src, "package-lock.json"), j, 0o644)
	return src
}

// fakeNpm stands for the real npm in the unit tests (testNpmRunner): it serves each archive from a map, checks it as npm does
// (EINTEGRITY: the whole package fails) and returns it with closure's proof.
func fakeNpm(t *testing.T, archives map[string][]byte) {
	t.Helper()
	testNpmRunner = func(mine []common.Entry) ([]npmFile, error) {
		var r []npmFile
		for _, e := range mine {
			b, ok := archives[common.Val(e.URL)]
			if !ok {
				return nil, common.Refuse("npm: %d archive(s) of the lockfile not in npm's cache after every triplet: %s", 1, common.Purl(e))
			}
			proof, err := digest.Verify(b, e.Hashes)
			if err != nil {
				return nil, common.Refuse("npm ci [  ] failed (code 1): npm error code EINTEGRITY")
			}
			r = append(r, npmFile{b, proof})
		}
		return r, nil
	}
	t.Cleanup(func() { testNpmRunner = nil })
}

func TestFetchNpmCleanAndTampered(t *testing.T) {
	a, b := tgz(t, "a", "1.0.0", "MIT"), tgz(t, "b", "1.0.0", "Apache-2.0")
	src := project(t, a, b)
	tampered := append([]byte(nil), b...)
	tampered[len(tampered)/2] ^= 1
	// sound: both archives written flat, with npm's digest as proof
	fakeNpm(t, map[string][]byte{"https://registry.npmjs.org/a/-/a-1.0.0.tgz": a, "https://registry.npmjs.org/b/-/b-1.0.0.tgz": b})
	ok := filepath.Join(t.TempDir(), "output")
	r, err := Fetch(src, ok, []lockfiles.Package{{Type: "npm", Path: "."}}, Options{Net: falsy{network.New(nil), nil}, Date: time.Unix(0, 0)})
	if err != nil {
		t.Fatal(err)
	}
	for _, n := range []string{"a-1.0.0.tgz", "b-1.0.0.tgz"} {
		if _, err := os.Stat(filepath.Join(ok, "deps", "npm", n)); err != nil {
			t.Fatalf("sound archive not written: %v", err)
		}
	}
	if len(r.F.Refusal) != 0 {
		t.Fatalf("refusals: %+v", r.F.Refusal)
	}
	// tampered: npm refuses the package (all or nothing), nothing of it is written
	fakeNpm(t, map[string][]byte{"https://registry.npmjs.org/a/-/a-1.0.0.tgz": a, "https://registry.npmjs.org/b/-/b-1.0.0.tgz": tampered})
	output := filepath.Join(t.TempDir(), "output")
	r, err = Fetch(src, output, []lockfiles.Package{{Type: "npm", Path: "."}}, Options{Net: falsy{network.New(nil), nil}, Date: time.Unix(0, 0)})
	if err != nil {
		t.Fatal(err)
	}
	for _, n := range []string{"a-1.0.0.tgz", "b-1.0.0.tgz"} {
		if _, err := os.Stat(filepath.Join(output, "deps", "npm", n)); err == nil {
			t.Fatalf("archive of a refused package written: %s", n)
		}
	}
	// the package's refusal, and each of its two entries refused with it (kept in the SBOM, not closed)
	if len(r.F.Refusal) != 3 || len(r.F.RefusedEntries) != 2 {
		t.Fatalf("refusals expected on the package and its entries: %+v", r.F.Refusal)
	}
	for _, x := range r.F.Refusal {
		if !strings.Contains(x.Reason, "EINTEGRITY") {
			t.Errorf("refusal without the reason of the package: %+v", x)
		}
	}
	has := func(dir string, xs ...string) {
		bom, _ := os.ReadFile(filepath.Join(dir, "bom.json"))
		for _, x := range xs {
			if !strings.Contains(string(bom), strings.ReplaceAll(x, "\n    ", "\n   ")) && !strings.Contains(string(bom), x) {
				t.Errorf("%s/bom.json without %s", filepath.Base(filepath.Dir(dir)), x)
			}
		}
	}
	has(ok, `"scope": "required"`, `"expression": "MIT"`, `"expression": "Apache-2.0"`)
	has(output, `"supply-chain:closure-complete",
    "value": "no"`, `"supply-chain:not-closed"`)
	spdx, _ := os.ReadFile(filepath.Join(ok, "bom.spdx.json"))
	if !strings.Contains(string(spdx), "RUNTIME_DEPENDENCY_OF") || !strings.Contains(string(spdx), `"created": "1970-01-01T00:00:00Z"`) {
		t.Errorf("SPDX without a typed edge or without the given date")
	}
}

func TestNonEmptyOutputRefused(t *testing.T) {
	src := project(t, []byte("a"), []byte("b"))
	output := t.TempDir()
	os.WriteFile(filepath.Join(output, "x"), nil, 0o644)
	if _, err := Fetch(src, output, []lockfiles.Package{{Type: "npm", Path: "."}}, Options{Net: falsy{network.New(nil), nil}}); err == nil {
		t.Fatal("non-empty output accepted")
	}
}

// Entries of source "file" (cadrage-chemins-file.md, F3 and F4): plain relative path, then confined to the source root.
func TestReadFileEntries(t *testing.T) {
	npmCase := func(t *testing.T, resolved string) error {
		src := t.TempDir()
		sub := filepath.Join(src, "sub")
		os.MkdirAll(sub, 0o755)
		os.MkdirAll(filepath.Join(src, "voisin"), 0o755)
		os.Symlink("/etc", filepath.Join(sub, "lien"))
		// the archive exists, with the lockfile's digest (existence and digest: TestFileEntriesExistenceAndDigests)
		os.WriteFile(filepath.Join(sub, "x-1.0.0.tgz"), []byte("archive"), 0o644)
		os.WriteFile(filepath.Join(src, "voisin", "x-1.0.0.tgz"), []byte("archive"), 0o644)
		dep := map[string]any{"x": resolved}
		pj, _ := json.Marshal(map[string]any{"name": "t", "version": "1.0.0", "dependencies": dep})
		os.WriteFile(filepath.Join(sub, "package.json"), pj, 0o644)
		lk, _ := json.Marshal(map[string]any{"name": "t", "version": "1.0.0", "lockfileVersion": 3, "requires": true,
			"packages": map[string]any{"": map[string]any{"name": "t", "version": "1.0.0", "dependencies": dep},
				"node_modules/x": map[string]any{"version": "1.0.0", "resolved": resolved, "integrity": sri([]byte("archive"))}}})
		os.WriteFile(filepath.Join(sub, "package-lock.json"), lk, 0o644)
		_, err := Read(src, []lockfiles.Package{{Type: "npm", Path: "sub"}})
		return err
	}
	for _, r := range []string{"file:x-1.0.0.tgz", "file:../voisin/x-1.0.0.tgz", "file:./x-1.0.0.tgz"} {
		if err := npmCase(t, r); err != nil {
			t.Errorf("%s refused: %v", r, err)
		}
	}
	for _, r := range []string{"file:../../hors/x.tgz", "file:///etc/passwd", "file://hote/x.tgz", "./../../x.tgz", "file:~/x.tgz",
		"file:%2e%2e/x.tgz", "file:..%2fx.tgz", `file:..\x.tgz`, "file:lien/passwd", "file:a//x.tgz", "file:"} {
		if err := npmCase(t, r); err == nil {
			t.Errorf("%s accepted", r)
		} else if !strings.Contains(err.Error(), "outside the sources") && !strings.Contains(err.Error(), "plain relative form") {
			t.Errorf("%s refused for another reason: %v", r, err)
		} else {
			t.Logf("%s: %v", r, err)
		}
	}
	// uv: a path source outside the root
	src := t.TempDir()
	os.MkdirAll(filepath.Join(src, "p"), 0o755)
	os.WriteFile(filepath.Join(src, "p", "uv.lock"), []byte("version = 1\n\n[[package]]\nname = \"a\"\nversion = \"1.0\"\n"+
		"source = { path = \"../../hors/a-1.0.tar.gz\" }\nsdist = { hash = \"sha256:"+strings.Repeat("0", 64)+"\" }\n"), 0o644)
	if _, err := Read(src, []lockfiles.Package{{Type: "uv", Path: "p"}}); err == nil || !strings.Contains(err.Error(), "outside the sources") {
		t.Errorf("uv path outside the root: %v", err)
	}
	// poetry (no corpus lockfile carries a file source): admitted in the root, refused outside
	for url, admitted := range map[string]bool{"dist/a-1.0.tar.gz": true, "../../hors/a-1.0.tar.gz": false, "/etc/passwd": false} {
		src := t.TempDir()
		os.MkdirAll(filepath.Join(src, "p"), 0o755)
		os.MkdirAll(filepath.Join(src, "p", "dist"), 0o755)
		os.WriteFile(filepath.Join(src, "p", "dist", "a-1.0.tar.gz"), []byte("sdist"), 0o644)
		os.WriteFile(filepath.Join(src, "p", "poetry.lock"), []byte("[[package]]\nname = \"a\"\nversion = \"1.0\"\n"+
			"files = []\n\n[package.source]\ntype = \"file\"\nurl = \""+url+"\"\n\n[metadata]\nlock-version = \"2.0\"\n"), 0o644)
		_, err := Read(src, []lockfiles.Package{{Type: "poetry", Path: "p"}})
		if admitted && err != nil {
			t.Errorf("poetry %s refused: %v", url, err)
		}
		if !admitted && (err == nil || !(strings.Contains(err.Error(), "outside the sources") || strings.Contains(err.Error(), "plain relative form"))) {
			t.Errorf("poetry %s: %v", url, err)
		}
	}
}

// TestFileEntriesExistenceAndDigests: a file entry kept in the root must exist, and every digest of the lockfile must match it
// (cadrage-file-racine.md, G6).
func TestFileEntriesExistenceAndDigests(t *testing.T) {
	// real npm archives: the yarn 1 reader reads the name in a file entry's archive
	good, other := tgz(t, "x", "1.0.0", "MIT"), tgz(t, "x", "1.0.0", "ISC")
	sha1Of := func(b []byte) string { h, _ := digest.Hex("sha1", b); return h }
	sha256Of := func(b []byte) string { h, _ := digest.Hex("sha256", b); return h }
	// prepare sets the sources up (src/p is the package), writes the lockfile and reads it
	read := func(t *testing.T, typ, lockName, lock string, prepare func(p string)) error {
		src := t.TempDir()
		p := filepath.Join(src, "p")
		os.MkdirAll(p, 0o755)
		if typ == "npm" || typ == "yarn" {
			os.WriteFile(filepath.Join(p, "package.json"), []byte(`{"name": "t", "version": "1.0.0", "dependencies": {"x": "file:x-1.0.0.tgz"}}`), 0o644)
		}
		prepare(p)
		os.WriteFile(filepath.Join(p, lockName), []byte(lock), 0o644)
		_, err := Read(src, []lockfiles.Package{{Type: typ, Path: "p"}})
		return err
	}
	npmLock := func(integrity string) string {
		lk, _ := json.Marshal(map[string]any{"name": "t", "version": "1.0.0", "lockfileVersion": 3, "requires": true,
			"packages": map[string]any{"": map[string]any{"name": "t", "version": "1.0.0", "dependencies": map[string]any{"x": "file:x-1.0.0.tgz"}},
				"node_modules/x": map[string]any{"version": "1.0.0", "resolved": "file:x-1.0.0.tgz", "integrity": integrity}}})
		return string(lk)
	}
	yarnLock := func(sha1, integrity string) string {
		s := "# yarn lockfile v1\n\n\n\"x@file:x-1.0.0.tgz\":\n  version \"1.0.0\"\n  resolved \"file:x-1.0.0.tgz#" + sha1 + "\"\n"
		if integrity != "" {
			s += "  integrity " + integrity + "\n"
		}
		return s
	}
	uvLock := func(sha256 string) string {
		return "version = 1\n\n[[package]]\nname = \"a\"\nversion = \"1.0\"\nsource = { path = \"x-1.0.0.tgz\" }\nsdist = { hash = \"sha256:" + sha256 + "\" }\n"
	}
	poetryLock := "[[package]]\nname = \"a\"\nversion = \"1.0\"\nfiles = []\n\n[package.source]\ntype = \"file\"\nurl = \"x-1.0.0.tgz\"\n\n[metadata]\nlock-version = \"2.0\"\n"
	file := func(b []byte) func(string) {
		return func(p string) { os.WriteFile(filepath.Join(p, "x-1.0.0.tgz"), b, 0o644) }
	}
	dir := func(p string) { os.MkdirAll(filepath.Join(p, "x-1.0.0.tgz"), 0o755) }
	none := func(string) {}
	cases := []struct {
		name, typ, lockName, lock string
		prepare                   func(string)
		refusal                   string // "" : admitted
	}{
		{"npm sha512 right", "npm", "package-lock.json", npmLock(sri(good)), file(good), ""},
		{"npm missing", "npm", "package-lock.json", npmLock(sri(good)), none, "local file missing"},
		{"npm sha512 wrong", "npm", "package-lock.json", npmLock(sri(good)), file(other), "sha512 digest mismatch"},
		{"npm directory with a digest", "npm", "package-lock.json", npmLock(sri(good)), dir, "is a directory"},
		{"npm named pipe", "npm", "package-lock.json", npmLock(sri(good)), func(p string) { syscall.Mkfifo(filepath.Join(p, "x-1.0.0.tgz"), 0o644) },
			"neither a file nor a directory"},
		{"npm internal link to a right archive", "npm", "package-lock.json", npmLock(sri(good)), func(p string) {
			os.MkdirAll(filepath.Join(p, "vrai"), 0o755)
			os.WriteFile(filepath.Join(p, "vrai", "x.tgz"), good, 0o644)
			os.Symlink("vrai/x.tgz", filepath.Join(p, "x-1.0.0.tgz"))
		}, ""},
		{"npm internal link to a wrong archive", "npm", "package-lock.json", npmLock(sri(good)), func(p string) {
			os.WriteFile(filepath.Join(p, "autre.tgz"), other, 0o644)
			os.Symlink("autre.tgz", filepath.Join(p, "x-1.0.0.tgz"))
		}, "sha512 digest mismatch"},
		{"yarn 1 sha1 only, right", "yarn", "yarn.lock", yarnLock(sha1Of(good), ""), file(good), ""},
		{"yarn 1 sha1 only, wrong", "yarn", "yarn.lock", yarnLock(sha1Of(other), ""), file(good), "sha1 digest mismatch"},
		{"yarn 1 sha1 right, sha512 wrong", "yarn", "yarn.lock", yarnLock(sha1Of(good), sri(other)), file(good), "sha512 digest mismatch"},
		{"uv sha256 right", "uv", "uv.lock", uvLock(sha256Of(good)), file(good), ""},
		{"uv sha256 wrong", "uv", "uv.lock", uvLock(sha256Of(other)), file(good), "sha256 digest mismatch"},
		{"uv missing", "uv", "uv.lock", uvLock(sha256Of(good)), none, "local file missing"},
		{"poetry (no digest read) present", "poetry", "poetry.lock", poetryLock, file(good), ""},
		{"poetry directory without a digest", "poetry", "poetry.lock", poetryLock, dir, ""},
		{"poetry missing", "poetry", "poetry.lock", poetryLock, none, "local file missing"},
	}
	for _, c := range cases {
		err := read(t, c.typ, c.lockName, c.lock, c.prepare)
		switch {
		case c.refusal == "" && err != nil:
			t.Errorf("%s: refused: %v", c.name, err)
		case c.refusal != "" && err == nil:
			t.Errorf("%s: admitted", c.name)
		case c.refusal != "" && !strings.Contains(err.Error(), c.refusal):
			t.Errorf("%s: refused for another reason: %v", c.name, err)
		case err != nil:
			t.Logf("%s: %v", c.name, err)
		}
	}
}

// TestLocalEntriesConfined: a local entry of uv, poetry, pipfile, composer or bundler must name a plain path that stays in the
// sources (cadrage-local-racine.md); absence is not checked; npm, pnpm and yarn confine their own paths (unchanged)
func TestLocalEntriesConfined(t *testing.T) {
	lock := map[string]func(path string) (string, string){
		"uv": func(path string) (string, string) {
			return "uv.lock", "version = 1\n\n[[package]]\nname = \"lib\"\nversion = \"1.0\"\nsource = { editable = \"" + path + "\" }\n\n" +
				"[[package]]\nname = \"p\"\nversion = \"1.0\"\nsource = { virtual = \".\" }\ndependencies = [{ name = \"lib\" }]\n"
		},
		"poetry": func(path string) (string, string) {
			return "poetry.lock", "[[package]]\nname = \"lib\"\nversion = \"1.0\"\nfiles = []\n\n[package.source]\ntype = \"directory\"\nurl = \"" +
				path + "\"\n\n[metadata]\nlock-version = \"2.0\"\n"
		},
		"pipfile": func(path string) (string, string) {
			b, _ := json.Marshal(map[string]any{"_meta": map[string]any{"pipfile-spec": 6}, "default": map[string]any{"lib": map[string]any{"path": path}}, "develop": map[string]any{}})
			return "Pipfile.lock", string(b)
		},
		"composer": func(path string) (string, string) {
			b, _ := json.Marshal(map[string]any{"packages": []any{map[string]any{"name": "t/lib", "version": "1.0", "dist": map[string]any{"type": "path", "url": path}}}, "packages-dev": []any{}})
			return "composer.lock", string(b)
		},
		"bundler": func(path string) (string, string) {
			return "Gemfile.lock", "PATH\n  remote: " + path + "\n  specs:\n    lib (1.0)\n\nGEM\n  remote: https://rubygems.org/\n  specs:\n\n" +
				"PLATFORMS\n  ruby\n\nDEPENDENCIES\n  lib!\n\nBUNDLED WITH\n   2.5.0\n"
		},
	}
	// sources: src/p is the package, src/p/lib a directory, src/p/lien a link to the outside, outside src: hors
	read := func(t *testing.T, typ, path string) error {
		d := t.TempDir()
		src, p := filepath.Join(d, "src"), filepath.Join(d, "src", "p")
		os.MkdirAll(filepath.Join(p, "lib"), 0o755)
		os.MkdirAll(filepath.Join(d, "hors"), 0o755)
		os.Symlink("../../hors", filepath.Join(p, "lien"))
		os.WriteFile(filepath.Join(p, "Gemfile"), []byte("gem 'lib'\n"), 0o644)
		name, text := lock[typ](strings.ReplaceAll(path, "@HORS@", filepath.Join(d, "hors")))
		os.WriteFile(filepath.Join(p, name), []byte(text), 0o644)
		_, err := Read(src, []lockfiles.Package{{Type: typ, Path: "p"}})
		return err
	}
	for _, typ := range []string{"uv", "poetry", "pipfile", "composer", "bundler"} {
		for _, c := range []struct{ path, why string }{
			{"lib", ""}, {"./lib", ""}, {".", ""}, {"absent", ""}, {"lib/../lib", ""}, {"..", ""}, // ".." from src/p is the root itself
			{"../../hors", "path outside the sources"}, {"lien", "path outside the sources"}, {"../..", "path outside the sources"},
			{"@HORS@", "plain relative form"}, {"", "plain relative form"}, {"~/x", "plain relative form"}, {"a//b", "plain relative form"},
		} {
			err := read(t, typ, c.path)
			switch {
			case c.why == "" && err != nil:
				t.Errorf("%s %q refused: %v", typ, c.path, err)
			case c.why != "" && (err == nil || !strings.Contains(err.Error(), c.why)):
				t.Errorf("%s %q: %v, expected %q", typ, c.path, err, c.why)
			}
		}
	}
	// composer's metapackage marker is not a path; a Pipfile entry without a path is refused by the reader since
	// cadrage-pipfile-formes.md (it was admitted as local before)
	d := t.TempDir()
	os.MkdirAll(filepath.Join(d, "p"), 0o755)
	b, _ := json.Marshal(map[string]any{"packages": []any{map[string]any{"name": "t/m", "version": "1.0", "type": "metapackage"}}, "packages-dev": []any{}})
	os.WriteFile(filepath.Join(d, "p", "composer.lock"), b, 0o644)
	if _, err := Read(d, []lockfiles.Package{{Type: "composer", Path: "p"}}); err != nil {
		t.Errorf("metapackage refused: %v", err)
	}
	b, _ = json.Marshal(map[string]any{"_meta": map[string]any{"pipfile-spec": 6}, "default": map[string]any{"y": map[string]any{"editable": true}}, "develop": map[string]any{}})
	os.WriteFile(filepath.Join(d, "p", "Pipfile.lock"), b, 0o644)
	if _, err := Read(d, []lockfiles.Package{{Type: "pipfile", Path: "p"}}); err == nil || !strings.Contains(err.Error(), "unexpected form") {
		t.Errorf("Pipfile entry without a path: %v, expected \"unexpected form\"", err)
	}
}

// TestPipfileForms: each entry form of Pipfile.lock (cadrage-pipfile-formes.md). Only git, version, path alone and file alone are
// read; file is a "url" entry for an http(s) URL with a host, a "file" entry otherwise (checkFile confines and verifies it).
func TestPipfileForms(t *testing.T) {
	archive := []byte("archive x-1.0\n")
	good := "sha256:" + digest.SHA256(archive)
	bad := "sha256:" + strings.Repeat("0", 64)
	commit := strings.Repeat("0123456789", 4)
	read := func(t *testing.T, section string, entry map[string]any) ([]common.Entry, error) {
		d := t.TempDir()
		os.MkdirAll(filepath.Join(d, "p", "lib"), 0o755)
		os.MkdirAll(filepath.Join(d, "p", "dist"), 0o755)
		os.WriteFile(filepath.Join(d, "p", "dist", "x-1.0.tar.gz"), archive, 0o644)
		lock := map[string]any{"_meta": map[string]any{"pipfile-spec": 6}, "default": map[string]any{}, "develop": map[string]any{}}
		lock[section].(map[string]any)["x"] = entry
		b, _ := json.Marshal(lock)
		os.WriteFile(filepath.Join(d, "p", "Pipfile.lock"), b, 0o644)
		r, err := Read(d, []lockfiles.Package{{Type: "pipfile", Path: "p"}})
		if err != nil {
			return nil, err
		}
		return r.Entries, nil
	}
	for _, c := range []struct {
		section string
		entry   map[string]any
		source  string // expected source, or "" for a refusal
		url     string
		dev     bool
		why     string
	}{
		{"default", map[string]any{"version": "==1.0", "hashes": []any{good}}, "registry", "", false, ""},
		{"default", map[string]any{"editable": true, "path": "lib"}, "local", "lib", false, ""},
		{"default", map[string]any{"git": "https://example.org/x.git", "ref": commit}, "git", "", false, ""},
		{"default", map[string]any{"file": "https://example.org/x-1.0.tar.gz", "hashes": []any{good}}, "url", "https://example.org/x-1.0.tar.gz", false, ""},
		{"develop", map[string]any{"file": "https://example.org/x-1.0.tar.gz", "hashes": []any{good}}, "url", "https://example.org/x-1.0.tar.gz", true, ""},
		{"default", map[string]any{"file": "https://example.org/x-1.0.tar.gz"}, "url", "https://example.org/x-1.0.tar.gz", false, ""},
		{"default", map[string]any{"file": "http://example.org/x-1.0.tar.gz", "hashes": []any{good}}, "url", "http://example.org/x-1.0.tar.gz", false, ""},
		{"default", map[string]any{"file": "dist/x-1.0.tar.gz", "hashes": []any{good}}, "file", "dist/x-1.0.tar.gz", false, ""},
		{"default", map[string]any{"file": "dist/x-1.0.tar.gz", "hashes": []any{bad}}, "", "", false, "digest mismatch"},
		{"default", map[string]any{"file": "../../x-1.0.tar.gz", "hashes": []any{good}}, "", "", false, "path outside the sources"},
		{"default", map[string]any{"file": "file:///x-1.0.tar.gz"}, "", "", false, "plain relative form"},
		{"default", map[string]any{"file": "https:///x-1.0.tar.gz"}, "", "", false, "plain relative form"},
		{"default", map[string]any{"file": "dist/absent.tar.gz"}, "", "", false, "local file missing"},
		{"default", map[string]any{"file": "https://example.org/x-1.0.tar.gz", "hashes": []any{good, bad}}, "", "", false, "several digests"},
		{"default", map[string]any{"file": "https://example.org/x-1.0.tar.gz", "hashes": good}, "", "", false, "unreadable digests"},
		{"default", map[string]any{"file": "https://example.org/x-1.0.tar.gz", "path": "lib"}, "", "", false, "unexpected form"},
		{"default", map[string]any{"file": 1}, "", "", false, "unexpected form"},
		{"default", map[string]any{"path": 1}, "", "", false, "unexpected form"},
		{"default", map[string]any{"hg": "https://example.org/x", "ref": commit}, "", "", false, "unexpected form"},
		{"default", map[string]any{}, "", "", false, "unexpected form"},
		{"default", map[string]any{"markers": "python_version >= '3'"}, "", "", false, "unexpected form"},
		{"default", map[string]any{"index": "pypi"}, "", "", false, "unexpected form"},
	} {
		es, err := read(t, c.section, c.entry)
		switch {
		case c.source == "" && (err == nil || !strings.Contains(err.Error(), c.why)):
			t.Errorf("%v: %v, expected %q", c.entry, err, c.why)
		case c.source != "" && err != nil:
			t.Errorf("%v refused: %v", c.entry, err)
		case c.source != "" && (len(es) != 1 || es[0].Source != c.source || common.Val(es[0].URL) != c.url || common.A(es[0].Props, "dev") != c.dev):
			t.Errorf("%v: %+v, expected source %s, url %q, dev %v", c.entry, es, c.source, c.url, c.dev)
		}
	}
}

// TestLocalEntriesDev: a local entry of Pipfile, composer or poetry (and poetry's file entry) keeps its section's dev property,
// as the other entries of these readers do; none in a production section (cadrage-local-dev.md)
func TestLocalEntriesDev(t *testing.T) {
	poetry := func(group, typ, url string) string {
		return "[[package]]\nname = \"lib\"\nversion = \"1.0\"\n" + group + "\nfiles = []\n\n[package.source]\ntype = \"" + typ +
			"\"\nurl = \"" + url + "\"\n\n[metadata]\nlock-version = \"2.1\"\n"
	}
	composer := func(section string, p map[string]any) string {
		l := map[string]any{"packages": []any{}, "packages-dev": []any{}}
		l[section] = []any{p}
		b, _ := json.Marshal(l)
		return string(b)
	}
	pipfile := func(section string) string {
		l := map[string]any{"_meta": map[string]any{"pipfile-spec": 6}, "default": map[string]any{}, "develop": map[string]any{}}
		l[section].(map[string]any)["lib"] = map[string]any{"editable": true, "path": "lib"}
		b, _ := json.Marshal(l)
		return string(b)
	}
	path := map[string]any{"name": "t/lib", "version": "1.0", "dist": map[string]any{"type": "path", "url": "lib"}}
	meta := map[string]any{"name": "t/lib", "version": "1.0", "type": "metapackage"}
	for _, c := range []struct {
		typ, file, text, source string
		dev                     bool
	}{
		{"pipfile", "Pipfile.lock", pipfile("develop"), "local", true},
		{"pipfile", "Pipfile.lock", pipfile("default"), "local", false},
		{"composer", "composer.lock", composer("packages-dev", path), "local", true},
		{"composer", "composer.lock", composer("packages", path), "local", false},
		{"composer", "composer.lock", composer("packages-dev", meta), "local", true},
		{"composer", "composer.lock", composer("packages", meta), "local", false},
		{"poetry", "poetry.lock", poetry(`groups = ["dev"]`, "directory", "lib"), "local", true},
		{"poetry", "poetry.lock", poetry(`groups = ["main"]`, "directory", "lib"), "local", false},
		{"poetry", "poetry.lock", poetry(`category = "dev"`, "directory", "lib"), "local", true},
		{"poetry", "poetry.lock", poetry(`groups = ["dev"]`, "file", "lib-1.0.tar.gz"), "file", true},
		{"poetry", "poetry.lock", poetry(`groups = ["main"]`, "file", "lib-1.0.tar.gz"), "file", false},
	} {
		d := t.TempDir()
		os.MkdirAll(filepath.Join(d, "p", "lib"), 0o755)
		os.WriteFile(filepath.Join(d, "p", "lib-1.0.tar.gz"), []byte("x\n"), 0o644)
		os.WriteFile(filepath.Join(d, "p", c.file), []byte(c.text), 0o644)
		r, err := Read(d, []lockfiles.Package{{Type: c.typ, Path: "p"}})
		switch {
		case err != nil:
			t.Errorf("%s %s: %v", c.typ, c.text, err)
		case len(r.Entries) != 1 || r.Entries[0].Source != c.source || common.A(r.Entries[0].Props, "dev") != c.dev:
			t.Errorf("%s %s: %+v, expected source %s, dev %v", c.typ, c.text, r.Entries, c.source, c.dev)
		}
	}
}

// TestLocalEntriesDevJS: a local package taken as a dependency keeps the dev its reader computes for the other entries; the root
// and workspaces never do (cadrage-local-dev-js.md). npm, pnpm and yarn 4 lockfiles written offline by npm 10.9.4, pnpm 12.26.0
// and yarn 4.18.0 (banc/verrous_local_dev_js.sh); yarn 1 written by hand (not installed).
// yarn4Workspaces: root p and workspaces a and b, b in the devDependencies of a; yarn.lock written by yarn 4.18.0 itself
// (chapter LOCAL DEV JS, verrous_local_dev_js.sh).
var yarn4Workspaces = map[string]string{
	"package.json":            "{\n  \"name\": \"p\",\n  \"version\": \"1.0.0\",\n  \"packageManager\": \"yarn@4.18.0\",\n  \"workspaces\": [\n    \"packages/*\"\n  ]\n}\n",
	"yarn.lock":               "# This file is generated by running \"yarn install\" inside your project.\n# Manual changes might be lost - proceed with caution!\n\n__metadata:\n  version: 10\n  cacheKey: 10c0\n\n\"a@workspace:packages/a\":\n  version: 0.0.0-use.local\n  resolution: \"a@workspace:packages/a\"\n  dependencies:\n    b: \"workspace:^\"\n  languageName: unknown\n  linkType: soft\n\n\"b@workspace:^, b@workspace:packages/b\":\n  version: 0.0.0-use.local\n  resolution: \"b@workspace:packages/b\"\n  languageName: unknown\n  linkType: soft\n\n\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  languageName: unknown\n  linkType: soft\n",
	".yarnrc.yml":             "nodeLinker: node-modules\nenableGlobalCache: false\nenableTelemetry: false\n",
	"packages/a/package.json": "{\n  \"name\": \"a\",\n  \"version\": \"1.0.0\",\n  \"devDependencies\": {\n    \"b\": \"workspace:^\"\n  }\n}\n",
	"packages/b/package.json": "{\n  \"name\": \"b\",\n  \"version\": \"1.0.0\"\n}\n",
}

func TestLocalEntriesDevJS(t *testing.T) {
	for _, c := range []struct {
		name, typ string
		files     map[string]string
		dev       []string
	}{
		{"npm", "npm", map[string]string{
			"package.json":         "{\"name\": \"p\", \"version\": \"1.0.0\", \"dependencies\": {\"prodlib\": \"file:prodlib\"}, \"devDependencies\": {\"devlib\": \"file:devlib\"}}\n",
			"package-lock.json":    "{\n  \"name\": \"p\",\n  \"version\": \"1.0.0\",\n  \"lockfileVersion\": 3,\n  \"requires\": true,\n  \"packages\": {\n    \"\": {\n      \"name\": \"p\",\n      \"version\": \"1.0.0\",\n      \"dependencies\": {\n        \"prodlib\": \"file:prodlib\"\n      },\n      \"devDependencies\": {\n        \"devlib\": \"file:devlib\"\n      }\n    },\n    \"devlib\": {\n      \"version\": \"1.0.0\",\n      \"dev\": true\n    },\n    \"node_modules/devlib\": {\n      \"resolved\": \"devlib\",\n      \"link\": true\n    },\n    \"node_modules/prodlib\": {\n      \"resolved\": \"prodlib\",\n      \"link\": true\n    },\n    \"prodlib\": {\n      \"version\": \"1.0.0\"\n    }\n  }\n}\n",
			"prodlib/package.json": "{\"name\": \"prodlib\", \"version\": \"1.0.0\"}\n",
			"devlib/package.json":  "{\"name\": \"devlib\", \"version\": \"1.0.0\"}\n",
		}, []string{"devlib"}},
		{"npm-ws", "npm", map[string]string{
			"package.json":            "{\"name\": \"p\", \"version\": \"1.0.0\", \"workspaces\": [\"packages/*\"]}\n",
			"package-lock.json":       "{\n  \"name\": \"p\",\n  \"version\": \"1.0.0\",\n  \"lockfileVersion\": 3,\n  \"requires\": true,\n  \"packages\": {\n    \"\": {\n      \"name\": \"p\",\n      \"version\": \"1.0.0\",\n      \"workspaces\": [\n        \"packages/*\"\n      ]\n    },\n    \"node_modules/a\": {\n      \"resolved\": \"packages/a\",\n      \"link\": true\n    },\n    \"node_modules/b\": {\n      \"resolved\": \"packages/b\",\n      \"link\": true\n    },\n    \"packages/a\": {\n      \"version\": \"1.0.0\",\n      \"devDependencies\": {\n        \"b\": \"1.0.0\"\n      }\n    },\n    \"packages/b\": {\n      \"version\": \"1.0.0\"\n    }\n  }\n}\n",
			"packages/a/package.json": "{\"name\": \"a\", \"version\": \"1.0.0\", \"devDependencies\": {\"b\": \"1.0.0\"}}\n",
			"packages/b/package.json": "{\"name\": \"b\", \"version\": \"1.0.0\"}\n",
		}, []string{}},
		{"pnpm", "pnpm", map[string]string{
			"package.json":         "{\"name\": \"p\", \"version\": \"1.0.0\", \"dependencies\": {\"prodlib\": \"file:prodlib\"}, \"devDependencies\": {\"devlib\": \"file:devlib\"}}\n",
			"pnpm-lock.yaml":       "lockfileVersion: '9.0'\n\nsettings:\n  autoInstallPeers: true\n  excludeLinksFromLockfile: false\n\nimporters:\n\n  .:\n    dependencies:\n      prodlib:\n        specifier: file:prodlib\n        version: file:prodlib\n    devDependencies:\n      devlib:\n        specifier: file:devlib\n        version: file:devlib\n\npackages:\n\n  devlib@file:devlib:\n    resolution: {directory: devlib, type: directory}\n\n  prodlib@file:prodlib:\n    resolution: {directory: prodlib, type: directory}\n\nsnapshots:\n\n  devlib@file:devlib: {}\n\n  prodlib@file:prodlib: {}\n",
			"prodlib/package.json": "{\"name\": \"prodlib\", \"version\": \"1.0.0\"}\n",
			"devlib/package.json":  "{\"name\": \"devlib\", \"version\": \"1.0.0\"}\n",
		}, []string{"devlib"}},
		{"yarn4", "yarn", map[string]string{
			"package.json":         "{\n  \"name\": \"p\",\n  \"version\": \"1.0.0\",\n  \"packageManager\": \"yarn@4.18.0\",\n  \"dependencies\": {\n    \"prodlib\": \"portal:prodlib\"\n  },\n  \"devDependencies\": {\n    \"devfile\": \"file:devfile\",\n    \"devlib\": \"link:devlib\"\n  }\n}\n",
			"yarn.lock":            "# This file is generated by running \"yarn install\" inside your project.\n# Manual changes might be lost - proceed with caution!\n\n__metadata:\n  version: 10\n  cacheKey: 10c0\n\n\"devfile@file:devfile::locator=p%40workspace%3A.\":\n  version: 1.0.0\n  resolution: \"devfile@file:devfile#devfile::hash=b5633e&locator=p%40workspace%3A.\"\n  checksum: 10c0/15c8824838dfbf19c7a7f7ac738b86d2c3ab33756d787b63861be982ca4247bc27ea56e2682b577fd658b8e060ff2111632f3fb7d956392987f99ac3ab54707e\n  languageName: node\n  linkType: hard\n\n\"devlib@link:devlib::locator=p%40workspace%3A.\":\n  version: 0.0.0-use.local\n  resolution: \"devlib@link:devlib::locator=p%40workspace%3A.\"\n  languageName: node\n  linkType: soft\n\n\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  dependencies:\n    devfile: \"file:devfile\"\n    devlib: \"link:devlib\"\n    prodlib: \"portal:prodlib\"\n  languageName: unknown\n  linkType: soft\n\n\"prodlib@portal:prodlib::locator=p%40workspace%3A.\":\n  version: 0.0.0-use.local\n  resolution: \"prodlib@portal:prodlib::locator=p%40workspace%3A.\"\n  languageName: node\n  linkType: soft\n",
			".yarnrc.yml":          "nodeLinker: node-modules\nenableGlobalCache: false\nenableTelemetry: false\n",
			"prodlib/package.json": "{\"name\": \"prodlib\", \"version\": \"1.0.0\"}\n",
			"devlib/package.json":  "{\"name\": \"devlib\", \"version\": \"1.0.0\"}\n",
			"devfile/package.json": "{\"name\": \"devfile\", \"version\": \"1.0.0\"}\n",
		}, []string{"devlib", "devfile"}},
		{"yarn4-ws", "yarn", yarn4Workspaces, []string{}},
		{"yarn1", "yarn", map[string]string{
			"package.json":         "{\"name\": \"p\", \"version\": \"1.0.0\", \"dependencies\": {\"prodlib\": \"link:prodlib\"}, \"devDependencies\": {\"devlib\": \"link:devlib\"}}\n",
			"yarn.lock":            "# THIS IS AN AUTOGENERATED FILE. DO NOT EDIT THIS FILE DIRECTLY.\n# yarn lockfile v1\n\n\n\"devlib@link:devlib\":\n  version \"0.0.0\"\n  uid \"\"\n\n\"prodlib@link:prodlib\":\n  version \"0.0.0\"\n  uid \"\"\n",
			"prodlib/package.json": "{\"name\": \"prodlib\", \"version\": \"1.0.0\"}\n",
			"devlib/package.json":  "{\"name\": \"devlib\", \"version\": \"1.0.0\"}\n",
		}, []string{"devlib"}},
	} {
		d := t.TempDir()
		for f, text := range c.files {
			os.MkdirAll(filepath.Dir(filepath.Join(d, f)), 0o755)
			os.WriteFile(filepath.Join(d, f), []byte(text), 0o644)
		}
		r, err := Read(d, []lockfiles.Package{{Type: c.typ, Path: "."}})
		if err != nil {
			t.Errorf("%s: %v", c.name, err)
			continue
		}
		var got []string
		locals := 0
		for _, e := range r.Entries {
			if e.Source != "local" {
				continue
			}
			locals++
			if common.A(e.Props, "dev") {
				got = append(got, e.Name)
			}
		}
		sort.Strings(got)
		want := append([]string(nil), c.dev...)
		sort.Strings(want)
		if strings.Join(got, ",") != strings.Join(want, ",") || locals < 3 {
			t.Errorf("%s: dev on %v (%d local entries), expected %v", c.name, got, locals, want)
		}
	}
}

// yarn4Nested: root p, workspace a, and c, a workspace declared by a (not by the root) and in its devDependencies; yarn.lock
// written by yarn 4.18.0 itself (install --mode update-lockfile, without network).
var yarn4Nested = map[string]string{
	"package.json":              "{\n  \"name\": \"p\",\n  \"version\": \"1.0.0\",\n  \"packageManager\": \"yarn@4.18.0\",\n  \"workspaces\": [\n    \"packages/*\"\n  ]\n}\n",
	"packages/a/package.json":   "{\n  \"name\": \"a\",\n  \"version\": \"1.0.0\",\n  \"workspaces\": [\n    \"c\"\n  ],\n  \"devDependencies\": {\n    \"c\": \"workspace:^\"\n  }\n}\n",
	"packages/a/c/package.json": "{\n  \"name\": \"c\",\n  \"version\": \"1.0.0\"\n}\n",
	"yarn.lock":                 "# This file is generated by running \"yarn install\" inside your project.\n# Manual changes might be lost - proceed with caution!\n\n__metadata:\n  version: 10\n  cacheKey: 10c0\n\n\"a@workspace:packages/a\":\n  version: 0.0.0-use.local\n  resolution: \"a@workspace:packages/a\"\n  dependencies:\n    c: \"workspace:^\"\n  languageName: unknown\n  linkType: soft\n\n\"c@workspace:^, c@workspace:packages/a/c\":\n  version: 0.0.0-use.local\n  resolution: \"c@workspace:packages/a/c\"\n  languageName: unknown\n  linkType: soft\n\n\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  languageName: unknown\n  linkType: soft\n",
	".yarnrc.yml":               "nodeLinker: node-modules\nenableGlobalCache: false\nenableTelemetry: false\n",
}

// TestYarnWorkspacesOption: the workspaces option of yarn 2+ (cadrage-yarn-workspaces.md, owner's answer of 06/12): a workspace
// kept by the option is a project, never dev; one left out but reached only by devDependencies is dev, as in Hermeto; without
// the option nothing changes (no workspace is dev).
func TestYarnWorkspacesOption(t *testing.T) {
	dirs := map[string]string{}
	for name, files := range map[string]map[string]string{"flat": yarn4Workspaces, "nested": yarn4Nested} {
		d := t.TempDir()
		for f, text := range files {
			os.MkdirAll(filepath.Dir(filepath.Join(d, f)), 0o755)
			os.WriteFile(filepath.Join(d, f), []byte(text), 0o644)
		}
		dirs[name] = d
	}
	for _, c := range []struct {
		src  string
		ws   []string
		want string // name(dev) of the entries, sorted
	}{
		{"flat", nil, "a b p"},
		{"flat", []string{"a"}, "a b(dev)"},
		{"flat", []string{"a", "b"}, "a b"},
		{"flat", []string{"b"}, "b"},
		// without the option nothing changes, even for a workspace the root does not declare
		{"nested", nil, "a c p"},
		{"nested", []string{"a"}, "a c(dev)"},
		{"nested", []string{"c"}, "c"},
	} {
		r, err := Read(dirs[c.src], []lockfiles.Package{{Type: "yarn", Path: ".", Options: lockfiles.Options{Workspaces: c.ws, AWorkspaces: c.ws != nil}}})
		if err != nil {
			t.Fatalf("%s %v: %v", c.src, c.ws, err)
		}
		var got []string
		for _, e := range r.Entries {
			n := e.Name
			if common.A(e.Props, "dev") {
				n += "(dev)"
			}
			got = append(got, n)
		}
		sort.Strings(got)
		if strings.Join(got, " ") != c.want {
			t.Errorf("%s %v: %v, expected %s", c.src, c.ws, got, c.want)
		}
	}
}

// TestGenericExtended: the closure-1.0 generic lockfile (cadrage-generic.md, H2, H3, H4, H7). Every key is checked, the declared
// identity reaches the entry and the SBOM, and the same lockfile in version 1.0 (without the extended field) is accepted.
func TestGenericExtended(t *testing.T) {
	const sum = "sha256:7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e"
	url := "  - download_url: https://example.org/x-1.0.tgz\n    checksum: \"" + sum + "\"\n"
	maven := "  - type: maven\n    checksum: \"" + sum + "\"\n    attributes:\n      repository_url: https://repo.example.org/m2\n" +
		"      group_id: org.example\n      artifact_id: x\n      version: \"1.0\"\n"
	read := func(t *testing.T, version, body string) ([]common.Entry, error) {
		d := t.TempDir()
		os.MkdirAll(filepath.Join(d, "p"), 0o755)
		os.WriteFile(filepath.Join(d, "p", "artifacts.lock.yaml"), []byte("metadata:\n  version: \""+version+"\"\nartifacts:\n"+body), 0o644)
		r, err := Read(d, []lockfiles.Package{{Type: "generic", Path: "p"}})
		if err != nil {
			return nil, err
		}
		return r.Entries, nil
	}
	for _, c := range []struct{ body, extra, why string }{
		{url, "    flavour: x\n", "unexpected key 'flavour'"},
		{url, "    auth:\n      bearer:\n        value: x\n", "unexpected key 'auth'"},
		{url, "    purl: npm/x@1.0\n", "unreadable purl"},
		{url, "    purl: pkg:npm/x\n", "purl without a version"},
		{url, "    purl: \"\"\n", "must be a non-empty string"},
		{maven, "    purl: pkg:maven/org.example/x@1.0\n", "unexpected key 'purl'"},
		{maven, "    flavour: x\n", "unexpected key 'flavour'"},
		{url, "    cpe: cpe:/a:x:x:1.0\n", "not a CPE 2.3"},
		{url, "    cpe: cpe:2.3:a:x:x:1.0:*:*:*:*:*:*\n", "not a CPE 2.3"},
		{url, "    license: GPLv2+\n", "not an SPDX expression"},
		{url, "    scope: test\n", "unexpected scope"},
		{url, "    scope: 1\n", "unexpected scope"},
		{url, "    cpe: \"cpe:2.3:a:x y:x:1.0:*:*:*:*:*:*:*\"\n", "not a CPE 2.3"},
		{url, "    purl: \"pkg:npm/x y@1.0\"\n", "unreadable purl"},
		{url, "    purl: \"pkg:npm/x@1.0\\n\"\n", "unreadable purl"},
	} {
		_, err := read(t, "closure-1.0", c.body+c.extra)
		if err == nil || !strings.Contains(err.Error(), c.why) {
			t.Errorf("%q: %v, want a refusal with %q", c.extra, err, c.why)
		}
		if strings.Contains(c.extra, "flavour") || strings.Contains(c.extra, "auth") {
			continue // not extended fields: version 1.0 ignores them, as the oracle does
		}
		if _, err := read(t, "1.0", c.body); err != nil {
			t.Errorf("%q: version 1.0 without the field refused: %v", c.extra, err)
		}
	}
	for _, c := range []struct{ version, body, why string }{
		{"closure-1.0", "", "missing or unreadable artifacts list"},
		{"closure-1.0", "  x: 1\n", "missing or unreadable artifacts list"},
	} {
		d := t.TempDir()
		os.MkdirAll(filepath.Join(d, "p"), 0o755)
		os.WriteFile(filepath.Join(d, "p", "artifacts.lock.yaml"), []byte("metadata:\n  version: \""+c.version+"\"\nartifacts:\n"+c.body), 0o644)
		if _, err := Read(d, []lockfiles.Package{{Type: "generic", Path: "p"}}); err == nil || !strings.Contains(err.Error(), c.why) {
			t.Errorf("%q: %v, want %q", c.body, err, c.why)
		}
	}
	for _, c := range []struct{ head, why string }{
		{"metadata:\n  version: \"closure-1.0\"\n", "missing or unreadable artifacts list"},
		{"metadata:\n  version: \"closure-1.0\"\n  x: 1\nartifacts: []\n", "unexpected key 'x'"},
		{"metadata:\n  version: \"closure-1.0\"\nartifacts: []\nflavour: 1\n", "unexpected key 'flavour'"},
	} {
		d := t.TempDir()
		os.MkdirAll(filepath.Join(d, "p"), 0o755)
		os.WriteFile(filepath.Join(d, "p", "artifacts.lock.yaml"), []byte(c.head), 0o644)
		if _, err := Read(d, []lockfiles.Package{{Type: "generic", Path: "p"}}); err == nil || !strings.Contains(err.Error(), c.why) {
			t.Errorf("%q: %v, want %q", c.head, err, c.why)
		}
	}
	d := t.TempDir()
	os.MkdirAll(filepath.Join(d, "p"), 0o755)
	os.WriteFile(filepath.Join(d, "p", "artifacts.lock.yaml"), []byte("metadata:\n  version: \"closure-1.0\"\nartifacts: []\n"), 0o644)
	if r, err := Read(d, []lockfiles.Package{{Type: "generic", Path: "p"}}); err != nil || len(r.Entries) != 0 {
		t.Errorf("empty list: %v %v", r.Entries, err)
	}

	// accepted: lodash-like (typed purl, license), zlib-like (generic purl, cpe, build), maven with a classifier
	cpe := "cpe:2.3:a:zlib:zlib:1.2.11:*:*:*:*:*:*:*"
	body := url + "    purl: pkg:npm/%40scope/x@1.0\n    license: MIT\n" +
		"  - download_url: https://example.org/zlib-1.2.11.tar.gz\n    checksum: \"" + sum + "\"\n    purl: pkg:generic/zlib@1.2.11\n" +
		"    cpe: " + cpe + "\n    license: Zlib\n    scope: build\n" +
		strings.Replace(maven, "      version: \"1.0\"\n", "      version: \"1.0\"\n      classifier: sources\n", 1) + "    scope: dev\n"
	es, err := read(t, "closure-1.0", body)
	if err != nil || len(es) != 3 {
		t.Fatalf("accepted lockfile: %v %v", es, err)
	}
	if d := es[0].Declared; d == nil || d.Purl != "pkg:npm/%40scope/x@1.0" || d.Name != "@scope/x" || d.Version != "1.0" || es[0].Name != "x-1.0.tgz" ||
		common.Purl(es[0]) != "pkg:npm/%40scope/x@1.0" || strings.Join(es[0].Licenses, ",") != "MIT" {
		t.Errorf("lodash-like: %+v %+v", es[0], es[0].Declared)
	}
	if d := es[1].Declared; d == nil || d.CPE != cpe || d.Name != "zlib" || !common.A(es[1].Props, "build") {
		t.Errorf("zlib-like: %+v %+v", es[1], es[1].Declared)
	}
	if es[2].Declared == nil || es[2].Declared.Scope != "dev" || !common.A(es[2].Props, "dev") ||
		common.Purl(es[2]) != "pkg:maven/org.example/x@1.0?classifier=sources" {
		t.Errorf("maven: %+v %q", es[2], common.Purl(es[2]))
	}
	for i := range es {
		es[i].SHA256 = common.S(strings.TrimPrefix(sum, "sha256:"))
	}
	m, err := sbom.Assemble(sbom.Data{Name: "p", Completed: es})
	if err != nil {
		t.Fatal(err)
	}
	cdx, spdx := string(m.CycloneDX()), string(m.SPDX(time.Unix(0, 0)))
	for _, w := range []string{`"name": "@scope/x"`, `"version": "1.0"`, `"purl": "pkg:npm/%40scope/x@1.0"`, `"cpe": "` + cpe + `"`,
		`"name": "zlib"`, `"version": "1.2.11"`, `"scope": "excluded"`, `"name": "supply-chain:declared-identity"`,
		`"purl": "pkg:maven/org.example/x@1.0?classifier=sources"`} {
		if !strings.Contains(cdx, w) {
			t.Errorf("CycloneDX without %s", w)
		}
	}
	for _, w := range []string{`"referenceType": "cpe23Type"`, `"referenceCategory": "SECURITY"`, `"licenseDeclared": "Zlib"`, `"licenseDeclared": "MIT"`} {
		if !strings.Contains(spdx, w) {
			t.Errorf("SPDX without %s", w)
		}
	}
	if n := strings.Count(cdx, `"supply-chain:declared-identity"`); n != 2 {
		t.Errorf("declared-identity on %d components, want 2 (the maven one declares neither purl nor cpe)", n)
	}
}

// TestGenericDeclaredTwice: two artifacts declaring the same PURL stay two components (told apart by file_name=, the model's
// collision rule); a declared PURL equal to an npm entry of the same file is one component.
func TestGenericDeclaredTwice(t *testing.T) {
	a := common.Entry{Type: "generic", Name: "a.tgz", Source: "url", URL: common.S("https://example.org/a.tgz"), SHA256: common.S(strings.Repeat("a", 64)),
		Declared: &common.Declared{Purl: "pkg:generic/x@1.0", Name: "x", Version: "1.0"}}
	b := a
	b.Name, b.URL, b.SHA256 = "b.tgz", common.S("https://example.org/b.tgz"), common.S(strings.Repeat("b", 64))
	m, err := sbom.Assemble(sbom.Data{Name: "p", Completed: []common.Entry{a, b}})
	if err != nil || len(m.Components) != 2 {
		t.Fatalf("two files, one declared PURL: %v %v", m, err)
	}
	for _, c := range m.Components {
		if !strings.HasPrefix(c.Purl, "pkg:generic/x@1.0?file_name=") || len(c.Hashes) != 1 {
			t.Errorf("component %q %v", c.Purl, c.Hashes)
		}
	}
	n := common.Entry{Type: "npm", Name: "x", Version: common.S("1.0"), Source: "registry", URL: a.URL, SHA256: a.SHA256}
	c := a
	c.Declared = &common.Declared{Purl: "pkg:npm/x@1.0", Name: "x", Version: "1.0"}
	m, err = sbom.Assemble(sbom.Data{Name: "p", Completed: []common.Entry{n, c}})
	if err != nil || len(m.Components) != 1 || m.Components[0].Purl != "pkg:npm/x@1.0" {
		t.Fatalf("same file declared as the npm entry: %+v %v", m.Components, err)
	}
}

// TestGenericArtifactsRequired: volet 3 and the declared fields outside closure-1.0 (cadrage-generic.md, G6, I1). In versions
// 1.0 to 2.0, artifacts absent, null or not a list is refused, an empty list is admitted; purl, cpe, license and scope are
// refused with a message naming closure-1.0; another unknown key is still ignored, as the oracle does.
func TestGenericArtifactsRequired(t *testing.T) {
	read := func(text string) ([]common.Entry, error) {
		d := t.TempDir()
		os.MkdirAll(filepath.Join(d, "p"), 0o755)
		os.WriteFile(filepath.Join(d, "p", "artifacts.lock.yaml"), []byte(text), 0o644)
		r, err := Read(d, []lockfiles.Package{{Type: "generic", Path: "p"}})
		return r.Entries, err
	}
	for _, v := range []string{"1.0", "1.1", "2.0", "closure-1.0"} {
		head := "metadata:\n  version: \"" + v + "\"\n"
		for _, body := range []string{"", "artifacts:\n", "artifacts: x\n", "artifacts: 1\n", "artifcts:\n  - download_url: https://example.org/x\n"} {
			_, err := read(head + body)
			if v == "closure-1.0" && err != nil && strings.Contains(err.Error(), "unexpected key 'artifcts'") {
				continue // closure-1.0 checks every key first
			}
			if err == nil || !strings.Contains(err.Error(), "missing or unreadable artifacts list") {
				t.Errorf("%s %q: %v", v, body, err)
			}
		}
		if es, err := read(head + "artifacts: []\n"); err != nil || len(es) != 0 {
			t.Errorf("%s empty list: %v %v", v, es, err)
		}
	}
	const sum = "sha256:7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e"
	url := "metadata:\n  version: \"1.0\"\nartifacts:\n  - download_url: https://example.org/x-1.0.tgz\n    checksum: \"" + sum + "\"\n"
	maven := "metadata:\n  version: \"2.0\"\nartifacts:\n  - type: maven\n    checksum: \"" + sum + "\"\n    attributes:\n" +
		"      repository_url: https://repo.example.org/m2\n      group_id: org.example\n      artifact_id: x\n      version: \"1.0\"\n"
	for _, base := range []string{url, maven} {
		for _, f := range []string{"    purl: pkg:npm/x@1.0\n", "    cpe: \"cpe:2.3:a:x:x:1.0:*:*:*:*:*:*:*\"\n", "    license: MIT\n", "    scope: dev\n"} {
			if _, err := read(base + f); err == nil || !strings.Contains(err.Error(), "is read only in a closure-1.0 lockfile") {
				t.Errorf("%q: %v", f, err)
			}
		}
		if es, err := read(base + "    flavour: x\n"); err != nil || len(es) != 1 {
			t.Errorf("unknown key outside closure-1.0: %v %v", es, err)
		}
	}
}

// TestWriteOrder: chapter C13, K4. The line of Files of a path written twice with the same content does not depend on the order
// of arrival (smallest address, union of the PURLs); a writer arriving before the first has added its line keeps its PURLs.
func TestWriteOrder(t *testing.T) {
	const rel = "files/x.bin"
	a := [2]string{"https://registry.yarnpkg.com/x/-/x-1.0.tgz", "pkg:generic/x.bin?download_url=a"}
	b := [2]string{"https://registry.npmjs.org/x/-/x-1.0.tgz", "pkg:generic/x.bin?download_url=b"}
	line := func(order ...[2]string) File {
		f := NewClosure(t.TempDir(), nil, false, Settings{}, nil, "")
		for _, w := range order {
			if _, err := f.Write(rel, []byte("x"), w[0], []string{"sha256", w[0]}, []string{w[1]}); err != nil {
				t.Fatal(err)
			}
		}
		if len(f.Files) != 1 {
			t.Fatalf("lines of Files: %d", len(f.Files))
		}
		return *f.Files[0]
	}
	x, y := line(a, b), line(b, a)
	if !reflect.DeepEqual(x, y) || x.URL != b[0] || !reflect.DeepEqual(x.Proof, []string{"sha256", b[0]}) || len(x.Purls) != 2 {
		t.Errorf("order a, b: %+v\norder b, a: %+v", x, y)
	}
	// the window of the oracle's write step: the first writer has made its line but not yet added it to Files
	f := NewClosure(t.TempDir(), nil, false, Settings{}, nil, "")
	r := &File{Path: rel, URL: a[0], Size: 1, SHA256: digest.SHA256([]byte("x")), Proof: []string{"sha256"}, Purls: []string{a[1]}}
	f.records[rel], f.seen[rel] = r, r.SHA256
	if _, err := f.Write(rel, []byte("x"), b[0], []string{"sha256"}, []string{b[1]}); err != nil {
		t.Fatal(err)
	}
	if len(r.Purls) != 2 || r.URL != b[0] {
		t.Errorf("second writer inside the window: %+v", r)
	}
	if _, err := f.Write(rel, []byte("y"), a[0], nil, nil); err == nil || !strings.Contains(err.Error(), "two contents for files/x.bin") {
		t.Errorf("second content: %v", err)
	}
}

// TestArtifactsShared: chapter C13, K5. Artifacts of artifacts.lock.yaml writing the same deps/ path are all refused before any
// download, whatever their order in the lockfile, unless they are the same artifact.
func TestArtifactsShared(t *testing.T) {
	x, y := []byte("x"), []byte("y")
	sx, sy := digest.SHA256(x), digest.SHA256(y)
	nu, yu := "https://registry.npmjs.org/x/-/x-1.0.tgz", "https://registry.yarnpkg.com/x/-/x-1.0.tgz"
	au := "https://repo1.maven.org/maven2/org/example/y/1.0/y-1.0.jar"
	art := func(u, s string) string {
		return "  - download_url: " + u + "\n    filename: x.bin\n    checksum: \"sha256:" + s + "\"\n"
	}
	mav := func(repo, s string) string {
		return "  - type: maven\n    checksum: \"sha256:" + s + "\"\n    attributes:\n      repository_url: " + repo + "\n" +
			"      group_id: org.example\n      artifact_id: y\n      version: \"1.0\"\n"
	}
	net := falsy{network.New(nil), map[string][]byte{nu: x, yu: x, au: y,
		"https://repo.maven.apache.org/maven2/org/example/y/1.0/y-1.0.jar": x}}
	run := func(body string) (*Result, string) {
		src := filepath.Join(t.TempDir(), "p") // same project name in both orders
		os.MkdirAll(src, 0o755)
		os.WriteFile(filepath.Join(src, "artifacts.lock.yaml"), []byte("metadata:\n  version: \"1.0\"\nartifacts:\n"+body), 0o644)
		out := filepath.Join(t.TempDir(), "o")
		r, err := Fetch(src, out, []lockfiles.Package{{Type: "generic", Path: "."}}, Options{Net: net, Date: time.Unix(0, 0)})
		if err != nil {
			t.Fatal(err)
		}
		return r, out
	}
	for _, c := range []struct{ name, one, two, rel string }{
		{"two contents", art(nu, sx), art(au, sy), "files/x.bin"},
		{"one content, two addresses", art(nu, sx), art(yu, sx), "files/x.bin"},
		{"maven, two repositories", mav("https://repo1.maven.org/maven2", sy), mav("https://repo.maven.apache.org/maven2", sx), "maven/org/example/y/1.0/y-1.0.jar"},
	} {
		var outs []string
		for _, body := range []string{c.one + c.two, c.two + c.one} {
			r, out := run(body)
			var reasons []string
			for _, x := range r.F.Refusal {
				reasons = append(reasons, x.Reason)
			}
			want := "path shared by different artifacts of artifacts.lock.yaml: " + c.rel
			if len(reasons) != 2 || reasons[0] != want || reasons[1] != want {
				t.Errorf("%s: refusals %q", c.name, reasons)
			}
			if _, err := os.Stat(filepath.Join(out, "deps", filepath.FromSlash(c.rel))); err == nil {
				t.Errorf("%s: file written", c.name)
			}
			j, _ := os.ReadFile(filepath.Join(out, "closure.json"))
			bom, _ := os.ReadFile(filepath.Join(out, "bom.json"))
			outs = append(outs, string(j)+string(bom))
		}
		if outs[0] != outs[1] {
			t.Errorf("%s: closure.json or bom.json depends on the order of the lockfile:\n%s\n----\n%s", c.name, outs[0], outs[1])
		}
	}
	// closure-1.0: same address, digest and filename, two declared licenses: not the same artifact. The read merges the two lines
	// (same PURL) into one entry, which is refused; nothing is written.
	src := filepath.Join(t.TempDir(), "p")
	os.MkdirAll(src, 0o755)
	os.WriteFile(filepath.Join(src, "artifacts.lock.yaml"), []byte("metadata:\n  version: \"closure-1.0\"\nartifacts:\n"+
		art(nu, sx)+"    license: MIT\n"+art(nu, sx)+"    license: Apache-2.0\n"), 0o644)
	lo := filepath.Join(t.TempDir(), "o")
	lic, err := Fetch(src, lo, []lockfiles.Package{{Type: "generic", Path: "."}}, Options{Net: net, Date: time.Unix(0, 0)})
	if err != nil || len(lic.F.Refusal) != 1 || !strings.HasPrefix(lic.F.Refusal[0].Reason, "path shared") {
		t.Fatalf("two declared licenses: %v %+v", err, lic.F.Refusal)
	}
	if _, err := os.Stat(filepath.Join(lo, "deps", "files", "x.bin")); err == nil {
		t.Errorf("two declared licenses: file written")
	}
	r, out := run(art(nu, sx) + art(nu, sx))
	if len(r.F.Refusal) != 0 {
		t.Errorf("true duplicate refused: %+v", r.F.Refusal)
	}
	if _, err := os.Stat(filepath.Join(out, "deps", "files", "x.bin")); err != nil {
		t.Errorf("true duplicate not written: %v", err)
	}
}

// TestSubdirectories: chapter C14. The subpath of filename is kept under files/ (Hermeto keeps it under deps/generic), the
// name and PURL stay the final name; one address with several paths, and a path that is also a directory, are refused
// before any download, whatever the order of the lockfile; closure read does not show the path (compared with the oracle).
func TestSubdirectories(t *testing.T) {
	x, y := []byte("x"), []byte("y")
	sx, sy := digest.SHA256(x), digest.SHA256(y)
	nu, yu := "https://registry.npmjs.org/x/-/x-1.0.tgz", "https://registry.yarnpkg.com/x/-/x-1.0.tgz"
	au := "https://repo1.maven.org/maven2/org/example/y/1.0/y-1.0.jar"
	art := func(name, u, s string) string {
		return "  - download_url: " + u + "\n    filename: \"" + name + "\"\n    checksum: \"sha256:" + s + "\"\n"
	}
	net := falsy{network.New(nil), map[string][]byte{nu: x, yu: x, au: y}}
	run := func(body string) (*Result, string) {
		src := filepath.Join(t.TempDir(), "p")
		os.MkdirAll(src, 0o755)
		os.WriteFile(filepath.Join(src, "artifacts.lock.yaml"), []byte("metadata:\n  version: \"1.0\"\nartifacts:\n"+body), 0o644)
		out := filepath.Join(t.TempDir(), "o")
		r, err := Fetch(src, out, []lockfiles.Package{{Type: "generic", Path: "."}}, Options{Net: net, Date: time.Unix(0, 0)})
		if err != nil {
			t.Fatal(err)
		}
		return r, out
	}
	for _, c := range []struct {
		name, one, two string
		files          []string // paths written under deps/, when nothing is refused
		reason         string   // the reason of every refusal, when the artifacts are refused
	}{
		{"alone", art("outils/sous/x.bin", nu, sx), "", []string{"files/outils/sous/x.bin"}, ""},
		{"double slash", art("a//x.bin", nu, sx), "", []string{"files/a/x.bin"}, ""},
		{"characters outside the oracle's list", art("a b/é=(1)/x.bin", nu, sx), "", []string{"files/a b/é=(1)/x.bin"}, ""},
		{"control character", art(`a/x\tb.bin`, nu, sx), "", nil, `unexpected file name: 'files/a/x\tb.bin'`},
		{"two contents", art("a/x.bin", nu, sx), art("b/x.bin", au, sy), []string{"files/a/x.bin", "files/b/x.bin"}, ""},
		{"one content, two addresses", art("a/x.bin", nu, sx), art("b/x.bin", yu, sx), []string{"files/a/x.bin", "files/b/x.bin"}, ""},
		{"flat and under", art("x.bin", nu, sx), art("a/x.bin", au, sy), []string{"files/a/x.bin", "files/x.bin"}, ""},
		{"true duplicate", art("a/x.bin", nu, sx), art("a/x.bin", nu, sx), []string{"files/a/x.bin"}, ""},
		{"one address, two paths", art("a/x.bin", nu, sx), art("b/x.bin", nu, sx), nil, "address shared by different artifacts of artifacts.lock.yaml: " + nu},
		{"file and directory", art("a", nu, sx), art("a/x.bin", au, sy), nil, "path is both a file and a directory in artifacts.lock.yaml: files/a"},
		{"dot segment", art("a/./x.bin", nu, sx), art("a/x.bin", au, sy), nil, "path shared by different artifacts of artifacts.lock.yaml: files/a/x.bin"},
	} {
		var outs []string
		for _, body := range []string{c.one + c.two, c.two + c.one} {
			r, out := run(body)
			var reasons, paths, purls []string
			for _, x := range r.F.Refusal {
				reasons = append(reasons, x.Reason)
			}
			for _, f := range r.F.Files {
				paths = append(paths, f.Path)
				purls = append(purls, f.Purls...)
			}
			sort.Strings(paths)
			if c.reason == "" {
				if len(reasons) != 0 || !reflect.DeepEqual(paths, c.files) {
					t.Errorf("%s: refusals %q, files %q", c.name, reasons, paths)
				}
				for _, p := range purls {
					if !strings.HasPrefix(p, "pkg:generic/x.bin?") {
						t.Errorf("%s: PURL %s", c.name, p)
					}
				}
				for _, p := range c.files {
					if _, err := os.Stat(filepath.Join(out, "deps", filepath.FromSlash(p))); err != nil {
						t.Errorf("%s: %v", c.name, err)
					}
				}
			} else {
				if len(reasons) == 0 || len(paths) != 0 {
					t.Errorf("%s: refusals %q, files %q", c.name, reasons, paths)
				}
				for _, s := range reasons {
					if s != c.reason {
						t.Errorf("%s: reason %q", c.name, s)
					}
				}
				if es, _ := os.ReadDir(filepath.Join(out, "deps", "files")); len(es) != 0 {
					t.Errorf("%s: written under deps/files: %d", c.name, len(es))
				}
			}
			j, _ := os.ReadFile(filepath.Join(out, "closure.json"))
			bom, _ := os.ReadFile(filepath.Join(out, "bom.json"))
			outs = append(outs, string(j)+string(bom))
		}
		if outs[0] != outs[1] {
			t.Errorf("%s: closure.json or bom.json depends on the order of the lockfile:\n%s\n----\n%s", c.name, outs[0], outs[1])
		}
	}
	// closure read: the name is the final name and the path is not shown (the output is compared with the oracle's)
	src := filepath.Join(t.TempDir(), "p")
	os.MkdirAll(src, 0o755)
	os.WriteFile(filepath.Join(src, "artifacts.lock.yaml"), []byte("metadata:\n  version: \"1.0\"\nartifacts:\n"+art("a/x.bin", nu, sx)), 0o644)
	l, err := lockfiles.Readers["generic"](src, ".", lockfiles.Options{})
	if err != nil || len(l.Entries) != 1 || l.Entries[0].Name != "x.bin" || l.Entries[0].File != "a/x.bin" {
		t.Fatalf("read: %v %+v", err, l.Entries)
	}
	j, _ := json.Marshal(lockfiles.EntryJSON(l.Entries[0]))
	if strings.Contains(string(j), "a/x.bin") {
		t.Errorf("closure read shows the path: %s", j)
	}
}

// TestWriteConcurrent: chapter C13, lot A. Eight writers of the same content, each with its own address and PURL, run at once,
// many times: the line of Files always carries the eight PURLs and the smallest address.
func TestWriteConcurrent(t *testing.T) {
	const rel, n = "files/x.bin", 8
	lost, other := 0, 0
	for run := 0; run < 300; run++ {
		f := NewClosure(t.TempDir(), nil, false, Settings{}, nil, "")
		var wg sync.WaitGroup
		for i := 0; i < n; i++ {
			wg.Add(1)
			go func(i int) {
				defer wg.Done()
				u := "https://registry.npmjs.org/x/-/x-" + strconv.Itoa(i) + ".tgz"
				if _, err := f.Write(rel, []byte("x"), u, []string{"sha256"}, []string{"pkg:generic/x.bin?n=" + strconv.Itoa(i)}); err != nil {
					t.Error(err)
				}
			}(i)
		}
		wg.Wait()
		if len(f.Files) != 1 {
			t.Fatalf("lines of Files: %d", len(f.Files))
		}
		if len(f.Files[0].Purls) != n {
			lost++
		}
		if f.Files[0].URL != "https://registry.npmjs.org/x/-/x-0.tgz" {
			other++
		}
	}
	if lost > 0 || other > 0 {
		t.Errorf("out of 300 runs: %d lost a PURL, %d kept another address than the smallest", lost, other)
	}
}

// TestSafeRelFiles: chapter C14, owner's choice "Tout sauf contrôle". Under files/, any character but control characters and
// invalid UTF-8, without empty, "." or ".." segments; the other trees keep the oracle's list.
func TestSafeRelFiles(t *testing.T) {
	for _, n := range []string{"files/a b/x.bin", "files/a=b/x.bin", "files/é/x.bin", "files/x(1).bin", "files/x b.bin", "files/x.bin"} {
		if _, err := SafeRel(n); err != nil {
			t.Errorf("%q refused: %v", n, err)
		}
	}
	for _, n := range []string{"files/x\tb.bin", "files/x\nb", "files/x\x7f", "files/x\u0085", "files/\xff.bin", "files/a//b",
		"files/./a", "files/a/../b", "files/..", "files/", "files/a/", "npm/a b.tgz", "maven/x(1).jar", "nuget/é/x.nupkg"} {
		if _, err := SafeRel(n); err == nil {
			t.Errorf("%q admitted", n)
		}
	}
}

// TestReadBackends: each entry read gets the Hermeto backend of its package (chapter C2, cadrage-c6-c2.md L9): npm and pnpm
// with the same registry package, a maven artifact of artifacts.lock.yaml (generic), the roots of the projects, a yarn 1
// project.
func TestReadBackends(t *testing.T) {
	src := t.TempDir()
	integ := "sha512-41Cifkg6e8TylSpdtTpeLVMqvSBEVzTttHvERD741+pnZ8ANv0004MRL43QKPDlK9cGvNp6NZWZUBlbGXYxxng=="
	files := map[string]string{
		"a/package.json": `{"name": "a", "version": "1.0.0", "dependencies": {"is-number": "7.0.0"}}`,
		"a/package-lock.json": `{"name": "a", "version": "1.0.0", "lockfileVersion": 3, "requires": true, "packages": {
  "": {"name": "a", "version": "1.0.0", "dependencies": {"is-number": "7.0.0"}},
  "node_modules/is-number": {"version": "7.0.0", "resolved": "https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz", "integrity": "` + integ + `"}}}`,
		"b/package.json": `{"name": "b", "version": "1.0.0", "dependencies": {"is-number": "7.0.0"}}`,
		"b/pnpm-lock.yaml": "lockfileVersion: '9.0'\n\nsettings:\n  autoInstallPeers: true\n  excludeLinksFromLockfile: false\n\nimporters:\n\n  .:\n" +
			"    dependencies:\n      is-number:\n        specifier: 7.0.0\n        version: 7.0.0\n\npackages:\n\n  is-number@7.0.0:\n" +
			"    resolution: {integrity: " + integ + "}\n\nsnapshots:\n\n  is-number@7.0.0: {}\n",
		"artifacts.lock.yaml": "metadata:\n  version: \"1.0\"\nartifacts:\n  - type: maven\n    filename: ant-launcher.jar\n    attributes:\n" +
			"      repository_url: https://repo1.maven.org/maven2\n      group_id: org.apache.ant\n      artifact_id: ant-launcher\n" +
			"      version: 1.10.14\n      type: jar\n    checksum: \"sha256:" + strings.Repeat("a", 64) + "\"\n",
		"c/package.json": `{"name": "c", "version": "1.0.0", "dependencies": {"is-odd": "3.0.1"}}`,
		"c/yarn.lock": "# yarn lockfile v1\n\n\nis-odd@3.0.1:\n  version \"3.0.1\"\n  resolved \"https://registry.yarnpkg.com/is-odd/-/is-odd-3.0.1.tgz#" +
			strings.Repeat("b", 40) + "\"\n  integrity " + integ + "\n",
	}
	for n, c := range files {
		os.MkdirAll(filepath.Dir(filepath.Join(src, n)), 0o755)
		if err := os.WriteFile(filepath.Join(src, n), []byte(c), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	p, err := Read(src, []lockfiles.Package{{Type: "npm", Path: "a"}, {Type: "pnpm", Path: "b"}, {Type: "generic", Path: "."}, {Type: "yarn", Path: "c"}})
	if err != nil {
		t.Fatal(err)
	}
	got := map[string][]string{}
	for _, e := range p.Entries {
		k := e.Name + "@" + common.Val(e.Version)
		got[k] = append(got[k], strings.Join(e.Backends, "+"))
	}
	// is-number stays two entries: pnpm's has no address (url null), npm's has the registry's, so the merge key differs (the
	// facade writes two components, measured in c2-backends-avant-1); the union is judged by TestMergeKeepsBackends and
	// TestHermetoBackendAnnotations
	want := map[string][]string{"a@1.0.0": {"npm"}, "b@1.0.0": {"pnpm"}, "is-number@7.0.0": {"npm", "pnpm"},
		"org.apache.ant/ant-launcher@1.10.14": {"generic"}, "is-odd@3.0.1": {"yarn-classic"}}
	for k, v := range want {
		if !reflect.DeepEqual(got[k], v) {
			t.Errorf("%s: %v, %v expected (all: %v)", k, got[k], v, got)
		}
	}
}
