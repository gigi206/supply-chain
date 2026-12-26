// Package hermeto is closure's Hermeto-compatible front-end: the command line Konflux's prefetch-dependencies task runs
// (konflux-build-cli 5cc0980d calls "hermeto --version", "fetch-deps", "generate-env" and "inject-files"), on top of the
// tool's own fetch, env and inject, which it does not change. Contract read from Hermeto 0.64.0 (hermeto/interface/cli.py,
// core/models/input.py, core/models/output.py, core/extras/envfile.py, package_managers/rpm/main.py): see
// ../../../cadrage-konflux.md.
package hermeto

import (
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"closure/internal/closure"
	"closure/internal/common"
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// exitError is a refusal with Hermeto's exit code (hermeto/core/errors.py).
type exitError struct {
	code int
	msg  string
}

func (e *exitError) Error() string { return e.msg }

const (
	codeBase        = 1
	codeUsage       = 2
	codeInvalid     = 4
	codeRejected    = 5
	codeUnsupported = 8
)

func fail(code int, format string, a ...any) *exitError {
	return &exitError{code, strings.TrimSpace(common.Refuse(format, a...).Reason)}
}

// Request is a decoded fetch-deps input.
type Request struct {
	Packages []lockfiles.Package
	Types    map[string]bool
	Wheels   bool
	DNF      *value.Object // options.dnf of the rpm package, written into hermeto.repo by inject-files
	Summary  bool          // include_summary_in_sbom: hermeto:rpm_summary on rpm components (set by konflux-build-cli)
}

// allowed lists, per Hermeto type, the keys its input model accepts besides "type" and "path" (extra="forbid").
var allowed = map[string][]string{
	"bundler": {"allow_binary", "binary"}, "cargo": nil, "generic": {"lockfile"}, "gomod": nil, "npm": nil,
	"pip": {"requirements_files", "requirements_build_files", "allow_binary", "binary"}, "pnpm": nil,
	"rpm": {"include_summary_in_sbom", "options", "binary"}, "yarn": {"workspaces"}, "x-maven": nil, "x-uv": nil,
}

// types maps a Hermeto type to the tool's.
var types = map[string]string{"x-maven": "maven", "x-uv": "uv"}

var flags = map[string]bool{"cgo-disable": true, "dev-package-managers": true, "force-gomod-tidy": true, "gomod-vendor": true,
	"gomod-vendor-check": true}

// ParseInput decodes PKG as Hermeto does (cli.py, l. 344-397): a path to a file is read first; text starting with "{" or
// "[" is JSON (an object with "packages", another object, or a list); anything else is a bare type.
func ParseInput(pkg, source string) (*Request, error) {
	t := pkg
	if common.IsRegularFile(pkg) {
		b, err := os.ReadFile(pkg)
		if err != nil {
			return nil, fail(codeInvalid, "%v", err)
		}
		t = string(b)
	}
	var top *value.Object
	if s := strings.TrimLeft(t, " \t\r\n"); strings.HasPrefix(s, "{") || strings.HasPrefix(s, "[") {
		v, err := jsonstrict.Unmarshal([]byte(t))
		if err != nil {
			return nil, fail(codeUsage, "input is not valid JSON: %v", err)
		}
		switch x := v.(type) {
		case *value.Object:
			if x.A("packages") {
				top = x
			} else {
				top = value.Of("packages", []any{x})
			}
		case []any:
			top = value.Of("packages", x)
		default:
			return nil, fail(codeInvalid, "input: object or list expected")
		}
	} else {
		top = value.Of("packages", []any{value.Of("type", t)})
	}
	for _, k := range top.Keys() {
		if k != "packages" && k != "flags" {
			return nil, fail(codeInvalid, "input: unexpected key %s", k)
		}
	}
	if fl, ok := top.Lookup("flags"); ok {
		l, ok := fl.([]any)
		if !ok {
			return nil, fail(codeInvalid, "input: flags must be a list")
		}
		for _, f := range l {
			s, ok := f.(string)
			if !ok || !flags[strings.TrimSpace(s)] {
				return nil, fail(codeInvalid, "input: unknown flag %v", f)
			}
		}
	}
	l, ok := top.Get("packages").([]any)
	if !ok || len(l) == 0 {
		return nil, fail(codeInvalid, "input: at least one package is required")
	}
	r := &Request{Types: map[string]bool{}}
	pipAsks := map[bool]bool{} // what the pip packages of the request ask: wheels (true), none (false)
	seen := map[string]string{}
	var out []any
	for _, x := range l {
		o, ok := x.(*value.Object)
		if !ok {
			return nil, fail(codeInvalid, "input: package must be an object")
		}
		typ, _ := o.Get("type").(string)
		keys, ok := allowed[typ]
		if !ok {
			return nil, fail(codeInvalid, "input: requested backend type %q is not one of bundler, cargo, generic, gomod, npm, pip, pnpm, rpm, yarn, x-maven, x-uv", typ)
		}
		for _, k := range o.Keys() {
			if k != "type" && k != "path" && !common.A(keys, k) {
				return nil, fail(codeInvalid, "input: %s: unexpected key %s", typ, k)
			}
		}
		path := "."
		if p, ok := o.Lookup("path"); ok {
			s, ok := p.(string)
			if !ok || filepath.IsAbs(s) || common.A(strings.Split(filepath.ToSlash(s), "/"), "..") {
				return nil, fail(codeInvalid, "input: %s: path must be relative, without \"..\"", typ)
			}
			path = s
		}
		if _, err := common.Within(source, path); err != nil || !common.IsDirectory(filepath.Join(source, path)) {
			return nil, fail(codeInvalid, "input: %s: path %s is not a directory of the sources", typ, path)
		}
		key := typ + "\x00" + filepath.Clean(path)
		// compared as Hermeto's models are: path normalised, absent keys at their default
		norm := value.NewObject()
		for _, k := range o.Keys() {
			norm.Add(k, o.Get(k))
		}
		norm.Set("path", filepath.Clean(path))
		self := string(jsonstrict.Marshal(norm, jsonstrict.Options{SortKeys: true}))
		if prev, ok := seen[key]; ok {
			if prev != self {
				return nil, fail(codeInvalid, "input: %s at %s given twice with different options", typ, path)
			}
			continue
		}
		seen[key] = self
		p := value.Of("type", typ, "path", path)
		if t, ok := types[typ]; ok {
			p.Set("type", t)
		}
		switch typ {
		case "x-uv":
			// the tool's env writes no uv settings (Hermeto: UV_OFFLINE, UV_FIND_LINKS, UV_FROZEN, uv.lock rewritten): refused
			// rather than a closure uv could not use (uv measured, cadrage-uv-binaire.md: it keeps no file of the lockfile)
			return nil, fail(codeUnsupported, "x-uv: not served by closure (no uv settings written)")
		case "pnpm":
			// fetched by the real pnpm into its store and served by env on that store (cadrage-pnpm-binaire.md, chapter pnpm);
			// the façade keeps refusing the entries outside the registry (tarball, git, directory), as before the chapter
			// (code 8), although closure fetch admits the local ones inside the package (owner's decision D-P5)
			b, err := os.ReadFile(filepath.Join(source, path, "pnpm-lock.yaml"))
			if err == nil && rePnpmOutside.Match(b) {
				return nil, fail(codeUnsupported, "pnpm: entries outside the npm registry (tarball, git, directory) are not served by closure")
			}
		case "pip":
			for _, k := range []string{"requirements_files", "requirements_build_files"} {
				if v, ok := o.Lookup(k); ok {
					p.Add(k, v)
				}
			}
			// closure fetches every wheel of the lockfile or none, for the whole request (Request.Wheels): a filter it would not
			// apply is refused, and so is a request where only some pip packages ask for wheels (decision « Refuser »,
			// cadrage-pip-binaire.md)
			w, err := pipWheels(o)
			if err != nil {
				return nil, err
			}
			pipAsks[w] = true
			if pipAsks[true] && pipAsks[false] {
				return nil, fail(codeUnsupported, "pip: wheels requested for some pip packages only; closure fetches the wheels for the whole request")
			}
			r.Wheels = w
		case "bundler":
			allow, err := allowBinary(o, typ)
			if err != nil {
				return nil, err
			}
			if allow || (o.A("binary") && o.Get("binary") != nil) {
				return nil, fail(codeUnsupported, "bundler: binary gems are not served by closure")
			}
		case "yarn":
			if v, ok := o.Lookup("workspaces"); ok {
				// the names go to yarn as arguments ("workspaces focus <names>"): each must have the form of a package name and
				// not start with "-" or "." (chapter yarn 2+ workspaces); list and element types are checked by the reader
				if l, ok := v.([]any); ok {
					for _, x := range l {
						if s, ok := x.(string); ok && !reWorkspaceName.MatchString(s) {
							return nil, fail(codeInvalid, "input: yarn: workspace name %q not in the form of a package name", s)
						}
					}
				}
				p.Add("workspaces", v)
			}
		case "generic":
			// the "lockfile" key is followed as Hermeto does (chapter C6, cadrage-c6-c2.md): its form is checked here (code 4),
			// its place and the file by the reader before anything is fetched (code 5); null stands for the default
			if v, ok := o.Lookup("lockfile"); ok && v != nil {
				s, ok := v.(string)
				if !ok || s == "" {
					return nil, fail(codeInvalid, "input: generic: lockfile must be a non-empty relative path")
				}
				if err := lockfiles.CheckLockfileForm(s); err != nil {
					return nil, fail(codeInvalid, "input: generic: %v", err)
				}
				p.Add("lockfile", s)
			}
		case "rpm":
			switch o.Get("include_summary_in_sbom") {
			case true, "true", "True", "1":
				r.Summary = true
			case nil, false, "false", "False", "0":
			default:
				return nil, fail(codeInvalid, "input: rpm: include_summary_in_sbom must be a boolean")
			}
			if b, ok := o.Lookup("binary"); ok {
				bo, _ := b.(*value.Object)
				if bo == nil || bo.Len() != 1 || bo.Get("arch") != ":all:" {
					return nil, fail(codeUnsupported, "rpm: architecture filters are not supported")
				}
			}
			if v, ok := o.Lookup("options"); ok {
				opts, ok := v.(*value.Object)
				if !ok {
					return nil, fail(codeInvalid, "input: rpm: options must be an object")
				}
				for _, k := range opts.Keys() {
					switch k {
					case "dnf":
						d, ok := opts.Get(k).(*value.Object)
						if !ok {
							return nil, fail(codeInvalid, "input: rpm: options.dnf must be an object")
						}
						if err := checkDNF(d); err != nil {
							return nil, fail(codeInvalid, "input: rpm: %v", err)
						}
						r.DNF = d
					case "ssl":
						if opts.Get(k) != nil {
							return nil, fail(codeUnsupported, "rpm: options.ssl (client certificates) is not supported by closure")
						}
					default:
						return nil, fail(codeInvalid, "input: rpm: options: unexpected key %s", k)
					}
				}
			}
		}
		r.Types[typ] = true
		out = append(out, p)
	}
	ps, err := lockfiles.ReadPackages(string(jsonstrict.Marshal(out, jsonstrict.Options{})))
	if err != nil {
		return nil, fail(codeInvalid, "%v", err)
	}
	r.Packages = ps
	return r, nil
}

// laxBool reads a boolean as pydantic 2 does in lax mode, as measured on Hermeto 0.64.0's input model (PH6 and PH6b,
// cadrage-pip-binaire.md): a JSON boolean, the integer 1 or 0 (1.0 included), or a string whose lower case is one of
// true/1/yes/on/t/y or false/0/no/off/f/n, without trimming.
func laxBool(v any) (bool, bool) {
	switch x := v.(type) {
	case bool:
		return x, true
	case value.Number:
		if i, ok := x.Integer(); ok && (i == 0 || i == 1) {
			return i == 1, true
		}
	case string:
		switch strings.ToLower(x) {
		case "true", "1", "yes", "on", "t", "y":
			return true, true
		case "false", "0", "no", "off", "f", "n":
			return false, true
		}
	}
	return false, false
}

// allowBinary reads allow_binary (false when absent); a value Hermeto's validation refuses is refused (code 4).
func allowBinary(o *value.Object, typ string) (bool, error) {
	v, ok := o.Lookup("allow_binary")
	if !ok {
		return false, nil
	}
	b, ok := laxBool(v)
	if !ok {
		return false, fail(codeInvalid, "input: %s: allow_binary must be a boolean", typ)
	}
	return b, nil
}

// pipFilterKeys are the fields of Hermeto's PipBinaryFilters (models/input.py:195-209); any other key is refused there.
var pipFilterKeys = map[string]bool{"packages": true, "arch": true, "os": true, "py_version": true, "py_impl": true, "abi": true,
	"platform": true}

// pipWheels says whether a pip package asks for wheels. binary, when present and not null, wins over allow_binary (still
// checked), as in Hermeto. Its whole form is checked first, as Hermeto's validation does (code 4); then the filter must take
// every wheel: arch, os and py_impl given at :all:, abi and packages absent or at :all:, py_version and platform absent or
// null; any other filter is refused (code 8), since closure fetches every wheel of the lockfile or none. "At :all:": every
// non-empty item, after splitting at commas and trimming, is exactly :all: (a list mixing :all: with other values is not
// measured on Hermeto, and refused).
func pipWheels(o *value.Object) (bool, error) {
	allow, err := allowBinary(o, "pip")
	if err != nil {
		return false, err
	}
	bv, ok := o.Lookup("binary")
	if !ok || bv == nil {
		return allow, nil
	}
	b, ok := bv.(*value.Object)
	if !ok {
		return false, fail(codeInvalid, "input: pip: binary must be an object")
	}
	for _, k := range b.Keys() {
		if !pipFilterKeys[k] {
			return false, fail(codeInvalid, "input: pip: binary: unexpected key %s", k)
		}
	}
	items := map[string][]string{}
	for _, k := range []string{"packages", "arch", "os", "py_impl", "abi"} {
		v, ok := b.Lookup(k)
		if !ok {
			continue
		}
		var l []string
		if s, ok := v.(string); ok {
			for _, x := range strings.Split(s, ",") {
				if x = strings.TrimSpace(x); x != "" {
					l = append(l, x)
				}
			}
		}
		if len(l) == 0 {
			return false, fail(codeInvalid, "input: pip: binary: %s must be a string with a non-empty value", k)
		}
		items[k] = l
	}
	all := func(k string, required bool) bool {
		l, ok := items[k]
		if !ok {
			return !required
		}
		for _, x := range l {
			if x != ":all:" {
				return false
			}
		}
		return true
	}
	if !all("arch", true) || !all("os", true) || !all("py_impl", true) || !all("abi", false) || !all("packages", false) ||
		b.Get("py_version") != nil || b.Get("platform") != nil {
		return false, fail(codeUnsupported, "pip: binary filters other than :all: are not supported by closure: write "+
			"allow_binary: true, or binary with arch, os and py_impl at :all: (every wheel of the lockfile, within the "+
			"closure.wheels target when one is set)")
	}
	return true, nil
}

// supplements reads the supplement file of each package (closure-supplement.json next to its lockfile, decision of the
// owner of 04/12/2026): digests reviewed with the lockfile, in the same commit.
func supplements(source string, ps []lockfiles.Package) (map[string]common.Digests, []string, error) {
	r := map[string]common.Digests{}
	var used []string
	dirs := map[string]bool{}
	for _, p := range ps {
		dirs[filepath.Join(source, p.Path)] = true
	}
	var l []string
	for d := range dirs {
		l = append(l, d)
	}
	sort.Strings(l)
	for _, d := range l {
		f := filepath.Join(d, SupplementName)
		if !common.IsRegularFile(f) {
			continue
		}
		s, err := closure.ReadSupplement(f)
		if err != nil {
			return nil, nil, err
		}
		for k, v := range s {
			if old, ok := r[k]; ok && !sameDigests(old, v) {
				return nil, nil, fail(codeInvalid, "%s: %s given with different digests by two supplements", SupplementName, k)
			}
			r[k] = v
		}
		used = append(used, f)
	}
	return r, used, nil
}

// rePnpmOutside finds a pnpm-lock.yaml resolution that is not the registry's (integrity only).
// reWorkspaceName: a package name, scoped or not, that does not start with "-" or "." (option workspaces of yarn).
var reWorkspaceName = regexp.MustCompile(`^(?:@[A-Za-z0-9_~][A-Za-z0-9._~-]*/)?[A-Za-z0-9_~][A-Za-z0-9._~-]*$`)

var rePnpmOutside = regexp.MustCompile(`resolution: \{[^}\n]*\b(tarball|repo|directory):`)

// SupplementName is the fixed name of a package's supplement in the sources.
const SupplementName = "closure-supplement.json"

func sameDigests(a, b common.Digests) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}
