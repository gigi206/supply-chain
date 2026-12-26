package lockfiles

import (
	"encoding/hex"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/format/inistrict"
	"closure/internal/format/xmltree"
	"closure/internal/value"
)

// Part B, beyond Hermeto: composer, conan, meson, CMake FetchContent, git submodules, poetry, Pipfile, Gradle,
// NuGet. Same reading as verrous/au_dela.py.

// --- PHP ---

var (
	reComposerName = regexp.MustCompile(`^[a-z0-9_.\-]+/[a-z0-9_.\-]+$`)
	// composer platforms: not packages
	reComposerPlatform = regexp.MustCompile(`^(?:php|php-64bit|hhvm|composer|composer-plugin-api|composer-runtime-api|ext-.+|lib-.+)$`)
)

func composer(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	d, err := fileDict(filepath.Join(base, "composer.lock"), "composer.lock")
	if err != nil {
		return LockData{}, err
	}
	if _, ok := d.Get("packages").([]any); !ok {
		return LockData{}, refusals("composer.lock: unexpected form")
	}
	var r []common.Entry
	var g graph
	byName := map[string]Node{}
	type req struct {
		from Node
		deps *value.Object
	}
	var reqs []req
	for _, sec := range []struct {
		list  string
		props []string
	}{{"packages", nil}, {"packages-dev", []string{"dev"}}} {
		l, err := iterOr(d.Get(sec.list), sec.list)
		if err != nil {
			return LockData{}, err
		}
		for _, pv := range l {
			p, err := common.IsDict(pv, sec.list)
			if err != nil {
				return LockData{}, err
			}
			name, ver := p.Get("name"), p.Get("version")
			ns, _ := name.(string)
			if _, ok := ver.(string); !reComposerName.MatchString(ns) || !ok {
				return LockData{}, refusals("composer.lock: package %s %s", repr(name), repr(ver))
			}
			s, err := common.DictOrEmpty(p.Get("source"), "source")
			if err != nil {
				return LockData{}, err
			}
			dist, err := common.DictOrEmpty(p.Get("dist"), "dist")
			if err != nil {
				return LockData{}, err
			}
			repo, err := text(s.Get("url"), "composer.lock: "+ns+": unreadable url")
			if err != nil {
				return LockData{}, err
			}
			var e common.Entry
			switch {
			case p.Get("type") == "metapackage":
				e, err = common.NewEntry("composer", name, ver, "local", common.Opts{URL: common.S("metapackage"), Props: sec.props})
			case dist.Get("type") == "path": // local entries keep their section's props too (cadrage-local-dev.md)
				e, err = common.NewEntry("composer", name, ver, "local", common.Opts{URL: optStr(dist.Get("url")), Props: sec.props})
			case value.Truthy(dist.Get("shasum")) && (dist.Get("type") == "zip" || dist.Get("type") == "tar"):
				sh, _ := dist.Get("shasum").(string)
				h, err2 := common.HexDigest("sha1", sh)
				if err2 != nil {
					return LockData{}, err2
				}
				ref, _ := s.Get("reference").(string)
				if s.Get("type") == "git" && common.IsCommit(ref) {
					e, err = common.NewEntry("composer", name, ver, "git", common.Opts{Commit: common.S(ref), Repo: repo, Hashes: h, Props: sec.props})
				} else {
					e, err = common.NewEntry("composer", name, ver, "url", common.Opts{URL: optStr(dist.Get("url")), Hashes: h, Props: sec.props, Pattern: common.S("sha1 only")})
				}
			case s.Get("type") == "git":
				var com *string
				if c := s.Get("reference"); c != nil {
					cs, ok := c.(string)
					if !ok {
						return LockData{}, refusals("unreadable commit: %s %s", ns, repr(c))
					}
					com = &cs
				}
				e, err = common.NewEntry("composer", name, ver, "git", common.Opts{Commit: com, Repo: repo, Props: sec.props})
			case value.Truthy(dist.Get("url")):
				e, err = common.NewEntry("composer", name, ver, "url", common.Opts{URL: optStr(dist.Get("url")), Props: sec.props})
			default:
				return LockData{}, refusals("composer.lock: %s without source", ns)
			}
			if err != nil {
				return LockData{}, err
			}
			e.Licenses = licenseList(p.Get("license"))
			r = append(r, e)
			byName[ns] = NodeOf(e)
			if rq, ok := p.Get("require").(*value.Object); ok {
				reqs = append(reqs, req{NodeOf(e), rq})
			}
		}
	}
	for _, x := range reqs {
		for _, n := range x.deps.Keys() {
			if c, ok := byName[strings.ToLower(n)]; ok {
				g.attach(x.from, c, Runtime)
			}
		}
	}
	// composer.json (the project): require and require-dev, if present
	if f := filepath.Join(base, "composer.json"); common.IsRegularFile(f) {
		if pj, err := fileDict(f, "composer.json"); err == nil {
			for _, sec := range [][2]string{{"require", Runtime}, {"require-dev", Dev}} {
				o, _ := pj.Get(sec[0]).(*value.Object)
				for _, n := range o.Keys() {
					if reComposerPlatform.MatchString(n) {
						continue
					}
					if c, ok := byName[strings.ToLower(n)]; ok {
						g.attach(Node{Root: true}, c, sec[1])
					}
				}
			}
		}
	}
	return g.parsed(r), nil
}

