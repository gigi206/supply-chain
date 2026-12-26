package closure

// yarn 2+ (Berry) by the real yarn (cadrage-yarn-registre.md, owner's decisions of 06/12 « Vrai registre » and 07/12/2026: DY1
// « Comme gomod », DY2 « Complément », session choices validated at 11:33:04Z, gates in the core « Refuser » at 12:00:35Z).
// closure no longer downloads the archives of a yarn 2+ project: yarn does, from the registry fixed by closure, and closure then
// controls every zip of yarn's cache before anything enters the closure (all or nothing for a package):
//   - gates before yarn runs at all (even "yarn --version", which reads the settings): yarn.lock protocols npm:, workspace: and
//     yarn's built-in patch: over npm: only; .yarnrc.yml keys from an allow-list; packageManager yarn@4; with the workspaces
//     option, no dependenciesMeta built: true (chapters of 04/12 and 06/12, unchanged);
//   - yarn runs on a disposable copy of the sources (scripts removed), with an emptied environment, a new HOME, its settings in a
//     file whose name is drawn for the run (YARN_RC_FILENAME: no settings file of a parent directory is read, YP0 to YP7),
//     YARN_IGNORE_PATH, COREPACK_ENV_FILE=0 (a .corepack.env of the project is not read, YC0 and YC1), no environment file
//     (YE2), scripts, builds and constraints off, checksumBehavior throw, and the registry fixed by closure (a proxy, or
//     https://registry.yarnpkg.com); TLS: NODE_USE_SYSTEM_CA=1 and the caller's SSL_CERT_FILE (decision « Magasin système »);
//   - a zip whose sha512 is a yarn.lock checksum enters with that proof; the zip of a conditional entry without checksum enters
//     only when the archive, downloaded by closure's own client and checked against the reviewed supplement, holds exactly the
//     same files as the zip; any other zip is refused.
// Canaries and witnesses: ../../../banc/yarn_canaris.sh, yarn_registre.sh, yarn_parents.sh, yarn_projet.sh.

import (
	"archive/tar"
	"archive/zip"
	"bytes"
	"compress/gzip"
	"crypto/rand"
	"crypto/sha512"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/format/jsonstrict"
	"closure/internal/format/yamlstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// DefaultYarnRegistry is yarn's own default registry (npmRegistryServer of yarn 4.18.0), written explicitly by closure.
const DefaultYarnRegistry = "https://registry.yarnpkg.com"

// yarnRcName draws the name of closure's settings file for one run of yarn (YARN_RC_FILENAME). yarn looks for that name in
// every parent directory of the copy too, so the name must not be known in advance: with a fixed name, a parent of the output
// (or the sources themselves, when the output is inside them) could carry one, whose plugins yarn loads (measured, YP5 and
// YP6 of cadrage-yarn-registre.md). yarn reads no .yarnrc.yml either, the project's being read by the gates, then removed.
func yarnRcName() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	return ".closure-yarnrc-" + hex.EncodeToString(b) + ".yml", nil
}

// YarnGateError is a refusal of a yarn 2+ project before yarn runs. Unsupported: the project uses something closure does not
// serve (the façade's code 8); otherwise the project could not be read.
type YarnGateError struct {
	Unsupported bool
	Msg         string
}

func (e *YarnGateError) Error() string { return e.Msg }

func gateUnsupported(format string, a ...any) error {
	return &YarnGateError{true, fmt.Sprintf(format, a...)}
}

func gateRejected(format string, a ...any) error {
	return &YarnGateError{false, fmt.Sprintf(format, a...)}
}

var yarnrcAllowed = map[string]bool{"nodeLinker": true, "nmMode": true, "nmHoistingLimits": true, "nmSelfReferences": true,
	"pnpMode": true, "pnpFallbackMode": true, "compressionLevel": true, "enableTelemetry": true, "enableScripts": true,
	"enableGlobalCache": true, "enableImmutableInstalls": true, "enableImmutableCache": true, "enableMirror": true,
	"defaultSemverRangePrefix": true, "supportedArchitectures": true, "packageExtensions": true, "enableHardenedMode": true,
	"enableTransparentWorkspaces": true, "logFilters": true, "enableProgressBars": true, "enableColors": true,
	"enableInlineBuilds": true, "enableMessageNames": true, "preferInteractive": true}

