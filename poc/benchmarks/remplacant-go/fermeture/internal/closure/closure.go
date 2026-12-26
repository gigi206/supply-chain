// Package closure downloads a project's closure from its lockfiles and verifies each file before writing it
// (part R). Port of the Closure class and of the main closing function of fermer.py (frozen at 2c396824): same paths,
// same proofs, same refusals.
package closure

import (
	"errors"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"sort"
	"strings"
	"sync"
	"unicode"
	"unicode/utf8"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// GO is the layout of Go's download cache (the one from Hermeto 0.64.0).
const GO = "gomod/pkg/mod/cache/download"

// File is a file written under deps/: path, address, size, sha256, proof, and the PURLs it carries.
type File struct {
	Path, URL string
	Size      int
	SHA256    string
	Proof     []string
	Purls     []string
}

// RefusalPurl is a refusal attached to a PURL.
type RefusalPurl struct{ Purl, Reason string }

// RefusedEntry is a refused entry, with its reason.
type RefusedEntry struct {
	Entry  common.Entry
	Reason string
}

// Closure holds the state of one run.
type Closure struct {
	Output     string
	Supplement map[string]common.Digests // key: file address or PURL
	Wheels     bool
	Settings   Settings
	Net        network.Downloader
	Git        string // absolute path of git

	mu             sync.Mutex
	Files          []*File
	Refusal        []RefusalPurl
	RefusedEntries []RefusedEntry
	Missing        []string
	GitNotes       map[string]string
	DistroUnknown  []string // deb repositories whose InRelease gives no distribution number: "<id>: <suite>"
	seen           map[string]string
	records        map[string]*File  // deps/ path -> its line of Files, made under mu by the first writer (C13)
	shared         map[string]string // deps/ path written by different artifacts of artifacts.lock.yaml -> reason (C13)
	gitDone        map[string]*sync.Mutex
	modules        map[moduleKey]common.Entry
	collisions     map[string]string
	debRepos       map[string]*debRepo
	vendorMods     map[lockfiles.ModVer][]byte // go.mod of vendored modules, from their verified archives
	goZips         map[lockfiles.ModVer][]byte // archives written by go and controlled (gomod.go), for the vendor/ comparison
	yarnCond       map[nameVersion]bool        // yarn 2+ packages with conditions in yarn.lock (yarn.go)
	goRefused      map[lockfiles.ModVer]string // modules of a gomod package refused (nothing of the package written) -> why
	pip            *pipState                   // wheels by the real pip (pip.go)
}

// NewClosure prepares a closure targeting output.
func NewClosure(output string, supplement map[string]common.Digests, wheels bool, r Settings, net network.Downloader, git string) *Closure {
	if supplement == nil {
		supplement = map[string]common.Digests{}
	}
	return &Closure{Output: output, Supplement: supplement, Wheels: wheels, Settings: r, Net: net, Git: git,
		GitNotes: map[string]string{}, seen: map[string]string{}, records: map[string]*File{}, gitDone: map[string]*sync.Mutex{},
		pip: &pipState{}}
}

var reOn = regexp.MustCompile(`^[A-Za-z0-9@!+._~][A-Za-z0-9@!+._~/\-]*$`)

// SafeRel mirrors the oracle safe-path check (fermer.py): expected relative file name, without "..". Paths under files/
// (generic artifacts by address) follow a wider rule instead (chapter C14, owner's choice "Tout sauf contrôle", 05/12/2026):
// any character but control characters (Unicode Cc) and invalid UTF-8, and no empty, "." or ".." segment, as Hermeto lays
// such names under deps/generic; the oracle keeps its list there too, an intended difference.
func SafeRel(name string) (string, error) {
	if rest, ok := strings.CutPrefix(name, "files/"); ok {
		bad := !utf8.ValidString(rest) || strings.IndexFunc(rest, unicode.IsControl) >= 0
		for _, s := range strings.Split(rest, "/") {
			bad = bad || s == "" || s == "." || s == ".."
		}
		if bad {
			return "", common.Refuse("unexpected file name: %s", common.ReprStr(name))
		}
		return name, nil
	}
	if !reOn.MatchString(name) || common.A(common.PosixParts(name), "..") {
		return "", common.Refuse("unexpected file name: %s", common.ReprStr(name))
	}
	return name, nil
}

// Write mirrors the oracle write step (fermer.py): writes b under deps/rel (partial file, then renamed), only once per path.
// Unlike the oracle (chapter C13), the line of Files is made under the lock by the first writer: a later writer of the same
// content always adds its PURLs to it, even before the file is written, and the address and proof kept are the smallest pair
// in byte order, whatever the order of arrival. A second content for the path is still refused ("two contents").
func (f *Closure) Write(rel string, b []byte, url string, proof []string, purls []string) (string, error) {
	if _, err := SafeRel(rel); err != nil {
		return "", err
	}
	s := digest.SHA256(b)
	f.mu.Lock()
	if r, ok := f.records[rel]; ok {
		defer f.mu.Unlock()
		if r.SHA256 != s {
			return "", common.Refuse("two contents for %s", rel)
		}
		r.Purls = common.SortedSet(append(r.Purls, purls...))
		if before(url, proof, r.URL, r.Proof) {
			r.URL, r.Proof = url, append([]string(nil), proof...)
		}
		return s, nil
	}
	r := &File{Path: rel, URL: url, Size: len(b), SHA256: s, Proof: append([]string(nil), proof...), Purls: common.SortedSet(purls)}
	f.records[rel] = r
	f.seen[rel] = s
	f.mu.Unlock()
	p := filepath.Join(f.Output, "deps", filepath.FromSlash(rel))
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		return "", err
	}
	t := p + ".partial"
	if err := os.WriteFile(t, b, 0o644); err != nil {
		return "", err
	}
	if err := os.Rename(t, p); err != nil {
		return "", err
	}
	f.mu.Lock()
	f.Files = append(f.Files, r)
	f.mu.Unlock()
	return s, nil
}

