// Package fermeture télécharge la fermeture d'un projet d'après ses verrous et vérifie chaque fichier avant de
// l'écrire (pièce R). Port de la classe Fermeture et de fermer() de fermer.py (gelé à 2c396824) : mêmes chemins,
// mêmes preuves, mêmes refus.
package fermeture

import (
	"errors"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"

	"fermeture/internal/commun"
	"fermeture/internal/empreinte"
	"fermeture/internal/reseau"
)

// GO : arborescence du cache de téléchargement de Go (celle de Hermeto 0.64.0).
const GO = "gomod/pkg/mod/cache/download"

// Fichier écrit sous deps/ : chemin, adresse, taille, sha256, preuve, PURL qu'il porte.
type Fichier struct {
	Chemin, URL string
	Taille      int
	SHA256      string
	Preuve      []string
	Purls       []string
}

// RefusPurl est un refus rattaché à une PURL.
type RefusPurl struct{ Purl, Raison string }

// Refusee est une entrée refusée, avec sa raison.
type Refusee struct {
	Entree commun.Entree
	Raison string
}

// Fermeture porte l'état d'un passage.
type Fermeture struct {
	Sortie     string
	Complement map[string]commun.Empreintes // clé : adresse du fichier ou PURL
	Roues      bool
	Reglage    Reglage
	Net        reseau.Telechargeur
	Git        string // chemin absolu de git

	mu         sync.Mutex
	Fichiers   []*Fichier
	Refus      []RefusPurl
	Refusees   []Refusee
	Manques    []string
	GitNotes   map[string]string
	vus        map[string]string
	gitFaits   map[string]*sync.Mutex
	modules    map[cleModule]commun.Entree
	collisions map[string]string
}

// Nouvelle prépare une fermeture vers sortie.
func Nouvelle(sortie string, complement map[string]commun.Empreintes, roues bool, r Reglage, net reseau.Telechargeur, git string) *Fermeture {
	if complement == nil {
		complement = map[string]commun.Empreintes{}
	}
	return &Fermeture{Sortie: sortie, Complement: complement, Roues: roues, Reglage: r, Net: net, Git: git,
		GitNotes: map[string]string{}, vus: map[string]string{}, gitFaits: map[string]*sync.Mutex{}}
}

var reSur = regexp.MustCompile(`^[A-Za-z0-9@!+._~][A-Za-z0-9@!+._~/\-]*$`)

// Sur suit sur : nom de fichier relatif prévu, sans « .. ».
func Sur(nom string) (string, error) {
	if !reSur.MatchString(nom) || commun.A(commun.PartiesPosix(nom), "..") {
		return "", commun.Refuser("nom de fichier non prévu : %s", commun.ReprChaine(nom))
	}
	return nom, nil
}

// Ecrire suit Fermeture.ecrire : écrit b sous deps/rel (fichier partiel puis renommé), une seule fois par chemin.
func (f *Fermeture) Ecrire(rel string, b []byte, url string, preuve []string, purls []string) (string, error) {
	if _, err := Sur(rel); err != nil {
		return "", err
	}
	s := empreinte.SHA256(b)
	f.mu.Lock()
	if old, ok := f.vus[rel]; ok {
		defer f.mu.Unlock()
		if old != s {
			return "", commun.Refuser("deux contenus pour %s", rel)
		}
		for _, x := range f.Fichiers {
			if x.Chemin == rel {
				x.Purls = commun.Ensemble(append(x.Purls, purls...))
			}
		}
		return s, nil
	}
	f.vus[rel] = s
	f.mu.Unlock()
	p := filepath.Join(f.Sortie, "deps", filepath.FromSlash(rel))
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		return "", err
	}
	t := p + ".partiel"
	if err := os.WriteFile(t, b, 0o644); err != nil {
		return "", err
	}
	if err := os.Rename(t, p); err != nil {
		return "", err
	}
	f.mu.Lock()
	f.Fichiers = append(f.Fichiers, &Fichier{Chemin: rel, URL: url, Taille: len(b), SHA256: s, Preuve: preuve, Purls: commun.Ensemble(purls)})
	f.mu.Unlock()
	return s, nil
}

// refuser note un refus hors entrée (vendor/ de Go).
func (f *Fermeture) refuser(purl, raison string) {
	f.mu.Lock()
	f.Refus = append(f.Refus, RefusPurl{purl, raison})
	f.mu.Unlock()
}

