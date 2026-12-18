package closure

// Maven by the real mvn (cadrage-maven-binaire.md and verdicts-maven-binaire.md; owner's decisions of 14/12/2026: « Maven à sec
// (Reco.) », « Outil d'origine », « Mesurer (Reco.) », « M-B' vrai mvn (Reco.) »; design of 16:25:27Z and its additif, rehearsed
// by MR-1 to MR-5b). closure no longer downloads the files of a maven-lockfile lockfile.json (and their derived .pom): Maven 3.10
// does, once per package, with maven-dependency-plugin 3.11.0 pinned (its 219 files, listed in maven-plugin.sha256, copied from
// CLOSURE_MAVEN_PLUGINS and controlled), on a synthetic project written by closure; then closure controls every file:
//   - gates before mvn: the rules of the entries in launch (supplement for the derived .pom, reviewed list), a SHA-256 for every
//     expected file, coordinates of [A-Za-z0-9._-] equal to the address (no ${…} nor range: Maven interpolates, MR-5), one
//     repository base per package, a base without $, blank, <, > nor &;
//   - mvn runs in <output>/.tmp-maven (0700, removed after): a reactor of pom modules, one dependency per file with the exclusion
//     *:* (the k-th version of a coordinate in module k), an empty .mvn at its root (MR-1: no search of a parent's .mvn), a
//     settings.xml with one mirror (mirrorOf *) to the base, a fresh local repository, the plugin as a tail repository, the
//     trusted checksums of every expected file and of the plugin (failIfMissing): Maven refuses a changed or unlisted file;
//   - the whole environment of MavenEnviron (MAVEN_SKIP_RC, MAVEN_BASEDIR, a new HOME, PATH of mvn, java, /usr/bin and /bin);
//   - after mvn: no file in the local repository but the expected .jar and .pom, their .sha1 and .md5 and _remote.repositories
//     (MR-3); every expected file there, or in the plugin's copy (paths shared with the plugin), verified by digest.Verify; then
//     written where closure wrote it before (deps/maven), with the same address, proof and PURLs.
// Named gaps: redirections followed by Java without closure's check (N); SSL_CERT_FILE no longer read (Java's own store); the files
// shared with the plugin come from its pull, not from the lockfile's repository; no proxy nor credentials for Maven (as Hermeto).

import (
	"bytes"
	"context"
	_ "embed"
	"errors"
	"fmt"
	"io/fs"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
)

// MavenPluginVersion is the pinned maven-dependency-plugin (pulled once on 14/12/2026, banc/maven_greffon.sh).
const MavenPluginVersion = "3.11.0"

// mavenVersionPrefix: only Maven 3.10 is measured (3.10.2).
const mavenVersionPrefix = "3.10."

//go:embed maven-plugin.sha256
var mavenPluginSums string

// IsMavenByMvn: a file of a maven-lockfile lockfile.json (or its derived .pom) by https, that the real mvn downloads; closure
// only applies the rules of the entries to it in launch. Generic (artifacts.lock.yaml) and Gradle entries are not concerned.
func IsMavenByMvn(e common.Entry) bool {
	return e.MavenLock && e.Type == "maven" && e.Source == "registry" && strings.HasPrefix(common.Val(e.URL), "https://")
}

// MavenFile is a file of the lockfile as Maven names it: the repository base, the path under it and its coordinates.
type MavenFile struct{ Base, Rel, Group, Artifact, Version, Classifier, Ext string }

var reMavenSegment = regexp.MustCompile(`^[A-Za-z0-9._-]+$`)

func mavenSegment(s string) bool { return reMavenSegment.MatchString(s) && s != "." && s != ".." }

// mavenBase refuses a repository base Maven would interpolate or that settings.xml could not hold plainly.
func mavenBase(b string) error {
	u, err := url.Parse(b)
	if err != nil || u.Scheme != "https" || u.Host == "" || u.RawQuery != "" || u.Fragment != "" || u.User != nil ||
		strings.ContainsAny(b, "$<>&\"'\\") || strings.IndexFunc(b, func(r rune) bool { return r <= ' ' || r == 0x7f }) >= 0 {
		return common.Refuse("maven: repository base not in a plain https form: %s", common.ReprStr(b))
	}
	return nil
}

