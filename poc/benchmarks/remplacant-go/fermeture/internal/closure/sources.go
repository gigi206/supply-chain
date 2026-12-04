package closure

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/md5"
	"encoding/hex"
	"fmt"
	"io"
	"path"
	"regexp"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

// One method per source: returns the completed entry (sha256 of the written file, real name...), or a refusal.

func (f *Closure) writeEntry(e common.Entry, rel string, b []byte, url string, proof []string) (common.Entry, error) {
	s, err := f.Write(rel, b, url, proof, []string{common.Purl(e)})
	if err != nil {
		return common.Entry{}, err
	}
	e.SHA256 = &s
	return e, nil
}

func (f *Closure) downloadVerify(e common.Entry, url string) ([]byte, []string, error) {
	b, err := f.Net.Get(url, "")
	if err != nil {
		return nil, nil, err
	}
	ok, err := digest.Verify(b, e.Hashes)
	return b, ok, err
}

func version(e common.Entry) string {
	if e.Version == nil {
		return "None"
	}
	return *e.Version
}

func (f *Closure) npm(e common.Entry) (common.Entry, error) {
	base := e.Name[strings.LastIndex(e.Name, "/")+1:]
	url := common.Val(e.URL)
	if url == "" {
		url = "https://registry.npmjs.org/" + e.Name + "/-/" + base + "-" + version(e) + ".tgz"
	}
	flat := NpmFlat(e)
	if r, ok := f.collisions[flat]; flat != "" && ok {
		return common.Entry{}, common.Refuse("%s", r)
	}
	b, ok, err := f.downloadVerify(e, url)
	if err != nil {
		return common.Entry{}, err
	}
	nf := urlName(url)
	var rel string
	switch {
	case flat != "":
		if _, err := SafeRel("npm/" + e.Name + "/-/" + nf); err != nil {
			return common.Entry{}, err
		}
		rel = flat
	case e.Source == "registre":
		rel = "npm/" + e.Name + "/-/" + nf
	default:
		rel = "npm-url/" + digest.SHA256([]byte(url))[:16] + "/" + nf
		n, v, err := common.NpmName(b)
		if err != nil {
			return common.Entry{}, common.Refuse("archive npm illisible : %v", err)
		}
		if n != nil && *n != "" {
			e.Name = *n
		}
		if v != nil && *v != "" {
			e.Version = v
		}
	}
	return f.writeEntry(e, rel, b, url, ok)
}

// yarn: the yarn 2+ lockfile gives the digest of the zip that yarn builds. The .tgz is verified here against the digest
// the registry publishes (trust on first use), and at build time by yarn ("deferred" proof).
func (f *Closure) yarn(e common.Entry) (common.Entry, error) {
	if e.Source != "registre" || e.URL != nil && *e.URL != "" {
		return common.Entry{}, common.Refuse("yarn 2+ : archive par URL, l'empreinte du verrou est celle du zip de yarn")
	}
	m, err := f.Net.Get("https://registry.npmjs.org/"+e.Name+"/"+version(e), "")
	if err != nil {
		return common.Entry{}, err
	}
	v, err := common.ReadJSON(string(m))
	if err != nil {
		return common.Entry{}, err
	}
	d, _ := v.(*value.Object)
	dist, _ := d.Get("dist").(*value.Object)
	integ, ok := dist.Get("integrity").(string)
	if !ok {
		return common.Entry{}, common.Refuse("registre : integrity absente pour %s %s", e.Name, version(e))
	}
	h, err := common.SRI(integ)
	if err != nil {
		return common.Entry{}, err
	}
	base := e.Name[strings.LastIndex(e.Name, "/")+1:]
	url := "https://registry.npmjs.org/" + e.Name + "/-/" + base + "-" + version(e) + ".tgz"
	b, err := f.Net.Get(url, "")
	if err != nil {
		return common.Entry{}, err
	}
	okv, err := digest.Verify(b, h)
	if err != nil {
		return common.Entry{}, err
	}
	purl := common.Purl(e)
	e.Hashes = nil
	s, err := f.Write("npm/"+e.Name+"/-/"+base+"-"+version(e)+".tgz", b, url, append(okv, "registre", "différée : checksum de yarn.lock"), []string{purl})
	if err != nil {
		return common.Entry{}, err
	}
	e.SHA256 = &s
	return e, nil
}

