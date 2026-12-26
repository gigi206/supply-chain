package lockfiles

import (
	"path/filepath"
	"strings"
	"testing"
)

// Refusals held one by one (cadrage-mutations.md, « Essais des refus sensibles »): each project is read when sound, then refused for one
// flaw. "text only" marks the flaws another refusal would also stop: the test then only holds the reason given.

func TestSensitiveRefusals(t *testing.T) {
	hex := func(c string) string { return strings.Repeat(c, 64) }
	h1 := func(c string) string { return "h1:" + strings.Repeat(c, 43) + "=" }
	pipfile := func(entry string) string {
		return `{"_meta": {"pipfile-spec": 6}, "default": {"x": ` + entry + `}, "develop": {}}`
	}
	npm := func(link string) map[string]string {
		return map[string]string{"package.json": `{"name": "p", "version": "1.0.0", "dependencies": {"a": "file:a"}}`,
			"a/package.json": `{"name": "a", "version": "1.0.0"}`,
			"package-lock.json": `{"name": "p", "version": "1.0.0", "lockfileVersion": 3, "packages": {
				"": {"name": "p", "version": "1.0.0", "dependencies": {"a": "file:a"}}, "a": {"version": "1.0.0"}, "node_modules/a": ` + link + `}}`}
	}
	work := func(sum string) map[string]string {
		const mod = "\n\ngo 1.21\n\nrequire example.org/x v1.0.0\n"
		return map[string]string{"go.work": "go 1.21\n\nuse (\n\t.\n\t./b\n)\n", "go.mod": "module example.org/a" + mod, "b/go.mod": "module example.org/b" + mod,
			"go.sum": "example.org/x v1.0.0 " + h1("A") + "\n", "b/go.sum": "example.org/x v1.0.0 " + sum + "\n"}
	}
	uv := func(hash string) map[string]string {
		return map[string]string{"pyproject.toml": "[project]\nname = \"p\"\nversion = \"1\"\n",
			"uv.lock": "version = 1\n\n[[package]]\nname = \"x\"\nversion = \"1.0\"\nsource = { registry = \"https://pypi.org/simple\" }\n" +
				"sdist = { url = \"https://files.pythonhosted.org/packages/x-1.0.tar.gz\", hash = \"" + hash + "\", size = 1 }\n"}
	}
	yarn1 := func(second string) map[string]string {
		one := func(d, v string) string {
			return "x@" + d + ":\n  version \"" + v + "\"\n  resolved \"https://registry.yarnpkg.com/x/-/x-" + v + ".tgz#" + strings.Repeat("b", 40) + "\"\n  integrity " + sri + "\n\n"
		}
		return map[string]string{"package.json": `{"name": "p", "dependencies": {"x": "^1.0.0"}}`, "yarn.lock": "# yarn lockfile v1\n\n" + one("^1.0.0", "1.0.0") + one(second, "1.1.0")}
	}
	berry := func(second string) map[string]string {
		one := func(d, v string) string {
			return "\"" + d + "\":\n  version: " + v + "\n  resolution: \"x@npm:" + v + "\"\n  checksum: 10c0/" + strings.Repeat("a", 128) + "\n  languageName: node\n  linkType: hard\n\n"
		}
		return map[string]string{"package.json": `{"name": "p", "packageManager": "yarn@4.18.0", "dependencies": {"x": "^1.0.0"}}`,
			"yarn.lock": "__metadata:\n  version: 8\n  cacheKey: 10c0\n\n" + one("x@npm:^1.0.0", "1.0.0") + one(second, "1.1.0") +
				"\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  dependencies:\n    x: \"npm:^1.0.0\"\n  languageName: unknown\n  linkType: soft\n"}
	}
	one := func(n, s string) map[string]string { return map[string]string{n: s} }
	for _, c := range []struct {
		what, typ   string
		sound, flaw map[string]string
		reason      string
	}{
		{"Pipfile.lock, digest without an algorithm (text only)", "pipfile", one("Pipfile.lock", pipfile(`{"version": "==1.0", "hashes": ["sha256:`+hex("a")+`"]}`)),
			one("Pipfile.lock", pipfile(`{"version": "==1.0", "hashes": ["`+hex("a")+`"]}`)), "Pipfile.lock: unreadable digest"},
		{"Pipfile.lock, file digest without an algorithm (text only)", "pipfile", one("Pipfile.lock", pipfile(`{"file": "https://h.example/x.tar.gz", "hashes": ["sha256:`+hex("a")+`"]}`)),
			one("Pipfile.lock", pipfile(`{"file": "https://h.example/x.tar.gz", "hashes": ["`+hex("a")+`"]}`)), "Pipfile.lock: unreadable digest"},
		{"npm link to a package the lockfile does not hold", "npm", npm(`{"resolved": "a", "link": true}`), npm(`{"resolved": "b", "link": true}`), "npm link without a target"},
		{"npm link without a target", "npm", npm(`{"resolved": "a", "link": true}`), npm(`{"link": true}`), "npm link without a target"},
		{"go.sum of two modules of a workspace", "gomod", work(h1("A")), work(h1("B")), "go.sum: two digests"},
		{"requirement by URL, two sha256", "pip", one("requirements.txt", "x @ https://h.example/x.tar.gz#sha256="+hex("a")+" --hash=sha256:"+hex("a")+"\n"),
			one("requirements.txt", "x @ https://h.example/x.tar.gz#sha256="+hex("a")+" --hash=sha256:"+hex("b")+"\n"), "URL with several digests"},
		{"requirements, inclusion by an absolute path (text only)", "pip", map[string]string{"requirements.txt": "-r more.txt\n", "more.txt": "x==1.0\n"},
			map[string]string{"requirements.txt": "-r /" + strings.Repeat("d/", 200) + "more.txt\n"}, "requirements: inclusion outside the sources"},
		{"uv.lock, digest without an algorithm (text only)", "uv", uv("sha256:" + hex("a")), uv(hex("a")), "uv.lock: unreadable digest"},
		{"yarn 1, descriptor of two blocks", "yarn", yarn1("^1.1.0"), yarn1("^1.0.0"), "yarn.lock: duplicate descriptor"},
		{"yarn 2+, descriptor of two entries", "yarn", berry("x@npm:^1.1.0"), berry("x@npm:^1.1.0, x@npm:^1.0.0"), "yarn.lock: duplicate descriptor"},
	} {
		reader, ok := Readers[c.typ]
		if !ok {
			t.Fatalf("%s: no reader %s", c.what, c.typ)
		}
		if _, err := reader(filepath.Clean(project(t, c.sound)), ".", Options{}); err != nil {
			t.Errorf("%s: sound project refused: %v", c.what, err)
		}
		if _, err := reader(filepath.Clean(project(t, c.flaw)), ".", Options{}); err == nil || !strings.Contains(err.Error(), c.reason) {
			t.Errorf("%s: %q expected, got %v", c.what, c.reason, err)
		}
	}
}

