package closure

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/sha512"
	"encoding/base64"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"closure/internal/common"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// falsy is a fake network: addresses are served from a table; everything else is refused like a 404.
type falsy struct {
	network.Downloader
	files map[string][]byte
}

func (f falsy) Get(u, accept string) ([]byte, error) {
	if err := f.Check(u); err != nil {
		return nil, err
	}
	if b, ok := f.files[u]; ok {
		return b, nil
	}
	r := common.Refuse("%s: 404", u)
	r.Code = 404
	return nil, r
}

func tgz(t *testing.T, name, version, license string) []byte {
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	w := tar.NewWriter(z)
	pj := []byte(`{"name": "` + name + `", "version": "` + version + `", "license": "` + license + `"}`)
	w.WriteHeader(&tar.Header{Name: "package/package.json", Mode: 0o644, Size: int64(len(pj)), Typeflag: tar.TypeReg})
	w.Write(pj)
	w.Close()
	z.Close()
	return b.Bytes()
}

func sri(b []byte) string {
	s := sha512.Sum512(b)
	return "sha512-" + base64.StdEncoding.EncodeToString(s[:])
}

func project(t *testing.T, a, b []byte) string {
	src := t.TempDir()
	os.WriteFile(filepath.Join(src, "package.json"), []byte(`{"name": "p", "version": "1.0.0", "dependencies": {"a": "1.0.0"}, "devDependencies": {"b": "1.0.0"}}`), 0o644)
	lock := map[string]any{"name": "p", "version": "1.0.0", "lockfileVersion": 3, "packages": map[string]any{
		"":               map[string]any{"name": "p", "version": "1.0.0", "dependencies": map[string]any{"a": "1.0.0"}, "devDependencies": map[string]any{"b": "1.0.0"}},
		"node_modules/a": map[string]any{"version": "1.0.0", "resolved": "https://registry.npmjs.org/a/-/a-1.0.0.tgz", "integrity": sri(a)},
		"node_modules/b": map[string]any{"version": "1.0.0", "resolved": "https://registry.npmjs.org/b/-/b-1.0.0.tgz", "integrity": sri(b), "dev": true},
	}}
	j, _ := json.Marshal(lock)
	os.WriteFile(filepath.Join(src, "package-lock.json"), j, 0o644)
	return src
}

func TestFetchNpmCleanAndTampered(t *testing.T) {
	a, b := tgz(t, "a", "1.0.0", "MIT"), tgz(t, "b", "1.0.0", "Apache-2.0")
	src := project(t, a, b)
	tampered := append([]byte(nil), b...)
	tampered[len(tampered)/2] ^= 1
	net := falsy{network.New(nil), map[string][]byte{
		"https://registry.npmjs.org/a/-/a-1.0.0.tgz": a,
		"https://registry.npmjs.org/b/-/b-1.0.0.tgz": tampered,
	}}
	output := filepath.Join(t.TempDir(), "output")
	r, err := Fetch(src, output, []lockfiles.Package{{Type: "npm", Path: "."}}, Options{Net: net, Date: time.Unix(0, 0)})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(output, "deps", "npm", "a-1.0.0.tgz")); err != nil {
		t.Fatalf("sound archive not written: %v", err)
	}
	if _, err := os.Stat(filepath.Join(output, "deps", "npm", "b-1.0.0.tgz")); err == nil {
		t.Fatal("tampered archive written")
	}
	if len(r.F.Refusal) != 1 || !strings.Contains(r.F.Refusal[0].Reason, "sha512 digest mismatch") {
		t.Fatalf("refusal expected on b: %+v", r.F.Refusal)
	}
	bom, _ := os.ReadFile(filepath.Join(output, "bom.json"))
	for _, x := range []string{`"supply-chain:closure-complete",
    "value": "no"`, `"scope": "required"`, `"expression": "MIT"`, `"supply-chain:not-closed"`} {
		if !strings.Contains(string(bom), strings.ReplaceAll(x, "\n    ", "\n   ")) && !strings.Contains(string(bom), x) {
			t.Errorf("bom.json without %s", x)
		}
	}
	spdx, _ := os.ReadFile(filepath.Join(output, "bom.spdx.json"))
	if !strings.Contains(string(spdx), "RUNTIME_DEPENDENCY_OF") || !strings.Contains(string(spdx), `"created": "1970-01-01T00:00:00Z"`) {
		t.Errorf("SPDX without a typed edge or without the given date")
	}
}

