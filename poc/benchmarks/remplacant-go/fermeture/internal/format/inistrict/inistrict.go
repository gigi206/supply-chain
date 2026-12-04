// Package inistrict reads an INI file like Python 3.13's configparser.RawConfigParser(strict=True).read_string
// (default settings): this is what the oracle fermer.py uses for meson's .wrap files and .gitmodules.
//
// Rules reproduced: sections in order, DEFAULT section inherited, lowercase keys, delimiters "=" and ":" (the first
// one met), multi-line values (lines indented more than the key, empty lines kept except at the end of a value),
// whole-line comments "#" and ";" (no end-of-line comments), duplicate section or option refused, line before any
// section refused, no interpolation.
package inistrict

import (
	"fmt"
	"strings"
	"unicode"
)

// Failure is a form fault; the message follows configparser's.
type Failure struct{ Message string }

func (e *Failure) Error() string { return e.Message }

type section struct {
	keys []string
	vals map[string][]string
}

func newSection() *section { return &section{vals: map[string][]string{}} }

func (s *section) place(k string, v []string) {
	if _, ok := s.vals[k]; !ok {
		s.keys = append(s.keys, k)
	}
	s.vals[k] = v
}

// File is a parsed INI file.
type File struct {
	names    []string
	sections map[string]*section
	fallback *section
}

const fallback = "DEFAULT"

// space follows Python's str.isspace (the \x1c to \x1f separators included).
func space(r rune) bool { return unicode.IsSpace(r) || r >= 0x1c && r <= 0x1f }

func strip(s string) string { return strings.TrimFunc(s, space) }

// repr follows Python's repr() for a short string (error messages).
func repr(s string) string {
	q := "'"
	if strings.Contains(s, "'") && !strings.Contains(s, `"`) {
		q = `"`
	}
	var b strings.Builder
	b.WriteString(q)
	for _, r := range s {
		switch {
		case r == '\\':
			b.WriteString(`\\`)
		case string(r) == q:
			b.WriteString(`\` + q)
		case r == '\n':
			b.WriteString(`\n`)
		case r == '\r':
			b.WriteString(`\r`)
		case r == '\t':
			b.WriteString(`\t`)
		case r < 0x20 || r == 0x7f:
			fmt.Fprintf(&b, `\x%02x`, r)
		default:
			b.WriteRune(r)
		}
	}
	b.WriteString(q)
	return b.String()
}

// lines follows io.StringIO iteration: splits after each "\n", newline kept.
func lines(t string) []string {
	var r []string
	for t != "" {
		i := strings.IndexByte(t, '\n')
		if i < 0 {
			r = append(r, t)
			break
		}
		r = append(r, t[:i+1])
		t = t[i+1:]
	}
	return r
}

// Read decodes text.
func Read(text string) (*File, error) {
	f := &File{sections: map[string]*section{}, fallback: newSection()}
	added := map[string]bool{}
	var cur *section
	var sectionName string
	optname := ""
	optMissing := true
	indentation := 0
	var faults []string
	for n, line := range lines(text) {
		num := n + 1
		own := strip(line)
		for _, p := range []string{"#", ";"} {
			if strings.HasPrefix(own, p) {
				own = ""
				break
			}
		}
		if own == "" {
			comment := strip(line) != ""
			if !comment && cur != nil && !optMissing && optname != "" {
				cur.vals[optname] = append(cur.vals[optname], "")
			}
			continue
		}
		indent := 0
		for i, r := range []rune(line) {
			if !space(r) {
				indent = i
				break
			}
		}
		if cur != nil && !optMissing && optname != "" && indent > indentation {
			cur.vals[optname] = append(cur.vals[optname], own)
			continue
		}
		indentation = indent
		if header, ok := sectionHeader(own); ok {
			sectionName = header
			switch {
			case f.sections[header] != nil:
				if added["s\x00"+header] {
					return nil, &Failure{fmt.Sprintf("While reading from '<string>' [line %2d]: section %s already exists", num, repr(header))}
				}
				cur = f.sections[header]
				added["s\x00"+header] = true
			case header == fallback:
				cur = f.fallback
			default:
				cur = newSection()
				f.sections[header] = cur
				f.names = append(f.names, header)
				added["s\x00"+header] = true
			}
			optname, optMissing = "", true
			continue
		}
		if cur == nil {
			return nil, &Failure{fmt.Sprintf("File contains no section headers.\nfile: '<string>', line: %d\n%s", num, repr(line))}
		}
		option, val, ok := optionValue(own)
		if !ok {
			faults = append(faults, fmt.Sprintf("\n\t[line %2d]: %s", num, repr(line)))
			continue
		}
		if option == "" {
			faults = append(faults, fmt.Sprintf("\n\t[line %2d]: %s", num, repr(line)))
		}
		option = strings.ToLower(strings.TrimRightFunc(option, space))
		if added["o\x00"+sectionName+"\x00"+option] {
			return nil, &Failure{fmt.Sprintf("While reading from '<string>' [line %2d]: option %s in section %s already exists",
				num, repr(option), repr(sectionName))}
		}
		added["o\x00"+sectionName+"\x00"+option] = true
		cur.place(option, []string{strip(val)})
		optname, optMissing = option, false
	}
	if len(faults) > 0 {
		return nil, &Failure{"Source contains parsing errors: '<string>'" + strings.Join(faults, "")}
	}
	return f, nil
}

// sectionHeader follows SECTCRE.match: "[", at least one character, then the last "]" of the line (the rest is ignored).
func sectionHeader(own string) (string, bool) {
	if !strings.HasPrefix(own, "[") {
		return "", false
	}
	j := strings.LastIndexByte(own, ']')
	if j < 2 {
		return "", false
	}
	return own[1:j], true
}

// optionValue follows OPTCRE: option up to the first "=" or ":" (trailing blanks removed), value after.
func optionValue(own string) (string, string, bool) {
	i := strings.IndexAny(own, "=:")
	if i < 0 {
		return "", "", false
	}
	return strings.TrimRightFunc(own[:i], space), own[i+1:], true
}

func join(v []string) string {
	return strings.TrimRightFunc(strings.Join(v, "\n"), space)
}

// Sections returns the sections in file order, without DEFAULT.
func (f *File) Sections() []string { return append([]string(nil), f.names...) }

// ASection reports whether the section exists (DEFAULT is not one, like has_section).
func (f *File) ASection(name string) bool { return f.sections[name] != nil }

// Get returns the value of the key (passed in lowercase) in the section, otherwise in DEFAULT.
func (f *File) Get(name, key string) (string, bool) {
	key = strings.ToLower(key)
	if s := f.sections[name]; s != nil {
		if v, ok := s.vals[key]; ok {
			return join(v), true
		}
	} else if name != fallback {
		return "", false
	}
	if v, ok := f.fallback.vals[key]; ok {
		return join(v), true
	}
	return "", false
}

// Keys returns the options of the section then those of DEFAULT that it lacks (like options()).
func (f *File) Keys(name string) []string {
	s := f.sections[name]
	if s == nil {
		return nil
	}
	r := append([]string(nil), s.keys...)
	for _, k := range f.fallback.keys {
		if _, ok := s.vals[k]; !ok {
			r = append(r, k)
		}
	}
	return r
}

// DefaultKeys returns the keys of the DEFAULT section, in order (like defaults()).
func (f *File) DefaultKeys() []string { return append([]string(nil), f.fallback.keys...) }