// flaw is a sound project and the one replacement (every occurrence of old in file; an empty old replaces the whole file) that must be
// refused for reason.
type flaw struct {
	what, typ      string
	sound          map[string]string
	file, old, new string
	reason         string
	sub            string
	opts           Options
}

func (f flaw) broken(t *testing.T) map[string]string {
	t.Helper()
	r := map[string]string{}
	for k, v := range f.sound {
		r[k] = v
	}
	if f.old == "" {
		r[f.file] = f.new
	} else if r[f.file] = strings.ReplaceAll(r[f.file], f.old, f.new); r[f.file] == f.sound[f.file] {
		t.Fatalf("%s: nothing replaced in %s", f.what, f.file)
	}
	return r
}

const (
	pnpmLockFixture = "lockfileVersion: '9.0'\n\ncatalogs:\n  default:\n    a:\n      specifier: ^1.0.0\n      version: 1.0.0\n\nimporters:\n\n  .:\n    dependencies:\n" +
		"      a:\n        specifier: 'catalog:'\n        version: 1.0.0\n\npackages:\n\n  a@1.0.0:\n    resolution: {integrity: " + sri + "}\n    os: [linux]\n\n" +
		"snapshots:\n\n  a@1.0.0:\n    dependencies:\n      b: 2.0.0\n"
	debLockFixture = "lockfileVersion: '1'\nlockfileVendor: debian\nrepositories:\n  - id: site\n    url: https://deb.example/debian\n    suite: trixie\n" +
		"    components: main\n    architectures: amd64\n    inrelease: sha256:" + sixtyFour + "\npackages:\n  - repository: site\n    name: x\n    version: '1.0'\n" +
		"    architecture: amd64\n    filename: pool/main/x/x_1.0_amd64.deb\n    size: '10'\n    checksum: sha256:" + sixtyFour + "\n"
	sixtyFour = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
	forty     = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
)

