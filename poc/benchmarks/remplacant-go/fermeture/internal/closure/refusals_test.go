package closure

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"errors"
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

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »). Each input is accepted without the refusal, unless
// the comment says what else it holds.

func TestMavenRefusalsAlone(t *testing.T) {
	const repo = "https://repo.example/maven2/"
	if _, err := MavenFileOf(mavenEntry(repo+"g/a/1.0/a-1.0.jar", sum256(nil))); err != nil {
		t.Fatal(err)
	}
	// the group is in the address too, so that the address agrees with the coordinates
	_, err := MavenFileOf(mavenEntry(repo+"$x/a/1.0/a-1.0.jar", sum256(nil)))
	refusal(t, err, "coordinates not in a plain form")

	// a file mvn did not write, whose digest in the lockfile is that of an empty file
	const rel = "g/a/1.0/a-1.0.jar"
	want := map[string]common.Entry{rel: mavenEntry(repo+rel, sum256(nil))}
	depot := t.TempDir()
	os.MkdirAll(filepath.Join(depot, "g", "a", "1.0"), 0o755)
	_, err = MavenMatch(depot, t.TempDir(), want)
	refusal(t, err, "missing from Maven's repository")
	os.WriteFile(filepath.Join(depot, filepath.FromSlash(rel)), nil, 0o644)
	if r, err := MavenMatch(depot, t.TempDir(), want); err != nil || len(r) != 1 {
		t.Errorf("empty file written by mvn: %v %v", r, err)
	}

	// a refusal of the package: any other error would stop the whole prefetch (mavenDownloads)
	refusal(t, mavenPluginCopy(t.TempDir(), t.TempDir(), map[string]string{"g/p/1/p-1.jar": sum256(nil)}), "missing from CLOSURE_MAVEN_PLUGINS")
}

// Both answer as Maven 3.10: only the place they are found at is refused.
func TestFindMavenPlace(t *testing.T) {
	d := t.TempDir()
	const answer = "echo 'Apache Maven 3.10.2 (x)'\n"
	mvn := filepath.Join("apache-maven-3.10.2", "bin", "mvn")
	script(t, filepath.Join(d, mvn), answer)
	script(t, filepath.Join(d, "shims", "mvn"), answer)
	script(t, filepath.Join(d, "jdk", "bin", "java"), "")
	t.Setenv("JAVA_HOME", filepath.Join(d, "jdk"))
	t.Chdir(d)
	find := func(p string) error {
		t.Setenv("CLOSURE_MAVEN", p)
		_, _, _, err := FindMaven(t.TempDir())
		return err
	}
	if err := find(filepath.Join(d, mvn)); err != nil {
		t.Fatal(err)
	}
	refusal(t, find(mvn), "CLOSURE_MAVEN is not an absolute path")
	refusal(t, find(filepath.Join(d, "shims", "mvn")), "not bin/mvn of an apache-maven-* directory")
}

// packageRefused checks that a refused package is itself reported, beside its entries, in closure.json's list and in the SBOM.
func packageRefused(t *testing.T, what string, r *Result, purl, why string) {
	t.Helper()
	listed, inSBOM := false, false
	for _, x := range r.F.Refusal {
		listed = listed || x.Purl == purl && strings.HasPrefix(x.Reason, why)
	}
	for _, h := range r.Model.Head {
		inSBOM = inSBOM || h[0] == "supply-chain:refusal-without-component" && strings.HasPrefix(h[1], purl+": "+why)
	}
	if !listed {
		t.Errorf("%s: refusal of %s (%s) not reported: %+v", what, purl, why, r.F.Refusal)
	} else if !inSBOM {
		t.Errorf("%s: refusal of %s (%s) not in the SBOM: %+v", what, purl, why, r.Model.Head)
	}
}

func TestRefusedMavenPackageReported(t *testing.T) {
	const repo = "https://repo.maven.apache.org/maven2/"
	jar, pom := []byte("jar"), []byte("<project/>")
	src := t.TempDir()
	os.WriteFile(filepath.Join(src, "lockfile.json"), []byte(`{"groupId": "p", "artifactId": "p", "version": "1", "lockFileVersion": 1,
 "pom": {"groupId": "p", "artifactId": "p", "version": "1"},
 "dependencies": [{"groupId": "g", "artifactId": "a", "version": "1", "checksumAlgorithm": "SHA-256", "checksum": "`+sum256(jar)+`",
   "resolved": "`+repo+`g/a/1/a-1.jar", "scope": "compile", "children": []}],
 "mavenPlugins": [], "mavenExtensions": [], "boms": []}`), 0o644)
	sup := map[string]common.Digests{repo + "g/a/1/a-1.pom": {{Alg: "sha256", Hex: sum256(pom)}}}
	t.Cleanup(func() { testMavenRunner = nil })
	run := func(sup map[string]common.Digests, output string, jar []byte) *Result {
		t.Helper()
		testMavenRunner = func(depot string, _ map[string]common.Entry) error {
			d := filepath.Join(depot, "g", "a", "1")
			os.MkdirAll(d, 0o755)
			os.WriteFile(filepath.Join(d, "a-1.pom"), pom, 0o644)
			return os.WriteFile(filepath.Join(d, "a-1.jar"), jar, 0o644)
		}
		r, err := Fetch(src, filepath.Join(t.TempDir(), output), []lockfiles.Package{{Type: "maven", Path: "."}},
			Options{Supplement: sup, Net: falsy{network.New(nil), nil}})
		if err != nil {
			t.Fatal(err)
		}
		return r
	}
	if r := run(sup, "output", jar); len(r.F.Refusal) != 0 {
		t.Fatalf("sound package: %+v", r.F.Refusal)
	}
	const p = "pkg:maven/p/p@1"
	packageRefused(t, "derived .pom without supplement", run(nil, "output", jar), p, "another entry of the lockfile.json is refused")
	packageRefused(t, "output path", run(sup, "a b", jar), p, "maven: the output path")
	packageRefused(t, "changed jar", run(sup, "output", []byte("changed")), p, "maven: g/a/1/a-1.jar")
}

