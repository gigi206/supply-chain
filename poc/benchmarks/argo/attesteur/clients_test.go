package main

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
)

type cle struct{ k *ecdsa.PrivateKey }

func (c cle) Signer(_ context.Context, m []byte) ([]byte, error) {
	h := sha256.Sum256(m)
	return ecdsa.SignASN1(rand.Reader, c.k, h[:])
}

func neuve(t *testing.T) cle {
	k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	return cle{k}
}

// registre : OCI minimal en mémoire (manifestes, blobs, referrers).
type registre struct {
	man, blobs map[string][]byte
	types      map[string]string
	renvoi     string // emplacement d'envoi forcé
	envois     int
}

func (r *registre) ServeHTTP(w http.ResponseWriter, q *http.Request) {
	p := strings.TrimPrefix(q.URL.Path, "/v2/builds/banc")
	corps, _ := io.ReadAll(q.Body)
	switch {
	case q.Method == "GET" && strings.HasPrefix(p, "/manifests/"):
		d := p[len("/manifests/"):]
		if b, ok := r.man[d]; ok {
			w.Header().Set("Content-Type", r.types[d])
			w.Write(b)
			return
		}
		w.WriteHeader(404)
	case q.Method == "GET" && strings.HasPrefix(p, "/referrers/"):
		ix := map[string]any{"schemaVersion": 2, "manifests": []any{}}
		for d, b := range r.man {
			var m manifeste
			if json.Unmarshal(b, &m) == nil && m.Subject != nil && m.Subject.Digest == p[len("/referrers/"):] {
				ix["manifests"] = append(ix["manifests"].([]any), descOCI{MediaType: typeManifeste, ArtifactType: m.ArtifactType, Digest: d, Annotations: m.Annotations})
			}
		}
		json.NewEncoder(w).Encode(ix)
	case q.Method == "GET" && strings.HasPrefix(p, "/blobs/"):
		w.Write(r.blobs[p[len("/blobs/"):]])
	case q.Method == "POST":
		r.envois++
		l := "/v2/builds/banc/blobs/uploads/1?etat=x"
		if r.renvoi != "" {
			l = r.renvoi
		}
		w.Header().Set("Location", l)
		w.WriteHeader(202)
	case q.Method == "PUT" && strings.HasPrefix(p, "/blobs/uploads/"):
		d := q.URL.Query().Get("digest")
		if d != "sha256:"+sha(corps) {
			w.WriteHeader(400)
			return
		}
		r.blobs[d] = corps
		w.WriteHeader(201)
	case q.Method == "PUT" && strings.HasPrefix(p, "/manifests/"):
		var m manifeste
		json.Unmarshal(corps, &m)
		r.man[p[len("/manifests/"):]], r.types[p[len("/manifests/"):]] = corps, typeManifeste
		if m.Subject != nil {
			w.Header().Set("OCI-Subject", m.Subject.Digest)
		}
		w.WriteHeader(201)
	default:
		w.WriteHeader(405)
	}
}

type montage struct {
	a   *attesteur
	r   *registre
	k   *cas
	cl  cle
	img []byte
}

// monter : API, registre et clé factices, autour du Workflow intègre.
func monter(t *testing.T) *montage {
	t.Helper()
	m := &montage{k: base(t), cl: neuve(t), img: []byte(`{"schemaVersion":2,"mediaType":"` + typeManifeste + `"}`)}
	m.r = &registre{man: map[string][]byte{}, blobs: map[string][]byte{}, types: map[string]string{}}
	d := "sha256:" + sha(m.img)
	m.r.man[d], m.r.types[d] = m.img, typeManifeste
	m.k.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = d
	sr := httptest.NewServer(m.r)
	t.Cleanup(sr.Close)
	depot := strings.TrimPrefix(sr.URL, "http://") + "/builds/banc"
	cm := m.k.c.Modeles["banc-v1"]
	cm.DepotImage = depot
	m.k.c.Modeles["banc-v1"] = cm
	sa := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, q *http.Request) {
		if q.Header.Get("Authorization") != "Bearer jeton-api" || q.Method != "GET" {
			w.WriteHeader(403)
			return
		}
		switch q.URL.Path {
		case "/apis/argoproj.io/v1alpha1/namespaces/builds/workflows":
			x := *m.k.wf
			x.APIVersion, x.Kind = "", "" // comme dans une vraie liste
			json.NewEncoder(w).Encode(map[string]any{"items": []any{x}})
		case "/apis/argoproj.io/v1alpha1/namespaces/builds/workflowtemplates/banc-v1":
			if m.k.md == nil {
				w.WriteHeader(404)
				return
			}
			json.NewEncoder(w).Encode(m.k.md)
		case "/api/v1/namespaces/builds/pods":
			json.NewEncoder(w).Encode(listePods{m.k.pods})
		default:
			w.WriteHeader(404)
		}
	}))
	t.Cleanup(sa.Close)
	j := t.TempDir() + "/jeton"
	os.WriteFile(j, []byte("jeton-api\n"), 0o600)
	cl, err := clientHTTP("")
	if err != nil {
		t.Fatal(err)
	}
	m.a = &attesteur{m.k.c, &m.cl.k.PublicKey, &API{cl, sa.URL, j}, m.cl, &Registre{cl: cl, schema: "http"}, map[string]bool{}}
	return m
}

