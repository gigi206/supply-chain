package hermeto

import (
	"fmt"
	"os"
	"regexp"
	"sort"
	"strings"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/format/yamlstrict"
	"closure/internal/network"
	"closure/internal/value"
)

// Configuration (--config-file and HERMETO_* variables). Hermeto's own keys (hermeto/core/config.py) are accepted; those
// that change what is fetched are either honoured or refused, never ignored:
//   - <manager>.proxy_url and HERMETO_<MANAGER>__PROXY_URL: the registry proxy, honoured (owner's decision "Les honorer",
//     then "Oui, le mandataire", 04/12/2026; see proxyFor in fetch.go); the variable wins over the file, as in Hermeto;
//   - <manager>.proxy_login and proxy_password (file or variable): refused, konflux-build-cli never sends them;
//   - gomod.environment_variables: extra variables for the build, not supported.
// The "closure" section holds the tool's reviewed settings (hosts, maven_repositories, wheels): settings widen what the
// network may reach, so they come from the platform's configuration, never from the sources (owner's decision of 04/12/2026).

var hermetoSections = map[string][]string{
	"http":    {"connect_timeout", "read_timeout", "max_retries", "timeout"},
	"runtime": {"subprocess_timeout", "concurrency_limit"},
	"gomod":   {"proxy_url", "proxy_login", "proxy_password", "download_max_tries", "environment_variables"},
	"npm":     {"proxy_url", "proxy_login", "proxy_password"},
	"pnpm":    {"proxy_url", "proxy_login", "proxy_password"},
	"bundler": {"proxy_url", "proxy_login", "proxy_password"},
	"cargo":   {"proxy_url", "proxy_login", "proxy_password"},
	"yarn":    {"proxy_url", "proxy_login", "proxy_password", "enabled"},
	"pip":     {"proxy_url", "proxy_login", "proxy_password", "ignore_dependencies_crates"},
}

// legacy flat keys (config.py, l. 38-46), accepted with no effect on what is fetched, except goproxy_url (gomod.proxy_url)
var legacyKeys = map[string]bool{"goproxy_url": true, "gomod_download_max_tries": true, "requests_timeout": true,
	"subprocess_timeout": true, "concurrency_limit": true, "allow_yarnberry_processing": true, "ignore_pip_dependencies_crates": true,
	"default_environment_variables": true, "gomod_strict_vendor": true, "mode": true}

// Config is what --config-file and the environment give the façade.
type Config struct {
	Settings closure.Settings
	Proxies  map[string]string // Hermeto type -> proxy URL as given (validated by proxyFor)
}

// readConfig reads --config-file (YAML): the tool's settings from its "closure" section, and the registry proxies.
func readConfig(f string) (Config, error) {
	c := Config{Proxies: map[string]string{}}
	if f == "" {
		return c, nil
	}
	t, err := common.Text(f)
	if err != nil {
		return c, fail(codeUsage, "--config-file: %v", err)
	}
	v, err := yamlstrict.Read(t)
	if err != nil {
		return c, fail(codeInvalid, "--config-file: %v", err)
	}
	if v == nil {
		return c, nil
	}
	d, ok := v.(*value.Object)
	if !ok {
		return c, fail(codeInvalid, "--config-file: mapping expected")
	}
	legacyGo := ""
	for _, k := range d.Keys() {
		if k == "closure" {
			if c.Settings, err = closure.ValidateSettings(d.Get(k)); err != nil {
				return c, fail(codeInvalid, "--config-file: closure: %v", err)
			}
			continue
		}
		if legacyKeys[k] {
			if k == "goproxy_url" && d.Get(k) != nil && d.Get(k) != "" {
				s, ok := d.Get(k).(string)
				if !ok {
					return c, fail(codeInvalid, "--config-file: goproxy_url: string expected")
				}
				legacyGo = s
			}
			continue
		}
		keys, ok := hermetoSections[k]
		if !ok {
			return c, fail(codeInvalid, "--config-file: unexpected key %s", k)
		}
		sec, ok := d.Get(k).(*value.Object)
		if !ok {
			if d.Get(k) == nil {
				continue
			}
			return c, fail(codeInvalid, "--config-file: %s must be a mapping", k)
		}
		for _, kk := range sec.Keys() {
			if !common.A(keys, kk) {
				return c, fail(codeInvalid, "--config-file: %s: unexpected key %s", k, kk)
			}
			x := sec.Get(kk)
			empty := x == nil || x == ""
			if o, ok := x.(*value.Object); ok && o.Len() == 0 {
				empty = true
			}
			if empty {
				continue
			}
			switch kk {
			case "proxy_url":
				s, ok := x.(string)
				if !ok {
					return c, fail(codeInvalid, "--config-file: %s.proxy_url: string expected", k)
				}
				c.Proxies[k] = s
			case "proxy_login", "proxy_password":
				return c, fail(codeUnsupported, "--config-file: %s.%s: proxy credentials are not supported by closure", k, kk)
			case "environment_variables":
				return c, fail(codeUnsupported, "--config-file: %s.%s: not implemented by closure", k, kk)
			}
		}
	}
	// config.py: goproxy_url moves to gomod.proxy_url unless the latter is set
	if _, ok := c.Proxies["gomod"]; !ok && legacyGo != "" {
		c.Proxies["gomod"] = legacyGo
	}
	return c, nil
}

