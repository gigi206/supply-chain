package closure

// yarn 1 by the real yarn (cadrage-yarn1-binaire.md and verdicts-yarn1-binaire.md; owner's decisions of 11/12/2026: « yarn 1
// (Reco.) », « corepack (Reco.) », « closure clone (Reco.) », « Refuser l'ancêtre (Reco.) », « Forme actuelle (Reco.) »; design of
// 18:12:46Z and its additif of 18:16:44Z, rehearsed by Y18). closure no longer downloads the registry and https archives of a
// yarn.lock v1: yarn 1.22.22 does, once, into its offline mirror, then closure controls every file of the mirror against the
// lockfile before anything enters the closure (all or nothing for a package):
//   - gates before yarn: the rules of the entries in launch (supplement, reviewed list, address checks), the mirror names
//     (two addresses under one name refused, an npm alias admitted), and no ancestor directory of yarn's copy whose package.json
//     or yarn.json has a "workspaces" key (yarn would take it as the root of the project: Y11);
//   - git entries: closure clones them as before (deps/git), then puts "git archive" of the commit (plain tar, no prefix) into
//     the mirror under the name yarn reads (<basename>-<commit>): yarn then runs neither git nor the nested install of a
//     repository with a prepare script (Y14, Y16);
//   - yarn runs on a disposable copy under <output>/.tmp-yarn1 (0700), at the places relative to the source root: the package's
//     package.json and yarn.lock, the package.json of its workspaces and local directories, the tarballs of file: entries;
//     every package.json without "scripts"; no .yarnrc, .npmrc nor .yarn/;
//   - node <corepack.js> yarn@1.22.22 (version probed first, in an empty directory), "install --disable-pnp --ignore-engines
//     --no-default-rc --non-interactive --frozen-lockfile --ignore-scripts --cache-folder", with the whole environment of
//     Yarn1Environ and nothing else of the caller's (Y4);
//   - after yarn: yarn.lock of the copy unchanged; every file of the mirror is expected (registry and https: digest.Verify against
//     the lockfile and the supplement; git: equal to closure's archive), every expected file is there; then each archive is
//     written where closure wrote it before (npmPlace: deps/npm, deps/npm-url), with the same address, proof and PURLs.
// Named gaps: yarn follows redirections outside the reviewed list (Y12); yarn extracts node_modules in the copy, unused; at build
// time, a git dependency with a prepare script served by the current form would be cloned by yarn with its nested install (N).

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io/fs"
	"net/url"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
)

// Yarn1Version is the only yarn 1 measured (tâche outils:yarn1, corepack 0.34.0).
const Yarn1Version = "1.22.22"

// IsYarn1ByYarn: an archive of a yarn.lock v1 (registry or https) that the real yarn downloads; closure only applies the rules of
// the entries to it in launch.
func IsYarn1ByYarn(e common.Entry) bool {
	return e.Yarn1 && !e.Flat && !e.Pnpm && e.Type == "npm" && e.Commit == nil && (e.Source == "registry" || e.Source == "url") &&
		common.Val(e.Form) != common.YarnZip && common.Val(e.URL) != ""
}

// Yarn1Ancestor refuses, before yarn runs, a copy one of whose ancestor directories (resolved path, links followed: yarn starts
// from its real working directory) holds a package.json or a yarn.json with a "workspaces" key, whatever its form (decision
// « Refuser l'ancêtre »: findWorkspaceRoot, cli.js l. 41521, would take that directory as the root of the project); an unreadable
// one is refused too. The copy's own manifest is not an ancestor.
func Yarn1Ancestor(dir string) error {
	a, err := filepath.Abs(dir)
	if err != nil {
		return err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return err
	}
	for d := filepath.Dir(r); ; d = filepath.Dir(d) {
		for _, n := range []string{"package.json", "yarn.json"} {
			f := filepath.Join(d, n)
			if _, err := os.Stat(f); errors.Is(err, fs.ErrNotExist) {
				continue
			}
			o, err := readJSONObject(f)
			if err != nil {
				return common.Refuse("yarn 1: %s, an ancestor of yarn's copy, is unreadable (%v): place the output outside %s", f, err, d)
			}
			if o.A("workspaces") {
				return common.Refuse("yarn 1: %s declares workspaces: yarn would take %s as the root of the project (decision « Refuser l'ancêtre »); place the output outside it", f, d)
			}
		}
		if d == filepath.Dir(d) {
			return nil
		}
	}
}