func (f *Closure) pypi(e common.Entry) (common.Entry, error) {
	u := common.Val(e.URL)
	if e.Source == "url" || strings.HasPrefix(u, "https://files.pythonhosted.org/") {
		b, ok, err := f.downloadVerify(e, u)
		if err != nil {
			return common.Entry{}, err
		}
		return f.writeEntry(e, "pip/"+urlName(u), b, u, ok)
	}
	return common.Entry{}, common.Refuse("pypi : sans adresse")
}

func (f *Closure) cargo(e common.Entry) (common.Entry, error) {
	u := common.Val(e.URL)
	b, ok, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	return f.writeEntry(e, "cargo/"+e.Name+"-"+version(e)+".crate", b, u, ok)
}

func (f *Closure) golang(e common.Entry) (common.Entry, error) {
	u := common.Val(e.URL)
	b, ok, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	return f.writeEntry(e, GO+"/"+lockfiles.EscapePath(e.Name)+"/@v/"+lockfiles.EscapePath(version(e))+".zip", b, u, ok)
}

func (f *Closure) gem(e common.Entry) (common.Entry, error) {
	u := strings.ReplaceAll(common.Val(e.URL), "http://rubygems.org/", "https://rubygems.org/")
	b, ok, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	return f.writeEntry(e, "gem/"+common.FinalName(u), b, u, ok)
}

func (f *Closure) maven(e common.Entry) (common.Entry, error) {
	u := common.Val(e.URL)
	if !strings.Contains(u, "://") {
		return f.gradle(e)
	}
	b, ok, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	g, a, _ := strings.Cut(e.Name, "/")
	rel := "maven/" + strings.ReplaceAll(g, ".", "/") + "/" + a + "/" + version(e) + "/" + common.FinalName(common.URLSplit(u).Path)
	return f.writeEntry(e, rel, b, u, ok)
}

// gradle: verification-metadata.xml gives the file name, not the repository: only the Maven repositories of the reviewed
// settings are tried, in order.
func (f *Closure) gradle(e common.Entry) (common.Entry, error) {
	repos := f.Settings.MavenRepos
	if len(repos) == 0 {
		return common.Entry{}, common.Refuse("Gradle : le verrou ne dit pas le dépôt, et le réglage relu n'en donne aucun")
	}
	if e.Values == nil {
		return common.Entry{}, common.Refuse("Gradle : entrée sans empreinte")
	}
	g, a, _ := strings.Cut(e.Name, "/")
	folder := strings.ReplaceAll(g, ".", "/") + "/" + a + "/" + version(e)
	rel, err := SafeRel("maven/" + folder + "/" + common.Val(e.URL))
	if err != nil {
		return common.Entry{}, err
	}
	var failures []*common.Refusal
	for _, d := range repos {
		u := d + "/" + folder + "/" + common.Val(e.URL)
		b, err := f.Net.Get(u, "")
		if err != nil {
			r, _ := err.(*common.Refusal)
			if r == nil {
				r = common.Refuse("%v", err)
			}
			failures = append(failures, r)
			continue
		}
		ok, err := digest.VerifyAmong(b, e.Values)
		if err != nil {
			return common.Entry{}, err
		}
		return f.writeGradle(e, rel, b, u, ok, nil, "")
	}
	not404 := false
	for _, x := range failures {
		if x.Code != 404 {
			not404 = true
		}
	}
	if not404 {
		isSeen := map[string]int{}
		for _, x := range failures {
			if x.Code != 0 {
				isSeen[fmt.Sprint(x.Code)]++
			} else {
				isSeen[x.Reason]++
			}
		}
		var ks []string
		for k := range isSeen {
			ks = append(ks, k)
		}
		sort.Strings(ks)
		var parts []string
		for _, k := range ks {
			parts = append(parts, fmt.Sprintf("%s : %d", k, isSeen[k]))
		}
		m := fmt.Sprintf("Gradle : %s non servi par les %d dépôts du réglage (%s)", common.Val(e.URL), len(repos), strings.Join(parts, " ; "))
		return common.Entry{}, common.Refuse("%s", pyrepr.Truncated(m, 400))
	}
	if m, ok := f.modules[moduleKey{e.Name, common.Val(e.Version)}]; ok && common.Val(m.URL) != common.Val(e.URL) {
		return f.gradleModule(e, m, repos, folder)
	}
	return common.Entry{}, common.Refuse("Gradle : %s absent des %d dépôts du réglage", common.Val(e.URL), len(repos))
}

