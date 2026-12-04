// Package jsonstrict reads JSON in file order, refusing duplicate keys, and writes it like Python's
// json.dumps(indent=…, ensure_ascii=False): this is the form of the oracle's files (fermer.py).
package jsonstrict

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"sort"
	"strconv"
	"strings"
	"unicode/utf8"

	"closure/internal/value"
)

// ErrDuplicate is returned for a duplicate key; the message is the oracle's.
type ErrDuplicate struct{ Key string }

func (e ErrDuplicate) Error() string { return "clé JSON en double : " + reprKey(e.Key) }

func reprKey(s string) string {
	if strings.Contains(s, "'") && !strings.Contains(s, `"`) {
		return `"` + s + `"`
	}
	return "'" + strings.ReplaceAll(s, "'", `\'`) + "'"
}

// Unmarshal decodes b; any form error is returned (the caller turns it into a refusal).
func Unmarshal(b []byte) (any, error) {
	if !utf8.Valid(b) {
		return nil, errors.New("JSON illisible : UTF-8 invalide")
	}
	d := json.NewDecoder(bytes.NewReader(b))
	d.UseNumber()
	v, err := valueOf(d)
	if err != nil {
		return nil, err
	}
	if _, err := d.Token(); err != io.EOF {
		return nil, errors.New("JSON illisible : données en trop")
	}
	return v, nil
}

func valueOf(d *json.Decoder) (any, error) {
	t, err := d.Token()
	if err != nil {
		return nil, fmt.Errorf("JSON illisible : %v", err)
	}
	switch x := t.(type) {
	case json.Delim:
		switch x {
		case '{':
			o := value.NewObject()
			for d.More() {
				k, err := d.Token()
				if err != nil {
					return nil, fmt.Errorf("JSON illisible : %v", err)
				}
				ks, ok := k.(string)
				if !ok {
					return nil, errors.New("JSON illisible : clé non textuelle")
				}
				v, err := valueOf(d)
				if err != nil {
					return nil, err
				}
				if !o.Add(ks, v) {
					return nil, ErrDuplicate{ks}
				}
			}
			if _, err := d.Token(); err != nil {
				return nil, fmt.Errorf("JSON illisible : %v", err)
			}
			return o, nil
		case '[':
			l := []any{}
			for d.More() {
				v, err := valueOf(d)
				if err != nil {
					return nil, err
				}
				l = append(l, v)
			}
			if _, err := d.Token(); err != nil {
				return nil, fmt.Errorf("JSON illisible : %v", err)
			}
			return l, nil
		}
		return nil, errors.New("JSON illisible : délimiteur inattendu")
	case json.Number:
		s := string(x)
		return value.Number{Text: s, Float: strings.ContainsAny(s, ".eE")}, nil
	case string, bool, nil:
		return x, nil
	}
	return nil, errors.New("JSON illisible : jeton inattendu")
}

// Options are the writing options: indent (0: one line, separators ", " and ": "), sorted keys.
type Options struct {
	Indent   int
	SortKeys bool
}

// Marshal encodes v like json.dumps(v, indent=Indent, ensure_ascii=False, sort_keys=SortKeys).
// Accepted types: those of value, plus int, int64, []string, map[string]string, map[string]any.
func Marshal(v any, o Options) []byte {
	var b bytes.Buffer
	write(&b, v, o, 0)
	return b.Bytes()
}

func write(b *bytes.Buffer, v any, o Options, level int) {
	switch x := v.(type) {
	case nil:
		b.WriteString("null")
	case bool:
		if x {
			b.WriteString("true")
		} else {
			b.WriteString("false")
		}
	case string:
		writeStr(b, x)
	case int:
		b.WriteString(strconv.Itoa(x))
	case int64:
		b.WriteString(strconv.FormatInt(x, 10))
	case value.Number:
		b.WriteString(x.Text)
	case value.Date:
		writeStr(b, x.Text)
	case []string:
		l := make([]any, len(x))
		for i, s := range x {
			l[i] = s
		}
		write(b, l, o, level)
	case []any:
		if len(x) == 0 {
			b.WriteString("[]")
			return
		}
		b.WriteByte('[')
		for i, e := range x {
			if i > 0 {
				b.WriteByte(',')
				if o.Indent == 0 {
					b.WriteByte(' ')
				}
			}
			ret(b, o, level+1)
			write(b, e, o, level+1)
		}
		ret(b, o, level)
		b.WriteByte(']')
	case map[string]string:
		ob := value.NewObject()
		for _, k := range sortedKeyList(x) {
			ob.Add(k, x[k])
		}
		write(b, ob, o, level)
	case map[string]any:
		ob := value.NewObject()
		for _, k := range sortedKeysAny(x) {
			ob.Add(k, x[k])
		}
		write(b, ob, o, level)
	case *value.Object:
		keys := x.Keys()
		if o.SortKeys {
			sort.Strings(keys)
		}
		if len(keys) == 0 {
			b.WriteString("{}")
			return
		}
		b.WriteByte('{')
		for i, k := range keys {
			if i > 0 {
				b.WriteByte(',')
				if o.Indent == 0 {
					b.WriteByte(' ')
				}
			}
			ret(b, o, level+1)
			writeStr(b, k)
			b.WriteString(": ")
			write(b, x.Get(k), o, level+1)
		}
		ret(b, o, level)
		b.WriteByte('}')
	default:
		panic(fmt.Sprintf("jsonstrict : type non prévu %T", v))
	}
}

func sortedKeyList(m map[string]string) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

func sortedKeysAny(m map[string]any) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

func ret(b *bytes.Buffer, o Options, level int) {
	if o.Indent > 0 {
		b.WriteByte('\n')
		b.WriteString(strings.Repeat(" ", o.Indent*level))
	}
}

// writeStr follows Python's json.encoder with ensure_ascii=False: only '"', '\' and control characters are
// escaped.
func writeStr(b *bytes.Buffer, s string) {
	b.WriteByte('"')
	for _, r := range s {
		switch r {
		case '"':
			b.WriteString(`\"`)
		case '\\':
			b.WriteString(`\\`)
		case '\n':
			b.WriteString(`\n`)
		case '\r':
			b.WriteString(`\r`)
		case '\t':
			b.WriteString(`\t`)
		case '\b':
			b.WriteString(`\b`)
		case '\f':
			b.WriteString(`\f`)
		default:
			if r < 0x20 {
				fmt.Fprintf(b, `\u%04x`, r)
			} else {
				b.WriteRune(r)
			}
		}
	}
	b.WriteByte('"')
}
