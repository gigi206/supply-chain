package hermeto

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"
	"unicode"

	"closure/internal/format/jsonstrict"
	"closure/internal/value"
)

// Version is printed by --version.
const Version = "closure (hermeto-compatible command line; contract of Hermeto 0.64.0)"

var levels = map[string]bool{"trace": true, "debug": true, "info": true, "warning": true, "warn": true, "error": true,
	"critical": true, "fatal": true, "panic": true}

// logFunc writes one log line: level, then a format and its arguments.
type logFunc func(level, format string, a ...any)

type globals struct {
	logLevel, mode, config string
}

func logger(level string) logFunc {
	return func(l string, format string, a ...any) {
		if l == "DEBUG" && level != "debug" && level != "trace" {
			return
		}
		fmt.Fprintf(os.Stderr, "%s %s %s\n", time.Now().UTC().Format("2006-01-02 15:04:05"), l, fmt.Sprintf(format, a...))
	}
}

// Main runs the command line; args do not include the program name. It returns the exit code.
func Main(args []string) int {
	g := globals{logLevel: "info", mode: "strict"}
	i := 0
	for ; i < len(args); i++ {
		a := args[i]
		name, val, hasVal := strings.Cut(a, "=")
		need := func() (string, bool) {
			if hasVal {
				return val, true
			}
			if i+1 < len(args) {
				i++
				return args[i], true
			}
			return "", false
		}
		switch name {
		case "--version":
			fmt.Println(Version)
			return 0
		case "--log-level":
			v, ok := need()
			if !ok || !levels[strings.ToLower(v)] {
				return usage("--log-level: expected one of DEBUG, INFO, WARNING, ERROR, CRITICAL")
			}
			g.logLevel = strings.ToLower(v)
		case "--mode":
			v, ok := need()
			if !ok || (v != "strict" && v != "permissive") {
				return usage("--mode: strict or permissive")
			}
			g.mode = v
		case "--config-file":
			v, ok := need()
			if !ok {
				return usage("--config-file: path expected")
			}
			g.config = v
		case "--color", "--no-color":
		default:
			if strings.HasPrefix(a, "-") {
				return usage("unknown option " + a)
			}
			goto command
		}
	}
command:
	if i >= len(args) {
		return usage("command expected: fetch-deps, generate-env or inject-files")
	}
	log := logger(g.logLevel)
	var err error
	switch args[i] {
	case "fetch-deps":
		err = cmdFetchDeps(args[i+1:], g, log)
	case "generate-env":
		err = cmdGenerateEnv(args[i+1:], log)
	case "inject-files":
		err = cmdInjectFiles(args[i+1:], log)
	default:
		return usage("unknown command " + args[i])
	}
	if err != nil {
		var e *exitError
		if errors.As(err, &e) {
			log("ERROR", "%s", e.msg)
			fmt.Fprintln(os.Stderr, "Error:", e.msg)
			return e.code
		}
		log("ERROR", "%v", err)
		return codeBase
	}
	return 0
}

func usage(msg string) int {
	fmt.Fprintln(os.Stderr, "Error:", msg)
	fmt.Fprintln(os.Stderr, `usage: hermeto [--log-level L] [--mode strict|permissive] [--config-file F] fetch-deps PKG [--source DIR] [--output DIR] [--sbom-output-type cyclonedx|spdx]
       hermeto generate-env FROM_OUTPUT_DIR [--for-output-dir DIR] [-o FILE] [-f json|env]
       hermeto inject-files FROM_OUTPUT_DIR [--for-output-dir DIR]`)
	return codeUsage
}

