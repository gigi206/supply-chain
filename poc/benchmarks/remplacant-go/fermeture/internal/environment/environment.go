// Package environment prepares the offline build from a closure (part E), in the manner of
// Hermeto's generate-env and inject-files: environment variables, package manager configuration files,
// cargo vendor directory, meson package cache, CMake FetchContent declarations, served git repositories,
// npm and yarn 1 lockfiles rewritten to the closure's archives.
// Each closure file that is used is re-checked (sha256 from closure.json) before being served.
package environment

import (
	"os"
	"path/filepath"
	"sort"
	"strings"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/value"
)

// File is a file of the closure (closure.json).
type File struct {
	Path, URL, SHA256 string
}

// Environment is the prepared environment.
type Environment struct {
	Variables [][2]string // in writing order
	Written   []string    // files and directories written under the work directory
	Uncovered []string    // families present that the tool cannot serve yet
}

func (e *Environment) place(k, v string) { e.Variables = append(e.Variables, [2]string{k, v}) }

// ReadClosure reads closure.json: files written, with address and sha256.
func ReadClosure(output string) ([]File, error) {
	t, err := common.Text(filepath.Join(output, "closure.json"))
	if err != nil {
		return nil, err
	}
	v, err := common.ReadJSON(t)
	if err != nil {
		return nil, err
	}
	d, err := common.IsDict(v, "closure.json")
	if err != nil {
		return nil, err
	}
	l, _ := d.Get("files").([]any)
	var r []File
	for _, x := range l {
		o, ok := x.(*value.Object)
		if !ok {
			return nil, common.Refuse("closure.json: unreadable file")
		}
		c, _ := o.Get("path").(string)
		u, _ := o.Get("url").(string)
		s, _ := o.Get("sha256").(string)
		if _, err := closure.SafeRel(c); err != nil {
			return nil, err
		}
		r = append(r, File{c, u, s})
	}
	return r, nil
}

// recheck re-reads a closure file and refuses if it no longer matches its sha256.
func recheck(output string, f File) ([]byte, error) {
	b, err := os.ReadFile(filepath.Join(output, "deps", filepath.FromSlash(f.Path)))
	if err != nil {
		return nil, common.Refuse("%s: %v", f.Path, err)
	}
	if digest.SHA256(b) != f.SHA256 {
		return nil, common.Refuse("%s: sha256 differs from closure.json", f.Path)
	}
	return b, nil
}

// pnpmStore refuses anything under deps/pnpm that closure.json does not list (an index.db-wal added after the fetch would be
// applied by SQLite when pnpm opens index.db, whose own sha256 stays right), and anything but folders and regular files.
func pnpmStore(output string, fs []File) error {
	listed := map[string]bool{}
	for _, f := range fs {
		listed[f.Path] = true
	}
	deps := filepath.Join(output, "deps")
	return filepath.WalkDir(filepath.Join(deps, "pnpm"), func(p string, d os.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, _ := filepath.Rel(deps, p)
		rel = filepath.ToSlash(rel)
		switch {
		case d.IsDir():
			return nil
		case !d.Type().IsRegular():
			return common.Refuse("%s: neither a file nor a folder under deps/pnpm", rel)
		case !listed[rel]:
			return common.Refuse("%s: not listed in closure.json", rel)
		}
		return nil
	})
}

func families(fs []File) map[string]bool {
	r := map[string]bool{}
	for _, f := range fs {
		x, _, _ := strings.Cut(f.Path, "/")
		r[x] = true
	}
	return r
}

// Prepare writes the build environment into work (a new or empty directory) for the closure in output.
func Prepare(output, work string) (*Environment, error) {
	return PrepareExcept(output, work)
}

