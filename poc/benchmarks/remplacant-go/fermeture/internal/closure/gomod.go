package closure

// gomod by the real go (cadrage-gomod-binaire.md, owner's decisions of 06/12 and 07/12/2026): closure keeps its gates before
// go, runs `go mod download -json` alone on a disposable copy of the sources (environment of section 2: env -i, GOTOOLCHAIN=local,
// GOENV=off, GOVCS=*:off, GOAUTH=off or netrc, GOSUMDB=off...), then controls every file go wrote against the sums read before go: the
// .zip and .mod by their h1, the .info by its Version (Time and Origin unverified). All or nothing for a package: one failed
// control and nothing is written for it.

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"
	"unicode"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
)

// DefaultGoProxy is the GOPROXY of go when no registry proxy is given.
const DefaultGoProxy = "https://proxy.golang.org"

// goTries is the number of runs of `go mod download` before a refusal (Hermeto: gomod.download_max_tries, 5 by default).
var goTries = 5

// goFile is one file go wrote, controlled: its deps/ path, bytes, module and kind (zip, mod, info).
type goFile struct {
	rel  string
	b    []byte
	mv   lockfiles.ModVer
	kind string
}

// goSums are the sums read before go: archive h1 and go.mod h1 by module and version.
type goSums struct {
	zips, mods map[lockfiles.ModVer]string
}

// FindGo returns the absolute path of the go found in PATH, as Hermeto does. A path whose last link is not named "go" (a
// version manager's shim, for instance) is refused: only the real binary is run.
func FindGo() (string, error) {
	p, err := exec.LookPath("go")
	if err != nil {
		return "", common.Refuse("gomod: go not found in PATH")
	}
	a, err := filepath.Abs(p)
	if err != nil {
		return "", err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return "", err
	}
	if filepath.Base(r) != "go" {
		return "", common.Refuse("gomod: %s leads to %s, which is not a go binary", a, r)
	}
	return a, nil
}

// unescapePath is the inverse of EscapePath ("!x" stands for "X"); ok is false for a name EscapePath would not give.
func unescapePath(s string) (string, bool) {
	var b strings.Builder
	up := false
	for _, c := range s {
		switch {
		case c == '!':
			if up {
				return "", false
			}
			up = true
			continue
		case up && (c < 'a' || c > 'z'):
			return "", false
		case up:
			c -= 'a' - 'A'
		}
		up = false
		b.WriteRune(c)
	}
	r := b.String()
	return r, !up && lockfiles.EscapePath(r) == s
}

