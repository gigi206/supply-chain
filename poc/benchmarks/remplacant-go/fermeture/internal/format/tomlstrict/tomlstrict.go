// Package tomlstrict reads TOML 1.0 like Python 3.13's tomllib (which the oracle fermer.py uses): same acceptance
// rules (duplicate keys, redefined tables, frozen inline tables), same values, in file order.
//
// Values returned: string, bool, value.Number (integers: canonical decimal form; floats: true Float),
// value.Date (original text: date, date and time, local time), []any, *value.Object.
// Everything tomllib refuses is refused, with a message of the same meaning and its position.
package tomlstrict

import (
	"fmt"
	"math"
	"math/big"
	"regexp"
	"strconv"
	"strings"

	"closure/internal/value"
)

// Failure is a form fault, with its position (like tomllib's suffixed_err).
type Failure struct{ Message string }

func (e *Failure) Error() string { return e.Message }

// list is an array under construction: an array of tables receives elements after the fact.
type list struct{ elems []any }

// tomllib flags: pinned (inline table, static array) and declared (table header or dotted key).
const (
	pinned   = 0
	declared = 1
)

type node struct {
	flags      [2]bool
	recursives [2]bool
	child      map[string]*node
}

type flags struct {
	root    map[string]*node
	pending []pending
}

type pending struct {
	key []string
	d   int
}

func newFlags() *flags { return &flags{root: map[string]*node{}} }

func (f *flags) addPending(key []string, d int) {
	f.pending = append(f.pending, pending{append([]string(nil), key...), d})
}

func (f *flags) applyPending() {
	for _, a := range f.pending {
		f.place(a.key, a.d, false)
	}
	f.pending = nil
}

func (f *flags) removeAll(key []string) {
	c := f.root
	for _, k := range key[:len(key)-1] {
		n, ok := c[k]
		if !ok {
			return
		}
		c = n.child
	}
	delete(c, key[len(key)-1])
}

func (f *flags) place(key []string, d int, recursive bool) {
	c := f.root
	for _, k := range key[:len(key)-1] {
		if _, ok := c[k]; !ok {
			c[k] = &node{child: map[string]*node{}}
		}
		c = c[k].child
	}
	k := key[len(key)-1]
	if _, ok := c[k]; !ok {
		c[k] = &node{child: map[string]*node{}}
	}
	if recursive {
		c[k].recursives[d] = true
	} else {
		c[k].flags[d] = true
	}
}

func (f *flags) has(key []string, d int) bool {
	if len(key) == 0 {
		return false
	}
	c := f.root
	for _, k := range key[:len(key)-1] {
		n, ok := c[k]
		if !ok {
			return false
		}
		if n.recursives[d] {
			return true
		}
		c = n.child
	}
	if n, ok := c[key[len(key)-1]]; ok {
		return n.flags[d] || n.recursives[d]
	}
	return false
}

// nest follows NestedDict.get_or_create_nest: creates the missing tables; in an array, takes its last element.
func nest(root *value.Object, key []string, inLists bool) (*value.Object, bool) {
	c := root
	for _, k := range key {
		if !c.A(k) {
			c.Add(k, value.NewObject())
		}
		v := c.Get(k)
		if l, ok := v.(*list); ok && inLists {
			if len(l.elems) == 0 {
				return nil, false
			}
			v = l.elems[len(l.elems)-1]
		}
		o, ok := v.(*value.Object)
		if !ok {
			return nil, false
		}
		c = o
	}
	return c, true
}

type reader struct {
	src []rune
	pos int
}

func (l *reader) fault(pos int, msg string) error {
	return &Failure{msg + l.where(pos)}
}

// where follows suffixed_err: "(at line L, column C)" or "(at end of document)".
func (l *reader) where(pos int) string {
	if pos >= len(l.src) {
		return " (at end of document)"
	}
	line := 1
	start := -1
	for i := 0; i < pos; i++ {
		if l.src[i] == '\n' {
			line++
			start = i
		}
	}
	col := pos + 1
	if line != 1 {
		col = pos - start
	}
	return fmt.Sprintf(" (at line %d, column %d)", line, col)
}

