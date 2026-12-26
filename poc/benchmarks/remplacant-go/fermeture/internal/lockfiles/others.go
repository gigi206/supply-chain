package lockfiles

import (
	"os"
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/spdxlic"
	"closure/internal/value"
)

// --- bundler ---

var (
	reGemChecksum = regexp.MustCompile(`^  ([^` + common.PyWhitespace + `]+) \(([^)]+)\)(?: (.+))?$`)
	reGemField    = regexp.MustCompile(`^  ([\p{L}\p{N}_]+):(?: (.*))?$`)
	reGemSpec4    = regexp.MustCompile(`^    [^` + common.PyWhitespace + `].*$`)
	reGemSpec     = regexp.MustCompile(`^    ([^` + common.PyWhitespace + `]+) \(([^)]+)\)$`)
	reGemSpec6    = regexp.MustCompile(`^      [^` + common.PyWhitespace + `].*$`)
	reGemDep6     = regexp.MustCompile(`^      ([^` + common.PyWhitespace + `(]+)(?: \(([^)]*)\))?$`)
	reGemDirect   = regexp.MustCompile(`^  ([^` + common.PyWhitespace + `!(]+)!?(?: \(([^)]*)\))?$`)
)

type gemSection struct {
	title string
	lines []string
}

func bundler(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	if _, err := common.Text(filepath.Join(base, "Gemfile")); err != nil { // required, never read: it is Ruby
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "Gemfile.lock"))
	if err != nil {
		return LockData{}, err
	}
	var sections []*gemSection
	var cur *gemSection
	for n, l := range strings.Split(strings.ReplaceAll(t, "\r\n", "\n"), "\n") {
		switch {
		case common.StripPy(l) == "":
			cur = nil
		case !strings.HasPrefix(l, " "):
			cur = &gemSection{title: l}
			sections = append(sections, cur)
		case cur == nil:
			return LockData{}, refusals("Gemfile.lock line %d", n+1)
		default:
			cur.lines = append(cur.lines, l)
		}
	}
	checksums := map[[2]string]common.Digests{}
	for _, s := range sections {
		if s.title != "CHECKSUMS" {
			continue
		}
		for _, l := range s.lines {
			m := reGemChecksum.FindStringSubmatch(l)
			if m == nil {
				return LockData{}, refusals("Gemfile.lock: unreadable checksum %s", repr(l))
			}
			var h common.Digests
			for _, x := range strings.Split(m[3], ",") {
				if x == "" {
					continue
				}
				a, v, ok := strings.Cut(x, "=")
				if !ok {
					return LockData{}, refusals("Gemfile.lock: unreadable checksum %s", repr(l))
				}
				e, err := common.HexDigest(a, v)
				if err != nil {
					return LockData{}, err
				}
				h = h.Merge(e)
			}
			checksums[[2]string{m[1], m[2]}] = h
		}
	}
	var r []common.Entry
	var g graph
	byName := map[string][]Node{}
	type gemDep struct {
		from Node
		name string
	}
	var deps []gemDep
	var directList []string
	for _, s := range sections {
		switch s.title {
		case "DEPENDENCIES":
			for _, l := range s.lines {
				if m := reGemDirect.FindStringSubmatch(l); m != nil {
					directList = append(directList, m[1])
				}
			}
			continue
		case "CHECKSUMS", "PLATFORMS", "RUBY VERSION", "BUNDLED WITH":
			continue
		case "GEM", "GIT", "PATH":
		default:
			return LockData{}, refusals("Gemfile.lock: unexpected section %s", repr(s.title))
		}
		fields := value.NewObject()
		var specs [][2]string
		var specDeps [][]string
		inside := false
		for _, l := range s.lines {
			var m []string
			var v any // group 2: None when absent, like Python's re.fullmatch
			if ix := reGemField.FindStringSubmatchIndex(l); ix != nil {
				m = []string{l, l[ix[2]:ix[3]]}
				if ix[4] >= 0 {
					v = l[ix[4]:ix[5]]
				}
			}
			switch {
			case m != nil && m[1] == "specs":
				inside = true
			case m != nil && !inside:
				l2, _ := fields.Get(m[1]).([]any)
				fields.Set(m[1], append(l2, v))
			case reGemSpec4.MatchString(l):
				ms := reGemSpec.FindStringSubmatch(l)
				if ms == nil || !inside {
					return LockData{}, refusals("Gemfile.lock: %s", repr(l))
				}
				specs = append(specs, [2]string{ms[1], ms[2]})
				specDeps = append(specDeps, nil)
			case !reGemSpec6.MatchString(l):
				return LockData{}, refusals("Gemfile.lock: %s", repr(l))
			default:
				if md := reGemDep6.FindStringSubmatch(l); md != nil && len(specDeps) > 0 {
					specDeps[len(specDeps)-1] = append(specDeps[len(specDeps)-1], md[1])
				}
			}
		}
		first := func(k string, fallback any) any {
			l, ok := fields.Get(k).([]any)
			if !ok || len(l) == 0 {
				return fallback
			}
			return l[0]
		}
		for i, sp := range specs {
			name, v := sp[0], sp[1]
			ver, platform, _ := strings.Cut(v, "-")
			var e common.Entry
			var err error
			switch s.title {
			case "GEM":
				rem, _ := fields.Get("remote").([]any)
				var url *string
				if len(rem) == 1 {
					if rs, ok := rem[0].(string); ok && rs != "" {
						url = common.S(strings.TrimRight(rs, "/") + "/downloads/" + name + "-" + v + ".gem")
					}
				}
				var props []string
				if platform != "" {
					props = []string{"binary"}
				}
				e, err = common.NewEntry("gem", name, ver, "registry", common.Opts{URL: url, Hashes: checksums[[2]string{name, v}], Props: props})
			case "GIT":
				var com *string
				if c, ok := first("revision", nil).(string); ok {
					com = &c
				}
				e, err = common.NewEntry("gem", name, v, "git", common.Opts{Commit: com, Repo: optStr(first("remote", nil))})
			default:
				e, err = common.NewEntry("gem", name, v, "local", common.Opts{URL: optStr(first("remote", "."))})
				if first("remote", ".") == "." {
					g.head(NodeOf(e))
				}
			}
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
			byName[name] = append(byName[name], NodeOf(e))
			for _, dn := range specDeps[i] {
				deps = append(deps, gemDep{NodeOf(e), dn})
			}
		}
	}
	// edges: the dependencies of each spec, by name (all platforms of the name); scope not stated by the lockfile
	for _, d := range deps {
		for _, n := range byName[d.name] {
			g.attach(d.from, n, Unknown)
		}
	}
	for _, n := range directList {
		for _, x := range byName[n] {
			g.attach(Node{Root: true}, x, Unknown)
		}
	}
	return g.parsed(r), nil
}