// reYarn1URLName is RE_URL_NAME_MATCH of yarn 1.22.22 (cli.js l. 63347).
var reYarn1URLName = regexp.MustCompile(`/(?:(@[^/]+)(?:/|%2f))?[^/]+/(?:-|_attachments)/(?:@[^/]+/)?([^/]+)$`)

// Yarn1MirrorName is the name yarn 1.22.22 gives a file of its offline mirror: TarballFetcher.getTarballMirrorPath (l. 63411) for
// the registry and https, GitFetcher.getTarballMirrorPath (l. 89731) for git (<basename>-<commit>, a leading ":" removed).
func Yarn1MirrorName(resolved string, git bool) (string, error) {
	ref, frag, _ := strings.Cut(resolved, "#")
	u, err := url.Parse(ref)
	if err != nil {
		return "", common.Refuse("yarn 1: unreadable address %s", common.ReprStr(resolved))
	}
	p := u.EscapedPath()
	var name string
	if git {
		name = path.Base(p)
		if frag != "" {
			name += "-" + frag
		}
		name = strings.TrimPrefix(name, ":")
	} else if m := reYarn1URLName.FindStringSubmatch(p); m != nil {
		name = m[2]
		if m[1] != "" {
			name = m[1] + "-" + m[2]
		}
	} else {
		name = path.Base(p)
	}
	if name == "" || name == "." || name == "/" || strings.ContainsAny(name, "/\\") || name == ".." {
		return "", common.Refuse("yarn 1: no mirror file name for %s", common.ReprStr(resolved))
	}
	return name, nil
}

// Yarn1Args is yarn's command (design, section 4): one install, scripts and settings files off.
func Yarn1Args(cache string) []string {
	return []string{"yarn@" + Yarn1Version, "install", "--disable-pnp", "--ignore-engines", "--no-default-rc", "--non-interactive",
		"--frozen-lockfile", "--ignore-scripts", "--cache-folder", cache}
}

// Yarn1Environ is the whole environment of yarn (design, section 5): PATH reduced to node's directory (yarn runs no git),
// a new HOME, corepack's cache of the caller (COREPACK_HOME, or corepack's default under the caller's HOME) without network nor
// project spec nor .corepack.env, yarn's blocks (yarn-path, scripts, the cache of the nested installs), the mirror, and the TLS
// trust of the decision « Magasin système »; nothing else of the caller's (Y4: YARN_* and npm_config_* are read by yarn).
func Yarn1Environ(nodeDir, home, cache, mirror string) []string {
	ch := os.Getenv("COREPACK_HOME")
	if ch == "" {
		ch = filepath.Join(os.Getenv("HOME"), ".cache", "node", "corepack")
	}
	r := []string{"PATH=" + nodeDir, "HOME=" + home, "COREPACK_HOME=" + ch, "COREPACK_ENABLE_NETWORK=0",
		"COREPACK_ENABLE_PROJECT_SPEC=0", "COREPACK_ENABLE_DOWNLOAD_PROMPT=0", "COREPACK_ENV_FILE=0", "YARN_IGNORE_PATH=true",
		"YARN_IGNORE_SCRIPTS=true", "YARN_CACHE_FOLDER=" + cache, "YARN_YARN_OFFLINE_MIRROR=" + mirror,
		"YARN_YARN_OFFLINE_MIRROR_PRUNING=false", "YARN_NETWORK_TIMEOUT=600000", "NODE_USE_SYSTEM_CA=1"}
	if s := os.Getenv("SSL_CERT_FILE"); s != "" {
		r = append(r, "SSL_CERT_FILE="+s)
	}
	return r
}

