package closure

// Gems of a Gemfile.lock by the real gem (cadrage-bundler-binaire.md; owner's decisions of 11/12/2026: « bundler à sec
// (Reco.) », « Nexus recréé (Reco.) », « (a) gem fetch (Reco.) », « 1re seule puis groupes (Reco.) »). bundle is not run: it
// evaluates the Gemfile, writes .bundle/config in the sources and switches its own version before that (BB-G, BB-V, BB-V2).
// closure still reads the lockfile, applies the rules of the entries (digest from CHECKSUMS or the reviewed supplement, Q8),
// then the real gem downloads, and closure controls and writes each file as its client did:
//   - gates before gem, each a refusal of the entry: an address <source>/downloads/<name>-<version>[-<platform>].gem without
//     query, fragment, credentials, blank or control character (http://rubygems.org/ becomes https, as with the client); the
//     name, version and platform in the forms of rubygems, none starting with "-" (they become arguments); the source in the
//     reviewed list (launch), or rewritten by the bundler registry proxy;
//   - gem of the host (CLOSURE_GEM, absolute, or the PATH; it must lead to a file named gem or gem<version>) and its ruby
//     (CLOSURE_RUBY, absolute, or the PATH; ruby or ruby<version>), linked alone in a new directory, the whole PATH;
//     `gem --version` must give rubygems 4.0 (measured: 4.0.18; 3.6.7 before the host's upgrade, owner's decision of 18/12);
//     a system gemrc (/etc/gemrc) refuses everything: gem reads it before closure's own, and --norc would drop closure's too
//     (rubygems 4.0.18 config_file.rb:77, 196-210);
//   - one `gem fetch <name>:<version>... --platform <p> --no-suggestions --config-file <gemrc>` per source and platform, in
//     series; the gemrc (0600, written by closure) holds the only source, with the proxy's credentials escaped in the URL
//     (never on the command line: G4-C, G5-P); environment: the links' directory as PATH, new HOME, GEM_HOME, GEM_PATH,
//     GEM_SPEC_CACHE and XDG_* (RUBYOPT and GEM_HOME plugins would be loaded, BG-2), LANG, the caller's SSL_CERT_FILE;
//     empty working directory, 1800 s at most, no core file;
//   - under credentials, the first invocation carries one gem only, and no invocation runs with them after a failure;
//   - after gem, only the expected files are taken (a file not asked for, such as the platform fallback of fetch_gems,
//     refuses the whole invocation); each is controlled against the entry's digests and written under deps/gem with the
//     lockfile's address, as before; an URL holding "@" is never shown, nor the login or the password.
// Named gaps: gem follows an absolute redirection to any https host (without the credentials, G4-R2) and fails on a relative
// one (G4-R1); after a 401 or a 403 on an index or a spec in the middle of a group, gem goes on with the credentials, up to 2
// requests per remaining gem (G6-Q, G7-Q, decision « 1re seule puis groupes »); about 10 s per invocation (reading of the
// index, G4-T); HTTPS_PROXY is not passed; a prerelease version is not measured; SSL_CERT_FILE adds roots to the system's (OpenSSL's
// default directory stays), it does not restrict them (measured, TM-1 and TM-4).

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"
	"unicode"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/network"
)

// RubygemsMinor is the only rubygems minor version admitted (measured: 4.0.18).
const RubygemsMinor = "4.0"

// gemSystemRC is the system gemrc that gem reads before --config-file (Etc.sysconfdir/gemrc).
var gemSystemRC = "/etc/gemrc"

var (
	reGemName     = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._-]*$`)
	reGemVersion  = regexp.MustCompile(`^[0-9][A-Za-z0-9.]*$`)
	reGemPlatform = regexp.MustCompile(`^[a-z0-9_]+(-[a-z0-9_.]+)*$`)
	reGemScript   = regexp.MustCompile(`^gem[0-9.]*$`)
	reRubyBin     = regexp.MustCompile(`^ruby[0-9.]*$`)
	reRubygemsVer = regexp.MustCompile(`^([0-9]+\.[0-9]+)\.[0-9]+$`)
	reAtURL       = regexp.MustCompile(`[A-Za-z][A-Za-z0-9+.-]*://[^\s"'()<>]*@[^\s"'()<>]*`)
)

