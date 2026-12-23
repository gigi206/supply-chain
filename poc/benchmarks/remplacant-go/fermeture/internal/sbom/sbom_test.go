package sbom

import (
	"bytes"
	"encoding/json"
	"reflect"
	"sort"
	"strings"
	"testing"
	"time"

	"closure/internal/common"
	"closure/internal/lockfiles"
)

func TestIsExpression(t *testing.T) {
	for _, s := range []string{"MIT", "MIT OR Apache-2.0", "(MIT OR Apache-2.0) AND BSD-3-Clause", "Apache-2.0 WITH LLVM-exception",
		"GPL-2.0+", "GPL-3.0-or-later WITH GCC-exception-3.1", "Bugroff", "LGPL-2.1-only WITH Spelling-Provider-LGPL-exception"} {
		if !IsExpression(s) {
			t.Errorf("%s refused", s)
		}
	}
	for _, s := range []string{"MIT License", "BSD (3 clause)", "LicenseRef-file:LICENSE", "(MIT", "BSD", "GPLv2+", "LGPLv2+",
		"MIT or Apache-2.0", "GPL-2.0-only WITH Not-an-exception", "MIT AND", "MIT)"} {
		if IsExpression(s) {
			t.Errorf("%s accepted", s)
		}
	}
}

func TestMultipleLicensesNeverCombined(t *testing.T) {
	if l := cdxLicenses([]string{"MIT", "Apache-2.0"}); len(l) != 2 {
		t.Fatalf("CycloneDX: %v", l)
	}
	if d, c := spdxLicense([]string{"MIT", "Apache-2.0"}); d != "NOASSERTION" || c == "" {
		t.Fatalf("SPDX: %s %s", d, c)
	}
	if d, _ := spdxLicense([]string{"MIT OR Apache-2.0"}); d != "MIT OR Apache-2.0" {
		t.Fatalf("SPDX expression only: %s", d)
	}
}

func TestLicenseListIntact(t *testing.T) {
	if len(spdxLicenseIDs) != 740 || len(spdxExceptionIDs) != 86 || spdxLicenseIDs["GPL"] || !spdxLicenseIDs["GPL-1.0-or-later"] || !spdxLicenseIDs["ANTLR-PD"] {
		t.Fatalf("list damaged: %d licenses, %d exceptions", len(spdxLicenseIDs), len(spdxExceptionIDs))
	}
}

// TestHermetoBackendAnnotations: the facade's annotations by backend (chapter C2, cadrage-c6-c2.md L4, L5, L9): union of the
// backends of the entries of a component, "experimental:" for an x- backend, the purl type when no backend is known; SPDX: one
// annotation per backend, sorted; CycloneDX: a top-level block right after bomFormat, sorted by text, subjects sorted, the
// closure annotator and the given date; no block without component.
func TestHermetoBackendAnnotations(t *testing.T) {
	ent := func(typ, name, purlType string, bs ...string) common.Entry {
		e, err := common.NewEntry(typ, name, "1.0.0", "registry", common.Opts{URL: common.S("https://r/" + name), Hashes: common.Digests{{Alg: "sha256", Hex: strings.Repeat("a", 64)}}})
		if err != nil {
			t.Fatal(err)
		}
		e.Backends = bs
		return e
	}
	x1, x2 := ent("npm", "x", "npm", "pnpm"), ent("npm", "x", "npm", "npm")
	m, err := Assemble(Data{Name: "p", Completed: []common.Entry{x1, x2, ent("maven", "g/ant", "maven", "generic"),
		ent("maven", "g/launcher", "maven", "x-maven"), ent("golang", "example.org/m", "golang")}})
	if err != nil {
		t.Fatal(err)
	}
	got := map[string][]string{}
	for _, c := range m.Components {
		got[c.Name] = backendTexts(c)
	}
	want := map[string][]string{"x": {"hermeto:backend:npm", "hermeto:backend:pnpm"}, "g/ant": {"hermeto:backend:generic"},
		"g/launcher": {"hermeto:backend:experimental:x-maven"}, "example.org/m": {"hermeto:backend:gomod"}}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("texts: %v", got)
	}
	date := time.Date(2025, 12, 1, 0, 0, 0, 0, time.UTC)
	var s struct {
		Packages []struct {
			Name        string
			Annotations []struct{ Annotator, Comment string }
		}
	}
	if err := json.Unmarshal(m.HermetoSPDX(date), &s); err != nil {
		t.Fatal(err)
	}
	spdx := map[string][]string{}
	for _, p := range s.Packages {
		for _, a := range p.Annotations {
			if a.Annotator == "Tool: closure:backend" {
				spdx[p.Name] = append(spdx[p.Name], a.Comment)
			}
		}
	}
	if !reflect.DeepEqual(spdx, want) {
		t.Fatalf("SPDX: %v", spdx)
	}
	b := m.HermetoCycloneDX(date)
	var keys []string
	dec := json.NewDecoder(bytes.NewReader(b))
	dec.Token()
	for dec.More() {
		k, _ := dec.Token()
		keys = append(keys, k.(string))
		var skip json.RawMessage
		dec.Decode(&skip)
	}
	if len(keys) < 2 || keys[0] != "bomFormat" || keys[1] != "annotations" {
		t.Fatalf("keys: %v", keys)
	}
	var c struct {
		Annotations []struct {
			Subjects  []string
			Annotator map[string]map[string]string
			Timestamp string
			Text      string
		}
	}
	json.Unmarshal(b, &c)
	var texts []string
	for _, a := range c.Annotations {
		texts = append(texts, a.Text)
		if !sort.StringsAreSorted(a.Subjects) || a.Timestamp != "2025-12-01T00:00:00Z" || a.Annotator["component"]["name"] != "closure" || a.Annotator["component"]["type"] != "application" {
			t.Errorf("annotation: %+v", a)
		}
	}
	if !reflect.DeepEqual(texts, []string{"hermeto:backend:experimental:x-maven", "hermeto:backend:generic", "hermeto:backend:gomod", "hermeto:backend:npm", "hermeto:backend:pnpm"}) {
		t.Errorf("CycloneDX texts: %v", texts)
	}
	if len(c.Annotations[3].Subjects) != 1 || c.Annotations[3].Subjects[0] != c.Annotations[4].Subjects[0] {
		t.Errorf("x under npm and pnpm: %+v", c.Annotations)
	}
	empty, _ := Assemble(Data{Name: "p"})
	if bytes.Contains(empty.HermetoCycloneDX(date), []byte(`"annotations"`)) {
		t.Errorf("annotations without component")
	}
}

