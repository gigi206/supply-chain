package verrous

import (
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/valeur"
)

var (
	reSansPairs  = regexp.MustCompile(`\(.*\)$`)
	reJSR        = regexp.MustCompile(`^@jsr/([^_]+)__(.+)$`)
	reVersionPn  = regexp.MustCompile(`^\p{Nd}+\.\p{Nd}+\.\p{Nd}+(?:[-+][0-9A-Za-z.+\-]+)?$`)
	clesResPnpm  = map[string]bool{"integrity": true, "tarball": true, "type": true, "repo": true, "commit": true, "directory": true, "gitHosted": true, "path": true}
)

func sansPairs(k string) string { return reSansPairs.ReplaceAllString(k, "") }

func jsr(nom string) string {
	if m := reJSR.FindStringSubmatch(nom); m != nil {
		return "@" + m[1] + "/" + m[2]
	}
	return nom
}

// clePnpm suit _pnpm_cle : (nom, référence) d'une clé de packages.
func clePnpm(cle string) (string, string, error) {
	if len(cle) < 2 || strings.IndexByte(cle[1:], '@') < 0 {
		return "", "", refus("pnpm-lock.yaml : clé %s", repr(cle))
	}
	i := strings.IndexByte(cle[1:], '@') + 1
	n, err := nomNpm(cle[:i])
	return n, cle[i+1:], err
}

