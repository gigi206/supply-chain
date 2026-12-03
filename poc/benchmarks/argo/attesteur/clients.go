package main

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"
)

const tailleMax = 32 << 20 // réponse la plus grande admise ; au-delà, échec et non troncature

func clientHTTP(ca string) (*http.Client, error) {
	t := http.DefaultTransport.(*http.Transport).Clone()
	t.Proxy = nil
	if ca != "" {
		b, err := os.ReadFile(ca)
		if err != nil {
			return nil, err
		}
		p := x509.NewCertPool()
		if !p.AppendCertsFromPEM(b) {
			return nil, fmt.Errorf("%s : aucun certificat", ca)
		}
		t.TLSClientConfig = &tls.Config{RootCAs: p, MinVersion: tls.VersionTLS12}
	}
	// Aucune redirection : un jeton ne doit pas suivre un renvoi.
	return &http.Client{Transport: t, Timeout: 30 * time.Second,
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}, nil
}

func appel(ctx context.Context, cl *http.Client, methode, u string, entetes map[string]string, corps []byte) (int, http.Header, []byte, error) {
	r, err := http.NewRequestWithContext(ctx, methode, u, bytes.NewReader(corps))
	if err != nil {
		return 0, nil, nil, err
	}
	for k, v := range entetes {
		r.Header.Set(k, v)
	}
	rep, err := cl.Do(r)
	if err != nil {
		return 0, nil, nil, err
	}
	defer rep.Body.Close()
	b, err := io.ReadAll(io.LimitReader(rep.Body, tailleMax+1))
	if err == nil && len(b) > tailleMax {
		err = fmt.Errorf("réponse de plus de %d octets", tailleMax)
	}
	return rep.StatusCode, rep.Header, b, err
}

var errAbsent = errors.New("objet absent de l'API")

// API Kubernetes, en lecture seule.
type API struct {
	cl          *http.Client
	base, jeton string // jeton : chemin, relu à chaque appel (jeton projeté, renouvelé par le kubelet)
}

func (a *API) lire(ctx context.Context, chemin string, v any) error {
	t, err := os.ReadFile(a.jeton)
	if err != nil {
		return err
	}
	st, _, b, err := appel(ctx, a.cl, "GET", a.base+chemin, map[string]string{"Authorization": "Bearer " + strings.TrimSpace(string(t))}, nil)
	if err != nil {
		return err
	}
	if st == 404 {
		return fmt.Errorf("%s : %w", chemin, errAbsent)
	}
	if st != 200 {
		return fmt.Errorf("API %s : HTTP %d", chemin, st)
	}
	return decoder(bytes.NewReader(b), v)
}

// Transit d'OpenBao : jeton de rôle JWT, signature, révocation.
type Transit struct {
	cl                          *http.Client
	base, montage, role, cle, j string
}

func (t *Transit) poster(ctx context.Context, chemin, jeton string, corps, v any) error {
	b, err := json.Marshal(corps)
	if err != nil {
		return err
	}
	e := map[string]string{"Content-Type": "application/json"}
	if jeton != "" {
		e["X-Vault-Token"] = jeton
	}
	st, _, r, err := appel(ctx, t.cl, "POST", t.base+"/v1/"+chemin, e, b)
	if err != nil {
		return err
	}
	if st != 200 && st != 204 {
		return fmt.Errorf("OpenBao %s : HTTP %d", chemin, st) // corps non affiché
	}
	if v == nil {
		return nil
	}
	return json.Unmarshal(r, v)
}

func (t *Transit) Signer(ctx context.Context, message []byte) ([]byte, error) {
	jwt, err := os.ReadFile(t.j)
	if err != nil {
		return nil, err
	}
	var c struct {
		Auth struct {
			ClientToken string `json:"client_token"`
		} `json:"auth"`
	}
	if err := t.poster(ctx, "auth/"+t.montage+"/login", "", map[string]string{"role": t.role, "jwt": strings.TrimSpace(string(jwt))}, &c); err != nil {
		return nil, err
	}
	if c.Auth.ClientToken == "" {
		return nil, fmt.Errorf("OpenBao : aucun jeton")
	}
	defer t.poster(context.WithoutCancel(ctx), "auth/token/revoke-self", c.Auth.ClientToken, struct{}{}, nil)
	var s struct {
		Data struct {
			Signature string `json:"signature"`
		} `json:"data"`
	}
	corps := map[string]string{"input": base64.StdEncoding.EncodeToString(message), "hash_algorithm": "sha2-256", "marshaling_algorithm": "asn1"}
	if err := t.poster(ctx, "transit/sign/"+t.cle, c.Auth.ClientToken, corps, &s); err != nil {
		return nil, err
	}
	p := strings.Split(s.Data.Signature, ":") // vault:v1:…
	if len(p) != 3 {
		return nil, fmt.Errorf("OpenBao : signature illisible")
	}
	return base64.StdEncoding.DecodeString(p[2])
}

