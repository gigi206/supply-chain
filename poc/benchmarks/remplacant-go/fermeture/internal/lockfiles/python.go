package lockfiles

import (
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/format/tomlstrict"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

// Requirements options allowed on a line (the others are refused).
var inlineOptions = map[string]bool{"--index-url": true, "-i": true, "--extra-index-url": true, "--trusted-host": true,
	"--no-binary": true, "--only-binary": true, "--prefer-binary": true, "--pre": true, "--require-hashes": true,
	"--no-index": true, "--use-feature": true}

const pyName = `[A-Za-z0-9](?:[A-Za-z0-9._\-]*[A-Za-z0-9])?`

var (
	reComment   = regexp.MustCompile(`(^|[` + common.PyWhitespace + `])#.*$`)
	reHashOpt   = regexp.MustCompile(`[` + common.PyWhitespace + `]--hash[= ]([^` + common.PyWhitespace + `]+)`)
	reHashExtra = regexp.MustCompile(`[` + common.PyWhitespace + `]--hash[= ][^` + common.PyWhitespace + `]+`)
	reScheme    = regexp.MustCompile(`://`)
	rePinned    = regexp.MustCompile(`^(` + pyName + `)[` + common.PyWhitespace + `]*(?:\[[^\]]*\])?[` + common.PyWhitespace + `]*===?[` + common.PyWhitespace + `]*([A-Za-z0-9][A-Za-z0-9.!+_\-]*)$`)
	reAt        = regexp.MustCompile(`^(` + pyName + `)[` + common.PyWhitespace + `]*(?:\[[^\]]*\])?[` + common.PyWhitespace + `]*@[` + common.PyWhitespace + `]*([^` + common.PyWhitespace + `]+)$`)
	reGitPy     = regexp.MustCompile(`^git\+([a-z]+://[^@#]+(?:@[^@#/]+/[^@#]+)?)@([0-9a-f]{40})(?:#.*)?$`)
	reEgg       = regexp.MustCompile(`#(?:.*&)?egg=([^&\[]+)`)
	reIndex     = regexp.MustCompile(`^(?:--index-url|-i)[= ][` + common.PyWhitespace + `]*([^` + common.PyWhitespace + `]+)`)
	reIncluded  = regexp.MustCompile(`^(?:-r|--requirement)[= ]?[` + common.PyWhitespace + `]*([^` + common.PyWhitespace + `]+)$`)
	reOption    = regexp.MustCompile(`[= ]`)
	reGitUV     = regexp.MustCompile(`^([^#?]+)(?:\?[^#]*)?#([0-9a-f]{40})$`)
)

// readTOML reads strict TOML (cargo, uv, poetry, pyproject).
func readTOML(t string) (*value.Object, error) {
	d, err := tomlstrict.Read(t)
	if err != nil {
		return nil, refusals("unreadable TOML: %v", err)
	}
	return d, nil
}

// reqLines mirrors the oracle requirements lines step (verrous/python.py): continuations joined, comments removed.
func reqLines(t string) ([]string, error) {
	var r []string
	cur := ""
	for _, l := range strings.Split(strings.ReplaceAll(t, "\r\n", "\n"), "\n") {
		if strings.HasPrefix(common.StripPy(l), "#") && cur == "" {
			continue
		}
		if loc := reComment.FindStringIndex(l); loc != nil {
			l = l[:loc[0]] + l[loc[1]:]
		}
		if strings.HasSuffix(l, `\`) {
			cur += l[:len(l)-1] + " "
			continue
		}
		cur += l
		if s := common.StripPy(cur); s != "" {
			r = append(r, s)
		}
		cur = ""
	}
	if common.StripPy(cur) != "" {
		return nil, refusals("requirements: continuation without a following line")
	}
	return r, nil
}

// digestPair keeps the digests of a requirement: algorithm as written, values in order of arrival.
type digestPair struct {
	alg string
	vs  []string
}

type reqDigests []digestPair

func (h reqDigests) add(alg, v string) (reqDigests, error) {
	if _, err := common.HexDigest(alg, v); err != nil {
		return nil, err
	}
	for i := range h {
		if h[i].alg == alg {
			if !common.A(h[i].vs, v) {
				h[i].vs = append(h[i].vs, v)
			}
			return h, nil
		}
	}
	return append(h, digestPair{alg, []string{v}}), nil
}

// requirement mirrors the oracle requirement step (verrous/python.py): one requirements line into its entries.
func requirement(l string, props []string, index *string) ([]common.Entry, error) {
	var h reqDigests
	var err error
	hs := reHashOpt.FindAllStringSubmatch(l, -1)
	body := common.StripPy(reHashExtra.ReplaceAllString(l, ""))
	switch {
	case strings.Contains(body, " ;"):
		body, _, _ = strings.Cut(body, " ;")
	case !reScheme.MatchString(body):
		body, _, _ = strings.Cut(body, ";")
	}
	body = common.StripPy(body)
	for _, x := range hs {
		alg, v, _ := strings.Cut(x[1], ":")
		if h, err = h.add(alg, v); err != nil {
			return nil, err
		}
	}
	if m := rePinned.FindStringSubmatch(body); m != nil {
		var r []common.Entry
		sortBy := append(reqDigests(nil), h...)
		sort.Slice(sortBy, func(i, j int) bool { return sortBy[i].alg < sortBy[j].alg })
		for _, p := range sortBy {
			vs := append([]string(nil), p.vs...)
			sort.Strings(vs)
			for _, v := range vs {
				e, err := common.NewEntry("pypi", common.PypiName(m[1]), m[2], "registry",
					common.Opts{Hashes: common.Digests{{Alg: p.alg, Hex: v}}, Props: props, URL: index})
				if err != nil {
					return nil, err
				}
				r = append(r, e)
			}
		}
		if len(r) > 0 {
			return r, nil
		}
		e, err := common.NewEntry("pypi", common.PypiName(m[1]), m[2], "registry", common.Opts{Props: props, URL: index})
		if err != nil {
			return nil, err
		}
		return []common.Entry{e}, nil
	}
	name, u := "", body
	if m := reAt.FindStringSubmatch(body); m != nil {
		name, u = m[1], m[2]
	}
	if strings.HasPrefix(u, "git+") {
		m := reGitPy.FindStringSubmatch(u)
		if m == nil {
			return nil, refusals("git dependency without a full commit: %s", repr(u))
		}
		if name == "" {
			if e := reEgg.FindStringSubmatch(u); e != nil {
				name = e[1]
			}
		}
		if name == "" {
			return nil, refusals("git dependency without a name: %s", repr(u))
		}
		e, err := common.NewEntry("pypi", common.PypiName(name), nil, "git", common.Opts{Commit: common.S(m[2]), Repo: common.S(m[1]), Props: props})
		if err != nil {
			return nil, err
		}
		return []common.Entry{e}, nil
	}
	p := common.URLSplit(u)
	if (p.Scheme == "http" || p.Scheme == "https") && p.Host() != "" {
		frag := value.NewObject()
		for _, x := range strings.Split(p.Fragment, "&") {
			if k, v, ok := strings.Cut(x, "="); ok {
				frag.Set(k, v)
			}
		}
		if name == "" && frag.A("egg") {
			name, _, _ = strings.Cut(frag.Get("egg").(string), "[")
		}
		if name == "" {
			return nil, refusals("URL without a name: %s", repr(u))
		}
		for _, alg := range []string{"sha256", "sha512", "cachito_hash"} {
			if frag.A(alg) {
				fv := frag.Get(alg).(string)
				a, v := alg, fv
				if x, y, ok := strings.Cut(fv, ":"); ok {
					a, v = x, y
				}
				if h, err = h.add(a, v); err != nil {
					return nil, err
				}
			}
		}
		total, several := 0, false
		for _, x := range h {
			total += len(x.vs)
			several = several || len(x.vs) > 1
		}
		if total > 1 && several {
			return nil, refusals("URL with several digests: %s", repr(u))
		}
		var digs common.Digests
		for _, x := range h {
			digs = append(digs, common.Digest{Alg: x.alg, Hex: x.vs[0]})
		}
		without, _, _ := strings.Cut(u, "#")
		e, err := common.NewEntry("pypi", common.PypiName(name), nil, "url", common.Opts{URL: common.S(without), Hashes: digs, Props: props})
		if err != nil {
			return nil, err
		}
		return []common.Entry{e}, nil
	}
	return nil, refusals("unpinned requirement or local path: %s", repr(pyrepr.Truncated(l, 120)))
}

// requirements mirrors the requirements reader of verrous/python.py: includes followed, loops refused.
func requirements(base, f string, props []string, seen map[string]bool) ([]common.Entry, error) {
	p, err := common.Within(base, f)
	if err != nil {
		return nil, err
	}
	if seen[p] {
		return nil, refusals("requirements: circular inclusion %s", f)
	}
	seen[p] = true
	t, err := common.Text(p)
	if err != nil {
		return nil, err
	}
	lines, err := reqLines(t)
	if err != nil {
		return nil, err
	}
	var index *string
	for _, l := range lines {
		if m := reIndex.FindStringSubmatch(l); m != nil {
			index = common.S(m[1])
		}
	}
	var r []common.Entry
	for _, l := range lines {
		if m := reIncluded.FindStringSubmatch(l); m != nil {
			// (p.parent / included).relative_to(base): lexical, ".." kept until the in-base check
			joined, b := common.Join(filepath.Dir(p), m[1]), common.Resolve(base)
			if !strings.HasPrefix(joined, b+"/") {
				return nil, refusals("requirements: inclusion outside the sources %s", m[1])
			}
			rel := joined[len(b)+1:]
			x, err := requirements(base, rel, props, seen)
			if err != nil {
				return nil, err
			}
			r = append(r, x...)
		} else if strings.HasPrefix(l, "-") {
			if !inlineOptions[reOption.Split(l, 2)[0]] {
				return nil, refusals("requirements: unexpected option %s", repr(l))
			}
		} else {
			x, err := requirement(l, props, index)
			if err != nil {
				return nil, err
			}
			r = append(r, x...)
		}
	}
	return r, nil
}

// pyProject mirrors the oracle pyproject step (verrous/python.py): the project's package according to pyproject.toml.
func pyProject(base, sub string) ([]common.Entry, error) {
	f := filepath.Join(base, "pyproject.toml")
	if !common.IsRegularFile(f) {
		return nil, nil
	}
	t, err := common.Text(f)
	if err != nil {
		return nil, err
	}
	d, err := readTOML(t)
	if err != nil {
		return nil, err
	}
	p, ok := orEmpty(d.Get("project")).(*value.Object)
	if !ok {
		return nil, refusals("pyproject.toml: unreadable project")
	}
	n, ok := p.Get("name").(string)
	if !value.Truthy(p.Get("name")) {
		return nil, nil
	}
	if !ok {
		return nil, refusals("pyproject.toml: unreadable name")
	}
	var v any
	if s, ok := p.Get("version").(string); ok {
		v = s
	}
	e, err := common.NewEntry("pypi", common.PypiName(n), v, "local", common.Opts{URL: common.S(sub)})
	if err != nil {
		return nil, err
	}
	return []common.Entry{e}, nil
}

func pip(root, sub string, o Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	files := o.RequirementsFiles
	if !o.AReqFiles {
		files = nil
		if common.IsRegularFile(filepath.Join(base, "requirements.txt")) {
			files = []string{"requirements.txt"}
		}
	}
	build := o.RequirementsBuildFiles
	if !o.AReqBuild {
		build = nil
		if common.IsRegularFile(filepath.Join(base, "requirements-build.txt")) {
			build = []string{"requirements-build.txt"}
		}
	}
	r, err := pyProject(base, sub)
	if err != nil {
		return LockData{}, err
	}
	var g graph
	if len(r) > 0 {
		g.head(NodeOf(r[0]))
	}
	for _, f := range files {
		x, err := requirements(base, f, nil, map[string]bool{})
		if err != nil {
			return LockData{}, err
		}
		r = append(r, x...)
	}
	for _, f := range build {
		x, err := requirements(base, f, []string{"build"}, map[string]bool{})
		if err != nil {
			return LockData{}, err
		}
		r = append(r, x...)
	}
	return g.parsed(r), nil
}

// uvDigest mirrors the oracle's uv digest lambda (verrous/python.py) and uv's hex conversion.
func uvDigest(x *value.Object) (common.Digests, error) {
	if !x.A("hash") {
		return nil, nil
	}
	s, ok := x.Get("hash").(string)
	a, v, ok2 := strings.Cut(s, ":")
	if !ok || !ok2 {
		return nil, refusals("uv.lock: unreadable digest %s", repr(x.Get("hash")))
	}
	return common.HexDigest(a, v)
}

var uvKinds = []string{"registry", "git", "url", "path", "editable", "virtual", "directory"}

func uv(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "uv.lock"))
	if err != nil {
		return LockData{}, err
	}
	d, err := readTOML(t)
	if err != nil {
		return LockData{}, err
	}
	if !value.EqualInt(d.Get("version"), 1) {
		return LockData{}, refusals("uv.lock of unexpected version %s", repr(d.Get("version")))
	}
	var r []common.Entry
	var g graph
	packages, err := iterGet(d, "package")
	if err != nil {
		return LockData{}, err
	}
	nodes := map[string][]Node{}
	for _, pv := range packages {
		p, ok := pv.(*value.Object)
		if !ok {
			return LockData{}, refusals("uv.lock: unreadable package")
		}
		ns, ok := p.Get("name").(string)
		if !ok {
			return LockData{}, refusals("uv.lock: package without a name")
		}
		if !p.A("source") {
			return LockData{}, refusals("source: dictionary expected")
		}
		name, ver := common.PypiName(ns), p.Get("version")
		s, err := common.IsDict(p.Get("source"), "source")
		if err != nil {
			return LockData{}, err
		}
		var fentry []*value.Object
		if p.A("sdist") {
			x, ok := p.Get("sdist").(*value.Object)
			if !ok {
				return LockData{}, refusals("uv.lock: unreadable sdist")
			}
			fentry = append(fentry, x)
		}
		ws, ok := p.Get("wheels").([]any)
		if !ok && p.A("wheels") {
			return LockData{}, refusals("uv.lock: unreadable wheels")
		}
		for _, w := range ws {
			x, ok := w.(*value.Object)
			if !ok {
				return LockData{}, refusals("uv.lock: unreadable wheel")
			}
			fentry = append(fentry, x)
		}
		var kinds []string
		for _, gn := range uvKinds {
			if s.A(gn) {
				kinds = append(kinds, gn)
			}
		}
		if len(kinds) != 1 {
			return LockData{}, refusals("uv.lock: unexpected source %s", repr(s))
		}
		gn := kinds[0]
		at, err := text(s.Get(gn), "uv.lock: unreadable "+gn)
		if err != nil {
			return LockData{}, err
		}
		before := len(r)
		switch gn {
		case "registry":
			for _, x := range fentry {
				h, err := uvDigest(x)
				if err != nil {
					return LockData{}, err
				}
				u, err := text(x.Get("url"), "uv.lock: unreadable url")
				if err != nil {
					return LockData{}, err
				}
				e, err := common.NewEntry("pypi", name, ver, "registry", common.Opts{URL: u, Hashes: h})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			}
			if len(fentry) == 0 {
				return LockData{}, refusals("uv.lock: %s without a file", name)
			}
		case "git":
			gs, _ := s.Get("git").(string)
			m := reGitUV.FindStringSubmatch(gs)
			if m == nil {
				return LockData{}, refusals("uv.lock: git without commit %s", repr(s))
			}
			e, err := common.NewEntry("pypi", name, ver, "git", common.Opts{Commit: common.S(m[2]), Repo: common.S(m[1])})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		case "url", "path":
			var h common.Digests
			for _, x := range fentry {
				hx, err := uvDigest(x)
				if err != nil {
					return LockData{}, err
				}
				h = h.Merge(hx)
			}
			source := map[string]string{"url": "url", "path": "file"}[gn]
			e, err := common.NewEntry("pypi", name, ver, source, common.Opts{URL: at, Hashes: h})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		default:
			e, err := common.NewEntry("pypi", name, ver, "local", common.Opts{URL: at})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
			if (gn == "virtual" || gn == "editable") && s.Get(gn) == "." {
				g.head(NodeOf(e))
			}
		}
		if len(r) > before {
			nodes[name] = append(nodes[name], NodeOf(r[before]))
		}
	}
	uvEdges(packages, nodes, &g)
	if common.IsRegularFile(filepath.Join(base, "requirements-build.txt")) {
		x, err := requirements(base, "requirements-build.txt", []string{"build"}, map[string]bool{})
		if err != nil {
			return LockData{}, err
		}
		r = append(r, x...)
	}
	return g.parsed(r), nil
}

// uvEdges: dependencies (runtime), optional-dependencies (optional), dev-dependencies (development).
// The target is taken by name, and by version when the lockfile gives it; an ambiguous name without a version has no edge.
func uvEdges(packages []any, nodes map[string][]Node, g *graph) {
	target := func(d *value.Object) (Node, bool) {
		n, _ := d.Get("name").(string)
		cands := nodes[common.PypiName(n)]
		if v, ok := d.Get("version").(string); ok {
			for _, c := range cands {
				if c.Version == v {
					return c, true
				}
			}
			return Node{}, false
		}
		if len(cands) == 1 {
			return cands[0], true
		}
		return Node{}, false
	}
	for _, pv := range packages {
		p, _ := pv.(*value.Object)
		ns, _ := p.Get("name").(string)
		vs, _ := p.Get("version").(string)
		from := Node{Type: "pypi", Name: common.PypiName(ns), Version: vs}
		attach := func(l any, scope string) {
			ds, _ := l.([]any)
			for _, x := range ds {
				if d, ok := x.(*value.Object); ok {
					if c, ok := target(d); ok {
						g.attach(from, c, scope)
					}
				}
			}
		}
		attach(p.Get("dependencies"), Runtime)
		for _, sec := range [][2]string{{"optional-dependencies", Option}, {"dev-dependencies", Dev}} {
			o, _ := p.Get(sec[0]).(*value.Object)
			for _, k := range o.Keys() {
				attach(o.Get(k), sec[1])
			}
		}
	}
}