// --- cargo ---

var crates = map[string]bool{"registry+https://github.com/rust-lang/crates.io-index": true, "sparse+https://index.crates.io/": true}

var reGitCargo = regexp.MustCompile(`^git\+([^#?]+)(?:\?[^#]*)?#([0-9a-f]{40})$`)

func cargo(root, sub string, _ Options) (LockData, error) {
	d, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(d, "Cargo.lock"))
	if err != nil {
		return LockData{}, err
	}
	return CargoText(t)
}

// CargoText reads a Cargo.lock given as text (including those in Python source archives). Edges: dependencies.
func CargoText(t string) (LockData, error) {
	d, err := readTOML(t)
	if err != nil {
		return LockData{}, err
	}
	v, ok := d.Lookup("version")
	if !ok {
		v = value.Number{Text: "1"}
	}
	if !(value.EqualInt(v, 3) || value.EqualInt(v, 4)) {
		return LockData{}, refusals("Cargo.lock of unexpected version %s", repr(d.Get("version")))
	}
	var r []common.Entry
	var g graph
	packages, err := iterGet(d, "package")
	if err != nil {
		return LockData{}, err
	}
	type pk struct {
		n    Node
		deps []any
	}
	var all []pk
	byName := map[string][]Node{}
	for _, pv := range packages {
		p, ok := pv.(*value.Object)
		if !ok || !p.A("name") || !p.A("version") {
			return LockData{}, refusals("Cargo.lock: unreadable package")
		}
		name, ver, s := p.Get("name"), p.Get("version"), p.Get("source")
		ns, _ := name.(string)
		vs, _ := ver.(string)
		var e common.Entry
		switch {
		case s == nil:
			e, err = common.NewEntry("cargo", name, ver, "local", common.Opts{})
		case func() bool { x, ok := s.(string); return ok && crates[x] }():
			var h common.Digests
			if p.A("checksum") {
				c, _ := p.Get("checksum").(string)
				if h, err = common.HexDigest("sha256", c); err != nil {
					return LockData{}, err
				}
			}
			e, err = common.NewEntry("cargo", name, ver, "registry",
				common.Opts{URL: common.S("https://static.crates.io/crates/" + ns + "/" + ns + "-" + vs + ".crate"), Hashes: h})
		default:
			ss, _ := s.(string)
			if !strings.HasPrefix(ss, "git+") {
				return LockData{}, refusals("Cargo.lock: unexpected source %s", repr(s))
			}
			m := reGitCargo.FindStringSubmatch(ss)
			if m == nil {
				return LockData{}, refusals("Cargo.lock: git without commit %s", repr(s))
			}
			e, err = common.NewEntry("cargo", name, ver, "git", common.Opts{Commit: common.S(m[2]), Repo: common.S(m[1])})
		}
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
		n := NodeOf(e)
		ds, _ := p.Get("dependencies").([]any)
		all = append(all, pk{n, ds})
		byName[ns] = append(byName[ns], n)
		if s == nil {
			g.head(n)
		}
	}
	// a dependency is written "name", "name version" or "name version (source)"; scope not stated by the lockfile
	for _, p := range all {
		for _, x := range p.deps {
			s, _ := x.(string)
			words := strings.Fields(s)
			if len(words) == 0 {
				continue
			}
			for _, c := range byName[words[0]] {
				if len(words) == 1 || c.Version == words[1] {
					g.attach(p.n, c, Unknown)
				}
			}
		}
	}
	return g.parsed(r), nil
}

// --- Go ---

var (
	reGoSum        = regexp.MustCompile(`^([^` + common.PyWhitespace + `]+) ([^` + common.PyWhitespace + `]+?)(/go\.mod)? h1:([A-Za-z0-9+/]{43}=)[` + common.PyWhitespace + `]*$`)
	reGoComment    = regexp.MustCompile(`//.*$`)
	reGoCommentAll = regexp.MustCompile(`//.*`)
	reUseBlock     = regexp.MustCompile(`(?ms)^use[` + common.PyWhitespace + `]*\(([^)]*)\)`)
	reUseAlone     = regexp.MustCompile(`(?m)^use[` + common.PyWhitespace + `]+([^` + common.PyWhitespace + `(]+)`)
	reModTxt       = regexp.MustCompile(`^# ([^` + common.PyWhitespace + `]+)(?: (v[^` + common.PyWhitespace + `]+))?(?: => ([^` + common.PyWhitespace + `]+)(?: (v[^` + common.PyWhitespace + `]+))?)?$`)
	reUpper        = regexp.MustCompile(`[A-Z]`)
)

