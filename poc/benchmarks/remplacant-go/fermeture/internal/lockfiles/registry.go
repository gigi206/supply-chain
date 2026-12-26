// Package lockfiles reads the lockfiles, one reader per format, without executing anything or accessing the network. Port of
// verrous/ from fermer.py (frozen at 2c396824): same entries, same refusals. In addition (part S), each reader states the
// edges its lockfile carries, with their scope when the lockfile states it; none is guessed.
package lockfiles

import (
	"closure/internal/common"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

// Options of a package to close (optional keys of the oracle).
type Options struct {
	RequirementsFiles      []string // nil: default
	RequirementsBuildFiles []string // nil: default
	Workspaces             []string // nil: all
	Tree                   map[string]string
	AWorkspaces            bool
	AReqFiles, AReqBuild   bool
	Lockfile               string // generic: the "lockfile" key, "" for the default artifacts.lock.yaml (chapter C6)
}

// Edge scopes. Unknown: the lockfile does not state it.
const (
	Runtime  = "run"
	Dev      = "dev"
	Build    = "build"
	Test     = "test"
	Option   = "optional"
	Provided = "provided" // maven: needed to compile, supplied by the runtime environment
	Pair     = "peer"
	Unknown  = ""
)

// Node designates a package by (type, name, version); Root designates the project itself.
type Node struct {
	Type, Name, Version string
	Root                bool
}

// Edge: From depends on To, with a scope.
type Edge struct {
	From, To Node
	Scope    string
}

// LockData is what a reader returns.
type LockData struct {
	Entries []common.Entry
	Edges   []Edge
	Heads   []Node // packages of the project itself (linked to the SBOM root)
}

// Reader reads the lockfile of subdirectory sub of the sources root.
type Reader func(root, sub string, o Options) (LockData, error)

// Readers: one per package type, same names as the oracle (plus rpm, with no oracle).
var Readers = map[string]Reader{
	"gomod": gomod, "npm": npm, "yarn": yarn, "pnpm": pnpm, "pip": pip, "uv": uv, "x-uv": uv, "bundler": bundler,
	"cargo": cargo, "maven": maven, "x-maven": maven, "generic": files, "composer": composer, "conan": conan,
	"meson": meson, "cmake": cmake, "git-submodules": submodules, "poetry": poetry, "pipfile": pipfile, "gradle": gradle,
	"nuget": nuget, "rpm": rpm, "deb": deb,
}

// NodeOf returns the node of an entry.
func NodeOf(e common.Entry) Node {
	return Node{Type: e.Type, Name: e.Name, Version: common.Val(e.Version)}
}

// graph accumulates edges and heads during a read.
type graph struct {
	edges []Edge
	heads []Node
}

func (g *graph) attach(from, to Node, scope string) {
	if from == to {
		return
	}
	g.edges = append(g.edges, Edge{From: from, To: to, Scope: scope})
}

func (g *graph) head(n Node) { g.heads = append(g.heads, n) }

func (g *graph) parsed(es []common.Entry) LockData {
	return LockData{Entries: es, Edges: g.edges, Heads: g.heads}
}

// refusals is a shortcut.
func refusals(format string, a ...any) error { return common.Refuse(format, a...) }

func repr(v any) string { return pyrepr.Value(v) }

// orEmpty follows "x or {}".
func orEmpty(x any) any {
	if !value.Truthy(x) {
		return value.NewObject()
	}
	return x
}

// readJSONFile reads and decodes a strict JSON file.
func readJSONFile(f string) (any, error) {
	t, err := common.Text(f)
	if err != nil {
		return nil, err
	}
	return common.ReadJSON(t)
}

// fileDict reads a JSON file that must be an object.
func fileDict(f, what string) (*value.Object, error) {
	v, err := readJSONFile(f)
	if err != nil {
		return nil, err
	}
	return common.IsDict(v, what)
}

// strOf returns v if it is a non-empty string (for "x.get(k) or …").
func strOf(v any) (string, bool) {
	s, ok := v.(string)
	return s, ok && s != ""
}

// optStr returns a *string for a string, nil otherwise (optional field value).
func optStr(v any) *string {
	if s, ok := v.(string); ok {
		return &s
	}
	return nil
}

// text is optStr for a field that is refused, not read as absent, when it is there with another type.
func text(v any, what string) (*string, error) {
	if s := optStr(v); s != nil || v == nil {
		return s, nil
	}
	return nil, refusals("%s %s", what, repr(v))
}

// iterPy follows Python's "for x in v": a list yields its elements, a dictionary its keys, a string its
// characters; any other value is refused (TypeError in the oracle).
func iterPy(v any, what string) ([]any, error) {
	switch x := v.(type) {
	case []any:
		return x, nil
	case *value.Object:
		r := []any{}
		for _, k := range x.Keys() {
			r = append(r, k)
		}
		return r, nil
	case string:
		r := []any{}
		for _, c := range x {
			r = append(r, string(c))
		}
		return r, nil
	}
	return nil, refusals("%s: list expected", what)
}

// iterOr follows "for x in v or []".
func iterOr(v any, what string) ([]any, error) {
	if !value.Truthy(v) {
		return nil, nil
	}
	return iterPy(v, what)
}

// iterGet follows "for x in d.get(k, [])".
func iterGet(d *value.Object, k string) ([]any, error) {
	v, ok := d.Lookup(k)
	if !ok {
		return nil, nil
	}
	return iterPy(v, k)
}
