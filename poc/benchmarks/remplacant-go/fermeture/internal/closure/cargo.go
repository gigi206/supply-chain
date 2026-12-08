package closure

// cargo by the real cargo (cadrage-cargo-binaire.md, owner's decisions of 08/12/2026: D-C1 « cargo vendor », D-C2 « Clones de
// closure », D-C3 « Remettre la forme », « Vrai cargo + porte »): closure keeps its gates before cargo, runs `cargo vendor --locked
// --versioned-dirs --respect-source-config` alone on a disposable copy of the package, with a fresh CARGO_HOME, then reads the
// original .crate files cargo left in its cache, checks each against Cargo.lock and writes it where it always did
// (deps/cargo/<name>-<version>.crate). The vendor/ cargo writes is thrown away; closure env still unpacks the .crate at build time.

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/format/tomlstrict"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

var reCargoVersion = regexp.MustCompile(`^cargo [0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)? \(`)

// FindCargo returns the real cargo (CLOSURE_CARGO, otherwise the PATH) and its version. A path whose last link is not named
// "cargo" (rustup's or mise's shim) is refused before anything runs; then cargo --version is run with RUSTUP_TOOLCHAIN set to a
// toolchain that does not exist, empty RUSTUP_HOME and CARGO_HOME, from an empty directory under tmp (removed after): a rustup
// shim, linked or copied, fails without reaching the network (CB-S2), the real cargo answers. Nothing is taken from the
// caller's directory or environment.
func FindCargo(tmp string) (string, string, error) {
	p := os.Getenv("CLOSURE_CARGO")
	if p == "" {
		var err error
		if p, err = exec.LookPath("cargo"); err != nil {
			return "", "", common.Refuse("cargo: not found in PATH (or CLOSURE_CARGO)")
		}
	}
	a, err := filepath.Abs(p)
	if err != nil {
		return "", "", err
	}
	r, err := filepath.EvalSymlinks(a)
	if err != nil {
		return "", "", common.Refuse("cargo: %s: %v", a, err)
	}
	if filepath.Base(r) != "cargo" {
		return "", "", common.Refuse("cargo: %s leads to %s, which is not a cargo binary (rustup or mise shim?)", a, r)
	}
	v, err := cargoProbe(a, tmp)
	if err != nil {
		return "", "", err
	}
	return a, v, nil
}

// cargoProbe runs `cargo --version` as described in FindCargo.
func cargoProbe(bin, tmp string) (string, error) {
	defer removeAll(tmp)
	dir, rh, ch := filepath.Join(tmp, "vide"), filepath.Join(tmp, "rustup-home"), filepath.Join(tmp, "cargo-home")
	for _, d := range []string{dir, rh, ch} {
		if err := os.MkdirAll(d, 0o755); err != nil {
			return "", err
		}
	}
	cmd := exec.Command(bin, "--version")
	cmd.Dir = dir
	cmd.Env = []string{"PATH=/nonexistent", "HOME=" + dir, "RUSTUP_HOME=" + rh, "CARGO_HOME=" + ch, "RUSTUP_TOOLCHAIN=closure-sonde",
		"CARGO_TERM_COLOR=never"}
	out, err := cmd.CombinedOutput()
	s := strings.TrimSpace(string(out))
	if err != nil || !reCargoVersion.MatchString(s) || strings.Contains(s, "\n") {
		return "", common.Refuse("cargo: %s is not the real cargo (a rustup shim?): %s", bin, firstLines(s, 2))
	}
	return s, nil
}

