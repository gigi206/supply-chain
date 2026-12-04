package environnement

import (
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// Injection : ce qui a été réécrit.
type Injection struct {
	Fichier   string
	Remplaces int
}

// Injecter réécrit les verrous vers les archives de la fermeture, contrôlées avant. npm (package-lock.json,
// npm-shrinkwrap.json) : comme Hermeto 0.64.0 (javascript/npm/resolver.py, l. 208-209), chaque « resolved » d'une archive
// de la fermeture devient « file://<chemin> », integrity inchangée (npm la vérifie sur le fichier local) ; à la
// différence de Hermeto, les package.json des espaces de travail ne sont pas réécrits. yarn 1 (yarn.lock) : même
// réécriture, choix de l'outil (Hermeto sert yarn 1 par un miroir hors ligne : yarn_classic/main.py, l. 92). Les verrous sont réécrits sur place ;
// l'original est gardé à côté (« .avant-fermeture »).
func Injecter(sortie, src string, paquets []verrous.Paquet) ([]Injection, error) {
	sortie, err := filepath.Abs(sortie)
	if err != nil {
		return nil, err
	}
	fs, err := LireFermeture(sortie)
	if err != nil {
		return nil, err
	}
	locaux := map[string]string{} // adresse -> file://chemin
	for _, f := range fs {
		if !strings.HasPrefix(f.Chemin, "npm/") && !strings.HasPrefix(f.Chemin, "npm-url/") {
			continue
		}
		if _, err := recontroler(sortie, f); err != nil {
			return nil, err
		}
		locaux[f.URL] = "file://" + commun.Quote(filepath.Join(sortie, "deps", filepath.FromSlash(f.Chemin)), "/")
	}
	var r []Injection
	for _, p := range paquets {
		if p.Type != "npm" && p.Type != "yarn" {
			continue
		}
		base, err := commun.Dans(src, p.Chemin)
		if err != nil {
			return nil, err
		}
		switch p.Type {
		case "npm":
			f := filepath.Join(base, "npm-shrinkwrap.json")
			if !commun.EstFichier(f) {
				f = filepath.Join(base, "package-lock.json")
			}
			n, err := injecterPackageLock(f, locaux)
			if err != nil {
				return nil, err
			}
			r = append(r, Injection{f, n})
		case "yarn":
			f := filepath.Join(base, "yarn.lock")
			t, err := commun.Texte(f)
			if err != nil {
				return nil, err
			}
			if strings.Contains(t, "\n__metadata:") || strings.HasPrefix(t, "__metadata:") {
				return nil, commun.Refuser("yarn 2+ : injection non couverte (yarn vérifie le zip qu'il fabrique)")
			}
			n, err := injecterYarn1(f, t, locaux)
			if err != nil {
				return nil, err
			}
			r = append(r, Injection{f, n})
		}
	}
	return r, nil
}

func garder(f string, b []byte) error {
	a := f + ".avant-fermeture"
	if _, err := os.Stat(a); err == nil {
		return commun.Refuser("%s existe déjà : verrou déjà réécrit ?", filepath.Base(a))
	}
	return os.WriteFile(a, b, 0o644)
}

func injecterPackageLock(f string, locaux map[string]string) (int, error) {
	b, err := os.ReadFile(f)
	if err != nil {
		return 0, commun.Refuser("%s : %v", filepath.Base(f), err)
	}
	v, err := commun.LireJSON(string(b))
	if err != nil {
		return 0, err
	}
	n := 0
	var parcourir func(x any)
	parcourir = func(x any) {
		switch y := x.(type) {
		case *valeur.Objet:
			for _, k := range y.Cles() {
				if s, ok := y.Get(k).(string); ok && k == "resolved" {
					if l, ok := locaux[strings.SplitN(s, "#", 2)[0]]; ok {
						y.Poser(k, l)
						n++
					}
					continue
				}
				parcourir(y.Get(k))
			}
		case []any:
			for _, z := range y {
				parcourir(z)
			}
		}
	}
	parcourir(v)
	if n == 0 {
		return 0, nil
	}
	if err := garder(f, b); err != nil {
		return 0, err
	}
	return n, os.WriteFile(f, append(jsonstrict.Ecrire(v, jsonstrict.Options{Retrait: 2}), '\n'), 0o644)
}

var reResolvedYarn1 = regexp.MustCompile(`(?m)^(  resolved )"([^"#]+)(#[^"]*)?"$`)

func injecterYarn1(f, t string, locaux map[string]string) (int, error) {
	n := 0
	nouveau := reResolvedYarn1.ReplaceAllStringFunc(t, func(m string) string {
		s := reResolvedYarn1.FindStringSubmatch(m)
		if l, ok := locaux[s[2]]; ok {
			n++
			return s[1] + `"` + l + s[3] + `"`
		}
		return m
	})
	if n == 0 {
		return 0, nil
	}
	if err := garder(f, []byte(t)); err != nil {
		return 0, err
	}
	return n, os.WriteFile(f, []byte(nouveau), 0o644)
}
