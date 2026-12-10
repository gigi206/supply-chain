package closure

// pip's wheels by the real pip (cadrage-pip-binaire.md; owner's decisions of 10/12/2026: « pip (Reco.) », « (a) Partage
// (Reco.) », « b : URL directe (Reco.) »). closure still reads the index and chooses each file by the lockfile's digests
// (pypiFiles, proxy gates included); then, for every wheel, the real pip downloads the exact URL and checks its digest:
//   - only a wheel goes to pip, judged on the last segment of the URL given to pip (not on the index's filename: pip download
//     runs the build backend of a source archive, even a direct reference under --only-binary, PI-1, PI-2, PI-12); source
//     archives, their crates and git stay with closure's client;
//   - gates before pip, each a refusal of the wheel: closure's URL check (reviewed list, or a link admitted under the pip
//     proxy's files prefix), no query, fragment, credentials, blank or control character, no IP address as host (pip's
//     truststore refuses it, PI-26a), a readable wheel name (its tags), a sha256, sha384 or sha512 digest;
//   - python3 of the host (CLOSURE_PYTHON, absolute, or the PATH; a path that does not lead to python3 or python3.<n>, mise's
//     shim, is refused), linked alone in a new directory, probed by `-I -B -m pip --version`: pip 26 only (measured: 26.0.1);
//   - one `python3 -I -B -m pip --isolated download --no-deps --require-hashes --only-binary=:all: --no-index --no-cache-dir
//     --disable-pip-version-check --no-input --keyring-provider disabled --retries 1 --timeout 60 --ignore-requires-python`
//     per wheel, with the tags read in its name and a requirement file of one line written by closure (`name @ URL --hash=…`);
//     PATH holding the link only, new HOME, TMPDIR and working directory, PIP_CONFIG_FILE=/dev/null, the caller's
//     SSL_CERT_FILE, NETRC for the pip proxy's credentials (0600, never logged); nothing else;
//   - under credentials, the first wheel runs alone, and any failure of pip stops the later runs with credentials;
//   - after pip, exactly one file of the expected name; closure computes its digests again and writes it under deps/pip as
//     before (same path, URL, proof in closure.json).
// Named gaps: pip follows redirections (PI-23, PI-24), and the netrc's credentials follow to another port of the same host;
// HTTPS_PROXY is not passed to pip; SSL_CERT_FILE adds to the system's roots; wheels refused under a proxy given by an IP
// address; pip 25 refused; a CLOSURE_PYTHON in a venv leads, resolved, to its base interpreter; one pip run per wheel.

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"sync/atomic"
	"time"
	"unicode"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/network"
)

// PipMajor is the only pip major version admitted (measured: 26.0.1).
const PipMajor = "26"

var (
	rePipVersion = regexp.MustCompile(`^pip ([0-9]+)\.[0-9]+(\.[0-9]+)? from (.+) \(python ([0-9]+\.[0-9]+)\)$`)
	rePythonName = regexp.MustCompile(`^python3(\.[0-9]+)?$`)
	rePipName    = regexp.MustCompile(`^[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?$`)
	reInterp     = regexp.MustCompile(`^([a-z]+?)([0-9])([0-9]+)$`)
	reWheelTag   = regexp.MustCompile(`^[A-Za-z0-9_.]+$`)
)

// pipState is the state of the pip runs of one closure: the proxy's credentials, the interpreter found once, the guard.
type pipState struct {
	login, password string
	log             func(string)
	once            sync.Once
	link, version   string
	err             error
	n               atomic.Int64
	gate            sync.Mutex
	credOK          bool   // a pip run under credentials succeeded
	credFailed      string // the wheel whose pip run under credentials failed first ("": none)
}

// PipWheelURL tells whether an URL goes to pip: the last segment of its path, decoded, ends with ".whl".
func PipWheelURL(u string) bool {
	return strings.HasSuffix(urlName(u), ".whl")
}

