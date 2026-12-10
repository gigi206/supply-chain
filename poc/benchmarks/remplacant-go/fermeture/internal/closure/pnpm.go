package closure

// pnpm by the real pnpm (cadrage-pnpm-binaire.md; owner's decisions of 10/12/2026: D-P3 « Forme de pnpm », reconfirmed « Garder
// forme pnpm », D-P2 « pnpm de l'hôte », D-P4 « Liste + retrait », D-P5 « Refuser », D-P6 « sha256 d'index.db », the archives'
// SHA-256 « Accepter, nommé »). The closure of the pnpm packages is pnpm's own store, under deps/pnpm/store:
//   - closure's gates first: git and remote tarball entries refused (D-P5, closure.go), local paths outside the package refused;
//   - pnpm of the host (CLOSURE_PNPM, or the PATH; a path that does not lead to a file named pnpm, mise's shim, is refused),
//     probed by --version in an empty directory; the version the project pins is logged and ignored (--pm-on-fail=ignore);
//   - a copy of the package under <output>/tmp-pnpm, without .npmrc and .pnpmfile.cjs at any depth, .git, node_modules; its
//     pnpm-workspace.yaml read (patchedDependencies, configDependencies: refusal; packages patterns with ".." or absolute:
//     refusal) and rewritten with the keys of D-P4 only, the others logged;
//   - `pnpm install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore`, every os, cpu and libc of the
//     lockfile, --registry (the pnpm proxy, or https://registry.npmjs.org/), --store-dir deps/pnpm/store, trustLockfile, one
//     retry of pnpm's own; PATH holding a link to pnpm only; new HOME, XDG_* and PNPM_HOME; the caller's SSL_CERT_FILE; the
//     proxy credentials in an --npmrc-auth-file (0600), never logged;
//   - then closure's controls, all or nothing for every pnpm package of the request (they share the store): v11/projects
//     removed; only v11/files/** and v11/index.db; every file's sha512 is its name ("-exec" suffix admitted); the keys of the
//     index (read by internal/sqlite) are exactly the lockfiles' integrity strings;
//   - closure.json lists every file of the store (proof ["sha512"]) and index.db (proof ["pnpm-index"], the PURLs of the pnpm
//     entries), without address; the licenses are read in the package.json pnpm installed in the copy, only when its sha512 is
//     the name of a file of the store.
// Named gaps: the archive is checked against the lockfile by pnpm alone and not kept (no SHA-256 of it in the SBOM); index.db
// differs from one run to the next; pnpm follows redirections; an optional package pnpm leaves out is caught by the keys only;
// one pnpm version measured (12.26.0); workspaces of several projects not measured.

import (
	"context"
	"crypto/sha256"
	"crypto/sha512"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"

	"closure/internal/common"
	"closure/internal/format/yamlstrict"
	"closure/internal/licenses"
	"closure/internal/lockfiles"
	"closure/internal/sqlite"
	"closure/internal/value"
)

// PnpmStore is the store's directory under deps/.
const PnpmStore = "pnpm/store"

var (
	rePnpmVersion = regexp.MustCompile(`^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$`)
	rePnpmKey     = regexp.MustCompile(`^([A-Za-z_][A-Za-z0-9_-]*)\s*:`)
	reHex2        = regexp.MustCompile(`^[0-9a-f]{2}$`)
	reHex126      = regexp.MustCompile(`^[0-9a-f]{126}(-exec)?$`)
)

// pnpmKeep: the top-level keys of pnpm-workspace.yaml kept in the copy (D-P4); pnpmRefused: the keys that refuse the package.
var (
	pnpmKeep = map[string]bool{"packages": true, "catalog": true, "catalogs": true, "overrides": true, "packageExtensions": true,
		"ignoredOptionalDependencies": true, "autoInstallPeers": true, "excludeLinksFromLockfile": true,
		"injectWorkspacePackages": true, "dedupeInjectedDeps": true, "dedupePeers": true, "peersSuffixMaxLength": true,
		"addMissingPeerTypes": true, "linkWorkspacePackages": true}
	pnpmRefused = map[string]bool{"patchedDependencies": true, "configDependencies": true}
)

// IsPnpmByPnpm: a registry entry of a pnpm-lock.yaml, downloaded by the real pnpm into its store.
func IsPnpmByPnpm(e common.Entry) bool { return e.Pnpm && e.Type == "npm" && e.Source == "registry" }

