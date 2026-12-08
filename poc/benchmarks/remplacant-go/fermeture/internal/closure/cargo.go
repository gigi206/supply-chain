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

// cargoGate is the gate before cargo under a proxy with credentials (owner's decision « Vrai cargo + porte », 08/12/2026): as
// cargo, config.json is read without the credentials first; a 200 without auth-required means cargo sends no token (use is
// false); a 401, or auth-required, makes closure read it again with them: a 401 or 403 refuses (cargo would insist until the
// proxy limits the account, MN4), a 200 without auth-required refuses naming the field (cargo would send the crates without
// the header and fail, MN2), a 200 with it lets cargo run with the token (use is true).
func cargoGate(get func(withCreds bool) ([]byte, error)) (bool, error) {
	authRequired := func(b []byte) (bool, error) {
		var c map[string]any
		if err := json.Unmarshal(b, &c); err != nil {
			return false, common.Refuse("cargo registry proxy: config.json: %v", err)
		}
		v, _ := c["auth-required"].(bool)
		return v, nil
	}
	b, err := get(false)
	if err == nil {
		need, err := authRequired(b)
		if err != nil || !need {
			return false, err
		}
	} else {
		var r *common.Refusal
		if !errors.As(err, &r) || r.Code != 401 {
			return false, err
		}
	}
	b, err = get(true)
	if err != nil {
		var r *common.Refusal
		if errors.As(err, &r) && (r.Code == 401 || r.Code == 403) {
			return false, common.Refuse("cargo registry proxy: config.json refused the credentials (%d): cargo not run", r.Code)
		}
		return false, err
	}
	need, err := authRequired(b)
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
