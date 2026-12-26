package closure

import (
	"archive/tar"
	"archive/zip"
	"bytes"
	"crypto/sha1"
	"encoding/hex"
	"errors"
	"fmt"
	"hash/crc32"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/gitrepo"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// Refusals around the package managers and git, held one by one (cadrage-mutations.md, « 138 refus »). Where a tool is needed, a shell
// script stands for it: these tests hold what closure does with a tool that fails or gives something else, never what the real one does.

func put(t *testing.T, p, content string) string {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	return p
}

func link(t *testing.T, target, p string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(target, p); err != nil {
		t.Fatal(err)
	}
}

// says checks an error that is not a *common.Refusal.
func says(t *testing.T, err error, part string) {
	t.Helper()
	if err == nil || !strings.Contains(err.Error(), part) {
		t.Fatalf("error holding %q expected, got %v", part, err)
	}
}

func fetched(t *testing.T, src, typ string, o Options) *Result {
	t.Helper()
	o.Net = falsy{network.New(nil), nil}
	r, err := Fetch(src, filepath.Join(t.TempDir(), "output"), []lockfiles.Package{{Type: typ, Path: "."}}, o)
	if err != nil {
		t.Fatal(err)
	}
	return r
}

func noRefusal(t *testing.T, r *Result) {
	t.Helper()
	if len(r.F.Refusal) != 0 {
		t.Fatalf("sound package: %+v", r.F.Refusal)
	}
}

// rawZip holds one stored member, with the method and checksum given.
func rawZip(t *testing.T, name, body string, method uint16, crc uint32) string {
	t.Helper()
	var b bytes.Buffer
	w := zip.NewWriter(&b)
	m, err := w.CreateRaw(&zip.FileHeader{Name: name, Method: method, CRC32: crc, CompressedSize64: uint64(len(body)), UncompressedSize64: uint64(len(body))})
	if err != nil {
		t.Fatal(err)
	}
	m.Write([]byte(body))
	if err := w.Close(); err != nil {
		t.Fatal(err)
	}
	return b.String()
}

func TestHiddenLocksRefused(t *testing.T) {
	const lock = "[[package]]\n"
	sum := crc32.ChecksumIEEE([]byte(lock))
	d := t.TempDir()
	locks := func(name, content string) ([]string, error) { return locksIn(put(t, filepath.Join(d, name), content)) }
	tgz := func(body string) string { return string(mkTgz(t, []tarMember{{"x/Cargo.lock", tar.TypeReg, body}})) }
	for name, content := range map[string]string{"good.tar.gz": tgz(lock), "good.zip": rawZip(t, "x/Cargo.lock", lock, zip.Store, sum)} {
		if l, err := locks(name, content); err != nil || len(l) != 1 || l[0] != lock {
			t.Fatalf("%s: %q %v", name, l, err)
		}
	}
	for _, c := range [][3]string{
		{"a.tar.xz", "not xz", "a.tar.xz: "},
		{"a.tar.gz", "not gzip", "a.tar.gz: "},
		{"b.tar.gz", tgz("\xff"), "b.tar.gz: Cargo.lock not UTF-8"},
		{"a.zip", "not a zip", "a.zip: "},
		{"b.zip", rawZip(t, "x/Cargo.lock", lock, 99, sum), "b.zip: zip: unsupported compression algorithm"},
		{"c.zip", rawZip(t, "x/Cargo.lock", lock, zip.Store, sum+1), "c.zip: zip: checksum error"},
		{"d.zip", rawZip(t, "x/Cargo.lock", "\xff", zip.Store, crc32.ChecksumIEEE([]byte("\xff"))), "d.zip: Cargo.lock not UTF-8"},
	} {
		_, err := locks(c[0], c[1])
		refusal(t, err, c[2])
	}
}

func TestVendorRefused(t *testing.T) {
	const mod, ver = "example.org/x", "v1.0.0"
	b := moduleZip(t, mod, ver, "module "+mod+"\n")
	h, err := digest.H1Zip(b)
	if err != nil {
		t.Fatal(err)
	}
	run := func(content string, zips map[lockfiles.ModVer][]byte) []RefusalPurl {
		t.Helper()
		src := t.TempDir()
		put(t, filepath.Join(src, "go.mod"), "module example.org/m\n\ngo 1.21\n\nrequire "+mod+" "+ver+"\n")
		put(t, filepath.Join(src, "go.sum"), mod+" "+ver+" h1:"+h+"\n")
		put(t, filepath.Join(src, "vendor", "modules.txt"), "# "+mod+" "+ver+"\n## explicit\n"+mod+"\n")
		put(t, filepath.Join(src, "vendor", mod, "a.go"), content)
		f := NewClosure(t.TempDir(), nil, false, Settings{}, fakeNet{}, "")
		f.goZips = zips
		if _, _, err := f.GoVendor(src, []lockfiles.Package{{Type: "gomod", Path: "."}}); err != nil {
			t.Fatal(err)
		}
		return f.Refusal
	}
	zips := map[lockfiles.ModVer][]byte{{Mod: mod, Ver: ver}: b}
	if r := run("package a\n", zips); len(r) != 0 {
		t.Fatalf("sound vendor/: %+v", r)
	}
	for _, c := range []struct {
		content string
		zips    map[lockfiles.ModVer][]byte
		why     string
	}{{"package a // changed\n", zips, "vendor/ does not match the verified archive from go.sum: 1 diffs"}, {"package a\n", nil, "vendor/: archive not downloaded by go"}} {
		r := run(c.content, c.zips)
		if len(r) != 1 || r[0].Purl != "pkg:golang/"+mod+"@"+ver || !strings.HasPrefix(r[0].Reason, c.why) {
			t.Errorf("refusal %q of the module expected, got %+v", c.why, r)
		}
	}
}

// cargoProject is a package with the crate x (and y without checksum when gated); fakeCargo writes x in cargo's cache.
func cargoProject(t *testing.T, crate string, gated bool) string {
	src := t.TempDir()
	deps, more := " \"x\",\n", ""
	if gated {
		deps, more = deps+" \"y\",\n", "\n[[package]]\nname = \"y\"\nversion = \"1.0.0\"\nsource = \"registry+https://github.com/rust-lang/crates.io-index\"\n"
	}
	put(t, filepath.Join(src, "Cargo.toml"), "[package]\nname = \"p\"\nversion = \"0.1.0\"\n\n[dependencies]\nx = \"1\"\n")
	put(t, filepath.Join(src, "Cargo.lock"), "version = 4\n\n[[package]]\nname = \"p\"\nversion = \"0.1.0\"\ndependencies = [\n"+deps+"]\n\n[[package]]\nname = \"x\"\nversion = \"1.0.0\"\n"+
		"source = \"registry+https://github.com/rust-lang/crates.io-index\"\nchecksum = \""+digest.SHA256([]byte(crate))+"\"\n"+more)
	return src
}

func fakeCargo(t *testing.T, crate, end string) string {
	p := filepath.Join(t.TempDir(), "cargo")
	script(t, p, "[ \"$1\" = --version ] && { echo 'cargo 1.99.1 (5f94df478 2026-08-27)'; exit 0; }\n"+
		"/bin/mkdir -p \"$CARGO_HOME/registry/cache/r\"\nprintf '"+crate+"' > \"$CARGO_HOME/registry/cache/r/x-1.0.0.crate\"\n"+end+"\n")
	return p
}

func TestCargoCopyRefused(t *testing.T) {
	src := t.TempDir()
	put(t, filepath.Join(src, "Cargo.toml"), "")
	link(t, "Cargo.toml", filepath.Join(src, "inside"))
	if err := cargoCopy(src, filepath.Join(t.TempDir(), "c"), ""); err != nil {
		t.Fatal(err)
	}
	link(t, "../outside", filepath.Join(src, "out"))
	refusal(t, cargoCopy(src, filepath.Join(t.TempDir(), "c"), ""), "cargo: link out leads outside the package")
}

func TestCargoRunRefused(t *testing.T) {
	const crate = "crate x"
	run := func(toml, end string) (map[string][]byte, error) {
		dir := t.TempDir()
		put(t, filepath.Join(dir, "Cargo.toml"), toml)
		x := entry(t, "cargo", "x", "1.0.0", "registry", common.Opts{Hashes: sha([]byte(crate))})
		f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
		return f.runCargo(dir, dir, t.TempDir(), fakeCargo(t, crate, end), []common.Entry{x}, false, nil, Options{})
	}
	const toml = "[package]\nname = \"p\"\n"
	if r, err := run(toml, ""); err != nil || len(r) != 1 {
		t.Fatalf("%v %v", r, err)
	}
	_, err := run("[package\n", "")
	refusal(t, err, "cargo: Cargo.toml: ")
	_, err = run(toml, "echo broken; exit 1") // the cache is complete
	refusal(t, err, "cargo vendor failed (exit status 1): broken")
}

func TestRefusedCargoPackageReported(t *testing.T) {
	const crate, p = "crate x", "cargo ."
	t.Setenv("CLOSURE_CARGO", fakeCargo(t, crate, ""))
	noRefusal(t, fetched(t, cargoProject(t, crate, false), "cargo", Options{}))
	packageRefused(t, "another entry", fetched(t, cargoProject(t, crate, true), "cargo", Options{}), p, "another entry of Cargo.lock is refused")
	t.Setenv("CLOSURE_CARGO", fakeCargo(t, crate, "exit 1"))
	packageRefused(t, "failing cargo", fetched(t, cargoProject(t, crate, false), "cargo", Options{}), p, "cargo vendor failed")
	t.Setenv("CLOSURE_CARGO", "")
	t.Setenv("PATH", t.TempDir())
	packageRefused(t, "no cargo", fetched(t, cargoProject(t, crate, false), "cargo", Options{}), p, "cargo: not found in PATH")
}

func TestGemRefused(t *testing.T) {
	e := gemE("x", "1.0", "")
	if _, err := gemItemOf(e); err != nil {
		t.Fatal(err)
	}
	e.URL = common.S("https://rubygems.org/a b/downloads/x-1.0.gem")
	_, err := gemItemOf(e)
	refusal(t, err, "blank or control character in the address")
	if _, err := gemRC("https://h/", "l", "p"); err != nil {
		t.Fatal(err)
	}
	_, err = gemRC("h/", "l", "p")
	refusal(t, err, "gem: source not readable for the gemrc")
	_, err = gemRC("https://h/#x/", "", "")
	refusal(t, err, "cannot be written in the gemrc")
	// a gem that gives the admitted version, and fails
	g, r := fakeGem(t, "4.0.18", "")
	script(t, g, "echo 4.0.18; exit 1\n")
	t.Setenv("CLOSURE_GEM", g)
	t.Setenv("CLOSURE_RUBY", r)
	old := gemSystemRC
	gemSystemRC = filepath.Join(t.TempDir(), "absent")
	t.Cleanup(func() { gemSystemRC = old })
	_, _, err = FindGem(t.TempDir())
	refusal(t, err, "is not a working gem: 4.0.18")
}

// fakeGit answers what closure asks of git for one commit with an empty tree; after its answer, the command named failing exits 1.
func fakeGit(t *testing.T, head, failing string) (string, string) {
	t.Helper()
	d := t.TempDir()
	object := func(kind, c string) string { return gitrepo.ObjectName(kind, []byte(c)) }
	content := "tree " + object("tree", "") + "\nauthor x\n\nm\n"
	commit := object("commit", content)
	if head == "" {
		head = commit
	}
	put(t, filepath.Join(d, "objects"), fmt.Sprintf("%s commit %d\n%s\n%s tree 0\n\n", commit, len(content), content, object("tree", "")))
	p := filepath.Join(d, "git")
	script(t, p, "case $5 in\nrev-parse) echo "+head+";;\nrev-list) echo "+commit+";;\ncat-file) cat "+d+"/objects;;\narchive) printf tar;;\nesac\n"+
		"[ \"$5\" = \""+failing+"\" ] && { echo broken >&2; exit 1; }\nexit 0\n")
	return p, commit
}

func TestGitRefused(t *testing.T) {
	run := func(git, commit string) error {
		f := NewClosure(t.TempDir(), nil, false, Settings{}, fakeNet{}, git)
		_, err := f.git(common.Entry{Type: "composer", Name: "o/g", Source: "git", Repo: common.S("https://h.example/o/g.git"), Commit: &commit})
		if err == nil && len(f.Files) != 1 {
			t.Fatalf("written: %+v", f.Files)
		}
		return err
	}
	g, c := fakeGit(t, "", "")
	if err := run(g, c); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", filepath.Dir(g))
	refusal(t, run("git", c), "git: path not absolute: git")
	g, _ = fakeGit(t, "", "archive")
	refusal(t, run(g, c), "git archive: broken")
	g, _ = fakeGit(t, "", "fetch")
	refusal(t, run(g, c), "git fetch: broken")
	g, _ = fakeGit(t, strings.Repeat("0", 40), "")
	refusal(t, run(g, c), "git: unexpected commit for https://h.example/o/g.git")
	_, err := NewClosure(t.TempDir(), nil, false, Settings{}, fakeNet{}, g).git(common.Entry{Type: "npm", Source: "git", Commit: &c})
	refusal(t, err, "git dependency without a URL")
}

func TestRefusedGoPackageReported(t *testing.T) {
	src := t.TempDir()
	h := "h1:" + strings.Repeat("A", 43) + "="
	put(t, filepath.Join(src, "go.mod"), "module example.org/m\n\ngo 1.21\n\nrequire example.org/x v1.0.0\n")
	put(t, filepath.Join(src, "go.sum"), "example.org/x v1.0.0 "+h+"\nexample.org/x v1.0.0/go.mod "+h+"\n")
	d := t.TempDir()
	t.Setenv("PATH", d)
	packageRefused(t, "no go", fetched(t, src, "gomod", Options{}), "pkg:golang/example.org/m", "gomod: go not found in PATH")
	script(t, filepath.Join(d, "go"), "echo '403 Forbidden' >&2; exit 1\n") // 403: closure does not run go again
	packageRefused(t, "failing go", fetched(t, src, "gomod", Options{}), "pkg:golang/example.org/m", "go mod download: 403 Forbidden")
}

const mavenRepo = "https://repo.maven.apache.org/maven2/"

// fakeMaven fills the local repository from files, then runs end.
func fakeMaven(t *testing.T, files, end string) string {
	p := filepath.Join(t.TempDir(), "apache-maven-3.10.2", "bin", "mvn")
	script(t, p, "[ \"$1\" = -v ] && { echo 'Apache Maven 3.10.2 (x)'; exit 0; }\n"+
		"for a; do case $a in -Dmaven.repo.local=*) cp -r "+files+"/. \"${a#*=}\";; esac; done\n"+end+"\n")
	return p
}

func TestMavenRefused(t *testing.T) {
	h := strings.Repeat("a", 64)
	if _, err := MavenFileOf(mavenEntry(mavenRepo+"g/a/1/a-1.jar", h)); err != nil {
		t.Fatal(err)
	}
	_, err := MavenFileOf(mavenEntry(mavenRepo+"g/a/1/zzz.jar", h)) // as long as a-1
	refusal(t, err, "unreadable file name 'zzz.jar' (a timestamped SNAPSHOT is not admitted)")

	old := mavenPluginSums
	t.Cleanup(func() { mavenPluginSums = old })
	mavenPluginSums = h
	_, err = MavenPluginList()
	says(t, err, "maven-plugin.sha256: unreadable line")

	depot, jar := t.TempDir(), []byte("jar")
	link(t, put(t, filepath.Join(t.TempDir(), "x"), "jar"), filepath.Join(depot, "g/a/1/a-1.jar"))
	_, err = MavenMatch(depot, t.TempDir(), map[string]common.Entry{"g/a/1/a-1.jar": mavenEntry(mavenRepo+"g/a/1/a-1.jar", sum256(jar))})
	refusal(t, err, "'g/a/1/a-1.jar' in Maven's repository is not a regular file")

	t.Setenv("CLOSURE_MAVEN", fakeMaven(t, "/none", ""))
	jdk := t.TempDir()
	script(t, filepath.Join(jdk, "bin", "java"), "")
	t.Setenv("JAVA_HOME", jdk)
	if _, _, _, err := FindMaven(t.TempDir()); err != nil {
		t.Fatal(err)
	}
	t.Setenv("JAVA_HOME", t.TempDir())
	_, _, _, err = FindMaven(t.TempDir())
	refusal(t, err, "has no bin/java (an absolute path is required)")
	t.Setenv("JAVA_HOME", "")
	t.Setenv("PATH", t.TempDir())
	_, _, _, err = FindMaven(t.TempDir())
	refusal(t, err, "maven: java not found in PATH")
}

func TestMavenPackageRefused(t *testing.T) {
	jar, pom := []byte("jar"), []byte("<project/>")
	src := t.TempDir()
	put(t, filepath.Join(src, "lockfile.json"), `{"groupId": "p", "artifactId": "p", "version": "1", "lockFileVersion": 1,
 "pom": {"groupId": "p", "artifactId": "p", "version": "1"},
 "dependencies": [{"groupId": "g", "artifactId": "a", "version": "1", "checksumAlgorithm": "SHA-256", "checksum": "`+sum256(jar)+`",
   "resolved": "`+mavenRepo+`g/a/1/a-1.jar", "scope": "compile", "children": []}],
 "mavenPlugins": [], "mavenExtensions": [], "boms": []}`)
	files := t.TempDir()
	put(t, filepath.Join(files, "g/a/1/a-1.jar"), string(jar))
	put(t, filepath.Join(files, "g/a/1/a-1.pom"), string(pom))
	d := t.TempDir()
	put(t, filepath.Join(d, "plugins", "x.jar"), "plugin")
	old := mavenPluginSums
	t.Cleanup(func() { mavenPluginSums = old })
	mavenPluginSums = sum256([]byte("plugin")) + "  x.jar\n"
	script(t, filepath.Join(d, "jdk", "bin", "java"), "")
	t.Setenv("JAVA_HOME", filepath.Join(d, "jdk"))
	t.Setenv("CLOSURE_MAVEN", fakeMaven(t, files, ""))
	t.Setenv("CLOSURE_MAVEN_PLUGINS", filepath.Join(d, "plugins"))
	o := Options{Supplement: map[string]common.Digests{mavenRepo + "g/a/1/a-1.pom": {{Alg: "sha256", Hex: sum256(pom)}}}}
	const p = "pkg:maven/p/p@1"
	noRefusal(t, fetched(t, src, "maven", o))
	t.Chdir(d)
	t.Setenv("CLOSURE_MAVEN_PLUGINS", "plugins") // relative, and there
	packageRefused(t, "relative plugins", fetched(t, src, "maven", o), p, "maven: CLOSURE_MAVEN_PLUGINS (absolute path")
	t.Setenv("CLOSURE_MAVEN_PLUGINS", filepath.Join(d, "plugins"))
	t.Setenv("CLOSURE_MAVEN", fakeMaven(t, files, "echo '[ERROR] broken'; exit 1")) // the repository is complete
	packageRefused(t, "failing mvn", fetched(t, src, "maven", o), p, "maven: mvn failed (exit status 1): broken")
	t.Setenv("CLOSURE_MAVEN", "mvn")
	packageRefused(t, "no mvn", fetched(t, src, "maven", o), p, "maven: CLOSURE_MAVEN is not an absolute path")

	// after mvn: a file of the closure already written with another content; before mvn: a path another entry shares
	n := 0
	testMavenRunner = func(depot string, _ map[string]common.Entry) error { n++; return os.CopyFS(depot, os.DirFS(files)) }
	t.Cleanup(func() { testMavenRunner = nil })
	pk := lockfiles.Package{Type: "maven", Path: "."}
	by := map[string]common.Entry{mavenRepo + "g/a/1/a-1.jar": mavenEntry(mavenRepo+"g/a/1/a-1.jar", sum256(jar)),
		mavenRepo + "g/a/1/a-1.pom": mavenEntry(mavenRepo+"g/a/1/a-1.pom", sum256(pom))}
	f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
	if _, err := f.Write("maven/g/a/1/a-1.pom", []byte("other"), "", nil, nil); err != nil {
		t.Fatal(err)
	}
	r, err := f.mavenDownloads(src, []lockfiles.Package{pk}, by, Options{})
	if err != nil || len(r.done) != 0 || len(r.failed) != 2 {
		t.Fatalf("%+v %v", r, err)
	}
	if len(f.Refusal) != 1 || f.Refusal[0] != (RefusalPurl{p, "two contents for maven/g/a/1/a-1.pom"}) {
		t.Errorf("refusal of the package expected, got %+v", f.Refusal)
	}
	e := by[mavenRepo+"g/a/1/a-1.jar"]
	f = NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
	f.shared = map[string]string{mavenRel(e): "path shared"}
	n = 0
	_, err = f.runMaven(src, pk, t.TempDir(), "", "", "", nil, []common.Entry{e, by[mavenRepo+"g/a/1/a-1.pom"]}, Options{})
	refusal(t, err, "path shared")
	if n != 0 {
		t.Errorf("mvn ran")
	}
}

func TestFindNodeRefused(t *testing.T) {
	d := t.TempDir()
	script(t, filepath.Join(d, "bin", "node"), "")
	script(t, filepath.Join(d, "mise"), "")
	link(t, filepath.Join(d, "mise"), filepath.Join(d, "shims", "node"))
	cli := put(t, filepath.Join(d, "npm-cli.js"), "")
	find := func(dir, cli string) error {
		t.Setenv("PATH", filepath.Join(d, dir))
		t.Setenv("CLOSURE_NPM_CLI", cli)
		_, _, err := FindNode()
		return err
	}
	if err := find("bin", cli); err != nil {
		t.Fatal(err)
	}
	refusal(t, find("shims", cli), "which is not a node binary")
	t.Chdir(d)
	refusal(t, find("bin", "npm-cli.js"), "npm: CLOSURE_NPM_CLI is not an absolute path: npm-cli.js")
	refusal(t, find("bin", ""), "npm: "+filepath.Join(d, "lib/node_modules/npm/bin/npm-cli.js")+" not found")
}

func TestNpmCopyRefused(t *testing.T) {
	_, err := npmField(jsonObj(t, `{"os": 3}`), "os")
	refusal(t, err, "npm: unreadable os")
	run := func(pj, lock string) error {
		src := t.TempDir()
		put(t, filepath.Join(src, "package.json"), pj)
		put(t, filepath.Join(src, "package-lock.json"), lock)
		_, err := makeNpmCopy(src, ".", filepath.Join(t.TempDir(), "c"))
		return err
	}
	if err := run(`{}`, `{"packages": {"": {}}}`); err != nil {
		t.Fatal(err)
	}
	refusal(t, run(`[]`, `{"packages": {"": {}}}`), "npm: package.json: object expected")
	refusal(t, run(`{}`, `{"lockfileVersion": 3}`), "npm: lockfile without packages")
}

func TestGitArchiveRefused(t *testing.T) {
	bare := func(name string, typ byte) []byte {
		var b bytes.Buffer
		w := tar.NewWriter(&b)
		if err := w.WriteHeader(&tar.Header{Name: name, Typeflag: typ, Linkname: "x"}); err != nil {
			t.Fatal(err)
		}
		w.Close()
		return b.Bytes()
	}
	top := t.TempDir()
	d := filepath.Join(top, "bare")
	if err := untarBare(bare("HEAD", tar.TypeReg), d); err != nil {
		t.Fatal(err)
	}
	refusal(t, untarBare(bare("../out", tar.TypeReg), d), "npm: unexpected name in a git archive: ../out")
	if _, err := os.Lstat(filepath.Join(top, "out")); err == nil {
		t.Error("written outside the directory")
	}
	refusal(t, untarBare(bare("lien", tar.TypeSymlink), d), "npm: unexpected entry type in a git archive: lien")
	for _, failing := range []string{"", "archive"} {
		g, c := fakeGit(t, "", failing)
		f := &Closure{Git: g}
		a, err := f.npmGitArchive(bare("HEAD", tar.TypeReg), c, t.TempDir())
		a1, err1 := f.yarn1GitArchive(bare("HEAD", tar.TypeReg), c, t.TempDir())
		if failing == "" {
			if err != nil || err1 != nil || len(a) == 0 || string(a1) != "tar" {
				t.Fatalf("%q %v %q %v", a, err, a1, err1)
			}
			continue
		}
		refusal(t, err, "npm: git archive "+c+": broken")
		refusal(t, err1, "yarn 1: git archive "+c+": broken")
	}
}

// fakeNode stands for node with npm: ci puts every file of the directory given in npm's cache, then runs end.
func fakeNode(t *testing.T, node, npm, files, end string) string {
	p := filepath.Join(t.TempDir(), "node")
	script(t, p, "[ \"$1\" = --version ] && { echo "+node+"; exit 0; }\nshift\n[ \"$1\" = --version ] && { echo "+npm+"; exit 0; }\n"+
		"while [ $# -gt 0 ]; do [ \"$1\" = --cache ] && c=$2/_cacache/content-v2; shift; done\nmkdir -p \"$c\"; cp "+files+"/* \"$c\"\n"+end+"\n")
	return p
}

func TestNpmRunRefused(t *testing.T) {
	a, b := tgz(t, "a", "1.0.0", "MIT"), tgz(t, "b", "1.0.0", "MIT")
	files := t.TempDir()
	put(t, filepath.Join(files, "a"), string(a))
	put(t, filepath.Join(files, "b"), string(b))
	s1 := func(b []byte) common.Digest {
		h := sha1.Sum(b)
		return common.Digest{Alg: "sha1", Hex: hex.EncodeToString(h[:])}
	}
	one := func(source, u string, ds ...common.Digest) common.Entry {
		e := entry(t, "npm", "a", "1.0.0", source, common.Opts{URL: common.S(u), Hashes: ds})
		e.Flat = true
		return e
	}
	const u = "https://registry.npmjs.org/a/-/a-1.0.0.tgz"
	strong := sha(a)[0]
	good := one("registry", u, strong)
	run := func(src, node string, o Options, mine ...common.Entry) ([]npmFile, error) {
		g, _ := fakeGit(t, "", "")
		f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, g)
		return f.runNpm(src, lockfiles.Package{Type: "npm", Path: "."}, filepath.Join(t.TempDir(), "tmp"), node, "/npm-cli.js", mine, o)
	}
	src := project(t, a, b)
	node := fakeNode(t, "v22.22.0", "10.9.4", files, "")
	if r, err := run(src, node, Options{}, good); err != nil || len(r) != 1 || !bytes.Equal(r[0].b, a) {
		t.Fatalf("%v %v", r, err)
	}
	onProxy := one("url", "https://n.example.org/a.tgz", strong)
	if _, err := run(src, node, Options{NpmRegistry: "https://m.example.org/npm/"}, onProxy); err != nil {
		t.Fatal(err)
	}
	_, err := run(src, node, Options{NpmRegistry: "https://n.example.org/npm/"}, onProxy)
	refusal(t, err, "an address of the sources on the registry proxy's origin is refused")
	_, err = run(src, fakeNode(t, "v22.22.0", "11.0.0", files, ""), Options{}, good)
	refusal(t, err, "npm: version \"11.0.0\", only npm 10 is admitted")
	_, err = run(src, fakeNode(t, "v20.1.0", "10.9.4", files, ""), Options{}, good)
	refusal(t, err, "npm: node \"v20.1.0\", only node 22 is admitted")
	_, err = run(src, filepath.Join(t.TempDir(), "absent"), Options{}, good)
	refusal(t, err, "npm: version \"\", only npm 10 is admitted")
	_, err = run(src, fakeNode(t, "v22.22.0", "10.9.4", files, "echo broken; exit 1"), Options{}, good) // the cache is complete
	refusal(t, err, "failed (code 1): broken")
	_, err = run(src, node, Options{}, one("registry", u, strong, s1(b)))
	refusal(t, err, "npm: pkg:npm/a@1.0.0: ")
	_, err = run(src, node, Options{}, good, one("registry", u, sha([]byte("absent"))[0]))
	refusal(t, err, "npm: 1 archive(s) of the lockfile not in npm's cache after every triplet: pkg:npm/a@1.0.0")

	git := func(resolved string) string {
		src := t.TempDir()
		put(t, filepath.Join(src, "package.json"), `{}`)
		put(t, filepath.Join(src, "package-lock.json"), `{"packages": {"": {}, "node_modules/g": {"resolved": "`+resolved+`"}}}`)
		return src
	}
	_, err = run(git("git+https://h.example/o/g.git"), node, Options{}, good)
	refusal(t, err, "npm: git entry without a commit: node_modules/g")
	c := strings.Repeat("a", 40)
	_, err = run(git("git+https://h.example/o/g.git#"+c), node, Options{}, good)
	refusal(t, err, "npm: node_modules/g: archive of the git entry missing (git/o-g-"+c+".git.tar)")
}

