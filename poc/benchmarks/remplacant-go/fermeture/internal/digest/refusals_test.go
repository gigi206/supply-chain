package digest

import (
	"archive/zip"
	"bytes"
	"encoding/binary"
	"slices"
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): each input is sound but for the flaw under test.

func refusedWith(t *testing.T, what string, err error, part string) {
	t.Helper()
	if err == nil || !strings.Contains(err.Error(), part) {
		t.Errorf("%s: refusal holding %q expected, got %v", what, part, err)
	}
}

func TestH1ZipDuplicateNamesRefused(t *testing.T) {
	mk := func(names ...string) []byte {
		var b bytes.Buffer
		w := zip.NewWriter(&b)
		for _, n := range names {
			f, err := w.Create(n)
			if err != nil {
				t.Fatal(err)
			}
			f.Write([]byte(n))
		}
		w.Close()
		return b.Bytes()
	}
	if _, err := H1Zip(mk("m@v1/a", "m@v1/b")); err != nil {
		t.Fatal(err)
	}
	_, err := H1Zip(mk("m@v1/a", "m@v1/b", "m@v1/a"))
	refusedWith(t, "name twice", err, "duplicate names")
}

func TestVerifyAmong(t *testing.T) {
	b := []byte("jar")
	other := strings.Repeat("0", 64)
	sha1, _ := Hex("sha1", b)
	ok, err := VerifyAmong(b, map[string][]string{"sha256": {other, SHA256(b)}, "sha1": {sha1}})
	if err != nil || ok["sha256"] != SHA256(b) || ok["sha1"] != sha1 {
		t.Fatalf("one of the allowed values: %v %v", ok, err)
	}
	_, err = VerifyAmong(b, map[string][]string{"sha256": {other}})
	refusedWith(t, "no allowed value", err, "none of the 1 allowed")
	// a right sha256 does not make up for a wrong sha1
	_, err = VerifyAmong(b, map[string][]string{"sha1": {strings.Repeat("0", 40)}, "sha256": {SHA256(b)}})
	refusedWith(t, "sha1 wrong beside a right sha256", err, "sha1 digest mismatch")
	_, err = VerifyAmong(b, map[string][]string{"sha1": {sha1}})
	refusedWith(t, "sha1 alone", err, "no strong digest")
	_, err = VerifyAmong(b, nil)
	refusedWith(t, "no digest", err, "no strong digest")
}

// zipEntry is one member of a hand-made zip: its record in the central directory points at local, which may differ from its place.
type zipEntry struct {
	name  string
	data  string
	sig   string // signature of the local header ("" : PK\x03\x04)
	extra int    // added to the compressed size of the local header
}

// rawZip writes stored members, then gap, then the central directory; twice repeats the last central record.
func rawZip(es []zipEntry, gap string, twice bool) []byte {
	le := binary.LittleEndian
	var b, cd []byte
	n := 0
	for i, e := range es {
		off := len(b)
		h := make([]byte, 30)
		copy(h, "PK\x03\x04")
		if e.sig != "" {
			copy(h, e.sig)
		}
		le.PutUint32(h[18:], uint32(len(e.data)+e.extra))
		le.PutUint32(h[22:], uint32(len(e.data)+e.extra))
		le.PutUint16(h[26:], uint16(len(e.name)))
		b = append(append(append(b, h...), e.name...), e.data...)
		c := make([]byte, 46)
		copy(c, "PK\x01\x02")
		le.PutUint32(c[20:], uint32(len(e.data)))
		le.PutUint32(c[24:], uint32(len(e.data)))
		le.PutUint16(c[28:], uint16(len(e.name)))
		le.PutUint32(c[42:], uint32(off))
		c = append(c, e.name...)
		cd = append(cd, c...)
		n++
		if twice && i == len(es)-1 {
			cd = append(cd, c...)
			n++
		}
	}
	b = append(b, gap...)
	end := make([]byte, 22)
	copy(end, "PK\x05\x06")
	le.PutUint16(end[8:], uint16(n))
	le.PutUint16(end[10:], uint16(n))
	le.PutUint32(end[12:], uint32(len(cd)))
	le.PutUint32(end[16:], uint32(len(b)))
	return append(append(b, cd...), end...)
}

