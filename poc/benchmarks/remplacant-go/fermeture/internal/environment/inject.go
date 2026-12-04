package environment

import (
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"closure/internal/common"
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// Injection is what was rewritten.
type Injection struct {
	File     string
	Replaced int
}

// Inject rewrites the lockfiles to the closure's archives, checked beforehand. npm (package-lock.json,
// npm-shrinkwrap.json): like Hermeto 0.64.0 (javascript/npm/resolver.py, l. 208-209), each "resolved" of an archive
// of the closure becomes "file://<path>", integrity unchanged (npm checks it on the local file); unlike
// Hermeto, the package.json files of the workspaces are not rewritten. yarn 1 (yarn.lock): same
// rewrite, a choice of the tool (Hermeto serves yarn 1 through an offline mirror: yarn_classic/main.py, l. 92). The lockfiles are rewritten in place;
// the original is kept alongside (".avant-fermeture").
func Inject(output, src string, packages []lockfiles.Package) ([]Injection, error) {
	output, err := filepath.Abs(output)
	if err != nil {
		return nil, err
	}
	fs, err := ReadClosure(output)
	if err != nil {
		return nil, err
	}
	locals := map[string]string{} // adresse -> file:// address -> file://path
	for _, f := range fs {
		if !strings.HasPrefix(f.Path, "npm/") && !strings.HasPrefix(f.Path, "npm-url/") {
			continue
		}
		if _, err := recheck(output, f); err != nil {
			return nil, err
		}
		locals[f.URL] = "file://" + common.Quote(filepath.Join(output, "deps", filepath.FromSlash(f.Path)), "/")
	}
	var r []Injection
	for _, p := range packages {
		if p.Type != "npm" && p.Type != "yarn" {
			continue
		}
		base, err := common.Within(src, p.Path)
		if err != nil {
			return nil, err
		}
		switch p.Type {
		case "npm":
			f := filepath.Join(base, "npm-shrinkwrap.json")
			if !common.IsRegularFile(f) {
				f = filepath.Join(base, "package-lock.json")
			}
			n, err := injectPackageLock(f, locals)
			if err != nil {
				return nil, err
			}
			r = append(r, Injection{f, n})
		case "yarn":
			f := filepath.Join(base, "yarn.lock")
			t, err := common.Text(f)
			if err != nil {
				return nil, err
			}
			if strings.Contains(t, "\n__metadata:") || strings.HasPrefix(t, "__metadata:") {
				return nil, common.Refuse("yarn 2+ : injection non couverte (yarn vérifie le zip qu'il fabrique)")
			}
			n, err := injectYarn1(f, t, locals)
			if err != nil {
				return nil, err
			}
			r = append(r, Injection{f, n})
		}
	}
	return r, nil
}

func retain(f string, b []byte) error {
	a := f + ".avant-fermeture"
	if _, err := os.Stat(a); err == nil {
		return common.Refuse("%s existe déjà : verrou déjà réécrit ?", filepath.Base(a))
	}
	return os.WriteFile(a, b, 0o644)
}

func injectPackageLock(f string, locals map[string]string) (int, error) {
	b, err := os.ReadFile(f)
	if err != nil {
		return 0, common.Refuse("%s : %v", filepath.Base(f), err)
	}
	v, err := common.ReadJSON(string(b))
	if err != nil {
		return 0, err
	}
	n := 0
	var walk func(x any)
	walk = func(x any) {
		switch y := x.(type) {
		case *value.Object:
			for _, k := range y.Keys() {
				if s, ok := y.Get(k).(string); ok && k == "resolved" {
					if l, ok := locals[strings.SplitN(s, "#", 2)[0]]; ok {
						y.Set(k, l)
						n++
					}
					continue
				}
				walk(y.Get(k))
			}
		case []any:
			for _, z := range y {
				walk(z)
			}
		}
	}
	walk(v)
	if n == 0 {
		return 0, nil
	}
	if err := retain(f, b); err != nil {
		return 0, err
	}
	return n, os.WriteFile(f, append(jsonstrict.Marshal(v, jsonstrict.Options{Indent: 2}), '\n'), 0o644)
}

var reResolvedYarn1 = regexp.MustCompile(`(?m)^(  resolved )"([^"#]+)(#[^"]*)?"$`)

func injectYarn1(f, t string, locals map[string]string) (int, error) {
	n := 0
	fresh := reResolvedYarn1.ReplaceAllStringFunc(t, func(m string) string {
		s := reResolvedYarn1.FindStringSubmatch(m)
		if l, ok := locals[s[2]]; ok {
			n++
			return s[1] + `"` + l + s[3] + `"`
		}
		return m
	})
	if n == 0 {
		return 0, nil
	}
	if err := retain(f, []byte(t)); err != nil {
		return 0, err
	}
	return n, os.WriteFile(f, []byte(fresh), 0o644)
}
