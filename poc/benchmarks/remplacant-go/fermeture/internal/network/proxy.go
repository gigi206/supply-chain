package network

import (
	"errors"
	"net"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"sync"

	"closure/internal/common"
	"closure/internal/pyrepr"
	"closure/internal/value"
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

// AllowProxy accepts the URLs under one proxy prefix (ProxyBase form) as targets of Get, never through Check; the requests
// under it carry no credentials.
func (c *Client) AllowProxy(base string) error { return c.AllowProxyAuth(base, "") }

// AllowProxyAuth accepts the URLs under one proxy prefix, as AllowProxy; the requests under it carry the header
// "Authorization: Basic <basic>" when basic is not empty (chapter « mandataires »: the base64 of "login:password"). Two prefixes,
// equal or nested, with different credentials (none counts as different) are refused: the credentials of a request would
// otherwise depend on which prefix is found. The credentials never appear in a refusal.
func (c *Client) AllowProxyAuth(base, basic string) error {
	for _, p := range c.prefixes {
		if (strings.HasPrefix(base, p) || strings.HasPrefix(p, base)) && c.auth[p] != basic {
			return common.Refuse("registry proxies %s and %s: nested prefixes with different credentials", p, base)
		}
	}
	c.prefixes = append(c.prefixes, base)
	if basic != "" {
		if c.auth == nil {
			c.auth = map[string]string{}
		}
		c.auth[base] = basic
	}
	return nil
}

// authFor returns the credentials of the longest prefix with credentials a URL lies under, or "". It is a search of its own:
// underProxy, which CheckRedirect uses, keeps the first prefix found.
func (c *Client) authFor(u string) string {
	best, basic := "", ""
	for p, b := range c.auth {
		if strings.HasPrefix(u, p) && len(p) > len(best) {
			best, basic = p, b
		}
	}
	return basic
}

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

// Rule is how one registry host is reached through its proxy.
type Rule struct {
	Base string // the proxy's request prefix (ProxyBase form)
	Kind string // "path": proxy + the registry path (npm, pnpm, yarn, bundler, gomod); "pip": the index /simple/<rest> as proxy +
	// <rest>, other paths refused; "cargo": crate files /crates/<n>/<n>-<v>.crate through the dl of the proxy's config.json
}

// FilesPrefix: where a pip proxy's index may send for files (measured on Nexus 3.94.0: relative links to
// <repository>/packages/…): the proxy path without its final "simple/", or the proxy path itself.
func (r Rule) FilesPrefix() string {
	if r.Kind == "pip" && strings.HasSuffix(r.Base, "/simple/") {
		return strings.TrimSuffix(r.Base, "simple/")
	}
	return r.Base
}

// Proxied sends the requests for the registry hosts of Rules to their proxy.
type Proxied struct {
	Downloader
	Rules    map[string]Rule
	Note     func(format string, a ...any) // the run's log (nil: nothing written)
	mu       sync.Mutex
	admitted map[string]bool   // file URLs given by a proxied pip index
	dl       map[string]string // cargo: proxy base -> checked dl of its config.json
}

var reCrate = regexp.MustCompile(`^/crates/([A-Za-z0-9_-]+)/([A-Za-z0-9_-]+)-([0-9][A-Za-z0-9.+-]*)\.crate$`)

// Target returns the proxy URL for a registry URL, and whether it is proxied; an URL of a proxied host the rule cannot map is
// refused (never fetched directly).
func (p *Proxied) Target(u string) (string, bool, error) {
	a := common.URLSplit(u)
	r, ok := p.Rules[a.Host()]
	if !ok || a.Scheme != "https" || a.AUser() || (a.Port() != -1 && a.Port() != 443) || a.Fragment != "" {
		return u, false, nil
	}
	rest := strings.TrimPrefix(a.Path, "/")
	switch r.Kind {
	case "pip":
		if !strings.HasPrefix(a.Path, "/simple/") {
			return "", false, common.Refuse("%s: not served through the pip registry proxy", pyrepr.Truncated(u, 160))
		}
		rest = strings.TrimPrefix(a.Path, "/simple/")
	case "cargo":
		m := reCrate.FindStringSubmatch(a.Path)
		if m == nil || m[1] != m[2] || a.Query != "" {
			return "", false, common.Refuse("%s: not served through the cargo registry proxy", pyrepr.Truncated(u, 160))
		}
		dl, err := p.cargoDL(r.Base)
		if err != nil {
			return "", false, err
		}
		t, err := crateURL(dl, m[1], m[3])
		return t, err == nil, err
	}
	t := r.Base + rest
	if a.Query != "" {
		t += "?" + a.Query
	}
	return t, true, nil
}

// cargoDL reads, once and at the first crate, the dl of the proxy's config.json (cargo's sparse registry): it must be on the
// proxy's origin (host and port) and under its path; it is always reached in https on that origin. Measured on Nexus 3.94.0:
// behind a TLS terminator without X-Forwarded-Proto, dl is http on the same host and port.
func (p *Proxied) cargoDL(base string) (string, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if d, ok := p.dl[base]; ok {
		return d, nil
	}
	b, err := p.Downloader.Get(base+"config.json", "application/json")
	if err != nil {
		return "", err
	}
	v, err := common.ReadJSON(string(b))
	if err != nil {
		return "", common.Refuse("cargo registry proxy: config.json: %v", err)
	}
	o, ok := v.(*value.Object)
	s, ok2 := o.Get("dl").(string)
	if !ok || !ok2 {
		return "", common.Refuse("cargo registry proxy: config.json without dl")
	}
	d, err := CheckCargoDL(base, s)
	if err != nil {
		return "", err
	}
	if strings.HasPrefix(s, "http://") && p.Note != nil {
		p.Note("cargo registry proxy: config.json gives dl %s in http (a TLS terminator without X-Forwarded-Proto?); requests go in https to %s", s, d)
	}
	if p.dl == nil {
		p.dl = map[string]string{}
	}
	p.dl[base] = d
	return d, nil
}

// CheckCargoDL is the rule of the dl of a cargo proxy's config.json (validated on 04/12/2026): on the proxy's origin (host and
// port, https or http, as Nexus gives it behind a TLS terminator), under its path, without credentials, query or fragment. It
// returns the dl in https on that origin. Used by closure's client (cargoDL) and by the gate before the real cargo.
func CheckCargoDL(base, s string) (string, error) {
	x, err := url.Parse(s)
	bu, _ := url.Parse(base)
	if err != nil || (x.Scheme != "https" && x.Scheme != "http") || x.User != nil || x.RawQuery != "" || x.Fragment != "" ||
		x.Host != bu.Host || badSegments(x.EscapedPath()) {
		return "", common.Refuse("cargo registry proxy: dl %s is not on the proxy's origin", pyrepr.Str(s))
	}
	d := "https://" + bu.Host + x.Path // markers ({crate}…) kept; the escaped path passed badSegments
	if !strings.HasPrefix(ProxyBase(d), base) && ProxyBase(d) != base {
		return "", common.Refuse("cargo registry proxy: dl %s is outside the proxy's path", pyrepr.Str(s))
	}
	return d, nil
}

// crateURL applies cargo's dl template (markers {crate} {version} {prefix} {lowerprefix}; none: dl/<n>/<v>/download).
func crateURL(dl, name, ver string) (string, error) {
	if strings.Contains(dl, "{sha256-checksum}") {
		return "", common.Refuse("cargo registry proxy: dl with {sha256-checksum} is not served by closure")
	}
	if !strings.Contains(dl, "{") {
		return strings.TrimSuffix(dl, "/") + "/" + name + "/" + ver + "/download", nil
	}
	prefix := name
	switch len(name) {
	case 1:
		prefix = "1"
	case 2:
		prefix = "2"
	case 3:
		prefix = "3/" + name[:1]
	default:
		prefix = name[:2] + "/" + name[2:4]
	}
	r := strings.NewReplacer("{crate}", name, "{version}", ver, "{prefix}", prefix, "{lowerprefix}", strings.ToLower(prefix)).Replace(dl)
	if strings.Contains(r, "{") {
		return "", common.Refuse("cargo registry proxy: unknown marker in dl %s", pyrepr.Str(dl))
	}
	return r, nil
}

// Resolve turns a file link of a pip index into an absolute URL. Under a pip proxy, the link is resolved against the index URL
// actually requested and admitted only on the proxy's origin, under its files prefix; it is then the only kind of URL under
// that prefix Get accepts. Without a proxy for the index, the link is returned as given (PyPI gives absolute URLs).
func (p *Proxied) Resolve(indexURL, href string) (string, error) {
	t, ok, err := p.Target(indexURL)
	if err != nil || !ok {
		return href, err
	}
	r := p.Rules[common.URLSplit(indexURL).Host()]
	b, err1 := url.Parse(t)
	h, err2 := url.Parse(href)
	if err1 != nil || err2 != nil {
		return "", common.Refuse("pip registry proxy: unreadable file link %s", pyrepr.Str(href))
	}
	abs := b.ResolveReference(h)
	abs.Fragment = ""
	s := abs.String()
	if abs.Scheme != "https" || abs.User != nil || abs.RawQuery != "" || badSegments(abs.EscapedPath()) || !strings.HasPrefix(s, r.FilesPrefix()) {
		return "", common.Refuse("pip registry proxy: file link %s outside %s", pyrepr.Str(s), r.FilesPrefix())
	}
	p.mu.Lock()
	if p.admitted == nil {
		p.admitted = map[string]bool{}
	}
	p.admitted[s] = true
	p.mu.Unlock()
	return s, nil
}

// Admitted tells whether a URL is a file link admitted by Resolve.
func (p *Proxied) Admitted(u string) bool {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.admitted[u]
}

// Check: a registry URL in the reviewed list, or a file link admitted by Resolve.
func (p *Proxied) Check(u string) error {
	if p.Admitted(u) {
		return nil
	}
	return p.Downloader.Check(u)
}

// Allowed follows Check.
func (p *Proxied) Allowed(u string) bool { return p.Check(u) == nil }

// Get checks the registry URL against the reviewed list, then fetches it from the proxy when its host is proxied; an admitted
// file link is fetched as is (under the proxy's files prefix).
func (p *Proxied) Get(u, accept string) ([]byte, error) {
	if err := p.Check(u); err != nil {
		return nil, err
	}
	if p.Admitted(u) {
		return p.Downloader.Get(u, accept)
	}
	t, ok, err := p.Target(u)
	if err != nil {
		return nil, err
	}
	if ok {
		return p.Downloader.Get(t, accept)
	}
	return p.Downloader.Get(u, accept)
}

// IndexResolver is implemented by the downloaders that may resolve a pip index's file links (Proxied, and WithCache over it).
type IndexResolver interface {
	Resolve(indexURL, href string) (string, error)
	Admitted(u string) bool
}
