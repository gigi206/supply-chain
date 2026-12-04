package closure

import (
	"archive/tar"
	"archive/zip"
	"bytes"
	"compress/bzip2"
	"compress/gzip"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"unicode/utf8"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/format/yamlstrict"
	"closure/internal/lockfiles"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

// What happens after the downloads: crates from Python source archives, sources of conan recipes,
// go.mod files of the graph, Go vendor/, Maven checksums. Port of the matching functions of fermer.py.

// locksIn mirrors the oracle step that finds the Cargo.lock files of a source archive (tar.gz, tgz, tar.bz2, zip). xz is not read
// (no decoder in Go's standard library): stated refusal, known gap with the oracle.
func locksIn(p string) ([]string, error) {
	n := filepath.Base(p)
	nonUTF8 := func() error { return common.Refuse("%s: Cargo.lock not UTF-8", n) }
	switch {
	case strings.HasSuffix(n, ".tar.xz"):
		return nil, common.Refuse("%s: xz not read (no xz decoder in the Go standard library)", n)
	case strings.HasSuffix(n, ".tar.gz") || strings.HasSuffix(n, ".tgz") || strings.HasSuffix(n, ".tar.bz2"):
		fh, err := os.Open(p)
		if err != nil {
			return nil, common.Refuse("%s: %v", n, err)
		}
		defer fh.Close()
		var r io.Reader
		if strings.HasSuffix(n, ".tar.bz2") {
			r = bzip2.NewReader(fh)
		} else {
			z, err := gzip.NewReader(fh)
			if err != nil {
				return nil, common.Refuse("%s: %v", n, err)
			}
			r = z
		}
		t := tar.NewReader(r)
		var l []string
		for {
			h, err := t.Next()
			if err == io.EOF {
				return l, nil
			}
			if err != nil {
				return nil, common.Refuse("%s: %v", n, err)
			}
			if h.Typeflag == tar.TypeReg && common.FinalName(h.Name) == "Cargo.lock" && h.Size < 1<<24 {
				b, err := io.ReadAll(t)
				if err != nil {
					return nil, common.Refuse("%s: %v", n, err)
				}
				if !utf8.Valid(b) {
					return nil, nonUTF8()
				}
				l = append(l, string(b))
			}
		}
	case strings.HasSuffix(n, ".zip"):
		z, err := zip.OpenReader(p)
		if err != nil {
			return nil, common.Refuse("%s: %v", n, err)
		}
		defer z.Close()
		var l []string
		for _, f := range z.File {
			if common.FinalName(f.Name) == "Cargo.lock" && f.UncompressedSize64 < 1<<24 {
				r, err := f.Open()
				if err != nil {
					return nil, common.Refuse("%s: %v", n, err)
				}
				b, err := io.ReadAll(r)
				r.Close()
				if err != nil {
					return nil, common.Refuse("%s: %v", n, err)
				}
				if !utf8.Valid(b) {
					return nil, nonUTF8()
				}
				l = append(l, string(b))
			}
		}
		return l, nil
	}
	return nil, nil
}

// hiddenCrates mirrors the oracle step for hidden crates (fermer.py): the Cargo.lock files of Python source archives (Rust extensions) give
// build dependencies; the internal crates are in the archive itself (in the SBOM, without a download).
func (f *Closure) hiddenCrates(doneSet []common.Entry) ([]common.Entry, error) {
	var r []common.Entry
	for _, e := range doneSet {
		if e.Type != "pypi" || e.SHA256 == nil {
			continue
		}
		for _, x := range f.Files {
			if x.SHA256 != *e.SHA256 {
				continue
			}
			p := filepath.Join(f.Output, "deps", filepath.FromSlash(x.Path))
			locks, err := locksIn(p)
			if err != nil {
				return nil, err
			}
			for _, lock := range locks {
				l, err := lockfiles.CargoText(lock)
				if err != nil {
					return nil, err
				}
				note := "crate from the Cargo.lock of " + filepath.Base(p)
				for _, c := range l.Entries {
					if c.Source == "local" {
						c.Source, c.Pattern = "registry", common.S(common.Embedded)
					}
					c.Note = common.S(note)
					r = append(r, c)
				}
			}
		}
	}
	return common.Merge(r), nil
}

// conanSources mirrors the oracle step for conan sources (fermer.py): the conandata.yml sources of the closed recipes (one entry per url/sha256 block
// of the lockfile's version); known gaps stated in the SBOM.
func (f *Closure) conanSources(doneSet []common.Entry) []common.Entry {
	var r []common.Entry
	seen := map[string]bool{}
	for _, e := range doneSet {
		if e.Type != "conan" || !strings.HasSuffix(common.Val(e.URL), "/conan_export.tgz") {
			continue
		}
		rrev, _ := e.Qualif.Get("rrev")
		what := fmt.Sprintf("conan %s/%s#%s", e.Name, version(e), pyrepr.Truncated(rrev, 8))
		var b []byte
		for _, x := range f.Files {
			if e.SHA256 != nil && x.SHA256 == *e.SHA256 {
				b, _ = os.ReadFile(filepath.Join(f.Output, "deps", filepath.FromSlash(x.Path)))
				break
			}
		}
		text, ok := tgzMember(b, "conandata.yml")
		if !ok {
			f.Missing = append(f.Missing, what+": no conandata.yml, sources unknown without running the recipe")
			continue
		}
		v, err := yamlstrict.Read(strings.ToValidUTF8(text, "�"))
		if err != nil {
			f.Missing = append(f.Missing, fmt.Sprintf("%s: unreadable conandata.yml (%v), sources not closed", what, err))
			continue
		}
		d, _ := v.(*value.Object)
		s, a := d.Lookup("sources")
		if !a || s == nil {
			f.Missing = append(f.Missing, what+": conandata.yml without sources, sources unknown without running the recipe")
			continue
		}
		so, ok := s.(*value.Object)
		if !ok || !so.A(version(e)) {
			f.Missing = append(f.Missing, what+": version missing from the conandata.yml sources, sources not closed")
			continue
		}
		var blocks []*value.Object
		stack := []any{so.Get(version(e))}
		for len(stack) > 0 {
			x := stack[len(stack)-1]
			stack = stack[:len(stack)-1]
			switch y := x.(type) {
			case *value.Object:
				if y.A("url") {
					blocks = append(blocks, y)
					continue
				}
				keys := y.Keys()
				sort.Sort(sort.Reverse(sort.StringSlice(keys)))
				for _, k := range keys {
					stack = append(stack, y.Get(k))
				}
			case []any:
				for i := len(y) - 1; i >= 0; i-- {
					stack = append(stack, y[i])
				}
			}
		}
		if len(blocks) == 0 {
			f.Missing = append(f.Missing, what+": no readable source URL in conandata.yml")
		}
		for _, x := range blocks {
			var us []any
			if l, ok := x.Get("url").([]any); ok {
				us = l
			} else {
				us = []any{x.Get("url")}
			}
			good := len(us) > 0
			for _, u := range us {
				if s, ok := u.(string); !ok || s == "" {
					good = false
				}
			}
			if !good {
				f.Missing = append(f.Missing, what+": unreadable source URL")
				continue
			}
			u := us[0].(string)
			for _, c := range us {
				if f.Net.Allowed(c.(string)) {
					u = c.(string)
					break
				}
			}
			var h common.Digests
			var pattern *string
			switch sv := x.Get("sha256").(type) {
			case string:
				var err error
				if h, err = common.HexDigest("sha256", strings.ToLower(sv)); err != nil {
					pattern = common.S("unreadable sha256 in conandata.yml: " + common.ReprStr(pyrepr.Truncated(sv, 24)))
				}
			case nil:
				if x.A("commit") {
					pattern = common.S("git source (commit) in conandata.yml: unexpected")
				}
			default:
				pattern = common.S("unreadable sha256 in conandata.yml")
			}
			k := u + "\x00" + h.Key() + "\x00" + common.Val(pattern)
			if seen[k] {
				continue
			}
			seen[k] = true
			props := []string{"conan"}
			if common.A(e.Props, "build") {
				props = append(props, "build")
			}
			en, err := common.NewEntry("generic", e.Name, e.Version, "url", common.Opts{URL: common.S(u), Hashes: h, Pattern: pattern, Props: props})
			if err == nil {
				r = append(r, en)
			}
		}
	}
	return r
}

// tgzMember returns the content of the member name of a .tgz.
func tgzMember(b []byte, name string) (string, bool) {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return "", false
	}
	t := tar.NewReader(z)
	for {
		h, err := t.Next()
		if err != nil {
			return "", false
		}
		if h.Name == name {
			c, err := io.ReadAll(t)
			return string(c), err == nil
		}
	}
}

