// Package sbom écrit les SBOM de la fermeture (pièce S) : CycloneDX 1.6, avec les mêmes composants que fermer.py
// (empreintes contrôlées, refusés marqués, manques dits), et SPDX 2.3. En plus de l'oracle : les arêtes que portent
// les verrous et les go.mod contrôlés, leur portée quand le verrou la dit, et les licences déclarées dans les
// archives contrôlées. Rien n'est deviné : une arête sans composant est comptée, pas inventée.
package sbom

import (
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/verrous"
)

// Refus d'une entrée ou hors entrée.
type Refus struct {
	Entree *commun.Entree // nil : refus hors entrée (vendor/ de Go)
	Purl   string
	Raison string
}

// Donnees : ce que la fermeture donne au SBOM.
type Donnees struct {
	Nom      string
	Faits    []commun.Entree
	Refusees []Refus // avec entrée, triés comme l'oracle
	Autres   []Refus // sans entrée
	Manques  []string
	Aretes   []verrous.Arete
	Tetes    []verrous.Noeud
	Licences map[string][]string // sha256 du fichier écrit -> licences déclarées
}

// Composant du SBOM : un par PURL (et par fichier quand plusieurs partagent la PURL).
type Composant struct {
	Ref, Nom, Version, Purl string
	Hashes                  [][2]string // (algorithme CycloneDX, valeur), triés
	Props                   [][2]string // (nom, valeur), triés
	Type                    string
	URL                     string
	Licences                []string
	Portee                  string // required | optional | excluded | "" (non dite)
	noeud                   verrous.Noeud
}

// Modele : composants, arêtes résolues et tête.
type Modele struct {
	Nom        string
	Composants []*Composant
	Tete       [][2]string
	Liens      []Lien
	SansCible  int // arêtes dont un bout n'a pas de composant
}

// Lien est une arête entre deux composants (Ref vide : la racine).
type Lien struct {
	De, Vers string
	Portee   string
}

// Algorithmes CycloneDX (ALG de l'oracle).
var alg = map[string]string{"md5": "MD5", "sha1": "SHA-1", "sha256": "SHA-256", "sha384": "SHA-384", "sha512": "SHA-512",
	"sha3_256": "SHA3-256", "sha3_384": "SHA3-384", "sha3_512": "SHA3-512"}

// cdx : propriétés npm de CycloneDX (CDX de l'oracle).
var cdx = map[string]string{"dev": "cdx:npm:package:development", "bundled": "cdx:npm:package:bundled"}

// plateformeGem suit plateforme_gem.
func plateformeGem(e commun.Entree) string {
	u := commun.Val(e.URL)
	n := strings.TrimSuffix(u[strings.LastIndex(u, "/")+1:], ".gem")
	return strings.TrimPrefix(strings.TrimPrefix(n, e.Nom+"-"+commun.Val(e.Version)), "-")
}

// Purls suit purls : PURL de chaque entrée, distincte par fichier ; le .pom d'un artefact Maven prend type=pom.
func Purls(es []commun.Entree) []string {
	base := make([]string, len(es))
	autres := map[string]bool{}
	for i, e := range es {
		base[i] = commun.Purl(e)
		if e.Type == "maven" && !strings.HasSuffix(commun.Val(e.URL), ".pom") {
			autres[base[i]] = true
		}
	}
	for i, e := range es {
		if e.Type == "maven" && strings.HasSuffix(commun.Val(e.URL), ".pom") && autres[base[i]] {
			base[i] += "?type=pom"
		}
	}
	par := map[string]map[string]bool{}
	for i, e := range es {
		if par[base[i]] == nil {
			par[base[i]] = map[string]bool{}
		}
		par[base[i]][commun.Val(e.URL)+"\x00"+commun.Val(e.SHA256)+"\x00"+e.Hashes.Cle()] = true
	}
	r := make([]string, len(es))
	for i, e := range es {
		p := base[i]
		if len(par[base[i]]) > 1 {
			q := ""
			pf := ""
			if e.Type == "gem" {
				pf = plateformeGem(e)
			}
			u := commun.Val(e.URL)
			f := commun.Unquote(u[strings.LastIndex(u, "/")+1:])
			switch {
			case pf != "":
				q = "platform=" + pf
			case f != "" && e.Type != "gem":
				q = "file_name=" + commun.Quote(f, "")
			}
			if q != "" {
				if strings.Contains(p, "?") {
					p += "&" + q
				} else {
					p += "?" + q
				}
			}
		}
		r[i] = p
	}
	return r
}

