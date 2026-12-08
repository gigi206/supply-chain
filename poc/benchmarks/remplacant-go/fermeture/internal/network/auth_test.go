package network

import (
	"fmt"
	"io"
	"net/http"
	"strings"
	"sync"
	"testing"
)

// MC1 (cadrage-mandataires-identifiants.md, chapter « mandataires »): the proxy credentials of closure's client, written
// before the code. A recording transport answers every request; nothing leaves the process.

const basicA, basicB = "Y2FuYXJpLWxvZ2luLTdmM2E6Y2FuYXJpLW1kcC05MWJk", "Y2FuYXJpLWxvZ2luLTdmM2E6Y2FuYXJpLWZhdXgtMmM1ZQ=="

// recorder records the Authorization header of every request; redirects maps a URL to the Location it answers.
type recorder struct {
	mu        sync.Mutex
	auth      map[string]string // URL -> Authorization ("" when absent)
	order     []string
	redirects map[string]string
	status    map[string]int
	body      map[string]string
}

func (r *recorder) RoundTrip(q *http.Request) (*http.Response, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	u := q.URL.String()
	if r.auth == nil {
		r.auth = map[string]string{}
	}
	r.auth[u] = q.Header.Get("Authorization")
	r.order = append(r.order, u)
	resp := &http.Response{StatusCode: 200, Header: http.Header{}, Request: q, Body: io.NopCloser(strings.NewReader("ok " + u))}
	if l, ok := r.redirects[u]; ok {
		resp.StatusCode = http.StatusFound
		resp.Header.Set("Location", l)
	}
	if s, ok := r.status[u]; ok {
		resp.StatusCode = s
	}
	if b, ok := r.body[u]; ok {
		resp.Body = io.NopCloser(strings.NewReader(b))
	}
	return resp, nil
}

func (r *recorder) sent(t *testing.T, u, want string) {
	t.Helper()
	r.mu.Lock()
	defer r.mu.Unlock()
	got, ok := r.auth[u]
	if !ok {
		t.Errorf("%s: not requested (requests: %v)", u, r.order)
		return
	}
	if got != want {
		t.Errorf("%s: Authorization %q, want %q", u, got, want)
	}
}

func recording(rec *recorder) *Client {
	c := New(nil)
	c.http.Transport = rec
	return c
}

// The header goes to the requests under a prefix with credentials, and to them only.
func TestAuthUnderPrefixOnly(t *testing.T) {
	rec := &recorder{}
	c := recording(rec)
	if err := c.AllowProxyAuth("https://n.example.org/repository/npm/", basicA); err != nil {
		t.Fatal(err)
	}
	if err := c.AllowProxy("https://n.example.org/repository/rubygems/"); err != nil {
		t.Fatal(err)
	}
	for _, u := range []string{"https://n.example.org/repository/npm/x/-/x-1.tgz", "https://n.example.org/repository/rubygems/gems/x.gem",
		"https://registry.npmjs.org/x/-/x-1.tgz"} {
		if _, err := c.Get(u, ""); err != nil {
			t.Fatalf("%s: %v", u, err)
		}
	}
	rec.sent(t, "https://n.example.org/repository/npm/x/-/x-1.tgz", "Basic "+basicA)
	rec.sent(t, "https://n.example.org/repository/rubygems/gems/x.gem", "")
	rec.sent(t, "https://registry.npmjs.org/x/-/x-1.tgz", "")
}