func (m *montage) bundles() int { return len(m.r.man) - 1 }

func TestPassage(t *testing.T) {
	m := monter(t)
	for i := range 3 { // deuxième et troisième passages : rien de plus
		if err := m.a.passage(context.Background()); err != nil || m.bundles() != 2 {
			t.Fatalf("passage %d : %v, %d bundles", i, err, m.bundles())
		}
	}
	types := map[string]bool{}
	for _, b := range m.r.man {
		var x manifeste
		if json.Unmarshal(b, &x); x.Subject == nil {
			continue
		}
		c, err := ouvrir(&m.cl.k.PublicKey, m.r.blobs[x.Layers[0].Digest])
		if err != nil || x.Subject.Digest != "sha256:"+sha(m.img) {
			t.Fatal(err)
		}
		var e Enonce
		json.Unmarshal(c, &e)
		types[e.PredicateType] = true
		if e.Subject[0].Digest["sha256"] != sha(m.img) {
			t.Error("sujet")
		}
	}
	if !types[typeProvenance] || !types[typeSignature] {
		t.Fatalf("types %v", types)
	}
}

// PA10 : une provenance divergente au registre (même invocation, même version, fin du Workflow changée) donne un refus,
// journalisé, et aucun bundle de plus ; l'énoncé de signature, identique, est sauté.
func TestPassageDivergent(t *testing.T) {
	m := monter(t)
	if err := m.a.passage(context.Background()); err != nil || m.bundles() != 2 {
		t.Fatalf("premier passage : %v, %d bundles", err, m.bundles())
	}
	m.k.wf.Status.FinishedAt = "2026-11-24T10:02:00Z"
	if err := m.a.passage(context.Background()); err != nil || m.bundles() != 2 {
		t.Fatalf("second passage : %v, %d bundles", err, m.bundles())
	}
	vu := false
	for c := range m.a.dit {
		vu = vu || strings.Contains(c, "divergent :")
	}
	if !vu {
		t.Fatalf("refus divergent non journalisé : %v", m.a.dit)
	}
}

func TestRienSansCondition(t *testing.T) {
	l := map[string]func(*montage){
		"image absente du registre": func(m *montage) { delete(m.r.man, "sha256:"+sha(m.img)) },
		"image altérée au registre": func(m *montage) { m.r.man["sha256:"+sha(m.img)] = []byte("{}") },
		"modèle supprimé":           func(m *montage) { m.k.md = nil },
		"Workflow échoué":           func(m *montage) { m.k.wf.Status.Phase = "Failed" },
		"pods supprimés":            func(m *montage) { m.k.pods = nil },
		"clé signante étrangère":    func(m *montage) { m.a.s = neuve(t) },
		"API refusée":               func(m *montage) { os.WriteFile(m.a.api.jeton, []byte("autre"), 0o600) },
	}
	for nom, f := range l {
		t.Run(nom, func(t *testing.T) {
			m := monter(t)
			avant := len(m.r.man)
			f(m)
			if nom == "image absente du registre" {
				avant--
			}
			m.a.passage(context.Background())
			if len(m.r.man) != avant {
				t.Fatal("un bundle a été publié")
			}
		})
	}
}

// Un emplacement d'envoi vers un autre hôte ne doit pas emporter l'identifiant d'écriture.
func TestEnvoiAilleurs(t *testing.T) {
	for _, forme := range []string{"http:", ""} {
		vu := 0
		ailleurs := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, q *http.Request) { vu++; w.WriteHeader(201) }))
		m := monter(t)
		m.r.renvoi = forme + strings.TrimPrefix(ailleurs.URL, "http:") + "/v2/x"
		if err := m.a.passage(context.Background()); err == nil || vu != 0 || m.bundles() != 0 {
			t.Errorf("%q : %v, %d appels ailleurs, %d bundles", m.r.renvoi, err, vu, m.bundles())
		}
		ailleurs.Close()
	}
}

