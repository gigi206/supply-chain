package lockfiles

import (
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/format/yamlstrict"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

var reYarnBerry = regexp.MustCompile(`(?m)^__metadata:`)

// HermetoBackend gives the name of the Hermeto 0.64.0 backend that reads a package of this type, "" for a type Hermeto does
// not read (chapter C2, cadrage-c6-c2.md; create_backend_annotation of each backend, read): the type itself, x-maven and x-uv
// for maven-lockfile and uv, yarn-classic for a yarn.lock v1 and yarn for yarn 2 and later (same choice as the reader).
func HermetoBackend(root, sub, typ string) string {
	switch typ {
	case "npm", "pnpm", "bundler", "cargo", "gomod", "pip", "rpm", "generic":
		return typ
	case "maven", "x-maven":
		return "x-maven"
	case "uv", "x-uv":
		return "x-uv"
	case "yarn":
		if d, err := common.Within(root, sub); err == nil {
			if t, err := common.Text(filepath.Join(d, "yarn.lock")); err == nil && !reYarnBerry.MatchString(t) {
				return "yarn-classic"
			}
		}
		return "yarn"
	}
	return ""
}

// yarn chooses yarn 1 or yarn 2 and later according to the lockfile.
func yarn(root, sub string, o Options) (LockData, error) {
	d, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(d, "yarn.lock"))
	if err != nil {
		return LockData{}, err
	}
	if reYarnBerry.MatchString(t) {
		return yarn2(root, sub, o)
	}
	return yarn1(root, sub, o)
}

// desc mirrors the oracle descriptor step (verrous/javascript.py): (name, scope) of a name@scope descriptor.
func desc(d string) (string, string) {
	if len(d) < 2 {
		return d, ""
	}
	i := strings.IndexByte(d[1:], '@')
	if i < 0 {
		return d, ""
	}
	return d[:i+1], d[i+2:]
}

// depsOf mirrors the oracle dependencies step (verrous/javascript.py): union of the sections (each must be an object).
func depsOf(p *value.Object, sections ...string) (*value.Object, error) {
	r := value.NewObject()
	for _, s := range sections {
		o, err := common.IsDict(orEmpty(p.Get(s)), s)
		if err != nil {
			return nil, err
		}
		for _, k := range o.Keys() {
			r.Set(k, o.Get(k))
		}
	}
	return r, nil
}

// strPy follows str(v) for a value read (the oracle's f-string).
func strPy(v any) string {
	if s, ok := v.(string); ok {
		return s
	}
	return pyrepr.Value(v)
}

// --- yarn 1 ---

type yarn1Block struct {
	descs  []string
	fields *value.Object
}

var (
	reV1Header = regexp.MustCompile(`(?m)^# yarn lockfile v1$`)
	reV1Descs  = regexp.MustCompile(`"(?:[^"\\]|\\.)*"|[^,"` + common.PyWhitespace + `][^,]*`)
	reV1Bare   = regexp.MustCompile(`^[^` + common.PyWhitespace + `"]+$`)
	reV1Field  = regexp.MustCompile(`^  ([^` + common.PyWhitespace + `]+)(?: (.+))?$`)
	reV1Sub    = regexp.MustCompile(`^    ("(?:[^"\\]|\\.)*"|[^` + common.PyWhitespace + `]+) (.+)$`)
)

func v1Str(x string) (any, error) {
	if strings.HasPrefix(x, `"`) {
		return common.ReadJSON(x)
	}
	if !reV1Bare.MatchString(x) {
		return nil, refusals("yarn.lock: %s", repr(x))
	}
	return x, nil
}