func TestRefusedYarn1PackageReported(t *testing.T) {
	const u = "https://github.com/a/x/archive/c.tar.gz"
	b := tgz(t, "x", "1.0.0", "MIT")
	src := t.TempDir()
	os.WriteFile(filepath.Join(src, "package.json"), []byte(`{"name": "p", "version": "1.0.0", "dependencies": {"x": "`+u+`"}}`), 0o644)
	os.WriteFile(filepath.Join(src, "yarn.lock"), []byte("# yarn lockfile v1\n\n\n\"x@"+u+"\":\n  version \"1.0.0\"\n  resolved \""+u+"\"\n"), 0o644)
	t.Cleanup(func() { testYarn1Runner = nil })
	run := func(b2 []byte) *Result {
		t.Helper()
		testYarn1Runner = func(mirror string, mine []common.Entry) error {
			n, err := Yarn1MirrorName(u, false)
			if err != nil {
				return err
			}
			return os.WriteFile(filepath.Join(mirror, n), b2, 0o644)
		}
		r, err := Fetch(src, filepath.Join(t.TempDir(), "output"), []lockfiles.Package{{Type: "yarn", Path: "."}},
			Options{Supplement: map[string]common.Digests{u: {{Alg: "sha256", Hex: sum256(b)}}}, Net: falsy{network.New(nil), nil}})
		if err != nil {
			t.Fatal(err)
		}
		return r
	}
	if r := run(b); len(r.F.Refusal) != 0 {
		t.Fatalf("sound package: %+v", r.F.Refusal)
	}
	packageRefused(t, "changed archive", run(append([]byte("x"), b...)), "pkg:npm/p@1.0.0", "yarn 1: ")
}

// A file yarn did not write in its mirror, whose digest in the lockfile is that of an empty file.
func TestYarn1MissingFileRefused(t *testing.T) {
	want := []Yarn1Want{{Name: "x-1.0.0.tgz", Address: "https://registry.yarnpkg.com/x/-/x-1.0.0.tgz", Hashes: common.Digests{{Alg: "sha256", Hex: sum256(nil)}}}}
	if _, err := Yarn1Match(map[string][]byte{"x-1.0.0.tgz": {}}, want); err != nil {
		t.Fatal(err)
	}
	_, err := Yarn1Match(nil, want)
	refusal(t, err, "missing from yarn's mirror")
}

// The name of the wheel is the name of the file closure writes.
func TestPipWheelNameRefused(t *testing.T) {
	e := common.Entry{Name: "x", Hashes: common.Digests{{Alg: "sha256", Hex: strings.Repeat("a", 64)}}}
	const dir, name = "https://files.pythonhosted.org/packages/", "x-1.0-py3-none-any.whl"
	if _, _, n, err := pipLine(e, dir+name); err != nil || n != name {
		t.Fatalf("%q %v", n, err)
	}
	for _, s := range []string{"..%2F", "a%2F", "a%20", "a%0A"} {
		_, _, _, err := pipLine(e, dir+s+name)
		refusal(t, err, "unreadable wheel name")
	}
}

// Code 5 of the façade (the project could not be read), not 8 (closure does not serve it).
func TestYarnLockWithoutResolutionRejected(t *testing.T) {
	d := t.TempDir()
	read := func(resolution string) error {
		os.WriteFile(filepath.Join(d, "yarn.lock"), []byte("__metadata:\n  version: 8\n\n\"x@npm:1.0.0\":\n  version: 1.0.0\n"+resolution+"  linkType: hard\n"), 0o644)
		_, err := readYarnLock(d)
		return err
	}
	if err := read("  resolution: \"x@npm:1.0.0\"\n"); err != nil {
		t.Fatal(err)
	}
	err := read("")
	var g *YarnGateError
	if !errors.As(err, &g) || g.Unsupported || !strings.Contains(g.Msg, "no readable resolution") {
		t.Errorf("rejected for its resolution expected, got %+v", err)
	}
}