func TestRefusedNpmPackageReported(t *testing.T) {
	const p = "pkg:npm/p@1.0.0"
	a, b := tgz(t, "a", "1.0.0", "MIT"), tgz(t, "b", "1.0.0", "MIT")
	const ua, ub = "https://registry.npmjs.org/a/-/a-1.0.0.tgz", "https://registry.npmjs.org/b/-/b-1.0.0.tgz"
	src := project(t, a, b)
	fakeNpm(t, map[string][]byte{ua: a, ub: b})
	noRefusal(t, fetched(t, src, "npm", Options{}))
	// by hand: a name shared by two archives, then a file of the closure already written with another content
	by := map[string]common.Entry{}
	for n, x := range map[string][]byte{"a": a, "b": b} {
		e := entry(t, "npm", n, "1.0.0", "registry", common.Opts{URL: common.S("https://registry.npmjs.org/" + n + "/-/" + n + "-1.0.0.tgz"), Hashes: sums(x)[1:]})
		e.Flat = true
		by[npmKey(e)] = e
	}
	run := func(prepare func(*Closure)) {
		t.Helper()
		f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
		prepare(f)
		r, err := f.npmDownloads(src, []lockfiles.Package{{Type: "npm", Path: "."}}, by, Options{})
		if err != nil || len(r.failed) != 2 {
			t.Fatalf("%+v %v", r, err)
		}
		if len(f.Refusal) != 1 || f.Refusal[0].Purl != p {
			t.Errorf("refusal of the package expected, got %+v", f.Refusal)
		}
	}
	run(func(f *Closure) { f.collisions = map[string]string{"npm/b-1.0.0.tgz": "shared"} })
	run(func(f *Closure) {
		if _, err := f.Write("npm/a-1.0.0.tgz", []byte("other"), "", nil, nil); err != nil {
			t.Fatal(err)
		}
	})
	testNpmRunner = nil
	t.Setenv("PATH", t.TempDir())
	packageRefused(t, "no node", fetched(t, src, "npm", Options{}), p, "npm: node not found in PATH")
	lock, _ := os.ReadFile(filepath.Join(src, "package-lock.json"))
	put(t, filepath.Join(src, "package-lock.json"), strings.Replace(string(lock), `"integrity":"`+sri(b)+`",`, "", 1))
	packageRefused(t, "entry without digest", fetched(t, src, "npm", Options{}), p, "another entry of the package-lock is refused")
}