// controlGoCache controls the cache/download directory written by go against the sums read before go. It returns the files to
// write (zip, mod, info), or the refusals: (PURL, reason) of the modules at fault. list, .lock and .ziphash files are left out
// (owner's decision "voie médiane", 06/12/2026); a sumdb/ directory, or any other path, refuses. For a vendored package (lenient:
// nothing of it is written, its archives only feed the vendor/ comparison), a file without a line in the sums is left out
// instead of refused, as the oracle compares only the modules go.sum verifies, and the .info files are not looked at.
func controlGoCache(dl string, sums goSums, mainPurl string, lenient bool) ([]goFile, []RefusalPurl, error) {
	var files []goFile
	var refusals []RefusalPurl
	refuse := func(mv lockfiles.ModVer, f string, a ...any) {
		refusals = append(refusals, RefusalPurl{modulePurl(mv), fmt.Sprintf(f, a...)})
	}
	other := func(f string, a ...any) {
		refusals = append(refusals, RefusalPurl{mainPurl, fmt.Sprintf(f, a...)})
	}
	infos := map[lockfiles.ModVer]bool{}
	zips := map[lockfiles.ModVer]bool{}
	if _, err := os.Stat(dl); errors.Is(err, fs.ErrNotExist) { // a module without requirements: go downloads nothing
		return nil, nil, nil
	}
	err := filepath.WalkDir(dl, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel := filepath.ToSlash(strings.TrimPrefix(p, dl+string(filepath.Separator)))
		if p == dl {
			return nil
		}
		if d.IsDir() {
			if rel == "sumdb" {
				other("go consulted the checksum database (sumdb/ written): a module was missing from the sums")
				return fs.SkipDir
			}
			return nil
		}
		if !d.Type().IsRegular() {
			other("unexpected file written by go: %s", rel)
			return nil
		}
		m, name, ok := strings.Cut(rel, "/@v/")
		if !ok || strings.Contains(name, "/") {
			other("unexpected file written by go: %s", rel)
			return nil
		}
		mod, ok1 := unescapePath(m)
		if name == "list" {
			return nil
		}
		i := strings.LastIndex(name, ".")
		if i < 0 {
			other("unexpected file written by go: %s", rel)
			return nil
		}
		ver, ok2 := unescapePath(name[:i])
		ext := name[i+1:]
		if !ok1 || !ok2 {
			other("unexpected file name written by go: %s", rel)
			return nil
		}
		mv := lockfiles.ModVer{Mod: mod, Ver: ver}
		switch ext {
		case "lock", "ziphash":
			return nil
		case "zip", "mod", "info":
		default:
			other("unexpected file written by go: %s", rel)
			return nil
		}
		b, err := os.ReadFile(p)
		if err != nil {
			return err
		}
		switch ext {
		case "zip":
			zips[mv] = true // present, whatever its control: an .info is lone only without any archive
			h, ok := sums.zips[mv]
			if !ok && lenient {
				return nil
			}
			if !ok {
				refuse(mv, "archive downloaded by go without a line in the sums")
				return nil
			}
			if calc, err := digest.H1Zip(b); err != nil || calc != h {
				refuse(mv, "archive: h1 digest mismatch after go")
				return nil
			}
		case "mod":
			h, ok := sums.mods[mv]
			if !ok && lenient {
				return nil
			}
			if !ok {
				refuse(mv, "go.mod downloaded by go without a line in the sums")
				return nil
			}
			if digest.H1Mod(b) != h {
				refuse(mv, "go.mod of %s %s: digest mismatch after go", mod, ver)
				return nil
			}
		case "info":
			if lenient {
				return nil
			}
			var x struct{ Version *string }
			if err := json.Unmarshal(b, &x); err != nil || x.Version == nil || *x.Version != ver {
				refuse(mv, ".info: Version differs from %s", ver)
				return nil
			}
			infos[mv] = true
		}
		files = append(files, goFile{rel: GO + "/" + rel, b: b, mv: mv, kind: ext})
		return nil
	})
	if err != nil {
		return nil, nil, err
	}
	var lone []lockfiles.ModVer
	for mv := range infos {
		if !zips[mv] {
			lone = append(lone, mv)
		}
	}
	sortModVer(lone)
	for _, mv := range lone {
		refuse(mv, ".info without its archive")
	}
	sort.Slice(files, func(i, j int) bool { return files[i].rel < files[j].rel })
	return files, refusals, nil
}

func sortModVer(l []lockfiles.ModVer) {
	sort.Slice(l, func(i, j int) bool { return l[i].Mod < l[j].Mod || l[i].Mod == l[j].Mod && l[i].Ver < l[j].Ver })
}

// modulePurl is the PURL of a module of the registry (that of the lockfile's entries).
func modulePurl(mv lockfiles.ModVer) string {
	e, err := common.NewEntry("golang", mv.Mod, mv.Ver, "registry", common.Opts{})
	if err != nil {
		return "pkg:golang/" + mv.Mod + "@" + mv.Ver
	}
	return common.Purl(e)
}

// goRun is one run of go for a gomod package: where it runs, the sums and the files it must leave unchanged.
type goRun struct {
	base, workDir string // package folder; folder of the admitted go.work ("" when none)
	sums          goSums
	vendored      bool
	mainPurl      string
}