// Files that hold the bytes of a yarn.lock checksum, but that yarn does not write in its cache.
func TestYarnCacheUnexpectedEntry(t *testing.T) {
	b := mkZip(t, []zipMember{{"node_modules/a/package.json", false, `{"name": "a"}`}})
	h, err := digest.Hex("sha512", b)
	if err != nil {
		t.Fatal(err)
	}
	lock := &yarnLock{sums: map[string]nameVersion{h: {"a", "1.0.0"}}}
	const name = "a-npm-1.0.0-0123456789-10c0.zip"
	outside := filepath.Join(t.TempDir(), name)
	os.WriteFile(outside, b, 0o644)
	control := func(put func(cache string) error) ([]yarnZip, error) {
		d := t.TempDir()
		if err := put(d); err != nil {
			t.Fatal(err)
		}
		return (&Closure{}).controlYarnCache(d, lock, DefaultYarnRegistry, Options{})
	}
	file := func(n string) func(string) error {
		return func(d string) error { return os.WriteFile(filepath.Join(d, n), b, 0o644) }
	}
	if zs, err := control(file(name)); err != nil || len(zs) != 1 {
		t.Fatalf("%v %v", zs, err)
	}
	for what, put := range map[string]func(string) error{"another suffix": file(name + ".tmp"),
		"link": func(d string) error { return os.Symlink(outside, filepath.Join(d, name)) }} {
		if zs, err := control(put); err == nil || !strings.Contains(err.Error(), "unexpected entry") {
			t.Errorf("%s: unexpected entry expected, got %v %v", what, zs, err)
		}
	}
}

// countedNet counts the requests.
type countedNet struct {
	fakeNet
	n *int
}

func (c countedNet) Get(u, a string) ([]byte, error) { *c.n++; return c.fakeNet.Get(u, a) }

// A conditional entry of yarn.lock (no checksum): its archive is the one of the supplement, not another one with the same files.
func TestYarnConditionalSupplement(t *testing.T) {
	const js = `{"name": "x"}`
	plain := mkTgz(t, []tarMember{{"package/package.json", tar.TypeReg, js}})
	again := mkTgz(t, []tarMember{{"package/", tar.TypeDir, ""}, {"package/package.json", tar.TypeReg, js}})
	z := mkZip(t, []zipMember{{"node_modules/x/package.json", false, js}})
	n := 0
	check := func(sup map[string]common.Digests, served []byte) error {
		n = 0
		f := &Closure{Supplement: sup, Net: countedNet{fakeNet{DefaultYarnRegistry + "/x/-/x-1.0.0.tgz": served}, &n}}
		return f.checkConditional(nameVersion{"x", "1.0.0"}, z, DefaultYarnRegistry, Options{})
	}
	sup := map[string]common.Digests{"pkg:npm/x@1.0.0": {{Alg: "sha256", Hex: digest.SHA256(plain)}}}
	if err := check(sup, plain); err != nil || n != 1 {
		t.Fatalf("archive of the supplement: %v, %d requests", err, n)
	}
	refusal(t, check(sup, again), "the archive differs from the supplement")
	// without the refusal, another one stops it, but only once the archive is downloaded
	err := check(nil, plain)
	if n != 0 {
		t.Errorf("%d requests without a supplement", n)
	}
	refusal(t, err, "no supplement for the conditional entry")
}

// Refusals never reached until then (cadrage-mutations.md, « 79 refus jamais atteints essayables sans outil ni réseau »).

func entry(t *testing.T, typ, name, ver, source string, o common.Opts) common.Entry {
	t.Helper()
	e, err := common.NewEntry(typ, name, ver, source, o)
	if err != nil {
		t.Fatal(err)
	}
	return e
}

func sha(b []byte) common.Digests { return common.Digests{{Alg: "sha256", Hex: digest.SHA256(b)}} }

// A file of the sources that cannot be read is refused, whatever the digest of the lockfile (here the one of an empty file).
func TestLocalFileUnreadableRefused(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root reads every file")
	}
	src := t.TempDir()
	f := filepath.Join(src, "a.tgz")
	if err := os.WriteFile(f, nil, 0o644); err != nil {
		t.Fatal(err)
	}
	e := entry(t, "npm", "a", "1.0.0", "file", common.Opts{URL: common.S("a.tgz"), Hashes: sha(nil)})
	if err := checkFile(src, ".", e); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(f, 0); err != nil {
		t.Fatal(err)
	}
	refusal(t, checkFile(src, ".", e), "local file unreadable: 'a.tgz'")
	// a path under a file, without a digest: nothing after this refusal would stop it
	e = entry(t, "npm", "a", "1.0.0", "file", common.Opts{URL: common.S("a.tgz/b.tgz")})
	refusal(t, checkFile(src, ".", e), "local file unreadable: 'a.tgz/b.tgz'")
}

// closure only asks PyPI: a lockfile that names another index would get another index's files.
func TestPypiOtherIndexRefused(t *testing.T) {
	b := strings.Repeat("a", 64)
	net := fakeNet{"https://pypi.org/simple/x/": []byte(`{"files": [{"filename": "x-1.0.tar.gz", "url": "https://files.pythonhosted.org/packages/x-1.0.tar.gz", "hashes": {"sha256": "` + b + `"}}]}`)}
	files := func(index string) error {
		e := entry(t, "pypi", "x", "1.0", "registry", common.Opts{URL: &index, Hashes: common.Digests{{Alg: "sha256", Hex: b}}})
		_, err := pypiFiles([]common.Entry{e}, false, nil, net)
		return err
	}
	if err := files("https://pypi.org/simple/"); err != nil {
		t.Fatal(err)
	}
	refusal(t, files("https://pypi.example.org/simple/"), "unexpected index: https://pypi.example.org/simple/")
}

