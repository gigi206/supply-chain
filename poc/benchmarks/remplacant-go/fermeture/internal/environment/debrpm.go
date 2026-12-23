package environment

import (
	"os"
	"path/filepath"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/debian"
	"closure/internal/rpm"
)

// DebianKeyring is the keyring apt uses to check the InRelease of a Debian repository (debian-archive-keyring).
const DebianKeyring = "/usr/share/keyrings/debian-archive-keyring.gpg"

// UbuntuKeyring is the same for a repository whose Origin is Ubuntu (ubuntu-keyring).
const UbuntuKeyring = "/usr/share/keyrings/ubuntu-archive-keyring.gpg"

// aptSources writes, for the partial mirrors under deps/deb/<id>/, an apt configuration that reads only them: one
// "deb" line per repository, suite and components read from its (already verified) InRelease. apt checks the InRelease
// signature and every file against the indexes again at build time. The same line is given in CLOSURE_APT_SOURCES for
// tools that take a source on their command line (mmdebstrap).
func aptSources(output, work string, e *Environment) error {
	base := filepath.Join(output, "deps", "deb")
	repos, err := os.ReadDir(base)
	if err != nil {
		return err
	}
	var lines []string
	for _, r := range repos {
		dists, err := os.ReadDir(filepath.Join(base, r.Name(), "dists"))
		if err != nil {
			return common.Refuse("deb: %s without dists/", r.Name())
		}
		for _, s := range dists {
			b, err := os.ReadFile(filepath.Join(base, r.Name(), "dists", s.Name(), "InRelease"))
			if err != nil {
				return common.Refuse("deb: %s/%s without InRelease", r.Name(), s.Name())
			}
			text, err := debian.ClearsignedText(b)
			if err != nil {
				return common.Refuse("deb: %v", err)
			}
			ps, err := debian.ParseParagraphs(strings.NewReader(text))
			if err != nil || len(ps) != 1 {
				return common.Refuse("deb: InRelease of %s unreadable", r.Name())
			}
			var comps []string
			for _, c := range strings.Fields(ps[0].Get("Components")) {
				c = c[strings.LastIndex(c, "/")+1:] // the security archive names "updates/main" what it keeps under main/, as apt reads it
				if _, err := os.Stat(filepath.Join(base, r.Name(), "dists", s.Name(), c)); err == nil {
					comps = append(comps, c)
				}
			}
			if len(comps) == 0 {
				return common.Refuse("deb: %s/%s without any component", r.Name(), s.Name())
			}
			keyring := DebianKeyring
			if ps[0].Get("Origin") == "Ubuntu" {
				keyring = UbuntuKeyring
			}
			lines = append(lines, "deb [signed-by="+keyring+" check-valid-until=no] file:"+filepath.Join(base, r.Name())+" "+
				s.Name()+" "+strings.Join(comps, " "))
		}
	}
	sort.Strings(lines)
	dir := filepath.Join(work, "apt")
	if err := os.MkdirAll(filepath.Join(dir, "sources.list.d"), 0o755); err != nil {
		return err
	}
	list := filepath.Join(dir, "sources.list")
	if err := os.WriteFile(list, []byte(strings.Join(lines, "\n")+"\n"), 0o644); err != nil {
		return err
	}
	conf := filepath.Join(dir, "apt.conf")
	c := "Dir::Etc::SourceList \"" + list + "\";\nDir::Etc::SourceParts \"" + filepath.Join(dir, "sources.list.d") + "\";\n" +
		"Acquire::Languages \"none\";\nAcquire::IndexTargets::deb::Contents-deb::DefaultEnabled \"false\";\n"
	if err := os.WriteFile(conf, []byte(c), 0o644); err != nil {
		return err
	}
	e.place("APT_CONFIG", conf)
	e.place("CLOSURE_APT_SOURCES", strings.Join(lines, "\n"))
	e.Written = append(e.Written, dir)
	return nil
}

// dnfRepos writes, for each deps/rpm/<arch>/<repoid>/, the repodata of its verified rpm files into
// <work>/rpm/<arch>/<repoid>/repodata (locations point to the closure through xml:base; the closure is not written),
// and <work>/rpm/<arch>/repos.d/closure.repo with one section per repository, as Hermeto's hermeto.repo
// (baseurl file://, gpgcheck = 1: the packages' signatures are checked by dnf against the keys of the build image).
func dnfRepos(output, work string, fs []File, e *Environment) error {
	groups := map[[2]string][]rpm.RepoPackage{}
	for _, f := range fs {
		parts := strings.Split(f.Path, "/")
		if len(parts) != 4 || parts[0] != "rpm" || !strings.HasSuffix(parts[3], ".rpm") {
			continue
		}
		b, err := recheck(output, f)
		if err != nil {
			return err
		}
		p, err := rpm.Read(b)
		if err != nil {
			return common.Refuse("%s: %v", f.Path, err)
		}
		k := [2]string{parts[1], parts[2]}
		groups[k] = append(groups[k], rpm.RepoPackage{Package: p, Href: parts[3], SHA256: f.SHA256, Size: int64(len(b))})
	}
	repos := map[string][]string{}
	for k, pkgs := range groups {
		dir := filepath.Join(work, "rpm", k[0], k[1])
		base := "file://" + filepath.Join(output, "deps", "rpm", k[0], k[1]) + "/"
		if err := rpm.WriteRepodata(dir, pkgs, base); err != nil {
			return err
		}
		repos[k[0]] = append(repos[k[0]], k[1])
	}
	var dirs []string
	for arch, ids := range repos {
		sort.Strings(ids)
		var b strings.Builder
		for i, id := range ids {
			if i > 0 {
				b.WriteString("\n")
			}
			b.WriteString("[" + id + "]\nbaseurl = file://" + filepath.Join(work, "rpm", arch, id) + "\ngpgcheck = 1\n")
		}
		d := filepath.Join(work, "rpm", arch, "repos.d")
		if err := os.MkdirAll(d, 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(filepath.Join(d, "closure.repo"), []byte(b.String()), 0o644); err != nil {
			return err
		}
		dirs = append(dirs, d)
	}
	sort.Strings(dirs)
	e.place("CLOSURE_DNF_REPOSDIR", strings.Join(dirs, " "))
	e.Written = append(e.Written, filepath.Join(work, "rpm"))
	return nil
}
