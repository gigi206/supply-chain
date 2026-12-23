package closure

import (
	"fmt"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"closure/internal/common"
	"closure/internal/format/jsonstrict"
	"closure/internal/licenses"
	"closure/internal/lockfiles"
	"closure/internal/network"
	"closure/internal/pyrepr"
	"closure/internal/sbom"
	"closure/internal/value"
)

// Options holds the options of one run.
type Options struct {
	Supplement   map[string]common.Digests
	Wheels       bool
	Settings     Settings
	Net          network.Downloader // nil: real client limited to the reviewed hosts
	Git          string             // "": DefaultGit()
	Date         time.Time          // SPDX creation date
	GoProxy      string             // GOPROXY of go for gomod ("": DefaultGoProxy)
	GoLogin      string             // login of the gomod proxy, given to go in its netrc file ("": none); never logged
	GoPassword   string             // password of the gomod proxy, with GoLogin; never logged
	Log          func(string)       // notes for the caller's log (go used, cache not read for gomod); nil: none
	YarnRegistry string             // npmRegistryServer of yarn for yarn 2+ ("": DefaultYarnRegistry)
	YarnAuth     string             // base64 of "login:password" for the yarn 2+ proxy ("": none); never logged
	YarnNet      network.Downloader // client of closure for the archives of the conditional yarn 2+ entries, without the read-only cache (nil: Net)
	NpmRegistry  string             // registry of npm for package-locks ("": DefaultNpmRegistry): the proxy of the npm type
	NpmAuth      string             // base64 of "login:password" for the npm proxy ("": none); never logged
	// cargo by the real cargo (cargo.go): the cargo proxy's request prefix ("": crates.io), its credentials (base64 of
	// "login:password", never logged) and the reading of its config.json, without or with them, for the gate
	CargoRegistry   string
	CargoAuth       string
	CargoConfigJSON func(withCreds bool) ([]byte, error)
	// pnpm by the real pnpm (pnpm.go): the pnpm proxy's prefix ("": https://registry.npmjs.org/), its credentials (base64 of
	// "login:password", never logged) and its mark in Hermeto's bom.json (regproxy.Mark: the store holds no address)
	PnpmRegistry string
	PnpmAuth     string
	PnpmMark     string
	// pip's wheels by the real pip (pip.go): the pip proxy's credentials, given to pip in its netrc file; never logged
	PipLogin    string
	PipPassword string
	// gems by the real gem (gem.go): the bundler proxy's request prefix ("": none) and its credentials, given to gem in its
	// gemrc; never logged. GemRubyOnly: only the "ruby" gems of the registry (the façade without binary, as Hermeto)
	GemProxy    string
	GemLogin    string
	GemPassword string
	GemRubyOnly bool
}

// Result is the outcome of one run.
type Result struct {
	F         *Closure
	Completed []common.Entry
	Model     *sbom.Model
	Proxied   map[string]string // PURL -> proxy mark, for the entries a package manager fetched through a proxy (pnpm)
}

// scopeTypes: the "dev" scope of these types is read from their lockfile (npm, yarn, pnpm, composer, poetry, Pipfile).
var scopeTypes = map[string]bool{"npm": true, "yarn": true, "pnpm": true, "composer": true, "poetry": true, "pipfile": true}