func TestPipRefused(t *testing.T) {
	if _, err := pipTags("x-1.0-py3-none-any.whl"); err != nil {
		t.Fatal(err)
	}
	_, err := pipTags("x-1.0-py3-none-a..b.whl") // an empty platform
	refusal(t, err, "pip: unreadable wheel name 'x-1.0-py3-none-a..b.whl'")
	const u = "https://h.example/x-1.0-py3-none-any.whl"
	f := NewClosure(t.TempDir(), nil, true, Settings{}, pipNet{}, "")
	f.pip = nil
	_, err = f.pipWheel(entry(t, "pypi", "x", "1.0", "registry", common.Opts{URL: common.S(u), Hashes: sha([]byte("x"))}), u)
	says(t, err, "pip: no pip state")
}

func TestPnpmWorkspaceRefused(t *testing.T) {
	d := t.TempDir()
	for _, c := range [][2]string{
		{"# a\n\t\n", "pnpm: pnpm-workspace.yaml: line 2: tab"},
		{"packages: a\n", "packages is not a list"},
		{"a:b: 1\n", "the top-level keys read as text differ from the document's"},
	} {
		_, err := pnpmWorkspace(put(t, filepath.Join(d, "in"), c[0]), filepath.Join(d, "out"))
		refusal(t, err, c[1])
	}
}