func TestNugetUnsigned(t *testing.T) {
	const p7s = ".signature.p7s"
	a, s := zipEntry{name: "a.nuspec", data: "<package/>"}, zipEntry{name: p7s, data: "signature"}
	plain := rawZip([]zipEntry{a}, "", false)
	if got, err := NugetUnsigned(rawZip([]zipEntry{a, s}, "", false)); err != nil || !bytes.Equal(got, plain) {
		t.Fatalf("signature removed: %v\n%x\n%x", err, got, plain)
	}
	if got, err := NugetUnsigned(plain); err != nil || !bytes.Equal(got, plain) {
		t.Fatalf("package without a signature changed: %v", err)
	}
	broken := s
	broken.sig = "PK\x03\x05"
	covering := s // its local size covers the entry that follows it, up to the central directory
	covering.extra = 30 + len(a.name) + len(a.data)
	for _, c := range []struct {
		what, part string
		b          []byte
	}{
		{"two central records of the signature", "two signatures", rawZip([]zipEntry{a, s}, "", true)},
		{"local header of the signature", "unreadable local header", rawZip([]zipEntry{a, broken}, "", false)},
		{"bytes between the signature and the directory", "not the last entry", rawZip([]zipEntry{a, s}, "gap", false)},
		{"entry inside the signature's extent", "entry after the signature", rawZip([]zipEntry{covering, a}, "", false)},
	} {
		_, err := NugetUnsigned(c.b)
		refusedWith(t, c.what, err, c.part)
	}
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »): the CRC of a member is wrong, its bytes
// are right, so that the h1 would be the one of go.sum. go reads its archives with the same library, which refuses this one.
func TestH1ZipBadCRCRefused(t *testing.T) {
	var b bytes.Buffer
	w := zip.NewWriter(&b)
	f, err := w.CreateHeader(&zip.FileHeader{Name: "m@v1/a", Method: zip.Store})
	if err != nil {
		t.Fatal(err)
	}
	f.Write([]byte("a"))
	w.Close()
	if _, err := H1Zip(b.Bytes()); err != nil {
		t.Fatal(err)
	}
	flaw := bytes.Clone(b.Bytes())
	flaw[bytes.LastIndex(flaw, []byte("PK\x01\x02"))+16] ^= 1
	_, err = H1Zip(flaw)
	refusedWith(t, "CRC of a member", err, "unreadable Go archive")
}

// Refusals never reached until then (cadrage-mutations.md, « 83 refus jamais atteints de cinq paquets »).

func TestUnknownAlgorithmRefused(t *testing.T) {
	_, err := Hex("blake2b", []byte("x"))
	refusedWith(t, "blake2b", err, "unexpected algorithm: blake2b")
}

func TestH1ZipUnreadableRefused(t *testing.T) {
	_, err := H1Zip([]byte("not a zip"))
	refusedWith(t, "text", err, "not a zip file")
	b := rawZip([]zipEntry{{name: "m@v1/a", data: "a"}}, "", false)
	b[bytes.LastIndex(b, []byte("PK\x01\x02"))+10] = 99 // compression method
	_, err = H1Zip(b)
	refusedWith(t, "unknown compression", err, "unreadable Go archive")
}

func TestNugetDirectoryRefused(t *testing.T) {
	good := rawZip([]zipEntry{{name: "a.nuspec", data: "<package/>"}, {name: "b.dll", data: "MZ"}}, "", false)
	if _, err := NugetUnsigned(good); err != nil {
		t.Fatal(err)
	}
	end, last := bytes.LastIndex(good, []byte("PK\x05\x06")), bytes.LastIndex(good, []byte("PK\x01\x02"))
	change := func(i int, c byte) []byte {
		b := bytes.Clone(good)
		b[i] = c
		return b
	}
	for _, c := range []struct {
		what, part string
		b          []byte
	}{
		{"end record cut", "end of central directory missing", slices.Clip(good[:end+10])},
		{"no end record", "end of central directory missing", []byte("text")},
		{"second disk", "unexpected form", change(end+4, 1)},
		{"entries on this disk", "unexpected form", change(end+8, 1)},
		{"directory elsewhere", "unexpected form", change(end+16, good[end+16]-1)},
		{"record signature", "unreadable central directory", change(last+3, 3)},
		{"name past the end", "truncated zip", slices.Clip(change(last+29, 0xFF))},
	} {
		_, err := NugetUnsigned(c.b)
		refusedWith(t, c.what, err, c.part)
	}
}