// MavenFileOf reads the coordinates of an entry from its address and refuses any that Maven would interpret (MR-5) or that
// disagree with the lockfile's groupId, artifactId and version.
func MavenFileOf(e common.Entry) (MavenFile, error) {
	u := common.Val(e.URL)
	g, a, _ := strings.Cut(e.Name, "/")
	v := common.Val(e.Version)
	bad := func() (MavenFile, error) {
		return MavenFile{}, common.Refuse("maven: %s: coordinates not in a plain form, or other than the address %s", common.Purl(e), common.ReprStr(u))
	}
	if v == "LATEST" || v == "RELEASE" || strings.HasSuffix(v, "-SNAPSHOT") {
		return MavenFile{}, common.Refuse("maven: %s: version %s resolved by Maven from metadata, not admitted", common.Purl(e), common.ReprStr(v))
	}
	gp := strings.Split(g, ".")
	for _, s := range append(gp, a, v) {
		if !mavenSegment(s) {
			return bad()
		}
	}
	sfx := "/" + strings.Join(gp, "/") + "/" + a + "/" + v + "/"
	i := strings.LastIndex(u, sfx)
	if i < 0 {
		return bad()
	}
	base, file := u[:i], u[i+len(sfx):]
	if err := mavenBase(base); err != nil {
		return MavenFile{}, err
	}
	if !mavenSegment(file) || !strings.HasPrefix(file, a+"-"+v) {
		return MavenFile{}, common.Refuse("maven: %s: unreadable file name %s (a timestamped SNAPSHOT is not admitted)", common.Purl(e), common.ReprStr(file))
	}
	rest := file[len(a+"-"+v):]
	f := MavenFile{Base: base, Rel: strings.Join(gp, "/") + "/" + a + "/" + v + "/" + file, Group: g, Artifact: a, Version: v}
	for _, x := range []string{"jar", "pom"} {
		switch {
		case rest == "."+x:
			f.Ext = x
		case strings.HasPrefix(rest, "-") && strings.HasSuffix(rest, "."+x) && mavenSegment(rest[1:len(rest)-len(x)-1]):
			f.Ext, f.Classifier = x, rest[1:len(rest)-len(x)-1]
		}
	}
	if f.Ext == "" {
		return MavenFile{}, common.Refuse("maven: %s: unreadable file name %s (.jar or .pom expected)", common.Purl(e), common.ReprStr(file))
	}
	return f, nil
}

// MavenReactor writes the synthetic project (port of banc/maven_synthetique.py): a root pom and modules m01…mNN of packaging pom,
// one dependency per file with the exclusion *:*, the k-th version (sorted) of a group:artifact:type:classifier in module k.
func MavenReactor(fs []MavenFile) map[string]string {
	type key struct{ g, a, t, c string }
	vs := map[key]map[string]bool{}
	for _, f := range fs {
		k := key{f.Group, f.Artifact, f.Ext, f.Classifier}
		if vs[k] == nil {
			vs[k] = map[string]bool{}
		}
		vs[k][f.Version] = true
	}
	keys := make([]key, 0, len(vs))
	for k := range vs {
		keys = append(keys, k)
	}
	sort.Slice(keys, func(i, j int) bool {
		a, b := keys[i], keys[j]
		if a.g != b.g {
			return a.g < b.g
		}
		if a.a != b.a {
			return a.a < b.a
		}
		if a.t != b.t {
			return a.t < b.t
		}
		return a.c < b.c
	})
	var modules [][]string
	for _, k := range keys {
		var l []string
		for v := range vs[k] {
			l = append(l, v)
		}
		sort.Strings(l)
		for i, v := range l {
			for len(modules) <= i {
				modules = append(modules, nil)
			}
			d := "<dependency><groupId>" + k.g + "</groupId><artifactId>" + k.a + "</artifactId><version>" + v + "</version>"
			if k.t != "jar" {
				d += "<type>" + k.t + "</type>"
			}
			if k.c != "" {
				d += "<classifier>" + k.c + "</classifier>"
			}
			modules[i] = append(modules[i], d+"<exclusions><exclusion><groupId>*</groupId><artifactId>*</artifactId></exclusion></exclusions></dependency>")
		}
	}
	head := `<project xmlns="http://maven.apache.org/POM/4.0.0"><modelVersion>4.0.0</modelVersion><groupId>closure.synthetique</groupId>`
	r := map[string]string{}
	var mods strings.Builder
	for i, deps := range modules {
		n := fmt.Sprintf("m%02d", i+1)
		mods.WriteString("<module>" + n + "</module>")
		r[n+"/pom.xml"] = head + "<artifactId>" + n + "</artifactId><version>0</version><packaging>pom</packaging><dependencies>" +
			strings.Join(deps, "") + "</dependencies></project>\n"
	}
	r["pom.xml"] = head + "<artifactId>racine</artifactId><version>0</version><packaging>pom</packaging><modules>" + mods.String() +
		"</modules></project>\n"
	return r
}

