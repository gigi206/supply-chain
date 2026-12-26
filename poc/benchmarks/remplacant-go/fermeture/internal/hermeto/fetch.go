package hermeto

import (
	"bytes"
	"compress/gzip"
	"errors"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"
	"unicode/utf8"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/environment"
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/network"
	"closure/internal/regproxy"
	"closure/internal/rpm"
	"closure/internal/value"
)

// Placeholder is replaced by --for-output-dir in .build-config.json (literally, once: nothing else is substituted).
const Placeholder = "${output_dir}"

// envDir is the work directory of the tool's env inside the output.
const envDir = "closure-env"

// safePath: the output directory and --for-output-dir must need no escaping in a file: URL, XML, TOML or shell, so that
// replacing one by the other in every file is exact (the Konflux task uses /var/workdir/cachi2/output and /cachi2/output).
var safePath = regexp.MustCompile(`^/[A-Za-z0-9._/-]*$`)

// BuildConfig is .build-config.json: Hermeto's schema; the values hold Placeholder where the output directory goes.
type BuildConfig struct {
	Variables [][2]string
	Files     [][2]string // (absolute path, template)
	DNF       *value.Object
}

func (c BuildConfig) json() []byte {
	vs := []any{}
	for _, v := range c.Variables {
		vs = append(vs, value.Of("name", v[0], "value", v[1]))
	}
	fs := []any{}
	for _, f := range c.Files {
		fs = append(fs, value.Of("abspath", f[0], "template", f[1]))
	}
	o := value.Of("environment_variables", vs, "project_files", fs)
	if c.DNF != nil {
		o.Add("options", value.Of("rpm", value.Of("dnf", c.DNF)))
	}
	return jsonstrict.Marshal(o, jsonstrict.Options{Indent: 2})
}

func readBuildConfig(output string) (BuildConfig, error) {
	var c BuildConfig
	t, err := common.Text(filepath.Join(output, ".build-config.json"))
	if err != nil {
		return c, fail(codeBase, "%v", err)
	}
	v, err := jsonstrict.Unmarshal([]byte(t))
	if err != nil {
		return c, fail(codeBase, ".build-config.json: %v", err)
	}
	o, ok := v.(*value.Object)
	if !ok {
		return c, fail(codeBase, ".build-config.json: object expected")
	}
	// a field there with another type is refused; null is admitted for options only, as by Hermeto
	list := func(k string) ([]any, error) {
		l, ok := o.Get(k).([]any)
		if !ok && o.A(k) {
			return nil, fail(codeBase, ".build-config.json: %s must be a list", k)
		}
		return l, nil
	}
	object := func(p *value.Object, k, name string) (*value.Object, error) {
		x, ok := p.Get(k).(*value.Object)
		if !ok && p.Get(k) != nil {
			return nil, fail(codeBase, ".build-config.json: %s must be an object", name)
		}
		return x, nil
	}
	vs, err := list("environment_variables")
	if err != nil {
		return c, err
	}
	for _, x := range vs {
		e, _ := x.(*value.Object)
		n, ok1 := e.Get("name").(string)
		val, ok2 := e.Get("value").(string)
		if e == nil || !ok1 || !ok2 {
			return c, fail(codeBase, ".build-config.json: unreadable variable")
		}
		c.Variables = append(c.Variables, [2]string{n, val})
	}
	fs, err := list("project_files")
	if err != nil {
		return c, err
	}
	for _, x := range fs {
		e, _ := x.(*value.Object)
		p, ok1 := e.Get("abspath").(string)
		t, ok2 := e.Get("template").(string)
		if e == nil || !ok1 || !ok2 || !filepath.IsAbs(p) {
			return c, fail(codeBase, ".build-config.json: unreadable project file")
		}
		c.Files = append(c.Files, [2]string{p, t})
	}
	opts, err := object(o, "options", "options")
	if err != nil {
		return c, err
	}
	r, err := object(opts, "rpm", "options.rpm")
	if err != nil {
		return c, err
	}
	if c.DNF, err = object(r, "dnf", "options.rpm.dnf"); err != nil {
		return c, err
	}
	if c.DNF != nil {
		if err := checkDNF(c.DNF); err != nil {
			return c, fail(codeBase, ".build-config.json: %v", err)
		}
	}
	return c, nil
}