// Construire suit sbom de l'oracle pour les composants et la tête, puis ajoute arêtes, portée et licences.
func Construire(d Donnees) (*Modele, error) {
	tous := append([]commun.Entree(nil), d.Faits...)
	raisons := make([]*string, len(d.Faits))
	for _, x := range d.Refusees {
		tous = append(tous, *x.Entree)
		r := x.Raison
		raisons = append(raisons, &r)
	}
	ps := Purls(tous)
	fermes := map[string]bool{}
	for i, p := range ps {
		if raisons[i] == nil {
			fermes[p] = true
		}
	}
	type acc struct {
		c      *Composant
		hashes map[[2]string]bool
		props  map[[2]string]bool
		lic    map[string]bool
		dev    bool
		nonDev bool
	}
	comps := map[string]*acc{}
	for i, e := range tous {
		p, raison := ps[i], raisons[i]
		ref := p
		if raison != nil && fermes[p] {
			ref = p + "#non-ferme"
		}
		a, ok := comps[ref]
		if !ok {
			a = &acc{c: &Composant{Ref: ref, Nom: e.Nom, Purl: p, Type: e.Type, noeud: verrous.NoeudDe(e)},
				hashes: map[[2]string]bool{}, props: map[[2]string]bool{}, lic: map[string]bool{}}
			comps[ref] = a
		}
		if e.Version != nil && *e.Version != "" {
			a.c.Version = *e.Version
		}
		if a.c.URL == "" {
			a.c.URL = commun.Val(e.URL)
		}
		if raison == nil {
			for _, h := range e.Hashes {
				if n, ok := alg[h.Alg]; ok && e.Type != "golang" {
					a.hashes[[2]string{n, h.Hex}] = true
				}
			}
			if e.SHA256 != nil {
				a.hashes[[2]string{"SHA-256", *e.SHA256}] = true
				for _, l := range d.Licences[*e.SHA256] {
					a.lic[l] = true
				}
			}
			if h1, ok := e.Hashes.Get("h1"); ok && h1 != "" {
				a.props[[2]string{"supply-chain:go:h1", h1}] = true
			}
		} else {
			a.props[[2]string{"supply-chain:non-ferme", *raison}] = true
			for _, h := range e.Hashes {
				a.props[[2]string{"supply-chain:verrou:" + h.Alg, h.Hex}] = true
			}
			for al, vs := range e.Valeurs {
				for _, v := range vs {
					a.props[[2]string{"supply-chain:verrou:" + al, v}] = true
				}
			}
			if e.Forme != nil {
				a.props[[2]string{"supply-chain:verrou-forme", *e.Forme}] = true
			}
		}
		for _, l := range e.Licences {
			a.lic[l] = true
		}
		for _, x := range e.Props {
			n := "supply-chain:" + x
			if c, ok := cdx[x]; ok && e.Type == "npm" {
				n = c
			}
			a.props[[2]string{n, "true"}] = true
		}
		if e.Source == "local" {
			a.props[[2]string{"supply-chain:interne", "true"}] = true
		}
		if e.Note != nil {
			a.props[[2]string{"supply-chain:note", *e.Note}] = true
		}
		if e.Commit != nil {
			a.props[[2]string{"supply-chain:commit", *e.Commit}] = true
		}
		if e.Motif != nil {
			a.props[[2]string{"supply-chain:a-completer", *e.Motif}] = true
		}
		if commun.A(e.Props, "dev") || commun.A(e.Props, "build") {
			a.dev = true
		} else if e.PorteeLue && e.Source != "local" {
			a.nonDev = true
		}
	}
	var tete [][2]string
	for _, x := range d.Autres {
		if a, ok := comps[x.Purl]; ok && strings.HasPrefix(x.Raison, "vendor/") {
			a.props[[2]string{"supply-chain:vendor-refuse", x.Raison}] = true
		} else {
			tete = append(tete, [2]string{"supply-chain:refus-hors-composant", x.Purl + " : " + x.Raison})
		}
	}
	m := &Modele{Nom: d.Nom}
	refs := make([]string, 0, len(comps))
	for k := range comps {
		refs = append(refs, k)
	}
	sort.Strings(refs)
	for _, k := range refs {
		a := comps[k]
		nonFerme := false
		for p := range a.props {
			if p[0] == "supply-chain:non-ferme" {
				nonFerme = true
			}
		}
		if len(a.hashes) > 0 && nonFerme {
			return nil, commun.Refuser("SBOM : %s à la fois fermé et refusé", k)
		}
		a.c.Hashes = trier(a.hashes)
		a.c.Props = trier(a.props)
		for l := range a.lic {
			a.c.Licences = append(a.c.Licences, l)
		}
		sort.Strings(a.c.Licences)
		switch {
		case a.dev && !a.nonDev:
			a.c.Portee = "excluded"
		case a.nonDev:
			a.c.Portee = "required"
		}
		m.Composants = append(m.Composants, a.c)
	}
	complet := len(d.Refusees) == 0 && len(d.Autres) == 0 && len(d.Manques) == 0
	oui := map[bool]string{true: "oui", false: "non"}[complet]
	m.Tete = [][2]string{{"supply-chain:fermeture-complete", oui}, {"supply-chain:refus", itoa(len(d.Refusees) + len(d.Autres))}}
	manques := append([]string(nil), d.Manques...)
	sort.Strings(manques)
	for _, x := range manques {
		m.Tete = append(m.Tete, [2]string{"supply-chain:manque", x})
	}
	sort.Slice(tete, func(i, j int) bool {
		return tete[i][0] < tete[j][0] || tete[i][0] == tete[j][0] && tete[i][1] < tete[j][1]
	})
	m.Tete = append(m.Tete, tete...)
	m.relier(d)
	return m, nil
}