// readYarn1 mirrors the oracle yarn 1 reader (verrous/javascript.py): blocks (descriptors, fields).
func readYarn1(t string) ([]yarn1Block, error) {
	if !reV1Header.MatchString(t) {
		return nil, refusals("yarn.lock: v1 header missing")
	}
	var r []yarn1Block
	var cur, sub *value.Object
	for n, l := range strings.Split(t, "\n") {
		n++
		l = strings.TrimRight(l, "\r")
		if common.StripPy(l) == "" || strings.HasPrefix(l, "#") {
			continue
		}
		if !strings.HasPrefix(l, " ") {
			if !strings.HasSuffix(l, ":") {
				return nil, refusals("yarn.lock line %d", n)
			}
			var descs []string
			for _, x := range reV1Descs.FindAllString(l[:len(l)-1], -1) {
				v, err := v1Str(common.StripPy(x))
				if err != nil {
					return nil, err
				}
				s, ok := v.(string)
				if !ok {
					return nil, refusals("yarn.lock line %d", n)
				}
				descs = append(descs, s)
			}
			cur, sub = value.NewObject(), nil
			r = append(r, yarn1Block{descs, cur})
			continue
		}
		if cur == nil {
			return nil, refusals("yarn.lock line %d", n)
		}
		if m := reV1Field.FindStringSubmatch(l); m != nil {
			k := m[1]
			if m[2] == "" { // (.+) cannot be empty: group absent
				if !strings.HasSuffix(k, ":") || cur.A(k[:len(k)-1]) {
					return nil, refusals("yarn.lock line %d", n)
				}
				sub = value.NewObject()
				cur.Add(k[:len(k)-1], sub)
			} else {
				if cur.A(k) {
					return nil, refusals("yarn.lock line %d: duplicate field", n)
				}
				v, err := v1Str(m[2])
				if err != nil {
					return nil, err
				}
				sub = nil
				cur.Add(k, v)
			}
			continue
		}
		m := reV1Sub.FindStringSubmatch(l)
		if m == nil || sub == nil {
			return nil, refusals("yarn.lock line %d", n)
		}
		k, err := v1Str(m[1])
		if err != nil {
			return nil, err
		}
		ks, ok := k.(string)
		if !ok || sub.A(ks) {
			return nil, refusals("yarn.lock line %d", n)
		}
		v, err := v1Str(m[2])
		if err != nil {
			return nil, err
		}
		sub.Add(ks, v)
	}
	return r, nil
}

type jsSpace struct {
	pathname string
	pj       *value.Object
}

// jsSpaces mirrors the oracle workspaces step (verrous/javascript.py): declared workspaces (path, package.json).
func jsSpaces(base string, pj *value.Object) ([]jsSpace, error) {
	w := pj.Get("workspaces")
	if !value.Truthy(w) {
		w = []any{}
	}
	if o, ok := w.(*value.Object); ok {
		w = o.Get("packages")
		if !o.A("packages") {
			w = []any{}
		}
	}
	l, ok := w.([]any)
	if !ok {
		return nil, refusals("unexpected workspace: %s", repr(w))
	}
	var r []jsSpace
	for _, mv := range l {
		pattern, ok := mv.(string)
		if !ok || common.A(common.PosixParts(pattern), "..") || strings.HasPrefix(pattern, "/") {
			return nil, refusals("unexpected workspace: %s", repr(mv))
		}
		ds := common.Glob(base, pattern)
		common.SortPaths(ds)
		for _, d := range ds {
			f := filepath.Join(d, "package.json")
			if common.IsRegularFile(f) && !common.A(common.Parts(d), "node_modules") {
				o, err := fileDict(f, "package.json")
				if err != nil {
					return nil, err
				}
				r = append(r, jsSpace{common.PosixRelative(base, d), o})
			}
		}
	}
	return r, nil
}

