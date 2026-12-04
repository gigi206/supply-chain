// Package verrous lit les verrous, un lecteur par format, sans rien exécuter ni accéder au réseau. Port de
// verrous/ de fermer.py (gelé à 2c396824) : mêmes entrées, mêmes refus. En plus (pièce S), chaque lecteur dit les
// arêtes que son verrou porte, avec leur portée quand le verrou la dit ; aucune n'est devinée.
package verrous

import (
	"sort"

	"fermeture/internal/commun"
	"fermeture/internal/pyrepr"
	"fermeture/internal/valeur"
)

// Options d'un paquet à fermer (clés facultatives de l'oracle).
type Options struct {
	RequirementsFiles      []string // nil : défaut
	RequirementsBuildFiles []string // nil : défaut
	Workspaces             []string // nil : tous
	Arbre                  map[string]string
	AWorkspaces            bool
	AReqFiles, AReqBuild   bool
}

// Portées des arêtes. Inconnue : le verrou ne la dit pas.
const (
	Execution = "run"
	Dev       = "dev"
	Build     = "build"
	Test      = "test"
	Option    = "optional"
	Pair      = "peer"
	Inconnue  = ""
)

// Noeud désigne un paquet par (type, nom, version) ; Racine désigne le projet lui-même.
type Noeud struct {
	Type, Nom, Version string
	Racine             bool
}

// Arete : De dépend de Vers, avec une portée.
type Arete struct {
	De, Vers Noeud
	Portee   string
}

// Lecture est ce que rend un lecteur.
type Lecture struct {
	Entrees []commun.Entree
	Aretes  []Arete
	Tetes   []Noeud // paquets du projet lui-même (reliés à la racine du SBOM)
}

// Lecteur lit le verrou du sous-dossier sous de la racine des sources.
type Lecteur func(racine, sous string, o Options) (Lecture, error)

// Lecteurs : un par type de paquet, mêmes noms que l'oracle (plus rpm, sans oracle).
var Lecteurs = map[string]Lecteur{
	"gomod": gomod, "npm": npm, "yarn": yarn, "pnpm": pnpm, "pip": pip, "uv": uv, "x-uv": uv, "bundler": bundler,
	"cargo": cargo, "maven": maven, "x-maven": maven, "generic": fichiers, "composer": composer, "conan": conan,
	"meson": meson, "cmake": cmake, "sousmodules": sousmodules, "poetry": poetry, "pipfile": pipfile, "gradle": gradle,
	"nuget": nuget, "rpm": rpm,
}

// NoeudDe renvoie le nœud d'une entrée.
func NoeudDe(e commun.Entree) Noeud {
	return Noeud{Type: e.Type, Nom: e.Nom, Version: commun.Val(e.Version)}
}

// graphe accumule arêtes et têtes pendant une lecture.
type graphe struct {
	aretes []Arete
	tetes  []Noeud
}

func (g *graphe) lier(de, vers Noeud, portee string) {
	if de == vers {
		return
	}
	g.aretes = append(g.aretes, Arete{De: de, Vers: vers, Portee: portee})
}

func (g *graphe) tete(n Noeud) { g.tetes = append(g.tetes, n) }

func (g *graphe) lecture(es []commun.Entree) Lecture {
	return Lecture{Entrees: es, Aretes: g.aretes, Tetes: g.tetes}
}

// refus est un raccourci.
func refus(format string, a ...any) error { return commun.Refuser(format, a...) }

func repr(v any) string { return pyrepr.Valeur(v) }

// ouVide suit « x or {} ».
func ouVide(x any) any {
	if !valeur.Vrai(x) {
		return valeur.NouvelObjet()
	}
	return x
}

// lireJSONFichier lit et décode un fichier JSON strict.
func lireJSONFichier(f string) (any, error) {
	t, err := commun.Texte(f)
	if err != nil {
		return nil, err
	}
	return commun.LireJSON(t)
}

// dictFichier lit un fichier JSON qui doit être un objet.
func dictFichier(f, quoi string) (*valeur.Objet, error) {
	v, err := lireJSONFichier(f)
	if err != nil {
		return nil, err
	}
	return commun.EstDict(v, quoi)
}

// chaineDe renvoie v si c'est une chaîne non vide (pour « x.get(k) or … »).
func chaineDe(v any) (string, bool) {
	s, ok := v.(string)
	return s, ok && s != ""
}

// optChaine renvoie un *string pour une chaîne, nil sinon (valeur de champ facultatif).
func optChaine(v any) *string {
	if s, ok := v.(string); ok {
		return &s
	}
	return nil
}

func sortStrings(l []string) { sort.Strings(l) }

// iterPy suit « for x in v » de Python : une liste donne ses éléments, un dictionnaire ses clés, une chaîne ses
// caractères ; toute autre valeur est refusée (TypeError dans l'oracle).
func iterPy(v any, quoi string) ([]any, error) {
	switch x := v.(type) {
	case []any:
		return x, nil
	case *valeur.Objet:
		r := []any{}
		for _, k := range x.Cles() {
			r = append(r, k)
		}
		return r, nil
	case string:
		r := []any{}
		for _, c := range x {
			r = append(r, string(c))
		}
		return r, nil
	}
	return nil, refus("%s : liste attendue", quoi)
}

// iterOu suit « for x in v or [] ».
func iterOu(v any, quoi string) ([]any, error) {
	if !valeur.Vrai(v) {
		return nil, nil
	}
	return iterPy(v, quoi)
}

// iterGet suit « for x in d.get(k, []) ».
func iterGet(d *valeur.Objet, k string) ([]any, error) {
	v, ok := d.Lire(k)
	if !ok {
		return nil, nil
	}
	return iterPy(v, k)
}
