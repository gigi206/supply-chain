package closure

// npm by the real npm (cadrage-npm-binaire.md, owner's decisions of 07/12/2026: DN1 « npm ci par plateforme », DN2 « Remettre
// la forme », git « Archives locales », https « npm les télécharge », DN3 revised « Sans, puis avec », https without integrity
// « Je confirme », proxy credentials « Oui, il en faut » and « Les deux », session choices of the design « Je valide »).
// closure no longer downloads the registry and https archives of a package-lock: npm does, then closure reads npm's cache and
// controls every archive against the lockfile before anything enters the closure (all or nothing for a package):
//   - npm runs on a disposable copy under <output>/.tmp-npm (0700): the package.json files of the root and of every workspace
//     of the lockfile with their "scripts" removed (NB-S3), the lockfile, the tarballs of file: entries; no .npmrc (DN3);
//   - git entries: closure clones them as before (deps/git), then packs the commit (git archive --prefix=package/, gzip
//     without name nor date) into a local archive; the copy's lockfile points to it (file://), without integrity, and the
//     spec of the entry is emptied in the copy's package.json files and lockfile, as Hermeto's rewrite (NB-LOC, NB-V);
//   - an https entry without integrity is refused before npm unless the reviewed supplement gives a digest, which closure writes
//     as the integrity of the copy's lockfile so that npm checks it (NB-VW);
//   - npm 10 under node 22 only (the measured versions), run as node <npm>/bin/npm-cli.js (the npm of the PATH may be a
//     version manager's script), with a new HOME, its own empty userconfig (0600; the proxy credentials, when given, as one
//     //host/path/:_auth line, NB-ID) and globalconfig, a new cache, --prefix on the copy (NB-P), --ignore-scripts, the
//     three --include, the registry fixed by closure (a proxy, or https://registry.npmjs.org/), NODE_USE_SYSTEM_CA=1 and the
//     caller's SSL_CERT_FILE; nothing else of the caller's environment (NB-E);
//   - one npm ci per os/cpu/libc triplet of the lockfile, in one cache (NB-C4, NB-C5); the first without --legacy-peer-deps,
//     run again with it on ERESOLVE or EUSAGE, and then every triplet with it (NB-PR);
//   - every registry and https entry of the package must then be in npm's cache, found by its digest (union rule), and pass
//     digest.Verify as before; it is written where closure wrote it before (deps/npm flat, npm-url/), with the same address,
//     proof and PURLs.
// Named gaps: npm bypasses the reviewed hosts and follows redirects; https entries are reached directly even under a proxy;
// npm sends the credentials again on a redirect to the same host name (NB-ID ID3); an optional entry skipped for its engines
// is refused by the union rule; the local git archives hold neither .git nor submodules and .gitattributes applies; the second
// run is triggered by EUSAGE, a generic code; .tmp-npm is not removed when closure is killed.

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"context"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/sha512"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"hash"
	"io"
	"io/fs"
	"maps"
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
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// DefaultNpmRegistry is npm's own default registry, written explicitly by closure.
const DefaultNpmRegistry = "https://registry.npmjs.org/"

// IsNpmByNpm: an archive of a package-lock (registry or https) that the real npm downloads; closure only applies the supplement
// rule to it in launch.
// A bundled entry (inBundle, no address) comes inside its parent's archive and is not one of them.
func IsNpmByNpm(e common.Entry) bool {
	return e.Flat && e.Type == "npm" && e.Commit == nil && (e.Source == "registry" || e.Source == "url") &&
		common.Val(e.Form) != common.YarnZip && common.Val(e.Pattern) != common.Embedded && common.Val(e.URL) != ""
}

// NpmURLCheck is the check of closure's client without the reviewed hosts (decision « npm les télécharge »): https, no user,
// port 443 or none; any other address is refused before npm runs, as the client refused it.
func NpmURLCheck(u string) error {
	a := common.URLSplit(u)
	p := a.Port()
	if a.Scheme != "https" || a.AUser() || (p != -1 && p != 443) {
		return common.Refuse("npm: URL not https on port 443: %s", u)
	}
	return nil
}

// npmKey identifies one archive of a package-lock across packages (the merge of the entries keeps one by PURL and address).
func npmKey(e common.Entry) string {
	return common.Purl(e) + "\x00" + common.Val(e.URL)
}