// Yarn1Want is a file expected in yarn's mirror: its name, the address it comes from, and its proof (the digests of the lockfile
// and of the supplement; for git, closure's own archive).
type Yarn1Want struct {
	Name, Address string
	Hashes        common.Digests
	Git           []byte
}

// Yarn1Wanted deduplicates the expected files (an npm alias gives two blocks with one resolved) and refuses two different
// addresses, or one address with other digests, under one mirror name.
func Yarn1Wanted(ws []Yarn1Want) ([]Yarn1Want, error) {
	by := map[string]Yarn1Want{}
	var r []Yarn1Want
	for _, w := range ws {
		if o, ok := by[w.Name]; ok {
			if o.Address != w.Address || o.Hashes.Key() != w.Hashes.Key() || !bytes.Equal(o.Git, w.Git) {
				return nil, common.Refuse("yarn 1: two entries share the mirror file name %s (%s and %s)", w.Name, o.Address, w.Address)
			}
			continue
		}
		by[w.Name] = w
		r = append(r, w)
	}
	return r, nil
}

// Yarn1Match controls the files of yarn's mirror against the expected ones (all or nothing): no other file, none missing, every
// registry and https file verified by digest.Verify (a strong digest required), every git file equal to closure's archive.
func Yarn1Match(files map[string][]byte, want []Yarn1Want) (map[string]npmFile, error) {
	by := map[string]Yarn1Want{}
	for _, w := range want {
		by[w.Name] = w
	}
	names := make([]string, 0, len(files))
	for n := range files {
		names = append(names, n)
	}
	sort.Strings(names)
	for _, n := range names {
		if _, ok := by[n]; !ok {
			return nil, common.Refuse("yarn 1: unexpected file %s in yarn's mirror", common.ReprStr(n))
		}
	}
	r := map[string]npmFile{}
	for _, w := range want {
		b, ok := files[w.Name]
		if !ok {
			return nil, common.Refuse("yarn 1: %s missing from yarn's mirror (%s)", w.Name, w.Address)
		}
		if w.Git != nil {
			if !bytes.Equal(b, w.Git) {
				return nil, common.Refuse("yarn 1: %s in yarn's mirror differs from closure's archive of the commit", w.Name)
			}
			r[w.Name] = npmFile{b: b, proof: []string{"git"}}
			continue
		}
		proof, err := digest.Verify(b, w.Hashes)
		if err != nil {
			return nil, common.Refuse("yarn 1: %s (%s): %v", w.Name, w.Address, err)
		}
		r[w.Name] = npmFile{b: b, proof: proof}
	}
	return r, nil
}

// yarn1Run is the outcome of yarn1Downloads.
type yarn1Run struct {
	done   map[string]common.Entry // npmKey -> the entry as written (name and version of an https archive read from it, as closure's client did)
	failed map[string]string       // npmKey of the entries of a refused package -> the package's refusal
}

// testYarn1Runner stands for node, corepack and yarn in the unit tests of Fetch; nil otherwise. It gets the copy's mirror (git
// archives already in it) and the entries for yarn, and fills the mirror as yarn would.
var testYarn1Runner func(mirror string, mine []common.Entry) error

// FindCorepack returns corepack.js: CLOSURE_COREPACK (absolute path), or <prefix of the resolved node>/lib/node_modules/corepack/
// dist/corepack.js. No script of the PATH is ever run.
func FindCorepack(node string) (string, error) {
	c := os.Getenv("CLOSURE_COREPACK")
	if c != "" && !filepath.IsAbs(c) {
		return "", common.Refuse("yarn 1: CLOSURE_COREPACK is not an absolute path: %s", c)
	}
	if c == "" {
		c = filepath.Join(filepath.Dir(filepath.Dir(node)), "lib", "node_modules", "corepack", "dist", "corepack.js")
	}
	if !common.IsRegularFile(c) {
		return "", common.Refuse("yarn 1: %s not found", c)
	}
	return c, nil
}