// PrepareExcept is Prepare without the families named in skip (the hermeto front-end writes the rpm repositories itself,
// with locations relative to each repository).
func PrepareExcept(output, work string, skip ...string) (*Environment, error) {
	output, err := filepath.Abs(output)
	if err != nil {
		return nil, err
	}
	if work, err = filepath.Abs(work); err != nil {
		return nil, err
	}
	if es, err := os.ReadDir(work); err == nil && len(es) > 0 {
		return nil, common.Refuse("work directory not empty")
	}
	if err := os.MkdirAll(work, 0o755); err != nil {
		return nil, err
	}
	fs, err := ReadClosure(output)
	if err != nil {
		return nil, err
	}
	for _, f := range fs {
		if _, err := recheck(output, f); err != nil {
			return nil, err
		}
	}
	famSet := families(fs)
	for _, x := range skip {
		delete(famSet, x)
	}
	e := &Environment{}
	deps := filepath.Join(output, "deps")
	if famSet["gomod"] {
		// platform rule: closure served as GOPROXY, read-only; fresh caches
		e.place("GOPROXY", "file://"+common.Quote(filepath.Join(deps, "gomod", "pkg", "mod", "cache", "download"), "/"))
		e.place("GOSUMDB", "off")
		e.place("GOFLAGS", "-mod=readonly")
		e.place("GOTOOLCHAIN", "local")
		e.place("GOMODCACHE", filepath.Join(work, "go", "mod"))
		e.place("GOCACHE", filepath.Join(work, "go", "cache"))
		e.place("GOPATH", filepath.Join(work, "go", "path"))
	}
	if famSet["npm"] || famSet["npm-url"] {
		e.place("npm_config_offline", "true")
		e.place("npm_config_audit", "false")
		e.place("npm_config_fund", "false")
		e.place("npm_config_cache", filepath.Join(work, "npm", "cache"))
		e.Uncovered = append(e.Uncovered, "npm: the lockfiles must be rewritten by \"closure inject\" (package-lock and yarn 1)")
	}
	if famSet["npm"] {
		// a file: registry on deps/npm for pnpm (measured with pnpm 12.26.0 on 04/12/2026, verdicts-e-types.md), kept as it was
		// for the archives of deps/npm; the pnpm packages have their own store since the chapter pnpm (below); npm and yarn 1
		// ignore pnpm's settings
		e.place("pnpm_config_registry", "file://"+common.Quote(filepath.Join(deps, "npm"), "/")+"/")
		e.place("PNPM_CONFIG_TRUST_LOCKFILE", "true")
	}
	if famSet["pnpm"] {
		// pnpm's store (cadrage-pnpm-binaire.md, point 10 of the design): offline, frozen, the lockfile trusted, the switch of
		// version cut; every file under deps/pnpm was re-checked above, and a file closure.json does not list is refused
		if err := pnpmStore(output, fs); err != nil {
			return nil, err
		}
		e.place("pnpm_config_store_dir", filepath.Join(deps, filepath.FromSlash(closure.PnpmStore)))
		e.place("pnpm_config_offline", "true")
		e.place("PNPM_CONFIG_TRUST_LOCKFILE", "true")
		e.place("pnpm_config_frozen_store", "true")
		e.place("pnpm_config_manage_package_manager_versions", "false")
	}
	if famSet["pip"] {
		e.place("PIP_NO_INDEX", "1")
		e.place("PIP_FIND_LINKS", filepath.Join(deps, "pip"))
		e.place("PIP_DISABLE_PIP_VERSION_CHECK", "1")
	}
	if famSet["cargo"] {
		if err := cargoVendor(output, work, fs, e); err != nil {
			return nil, err
		}
	}
	if famSet["gem"] {
		e.place("BUNDLE_CACHE_PATH", filepath.Join(deps, "gem"))
		e.place("BUNDLE_FROZEN", "true")
		e.place("BUNDLE_DISABLE_SHARED_GEMS", "true")
	}
	if famSet["maven"] {
		if err := mavenSettings(output, work, e); err != nil {
			return nil, err
		}
	}
	if famSet["nuget"] {
		if err := nugetConfig(deps, work, e); err != nil {
			return nil, err
		}
	}
	if famSet["git"] {
		g, err := closure.Unpack(output, filepath.Join(work, "git"))
		if err != nil {
			return nil, err
		}
		e.place("GIT_CONFIG_GLOBAL", g)
		e.place("GIT_CONFIG_NOSYSTEM", "1")
		e.Written = append(e.Written, filepath.Join(work, "git"))
	}
	if famSet["deb"] {
		if err := aptSources(output, work, e); err != nil {
			return nil, err
		}
	}
	if famSet["rpm"] {
		if err := dnfRepos(output, work, fs, e); err != nil {
			return nil, err
		}
	}
	if famSet["yarn"] {
		// yarn 2+ (cadrage-yarn-registre.md): Hermeto's build settings (yarn/main.py, l. 505-514); yarn copies the zips of the
		// closure into the project's cache and checks each against yarn.lock
		e.place("YARN_ENABLE_GLOBAL_CACHE", "false")
		e.place("YARN_ENABLE_IMMUTABLE_CACHE", "false")
		e.place("YARN_ENABLE_MIRROR", "true")
		e.place("YARN_GLOBAL_FOLDER", filepath.Join(deps, "yarn"))
	}
	if famSet["meson"] {
		mesonCache(output, e)
	}
	if famSet["cmake"] {
		if err := cmakeDeclarations(output, work, fs, e); err != nil {
			return nil, err
		}
	}
	for _, x := range []string{"composer", "conan", "conan-sources", "files"} {
		if famSet[x] {
			e.Uncovered = append(e.Uncovered, x+": verified files under deps/"+x+", no package-manager settings written")
		}
	}
	sort.Strings(e.Uncovered)
	return e, nil
}