// pnpmEnv is pnpm's whole environment under tmp: a PATH holding the link to pnpm only (neither node nor sh), new HOME, XDG_* and
// PNPM_HOME, the caller's SSL_CERT_FILE, one retry.
func pnpmEnv(tmp string) ([]string, error) {
	env := []string{"PATH=" + filepath.Join(tmp, "bin")}
	for _, x := range [][2]string{{"HOME", "home"}, {"XDG_CONFIG_HOME", "config"}, {"XDG_CACHE_HOME", "cache"},
		{"XDG_DATA_HOME", "data"}, {"XDG_STATE_HOME", "state"}, {"PNPM_HOME", "pnpm-home"}} {
		d := filepath.Join(tmp, x[1])
		if err := os.MkdirAll(d, 0o700); err != nil {
			return nil, err
		}
		env = append(env, x[0]+"="+d)
	}
	if v, ok := os.LookupEnv("SSL_CERT_FILE"); ok {
		env = append(env, "SSL_CERT_FILE="+v)
	}
	return append(env, "pnpm_config_fetch_retries=1"), nil
}

// pnpmLink puts the link to pnpm in tmp/bin.
func pnpmLink(bin, tmp string) (string, error) {
	d := filepath.Join(tmp, "bin")
	if err := os.MkdirAll(d, 0o700); err != nil {
		return "", err
	}
	l := filepath.Join(d, "pnpm")
	return l, os.Symlink(bin, l)
}

// FindPnpm returns the real pnpm (CLOSURE_PNPM, otherwise the PATH), resolved, and its version. A path whose last link is not
// named "pnpm" (mise's shim leads to mise) is refused before anything runs; then pnpm --version --pm-on-fail=ignore runs in an
// empty directory under tmp (removed after), in pnpm's environment.
func FindPnpm(tmp string) (string, string, error) {
	p := os.Getenv("CLOSURE_PNPM")
	if p == "" {
		var err error
		if p, err = exec.LookPath("pnpm"); err != nil {
			return "", "", common.Refuse("pnpm: not found in PATH (or CLOSURE_PNPM)")
		}
	}
	a, err := filepath.Abs(p)
	if err != nil {
		return "", "", err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return "", "", common.Refuse("pnpm: %s: %v", a, err)
	}
	if filepath.Base(r) != "pnpm" {
		return "", "", common.Refuse("pnpm: %s leads to %s, which is not a pnpm binary (mise shim?)", a, r)
	}
	defer removeAll(tmp)
	dir := filepath.Join(tmp, "vide")
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return "", "", err
	}
	env, err := pnpmEnv(tmp)
	if err != nil {
		return "", "", err
	}
	l, err := pnpmLink(r, tmp)
	if err != nil {
		return "", "", err
	}
	ctx, cancel := context.WithTimeout(context.Background(), 120*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, l, "--version", "--pm-on-fail=ignore")
	cmd.Dir, cmd.Env = dir, env
	out, err := cmd.CombinedOutput()
	s := strings.TrimSpace(string(out))
	if err != nil || !rePnpmVersion.MatchString(s) {
		return "", "", common.Refuse("pnpm: %s is not the real pnpm: %s", r, firstLines(s, 2))
	}
	return r, s, nil
}

// pnpmRun is the outcome of pnpmDownloads.
type pnpmRun struct {
	done   map[string]common.Entry // MergeKey -> the entry, completed (no file of its own; licenses read when found)
	failed map[string]string       // MergeKey -> the refusal of its package
}

// pnpmPkg is one pnpm package of the request.
type pnpmPkg struct {
	pk       lockfiles.Package
	dir      string
	mainPurl string
	mine     []common.Entry // registry entries downloaded by pnpm, as launched
	info     lockfiles.PnpmLock
	why      string // refusal before pnpm
}

