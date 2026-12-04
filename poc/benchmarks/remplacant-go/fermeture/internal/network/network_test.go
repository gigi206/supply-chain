package network

import (
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestCheck(t *testing.T) {
	c := New([]string{"mirror.example.org"})
	for _, u := range []string{"https://registry.npmjs.org/x", "https://mirror.example.org/a", "https://proxy.golang.org:443/m"} {
		if err := c.Check(u); err != nil {
			t.Errorf("%s refused: %v", u, err)
		}
	}
	for _, u := range []string{"http://registry.npmjs.org/x", "https://u@registry.npmjs.org/x", "https://registry.npmjs.org:8443/x", "https://example.org/x", "file:///etc/passwd"} {
		if err := c.Check(u); err == nil {
			t.Errorf("%s accepted", u)
		}
	}
}

type falsy struct{ Downloader }

func (falsy) Get(u, accept string) ([]byte, error) { return []byte("network"), nil }

func TestCacheReadBeforeNetworkWithoutEscaping(t *testing.T) {
	d := t.TempDir()
	p := filepath.Join(d, "registry.npmjs.org", "x", "-", "x-1.tgz")
	os.MkdirAll(filepath.Dir(p), 0o755)
	os.WriteFile(p, []byte("cache"), 0o644)
	c := WithCache{Downloader: falsy{New(nil)}, Dir: d}
	if b, _ := c.Get("https://registry.npmjs.org/x/-/x-1.tgz", ""); string(b) != "cache" {
		t.Fatalf("cache not read: %s", b)
	}
	if b, _ := c.Get("https://registry.npmjs.org/x/../x/-/x-1.tgz", ""); string(b) != "network" {
		t.Fatalf("\"..\" served by the cache: %s", b)
	}
	if _, err := c.Get("https://example.org/x", ""); err == nil {
		t.Fatal("unlisted host served by the cache")
	}
}

func TestProxyPrefixOnly(t *testing.T) {
	c := New(nil)
	c.AllowProxy("https://127.0.0.1:8443/repository/npm-proxy/")
	for _, u := range []string{"https://127.0.0.1:8443/repository/npm-proxy/x/-/x-1.tgz", "https://127.0.0.1:8443/repository/npm-proxy/@s/x"} {
		if c.underProxy(u) == "" {
			t.Errorf("%s outside the prefix", u)
		}
	}
	for _, u := range []string{"https://127.0.0.1:8443/repository/other/x", "https://127.0.0.1:8443/repository/npm-proxy/../other/x",
		"https://127.0.0.1:8443/repository/npm-proxy/%2e%2e/other/x", "https://127.0.0.1:8443/repository/npm-proxy/a%2fb",
		"https://127.0.0.1/repository/npm-proxy/x", "http://127.0.0.1:8443/repository/npm-proxy/x"} {
		if c.underProxy(u) != "" {
			t.Errorf("%s under the prefix", u)
		}
		if _, err := c.Get(u, ""); err == nil || !strings.Contains(err.Error(), "outside the reviewed list") {
			t.Errorf("%s not refused by the list: %v", u, err)
		}
	}
	p := &Proxied{Downloader: c, Rules: map[string]Rule{"registry.npmjs.org": {Base: "https://127.0.0.1:8443/repository/npm-proxy/", Kind: "path"}}}
	if tg, ok, _ := p.Target("https://registry.npmjs.org/@s/x/-/x-1.tgz"); !ok || tg != "https://127.0.0.1:8443/repository/npm-proxy/@s/x/-/x-1.tgz" {
		t.Errorf("target: %s %v", tg, ok)
	}
	if _, ok, _ := p.Target("https://rubygems.org/downloads/x.gem"); ok {
		t.Error("host without a proxy rewritten")
	}
	if _, err := p.Get("https://example.org/x", ""); err == nil {
		t.Error("unlisted registry URL fetched")
	}
}

func TestProxyRedirectStaysUnderPrefix(t *testing.T) {
	srv := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/p/in":
			http.Redirect(w, r, "/p/target", http.StatusFound)
		case "/p/out":
			http.Redirect(w, r, "/elsewhere", http.StatusFound)
		default:
			w.Write([]byte("ok"))
		}
	}))
	defer srv.Close()
	c := New(nil)
	c.http.Transport.(*http.Transport).TLSClientConfig = srv.Client().Transport.(*http.Transport).TLSClientConfig
	c.AllowProxy(srv.URL + "/p/")
	if b, err := c.Get(srv.URL+"/p/in", ""); err != nil || string(b) != "ok" {
		t.Errorf("redirect under the prefix: %s %v", b, err)
	}
	if _, err := c.Get(srv.URL+"/p/out", ""); err == nil {
		t.Error("redirect outside the prefix followed")
	}
}

