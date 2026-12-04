package fermeture

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/sha512"
	"encoding/base64"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"fermeture/internal/commun"
	"fermeture/internal/reseau"
	"fermeture/internal/verrous"
)

// faux réseau : adresses servies depuis une table ; tout le reste est refusé comme un 404.
type faux struct {
	reseau.Telechargeur
	fichiers map[string][]byte
}

func (f faux) Get(u, accept string) ([]byte, error) {
	if err := f.Controler(u); err != nil {
		return nil, err
	}
	if b, ok := f.fichiers[u]; ok {
		return b, nil
	}
	r := commun.Refuser("%s : 404", u)
	r.Code = 404
	return nil, r
}

func tgz(t *testing.T, nom, version, licence string) []byte {
	var b bytes.Buffer
	z := gzip.NewWriter(&b)
	w := tar.NewWriter(z)
	pj := []byte(`{"name": "` + nom + `", "version": "` + version + `", "license": "` + licence + `"}`)
	w.WriteHeader(&tar.Header{Name: "package/package.json", Mode: 0o644, Size: int64(len(pj)), Typeflag: tar.TypeReg})
	w.Write(pj)
	w.Close()
	z.Close()
	return b.Bytes()
}

func sri(b []byte) string {
	s := sha512.Sum512(b)
	return "sha512-" + base64.StdEncoding.EncodeToString(s[:])
}

func projet(t *testing.T, a, b []byte) string {
	src := t.TempDir()
	os.WriteFile(filepath.Join(src, "package.json"), []byte(`{"name": "p", "version": "1.0.0", "dependencies": {"a": "1.0.0"}, "devDependencies": {"b": "1.0.0"}}`), 0o644)
	lock := map[string]any{"name": "p", "version": "1.0.0", "lockfileVersion": 3, "packages": map[string]any{
		"":               map[string]any{"name": "p", "version": "1.0.0", "dependencies": map[string]any{"a": "1.0.0"}, "devDependencies": map[string]any{"b": "1.0.0"}},
		"node_modules/a": map[string]any{"version": "1.0.0", "resolved": "https://registry.npmjs.org/a/-/a-1.0.0.tgz", "integrity": sri(a)},
		"node_modules/b": map[string]any{"version": "1.0.0", "resolved": "https://registry.npmjs.org/b/-/b-1.0.0.tgz", "integrity": sri(b), "dev": true},
	}}
	j, _ := json.Marshal(lock)
	os.WriteFile(filepath.Join(src, "package-lock.json"), j, 0o644)
	return src
}

func TestFermerNpmSainEtAltere(t *testing.T) {
	a, b := tgz(t, "a", "1.0.0", "MIT"), tgz(t, "b", "1.0.0", "Apache-2.0")
	src := projet(t, a, b)
	altere := append([]byte(nil), b...)
	altere[len(altere)/2] ^= 1
	net := faux{reseau.Nouveau(nil), map[string][]byte{
		"https://registry.npmjs.org/a/-/a-1.0.0.tgz": a,
		"https://registry.npmjs.org/b/-/b-1.0.0.tgz": altere,
	}}
	sortie := filepath.Join(t.TempDir(), "sortie")
	r, err := Fermer(src, sortie, []verrous.Paquet{{Type: "npm", Chemin: "."}}, Options{Net: net, Date: time.Unix(0, 0)})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(sortie, "deps", "npm", "a-1.0.0.tgz")); err != nil {
		t.Fatalf("archive saine non écrite : %v", err)
	}
	if _, err := os.Stat(filepath.Join(sortie, "deps", "npm", "b-1.0.0.tgz")); err == nil {
		t.Fatal("archive altérée écrite")
	}
	if len(r.F.Refus) != 1 || !strings.Contains(r.F.Refus[0].Raison, "empreinte sha512 fausse") {
		t.Fatalf("refus attendu sur b : %+v", r.F.Refus)
	}
	bom, _ := os.ReadFile(filepath.Join(sortie, "bom.json"))
	for _, x := range []string{`"supply-chain:fermeture-complete",
    "value": "non"`, `"scope": "required"`, `"expression": "MIT"`, `"supply-chain:non-ferme"`} {
		if !strings.Contains(string(bom), strings.ReplaceAll(x, "\n    ", "\n   ")) && !strings.Contains(string(bom), x) {
			t.Errorf("bom.json sans %s", x)
		}
	}
	spdx, _ := os.ReadFile(filepath.Join(sortie, "bom.spdx.json"))
	if !strings.Contains(string(spdx), "RUNTIME_DEPENDENCY_OF") || !strings.Contains(string(spdx), `"created": "1970-01-01T00:00:00Z"`) {
		t.Errorf("SPDX sans arête typée ou sans date donnée")
	}
}

func TestSortieNonVideRefusee(t *testing.T) {
	src := projet(t, []byte("a"), []byte("b"))
	sortie := t.TempDir()
	os.WriteFile(filepath.Join(sortie, "x"), nil, 0o644)
	if _, err := Fermer(src, sortie, []verrous.Paquet{{Type: "npm", Chemin: "."}}, Options{Net: faux{reseau.Nouveau(nil), nil}}); err == nil {
		t.Fatal("sortie non vide acceptée")
	}
}
