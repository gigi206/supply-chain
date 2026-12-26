package rpm

import (
	"bytes"
	"encoding/binary"
	"slices"
	"strings"
	"testing"
)

// Refusals never reached until then (cadrage-mutations.md, « 83 refus jamais atteints de cinq paquets »): each input is sound but for the
// flaw under test.

func refusedWith(t *testing.T, what string, err error, part string) {
	t.Helper()
	if err == nil || !strings.Contains(err.Error(), part) {
		t.Errorf("%s: refusal holding %q expected, got %v", what, part, err)
	}
}

type rawTag struct {
	tag, kind uint32
	data      string
}

// rawHeader writes a header structure of single values.
func rawHeader(tags ...rawTag) []byte {
	be := binary.BigEndian
	h, store := []byte{0x8e, 0xad, 0xe8, 1, 0, 0, 0, 0}, ""
	h = be.AppendUint32(h, uint32(len(tags)))
	var idx []byte
	for _, x := range tags {
		for _, v := range []uint32{x.tag, x.kind, uint32(len(store)), 1} {
			idx = be.AppendUint32(idx, v)
		}
		store += x.data
	}
	h = be.AppendUint32(h, uint32(len(store)))
	return append(append(h, idx...), store...)
}

const mainAt = 96 + 16 // the lead, then an empty signature header

func rawRpm(tags ...rawTag) []byte {
	b := make([]byte, 96)
	copy(b, []byte{0xed, 0xab, 0xee, 0xdb})
	return slices.Clip(append(append(b, rawHeader()...), rawHeader(tags...)...))
}

func TestReadRefused(t *testing.T) {
	names := []rawTag{{tagName, 6, "a\x00"}, {tagVersion, 6, "1\x00"}, {tagRelease, 6, "2\x00"}, {tagArch, 6, "noarch\x00"}, {tagSourceRPM, 6, "a.src.rpm\x00"}}
	file := func(index string) []rawTag {
		return append(names[:len(names):len(names)], rawTag{tagDirIndexes, 4, index}, rawTag{tagBaseNames, 8, "f\x00"}, rawTag{tagDirNames, 8, "/d/\x00"})
	}
	good := rawRpm(file("\x00\x00\x00\x00")...)
	if p, err := Read(good); err != nil || p.EVR() != "0:1-2" || len(p.Files) != 1 || p.Files[0].Path != "/d/f" {
		t.Fatalf("%v %v", p, err)
	}
	change := func(i int, c byte) []byte {
		b := slices.Clip(bytes.Clone(good))
		b[i] = c
		return b
	}
	for _, c := range []struct {
		what, part string
		b          []byte
	}{
		{"lead", "not an rpm file", change(0, 0)},
		{"magic of the signature header", "header magic", change(96, 0)},
		{"magic of the main header", "header magic", change(mainAt, 0)},
		{"no main header", "header magic", slices.Clip(good[:mainAt])},
		{"store past the end", "header size", change(mainAt+13, 1)},
		{"tag past the store", "out of the store", change(mainAt+16+8+1, 1)},
		{"no arch", "name, version, release or arch missing", rawRpm(names[:3]...)},
		{"no name", "name, version, release or arch missing", rawRpm(names[1:]...)},
		{"directory index", "file list inconsistent", rawRpm(file("\x00\x00\x00\x01")...)},
		{"no directory index", "file list inconsistent", rawRpm(append(names[:len(names):len(names)], rawTag{tagBaseNames, 8, "f\x00"})...)},
	} {
		_, err := Read(c.b)
		refusedWith(t, c.what, err, c.part)
	}
}

func TestRichRefused(t *testing.T) {
	sat := func(Dep) []int { return []int{1} }
	for _, s := range []string{"(a and b)", "(a if b else c)", "((a or b) and c)"} {
		if _, ok, _, err := EvalRich(s, sat); err != nil || !ok {
			t.Fatalf("%s: %v %v", s, ok, err)
		}
	}
	for _, c := range [][2]string{
		{"(a and", "truncated"}, {"(a and b else c)", "else without if"}, {"(a nand b)", `operator "nand"`},
		{"(a and b", "unclosed"}, {"a b)", "no parenthesis"}, {"(a and b) c", "trailing text"},
	} {
		_, _, _, err := EvalRich(c[0], sat)
		refusedWith(t, c[0], err, c[1])
	}
}
