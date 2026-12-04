package environment

import (
	"os"
	"path/filepath"
	"sort"
	"strings"

	"closure/internal/common"
	"closure/internal/debian"
)

// DebianKeyring is the keyring apt uses to check the InRelease of a Debian repository (debian-archive-keyring).
const DebianKeyring = "/usr/share/keyrings/debian-archive-keyring.gpg"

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
				if _, err := os.Stat(filepath.Join(base, r.Name(), "dists", s.Name(), c)); err == nil {
					comps = append(comps, c)
				}
			}
			if len(comps) == 0 {
				return common.Refuse("deb: %s/%s without any component", r.Name(), s.Name())
			}
			lines = append(lines, "deb [signed-by="+DebianKeyring+" check-valid-until=no] file:"+filepath.Join(base, r.Name())+" "+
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
