package closure

import (
	"os"
	"path/filepath"
	"strings"

	"closure/internal/common"
	"closure/internal/lockfiles"
	rpmpkg "closure/internal/rpm"
)

// rpmEdges resolves the Requires (runtime) and Recommends (optional) between the closed rpm packages, from their
// verified headers. Unsatisfied requires are known gaps; rich dependencies are named as not evaluated.
func (f *Closure) rpmEdges(done []common.Entry) ([]lockfiles.Edge, []string) {
	var set []rpmpkg.Package
	var nodes []lockfiles.Node
	for _, e := range done {
		if e.Type != "rpm" || e.SHA256 == nil {
			continue
		}
		var rel string
		for _, x := range f.Files {
			if x.SHA256 == *e.SHA256 && strings.HasPrefix(x.Path, "rpm/") {
				rel = x.Path
				break
			}
		}
		b, err := os.ReadFile(filepath.Join(f.Output, "deps", filepath.FromSlash(rel)))
		if err != nil || rel == "" {
			continue
		}
		p, err := rpmpkg.Read(b)
		if err != nil {
			continue
		}
		set = append(set, p)
		nodes = append(nodes, lockfiles.NodeOf(e))
	}
	edges, unsatisfied, rich := rpmpkg.Edges(set)
	var out []lockfiles.Edge
	for _, x := range edges {
		scope := lockfiles.Runtime
		if x.Weak {
			scope = lockfiles.Option
		}
		out = append(out, lockfiles.Edge{From: nodes[x.From], To: nodes[x.To], Scope: scope})
	}
	var missing []string
	for _, u := range unsatisfied {
		missing = append(missing, "rpm: "+u+": not in the closure")
	}
	for _, r := range rich {
		missing = append(missing, "rpm: "+r+": rich dependency not evaluated")
	}
	return out, missing
}
