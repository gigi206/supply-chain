package hermeto

import (
	"os"
	"path/filepath"
	"testing"

	"closure/internal/common"
	"closure/internal/value"
)

// The seventeen defects (cadrage-dix-sept-defauts.md), options.dnf: what the real Hermeto 0.64.0 writes, byte for byte, where closure
// accepts the request.
func TestRepoFileLikeHermeto(t *testing.T) {
	for _, c := range []struct{ what, repo, dnf, want string }{
		{"baseurl replaced in its place", "r1", `{"r1": {"baseurl": "https://x/", "enabled": 1}}`, "baseurl = file:///out/deps/rpm/x86_64/r1\nenabled = 1\ngpgcheck = 1\n"},
		{"baseurl in another case", "r1", `{"r1": {"BaseURL": "https://x/"}}`, "baseurl = file:///out/deps/rpm/x86_64/r1\ngpgcheck = 1\n"},
		{"name of an unaffiliated repository", "hermeto-a", `{"hermeto-a": {"name": "me", "gpgcheck": 0}}`,
			"name = Packages unaffiliated with an official repository\ngpgcheck = 0\nbaseurl = file:///out/deps/rpm/x86_64/hermeto-a\n"},
		{"name of another repository", "r1", `{"r1": {"name": "me"}}`, "name = me\nbaseurl = file:///out/deps/rpm/x86_64/r1\ngpgcheck = 1\n"},
		{"values", "r1", `{"r1": {"a": true, "b": 1.5, "c": "$releasever [x] = é", "d": ""}}`,
			"a = True\nb = 1.5\nc = $releasever [x] = é\nd = \nbaseurl = file:///out/deps/rpm/x86_64/r1\ngpgcheck = 1\n"},
		{"main and another repository", "r1", `{"main": {"retries": 3}, "r2": {"baseurl": "https://x/"}}`, "baseurl = file:///out/deps/rpm/x86_64/r1\ngpgcheck = 1\n"},
	} {
		d := t.TempDir()
		put(t, d, "deps/rpm/x86_64/"+c.repo+"/a.rpm", "")
		v, err := common.ReadJSON(c.dnf)
		if err != nil {
			t.Fatal(err)
		}
		if err := repoFiles(d, "/out", v.(*value.Object), quiet); err != nil {
			t.Errorf("%s: %v", c.what, err)
			continue
		}
		b, _ := os.ReadFile(filepath.Join(d, "deps/rpm/x86_64/repos.d/hermeto.repo"))
		if want := "[" + c.repo + "]\n" + c.want + "\n"; string(b) != want {
			t.Errorf("%s:\n%q written,\n%q expected", c.what, b, want)
		}
	}
}

func TestDNFOptionsRefused(t *testing.T) {
	for _, c := range []struct{ dnf, part string }{
		{`{"r1": 3}`, "options.dnf.r1 must be an object"},
		{`{"r1": null}`, "options.dnf.r1 must be an object"},
		{`{"r1": {"a": "x\nbaseurl = https://x/"}}`, "options.dnf.r1.a: unexpected value"},
		{`{"r1": {"a": "x\ry"}}`, "options.dnf.r1.a: unexpected value"},
		{`{"r1": {"a": "50%"}}`, "options.dnf.r1.a: unexpected value"},
		{`{"r1": {"a": null}}`, "options.dnf.r1.a: unexpected value"},
		{`{"r1": {"a": ["x"]}}`, "options.dnf.r1.a: unexpected value"},
		{`{"r1": {"a\nbaseurl": "https://x/"}}`, "options.dnf.r1: unexpected key"},
		{`{"r1": {"": "x"}}`, "options.dnf.r1: unexpected key"},
		{`{"r1": {"[a": "x"}}`, "options.dnf.r1: unexpected key"},
		{`{"r1": {"A": 1, "a": 2}}`, "options.dnf.r1: key a twice"},
		{`{"r1": {"mirrorlist": "https://x/"}}`, "options.dnf.r1: mirrorlist would replace the closure"},
		{`{"r1": {"MetaLink": "https://x/"}}`, "options.dnf.r1: metalink would replace the closure"},
	} {
		_, err := ParseInput(`{"type": "rpm", "options": {"dnf": `+c.dnf+`}}`, t.TempDir())
		refusedAs(t, "request, "+c.dnf, err, codeInvalid, c.part)
		d := t.TempDir()
		put(t, d, ".build-config.json", `{"options": {"rpm": {"dnf": `+c.dnf+`}}}`)
		_, err = readBuildConfig(d)
		refusedAs(t, ".build-config.json, "+c.dnf, err, codeBase, c.part)
	}
}

// A field that is there with the wrong type; absent, or null for options, it is accepted, as by Hermeto.
func TestBuildConfigTypesRefused(t *testing.T) {
	read := func(s string) error {
		d := t.TempDir()
		put(t, d, ".build-config.json", s)
		_, err := readBuildConfig(d)
		return err
	}
	for _, s := range []string{`{}`, `{"options": null}`, `{"options": {}}`, `{"options": {"rpm": {}}}`, `{"options": {"rpm": {"dnf": {"r1": {"gpgcheck": 0}}}}}`} {
		if err := read(s); err != nil {
			t.Errorf("%s: %v", s, err)
		}
	}
	for s, part := range map[string]string{
		`{"environment_variables": 3}`:     "environment_variables must be a list",
		`{"environment_variables": null}`:  "environment_variables must be a list",
		`{"project_files": {}}`:            "project_files must be a list",
		`{"options": 3}`:                   "options must be an object",
		`{"options": {"rpm": 3}}`:          "options.rpm must be an object",
		`{"options": {"rpm": {"dnf": 3}}}`: "options.rpm.dnf must be an object",
	} {
		refusedAs(t, s, read(s), codeBase, part)
	}
}