// MavenSums writes the trusted checksums (summaryFile form, "<sha256>  <path>"), deduplicated: two values for one path refuse.
func MavenSums(want, plugin map[string]string) ([]byte, error) {
	all := map[string]string{}
	for _, m := range []map[string]string{want, plugin} {
		for p, h := range m {
			if o, ok := all[p]; ok && o != h {
				return nil, common.Refuse("maven: two SHA-256 for %s (the lockfile or supplement, and the pinned plugin)", p)
			}
			all[p] = h
		}
	}
	ps := make([]string, 0, len(all))
	for p := range all {
		ps = append(ps, p)
	}
	sort.Strings(ps)
	var b bytes.Buffer
	for _, p := range ps {
		b.WriteString(all[p] + "  " + p + "\n")
	}
	return b.Bytes(), nil
}

// MavenPluginList reads the embedded list of the pinned plugin's files (path -> sha256).
func MavenPluginList() (map[string]string, error) {
	r := map[string]string{}
	for _, l := range strings.Split(strings.TrimSpace(mavenPluginSums), "\n") {
		x := strings.Fields(l)
		if len(x) != 2 || len(x[0]) != 64 {
			return nil, fmt.Errorf("maven-plugin.sha256: unreadable line %q", l)
		}
		r[x[1]] = x[0]
	}
	return r, nil
}

// mavenPluginCopy copies the listed files of the plugin from the caller's repository and controls each against the list.
func mavenPluginCopy(from, to string, list map[string]string) error {
	ps := make([]string, 0, len(list))
	for p := range list {
		ps = append(ps, p)
	}
	sort.Strings(ps)
	for _, p := range ps {
		s := filepath.Join(from, filepath.FromSlash(p))
		if !common.IsRegularFile(s) {
			return common.Refuse("maven: %s missing from CLOSURE_MAVEN_PLUGINS (maven-dependency-plugin %s)", p, MavenPluginVersion)
		}
		b, err := os.ReadFile(s)
		if err != nil {
			return err
		}
		if digest.SHA256(b) != list[p] {
			return common.Refuse("maven: %s of CLOSURE_MAVEN_PLUGINS differs from the pinned list", p)
		}
		d := filepath.Join(to, filepath.FromSlash(p))
		if err := os.MkdirAll(filepath.Dir(d), 0o700); err != nil {
			return err
		}
		if err := os.WriteFile(d, b, 0o644); err != nil {
			return err
		}
	}
	return nil
}

// MavenSettings is the settings.xml of the run: one mirror for every repository, to the lockfile's base.
func MavenSettings(base string) ([]byte, error) {
	if err := mavenBase(base); err != nil {
		return nil, err
	}
	return []byte(`<settings xmlns="http://maven.apache.org/SETTINGS/1.2.0"><mirrors><mirror><id>closure</id><mirrorOf>*</mirrorOf><url>` +
		base + "</url></mirror></mirrors></settings>\n"), nil
}

// MavenEnviron is the whole environment of mvn (design, section 4): nothing of the caller's but JAVA_HOME when it is set. Java
// takes user.home from the accounts base, not from HOME, and Maven reads <user.home>/.m2/extensions.xml and toolchains.xml
// (measured on 14/12/2026): user.home is set to the new HOME by MAVEN_OPTS, the only JVM option.
func MavenEnviron(mvnDir, javaDir, javaHome, home, basedir string) []string {
	r := []string{"PATH=" + mvnDir + ":" + javaDir + ":/usr/bin:/bin", "HOME=" + home, "MAVEN_SKIP_RC=1", "MAVEN_BASEDIR=" + basedir,
		"MAVEN_OPTS=-Duser.home=" + home}
	if javaHome != "" {
		r = append(r, "JAVA_HOME="+javaHome)
	}
	return r
}