// pnpmDownloads runs pnpm for every pnpm package of the request into one store, controls the store and lists it in
// closure.json. byKey holds the launched registry entries of the pnpm-locks, by the MergeKey of the entry read.
func (f *Closure) pnpmDownloads(src string, packages []lockfiles.Package, byKey map[string]common.Entry, o Options) (pnpmRun, error) {
	res := pnpmRun{done: map[string]common.Entry{}, failed: map[string]string{}}
	refused := map[string]bool{}
	for _, x := range f.RefusedEntries {
		refused[common.Purl(x.Entry)] = true
	}
	var ps []*pnpmPkg
	run, gated := false, false
	for _, pk := range packages {
		if pk.Type != "pnpm" {
			continue
		}
		l, err := lockfiles.Readers["pnpm"](src, pk.Path, pk.Options)
		if err != nil {
			return res, err
		}
		dir, err := common.Within(src, pk.Path)
		if err != nil {
			return res, err
		}
		p := &pnpmPkg{pk: pk, dir: dir, mainPurl: "pnpm " + common.PosixRelative(src, dir)}
		for _, e := range l.Entries {
			if e.Source == "local" && common.Val(e.URL) == common.PosixRelative(src, dir) {
				p.mainPurl = common.Purl(e)
			}
			if refused[common.Purl(e)] && p.why == "" {
				p.why = "another entry of the pnpm-lock.yaml is refused, pnpm did not run"
			}
			if e.Type == "npm" && e.Source == "registry" {
				x, ok := byKey[common.MergeKey(e)]
				if !ok {
					if p.why == "" {
						p.why = "another entry of the pnpm-lock.yaml is refused, pnpm did not run"
					}
					continue
				}
				p.mine = append(p.mine, x)
			}
		}
		if p.info, err = lockfiles.PnpmInfo(src, pk.Path); err != nil {
			return res, err
		}
		if len(p.info.Remote) > 0 && p.why == "" {
			p.why = fmt.Sprintf("pnpm: git and remote tarball entries are refused (D-P5): %s", strings.Join(p.info.Remote, ", "))
		}
		for _, x := range p.info.Local {
			if _, err := common.Within(dir, x); err != nil && p.why == "" {
				p.why = fmt.Sprintf("pnpm: local path outside the package (pnpm runs on a copy of the package): %s", x)
			}
		}
		run = run || len(p.info.Integrity) > 0
		gated = gated || p.why != ""
		ps = append(ps, p)
	}
	if !run && !gated {
		return res, nil
	}
	store := filepath.Join(f.Output, "deps", filepath.FromSlash(PnpmStore))
	refuseAll := func(why string) {
		removeAll(filepath.Join(f.Output, "deps", "pnpm"))
		for _, p := range ps {
			w := p.why
			if w == "" {
				w = why
			}
			f.refuse(p.mainPurl, w)
			for _, e := range p.mine {
				res.failed[common.MergeKey(e)] = fmt.Sprintf("pnpm: package %s refused: %s", p.mainPurl, w)
			}
		}
	}
	if gated {
		refuseAll("another pnpm package of the request is refused (one store for all), pnpm did not run")
		return res, nil
	}
	tmpRoot := filepath.Join(f.Output, "tmp-pnpm")
	defer removeAll(tmpRoot)
	if err := os.MkdirAll(tmpRoot, 0o700); err != nil {
		return res, err
	}
	bin, ver, err := FindPnpm(filepath.Join(tmpRoot, "sonde"))
	if err != nil {
		var r *common.Refusal
		if !errors.As(err, &r) {
			return res, err
		}
		refuseAll(r.Reason)
		return res, nil
	}
	if o.Log != nil {
		o.Log(fmt.Sprintf("pnpm: pnpm install by %s (%s), one store for %d package(s)", bin, ver, len(ps)))
	}
	if err := os.MkdirAll(store, 0o755); err != nil {
		return res, err
	}
	lic := map[[2]string][]string{}
	want := map[string]bool{}
	for n, p := range ps {
		for _, s := range p.info.Integrity {
			want[s] = true
		}
		if len(p.info.Integrity) == 0 {
			continue // directory entries only: nothing for pnpm to fetch
		}
		tmp := filepath.Join(tmpRoot, fmt.Sprint(n))
		l, err := f.runPnpm(p, tmp, bin, store, o)
		removeAll(tmp)
		if err != nil {
			var r *common.Refusal
			if !errors.As(err, &r) {
				return res, err
			}
			p.why = r.Reason
			refuseAll("another pnpm package of the request is refused (one store for all)")
			return res, nil
		}
		for k, v := range l {
			lic[k] = v
		}
	}
	files, err := pnpmStoreCheck(store, want)
	if err != nil {
		var r *common.Refusal
		if !errors.As(err, &r) {
			return res, err
		}
		refuseAll(r.Reason)
		return res, nil
	}
	var purls []string
	for _, p := range ps {
		for _, e := range p.mine {
			purls = append(purls, common.Purl(e))
		}
	}
	for _, x := range files {
		proof, pp := []string{"sha512"}, []string(nil)
		if x.rel == "v11/index.db" {
			proof, pp = []string{"pnpm-index"}, purls
		}
		if err := f.Record(PnpmStore+"/"+x.rel, x.size, x.sha256, proof, pp); err != nil {
			return res, err
		}
	}
	found := 0
	for _, p := range ps {
		for _, e := range p.mine {
			e.SHA256 = nil
			if l, ok := lic[[2]string{e.Name, version(e)}]; ok && len(e.Licenses) == 0 {
				e.Licenses = l
				found++
			}
			res.done[common.MergeKey(e)] = e
		}
	}
	if o.Log != nil {
		o.Log(fmt.Sprintf("pnpm store: %d files checked against their sha512 name, %d keys of index.db equal to the lockfiles' integrity, licenses read for %d of %d entries",
			len(files)-1, len(want), found, len(purls)))
	}
	return res, nil
}