// A URL the sources give (a lockfile entry) under the proxy's prefix is not a registry URL: the proxy prefix is accepted only as
// the target of a rewritten registry URL.
func TestProxyPrefixNotAcceptedFromSources(t *testing.T) {
	c := New(nil)
	c.AllowProxy("https://127.0.0.1:8443/repository/npm-proxy/")
	p := &Proxied{Downloader: c, Rules: map[string]Rule{"registry.npmjs.org": {Base: "https://127.0.0.1:8443/repository/npm-proxy/", Kind: "path"}}}
	u := "https://127.0.0.1:8443/repository/npm-proxy/x/-/x-1.tgz"
	if err := p.Check(u); err == nil {
		t.Error("proxy URL from the sources accepted by Check")
	}
	if p.Allowed(u) {
		t.Error("proxy URL from the sources allowed")
	}
	if _, err := p.Get(u, ""); err == nil {
		t.Error("proxy URL from the sources fetched")
	}
}

// Phase 2 (cadrage-mandataire-2.md): pip index and file links, cargo's dl.
func TestProxyPipAndCargo(t *testing.T) {
	var dl string
	srv := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/repository/cargo-proxy/config.json":
			w.Write([]byte(`{"dl": "` + dl + `"}`))
		case "/repository/pypi-proxy/simple/idna/":
			w.Write([]byte(`{"files": []}`))
		default:
			w.Write([]byte("file " + r.URL.Path))
		}
	}))
	defer srv.Close()
	host := strings.TrimPrefix(srv.URL, "https://")
	mk := func() *Proxied {
		c := New(nil)
		c.http.Transport.(*http.Transport).TLSClientConfig = srv.Client().Transport.(*http.Transport).TLSClientConfig
		pip := Rule{Base: srv.URL + "/repository/pypi-proxy/simple/", Kind: "pip"}
		cargo := Rule{Base: srv.URL + "/repository/cargo-proxy/", Kind: "cargo"}
		for _, r := range []Rule{pip, cargo} {
			c.AllowProxy(r.FilesPrefix())
		}
		return &Proxied{Downloader: c, Rules: map[string]Rule{"pypi.org": pip, "static.crates.io": cargo}}
	}
	p := mk()
	if tg, ok, err := p.Target("https://pypi.org/simple/idna/"); !ok || err != nil || tg != srv.URL+"/repository/pypi-proxy/simple/idna/" {
		t.Errorf("pip index: %s %v %v", tg, ok, err)
	}
	if _, _, err := p.Target("https://pypi.org/pypi/idna/json"); err == nil {
		t.Error("pypi.org outside /simple/ accepted")
	}
	f, err := p.Resolve("https://pypi.org/simple/idna/", "../../packages/idna/3.10/idna-3.10-py3-none-any.whl#sha256=00")
	if err != nil || f != srv.URL+"/repository/pypi-proxy/packages/idna/3.10/idna-3.10-py3-none-any.whl" || !p.Admitted(f) {
		t.Errorf("pip link: %s %v", f, err)
	}
	if b, err := p.Get(f, ""); err != nil || !strings.Contains(string(b), "packages/idna") {
		t.Errorf("admitted file: %s %v", b, err)
	}
	for _, h := range []string{"../../../other/x.whl", "https://files.pythonhosted.org/packages/x.whl", "https://example.org/x.whl", "../../packages/%2e%2e/x.whl"} {
		if u, err := p.Resolve("https://pypi.org/simple/idna/", h); err == nil {
			t.Errorf("pip link %s admitted as %s", h, u)
		}
	}
	if _, err := p.Get(srv.URL+"/repository/pypi-proxy/packages/other/x.whl", ""); err == nil {
		t.Error("file link not given by the index fetched")
	}
	// cargo: dl without marker, dl in http on the same origin, markers, other origin, {sha256-checksum}
	for _, c := range []struct{ dl, want string }{
		{srv.URL + "/repository/cargo-proxy/crates", srv.URL + "/repository/cargo-proxy/crates/serde/1.0.0/download"},
		{"http://" + host + "/repository/cargo-proxy/crates", srv.URL + "/repository/cargo-proxy/crates/serde/1.0.0/download"},
		{srv.URL + "/repository/cargo-proxy/{prefix}/{crate}/{version}", srv.URL + "/repository/cargo-proxy/se/rd/serde/1.0.0"},
	} {
		dl = c.dl
		if tg, ok, err := mk().Target("https://static.crates.io/crates/serde/serde-1.0.0.crate"); !ok || err != nil || tg != c.want {
			t.Errorf("dl %s: %s %v %v", c.dl, tg, ok, err)
		}
	}
	for _, d := range []string{"https://cdn.example.org/crates", srv.URL + "/other/crates", srv.URL + "/repository/cargo-proxy/{crate}/{sha256-checksum}"} {
		dl = d
		if _, _, err := mk().Target("https://static.crates.io/crates/serde/serde-1.0.0.crate"); err == nil {
			t.Errorf("dl %s accepted", d)
		}
	}
	// an http dl on the proxy's origin is written in the log, never corrected silently
	dl = "http://" + host + "/repository/cargo-proxy/crates"
	px, noted := mk(), ""
	px.Note = func(f string, a ...any) { noted = f }
	if _, _, err := px.Target("https://static.crates.io/crates/serde/serde-1.0.0.crate"); err != nil || !strings.Contains(noted, "in http") {
		t.Errorf("http dl not noted: %q %v", noted, err)
	}
	dl = srv.URL + "/repository/cargo-proxy/crates"
	if _, _, err := mk().Target("https://static.crates.io/crates/serde/other-1.0.0.crate"); err == nil {
		t.Error("crate path of another name accepted")
	}
}

// An index read from CLOSURE_CACHE gives files.pythonhosted.org links: under a pip proxy they are refused, never fetched
// directly; without a proxy the link is kept as given.
func TestCachedIndexUnderPipProxy(t *testing.T) {
	p := &Proxied{Downloader: New(nil), Rules: map[string]Rule{"pypi.org": {Base: "https://n.example.org/repository/pypi-proxy/simple/", Kind: "pip"}}}
	var r IndexResolver = WithCache{Downloader: p, Dir: t.TempDir()}
	if u, err := r.Resolve("https://pypi.org/simple/idna/", "https://files.pythonhosted.org/packages/a/b/idna-3.10.whl"); err == nil {
		t.Errorf("cached direct link admitted: %s", u)
	}
	r = WithCache{Downloader: New(nil), Dir: t.TempDir()}
	if u, err := r.Resolve("https://pypi.org/simple/idna/", "https://files.pythonhosted.org/x.whl"); err != nil || u != "https://files.pythonhosted.org/x.whl" || r.Admitted(u) {
		t.Errorf("without a proxy: %s %v", u, err)
	}
}
