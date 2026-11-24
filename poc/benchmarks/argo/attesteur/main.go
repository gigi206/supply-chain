package main

import (
	"context"
	"crypto/ecdsa"
	"encoding/base64"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"os"
	"os/signal"
	"syscall"
	"time"
)

const usage = `attesteur <commande> [options]
  digest  -modele f                                       digest canonique d'un WorkflowTemplate, pour la liste revue
  relire  -config f -modele f                             contrôle d'un modèle avant revue (code 1 si un point est interdit)
  enonce  -config f -workflow f -modele f -pods f -sortie d  énoncés et PAE, sans clé ni réseau (bancs)
  bundle  -cle f -charge f -signature f                   bundle Sigstore v0.3, si la signature se vérifie
  boucle  -config f -cle f …                              réconciliation dans le cluster
`

func main() {
	if len(os.Args) < 2 {
		fmt.Fprint(os.Stderr, usage)
		os.Exit(2)
	}
	fs := flag.NewFlagSet(os.Args[1], flag.ExitOnError)
	config, modele, workflow, pods := fs.String("config", "", ""), fs.String("modele", "", ""), fs.String("workflow", "", ""), fs.String("pods", "", "")
	sortie, cle, charge, signature := fs.String("sortie", "", ""), fs.String("cle", "", ""), fs.String("charge", "", ""), fs.String("signature", "", "")
	api, apiCA, apiJeton := fs.String("api", "https://kubernetes.default.svc", ""), fs.String("api-ca", "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt", ""), fs.String("api-jeton", "/var/run/secrets/kubernetes.io/serviceaccount/token", "")
	bao, baoCA, baoJWT, baoRole, baoCle := fs.String("bao", "", ""), fs.String("bao-ca", "", ""), fs.String("bao-jwt", "", ""), fs.String("bao-role", "argo-attesteur", ""), fs.String("bao-cle", "argo-provenance", "")
	regCA, regAuth, regHTTP := fs.String("registre-ca", "", ""), fs.String("registre-auth", "", "fichier utilisateur:mot de passe"), fs.Bool("registre-http", false, "banc local seulement")
	periode, unSeul := fs.Duration("periode", 30*time.Second, ""), fs.Bool("une-fois", false, "")
	fs.Parse(os.Args[2:])

	var err error
	switch os.Args[1] {
	case "digest":
		var md Modele
		if err = lireFichier(*modele, &md); err == nil {
			var d string
			if d, err = digestSpec(md.Spec); err == nil {
				fmt.Println(d)
			}
		}
	case "relire":
		err = cmdRelire(*config, *modele)
	case "enonce":
		err = cmdEnonce(*config, *workflow, *modele, *pods, *sortie)
	case "bundle":
		err = cmdBundle(*cle, *charge, *signature)
	case "boucle":
		ctx, arret := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt)
		defer arret()
		var a *attesteur
		if a, err = nouvelAttesteur(*config, *cle, *api, *apiCA, *apiJeton, *bao, *baoCA, *baoJWT, *baoRole, *baoCle, *regCA, *regAuth, *regHTTP); err == nil {
			err = a.boucle(ctx, *periode, *unSeul)
		}
	default:
		fmt.Fprint(os.Stderr, usage)
		os.Exit(2)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "KO  ", err)
		os.Exit(1)
	}
}

func lireFichier(chemin string, v any) error {
	f, err := os.Open(chemin)
	if err != nil {
		return err
	}
	defer f.Close()
	return decoder(f, v)
}

type listePods struct {
	Items []Pod `json:"items"`
}

func cmdRelire(config, modele string) error {
	c, err := lireConfig(config)
	if err != nil {
		return err
	}
	var md Modele
	if err := lireFichier(modele, &md); err != nil {
		return err
	}
	l := Relire(&md, c)
	for _, x := range l {
		fmt.Println("KO  ", x)
	}
	d, err := digestSpec(md.Spec)
	if err != nil {
		return err
	}
	fmt.Printf("%s %s : %d point(s) interdit(s)\n", md.Metadata.Name, d, len(l))
	if len(l) > 0 {
		return fmt.Errorf("modèle non admissible")
	}
	return nil
}

func cmdEnonce(config, workflow, modele, pods, sortie string) error {
	c, err := lireConfig(config)
	if err != nil {
		return err
	}
	var wf Workflow
	var md Modele
	var lp listePods
	if err := errors.Join(lireFichier(workflow, &wf), lireFichier(modele, &md), lireFichier(pods, &lp)); err != nil {
		return err
	}
	k, err := Evaluer(c, &wf, &md, lp.Items)
	if err != nil {
		return err
	}
	for nom, e := range map[string]Enonce{"provenance": k.Provenance, "signature": k.Signature} {
		b, err := json.Marshal(e)
		if err != nil {
			return err
		}
		if err := errors.Join(os.WriteFile(sortie+"/"+nom+".json", b, 0o600), os.WriteFile(sortie+"/"+nom+".pae", pae(b), 0o600)); err != nil {
			return err
		}
	}
	fmt.Printf("ENONCE|%s|%s@%s\n", k.Invocation, k.Depot, k.Digest)
	return nil
}

