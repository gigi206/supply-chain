package lockfiles

import (
	"closure/internal/common"
	"closure/internal/value"
)

// Package is an element of the list given to the tool: '[{"type": …, "path": …, …}]', as for Hermeto and fermer.py.
type Package struct {
	Type    string
	Path    string
	Options Options
}

// ReadPackages decodes the list of packages (JSON).
func ReadPackages(t string) ([]Package, error) {
	v, err := common.ReadJSON(t)
	if err != nil {
		return nil, err
	}
	l, ok := v.([]any)
	if !ok {
		return nil, refusals("packages: list expected")
	}
	var r []Package
	for _, x := range l {
		o, err := common.IsDict(x, "package")
		if err != nil {
			return nil, err
		}
		t, ok := o.Get("type").(string)
		if !ok {
			return nil, refusals("package without type")
		}
		if _, ok := Readers[t]; !ok {
			return nil, refusals("unknown package type: %s", repr(t))
		}
		p := Package{Type: t, Path: "."}
		if c, ok := o.Get("path").(string); ok {
			p.Path = c
		}
		lst := func(k string) ([]string, bool, error) {
			if !o.A(k) {
				return nil, false, nil
			}
			l, ok := o.Get(k).([]any)
			if !ok {
				return nil, true, refusals("package: %s must be a list", k)
			}
			r := []string{}
			for _, y := range l {
				s, ok := y.(string)
				if !ok {
					return nil, true, refusals("package: unreadable %s", k)
				}
				r = append(r, s)
			}
			return r, true, nil
		}
		if p.Options.RequirementsFiles, p.Options.AReqFiles, err = lst("requirements_files"); err != nil {
			return nil, err
		}
		if p.Options.RequirementsBuildFiles, p.Options.AReqBuild, err = lst("requirements_build_files"); err != nil {
			return nil, err
		}
		// workspaces (chapter yarn 2+ workspaces, cadrage-yarn-workspaces.md): null stands for no option and an empty list is
		// refused, as in Hermeto's model; the other lists keep the oracle's reading
		if o.Get("workspaces") != nil {
			if p.Options.Workspaces, p.Options.AWorkspaces, err = lst("workspaces"); err != nil {
				return nil, err
			}
		}
		if p.Options.AWorkspaces && len(p.Options.Workspaces) == 0 {
			return nil, refusals("package: workspaces must not be an empty list")
		}
		// generic: the "lockfile" key (chapter C6, cadrage-c6-c2.md); null stands for the default, as in Hermeto's model; an
		// empty string does not (Hermeto crashes on it); its form and place are checked by the reader (genericLockfile)
		if t == "generic" && o.A("lockfile") && o.Get("lockfile") != nil {
			s, ok := o.Get("lockfile").(string)
			if !ok || s == "" {
				return nil, refusals("package: lockfile must be a non-empty relative path")
			}
			p.Options.Lockfile = s
		}
		if a, ok := o.Get("tree").(*value.Object); ok {
			p.Options.Tree = map[string]string{}
			for _, k := range a.Keys() {
				if s, ok := a.Get(k).(string); ok {
					p.Options.Tree[k] = s
				}
			}
		}
		r = append(r, p)
	}
	return r, nil
}

// EntryJSON gives the entry in the form of the oracle's dictionary (differential bench).
func EntryJSON(e common.Entry) *value.Object {
	o := value.NewObject()
	opt := func(p *string) any {
		if p == nil {
			return nil
		}
		return *p
	}
	h := value.NewObject()
	for _, x := range e.Hashes {
		h.Set(x.Alg, x.Hex)
	}
	props := make([]any, len(e.Props))
	for i, p := range e.Props {
		props[i] = p
	}
	o.Add("type", e.Type)
	o.Add("name", e.Name)
	o.Add("version", opt(e.Version))
	o.Add("source", e.Source)
	o.Add("url", opt(e.URL))
	o.Add("hashes", h)
	o.Add("commit", opt(e.Commit))
	o.Add("repo", opt(e.Repo))
	o.Add("props", props)
	o.Add("pattern", opt(e.Pattern))
	o.Add("form", opt(e.Form))
	if d := e.Declared; d != nil {
		x := value.NewObject()
		for _, kv := range [][2]string{{"purl", d.Purl}, {"cpe", d.CPE}, {"license", d.License}, {"scope", d.Scope}} {
			if kv[1] != "" {
				x.Add(kv[0], kv[1])
			}
		}
		o.Add("declared", x)
	}
	if len(e.Qualif) > 0 {
		q := value.NewObject()
		for _, x := range e.Qualif {
			q.Add(x[0], x[1])
		}
		o.Add("qualifiers", q)
	}
	return o
}