// IsGemByGem: a registry gem of a Gemfile.lock, downloaded by the real gem.
func IsGemByGem(e common.Entry) bool { return e.Type == "gem" && e.Source == "registry" }

// gemKey identifies an entry given to gem: its address in the lockfile.
func gemKey(e common.Entry) string { return common.Val(e.URL) }

// gemItem is an entry ready for gem: its arguments, the expected file and the source gem reads.
type gemItem struct {
	E                                     common.Entry
	URL                                   string // the lockfile's address, http://rubygems.org/ in https
	Name, Version, Platform, File, Source string
}

// gemItemOf applies the gates of an entry before gem.
func gemItemOf(e common.Entry) (gemItem, error) {
	u := strings.ReplaceAll(common.Val(e.URL), "http://rubygems.org/", "https://rubygems.org/")
	short := common.ReprStr(u)
	if strings.IndexFunc(u, func(r rune) bool { return unicode.IsControl(r) || unicode.IsSpace(r) }) >= 0 {
		return gemItem{}, common.Refuse("gem: %s: blank or control character in the address", short)
	}
	a := common.URLSplit(u)
	if a.Scheme != "https" || a.Query != "" || a.Fragment != "" || a.AUser() || strings.Contains(u, "?") || strings.Contains(u, "#") {
		return gemItem{}, common.Refuse("gem: %s: not https, or a query, fragment or credentials in the address", short)
	}
	name, ver := e.Name, common.Val(e.Version)
	if !reGemName.MatchString(name) {
		return gemItem{}, common.Refuse("gem: gem name %s not admitted", common.ReprStr(name))
	}
	if !reGemVersion.MatchString(ver) {
		return gemItem{}, common.Refuse("gem: gem version %s not admitted", common.ReprStr(ver))
	}
	file := common.FinalName(a.Path)
	if !strings.HasSuffix(u, "/downloads/"+file) {
		return gemItem{}, common.Refuse("gem: %s is not a downloads/ address", short)
	}
	prefix := name + "-" + ver
	platform := ""
	switch {
	case file == prefix+".gem":
		platform = "ruby"
	case strings.HasPrefix(file, prefix+"-") && strings.HasSuffix(file, ".gem"):
		platform = strings.TrimSuffix(strings.TrimPrefix(file, prefix+"-"), ".gem")
		if !reGemPlatform.MatchString(platform) || platform == "ruby" {
			return gemItem{}, common.Refuse("gem: gem platform %s not admitted", common.ReprStr(platform))
		}
	default:
		return gemItem{}, common.Refuse("gem: %s does not name %s %s", short, name, ver)
	}
	return gemItem{E: e, URL: u, Name: name, Version: ver, Platform: platform, File: file,
		Source: strings.TrimSuffix(u, "downloads/"+file)}, nil
}

// gemRC is closure's gemrc: the only source, with the proxy's credentials escaped in its URL when given. An empty value or a
// control character in them, or a source a YAML scalar would not hold as is, is refused; the values never appear in a refusal.
func gemRC(source, login, password string) (string, error) {
	s := source
	if login != "" || password != "" {
		bad := func(x string) bool { return x == "" || strings.IndexFunc(x, unicode.IsControl) >= 0 }
		if bad(login) || bad(password) {
			return "", common.Refuse("gem proxy credentials: an empty value or a control character cannot be written for gem (gemrc)")
		}
		scheme, rest, ok := strings.Cut(source, "://")
		if !ok {
			return "", common.Refuse("gem: source not readable for the gemrc")
		}
		s = scheme + "://" + gemEscape(login) + ":" + gemEscape(password) + "@" + rest
	}
	if strings.ContainsAny(source, " \t#\"'{}[],&*!|>%`") || strings.IndexFunc(source, unicode.IsControl) >= 0 {
		return "", common.Refuse("gem: source %s cannot be written in the gemrc", common.ReprStr(source))
	}
	return ":sources:\n- " + s + "\n", nil
}

// gemEscape escapes every byte that is not unreserved (RFC 3986): rubygems unescapes the credentials with CGI.unescape
// (rubygems/request.rb:144-146, uri_formatter.rb), which reads "+" as a space; Go's userinfo escaping leaves "+" as is.
func gemEscape(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		c := s[i]
		if c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' || c >= '0' && c <= '9' || c == '-' || c == '.' || c == '_' || c == '~' {
			b.WriteByte(c)
		} else {
			fmt.Fprintf(&b, "%%%02X", c)
		}
	}
	return b.String()
}

