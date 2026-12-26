package closure

import (
	"archive/tar"
	"fmt"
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

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): each case is sound but for the flaw under test, so
// that closure would accept it without the refusal. "text only": another refusal would stop it too, the test holds the reason.

// vendor/ of a Go module: the archive of go.sum, or a local replacement inside the sources.
func TestModuleContentRefusals(t *testing.T) {
	const mod, ver = "example.org/x", "v1.0.0"
	k := lockfiles.ModVer{Mod: mod, Ver: ver}
	b := moduleZip(t, mod, ver, "module "+mod+"\n")
	h, err := digest.H1Zip(b)
	if err != nil {
		t.Fatal(err)
	}
	top := t.TempDir()
	src := filepath.Join(top, "src")
	for _, d := range []string{filepath.Join(src, "app"), filepath.Join(src, "lib"), filepath.Join(top, "out")} {
		if err := os.MkdirAll(d, 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(d, "a.go"), []byte("package a\n"), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	f := &Closure{goZips: map[lockfiles.ModVer][]byte{k: b}}
	content := func(m vendorMod, z map[lockfiles.ModVer]string) (map[string]archiveFile, error) {
		return f.moduleContent(m, filepath.Join(src, "app"), src, z)
	}
	m := vendorMod{pathname: mod, version: ver}
	if r, err := content(m, map[lockfiles.ModVer]string{k: h}); err != nil || len(r) != 2 {
		t.Fatalf("sound archive: %v %v", r, err)
	}
	local := vendorMod{pathname: mod, version: ver, target: "../lib"}
	if r, err := content(local, nil); err != nil || len(r) != 1 {
		t.Fatalf("replacement inside the sources: %v %v", r, err)
	}
	local.target = "../../out"
	_, err = content(local, nil)
	refusal(t, err, "local replacement outside the sources")
	_, err = content(m, map[lockfiles.ModVer]string{k: strings.Repeat("A", 43) + "="})
	refusal(t, err, "h1 digest mismatch")
	_, err = content(m, nil) // text only: the archive would not match an empty digest
	refusal(t, err, "no archive digest in go.sum")
}

// The index gives files of the version, none with a digest of requirements.txt.
func TestPypiIndexWithoutLockedDigest(t *testing.T) {
	sha := strings.Repeat("a", 64)
	mk := func(s string) common.Entry {
		e, err := common.NewEntry("pypi", "x", "1.0", "registry", common.Opts{Hashes: common.Digests{{Alg: "sha256", Hex: s}}})
		if err != nil {
			t.Fatal(err)
		}
		return e
	}
	net := fakeNet{"https://pypi.org/simple/x/": []byte(`{"files": [{"filename": "x-1.0.tar.gz", "url": "https://files.pythonhosted.org/packages/x-1.0.tar.gz", "hashes": {"sha256": "` + sha + `"}}]}`)}
	if r, err := pypiFiles([]common.Entry{mk(sha)}, false, nil, net); err != nil || len(r) != 1 || common.Val(r[0].URL) == "" {
		t.Fatalf("locked digest in the index: %v %v", r, err)
	}
	_, err := pypiFiles([]common.Entry{mk(strings.Repeat("b", 64))}, false, nil, net)
	refusal(t, err, "no file of the index has a lockfile digest")
}

// debFetch closes one package whose repository has the given indexes; sums overrides what the InRelease says of a file.
func debFetch(t *testing.T, indexes, sums map[string]string) *Result {
	t.Helper()
	const base = "https://deb.example/debian"
	deb := "deb a"
	rel := "-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA256\n\nOrigin: Debian\nSuite: stable\nVersion: 13.7\nCodename: trixie\nSHA256:\n"
	files := map[string][]byte{base + "/pool/a_1_amd64.deb": []byte(deb)}
	for _, n := range sortedKeys(indexes) {
		b := []byte(indexes[n])
		said := string(b)
		if s, ok := sums[n]; ok {
			said = s
		}
		rel += fmt.Sprintf(" %s %d %s\n", digest.SHA256([]byte(said)), len(said), n)
		files[base+"/dists/trixie/"+n] = b
	}
	rel += "-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n"
	files[base+"/dists/trixie/InRelease"] = []byte(rel)
	src := t.TempDir()
	lock := "lockfileVersion: 1\nlockfileVendor: debian\nrepositories:\n- id: main\n  url: " + base + "\n  suite: trixie\n  components: main contrib\n  architectures: amd64\n  inrelease: sha256:" +
		digest.SHA256([]byte(rel)) + "\npackages:\n- repository: main\n  name: a\n  version: '1'\n  architecture: amd64\n  filename: pool/a_1_amd64.deb\n  checksum: sha256:" +
		digest.SHA256([]byte(deb)) + fmt.Sprintf("\n  size: '%d'\n", len(deb))
	if err := os.WriteFile(filepath.Join(src, "debs.lock.yaml"), []byte(lock), 0o644); err != nil {
		t.Fatal(err)
	}
	r, err := Fetch(src, filepath.Join(t.TempDir(), "out"), []lockfiles.Package{{Type: "deb", Path: "."}}, Options{Net: falsy{network.New([]string{"deb.example"}), files}})
	if err != nil {
		t.Fatal(err)
	}
	return r
}

func TestDebIndexRefusals(t *testing.T) {
	stanza := func(sha string) string {
		return fmt.Sprintf("Package: a\nVersion: 1\nArchitecture: amd64\nFilename: pool/a_1_amd64.deb\nSize: 5\nSHA256: %s\n", sha)
	}
	good := stanza(digest.SHA256([]byte("deb a")))
	xz := func(s string) string { return string(storedXZ([]byte(s))) }
	const mainP, contribP = "main/binary-amd64/Packages", "contrib/binary-amd64/Packages"
	indexes := func(contrib string) map[string]string {
		return map[string]string{mainP: good, mainP + ".xz": xz(good), contribP: contrib, contribP + ".xz": xz(contrib)}
	}
	refusedFor := func(what, part string, r *Result) {
		t.Helper()
		for _, x := range r.F.Refusal {
			if strings.Contains(x.Reason, part) {
				return
			}
		}
		t.Errorf("%s: %q expected, got %+v", what, part, r.F.Refusal)
	}
	if r := debFetch(t, indexes(good), nil); len(r.F.Refusal) != 0 {
		t.Fatalf("the same package in two components: %+v", r.F.Refusal)
	}
	// Packages.xz is the file the InRelease lists, but not a compression of the Packages it lists
	refusedFor("Packages differs", "Packages differs from its InRelease", debFetch(t, indexes(good), map[string]string{mainP: good + "\n"}))
	// main is read first and gives another digest; contrib, read last, gives the right one
	other := indexes(good)
	other[mainP], other[mainP+".xz"] = stanza(strings.Repeat("a", 64)), xz(stanza(strings.Repeat("a", 64)))
	refusedFor("listed twice", "listed twice with different digests", debFetch(t, other, nil))
}

// One branch name of one repository, locked at two commits by two Cargo.lock.
func TestReferenceOnTwoCommits(t *testing.T) {
	const u = "https://github.com/o/r"
	c1, c2 := strings.Repeat("1", 40), strings.Repeat("2", 40)
	var done []common.Entry
	for _, c := range []string{c1, c2} {
		e, err := common.NewEntry("cargo", "r", "1.0.0", "git", common.Opts{Commit: common.S(c), Repo: common.S(u)})
		if err != nil {
			t.Fatal(err)
		}
		done = append(done, e)
	}
	mk := func(second string) string {
		src := t.TempDir()
		for d, c := range map[string]string{"a": c1, "b": second} {
			os.MkdirAll(filepath.Join(src, d), 0o755)
			os.WriteFile(filepath.Join(src, d, "Cargo.lock"), []byte("version = 3\n\n[[package]]\nname = \"r\"\nversion = \"1.0.0\"\nsource = \"git+"+u+"?branch=main#"+c+"\"\n"), 0o644)
		}
		return src
	}
	if r, err := References(mk(c1), done); err != nil || r.Len() != 1 {
		t.Fatalf("one commit: %v %v", r, err)
	}
	_, err := References(mk(c2), done)
	refusal(t, err, "points to two commits")
}

// At build time, a .git.tar whose bytes are not those closure.json records, though its objects are sound.
func TestUnpackRefusesAnotherTar(t *testing.T) {
	commit := []byte("tree 4b825dc642cb6eb9a060e54bf8d69288fbee4904\nauthor a <a@example.org> 0 +0000\ncommitter a <a@example.org> 0 +0000\n\nm\n")
	n := gitrepo.ObjectName("commit", commit)
	b := gitrepo.Tar(map[string]gitrepo.Object{n: {Kind: "commit", Content: commit}}, n)
	out, rel := t.TempDir(), "git/github.com/o/r-"+n+".git.tar"
	p := filepath.Join(out, "deps", filepath.FromSlash(rel))
	os.MkdirAll(filepath.Dir(p), 0o755)
	os.WriteFile(p, b, 0o644)
	unpack := func(sha string) error {
		os.WriteFile(filepath.Join(out, "closure.json"), []byte(`{"files": [{"path": "`+rel+`", "url": "https://github.com/o/r", "sha256": "`+sha+`"}], "references": {}}`), 0o644)
		_, err := Unpack(out, filepath.Join(t.TempDir(), "git"))
		return err
	}
	if err := unpack(digest.SHA256(b)); err != nil {
		t.Fatal(err)
	}
	refusal(t, unpack(strings.Repeat("0", 64)), "sha256 differs from closure.json")
}

// The same Maven file asked twice, with one SHA-256 then with two; mvn is played by testMavenRunner.
func TestMavenTwoDigestsForOneFile(t *testing.T) {
	jar := []byte("jar")
	const u = "https://repo.maven.apache.org/maven2/g/a/1/a-1.jar"
	called := 0
	testMavenRunner = func(depot string, want map[string]common.Entry) error {
		called++
		p := filepath.Join(depot, "g", "a", "1", "a-1.jar")
		os.MkdirAll(filepath.Dir(p), 0o755)
		return os.WriteFile(p, jar, 0o644)
	}
	t.Cleanup(func() { testMavenRunner = nil })
	run := func(first string) error {
		_, err := (&Closure{}).runMaven(t.TempDir(), lockfiles.Package{Type: "maven", Path: "."}, t.TempDir(), "", "", "", nil,
			[]common.Entry{mavenEntry(u, first), mavenEntry(u, sum256(jar))}, Options{})
		return err
	}
	if err := run(sum256(jar)); err != nil || called != 1 {
		t.Fatalf("same digest twice: %v, mvn called %d times", err, called)
	}
	refusal(t, run(strings.Repeat("0", 64)), "two SHA-256 for g/a/1/a-1.jar")
	if called != 1 {
		t.Error("mvn called despite two digests")
	}
}

// yarn 2+ by URL never reaches this function in a run (YarnGates refuses before); called alone, it refuses too.
func TestYarnURLArchiveRefused(t *testing.T) {
	_, err := (&Closure{}).yarn(common.Entry{Type: "npm", Name: "x", Source: "url", URL: common.S("https://h.example/x.tgz")})
	refusal(t, err, "the lockfile digest is that of yarn's zip")
}

// text only: without this refusal, no strong digest would be verified, which refuses too.
func TestGradleWithoutDigestRefused(t *testing.T) {
	const repo = "https://repo.maven.apache.org/maven2"
	jar := []byte("jar")
	f := NewClosure(t.TempDir(), nil, false, Settings{MavenRepos: []string{repo}}, fakeNet{repo + "/g/a/1/a-1.jar": jar}, "")
	e, err := common.NewEntry("maven", "g/a", "1", "registry", common.Opts{URL: common.S("a-1.jar")})
	if err != nil {
		t.Fatal(err)
	}
	e.Values = map[string][]string{"sha256": {sum256(jar)}}
	if _, err := f.gradle(e); err != nil {
		t.Fatalf("sound entry: %v", err)
	}
	e.Values = nil
	_, err = f.gradle(e)
	refusal(t, err, "Gradle: entry without a digest")
}

// conanNet serves a recipe of ConanCenter: export and sources are the members of its two archives, listed the ones of its manifest.
func conanNet(t *testing.T, export, sources []tarMember, listed map[string]string) (fakeNet, string) {
	t.Helper()
	py := []byte("class R: pass\n")
	body := "conanfile.py: " + hexMD5(py) + "\n"
	for _, n := range sortedKeys(listed) {
		body += n + ": " + hexMD5([]byte(listed[n])) + "\n"
	}
	rrev := hexMD5([]byte(body))
	base := conanCenter + "/x/1.0/_/_/revisions/" + rrev + "/files"
	return fakeNet{base: []byte(`{"files": {"conanmanifest.txt": {}, "conanfile.py": {}, "conan_export.tgz": {}, "conan_sources.tgz": {}}}`),
		base + "/conanmanifest.txt": []byte("1700000000\n" + body), base + "/conanfile.py": py,
		base + "/conan_export.tgz": mkTgz(t, export), base + "/conan_sources.tgz": mkTgz(t, sources)}, rrev
}

func TestConanRecipeRefusals(t *testing.T) {
	recipe := func(net fakeNet, rrev string, q map[string]string) error {
		if q == nil {
			q = map[string]string{}
		}
		q["rrev"] = rrev
		e, err := common.NewEntry("conan", "x", "1.0", "registry", common.Opts{Qualif: q})
		if err != nil {
			t.Fatal(err)
		}
		_, err = (&Closure{Net: net}).conanRecipe(e)
		return err
	}
	reg := func(n string) tarMember { return tarMember{n, tar.TypeReg, "data"} }
	listed := map[string]string{"conandata.yml": "data", "export_source/a": "data"}
	net, rrev := conanNet(t, []tarMember{reg("conandata.yml")}, []tarMember{reg("a")}, listed)
	if err := recipe(net, rrev, nil); err != nil {
		t.Fatalf("sound recipe: %v", err)
	}
	// ConanCenter serves the recipe of the same name: it is not the one of the user or channel
	for _, k := range []string{"user", "channel"} {
		refusal(t, recipe(net, rrev, map[string]string{k: "me"}), "user/channel, recipe outside ConanCenter")
	}
	net, rrev = conanNet(t, []tarMember{reg("conandata.yml"), reg("conandata.yml")}, []tarMember{reg("a")}, listed)
	refusal(t, recipe(net, rrev, nil), "duplicate member 'conandata.yml'")
	net, rrev = conanNet(t, []tarMember{reg("conandata.yml"), reg("export_source/a")}, []tarMember{reg("a")}, listed)
	refusal(t, recipe(net, rrev, nil), "duplicate export_source/a")
}

// Fetch resolves the links of the source root first; given as it is, a root reached by a link places the copy outside of root, which
// is refused. The directories are nested so that nothing would leave the test's own without the refusal.
func TestYarn1CopyOutsideTheSources(t *testing.T) {
	top := t.TempDir()
	real, link := filepath.Join(top, "real"), filepath.Join(top, "link")
	os.MkdirAll(real, 0o755)
	os.WriteFile(filepath.Join(real, "package.json"), []byte(`{"name": "p", "version": "1.0.0"}`), 0o644)
	os.WriteFile(filepath.Join(real, "yarn.lock"), []byte("# yarn lockfile v1\n"), 0o644)
	if err := os.Symlink(real, link); err != nil {
		t.Fatal(err)
	}
	pk := lockfiles.Package{Type: "yarn", Path: "."}
	if _, err := makeYarn1Copy(common.Resolve(link), pk, filepath.Join(top, "sound", "root")); err != nil {
		t.Fatalf("resolved root: %v", err)
	}
	_, err := makeYarn1Copy(link, pk, filepath.Join(top, "copy", "root"))
	refusal(t, err, "outside the sources")
	if common.IsRegularFile(filepath.Join(top, "copy", "real", "package.json")) {
		t.Error("written outside the copy")
	}
}