// pnpm suit javascript.pnpm (verrou 9.0). Arêtes : importers et snapshots.
func pnpm(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "pnpm-lock.yaml"))
	if err != nil {
		return Lecture{}, err
	}
	v, err := lireYAML(t, "pnpm-lock.yaml")
	if err != nil {
		return Lecture{}, err
	}
	d, err := commun.EstDict(v, "pnpm-lock.yaml")
	if err != nil {
		return Lecture{}, err
	}
	if d.Get("lockfileVersion") != "9.0" {
		return Lecture{}, refus("pnpm-lock.yaml de version %s non prévue", repr(d.Get("lockfileVersion")))
	}
	if valeur.Vrai(d.Get("catalogs")) {
		if err := catalogues(base, d); err != nil {
			return Lecture{}, err
		}
	}
	paquets, _ := ouVide(d.Get("packages")).(*valeur.Objet)
	ref := func(n string, v any) (string, error) {
		s, ok := v.(string)
		if !ok {
			return "", refus("pnpm-lock.yaml : version illisible %s %s", n, repr(v))
		}
		s = sansPairs(s)
		if paquets != nil && paquets.A(s) {
			return s, nil
		}
		return n + "@" + s, nil
	}
	snaps, err := commun.DictOuVide(d.Get("snapshots"), "snapshots")
	if err != nil {
		return Lecture{}, err
	}
	gr := map[string][]string{}
	type dep struct{ vers, portee string }
	liens := map[string][]dep{}
	for _, k := range snaps.Cles() {
		s, err := commun.EstDict(ouVide(snaps.Get(k)), k)
		if err != nil {
			return Lecture{}, err
		}
		kk := sansPairs(k)
		if _, ok := gr[kk]; !ok {
			gr[kk] = []string{}
		}
		for _, sec := range [][2]string{{"dependencies", Execution}, {"optionalDependencies", Option}} {
			o, err := commun.EstDict(ouVide(s.Get(sec[0])), sec[0])
			if err != nil {
				return Lecture{}, err
			}
			for _, n := range o.Cles() {
				x, err := ref(n, o.Get(n))
				if err != nil {
					return Lecture{}, err
				}
				gr[kk] = append(gr[kk], x)
				liens[kk] = append(liens[kk], dep{x, sec[1]})
			}
		}
	}
	importers, err := commun.EstDict(d.Get("importers"), "importers")
	if err != nil {
		return Lecture{}, err
	}
	var prod []string
	var r []commun.Entree
	var g graphe
	noeudImp := map[string]Noeud{}
	type depImp struct {
		de           string
		n, v, portee string
	}
	var depsImp []depImp
	for _, chemin := range importers.Cles() {
		imp, err := commun.EstDict(ouVide(importers.Get(chemin)), chemin)
		if err != nil {
			return Lecture{}, err
		}
		dd, err := commun.Dans(base, chemin)
		if err != nil {
			return Lecture{}, err
		}
		pj, err := dictFichier(filepath.Join(dd, "package.json"), "package.json")
		if err != nil {
			return Lecture{}, err
		}
		for _, s := range sectionsDeps {
			lu := valeur.NouvelObjet()
			sec, _ := ouVide(imp.Get(s)).(*valeur.Objet)
			if sec == nil {
				return Lecture{}, refus("pnpm-lock.yaml : %s illisible", s)
			}
			for _, n := range sec.Cles() {
				o, ok := sec.Get(n).(*valeur.Objet)
				if !ok || !o.A("specifier") {
					return Lecture{}, refus("pnpm-lock.yaml : %s %s sans specifier", chemin, n)
				}
				lu.Ajouter(n, o.Get("specifier"))
			}
			if !valeur.Egal(lu, ouVide(pj.Get(s))) {
				return Lecture{}, refus("pnpm-lock.yaml ne suit pas package.json : %s %s", chemin, s)
			}
		}
		for _, sec := range [][2]string{{"dependencies", Execution}, {"optionalDependencies", Option}, {"devDependencies", Dev}} {
			o, err := commun.EstDict(ouVide(imp.Get(sec[0])), sec[0])
			if err != nil {
				return Lecture{}, err
			}
			for _, n := range o.Cles() {
				x, err := commun.EstDict(o.Get(n), n)
				if err != nil {
					return Lecture{}, err
				}
				if !x.A("version") {
					if sec[0] == "devDependencies" {
						continue
					}
					return Lecture{}, refus("pnpm-lock.yaml : %s %s sans version", chemin, n)
				}
				if sec[0] != "devDependencies" {
					y, err := ref(n, x.Get("version"))
					if err != nil {
						return Lecture{}, err
					}
					prod = append(prod, y)
				}
				vs, _ := x.Get("version").(string)
				depsImp = append(depsImp, depImp{chemin, n, vs, sec[1]})
			}
		}
		e, err := localJS(racine, cheminSous(sous, chemin))
		if err != nil {
			return Lecture{}, err
		}
		if e != nil {
			r = append(r, *e)
			noeudImp[chemin] = NoeudDe(*e)
			if chemin == "." {
				g.tete(NoeudDe(*e))
			}
		}
	}
	servent := commun.Atteints(gr, prod)
	pk, err := commun.EstDict(ouVide(d.Get("packages")), "packages")
	if err != nil {
		return Lecture{}, err
	}
	noeud := map[string]Noeud{}
	for _, k := range pk.Cles() {
		nom, reste, err := clePnpm(k)
		if err != nil {
			return Lecture{}, err
		}
		p, err := commun.EstDict(pk.Get(k), k)
		if err != nil {
			return Lecture{}, err
		}
		res, err := commun.EstDict(p.Get("resolution"), "résolution de "+k)
		if err != nil {
			return Lecture{}, err
		}
		for _, c := range res.Cles() {
			if !clesResPnpm[c] {
				cs := res.Cles()
				sort.Strings(cs)
				return Lecture{}, refus("pnpm-lock.yaml : résolution non prévue %s %s", k, repr(cs))
			}
		}
		var ver any = p.Get("version")
		if !valeur.Vrai(ver) {
			ver = reste
		}
		var props []string
		if !servent[k] {
			props = []string{"dev"}
		}
		var h commun.Empreintes
		if res.A("integrity") {
			s, ok := res.Get("integrity").(string)
			if !ok {
				return Lecture{}, refus("pnpm-lock.yaml : integrity illisible %s", k)
			}
			if h, err = commun.SRI(s); err != nil {
				return Lecture{}, err
			}
		}
		var e commun.Entree
		typ := res.Get("type")
		switch {
		case typ == "git":
			var com *string
			if c := res.Get("commit"); c != nil {
				cs, ok := c.(string)
				if !ok {
					return Lecture{}, refus("commit illisible : %s %s", nom, repr(c))
				}
				com = &cs
			}
			e, err = commun.NouvelleEntree("npm", nom, ver, "git", commun.Opts{Commit: com, Depot: optChaine(res.Get("repo")), Props: props})
		case typ == "directory" || res.A("directory"):
			dir, _ := res.Get("directory").(string)
			x, err2 := localJS(base, dir)
			if err2 != nil {
				return Lecture{}, err2
			}
			if x != nil {
				e = *x
			} else {
				e, err = commun.NouvelleEntree("npm", nom, p.Get("version"), "local", commun.Opts{URL: commun.S(dir)})
			}
		case res.A("type"):
			return Lecture{}, refus("pnpm-lock.yaml : résolution non prévue %s %s", k, repr(typ))
		case res.A("tarball"):
			source, url, com, err2 := adresseJS(res.Get("tarball"))
			if err2 != nil {
				return Lecture{}, err2
			}
			e, err = commun.NouvelleEntree("npm", jsr(nom), ver, source, commun.Opts{URL: commun.S(url), Hashes: h, Commit: com, Props: props})
		default:
			vs, ok := ver.(string)
			if !ok || !reVersionPn.MatchString(vs) {
				return Lecture{}, refus("pnpm-lock.yaml : version %s", repr(ver))
			}
			e, err = commun.NouvelleEntree("npm", nom, ver, "registre", commun.Opts{Hashes: h, Props: props})
		}
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, e)
		noeud[k] = NoeudDe(e)
	}
	// arêtes : importers vers leurs dépendances (liens « link: » vers l'importer cible), puis snapshots
	for _, x := range depsImp {
		de, ok := noeudImp[x.de]
		if !ok {
			continue
		}
		if strings.HasPrefix(x.v, "link:") {
			cible := path.Clean(path.Join(x.de, strings.TrimPrefix(x.v, "link:")))
			if n, ok := noeudImp[cible]; ok {
				g.lier(de, n, x.portee)
			}
			continue
		}
		k, err := ref(x.n, x.v)
		if err != nil {
			continue
		}
		if n, ok := noeud[k]; ok {
			g.lier(de, n, x.portee)
		}
	}
	for _, k := range snaps.Cles() {
		kk := sansPairs(k)
		de, ok := noeud[kk]
		if !ok {
			continue
		}
		for _, l := range liens[kk] {
			if n, ok := noeud[l.vers]; ok {
				g.lier(de, n, l.portee)
			}
		}
		liens[kk] = nil
	}
	return g.lecture(r), nil
}