// GoMods mirrors the oracle step for the go.mod files (fermer.py): the go.mod files of the graph ("/go.mod h1:" lines of go.sum), which Go reads before building.
// Returns their count, and the verified bytes of each (for the SBOM edges).
func (f *Closure) GoMods(src string, packages []lockfiles.Package) (int, map[lockfiles.ModVer][]byte, error) {
	n := 0
	readSet := map[lockfiles.ModVer][]byte{}
	var mu sync.Mutex
	for _, pk := range packages {
		if pk.Type != "gomod" {
			continue
		}
		base, err := common.Within(src, pk.Path)
		if err != nil {
			return 0, nil, err
		}
		folders := []string{base}
		wd, wu, aw, err := lockfiles.GoWork(base, src)
		if err != nil {
			return 0, nil, err
		}
		if aw {
			folders = nil
			for _, u := range wu {
				d, err := common.Within(wd, u)
				if err != nil {
					return 0, nil, err
				}
				folders = append(folders, d)
			}
		}
		var checksums []string
		for _, d := range folders {
			if common.IsRegularFile(filepath.Join(d, "go.sum")) {
				checksums = append(checksums, filepath.Join(d, "go.sum"))
			}
		}
		if aw && common.IsRegularFile(filepath.Join(wd, "go.work.sum")) {
			checksums = append(checksums, filepath.Join(wd, "go.work.sum"))
		}
		if common.IsRegularFile(filepath.Join(base, "vendor", "modules.txt")) {
			continue
		}
		mods := map[lockfiles.ModVer]string{}
		for _, s := range checksums {
			t, err := common.Text(s)
			if err != nil {
				return 0, nil, err
			}
			_, o, err := lockfiles.GoSum(t)
			if err != nil {
				return 0, nil, err
			}
			for k, v := range o {
				mods[k] = v
			}
		}
		var keys []lockfiles.ModVer
		for k := range mods {
			keys = append(keys, k)
		}
		sort.Slice(keys, func(i, j int) bool {
			return keys[i].Mod < keys[j].Mod || keys[i].Mod == keys[j].Mod && keys[i].Ver < keys[j].Ver
		})
		errs := make([]error, len(keys))
		sem := make(chan struct{}, 8)
		var wg sync.WaitGroup
		for i, k := range keys {
			wg.Add(1)
			sem <- struct{}{}
			go func(i int, k lockfiles.ModVer) {
				defer func() { <-sem; wg.Done() }()
				u := "https://proxy.golang.org/" + lockfiles.EscapePath(k.Mod) + "/@v/" + lockfiles.EscapePath(k.Ver) + ".mod"
				b, err := f.Net.Get(u, "")
				if err != nil {
					errs[i] = err
					return
				}
				if digest.H1Mod(b) != mods[k] {
					errs[i] = common.Refuse("go.mod of %s %s: digest mismatch", k.Mod, k.Ver)
					return
				}
				if _, err := f.Write(GO+"/"+lockfiles.EscapePath(k.Mod)+"/@v/"+lockfiles.EscapePath(k.Ver)+".mod", b, u, []string{"h1", "graph metadata"}, nil); err != nil {
					errs[i] = err
					return
				}
				mu.Lock()
				readSet[k] = b
				mu.Unlock()
			}(i, k)
		}
		wg.Wait()
		for _, err := range errs {
			if err != nil {
				return 0, nil, err
			}
		}
		n += len(mods)
	}
	return n, readSet, nil
}

