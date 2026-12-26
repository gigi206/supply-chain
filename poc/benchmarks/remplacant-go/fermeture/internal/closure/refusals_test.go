package closure

import (
	"archive/tar"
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
