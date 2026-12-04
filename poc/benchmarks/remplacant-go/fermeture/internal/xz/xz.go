// Package xz decodes the .xz container with its only filter used in practice by Debian packages and Python source
// archives: LZMA2. The Go standard library has no xz decoder; this one follows the .xz file format specification
// (version 1.2.1) and the LZMA2 chunk format of liblzma. Every integrity field is checked: header and index CRC32,
// block check (CRC32, CRC64 or SHA-256), block sizes against the index, stream footer against the header.
// Anything else (BCJ or delta filters, unknown check types, reserved bits) is refused, never guessed.
package xz

import (
	"bufio"
	"bytes"
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"fmt"
	"hash"
	"hash/crc32"
	"hash/crc64"
	"io"
)

// ErrFormat is returned for any malformed or unsupported input.
var ErrFormat = errors.New("xz: invalid or unsupported data")

func bad(f string, a ...any) error { return fmt.Errorf("%w: "+f, append([]any{ErrFormat}, a...)...) }

var (
	magic      = []byte{0xFD, '7', 'z', 'X', 'Z', 0x00}
	crc64Table = crc64.MakeTable(crc64.ECMA)
)

const (
	checkNone   = 0x00
	checkCRC32  = 0x01
	checkCRC64  = 0x04
	checkSHA256 = 0x0A
)

func checkSize(t byte) (int, bool) {
	switch t {
	case checkNone:
		return 0, true
	case checkCRC32:
		return 4, true
	case checkCRC64:
		return 8, true
	case checkSHA256:
		return 32, true
	}
	return 0, false
}

// countingReader counts the bytes read, to compute block and index sizes.
type countingReader struct {
	r *bufio.Reader
	n int64
}

func (c *countingReader) ReadByte() (byte, error) {
	b, err := c.r.ReadByte()
	if err == nil {
		c.n++
	}
	return b, err
}

func (c *countingReader) Read(p []byte) (int, error) {
	n, err := c.r.Read(p)
	c.n += int64(n)
	return n, err
}

func (c *countingReader) full(n int) ([]byte, error) {
	b := make([]byte, n)
	if _, err := io.ReadFull(c, b); err != nil {
		return nil, bad("truncated input")
	}
	return b, nil
}

// Reader decompresses an .xz stream (concatenated streams and stream padding included).
type Reader struct {
	in      *countingReader
	check   byte
	records [][2]uint64 // unpadded size, uncompressed size of each block of the current stream
	block   *blockReader
	out     []byte
	eof     bool
	err     error
}

// NewReader reads and checks the first stream header.
func NewReader(r io.Reader) (*Reader, error) {
	x := &Reader{in: &countingReader{r: bufio.NewReaderSize(r, 1<<16)}}
	if err := x.streamHeader(); err != nil {
		return nil, err
	}
	return x, nil
}

func (x *Reader) streamHeader() error {
	h, err := x.in.full(12)
	if err != nil {
		return err
	}
	if !bytes.Equal(h[:6], magic) {
		return bad("not an xz stream")
	}
	if h[6] != 0 || h[7]&0xF0 != 0 {
		return bad("reserved stream flags")
	}
	if crc32.ChecksumIEEE(h[6:8]) != binary.LittleEndian.Uint32(h[8:]) {
		return bad("stream header CRC32 mismatch")
	}
	if _, ok := checkSize(h[7]); !ok {
		return bad("unsupported check type %#x", h[7])
	}
	x.check = h[7]
	x.records = nil
	return nil
}

func (x *Reader) Read(p []byte) (int, error) {
	for len(x.out) == 0 {
		if x.err != nil {
			return 0, x.err
		}
		if x.eof {
			return 0, io.EOF
		}
		x.err = x.next()
	}
	n := copy(p, x.out)
	x.out = x.out[n:]
	return n, nil
}