// options reads the subcommand options: names maps each option to its key; flags lists the options without value.
func options(args []string, names map[string]string, flags map[string]bool) (map[string]string, []string, error) {
	r := map[string]string{}
	var rest []string
	for i := 0; i < len(args); i++ {
		a := args[i]
		name, val, hasVal := strings.Cut(a, "=")
		if flags[name] {
			r[name] = "true"
			continue
		}
		k, ok := names[name]
		if !ok {
			if strings.HasPrefix(a, "-") && a != "-" {
				return nil, nil, fail(codeUsage, "unknown option %s", a)
			}
			rest = append(rest, a)
			continue
		}
		if !hasVal {
			if i+1 >= len(args) {
				return nil, nil, fail(codeUsage, "%s: value expected", a)
			}
			i++
			val = args[i]
		}
		r[k] = val
	}
	return r, rest, nil
}

func absolute(p string) (string, error) {
	a, err := filepath.Abs(p)
	if err != nil {
		return "", fail(codeUsage, "%v", err)
	}
	return filepath.Clean(a), nil
}

func cmdFetchDeps(args []string, g globals, log logFunc) error {
	o, rest, err := options(args, map[string]string{"--source": "source", "--output": "output", "--sbom-output-type": "sbom"},
		map[string]bool{"--cgo-disable": true, "--dev-package-managers": true, "--force-gomod-tidy": true, "--gomod-vendor": true,
			"--gomod-vendor-check": true})
	if err != nil {
		return err
	}
	if len(rest) != 1 {
		return fail(codeUsage, "fetch-deps: one PKG argument expected")
	}
	if g.mode == "permissive" {
		log("WARNING", "--mode permissive is treated as strict: every file is checked and any refusal fails the run")
	}
	source, err := absolute(valueOr(o["source"], "."))
	if err != nil {
		return err
	}
	if fi, err := os.Stat(source); err != nil || !fi.IsDir() {
		return fail(codeUsage, "--source: %s is not a directory", source)
	}
	output, err := absolute(valueOr(o["output"], "./hermeto-output"))
	if err != nil {
		return err
	}
	sbomType := valueOr(o["sbom"], "cyclonedx")
	if sbomType != "cyclonedx" && sbomType != "spdx" {
		return fail(codeUsage, "--sbom-output-type: cyclonedx or spdx")
	}
	env, ignored, err := environProxies()
	if err != nil {
		return err
	}
	for _, k := range ignored {
		log("WARNING", "%s: unknown package manager, ignored (as Hermeto)", k)
	}
	cfg, err := readConfig(g.config)
	if err != nil {
		return err
	}
	cfg.Proxies = mergeProxies(cfg.Proxies, env)
	logins, secrets, err := environCredentials()
	if err != nil {
		return err
	}
	cfg.Logins, cfg.Secrets = mergeProxies(cfg.Logins, logins), mergeProxies(cfg.Secrets, secrets) // the variable wins
	req, err := ParseInput(rest[0], source)
	if err != nil {
		return err
	}
	return FetchDeps(req, source, output, sbomType, cfg, log)
}

func valueOr(s, d string) string {
	if s == "" {
		return d
	}
	return s
}

// target returns the output directory read and the directory it will be mounted at (--for-output-dir).
func target(args []string, extra map[string]string) (string, string, map[string]string, error) {
	names := map[string]string{"--for-output-dir": "for"}
	for k, v := range extra {
		names[k] = v
	}
	o, rest, err := options(args, names, nil)
	if err != nil {
		return "", "", nil, err
	}
	if len(rest) != 1 {
		return "", "", nil, fail(codeUsage, "FROM_OUTPUT_DIR expected")
	}
	from, err := absolute(rest[0])
	if err != nil {
		return "", "", nil, err
	}
	if fi, err := os.Stat(from); err != nil || !fi.IsDir() {
		return "", "", nil, fail(codeUsage, "%s is not a directory", from)
	}
	to, err := absolute(valueOr(o["for"], from))
	if err != nil {
		return "", "", nil, err
	}
	if !safePath.MatchString(to) {
		return "", "", nil, fail(codeUnsupported, "--for-output-dir %s: only [A-Za-z0-9._/-] are supported", to)
	}
	return from, to, o, nil
}