// cargoParents refuses a parent directory of the copy (up to /) that cargo would read: .cargo/config or .cargo/config.toml (CB-P;
// ~/.cargo/config.toml among them), or a Cargo.toml holding a [workspace] when the package has none (CB-P2; with its own, cargo
// stops at it, CB-P3). The message names the file.
func cargoParents(copyDir string, ownWorkspace bool) error {
	d, err := filepath.Abs(copyDir)
	if err != nil {
		return err
	}
	for d = filepath.Dir(d); ; d = filepath.Dir(d) {
		for _, n := range []string{".cargo/config", ".cargo/config.toml"} {
			p := filepath.Join(d, n)
			if _, err := os.Lstat(p); err == nil {
				return common.Refuse("cargo: %s, in a parent directory of cargo's copy, would be read by cargo", p)
			}
		}
		if !ownWorkspace {
			p := filepath.Join(d, "Cargo.toml")
			if b, err := os.ReadFile(p); err == nil {
				if ws, err := hasWorkspace(string(b)); err != nil || ws {
					return common.Refuse("cargo: %s, in a parent directory of cargo's copy, holds a [workspace] cargo would take as the root", p)
				}
			}
		}
		if d == filepath.Dir(d) {
			return nil
		}
	}
}

// hasWorkspace says whether a Cargo.toml has a [workspace] table.
func hasWorkspace(t string) (bool, error) {
	v, err := tomlstrict.Read(t)
	if err != nil {
		return false, err
	}
	return v != nil && v.A("workspace"), nil
}

// cargoCacheRead reads the .crate of cargo's cache (<CARGO_HOME>/registry/cache/<registry>/<name>-<version>.crate) for the
// wanted archives (name-version -> sha256 of Cargo.lock): each is checked; a contradicted sha256, a missing archive, or an
// archive the lockfile does not give is a refusal. The same archive under two registries must have the same bytes.
func cargoCacheRead(cacheRoot string, want map[string]string) (map[string][]byte, error) {
	got := map[string][]byte{}
	regs, err := os.ReadDir(cacheRoot)
	if err != nil && !errors.Is(err, os.ErrNotExist) {
		return nil, err
	}
	for _, r := range regs {
		fs, err := os.ReadDir(filepath.Join(cacheRoot, r.Name()))
		if err != nil {
			return nil, err
		}
		for _, x := range fs {
			if !strings.HasSuffix(x.Name(), ".crate") {
				continue
			}
			k := strings.TrimSuffix(x.Name(), ".crate")
			sum, ok := want[k]
			if !ok {
				return nil, common.Refuse("cargo: %s/%s is not an archive of Cargo.lock", r.Name(), x.Name())
			}
			b, err := os.ReadFile(filepath.Join(cacheRoot, r.Name(), x.Name()))
			if err != nil {
				return nil, err
			}
			if digest.SHA256(b) != sum {
				return nil, common.Refuse("cargo: %s/%s: sha256 differs from the checksum of Cargo.lock", r.Name(), x.Name())
			}
			if old, seen := got[k]; seen && !bytes.Equal(old, b) {
				return nil, common.Refuse("cargo: %s: two different archives in cargo's cache", x.Name())
			}
			got[k] = b
		}
	}
	for k := range want {
		if _, ok := got[k]; !ok {
			return nil, common.Refuse("cargo: %s.crate: not in cargo's cache", k)
		}
	}
	return got, nil
}

