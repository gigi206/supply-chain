// Package regproxy holds the registry proxies of Hermeto's types and their credentials, shared by the Hermeto façade
// (internal/hermeto) and closure fetch (chapter « mandataires », cadrage-mandataires-identifiants.md): the reading of
// Hermeto's variables and file sections, the plan (the proxy of each registry host), the transport's rules, the proxy marks of
// the SBOM and the credentials. Only the reading of the settings differs between the façade and closure fetch.
package regproxy

import (
	"fmt"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// Registry proxy (cadrage-mandataire.md, phase 1; cadrage-mandataire-2.md, phase 2): the proxy of a requested type takes over
// that type's registry hosts (network.Proxied). konflux-build-cli sets the variables of all seven types whatever the request:
// the proxy of a type that is not requested is ignored, as in Hermeto.

// Kind is the kind of a refusal; the façade maps it to Hermeto's exit codes.
type Kind int

const (
	Invalid     Kind = iota + 1 // Hermeto's code 4
	Unsupported                 // Hermeto's code 8
)

// Error is a refusal of the proxies or of their credentials.
type Error struct {
	Kind Kind
	Msg  string
}

func (e *Error) Error() string { return e.Msg }

func fail(k Kind, format string, a ...any) *Error { return &Error{k, fmt.Sprintf(format, a...)} }

// Log writes one log line: level, then a format and its arguments.
type Log func(level, format string, a ...any)

// use is one registry host of a type, reached through the proxy of a type (often itself) with a rule kind.
type use struct {
	host, via, kind string
}

// registryUses: the registry hosts a type fetches from (closure's URLs: sources.go, lockfiles, before.go), for the types it
// proxies. pip's sdists with Rust code bring crates: they go through the cargo proxy, as in Hermeto (fetch_cargo_source).
var registryUses = map[string][]use{
	"npm":     {{"registry.npmjs.org", "npm", "path"}, {"registry.yarnpkg.com", "npm", "path"}},
	"pnpm":    {{"registry.npmjs.org", "pnpm", "path"}, {"registry.yarnpkg.com", "pnpm", "path"}},
	"yarn":    {{"registry.npmjs.org", "yarn", "path"}, {"registry.yarnpkg.com", "yarn", "path"}}, // yarn 2+; yarn 1: none (Hermeto)
	"bundler": {{"rubygems.org", "bundler", "path"}},
	"gomod":   {{"proxy.golang.org", "gomod", "path"}},
	"pip":     {{"pypi.org", "pip", "pip"}, {"static.crates.io", "cargo", "cargo"}},
	"cargo":   {{"static.crates.io", "cargo", "cargo"}},
}

// Proxy is one registry proxy, checked: Mark is the URL as Hermeto writes it in bom.json, Base the prefix of the requests,
// Kind the transport rule of a host reached through it (network.Rule).
// Via is the type whose proxy it is (and whose credentials go with it).
type Proxy struct {
	Mark, Base, Kind, Via string
}

func (p Proxy) String() string { return fmt.Sprintf("%s (requests under %s)", p.Mark, p.Base) }

// goCanonical: entries of a GOPROXY list that are not a proxy (Hermeto, gomod/main.py _get_proxy_for_module)
var goCanonical = map[string]bool{"direct": true, "https://proxy.golang.org": true}

// shown is how a proxy URL appears in a refusal, which goes to the log: quoted, and never when it holds "@" (credentials,
// whatever their characters: a masking by pattern was bypassed by "/", "@", ",", "|", measured on 08/12/2026).
func shown(raw string) string {
	if strings.Contains(raw, "@") {
		return `(URL not shown: it holds "@")`
	}
	return strconv.Quote(raw)
}

// For checks the proxy of one Hermeto type; ok is false when the type has none. Refusals never hold the URL's credentials.
func For(typ, raw string) (Proxy, bool, error) {
	if raw == "" {
		return Proxy{}, false, nil
	}
	mark := ""
	if typ == "gomod" {
		// a GOPROXY list: only canonical entries means no proxy; otherwise exactly one proxy URL, alone
		var l []string
		for _, p := range regexp.MustCompile(`[|,]`).Split(raw, -1) {
			if p = strings.TrimSpace(p); p != "" {
				l = append(l, p)
			}
		}
		custom := 0
		for _, p := range l {
			if !goCanonical[p] {
				custom++
			}
		}
		if custom == 0 {
			return Proxy{}, false, nil
		}
		if len(l) != 1 {
			return Proxy{}, false, fail(Unsupported, "gomod proxy %s: one proxy URL alone is supported (no list, no direct)", shown(raw))
		}
		raw, mark = l[0], l[0] // Hermeto marks the gomod entry as given
	}
	n, err := network.NormalizeProxy(raw)
	if err != nil {
		return Proxy{}, false, fail(Unsupported, "%s proxy %s: %v", typ, shown(raw), err)
	}
	if mark == "" {
		mark = n
	}
	if typ == "cargo" {
		mark = network.ProxyBase(n) // CargoSettings: the proxy URL always ends with "/"
	}
	return Proxy{Mark: mark, Base: network.ProxyBase(n)}, true, nil
}

// Plan returns the proxy of each registry host of the request. Two requested types sharing a host must agree (same
// proxy, or none for both): otherwise the request is refused.
func Plan(packages []lockfiles.Package, source string, proxies map[string]string, log Log) (map[string]Proxy, error) {
	byHost := map[string]Proxy{}
	owner := map[string]string{} // host -> type that set it first
	done := map[string]bool{}
	for _, p := range packages {
		typ := p.Type
		key := typ
		yarn1 := typ == "yarn" && !closure.IsBerry(filepath.Join(source, p.Path))
		if yarn1 {
			key = "yarn 1"
		}
		for _, u := range registryUses[typ] {
			px, ok, err := For(u.via, proxies[u.via])
			if err != nil {
				return nil, err
			}
			if yarn1 {
				if ok && !done[key] {
					log("INFO", "yarn 1 (%s): registry proxy not used, as in Hermeto", p.Path)
				}
				ok = false
			}
			px.Kind, px.Via = u.kind, u.via
			if ok && !done[key+" "+u.via] {
				log("INFO", "registry proxy for %s (%s): %s", key, u.via, px)
			}
			done[key], done[key+" "+u.via] = true, true
			cur, set := byHost[u.host]
			if o, seen := owner[u.host]; seen {
				if set != ok || (ok && (cur.Base != px.Base || cur.Kind != px.Kind)) {
					return nil, fail(Unsupported, "%s: %s and %s share it with different registry proxies", u.host, o, key)
				}
				continue
			}
			owner[u.host] = key
			if ok {
				byHost[u.host] = px
			}
		}
	}
	return byHost, nil
}

// Rules turns the plan into the transport's rules.
func Rules(byHost map[string]Proxy) map[string]network.Rule {
	r := map[string]network.Rule{}
	for h, p := range byHost {
		r[h] = network.Rule{Base: p.Base, Kind: p.Kind}
	}
	return r
}

// Wire gives the plan and the credentials (Credentials) to the options of closure.Fetch: the client admits the proxies'
// prefixes, with the header of their credentials, the downloads go through the transport's rules, yarn 2+ and npm take the
// proxy of their registry as their own registry and its credentials in their own settings file, go the gomod proxy and its
// credentials in its netrc. opts.Net must be client. yarn 2+'s conditional entries are fetched by the same downloader, without
// the read-only cache (owner's decisions of 07/12/2026), so opts.YarnNet is set here, before any cache is put in front of
// opts.Net. Two nested prefixes with other credentials are refused (network.Client.AllowProxyAuth).
func Wire(opts *closure.Options, client *network.Client, byHost map[string]Proxy, auth map[string]Auth, packages []lockfiles.Package,
	source string, log Log) error {
	if len(byHost) > 0 {
		rs := Rules(byHost)
		hosts := make([]string, 0, len(byHost))
		for h := range byHost {
			hosts = append(hosts, h)
		}
		sort.Strings(hosts) // the same refusal whatever the order of the map
		for _, h := range hosts {
			r, b := rs[h], auth[byHost[h].Via].Basic
			for _, p := range []string{r.FilesPrefix(), r.Base} { // the files prefix of a pip proxy contains its base
				if err := client.AllowProxyAuth(p, b); err != nil {
					return fail(Unsupported, "%v", err)
				}
			}
		}
		opts.Net = &network.Proxied{Downloader: client, Rules: rs, Note: func(f string, a ...any) { log("WARNING", f, a...) }}
	}
	opts.YarnNet = opts.Net
	berry, npm, pnpm := false, false, false
	for _, p := range packages {
		berry = berry || (p.Type == "yarn" && closure.IsBerry(filepath.Join(source, p.Path)))
		npm = npm || p.Type == "npm"
		pnpm = pnpm || p.Type == "pnpm"
	}
	// yarn 2+: yarn's registry is the proxy of the yarn type when one is given
	if px, ok := byHost["registry.yarnpkg.com"]; ok && berry {
		opts.YarnRegistry = px.Base
		opts.YarnAuth = auth[px.Via].Basic
	}
	// package-locks: npm's registry is the proxy of registry.npmjs.org when one is given
	if px, ok := byHost["registry.npmjs.org"]; ok && npm {
		opts.NpmRegistry = px.Base
		opts.NpmAuth = auth[px.Via].Basic
	}
	// pnpm-locks: pnpm's registry is the proxy of registry.npmjs.org when one is given; its store holds no address, so the mark
	// of Hermeto's bom.json is given explicitly (cadrage-pnpm-binaire.md, additif of 18:34)
	if px, ok := byHost["registry.npmjs.org"]; ok && pnpm {
		opts.PnpmRegistry, opts.PnpmAuth, opts.PnpmMark = px.Base, auth[px.Via].Basic, px.Mark
	}
	// cargo (a cargo package, not a pip sdist's crates): cargo's registry is the cargo proxy, with its credentials; the gate
	// reads config.json without them (a client of its own, which admits the prefix without credentials) and with them
	cargo := false
	for _, p := range packages {
		cargo = cargo || p.Type == "cargo"
	}
	if px, ok := byHost["static.crates.io"]; ok && cargo {
		base := px.Base
		anon := network.New(nil)
		if err := anon.AllowProxy(base); err != nil {
			return fail(Unsupported, "%v", err)
		}
		opts.CargoRegistry, opts.CargoAuth = base, auth[px.Via].Basic
		opts.CargoConfigJSON = func(withCreds bool) ([]byte, error) {
			if withCreds {
				return client.Get(base+"config.json", "application/json")
			}
			return anon.Get(base+"config.json", "application/json")
		}
	}
	// pip's wheels: the real pip downloads them (closure/pip.go), with the pip proxy's credentials in its own netrc file, for the
	// file links admitted under the proxy's files prefix only
	pip := false
	for _, p := range packages {
		pip = pip || p.Type == "pip"
	}
	if px, ok := byHost["pypi.org"]; ok && pip {
		opts.PipLogin, opts.PipPassword = auth[px.Via].Login, auth[px.Via].Password
	}
	// bundler: the real gem downloads (closure/gem.go), from the bundler proxy, with its credentials in gem's own gemrc
	if px, ok := byHost["rubygems.org"]; ok {
		opts.GemProxy = px.Base
		opts.GemLogin, opts.GemPassword = auth[px.Via].Login, auth[px.Via].Password
	}
	// gomod: go downloads, through the gomod registry proxy when one is given (one URL, no direct)
	if px, ok := byHost["proxy.golang.org"]; ok {
		opts.GoProxy = px.Base
		opts.GoLogin, opts.GoPassword = auth[px.Via].Login, auth[px.Via].Password
	}
	return nil
}

// Mark sets Hermeto's proxy mark on the components fetched through a proxy: the registry host of the component's URL
// or of a file written for its purl, or a pip file under a proxy's files prefix. A pip component whose file came from the proxy
// gets no URL (SPDX downloadLocation NOASSERTION, as Hermeto writes it everywhere): bom.json carries the proxy in the mark
// only. It returns the number of components marked and of pip files fetched directly (direct URL requirements, as Hermeto).
func Mark(r *closure.Result, byHost map[string]Proxy) (int, int) {
	if len(byHost) == 0 {
		return 0, 0
	}
	type prefix struct {
		files string
		p     Proxy
	}
	var prefixes []prefix
	pipProxied := false
	for _, p := range byHost {
		if p.Kind == "pip" {
			prefixes = append(prefixes, prefix{network.Rule{Base: p.Base, Kind: p.Kind}.FilesPrefix(), p})
			pipProxied = true
		}
	}
	proxyOf := func(u string) (Proxy, bool) {
		if !strings.HasPrefix(u, "https://") {
			return Proxy{}, false
		}
		for _, x := range prefixes {
			if strings.HasPrefix(u, x.files) {
				return x.p, true
			}
		}
		p, ok := byHost[common.URLSplit(u).Host()]
		return p, ok
	}
	byPurl := map[string]map[string]bool{}
	direct := 0
	add := func(purl, u string) {
		if p, ok := proxyOf(u); ok {
			if byPurl[purl] == nil {
				byPurl[purl] = map[string]bool{}
			}
			byPurl[purl][p.Mark] = true
		}
	}
	for purl, m := range r.Proxied { // entries fetched by a package manager under a proxy, whose files hold no address (pnpm)
		if byPurl[purl] == nil {
			byPurl[purl] = map[string]bool{}
		}
		byPurl[purl][m] = true
	}
	for _, f := range r.F.Files {
		for _, purl := range f.Purls {
			add(purl, f.URL)
		}
		if pipProxied && strings.HasPrefix(f.URL, "https://files.pythonhosted.org/") {
			direct++
		}
	}
	n := 0
	for _, c := range r.Model.Components {
		add(c.Purl, c.URL)
		for _, x := range prefixes {
			if strings.HasPrefix(c.URL, x.files) {
				c.URL = ""
			}
		}
		if m := byPurl[c.Purl]; len(m) > 0 {
			c.Proxy = nil
			for x := range m {
				c.Proxy = append(c.Proxy, x)
			}
			sort.Strings(c.Proxy)
			n++
		}
	}
	return n, direct
}
