package verrous

import (
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/format/tomlstrict"
	"fermeture/internal/pyrepr"
	"fermeture/internal/valeur"
)

// Options de requirements admises sur une ligne (les autres sont refusées).
var optionsSurLigne = map[string]bool{"--index-url": true, "-i": true, "--extra-index-url": true, "--trusted-host": true,
	"--no-binary": true, "--only-binary": true, "--prefer-binary": true, "--pre": true, "--require-hashes": true,
	"--no-index": true, "--use-feature": true}

const nomPy = `[A-Za-z0-9](?:[A-Za-z0-9._\-]*[A-Za-z0-9])?`

var (
	reComment   = regexp.MustCompile(`(^|[` + commun.BlancPy + `])#.*$`)
	reHashOpt   = regexp.MustCompile(`[` + commun.BlancPy + `]--hash[= ]([^` + commun.BlancPy + `]+)`)
	reHashSuppr = regexp.MustCompile(`[` + commun.BlancPy + `]--hash[= ][^` + commun.BlancPy + `]+`)
	reSchema    = regexp.MustCompile(`://`)
	reFige      = regexp.MustCompile(`^(` + nomPy + `)[` + commun.BlancPy + `]*(?:\[[^\]]*\])?[` + commun.BlancPy + `]*===?[` + commun.BlancPy + `]*([A-Za-z0-9][A-Za-z0-9.!+_\-]*)$`)
	reArobase   = regexp.MustCompile(`^(` + nomPy + `)[` + commun.BlancPy + `]*(?:\[[^\]]*\])?[` + commun.BlancPy + `]*@[` + commun.BlancPy + `]*([^` + commun.BlancPy + `]+)$`)
	reGitPy     = regexp.MustCompile(`^git\+([a-z]+://[^@#]+(?:@[^@#/]+/[^@#]+)?)@([0-9a-f]{40})(?:#.*)?$`)
	reEgg       = regexp.MustCompile(`#(?:.*&)?egg=([^&\[]+)`)
	reIndex     = regexp.MustCompile(`^(?:--index-url|-i)[= ][` + commun.BlancPy + `]*([^` + commun.BlancPy + `]+)`)
	reInclus    = regexp.MustCompile(`^(?:-r|--requirement)[= ]?[` + commun.BlancPy + `]*([^` + commun.BlancPy + `]+)$`)
	reOption    = regexp.MustCompile(`[= ]`)
	reGitUV     = regexp.MustCompile(`^([^#?]+)(?:\?[^#]*)?#([0-9a-f]{40})$`)
)

// lireTOML lit un TOML strict (cargo, uv, poetry, pyproject).
func lireTOML(t string) (*valeur.Objet, error) {
	d, err := tomlstrict.Lire(t)
	if err != nil {
		return nil, refus("TOML illisible : %v", err)
	}
	return d, nil
}

