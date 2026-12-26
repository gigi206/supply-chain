package sqlite

import (
	"encoding/binary"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »), on a hand-made database of two 512-byte pages:
// sqlite_master, then an empty WITHOUT ROWID table.

func smallDB(names ...string) []byte {
	const ps = 512
	b := make([]byte, 2*ps)
	copy(b, "SQLite format 3\x00")
	binary.BigEndian.PutUint16(b[16:], ps)
	b[18], b[19], b[21], b[22], b[23] = 1, 1, 64, 32, 32
	binary.BigEndian.PutUint32(b[56:], 1)
	b[100] = 13 // table leaf
	binary.BigEndian.PutUint16(b[103:], uint16(len(names)))
	at := ps
	for i, n := range names {
		sql := "CREATE TABLE " + n + "(k TEXT PRIMARY KEY) WITHOUT ROWID"
		rec := []byte{6, 13 + 2*5, byte(13 + 2*len(n)), byte(13 + 2*len(n)), 1, byte(13 + 2*len(sql))}
		rec = append(append(append(append(append(rec, "table"...), n...), n...), 2), sql...)
		c := append([]byte{byte(len(rec)), byte(i + 1)}, rec...)
		at -= len(c)
		copy(b[at:], c)
		binary.BigEndian.PutUint16(b[108+2*i:], uint16(at))
	}
	b[ps] = 10 // index leaf without a row
	return b
}

func TestTableTwiceRefused(t *testing.T) {
	db, err := Parse(smallDB("a", "b"))
	if err != nil {
		t.Fatal(err)
	}
	if k, err := db.Keys("a"); err != nil || len(k) != 0 {
		t.Fatalf("sound database: %v %v", k, err)
	}
	if db, err = Parse(smallDB("a", "a")); err != nil {
		t.Fatal(err)
	}
	_, err = db.Keys("a")
	refused(t, err, "table a twice")
}

// A cell pointer that points at the cell pointers themselves: the two bytes there read as an empty cell.
func TestCellInsideItsPointersRefused(t *testing.T) {
	b := smallDB("a")
	p := b[512:]
	binary.BigEndian.PutUint16(p[3:], 1)
	binary.BigEndian.PutUint16(p[8:], 8)
	db, err := Parse(b)
	if err != nil {
		t.Fatal(err)
	}
	_, _, _, err = db.cells(2)
	refused(t, err, "cell 0 outside the page")
	binary.BigEndian.PutUint16(p[8:], 511) // the last byte, a zero: an empty cell, inside the page
	if _, cs, _, err := db.cells(2); err != nil || len(cs) != 1 {
		t.Fatalf("cell inside the page: %v %v", cs, err)
	}
}