func cmdBundle(cle, charge, signature string) error {
	k, err := lireClePublique(cle)
	if err != nil {
		return err
	}
	c, err1 := os.ReadFile(charge)
	s, err2 := os.ReadFile(signature)
	if err := errors.Join(err1, err2); err != nil {
		return err
	}
	b, err := assembler(k, c, s)
	if err != nil {
		return err
	}
	_, err = os.Stdout.Write(b)
	return err
}

type signataire interface {
	Signer(context.Context, []byte) ([]byte, error)
}

type attesteur struct {
	c   *Config
	k   *ecdsa.PublicKey
	api *API
	s   signataire
	r   *Registre
	dit map[string]bool // un refus par exécution et par motif n'est journalisé qu'une fois
}

func nouvelAttesteur(config, cle, api, apiCA, apiJeton, bao, baoCA, baoJWT, baoRole, baoCle, regCA, regAuth string, regHTTP bool) (*attesteur, error) {
	c, err := lireConfig(config)
	if err != nil {
		return nil, err
	}
	k, err := lireClePublique(cle)
	if err != nil {
		return nil, err
	}
	ca, err1 := clientHTTP(apiCA)
	cb, err2 := clientHTTP(baoCA)
	cr, err3 := clientHTTP(regCA)
	if err := errors.Join(err1, err2, err3); err != nil {
		return nil, err
	}
	r := &Registre{cl: cr, schema: "https"}
	if regHTTP {
		r.schema = "http"
	}
	if regAuth != "" {
		b, err := os.ReadFile(regAuth)
		if err != nil {
			return nil, err
		}
		r.auth = "Basic " + base64.StdEncoding.EncodeToString(b)
	}
	return &attesteur{c, k, &API{ca, api, apiJeton}, &Transit{cb, bao, "jwt", baoRole, baoCle, baoJWT}, r, map[string]bool{}}, nil
}

func (a *attesteur) boucle(ctx context.Context, periode time.Duration, unSeul bool) error {
	for {
		err := a.passage(ctx)
		if unSeul {
			return err
		}
		if err != nil {
			fmt.Println("ECHEC|passage|" + err.Error())
		}
		select {
		case <-ctx.Done():
			return nil
		case <-time.After(periode):
		}
	}
}

// passage : chaque Workflow terminé de l'espace de build est jugé. Un refus n'arrête pas le parcours ; une panne (API,
// OpenBao, registre) non plus, et le passage suivant reprend.
func (a *attesteur) passage(ctx context.Context) error {
	base := "/apis/argoproj.io/v1alpha1/namespaces/" + a.c.Espace
	var lw struct {
		Items []Workflow `json:"items"`
	}
	if err := a.api.lire(ctx, base+"/workflows?labelSelector=workflows.argoproj.io%2Fcompleted%3Dtrue", &lw); err != nil {
		return err
	}
	var pannes error
	for i := range lw.Items {
		wf := &lw.Items[i]
		// Les éléments d'une liste n'ont ni apiVersion ni kind : le chemin d'API les fixe.
		wf.APIVersion, wf.Kind = "argoproj.io/v1alpha1", "Workflow"
		err := a.unWorkflow(ctx, base, wf)
		var rf *Refus
		if errors.As(err, &rf) {
			if c := wf.Metadata.UID + "|" + rf.Error(); !a.dit[c] {
				a.dit[c] = true
				fmt.Printf("REFUS|%s|%s|%s|%s\n", wf.Metadata.Name, wf.Metadata.UID, rf.Code, rf.Motif)
			}
		} else if err != nil {
			fmt.Printf("ECHEC|%s|%s\n", wf.Metadata.Name, err)
			pannes = errors.Join(pannes, err)
		}
	}
	return pannes
}

func (a *attesteur) unWorkflow(ctx context.Context, base string, wf *Workflow) error {
	nom, _, err := specSoumise(wf.Spec)
	if err != nil {
		return err
	}
	if _, ok := a.c.Modeles[nom]; !ok {
		return refus("modele", "%q absent de la liste revue", nom)
	}
	var md Modele
	if err := a.api.lire(ctx, base+"/workflowtemplates/"+nom, &md); errors.Is(err, errAbsent) {
		return refus("modele", "%q absent de l'API", nom)
	} else if err != nil {
		return err
	}
	var lp listePods
	if err := a.api.lire(ctx, "/api/v1/namespaces/"+a.c.Espace+"/pods", &lp); err != nil {
		return err
	}
	k, err := Evaluer(a.c, wf, &md, lp.Items)
	if err != nil {
		return err
	}
	img, err := a.r.Image(ctx, k.Depot, k.Digest)
	if err != nil {
		return err
	}
	for _, e := range []Enonce{k.Signature, k.Provenance} { // la provenance en dernier : sa présence dit que tout est publié
		charge, err := json.Marshal(e)
		if err != nil {
			return err
		}
		deja, err := a.r.Deja(ctx, k.Depot, k.Digest, a.k, charge)
		if err != nil || deja {
			if err != nil {
				return err
			}
			continue
		}
		sig, err := a.s.Signer(ctx, pae(charge))
		if err != nil {
			return err
		}
		b, err := assembler(a.k, charge, sig)
		if err != nil {
			return err
		}
		d, err := a.r.Publier(ctx, k.Depot, img, e.PredicateType, wf.Status.FinishedAt, b)
		if err != nil {
			return err
		}
		fmt.Printf("ATTESTE|%s|%s@%s|%s|referrer %s\n", k.Invocation, k.Depot, k.Digest, e.PredicateType, d)
	}
	return nil
}