// licenseList reads a declared license: a string, or a list of strings.
func licenseList(v any) []string {
	switch x := v.(type) {
	case string:
		if x != "" {
			return []string{x}
		}
	case []any:
		var r []string
		for _, y := range x {
			if s, ok := y.(string); ok && s != "" {
				r = append(r, s)
			}
		}
		return r
	}
	return nil
}

// --- C and C++ ---

var (
	reConan    = regexp.MustCompile(`^([a-z0-9_+.\-]+)/([^@#%` + common.PyWhitespace + `]+)(?:@([^#%` + common.PyWhitespace + `]+))?(?:#([0-9a-f]{32}))?(?:%[0-9.]+)?$`)
	conanKeys  = map[string]bool{"version": true, "requires": true, "build_requires": true, "python_requires": true, "config_requires": true, "overrides": true}
	reCommit40 = regexp.MustCompile(`^[0-9a-f]{40}$`)
)

func conan(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	d, err := fileDict(filepath.Join(base, "conan.lock"), "conan.lock")
	if err != nil {
		return LockData{}, err
	}
	if d.Get("version") != "0.5" {
		return LockData{}, refusals("conan.lock of unexpected version %s", repr(d.Get("version")))
	}
	for _, k := range d.Keys() {
		if !conanKeys[k] {
			cs := d.Keys()
			sort.Strings(cs)
			return LockData{}, refusals("conan.lock: unexpected fields %s", repr(cs))
		}
	}
	var r []common.Entry
	for _, sec := range []struct {
		key   string
		props []string
	}{{"requires", nil}, {"build_requires", []string{"build"}}, {"python_requires", []string{"build"}}, {"config_requires", []string{"build"}}} {
		l, err := iterOr(d.Get(sec.key), sec.key)
		if err != nil {
			return LockData{}, err
		}
		for _, xv := range l {
			x, _ := xv.(string)
			m := reConan.FindStringSubmatch(x)
			if m == nil {
				return LockData{}, refusals("conan.lock: %s", repr(xv))
			}
			q := map[string]string{}
			if m[4] != "" {
				q["rrev"] = m[4]
			}
			if m[3] != "" {
				u, ch, _ := strings.Cut(m[3], "/")
				q["user"] = u
				if ch != "" {
					q["channel"] = ch
				}
			}
			pattern := "no revision"
			if m[4] != "" {
				pattern = "recipe revision (md5) only"
			}
			e, err := common.NewEntry("conan", m[1], m[2], "registry", common.Opts{Props: sec.props, Qualif: q, Pattern: common.S(pattern)})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		}
	}
	// conan.lock 0.5 flattens the graph: no edge can be read from it
	return LockData{Entries: r}, nil
}

