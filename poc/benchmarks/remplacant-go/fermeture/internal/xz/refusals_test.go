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