// FetchDeps runs the closure for the request and prepares, once, everything the later commands need.
func FetchDeps(req *Request, source, output, sbomType string, cfg Config, log logFunc) error {
	settings := cfg.Settings
	if !safePath.MatchString(output) {
		return fail(codeUnsupported, "output directory %s: only [A-Za-z0-9._/-] are supported", output)
	}
	sup, used, err := supplements(source, req.Packages)
	if err != nil {
		return err
	}
	for _, f := range used {
		log("INFO", "supplement read: %s", f)
	}
	// generic: Hermeto's names under deps/generic, checked before anything is fetched, as Hermeto validates its lockfile
	generic, err := genericNames(source, req.Packages)
	if err != nil {
		return err
	}
	// yarn 2+: gates before anything runs or is fetched
	var berry []lockfiles.Package
	for _, p := range req.Packages {
		if p.Type == "yarn" && isBerry(filepath.Join(source, p.Path)) {
			if _, _, err := yarnGates(filepath.Join(source, p.Path), len(p.Options.Workspaces) > 0); err != nil {
				return err
			}
			berry = append(berry, p)
		}
	}
	byHost, err := proxyPlan(req, source, cfg.Proxies, log)
	if err != nil {
		return err
	}
	auth, err := proxyCredentials(req, source, cfg, log)
	if err != nil {
		return err
	}
	// bundler without binary (a binary request is refused, input.go): the platform gems of Gemfile.lock are left out, as
	// Hermeto does (bundler/parser.py:96-118; owner's decision « Corriger dans ce rejeu (Reco.) », 11/12/2026)
	opts := closure.Options{Supplement: sup, Wheels: req.Wheels, Settings: settings, Date: date(), GemRubyOnly: true}
	client := network.New(settings.Hosts)
	opts.Net = client
	// the plan and the credentials go to the options (regproxy.Wire): the proxies' prefixes and their header, the transport's
	// rules, the registries of yarn 2+, npm and go with their credentials; yarn 2+'s conditional entries are fetched without the
	// read-only cache (owner's decisions of 07/12/2026)
	if err := regproxy.Wire(&opts, client, byHost, auth, req.Packages, source, regproxy.Log(log)); err != nil {
		return proxyErr(err)
	}
	hasNpm := false
	for _, p := range req.Packages {
		hasNpm = hasNpm || p.Type == "npm"
	}
	if c := os.Getenv("CLOSURE_CACHE"); c != "" {
		// the tool's read-only cache (closure fetch --cache): every file read from it passes the same checks
		log("INFO", "read-only cache: %s", c)
		opts.Net = network.WithCache{Downloader: opts.Net, Dir: c}
		for _, p := range req.Packages {
			if p.Type == "gomod" {
				log("INFO", "gomod: the cache is not read for gomod, the real go downloads")
				break
			}
		}
		if len(berry) > 0 {
			log("INFO", "yarn 2+: the cache is not read for yarn 2+, the real yarn downloads")
		}
		if hasNpm {
			log("INFO", "npm: the cache is not read for package-locks, the real npm downloads")
		}
		for _, p := range req.Packages {
			if p.Type == "pnpm" {
				log("INFO", "pnpm: the cache is not read for pnpm-locks, the real pnpm downloads")
				break
			}
		}
		for _, p := range req.Packages {
			if p.Type == "cargo" {
				log("INFO", "cargo: the cache is not read for cargo packages, the real cargo downloads")
				break
			}
		}
		for _, p := range req.Packages {
			if p.Type == "pip" && req.Wheels {
				log("INFO", "pip: the cache is not read for wheels, the real pip downloads")
				break
			}
		}
	}
	opts.Log = func(s string) { log("INFO", "%s", s) }
	r, err := closure.Fetch(source, output, req.Packages, opts)
	if err != nil {
		var g *closure.YarnGateError
		if errors.As(err, &g) { // a yarn 2+ gate inside the core (a symbolic link in the package, for instance): code 8 or 5
			return gateErr(err)
		}
		return fail(codeRejected, "%v", err)
	}
	// the tool's own SBOMs are renamed first: bom.json is only ever Hermeto's, and is absent after a refusal
	for _, x := range [][2]string{{"bom.json", "closure.bom.cdx.json"}, {"bom.spdx.json", "closure.bom.spdx.json"}} {
		if err := os.Rename(filepath.Join(output, x[0]), filepath.Join(output, x[1])); err != nil {
			return err
		}
	}
	if n := len(r.F.Refusal); n > 0 {
		rs := append([]closure.RefusalPurl(nil), r.F.Refusal...)
		sort.Slice(rs, func(i, j int) bool { return rs[i].Purl+rs[i].Reason < rs[j].Purl+rs[j].Reason })
		for _, x := range rs {
			log("ERROR", "refused %s: %s", x.Purl, x.Reason)
		}
		return fail(codeRejected, "%d packages refused (see the log and closure.json)", n)
	}
	log("INFO", "%d files verified, %d components, %d edges", len(r.F.Files), len(r.Model.Components), len(r.Model.Links))
	n, direct := markProxied(r, byHost)
	if n > 0 {
		log("INFO", "%d components marked as fetched through a registry proxy", n)
	}
	if direct > 0 {
		log("INFO", "%d pip files fetched directly from files.pythonhosted.org (direct URL requirements: the pip proxy serves the index only, as in Hermeto)", direct)
	}
	if err := genericLayout(output, generic); err != nil {
		return err
	}
	summaries, err := rpmRepodata(output)
	if err != nil {
		return err
	}
	if req.Summary {
		for _, c := range r.Model.Components {
			for _, h := range c.Hashes {
				if s, ok := summaries[h[1]]; ok && h[0] == "SHA-256" {
					c.Props = append(c.Props, [2]string{"hermeto:rpm_summary", s})
					break
				}
			}
		}
	}
	bom := r.Model.HermetoCycloneDX(opts.Date)
	if sbomType == "spdx" {
		bom = r.Model.HermetoSPDX(opts.Date)
	}
	if err := os.WriteFile(filepath.Join(output, "bom.json"), bom, 0o644); err != nil {
		return err
	}
	c, err := prepare(output, source, req, len(berry) > 0)
	if err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(output, ".build-config.json"), c.json(), 0o644)
}