func meson(root, sub string, _ Options) (LockData, error) {
	d, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	base := filepath.Join(d, "subprojects")
	fs := common.Glob(base, "*.wrap")
	common.SortPaths(fs)
	var r []common.Entry
	for _, f := range fs {
		t, err := common.Text(f)
		if err != nil {
			return LockData{}, err
		}
		c, err := inistrict.Read(t)
		if err != nil {
			return LockData{}, refusals("%s: %v", filepath.Base(f), err)
		}
		switch {
		case c.ASection("wrap-file"):
			for _, a := range []string{"source", "patch"} {
				url, ok := c.Get("wrap-file", a+"_url")
				if !ok {
					continue
				}
				var h common.Digests
				if hx, ok := c.Get("wrap-file", a+"_hash"); ok {
					if h, err = common.HexDigest("sha256", hx); err != nil {
						return LockData{}, err
					}
				}
				name, ok := c.Get("wrap-file", a+"_filename")
				if !ok || name == "" {
					name = common.FinalName(url)
				}
				e, err := common.NewEntry("generic", name, nil, "url", common.Opts{URL: common.S(url), Hashes: h, Props: []string{"meson"}})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			}
		case c.ASection("wrap-git"):
			rev, _ := c.Get("wrap-git", "revision")
			var ver any
			var com *string
			if reCommit40.MatchString(rev) {
				ver, com = rev, common.S(rev)
			} else if rev != "" {
				ver = rev
			}
			var repo *string
			if u, ok := c.Get("wrap-git", "url"); ok {
				repo = &u
			}
			e, err := common.NewEntry("generic", stem(filepath.Base(f)), ver, "git", common.Opts{Commit: com, Repo: repo, Props: []string{"meson"}})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		case !c.ASection("wrap-redirect"):
			return LockData{}, refusals("%s: unexpected wrap %s", filepath.Base(f), repr(c.Sections()))
		}
	}
	return LockData{Entries: r}, nil
}

// stem follows Path.stem.
func stem(name string) string {
	i := strings.LastIndexByte(name, '.')
	if i <= 0 {
		return name
	}
	return name[:i]
}

var (
	reCMakeCall    = regexp.MustCompile(`(?i)(?:^|[^\p{L}\p{N}_])(FetchContent_Declare|ExternalProject_Add|file)[` + common.PyWhitespace + `]*\(`)
	reCMakeComment = regexp.MustCompile(`(?m)#.*$`)
	reCMakeWords   = regexp.MustCompile(`"((?:[^"\\]|\\.)*)"|([^` + common.PyWhitespace + `"()]+)`)
	cmakeKeys      = map[string]bool{"URL": true, "URL_HASH": true, "URL_MD5": true, "GIT_REPOSITORY": true, "GIT_TAG": true, "SOURCE_DIR": true}
)

// withoutBrackets removes the #[[ … ]] and #[=[ … ]=] comments (the oracle's \1 backreference, hand-written for RE2).
func withoutBrackets(t string) string {
	var b strings.Builder
	i := 0
	for i < len(t) {
		if strings.HasPrefix(t[i:], "#[") {
			j := i + 2
			for j < len(t) && t[j] == '=' {
				j++
			}
			if j < len(t) && t[j] == '[' {
				end := "]" + strings.Repeat("=", j-i-2) + "]"
				if k := strings.Index(t[j+1:], end); k >= 0 {
					i = j + 1 + k + len(end)
					continue
				}
			}
		}
		b.WriteByte(t[i])
		i++
	}
	return b.String()
}

type cmakeCall struct {
	function string
	words    []string
}

