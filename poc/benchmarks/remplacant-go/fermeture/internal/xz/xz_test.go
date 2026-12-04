package xz

import (
	"bytes"
	"io"
	"math/rand"
	"os"
	"os/exec"
	"testing"
)

// xzBinary returns the xz command used as a reference, or skips the test.
func xzBinary(t *testing.T) string {
	t.Helper()
	for _, p := range []string{os.Getenv("XZ"), "/usr/bin/xz", "/home/linuxbrew/.linuxbrew/bin/xz"} {
		if p != "" {
			if _, err := os.Stat(p); err == nil {
				return p
			}
		}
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
