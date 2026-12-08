package hermeto

import (
	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/format/yamlstrict"
	"closure/internal/regproxy"
	"closure/internal/value"
)

// Configuration (--config-file and HERMETO_* variables, read by internal/regproxy). Hermeto's own keys (hermeto/core/config.py) are accepted; those
// that change what is fetched are either honoured or refused, never ignored:
//   - <manager>.proxy_url and HERMETO_<MANAGER>__PROXY_URL: the registry proxy, honoured (owner's decision "Les honorer",
//     then "Oui, le mandataire", 04/12/2026; see regproxy.For); the variable wins over the file, as in Hermeto;
//   - <manager>.proxy_login and proxy_password (file or variable): read, with Hermeto's rules for every type (both or none,
//     a proxy URL required); honoured for npm (owner's decisions "Oui, il en faut" and "Les deux", 07/12/2026: given to the
//     real npm in its userconfig, never logged), refused for another requested type until the chapter "mandataires",
//     ignored for a type not requested, like its proxy;
//   - gomod.environment_variables: extra variables for the build, not supported.
// The "closure" section holds the tool's reviewed settings (hosts, maven_repositories, wheels): settings widen what the
// network may reach, so they come from the platform's configuration, never from the sources (owner's decision of 04/12/2026).

// Config is what --config-file and the environment give the façade.
type Config struct {
	Settings closure.Settings
	Proxies  map[string]string // Hermeto type -> proxy URL as given (validated by proxyFor)
	Logins   map[string]string // Hermeto type -> proxy login
	Secrets  map[string]string // Hermeto type -> proxy password (never logged)
}

// readConfig reads --config-file (YAML): the tool's settings from its "closure" section, and the registry proxies
// (regproxy.ReadFile).
func readConfig(f string) (Config, error) {
	c := Config{Proxies: map[string]string{}, Logins: map[string]string{}, Secrets: map[string]string{}}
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
	cr, err := regproxy.ReadFile(d, "--config-file", func(k string, x any) (bool, error) {
		if k != "closure" {
			return false, nil
		}
		if c.Settings, err = closure.ValidateSettings(x); err != nil {
			return true, fail(codeInvalid, "--config-file: closure: %v", err)
		}
		return true, nil
	}, nil)
	if err != nil {
		return c, proxyErr(err)
	}
	c.Proxies, c.Logins, c.Secrets = cr.Proxies, cr.Logins, cr.Secrets
	return c, nil
}