func TestPnpmStoreRefused(t *testing.T) {
	run := func(edit func(store string, want map[string]bool) map[string]bool) error {
		s, want := makeStore(t)
		_, err := pnpmStoreCheck(s, edit(s, want))
		return err
	}
	db := func(old, new string) func(string) {
		return func(s string) {
			p := filepath.Join(s, "v11", "index.db")
			b, err := os.ReadFile(p)
			if err != nil || !bytes.Contains(b, []byte(old)) {
				t.Fatalf("%q not in index.db: %v", old, err)
			}
			put(t, p, strings.ReplaceAll(string(b), old, new))
		}
	}
	refusal(t, run(func(s string, w map[string]bool) map[string]bool {
		os.RemoveAll(filepath.Join(s, "v11", "files"))
		return w
	}), "pnpm store: open ")
	refusal(t, run(func(s string, w map[string]bool) map[string]bool {
		os.Mkdir(filepath.Join(s, "v11", "files", "zz"), 0o755)
		return w
	}),
		"pnpm store: unexpected v11/files/zz")
	refusal(t, run(func(s string, w map[string]bool) map[string]bool { // a link to the right content
		ms, _ := filepath.Glob(filepath.Join(s, "v11", "files", "*", "*"))
		out := filepath.Join(t.TempDir(), "x")
		if err := os.Rename(ms[0], out); err != nil {
			t.Fatal(err)
		}
		link(t, out, ms[0])
		return w
	}), "pnpm store: unexpected v11/files/")
	refusal(t, run(func(s string, w map[string]bool) map[string]bool {
		p, out := filepath.Join(s, "v11", "index.db"), filepath.Join(t.TempDir(), "x")
		if err := os.Rename(p, out); err != nil {
			t.Fatal(err)
		}
		link(t, out, p)
		return w
	}), "v11/index.db is not a regular file")
	refusal(t, run(func(s string, w map[string]bool) map[string]bool {
		put(t, filepath.Join(s, "v11", "index.db"), "text")
		return w
	}),
		"pnpm store: index.db: ")
	refusal(t, run(func(s string, w map[string]bool) map[string]bool { db("package_index", "package_other")(s); return nil }), "pnpm store: index.db: ")
	refusal(t, run(func(s string, w map[string]bool) map[string]bool { // keys without a tab, all of them expected
		db("==\t", "== ")(s)
		b, _ := os.ReadFile(filepath.Join("..", "sqlite", "testdata", "index.keys"))
		keys := map[string]bool{}
		for _, l := range strings.Split(strings.TrimSpace(string(b)), "\n") {
			keys[strings.Replace(l, `\t`, " ", 1)] = true
		}
		return keys
	}), "pnpm store: index.db: unexpected key ")
}

