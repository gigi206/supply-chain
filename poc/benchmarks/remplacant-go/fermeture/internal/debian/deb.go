package debian

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"fmt"
	"io"
	"path"
	"sort"
	"strconv"
	"strings"

	"closure/internal/xz"
)

// arMember is one member of the ar container of a .deb.
type arMember struct {
	Name string
	Data []byte
}

// readAr reads the members of an ar archive (common format, as dpkg-deb writes it).
func readAr(b []byte) ([]arMember, error) {
	if !bytes.HasPrefix(b, []byte("!<arch>\n")) {
		return nil, fmt.Errorf(".deb: not an ar archive")
	}
	var out []arMember
	b = b[8:]
	for len(b) > 0 {
		if len(b) < 60 {
			return nil, fmt.Errorf(".deb: truncated ar header")
		}
		h := b[:60]
		if string(h[58:60]) != "`\n" {
			return nil, fmt.Errorf(".deb: ar header magic")
		}
		name := strings.TrimRight(string(h[:16]), " ")
		name = strings.TrimSuffix(name, "/")
		size, err := strconv.ParseInt(strings.TrimSpace(string(h[48:58])), 10, 64)
		if err != nil || size < 0 || int64(len(b)-60) < size {
			return nil, fmt.Errorf(".deb: ar member size")
		}
		out = append(out, arMember{Name: name, Data: b[60 : 60+size]})
		b = b[60+size:]
		if size%2 == 1 && len(b) > 0 {
			if b[0] != '\n' {
				return nil, fmt.Errorf(".deb: ar padding")
			}
			b = b[1:]
		}
	}
	return out, nil
}

// decompress opens a member by its suffix; zstd and bzip2 are refused (Debian's archive uses xz and gzip).
func decompress(m arMember) (io.Reader, error) {
	switch {
	case strings.HasSuffix(m.Name, ".xz"):
		return xz.NewReader(bytes.NewReader(m.Data))
	case strings.HasSuffix(m.Name, ".gz"):
		return gzip.NewReader(bytes.NewReader(m.Data))
	case strings.HasSuffix(m.Name, ".tar"):
		return bytes.NewReader(m.Data), nil
	}
	return nil, fmt.Errorf(".deb: compression of %s not supported", m.Name)
}

// Deb is what the closure reads in a verified .deb: its control paragraph and its copyright file.
type Deb struct {
	Control   Paragraph
	Copyright []byte // nil when absent
	DocLink   string // target of /usr/share/doc/<package> when it is a symbolic link (shared copyright)
}

// ReadDeb checks the container layout (debian-binary 2.0 first, then control, then data) and reads the control
// paragraph and /usr/share/doc/<package>/copyright.
func ReadDeb(b []byte) (Deb, error) {
	var d Deb
	ms, err := readAr(b)
	if err != nil {
		return d, err
	}
	if len(ms) < 3 || ms[0].Name != "debian-binary" || !strings.HasPrefix(ms[1].Name, "control.tar") || !strings.HasPrefix(ms[2].Name, "data.tar") {
		return d, fmt.Errorf(".deb: unexpected member order")
	}
	if !strings.HasPrefix(string(ms[0].Data), "2.") {
		return d, fmt.Errorf(".deb: format %q not supported", strings.TrimSpace(string(ms[0].Data)))
	}
	cr, err := decompress(ms[1])
	if err != nil {
		return d, err
	}
	ctl, err := tarFile(cr, func(n string) bool { return n == "control" })
	if err != nil {
		return d, err
	}
	if ctl == nil {
		return d, fmt.Errorf(".deb: no control file")
	}
	ps, err := ParseParagraphs(bytes.NewReader(ctl))
	if err != nil || len(ps) != 1 {
		return d, fmt.Errorf(".deb: control unreadable")
	}
	d.Control = ps[0]
	pkg := d.Control.Get("Package")
	dr, err := decompress(ms[2])
	if err != nil {
		return d, err
	}
	doc := "usr/share/doc/" + pkg
	tr := tar.NewReader(dr)
	for {
		h, err := tr.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			return d, fmt.Errorf(".deb: data.tar unreadable: %v", err)
		}
		n := strings.TrimPrefix(path.Clean("/"+h.Name), "/")
		switch {
		case n == doc && h.Typeflag == tar.TypeSymlink:
			d.DocLink = h.Linkname
		case n == doc+"/copyright" && h.Typeflag == tar.TypeReg:
			if d.Copyright, err = io.ReadAll(io.LimitReader(tr, 4<<20)); err != nil {
				return d, err
			}
		}
	}
	return d, nil
}

func tarFile(r io.Reader, want func(string) bool) ([]byte, error) {
	tr := tar.NewReader(r)
	for {
		h, err := tr.Next()
		if err == io.EOF {
			return nil, nil
		}
		if err != nil {
			return nil, fmt.Errorf("tar unreadable: %v", err)
		}
		if h.Typeflag == tar.TypeReg && want(strings.TrimPrefix(path.Clean("/"+h.Name), "/")) {
			return io.ReadAll(io.LimitReader(tr, 4<<20))
		}
	}
}

