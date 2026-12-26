package closure

import (
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/network"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

// Target is the Python wheel target (reviewed settings).
type Target struct{ Python, Machine string }

// Settings is the reviewed settings, kept outside the project sources: extra hosts, Maven repositories (Gradle), wheel target.
type Settings struct {
	Hosts      []string
	MavenRepos []string
	Wheels     *Target
}

var (
	reHost       = regexp.MustCompile(`^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$`)
	rePy3        = regexp.MustCompile(`^3\.[0-9]{1,2}$`)
	settingsKeys = map[string]bool{"hosts": true, "maven_repositories": true, "wheels": true}
)

// ValidateSettings mirrors the oracle settings validation (fermer.py).
func ValidateSettings(v any) (Settings, error) {
	var r Settings
	d, err := common.IsDict(v, "settings")
	if err != nil {
		return r, err
	}
	var outside []string
	for _, k := range d.Keys() {
		if !settingsKeys[k] {
			outside = append(outside, k)
		}
	}
	if len(outside) > 0 {
		sort.Strings(outside)
		return r, common.Refuse("settings: unexpected keys %s", pyrepr.Value(outside))
	}
	hv := d.Get("hosts")
	if !value.Truthy(hv) {
		hv = []any{}
	}
	hl, ok := hv.([]any)
	set := map[string]bool{}
	for _, h := range hl {
		s, okh := h.(string)
		ok = ok && okh && reHost.MatchString(s)
		set[s] = true
	}
	if !ok {
		return r, common.Refuse("%s", pyrepr.Truncated("settings: unreadable host "+pyrepr.Value(hv), 200))
	}
	for h := range set {
		r.Hosts = append(r.Hosts, h)
	}
	sort.Strings(r.Hosts)
	allowed := map[string]bool{}
	for _, h := range append(append([]string(nil), network.Hosts...), r.Hosts...) {
		allowed[h] = true
	}
	dv := d.Get("maven_repositories")
	if !value.Truthy(dv) {
		dv = []any{}
	}
	dl, ok := dv.([]any)
	if !ok {
		return r, common.Refuse("settings: maven_repositories must be a list")
	}
	for _, u := range dl {
		s, ok := u.(string)
		a := common.URLSplit(s)
		p := a.Port()
		if !ok || a.Scheme != "https" || a.AUser() || (p != -1 && p != 443) || a.Query != "" || a.Fragment != "" || !allowed[a.Host()] {
			return r, common.Refuse("%s", pyrepr.Truncated("settings: unexpected Maven repository "+pyrepr.Value(u), 200))
		}
		r.MavenRepos = append(r.MavenRepos, strings.TrimRight(s, "/"))
	}
	if c, ok := d.Lookup("wheels"); ok && c != nil {
		o, err := common.IsDict(c, "settings, wheels")
		if err != nil {
			return r, err
		}
		py, _ := o.Get("python").(string)
		if n, ok := o.Get("python").(value.Number); ok {
			py = n.Text
		}
		m, _ := o.Get("machine").(string)
		if o.Len() != 2 || !o.A("python") || !o.A("machine") || !rePy3.MatchString(py) || (m != "x86_64" && m != "aarch64") {
			return r, common.Refuse("%s", pyrepr.Truncated("settings: unreadable wheel target "+pyrepr.Value(c), 200))
		}
		r.Wheels = &Target{py, m}
	}
	return r, nil
}

// ReadSettings mirrors the oracle settings reading (fermer.py): settings placed inside the project sources are refused.
func ReadSettings(f, src string) (Settings, error) {
	p, s := common.Resolve(f), common.Resolve(src)
	if p == s || strings.HasPrefix(p, strings.TrimSuffix(s, "/")+"/") {
		return Settings{}, common.Refuse("settings placed in the project sources")
	}
	t, err := common.Text(p)
	if err != nil {
		return Settings{}, err
	}
	v, err := common.ReadJSON(t)
	if err != nil {
		return Settings{}, err
	}
	return ValidateSettings(v)
}

// JSON returns the settings in the form written to closure.json (only the keys present).
func (r Settings) JSON() *value.Object {
	o := value.NewObject()
	if len(r.Hosts) > 0 {
		o.Add("hosts", value.List(r.Hosts))
	}
	if len(r.MavenRepos) > 0 {
		o.Add("maven_repositories", value.List(r.MavenRepos))
	}
	if r.Wheels != nil {
		c := value.NewObject()
		c.Add("python", r.Wheels.Python)
		c.Add("machine", r.Wheels.Machine)
		o.Add("wheels", c)
	}
	return o
}
