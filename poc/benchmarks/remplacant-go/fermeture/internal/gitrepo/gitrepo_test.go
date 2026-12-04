package gitrepo

import (
	"bytes"
	"compress/zlib"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"testing"
)

// Values taken from the repository tar and stored-deflate steps of fermer.py (frozen at 2c396824), on 2026-12-04.
func TestTarEqualsOracle(t *testing.T) {
	o := map[string]Object{
		"0123456789abcdef0123456789abcdef01234567": {"blob", []byte("hello\n")},
		"fedcba9876543210fedcba9876543210fedcba98": {"tree", nil},
	}
	b := Tar(o, "89abcdef0123456789abcdef0123456789abcdef")
	s := sha256.Sum256(b)
	if len(b) != 10240 || hex.EncodeToString(s[:]) != "7f53483e14a58c1ecf42336adc03aa7898b38be8c717d82b4efb96728531090d" {
		t.Fatalf("tar differs from the oracle: %d bytes, %x", len(b), s)
	}
}

func TestDeflateStoredEqualsOracleAndReadable(t *testing.T) {
	x := bytes.Repeat([]byte("x"), 70000)
	d := DeflateStored(x)
	s := sha256.Sum256(d)
	if hex.EncodeToString(s[:]) != "6e6cf4eadb629e88ff434372a0270ffc441b30c22eee26221b47d805f34624f4" {
		t.Fatalf("stored deflate differs from the oracle: %x", s)
	}
	z, err := zlib.NewReader(bytes.NewReader(d))
	if err != nil {
		t.Fatal(err)
	}
	y, _ := io.ReadAll(z)
	if !bytes.Equal(x, y) {
		t.Fatal("wrong read-back")
	}
}

func TestReadTarRecomputesNames(t *testing.T) {
	c := []byte("hello\n")
	n := ObjectName("blob", c)
	b := Tar(map[string]Object{n: {"blob", c}}, n)
	o, err := ReadTar(b)
	if err != nil || string(o[n].Content) != "hello\n" {
		t.Fatalf("read-back: %v", err)
	}
	falsy := Tar(map[string]Object{"0000000000000000000000000000000000000000": {"blob", c}}, n)
	if _, err := ReadTar(falsy); err == nil {
		t.Fatal("an object that does not match its name must be refused")
	}
}