// runPnpm prepares the copy of one package and runs pnpm install into the store; it returns the licenses read in the
// package.json files pnpm installed in the copy, by (name, version).
func (f *Closure) runPnpm(p *pnpmPkg, tmp, bin, store string, o Options) (map[[2]string][]string, error) {
	cp := filepath.Join(tmp, "src")
	if err := pnpmCopy(p.dir, cp, common.Resolve(f.Output)); err != nil {
		return nil, err
	}
	removed, err := pnpmWorkspace(filepath.Join(p.dir, "pnpm-workspace.yaml"), filepath.Join(cp, "pnpm-workspace.yaml"))
	if err != nil {
		return nil, err
	}
	if o.Log != nil {
		if len(removed) > 0 {
			o.Log(fmt.Sprintf("pnpm %s: pnpm-workspace.yaml of the copy without %s (D-P4)", p.mainPurl, strings.Join(removed, ", ")))
		}
		if pins := pnpmPins(filepath.Join(p.dir, "package.json")); pins != "" {
			o.Log(fmt.Sprintf("pnpm %s: the package pins %s; the host's pnpm runs, the switch is cut (D-P2)", p.mainPurl, pins))
		}
	}
	env, err := pnpmEnv(tmp)
	if err != nil {
		return nil, err
	}
	l, err := pnpmLink(bin, tmp)
	if err != nil {
		return nil, err
	}
	registry := o.PnpmRegistry
	if registry == "" {
		registry = DefaultNpmRegistry
	}
	if !strings.HasSuffix(registry, "/") {
		registry += "/"
	}
	args := []string{"install", "--frozen-lockfile", "--ignore-scripts", "--ignore-pnpmfile", "--pm-on-fail=ignore"}
	for _, x := range []struct {
		k  string
		vs []string
	}{{"--os", p.info.OS}, {"--cpu", p.info.CPU}, {"--libc", p.info.Libc}} {
		if len(x.vs) > 0 {
			args = append(args, x.k+"="+strings.Join(x.vs, ","))
		}
	}
	args = append(args, "--registry", registry, "--store-dir", store)
	if o.PnpmAuth != "" {
		a := filepath.Join(tmp, "auth")
		if err := os.WriteFile(a, []byte(NpmAuthLine(registry, o.PnpmAuth)+"\n"), 0o600); err != nil {
			return nil, err
		}
		args = append(args, "--npmrc-auth-file", a)
		if o.Log != nil {
			o.Log("pnpm: proxy credentials given to pnpm in its own file (0600), never logged")
		}
	}
	limitCoreDumps()
	ctx, cancel := context.WithTimeout(context.Background(), 1800*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, l, args...)
	cmd.Dir, cmd.Env = cp, append(env, "PNPM_CONFIG_TRUST_LOCKFILE=true")
	out, err := cmd.CombinedOutput()
	if err != nil {
		var exit *exec.ExitError
		if !errors.As(err, &exit) {
			return nil, err
		}
		s := strings.NewReplacer(tmp, "<tmp>", store, "<store>").Replace(strings.TrimSpace(string(out)))
		return nil, common.Refuse("pnpm install failed (%v): %s", err, tail(s, 1500))
	}
	wanted := map[[2]string]bool{}
	for _, e := range p.mine {
		wanted[[2]string{e.Name, version(e)}] = true
	}
	return pnpmLicenses(cp, store, wanted)
}

