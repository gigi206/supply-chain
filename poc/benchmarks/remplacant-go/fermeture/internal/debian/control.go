// Package debian reads the Debian formats the closure needs: deb822 paragraphs (Release, Packages, control,
// DEP-5 copyright), the clearsigned InRelease text, version ordering and relation fields as dpkg defines them,
// and the ar container of .deb files. It runs nothing: no dpkg, no apt.
package debian

import (
	"bufio"
	"fmt"
	"io"
	"strconv"
	"strings"
)

// Paragraph is one deb822 paragraph; field names are matched case-insensitively, the first spelling is kept.
type Paragraph struct {
	names  []string
	values map[string]string
}

// Get returns the value of a field ("" when absent); continuation lines are joined with "\n".
func (p Paragraph) Get(name string) string { return p.values[strings.ToLower(name)] }

// Has reports whether the field is present.
func (p Paragraph) Has(name string) bool {
	_, ok := p.values[strings.ToLower(name)]
	return ok
}

// Names returns the field names in file order.
func (p Paragraph) Names() []string { return append([]string(nil), p.names...) }

// ParseParagraphs reads deb822 text. Comment lines (starting with "#") are skipped, as dpkg does for control
// files; a duplicate field in one paragraph is refused.
func ParseParagraphs(r io.Reader) ([]Paragraph, error) { return parseParagraphs(r, nil) }

// parseParagraphs reads deb822 text; a duplicate field is refused unless tolerated[field] (first value kept).
func parseParagraphs(r io.Reader, tolerated func(string) bool) ([]Paragraph, error) {
	sc := bufio.NewScanner(r)
	sc.Buffer(make([]byte, 1<<16), 1<<26)
	var out []Paragraph
	var cur *Paragraph
	last := ""
	skip := false
	n := 0
	for sc.Scan() {
		n++
		line := strings.TrimRight(sc.Text(), "\r")
		if strings.TrimSpace(line) == "" {
			if cur != nil {
				out = append(out, *cur)
				cur, last = nil, ""
			}
			skip = false
			continue
		}
		if strings.HasPrefix(line, "#") {
			continue
		}
		if line[0] == ' ' || line[0] == '\t' {
			if skip {
				continue
			}
			if cur == nil || last == "" {
				return nil, fmt.Errorf("deb822 line %d: continuation without a field", n)
			}
			cont := strings.TrimSpace(line)
			if cont == "." {
				cont = ""
			}
			cur.values[last] += "\n" + cont
			continue
		}
		name, val, ok := strings.Cut(line, ":")
		if !ok || name == "" || strings.ContainsAny(name, " \t") {
			return nil, fmt.Errorf("deb822 line %d: no field name", n)
		}
		if cur == nil {
			cur = &Paragraph{values: map[string]string{}}
		}
		k := strings.ToLower(name)
		if _, dup := cur.values[k]; dup {
			if tolerated == nil || !tolerated(k) {
				return nil, fmt.Errorf("deb822 line %d: duplicate field %s", n, name)
			}
			last = "" // the duplicate and its continuation lines are skipped
			skip = true
			continue
		}
		skip = false
		cur.names = append(cur.names, name)
		cur.values[k] = strings.TrimSpace(val)
		last = k
	}
	if err := sc.Err(); err != nil {
		return nil, err
	}
	if cur != nil {
		out = append(out, *cur)
	}
	return out, nil
}

// ClearsignedText returns the signed text of a clearsigned OpenPGP message (InRelease), dash-escaping undone.
// The signature itself is not checked here: the InRelease is pinned by its SHA-256 in the lockfile.
func ClearsignedText(b []byte) (string, error) {
	s := strings.ReplaceAll(string(b), "\r\n", "\n")
	const head = "-----BEGIN PGP SIGNED MESSAGE-----\n"
	if !strings.HasPrefix(s, head) {
		return "", fmt.Errorf("InRelease: not a clearsigned message")
	}
	s = s[len(head):]
	// armor headers ("Hash: SHA512"), then an empty line
	i := strings.Index(s, "\n\n")
	if i < 0 {
		return "", fmt.Errorf("InRelease: no end of armor headers")
	}
	for _, h := range strings.Split(s[:i], "\n") {
		if !strings.HasPrefix(h, "Hash: ") {
			return "", fmt.Errorf("InRelease: unexpected armor header %q", h)
		}
	}
	s = s[i+2:]
	j := strings.Index(s, "\n-----BEGIN PGP SIGNATURE-----\n")
	if j < 0 {
		return "", fmt.Errorf("InRelease: no signature block")
	}
	var b2 strings.Builder
	for _, l := range strings.Split(s[:j], "\n") {
		if strings.HasPrefix(l, "-") {
			if !strings.HasPrefix(l, "- ") {
				return "", fmt.Errorf("InRelease: line starting with a dash is not escaped")
			}
			l = l[2:]
		}
		b2.WriteString(l)
		b2.WriteByte('\n')
	}
	return b2.String(), nil
}

// IndexFile is one line of the SHA256 field of a Release file.
type IndexFile struct {
	SHA256 string
	Size   int64
	Path   string
}

// ReleaseSHA256 parses the SHA256 field of a Release paragraph.
func ReleaseSHA256(p Paragraph) (map[string]IndexFile, error) {
	out := map[string]IndexFile{}
	for _, l := range strings.Split(p.Get("SHA256"), "\n") {
		f := strings.Fields(l)
		if len(f) == 0 {
			continue
		}
		if len(f) != 3 || len(f[0]) != 64 || !isHex(f[0]) {
			return nil, fmt.Errorf("Release: SHA256 line unreadable: %q", l)
		}
		size, err := strconv.ParseInt(f[1], 10, 64)
		if err != nil || strings.Trim(f[1], "0123456789") != "" {
			return nil, fmt.Errorf("Release: size unreadable: %q", l)
		}
		out[f[2]] = IndexFile{SHA256: f[0], Size: size, Path: f[2]}
	}
	if len(out) == 0 {
		return nil, fmt.Errorf("Release: no SHA256 field")
	}
	return out, nil
}

func isHex(s string) bool {
	for _, c := range s {
		if !(c >= '0' && c <= '9' || c >= 'a' && c <= 'f') {
			return false
		}
	}
	return true
}
