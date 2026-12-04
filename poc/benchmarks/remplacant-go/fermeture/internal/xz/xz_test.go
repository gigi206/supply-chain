package xz

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io"
	"math/rand"
	"os/exec"
	"testing"
)

// vector: a tar made once with GNU tar and compressed by xz -6 (no xz command needed for this test).
var vector = "" +
	"fd377a585a000004e6d6b44604c0a801805021011600000000000000582a6709e027ff00a05d00381ac91577711c2d1426e9" +
	"2bd477ab0dd8905108ae8ff74fc8db21c9ecd4411767d414a096aac88c628e56022523e5cf4cfd9c4977c4589640c2b4d1d1" +
	"dc129eab6eeeedbf49f37e049dc5ce7f385424b532a8a3d343c96cc57d9c03ca7d46afada570bcbe8bd434d362a9fb92c8f3" +
	"6834cf67e1c2a40d15e74bef8f8760f88b6b6e2e2c45eb53192ccf8c47688627989a47ef2a32b43141346140b1a319780000" +
	"25ff629ed5916fda0001c401805000004439a9f5b1c467fb020000000004595a" +
	""

func TestEmbeddedVector(t *testing.T) {
	b, _ := hex.DecodeString(vector)
	got, err := decode(b)
	if err != nil || fmt.Sprintf("%x", sha256.Sum256(got)) != "486f501a1d99e5470ad6de97522d5c3e93ce3c2e6cf51ce82dc8f07bcb7d26f7" {
		t.Fatalf("%d bytes, %v", len(got), err)
	}
}

// xzBinary returns the xz command used as a reference, or skips the test.
func xzBinary(t *testing.T) string {
	t.Helper()
	if p, err := exec.LookPath("xz"); err == nil {
		return p
	}
	t.Skip("no xz command to compare with")
	return ""
}

func decode(b []byte) ([]byte, error) {
	r, err := NewReader(bytes.NewReader(b))
	if err != nil {
		return nil, err
	}
	return io.ReadAll(r)
}

// samples builds inputs that exercise literals, short and long matches, repeated matches and incompressible runs.
func samples() [][]byte {
	rng := rand.New(rand.NewSource(1))
	random := make([]byte, 300000)
	rng.Read(random)
	var text bytes.Buffer
	words := []string{"closure", "lockfile", "digest", "edge", "scope", "package", "version", "\n", " ", "{", "}"}
	for text.Len() < 2_000_000 {
		text.WriteString(words[rng.Intn(len(words))])
	}
	mixed := append(append([]byte{}, text.Bytes()[:500000]...), random[:100000]...)
	mixed = append(mixed, text.Bytes()[:700000]...)
	return [][]byte{{}, []byte("a"), bytes.Repeat([]byte("ab"), 100000), random, text.Bytes(), mixed}
}

func TestAgainstXZCommand(t *testing.T) {
	bin := xzBinary(t)
	opts := [][]string{
		{"-0"}, {"-6"}, {"-9e"}, {"--check=crc32"}, {"--check=sha256"}, {"--check=none"},
		{"--block-size=65536"}, {"--lzma2=preset=6,lc=0,lp=4,pb=0"}, {"--lzma2=preset=1,lc=4,lp=0,pb=4"},
		{"--lzma2=preset=6,mode=fast,nice=8"}, {"-T2", "--block-size=300000"},
	}
	for i, in := range samples() {
		for _, o := range opts {
			cmd := exec.Command(bin, append([]string{"-c", "-q"}, o...)...)
			cmd.Stdin = bytes.NewReader(in)
			comp, err := cmd.Output()
			if err != nil {
				t.Fatalf("xz %v: %v", o, err)
			}
			got, err := decode(comp)
			if err != nil {
				t.Fatalf("sample %d, xz %v: %v", i, o, err)
			}
			if !bytes.Equal(got, in) {
				t.Fatalf("sample %d, xz %v: output differs (%d bytes, want %d)", i, o, len(got), len(in))
			}
		}
	}
}

func TestConcatenatedStreamsAndPadding(t *testing.T) {
	bin := xzBinary(t)
	var all, want []byte
	for _, s := range []string{"first stream\n", "second stream\n"} {
		cmd := exec.Command(bin, "-c")
		cmd.Stdin = bytes.NewReader([]byte(s))
		c, err := cmd.Output()
		if err != nil {
			t.Fatal(err)
		}
		all = append(append(all, c...), 0, 0, 0, 0)
		want = append(want, s...)
	}
	got, err := decode(all)
	if err != nil || !bytes.Equal(got, want) {
		t.Fatalf("%q %v", got, err)
	}
}

func TestEveryFlippedByteIsRefusedOrDetected(t *testing.T) {
	bin := xzBinary(t)
	in := samples()[4][:200000]
	cmd := exec.Command(bin, "-c", "-6")
	cmd.Stdin = bytes.NewReader(in)
	comp, err := cmd.Output()
	if err != nil {
		t.Fatal(err)
	}
	rng := rand.New(rand.NewSource(2))
	for k := 0; k < 300; k++ {
		alt := append([]byte(nil), comp...)
		i := rng.Intn(len(alt))
		alt[i] ^= byte(1 + rng.Intn(255))
		got, err := decode(alt)
		if err == nil && !bytes.Equal(got, in) {
			t.Fatalf("byte %d altered: wrong output accepted", i)
		}
	}
}