// une suit Fermeture.une : une entrée vers ses entrées faites, ou un refus.
func (f *Fermeture) une(e commun.Entree) ([]commun.Entree, error) {
	if e.Source == "local" || commun.A(e.Props, "vendor") || commun.Val(e.Motif) == commun.Embarque || e.Source == "fichier" {
		e.SHA256 = nil
		return []commun.Entree{e}, nil
	}
	if e.Type == "conan" {
		return f.conan(e)
	}
	faible := commun.Val(e.Forme) == commun.YarnZip
	if !faible {
		faible = true
		for _, h := range e.Hashes {
			if empreinte.Fortes[h.Alg] {
				faible = false
			}
		}
	}
	if faible && e.Commit == nil {
		if c, ok := f.Complement[cleComplement(e)]; ok {
			if commun.Val(e.Forme) != commun.YarnZip {
				for _, h := range c {
					if v, ok := e.Hashes.Get(h.Alg); ok && v != h.Hex {
						return nil, commun.Refuser("le complément contredit le verrou")
					}
				}
				e.Hashes = e.Hashes.Fusion(c)
			} else {
				e.Hashes = append(commun.Empreintes(nil), c...)
			}
			e.Motif, e.Forme = nil, nil
		} else if len(e.Hashes) == 0 {
			if e.Motif != nil {
				return nil, commun.Refuser("%s", *e.Motif)
			}
			return nil, commun.Refuser("%s", commun.SansEmpreinte)
		}
	}
	if e.Source == "git" {
		x, err := f.git(e)
		return un(x, err)
	}
	if commun.Val(e.Forme) == commun.YarnZip {
		x, err := f.yarn(e)
		return un(x, err)
	}
	m, ok := map[string]func(commun.Entree) (commun.Entree, error){
		"npm": f.npm, "pypi": f.pypi, "cargo": f.cargo, "golang": f.golang, "gem": f.gem, "maven": f.maven,
		"nuget": f.nuget, "composer": f.composer, "generic": f.generic, "rpm": f.rpm,
	}[e.Type]
	if !ok {
		return nil, commun.Refuser("type non prévu : %s", e.Type)
	}
	x, err := m(e)
	return un(x, err)
}

func un(e commun.Entree, err error) ([]commun.Entree, error) {
	if err != nil {
		return nil, err
	}
	return []commun.Entree{e}, nil
}

// Lancer suit Fermeture.lancer : huit téléchargements à la fois ; l'ordre des résultats est celui des entrées.
func (f *Fermeture) Lancer(es []commun.Entree) []commun.Entree {
	res := make([][]commun.Entree, len(es))
	sem := make(chan struct{}, 8)
	var wg sync.WaitGroup
	for i, e := range es {
		wg.Add(1)
		sem <- struct{}{}
		go func(i int, e commun.Entree) {
			defer func() { <-sem; wg.Done() }()
			x, err := f.une(e)
			if err != nil {
				raison := err.Error()
				var r *commun.Refus
				if !errors.As(err, &r) {
					raison = "erreur : " + raison
				}
				f.mu.Lock()
				f.Refus = append(f.Refus, RefusPurl{commun.Purl(e), raison})
				f.Refusees = append(f.Refusees, Refusee{e, raison})
				f.mu.Unlock()
				return
			}
			res[i] = x
		}(i, e)
	}
	wg.Wait()
	var r []commun.Entree
	for _, x := range res {
		r = append(r, x...)
	}
	return r
}

// cleComplement suit cle_complement : l'adresse quand le verrou la donne, sinon la PURL.
func cleComplement(e commun.Entree) string {
	if e.URL != nil && *e.URL != "" {
		return *e.URL
	}
	return commun.Purl(e)
}

// fichiersTries renvoie les fichiers écrits, triés par chemin.
func (f *Fermeture) fichiersTries() []*Fichier {
	r := append([]*Fichier(nil), f.Fichiers...)
	sort.Slice(r, func(i, j int) bool { return r[i].Chemin < r[j].Chemin })
	return r
}

// nomURL renvoie le dernier segment décodé du chemin d'une adresse.
func nomURL(u string) string {
	return commun.Unquote(commun.NomFinal(commun.Decouper(u).Path))
}

// avantDernier renvoie s sans son dernier segment « /… ».
func avantDernier(s string) string {
	if i := strings.LastIndex(s, "/"); i >= 0 {
		return s[:i]
	}
	return s
}