// pnpmPins returns the pnpm version a package.json pins (packageManager, devEngines.packageManager), for the log.
func pnpmPins(pj string) string {
	b, err := os.ReadFile(pj)
	if err != nil {
		return ""
	}
	var m map[string]any
	if json.Unmarshal(b, &m) != nil {
		return ""
	}
	var r []string
	if s, ok := m["packageManager"].(string); ok {
		r = append(r, "packageManager "+s)
	}
	if d, ok := m["devEngines"].(map[string]any); ok {
		if pm, ok := d["packageManager"].(map[string]any); ok {
			r = append(r, fmt.Sprintf("devEngines.packageManager %v@%v", pm["name"], pm["version"]))
		}
	}
	return strings.Join(r, ", ")
}

// pnpmCopy copies the package for pnpm: folders, regular files and the links that stay inside the package; no .npmrc nor
// .pnpmfile.cjs at any depth (pnpm would read them), no .git nor node_modules, and not the output when it lies inside.
func pnpmCopy(src, dst, skip string) error {
	leave := func(p string, d fs.DirEntry) bool {
		n := d.Name()
		return (skip != "" && p == skip) || n == ".npmrc" || n == ".pnpmfile.cjs" || (d.IsDir() && (n == ".git" || n == "node_modules"))
	}
	return filepath.WalkDir(src, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if p != src && leave(p, d) {
			if d.IsDir() {
				return filepath.SkipDir
			}
			return nil
		}
		rel, _ := filepath.Rel(src, p)
		t := filepath.Join(dst, rel)
		switch {
		case d.IsDir():
			return os.MkdirAll(t, 0o755)
		case d.Type()&fs.ModeSymlink != 0:
			l, err := os.Readlink(p)
			if err != nil {
				return err
			}
			to := l
			if !filepath.IsAbs(to) {
				to = filepath.Join(filepath.Dir(p), l)
			}
			if r, err := filepath.Rel(src, filepath.Clean(to)); err != nil || r == ".." || strings.HasPrefix(r, "../") || filepath.IsAbs(l) {
				return common.Refuse("pnpm: link %s leads outside the package", rel)
			}
			return os.Symlink(l, t)
		case d.Type().IsRegular():
			in, err := os.Open(p)
			if err != nil {
				return err
			}
			defer in.Close()
			i, err := in.Stat()
			if err != nil {
				return err
			}
			out, err := os.OpenFile(t, os.O_CREATE|os.O_EXCL|os.O_WRONLY, i.Mode().Perm()|0o200)
			if err != nil {
				return err
			}
			if _, err := io.Copy(out, in); err != nil {
				out.Close()
				return err
			}
			return out.Close()
		}
		return nil // sockets, devices, pipes: not copied
	})
}

