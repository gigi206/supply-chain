package rpm

import (
	"fmt"
	"strings"
)

// rich is a parsed boolean dependency (rpm 4.13+): a simple dependency, or an operator over terms.
type rich struct {
	dep   *Dep
	op    string // and, or, if, unless, with, without
	terms []*rich
	other *rich // the "else" branch of if and unless
}

func tokens(s string) []string {
	var r []string
	cur := ""
	flush := func() {
		if cur != "" {
			r = append(r, cur)
			cur = ""
		}
	}
	depth := 0 // parentheses inside a name, such as perl(Foo) or glibc-gconv-extra(x86-64)
	for _, c := range s {
		switch {
		case c == '(' && cur == "":
			r = append(r, "(")
		case c == '(':
			cur += "("
			depth++
		case c == ')' && depth > 0:
			cur += ")"
			depth--
		case c == ')':
			flush()
			r = append(r, ")")
		case c == ' ' || c == '\t':
			flush()
		default:
			cur += string(c)
		}
	}
	flush()
	return r
}

var cmp = map[string]uint32{"<": SenseLess, "<=": SenseLess | SenseEqual, "=": SenseEqual, "==": SenseEqual,
	">=": SenseGreater | SenseEqual, ">": SenseGreater}

// parseRich parses "(…)"; it refuses anything it does not know rather than guessing.
func parseRich(s string) (*rich, error) {
	t := tokens(s)
	i := 0
	var term func() (*rich, error)
	var group func() (*rich, error)
	term = func() (*rich, error) {
		if i >= len(t) {
			return nil, fmt.Errorf("rich dependency %q: truncated", s)
		}
		if t[i] == "(" {
			return group()
		}
		d := &Dep{Name: t[i]}
		i++
		if i+1 < len(t) {
			if f, ok := cmp[t[i]]; ok {
				d.Flags, d.EVR = f, t[i+1]
				i += 2
			}
		}
		return &rich{dep: d}, nil
	}
	group = func() (*rich, error) {
		i++ // "("
		first, err := term()
		if err != nil {
			return nil, err
		}
		r := &rich{terms: []*rich{first}}
		for i < len(t) && t[i] != ")" {
			op := t[i]
			i++
			switch op {
			case "and", "or", "if", "unless", "with", "without":
				if r.op != "" && r.op != op {
					return nil, fmt.Errorf("rich dependency %q: mixed operators", s)
				}
				r.op = op
				x, err := term()
				if err != nil {
					return nil, err
				}
				r.terms = append(r.terms, x)
			case "else":
				if r.op != "if" && r.op != "unless" {
					return nil, fmt.Errorf("rich dependency %q: else without if", s)
				}
				x, err := term()
				if err != nil {
					return nil, err
				}
				r.other = x
			default:
				return nil, fmt.Errorf("rich dependency %q: operator %q", s, op)
			}
		}
		if i >= len(t) {
			return nil, fmt.Errorf("rich dependency %q: unclosed", s)
		}
		i++ // ")"
		if r.op == "" {
			return first, nil
		}
		return r, nil
	}
	if len(t) == 0 || t[0] != "(" {
		return nil, fmt.Errorf("rich dependency %q: no parenthesis", s)
	}
	r, err := group()
	if err == nil && i != len(t) {
		err = fmt.Errorf("rich dependency %q: trailing text", s)
	}
	return r, err
}

// eval returns the packages that satisfy the dependency, and whether it is satisfied; a condition that does not
// apply ("A if B" with B absent) is satisfied with no package.
func (r *rich) eval(sat func(Dep) []int) ([]int, bool) {
	if r.dep != nil {
		h := sat(*r.dep)
		return h, len(h) > 0
	}
	switch r.op {
	case "and":
		var all []int
		for _, x := range r.terms {
			h, ok := x.eval(sat)
			if !ok {
				return nil, false
			}
			all = append(all, h...)
		}
		return all, true
	case "or":
		for _, x := range r.terms {
			if h, ok := x.eval(sat); ok {
				return h, true
			}
		}
		return nil, false
	case "if", "unless":
		_, cond := r.terms[1].eval(sat)
		if (r.op == "if") == cond {
			return r.terms[0].eval(sat)
		}
		if r.other != nil {
			return r.other.eval(sat)
		}
		return nil, true
	case "with", "without":
		a, ok := r.terms[0].eval(sat)
		if !ok {
			return nil, false
		}
		b, _ := r.terms[1].eval(sat)
		in := map[int]bool{}
		for _, x := range b {
			in[x] = true
		}
		var out []int
		for _, x := range a {
			if in[x] == (r.op == "with") {
				out = append(out, x)
			}
		}
		return out, len(out) > 0
	}
	return nil, false
}

// EvalRich evaluates a rich dependency against a satisfier function. conditional is true for "if" and "unless":
// the dependency then holds only in some installations, and its edges are not unconditional runtime edges.
func EvalRich(s string, sat func(Dep) []int) (hits []int, ok, conditional bool, err error) {
	r, err := parseRich(strings.TrimSpace(s))
	if err != nil {
		return nil, false, false, err
	}
	hits, ok = r.eval(sat)
	return hits, ok, r.op == "if" || r.op == "unless", nil
}
