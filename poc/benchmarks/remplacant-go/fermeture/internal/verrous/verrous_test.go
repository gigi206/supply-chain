package verrous

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"fermeture/internal/commun"
)

// projet écrit des fichiers dans un dossier temporaire et renvoie sa racine.
func projet(t *testing.T, fichiers map[string]string) string {
	t.Helper()
	d := t.TempDir()
	for n, c := range fichiers {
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

func lire(t *testing.T, typ string, fichiers map[string]string) Lecture {
	t.Helper()
	l, err := Lecteurs[typ](projet(t, fichiers), ".", Options{})
	if err != nil {
		t.Fatalf("%s : %v", typ, err)
	}
	return l
}

// arete cherche une arête de nom à nom, et renvoie sa portée.
func arete(l Lecture, de, vers string) (string, bool) {
	for _, a := range l.Aretes {
		if (a.De.Nom == de || de == "racine" && a.De.Racine) && a.Vers.Nom == vers {
			return a.Portee, true
		}
	}
	return "", false
}

func entree(l Lecture, nom string) (commun.Entree, bool) {
	for _, e := range l.Entrees {
		if e.Nom == nom {
			return e, true
		}
	}
	return commun.Entree{}, false
}

const sri = "sha512-" + "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

func TestNpmEntreesEtAretes(t *testing.T) {
	l := lire(t, "npm", map[string]string{
		"package.json": `{"name": "p", "version": "1.0.0", "dependencies": {"a": "1"}, "devDependencies": {"b": "1"}}`,
		"package-lock.json": `{"name": "p", "version": "1.0.0", "lockfileVersion": 3, "packages": {
			"": {"name": "p", "version": "1.0.0", "dependencies": {"a": "1"}, "devDependencies": {"b": "1"}},
			"node_modules/a": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/a/-/a-1.0.0.tgz", "integrity": "` + sri + `", "dependencies": {"c": "2"}},
			"node_modules/a/node_modules/c": {"version": "2.0.0", "resolved": "https://registry.npmjs.org/c/-/c-2.0.0.tgz", "integrity": "` + sri + `"},
			"node_modules/b": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/b/-/b-1.0.0.tgz", "integrity": "` + sri + `", "dev": true}}}`,
	})
	if len(l.Entrees) != 4 {
		t.Fatalf("entrées : %d", len(l.Entrees))
	}
	if b, _ := entree(l, "b"); !commun.A(b.Props, "dev") {
		t.Errorf("b sans dev : %v", b.Props)
	}
	for _, c := range [][3]string{{"p", "a", Execution}, {"p", "b", Dev}, {"a", "c", Execution}} {
		if p, ok := arete(l, c[0], c[1]); !ok || p != c[2] {
			t.Errorf("arête %s -> %s : %q %v", c[0], c[1], p, ok)
		}
	}
}

func TestNpmVersionDeVerrouRefusee(t *testing.T) {
	d := projet(t, map[string]string{"package-lock.json": `{"lockfileVersion": 1, "dependencies": {}}`})
	if _, err := Lecteurs["npm"](d, ".", Options{}); err == nil || !strings.Contains(err.Error(), "non prévue") {
		t.Fatalf("verrou v1 : %v", err)
	}
	if _, err := Lecteurs["npm"](d, "../", Options{}); err == nil {
		t.Fatal("sous-dossier hors des sources accepté")
	}
}

func TestYarn1(t *testing.T) {
	l := lire(t, "yarn", map[string]string{
		"package.json": `{"name": "p", "dependencies": {"x": "^1.0.0"}}`,
		"yarn.lock": "# yarn lockfile v1\n\nx@^1.0.0:\n  version \"1.0.0\"\n  resolved \"https://registry.yarnpkg.com/x/-/x-1.0.0.tgz#" +
			strings.Repeat("b", 40) + "\"\n  integrity " + sri + "\n  dependencies:\n    y \"^1.0.0\"\n\ny@^1.0.0:\n  version \"1.0.0\"\n" +
			"  resolved \"https://registry.yarnpkg.com/y/-/y-1.0.0.tgz#" + strings.Repeat("b", 40) + "\"\n",
	})
	x, ok := entree(l, "x")
	if !ok || len(x.Hashes) != 2 || x.Hashes[0].Alg != "sha1" {
		t.Fatalf("x : %+v", x)
	}
	if p, ok := arete(l, "p", "x"); !ok || p != Execution {
		t.Errorf("p -> x : %q", p)
	}
	if _, ok := arete(l, "x", "y"); !ok {
		t.Error("x -> y absente")
	}
}

func TestCargo(t *testing.T) {
	l := lire(t, "cargo", map[string]string{"Cargo.lock": `version = 3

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
	s, ok := entree(l, "serde")
	if !ok || commun.Val(s.URL) != "https://static.crates.io/crates/serde/serde-1.0.0.crate" {
		t.Fatalf("serde : %+v", s)
	}
	if _, ok := arete(l, "app", "serde"); !ok {
		t.Error("app -> serde absente")
	}
}

func TestGomodEchappementEtArete(t *testing.T) {
	h := strings.Repeat("A", 43) + "="
	l := lire(t, "gomod", map[string]string{
		"go.mod": "module exemple.org/m\n\ngo 1.24\n\nrequire github.com/BurntSushi/toml v1.0.0 // indirect\n",
		"go.sum": "github.com/BurntSushi/toml v1.0.0 h1:" + h + "\ngithub.com/BurntSushi/toml v1.0.0/go.mod h1:" + h + "\n",
	})
	x, ok := entree(l, "github.com/BurntSushi/toml")
	if !ok || commun.Val(x.URL) != "https://proxy.golang.org/github.com/!burnt!sushi/toml/@v/v1.0.0.zip" {
		t.Fatalf("module : %+v", x)
	}
	if _, ok := arete(l, "exemple.org/m", "github.com/BurntSushi/toml"); !ok {
		t.Error("arête du module principal absente")
	}
}

func TestBundler(t *testing.T) {
	l := lire(t, "bundler", map[string]string{
		"Gemfile": "source 'https://rubygems.org'\n",
		"Gemfile.lock": "GEM\n  remote: https://rubygems.org/\n  specs:\n    a (1.0)\n      b (>= 1)\n    b (2.0)\n\nPLATFORMS\n  ruby\n\n" +
			"DEPENDENCIES\n  a\n\nCHECKSUMS\n  a (1.0) sha256=" + strings.Repeat("c", 64) + "\n  b (2.0) sha256=" + strings.Repeat("d", 64) + "\n",
	})
	a, ok := entree(l, "a")
	if !ok || commun.Val(a.URL) != "https://rubygems.org/downloads/a-1.0.gem" || len(a.Hashes) != 1 {
		t.Fatalf("a : %+v", a)
	}
	if _, ok := arete(l, "racine", "a"); !ok {
		t.Error("racine -> a absente")
	}
	if _, ok := arete(l, "a", "b"); !ok {
		t.Error("a -> b absente")
	}
}

func TestPipRequirements(t *testing.T) {
	l := lire(t, "pip", map[string]string{
		"requirements.txt": "x==1.0 --hash=sha256:" + strings.Repeat("e", 64) + " \\\n    --hash=sha256:" + strings.Repeat("f", 64) +
			"\ny @ git+https://github.com/o/y@" + strings.Repeat("1", 40) + "\n",
	})
	if len(l.Entrees) != 3 {
		t.Fatalf("entrées : %+v", l.Entrees)
	}
	if y, _ := entree(l, "y"); y.Source != "git" || commun.Val(y.Commit) != strings.Repeat("1", 40) {
		t.Errorf("y : %+v", y)
	}
	if len(l.Aretes) != 0 {
		t.Error("pip n'a pas de graphe : aucune arête attendue")
	}
	d := projet(t, map[string]string{"requirements.txt": "x>=1.0\n"})
	if _, err := Lecteurs["pip"](d, ".", Options{}); err == nil {
		t.Fatal("exigence non figée acceptée")
	}
}

func TestMavenPorteeTest(t *testing.T) {
	art := func(a, scope string) string {
		return `{"groupId": "g", "artifactId": "` + a + `", "version": "1", "scope": "` + scope + `", "checksumAlgorithm": "SHA-256", "checksum": "` +
			strings.Repeat("a", 64) + `", "resolved": "https://repo.maven.apache.org/maven2/g/` + a + `/1/` + a + `-1.jar"`
	}
	l := lire(t, "maven", map[string]string{"lockfile.json": `{"lockFileVersion": 1, "pom": {"groupId": "g", "artifactId": "app", "version": "1"},
		"dependencies": [` + art("lib", "compile") + `, "children": [` + art("junit", "test") + `}]}]}`})
	if p, ok := arete(l, "g/lib", "g/junit"); !ok || p != Test {
		t.Fatalf("lib -> junit : %q %v", p, ok)
	}
	if p, ok := arete(l, "g/app", "g/lib"); !ok || p != Execution {
		t.Fatalf("app -> lib : %q %v", p, ok)
	}
}
