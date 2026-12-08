package closure

import (
	"archive/tar"
	"archive/zip"
	"bytes"
	"compress/gzip"
	"crypto/sha512"
	"encoding/hex"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"

	"closure/internal/common"
)

type tarMember struct {
	name string
	typ  byte
	body string
}

func mkTgz(t *testing.T, ms []tarMember) []byte {
	t.Helper()
	var buf bytes.Buffer
	gz := gzip.NewWriter(&buf)
	tw := tar.NewWriter(gz)
	for _, m := range ms {
		h := &tar.Header{Name: m.name, Typeflag: m.typ, Mode: 0o644, Size: int64(len(m.body))}
		if m.typ != tar.TypeReg {
			h.Size = 0
			h.Linkname = "x"
		}
		if err := tw.WriteHeader(h); err != nil {
			t.Fatal(err)
		}
		if m.typ == tar.TypeReg {
			tw.Write([]byte(m.body))
		}
	}
	tw.Close()
	gz.Close()
	return buf.Bytes()
}

type zipMember struct {
	name    string
	symlink bool
	body    string
}

func mkZip(t *testing.T, ms []zipMember) []byte {
	t.Helper()
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	for _, m := range ms {
		h := &zip.FileHeader{Name: m.name, Method: zip.Store}
		if m.symlink {
			h.SetMode(os.ModeSymlink | 0o777)
		} else if strings.HasSuffix(m.name, "/") {
			h.SetMode(os.ModeDir | 0o755)
		} else {
			h.SetMode(0o644)
		}
		w, err := zw.CreateHeader(h)
		if err != nil {
			t.Fatal(err)
		}
		w.Write([]byte(m.body))
	}
	zw.Close()
	return buf.Bytes()
}

// TestCompareArchiveZip: the comparison of DY2 (cadrage-yarn-registre.md, conception point 5) accepts the same files on both
// sides, whatever the directory entries, and refuses each case it cannot read or that differs: one witness per rule.
func TestCompareArchiveZip(t *testing.T) {
	const name = "@s/b-linux"
	tgz := []tarMember{{"package/", tar.TypeDir, ""}, {"package/package.json", tar.TypeReg, `{"name": "@s/b-linux"}`}, {"package/b.node", tar.TypeReg, "ELF"}}
	z := []zipMember{{"node_modules/", false, ""}, {"node_modules/@s/b-linux/", false, ""}, {"node_modules/@s/b-linux/package.json", false, `{"name": "@s/b-linux"}`}, {"node_modules/@s/b-linux/b.node", false, "ELF"}}
	if err := CompareArchiveZip(mkTgz(t, tgz), mkZip(t, z), name); err != nil {
		t.Fatalf("same files: %v", err)
	}
	withTar := func(ms ...tarMember) []byte { return mkTgz(t, append(append([]tarMember(nil), tgz...), ms...)) }
	withZip := func(ms ...zipMember) []byte { return mkZip(t, append(append([]zipMember(nil), z...), ms...)) }
	refused := map[string][2][]byte{
		"archive symlink":          {withTar(tarMember{"package/l", tar.TypeSymlink, ""}), mkZip(t, z)},
		"archive hard link":        {withTar(tarMember{"package/h", tar.TypeLink, ""}), mkZip(t, z)},
		"archive outside package/": {withTar(tarMember{"other/x", tar.TypeReg, "x"}), mkZip(t, z)},
		"archive dot-dot":          {withTar(tarMember{"package/../x", tar.TypeReg, "x"}), mkZip(t, z)},
		"archive twice":            {withTar(tarMember{"package/b.node", tar.TypeReg, "ELF"}), mkZip(t, z)},
		"zip symlink":              {mkTgz(t, tgz), withZip(zipMember{"node_modules/@s/b-linux/l", true, "x"})},
		"zip outside the prefix":   {mkTgz(t, tgz), withZip(zipMember{"node_modules/other/x", false, "x"})},
		"zip twice":                {mkTgz(t, tgz), withZip(zipMember{"node_modules/@s/b-linux/b.node", false, "ELF"})},
		"only in the archive":      {withTar(tarMember{"package/extra", tar.TypeReg, "x"}), mkZip(t, z)},
		"only in the zip":          {mkTgz(t, tgz), withZip(zipMember{"node_modules/@s/b-linux/extra", false, "x"})},
		"content differs":          {mkTgz(t, tgz), mkZip(t, []zipMember{z[2], {"node_modules/@s/b-linux/b.node", false, "ELF altered"}})},
		"not a gzip":               {[]byte("x"), mkZip(t, z)},
		"not a zip":                {mkTgz(t, tgz), []byte("x")},
	}
	// the rule each witness must hit (part of the refusal's text)
	rule := map[string]string{"archive symlink": "not a regular file", "archive hard link": "not a regular file",
		"archive outside package/": "outside package/", "archive dot-dot": "outside package/", "archive twice": "twice",
		"zip symlink": "not a regular file", "zip outside the prefix": "outside node_modules/@s/b-linux/", "zip twice": "twice",
		"only in the archive": "not in the zip", "only in the zip": "not in the archive", "content differs": "content differs",
		"not a gzip": "archive:", "not a zip": "zip:"}
	for n, c := range refused {
		err := CompareArchiveZip(c[0], c[1], name)
		var r *common.Refusal
		if err == nil || !errorsAs(err, &r) || !strings.Contains(r.Reason, rule[n]) {
			t.Errorf("%s: %v, refusal « %s » expected", n, err, rule[n])
		}
	}
}