// prepareGoRun reads, in the original sources and before any copy, what the run needs: the admitted go.work (the reader's rule:
// base listed by it), the sums of the go.sum of the modules and of go.work.sum.
func prepareGoRun(src string, pk lockfiles.Package, entries []common.Entry) (goRun, error) {
	r := goRun{sums: goSums{zips: map[lockfiles.ModVer]string{}, mods: map[lockfiles.ModVer]string{}}}
	base, err := common.Within(src, pk.Path)
	if err != nil {
		return r, err
	}
	r.base = base
	folders := []string{base}
	wd, wu, aw, err := lockfiles.GoWork(base, src)
	if err != nil {
		return r, err
	}
	if aw {
		var members []string
		for _, u := range wu {
			d, err := common.Within(wd, u)
			if err != nil {
				return r, err
			}
			members = append(members, d)
		}
		if common.A(members, base) {
			r.workDir, folders = wd, members
		}
	}
	var sums []string
	for _, d := range folders {
		if common.IsRegularFile(filepath.Join(d, "go.sum")) {
			sums = append(sums, filepath.Join(d, "go.sum"))
		}
	}
	if r.workDir != "" && common.IsRegularFile(filepath.Join(r.workDir, "go.work.sum")) {
		sums = append(sums, filepath.Join(r.workDir, "go.work.sum"))
	}
	for _, s := range sums {
		t, err := common.Text(s)
		if err != nil {
			return r, err
		}
		z, o, err := lockfiles.GoSum(t)
		if err != nil {
			return r, err
		}
		for k, v := range z {
			r.sums.zips[k] = v
		}
		for k, v := range o {
			r.sums.mods[k] = v
		}
	}
	root := base
	if r.workDir != "" {
		root = r.workDir
	}
	r.vendored = common.IsRegularFile(filepath.Join(root, "vendor", "modules.txt"))
	r.mainPurl = goMainPurl(entries, common.PosixRelative(src, base))
	return r, nil
}

// goMainPurl is the PURL of the main module of the package at rel, relative to the sources.
func goMainPurl(entries []common.Entry, rel string) string {
	r := "gomod " + rel
	for _, e := range entries {
		if e.Type == "golang" && e.Source == "local" && common.Val(e.URL) == rel {
			r = common.Purl(e)
		}
	}
	return r
}

// goModFiles: sha256 of every go.mod, go.sum, go.work and go.work.sum under dir, by relative path.
func goModFiles(dir string) (map[string]string, error) {
	r := map[string]string{}
	err := filepath.WalkDir(dir, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		switch d.Name() {
		case "go.mod", "go.sum", "go.work", "go.work.sum":
			if d.Type().IsRegular() {
				b, err := os.ReadFile(p)
				if err != nil {
					return err
				}
				rel, _ := filepath.Rel(dir, p)
				r[filepath.ToSlash(rel)] = digest.SHA256(b)
			}
		}
		return nil
	})
	return r, err
}

// copyTree copies the sources (folders, regular files, links as links), leaving out skip (the output, when it lies inside).
func copyTree(src, dst, skip string) error {
	return copyTreeExcept(src, dst, func(p string, _ fs.DirEntry) bool { return skip != "" && p == skip })
}