// Fetch mirrors the main closing step of fermer.py: reading, verified downloads, hidden crates, conan sources, go.mod files of the graph,
// Go vendor/, git references; then bom.json (CycloneDX 1.6), bom.spdx.json (SPDX 2.3), closure.json and the
// Maven checksums.
func Fetch(src, output string, packages []lockfiles.Package, o Options) (*Result, error) {
	src = common.Resolve(src)
	if es, err := os.ReadDir(output); err == nil && len(es) > 0 {
		return nil, common.Refuse("output not empty")
	}
	if err := os.MkdirAll(output, 0o755); err != nil {
		return nil, err
	}
	if o.Net == nil {
		o.Net = network.New(o.Settings.Hosts)
	}
	if o.Git == "" {
		o.Git = DefaultGit()
	}
	if o.Date.IsZero() {
		o.Date = time.Now()
	}
	// yarn 2+: the gates before anything is read, fetched or run (owner's decision « Refuser », 07/12/2026)
	for _, p := range packages {
		if d := filepath.Join(src, p.Path); p.Type == "yarn" && IsBerry(d) {
			if _, _, err := YarnGates(d, len(p.Options.Workspaces) > 0); err != nil {
				return nil, err
			}
		}
	}
	wasRead, err := Read(src, packages)
	if err != nil {
		return nil, err
	}
	es, err := pypiFiles(wasRead.Entries, o.Wheels, o.Settings.Wheels, o.Net)
	if err != nil {
		return nil, err
	}
	if o.GemRubyOnly {
		es = gemRubyOnly(es)
	}
	es = gradleGroups(es)
	f := NewClosure(output, o.Supplement, o.Wheels, o.Settings, o.Net, o.Git)
	f.pip = &pipState{login: o.PipLogin, password: o.PipPassword, log: o.Log}
	f.modules = gradleModules(es)
	f.collisions = npmCollisions(es)
	if f.shared, err = artifactsShared(src, packages); err != nil {
		return nil, err
	}
	for _, p := range packages {
		if p.Type == "deb" {
			repos, err := lockfiles.DebRepositories(src, p.Path)
			if err != nil {
				return nil, err
			}
			f.prepareDeb(repos)
		}
	}
	for _, x := range f.DistroUnknown {
		if o.Log != nil {
			o.Log("deb: distribution unknown for repository " + x + " (no Version of the vendor in its InRelease): scanners need it to find advisories")
		}
	}
	if o.GoProxy == "" {
		o.GoProxy = DefaultGoProxy
	}
	// gomod: the archives of the registry are downloaded by the real go (gomod.go), the others now
	byGo := func(e common.Entry) bool {
		return e.Type == "golang" && e.Source == "registry" && e.Pattern == nil && len(e.Hashes) > 0
	}
	launched := f.launch(es, byGo)
	removeAll(filepath.Join(output, "tmp-pip")) // the link to python3 and pip's runs, all done by launch
	written, readMods, nMods, err := f.goDownloads(src, packages, o)
	if err != nil {
		return nil, err
	}
	// yarn 2+: the zips of yarn's cache, controlled (yarn.go); launch only applied the supplement rule to these entries
	yarnWritten, yarnFailed, err := f.yarnDownloads(src, packages, o)
	if err != nil {
		return nil, err
	}
	// package-locks: the archives of npm's cache, controlled (npm.go); launch only applied the supplement rule to these entries
	byNpm := map[string]common.Entry{}
	for i := range es {
		if len(launched[i]) == 1 && IsNpmByNpm(launched[i][0]) {
			byNpm[npmKey(launched[i][0])] = launched[i][0]
		}
	}
	npmDone, err := f.npmDownloads(src, packages, byNpm, o)
	if err != nil {
		return nil, err
	}
	// Cargo.lock of a cargo package: the archives of cargo's cache, controlled (cargo.go); git dependencies from launch's clones
	byCargo := map[string]common.Entry{}
	var gitDone []common.Entry
	for i := range es {
		for _, x := range launched[i] {
			if x.Source == "git" {
				gitDone = append(gitDone, x)
			}
		}
		if len(launched[i]) == 1 && IsCargoByCargo(launched[i][0]) {
			byCargo[cargoKey(launched[i][0])] = launched[i][0]
		}
	}
	cargoDone, err := f.cargoDownloads(src, packages, byCargo, gitDone, o)
	if err != nil {
		return nil, err
	}
	// pnpm-lock.yaml: pnpm's store, controlled (pnpm.go); launch only applied the rules of the entries to these
	byPnpm := map[string]common.Entry{}
	for i := range es {
		if len(launched[i]) == 1 && IsPnpmByPnpm(launched[i][0]) {
			byPnpm[common.MergeKey(es[i])] = launched[i][0]
		}
	}
	pnpmDone, err := f.pnpmDownloads(src, packages, byPnpm, o)
	if err != nil {
		return nil, err
	}
	// Gemfile.lock: the real gem downloads (gem.go); launch only applied the rules of the entries and the gates to these
	byGem := map[string]common.Entry{}
	for i := range es {
		if len(launched[i]) == 1 && IsGemByGem(launched[i][0]) {
			byGem[gemKey(launched[i][0])] = launched[i][0]
		}
	}
	gemDone, err := f.gemDownloads(byGem, o)
	if err != nil {
		return nil, err
	}
	// yarn.lock v1: the real yarn downloads into its mirror (yarn1.go); launch only applied the rules of the entries to these
	byYarn1 := map[string]common.Entry{}
	for i := range es {
		if len(launched[i]) == 1 && IsYarn1ByYarn(launched[i][0]) {
			byYarn1[npmKey(launched[i][0])] = launched[i][0]
		}
	}
	yarn1Done, err := f.yarn1Downloads(src, packages, byYarn1, o)
	if err != nil {
		return nil, err
	}
	// lockfile.json: the real mvn downloads (maven.go); launch only applied the rules of the entries to these
	byMaven := map[string]common.Entry{}
	for i := range es {
		if len(launched[i]) == 1 && IsMavenByMvn(launched[i][0]) {
			byMaven[common.Val(launched[i][0].URL)] = launched[i][0]
		}
	}
	mavenDone, err := f.mavenDownloads(src, packages, byMaven, o)
	if err != nil {
		return nil, err
	}
	proxied := map[string]string{}
	var yarnNoZip []string
	var doneSet []common.Entry
	var notByGo []string
	for i, e := range es {
		if len(launched[i]) == 1 && IsNpmByNpm(launched[i][0]) {
			x := launched[i][0]
			if s, ok := npmDone.written[npmKey(x)]; ok {
				x.SHA256 = &s
				doneSet = append(doneSet, x)
				continue
			}
			why, ok := npmDone.failed[npmKey(x)]
			if !ok {
				why = "npm: no package-lock of the request gave this entry to npm"
			}
			f.mu.Lock()
			f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(x), why})
			f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{x, why})
			f.mu.Unlock()
			continue
		}
		if len(launched[i]) == 1 && IsCargoByCargo(launched[i][0]) {
			x := launched[i][0]
			if s, ok := cargoDone.written[cargoKey(x)]; ok {
				x.SHA256 = &s
				doneSet = append(doneSet, x)
				continue
			}
			why, ok := cargoDone.failed[cargoKey(x)]
			if !ok {
				why = "cargo: no Cargo.lock of the request gave this entry to cargo"
			}
			f.mu.Lock()
			f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(x), why})
			f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{x, why})
			f.mu.Unlock()
			continue
		}
		if len(launched[i]) == 1 && IsYarn1ByYarn(launched[i][0]) {
			x := launched[i][0]
			if d, ok := yarn1Done.done[npmKey(x)]; ok {
				doneSet = append(doneSet, d)
				continue
			}
			why, ok := yarn1Done.failed[npmKey(x)]
			if !ok {
				why = "yarn 1: no yarn.lock of the request gave this entry to yarn"
			}
			f.mu.Lock()
			f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(x), why})
			f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{x, why})
			f.mu.Unlock()
			continue
		}
		if len(launched[i]) == 1 && IsMavenByMvn(launched[i][0]) {
			x := launched[i][0]
			if d, ok := mavenDone.done[common.Val(x.URL)]; ok {
				doneSet = append(doneSet, d)
				continue
			}
			why, ok := mavenDone.failed[common.Val(x.URL)]
			if !ok {
				why = "maven: no lockfile.json of the request gave this entry to mvn"
			}
			f.mu.Lock()
			f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(x), why})
			f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{x, why})
			f.mu.Unlock()
			continue
		}
		if len(launched[i]) == 1 && IsGemByGem(launched[i][0]) {
			x := launched[i][0]
			if s, ok := gemDone.written[gemKey(x)]; ok {
				x.SHA256 = &s
				doneSet = append(doneSet, x)
				continue
			}
			why, ok := gemDone.failed[gemKey(x)]
			if !ok {
				why = "gem: this entry was not given to gem"
			}
			f.mu.Lock()
			f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(x), why})
			f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{x, why})
			f.mu.Unlock()
			continue
		}
		if len(launched[i]) == 1 && IsPnpmByPnpm(launched[i][0]) {
			k := common.MergeKey(e)
			if x, ok := pnpmDone.done[k]; ok {
				doneSet = append(doneSet, x)
				if o.PnpmMark != "" {
					proxied[common.Purl(x)] = o.PnpmMark
				}
				continue
			}
			why, ok := pnpmDone.failed[k]
			if !ok {
				why = "pnpm: no pnpm-lock.yaml of the request gave this entry to pnpm"
			}
			x := launched[i][0]
			f.mu.Lock()
			f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(x), why})
			f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{x, why})
			f.mu.Unlock()
			continue
		}
		if len(launched[i]) == 1 && IsYarnRegistry(launched[i][0]) {
			x := launched[i][0]
			nv := nameVersion{x.Name, version(x)}
			switch s, ok := yarnWritten[nv]; {
			case yarnFailed[nv]:
				continue // the package's yarn was not run or failed: refused on the package
			case ok:
				x.SHA256 = &s
				if len(x.Hashes) == 0 { // conditional entry: the zip's sha256 only, the supplement is its proof in closure.json
					x.Hashes = nil
				}
			case f.yarnCond[nv]:
				// a conditional package that yarn did not put in its cache (another architecture): in the SBOM, without
				// file nor digest (owner's decision of 07/12/2026)
				x.Hashes, x.SHA256 = nil, nil
				yarnNoZip = append(yarnNoZip, common.Purl(x))
			default:
				f.mu.Lock()
				f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(x), "yarn 2+: yarn wrote no zip for this entry"})
				f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{x, "yarn 2+: yarn wrote no zip for this entry"})
				f.mu.Unlock()
				continue
			}
			doneSet = append(doneSet, x)
			continue
		}
		if !byGo(e) {
			doneSet = append(doneSet, launched[i]...)
			continue
		}
		if s, ok := written[lockfiles.ModVer{Mod: e.Name, Ver: version(e)}]; ok {
			e.SHA256 = &s
			doneSet = append(doneSet, e)
		} else if !f.goRefused[lockfiles.ModVer{Mod: e.Name, Ver: version(e)}] {
			notByGo = append(notByGo, common.Purl(e))
		}
	}
	if len(yarnNoZip) > 0 && o.Log != nil {
		sort.Strings(yarnNoZip)
		o.Log(fmt.Sprintf("yarn 2+: %d conditional entries without zip (not for this platform), in the SBOM without file nor digest: %s", len(yarnNoZip), strings.Join(yarnNoZip, ", ")))
	}
	if len(notByGo) > 0 && o.Log != nil {
		o.Log(fmt.Sprintf("gomod: %d modules of go.sum not downloaded by go (go decides), left out of the closure: %s", len(notByGo), strings.Join(notByGo, ", ")))
	}
	for i := 0; i < 3; i++ {
		c, err := f.hiddenCrates(doneSet)
		if err != nil {
			return nil, err
		}
		already := map[string]bool{}
		for _, x := range doneSet {
			if x.Declared == nil { // a PURL declared by a generic closure-1.0 lockfile never stands for a crate fetched
				already[common.Purl(x)] = true
			}
		}
		var hidden []common.Entry
		for _, x := range c {
			if !already[common.Purl(x)] {
				hidden = append(hidden, x)
			}
		}
		if len(hidden) == 0 {
			break
		}
		doneSet = append(doneSet, f.Launch(hidden)...)
	}
	if s := f.conanSources(doneSet); len(s) > 0 {
		doneSet = append(doneSet, f.Launch(s)...)
	}
	vendored, vendOrder, err := f.GoVendor(src, packages)
	if err != nil {
		return nil, err
	}
	for k, b := range f.vendorMods {
		if _, ok := readMods[k]; !ok {
			readMods[k] = b
		}
	}
	refs, err := References(src, doneSet)
	if err != nil {
		return nil, err
	}
	os.RemoveAll(filepath.Join(output, "tmp-git"))

	// Full SBOM: the refusals from Launch with their entry, the others (vendor/) by PURL, the known gaps
	remaining := map[[2]string]int{}
	for _, x := range f.RefusedEntries {
		remaining[[2]string{common.Purl(x.Entry), x.Reason}]++
	}
	var others []sbom.Refusal
	for _, x := range f.Refusal {
		k := [2]string{x.Purl, x.Reason}
		if remaining[k] > 0 {
			remaining[k]--
		} else {
			others = append(others, sbom.Refusal{Purl: x.Purl, Reason: x.Reason})
		}
	}
	var notes []string
	for rel := range f.GitNotes {
		notes = append(notes, rel)
	}
	sort.Strings(notes)
	var missing []string
	for _, rel := range notes {
		missing = append(missing, rel+": "+f.GitNotes[rel])
	}
	missing = append(missing, f.Missing...)
	debEdges, debMissing := f.debEdges(doneSet)
	missing = append(missing, debMissing...)
	rpmEdges, rpmMissing := f.rpmEdges(doneSet)
	missing = append(missing, rpmMissing...)
	refusedEntries := append([]RefusedEntry(nil), f.RefusedEntries...)
	sort.SliceStable(refusedEntries, func(i, j int) bool {
		pi, pj := common.Purl(refusedEntries[i].Entry), common.Purl(refusedEntries[j].Entry)
		if pi != pj {
			return pi < pj
		}
		return refusedEntries[i].Reason < refusedEntries[j].Reason
	})
	var rs []sbom.Refusal
	for i := range refusedEntries {
		e := refusedEntries[i].Entry
		rs = append(rs, sbom.Refusal{Entry: &e, Purl: common.Purl(e), Reason: refusedEntries[i].Reason})
	}
	lic := map[string][]string{}
	debByName := map[string][]string{} // Debian package name -> its declared licenses
	debLinks := map[string]string{}    // file sha256 -> package whose copyright it shares (/usr/share/doc link)
	for _, x := range f.Files {
		b, err := os.ReadFile(filepath.Join(output, "deps", filepath.FromSlash(x.Path)))
		if err != nil {
			continue
		}
		if strings.HasPrefix(x.Path, "deb/") && strings.HasSuffix(x.Path, ".deb") {
			l, pkg, link := licenses.Deb(b)
			if len(l) > 0 {
				lic[x.SHA256], debByName[pkg] = l, l
			} else if link != "" {
				debLinks[x.SHA256] = path.Base(link)
			}
			continue
		}
		if l := licenses.Declared(x.Path, b); len(l) > 0 {
			lic[x.SHA256] = l
		}
	}
	// a link may lead to a package that itself shares another one's copyright: follow, at most 8 steps
	linkOf := map[string]string{} // package name -> link target
	for _, x := range f.Files {
		if t, ok := debLinks[x.SHA256]; ok {
			linkOf[strings.SplitN(path.Base(x.Path), "_", 2)[0]] = t
		}
	}
	for s, target := range debLinks {
		for i := 0; i < 8; i++ {
			if l, ok := debByName[target]; ok {
				lic[s] = l
				break
			}
			next, ok := linkOf[target]
			if !ok {
				break
			}
			target = next
		}
	}
	edges := append(append(append([]lockfiles.Edge(nil), wasRead.Edges...), goEdges(doneSet, readMods)...), append(debEdges, rpmEdges...)...)
	m, err := sbom.Assemble(sbom.Data{Name: filepath.Base(src), Completed: doneSet, RefusedEntries: rs, Others: others, Missing: missing,
		Edges: edges, Heads: wasRead.Heads, Licenses: lic, DistroUnknown: f.DistroUnknown})
	if err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(output, "bom.json"), m.CycloneDX(), 0o644); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(output, "bom.spdx.json"), m.SPDX(o.Date), 0o644); err != nil {
		return nil, err
	}
	fj := f.report(nMods, refs, vendored, vendOrder)
	if err := os.WriteFile(filepath.Join(output, "closure.json"), append(jsonstrict.Marshal(fj, jsonstrict.Options{Indent: 1}), '\n'), 0o644); err != nil {
		return nil, err
	}
	if s := MavenChecksums(f.sortedFiles()); s != "" {
		if err := os.MkdirAll(filepath.Join(output, "maven-checksums"), 0o755); err != nil {
			return nil, err
		}
		if err := os.WriteFile(filepath.Join(output, "maven-checksums", "checksums.sha256"), []byte(s), 0o644); err != nil {
			return nil, err
		}
	}
	return &Result{F: f, Completed: doneSet, Model: m, Proxied: proxied}, nil
}

