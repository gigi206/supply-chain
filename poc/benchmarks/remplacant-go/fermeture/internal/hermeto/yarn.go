package hermeto

import (
	"context"
	"crypto/sha512"
	"encoding/hex"
	"io"
	"io/fs"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/environment"
	"closure/internal/format/jsonstrict"
	"closure/internal/format/yamlstrict"
	"closure/internal/value"
)

// yarn 2+ (Berry) is the one type for which a package manager runs, at prefetch only: owner's decisions of 04/12/2026
// (« Exécuter yarn », and « il faut s'assurer de bloquer les commandes des paquets tiers »), docs/adr/0009 additif.
// fetch has already checked every archive (deps/npm) against the registry, the yarn.lock checksum being deferred; yarn then
// turns them into its cache zips itself and checks each against yarn.lock (the checksum is the zip's sha512, measured), and
// closure re-checks every zip. No third-party command may run:
//   - gates before yarn runs at all (even "yarn --version", which reads .yarnrc.yml): yarn.lock protocols npm:, workspace:
//     and patch: over npm: only (exec: runs a script, git runs the cloned repository's pack, others fetch outside the
//     closure); .yarnrc.yml keys from an allow-list (no plugins, yarnPath, registries, injectEnvironmentFiles…);
//     packageManager yarn@4;
//   - yarn runs on a disposable copy of the sources, with .yarnrc.yml rewritten, an emptied environment and a new HOME,
//     scripts, builds (--mode skip-build) and constraints off, checksumBehavior throw, and only a loopback registry that
//     serves the checked archives;
//   - workspaces (chapter yarn 2+ workspaces, cadrage-yarn-workspaces.md): the "scripts" key is removed from every
//     package.json of the copy, since enableScripts: false does not cover the scripts of the project's own workspaces
//     (measured); without the workspaces option yarn runs "install --immutable --mode skip-build", with it "workspaces
//     focus <names>" (which takes no --mode skip-build), as Hermeto does.
// Canaries for each vector: ../../../banc/yarn_canaris.sh.

var yarnrcAllowed = map[string]bool{"nodeLinker": true, "nmMode": true, "nmHoistingLimits": true, "nmSelfReferences": true,
	"pnpMode": true, "pnpFallbackMode": true, "compressionLevel": true, "enableTelemetry": true, "enableScripts": true,
	"enableGlobalCache": true, "enableImmutableInstalls": true, "enableImmutableCache": true, "enableMirror": true,
	"defaultSemverRangePrefix": true, "supportedArchitectures": true, "packageExtensions": true, "enableHardenedMode": true,
	"enableTransparentWorkspaces": true, "logFilters": true, "enableProgressBars": true, "enableColors": true,
	"enableInlineBuilds": true, "enableMessageNames": true, "preferInteractive": true}

var reYarnVersion = regexp.MustCompile(`^yarn@(4\.[0-9]+\.[0-9]+)(\+sha(?:224|256|384|512)\.[0-9a-f]+)?$`)

// isBerry says whether the yarn.lock of the package is Yarn 2+ (it carries __metadata).
func isBerry(dir string) bool {
	b, err := os.ReadFile(filepath.Join(dir, "yarn.lock"))
	return err == nil && (strings.HasPrefix(string(b), "__metadata:") || strings.Contains(string(b), "\n__metadata:"))
}

type yarnLock struct {
	sums        map[string]bool // sha512 of the cache zips (checksum 10c0/<hex>)
	conditional []string        // zip name prefixes of the conditional entries without checksum
	built       []string        // packages that a dependenciesMeta of an entry marks built: true
}

// builtMeta lists the packages that a dependenciesMeta mapping marks "built: true": yarn then runs their scripts even with
// enableScripts: false (measured, chapter yarn 2+ workspaces, yw_scripts_deps.sh). The strict YAML reader gives every value
// as a string, package.json gives a boolean: both are taken.
func builtMeta(o *value.Object) []string {
	m, _ := o.Get("dependenciesMeta").(*value.Object)
	var r []string
	for _, k := range m.Keys() {
		if x, ok := m.Get(k).(*value.Object); ok && (x.Get("built") == true || x.Get("built") == "true") {
			r = append(r, k)
		}
	}
	return r
}

