// Package valeur porte les valeurs lues dans les verrous (JSON, YAML, TOML), dans l'ordre du fichier.
//
// Une valeur est l'un de : nil, string, bool, Nombre, Date, []any, *Objet. L'ordre des clés d'un objet est celui
// du fichier : les lecteurs en dépendent (première entrée gardée, premier refus), comme les dictionnaires de Python.
package valeur

import (
	"math"
	"strconv"
	"strings"
)

// Objet est un dictionnaire ordonné, sans clé en double.
type Objet struct {
	cles []string
	vals map[string]any
}

// NouvelObjet renvoie un objet vide.
func NouvelObjet() *Objet { return &Objet{vals: map[string]any{}} }

// Ajouter pose k ; renvoie faux si la clé existe déjà (rien n'est changé).
func (o *Objet) Ajouter(k string, v any) bool {
	if _, ok := o.vals[k]; ok {
		return false
	}
	o.cles = append(o.cles, k)
	o.vals[k] = v
	return true
}

// Poser pose ou remplace k, en gardant sa place s'il existait.
func (o *Objet) Poser(k string, v any) {
	if !o.Ajouter(k, v) {
		o.vals[k] = v
	}
}

// Lire renvoie la valeur de k.
func (o *Objet) Lire(k string) (any, bool) {
	if o == nil {
		return nil, false
	}
	v, ok := o.vals[k]
	return v, ok
}

// Get renvoie la valeur de k, ou nil (comme dict.get de Python).
func (o *Objet) Get(k string) any {
	v, _ := o.Lire(k)
	return v
}

// A dit si k est présent.
func (o *Objet) A(k string) bool {
	_, ok := o.Lire(k)
	return ok
}

// Cles renvoie les clés dans l'ordre du fichier.
func (o *Objet) Cles() []string {
	if o == nil {
		return nil
	}
	return append([]string(nil), o.cles...)
}

// Len renvoie le nombre de clés.
func (o *Objet) Len() int {
	if o == nil {
		return 0
	}
	return len(o.cles)
}

// Retirer ôte k et renvoie sa valeur (comme dict.pop).
func (o *Objet) Retirer(k string) (any, bool) {
	v, ok := o.vals[k]
	if !ok {
		return nil, false
	}
	delete(o.vals, k)
	for i, c := range o.cles {
		if c == k {
			o.cles = append(o.cles[:i:i], o.cles[i+1:]...)
			break
		}
	}
	return v, true
}

// Nombre est un nombre JSON ou TOML, gardé sous sa forme écrite.
type Nombre struct {
	Texte    string
	Flottant bool
}

// Entier renvoie la valeur entière, si le nombre en est un.
func (n Nombre) Entier() (int64, bool) {
	if !n.Flottant {
		i, err := strconv.ParseInt(n.Texte, 10, 64)
		return i, err == nil
	}
	f, err := strconv.ParseFloat(n.Texte, 64)
	if err != nil || f != math.Trunc(f) || math.IsInf(f, 0) {
		return 0, false
	}
	return int64(f), true
}

// Date est une date ou une heure TOML, gardée sous sa forme écrite.
type Date struct{ Texte string }

// EgalEntier dit si v vaut n au sens de l'égalité de Python (2.0 == 2, True == 1).
func EgalEntier(v any, n int64) bool {
	switch x := v.(type) {
	case Nombre:
		i, ok := x.Entier()
		return ok && i == n
	case bool:
		return (x && n == 1) || (!x && n == 0)
	}
	return false
}

// Chaine renvoie v si c'est une chaîne.
func Chaine(v any) (string, bool) {
	s, ok := v.(string)
	return s, ok
}

// Vrai dit si v est « vrai » au sens de Python (bool(v)).
func Vrai(v any) bool {
	switch x := v.(type) {
	case nil:
		return false
	case bool:
		return x
	case string:
		return x != ""
	case Nombre:
		f, err := strconv.ParseFloat(x.Texte, 64)
		return err != nil || f != 0
	case []any:
		return len(x) > 0
	case *Objet:
		return x.Len() > 0
	case Date:
		return true
	}
	return true
}

// Egal compare deux valeurs au sens de == de Python (ordre des clés sans effet).
func Egal(a, b any) bool {
	switch x := a.(type) {
	case nil:
		return b == nil
	case string:
		y, ok := b.(string)
		return ok && x == y
	case bool:
		switch y := b.(type) {
		case bool:
			return x == y
		case Nombre:
			return EgalEntier(y, map[bool]int64{true: 1, false: 0}[x])
		}
		return false
	case Nombre:
		switch y := b.(type) {
		case Nombre:
			fx, e1 := strconv.ParseFloat(x.Texte, 64)
			fy, e2 := strconv.ParseFloat(y.Texte, 64)
			if !x.Flottant && !y.Flottant {
				return strings.TrimLeft(x.Texte, "+") == strings.TrimLeft(y.Texte, "+")
			}
			return e1 == nil && e2 == nil && fx == fy
		case bool:
			return Egal(y, x)
		}
		return false
	case Date:
		y, ok := b.(Date)
		return ok && x == y
	case []any:
		y, ok := b.([]any)
		if !ok || len(x) != len(y) {
			return false
		}
		for i := range x {
			if !Egal(x[i], y[i]) {
				return false
			}
		}
		return true
	case *Objet:
		y, ok := b.(*Objet)
		if !ok || x.Len() != y.Len() {
			return false
		}
		for _, k := range x.cles {
			v, ok := y.Lire(k)
			if !ok || !Egal(x.vals[k], v) {
				return false
			}
		}
		return true
	}
	return false
}

// Liste renvoie une liste de chaînes sous forme de valeur.
func Liste(l []string) []any {
	r := make([]any, len(l))
	for i, s := range l {
		r[i] = s
	}
	return r
}

// De construit un objet depuis des paires clé, valeur, dans l'ordre donné.
func De(paires ...any) *Objet {
	o := NouvelObjet()
	for i := 0; i+1 < len(paires); i += 2 {
		o.Ajouter(paires[i].(string), paires[i+1])
	}
	return o
}