var reYarnVersion = regexp.MustCompile(`^yarn@(4\.[0-9]+\.[0-9]+)(\+sha(?:224|256|384|512)\.[0-9a-f]+)?$`)

// IsBerry says whether the yarn.lock of the package directory is Yarn 2+ (it carries __metadata).
func IsBerry(dir string) bool {
	b, err := os.ReadFile(filepath.Join(dir, "yarn.lock"))
	return err == nil && (strings.HasPrefix(string(b), "__metadata:") || strings.Contains(string(b), "\n__metadata:"))
}

// IsYarnRegistry says whether the entry is a registry package of a yarn 2+ lockfile: yarn downloads it, not closure.
func IsYarnRegistry(e common.Entry) bool {
	return e.Type == "npm" && common.Val(e.Form) == common.YarnZip && e.Source == "registry"
}

// nameVersion is a package of yarn.lock (npm name, version).
type nameVersion struct{ name, version string }

type yarnLock struct {
	sums        map[string]nameVersion // sha512 of the cache zips (checksum 10c0/<hex>) -> package (the base package of a patch)
	conditional map[string]nameVersion // zip name prefix -> conditional entry without checksum
	condAll     map[nameVersion]bool   // every entry with conditions, checksum or not
	built       []string               // packages that a dependenciesMeta of an entry marks built: true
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

// zipPrefix is the start of the name of yarn's zip for an npm package: the scope keeps its "@", "/" becomes "-".
func zipPrefix(nv nameVersion) string {
	return strings.ReplaceAll(nv.name, "/", "-") + "-npm-" + nv.version + "-"
}

// readYarnLock reads yarn.lock as the YAML document it is, checks the resolution of every entry against the exact forms
// allowed, and collects the checksums.
func readYarnLock(dir string) (*yarnLock, error) {
	t, err := common.Text(filepath.Join(dir, "yarn.lock"))
	if err != nil {
		return nil, gateRejected("yarn: %v", err)
	}
	v, err := yamlstrict.Read(t)
	if err != nil {
		return nil, gateRejected("yarn: yarn.lock: %v", err)
	}
	doc, ok := v.(*value.Object)
	if !ok || !doc.A("__metadata") {
		return nil, gateRejected("yarn: yarn.lock: Yarn 2+ document expected")
	}
	l := &yarnLock{sums: map[string]nameVersion{}, conditional: map[string]nameVersion{}, condAll: map[nameVersion]bool{}}
	for _, k := range doc.Keys() {
		if k == "__metadata" {
			continue
		}
		e, ok := doc.Get(k).(*value.Object)
		if !ok {
			return nil, gateRejected("yarn: yarn.lock: entry %q is not a mapping", k)
		}
		r, ok := e.Get("resolution").(string)
		if !ok {
			return nil, gateRejected("yarn: yarn.lock: entry %q has no readable resolution", k)
		}
		l.built = append(l.built, builtMeta(e)...)
		var nv nameVersion
		npm := false
		switch {
		case reNpm.MatchString(r):
			m := reNpm.FindStringSubmatch(r)
			nv, npm = nameVersion{m[1], m[2]}, true
		case reWorkspace.MatchString(r):
		case rePatch.MatchString(r):
			m := rePatch.FindStringSubmatch(r)
			if m[1] != m[2] || m[3] != m[4] {
				return nil, gateUnsupported("yarn: %s: patch of another package or version", r)
			}
			nv = nameVersion{m[2], m[3]}
		default:
			proto := "unknown"
			if _, rest := splitIdent(r); strings.Contains(rest, ":") {
				proto, _, _ = strings.Cut(rest, ":")
			}
			return nil, gateUnsupported("yarn: %s: protocol %s: is not served by closure (only npm:, workspace:, yarn's built-in patch:)", r, proto)
		}
		sum := ""
		if c, ok := e.Lookup("checksum"); ok {
			s, _ := c.(string)
			m := reSum.FindStringSubmatch(s)
			if m == nil {
				return nil, gateRejected("yarn: %s: unreadable checksum", r)
			}
			sum = m[1]
		}
		if nv.name != "" && e.A("conditions") {
			l.condAll[nv] = true
		}
		switch {
		case sum != "" && nv.name != "":
			l.sums[sum] = nv
		case sum != "":
			l.sums[sum] = nameVersion{}
		case npm && e.A("conditions"):
			l.conditional[zipPrefix(nv)] = nv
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

// YarnGates refuses, before any execution of yarn, what could run third-party code or fetch outside the closure. It returns
// the project's allowed settings, the yarn version pinned by packageManager and the lockfile read by the gate. With the
// workspaces option (focus true), yarn runs "workspaces focus", which has no --mode skip-build: a package that dependenciesMeta
// marks built: true would then run its scripts, so such a project is refused (cadrage-yarn-workspaces.md, additif).
func YarnGates(dir string, focus bool) (*value.Object, string, error) {
	rc, v, _, err := yarnGates(dir, focus)
	return rc, v, err
}

func yarnGates(dir string, focus bool) (*value.Object, string, *yarnLock, error) {
	pj, err := common.Text(filepath.Join(dir, "package.json"))
	if err != nil {
		return nil, "", nil, gateRejected("yarn: %v", err)
	}
	v, err := jsonstrict.Unmarshal([]byte(pj))
	if err != nil {
		return nil, "", nil, gateRejected("yarn: package.json: %v", err)
	}
	p, _ := v.(*value.Object)
	if p == nil {
		return nil, "", nil, gateRejected("yarn: package.json: object expected")
	}
	pm, _ := p.Get("packageManager").(string)
	m := reYarnVersion.FindStringSubmatch(pm)
	if m == nil {
		return nil, "", nil, gateUnsupported("yarn 2+: package.json must pin yarn 4 in packageManager (found %q)", pm)
	}
	rc := value.NewObject()
	if t, err := common.Text(filepath.Join(dir, ".yarnrc.yml")); err == nil {
		x, err := yamlstrict.Read(t)
		if err != nil {
			return nil, "", nil, gateRejected("yarn: .yarnrc.yml: %v", err)
		}
		if x != nil {
			o, ok := x.(*value.Object)
			if !ok {
				return nil, "", nil, gateRejected("yarn: .yarnrc.yml: mapping expected")
			}
			for _, k := range o.Keys() {
				if !yarnrcAllowed[k] {
					return nil, "", nil, gateUnsupported("yarn: .yarnrc.yml: key %s is not allowed by closure", k)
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
			return nil, "", nil, gateUnsupported("yarn 2+: dependenciesMeta marks %s built: true, whose scripts yarn would run under workspaces focus (no --mode skip-build): not served with the workspaces option", b[0])
		}
	}
	return rc, m[1], lock, nil
}

// YarnArgs is the yarn command of the prefetch: "install --immutable --mode skip-build" without the workspaces option, as
// Hermeto; with it, "workspaces focus <names>" (focus takes no --mode skip-build; the scripts are stripped from the copy).
func YarnArgs(workspaces []string) []string {
	if len(workspaces) == 0 {
		return []string{"install", "--immutable", "--mode", "skip-build"}
	}
	return append([]string{"workspaces", "focus"}, workspaces...)
}

// StripScripts removes the "scripts" key of every package.json of the disposable copy (root, workspaces, nested ones and any
// other: node_modules is not copied), so that no lifecycle script of the project runs, whatever yarn command follows.
func StripScripts(src string) error {
	return filepath.WalkDir(src, func(p string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() || d.Name() != "package.json" {
			return err
		}
		rel, _ := filepath.Rel(src, p)
		t, err := common.Text(p)
		if err != nil {
			return gateRejected("yarn: %s: %v", rel, err)
		}
		v, err := jsonstrict.Unmarshal([]byte(t))
		if err != nil {
			return gateRejected("yarn: %s: %v", rel, err)
		}
		o, ok := v.(*value.Object)
		if !ok {
			return gateRejected("yarn: %s: object expected", rel)
		}
		if _, ok := o.Remove("scripts"); !ok {
			return nil
		}
		return os.WriteFile(p, jsonstrict.Marshal(o, jsonstrict.Options{Indent: 2}), 0o644)
	})
}

// yarnCopy copies the package directory, without node_modules nor yarn's own caches and install state.
func yarnCopy(from, to string) error {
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
			return gateUnsupported("yarn: %s: symbolic links in the package are not copied", rel)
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

// YarnEnviron keeps only what yarn needs: PATH and corepack's settings (to find the pinned yarn); everything else (YARN_*,
// NODE_OPTIONS, proxies, npm settings) is dropped, HOME is new. Added: YARN_RC_FILENAME (rcName, drawn for the run: no
// settings file but closure's) and YARN_IGNORE_PATH (no yarnPath), COREPACK_ENV_FILE=0 (no .corepack.env of the project), and the TLS trust of the owner's decision
// « Magasin système »: NODE_USE_SYSTEM_CA=1, as Hermeto (yarn/utils.py, l. 36), and the caller's SSL_CERT_FILE, as for go.
func YarnEnviron(home, rcName string) []string {
	r := []string{"HOME=" + home, "XDG_CONFIG_HOME=" + filepath.Join(home, ".config"), "CI=1", "YARN_RC_FILENAME=" + rcName,
		"YARN_IGNORE_PATH=1", "NODE_USE_SYSTEM_CA=1"}
	for _, kv := range os.Environ() {
		k, _, _ := strings.Cut(kv, "=")
		if k == "PATH" || k == "SSL_CERT_FILE" || (strings.HasPrefix(k, "COREPACK_") && k != "COREPACK_ENV_FILE") {
			r = append(r, kv)
		}
	}
	return append(r, "COREPACK_ENV_FILE=0")
}

// yarnSettings writes closure's settings for yarn into the copy (allowed keys of the project, then the tool's settings) and
// removes the project's .yarnrc.yml from it (already read by the gates; yarn reads only rcName). auth is the base64 of
// "login:password" of the yarn proxy ("": none), given as npmAlwaysAuth and npmAuthIdent at the top level (chapter
// « mandataires », MY1: the header goes to the registry only; MY2: the base64 form, which never holds "${", unlike Hermeto's
// clear form); the file is then 0600, and removed with the copy.
func yarnSettings(src string, rc *value.Object, global, registry, rcName, auth string) error {
	for _, kv := range [][2]any{{"enableGlobalCache", true}, {"globalFolder", global}, {"enableMirror", false},
		{"enableScripts", false}, {"enableConstraintsChecks", false}, {"checksumBehavior", "throw"},
		{"enableImmutableInstalls", true}, {"enableTelemetry", false}, {"npmRegistryServer", registry},
		{"unsafeHttpWhitelist", []any{}}, {"enableStrictSsl", true}, {"enableNetwork", true}, {"injectEnvironmentFiles", []any{}}} {
		rc.Set(kv[0].(string), kv[1])
	}
	mode := os.FileMode(0o644)
	if auth != "" {
		rc.Set("npmAlwaysAuth", true)
		rc.Set("npmAuthIdent", auth)
		mode = 0o600
	}
	if err := os.Remove(filepath.Join(src, ".yarnrc.yml")); err != nil && !errors.Is(err, fs.ErrNotExist) {
		return err
	}
	return os.WriteFile(filepath.Join(src, rcName), jsonstrict.Marshal(rc, jsonstrict.Options{Indent: 2}), mode)
}

// yarnZip is one zip of yarn's cache, controlled.
type yarnZip struct {
	name  string // file name in the cache
	b     []byte
	nv    nameVersion
	proof []string
}

// tail returns the last n bytes of s.
func tail(s string, n int) string {
	if len(s) > n {
		return s[len(s)-n:]
	}
	return s
}

// runYarn fills a fresh global folder with yarn's cache for the package in dir (only the given workspaces and what they reach
// when the list is not empty), then controls every zip; nothing is returned unless every zip passes.
func (f *Closure) runYarn(dir, tmp string, workspaces []string, o Options) ([]yarnZip, error) {
	rc, version, lock, err := yarnGates(dir, len(workspaces) > 0)
	if err != nil {
		return nil, err
	}
	src := filepath.Join(tmp, "src")
	if err := yarnCopy(dir, src); err != nil {
		return nil, err
	}
	if err := StripScripts(src); err != nil {
		return nil, err
	}
	registry := o.YarnRegistry
	if registry == "" {
		registry = DefaultYarnRegistry
	}
	registry = strings.TrimSuffix(registry, "/")
	global := filepath.Join(tmp, "global")
	rcName, err := yarnRcName()
	if err != nil {
		return nil, err
	}
	if err := yarnSettings(src, rc, global, registry, rcName, o.YarnAuth); err != nil {
		return nil, err
	}
	home := filepath.Join(tmp, "home")
	if err := os.MkdirAll(home, 0o755); err != nil {
		return nil, err
	}
	run := func(args ...string) (string, error) {
		c := exec.Command("yarn", args...)
		c.Dir, c.Env = src, YarnEnviron(home, rcName)
		out, err := c.CombinedOutput()
		return string(out), err
	}
	out, err := run("--version")
	if err != nil || strings.TrimSpace(out) != version {
		return nil, fmt.Errorf("yarn: version %q, packageManager pins %s (%v)", strings.TrimSpace(tail(out, 200)), version, err)
	}
	args := YarnArgs(workspaces)
	if o.Log != nil {
		o.Log(fmt.Sprintf("yarn %s: %s, registry %s", version, strings.Join(args, " "), registry))
		if o.YarnAuth != "" {
			o.Log("yarn: proxy credentials given to yarn in its own settings file (0600), never logged")
		}
	}
	out, err = run(args...)
	if err != nil {
		return nil, fmt.Errorf("yarn %s failed (%v): %s", args[0], err, tail(out, 2000))
	}
	return f.controlYarnCache(filepath.Join(global, "cache"), lock, registry, o)
}

// controlYarnCache controls every zip of yarn's cache: a yarn.lock checksum, or the zip of a conditional entry whose archive,
// checked against the supplement, holds the same files; anything else is refused, and one refusal refuses the whole cache.
func (f *Closure) controlYarnCache(cache string, lock *yarnLock, registry string, o Options) ([]yarnZip, error) {
	es, err := os.ReadDir(cache)
	if err != nil {
		return nil, fmt.Errorf("yarn: cache: %v", err)
	}
	var r []yarnZip
	seenCond := map[string]string{}
	for _, d := range es {
		if d.IsDir() || !d.Type().IsRegular() || !strings.HasSuffix(d.Name(), ".zip") {
			if d.Name() == ".gitignore" && d.Type().IsRegular() {
				continue
			}
			return nil, fmt.Errorf("yarn: cache: unexpected entry %s", d.Name())
		}
		b, err := os.ReadFile(filepath.Join(cache, d.Name()))
		if err != nil {
			return nil, err
		}
		h := sha512.Sum512(b)
		if nv, ok := lock.sums[hex.EncodeToString(h[:])]; ok {
			r = append(r, yarnZip{d.Name(), b, nv, []string{"sha512", "yarn.lock"}})
			continue
		}
		var nv nameVersion
		found := false
		for p, x := range lock.conditional {
			if strings.HasPrefix(d.Name(), p) {
				nv, found = x, true
			}
		}
		if !found {
			return nil, fmt.Errorf("yarn: %s matches no yarn.lock checksum", d.Name())
		}
		if prev, ok := seenCond[zipPrefix(nv)]; ok {
			return nil, fmt.Errorf("yarn: two zips for the conditional entry %s@%s: %s and %s", nv.name, nv.version, prev, d.Name())
		}
		seenCond[zipPrefix(nv)] = d.Name()
		if err := f.checkConditional(nv, b, registry, o); err != nil {
			return nil, fmt.Errorf("yarn: %s: %v", d.Name(), err)
		}
		r = append(r, yarnZip{d.Name(), b, nv, []string{"sha512", "supplement", "contents equal to the archive"}})
	}
	sort.Slice(r, func(i, j int) bool { return r[i].name < r[j].name })
	return r, nil
}

// archiveURL is the registry address of the archive of an npm package.
func archiveURL(registry string, nv nameVersion) string {
	base := nv.name[strings.LastIndex(nv.name, "/")+1:]
	return strings.TrimSuffix(registry, "/") + "/" + nv.name + "/-/" + base + "-" + nv.version + ".tgz"
}

// checkConditional downloads the archive of a conditional entry with closure's own client (no cache), checks it against the
// reviewed supplement, and compares its files with those of yarn's zip.
func (f *Closure) checkConditional(nv nameVersion, z []byte, registry string, o Options) error {
	e := common.Entry{Type: "npm", Name: nv.name, Version: &nv.version, Source: "registry"}
	sup, ok := f.Supplement[supplementKey(e)]
	if !ok {
		return common.Refuse("no supplement for the conditional entry %s", common.Purl(e))
	}
	net := o.YarnNet
	if net == nil {
		net = f.Net
	}
	// closure's own URL: the canonical registry address, which a proxy rule of the client rewrites
	b, err := net.Get(archiveURL(DefaultYarnRegistry, nv), "")
	if err != nil {
		return err
	}
	okv, err := verifySupplement(b, sup)
	if err != nil {
		return err
	}
	if !okv {
		return common.Refuse("the archive differs from the supplement")
	}
	return CompareArchiveZip(b, z, nv.name)
}

// verifySupplement checks b against every digest of the supplement that closure can compute; at least one strong one.
func verifySupplement(b []byte, sup common.Digests) (bool, error) {
	strong := false
	for _, h := range sup {
		var got string
		switch h.Alg {
		case "sha512":
			s := sha512.Sum512(b)
			got = hex.EncodeToString(s[:])
		case "sha256":
			got = digest.SHA256(b)
		default:
			continue
		}
		if got != h.Hex {
			return false, nil
		}
		strong = true
	}
	if !strong {
		return false, common.Refuse("the supplement has no sha512 nor sha256")
	}
	return true, nil
}

// CompareArchiveZip compares the regular files of an npm archive (under package/) with those of yarn's zip (under
// node_modules/<name>/). Anything it cannot read is a refusal: a member that is neither a regular file nor a directory, a name
// twice on either side, a member outside its prefix, a path on one side only, a different content.
func CompareArchiveZip(tgz, z []byte, name string) error {
	a := map[string][]byte{}
	gz, err := gzip.NewReader(bytes.NewReader(tgz))
	if err != nil {
		return common.Refuse("archive: %v", err)
	}
	tr := tar.NewReader(gz)
	for {
		h, err := tr.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			return common.Refuse("archive: %v", err)
		}
		switch h.Typeflag {
		case tar.TypeDir:
			continue
		case tar.TypeReg:
		default:
			return common.Refuse("archive: %s is not a regular file", h.Name)
		}
		p := path.Clean(h.Name)
		rel, ok := strings.CutPrefix(p, "package/")
		if !ok || rel == "" || p != h.Name {
			return common.Refuse("archive: %s is outside package/", h.Name)
		}
		if _, dup := a[rel]; dup {
			return common.Refuse("archive: %s twice", h.Name)
		}
		c, err := io.ReadAll(tr)
		if err != nil {
			return common.Refuse("archive: %v", err)
		}
		a[rel] = c
	}
	zr, err := zip.NewReader(bytes.NewReader(z), int64(len(z)))
	if err != nil {
		return common.Refuse("zip: %v", err)
	}
	prefix := "node_modules/" + name + "/"
	got := map[string][]byte{}
	for _, x := range zr.File {
		mode := x.Mode()
		if mode.IsDir() {
			continue
		}
		if !mode.IsRegular() {
			return common.Refuse("zip: %s is not a regular file", x.Name)
		}
		rel, ok := strings.CutPrefix(x.Name, prefix)
		if !ok || rel == "" || path.Clean(x.Name) != x.Name {
			return common.Refuse("zip: %s is outside %s", x.Name, prefix)
		}
		if _, dup := got[rel]; dup {
			return common.Refuse("zip: %s twice", x.Name)
		}
		rc, err := x.Open()
		if err != nil {
			return common.Refuse("zip: %v", err)
		}
		c, err := io.ReadAll(rc)
		rc.Close()
		if err != nil {
			return common.Refuse("zip: %v", err)
		}
		got[rel] = c
	}
	for p, c := range a {
		g, ok := got[p]
		if !ok {
			return common.Refuse("%s: in the archive, not in the zip", p)
		}
		if !bytes.Equal(c, g) {
			return common.Refuse("%s: content differs between the archive and the zip", p)
		}
	}
	for p := range got {
		if _, ok := a[p]; !ok {
			return common.Refuse("%s: in the zip, not in the archive", p)
		}
	}
	return nil
}

// yarnDownloads runs yarn for each yarn 2+ package whose entries were not refused before, controls its cache and writes the
// zips into the closure (yarn/cache/<zip>). It returns the sha256 of the written zip by package (name, version), and the
// packages of the failed yarn packages, with the reason.
func (f *Closure) yarnDownloads(src string, packages []lockfiles.Package, o Options) (map[nameVersion]string, map[nameVersion]string, error) {
	written := map[nameVersion]string{}
	failed := map[nameVersion]string{}
	refused := map[string]bool{}
	for _, x := range f.RefusedEntries {
		refused[common.Purl(x.Entry)] = true
	}
	n := 0
	for _, pk := range packages {
		dir := filepath.Join(src, pk.Path)
		if pk.Type != "yarn" || !IsBerry(dir) {
			continue
		}
		l, err := lockfiles.Readers["yarn"](src, pk.Path, pk.Options)
		if err != nil {
			return nil, nil, err
		}
		gl, err := readYarnLock(dir)
		if err != nil {
			return nil, nil, err
		}
		if f.yarnCond == nil {
			f.yarnCond = map[nameVersion]bool{}
		}
		for k := range gl.condAll { // packages with conditions in yarn.lock (checksum or not): left without zip by yarn
			f.yarnCond[k] = true
		}
		gated, mainPurl := false, ""
		for _, e := range l.Entries {
			gated = gated || refused[common.Purl(e)]
			if e.Source == "local" && common.Val(e.URL) == common.PosixRelative(src, dir) {
				mainPurl = common.Purl(e)
			}
		}
		if mainPurl == "" {
			mainPurl = "yarn " + common.PosixRelative(src, dir)
		}
		leaveOut := func(why string) { // every entry of a refused package stays in the SBOM, refused with the package's reason
			for _, e := range l.Entries {
				if e.Version != nil && e.Source == "registry" {
					failed[nameVersion{e.Name, *e.Version}] = fmt.Sprintf("yarn 2+: package %s refused: %s", mainPurl, why)
				}
			}
		}
		if gated { // refused by the entries already (a conditional entry without supplement): yarn does not run
			leaveOut("another entry of yarn.lock is refused, yarn did not run")
			continue
		}
		tmp := filepath.Join(f.Output, "tmp-yarn", fmt.Sprint(n))
		n++
		zs, err := f.runYarn(dir, tmp, pk.Options.Workspaces, o)
		removeAll(tmp)
		if err != nil {
			var g *YarnGateError
			if errors.As(err, &g) {
				return nil, nil, err
			}
			f.refuse(mainPurl, err.Error())
			leaveOut(err.Error())
			continue
		}
		equal, cond := 0, 0
		for _, z := range zs {
			url := ""
			purls := []string(nil)
			if z.nv.name != "" {
				url = archiveURL(DefaultYarnRegistry, z.nv)
				purls = []string{common.Purl(common.Entry{Type: "npm", Name: z.nv.name, Version: &z.nv.version, Source: "registry"})}
			}
			s, err := f.Write("yarn/cache/"+z.name, z.b, url, z.proof, purls)
			if err != nil {
				return nil, nil, err
			}
			if z.proof[1] == "yarn.lock" {
				equal++
			} else {
				cond++
			}
			if z.nv.name != "" && !strings.Contains(z.name, "-patch-") {
				written[z.nv] = s
			}
		}
		if o.Log != nil {
			o.Log(fmt.Sprintf("yarn cache: %d zips equal to yarn.lock, %d conditional checked against the supplement", equal, cond))
		}
	}
	_ = os.Remove(filepath.Join(f.Output, "tmp-yarn"))
	return written, failed, nil
}
