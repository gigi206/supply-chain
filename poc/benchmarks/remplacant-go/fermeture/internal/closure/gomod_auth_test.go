package closure

import (
	"encoding/base64"
	"encoding/pem"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"

	"closure/internal/lockfiles"
)

// Chapter « mandataires » (cadrage-mandataires-identifiants.md, 2.3): the credentials of the gomod proxy go to the real go in
// a netrc file (0600) with GOAUTH=netrc; go is not run again after a 401 or a 403 (named gap with Hermeto). Canaries only.

const goLogin, goPass, goWrong = "canari-login-7f3a", "canari-mdp-91bd", "canari-faux-2c5e"

func TestGoNetrc(t *testing.T) {
	for _, c := range []struct{ proxy, machine string }{
		{"https://n.example.org:8443/repository/go/", "n.example.org:8443"},
		{"https://n.example.org/repository/go/", "n.example.org"},
	} {
		s, err := goNetrc(c.proxy, goLogin, `canari#"\é`)
		if err != nil || s != "machine "+c.machine+" login "+goLogin+" password canari#\"\\é\n" {
			t.Errorf("%s: %q %v", c.proxy, s, err)
		}
	}
	for _, c := range []struct{ proxy, login, pass string }{
		{"https://n.example.org/go/", "canari login", goPass},
		{"https://n.example.org/go/", goLogin, "canari\tmdp"},
		{"https://n.example.org/go/", goLogin, "canari\nmachine x"},
		{"https://n.example.org/go/", goLogin, "canari\u00a0mdp"},
		{DefaultGoProxy, goLogin, goPass},
		{"", goLogin, goPass},
		{"file:///srv/go", goLogin, goPass},
	} {
		_, err := goNetrc(c.proxy, c.login, c.pass)
		if err == nil {
			t.Errorf("%q %q %q: accepted", c.proxy, c.login, c.pass)
			continue
		}
		if strings.Contains(err.Error(), "canari") {
			t.Errorf("credentials in the refusal: %v", err)
		}
	}
}

func TestGoEnvNetrc(t *testing.T) {
	has := func(e []string, s string) bool {
		for _, x := range e {
			if x == s {
				return true
			}
		}
		return false
	}
	e := goEnv("/g/bin/go", "https://n/go/", "/t", "off", "")
	if !has(e, "GOAUTH=off") || strings.Contains(strings.Join(e, "\n"), "NETRC=") {
		t.Errorf("without credentials: %v", e)
	}
	e = goEnv("/g/bin/go", "https://n/go/", "/t", "off", "/t/netrc")
	if !has(e, "GOAUTH=netrc") || !has(e, "NETRC=/t/netrc") || has(e, "GOAUTH=off") {
		t.Errorf("with credentials: %v", e)
	}
}

// goAuthProxy serves a file proxy in TLS, demanding Basic canari credentials; status forces an answer for every request when
// not zero. It counts the requests by Authorization ("juste", "fausse", "sans"), as mandataire_banc.py --exige-auth.
type goAuthProxy struct {
	mu     sync.Mutex
	count  map[string]int
	status int
}

func (p *goAuthProxy) seen(k string) int {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.count[k]
}

func startGoAuthProxy(t *testing.T, dir string) (*goAuthProxy, string) {
	p := &goAuthProxy{count: map[string]int{}}
	want := "Basic " + base64.StdEncoding.EncodeToString([]byte(goLogin+":"+goPass))
	files := http.FileServer(http.Dir(dir))
	srv := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		a := r.Header.Get("Authorization")
		k := map[bool]string{true: "juste", false: "fausse"}[a == want]
		if a == "" {
			k = "sans"
		}
		p.mu.Lock()
		p.count[k]++
		st := p.status
		p.mu.Unlock()
		if st != 0 {
			w.WriteHeader(st)
			return
		}
		if k != "juste" {
			w.Header().Set("WWW-Authenticate", `Basic realm="banc"`)
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		files.ServeHTTP(w, r)
	}))
	t.Cleanup(srv.Close)
	ca := filepath.Join(t.TempDir(), "ca.pem")
	if err := os.WriteFile(ca, pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: srv.Certificate().Raw}), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("SSL_CERT_FILE", ca) // passed on to go by goEnv
	return p, srv.URL + "/"
}

