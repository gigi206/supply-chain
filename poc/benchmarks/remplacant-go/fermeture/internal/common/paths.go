package common

import (
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"unicode"
)

// PyWhitespace is Python's \s class for a string (str.isspace), to be placed between brackets in an RE2 expression.
const PyWhitespace = `\t\n\x0b\x0c\r \x1c-\x1f\x{85}\x{a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}`

// IsPyWhitespace follows str.isspace for one character.
func IsPyWhitespace(r rune) bool {
	return unicode.IsSpace(r) || (r >= 0x1c && r <= 0x1f)
}

// StripPy follows str.strip() without argument.
func StripPy(s string) string { return strings.TrimFunc(s, IsPyWhitespace) }

// RStripPy follows str.rstrip() without argument.
func RStripPy(s string) string { return strings.TrimRightFunc(s, IsPyWhitespace) }

// SplitPy follows str.split() without argument.
func SplitPy(s string) []string { return strings.FieldsFunc(s, IsPyWhitespace) }

// ComparePaths follows the ordering of Python 3.13 PurePath: by parts, then by length.
func ComparePaths(a, b string) bool {
	pa, pb := strings.Split(a, string(filepath.Separator)), strings.Split(b, string(filepath.Separator))
	for i := 0; i < len(pa) && i < len(pb); i++ {
		if pa[i] != pb[i] {
			return pa[i] < pb[i]
		}
	}
	return len(pa) < len(pb)
}

// SortPaths sorts like sorted() on Paths.
func SortPaths(l []string) {
	sort.SliceStable(l, func(i, j int) bool { return ComparePaths(l[i], l[j]) })
}

// segmentPattern translates an fnmatch segment ("*", "?", "[..]", "[!..]") into a regular expression.
func segmentPattern(m string) *regexp.Regexp {
	var b strings.Builder
	b.WriteString(`(?s)^`)
	r := []rune(m)
	for i := 0; i < len(r); i++ {
		c := r[i]
		switch c {
		case '*':
			b.WriteString(`.*`)
		case '?':
			b.WriteString(`.`)
		case '[':
			j := i + 1
			if j < len(r) && r[j] == '!' {
				j++
			}
			if j < len(r) && r[j] == ']' {
				j++
			}
			for j < len(r) && r[j] != ']' {
				j++
			}
			if j >= len(r) {
				b.WriteString(`\[`)
				continue
			}
			cl, head := string(r[i+1:j]), ""
			switch {
			case strings.HasPrefix(cl, "!"):
				head, cl = "^", cl[1:]
			case strings.HasPrefix(cl, "^"):
				head, cl = `\^`, cl[1:]
			}
			b.WriteString("[" + head + strings.ReplaceAll(cl, `\`, `\\`) + "]")
			i = j
		default:
			b.WriteString(regexp.QuoteMeta(string(c)))
		}
	}
	b.WriteString(`$`)
	re, err := regexp.Compile(b.String())
	if err != nil {
		return regexp.MustCompile(`^` + regexp.QuoteMeta(m) + `$`)
	}
	return re
}

// Glob follows Path.glob(pattern) of Python 3.13 (hidden files included, "**" without following links). The order
// is not guaranteed: the caller sorts.
func Glob(base, pattern string) []string {
	folders := strings.HasSuffix(pattern, "/")
	segs := PosixParts(pattern)
	var r []string
	var descend func(d string, segs []string)
	descend = func(d string, segs []string) {
		if len(segs) == 0 {
			if !folders || IsDirectory(d) {
				r = append(r, d)
			}
			return
		}
		s := segs[0]
		switch {
		case s == "**":
			descend(d, segs[1:])
			_ = filepath.WalkDir(d, func(p string, e fs.DirEntry, err error) error {
				if err != nil || p == d {
					return nil
				}
				if e.IsDir() {
					descend(p, segs[1:])
				}
				return nil
			})
		case !strings.ContainsAny(s, "*?["):
			p := filepath.Join(d, s)
			if _, err := os.Lstat(p); err == nil {
				if len(segs) == 1 || IsDirectory(p) {
					descend(p, segs[1:])
				}
			}
		default:
			re := segmentPattern(s)
			es, err := os.ReadDir(d)
			if err != nil {
				return
			}
			for _, e := range es {
				if re.MatchString(e.Name()) {
					p := filepath.Join(d, e.Name())
					if len(segs) == 1 || IsDirectory(p) {
						descend(p, segs[1:])
					}
				}
			}
		}
	}
	if IsDirectory(base) {
		descend(base, segs)
	}
	return r
}

// RGlob follows Path.rglob(name) for a literal name: files and directories of that name under base, without following links.
func RGlob(base, name string) []string {
	var r []string
	_ = filepath.WalkDir(base, func(p string, e fs.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		if p != base && e.Name() == name {
			r = append(r, p)
		}
		return nil
	})
	return r
}

// RGlobPattern follows Path.rglob(pattern) for a one-segment pattern ("*.cmake").
func RGlobPattern(base, pattern string) []string {
	re := segmentPattern(pattern)
	var r []string
	_ = filepath.WalkDir(base, func(p string, e fs.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		if p != base && re.MatchString(e.Name()) {
			r = append(r, p)
		}
		return nil
	})
	return r
}

// PosixRelative returns p relative to base, with "/" (Path.relative_to(base).as_posix()).
func PosixRelative(base, p string) string {
	r, err := filepath.Rel(base, p)
	if err != nil {
		return p
	}
	return filepath.ToSlash(r)
}

// Parts returns the parts of an absolute path (Path.parts without the root).
func Parts(p string) []string { return PosixParts(filepath.ToSlash(p)) }
