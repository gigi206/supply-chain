// Package commun porte ce que partagent les lecteurs de verrou et la fermeture : l'entrée (un composant), le refus,
// les empreintes, la PURL. Port de verrous/commun.py (gelé à 2c396824), même sens et mêmes raisons.
package commun

import (
	"fmt"
	"regexp"
	"sort"

	"fermeture/internal/pyrepr"
)

// Motifs et formes connus (mêmes textes que l'oracle : ils entrent dans le SBOM).
const (
	SansEmpreinte      = "aucune empreinte dans le verrou"
	YarnZip            = "zip de yarn"
	NugetSansSignature = "paquet NuGet sans sa signature de dépôt"
	Embarque           = "embarqué dans l'archive de son parent"
)

// Refus : un verrou mal formé, d'une forme non prévue, ou un fichier qui ne suit pas son empreinte. On ne devine pas.
type Refus struct {
	Raison string
	Code   int // code HTTP reçu, quand le refus en vient (0 sinon)
}

func (r *Refus) Error() string { return r.Raison }

// Refuser construit un refus à la manière de fmt.Sprintf.
func Refuser(format string, a ...any) *Refus { return &Refus{Raison: fmt.Sprintf(format, a...)} }

// Empreinte est une paire (algorithme, valeur hexadécimale).
type Empreinte struct{ Alg, Hex string }

// Empreintes garde l'ordre d'insertion, comme le dictionnaire de l'oracle.
type Empreintes []Empreinte

// Get renvoie la valeur de alg.
func (e Empreintes) Get(alg string) (string, bool) {
	for _, x := range e {
		if x.Alg == alg {
			return x.Hex, true
		}
	}
	return "", false
}

// Poser pose ou remplace alg en gardant sa place ; renvoie la nouvelle liste.
func (e Empreintes) Poser(alg, hex string) Empreintes {
	for i, x := range e {
		if x.Alg == alg {
			r := append(Empreintes(nil), e...)
			r[i].Hex = hex
			return r
		}
	}
	return append(append(Empreintes(nil), e...), Empreinte{alg, hex})
}

// Fusion renvoie {**e, **f}.
func (e Empreintes) Fusion(f Empreintes) Empreintes {
	r := append(Empreintes(nil), e...)
	for _, x := range f {
		r = r.Poser(x.Alg, x.Hex)
	}
	return r
}

// Triees renvoie les paires triées (sorted(hashes.items())).
func (e Empreintes) Triees() Empreintes {
	r := append(Empreintes(nil), e...)
	sort.Slice(r, func(i, j int) bool { return r[i].Alg < r[j].Alg || r[i].Alg == r[j].Alg && r[i].Hex < r[j].Hex })
	return r
}

// Cle renvoie une forme comparable des paires triées.
func (e Empreintes) Cle() string {
	s := ""
	for _, x := range e.Triees() {
		s += x.Alg + "=" + x.Hex + ";"
	}
	return s
}

// Qualif est un qualificatif de PURL (conan : rrev, user, channel), trié par clé.
type Qualif [][2]string

// Get renvoie la valeur de k.
func (q Qualif) Get(k string) (string, bool) {
	for _, x := range q {
		if x[0] == k {
			return x[1], true
		}
	}
	return "", false
}

// Entree est un composant lu dans un verrou. Les champs après Qualif sont posés par la fermeture.
type Entree struct {
	Type    string
	Nom     string
	Version *string
	Source  string // registre | git | url | local | fichier
	URL     *string
	Hashes  Empreintes
	Commit  *string
	Depot   *string
	Props   []string
	Motif   *string
	Forme   *string
	Qualif  Qualif

	SHA256    *string             // sha256 du fichier écrit
	Plat      bool                // archive npm d'un package-lock, au nom à plat de Hermeto
	Note      *string             // ce que l'outil a constaté en plus
	Valeurs   map[string][]string // Gradle : valeurs admises par algorithme (also-trust)
	Licences  []string            // pièce S : licences déclarées (lues, jamais devinées)
	PorteeLue bool                // pièce S : le verrou dit si l'entrée sert au développement
}

// S renvoie un pointeur vers une copie de s (champ optionnel).
func S(s string) *string { return &s }

// Val renvoie *p, ou "" pour nil.
func Val(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

var reCommit = regexp.MustCompile(`^[0-9a-f]{40}$`)

// EstCommit dit si s est un commit git entier.
func EstCommit(s string) bool { return reCommit.MatchString(s) }

// Opts sont les champs facultatifs de NouvelleEntree.
type Opts struct {
	URL    *string
	Hashes Empreintes
	Commit *string
	Depot  *string
	Props  []string
	Motif  *string
	Forme  *string
	Qualif map[string]string
}

// NouvelleEntree suit commun.entree : contrôle du nom, de la version et du commit, motif posé quand l'empreinte manque.
// version est nil, une chaîne ou *string ; toute autre valeur lue est refusée, comme dans l'oracle.
func NouvelleEntree(typ string, nom any, version any, source string, o Opts) (Entree, error) {
	n, okn := nom.(string)
	var v *string
	okv := true
	switch x := version.(type) {
	case nil:
	case string:
		v = &x
	case *string:
		v = x
	default:
		okv = false
	}
	if !okn || n == "" || !okv {
		return Entree{}, Refuser("entrée sans nom ou de version illisible : %s %s %s", typ, pyrepr.Valeur(nom), pyrepr.Valeur(version))
	}
	return nouvelle(typ, n, v, source, o)
}

func nouvelle(typ, nom string, version *string, source string, o Opts) (Entree, error) {
	if o.Commit != nil && !EstCommit(*o.Commit) {
		return Entree{}, Refuser("commit illisible : %s %s", nom, pyrepr.Chaine(*o.Commit))
	}
	motif := o.Motif
	if motif == nil && (source == "registre" || source == "url" || source == "fichier") && len(o.Hashes) == 0 {
		motif = S(SansEmpreinte)
	}
	if motif == nil && source == "git" && o.Commit == nil {
		motif = S("dépendance git sans commit")
	}
	e := Entree{Type: typ, Nom: nom, Version: version, Source: source, URL: o.URL, Hashes: append(Empreintes(nil), o.Hashes...),
		Commit: o.Commit, Depot: o.Depot, Props: Ensemble(o.Props), Motif: motif, Forme: o.Forme}
	if len(o.Qualif) > 0 {
		for _, k := range clesTriees(o.Qualif) {
			e.Qualif = append(e.Qualif, [2]string{k, o.Qualif[k]})
		}
	}
	return e, nil
}

// Ensemble renvoie sorted(set(l)).
func Ensemble(l []string) []string {
	vus := map[string]bool{}
	r := []string{}
	for _, x := range l {
		if !vus[x] {
			vus[x] = true
			r = append(r, x)
		}
	}
	sort.Strings(r)
	return r
}

func clesTriees(m map[string]string) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

// A dit si l contient x.
func A(l []string, x string) bool {
	for _, y := range l {
		if y == x {
			return true
		}
	}
	return false
}

// ReprChaine renvoie repr(s) de Python.
func ReprChaine(s string) string { return pyrepr.Chaine(s) }

// ReprListe renvoie repr(l) de Python pour une liste de chaînes.
func ReprListe(l []string) string { return pyrepr.Valeur(l) }
