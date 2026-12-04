package debian

import (
	"fmt"
	"strconv"
	"strings"
)

// Version is a Debian version: [epoch:]upstream[-revision].
type Version struct {
	Epoch    int
	Upstream string
	Revision string
}

// ParseVersion splits a version as dpkg's parseversion does (epoch before the first colon, revision after the last
// hyphen) and checks its characters.
func ParseVersion(s string) (Version, error) {
	var v Version
	s = strings.TrimSpace(s)
	if s == "" {
		return v, fmt.Errorf("empty version")
	}
	if e, rest, ok := strings.Cut(s, ":"); ok {
		n, err := strconv.Atoi(e)
		if err != nil || n < 0 {
			return v, fmt.Errorf("version %q: epoch unreadable", s)
		}
		v.Epoch, s = n, rest
	}
	if i := strings.LastIndex(s, "-"); i >= 0 {
		v.Upstream, v.Revision = s[:i], s[i+1:]
		if v.Revision == "" {
			return v, fmt.Errorf("version: empty revision")
		}
	} else {
		v.Upstream = s
	}
	if v.Upstream == "" || v.Upstream[0] < '0' || v.Upstream[0] > '9' {
		return v, fmt.Errorf("version %q: upstream part must start with a digit", s)
	}
	for _, c := range v.Upstream + v.Revision {
		if !(c >= '0' && c <= '9' || c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || strings.ContainsRune(".+~-:", c)) {
			return v, fmt.Errorf("version %q: character %q not allowed", s, c)
		}
	}
	return v, nil
}

// String formats the version back.
func (v Version) String() string {
	s := v.Upstream
	if v.Epoch > 0 {
		s = strconv.Itoa(v.Epoch) + ":" + s
	}
	if v.Revision != "" {
		s += "-" + v.Revision
	}
	return s
}

// order is dpkg's order(): digits 0, letters their code, "~" before everything (even the end), others after letters.
func order(c byte) int {
	switch {
	case c >= '0' && c <= '9':
		return 0
	case c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z':
		return int(c)
	case c == '~':
		return -1
	case c != 0:
		return int(c) + 256
	}
	return 0
}

func isDigit(c byte) bool { return c >= '0' && c <= '9' }

// verrevcmp is dpkg's verrevcmp (lib/dpkg/version.c).
func verrevcmp(a, b string) int {
	at := func(s string, i int) byte {
		if i < len(s) {
			return s[i]
		}
		return 0
	}
	i, j := 0, 0
	for i < len(a) || j < len(b) {
		firstDiff := 0
		for (i < len(a) && !isDigit(a[i])) || (j < len(b) && !isDigit(b[j])) {
			ac, bc := order(at(a, i)), order(at(b, j))
			if ac != bc {
				return ac - bc
			}
			i++
			j++
		}
		for at(a, i) == '0' {
			i++
		}
		for at(b, j) == '0' {
			j++
		}
		for isDigit(at(a, i)) && isDigit(at(b, j)) {
			if firstDiff == 0 {
				firstDiff = int(a[i]) - int(b[j])
			}
			i++
			j++
		}
		if isDigit(at(a, i)) {
			return 1
		}
		if isDigit(at(b, j)) {
			return -1
		}
		if firstDiff != 0 {
			return firstDiff
		}
	}
	return 0
}

// Compare orders two versions as dpkg --compare-versions: negative, zero or positive.
func Compare(a, b Version) int {
	if a.Epoch != b.Epoch {
		if a.Epoch < b.Epoch {
			return -1
		}
		return 1
	}
	if c := verrevcmp(a.Upstream, b.Upstream); c != 0 {
		return c
	}
	return verrevcmp(a.Revision, b.Revision)
}

// Relation is one alternative of a relation field: name[:arch] [(op version)].
type Relation struct {
	Name    string
	ArchQ   string // ":any", ":native" or an architecture, without the colon
	Op      string // "", "<<", "<=", "=", ">=", ">>"
	Version Version
}

func (r Relation) String() string {
	s := r.Name
	if r.ArchQ != "" {
		s += ":" + r.ArchQ
	}
	if r.Op != "" {
		s += " (" + r.Op + " " + r.Version.String() + ")"
	}
	return s
}

// ParseRelations parses Depends-like fields: groups separated by commas, alternatives by "|". Architecture
// restrictions ("[amd64]") and build profiles ("<!nocheck>") are refused: they do not occur in binary indexes.
func ParseRelations(s string) ([][]Relation, error) {
	var out [][]Relation
	s = strings.ReplaceAll(s, "\n", " ")
	if strings.TrimSpace(s) == "" {
		return nil, nil
	}
	for _, g := range strings.Split(s, ",") {
		var alts []Relation
		for _, a := range strings.Split(g, "|") {
			a = strings.TrimSpace(a)
			if a == "" {
				return nil, fmt.Errorf("relation %q: empty alternative", s)
			}
			if strings.Contains(a, "[") || strings.Contains(a, "<!") {
				return nil, fmt.Errorf("relation %q: architecture or profile restriction", a)
			}
			var r Relation
			name := a
			if k := strings.Index(a, "("); k >= 0 {
				if !strings.HasSuffix(a, ")") {
					return nil, fmt.Errorf("relation %q: unclosed version", a)
				}
				name = strings.TrimSpace(a[:k])
				in := strings.TrimSpace(a[k+1 : len(a)-1])
				op := ""
				for _, o := range []string{"<<", "<=", ">=", ">>", "=", "<", ">"} {
					if strings.HasPrefix(in, o) {
						op = o
						break
					}
				}
				if op == "" {
					return nil, fmt.Errorf("relation %q: operator unreadable", a)
				}
				v, err := ParseVersion(strings.TrimSpace(in[len(op):]))
				if err != nil {
					return nil, fmt.Errorf("relation %q: %v", a, err)
				}
				switch op { // obsolete forms, as dpkg reads them
				case "<":
					op = "<="
				case ">":
					op = ">="
				}
				r.Op, r.Version = op, v
			}
			if n, q, ok := strings.Cut(name, ":"); ok {
				name, r.ArchQ = n, q
			}
			if !validName(name) {
				return nil, fmt.Errorf("relation %q: package name unreadable", a)
			}
			r.Name = name
			alts = append(alts, r)
		}
		out = append(out, alts)
	}
	return out, nil
}

// validName follows Debian policy 5.6.1: lowercase letters, digits, "+", "-", "."; at least two characters,
// starting with an alphanumeric.
func validName(n string) bool {
	if len(n) < 2 || !(n[0] >= 'a' && n[0] <= 'z' || isDigit(n[0])) {
		return false
	}
	for i := 0; i < len(n); i++ {
		c := n[i]
		if !(c >= 'a' && c <= 'z' || isDigit(c) || c == '+' || c == '-' || c == '.') {
			return false
		}
	}
	return true
}

// Satisfied reports whether version v meets the relation's constraint.
func (r Relation) Satisfied(v Version) bool {
	c := Compare(v, r.Version)
	switch r.Op {
	case "":
		return true
	case "<<":
		return c < 0
	case "<=":
		return c <= 0
	case "=":
		return c == 0
	case ">=":
		return c >= 0
	case ">>":
		return c > 0
	}
	return false
}
