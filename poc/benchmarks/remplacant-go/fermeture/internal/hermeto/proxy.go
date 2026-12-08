package hermeto

import (
	"errors"

	"closure/internal/closure"
	"closure/internal/network"
	"closure/internal/regproxy"
)

// Registry proxy and its credentials: the plan, the transport's rules, the SBOM marks and the credentials are in
// internal/regproxy, shared with closure fetch (chapter « mandataires »). The façade maps its refusals to Hermeto's codes.

// Proxy is one registry proxy, checked (regproxy.Proxy).
type Proxy = regproxy.Proxy

// proxyErr maps a refusal of regproxy to the façade's exit codes.
func proxyErr(err error) error {
	var e *regproxy.Error
	if errors.As(err, &e) {
		if e.Kind == regproxy.Unsupported {
			return fail(codeUnsupported, "%s", e.Msg)
		}
		return fail(codeInvalid, "%s", e.Msg)
	}
	return err
}

// proxyFor checks the proxy of one Hermeto type; ok is false when the type has none.
func proxyFor(typ, raw string) (Proxy, bool, error) {
	p, ok, err := regproxy.For(typ, raw)
	return p, ok, proxyErr(err)
}

// proxyPlan returns the proxy of each registry host of the request (regproxy.Plan).
func proxyPlan(req *Request, source string, proxies map[string]string, log logFunc) (map[string]Proxy, error) {
	m, err := regproxy.Plan(req.Packages, source, proxies, regproxy.Log(log))
	return m, proxyErr(err)
}

// rules turns the plan into the transport's rules.
func rules(byHost map[string]Proxy) map[string]network.Rule { return regproxy.Rules(byHost) }

// markProxied sets Hermeto's proxy mark on the components fetched through a proxy (regproxy.Mark).
func markProxied(r *closure.Result, byHost map[string]Proxy) (int, int) {
	return regproxy.Mark(r, byHost)
}

// environProxies reads HERMETO_<MANAGER>__PROXY_URL (regproxy.EnvironProxies).
func environProxies() (map[string]string, []string, error) {
	r, ignored, err := regproxy.EnvironProxies()
	return r, ignored, proxyErr(err)
}

// environCredentials reads HERMETO_<MANAGER>__PROXY_LOGIN and __PROXY_PASSWORD (regproxy.EnvironCredentials).
func environCredentials() (map[string]string, map[string]string, error) {
	l, s, err := regproxy.EnvironCredentials()
	return l, s, proxyErr(err)
}

// mergeProxies: the variable wins over the file (regproxy.Merge).
func mergeProxies(file, env map[string]string) map[string]string { return regproxy.Merge(file, env) }

// proxyCredentials applies Hermeto's rules to the credentials of every type and returns, by type of proxy, those of the
// request (regproxy.Credentials).
func proxyCredentials(req *Request, source string, cfg Config, log logFunc) (map[string]regproxy.Auth, error) {
	a, err := regproxy.Credentials(req.Packages, source, regproxy.Creds{Proxies: cfg.Proxies, Logins: cfg.Logins, Secrets: cfg.Secrets},
		regproxy.Log(log))
	return a, proxyErr(err)
}
