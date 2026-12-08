package regproxy

import (
	"encoding/base64"
	"os"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// Settings of the proxies: Hermeto's keys (hermeto/core/config.py) are accepted; those that change what is fetched are
// either honoured or refused, never ignored:
//   - <manager>.proxy_url and HERMETO_<MANAGER>__PROXY_URL: the registry proxy, honoured (owner's decision "Les honorer",
//     then "Oui, le mandataire", 04/12/2026; see For); the variable wins over the file, as in Hermeto;
//   - <manager>.proxy_login and proxy_password (file or variable): read, with Hermeto's rules for every type (both or none,
//     a proxy URL required); honoured for npm (owner's decisions "Oui, il en faut" and "Les deux", 07/12/2026: given to the
//     real npm in its userconfig, never logged), refused for another requested type until the chapter "mandataires",
//     ignored for a type not requested, like its proxy;
//   - gomod.environment_variables: extra variables for the build, not supported.

// Sections are Hermeto's sections and their keys.
var Sections = map[string][]string{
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

// Creds are the proxies of Hermeto's types and their credentials, as given.
type Creds struct {
	Proxies map[string]string // Hermeto type -> proxy URL as given (validated by For)
	Logins  map[string]string // Hermeto type -> proxy login
	Secrets map[string]string // Hermeto type -> proxy password (never logged)
}

// NewCreds returns empty settings.
func NewCreds() Creds {
	return Creds{Proxies: map[string]string{}, Logins: map[string]string{}, Secrets: map[string]string{}}
}

// ReadFile reads the sections of a Hermeto settings file (already decoded, a mapping). A key that is neither a section nor
// a legacy key goes to other, which says whether it handled it; otherwise it is refused. Errors are prefixed by what.
func ReadFile(d *value.Object, what string, other func(k string, v any) (bool, error)) (Creds, error) {
	c := NewCreds()
	legacyGo := ""
	for _, k := range d.Keys() {
		if other != nil {
			if done, err := other(k, d.Get(k)); err != nil {
				return c, err
			} else if done {
				continue
			}
		}
		if legacyKeys[k] {
			if k == "goproxy_url" && d.Get(k) != nil && d.Get(k) != "" {
				s, ok := d.Get(k).(string)
				if !ok {
					return c, fail(Invalid, "%s: goproxy_url: string expected", what)
				}
				legacyGo = s
			}
			continue
		}
		keys, ok := Sections[k]
		if !ok {
			return c, fail(Invalid, "%s: unexpected key %s", what, k)
		}
		sec, ok := d.Get(k).(*value.Object)
		if !ok {
			if d.Get(k) == nil {
				continue
			}
			return c, fail(Invalid, "%s: %s must be a mapping", what, k)
		}
		for _, kk := range sec.Keys() {
			if !common.A(keys, kk) {
				return c, fail(Invalid, "%s: %s: unexpected key %s", what, k, kk)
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
					return c, fail(Invalid, "%s: %s.proxy_url: string expected", what, k)
				}
				c.Proxies[k] = s
			case "proxy_login", "proxy_password":
				s, ok := x.(string)
				if !ok {
					return c, fail(Invalid, "%s: %s.%s: string expected", what, k, kk)
				}
				if kk == "proxy_login" {
					c.Logins[k] = s
				} else {
					c.Secrets[k] = s
				}
			case "environment_variables":
				return c, fail(Unsupported, "%s: %s.%s: not implemented by closure", what, k, kk)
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

// EnvironProxies reads HERMETO_<MANAGER>__PROXY_URL (konflux-build-cli sets it from the platform's configuration when
// enable-package-registry-proxy is true and the platform allows it); names are case-insensitive, as in Hermeto. An empty value
// counts as unset. Credentials are read by EnvironCredentials. A manager Hermeto does not know is ignored, as Hermeto 0.64.0
// does (measured on 04/12/2026: HERMETO_NOPE__PROXY_URL accepted without error), and returned to be logged; http and runtime
// have no proxy (Hermeto refuses them).
func EnvironProxies() (map[string]string, []string, error) {
	r := map[string]string{}
	var ignored []string
	for _, kv := range os.Environ() {
		k, v, _ := strings.Cut(kv, "=")
		m := reProxyVar.FindStringSubmatch(strings.ToUpper(k))
		if m == nil || v == "" {
			continue
		}
		sec := strings.ToLower(m[1])
		if sec == "http" || sec == "runtime" {
			return nil, nil, fail(Invalid, "%s: %s has no registry proxy", k, sec)
		}
		if _, ok := Sections[sec]; !ok {
			ignored = append(ignored, k)
			continue
		}
		if m[2] != "PROXY_URL" {
			continue
		}
		if old, ok := r[sec]; ok && old != v {
			return nil, nil, fail(Invalid, "%s: given twice with different values", k)
		}
		r[sec] = v
	}
	sort.Strings(ignored)
	return r, ignored, nil
}

// EnvironCredentials reads HERMETO_<MANAGER>__PROXY_LOGIN and __PROXY_PASSWORD of the managers Hermeto knows (names
// case-insensitive, an empty value counts as unset); http and runtime are refused by EnvironProxies.
func EnvironCredentials() (map[string]string, map[string]string, error) {
	logins, secrets := map[string]string{}, map[string]string{}
	for _, kv := range os.Environ() {
		k, v, _ := strings.Cut(kv, "=")
		m := reProxyVar.FindStringSubmatch(strings.ToUpper(k))
		if m == nil || v == "" || m[2] == "PROXY_URL" {
			continue
		}
		sec := strings.ToLower(m[1])
		if _, ok := Sections[sec]; !ok || sec == "http" || sec == "runtime" {
			continue
		}
		into := logins
		if m[2] == "PROXY_PASSWORD" {
			into = secrets
		}
		if old, ok := into[sec]; ok && old != v {
			return nil, nil, fail(Invalid, "%s: given twice with different values", k)
		}
		into[sec] = v
	}
	return logins, secrets, nil
}

// Merge: the variable wins over the file (config.py, settings_customise_sources).
func Merge(file, env map[string]string) map[string]string {
	r := map[string]string{}
	for k, v := range file {
		r[k] = v
	}
	for k, v := range env {
		r[k] = v
	}
	return r
}

// NpmCredentials applies Hermeto's rules to the credentials of every type (config.py, ProxyMixin: login and password together,
// a proxy URL required; aiohttp: no ":" in the login), refuses them for a requested type other than npm, ignores them for a type
// not requested (as its proxy), and returns npm's as the base64 of "login:password" (UTF-8, aiohttp.encode_basic_auth).
func NpmCredentials(packages []lockfiles.Package, c Creds, log Log) (string, error) {
	requested := map[string]bool{}
	for _, p := range packages {
		requested[p.Type] = true
	}
	types := map[string]bool{}
	for k := range c.Logins {
		types[k] = true
	}
	for k := range c.Secrets {
		types[k] = true
	}
	var names []string
	for k := range types {
		names = append(names, k)
	}
	sort.Strings(names)
	basic := ""
	for _, t := range names {
		login, hasL := c.Logins[t]
		_, hasP := c.Secrets[t]
		switch {
		case hasL && !hasP:
			return "", fail(Invalid, "%s: Proxy password must be set when proxy login is set", t)
		case hasP && !hasL:
			return "", fail(Invalid, "%s: Proxy login must be set when proxy password is set", t)
		case c.Proxies[t] == "":
			return "", fail(Invalid, "%s: Proxy URL must be set when proxy credentials are set", t)
		case strings.Contains(login, ":"):
			return "", fail(Invalid, "%s: a \":\" is not allowed in the proxy login (RFC 7617)", t)
		}
		if !requested[t] {
			log("INFO", "proxy credentials of %s ignored: type not requested", t)
			continue
		}
		if t != "npm" {
			return "", fail(Unsupported, "%s: proxy credentials are supported for npm only by closure, for now", t)
		}
		basic = base64.StdEncoding.EncodeToString([]byte(login + ":" + c.Secrets[t]))
		log("INFO", "proxy credentials of npm: given to npm in its own settings file, never logged")
	}
	return basic, nil
}