// TestNamesReadByScanners: a deb or rpm component is named without its namespace, in the tool's SBOMs and in the facade's
// (Grype matches Debian and Red Hat advisories by that name); the other types keep theirs. The source package of an rpm is in the
// purl of the tool's own SBOMs only: the facade keeps Hermeto's purl. The SPDX root cannot bear the name of a dependency.
func TestNamesReadByScanners(t *testing.T) {
	ent := func(typ, name string, q map[string]string) common.Entry {
		e, err := common.NewEntry(typ, name, "1.0-1", "registry", common.Opts{URL: common.S("https://r/" + name), Qualif: q,
			Hashes: common.Digests{{Alg: "sha256", Hex: strings.Repeat("a", 64)}}})
		if err != nil {
			t.Fatal(err)
		}
		return e
	}
	r := ent("rpm", "rocky/glibc", map[string]string{"arch": "x86_64"})
	r.Upstream = "glibc-1.0-1.src.rpm"
	m, err := Assemble(Data{Name: "lodash", DistroUnknown: []string{"r: suite sid"}, Completed: []common.Entry{r, ent("rpm", "novendor", nil),
		ent("deb", "debian/libc6", map[string]string{"distro": "debian-13", "upstream": "glibc"}), ent("npm", "@s/x", nil), ent("maven", "g/a", nil), ent("npm", "lodash", nil)}})
	if err != nil {
		t.Fatal(err)
	}
	type pkg struct{ Name, Purl string }
	cdx := func(b []byte) (map[string]string, string) {
		var d struct {
			Components []pkg
			Metadata   struct {
				Component  pkg
				Properties []struct{ Name, Value string }
			}
		}
		if err := json.Unmarshal(b, &d); err != nil {
			t.Fatal(err)
		}
		r := map[string]string{}
		for _, c := range d.Components {
			r[c.Name] = c.Purl
		}
		for _, p := range d.Metadata.Properties {
			if p.Name == "supply-chain:distribution-unknown" {
				r["head"] = p.Value
			}
		}
		return r, d.Metadata.Component.Name
	}
	spdx := func(b []byte) (map[string]string, string) {
		var d struct {
			Packages []struct {
				Name         string
				ExternalRefs []struct{ ReferenceLocator string }
			}
			CreationInfo struct{ Comment string }
		}
		if err := json.Unmarshal(b, &d); err != nil {
			t.Fatal(err)
		}
		r := map[string]string{}
		for _, c := range d.Packages[1:] {
			r[c.Name] = c.ExternalRefs[0].ReferenceLocator
		}
		if strings.Contains(d.CreationInfo.Comment, "supply-chain:distribution-unknown=r: suite sid") {
			r["head"] = "r: suite sid"
		}
		return r, d.Packages[0].Name
	}
	own := map[string]string{"glibc": "pkg:rpm/rocky/glibc@1.0-1?arch=x86_64&upstream=glibc-1.0-1.src.rpm", "novendor": "pkg:rpm/novendor@1.0-1",
		"libc6": "pkg:deb/debian/libc6@1.0-1?distro=debian-13&upstream=glibc", "@s/x": "pkg:npm/%40s/x@1.0-1", "g/a": "pkg:maven/g/a@1.0-1",
		"lodash": "pkg:npm/lodash@1.0-1", "head": "r: suite sid"}
	facade := map[string]string{}
	for k, v := range own {
		if k != "head" {
			facade[k] = v
		}
	}
	facade["glibc"] = "pkg:rpm/rocky/glibc@1.0-1?arch=x86_64"
	date := time.Date(2025, 12, 1, 0, 0, 0, 0, time.UTC)
	for _, c := range []struct {
		what  string
		read  func([]byte) (map[string]string, string)
		b     []byte
		want  map[string]string
		wroot string
	}{{"CycloneDX", cdx, m.CycloneDX(), own, "lodash"}, {"SPDX", spdx, m.SPDX(date), own, "lodash (sources)"},
		{"facade CycloneDX", cdx, m.HermetoCycloneDX(date), facade, ""}, {"facade SPDX", spdx, m.HermetoSPDX(date), facade, ""}} {
		if got, root := c.read(c.b); !reflect.DeepEqual(got, c.want) || root != c.wroot {
			t.Errorf("%s: root %q, %v", c.what, root, got)
		}
	}
}