// fakePnpm runs body for an install.
func fakePnpm(t *testing.T, body string) string {
	p := filepath.Join(t.TempDir(), "pnpm")
	script(t, p, "[ \"$1\" = --version ] && { echo 12.26.0; exit 0; }\n"+body+"\nexit 0\n")
	return p
}

func pnpmProject(t *testing.T, resolution string) string {
	src := t.TempDir()
	put(t, filepath.Join(src, "package.json"), `{"name": "p", "version": "1.0.0", "dependencies": {"a": "1.0.0"}}`)
	put(t, filepath.Join(src, "pnpm-lock.yaml"), "lockfileVersion: '9.0'\n\nsettings:\n  autoInstallPeers: true\n  excludeLinksFromLockfile: false\n\nimporters:\n\n  .:\n    dependencies:\n"+
		"      a:\n        specifier: 1.0.0\n        version: 1.0.0\n\npackages:\n\n  a@1.0.0:\n    resolution: {"+resolution+"}\n\nsnapshots:\n\n  a@1.0.0: {}\n")
	return src
}

func TestPnpmRunRefused(t *testing.T) {
	t.Setenv("CLOSURE_PNPM", fakePnpm(t, ""))
	if _, _, err := FindPnpm(filepath.Join(t.TempDir(), "s")); err != nil {
		t.Fatal(err)
	}
	other := filepath.Join(t.TempDir(), "pnpm")
	script(t, other, "echo 'another tool'\n")
	t.Setenv("CLOSURE_PNPM", other)
	_, _, err := FindPnpm(filepath.Join(t.TempDir(), "s"))
	refusal(t, err, "is not the real pnpm: another tool")

	run := func(body string) error {
		f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
		_, err := f.runPnpm(&pnpmPkg{dir: pnpmProject(t, "integrity: "+sri([]byte("a")))}, t.TempDir(), fakePnpm(t, body), t.TempDir(), Options{})
		return err
	}
	if err := run(""); err != nil {
		t.Fatal(err)
	}
	refusal(t, run("echo broken; exit 1"), "pnpm install failed (exit status 1): broken")
}

