package closure

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/common"
	"closure/internal/digest"
)

// Chapter « cargo par le vrai cargo » (cadrage-cargo-binaire.md, conception and its additif of 13:24:41Z): tests written before
// the code.

// script writes an executable shell script.
func script(t *testing.T, p, body string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte("#!/bin/sh\n"+body), 0o755); err != nil {
		t.Fatal(err)
	}
}

// FindCargo: CLOSURE_CARGO or the PATH; a path that does not end at a file named cargo (a link to rustup or mise) is refused
// without running anything; then the probe (RUSTUP_TOOLCHAIN set to a toolchain that does not exist, empty RUSTUP_HOME and
// CARGO_HOME, an empty directory) refuses a shim, copied or not, and gives the version of the real cargo (CB-S, CB-S2).
func TestFindCargo(t *testing.T) {
	d := t.TempDir()
	vu := filepath.Join(d, "vu")
	// a real cargo: answers its version, and writes what it was given
	script(t, filepath.Join(d, "vrai", "cargo"), "echo \"$RUSTUP_TOOLCHAIN|$RUSTUP_HOME|$CARGO_HOME|$(pwd)\" > "+vu+"\necho 'cargo 1.99.1 (5f94df478 2026-08-27)'\n")
	// a copy of rustup named cargo: fails on an override toolchain that is not installed
	script(t, filepath.Join(d, "copie", "cargo"), "echo \"error: override toolchain '$RUSTUP_TOOLCHAIN' is not installed\" >&2\nexit 1\n")
	script(t, filepath.Join(d, "outils", "rustup"), "echo 'cargo 1.99.1 (5f94df478 2026-08-27)'\n")
	os.MkdirAll(filepath.Join(d, "lien"), 0o755)
	if err := os.Symlink(filepath.Join(d, "outils", "rustup"), filepath.Join(d, "lien", "cargo")); err != nil {
		t.Fatal(err)
	}
	t.Setenv("CLOSURE_CARGO", "")
	t.Setenv("PATH", filepath.Join(d, "vrai"))
	p, v, err := FindCargo(filepath.Join(d, "tmp"))
	if err != nil || p != filepath.Join(d, "vrai", "cargo") || v != "cargo 1.99.1 (5f94df478 2026-08-27)" {
		t.Fatalf("real cargo: %q %q %v", p, v, err)
	}
	b, _ := os.ReadFile(vu)
	got := strings.Split(strings.TrimSpace(string(b)), "|")
	if len(got) != 4 || got[0] != "closure-sonde" || got[1] == "" || got[2] == "" || got[1] == got[2] {
		t.Errorf("probe environment: %q", b)
	}
	if e, _ := os.ReadDir(got[3]); got[3] == "" || len(e) != 0 {
		t.Errorf("probe directory not empty or absent: %q", got[3])
	}
	if _, err := os.Stat(filepath.Join(d, "tmp")); err == nil {
		t.Error("probe directory left")
	}
	for name, path := range map[string]string{"copy of rustup": filepath.Join(d, "copie"), "link to rustup": filepath.Join(d, "lien"),
		"none": filepath.Join(d, "rien")} {
		t.Setenv("PATH", path)
		if _, _, err := FindCargo(filepath.Join(d, "tmp")); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
	// the link is refused before anything runs: the target, run, would answer like a real cargo
	t.Setenv("PATH", filepath.Join(d, "lien"))
	if _, _, err := FindCargo(filepath.Join(d, "tmp")); err == nil || !strings.Contains(err.Error(), "rustup") {
		t.Errorf("link: %v", err)
	}
	t.Setenv("PATH", "")
	t.Setenv("CLOSURE_CARGO", filepath.Join(d, "vrai", "cargo"))
	if p, _, err := FindCargo(filepath.Join(d, "tmp")); err != nil || p != filepath.Join(d, "vrai", "cargo") {
		t.Errorf("CLOSURE_CARGO: %q %v", p, err)
	}
}

// cargoParents: a parent directory of the copy with .cargo/config or .cargo/config.toml, or with a Cargo.toml holding a
// [workspace] when the package has none, is refused, the file named (CB-P, CB-P2, CB-P3).
func TestCargoParents(t *testing.T) {
	for _, c := range []struct {
		name, file, content string
		own, refused        bool
	}{
		{"config.toml", ".cargo/config.toml", "[http]\n", false, true},
		{"config", ".cargo/config", "[http]\n", false, true},
		{"workspace, package without", "Cargo.toml", "[workspace]\nmembers = []\n", false, true},
		{"workspace, package with its own", "Cargo.toml", "[workspace]\nmembers = []\n", true, false},
		{"Cargo.toml without workspace", "Cargo.toml", "[package]\nname = \"x\"\n", false, false},
		{"nothing", "", "", false, false},
	} {
		d := t.TempDir()
		copyDir := filepath.Join(d, "a", "b", "src")
		os.MkdirAll(copyDir, 0o755)
		if c.file != "" {
			p := filepath.Join(d, "a", c.file)
			os.MkdirAll(filepath.Dir(p), 0o755)
			os.WriteFile(p, []byte(c.content), 0o644)
		}
		err := cargoParents(copyDir, c.own)
		if (err != nil) != c.refused {
			t.Errorf("%s: %v", c.name, err)
		}
		if err != nil && !strings.Contains(err.Error(), filepath.Join(d, "a", c.file)) {
			t.Errorf("%s: file not named: %v", c.name, err)
		}
	}
}

// cargoCacheRead: the .crate of cargo's cache, by name and version, each against the lockfile's checksum; a contradicted
// sha256, a missing archive or one more archive than the lockfile refuses the package.
func TestCargoCacheRead(t *testing.T) {
	mk := func(files map[string]string) string {
		d := t.TempDir()
		for rel, s := range files {
			p := filepath.Join(d, rel)
			os.MkdirAll(filepath.Dir(p), 0o755)
			os.WriteFile(p, []byte(s), 0o644)
		}
		return d
	}
	want := map[string]string{"a-1.0.0": digest.SHA256([]byte("A")), "b-2.0.0": digest.SHA256([]byte("B"))}
	got, err := cargoCacheRead(mk(map[string]string{"index.crates.io-1/a-1.0.0.crate": "A", "index.crates.io-1/b-2.0.0.crate": "B"}), want)
	if err != nil || string(got["a-1.0.0"]) != "A" || string(got["b-2.0.0"]) != "B" {
		t.Fatalf("sound cache: %v %v", got, err)
	}
	// two registries (a proxy, then crates.io) giving the same archive: accepted once
	if _, err := cargoCacheRead(mk(map[string]string{"x-1/a-1.0.0.crate": "A", "y-2/a-1.0.0.crate": "A", "y-2/b-2.0.0.crate": "B"}), want); err != nil {
		t.Errorf("same archive in two registries: %v", err)
	}
	for name, files := range map[string]map[string]string{
		"contradicted": {"r/a-1.0.0.crate": "X", "r/b-2.0.0.crate": "B"},
		"missing":      {"r/a-1.0.0.crate": "A"},
		"one more":     {"r/a-1.0.0.crate": "A", "r/b-2.0.0.crate": "B", "r/c-3.0.0.crate": "C"},
	} {
		_, err := cargoCacheRead(mk(files), want)
		var r *common.Refusal
		if err == nil || !errors.As(err, &r) {
			t.Errorf("%s: %v", name, err)
		}
	}
}

// cargoGate: as cargo, config.json without the credentials first; then, on a 401 or an auth-required, with them (a 401 or 403
// refuses, a 200 without auth-required refuses naming the field); 200 without auth-required at first: cargo sends no token.
// Under every cargo proxy, the dl of config.json must stay on the proxy's origin and path (rule validated on 04/12/2026, X5
// cargo-dl-hors); without credentials, a config.json that asks for them refuses.
func TestCargoGate(t *testing.T) {
	base := "https://p.example.org/repository/cargo-proxy/"
	ok := `{"dl": "https://p.example.org/repository/cargo-proxy/crates", "api": "https://p.example.org/repository/cargo-proxy"}`
	auth := `{"dl": "https://p.example.org/repository/cargo-proxy/crates", "auth-required": true}`
	cdn := `{"dl": "https://cdn.example.org/crates"}`
	cdnAuth := `{"dl": "https://cdn.example.org/crates", "auth-required": true}`
	refusal := func(code int) error { r := common.Refuse("config.json: %d", code); r.Code = code; return r }
	body := func(s string) func() ([]byte, error) { return func() ([]byte, error) { return []byte(s), nil } }
	code := func(c int) func() ([]byte, error) { return func() ([]byte, error) { return nil, refusal(c) } }
	for _, c := range []struct {
		name            string
		creds           bool
		anon, withCreds func() ([]byte, error)
		use, refused    bool
		says            string
	}{
		{"anonymous read, no auth-required", true, body(ok), nil, false, false, ""},
		{"no credentials, anonymous read", false, body(ok), nil, false, false, ""},
		{"401, then auth-required", true, code(401), body(auth), true, false, ""},
		{"anonymous auth-required, then 200", true, body(auth), body(auth), true, false, ""},
		{"401, then 401", true, code(401), code(401), false, true, "401"},
		{"401, then 403", true, code(401), code(403), false, true, "403"},
		{"401, then no auth-required", true, code(401), body(ok), false, true, "auth-required"},
		{"anonymous auth-required, then 401", true, body(auth), code(401), false, true, "401"},
		{"no credentials, 401", false, code(401), nil, false, true, "credentials"},
		{"no credentials, auth-required", false, body(auth), nil, false, true, "credentials"},
		{"dl off the proxy, anonymous", false, body(cdn), nil, false, true, "dl"},
		{"dl off the proxy, with credentials", true, code(401), body(cdnAuth), false, true, "dl"},
	} {
		calls := 0
		get := func(withCreds bool) ([]byte, error) {
			calls++
			if withCreds {
				if c.withCreds == nil {
					t.Errorf("%s: read with the credentials", c.name)
					return nil, errors.New("unexpected")
				}
				return c.withCreds()
			}
			return c.anon()
		}
		use, err := cargoGate(get, base, c.creds)
		if (err != nil) != c.refused || use != c.use {
			t.Errorf("%s: use %v, %v", c.name, use, err)
		}
		if err != nil && !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: refusal does not say %q: %v", c.name, c.says, err)
		}
		if calls > 2 {
			t.Errorf("%s: %d reads of config.json", c.name, calls)
		}
	}
}