// date is the SBOM creation date: SOURCE_DATE_EPOCH when set, otherwise the clock.
func date() time.Time {
	if s := os.Getenv("SOURCE_DATE_EPOCH"); s != "" {
		var n int64
		for _, ch := range s {
			if ch < '0' || ch > '9' {
				return time.Now()
			}
			n = n*10 + int64(ch-'0')
		}
		return time.Unix(n, 0)
	}
	return time.Now()
}

// rpmRepodata writes, inside each deps/rpm/<arch>/<repoid>/, the repodata of its verified rpm files with locations
// relative to the repository (as createrepo_c does for Hermeto's inject-files): nothing in it depends on where the
// output is mounted. It returns the Summary tag of each rpm, by sha256.
func rpmRepodata(output string) (map[string]string, error) {
	summaries := map[string]string{}
	fs, err := environment.ReadClosure(output)
	if err != nil {
		return nil, err
	}
	groups := map[[2]string][]rpm.RepoPackage{}
	for _, f := range fs {
		parts := strings.Split(f.Path, "/")
		if len(parts) != 4 || parts[0] != "rpm" || !strings.HasSuffix(parts[3], ".rpm") {
			continue
		}
		b, err := os.ReadFile(filepath.Join(output, "deps", filepath.FromSlash(f.Path)))
		if err != nil {
			return nil, err
		}
		if digest.SHA256(b) != f.SHA256 {
			return nil, fail(codeRejected, "%s: sha256 differs from closure.json", f.Path)
		}
		p, err := rpm.Read(b)
		if err != nil {
			return nil, fail(codeRejected, "%s: %v", f.Path, err)
		}
		summaries[f.SHA256] = p.Summary
		k := [2]string{parts[1], parts[2]}
		groups[k] = append(groups[k], rpm.RepoPackage{Package: p, Href: parts[3], SHA256: f.SHA256, Size: int64(len(b))})
	}
	for k, pkgs := range groups {
		if err := rpm.WriteRepodata(filepath.Join(output, "deps", "rpm", k[0], k[1]), pkgs, ""); err != nil {
			return nil, err
		}
	}
	return summaries, nil
}

