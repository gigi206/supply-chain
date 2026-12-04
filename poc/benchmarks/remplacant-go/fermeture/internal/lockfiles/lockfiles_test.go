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
