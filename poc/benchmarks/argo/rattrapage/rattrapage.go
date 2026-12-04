// Banc Argo, jalon 1b de l'ADR 0008 : rattrapage adapté à Argo, à sec, jamais déployé. Repris du rattrapage de la 08 (J6,
// poc/bricks/08-trust-plane/politique/rattrapage/main.go, inchangé) : chaque passage lit la tête de la branche dans Forgejo
// (lecture anonyme, CA du PoC) et, si le Workflow <prefixe>-<commit> n'existe pas dans l'espace des builds, le crée.
//
// Différences avec la 08 :
//   - pas de TriggerTemplate : l'objet est écrit ici, réduit à ce que la règle argo-workflows du banc accepte
//     (workflowTemplateRef.name, arguments.parameters depot et commit), sans ttlStrategy ni generateName ;
//   - pas de TTL : le Workflow reste, et le passage suivant le trouve (PRESENT), quelle que soit sa phase. Un Workflow
//     effacé serait recréé : le rattrapage ne voit pas « attesté », il voit un Workflow par son nom (limite du README) ;
//   - un Workflow présent sous ce nom, mais d'une autre spec, rend KO sans création ;
//   - le nom compte au plus 52 caractères (reNom de l'attesteur), donc un préfixe de 11 caractères au plus.
//
// Sorties : JOINT, TETE, puis PRESENT, CREE ou DEJA (créé entre-temps, 409) ; toute autre issue : KO, sans création.
package main

import (
	"bytes"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"reflect"
	"regexp"
	"strings"
	"time"
)

const (
	label   = "poc.test/declencheur"
	argo    = "/apis/argoproj.io/v1alpha1/namespaces/"
	plafond = 1 << 20
	maxNom  = 52 // reNom de l'attesteur (config.go)
)

var (
	reCommit = regexp.MustCompile(`\A[0-9a-f]{40}\z`)
	reURL    = regexp.MustCompile(`\Ahttps://[A-Za-z0-9.:/_-]+\.git\z`)
	reDNS    = regexp.MustCompile(`\A[a-z0-9]([-a-z0-9]*[a-z0-9])?\z`)
)

type reglages struct {
	Forgejo, CAForgejo, Depot, Branche string
	Modele, Espace, Prefixe            string
	API                                string // https://hôte:port
	Compte                             string // dossier du jeton projeté : token et ca.crt
	Essais                             int
	Pause                              time.Duration
}

type echec string

func (e echec) Error() string { return string(e) }

func ko(format string, a ...any) error { return echec(fmt.Sprintf(format, a...)) }

// Un client par destination : chacun n'accepte que sa CA, ne suit aucune redirection et ignore les proxys.
func client(ca string) (*http.Client, error) {
	pem, err := os.ReadFile(ca)
	if err != nil {
		return nil, ko("CA %s : %v", ca, err)
	}
	racines := x509.NewCertPool()
	if !racines.AppendCertsFromPEM(pem) {
		return nil, ko("CA %s illisible", ca)
	}
	return &http.Client{
		Timeout:       10 * time.Second,
		Transport:     &http.Transport{TLSClientConfig: &tls.Config{RootCAs: racines, MinVersion: tls.VersionTLS12}},
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}, nil
}

type serveur struct {
	c     *http.Client
	base  string
	jeton string // vide pour Forgejo
}

func (s serveur) appel(methode, chemin string, corps []byte) (int, []byte, error) {
	req, err := http.NewRequest(methode, s.base+chemin, bytes.NewReader(corps))
	if err != nil {
		return 0, nil, err
	}
	req.Header.Set("Accept", "application/json")
	if corps != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if s.jeton != "" {
		req.Header.Set("Authorization", "Bearer "+s.jeton)
	}
	rep, err := s.c.Do(req)
	if err != nil {
		return 0, nil, err
	}
	defer rep.Body.Close()
	b, err := io.ReadAll(io.LimitReader(rep.Body, plafond))
	return rep.StatusCode, b, err
}

func lire(s serveur, chemin string, v any) error {
	code, b, err := s.appel(http.MethodGet, chemin, nil)
	if err != nil || code != http.StatusOK {
		return ko("GET %s : %d %v %.160s", chemin, code, err, b)
	}
	if err := json.Unmarshal(b, v); err != nil {
		return ko("GET %s : %v", chemin, err)
	}
	return nil
}

type parametre struct {
	Name  string `json:"name"`
	Value string `json:"value"`
}

type specWF struct {
	WorkflowTemplateRef struct {
		Name string `json:"name"`
	} `json:"workflowTemplateRef"`
	Arguments struct {
		Parameters []parametre `json:"parameters"`
	} `json:"arguments"`
}

type workflow struct {
	APIVersion string `json:"apiVersion"`
	Kind       string `json:"kind"`
	Metadata   struct {
		Name      string            `json:"name"`
		Namespace string            `json:"namespace"`
		Labels    map[string]string `json:"labels"`
	} `json:"metadata"`
	Spec specWF `json:"spec"`
}

// La spec que la règle argo-workflows accepte, et rien d'autre : le modèle revu par son nom, depot et commit.
func attendue(modele, depot, commit string) specWF {
	var s specWF
	s.WorkflowTemplateRef.Name = modele
	s.Arguments.Parameters = []parametre{{"depot", depot}, {"commit", commit}}
	return s
}

