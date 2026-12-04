package fermeture

import (
	"sync"

	"fermeture/internal/commun"
	"fermeture/internal/empreinte"
	"fermeture/internal/reseau"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// Proposition : complément à relire, clé (adresse ou PURL) vers empreintes.
type Proposition struct {
	Cles   []string
	Valeur map[string]commun.Empreintes
	Refus  []RefusPurl
}

// Proposer suit proposer : pour chaque entrée sans empreinte, celle que publie le registre (confiance au premier
// relevé, dite comme telle) ; .pom de Maven et recettes conan : le fichier est relevé et haché.
func Proposer(src string, paquets []verrous.Paquet, net reseau.Telechargeur) (Proposition, error) {
	src = commun.Resoudre(src)
	lu, err := Lire(src, paquets)
	if err != nil {
		return Proposition{}, err
	}
	f := Nouvelle("", nil, false, Reglage{}, net, "")
	var es []commun.Entree
	for _, e := range lu.Entrees {
		if (e.Source == "registre" || e.Source == "url") && len(e.Hashes) == 0 && e.Motif != nil && *e.Motif != commun.Embarque {
			es = append(es, e)
		}
	}
	type res struct {
		paires [][2]any
		refus  *RefusPurl
	}
	resultats := make([]res, len(es))
	sem := make(chan struct{}, 8)
	var wg sync.WaitGroup
	for i, e := range es {
		wg.Add(1)
		sem <- struct{}{}
		go func(i int, e commun.Entree) {
			defer func() { <-sem; wg.Done() }()
			p, err := f.proposerUne(e)
			if err != nil {
				resultats[i] = res{refus: &RefusPurl{commun.Purl(e), err.Error()}}
				return
			}
			resultats[i] = res{paires: p}
		}(i, e)
	}
	wg.Wait()
	r := Proposition{Valeur: map[string]commun.Empreintes{}}
	for _, x := range resultats {
		if x.refus != nil {
			r.Refus = append(r.Refus, *x.refus)
		}
		for _, p := range x.paires {
			k := p[0].(string)
			if _, ok := r.Valeur[k]; !ok {
				r.Cles = append(r.Cles, k)
			}
			r.Valeur[k] = p[1].(commun.Empreintes)
		}
	}
	return r, nil
}

func (f *Fermeture) proposerUne(e commun.Entree) ([][2]any, error) {
	if e.Type == "conan" {
		bs, err := f.recetteConan(e)
		if err != nil {
			return nil, err
		}
		var r [][2]any
		for _, n := range sortedKeys(bs) {
			r = append(r, [2]any{bs[n].url, commun.Empreintes{{Alg: "sha256", Hex: empreinte.SHA256(bs[n].b)}}})
		}
		return r, nil
	}
	if commun.Val(e.Motif) == PomDerive {
		b, err := f.Net.Get(commun.Val(e.URL), "")
		if err != nil {
			return nil, err
		}
		return [][2]any{{cleComplement(e), commun.Empreintes{{Alg: "sha256", Hex: empreinte.SHA256(b)}}}}, nil
	}
	if e.Source != "registre" || (e.Type == "npm" && e.URL != nil && *e.URL != "") {
		return nil, commun.Refuser("pas de registre connu pour cette entrée")
	}
	var u string
	switch e.Type {
	case "gem":
		pf := plateformeGemE(e)
		if pf == "" {
			pf = "ruby"
		}
		u = "https://rubygems.org/api/v2/rubygems/" + e.Nom + "/versions/" + version(e) + ".json?platform=" + pf
	case "npm":
		u = "https://registry.npmjs.org/" + e.Nom + "/" + version(e)
	case "pypi":
		u = "https://pypi.org/pypi/" + e.Nom + "/" + version(e) + "/json"
	default:
		return nil, commun.Refuser("pas de registre connu pour cette entrée")
	}
	b, err := f.Net.Get(u, "")
	if err != nil {
		return nil, err
	}
	v, err := commun.LireJSON(string(b))
	if err != nil {
		return nil, err
	}
	d, _ := v.(*valeur.Objet)
	var h commun.Empreintes
	switch e.Type {
	case "gem":
		s, ok := d.Get("sha").(string)
		if !ok {
			return nil, commun.Refuser("'sha'")
		}
		h = commun.Empreintes{{Alg: "sha256", Hex: s}}
	case "npm":
		dist, _ := d.Get("dist").(*valeur.Objet)
		s, ok := dist.Get("integrity").(string)
		if !ok {
			return nil, commun.Refuser("'integrity'")
		}
		if h, err = commun.SRI(s); err != nil {
			return nil, err
		}
	case "pypi":
		urls, _ := d.Get("urls").([]any)
		for _, x := range urls {
			o, _ := x.(*valeur.Objet)
			if o.Get("packagetype") == "sdist" {
				dg, _ := o.Get("digests").(*valeur.Objet)
				if s, ok := dg.Get("sha256").(string); ok {
					h = commun.Empreintes{{Alg: "sha256", Hex: s}}
					break
				}
			}
		}
		if h == nil {
			return nil, commun.Refuser("aucune archive source")
		}
	}
	return [][2]any{{cleComplement(e), h}}, nil
}

func plateformeGemE(e commun.Entree) string {
	u := commun.Val(e.URL)
	n := u[lastSlash(u)+1:]
	if len(n) > 4 && n[len(n)-4:] == ".gem" {
		n = n[:len(n)-4]
	}
	p := e.Nom + "-" + commun.Val(e.Version)
	if len(n) >= len(p) && n[:len(p)] == p {
		n = n[len(p):]
	}
	if len(n) > 0 && n[0] == '-' {
		n = n[1:]
	}
	return n
}

func lastSlash(s string) int {
	for i := len(s) - 1; i >= 0; i-- {
		if s[i] == '/' {
			return i
		}
	}
	return -1
}

// LireComplement lit un complément relu : {adresse ou purl: {alg: hex}}, chaque empreinte contrôlée.
func LireComplement(f string) (map[string]commun.Empreintes, error) {
	t, err := commun.Texte(f)
	if err != nil {
		return nil, err
	}
	v, err := commun.LireJSON(t)
	if err != nil {
		return nil, err
	}
	d, err := commun.EstDict(v, "complément")
	if err != nil {
		return nil, err
	}
	r := map[string]commun.Empreintes{}
	for _, k := range d.Cles() {
		o, err := commun.EstDict(d.Get(k), "complément, "+k)
		if err != nil {
			return nil, err
		}
		var h commun.Empreintes
		for _, a := range o.Cles() {
			s, _ := o.Get(a).(string)
			x, err := commun.Hexa(a, s)
			if err != nil {
				return nil, err
			}
			h = h.Fusion(x)
		}
		r[k] = h
	}
	return r, nil
}
