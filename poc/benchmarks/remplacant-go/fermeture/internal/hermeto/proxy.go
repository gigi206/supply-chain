package hermeto

import (
	"path/filepath"
	"sort"
	"strings"

	"closure/internal/closure"
	"closure/internal/common"
)

// Registry proxy, phase 1 (cadrage-mandataire.md): the proxy of a requested type takes over that type's registry hosts
// (network.Proxied). konflux-build-cli sets the variables of all seven types whatever the request: the proxy of a type that is
// not requested is ignored, as in Hermeto.

// registryHosts: the registry hosts a type fetches from (closure's URLs: sources.go, lockfiles), for the types it proxies.
var registryHosts = map[string][]string{
	"npm":     {"registry.npmjs.org", "registry.yarnpkg.com"},
	"pnpm":    {"registry.npmjs.org", "registry.yarnpkg.com"},
	"yarn":    {"registry.npmjs.org", "registry.yarnpkg.com"}, // yarn 2+; yarn 1 takes no proxy (Hermeto)
	"bundler": {"rubygems.org"},
	"gomod":   {"proxy.golang.org"},
}

// notServed: Hermeto proxies them with their own protocols (pip: the proxy is the simple index; cargo: a sparse registry);
// closure does not serve them yet, so a request for them with a proxy is refused rather than fetched directly.
var notServed = map[string]bool{"pip": true, "cargo": true}

// proxyPlan returns the proxy of each registry host of the request. Two requested types sharing a host must agree (same
// proxy, or none for both): otherwise the request is refused.
func proxyPlan(req *Request, source string, proxies map[string]string, log logFunc) (map[string]Proxy, error) {
	byHost := map[string]Proxy{}
	owner := map[string]string{} // host -> type that set it first
	done := map[string]bool{}
	for _, p := range req.Packages {
		typ := p.Type
		px, ok, err := proxyFor(typ, proxies[typ])
		if err != nil {
			return nil, err
		}
		if ok && notServed[typ] {
			return nil, fail(codeUnsupported, "%s: the registry proxy %s is not served by closure yet; refused rather than fetched directly", typ, px.Mark)
		}
		hosts := registryHosts[typ]
		key := typ
		if typ == "yarn" && !isBerry(filepath.Join(source, p.Path)) {
			key = "yarn 1"
			if ok {
				log("INFO", "yarn 1 (%s): registry proxy not used, as in Hermeto", p.Path)
			}
			ok = false
		}
		if ok && !done[key] {
			log("INFO", "registry proxy for %s: %s", key, px)
		}
		done[key] = true
		for _, h := range hosts {
			cur, set := byHost[h]
			if o, seen := owner[h]; seen {
				if set != ok || (ok && cur.Base != px.Base) {
					return nil, fail(codeUnsupported, "%s: %s and %s share it with different registry proxies", h, o, key)
				}
				continue
			}
			owner[h] = key
			if ok {
				byHost[h] = px
			}
		}
	}
	return byHost, nil
}

// markProxied sets Hermeto's proxy mark on the components fetched from a proxied host: the host of the component's URL, or of
// a file written for its purl. It returns the number of components marked.
func markProxied(r *closure.Result, byHost map[string]Proxy) int {
	if len(byHost) == 0 {
		return 0
	}
	byPurl := map[string]map[string]bool{}
	add := func(purl, u string) {
		if p, ok := byHost[common.URLSplit(u).Host()]; ok && strings.HasPrefix(u, "https://") {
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
	}
	n := 0
	for _, c := range r.Model.Components {
		add(c.Purl, c.URL)
		if m := byPurl[c.Purl]; len(m) > 0 {
			c.Proxy = nil
			for x := range m {
				c.Proxy = append(c.Proxy, x)
			}
			sort.Strings(c.Proxy)
			n++
		}
	}
	return n
}
