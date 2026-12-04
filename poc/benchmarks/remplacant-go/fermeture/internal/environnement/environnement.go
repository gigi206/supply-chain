// Package environnement prépare la construction hors réseau à partir d'une fermeture (pièce E), à la manière de
// generate-env et inject-files de Hermeto : variables d'environnement, fichiers de configuration des gestionnaires,
// dossier vendor de cargo, dépôts git servis, verrous npm et yarn 1 réécrits vers les archives de la fermeture.
// Chaque fichier de la fermeture utilisé est recontrôlé (sha256 de fermeture.json) avant d'être servi.
package environnement

import (
	"os"
	"path/filepath"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/empreinte"
	"fermeture/internal/fermeture"
	"fermeture/internal/valeur"
)

// Fichier de la fermeture (fermeture.json).
type Fichier struct {
	Chemin, URL, SHA256 string
}

// Environnement préparé.
type Environnement struct {
	Variables   [][2]string // dans l'ordre d'écriture
	Ecrits      []string    // fichiers et dossiers écrits sous le dossier de travail
	NonCouverts []string    // familles présentes que l'outil ne sait pas encore servir
}

func (e *Environnement) poser(k, v string) { e.Variables = append(e.Variables, [2]string{k, v}) }

// LireFermeture lit fermeture.json : fichiers écrits, avec adresse et sha256.
func LireFermeture(sortie string) ([]Fichier, error) {
	t, err := commun.Texte(filepath.Join(sortie, "fermeture.json"))
	if err != nil {
		return nil, err
	}
	v, err := commun.LireJSON(t)
	if err != nil {
		return nil, err
	}
	d, err := commun.EstDict(v, "fermeture.json")
	if err != nil {
		return nil, err
	}
	l, _ := d.Get("fichiers").([]any)
	var r []Fichier
	for _, x := range l {
		o, ok := x.(*valeur.Objet)
		if !ok {
			return nil, commun.Refuser("fermeture.json : fichier illisible")
		}
		c, _ := o.Get("chemin").(string)
		u, _ := o.Get("url").(string)
		s, _ := o.Get("sha256").(string)
		if _, err := fermeture.Sur(c); err != nil {
			return nil, err
		}
		r = append(r, Fichier{c, u, s})
	}
	return r, nil
}

// recontroler relit un fichier de la fermeture et refuse s'il ne suit plus son sha256.
func recontroler(sortie string, f Fichier) ([]byte, error) {
	b, err := os.ReadFile(filepath.Join(sortie, "deps", filepath.FromSlash(f.Chemin)))
	if err != nil {
		return nil, commun.Refuser("%s : %v", f.Chemin, err)
	}
	if empreinte.SHA256(b) != f.SHA256 {
		return nil, commun.Refuser("%s : sha256 différent de fermeture.json", f.Chemin)
	}
	return b, nil
}

func familles(fs []Fichier) map[string]bool {
	r := map[string]bool{}
	for _, f := range fs {
		x, _, _ := strings.Cut(f.Chemin, "/")
		r[x] = true
	}
	return r
}

// Preparer écrit l'environnement de construction dans travail (dossier neuf ou vide) pour la fermeture sortie.
func Preparer(sortie, travail string) (*Environnement, error) {
	sortie, err := filepath.Abs(sortie)
	if err != nil {
		return nil, err
	}
	if travail, err = filepath.Abs(travail); err != nil {
		return nil, err
	}
	if es, err := os.ReadDir(travail); err == nil && len(es) > 0 {
		return nil, commun.Refuser("dossier de travail non vide")
	}
	if err := os.MkdirAll(travail, 0o755); err != nil {
		return nil, err
	}
	fs, err := LireFermeture(sortie)
	if err != nil {
		return nil, err
	}
	for _, f := range fs {
		if _, err := recontroler(sortie, f); err != nil {
			return nil, err
		}
	}
	fam := familles(fs)
	e := &Environnement{}
	deps := filepath.Join(sortie, "deps")
	if fam["gomod"] {
		// règle de la plateforme : fermeture servie en GOPROXY, en lecture seule ; caches neufs
		e.poser("GOPROXY", "file://"+commun.Quote(filepath.Join(deps, "gomod", "pkg", "mod", "cache", "download"), "/"))
		e.poser("GOSUMDB", "off")
		e.poser("GOFLAGS", "-mod=readonly")
		e.poser("GOTOOLCHAIN", "local")
		e.poser("GOMODCACHE", filepath.Join(travail, "go", "mod"))
		e.poser("GOCACHE", filepath.Join(travail, "go", "cache"))
		e.poser("GOPATH", filepath.Join(travail, "go", "chemin"))
	}
	if fam["npm"] || fam["npm-url"] {
		e.poser("npm_config_offline", "true")
		e.poser("npm_config_audit", "false")
		e.poser("npm_config_fund", "false")
		e.poser("npm_config_cache", filepath.Join(travail, "npm", "cache"))
		e.NonCouverts = append(e.NonCouverts, "npm : les verrous sont à réécrire par « fermeture injecter » (package-lock et yarn 1) ; pnpm et yarn 2+ non couverts")
	}
	if fam["pip"] {
		e.poser("PIP_NO_INDEX", "1")
		e.poser("PIP_FIND_LINKS", filepath.Join(deps, "pip"))
		e.poser("PIP_DISABLE_PIP_VERSION_CHECK", "1")
	}
	if fam["cargo"] {
		if err := vendorCargo(sortie, travail, fs, e); err != nil {
			return nil, err
		}
	}
	if fam["gem"] {
		e.poser("BUNDLE_CACHE_PATH", filepath.Join(deps, "gem"))
		e.poser("BUNDLE_FROZEN", "true")
		e.poser("BUNDLE_DISABLE_SHARED_GEMS", "true")
		e.NonCouverts = append(e.NonCouverts, "bundler : variables écrites, construction hors réseau non mesurée")
	}
	if fam["maven"] {
		if err := mavenSettings(sortie, travail, e); err != nil {
			return nil, err
		}
	}
	if fam["nuget"] {
		if err := nugetConfig(deps, travail, e); err != nil {
			return nil, err
		}
	}
	if fam["git"] {
		g, err := fermeture.Deballer(sortie, filepath.Join(travail, "git"))
		if err != nil {
			return nil, err
		}
		e.poser("GIT_CONFIG_GLOBAL", g)
		e.poser("GIT_CONFIG_NOSYSTEM", "1")
		e.Ecrits = append(e.Ecrits, filepath.Join(travail, "git"))
	}
	for _, x := range []string{"composer", "conan", "conan-sources", "cmake", "meson", "fichiers", "rpm"} {
		if fam[x] {
			e.NonCouverts = append(e.NonCouverts, x+" : fichiers contrôlés sous deps/"+x+", aucun réglage de gestionnaire écrit")
		}
	}
	sort.Strings(e.NonCouverts)
	return e, nil
}