// Two prefixes, equal or nested, with different credentials (none counts as different) are refused; the same credentials
// are accepted; unrelated prefixes keep their own.
func TestAuthNestedPrefixes(t *testing.T) {
	for _, c := range []struct {
		a, ba, b, bb string
		ok           bool
	}{
		{"https://n/r/pypi/", basicA, "https://n/r/pypi/simple/", basicA, true},
		{"https://n/r/pypi/", basicA, "https://n/r/pypi/simple/", basicB, false},
		{"https://n/r/pypi/simple/", basicA, "https://n/r/pypi/", basicB, false},
		{"https://n/r/", basicA, "https://n/r/npm/", "", false},
		{"https://n/r/npm/", "", "https://n/r/", basicA, false},
		{"https://n/r/npm/", basicA, "https://n/r/npm/", basicB, false},
		{"https://n/r/npm/", basicA, "https://n/r/npm/", basicA, true},
		{"https://n/r/npm/", basicA, "https://n/r/npm2/", basicB, true},
		{"https://n/r/npm/", basicA, "https://n:8443/r/npm/", basicB, true},
		{"https://n/r/npm/", "", "https://n/r/", "", true},
	} {
		cl := New(nil)
		if err := cl.AllowProxyAuth(c.a, c.ba); err != nil {
			t.Fatalf("%v: first prefix refused: %v", c, err)
		}
		err := cl.AllowProxyAuth(c.b, c.bb)
		if (err == nil) != c.ok {
			t.Errorf("%s (%t) then %s (%t): error %v, want ok=%v", c.a, c.ba != "", c.b, c.bb != "", err, c.ok)
		}
		if err != nil && (strings.Contains(err.Error(), basicA) || strings.Contains(err.Error(), basicB)) {
			t.Errorf("credentials in the refusal: %v", err)
		}
	}
	// unrelated prefixes with different credentials: each request carries its own
	rec := &recorder{}
	cl := recording(rec)
	cl.AllowProxyAuth("https://n.example.org/r/npm/", basicA)
	cl.AllowProxyAuth("https://n.example.org/r/npm2/", basicB)
	cl.Get("https://n.example.org/r/npm/x", "")
	cl.Get("https://n.example.org/r/npm2/x", "")
	rec.sent(t, "https://n.example.org/r/npm/x", "Basic "+basicA)
	rec.sent(t, "https://n.example.org/r/npm2/x", "Basic "+basicB)
}

// pip: the index and the admitted file links of the proxy carry the header; a file the sources give directly
// (files.pythonhosted.org, a direct URL requirement) never does (named gap with Hermeto, which sends it to every file).
func TestAuthPip(t *testing.T) {
	base := "https://n.example.org/repository/pypi/simple/"
	rec := &recorder{body: map[string]string{base + "idna/": "index"}}
	c := recording(rec)
	pip := Rule{Base: base, Kind: "pip"}
	c.AllowProxyAuth(pip.FilesPrefix(), basicA) // the order of regproxy.Wire
	c.AllowProxyAuth(pip.Base, basicA)
	p := &Proxied{Downloader: c, Rules: map[string]Rule{"pypi.org": pip}}
	if _, err := p.Get("https://pypi.org/simple/idna/", ""); err != nil {
		t.Fatal(err)
	}
	f, err := p.Resolve("https://pypi.org/simple/idna/", "../../packages/idna/3.10/idna-3.10-py3-none-any.whl#sha256=00")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := p.Get(f, ""); err != nil {
		t.Fatal(err)
	}
	direct := "https://files.pythonhosted.org/packages/a/b/idna-3.10.whl"
	if _, err := p.Get(direct, ""); err != nil {
		t.Fatal(err)
	}
	rec.sent(t, base+"idna/", "Basic "+basicA)
	rec.sent(t, f, "Basic "+basicA)
	rec.sent(t, direct, "")
}

// A redirect of the pip index to a path under its files prefix stays admitted, with the header (CheckRedirect compares the
// prefix found by underProxy, unchanged; the credentials come from a search of their own).
func TestAuthPipIndexRedirectToFilesPrefix(t *testing.T) {
	base := "https://n.example.org/repository/pypi/simple/"
	to := "https://n.example.org/repository/pypi/packages/idna/"
	rec := &recorder{redirects: map[string]string{base + "idna/": to}}
	c := recording(rec)
	pip := Rule{Base: base, Kind: "pip"}
	c.AllowProxyAuth(pip.FilesPrefix(), basicA)
	c.AllowProxyAuth(pip.Base, basicA)
	p := &Proxied{Downloader: c, Rules: map[string]Rule{"pypi.org": pip}}
	if _, err := p.Get("https://pypi.org/simple/idna/", ""); err != nil {
		t.Fatalf("redirect to the files prefix refused: %v", err)
	}
	rec.sent(t, base+"idna/", "Basic "+basicA)
	rec.sent(t, to, "Basic "+basicA)
}

// cargo: config.json and the crates under dl carry the header.
func TestAuthCargo(t *testing.T) {
	base := "https://n.example.org/repository/cargo/"
	rec := &recorder{body: map[string]string{base + "config.json": `{"dl": "https://n.example.org/repository/cargo/crates"}`}}
	c := recording(rec)
	c.AllowProxyAuth(base, basicA)
	p := &Proxied{Downloader: c, Rules: map[string]Rule{"static.crates.io": {Base: base, Kind: "cargo"}}}
	if _, err := p.Get("https://static.crates.io/crates/serde/serde-1.0.0.crate", ""); err != nil {
		t.Fatal(err)
	}
	rec.sent(t, base+"config.json", "Basic "+basicA)
	rec.sent(t, base+"crates/serde/1.0.0/download", "Basic "+basicA)
}

