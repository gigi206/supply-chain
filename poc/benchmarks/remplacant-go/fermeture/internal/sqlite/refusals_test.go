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

// Refusals never reached until then (cadrage-mutations.md, « 100 refus jamais atteints des lecteurs de formats »).

// setPage rewrites the 512-byte page n of b with a B-tree header of type typ and one cell pointer per offset in at.
func setPage(b []byte, n int, typ byte, right uint32, at ...uint16) []byte {
	p := b[(n-1)*512 : n*512]
	h, hdr := 0, 8
	if n == 1 {
		h = 100
	}
	clear(p[h:])
	p[h] = typ
	if typ == 2 || typ == 5 {
		hdr = 12
		binary.BigEndian.PutUint32(p[h+8:], right)
	}
	binary.BigEndian.PutUint16(p[h+3:], uint16(len(at)))
	binary.BigEndian.PutUint16(p[h+5:], 512) // start of the cells
	for i, o := range at {
		binary.BigEndian.PutUint16(p[h+5:], o)
		binary.BigEndian.PutUint16(p[h+hdr+2*i:], o)
	}
	return p
}

// rec is an SQLite record of short texts, one-byte integers and nulls.
func rec(vals ...any) []byte {
	h, d := []byte{byte(len(vals) + 1)}, []byte(nil)
	for _, v := range vals {
		switch x := v.(type) {
		case nil:
			h = append(h, 0)
		case int:
			h, d = append(h, 1), append(d, byte(x))
		case string:
			h, d = append(h, byte(13+2*len(x))), append(d, x...)
		}
	}
	return append(h, d...)
}

// keysOf puts one index leaf cell, given whole, at offset at of the page of table a.
func keysOf(t *testing.T, at uint16, c []byte, more ...[]byte) ([]string, error) {
	t.Helper()
	b := smallDB("a")
	copy(setPage(b, 2, 10, 0, at)[at:], c)
	for _, p := range more {
		b = append(b, p...)
	}
	db, err := Parse(b[:len(b):len(b)])
	if err != nil {
		t.Fatal(err)
	}
	return db.Keys("a")
}

func sized(p []byte) []byte { return append([]byte{byte(len(p))}, p...) }

func TestHeaderFieldsRefusedAlone(t *testing.T) {
	for _, c := range []struct {
		f    func(b []byte) []byte
		part string
	}{
		{func(b []byte) []byte {
			binary.BigEndian.PutUint16(b[16:], 1000)
			return append(b, make([]byte, 976)...)
		}, "page size 1000"},
		{func(b []byte) []byte { b[21] = 63; return b }, "payload fractions 63, 32, 32"},
		{func(b []byte) []byte { b[20] = 40; return b }, "usable page size 472"},
	} {
		_, err := Parse(c.f(smallDB("a")))
		refused(t, err, c.part)
	}
}

func TestCellsAndRecordsRefusedAlone(t *testing.T) {
	if k, err := keysOf(t, 400, sized(rec("k", 7, nil))); err != nil || len(k) != 1 || k[0] != "k" {
		t.Fatalf("sound row: %v %v", k, err)
	}
	for _, c := range []struct {
		at   uint16
		cell []byte
		part string
	}{
		{511, []byte{0x80}, "varint leaves its page"},
		{400, []byte{0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff}, "payload of 18446744073709551615 bytes"},
		{500, []byte{50}, "cell leaves its page"},
		{470, []byte{0x84, 0x23}, "overflow pointer leaves its page"}, // 547 bytes, 39 of them in the page
		{400, sized([]byte{5, 15}), "record header of 5 bytes in a 2-byte record"},
		{400, sized([]byte{2, 23, 'k'}), "record value leaves the record"},
		{400, sized([]byte{3, 15, 10, 'k'}), "record serial type 10"},
		{400, sized(rec()), "table a: empty row"},
		{400, sized(rec(7)), "table a: first column is not text"},
	} {
		k, err := keysOf(t, c.at, c.cell)
		if err == nil {
			t.Errorf("%s: accepted, keys %q", c.part, k)
			continue
		}
		refused(t, err, c.part)
	}
}

// A payload of 1,563 bytes (a one-byte text, then a blob of 1,558): 39 in the page, then three overflow pages of 508.
func TestOverflowLoopRefused(t *testing.T) {
	c := append([]byte{0x8c, 0x1b}, append([]byte{4, 15, 0x98, 0x38, 'k'}, make([]byte, 39-5)...)...)
	c = binary.BigEndian.AppendUint32(c, 3)
	next := func(n uint32) []byte { return append(binary.BigEndian.AppendUint32(nil, n), make([]byte, 508)...) }
	if k, err := keysOf(t, 300, c, next(4), next(5), next(0)); err != nil || len(k) != 1 || k[0] != "k" {
		t.Fatalf("sound chain: %v %v", k, err)
	}
	_, err := keysOf(t, 300, c, next(3))
	refused(t, err, "loop in an overflow chain (page 3)")
}

func TestTreePagesRefusedAlone(t *testing.T) {
	keys := func(f func(b []byte) []byte) error {
		b := f(smallDB("a"))
		db, err := Parse(b[:len(b):len(b)])
		if err != nil {
			t.Fatal(err)
		}
		_, err = db.Keys("a")
		return err
	}
	deep := func(last int) func(b []byte) []byte { // interior pages from 2 on, each one the only child of the one before
		return func(b []byte) []byte {
			b = append(b, make([]byte, (last-2)*512)...)
			for n := 2; n < last; n++ {
				setPage(b, n, 2, uint32(n+1))
			}
			setPage(b, last, 10, 0)
			return b
		}
	}
	if err := keys(deep(66)); err != nil {
		t.Fatalf("64 levels: %v", err)
	}
	refused(t, keys(deep(67)), "B-tree deeper than 64 levels")
	refused(t, keys(func(b []byte) []byte { setPage(b, 2, 0, 0); return b }), "page 2: B-tree page type 0")
	refused(t, keys(func(b []byte) []byte { setPage(b, 2, 13, 0); return b }), "page 2: B-tree page type 13 in a index tree")
	refused(t, keys(func(b []byte) []byte { setPage(b, 2, 2, 2, 510); return b }), "page 2: cell 0 leaves the page")
}

func TestMasterRowsRefusedAlone(t *testing.T) {
	tables := func(row []byte) ([]Table, error) {
		b := smallDB("a")
		copy(setPage(b, 1, 13, 0, 300)[300:], append([]byte{byte(len(row)), 1}, row...))
		db, err := Parse(b)
		if err != nil {
			t.Fatal(err)
		}
		return db.Tables()
	}
	if ts, err := tables(rec("table", "a", "a", 2, "x")); err != nil || len(ts) != 1 || ts[0].RootPage != 2 {
		t.Fatalf("sound row: %v %v", ts, err)
	}
	_, err := tables(rec("table", "a", "a", 2, "x", nil))
	refused(t, err, "sqlite_master row of 6 columns")
	_, err = tables(rec(nil, "a", "a", 2, "x"))
	refused(t, err, "sqlite_master: type is not text")
}