func TestGradleModuleAddressRefused(t *testing.T) {
	module := func(urls ...string) []byte {
		var fs []string
		for _, u := range urls {
			fs = append(fs, `{"name": "x.jar", "url": "`+u+`"}`)
		}
		return []byte(`{"variants": [{"files": [` + strings.Join(fs, ", ") + `]}]}`)
	}
	for _, u := range []string{"x-1.jar", "../2/x-2.jar"} {
		if r, err := moduleURL(module(u, u), "x.jar"); err != nil || r != u {
			t.Fatalf("%s: %q %v", u, r, err)
		}
	}
	_, err := moduleURL(module("x-1.jar", "x-2.jar"), "x.jar")
	refusal(t, err, "Gradle module: 2 URLs for x.jar")
	for _, u := range []string{"../../x.jar", "../../b/1/x.jar", "/x.jar", "https://h.example/x.jar", "../../../x.jar", "..", "../../x", "%2e%2e/x.jar"} {
		_, err := moduleURL(module(u), "x.jar")
		refusal(t, err, "Gradle module: unexpected URL")
	}
}

func TestRecordTwoContentsRefused(t *testing.T) {
	f := NewClosure(t.TempDir(), nil, false, Settings{}, fakeNet{}, "")
	a, b := strings.Repeat("a", 64), strings.Repeat("b", 64)
	for _, p := range []string{"pkg:npm/x@1", "pkg:npm/y@1"} {
		if err := f.Record("pnpm/v11/files/00/x", 1, a, nil, []string{p}); err != nil {
			t.Fatal(err)
		}
	}
	refusal(t, f.Record("pnpm/v11/files/00/x", 1, b, nil, nil), "two contents for pnpm/v11/files/00/x")
	if len(f.Files) != 1 || f.Files[0].SHA256 != a || len(f.Files[0].Purls) != 2 {
		t.Errorf("%+v", f.Files)
	}
}

// The rules common to every entry, before any download.
func TestEntryRulesRefused(t *testing.T) {
	const u = "https://h.example/x-1.0.0.tgz"
	b := tgz(t, "x", "1.0.0", "MIT")
	right, _ := digest.Hex("sha1", b)
	one := func(sup map[string]common.Digests, e common.Entry) error {
		_, err := NewClosure(t.TempDir(), sup, false, Settings{}, fakeNet{u: b}, "").one(e)
		return err
	}
	sound := func(sup map[string]common.Digests, e common.Entry) {
		t.Helper()
		if err := one(sup, e); err != nil {
			t.Fatal(err)
		}
	}
	// pnpm would fetch a remote tarball itself, outside the registry
	e := entry(t, "npm", "x", "1.0.0", "url", common.Opts{URL: common.S(u), Hashes: sha(b)})
	sound(nil, e)
	e.Pnpm = true
	refusal(t, one(nil, e), "git and remote tarball entries of a pnpm-lock.yaml are refused")
	// the supplement completes a weak digest of the lockfile, it never replaces it
	weak := func(hex string) common.Entry {
		return entry(t, "npm", "x", "1.0.0", "url", common.Opts{URL: common.S(u), Hashes: common.Digests{{Alg: "sha1", Hex: hex}}})
	}
	sup := map[string]common.Digests{u: append(common.Digests{{Alg: "sha1", Hex: right}}, sha(b)...)}
	sound(sup, weak(right))
	refusal(t, one(sup, weak(strings.Repeat("0", 40))), "the supplement contradicts the lockfile")
	// without a digest nor a pattern (NewEntry always sets one): yarn's and cargo's entries would go to the real tool
	zip := entry(t, "npm", "x", "1.0.0", "registry", common.Opts{Form: common.S(common.YarnZip), Hashes: sha(b)})
	crate := entry(t, "cargo", "x", "1.0.0", "registry", common.Opts{URL: common.S("https://static.crates.io/crates/x/x-1.0.0.crate"), Hashes: sha(b)})
	for _, e := range []common.Entry{zip, crate} {
		sound(nil, e)
		e.Hashes = nil
		refusal(t, one(nil, e), common.NoDigest)
	}
	refusal(t, one(nil, entry(t, "swift", "x", "1.0.0", "registry", common.Opts{URL: common.S(u), Hashes: sha(b)})), "unexpected type: swift")
}

// debCase is one repository of one component by default, its package and what the lockfile says of them.
type debCase struct {
	suite, release, stanza, sums, packages string // packages: the .gz served ("": the one of stanza)
	name, version, arch, sha, size         string
	components                             []string
	extra                                  map[string][]byte
	pin                                    string // the lockfile's sha256 of the InRelease ("": the right one)
}

const debPkg = "deb a"

func debStanza(name, version, arch, sha string, size int) string {
	return fmt.Sprintf("Package: %s\nVersion: %s\nArchitecture: %s\nFilename: pool/a_1_amd64.deb\nSize: %d\nSHA256: %s\n", name, version, arch, size, sha)
}

func gzipped(t *testing.T, s string) string {
	t.Helper()
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	z.Write([]byte(s))
	z.Close()
	return b.String()
}

func debSum(name, content string) string {
	return fmt.Sprintf(" %s %d %s\n", digest.SHA256([]byte(content)), len(content), name)
}

