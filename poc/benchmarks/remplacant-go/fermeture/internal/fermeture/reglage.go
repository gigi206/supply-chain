package fermeture

import (
	"regexp"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/pyrepr"
	"fermeture/internal/reseau"
	"fermeture/internal/valeur"
)

// Cible des roues Python (réglage relu).
type Cible struct{ Python, Machine string }

// Reglage relu, hors des sources du projet : hôtes en plus, dépôts Maven (Gradle), cible des roues.
type Reglage struct {
	Hotes       []string
	DepotsMaven []string
	Roues       *Cible
}

var (
	reHote  = regexp.MustCompile(`^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$`)
	rePy3   = regexp.MustCompile(`^3\.[0-9]{1,2}$`)
	clesReg = map[string]bool{"hotes": true, "depots_maven": true, "roues": true}
)

// ValiderReglage suit valider_reglage.
func ValiderReglage(v any) (Reglage, error) {
	var r Reglage
	d, err := commun.EstDict(v, "réglage")
	if err != nil {
		return r, err
	}
	var hors []string
	for _, k := range d.Cles() {
		if !clesReg[k] {
			hors = append(hors, k)
		}
	}
	if len(hors) > 0 {
		sort.Strings(hors)
		return r, commun.Refuser("réglage : clés non prévues %s", pyrepr.Valeur(hors))
	}
	hv := d.Get("hotes")
	if !valeur.Vrai(hv) {
		hv = []any{}
	}
	hl, ok := hv.([]any)
	ens := map[string]bool{}
	for _, h := range hl {
		s, okh := h.(string)
		ok = ok && okh && reHote.MatchString(s)
		ens[s] = true
	}
	if !ok {
		return r, commun.Refuser("%s", pyrepr.Tronque("réglage : hôte illisible "+pyrepr.Valeur(hv), 200))
	}
	for h := range ens {
		r.Hotes = append(r.Hotes, h)
	}
	sort.Strings(r.Hotes)
	admis := map[string]bool{}
	for _, h := range append(append([]string(nil), reseau.Hotes...), r.Hotes...) {
		admis[h] = true
	}
	dv := d.Get("depots_maven")
	if !valeur.Vrai(dv) {
		dv = []any{}
	}
	dl, ok := dv.([]any)
	if !ok {
		return r, commun.Refuser("réglage : depots_maven doit être une liste")
	}
	for _, u := range dl {
		s, ok := u.(string)
		a := commun.Decouper(s)
		p := a.Port()
		if !ok || a.Scheme != "https" || a.AUtilisateur() || (p != -1 && p != 443) || a.Query != "" || a.Fragment != "" || !admis[a.Hote()] {
			return r, commun.Refuser("%s", pyrepr.Tronque("réglage : dépôt Maven non prévu "+pyrepr.Valeur(u), 200))
		}
		r.DepotsMaven = append(r.DepotsMaven, strings.TrimRight(s, "/"))
	}
	if c, ok := d.Lire("roues"); ok && c != nil {
		o, err := commun.EstDict(c, "réglage, roues")
		if err != nil {
			return r, err
		}
		py, _ := o.Get("python").(string)
		if n, ok := o.Get("python").(valeur.Nombre); ok {
			py = n.Texte
		}
		m, _ := o.Get("machine").(string)
		if o.Len() != 2 || !o.A("python") || !o.A("machine") || !rePy3.MatchString(py) || (m != "x86_64" && m != "aarch64") {
			return r, commun.Refuser("%s", pyrepr.Tronque("réglage : cible des roues illisible "+pyrepr.Valeur(c), 200))
		}
		r.Roues = &Cible{py, m}
	}
	return r, nil
}

// LireReglage suit lire_reglage : un réglage posé dans les sources du projet est refusé.
func LireReglage(f, src string) (Reglage, error) {
	p, s := commun.Resoudre(f), commun.Resoudre(src)
	if p == s || strings.HasPrefix(p, s+"/") {
		return Reglage{}, commun.Refuser("réglage posé dans les sources du projet")
	}
	t, err := commun.Texte(p)
	if err != nil {
		return Reglage{}, err
	}
	v, err := commun.LireJSON(t)
	if err != nil {
		return Reglage{}, err
	}
	return ValiderReglage(v)
}

// JSON renvoie le réglage sous la forme écrite dans fermeture.json (clés présentes seulement).
func (r Reglage) JSON() *valeur.Objet {
	o := valeur.NouvelObjet()
	if len(r.Hotes) > 0 {
		o.Ajouter("hotes", chaines(r.Hotes))
	}
	if len(r.DepotsMaven) > 0 {
		o.Ajouter("depots_maven", chaines(r.DepotsMaven))
	}
	if r.Roues != nil {
		c := valeur.NouvelObjet()
		c.Ajouter("python", r.Roues.Python)
		c.Ajouter("machine", r.Roues.Machine)
		o.Ajouter("roues", c)
	}
	return o
}

func chaines(l []string) []any {
	r := make([]any, len(l))
	for i, s := range l {
		r[i] = s
	}
	return r
}