// copyTreeExcept is copyTree, leaving out every folder for which leave is true.
func copyTreeExcept(src, dst string, leave func(p string, d fs.DirEntry) bool) error {
	return filepath.WalkDir(src, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() && p != src && leave(p, d) {
			return fs.SkipDir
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

// removeAll removes a tree that go made read-only (module cache).
func removeAll(dir string) {
	_ = filepath.WalkDir(dir, func(p string, d fs.DirEntry, err error) error {
		if err == nil && d.IsDir() {
			_ = os.Chmod(p, 0o755)
		}
		return nil
	})
	_ = os.RemoveAll(dir)
}

// goEnv is the environment of go: section 2 of the cadrage, with the owner's decisions of 07/12/2026 (GOSUMDB=off,
// SSL_CERT_FILE passed on when the caller has it).
//
// netrc is the file of the gomod proxy's credentials ("": none): go reads it under GOAUTH=netrc, otherwise GOAUTH=off.
func goEnv(goBin, proxy, tmp, gowork, netrc string) []string {
	auth := []string{"GOAUTH=off"}
	if netrc != "" {
		auth = []string{"GOAUTH=netrc", "NETRC=" + netrc}
	}
	e := []string{
		"PATH=" + filepath.Dir(goBin), "HOME=" + filepath.Join(tmp, "home"), "GOENV=off", "GOTOOLCHAIN=local", "GOFLAGS=",
		"GOPROXY=" + proxy, "GONOPROXY=", "GOPRIVATE=", "GONOSUMDB=", "GOINSECURE=", "GOVCS=*:off", "GOSUMDB=off",
		"GOCACHEPROG=", "GO111MODULE=on", "GOWORK=" + gowork, "CGO_ENABLED=0",
		"GOMODCACHE=" + filepath.Join(tmp, "modcache"), "GOCACHE=" + filepath.Join(tmp, "cache"),
		"GOPATH=" + filepath.Join(tmp, "gopath"), "GOTMPDIR=" + filepath.Join(tmp, "home"),
	}
	e = append(e, auth...)
	if v, ok := os.LookupEnv("SSL_CERT_FILE"); ok {
		e = append(e, "SSL_CERT_FILE="+v)
	}
	return e
}

// goDenied tells whether go's output reports a refusal of the proxy for the credentials (401 or 403): go is not run again.
func goDenied(out string) bool {
	return strings.Contains(out, "401 Unauthorized") || strings.Contains(out, "403 Forbidden")
}

// goNetrc is the netrc file giving go the credentials of the gomod proxy: one line, machine being the host and port of the
// proxy URL given to GOPROXY (port 443 dropped by NormalizeProxy, as go compares the URL's host). go splits the file on blanks:
// a login or a password holding one is refused (stricter than Hermeto, which would write a wrong file). Credentials without
// a proxy are refused: they would go to proxy.golang.org. The values never appear in a refusal.
func goNetrc(proxy, login, password string) (string, error) {
	u, err := url.Parse(proxy)
	if proxy == "" || proxy == DefaultGoProxy || strings.TrimSuffix(proxy, "/") == DefaultGoProxy || err != nil || u.Scheme != "https" ||
		u.Host == "" {
		return "", fmt.Errorf("gomod proxy credentials: a proxy URL in https is required (GOPROXY %s)", proxy)
	}
	blank := func(s string) bool { return strings.IndexFunc(s, unicode.IsSpace) >= 0 }
	if login == "" || password == "" || blank(login) || blank(password) {
		return "", errors.New("gomod proxy credentials: an empty value or a blank in the login or the password cannot be written for go (netrc)")
	}
	return "machine " + u.Host + " login " + login + " password " + password + "\n", nil
}

// goErrors reads the Error fields of the stream of `go mod download -json`: (PURL, message) by module.
func goErrors(out []byte, mainPurl string) []RefusalPurl {
	var r []RefusalPurl
	d := json.NewDecoder(bytes.NewReader(out))
	for {
		var m struct{ Path, Version, Error string }
		if err := d.Decode(&m); err != nil {
			break
		}
		if m.Error != "" {
			p := mainPurl
			if m.Path != "" && m.Version != "" {
				p = modulePurl(lockfiles.ModVer{Mod: m.Path, Ver: m.Version})
			}
			r = append(r, RefusalPurl{p, "go mod download: " + m.Error})
		}
	}
	return r
}

// firstLines returns at most n non-empty lines of s, joined by " | ".
func firstLines(s string, n int) string {
	var r []string
	for _, l := range strings.Split(s, "\n") {
		if l = strings.TrimSpace(l); l != "" && len(r) < n {
			r = append(r, l)
		}
	}
	return strings.Join(r, " | ")
}

// goHome creates the disposable HOME of go under tmp, with telemetry off, as `go telemetry off` writes it: otherwise go starts a
// detached child ("** telemetry **") that writes counters under HOME, after go has returned (measured 07/12/2026, go 1.24.7 and
// 1.27.3; the GOTELEMETRY variable is not read).
func goHome(tmp string) error {
	d := filepath.Join(tmp, "home", ".config", "go", "telemetry")
	if err := os.MkdirAll(d, 0o755); err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(d, "mode"), []byte("off\n"), 0o644)
}

// goVersion runs `go version` for the log, under the environment of the download and from a disposable directory under tmp,
// removed after: nothing is taken from the caller's directory or environment (defect found on 07/12/2026: a go.mod with a higher
// go line in the caller's directory made go fetch another toolchain, and go wrote its telemetry under the caller's HOME). A failure
// is returned as text, in place of the version.
func goVersion(goBin, proxy, tmp string) string {
	defer removeAll(tmp)
	if err := goHome(tmp); err != nil {
		return "go version not run: " + err.Error()
	}
	cmd := exec.Command(goBin, "version")
	cmd.Dir = filepath.Join(tmp, "home")
	cmd.Env = goEnv(goBin, proxy, tmp, "off", "") // never the credentials
	out, err := cmd.CombinedOutput()
	if err != nil {
		return "go version failed: " + firstLines(string(out), 2) + " (" + err.Error() + ")"
	}
	return strings.TrimSpace(string(out))
}

// runGo runs go for one package, on a disposable copy of the sources under tmp, and controls what it wrote. It returns the
// controlled files, or the refusals of the package (nothing of it is to be written then).
//
// netrc is the content of go's netrc file for the gomod proxy's credentials (goNetrc; "": none): it is written in tmp (0600) and
// removed with it.
func runGo(goBin, proxy, netrc, src, skip, tmp string, r goRun) ([]goFile, []RefusalPurl, error) {
	before, err := goModFiles(src)
	if err != nil {
		return nil, nil, err
	}
	cp := filepath.Join(tmp, "src")
	if err := os.MkdirAll(cp, 0o755); err != nil {
		return nil, nil, err
	}
	if err := goHome(tmp); err != nil {
		return nil, nil, err
	}
	if err := copyTree(src, cp, skip); err != nil {
		return nil, nil, err
	}
	nrcFile := ""
	if netrc != "" {
		nrcFile = filepath.Join(tmp, "netrc")
		if err := os.WriteFile(nrcFile, []byte(netrc), 0o600); err != nil {
			return nil, nil, err
		}
	}
	rel, _ := filepath.Rel(src, r.base)
	gowork := "off"
	if r.workDir != "" {
		w, _ := filepath.Rel(src, r.workDir)
		gowork = filepath.Join(cp, w, "go.work")
	}
	// as Hermeto (gomod/go.py, _retry): the whole command is run again on failure, up to 5 times, with the same caches and an
	// exponential wait (1 s, 2 s, 4 s, 8 s): go retries poorly on network errors. Not after a 401 or a 403 (chapter
	// « mandataires », named gap with Hermeto): with a wrong password, each run is some 66 refused requests on a real account
	var stdout, stderr bytes.Buffer
	for try := 0; ; try++ {
		stdout.Reset()
		stderr.Reset()
		cmd := exec.Command(goBin, "mod", "download", "-json")
		cmd.Dir = filepath.Join(cp, rel)
		cmd.Env = goEnv(goBin, proxy, tmp, gowork, nrcFile)
		cmd.Stdout, cmd.Stderr = &stdout, &stderr
		err = cmd.Run()
		var exit *exec.ExitError
		if err != nil && !errors.As(err, &exit) {
			return nil, nil, err
		}
		if err == nil || try == goTries-1 || goDenied(stdout.String()+stderr.String()) {
			break
		}
		time.Sleep(time.Second << try)
	}
	if err != nil {
		rs := goErrors(stdout.Bytes(), r.mainPurl)
		if len(rs) == 0 {
			rs = []RefusalPurl{{r.mainPurl, "go mod download: " + firstLines(stderr.String(), 4)}}
		}
		return nil, rs, nil
	}
	after, err := goModFiles(cp)
	if err != nil {
		return nil, nil, err
	}
	var changed []string
	for k, v := range after {
		if before[k] != v {
			changed = append(changed, k)
		}
	}
	for k := range before {
		if _, ok := after[k]; !ok {
			changed = append(changed, k)
		}
	}
	if len(changed) > 0 {
		sort.Strings(changed)
		return nil, []RefusalPurl{{r.mainPurl, "go changed " + strings.Join(changed, ", ")}}, nil
	}
	files, rs, err := controlGoCache(filepath.Join(tmp, "modcache", "cache", "download"), r.sums, r.mainPurl, r.vendored)
	if err != nil || len(rs) > 0 {
		return nil, rs, err
	}
	return files, nil, nil
}

// goDownloads runs go for every gomod package whose gate passed (no module required by a go.mod without its archive line:
// those are refused by the reader's entries, as the oracle refuses them), controls and writes the files. It returns the
// archives written (sha256 by module), the go.mod files written (bytes, for the SBOM edges), the number of .mod written.
// The archives of a vendored package are kept for the vendor/ comparison only, and nothing of it is written.
func (f *Closure) goDownloads(src string, packages []lockfiles.Package, o Options) (map[lockfiles.ModVer]string, map[lockfiles.ModVer][]byte, int, error) {
	f.goRefused = map[lockfiles.ModVer]string{}
	// every module of a refused package stays in the SBOM, refused with the package's reason, or its own when go names it
	leaveOut := func(l lockfiles.LockData, mainPurl, why string, own map[string]string) {
		for _, e := range l.Entries {
			if e.Source != "registry" || e.Version == nil {
				continue
			}
			mv := lockfiles.ModVer{Mod: e.Name, Ver: *e.Version}
			if r := own[modulePurl(mv)]; r != "" {
				f.goRefused[mv] = r
			} else if f.goRefused[mv] == "" {
				f.goRefused[mv] = fmt.Sprintf("gomod: package %s refused: %s", mainPurl, why)
			}
		}
	}
	written := map[lockfiles.ModVer]string{}
	mods := map[lockfiles.ModVer][]byte{}
	nMods := 0
	f.goZips = map[lockfiles.ModVer][]byte{}
	var goBin string
	done := map[string]string{} // run of go -> why it was refused, or ""
	// the gomod proxy's credentials (chapter « mandataires »): checked once, before any run of go
	netrc := ""
	if o.GoLogin != "" || o.GoPassword != "" {
		var err error
		if netrc, err = goNetrc(o.GoProxy, o.GoLogin, o.GoPassword); err != nil {
			return nil, nil, 0, err
		}
	}
	for i, pk := range packages {
		if pk.Type != "gomod" {
			continue
		}
		l, err := lockfiles.Readers["gomod"](src, pk.Path, pk.Options)
		if err != nil {
			return nil, nil, 0, err
		}
		gated := false // a module required by a go.mod without its archive line (the reader's refusal, as the oracle's)
		for _, e := range l.Entries {
			gated = gated || e.Source == "registry" && e.Pattern != nil
		}
		if gated { // refused by the reader's entries; nothing of the package is downloaded
			base, err := common.Within(src, pk.Path)
			if err != nil {
				return nil, nil, 0, err
			}
			leaveOut(l, goMainPurl(l.Entries, common.PosixRelative(src, base)), "another module of the package is refused, go did not run", nil)
			continue
		}
		r, err := prepareGoRun(src, pk, l.Entries)
		if err != nil {
			return nil, nil, 0, err
		}
		key := r.base
		if r.workDir != "" {
			key = r.workDir
		}
		if why, ok := done[key]; ok {
			if why != "" { // another member of a workspace already refused
				leaveOut(l, r.mainPurl, why, nil)
			}
			continue
		}
		done[key] = ""
		if goBin == "" {
			if goBin, err = FindGo(); err != nil {
				f.refuse(r.mainPurl, err.Error())
				goBin = ""
				done[key] = err.Error()
				leaveOut(l, r.mainPurl, done[key], nil)
				continue
			}
			if o.Log != nil {
				v := goVersion(goBin, o.GoProxy, filepath.Join(f.Output, "tmp-go", "version"))
				o.Log(fmt.Sprintf("gomod: go mod download by %s (%s), GOPROXY=%s", goBin, v, o.GoProxy))
				if netrc != "" {
					o.Log("gomod: proxy credentials given to go in its own netrc file (0600, GOAUTH=netrc), never logged")
				}
			}
		}
		tmp := filepath.Join(f.Output, "tmp-go", fmt.Sprint(i))
		files, rs, err := runGo(goBin, o.GoProxy, netrc, src, common.Resolve(f.Output), tmp, r)
		removeAll(tmp)
		if err != nil {
			return nil, nil, 0, err
		}
		own := map[string]string{}
		for _, x := range rs {
			f.refuse(x.Purl, x.Reason)
			if own[x.Purl] == "" {
				own[x.Purl] = x.Reason
			}
		}
		if len(rs) > 0 {
			done[key] = rs[0].Reason
			leaveOut(l, r.mainPurl, done[key], own)
			continue
		}
		for _, x := range files {
			if r.vendored {
				if x.kind == "zip" {
					f.goZips[x.mv] = x.b
				}
				continue
			}
			url := "https://proxy.golang.org/" + strings.TrimPrefix(x.rel, GO+"/")
			var proof, purls []string
			switch x.kind {
			case "zip":
				proof, purls = []string{"h1"}, []string{modulePurl(x.mv)}
			case "mod":
				proof = []string{"h1", "graph metadata"}
			case "info":
				proof = []string{"version", "unverified: Time, Origin"}
			}
			s, err := f.Write(x.rel, x.b, url, proof, purls)
			if err != nil {
				return nil, nil, 0, err
			}
			switch x.kind {
			case "zip":
				written[x.mv] = s
				f.goZips[x.mv] = x.b
			case "mod":
				if _, ok := mods[x.mv]; !ok {
					nMods++
				}
				mods[x.mv] = x.b
			}
		}
	}
	_ = os.Remove(filepath.Join(f.Output, "tmp-go"))
	return written, mods, nMods, nil
}