// yarn1Downloads runs yarn for every yarn 1 package of the request and writes the archives of its mirror that pass the controls.
// byKey holds the launched entries downloaded by yarn (rules of the entries applied), by npmKey.
func (f *Closure) yarn1Downloads(src string, packages []lockfiles.Package, byKey map[string]common.Entry, o Options) (yarn1Run, error) {
	res := yarn1Run{done: map[string]common.Entry{}, failed: map[string]string{}}
	refused := map[string]bool{}
	for _, x := range f.RefusedEntries {
		refused[common.Purl(x.Entry)] = true
	}
	tmpRoot := filepath.Join(f.Output, ".tmp-yarn1")
	defer removeAll(tmpRoot)
	var node, cjs string
	n := 0
	for _, pk := range packages {
		if pk.Type != "yarn" {
			continue
		}
		dir, err := common.Within(src, pk.Path)
		if err != nil {
			return res, err
		}
		if IsBerry(dir) {
			continue
		}
		l, err := lockfiles.Readers["yarn"](src, pk.Path, pk.Options)
		if err != nil {
			return res, err
		}
		mainPurl := "npm " + common.PosixRelative(src, dir)
		var mine, gits []common.Entry
		gated := false
		for _, e := range l.Entries {
			if e.Source == "local" && common.Val(e.URL) == common.PosixRelative(src, dir) {
				mainPurl = common.Purl(e)
			}
			gated = gated || refused[common.Purl(e)]
			switch {
			case IsYarn1ByYarn(e):
				x, ok := byKey[npmKey(e)]
				if !ok {
					gated = true
					continue
				}
				mine = append(mine, x)
			case e.Source == "git":
				gits = append(gits, e)
			}
		}
		why := ""
		leaveOut := func() {
			for _, e := range mine {
				res.failed[npmKey(e)] = fmt.Sprintf("yarn 1: package %s refused: %s", mainPurl, why)
			}
		}
		if len(mine) == 0 && !gated { // nothing for yarn to download (git and local entries only): closure's archives suffice
			continue
		}
		if gated {
			why = "another entry of the yarn.lock is refused, yarn did not run"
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
		if testYarn1Runner == nil && node == "" {
			if node, _, err = FindNode(); err == nil {
				cjs, err = FindCorepack(node)
			}
			if err != nil {
				node = ""
				why = err.Error()
				f.refuse(mainPurl, why)
				leaveOut()
				continue
			}
		}
		files, err := f.runYarn1(src, pk, tmp, node, cjs, mine, gits, o)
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
			name, _ := Yarn1MirrorName(common.Val(e.URL), false)
			s, err := f.npmPlace(e, common.Val(e.URL), files[name].b, files[name].proof)
			if err != nil {
				why = err.Error()
				break
			}
			placed = append(placed, e)
			res.done[npmKey(e)] = s
		}
		if why != "" {
			for _, e := range placed {
				delete(res.done, npmKey(e))
			}
			f.refuse(mainPurl, why)
			leaveOut()
		}
	}
	return res, nil
}

