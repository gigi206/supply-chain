package lockfiles

import (
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/value"
)

var (
	reNoPairs   = regexp.MustCompile(`\(.*\)$`)
	reJSR       = regexp.MustCompile(`^@jsr/([^_]+)__(.+)$`)
	reVersionPn = regexp.MustCompile(`^\p{Nd}+\.\p{Nd}+\.\p{Nd}+(?:[-+][0-9A-Za-z.+\-]+)?$`)
	pnpmResKeys = map[string]bool{"integrity": true, "tarball": true, "type": true, "repo": true, "commit": true, "directory": true, "gitHosted": true, "path": true}
)

func withoutPairs(k string) string { return reNoPairs.ReplaceAllString(k, "") }

func jsr(name string) string {
	if m := reJSR.FindStringSubmatch(name); m != nil {
		return "@" + m[1] + "/" + m[2]
	}
	return name
}

// pnpmKey mirrors the oracle pnpm key step (verrous/javascript.py): (name, reference) of a packages key.
func pnpmKey(key string) (string, string, error) {
	if len(key) < 2 || strings.IndexByte(key[1:], '@') < 0 {
		return "", "", refusals("pnpm-lock.yaml: key %s", repr(key))
	}
	i := strings.IndexByte(key[1:], '@') + 1
	n, err := npmName(key[:i])
	return n, key[i+1:], err
}

