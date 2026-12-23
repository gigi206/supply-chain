// Package sbom writes the closure's SBOMs (part S): CycloneDX 1.6, with the same components as fermer.py
// (checked digests, refused ones marked, gaps stated), and SPDX 2.3. On top of the oracle: the edges carried by
// the checked lockfiles and go.mod files, their scope when the lockfile states it, and the licenses declared in the
// checked archives. Nothing is guessed: an edge without a component is counted, not invented.
package sbom

import (
	"sort"
	"strconv"
	"strings"

	"closure/internal/common"
	"closure/internal/lockfiles"
)

// Refusal is a refusal for an entry, or outside any entry.
type Refusal struct {
	Entry  *common.Entry // nil: refusal outside any entry (Go vendor/)
	Purl   string
	Reason string
}

// Data is what the closure gives to the SBOM.
type Data struct {
	Name           string
	Completed      []common.Entry
	RefusedEntries []Refusal // with entry, sorted like the oracle
	Others         []Refusal // without entry
	Missing        []string
	Edges          []lockfiles.Edge
	Heads          []lockfiles.Node
	Licenses       map[string][]string // sha256 of the written file -> declared licenses
	DistroUnknown  []string            // deb repositories without a distribution number, stated in the head
}

// Component is an SBOM component: one per PURL (and per file when several share the PURL).
type Component struct {
	Ref, Name, Version, Purl string
	Hashes                   [][2]string // (CycloneDX algorithm, value), sorted
	Props                    [][2]string // (name, value), sorted
	Type                     string
	URL                      string
	Licenses                 []string
	CPE                      string   // declared (generic closure-1.0)
	Backends                 []string // Hermeto backends that found it, sorted (hermeto facade annotation, chapter C2); empty: unknown
	Scope                    string   // required | optional | excluded | "" (not stated)
	Upstream                 string   // rpm: source rpm, purl qualifier of the tool's own SBOMs (OwnPurl)
	Proxy                    []string // registry proxies it was fetched through (Hermeto's bom.json mark only), sorted
	node                     lockfiles.Node
}

// OwnPurl is the purl written in the tool's own SBOMs: with the source rpm of an rpm, by which scanners find the advisories of
// a package that its source package does not name. The hermeto facade writes Purl, equal to Hermeto's.
func (c *Component) OwnPurl() string {
	if c.Upstream == "" {
		return c.Purl
	}
	sep := "?"
	if strings.Contains(c.Purl, "?") {
		sep = "&"
	}
	return c.Purl + sep + "upstream=" + common.Quote(c.Upstream, ":/")
}

// shownName is the name of a component: for deb and rpm the package name alone, without the namespace of the purl (as Hermeto
// and syft write it, and as scanners look it up); for the other types the name of the entry.
func shownName(purl, name string) string {
	if strings.HasPrefix(purl, "pkg:deb/") || strings.HasPrefix(purl, "pkg:rpm/") {
		return name[strings.LastIndex(name, "/")+1:]
	}
	return name
}

// Model holds the components, the resolved edges and the head.
type Model struct {
	Name       string
	Components []*Component
	Head       [][2]string
	Links      []Link
	NoTarget   int // edges with an end that has no component
}

// Link is an edge between two components (empty Ref: the root).
type Link struct {
	From, To string
	Scope    string
}

// CycloneDX algorithms (ALG of the oracle).
var alg = map[string]string{"md5": "MD5", "sha1": "SHA-1", "sha256": "SHA-256", "sha384": "SHA-384", "sha512": "SHA-512",
	"sha3_256": "SHA3-256", "sha3_384": "SHA3-384", "sha3_512": "SHA3-512"}

// cdx holds the CycloneDX npm properties (CDX of the oracle).
var cdx = map[string]string{"dev": "cdx:npm:package:development", "bundled": "cdx:npm:package:bundled"}

// GemPlatform mirrors the oracle gem platform step (fermer.py).
func GemPlatform(e common.Entry) string {
	u := common.Val(e.URL)
	n := strings.TrimSuffix(u[strings.LastIndex(u, "/")+1:], ".gem")
	return strings.TrimPrefix(strings.TrimPrefix(n, e.Name+"-"+common.Val(e.Version)), "-")
}

