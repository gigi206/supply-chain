package lockfiles

import (
	"path/filepath"
	"regexp"
	"strings"

	"closure/internal/common"
	"closure/internal/value"
)

// --- deb (debs.lock.yaml): Debian packages from a dated snapshot; new reader, no oracle (Hermeto has no deb backend) ---
//
// The lockfile pins each repository by the SHA-256 of its InRelease, and each package by its pool path, size and
// SHA-256. The closure then checks every package against the Packages index that this InRelease vouches for:
//
//	lockfileVersion: 1
//	lockfileVendor: debian
//	repositories:
//	- id: debian
//	  url: https://snapshot.debian.org/archive/debian/20261105T000000Z
//	  suite: trixie
//	  components: main
//	  architectures: amd64
//	  inrelease: sha256:0584fba3…
//	packages:
//	- repository: debian
//	  name: autoconf
//	  version: 2.72-3.1
//	  architecture: all
//	  filename: pool/main/a/autoconf/autoconf_2.72-3.1_all.deb
//	  checksum: sha256:0de76b64…
//	  size: 494288

// DebRepository is one repository of a debs.lock.yaml.
type DebRepository struct {
	ID, URL, Suite, InRelease string
	Vendor                    string // lockfileVendor
	Components, Architectures []string
	Sizes                     map[string]string // pool filename -> size given by the lockfile
}

var (
	reDebID   = regexp.MustCompile(`^[a-z0-9][a-z0-9._-]{0,63}$`)
	reDebWord = regexp.MustCompile(`^[a-z0-9][a-z0-9._+-]*$`)
	reDebPool = regexp.MustCompile(`^pool/[A-Za-z0-9._+~/-]+\.deb$`)
	reHex64   = regexp.MustCompile(`^[0-9a-f]{64}$`)
)

func readDebLock(root, sub string) (*value.Object, string, error) {
	base, err := common.Within(root, sub)
	if err != nil {
		return nil, "", err
	}
	t, err := common.Text(filepath.Join(base, "debs.lock.yaml"))
	if err != nil {
		return nil, "", err
	}
	v, err := readYAML(t)
	if err != nil {
		return nil, "", err
	}
	d, err := common.IsDict(v, "debs.lock.yaml")
	if err != nil {
		return nil, "", err
	}
	if d.Get("lockfileVersion") != "1" {
		return nil, "", refusals("debs.lock.yaml: unexpected version %s", repr(d.Get("lockfileVersion")))
	}
	vendor, _ := d.Get("lockfileVendor").(string)
	if vendor == "" {
		vendor = "debian"
	}
	if !reDebID.MatchString(vendor) {
		return nil, "", refusals("debs.lock.yaml: vendor unreadable %s", repr(vendor))
	}
	return d, vendor, nil
}

func words(v any, what string) ([]string, error) {
	s, ok := v.(string)
	f := strings.Fields(s)
	if !ok || len(f) == 0 {
		return nil, refusals("debs.lock.yaml: %s unreadable", what)
	}
	for _, w := range f {
		if !reDebWord.MatchString(w) {
			return nil, refusals("debs.lock.yaml: %s unreadable %s", what, repr(w))
		}
	}
	return f, nil
}

