package closure

import (
	"encoding/base64"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/value"
)

// Chapter « mandataires » (cadrage-mandataires-identifiants.md, 2.4, MY): the credentials of the yarn proxy go to the real yarn
// as npmAlwaysAuth and npmAuthIdent in base64 (no "${", '"', '\' nor '#' in the value), in closure's settings file, 0600 as
// soon as it carries them. Canaries only.
func TestYarnSettingsAuth(t *testing.T) {
	basic := base64.StdEncoding.EncodeToString([]byte("canari-login-7f3a:canari${HOME}#\"\\é"))
	for _, auth := range []string{"", basic} {
		d := t.TempDir()
		name := ".closure-yarnrc-test.yml"
		if err := yarnSettings(d, value.NewObject(), "/g", "https://proxy.example.org/npm", name, auth); err != nil {
			t.Fatal(err)
		}
		f := filepath.Join(d, name)
		fi, err := os.Stat(f)
		if err != nil {
			t.Fatal(err)
		}
		b, _ := os.ReadFile(f)
		s := string(b)
		if auth == "" {
			if fi.Mode().Perm() != 0o644 || strings.Contains(s, "npmAuthIdent") || strings.Contains(s, "npmAlwaysAuth") {
				t.Errorf("without credentials: %v %s", fi.Mode(), s)
			}
			continue
		}
		if fi.Mode().Perm() != 0o600 {
			t.Errorf("with credentials: mode %v", fi.Mode())
		}
		for _, want := range []string{`"npmAlwaysAuth": true`, `"npmAuthIdent": "` + basic + `"`} {
			if !strings.Contains(s, want) {
				t.Errorf("%s missing in the settings", want)
			}
		}
		if strings.Contains(s, "canari") {
			t.Error("credentials in clear in the settings")
		}
	}
}
