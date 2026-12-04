// Package yamlstrict is the port of verrous/yaml_strict.py (frozen at 2c396824): a strict YAML reader, reduced to
// what yarn, pnpm and the file lists write; everything else is refused.
//
// Read: block dictionaries and lists, {a: b} and [a, b] on one line, bare or quoted strings, | and |- blocks,
// comments. Refused: tabs, > and |+ blocks, anchors, aliases, tags, duplicate keys, << merge, multiple documents,
// inconsistent indentation, document markers ("---" or "..." at column 0 followed by a blank or the end, except a
// bare "---" on line 1). Every value is a string, except {} [] and the empty value (nil): no type is guessed.
//
// Positions are counted in code points, and blanks are those of Python's str.isspace(), like the oracle.
package yamlstrict

import (
	"encoding/json"
	"fmt"
	"regexp"
	"strings"
	"unicode"

	"closure/internal/pyrepr"
	"closure/internal/value"
)

// Unreadable: the text goes beyond what the reader accepts.
type Unreadable struct{ Msg string }

func (e *Unreadable) Error() string { return e.Msg }

func unreadable(format string, a ...any) *Unreadable {
	return &Unreadable{Msg: fmt.Sprintf(format, a...)}
}

// pyBlanks: the characters of Python's str.isspace() (and of re's \s), which differ from unicode.IsSpace.
const pyBlanks = "\t\n\x0b\x0c\r\x1c\x1d\x1e\x1f \u0085                 　"

// blankClass: the same list, written for an RE2 class.
const blankClass = `\t\n\x0b\x0c\r\x1c-\x1f \x{85}\x{a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}`

func isBlank(r rune) bool { return strings.ContainsRune(pyBlanks, r) }

func strip(s string) string  { return strings.TrimFunc(s, isBlank) }
func lstrip(s string) string { return strings.TrimLeftFunc(s, isBlank) }
func rstrip(s string) string { return strings.TrimRightFunc(s, isBlank) }

// printable follows str.isprintable(): no character of category C or Z, except the space.
func printable(s string) bool {
	for _, r := range s {
		if r != ' ' && !unicode.IsPrint(r) {
			return false
		}
	}
	return true
}

func runeCount(s string) int { return len([]rune(s)) }

// cut returns s[a:b] in code points, bounds clamped as in Python.
func cut(r []rune, a, b int) string {
	if a > len(r) {
		a = len(r)
	}
	if b > len(r) {
		b = len(r)
	}
	if a >= b {
		return ""
	}
	return string(r[a:b])
}

// --- one line ---

// line removes a comment outside quotes; refuses indentation tabs.
func line(s string, n int) (string, error) {
	head := s[:len(s)-len(lstrip(s))]
	if strings.Contains(head, "\t") {
		return "", unreadable("ligne %d : tabulation", n)
	}
	r := []rune(s)
	var q rune
	for i, c := range r {
		if q != 0 {
			if c == '\\' && q == '"' {
				if cut(r, i+1, i+2) == `"` {
					return quotedLine(r), nil
				}
			} else if c == q {
				q = 0
			}
		} else if (c == '\'' || c == '"') && (i == 0 || strings.ContainsRune(" {[,:-", r[i-1])) {
			q = c
		} else if c == '#' && (i == 0 || r[i-1] == ' ') {
			return rstrip(string(r[:i])), nil
		}
	}
	return rstrip(s), nil
}

// quotedLine: like line, with quote escapes.
func quotedLine(r []rune) string {
	var q rune
	for i := 0; i < len(r); {
		c := r[i]
		if q == '"' && c == '\\' {
			i += 2
			continue
		}
		if q != 0 {
			if c == q {
				q = 0
			}
		} else if (c == '\'' || c == '"') && (i == 0 || strings.ContainsRune(" {[,:-", r[i-1])) {
			q = c
		} else if c == '#' && (i == 0 || r[i-1] == ' ') {
			return rstrip(string(r[:i]))
		}
		i++
	}
	return rstrip(string(r))
}

// --- a value on one line ---

type stream struct {
	s []rune
	i int
	n int
}