func debRun(t *testing.T, edit func(*debCase)) error {
	t.Helper()
	const base = "https://deb.example/debian"
	c := debCase{suite: "trixie", release: "Origin: Debian\nSuite: stable\nVersion: 13.7\nCodename: trixie\n", stanza: debStanza("a", "1", "amd64", digest.SHA256([]byte(debPkg)), len(debPkg)),
		name: "a", version: "1", arch: "amd64", sha: digest.SHA256([]byte(debPkg)), size: fmt.Sprint(len(debPkg)), components: []string{"main"}}
	edit(&c)
	if c.packages == "" {
		c.packages = gzipped(t, c.stanza)
	}
	if c.sums == "" {
		c.sums = debSum("main/binary-amd64/Packages.gz", c.packages)
	}
	rel := []byte("-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA256\n\n" + c.release + "SHA256:\n" + c.sums + "-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n")
	net := fakeNet{base + "/dists/trixie/InRelease": rel, base + "/dists/trixie/main/binary-amd64/Packages.gz": []byte(c.packages), base + "/pool/a_1_amd64.deb": []byte(debPkg)}
	for n, b := range c.extra {
		net[base+"/dists/trixie/"+n] = b
	}
	if c.pin == "" {
		c.pin = digest.SHA256(rel)
	}
	f := NewClosure(t.TempDir(), nil, false, Settings{}, net, "")
	f.prepareDeb([]lockfiles.DebRepository{{ID: "main", URL: base, Suite: "trixie", InRelease: c.pin, Vendor: "debian", Components: c.components, Architectures: []string{"amd64"},
		Sizes: map[string]string{"pool/a_1_amd64.deb": c.size}}})
	_, err := f.one(entry(t, "deb", "debian/"+c.name, c.version, "registry", common.Opts{URL: common.S(base + "/pool/a_1_amd64.deb"), Hashes: common.Digests{{Alg: "sha256", Hex: c.sha}},
		Qualif: map[string]string{"arch": c.arch, "distro": "trixie"}, Repo: common.S("main")}))
	return err
}

func TestDebChainRefused(t *testing.T) {
	if err := debRun(t, func(*debCase) {}); err != nil {
		t.Fatalf("sound repository: %v", err)
	}
	good := debStanza("a", "1", "amd64", digest.SHA256([]byte(debPkg)), len(debPkg))
	contrib := func(c *debCase, served string) {
		c.components = []string{"main", "contrib"}
		c.sums = debSum("main/binary-amd64/Packages.gz", gzipped(t, good)) + debSum("contrib/binary-amd64/Packages.gz", served)
		c.extra = map[string][]byte{"contrib/binary-amd64/Packages.gz": []byte(served)}
	}
	if err := debRun(t, func(c *debCase) { contrib(c, gzipped(t, good)) }); err != nil {
		t.Fatalf("sound repository of two components: %v", err)
	}
	whole := gzipped(t, good)
	for _, c := range []struct {
		what, part string
		edit       func(*debCase)
	}{
		{"another InRelease than the pinned one", "InRelease of main differs from the lockfile's sha256", func(c *debCase) { c.pin = strings.Repeat("0", 64) }},
		{"two paragraphs", "InRelease of main unreadable", func(c *debCase) {
			c.sums = debSum("main/binary-amd64/Packages.gz", whole) + "\nOrigin: Other\n"
		}},
		{"another suite", "InRelease of main is for bookworm, not trixie", func(c *debCase) { c.release = "Origin: Debian\nSuite: oldstable\nVersion: 12.15\nCodename: bookworm\n" }},
		{"another index than the listed one", "Packages.gz differs from its InRelease", func(c *debCase) {
			c.sums = debSum("main/binary-amd64/Packages.gz", gzipped(t, good+"\n"))
		}},
		// the paragraph is whole, the end of the .gz (its checksum) is missing
		{"cut index", "main/binary-amd64/Packages.gz unreadable", func(c *debCase) { c.packages = whole[:len(whole)-8] }},
		// the package asked for is in main, sound: the index of contrib cannot be read
		{"unreadable paragraph", "incomplete", func(c *debCase) { contrib(c, gzipped(t, "Package: b\n")) }},
		{"another name", "the index gives b 1 amd64", func(c *debCase) { c.stanza = strings.Replace(good, "Package: a", "Package: b", 1) }},
		{"another version", "the index gives a 2 amd64", func(c *debCase) { c.stanza = strings.Replace(good, "Version: 1", "Version: 2", 1) }},
		{"another architecture", "the index gives a 1 all", func(c *debCase) { c.stanza = strings.Replace(good, "Architecture: amd64", "Architecture: all", 1) }},
		{"another digest", "the lockfile's sha256 of pool/a_1_amd64.deb differs from the index", func(c *debCase) { c.stanza = debStanza("a", "1", "amd64", strings.Repeat("a", 64), len(debPkg)) }},
		{"another size in the lockfile", "the lockfile's size of pool/a_1_amd64.deb differs from the index", func(c *debCase) { c.size = "6" }},
		{"another size in both", "has 5 bytes, the index says 6", func(c *debCase) {
			c.size, c.stanza = "6", debStanza("a", "1", "amd64", digest.SHA256([]byte(debPkg)), 6)
		}},
	} {
		err := debRun(t, c.edit)
		if err == nil || !strings.Contains(err.Error(), c.part) {
			t.Errorf("%s: %q expected, got %v", c.what, c.part, err)
		}
	}
	_, err := NewClosure(t.TempDir(), nil, false, Settings{}, fakeNet{}, "").one(entry(t, "deb", "debian/a", "1", "registry", common.Opts{URL: common.S("https://deb.example/a.deb"), Hashes: sha(nil), Repo: common.S("other")}))
	refusal(t, err, "deb: repository other not prepared")
}