// next fills x.out with the next decoded chunk, or moves to the index, the footer and the next stream.
func (x *Reader) next() error {
	if x.block != nil {
		out, done, err := x.block.chunk()
		if err != nil {
			return err
		}
		x.out = out
		if done {
			rec, err := x.block.finish(x.check)
			if err != nil {
				return err
			}
			x.records = append(x.records, rec)
			x.block = nil
		}
		return nil
	}
	start := x.in.n
	b, err := x.in.ReadByte()
	if err != nil {
		return bad("truncated input")
	}
	if b != 0 {
		x.block, err = newBlock(x.in, b, start, x.check)
		return err
	}
	if err := x.index(start); err != nil {
		return err
	}
	return x.nextStream()
}

func readVLI(r io.ByteReader) (uint64, error) {
	var v uint64
	for i := 0; i < 9; i++ {
		b, err := r.ReadByte()
		if err != nil {
			return 0, bad("truncated integer")
		}
		v |= uint64(b&0x7F) << (7 * i)
		if b&0x80 == 0 {
			if i > 0 && b == 0 {
				return 0, bad("non-minimal integer")
			}
			return v, nil
		}
	}
	return 0, bad("integer too long")
}

// index reads the index (its indicator byte already read) and compares it with the decoded blocks.
func (x *Reader) index(start int64) error {
	h := crc32.NewIEEE()
	h.Write([]byte{0})
	tee := &teeByteReader{r: x.in, h: h}
	n, err := readVLI(tee)
	if err != nil {
		return err
	}
	if n != uint64(len(x.records)) {
		return bad("index lists %d blocks, %d decoded", n, len(x.records))
	}
	for _, rec := range x.records {
		u, err := readVLI(tee)
		if err != nil {
			return err
		}
		s, err := readVLI(tee)
		if err != nil {
			return err
		}
		if u != rec[0] || s != rec[1] {
			return bad("index record differs from the block")
		}
	}
	for (x.in.n-start)%4 != 0 {
		b, err := tee.ReadByte()
		if err != nil || b != 0 {
			return bad("index padding")
		}
	}
	sum := h.Sum32()
	c, err := x.in.full(4)
	if err != nil {
		return err
	}
	if binary.LittleEndian.Uint32(c) != sum {
		return bad("index CRC32 mismatch")
	}
	size := x.in.n - start
	f, err := x.in.full(12)
	if err != nil {
		return err
	}
	if crc32.ChecksumIEEE(f[4:10]) != binary.LittleEndian.Uint32(f[:4]) {
		return bad("stream footer CRC32 mismatch")
	}
	if int64(binary.LittleEndian.Uint32(f[4:8])+1)*4 != size {
		return bad("backward size differs from the index size")
	}
	if f[8] != 0 || f[9] != x.check || f[10] != 'Y' || f[11] != 'Z' {
		return bad("stream footer differs from the header")
	}
	return nil
}

// nextStream skips stream padding and reads the next stream header, or ends.
func (x *Reader) nextStream() error {
	pad := 0
	for {
		b, err := x.in.ReadByte()
		if err == io.EOF {
			if pad%4 != 0 {
				return bad("stream padding not a multiple of four")
			}
			x.eof = true
			return nil
		}
		if err != nil {
			return err
		}
		if b == 0 {
			pad++
			continue
		}
		if pad%4 != 0 {
			return bad("stream padding not a multiple of four")
		}
		if err := x.in.r.UnreadByte(); err != nil {
			return err
		}
		x.in.n--
		return x.streamHeader()
	}
}

type teeByteReader struct {
	r io.ByteReader
	h hash.Hash32
}

func (t *teeByteReader) ReadByte() (byte, error) {
	b, err := t.r.ReadByte()
	if err == nil {
		t.h.Write([]byte{b})
	}
	return b, err
}

// blockReader decodes one block: header, LZMA2 data, padding and check.
type blockReader struct {
	in                   *countingReader
	headerSize           int64
	dataStart            int64
	compSize, uncompSize int64 // -1 when absent from the header
	produced             int64
	sum                  hash.Hash
	dec                  *lzma2
}

