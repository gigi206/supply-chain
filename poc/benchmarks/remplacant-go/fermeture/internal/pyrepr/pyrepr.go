// Package pyrepr writes a value like Python's repr(): the oracle's refusal reasons quote values this way, and the
// order of its refusal lists follows str(dict).
package pyrepr

import (
	"fmt"
	"sort"
	"strings"
	"unicode"

	"closure/internal/value"
)

// Str returns repr(s).
func Str(s string) string {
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
		case r == unicode.ReplacementChar:
			b.WriteRune(r)
		case r < 0x20 || r == 0x7f:
			fmt.Fprintf(&b, `\x%02x`, r)
		case !unicode.IsPrint(r) && r != ' ':
			switch {
			case r <= 0xff:
				fmt.Fprintf(&b, `\x%02x`, r)
			case r <= 0xffff:
				fmt.Fprintf(&b, `\u%04x`, r)
			default:
				fmt.Fprintf(&b, `\U%08x`, r)
			}
		default:
			b.WriteRune(r)
		}
	}
	b.WriteString(q)
	return b.String()
}

// Value returns repr(v) for the values read (nil, strings, numbers, lists, objects).
func Value(v any) string {
	switch x := v.(type) {
	case nil:
		return "None"
	case string:
		return Str(x)
	case *string:
		if x == nil {
			return "None"
		}
		return Str(*x)
	case bool:
		if x {
			return "True"
		}
		return "False"
	case int:
		return fmt.Sprint(x)
	case int64:
		return fmt.Sprint(x)
	case value.Number:
		return x.Text
	case value.Date:
		return x.Text
	case []string:
		p := make([]string, len(x))
		for i, s := range x {
			p[i] = Str(s)
		}
		return "[" + strings.Join(p, ", ") + "]"
	case []any:
		p := make([]string, len(x))
		for i, e := range x {
			p[i] = Value(e)
		}
		return "[" + strings.Join(p, ", ") + "]"
	case *value.Object:
		var p []string
		for _, k := range x.Keys() {
			p = append(p, Str(k)+": "+Value(x.Get(k)))
		}
		return "{" + strings.Join(p, ", ") + "}"
	case map[string]string:
		keys := make([]string, 0, len(x))
		for k := range x {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		var p []string
		for _, k := range keys {
			p = append(p, Str(k)+": "+Str(x[k]))
		}
		return "{" + strings.Join(p, ", ") + "}"
	}
	return fmt.Sprint(v)
}

// Truncated cuts s to n characters (like Python's s[:n], in code points).
func Truncated(s string, n int) string {
	r := []rune(s)
	if len(r) <= n {
		return s
	}
	return string(r[:n])
}