func trier(s map[[2]string]bool) [][2]string {
	r := make([][2]string, 0, len(s))
	for x := range s {
		r = append(r, x)
	}
	sort.Slice(r, func(i, j int) bool { return r[i][0] < r[j][0] || r[i][0] == r[j][0] && r[i][1] < r[j][1] })
	return r
}

// relier résout les arêtes des verrous vers les composants (par type, nom et version) ; la racine du SBOM dépend
// des paquets du projet (têtes). Une arête vers un nœud sans composant est comptée, jamais inventée.
func (m *Modele) relier(d Donnees) {
	par := map[verrous.Noeud][]string{}
	for _, c := range m.Composants {
		if strings.HasSuffix(c.Ref, "#non-ferme") {
			continue
		}
		par[c.noeud] = append(par[c.noeud], c.Ref)
	}
	vus := map[Lien]bool{}
	ajouter := func(l Lien) {
		if l.De == l.Vers || vus[l] {
			return
		}
		vus[l] = true
		m.Liens = append(m.Liens, l)
	}
	refsDe := func(n verrous.Noeud) []string {
		if n.Racine {
			return []string{""}
		}
		return par[n]
	}
	for _, t := range d.Tetes {
		for _, r := range refsDe(t) {
			ajouter(Lien{"", r, verrous.Inconnue})
		}
	}
	for _, a := range d.Aretes {
		de, vers := refsDe(a.De), refsDe(a.Vers)
		if len(de) == 0 || len(vers) == 0 {
			m.SansCible++
			continue
		}
		for _, x := range de {
			for _, y := range vers {
				ajouter(Lien{x, y, a.Portee})
			}
		}
	}
	sort.Slice(m.Liens, func(i, j int) bool {
		a, b := m.Liens[i], m.Liens[j]
		return a.De < b.De || a.De == b.De && (a.Vers < b.Vers || a.Vers == b.Vers && a.Portee < b.Portee)
	})
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	s := ""
	for n > 0 {
		s = string(rune('0'+n%10)) + s
		n /= 10
	}
	return s
}
