package main

import (
	"encoding/json"
	"encoding/pem"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"
)

const (
	comA   = "6391fd437f26696847041be3226bbbf633f55a2f"
	comB   = "b47e184245b0d245b7a0b9145135774965505442"
	cloneA = "https://sc-stockage.poc.test:3000/workspace/sample-app.git"
	jetonT = "jeton-de-test"
	chemWF = "/apis/argoproj.io/v1alpha1/namespaces/builds-argo/workflows"
)

// faux : un Forgejo et une API factices, en TLS (httptest). L'API garde les Workflows créés, comme un cluster sans TTL.
type faux struct {
	mu         sync.Mutex
	forgejo    *httptest.Server
	api        *httptest.Server
	tete       string
	nomBranche string
	depot      map[string]any    // réponse de /repos/<dépôt>
	objets     map[string][]byte // nom -> Workflow stocké
	posts      int               // POST reçus
	appels     int               // requêtes reçues, Forgejo et API
	forces     map[string]int    // "GET forgejo <chemin>", "GET api <chemin>", "POST api" -> code forcé
	brut       map[string]string // chemin Forgejo -> corps forcé
	redirige   map[string]string // chemin Forgejo -> redirection 302
}

func (f *faux) code(cle string) (int, bool) {
	c, ok := f.forces[cle]
	return c, ok
}

