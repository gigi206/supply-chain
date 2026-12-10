package sqlite

import (
	"encoding/binary"
	"errors"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

// testdata/index.db is written by testdata/genere.py (Python's sqlite3): WAL header, 1024-byte pages, 400 rows of a WITHOUT
// ROWID table whose data spill over to overflow pages for one row in 50.

func load(t *testing.T) []byte {
	t.Helper()
	b, err := os.ReadFile(filepath.Join("testdata", "index.db"))
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func want(t *testing.T) []string {
	t.Helper()
	b, err := os.ReadFile(filepath.Join("testdata", "index.keys"))
	if err != nil {
		t.Fatal(err)
	}
	var r []string
	for _, l := range strings.Split(strings.TrimSuffix(string(b), "\n"), "\n") {
		r = append(r, strings.ReplaceAll(l, `\t`, "\t"))
	}
	return r
}

func refused(t *testing.T, err error, part string) {
	t.Helper()
	var e *Error
	if !errors.As(err, &e) || !strings.Contains(e.Msg, part) {
		t.Fatalf("refusal holding %q expected, got %v", part, err)
	}
}

func TestKeysAsPython(t *testing.T) {
	db, err := Open(filepath.Join("testdata", "index.db"))
	if err != nil {
		t.Fatal(err)
	}
	if db.b[18] != 2 || db.b[19] != 2 {
		t.Fatalf("WAL header expected, got %d %d", db.b[18], db.b[19])
	}
	got, err := db.Keys("package_index")
	if err != nil {
		t.Fatal(err)
	}
	w := want(t)
	if strings.Join(got, "\n") != strings.Join(w, "\n") {
		t.Fatalf("%d keys, %d expected; first %q / %q", len(got), len(w), got[0], w[0])
	}
	al, err := db.Keys("package_index_alias")
	if err != nil || len(al) != 100 || al[0] != "alias-0" {
		t.Fatalf("aliases: %d %v %v", len(al), al[:1], err)
	}
}

// the index B-tree has interior cells that carry rows, over at least three levels, and overflow pages are read
func TestDepthAndOverflow(t *testing.T) {
	db, err := Parse(load(t))
	if err != nil {
		t.Fatal(err)
	}
	ts, err := db.Tables()
	if err != nil || len(ts) != 3 {
		t.Fatalf("tables: %v %v", ts, err)
	}
	root := ts[0].RootPage
	interiorRows, depth := 0, 0
	var rec func(n, d int)
	rec = func(n, d int) {
		if d > depth {
			depth = d
		}
		ty, cs, right, err := db.cells(n)
		if err != nil {
			t.Fatal(err)
		}
		if ty == 2 {
			for _, c := range cs {
				interiorRows++
				rec(c.child, d+1)
			}
			rec(right, d+1)
		}
	}
	rec(root, 1)
	if depth < 3 || interiorRows == 0 {
		t.Fatalf("depth %d, rows in interior cells %d", depth, interiorRows)
	}
	re := regexp.MustCompile(`\tpaquet-([0-9]+)@`)
	big := 0
	err = db.walk(root, true, func(p []byte) error {
		v, err := record(p)
		if err != nil {
			return err
		}
		i, _ := strconv.Atoi(re.FindStringSubmatch(v[0].(string))[1])
		n := (i * 13) % 90
		if i%50 == 0 {
			n = 2000 + (i*37)%2000
			big++
		}
		if len(v[1].([]byte)) != n {
			t.Fatalf("row %d: %d bytes of data, %d expected", i, len(v[1].([]byte)), n)
		}
		return nil
	})
	if err != nil || big != 8 {
		t.Fatalf("overflow rows %d, %v", big, err)
	}
}

func TestRefusals(t *testing.T) {
	db, err := Parse(load(t))
	if err != nil {
		t.Fatal(err)
	}
	_, err = db.Keys("ordinaire")
	refused(t, err, "not WITHOUT ROWID")
	_, err = db.Keys("absente")
	refused(t, err, "no table absente")

	set := func(f func(b []byte)) error {
		b := load(t)
		f(b)
		_, err := Parse(b)
		return err
	}
	if err := set(func(b []byte) { b[18], b[19] = 1, 1 }); err != nil {
		t.Fatalf("versions 1 and 1 refused: %v", err)
	}
	refused(t, set(func(b []byte) { b[18] = 3 }), "file format versions")
	refused(t, set(func(b []byte) { binary.BigEndian.PutUint32(b[56:60], 2) }), "text encoding")
	refused(t, set(func(b []byte) { b[0] = 'X' }), "not an SQLite 3")
	_, err = Parse(load(t)[:1024*10+5])
	refused(t, err, "whole number")
	b := load(t)
	_, err = Parse(b[:len(b)-1024]) // one page less than the header says
	refused(t, err, "the header gives")

	// a loop, and a page outside the file: the right-most child of the root of package_index
	ts, _ := db.Tables()
	root := ts[0].RootPage
	for _, c := range []struct {
		to   uint32
		part string
	}{{uint32(root), "loop"}, {9999, "outside the file"}} {
		b := load(t)
		p := b[(root-1)*1024:]
		if p[0] != 2 {
			t.Fatalf("root page of type %d, interior index page expected", p[0])
		}
		binary.BigEndian.PutUint32(p[8:12], c.to)
		x, err := Parse(b)
		if err != nil {
			t.Fatal(err)
		}
		_, err = x.Keys("package_index")
		refused(t, err, c.part)
	}
}

func TestNeighbours(t *testing.T) {
	for _, s := range []string{"-wal", "-journal", "-shm"} {
		d := t.TempDir()
		p := filepath.Join(d, "index.db")
		if err := os.WriteFile(p, load(t), 0o644); err != nil {
			t.Fatal(err)
		}
		if _, err := Open(p); err != nil {
			t.Fatalf("without %s: %v", s, err)
		}
		if err := os.WriteFile(p+s, nil, 0o644); err != nil {
			t.Fatal(err)
		}
		_, err := Open(p)
		refused(t, err, "index.db"+s+" exists")
	}
}