// Registre OCI : lecture d'un manifeste, referrers, publication d'un bundle.
type Registre struct {
	cl     *http.Client
	schema string
	auth   string // « Basic … », ou vide
}

type descOCI struct {
	MediaType    string            `json:"mediaType"`
	ArtifactType string            `json:"artifactType,omitempty"`
	Digest       string            `json:"digest"`
	Size         int64             `json:"size"`
	Annotations  map[string]string `json:"annotations,omitempty"`
}

type manifeste struct {
	SchemaVersion int               `json:"schemaVersion"`
	MediaType     string            `json:"mediaType"`
	ArtifactType  string            `json:"artifactType"`
	Config        descOCI           `json:"config"`
	Layers        []descOCI         `json:"layers"`
	Subject       *descOCI          `json:"subject"`
	Annotations   map[string]string `json:"annotations"`
}

const (
	typeManifeste = "application/vnd.oci.image.manifest.v1+json"
	typeIndex     = "application/vnd.oci.image.index.v1+json"
	typeVide      = "application/vnd.oci.empty.v1+json"
)

func (r *Registre) url(depot, suite string) string {
	hote, nom, _ := strings.Cut(depot, "/")
	return r.schema + "://" + hote + "/v2/" + nom + suite
}

func (r *Registre) appel(ctx context.Context, m, u string, e map[string]string, corps []byte) (int, http.Header, []byte, error) {
	if e == nil {
		e = map[string]string{}
	}
	if r.auth != "" {
		e["Authorization"] = r.auth
	}
	return appel(ctx, r.cl, m, u, e, corps)
}

// Image : descripteur relu par digest. Le contenu est haché ici, l'en-tête du registre ne suffit pas.
func (r *Registre) Image(ctx context.Context, depot, digest string) (*descOCI, error) {
	st, h, b, err := r.appel(ctx, "GET", r.url(depot, "/manifests/"+digest), map[string]string{"Accept": typeManifeste + ", " + typeIndex}, nil)
	if err != nil {
		return nil, err
	}
	if st == 404 {
		return nil, refus("sujet", "%s@%s absent du registre", depot, digest)
	}
	if st != 200 || "sha256:"+sha(b) != digest {
		return nil, fmt.Errorf("registre : HTTP %d, contenu sha256:%s pour %s", st, sha(b), digest)
	}
	return &descOCI{MediaType: h.Get("Content-Type"), Digest: digest, Size: int64(len(b))}, nil
}

// Deja : un bundle signé de notre clé porte déjà cet énoncé. Une annotation ne suffit pas : tout compte qui écrit dans
// le dépôt pourrait la poser et bloquer l'attestation.
func (r *Registre) Deja(ctx context.Context, depot, digest string, k *ecdsa.PublicKey, charge []byte) (bool, error) {
	st, _, b, err := r.appel(ctx, "GET", r.url(depot, "/referrers/"+digest), map[string]string{"Accept": typeIndex}, nil)
	if err != nil || st != 200 {
		return false, fmt.Errorf("referrers : HTTP %d, %v", st, err)
	}
	var ix struct {
		Manifests []descOCI `json:"manifests"`
	}
	if err := json.Unmarshal(b, &ix); err != nil {
		return false, err
	}
	var bundles [][]byte
	for _, d := range ix.Manifests {
		if d.ArtifactType != typeBundle || !reDigest.MatchString(d.Digest) {
			continue
		}
		var m manifeste
		st, _, b, err := r.appel(ctx, "GET", r.url(depot, "/manifests/"+d.Digest), map[string]string{"Accept": typeManifeste}, nil)
		if err != nil || st != 200 || json.Unmarshal(b, &m) != nil || len(m.Layers) != 1 || !reDigest.MatchString(m.Layers[0].Digest) {
			continue
		}
		st, _, b, err = r.appel(ctx, "GET", r.url(depot, "/blobs/"+m.Layers[0].Digest), nil, nil)
		if err != nil || st != 200 {
			continue
		}
		bundles = append(bundles, b)
	}
	return dejaAtteste(k, bundles, charge)
}