// cmakeArgs mirrors the oracle cmake arguments step (verrous/au_dela.py).
func cmakeArgs(t string) []cmakeCall {
	t = reCMakeComment.ReplaceAllString(withoutBrackets(t), "")
	var r []cmakeCall
	pos := 0
	for pos <= len(t) {
		loc := reCMakeCall.FindStringSubmatchIndex(t[pos:])
		if loc == nil {
			break
		}
		nameStart, end := pos+loc[2], pos+loc[1]
		i, depth, q := end, 1, false
		for i < len(t) && depth > 0 {
			c := t[i]
			if c == '"' && t[i-1] != '\\' {
				q = !q
			}
			if !q {
				if c == '(' {
					depth++
				} else if c == ')' {
					depth--
				}
			}
			i++
		}
		var words []string
		upperEnd := i - 1
		if upperEnd < end {
			upperEnd = end
		}
		for _, m := range reCMakeWords.FindAllStringSubmatch(t[end:upperEnd], -1) {
			if m[1] != "" {
				words = append(words, m[1])
			} else {
				words = append(words, m[2])
			}
		}
		r = append(r, cmakeCall{strings.ToLower(t[nameStart : pos+loc[3]]), words})
		pos = end
	}
	return r
}

func cmake(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	fs := append(common.RGlob(base, "CMakeLists.txt"), common.RGlobPattern(base, "*.cmake")...)
	common.SortPaths(fs)
	var r []common.Entry
	for _, f := range fs {
		t, err := common.Text(f)
		if err != nil {
			return LockData{}, err
		}
		for _, a := range cmakeArgs(t) {
			words := a.words
			if len(words) == 0 || (a.function == "file" && strings.ToUpper(words[0]) != "DOWNLOAD") {
				continue
			}
			o := map[string]string{}
			var name string
			if a.function == "file" {
				if len(words) < 2 {
					return LockData{}, refusals("CMake: file(DOWNLOAD) without a URL in %s", filepath.Base(f))
				}
				name = common.FinalName(words[1])
				o["URL"] = words[1]
				for i, k := range words[:len(words)-1] {
					if strings.ToUpper(k) == "EXPECTED_HASH" {
						o["URL_HASH"] = words[i+1]
					}
				}
			} else {
				name = words[0]
				for i, k := range words[:len(words)-1] {
					if cmakeKeys[strings.ToUpper(k)] {
						o[strings.ToUpper(k)] = words[i+1]
					}
				}
			}
			var e common.Entry
			switch {
			case strings.Contains(o["URL"]+o["URL_HASH"]+o["GIT_REPOSITORY"]+o["GIT_TAG"], "${"):
				url := o["URL"]
				if url == "" {
					url = o["GIT_REPOSITORY"]
				}
				var u *string
				if url != "" {
					u = &url
				}
				e, err = common.NewEntry("generic", name, nil, "url", common.Opts{URL: u, Props: []string{"cmake"}, Pattern: common.S("value computed by CMake, not evaluated")})
			case hasKey(o, "GIT_REPOSITORY"):
				tag := o["GIT_TAG"]
				var ver any
				if tag != "" {
					ver = tag
				}
				var com *string
				if reCommit40.MatchString(tag) {
					com = common.S(tag)
				}
				e, err = common.NewEntry("generic", name, ver, "git", common.Opts{Commit: com, Repo: common.S(o["GIT_REPOSITORY"]), Props: []string{"cmake"}})
			case hasKey(o, "URL"):
				var h common.Digests
				if x, ok := o["URL_HASH"]; ok {
					alg, v, _ := strings.Cut(x, "=")
					if h, err = common.HexDigest(alg, strings.ToLower(v)); err != nil {
						return LockData{}, err
					}
				}
				e, err = common.NewEntry("generic", name, nil, "url", common.Opts{URL: common.S(o["URL"]), Hashes: h, Props: []string{"cmake"}})
			default:
				continue
			}
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		}
	}
	return LockData{Entries: r}, nil
}

func hasKey(m map[string]string, k string) bool { _, ok := m[k]; return ok }

// splitlines follows str.splitlines().
func splitlines(s string) []string {
	var r []string
	rs := []rune(s)
	cur := []rune{}
	for i := 0; i < len(rs); i++ {
		c := rs[i]
		switch c {
		case '\r':
			r = append(r, string(cur))
			cur = cur[:0]
			if i+1 < len(rs) && rs[i+1] == '\n' {
				i++
			}
		case '\n', '\v', '\f', 0x1c, 0x1d, 0x1e, 0x85, 0x2028, 0x2029:
			r = append(r, string(cur))
			cur = cur[:0]
		default:
			cur = append(cur, c)
		}
	}
	if len(cur) > 0 {
		r = append(r, string(cur))
	}
	return r
}