func errorsAs(err error, r **common.Refusal) bool {
	x, ok := err.(*common.Refusal)
	*r = x
	return ok
}

// TestReadYarnLock: checksums by zip sha512 (the package of a patch is its base package), conditional entries without checksum
// by zip prefix (scope kept with its "@"), and every entry with conditions.
func TestReadYarnLock(t *testing.T) {
	a, p := strings.Repeat("a", 128), strings.Repeat("b", 128)
	lock := "__metadata:\n  version: 8\n  cacheKey: 10c0\n\n" +
		"\"a@npm:^1.0.0\":\n  version: 1.0.0\n  resolution: \"a@npm:1.0.0\"\n  checksum: 10c0/" + a + "\n  conditions: os=darwin\n  languageName: node\n  linkType: hard\n\n" +
		"\"a@patch:a@npm%3A^1.0.0#optional!builtin<compat/a>\":\n  version: 1.0.0\n  resolution: \"a@patch:a@npm%3A1.0.0#optional!builtin<compat/a>::version=1.0.0&hash=abc\"\n  checksum: 10c0/" + p + "\n  languageName: node\n  linkType: hard\n\n" +
		"\"@s/b-linux@npm:2.0.0\":\n  version: 2.0.0\n  resolution: \"@s/b-linux@npm:2.0.0\"\n  conditions: os=linux\n  languageName: node\n  linkType: hard\n\n" +
		"\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  languageName: unknown\n  linkType: soft\n"
	d := t.TempDir()
	os.WriteFile(filepath.Join(d, "yarn.lock"), []byte(lock), 0o644)
	l, err := readYarnLock(d)
	if err != nil {
		t.Fatal(err)
	}
	if l.sums[a] != (nameVersion{"a", "1.0.0"}) || l.sums[p] != (nameVersion{"a", "1.0.0"}) || len(l.sums) != 2 {
		t.Errorf("sums: %+v", l.sums)
	}
	if len(l.conditional) != 1 || l.conditional["@s-b-linux-npm-2.0.0-"] != (nameVersion{"@s/b-linux", "2.0.0"}) {
		t.Errorf("conditional: %+v", l.conditional)
	}
	if !l.condAll[nameVersion{"a", "1.0.0"}] || !l.condAll[nameVersion{"@s/b-linux", "2.0.0"}] || len(l.condAll) != 2 {
		t.Errorf("condAll: %+v", l.condAll)
	}
}