func (l *reader) char(pos int) (rune, bool) {
	if pos < len(l.src) && pos >= 0 {
		return l.src[pos], true
	}
	return 0, false
}

func (l *reader) starts(pos int, s string) bool {
	i := pos
	for _, c := range s {
		if i >= len(l.src) || l.src[i] != c {
			return false
		}
		i++
	}
	return true
}

func isBlank(c rune) bool          { return c == ' ' || c == '\t' }
func isBlankOrNewline(c rune) bool { return c == ' ' || c == '\t' || c == '\n' }
func isBareKey(c rune) bool {
	return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '-' || c == '_'
}
func isCtrl(c rune) bool { return c < 32 || c == 127 }

func (l *reader) skip(pos int, f func(rune) bool) int {
	for pos < len(l.src) && f(l.src[pos]) {
		pos++
	}
	return pos
}

// forbidden returns the set of refused characters: control characters, except tab (and newline if multiline).
func forbidden(multiline bool) func(rune) bool {
	return func(c rune) bool {
		return isCtrl(c) && c != '\t' && !(multiline && c == '\n')
	}
}

// until follows skip_until.
func (l *reader) until(pos int, expected string, refusals func(rune) bool, faultAtEnd bool) (int, error) {
	r := []rune(expected)
	end := -1
	for i := pos; i+len(r) <= len(l.src); i++ {
		if l.starts(i, expected) {
			end = i
			break
		}
	}
	if end < 0 {
		end = len(l.src)
		if faultAtEnd {
			return 0, l.fault(end, "Expected "+reprShort(expected))
		}
	}
	for i := pos; i < end; i++ {
		if refusals(l.src[i]) {
			return 0, l.fault(i, "Found invalid character "+reprRune(l.src[i]))
		}
	}
	return end, nil
}

