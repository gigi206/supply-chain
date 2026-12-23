package debian

import (
	"fmt"
	"io"
	"regexp"
	"strconv"
	"strings"
)

// Package is one paragraph of a Packages index, with the fields the closure uses.
type Package struct {
	Name, Architecture, Filename, SHA256, Source, MultiArch string
	Version                                                 Version
	Size                                                    int64
	Depends, PreDepends, Recommends, Provides               [][]Relation
	Fields                                                  Paragraph
}

// ParsePackages reads a Packages index. Every paragraph needs Package, Version, Architecture, Filename, Size and
// SHA256; relation fields must parse.
func ParsePackages(r io.Reader) ([]Package, error) {
	ps, err := ParseParagraphs(r)
	if err != nil {
		return nil, err
	}
	out := make([]Package, 0, len(ps))
	for _, p := range ps {
		var k Package
		k.Fields = p
		k.Name, k.Architecture, k.Filename = p.Get("Package"), p.Get("Architecture"), p.Get("Filename")
		k.SHA256, k.Source, k.MultiArch = p.Get("SHA256"), p.Get("Source"), p.Get("Multi-Arch")
		if k.Name == "" || k.Architecture == "" || k.Filename == "" || len(k.SHA256) != 64 || !isHex(k.SHA256) {
			return nil, fmt.Errorf("Packages: paragraph %q incomplete", k.Name)
		}
		if k.Version, err = ParseVersion(p.Get("Version")); err != nil {
			return nil, fmt.Errorf("Packages: %s: %v", k.Name, err)
		}
		if k.Size, err = strconv.ParseInt(p.Get("Size"), 10, 64); err != nil || k.Size < 0 {
			return nil, fmt.Errorf("Packages: %s: size unreadable", k.Name)
		}
		for _, f := range []struct {
			name string
			dst  *[][]Relation
		}{{"Depends", &k.Depends}, {"Pre-Depends", &k.PreDepends}, {"Recommends", &k.Recommends}, {"Provides", &k.Provides}} {
			if *f.dst, err = ParseRelations(p.Get(f.name)); err != nil {
				return nil, fmt.Errorf("Packages: %s: %s: %v", k.Name, f.name, err)
			}
		}
		out = append(out, k)
	}
	return out, nil
}

// SourceName returns the source package name ("Source: name (version)" or the package name).
func (p Package) SourceName() string {
	if p.Source == "" {
		return p.Name
	}
	n, _, _ := strings.Cut(p.Source, " ")
	return n
}

// Upstream returns the source package when it is not the package itself: its name, then "@version" when the index gives one
// (Source: "name (version)"). It is the value of the purl qualifier upstream, by which scanners find Debian advisories.
func (p Package) Upstream() string {
	n, v, _ := strings.Cut(p.Source, " ")
	v = strings.TrimSuffix(strings.TrimPrefix(strings.TrimSpace(v), "("), ")")
	switch {
	case n == "" || n == p.Name && v == "":
		return ""
	case v == "":
		return n
	}
	return n + "@" + v
}

var reRelease = regexp.MustCompile(`^[0-9]+(\.[0-9]+)*$`)

// Distribution returns the purl qualifier distro of a repository, "<vendor>-<version>", from the Version of its verified
// (In)Release: for Debian the first number alone (the point release is left out, as in VERSION_ID of os-release). It is ""
// when the file gives no version (sid), or when its Origin is not the vendor: nothing is guessed.
func Distribution(vendor string, release Paragraph) string {
	v := release.Get("Version")
	if !strings.EqualFold(release.Get("Origin"), vendor) || !reRelease.MatchString(v) {
		return ""
	}
	if vendor == "debian" {
		v, _, _ = strings.Cut(v, ".")
	}
	return vendor + "-" + v
}

// Edge is a dependency between two packages of a set, by index.
type Edge struct {
	From, To int
	Field    string // "Depends", "Pre-Depends" or "Recommends"
}

// satisfiers returns the packages of the set that satisfy one alternative: by name and version, or by a
// Provides of that name (a versioned relation needs a versioned Provides that meets it, as dpkg).
func satisfiers(set []Package, byName map[string][]int, provides map[string][]int, r Relation) []int {
	var out []int
	for _, i := range byName[r.Name] {
		if r.Satisfied(set[i].Version) {
			out = append(out, i)
		}
	}
	for _, i := range provides[r.Name] {
		for _, g := range set[i].Provides {
			for _, p := range g {
				if p.Name != r.Name {
					continue
				}
				if r.Op == "" || (p.Op == "=" && r.Satisfied(p.Version)) {
					out = append(out, i)
				}
			}
		}
	}
	return out
}

// Edges resolves Depends and Pre-Depends (and Recommends, when satisfied) inside a set of packages: for each
// group, the first alternative that the set satisfies gives the edges, to every package that satisfies it.
// Groups the set does not satisfy are returned as text (unsatisfied), never invented.
func Edges(set []Package) (edges []Edge, unsatisfied []string) {
	byName := map[string][]int{}
	provides := map[string][]int{}
	for i, p := range set {
		byName[p.Name] = append(byName[p.Name], i)
		for _, g := range p.Provides {
			for _, r := range g {
				provides[r.Name] = append(provides[r.Name], i)
			}
		}
	}
	for i, p := range set {
		for _, f := range []struct {
			name   string
			groups [][]Relation
		}{{"Pre-Depends", p.PreDepends}, {"Depends", p.Depends}, {"Recommends", p.Recommends}} {
			for _, g := range f.groups {
				var hit []int
				for _, alt := range g {
					if hit = satisfiers(set, byName, provides, alt); len(hit) > 0 {
						break
					}
				}
				if len(hit) == 0 {
					if f.name != "Recommends" {
						var alts []string
						for _, a := range g {
							alts = append(alts, a.String())
						}
						unsatisfied = append(unsatisfied, p.Name+" "+f.name+": "+strings.Join(alts, " | "))
					}
					continue
				}
				seen := map[int]bool{}
				for _, j := range hit {
					if !seen[j] && j != i {
						seen[j] = true
						edges = append(edges, Edge{From: i, To: j, Field: f.name})
					}
				}
			}
		}
	}
	return edges, unsatisfied
}
