package debian

import (
	"archive/tar"
	"bytes"
	"fmt"
	"slices"
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »).

func TestDuplicateFieldRefused(t *testing.T) {
	ps, err := ParseParagraphs(strings.NewReader("Package: a\nVersion: 1\n\nPackage: b\n"))
	if err != nil || len(ps) != 2 {
		t.Fatalf("one field per paragraph: %v %v", ps, err)
	}
	// deb822 names are case-insensitive
	for _, s := range []string{"SHA256: a\nSHA256: b\n", "Package: a\nSHA256: a\nsha256: b\n"} {
		if _, err := ParseParagraphs(strings.NewReader(s)); err == nil || !strings.Contains(err.Error(), "duplicate field") {
			t.Errorf("%q: duplicate field expected, got %v", s, err)
		}
	}
}

func TestClearsignedWithoutSignatureRefused(t *testing.T) {
	const signed = "-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA512\n\nSuite: stable\n"
	if s, err := ClearsignedText([]byte(signed + "-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n")); err != nil || s != "Suite: stable\n" {
		t.Fatalf("signed text: %q %v", s, err)
	}
	if s, err := ClearsignedText([]byte(signed)); err == nil || !strings.Contains(err.Error(), "no signature block") {
		t.Errorf("no signature block expected, got %q %v", s, err)
	}
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »).

func TestLineWithoutFieldNameRefused(t *testing.T) {
	for _, s := range []string{"Package: a\nno field here\n", "Package: a\n: x\n", "Package: a\nTwo words: x\n"} {
		if ps, err := ParseParagraphs(strings.NewReader(s)); err == nil || !strings.Contains(err.Error(), "no field name") {
			t.Errorf("%q: no field name expected, got %v %v", s, ps, err)
		}
	}
}

// After an architecture qualifier, nothing else reads the restriction.
func TestRelationRestrictionRefused(t *testing.T) {
	if r, err := ParseRelations("perl:any"); err != nil || len(r) != 1 {
		t.Fatalf("%v %v", r, err)
	}
	for _, s := range []string{"perl:any [amd64]", "perl:any <!nocheck>"} {
		if r, err := ParseRelations(s); err == nil || !strings.Contains(err.Error(), "architecture or profile restriction") {
			t.Errorf("%q: restriction expected, got %v %v", s, r, err)
		}
	}
}

// Refusals never reached until then (cadrage-mutations.md, « 83 refus jamais atteints de cinq paquets »).

func refusedWith(t *testing.T, what string, err error, part string) {
	t.Helper()
	if err == nil || !strings.Contains(err.Error(), part) {
		t.Errorf("%s: refusal holding %q expected, got %v", what, part, err)
	}
}

func TestContinuationWithoutFieldRefused(t *testing.T) {
	_, err := ParseParagraphs(strings.NewReader("Package: a\n\n continued\n"))
	refusedWith(t, "continuation first in its paragraph", err, "continuation without a field")
}

func TestClearsignedFormRefused(t *testing.T) {
	const head, sig = "-----BEGIN PGP SIGNED MESSAGE-----\n", "-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n"
	if s, err := ClearsignedText([]byte(head + "Hash: SHA512\n\nSuite: stable\n- -x\n" + sig)); err != nil || s != "Suite: stable\n-x\n" {
		t.Fatalf("dash-escaped line: %q %v", s, err)
	}
	for _, c := range [][2]string{
		{strings.Replace(head, "SIGNED", "SIGNEX", 1) + "Hash: SHA512\n\nSuite: stable\n" + sig, "not a clearsigned message"},
		{head + "Hash: SHA512\nSuite: stable\n", "no end of armor headers"},
		{head + "Hash: SHA512\nComment: x\n\nSuite: stable\n" + sig, "unexpected armor header"},
		{head + "Hash: SHA512\n\nSuite: stable\n-Codename: trixie\n" + sig, "is not escaped"},
	} {
		_, err := ClearsignedText([]byte(c[0]))
		refusedWith(t, c[0], err, c[1])
	}
}

func TestReleaseSHA256Refused(t *testing.T) {
	sum := strings.Repeat("a", 64)
	read := func(field string) (map[string]IndexFile, error) {
		ps, err := ParseParagraphs(strings.NewReader("Suite: stable\n" + field))
		if err != nil {
			t.Fatal(err)
		}
		return ReleaseSHA256(ps[0])
	}
	if m, err := read("SHA256:\n " + sum + " 12 main/Packages\n"); err != nil || m["main/Packages"].Size != 12 {
		t.Fatalf("%v %v", m, err)
	}
	for _, c := range [][2]string{
		{"SHA256:\n " + strings.ToUpper(sum) + " 12 main/Packages\n", "SHA256 line unreadable"},
		{"SHA256:\n " + sum + " 12 main/Packages more\n", "SHA256 line unreadable"},
		{"SHA256:\n " + sum + " -1 main/Packages\n", "size unreadable"},
		{"SHA256:\n " + sum + " x main/Packages\n", "size unreadable"},
		{"MD5Sum:\n " + sum[:32] + " 12 main/Packages\n", "no SHA256 field"},
	} {
		_, err := read(c[0])
		refusedWith(t, c[0], err, c[1])
	}
}

// ar writes an ar archive; a member is its name, its data and, when given, the text of its size.
func ar(members ...[]string) []byte {
	b := []byte("!<arch>\n")
	for _, m := range members {
		size := fmt.Sprint(len(m[1]))
		if len(m) > 2 {
			size = m[2]
		}
		b = append(b, fmt.Sprintf("%-16s%-12s%-6s%-6s%-8s%-10s`\n%s", m[0], "0", "0", "0", "100644", size, m[1])...)
		if len(m[1])%2 == 1 {
			b = append(b, '\n')
		}
	}
	return slices.Clip(b)
}