// A redirect under the same prefix carries the header; a redirect outside it is refused and never requested; the header
// never appears in a refusal.
func TestAuthRedirects(t *testing.T) {
	p := "https://n.example.org/repository/npm/"
	rec := &recorder{
		redirects: map[string]string{p + "in": p + "target", p + "out": "https://n.example.org/elsewhere", p + "far": "https://registry.npmjs.org/x"},
		status:    map[string]int{p + "denied": 401},
	}
	c := recording(rec)
	c.AllowProxyAuth(p, basicA)
	if _, err := c.Get(p+"in", ""); err != nil {
		t.Fatal(err)
	}
	rec.sent(t, p+"target", "Basic "+basicA)
	for _, u := range []string{p + "out", p + "far", p + "denied"} {
		_, err := c.Get(u, "")
		if err == nil {
			t.Errorf("%s: accepted", u)
			continue
		}
		if strings.Contains(err.Error(), basicA) {
			t.Errorf("%s: credentials in the refusal: %v", u, err)
		}
	}
	rec.mu.Lock()
	defer rec.mu.Unlock()
	for _, u := range []string{"https://n.example.org/elsewhere", "https://registry.npmjs.org/x"} {
		if _, ok := rec.auth[u]; ok {
			t.Errorf("%s requested after a redirect outside the prefix", u)
		}
	}
}

// Without the proxy branch (a registry URL fetched directly), no header is ever set, even after a redirect.
func TestAuthNoneOutsideProxies(t *testing.T) {
	rec := &recorder{redirects: map[string]string{"https://registry.npmjs.org/a": "https://registry.npmjs.org/b"}}
	c := recording(rec)
	c.AllowProxyAuth("https://n.example.org/repository/npm/", basicA)
	if _, err := c.Get("https://registry.npmjs.org/a", ""); err != nil {
		t.Fatal(err)
	}
	rec.sent(t, "https://registry.npmjs.org/a", "")
	rec.sent(t, "https://registry.npmjs.org/b", "")
}

// Additif of 08/12/2026: after a 401 or a 403 under a prefix with credentials, the client sends nothing more under a prefix with
// credentials (a wrong password on a real account); the other requests go on.
func TestAuthStopsAfterDenial(t *testing.T) {
	p := "https://n.example.org/repository/npm/"
	for _, code := range []int{401, 403} {
		rec := &recorder{status: map[string]int{p + "a": code}}
		c := recording(rec)
		c.AllowProxyAuth(p, basicA)
		c.AllowProxyAuth("https://n.example.org/repository/pypi/", basicB)
		c.AllowProxy("https://n.example.org/repository/rubygems/")
		if _, err := c.Get(p+"a", ""); err == nil {
			t.Fatalf("%d: accepted", code)
		}
		for _, u := range []string{p + "b", "https://n.example.org/repository/pypi/x"} {
			_, err := c.Get(u, "")
			if err == nil || !strings.Contains(err.Error(), fmt.Sprint(code)) || !strings.Contains(err.Error(), p+"a") ||
				strings.Contains(err.Error(), basicA) || strings.Contains(err.Error(), "refused the credentials") {
				t.Errorf("%d: %s: %v", code, u, err)
			}
			rec.mu.Lock()
			_, sent := rec.auth[u]
			rec.mu.Unlock()
			if sent {
				t.Errorf("%d: %s sent after the denial", code, u)
			}
		}
		for _, u := range []string{"https://n.example.org/repository/rubygems/x", "https://registry.npmjs.org/x"} {
			if _, err := c.Get(u, ""); err != nil {
				t.Errorf("%d: %s: %v", code, u, err)
			}
		}
	}
	// a 404 under the prefix stops nothing
	rec := &recorder{status: map[string]int{p + "a": 404}}
	c := recording(rec)
	c.AllowProxyAuth(p, basicA)
	c.Get(p+"a", "")
	if _, err := c.Get(p+"b", ""); err != nil {
		t.Errorf("after a 404: %v", err)
	}
}
