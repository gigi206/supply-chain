package sqlite

import (
	"encoding/binary"
	"fmt"
	"testing"
)

// The seventeen defects (cadrage-dix-sept-defauts.md).

// A value announced near 2^63 bytes overflowed the bound and crashed closure.
func TestHugeRecordValueRefused(t *testing.T) {
	for _, last := range []byte{0xff, 0xfe} { // text, then blob
		_, err := keysOf(t, 400, sized([]byte{10, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, last, 'k'}))
		refused(t, err, "record value leaves the record")
	}
}

// chain is a table (index true) or sqlite_master (index false) made of interior pages, each with one cell whose left child is a
// leaf and whose right child is the next page; cells tells how many cells the interior page and the last leaf hold.
func chain(interior, inCells, leafCells int) []byte {
	b := smallDB("a")
	row := sized(rec("k"))
	b = append(b, make([]byte, (2*interior)*512)...)
	leaf := func(n, cells int) {
		if cells == 0 {
			setPage(b, n, 10, 0)
			return
		}
		copy(setPage(b, n, 10, 0, 400)[400:], row)
	}
	last := 2 + interior
	for i := 0; i < interior; i++ {
		n, left := 2+i, last+1+i
		if inCells == 0 {
			setPage(b, n, 2, uint32(n+1))
		} else {
			copy(setPage(b, n, 2, uint32(n+1), 400)[400:], append(binary.BigEndian.AppendUint32(nil, uint32(left)), row...))
		}
		if left <= len(b)/512 {
			leaf(left, 1)
		}
	}
	leaf(last, leafCells)
	binary.BigEndian.PutUint32(b[28:], uint32(len(b)/512))
	return b
}

func chainKeys(t *testing.T, b []byte) ([]string, error) {
	t.Helper()
	db, err := Parse(b[:len(b):len(b)])
	if err != nil {
		t.Fatal(err)
	}
	return db.Keys("a")
}

// SQLite reads a tree of twenty pages from the root to the leaf at most, and refuses a page without a cell below the root, or an
// interior root without a cell (measured with SQLite 3.55.0).
func TestTreeShapeLikeSQLite(t *testing.T) {
	for _, c := range []struct {
		interior, in, leaf int
		keys               int
		part               string
	}{
		{0, 1, 0, 0, ""}, {1, 1, 1, 3, ""}, {19, 1, 1, 39, ""},
		{20, 1, 1, 0, "B-tree deeper than 20 pages"},
		{1, 0, 1, 0, "page 2: B-tree page without a cell"},
		{1, 1, 0, 0, "page 3: B-tree page without a cell"},
	} {
		what := fmt.Sprintf("%d interior pages, cells %d and %d", c.interior, c.in, c.leaf)
		k, err := chainKeys(t, chain(c.interior, c.in, c.leaf))
		if c.part == "" {
			if err != nil || len(k) != c.keys {
				t.Errorf("%s: %d keys, %v", what, len(k), err)
			}
			continue
		}
		if err == nil {
			t.Errorf("%s: accepted, %d keys", what, len(k))
			continue
		}
		refused(t, err, c.part)
	}
}

// Page 1 alone may be an interior page without a cell: SQLite writes it so when the root's content moves to its only child.
func TestFirstPageInteriorWithoutCell(t *testing.T) {
	b := append(smallDB("a"), make([]byte, 512)...)
	first := append([]byte(nil), b[:512]...)
	at := binary.BigEndian.Uint16(first[108:])
	p := setPage(b, 3, 13, 0, at)
	copy(p[at:], first[at:])
	setPage(b, 1, 5, 3)
	binary.BigEndian.PutUint32(b[28:], 3)
	db, err := Parse(b[:len(b):len(b)])
	if err != nil {
		t.Fatal(err)
	}
	if k, err := db.Keys("a"); err != nil || len(k) != 0 {
		t.Fatalf("%v %v", k, err)
	}
}
