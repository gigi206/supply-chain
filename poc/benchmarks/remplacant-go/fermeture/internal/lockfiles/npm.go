package lockfiles

import (
	"path/filepath"
	"regexp"
	"strings"

	"closure/internal/common"
	"closure/internal/value"
)

// Known JavaScript registries: an archive coming from one is "registre", otherwise "url".
var jsRegistries = map[string]bool{"registry.npmjs.org": true, "registry.yarnpkg.com": true, "npm.jsr.io": true}

// The oracle's "9-~" is not a range in Python: "-" is literal there.
var reNpmName = regexp.MustCompile(`^(?:@[a-z0-9~_.][a-z0-9\-~_.]*/)?[a-zA-Z0-9~_.\-]+$`)

var reGitCommitEnd = regexp.MustCompile(`\.git#[0-9a-f]{40}$`)

// jsURL mirrors the oracle JavaScript URL step (verrous/javascript.py): (source, address, commit).
func jsURL(u any) (string, string, *string, error) {
	s, ok := u.(string)
	if !ok {
		return "", "", nil, refusals("unreadable resolved: %s", repr(u))
	}
	if strings.HasPrefix(s, "git+") || strings.HasPrefix(s, "git:") || strings.HasPrefix(s, "git@") || reGitCommitEnd.MatchString(s) {
		repo, com, _ := strings.Cut(s, "#")
		var c *string
		if com != "" {
			c = &com
		}
		return "git", strings.TrimPrefix(repo, "git+"), c, nil
	}
	if strings.HasPrefix(s, "file:") || strings.HasPrefix(s, "./") || strings.HasPrefix(s, "../") {
		p, _, _ := strings.Cut(strings.TrimPrefix(s, "file:"), "#")
		return "file", p, nil, nil
	}
	a := common.URLSplit(s)
	if (a.Scheme != "https" && a.Scheme != "http") || a.Host() == "" || a.AUser() {
		return "", "", nil, refusals("unexpected URL: %s", repr(s))
	}
	without, _, _ := strings.Cut(s, "#")
	if jsRegistries[a.Host()] {
		return "registry", without, nil, nil
	}
	return "url", without, nil, nil
}

// JSURL is jsURL for the npm download by npm (closure/npm.go): (source, address, commit).
func JSURL(u any) (string, string, *string, error) {
	return jsURL(u)
}

func npmName(n any) (string, error) {
	s, ok := n.(string)
	if !ok || !reNpmName.MatchString(s) {
		return "", refusals("unreadable npm name: %s", repr(n))
	}
	return s, nil
}

// jsLocal mirrors the oracle local-package step (verrous/javascript.py): internal package according to its package.json (no name: nothing).
func jsLocal(root, sub string) (*common.Entry, error) {
	f, err := common.Within(root, common.Join(sub, "package.json"))
	if err != nil {
		return nil, err
	}
	if !common.IsRegularFile(f) {
		return nil, nil
	}
	d, err := fileDict(f, "package.json")
	if err != nil {
		return nil, err
	}
	if !value.Truthy(d.Get("name")) {
		return nil, nil
	}
	e, err := common.NewEntry("npm", d.Get("name"), d.Get("version"), "local", common.Opts{URL: common.S(sub)})
	if err != nil {
		return nil, err
	}
	return &e, nil
}

// subPath follows str(PurePosixPath(sub) / path): "." removed, no trailing "/".
func subPath(sub string, others ...string) string {
	p := append(common.PosixParts(sub), []string{}...)
	for _, a := range others {
		if strings.HasPrefix(a, "/") {
			p = nil
		}
		p = append(p, common.PosixParts(a)...)
	}
	if len(p) == 0 {
		if strings.HasPrefix(sub, "/") {
			return "/"
		}
		return "."
	}
	r := strings.Join(p, "/")
	if strings.HasPrefix(sub, "/") {
		r = "/" + r
	}
	return r
}

var depSections = []string{"dependencies", "devDependencies", "optionalDependencies"}