func (f *Closure) writeGradle(e common.Entry, rel string, b []byte, u string, ok map[string]string, extra []string, note string) (common.Entry, error) {
	purl := common.Purl(e)
	var algs []string
	for a := range ok {
		algs = append(algs, a)
	}
	sort.Strings(algs)
	var hs common.Digests
	for _, a := range algs {
		hs = append(hs, common.Digest{Alg: a, Hex: ok[a]})
	}
	e.Values = nil
	e.URL, e.Hashes = &u, hs
	if note != "" {
		e.Note = &note
	}
	s, err := f.Write(rel, b, u, append(algs, extra...), []string{purl})
	if err != nil {
		return common.Entry{}, err
	}
	e.SHA256 = &s
	return e, nil
}

// gradleModule: the lockfile sometimes names a file the way the component's Gradle module does; the address is
// then in files[] of that .module, read only after its digest is verified (oracle correction 14).
func (f *Closure) gradleModule(e, m common.Entry, repos []string, folder string) (common.Entry, error) {
	for _, d := range repos {
		bm, err := f.Net.Get(d+"/"+folder+"/"+common.Val(m.URL), "")
		if err != nil {
			continue
		}
		if _, err := digest.VerifyAmong(bm, m.Values); err != nil {
			return common.Entry{}, err
		}
		target, err := moduleURL(bm, common.Val(e.URL))
		if err != nil {
			return common.Entry{}, err
		}
		pathname := path.Clean(folder + "/" + target)
		rel, err := SafeRel("maven/" + pathname)
		if err != nil {
			return common.Entry{}, err
		}
		u := d + "/" + pathname
		b, err := f.Net.Get(u, "")
		if err != nil {
			return common.Entry{}, err
		}
		ok, err := digest.VerifyAmong(b, e.Values)
		if err != nil {
			return common.Entry{}, err
		}
		note := fmt.Sprintf("adresse lue dans %s vérifié : %s -> %s", common.Val(m.URL), common.Val(e.URL), target)
		return f.writeGradle(e, rel, b, u, ok, []string{"adresse du .module"}, note)
	}
	return common.Entry{}, common.Refuse("Gradle : %s absent des %d dépôts du réglage, et %s aussi", common.Val(e.URL), len(repos), common.Val(m.URL))
}

func (f *Closure) nuget(e common.Entry) (common.Entry, error) {
	i, v := strings.ToLower(e.Name), strings.ToLower(version(e))
	url := "https://api.nuget.org/v3-flatcontainer/" + i + "/" + v + "/" + i + "." + v + ".nupkg"
	b, err := f.Net.Get(url, "")
	if err != nil {
		return common.Entry{}, err
	}
	rel, err := SafeRel("nuget/" + i + "/" + v + "/" + i + "." + v + ".nupkg")
	if err != nil {
		return common.Entry{}, err
	}
	if common.Val(e.Form) == common.NugetUnsigned {
		without, err := digest.NugetUnsigned(b)
		if err != nil {
			return common.Entry{}, err
		}
		ok, err := digest.Verify(without, e.Hashes)
		if err != nil {
			return common.Entry{}, err
		}
		purl := common.Purl(e)
		e.Hashes = nil
		e.Note = common.S("contentHash du verrou vérifié (sha512 du paquet sans sa signature de dépôt)")
		s, err := f.Write(rel, b, url, append(ok, "sans signature de dépôt"), []string{purl})
		if err != nil {
			return common.Entry{}, err
		}
		e.SHA256 = &s
		return e, nil
	}
	ok, err := digest.Verify(b, e.Hashes)
	if err != nil {
		return common.Entry{}, err
	}
	return f.writeEntry(e, rel, b, url, ok)
}

// composer: distribution by address (zip or tar), with a reviewed supplement (the lockfile has at best a sha1).
func (f *Closure) composer(e common.Entry) (common.Entry, error) {
	u := common.Val(e.URL)
	b, ok, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	n := urlName(u)
	if n == "" {
		n = "dist"
	}
	return f.writeEntry(e, "composer/"+e.Name+"/"+version(e)+"/"+n, b, u, ok)
}