// byte pattern from the oracle: \s and \b are ASCII there, as in RE2
var reIgnore = regexp.MustCompile(`(?m)^//(go:build|\s*\+build).*\bignore\b`)

// VendorSummary: what the vendor/ check of a folder produced.
type VendorSummary struct {
	Modules, Compares, Identical, Diffs, RefusedCount int
}

type archiveFile struct {
	sha    string
	ignore bool
}

// GoVendor mirrors the oracle step for Go vendor/ (fermer.py): vendor/ against the archives that go.sum verifies (go mod vendor rule). A mismatch refuses
// the module; nothing is written. Returns {folder: summary}.
func (f *Closure) GoVendor(src string, packages []lockfiles.Package) (map[string]VendorSummary, []string, error) {
	r := map[string]VendorSummary{}
	var order []string
	for _, pk := range packages {
		if pk.Type != "gomod" {
			continue
		}
		base, err := common.Within(src, pk.Path)
		if err != nil {
			return nil, nil, err
		}
		wd, wu, aw, err := lockfiles.GoWork(base, src)
		if err != nil {
			return nil, nil, err
		}
		root := base
		if aw {
			root = wd
		}
		vendored := filepath.Join(root, "vendor")
		key := common.PosixRelative(common.Resolve(src), root)
		if _, already := r[key]; already || !common.IsRegularFile(filepath.Join(vendored, "modules.txt")) {
			continue
		}
		folders := []string{base}
		if aw {
			folders = nil
			for _, u := range wu {
				d, err := common.Within(wd, u)
				if err != nil {
					return nil, nil, err
				}
				folders = append(folders, d)
			}
		}
		var checksums []string
		for _, d := range folders {
			if common.IsRegularFile(filepath.Join(d, "go.sum")) {
				checksums = append(checksums, filepath.Join(d, "go.sum"))
			}
		}
		if aw && common.IsRegularFile(filepath.Join(wd, "go.work.sum")) {
			checksums = append(checksums, filepath.Join(wd, "go.work.sum"))
		}
		z := map[lockfiles.ModVer]string{}
		for _, s := range checksums {
			t, err := common.Text(s)
			if err != nil {
				return nil, nil, err
			}
			zz, _, err := lockfiles.GoSum(t)
			if err != nil {
				return nil, nil, err
			}
			for k, v := range zz {
				z[k] = v
			}
		}
		t, err := common.Text(filepath.Join(vendored, "modules.txt"))
		if err != nil {
			return nil, nil, err
		}
		mods := vendorPackages(t)
		type res struct {
			m   vendorMod
			fs  map[string]archiveFile
			err error
		}
		results := make([]res, len(mods))
		sem := make(chan struct{}, 8)
		var wg sync.WaitGroup
		for i, m := range mods {
			wg.Add(1)
			sem <- struct{}{}
			go func(i int, m vendorMod) {
				defer func() { <-sem; wg.Done() }()
				fs, err := f.moduleContent(m, root, src, z)
				results[i] = res{m: m, fs: fs, err: err}
			}(i, m)
		}
		wg.Wait()
		arc := map[string]res{}
		refusedList := map[string]bool{}
		purl := map[string]string{}
		for _, x := range results {
			name, ver := x.m.pathname, x.m.version
			if x.m.target != "" && x.m.aCVer {
				name, ver = x.m.target, x.m.cversion
			}
			var v any
			if ver != "" {
				v = ver
			}
			en, _ := common.NewEntry("golang", name, v, "file", common.Opts{Hashes: common.Digests{{Alg: "h1", Hex: "x"}}})
			purl[x.m.pathname] = common.Purl(en)
			if x.err != nil {
				refusedList[x.m.pathname] = true
				f.refuse(purl[x.m.pathname], "vendor/: "+x.err.Error())
			} else {
				arc[x.m.pathname] = x
			}
		}
		var names []string
		for n := range arc {
			names = append(names, n)
		}
		for n := range refusedList {
			names = append(names, n)
		}
		sort.SliceStable(names, func(i, j int) bool { return len(names[i]) > len(names[j]) })
		diffs := map[string][]string{}
		ident := 0
		var files []string
		_ = filepath.Walk(vendored, func(p string, i os.FileInfo, err error) error {
			if err != nil || p == vendored {
				return nil
			}
			if i.Mode().IsRegular() || i.Mode()&os.ModeSymlink != 0 {
				files = append(files, p)
			}
			return nil
		})
		common.SortPaths(files)
		for _, p := range files {
			c := common.PosixRelative(vendored, p)
			if c == "modules.txt" {
				continue
			}
			m := ""
			for _, n := range names {
				if strings.HasPrefix(c, n+"/") {
					m = n
					break
				}
			}
			if refusedList[m] {
				continue
			}
			var x archiveFile
			found := false
			if m != "" {
				x, found = arc[m].fs[c[len(m)+1:]]
			}
			li, _ := os.Lstat(p)
			if !found || li.Mode()&os.ModeSymlink != 0 {
				diffs[m] = append(diffs[m], "extra: "+c)
				continue
			}
			b, err := os.ReadFile(p)
			if err == nil && digest.SHA256(b) == x.sha {
				ident++
			} else {
				diffs[m] = append(diffs[m], "changed: "+c)
			}
		}
		for _, m := range sortedKeys(arc) {
			a := arc[m]
			for _, p := range a.m.packages {
				sub := strings.TrimLeft(strings.TrimPrefix(p, m), "/")
				for _, c := range sortedKeys(a.fs) {
					d, n := "", c
					if i := strings.LastIndex(c, "/"); i >= 0 {
						d, n = c[:i], c[i+1:]
					}
					if d != sub || strings.HasSuffix(n, "_test.go") || n == "go.mod" || n == "go.sum" || a.fs[c].ignore {
						continue
					}
					if _, err := os.Stat(filepath.Join(vendored, filepath.FromSlash(m), filepath.FromSlash(c))); err != nil {
						diffs[m] = append(diffs[m], "missing: "+m+"/"+c)
					}
				}
			}
		}
		total := 0
		var ms []string
		for m := range diffs {
			ms = append(ms, m)
		}
		sort.Strings(ms)
		for _, m := range ms {
			l := diffs[m]
			total += len(l)
			p, ok := purl[m]
			if !ok {
				p = "vendor/ of " + key
			}
			f.refuse(p, fmt.Sprintf("vendor/ does not match the verified archive from go.sum: %d diffs (%s)", len(l), strings.Join(firsts(l, 3), "; ")))
		}
		r[key] = VendorSummary{Modules: len(mods), Compares: len(arc), Identical: ident, Diffs: total, RefusedCount: len(diffs) + len(refusedList)}
		order = append(order, key)
	}
	return r, order, nil
}

