// Package spdxlic holds the SPDX License List identifiers and the check of an SPDX license expression, shared by the
// lockfile readers and the SBOM writers.
package spdxlic

import "strings"

func words(s string) map[string]bool {
	m := map[string]bool{}
	for _, w := range strings.Fields(s) {
		m[w] = true
	}
	return m
}

// IsExpression reports whether a declared license is a valid SPDX 2.3 license expression (annex D): identifiers of
// the SPDX License List (optionally with "+"), WITH and an exception of the list, AND, OR (uppercase) and parentheses.
// Anything else (a name such as "BSD" or "GPLv2+", a LicenseRef the document does not define) is not one.
func IsExpression(s string) bool {
	var toks []string
	cur := ""
	for _, c := range s {
		switch c {
		case '(', ')', ' ':
			if cur != "" {
				toks = append(toks, cur)
				cur = ""
			}
			if c != ' ' {
				toks = append(toks, string(c))
			}
		default:
			cur += string(c)
		}
	}
	if cur != "" {
		toks = append(toks, cur)
	}
	depth, wantTerm := 0, true
	for i := 0; i < len(toks); i++ {
		t := toks[i]
		if wantTerm {
			switch {
			case t == "(":
				depth++
			case LicenseIDs[strings.TrimSuffix(t, "+")]:
				wantTerm = false
				if i+2 < len(toks) && toks[i+1] == "WITH" {
					if !ExceptionIDs[toks[i+2]] {
						return false
					}
					i += 2
				}
			default:
				return false
			}
			continue
		}
		switch t {
		case ")":
			if depth--; depth < 0 {
				return false
			}
		case "AND", "OR":
			wantTerm = true
		default:
			return false
		}
	}
	return !wantTerm && depth == 0
}