// Record lists in closure.json a file a package manager already wrote under deps/ (pnpm's store, pnpm.go), without rewriting
// it (its mode, the executable bit among them, stays pnpm's). A second content for the path is refused, as in Write.
func (f *Closure) Record(rel string, size int, sha256 string, proof, purls []string) error {
	if _, err := SafeRel(rel); err != nil {
		return err
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	if r, ok := f.records[rel]; ok {
		if r.SHA256 != sha256 {
			return common.Refuse("two contents for %s", rel)
		}
		r.Purls = common.SortedSet(append(r.Purls, purls...))
		return nil
	}
	r := &File{Path: rel, Size: size, SHA256: sha256, Proof: append([]string(nil), proof...), Purls: common.SortedSet(purls)}
	f.records[rel], f.seen[rel] = r, sha256
	f.Files = append(f.Files, r)
	return nil
}

// before orders two (address, proof) pairs in byte order: the pair kept for a file does not depend on the order of arrival.
func before(url string, proof []string, url2 string, proof2 []string) bool {
	if url != url2 {
		return url < url2
	}
	return strings.Join(proof, "\x00") < strings.Join(proof2, "\x00")
}

// refuse records a refusal that is not tied to an entry (Go vendor/).
func (f *Closure) refuse(purl, reason string) {
	f.mu.Lock()
	f.Refusal = append(f.Refusal, RefusalPurl{purl, reason})
	f.mu.Unlock()
}

// refuseEntry refuses an entry of the closure: it stays in the SBOM with the reason. A refusal already listed for the same package
// and reason (go names the module at fault) is not listed twice.
func (f *Closure) refuseEntry(e common.Entry, reason string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if r := (RefusalPurl{common.Purl(e), reason}); !slices.Contains(f.Refusal, r) {
		f.Refusal = append(f.Refusal, r)
	}
	f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{e, reason})
}

