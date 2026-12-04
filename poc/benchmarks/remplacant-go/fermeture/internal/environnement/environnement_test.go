package environnement

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"os"
	"path/filepath"
	"testing"
)

func crate(noms ...string) []byte {
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	w := tar.NewWriter(z)
	for _, n := range noms {
		w.WriteHeader(&tar.Header{Name: n, Mode: 0o644, Size: 1, Typeflag: tar.TypeReg})
		w.Write([]byte("x"))
	}
	w.Close()
	z.Close()
	return b.Bytes()
}

func TestDeballerCrate(t *testing.T) {
	d := filepath.Join(t.TempDir(), "x-1.0.0")
	if err := deballerCrate(crate("x-1.0.0/Cargo.toml", "x-1.0.0/src/lib.rs"), "x-1.0.0", d, "abc"); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(filepath.Join(d, ".cargo-checksum.json")); !bytes.Contains(b, []byte(`"package": "abc"`)) || !bytes.Contains(b, []byte("src/lib.rs")) {
		t.Fatalf("somme cargo : %s", b)
	}
	for _, n := range []string{"x-1.0.0/../evade", "autre/fichier", "/abs"} {
		if err := deballerCrate(crate(n), "x-1.0.0", filepath.Join(t.TempDir(), "y"), "abc"); err == nil {
			t.Errorf("membre %s accepté", n)
		}
	}
}