// cargoGate is the gate before cargo under a cargo proxy (owner's decision « Vrai cargo + porte », 08/12/2026, and the rule of the
// dl validated on 04/12/2026): as cargo, config.json is read without the credentials first. A 200 without auth-required: cargo
// sends no token (use is false). A 401, or auth-required: without credentials, a refusal (cargo would refuse, CB-A); with them,
// closure reads it again: a 401 or 403 refuses (cargo would insist until the proxy limits the account, MN4), a 200 without
// auth-required refuses naming the field (cargo would send the crates without the header and fail, MN2), a 200 with it lets
// cargo run with the token (use is true). The dl of the config.json read must pass network.CheckCargoDL (X5 cargo-dl-hors).
func cargoGate(get func(withCreds bool) ([]byte, error), base string, haveCreds bool) (bool, error) {
	read := func(b []byte) (bool, error) {
		var c map[string]any
		if err := json.Unmarshal(b, &c); err != nil {
			return false, common.Refuse("cargo registry proxy: config.json: %v", err)
		}
		dl, _ := c["dl"].(string)
		if _, err := network.CheckCargoDL(base, dl); err != nil {
			return false, err
		}
		v, _ := c["auth-required"].(bool)
		return v, nil
	}
	b, err := get(false)
	if err == nil {
		need, err := read(b)
		if err != nil {
			return false, err
		}
		if !need {
			return false, nil
		}
	} else {
		var r *common.Refusal
		if !errors.As(err, &r) || r.Code != 401 {
			return false, err
		}
	}
	if !haveCreds {
		return false, common.Refuse("cargo registry proxy: config.json requires credentials (401 or auth-required), and none are given: cargo not run")
	}
	b, err = get(true)
	if err != nil {
		var r *common.Refusal
		if errors.As(err, &r) && (r.Code == 401 || r.Code == 403) {
			return false, common.Refuse("cargo registry proxy: config.json refused the credentials (%d): cargo not run", r.Code)
		}
		return false, err
	}
	need, err := read(b)
	if err != nil {
		return false, err
	}
	if !need {
		return false, common.Refuse("cargo registry proxy: config.json read with the credentials has no \"auth-required\": true, so cargo " +
			"would fetch the crates without them (Nexus: requireAuthentication on the cargo repository)")
	}
	return true, nil
}

// cargoConfig writes cargo's settings under a proxy (none without): Hermeto's (cargo/config.py), the token only with credentials,
// in CARGO_HOME/config.toml, 0600.
func cargoConfig(home, base, basic string) error {
	if base == "" {
		return nil
	}
	if err := os.MkdirAll(home, 0o700); err != nil {
		return err
	}
	s := fmt.Sprintf("[registries.cargo-proxy]\nindex = %s\n", tomlString("sparse+"+base))
	if basic != "" {
		s += fmt.Sprintf("token = %s\n", tomlString("Basic "+basic))
	}
	s += "\n[source.crates-io]\nreplace-with = \"cargo-proxy\"\n"
	if basic != "" {
		s += "\n[registry]\nglobal-credential-providers = [\"cargo:token\"]\n"
	}
	return os.WriteFile(filepath.Join(home, "config.toml"), []byte(s), 0o600)
}