// TestYarnEnviron: what yarn receives (decisions and measures of 07/12/2026: YP2, YC1, « Magasin système »): the caller's PATH,
// COREPACK_* and SSL_CERT_FILE; never its YARN_*, NODE_OPTIONS, proxies nor its COREPACK_ENV_FILE; COREPACK_ENV_FILE=0 last.
func TestYarnEnviron(t *testing.T) {
	for k, v := range map[string]string{"SSL_CERT_FILE": "/ca.pem", "COREPACK_HOME": "/cp", "COREPACK_ENV_FILE": ".x", "YARN_RC_FILENAME": ".yarnrc.yml",
		"YARN_IGNORE_PATH": "0", "NODE_OPTIONS": "--require x", "HTTPS_PROXY": "http://p", "YARN_NPM_REGISTRY_SERVER": "http://r", "NODE_EXTRA_CA_CERTS": "/x"} {
		t.Setenv(k, v)
	}
	env := YarnEnviron("/h", ".closure-yarnrc-x.yml")
	got := map[string]int{}
	for _, kv := range env {
		got[kv]++
	}
	for _, want := range []string{"HOME=/h", "CI=1", "YARN_RC_FILENAME=.closure-yarnrc-x.yml", "YARN_IGNORE_PATH=1", "NODE_USE_SYSTEM_CA=1",
		"SSL_CERT_FILE=/ca.pem", "COREPACK_HOME=/cp", "COREPACK_ENV_FILE=0", "PATH=" + os.Getenv("PATH")} {
		if got[want] != 1 {
			t.Errorf("%s: %d times in %v", want, got[want], env)
		}
	}
	if env[len(env)-1] != "COREPACK_ENV_FILE=0" {
		t.Errorf("last: %s", env[len(env)-1])
	}
	for _, kv := range env {
		k, _, _ := strings.Cut(kv, "=")
		if map[string]bool{"NODE_OPTIONS": true, "HTTPS_PROXY": true, "YARN_NPM_REGISTRY_SERVER": true, "NODE_EXTRA_CA_CERTS": true}[k] ||
			kv == "COREPACK_ENV_FILE=.x" || kv == "YARN_RC_FILENAME=.yarnrc.yml" || kv == "YARN_IGNORE_PATH=0" {
			t.Errorf("passed: %s", kv)
		}
	}
}

// TestYarnSettings: closure's settings are written under YarnRcName (the project's .yarnrc.yml leaves the copy), with the
// registry given, no unsafe http host and no environment file.
func TestYarnSettings(t *testing.T) {
	d := t.TempDir()
	os.WriteFile(filepath.Join(d, ".yarnrc.yml"), []byte("nodeLinker: node-modules\n"), 0o644)
	rc, _, err := YarnGates(func() string {
		os.WriteFile(filepath.Join(d, "package.json"), []byte(`{"name": "p", "packageManager": "yarn@4.18.0"}`), 0o644)
		os.WriteFile(filepath.Join(d, "yarn.lock"), []byte("__metadata:\n  version: 8\n  cacheKey: 10c0\n"), 0o644)
		return d
	}(), false)
	if err != nil {
		t.Fatal(err)
	}
	name, err := yarnRcName()
	if err != nil {
		t.Fatal(err)
	}
	if other, _ := yarnRcName(); other == name || !regexp.MustCompile(`^\.closure-yarnrc-[0-9a-f]{32}\.yml$`).MatchString(name) {
		t.Errorf("settings names %s and %s: drawn for each run expected", name, other)
	}
	if err := yarnSettings(d, rc, "/g", "https://proxy.example.org/npm", name, ""); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(d, ".yarnrc.yml")); !os.IsNotExist(err) {
		t.Errorf(".yarnrc.yml still in the copy (%v)", err)
	}
	b, _ := os.ReadFile(filepath.Join(d, name))
	for _, want := range []string{`"nodeLinker": "node-modules"`, `"npmRegistryServer": "https://proxy.example.org/npm"`, `"unsafeHttpWhitelist": []`,
		`"injectEnvironmentFiles": []`, `"enableScripts": false`, `"checksumBehavior": "throw"`, `"globalFolder": "/g"`} {
		if !strings.Contains(string(b), want) {
			t.Errorf("%s missing in %s", want, b)
		}
	}
}

// fakeNet serves fixed bodies by URL.
type fakeNet map[string][]byte

func (n fakeNet) Get(u, _ string) ([]byte, error) {
	if b, ok := n[u]; ok {
		return b, nil
	}
	return nil, fmt.Errorf("not served: %s", u)
}
func (n fakeNet) Allowed(string) bool { return true }
func (n fakeNet) Check(string) error  { return nil }