// Exact forms of a yarn.lock resolution that closure lets yarn read; anything else, unreadable entries included, is refused
// (an entry the gate could not read would still reach yarn).
var (
	reIdent     = `(?:@[A-Za-z0-9][A-Za-z0-9._~-]*/)?[A-Za-z0-9._~-][A-Za-z0-9._~-]*`
	reVersion   = `[0-9A-Za-z][0-9A-Za-z.+_-]*`
	reNpm       = regexp.MustCompile(`^(` + reIdent + `)@npm:(` + reVersion + `)$`)
	reWorkspace = regexp.MustCompile(`^(` + reIdent + `)@workspace:[A-Za-z0-9._/-]+$`)
	// yarn's own built-in compatibility patches only (no patch file of the project)
	rePatch = regexp.MustCompile(`^(` + reIdent + `)@patch:(` + reIdent + `)@npm%3A(` + reVersion + `)#optional!builtin<compat/[a-z-]+>::version=(` + reVersion + `)&hash=[0-9a-f]+$`)
	reSum   = regexp.MustCompile(`^[0-9a-z]+/([0-9a-f]{128})$`)
)

// readYarnLock reads yarn.lock as the YAML document it is, checks the resolution of every entry against the exact forms
// allowed, and collects the checksums.
func readYarnLock(dir string) (*yarnLock, error) {
	t, err := common.Text(filepath.Join(dir, "yarn.lock"))
	if err != nil {
		return nil, fail(codeRejected, "yarn: %v", err)
	}
	v, err := yamlstrict.Read(t)
	if err != nil {
		return nil, fail(codeRejected, "yarn: yarn.lock: %v", err)
	}
	doc, ok := v.(*value.Object)
	if !ok || !doc.A("__metadata") {
		return nil, fail(codeRejected, "yarn: yarn.lock: Yarn 2+ document expected")
	}
	l := &yarnLock{sums: map[string]bool{}}
	for _, k := range doc.Keys() {
		if k == "__metadata" {
			continue
		}
		e, ok := doc.Get(k).(*value.Object)
		if !ok {
			return nil, fail(codeRejected, "yarn: yarn.lock: entry %q is not a mapping", k)
		}
		r, ok := e.Get("resolution").(string)
		if !ok {
			return nil, fail(codeRejected, "yarn: yarn.lock: entry %q has no readable resolution", k)
		}
		l.built = append(l.built, builtMeta(e)...)
		var name, version string
		switch {
		case reNpm.MatchString(r):
			m := reNpm.FindStringSubmatch(r)
			name, version = m[1], m[2]
		case reWorkspace.MatchString(r):
		case rePatch.MatchString(r):
			m := rePatch.FindStringSubmatch(r)
			if m[1] != m[2] || m[3] != m[4] {
				return nil, fail(codeUnsupported, "yarn: %s: patch of another package or version", r)
			}
		default:
			proto := "unknown"
			if _, rest := splitIdent(r); strings.Contains(rest, ":") {
				proto, _, _ = strings.Cut(rest, ":")
			}
			return nil, fail(codeUnsupported, "yarn: %s: protocol %s: is not served by closure (only npm:, workspace:, yarn's built-in patch:)", r, proto)
		}
		sum := ""
		if c, ok := e.Lookup("checksum"); ok {
			s, _ := c.(string)
			m := reSum.FindStringSubmatch(s)
			if m == nil {
				return nil, fail(codeRejected, "yarn: %s: unreadable checksum", r)
			}
			sum = m[1]
		}
		switch {
		case sum != "":
			l.sums[sum] = true
		case name != "" && e.A("conditions"):
			l.conditional = append(l.conditional, strings.ReplaceAll(name, "/", "-")+"-npm-"+version+"-")
		}
	}
	return l, nil
}