// Un referrer planté (mêmes annotations, clé étrangère, ou charge d'une autre exécution) n'empêche pas l'attestation.
func TestReferrerPlante(t *testing.T) {
	m := monter(t)
	k, err := Evaluer(m.k.c, m.k.wf, m.k.md, func() []Pod { return m.k.pods }())
	if err != nil {
		t.Fatal(err)
	}
	charge, _ := json.Marshal(k.Provenance)
	autre := neuve(t)
	sig, _ := autre.Signer(context.Background(), pae(charge))
	faux, err := assembler(&autre.k.PublicKey, charge, sig)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	img, err := m.a.r.Image(ctx, k.Depot, k.Digest)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := m.a.r.Publier(ctx, k.Depot, img, typeProvenance, "2026-11-24T10:01:00Z", faux); err != nil {
		t.Fatal(err)
	}
	if err := m.a.passage(ctx); err != nil || m.bundles() != 3 {
		t.Fatalf("%v, %d bundles", err, m.bundles())
	}
}

func TestTransit(t *testing.T) {
	c := neuve(t)
	revoque := false
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, q *http.Request) {
		var b map[string]string
		json.NewDecoder(q.Body).Decode(&b)
		switch q.URL.Path {
		case "/v1/auth/jwt/login":
			if b["role"] != "argo-attesteur" || b["jwt"] != "jwt" {
				w.WriteHeader(403)
				return
			}
			fmt.Fprint(w, `{"auth":{"client_token":"t"}}`)
		case "/v1/transit/sign/argo-provenance":
			if q.Header.Get("X-Vault-Token") != "t" || b["hash_algorithm"] != "sha2-256" || b["marshaling_algorithm"] != "asn1" {
				w.WriteHeader(403)
				return
			}
			m, _ := base64.StdEncoding.DecodeString(b["input"])
			sig, _ := c.Signer(q.Context(), m)
			fmt.Fprintf(w, `{"data":{"signature":"vault:v1:%s"}}`, base64.StdEncoding.EncodeToString(sig))
		case "/v1/auth/token/revoke-self":
			revoque = q.Header.Get("X-Vault-Token") == "t"
			w.WriteHeader(204)
		default:
			w.WriteHeader(404)
		}
	}))
	defer s.Close()
	j := t.TempDir() + "/jwt"
	os.WriteFile(j, []byte("jwt\n"), 0o600)
	cl, _ := clientHTTP("")
	tr := &Transit{cl, s.URL, "jwt", "argo-attesteur", "argo-provenance", j}
	sig, err := tr.Signer(context.Background(), pae([]byte("x")))
	if err != nil || !verifier(&c.k.PublicKey, []byte("x"), sig) || !revoque {
		t.Fatalf("%v, révoqué %v", err, revoque)
	}
	tr.role = "autre"
	if _, err := tr.Signer(context.Background(), pae([]byte("x"))); err == nil {
		t.Fatal("rôle étranger accepté")
	}
}

func TestBundle(t *testing.T) {
	a, b := neuve(t), neuve(t)
	charge := []byte(`{"a":1}`)
	sig, _ := a.Signer(context.Background(), pae(charge))
	x, err := assembler(&a.k.PublicKey, charge, sig)
	if err != nil {
		t.Fatal(err)
	}
	if c, err := ouvrir(&a.k.PublicKey, x); err != nil || !bytes.Equal(c, charge) {
		t.Fatal(err)
	}
	if _, err := ouvrir(&b.k.PublicKey, x); err == nil {
		t.Error("clé étrangère acceptée")
	}
	if _, err := assembler(&a.k.PublicKey, []byte(`{"a":2}`), sig); err == nil {
		t.Error("autre charge acceptée")
	}
	if _, err := assembler(&b.k.PublicKey, charge, sig); err == nil {
		t.Error("autre clé acceptée")
	}
}

// Une redirection ne doit pas emporter le jeton ailleurs.
func TestRedirection(t *testing.T) {
	vu := ""
	ailleurs := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, q *http.Request) { vu = q.Header.Get("Authorization") + q.URL.Path }))
	defer ailleurs.Close()
	s := httptest.NewServer(http.RedirectHandler(ailleurs.URL+"/volee", 307))
	defer s.Close()
	j := t.TempDir() + "/jeton"
	os.WriteFile(j, []byte("jeton"), 0o600)
	cl, _ := clientHTTP("")
	var v map[string]any
	if err := (&API{cl, s.URL, j}).lire(context.Background(), "/x", &v); err == nil || vu != "" {
		t.Fatalf("redirection suivie : %q", vu)
	}
}
