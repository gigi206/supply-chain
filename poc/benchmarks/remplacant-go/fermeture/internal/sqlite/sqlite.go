// Package sqlite reads an SQLite 3 database file, read-only, written in closure (chapter pnpm, cadrage-pnpm-binaire.md: the
// keys of pnpm's store index, v11/index.db). It reads the file format only (https://www.sqlite.org/fileformat2.html): the header,
// the table and index B-trees, the records and their overflow pages; it reads sqlite_master and the rows of a WITHOUT ROWID
// table. Nothing is ever written, and no SQL is run. Refused: a file next to the database that SQLite would apply when opening
// it (-wal, -journal, -shm), an unknown header (read and write versions other than 1 and 2, payload fractions, encoding other
// than UTF-8), a size that is not a whole number of pages or that contradicts the header, a page outside the file, a loop of
// pages, a cell or record that leaves its page.
package sqlite

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"math"
	"os"
	"strings"
)

// Error is a refusal of the reader.
type Error struct{ Msg string }

func (e *Error) Error() string { return "sqlite: " + e.Msg }

func refuse(format string, a ...any) error { return &Error{fmt.Sprintf(format, a...)} }

// DB is a database file held in memory.
type DB struct {
	b        []byte
	pageSize int
	usable   int
	pages    int
}

// Table is one row of sqlite_master.
type Table struct {
	Type, Name, TblName, SQL string
	RootPage                 int
}