// splitIdent splits "name@rest" where name may be "@scope/name".
func splitIdent(r string) (string, string) {
	i := strings.Index(r[min(1, len(r)):], "@")
	if i < 0 {
		return r, ""
	}
	i += min(1, len(r))
	return r[:i], r[i+1:]
}

// yarnGates refuses, before any execution of yarn, what could run third-party code or fetch outside the closure.
// With the workspaces option (focus true), yarn runs "workspaces focus", which has no --mode skip-build: a package that
// dependenciesMeta marks built: true would then run its scripts, so such a project is refused (cadrage-yarn-workspaces.md,
// additif); without the option, --mode skip-build stops them (measured).
func yarnGates(dir string, focus bool) (*value.Object, string, *yarnLock, error) {
	pj, err := common.Text(filepath.Join(dir, "package.json"))
	if err != nil {
		return nil, "", nil, fail(codeRejected, "yarn: %v", err)
	}
	v, err := jsonstrict.Unmarshal([]byte(pj))
	if err != nil {
		return nil, "", nil, fail(codeRejected, "yarn: package.json: %v", err)
	}
	p, _ := v.(*value.Object)
	if p == nil {
		return nil, "", nil, fail(codeRejected, "yarn: package.json: object expected")
	}
	pm, _ := p.Get("packageManager").(string)
	m := reYarnVersion.FindStringSubmatch(pm)
	if m == nil {
		return nil, "", nil, fail(codeUnsupported, "yarn 2+: package.json must pin yarn 4 in packageManager (found %q)", pm)
	}
	rc := value.NewObject()
	if t, err := common.Text(filepath.Join(dir, ".yarnrc.yml")); err == nil {
		x, err := yamlstrict.Read(t)
		if err != nil {
			return nil, "", nil, fail(codeRejected, "yarn: .yarnrc.yml: %v", err)
		}
		if x != nil {
			o, ok := x.(*value.Object)
			if !ok {
				return nil, "", nil, fail(codeRejected, "yarn: .yarnrc.yml: mapping expected")
			}
			for _, k := range o.Keys() {
				if !yarnrcAllowed[k] {
					return nil, "", nil, fail(codeUnsupported, "yarn: .yarnrc.yml: key %s is not allowed by closure", k)
				}
				rc.Add(k, o.Get(k))
			}
		}
	}
	lock, err := readYarnLock(dir)
	if err != nil {
		return nil, "", nil, err
	}
	if focus {
		if b := append(builtMeta(p), lock.built...); len(b) > 0 {
			return nil, "", nil, fail(codeUnsupported, "yarn 2+: dependenciesMeta marks %s built: true, whose scripts yarn would run under workspaces focus (no --mode skip-build): not served with the workspaces option", b[0])
		}
	}
	return rc, m[1], lock, nil
}

// yarnRegistry serves, on a loopback port, the archives of deps/npm of the closure, each re-checked against closure.json.
func yarnRegistry(output string, log logFunc) (string, func() int, error) {
	fs, err := environment.ReadClosure(output)
	if err != nil {
		return "", nil, err
	}
	sha := map[string]string{}
	for _, f := range fs {
		if strings.HasPrefix(f.Path, "npm/") {
			sha[strings.TrimPrefix(f.Path, "npm/")] = f.SHA256
		}
	}
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return "", nil, err
	}
	served := 0
	srv := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		p, err := url.PathUnescape(strings.TrimPrefix(r.URL.EscapedPath(), "/"))
		want, ok := sha[p]
		if err != nil || !ok || r.Method != http.MethodGet {
			log("DEBUG", "yarn registry: refused %s", r.URL.Path)
			http.NotFound(w, r)
			return
		}
		b, err := os.ReadFile(filepath.Join(output, "deps", "npm", filepath.FromSlash(p)))
		if err != nil || digest.SHA256(b) != want {
			http.Error(w, "closure: file differs from closure.json", http.StatusInternalServerError)
			return
		}
		served++
		w.Header().Set("Content-Type", "application/octet-stream")
		_, _ = w.Write(b)
	})}
	go func() { _ = srv.Serve(ln) }()
	stop := func() int {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = srv.Shutdown(ctx)
		return served
	}
	return "http://" + ln.Addr().String(), stop, nil
}