func pnpmFixture() map[string]string {
	return map[string]string{"package.json": `{"name": "p", "version": "1.0.0", "dependencies": {"a": "catalog:"}}`,
		"pnpm-workspace.yaml": "catalog:\n  a: ^1.0.0\n", "pnpm-lock.yaml": pnpmLockFixture}
}

// lockfileFlaws: the refusals of the readers that no test and no altered lockfile reached (cadrage-mutations.md, « 70 refus »). Without
// each of them, the reader alone accepts the flaw, or crashes where the comment says so.
func lockfileFlaws() []flaw {
	composer := map[string]string{"composer.lock": `{"packages": [{"name": "a/b", "version": "1.0", "source": {"type": "git", "url": "https://h.example/b.git", "reference": "` +
		forty + `"}}], "packages-dev": []}`}
	cmake := map[string]string{"CMakeLists.txt": "file(DOWNLOAD https://h.example/x.tar.gz x.tar.gz EXPECTED_HASH SHA256=" + sixtyFour + ")\n"}
	poetry := map[string]string{"poetry.lock": "[[package]]\nname = \"x\"\nversion = \"1.0\"\nfiles = [{file = \"x-1.0.tar.gz\", hash = \"sha256:" + sixtyFour +
		"\"}]\n\n[metadata]\nlock-version = \"2.1\"\n"}
	pipfile := map[string]string{"Pipfile.lock": `{"_meta": {"pipfile-spec": 6}, "default": {"x": {"version": "==1.0", "hashes": ["sha256:` + sixtyFour + `"]}}, "develop": {}}`}
	nuget := map[string]string{"packages.lock.json": `{"version": 1, "dependencies": {"net8.0": {"X": {"type": "Direct", "resolved": "1.0.0", "contentHash": "` + sri[7:] + `"}}}}`}
	deb := map[string]string{"debs.lock.yaml": debLockFixture}
	npm := map[string]string{"package.json": `{"name": "p", "version": "1.0.0", "dependencies": {"a": "1"}}`,
		"package-lock.json": `{"name": "p", "version": "1.0.0", "lockfileVersion": 3, "packages": {"": {"name": "p", "version": "1.0.0", "dependencies": {"a": "1"}},
			"node_modules/a": {"version": "1.0.0", "resolved": "https://registry.npmjs.org/a/-/a-1.0.0.tgz", "integrity": "` + sri + `"}}}`}
	gomod := map[string]string{"go.mod": "module example.org/p\n\ngo 1.21\n\nrequire example.org/x v1.0.0\n\nreplace example.org/x => ./x\n", "x/go.mod": "module example.org/x\n\ngo 1.21\n"}
	maven := map[string]string{"lockfile.json": `{"lockFileVersion": 1, "dependencies": [{"groupId": "g", "artifactId": "a", "version": "1", "resolved": "https://h.example/a-1.jar",
		"checksumAlgorithm": "SHA-256", "checksum": "` + sixtyFour + `", "children": []}]}`}
	generic := map[string]string{"artifacts.lock.yaml": "metadata:\n  version: '1.0'\nartifacts:\n  - download_url: https://h.example/x.tar.gz\n    filename: d/x.tar.gz\n    checksum: sha256:" + sixtyFour + "\n"}
	git := map[string]string{"requirements.txt": "x @ git+https://h.example/x.git@" + forty + "\n"}
	include := map[string]string{"requirements.txt": "-r more.txt\n", "more.txt": "x==1.0\n"}
	project := map[string]string{"pyproject.toml": "project = {name = \"p\", version = \"1\"}\n"}
	const file = "url = \"https://files.pythonhosted.org/packages/x-1.0.tar.gz\", hash = \"sha256:" + sixtyFour + "\""
	uv := map[string]string{"uv.lock": "version = 1\n\n[[package]]\nname = \"x\"\nversion = \"1.0\"\nsource = { registry = \"https://pypi.org/simple\" }\nsdist = { " + file + " }\nwheels = [{ " + file + " }]\n"}
	uvGit := map[string]string{"uv.lock": "version = 1\n\n[[package]]\nname = \"x\"\nversion = \"1.0\"\nsource = { git = \"https://h.example/x.git?rev=main#" + forty + "\" }\n"}
	yarnBlock := "# yarn lockfile v1\n\nx@^1.0.0:\n  version \"1.0.0\"\n  resolved \"https://registry.yarnpkg.com/x/-/x-1.0.0.tgz#" + forty + "\"\n  integrity " + sri + "\n"
	yarn1 := map[string]string{"proj/package.json": `{"name": "p", "workspaces": ["in"], "dependencies": {"x": "^1.0.0"}}`, "proj/yarn.lock": yarnBlock,
		"proj/in/package.json": `{"name": "in", "version": "1.0.0"}`, "out/package.json": `{"name": "out", "version": "1.0.0"}`}
	berry := map[string]string{"package.json": `{"name": "p", "dependencies": {"x": "^1.0.0"}}`,
		"yarn.lock": "__metadata:\n  version: 8\n  cacheKey: 10c0\n\n\"x@npm:^1.0.0\":\n  version: 1.0.0\n  resolution: \"x@npm:1.0.0\"\n  checksum: 10c0/" + sixtyFour + sixtyFour +
			"\n  languageName: node\n  linkType: hard\n\n\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  dependencies:\n    x: \"npm:^1.0.0\"\n" +
			"  languageName: unknown\n  linkType: soft\n"}
	const lock, npmLock, debLock = "pnpm-lock.yaml", "package-lock.json", "debs.lock.yaml"
	return []flaw{
		{what: "composer.lock without packages", typ: "composer", sound: composer, file: "composer.lock", old: `{"packages":`, new: `{"other":`, reason: "composer.lock: unexpected form"},
		{what: "composer package without source or dist", typ: "composer", sound: composer, file: "composer.lock", old: `"source"`, new: `"other"`, reason: "without source"},
		{what: "composer packages-dev not a list", typ: "composer", sound: composer, file: "composer.lock", old: `"packages-dev": []`, new: `"packages-dev": 1`, reason: "packages-dev: list expected"},
		{what: "file(DOWNLOAD) alone (crash)", typ: "cmake", sound: cmake, file: "CMakeLists.txt", new: "file(DOWNLOAD)\n", reason: "without a URL"},
		{what: "poetry.lock version 1", typ: "poetry", sound: poetry, file: "poetry.lock", old: `"2.1"`, new: `"1.1"`, reason: "poetry.lock of unexpected version"},
		{what: "poetry source of an unknown type", typ: "poetry", sound: poetry, file: "poetry.lock", old: "files =", new: "source = {type = \"svn\"}\nfiles =", reason: "poetry.lock: unexpected source"},
		{what: "Pipfile.lock of another spec", typ: "pipfile", sound: pipfile, file: "Pipfile.lock", old: `"pipfile-spec": 6`, new: `"pipfile-spec": 5`, reason: "Pipfile.lock: unexpected form"},
		{what: "Pipfile.lock section not an object", typ: "pipfile", sound: pipfile, file: "Pipfile.lock", old: `"develop": {}`, new: `"develop": "x"`, reason: "Pipfile.lock: unreadable develop"},
		{what: "Pipfile.lock version not pinned (crash)", typ: "pipfile", sound: pipfile, file: "Pipfile.lock", old: "==1.0", new: ">=1.0", reason: "Pipfile.lock: x '>=1.0'"},
		{what: "packages.lock.json version 3", typ: "nuget", sound: nuget, file: "packages.lock.json", old: `"version": 1`, new: `"version": 3`, reason: "packages.lock.json of unexpected version"},
		{what: "packages.lock.json framework not an object", typ: "nuget", sound: nuget, file: "packages.lock.json", new: `{"version": 1, "dependencies": {"net8.0": []}}`, reason: "packages.lock.json: unreadable net8.0"},
		{what: "contentHash not base64", typ: "nuget", sound: nuget, file: "packages.lock.json", old: sri[7:], new: "!!!!", reason: "unreadable contentHash"},

		{what: "debs.lock.yaml version 2", typ: "deb", sound: deb, file: debLock, old: "lockfileVersion: '1'", new: "lockfileVersion: '2'", reason: "debs.lock.yaml: unexpected version"},
		{what: "deb vendor with a path", typ: "deb", sound: deb, file: debLock, old: "lockfileVendor: debian", new: "lockfileVendor: ../debian", reason: "vendor unreadable"},
		{what: "deb repository without components", typ: "deb", sound: deb, file: debLock, old: "components: main", new: "components: []", reason: "components unreadable"},
		{what: "deb architecture with a path", typ: "deb", sound: deb, file: debLock, old: "architectures: amd64", new: "architectures: amd64 ../x", reason: "architectures unreadable '../x'"},
		{what: "debs.lock.yaml without repositories", typ: "deb", sound: deb, file: debLock, new: "lockfileVersion: '1'\nrepositories: []\npackages: []\n", reason: "repositories unreadable"},
		{what: "deb repository id with a path", typ: "deb", sound: deb, file: debLock, old: "site", new: "../site", reason: "repository id unreadable or repeated"},
		{what: "deb repository id repeated", typ: "deb", sound: deb, file: debLock, old: "packages:\n", new: "  - id: site\n    url: https://other.example/debian\n    suite: sid\n" +
			"    components: main\n    architectures: amd64\n    inrelease: sha256:" + sixtyFour + "\npackages:\n", reason: "repository id unreadable or repeated"},
		{what: "deb suite with a path", typ: "deb", sound: deb, file: debLock, old: "suite: trixie", new: "suite: ../trixie", reason: "suite unreadable"},
		{what: "deb packages not a list", typ: "deb", sound: deb, file: debLock, old: debLockFixture[strings.Index(debLockFixture, "packages:"):], new: "packages: x\n", reason: "debs.lock.yaml: packages unreadable"},
		{what: "deb name with a path", typ: "deb", sound: deb, file: debLock, old: "name: x\n", new: "name: ../x\n", reason: "name or architecture unreadable"},
		{what: "deb package architecture with a path", typ: "deb", sound: deb, file: debLock, old: "architecture: amd64", new: "architecture: ../amd64", reason: "name or architecture unreadable"},

		{what: "npm integrity not a string", typ: "npm", sound: npm, file: npmLock, old: `"` + sri + `"`, new: "1", reason: "unreadable integrity: node_modules/a"},
		{what: "replace without a module (crash)", typ: "gomod", sound: gomod, file: "go.mod", old: "replace example.org/x =>", new: "replace =>", reason: "go.mod line 7"},
		{what: "replace of three words", typ: "gomod", sound: gomod, file: "go.mod", old: "x => ./x", new: "x v1.0.0 y => ./x", reason: "go.mod line 7"},
		{what: "unknown directive in go.mod", typ: "gomod", sound: gomod, file: "go.mod", old: "go 1.21", new: "golang 1.21", reason: "go.mod line 3"},
		{what: "replacement directory without go.mod", typ: "gomod", sound: gomod, file: "go.mod", old: "=> ./x", new: "=> ./y", reason: "replacement of example.org/x without go.mod"},
		{what: "maven lockfile version 3", typ: "maven", sound: maven, file: "lockfile.json", old: `"lockFileVersion": 1`, new: `"lockFileVersion": 3`, reason: "lockfile.json of unexpected version"},
		{what: "maven artifact over http", typ: "maven", sound: maven, file: "lockfile.json", old: "https://", new: "http://", reason: "maven artifact without an https URL"},
		{what: "maven children not a list", typ: "maven", sound: maven, file: "lockfile.json", old: `"children": []`, new: `"children": "x"`, reason: "maven artifact: unreadable children"},
		{what: "generic file name leaving its directory", typ: "generic", sound: generic, file: "artifacts.lock.yaml", old: "filename: d/", new: "filename: ../", reason: "unexpected file name"},
		{what: "generic absolute file name", typ: "generic", sound: generic, file: "artifacts.lock.yaml", old: "filename: d/", new: "filename: /d/", reason: "unexpected file name"},
		{what: "generic artifact of an unknown type", typ: "generic", sound: generic, file: "artifacts.lock.yaml", old: "    filename:", new: "    type: git\n    filename:", reason: "artifact of unexpected type"},

		{what: "pnpm empty package key (crash)", typ: "pnpm", sound: pnpmFixture(), file: lock, old: "packages:\n\n", new: "packages:\n\n  '':\n    resolution: {integrity: " + sri + "}\n\n", reason: "pnpm-lock.yaml: key ''"},
		{what: "pnpm lockfile version 6", typ: "pnpm", sound: pnpmFixture(), file: lock, old: "'9.0'", new: "'6.0'", reason: "pnpm-lock.yaml of unexpected version"},
		{what: "pnpm snapshot version not a string", typ: "pnpm", sound: pnpmFixture(), file: lock, old: "b: 2.0.0", new: "b: [x]", reason: "unreadable version b"},
		{what: "pnpm integrity not a string", typ: "pnpm", sound: pnpmFixture(), file: lock, old: sri, new: "[x]", reason: "pnpm-lock.yaml: unreadable integrity"},
		{what: "pnpm resolution of an unknown type", typ: "pnpm", sound: pnpmFixture(), file: lock, old: "integrity: " + sri, new: "type: svn", reason: "unexpected resolution a@1.0.0 'svn'"},
		{what: "pnpm catalog changed after the lockfile", typ: "pnpm", sound: pnpmFixture(), file: "pnpm-workspace.yaml", old: "^1.0.0", new: "^2.0.0", reason: "does not match pnpm-workspace.yaml"},

		{what: "git requirement on a branch (crash)", typ: "pip", sound: git, file: "requirements.txt", old: "@" + forty, new: "@main", reason: "git dependency without a full commit"},
		{what: "requirements including themselves (endless)", typ: "pip", sound: include, file: "more.txt", old: "x==1.0", new: "-r requirements.txt", reason: "requirements: circular inclusion"},
		{what: "pyproject project not a table", typ: "pip", sound: project, file: "pyproject.toml", new: "project = \"p\"\n", reason: "pyproject.toml: unreadable project"},
		{what: "uv sdist not a table", typ: "uv", sound: uv, file: "uv.lock", old: "sdist = { " + file + " }", new: "sdist = \"x\"", reason: "uv.lock: unreadable sdist"},
		{what: "uv wheel not a table", typ: "uv", sound: uv, file: "uv.lock", old: "wheels = [{ " + file + " }]", new: "wheels = [\"x\"]", reason: "uv.lock: unreadable wheel"},
		{what: "uv registry package without a file", typ: "uv", sound: uv, file: "uv.lock", old: "sdist = { " + file + " }\nwheels = [{ " + file + " }]\n", new: "", reason: "uv.lock: x without a file"},
		{what: "uv git source without a commit (crash)", typ: "uv", sound: uvGit, file: "uv.lock", old: "#" + forty, new: "", reason: "uv.lock: git without commit"},

		{what: "yarn 1 integrity as a block", typ: "yarn", sound: yarn1, sub: "proj", file: "proj/yarn.lock", old: "integrity " + sri, new: "integrity:\n    a b", reason: "yarn.lock: unreadable integrity"},
		{what: "workspaces not a list", typ: "yarn", sound: yarn1, sub: "proj", file: "proj/package.json", old: `["in"]`, new: `"in"`, reason: "unexpected workspace: 'in'"},
		{what: "workspace outside the project", typ: "yarn", sound: yarn1, sub: "proj", file: "proj/package.json", old: `["in"]`, new: `["../out"]`, reason: "unexpected workspace: '../out'"},
		{what: "package.json dependency not a string", typ: "yarn", sound: berry, file: "package.json", old: `"^1.0.0"`, new: "1", reason: "yarn.lock does not match package.json: . x"},
	}
}