// runYarn1 prepares the copy and the mirror, applies the gates, runs yarn once and returns the controlled files of the mirror, by
// name; any failure refuses the package.
func (f *Closure) runYarn1(src string, pk lockfiles.Package, tmp, node, cjs string, mine, gits []common.Entry, o Options) (map[string]npmFile, error) {
	root, mirror, cache, home, probe := filepath.Join(tmp, "src"), filepath.Join(tmp, "mirror"), filepath.Join(tmp, "cache"),
		filepath.Join(tmp, "home"), filepath.Join(tmp, "probe")
	for _, d := range []string{root, mirror, cache, home, probe} {
		if err := os.MkdirAll(d, 0o700); err != nil {
			return nil, err
		}
	}
	dir, err := makeYarn1Copy(src, pk, root)
	if err != nil {
		return nil, err
	}
	if err := Yarn1Ancestor(dir); err != nil {
		return nil, err
	}
	var ws []Yarn1Want
	for _, e := range mine {
		name, err := Yarn1MirrorName(common.Val(e.URL), false)
		if err != nil {
			return nil, err
		}
		ws = append(ws, Yarn1Want{Name: name, Address: common.Val(e.URL), Hashes: e.Hashes})
	}
	for _, g := range gits {
		repo, com := common.Val(g.Repo), common.Val(g.Commit)
		if com == "" {
			return nil, common.Refuse("yarn 1: git entry without a commit: %s", common.Purl(g))
		}
		rel := gitRel(HTTPSOf(repo), com)
		gb, err := os.ReadFile(filepath.Join(f.Output, "deps", filepath.FromSlash(rel)))
		if err != nil {
			return nil, common.Refuse("yarn 1: %s: archive of the git entry missing (%s)", common.Purl(g), rel)
		}
		arch, err := f.yarn1GitArchive(gb, com, tmp)
		if err != nil {
			return nil, err
		}
		name, err := Yarn1MirrorName(repo+"#"+com, true)
		if err != nil {
			return nil, err
		}
		ws = append(ws, Yarn1Want{Name: name, Address: repo, Git: arch})
	}
	want, err := Yarn1Wanted(ws)
	if err != nil {
		return nil, err
	}
	for _, w := range want {
		if w.Git != nil {
			if err := os.WriteFile(filepath.Join(mirror, w.Name), w.Git, 0o644); err != nil {
				return nil, err
			}
		}
	}
	lockBefore, err := os.ReadFile(filepath.Join(dir, "yarn.lock"))
	if err != nil {
		return nil, err
	}
	if testYarn1Runner != nil {
		if err := testYarn1Runner(mirror, mine); err != nil {
			return nil, err
		}
	} else {
		env := Yarn1Environ(filepath.Dir(node), home, cache, mirror)
		out, err := yarn1Cmd(node, cjs, probe, env, 120*time.Second, "yarn@"+Yarn1Version, "--version")
		if v := strings.TrimSpace(out); err != nil || v != Yarn1Version {
			return nil, common.Refuse("yarn 1: corepack gave version %s, %s expected (is yarn %s in COREPACK_HOME, by the task outils:yarn1?): %s",
				common.ReprStr(v), Yarn1Version, Yarn1Version, tail(strings.TrimSpace(out), 300))
		}
		out, err = yarn1Cmd(node, cjs, dir, env, 1800*time.Second, Yarn1Args(cache)...)
		if err != nil {
			return nil, common.Refuse("yarn 1: yarn install failed (%v): %s", err, tail(strings.ReplaceAll(strings.TrimSpace(out), tmp, "<tmp>"), 1500))
		}
		if o.Log != nil {
			o.Log(fmt.Sprintf("yarn 1: %s, yarn %s by corepack, %d archives for yarn", common.PosixRelative(src, filepath.Join(src, pk.Path)), Yarn1Version, len(mine)))
		}
	}
	lockAfter, err := os.ReadFile(filepath.Join(dir, "yarn.lock"))
	if err != nil || !bytes.Equal(lockBefore, lockAfter) {
		return nil, common.Refuse("yarn 1: yarn changed the yarn.lock of its copy")
	}
	files := map[string][]byte{}
	es, err := os.ReadDir(mirror)
	if err != nil {
		return nil, err
	}
	for _, x := range es {
		if !x.Type().IsRegular() {
			return nil, common.Refuse("yarn 1: %s in yarn's mirror is not a regular file", common.ReprStr(x.Name()))
		}
		b, err := os.ReadFile(filepath.Join(mirror, x.Name()))
		if err != nil {
			return nil, err
		}
		files[x.Name()] = b
	}
	return Yarn1Match(files, want)
}

// yarn1Cmd runs node <corepack.js> <args> in dir with the whole environment env, stdin on /dev/null; it returns the output.
func yarn1Cmd(node, cjs, dir string, env []string, limit time.Duration, args ...string) (string, error) {
	limitCoreDumps()
	ctx, cancel := context.WithTimeout(context.Background(), limit)
	defer cancel()
	c := exec.CommandContext(ctx, node, append([]string{cjs}, args...)...)
	c.Dir, c.Env = dir, env
	var b bytes.Buffer
	c.Stdout, c.Stderr = &b, &b
	err := c.Run()
	if ctx.Err() != nil {
		err = fmt.Errorf("stopped after %v", limit)
	}
	return b.String(), err
}