// Purls mirrors the oracle PURL listing (fermer.py): the PURL of each entry, distinct per file; the .pom of a Maven artifact takes type=pom.
func Purls(es []common.Entry) []string {
	base := make([]string, len(es))
	others := map[string]bool{}
	for i, e := range es {
		base[i] = common.Purl(e)
		if e.Type == "maven" && !strings.HasSuffix(common.Val(e.URL), ".pom") {
			others[base[i]] = true
		}
	}
	for i, e := range es {
		if e.Type == "maven" && strings.HasSuffix(common.Val(e.URL), ".pom") && others[base[i]] {
			base[i] += "?type=pom"
		}
	}
	by := map[string]map[string]bool{}
	for i, e := range es {
		if by[base[i]] == nil {
			by[base[i]] = map[string]bool{}
		}
		by[base[i]][common.Val(e.URL)+"\x00"+common.Val(e.SHA256)+"\x00"+e.Hashes.Key()] = true
	}
	r := make([]string, len(es))
	for i, e := range es {
		p := base[i]
		if len(by[base[i]]) > 1 {
			q := ""
			pf := ""
			if e.Type == "gem" {
				pf = GemPlatform(e)
			}
			u := common.Val(e.URL)
			f := common.Unquote(u[strings.LastIndex(u, "/")+1:])
			switch {
			case pf != "":
				q = "platform=" + pf
			case f != "" && e.Type != "gem":
				q = "file_name=" + common.Quote(f, "")
			}
			if q != "" {
				if strings.Contains(p, "?") {
					p += "&" + q
				} else {
					p += "?" + q
				}
			}
		}
		r[i] = p
	}
	return r
}

// Assemble mirrors the oracle SBOM assembly (fermer.py) for the components and the head, then adds edges, scope and licenses.
func Assemble(d Data) (*Model, error) {
	all := append([]common.Entry(nil), d.Completed...)
	reasons := make([]*string, len(d.Completed))
	for _, x := range d.RefusedEntries {
		all = append(all, *x.Entry)
		r := x.Reason
		reasons = append(reasons, &r)
	}
	ps := Purls(all)
	closed := map[string]bool{}
	for i, p := range ps {
		if reasons[i] == nil {
			closed[p] = true
		}
	}
	type acc struct {
		c      *Component
		hashes map[[2]string]bool
		props  map[[2]string]bool
		lic    map[string]bool
		bk     map[string]bool
		dev    bool
		nonDev bool
	}
	comps := map[string]*acc{}
	for i, e := range all {
		p, reason := ps[i], reasons[i]
		ref := p
		if reason != nil && closed[p] {
			ref = p + "#not-closed"
		}
		a, ok := comps[ref]
		if !ok {
			a = &acc{c: &Component{Ref: ref, Name: e.Name, Purl: p, Type: e.Type, node: lockfiles.NodeOf(e)},
				hashes: map[[2]string]bool{}, props: map[[2]string]bool{}, lic: map[string]bool{}, bk: map[string]bool{}}
			comps[ref] = a
		}
		if e.Version != nil && *e.Version != "" {
			a.c.Version = *e.Version
		}
		if d := e.Declared; d != nil {
			// generic closure-1.0: the identity is the lockfile's word, only the digest is checked
			if d.Name != "" {
				a.c.Name, a.c.Version = d.Name, d.Version
			}
			if d.CPE != "" {
				a.c.CPE = d.CPE
			}
			if d.Purl != "" || d.CPE != "" {
				a.props[[2]string{"supply-chain:declared-identity", "true"}] = true
			}
		}
		a.c.Name = shownName(p, a.c.Name)
		if e.Upstream != "" {
			a.c.Upstream = e.Upstream
		}
		if a.c.URL == "" {
			a.c.URL = common.Val(e.URL)
		}
		for _, b := range e.Backends {
			a.bk[b] = true
		}
		if reason == nil {
			for _, h := range e.Hashes {
				if n, ok := alg[h.Alg]; ok && e.Type != "golang" {
					a.hashes[[2]string{n, h.Hex}] = true
				}
			}
			if e.SHA256 != nil {
				a.hashes[[2]string{"SHA-256", *e.SHA256}] = true
				for _, l := range d.Licenses[*e.SHA256] {
					a.lic[l] = true
				}
			}
			if h1, ok := e.Hashes.Get("h1"); ok && h1 != "" {
				a.props[[2]string{"supply-chain:go:h1", h1}] = true
			}
		} else {
			a.props[[2]string{"supply-chain:not-closed", *reason}] = true
			for _, h := range e.Hashes {
				a.props[[2]string{"supply-chain:lockfile:" + h.Alg, h.Hex}] = true
			}
			for al, vs := range e.Values {
				for _, v := range vs {
					a.props[[2]string{"supply-chain:lockfile:" + al, v}] = true
				}
			}
			if e.Form != nil {
				a.props[[2]string{"supply-chain:lockfile-form", *e.Form}] = true
			}
		}
		for _, l := range e.Licenses {
			a.lic[l] = true
		}
		for _, x := range e.Props {
			n := "supply-chain:" + x
			if c, ok := cdx[x]; ok && e.Type == "npm" {
				n = c
			}
			a.props[[2]string{n, "true"}] = true
		}
		if e.Source == "local" {
			a.props[[2]string{"supply-chain:internal", "true"}] = true
		}
		if e.Note != nil {
			a.props[[2]string{"supply-chain:note", *e.Note}] = true
		}
		if e.Commit != nil {
			a.props[[2]string{"supply-chain:commit", *e.Commit}] = true
		}
		if e.Pattern != nil {
			a.props[[2]string{"supply-chain:to-complete", *e.Pattern}] = true
		}
		if common.A(e.Props, "dev") || common.A(e.Props, "build") {
			a.dev = true
		} else if e.ReadScope && e.Source != "local" {
			a.nonDev = true
		}
	}
	var head [][2]string
	for _, x := range d.Others {
		if a, ok := comps[x.Purl]; ok && strings.HasPrefix(x.Reason, "vendor/") {
			a.props[[2]string{"supply-chain:vendor-refused", x.Reason}] = true
		} else {
			head = append(head, [2]string{"supply-chain:refusal-without-component", x.Purl + ": " + x.Reason})
		}
	}
	m := &Model{Name: d.Name}
	refs := make([]string, 0, len(comps))
	for k := range comps {
		refs = append(refs, k)
	}
	sort.Strings(refs)
	for _, k := range refs {
		a := comps[k]
		unclosed := false
		for p := range a.props {
			if p[0] == "supply-chain:not-closed" {
				unclosed = true
			}
		}
		if len(a.hashes) > 0 && unclosed {
			return nil, common.Refuse("SBOM: %s both closed and refused", k)
		}
		a.c.Hashes = sortItems(a.hashes)
		a.c.Props = sortItems(a.props)
		for l := range a.lic {
			a.c.Licenses = append(a.c.Licenses, l)
		}
		sort.Strings(a.c.Licenses)
		for b := range a.bk {
			a.c.Backends = append(a.c.Backends, b)
		}
		sort.Strings(a.c.Backends)
		switch {
		case a.dev && !a.nonDev:
			a.c.Scope = "excluded"
		case a.nonDev:
			a.c.Scope = "required"
		}
		m.Components = append(m.Components, a.c)
	}
	complete := len(d.RefusedEntries) == 0 && len(d.Others) == 0 && len(d.Missing) == 0
	yes := map[bool]string{true: "yes", false: "no"}[complete]
	m.Head = [][2]string{{"supply-chain:closure-complete", yes}, {"supply-chain:refusal", strconv.Itoa(len(d.RefusedEntries) + len(d.Others))}}
	missing := append([]string(nil), d.Missing...)
	sort.Strings(missing)
	for _, x := range missing {
		m.Head = append(m.Head, [2]string{"supply-chain:missing", x})
	}
	for _, x := range d.DistroUnknown {
		m.Head = append(m.Head, [2]string{"supply-chain:distribution-unknown", x})
	}
	sort.Slice(head, func(i, j int) bool {
		return head[i][0] < head[j][0] || head[i][0] == head[j][0] && head[i][1] < head[j][1]
	})
	m.Head = append(m.Head, head...)
	m.connect(d)
	return m, nil
}