func TestRefusedPnpmPackageReported(t *testing.T) {
	const p = "pkg:npm/p@1.0.0"
	src := pnpmProject(t, "integrity: "+sri([]byte("a")))
	t.Setenv("CLOSURE_PNPM", fakePnpm(t, "echo broken; exit 1"))
	packageRefused(t, "failing pnpm", fetched(t, src, "pnpm", Options{}), p, "pnpm install failed")
	t.Setenv("CLOSURE_PNPM", fakePnpm(t, "")) // nothing in the store
	packageRefused(t, "empty store", fetched(t, src, "pnpm", Options{}), p, "pnpm store: ")
	t.Setenv("CLOSURE_PNPM", "")
	t.Setenv("PATH", t.TempDir())
	packageRefused(t, "no pnpm", fetched(t, src, "pnpm", Options{}), p, "pnpm: not found in PATH")
	packageRefused(t, "remote tarball", fetched(t, pnpmProject(t, "tarball: https://h.example/a.tgz"), "pnpm", Options{}), p, "another entry of the pnpm-lock.yaml is refused")
}

const yarnLockHead = "__metadata:\n  version: 8\n  cacheKey: 10c0\n"

func gate(t *testing.T, err error, unsupported bool, part string) {
	t.Helper()
	var g *YarnGateError
	if !errors.As(err, &g) || g.Unsupported != unsupported || !strings.Contains(g.Msg, part) {
		t.Fatalf("gate refusal (unsupported: %v) holding %q expected, got %v", unsupported, part, err)
	}
}