func yarn1(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "yarn.lock"))
	if err != nil {
		return LockData{}, err
	}
	blocks, err := readYarn1(t)
	if err != nil {
		return LockData{}, err
	}
	pj, err := fileDict(filepath.Join(base, "package.json"), "package.json")
	if err != nil {
		return LockData{}, err
	}
	wsList, err := jsSpaces(base, pj)
	if err != nil {
		return LockData{}, err
	}
	byDesc := map[string]int{}
	for i, b := range blocks {
		for _, d := range b.descs {
			if _, ok := byDesc[d]; ok {
				return LockData{}, refusals("yarn.lock: duplicate descriptor %s", repr(d))
			}
			byDesc[d] = i
		}
	}
	gr := map[int][]int{}
	type link struct {
		to    int
		scope string
	}
	links := map[int][]link{}
	for i, b := range blocks {
		for _, s := range [][2]string{{"dependencies", Runtime}, {"optionalDependencies", Option}} {
			o, _ := b.fields.Get(s[0]).(*value.Object)
			for _, n := range o.Keys() {
				if j, ok := byDesc[n+"@"+strPy(o.Get(n))]; ok {
					gr[i] = append(gr[i], j)
					links[i] = append(links[i], link{j, s[1]})
				}
			}
		}
	}
	projects := append([]*value.Object{pj}, func() []*value.Object {
		var r []*value.Object
		for _, e := range wsList {
			r = append(r, e.pj)
		}
		return r
	}()...)
	var prod []int
	for _, p := range projects {
		ds, err := depsOf(p, "dependencies", "optionalDependencies")
		if err != nil {
			return LockData{}, err
		}
		for _, n := range ds.Keys() {
			if j, ok := byDesc[n+"@"+strPy(ds.Get(n))]; ok {
				prod = append(prod, j)
			}
		}
	}
	internals := map[string]bool{}
	for _, p := range projects {
		if s, ok := p.Get("name").(string); ok {
			internals[s] = true
		}
	}
	for _, p := range projects {
		ds, err := depsOf(p, "dependencies", "devDependencies", "optionalDependencies")
		if err != nil {
			return LockData{}, err
		}
		for _, n := range ds.Keys() {
			if _, ok := byDesc[n+"@"+strPy(ds.Get(n))]; !internals[n] && !ok {
				return LockData{}, refusals("yarn.lock does not match package.json: %s@%s", n, strPy(ds.Get(n)))
			}
		}
	}
	serving := common.Reached(gr, prod)
	var r []common.Entry
	var g graph
	locals := []string{subPath(sub)}
	for _, e := range wsList {
		locals = append(locals, subPath(sub, e.pathname))
	}
	var heads []Node
	for _, l := range locals {
		e, err := jsLocal(root, l)
		if err != nil {
			return LockData{}, err
		}
		if e != nil {
			r = append(r, *e)
			heads = append(heads, NodeOf(*e))
		}
	}
	blockNode := map[int]Node{}
	for i, b := range blocks {
		names := map[string]bool{}
		scopes := map[string]bool{}
		for _, d := range b.descs {
			n, scope := desc(d)
			if strings.HasPrefix(scope, "npm:") {
				n, _ = desc(scope[4:])
			}
			names[n] = true
			gp, _, _ := strings.Cut(scope, ":")
			scopes[gp] = true
		}
		if len(scopes) == 1 && scopes["link"] {
			for _, d := range b.descs {
				n, scope := desc(d)
				pathname := scope[5:]
				e, err := jsLocal(root, subPath(sub, pathname))
				if err != nil {
					return LockData{}, err
				}
				if e == nil {
					x, err := common.NewEntry("npm", n, nil, "local", common.Opts{URL: common.S(pathname)})
					if err != nil {
						return LockData{}, err
					}
					e = &x
				}
				if !serving[i] { // a link: block keeps the dev computed for the other blocks (cadrage-local-dev-js.md)
					e.Props = []string{"dev"}
				}
				r = append(r, *e)
				blockNode[i] = NodeOf(*e)
			}
			continue
		}
		if len(names) != 1 || !b.fields.A("version") || !b.fields.A("resolved") {
			return LockData{}, refusals("yarn.lock: unexpected entry %s", repr(b.descs))
		}
		var props []string
		if !serving[i] {
			props = []string{"dev"}
		}
		source, url, com, err := jsURL(b.fields.Get("resolved"))
		if err != nil {
			return LockData{}, err
		}
		var h common.Digests
		if b.fields.A("integrity") {
			s, ok := b.fields.Get("integrity").(string)
			if !ok {
				return LockData{}, refusals("yarn.lock: unreadable integrity")
			}
			if h, err = common.SRI(s); err != nil {
				return LockData{}, err
			}
		}
		res, _ := b.fields.Get("resolved").(string)
		_, end, _ := strings.Cut(res, "#")
		if source != "git" && common.IsCommit(end) {
			h = common.Digests{{Alg: "sha1", Hex: end}}.Merge(h)
		}
		var rawName string
		for k := range names {
			rawName = k
		}
		name, err := npmName(rawName)
		if err != nil {
			return LockData{}, err
		}
		ver := b.fields.Get("version")
		var e common.Entry
		if source == "git" {
			e, err = common.NewEntry("npm", name, ver, "git", common.Opts{Commit: com, Repo: common.S(url), Props: props})
		} else {
			var nameF any = name
			if source == "file" {
				f, err := common.Within(base, url)
				if err != nil {
					return LockData{}, err
				}
				if common.IsRegularFile(f) {
					n, _, err := common.ArchiveName(f)
					if err != nil {
						return LockData{}, err
					}
					if n != nil && *n != "" {
						nameF = *n
					}
				}
			}
			e, err = common.NewEntry("npm", nameF, ver, source, common.Opts{URL: common.S(url), Hashes: h, Props: props})
		}
		if err != nil {
			return LockData{}, err
		}
		e.Yarn1 = true // chapter yarn 1 by the real yarn (closure/yarn1.go)
		r = append(r, e)
		blockNode[i] = NodeOf(e)
	}
	// edges: project and workspaces to their declared dependencies, then between blocks
	for k, p := range projects {
		if k >= len(heads) {
			break
		}
		for _, s := range [][2]string{{"dependencies", Runtime}, {"devDependencies", Dev}, {"optionalDependencies", Option}} {
			o, _ := p.Get(s[0]).(*value.Object)
			for _, n := range o.Keys() {
				if j, ok := byDesc[n+"@"+strPy(o.Get(n))]; ok {
					if nv, ok := blockNode[j]; ok {
						g.attach(heads[k], nv, s[1])
					}
				}
			}
		}
	}
	for i := range blocks {
		for _, l := range links[i] {
			from, ok1 := blockNode[i]
			to, ok2 := blockNode[l.to]
			if ok1 && ok2 {
				g.attach(from, to, l.scope)
			}
		}
	}
	if len(heads) > 0 {
		g.head(heads[0])
	}
	return g.parsed(r), nil
}

