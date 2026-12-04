package hermeto

import (
	"os"
	"sort"
	"strings"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/format/yamlstrict"
	"closure/internal/value"
)

// Configuration (--config-file and HERMETO_* variables). Hermeto's own keys (hermeto/core/config.py) are accepted; those
// that change what is fetched are refused until the tool implements them, never ignored:
//   - <manager>.proxy_url and HERMETO_<MANAGER>__PROXY_URL: the owner decided to honour the registry proxy (04/12/2026);
//     not implemented yet, so a non-empty value refuses the run;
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

// legacy flat keys (config.py, l. 38-46), accepted with no effect on what is fetched
var legacyKeys = map[string]bool{"goproxy_url": true, "gomod_download_max_tries": true, "requests_timeout": true,
	"subprocess_timeout": true, "concurrency_limit": true, "allow_yarnberry_processing": true, "ignore_pip_dependencies_crates": true,
	"default_environment_variables": true, "gomod_strict_vendor": true, "mode": true}

// readConfig reads --config-file (YAML) and returns the tool's settings from its "closure" section.
func readConfig(f string) (closure.Settings, error) {
	var s closure.Settings
	if f == "" {
		return s, nil
	}
	t, err := common.Text(f)
	if err != nil {
		return s, fail(codeUsage, "--config-file: %v", err)
	}
	v, err := yamlstrict.Read(t)
	if err != nil {
		return s, fail(codeInvalid, "--config-file: %v", err)
	}
	if v == nil {
		return s, nil
	}
	d, ok := v.(*value.Object)
	if !ok {
		return s, fail(codeInvalid, "--config-file: mapping expected")
	}
	for _, k := range d.Keys() {
		if k == "closure" {
			if s, err = closure.ValidateSettings(d.Get(k)); err != nil {
				return s, fail(codeInvalid, "--config-file: closure: %v", err)
			}
			continue
		}
		if legacyKeys[k] {
			if k == "goproxy_url" && d.Get(k) != nil && d.Get(k) != "" {
				return s, fail(codeUnsupported, "--config-file: goproxy_url: the registry proxy is not implemented yet")
			}
			continue
		}
		keys, ok := hermetoSections[k]
		if !ok {
			return s, fail(codeInvalid, "--config-file: unexpected key %s", k)
		}
		sec, ok := d.Get(k).(*value.Object)
		if !ok {
			if d.Get(k) == nil {
				continue
			}
			return s, fail(codeInvalid, "--config-file: %s must be a mapping", k)
		}
		for _, kk := range sec.Keys() {
			if !common.A(keys, kk) {
				return s, fail(codeInvalid, "--config-file: %s: unexpected key %s", k, kk)
			}
			x := sec.Get(kk)
			empty := x == nil || x == ""
			if o, ok := x.(*value.Object); ok && o.Len() == 0 {
				empty = true
			}
			if (kk == "proxy_url" || kk == "environment_variables") && !empty {
				return s, fail(codeUnsupported, "--config-file: %s.%s: not implemented yet by closure", k, kk)
			}
		}
	}
	return s, nil
}

// checkEnvironment refuses a non-empty registry proxy given by HERMETO_<MANAGER>__PROXY_URL (konflux-build-cli sets it
// from the cluster's configuration when enable-package-registry-proxy is true).
func checkEnvironment() error {
	var l []string
	for _, kv := range os.Environ() {
		k, v, _ := strings.Cut(kv, "=")
		u := strings.ToUpper(k)
		if strings.HasPrefix(u, "HERMETO_") && strings.HasSuffix(u, "__PROXY_URL") && v != "" {
			l = append(l, k)
		}
	}
	if len(l) > 0 {
		sort.Strings(l)
		return fail(codeUnsupported, "registry proxy (%s): not implemented yet by closure", strings.Join(l, ", "))
	}
	return nil
}