func TestYarnGatesRefused(t *testing.T) {
	const pj = `{"name": "p", "packageManager": "yarn@4.18.0"}`
	run := func(pj, rc, lock string) error {
		d := t.TempDir()
		put(t, filepath.Join(d, "package.json"), pj)
		put(t, filepath.Join(d, "yarn.lock"), lock)
		if rc != "" {
			put(t, filepath.Join(d, ".yarnrc.yml"), rc)
		}
		_, _, err := YarnGates(d, false)
		return err
	}
	block := func(resolution, more string) string {
		return yarnLockHead + "\n\"a@npm:1.0.0\":\n  version: 1.0.0\n  resolution: \"" + resolution + "\"\n" + more
	}
	if err := run(pj, "nodeLinker: node-modules\n", block("a@npm:1.0.0", "")); err != nil {
		t.Fatal(err)
	}
	gate(t, run("[]", "", yarnLockHead), false, "yarn: package.json: object expected")
	gate(t, run(pj, "nodeLinker: [\n", yarnLockHead), false, "yarn: .yarnrc.yml: ")
	gate(t, run(pj, "- a\n", yarnLockHead), false, "yarn: .yarnrc.yml: mapping expected")
	gate(t, run(pj, "", "# nothing\n"), false, "yarn: yarn.lock: Yarn 2+ document expected")
	gate(t, run(pj, "", block("a@patch:b@npm%3A1.0.0#optional!builtin<compat/a>::version=1.0.0&hash=abc", "")), true, "patch of another package or version")
	gate(t, run(pj, "", block("a@npm:1.0.0", "  checksum: 10c0/abc\n")), false, "yarn: a@npm:1.0.0: unreadable checksum")
	d := t.TempDir()
	put(t, filepath.Join(d, "package.json"), "[]")
	gate(t, StripScripts(d), false, "yarn: package.json: object expected")
	d = t.TempDir()
	link(t, "x", filepath.Join(d, "lien"))
	gate(t, yarnCopy(d, filepath.Join(t.TempDir(), "c")), true, "yarn: lien: symbolic links in the package are not copied")
}

// fakeYarn answers version, and runs body with $g the global folder of closure's settings.
func fakeYarn(t *testing.T, version, body string) {
	d := t.TempDir()
	script(t, filepath.Join(d, "yarn"), "[ \"$1\" = --version ] && { echo "+version+"; exit 0; }\ng=$(sed -n 's/.*\"globalFolder\": \"\\(.*\\)\".*/\\1/p' \"$YARN_RC_FILENAME\")\n"+body+"\n")
	t.Setenv("PATH", d+":/usr/bin:/bin")
}

func TestYarnRunRefused(t *testing.T) {
	src := t.TempDir()
	put(t, filepath.Join(src, "package.json"), `{"name": "p", "packageManager": "yarn@4.18.0"}`)
	put(t, filepath.Join(src, "yarn.lock"), yarnLockHead+"\n\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  languageName: unknown\n  linkType: soft\n")
	run := func(version, body string) error {
		fakeYarn(t, version, body)
		f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
		_, err := f.runYarn(src, t.TempDir(), nil, Options{})
		return err
	}
	const cache = "mkdir -p \"$g/cache\"\n"
	if err := run("4.18.0", cache); err != nil {
		t.Fatal(err)
	}
	says(t, run("4.0.0", cache), "yarn: version \"4.0.0\", packageManager pins 4.18.0")
	says(t, run("4.18.0", cache+"echo broken; exit 1"), "yarn install failed (exit status 1): broken")
	says(t, run("4.18.0", ""), "yarn: cache: open ")
	fakeYarn(t, "4.18.0", cache)
	noRefusal(t, fetched(t, src, "yarn", Options{}))
	fakeYarn(t, "4.18.0", "exit 1")
	packageRefused(t, "failing yarn", fetched(t, src, "yarn", Options{}), "pkg:npm/p", "yarn install failed")
}