// hideGemOutput removes from gem's output every URL holding "@", then the login and the password, raw or escaped.
func hideGemOutput(s, login, password string) string {
	s = reAtURL.ReplaceAllString(s, "<URL with credentials, not shown>")
	var vals []string
	if login != "" && password != "" {
		vals = append(vals, gemEscape(login)+":"+gemEscape(password), gemEscape(password), url.QueryEscape(password), url.PathEscape(password))
	}
	vals = append(vals, password, login)
	sort.Slice(vals, func(i, j int) bool { return len(vals[i]) > len(vals[j]) })
	for _, v := range vals {
		if v != "" {
			s = strings.ReplaceAll(s, v, "<hidden>")
		}
	}
	return s
}

// gemGroups returns the invocations: one per source and platform, in the order of first appearance; under credentials the
// first invocation carries one gem only (decision « 1re seule puis groupes »).
func gemGroups(items []gemItem, creds bool) [][]int {
	type key struct{ source, platform string }
	var order []key
	by := map[key][]int{}
	for i, it := range items {
		k := key{it.Source, it.Platform}
		if _, ok := by[k]; !ok {
			order = append(order, k)
		}
		by[k] = append(by[k], i)
	}
	var r [][]int
	for _, k := range order {
		r = append(r, by[k])
	}
	if creds && len(r) > 0 && len(r[0]) > 1 {
		r = append([][]int{{r[0][0]}, r[0][1:]}, r[1:]...)
	}
	return r
}

// gemEnv is gem's whole environment, every directory under d.
func gemEnv(bin, d string) []string {
	env := []string{"PATH=" + bin, "HOME=" + filepath.Join(d, "home"), "GEM_HOME=" + filepath.Join(d, "gemhome"),
		"GEM_PATH=" + filepath.Join(d, "gemhome"), "GEM_SPEC_CACHE=" + filepath.Join(d, "speccache"),
		"XDG_CONFIG_HOME=" + filepath.Join(d, "xdg", "config"), "XDG_CACHE_HOME=" + filepath.Join(d, "xdg", "cache"),
		"XDG_DATA_HOME=" + filepath.Join(d, "xdg", "data"), "LANG=C.UTF-8"}
	if v, ok := os.LookupEnv("SSL_CERT_FILE"); ok {
		env = append(env, "SSL_CERT_FILE="+v)
	}
	return env
}

// gemDirs makes the directories of one run under d, and returns its empty working directory.
func gemDirs(d string) (string, error) {
	for _, x := range []string{"home", "gemhome", "speccache", "xdg", "cwd"} {
		if err := os.MkdirAll(filepath.Join(d, x), 0o700); err != nil {
			return "", err
		}
	}
	return filepath.Join(d, "cwd"), nil
}

// findBin resolves the binary of variable v (absolute) or of the PATH, and checks the name it leads to.
func findBin(v, name string, re *regexp.Regexp, what string) (string, error) {
	p := os.Getenv(v)
	if p != "" && !filepath.IsAbs(p) {
		return "", common.Refuse("gem: %s is not an absolute path: %s", v, p)
	}
	if p == "" {
		var err error
		if p, err = exec.LookPath(name); err != nil {
			return "", common.Refuse("gem: %s not found in PATH (or %s)", name, v)
		}
	}
	a, err := filepath.Abs(p)
	if err != nil {
		return "", err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return "", common.Refuse("gem: %s: %v", a, err)
	}
	if !re.MatchString(filepath.Base(r)) {
		return "", common.Refuse("gem: %s leads to %s, which is not a %s (mise shim?)", a, r, what)
	}
	return r, nil
}