// FindNode returns node (resolved, its last link named "node", as FindGo) and npm's npm-cli.js: CLOSURE_NPM_CLI (absolute
// path), or <dir of the resolved node>/../lib/node_modules/npm/bin/npm-cli.js. No npm script of the PATH is ever run.
func FindNode() (string, string, error) {
	p, err := exec.LookPath("node")
	if err != nil {
		return "", "", common.Refuse("npm: node not found in PATH")
	}
	a, err := filepath.Abs(p)
	if err != nil {
		return "", "", err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return "", "", err
	}
	if filepath.Base(r) != "node" {
		return "", "", common.Refuse("npm: %s leads to %s, which is not a node binary", a, r)
	}
	cli := os.Getenv("CLOSURE_NPM_CLI")
	if cli != "" && !filepath.IsAbs(cli) {
		return "", "", common.Refuse("npm: CLOSURE_NPM_CLI is not an absolute path: %s", cli)
	}
	if cli == "" {
		cli = filepath.Join(filepath.Dir(filepath.Dir(r)), "lib", "node_modules", "npm", "bin", "npm-cli.js")
	}
	if !common.IsRegularFile(cli) {
		return "", "", common.Refuse("npm: %s not found", cli)
	}
	return r, cli, nil
}

// sameOrigin: same scheme, host and port (443 and none are the same for https).
func sameOrigin(a, b string) bool {
	x, y := common.URLSplit(a), common.URLSplit(b)
	px, py := x.Port(), y.Port()
	if px == 443 {
		px = -1
	}
	if py == 443 {
		py = -1
	}
	return strings.EqualFold(x.Scheme, y.Scheme) && strings.EqualFold(x.Host(), y.Host()) && px == py
}

// NpmEnviron is the whole environment of npm: a new HOME, the system's trust store (decision « Magasin système », as yarn 2+)
// and the caller's SSL_CERT_FILE; no npm_config_*, NODE_OPTIONS nor proxy of the caller (NB-E).
func NpmEnviron(home string) []string {
	r := []string{"PATH=/usr/bin:/bin", "HOME=" + home, "NODE_USE_SYSTEM_CA=1"}
	if v, ok := os.LookupEnv("SSL_CERT_FILE"); ok {
		r = append(r, "SSL_CERT_FILE="+v)
	}
	return r
}

// NpmAuthLine is the userconfig line giving npm the proxy credentials (NB-ID): the key is the registry without its scheme,
// ending with "/", so that npm sends them for the registry's requests only (and, on a redirect, to the same host name).
func NpmAuthLine(registry, basic string) string {
	k := strings.TrimPrefix(registry, "https:")
	if !strings.HasSuffix(k, "/") {
		k += "/"
	}
	return k + ":_auth=" + basic
}

// npmField returns the values of a lockfile entry's os, cpu or libc field (a list, or a single string).
func npmField(p *value.Object, k string) ([]string, error) {
	switch v := p.Get(k).(type) {
	case nil:
		return nil, nil
	case string:
		return []string{v}, nil
	case []any:
		var r []string
		for _, x := range v {
			s, ok := x.(string)
			if !ok || s == "" {
				return nil, common.Refuse("npm: unreadable %s: %v", k, v)
			}
			r = append(r, s)
		}
		return r, nil
	}
	return nil, common.Refuse("npm: unreadable %s", k)
}

// npmOrder: the fixed order in which a value is chosen for a list made of negations only ("!win32"): the reference platform
// first, then the others in alphabetical order; never the host's (the result must not depend on the machine).
var npmOrder = map[string][]string{
	"os":   {"linux", "aix", "android", "darwin", "freebsd", "netbsd", "openbsd", "sunos", "win32"},
	"cpu":  {"x64", "arm", "arm64", "ia32", "loong64", "mips", "mipsel", "ppc", "ppc64", "riscv64", "s390", "s390x"},
	"libc": {"glibc", "musl"},
}

// npmChoose chooses one value satisfying a field: its first positive value, or, for negations only, the first value of the
// fixed order that is not negated; "" when the field is absent (npm then takes the host's).
func npmChoose(field string, vs []string) (string, error) {
	if len(vs) == 0 {
		return "", nil
	}
	neg := map[string]bool{}
	for _, v := range vs {
		if !strings.HasPrefix(v, "!") {
			return v, nil
		}
		neg[v[1:]] = true
	}
	for _, v := range npmOrder[field] {
		if !neg[v] {
			return v, nil
		}
	}
	return "", common.Refuse("npm: no %s value satisfies %v", field, vs)
}

