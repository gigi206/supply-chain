package closure

import (
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"regexp"
	"sort"
	"strconv"
	"strings"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
	"closure/internal/network"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

// What happens before any archive download: reading the lockfiles, derived .pom files, PyPI files,
// Gradle groups, flat npm names. Port of the matching functions of fermer.py.

// DerivedPom is the reason given for a .pom missing from the maven-lockfile lockfile.
const DerivedPom = ".pom missing from the lockfile (derived from the artifact)"

// hermetoRegistries: hosts whose package-lock archive takes Hermeto's flat name.
var hermetoRegistries = map[string]bool{"registry.npmjs.org": true, "registry.yarnpkg.com": true}

// Parsed is the result of reading all the packages.
type Parsed struct {
	Entries []common.Entry
	Edges   []lockfiles.Edge
	Heads   []lockfiles.Node
}

// Read mirrors the oracle read step (fermer.py): one reader per package, derived .pom files for Maven, merge, "flat" mark on the archives
// of a package-lock.
func Read(src string, packages []lockfiles.Package) (Parsed, error) {
	var wasRead Parsed
	flats := map[string]bool{}
	pnpms := map[string]bool{}  // entries of a pnpm-lock.yaml, marked by the type of their package (never by their form)
	mavens := map[string]bool{} // entries of a lockfile.json (maven, x-maven) and their derived .pom: the real mvn fetches them
	for _, pk := range packages {
		l, err := lockfiles.Readers[pk.Type](src, pk.Path, pk.Options)
		if err != nil {
			return Parsed{}, err
		}
		es := l.Entries
		for i := range es {
			es[i].ReadScope = scopeTypes[pk.Type]
			if err := checkFile(src, pk.Path, es[i]); err != nil {
				return Parsed{}, err
			}
			if err := checkLocal(src, pk.Type, pk.Path, es[i]); err != nil {
				return Parsed{}, err
			}
		}
		if pk.Type == "maven" || pk.Type == "x-maven" {
			d, err := derivedPoms(es)
			if err != nil {
				return Parsed{}, err
			}
			es = append(es, d...)
		}
		// the Hermeto backend of the package, kept by the merge (union) for the facade's annotation (chapter C2)
		if b := lockfiles.HermetoBackend(src, pk.Path, pk.Type); b != "" {
			for i := range es {
				es[i].Backends = []string{b}
			}
		}
		if pk.Type == "npm" {
			for _, e := range es {
				flats[common.MergeKey(e)] = true
			}
		}
		if pk.Type == "pnpm" {
			for _, e := range es {
				pnpms[common.MergeKey(e)] = true
			}
		}
		if pk.Type == "maven" || pk.Type == "x-maven" {
			for _, e := range es {
				mavens[common.MergeKey(e)] = true
			}
		}
		wasRead.Entries = append(wasRead.Entries, es...)
		wasRead.Edges = append(wasRead.Edges, l.Edges...)
		wasRead.Heads = append(wasRead.Heads, l.Heads...)
	}
	wasRead.Entries = common.Merge(wasRead.Entries)
	for i := range wasRead.Entries {
		if flats[common.MergeKey(wasRead.Entries[i])] {
			wasRead.Entries[i].Flat = true
		}
		if pnpms[common.MergeKey(wasRead.Entries[i])] {
			wasRead.Entries[i].Pnpm = true
		}
		if mavens[common.MergeKey(wasRead.Entries[i])] {
			wasRead.Entries[i].MavenLock = true // a same file of a generic package, merged, goes to mvn too (N)
		}
	}
	return wasRead, nil
}

// rePlainSegment: one segment of a plain relative path ("." and ".." included).
var rePlainSegment = regexp.MustCompile(`^[A-Za-z0-9._@+-]+$`)

// plainOrRefuse refuses a path that is not plain (segments of [A-Za-z0-9._@+-], "." and ".." included) or that leaves the source
// root once taken from sub, links followed.
func plainOrRefuse(src, sub string, e common.Entry, p string) (string, error) {
	for _, s := range strings.Split(p, "/") {
		if !rePlainSegment.MatchString(s) {
			return "", common.Refuse("%s: local path not in a plain relative form: %s", common.Purl(e), pyrepr.Str(p))
		}
	}
	f, err := common.Within(src, common.Join(sub, p))
	if err != nil {
		return "", common.Refuse("%s: %v", common.Purl(e), err)
	}
	return f, nil
}

// localPathTypes: package types whose reader copies the path of a "local" entry as the lockfile gives it, relative to the
// lockfile's directory (uv editable/directory/virtual, poetry directory, Pipfile path, composer dist path, bundler PATH remote).
// npm, pnpm and yarn (jsLocal) and golang confine their own local paths, taken from the root; maven, nuget and cargo write none.
var localPathTypes = map[string]bool{"uv": true, "x-uv": true, "poetry": true, "pipfile": true, "composer": true, "bundler": true}

// checkLocal: a "local" entry of those types must name a plain path that stays in the source root, links followed (the form and
// confinement steps of checkFile, same messages). "." stays admitted (uv root, bundler root gem); an empty or absolute path is
// refused. Nothing is said of existence: an absent directory stays admitted, as with Hermeto. An entry without a path, and
// composer's "metapackage" marker, are not concerned. Hermeto 0.64.0 refuses a path outside the root for x-uv and bundler
// (measured on 04/12/2026); fermer.py checks nothing: deliberate gap. Owner's decision "Entrées local", 04/12/2026;
// cadrage-local-racine.md.
func checkLocal(src, typ, sub string, e common.Entry) error {
	if e.Source != "local" || !localPathTypes[typ] || e.URL == nil || (typ == "composer" && *e.URL == "metapackage") {
		return nil
	}
	_, err := plainOrRefuse(src, sub, e, *e.URL)
	return err
}

// checkFile: an entry of source "file" names a path in the sources, relative to its lockfile's directory (npm resolved, yarn 1,
// uv path, poetry file); nothing is downloaded for it. Four steps, in this order:
//   - form: its path must be plain (segments of [A-Za-z0-9._@+-], "." and ".." included: no "~", "%", backslash, empty segment
//     or absolute path, whose reading by the package manager is not guessed);
//   - confinement: it must stay in the source root, links followed. Hermeto refuses a path outside the root (PathOutsideRoot,
//     measured on 04/12/2026). Owner's decision "Oui, corrige-le", 04/12/2026; cadrage-chemins-file.md;
//   - existence: the path found by the confinement must exist; a directory is admitted only without a digest (its digest
//     cannot be checked), anything else than a file or a directory is refused;
//   - digests: every digest the lockfile gives must match the file, weak ones included (yarn 1 gives sha1 only), without
//     requiring a strong one (digest.Verify does, so it is not used). Without a digest, nothing more (pattern "no digest").
//     Invariant: a digest written for a file entry has been checked against the bytes in the sources. Owner's decision
//     "Entrées file racine", 04/12/2026; cadrage-file-racine.md.
//
// fermer.py checks none of this, and Hermeto 0.64.0 checks neither existence nor digest (measured on 04/12/2026; it writes no
// digest for these components): deliberate gaps from both. Go's vendor/ (written by the tool) and yarn 2+ zips (confined by
// their reader) are not concerned. The written file's SHA256 stays empty (one): outputs of an admitted entry do not change.
func checkFile(src, sub string, e common.Entry) error {
	if e.Source != "file" || common.A(e.Props, "vendor") || common.Val(e.Form) == common.YarnZip {
		return nil
	}
	p := common.Val(e.URL)
	f, err := plainOrRefuse(src, sub, e, p)
	if err != nil {
		return err
	}
	i, err := os.Stat(f)
	switch {
	case errors.Is(err, fs.ErrNotExist):
		return common.Refuse("%s: local file missing: %s", common.Purl(e), pyrepr.Str(p))
	case err != nil:
		return common.Refuse("%s: local file unreadable: %s: %v", common.Purl(e), pyrepr.Str(p), err)
	case i.IsDir():
		if len(e.Hashes) > 0 {
			return common.Refuse("%s: local path is a directory, the lockfile's digest cannot be checked: %s", common.Purl(e), pyrepr.Str(p))
		}
		return nil
	case !i.Mode().IsRegular():
		return common.Refuse("%s: local path is neither a file nor a directory: %s", common.Purl(e), pyrepr.Str(p))
	}
	if len(e.Hashes) == 0 {
		return nil
	}
	b, err := os.ReadFile(f)
	if err != nil {
		return common.Refuse("%s: local file unreadable: %s: %v", common.Purl(e), pyrepr.Str(p), err)
	}
	for _, h := range e.Hashes {
		calc, err := digest.Hex(h.Alg, b)
		if err != nil {
			return common.Refuse("%s: local file %s: %v", common.Purl(e), pyrepr.Str(p), err)
		}
		if calc != h.Hex {
			return common.Refuse("%s: local file %s: %s digest mismatch: expected %s, got %s", common.Purl(e), pyrepr.Str(p), h.Alg, h.Hex, calc)
		}
	}
	return nil
}

// derivedPoms mirrors the oracle step for derived poms (fermer.py): one entry without a digest per missing .pom of a Maven artifact.
func derivedPoms(es []common.Entry) ([]common.Entry, error) {
	urls := map[string]bool{}
	for _, e := range es {
		if e.Type == "maven" && e.URL != nil {
			urls[*e.URL] = true
		}
	}
	var r []common.Entry
	for _, e := range es {
		u := common.Val(e.URL)
		if e.Type != "maven" || e.Source != "registry" || !strings.HasPrefix(u, "https://") || strings.HasSuffix(u, ".pom") {
			continue
		}
		_, a, _ := strings.Cut(e.Name, "/")
		v := "None"
		if e.Version != nil {
			v = *e.Version
		}
		p := u[:strings.LastIndex(u, "/")] + "/" + a + "-" + v + ".pom"
		if urls[p] {
			continue
		}
		urls[p] = true
		x, err := common.NewEntry("maven", e.Name, e.Version, "registry", common.Opts{URL: common.S(p), Pattern: common.S(DerivedPom)})
		if err != nil {
			return nil, err
		}
		r = append(r, x)
	}
	return r, nil
}

// NpmFlat mirrors the oracle npm flat-name step (fermer.py): flat path of a package-lock archive ("<name>-<version>.tgz", @ removed, / turned into -).
func NpmFlat(e common.Entry) string {
	if !e.Flat || e.Type != "npm" || e.Source != "registry" || !hermetoRegistries[common.URLSplit(common.Val(e.URL)).Host()] {
		return ""
	}
	v := "None"
	if e.Version != nil {
		v = *e.Version
	}
	return "npm/" + strings.ReplaceAll(strings.TrimPrefix(e.Name+"-"+v+".tgz", "@"), "/", "-")
}

// artifactsShared: deps/ paths written by different artifacts of artifacts.lock.yaml (chapter C13, owner's decisions of
// 05/12/2026, "Tous refusés" and "Refuser les deux"). Every entry writing such a path is refused before any download, with a
// reason that does not depend on the order of arrival, and nothing is written there: two contents, or one content under two
// addresses, would otherwise be decided by the first download to arrive. Two artifacts are the same only if every field read
// is equal (a true duplicate, admitted). The paths are those of the functions that write (genericRel, mavenRel). Chapter C14
// adds two refusals, once the subpath of filename is kept: one address with several paths, and a path that is also the
// directory of another. All of them hold across the generic packages of the input, as the merge of the entries does.
func artifactsShared(src string, packages []lockfiles.Package) (map[string]string, error) {
	by := map[string]map[string]bool{}
	byURL := map[string]map[string]bool{}
	for _, pk := range packages {
		if pk.Type != "generic" {
			continue
		}
		l, err := lockfiles.Readers[pk.Type](src, pk.Path, pk.Options)
		if err != nil {
			return nil, err
		}
		for _, e := range l.Entries {
			var rel string
			switch {
			case e.Type == "generic":
				rel = genericRel(e)
			case e.Type == "maven" && strings.Contains(common.Val(e.URL), "://"):
				rel = mavenRel(e)
			default:
				continue
			}
			k, err := json.Marshal(e)
			if err != nil {
				return nil, err
			}
			if by[rel] == nil {
				by[rel] = map[string]bool{}
			}
			by[rel][string(k)] = true
			// the paths of an address: two paths are two different artifacts (the path is read from their fields)
			u := common.Val(e.URL)
			if byURL[u] == nil {
				byURL[u] = map[string]bool{}
			}
			byURL[u][rel] = true
		}
	}
	r := map[string]string{}
	for rel, s := range by {
		if len(s) > 1 {
			r[rel] = "path shared by different artifacts of artifacts.lock.yaml: " + rel
		}
	}
	// chapter C14: the same address given by different artifacts (filename a/x.bin and b/x.bin) is refused, as Hermeto
	// does ("Duplicate download_urls"): the merge of the entries would otherwise keep one path without a word
	for u, s := range byURL {
		if len(s) < 2 {
			continue
		}
		for rel := range s {
			if _, ok := r[rel]; !ok {
				r[rel] = "address shared by different artifacts of artifacts.lock.yaml: " + u
			}
		}
	}
	// chapter C14: a path that is also the directory of another (a and a/x.bin) cannot be written; both are refused, the
	// reason naming the shortest such path, whatever the order of the lockfile
	dirs := map[string]bool{}
	for rel := range by {
		for i := range len(rel) {
			if rel[i] == '/' {
				dirs[rel[:i]] = true
			}
		}
	}
	for rel := range by {
		var c []string
		for i := range len(rel) {
			if rel[i] == '/' && by[rel[:i]] != nil {
				c = append(c, rel[:i])
			}
		}
		if dirs[rel] {
			c = append(c, rel)
		}
		if len(c) == 0 {
			continue
		}
		sort.Strings(c)
		if _, ok := r[rel]; !ok {
			r[rel] = "path is both a file and a directory in artifacts.lock.yaml: " + c[0]
		}
	}
	return r, nil
}

// npmCollisions mirrors the oracle npm collision check (fermer.py): a flat path shared by several archives makes all of them refused.
func npmCollisions(es []common.Entry) map[string]string {
	by := map[string]map[string][2]string{}
	for _, e := range es {
		p := NpmFlat(e)
		if p == "" {
			continue
		}
		if by[p] == nil {
			by[p] = map[string][2]string{}
		}
		k := e.Name + "\x00" + common.Val(e.Version) + "\x00" + common.Val(e.URL) + "\x00" + e.Hashes.Key()
		by[p][k] = [2]string{e.Name, common.Val(e.Version)}
	}
	r := map[string]string{}
	for p, s := range by {
		if len(s) < 2 {
			continue
		}
		var names []string
		for _, x := range s {
			names = append(names, x[0]+" "+x[1])
		}
		sort.Strings(names)
		r[p] = fmt.Sprintf("shared Hermeto flat name: %s (%s)", p, strings.Join(names, ", "))
	}
	return r
}

// WheelCompatible mirrors the oracle wheel compatibility check (fermer.py): superset of the wheels that can be used on the target.
func WheelCompatible(name string, c Target) bool {
	t := strings.Split(name[:len(name)-4], "-")
	if len(t) < 5 {
		return true
	}
	py, abi, flat := strings.Split(t[len(t)-3], "."), t[len(t)-2], strings.Split(t[len(t)-1], ".")
	major, minor, _ := strings.Cut(c.Python, ".")
	reCp := regexp.MustCompile(`^cp` + regexp.QuoteMeta(major) + `\p{Nd}+$`)
	okPy := false
	for _, p := range py {
		if p == "py"+major || p == "py"+major+minor || p == "cp"+major+minor {
			okPy = true
		} else if reCp.MatchString(p) && strings.Contains(abi, "abi3") {
			a, e1 := strconv.Atoi(p[2+len(major):])
			b, e2 := strconv.Atoi(minor)
			if e1 == nil && e2 == nil && a <= b {
				okPy = true
			}
		}
	}
	okFlat := false
	for _, x := range flat {
		if x == "any" || (strings.HasPrefix(x, "manylinux") || strings.HasPrefix(x, "linux")) && strings.HasSuffix(x, "_"+c.Machine) {
			okFlat = true
		}
	}
	return okPy && okFlat
}

func retain(name string, wheels bool, c *Target) bool {
	return !strings.HasSuffix(name, ".whl") || (wheels && (c == nil || WheelCompatible(name, *c)))
}

// pypiFiles mirrors the oracle PyPI file lookup (fermer.py): requirements.txt only gives digests; the index says which file carries them.
// The index is not trusted, the digest is.
func pypiFiles(es []common.Entry, wheels bool, c *Target, net network.Downloader) ([]common.Entry, error) {
	var r []common.Entry
	type key struct{ name, ver string }
	by := map[key][]common.Entry{}
	var order []key
	type direct struct {
		e     common.Entry
		taken bool
	}
	directs := map[key]*direct{}
	var orderD []key
	for _, e := range es {
		u := common.Val(e.URL)
		k := key{e.Name, common.Val(e.Version)}
		switch {
		case e.Type == "pypi" && e.Source == "registry" && !strings.HasPrefix(u, "https://files.pythonhosted.org/"):
			if _, ok := by[k]; !ok {
				order = append(order, k)
			}
			by[k] = append(by[k], e)
		case e.Type == "pypi" && e.Source == "registry":
			taken := retain(common.Unquote(u[strings.LastIndex(u, "/")+1:]), wheels, c)
			if directs[k] == nil {
				directs[k] = &direct{e: e}
				orderD = append(orderD, k)
			}
			directs[k].taken = directs[k].taken || taken
			if taken {
				r = append(r, e)
			}
		default:
			r = append(r, e)
		}
	}
	pattern := func() *string {
		return common.S(fmt.Sprintf("no file for the target %s %s", c.Python, c.Machine))
	}
	if c != nil {
		for _, k := range orderD {
			if d := directs[k]; !d.taken {
				x := d.e
				x.URL, x.Hashes, x.Pattern = nil, nil, pattern()
				r = append(r, x)
			}
		}
	}
	sort.Slice(order, func(i, j int) bool {
		return order[i].name < order[j].name || order[i].name == order[j].name && order[i].ver < order[j].ver
	})
	for _, k := range order {
		l := by[k]
		index := l[0].URL
		if index != nil && *index != "https://pypi.org/simple" && *index != "https://pypi.org/simple/" {
			return nil, common.Refuse("unexpected index: %s", *index)
		}
		wantedList := map[string]bool{}
		for _, e := range l {
			if h, ok := e.Hashes.Get("sha256"); ok {
				wantedList[h] = true
			}
		}
		if len(wantedList) == 0 {
			r = append(r, l...)
			continue
		}
		indexURL := "https://pypi.org/simple/" + k.name + "/"
		b, err := net.Get(indexURL, "application/vnd.pypi.simple.v1+json")
		if err != nil {
			return nil, err
		}
		v, err := common.ReadJSON(string(b))
		if err != nil {
			return nil, err
		}
		d, err := common.IsDict(v, "index")
		if err != nil {
			return nil, err
		}
		fs, ok := d.Get("files").([]any)
		if !ok {
			return nil, common.Refuse("index: unreadable files")
		}
		type file struct{ name, url, sha string }
		var with, taken []file
		for _, fv := range fs {
			f, ok := fv.(*value.Object)
			if !ok {
				continue
			}
			hs, _ := f.Get("hashes").(*value.Object)
			sha, _ := hs.Get("sha256").(string)
			if !wantedList[sha] {
				continue
			}
			name, _ := f.Get("filename").(string)
			if name == "" {
				return nil, common.Refuse("index: unreadable filename for %s %s", k.name, k.ver)
			}
			url, _ := f.Get("url").(string)
			if url == "" {
				return nil, common.Refuse("index: unreadable url for %s", name)
			}
			// registry proxy (cadrage-mandataire-2.md): a proxied index gives relative links, resolved against the index URL
			// actually requested and admitted only under the proxy's files prefix; without a proxy the link is kept as given
			if r, ok := net.(network.IndexResolver); ok {
				if url, err = r.Resolve(indexURL, url); err != nil {
					return nil, err
				}
			}
			x := file{name, url, sha}
			with = append(with, x)
			if retain(name, wheels, c) {
				taken = append(taken, x)
			}
		}
		if len(taken) == 0 && c != nil && len(with) > 0 {
			x := l[0]
			x.URL, x.Hashes, x.Pattern = nil, nil, pattern()
			r = append(r, x)
			continue
		}
		if len(taken) == 0 {
			s := ""
			if !wheels {
				s = " (source archives only)"
			}
			return nil, common.Refuse("%s %s: no file of the index has a lockfile digest%s", k.name, k.ver, s)
		}
		for _, f := range taken {
			x := l[0]
			x.URL, x.Hashes = common.S(f.url), common.Digests{{Alg: "sha256", Hex: f.sha}}
			r = append(r, x)
		}
	}
	return r, nil
}

// gradleGroups mirrors the oracle Gradle groups step (fermer.py): one entry per file, with the accepted values (also-trust included);
// the digest kept per algorithm is the smallest of the accepted ones (min in the oracle).
func gradleGroups(es []common.Entry) []common.Entry {
	var r []common.Entry
	idx := map[string]int{}
	algOrder := map[int][]string{}
	for _, e := range es {
		u := common.Val(e.URL)
		if e.Type == "maven" && u != "" && !strings.Contains(u, "://") && len(e.Hashes) > 0 {
			k := e.Name + "\x00" + common.Val(e.Version) + "\x00" + u
			i, ok := idx[k]
			if !ok {
				x := e
				x.Values = map[string][]string{}
				r = append(r, x)
				i = len(r) - 1
				idx[k] = i
			}
			for _, h := range e.Hashes {
				if _, isSeen := r[i].Values[h.Alg]; !isSeen {
					algOrder[i] = append(algOrder[i], h.Alg)
				}
				if !common.A(r[i].Values[h.Alg], h.Hex) {
					r[i].Values[h.Alg] = append(r[i].Values[h.Alg], h.Hex)
				}
			}
			continue
		}
		r = append(r, e)
	}
	for _, i := range idx {
		var hs common.Digests
		for _, a := range algOrder[i] {
			sort.Strings(r[i].Values[a])
			hs = append(hs, common.Digest{Alg: a, Hex: r[i].Values[a][0]})
		}
		r[i].Hashes = hs
	}
	return r
}

type moduleKey struct{ name, ver string }

// gradleModules mirrors the oracle Gradle modules step (fermer.py): the entry of each component's .module, if there is only one.
func gradleModules(es []common.Entry) map[moduleKey]common.Entry {
	by := map[moduleKey][]common.Entry{}
	for _, e := range es {
		if e.Type != "maven" || e.Values == nil {
			continue
		}
		_, a, _ := strings.Cut(e.Name, "/")
		if common.Val(e.URL) == a+"-"+common.Val(e.Version)+".module" {
			k := moduleKey{e.Name, common.Val(e.Version)}
			by[k] = append(by[k], e)
		}
	}
	r := map[moduleKey]common.Entry{}
	for k, v := range by {
		if len(v) == 1 {
			r[k] = v[0]
		}
	}
	return r
}

var moduleForm = regexp.MustCompile(`^(?:\.\./([A-Za-z0-9+._~\-]+)/)?([A-Za-z0-9@!+._~\-]+)$`)

// moduleURL mirrors the oracle Gradle module address step (fermer.py): files[] of a Gradle module, a single address for the name, in two forms.
func moduleURL(b []byte, name string) (string, error) {
	v, err := common.ReadJSON(string(b))
	if err != nil {
		return "", err
	}
	j, err := common.IsDict(v, "Gradle module")
	if err != nil {
		return "", err
	}
	unexpected := common.Refuse("Gradle module: unexpected form (variants, files, name, url)")
	vs, ok := j.Get("variants").([]any)
	if !ok {
		return "", unexpected
	}
	urls := map[string]bool{}
	for _, vv := range vs {
		vo, ok := vv.(*value.Object)
		if !ok {
			return "", unexpected
		}
		fs := []any{}
		if vo.A("files") {
			if fs, ok = vo.Get("files").([]any); !ok {
				return "", unexpected
			}
		}
		for _, fv := range fs {
			f, ok := fv.(*value.Object)
			if !ok {
				return "", unexpected
			}
			n, ok1 := f.Get("name").(string)
			u, ok2 := f.Get("url").(string)
			if !ok1 || !ok2 {
				return "", unexpected
			}
			if n == name {
				urls[u] = true
			}
		}
	}
	if len(urls) != 1 {
		return "", common.Refuse("Gradle module: %d URLs for %s", len(urls), name)
	}
	var u string
	for x := range urls {
		u = x
	}
	m := moduleForm.FindStringSubmatch(u)
	if m == nil || m[1] == "." || m[1] == ".." || m[2] == "." || m[2] == ".." {
		return "", common.Refuse("%s", truncRepr("Gradle module: unexpected URL ", u, 200))
	}
	return u, nil
}

// truncRepr mirrors the Python expression f"{text}{v!r}"[:n].
func truncRepr(text, v string, n int) string {
	return pyrepr.Truncated(text+pyrepr.Str(v), n)
}