// FindGem returns the link to the host's gem made in tmp/bin, beside its ruby, and the version of rubygems.
func FindGem(tmp string) (string, string, error) {
	g, err := findBin("CLOSURE_GEM", "gem", reGemScript, "gem script")
	if err != nil {
		return "", "", err
	}
	r, err := findBin("CLOSURE_RUBY", "ruby", reRubyBin, "ruby binary")
	if err != nil {
		return "", "", err
	}
	if _, err := os.Lstat(gemSystemRC); err == nil {
		return "", "", common.Refuse("gem: the system gemrc %s exists; gem reads it before closure's own (sources, TLS): refused", gemSystemRC)
	}
	bin := filepath.Join(tmp, "bin")
	if err := os.MkdirAll(bin, 0o700); err != nil {
		return "", "", err
	}
	link := filepath.Join(bin, "gem")
	if err := os.Symlink(g, link); err != nil {
		return "", "", err
	}
	if err := os.Symlink(r, filepath.Join(bin, "ruby")); err != nil {
		return "", "", err
	}
	d := filepath.Join(tmp, "probe")
	defer removeAll(d)
	cwd, err := gemDirs(d)
	if err != nil {
		return "", "", err
	}
	limitCoreDumps()
	ctx, cancel := context.WithTimeout(context.Background(), 120*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, link, "--version")
	cmd.Dir, cmd.Env = cwd, gemEnv(bin, d)
	out, err := cmd.CombinedOutput()
	s := strings.TrimSpace(string(out))
	m := reRubygemsVer.FindStringSubmatch(s)
	if err != nil || m == nil {
		return "", "", common.Refuse("gem: %s is not a working gem: %s", g, firstLines(s, 2))
	}
	if m[1] != RubygemsMinor {
		return "", "", common.Refuse("gem: %s: only rubygems %s is admitted (measured: 4.0.18): %s", g, RubygemsMinor, s)
	}
	return link, s, nil
}

// gemSource is the source gem reads for an item: under the bundler registry proxy, the proxy's prefix for rubygems.org (the
// rule "path": proxy + the registry path, so downloads/<file> under the prefix), never rubygems.org itself; another remote of
// the lockfile is read as is (closure's reviewed list, launch), as closure's client did. It does not depend on the downloader
// given (a read-only cache in front of the proxy hides its Target).
func gemSource(it gemItem, proxy string) string {
	if proxy != "" && it.Source == "https://rubygems.org/" {
		return proxy
	}
	return it.Source
}

// gemDone: the entries given to gem, by gemKey: the sha256 of the file written, or the reason of the refusal.
type gemDone struct {
	written map[string]string
	failed  map[string]string
}

// gemDownloads runs gem for the registry gems of the request, in series, then controls and writes their files.
func (f *Closure) gemDownloads(by map[string]common.Entry, o Options) (gemDone, error) {
	d := gemDone{written: map[string]string{}, failed: map[string]string{}}
	if len(by) == 0 {
		return d, nil
	}
	var items []gemItem
	for k, e := range by {
		it, err := gemItemOf(e)
		if err == nil {
			it.Source = gemSource(it, o.GemProxy)
		}
		if err != nil {
			d.failed[k] = err.Error()
			continue
		}
		items = append(items, it)
	}
	// the "ruby" invocation first, then the other platforms; each in the order of the file names
	sort.Slice(items, func(i, j int) bool {
		a, b := items[i], items[j]
		if (a.Platform == "ruby") != (b.Platform == "ruby") {
			return a.Platform == "ruby"
		}
		if a.Source != b.Source {
			return a.Source < b.Source
		}
		if a.Platform != b.Platform {
			return a.Platform < b.Platform
		}
		return a.File < b.File
	})
	if len(items) == 0 {
		return d, nil
	}
	tmp := filepath.Join(f.Output, "tmp-gem")
	defer removeAll(tmp)
	link, version, err := FindGem(tmp)
	if err != nil {
		for _, it := range items {
			d.failed[gemKey(it.E)] = err.Error()
		}
		return d, nil
	}
	if o.Log != nil {
		o.Log("bundler: gems downloaded by the real gem (rubygems " + version + ")")
	}
	creds := o.GemLogin != "" && o.GemProxy != ""
	credFailed := ""
	for n, g := range gemGroups(items, creds) {
		its := make([]gemItem, len(g))
		for i, x := range g {
			its[i] = items[x]
		}
		withCreds := creds && strings.HasPrefix(its[0].Source, o.GemProxy)
		if withCreds && credFailed != "" {
			for _, it := range its {
				d.failed[gemKey(it.E)] = "gem: not run with the proxy credentials, after the failure of " + credFailed
			}
			continue
		}
		login, password := "", ""
		if withCreds {
			login, password = o.GemLogin, o.GemPassword
		}
		files, runErr := f.gemRun(link, filepath.Join(tmp, fmt.Sprint(n+1)), its, login, password)
		failed := false
		for _, it := range its {
			k := gemKey(it.E)
			b, ok := files[it.File]
			if !ok {
				failed = true
				why := "gem: " + it.File + " not written by gem"
				if runErr != nil {
					why = "gem: " + it.File + ": " + runErr.Error()
				}
				d.failed[k] = why
				continue
			}
			proof, err := digest.Verify(b, it.E.Hashes)
			if err == nil {
				var x common.Entry
				if x, err = f.writeEntry(it.E, "gem/"+it.File, b, it.URL, proof); err == nil {
					d.written[k] = common.Val(x.SHA256)
					continue
				}
			}
			failed = true
			d.failed[k] = err.Error()
		}
		if withCreds && (failed || runErr != nil) && credFailed == "" {
			credFailed = its[0].File
		}
	}
	return d, nil
}

