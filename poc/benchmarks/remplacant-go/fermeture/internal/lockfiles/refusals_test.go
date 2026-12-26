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