func TestNonEmptyOutputRefused(t *testing.T) {
	src := project(t, []byte("a"), []byte("b"))
	output := t.TempDir()
	os.WriteFile(filepath.Join(output, "x"), nil, 0o644)
	if _, err := Fetch(src, output, []lockfiles.Package{{Type: "npm", Path: "."}}, Options{Net: falsy{network.New(nil), nil}}); err == nil {
		t.Fatal("non-empty output accepted")
	}
}

// Entries of source "file" (cadrage-chemins-file.md, F3 and F4): plain relative path, then confined to the source root.
func TestReadFileEntries(t *testing.T) {
	npmCase := func(t *testing.T, resolved string) error {
		src := t.TempDir()
		sub := filepath.Join(src, "sub")
		os.MkdirAll(sub, 0o755)
		os.Symlink("/etc", filepath.Join(sub, "lien"))
		dep := map[string]any{"x": resolved}
		pj, _ := json.Marshal(map[string]any{"name": "t", "version": "1.0.0", "dependencies": dep})
		os.WriteFile(filepath.Join(sub, "package.json"), pj, 0o644)
		lk, _ := json.Marshal(map[string]any{"name": "t", "version": "1.0.0", "lockfileVersion": 3, "requires": true,
			"packages": map[string]any{"": map[string]any{"name": "t", "version": "1.0.0", "dependencies": dep},
				"node_modules/x": map[string]any{"version": "1.0.0", "resolved": resolved,
					"integrity": "sha512-" + strings.Repeat("A", 86) + "=="}}})
		os.WriteFile(filepath.Join(sub, "package-lock.json"), lk, 0o644)
		_, err := Read(src, []lockfiles.Package{{Type: "npm", Path: "sub"}})
		return err
	}
	for _, r := range []string{"file:x-1.0.0.tgz", "file:../voisin/x-1.0.0.tgz", "file:./x-1.0.0.tgz"} {
		if err := npmCase(t, r); err != nil {
			t.Errorf("%s refused: %v", r, err)
		}
	}
	for _, r := range []string{"file:../../hors/x.tgz", "file:///etc/passwd", "file://hote/x.tgz", "./../../x.tgz", "file:~/x.tgz",
		"file:%2e%2e/x.tgz", "file:..%2fx.tgz", `file:..\x.tgz`, "file:lien/passwd", "file:a//x.tgz", "file:"} {
		if err := npmCase(t, r); err == nil {
			t.Errorf("%s accepted", r)
		} else if !strings.Contains(err.Error(), "outside the sources") && !strings.Contains(err.Error(), "plain relative form") {
			t.Errorf("%s refused for another reason: %v", r, err)
		} else {
			t.Logf("%s: %v", r, err)
		}
	}
	// uv: a path source outside the root
	src := t.TempDir()
	os.MkdirAll(filepath.Join(src, "p"), 0o755)
	os.WriteFile(filepath.Join(src, "p", "uv.lock"), []byte("version = 1\n\n[[package]]\nname = \"a\"\nversion = \"1.0\"\n"+
		"source = { path = \"../../hors/a-1.0.tar.gz\" }\nsdist = { hash = \"sha256:"+strings.Repeat("0", 64)+"\" }\n"), 0o644)
	if _, err := Read(src, []lockfiles.Package{{Type: "uv", Path: "p"}}); err == nil || !strings.Contains(err.Error(), "outside the sources") {
		t.Errorf("uv path outside the root: %v", err)
	}
	// poetry (no corpus lockfile carries a file source): admitted in the root, refused outside
	for url, admitted := range map[string]bool{"dist/a-1.0.tar.gz": true, "../../hors/a-1.0.tar.gz": false, "/etc/passwd": false} {
		src := t.TempDir()
		os.MkdirAll(filepath.Join(src, "p"), 0o755)
		os.WriteFile(filepath.Join(src, "p", "poetry.lock"), []byte("[[package]]\nname = \"a\"\nversion = \"1.0\"\n"+
			"files = []\n\n[package.source]\ntype = \"file\"\nurl = \""+url+"\"\n\n[metadata]\nlock-version = \"2.0\"\n"), 0o644)
		_, err := Read(src, []lockfiles.Package{{Type: "poetry", Path: "p"}})
		if admitted && err != nil {
			t.Errorf("poetry %s refused: %v", url, err)
		}
		if !admitted && (err == nil || !(strings.Contains(err.Error(), "outside the sources") || strings.Contains(err.Error(), "plain relative form"))) {
			t.Errorf("poetry %s: %v", url, err)
		}
	}
}
