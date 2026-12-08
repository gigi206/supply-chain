package closure

import (
	"archive/zip"
	"bytes"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"closure/internal/digest"
	"closure/internal/lockfiles"
)

// module zip of path@version with a go.mod and one file
func moduleZip(t *testing.T, path, ver, gomod string) []byte {
	var b bytes.Buffer
	z := zip.NewWriter(&b)
	for n, c := range map[string]string{"go.mod": gomod, "a.go": "package a\n"} {
		w, err := z.Create(path + "@" + ver + "/" + n)
		if err != nil {
			t.Fatal(err)
		}
		w.Write([]byte(c))
	}
	if err := z.Close(); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

// goProxyDir writes example.com/Dep v1.0.0 (an upper case letter: escaped path) as a GOPROXY directory, and returns its sums.
func goProxyDir(t *testing.T, dir string) goSums {
	const m, v = "example.com/Dep", "v1.0.0"
	gm := "module example.com/Dep\n\ngo 1.21\n"
	zb := moduleZip(t, m, v, gm)
	d := filepath.Join(dir, lockfiles.EscapePath(m), "@v")
	if err := os.MkdirAll(d, 0o755); err != nil {
		t.Fatal(err)
	}
	for n, c := range map[string][]byte{v + ".zip": zb, v + ".mod": []byte(gm), v + ".info": []byte(`{"Version":"v1.0.0","Time":"2026-01-01T00:00:00Z"}`),
		"list": []byte(v + "\n")} {
		if err := os.WriteFile(filepath.Join(d, n), c, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	h, err := digest.H1Zip(zb)
	if err != nil {
		t.Fatal(err)
	}
	mv := lockfiles.ModVer{Mod: m, Ver: v}
	return goSums{zips: map[lockfiles.ModVer]string{mv: h}, mods: map[lockfiles.ModVer]string{mv: digest.H1Mod([]byte(gm))}}
}

func TestUnescapePath(t *testing.T) {
	for in, want := range map[string]string{"example.com/!dep": "example.com/Dep", "a/b": "a/b", "!burnt!sushi/toml": "BurntSushi/toml"} {
		if got, ok := unescapePath(in); !ok || got != want {
			t.Errorf("%s: %q %v", in, got, ok)
		}
	}
	for _, in := range []string{"example.com/Dep", "a!", "a!!b", "a!1"} {
		if _, ok := unescapePath(in); ok {
			t.Errorf("%s: accepted", in)
		}
	}
}

// Each control of closure after go has its witness: every alteration of the directory refuses, the sound one passes.
func TestControlGoCache(t *testing.T) {
	esc := filepath.Join(lockfiles.EscapePath("example.com/Dep"), "@v")
	cases := []struct {
		name, want string
		alter      func(dl string, s *goSums)
	}{
		{"sound", "", func(string, *goSums) {}},
		{"zip altered", "archive: h1 digest mismatch", func(dl string, _ *goSums) {
			p := filepath.Join(dl, esc, "v1.0.0.zip")
			b, _ := os.ReadFile(p)
			b[len(b)/2] ^= 1
			os.WriteFile(p, b, 0o644)
		}},
		{".mod altered", "digest mismatch after go", func(dl string, _ *goSums) {
			os.WriteFile(filepath.Join(dl, esc, "v1.0.0.mod"), []byte("module example.com/Dep\n\ngo 1.22\n"), 0o644)
		}},
		{".info Version changed", ".info: Version differs", func(dl string, _ *goSums) {
			os.WriteFile(filepath.Join(dl, esc, "v1.0.0.info"), []byte(`{"Version":"v1.0.1"}`), 0o644)
		}},
		{".info without archive", ".info without its archive", func(dl string, s *goSums) {
			os.Remove(filepath.Join(dl, esc, "v1.0.0.zip"))
		}},
		{"archive outside the sums", "archive downloaded by go without a line in the sums", func(dl string, s *goSums) {
			s.zips = map[lockfiles.ModVer]string{}
		}},
		{".mod outside the sums", "go.mod downloaded by go without a line in the sums", func(dl string, s *goSums) {
			s.mods = map[lockfiles.ModVer]string{}
		}},
		{"sumdb/ written", "go consulted the checksum database", func(dl string, _ *goSums) {
			os.MkdirAll(filepath.Join(dl, "sumdb", "sum.golang.org", "lookup"), 0o755)
		}},
		{"other file", "unexpected file written by go", func(dl string, _ *goSums) {
			os.WriteFile(filepath.Join(dl, esc, "v1.0.0.partial"), []byte("x"), 0o644)
		}},
		{"other path", "unexpected file written by go", func(dl string, _ *goSums) {
			os.WriteFile(filepath.Join(dl, "x.txt"), []byte("x"), 0o644)
		}},
	}
	for _, c := range cases {
		dl := t.TempDir()
		s := goProxyDir(t, dl)
		for _, n := range []string{"v1.0.0.lock", "v1.0.0.ziphash"} { // left out, never refused
			os.WriteFile(filepath.Join(dl, esc, n), []byte("x"), 0o644)
		}
		c.alter(dl, &s)
		files, rs, err := controlGoCache(dl, s, "pkg:golang/example.com/p", false)
		if err != nil {
			t.Fatal(c.name, err)
		}
		if c.want == "" {
			if len(rs) != 0 || len(files) != 3 {
				t.Errorf("%s: %d files, refusals %v", c.name, len(files), rs)
			}
			for _, f := range files {
				if !strings.HasPrefix(f.rel, GO+"/example.com/!dep/@v/v1.0.0.") {
					t.Errorf("%s: path %s", c.name, f.rel)
				}
			}
			continue
		}
		if len(rs) == 0 || !strings.Contains(rs[0].Reason, c.want) {
			t.Errorf("%s: refusals %v", c.name, rs)
		}
	}
}

// A vendored package (lenient): a file without a line in the sums is left out, not refused; a contradicted one still refuses.
func TestControlGoCacheVendored(t *testing.T) {
	esc := filepath.Join(lockfiles.EscapePath("example.com/Dep"), "@v")
	dl := t.TempDir()
	s := goProxyDir(t, dl)
	files, rs, err := controlGoCache(dl, goSums{zips: map[lockfiles.ModVer]string{}, mods: map[lockfiles.ModVer]string{}}, "p", true)
	if err != nil || len(rs) != 0 || len(files) != 0 {
		t.Errorf("outside the sums: %d files, refusals %v, %v", len(files), rs, err)
	}
	p := filepath.Join(dl, esc, "v1.0.0.zip")
	b, _ := os.ReadFile(p)
	b[len(b)/2] ^= 1
	os.WriteFile(p, b, 0o644)
	if _, rs, _ := controlGoCache(dl, s, "p", true); len(rs) == 0 || !strings.Contains(rs[0].Reason, "h1 digest mismatch") {
		t.Errorf("contradicted archive: %v", rs)
	}
}

// A module without requirements: go writes no cache/download directory, and nothing is refused.
func TestControlGoCacheNothing(t *testing.T) {
	files, rs, err := controlGoCache(filepath.Join(t.TempDir(), "absent"), goSums{}, "p", false)
	if err != nil || len(rs) != 0 || len(files) != 0 {
		t.Errorf("%d files, refusals %v, %v", len(files), rs, err)
	}
}

// FindGo refuses a "go" that leads to another binary (a shim).
func TestFindGoShim(t *testing.T) {
	d := t.TempDir()
	if err := os.Symlink("/bin/true", filepath.Join(d, "go")); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", d)
	if _, err := FindGo(); err == nil || !strings.Contains(err.Error(), "not a go binary") {
		t.Errorf("shim accepted: %v", err)
	}
	t.Setenv("PATH", t.TempDir())
	if _, err := FindGo(); err == nil || !strings.Contains(err.Error(), "not found") {
		t.Errorf("no go: %v", err)
	}
}

// The real go of this toolchain, offline, on a file:// proxy: the sound run passes; with the archive line missing from go.sum
// (GOSUMDB=off: go takes it unchecked, as measured in GM27), closure's control refuses.
func TestRunGo(t *testing.T) {
	old := goTries
	goTries = 1
	t.Cleanup(func() { goTries = old })
	goBin := filepath.Join(runtime.GOROOT(), "bin", "go") //nolint:staticcheck // the toolchain that runs the test
	if _, err := os.Stat(goBin); err != nil {
		t.Skip("no go binary in GOROOT")
	}
	proxy := t.TempDir()
	s := goProxyDir(t, proxy)
	mv := lockfiles.ModVer{Mod: "example.com/Dep", Ver: "v1.0.0"}
	for _, full := range []bool{true, false} {
		src := t.TempDir()
		os.WriteFile(filepath.Join(src, "go.mod"), []byte("module example.com/p\n\ngo 1.21\n\nrequire example.com/Dep v1.0.0\n"), 0o644)
		sum := "example.com/Dep v1.0.0/go.mod h1:" + s.mods[mv] + "\n"
		if full {
			sum = "example.com/Dep v1.0.0 h1:" + s.zips[mv] + "\n" + sum
		}
		os.WriteFile(filepath.Join(src, "go.sum"), []byte(sum), 0o644)
		r := goRun{base: src, sums: goSums{zips: map[lockfiles.ModVer]string{}, mods: map[lockfiles.ModVer]string{mv: s.mods[mv]}}, mainPurl: "pkg:golang/example.com/p"}
		if full {
			r.sums.zips[mv] = s.zips[mv]
		}
		tmp := filepath.Join(t.TempDir(), "tmp")
		files, rs, err := runGo(goBin, "file://"+proxy, "", src, "", tmp, r)
		removeAll(tmp)
		if err != nil {
			t.Fatal(err)
		}
		if full && (len(rs) != 0 || len(files) != 3) {
			t.Errorf("sound run: %d files, refusals %v", len(files), rs)
		}
		if !full && (len(rs) == 0 || !strings.Contains(rs[0].Reason, "without a line in the sums")) {
			t.Errorf("archive line missing: refusals %v", rs)
		}
		if _, err := os.Stat(tmp); err == nil {
			t.Errorf("work directory left")
		}
	}
}

// goVersion takes nothing from the caller (defect of 07/12/2026): launched from a directory whose go.mod asks for go 1.99, under
// GOTOOLCHAIN and GOPROXY=off set by the caller and a fresh HOME, it gives the version of the binary, writes nothing under HOME
// nor beside the go.mod, and removes its directory.
func TestGoVersion(t *testing.T) {
	goBin := filepath.Join(runtime.GOROOT(), "bin", "go") //nolint:staticcheck // the toolchain that runs the test
	if _, err := os.Stat(goBin); err != nil {
		t.Skip("no go binary in GOROOT")
	}
	dir, home := t.TempDir(), t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "go.mod"), []byte("module high\n\ngo 1.99\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Chdir(dir)
	t.Setenv("HOME", home)
	t.Setenv("GOTOOLCHAIN", "go1.99.0")
	t.Setenv("GOPROXY", "off")
	tmp := filepath.Join(dir, "out", "tmp-go", "version")
	if v := goVersion(goBin, "off", tmp); v != "go version "+runtime.Version()+" "+runtime.GOOS+"/"+runtime.GOARCH {
		t.Errorf("version: %q", v)
	}
	if e, _ := os.ReadDir(home); len(e) != 0 {
		t.Errorf("written under HOME: %v", e)
	}
	if e, _ := os.ReadDir(dir); len(e) != 2 {
		t.Errorf("caller's directory: %v", e)
	}
	if _, err := os.Stat(tmp); err == nil {
		t.Errorf("work directory left")
	}
}