// catalogues : les catalogues du verrou doivent suivre pnpm-workspace.yaml.
func catalogues(base string, d *valeur.Objet) error {
	t, err := commun.Texte(filepath.Join(base, "pnpm-workspace.yaml"))
	if err != nil {
		return err
	}
	v, err := lireYAML(t, "pnpm-workspace.yaml")
	if err != nil {
		return err
	}
	ws, err := commun.EstDict(ouVide(v), "pnpm-workspace.yaml")
	if err != nil {
		return err
	}
	voulus := valeur.NouvelObjet()
	voulus.Poser("default", ouVide(ws.Get("catalog")))
	cs, err := commun.EstDict(ouVide(ws.Get("catalogs")), "catalogs")
	if err != nil {
		return err
	}
	for _, k := range cs.Cles() {
		voulus.Poser(k, cs.Get(k))
	}
	cats, err := commun.EstDict(d.Get("catalogs"), "catalogs")
	if err != nil {
		return err
	}
	for _, c := range cats.Cles() {
		ps, err := commun.EstDict(cats.Get(c), c)
		if err != nil {
			return err
		}
		for _, n := range ps.Cles() {
			vc, err := commun.EstDict(ouVide(voulus.Get(c)), c)
			if err != nil {
				return err
			}
			vn, err := commun.EstDict(ps.Get(n), n)
			if err != nil {
				return err
			}
			if !valeur.Egal(vc.Get(n), vn.Get("specifier")) {
				return refus("pnpm-lock.yaml ne suit pas pnpm-workspace.yaml : catalogue %s, %s", c, n)
			}
		}
	}
	return nil
}