// yarnEnviron keeps only what yarn needs: PATH and corepack's settings (to find the pinned yarn); everything else (YARN_*,
// NODE_OPTIONS, proxies, npm settings) is dropped, and HOME is new.
func yarnEnviron(home string) []string {
	r := []string{"HOME=" + home, "XDG_CONFIG_HOME=" + filepath.Join(home, ".config"), "CI=1"}
	for _, kv := range os.Environ() {
		k, _, _ := strings.Cut(kv, "=")
		if k == "PATH" || strings.HasPrefix(k, "COREPACK_") {
			r = append(r, kv)
		}
	}
	return r
}

// runYarn fills <output>/deps/yarn with yarn's cache for the package in dir (only the given workspaces and what they reach
// when the list is not empty), then re-checks every zip.
func runYarn(output, dir string, workspaces []string, log logFunc) error {
	rc, version, lock, err := yarnGates(dir, len(workspaces) > 0)
	if err != nil {
		return err
	}
	tmp := filepath.Join(output, ".closure-yarn")
	defer os.RemoveAll(tmp)
	src := filepath.Join(tmp, "src")
	if err := copyTree(dir, src); err != nil {
		return err
	}
	if err := stripScripts(src); err != nil {
		return err
	}
	reg, stop, err := yarnRegistry(output, log)
	if err != nil {
		return err
	}
	served := -1
	defer func() {
		if served < 0 {
			stop()
		}
	}()
	global := filepath.Join(output, "deps", "yarn")
	for _, kv := range [][2]any{{"enableGlobalCache", true}, {"globalFolder", global}, {"enableMirror", false},
		{"enableScripts", false}, {"enableConstraintsChecks", false}, {"checksumBehavior", "throw"},
		{"enableImmutableInstalls", true}, {"enableTelemetry", false}, {"npmRegistryServer", reg},
		{"unsafeHttpWhitelist", []any{"127.0.0.1"}}, {"enableStrictSsl", true}, {"enableNetwork", true}} {
		rc.Set(kv[0].(string), kv[1])
	}
	if err := os.WriteFile(filepath.Join(src, ".yarnrc.yml"), jsonstrict.Marshal(rc, jsonstrict.Options{Indent: 2}), 0o644); err != nil {
		return err
	}
	home := filepath.Join(tmp, "home")
	if err := os.MkdirAll(home, 0o755); err != nil {
		return err
	}
	run := func(args ...string) (string, error) {
		c := exec.Command("yarn", args...)
		c.Dir, c.Env = src, yarnEnviron(home)
		out, err := c.CombinedOutput()
		return string(out), err
	}
	out, err := run("--version")
	if err != nil || strings.TrimSpace(out) != version {
		return fail(codeRejected, "yarn: version %q, packageManager pins %s (%v)", strings.TrimSpace(out), version, err)
	}
	args := yarnArgs(workspaces)
	log("INFO", "yarn %s: %s, registry %s", version, strings.Join(args, " "), reg)
	out, err = run(args...)
	served = stop()
	if err != nil {
		tail := out
		if len(tail) > 2000 {
			tail = tail[len(tail)-2000:]
		}
		log("ERROR", "%s", tail)
		return fail(codeRejected, "yarn %s failed (%v)", args[0], err)
	}
	// re-check the cache: every zip has a yarn.lock checksum, or is a conditional entry without one
	n, cond := 0, 0
	err = filepath.WalkDir(filepath.Join(global, "cache"), func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() || !strings.HasSuffix(p, ".zip") {
			return nil
		}
		f, err := os.Open(p)
		if err != nil {
			return err
		}
		defer f.Close()
		h := sha512.New()
		if _, err := io.Copy(h, f); err != nil {
			return err
		}
		if lock.sums[hex.EncodeToString(h.Sum(nil))] {
			n++
			return nil
		}
		for _, c := range lock.conditional {
			if strings.HasPrefix(d.Name(), c) {
				cond++
				return nil
			}
		}
		return fail(codeRejected, "yarn: %s matches no yarn.lock checksum", d.Name())
	})
	if err != nil {
		return err
	}
	log("INFO", "yarn cache: %d zips equal to yarn.lock, %d conditional without checksum (archive checked by fetch), %d archives served", n, cond, served)
	return nil
}