// ModVer is (module, version).
type ModVer struct{ Mod, Ver string }

// GoSum mirrors the oracle go.sum step (verrous/autres.py): digests of the archives, and of the go.mod files alone.
func GoSum(t string) (map[ModVer]string, map[ModVer]string, error) {
	zips, mods := map[ModVer]string{}, map[ModVer]string{}
	for n, l := range strings.Split(t, "\n") {
		if common.StripPy(l) == "" {
			continue
		}
		m := reGoSum.FindStringSubmatch(l)
		if m == nil {
			return nil, nil, refusals("go.sum line %d", n+1)
		}
		if m[3] != "" {
			mods[ModVer{m[1], m[2]}] = m[4]
		} else {
			zips[ModVer{m[1], m[2]}] = m[4]
		}
	}
	return zips, mods, nil
}

// replacement target: (path or module, version or "" for a local path)
type goTarget struct {
	pathname string
	version  *string
}

type goModFile struct {
	module *string
	req    []ModVer
	repl   []struct {
		g, gv *string
		c     goTarget
	}
}

// readGoMod mirrors the oracle go.mod reading (verrous/autres.py).
func readGoMod(t string) (goModFile, error) {
	var r goModFile
	block := ""
	for n, l := range strings.Split(t, "\n") {
		n++
		l = common.StripPy(reGoComment.ReplaceAllString(l, ""))
		if l == "" {
			continue
		}
		var words []string
		if block != "" {
			if l == ")" {
				block = ""
				continue
			}
			words = append([]string{block}, common.SplitPy(l)...)
		} else {
			words = common.SplitPy(l)
			if len(words) == 2 && words[1] == "(" || strings.HasSuffix(l, "(") {
				block = strings.TrimRight(words[0], "(")
				continue
			}
		}
		for i, x := range words {
			words[i] = strings.Trim(x, "\"`")
		}
		switch {
		case words[0] == "module" && len(words) == 2:
			r.module = common.S(words[1])
		case words[0] == "require" && len(words) == 3:
			r.req = append(r.req, ModVer{words[1], words[2]})
		case words[0] == "replace" && common.A(words, "=>"):
			i := 0
			for words[i] != "=>" {
				i++
			}
			gs, ds := words[1:i], words[i+1:]
			if len(gs) < 1 || len(gs) > 2 || len(ds) < 1 || len(ds) > 2 {
				return goModFile{}, refusals("go.mod line %d", n)
			}
			x := struct {
				g, gv *string
				c     goTarget
			}{g: common.S(gs[0]), c: goTarget{pathname: ds[0]}}
			if len(gs) == 2 {
				x.gv = common.S(gs[1])
			}
			if len(ds) == 2 {
				x.c.version = common.S(ds[1])
			}
			// a key already seen is replaced in place (Python dict)
			placed := false
			for k := range r.repl {
				if *r.repl[k].g == *x.g && common.Val(r.repl[k].gv) == common.Val(x.gv) && (r.repl[k].gv == nil) == (x.gv == nil) {
					r.repl[k].c, placed = x.c, true
				}
			}
			if !placed {
				r.repl = append(r.repl, x)
			}
		default:
			switch words[0] {
			case "go", "toolchain", "exclude", "retract", "tool", "godebug", "ignore", "use":
			default:
				return goModFile{}, refusals("go.mod line %d: %s", n, repr(l))
			}
		}
	}
	return r, nil
}

// GoWork mirrors the oracle go.work step (verrous/autres.py): (go.work directory, used modules) of the workspace that contains base.
func GoWork(base, root string) (string, []string, bool, error) {
	d, root := base, common.Resolve(root)
	for {
		f := filepath.Join(d, "go.work")
		if common.IsRegularFile(f) {
			t, err := common.Text(f)
			if err != nil {
				return "", nil, false, err
			}
			var r []string
			for _, b := range reUseBlock.FindAllStringSubmatch(t, -1) {
				for _, x := range common.SplitPy(reGoCommentAll.ReplaceAllString(b[1], "")) {
					r = append(r, strings.Trim(common.StripPy(x), `"`))
				}
			}
			for _, s := range reUseAlone.FindAllStringSubmatch(t, -1) {
				r = append(r, s[1])
			}
			return d, r, true, nil
		}
		if d == root || d == filepath.Dir(d) {
			return "", nil, false, nil
		}
		d = filepath.Dir(d)
	}
}

// ModuleTxt is a "#" line of vendor/modules.txt.
type ModuleTxt struct {
	Path, Ver, Target, CVer string
	AVer, ATarget, ACVer    bool
}

// ModuleTxtLine reads a "# module [version] [=> target [version]]" line of vendor/modules.txt.
func ModuleTxtLine(l string) (ModuleTxt, bool) {
	s := common.RStripPy(l)
	m := reModTxt.FindStringSubmatchIndex(s)
	if m == nil {
		return ModuleTxt{}, false
	}
	g := func(i int) (string, bool) {
		if m[2*i] < 0 {
			return "", false
		}
		return s[m[2*i]:m[2*i+1]], true
	}
	x := ModuleTxt{}
	x.Path, _ = g(1)
	x.Ver, x.AVer = g(2)
	x.Target, x.ATarget = g(3)
	x.CVer, x.ACVer = g(4)
	return x, true
}

// ModulesTxt mirrors the oracle modules.txt step (verrous/autres.py): the modules of vendor/modules.txt.
func ModulesTxt(t string) []ModuleTxt {
	var r []ModuleTxt
	for _, l := range strings.Split(t, "\n") {
		if x, ok := ModuleTxtLine(l); ok {
			r = append(r, x)
		}
	}
	return r
}