func ecrire(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func nouveauFaux(t *testing.T) (*faux, reglages) {
	t.Helper()
	f := &faux{tete: comA, nomBranche: "main", depot: map[string]any{"full_name": "workspace/sample-app", "clone_url": cloneA},
		objets: map[string][]byte{}, forces: map[string]int{}, brut: map[string]string{}, redirige: map[string]string{}}
	f.forgejo = httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, q *http.Request) {
		f.mu.Lock()
		defer f.mu.Unlock()
		f.appels++
		if c, ok := f.code("GET forgejo " + q.URL.Path); ok {
			ecrire(w, c, map[string]string{"message": "forcé"})
			return
		}
		if l, ok := f.redirige[q.URL.Path]; ok {
			http.Redirect(w, q, l, http.StatusFound)
			return
		}
		if b, ok := f.brut[q.URL.Path]; ok {
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(b))
			return
		}
		switch q.URL.Path {
		case "/api/v1/version":
			ecrire(w, http.StatusOK, map[string]string{"version": "15.0.11"})
		case "/api/v1/repos/workspace/sample-app":
			ecrire(w, http.StatusOK, f.depot)
		case "/api/v1/repos/workspace/sample-app/branches/main":
			ecrire(w, http.StatusOK, map[string]any{"name": f.nomBranche, "commit": map[string]string{"id": f.tete}})
		default:
			ecrire(w, http.StatusNotFound, map[string]string{"message": "absent"})
		}
	}))
	f.api = httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, q *http.Request) {
		f.mu.Lock()
		defer f.mu.Unlock()
		f.appels++
		if q.Header.Get("Authorization") != "Bearer "+jetonT {
			ecrire(w, http.StatusUnauthorized, nil)
			return
		}
		if q.Method == http.MethodGet && q.URL.Path == "/version" {
			if c, ok := f.code("GET api /version"); ok {
				ecrire(w, c, nil)
				return
			}
			ecrire(w, http.StatusOK, map[string]string{"gitVersion": "v1.34.0"})
			return
		}
		if q.Method == http.MethodGet && strings.HasPrefix(q.URL.Path, chemWF+"/") {
			if c, ok := f.code("GET api workflow"); ok {
				ecrire(w, c, nil)
				return
			}
			if b, ok := f.objets[strings.TrimPrefix(q.URL.Path, chemWF+"/")]; ok {
				w.WriteHeader(http.StatusOK)
				_, _ = w.Write(b)
				return
			}
			ecrire(w, http.StatusNotFound, nil)
			return
		}
		if q.Method == http.MethodPost && q.URL.Path == chemWF {
			f.posts++
			if c, ok := f.code("POST api"); ok {
				ecrire(w, c, nil)
				return
			}
			var o struct {
				Metadata struct {
					Name string `json:"name"`
				} `json:"metadata"`
			}
			b, err := io.ReadAll(q.Body)
			if err != nil || json.Unmarshal(b, &o) != nil || o.Metadata.Name == "" {
				ecrire(w, http.StatusBadRequest, nil)
				return
			}
			if _, ok := f.objets[o.Metadata.Name]; ok {
				ecrire(w, http.StatusConflict, nil)
				return
			}
			f.objets[o.Metadata.Name] = b
			w.WriteHeader(http.StatusCreated)
			_, _ = w.Write(b)
			return
		}
		ecrire(w, http.StatusNotFound, nil)
	}))
	t.Cleanup(func() { f.forgejo.Close(); f.api.Close() })
	d := t.TempDir()
	certificat := func(s *httptest.Server, p string) {
		if err := os.WriteFile(p, pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: s.Certificate().Raw}), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	certificat(f.forgejo, filepath.Join(d, "ca-forgejo.crt"))
	certificat(f.api, filepath.Join(d, "ca.crt"))
	if err := os.WriteFile(filepath.Join(d, "token"), []byte(jetonT+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	r := reglages{Forgejo: f.forgejo.URL, CAForgejo: filepath.Join(d, "ca-forgejo.crt"), Depot: "workspace/sample-app", Branche: "main",
		Modele: "sample-app-v1", Espace: "builds-argo", Prefixe: "sample-app", API: f.api.URL, Compte: d, Essais: 3, Pause: time.Millisecond}
	return f, r
}

func generique(t *testing.T, b []byte) any {
	t.Helper()
	var v any
	if err := json.Unmarshal(b, &v); err != nil {
		t.Fatalf("JSON illisible : %v : %.200s", err, b)
	}
	return v
}

func reference(t *testing.T) []byte {
	t.Helper()
	b, err := os.ReadFile("testdata/workflow.json")
	if err != nil {
		t.Fatal(err)
	}
	return b
}

// Workflow présent : le corps de référence, avec un statut éventuel.
func present(t *testing.T, corps []byte, phase string) []byte {
	t.Helper()
	var w map[string]any
	if err := json.Unmarshal(corps, &w); err != nil {
		t.Fatal(err)
	}
	if phase != "" {
		w["status"] = map[string]any{"phase": phase}
	}
	b, err := json.Marshal(w)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

// RT1 : le corps créé est exactement le fichier de référence.
func TestCorps(t *testing.T) {
	f, r := nouveauFaux(t)
	var out strings.Builder
	if err := passage(r, &out); err != nil {
		t.Fatal(err)
	}
	nom := "sample-app-" + comA
	if f.posts != 1 || len(f.objets) != 1 || f.objets[nom] == nil {
		t.Fatalf("créations : %d POST, objets %v", f.posts, len(f.objets))
	}
	if !reflect.DeepEqual(generique(t, f.objets[nom]), generique(t, reference(t))) {
		t.Fatalf("corps différent de testdata/workflow.json :\n%s", f.objets[nom])
	}
	if len(nom) != 51 {
		t.Fatalf("nom de %d caractères", len(nom))
	}
	l := strings.Split(strings.TrimSpace(out.String()), "\n")
	if len(l) != 3 || l[0] != "JOINT|Forgejo et API, essai 1" || l[1] != "TETE|workspace/sample-app|main|"+comA ||
		l[2] != "CREE|builds-argo/"+nom+"|commit "+comA+"|depot "+cloneA {
		t.Fatalf("sortie : %q", l)
	}
}

// RT2 : présent, quelle que soit sa phase, sans création.
func TestPresent(t *testing.T) {
	for _, phase := range []string{"Succeeded", "Failed", "Error", "Running", ""} {
		t.Run("phase "+phase, func(t *testing.T) {
			f, r := nouveauFaux(t)
			f.objets["sample-app-"+comA] = present(t, reference(t), phase)
			var out strings.Builder
			if err := passage(r, &out); err != nil {
				t.Fatal(err)
			}
			attendu := phase
			if attendu == "" {
				attendu = "sans statut"
			}
			if f.posts != 0 || !strings.HasSuffix(out.String(), "PRESENT|builds-argo/sample-app-"+comA+"|"+attendu+"\n") {
				t.Fatalf("%d POST ; sortie %q", f.posts, out.String())
			}
		})
	}
}

// RT3 : 409 à la création, DEJA et pas d'erreur.
func TestDeja(t *testing.T) {
	f, r := nouveauFaux(t)
	f.forces["POST api"] = http.StatusConflict
	var out strings.Builder
	if err := passage(r, &out); err != nil {
		t.Fatal(err)
	}
	if f.posts != 1 || len(f.objets) != 0 || !strings.HasSuffix(out.String(), "DEJA|builds-argo/sample-app-"+comA+"|créé entre-temps (409)\n") {
		t.Fatalf("%d POST ; sortie %q", f.posts, out.String())
	}
}

// RT4 : KO et aucune création. Les cas d'avant la lecture de la spec n'envoient aucun POST ; les deux échecs de POST n'en
// envoient qu'un, et rien n'est stocké. Le préfixe trop long est refusé avant toute requête.
func TestKO(t *testing.T) {
	autre := func(cle, val string) func(*testing.T, *faux, *reglages) {
		return func(t *testing.T, f *faux, _ *reglages) {
			var w map[string]any
			_ = json.Unmarshal(reference(t), &w)
			s := w["spec"].(map[string]any)
			switch cle {
			case "commit":
				s["arguments"].(map[string]any)["parameters"].([]any)[1].(map[string]any)["value"] = val
			case "modele":
				s["workflowTemplateRef"].(map[string]any)["name"] = val
			case "ttl":
				s["ttlStrategy"] = map[string]any{"secondsAfterCompletion": 86400}
			case "sans-arguments":
				delete(s, "arguments")
			case "depot":
				s["arguments"].(map[string]any)["parameters"].([]any)[0].(map[string]any)["value"] = val
			}
			b, _ := json.Marshal(w)
			f.objets["sample-app-"+comA] = b
		}
	}
	cas := []struct {
		nom       string
		prepare   func(*testing.T, *faux, *reglages)
		posts     int
		motif     string
		sansAppel bool
	}{
		{"Forgejo injoignable", func(_ *testing.T, f *faux, _ *reglages) { f.forgejo.Close() }, 0, "injoignable", false},
		{"API injoignable (503)", func(_ *testing.T, f *faux, _ *reglages) { f.forces["GET api /version"] = 503 }, 0, "injoignable", false},
		{"dépôt en 500", func(_ *testing.T, f *faux, _ *reglages) {
			f.forces["GET forgejo /api/v1/repos/workspace/sample-app"] = 500
		}, 0, "GET /api/v1/repos", false},
		{"dépôt illisible", func(_ *testing.T, f *faux, _ *reglages) { f.brut["/api/v1/repos/workspace/sample-app"] = "{" }, 0, "GET /api/v1/repos", false},
		{"dépôt redirigé (302 vers un dépôt valide)", func(_ *testing.T, f *faux, _ *reglages) {
			f.redirige["/api/v1/repos/workspace/sample-app"] = "/copie"
			f.brut["/copie"] = `{"full_name": "workspace/sample-app", "clone_url": "` + cloneA + `"}`
		}, 0, "302", false},
		{"autre dépôt", func(_ *testing.T, f *faux, _ *reglages) { f.depot["full_name"] = "workspace/autre" }, 0, "dépôt", false},
		{"clone_url sans .git", func(_ *testing.T, f *faux, _ *reglages) {
			f.depot["clone_url"] = "https://sc-stockage.poc.test:3000/workspace/sample-app"
		}, 0, "clone_url", false},
		{"clone_url en http", func(_ *testing.T, f *faux, _ *reglages) {
			f.depot["clone_url"] = "http://sc-stockage.poc.test:3000/workspace/sample-app.git"
		}, 0, "clone_url", false},
		{"branche en 500", func(_ *testing.T, f *faux, _ *reglages) {
			f.forces["GET forgejo /api/v1/repos/workspace/sample-app/branches/main"] = 500
		}, 0, "branches", false},
		{"autre branche", func(_ *testing.T, f *faux, _ *reglages) { f.nomBranche = "dev" }, 0, "branche", false},
		{"commit de 39 caractères", func(_ *testing.T, f *faux, _ *reglages) { f.tete = comA[:39] }, 0, "commit", false},
		{"commit en majuscules", func(_ *testing.T, f *faux, _ *reglages) { f.tete = strings.ToUpper(comA) }, 0, "commit", false},
		{"lecture du Workflow en 403", func(_ *testing.T, f *faux, _ *reglages) { f.forces["GET api workflow"] = 403 }, 0, "GET workflow", false},
		{"lecture du Workflow en 500", func(_ *testing.T, f *faux, _ *reglages) { f.forces["GET api workflow"] = 500 }, 0, "GET workflow", false},
		{"présent, autre commit", autre("commit", comB), 0, "autre spec", false},
		{"présent, autre modèle", autre("modele", "sample-app-v2"), 0, "autre spec", false},
		{"présent, autre dépôt", autre("depot", "https://sc-stockage.poc.test:3000/workspace/autre.git"), 0, "autre spec", false},
		{"présent, ttlStrategy en plus", autre("ttl", ""), 0, "autre spec", false},
		{"présent, sans arguments", autre("sans-arguments", ""), 0, "autre spec", false},
		{"présent, illisible", func(_ *testing.T, f *faux, _ *reglages) { f.objets["sample-app-"+comA] = []byte("{") }, 0, "autre spec", false},
		{"création en 500", func(_ *testing.T, f *faux, _ *reglages) { f.forces["POST api"] = 500 }, 1, "création", false},
		{"création en 403", func(_ *testing.T, f *faux, _ *reglages) { f.forces["POST api"] = 403 }, 1, "création", false},
		{"jeton vide", func(t *testing.T, _ *faux, r *reglages) {
			_ = os.WriteFile(filepath.Join(r.Compte, "token"), []byte("\n"), 0o600)
		}, 0, "jeton", true},
		{"CA de Forgejo absente", func(_ *testing.T, _ *faux, r *reglages) { r.CAForgejo = filepath.Join(r.Compte, "absente.crt") }, 0, "CA", true},
		{"CA de l'API illisible", func(t *testing.T, _ *faux, r *reglages) {
			_ = os.WriteFile(filepath.Join(r.Compte, "ca.crt"), []byte("x"), 0o600)
		}, 0, "illisible", true},
		{"préfixe trop long (nom de 54)", func(_ *testing.T, _ *faux, r *reglages) { r.Prefixe = "sample-app-v1" }, 0, "préfixe", true},
		{"préfixe de 12 (nom de 53)", func(_ *testing.T, _ *faux, r *reglages) { r.Prefixe = "sample-appli" }, 0, "préfixe", true},
		{"préfixe invalide", func(_ *testing.T, _ *faux, r *reglages) { r.Prefixe = "Sample" }, 0, "préfixe", true},
		{"modèle invalide", func(_ *testing.T, _ *faux, r *reglages) { r.Modele = "" }, 0, "modèle", true},
		{"espace invalide", func(_ *testing.T, _ *faux, r *reglages) { r.Espace = "builds_argo" }, 0, "espace", true},
		{"aucun essai", func(_ *testing.T, _ *faux, r *reglages) { r.Essais = 0 }, 0, "essais", true},
	}
	for _, c := range cas {
		t.Run(c.nom, func(t *testing.T) {
			f, r := nouveauFaux(t)
			c.prepare(t, f, &r)
			avant := len(f.objets)
			var out strings.Builder
			err := passage(r, &out)
			if err == nil || !strings.Contains(err.Error(), c.motif) {
				t.Fatalf("erreur %v, motif attendu %q ; sortie %q", err, c.motif, out.String())
			}
			if f.posts != c.posts || len(f.objets) != avant {
				t.Fatalf("%d POST (attendu %d), objets %d -> %d", f.posts, c.posts, avant, len(f.objets))
			}
			if c.sansAppel && f.appels != 0 {
				t.Fatalf("%d requêtes avant le refus", f.appels)
			}
		})
	}
}

// RT5 : 60 passages, tête A, puis B, puis A. Sans TTL : 2 créations. Témoin : chaque Workflow effacé 10 passages après sa
// création, comme le ferait un TTL.
func TestSimulation(t *testing.T) {
	jouer := func(t *testing.T, ttl int) ([]string, []string) {
		f, r := nouveauFaux(t)
		var creations, sorties []string
		cree := map[string]int{}
		for p := 1; p <= 60; p++ {
			switch {
			case p <= 20:
				f.tete = comA
			case p <= 40:
				f.tete = comB
			default:
				f.tete = comA
			}
			if ttl > 0 {
				for n, q := range cree {
					if p-q >= ttl {
						delete(f.objets, n)
						delete(cree, n)
					}
				}
			}
			var out strings.Builder
			if err := passage(r, &out); err != nil {
				t.Fatalf("passage %d : %v", p, err)
			}
			l := strings.Split(strings.TrimSpace(out.String()), "\n")
			d := l[len(l)-1]
			sorties = append(sorties, d[:strings.Index(d, "|")])
			if strings.HasPrefix(d, "CREE|") {
				creations = append(creations, fmt.Sprintf("%d:%s", p, f.tete[:8]))
				cree["sample-app-"+f.tete] = p
			}
		}
		return creations, sorties
	}
	c, s := jouer(t, 0)
	if !reflect.DeepEqual(c, []string{"1:6391fd43", "21:b47e1842"}) || s[40] != "PRESENT" {
		t.Fatalf("sans TTL : créations %v, passage 41 %s", c, s[40])
	}
	t.Logf("sans TTL : créations %v ; passage 41 : %s", c, s[40])
	c, _ = jouer(t, 10)
	recree := 0
	for _, x := range c[1:] {
		if strings.HasSuffix(x, ":6391fd43") {
			recree++
		}
	}
	if recree == 0 {
		t.Fatalf("témoin TTL : A jamais recréé : %v", c)
	}
	t.Logf("témoin TTL (10 passages) : %d créations %v", len(c), c)
}

func TestDepuisEnv(t *testing.T) {
	v := map[string]string{"FORGEJO": "https://sc-stockage.poc.test:3000", "CA_FORGEJO": "/etc/rattrapage/ca-poc.crt", "DEPOT": "workspace/sample-app",
		"BRANCHE": "main", "MODELE": "sample-app-v1", "ESPACE": "builds-argo", "PREFIXE": "sample-app",
		"KUBERNETES_SERVICE_HOST": "kubernetes.default.svc", "KUBERNETES_SERVICE_PORT": "443"}
	r, err := depuisEnv(func(k string) string { return v[k] })
	if err != nil || r.API != "https://kubernetes.default.svc:443" || r.Essais != 30 || r.Pause != time.Second || r.Prefixe != "sample-app" ||
		r.Compte != "/var/run/secrets/kubernetes.io/serviceaccount" {
		t.Fatalf("%+v %v", r, err)
	}
	for _, k := range []string{"FORGEJO", "PREFIXE", "MODELE", "KUBERNETES_SERVICE_PORT"} {
		w := map[string]string{}
		for a, b := range v {
			if a != k {
				w[a] = b
			}
		}
		if _, err := depuisEnv(func(x string) string { return w[x] }); err == nil || !strings.Contains(err.Error(), "absentes") {
			t.Fatalf("%s absente : %v", k, err)
		}
	}
}