func (f *stream) fail(m string) error {
	return unreadable("ligne %d : %s : %s", f.n, m, pyrepr.Str(cut(f.s, 0, 120)))
}

func (f *stream) char() string { return cut(f.s, f.i, f.i+1) }

func (f *stream) blanks() {
	for f.i < len(f.s) && f.s[f.i] == ' ' {
		f.i++
	}
}

func indexRune(r []rune, c rune, since int) int {
	for k := since; k < len(r); k++ {
		if r[k] == c {
			return k
		}
	}
	return -1
}

func (f *stream) quotes() (string, error) {
	q, j := f.s[f.i], f.i+1
	if q == '\'' {
		var b strings.Builder
		for {
			k := indexRune(f.s, '\'', j)
			if k < 0 {
				return "", f.fail("guillemet non fermé")
			}
			b.WriteString(string(f.s[j:k]))
			if cut(f.s, k+1, k+2) == "'" {
				b.WriteString("'")
				j = k + 2
				continue
			}
			f.i = k + 1
			return b.String(), nil
		}
	}
	for j < len(f.s) && f.s[j] != '"' {
		if f.s[j] == '\\' {
			j += 2
		} else {
			j++
		}
	}
	if j >= len(f.s) {
		return "", f.fail("guillemet non fermé")
	}
	raw := string(f.s[f.i : j+1])
	f.i = j + 1
	var r string
	if err := json.Unmarshal([]byte(raw), &r); err != nil {
		return "", f.fail("échappement non prévu")
	}
	return r, nil
}

var (
	reColonBlank = regexp.MustCompile(`:([` + blankClass + `]|$)`)
	reBlankHash  = regexp.MustCompile(`[` + blankClass + `]#`)
)

var forbiddenHead = map[string]bool{"&": true, "*": true, "!": true, "|": true, ">": true, "%": true, "@": true, "`": true, "?": true,
	"]": true, "}": true, "{": true, "[": true, ",": true, "#": true, "'": true, `"`: true, "=": true}

// nu reads a bare string up to the first end character (everything else if end is empty).
func (f *stream) nu(end string) (string, error) {
	j := f.i
	for j < len(f.s) && !strings.ContainsRune(end, f.s[j]) {
		j++
	}
	r := strip(string(f.s[f.i:j]))
	f.i = j
	rr := []rune(r)
	if (len(rr) > 0 && forbiddenHead[string(rr[0])]) || r == "<<" || r == "-" || r == ":" {
		return "", f.fail("construction non prévue")
	}
	if reColonBlank.MatchString(r) || strings.HasPrefix(r, "- ") || reBlankHash.MatchString(r) || strings.Contains(r, "\t") || !printable(r) {
		return "", f.fail("chaîne nue non prévue")
	}
	return r, nil
}

func (f *stream) value(inside bool) (any, error) {
	f.blanks()
	c := f.char()
	if c == "'" || c == `"` {
		return f.quotes()
	}
	if c == "{" {
		f.i++
		r := value.NewObject()
		for {
			f.blanks()
			if f.char() == "}" {
				f.i++
				return r, nil
			}
			var k string
			var err error
			if x := f.char(); x == "'" || x == `"` {
				k, err = f.quotes()
			} else {
				k, err = f.nu(":,}{")
			}
			if err != nil {
				return nil, err
			}
			f.blanks()
			if cut(f.s, f.i, f.i+2) != ": " {
				return nil, f.fail("dictionnaire en ligne")
			}
			f.i++
			if r.A(k) {
				return nil, f.fail("clé en double " + pyrepr.Str(k))
			}
			v, err := f.value(true)
			if err != nil {
				return nil, err
			}
			r.Add(k, v)
			f.blanks()
			if f.char() == "," {
				f.i++
			} else if f.char() != "}" {
				return nil, f.fail("dictionnaire en ligne")
			}
		}
	}
	if c == "[" {
		f.i++
		r := []any{}
		for {
			f.blanks()
			if f.char() == "]" {
				f.i++
				return r, nil
			}
			v, err := f.value(true)
			if err != nil {
				return nil, err
			}
			r = append(r, v)
			f.blanks()
			if f.char() == "," {
				f.i++
			} else if f.char() != "]" {
				return nil, f.fail("liste en ligne")
			}
		}
	}
	end := ""
	if inside {
		end = ",]}"
	}
	r, err := f.nu(end)
	if err != nil {
		return nil, err
	}
	if inside && r == "" {
		return nil, f.fail("valeur vide en ligne")
	}
	if r == "" || r == "null" || r == "~" {
		return nil, nil
	}
	return r, nil
}