// spdxOf maps the Debian short names of DEP-5 (copyright-format 1.0, "License specification") to SPDX
// identifiers, only where the meaning is unambiguous. Unknown names are kept as they are, never guessed.
var spdxOf = map[string]string{
	"apache-2.0": "Apache-2.0", "artistic-2.0": "Artistic-2.0", "bsd-2-clause": "BSD-2-Clause",
	"bsd-3-clause": "BSD-3-Clause", "bsd-4-clause": "BSD-4-Clause", "cc0-1.0": "CC0-1.0", "expat": "MIT",
	"gpl-1": "GPL-1.0-only", "gpl-1+": "GPL-1.0-or-later", "gpl-2": "GPL-2.0-only", "gpl-2+": "GPL-2.0-or-later",
	"gpl-3": "GPL-3.0-only", "gpl-3+": "GPL-3.0-or-later", "lgpl-2": "LGPL-2.0-only", "lgpl-2+": "LGPL-2.0-or-later",
	"lgpl-2.1": "LGPL-2.1-only", "lgpl-2.1+": "LGPL-2.1-or-later", "lgpl-3": "LGPL-3.0-only", "lgpl-3+": "LGPL-3.0-or-later",
	"gfdl-1.2": "GFDL-1.2-only", "gfdl-1.2+": "GFDL-1.2-or-later", "gfdl-1.3": "GFDL-1.3-only", "gfdl-1.3+": "GFDL-1.3-or-later",
	"isc": "ISC", "mpl-1.1": "MPL-1.1", "mpl-2.0": "MPL-2.0", "zlib": "Zlib", "x11": "X11", "fsfap": "FSFAP",
	"fsful": "FSFUL", "fsfullr": "FSFULLR", "psf-2": "PSF-2.0", "openssl": "OpenSSL", "curl": "curl",
	"unicode-dfs-2016": "Unicode-DFS-2016", "ofl-1.1": "OFL-1.1", "bsl-1.0": "BSL-1.0", "wtfpl": "WTFPL",
	"gpl-2.0+": "GPL-2.0-or-later", "gpl-3.0+": "GPL-3.0-or-later", "lgpl-2.1-or-later": "LGPL-2.1-or-later",
	"gpl-2.0-or-later": "GPL-2.0-or-later", "gpl-3.0-or-later": "GPL-3.0-or-later", "mit": "MIT",
}

// licenseTerm maps one DEP-5 license term, "with ... exception" included.
func licenseTerm(t string) string {
	t = strings.TrimSpace(t)
	low := strings.ToLower(t)
	if base, exc, ok := strings.Cut(low, " with "); ok && strings.HasSuffix(exc, " exception") {
		b, okb := spdxOf[strings.TrimSpace(base)]
		e := strings.TrimSpace(strings.TrimSuffix(exc, " exception"))
		if ex, oke := map[string]string{"gcc-exception-3.1": "GCC-exception-3.1", "gcc-exception-2.0": "GCC-exception-2.0",
			"autoconf-exception-3.0": "Autoconf-exception-3.0", "autoconf-exception-2.0": "Autoconf-exception-2.0",
			"bison-exception-2.2": "Bison-exception-2.2", "libtool-exception": "Libtool-exception",
			"classpath-exception-2.0": "Classpath-exception-2.0", "openssl-exception": "OpenSSL-exception"}[e]; okb && oke {
			return b + " WITH " + ex
		}
		return t
	}
	if s, ok := spdxOf[low]; ok {
		return s
	}
	return t
}

// licenseExpression maps a DEP-5 License first line; "or" and "and" (and ",", read as "and") become SPDX OR/AND
// when every term maps, otherwise the line is returned unchanged.
func licenseExpression(line string) string {
	line = strings.TrimSpace(line)
	if line == "" {
		return ""
	}
	norm := strings.ReplaceAll(line, ",", " and ")
	var parts []string
	var ops []string
	cur := []string{}
	for _, w := range strings.Fields(norm) {
		lw := strings.ToLower(w)
		if lw == "or" || lw == "and" {
			parts = append(parts, strings.Join(cur, " "))
			ops = append(ops, strings.ToUpper(lw))
			cur = nil
			continue
		}
		cur = append(cur, w)
	}
	parts = append(parts, strings.Join(cur, " "))
	var b strings.Builder
	for i, p := range parts {
		m := licenseTerm(p)
		if m == strings.TrimSpace(p) && !isSPDXLike(m) {
			return line
		}
		if i > 0 {
			b.WriteString(" " + ops[i-1] + " ")
		}
		b.WriteString(m)
	}
	return b.String()
}

func isSPDXLike(s string) bool {
	for _, v := range spdxOf {
		if v == s {
			return true
		}
	}
	return false
}

// CopyrightLicenses returns the distinct licenses of a machine-readable copyright file (DEP-5): the first line
// of every License field of the header and Files paragraphs, mapped to SPDX when unambiguous. ok is false when
// the file is not in the DEP-5 format: no license is then declared, nothing is guessed from free text.
func CopyrightLicenses(b []byte) (licenses []string, ok bool) {
	// a repeated field is tolerated in a copyright file (seen: Comment twice in elfutils), except those read here
	ps, err := parseParagraphs(bytes.NewReader(b), func(k string) bool { return k != "license" && k != "files" && k != "format" })
	if err != nil || len(ps) == 0 || !strings.Contains(ps[0].Get("Format"), "copyright-format/1.0") {
		return nil, false
	}
	seen := map[string]bool{}
	for i, p := range ps {
		if i > 0 && !p.Has("Files") {
			continue // stand-alone License paragraphs hold license texts, not declarations
		}
		first, _, _ := strings.Cut(p.Get("License"), "\n")
		if e := licenseExpression(first); e != "" && !seen[e] {
			seen[e] = true
			licenses = append(licenses, e)
		}
	}
	sort.Strings(licenses)
	return licenses, true
}
