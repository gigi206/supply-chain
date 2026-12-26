package hermeto

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"encoding/binary"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/closure"
	"closure/internal/digest"
	"closure/internal/lockfiles"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): one address given by the supplements of two packages.
func TestSupplementsDisagree(t *testing.T) {
	src := t.TempDir()
	put := func(dir, sha string) {
		d := filepath.Join(src, dir)
		if err := os.MkdirAll(d, 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(d, SupplementName), []byte(`{"https://h.example/x.tgz": {"sha256": "`+strings.Repeat(sha, 64)+`"}}`), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	ps := []lockfiles.Package{{Type: "npm", Path: "a"}, {Type: "npm", Path: "b"}}
	put("a", "a")
	put("b", "a")
	if r, used, err := supplements(src, ps); err != nil || len(r) != 1 || len(used) != 2 {
		t.Fatalf("same digest twice: %v %v %v", r, used, err)
	}
	put("b", "b")
	if r, _, err := supplements(src, ps); code(err) != codeInvalid || !strings.Contains(err.Error(), "different digests by two supplements") {
		t.Errorf("two digests: %v %v", r, err)
	}
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »): a path that goes up, though it stays
// inside the sources.
func TestInputPathGoingUpRefused(t *testing.T) {
	src := t.TempDir()
	for _, d := range []string{"a", "b"} {
		if err := os.MkdirAll(filepath.Join(src, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := ParseInput(`{"type": "npm", "path": "b"}`, src); err != nil {
		t.Fatal(err)
	}
	if r, err := ParseInput(`{"type": "npm", "path": "a/../b"}`, src); code(err) != codeInvalid || !strings.Contains(err.Error(), "path must be relative") {
		t.Errorf("a/../b: %v %v", r, err)
	}
}

// Refusals never reached until then (cadrage-mutations.md, « 45 refus jamais atteints de la façade Hermeto »): each input is sound but for
// the flaw under test, and the exit code is checked too, since the façade promises Hermeto's.

func refusedAs(t *testing.T, what string, err error, want int, part string) {
	t.Helper()
	if code(err) != want || !strings.Contains(err.Error(), part) {
		t.Errorf("%s: code %d and a refusal holding %q expected, got %d: %v", what, want, part, code(err), err)
	}
}

// put writes files under dir, name then content.
func put(t *testing.T, dir string, files ...string) {
	t.Helper()
	for i := 0; i < len(files); i += 2 {
		p := filepath.Join(dir, files[i])
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(files[i+1]), 0o644); err != nil {
			t.Fatal(err)
		}
	}
}

func quiet(string, string, ...any) {}

// alone removes the variables the façade reads.
func alone(t *testing.T) {
	t.Helper()
	for _, v := range os.Environ() {
		if k, _, _ := strings.Cut(v, "="); strings.HasPrefix(k, "HERMETO_") || k == "CLOSURE_CACHE" {
			t.Setenv(k, "") // restored at the end of the test
			os.Unsetenv(k)
		}
	}
}

// listing is a closure.json of the files given: path under deps/, address, content; the files are written too.
func listing(t *testing.T, out string, files ...string) {
	t.Helper()
	var l []string
	for i := 0; i < len(files); i += 3 {
		put(t, out, "deps/"+files[i], files[i+2])
		l = append(l, `{"path": "`+files[i]+`", "url": "`+files[i+1]+`", "sha256": "`+digest.SHA256([]byte(files[i+2]))+`"}`)
	}
	put(t, out, "closure.json", `{"files": [`+strings.Join(l, ", ")+`]}`)
}

// smallRpm is an rpm file reduced to its lead, an empty signature header, and name, version, release, arch and source.
func smallRpm() string {
	header := func(tags ...string) []byte {
		be := binary.BigEndian
		h, store := []byte{0x8e, 0xad, 0xe8, 1, 0, 0, 0, 0}, ""
		h = be.AppendUint32(h, uint32(len(tags)))
		var idx []byte
		for i, v := range tags {
			for _, x := range []uint32{[]uint32{1000, 1001, 1002, 1022, 1044}[i], 6, uint32(len(store)), 1} {
				idx = be.AppendUint32(idx, x)
			}
			store += v + "\x00"
		}
		h = be.AppendUint32(h, uint32(len(store)))
		return append(append(h, idx...), store...)
	}
	b := make([]byte, 96)
	copy(b, []byte{0xed, 0xab, 0xee, 0xdb})
	return string(append(append(b, header()...), header("a", "1", "2", "noarch", "a.src.rpm")...))
}

func gz(t *testing.T, s string) string {
	t.Helper()
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	if _, err := z.Write([]byte(s)); err != nil {
		t.Fatal(err)
	}
	z.Close()
	return b.String()
}

// crate is x-1.0.0.crate with one more file than its Cargo.toml.
func crate(t *testing.T, name, content string) string {
	t.Helper()
	var b bytes.Buffer
	w := tar.NewWriter(&b)
	for _, f := range [][2]string{{"Cargo.toml", "[package]\n"}, {name, content}} {
		if err := w.WriteHeader(&tar.Header{Name: "x-1.0.0/" + f[0], Typeflag: tar.TypeReg, Mode: 0o644, Size: int64(len(f[1]))}); err != nil {
			t.Fatal(err)
		}
		if _, err := w.Write([]byte(f[1])); err != nil {
			t.Fatal(err)
		}
	}
	w.Close()
	return gz(t, b.String())
}

func TestOptionsRefused(t *testing.T) {
	names := map[string]string{"--source": "source"}
	if o, rest, err := options([]string{"gomod", "--source", "d"}, names, nil); err != nil || o["source"] != "d" || len(rest) != 1 {
		t.Fatalf("%v %v %v", o, rest, err)
	}
	_, _, err := options([]string{"gomod", "--sources", "d"}, names, nil)
	refusedAs(t, "unknown option", err, codeUsage, "unknown option --sources")
}

func TestOptionWithoutValueRefused(t *testing.T) {
	_, _, err := options([]string{"gomod", "--source"}, map[string]string{"--source": "source"}, nil)
	refusedAs(t, "option without its value", err, codeUsage, "--source: value expected")
}

// A relative path means nothing once the current directory is gone.
func TestAbsoluteWithoutDirectoryRefused(t *testing.T) {
	d := filepath.Join(t.TempDir(), "gone")
	if err := os.Mkdir(d, 0o755); err != nil {
		t.Fatal(err)
	}
	t.Chdir(d)
	if a, err := absolute("x"); err != nil || filepath.Base(a) != "x" {
		t.Fatalf("%v %v", a, err)
	}
	if err := os.Remove(d); err != nil {
		t.Fatal(err)
	}
	a, err := absolute("x")
	refusedAs(t, "current directory removed ("+a+")", err, codeUsage, "getwd")
}

const emptyRpms = "lockfileVersion: 1\nlockfileVendor: redhat\n"

// The sound request ends without network nor package manager: an rpms.lock.yaml without package.
func TestFetchDepsCommandRefused(t *testing.T) {
	alone(t)
	src := t.TempDir()
	put(t, src, "rpms.lock.yaml", emptyRpms)
	run := func(out string, args ...string) error {
		return cmdFetchDeps(append([]string{"--source", src, "--output", out}, args...), globals{mode: "strict"}, quiet)
	}
	out := filepath.Join(t.TempDir(), "out")
	if err := run(out, "rpm"); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(out, ".build-config.json")); err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		what string
		args []string
		code int
		part string
	}{
		{"two requests", []string{"rpm", "gomod"}, codeUsage, "one PKG argument expected"},
		{"no such source", []string{"rpm", "--source", filepath.Join(src, "absent")}, codeUsage, "absent is not a directory"},
		{"the source is a file", []string{"rpm", "--source", filepath.Join(src, "rpms.lock.yaml")}, codeUsage, "rpms.lock.yaml is not a directory"},
		{"SBOM of another format", []string{"rpm", "--sbom-output-type", "xml"}, codeUsage, "cyclonedx or spdx"},
		{"output to be escaped", []string{"rpm", "--output", filepath.Join(t.TempDir(), "a b")}, codeUnsupported, "only [A-Za-z0-9._/-] are supported"},
	} {
		out := filepath.Join(t.TempDir(), "out")
		refusedAs(t, c.what, run(out, c.args...), c.code, c.part)
		if _, err := os.Stat(filepath.Join(out, "bom.json")); err == nil {
			t.Errorf("%s: bom.json written", c.what)
		}
	}
}

// A run into the output of an earlier one: nothing of it is renamed nor replaced.
func TestFetchDepsOutputInUseRefused(t *testing.T) {
	alone(t)
	src, out := t.TempDir(), t.TempDir()
	put(t, src, "rpms.lock.yaml", emptyRpms)
	put(t, out, "bom.json", "earlier", "bom.spdx.json", "earlier")
	err := FetchDeps(&Request{Packages: []lockfiles.Package{{Type: "rpm", Path: "."}}}, src, out, "cyclonedx", Config{}, quiet)
	refusedAs(t, "output in use", err, codeRejected, "output not empty")
	if b, _ := os.ReadFile(filepath.Join(out, "bom.json")); string(b) != "earlier" {
		t.Errorf("bom.json replaced: %q", b)
	}
}

// One package refused fails the run, and leaves neither Hermeto's SBOM nor what the later commands read. The file comes from the
// read-only cache, laid out by host and path; its host is on the reviewed list or not.
func TestFetchDepsPackageRefused(t *testing.T) {
	alone(t)
	src, cache, p := t.TempDir(), t.TempDir(), smallRpm()
	put(t, src, "rpms.lock.yaml", emptyRpms+"arches:\n- arch: x86_64\n  packages:\n  - url: https://h.example/a-1-2.noarch.rpm\n    repoid: baseos\n    checksum: sha256:"+
		digest.SHA256([]byte(p))+"\n    name: a\n    evr: 1-2\n")
	put(t, cache, "h.example/a-1-2.noarch.rpm", p)
	t.Setenv("CLOSURE_CACHE", cache)
	req := &Request{Packages: []lockfiles.Package{{Type: "rpm", Path: "."}}}
	out := filepath.Join(t.TempDir(), "out")
	if err := FetchDeps(req, src, out, "cyclonedx", Config{Settings: closure.Settings{Hosts: []string{"h.example"}}}, quiet); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(filepath.Join(out, "deps", "rpm", "x86_64", "baseos", "a-1-2.noarch.rpm")); string(b) != p {
		t.Fatal("the rpm is not in the output")
	}
	out = filepath.Join(t.TempDir(), "out")
	err := FetchDeps(req, src, out, "cyclonedx", Config{}, quiet)
	refusedAs(t, "host outside the list", err, codeRejected, "1 packages refused")
	for _, n := range []string{"bom.json", ".build-config.json"} {
		if _, err := os.Stat(filepath.Join(out, n)); err == nil {
			t.Errorf("%s written after a refusal", n)
		}
	}
}

func TestGenerateEnvCommandRefused(t *testing.T) {
	from, to := t.TempDir(), filepath.Join(t.TempDir(), "env")
	put(t, from, ".build-config.json", `{"environment_variables": [], "project_files": []}`)
	if err := cmdGenerateEnv([]string{from, "-o", to, "-f", "env"}, quiet); err != nil {
		t.Fatal(err)
	}
	refusedAs(t, "another format", cmdGenerateEnv([]string{from, "-o", to, "-f", "xml"}, quiet), codeUsage, "--format: json or env")
	_, _, _, err := target([]string{filepath.Join(from, ".build-config.json")}, nil)
	refusedAs(t, "a file for the output directory", err, codeUsage, "is not a directory")
}

func TestOutputDirectoryNotGivenRefused(t *testing.T) {
	_, _, _, err := target(nil, nil)
	refusedAs(t, "no output directory", err, codeUsage, "FROM_OUTPUT_DIR expected")
}

func TestReadConfigRefused(t *testing.T) {
	d := t.TempDir()
	put(t, d, "sound", "gomod:\n  proxy_url: https://p.example/\n", "tab", "gomod:\n\tproxy_url: https://p.example/\n", "list", "- gomod\n")
	if c, err := readConfig(filepath.Join(d, "sound")); err != nil || c.Proxies["gomod"] == "" {
		t.Fatalf("%v %v", c, err)
	}
	for _, c := range []struct {
		name string
		code int
		part string
	}{{"absent", codeUsage, "absent"}, {"tab", codeInvalid, "--config-file: line"}, {"list", codeInvalid, "mapping expected"}} {
		_, err := readConfig(filepath.Join(d, c.name))
		refusedAs(t, c.name, err, c.code, c.part)
	}
}

func TestReadBuildConfigRefused(t *testing.T) {
	config := func(vars, files string) string {
		return `{"environment_variables": [` + vars + `], "project_files": [` + files + `]}`
	}
	for _, c := range []struct{ what, text, part string }{
		{"sound", config(`{"name": "A", "value": "1"}`, `{"abspath": "/a", "template": "x"}`), ""},
		{"list", "[]", "object expected"},
		{"variable that is not an object", config(`"A"`, ""), "unreadable variable"},
		{"variable without value", config(`{"name": "A"}`, ""), "unreadable variable"},
		{"variable whose name is a number", config(`{"name": 1, "value": "1"}`, ""), "unreadable variable"},
		{"file that is not an object", config("", `"/a"`), "unreadable project file"},
		{"file without template", config("", `{"abspath": "/a"}`), "unreadable project file"},
		{"relative file", config("", `{"abspath": "a", "template": "x"}`), "unreadable project file"},
	} {
		d := t.TempDir()
		put(t, d, ".build-config.json", c.text)
		r, err := readBuildConfig(d)
		if c.part == "" {
			if err != nil || len(r.Variables) != 1 || len(r.Files) != 1 {
				t.Fatalf("%v %v", r, err)
			}
			continue
		}
		refusedAs(t, c.what, err, codeBase, c.part)
	}
}

func TestParseInputFormRefused(t *testing.T) {
	src := t.TempDir()
	for _, c := range []struct{ in, part string }{
		{`{"packages": [{"type": "gomod"}], "flags": ["cgo-disable"]}`, ""},
		{`{"packages": [{"type": "gomod"}], "flag": ["cgo-disable"]}`, "unexpected key flag"},
		{`{"packages": [{"type": "gomod"}], "flags": "cgo-disable"}`, "flags must be a list"},
		{`{"type": "rpm", "include_summary_in_sbom": true, "options": {"dnf": {"baseos": {"gpgcheck": 0}}}}`, ""},
		{`{"type": "rpm", "include_summary_in_sbom": "maybe"}`, "include_summary_in_sbom must be a boolean"},
		{`{"type": "rpm", "options": "dnf"}`, "options must be an object"},
		{`{"type": "rpm", "options": {"dnf": ["baseos"]}}`, "options.dnf must be an object"},
		{`{"type": "rpm", "options": {"yum": {"baseos": {"gpgcheck": 0}}}}`, "options: unexpected key yum"},
	} {
		_, err := ParseInput(c.in, src)
		if c.part == "" {
			if err != nil {
				t.Fatalf("%s: %v", c.in, err)
			}
			continue
		}
		refusedAs(t, c.in, err, codeInvalid, c.part)
	}
}

func TestRpmRepodataRefused(t *testing.T) {
	const at = "rpm/x86_64/baseos/a.rpm"
	out := t.TempDir()
	listing(t, out, at, "https://h.example/a.rpm", smallRpm())
	if s, err := rpmRepodata(out); err != nil || len(s) != 1 {
		t.Fatalf("%v %v", s, err)
	}
	// changed after the check, and still an rpm file
	put(t, out, "deps/"+at, smallRpm()+"more")
	_, err := rpmRepodata(out)
	refusedAs(t, "rpm changed", err, codeRejected, "sha256 differs from closure.json")
	out = t.TempDir()
	listing(t, out, at, "https://h.example/a.rpm", "text")
	_, err = rpmRepodata(out)
	refusedAs(t, "text named .rpm", err, codeRejected, "not an rpm file")
}

// What env writes must be the same wherever the output is mounted, once the output directory is replaced: one crate, whose files are
// unpacked under the output, holds the output directory in one form or another.
func TestPrepareOutputDirectoryRefused(t *testing.T) {
	for _, c := range []struct {
		what, name string
		content    func(out string) string
		part       string
	}{
		{"text", "a.txt", func(out string) string { return "in " + out }, ""},
		{"compressed", "a.gz", func(out string) string { return gz(t, strings.Repeat("in "+out+"\n", 50)) }, "compressed file holding the output directory"},
		{"binary", "a.bin", func(out string) string { return out + "\x00" }, "binary file holding the output directory"},
		{"not UTF-8", "a.txt", func(out string) string { return out + "\xff" }, "binary file holding the output directory"},
		{"placeholder already there", "a.txt", func(out string) string { return out + " " + Placeholder }, "already holds " + Placeholder},
	} {
		out := t.TempDir()
		content := c.content(out)
		if strings.HasSuffix(c.name, ".gz") && strings.Contains(content, out) {
			t.Fatal("the output directory is readable in the compressed file")
		}
		listing(t, out, "cargo/x-1.0.0.crate", "https://static.crates.io/crates/x/x-1.0.0.crate", crate(t, c.name, content))
		r, err := prepare(out, t.TempDir(), &Request{}, false)
		if c.part != "" {
			refusedAs(t, c.what, err, codeBase, c.part)
			continue
		}
		if err != nil {
			t.Fatal(err)
		}
		found := false
		for _, f := range r.Files {
			found = found || strings.HasSuffix(f[0], "/a.txt") && f[1] == "in "+Placeholder
		}
		if !found {
			t.Fatalf("a.txt is not a project file: %v", r.Files)
		}
	}
}

func TestPrepareRefused(t *testing.T) {
	const url = "https://h.example/a"
	run := func(out string, berry bool) error {
		_, err := prepare(out, t.TempDir(), &Request{}, berry)
		return err
	}
	out := t.TempDir()
	listing(t, out, "pip/a.whl", url, "a")
	if err := run(out, false); err != nil {
		t.Fatal(err)
	}
	// a family without build settings: the build would not find its files
	out = t.TempDir()
	listing(t, out, "composer/a.zip", url, "a")
	refusedAs(t, "family without settings", run(out, false), codeUnsupported, "env: composer")
	// the output directory itself holds the placeholder (FetchDeps refuses it earlier)
	out = filepath.Join(t.TempDir(), Placeholder)
	listing(t, out, "pip/a.whl", url, "a")
	refusedAs(t, "output named as the placeholder", run(out, false), codeBase, "variable PIP_FIND_LINKS already holds")
	// yarn's cache: the zips are the packages themselves, anything else must not depend on the output directory
	out = t.TempDir()
	listing(t, out, "yarn/cache/a.zip", url, "in "+out, "yarn/b.json", url+"b", "{}")
	if err := run(out, true); err != nil {
		t.Fatal(err)
	}
	out = t.TempDir()
	listing(t, out, "yarn/b.json", url, "in "+out)
	refusedAs(t, "yarn's cache", run(out, true), codeBase, "b.json holds the output directory")
}

func TestPrepareChangedFileRefused(t *testing.T) {
	out := t.TempDir()
	listing(t, out, "pip/a.whl", "https://h.example/a", "a")
	put(t, out, "deps/pip/a.whl", "b")
	_, err := prepare(out, t.TempDir(), &Request{}, false)
	refusedAs(t, "file changed after the fetch", err, codeRejected, "env: pip/a.whl: sha256 differs")
}

func TestInjectCopiesRefused(t *testing.T) {
	out := t.TempDir()
	listing(t, out)
	npm := []lockfiles.Package{{Type: "npm", Path: "."}}
	src := t.TempDir()
	put(t, src, "package-lock.json", `{"name": "a"}`)
	if r, err := injectCopies(out, src, npm); err != nil || len(r) != 1 {
		t.Fatalf("%v %v", r, err)
	}
	put(t, src, "package-lock.json", `{"name": "`+Placeholder+`"}`)
	_, err := injectCopies(out, src, npm)
	refusedAs(t, "placeholder in the lockfile", err, codeBase, "package-lock.json already holds "+Placeholder)
	src = t.TempDir()
	put(t, src, "package.json", `{"name": "a"}`)
	_, err = injectCopies(out, src, npm)
	refusedAs(t, "no lockfile", err, codeRejected, "inject: package-lock.json")
}

func TestGenericLayoutRefused(t *testing.T) {
	const url = "https://h.example/a"
	out := t.TempDir()
	listing(t, out, "files/0/a", url, "a")
	if err := genericLayout(out, map[string]string{url: "d/a.bin"}); err != nil {
		t.Fatal(err)
	}
	if b, err := os.ReadFile(filepath.Join(out, "deps", "generic", "d", "a.bin")); err != nil || string(b) != "a" {
		t.Fatalf("%q %v", b, err)
	}
	out = t.TempDir()
	listing(t, out, "files/0/a", url, "a")
	refusedAs(t, "artifact not fetched", genericLayout(out, map[string]string{url: "a.bin", url + "2": "b.bin"}), codeRejected, "not found in closure.json: b.bin")
	out = t.TempDir()
	listing(t, out, "files/0/a", url, "a")
	put(t, out, "deps/files/0/a", "b")
	refusedAs(t, "artifact changed", genericLayout(out, map[string]string{url: "a.bin"}), codeRejected, "sha256 differs from closure.json")
}
