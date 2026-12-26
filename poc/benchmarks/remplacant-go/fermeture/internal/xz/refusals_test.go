package xz

import (
	"bytes"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"hash/crc32"
	"hash/crc64"
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): each stream breaks a single integrity field and
// keeps every other one right, so that the reader would accept it without the refusal under test. No xz command is needed.

// flaws says which field of storedStream is wrong; the zero value is a sound stream.
type flaws struct {
	headerCRC, blockCRC, check, indexCRC, footerCRC byte // xor of the first byte of the field
	compSize, uncompSize                            int  // added to the sizes of the block header
	recordUnpadded, recordSize                      int  // added to the index record
	backward                                        int  // added to the backward size
	footerCheck                                     byte // xor of the check type of the footer
}

// storedStream writes data as one block of one uncompressed LZMA2 chunk, both sizes in the block header.
func storedStream(data []byte, check byte, f flaws) []byte {
	crc := func(b []byte, x byte) []byte {
		r := binary.LittleEndian.AppendUint32(nil, crc32.ChecksumIEEE(b))
		r[0] ^= x
		return r
	}
	vli := func(n int) (r []byte) {
		for ; n >= 0x80; n >>= 7 {
			r = append(r, byte(n)|0x80)
		}
		return append(r, byte(n))
	}
	pad := func(b []byte) []byte {
		for len(b)%4 != 0 {
			b = append(b, 0)
		}
		return b
	}
	var out bytes.Buffer
	out.Write(magic)
	out.Write([]byte{0, check})
	out.Write(crc([]byte{0, check}, f.headerCRC))

	comp := append([]byte{1, byte((len(data) - 1) >> 8), byte(len(data) - 1)}, data...)
	comp = append(comp, 0)
	h := []byte{0, 0xC0}
	h = append(h, vli(len(comp)+f.compSize)...)
	h = append(h, vli(len(data)+f.uncompSize)...)
	h = pad(append(h, 0x21, 1, 0))
	h[0] = byte(len(h) / 4)
	out.Write(h)
	out.Write(crc(h, f.blockCRC))
	out.Write(pad(append([]byte(nil), comp...)))
	var sum []byte
	switch check {
	case checkCRC32:
		sum = binary.LittleEndian.AppendUint32(nil, crc32.ChecksumIEEE(data))
	case checkCRC64:
		sum = binary.LittleEndian.AppendUint64(nil, crc64.Checksum(data, crc64Table))
	case checkSHA256:
		s := sha256.Sum256(data)
		sum = s[:]
	}
	if len(sum) > 0 {
		sum[0] ^= f.check
	}
	out.Write(sum)

	idx := append([]byte{0, 1}, vli(len(h)+4+len(comp)+len(sum)+f.recordUnpadded)...)
	idx = pad(append(idx, vli(len(data)+f.recordSize)...))
	out.Write(idx)
	out.Write(crc(idx, f.indexCRC))
	foot := binary.LittleEndian.AppendUint32(nil, uint32(len(idx)/4+f.backward)) // index with its CRC, in words, less one
	foot = append(foot, 0, check^f.footerCheck)
	out.Write(crc(foot, f.footerCRC))
	out.Write(foot)
	out.WriteString("YZ")
	return out.Bytes()
}

func refusedFor(t *testing.T, b []byte, reason string) {
	t.Helper()
	_, err := decode(b)
	if !errors.Is(err, ErrFormat) || !strings.HasSuffix(err.Error(), ": "+reason) {
		t.Errorf("%q expected, got %v", reason, err)
	}
}

