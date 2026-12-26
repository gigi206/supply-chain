package xz

import (
	"io"
)

// LZMA constants (LZMA SDK naming).
const (
	numStates        = 12
	posStatesMax     = 1 << 4
	lenLowBits       = 3
	lenMidBits       = 3
	lenHighBits      = 8
	matchMinLen      = 2
	lenToPosStates   = 4
	posSlotBits      = 6
	startPosModel    = 4
	endPosModel      = 14
	fullDistances    = 1 << (endPosModel >> 1)
	alignBits        = 4
	probInit         = 1 << 10
	probBits         = 11
	moveBits         = 5
	topValue         = 1 << 24
	literalCoderSize = 0x300
	maxDict          = 64 << 20 // xz -9 uses 64 MiB; larger declared dictionaries are capped, not allocated
)

// rangeDecoder reads the range-coded bits of one LZMA2 chunk; it never reads past the chunk's packed size.
type rangeDecoder struct {
	in        io.ByteReader
	left      int // packed bytes not yet read
	rng, code uint32
	err       error
}

func (r *rangeDecoder) byte() byte {
	if r.left <= 0 {
		if r.err == nil {
			r.err = bad("LZMA2 chunk overrun")
		}
		return 0
	}
	b, err := r.in.ReadByte()
	if err != nil {
		if r.err == nil {
			r.err = bad("truncated LZMA2 chunk")
		}
		return 0
	}
	r.left--
	return b
}

func (r *rangeDecoder) init(in io.ByteReader, packed int) error {
	r.in, r.left, r.err = in, packed, nil
	if r.byte() != 0 {
		return bad("range coder first byte not zero")
	}
	r.code = 0
	for i := 0; i < 4; i++ {
		r.code = r.code<<8 | uint32(r.byte())
	}
	r.rng = 0xFFFFFFFF
	if r.code == r.rng {
		return bad("range coder initial code")
	}
	return r.err
}

func (r *rangeDecoder) normalize() {
	if r.rng < topValue {
		r.rng <<= 8
		r.code = r.code<<8 | uint32(r.byte())
	}
}

func (r *rangeDecoder) bit(p *uint16) uint32 {
	r.normalize()
	bound := (r.rng >> probBits) * uint32(*p)
	if r.code < bound {
		r.rng = bound
		*p += (1<<probBits - *p) >> moveBits
		return 0
	}
	r.rng -= bound
	r.code -= bound
	*p -= *p >> moveBits
	return 1
}

func (r *rangeDecoder) tree(p []uint16, bits uint) uint32 {
	m := uint32(1)
	for i := uint(0); i < bits; i++ {
		m = m<<1 | r.bit(&p[m])
	}
	return m - 1<<bits
}

// reverseTree decodes bits low bit first; probabilities are p[off+m] for m from 1 (off may be -1, as in the SDK).
func (r *rangeDecoder) reverseTree(p []uint16, off int, bits uint) uint32 {
	m, sym := uint32(1), uint32(0)
	for i := uint(0); i < bits; i++ {
		b := r.bit(&p[off+int(m)])
		m = m<<1 | b
		sym |= b << i
	}
	return sym
}

func (r *rangeDecoder) direct(bits uint) uint32 {
	var v uint32
	for i := uint(0); i < bits; i++ {
		r.normalize()
		r.rng >>= 1
		var b uint32
		if r.code >= r.rng {
			r.code -= r.rng
			b = 1
		}
		v = v<<1 | b
	}
	return v
}

type lenDecoder struct {
	choice, choice2 uint16
	low             [posStatesMax][1 << lenLowBits]uint16
	mid             [posStatesMax][1 << lenMidBits]uint16
	high            [1 << lenHighBits]uint16
}

func (l *lenDecoder) reset() {
	l.choice, l.choice2 = probInit, probInit
	for i := range l.low {
		for j := range l.low[i] {
			l.low[i][j] = probInit
			l.mid[i][j] = probInit
		}
	}
	for i := range l.high {
		l.high[i] = probInit
	}
}

func (l *lenDecoder) decode(r *rangeDecoder, posState uint32) uint32 {
	if r.bit(&l.choice) == 0 {
		return r.tree(l.low[posState][:], lenLowBits)
	}
	if r.bit(&l.choice2) == 0 {
		return 1<<lenLowBits + r.tree(l.mid[posState][:], lenMidBits)
	}
	return 1<<lenLowBits + 1<<lenMidBits + r.tree(l.high[:], lenHighBits)
}

// dictionary is the sliding window: a circular buffer of the configured dictionary size.
type dictionary struct {
	buf  []byte
	pos  int
	full bool
	out  []byte // bytes produced by the current chunk
}

func (d *dictionary) reset() { d.pos, d.full = 0, false }

func (d *dictionary) has(dist uint32) bool {
	if d.full {
		return int64(dist) < int64(len(d.buf))
	}
	return int64(dist) < int64(d.pos)
}

func (d *dictionary) put(b byte) {
	d.buf[d.pos] = b
	d.out = append(d.out, b)
	d.pos++
	if d.pos == len(d.buf) {
		d.pos, d.full = 0, true
	}
}