// gemRun runs one gem fetch in d (removed after) and returns the expected files it wrote, and gem's failure (output masked).
// A file not asked for refuses the whole invocation (no file returned).
func (f *Closure) gemRun(link, d string, its []gemItem, login, password string) (map[string][]byte, error) {
	defer removeAll(d)
	cwd, err := gemDirs(d)
	if err != nil {
		return nil, err
	}
	rc, err := gemRC(its[0].Source, login, password)
	if err != nil {
		return nil, err
	}
	rcPath := filepath.Join(d, "gemrc")
	if err := os.WriteFile(rcPath, []byte(rc), 0o600); err != nil {
		return nil, err
	}
	args := []string{"fetch"}
	expected := map[string]bool{}
	for _, it := range its {
		args = append(args, it.Name+":"+it.Version)
		expected[it.File] = true
	}
	args = append(args, "--platform", its[0].Platform, "--no-suggestions", "--config-file", rcPath)
	limitCoreDumps()
	ctx, cancel := context.WithTimeout(context.Background(), 1800*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, link, args...)
	cmd.Dir, cmd.Env = cwd, gemEnv(filepath.Dir(link), d)
	o, runErr := cmd.CombinedOutput()
	if runErr != nil {
		var exit *exec.ExitError
		if !errors.As(runErr, &exit) && ctx.Err() == nil {
			return nil, runErr
		}
		s := hideGemOutput(strings.NewReplacer(d, "<tmp>").Replace(strings.TrimSpace(string(o))), login, password)
		runErr = common.Refuse("gem fetch failed for %s (%v): %s", gemFailLabel(its), runErr, tail(s, 1500))
	}
	es, err := os.ReadDir(cwd)
	if err != nil {
		return nil, err
	}
	files := map[string][]byte{}
	for _, x := range es {
		if !expected[x.Name()] || !x.Type().IsRegular() {
			return nil, common.Refuse("gem: unexpected file %s written by gem (platform fallback?): the invocation is refused", common.ReprStr(x.Name()))
		}
		fh, err := os.Open(filepath.Join(cwd, x.Name()))
		if err != nil {
			return nil, err
		}
		b, err := io.ReadAll(io.LimitReader(fh, network.Size+1))
		fh.Close()
		if err != nil {
			return nil, err
		}
		if len(b) > network.Size {
			return nil, common.Refuse("gem: %s is larger than %d bytes", x.Name(), network.Size)
		}
		files[x.Name()] = b
	}
	return files, runErr
}

// gemRubyOnly drops the platform gems of the registry (the façade without binary, as Hermeto: bundler/parser.py:96-118).
func gemRubyOnly(es []common.Entry) []common.Entry {
	var r []common.Entry
	for _, e := range es {
		if e.Type == "gem" && e.Source == "registry" && hasProp(e, "binary") {
			continue
		}
		r = append(r, e)
	}
	return r
}

func hasProp(e common.Entry, p string) bool {
	for _, x := range e.Props {
		if x == p {
			return true
		}
	}
	return false
}

// gemFailLabel names the gems of a failed invocation (the first five, then their count): gem does not say which one failed, so
// the refusal names them all, not the first one only (« Laisser nommé », bundler, corrected at the change of the tool of the
// chapter yarn 1).
func gemFailLabel(its []gemItem) string {
	if len(its) == 1 {
		return its[0].File
	}
	var fs []string
	for i := 0; i < len(its) && i < 5; i++ {
		fs = append(fs, its[i].File)
	}
	s := "the invocation of " + strings.Join(fs, ", ")
	if len(its) > 5 {
		s += fmt.Sprintf(" and %d more", len(its)-5)
	}
	return s
}
