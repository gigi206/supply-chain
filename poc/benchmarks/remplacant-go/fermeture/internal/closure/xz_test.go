package closure

import (
	"encoding/hex"
	"os"
	"path/filepath"
	"testing"
)

// pkg-1.0.tar.xz made once with GNU tar and xz -6: pkg-1.0/Cargo.lock ("# lock\nversion = 3\n") and pkg-1.0/README.
var tarXZ = "" +
	"fd377a585a000004e6d6b44604c0a801805021011600000000000000582a6709e027ff00a05d00381ac91577711c2d1426e9" +
	"2bd477ab0dd8905108ae8ff74fc8db21c9ecd4411767d414a096aac88c628e56022523e5cf4cfd9c4977c4589640c2b4d1d1" +
	"dc129eab6eeeedbf49f37e049dc5ce7f385424b532a8a3d343c96cc57d9c03ca7d46afada570bcbe8bd434d362a9fb92c8f3" +
	"6834cf67e1c2a40d15e74bef8f8760f88b6b6e2e2c45eb53192ccf8c47688627989a47ef2a32b43141346140b1a319780000" +
	"25ff629ed5916fda0001c401805000004439a9f5b1c467fb020000000004595a" +
	""

func TestLocksInReadsTarXZ(t *testing.T) {
	b, err := hex.DecodeString(tarXZ)
	if err != nil {
		t.Fatal(err)
	}
	p := filepath.Join(t.TempDir(), "pkg-1.0.tar.xz")
	if err := os.WriteFile(p, b, 0o644); err != nil {
		t.Fatal(err)
	}
	l, err := locksIn(p)
	if err != nil || len(l) != 1 || l[0] != "# lock\nversion = 3\n" {
		t.Fatalf("%q %v", l, err)
	}
	b[len(b)/2] ^= 1
	if err := os.WriteFile(p, b, 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := locksIn(p); err == nil {
		t.Fatal("altered .tar.xz accepted")
	}
}