// report writes closure.json: files (address, size, sha256, proof), refusals, go.mod, then git references,
// git notes, vendor/ and settings when they are not empty.
func (f *Closure) report(nMods int, refs *value.Object, vendored map[string]VendorSummary, vendOrder []string) *value.Object {
	var fs []any
	for _, x := range f.sortedFiles() {
		fs = append(fs, value.Of("path", x.Path, "url", x.URL, "size", x.Size, "sha256", x.SHA256,
			"proof", value.List(x.Proof), "purls", value.List(x.Purls)))
	}
	if fs == nil {
		fs = []any{}
	}
	refusals := append([]RefusalPurl(nil), f.Refusal...)
	key := func(r RefusalPurl) string {
		return "{'purl': " + pyrepr.Str(r.Purl) + ", 'reason': " + pyrepr.Str(r.Reason) + "}"
	}
	sort.SliceStable(refusals, func(i, j int) bool { return key(refusals[i]) < key(refusals[j]) })
	var rs []any
	for _, r := range refusals {
		rs = append(rs, value.Of("purl", r.Purl, "reason", r.Reason))
	}
	if rs == nil {
		rs = []any{}
	}
	o := value.Of("files", fs, "refused", rs, "go.mod", nMods)
	if refs.Len() > 0 {
		o.Add("references", refs)
	}
	if len(f.GitNotes) > 0 {
		g := value.NewObject()
		var ks []string
		for k := range f.GitNotes {
			ks = append(ks, k)
		}
		sort.Strings(ks)
		for _, k := range ks {
			g.Add(k, f.GitNotes[k])
		}
		o.Add("git", g)
	}
	if len(vendored) > 0 {
		v := value.NewObject()
		for _, k := range vendOrder {
			r := vendored[k]
			v.Add(k, value.Of("modules", r.Modules, "compared", r.Compares, "identical", r.Identical, "diffs", r.Diffs, "refused", r.RefusedCount))
		}
		o.Add("vendor", v)
	}
	if rj := f.Settings.JSON(); rj.Len() > 0 {
		o.Add("settings", rj)
	}
	return o
}

