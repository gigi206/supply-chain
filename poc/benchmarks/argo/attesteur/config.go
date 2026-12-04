package main

import (
	"fmt"
	"os"
	"regexp"
	"strings"
)

// Config : liste revue. Elle vit hors de l'espace de build et tient lieu de trusted_task.
type Config struct {
	Constructeur     string                  `json:"constructeur"`
	TypeConstruction string                  `json:"typeConstruction"`
	Cluster          string                  `json:"cluster"`
	Espace           string                  `json:"espace"`
	VersionArgo      string                  `json:"versionArgo"`
	ImageExecuteur   string                  `json:"imageExecuteur"` // épinglée par digest
	CompteBuild      string                  `json:"compteBuild"`
	Modeles          map[string]ConfigModele `json:"modeles"`
}

type ConfigModele struct {
	SpecSha256 string            `json:"specSha256"`
	DepotImage string            `json:"depotImage"` // nom du sujet : jamais lu dans le build
	Parametres map[string]string `json:"parametres"` // nom → expression régulière complète
	Source     struct {
		Depot  string `json:"depot"`
		Commit string `json:"commit"`
	} `json:"source"`
	Publication string                 `json:"publication"` // étape dont le message de fin porte le digest
	Etapes      map[string]ConfigEtape `json:"etapes"`      // étapes attendues, ni plus ni moins
	Secret      *ConfigSecret          `json:"secret"`      // seul volume secret admis, dans la seule étape de publication (D11)
	exprs       map[string]*regexp.Regexp
}

type ConfigEtape struct {
	RuntimeClass string   `json:"runtimeClass"`
	Privilegie   bool     `json:"privilegie"` // admis seulement avec runtimeClass
	Entrees      []string `json:"entrees"`    // variables qui passent une référence épinglée à l'étape, dans l'ordre de l'énoncé
}

type ConfigSecret struct {
	Volume     string `json:"volume"`
	SecretName string `json:"secretName"`
}

var (
	reNom    = regexp.MustCompile(`\A[a-z0-9]([-a-z0-9]{0,50}[a-z0-9])?\z`)
	reUID    = regexp.MustCompile(`\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z`)
	reHex64  = regexp.MustCompile(`\A[0-9a-f]{64}\z`)
	reDigest = regexp.MustCompile(`\Asha256:[0-9a-f]{64}\z`)
	reImage  = regexp.MustCompile(`\A[a-z0-9.:/_-]+@sha256:[0-9a-f]{64}\z`)
)

func lireConfig(chemin string) (*Config, error) {
	f, err := os.Open(chemin)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	c := &Config{}
	if err := decoder(f, c); err != nil {
		return nil, err
	}
	return c, c.preparer()
}

func (c *Config) preparer() error {
	for n, v := range map[string]string{"constructeur": c.Constructeur, "typeConstruction": c.TypeConstruction, "cluster": c.Cluster,
		"espace": c.Espace, "versionArgo": c.VersionArgo, "compteBuild": c.CompteBuild} {
		if v == "" {
			return fmt.Errorf("configuration : %s vide", n)
		}
	}
	if !reImage.MatchString(c.ImageExecuteur) {
		return fmt.Errorf("configuration : imageExecuteur sans digest")
	}
	if len(c.Modeles) == 0 {
		return fmt.Errorf("configuration : aucun modèle revu")
	}
	for nom, m := range c.Modeles {
		if !reHex64.MatchString(m.SpecSha256) || m.DepotImage == "" {
			return fmt.Errorf("modèle %s : specSha256 ou depotImage absent", nom)
		}
		if _, ok := m.Etapes[m.Publication]; !ok {
			return fmt.Errorf("modèle %s : étape de publication %q absente", nom, m.Publication)
		}
		m.exprs = map[string]*regexp.Regexp{}
		for p, e := range m.Parametres {
			r, err := regexp.Compile(`\A(?:` + e + `)\z`)
			if err != nil {
				return fmt.Errorf("modèle %s, paramètre %s : %v", nom, p, err)
			}
			m.exprs[p] = r
		}
		for _, p := range []string{m.Source.Depot, m.Source.Commit} {
			if _, ok := m.Parametres[p]; !ok {
				return fmt.Errorf("modèle %s : paramètre de source %q absent", nom, p)
			}
		}
		for e, x := range m.Etapes {
			if x.Privilegie && x.RuntimeClass == "" {
				return fmt.Errorf("modèle %s, étape %s : privilégiée sans runtimeClass", nom, e)
			}
			// Les noms réservés échappent à la comparaison avec le gabarit (envDuGabarit) : jamais une entrée.
			vues := map[string]bool{}
			for _, v := range x.Entrees {
				if v == "" || strings.HasPrefix(v, "ARGO_") || v == "TRACEPARENT" || v == "TRACESTATE" || vues[v] {
					return fmt.Errorf("modèle %s, étape %s : entrée %q vide, réservée ou en double", nom, e, v)
				}
				vues[v] = true
			}
		}
		if s := m.Secret; s != nil && (s.Volume == "" || s.SecretName == "" || m.Etapes[m.Publication].Privilegie) {
			return fmt.Errorf("modèle %s : secret incomplet, ou étape de publication privilégiée", nom)
		}
		c.Modeles[nom] = m
	}
	return nil
}