func submodules(root, sub string, o Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	f := filepath.Join(base, ".gitmodules")
	if !common.IsRegularFile(f) {
		return LockData{}, nil
	}
	t, err := common.Text(f)
	if err != nil {
		return LockData{}, err
	}
	var ls []string
	for _, l := range splitlines(t) {
		ls = append(ls, common.StripPy(l))
	}
	c, err := inistrict.Read(strings.Join(ls, "\n"))
	if err != nil {
		return LockData{}, refusals(".gitmodules: %v", err)
	}
	var r []common.Entry
	for _, s := range c.Sections() {
		url, oku := c.Get(s, "url")
		pathname, okc := c.Get(s, "path")
		var com *string
		if okc {
			if x, ok := o.Tree[pathname]; ok {
				com = &x
			}
		}
		var name, ver any
		if okc {
			name = pathname
		}
		if com != nil {
			ver = *com
		}
		var repo *string
		if oku {
			repo = &url
		}
		e, err := common.NewEntry("generic", name, ver, "git", common.Opts{Commit: com, Repo: repo, Props: []string{"submodule"}})
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
	}
	return LockData{Entries: r}, nil
}

// --- other covered language formats ---

func poetry(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "poetry.lock"))
	if err != nil {
		return LockData{}, err
	}
	d, err := readTOML(t)
	if err != nil {
		return LockData{}, err
	}
	meta, _ := orEmpty(d.Get("metadata")).(*value.Object)
	lv := meta.Get("lock-version")
	if lvs := strPyNone(lv); strings.Split(lvs, ".")[0] != "2" {
		return LockData{}, refusals("poetry.lock of unexpected version %s", repr(lv))
	}
	var r []common.Entry
	var g graph
	packages, err := iterGet(d, "package")
	if err != nil {
		return LockData{}, err
	}
	byName := map[string][]Node{}
	type depP struct {
		from Node
		deps *value.Object
	}
	var deps []depP
	for _, pv := range packages {
		p, ok := pv.(*value.Object)
		if !ok || !p.A("name") || !p.A("version") {
			return LockData{}, refusals("poetry.lock: unreadable package")
		}
		ns, _ := p.Get("name").(string)
		name, ver := common.PypiName(ns), p.Get("version")
		s, err := common.DictOrEmpty(p.Get("source"), "source")
		if err != nil {
			return LockData{}, err
		}
		var props []string
		gs := p.Get("groups")
		switch gs.(type) {
		case nil, []any, string, *value.Object: // "main" is looked for in it, as Python's "in"
		default:
			return LockData{}, refusals("poetry.lock: unreadable groups %s", repr(gs))
		}
		if p.Get("category") == "dev" || (value.Truthy(gs) && !contains(gs, "main")) {
			props = []string{"dev"}
		}
		before := len(r)
		switch typ := s.Get("type"); {
		case typ == "git":
			var com *string
			if c := s.Get("resolved_reference"); c != nil {
				cs, _ := c.(string)
				com = &cs
			}
			e, err := common.NewEntry("pypi", name, ver, "git", common.Opts{Commit: com, Repo: optStr(s.Get("url")), Props: props})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		case typ == "directory" || typ == "file":
			src := "file"
			if typ == "directory" {
				src = "local"
			}
			e, err := common.NewEntry("pypi", name, ver, src, common.Opts{URL: optStr(s.Get("url")), Props: props}) // cadrage-local-dev.md
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
		case typ == nil || typ == "legacy" || typ == "url":
			fs, err := iterOr(p.Get("files"), "files")
			if err != nil {
				return LockData{}, err
			}
			for _, fv := range fs {
				f, ok := fv.(*value.Object)
				if !ok {
					return LockData{}, refusals("poetry.lock: unreadable file")
				}
				hs, _ := f.Get("hash").(string)
				a, v, _ := strings.Cut(hs, ":")
				h, err := common.HexDigest(a, v)
				if err != nil {
					return LockData{}, err
				}
				src, url := "registry", (*string)(nil)
				if typ == "url" {
					src, url = "url", optStr(s.Get("url"))
				}
				e, err := common.NewEntry("pypi", name, ver, src, common.Opts{URL: url, Hashes: h, Props: props})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			}
			if len(fs) == 0 {
				e, err := common.NewEntry("pypi", name, ver, "registry", common.Opts{Props: props})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			}
		default:
			return LockData{}, refusals("poetry.lock: unexpected source %s", repr(s))
		}
		if len(r) > before {
			n := NodeOf(r[before])
			byName[name] = append(byName[name], n)
			if o, ok := p.Get("dependencies").(*value.Object); ok {
				deps = append(deps, depP{n, o})
			}
		}
	}
	// edges by name (a single version of the name in the lockfile); "optional = true": optional
	for _, x := range deps {
		for _, n := range x.deps.Keys() {
			cs := byName[common.PypiName(n)]
			if len(cs) != 1 {
				continue
			}
			scope := Unknown
			if o, ok := x.deps.Get(n).(*value.Object); ok {
				if b, _ := o.Get("optional").(bool); b {
					scope = Option
				}
			}
			g.attach(x.from, cs[0], scope)
		}
	}
	return g.parsed(r), nil
}