func TestEachIntegrityFieldRefusedAlone(t *testing.T) {
	data := []byte("closure reads what the lockfile gives\n")
	for _, check := range []byte{checkNone, checkCRC32, checkCRC64, checkSHA256} {
		if got, err := decode(storedStream(data, check, flaws{})); err != nil || !bytes.Equal(got, data) {
			t.Fatalf("sound stream, check %#x: %q %v", check, got, err)
		}
	}
	for _, c := range []struct {
		f      flaws
		reason string
	}{
		{flaws{headerCRC: 1}, "stream header CRC32 mismatch"},
		{flaws{blockCRC: 1}, "block header CRC32 mismatch"},
		{flaws{compSize: 1}, "compressed size differs from the block header"},
		{flaws{uncompSize: 1}, "uncompressed size differs from the block header"},
		{flaws{recordUnpadded: 1}, "index record differs from the block"},
		{flaws{recordSize: 1}, "index record differs from the block"},
		{flaws{indexCRC: 1}, "index CRC32 mismatch"},
		{flaws{footerCRC: 1}, "stream footer CRC32 mismatch"},
		{flaws{backward: 1}, "backward size differs from the index size"},
		{flaws{footerCheck: checkCRC32 ^ checkCRC64}, "stream footer differs from the header"},
	} {
		refusedFor(t, storedStream(data, checkCRC32, c.f), c.reason)
	}
	for _, check := range []byte{checkCRC32, checkCRC64, checkSHA256} {
		refusedFor(t, storedStream(data, check, flaws{check: 1}), "block check mismatch")
	}
}

// An LZMA chunk that announces one byte more than its range coder reads: the byte is the end marker of the block, so the sizes of the
// block, the index and the check all stay right.
func TestChunkPackedSizeRefused(t *testing.T) {
	b, _ := hex.DecodeString(vector)
	const packed = 12 + 20 + 3 // stream header, block header, then control byte and unpacked size
	if b[packed] != 0 || b[packed+1] != 0xa0 {
		t.Fatalf("packed size of the vector: %x", b[packed:packed+2])
	}
	b[packed+1]++
	refusedFor(t, b, "LZMA2 chunk packed size mismatch")
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »): an LZMA chunk that announces one byte
// less than its last match gives. Every other size and the check are those of the bytes really given.
func TestMatchBeyondTheChunkRefused(t *testing.T) {
	b, _ := hex.DecodeString(vector)
	const unpacked = 12 + 20 + 1 // stream header, block header, then control byte
	if b[unpacked] != 0x27 || b[unpacked+1] != 0xff {
		t.Fatalf("unpacked size of the vector: %x", b[unpacked:unpacked+2])
	}
	b[unpacked+1]--
	refusedFor(t, b, "LZMA match crosses the chunk end")
}

// Refusals never reached until then (cadrage-mutations.md, « 100 refus jamais atteints des lecteurs de formats »).

// rawStream is a stream without a check (type 0), written part by part: every CRC32 and size is that of the bytes really written, so
// that a part that is wrong is refused for itself only. The zero value of a field stands for the sound one.
type rawStream struct {
	magic       []byte
	flags, foot []byte // stream flags of the header and of the footer
	block       []byte // block header after its size byte, zero padding not needed
	comp        []byte // LZMA2 data; nil: no block at all
	size        int    // uncompressed size, for the index
	count       []byte // number of blocks, in the index
	blockPad    byte   // last byte of the block padding
	indexPad    byte   // last byte of the index padding
	tail        []byte
}

