package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"regexp"
	"slices"
	"strings"
	"time"
)

// Collecte : ce que cosign vérifie d'une image avec une clé, et rien d'autre. Elle ne juge pas ; tout ce qu'elle ne sait pas lire est
// une panne, « rien de vérifié » n'en est pas une (les règles refusent).
type Collecte struct {
	cosign, cle, ca, maison string
	client                  *http.Client
}

type signature struct {
	KeyID string `json:"keyid"`
	Sig   string `json:"sig"`
}

// Attestee : une enveloppe jugée, écrite comme dans la sortie d'ec (le contrôle d'horodatage lit ces deux champs, dans cet ordre).
type Attestee struct {
	PredicateType string      `json:"predicateType"`
	Signatures    []signature `json:"signatures"`
}

// provenanceV1 : les structures où ec décode toute provenance v1 (in-toto-golang v0.11.0). Un champ qui n'y entre pas rejette
// l'attestation, quelle que soit la casse de sa clé : image.forme, qui lit des clés exactes, ne peut pas le voir.
type provenanceV1 struct {
	Type          string `json:"_type"`
	PredicateType string
	Subject       []struct {
		Name   string
		Digest map[string]string
	}
	Predicate struct {
		BuildDefinition struct {
			BuildType            string
			ResolvedDependencies []descripteur
		}
		RunDetails struct {
			Builder struct {
				ID                  string
				Version             map[string]string
				BuilderDependencies []descripteur
			}
			Metadata struct {
				InvocationID          string
				StartedOn, FinishedOn *time.Time
			}
			Byproducts []descripteur
		}
	}
}

type descripteur struct {
	URI, Name, DownloadLocation, MediaType string
	Digest                                 map[string]string
	Content                                []byte
	Annotations                            map[string]any
}

type attestation struct {
	enonce json.RawMessage
	vue    Attestee
}

const (
	typeAucun     = "https://supply-chain.example/aucun-type"
	typeImage     = "cosign container image signature"
	typeEnveloppe = "application/vnd.in-toto+json"
	sansSujets    = "--check-claims=false"
	typeV1        = "https://slsa.dev/provenance/v1"
	maxReferences = 100
)

var (
	reTypes = regexp.MustCompile(`(?m)^Error: none of the attestations matched the predicate type: ` + regexp.QuoteMeta(typeAucun) + `, found: (.+)$`)
	reRien  = regexp.MustCompile(`(?m)^Error: no (matching attestations|signatures found|matching signatures)\b.*$`)
)

func nouvelleCollecte(cosign, cle, ca, maison string) (*Collecte, error) {
	b, err := os.ReadFile(ca)
	if err != nil {
		return nil, err
	}
	p := x509.NewCertPool()
	if !p.AppendCertsFromPEM(b) {
		return nil, errors.New("autorité du registre illisible")
	}
	return &Collecte{cosign, cle, ca, maison, &http.Client{
		Timeout:       30 * time.Second,
		Transport:     &http.Transport{TLSClientConfig: &tls.Config{RootCAs: p, MinVersion: tls.VersionTLS12}},
		CheckRedirect: func(*http.Request, []*http.Request) error { return errors.New("redirection refusée") },
	}}, nil
}

// lancer : cosign avec la clé, sans journal de transparence, environnement vide. Rend sa sortie et ses erreurs.
func (c *Collecte) lancer(ctx context.Context, sous, ref string, opts ...string) (sortie []byte, erreurs string, ok bool, err error) {
	ctx, fin := context.WithTimeout(ctx, time.Minute)
	defer fin()
	a := append([]string{sous, "--key", c.cle, "--insecure-ignore-tlog", "--registry-cacert", c.ca, "--output", "json"}, opts...)
	p := exec.CommandContext(ctx, c.cosign, append(a, ref)...)
	p.Env = []string{"PATH=/usr/bin:/bin", "HOME=" + c.maison}
	var s, e bytes.Buffer
	p.Stdout, p.Stderr = &s, &e
	err = p.Run()
	if _, sorti := err.(*exec.ExitError); err != nil && !sorti || ctx.Err() != nil {
		return nil, "", false, fmt.Errorf("cosign : %v %v", err, ctx.Err())
	}
	return s.Bytes(), e.String(), err == nil, nil
}

// lire : une ressource du registre, en lecture anonyme.
func (c *Collecte) lire(ctx context.Context, ref, chemin string, accepte ...string) (int, []byte, http.Header, error) {
	depot, digest, _ := strings.Cut(ref, "@")
	hote, nom, ok := strings.Cut(depot, "/")
	if !ok || !reDepot.MatchString(depot) || !reDigest.MatchString(digest) {
		return 0, nil, nil, fmt.Errorf("référence illisible : %.120q", ref)
	}
	r, err := http.NewRequestWithContext(ctx, http.MethodGet, "https://"+hote+"/v2/"+nom+"/"+chemin, nil)
	if err != nil {
		return 0, nil, nil, err
	}
	r.Header.Set("Accept", strings.Join(accepte, ", "))
	x, err := c.client.Do(r)
	if err != nil {
		return 0, nil, nil, err
	}
	defer x.Body.Close()
	b, err := io.ReadAll(io.LimitReader(x.Body, 4<<20))
	return x.StatusCode, b, x.Header, err
}

