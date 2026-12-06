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
)

func TestIsExpression(t *testing.T) {
	for _, s := range []string{"MIT", "MIT OR Apache-2.0", "(MIT OR Apache-2.0) AND BSD-3-Clause", "Apache-2.0 WITH LLVM-exception",
		"GPL-2.0+", "GPL-3.0-or-later WITH GCC-exception-3.1"} {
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
	if len(spdxLicenseIDs) != 729 || len(spdxExceptionIDs) != 85 || spdxLicenseIDs["GPL"] || !spdxLicenseIDs["GPL-1.0-or-later"] || !spdxLicenseIDs["ANTLR-PD"] {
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