// strPyNone follows str(v), None included.
func strPyNone(v any) string {
	if v == nil {
		return "None"
	}
	return strPy(v)
}

// contains follows "x in v" for a list or a string.
func contains(v any, x string) bool {
	switch l := v.(type) {
	case []any:
		for _, y := range l {
			if y == x {
				return true
			}
		}
	case string:
		return strings.Contains(l, x)
	case *value.Object:
		return l.A(x)
	}
	return false
}

var reVersionPipfile = regexp.MustCompile(`^==(.+)$`)

func pipfile(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	d, err := fileDict(filepath.Join(base, "Pipfile.lock"), "Pipfile.lock")
	if err != nil {
		return LockData{}, err
	}
	meta, _ := orEmpty(d.Get("_meta")).(*value.Object)
	if !value.EqualInt(meta.Get("pipfile-spec"), 6) {
		return LockData{}, refusals("Pipfile.lock: unexpected form")
	}
	var r []common.Entry
	for _, sec := range []struct {
		key   string
		props []string
	}{{"default", nil}, {"develop", []string{"dev"}}} {
		o, ok := orEmpty(d.Get(sec.key)).(*value.Object)
		if !ok {
			return LockData{}, refusals("Pipfile.lock: unreadable %s", sec.key)
		}
		for _, name := range o.Keys() {
			p, ok := o.Get(name).(*value.Object)
			if !ok {
				return LockData{}, refusals("Pipfile.lock: unreadable %s", name)
			}
			switch {
			case p.A("git"):
				var com *string
				if c := p.Get("ref"); c != nil {
					cs, _ := c.(string)
					com = &cs
				}
				e, err := common.NewEntry("pypi", common.PypiName(name), nil, "git", common.Opts{Commit: com, Repo: optStr(p.Get("git")), Props: sec.props})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			case p.A("version"):
				vs, _ := p.Get("version").(string)
				m := reVersionPipfile.FindStringSubmatch(vs)
				if m == nil {
					return LockData{}, refusals("Pipfile.lock: %s %s", name, repr(p.Get("version")))
				}
				hs, ok := p.Get("hashes").([]any)
				if !ok && value.Truthy(p.Get("hashes")) {
					return LockData{}, refusals("Pipfile.lock: unreadable hashes for %s", name)
				}
				if len(hs) == 0 {
					hs = []any{nil}
				}
				for _, hv := range hs {
					var h common.Digests
					if hv != nil {
						s, _ := hv.(string)
						a, v, ok := strings.Cut(s, ":")
						if !ok {
							return LockData{}, refusals("Pipfile.lock: unreadable digest %s", repr(hv))
						}
						if h, err = common.HexDigest(a, v); err != nil {
							return LockData{}, err
						}
					}
					e, err := common.NewEntry("pypi", common.PypiName(name), m[1], "registry", common.Opts{Hashes: h, Props: sec.props})
					if err != nil {
						return LockData{}, err
					}
					r = append(r, e)
				}
			case p.A("file") && !p.A("path"):
				e, err := pipfileFile(name, p, sec.props)
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			case p.A("path") && !p.A("file"):
				if _, ok := p.Get("path").(string); !ok {
					return LockData{}, refusals("Pipfile.lock: unexpected form for %s: %s", name, repr(p.Keys()))
				}
				e, err := common.NewEntry("pypi", common.PypiName(name), nil, "local", common.Opts{URL: optStr(p.Get("path")), Props: sec.props}) // cadrage-local-dev.md
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
			default: // another VCS (hg, svn, bzr), {}, markers or index alone, file with path (cadrage-pipfile-formes.md)
				return LockData{}, refusals("Pipfile.lock: unexpected form for %s: %s", name, repr(p.Keys()))
			}
		}
	}
	return LockData{Entries: r}, nil
}