// pnpmWorkspace writes the copy's pnpm-workspace.yaml (D-P4): the package's, read by yamlstrict, without the keys outside the
// list, which it returns; "packages: []" when the package has none, so that pnpm stops at the copy (PB-P3). Refused: a
// document yamlstrict cannot read, patchedDependencies or configDependencies, a packages pattern with ".." or absolute, a
// top-level line the text reading does not place.
func pnpmWorkspace(srcYaml, dstYaml string) ([]string, error) {
	t, err := os.ReadFile(srcYaml)
	if errors.Is(err, fs.ErrNotExist) {
		return nil, os.WriteFile(dstYaml, []byte("packages: []\n"), 0o644)
	}
	if err != nil {
		return nil, err
	}
	v, err := yamlstrict.Read(string(t))
	if err != nil {
		return nil, common.Refuse("pnpm: pnpm-workspace.yaml: %v", err)
	}
	var parsed []string
	if v != nil {
		o, ok := v.(*value.Object)
		if !ok {
			return nil, common.Refuse("pnpm: pnpm-workspace.yaml is not a mapping")
		}
		parsed = o.Keys()
		for _, k := range parsed {
			if pnpmRefused[k] {
				return nil, common.Refuse("pnpm: pnpm-workspace.yaml: %s is refused (closure cannot check what pnpm would apply)", k)
			}
		}
		if ps := o.Get("packages"); ps != nil {
			l, ok := ps.([]any)
			if !ok {
				return nil, common.Refuse("pnpm: pnpm-workspace.yaml: packages is not a list")
			}
			for _, x := range l {
				s, ok := x.(string)
				q := strings.TrimPrefix(s, "!")
				if !ok || q == "" || strings.HasPrefix(q, "/") || common.A(strings.Split(q, "/"), "..") {
					return nil, common.Refuse("pnpm: pnpm-workspace.yaml: packages pattern %v outside the package", x)
				}
			}
		}
	}
	type block struct {
		key   string
		lines []string
	}
	var blocks []block
	for _, line := range strings.Split(string(t), "\n") {
		if m := rePnpmKey.FindStringSubmatch(line); m != nil {
			blocks = append(blocks, block{m[1], []string{line}})
			continue
		}
		trimmed := strings.TrimSpace(line)
		switch {
		case len(blocks) > 0 && (strings.HasPrefix(line, " ") || strings.HasPrefix(line, "\t") || strings.HasPrefix(line, "-") || trimmed == ""):
			blocks[len(blocks)-1].lines = append(blocks[len(blocks)-1].lines, line)
		case trimmed == "" || strings.HasPrefix(line, "#"):
		default:
			return nil, common.Refuse("pnpm: pnpm-workspace.yaml: top-level line not read: %q", end(line, 60))
		}
	}
	var textKeys []string
	for _, b := range blocks {
		textKeys = append(textKeys, b.key)
	}
	if strings.Join(textKeys, "\x00") != strings.Join(parsed, "\x00") {
		return nil, common.Refuse("pnpm: pnpm-workspace.yaml: the top-level keys read as text differ from the document's")
	}
	var out, removed []string
	hasPackages := false
	for _, b := range blocks {
		if !pnpmKeep[b.key] {
			removed = append(removed, b.key)
			continue
		}
		hasPackages = hasPackages || b.key == "packages"
		out = append(out, b.lines...)
	}
	if !hasPackages {
		out = append([]string{"packages: []"}, out...)
	}
	return removed, os.WriteFile(dstYaml, []byte(strings.TrimRight(strings.Join(out, "\n"), "\n \t")+"\n"), 0o644)
}

// pnpmLicenses reads, for the wanted (name, version), the package.json pnpm installed in the copy
// (node_modules/.pnpm/*/node_modules/<name>/package.json, the package's own folder, not a link), when its sha512 is the name of
// a file of the store; one content per (name, version), otherwise no license (never guessed).
func pnpmLicenses(cp, store string, wanted map[[2]string]bool) (map[[2]string][]string, error) {
	contents := map[[2]string]map[string][]byte{}
	root := filepath.Join(cp, "node_modules", ".pnpm")
	ds, err := os.ReadDir(root)
	if errors.Is(err, fs.ErrNotExist) {
		return map[[2]string][]string{}, nil
	}
	if err != nil {
		return nil, err
	}
	look := func(pkgDir, name string) {
		if i, err := os.Lstat(pkgDir); err != nil || !i.IsDir() {
			return
		}
		pj := filepath.Join(pkgDir, "package.json")
		if i, err := os.Lstat(pj); err != nil || !i.Mode().IsRegular() {
			return
		}
		b, err := os.ReadFile(pj)
		if err != nil {
			return
		}
		var m struct{ Name, Version string }
		if json.Unmarshal(b, &m) != nil || m.Name != name || !wanted[[2]string{m.Name, m.Version}] {
			return
		}
		h := sha512.Sum512(b)
		x := hex.EncodeToString(h[:])
		f := filepath.Join(store, "v11", "files", x[:2], x[2:])
		if !common.IsRegularFile(f) && !common.IsRegularFile(f+"-exec") {
			return
		}
		k := [2]string{m.Name, m.Version}
		if contents[k] == nil {
			contents[k] = map[string][]byte{}
		}
		contents[k][x] = b
	}
	for _, d := range ds {
		if !d.IsDir() {
			continue
		}
		nm := filepath.Join(root, d.Name(), "node_modules")
		es, err := os.ReadDir(nm)
		if err != nil {
			continue
		}
		for _, e := range es {
			if strings.HasPrefix(e.Name(), "@") && e.IsDir() {
				ss, err := os.ReadDir(filepath.Join(nm, e.Name()))
				if err != nil {
					continue
				}
				for _, s := range ss {
					look(filepath.Join(nm, e.Name(), s.Name()), e.Name()+"/"+s.Name())
				}
				continue
			}
			look(filepath.Join(nm, e.Name()), e.Name())
		}
	}
	r := map[[2]string][]string{}
	for k, cs := range contents {
		if len(cs) != 1 {
			continue
		}
		for _, b := range cs {
			if l := licenses.PackageJSON(b); len(l) > 0 {
				r[k] = l
			}
		}
	}
	return r, nil
}