// one mirrors the oracle single-entry step (fermer.py): one entry into its completed entries, or a refusal.
func (f *Closure) one(e common.Entry) ([]common.Entry, error) {
	if e.Source == "local" || common.A(e.Props, "vendor") || common.Val(e.Pattern) == common.Embedded || e.Source == "file" {
		e.SHA256 = nil
		return []common.Entry{e}, nil
	}
	if e.Type == "conan" {
		return f.conan(e)
	}
	if e.Pnpm && (e.Source == "git" || e.Source == "url") {
		// owner's decision D-P5 « Refuser » (10/12/2026): pnpm would fetch them itself, outside the registry
		return nil, common.Refuse("pnpm: git and remote tarball entries of a pnpm-lock.yaml are refused (D-P5)")
	}
	if IsYarnRegistry(e) {
		// yarn 2+: the real yarn downloads (yarn.go); here only the supplement rule of the entries without checksum, unchanged
		if len(e.Hashes) == 0 {
			if _, ok := f.Supplement[supplementKey(e)]; !ok {
				if e.Pattern != nil {
					return nil, common.Refuse("%s", *e.Pattern)
				}
				return nil, common.Refuse("%s", common.NoDigest)
			}
			e.Pattern = nil
		}
		return []common.Entry{e}, nil
	}
	weak := common.Val(e.Form) == common.YarnZip
	if !weak {
		weak = true
		for _, h := range e.Hashes {
			if digest.Strong[h.Alg] {
				weak = false
			}
		}
	}
	if weak && e.Commit == nil {
		if c, ok := f.Supplement[supplementKey(e)]; ok {
			if common.Val(e.Form) != common.YarnZip {
				for _, h := range c {
					if v, ok := e.Hashes.Get(h.Alg); ok && v != h.Hex {
						return nil, common.Refuse("the supplement contradicts the lockfile")
					}
				}
				e.Hashes = e.Hashes.Merge(c)
			} else {
				e.Hashes = append(common.Digests(nil), c...)
			}
			e.Pattern, e.Form = nil, nil
		} else if len(e.Hashes) == 0 {
			if e.Pattern != nil {
				return nil, common.Refuse("%s", *e.Pattern)
			}
			return nil, common.Refuse("%s", common.NoDigest)
		}
	}
	if IsNpmByNpm(e) {
		// package-lock: the real npm downloads (npm.go); here only the supplement rule above, unchanged, and the address check of
		// closure's client without its hosts (decision « npm les télécharge »)
		if err := NpmURLCheck(common.Val(e.URL)); err != nil {
			return nil, err
		}
		return []common.Entry{e}, nil
	}
	if IsYarn1ByYarn(e) {
		// yarn.lock v1: the real yarn downloads (yarn1.go); here the rules above, unchanged, the reviewed list of closure's client,
		// which no longer downloads them, and, before yarn runs, the strong digest that the control of the mirror requires
		// (digest.Verify): a weak entry left without one by the supplement is refused here, not after yarn
		var algs []string
		strong := false
		for _, h := range e.Hashes {
			algs = append(algs, h.Alg)
			strong = strong || digest.Strong[h.Alg]
		}
		if !strong {
			return nil, common.Refuse("no strong digest verified (['%s'])", strings.Join(algs, "', '"))
		}
		if err := f.Net.Check(common.Val(e.URL)); err != nil {
			return nil, err
		}
		return []common.Entry{e}, nil
	}
	if IsMavenByMvn(e) {
		// lockfile.json of a maven package: the real mvn downloads (maven.go); here the rules above, unchanged (the supplement gives
		// the derived .pom its digest), the reviewed list of closure's client, which no longer downloads them, and the coordinates
		// gate; the SHA-256 that the trusted checksums require is checked before mvn (runMaven)
		if err := f.Net.Check(common.Val(e.URL)); err != nil {
			return nil, err
		}
		if _, err := MavenFileOf(e); err != nil {
			return nil, err
		}
		return []common.Entry{e}, nil
	}
	if IsCargoByCargo(e) {
		// Cargo.lock of a cargo package: the real cargo downloads (cargo.go); here only the rules above, unchanged
		return []common.Entry{e}, nil
	}
	if IsPnpmByPnpm(e) {
		// pnpm-lock.yaml: the real pnpm downloads into its store (pnpm.go); here only the rules above, unchanged
		return []common.Entry{e}, nil
	}
	if IsGemByGem(e) {
		// Gemfile.lock: the real gem downloads (gem.go); here the rules above, the gates of the entry and the reviewed list
		it, err := gemItemOf(e)
		if err != nil {
			return nil, err
		}
		if err := f.Net.Check(it.URL); err != nil {
			return nil, err
		}
		return []common.Entry{e}, nil
	}
	if e.Source == "git" {
		x, err := f.git(e)
		return single(x, err)
	}
	if common.Val(e.Form) == common.YarnZip {
		x, err := f.yarn(e)
		return single(x, err)
	}
	m, ok := map[string]func(common.Entry) (common.Entry, error){
		"npm": f.npm, "pypi": f.pypi, "cargo": f.cargo, "golang": f.golang, "maven": f.maven,
		"nuget": f.nuget, "composer": f.composer, "generic": f.generic, "rpm": f.rpm, "deb": f.deb,
	}[e.Type]
	if !ok {
		return nil, common.Refuse("unexpected type: %s", e.Type)
	}
	x, err := m(e)
	return single(x, err)
}