// NpmTriplets returns the distinct (os, cpu, libc) triplets chosen for the platform entries of a lockfile's packages, sorted;
// one empty triplet (no option) when there is none. The union rule judges the result: a wrong choice is a refusal, never a loss.
func NpmTriplets(packages *value.Object) ([][3]string, error) {
	seen := map[[3]string]bool{}
	for _, k := range packages.Keys() {
		p, ok := packages.Get(k).(*value.Object)
		if !ok || k == "" {
			continue
		}
		var t [3]string
		has := false
		for i, f := range []string{"os", "cpu", "libc"} {
			vs, err := npmField(p, f)
			if err != nil {
				return nil, err
			}
			if t[i], err = npmChoose(f, vs); err != nil {
				return nil, err
			}
			has = has || len(vs) > 0
		}
		if has {
			seen[t] = true
		}
	}
	if len(seen) == 0 {
		return [][3]string{{}}, nil
	}
	r := make([][3]string, 0, len(seen))
	for t := range seen {
		r = append(r, t)
	}
	sort.Slice(r, func(i, j int) bool { return strings.Join(r[i][:], "\x00") < strings.Join(r[j][:], "\x00") })
	return r, nil
}

// NpmArgs are the arguments of one npm ci (after node and npm-cli.js).
func NpmArgs(copyDir, tmp, registry string, t [3]string, legacy bool) []string {
	a := []string{"ci", "--ignore-scripts", "--no-audit", "--no-fund", "--include=dev", "--include=optional", "--include=peer",
		"--prefix", copyDir, "--userconfig", filepath.Join(tmp, "userconfig"), "--globalconfig", filepath.Join(tmp, "globalconfig"),
		"--cache", filepath.Join(tmp, "cache"), "--registry", registry, "--update-notifier=false"}
	for i, f := range []string{"--os", "--cpu", "--libc"} {
		if t[i] != "" {
			a = append(a, f, t[i])
		}
	}
	if legacy {
		a = append(a, "--legacy-peer-deps")
	}
	return a
}

// npmOutput keeps npm's output stable for a refusal reason (closure.json, SBOM): without the line naming npm's dated log, and
// with the working directory under .tmp-npm written <tmp>.
func npmOutput(out, tmp string) string {
	var r []string
	for _, l := range strings.Split(out, "\n") {
		if strings.Contains(l, "A complete log of this run can be found in") {
			continue
		}
		r = append(r, strings.ReplaceAll(l, tmp, "<tmp>"))
	}
	return strings.Join(r, "\n")
}

// reNpmCode: the error code npm prints ("npm error code ERESOLVE").
var reNpmCode = regexp.MustCompile(`(?m)^npm error code (\S+)`)

// reScheme: the scheme of a URL as Python's urlparse reads it (a letter, then letters, digits, "+", "-" or ".").
var reScheme = regexp.MustCompile(`^([A-Za-z][A-Za-z0-9+.\-]*):`)

// npmGitSpec is Hermeto's _should_replace_dependency (resolver.py:163-172): a spec with a scheme other than file: and npm:,
// or with a "/" (git, hosted git, https, a GitHub shorthand), is emptied in the copy.
func npmGitSpec(s string) bool {
	scheme := ""
	if m := reScheme.FindStringSubmatch(s); m != nil {
		scheme = strings.ToLower(m[1])
	}
	if scheme == "file" || scheme == "npm" {
		return false
	}
	return scheme != "" || strings.Contains(s, "/")
}

// NpmSRI writes the strongest digest of an entry npm can check (sha512, sha384, sha256, sha1) as an SRI string.
func NpmSRI(h common.Digests) (string, error) {
	for _, a := range []string{"sha512", "sha384", "sha256", "sha1"} {
		if v, ok := h.Get(a); ok {
			b, err := hex.DecodeString(v)
			if err != nil {
				return "", err
			}
			return a + "-" + base64.StdEncoding.EncodeToString(b), nil
		}
	}
	return "", common.Refuse("npm: no digest npm can check (sha512, sha384, sha256, sha1)")
}

// npmLockName is the lockfile npm reads in dir (the reader's choice: npm-shrinkwrap.json first).
func npmLockName(dir string) string {
	if common.IsRegularFile(filepath.Join(dir, "npm-shrinkwrap.json")) {
		return "npm-shrinkwrap.json"
	}
	return "package-lock.json"
}

// readJSONObject reads a JSON object (order kept).
func readJSONObject(f string) (*value.Object, error) {
	t, err := common.Text(f)
	if err != nil {
		return nil, err
	}
	v, err := jsonstrict.Unmarshal([]byte(t))
	if err != nil {
		return nil, common.Refuse("npm: %s: %v", filepath.Base(f), err)
	}
	o, ok := v.(*value.Object)
	if !ok {
		return nil, common.Refuse("npm: %s: object expected", filepath.Base(f))
	}
	return o, nil
}

