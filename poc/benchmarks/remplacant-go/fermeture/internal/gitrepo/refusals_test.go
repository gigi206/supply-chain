package gitrepo

import (
	"archive/tar"
	"bytes"
	"encoding/hex"
	"errors"
	"fmt"
	"slices"
	"strings"
	"testing"
)

// Refusals never reached until then (cadrage-mutations.md, « 83 refus jamais atteints de cinq paquets »): each input is sound but for the
// flaw under test.

func refusedWith(t *testing.T, what string, err error, part string) {
	t.Helper()
	if err == nil || !strings.Contains(err.Error(), part) {
		t.Errorf("%s: refusal holding %q expected, got %v", what, part, err)
	}
}

// batch is what "git cat-file --batch" prints for one object.
func batch(kind, content string) string {
	return fmt.Sprintf("%s %s %d\n%s\n", ObjectName(kind, []byte(content)), kind, len(content), content)
}

// serve is a git that answers rev-list with the commit and cat-file with out.
func serve(commit, out string) Launcher {
	return func(entry []byte, args ...string) ([]byte, error) {
		switch args[0] {
		case "rev-list":
			return []byte(commit + "\n"), nil
		case "cat-file":
			return slices.Clip([]byte(out)), nil
		}
		return nil, errors.New("unexpected command")
	}
}

func TestObjectsRefused(t *testing.T) {
	name := func(kind, content string) string { return ObjectName(kind, []byte(content)) }
	entry := func(mode, file, object string) string {
		b, _ := hex.DecodeString(object)
		return mode + " " + file + "\x00" + string(b)
	}
	const blob = "hello\n"
	tree := entry("100644", "a", name("blob", blob))
	commit := "tree " + name("tree", tree) + "\nauthor x\n\nm\n"
	c := name("commit", commit)
	all := batch("commit", commit) + batch("tree", tree) + batch("blob", blob)
	if o, links, err := Objects(serve(c, all), c); err != nil || len(o) != 3 || links != 0 {
		t.Fatalf("%v %d %v", o, links, err)
	}
	cut := tree[:len(tree)-1] // a tree whose last entry misses one byte
	onCut := "tree " + name("tree", cut) + "\nauthor x\n\nm\n"
	const noEntry = "neither-a-space-nor-a-zero-byte"
	onNone := "tree " + name("tree", noEntry) + "\nauthor x\n\nm\n"
	const orphan = "author x\n\nm\n"
	for _, x := range []struct {
		what, part, commit, out string
	}{
		{"no end of line", "truncated cat-file output", c, all + "abc"},
		{"object git does not have", "missing object", c, batch("commit", commit) + name("tree", tree) + " missing\n"},
		{"size past the output", "missing object", c, all + name("blob", "x") + " blob 99\nx\n"},
		{"content of another object", "does not match its name", c, strings.Replace(all, "\n"+blob, "\nHELLO\n", 1)},
		{"a blob in place of the commit", "missing commit", name("blob", commit), batch("blob", commit) + batch("tree", tree) + batch("blob", blob)},
		{"commit without a tree", "unreadable commit", name("commit", orphan), batch("commit", orphan)},
		{"tree not given", "missing tree", c, batch("commit", commit) + batch("blob", blob)},
		{"tree without an entry", "unreadable tree", name("commit", onNone), batch("commit", onNone) + batch("tree", noEntry) + batch("blob", blob)},
		{"tree cut", "unreadable tree", name("commit", onCut), batch("commit", onCut) + batch("tree", cut) + batch("blob", blob)},
		{"blob not given", "missing blob", c, batch("commit", commit) + batch("tree", tree)},
	} {
		_, _, err := Objects(serve(x.commit, x.out), x.commit)
		refusedWith(t, x.what, err, x.part)
	}
}

func TestReadTarRefused(t *testing.T) {
	one := func(name string, content []byte) []byte {
		var b bytes.Buffer
		w := tar.NewWriter(&b)
		w.WriteHeader(&tar.Header{Name: name, Mode: 0o644, Size: int64(len(content)), Typeflag: tar.TypeReg})
		w.Write(content)
		w.Close()
		return b.Bytes()
	}
	object := func(raw string) string { // the member of an object whose name is the sha1 of these bytes
		kind, content, _ := strings.Cut(raw, "\x00")
		n := ObjectName(strings.Fields(kind)[0], []byte(content))
		return "objects/" + n[:2] + "/" + n[2:]
	}
	const blob = "blob 6\x00hello\n"
	if o, err := ReadTar(one(object(blob), DeflateStored([]byte(blob)))); err != nil || len(o) != 1 {
		t.Fatalf("%v %v", o, err)
	}
	flaw := DeflateStored([]byte(blob))
	flaw[len(flaw)-1] ^= 1 // the checksum at the end: the bytes themselves are right
	for _, c := range []struct {
		what, part string
		b          []byte
	}{
		{"not a tar", "unreadable .git.tar", bytes.Repeat([]byte("not a tar "), 60)},
		{"a hook", "unexpected member 'hooks/post-checkout'", one("hooks/post-checkout", []byte("#!/bin/sh\n"))},
		{"not zlib", "unreadable object", one(object(blob), []byte("text"))},
		{"zlib checksum", "unreadable object", one(object(blob), flaw)},
		{"no size in the header", "does not match its name", one(object(blob), DeflateStored([]byte("blob\x00hello\n")))},
	} {
		_, err := ReadTar(c.b)
		refusedWith(t, c.what, err, c.part)
	}
}