// yarn1GitArchive packs the commit of a closure's .git.tar for yarn's mirror: git archive --format=tar, no prefix, not compressed
// (the form yarn's own fetchFromGitArchive writes, Y6), hooks off and an emptied environment.
func (f *Closure) yarn1GitArchive(gitTar []byte, commit, tmp string) ([]byte, error) {
	bare := filepath.Join(tmp, "bare-"+commit)
	if err := untarBare(gitTar, bare); err != nil {
		return nil, err
	}
	defer removeAll(bare)
	ctx, cancel := context.WithTimeout(context.Background(), 600*time.Second)
	defer cancel()
	c := exec.CommandContext(ctx, f.Git, "-c", "core.hooksPath=/dev/null", "--git-dir", bare, "archive", "--format=tar", commit)
	c.Env = []string{"PATH=/usr/bin:/bin", "HOME=" + tmp, "GIT_CONFIG_NOSYSTEM=1", "GIT_CONFIG_GLOBAL=/dev/null", "LC_ALL=C"}
	var so, se bytes.Buffer
	c.Stdout, c.Stderr = &so, &se
	if err := c.Run(); err != nil {
		return nil, common.Refuse("yarn 1: git archive %s: %s", commit, strings.TrimSpace(end(se.String(), 160)))
	}
	return so.Bytes(), nil
}

// makeYarn1Copy copies, at their places relative to the source root (under root): the package's package.json and yarn.lock, the
// package.json of every local entry (workspaces, local directories) and the file: entries (archives; package.json of a
// directory); every package.json without "scripts". Nothing else (no .yarnrc, .npmrc, .yarn/, node_modules). It returns the
// copy's package directory.
func makeYarn1Copy(src string, pk lockfiles.Package, root string) (string, error) {
	base, err := common.Within(src, pk.Path)
	if err != nil {
		return "", err
	}
	place := func(f string) (string, error) {
		rel, err := filepath.Rel(src, f)
		if err != nil || rel == ".." || strings.HasPrefix(rel, ".."+string(filepath.Separator)) {
			return "", common.Refuse("yarn 1: %s outside the sources", f)
		}
		return filepath.Join(root, rel), nil
	}
	copyFile := func(from string) error {
		to, err := place(from)
		if err != nil {
			return err
		}
		b, err := os.ReadFile(from)
		if err != nil {
			return err
		}
		if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
			return err
		}
		return os.WriteFile(to, b, 0o644)
	}
	copyManifest := func(d string) error {
		f := filepath.Join(d, "package.json")
		if !common.IsRegularFile(f) {
			return nil
		}
		pj, err := readJSONObject(f)
		if err != nil {
			return err
		}
		pj.Remove("scripts")
		to, err := place(f)
		if err != nil {
			return err
		}
		if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
			return err
		}
		return writeJSONObject(to, pj)
	}
	if err := copyManifest(base); err != nil {
		return "", err
	}
	if err := copyFile(filepath.Join(base, "yarn.lock")); err != nil {
		return "", err
	}
	l, err := lockfiles.Readers["yarn"](src, pk.Path, pk.Options)
	if err != nil {
		return "", err
	}
	for _, e := range l.Entries {
		switch e.Source {
		case "local":
			if d, err := common.Within(src, common.Val(e.URL)); err == nil {
				if err := copyManifest(d); err != nil {
					return "", err
				}
			}
		case "file":
			p, err := common.Within(base, common.Val(e.URL))
			if err != nil {
				return "", err
			}
			if common.IsRegularFile(p) {
				if err := copyFile(p); err != nil {
					return "", err
				}
			} else if err := copyManifest(p); err != nil {
				return "", err
			}
		}
	}
	return place(base)
}