func (s rawStream) bytes(t *testing.T) []byte {
	t.Helper()
	or := func(a, b []byte) []byte {
		if a != nil {
			return a
		}
		return b
	}
	crc := func(b []byte) []byte { return binary.LittleEndian.AppendUint32(nil, crc32.ChecksumIEEE(b)) }
	pad := func(b []byte, last byte) []byte {
		n := len(b)
		for len(b)%4 != 0 {
			b = append(b, 0)
		}
		if last != 0 {
			if len(b) == n {
				t.Fatal("no padding to alter")
			}
			b[len(b)-1] = last
		}
		return b
	}
	vli := func(n int) (r []byte) {
		for ; n >= 0x80; n >>= 7 {
			r = append(r, byte(n)|0x80)
		}
		return append(r, byte(n))
	}
	var out []byte
	flags := or(s.flags, []byte{0, checkNone})
	out = append(append(append(out, or(s.magic, magic)...), flags...), crc(flags)...)
	idx := append([]byte{0}, or(s.count, []byte{0})...)
	if s.comp != nil {
		h := pad(append([]byte{0}, or(s.block, []byte{0, 0x21, 1, 0})...), 0)
		h[0] = byte(len(h) / 4)
		out = append(append(out, h...), crc(h)...)
		out = append(out, pad(bytes.Clone(s.comp), s.blockPad)...)
		idx = append([]byte{0}, or(s.count, []byte{1})...)
		idx = append(append(idx, vli(len(h)+4+len(s.comp))...), vli(s.size)...)
	}
	idx = pad(idx, s.indexPad)
	out = append(append(out, idx...), crc(idx)...)
	foot := append(binary.LittleEndian.AppendUint32(nil, uint32(len(idx)/4)), or(s.foot, flags)...)
	out = append(append(append(out, crc(foot)...), foot...), 'Y', 'Z')
	return append(out, s.tail...)
}

// zeroChunk is an LZMA chunk that gives one zero byte: a range coder that only holds zeros decodes zeros, whatever the properties.
func zeroChunk(control byte, props ...byte) []byte {
	return append(append([]byte{control, 0, 0, 0, 5}, props...), make([]byte, 6)...)
}

func rawChunk(control byte, data string) []byte {
	return append([]byte{control, byte((len(data) - 1) >> 8), byte(len(data) - 1)}, data...)
}

func chunks(p ...[]byte) []byte { return append(bytes.Join(p, nil), 0) }

const lcLpPb = 0x5d // lc=3, lp=0, pb=2

func TestSoundRawStreams(t *testing.T) {
	long := strings.Repeat("x", 200)
	next := rawStream{comp: chunks(rawChunk(1, "b")), size: 1}.bytes(t)
	for i, c := range []struct {
		s    rawStream
		want string
	}{
		{rawStream{}, ""},
		{rawStream{comp: chunks(rawChunk(1, "ab")), size: 2}, "ab"},
		{rawStream{comp: chunks(rawChunk(1, long)), size: 200}, long},
		{rawStream{comp: chunks(rawChunk(1, "a")), size: 1, tail: make([]byte, 4)}, "a"},
		{rawStream{comp: chunks(rawChunk(1, "a")), size: 1, tail: append(make([]byte, 4), next...)}, "ab"},
		{rawStream{comp: chunks(zeroChunk(0xE0, lcLpPb)), size: 1}, "\x00"},
		{rawStream{comp: chunks(zeroChunk(0xE0, lcLpPb), zeroChunk(0x80)), size: 2}, "\x00\x00"},
		{rawStream{comp: chunks(zeroChunk(0xE0, lcLpPb), rawChunk(2, "a"), zeroChunk(0xA0)), size: 3}, "\x00a\x00"},
		{rawStream{comp: chunks(rawChunk(1, "a"), zeroChunk(0xC0, lcLpPb)), size: 2}, "a\x00"},
		{rawStream{block: []byte{0x80, 0, 0x21, 1, 0}, comp: chunks()}, ""},
		{rawStream{block: []byte{0x80, 2, 0x21, 1, 0}, comp: chunks(rawChunk(1, "ab")), size: 2}, "ab"},
		{rawStream{block: []byte{0, 0x21, 1, 40}, comp: chunks(rawChunk(1, "a")), size: 1}, "a"},
	} {
		if got, err := decode(c.s.bytes(t)); err != nil || string(got) != c.want {
			t.Errorf("sound stream %d: %q %v", i, got, err)
		}
	}
}