// dejaAtteste : parmi les bundles du sujet, un bundle signé de notre clé porte-t-il déjà cet énoncé ? Fonction pure.
// Mêmes octets : oui. Provenance de la même invocation, inscrite par une autre version de l'attesteur : oui, sans
// comparer le reste (la forme de l'énoncé change avec la version ; une montée ne donne pas de seconde provenance).
// Même invocation, même version, autres octets : refus « divergent », rien n'est publié ; décidé après lecture de tous
// les bundles, pour qu'un bundle identique l'emporte quel que soit l'ordre des référents.
func dejaAtteste(k *ecdsa.PublicKey, bundles [][]byte, charge []byte) (bool, error) {
	inv, ver := invocation(charge)
	divergent := false
	for _, b := range bundles {
		c, err := ouvrir(k, b)
		if err != nil {
			continue
		}
		if bytes.Equal(c, charge) {
			return true, nil
		}
		i, v := invocation(c)
		if inv == "" || i != inv {
			continue
		}
		if v != ver {
			return true, nil
		}
		divergent = true
	}
	if divergent {
		return false, refus("divergent", "invocation %s : une provenance signée de la même version diffère", inv)
	}
	return false, nil
}

// invocation : pour un énoncé de provenance, son invocationId et la version d'attesteur qu'il inscrit ; rien pour un
// autre énoncé ou une charge illisible.
func invocation(charge []byte) (string, string) {
	var e struct {
		Type          string `json:"_type"`
		PredicateType string `json:"predicateType"`
		Predicate     struct {
			RunDetails struct {
				Builder struct {
					Version map[string]any `json:"version"`
				} `json:"builder"`
				Metadata struct {
					InvocationID string `json:"invocationId"`
				} `json:"metadata"`
			} `json:"runDetails"`
		} `json:"predicate"`
	}
	if json.Unmarshal(charge, &e) != nil || e.Type != typeEnonce || e.PredicateType != typeProvenance {
		return "", ""
	}
	v, _ := e.Predicate.RunDetails.Builder.Version["attesteur"].(string)
	return e.Predicate.RunDetails.Metadata.InvocationID, v
}

func (r *Registre) blob(ctx context.Context, depot string, b []byte) (string, error) {
	d := "sha256:" + sha(b)
	st, h, _, err := r.appel(ctx, "POST", r.url(depot, "/blobs/uploads/"), nil, nil)
	if err != nil || st != 202 {
		return "", fmt.Errorf("envoi : HTTP %d, %v", st, err)
	}
	base, err := url.Parse(r.url(depot, "/blobs/uploads/"))
	if err != nil {
		return "", err
	}
	u, err := base.Parse(h.Get("Location"))
	if err != nil || u.Host != base.Host { // l'identifiant ne part pas vers un autre hôte
		return "", fmt.Errorf("envoi : emplacement refusé")
	}
	q := u.Query()
	q.Set("digest", d)
	u.RawQuery = q.Encode()
	st, _, _, err = r.appel(ctx, "PUT", u.String(), map[string]string{"Content-Type": "application/octet-stream"}, b)
	if err != nil || st != 201 {
		return "", fmt.Errorf("envoi : HTTP %d, %v", st, err)
	}
	return d, nil
}

// Publier : referrer de l'image, par digest (aucun tag). L'horodatage du manifeste est celui de l'énoncé : publication
// rejouable au même digest.
func (r *Registre) Publier(ctx context.Context, depot string, image *descOCI, predicat, creation string, b []byte) (string, error) {
	vide, err := r.blob(ctx, depot, []byte("{}"))
	if err != nil {
		return "", err
	}
	d, err := r.blob(ctx, depot, b)
	if err != nil {
		return "", err
	}
	m, err := json.Marshal(manifeste{2, typeManifeste, typeBundle, descOCI{MediaType: typeVide, Digest: vide, Size: 2},
		[]descOCI{{MediaType: typeBundle, Digest: d, Size: int64(len(b))}}, image,
		map[string]string{"dev.sigstore.bundle.content": "dsse-envelope", "dev.sigstore.bundle.predicateType": predicat, "org.opencontainers.image.created": creation}})
	if err != nil {
		return "", err
	}
	dm := "sha256:" + sha(m)
	st, h, _, err := r.appel(ctx, "PUT", r.url(depot, "/manifests/"+dm), map[string]string{"Content-Type": typeManifeste}, m)
	if err != nil || st != 201 {
		return "", fmt.Errorf("manifeste : HTTP %d, %v", st, err)
	}
	if h.Get("OCI-Subject") != image.Digest {
		return "", fmt.Errorf("manifeste : OCI-Subject %q", h.Get("OCI-Subject"))
	}
	return dm, nil
}