// TestControlYarnCache: a zip of a yarn.lock checksum enters; the zip of a conditional entry enters when its archive matches
// the supplement and holds the same files; refused: an unknown zip, two zips for one conditional entry, a conditional zip
// whose archive is not the supplement's or whose files differ, a conditional entry without supplement.
func TestControlYarnCache(t *testing.T) {
	good := mkZip(t, []zipMember{{"node_modules/a/package.json", false, `{"name": "a"}`}})
	gs := sha512.Sum512(good)
	tgz := mkTgz(t, []tarMember{{"package/package.json", tar.TypeReg, `{"name": "@s/b-linux"}`}, {"package/b.node", tar.TypeReg, "ELF"}})
	cz := mkZip(t, []zipMember{{"node_modules/@s/b-linux/package.json", false, `{"name": "@s/b-linux"}`}, {"node_modules/@s/b-linux/b.node", false, "ELF"}})
	ts := sha512.Sum512(tgz)
	url := DefaultYarnRegistry + "/@s/b-linux/-/b-linux-2.0.0.tgz"
	lock := &yarnLock{sums: map[string]nameVersion{hex.EncodeToString(gs[:]): {"a", "1.0.0"}},
		conditional: map[string]nameVersion{"@s-b-linux-npm-2.0.0-": {"@s/b-linux", "2.0.0"}}}
	purl := "pkg:npm/%40s/b-linux@2.0.0"
	run := func(files map[string][]byte, sup map[string]common.Digests, net fakeNet) ([]yarnZip, error) {
		d := t.TempDir()
		for n, b := range files {
			os.WriteFile(filepath.Join(d, n), b, 0o644)
		}
		f := &Closure{Supplement: sup, Net: net}
		return f.controlYarnCache(d, lock, DefaultYarnRegistry, Options{})
	}
	sup := map[string]common.Digests{purl: {{Alg: "sha512", Hex: hex.EncodeToString(ts[:])}}}
	zs, err := run(map[string][]byte{"a-npm-1.0.0-0123456789-10c0.zip": good, "@s-b-linux-npm-2.0.0-0123456789-10c0.zip": cz}, sup, fakeNet{url: tgz})
	if err != nil || len(zs) != 2 || zs[0].proof[1] != "supplement" || zs[1].proof[1] != "yarn.lock" {
		t.Fatalf("%v %+v", err, zs)
	}
	altered := mkZip(t, []zipMember{{"node_modules/@s/b-linux/package.json", false, `{"name": "@s/b-linux"}`}, {"node_modules/@s/b-linux/b.node", false, "ELF altered"}})
	other := mkTgz(t, []tarMember{{"package/package.json", tar.TypeReg, `{}`}})
	for n, c := range map[string]struct {
		files map[string][]byte
		sup   map[string]common.Digests
		net   fakeNet
	}{
		"unknown zip":        {map[string][]byte{"x-npm-1.0.0-0123456789-10c0.zip": []byte("x")}, sup, fakeNet{url: tgz}},
		"two zips":           {map[string][]byte{"@s-b-linux-npm-2.0.0-0123456789-10c0.zip": cz, "@s-b-linux-npm-2.0.0-9876543210-10c0.zip": cz}, sup, fakeNet{url: tgz}},
		"zip altered":        {map[string][]byte{"@s-b-linux-npm-2.0.0-0123456789-10c0.zip": altered}, sup, fakeNet{url: tgz}},
		"archive not supp.":  {map[string][]byte{"@s-b-linux-npm-2.0.0-0123456789-10c0.zip": cz}, sup, fakeNet{url: other}},
		"no supplement":      {map[string][]byte{"@s-b-linux-npm-2.0.0-0123456789-10c0.zip": cz}, nil, fakeNet{url: tgz}},
		"archive not served": {map[string][]byte{"@s-b-linux-npm-2.0.0-0123456789-10c0.zip": cz}, sup, fakeNet{}},
		"not a zip":          {map[string][]byte{"notes.txt": []byte("x")}, sup, fakeNet{url: tgz}},
	} {
		if zs, err := run(c.files, c.sup, c.net); err == nil {
			t.Errorf("%s: accepted %+v", n, zs)
		}
	}
}