// EscapePath follows the GOPROXY protocol's escaping of uppercase letters.
func EscapePath(x string) string {
	return reUpper.ReplaceAllStringFunc(x, func(s string) string { return "!" + strings.ToLower(s) })
}

func gomod(root, sub string, _ Options) (LockData, error) {
	root = common.Resolve(root)
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "go.mod"))
	if err != nil {
		return LockData{}, err
	}
	if _, err := readGoMod(t); err != nil {
		return LockData{}, err
	}
	type keyR struct {
		g  string
		gv string
		a  bool
	}
	repl := map[keyR]goTarget{}
	var orderR []keyR
	wd, wu, aw, err := GoWork(base, root)
	if err != nil {
		return LockData{}, err
	}
	heads := []string{base}
	var checksums []string
	if aw {
		heads = nil
		for _, u := range wu {
			d, err := common.Within(wd, u)
			if err != nil {
				return LockData{}, err
			}
			heads = append(heads, d)
		}
		if !common.A(heads, base) {
			heads, aw = []string{base}, false
		} else if common.IsRegularFile(filepath.Join(wd, "go.work.sum")) {
			checksums = append(checksums, filepath.Join(wd, "go.work.sum"))
		}
	}
	var r []common.Entry
	var req []ModVer
	var g graph
	for _, d := range heads {
		t, err := common.Text(filepath.Join(d, "go.mod"))
		if err != nil {
			return LockData{}, err
		}
		m, err := readGoMod(t)
		if err != nil {
			return LockData{}, err
		}
		req = append(req, m.req...)
		for _, x := range m.repl {
			k := keyR{*x.g, common.Val(x.gv), x.gv != nil}
			c := x.c
			if c.version == nil {
				c.pathname = filepath.ToSlash(filepath.Join(d, c.pathname))
				if strings.HasPrefix(x.c.pathname, "/") {
					c.pathname = x.c.pathname
				}
			}
			if _, ok := repl[k]; !ok {
				orderR = append(orderR, k)
			}
			repl[k] = c
		}
		var name any
		if m.module != nil {
			name = *m.module
		}
		e, err := common.NewEntry("golang", name, nil, "local", common.Opts{URL: common.S(common.PosixRelative(root, d))})
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
		g.head(NodeOf(e))
		for _, q := range m.req {
			to := Node{Type: "golang", Name: q.Mod, Version: q.Ver}
			if c, ok := repl[keyR{q.Mod, q.Ver, true}]; ok && c.version != nil {
				to = Node{Type: "golang", Name: c.pathname, Version: *c.version}
			} else if c, ok := repl[keyR{q.Mod, "", false}]; ok && c.version != nil {
				to = Node{Type: "golang", Name: c.pathname, Version: *c.version}
			}
			g.attach(NodeOf(e), to, Unknown)
		}
		if common.IsRegularFile(filepath.Join(d, "go.sum")) {
			checksums = append(checksums, filepath.Join(d, "go.sum"))
		}
	}
	zips, mods := map[ModVer]string{}, map[ModVer]string{}
	for _, f := range checksums {
		t, err := common.Text(f)
		if err != nil {
			return LockData{}, err
		}
		z, o, err := GoSum(t)
		if err != nil {
			return LockData{}, err
		}
		for _, p := range [][2]map[ModVer]string{{z, zips}, {o, mods}} {
			for k, v := range p[0] {
				if old, ok := p[1][k]; ok && old != v {
					return LockData{}, refusals("go.sum: two digests for ('%s', '%s')", k.Mod, k.Ver)
				}
				p[1][k] = v
			}
		}
	}
	for _, k := range orderR {
		c := repl[k]
		if c.version == nil {
			d, err := common.Within(root, c.pathname)
			if err != nil {
				return LockData{}, err
			}
			if !common.IsRegularFile(filepath.Join(d, "go.mod")) {
				return LockData{}, refusals("go.mod: replacement of %s without go.mod", k.g)
			}
			e, err := common.NewEntry("golang", k.g, nil, "local", common.Opts{URL: common.S(common.PosixRelative(root, d))})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		}
	}
	rootV := base
	if aw {
		rootV = wd
	}
	vendored := filepath.Join(rootV, "vendor", "modules.txt")
	if common.IsDirectory(filepath.Dir(vendored)) && !common.IsRegularFile(vendored) {
		for _, k := range req {
			c, ok := repl[keyR{k.Mod, k.Ver, true}]
			if !ok {
				c, ok = repl[keyR{k.Mod, "", false}]
			}
			if !ok || c.version != nil {
				return LockData{}, refusals("vendor/ without modules.txt, although go.mod requires modules")
			}
		}
	}
	if common.IsRegularFile(vendored) {
		t, err := common.Text(vendored)
		if err != nil {
			return LockData{}, err
		}
		mt := ModulesTxt(t)
		listed := map[ModVer]bool{}
		for _, x := range mt {
			if x.AVer {
				listed[ModVer{x.Path, x.Ver}] = true
			}
		}
		for _, k := range sortModVers(req) {
			if !listed[k] {
				return LockData{}, refusals("vendor/modules.txt does not match go.mod: %s %s", k.Mod, k.Ver)
			}
		}
		for _, x := range mt {
			name, v, av := x.Path, x.Ver, x.AVer
			if x.ATarget && x.Target != "" {
				name, v, av = x.Target, x.CVer, x.ACVer
			}
			if !av {
				continue
			}
			var h common.Digests
			if z, ok := zips[ModVer{name, v}]; ok {
				h = common.Digests{{Alg: "h1", Hex: z}}
			}
			e, err := common.NewEntry("golang", name, v, "file", common.Opts{URL: common.S("vendor/" + x.Path), Hashes: h, Props: []string{"vendor"}})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		}
	} else {
		keys := make([]ModVer, 0, len(zips))
		for k := range zips {
			keys = append(keys, k)
		}
		for _, k := range sortModVers(keys) {
			e, err := common.NewEntry("golang", k.Mod, k.Ver, "registry", common.Opts{
				URL: common.S("https://proxy.golang.org/" + EscapePath(k.Mod) + "/@v/" + EscapePath(k.Ver) + ".zip"), Hashes: common.Digests{{Alg: "h1", Hex: zips[k]}}})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		}
		for _, q := range req {
			name, v := q.Mod, q.Ver
			c, ok := repl[keyR{name, v, true}]
			if !ok {
				c, ok = repl[keyR{name, "", false}]
			}
			if ok {
				name, v = c.pathname, common.Val(c.version)
			}
			if _, ok := zips[ModVer{name, v}]; v != "" && !ok {
				e, err := common.NewEntry("golang", name, v, "registry", common.Opts{Pattern: common.S("required by go.mod, no archive digest in go.sum")})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			}
		}
	}
	return g.parsed(r), nil
}