// yarnArgs is the yarn command of the prefetch: "install --immutable --mode skip-build" without the workspaces option, as
// Hermeto; with it, "workspaces focus <names>" (focus takes no --mode skip-build; the scripts are stripped from the copy).
func yarnArgs(workspaces []string) []string {
	if len(workspaces) == 0 {
		return []string{"install", "--immutable", "--mode", "skip-build"}
	}
	return append([]string{"workspaces", "focus"}, workspaces...)
}

// stripScripts removes the "scripts" key of every package.json of the disposable copy (root, workspaces, nested ones and any
// other: node_modules is not copied), so that no lifecycle script of the project runs, whatever yarn command follows.
func stripScripts(src string) error {
	return filepath.WalkDir(src, func(p string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() || d.Name() != "package.json" {
			return err
		}
		rel, _ := filepath.Rel(src, p)
		t, err := common.Text(p)
		if err != nil {
			return fail(codeRejected, "yarn: %s: %v", rel, err)
		}
		v, err := jsonstrict.Unmarshal([]byte(t))
		if err != nil {
			return fail(codeRejected, "yarn: %s: %v", rel, err)
		}
		o, ok := v.(*value.Object)
		if !ok {
			return fail(codeRejected, "yarn: %s: object expected", rel)
		}
		if _, ok := o.Remove("scripts"); !ok {
			return nil
		}
		return os.WriteFile(p, jsonstrict.Marshal(o, jsonstrict.Options{Indent: 2}), 0o644)
	})
}

// copyTree copies the package directory, without node_modules nor yarn's own caches and install state.
func copyTree(from, to string) error {
	return filepath.WalkDir(from, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, _ := filepath.Rel(from, p)
		if rel != "." && (d.Name() == "node_modules" || rel == filepath.Join(".yarn", "cache") || rel == filepath.Join(".yarn", "install-state.gz") || d.Name() == ".git") {
			if d.IsDir() {
				return filepath.SkipDir
			}
			return nil
		}
		t := filepath.Join(to, rel)
		switch {
		case d.IsDir():
			return os.MkdirAll(t, 0o755)
		case d.Type()&fs.ModeSymlink != 0:
			return fail(codeUnsupported, "yarn: %s: symbolic links in the package are not copied", rel)
		case d.Type().IsRegular():
			b, err := os.ReadFile(p)
			if err != nil {
				return err
			}
			return os.WriteFile(t, b, 0o644)
		}
		return nil
	})
}

// yarnVariables are Hermeto's build settings for Yarn 2+ (yarn/main.py, l. 505-514): yarn copies the zips of the mirror
// (deps/yarn/cache) into the project's cache, checking each against yarn.lock.
func yarnVariables() [][2]string {
	return [][2]string{{"YARN_ENABLE_GLOBAL_CACHE", "false"}, {"YARN_ENABLE_IMMUTABLE_CACHE", "false"},
		{"YARN_ENABLE_MIRROR", "true"}, {"YARN_GLOBAL_FOLDER", Placeholder + "/deps/yarn"}}
}