func sortedKeys[V any](m map[string]V) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

type vendorMod struct {
	pathname, version, target, cversion string
	aCVer                               bool
	packages                            []string
}

// vendorPackages mirrors the oracle step for vendored packages (fermer.py): modules of vendor/modules.txt with their packages (those that have any).
func vendorPackages(t string) []vendorMod {
	var r []vendorMod
	for _, l := range strings.Split(t, "\n") {
		if x, ok := lockfiles.ModuleTxtLine(l); ok {
			r = append(r, vendorMod{pathname: x.Path, version: x.Ver, target: x.Target, cversion: x.CVer, aCVer: x.ACVer})
		} else if l != "" && !strings.HasPrefix(l, "#") && len(r) > 0 {
			r[len(r)-1].packages = append(r[len(r)-1].packages, common.StripPy(l))
		}
	}
	var with []vendorMod
	for _, m := range r {
		if len(m.packages) > 0 {
			with = append(with, m)
		}
	}
	return with
}

// moduleContent: files of a vendor/ module (local replacement: folder of the repository; otherwise the archive verified
// by go.sum), with their sha256 and the "ignore" constraint of the .go files.
func (f *Closure) moduleContent(m vendorMod, root, src string, z map[lockfiles.ModVer]string) (map[string]archiveFile, error) {
	r := map[string]archiveFile{}
	add := func(c string, b []byte) {
		r[c] = archiveFile{digest.SHA256(b), strings.HasSuffix(c, ".go") && reIgnore.Match(b)}
	}
	if m.target != "" && !m.aCVer {
		d := common.Resolve(common.Join(root, m.target))
		s := common.Resolve(src)
		if d != s && !strings.HasPrefix(d, s+"/") {
			return nil, common.Refuse("vendor/: local replacement outside the sources %s", m.target)
		}
		err := filepath.Walk(d, func(p string, i os.FileInfo, err error) error {
			if err != nil || !i.Mode().IsRegular() {
				return nil
			}
			b, err := os.ReadFile(p)
			if err == nil {
				add(common.PosixRelative(d, p), b)
			}
			return nil
		})
		return r, err
	}
	name, ver := m.pathname, m.version
	if m.target != "" {
		name, ver = m.target, m.cversion
	}
	h, ok := z[lockfiles.ModVer{Mod: name, Ver: ver}]
	if !ok {
		return nil, common.Refuse("no archive digest in go.sum")
	}
	b, err := f.Net.Get("https://proxy.golang.org/"+lockfiles.EscapePath(name)+"/@v/"+lockfiles.EscapePath(ver)+".zip", "")
	if err != nil {
		return nil, err
	}
	if calc, err := digest.H1Zip(b); err != nil || calc != h {
		return nil, common.Refuse("archive: h1 digest mismatch")
	}
	a, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return nil, common.Refuse("File is not a zip file")
	}
	for _, x := range a.File {
		if strings.HasSuffix(x.Name, "/") {
			continue
		}
		rc, err := x.Open()
		if err != nil {
			return nil, err
		}
		c, err := io.ReadAll(rc)
		rc.Close()
		if err != nil {
			return nil, err
		}
		rel := strings.TrimPrefix(x.Name, name+"@"+ver+"/")
		add(rel, c)
		if rel == "go.mod" { // requirements of the vendored module, read from its verified archive (SBOM edges)
			f.mu.Lock()
			if f.vendorMods == nil {
				f.vendorMods = map[lockfiles.ModVer][]byte{}
			}
			f.vendorMods[lockfiles.ModVer{Mod: m.pathname, Ver: m.version}] = c
			f.mu.Unlock()
		}
	}
	return r, nil
}

// MavenChecksums mirrors the oracle step for Maven checksums (fermer.py): "sha256  path" per Maven file (Maven's summaryFile).
func MavenChecksums(fs []*File) string {
	var b strings.Builder
	for _, x := range fs {
		if strings.HasPrefix(x.Path, "maven/") {
			b.WriteString(x.SHA256 + "  " + strings.TrimPrefix(x.Path, "maven/") + "\n")
		}
	}
	return b.String()
}