func sortModVer(l []ModVer) {
	sort.Slice(l, func(i, j int) bool { return l[i].Mod < l[j].Mod || l[i].Mod == l[j].Mod && l[i].Ver < l[j].Ver })
}

func sortModVers(l []ModVer) []ModVer {
	r := append([]ModVer(nil), l...)
	seen := map[ModVer]bool{}
	var u []ModVer
	for _, x := range r {
		if !seen[x] {
			seen[x] = true
			u = append(u, x)
		}
	}
	sortModVer(u)
	return u
}

// --- maven (maven-lockfile lockfile) ---

// Maven scopes to edge scopes
var mavenScopes = map[string]string{"compile": Runtime, "runtime": Runtime, "test": Test, "provided": Provided, "system": Build}

func maven(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	d, err := fileDict(filepath.Join(base, "lockfile.json"), "lockfile.json")
	if err != nil {
		return LockData{}, err
	}
	lv := d.Get("lockFileVersion")
	if !(value.EqualInt(lv, 1) || value.EqualInt(lv, 2)) {
		return LockData{}, refusals("lockfile.json of unexpected version %s", repr(lv))
	}
	seen := map[string]common.Digests{}
	var r []common.Entry
	var g graph
	var node func(x any, root bool, parent *Node, scope string) error
	node = func(x any, root bool, parent *Node, scope string) error {
		o, err := common.IsDict(x, "maven artifact")
		if err != nil {
			return err
		}
		gr, a, v := o.Get("groupId"), o.Get("artifactId"), o.Get("version")
		gs, ok1 := gr.(string)
		as, ok2 := a.(string)
		vs, ok3 := v.(string)
		if !ok1 || !ok2 || !ok3 || gs == "" || as == "" || vs == "" {
			return refusals("unreadable maven artifact: %s %s %s", repr(gr), repr(a), repr(v))
		}
		here := Node{Type: "maven", Name: gs + "/" + as, Version: vs}
		if !root {
			url, ok := o.Get("resolved").(string)
			if !ok || common.URLSplit(url).Scheme != "https" {
				return refusals("maven artifact without an https URL: %s:%s:%s", gs, as, vs)
			}
			var h common.Digests
			if value.Truthy(o.Get("checksum")) {
				alg, _ := o.Get("checksumAlgorithm").(string)
				c, _ := o.Get("checksum").(string)
				if h, err = common.HexDigest(alg, c); err != nil {
					return err
				}
			}
			if old, ok := seen[url]; ok && old.Key() != h.Key() {
				return refusals("two digests for %s", url)
			} else if !ok {
				seen[url] = h
			}
			e, err := common.NewEntry("maven", gs+"/"+as, vs, "registry", common.Opts{URL: common.S(url), Hashes: h})
			if err != nil {
				return err
			}
			r = append(r, e)
			if parent != nil {
				p := scope
				if s, ok := o.Get("scope").(string); ok {
					if q, ok := mavenScopes[s]; ok && p == "" {
						p = q
					}
				}
				g.attach(*parent, here, p)
			}
		}
		for _, k := range []string{"children", "boms", "dependencies"} {
			l, _ := orEmpty(o.Get(k)).([]any)
			if l == nil && value.Truthy(o.Get(k)) {
				return refusals("maven artifact: unreadable %s", k)
			}
			for _, y := range l {
				if err := node(y, false, &here, ""); err != nil {
					return err
				}
			}
		}
		if value.Truthy(o.Get("parentPom")) {
			if err := node(o.Get("parentPom"), false, nil, ""); err != nil {
				return err
			}
		}
		if p, ok := o.Get("parent").(*value.Object); ok {
			if err := node(p, false, nil, ""); err != nil {
				return err
			}
		}
		return nil
	}
	var pomN *Node
	if pom, ok := d.Get("pom").(*value.Object); ok {
		gs, _ := pom.Get("groupId").(string)
		as, _ := pom.Get("artifactId").(string)
		vs, _ := pom.Get("version").(string)
		pomN = &Node{Type: "maven", Name: gs + "/" + as, Version: vs}
	}
	for _, k := range []string{"dependencies", "mavenPlugins", "mavenExtensions", "boms"} {
		l, ok := d.Get(k).([]any)
		if !ok && value.Truthy(d.Get(k)) {
			return LockData{}, refusals("lockfile.json: unreadable %s", k)
		}
		scope := ""
		if k != "dependencies" {
			scope = Build
		}
		for _, y := range l {
			if err := node(y, false, pomN, scope); err != nil {
				return LockData{}, err
			}
		}
	}
	if value.Truthy(d.Get("pom")) {
		if err := node(d.Get("pom"), true, nil, ""); err != nil {
			return LockData{}, err
		}
		pom, _ := d.Get("pom").(*value.Object)
		gs, _ := pom.Get("groupId").(string)
		as, _ := pom.Get("artifactId").(string)
		e, err := common.NewEntry("maven", gs+"/"+as, pom.Get("version"), "local", common.Opts{URL: common.S("pom.xml")})
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
		g.head(NodeOf(e))
	}
	seenR := map[string]bool{}
	var u []common.Entry
	for _, e := range r {
		k := e.Name + "\x00" + common.Val(e.Version) + "\x00" + common.Val(e.URL)
		if !seenR[k] {
			seenR[k] = true
			u = append(u, e)
		}
	}
	return g.parsed(u), nil
}

