package closure

import (
	"crypto/sha256"
	"encoding/hex"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"testing"
	"time"

	"closure/internal/common"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// Maven by the real mvn (cadrage-maven-binaire.md; owner's decisions of 14/12/2026: « Outil d'origine », « Mesurer (Reco.) »,
// « M-B' vrai mvn (Reco.) »; design of 16:25:27Z and its additif, rehearsed by MR-1 to MR-5b).

func sum256(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

func mavenEntry(url, sha string) common.Entry {
	p := strings.Split(strings.SplitN(url, "/maven2/", 2)[1], "/")
	g := strings.Join(p[:len(p)-3], ".")
	e, _ := common.NewEntry("maven", g+"/"+p[len(p)-3], p[len(p)-2], "registry",
		common.Opts{URL: common.S(url), Hashes: common.Digests{{Alg: "sha256", Hex: sha}}})
	e.MavenLock = true
	return e
}

func TestIsMavenByMvn(t *testing.T) {
	ok := mavenEntry("https://repo.example/maven2/org/x/a/1.0/a-1.0.jar", strings.Repeat("a", 64))
	generic := ok
	generic.MavenLock = false
	http := ok
	http.URL = common.S("http://repo.example/maven2/org/x/a/1.0/a-1.0.jar")
	gradle := ok
	gradle.URL = common.S("a-1.0.jar")
	for _, c := range []struct {
		n    string
		e    common.Entry
		want bool
	}{{"lockfile.json", ok, true}, {"generic", generic, false}, {"http", http, false}, {"gradle", gradle, false}} {
		if got := IsMavenByMvn(c.e); got != c.want {
			t.Errorf("%s: %v, want %v", c.n, got, c.want)
		}
	}
}

func TestMavenFileOf(t *testing.T) {
	h := strings.Repeat("a", 64)
	f, err := MavenFileOf(mavenEntry("https://repo.example/maven2/org/x/a/1.0/a-1.0-tests.jar", h))
	if err != nil {
		t.Fatal(err)
	}
	if f.Base != "https://repo.example/maven2" || f.Rel != "org/x/a/1.0/a-1.0-tests.jar" || f.Group != "org.x" || f.Artifact != "a" ||
		f.Version != "1.0" || f.Classifier != "tests" || f.Ext != "jar" {
		t.Errorf("parsed %+v", f)
	}
	f, err = MavenFileOf(mavenEntry("https://repo.example/maven2/org/x/a/1.0/a-1.0.pom", h))
	if err != nil || f.Ext != "pom" || f.Classifier != "" {
		t.Errorf("pom: %+v %v", f, err)
	}
	bad := map[string]common.Entry{}
	e := mavenEntry("https://repo.example/maven2/org/x/a/1.0/a-1.0.jar", h)
	e.Name = "org.y/a"
	bad["group other than the address"] = e
	e = mavenEntry("https://repo.example/maven2/org/x/a/1.0/a-1.0.jar", h)
	e.Version = common.S("1.1")
	bad["version other than the address"] = e
	bad["interpolation"] = mavenEntry("https://repo.example/maven2/org/x/a/${env.V}/a-${env.V}.jar", h)
	bad["range"] = mavenEntry("https://repo.example/maven2/org/x/a/[1,2)/a-[1,2).jar", h)
	bad["timestamped snapshot"] = mavenEntry("https://repo.example/maven2/org/x/a/1.0-SNAPSHOT/a-1.0-20240101.123456-1.jar", h)
	bad["dollar in the base"] = mavenEntry("https://repo.example/$x/maven2/org/x/a/1.0/a-1.0.jar", h)
	bad["other extension"] = mavenEntry("https://repo.example/maven2/org/x/a/1.0/a-1.0.zip", h)
	bad["dot-dot"] = mavenEntry("https://repo.example/maven2/org/../a/1.0/a-1.0.jar", h)
	bad["LATEST"] = mavenEntry("https://repo.example/maven2/org/x/a/LATEST/a-LATEST.jar", h)
	bad["RELEASE"] = mavenEntry("https://repo.example/maven2/org/x/a/RELEASE/a-RELEASE.jar", h)
	bad["SNAPSHOT"] = mavenEntry("https://repo.example/maven2/org/x/a/1.0-SNAPSHOT/a-1.0-SNAPSHOT.jar", h)
	for n, e := range bad {
		if _, err := MavenFileOf(e); err == nil {
			t.Errorf("%s: admitted", n)
		}
	}
}

func TestMavenReactor(t *testing.T) {
	var fs []MavenFile
	for _, u := range []string{"org/x/a/1.0/a-1.0.jar", "org/x/a/2.0/a-2.0.jar", "org/x/a/1.0/a-1.0-tests.jar", "org/x/b/3/b-3.pom"} {
		f, err := MavenFileOf(mavenEntry("https://repo.example/maven2/"+u, strings.Repeat("a", 64)))
		if err != nil {
			t.Fatal(err)
		}
		fs = append(fs, f)
	}
	r := MavenReactor(fs)
	var names []string
	for n := range r {
		names = append(names, n)
	}
	sort.Strings(names)
	if strings.Join(names, " ") != "m01/pom.xml m02/pom.xml pom.xml" {
		t.Fatalf("files %v", names)
	}
	if !strings.Contains(r["pom.xml"], "<module>m01</module><module>m02</module>") {
		t.Errorf("root: %s", r["pom.xml"])
	}
	m1, m2 := r["m01/pom.xml"], r["m02/pom.xml"]
	for _, want := range []string{"<version>1.0</version>", "<classifier>tests</classifier>", "<type>pom</type>", "<artifactId>b</artifactId>",
		"<exclusion><groupId>*</groupId><artifactId>*</artifactId></exclusion>"} {
		if !strings.Contains(m1, want) {
			t.Errorf("m01 without %s", want)
		}
	}
	if !strings.Contains(m2, "<version>2.0</version>") || strings.Contains(m2, "<version>1.0</version>") {
		t.Errorf("m02: %s", m2)
	}
	if again := MavenReactor(fs); again["m01/pom.xml"] != m1 {
		t.Errorf("not stable")
	}
}

func TestMavenSums(t *testing.T) {
	a, b := strings.Repeat("a", 64), strings.Repeat("b", 64)
	s, err := MavenSums(map[string]string{"x/1/x-1.jar": a, "y/1/y-1.pom": b}, map[string]string{"x/1/x-1.jar": a, "z/1/z-1.jar": b})
	if err != nil {
		t.Fatal(err)
	}
	if string(s) != a+"  x/1/x-1.jar\n"+b+"  y/1/y-1.pom\n"+b+"  z/1/z-1.jar\n" {
		t.Errorf("sums %q", s)
	}
	if _, err := MavenSums(map[string]string{"x/1/x-1.jar": a}, map[string]string{"x/1/x-1.jar": b}); err == nil {
		t.Errorf("contradiction admitted")
	}
}

func TestMavenPluginList(t *testing.T) {
	l, err := MavenPluginList()
	if err != nil {
		t.Fatal(err)
	}
	b, err := os.ReadFile(filepath.Join("..", "..", "..", "banc", "maven-greffon.sha256"))
	if err != nil {
		t.Fatal(err)
	}
	n := 0
	for _, line := range strings.Split(strings.TrimSpace(string(b)), "\n") {
		x := strings.Fields(line)
		if l[x[1]] != x[0] {
			t.Errorf("%s: embedded %s, bench %s", x[1], l[x[1]], x[0])
		}
		n++
	}
	if n != len(l) || n != 219 {
		t.Errorf("embedded %d, bench %d", len(l), n)
	}
	if _, ok := l["org/apache/maven/plugins/maven-dependency-plugin/"+MavenPluginVersion+"/maven-dependency-plugin-"+MavenPluginVersion+".jar"]; !ok {
		t.Errorf("plugin jar missing from the list")
	}
}

func TestMavenPluginCopy(t *testing.T) {
	from, to := t.TempDir(), t.TempDir()
	list := map[string]string{"g/a/1/a-1.jar": sum256([]byte("jar")), "g/a/1/a-1.pom": sum256([]byte("pom"))}
	os.MkdirAll(filepath.Join(from, "g/a/1"), 0o755)
	os.WriteFile(filepath.Join(from, "g/a/1/a-1.jar"), []byte("jar"), 0o644)
	os.WriteFile(filepath.Join(from, "g/a/1/a-1.pom"), []byte("pom"), 0o644)
	os.WriteFile(filepath.Join(from, "g/a/1/_remote.repositories"), []byte("x"), 0o644)
	if err := mavenPluginCopy(from, filepath.Join(to, "ok"), list); err != nil {
		t.Fatal(err)
	}
	if common.IsRegularFile(filepath.Join(to, "ok", "g/a/1/_remote.repositories")) {
		t.Errorf("_remote.repositories copied")
	}
	os.WriteFile(filepath.Join(from, "g/a/1/a-1.jar"), []byte("changed"), 0o644)
	if err := mavenPluginCopy(from, filepath.Join(to, "changed"), list); err == nil {
		t.Errorf("changed plugin file admitted")
	}
	os.Remove(filepath.Join(from, "g/a/1/a-1.jar"))
	if err := mavenPluginCopy(from, filepath.Join(to, "missing"), list); err == nil {
		t.Errorf("missing plugin file admitted")
	}
}

func TestMavenPathCheck(t *testing.T) {
	if err := MavenPathCheck("/home/u/.cache/x/out-1_2.3@~+"); err != nil {
		t.Errorf("plain path refused: %v", err)
	}
	for _, p := range []string{"/a b", "/a,b", "/a$b", "/a'b", "/a\"b", "/a\\b", "/a`b", "/a\tb", "/a\nb"} {
		if err := MavenPathCheck(p); err == nil {
			t.Errorf("%q admitted", p)
		}
	}
}

func TestMavenSettings(t *testing.T) {
	s, err := MavenSettings("https://repo.example/maven2")
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"<mirrorOf>*</mirrorOf>", "<url>https://repo.example/maven2</url>"} {
		if !strings.Contains(string(s), want) {
			t.Errorf("settings without %s", want)
		}
	}
	for _, b := range []string{"https://repo.example/${env.X}", "https://repo.example/a b", "https://repo.example/<x>", "https://repo.example/a&b", "http://repo.example/m"} {
		if _, err := MavenSettings(b); err == nil {
			t.Errorf("%s admitted", b)
		}
	}
}

func TestMavenEnviron(t *testing.T) {
	t.Setenv("MAVEN_OPTS", "-javaagent:x")
	t.Setenv("MAVEN_ARGS", "-s x")
	t.Setenv("HTTPS_PROXY", "http://127.0.0.1:9")
	got := strings.Join(MavenEnviron("/m/bin", "/j/bin", "", "/h", "/p"), " ")
	// user.home from the JVM option: Java takes it from the accounts base, not from HOME, and Maven reads <user.home>/.m2/extensions.xml
	if got != "PATH=/m/bin:/j/bin:/usr/bin:/bin HOME=/h MAVEN_SKIP_RC=1 MAVEN_BASEDIR=/p MAVEN_OPTS=-Duser.home=/h" {
		t.Errorf("environ %s", got)
	}
	got = strings.Join(MavenEnviron("/m/bin", "/j/bin", "/j", "/h", "/p"), " ")
	if !strings.HasSuffix(got, " JAVA_HOME=/j") {
		t.Errorf("JAVA_HOME not passed: %s", got)
	}
}

func TestMavenArgs(t *testing.T) {
	got := strings.Join(MavenArgs("/s.xml", "/d", "/t", "/sums"), " ")
	want := "-B -ntp -s /s.xml -Dmaven.repo.local=/d -Dmaven.repo.local.tail=/t" +
		" -Daether.artifactResolver.postProcessor.trustedChecksums=true" +
		" -Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256" +
		" -Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true" +
		" -Daether.trustedChecksumsSource.summaryFile=true -Daether.trustedChecksumsSource.summaryFile.basedir=/sums" +
		" -Daether.trustedChecksumsSource.summaryFile.originAware=false" +
		" -Daether.remoteRepositoryFilter.prefixes=false" +
		" org.apache.maven.plugins:maven-dependency-plugin:" + MavenPluginVersion + ":resolve"
	if got != want {
		t.Errorf("args\n%s\nwant\n%s", got, want)
	}
}

func TestMavenMatch(t *testing.T) {
	jar, pom, common2 := []byte("jar"), []byte("pom"), []byte("shared")
	want := map[string]common.Entry{
		"g/a/1/a-1.jar": mavenEntry("https://repo.example/maven2/g/a/1/a-1.jar", sum256(jar)),
		"g/a/1/a-1.pom": mavenEntry("https://repo.example/maven2/g/a/1/a-1.pom", sum256(pom)),
		"g/c/2/c-2.jar": mavenEntry("https://repo.example/maven2/g/c/2/c-2.jar", sum256(common2)),
	}
	mk := func(extra map[string][]byte) (string, string) {
		d, tl := t.TempDir(), t.TempDir()
		for p, b := range map[string][]byte{"g/a/1/a-1.jar": jar, "g/a/1/a-1.pom": pom, "g/a/1/_remote.repositories": []byte("r"),
			"g/a/1/a-1.jar.sha1": []byte("s"), "g/a/1/a-1.pom.md5": []byte("m")} {
			os.MkdirAll(filepath.Dir(filepath.Join(d, p)), 0o755)
			os.WriteFile(filepath.Join(d, p), b, 0o644)
		}
		for p, b := range extra {
			os.MkdirAll(filepath.Dir(filepath.Join(d, p)), 0o755)
			os.WriteFile(filepath.Join(d, p), b, 0o644)
		}
		os.MkdirAll(filepath.Join(tl, "g/c/2"), 0o755)
		os.WriteFile(filepath.Join(tl, "g/c/2/c-2.jar"), common2, 0o644)
		return d, tl
	}
	d, tl := mk(nil)
	r, err := MavenMatch(d, tl, want)
	if err != nil {
		t.Fatal(err)
	}
	if len(r) != 3 || string(r["g/c/2/c-2.jar"].b) != "shared" {
		t.Errorf("matched %d files", len(r))
	}
	for n, extra := range map[string]map[string][]byte{
		"jar in excess":     {"g/z/1/z-1.jar": []byte("z")},
		"lastUpdated":       {"g/a/1/a-1.jar.lastUpdated": []byte("x")},
		"metadata":          {"g/a/maven-metadata-closure.xml": []byte("x")},
		"sum of an unknown": {"g/z/1/z-1.jar.sha1": []byte("x")},
		"changed":           {"g/a/1/a-1.jar": []byte("changed")},
		"resolver-status":   {"g/a/1/resolver-status.properties": []byte("x")},
	} {
		d, tl := mk(extra)
		if _, err := MavenMatch(d, tl, want); err == nil {
			t.Errorf("%s: admitted", n)
		}
	}
	d, tl = mk(nil)
	os.Remove(filepath.Join(tl, "g/c/2/c-2.jar"))
	if _, err := MavenMatch(d, tl, want); err == nil {
		t.Errorf("missing file admitted")
	}
}

func TestFindMaven(t *testing.T) {
	d := t.TempDir()
	mvn := filepath.Join(d, "apache-maven-3.10.2", "bin", "mvn")
	os.MkdirAll(filepath.Dir(mvn), 0o755)
	jh := filepath.Join(d, "jdk")
	os.MkdirAll(filepath.Join(jh, "bin"), 0o755)
	os.WriteFile(filepath.Join(jh, "bin", "java"), []byte("#!/bin/sh\n"), 0o755)
	t.Setenv("JAVA_HOME", jh)
	write := func(v string) {
		// the probe runs in a directory holding an empty .mvn (as the project): Java stops there, and does not search the
		// parents of the output for one (MC1, maven-closure-1: a statx of a parent's .mvn by the probe)
		os.WriteFile(mvn, []byte("#!/bin/sh\n[ -d .mvn ] || { echo 'no .mvn in the probe directory'; exit 1; }\necho 'Apache Maven "+v+" (x)'\necho 'Java version: 27'\n"), 0o755)
	}
	write("3.10.2")
	t.Setenv("CLOSURE_MAVEN", mvn)
	m, javaDir, home, err := FindMaven(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	if m != mvn || javaDir != filepath.Join(jh, "bin") || home != jh {
		t.Errorf("found %s %s %s", m, javaDir, home)
	}
	write("3.9.9")
	if _, _, _, err := FindMaven(t.TempDir()); err == nil || !strings.Contains(err.Error(), "3.9.9") {
		t.Errorf("Maven 3.9.9 admitted: %v", err)
	}
	write("3.10.2")
	t.Setenv("CLOSURE_MAVEN", "apache-maven-3.10.2/bin/mvn")
	if _, _, _, err := FindMaven(t.TempDir()); err == nil {
		t.Errorf("relative CLOSURE_MAVEN admitted")
	}
	shim := filepath.Join(d, "shims", "mvn")
	os.MkdirAll(filepath.Dir(shim), 0o755)
	os.WriteFile(filepath.Join(d, "mise"), []byte("#!/bin/sh\n"), 0o755)
	os.Symlink(filepath.Join(d, "mise"), shim)
	t.Setenv("CLOSURE_MAVEN", shim)
	if _, _, _, err := FindMaven(t.TempDir()); err == nil {
		t.Errorf("mise shim admitted")
	}
}

func TestReadMarksMaven(t *testing.T) {
	src := t.TempDir()
	h := strings.Repeat("a", 64)
	os.WriteFile(filepath.Join(src, "lockfile.json"), []byte(`{"groupId": "p", "artifactId": "p", "version": "1", "lockFileVersion": 1,
 "pom": {"groupId": "p", "artifactId": "p", "version": "1"},
 "dependencies": [{"groupId": "g", "artifactId": "a", "version": "1", "checksumAlgorithm": "SHA-256", "checksum": "`+h+`",
   "resolved": "https://repo.example/maven2/g/a/1/a-1.jar", "scope": "compile", "children": []}],
 "mavenPlugins": [], "mavenExtensions": [], "boms": []}`), 0o644)
	p, err := Read(src, []lockfiles.Package{{Type: "maven", Path: "."}})
	if err != nil {
		t.Fatal(err)
	}
	n := 0
	for _, e := range p.Entries {
		if e.Source != "registry" {
			continue
		}
		n++
		if !e.MavenLock {
			t.Errorf("%s not marked", common.Val(e.URL))
		}
	}
	if n != 2 { // the jar and its derived .pom
		t.Errorf("%d registry entries", n)
	}
}

func TestFetchMaven(t *testing.T) {
	jar, pom := []byte("jar bytes"), []byte("<project/>")
	src := t.TempDir()
	ju, pu := "https://repo.maven.apache.org/maven2/g/a/1/a-1.jar", "https://repo.maven.apache.org/maven2/g/a/1/a-1.pom" // a reviewed host
	os.WriteFile(filepath.Join(src, "lockfile.json"), []byte(`{"groupId": "p", "artifactId": "p", "version": "1", "lockFileVersion": 1,
 "pom": {"groupId": "p", "artifactId": "p", "version": "1"},
 "dependencies": [{"groupId": "g", "artifactId": "a", "version": "1", "checksumAlgorithm": "SHA-256", "checksum": "`+sum256(jar)+`",
   "resolved": "`+ju+`", "scope": "compile", "children": []}],
 "mavenPlugins": [], "mavenExtensions": [], "boms": []}`), 0o644)
	sup := map[string]common.Digests{pu: {{Alg: "sha256", Hex: sum256(pom)}}}
	outName := "output"
	run := func(sup map[string]common.Digests, files map[string][]byte) (*Result, string, bool) {
		called := false
		testMavenRunner = func(depot string, want map[string]common.Entry) error {
			called = true
			for p, b := range files {
				os.MkdirAll(filepath.Dir(filepath.Join(depot, p)), 0o755)
				if err := os.WriteFile(filepath.Join(depot, p), b, 0o644); err != nil {
					return err
				}
			}
			return nil
		}
		t.Cleanup(func() { testMavenRunner = nil })
		out := filepath.Join(t.TempDir(), outName)
		r, err := Fetch(src, out, []lockfiles.Package{{Type: "maven", Path: "."}}, Options{Supplement: sup, Net: falsy{network.New(nil), nil}, Date: time.Unix(0, 0)})
		if err != nil {
			t.Fatal(err)
		}
		if common.IsDirectory(filepath.Join(out, ".tmp-maven")) {
			t.Errorf(".tmp-maven left")
		}
		return r, out, called
	}
	good := map[string][]byte{"g/a/1/a-1.jar": jar, "g/a/1/a-1.pom": pom, "g/a/1/_remote.repositories": []byte("r")}
	r, out, _ := run(sup, good)
	if len(r.F.Refusal) != 0 {
		t.Fatalf("refusals: %+v", r.F.Refusal)
	}
	for p, b := range map[string][]byte{"deps/maven/g/a/1/a-1.jar": jar, "deps/maven/g/a/1/a-1.pom": pom} {
		if got, err := os.ReadFile(filepath.Join(out, p)); err != nil || string(got) != string(b) {
			t.Errorf("%s: %q %v", p, got, err)
		}
	}
	changed := map[string][]byte{"g/a/1/a-1.jar": []byte("changed"), "g/a/1/a-1.pom": pom}
	if r, _, _ = run(sup, changed); len(r.F.RefusedEntries) != 2 {
		t.Errorf("changed jar: refused %+v", r.F.Refusal)
	}
	extra := map[string][]byte{"g/a/1/a-1.jar": jar, "g/a/1/a-1.pom": pom, "g/z/1/z-1.jar": []byte("z")}
	if r, _, _ = run(sup, extra); len(r.F.RefusedEntries) != 2 {
		t.Errorf("file in excess: refused %+v", r.F.Refusal)
	}
	r, _, called := run(nil, good)
	if called || len(r.F.Refusal) == 0 {
		t.Errorf("derived .pom without supplement: mvn called %v, refusals %+v", called, r.F.Refusal)
	}
	// a second repository base in the same lockfile.json, then a SHA-1 alone: refused before mvn
	lock, _ := os.ReadFile(filepath.Join(src, "lockfile.json"))
	ou := "https://repo1.maven.org/maven2/g/b/2/b-2.jar"
	two := strings.Replace(string(lock), `"children": []}]`, `"children": []}, {"groupId": "g", "artifactId": "b", "version": "2",
   "checksumAlgorithm": "SHA-256", "checksum": "`+sum256([]byte("b"))+`", "resolved": "`+ou+`", "scope": "compile", "children": []}]`, 1)
	os.WriteFile(filepath.Join(src, "lockfile.json"), []byte(two), 0o644)
	sup2 := map[string]common.Digests{pu: sup[pu], "https://repo1.maven.org/maven2/g/b/2/b-2.pom": {{Alg: "sha256", Hex: sum256([]byte("bp"))}}}
	if r, _, called = run(sup2, good); called || len(r.F.Refusal) == 0 || !strings.Contains(r.F.Refusal[0].Reason+r.F.Refusal[len(r.F.Refusal)-1].Reason, "several repositories") {
		t.Errorf("two bases: mvn called %v, refusals %+v", called, r.F.Refusal)
	}
	sha1 := strings.Replace(string(lock), `"checksumAlgorithm": "SHA-256", "checksum": "`+sum256(jar)+`"`, `"checksumAlgorithm": "SHA-1", "checksum": "`+strings.Repeat("a", 40)+`"`, 1)
	os.WriteFile(filepath.Join(src, "lockfile.json"), []byte(sha1), 0o644)
	if r, _, called = run(sup, good); called || len(r.F.Refusal) == 0 {
		t.Errorf("SHA-1 alone: mvn called %v, refusals %+v", called, r.F.Refusal)
	}
	os.WriteFile(filepath.Join(src, "lockfile.json"), lock, 0o644)
	// an output under "a b,c": bin/mvn splits MAVEN_OPTS on blanks, the tail is a list split on commas (measured on 18/12/2026:
	// « Could not find or load main class b,c… » in the probe): refused before the probe, with a clear reason
	outName = "a b,c"
	if r, _, called = run(sup, good); called || len(r.F.Refusal) == 0 || !strings.Contains(r.F.Refusal[0].Reason, "output path") {
		t.Errorf("output under a b,c: mvn called %v, refusals %+v", called, r.F.Refusal)
	}
}