func TestContainerFieldsRefusedAlone(t *testing.T) {
	a := chunks(rawChunk(1, "a"))
	next := rawStream{comp: a, size: 1}.bytes(t)
	for _, c := range []struct {
		s      rawStream
		reason string
	}{
		{rawStream{magic: []byte("\xfd7zXY\x00"), comp: a, size: 1}, "not an xz stream"},
		{rawStream{flags: []byte{1, 0}, foot: []byte{0, 0}, comp: a, size: 1}, "reserved stream flags"},
		{rawStream{flags: []byte{0, 2}, comp: a, size: 1}, "unsupported check type 0x2"},
		{rawStream{count: bytes.Repeat([]byte{0x80}, 9)}, "integer too long"},
		{rawStream{count: []byte{0x81, 0}, comp: a, size: 1}, "non-minimal integer"},
		{rawStream{count: []byte{2}, comp: a, size: 1}, "index lists 2 blocks, 1 decoded"},
		{rawStream{comp: chunks(rawChunk(1, strings.Repeat("x", 200))), size: 200, indexPad: 1}, "index padding"},
		{rawStream{comp: a, size: 1, tail: []byte{0}}, "stream padding not a multiple of four"},
		{rawStream{comp: a, size: 1, tail: append([]byte{0}, next...)}, "stream padding not a multiple of four"},
		{rawStream{block: []byte{0x04, 0x21, 1, 0}, comp: a, size: 1}, "reserved block flags"},
		{rawStream{block: []byte{0x80, 0x80, 0, 0x21, 1, 0}, comp: chunks()}, "block uncompressed size"},
		{rawStream{block: []byte{0x01, 0x21, 1, 0}, comp: a, size: 1}, "filter chains other than LZMA2 alone are not supported"},
		{rawStream{block: []byte{0, 0x03, 1, 0}, comp: a, size: 1}, "filter 0x3 not supported (LZMA2 only)"},
		{rawStream{block: []byte{0, 0x21, 2, 0, 0}, comp: a, size: 1}, "LZMA2 properties size"},
		{rawStream{block: []byte{0, 0x21, 1, 41}, comp: a, size: 1}, "LZMA2 dictionary size"},
		{rawStream{block: []byte{0, 0x21, 1, 0, 0, 0, 1}, comp: a, size: 1}, "block header padding"},
		{rawStream{comp: a, size: 1, blockPad: 1}, "block padding"},
	} {
		refusedFor(t, c.s.bytes(t), c.reason)
	}
}

func TestChunkFieldsRefusedAlone(t *testing.T) {
	first := zeroChunk(0xE0, lcLpPb)
	short := append([]byte{0xE0, 0, 0, 0, 4, lcLpPb}, make([]byte, 5)...) // the decoder needs a sixth byte
	coder := bytes.Clone(first)
	coder[6] = 1
	for _, c := range []struct {
		comp   []byte
		size   int
		reason string
	}{
		{chunks(short), 1, "LZMA2 chunk overrun"},
		{chunks(coder), 1, "range coder first byte not zero"},
		{chunks(zeroChunk(0xE0, 8)), 1, "LZMA2 lc+lp above 4"},
		{chunks(rawChunk(2, "a")), 1, "LZMA2 dictionary not reset first"},
		{chunks(zeroChunk(0xC0, lcLpPb)), 1, "LZMA2 dictionary not reset first"},
		{chunks(zeroChunk(0x60, lcLpPb)), 1, "LZMA2 control byte 0x60"},
		{chunks(rawChunk(1, "a"), zeroChunk(0xA0)), 2, "LZMA2 properties missing"},
		{chunks(first, rawChunk(2, "a"), zeroChunk(0x80)), 3, "LZMA2 state not reset after an uncompressed chunk"},
	} {
		refusedFor(t, rawStream{comp: c.comp, size: c.size}.bytes(t), c.reason)
	}
}

// Without this refusal the block is refused at its end, once the bytes in excess have been given to the caller.
func TestBlockLargerThanItsHeaderGivesNothing(t *testing.T) {
	b := rawStream{block: []byte{0x80, 1, 0x21, 1, 0}, comp: chunks(rawChunk(1, "ab")), size: 2}.bytes(t)
	if got, _ := decode(b); len(got) != 0 {
		t.Errorf("%d bytes given before the refusal", len(got))
	}
	refusedFor(t, b, "block larger than its header says")
}