func newBlock(in *countingReader, first byte, start int64, check byte) (*blockReader, error) {
	size := (int64(first) + 1) * 4
	rest, err := in.full(int(size) - 1)
	if err != nil {
		return nil, err
	}
	hdr := append([]byte{first}, rest...)
	if crc32.ChecksumIEEE(hdr[:size-4]) != binary.LittleEndian.Uint32(hdr[size-4:]) {
		return nil, bad("block header CRC32 mismatch")
	}
	flags := hdr[1]
	if flags&0x3C != 0 {
		return nil, bad("reserved block flags")
	}
	r := bytes.NewReader(hdr[2 : size-4])
	b := &blockReader{in: in, headerSize: size, compSize: -1, uncompSize: -1}
	if flags&0x40 != 0 {
		v, err := readVLI(r)
		if err != nil || v == 0 {
			return nil, bad("block compressed size")
		}
		b.compSize = int64(v)
	}
	if flags&0x80 != 0 {
		v, err := readVLI(r)
		if err != nil {
			return nil, bad("block uncompressed size")
		}
		b.uncompSize = int64(v)
	}
	if flags&0x03 != 0 {
		return nil, bad("filter chains other than LZMA2 alone are not supported")
	}
	id, err := readVLI(r)
	if err != nil || id != 0x21 {
		return nil, bad("filter %#x not supported (LZMA2 only)", id)
	}
	n, err := readVLI(r)
	if err != nil || n != 1 {
		return nil, bad("LZMA2 properties size")
	}
	p, err := r.ReadByte()
	if err != nil || p > 40 {
		return nil, bad("LZMA2 dictionary size")
	}
	for r.Len() > 0 {
		if z, _ := r.ReadByte(); z != 0 {
			return nil, bad("block header padding")
		}
	}
	dict := uint32(0xFFFFFFFF)
	if p < 40 {
		dict = (2 | uint32(p)&1) << (p/2 + 11)
	}
	switch check {
	case checkCRC32:
		b.sum = crc32.NewIEEE()
	case checkCRC64:
		b.sum = crc64.New(crc64Table)
	case checkSHA256:
		b.sum = sha256.New()
	}
	b.dataStart = in.n
	b.dec = newLZMA2(in, dict)
	return b, nil
}

// chunk decodes the next LZMA2 chunk; done is true at the end-of-data marker.
func (b *blockReader) chunk() ([]byte, bool, error) {
	out, done, err := b.dec.chunk()
	if err != nil {
		return nil, false, err
	}
	b.produced += int64(len(out))
	if b.sum != nil {
		b.sum.Write(out)
	}
	if b.uncompSize >= 0 && b.produced > b.uncompSize {
		return nil, false, bad("block larger than its header says")
	}
	return out, done, nil
}

// finish reads the padding and the check, and returns the index record of the block.
func (b *blockReader) finish(check byte) ([2]uint64, error) {
	comp := b.in.n - b.dataStart
	if b.compSize >= 0 && comp != b.compSize {
		return [2]uint64{}, bad("compressed size differs from the block header")
	}
	if b.uncompSize >= 0 && b.produced != b.uncompSize {
		return [2]uint64{}, bad("uncompressed size differs from the block header")
	}
	for i := comp; i%4 != 0; i++ {
		z, err := b.in.ReadByte()
		if err != nil || z != 0 {
			return [2]uint64{}, bad("block padding")
		}
	}
	n, _ := checkSize(check)
	c, err := b.in.full(n)
	if err != nil {
		return [2]uint64{}, err
	}
	if b.sum != nil {
		want := b.sum.Sum(nil)
		if check != checkSHA256 { // CRC32 and CRC64 are stored little-endian
			for i, j := 0, len(want)-1; i < j; i, j = i+1, j-1 {
				want[i], want[j] = want[j], want[i]
			}
		}
		if !bytes.Equal(c, want) {
			return [2]uint64{}, bad("block check mismatch")
		}
	}
	return [2]uint64{uint64(b.headerSize + comp + int64(n)), uint64(b.produced)}, nil
}