func corps(r reglages, nom, depot, commit string) ([]byte, error) {
	w := workflow{APIVersion: "argoproj.io/v1alpha1", Kind: "Workflow", Spec: attendue(r.Modele, depot, commit)}
	w.Metadata.Name, w.Metadata.Namespace, w.Metadata.Labels = nom, r.Espace, map[string]string{label: "rattrapage"}
	return json.Marshal(w)
}

// Comparaison stricte de la spec lue avec la spec attendue : un champ de plus ou de moins la rend différente.
func memeSpec(brut json.RawMessage, s specWF) bool {
	var a, b any
	x, err := json.Marshal(s)
	if err != nil || json.Unmarshal(brut, &a) != nil || json.Unmarshal(x, &b) != nil {
		return false
	}
	return reflect.DeepEqual(a, b)
}

// passage : un passage du rattrapage. Les lignes vont sur out ; une erreur vaut KO, et aucune création n'a réussi.
func passage(r reglages, out io.Writer) error {
	if !reDNS.MatchString(r.Prefixe) || len(r.Prefixe)+1+40 > maxNom {
		return ko("préfixe %q : invalide, ou nom de plus de %d caractères", r.Prefixe, maxNom)
	}
	if !reDNS.MatchString(r.Modele) || !reDNS.MatchString(r.Espace) || r.Essais < 1 {
		return ko("modèle %q, espace %q, essais %d", r.Modele, r.Espace, r.Essais)
	}
	jeton, err := os.ReadFile(filepath.Join(r.Compte, "token"))
	if err != nil || strings.TrimSpace(string(jeton)) == "" {
		return ko("jeton du compte de service : %v", err)
	}
	cf, err := client(r.CAForgejo)
	if err != nil {
		return err
	}
	ca, err := client(filepath.Join(r.Compte, "ca.crt"))
	if err != nil {
		return err
	}
	forgejo := serveur{cf, r.Forgejo, ""}
	api := serveur{ca, r.API, strings.TrimSpace(string(jeton))}

	for n := 1; ; n++ {
		a, _, e1 := forgejo.appel(http.MethodGet, "/api/v1/version", nil)
		b, _, e2 := api.appel(http.MethodGet, "/version", nil)
		if e1 == nil && e2 == nil && a == http.StatusOK && b == http.StatusOK {
			fmt.Fprintf(out, "JOINT|Forgejo et API, essai %d\n", n)
			break
		}
		if n >= r.Essais {
			return ko("Forgejo (%d %v) ou API (%d %v) injoignable", a, e1, b, e2)
		}
		time.Sleep(r.Pause)
	}

	var d struct {
		FullName string `json:"full_name"`
		CloneURL string `json:"clone_url"`
	}
	if err := lire(forgejo, "/api/v1/repos/"+r.Depot, &d); err != nil {
		return err
	}
	if d.FullName != r.Depot || !reURL.MatchString(d.CloneURL) {
		return ko("dépôt %q, clone_url %q", d.FullName, d.CloneURL)
	}
	var br struct {
		Name   string `json:"name"`
		Commit struct {
			ID string `json:"id"`
		} `json:"commit"`
	}
	if err := lire(forgejo, "/api/v1/repos/"+r.Depot+"/branches/"+r.Branche, &br); err != nil {
		return err
	}
	commit := br.Commit.ID
	if br.Name != r.Branche || !reCommit.MatchString(commit) {
		return ko("branche %q, commit %q", br.Name, commit)
	}
	fmt.Fprintf(out, "TETE|%s|%s|%s\n", r.Depot, r.Branche, commit)

	nom := r.Prefixe + "-" + commit
	chemin := argo + r.Espace + "/workflows"
	code, b, err := api.appel(http.MethodGet, chemin+"/"+nom, nil)
	switch {
	case err == nil && code == http.StatusOK:
		var w struct {
			Spec   json.RawMessage `json:"spec"`
			Status struct {
				Phase string `json:"phase"`
			} `json:"status"`
		}
		if json.Unmarshal(b, &w) != nil || !memeSpec(w.Spec, attendue(r.Modele, d.CloneURL, commit)) {
			return ko("%s/%s présent, d'une autre spec : %.200s", r.Espace, nom, w.Spec)
		}
		phase := w.Status.Phase
		if phase == "" {
			phase = "sans statut"
		}
		fmt.Fprintf(out, "PRESENT|%s/%s|%s\n", r.Espace, nom, phase)
		return nil
	case err != nil || code != http.StatusNotFound:
		return ko("GET workflow %s : %d %v %.160s", nom, code, err, b)
	}
	c, err := corps(r, nom, d.CloneURL, commit)
	if err != nil {
		return ko("Workflow : %v", err)
	}
	code, b, err = api.appel(http.MethodPost, chemin, c)
	switch {
	case err == nil && code == http.StatusCreated:
		fmt.Fprintf(out, "CREE|%s/%s|commit %s|depot %s\n", r.Espace, nom, commit, d.CloneURL)
	case err == nil && code == http.StatusConflict:
		fmt.Fprintf(out, "DEJA|%s/%s|créé entre-temps (409)\n", r.Espace, nom)
	default:
		return ko("création de %s : %d %v %.300s", nom, code, err, b)
	}
	return nil
}
