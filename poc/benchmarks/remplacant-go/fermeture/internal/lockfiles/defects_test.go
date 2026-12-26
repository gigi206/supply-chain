package lockfiles

import (
	"strings"
	"testing"
)

// The seventeen defects (cadrage-dix-sept-defauts.md): a field of the wrong type is refused, no longer read as absent or empty.
func TestWrongTypesRefused(t *testing.T) {
	nuget := map[string]string{"packages.lock.json": `{"version": 1, "dependencies": {"net8.0": {"X": {"type": "Direct", "resolved": "1.0.0", "contentHash": "` + sri[7:] + `"}}}}`}
	maven := map[string]string{"lockfile.json": `{"lockFileVersion": 1, "pom": {"groupId": "g", "artifactId": "p", "version": "1"}, "dependencies": [], "mavenPlugins": [], "mavenExtensions": [], "boms": []}`}
	pipfile := map[string]string{"Pipfile.lock": `{"_meta": {"pipfile-spec": 6}, "default": {"x": {"version": "==1.0", "hashes": ["sha256:` + sixtyFour + `"]}}, "develop": {}}`}
	generic := map[string]string{"artifacts.lock.yaml": "metadata:\n  version: '2.0'\nartifacts:\n  - type: maven\n    checksum: sha256:" + sixtyFour +
		"\n    attributes:\n      repository_url: https://h.example/m\n      group_id: g\n      artifact_id: a\n      version: '1'\n      type: war\n      classifier: x\n"}
	const file = "url = \"https://files.pythonhosted.org/packages/x-1.0.tar.gz\", hash = \"sha256:" + sixtyFour + "\""
	uv := map[string]string{"uv.lock": "version = 1\n\n[[package]]\nname = \"x\"\nversion = \"1.0\"\nsource = { registry = \"https://pypi.org/simple\" }\nsdist = { " + file + " }\nwheels = [{ " + file + " }]\n"}
	poetry := map[string]string{"poetry.lock": "[[package]]\nname = \"x\"\nversion = \"1.0\"\ngroups = [\"main\"]\nfiles = [{file = \"x-1.0.tar.gz\", hash = \"sha256:" + sixtyFour +
		"\"}]\n\n[metadata]\nlock-version = \"2.1\"\n"}
	berry := map[string]string{"package.json": `{"name": "p", "dependencies": {"x": "^1.0.0"}}`,
		"yarn.lock": "__metadata:\n  version: 8\n  cacheKey: 10c0\n\n\"x@npm:^1.0.0\":\n  version: 1.0.0\n  resolution: \"x@npm:1.0.0\"\n  dependencies: {}\n  checksum: 10c0/" + sixtyFour + sixtyFour +
			"\n  languageName: node\n  linkType: hard\n\n\"p@workspace:.\":\n  version: 0.0.0-use.local\n  resolution: \"p@workspace:.\"\n  dependencies:\n    x: \"npm:^1.0.0\"\n" +
			"  languageName: unknown\n  linkType: soft\n"}
	composer := map[string]string{"composer.lock": `{"packages": [{"name": "a/b", "version": "1.0", "source": {"type": "git", "url": "https://h.example/b.git", "reference": "` +
		forty + `"}}], "packages-dev": []}`}
	fs := []flaw{
		{what: "contentHash with line breaks", typ: "nuget", sound: nuget, file: "packages.lock.json", old: sri[7:], new: sri[7:] + `\n\n\n\n`, reason: "unreadable contentHash"},
		{what: "contentHash not a text", typ: "nuget", sound: nuget, file: "packages.lock.json", old: `"` + sri[7:] + `"`, new: "3", reason: "unreadable contentHash 3"},
		{what: "NuGet dependencies not an object", typ: "nuget", sound: nuget, file: "packages.lock.json", new: `{"version": 1, "dependencies": ["net8.0"]}`, reason: "packages.lock.json: unreadable dependencies"},
		{what: "Pipfile hashes in an object", typ: "pipfile", sound: pipfile, file: "Pipfile.lock", old: `["sha256:` + sixtyFour + `"]`, new: `{"sha256": "` + sixtyFour + `"}`, reason: "Pipfile.lock: unreadable hashes"},
		{what: "generic maven type in a list", typ: "generic", sound: generic, file: "artifacts.lock.yaml", old: "type: war", new: "type: [war]", reason: "artifacts.lock.yaml: unreadable type"},
		{what: "generic maven classifier in a list", typ: "generic", sound: generic, file: "artifacts.lock.yaml", old: "classifier: x", new: "classifier: [x]", reason: "artifacts.lock.yaml: unreadable classifier"},
		{what: "uv wheels in an empty table", typ: "uv", sound: uv, file: "uv.lock", old: "wheels = [{ " + file + " }]", new: "wheels = {}", reason: "uv.lock: unreadable wheels"},
		{what: "uv address of a file not a text", typ: "uv", sound: uv, file: "uv.lock", old: "url = \"https://files.pythonhosted.org/packages/x-1.0.tar.gz\"", new: "url = 3", reason: "uv.lock: unreadable url 3"},
		{what: "poetry groups a number", typ: "poetry", sound: poetry, file: "poetry.lock", old: `groups = ["main"]`, new: "groups = 3", reason: "poetry.lock: unreadable groups 3"},
		{what: "yarn 2+ dependencies in a list", typ: "yarn", sound: berry, file: "yarn.lock", old: "dependencies: {}", new: "dependencies: [a]", reason: "yarn.lock: unreadable dependencies"},
		{what: "composer source address not a text", typ: "composer", sound: composer, file: "composer.lock", old: `"https://h.example/b.git"`, new: "3", reason: "composer.lock: a/b: unreadable url 3"},
	}
	for _, k := range []string{"dependencies", "mavenPlugins", "mavenExtensions", "boms"} {
		fs = append(fs, flaw{what: "maven " + k + " not a list", typ: "maven", sound: maven, file: "lockfile.json", old: `"` + k + `": []`, new: `"` + k + `": {"a": 1}`, reason: "lockfile.json: unreadable " + k})
	}
	for _, k := range []string{"url", "path", "editable", "virtual", "directory"} {
		fs = append(fs, flaw{what: "uv source " + k + " not a text", typ: "uv", sound: uv, file: "uv.lock", old: `registry = "https://pypi.org/simple"`, new: k + " = 3", reason: "uv.lock: unreadable " + k + " 3"})
	}
	for _, f := range fs {
		if l, err := Readers[f.typ](project(t, f.sound), ".", f.opts); err != nil || len(l.Entries) == 0 {
			t.Errorf("%s: sound project refused or empty: %d entries, %v", f.what, len(l.Entries), err)
		}
		if l, err := Readers[f.typ](project(t, f.broken(t)), ".", f.opts); err == nil || !strings.Contains(err.Error(), f.reason) {
			t.Errorf("%s: %q expected, got %v, entries %+v", f.what, f.reason, err, l.Entries)
		}
	}
}