func TestYarnArchiveRefused(t *testing.T) {
	b := []byte("x")
	if ok, err := verifySupplement(b, sha(b)); !ok || err != nil {
		t.Fatal(ok, err)
	}
	_, err := verifySupplement(b, sums(b)[:1])
	refusal(t, err, "the supplement has no sha512 nor sha256")
	const name, body = "node_modules/a/x", "x"
	sum := crc32.ChecksumIEEE([]byte(body))
	good := mkTgz(t, []tarMember{{"package/x", tar.TypeReg, body}})
	compare := func(tgz []byte, method uint16, crc uint32) error {
		return CompareArchiveZip(tgz, []byte(rawZip(t, name, body, method, crc)), "a")
	}
	if err := compare(good, zip.Store, sum); err != nil {
		t.Fatal(err)
	}
	notTar, err := gzipNoName(bytes.Repeat([]byte("x"), 1024))
	if err != nil {
		t.Fatal(err)
	}
	refusal(t, compare(notTar, zip.Store, sum), "archive: archive/tar: invalid tar header")
	refusal(t, compare(good, 99, sum), "zip: zip: unsupported compression algorithm")
	refusal(t, compare(good, zip.Store, sum+1), "zip: zip: checksum error")
}

func TestYarn1ToolsRefused(t *testing.T) {
	_, err := Yarn1MirrorName("https://h.example/%zz", false)
	refusal(t, err, "yarn 1: unreadable address 'https://h.example/%zz'")
	d := t.TempDir()
	node, c := filepath.Join(d, "bin", "node"), put(t, filepath.Join(d, "corepack.js"), "")
	find := func(c string) error {
		t.Setenv("CLOSURE_COREPACK", c)
		_, err := FindCorepack(node)
		return err
	}
	if err := find(c); err != nil {
		t.Fatal(err)
	}
	t.Chdir(d)
	refusal(t, find("corepack.js"), "yarn 1: CLOSURE_COREPACK is not an absolute path: corepack.js")
	refusal(t, find(""), "yarn 1: "+filepath.Join(d, "lib/node_modules/corepack/dist/corepack.js")+" not found")
}

func TestYarn1RunRefused(t *testing.T) {
	const u = "https://registry.yarnpkg.com/a/-/a-1.0.0.tgz"
	a := tgz(t, "a", "1.0.0", "MIT")
	src := t.TempDir()
	put(t, filepath.Join(src, "package.json"), `{"name": "p", "version": "1.0.0", "dependencies": {"a": "1.0.0"}}`)
	put(t, filepath.Join(src, "yarn.lock"), "# yarn lockfile v1\n\n\na@1.0.0:\n  version \"1.0.0\"\n  resolved \""+u+"\"\n  integrity "+sri(a)+"\n")
	archive := put(t, filepath.Join(t.TempDir(), "a"), string(a))
	x := entry(t, "npm", "a", "1.0.0", "registry", common.Opts{URL: common.S(u), Hashes: sums(a)[1:]})
	x.Yarn1 = true
	run := func(node string, gits ...common.Entry) error {
		g, _ := fakeGit(t, "", "")
		f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, g)
		r, err := f.runYarn1(src, lockfiles.Package{Type: "yarn", Path: "."}, t.TempDir(), node, "/corepack.js", []common.Entry{x}, gits, Options{})
		if err == nil && !bytes.Equal(r["a-1.0.0.tgz"].b, a) {
			t.Fatalf("%v", r)
		}
		return err
	}
	fake := func(version, end string) string {
		p := filepath.Join(t.TempDir(), "node")
		script(t, p, "[ \"$3\" = --version ] && { echo "+version+"; exit 0; }\n/bin/cp "+archive+" \"$YARN_YARN_OFFLINE_MIRROR/a-1.0.0.tgz\"\n"+end+"\n")
		return p
	}
	if err := run(fake(Yarn1Version, "")); err != nil {
		t.Fatal(err)
	}
	refusal(t, run(fake("1.0.0", "")), "yarn 1: corepack gave version '1.0.0', 1.22.22 expected")
	refusal(t, run(fake(Yarn1Version, "echo broken; exit 1")), "yarn 1: yarn install failed (exit status 1): broken") // the mirror is complete
	refusal(t, run(fake(Yarn1Version, "echo >> yarn.lock")), "yarn 1: yarn changed the yarn.lock of its copy")
	refusal(t, run(fake(Yarn1Version, "/bin/ln -sf "+archive+" \"$YARN_YARN_OFFLINE_MIRROR/a-1.0.0.tgz\"")), "yarn 1: 'a-1.0.0.tgz' in yarn's mirror is not a regular file")
	c := strings.Repeat("a", 40)
	refusal(t, run(fake(Yarn1Version, ""), common.Entry{Type: "npm", Name: "g", Source: "git", Repo: common.S("https://h.example/o/g.git"), Commit: &c}),
		"archive of the git entry missing (git/o-g-"+c+".git.tar)")

	// the package itself is reported
	const p = "pkg:npm/p@1.0.0"
	testYarn1Runner = func(mirror string, _ []common.Entry) error {
		return os.WriteFile(filepath.Join(mirror, "a-1.0.0.tgz"), a, 0o644)
	}
	t.Cleanup(func() { testYarn1Runner = nil })
	noRefusal(t, fetched(t, src, "yarn", Options{}))
	f := NewClosure(filepath.Join(t.TempDir(), "o"), nil, false, Settings{}, fakeNet{}, "")
	if _, err := f.Write("npm/a/-/a-1.0.0.tgz", []byte("other"), "", nil, nil); err != nil {
		t.Fatal(err)
	}
	if _, err := f.yarn1Downloads(src, []lockfiles.Package{{Type: "yarn", Path: "."}}, map[string]common.Entry{npmKey(x): x}, Options{}); err != nil {
		t.Fatal(err)
	}
	if len(f.Refusal) != 1 || f.Refusal[0] != (RefusalPurl{p, "two contents for npm/a/-/a-1.0.0.tgz"}) {
		t.Errorf("refusal of the package expected, got %+v", f.Refusal)
	}
	testYarn1Runner = nil
	t.Setenv("PATH", t.TempDir())
	packageRefused(t, "no node", fetched(t, src, "yarn", Options{}), p, "npm: node not found in PATH")
	lock, _ := os.ReadFile(filepath.Join(src, "yarn.lock"))
	put(t, filepath.Join(src, "yarn.lock"), strings.Replace(string(lock), "  integrity "+sri(a)+"\n", "", 1))
	packageRefused(t, "entry without digest", fetched(t, src, "yarn", Options{}), p, "another entry of the yarn.lock is refused")
}