// lignesReq suit _lignes : continuations recollées, commentaires retirés.
func lignesReq(t string) ([]string, error) {
	var r []string
	cour := ""
	for _, l := range strings.Split(strings.ReplaceAll(t, "\r\n", "\n"), "\n") {
		if strings.HasPrefix(commun.StripPy(l), "#") && cour == "" {
			continue
		}
		if loc := reComment.FindStringIndex(l); loc != nil {
			l = l[:loc[0]] + l[loc[1]:]
		}
		if strings.HasSuffix(l, `\`) {
			cour += l[:len(l)-1] + " "
			continue
		}
		cour += l
		if s := commun.StripPy(cour); s != "" {
			r = append(r, s)
		}
		cour = ""
	}
	if commun.StripPy(cour) != "" {
		return nil, refus("requirements : continuation sans suite")
	}
	return r, nil
}

// paireEmp garde les empreintes d'une exigence : algorithme tel qu'écrit, valeurs dans l'ordre d'arrivée.
type paireEmp struct {
	alg string
	vs  []string
}

type empreintesReq []paireEmp

func (h empreintesReq) ajouter(alg, v string) (empreintesReq, error) {
	if _, err := commun.Hexa(alg, v); err != nil {
		return nil, err
	}
	for i := range h {
		if h[i].alg == alg {
			if !commun.A(h[i].vs, v) {
				h[i].vs = append(h[i].vs, v)
			}
			return h, nil
		}
	}
	return append(h, paireEmp{alg, []string{v}}), nil
}

// exigence suit _exigence : une ligne de requirements vers ses entrées.
func exigence(l string, props []string, index *string) ([]commun.Entree, error) {
	var h empreintesReq
	var err error
	hs := reHashOpt.FindAllStringSubmatch(l, -1)
	corps := commun.StripPy(reHashSuppr.ReplaceAllString(l, ""))
	switch {
	case strings.Contains(corps, " ;"):
		corps, _, _ = strings.Cut(corps, " ;")
	case !reSchema.MatchString(corps):
		corps, _, _ = strings.Cut(corps, ";")
	}
	corps = commun.StripPy(corps)
	for _, x := range hs {
		alg, v, _ := strings.Cut(x[1], ":")
		if h, err = h.ajouter(alg, v); err != nil {
			return nil, err
		}
	}
	if m := reFige.FindStringSubmatch(corps); m != nil {
		var r []commun.Entree
		tri := append(empreintesReq(nil), h...)
		sort.Slice(tri, func(i, j int) bool { return tri[i].alg < tri[j].alg })
		for _, p := range tri {
			vs := append([]string(nil), p.vs...)
			sort.Strings(vs)
			for _, v := range vs {
				e, err := commun.NouvelleEntree("pypi", commun.NomPypi(m[1]), m[2], "registre",
					commun.Opts{Hashes: commun.Empreintes{{Alg: p.alg, Hex: v}}, Props: props, URL: index})
				if err != nil {
					return nil, err
				}
				r = append(r, e)
			}
		}
		if len(r) > 0 {
			return r, nil
		}
		e, err := commun.NouvelleEntree("pypi", commun.NomPypi(m[1]), m[2], "registre", commun.Opts{Props: props, URL: index})
		if err != nil {
			return nil, err
		}
		return []commun.Entree{e}, nil
	}
	nom, u := "", corps
	if m := reArobase.FindStringSubmatch(corps); m != nil {
		nom, u = m[1], m[2]
	}
	if strings.HasPrefix(u, "git+") {
		m := reGitPy.FindStringSubmatch(u)
		if m == nil {
			return nil, refus("dépendance git sans commit entier : %s", repr(u))
		}
		if nom == "" {
			if e := reEgg.FindStringSubmatch(u); e != nil {
				nom = e[1]
			}
		}
		if nom == "" {
			return nil, refus("dépendance git sans nom : %s", repr(u))
		}
		e, err := commun.NouvelleEntree("pypi", commun.NomPypi(nom), nil, "git", commun.Opts{Commit: commun.S(m[2]), Depot: commun.S(m[1]), Props: props})
		if err != nil {
			return nil, err
		}
		return []commun.Entree{e}, nil
	}
	p := commun.Decouper(u)
	if (p.Scheme == "http" || p.Scheme == "https") && p.Hote() != "" {
		frag := valeur.NouvelObjet()
		for _, x := range strings.Split(p.Fragment, "&") {
			if k, v, ok := strings.Cut(x, "="); ok {
				frag.Poser(k, v)
			}
		}
		if nom == "" && frag.A("egg") {
			nom, _, _ = strings.Cut(frag.Get("egg").(string), "[")
		}
		if nom == "" {
			return nil, refus("URL sans nom : %s", repr(u))
		}
		for _, alg := range []string{"sha256", "sha512", "cachito_hash"} {
			if frag.A(alg) {
				fv := frag.Get(alg).(string)
				a, v := alg, fv
				if x, y, ok := strings.Cut(fv, ":"); ok {
					a, v = x, y
				}
				if h, err = h.ajouter(a, v); err != nil {
					return nil, err
				}
			}
		}
		total, plusieurs := 0, false
		for _, x := range h {
			total += len(x.vs)
			plusieurs = plusieurs || len(x.vs) > 1
		}
		if total > 1 && plusieurs {
			return nil, refus("URL à plusieurs empreintes : %s", repr(u))
		}
		var emp commun.Empreintes
		for _, x := range h {
			emp = append(emp, commun.Empreinte{Alg: x.alg, Hex: x.vs[0]})
		}
		sans, _, _ := strings.Cut(u, "#")
		e, err := commun.NouvelleEntree("pypi", commun.NomPypi(nom), nil, "url", commun.Opts{URL: commun.S(sans), Hashes: emp, Props: props})
		if err != nil {
			return nil, err
		}
		return []commun.Entree{e}, nil
	}
	return nil, refus("exigence non figée ou chemin local : %s", repr(pyrepr.Tronque(l, 120)))
}

// requirements suit python.requirements : inclusions suivies, boucles refusées.
func requirements(base, f string, props []string, vus map[string]bool) ([]commun.Entree, error) {
	p, err := commun.Dans(base, f)
	if err != nil {
		return nil, err
	}
	if vus[p] {
		return nil, refus("requirements : inclusion en boucle %s", f)
	}
	vus[p] = true
	t, err := commun.Texte(p)
	if err != nil {
		return nil, err
	}
	lignes, err := lignesReq(t)
	if err != nil {
		return nil, err
	}
	var index *string
	for _, l := range lignes {
		if m := reIndex.FindStringSubmatch(l); m != nil {
			index = commun.S(m[1])
		}
	}
	var r []commun.Entree
	for _, l := range lignes {
		if m := reInclus.FindStringSubmatch(l); m != nil {
			// (p.parent / inclus).relative_to(base) : lexical, « .. » gardé jusqu'à dans()
			joint, b := commun.Joindre(filepath.Dir(p), m[1]), commun.Resoudre(base)
			if !strings.HasPrefix(joint, b+"/") {
				return nil, refus("requirements : inclusion hors des sources %s", m[1])
			}
			rel := joint[len(b)+1:]
			x, err := requirements(base, rel, props, vus)
			if err != nil {
				return nil, err
			}
			r = append(r, x...)
		} else if strings.HasPrefix(l, "-") {
			if !optionsSurLigne[reOption.Split(l, 2)[0]] {
				return nil, refus("requirements : option non prévue %s", repr(l))
			}
		} else {
			x, err := exigence(l, props, index)
			if err != nil {
				return nil, err
			}
			r = append(r, x...)
		}
	}
	return r, nil
}

// projetPy suit _projet : le paquet du projet d'après pyproject.toml.
func projetPy(base, sous string) ([]commun.Entree, error) {
	f := filepath.Join(base, "pyproject.toml")
	if !commun.EstFichier(f) {
		return nil, nil
	}
	t, err := commun.Texte(f)
	if err != nil {
		return nil, err
	}
	d, err := lireTOML(t)
	if err != nil {
		return nil, err
	}
	p, ok := ouVide(d.Get("project")).(*valeur.Objet)
	if !ok {
		return nil, refus("pyproject.toml : project illisible")
	}
	n, ok := p.Get("name").(string)
	if !valeur.Vrai(p.Get("name")) {
		return nil, nil
	}
	if !ok {
		return nil, refus("pyproject.toml : nom illisible")
	}
	var v any
	if s, ok := p.Get("version").(string); ok {
		v = s
	}
	e, err := commun.NouvelleEntree("pypi", commun.NomPypi(n), v, "local", commun.Opts{URL: commun.S(sous)})
	if err != nil {
		return nil, err
	}
	return []commun.Entree{e}, nil
}

func pip(racine, sous string, o Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	fichiers := o.RequirementsFiles
	if !o.AReqFiles {
		fichiers = nil
		if commun.EstFichier(filepath.Join(base, "requirements.txt")) {
			fichiers = []string{"requirements.txt"}
		}
	}
	build := o.RequirementsBuildFiles
	if !o.AReqBuild {
		build = nil
		if commun.EstFichier(filepath.Join(base, "requirements-build.txt")) {
			build = []string{"requirements-build.txt"}
		}
	}
	r, err := projetPy(base, sous)
	if err != nil {
		return Lecture{}, err
	}
	var g graphe
	if len(r) > 0 {
		g.tete(NoeudDe(r[0]))
	}
	for _, f := range fichiers {
		x, err := requirements(base, f, nil, map[string]bool{})
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, x...)
	}
	for _, f := range build {
		x, err := requirements(base, f, []string{"build"}, map[string]bool{})
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, x...)
	}
	return g.lecture(r), nil
}

// empUV suit emp et la conversion par hexa de uv.
func empUV(x *valeur.Objet) (commun.Empreintes, error) {
	if !x.A("hash") {
		return nil, nil
	}
	s, ok := x.Get("hash").(string)
	a, v, ok2 := strings.Cut(s, ":")
	if !ok || !ok2 {
		return nil, refus("uv.lock : empreinte illisible %s", repr(x.Get("hash")))
	}
	return commun.Hexa(a, v)
}

var genresUV = []string{"registry", "git", "url", "path", "editable", "virtual", "directory"}

func uv(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "uv.lock"))
	if err != nil {
		return Lecture{}, err
	}
	d, err := lireTOML(t)
	if err != nil {
		return Lecture{}, err
	}
	if !valeur.EgalEntier(d.Get("version"), 1) {
		return Lecture{}, refus("uv.lock de version %s non prévue", repr(d.Get("version")))
	}
	var r []commun.Entree
	var g graphe
	paquets, err := iterGet(d, "package")
	if err != nil {
		return Lecture{}, err
	}
	noeuds := map[string][]Noeud{}
	for _, pv := range paquets {
		p, ok := pv.(*valeur.Objet)
		if !ok {
			return Lecture{}, refus("uv.lock : paquet illisible")
		}
		ns, ok := p.Get("name").(string)
		if !ok {
			return Lecture{}, refus("uv.lock : paquet sans nom")
		}
		if !p.A("source") {
			return Lecture{}, refus("source : dictionnaire attendu")
		}
		nom, ver := commun.NomPypi(ns), p.Get("version")
		s, err := commun.EstDict(p.Get("source"), "source")
		if err != nil {
			return Lecture{}, err
		}
		var fich []*valeur.Objet
		if p.A("sdist") {
			x, ok := p.Get("sdist").(*valeur.Objet)
			if !ok {
				return Lecture{}, refus("uv.lock : sdist illisible")
			}
			fich = append(fich, x)
		}
		ws, err := iterGet(p, "wheels")
		if err != nil {
			return Lecture{}, err
		}
		for _, w := range ws {
			x, ok := w.(*valeur.Objet)
			if !ok {
				return Lecture{}, refus("uv.lock : roue illisible")
			}
			fich = append(fich, x)
		}
		var genres []string
		for _, gn := range genresUV {
			if s.A(gn) {
				genres = append(genres, gn)
			}
		}
		if len(genres) != 1 {
			return Lecture{}, refus("uv.lock : source non prévue %s", repr(s))
		}
		gn := genres[0]
		avant := len(r)
		switch gn {
		case "registry":
			for _, x := range fich {
				h, err := empUV(x)
				if err != nil {
					return Lecture{}, err
				}
				e, err := commun.NouvelleEntree("pypi", nom, ver, "registre", commun.Opts{URL: optChaine(x.Get("url")), Hashes: h})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			}
			if len(fich) == 0 {
				return Lecture{}, refus("uv.lock : %s sans fichier", nom)
			}
		case "git":
			gs, _ := s.Get("git").(string)
			m := reGitUV.FindStringSubmatch(gs)
			if m == nil {
				return Lecture{}, refus("uv.lock : git sans commit %s", repr(s))
			}
			e, err := commun.NouvelleEntree("pypi", nom, ver, "git", commun.Opts{Commit: commun.S(m[2]), Depot: commun.S(m[1])})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		case "url", "path":
			var h commun.Empreintes
			for _, x := range fich {
				hx, err := empUV(x)
				if err != nil {
					return Lecture{}, err
				}
				h = h.Fusion(hx)
			}
			source := map[string]string{"url": "url", "path": "fichier"}[gn]
			e, err := commun.NouvelleEntree("pypi", nom, ver, source, commun.Opts{URL: optChaine(s.Get(gn)), Hashes: h})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		default:
			e, err := commun.NouvelleEntree("pypi", nom, ver, "local", commun.Opts{URL: optChaine(s.Get(gn))})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
			if (gn == "virtual" || gn == "editable") && s.Get(gn) == "." {
				g.tete(NoeudDe(e))
			}
		}
		if len(r) > avant {
			noeuds[nom] = append(noeuds[nom], NoeudDe(r[avant]))
		}
	}
	aretesUV(paquets, noeuds, &g)
	if commun.EstFichier(filepath.Join(base, "requirements-build.txt")) {
		x, err := requirements(base, "requirements-build.txt", []string{"build"}, map[string]bool{})
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, x...)
	}
	return g.lecture(r), nil
}

// aretesUV : dependencies (exécution), optional-dependencies (facultatives), dev-dependencies (développement).
// La cible est prise par nom, et par version quand le verrou la donne ; un nom ambigu sans version n'a pas d'arête.
func aretesUV(paquets []any, noeuds map[string][]Noeud, g *graphe) {
	cible := func(d *valeur.Objet) (Noeud, bool) {
		n, _ := d.Get("name").(string)
		cands := noeuds[commun.NomPypi(n)]
		if v, ok := d.Get("version").(string); ok {
			for _, c := range cands {
				if c.Version == v {
					return c, true
				}
			}
			return Noeud{}, false
		}
		if len(cands) == 1 {
			return cands[0], true
		}
		return Noeud{}, false
	}
	for _, pv := range paquets {
		p, _ := pv.(*valeur.Objet)
		ns, _ := p.Get("name").(string)
		vs, _ := p.Get("version").(string)
		de := Noeud{Type: "pypi", Nom: commun.NomPypi(ns), Version: vs}
		lier := func(l any, portee string) {
			ds, _ := l.([]any)
			for _, x := range ds {
				if d, ok := x.(*valeur.Objet); ok {
					if c, ok := cible(d); ok {
						g.lier(de, c, portee)
					}
				}
			}
		}
		lier(p.Get("dependencies"), Execution)
		for _, sec := range [][2]string{{"optional-dependencies", Option}, {"dev-dependencies", Dev}} {
			o, _ := p.Get(sec[0]).(*valeur.Objet)
			for _, k := range o.Cles() {
				lier(o.Get(k), sec[1])
			}
		}
	}
}