// pnpm mirrors the pnpm reader of verrous/javascript.py (lockfile 9.0). Edges: importers and snapshots.
func pnpm(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "pnpm-lock.yaml"))
	if err != nil {
		return LockData{}, err
	}
	v, err := readYAML(t)
	if err != nil {
		return LockData{}, err
	}
	d, err := common.IsDict(v, "pnpm-lock.yaml")
	if err != nil {
		return LockData{}, err
	}
	if d.Get("lockfileVersion") != "9.0" {
		return LockData{}, refusals("pnpm-lock.yaml of unexpected version %s", repr(d.Get("lockfileVersion")))
	}
	if value.Truthy(d.Get("catalogs")) {
		if err := catalogues(base, d); err != nil {
			return LockData{}, err
		}
	}
	packages, _ := orEmpty(d.Get("packages")).(*value.Object)
	ref := func(n string, v any) (string, error) {
		s, ok := v.(string)
		if !ok {
			return "", refusals("pnpm-lock.yaml: unreadable version %s %s", n, repr(v))
		}
		s = withoutPairs(s)
		if packages != nil && packages.A(s) {
			return s, nil
		}
		return n + "@" + s, nil
	}
	snaps, err := common.DictOrEmpty(d.Get("snapshots"), "snapshots")
	if err != nil {
		return LockData{}, err
	}
	gr := map[string][]string{}
	type dep struct{ to, scope string }
	links := map[string][]dep{}
	for _, k := range snaps.Keys() {
		s, err := common.IsDict(orEmpty(snaps.Get(k)), k)
		if err != nil {
			return LockData{}, err
		}
		kk := withoutPairs(k)
		if _, ok := gr[kk]; !ok {
			gr[kk] = []string{}
		}
		for _, sec := range [][2]string{{"dependencies", Runtime}, {"optionalDependencies", Option}} {
			o, err := common.IsDict(orEmpty(s.Get(sec[0])), sec[0])
			if err != nil {
				return LockData{}, err
			}
			for _, n := range o.Keys() {
				x, err := ref(n, o.Get(n))
				if err != nil {
					return LockData{}, err
				}
				gr[kk] = append(gr[kk], x)
				links[kk] = append(links[kk], dep{x, sec[1]})
			}
		}
	}
	importers, err := common.IsDict(d.Get("importers"), "importers")
	if err != nil {
		return LockData{}, err
	}
	var prod []string
	var r []common.Entry
	var g graph
	impNode := map[string]Node{}
	type impDep struct {
		from        string
		n, v, scope string
	}
	var impDeps []impDep
	for _, pathname := range importers.Keys() {
		imp, err := common.IsDict(orEmpty(importers.Get(pathname)), pathname)
		if err != nil {
			return LockData{}, err
		}
		dd, err := common.Within(base, pathname)
		if err != nil {
			return LockData{}, err
		}
		pj, err := fileDict(filepath.Join(dd, "package.json"), "package.json")
		if err != nil {
			return LockData{}, err
		}
		for _, s := range depSections {
			wasRead := value.NewObject()
			sec, _ := orEmpty(imp.Get(s)).(*value.Object)
			if sec == nil {
				return LockData{}, refusals("pnpm-lock.yaml: unreadable %s", s)
			}
			for _, n := range sec.Keys() {
				o, ok := sec.Get(n).(*value.Object)
				if !ok || !o.A("specifier") {
					return LockData{}, refusals("pnpm-lock.yaml: %s %s without specifier", pathname, n)
				}
				wasRead.Add(n, o.Get("specifier"))
			}
			if !value.Equal(wasRead, orEmpty(pj.Get(s))) {
				return LockData{}, refusals("pnpm-lock.yaml does not match package.json: %s %s", pathname, s)
			}
		}
		for _, sec := range [][2]string{{"dependencies", Runtime}, {"optionalDependencies", Option}, {"devDependencies", Dev}} {
			o, err := common.IsDict(orEmpty(imp.Get(sec[0])), sec[0])
			if err != nil {
				return LockData{}, err
			}
			for _, n := range o.Keys() {
				x, err := common.IsDict(o.Get(n), n)
				if err != nil {
					return LockData{}, err
				}
				if !x.A("version") {
					if sec[0] == "devDependencies" {
						continue
					}
					return LockData{}, refusals("pnpm-lock.yaml: %s %s without version", pathname, n)
				}
				if sec[0] != "devDependencies" {
					y, err := ref(n, x.Get("version"))
					if err != nil {
						return LockData{}, err
					}
					prod = append(prod, y)
				}
				vs, _ := x.Get("version").(string)
				impDeps = append(impDeps, impDep{pathname, n, vs, sec[1]})
			}
		}
		e, err := jsLocal(root, subPath(sub, pathname))
		if err != nil {
			return LockData{}, err
		}
		if e != nil {
			r = append(r, *e)
			impNode[pathname] = NodeOf(*e)
			if pathname == "." {
				g.head(NodeOf(*e))
			}
		}
	}
	serving := common.Reached(gr, prod)
	pk, err := common.IsDict(orEmpty(d.Get("packages")), "packages")
	if err != nil {
		return LockData{}, err
	}
	node := map[string]Node{}
	for _, k := range pk.Keys() {
		name, rest, err := pnpmKey(k)
		if err != nil {
			return LockData{}, err
		}
		p, err := common.IsDict(pk.Get(k), k)
		if err != nil {
			return LockData{}, err
		}
		res, err := common.IsDict(p.Get("resolution"), "resolution of "+k)
		if err != nil {
			return LockData{}, err
		}
		for _, c := range res.Keys() {
			if !pnpmResKeys[c] {
				cs := res.Keys()
				sort.Strings(cs)
				return LockData{}, refusals("pnpm-lock.yaml: unexpected resolution %s %s", k, repr(cs))
			}
		}
		var ver any = p.Get("version")
		if !value.Truthy(ver) {
			ver = rest
		}
		var props []string
		if !serving[k] {
			props = []string{"dev"}
		}
		var h common.Digests
		if res.A("integrity") {
			s, ok := res.Get("integrity").(string)
			if !ok {
				return LockData{}, refusals("pnpm-lock.yaml: unreadable integrity %s", k)
			}
			if h, err = common.SRI(s); err != nil {
				return LockData{}, err
			}
		}
		var e common.Entry
		typ := res.Get("type")
		switch {
		case typ == "git":
			var com *string
			if c := res.Get("commit"); c != nil {
				cs, ok := c.(string)
				if !ok {
					return LockData{}, refusals("unreadable commit: %s %s", name, repr(c))
				}
				com = &cs
			}
			e, err = common.NewEntry("npm", name, ver, "git", common.Opts{Commit: com, Repo: optStr(res.Get("repo")), Props: props})
		case typ == "directory" || res.A("directory"):
			dir, _ := res.Get("directory").(string)
			x, err2 := jsLocal(base, dir)
			if err2 != nil {
				return LockData{}, err2
			}
			if x != nil {
				e = *x
				e.Props = props // dev computed as for the other packages (cadrage-local-dev-js.md)
			} else {
				e, err = common.NewEntry("npm", name, p.Get("version"), "local", common.Opts{URL: common.S(dir), Props: props})
			}
		case res.A("type"):
			return LockData{}, refusals("pnpm-lock.yaml: unexpected resolution %s %s", k, repr(typ))
		case res.A("tarball"):
			source, url, com, err2 := jsURL(res.Get("tarball"))
			if err2 != nil {
				return LockData{}, err2
			}
			e, err = common.NewEntry("npm", jsr(name), ver, source, common.Opts{URL: common.S(url), Hashes: h, Commit: com, Props: props})
		default:
			vs, ok := ver.(string)
			if !ok || !reVersionPn.MatchString(vs) {
				return LockData{}, refusals("pnpm-lock.yaml: version %s", repr(ver))
			}
			e, err = common.NewEntry("npm", name, ver, "registry", common.Opts{Hashes: h, Props: props})
		}
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
		node[k] = NodeOf(e)
	}
	// edges: importers to their dependencies ("link:" links to the target importer), then snapshots
	for _, x := range impDeps {
		from, ok := impNode[x.from]
		if !ok {
			continue
		}
		if strings.HasPrefix(x.v, "link:") {
			target := path.Clean(path.Join(x.from, strings.TrimPrefix(x.v, "link:")))
			if n, ok := impNode[target]; ok {
				g.attach(from, n, x.scope)
			}
			continue
		}
		k, err := ref(x.n, x.v)
		if err != nil {
			continue
		}
		if n, ok := node[k]; ok {
			g.attach(from, n, x.scope)
		}
	}
	for _, k := range snaps.Keys() {
		kk := withoutPairs(k)
		from, ok := node[kk]
		if !ok {
			continue
		}
		for _, l := range links[kk] {
			if n, ok := node[l.to]; ok {
				g.attach(from, n, l.scope)
			}
		}
		links[kk] = nil
	}
	return g.parsed(r), nil
}

