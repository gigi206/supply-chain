package sbom

import (
	"sort"
	"strconv"
	"strings"
	"time"

	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// The SBOMs below are written for consumers of Hermeto's bom.json (Konflux: mobster --from-hermeto, konflux-build-cli's
// content-sets.json). What those consumers read, and only that, follows Hermeto 0.64.0:
//   - every component carries the property hermeto:found_by = hermeto; in SPDX it is a package annotation whose comment
//     is byte for byte Python's json.dumps({"name": ..., "value": ...}), which mobster compares as a string;
//   - SPDX: root package "SPDXRef-DocumentRoot-File-" with an empty name (mobster replaces it by the image), DOCUMENT
//     DESCRIBES root, root CONTAINS every package, one purl reference per package, "relationships" always present;
//   - CycloneDX: no dependency edge touches an rpm component (mobster's architecture filter removes rpm components
//     without pruning "dependencies", and the serialisation then fails on the dangling reference).
// The tool name is the tool's own ("closure"), a decision of the owner. On top of Hermeto: edges, scope, checksums and
// declared licenses, as in the tool's own SBOMs.

// HermetoMarker is the comment mobster looks for (contextual_sbom/constants.py).
var HermetoMarker = string(jsonstrict.Marshal(value.Of("name", "hermeto:found_by", "value", "hermeto"), jsonstrict.Options{}))

// backends maps a purl type to the name of the Hermeto backend that would have found it.
var backends = map[string]string{"golang": "gomod", "npm": "npm", "pypi": "pip", "gem": "bundler", "cargo": "cargo",
	"rpm": "rpm", "generic": "generic", "maven": "x-maven", "deb": "deb"}

func backendOf(purl string) string {
	t := strings.TrimPrefix(purl, "pkg:")
	if i := strings.IndexAny(t, "/@?"); i >= 0 {
		t = t[:i]
	}
	if b, ok := backends[t]; ok {
		return b
	}
	return t
}

// backendTexts gives the texts of Hermeto's backend annotations of a component, sorted (models/sbom.py l. 985-1007): one per
// backend that found it, "experimental:" before the name of an x- backend (l. 240-260); a component without a known backend
// (entries derived after reading: Go modules, crates, rpm, …) takes the backend of its purl type, as before chapter C2.
func backendTexts(c *Component) []string {
	bs := c.Backends
	if len(bs) == 0 {
		bs = []string{backendOf(c.Purl)}
	}
	seen := map[string]bool{}
	var r []string
	for _, b := range bs {
		if strings.HasPrefix(b, "x-") {
			b = "experimental:" + b
		}
		if t := "hermeto:backend:" + b; !seen[t] {
			seen[t] = true
			r = append(r, t)
		}
	}
	sort.Strings(r)
	return r
}

func isRPM(purl string) bool { return strings.HasPrefix(purl, "pkg:rpm/") }

// hermetoProps returns the component's properties with hermeto:found_by first, sorted like Hermeto by (name, value).
func hermetoProps(c *Component) [][2]string {
	l := append([][2]string{{"hermeto:found_by", "hermeto"}}, c.Props...)
	sort.SliceStable(l, func(i, j int) bool {
		if l[i][0] != l[j][0] {
			return l[i][0] < l[j][0]
		}
		return l[i][1] < l[j][1]
	})
	return l
}

// HermetoCycloneDX writes the SBOM as CycloneDX 1.6 in the shape of Hermeto's bom.json. Like Hermeto's, it carries one
// top-level annotation per backend (chapter C2), right after bomFormat and absent when empty; the annotator is closure (a
// component) and not Hermeto's organisation, the timestamp is date (SOURCE_DATE_EPOCH, as for the SPDX).
func (m *Model) HermetoCycloneDX(date time.Time) []byte {
	comps := []any{}
	rpmRefs := map[string]bool{}
	for _, c := range m.Components {
		if isRPM(c.Purl) {
			rpmRefs[c.Ref] = true
		}
		o := value.Of("bom-ref", c.Ref, "name", c.Name, "purl", c.Purl)
		if c.Version != "" {
			o.Add("version", c.Version)
		}
		if c.CPE != "" {
			o.Add("cpe", c.CPE)
		}
		o.Add("properties", properties(hermetoProps(c)))
		o.Add("type", "library")
		if len(c.Hashes) > 0 {
			var hs []any
			for _, h := range c.Hashes {
				hs = append(hs, value.Of("alg", h[0], "content", h[1]))
			}
			o.Add("hashes", hs)
		}
		if c.Scope != "" {
			o.Add("scope", c.Scope)
		}
		if len(c.Licenses) > 0 {
			o.Add("licenses", cdxLicenses(c.Licenses))
		}
		if len(c.Proxy) > 0 {
			// Hermeto's mark of a registry proxy (models/sbom.py: PROXY_REF_TYPE, PROXY_COMMENT)
			var rs []any
			for _, p := range c.Proxy {
				rs = append(rs, value.Of("url", p, "type", "distribution", "comment", "proxy URL"))
			}
			o.Add("externalReferences", rs)
		}
		comps = append(comps, o)
	}
	subjects := map[string][]string{}
	for _, c := range m.Components {
		for _, t := range backendTexts(c) {
			subjects[t] = append(subjects[t], c.Ref)
		}
	}
	b := value.Of("bomFormat", "CycloneDX")
	if len(subjects) > 0 {
		texts := make([]string, 0, len(subjects))
		for t := range subjects {
			texts = append(texts, t)
		}
		sort.Strings(texts)
		var notes []any
		for _, t := range texts {
			s := subjects[t]
			sort.Strings(s)
			notes = append(notes, value.Of("subjects", s, "annotator", value.Of("component", value.Of("type", "application", "name", "closure")),
				"timestamp", date.UTC().Format("2006-01-02T15:04:05Z"), "text", t))
		}
		b.Add("annotations", notes)
	}
	b.Add("components", comps)
	b.Add("metadata", value.Of("tools", value.Of("components", []any{value.Of("type", "application", "name", "closure")})))
	b.Add("specVersion", "1.6")
	b.Add("version", 1)
	dep := map[string][]string{}
	for _, l := range m.Links {
		if l.From == "" || rpmRefs[l.From] || rpmRefs[l.To] {
			continue
		}
		dep[l.From] = append(dep[l.From], l.To)
	}
	if len(dep) > 0 {
		var refs []string
		for k := range dep {
			refs = append(refs, k)
		}
		sort.Strings(refs)
		var ds []any
		for _, k := range refs {
			vs := dep[k]
			sort.Strings(vs)
			var u []string
			for i, v := range vs {
				if i == 0 || v != vs[i-1] {
					u = append(u, v)
				}
			}
			ds = append(ds, value.Of("ref", k, "dependsOn", value.List(u)))
		}
		b.Add("dependencies", ds)
	}
	return jsonstrict.Marshal(b, jsonstrict.Options{Indent: 2})
}

// HermetoSPDX writes the SBOM as SPDX 2.3 in the shape of Hermeto's bom.json (--sbom-output-type spdx).
func (m *Model) HermetoSPDX(date time.Time) []byte {
	when := date.UTC().Format("2006-01-02T15:04:05Z")
	const root = "SPDXRef-DocumentRoot-File-"
	ids := map[string]string{}
	for i, c := range m.Components {
		ids[c.Ref] = "SPDXRef-Package-" + clean(c.Name) + "-" + strconv.Itoa(i+1)
	}
	packages := []any{value.Of("SPDXID", root, "name", "", "versionInfo", "", "externalRefs", []any{}, "annotations", []any{},
		"downloadLocation", "NOASSERTION")}
	rels := []any{value.Of("spdxElementId", "SPDXRef-DOCUMENT", "relationshipType", "DESCRIBES", "relatedSpdxElement", root)}
	for _, c := range m.Components {
		var notes []any
		for _, t := range backendTexts(c) {
			notes = append(notes, value.Of("annotator", "Tool: closure:backend", "annotationDate", when, "annotationType", "OTHER",
				"comment", t))
		}
		for _, p := range hermetoProps(c) {
			notes = append(notes, value.Of("annotator", "Tool: closure:jsonencoded", "annotationDate", when, "annotationType", "OTHER",
				"comment", string(jsonstrict.Marshal(value.Of("name", p[0], "value", p[1]), jsonstrict.Options{}))))
		}
		o := value.Of("SPDXID", ids[c.Ref], "name", c.Name, "versionInfo", c.Version)
		o.Add("externalRefs", externalRefs(c, c.Purl))
		o.Add("annotations", notes)
		dl := "NOASSERTION"
		if strings.HasPrefix(c.URL, "https://") || strings.HasPrefix(c.URL, "http://") {
			dl = c.URL
		}
		o.Add("downloadLocation", dl)
		if len(c.Proxy) > 0 {
			o.Add("sourceInfo", strings.Join(c.Proxy, ";")) // Hermeto: the proxy URLs, sorted, joined by ";"
		}
		var cs []any
		for _, x := range c.Hashes {
			if a, ok := spdxAlg[x[0]]; ok {
				cs = append(cs, value.Of("algorithm", a, "checksumValue", x[1]))
			}
		}
		if len(cs) > 0 {
			o.Add("checksums", cs)
		}
		decl, comm := spdxLicense(c.Licenses)
		o.Add("licenseDeclared", decl)
		if comm != "" {
			o.Add("licenseComments", comm)
		}
		packages = append(packages, o)
		rels = append(rels, value.Of("spdxElementId", root, "relationshipType", "CONTAINS", "relatedSpdxElement", ids[c.Ref]))
	}
	for _, l := range m.Links {
		if l.From == "" {
			continue
		}
		r := spdxRelation[l.Scope]
		from, to := ids[l.From], ids[l.To]
		o := value.Of("spdxElementId", from, "relationshipType", r.kind, "relatedSpdxElement", to)
		if r.inverse {
			o = value.Of("spdxElementId", to, "relationshipType", r.kind, "relatedSpdxElement", from)
		}
		if l.Scope == lockfiles.Pair {
			o.Add("comment", "peer dependency (peerDependencies)")
		}
		rels = append(rels, o)
	}
	doc := value.Of("spdxVersion", "SPDX-2.3", "SPDXID", "SPDXRef-DOCUMENT", "dataLicense", "CC0-1.0", "name", "",
		"documentNamespace", "NOASSERTION",
		"creationInfo", value.Of("creators", []any{"Tool: closure"}, "created", when),
		"packages", packages, "relationships", rels)
	return jsonstrict.Marshal(doc, jsonstrict.Options{Indent: 2})
}