// get returns the byte dist+1 positions back.
func (d *dictionary) get(dist uint32) byte {
	i := d.pos - int(dist) - 1
	if i < 0 {
		i += len(d.buf)
	}
	return d.buf[i]
}

// lzma2 decodes the chunks of one block.
type lzma2 struct {
	in   *countingReader
	rc   rangeDecoder
	dict dictionary

	lc, lp, pb uint
	propsSet   bool
	needDict   bool
	needState  bool
	state      uint32
	rep        [4]uint32
	isMatch    [numStates << 4]uint16
	isRep      [numStates]uint16
	isRepG0    [numStates]uint16
	isRepG1    [numStates]uint16
	isRepG2    [numStates]uint16
	isRep0Long [numStates << 4]uint16
	posSlot    [lenToPosStates][1 << posSlotBits]uint16
	posSpecial [fullDistances - endPosModel + 1]uint16
	align      [1 << alignBits]uint16
	lenDec     lenDecoder
	repLenDec  lenDecoder
	literal    []uint16
	finished   bool
	pos        uint32 // bytes produced since the last dictionary reset (only low bits are used)
}

func newLZMA2(in *countingReader, dictSize uint32) *lzma2 {
	n := int(dictSize)
	if dictSize > maxDict {
		n = maxDict // a distance beyond this window is refused
	}
	if n < 4096 {
		n = 4096
	}
	return &lzma2{in: in, dict: dictionary{buf: make([]byte, n)}, needDict: true, needState: true}
}

func (z *lzma2) resetState() {
	z.state = 0
	z.rep = [4]uint32{}
	for _, p := range [][]uint16{z.isMatch[:], z.isRep[:], z.isRepG0[:], z.isRepG1[:], z.isRepG2[:], z.isRep0Long[:], z.posSpecial[:], z.align[:], z.literal} {
		for i := range p {
			p[i] = probInit
		}
	}
	for i := range z.posSlot {
		for j := range z.posSlot[i] {
			z.posSlot[i][j] = probInit
		}
	}
	z.lenDec.reset()
	z.repLenDec.reset()
}

func (z *lzma2) setProps(b byte) error {
	if b >= 9*5*5 {
		return bad("LZMA properties")
	}
	z.lc = uint(b % 9)
	b /= 9
	z.lp = uint(b % 5)
	z.pb = uint(b / 5)
	if z.lc+z.lp > 4 || z.pb > 4 {
		return bad("LZMA2 lc+lp above 4")
	}
	z.literal = make([]uint16, literalCoderSize<<(z.lc+z.lp))
	z.propsSet = true
	return nil
}

func (z *lzma2) read16() (int, error) {
	a, err1 := z.in.ReadByte()
	b, err2 := z.in.ReadByte()
	if err1 != nil || err2 != nil {
		return 0, bad("truncated LZMA2 chunk header")
	}
	return int(a)<<8 | int(b), nil
}

// chunk decodes one LZMA2 chunk and returns its bytes; done is true at the end marker (control byte 0).
func (z *lzma2) chunk() ([]byte, bool, error) {
	if z.finished {
		return nil, true, nil
	}
	c, err := z.in.ReadByte()
	if err != nil {
		return nil, false, bad("truncated LZMA2 data")
	}
	z.dict.out = z.dict.out[:0]
	switch {
	case c == 0x00:
		z.finished = true
		return nil, true, nil
	case c == 0x01 || c == 0x02:
		if c == 0x01 {
			z.resetDict()
			z.propsSet = false // xz asks for new properties after a dictionary reset
		} else if z.needDict {
			return nil, false, bad("LZMA2 dictionary not reset first")
		}
		n, err := z.read16()
		if err != nil {
			return nil, false, err
		}
		for i := 0; i <= n; i++ {
			b, err := z.in.ReadByte()
			if err != nil {
				return nil, false, bad("truncated uncompressed chunk")
			}
			z.emit(b)
		}
		z.needState = true // a following LZMA chunk must reset the state
		return z.dict.out, false, nil
	case c < 0x80:
		return nil, false, bad("LZMA2 control byte %#x", c)
	}
	hi := int(c & 0x1F)
	u, err := z.read16()
	if err != nil {
		return nil, false, err
	}
	unpacked := hi<<16 + u + 1
	p, err := z.read16()
	if err != nil {
		return nil, false, err
	}
	packed := p + 1
	reset := (c >> 5) & 3
	if reset == 3 {
		z.resetDict()
	} else if z.needDict {
		return nil, false, bad("LZMA2 dictionary not reset first")
	}
	if reset >= 2 {
		pb, err := z.in.ReadByte()
		if err != nil {
			return nil, false, bad("truncated LZMA2 properties")
		}
		if err := z.setProps(pb); err != nil {
			return nil, false, err
		}
	} else if !z.propsSet {
		return nil, false, bad("LZMA2 properties missing")
	}
	if reset >= 1 {
		z.resetState()
		z.needState = false
	} else if z.needState {
		return nil, false, bad("LZMA2 state not reset after an uncompressed chunk")
	}
	if err := z.rc.init(z.in, packed); err != nil {
		return nil, false, err
	}
	if err := z.decode(unpacked); err != nil {
		return nil, false, err
	}
	if z.rc.err != nil {
		return nil, false, z.rc.err
	}
	if z.rc.left != 0 || z.rc.code != 0 {
		return nil, false, bad("LZMA2 chunk packed size mismatch")
	}
	return z.dict.out, false, nil
}

