package network

import (
	"errors"
	"net"
	"net/url"
	"strconv"
	"strings"

	"closure/internal/common"
)

// Registry proxy (Hermeto's HERMETO_<TYPE>__PROXY_URL: an Artifactory or Nexus "proxy repository", owner's decision of
// 04/12/2026 "Les honorer"): a request for a registry host is sent to the proxy URL plus the request path, and nowhere else.
// The recorded URLs stay the registry's (closure.json, purls); every file is checked against the lockfile as without the
// proxy; there is no fallback to the registry. The proxy's exact origin and path prefix are accepted, never its whole host.

// NormalizeProxy checks a proxy URL and returns it as Hermeto prints it (pydantic HttpUrl): https only (Hermeto also accepts
// http), no credentials (refused by Hermeto as well), no query or fragment, lower-case host, port 443 dropped, "/" for an
// empty path; a path is kept as given (Hermeto adds the final "/" only when building a request).
func NormalizeProxy(raw string) (string, error) {
	u, err := url.Parse(raw)
	if err != nil {
		return "", errors.New("unreadable URL")
	}
	if u.Scheme != "https" {
		return "", errors.New("https only")
	}
	if u.User != nil {
		return "", errors.New("credentials in the URL are refused")
	}
	if u.Opaque != "" || u.RawQuery != "" || u.ForceQuery || u.Fragment != "" || strings.ContainsAny(raw, "?#") {
		return "", errors.New("query or fragment refused")
	}
	host := strings.ToLower(u.Hostname())
	if host == "" {
		return "", errors.New("no host")
	}
	port := u.Port()
	if port != "" {
		n, err := strconv.Atoi(port)
		if err != nil || n < 1 || n > 65535 {
			return "", errors.New("bad port")
		}
		if n == 443 {
			port = ""
		}
	}
	p := u.EscapedPath()
	if p == "" {
		p = "/"
	}
	if badSegments(p) {
		return "", errors.New("\".\" or \"..\" in the path")
	}
	hp := host
	if strings.Contains(host, ":") {
		hp = "[" + host + "]"
	}
	if port != "" {
		hp = net.JoinHostPort(host, port)
	}
	return "https://" + hp + p, nil
}

// ProxyBase is the prefix of every request sent to the proxy (patch_url_to_point_to_proxy: the URL with a final "/").
func ProxyBase(p string) string {
	if strings.HasSuffix(p, "/") {
		return p
	}
	return p + "/"
}

// badSegments: a "." or ".." segment, raw or percent-encoded, or an encoded "/" (the server would read another path).
func badSegments(p string) bool {
	if strings.Contains(strings.ToLower(p), "%2f") || strings.Contains(p, "\\") {
		return true
	}
	d, err := url.PathUnescape(p)
	if err != nil {
		return true
	}
	for _, s := range strings.Split(d, "/") {
		if s == "." || s == ".." {
			return true
		}
	}
	return false
}

// AllowProxy accepts the URLs under one proxy prefix (ProxyBase form) as targets of Get, never through Check.
func (c *Client) AllowProxy(base string) { c.prefixes = append(c.prefixes, base) }

// underProxy returns the proxy prefix a URL lies under, or "".
func (c *Client) underProxy(u string) string {
	for _, p := range c.prefixes {
		if !strings.HasPrefix(u, p) {
			continue
		}
		x, err := url.Parse(u)
		if err != nil || x.User != nil || x.Fragment != "" || badSegments(x.EscapedPath()) {
			return ""
		}
		return p
	}
	return ""
}

// Proxied sends the requests for the registry hosts of Bases (host -> proxy URL, NormalizeProxy form) to the proxy.
type Proxied struct {
	Downloader
	Bases map[string]string
}

// Target returns the proxy URL for a registry URL, and whether it is proxied.
func (p Proxied) Target(u string) (string, bool) {
	a := common.URLSplit(u)
	b, ok := p.Bases[a.Host()]
	if !ok || a.Scheme != "https" || a.AUser() || (a.Port() != -1 && a.Port() != 443) || a.Fragment != "" {
		return u, false
	}
	t := ProxyBase(b) + strings.TrimPrefix(a.Path, "/")
	if a.Query != "" {
		t += "?" + a.Query
	}
	return t, true
}

// Get checks the registry URL against the reviewed list, then fetches it from the proxy when its host is proxied.
func (p Proxied) Get(u, accept string) ([]byte, error) {
	if err := p.Check(u); err != nil {
		return nil, err
	}
	if t, ok := p.Target(u); ok {
		return p.Downloader.Get(t, accept)
	}
	return p.Downloader.Get(u, accept)
}