// prepare runs the tool's env (all families but rpm) into <output>/closure-env and its lockfile injection on copies, then
// turns every occurrence of the output directory into Placeholder: in variables, and in text files, which become project
// files written by inject-files. A binary or compressed file holding the output directory refuses the run.
func prepare(output, source string, req *Request, berry bool) (BuildConfig, error) {
	var c BuildConfig
	c.DNF = req.DNF
	work := filepath.Join(output, envDir)
	e, err := environment.PrepareExcept(output, work, "rpm", "yarn")
	if err != nil {
		return c, fail(codeRejected, "env: %v", err)
	}
	for _, u := range e.Uncovered {
		if !strings.HasPrefix(u, "npm: ") && !strings.HasPrefix(u, "files: ") {
			return c, fail(codeUnsupported, "env: %s", u)
		}
	}
	seen := map[string]string{}
	for _, v := range e.Variables {
		if strings.Contains(v[1], Placeholder) {
			return c, fail(codeBase, "variable %s already holds %s", v[0], Placeholder)
		}
		val := strings.ReplaceAll(v[1], output, Placeholder)
		if old, ok := seen[v[0]]; ok && old != val {
			return c, fail(codeBase, "variable %s set twice with different values", v[0])
		}
		seen[v[0]] = val
	}
	if berry {
		for _, v := range yarnVariables() {
			if old, ok := seen[v[0]]; ok && old != v[1] {
				return c, fail(codeBase, "variable %s set twice with different values", v[0])
			}
			seen[v[0]] = v[1]
		}
		// yarn's cache must not hold the output directory (zips excepted: archives of the packages themselves)
		err := filepath.WalkDir(filepath.Join(output, "deps", "yarn"), func(p string, d fs.DirEntry, err error) error {
			if err != nil || d.IsDir() || strings.HasSuffix(p, ".zip") {
				return err
			}
			b, err := os.ReadFile(p)
			if err == nil && bytes.Contains(b, []byte(output)) {
				return fail(codeBase, "%s holds the output directory", p)
			}
			return err
		})
		if err != nil {
			return c, err
		}
	}
	for k, v := range seen {
		c.Variables = append(c.Variables, [2]string{k, v})
	}
	sort.Slice(c.Variables, func(i, j int) bool { return c.Variables[i][0] < c.Variables[j][0] })
	// files written by env
	err = filepath.WalkDir(work, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.Type()&fs.ModeSymlink != 0 {
			t, err := os.Readlink(p)
			if err != nil {
				return err
			}
			if strings.Contains(t, output) {
				return fail(codeBase, "%s: link into the output directory", p)
			}
			return nil
		}
		if !d.Type().IsRegular() {
			return nil
		}
		b, err := os.ReadFile(p)
		if err != nil {
			return err
		}
		if strings.HasSuffix(p, ".gz") {
			if z, err := gzip.NewReader(bytes.NewReader(b)); err == nil {
				if u, err := io.ReadAll(z); err == nil && bytes.Contains(u, []byte(output)) {
					return fail(codeBase, "%s: compressed file holding the output directory", p)
				}
			}
		}
		if !bytes.Contains(b, []byte(output)) {
			return nil
		}
		if !utf8.Valid(b) || bytes.IndexByte(b, 0) >= 0 {
			return fail(codeBase, "%s: binary file holding the output directory", p)
		}
		if bytes.Contains(b, []byte(Placeholder)) {
			return fail(codeBase, "%s already holds %s", p, Placeholder)
		}
		c.Files = append(c.Files, [2]string{p, strings.ReplaceAll(string(b), output, Placeholder)})
		return nil
	})
	if err != nil {
		return c, err
	}
	// lockfiles rewritten by the tool's inject, on copies: the sources are changed by inject-files only, as with Hermeto
	files, err := injectCopies(output, source, req.Packages)
	if err != nil {
		return c, err
	}
	c.Files = append(c.Files, files...)
	sort.Slice(c.Files, func(i, j int) bool { return c.Files[i][0] < c.Files[j][0] })
	return c, nil
}

func injectCopies(output, source string, ps []lockfiles.Package) ([][2]string, error) {
	var sel []lockfiles.Package
	for _, p := range ps {
		if p.Type == "npm" || (p.Type == "yarn" && !isBerry(filepath.Join(source, p.Path))) {
			sel = append(sel, p)
		}
	}
	if len(sel) == 0 {
		return nil, nil
	}
	tmp := filepath.Join(output, ".closure-inject")
	defer os.RemoveAll(tmp)
	for _, p := range sel {
		for _, n := range []string{"package-lock.json", "npm-shrinkwrap.json", "yarn.lock", "package.json"} {
			f := filepath.Join(source, p.Path, n)
			if !common.IsRegularFile(f) {
				continue
			}
			b, err := os.ReadFile(f)
			if err != nil {
				return nil, err
			}
			d := filepath.Join(tmp, p.Path)
			if err := os.MkdirAll(d, 0o755); err != nil {
				return nil, err
			}
			if err := os.WriteFile(filepath.Join(d, n), b, 0o644); err != nil {
				return nil, err
			}
		}
	}
	is, err := environment.Inject(output, tmp, sel)
	if err != nil {
		return nil, fail(codeRejected, "inject: %v", err)
	}
	var r [][2]string
	for _, x := range is {
		b, err := os.ReadFile(x.File)
		if err != nil {
			return nil, err
		}
		rel, err := filepath.Rel(tmp, x.File)
		if err != nil {
			return nil, err
		}
		if bytes.Contains(b, []byte(Placeholder)) {
			return nil, fail(codeBase, "%s already holds %s", rel, Placeholder)
		}
		r = append(r, [2]string{filepath.Join(source, rel), strings.ReplaceAll(string(b), output, Placeholder)})
	}
	return r, nil
}

