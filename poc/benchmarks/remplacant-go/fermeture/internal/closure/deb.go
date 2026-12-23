package closure

import (
	"bytes"
	"compress/gzip"
	"io"
	"sort"
	"strconv"
	"strings"

	"closure/internal/common"
	"closure/internal/debian"
	"closure/internal/digest"
	"closure/internal/lockfiles"
	"closure/internal/xz"
)

// debRepo is a Debian repository once its InRelease and Packages indexes are verified.
type debRepo struct {
	lockfiles.DebRepository
	index  map[string]debian.Package // by pool filename
	distro string                    // purl qualifier distro, from the verified InRelease ("": unknown)
	code   string                    // Codename of the InRelease
	base   string                    // backports: codename of the release they extend
	err    error                     // set when the repository metadata is refused: every package of it is refused
}

// Layout under deps/: deb/<repository id>/ is a partial mirror (dists/<suite>/InRelease, the indexes and their by-hash
// copies, pool/…), the form apt and mmdebstrap read with a file: source, as the platform's prefetch-deb writes it.
func debRel(repo, rel string) string { return "deb/" + repo + "/" + rel }

// prepareDeb downloads and verifies, for each repository: the InRelease against the SHA-256 pinned in the lockfile, then
// Packages.gz and Packages.xz (those it lists, at least one) of every component and architecture against the SHA-256 and size the InRelease gives.
// Packages.gz, or Packages.xz without it, is read to check each package later. Backports take the distribution of the release
// they extend, when the same lockfile has it.
func (f *Closure) prepareDeb(repos []lockfiles.DebRepository) {
	if f.debRepos == nil {
		f.debRepos = map[string]*debRepo{}
	}
	for _, r := range repos {
		x := &debRepo{DebRepository: r, index: map[string]debian.Package{}}
		x.err = f.debMetadata(x)
		f.debRepos[r.ID] = x
	}
	for _, r := range repos {
		x := f.debRepos[r.ID]
		for _, o := range repos {
			if y := f.debRepos[o.ID]; x.base != "" && x.distro == "" && y.err == nil && y.code == x.base {
				x.distro = y.distro
			}
		}
		if x.err == nil && x.distro == "" {
			f.DistroUnknown = append(f.DistroUnknown, r.ID+": "+r.Suite)
		}
	}
}

func (f *Closure) debMetadata(x *debRepo) error {
	dists := "dists/" + x.Suite + "/"
	u := x.URL + "/" + dists + "InRelease"
	b, err := f.Net.Get(u, "")
	if err != nil {
		return err
	}
	if digest.SHA256(b) != x.InRelease {
		return common.Refuse("deb: InRelease of %s differs from the lockfile's sha256", x.ID)
	}
	if _, err := f.Write(debRel(x.ID, dists+"InRelease"), b, u, []string{"sha256 pinned in the lockfile"}, nil); err != nil {
		return err
	}
	text, err := debian.ClearsignedText(b)
	if err != nil {
		return common.Refuse("deb: %v", err)
	}
	ps, err := debian.ParseParagraphs(strings.NewReader(text))
	if err != nil || len(ps) != 1 {
		return common.Refuse("deb: InRelease of %s unreadable", x.ID)
	}
	rel := ps[0]
	if rel.Get("Suite") != x.Suite && rel.Get("Codename") != x.Suite {
		return common.Refuse("deb: InRelease of %s is for %s, not %s", x.ID, rel.Get("Codename"), x.Suite)
	}
	x.distro, x.code, x.base = debian.Distribution(x.Vendor, rel), rel.Get("Codename"), debian.BackportsOf(x.Vendor, rel)
	sums, err := debian.ReleaseSHA256(rel)
	if err != nil {
		return common.Refuse("deb: %v", err)
	}
	byHash := strings.EqualFold(rel.Get("Acquire-By-Hash"), "yes")
	for _, comp := range x.Components {
		for _, arch := range x.Architectures {
			dir := comp + "/binary-" + arch + "/"
			read := false
			for _, name := range []string{"Packages.gz", "Packages.xz"} {
				want, ok := sums[dir+name]
				if !ok { // security, updates and backports publish Packages.xz alone
					continue
				}
				iu := x.URL + "/" + dists + dir + name
				ib, err := f.Net.Get(iu, "")
				if err != nil {
					return err
				}
				if digest.SHA256(ib) != want.SHA256 || int64(len(ib)) != want.Size {
					return common.Refuse("deb: %s%s differs from its InRelease", dir, name)
				}
				proof := []string{"sha256 and size from the InRelease"}
				if _, err := f.Write(debRel(x.ID, dists+dir+name), ib, iu, proof, nil); err != nil {
					return err
				}
				if byHash {
					if _, err := f.Write(debRel(x.ID, dists+dir+"by-hash/SHA256/"+want.SHA256), ib, iu, proof, nil); err != nil {
						return err
					}
				}
				if read {
					continue
				}
				read = true
				raw, err := decompressIndex(name, ib)
				if err != nil {
					return common.Refuse("deb: %s%s unreadable", dir, name)
				}
				if p, ok := sums[dir+"Packages"]; ok && (digest.SHA256(raw) != p.SHA256 || int64(len(raw)) != p.Size) {
					return common.Refuse("deb: %sPackages differs from its InRelease", dir)
				}
				pk, err := debian.ParsePackages(bytes.NewReader(raw))
				if err != nil {
					return common.Refuse("deb: %v", err)
				}
				for _, p := range pk {
					if old, dup := x.index[p.Filename]; dup && old.SHA256 != p.SHA256 {
						return common.Refuse("deb: %s listed twice with different digests", p.Filename)
					}
					x.index[p.Filename] = p
				}
			}
			if !read {
				return common.Refuse("deb: %sPackages.gz and Packages.xz absent from the InRelease of %s", dir, x.ID)
			}
		}
	}
	return nil
}