// MavenArgs is mvn's command (design, section 4).
func MavenArgs(settings, depot, tail, sums string) []string {
	return []string{"-B", "-ntp", "-s", settings, "-Dmaven.repo.local=" + depot, "-Dmaven.repo.local.tail=" + tail,
		"-Daether.artifactResolver.postProcessor.trustedChecksums=true",
		"-Daether.artifactResolver.postProcessor.trustedChecksums.checksumAlgorithms=SHA-256",
		"-Daether.artifactResolver.postProcessor.trustedChecksums.failIfMissing=true",
		"-Daether.trustedChecksumsSource.summaryFile=true", "-Daether.trustedChecksumsSource.summaryFile.basedir=" + sums,
		"-Daether.trustedChecksumsSource.summaryFile.originAware=false",
		"-Daether.remoteRepositoryFilter.prefixes=false", // no .meta/prefixes request, a file outside the lockfile (pull of 14/12/2026)
		"org.apache.maven.plugins:maven-dependency-plugin:" + MavenPluginVersion + ":resolve"}
}

// MavenMatch controls Maven's local repository (all or nothing): only the expected .jar and .pom, their .sha1 and .md5 and
// _remote.repositories (MR-3); every expected file in it or in the plugin's copy, verified by digest.Verify.
func MavenMatch(depot, tail string, want map[string]common.Entry) (map[string]npmFile, error) {
	err := filepath.WalkDir(depot, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			return nil
		}
		rel, _ := filepath.Rel(depot, p)
		rel = filepath.ToSlash(rel)
		if !d.Type().IsRegular() {
			return common.Refuse("maven: %s in Maven's repository is not a regular file", common.ReprStr(rel))
		}
		switch {
		case d.Name() == "_remote.repositories":
		case strings.HasSuffix(rel, ".sha1") && want[strings.TrimSuffix(rel, ".sha1")].URL != nil:
		case strings.HasSuffix(rel, ".md5") && want[strings.TrimSuffix(rel, ".md5")].URL != nil:
		case want[rel].URL != nil:
		default:
			return common.Refuse("maven: unexpected file %s in Maven's repository", common.ReprStr(rel))
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	r := map[string]npmFile{}
	for rel, e := range want {
		var b []byte
		for _, d := range []string{depot, tail} {
			if p := filepath.Join(d, filepath.FromSlash(rel)); common.IsRegularFile(p) {
				if b, err = os.ReadFile(p); err != nil {
					return nil, err
				}
				break
			}
		}
		if b == nil {
			return nil, common.Refuse("maven: %s missing from Maven's repository (%s)", rel, common.Val(e.URL))
		}
		proof, err := digest.Verify(b, e.Hashes)
		if err != nil {
			return nil, common.Refuse("maven: %s (%s): %v", rel, common.Val(e.URL), err)
		}
		r[rel] = npmFile{b: b, proof: proof}
	}
	return r, nil
}

// MavenPathCheck refuses an output path that mvn cannot be given: bin/mvn expands MAVEN_OPTS (user.home) without quotes and
// splits it on blanks, maven.repo.local.tail is a list split on commas (an output under "a b,c" made the probe fail with
// « Could not find or load main class b,c… », 18/12/2026); $, quotes, backslash, backquote and control characters refused too.
func MavenPathCheck(p string) error {
	if strings.ContainsAny(p, " ,$\"'\\`") || strings.IndexFunc(p, func(r rune) bool { return r < ' ' || r == 0x7f }) >= 0 {
		return common.Refuse("maven: the output path %s holds a blank, a comma or a character Maven's launcher would interpret: place the output elsewhere", common.ReprStr(p))
	}
	return nil
}

var reMavenVersion = regexp.MustCompile(`(?m)^Apache Maven (\S+)`)

// FindMaven returns mvn (CLOSURE_MAVEN, absolute, or the PATH's, resolved; it must be bin/mvn of an apache-maven-* directory:
// mise's shim is refused), java's directory (JAVA_HOME/bin when JAVA_HOME is set, otherwise the PATH's java, resolved) and
// JAVA_HOME; then probes mvn -v, in an empty directory with the run's environment: Maven 3.10 only.
func FindMaven(tmp string) (string, string, string, error) {
	p := os.Getenv("CLOSURE_MAVEN")
	if p != "" && !filepath.IsAbs(p) {
		return "", "", "", common.Refuse("maven: CLOSURE_MAVEN is not an absolute path: %s", p)
	}
	if p == "" {
		var err error
		if p, err = exec.LookPath("mvn"); err != nil {
			return "", "", "", common.Refuse("maven: mvn not found in PATH (or CLOSURE_MAVEN)")
		}
	}
	a, err := filepath.Abs(p)
	if err != nil {
		return "", "", "", err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return "", "", "", common.Refuse("maven: %s: %v", a, err)
	}
	if filepath.Base(r) != "mvn" || filepath.Base(filepath.Dir(r)) != "bin" || !strings.HasPrefix(filepath.Base(filepath.Dir(filepath.Dir(r))), "apache-maven-") {
		return "", "", "", common.Refuse("maven: %s leads to %s, which is not bin/mvn of an apache-maven-* directory (mise shim?)", a, r)
	}
	javaHome, javaDir := os.Getenv("JAVA_HOME"), ""
	if javaHome != "" {
		if !filepath.IsAbs(javaHome) || !common.IsRegularFile(filepath.Join(javaHome, "bin", "java")) {
			return "", "", "", common.Refuse("maven: JAVA_HOME %s has no bin/java (an absolute path is required)", javaHome)
		}
		javaDir = filepath.Join(javaHome, "bin")
	} else {
		j, err := exec.LookPath("java")
		if err != nil {
			return "", "", "", common.Refuse("maven: java not found in PATH (or JAVA_HOME)")
		}
		if j, err = filepath.EvalSymlinks(j); err != nil {
			return "", "", "", common.Refuse("maven: java: %v", err)
		}
		javaDir = filepath.Dir(j)
	}
	// an empty .mvn in the probe directory, as in the project (MR-1): Java stops there instead of searching the output's parents
	// for one (MC1 of maven-closure-1: one statx of a parent's .mvn, by the probe)
	probe, home := filepath.Join(tmp, "probe"), filepath.Join(tmp, "probe-home")
	for _, d := range []string{filepath.Join(probe, ".mvn"), home} {
		if err := os.MkdirAll(d, 0o700); err != nil {
			return "", "", "", err
		}
	}
	defer removeAll(probe)
	defer removeAll(home)
	out, err := mvnCmd(r, probe, MavenEnviron(filepath.Dir(r), javaDir, javaHome, home, probe), 120*time.Second, "-v")
	m := reMavenVersion.FindStringSubmatch(out)
	if err != nil || m == nil || !strings.HasPrefix(m[1], mavenVersionPrefix) {
		v := "?"
		if m != nil {
			v = m[1]
		}
		return "", "", "", common.Refuse("maven: Maven %s found by %s, %sx expected: %s", v, r, mavenVersionPrefix, tail(strings.TrimSpace(out), 300))
	}
	return r, javaDir, javaHome, nil
}

// mvnCmd runs mvn <args> in dir with the whole environment env, stdin on /dev/null; it returns the output. bin/mvn ends with
// exec of java (l. 340 of 3.10.2): stopping it stops the JVM.
func mvnCmd(mvn, dir string, env []string, limit time.Duration, args ...string) (string, error) {
	limitCoreDumps()
	ctx, cancel := context.WithTimeout(context.Background(), limit)
	defer cancel()
	c := exec.CommandContext(ctx, mvn, args...)
	c.Dir, c.Env = dir, env
	var b bytes.Buffer
	c.Stdout, c.Stderr = &b, &b
	err := c.Run()
	if ctx.Err() != nil {
		err = fmt.Errorf("stopped after %v", limit)
	}
	return b.String(), err
}

// mavenErrors keeps the useful [ERROR] lines of mvn's output (the reason of a refusal).
func mavenErrors(out string) string {
	var r []string
	for _, l := range strings.Split(out, "\n") {
		if !strings.HasPrefix(l, "[ERROR]") {
			continue
		}
		t := strings.TrimSpace(strings.TrimPrefix(l, "[ERROR]"))
		if t == "" || strings.Contains(t, "BUILD FAILURE") || strings.Contains(t, "FAILURE [") || strings.Contains(t, "-e switch") ||
			strings.Contains(t, "-X switch") || strings.Contains(t, "[Help") || strings.HasPrefix(t, "For more information") || strings.HasPrefix(t, "http") {
			continue
		}
		r = append(r, t)
	}
	return tail(strings.Join(r, " | "), 1500)
}

// mavenRun is the outcome of mavenDownloads.
type mavenRun struct {
	done   map[string]common.Entry // address -> the entry as written
	failed map[string]string       // address of the entries of a refused package -> the package's refusal
}

// testMavenRunner stands for mvn in the unit tests of Fetch; nil otherwise. It gets the local repository and the expected files,
// and fills the repository as mvn would.
var testMavenRunner func(depot string, want map[string]common.Entry) error

// mavenDownloads runs mvn for every maven package of the request and writes the files that pass the controls. byURL holds the
// launched entries downloaded by mvn (rules of the entries applied), by address.
func (f *Closure) mavenDownloads(src string, packages []lockfiles.Package, byURL map[string]common.Entry, o Options) (mavenRun, error) {
	res := mavenRun{done: map[string]common.Entry{}, failed: map[string]string{}}
	tmpRoot := filepath.Join(f.Output, ".tmp-maven")
	defer removeAll(tmpRoot)
	var mvn, javaDir, javaHome string
	var plugin map[string]string
	n := 0
	for _, pk := range packages {
		if pk.Type != "maven" && pk.Type != "x-maven" {
			continue
		}
		l, err := lockfiles.Readers[pk.Type](src, pk.Path, pk.Options)
		if err != nil {
			return res, err
		}
		d, err := derivedPoms(l.Entries)
		if err != nil {
			return res, err
		}
		mainPurl := "maven " + pk.Path
		var mine []common.Entry
		gated := false
		seen := map[string]bool{}
		for _, e := range append(l.Entries, d...) {
			if e.Source == "local" {
				mainPurl = common.Purl(e)
				continue
			}
			u := common.Val(e.URL)
			if e.Type != "maven" || e.Source != "registry" || !strings.HasPrefix(u, "https://") || seen[u] {
				continue
			}
			seen[u] = true
			x, ok := byURL[u]
			if !ok {
				gated = true // refused by the rules of the entries (a derived .pom without supplement, the reviewed list…)
				continue
			}
			mine = append(mine, x)
		}
		if len(mine) == 0 && !gated {
			continue
		}
		why := ""
		leaveOut := func() {
			for _, e := range mine {
				res.failed[common.Val(e.URL)] = fmt.Sprintf("maven: package %s refused: %s", mainPurl, why)
			}
		}
		if gated {
			why = "another entry of the lockfile.json is refused, mvn did not run"
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		abs, err := filepath.Abs(tmpRoot)
		if err != nil {
			return res, err
		}
		if err := MavenPathCheck(abs); err != nil {
			why = err.Error()
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		if err := os.MkdirAll(tmpRoot, 0o700); err != nil {
			return res, err
		}
		if err := os.Chmod(tmpRoot, 0o700); err != nil {
			return res, err
		}
		tmp := filepath.Join(tmpRoot, fmt.Sprint(n))
		n++
		if testMavenRunner == nil && mvn == "" {
			if err := os.MkdirAll(tmp, 0o700); err != nil {
				return res, err
			}
			mvn, javaDir, javaHome, err = FindMaven(tmp)
			if err == nil {
				plugin, err = MavenPluginList()
				if err == nil && (os.Getenv("CLOSURE_MAVEN_PLUGINS") == "" || !filepath.IsAbs(os.Getenv("CLOSURE_MAVEN_PLUGINS"))) {
					err = common.Refuse("maven: CLOSURE_MAVEN_PLUGINS (absolute path of a repository holding maven-dependency-plugin %s and its dependencies) is not given", MavenPluginVersion)
				}
			}
			if err != nil {
				mvn = ""
				var r *common.Refusal
				if !errors.As(err, &r) {
					return res, err
				}
				why = err.Error()
				f.refuse(mainPurl, why)
				leaveOut()
				continue
			}
		}
		files, err := f.runMaven(src, pk, tmp, mvn, javaDir, javaHome, plugin, mine, o)
		removeAll(tmp)
		if err != nil {
			var r *common.Refusal
			if !errors.As(err, &r) {
				return res, err
			}
			why = err.Error()
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		var placed []common.Entry
		for _, e := range mine {
			mf, _ := MavenFileOf(e)
			s, err := f.writeEntry(e, mavenRel(e), files[mf.Rel].b, common.Val(e.URL), files[mf.Rel].proof)
			if err != nil {
				why = err.Error()
				break
			}
			placed = append(placed, e)
			res.done[common.Val(e.URL)] = s
		}
		if why != "" {
			for _, e := range placed {
				delete(res.done, common.Val(e.URL))
			}
			f.refuse(mainPurl, why)
			leaveOut()
		}
	}
	return res, nil
}

// runMaven applies the gates, writes the synthetic project, runs mvn once and returns the controlled files, by path under the
// repository; any failure refuses the package.
func (f *Closure) runMaven(src string, pk lockfiles.Package, tmp, mvn, javaDir, javaHome string, plugin map[string]string, mine []common.Entry, o Options) (map[string]npmFile, error) {
	project, depot, tailDir, sums, home := filepath.Join(tmp, "project"), filepath.Join(tmp, "repository"), filepath.Join(tmp, "plugin"),
		filepath.Join(tmp, "sums"), filepath.Join(tmp, "home")
	for _, d := range []string{filepath.Join(project, ".mvn"), depot, tailDir, sums, home} {
		if err := os.MkdirAll(d, 0o700); err != nil {
			return nil, err
		}
	}
	var mfs []MavenFile
	want := map[string]common.Entry{}
	shas := map[string]string{}
	base := ""
	for _, e := range mine {
		mf, err := MavenFileOf(e)
		if err != nil {
			return nil, err
		}
		if r, shared := f.shared[mavenRel(e)]; shared {
			return nil, common.Refuse("%s", r) // path shared with another entry of the request (chapter C13), refused before mvn
		}
		if base == "" {
			base = mf.Base
		} else if mf.Base != base {
			return nil, common.Refuse("maven: several repositories in one lockfile.json (%s and %s): one mirror serves one", base, mf.Base)
		}
		h, ok := e.Hashes.Get("sha256")
		if !ok {
			return nil, common.Refuse("maven: %s: no SHA-256 (the lockfile's, or the supplement's for a derived .pom)", common.Val(e.URL))
		}
		if o, ok := shas[mf.Rel]; ok && o != h {
			return nil, common.Refuse("maven: two SHA-256 for %s", mf.Rel)
		}
		shas[mf.Rel] = h
		if _, ok := want[mf.Rel]; !ok {
			mfs = append(mfs, mf)
		}
		want[mf.Rel] = e
	}
	settings, err := MavenSettings(base)
	if err != nil {
		return nil, err
	}
	for p, c := range MavenReactor(mfs) {
		d := filepath.Join(project, filepath.FromSlash(p))
		if err := os.MkdirAll(filepath.Dir(d), 0o700); err != nil {
			return nil, err
		}
		if err := os.WriteFile(d, []byte(c), 0o644); err != nil {
			return nil, err
		}
	}
	if testMavenRunner != nil {
		if err := testMavenRunner(depot, want); err != nil {
			return nil, err
		}
		return MavenMatch(depot, tailDir, want)
	}
	if err := mavenPluginCopy(os.Getenv("CLOSURE_MAVEN_PLUGINS"), tailDir, plugin); err != nil {
		return nil, err
	}
	s, err := MavenSums(shas, plugin)
	if err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(sums, "checksums.sha256"), s, 0o644); err != nil {
		return nil, err
	}
	sf := filepath.Join(tmp, "settings.xml")
	if err := os.WriteFile(sf, settings, 0o644); err != nil {
		return nil, err
	}
	out, err := mvnCmd(mvn, project, MavenEnviron(filepath.Dir(mvn), javaDir, javaHome, home, project), 1800*time.Second, MavenArgs(sf, depot, tailDir, sums)...)
	if err != nil {
		return nil, common.Refuse("maven: mvn failed (%v): %s", err, strings.ReplaceAll(mavenErrors(out), tmp, "<tmp>"))
	}
	if o.Log != nil {
		o.Log(fmt.Sprintf("maven: %s, mvn with maven-dependency-plugin %s, %d files for mvn", common.PosixRelative(src, filepath.Join(src, pk.Path)), MavenPluginVersion, len(want)))
	}
	return MavenMatch(depot, tailDir, want)
}