// storeFile is one file of pnpm's store, for closure.json.
type storeFile struct {
	rel    string // under the store
	size   int
	sha256 string
}

// pnpmStoreCheck removes v11/projects, then controls the store: v11/files/<2 hex>/<126 hex>[-exec] whose sha512 is the name,
// v11/index.db whose package_index keys carry exactly the wanted integrity strings, and nothing else. It returns the files,
// sorted, index.db among them.
func pnpmStoreCheck(store string, want map[string]bool) ([]storeFile, error) {
	removeAll(filepath.Join(store, "v11", "projects"))
	only := func(dir string, names map[string]bool) error {
		es, err := os.ReadDir(dir)
		if err != nil {
			return common.Refuse("pnpm store: %v", err)
		}
		for _, e := range es {
			if !names[e.Name()] {
				r, _ := filepath.Rel(store, filepath.Join(dir, e.Name()))
				return common.Refuse("pnpm store: unexpected %s", r)
			}
		}
		return nil
	}
	if err := only(store, map[string]bool{"v11": true}); err != nil {
		return nil, err
	}
	v11 := filepath.Join(store, "v11")
	if err := only(v11, map[string]bool{"files": true, "index.db": true}); err != nil {
		return nil, err
	}
	var r []storeFile
	files := filepath.Join(v11, "files")
	ds, err := os.ReadDir(files)
	if err != nil {
		return nil, common.Refuse("pnpm store: %v", err)
	}
	for _, d := range ds {
		if !d.IsDir() || !reHex2.MatchString(d.Name()) {
			return nil, common.Refuse("pnpm store: unexpected v11/files/%s", d.Name())
		}
		fs2, err := os.ReadDir(filepath.Join(files, d.Name()))
		if err != nil {
			return nil, err
		}
		for _, x := range fs2 {
			rel := "v11/files/" + d.Name() + "/" + x.Name()
			if !x.Type().IsRegular() || !reHex126.MatchString(x.Name()) {
				return nil, common.Refuse("pnpm store: unexpected %s", rel)
			}
			b, err := os.ReadFile(filepath.Join(files, d.Name(), x.Name()))
			if err != nil {
				return nil, err
			}
			h := sha512.Sum512(b)
			if hex.EncodeToString(h[:]) != d.Name()+strings.TrimSuffix(x.Name(), "-exec") {
				return nil, common.Refuse("pnpm store: %s: sha512 differs from its name", rel)
			}
			s := sha256.Sum256(b)
			r = append(r, storeFile{rel, len(b), hex.EncodeToString(s[:])})
		}
	}
	idx := filepath.Join(v11, "index.db")
	if i, err := os.Lstat(idx); err != nil || !i.Mode().IsRegular() {
		return nil, common.Refuse("pnpm store: v11/index.db is not a regular file")
	}
	db, err := sqlite.Open(idx)
	if err != nil {
		return nil, common.Refuse("pnpm store: index.db: %v", err)
	}
	keys, err := db.Keys("package_index")
	if err != nil {
		return nil, common.Refuse("pnpm store: index.db: %v", err)
	}
	got := map[string]bool{}
	for _, k := range keys {
		i, _, ok := strings.Cut(k, "\t")
		if !ok {
			return nil, common.Refuse("pnpm store: index.db: unexpected key %q", end(k, 80))
		}
		got[i] = true
	}
	var missing, extra []string
	for k := range want {
		if !got[k] {
			missing = append(missing, k)
		}
	}
	for k := range got {
		if !want[k] {
			extra = append(extra, k)
		}
	}
	if len(missing)+len(extra) > 0 {
		sort.Strings(missing)
		sort.Strings(extra)
		return nil, common.Refuse("pnpm store: the keys of index.db are not the lockfiles' integrity: %d missing (left out by pnpm: %s), %d not in the lockfiles (%s)",
			len(missing), strings.Join(firsts(missing, 3), ", "), len(extra), strings.Join(firsts(extra, 3), ", "))
	}
	b, err := os.ReadFile(idx)
	if err != nil {
		return nil, err
	}
	s := sha256.Sum256(b)
	r = append(r, storeFile{"v11/index.db", len(b), hex.EncodeToString(s[:])})
	sort.Slice(r, func(i, j int) bool { return r[i].rel < r[j].rel })
	return r, nil
}