// --- miscellaneous files (artifacts.lock.yaml, the list re-read from Hermeto) ---

// DefaultGenericLockfile is the lockfile of a generic package without the "lockfile" key.
const DefaultGenericLockfile = "artifacts.lock.yaml"

// rePlainSegment: one segment of a plain relative path ("." and ".." included), as for the paths of file and local entries.
var rePlainSegment = regexp.MustCompile(`^[A-Za-z0-9._@+-]+$`)

// CheckLockfileForm checks the form of the "lockfile" key of a generic package (chapter C6, cadrage-c6-c2.md): a non-empty
// relative path of plain segments, which does not leave the package directory as written. Hermeto 0.64.0 takes any name and an
// absolute path as is, even outside the sources (measured on 06/12/2026, resultats/c6-avant-1.txt); the oracle does not know
// the key.
func CheckLockfileForm(name string) error {
	for _, s := range strings.Split(name, "/") {
		if !rePlainSegment.MatchString(s) {
			return refusals("lockfile not in a plain relative form: %s", repr(name))
		}
	}
	if c := path.Clean(name); c == ".." || strings.HasPrefix(c, "../") {
		return refusals("lockfile outside its package directory: %s", repr(name))
	}
	return nil
}

// genericLockfile gives the path of the generic lockfile of a package and its name as given. Without the key, the package's
// artifacts.lock.yaml, as before. With it: the form above, then, taken from the package directory with links followed, the
// file must stay in that directory, as Hermeto checks (generic/main.py l. 48-70; a link leaving the package is refused there
// too, measured), and be a regular file.
func genericLockfile(root, sub string, o Options) (string, string, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return "", "", err
	}
	name := o.Lockfile
	if name == "" {
		return filepath.Join(base, DefaultGenericLockfile), DefaultGenericLockfile, nil
	}
	if err := CheckLockfileForm(name); err != nil {
		return "", "", err
	}
	f, err := common.Within(root, common.Join(sub, name))
	if err != nil || f != base && !strings.HasPrefix(f, base+"/") {
		return "", "", refusals("lockfile outside its package directory: %s", repr(name))
	}
	if !common.IsRegularFile(f) {
		if _, err := os.Lstat(f); err == nil {
			return "", "", refusals("lockfile is not a regular file: %s", repr(name))
		}
		return "", "", refusals("missing file: %s", name)
	}
	return f, name, nil
}

func files(root, sub string, o Options) (LockData, error) {
	f, name, err := genericLockfile(root, sub, o)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(f)
	if err != nil {
		return LockData{}, err
	}
	v, err := readYAML(t)
	if err != nil {
		return LockData{}, err
	}
	d, err := common.IsDict(v, name)
	if err != nil {
		return LockData{}, err
	}
	meta, err := common.IsDict(d.Get("metadata"), "metadata")
	if err != nil {
		return LockData{}, err
	}
	strict := false
	switch meta.Get("version") {
	case "1.0", "1.1", "2.0":
	case ExtendedGeneric:
		// closure-1.0: Hermeto's model (without auth) plus the declared identity, every key checked
		strict = true
		if err := onlyKeys(d, name, "metadata", "artifacts"); err != nil {
			return LockData{}, err
		}
		if err := onlyKeys(meta, "metadata", "version"); err != nil {
			return LockData{}, err
		}
	default:
		return LockData{}, refusals("%s of unexpected version", name)
	}
	// artifacts is required and a list, as in Hermeto's model ("Field required"): a misspelt key no longer gives an empty
	// closure (cadrage-generic.md, volet 3; the oracle reads an empty list)
	if _, ok := d.Get("artifacts").([]any); !ok {
		return LockData{}, refusals("%s%s", name, missingArtifacts)
	}
	var r []common.Entry
	arts, err := iterOr(d.Get("artifacts"), "artifacts")
	if err != nil {
		return LockData{}, err
	}
	for _, av := range arts {
		a, err := common.IsDict(av, "artifact")
		if err != nil {
			return LockData{}, err
		}
		e, err := genericArtifact(a, strict)
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
	}
	return LockData{Entries: r}, nil
}

// GenericFile is an artifact of artifacts.lock.yaml under Hermeto's name: the download address (assembled for maven) and
// the path under deps/generic, the lockfile's filename as written (subpath included) or the last name of the address.
type GenericFile struct {
	URL, Name string
}