// --- yarn 2 and later ---

var (
	reBerrySpace  = regexp.MustCompile(`^(.+?)@workspace:(.+)$`)
	rePatchBerry  = regexp.MustCompile(`^(.+?)@patch:([^#]+)#.*$`)
	reSemverPJ    = regexp.MustCompile(`^[\^~]?\p{Nd}[0-9A-Za-z.+\-]*$`)
	reCommitBerry = regexp.MustCompile(`#(?:.*&)?commit=([0-9a-f]{40})`)
	reFrom        = regexp.MustCompile(`locator=[^&]*?%40workspace%3A([^&]*)`)
	reChecksum    = regexp.MustCompile(`^(?:[0-9a-z]+/)?([0-9a-f]{128})$`)
	reHashLoc     = regexp.MustCompile(`#|::`)
)

func readYAML(t string) (any, error) {
	v, err := yamlstrict.Read(t)
	if err != nil {
		return nil, err
	}
	return v, nil
}

func yarnChecksum(c *value.Object) (common.Digests, error) {
	v := c.Get("checksum")
	if v == nil {
		return nil, nil
	}
	s, ok := v.(string)
	if !ok {
		return nil, refusals("yarn.lock: unreadable checksum %s", repr(v))
	}
	m := reChecksum.FindStringSubmatch(s)
	if m == nil {
		return nil, refusals("yarn.lock: unreadable checksum %s", repr(v))
	}
	return common.Digests{{Alg: "sha512", Hex: m[1]}}, nil
}

func fromBerry(ref string) string {
	if m := reFrom.FindStringSubmatch(ref); m != nil {
		return common.Unquote(m[1])
	}
	return "."
}

