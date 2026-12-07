package hermeto

import (
	"errors"

	"closure/internal/closure"
	"closure/internal/value"
)

// yarn 2+ (Berry): since the chapter « yarn 2+ par le vrai registre » (cadrage-yarn-registre.md, 07/12/2026), the real yarn
// downloads in closure's core (internal/closure/yarn.go), for closure fetch and for this façade alike: same gates, same
// disposable copy, same controls of yarn's cache. The façade keeps the gates' exit codes, Hermeto's build settings and the
// registry proxy of the yarn type (fetch.go). The loopback registry of the chapter of 04/12 is gone.

// isBerry says whether the yarn.lock of the package is Yarn 2+ (it carries __metadata).
func isBerry(dir string) bool { return closure.IsBerry(dir) }

// gateErr maps a refusal of the yarn gates to the façade's exit codes.
func gateErr(err error) error {
	var g *closure.YarnGateError
	if errors.As(err, &g) {
		if g.Unsupported {
			return fail(codeUnsupported, "%s", g.Msg)
		}
		return fail(codeRejected, "%s", g.Msg)
	}
	return err
}

// yarnGates refuses, before any execution of yarn and before anything is fetched, what closure's gates refuse.
func yarnGates(dir string, focus bool) (*value.Object, string, error) {
	rc, v, err := closure.YarnGates(dir, focus)
	return rc, v, gateErr(err)
}

// yarnArgs is the yarn command of the prefetch (closure.YarnArgs).
func yarnArgs(workspaces []string) []string { return closure.YarnArgs(workspaces) }

// stripScripts removes the "scripts" key of every package.json of a copy (closure.StripScripts).
func stripScripts(src string) error { return gateErr(closure.StripScripts(src)) }

// yarnVariables are Hermeto's build settings for Yarn 2+ (yarn/main.py, l. 505-514): yarn copies the zips of the mirror
// (deps/yarn/cache) into the project's cache, checking each against yarn.lock.
func yarnVariables() [][2]string {
	return [][2]string{{"YARN_ENABLE_GLOBAL_CACHE", "false"}, {"YARN_ENABLE_IMMUTABLE_CACHE", "false"},
		{"YARN_ENABLE_MIRROR", "true"}, {"YARN_GLOBAL_FOLDER", Placeholder + "/deps/yarn"}}
}