// GenericNames lists the artifacts of the generic lockfile of a package with their Hermeto name, for the hermeto facade.
// The lockfile is found and read as by the reader; the names are not checked here.
func GenericNames(root, sub string, o Options) ([]GenericFile, error) {
	f, name, err := genericLockfile(root, sub, o)
	if err != nil {
		return nil, err
	}
	t, err := common.Text(f)
	if err != nil {
		return nil, err
	}
	v, err := readYAML(t)
	if err != nil {
		return nil, err
	}
	d, err := common.IsDict(v, name)
	if err != nil {
		return nil, err
	}
	strict := false
	if meta, ok := d.Get("metadata").(*value.Object); ok && meta.Get("version") == ExtendedGeneric {
		strict = true
	}
	arts, err := iterOr(d.Get("artifacts"), "artifacts")
	if err != nil {
		return nil, err
	}
	var r []GenericFile
	for _, av := range arts {
		a, err := common.IsDict(av, "artifact")
		if err != nil {
			return nil, err
		}
		e, err := genericArtifact(a, strict)
		if err != nil {
			return nil, err
		}
		u := common.Val(e.URL)
		n := common.FinalName(common.URLSplit(u).Path)
		if f := a.Get("filename"); value.Truthy(f) {
			s, ok := f.(string)
			if !ok {
				return nil, refusals("unexpected file name: %s", repr(f))
			}
			n = s
		}
		r = append(r, GenericFile{URL: u, Name: n})
	}
	return r, nil
}

const missingArtifacts = ": missing or unreadable artifacts list"

// ExtendedGeneric is the metadata.version of the extended generic lockfile: Hermeto refuses it (unknown version), so a
// lockfile that declares an identity is never read by Hermeto without it.
const ExtendedGeneric = "closure-1.0"

var (
	genericURLKeys   = []string{"download_url", "checksum", "filename", "purl", "cpe", "license", "scope"}
	genericMavenKeys = []string{"type", "filename", "checksum", "attributes", "cpe", "license", "scope"}
	genericAttrKeys  = []string{"repository_url", "group_id", "artifact_id", "version", "classifier", "type"}
	cpe23            = regexp.MustCompile(`^cpe:2\.3:[aho](:(?:[^:\\\s]|\\[^\s])+){10}$`)
)

func onlyKeys(o *value.Object, what string, keys ...string) error {
	for _, k := range o.Keys() {
		if !common.A(keys, k) {
			return refusals("%s: unexpected key %s (%s)", what, repr(k), ExtendedGeneric)
		}
	}
	return nil
}

// genericArtifact reads one artifact of artifacts.lock.yaml; strict (closure-1.0) checks every key and reads the
// declared fields.
func genericArtifact(a *value.Object, strict bool) (common.Entry, error) {
	alg, hx, _ := strings.Cut(strPy(a.Get("checksum")), ":")
	if a.Get("checksum") == nil {
		alg, hx = "None", ""
	}
	h, err := common.HexDigest(alg, hx)
	if err != nil {
		return common.Entry{}, err
	}
	var e common.Entry
	switch a.Get("type") {
	case "maven":
		if strict {
			if err := onlyKeys(a, "maven artifact", genericMavenKeys...); err != nil {
				return common.Entry{}, err
			}
		}
		at, err := common.IsDict(a.Get("attributes"), "attributes")
		if err != nil {
			return common.Entry{}, err
		}
		if strict {
			if err := onlyKeys(at, "attributes", genericAttrKeys...); err != nil {
				return common.Entry{}, err
			}
		}
		gs, ok1 := at.Get("group_id").(string)
		n, ok2 := at.Get("artifact_id").(string)
		ver, ok3 := at.Get("version").(string)
		repo, ok4 := at.Get("repository_url").(string)
		if !ok1 || !ok2 || !ok3 || !ok4 {
			return common.Entry{}, refusals("artifacts.lock.yaml: unreadable maven artifact")
		}
		x, err := text(at.Get("type"), "artifacts.lock.yaml: unreadable type")
		if err != nil {
			return common.Entry{}, err
		}
		ext := common.Val(x)
		if ext == "" {
			ext = "jar"
		}
		if x, err = text(at.Get("classifier"), "artifacts.lock.yaml: unreadable classifier"); err != nil {
			return common.Entry{}, err
		}
		cl := common.Val(x)
		f := n + "-" + ver
		if cl != "" {
			f += "-" + cl
		}
		f += "." + ext
		url := strings.TrimRight(repo, "/") + "/" + strings.ReplaceAll(gs, ".", "/") + "/" + n + "/" + ver + "/" + f
		var q map[string]string
		if cl != "" {
			// the classifier tells the file apart from the main artifact: it belongs in the PURL, as Hermeto writes it
			q = map[string]string{"classifier": cl}
		}
		e, err = common.NewEntry("maven", gs+"/"+n, ver, "registry", common.Opts{URL: common.S(url), Hashes: h, Qualif: q})
		if err != nil {
			return common.Entry{}, err
		}
	case nil:
		if strict {
			if err := onlyKeys(a, "artifact", genericURLKeys...); err != nil {
				return common.Entry{}, err
			}
		}
		url, ok := a.Get("download_url").(string)
		if !ok || (common.URLSplit(url).Scheme != "https" && common.URLSplit(url).Scheme != "http") {
			return common.Entry{}, refusals("unexpected address: %s", repr(a.Get("download_url")))
		}
		var f any = a.Get("filename")
		if !value.Truthy(f) {
			f = common.FinalName(common.URLSplit(url).Path)
		}
		fs, ok := f.(string)
		if !ok || fs == "" || strings.HasPrefix(fs, "/") || common.A(common.PosixParts(fs), "..") {
			return common.Entry{}, refusals("unexpected file name: %s", repr(f))
		}
		e, err = common.NewEntry("generic", common.FinalName(fs), nil, "url", common.Opts{URL: common.S(url), Hashes: h})
		if err != nil {
			return common.Entry{}, err
		}
		// the name (and so the PURL) is the final name, as for Hermeto and the oracle; the path under files/ keeps the
		// subpath, as Hermeto does under deps/generic (chapter C14, an intended difference with the oracle)
		e.File = path.Clean(fs)
	default:
		return common.Entry{}, refusals("artifact of unexpected type: %s", repr(a.Get("type")))
	}
	if !strict {
		// the declared fields are read only in closure-1.0: in another version they would be dropped without a word
		for _, k := range []string{"purl", "cpe", "license", "scope"} {
			if a.A(k) {
				return common.Entry{}, refusals("%s: %s is read only in a %s lockfile (metadata.version)", e.Name, k, ExtendedGeneric)
			}
		}
		return e, nil
	}
	return declared(a, e)
}

