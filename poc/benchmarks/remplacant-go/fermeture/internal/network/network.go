// Package network downloads over https only, from reviewed hosts (the oracle's list and the settings read),
// redirects included. Port of the download and URL-check functions of fermer.py.
package network

import (
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"sort"
	"sync"
	"time"

	"closure/internal/common"
	"closure/internal/pyrepr"
)

// Reviewed hosts (the reviewed-host table of fermer.py).
var Hosts = []string{"proxy.golang.org", "storage.googleapis.com", "registry.npmjs.org", "registry.yarnpkg.com", "npm.jsr.io", "pypi.org",
	"files.pythonhosted.org", "static.crates.io", "rubygems.org", "repo.maven.apache.org", "repo1.maven.org",
	"maven-central.storage-download.googleapis.com", "github.com", "codeload.github.com", "objects.githubusercontent.com",
	"release-assets.githubusercontent.com", "api.github.com", "center2.conan.io", "gitlab.com", "api.nuget.org"}

// Maximum size of a received file.
const Size = 1 << 30

// Downloader is what the closure needs from the network; tests provide a fake one.
type Downloader interface {
	Get(u, accept string) ([]byte, error)
	Allowed(u string) bool
	Check(u string) error
}

// Client is the real downloader.
type Client struct {
	hosts    map[string]bool
	prefixes []string          // registry proxies (proxy.go)
	auth     map[string]string // proxy prefix -> base64 of "login:password" (AllowProxyAuth)
	mu       sync.Mutex
	denied   string // the first URL a proxy answered 401 or 403 with credentials in this run, and the code ("": none)
	http     *http.Client
}

// New returns a client limited to the reviewed hosts and those of the settings.
func New(extraHosts []string) *Client {
	h := map[string]bool{}
	for _, x := range append(append([]string(nil), Hosts...), extraHosts...) {
		h[x] = true
	}
	c := &Client{hosts: h}
	t := &http.Transport{Proxy: http.ProxyFromEnvironment, DisableCompression: true, ForceAttemptHTTP2: true,
		DialContext: (&net.Dialer{Timeout: 60 * time.Second}).DialContext, TLSHandshakeTimeout: 60 * time.Second,
		ResponseHeaderTimeout: 60 * time.Second, MaxIdleConnsPerHost: 8}
	c.http = &http.Client{Transport: t, CheckRedirect: func(r *http.Request, via []*http.Request) error {
		if len(via) >= 10 {
			return errors.New("too many redirects")
		}
		// the header of the proxy's credentials is set again for each request rather than left to net/http's copy (client.go:
		// copyHeaders before checkRedirect). net/http keeps it on the same host, and the prefixes nested with p have p's
		// credentials (AllowProxyAuth), so the result is the same today: a defence, not seen by the tests (mutation checked)
		r.Header.Del("Authorization")
		// a redirect from a registry proxy stays under that proxy's prefix: no other host, no fallback to the registry
		if p := c.underProxy(via[0].URL.String()); p != "" {
			if c.underProxy(r.URL.String()) != p {
				return errNotListed
			}
			if b := c.authFor(r.URL.String()); b != "" {
				r.Header.Set("Authorization", "Basic "+b)
			}
			return nil
		}
		if err := c.Check(r.URL.String()); err != nil {
			return errNotListed
		}
		return nil
	}}
	return c
}

var errNotListed = errors.New("not listed")

// SortedHosts returns the accepted hosts (for the log).
func (c *Client) SortedHosts() []string {
	r := make([]string, 0, len(c.hosts))
	for h := range c.hosts {
		r = append(r, h)
	}
	sort.Strings(r)
	return r
}

// Check mirrors the oracle URL check (fermer.py): https, no user, port 443 or none, reviewed host.
func (c *Client) Check(u string) error {
	a := common.URLSplit(u)
	p := a.Port()
	if a.Scheme != "https" || a.AUser() || (p != -1 && p != 443) || !c.hosts[a.Host()] {
		return common.Refuse("URL outside the reviewed list: %s", pyrepr.Truncated(u, 160))
	}
	return nil
}

// Allowed tells whether u would pass the check.
func (c *Client) Allowed(u string) bool { return c.Check(u) == nil }

// Get downloads u. Three attempts on transport error, 5xx or 429; any other HTTP code is refused at once,
// with its code. A redirect outside the list is refused under the requested address.
func (c *Client) Get(u, accept string) ([]byte, error) {
	// a URL under a proxy's prefix is only reached as the target of a registry URL rewritten by Proxied, which checked the
	// registry URL first; Check itself never accepts it (a URL the sources give under that prefix is refused)
	basic := ""
	if c.underProxy(u) == "" {
		if err := c.Check(u); err != nil {
			return nil, err
		}
	} else {
		basic = c.authFor(u)
	}
	short := pyrepr.Truncated(u, 160)
	// after a 401 or a 403 to credentials, nothing more is sent with credentials (chapter « mandataires », additif of
	// 08/12/2026: a wrong password on a real account); the requests without credentials go on
	if basic != "" {
		c.mu.Lock()
		d := c.denied
		c.mu.Unlock()
		if d != "" {
			return nil, common.Refuse("%s: not sent with the proxy credentials, after %s", short, d)
		}
	}
	var last error
	for attempt := 0; attempt < 3; attempt++ {
		req, err := http.NewRequest("GET", u, nil)
		if err != nil {
			return nil, common.Refuse("%s: %v", short, err)
		}
		req.Header.Set("User-Agent", "closure")
		if basic != "" {
			req.Header.Set("Authorization", "Basic "+basic)
		}
		if accept != "" {
			req.Header.Set("Accept", accept)
		}
		resp, err := c.http.Do(req)
		if err != nil {
			var ue *url.Error
			if errors.As(err, &ue) && errors.Is(ue.Err, errNotListed) {
				return nil, common.Refuse("redirect outside the reviewed list from %s", short)
			}
			last = common.Refuse("%s: %v", short, err)
			continue
		}
		if resp.StatusCode >= 300 {
			resp.Body.Close()
			r := common.Refuse("%s: %d", short, resp.StatusCode)
			r.Code = resp.StatusCode
			if basic != "" && (resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden) {
				c.mu.Lock()
				if c.denied == "" {
					c.denied = fmt.Sprintf("%s: %d", short, resp.StatusCode) // a wrong password, or one artifact refused by a policy
				}
				c.mu.Unlock()
			}
			if resp.StatusCode < 500 && resp.StatusCode != 429 {
				return nil, r
			}
			last = r
			continue
		}
		b, err := io.ReadAll(io.LimitReader(resp.Body, Size+1))
		resp.Body.Close()
		if err != nil {
			last = common.Refuse("%s: %v", short, err)
			continue
		}
		if len(b) > Size {
			return nil, common.Refuse("%s: too large", short)
		}
		return b, nil
	}
	if last == nil {
		last = fmt.Errorf("%s: failed", short)
	}
	return nil, last
}