func (f *Closure) generic(e common.Entry) (common.Entry, error) {
	u := common.Val(e.URL)
	b, ok, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	n := urlName(u)
	var rel string
	switch {
	case common.A(e.Props, "conan"):
		if n == "" {
			n = "archive"
		}
		rel = "conan-sources/" + e.Name + "/" + version(e) + "/" + n
	case common.A(e.Props, "cmake"):
		if n == "" {
			n = "archive"
		}
		rel = "cmake/" + e.Name + "/" + n
	case common.A(e.Props, "meson"):
		rel = "meson/" + e.Name
	default:
		rel = "fichiers/" + e.Name
	}
	return f.writeEntry(e, rel, b, u, ok)
}

// rpm: new reader, no oracle. Hermeto layout: rpm/<arch>/<repository>/<file>.
func (f *Closure) rpm(e common.Entry) (common.Entry, error) {
	u := common.Val(e.URL)
	b, ok, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	arch, _ := e.Qualif.Get("arch")
	repo, _ := e.Qualif.Get("repository_id")
	if repo == "" {
		repo = "sans-depot"
	}
	return f.writeEntry(e, "rpm/"+arch+"/"+repo+"/"+urlName(u), b, u, ok)
}

// --- conan: ConanCenter recipes and conandata.yml sources ---

const conanCenter = "https://center2.conan.io/v2/conans"

var conanFiles = []string{"conanmanifest.txt", "conanfile.py", "conan_export.tgz", "conan_sources.tgz"}

// tgzMembers follows membres_tgz: {name: md5} of the regular files of a recipe .tgz.
func tgzMembers(b []byte) (map[string]string, error) {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return nil, common.Refuse("conan : archive illisible : %v", err)
	}
	t := tar.NewReader(z)
	r := map[string]string{}
	for {
		h, err := t.Next()
		if err == io.EOF {
			return r, nil
		}
		if err != nil {
			return nil, common.Refuse("conan : archive illisible : %v", err)
		}
		if h.Typeflag == tar.TypeDir {
			continue
		}
		name := strings.TrimRight(h.Name, "/")
		if h.Typeflag != tar.TypeReg {
			return nil, common.Refuse("conan : membre non ordinaire %s", common.ReprStr(pyrepr.Truncated(name, 80)))
		}
		if _, ok := r[name]; ok {
			return nil, common.Refuse("conan : membre en double %s", common.ReprStr(pyrepr.Truncated(name, 80)))
		}
		c, err := io.ReadAll(t)
		if err != nil {
			return nil, common.Refuse("conan : archive illisible : %v", err)
		}
		s := md5.Sum(c)
		r[name] = hex.EncodeToString(s[:])
	}
}

type recipeFile struct {
	url string
	b   []byte
}

var (
	reDigits   = regexp.MustCompile(`^[0-9]+$`)
	reManifest = regexp.MustCompile(`^([^` + common.PyWhitespace + `]+): ([0-9a-f]{32})$`)
)