// pipLine checks the URL and the entry before pip and returns the requirement line, the tags and the expected file name.
func pipLine(e common.Entry, u string) (string, []string, string, error) {
	if strings.IndexFunc(u, func(r rune) bool { return unicode.IsSpace(r) || unicode.IsControl(r) }) >= 0 {
		return "", nil, "", common.Refuse("pip: a blank or a control character in the URL of the wheel")
	}
	a := common.URLSplit(u)
	if a.Scheme != "https" || a.Query != "" || a.Fragment != "" || strings.Contains(u, "#") || strings.Contains(u, "?") || a.AUser() {
		return "", nil, "", common.Refuse("pip: the URL of the wheel must be https, without query, fragment or credentials")
	}
	if net.ParseIP(a.Host()) != nil {
		return "", nil, "", common.Refuse("pip: a wheel host given by an IP address is refused (pip's TLS, truststore, needs a name)")
	}
	name := urlName(u)
	if strings.IndexFunc(name, func(r rune) bool { return unicode.IsSpace(r) || unicode.IsControl(r) }) >= 0 || strings.Contains(name, "/") {
		return "", nil, "", common.Refuse("pip: unreadable wheel name %s", common.ReprStr(name))
	}
	tags, err := pipTags(name)
	if err != nil {
		return "", nil, "", err
	}
	if !rePipName.MatchString(e.Name) {
		return "", nil, "", common.Refuse("pip: unexpected project name %s", common.ReprStr(e.Name))
	}
	var hs []string
	for _, h := range e.Hashes {
		if h.Alg == "sha256" || h.Alg == "sha384" || h.Alg == "sha512" {
			hs = append(hs, "--hash="+h.Alg+":"+h.Hex)
		}
	}
	if len(hs) == 0 {
		return "", nil, "", common.Refuse("pip: no sha256, sha384 or sha512 digest for the wheel")
	}
	return e.Name + " @ " + u + " " + strings.Join(hs, " "), tags, name, nil
}

// pipTags reads pip's forced tags in a wheel's name, as the benches of phases 2 and 3: the first interpreter tag gives
// --implementation and --python-version ("py…": cp and 3.13), the first ABI tag --abi, every platform tag a --platform.
func pipTags(name string) ([]string, error) {
	t := strings.Split(strings.TrimSuffix(name, ".whl"), "-")
	if len(t) < 5 || len(t) > 6 {
		return nil, common.Refuse("pip: unreadable wheel name %s", common.ReprStr(name))
	}
	py, abi, plat := t[len(t)-3], t[len(t)-2], t[len(t)-1]
	for _, x := range []string{py, abi, plat} {
		if !reWheelTag.MatchString(x) {
			return nil, common.Refuse("pip: unreadable wheel name %s", common.ReprStr(name))
		}
	}
	p := strings.Split(py, ".")[0]
	impl, ver := "cp", "3.13"
	if m := reInterp.FindStringSubmatch(p); m != nil && !strings.HasPrefix(p, "py") {
		impl, ver = m[1], m[2]+"."+m[3]
	} else if !strings.HasPrefix(p, "py") {
		return nil, common.Refuse("pip: unreadable interpreter tag in %s", common.ReprStr(name))
	}
	r := []string{"--implementation", impl, "--python-version", ver, "--abi", strings.Split(abi, ".")[0]}
	for _, x := range strings.Split(plat, ".") {
		if x == "" {
			return nil, common.Refuse("pip: unreadable wheel name %s", common.ReprStr(name))
		}
		r = append(r, "--platform", x)
	}
	return r, nil
}

