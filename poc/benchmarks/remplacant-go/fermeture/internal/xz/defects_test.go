package xz

import (
	"bufio"
	"bytes"
	"strings"
	"testing"
)

// The seventeen defects (cadrage-dix-sept-defauts.md).

// An uncompressed chunk that resets the dictionary asks for new properties before the next LZMA chunk, as xz does.
func TestPropertiesAskedAgainAfterDictionaryReset(t *testing.T) {
	first := zeroChunk(0xE0, lcLpPb)
	refusedFor(t, rawStream{comp: chunks(first, rawChunk(1, "a"), zeroChunk(0xA0)), size: 3}.bytes(t), "LZMA2 properties missing")
	for _, c := range [][]byte{chunks(first, rawChunk(1, "a"), zeroChunk(0xC0, lcLpPb)), chunks(first, rawChunk(2, "a"), zeroChunk(0xA0))} {
		if b, err := decode(rawStream{comp: c, size: 3}.bytes(t)); err != nil || string(b) != "\x00a\x00" {
			t.Errorf("%q %v", b, err)
		}
	}
}

// repChunk is an LZMA chunk of one byte, the repetition of the byte before it: bits 1, 1, 0, 0 of a fresh range coder.
func repChunk(control byte) []byte {
	return []byte{control, 0, 0, 0, 4, lcLpPb, 0, 0xBF, 0xFF, 0xFC, 0}
}

// The position counter has 32 bits: a repetition exactly 4 GiB after the last dictionary reset is not at the start. The counter is
// set by hand, a real stream would take 4 GiB.
func TestRepetitionAtFourGiB(t *testing.T) {
	if b, err := decode(rawStream{comp: chunks(rawChunk(1, "a"), repChunk(0xC0)), size: 2}.bytes(t)); err != nil || string(b) != "aa" {
		t.Fatalf("%q %v", b, err)
	}
	refusedFor(t, rawStream{comp: chunks(repChunk(0xE0)), size: 1}.bytes(t), "LZMA repeated match at the start")
	// a dictionary filled, then reset in the middle of the stream: the start again
	refusedFor(t, rawStream{comp: chunks(rawChunk(1, strings.Repeat("x", 5000)), repChunk(0xE0)), size: 5001}.bytes(t), "LZMA repeated match at the start")
	z := newLZMA2(&countingReader{r: bufio.NewReader(bytes.NewReader(chunks(rawChunk(1, "a"), repChunk(0xC0))))}, 1<<16)
	if b, _, err := z.chunk(); err != nil || string(b) != "a" {
		t.Fatalf("%q %v", b, err)
	}
	z.pos = 0 // 2^32 bytes later
	if b, _, err := z.chunk(); err != nil || string(b) != "a" {
		t.Errorf("%q %v", b, err)
	}
}
