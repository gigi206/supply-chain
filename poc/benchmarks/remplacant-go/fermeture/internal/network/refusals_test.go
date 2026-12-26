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