// catalogues checks that the lockfile's catalogs follow pnpm-workspace.yaml.
func catalogues(base string, d *value.Object) error {
	t, err := common.Text(filepath.Join(base, "pnpm-workspace.yaml"))
	if err != nil {
		return err
	}
	v, err := readYAML(t)
	if err != nil {
		return err
	}
	ws, err := common.IsDict(orEmpty(v), "pnpm-workspace.yaml")
	if err != nil {
		return err
	}
	wantedSet := value.NewObject()
	wantedSet.Set("default", orEmpty(ws.Get("catalog")))
	cs, err := common.IsDict(orEmpty(ws.Get("catalogs")), "catalogs")
	if err != nil {
		return err
	}
	for _, k := range cs.Keys() {
		wantedSet.Set(k, cs.Get(k))
	}
	cats, err := common.IsDict(d.Get("catalogs"), "catalogs")
	if err != nil {
		return err
	}
	for _, c := range cats.Keys() {
		ps, err := common.IsDict(cats.Get(c), c)
		if err != nil {
			return err
		}
		for _, n := range ps.Keys() {
			vc, err := common.IsDict(orEmpty(wantedSet.Get(c)), c)
			if err != nil {
				return err
			}
			vn, err := common.IsDict(ps.Get(n), n)
			if err != nil {
				return err
			}
			if !value.Equal(vc.Get(n), vn.Get("specifier")) {
				return refusals("pnpm-lock.yaml does not match pnpm-workspace.yaml: catalog %s, %s", c, n)
			}
		}
	}
	return nil
}