// A proposed digest is the one the registry gives for this very entry, never an empty one.
func TestProposeRefused(t *testing.T) {
	const gem, npm, pypi = "https://rubygems.org/api/v2/rubygems/x/versions/1.0.json?platform=ruby", "https://registry.npmjs.org/x/1.0", "https://pypi.org/pypi/x/1.0/json"
	b := strings.Repeat("a", 64)
	propose := func(typ, source, u, answer string) error {
		e := entry(t, typ, "x", "1.0", source, common.Opts{})
		if source == "url" {
			e.URL = common.S("https://h.example/x-1.0.tar.gz")
		}
		r, err := (&Closure{Net: fakeNet{u: []byte(answer)}}).proposeOne(e)
		if err == nil && (len(r) != 1 || len(r[0][1].(common.Digests)) != 1 || r[0][1].(common.Digests)[0].Hex == "") {
			t.Errorf("%s: %s: digest without a value proposed: %v", typ, answer, r)
		}
		return err
	}
	const sdist = `{"urls": [{"packagetype": "%s", "digests": {"sha256": "%s"}}]}`
	for _, c := range []struct{ typ, source, u, answer, part string }{
		{"gem", "registry", gem, `{"sha": "` + b + `"}`, ""},
		{"gem", "registry", gem, `{"sha256": "` + b + `"}`, "'sha'"},
		{"npm", "registry", npm, `{"dist": {"integrity": "` + sri(nil) + `"}}`, ""},
		{"npm", "registry", npm, `{"dist": {"shasum": "0"}}`, "'integrity'"}, // old packages have a sha1 only
		{"pypi", "registry", pypi, fmt.Sprintf(sdist, "sdist", b), ""},
		{"pypi", "registry", pypi, fmt.Sprintf(sdist, "bdist_wheel", b), "no source archive"},
		// a file by address is not the registry's file of the same name
		{"pypi", "url", pypi, fmt.Sprintf(sdist, "sdist", b), "no known registry for this entry"},
	} {
		err := propose(c.typ, c.source, c.u, c.answer)
		if c.part == "" {
			if err != nil {
				t.Fatalf("%s: %v", c.typ, err)
			}
			continue
		}
		refusal(t, err, c.part)
	}
}