func (f *stream) whole() (any, error) {
	v, err := f.value(false)
	if err != nil {
		return nil, err
	}
	f.blanks()
	if f.i != len(f.s) {
		return nil, f.fail("reste non lu")
	}
	return v, nil
}

func readStream(s string, n int) (any, error) {
	f := &stream{s: []rune(s), n: n}
	return f.whole()
}

// --- key of a block dictionary ---

var reKey = regexp.MustCompile(`^((?:'(?:[^']|'')*')|(?:"(?:[^"\\]|\\.)*")|[^` + blankClass + `'"#{}\[\],&*!|>%@` + "`" +
	`\-?:=][^#]*?|-[^` + blankClass + `#][^#]*?|\?[^` + blankClass + `#][^#]*?)[` + blankClass + `]*:(?:[` + blankClass + `]+(.*))?$`)

var reKeyEnd = regexp.MustCompile(`:(?:[` + blankClass + `]|$)`)

// key returns (key, rest, true) if the line is "key: rest".
func key(t string, n int) (string, string, bool, error) {
	m := reKey.FindStringSubmatchIndex(t)
	if m == nil {
		return "", "", false, nil
	}
	k := t[m[2]:m[3]]
	if k[0] == '\'' || k[0] == '"' {
		v, err := readStream(k, n)
		if err != nil {
			return "", "", false, err
		}
		rest := ""
		if m[4] >= 0 {
			rest = t[m[4]:m[5]]
		}
		return v.(string), strip(rest), true, nil
	}
	// bare key: stop at the first ":" followed by a blank or the end
	j := reKeyEnd.FindStringIndex(t)
	return strip(t[:j[0]]), strip(t[j[1]:]), true, nil
}

// --- the document ---

type scannedLine struct {
	n      int
	indent int
	t      string // line without comment, without surrounding blanks
	s      string // raw line
}

var reMarker = regexp.MustCompile(`^(?:---|\.\.\.)(?:[` + blankClass + `]|$)`)

type reader struct {
	lines []scannedLine
	pos   int
}

// Read reads a document; returns nil for an empty document.
func Read(text string) (any, error) {
	var lines []scannedLine
	for i, s := range strings.Split(text, "\n") {
		n := i + 1
		s = strings.TrimSuffix(s, "\r")
		t, err := line(s, n)
		if err != nil {
			return nil, err
		}
		lines = append(lines, scannedLine{n, runeCount(t) - runeCount(strings.TrimLeft(t, " ")), strip(t), s})
	}
	if len(lines) > 0 && rstrip(lines[0].s) == "---" {
		lines[0] = scannedLine{1, 0, "", ""}
	}
	for _, l := range lines {
		if reMarker.MatchString(l.s) {
			return nil, unreadable("ligne %d : marqueur de document", l.n)
		}
	}
	l := &reader{lines: lines}
	l.skip()
	if l.pos >= len(l.lines) {
		return nil, nil
	}
	if l.lines[l.pos].indent != 0 {
		return nil, unreadable("ligne %d : indentation", l.lines[l.pos].n)
	}
	r, err := l.block(0)
	if err != nil {
		return nil, err
	}
	l.skip()
	if l.pos < len(l.lines) {
		x := l.lines[l.pos]
		return nil, unreadable("ligne %d : reste non lu %s", x.n, pyrepr.Str(pyrepr.Truncated(x.t, 80)))
	}
	return r, nil
}

func (l *reader) skip() {
	for l.pos < len(l.lines) && l.lines[l.pos].t == "" {
		l.pos++
	}
}