func TestArRefused(t *testing.T) {
	good := ar([]string{"a", "x"}, []string{"b", "yy"})
	if ms, err := readAr(good); err != nil || len(ms) != 2 || string(ms[0].Data) != "x" || string(ms[1].Data) != "yy" {
		t.Fatalf("%v %v", ms, err)
	}
	change := func(i int, c byte) []byte {
		b := bytes.Clone(good)
		b[i] = c
		return b
	}
	for _, c := range []struct {
		b    []byte
		part string
	}{
		{slices.Clip(append(ar([]string{"b", "yy"}), "a short header"...)), "truncated ar header"},
		{change(8+58, '\''), "ar header magic"},
		{ar([]string{"a", "", "x"}), "ar member size"},
		{ar([]string{"a", "", "9"}), "ar member size"},
		{change(8+60+1, 'x'), "ar padding"},
	} {
		_, err := readAr(c.b)
		refusedWith(t, string(c.b), err, c.part)
	}
}

// tarOf writes a tar holding the given files, name then content.
func tarOf(files ...string) string {
	var b bytes.Buffer
	w := tar.NewWriter(&b)
	for i := 0; i < len(files); i += 2 {
		w.WriteHeader(&tar.Header{Name: files[i], Mode: 0o644, Size: int64(len(files[i+1])), Typeflag: tar.TypeReg})
		w.Write([]byte(files[i+1]))
	}
	w.Close()
	return b.String()
}

func TestDebRefused(t *testing.T) {
	version, control := []string{"debian-binary", "2.0\n"}, []string{"control.tar", tarOf("./control", "Package: a\nVersion: 1\n")}
	data := []string{"data.tar", tarOf("./usr/share/doc/a/copyright", "MIT")}
	if d, err := ReadDeb(ar(version, control, data)); err != nil || d.Control.Get("Version") != "1" || string(d.Copyright) != "MIT" {
		t.Fatalf("%v %v", d, err)
	}
	noise := strings.Repeat("not a tar ", 60)
	for _, c := range []struct {
		what, part string
		b          []byte
	}{
		{"zstd", "compression of data.tar.zst not supported", ar(version, control, []string{"data.tar.zst", data[1]})},
		{"two members", "unexpected member order", ar(version, control)},
		{"third member not data", "unexpected member order", ar(version, control, []string{"other.tar", data[1]})},
		{"format 3.0", "not supported", ar([]string{"debian-binary", "3.0\n"}, control, data)},
		{"two paragraphs", "control unreadable", ar(version, []string{"control.tar", tarOf("./control", "Package: a\n\nPackage: b\n")}, data)},
		{"data", "data.tar unreadable", ar(version, control, []string{"data.tar", noise})},
		{"control", "tar unreadable", ar(version, []string{"control.tar", noise}, data)},
	} {
		_, err := ReadDeb(c.b)
		refusedWith(t, c.what, err, c.part)
	}
}

func TestPackagesRefused(t *testing.T) {
	good := "Package: a\nVersion: 1\nArchitecture: all\nFilename: pool/a.deb\nSize: 3\nSHA256: " + strings.Repeat("a", 64) + "\nDepends: bc\n"
	if ps, err := ParsePackages(strings.NewReader(good)); err != nil || len(ps) != 1 {
		t.Fatalf("%v %v", ps, err)
	}
	for _, c := range [][3]string{
		{"Filename: pool/a.deb\n", "", "incomplete"},
		{"SHA256: a", "SHA256: A", "incomplete"},
		{"Version: 1", "Version: a1", "Packages: a: version"},
		{"Size: 3", "Size: -3", "size unreadable"},
		{"Size: 3", "Size: 3x", "size unreadable"},
		{"Depends: bc", "Depends: B", "Packages: a: Depends"},
	} {
		_, err := ParsePackages(strings.NewReader(strings.Replace(good, c[0], c[1], 1)))
		refusedWith(t, c[1], err, c[2])
	}
}

func TestVersionRefused(t *testing.T) {
	if v, err := ParseVersion("1:2.0~rc1-3+b1"); err != nil || v.Epoch != 1 || v.Upstream != "2.0~rc1" || v.Revision != "3+b1" {
		t.Fatalf("%v %v", v, err)
	}
	for _, c := range [][2]string{
		{"x:1.0", "epoch unreadable"}, {"-1:1.0", "epoch unreadable"}, {"1.0-", "empty revision"},
		{"a1.0", "must start with a digit"}, {"1.0_1", "not allowed"}, {"1.0-1/2", "not allowed"},
	} {
		_, err := ParseVersion(c[0])
		refusedWith(t, c[0], err, c[1])
	}
}

func TestRelationRefused(t *testing.T) {
	if r, err := ParseRelations("libc6 (>= 2.34), perl:any | awk"); err != nil || len(r) != 2 || r[0][0].Op != ">=" || len(r[1]) != 2 {
		t.Fatalf("%v %v", r, err)
	}
	for _, c := range [][2]string{
		{"libc6 (>= 2.34", "unclosed version"}, {"libc6 (2.34)", "operator unreadable"},
		{"libc6 (>= a)", "must start with a digit"}, {"Libc6", "package name unreadable"}, {"libc6 2.34", "package name unreadable"},
	} {
		_, err := ParseRelations(c[0])
		refusedWith(t, c[0], err, c[1])
	}
}
