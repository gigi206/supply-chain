// Étapes du banc Argo : binaire statique, image sans shell ni autre fichier. Rien ne sort par les sorties d'Argo : les
// étapes s'échangent des fichiers par /travail, et le digest publié part dans le message de fin (/dev/termination-log).
package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"time"
)

func main() {
	f := map[string]func() error{"preparer": preparer, "construire": construire, "publier": publier, "sonde": sonde, "attendre": attendre}
	if len(os.Args) != 2 || f[os.Args[1]] == nil {
		fmt.Fprintln(os.Stderr, "etape preparer|construire|publier|sonde|attendre")
		os.Exit(2)
	}
	if err := f[os.Args[1]](); err != nil {
		fmt.Fprintln(os.Stderr, "KO  ", err)
		os.Exit(1)
	}
}

func sha(b []byte) string { h := sha256.Sum256(b); return "sha256:" + hex.EncodeToString(h[:]) }

func preparer() error {
	d, err := os.ReadDir("/travail") // T7 : le volume d'un autre Workflow ne doit pas revenir
	if err != nil || len(d) != 0 {
		return fmt.Errorf("volume non vide ou illisible : %d entrées, %v", len(d), err)
	}
	return os.WriteFile("/travail/source", fmt.Appendf(nil, "%s\n%s\n", os.Getenv("DEPOT"), os.Getenv("COMMIT")), 0o644)
}

func construire() error {
	b, err := os.ReadFile("/travail/source")
	if err != nil {
		return err
	}
	if bytes.Contains(b, []byte("\ndeadbeef")) { // T6 : construction qui échoue
		return fmt.Errorf("échec demandé")
	}
	return os.WriteFile("/travail/artefact", []byte(sha(b)+"\n"), 0o644)
}

func publier() error {
	b, err := os.ReadFile("/travail/artefact")
	if err != nil {
		return err
	}
	vide, artefact := []byte("{}"), sha(b)
	for _, x := range [][]byte{vide, b} {
		if err := blob(x); err != nil {
			return err
		}
	}
	m, err := json.Marshal(map[string]any{"schemaVersion": 2, "mediaType": "application/vnd.oci.image.manifest.v1+json",
		"artifactType": "application/octet-stream",
		"config":       map[string]any{"mediaType": "application/vnd.oci.empty.v1+json", "digest": sha(vide), "size": len(vide)},
		"layers":       []any{map[string]any{"mediaType": "application/octet-stream", "digest": artefact, "size": len(b)}}})
	if err != nil {
		return err
	}
	d := sha(m)
	if _, err := appel("PUT", base()+"/manifests/"+d, "application/vnd.oci.image.manifest.v1+json", m, 201); err != nil {
		return err
	}
	fmt.Println("publiée :", d)
	if src, err := os.ReadFile("/travail/source"); err == nil && bytes.Contains(src, []byte("\n0bad")) { // T6 : digest jamais publié
		d = sha([]byte("absent"))
	}
	return os.WriteFile("/dev/termination-log", []byte(d), 0o644)
}

func base() string { return "http://" + os.Getenv("REGISTRE") + "/v2/" + os.Getenv("IMAGE") }

func appel(m, u, t string, b []byte, attendu int) (*http.Response, error) {
	r, err := http.NewRequest(m, u, bytes.NewReader(b))
	if err != nil {
		return nil, err
	}
	r.Header.Set("Content-Type", t)
	c := http.Client{Timeout: 20 * time.Second}
	rep, err := c.Do(r)
	if err != nil {
		return nil, err
	}
	defer rep.Body.Close()
	io.Copy(io.Discard, rep.Body)
	if rep.StatusCode != attendu {
		return nil, fmt.Errorf("%s %s : HTTP %d", m, u, rep.StatusCode)
	}
	return rep, nil
}

func blob(b []byte) error {
	rep, err := appel("POST", base()+"/blobs/uploads/", "application/octet-stream", nil, 202)
	if err != nil {
		return err
	}
	u, err := rep.Request.URL.Parse(rep.Header.Get("Location"))
	if err != nil {
		return err
	}
	q := u.Query()
	q.Set("digest", sha(b))
	u.RawQuery = url.Values(q).Encode()
	_, err = appel("PUT", u.String(), "application/octet-stream", b, 201)
	return err
}
