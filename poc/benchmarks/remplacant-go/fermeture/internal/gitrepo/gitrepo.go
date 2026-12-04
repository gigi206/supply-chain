// Package gitrepo writes and reads back the shallow bare repository of a commit, as fermer.py writes it: loose objects in
// "stored" deflate, sorted USTAR tar, dates and owners at 0, byte for byte equal to the oracle's.
package gitrepo

import (
	"archive/tar"
	"bytes"
	"compress/zlib"
	"crypto/sha1"
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"hash/adler32"
	"io"
	"regexp"
	"sort"
	"strconv"
	"strings"

	"closure/internal/common"
)

// Git object: type (commit, tree, blob, tag) and content.
type Object struct {
	Kind    string
	Content []byte
}

// ObjectName returns the sha1 of "type size\0content".
func ObjectName(kind string, c []byte) string {
	h := sha1.New()
	fmt.Fprintf(h, "%s %d\x00", kind, len(c))
	h.Write(c)
	return hex.EncodeToString(h.Sum(nil))
}

var reTree = regexp.MustCompile(`^tree ([0-9a-f]{40})\n`)

// Launcher runs git and returns its standard output (error if the exit code is not zero).
type Launcher func(entry []byte, args ...string) ([]byte, error)

// Objects mirrors the oracle git-objects step (fermer.py): objects reached from the commit, each name recomputed, the closure (commit, trees,
// blobs) walked by the tool without trusting rev-list. Also returns the number of submodules (160000 links).
func Objects(git Launcher, commit string) (map[string]Object, int, error) {
	l, err := git(nil, "rev-list", "--objects", "--no-walk", commit)
	if err != nil {
		return nil, 0, err
	}
	var names []string
	for _, x := range strings.Split(strings.ToValidUTF8(string(l), "�"), "\n") {
		if strings.TrimSpace(x) != "" {
			names = append(names, strings.Fields(x)[0])
		}
	}
	var entry bytes.Buffer
	for _, n := range names {
		entry.WriteString(n + "\n")
	}
	s, err := git(entry.Bytes(), "cat-file", "--batch")
	if err != nil {
		return nil, 0, err
	}
	wasRead := map[string]Object{}
	for i := 0; i < len(s); {
		j := bytes.IndexByte(s[i:], '\n')
		if j < 0 {
			return nil, 0, common.Refuse("git: truncated cat-file output")
		}
		t := strings.Fields(string(s[i : i+j]))
		if len(t) != 3 {
			n := "?"
			if len(t) > 0 {
				n = first(t[0], 12)
			}
			return nil, 0, common.Refuse("git: missing object %s", n)
		}
		size, err := strconv.Atoi(t[2])
		if err != nil || i+j+1+size > len(s) {
			return nil, 0, common.Refuse("git: missing object %s", first(t[0], 12))
		}
		c := s[i+j+1 : i+j+1+size]
		i += j + 2 + size
		if ObjectName(t[1], c) != t[0] {
			return nil, 0, common.Refuse("git: object %s does not match its name", first(t[0], 12))
		}
		wasRead[t[0]] = Object{t[1], c}
	}
	if wasRead[commit].Kind != "commit" {
		return nil, 0, common.Refuse("git: missing commit")
	}
	m := reTree.FindSubmatch(wasRead[commit].Content)
	if m == nil {
		return nil, 0, common.Refuse("git: unreadable commit")
	}
	stack, seen, links := []string{string(m[1])}, map[string]bool{commit: true}, 0
	for len(stack) > 0 {
		a := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		if seen[a] {
			continue
		}
		if wasRead[a].Kind != "tree" {
			return nil, 0, common.Refuse("git: missing tree %s", first(a, 12))
		}
		seen[a] = true
		x := wasRead[a].Content
		for k := 0; k < len(x); {
			sp, nul := bytes.IndexByte(x[k:], ' '), bytes.IndexByte(x[k:], 0)
			if sp < 0 || nul < 0 || k+nul+21 > len(x) {
				return nil, 0, common.Refuse("git: unreadable tree %s", first(a, 12))
			}
			mode, name := string(x[k:k+sp]), hex.EncodeToString(x[k+nul+1:k+nul+21])
			k += nul + 21
			switch {
			case mode == "160000":
				links++
			case mode == "40000":
				stack = append(stack, name)
			case wasRead[name].Kind == "blob":
				seen[name] = true
			default:
				return nil, 0, common.Refuse("git: missing blob %s", first(name, 12))
			}
		}
	}
	r := map[string]Object{}
	for n := range seen {
		r[n] = wasRead[n]
	}
	return r, links, nil
}

func first(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n]
}

// DeflateStored mirrors the oracle stored-deflate step (fermer.py): zlib without compression, byte for byte the same everywhere.
func DeflateStored(x []byte) []byte {
	r := []byte{0x78, 0x01}
	var blocks [][]byte
	for i := 0; i < len(x); i += 0xFFFF {
		f := i + 0xFFFF
		if f > len(x) {
			f = len(x)
		}
		blocks = append(blocks, x[i:f])
	}
	if len(blocks) == 0 {
		blocks = [][]byte{{}}
	}
	for k, b := range blocks {
		end := byte(0)
		if k == len(blocks)-1 {
			end = 1
		}
		r = append(r, end)
		r = binary.LittleEndian.AppendUint16(r, uint16(len(b)))
		r = binary.LittleEndian.AppendUint16(r, uint16(len(b))^0xFFFF)
		r = append(r, b...)
	}
	return binary.BigEndian.AppendUint32(r, adler32.Checksum(x))
}