func TestLockfileFlaws(t *testing.T) {
	for _, f := range lockfileFlaws() {
		sub := f.sub
		if sub == "" {
			sub = "."
		}
		if l, err := Readers[f.typ](project(t, f.sound), sub, f.opts); err != nil || len(l.Entries) == 0 {
			t.Errorf("%s: sound project refused or empty: %d entries, %v", f.what, len(l.Entries), err)
		}
		if _, err := Readers[f.typ](project(t, f.broken(t)), sub, f.opts); err == nil || !strings.Contains(err.Error(), f.reason) {
			t.Errorf("%s: %q expected, got %v", f.what, f.reason, err)
		}
	}
}

// TestSideReaderFlaws: the readers that are not lockfile readers (list of packages, facade names, pnpm information) and the workspaces option.
func TestSideReaderFlaws(t *testing.T) {
	for _, c := range []struct{ what, sound, flaw, reason string }{
		{"list of packages not a list", `[{"type": "npm"}]`, `{}`, "packages: list expected"},
		{"package of an unknown type", `[{"type": "npm"}]`, `[{"type": "nmp"}]`, "unknown package type: 'nmp'"},
	} {
		if l, err := ReadPackages(c.sound); err != nil || len(l) != 1 {
			t.Errorf("%s: sound list refused: %v", c.what, err)
		}
		if _, err := ReadPackages(c.flaw); err == nil || !strings.Contains(err.Error(), c.reason) {
			t.Errorf("%s: %q expected, got %v", c.what, c.reason, err)
		}
	}

	names := func(filename string) error {
		_, err := GenericNames(project(t, map[string]string{"artifacts.lock.yaml": "metadata:\n  version: '1.0'\nartifacts:\n  - type: maven\n    filename: " + filename +
			"\n    checksum: sha256:" + sixtyFour + "\n    attributes:\n      repository_url: https://h.example/m\n      group_id: g\n      artifact_id: a\n      version: '1'\n"}), ".", Options{})
		return err
	}
	if err := names("a.jar"); err != nil {
		t.Errorf("maven artifact with a file name refused: %v", err)
	}
	if err := names("[a.jar]"); err == nil || !strings.Contains(err.Error(), "unexpected file name") {
		t.Errorf("file name not a string: %v", err)
	}

	for _, c := range []struct{ what, old, new, reason string }{
		{"lockfile version 6", "'9.0'", "'6.0'", "pnpm-lock.yaml of unexpected version"},
		{"empty integrity", sri, "''", "pnpm-lock.yaml: unreadable integrity"},
		{"directory package without a directory", "integrity: " + sri, "type: directory", "pnpm-lock.yaml: unreadable directory"},
		{"os not a list", "os: [linux]", "os: {a: b}", "pnpm-lock.yaml: unreadable os"},
		{"os with two names in one", "os: [linux]", "os: ['linux, win32']", "pnpm-lock.yaml: unreadable os"},
	} {
		if r, err := PnpmInfo(project(t, pnpmFixture()), "."); err != nil || len(r.Integrity) != 1 || len(r.OS) != 1 {
			t.Fatalf("sound pnpm-lock.yaml: %+v, %v", r, err)
		}
		if _, err := PnpmInfo(project(t, flaw{what: c.what, sound: pnpmFixture(), file: "pnpm-lock.yaml", old: c.old, new: c.new}.broken(t)), "."); err == nil || !strings.Contains(err.Error(), c.reason) {
			t.Errorf("pnpm information, %s: %q expected, got %v", c.what, c.reason, err)
		}
	}

	var berry flaw
	for _, f := range lockfileFlaws() {
		if f.what == "package.json dependency not a string" {
			berry = f
		}
	}
	for w, ok := range map[string]bool{"p": true, "q": false} {
		_, err := Readers["yarn"](project(t, berry.sound), ".", Options{AWorkspaces: true, Workspaces: []string{w}})
		if ok && err != nil || !ok && (err == nil || !strings.Contains(err.Error(), "unknown workspace: ['q']")) {
			t.Errorf("workspace option %s: %v", w, err)
		}
	}
}