// decode produces exactly n bytes of the current LZMA chunk.
func (z *lzma2) decode(n int) error {
	r := &z.rc
	d := &z.dict
	pbMask := uint32(1)<<z.pb - 1
	lpMask := uint32(1)<<z.lp - 1
	pos := z.position
	for produced := 0; produced < n; {
		if r.err != nil {
			return r.err
		}
		posState := pos() & pbMask
		if r.bit(&z.isMatch[z.state<<4|posState]) == 0 {
			prev := uint32(0)
			if d.full || d.pos > 0 {
				prev = uint32(d.get(0))
			}
			lit := z.literal[literalCoderSize*(((pos()&lpMask)<<z.lc)+(prev>>(8-z.lc))):]
			sym := uint32(1)
			if z.state >= 7 {
				if !d.has(z.rep[0]) {
					return bad("LZMA distance beyond the dictionary")
				}
				match := uint32(d.get(z.rep[0]))
				for sym < 0x100 {
					mb := (match >> 7) & 1
					match <<= 1
					b := r.bit(&lit[0x100+mb<<8+sym])
					sym = sym<<1 | b
					if mb != b {
						break
					}
				}
			}
			for sym < 0x100 {
				sym = sym<<1 | r.bit(&lit[sym])
			}
			z.emit(byte(sym))
			produced++
			switch {
			case z.state < 4:
				z.state = 0
			case z.state < 10:
				z.state -= 3
			default:
				z.state -= 6
			}
			continue
		}
		var length uint32
		if r.bit(&z.isRep[z.state]) == 0 {
			z.rep[3], z.rep[2], z.rep[1] = z.rep[2], z.rep[1], z.rep[0]
			length = z.lenDec.decode(r, posState)
			if z.state < 7 {
				z.state = 7
			} else {
				z.state = 10
			}
			z.rep[0] = z.distance(length)
			if z.rep[0] == 0xFFFFFFFF {
				return bad("LZMA end marker inside LZMA2")
			}
		} else {
			if !d.full && d.pos == 0 { // not the position: its 32 bits come back to zero every 4 GiB
				return bad("LZMA repeated match at the start")
			}
			if r.bit(&z.isRepG0[z.state]) == 0 {
				if r.bit(&z.isRep0Long[z.state<<4|posState]) == 0 {
					if z.state < 7 {
						z.state = 9
					} else {
						z.state = 11
					}
					if !d.has(z.rep[0]) {
						return bad("LZMA distance beyond the dictionary")
					}
					z.emit(d.get(z.rep[0]))
					produced++
					continue
				}
			} else {
				var dist uint32
				if r.bit(&z.isRepG1[z.state]) == 0 {
					dist = z.rep[1]
				} else {
					if r.bit(&z.isRepG2[z.state]) == 0 {
						dist = z.rep[2]
					} else {
						dist = z.rep[3]
						z.rep[3] = z.rep[2]
					}
					z.rep[2] = z.rep[1]
				}
				z.rep[1] = z.rep[0]
				z.rep[0] = dist
			}
			length = z.repLenDec.decode(r, posState)
			if z.state < 7 {
				z.state = 8
			} else {
				z.state = 11
			}
		}
		length += matchMinLen
		if !d.has(z.rep[0]) {
			return bad("LZMA distance beyond the dictionary")
		}
		if produced+int(length) > n {
			return bad("LZMA match crosses the chunk end")
		}
		for i := uint32(0); i < length; i++ {
			z.emit(d.get(z.rep[0]))
		}
		produced += int(length)
	}
	r.normalize() // as LzmaDec: the encoder's flush is consumed by a last normalization
	return r.err
}

// distance decodes the distance of a simple match of the given length (minus matchMinLen).
func (z *lzma2) distance(length uint32) uint32 {
	r := &z.rc
	ls := length
	if ls > lenToPosStates-1 {
		ls = lenToPosStates - 1
	}
	slot := r.tree(z.posSlot[ls][:], posSlotBits)
	if slot < startPosModel {
		return slot
	}
	bits := uint(slot>>1) - 1
	dist := (2 | slot&1) << bits
	if slot < endPosModel {
		return dist + r.reverseTree(z.posSpecial[:], int(dist)-int(slot)-1, bits)
	}
	dist += r.direct(bits-alignBits) << alignBits
	return dist + r.reverseTree(z.align[:], 0, alignBits)
}

// position is the number of bytes produced since the last dictionary reset (only its low bits are used).
func (z *lzma2) position() uint32 { return z.pos }

func (z *lzma2) resetDict() {
	z.dict.reset()
	z.pos = 0
	z.needDict = false
}

func (z *lzma2) emit(b byte) {
	z.dict.put(b)
	z.pos++
}
