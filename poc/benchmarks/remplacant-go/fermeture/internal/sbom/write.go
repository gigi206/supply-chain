package sbom

import (
	"crypto/sha256"
	"encoding/hex"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"

	"closure/internal/common"
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

func properties(l [][2]string) []any {
	r := make([]any, len(l))
	for i, p := range l {
		r[i] = value.Of("name", p[0], "value", p[1])
	}
	return r
}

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
			case spdxLicenseIDs[strings.TrimSuffix(t, "+")]:
				wantTerm = false
				if i+2 < len(toks) && toks[i+1] == "WITH" {
					if !spdxExceptionIDs[toks[i+2]] {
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

// cdxLicenses follows CycloneDX 1.6 licenseChoice: an SPDX expression is alone in the list; several declared licenses
// (whose meaning, AND or OR, is not established) are written by name, without combining them.
func cdxLicenses(l []string) []any {
	if len(l) == 1 && IsExpression(l[0]) {
		return []any{value.Of("expression", l[0])}
	}
	r := make([]any, len(l))
	for i, x := range l {
		r[i] = value.Of("license", value.Of("name", x))
	}
	return r
}

// spdxLicense returns licenseDeclared and licenseComments. A single license in expression form is declared as is;
// otherwise NOASSERTION, the licenses read being given in the comment (nothing is combined or guessed).
func spdxLicense(l []string) (string, string) {
	switch {
	case len(l) == 0:
		return "NOASSERTION", ""
	case len(l) == 1 && IsExpression(l[0]):
		return l[0], ""
	case len(l) == 1:
		return "NOASSERTION", "declared license not in SPDX form: " + l[0]
	}
	return "NOASSERTION", "declared licenses, meaning of the list not established: " + strings.Join(l, "; ")
}

// CycloneDX writes the SBOM as CycloneDX 1.6, byte for byte like the oracle for what it writes, plus the scope and
// the licenses of the components, and the edges (dependencies).
func (m *Model) CycloneDX() []byte {
	var comps []any
	for _, c := range m.Components {
		o := value.Of("type", "library", "bom-ref", c.Ref, "name", c.Name, "purl", c.Purl)
		if len(c.Hashes) > 0 {
			var hs []any
			for _, h := range c.Hashes {
				hs = append(hs, value.Of("alg", h[0], "content", h[1]))
			}
			o.Add("hashes", hs)
		}
		if c.Version != "" {
			o.Add("version", c.Version)
		}
		if len(c.Props) > 0 {
			o.Add("properties", properties(c.Props))
		}
		if c.Scope != "" {
			o.Add("scope", c.Scope)
		}
		if len(c.Licenses) > 0 {
			o.Add("licenses", cdxLicenses(c.Licenses))
		}
		comps = append(comps, o)
	}
	if comps == nil {
		comps = []any{}
	}
	meta := value.Of("component", value.Of("type", "application", "name", m.Name, "bom-ref", "root"),
		"tools", value.Of("components", []any{value.Of("type", "application", "name", "closure")}),
		"properties", properties(m.Head))
	b := value.Of("bomFormat", "CycloneDX", "specVersion", "1.6", "version", 1, "metadata", meta, "components", comps)
	if len(m.Links) > 0 {
		dep := map[string][]string{}
		for _, l := range m.Links {
			from := l.From
			if from == "" {
				from = "root"
			}
			if !common.A(dep[from], l.To) {
				dep[from] = append(dep[from], l.To)
			}
		}
		var refs []string
		for k := range dep {
			refs = append(refs, k)
		}
		sort.Strings(refs)
		var ds []any
		for _, k := range refs {
			vs := dep[k]
			sort.Strings(vs)
			ds = append(ds, value.Of("ref", k, "dependsOn", value.List(vs)))
		}
		b.Add("dependencies", ds)
	}
	return append(jsonstrict.Marshal(b, jsonstrict.Options{Indent: 1}), '\n')
}

// spdxAlg maps to the checksum algorithms of SPDX 2.3.
var spdxAlg = map[string]string{"MD5": "MD5", "SHA-1": "SHA1", "SHA-256": "SHA256", "SHA-384": "SHA384", "SHA-512": "SHA512",
	"SHA3-256": "SHA3-256", "SHA3-384": "SHA3-384", "SHA3-512": "SHA3-512"}

// spdxRelation gives the SPDX 2.3 relationship type and direction (true: "To TYPE From", like DEV_DEPENDENCY_OF).
var spdxRelation = map[string]struct {
	kind    string
	inverse bool
}{
	lockfiles.Runtime: {"RUNTIME_DEPENDENCY_OF", true},
	lockfiles.Dev:     {"DEV_DEPENDENCY_OF", true},
	lockfiles.Build:   {"BUILD_DEPENDENCY_OF", true},
	lockfiles.Test:    {"TEST_DEPENDENCY_OF", true},
	lockfiles.Option:  {"OPTIONAL_DEPENDENCY_OF", true},
	lockfiles.Pair:    {"DEPENDS_ON", false},
	lockfiles.Unknown: {"DEPENDS_ON", false},
}

// SPDX writes the SBOM as SPDX 2.3 (JSON). The scope of each edge is a relationship type there; the creation date
// comes from SOURCE_DATE_EPOCH when it is given (date), otherwise from the clock.
func (m *Model) SPDX(date time.Time) []byte {
	ids := map[string]string{"": "SPDXRef-root"}
	h := sha256.New()
	for i, c := range m.Components {
		ids[c.Ref] = "SPDXRef-Package-" + strconv.Itoa(i+1)
		h.Write([]byte(c.Ref + "\n"))
	}
	space := "https://spdx.invalid/closure/" + clean(m.Name) + "-" + hex.EncodeToString(h.Sum(nil))[:16]
	packages := []any{value.Of("SPDXID", "SPDXRef-root", "name", m.Name, "downloadLocation", "NOASSERTION", "filesAnalyzed", false,
		"licenseConcluded", "NOASSERTION", "licenseDeclared", "NOASSERTION", "copyrightText", "NOASSERTION",
		"primaryPackagePurpose", "APPLICATION")}
	for _, c := range m.Components {
		o := value.Of("SPDXID", ids[c.Ref], "name", c.Name)
		if c.Version != "" {
			o.Add("versionInfo", c.Version)
		}
		dl := "NOASSERTION"
		if strings.HasPrefix(c.URL, "https://") || strings.HasPrefix(c.URL, "http://") {
			dl = c.URL
		}
		o.Add("downloadLocation", dl)
		o.Add("filesAnalyzed", false)
		var cs []any
		for _, x := range c.Hashes {
			if a, ok := spdxAlg[x[0]]; ok {
				cs = append(cs, value.Of("algorithm", a, "checksumValue", x[1]))
			}
		}
		if len(cs) > 0 {
			o.Add("checksums", cs)
		}
		o.Add("licenseConcluded", "NOASSERTION")
		decl, comm := spdxLicense(c.Licenses)
		o.Add("licenseDeclared", decl)
		if comm != "" {
			o.Add("licenseComments", comm)
		}
		o.Add("copyrightText", "NOASSERTION")
		o.Add("externalRefs", []any{value.Of("referenceCategory", "PACKAGE-MANAGER", "referenceType", "purl", "referenceLocator", c.Purl)})
		var notes []string
		for _, p := range c.Props {
			notes = append(notes, p[0]+"="+p[1])
		}
		if c.Scope != "" {
			notes = append(notes, "scope="+c.Scope)
		}
		if len(notes) > 0 {
			o.Add("comment", strings.Join(notes, "\n"))
		}
		packages = append(packages, o)
	}
	rels := []any{value.Of("spdxElementId", "SPDXRef-DOCUMENT", "relationshipType", "DESCRIBES", "relatedSpdxElement", "SPDXRef-root")}
	for _, l := range m.Links {
		r := spdxRelation[l.Scope]
		from, to := ids[l.From], ids[l.To]
		if l.From == "" && l.Scope == lockfiles.Unknown {
			rels = append(rels, value.Of("spdxElementId", from, "relationshipType", "DEPENDS_ON", "relatedSpdxElement", to))
			continue
		}
		o := value.Of("spdxElementId", from, "relationshipType", r.kind, "relatedSpdxElement", to)
		if r.inverse {
			o = value.Of("spdxElementId", to, "relationshipType", r.kind, "relatedSpdxElement", from)
		}
		if l.Scope == lockfiles.Pair {
			o.Add("comment", "peer dependency (peerDependencies)")
		}
		rels = append(rels, o)
	}
	var head []string
	for _, p := range m.Head {
		head = append(head, p[0]+"="+p[1])
	}
	if m.NoTarget > 0 {
		head = append(head, "supply-chain:edges-without-component="+strconv.Itoa(m.NoTarget))
	}
	doc := value.Of("spdxVersion", "SPDX-2.3", "dataLicense", "CC0-1.0", "SPDXID", "SPDXRef-DOCUMENT", "name", m.Name,
		"documentNamespace", space,
		"creationInfo", value.Of("created", date.UTC().Format("2006-01-02T15:04:05Z"), "creators", []any{"Tool: closure"}, "comment", strings.Join(head, "\n")),
		"documentDescribes", []any{"SPDXRef-root"},
		"packages", packages, "relationships", rels)
	return append(jsonstrict.Marshal(doc, jsonstrict.Options{Indent: 1}), '\n')
}

var reNonID = regexp.MustCompile(`[^A-Za-z0-9.\-]`)

func clean(s string) string {
	s = reNonID.ReplaceAllString(s, "-")
	if s == "" {
		return "project"
	}
	return s
}