// DebRepositories returns the repositories of the debs.lock.yaml of subdirectory sub.
func DebRepositories(root, sub string) ([]DebRepository, error) {
	d, vendor, err := readDebLock(root, sub)
	if err != nil {
		return nil, err
	}
	l, ok := d.Get("repositories").([]any)
	if !ok || len(l) == 0 {
		return nil, refusals("debs.lock.yaml: repositories unreadable")
	}
	var out []DebRepository
	seen := map[string]bool{}
	for _, rv := range l {
		r, err := common.IsDict(rv, "deb repository")
		if err != nil {
			return nil, err
		}
		x := DebRepository{Vendor: vendor}
		x.ID, _ = r.Get("id").(string)
		x.URL, _ = r.Get("url").(string)
		x.Suite, _ = r.Get("suite").(string)
		if !reDebID.MatchString(x.ID) || seen[x.ID] {
			return nil, refusals("debs.lock.yaml: repository id unreadable or repeated %s", repr(r.Get("id")))
		}
		seen[x.ID] = true
		u := common.URLSplit(x.URL)
		if u.Scheme != "https" || u.Query != "" || u.Fragment != "" || strings.HasSuffix(x.URL, "/") {
			return nil, refusals("debs.lock.yaml: repository %s without an https address", x.ID)
		}
		if !reDebWord.MatchString(x.Suite) {
			return nil, refusals("debs.lock.yaml: suite unreadable %s", repr(r.Get("suite")))
		}
		if x.Components, err = words(r.Get("components"), "components"); err != nil {
			return nil, err
		}
		if x.Architectures, err = words(r.Get("architectures"), "architectures"); err != nil {
			return nil, err
		}
		alg, hx, _ := strings.Cut(common.Val(optString(r.Get("inrelease"))), ":")
		if alg != "sha256" || !reHex64.MatchString(hx) {
			return nil, refusals("debs.lock.yaml: repository %s without the sha256 of its InRelease", x.ID)
		}
		x.InRelease = hx
		x.Sizes = map[string]string{}
		out = append(out, x)
	}
	pl, _ := d.Get("packages").([]any)
	for _, pv := range pl {
		if p, err := common.IsDict(pv, "deb package"); err == nil {
			rid, _ := p.Get("repository").(string)
			file, _ := p.Get("filename").(string)
			size, _ := p.Get("size").(string)
			for i := range out {
				if out[i].ID == rid {
					out[i].Sizes[file] = size
				}
			}
		}
	}
	return out, nil
}

func optString(v any) *string {
	if s, ok := v.(string); ok {
		return &s
	}
	return nil
}

func deb(root, sub string, _ Options) (LockData, error) {
	d, vendor, err := readDebLock(root, sub)
	if err != nil {
		return LockData{}, err
	}
	repos, err := DebRepositories(root, sub)
	if err != nil {
		return LockData{}, err
	}
	byID := map[string]DebRepository{}
	for _, r := range repos {
		byID[r.ID] = r
	}
	l, ok := d.Get("packages").([]any)
	if !ok && d.Get("packages") != nil {
		return LockData{}, refusals("debs.lock.yaml: packages unreadable")
	}
	var r []common.Entry
	for _, pv := range l {
		p, err := common.IsDict(pv, "deb package")
		if err != nil {
			return LockData{}, err
		}
		rid, _ := p.Get("repository").(string)
		repo, ok := byID[rid]
		if !ok {
			return LockData{}, refusals("deb package of an unknown repository: %s", repr(p.Get("repository")))
		}
		name, _ := p.Get("name").(string)
		arch, _ := p.Get("architecture").(string)
		file, _ := p.Get("filename").(string)
		if !reDebWord.MatchString(name) || !reDebWord.MatchString(arch) {
			return LockData{}, refusals("deb package: name or architecture unreadable %s", repr(p.Get("name")))
		}
		if !reDebPool.MatchString(file) || common.A(common.PosixParts(file), "..") {
			return LockData{}, refusals("deb package %s: filename unreadable %s", name, repr(p.Get("filename")))
		}
		var h common.Digests
		if c, ok := p.Get("checksum").(string); ok {
			alg, hx, _ := strings.Cut(c, ":")
			if h, err = common.HexDigest(alg, hx); err != nil {
				return LockData{}, err
			}
		}
		if sz, _ := p.Get("size").(string); sz == "" || strings.Trim(sz, "0123456789") != "" {
			return LockData{}, refusals("deb package %s: size unreadable %s", name, repr(p.Get("size")))
		}
		q := map[string]string{"arch": arch, "distro": repo.Suite}
		e, err := common.NewEntry("deb", vendor+"/"+name, p.Get("version"), "registry",
			common.Opts{URL: common.S(repo.URL + "/" + file), Hashes: h, Qualif: q, Repo: common.S(rid)})
		if err != nil {
			return LockData{}, err
		}
		r = append(r, e)
	}
	return LockData{Entries: r}, nil
}
