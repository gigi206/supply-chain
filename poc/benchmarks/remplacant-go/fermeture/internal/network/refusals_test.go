package network

import (
	"fmt"
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »).

// A chain of redirects on a reviewed host: followed up to nine, refused at ten (net/http has no limit of its own once
// CheckRedirect is set). The chains end, so that nothing loops without the refusal.
func TestTooManyRedirects(t *testing.T) {
	const host = "https://registry.npmjs.org/"
	chain := func(n int) *recorder {
		r := &recorder{redirects: map[string]string{}}
		for i := 0; i < n; i++ {
			r.redirects[fmt.Sprintf("%s%d", host, i)] = fmt.Sprintf("%s%d", host, i+1)
		}
		return r
	}
	if b, err := recording(chain(9)).Get(host+"0", ""); err != nil || string(b) != "ok "+host+"9" {
		t.Fatalf("nine redirects: %q %v", b, err)
	}
	rec := chain(10)
	if b, err := recording(rec).Get(host+"0", ""); err == nil || !strings.Contains(err.Error(), "too many redirects") {
		t.Errorf("ten redirects: too many redirects expected, got %q %v", b, err)
	}
	if _, ok := rec.auth[host+"10"]; ok {
		t.Error("the tenth redirect was followed")
	}
}

// A file link of a proxied pip index that is not a URL is refused, not dropped.
func TestPipLinkUnreadable(t *testing.T) {
	p := &Proxied{Downloader: New(nil), Rules: map[string]Rule{"pypi.org": {Base: "https://n.example.org/repository/pypi/simple/", Kind: "pip"}}}
	const index = "https://pypi.org/simple/idna/"
	if _, err := p.Resolve(index, "../../packages/idna.whl"); err != nil {
		t.Fatal(err)
	}
	for _, h := range []string{"../../packages/%zz.whl", "https://[::1/x.whl"} {
		if u, err := p.Resolve(index, h); err == nil || !strings.Contains(err.Error(), "unreadable file link") {
			t.Errorf("%s: unreadable file link expected, got %q %v", h, u, err)
		}
	}
}

// Refusals reached without effect until then (cadrage-mutations.md, « Les 39 refus atteints sans effet »).

// The dl of a cargo proxy's config.json is given to the real cargo: under another host, or with credentials, a query or a fragment, it
// would pass for the proxy's own address.
func TestCargoDLOffTheProxy(t *testing.T) {
	const base, dl = "https://n.example.org/repository/cargo-proxy/", "n.example.org/repository/cargo-proxy/crates"
	if d, err := CheckCargoDL(base, "https://"+dl); err != nil || d != "https://"+dl {
		t.Fatalf("%q %v", d, err)
	}
	for _, s := range []string{"https://cdn.example.org/repository/cargo-proxy/crates", "https://u@" + dl, "https://" + dl + "?x=1", "https://" + dl + "#x", "ftp://" + dl} {
		if d, err := CheckCargoDL(base, s); err == nil || !strings.Contains(err.Error(), "is not on the proxy's origin") {
			t.Errorf("%s: refusal expected, got %q %v", s, d, err)
		}
	}
}

// A redirect outside the list is never followed; it is also refused at once: without the refusal, the request would be sent three times.
func TestRedirectOutsideTheListNotRetried(t *testing.T) {
	const u = "https://registry.npmjs.org/x"
	rec := &recorder{redirects: map[string]string{u: "https://example.org/x"}}
	if b, err := recording(rec).Get(u, ""); err == nil || !strings.Contains(err.Error(), "redirect outside the reviewed list") {
		t.Errorf("refusal expected, got %q %v", b, err)
	}
	if len(rec.order) != 1 {
		t.Errorf("one request expected, got %v", rec.order)
	}
}

// Refusals never reached until then (cadrage-mutations.md, « 79 refus jamais atteints essayables sans outil ni réseau »).

// Check reads an address as Python does, net/http as Go does: one that only the first takes is refused, and nothing is sent.
func TestAddressUnreadableByGoRefused(t *testing.T) {
	const u = "https://registry.npmjs.org/%zz"
	rec := &recorder{}
	c := recording(rec)
	if err := c.Check(u); err != nil {
		t.Fatal(err)
	}
	if b, err := c.Get(u, ""); err == nil || !strings.Contains(err.Error(), "invalid URL escape") {
		t.Errorf("refusal expected, got %q %v", b, err)
	}
	if len(rec.order) != 0 {
		t.Errorf("sent: %v", rec.order)
	}
}

func TestProxyAddressRefused(t *testing.T) {
	for raw, want := range map[string]string{"https://N.example.org:443/npm/": "https://n.example.org/npm/", "https://n.example.org:65535/npm": "https://n.example.org:65535/npm"} {
		if u, err := NormalizeProxy(raw); err != nil || u != want {
			t.Fatalf("%s: %q %v", raw, u, err)
		}
	}
	for raw, part := range map[string]string{"https:///npm/": "no host", "https://:8443/npm/": "no host", "https://n.example.org:65536/npm/": "bad port", "https://n.example.org:0/npm/": "bad port"} {
		if u, err := NormalizeProxy(raw); err == nil || err.Error() != part {
			t.Errorf("%s: %s expected, got %q %v", raw, part, u, err)
		}
	}
}

func TestCargoDLUnknownMarkerRefused(t *testing.T) {
	const dl = "https://n.example.org/cargo/{prefix}/{crate}/{version}"
	if u, err := crateURL(dl, "serde", "1.0.0"); err != nil || u != "https://n.example.org/cargo/se/rd/serde/1.0.0" {
		t.Fatalf("%q %v", u, err)
	}
	if u, err := crateURL(dl+"/{checksum}", "serde", "1.0.0"); err == nil || !strings.Contains(err.Error(), "unknown marker in dl") {
		t.Errorf("unknown marker expected, got %q %v", u, err)
	}
}