// PnpmLock is what closure reads of a pnpm-lock.yaml to run the real pnpm (closure/pnpm.go, chapter pnpm).
type PnpmLock struct {
	Integrity     []string // integrity of every packages entry that gives one (registry and tarball), as written, distinct
	Local         []string // directory paths and file: tarball paths of packages entries, as written (lockfile's directory)
	Remote        []string // keys of the git and remote tarball entries
	OS, CPU, Libc []string // values of the packages' os, cpu and libc fields, "!" removed, sorted, distinct
}

// PnpmInfo reads a pnpm-lock.yaml (lockfile 9.0) for PnpmLock.
func PnpmInfo(root, sub string) (PnpmLock, error) {
	var r PnpmLock
	base, err := common.Within(root, sub)
	if err != nil {
		return r, err
	}
	t, err := common.Text(filepath.Join(base, "pnpm-lock.yaml"))
	if err != nil {
		return r, err
	}
	v, err := readYAML(t)
	if err != nil {
		return r, err
	}
	d, err := common.IsDict(v, "pnpm-lock.yaml")
	if err != nil {
		return r, err
	}
	if d.Get("lockfileVersion") != "9.0" {
		return r, refusals("pnpm-lock.yaml of unexpected version %s", repr(d.Get("lockfileVersion")))
	}
	pk, err := common.IsDict(orEmpty(d.Get("packages")), "packages")
	if err != nil {
		return r, err
	}
	seen := map[string]bool{}
	plat := map[string]map[string]bool{"os": {}, "cpu": {}, "libc": {}}
	for _, k := range pk.Keys() {
		p, err := common.IsDict(pk.Get(k), k)
		if err != nil {
			return r, err
		}
		res, err := common.IsDict(p.Get("resolution"), "resolution of "+k)
		if err != nil {
			return r, err
		}
		if res.A("integrity") {
			s, ok := res.Get("integrity").(string)
			if !ok || s == "" {
				return r, refusals("pnpm-lock.yaml: unreadable integrity %s", k)
			}
			if !seen[s] {
				seen[s] = true
				r.Integrity = append(r.Integrity, s)
			}
		}
		switch tb, _ := res.Get("tarball").(string); {
		case res.Get("type") == "git":
			r.Remote = append(r.Remote, k)
		case res.Get("type") == "directory" || res.A("directory"):
			dir, ok := res.Get("directory").(string)
			if !ok {
				return r, refusals("pnpm-lock.yaml: unreadable directory %s", k)
			}
			r.Local = append(r.Local, dir)
		case res.A("tarball") && strings.HasPrefix(tb, "file:"):
			r.Local = append(r.Local, strings.TrimPrefix(tb, "file:"))
		case res.A("tarball"):
			r.Remote = append(r.Remote, k)
		}
		for f, m := range plat {
			var vs []any
			switch x := p.Get(f).(type) {
			case nil:
			case string:
				vs = []any{x}
			case []any:
				vs = x
			default:
				return r, refusals("pnpm-lock.yaml: unreadable %s of %s", f, k)
			}
			for _, x := range vs {
				s, ok := x.(string)
				s = strings.TrimPrefix(s, "!")
				if !ok || s == "" || strings.ContainsAny(s, ", ") {
					return r, refusals("pnpm-lock.yaml: unreadable %s of %s", f, k)
				}
				m[s] = true
			}
		}
	}
	keys := func(m map[string]bool) []string {
		var l []string
		for k := range m {
			l = append(l, k)
		}
		sort.Strings(l)
		return l
	}
	r.OS, r.CPU, r.Libc = keys(plat["os"]), keys(plat["cpu"]), keys(plat["libc"])
	return r, nil
}