// TestEveryScopeHasARelation: each edge scope gives a relationship type, in the tool's own SPDX and in the facade's; provided is
// PROVIDED_DEPENDENCY_OF, from the dependency to its user (cadrage-trois-retouches.md). An unknown scope would write an empty type.
func TestEveryScopeHasARelation(t *testing.T) {
	var es []common.Entry
	for _, n := range []string{"g/user", "g/used"} {
		e, err := common.NewEntry("maven", n, "1", "registry", common.Opts{URL: common.S("https://r/" + n), Hashes: common.Digests{{Alg: "sha256", Hex: strings.Repeat("a", 64)}}})
		if err != nil {
			t.Fatal(err)
		}
		es = append(es, e)
	}
	for scope, want := range map[string]string{"run": "RUNTIME_DEPENDENCY_OF", "dev": "DEV_DEPENDENCY_OF", "build": "BUILD_DEPENDENCY_OF", "test": "TEST_DEPENDENCY_OF",
		"optional": "OPTIONAL_DEPENDENCY_OF", "provided": "PROVIDED_DEPENDENCY_OF", "peer": "DEPENDS_ON", "": "DEPENDS_ON"} {
		m, err := Assemble(Data{Name: "p", Completed: es, Edges: []lockfiles.Edge{{From: lockfiles.NodeOf(es[0]), To: lockfiles.NodeOf(es[1]), Scope: scope}}})
		if err != nil {
			t.Fatal(err)
		}
		for name, raw := range map[string][]byte{"own": m.SPDX(time.Unix(0, 0)), "facade": m.HermetoSPDX(time.Unix(0, 0))} {
			var d struct {
				Packages      []struct{ SPDXID, Name string }
				Relationships []struct{ SpdxElementId, RelationshipType, RelatedSpdxElement string }
			}
			if err := json.Unmarshal(raw, &d); err != nil {
				t.Fatal(err)
			}
			names := map[string]string{}
			for _, p := range d.Packages {
				names[p.SPDXID] = p.Name
			}
			found := false
			for _, r := range d.Relationships {
				if r.RelationshipType == "" {
					t.Errorf("%s, scope %q: empty relationship type", name, scope)
				}
				a, b := names[r.SpdxElementId], names[r.RelatedSpdxElement]
				if want == "DEPENDS_ON" {
					a, b = b, a
				}
				found = found || r.RelationshipType == want && strings.HasSuffix(a, "used") && strings.HasSuffix(b, "user")
			}
			if !found {
				t.Errorf("%s, scope %q: no %s from used to user: %+v", name, scope, want, d.Relationships)
			}
		}
	}
}