// cargoConfig: no proxy, no file; a proxy, Hermeto's settings, the token only with credentials, 0600.
func TestCargoConfig(t *testing.T) {
	d := t.TempDir()
	if err := cargoConfig(d, "", ""); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(d, "config.toml")); err == nil {
		t.Error("settings written without a proxy")
	}
	for _, basic := range []string{"", "Y2FuYXJpOm1kcA=="} {
		d := t.TempDir()
		if err := cargoConfig(d, "https://n.example.org/repository/cargo-proxy/", basic); err != nil {
			t.Fatal(err)
		}
		p := filepath.Join(d, "config.toml")
		b, _ := os.ReadFile(p)
		s := string(b)
		for _, w := range []string{`[registries.cargo-proxy]`, `index = "sparse+https://n.example.org/repository/cargo-proxy/"`,
			`[source.crates-io]`, `replace-with = "cargo-proxy"`} {
			if !strings.Contains(s, w) {
				t.Errorf("%q: %s missing", basic, w)
			}
		}
		if basic != "" && (!strings.Contains(s, `token = "Basic `+basic+`"`) || !strings.Contains(s, `global-credential-providers = ["cargo:token"]`)) {
			t.Errorf("token missing: %s", s)
		}
		if basic == "" && strings.Contains(s, "token") {
			t.Errorf("token without credentials: %s", s)
		}
		if fi, _ := os.Stat(p); fi.Mode().Perm() != 0o600 {
			t.Errorf("mode %v", fi.Mode())
		}
	}
}