// goEdges: edges of the Go modules from their verified go.mod files (h1 of go.sum). The target is the module's version
// in the closure, when it is the only one there; otherwise no edge (nothing is guessed about Go's selection).
func goEdges(doneSet []common.Entry, mods map[lockfiles.ModVer][]byte) []lockfiles.Edge {
	versions := map[string][]string{}
	for _, e := range doneSet {
		vendored := e.Source == "file" && common.A(e.Props, "vendor")
		if e.Type == "golang" && (e.Source == "registry" || vendored) && e.Version != nil {
			versions[e.Name] = append(versions[e.Name], *e.Version)
		}
	}
	chosen := func(m string) (string, bool) {
		v := common.SortedSet(versions[m])
		if len(v) == 1 {
			return v[0], true
		}
		return "", false
	}
	var r []lockfiles.Edge
	for k, b := range mods {
		if v, ok := chosen(k.Mod); !ok || v != k.Ver {
			continue
		}
		from := lockfiles.Node{Type: "golang", Name: k.Mod, Version: k.Ver}
		for _, q := range lockfiles.GoModRequires(string(b)) {
			if v, ok := chosen(q.Mod); ok {
				r = append(r, lockfiles.Edge{From: from, To: lockfiles.Node{Type: "golang", Name: q.Mod, Version: v}, Scope: lockfiles.Unknown})
			}
		}
	}
	sort.Slice(r, func(i, j int) bool {
		a, b := r[i], r[j]
		return a.From.Name+a.From.Version+a.To.Name < b.From.Name+b.From.Version+b.To.Name
	})
	return r
}
