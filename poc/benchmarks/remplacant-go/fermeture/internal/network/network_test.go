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
	p := Proxied{Downloader: c, Bases: map[string]string{"registry.npmjs.org": "https://127.0.0.1:8443/repository/npm-proxy"}}
	if tg, ok := p.Target("https://registry.npmjs.org/@s/x/-/x-1.tgz"); !ok || tg != "https://127.0.0.1:8443/repository/npm-proxy/@s/x/-/x-1.tgz" {
		t.Errorf("target: %s %v", tg, ok)
	}
	if _, ok := p.Target("https://rubygems.org/downloads/x.gem"); ok {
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
	p := Proxied{Downloader: c, Bases: map[string]string{"registry.npmjs.org": "https://127.0.0.1:8443/repository/npm-proxy/"}}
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
