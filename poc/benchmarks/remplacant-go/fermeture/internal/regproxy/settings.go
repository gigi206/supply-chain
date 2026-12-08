package regproxy

import (
	"encoding/base64"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"unicode"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/format/yamlstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// Settings of the proxies: Hermeto's keys (hermeto/core/config.py) are accepted; those that change what is fetched are
// either honoured or refused, never ignored:
//   - <manager>.proxy_url and HERMETO_<MANAGER>__PROXY_URL: the registry proxy, honoured (owner's decision "Les honorer",
//     then "Oui, le mandataire", 04/12/2026; see For); the variable wins over the file, as in Hermeto;
//   - <manager>.proxy_login and proxy_password (file or variable): read, with Hermeto's rules for every type (both or none,
//     a proxy URL required); honoured for every requested type (owner's decisions of 07/12/2026, chapter « mandataires »,
//     see Credentials), never logged; ignored for a type not requested, like its proxy;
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
// a legacy key goes to other, which says whether it handled it; otherwise it is refused, as is gomod.environment_variables
// (the façade). With tolerant (closure fetch --hermeto-config), they are logged as ignored instead; the keys read (proxy_url,
// proxy_login, proxy_password, goproxy_url) keep their checks. Errors are prefixed by what.
func ReadFile(d *value.Object, what string, other func(k string, v any) (bool, error), tolerant Log) (Creds, error) {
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
			if tolerant != nil {
				tolerant("WARNING", "%s: key %s ignored", what, k)
				continue
			}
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
				if tolerant != nil {
					tolerant("WARNING", "%s: %s.%s ignored", what, k, kk)
					continue
				}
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
				if tolerant != nil {
					tolerant("WARNING", "%s: %s.%s ignored (not implemented by closure)", what, k, kk)
					continue
				}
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

// ReadSettings reads the proxies and their credentials for closure fetch (--hermeto-config f, --hermeto-proxies): the proxy
// sections of Hermeto's file f ("": none) with tolerance (ReadFile), then the HERMETO_* variables, which win, as in the façade.
// The "closure" section of the file is the façade's settings: closure fetch takes its own from --settings, and logs it.
func ReadSettings(f string, log Log) (Creds, error) {
	env, ignored, err := EnvironProxies()
	if err != nil {
		return Creds{}, err
	}
	for _, k := range ignored {
		log("WARNING", "%s: unknown package manager, ignored (as Hermeto)", k)
	}
	logins, secrets, err := EnvironCredentials()
	if err != nil {
		return Creds{}, err
	}
	c := NewCreds()
	if f != "" {
		t, err := common.Text(f)
		if err != nil {
			return c, fail(Invalid, "--hermeto-config: %v", err)
		}
		v, err := yamlstrict.Read(t)
		if err != nil {
			return c, fail(Invalid, "--hermeto-config: %v", err)
		}
		if v != nil {
			d, ok := v.(*value.Object)
			if !ok {
				return c, fail(Invalid, "--hermeto-config: mapping expected")
			}
			if c, err = ReadFile(d, "--hermeto-config", func(k string, _ any) (bool, error) {
				if k == "closure" {
					log("WARNING", "--hermeto-config: section closure ignored (closure fetch takes its settings from --settings)")
				}
				return k == "closure", nil
			}, log); err != nil {
				return c, err
			}
		}
	}
	return Creds{Proxies: Merge(c.Proxies, env), Logins: Merge(c.Logins, logins), Secrets: Merge(c.Secrets, secrets)}, nil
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

// Auth is the credentials of one type of proxy: the login and the password as given, Basic the base64 of "login:password"
// (UTF-8, aiohttp.encode_basic_auth). Never logged.
type Auth struct {
	Login, Password, Basic string
}

// Credentials applies Hermeto's rules to the credentials of every type (config.py, ProxyMixin: login and password together, a
// proxy URL required; no ":" in the login, from aiohttp in Hermeto, here for every type: stricter than Hermeto for gomod, yarn
// and cargo), and returns, by type of proxy, those a requested type goes through (the "via" of registryUses: cargo's for a pip
// request). A type not requested is ignored, as its proxy, and so is yarn 1's (its proxy is not used, as in Hermeto). Refused
// besides: gomod credentials without a proxy (a GOPROXY of canonical entries only: they would go to proxy.golang.org) or with a
// blank (go's netrc cannot hold it), and two types sharing a registry host with other credentials (npm and pnpm on
// registry.npmjs.org: one header per host). Refusals never hold the values.
func Credentials(packages []lockfiles.Package, source string, c Creds, log Log) (map[string]Auth, error) {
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
	for _, t := range names {
		login, hasL := c.Logins[t]
		_, hasP := c.Secrets[t]
		switch {
		case hasL && !hasP:
			return nil, fail(Invalid, "%s: Proxy password must be set when proxy login is set", t)
		case hasP && !hasL:
			return nil, fail(Invalid, "%s: Proxy login must be set when proxy password is set", t)
		case c.Proxies[t] == "":
			return nil, fail(Invalid, "%s: Proxy URL must be set when proxy credentials are set", t)
		case strings.Contains(login, ":"):
			return nil, fail(Invalid, "%s: a \":\" is not allowed in the proxy login (RFC 7617)", t)
		}
	}
	// the types of proxy the request goes through; yarn 1 goes through none
	via := map[string]bool{}
	yarn1 := false
	type hostUse struct{ host, via string }
	var uses []hostUse
	for _, p := range packages {
		if p.Type == "yarn" && !closure.IsBerry(filepath.Join(source, p.Path)) {
			yarn1 = true
			continue
		}
		for _, u := range registryUses[p.Type] {
			via[u.via] = true
			uses = append(uses, hostUse{u.host, u.via})
		}
	}
	r := map[string]Auth{}
	for _, t := range names {
		if !via[t] {
			if t == "yarn" && yarn1 {
				log("INFO", "proxy credentials of yarn ignored: yarn 1 does not use the registry proxy, as in Hermeto")
			} else {
				log("INFO", "proxy credentials of %s ignored: type not requested", t)
			}
			continue
		}
		login, password := c.Logins[t], c.Secrets[t]
		if t == "gomod" {
			if _, ok, err := For(t, c.Proxies[t]); err != nil {
				return nil, err
			} else if !ok {
				return nil, fail(Invalid, "gomod: proxy credentials with a GOPROXY of canonical entries only (%s): they would go to proxy.golang.org", redact(c.Proxies[t]))
			}
			blank := func(s string) bool { return strings.IndexFunc(s, unicode.IsSpace) >= 0 }
			if blank(login) || blank(password) {
				return nil, fail(Invalid, "gomod: a blank in the proxy login or password cannot be written for go (netrc)")
			}
		}
		r[t] = Auth{Login: login, Password: password, Basic: base64.StdEncoding.EncodeToString([]byte(login + ":" + password))}
		log("INFO", "proxy credentials of %s: kept, never logged", t)
	}
	// one registry host, one header: the types sharing it must have the same credentials (or none)
	first := map[string]string{}
	for _, u := range uses {
		o, seen := first[u.host]
		if !seen {
			first[u.host] = u.via
			continue
		}
		if o != u.via && r[o].Basic != r[u.via].Basic {
			return nil, fail(Unsupported, "%s: %s and %s share it with different proxy credentials", u.host, o, u.via)
		}
	}
	return r, nil
}
