package verrous

import (
	"fermeture/internal/commun"
	"fermeture/internal/valeur"
)

// Paquet est un élément de la liste donnée à l'outil : '[{"type": …, "path": …, …}]', comme pour Hermeto et fermer.py.
type Paquet struct {
	Type    string
	Chemin  string
	Options Options
}

// LirePaquets décode la liste des paquets (JSON).
func LirePaquets(t string) ([]Paquet, error) {
	v, err := commun.LireJSON(t)
	if err != nil {
		return nil, err
	}
	l, ok := v.([]any)
	if !ok {
		return nil, refus("paquets : liste attendue")
	}
	var r []Paquet
	for _, x := range l {
		o, err := commun.EstDict(x, "paquet")
		if err != nil {
			return nil, err
		}
		t, ok := o.Get("type").(string)
		if !ok {
			return nil, refus("paquet sans type")
		}
		if _, ok := Lecteurs[t]; !ok {
			return nil, refus("type de paquet inconnu : %s", repr(t))
		}
		p := Paquet{Type: t, Chemin: "."}
		if c, ok := o.Get("path").(string); ok {
			p.Chemin = c
		}
		lst := func(k string) ([]string, bool, error) {
			if !o.A(k) {
				return nil, false, nil
			}
			l, ok := o.Get(k).([]any)
			if !ok {
				return nil, true, refus("paquet : %s doit être une liste", k)
			}
			r := []string{}
			for _, y := range l {
				s, ok := y.(string)
				if !ok {
					return nil, true, refus("paquet : %s illisible", k)
				}
				r = append(r, s)
			}
			return r, true, nil
		}
		if p.Options.RequirementsFiles, p.Options.AReqFiles, err = lst("requirements_files"); err != nil {
			return nil, err
		}
		if p.Options.RequirementsBuildFiles, p.Options.AReqBuild, err = lst("requirements_build_files"); err != nil {
			return nil, err
		}
		if p.Options.Workspaces, p.Options.AWorkspaces, err = lst("workspaces"); err != nil {
			return nil, err
		}
		if a, ok := o.Get("arbre").(*valeur.Objet); ok {
			p.Options.Arbre = map[string]string{}
			for _, k := range a.Cles() {
				if s, ok := a.Get(k).(string); ok {
					p.Options.Arbre[k] = s
				}
			}
		}
		r = append(r, p)
	}
	return r, nil
}

// EntreeJSON donne l'entrée sous la forme du dictionnaire de l'oracle (banc différentiel).
func EntreeJSON(e commun.Entree) *valeur.Objet {
	o := valeur.NouvelObjet()
	opt := func(p *string) any {
		if p == nil {
			return nil
		}
		return *p
	}
	h := valeur.NouvelObjet()
	for _, x := range e.Hashes {
		h.Poser(x.Alg, x.Hex)
	}
	props := make([]any, len(e.Props))
	for i, p := range e.Props {
		props[i] = p
	}
	o.Ajouter("type", e.Type)
	o.Ajouter("nom", e.Nom)
	o.Ajouter("version", opt(e.Version))
	o.Ajouter("source", e.Source)
	o.Ajouter("url", opt(e.URL))
	o.Ajouter("hashes", h)
	o.Ajouter("commit", opt(e.Commit))
	o.Ajouter("depot", opt(e.Depot))
	o.Ajouter("props", props)
	o.Ajouter("motif", opt(e.Motif))
	o.Ajouter("forme", opt(e.Forme))
	if len(e.Qualif) > 0 {
		q := valeur.NouvelObjet()
		for _, x := range e.Qualif {
			q.Ajouter(x[0], x[1])
		}
		o.Ajouter("qualif", q)
	}
	return o
}