// RepoConfig is the configuration of the bare repository written.
const RepoConfig = "[core]\n\trepositoryformatversion = 0\n\tbare = true\n"

// Tar mirrors the oracle repository tar step (fermer.py): shallow bare repository, HEAD detached on the commit, no reference or workstation configuration.
func Tar(objects map[string]Object, commit string) []byte {
	f := map[string][]byte{"HEAD": []byte(commit + "\n"), "config": []byte(RepoConfig), "shallow": []byte(commit + "\n")}
	folders := map[string]bool{"objects": true, "refs": true, "refs/heads": true, "refs/tags": true}
	for n, o := range objects {
		f["objects/"+n[:2]+"/"+n[2:]] = DeflateStored(append([]byte(fmt.Sprintf("%s %d\x00", o.Kind, len(o.Content))), o.Content...))
		folders["objects/"+n[:2]] = true
	}
	var names []string
	for n := range folders {
		names = append(names, n)
	}
	for n := range f {
		names = append(names, n)
	}
	sort.Strings(names)
	var b bytes.Buffer
	for _, n := range names {
		if folders[n] {
			b.Write(header(n+"/", 0o755, 0, '5'))
			continue
		}
		b.Write(header(n, 0o644, len(f[n]), '0'))
		b.Write(f[n])
		if r := len(f[n]) % 512; r > 0 {
			b.Write(make([]byte, 512-r))
		}
	}
	b.Write(make([]byte, 1024))
	if r := b.Len() % 10240; r > 0 {
		b.Write(make([]byte, 10240-r))
	}
	return b.Bytes()
}

// entete writes a USTAR header like TarInfo.tobuf(USTAR_FORMAT) of Python 3.13 (uid, gid and dates at 0, empty names).
func header(name string, mode, size int, kind byte) []byte {
	h := make([]byte, 512)
	octal := func(off, n int, v int) {
		s := fmt.Sprintf("%0*o", n-1, v)
		copy(h[off:], s)
		h[off+n-1] = 0
	}
	copy(h[0:100], name)
	octal(100, 8, mode)
	octal(108, 8, 0)
	octal(116, 8, 0)
	octal(124, 12, size)
	octal(136, 12, 0)
	copy(h[148:156], "        ")
	h[156] = kind
	copy(h[257:265], "ustar\x0000")
	// devmajor and devminor stay empty (NUL) outside devices, like Python 3.13's tarfile
	checksum := 0
	for _, c := range h {
		checksum += int(c)
	}
	copy(h[148:], fmt.Sprintf("%06o\x00", checksum))
	return h
}

var (
	reObjMember = regexp.MustCompile(`^objects/[0-9a-f]{2}/[0-9a-f]{38}$|^HEAD$|^config$|^shallow$`)
	reObjDir    = regexp.MustCompile(`^objects/[0-9a-f]{2}$`)
)

// ReadTar mirrors the oracle repository tar reading (fermer.py): objects of a .git.tar of the tool, each name recomputed, any unexpected member refused.
func ReadTar(b []byte) (map[string]Object, error) {
	r := map[string]Object{}
	t := tar.NewReader(bytes.NewReader(b))
	for {
		h, err := t.Next()
		if err == io.EOF {
			return r, nil
		}
		if err != nil {
			return nil, common.Refuse("unreadable .git.tar: %v", err)
		}
		name := h.Name
		if h.Typeflag == tar.TypeDir {
			name = strings.TrimRight(name, "/")
			if name == "objects" || name == "refs" || name == "refs/heads" || name == "refs/tags" || reObjDir.MatchString(name) {
				continue
			}
		}
		if (h.Typeflag != tar.TypeReg && h.Typeflag != tar.TypeRegA) || !reObjMember.MatchString(name) {
			return nil, common.Refuse(".git.tar: unexpected member '%s'", name)
		}
		if !strings.HasPrefix(name, "objects/") {
			continue
		}
		z, err := zlib.NewReader(t)
		if err != nil {
			return nil, common.Refuse(".git.tar: unreadable object %s", name)
		}
		x, err := io.ReadAll(z)
		if err != nil {
			return nil, common.Refuse(".git.tar: unreadable object %s", name)
		}
		head, c, ok := bytes.Cut(x, []byte{0})
		words := strings.Fields(string(head))
		n := name[8:10] + name[11:]
		if !ok || len(words) != 2 {
			return nil, common.Refuse(".git.tar: object %s does not match its name", n[:12])
		}
		size, err := strconv.Atoi(words[1])
		s := sha1.Sum(x)
		if err != nil || size != len(c) || hex.EncodeToString(s[:]) != n {
			return nil, common.Refuse(".git.tar: object %s does not match its name", n[:12])
		}
		r[n] = Object{words[0], c}
	}
}
