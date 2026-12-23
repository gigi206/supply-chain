// Package commun holds what the lockfile readers and the closure share: the entry (one component), the refusal,
// the digests, the PURL. Port of verrous/commun.py (frozen at 2c396824), same meaning and same reasons.
package common

import (
	"fmt"
	"regexp"
	"sort"

	"closure/internal/pyrepr"
)

// Known patterns and forms (same texts as the oracle: they end up in the SBOM).
const (
	NoDigest      = "no digest in the lockfile"
	YarnZip       = "yarn zip"
	NugetUnsigned = "NuGet package without its repository signature"
	Embedded      = "embedded in its parent's archive"
)

// Refusal is a malformed lockfile, of an unexpected form, or a file that does not match its digest. We do not guess.
type Refusal struct {
	Reason string
	Code   int // HTTP code received, when the refusal comes from one (0 otherwise)
}

func (r *Refusal) Error() string { return r.Reason }

// Refuse builds a refusal in the manner of fmt.Sprintf.
func Refuse(format string, a ...any) *Refusal { return &Refusal{Reason: fmt.Sprintf(format, a...)} }

// Digest is a pair (algorithm, hexadecimal value).
type Digest struct{ Alg, Hex string }

// Digests keeps insertion order, like the oracle's dictionary.
type Digests []Digest

// Get returns the value of alg.
func (e Digests) Get(alg string) (string, bool) {
	for _, x := range e {
		if x.Alg == alg {
			return x.Hex, true
		}
	}
	return "", false
}

// Set sets or replaces alg, keeping its position; returns the new list.
func (e Digests) Set(alg, hex string) Digests {
	for i, x := range e {
		if x.Alg == alg {
			r := append(Digests(nil), e...)
			r[i].Hex = hex
			return r
		}
	}
	return append(append(Digests(nil), e...), Digest{alg, hex})
}

// Merge returns {**e, **f}.
func (e Digests) Merge(f Digests) Digests {
	r := append(Digests(nil), e...)
	for _, x := range f {
		r = r.Set(x.Alg, x.Hex)
	}
	return r
}

// Sorted returns the sorted pairs (sorted(hashes.items())).
func (e Digests) Sorted() Digests {
	r := append(Digests(nil), e...)
	sort.Slice(r, func(i, j int) bool { return r[i].Alg < r[j].Alg || r[i].Alg == r[j].Alg && r[i].Hex < r[j].Hex })
	return r
}

// Key returns a comparable form of the sorted pairs.
func (e Digests) Key() string {
	s := ""
	for _, x := range e.Sorted() {
		s += x.Alg + "=" + x.Hex + ";"
	}
	return s
}

// Qualif is a PURL qualifier (conan: rrev, user, channel), sorted by key.
type Qualif [][2]string

// Get returns the value of k.
func (q Qualif) Get(k string) (string, bool) {
	for _, x := range q {
		if x[0] == k {
			return x[1], true
		}
	}
	return "", false
}

// Entry is a component read from a lockfile. The fields after Qualif are set by the closure.
type Entry struct {
	Type    string
	Name    string
	Version *string
	Source  string // registry | git | url | local | file
	URL     *string
	Hashes  Digests
	Commit  *string
	Repo    *string
	Props   []string
	Pattern *string
	Form    *string
	Qualif  Qualif

	SHA256    *string             // sha256 of the written file
	Flat      bool                // npm archive of a package-lock, under Hermeto's flat name
	Pnpm      bool                // entry of a pnpm-lock.yaml: the real pnpm fetches it, into its store (closure/pnpm.go)
	Yarn1     bool                // entry of a yarn.lock v1: the real yarn fetches the registry and https ones (closure/yarn1.go)
	MavenLock bool                // entry of a maven-lockfile lockfile.json (and its derived .pom): the real mvn fetches the https ones (closure/maven.go)
	Note      *string             // what the tool additionally observed
	Values    map[string][]string // Gradle: values allowed per algorithm (also-trust)
	Licenses  []string            // part S: declared licenses (read, never guessed)
	ReadScope bool                // part S: the lockfile says whether the entry is for development
	Declared  *Declared           // generic closure-1.0: identity, license and scope declared in the lockfile (only the digest is checked)
	File      string              // generic artifact by address: its path under files/, the filename cleaned, subpath kept (chapter C14)
	Upstream  string              // rpm: file name of the source rpm, from the verified header (purl qualifier of the tool's own SBOMs)
	Backends  []string            // Hermeto backends of the packages that gave the entry (hermeto facade annotation, chapter C2); written nowhere natively
}