func cmdGenerateEnv(args []string, log logFunc) error {
	from, to, o, err := target(args, map[string]string{"--output": "output", "-o": "output", "--format": "format", "-f": "format"})
	if err != nil {
		return err
	}
	format := o["format"]
	switch {
	case format == "json" || format == "env":
	case format != "":
		return fail(codeUsage, "--format: json or env")
	case o["output"] == "":
		format = "json"
	default:
		switch filepath.Ext(o["output"]) {
		case ".json":
			format = "json"
		case ".env", ".sh":
			format = "env"
		default:
			return fail(codeUnsupported, "Cannot determine envfile format, unsupported suffix: %s", filepath.Ext(o["output"]))
		}
	}
	c, err := readBuildConfig(from)
	if err != nil {
		return err
	}
	vs := append([][2]string(nil), c.Variables...)
	sort.Slice(vs, func(i, j int) bool { return vs[i][0] < vs[j][0] })
	var text string
	if format == "json" {
		l := []any{}
		for _, v := range vs {
			l = append(l, value.Of("name", v[0], "value", strings.ReplaceAll(v[1], Placeholder, to)))
		}
		text = string(asciiJSON(jsonstrict.Marshal(l, jsonstrict.Options{}))) + "\n"
	} else {
		var lines []string
		for _, v := range vs {
			lines = append(lines, "export "+shellQuote(v[0])+"="+shellQuote(strings.ReplaceAll(v[1], Placeholder, to)))
		}
		text = strings.Join(lines, "\n") + "\n"
	}
	if o["output"] == "" {
		fmt.Print(text)
		return nil
	}
	if err := os.WriteFile(o["output"], []byte(text), 0o644); err != nil {
		return err
	}
	log("INFO", "%d variables written to %s", len(vs), o["output"])
	return nil
}

var shellSafe = regexp.MustCompile(`^[A-Za-z0-9_@%+=:,./-]+$`)

// shellQuote is Python's shlex.quote.
func shellQuote(s string) string {
	if s == "" {
		return "''"
	}
	if shellSafe.MatchString(s) {
		return s
	}
	return "'" + strings.ReplaceAll(s, "'", `'"'"'`) + "'"
}

// asciiJSON escapes non-ASCII characters as \uXXXX, like json.dumps's default ensure_ascii.
func asciiJSON(b []byte) []byte {
	var out strings.Builder
	for _, r := range string(b) {
		switch {
		case r < 0x80:
			out.WriteRune(r)
		case r > 0xFFFF:
			r -= 0x10000
			fmt.Fprintf(&out, `\u%04x\u%04x`, 0xD800+(r>>10), 0xDC00+(r&0x3FF))
		default:
			fmt.Fprintf(&out, `\u%04x`, r)
		}
	}
	return []byte(out.String())
}

func cmdInjectFiles(args []string, log logFunc) error {
	from, to, _, err := target(args, nil)
	if err != nil {
		return err
	}
	c, err := readBuildConfig(from)
	if err != nil {
		return err
	}
	for _, f := range c.Files {
		if _, err := os.Stat(f[0]); err == nil {
			log("INFO", "Overwriting %s", f[0])
		} else {
			log("INFO", "Creating %s", f[0])
			if err := os.MkdirAll(filepath.Dir(f[0]), 0o755); err != nil {
				return err
			}
		}
		if err := os.WriteFile(f[0], []byte(strings.ReplaceAll(f[1], Placeholder, to)), 0o644); err != nil {
			return err
		}
	}
	return repoFiles(from, to, c.DNF, log)
}

