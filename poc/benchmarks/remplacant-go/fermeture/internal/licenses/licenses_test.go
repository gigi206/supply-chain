package licenses

import (
	"archive/zip"
	"bytes"
	"strings"
	"testing"
)

func zipOf(t *testing.T, files map[string]string) []byte {
	t.Helper()
	var buf bytes.Buffer
	w := zip.NewWriter(&buf)
	for n, c := range files {
		f, err := w.Create(n)
		if err != nil {
			t.Fatal(err)
		}
		f.Write([]byte(c))
	}
	w.Close()
	return buf.Bytes()
}

// TestYarnZip: the license of a yarn 2+ zip is read from the package.json of the package itself (scope included), with the rules
// of an npm archive; a nested package (bundled dependency) is not taken, and a zip with two packages gives nothing.
func TestYarnZip(t *testing.T) {
	for name, c := range map[string]struct {
		files map[string]string
		want  string
	}{
		"plain":   {map[string]string{"node_modules/a/package.json": `{"license": "MIT"}`, "node_modules/a/index.js": "x"}, "MIT"},
		"scoped":  {map[string]string{"node_modules/@s/b/package.json": `{"license": {"type": "ISC"}}`}, "ISC"},
		"nested":  {map[string]string{"node_modules/a/package.json": `{"license": "MIT"}`, "node_modules/a/node_modules/c/package.json": `{"license": "GPL-3.0"}`}, "MIT"},
		"two":     {map[string]string{"node_modules/a/package.json": `{"license": "MIT"}`, "node_modules/b/package.json": `{"license": "MIT"}`}, ""},
		"no file": {map[string]string{"node_modules/a/index.js": "x"}, ""},
	} {
		got := strings.Join(Declared("yarn/cache/x-npm-1.0.0-0123456789-10c0.zip", zipOf(t, c.files)), " ")
		if got != c.want {
			t.Errorf("%s: %q, want %q", name, got, c.want)
		}
	}
	if l := Declared("yarn/cache/x.tgz", nil); l != nil {
		t.Errorf("not a zip: %v", l)
	}
}