// Declared is what a closure-1.0 artifacts.lock.yaml declares beyond Hermeto's model. Purl, when set, is the component's PURL as
// written; Name and Version are read from it (namespace included in Name).
type Declared struct {
	Purl, Name, Version, CPE, License, Scope string
}

// S returns a pointer to a copy of s (optional field).
func S(s string) *string { return &s }

// Val returns *p, or "" for nil.
func Val(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

var reCommit = regexp.MustCompile(`^[0-9a-f]{40}$`)

// IsCommit tells whether s is a full git commit.
func IsCommit(s string) bool { return reCommit.MatchString(s) }

// Opts are the optional fields of NewEntry.
type Opts struct {
	URL     *string
	Hashes  Digests
	Commit  *string
	Repo    *string
	Props   []string
	Pattern *string
	Form    *string
	Qualif  map[string]string
}

// NewEntry mirrors the oracle entry constructor (verrous/commun.py): checks the name, version and commit, sets the pattern when the digest is missing.
// version is nil, a string or *string; any other value read is refused, as in the oracle.
func NewEntry(typ string, name any, version any, source string, o Opts) (Entry, error) {
	n, okn := name.(string)
	var v *string
	okv := true
	switch x := version.(type) {
	case nil:
	case string:
		v = &x
	case *string:
		v = x
	default:
		okv = false
	}
	if !okn || n == "" || !okv {
		return Entry{}, Refuse("entry without a name or with an unreadable version: %s %s %s", typ, pyrepr.Value(name), pyrepr.Value(version))
	}
	return newOne(typ, n, v, source, o)
}

func newOne(typ, name string, version *string, source string, o Opts) (Entry, error) {
	if o.Commit != nil && !IsCommit(*o.Commit) {
		return Entry{}, Refuse("unreadable commit: %s %s", name, pyrepr.Str(*o.Commit))
	}
	pattern := o.Pattern
	if pattern == nil && (source == "registry" || source == "url" || source == "file") && len(o.Hashes) == 0 {
		pattern = S(NoDigest)
	}
	if pattern == nil && source == "git" && o.Commit == nil {
		pattern = S("git dependency without a commit")
	}
	e := Entry{Type: typ, Name: name, Version: version, Source: source, URL: o.URL, Hashes: append(Digests(nil), o.Hashes...),
		Commit: o.Commit, Repo: o.Repo, Props: SortedSet(o.Props), Pattern: pattern, Form: o.Form}
	if len(o.Qualif) > 0 {
		for _, k := range sortedKeyList(o.Qualif) {
			e.Qualif = append(e.Qualif, [2]string{k, o.Qualif[k]})
		}
	}
	return e, nil
}

// SortedSet returns sorted(set(l)).
func SortedSet(l []string) []string {
	seen := map[string]bool{}
	r := []string{}
	for _, x := range l {
		if !seen[x] {
			seen[x] = true
			r = append(r, x)
		}
	}
	sort.Strings(r)
	return r
}

func sortedKeyList(m map[string]string) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

// A tells whether l contains x.
func A(l []string, x string) bool {
	for _, y := range l {
		if y == x {
			return true
		}
	}
	return false
}

// ReprStr returns Python's repr(s).
func ReprStr(s string) string { return pyrepr.Str(s) }

// ReprList returns Python's repr(l) for a list of strings.
func ReprList(l []string) string { return pyrepr.Value(l) }