// textBlock reads a | or |- block: lines indented more than the key, raw.
func (l *reader) textBlock(kind string, indent int) (string, error) {
	var r []string
	base := -1
	for l.pos < len(l.lines) {
		s := l.lines[l.pos].s
		if strip(s) == "" {
			if s != "" {
				return "", unreadable("bloc de texte : ligne de blancs")
			}
			r = append(r, "")
			l.pos++
			continue
		}
		ind := runeCount(s) - runeCount(strings.TrimLeft(s, " "))
		if ind <= indent {
			break
		}
		if base < 0 {
			base = ind
		}
		if ind < base {
			return "", unreadable("bloc de texte : indentation")
		}
		r = append(r, string([]rune(s)[base:]))
		l.pos++
	}
	for len(r) > 0 && r[len(r)-1] == "" {
		r = r[:len(r)-1]
	}
	for _, x := range r {
		if strings.Contains(x, "\t") {
			return "", unreadable("bloc de texte : tabulation")
		}
	}
	if l.pos == len(l.lines) && l.lines[len(l.lines)-1].s != "" {
		return "", unreadable("bloc de texte : fin de fichier sans retour à la ligne")
	}
	v := strings.Join(r, "\n")
	if kind == "|" && len(r) > 0 {
		v += "\n"
	}
	return v, nil
}

func (l *reader) value(rest string, n, indent int) (any, error) {
	if rest == "|" || rest == "|-" {
		return l.textBlock(rest, indent)
	}
	if rest != "" {
		return readStream(rest, n)
	}
	l.skip()
	if l.pos < len(l.lines) {
		x := l.lines[l.pos]
		if x.indent > indent || (x.indent == indent && strings.HasPrefix(x.t, "- ")) {
			return l.block(x.indent)
		}
	}
	return nil, nil
}

func (l *reader) block(indent int) (any, error) {
	l.skip()
	if t := l.lines[l.pos].t; strings.HasPrefix(t, "- ") || t == "-" {
		return l.list(indent)
	}
	return l.dict(indent)
}

func (l *reader) list(indent int) (any, error) {
	r := []any{}
	for {
		l.skip()
		if l.pos >= len(l.lines) || l.lines[l.pos].indent < indent {
			return r, nil
		}
		x := l.lines[l.pos]
		if x.indent != indent || !(strings.HasPrefix(x.t, "- ") || x.t == "-") {
			if x.indent == indent {
				return r, nil
			}
			return nil, unreadable("ligne %d : indentation", x.n)
		}
		rest := lstrip(string([]rune(x.t)[1:]))
		dec := x.indent + (runeCount(x.t) - runeCount(rest))
		isKey := false
		if rest != "" {
			_, _, ok, err := key(rest, x.n)
			if err != nil {
				return nil, err
			}
			isKey = ok && rest[0] != '{' && rest[0] != '['
		}
		if isKey {
			l.lines[l.pos] = scannedLine{x.n, dec, rest, x.s}
			v, err := l.block(dec)
			if err != nil {
				return nil, err
			}
			r = append(r, v)
		} else {
			l.pos++
			v, err := l.value(rest, x.n, x.indent)
			if err != nil {
				return nil, err
			}
			r = append(r, v)
		}
	}
}

func (l *reader) dict(indent int) (any, error) {
	r := value.NewObject()
	for {
		l.skip()
		if l.pos >= len(l.lines) || l.lines[l.pos].indent < indent {
			return r, nil
		}
		x := l.lines[l.pos]
		if x.indent != indent {
			return nil, unreadable("ligne %d : indentation", x.n)
		}
		if strings.HasPrefix(x.t, "- ") {
			return r, nil
		}
		k, rest, ok, err := key(x.t, x.n)
		if err != nil {
			return nil, err
		}
		if !ok {
			return nil, unreadable("ligne %d : %s", x.n, pyrepr.Str(pyrepr.Truncated(x.t, 120)))
		}
		if r.A(k) || k == "<<" {
			return nil, unreadable("ligne %d : clé en double ou fusion %s", x.n, pyrepr.Str(k))
		}
		l.pos++
		v, err := l.value(rest, x.n, x.indent)
		if err != nil {
			return nil, err
		}
		r.Add(k, v)
	}
}