func writeJSONObject(f string, o *value.Object) error {
	if err := os.MkdirAll(filepath.Dir(f), 0o755); err != nil {
		return err
	}
	return os.WriteFile(f, append(jsonstrict.Marshal(o, jsonstrict.Options{Indent: 2}), '\n'), 0o644)
}

// npmCopy is the disposable copy of one npm package.
type npmCopy struct {
	root, dir string        // copy of the source root, and of the package directory under it
	lockName  string        // file name of the lockfile
	lock      *value.Object // lockfile of the copy
	pjs       map[string]*value.Object
}

// makeNpmCopy copies, at their place relative to the source root: the package's package.json and lockfile, the package.json of
// every package of the lockfile outside node_modules (workspaces, local directories), and the tarballs of file: entries; the
// "scripts" of every package.json are removed.
func makeNpmCopy(src, pkPath, root string) (*npmCopy, error) {
	base, err := common.Within(src, pkPath)
	if err != nil {
		return nil, err
	}
	rel, err := filepath.Rel(src, base)
	if err != nil {
		return nil, err
	}
	c := &npmCopy{root: root, dir: filepath.Join(root, rel), lockName: npmLockName(base), pjs: map[string]*value.Object{}}
	if c.lock, err = readJSONObject(filepath.Join(base, c.lockName)); err != nil {
		return nil, err
	}
	packages, ok := c.lock.Get("packages").(*value.Object)
	if !ok {
		return nil, common.Refuse("npm: lockfile without packages")
	}
	copyFile := func(from, to string) error {
		b, err := os.ReadFile(from)
		if err != nil {
			return err
		}
		if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
			return err
		}
		return os.WriteFile(to, b, 0o644)
	}
	for _, k := range packages.Keys() {
		p, _ := packages.Get(k).(*value.Object)
		if !common.A(strings.Split(k, "/"), "node_modules") {
			c0 := k
			if c0 == "" {
				c0 = "."
			}
			d, err := common.Within(base, c0)
			if err != nil {
				return nil, err
			}
			pj, err := readJSONObject(filepath.Join(d, "package.json"))
			if err != nil {
				return nil, err
			}
			pj.Remove("scripts")
			c.pjs[k] = pj
			continue
		}
		if p == nil {
			continue
		}
		if r, ok := p.Get("resolved").(string); ok && strings.HasPrefix(r, "file:") {
			if b, _ := p.Get("link").(bool); b {
				continue
			}
			f, err := common.Within(base, strings.TrimPrefix(strings.SplitN(r, "#", 2)[0], "file:"))
			if err != nil {
				return nil, err
			}
			if common.IsRegularFile(f) {
				fr, _ := filepath.Rel(src, f)
				if err := copyFile(f, filepath.Join(root, fr)); err != nil {
					return nil, err
				}
			}
		}
	}
	return c, nil
}

// write writes the copy's package.json files and lockfile.
func (c *npmCopy) write() error {
	for k, pj := range c.pjs {
		d := k
		if d == "" {
			d = "."
		}
		if err := writeJSONObject(filepath.Join(c.dir, filepath.FromSlash(d), "package.json"), pj); err != nil {
			return err
		}
	}
	return writeJSONObject(filepath.Join(c.dir, c.lockName), c.lock)
}

// emptySpecs empties, as Hermeto's rewrite for the build does (resolver.py:174-226), every spec npmGitSpec holds in the
// dependency maps of every package of the lockfile (node_modules included: a git dependency of an installed package) and of the
// copy's package.json files.
func (c *npmCopy) emptySpecs() {
	packages, _ := c.lock.Get("packages").(*value.Object)
	for _, k := range packages.Keys() {
		maps := []*value.Object{}
		if p, ok := packages.Get(k).(*value.Object); ok {
			maps = append(maps, p)
		}
		if pj := c.pjs[k]; pj != nil {
			maps = append(maps, pj)
		}
		for _, m := range maps {
			for _, f := range []string{"dependencies", "devDependencies", "optionalDependencies", "peerDependencies"} {
				d, ok := m.Get(f).(*value.Object)
				if !ok {
					continue
				}
				for _, n := range d.Keys() {
					if s, ok := d.Get(n).(string); ok && npmGitSpec(s) {
						d.Set(n, "")
					}
				}
			}
		}
	}
}