var reProxyVar = regexp.MustCompile(`^HERMETO_([A-Z0-9_]+?)__(PROXY_URL|PROXY_LOGIN|PROXY_PASSWORD)$`)

// environProxies reads HERMETO_<MANAGER>__PROXY_URL (konflux-build-cli sets it from the platform's configuration when
// enable-package-registry-proxy is true and the platform allows it); names are case-insensitive, as in Hermeto. An empty value
// counts as unset. Credentials are refused. A manager Hermeto does not know is ignored, as Hermeto 0.64.0 does (measured on
// 04/12/2026: HERMETO_NOPE__PROXY_URL accepted without error), and returned to be logged; http and runtime have no proxy
// (Hermeto refuses them).
func environProxies() (map[string]string, []string, error) {
	r := map[string]string{}
	var ignored []string
	var creds []string
	for _, kv := range os.Environ() {
		k, v, _ := strings.Cut(kv, "=")
		m := reProxyVar.FindStringSubmatch(strings.ToUpper(k))
		if m == nil || v == "" {
			continue
		}
		sec := strings.ToLower(m[1])
		if sec == "http" || sec == "runtime" {
			return nil, nil, fail(codeInvalid, "%s: %s has no registry proxy", k, sec)
		}
		if _, ok := hermetoSections[sec]; !ok {
			ignored = append(ignored, k)
			continue
		}
		if m[2] != "PROXY_URL" {
			creds = append(creds, k)
			continue
		}
		if old, ok := r[sec]; ok && old != v {
			return nil, nil, fail(codeInvalid, "%s: given twice with different values", k)
		}
		r[sec] = v
	}
	if len(creds) > 0 {
		sort.Strings(creds)
		return nil, nil, fail(codeUnsupported, "%s: proxy credentials are not supported by closure", strings.Join(creds, ", "))
	}
	sort.Strings(ignored)
	return r, ignored, nil
}

// Proxy is one registry proxy, checked: Mark is the URL as Hermeto writes it in bom.json, Base the prefix of the requests,
// Kind the transport rule of a host reached through it (network.Rule).
type Proxy struct {
	Mark, Base, Kind string
}

// goCanonical: entries of a GOPROXY list that are not a proxy (Hermeto, gomod/main.py _get_proxy_for_module)
var goCanonical = map[string]bool{"direct": true, "https://proxy.golang.org": true}

// proxyFor checks the proxy of one Hermeto type; ok is false when the type has none.
func proxyFor(typ, raw string) (Proxy, bool, error) {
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
			return Proxy{}, false, fail(codeUnsupported, "gomod proxy %q: one proxy URL alone is supported (no list, no direct)", raw)
		}
		raw, mark = l[0], l[0] // Hermeto marks the gomod entry as given
	}
	n, err := network.NormalizeProxy(raw)
	if err != nil {
		return Proxy{}, false, fail(codeUnsupported, "%s proxy %q: %v", typ, raw, err)
	}
	if mark == "" {
		mark = n
	}
	if typ == "cargo" {
		mark = network.ProxyBase(n) // CargoSettings: the proxy URL always ends with "/"
	}
	return Proxy{Mark: mark, Base: network.ProxyBase(n)}, true, nil
}

// mergeProxies: the variable wins over the file (config.py, settings_customise_sources).
func mergeProxies(file, env map[string]string) map[string]string {
	r := map[string]string{}
	for k, v := range file {
		r[k] = v
	}
	for k, v := range env {
		r[k] = v
	}
	return r
}

func (p Proxy) String() string { return fmt.Sprintf("%s (requests under %s)", p.Mark, p.Base) }