// pipfileFile: an entry "file" of Pipfile.lock, as pipenv writes it (an http(s) URL; a file:// URL rewritten to a path relative
// to the project). An http(s) URL with a host becomes a "url" entry (downloaded and verified as poetry's and uv's), any other value
// a "file" entry (confined, checked and verified by checkFile). Several values of one algorithm are refused, as pip does for a URL:
// checkFile would require them all, the download admits one. Decision « Oui pipfile d'abord », cadrage-pipfile-formes.md.
func pipfileFile(name string, p *value.Object, props []string) (common.Entry, error) {
	u, ok := p.Get("file").(string)
	if !ok {
		return common.Entry{}, refusals("Pipfile.lock: unexpected form for %s: %s", name, repr(p.Keys()))
	}
	var h common.Digests
	if hv := p.Get("hashes"); hv != nil {
		hs, ok := hv.([]any)
		if !ok {
			return common.Entry{}, refusals("Pipfile.lock: unreadable digests for %s: %s", name, repr(hv))
		}
		seen := map[string]bool{}
		for _, x := range hs {
			s, _ := x.(string)
			a, v, ok := strings.Cut(s, ":")
			if !ok {
				return common.Entry{}, refusals("Pipfile.lock: unreadable digest %s", repr(x))
			}
			d, err := common.HexDigest(a, v)
			if err != nil {
				return common.Entry{}, err
			}
			if seen[d[0].Alg] {
				return common.Entry{}, refusals("Pipfile.lock: several digests for %s: %s", name, repr(hv))
			}
			seen[d[0].Alg] = true
			h = append(h, d...)
		}
	}
	src := "file"
	if s := common.URLSplit(u); (s.Scheme == "http" || s.Scheme == "https") && s.Host() != "" {
		src = "url"
	}
	return common.NewEntry("pypi", common.PypiName(name), nil, src, common.Opts{URL: common.S(u), Hashes: h, Props: props})
}

const nsGradle = "https://schema.gradle.org/dependency-verification"