func yarn2(root, sub string, o Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	if f := filepath.Join(base, ".yarnrc.yml"); common.IsRegularFile(f) {
		t, err := common.Text(f)
		if err != nil {
			return LockData{}, err
		}
		v, err := readYAML(t)
		if err != nil {
			return LockData{}, err
		}
		rc, err := common.IsDict(orEmpty(v), ".yarnrc.yml")
		if err != nil {
			return LockData{}, err
		}
		if x := rc.Get("lockfileFilename"); x != nil && x != "yarn.lock" {
			return LockData{}, refusals("other lockfile declared in .yarnrc.yml: %s", repr(x))
		}
	}
	t, err := common.Text(filepath.Join(base, "yarn.lock"))
	if err != nil {
		return LockData{}, err
	}
	v, err := readYAML(t)
	if err != nil {
		return LockData{}, err
	}
	d, err := common.IsDict(v, "yarn.lock")
	if err != nil {
		return LockData{}, err
	}
	mv, _ := d.Remove("__metadata")
	meta, err := common.IsDict(mv, "__metadata")
	if err != nil {
		return LockData{}, err
	}
	switch meta.Get("version") {
	case "6", "7", "8", "9", "10":
	default:
		return LockData{}, refusals("yarn.lock of unexpected version %s", repr(meta.Get("version")))
	}
	fields := map[string]*value.Object{}
	resolution := map[string]string{}
	byDesc := map[string]string{}
	type wsList struct{ name, pathname string }
	spaces := map[string]wsList{}
	var spaceOrder []string
	for _, key := range d.Keys() {
		c, ok := d.Get(key).(*value.Object)
		if !ok {
			return LockData{}, refusals("yarn.lock: unexpected entry %s", repr(key))
		}
		fields[key] = c
		for _, x := range strings.Split(key, ", ") {
			if _, ok := byDesc[x]; ok {
				return LockData{}, refusals("yarn.lock: duplicate descriptor %s", repr(x))
			}
			byDesc[x] = key
		}
		res, _ := c.Get("resolution").(string)
		resolution[key] = res
		if m := reBerrySpace.FindStringSubmatch(res); m != nil {
			spaces[key] = wsList{m[1], m[2]}
			spaceOrder = append(spaceOrder, key)
		}
	}
	target := func(n, v string, e *wsList) (string, bool) {
		loc := ""
		if e != nil {
			loc = "::locator=" + common.Quote(e.name+"@workspace:"+e.pathname, ".-_")
		}
		for _, x := range []string{n + "@" + v, n + "@npm:" + v, n + "@" + v + loc} {
			if k, ok := byDesc[x]; ok {
				return k, true
			}
		}
		return "", false
	}
	gr := map[any][]any{}
	deps := map[string][][2]string{} // declared edges: (target, scope)
	for _, key := range d.Keys() {
		o, ok := orEmpty(fields[key].Get("dependencies")).(*value.Object)
		if !ok {
			return LockData{}, refusals("yarn.lock: unreadable dependencies of %s", repr(key))
		}
		for _, n := range o.Keys() {
			if k, ok := target(n, strPy(o.Get(n)), nil); ok {
				gr[key] = append(gr[key], k)
				deps[key] = append(deps[key], [2]string{k, Runtime})
			}
		}
	}
	byName := map[string][]string{}
	for _, key := range d.Keys() {
		n, _ := desc(resolution[key])
		byName[n] = append(byName[n], key)
	}
	patchOf := map[string]string{}
	for _, key := range d.Keys() {
		c := fields[key]
		if _, ok := spaces[key]; !ok {
			p, _ := orEmpty(c.Get("peerDependencies")).(*value.Object)
			for _, n := range p.Keys() {
				for _, k := range byName[n] {
					gr[key] = append(gr[key], k)
				}
			}
		}
		if m := rePatchBerry.FindStringSubmatch(resolution[key]); m != nil {
			bn, bv := desc(common.Unquote(m[2]))
			for _, k := range d.Keys() {
				if fields[k].Get("resolution") == bn+"@"+bv {
					gr[key] = append(gr[key], k)
					if _, ok := patchOf[key]; !ok {
						patchOf[key] = k
					}
				}
			}
		}
	}
	type per struct{ key, name string }
	var perList []per
	for _, key := range spaceOrder {
		e := spaces[key]
		dd, err := common.Within(base, e.pathname)
		if err != nil {
			return LockData{}, err
		}
		pj, err := fileDict(filepath.Join(dd, "package.json"), "package.json")
		if err != nil {
			return LockData{}, err
		}
		devs := map[string]bool{}
		if o, ok := orEmpty(pj.Get("devDependencies")).(*value.Object); ok {
			for _, k := range o.Keys() {
				devs[k] = true
			}
		}
		if o, ok := orEmpty(pj.Get("dependencies")).(*value.Object); ok {
			for _, k := range o.Keys() {
				delete(devs, k)
			}
		}
		dep, _ := orEmpty(fields[key].Get("dependencies")).(*value.Object)
		wanted, err := depsOf(pj, "optionalDependencies", "devDependencies", "dependencies")
		if err != nil {
			return LockData{}, err
		}
		if diff := difference(wanted.Keys(), dep.Keys()); len(diff) > 0 {
			if len(diff) > 3 {
				diff = diff[:3]
			}
			return LockData{}, refusals("yarn.lock does not match package.json: %s %s", e.pathname, repr(diff))
		}
		for _, n := range wanted.Keys() {
			vs, ok := wanted.Get(n).(string)
			if !ok {
				return LockData{}, refusals("yarn.lock does not match package.json: %s %s", e.pathname, n)
			}
			if reSemverPJ.MatchString(vs) {
				if x := dep.Get(n); x != vs && x != "npm:"+vs {
					return LockData{}, refusals("yarn.lock does not match package.json: %s %s@%s", e.pathname, n, vs)
				}
			}
		}
		var run, dv []any
		deps[key] = nil
		for _, n := range dep.Keys() {
			k, ok := target(n, strPy(dep.Get(n)), &e)
			if !ok {
				continue
			}
			if devs[n] {
				dv = append(dv, k)
				deps[key] = append(deps[key], [2]string{k, Dev})
			} else {
				run = append(run, k)
				deps[key] = append(deps[key], [2]string{k, Runtime})
			}
		}
		gr[key] = run
		gr[[2]string{"dev", key}] = dv
		perList = append(perList, per{key, e.name})
	}
	var kept []any
	if o.AWorkspaces {
		picked := map[string]bool{}
		for _, w := range o.Workspaces {
			picked[w] = true
		}
		for _, p := range perList {
			if picked[p.name] {
				kept = append(kept, p.key)
			}
		}
		if len(kept) != len(picked) {
			return LockData{}, refusals("unknown workspace: %s", repr(o.Workspaces))
		}
	} else {
		for _, p := range perList {
			kept = append(kept, p.key)
		}
	}
	// a workspace kept by the option (all of them without it) is a project and never dev; one the option leaves out but the
	// kept ones reach is a dependency, dev when only devDependencies reach it, as in Hermeto (owner's answer of 06/12,
	// cadrage-yarn-workspaces.md)
	keptSet := map[string]bool{}
	for _, k := range kept {
		keptSet[k.(string)] = true
	}
	prod := common.Reached(gr, kept)
	allStart := append([]any(nil), kept...)
	for _, c := range kept {
		allStart = append(allStart, [2]string{"dev", c.(string)})
	}
	whole := common.Reached(gr, allStart)
	var r []common.Entry
	node := map[string]Node{}
	var g graph
	for _, key := range d.Keys() {
		c := fields[key]
		res, ok1 := c.Get("resolution").(string)
		ver, ok2 := c.Get("version").(string)
		if !ok1 || !ok2 {
			return LockData{}, refusals("yarn.lock: unexpected entry %s", repr(key))
		}
		if o.AWorkspaces && !whole[key] {
			continue
		}
		name, ref := desc(res)
		var props []string
		if !prod[key] {
			props = []string{"dev"}
		}
		kind, _, _ := strings.Cut(ref, ":")
		var e common.Entry
		var err error
		switch {
		case kind == "workspace":
			x, err := jsLocal(root, subPath(sub, ref[10:]))
			if err != nil {
				return LockData{}, err
			}
			if x == nil {
				y, err := common.NewEntry("npm", name, nil, "local", common.Opts{URL: common.S(ref[10:])})
				if err != nil {
					return LockData{}, err
				}
				x = &y
			}
			e = *x
			if _, ok := spaces[key]; ok && spaces[key].pathname == "." {
				g.head(NodeOf(e))
			}
			if !keptSet[key] && len(props) > 0 && !common.A(e.Props, "dev") {
				e.Props = append(append([]string(nil), e.Props...), "dev")
			}
		case kind == "patch":
			continue
		case kind == "link" || kind == "portal":
			before, _, _ := strings.Cut(ref[len(kind)+1:], "::")
			pathname := common.Unquote(before)
			x, err := jsLocal(base, subPath(fromBerry(ref), pathname))
			if err != nil {
				return LockData{}, err
			}
			if x == nil {
				y, err := common.NewEntry("npm", name, nil, "local", common.Opts{URL: common.S(pathname)})
				if err != nil {
					return LockData{}, err
				}
				x = &y
			}
			e = *x
			e.Props = props // link: and portal: keep the dev computed for the other entries (cadrage-local-dev-js.md)
		case kind == "file":
			pathname := common.Unquote(reHashLoc.Split(ref[5:], 2)[0])
			p := subPath(fromBerry(ref), pathname)
			f, err := common.Within(base, p)
			if err != nil {
				return LockData{}, err
			}
			if common.IsDirectory(f) {
				x, err := jsLocal(base, p)
				if err != nil {
					return LockData{}, err
				}
				if x == nil {
					y, err := common.NewEntry("npm", name, ver, "local", common.Opts{URL: common.S(p)})
					if err != nil {
						return LockData{}, err
					}
					x = &y
				}
				e = *x
				e.Props = props // file: on a directory, as link: and portal:
			} else {
				var n, v *string
				if common.IsRegularFile(f) {
					if n, v, err = common.ArchiveName(f); err != nil {
						return LockData{}, err
					}
				}
				var nn any = name
				if n != nil && *n != "" {
					nn = *n
				}
				var vv any = ver
				if v != nil && *v != "" {
					vv = *v
				}
				h, err := yarnChecksum(c)
				if err != nil {
					return LockData{}, err
				}
				e, err = common.NewEntry("npm", nn, vv, "file", common.Opts{URL: common.S(p), Hashes: h, Props: props, Form: common.S(common.YarnZip)})
				if err != nil {
					return LockData{}, err
				}
			}
		case kind == "npm":
			v, rest, _ := strings.Cut(ref[4:], "::")
			if v != ver || (rest != "" && !strings.HasPrefix(rest, "__archiveUrl=")) {
				return LockData{}, refusals("yarn.lock: unexpected resolution %s", repr(res))
			}
			var pattern *string
			if !value.Truthy(c.Get("checksum")) && value.Truthy(c.Get("conditions")) {
				pattern = common.S("no digest, conditional package")
			}
			n, err := npmName(name)
			if err != nil {
				return LockData{}, err
			}
			h, err := yarnChecksum(c)
			if err != nil {
				return LockData{}, err
			}
			var url *string
			if len(rest) > 13 {
				if u := common.Unquote(rest[13:]); u != "" {
					url = &u
				}
			}
			e, err = common.NewEntry("npm", n, ver, "registry", common.Opts{URL: url, Hashes: h, Props: props, Pattern: pattern, Form: common.S(common.YarnZip)})
			if err != nil {
				return LockData{}, err
			}
		case kind == "https" || kind == "http" || kind == "git" || kind == "git+ssh" || kind == "git+https" || kind == "ssh" || strings.HasPrefix(ref, "git@"):
			if m := reCommitBerry.FindStringSubmatch(ref); m != nil {
				repo, _, _ := strings.Cut(ref, "#")
				e, err = common.NewEntry("npm", name, ver, "git", common.Opts{Commit: common.S(m[1]), Repo: common.S(repo), Props: props})
			} else {
				source, url, com, err2 := jsURL(ref)
				if err2 != nil {
					return LockData{}, err2
				}
				h, err2 := yarnChecksum(c)
				if err2 != nil {
					return LockData{}, err2
				}
				e, err = common.NewEntry("npm", name, ver, source, common.Opts{URL: common.S(url), Commit: com, Hashes: h, Props: props, Form: common.S(common.YarnZip)})
			}
			if err != nil {
				return LockData{}, err
			}
		default:
			return LockData{}, refusals("yarn.lock: unexpected protocol %s", repr(res))
		}
		r = append(r, e)
		node[key] = NodeOf(e)
	}
	for p, b := range patchOf {
		if n, ok := node[b]; ok {
			node[p] = n
		}
	}
	keys := d.Keys()
	for _, key := range keys {
		from, ok := node[key]
		if !ok {
			continue
		}
		for _, x := range deps[key] {
			if to, ok := node[x[0]]; ok {
				g.attach(from, to, x[1])
			}
		}
	}
	return g.parsed(r), nil
}

// difference renvoie sorted(set(a) ^ set(b)).
func difference(a, b []string) []string {
	ea, eb := map[string]bool{}, map[string]bool{}
	for _, x := range a {
		ea[x] = true
	}
	for _, x := range b {
		eb[x] = true
	}
	var r []string
	for x := range ea {
		if !eb[x] {
			r = append(r, x)
		}
	}
	for x := range eb {
		if !ea[x] {
			r = append(r, x)
		}
	}
	sort.Strings(r)
	return r
}