// Open reads the database file at path. A -wal, -journal or -shm file next to it is refused: SQLite would read it with the
// database (a write-ahead log not yet copied back changes what the database holds).
func Open(path string) (*DB, error) {
	for _, s := range []string{"-wal", "-journal", "-shm"} {
		if _, err := os.Lstat(path + s); err == nil {
			return nil, refuse("%s%s exists next to the database", baseName(path), s)
		} else if !errors.Is(err, os.ErrNotExist) {
			return nil, err
		}
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return Parse(b)
}

func baseName(p string) string {
	if i := strings.LastIndexByte(p, '/'); i >= 0 {
		return p[i+1:]
	}
	return p
}

// Parse checks the header of a database held in b.
func Parse(b []byte) (*DB, error) {
	if len(b) < 100 || !bytes.Equal(b[:16], []byte("SQLite format 3\x00")) {
		return nil, refuse("not an SQLite 3 database")
	}
	ps := int(binary.BigEndian.Uint16(b[16:18]))
	if ps == 1 {
		ps = 65536
	}
	if ps < 512 || ps > 65536 || ps&(ps-1) != 0 {
		return nil, refuse("page size %d", ps)
	}
	if (b[18] != 1 && b[18] != 2) || (b[19] != 1 && b[19] != 2) {
		return nil, refuse("file format versions %d and %d (1 or 2 expected)", b[18], b[19])
	}
	if b[21] != 64 || b[22] != 32 || b[23] != 32 {
		return nil, refuse("payload fractions %d, %d, %d", b[21], b[22], b[23])
	}
	usable := ps - int(b[20])
	if usable < 480 {
		return nil, refuse("usable page size %d", usable)
	}
	if enc := binary.BigEndian.Uint32(b[56:60]); enc != 1 {
		return nil, refuse("text encoding %d (UTF-8 expected)", enc)
	}
	if len(b)%ps != 0 {
		return nil, refuse("file size %d is not a whole number of %d-byte pages", len(b), ps)
	}
	pages := len(b) / ps
	// the size in the header is valid when the version-valid-for number equals the change counter (and is not zero)
	if n := int(binary.BigEndian.Uint32(b[28:32])); n != 0 && binary.BigEndian.Uint32(b[92:96]) == binary.BigEndian.Uint32(b[24:28]) && n != pages {
		return nil, refuse("the header gives %d pages, the file holds %d", n, pages)
	}
	return &DB{b: b, pageSize: ps, usable: usable, pages: pages}, nil
}

// page returns page n (1-based) and the offset of its B-tree header (100 on page 1).
func (db *DB) page(n int) ([]byte, int, error) {
	if n < 1 || n > db.pages {
		return nil, 0, refuse("page %d outside the file (%d pages)", n, db.pages)
	}
	p := db.b[(n-1)*db.pageSize : n*db.pageSize]
	if n == 1 {
		return p, 100, nil
	}
	return p, 0, nil
}

// varint reads an SQLite variable-length integer at p[i:], within p[:end].
func varint(p []byte, i, end int) (uint64, int, error) {
	var v uint64
	for k := 0; k < 9; k++ {
		if i+k >= end {
			return 0, 0, refuse("varint leaves its page")
		}
		c := p[i+k]
		if k == 8 {
			return v<<8 | uint64(c), 9, nil
		}
		v = v<<7 | uint64(c&0x7f)
		if c&0x80 == 0 {
			return v, k + 1, nil
		}
	}
	panic("unreachable")
}

// cell is the payload of one B-tree cell, overflow included.
type cell struct {
	child   int    // left child (interior pages)
	payload []byte // nil for table interior cells
	hasData bool
}

// payload reads a payload of size total starting at p[i:], with its overflow chain.
func (db *DB) payload(p []byte, i int, total uint64, index bool) ([]byte, error) {
	u := db.usable
	x := u - 35
	if index {
		x = (u-12)*64/255 - 23
	}
	if total > uint64(math.MaxInt32) {
		return nil, refuse("payload of %d bytes", total)
	}
	t := int(total)
	local := t
	if t > x {
		m := (u-12)*32/255 - 23
		k := m + (t-m)%(u-4)
		local = m
		if k <= x {
			local = k
		}
	}
	if i+local > u {
		return nil, refuse("cell leaves its page")
	}
	out := make([]byte, 0, t)
	out = append(out, p[i:i+local]...)
	if local == t {
		return out, nil
	}
	if i+local+4 > u {
		return nil, refuse("overflow pointer leaves its page")
	}
	next := int(binary.BigEndian.Uint32(p[i+local : i+local+4]))
	seen := map[int]bool{}
	for len(out) < t {
		if seen[next] {
			return nil, refuse("loop in an overflow chain (page %d)", next)
		}
		seen[next] = true
		op, _, err := db.page(next)
		if err != nil {
			return nil, err
		}
		n := t - len(out)
		if n > u-4 {
			n = u - 4
		}
		out = append(out, op[4:4+n]...)
		next = int(binary.BigEndian.Uint32(op[0:4]))
		if len(out) < t && next == 0 {
			return nil, refuse("overflow chain ends early")
		}
	}
	return out, nil
}

// cells reads the cells of a B-tree page: its type, its cells and its right-most child (interior pages).
func (db *DB) cells(n int) (byte, []cell, int, error) {
	p, h, err := db.page(n)
	if err != nil {
		return 0, nil, 0, err
	}
	t := p[h]
	hdr := 8
	switch t {
	case 2, 5:
		hdr = 12
	case 10, 13:
	default:
		return 0, nil, 0, refuse("page %d: B-tree page type %d", n, t)
	}
	if h+hdr > db.usable {
		return 0, nil, 0, refuse("page %d: header leaves the page", n)
	}
	count := int(binary.BigEndian.Uint16(p[h+3 : h+5]))
	right := 0
	if hdr == 12 {
		right = int(binary.BigEndian.Uint32(p[h+8 : h+12]))
	}
	if h+hdr+2*count > db.usable {
		return 0, nil, 0, refuse("page %d: cell pointers leave the page", n)
	}
	var cs []cell
	for k := 0; k < count; k++ {
		off := int(binary.BigEndian.Uint16(p[h+hdr+2*k:]))
		if off < h+hdr+2*count || off >= db.usable {
			return 0, nil, 0, refuse("page %d: cell %d outside the page", n, k)
		}
		var c cell
		i := off
		if t == 2 || t == 5 {
			if i+4 > db.usable {
				return 0, nil, 0, refuse("page %d: cell %d leaves the page", n, k)
			}
			c.child = int(binary.BigEndian.Uint32(p[i : i+4]))
			i += 4
		}
		if t == 5 { // table interior: child and rowid only
			if _, _, err := varint(p, i, db.usable); err != nil {
				return 0, nil, 0, err
			}
			cs = append(cs, c)
			continue
		}
		size, l, err := varint(p, i, db.usable)
		if err != nil {
			return 0, nil, 0, err
		}
		i += l
		if t == 13 { // table leaf: the rowid follows the payload size
			_, l, err := varint(p, i, db.usable)
			if err != nil {
				return 0, nil, 0, err
			}
			i += l
		}
		if c.payload, err = db.payload(p, i, size, t != 13); err != nil {
			return 0, nil, 0, err
		}
		c.hasData = true
		cs = append(cs, c)
	}
	return t, cs, right, nil
}

// walk visits the payloads of every row of the B-tree rooted at root, in order. index says what kind of tree is expected:
// an index B-tree (a WITHOUT ROWID table: its interior cells are rows too) or a table B-tree. As SQLite, it reads twenty pages from
// the root to a leaf at most, and refuses a page without a cell, but for an empty leaf at the root and for page 1, which may be an
// interior page whose only child is on the right.
func (db *DB) walk(root int, index bool, visit func([]byte) error) error {
	seen := map[int]bool{}
	var rec func(n, depth int) error
	rec = func(n, depth int) error {
		if seen[n] {
			return refuse("loop in a B-tree (page %d)", n)
		}
		if depth >= 20 {
			return refuse("B-tree deeper than 20 pages")
		}
		seen[n] = true
		t, cs, right, err := db.cells(n)
		if err != nil {
			return err
		}
		if (index && (t == 5 || t == 13)) || (!index && (t == 2 || t == 10)) {
			return refuse("page %d: B-tree page type %d in a %s tree", n, t, map[bool]string{true: "index", false: "table"}[index])
		}
		interior := t == 2 || t == 5
		if len(cs) == 0 && (depth > 0 || interior && n != 1) {
			return refuse("page %d: B-tree page without a cell", n)
		}
		for _, c := range cs {
			if interior {
				if err := rec(c.child, depth+1); err != nil {
					return err
				}
			}
			if c.hasData {
				if err := visit(c.payload); err != nil {
					return err
				}
			}
		}
		if interior {
			return rec(right, depth+1)
		}
		return nil
	}
	return rec(root, 0)
}

// record decodes an SQLite record into its values: nil, int64, float64, string (text) or []byte (blob).
func record(b []byte) ([]any, error) {
	hs, l, err := varint(b, 0, len(b))
	if err != nil {
		return nil, err
	}
	if hs > uint64(len(b)) || int(hs) < l {
		return nil, refuse("record header of %d bytes in a %d-byte record", hs, len(b))
	}
	var types []uint64
	for i := l; i < int(hs); {
		t, l, err := varint(b, i, int(hs))
		if err != nil {
			return nil, err
		}
		types = append(types, t)
		i += l
	}
	var r []any
	d := int(hs)
	need := func(n uint64) ([]byte, error) {
		if n > uint64(len(b)-d) {
			return nil, refuse("record value leaves the record")
		}
		v := b[d : d+int(n)]
		d += int(n)
		return v, nil
	}
	for _, t := range types {
		switch {
		case t == 0:
			r = append(r, nil)
		case t >= 1 && t <= 6:
			n := []int{0, 1, 2, 3, 4, 6, 8}[t]
			v, err := need(uint64(n))
			if err != nil {
				return nil, err
			}
			var x int64
			for _, c := range v {
				x = x<<8 | int64(c)
			}
			x = x << (64 - 8*n) >> (64 - 8*n) // sign extension
			r = append(r, x)
		case t == 7:
			v, err := need(8)
			if err != nil {
				return nil, err
			}
			r = append(r, math.Float64frombits(binary.BigEndian.Uint64(v)))
		case t == 8:
			r = append(r, int64(0))
		case t == 9:
			r = append(r, int64(1))
		case t >= 12 && t%2 == 0:
			v, err := need((t - 12) / 2)
			if err != nil {
				return nil, err
			}
			r = append(r, append([]byte(nil), v...))
		case t >= 13:
			v, err := need((t - 13) / 2)
			if err != nil {
				return nil, err
			}
			r = append(r, string(v))
		default:
			return nil, refuse("record serial type %d", t)
		}
	}
	return r, nil
}

// Tables returns the rows of sqlite_master (tables, indexes, views and triggers).
func (db *DB) Tables() ([]Table, error) {
	var r []Table
	err := db.walk(1, false, func(p []byte) error {
		v, err := record(p)
		if err != nil {
			return err
		}
		if len(v) != 5 {
			return refuse("sqlite_master row of %d columns", len(v))
		}
		var t Table
		var ok bool
		if t.Type, ok = v[0].(string); !ok {
			return refuse("sqlite_master: type is not text")
		}
		t.Name, _ = v[1].(string)
		t.TblName, _ = v[2].(string)
		t.SQL, _ = v[4].(string)
		if x, ok := v[3].(int64); ok {
			t.RootPage = int(x)
		}
		r = append(r, t)
		return nil
	})
	return r, err
}

// Keys returns the first column, text, of every row of the WITHOUT ROWID table name (its primary key when it is the first
// column), in the order of the B-tree. A table that is not WITHOUT ROWID, absent, or whose first column is not text, is refused.
func (db *DB) Keys(name string) ([]string, error) {
	ts, err := db.Tables()
	if err != nil {
		return nil, err
	}
	var t *Table
	for i := range ts {
		if ts[i].Type == "table" && ts[i].Name == name {
			if t != nil {
				return nil, refuse("table %s twice in sqlite_master", name)
			}
			t = &ts[i]
		}
	}
	if t == nil {
		return nil, refuse("no table %s", name)
	}
	if !strings.Contains(strings.ToUpper(strings.Join(strings.Fields(t.SQL), " ")), "WITHOUT ROWID") {
		return nil, refuse("table %s is not WITHOUT ROWID", name)
	}
	var r []string
	err = db.walk(t.RootPage, true, func(p []byte) error {
		v, err := record(p)
		if err != nil {
			return err
		}
		if len(v) == 0 {
			return refuse("table %s: empty row", name)
		}
		s, ok := v[0].(string)
		if !ok {
			return refuse("table %s: first column is not text", name)
		}
		r = append(r, s)
		return nil
	})
	return r, err
}