func gradle(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "gradle", "verification-metadata.xml"))
	if err != nil {
		return LockData{}, err
	}
	if strings.Contains(t, "<!DOCTYPE") || strings.Contains(t, "<!ENTITY") {
		return LockData{}, refusals("verification-metadata.xml: DTD refused")
	}
	x, err := xmltree.Read([]byte(t))
	if err != nil {
		return LockData{}, refusals("verification-metadata.xml: %v", err)
	}
	attr := func(e *xmltree.Element, k string) string {
		if v, ok := e.Attr(k); ok {
			return v
		}
		return "None"
	}
	var r []common.Entry
	for _, c := range x.Walk(nsGradle, "component") {
		name := attr(c, "group") + "/" + attr(c, "name")
		var ver any
		if v, ok := c.Attr("version"); ok {
			ver = v
		}
		for _, a := range c.Find(nsGradle, "artifact") {
			var url *string
			if v, ok := a.Attr("name"); ok {
				url = &v
			}
			for _, alg := range []string{"sha512", "sha256"} {
				for _, e := range a.Find(nsGradle, alg) {
					for _, el := range append([]*xmltree.Element{e}, e.Find(nsGradle, "also-trust")...) {
						v, _ := el.Attr("value")
						h, err := common.HexDigest(alg, v)
						if err != nil {
							return LockData{}, err
						}
						en, err := common.NewEntry("maven", name, ver, "registry", common.Opts{URL: url, Hashes: h})
						if err != nil {
							return LockData{}, err
						}
						r = append(r, en)
					}
				}
			}
			if len(a.Find(nsGradle, "sha512")) == 0 && len(a.Find(nsGradle, "sha256")) == 0 {
				en, err := common.NewEntry("maven", name, ver, "registry", common.Opts{URL: url, Pattern: common.S("PGP signature or weak digest only")})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, en)
			}
		}
	}
	return LockData{Entries: r}, nil
}

func nuget(root, sub string, _ Options) (LockData, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return LockData{}, err
	}
	t, err := common.Text(filepath.Join(base, "packages.lock.json"))
	if err != nil {
		return LockData{}, err
	}
	v, err := common.ReadJSON(strings.TrimLeft(t, "\ufeff"))
	if err != nil {
		return LockData{}, err
	}
	d, err := common.IsDict(v, "packages.lock.json")
	if err != nil {
		return LockData{}, err
	}
	if !(value.EqualInt(d.Get("version"), 1) || value.EqualInt(d.Get("version"), 2)) {
		return LockData{}, refusals("packages.lock.json of unexpected version %s", repr(d.Get("version")))
	}
	var r []common.Entry
	var g graph
	frames, ok := orEmpty(d.Get("dependencies")).(*value.Object)
	if !ok {
		return LockData{}, refusals("packages.lock.json: unreadable dependencies")
	}
	for _, frame := range frames.Keys() {
		ps, ok := frames.Get(frame).(*value.Object)
		if !ok {
			return LockData{}, refusals("packages.lock.json: unreadable %s", frame)
		}
		here := map[string]Node{}
		for _, name := range ps.Keys() {
			p, ok := ps.Get(name).(*value.Object)
			if !ok {
				return LockData{}, refusals("packages.lock.json: unreadable %s", name)
			}
			if p.Get("type") == "Project" {
				e, err := common.NewEntry("nuget", name, nil, "local", common.Opts{})
				if err != nil {
					return LockData{}, err
				}
				r = append(r, e)
				here[strings.ToLower(name)] = NodeOf(e)
				continue
			}
			var h common.Digests
			if value.Truthy(p.Get("contentHash")) {
				s, ok := p.Get("contentHash").(string)
				b, err := common.B64Strict(s)
				if !ok || err != nil {
					return LockData{}, refusals("packages.lock.json: unreadable contentHash %s", repr(p.Get("contentHash")))
				}
				h = common.Digests{{Alg: "sha512", Hex: hex.EncodeToString(b)}}
			}
			var form *string
			if len(h) > 0 {
				form = common.S(common.NugetUnsigned)
			}
			if !p.A("resolved") {
				return LockData{}, refusals("packages.lock.json: %s without resolved", name)
			}
			e, err := common.NewEntry("nuget", name, p.Get("resolved"), "registry", common.Opts{Hashes: h, Form: form})
			if err != nil {
				return LockData{}, err
			}
			r = append(r, e)
			here[strings.ToLower(name)] = NodeOf(e)
		}
		for _, name := range ps.Keys() {
			p, _ := ps.Get(name).(*value.Object)
			from := here[strings.ToLower(name)]
			if t, _ := p.Get("type").(string); t == "Direct" {
				g.attach(Node{Root: true}, from, Unknown)
			}
			ds, _ := p.Get("dependencies").(*value.Object)
			for _, n := range ds.Keys() {
				if c, ok := here[strings.ToLower(n)]; ok {
					g.attach(from, c, Unknown)
				}
			}
		}
	}
	return g.parsed(r), nil
}