// untarBare unpacks a .git.tar of the closure (a bare repository, gitrepo.Tar) into dir.
func untarBare(b []byte, dir string) error {
	r := tar.NewReader(bytes.NewReader(b))
	for {
		h, err := r.Next()
		if errors.Is(err, io.EOF) {
			return nil
		}
		if err != nil {
			return err
		}
		name := path.Clean(h.Name)
		if name == "." || strings.HasPrefix(name, "../") || name == ".." || path.IsAbs(name) {
			return common.Refuse("npm: unexpected name in a git archive: %s", h.Name)
		}
		t := filepath.Join(dir, filepath.FromSlash(name))
		switch h.Typeflag {
		case tar.TypeDir:
			if err := os.MkdirAll(t, 0o755); err != nil {
				return err
			}
		case tar.TypeReg, '\x00':
			if err := os.MkdirAll(filepath.Dir(t), 0o755); err != nil {
				return err
			}
			c, err := io.ReadAll(r)
			if err != nil {
				return err
			}
			if err := os.WriteFile(t, c, 0o644); err != nil {
				return err
			}
		default:
			return common.Refuse("npm: unexpected entry type in a git archive: %s", h.Name)
		}
	}
}

// gzipNoName compresses b as gzip without name nor date (gzip -n).
func gzipNoName(b []byte) ([]byte, error) {
	var o bytes.Buffer
	w, err := gzip.NewWriterLevel(&o, gzip.BestCompression)
	if err != nil {
		return nil, err
	}
	if _, err := w.Write(b); err != nil {
		return nil, err
	}
	if err := w.Close(); err != nil {
		return nil, err
	}
	return o.Bytes(), nil
}

// npmGitArchive packs the commit of a closure's .git.tar into an npm archive (package/ prefix), by git archive with hooks off
// and an emptied environment.
func (f *Closure) npmGitArchive(gitTar []byte, commit, tmp string) ([]byte, error) {
	bare := filepath.Join(tmp, "bare-"+commit)
	if err := untarBare(gitTar, bare); err != nil {
		return nil, err
	}
	defer removeAll(bare)
	ctx, cancel := context.WithTimeout(context.Background(), 600*time.Second)
	defer cancel()
	c := exec.CommandContext(ctx, f.Git, "-c", "core.hooksPath=/dev/null", "--git-dir", bare, "archive", "--format=tar",
		"--prefix=package/", commit)
	c.Env = []string{"PATH=/usr/bin:/bin", "HOME=" + tmp, "GIT_CONFIG_NOSYSTEM=1", "GIT_CONFIG_GLOBAL=/dev/null", "LC_ALL=C"}
	var so, se bytes.Buffer
	c.Stdout, c.Stderr = &so, &se
	if err := c.Run(); err != nil {
		return nil, common.Refuse("npm: git archive %s: %s", commit, strings.TrimSpace(end(se.String(), 160)))
	}
	return gzipNoName(so.Bytes())
}

// gitRel is the deps/ path of a git entry's .git.tar (gitOne).
func gitRel(repo, commit string) string {
	name := reNonName.ReplaceAllString(strings.TrimSuffix(strings.Trim(common.URLSplit(repo).Path, "/"), ".git"), "-")
	return "git/" + name + "-" + commit + ".git.tar"
}

// npmCache indexes the files of npm's cache (content-v2) by their digests, for the algorithms asked (the only method measured:
// the benches hash every file, cadrage-npm-binaire.md).
func npmCache(cache string, algs map[string]bool) (map[string]string, error) {
	r := map[string]string{}
	root := filepath.Join(cache, "_cacache", "content-v2")
	err := filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			if errors.Is(err, fs.ErrNotExist) {
				return nil
			}
			return err
		}
		if !d.Type().IsRegular() {
			return nil
		}
		b, err := os.ReadFile(p)
		if err != nil {
			return err
		}
		for a := range algs {
			var h hash.Hash
			switch a {
			case "sha512":
				h = sha512.New()
			case "sha384":
				h = sha512.New384()
			case "sha256":
				h = sha256.New()
			case "sha1":
				h = sha1.New()
			default:
				continue
			}
			h.Write(b)
			r[a+"-"+hex.EncodeToString(h.Sum(nil))] = p
		}
		return nil
	})
	return r, err
}

// npmRun is the outcome of npmDownloads.
type npmRun struct {
	written map[string]string // npmKey -> sha256 of the file written
	failed  map[string]string // npmKey of the entries of a refused package -> the package's refusal
}