// The real go of this toolchain, through a TLS proxy that demands the credentials: the right ones pass, every request carrying
// them; a wrong password or a 403 gives one run of go only (goTries 5), a refusal naming the code and no credential.
func TestRunGoAuth(t *testing.T) {
	goBin := filepath.Join(runtime.GOROOT(), "bin", "go") //nolint:staticcheck // the toolchain that runs the test
	if _, err := os.Stat(goBin); err != nil {
		t.Skip("no go binary in GOROOT")
	}
	old := goTries
	goTries = 5
	t.Cleanup(func() { goTries = old })
	dir := t.TempDir()
	s := goProxyDir(t, dir)
	mv := lockfiles.ModVer{Mod: "example.com/Dep", Ver: "v1.0.0"}
	run := func(proxy, pass string) ([]goFile, []RefusalPurl, string, time.Duration) {
		src := t.TempDir()
		os.WriteFile(filepath.Join(src, "go.mod"), []byte("module example.com/p\n\ngo 1.21\n\nrequire example.com/Dep v1.0.0\n"), 0o644)
		os.WriteFile(filepath.Join(src, "go.sum"), []byte("example.com/Dep v1.0.0 h1:"+s.zips[mv]+"\nexample.com/Dep v1.0.0/go.mod h1:"+s.mods[mv]+"\n"), 0o644)
		r := goRun{base: src, sums: goSums{zips: map[lockfiles.ModVer]string{mv: s.zips[mv]}, mods: map[lockfiles.ModVer]string{mv: s.mods[mv]}},
			mainPurl: "pkg:golang/example.com/p"}
		nrc, err := goNetrc(proxy, goLogin, pass)
		if err != nil {
			t.Fatal(err)
		}
		tmp := filepath.Join(t.TempDir(), "tmp")
		t0 := time.Now()
		files, rs, err := runGo(goBin, proxy, nrc, src, "", tmp, r)
		d := time.Since(t0)
		removeAll(tmp)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := os.Stat(tmp); err == nil {
			t.Error("work directory (and its netrc) left")
		}
		all := ""
		for _, x := range rs {
			all += x.Purl + " " + x.Reason + "\n"
		}
		return files, rs, all, d
	}
	p, proxy := startGoAuthProxy(t, dir)
	files, rs, _, _ := run(proxy, goPass)
	if len(rs) != 0 || len(files) != 3 {
		t.Fatalf("right credentials: %d files, refusals %v", len(files), rs)
	}
	if p.seen("juste") == 0 || p.seen("sans") != 0 || p.seen("fausse") != 0 {
		t.Errorf("right credentials: requests %v", p.count)
	}
	for _, c := range []struct {
		name, pass string
		status     int
		code       string
	}{{"wrong password", goWrong, 0, "401 Unauthorized"}, {"403", goPass, http.StatusForbidden, "403 Forbidden"}} {
		// the requests of one run of go, measured with goTries 1, then the same case with goTries 5: same number of
		// requests, and no wait of the retries (1 s before the second run)
		counts := map[int]int{}
		for _, tries := range []int{1, 5} {
			goTries = tries
			p, proxy := startGoAuthProxy(t, dir)
			p.status = c.status
			_, rs, all, d := run(proxy, c.pass)
			if len(rs) == 0 || !strings.Contains(all, c.code) {
				t.Errorf("%s: refusals %q", c.name, all)
			}
			if strings.Contains(all, "canari") || strings.Contains(all, base64.StdEncoding.EncodeToString([]byte(goLogin+":"+c.pass))) {
				t.Errorf("%s: credentials in the refusals: %q", c.name, all)
			}
			counts[tries] = p.seen("juste") + p.seen("fausse") + p.seen("sans")
			if tries == 5 && d >= time.Second {
				t.Errorf("%s: %v, go run again?", c.name, d)
			}
		}
		if counts[1] == 0 || counts[5] != counts[1] {
			t.Errorf("%s: requests with goTries 1 then 5: %v", c.name, counts)
		}
	}
}