func reprShort(s string) string {
	if strings.Contains(s, "'") && !strings.Contains(s, `"`) {
		return `"` + s + `"`
	}
	return "'" + strings.ReplaceAll(strings.ReplaceAll(s, `\`, `\\`), "\n", `\n`) + "'"
}

func reprRune(c rune) string {
	switch {
	case c == '\n':
		return `'\n'`
	case c == '\r':
		return `'\r'`
	case c == '\t':
		return `'\t'`
	case isCtrl(c):
		return fmt.Sprintf(`'\x%02x'`, c)
	case c == '\'':
		return `"'"`
	case c == '\\':
		return `'\\'`
	}
	return "'" + string(c) + "'"
}

func (l *reader) comment(pos int) (int, error) {
	if c, ok := l.char(pos); ok && c == '#' {
		return l.until(pos+1, "\n", forbidden(false), false)
	}
	return pos, nil
}

func (l *reader) commentsAndBlanks(pos int) (int, error) {
	for {
		before := pos
		pos = l.skip(pos, isBlankOrNewline)
		var err error
		pos, err = l.comment(pos)
		if err != nil {
			return 0, err
		}
		if pos == before {
			return pos, nil
		}
	}
}

// Read decodes text like tomllib.loads.
func Read(text string) (*value.Object, error) {
	l := &reader{src: []rune(strings.ReplaceAll(text, "\r\n", "\n"))}
	data := value.NewObject()
	f := newFlags()
	var header []string
	pos := 0
	for {
		pos = l.skip(pos, isBlank)
		c, ok := l.char(pos)
		if !ok {
			break
		}
		if c == '\n' {
			pos++
			continue
		}
		var err error
		switch {
		case isBareKey(c) || c == '"' || c == '\'':
			pos, err = l.keyValueRule(pos, data, f, header)
			if err != nil {
				return nil, err
			}
			pos = l.skip(pos, isBlank)
		case c == '[':
			second, _ := l.char(pos + 1)
			f.applyPending()
			if second == '[' {
				pos, header, err = l.listRule(pos, data, f)
			} else {
				pos, header, err = l.tableRule(pos, data, f)
			}
			if err != nil {
				return nil, err
			}
			pos = l.skip(pos, isBlank)
		case c != '#':
			return nil, l.fault(pos, "Invalid statement")
		}
		pos, err = l.comment(pos)
		if err != nil {
			return nil, err
		}
		c, ok = l.char(pos)
		if !ok {
			break
		}
		if c != '\n' {
			return nil, l.fault(pos, "Expected newline or end of document after a statement")
		}
		pos++
	}
	return pin(data).(*value.Object), nil
}

// pin replaces the lists under construction with []any.
func pin(v any) any {
	switch x := v.(type) {
	case *list:
		r := make([]any, len(x.elems))
		for i, e := range x.elems {
			r[i] = pin(e)
		}
		return r
	case *value.Object:
		for _, k := range x.Keys() {
			x.Set(k, pin(x.Get(k)))
		}
		return x
	}
	return v
}

func keyText(key []string) string {
	p := make([]string, len(key))
	for i, k := range key {
		p[i] = reprShort(k)
	}
	if len(p) == 1 {
		return "(" + p[0] + ",)"
	}
	return "(" + strings.Join(p, ", ") + ")"
}

func (l *reader) tableRule(pos int, d *value.Object, f *flags) (int, []string, error) {
	pos = l.skip(pos+1, isBlank)
	pos, key, err := l.key(pos)
	if err != nil {
		return 0, nil, err
	}
	if f.has(key, declared) || f.has(key, pinned) {
		return 0, nil, l.fault(pos, "Cannot declare "+keyText(key)+" twice")
	}
	f.place(key, declared, false)
	if _, ok := nest(d, key, true); !ok {
		return 0, nil, l.fault(pos, "Cannot overwrite a value")
	}
	if !l.starts(pos, "]") {
		return 0, nil, l.fault(pos, "Expected ']' at the end of a table declaration")
	}
	return pos + 1, key, nil
}

func (l *reader) listRule(pos int, d *value.Object, f *flags) (int, []string, error) {
	pos = l.skip(pos+2, isBlank)
	pos, key, err := l.key(pos)
	if err != nil {
		return 0, nil, err
	}
	if f.has(key, pinned) {
		return 0, nil, l.fault(pos, "Cannot mutate immutable namespace "+keyText(key))
	}
	f.removeAll(key)
	f.place(key, declared, false)
	parent, ok := nest(d, key[:len(key)-1], true)
	if !ok {
		return 0, nil, l.fault(pos, "Cannot overwrite a value")
	}
	last := key[len(key)-1]
	if parent.A(last) {
		li, ok := parent.Get(last).(*list)
		if !ok {
			return 0, nil, l.fault(pos, "Cannot overwrite a value")
		}
		li.elems = append(li.elems, value.NewObject())
	} else {
		parent.Add(last, &list{elems: []any{value.NewObject()}})
	}
	if !l.starts(pos, "]]") {
		return 0, nil, l.fault(pos, "Expected ']]' at the end of an array declaration")
	}
	return pos + 2, key, nil
}

func join(a, b []string) []string {
	return append(append([]string(nil), a...), b...)
}

func (l *reader) keyValueRule(pos int, d *value.Object, f *flags, header []string) (int, error) {
	pos, key, v, err := l.pair(pos)
	if err != nil {
		return 0, err
	}
	parent, stem := key[:len(key)-1], key[len(key)-1]
	absParent := join(header, parent)
	for i := 1; i < len(key); i++ {
		cont := join(header, key[:i])
		if f.has(cont, declared) {
			return 0, l.fault(pos, "Cannot redefine namespace "+keyText(cont))
		}
		f.addPending(cont, declared)
	}
	if f.has(absParent, pinned) {
		return 0, l.fault(pos, "Cannot mutate immutable namespace "+keyText(absParent))
	}
	n, ok := nest(d, absParent, true)
	if !ok {
		return 0, l.fault(pos, "Cannot overwrite a value")
	}
	if n.A(stem) {
		return 0, l.fault(pos, "Cannot overwrite a value")
	}
	switch v.(type) {
	case *value.Object, *list:
		f.place(join(header, key), pinned, true)
	}
	n.Add(stem, v)
	return pos, nil
}

func (l *reader) pair(pos int) (int, []string, any, error) {
	pos, key, err := l.key(pos)
	if err != nil {
		return 0, nil, nil, err
	}
	if c, ok := l.char(pos); !ok || c != '=' {
		return 0, nil, nil, l.fault(pos, "Expected '=' after a key in a key/value pair")
	}
	pos = l.skip(pos+1, isBlank)
	pos, v, err := l.value(pos)
	if err != nil {
		return 0, nil, nil, err
	}
	return pos, key, v, nil
}

func (l *reader) key(pos int) (int, []string, error) {
	pos, part, err := l.keyPart(pos)
	if err != nil {
		return 0, nil, err
	}
	key := []string{part}
	pos = l.skip(pos, isBlank)
	for {
		if c, ok := l.char(pos); !ok || c != '.' {
			return pos, key, nil
		}
		pos = l.skip(pos+1, isBlank)
		pos, part, err = l.keyPart(pos)
		if err != nil {
			return 0, nil, err
		}
		key = append(key, part)
		pos = l.skip(pos, isBlank)
	}
}

func (l *reader) keyPart(pos int) (int, string, error) {
	c, ok := l.char(pos)
	switch {
	case ok && isBareKey(c):
		end := l.skip(pos, isBareKey)
		return end, string(l.src[pos:end]), nil
	case ok && c == '\'':
		return l.literal(pos)
	case ok && c == '"':
		return l.base(pos+1, false)
	}
	return 0, "", l.fault(pos, "Invalid initial character for a key part")
}

func (l *reader) literal(pos int) (int, string, error) {
	start := pos + 1
	end, err := l.until(start, "'", forbidden(false), true)
	if err != nil {
		return 0, "", err
	}
	return end + 1, string(l.src[start:end]), nil
}

var escapes = map[string]string{`\b`: "\b", `\t`: "\t", `\n`: "\n", `\f`: "\f", `\r`: "\r", `\"`: `"`, `\\`: `\`}

func (l *reader) base(pos int, multiline bool) (int, string, error) {
	refusals := forbidden(multiline)
	var r strings.Builder
	start := pos
	for {
		c, ok := l.char(pos)
		if !ok {
			return 0, "", l.fault(pos, "Unterminated string")
		}
		if c == '"' {
			if !multiline {
				r.WriteString(string(l.src[start:pos]))
				return pos + 1, r.String(), nil
			}
			if l.starts(pos, `"""`) {
				r.WriteString(string(l.src[start:pos]))
				return pos + 3, r.String(), nil
			}
			pos++
			continue
		}
		if c == '\\' {
			r.WriteString(string(l.src[start:pos]))
			var s string
			var err error
			pos, s, err = l.escaping(pos, multiline)
			if err != nil {
				return 0, "", err
			}
			r.WriteString(s)
			start = pos
			continue
		}
		if refusals(c) {
			return 0, "", l.fault(pos, "Illegal character "+reprRune(c))
		}
		pos++
	}
}

func (l *reader) escaping(pos int, multiline bool) (int, string, error) {
	end := pos + 2
	if end > len(l.src) {
		end = len(l.src)
	}
	id := string(l.src[pos:end])
	pos += 2
	if multiline && (id == "\\ " || id == "\\\t" || id == "\\\n") {
		if id != "\\\n" {
			pos = l.skip(pos, isBlank)
			c, ok := l.char(pos)
			if !ok {
				return pos, "", nil
			}
			if c != '\n' {
				return 0, "", l.fault(pos, `Unescaped '\' in a string`)
			}
			pos++
		}
		return l.skip(pos, isBlankOrNewline), "", nil
	}
	switch id {
	case `\u`:
		return l.hexStr(pos, 4)
	case `\U`:
		return l.hexStr(pos, 8)
	}
	if s, ok := escapes[id]; ok {
		return pos, s, nil
	}
	return 0, "", l.fault(pos, `Unescaped '\' in a string`)
}

func (l *reader) hexStr(pos, n int) (int, string, error) {
	end := pos + n
	if end > len(l.src) {
		end = len(l.src)
	}
	h := string(l.src[pos:end])
	if len([]rune(h)) != n || strings.Trim(h, "0123456789abcdefABCDEF") != "" {
		return 0, "", l.fault(pos, "Invalid hex value")
	}
	pos += n
	v, _ := strconv.ParseUint(h, 16, 64)
	if !(v <= 0xD7FF || 0xE000 <= v && v <= 0x10FFFF) {
		return 0, "", l.fault(pos, "Escaped character is not a Unicode scalar value")
	}
	return pos, string(rune(v)), nil
}

func (l *reader) multiline(pos int, lit bool) (int, string, error) {
	pos += 3
	if l.starts(pos, "\n") {
		pos++
	}
	var delim, res string
	if lit {
		delim = "'"
		end, err := l.until(pos, "'''", forbidden(true), true)
		if err != nil {
			return 0, "", err
		}
		res = string(l.src[pos:end])
		pos = end + 3
	} else {
		delim = `"`
		var err error
		pos, res, err = l.base(pos, true)
		if err != nil {
			return 0, "", err
		}
	}
	if !l.starts(pos, delim) {
		return pos, res, nil
	}
	pos++
	if !l.starts(pos, delim) {
		return pos, res + delim, nil
	}
	return pos + 1, res + delim + delim, nil
}

var (
	timeRE   = `([01][0-9]|2[0-3]):([0-5][0-9]):([0-5][0-9])(?:\.([0-9]{1,6})[0-9]*)?`
	reNumber = regexp.MustCompile(`^(?:0(?:x[0-9A-Fa-f](?:_?[0-9A-Fa-f])*|b[01](?:_?[01])*|o[0-7](?:_?[0-7])*)|[+-]?(?:0|[1-9](?:_?[0-9])*)((?:\.[0-9](?:_?[0-9])*)?(?:[eE][+-]?[0-9](?:_?[0-9])*)?))`)
	reTime   = regexp.MustCompile(`^` + timeRE)
	reDate   = regexp.MustCompile(`^([0-9]{4})-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])(?:[Tt ]` + timeRE + `(?:([Zz])|([+-])([01][0-9]|2[0-3]):([0-5][0-9]))?)?`)
)

func (l *reader) value(pos int) (int, any, error) {
	c, _ := l.char(pos)
	switch {
	case c == '"':
		if l.starts(pos, `"""`) {
			return l.multiline(pos, false)
		}
		return l.base(pos+1, false)
	case c == '\'':
		if l.starts(pos, "'''") {
			return l.multiline(pos, true)
		}
		return l.literal(pos)
	case c == 't' && l.starts(pos, "true"):
		return pos + 4, true, nil
	case c == 'f' && l.starts(pos, "false"):
		return pos + 5, false, nil
	case c == '[':
		return l.array(pos)
	case c == '{':
		return l.inlineTable(pos)
	}
	// dates and numbers fit on one line: the expression only sees the end of the line (limit of 4,096 characters)
	end := pos
	for end < len(l.src) && end-pos < 4096 && l.src[end] != '\n' {
		end++
	}
	rest := string(l.src[pos:end])
	if m := reDate.FindStringSubmatchIndex(rest); m != nil {
		text := rest[m[0]:m[1]]
		if !validDate(rest, m) {
			return 0, nil, l.fault(pos, "Invalid date or datetime")
		}
		return pos + len([]rune(text)), value.Date{Text: text}, nil
	}
	if m := reTime.FindString(rest); m != "" {
		return pos + len([]rune(m)), value.Date{Text: m}, nil
	}
	if m := reNumber.FindStringSubmatchIndex(rest); m != nil {
		text := rest[m[0]:m[1]]
		return pos + len(text), number(text, m[3] > m[2]), nil
	}
	for _, s := range []string{"inf", "nan", "-inf", "+inf", "-nan", "+nan"} {
		if l.starts(pos, s) && (len(s) == 3 || s[0] == '+' || s[0] == '-') {
			f := math.Inf(1)
			switch {
			case strings.HasSuffix(s, "nan"):
				f = math.NaN()
			case s[0] == '-':
				f = math.Inf(-1)
			}
			return pos + len(s), value.Number{Text: strconv.FormatFloat(f, 'g', -1, 64), Float: true}, nil
		}
	}
	return 0, nil, l.fault(pos, "Invalid value")
}

func number(text string, float bool) value.Number {
	t := strings.ReplaceAll(text, "_", "")
	if float {
		f, _ := strconv.ParseFloat(t, 64) // form checked by the expression; out of range: ±Inf, like float()
		return value.Number{Text: strconv.FormatFloat(f, 'g', -1, 64), Float: true}
	}
	n, _ := new(big.Int).SetString(t, 0)
	return value.Number{Text: n.String()}
}

func validDate(s string, m []int) bool {
	g := func(i int) int {
		n, _ := strconv.Atoi(s[m[2*i]:m[2*i+1]])
		return n
	}
	a, mo, j := g(1), g(2), g(3)
	if a < 1 {
		return false
	}
	days := []int{31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}[mo-1]
	if mo == 2 && (a%4 == 0 && a%100 != 0 || a%400 == 0) {
		days = 29
	}
	return j <= days
}

func (l *reader) array(pos int) (int, any, error) {
	pos++
	r := &list{elems: []any{}}
	pos, err := l.commentsAndBlanks(pos)
	if err != nil {
		return 0, nil, err
	}
	if l.starts(pos, "]") {
		return pos + 1, r, nil
	}
	for {
		var v any
		pos, v, err = l.value(pos)
		if err != nil {
			return 0, nil, err
		}
		r.elems = append(r.elems, v)
		if pos, err = l.commentsAndBlanks(pos); err != nil {
			return 0, nil, err
		}
		c, _ := l.char(pos)
		if c == ']' {
			return pos + 1, r, nil
		}
		if c != ',' {
			return 0, nil, l.fault(pos, "Unclosed array")
		}
		if pos, err = l.commentsAndBlanks(pos + 1); err != nil {
			return 0, nil, err
		}
		if l.starts(pos, "]") {
			return pos + 1, r, nil
		}
	}
}

func (l *reader) inlineTable(pos int) (int, any, error) {
	pos = l.skip(pos+1, isBlank)
	d := value.NewObject()
	f := newFlags()
	if l.starts(pos, "}") {
		return pos + 1, d, nil
	}
	for {
		var key []string
		var v any
		var err error
		pos, key, v, err = l.pair(pos)
		if err != nil {
			return 0, nil, err
		}
		parent, stem := key[:len(key)-1], key[len(key)-1]
		if f.has(key, pinned) {
			return 0, nil, l.fault(pos, "Cannot mutate immutable namespace "+keyText(key))
		}
		n, ok := nest(d, parent, false)
		if !ok {
			return 0, nil, l.fault(pos, "Cannot overwrite a value")
		}
		if n.A(stem) {
			return 0, nil, l.fault(pos, "Duplicate inline table key "+reprShort(stem))
		}
		n.Add(stem, v)
		pos = l.skip(pos, isBlank)
		c, _ := l.char(pos)
		if c == '}' {
			return pos + 1, d, nil
		}
		if c != ',' {
			return 0, nil, l.fault(pos, "Unclosed inline table")
		}
		switch v.(type) {
		case *value.Object, *list:
			f.place(key, pinned, true)
		}
		pos = l.skip(pos+1, isBlank)
	}
}