// npmDownloads runs npm for every npm package of the request and writes the archives of its cache that pass the controls.
// byKey holds the launched entries downloaded by npm (supplement already applied), by npmKey.
func (f *Closure) npmDownloads(src string, packages []lockfiles.Package, byKey map[string]common.Entry, o Options) (npmRun, error) {
	res := npmRun{written: map[string]string{}, failed: map[string]string{}}
	refused := map[string]bool{}
	for _, x := range f.RefusedEntries {
		refused[common.Purl(x.Entry)] = true
	}
	n := 0
	tmpRoot := filepath.Join(f.Output, ".tmp-npm")
	defer removeAll(tmpRoot)
	var node, cli string
	for _, pk := range packages {
		if pk.Type != "npm" {
			continue
		}
		l, err := lockfiles.Readers["npm"](src, pk.Path, pk.Options)
		if err != nil {
			return res, err
		}
		dir, err := common.Within(src, pk.Path)
		if err != nil {
			return res, err
		}
		mainPurl := "npm " + common.PosixRelative(src, dir)
		var mine []common.Entry // entries of this package downloaded by npm, as launched
		gated := false
		for _, e := range l.Entries {
			if e.Source == "local" && common.Val(e.URL) == "." {
				mainPurl = common.Purl(e)
			}
			gated = gated || refused[common.Purl(e)]
			e.Flat = true
			if IsNpmByNpm(e) {
				x, ok := byKey[npmKey(e)]
				if !ok {
					gated = true
					continue
				}
				mine = append(mine, x)
			}
		}
		why := ""
		leaveOut := func() { // every entry of a refused package stays in the SBOM, refused with the package's reason
			for _, e := range mine {
				res.failed[npmKey(e)] = fmt.Sprintf("npm: package %s refused: %s", mainPurl, why)
			}
		}
		if len(mine) == 0 && !gated { // nothing for npm to download (git and local entries only): closure's archives suffice
			continue
		}
		if gated { // an entry of the package is refused already (supplement, git): npm does not run, the package is refused
			why = "another entry of the package-lock is refused, npm did not run"
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		var files []npmFile
		if testNpmRunner != nil {
			files, err = testNpmRunner(mine)
		} else {
			if node == "" {
				if node, cli, err = FindNode(); err != nil {
					why = err.Error()
					f.refuse(mainPurl, why)
					leaveOut()
					continue
				}
			}
			if err := os.MkdirAll(tmpRoot, 0o700); err != nil {
				return res, err
			}
			if err := os.Chmod(tmpRoot, 0o700); err != nil {
				return res, err
			}
			tmp := filepath.Join(tmpRoot, fmt.Sprint(n))
			n++
			files, err = f.runNpm(src, pk, tmp, node, cli, mine, o)
			removeAll(tmp)
		}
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
		collision := ""
		for _, e := range mine {
			if r, ok := f.collisions[NpmFlat(e)]; ok && NpmFlat(e) != "" {
				collision = r
				break
			}
		}
		if collision != "" { // nothing of the package is written (all or nothing)
			why = collision
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		sums := map[string]string{}
		for i, e := range mine {
			s, err := f.npmPlace(e, common.Val(e.URL), files[i].b, files[i].proof)
			if err != nil { // all or nothing: the archives placed before are not counted as fetched
				why = err.Error()
				break
			}
			sums[npmKey(e)] = *s.SHA256
		}
		if why != "" {
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		maps.Copy(res.written, sums)
	}
	return res, nil
}

// testNpmRunner stands for FindNode and runNpm in the unit tests of Fetch (no node nor network there); nil otherwise.
var testNpmRunner func(mine []common.Entry) ([]npmFile, error)

type npmFile struct {
	b     []byte
	proof []string
}

// runNpm prepares the copy, runs npm once per triplet and returns, in the order of mine, the controlled archive of every entry;
// any missing or failing archive refuses the package (all or nothing).
func (f *Closure) runNpm(src string, pk lockfiles.Package, tmp, node, cli string, mine []common.Entry, o Options) ([]npmFile, error) {
	for _, d := range []string{tmp, filepath.Join(tmp, "home"), filepath.Join(tmp, "locales"), filepath.Join(tmp, "work")} {
		if err := os.MkdirAll(d, 0o700); err != nil {
			return nil, err
		}
	}
	registry := o.NpmRegistry
	if registry == "" {
		registry = DefaultNpmRegistry
	}
	if !strings.HasSuffix(registry, "/") {
		registry += "/"
	}
	// an https entry of the sources on the proxy's origin is refused before npm, as the chapter of the proxy decided (verdicts-
	// mandataire.md: a proxy URL given by the sources is never recorded); npm would also send it the credentials (auth.js,
	// same host and port as the registry)
	if o.NpmRegistry != "" {
		for _, e := range mine {
			if e.Source == "url" && sameOrigin(common.Val(e.URL), registry) {
				return nil, common.Refuse("npm: %s: an address of the sources on the registry proxy's origin is refused", common.Val(e.URL))
			}
		}
	}
	// settings: empty globalconfig; userconfig empty, or the credentials line; both 0600
	uc := ""
	if o.NpmAuth != "" {
		uc = NpmAuthLine(registry, o.NpmAuth) + "\n"
	}
	if err := os.WriteFile(filepath.Join(tmp, "userconfig"), []byte(uc), 0o600); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(tmp, "globalconfig"), nil, 0o600); err != nil {
		return nil, err
	}
	env := NpmEnviron(filepath.Join(tmp, "home"))
	run := func(dir string, args ...string) (string, int, error) {
		ctx, end := context.WithTimeout(context.Background(), 1800*time.Second)
		defer end()
		c := exec.CommandContext(ctx, node, append([]string{cli}, args...)...)
		c.Dir, c.Env = dir, env
		out, err := c.CombinedOutput()
		code := 0
		if err != nil {
			var x *exec.ExitError
			if !errors.As(err, &x) {
				return "", 0, common.Refuse("npm: %v", err)
			}
			code = x.ExitCode()
		}
		return string(out), code, nil
	}
	// versions, in a disposable directory, under the same environment (the lesson of go version)
	nv, code, err := run(filepath.Join(tmp, "work"), "--version", "--prefix", filepath.Join(tmp, "work"), "--userconfig",
		filepath.Join(tmp, "userconfig"), "--globalconfig", filepath.Join(tmp, "globalconfig"), "--cache", filepath.Join(tmp, "cache"),
		"--registry", registry, "--update-notifier=false")
	if err != nil || code != 0 || !strings.HasPrefix(strings.TrimSpace(nv), "10.") {
		return nil, common.Refuse("npm: version %q, only npm 10 is admitted (measured: 10.9.4)", strings.TrimSpace(tail(nv, 80)))
	}
	c := exec.Command(node, "--version")
	c.Dir, c.Env = filepath.Join(tmp, "work"), env
	b, err := c.Output()
	if err != nil || !strings.HasPrefix(strings.TrimSpace(string(b)), "v22.") {
		return nil, common.Refuse("npm: node %q, only node 22 is admitted (measured: v22.22.0)", strings.TrimSpace(string(b)))
	}
	// the copy
	cp, err := makeNpmCopy(src, pk.Path, filepath.Join(tmp, "src"))
	if err != nil {
		return nil, err
	}
	packages, _ := cp.lock.Get("packages").(*value.Object)
	triplets, err := NpmTriplets(packages)
	if err != nil {
		return nil, err
	}
	byURL := map[string]common.Entry{} // https entries, by address (their digests: the lockfile's, or the supplement's)
	for _, e := range mine {
		if e.Source == "url" {
			byURL[common.Val(e.URL)] = e
		}
	}
	gitCount := 0
	yarnpkg := 0
	for _, k := range packages.Keys() {
		p, ok := packages.Get(k).(*value.Object)
		if !ok || !common.A(strings.Split(k, "/"), "node_modules") {
			continue
		}
		r, ok := p.Get("resolved").(string)
		if link, _ := p.Get("link").(bool); !ok || link {
			continue // no archive, or a link to a package of the lockfile (a workspace): nothing to rewrite
		}
		source, url, com, err := lockfiles.JSURL(r)
		if err != nil {
			return nil, err
		}
		switch {
		case source == "git":
			if com == nil {
				return nil, common.Refuse("npm: git entry without a commit: %s", k)
			}
			rel := gitRel(HTTPSOf(url), *com)
			gb, err := os.ReadFile(filepath.Join(f.Output, "deps", filepath.FromSlash(rel)))
			if err != nil {
				return nil, common.Refuse("npm: %s: archive of the git entry missing (%s)", k, rel)
			}
			tgz, err := f.npmGitArchive(gb, *com, tmp)
			if err != nil {
				return nil, err
			}
			a := filepath.Join(tmp, "locales", fmt.Sprintf("%d-%s.tgz", gitCount, *com))
			if err := os.WriteFile(a, tgz, 0o644); err != nil {
				return nil, err
			}
			p.Set("resolved", "file://"+common.Quote(a, "/"))
			p.Remove("integrity")
			gitCount++
		case source == "url" && !p.A("integrity"):
			// refused before npm unless the supplement gives a digest (launch): npm checks the supplement's digest
			e, ok := byURL[url]
			if !ok {
				return nil, common.Refuse("npm: %s: https entry without integrity nor supplement", k)
			}
			s, err := NpmSRI(e.Hashes)
			if err != nil {
				return nil, err
			}
			p.Set("integrity", s)
		case source == "registry" && o.NpmRegistry != "" && strings.HasPrefix(r, "https://registry.yarnpkg.com/"):
			// under a proxy, npm replaces registry.npmjs.org only (NB-M): the same path on registry.npmjs.org goes to the proxy
			p.Set("resolved", "https://registry.npmjs.org/"+strings.TrimPrefix(r, "https://registry.yarnpkg.com/"))
			yarnpkg++
		}
	}
	cp.emptySpecs()
	if err := cp.write(); err != nil {
		return nil, err
	}
	if o.Log != nil {
		o.Log(fmt.Sprintf("npm %s (node %s, %s): %d triplet(s), registry %s, %d git archive(s) packed, %d registry.yarnpkg.com entries sent to the proxy, credentials %s",
			strings.TrimSpace(nv), strings.TrimSpace(string(b)), cli, len(triplets), registry, gitCount, yarnpkg,
			map[bool]string{true: "given", false: "none"}[o.NpmAuth != ""]))
	}
	legacy := false
	for i, t := range triplets {
		out, code, err := run(cp.dir, NpmArgs(cp.dir, tmp, registry, t, legacy)...)
		if err != nil {
			return nil, err
		}
		if code != 0 && i == 0 && !legacy {
			m := reNpmCode.FindStringSubmatch(out)
			if m != nil && (m[1] == "ERESOLVE" || m[1] == "EUSAGE") {
				var why []string
				for _, line := range strings.Split(out, "\n") {
					if strings.Contains(line, "Missing:") || strings.Contains(line, "Invalid:") {
						why = append(why, strings.TrimSpace(strings.TrimPrefix(line, "npm error")))
					}
				}
				if o.Log != nil {
					o.Log(fmt.Sprintf("npm ci failed with %s without --legacy-peer-deps (%s); run again with it, for every triplet", m[1], strings.Join(why, "; ")))
				}
				legacy = true
				removeAll(filepath.Join(cp.dir, "node_modules"))
				out, code, err = run(cp.dir, NpmArgs(cp.dir, tmp, registry, t, legacy)...)
				if err != nil {
					return nil, err
				}
			}
		}
		if code != 0 {
			return nil, common.Refuse("npm ci %v failed (code %d): %s", t, code, strings.TrimSpace(tail(npmOutput(out, tmp), 1500)))
		}
		removeAll(filepath.Join(cp.dir, "node_modules"))
	}
	// union rule and DN2: every archive of the package found in npm's cache by one of its digests, then verified
	algs := map[string]bool{}
	for _, e := range mine {
		for _, h := range e.Hashes {
			algs[h.Alg] = true
		}
	}
	idx, err := npmCache(filepath.Join(tmp, "cache"), algs)
	if err != nil {
		return nil, err
	}
	r := make([]npmFile, len(mine))
	var missing []string
	for i, e := range mine {
		p := ""
		for _, h := range e.Hashes {
			if digest.Strong[h.Alg] || h.Alg == "sha1" {
				if q, ok := idx[h.Alg+"-"+h.Hex]; ok {
					p = q
					break
				}
			}
		}
		if p == "" {
			missing = append(missing, common.Purl(e))
			continue
		}
		b, err := os.ReadFile(p)
		if err != nil {
			return nil, err
		}
		proof, err := digest.Verify(b, e.Hashes)
		if err != nil {
			return nil, common.Refuse("npm: %s: %v", common.Purl(e), err)
		}
		r[i] = npmFile{b, proof}
	}
	if len(missing) > 0 {
		sort.Strings(missing)
		total, more := len(missing), ""
		if total > 10 {
			more = fmt.Sprintf(" and %d more", total-10)
			missing = missing[:10]
		}
		return nil, common.Refuse("npm: %d archive(s) of the lockfile not in npm's cache after every triplet: %s%s",
			total, strings.Join(missing, ", "), more)
	}
	if o.Log != nil {
		o.Log(fmt.Sprintf("npm cache: %d archives found by their digest and verified%s", len(mine),
			map[bool]string{true: ", with --legacy-peer-deps", false: ""}[legacy]))
	}
	return r, nil
}