func tomlString(s string) string {
	return `"` + strings.NewReplacer(`\`, `\\`, `"`, `\"`).Replace(s) + `"`
}

// IsCargoByCargo says whether an entry is a registry crate of a cargo package's Cargo.lock: the real cargo downloads it. The
// crates of the Cargo.lock of a pip source archive carry a Note (after.go, hiddenCrates) and stay with closure's client.
func IsCargoByCargo(e common.Entry) bool {
	return e.Type == "cargo" && e.Source == "registry" && e.Note == nil && e.Pattern == nil && common.Val(e.URL) != ""
}

// cargoKey identifies a crate by name and version, as cargo names its archive.
func cargoKey(e common.Entry) string { return e.Name + "-" + version(e) }

// cargoRun is the outcome of cargoDownloads.
type cargoRun struct {
	written map[string]string // cargoKey -> sha256 of the file written
	failed  map[string]string // cargoKey of the entries of a refused package -> the package's refusal
}

// cargoDownloads runs cargo for every cargo package of the request and writes the archives of its cache that pass the controls.
// byKey holds the launched entries downloaded by cargo, by cargoKey; gitDone the git entries launch cloned (their bare
// repositories are rebuilt for cargo, D-C2).
func (f *Closure) cargoDownloads(src string, packages []lockfiles.Package, byKey map[string]common.Entry, gitDone []common.Entry, o Options) (cargoRun, error) {
	res := cargoRun{written: map[string]string{}, failed: map[string]string{}}
	refused := map[string]bool{}
	for _, x := range f.RefusedEntries {
		refused[common.Purl(x.Entry)] = true
	}
	tmpRoot := filepath.Join(f.Output, "tmp-cargo")
	defer removeAll(tmpRoot)
	n := 0
	var bin, ver string
	for _, pk := range packages {
		if pk.Type != "cargo" {
			continue
		}
		l, err := lockfiles.Readers["cargo"](src, pk.Path, pk.Options)
		if err != nil {
			return res, err
		}
		dir, err := common.Within(src, pk.Path)
		if err != nil {
			return res, err
		}
		mainPurl := "cargo " + common.PosixRelative(src, dir)
		var mine []common.Entry
		gated, hasGit := false, false
		for _, e := range l.Entries {
			gated = gated || refused[common.Purl(e)]
			hasGit = hasGit || e.Source == "git"
			if IsCargoByCargo(e) {
				x, ok := byKey[cargoKey(e)]
				if !ok {
					gated = true
					continue
				}
				mine = append(mine, x)
			}
		}
		why := ""
		leaveOut := func() { // every entry of a refused package stays in the SBOM, refused with the package's reason
			for _, e := range mine {
				res.failed[cargoKey(e)] = fmt.Sprintf("cargo: package %s refused: %s", mainPurl, why)
			}
		}
		if len(mine) == 0 && !gated {
			continue
		}
		if gated {
			why = "another entry of Cargo.lock is refused, cargo did not run"
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		tmp := filepath.Join(tmpRoot, fmt.Sprint(n))
		n++
		if bin == "" {
			if bin, ver, err = FindCargo(filepath.Join(tmpRoot, "sonde")); err != nil {
				bin, why = "", err.Error()
				f.refuse(mainPurl, why)
				leaveOut()
				continue
			}
			if o.Log != nil {
				o.Log(fmt.Sprintf("cargo: cargo vendor by %s (%s)", bin, ver))
			}
		}
		got, err := f.runCargo(src, dir, tmp, bin, mine, hasGit, gitDone, o)
		removeAll(tmp)
		if err != nil {
			var r *common.Refusal
			if !errors.As(err, &r) {
				return res, err
			}
			why = r.Reason
			f.refuse(mainPurl, why)
			leaveOut()
			continue
		}
		for _, e := range mine {
			b := got[cargoKey(e)]
			ok, err := digest.Verify(b, e.Hashes)
			if err != nil {
				return res, err
			}
			x, err := f.writeEntry(e, "cargo/"+cargoKey(e)+".crate", b, common.Val(e.URL), ok)
			if err != nil {
				return res, err
			}
			res.written[cargoKey(e)] = *x.SHA256
		}
		if o.Log != nil {
			o.Log(fmt.Sprintf("cargo cache: %d crates of %s checked against Cargo.lock", len(mine), mainPurl))
		}
	}
	return res, nil
}

// cargoCopy copies the package for cargo: folders, regular files and the links that stay inside the package; no .cargo/ (cargo
// would read it: settings of the project are not cargo's here) nor .git/, and not the output when it lies inside.
func cargoCopy(src, dst, skip string) error {
	if err := filepath.WalkDir(src, func(p string, d os.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if (skip != "" && p == skip) || (d.IsDir() && p != src && (d.Name() == ".cargo" || d.Name() == ".git")) {
			return filepath.SkipDir
		}
		if d.Type()&os.ModeSymlink != 0 {
			l, err := os.Readlink(p)
			if err != nil {
				return err
			}
			t := l
			if !filepath.IsAbs(t) {
				t = filepath.Join(filepath.Dir(p), l)
			}
			if rel, err := filepath.Rel(src, filepath.Clean(t)); err != nil || rel == ".." || strings.HasPrefix(rel, "../") || filepath.IsAbs(l) {
				r, _ := filepath.Rel(src, p)
				return common.Refuse("cargo: link %s leads outside the package", r)
			}
		}
		return nil
	}); err != nil {
		return err
	}
	return copyTreeExcept(src, dst, func(p string, d os.DirEntry) bool {
		return (skip != "" && p == skip) || d.Name() == ".cargo" || d.Name() == ".git"
	})
}

// runCargo runs cargo vendor for one package on a copy under tmp and returns the archives of its cache, checked against
// Cargo.lock (cargoCacheRead). Refusals: a parent directory cargo would read, the gate of the proxy, cargo's failure (its last
// output, no new attempt; a death by signal included), the cache.
func (f *Closure) runCargo(src, dir, tmp, bin string, mine []common.Entry, hasGit bool, gitDone []common.Entry, o Options) (map[string][]byte, error) {
	cp := filepath.Join(tmp, "src")
	if err := cargoCopy(dir, cp, common.Resolve(f.Output)); err != nil {
		return nil, err
	}
	own := false
	if b, err := os.ReadFile(filepath.Join(cp, "Cargo.toml")); err == nil {
		if own, err = hasWorkspace(string(b)); err != nil {
			return nil, common.Refuse("cargo: Cargo.toml: %v", err)
		}
	}
	if err := cargoParents(cp, own); err != nil {
		return nil, err
	}
	home, ch, binDir := filepath.Join(tmp, "home"), filepath.Join(tmp, "cargo-home"), filepath.Join(tmp, "bin")
	for _, d := range []string{home, ch, binDir} {
		if err := os.MkdirAll(d, 0o700); err != nil {
			return nil, err
		}
	}
	basic := o.CargoAuth
	if o.CargoRegistry != "" {
		use, err := cargoGate(o.CargoConfigJSON, o.CargoRegistry, basic != "")
		if err != nil {
			return nil, err
		}
		if !use {
			if basic != "" && o.Log != nil {
				o.Log("cargo: the registry proxy's config.json does not require authentication: cargo sends no credentials")
			}
			basic = ""
		} else if o.Log != nil {
			o.Log("cargo: proxy credentials given to cargo in its own settings file (0600), never logged")
		}
	}
	if err := cargoConfig(ch, o.CargoRegistry, basic); err != nil {
		return nil, err
	}
	if err := os.Symlink(bin, filepath.Join(binDir, "cargo")); err != nil {
		return nil, err
	}
	env := []string{"PATH=" + binDir, "HOME=" + home, "CARGO_HOME=" + ch, "CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow",
		"CARGO_TERM_COLOR=never"}
	if v, ok := os.LookupEnv("SSL_CERT_FILE"); ok {
		env = append(env, "SSL_CERT_FILE="+v)
	}
	if hasGit {
		// D-C2: cargo reads the git dependencies from the bare repositories rebuilt from closure's clones, file:// only
		var all []gitFile
		for _, x := range f.Files {
			all = append(all, gitFile{x.Path, x.URL, x.SHA256})
		}
		refs, err := References(src, gitDone)
		if err != nil {
			return nil, err
		}
		cfg, err := unpackRepos(f.Output, all, refs, filepath.Join(tmp, "git"))
		if err != nil {
			return nil, err
		}
		gitBin := filepath.Join(tmp, "git-bin")
		if err := os.MkdirAll(gitBin, 0o700); err != nil {
			return nil, err
		}
		if err := os.Symlink(DefaultGit(), filepath.Join(gitBin, "git")); err != nil {
			return nil, err
		}
		env[0] += ":" + gitBin
		env = append(env, "GIT_CONFIG_GLOBAL="+cfg, "GIT_CONFIG_NOSYSTEM=1", "CARGO_NET_GIT_FETCH_WITH_CLI=true")
	}
	limitCoreDumps()
	cmd := exec.Command(bin, "vendor", "--locked", "--versioned-dirs", "--respect-source-config", filepath.Join(tmp, "vendor"))
	cmd.Dir, cmd.Env = cp, env
	out, err := cmd.CombinedOutput()
	if err != nil {
		var exit *exec.ExitError
		if !errors.As(err, &exit) {
			return nil, err
		}
		return nil, common.Refuse("cargo vendor failed (%v): %s", err, tail(strings.TrimSpace(string(out)), 600))
	}
	want := map[string]string{}
	for _, e := range mine {
		s, _ := e.Hashes.Get("sha256")
		want[cargoKey(e)] = s
	}
	return cargoCacheRead(filepath.Join(ch, "registry", "cache"), want)
}
