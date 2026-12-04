package rpm

import (
	"sort"
	"strings"
)

// Edge is a dependency between two packages of a set, by index; Weak for Recommends and for the conditional branches
// of rich dependencies ("A if B": A is needed only where B is installed).
type Edge struct {
	From, To int
	Weak     bool
}

// Edges resolves, inside a set of packages, each Requires (and each Recommends, when satisfied) to every package of
// the set that satisfies it: a Provides of the same name whose range meets it (rpm's rpmdsCompare), or the file it
// names. rpmlib() capabilities are rpm's own; rich (boolean) dependencies are evaluated (and, or, if, unless, else,
// with, without); one that does not parse is returned apart, not guessed.
// Requires the set does not satisfy are returned as text, never invented.
func Edges(set []Package) (edges []Edge, unsatisfied, rich []string) {
	provides := map[string][]int{}
	files := map[string][]int{}
	for i, p := range set {
		seen := map[string]bool{}
		for _, d := range p.Provides {
			if !seen[d.Name] {
				seen[d.Name] = true
				provides[d.Name] = append(provides[d.Name], i)
			}
		}
		for _, f := range p.Files {
			files[f.Path] = append(files[f.Path], i)
		}
	}
	satisfiers := func(d Dep) []int {
		var r []int
		for _, i := range provides[d.Name] {
			for _, p := range set[i].Provides {
				if p.Name == d.Name && Overlaps(p, d) {
					r = append(r, i)
					break
				}
			}
		}
		if strings.HasPrefix(d.Name, "/") {
			r = append(r, files[d.Name]...)
		}
		return r
	}
	for i, p := range set {
		for _, group := range []struct {
			deps []Dep
			weak bool
		}{{p.Requires, false}, {p.Recommends, true}} {
			seen := map[int]bool{}
			for _, d := range group.deps {
				if strings.HasPrefix(d.Name, "rpmlib(") {
					continue
				}
				var hit []int
				ok, weak := true, group.weak
				if strings.HasPrefix(d.Name, "(") {
					var err error
					var cond bool
					if hit, ok, cond, err = EvalRich(d.Name, satisfiers); err != nil {
						rich = append(rich, p.Name+" "+d.Name)
						continue
					}
					weak = weak || cond
				} else {
					hit = satisfiers(d)
					ok = len(hit) > 0
				}
				if !ok {
					if !group.weak {
						unsatisfied = append(unsatisfied, p.Name+" requires "+d.Name+" "+flagName(d.Flags)+" "+d.EVR)
					}
					continue
				}
				for _, j := range hit {
					if j != i && !seen[j] {
						seen[j] = true
						edges = append(edges, Edge{From: i, To: j, Weak: weak})
					}
				}
			}
		}
	}
	sort.Strings(unsatisfied)
	sort.Strings(rich)
	return edges, unsatisfied, rich
}