func sortItems(s map[[2]string]bool) [][2]string {
	r := make([][2]string, 0, len(s))
	for x := range s {
		r = append(r, x)
	}
	sort.Slice(r, func(i, j int) bool { return r[i][0] < r[j][0] || r[i][0] == r[j][0] && r[i][1] < r[j][1] })
	return r
}

// connect resolves the lockfile edges to components (by type, name and version); the SBOM root depends
// on the project's packages (heads). An edge to a node without a component is counted, never invented.
func (m *Model) connect(d Data) {
	by := map[lockfiles.Node][]string{}
	for _, c := range m.Components {
		if strings.HasSuffix(c.Ref, "#not-closed") {
			continue
		}
		by[c.node] = append(by[c.node], c.Ref)
	}
	seen := map[Link]bool{}
	add := func(l Link) {
		if l.From == l.To || seen[l] {
			return
		}
		seen[l] = true
		m.Links = append(m.Links, l)
	}
	refsOf := func(n lockfiles.Node) []string {
		if n.Root {
			return []string{""}
		}
		return by[n]
	}
	for _, t := range d.Heads {
		for _, r := range refsOf(t) {
			add(Link{"", r, lockfiles.Unknown})
		}
	}
	for _, a := range d.Edges {
		from, to := refsOf(a.From), refsOf(a.To)
		if len(from) == 0 || len(to) == 0 {
			m.NoTarget++
			continue
		}
		for _, x := range from {
			for _, y := range to {
				add(Link{x, y, a.Scope})
			}
		}
	}
	sort.Slice(m.Links, func(i, j int) bool {
		a, b := m.Links[i], m.Links[j]
		return a.From < b.From || a.From == b.From && (a.To < b.To || a.To == b.To && a.Scope < b.Scope)
	})
}