// declared reads the closure-1.0 fields of an artifact: purl (with a version; a maven artifact may not carry one, its
// coordinates are its identity: genericMavenKeys), cpe (CPE 2.3
// formatted string), license (SPDX expression), scope (dev or build). Nothing is guessed.
func declared(a *value.Object, e common.Entry) (common.Entry, error) {
	var d common.Declared
	str := func(k string) (string, error) {
		v, ok := a.Lookup(k)
		if !ok {
			return "", nil
		}
		s, isStr := v.(string)
		if !isStr || s == "" {
			return "", refusals("%s: %s must be a non-empty string", e.Name, k)
		}
		return s, nil
	}
	var err error
	if d.Purl, err = str("purl"); err != nil {
		return common.Entry{}, err
	}
	if d.Purl != "" {
		_, n, ver, ok := common.ParsePurl(d.Purl)
		if !ok {
			return common.Entry{}, refusals("%s: unreadable purl: %s", e.Name, repr(d.Purl))
		}
		if ver == "" {
			return common.Entry{}, refusals("%s: purl without a version: %s", e.Name, repr(d.Purl))
		}
		d.Name, d.Version = n, ver
	}
	if d.CPE, err = str("cpe"); err != nil {
		return common.Entry{}, err
	}
	if d.CPE != "" && !cpe23.MatchString(d.CPE) {
		return common.Entry{}, refusals("%s: not a CPE 2.3 formatted string: %s", e.Name, repr(d.CPE))
	}
	if d.License, err = str("license"); err != nil {
		return common.Entry{}, err
	}
	if d.License != "" {
		if !spdxlic.IsExpression(d.License) {
			return common.Entry{}, refusals("%s: license is not an SPDX expression: %s", e.Name, repr(d.License))
		}
		e.Licenses = []string{d.License}
	}
	if d.Scope, err = str("scope"); err != nil {
		return common.Entry{}, err
	}
	switch d.Scope {
	case "":
	case "dev", "build":
		e.Props = common.SortedSet(append(e.Props, d.Scope))
	default:
		return common.Entry{}, refusals("%s: unexpected scope: %s (dev or build)", e.Name, repr(d.Scope))
	}
	if d != (common.Declared{}) {
		e.Declared = &d
	}
	return e, nil
}

// --- rpm (rpms.lock.yaml): new reader, no oracle in fermer.py ---

func rpm(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "rpms.lock.yaml"))
	if err != nil {
		return LockData{}, err
	}
	v, err := readYAML(t)
	if err != nil {
		return LockData{}, err
	}
	d, err := common.IsDict(v, "rpms.lock.yaml")
	if err != nil {
		return LockData{}, err
	}
	if d.Get("lockfileVersion") != "1" {
		return LockData{}, refusals("rpms.lock.yaml of unexpected version %s", repr(d.Get("lockfileVersion")))
	}
	vendorField, _ := d.Get("lockfileVendor").(string)
	if vendorField == "" {
		vendorField = "redhat"
	}
	arches, ok := d.Get("arches").([]any)
	if !ok && d.Get("arches") != nil {
		return LockData{}, refusals("rpms.lock.yaml: unreadable arches")
	}
	var r []common.Entry
	for _, av := range arches {
		a, err := common.IsDict(av, "arch")
		if err != nil {
			return LockData{}, err
		}
		arch, _ := a.Get("arch").(string)
		for _, sec := range []string{"packages", "source"} {
			l, ok := a.Get(sec).([]any)
			if !ok && a.Get(sec) != nil {
				return LockData{}, refusals("rpms.lock.yaml: unreadable %s", sec)
			}
			for _, pv := range l {
				p, err := common.IsDict(pv, "rpm package")
				if err != nil {
					return LockData{}, err
				}
				url, ok := p.Get("url").(string)
				if !ok || common.URLSplit(url).Scheme != "https" {
					return LockData{}, refusals("rpm without an https URL: %s", repr(p.Get("url")))
				}
				var h common.Digests
				var pattern *string
				if c, ok := p.Get("checksum").(string); ok {
					alg, hx, _ := strings.Cut(c, ":")
					if h, err = common.HexDigest(alg, hx); err != nil {
						return LockData{}, err
					}
				}
				name, _ := p.Get("name").(string)
				if name == "" {
					name = strings.TrimSuffix(common.FinalName(common.URLSplit(url).Path), ".rpm")
				}
				q := map[string]string{"arch": arch}
				if sec == "source" {
					q["arch"] = "src"
				}
				if rid, ok := p.Get("repoid").(string); ok && rid != "" {
					q["repository_id"] = rid
				}
				var props []string
				if sec == "source" {
					props = []string{"source"}
				}
				e, err := common.NewEntry("rpm", vendorField+"/"+name, p.Get("evr"), "registry", common.Opts{URL: common.S(url), Hashes: h, Pattern: pattern, Qualif: q, Props: props})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			}
		}
	}
	return LockData{Entries: r}, nil
}

// GoModRequires returns the "require" entries of a go.mod (text), for the SBOM edges; nil if it is unreadable.
func GoModRequires(t string) []ModVer {
	m, err := readGoMod(t)
	if err != nil {
		return nil
	}
	return m.req
}