func TestSettingsRefused(t *testing.T) {
	read := func(s string) error {
		v, err := common.ReadJSON(s)
		if err != nil {
			t.Fatal(err)
		}
		_, err = ValidateSettings(v)
		return err
	}
	const good = `{"hosts": ["repo.example.org"], "maven_repositories": ["https://repo.example.org/m2/"], "wheels": {"python": "3.13", "machine": "x86_64"}}`
	if err := read(good); err != nil {
		t.Fatal(err)
	}
	for s, part := range map[string]string{
		`{"hosts": "repo.example.org"}`:                    "unreadable host",
		`{"hosts": ["repo.example.org", "*.example.org"]}`: "unreadable host",
		`{"hosts": [1]}`: "unreadable host",
		`{"maven_repositories": "https://repo1.maven.org/maven2"}`:      "maven_repositories must be a list",
		`{"maven_repositories": ["http://repo1.maven.org/maven2"]}`:     "unexpected Maven repository",
		`{"maven_repositories": ["https://repo.example.org/m2"]}`:       "unexpected Maven repository",
		`{"maven_repositories": ["https://u@repo1.maven.org/maven2"]}`:  "unexpected Maven repository",
		`{"maven_repositories": ["https://repo1.maven.org:8443/m"]}`:    "unexpected Maven repository",
		`{"maven_repositories": ["https://repo1.maven.org/maven2?x"]}`:  "unexpected Maven repository",
		`{"maven_repositories": ["https://repo1.maven.org/maven2#x"]}`:  "unexpected Maven repository",
		`{"wheels": {"python": "3.13"}}`:                                "unreadable wheel target",
		`{"wheels": {"python": "3.13.1", "machine": "x86_64"}}`:         "unreadable wheel target",
		`{"wheels": {"python": "3.13", "machine": "armv7l"}}`:           "unreadable wheel target",
		`{"wheels": {"python": "3.13", "machine": "x86_64", "abi": 1}}`: "unreadable wheel target",
	} {
		if err := read(s); err == nil || !strings.Contains(err.Error(), part) {
			t.Errorf("%s: %q expected, got %v", s, part, err)
		}
	}
	// the project does not review its own settings, not even through a link
	top := t.TempDir()
	src, out := filepath.Join(top, "src"), filepath.Join(top, "settings.json")
	if err := os.Mkdir(src, 0o755); err != nil {
		t.Fatal(err)
	}
	for _, f := range []string{out, filepath.Join(src, "settings.json")} {
		if err := os.WriteFile(f, []byte(good), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.Symlink(filepath.Join(src, "settings.json"), filepath.Join(top, "link.json")); err != nil {
		t.Fatal(err)
	}
	if _, err := ReadSettings(out, src); err != nil {
		t.Fatal(err)
	}
	for _, f := range []string{filepath.Join(src, "settings.json"), filepath.Join(top, "link.json")} {
		_, err := ReadSettings(f, src)
		refusal(t, err, "settings placed in the project sources")
	}
}

// Two archives of one flat name: refused before any download, and again when the real npm hands them over.
func TestNpmFlatNameSharedRefused(t *testing.T) {
	const u = "https://registry.npmjs.org/x/-/x-1.0.0.tgz"
	b := tgz(t, "x", "1.0.0", "MIT")
	e := entry(t, "npm", "x", "1.0.0", "registry", common.Opts{URL: common.S(u), Hashes: sha(b)})
	e.Flat = true
	n := 0
	f := NewClosure(t.TempDir(), nil, false, Settings{}, countedNet{fakeNet{u: b}, &n}, "")
	if _, err := f.npm(e); err != nil || n != 1 {
		t.Fatalf("%d requests, %v", n, err)
	}
	f = NewClosure(t.TempDir(), nil, false, Settings{}, countedNet{fakeNet{u: b}, &n}, "")
	f.collisions = map[string]string{NpmFlat(e): "shared Hermeto flat name"}
	n = 0
	_, err := f.npm(e)
	refusal(t, err, "shared Hermeto flat name")
	if n != 0 {
		t.Errorf("%d requests", n)
	}
	_, err = f.npmPlace(e, u, b, nil)
	refusal(t, err, "shared Hermeto flat name")
	if len(f.Files) != 0 {
		t.Errorf("written: %+v", f.Files[0])
	}
}

// Files with the digest of the lockfile that are not what their type says, or that closure's client must not fetch.
func TestVerifiedFileRefused(t *testing.T) {
	const u = "https://h.example/x-1.0.tar.gz"
	b := []byte("text")
	run := func(fn func(*Closure, common.Entry) (common.Entry, error), typ, source string) (*Closure, error) {
		f := NewClosure(t.TempDir(), nil, false, Settings{}, fakeNet{u: b}, "")
		_, err := fn(f, entry(t, typ, "x", "1.0", source, common.Opts{URL: common.S(u), Hashes: sha(b)}))
		return f, err
	}
	if f, err := run((*Closure).pypi, "pypi", "url"); err != nil || len(f.Files) != 1 {
		t.Fatal(err)
	}
	for _, c := range []struct {
		part, typ, source string
		fn                func(*Closure, common.Entry) (common.Entry, error)
	}{
		{"unreadable npm archive", "npm", "url", (*Closure).npm},
		{"pypi: no URL", "pypi", "registry", (*Closure).pypi},
		{"golang: archives are downloaded by go", "golang", "registry", (*Closure).golang},
	} {
		f, err := run(c.fn, c.typ, c.source)
		refusal(t, err, c.part)
		if len(f.Files) != 0 {
			t.Errorf("%s: written: %+v", c.typ, f.Files[0])
		}
	}
}

// codeNet serves bodies, and answers some addresses with an HTTP code; the others fail without a code nor a refusal.
type codeNet struct {
	fakeNet
	code map[string]int
}

func (c codeNet) Get(u, a string) ([]byte, error) {
	if n, ok := c.code[u]; ok {
		r := common.Refuse("%s: %d", u, n)
		r.Code = n
		return nil, r
	}
	return c.fakeNet.Get(u, a)
}

func TestGradleNotServedRefused(t *testing.T) {
	const dir = "https://repo.maven.apache.org/maven2/g/a/1/"
	jar, module := []byte("jar"), []byte(`{"variants": [{"files": [{"name": "x.jar", "url": "a-1.jar"}]}]}`)
	mk := func(u string, b []byte) common.Entry {
		e := entry(t, "maven", "g/a", "1", "registry", common.Opts{URL: &u, Hashes: sha(b)})
		e.Values = map[string][]string{"sha256": {digest.SHA256(b)}}
		return e
	}
	gradle := func(code map[string]int, withModule bool) error {
		f := NewClosure(t.TempDir(), nil, false, Settings{MavenRepos: []string{"https://repo.maven.apache.org/maven2"}}, codeNet{fakeNet{dir + "a-1.module": module, dir + "a-1.jar": jar}, code}, "")
		if withModule {
			f.modules = gradleModules([]common.Entry{mk("a-1.module", module)})
		}
		_, err := f.gradle(mk("x.jar", jar))
		if err != nil && len(f.Files) != 0 {
			t.Errorf("written: %+v", f.Files[0])
		}
		return err
	}
	x, m := dir+"x.jar", dir+"a-1.module"
	if err := gradle(map[string]int{x: 404}, true); err != nil {
		t.Fatalf("address read in the module: %v", err)
	}
	// the module is only asked when every repository says that the file is absent
	refusal(t, gradle(map[string]int{x: 500}, true), "x.jar not served by the 1 settings repositories (500: 1)")
	refusal(t, gradle(nil, true), "not served: "+x)
	refusal(t, gradle(map[string]int{x: 404}, false), "x.jar missing from the 1 settings repositories")
	refusal(t, gradle(map[string]int{x: 404, m: 404}, true), "x.jar missing from the 1 settings repositories, and so is a-1.module")
}

func TestConanRecipeUnsound(t *testing.T) {
	reg := func(n string) tarMember { return tarMember{n, tar.TypeReg, "data"} }
	listed := map[string]string{"conandata.yml": "data", "export_source/a": "data"}
	export, sources := []tarMember{reg("conandata.yml")}, []tarMember{reg("a")}
	base := func(rrev string) string { return conanCenter + "/x/1.0/_/_/revisions/" + rrev + "/files" }
	read := func(net fakeNet, rrev string) error {
		_, err := (&Closure{Net: net}).conanRecipe(entry(t, "conan", "x", "1.0", "registry", common.Opts{Qualif: map[string]string{"rrev": rrev}}))
		return err
	}
	// manifest serves the sound recipe with another manifest, at the revision that this manifest gives
	manifest := func(edit func(string) string) (fakeNet, string) {
		net, rrev := conanNet(t, export, sources, listed)
		_, body, _ := strings.Cut(string(net[base(rrev)+"/conanmanifest.txt"]), "\n")
		body = edit(body)
		r, moved := hexMD5([]byte(body)), fakeNet{}
		for u, b := range net {
			moved[strings.Replace(u, rrev, r, 1)] = b
		}
		moved[base(r)+"/conanmanifest.txt"] = []byte("1700000000\n" + body)
		return moved, r
	}
	net, rrev := manifest(func(s string) string { return s })
	if err := read(net, rrev); err != nil {
		t.Fatalf("sound recipe: %v", err)
	}
	line := "conandata.yml: " + hexMD5([]byte("data")) + "\n"
	net, rrev = manifest(func(s string) string { return s + line })
	refusal(t, read(net, rrev), "conan: unreadable manifest")
	net, rrev = manifest(func(s string) string { return s + "conandata.yml\n" })
	refusal(t, read(net, rrev), "conan: unreadable manifest")
	for _, edit := range []func(string) string{func(s string) string { return strings.Replace(s, line, "", 1) }, // a member that the manifest does not list
		func(s string) string { return s + "missing.txt: " + hexMD5(nil) + "\n" },
		func(s string) string {
			return strings.Replace(s, line, "conandata.yml: "+hexMD5([]byte("other"))+"\n", 1)
		}} {
		net, rrev = manifest(edit)
		refusal(t, read(net, rrev), "conan: files and manifest disagree (1: ")
	}
	// the revision of the lockfile is not the one of the manifest served, or its first line is not a time
	net, rrev = conanNet(t, export, sources, listed)
	other := fakeNet{}
	for u, b := range net {
		other[strings.Replace(u, rrev, strings.Repeat("0", 32), 1)] = b
	}
	refusal(t, read(other, strings.Repeat("0", 32)), "the revision is not the md5 of the manifest")
	net[base(rrev)+"/conanmanifest.txt"] = append([]byte("noon\n"), net[base(rrev)+"/conanmanifest.txt"][len("1700000000\n"):]...)
	refusal(t, read(net, rrev), "the revision is not the md5 of the manifest")
	// a file beside the four of a recipe, in the list only: the manifest says nothing of it
	net, rrev = conanNet(t, export, sources, listed)
	net[base(rrev)] = []byte(strings.Replace(string(net[base(rrev)]), `"files": {`, `"files": {"hook.py": {}, `, 1))
	net[base(rrev)+"/hook.py"] = []byte("x")
	refusal(t, read(net, rrev), "unexpected recipe files")
	// a recipe without conan_export.tgz, the manifest agreeing
	net, rrev = conanNet(t, nil, sources, map[string]string{"export_source/a": "data"})
	if err := read(net, rrev); err != nil {
		t.Fatalf("recipe with an empty export: %v", err)
	}
	net[base(rrev)] = []byte(strings.Replace(string(net[base(rrev)]), `"conan_export.tgz": {}, `, "", 1))
	refusal(t, read(net, rrev), "unexpected recipe files")
	// a link, listed with the md5 of nothing
	net, rrev = conanNet(t, []tarMember{reg("conandata.yml"), {"l", tar.TypeSymlink, ""}}, sources, map[string]string{"conandata.yml": "data", "export_source/a": "data", "l": ""})
	refusal(t, read(net, rrev), "conan: non-regular member 'l'")
	for _, s := range []string{"not a gzip stream", gzipped(t, strings.Repeat("not a tar ", 60))} {
		net, rrev = conanNet(t, export, sources, listed)
		net[base(rrev)+"/conan_export.tgz"] = []byte(s)
		refusal(t, read(net, rrev), "conan: unreadable archive")
	}
	// without a revision, nothing is asked
	n := 0
	_, err := (&Closure{Net: countedNet{net, &n}}).conanRecipe(entry(t, "conan", "x", "1.0", "registry", common.Opts{}))
	refusal(t, err, "entry without a recipe revision")
	if n != 0 {
		t.Errorf("%d requests", n)
	}
}

// An rpm with the digest of the lockfile whose header gives no architecture: what was read of it before the refusal must not name it.
func TestRpmUnreadableRefused(t *testing.T) {
	const u = "https://h.example/x.rpm"
	run := func(b []byte) (*Closure, error) {
		f := NewClosure(t.TempDir(), nil, false, Settings{}, fakeNet{u: b}, "")
		_, err := f.rpm(entry(t, "rpm", "x", "1-1", "url", common.Opts{URL: common.S(u), Hashes: sha(b)}))
		return f, err
	}
	good := testRpm(t)
	if f, err := run(good); err != nil || len(f.Files) != 1 {
		t.Fatal(err)
	}
	// the tag of the architecture (1022) becomes an unknown one
	tag := []byte{0, 0, 0x03, 0xfe}
	if n := bytes.Count(good, tag); n != 1 {
		t.Fatalf("%d architecture tags", n)
	}
	f, err := run(bytes.Replace(good, tag, []byte{0, 0, 0x7f, 0xfe}, 1))
	refusal(t, err, "rpm: name, version, release or arch missing")
	if len(f.Files) != 0 {
		t.Errorf("written: %+v", f.Files[0])
	}
}