// accessible : l'image jugée est dans le registre, et c'est bien elle. cosign se contente des attestations d'une image absente ; ec non
// (builtin.image.accessible).
func (c *Collecte) accessible(ctx context.Context, ref string) error {
	_, digest, _ := strings.Cut(ref, "@")
	code, b, _, err := c.lire(ctx, ref, "manifests/"+digest, "application/vnd.oci.image.manifest.v1+json", "application/vnd.oci.image.index.v1+json",
		"application/vnd.docker.distribution.manifest.v2+json", "application/vnd.docker.distribution.manifest.list.v2+json")
	if err != nil {
		return fmt.Errorf("image : %w", err)
	}
	if code != http.StatusOK || fmt.Sprintf("sha256:%x", sha256.Sum256(b)) != digest {
		return fmt.Errorf("image absente du registre, ou d'un autre digest (code %d)", code)
	}
	return nil
}

// sansBundle : aucun referrer au format bundle. Mêlé aux attestations classiques, il les cache à cosign (sonde K6, K6 bis).
func (c *Collecte) sansBundle(ctx context.Context, ref string) error {
	_, digest, _ := strings.Cut(ref, "@")
	const index = "application/vnd.oci.image.index.v1+json"
	code, b, h, err := c.lire(ctx, ref, "referrers/"+digest, index)
	if err != nil {
		return fmt.Errorf("referrers : %w", err)
	}
	switch code {
	case http.StatusOK:
	case http.StatusNotFound: // sans l'API, cosign lit l'étiquette de repli : elle doit manquer aussi
		if code, _, _, err := c.lire(ctx, ref, "manifests/"+strings.Replace(digest, ":", "-", 1), index); err != nil || code != http.StatusNotFound {
			return fmt.Errorf("referrers : étiquette de repli, code %d %v", code, err)
		}
		return nil
	default:
		return fmt.Errorf("referrers : code %d", code)
	}
	var i struct {
		Manifests []struct {
			ArtifactType string `json:"artifactType"`
			Digest       string `json:"digest"`
		} `json:"manifests"`
	}
	if err := json.Unmarshal(b, &i); err != nil {
		return fmt.Errorf("referrers : %w", err)
	}
	if h.Get("Link") != "" {
		return errors.New("referrers : liste sur plusieurs pages")
	}
	for _, m := range i.Manifests {
		if strings.HasPrefix(m.ArtifactType, "application/vnd.dev.sigstore.bundle") {
			return fmt.Errorf("bundle %.19s à côté des attestations : il les cacherait", m.Digest)
		}
	}
	return nil
}

// signatures : celles de l'image même. Une attestation ne passe pas pour une signature.
func (c *Collecte) signatures(ctx context.Context, ref string) ([]string, string, error) {
	s, e, ok, err := c.lancer(ctx, "verify", ref)
	if err != nil {
		return nil, "", err
	}
	if !ok {
		if m := reRien.FindString(e); m != "" && len(bytes.TrimSpace(s)) == 0 {
			return nil, m, nil
		}
		return nil, "", fmt.Errorf("cosign verify : %.200s", derniere(e))
	}
	var l []struct {
		Critical struct {
			Type  string `json:"type"`
			Image struct {
				Digest string `json:"docker-manifest-digest"`
			} `json:"image"`
			Identity struct {
				Reference string `json:"docker-reference"`
			} `json:"identity"`
		} `json:"critical"`
	}
	if err := json.Unmarshal(s, &l); err != nil || len(l) == 0 {
		return nil, "", fmt.Errorf("cosign verify : sortie illisible %v", err)
	}
	_, digest, _ := strings.Cut(ref, "@")
	r := []string{}
	for _, x := range l {
		if x.Critical.Type != typeImage || x.Critical.Image.Digest != digest {
			return nil, "", fmt.Errorf("signature d'un autre genre (%.80q) ou d'un autre digest", x.Critical.Type)
		}
		r = append(r, x.Critical.Identity.Reference+"@"+digest)
	}
	return r, "", nil
}

