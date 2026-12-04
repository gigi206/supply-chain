// Package pyrepr écrit une valeur comme repr() de Python : les raisons de refus de l'oracle citent les valeurs
// ainsi, et l'ordre de ses listes de refus suit str(dict).
package pyrepr

import (
	"fmt"
	"sort"
	"strings"
	"unicode"

	"fermeture/internal/valeur"
)

// Chaine renvoie repr(s).
func Chaine(s string) string {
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

// Valeur renvoie repr(v) pour les valeurs lues (nil, chaînes, nombres, listes, objets).
func Valeur(v any) string {
	switch x := v.(type) {
	case nil:
		return "None"
	case string:
		return Chaine(x)
	case *string:
		if x == nil {
			return "None"
		}
		return Chaine(*x)
	case bool:
		if x {
			return "True"
		}
		return "False"
	case int:
		return fmt.Sprint(x)
	case int64:
		return fmt.Sprint(x)
	case valeur.Nombre:
		return x.Texte
	case valeur.Date:
		return x.Texte
	case []string:
		p := make([]string, len(x))
		for i, s := range x {
			p[i] = Chaine(s)
		}
		return "[" + strings.Join(p, ", ") + "]"
	case []any:
		p := make([]string, len(x))
		for i, e := range x {
			p[i] = Valeur(e)
		}
		return "[" + strings.Join(p, ", ") + "]"
	case *valeur.Objet:
		var p []string
		for _, k := range x.Cles() {
			p = append(p, Chaine(k)+": "+Valeur(x.Get(k)))
		}
		return "{" + strings.Join(p, ", ") + "}"
	case map[string]string:
		cles := make([]string, 0, len(x))
		for k := range x {
			cles = append(cles, k)
		}
		sort.Strings(cles)
		var p []string
		for _, k := range cles {
			p = append(p, Chaine(k)+": "+Chaine(x[k]))
		}
		return "{" + strings.Join(p, ", ") + "}"
	}
	return fmt.Sprint(v)
}

// Tronque coupe s à n caractères (comme s[:n] de Python, en points de code).
func Tronque(s string, n int) string {
	r := []rune(s)
	if len(r) <= n {
		return s
	}
	return string(r[:n])
}