// pipNetrc is the netrc file giving pip the pip proxy's credentials: one line, machine being the host without port (requests
// reads urlparse(url).hostname), values quoted with "\" and """ escaped (Python's netrc). A line break or a control character
// in a value is refused; the values never appear in a refusal.
func pipNetrc(host, login, password string) (string, error) {
	bad := func(s string) bool { return s == "" || strings.IndexFunc(s, unicode.IsControl) >= 0 }
	if bad(login) || bad(password) || host == "" {
		return "", common.Refuse("pip proxy credentials: an empty value or a control character cannot be written for pip (netrc)")
	}
	q := strings.NewReplacer(`\`, `\\`, `"`, `\"`)
	return "machine " + strings.ToLower(host) + " login \"" + q.Replace(login) + "\" password \"" + q.Replace(password) + "\"\n", nil
}

// pipEnv is pip's whole environment: the link's directory as PATH, new HOME and TMPDIR, no configuration file, the caller's
// SSL_CERT_FILE, NETRC when given.
func pipEnv(bin, home, tmp, netrc string) []string {
	env := []string{"PATH=" + bin, "HOME=" + home, "TMPDIR=" + tmp, "PIP_CONFIG_FILE=" + os.DevNull}
	if v, ok := os.LookupEnv("SSL_CERT_FILE"); ok {
		env = append(env, "SSL_CERT_FILE="+v)
	}
	if netrc != "" {
		env = append(env, "NETRC="+netrc)
	}
	return env
}

// pipDirs makes HOME, TMPDIR and the working directory of one run under d.
func pipDirs(d string) (home, tmp, cwd string, err error) {
	home, tmp, cwd = filepath.Join(d, "home"), filepath.Join(d, "tmp"), filepath.Join(d, "cwd")
	for _, x := range []string{home, tmp, cwd} {
		if err = os.MkdirAll(x, 0o700); err != nil {
			return
		}
	}
	return
}

// FindPython returns the link to the host's python3 (CLOSURE_PYTHON, absolute, otherwise the PATH) made in tmp/bin, and the
// line of `pip --version`. A path that does not lead to a file named python3 or python3.<n> (mise's shim leads to mise) is
// refused before anything runs; then `python3 -I -B -m pip --version` runs in an empty directory, in pip's environment; only
// pip 26 is admitted.
func FindPython(tmp string) (string, string, error) {
	p := os.Getenv("CLOSURE_PYTHON")
	if p != "" && !filepath.IsAbs(p) {
		return "", "", common.Refuse("pip: CLOSURE_PYTHON is not an absolute path: %s", p)
	}
	if p == "" {
		var err error
		if p, err = exec.LookPath("python3"); err != nil {
			return "", "", common.Refuse("pip: python3 not found in PATH (or CLOSURE_PYTHON)")
		}
	}
	a, err := filepath.Abs(p)
	if err != nil {
		return "", "", err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return "", "", common.Refuse("pip: %s: %v", a, err)
	}
	if !rePythonName.MatchString(filepath.Base(r)) {
		return "", "", common.Refuse("pip: %s leads to %s, which is not a python3 binary (mise shim?)", a, r)
	}
	bin := filepath.Join(tmp, "bin")
	if err := os.MkdirAll(bin, 0o700); err != nil {
		return "", "", err
	}
	link := filepath.Join(bin, "python3")
	if err := os.Symlink(r, link); err != nil {
		return "", "", err
	}
	d := filepath.Join(tmp, "probe")
	defer removeAll(d)
	home, t, cwd, err := pipDirs(d)
	if err != nil {
		return "", "", err
	}
	limitCoreDumps()
	ctx, cancel := context.WithTimeout(context.Background(), 120*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, link, "-I", "-B", "-m", "pip", "--version")
	cmd.Dir, cmd.Env = cwd, pipEnv(bin, home, t, "")
	out, err := cmd.CombinedOutput()
	s := strings.TrimSpace(string(out))
	m := rePipVersion.FindStringSubmatch(s)
	if err != nil || m == nil {
		return "", "", common.Refuse("pip: %s is not a python3 with pip: %s", r, firstLines(s, 2))
	}
	if m[1] != PipMajor {
		return "", "", common.Refuse("pip: %s: only pip %s is admitted (measured: 26.0.1): %s", r, PipMajor, s)
	}
	return link, s, nil
}

// find runs FindPython once for the closure (under <output>/tmp-pip), and logs its line.
func (p *pipState) find(output string) (string, error) {
	p.once.Do(func() {
		p.link, p.version, p.err = FindPython(filepath.Join(output, "tmp-pip"))
		if p.err == nil && p.log != nil {
			p.log("pip: wheels downloaded by the real pip (" + p.version + ")")
		}
	})
	return p.link, p.err
}

// pipWheel downloads one wheel by the real pip, then controls and writes it as closure's client did.
func (f *Closure) pipWheel(e common.Entry, u string) (common.Entry, error) {
	if err := f.Net.Check(u); err != nil {
		return common.Entry{}, err
	}
	line, tags, name, err := pipLine(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	p := f.pip
	if p == nil {
		return common.Entry{}, errors.New("pip: no pip state")
	}
	netrc := ""
	if r, ok := f.Net.(network.IndexResolver); ok && r.Admitted(u) && p.login != "" {
		if netrc, err = pipNetrc(common.URLSplit(u).Host(), p.login, p.password); err != nil {
			return common.Entry{}, err
		}
	}
	link, err := p.find(f.Output)
	if err != nil {
		return common.Entry{}, err
	}
	run := func() ([]byte, error) { return f.pipRun(link, line, tags, name, netrc) }
	var b []byte
	if netrc == "" {
		b, err = run()
	} else {
		// guard of the credentials: the first wheel alone, and no run with them after a failure (a wrong password on a real
		// account; the index may have come from the cache, without any request to the proxy)
		p.gate.Lock()
		switch {
		case p.credFailed != "":
			p.gate.Unlock()
			return common.Entry{}, common.Refuse("pip: not run with the proxy credentials, after the failure of %s", p.credFailed)
		case !p.credOK:
			b, err = run()
			if err != nil {
				p.credFailed = name
			} else {
				p.credOK = true
			}
			p.gate.Unlock()
		default:
			p.gate.Unlock()
			if b, err = run(); err != nil {
				p.gate.Lock()
				if p.credFailed == "" {
					p.credFailed = name
				}
				p.gate.Unlock()
			}
		}
	}
	if err != nil {
		return common.Entry{}, err
	}
	ok, err := digest.Verify(b, e.Hashes)
	if err != nil {
		return common.Entry{}, err
	}
	return f.writeEntry(e, "pip/"+name, b, u, ok)
}

// pipRun runs pip for one wheel in a new directory under <output>/tmp-pip, removed after, and returns the file it wrote.
func (f *Closure) pipRun(link, line string, tags []string, name, netrc string) ([]byte, error) {
	d := filepath.Join(f.Output, "tmp-pip", fmt.Sprint(f.pip.n.Add(1)))
	defer removeAll(d)
	home, tmp, cwd, err := pipDirs(d)
	if err != nil {
		return nil, err
	}
	out := filepath.Join(d, "out")
	if err := os.MkdirAll(out, 0o700); err != nil {
		return nil, err
	}
	req := filepath.Join(d, "requirement.txt")
	if err := os.WriteFile(req, []byte(line+"\n"), 0o600); err != nil {
		return nil, err
	}
	nrc := ""
	if netrc != "" {
		nrc = filepath.Join(d, "netrc")
		if err := os.WriteFile(nrc, []byte(netrc), 0o600); err != nil {
			return nil, err
		}
	}
	args := []string{"-I", "-B", "-m", "pip", "--isolated", "download", "--no-deps", "--require-hashes", "--only-binary=:all:",
		"--no-index", "--no-cache-dir", "--disable-pip-version-check", "--no-input", "--keyring-provider", "disabled",
		"--retries", "1", "--timeout", "60", "--ignore-requires-python"}
	args = append(append(args, tags...), "-d", out, "-r", req)
	limitCoreDumps()
	ctx, cancel := context.WithTimeout(context.Background(), 1800*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, link, args...)
	cmd.Dir, cmd.Env = cwd, pipEnv(filepath.Dir(link), home, tmp, nrc)
	o, err := cmd.CombinedOutput()
	if err != nil {
		var exit *exec.ExitError
		if !errors.As(err, &exit) && ctx.Err() == nil {
			return nil, err
		}
		s := strings.NewReplacer(d, "<tmp>").Replace(strings.TrimSpace(string(o)))
		return nil, common.Refuse("pip download failed for %s (%v): %s", name, err, tail(s, 1500))
	}
	es, err := os.ReadDir(out)
	if err != nil {
		return nil, err
	}
	if len(es) != 1 || es[0].Name() != name || !es[0].Type().IsRegular() {
		var ns []string
		for _, x := range es {
			ns = append(ns, x.Name())
		}
		return nil, common.Refuse("pip: expected the only file %s, pip wrote %s", common.ReprStr(name), common.ReprStr(strings.Join(ns, ", ")))
	}
	fh, err := os.Open(filepath.Join(out, name))
	if err != nil {
		return nil, err
	}
	defer fh.Close()
	b, err := io.ReadAll(io.LimitReader(fh, network.Size+1))
	if err != nil {
		return nil, err
	}
	if len(b) > network.Size {
		return nil, common.Refuse("pip: %s is larger than %d bytes", name, network.Size)
	}
	return b, nil
}