// attestations : toutes celles que la clé a signées, quel que soit leur type. Le contrôle des sujets de cosign est coupé : il tait sans
// erreur ce qu'il ne sait pas lire, et une attestation tue peut être la plus récente ; le sujet est contrôlé par lireProvenance, où un
// écart est une panne. Un premier appel, sur un type qui n'existe pas, donne la
// liste des types ; un appel par type ; le compte doit tomber juste.
func (c *Collecte) attestations(ctx context.Context, ref string) ([]attestation, string, error) {
	s, e, ok, err := c.lancer(ctx, "verify-attestation", ref, sansSujets, "--type", typeAucun)
	if err != nil {
		return nil, "", err
	}
	m := reTypes.FindStringSubmatch(e)
	if ok || len(bytes.TrimSpace(s)) != 0 || m == nil {
		if r := reRien.FindString(e); r != "" && !ok {
			return nil, r, nil
		}
		return nil, "", fmt.Errorf("cosign verify-attestation : %.200s", derniere(e))
	}
	n := map[string]int{}
	for _, t := range strings.Split(strings.TrimSpace(m[1]), ",") {
		n[t]++
	}
	types := []string{}
	for t := range n {
		if t == "" {
			return nil, "", errors.New("attestation sans type lisible")
		}
		types = append(types, t)
	}
	slices.Sort(types)
	l := []attestation{}
	for _, t := range types {
		s, e, ok, err := c.lancer(ctx, "verify-attestation", ref, sansSujets, "--type", t)
		if err != nil {
			return nil, "", err
		}
		if !ok {
			return nil, "", fmt.Errorf("cosign verify-attestation, type %.80q : %.200s", t, derniere(e))
		}
		vues := 0
		for _, x := range bytes.Split(bytes.TrimSpace(s), []byte("\n")) {
			a, err := enveloppe(x, t)
			if err != nil {
				return nil, "", err
			}
			l = append(l, a)
			vues++
		}
		if vues != n[t] {
			return nil, "", fmt.Errorf("%d attestation(s) de type %.80q rendues, %d annoncées", vues, t, n[t])
		}
	}
	return l, "", nil
}

// enveloppe : une ligne de cosign. La clé exacte predicateType, que les règles lisent, porte bien le type que cosign a lu sans tenir
// compte de la casse.
func enveloppe(ligne []byte, t string) (attestation, error) {
	var v struct {
		PayloadType string      `json:"payloadType"`
		Payload     string      `json:"payload"`
		Signatures  []signature `json:"signatures"`
	}
	if err := json.Unmarshal(ligne, &v); err != nil {
		return attestation{}, fmt.Errorf("enveloppe : %w", err)
	}
	b, err := base64.StdEncoding.DecodeString(v.Payload)
	if err != nil || v.PayloadType != typeEnveloppe || len(v.Signatures) == 0 {
		return attestation{}, fmt.Errorf("enveloppe illisible (%.60q, %d signature(s)) %v", v.PayloadType, len(v.Signatures), err)
	}
	var x any
	if err := lireUn(b, &x); err != nil || objet(x, "predicateType") != t {
		return attestation{}, fmt.Errorf("énoncé de type %.80q, %.80q demandé %v", objet(x, "predicateType"), t, err)
	}
	if t == typeV1 {
		if err := json.Unmarshal(b, new(provenanceV1)); err != nil {
			return attestation{}, fmt.Errorf("provenance illisible : %.200s", err)
		}
	}
	return attestation{b, Attestee{t, v.Signatures}}, nil
}

func derniere(s string) string {
	for _, l := range strings.Split(s, "\n") {
		if strings.HasPrefix(l, "Error") {
			return l
		}
	}
	return strings.TrimSpace(s)
}

// collecter : l'entrée brute de l'image, et de toute fermeture que ses tâches disent avoir lue.
func (c *Collecte) collecter(ctx context.Context, image string, source map[string]map[string]string, heure string) (*Brut, []Attestee, []string, error) {
	r, vues, notes := &Brut{Horloge: heure, Signatures: []string{}, Enonces: []json.RawMessage{}, Fermetures: map[string][]json.RawMessage{}}, []Attestee{}, []string{}
	r.Appelant.Image, r.Appelant.Source = image, source
	noter := func(quoi, s string) {
		if s != "" {
			notes = append(notes, quoi+" : "+s)
		}
	}
	for _, f := range []func(context.Context, string) error{c.accessible, c.sansBundle} {
		if err := f(ctx, image); err != nil {
			return nil, nil, nil, err
		}
	}
	s, n, err := c.signatures(ctx, image)
	if err != nil {
		return nil, nil, nil, err
	}
	noter("signatures de l'image", n)
	r.Signatures = append(r.Signatures, s...)
	l, n, err := c.attestations(ctx, image)
	if err != nil {
		return nil, nil, nil, err
	}
	noter("attestations de l'image", n)
	for _, a := range l {
		r.Enonces, vues = append(r.Enonces, a.enonce), append(vues, a.vue)
	}
	refs, err := r.References()
	if err != nil {
		return nil, nil, nil, err
	}
	if len(refs) > maxReferences {
		return nil, nil, nil, fmt.Errorf("%d références à vérifier, %d au plus", len(refs), maxReferences)
	}
	for _, f := range refs {
		if err := c.sansBundle(ctx, f); err != nil {
			return nil, nil, nil, fmt.Errorf("%.120s : %w", f, err)
		}
		l, n, err := c.attestations(ctx, f)
		if err != nil {
			return nil, nil, nil, fmt.Errorf("%.120s : %w", f, err)
		}
		noter(f, n)
		for _, a := range l {
			r.Fermetures[f] = append(r.Fermetures[f], a.enonce)
		}
	}
	return r, vues, notes, nil
}
