package closure

import (
	"crypto/sha512"
	"encoding/hex"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/common"
)

func refusal(t *testing.T, err error, part string) {
	t.Helper()
	var r *common.Refusal
	if !errors.As(err, &r) || !strings.Contains(r.Reason, part) {
		t.Fatalf("refusal holding %q expected, got %v", part, err)
	}
}

func TestPnpmWorkspace(t *testing.T) {
	d := t.TempDir()
	src, dst := filepath.Join(d, "src.yaml"), filepath.Join(d, "dst.yaml")
	read := func() string {
		b, err := os.ReadFile(dst)
		if err != nil {
			t.Fatal(err)
		}
		return string(b)
	}
	// absent: packages: [] so that pnpm stops at the copy
	if r, err := pnpmWorkspace(src, dst); err != nil || len(r) != 0 || read() != "packages: []\n" {
		t.Fatalf("absent: %v %v %q", r, err, read())
	}
	// kept and removed keys, in order, comments dropped
	in := "# workspace\npackages:\n  - 'lib/*'\ncatalogs:\n  build:\n    tsx: ^4.0.0\nshellEmulator: true\ntrustPolicy: no-downgrade\nonlyBuiltDependencies:\n- esbuild\noverrides:\n  a: 1.0.0\n"
	if err := os.WriteFile(src, []byte(in), 0o644); err != nil {
		t.Fatal(err)
	}
	r, err := pnpmWorkspace(src, dst)
	if err != nil || strings.Join(r, ",") != "shellEmulator,trustPolicy,onlyBuiltDependencies" {
		t.Fatalf("removed %v, %v", r, err)
	}
	if w := "packages:\n  - 'lib/*'\ncatalogs:\n  build:\n    tsx: ^4.0.0\noverrides:\n  a: 1.0.0\n"; read() != w {
		t.Fatalf("written %q", read())
	}
	// no packages: added first
	if err := os.WriteFile(src, []byte("autoInstallPeers: false\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := pnpmWorkspace(src, dst); err != nil || read() != "packages: []\nautoInstallPeers: false\n" {
		t.Fatalf("%v %q", err, read())
	}
	for _, c := range []struct{ in, part string }{
		{"patchedDependencies:\n  a@1.0.0: patches/a.patch\n", "patchedDependencies is refused"},
		{"configDependencies:\n  a: 1.0.0+sha512-x\n", "configDependencies is refused"},
		{"packages:\n  - '../outside'\n", "outside the package"},
		{"packages:\n  - '/abs'\n", "outside the package"},
		{"packages:\n  - '!../x'\n", "outside the package"},
		{"\"overrides\":\n  a: 1.0.0\n", "top-level line not read"},
	} {
		if err := os.WriteFile(src, []byte(c.in), 0o644); err != nil {
			t.Fatal(err)
		}
		_, err := pnpmWorkspace(src, dst)
		refusal(t, err, c.part)
	}
}

// a store made by hand: files named by their sha512, and the index.db of the sqlite tests, whose keys are known
func makeStore(t *testing.T) (string, map[string]bool) {
	t.Helper()
	s := filepath.Join(t.TempDir(), "store")
	for i, c := range []string{"un", "deux", "trois"} {
		h := sha512.Sum512([]byte(c))
		x := hex.EncodeToString(h[:])
		name := x[2:]
		if i == 2 {
			name += "-exec"
		}
		p := filepath.Join(s, "v11", "files", x[:2], name)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(c), 0o444); err != nil {
			t.Fatal(err)
		}
	}
	b, err := os.ReadFile(filepath.Join("..", "sqlite", "testdata", "index.db"))
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(s, "v11", "index.db"), b, 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(s, "v11", "projects", "abc"), 0o755); err != nil {
		t.Fatal(err)
	}
	k, err := os.ReadFile(filepath.Join("..", "sqlite", "testdata", "index.keys"))
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]bool{}
	for _, l := range strings.Split(strings.TrimSpace(string(k)), "\n") {
		want[strings.SplitN(l, `\t`, 2)[0]] = true
	}
	return s, want
}

func TestPnpmStoreCheck(t *testing.T) {
	s, want := makeStore(t)
	fs, err := pnpmStoreCheck(s, want)
	if err != nil || len(fs) != 4 || fs[3].rel != "v11/index.db" {
		t.Fatalf("%v %v", fs, err)
	}
	if _, err := os.Stat(filepath.Join(s, "v11", "projects")); err == nil {
		t.Fatal("v11/projects kept")
	}
	// one integrity of the lockfile missing from the index, then one key of the index not in the lockfile
	for _, k := range []string{"sha512-absente", ""} {
		w := map[string]bool{}
		for x := range want {
			w[x] = true
		}
		part := "1 not in the lockfiles"
		if k != "" {
			w[k], part = true, "1 missing"
		} else {
			for x := range w {
				delete(w, x)
				break
			}
		}
		_, err := pnpmStoreCheck(s, w)
		refusal(t, err, part)
	}
	// a file whose sha512 is not its name, a file not in the layout, a neighbour of index.db
	s, want = makeStore(t)
	fs, _ = pnpmStoreCheck(s, want)
	p := filepath.Join(s, filepath.FromSlash(fs[0].rel))
	if err := os.Chmod(p, 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte("altéré"), 0o644); err != nil {
		t.Fatal(err)
	}
	_, err = pnpmStoreCheck(s, want)
	refusal(t, err, "sha512 differs from its name")
	for _, extra := range []string{"v11/index.db-wal", "v11/tmp", "autre"} {
		s, want := makeStore(t)
		if err := os.WriteFile(filepath.Join(s, filepath.FromSlash(extra)), nil, 0o644); err != nil {
			t.Fatal(err)
		}
		_, err := pnpmStoreCheck(s, want)
		refusal(t, err, "unexpected "+extra)
	}
}

func TestFindPnpmShim(t *testing.T) {
	d := t.TempDir()
	if err := os.WriteFile(filepath.Join(d, "mise"), []byte("#!/bin/sh\necho 12.26.0\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(filepath.Join(d, "mise"), filepath.Join(d, "pnpm")); err != nil {
		t.Fatal(err)
	}
	t.Setenv("CLOSURE_PNPM", filepath.Join(d, "pnpm"))
	_, _, err := FindPnpm(filepath.Join(d, "sonde"))
	refusal(t, err, "which is not a pnpm binary")
}

func TestPnpmCopy(t *testing.T) {
	d := t.TempDir()
	src, dst := filepath.Join(d, "src"), filepath.Join(d, "dst")
	for _, f := range []string{"package.json", ".npmrc", ".pnpmfile.cjs", "lib/.npmrc", "lib/index.js", ".git/config", "node_modules/x/a.js", "lib/node_modules/y.js"} {
		p := filepath.Join(src, f)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(f), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.Symlink("lib/index.js", filepath.Join(src, "lien")); err != nil {
		t.Fatal(err)
	}
	if err := pnpmCopy(src, dst, ""); err != nil {
		t.Fatal(err)
	}
	var got []string
	_ = filepath.WalkDir(dst, func(p string, de os.DirEntry, err error) error {
		if err == nil && !de.IsDir() {
			r, _ := filepath.Rel(dst, p)
			got = append(got, r)
		}
		return nil
	})
	if strings.Join(got, ",") != "lib/index.js,lien,package.json" {
		t.Fatalf("copied %v", got)
	}
	if err := os.Symlink("../../ailleurs", filepath.Join(src, "lib", "dehors")); err != nil {
		t.Fatal(err)
	}
	refusal(t, pnpmCopy(src, filepath.Join(d, "dst2"), ""), "leads outside the package")
}