// npm mirrors the npm reader of verrous/javascript.py (lockfile v2 and v3). Edges: node_modules resolution, as npm does it.
func npm(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	f := filepath.Join(base, "npm-shrinkwrap.json")
	if !common.IsRegularFile(f) {
		f = filepath.Join(base, "package-lock.json")
	}
	d, err := fileDict(f, "package-lock.json")
	if err != nil {
		return LockData{}, err
	}
	packages, ok := d.Get("packages").(*value.Object)
	lv := d.Get("lockfileVersion")
	if !(value.EqualInt(lv, 2) || value.EqualInt(lv, 3)) || !ok {
		return LockData{}, refusals("npm lockfile of unexpected version %s", repr(lv))
	}
	var r []common.Entry
	nodes := map[string]Node{}
	for _, pathname := range packages.Keys() {
		p, err := common.IsDict(packages.Get(pathname), pathname)
		if err != nil {
			return LockData{}, err
		}
		if !common.A(strings.Split(pathname, "/"), "node_modules") {
			c := pathname
			if c == "" {
				c = "."
			}
			dd, err := common.Within(base, c)
			if err != nil {
				return LockData{}, err
			}
			fp := filepath.Join(dd, "package.json")
			if !common.IsRegularFile(fp) {
				return LockData{}, refusals("package-lock.json: %s without package.json", c)
			}
			pj, err := fileDict(fp, "package.json")
			if err != nil {
				return LockData{}, err
			}
			for _, s := range depSections {
				if !value.Equal(orEmpty(pj.Get(s)), orEmpty(p.Get(s))) {
					return LockData{}, refusals("package-lock.json does not match package.json: %s %s", c, s)
				}
			}
		}
		if !strings.Contains(pathname, "node_modules/") && !strings.HasPrefix(pathname, "node_modules") {
			var name any = p.Get("name")
			if !value.Truthy(name) {
				if pathname != "" {
					name = pathname[strings.LastIndex(pathname, "/")+1:]
				} else {
					name = d.Get("name")
				}
			}
			n, err := npmName(name)
			if err != nil {
				return LockData{}, err
			}
			u := pathname
			if u == "" {
				u = "."
			}
			var props []string // a local package taken as a dependency keeps npm's dev flag (cadrage-local-dev-js.md); never the root
			if b, _ := p.Get("dev").(bool); b && pathname != "" {
				props = []string{"dev"}
			}
			e, err := common.NewEntry("npm", n, p.Get("version"), "local", common.Opts{URL: common.S(u), Props: props})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
			nodes[pathname] = NodeOf(e)
			continue
		}
		if b, _ := p.Get("link").(bool); b {
			target := p.Get("resolved")
			cs, ok := target.(string)
			if !ok || !packages.A(cs) {
				return LockData{}, refusals("npm link without a target in the lockfile: %s -> %s", pathname, repr(target))
			}
			continue
		}
		var rawName any = p.Get("name")
		if !value.Truthy(rawName) {
			i := strings.LastIndex(pathname, "node_modules/")
			rawName = pathname[i+len("node_modules/"):]
		}
		name, err := npmName(rawName)
		if err != nil {
			return LockData{}, err
		}
		var props []string
		if b, _ := p.Get("dev").(bool); b {
			props = []string{"dev"}
		}
		if b, _ := p.Get("inBundle").(bool); b && !p.A("resolved") {
			e, err := common.NewEntry("npm", name, p.Get("version"), "registry",
				common.Opts{Props: append(props, "bundled"), Pattern: common.S(common.Embedded)})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
			nodes[pathname] = NodeOf(e)
			continue
		}
		var h common.Digests
		if p.A("integrity") {
			s, ok := p.Get("integrity").(string)
			if !ok {
				return LockData{}, refusals("unreadable integrity: %s", pathname)
			}
			if h, err = common.SRI(s); err != nil {
				return LockData{}, err
			}
		}
		if !p.A("resolved") {
			return LockData{}, refusals("package without a URL: %s", pathname)
		}
		source, url, com, err := jsURL(p.Get("resolved"))
		if err != nil {
			return LockData{}, err
		}
		var e common.Entry
		if source == "git" {
			e, err = common.NewEntry("npm", name, p.Get("version"), "git", common.Opts{Commit: com, Repo: common.S(url), Props: props})
		} else {
			e, err = common.NewEntry("npm", name, p.Get("version"), source, common.Opts{URL: common.S(url), Hashes: h, Props: props})
		}
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
		nodes[pathname] = NodeOf(e)
	}
	return LockData{Entries: r}.with(npmEdges(packages, nodes)), nil
}

func (l LockData) with(g graph) LockData {
	l.Edges, l.Heads = g.edges, g.heads
	return l
}

// npmEdges: for each package in the lockfile, each declared dependency is resolved as npm does it (the package's
// node_modules, then those of the parent directories). Workspace links are followed. A dependency not found
// (optional and not installed, other platform) has no edge.
func npmEdges(packages *value.Object, nodes map[string]Node) graph {
	var g graph
	target := func(pathname string) (string, bool) {
		for i := 0; i < 8; i++ {
			p, ok := packages.Get(pathname).(*value.Object)
			if !ok {
				return "", false
			}
			if b, _ := p.Get("link").(bool); !b {
				return pathname, true
			}
			pathname, _ = p.Get("resolved").(string)
		}
		return "", false
	}
	find := func(since, name string) (string, bool) {
		cur := since
		for {
			cand := "node_modules/" + name
			if cur != "" {
				cand = cur + "/node_modules/" + name
			}
			if packages.A(cand) {
				return target(cand)
			}
			if cur == "" {
				return "", false
			}
			i := strings.LastIndex(cur, "node_modules/")
			if i < 0 {
				cur = ""
			} else {
				cur = strings.TrimSuffix(cur[:i], "/")
			}
		}
	}
	for _, pathname := range packages.Keys() {
		from, ok := nodes[pathname]
		if !ok {
			continue
		}
		p, _ := packages.Get(pathname).(*value.Object)
		internal := !strings.Contains(pathname, "node_modules/") && !strings.HasPrefix(pathname, "node_modules")
		if internal && pathname == "" {
			g.head(from)
		}
		sections := [][2]string{{"dependencies", Runtime}, {"optionalDependencies", Option}, {"peerDependencies", Pair}}
		if internal {
			sections = append(sections, [2]string{"devDependencies", Dev})
		}
		meta, _ := p.Get("peerDependenciesMeta").(*value.Object)
		for _, s := range sections {
			deps, _ := p.Get(s[0]).(*value.Object)
			for _, n := range deps.Keys() {
				to, ok := find(pathname, n)
				if !ok {
					continue
				}
				nv, ok := nodes[to]
				if !ok {
					continue
				}
				scope := s[1]
				if s[0] == "peerDependencies" {
					if m, _ := meta.Get(n).(*value.Object); m != nil {
						if b, _ := m.Get("optional").(bool); b {
							scope = Option
						}
					}
				}
				g.attach(from, nv, scope)
			}
		}
	}
	return g
}
