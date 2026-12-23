package environment

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// TestAptSources: one line per repository, with the components closed under it (the security archive names them "updates/main" and
// keeps its files under main/, as apt reads it) and the keyring of its Origin.
func TestAptSources(t *testing.T) {
	out, work := t.TempDir(), t.TempDir()
	for _, r := range [][3]string{{"base", "trixie", "Origin: Debian\nCodename: trixie\nComponents: main contrib non-free\n"},
		{"back", "trixie-backports", "Origin: Debian Backports\nCodename: trixie-backports\nComponents: main contrib\n"},
		{"sec", "trixie-security", "Origin: Debian\nCodename: trixie-security\nComponents: updates/main updates/contrib\n"},
		{"ubu", "noble", "Origin: Ubuntu\nCodename: noble\nComponents: main restricted\n"}} {
		d := filepath.Join(out, "deps", "deb", r[0], "dists", r[1])
		os.MkdirAll(filepath.Join(d, "main"), 0o755)
		os.WriteFile(filepath.Join(d, "InRelease"), []byte("-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA256\n\n"+r[2]+
			"-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n"), 0o644)
	}
	if err := aptSources(out, work, &Environment{}); err != nil {
		t.Fatal(err)
	}
	b, _ := os.ReadFile(filepath.Join(work, "apt", "sources.list"))
	line := func(key, id, suite string) string {
		return "deb [signed-by=/usr/share/keyrings/" + key + "-archive-keyring.gpg check-valid-until=no] file:" + out + "/deps/deb/" + id + " " + suite + " main\n"
	}
	want := line("debian", "back", "trixie-backports") + line("debian", "base", "trixie") + line("debian", "sec", "trixie-security") + line("ubuntu", "ubu", "noble")
	if string(b) != want {
		t.Errorf("sources.list:\n%swant:\n%s", strings.ReplaceAll(string(b), out, ""), strings.ReplaceAll(want, out, ""))
	}
}
