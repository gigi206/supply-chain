package hermeto

import (
	"path/filepath"
	"sort"
	"strings"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/network"
)

// Registry proxy (cadrage-mandataire.md, phase 1; cadrage-mandataire-2.md, phase 2): the proxy of a requested type takes over
// that type's registry hosts (network.Proxied). konflux-build-cli sets the variables of all seven types whatever the request:
// the proxy of a type that is not requested is ignored, as in Hermeto.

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

// proxyPlan returns the proxy of each registry host of the request. Two requested types sharing a host must agree (same
// proxy, or none for both): otherwise the request is refused.
func proxyPlan(req *Request, source string, proxies map[string]string, log logFunc) (map[string]Proxy, error) {
	byHost := map[string]Proxy{}
	owner := map[string]string{} // host -> type that set it first
	done := map[string]bool{}
	for _, p := range req.Packages {
		typ := p.Type
		key := typ
		yarn1 := typ == "yarn" && !isBerry(filepath.Join(source, p.Path))
		if yarn1 {
			key = "yarn 1"
		}
		for _, u := range registryUses[typ] {
			px, ok, err := proxyFor(u.via, proxies[u.via])
			if err != nil {
				return nil, err
			}
			if yarn1 {
				if ok && !done[key] {
					log("INFO", "yarn 1 (%s): registry proxy not used, as in Hermeto", p.Path)
				}
				ok = false
			}
			px.Kind = u.kind
			if ok && !done[key+" "+u.via] {
				log("INFO", "registry proxy for %s (%s): %s", key, u.via, px)
			}
			done[key], done[key+" "+u.via] = true, true
			cur, set := byHost[u.host]
			if o, seen := owner[u.host]; seen {
				if set != ok || (ok && (cur.Base != px.Base || cur.Kind != px.Kind)) {
					return nil, fail(codeUnsupported, "%s: %s and %s share it with different registry proxies", u.host, o, key)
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

// rules turns the plan into the transport's rules.
func rules(byHost map[string]Proxy) map[string]network.Rule {
	r := map[string]network.Rule{}
	for h, p := range byHost {
		r[h] = network.Rule{Base: p.Base, Kind: p.Kind}
	}
	return r
}

// markProxied sets Hermeto's proxy mark on the components fetched through a proxy: the registry host of the component's URL
// or of a file written for its purl, or a pip file under a proxy's files prefix. A pip component whose file came from the proxy
// gets no URL (SPDX downloadLocation NOASSERTION, as Hermeto writes it everywhere): bom.json carries the proxy in the mark
// only. It returns the number of components marked and of pip files fetched directly (direct URL requirements, as Hermeto).
func markProxied(r *closure.Result, byHost map[string]Proxy) (int, int) {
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