// repoFiles writes deps/rpm/<arch>/repos.d/hermeto.repo (Hermeto's name, read by Konflux's build step): one section per
// repository directory, the user's options.dnf keys first, then baseurl, the name of repositories without an id
// (hermeto-*), and gpgcheck = 1 unless the user set it. baseurl and that name are always closure's: a key of the user keeps its
// place, not its value, as with Hermeto.
func repoFiles(from, to string, dnf *value.Object, log logFunc) error {
	base := filepath.Join(from, "deps", "rpm")
	arches, err := os.ReadDir(base)
	if os.IsNotExist(err) {
		return nil
	}
	if err != nil {
		return err
	}
	for _, a := range arches {
		if !a.IsDir() {
			continue
		}
		repos, err := os.ReadDir(filepath.Join(base, a.Name()))
		if err != nil {
			return err
		}
		var b strings.Builder
		for _, r := range repos {
			if !r.IsDir() || r.Name() == "repos.d" {
				continue
			}
			b.WriteString("[" + r.Name() + "]\n")
			own := map[string]string{"baseurl": "file://" + filepath.Join(to, "deps", "rpm", a.Name(), r.Name())}
			if strings.HasPrefix(r.Name(), "hermeto-") {
				own["name"] = "Packages unaffiliated with an official repository"
			}
			user := map[string]bool{}
			if dnf != nil {
				if o, ok := dnf.Get(r.Name()).(*value.Object); ok {
					for _, k := range o.Keys() {
						lk := strings.ToLower(k)
						user[lk] = true
						v, ok := own[lk]
						if !ok {
							v = pyStr(o.Get(k))
						}
						b.WriteString(lk + " = " + v + "\n")
					}
				}
			}
			for _, k := range []string{"baseurl", "name"} {
				if v, ok := own[k]; ok && !user[k] {
					b.WriteString(k + " = " + v + "\n")
				}
			}
			if !user["gpgcheck"] {
				b.WriteString("gpgcheck = 1\n")
			}
			b.WriteString("\n")
		}
		d := filepath.Join(base, a.Name(), "repos.d")
		if err := os.MkdirAll(d, 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(filepath.Join(d, "hermeto.repo"), []byte(b.String()), 0o644); err != nil {
			return err
		}
		log("INFO", "Creating %s", filepath.Join(d, "hermeto.repo"))
	}
	return nil
}

var reDNFKey = regexp.MustCompile(`^[A-Za-z0-9_][A-Za-z0-9_.-]*$`)

// checkDNF checks options.dnf before it goes to a repository file: objects of plain keys and one-line values. Stricter than Hermeto,
// which continues a value on the next line, expands "%(key)s" and writes any key; mirrorlist and metalink, which it writes, would
// have dnf take its packages elsewhere than in the closure.
func checkDNF(d *value.Object) error {
	for _, repo := range d.Keys() {
		o, ok := d.Get(repo).(*value.Object)
		if !ok {
			return fmt.Errorf("options.dnf.%s must be an object", repo)
		}
		seen := map[string]bool{}
		for _, k := range o.Keys() {
			lk := strings.ToLower(k)
			switch {
			case !reDNFKey.MatchString(k):
				return fmt.Errorf("options.dnf.%s: unexpected key %q", repo, k)
			case seen[lk]:
				return fmt.Errorf("options.dnf.%s: key %s twice", repo, lk)
			case lk == "mirrorlist" || lk == "metalink":
				return fmt.Errorf("options.dnf.%s: %s would replace the closure", repo, lk)
			}
			seen[lk] = true
			switch v := o.Get(k).(type) {
			case bool, value.Number:
				continue
			case string:
				if !strings.Contains(v, "%") && strings.IndexFunc(v, unicode.IsControl) < 0 {
					continue
				}
			}
			return fmt.Errorf("options.dnf.%s.%s: unexpected value (one line of text without %%, a number or a boolean)", repo, k)
		}
	}
	return nil
}

// pyStr writes a value as Python's str() does for the types checkDNF admits (ConfigParser stores str(value)).
func pyStr(v any) string {
	switch x := v.(type) {
	case bool:
		if x {
			return "True"
		}
		return "False"
	case value.Number:
		return x.Text
	}
	s, _ := v.(string)
	return s
}