func single(e common.Entry, err error) ([]common.Entry, error) {
	if err != nil {
		return nil, err
	}
	return []common.Entry{e}, nil
}

// Launch mirrors the oracle launch step (fermer.py): eight downloads at a time; results keep the order of the entries.
func (f *Closure) Launch(es []common.Entry) []common.Entry {
	var r []common.Entry
	for _, x := range f.launch(es, nil) {
		r = append(r, x...)
	}
	return r
}

// launch runs the entries that skip does not hold back (those are left empty, for a later step), by entry.
func (f *Closure) launch(es []common.Entry, skip func(common.Entry) bool) [][]common.Entry {
	res := make([][]common.Entry, len(es))
	sem := make(chan struct{}, 8)
	var wg sync.WaitGroup
	for i, e := range es {
		wg.Add(1)
		sem <- struct{}{}
		go func(i int, e common.Entry) {
			defer func() { <-sem; wg.Done() }()
			if skip != nil && skip(e) {
				return
			}
			x, err := f.one(e)
			if err != nil {
				reason := err.Error()
				var r *common.Refusal
				if !errors.As(err, &r) {
					reason = "error: " + reason
				}
				f.mu.Lock()
				f.Refusal = append(f.Refusal, RefusalPurl{common.Purl(e), reason})
				f.RefusedEntries = append(f.RefusedEntries, RefusedEntry{e, reason})
				f.mu.Unlock()
				return
			}
			res[i] = x
		}(i, e)
	}
	wg.Wait()
	return res
}

// supplementKey mirrors the oracle supplement-key step (fermer.py): the address when the lockfile gives it, otherwise the PURL.
func supplementKey(e common.Entry) string {
	if e.URL != nil && *e.URL != "" {
		return *e.URL
	}
	return common.Purl(e)
}

// sortedFiles returns the written files, sorted by path.
func (f *Closure) sortedFiles() []*File {
	r := append([]*File(nil), f.Files...)
	sort.Slice(r, func(i, j int) bool { return r[i].Path < r[j].Path })
	return r
}

// urlName returns the last decoded segment of an address's path.
func urlName(u string) string {
	return common.Unquote(common.FinalName(common.URLSplit(u).Path))
}

// penultimate returns s without its last "/..." segment.
func penultimate(s string) string {
	if i := strings.LastIndex(s, "/"); i >= 0 {
		return s[:i]
	}
	return s
}