// conanRecipe follows recette_conan: recipe at the lockfile's revision, verified in full (revision = md5 of the
// manifest without its first line; each file and member against the manifest's md5; nothing extra and nothing missing).
func (f *Closure) conanRecipe(e common.Entry) (map[string]recipeFile, error) {
	if _, ok := e.Qualif.Get("user"); ok {
		return nil, common.Refuse("conan : user/channel, recette hors de ConanCenter")
	}
	if _, ok := e.Qualif.Get("channel"); ok {
		return nil, common.Refuse("conan : user/channel, recette hors de ConanCenter")
	}
	rrev, ok := e.Qualif.Get("rrev")
	if !ok {
		return nil, common.Refuse("conan : entrée sans révision de recette")
	}
	base := conanCenter + "/" + common.Quote(e.Name, "") + "/" + common.Quote(version(e), "") + "/_/_/revisions/" + rrev + "/files"
	lb, err := f.Net.Get(base, "")
	if err != nil {
		return nil, err
	}
	v, err := common.ReadJSON(strings.ToValidUTF8(string(lb), "�"))
	if err != nil {
		return nil, err
	}
	d, _ := v.(*value.Object)
	fs, ok := d.Get("files").(*value.Object)
	if d == nil || !ok {
		return nil, common.Refuse("conan : liste des fichiers illisible")
	}
	var names []string
	for _, n := range fs.Keys() {
		if !strings.HasPrefix(n, "metadata/") {
			names = append(names, n)
		}
	}
	sort.Strings(names)
	for _, n := range names {
		if !common.A(conanFiles, n) {
			return nil, common.Refuse("conan : fichiers de recette non prévus %s", common.ReprList(firsts(names, 6)))
		}
	}
	for _, n := range conanFiles[:3] {
		if !common.A(names, n) {
			return nil, common.Refuse("conan : fichiers de recette non prévus %s", common.ReprList(firsts(names, 6)))
		}
	}
	bs := map[string]recipeFile{}
	for _, n := range names {
		b, err := f.Net.Get(base+"/"+n, "")
		if err != nil {
			return nil, err
		}
		bs[n] = recipeFile{base + "/" + n, b}
	}
	man := bs["conanmanifest.txt"].b
	head, body, sep := bytes.Cut(man, []byte("\n"))
	if !sep || !reDigits.Match(head) || hexMD5(body) != rrev {
		return nil, common.Refuse("conan : la révision n'est pas le md5 du manifeste")
	}
	expected := map[string]string{}
	var lines []string
	if bytes.HasSuffix(body, []byte("\n")) {
		lines = strings.Split(strings.ToValidUTF8(string(body), "�"), "\n")
		lines = lines[:len(lines)-1]
	} else {
		lines = []string{"\x00"}
	}
	for _, l := range lines {
		m := reManifest.FindStringSubmatch(l)
		if m == nil {
			return nil, common.Refuse("conan : manifeste illisible")
		}
		if _, ok := expected[m[1]]; ok {
			return nil, common.Refuse("conan : manifeste illisible")
		}
		expected[m[1]] = m[2]
	}
	seen := map[string]string{"conanfile.py": hexMD5(bs["conanfile.py"].b)}
	for _, x := range [][2]string{{"conan_export.tgz", ""}, {"conan_sources.tgz", "export_source/"}} {
		fr, ok := bs[x[0]]
		if !ok {
			continue
		}
		ms, err := tgzMembers(fr.b)
		if err != nil {
			return nil, err
		}
		var keys []string
		for k := range ms {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		for _, n := range keys {
			if _, ok := seen[x[1]+n]; ok {
				return nil, common.Refuse("conan : %s en double", x[1]+n)
			}
			seen[x[1]+n] = ms[n]
		}
	}
	var diff []string
	for k := range union(seen, expected) {
		if seen[k] != expected[k] {
			diff = append(diff, k)
		}
	}
	if len(diff) > 0 {
		sort.Strings(diff)
		return nil, common.Refuse("conan : fichiers et manifeste en désaccord (%d : %s)", len(diff), common.ReprList(firsts(diff, 3)))
	}
	return bs, nil
}

func hexMD5(b []byte) string {
	s := md5.Sum(b)
	return hex.EncodeToString(s[:])
}

func firsts(l []string, n int) []string {
	if len(l) > n {
		return l[:n]
	}
	return l
}

func union(a, b map[string]string) map[string]bool {
	r := map[string]bool{}
	for k := range a {
		r[k] = true
	}
	for k := range b {
		r[k] = true
	}
	return r
}

// conan: recipe verified in full, then a reviewed sha256 (supplement, key = address) required for each file,
// before the first write. One component per file.
func (f *Closure) conan(e common.Entry) ([]common.Entry, error) {
	bs, err := f.conanRecipe(e)
	if err != nil {
		return nil, err
	}
	var names []string
	for n := range bs {
		names = append(names, n)
	}
	sort.Strings(names)
	without := 0
	for _, n := range names {
		if _, ok := f.Supplement[bs[n].url]; !ok {
			without++
		}
	}
	if without > 0 {
		return nil, common.Refuse("conan : sha256 relu absent du complément pour %d fichiers de la recette", without)
	}
	oks := map[string][]string{}
	for _, n := range names {
		ok, err := digest.Verify(bs[n].b, f.Supplement[bs[n].url])
		if err != nil {
			return nil, err
		}
		oks[n] = ok
	}
	rrev, _ := e.Qualif.Get("rrev")
	var r []common.Entry
	for _, n := range names {
		done := e
		u := bs[n].url
		done.URL, done.Hashes, done.Pattern = &u, f.Supplement[u], nil
		s, err := f.Write("conan/"+e.Name+"/"+version(e)+"/"+rrev+"/"+n, bs[n].b, u, append(oks[n], "révision et manifeste (md5)"), []string{common.Purl(done)})
		if err != nil {
			return nil, err
		}
		done.SHA256 = &s
		r = append(r, done)
	}
	return r, nil
}