func decompressIndex(name string, b []byte) ([]byte, error) {
	var r io.Reader
	var err error
	if strings.HasSuffix(name, ".xz") {
		r, err = xz.NewReader(bytes.NewReader(b))
	} else {
		r, err = gzip.NewReader(bytes.NewReader(b))
	}
	if err != nil {
		return nil, err
	}
	return io.ReadAll(r)
}

// deb downloads one package and checks it three ways: the lockfile's sha256 and size, and the Packages index entry
// (same name, version, architecture, size and SHA-256) that the pinned InRelease vouches for.
func (f *Closure) deb(e common.Entry) (common.Entry, error) {
	repo := f.debRepos[common.Val(e.Repo)]
	if repo == nil {
		return common.Entry{}, common.Refuse("deb: repository %s not prepared", common.Val(e.Repo))
	}
	if repo.err != nil {
		return common.Entry{}, repo.err
	}
	u := common.Val(e.URL)
	file := strings.TrimPrefix(u, repo.URL+"/")
	p, ok := repo.index[file]
	if !ok {
		return common.Entry{}, common.Refuse("deb: %s absent from the Packages index", file)
	}
	_, name, _ := strings.Cut(e.Name, "/")
	arch, _ := e.Qualif.Get("arch")
	if p.Name != name || p.Fields.Get("Version") != common.Val(e.Version) || p.Architecture != arch {
		return common.Entry{}, common.Refuse("deb: the index gives %s %s %s for %s", p.Name, p.Version, p.Architecture, file)
	}
	if v, ok := e.Hashes.Get("sha256"); !ok || v != p.SHA256 {
		return common.Entry{}, common.Refuse("deb: the lockfile's sha256 of %s differs from the index", file)
	}
	if repo.Sizes[file] != strconv.FormatInt(p.Size, 10) {
		return common.Entry{}, common.Refuse("deb: the lockfile's size of %s differs from the index", file)
	}
	b, proof, err := f.downloadVerify(e, u)
	if err != nil {
		return common.Entry{}, err
	}
	if int64(len(b)) != p.Size {
		return common.Entry{}, common.Refuse("deb: %s has %d bytes, the index says %d", file, len(b), p.Size)
	}
	// the purl of a verified package: the distribution of the InRelease instead of the suite, and the source package of the index
	q := common.Qualif{{"arch", arch}, {"distro", repo.Suite}}
	if repo.distro != "" {
		q[1][1] = repo.distro
	}
	if s := p.Upstream(); s != "" {
		q = append(q, [2]string{"upstream", s})
	}
	e.Qualif = q
	return f.writeEntry(e, debRel(repo.ID, file), b, u, append(proof, "Packages index"))
}

// debEdges resolves Depends and Pre-Depends (runtime) and Recommends (optional, when satisfied) between the closed
// packages, from their verified index paragraphs. Unsatisfied relations are returned as known gaps.
func (f *Closure) debEdges(done []common.Entry) ([]lockfiles.Edge, []string) {
	var set []debian.Package
	var nodes []lockfiles.Node
	for _, e := range done {
		if e.Type != "deb" || e.SHA256 == nil {
			continue
		}
		repo := f.debRepos[common.Val(e.Repo)]
		if repo == nil {
			continue
		}
		p, ok := repo.index[strings.TrimPrefix(common.Val(e.URL), repo.URL+"/")]
		if !ok {
			continue
		}
		set = append(set, p)
		nodes = append(nodes, lockfiles.NodeOf(e))
	}
	edges, unsatisfied := debian.Edges(set)
	var out []lockfiles.Edge
	for _, x := range edges {
		scope := lockfiles.Runtime
		if x.Field == "Recommends" {
			scope = lockfiles.Option
		}
		out = append(out, lockfiles.Edge{From: nodes[x.From], To: nodes[x.To], Scope: scope})
	}
	var missing []string
	for _, u := range unsatisfied {
		missing = append(missing, "deb: "+u+": not in the closure")
	}
	sort.Strings(missing)
	return out, missing
}
