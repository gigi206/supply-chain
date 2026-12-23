package lockfiles

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/common"
)

// project writes files into a temporary directory and returns its root.
func project(t *testing.T, files map[string]string) string {
	t.Helper()
	d := t.TempDir()
	for n, c := range files {
		p := filepath.Join(d, n)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(c), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	return d
}

func read(t *testing.T, typ string, files map[string]string) LockData {
	t.Helper()
	l, err := Readers[typ](project(t, files), ".", Options{})
	if err != nil {
		t.Fatalf("%s: %v", typ, err)
	}
	return l
}

// edge looks for an edge from name to name, and returns its scope.
func edge(l LockData, from, to string) (string, bool) {
	for _, a := range l.Edges {
		if (a.From.Name == from || from == "root" && a.From.Root) && a.To.Name == to {
			return a.Scope, true
		}
	}
	return "", false
}

func entry(l LockData, name string) (common.Entry, bool) {
	for _, e := range l.Entries {
		if e.Name == name {
			return e, true
		}
	}
	return common.Entry{}, false
}

const sri = "sha512-" + "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

func TestNpmEntriesAndEdges(t *testing.T) {
	l := read(t, "npm", map[string]string{
		"package.json": `{"name": "p", "version": "1.0.0", "dependencies": {"a": "1"}, "devDependencies": {"b": "1"}}`,
		"package-lock.json": `{"name": "p", "version": "1.0.0", "lockfileVersion": 3, "packages": {
			"": {"name": "p", "version": "1.0.0", "dependencies": {"a": "1"}, "devDependencies": {"b": "1"}},
			"node_modules/a": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/a/-/a-1.0.0.tgz", "integrity": "` + sri + `", "dependencies": {"c": "2"}},
			"node_modules/a/node_modules/c": {"version": "2.0.0", "resolved": "https://registry.npmjs.org/c/-/c-2.0.0.tgz", "integrity": "` + sri + `"},
			"node_modules/b": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/b/-/b-1.0.0.tgz", "integrity": "` + sri + `", "dev": true}}}`,
	})
	if len(l.Entries) != 4 {
		t.Fatalf("entries: %d", len(l.Entries))
	}
	if b, _ := entry(l, "b"); !common.A(b.Props, "dev") {
		t.Errorf("b without dev: %v", b.Props)
	}
	for _, c := range [][3]string{{"p", "a", Runtime}, {"p", "b", Dev}, {"a", "c", Runtime}} {
		if p, ok := edge(l, c[0], c[1]); !ok || p != c[2] {
			t.Errorf("edge %s -> %s: %q %v", c[0], c[1], p, ok)
		}
	}
}

func TestNpmLockfileVersionRefused(t *testing.T) {
	d := project(t, map[string]string{"package-lock.json": `{"lockfileVersion": 1, "dependencies": {}}`})
	if _, err := Readers["npm"](d, ".", Options{}); err == nil || !strings.Contains(err.Error(), "unexpected") {
		t.Fatalf("lockfile v1: %v", err)
	}
	if _, err := Readers["npm"](d, "../", Options{}); err == nil {
		t.Fatal("subdirectory outside the sources accepted")
	}
}

func TestYarn1(t *testing.T) {
	l := read(t, "yarn", map[string]string{
		"package.json": `{"name": "p", "dependencies": {"x": "^1.0.0"}}`,
		"yarn.lock": "# yarn lockfile v1\n\nx@^1.0.0:\n  version \"1.0.0\"\n  resolved \"https://registry.yarnpkg.com/x/-/x-1.0.0.tgz#" +
			strings.Repeat("b", 40) + "\"\n  integrity " + sri + "\n  dependencies:\n    y \"^1.0.0\"\n\ny@^1.0.0:\n  version \"1.0.0\"\n" +
			"  resolved \"https://registry.yarnpkg.com/y/-/y-1.0.0.tgz#" + strings.Repeat("b", 40) + "\"\n",
	})
	x, ok := entry(l, "x")
	if !ok || len(x.Hashes) != 2 || x.Hashes[0].Alg != "sha1" {
		t.Fatalf("x: %+v", x)
	}
	if p, ok := edge(l, "p", "x"); !ok || p != Runtime {
		t.Errorf("p -> x: %q", p)
	}
	if _, ok := edge(l, "x", "y"); !ok {
		t.Error("x -> y missing")
	}
}

// TestYarn1Marked: the entries of a yarn.lock v1 are marked Yarn1 (chapter yarn 1 by the real yarn, cadrage-yarn1-binaire.md):
// the real yarn downloads the registry and https ones; closure keeps the git ones and checks the local ones.
func TestYarn1Marked(t *testing.T) {
	l := read(t, "yarn", map[string]string{
		"package.json": `{"name": "p", "dependencies": {"x": "^1.0.0"}}`,
		"yarn.lock": "# yarn lockfile v1\n\nx@^1.0.0:\n  version \"1.0.0\"\n  resolved \"https://registry.yarnpkg.com/x/-/x-1.0.0.tgz#" +
			strings.Repeat("b", 40) + "\"\n  integrity " + sri + "\n",
	})
	x, ok := entry(l, "x")
	if !ok || !x.Yarn1 || x.Flat || x.Pnpm {
		t.Fatalf("x: Yarn1 %v, Flat %v, Pnpm %v", x.Yarn1, x.Flat, x.Pnpm)
	}
}

func TestCargo(t *testing.T) {
	l := read(t, "cargo", map[string]string{"Cargo.lock": `version = 3

[[package]]
name = "app"
version = "0.1.0"
dependencies = ["serde"]

[[package]]
name = "serde"
version = "1.0.0"
source = "registry+https://github.com/rust-lang/crates.io-index"
checksum = "` + strings.Repeat("a", 64) + `"
`})
	s, ok := entry(l, "serde")
	if !ok || common.Val(s.URL) != "https://static.crates.io/crates/serde/serde-1.0.0.crate" {
		t.Fatalf("serde: %+v", s)
	}
	if _, ok := edge(l, "app", "serde"); !ok {
		t.Error("app -> serde missing")
	}
}

func TestGomodEscapingAndEdge(t *testing.T) {
	h := strings.Repeat("A", 43) + "="
	l := read(t, "gomod", map[string]string{
		"go.mod": "module example.org/m\n\ngo 1.24\n\nrequire github.com/BurntSushi/toml v1.0.0 // indirect\n",
		"go.sum": "github.com/BurntSushi/toml v1.0.0 h1:" + h + "\ngithub.com/BurntSushi/toml v1.0.0/go.mod h1:" + h + "\n",
	})
	x, ok := entry(l, "github.com/BurntSushi/toml")
	if !ok || common.Val(x.URL) != "https://proxy.golang.org/github.com/!burnt!sushi/toml/@v/v1.0.0.zip" {
		t.Fatalf("module: %+v", x)
	}
	if _, ok := edge(l, "example.org/m", "github.com/BurntSushi/toml"); !ok {
		t.Error("main module edge missing")
	}
}

func TestBundler(t *testing.T) {
	l := read(t, "bundler", map[string]string{
		"Gemfile": "source 'https://rubygems.org'\n",
		"Gemfile.lock": "GEM\n  remote: https://rubygems.org/\n  specs:\n    a (1.0)\n      b (>= 1)\n    b (2.0)\n\nPLATFORMS\n  ruby\n\n" +
			"DEPENDENCIES\n  a\n\nCHECKSUMS\n  a (1.0) sha256=" + strings.Repeat("c", 64) + "\n  b (2.0) sha256=" + strings.Repeat("d", 64) + "\n",
	})
	a, ok := entry(l, "a")
	if !ok || common.Val(a.URL) != "https://rubygems.org/downloads/a-1.0.gem" || len(a.Hashes) != 1 {
		t.Fatalf("a: %+v", a)
	}
	if _, ok := edge(l, "root", "a"); !ok {
		t.Error("root -> a missing")
	}
	if _, ok := edge(l, "a", "b"); !ok {
		t.Error("a -> b missing")
	}
}

func TestPipRequirements(t *testing.T) {
	l := read(t, "pip", map[string]string{
		"requirements.txt": "x==1.0 --hash=sha256:" + strings.Repeat("e", 64) + " \\\n    --hash=sha256:" + strings.Repeat("f", 64) +
			"\ny @ git+https://github.com/o/y@" + strings.Repeat("1", 40) + "\n",
	})
	if len(l.Entries) != 3 {
		t.Fatalf("entries: %+v", l.Entries)
	}
	if y, _ := entry(l, "y"); y.Source != "git" || common.Val(y.Commit) != strings.Repeat("1", 40) {
		t.Errorf("y: %+v", y)
	}
	if len(l.Edges) != 0 {
		t.Error("pip has no graph: no edge expected")
	}
	d := project(t, map[string]string{"requirements.txt": "x>=1.0\n"})
	if _, err := Readers["pip"](d, ".", Options{}); err == nil {
		t.Fatal("unpinned requirement accepted")
	}
}

func TestMavenTestScope(t *testing.T) {
	art := func(a, scope string) string {
		return `{"groupId": "g", "artifactId": "` + a + `", "version": "1", "scope": "` + scope + `", "checksumAlgorithm": "SHA-256", "checksum": "` +
			strings.Repeat("a", 64) + `", "resolved": "https://repo.maven.apache.org/maven2/g/` + a + `/1/` + a + `-1.jar"`
	}
	l := read(t, "maven", map[string]string{"lockfile.json": `{"lockFileVersion": 1, "pom": {"groupId": "g", "artifactId": "app", "version": "1"},
		"dependencies": [` + art("lib", "compile") + `, "children": [` + art("junit", "test") + `}]}]}`})
	if p, ok := edge(l, "g/lib", "g/junit"); !ok || p != Test {
		t.Fatalf("lib -> junit: %q %v", p, ok)
	}
	if p, ok := edge(l, "g/app", "g/lib"); !ok || p != Runtime {
		t.Fatalf("app -> lib: %q %v", p, ok)
	}
	// provided has its own scope; system keeps the build scope (cadrage-trois-retouches.md)
	l = read(t, "maven", map[string]string{"lockfile.json": `{"lockFileVersion": 1, "pom": {"groupId": "g", "artifactId": "app", "version": "1"},
		"dependencies": [` + art("servlet", "provided") + `, "children": [` + art("child", "provided") + `}]}, ` + art("jdk", "system") + `}],
		"mavenPlugins": [` + art("plugin", "provided") + `, "children": [` + art("core", "provided") + `}]}]}`})
	for _, c := range [][3]string{{"g/app", "g/servlet", "provided"}, {"g/servlet", "g/child", "provided"}, {"g/app", "g/jdk", Build}, {"g/app", "g/plugin", Build}, {"g/plugin", "g/core", "provided"}} {
		if p, ok := edge(l, c[0], c[1]); !ok || p != c[2] {
			t.Errorf("%s -> %s: %q %v, %q expected", c[0], c[1], p, ok, c[2])
		}
	}
}

func TestDebLock(t *testing.T) {
	h := strings.Repeat("a", 64)
	lock := "lockfileVersion: 1\nrepositories:\n- id: debian\n  url: https://snapshot.debian.org/archive/debian/20261105T000000Z\n" +
		"  suite: trixie\n  components: main\n  architectures: amd64\n  inrelease: sha256:" + h + "\npackages:\n" +
		"- repository: debian\n  name: automake\n  version: '1:1.17-4'\n  architecture: all\n" +
		"  filename: pool/main/a/automake-1.17/automake_1.17-4_all.deb\n  checksum: sha256:" + h + "\n  size: '861576'\n"
	l := read(t, "deb", map[string]string{"debs.lock.yaml": lock})
	e, ok := entry(l, "debian/automake")
	if !ok || common.Val(e.Version) != "1:1.17-4" || common.Val(e.URL) != "https://snapshot.debian.org/archive/debian/20261105T000000Z/pool/main/a/automake-1.17/automake_1.17-4_all.deb" {
		t.Fatalf("%+v", e)
	}
	r, err := DebRepositories(project(t, map[string]string{"debs.lock.yaml": lock}), ".")
	if err != nil || len(r) != 1 || r[0].InRelease != h || r[0].Sizes["pool/main/a/automake-1.17/automake_1.17-4_all.deb"] != "861576" {
		t.Fatalf("%+v %v", r, err)
	}
	for _, bad := range []string{
		strings.Replace(lock, "inrelease: sha256:", "inrelease: md5:", 1),
		strings.Replace(lock, "url: https://", "url: http://", 1),
		strings.Replace(lock, "filename: pool/main/a/", "filename: pool/../a/", 1),
		strings.Replace(lock, "size: '861576'", "size: 'x'", 1),
		strings.Replace(lock, "repository: debian", "repository: other", 1),
	} {
		if _, err := Readers["deb"](project(t, map[string]string{"debs.lock.yaml": bad}), ".", Options{}); err == nil {
			t.Errorf("accepted:\n%s", bad)
		}
	}
}

// TestGenericLockfileKey: the "lockfile" key of a generic package (chapter C6, cadrage-c6-c2.md L9): followed, relative to the
// package directory, plain segments, confined to the package directory (links followed), a regular file; null stands for the
// default, an empty string, a number and an absolute path are refused. Each refusal is a witness of its check.
func TestGenericLockfileKey(t *testing.T) {
	art := func(n string) string {
		return "metadata:\n  version: \"1.0\"\nartifacts:\n  - download_url: https://example.org/" + n +
			"\n    checksum: \"sha256:" + strings.Repeat("a", 64) + "\"\n"
	}
	root := project(t, map[string]string{
		"p/artifacts.lock.yaml":      art("a.tgz"),
		"p/outils.lock.yaml":         art("b.jar"),
		"p/lock/outils.lock.yaml":    art("c.bin"),
		"p/lock/README":              "",
		"hors.lock.yaml":             art("d.bin"),
		"p/a b.lock.yaml":            art("e.bin"),
		"autre/outils.lock.yaml":     art("f.bin"),
		"p/sous/vide/README":         "",
		"p/sous/artifacts.lock.yaml": art("g.bin"),
	})
	for n, to := range map[string]string{"p/lien.lock.yaml": "outils.lock.yaml", "p/sort.lock.yaml": "../hors.lock.yaml",
		"p/dehors.lock.yaml": "/etc/hostname"} {
		if err := os.Symlink(to, filepath.Join(root, n)); err != nil {
			t.Fatal(err)
		}
	}
	name := func(o Options) (string, error) {
		l, err := Readers["generic"](root, "p", o)
		if err != nil {
			return "", err
		}
		if len(l.Entries) != 1 {
			t.Fatalf("%v: %d entries", o, len(l.Entries))
		}
		return l.Entries[0].Name, nil
	}
	for k, want := range map[string]string{"": "a.tgz", "artifacts.lock.yaml": "a.tgz", "outils.lock.yaml": "b.jar",
		"./outils.lock.yaml": "b.jar", "lock/outils.lock.yaml": "c.bin", "lock/../outils.lock.yaml": "b.jar",
		"lien.lock.yaml": "b.jar", "sous/artifacts.lock.yaml": "g.bin"} {
		if n, err := name(Options{Lockfile: k}); err != nil || n != want {
			t.Errorf("lockfile %q: %q %v, %q expected", k, n, err, want)
		}
		if fs, err := GenericNames(root, "p", Options{Lockfile: k}); err != nil || len(fs) != 1 || fs[0].Name != want {
			t.Errorf("GenericNames, lockfile %q: %v %v", k, fs, err)
		}
	}
	for k, want := range map[string]string{
		"../hors.lock.yaml":                       "outside its package directory",
		"../autre/outils.lock.yaml":               "outside its package directory",
		"sort.lock.yaml":                          "outside its package directory",
		"dehors.lock.yaml":                        "outside its package directory",
		filepath.Join(root, "p/outils.lock.yaml"): "plain relative form",
		"a b.lock.yaml":                           "plain relative form",
		"lock//outils.lock.yaml":                  "plain relative form",
		"rien.lock.yaml":                          "missing file: rien.lock.yaml",
		"lock":                                    "not a regular file",
		"sous/vide":                               "not a regular file",
	} {
		if _, err := name(Options{Lockfile: k}); err == nil || !strings.Contains(err.Error(), want) {
			t.Errorf("lockfile %q: %v, %q expected", k, err, want)
		}
		if _, err := GenericNames(root, "p", Options{Lockfile: k}); err == nil || !strings.Contains(err.Error(), want) {
			t.Errorf("GenericNames, lockfile %q: %v, %q expected", k, err, want)
		}
	}
	// the refusal texts name the lockfile read, the default one unchanged
	if _, err := Readers["generic"](project(t, map[string]string{"x.yaml": "metadata:\n  version: \"1.0\"\n"}), ".", Options{Lockfile: "x.yaml"}); err == nil || err.Error() != "x.yaml: missing or unreadable artifacts list" {
		t.Errorf("x.yaml: %v", err)
	}
	if _, err := Readers["generic"](project(t, map[string]string{"artifacts.lock.yaml": "metadata:\n  version: \"1.0\"\n"}), ".", Options{}); err == nil || err.Error() != "artifacts.lock.yaml: missing or unreadable artifacts list" {
		t.Errorf("default: %v", err)
	}
	// the key in the list of packages: null is the default, an empty string or a number is refused, other types ignore it
	for in, want := range map[string]string{
		`[{"type": "generic", "lockfile": "outils.lock.yaml"}]`: "outils.lock.yaml",
		`[{"type": "generic", "lockfile": null}]`:               "",
		`[{"type": "generic"}]`:                                 "",
		`[{"type": "npm", "lockfile": 3}]`:                      "",
	} {
		if ps, err := ReadPackages(in); err != nil || ps[0].Options.Lockfile != want {
			t.Errorf("%s: %v %v", in, ps, err)
		}
	}
	for _, in := range []string{`[{"type": "generic", "lockfile": ""}]`, `[{"type": "generic", "lockfile": 3}]`} {
		if _, err := ReadPackages(in); err == nil || !strings.Contains(err.Error(), "lockfile must be a non-empty relative path") {
			t.Errorf("%s: %v", in, err)
		}
	}
}

// TestHermetoBackend: the Hermeto backend of each package type (chapter C2), yarn-classic for a yarn.lock v1.
func TestHermetoBackend(t *testing.T) {
	root := project(t, map[string]string{"v1/yarn.lock": "# yarn lockfile v1\n", "berry/yarn.lock": "__metadata:\n  version: 8\n"})
	for _, c := range [][3]string{{"npm", ".", "npm"}, {"pnpm", ".", "pnpm"}, {"generic", ".", "generic"}, {"maven", ".", "x-maven"},
		{"x-maven", ".", "x-maven"}, {"uv", ".", "x-uv"}, {"pip", ".", "pip"}, {"gomod", ".", "gomod"}, {"rpm", ".", "rpm"},
		{"cargo", ".", "cargo"}, {"bundler", ".", "bundler"}, {"yarn", "v1", "yarn-classic"}, {"yarn", "berry", "yarn"},
		{"composer", ".", ""}, {"deb", ".", ""}} {
		if b := HermetoBackend(root, c[1], c[0]); b != c[2] {
			t.Errorf("%s at %s: %q, %q expected", c[0], c[1], b, c[2])
		}
	}
}

// TestWorkspacesForms: forms of the yarn workspaces option (cadrage-yarn-workspaces.md, point 6): null stands for no option, an
// empty list is refused, as in Hermeto's model; requirements_files, read by the same list helper, keeps the oracle's reading.
func TestWorkspacesForms(t *testing.T) {
	ps, err := ReadPackages(`[{"type": "yarn", "workspaces": null}]`)
	if err != nil || ps[0].Options.AWorkspaces {
		t.Errorf("null: %v %+v", err, ps)
	}
	ps, err = ReadPackages(`[{"type": "yarn", "workspaces": ["a", "@s/b"]}]`)
	if err != nil || !ps[0].Options.AWorkspaces || strings.Join(ps[0].Options.Workspaces, " ") != "a @s/b" {
		t.Errorf("list: %v %+v", err, ps)
	}
	for in, msg := range map[string]string{
		`[{"type": "yarn", "workspaces": []}]`:    "workspaces must not be an empty list",
		`[{"type": "yarn", "workspaces": "a"}]`:   "workspaces must be a list",
		`[{"type": "yarn", "workspaces": [3]}]`:   "unreadable workspaces",
		`[{"type": "yarn", "workspaces": false}]`: "workspaces must be a list",
	} {
		if _, err := ReadPackages(in); err == nil || !strings.Contains(err.Error(), msg) {
			t.Errorf("%s: %v", in, err)
		}
	}
	if ps, err := ReadPackages(`[{"type": "pip", "requirements_files": []}]`); err != nil || !ps[0].Options.AReqFiles {
		t.Errorf("requirements_files []: %v %+v", err, ps)
	}
	if _, err := ReadPackages(`[{"type": "pip", "requirements_files": null}]`); err == nil {
		t.Error("requirements_files null: accepted")
	}
}
