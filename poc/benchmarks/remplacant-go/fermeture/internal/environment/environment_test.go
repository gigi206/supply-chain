package environment

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"os"
	"path/filepath"
	"strconv"
	"testing"
)

func crate(names ...string) []byte {
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	w := tar.NewWriter(z)
	for _, n := range names {
		w.WriteHeader(&tar.Header{Name: n, Mode: 0o644, Size: 1, Typeflag: tar.TypeReg})
		w.Write([]byte("x"))
	}
	w.Close()
	z.Close()
	return b.Bytes()
}

func TestUnpackCrate(t *testing.T) {
	d := filepath.Join(t.TempDir(), "x-1.0.0")
	if err := unpackCrate(crate("x-1.0.0/Cargo.toml", "x-1.0.0/src/lib.rs"), "x-1.0.0", d, "abc"); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(filepath.Join(d, ".cargo-checksum.json")); !bytes.Contains(b, []byte(`"package": "abc"`)) || !bytes.Contains(b, []byte("src/lib.rs")) {
		t.Fatalf("cargo checksum: %s", b)
	}
	for _, n := range []string{"x-1.0.0/../evade", "other/file", "/abs"} {
		if err := unpackCrate(crate(n), "x-1.0.0", filepath.Join(t.TempDir(), "y"), "abc"); err == nil {
			t.Errorf("member %s accepted", n)
		}
	}
}

func TestCMakeDeclarations(t *testing.T) {
	out, work := t.TempDir(), t.TempDir()
	e := &Environment{}
	fs := []File{
		{Path: "cmake/googletest/googletest-1.16.0.tar.gz", SHA256: "aa"},
		{Path: "cmake/two/a.zip", SHA256: "bb"},
		{Path: "cmake/two/b.zip", SHA256: "cc"},
		{Path: "meson/x.zip", SHA256: "dd"},
	}
	if err := cmakeDeclarations(out, work, fs, e); err != nil {
		t.Fatal(err)
	}
	b, err := os.ReadFile(filepath.Join(work, "cmake", "closure.cmake"))
	if err != nil {
		t.Fatal(err)
	}
	want := "FetchContent_Declare([[googletest]] URL [[file://" + filepath.Join(out, "deps", "cmake", "googletest", "googletest-1.16.0.tar.gz") + "]] URL_HASH SHA256=aa)\n"
	if !bytes.Contains(b, []byte(want)) || bytes.Contains(b, []byte("two")) {
		t.Fatalf("closure.cmake:\n%s", b)
	}
	if len(e.Uncovered) != 1 || len(e.Variables) != 1 || e.Variables[0][0] != "CLOSURE_CMAKE_ARGS" {
		t.Fatalf("%v %v", e.Uncovered, e.Variables)
	}
	if got := cmakeArgument("a]]b]=]c"); got != "[==[a]]b]=]c]==]" {
		t.Fatalf("bracket argument: %s", got)
	}
}

// TestReadClosureFiles: chapter C14. closure.json is read back with the rule of the paths written: under files/ any character
// but control characters; elsewhere the oracle's list.
func TestReadClosureFiles(t *testing.T) {
	read := func(p string) error {
		d := t.TempDir()
		j := `{"files": [{"path": ` + strconv.Quote(p) + `, "url": "https://example.org/x", "sha256": "aa"}]}`
		os.WriteFile(filepath.Join(d, "closure.json"), []byte(j), 0o644)
		_, err := ReadClosure(d)
		return err
	}
	for _, p := range []string{"files/a b/x.bin", "files/é/x(1).bin"} {
		if err := read(p); err != nil {
			t.Errorf("%q: %v", p, err)
		}
	}
	for _, p := range []string{"files/x\tb.bin", "files/../x", "npm/a b.tgz"} {
		if err := read(p); err == nil {
			t.Errorf("%q read", p)
		}
	}
}

// TestPnpmStore: chapter pnpm. The store is re-checked, a file closure.json does not list is refused (an index.db-wal added after
// the fetch), and the build variables are pnpm's offline ones.
func TestPnpmStore(t *testing.T) {
	out := t.TempDir()
	idx := filepath.Join(out, "deps", "pnpm", "store", "v11", "index.db")
	if err := os.MkdirAll(filepath.Dir(idx), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(idx, []byte("x"), 0o444); err != nil {
		t.Fatal(err)
	}
	j := `{"files": [{"path": "pnpm/store/v11/index.db", "url": "", "sha256": "2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881"}]}`
	if err := os.WriteFile(filepath.Join(out, "closure.json"), []byte(j), 0o644); err != nil {
		t.Fatal(err)
	}
	e, err := Prepare(out, t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	got := map[string]string{}
	for _, v := range e.Variables {
		got[v[0]] = v[1]
	}
	if got["pnpm_config_store_dir"] != filepath.Join(out, "deps", "pnpm", "store") || got["pnpm_config_offline"] != "true" ||
		got["pnpm_config_frozen_store"] != "true" || got["PNPM_CONFIG_TRUST_LOCKFILE"] != "true" ||
		got["pnpm_config_manage_package_manager_versions"] != "false" || got["pnpm_config_registry"] != "" {
		t.Fatalf("%v", e.Variables)
	}
	if err := os.WriteFile(idx+"-wal", nil, 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := Prepare(out, t.TempDir()); err == nil || !bytes.Contains([]byte(err.Error()), []byte("index.db-wal: not listed")) {
		t.Fatalf("index.db-wal admitted: %v", err)
	}
}