// genericNames gives, for each artifact of the generic lockfiles requested, its path under deps/generic by download address:
// Hermeto's name (the lockfile's filename, subpath included, or the last name of the address; maven artifacts too).
// A name that is empty, absolute, holds "..", or is given twice is refused, as Hermeto does (PathOutsideRoot,
// "Duplicate filenames"), as is a name that is the directory of another. A lockfile the reader refuses is left to the
// closure, which reports it.
func genericNames(source string, pkgs []lockfiles.Package) (map[string]string, error) {
	r := map[string]string{}
	seen := map[string]bool{}
	for _, p := range pkgs {
		if p.Type != "generic" {
			continue
		}
		fs, err := lockfiles.GenericNames(source, p.Path, p.Options)
		if err != nil {
			continue
		}
		for _, f := range fs {
			n := f.Name
			if n == "" || strings.HasPrefix(n, "/") || common.A(strings.Split(n, "/"), "..") {
				return nil, fail(codeRejected, "generic: file name outside deps/generic: %s", n)
			}
			n = path.Clean(n)
			if n == "." || seen[n] {
				return nil, fail(codeRejected, "generic: file name given twice or empty: %s", f.Name)
			}
			if _, ok := r[f.URL]; ok {
				return nil, fail(codeRejected, "generic: download address given twice: %s", f.URL)
			}
			seen[n] = true
			r[f.URL] = n
		}
	}
	// chapter C14: a name that is also the directory of another (a and a/x.bin) cannot be laid out under deps/generic;
	// refused before anything is fetched (Hermeto fails while writing, code 15), the shortest such name given
	var both []string
	for n := range seen {
		for i := range len(n) {
			if n[i] == '/' && seen[n[:i]] {
				both = append(both, n[:i])
			}
		}
	}
	if len(both) > 0 {
		sort.Strings(both)
		return nil, fail(codeRejected, "generic: file name is also a directory: %s", both[0])
	}
	return r, nil
}

// genericLayout gives the generic artifacts Hermeto's path, deps/generic/<name>, which Containerfiles read literally
// (Hermeto's generic_e2e: "cp -r /tmp/hermeto-output/deps/generic/ /deps"; generic_e2e_maven: deps/generic/ant.jar):
// a hard link to each verified file, re-checked against closure.json first. names (genericNames) gives the name by
// download address; another file of deps/files/ keeps its own name.
func genericLayout(output string, names map[string]string) error {
	fs, err := environment.ReadClosure(output)
	if err != nil {
		return err
	}
	for _, f := range fs {
		n, ok := names[f.URL]
		if !ok {
			parts := strings.Split(f.Path, "/")
			if len(parts) != 2 || parts[0] != "files" {
				continue
			}
			n = parts[1]
		}
		src := filepath.Join(output, "deps", filepath.FromSlash(f.Path))
		b, err := os.ReadFile(src)
		if err != nil {
			return err
		}
		if digest.SHA256(b) != f.SHA256 {
			return fail(codeRejected, "%s: sha256 differs from closure.json", f.Path)
		}
		dst := filepath.Join(output, "deps", "generic", filepath.FromSlash(n))
		if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
			return err
		}
		if err := os.Link(src, dst); err != nil {
			return err
		}
		delete(names, f.URL)
	}
	// every artifact of the generic lockfiles has its name: a file closure.json does not list under the lockfile's address
	// would be missing under deps/generic with the run passing
	if len(names) > 0 {
		var l []string
		for u, n := range names {
			l = append(l, n+" ("+u+")")
		}
		sort.Strings(l)
		return fail(codeRejected, "generic: not found in closure.json: %s", strings.Join(l, ", "))
	}
	return nil
}
