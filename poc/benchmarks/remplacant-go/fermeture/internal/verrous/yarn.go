package verrous

import (
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/format/yamlstrict"
	"fermeture/internal/pyrepr"
	"fermeture/internal/valeur"
)

var reYarnBerry = regexp.MustCompile(`(?m)^__metadata:`)

// yarn choisit yarn 1 ou yarn 2 et suivants d'après le verrou.
func yarn(racine, sous string, o Options) (Lecture, error) {
	d, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(d, "yarn.lock"))
	if err != nil {
		return Lecture{}, err
	}
	if reYarnBerry.MatchString(t) {
		return yarn2(racine, sous, o)
	}
	return yarn1(racine, sous, o)
}

// desc suit _desc : (nom, portée) d'un descripteur nom@portée.
func desc(d string) (string, string) {
	if len(d) < 2 {
		return d, ""
	}
	i := strings.IndexByte(d[1:], '@')
	if i < 0 {
		return d, ""
	}
	return d[:i+1], d[i+2:]
}

// depsDe suit _deps : union des sections (chacune doit être un objet).
func depsDe(p *valeur.Objet, sections ...string) (*valeur.Objet, error) {
	r := valeur.NouvelObjet()
	for _, s := range sections {
		o, err := commun.EstDict(ouVide(p.Get(s)), s)
		if err != nil {
			return nil, err
		}
		for _, k := range o.Cles() {
			r.Poser(k, o.Get(k))
		}
	}
	return r, nil
}

// strPy suit str(v) pour une valeur lue (f-string de l'oracle).
func strPy(v any) string {
	if s, ok := v.(string); ok {
		return s
	}
	return pyrepr.Valeur(v)
}

// --- yarn 1 ---

type blocYarn1 struct {
	descs  []string
	champs *valeur.Objet
}

var (
	reV1Entete = regexp.MustCompile(`(?m)^# yarn lockfile v1$`)
	reV1Descs  = regexp.MustCompile(`"(?:[^"\\]|\\.)*"|[^,"` + commun.BlancPy + `][^,]*`)
	reV1Nu     = regexp.MustCompile(`^[^` + commun.BlancPy + `"]+$`)
	reV1Champ  = regexp.MustCompile(`^  ([^` + commun.BlancPy + `]+)(?: (.+))?$`)
	reV1Sous   = regexp.MustCompile(`^    ("(?:[^"\\]|\\.)*"|[^` + commun.BlancPy + `]+) (.+)$`)
)

func chaineV1(x string) (any, error) {
	if strings.HasPrefix(x, `"`) {
		return commun.LireJSON(x)
	}
	if !reV1Nu.MatchString(x) {
		return nil, refus("yarn.lock : %s", repr(x))
	}
	return x, nil
}

// lireYarn1 suit _yarn1 : blocs (descripteurs, champs).
func lireYarn1(t string) ([]blocYarn1, error) {
	if !reV1Entete.MatchString(t) {
		return nil, refus("yarn.lock : en-tête v1 absent")
	}
	var r []blocYarn1
	var cour, sous *valeur.Objet
	for n, l := range strings.Split(t, "\n") {
		n++
		l = strings.TrimRight(l, "\r")
		if commun.StripPy(l) == "" || strings.HasPrefix(l, "#") {
			continue
		}
		if !strings.HasPrefix(l, " ") {
			if !strings.HasSuffix(l, ":") {
				return nil, refus("yarn.lock ligne %d", n)
			}
			var descs []string
			for _, x := range reV1Descs.FindAllString(l[:len(l)-1], -1) {
				v, err := chaineV1(commun.StripPy(x))
				if err != nil {
					return nil, err
				}
				s, ok := v.(string)
				if !ok {
					return nil, refus("yarn.lock ligne %d", n)
				}
				descs = append(descs, s)
			}
			cour, sous = valeur.NouvelObjet(), nil
			r = append(r, blocYarn1{descs, cour})
			continue
		}
		if cour == nil {
			return nil, refus("yarn.lock ligne %d", n)
		}
		if m := reV1Champ.FindStringSubmatch(l); m != nil {
			k := m[1]
			if m[2] == "" { // (.+) ne peut être vide : groupe absent
				if !strings.HasSuffix(k, ":") || cour.A(k[:len(k)-1]) {
					return nil, refus("yarn.lock ligne %d", n)
				}
				sous = valeur.NouvelObjet()
				cour.Ajouter(k[:len(k)-1], sous)
			} else {
				if cour.A(k) {
					return nil, refus("yarn.lock ligne %d : champ en double", n)
				}
				v, err := chaineV1(m[2])
				if err != nil {
					return nil, err
				}
				sous = nil
				cour.Ajouter(k, v)
			}
			continue
		}
		m := reV1Sous.FindStringSubmatch(l)
		if m == nil || sous == nil {
			return nil, refus("yarn.lock ligne %d", n)
		}
		k, err := chaineV1(m[1])
		if err != nil {
			return nil, err
		}
		ks, ok := k.(string)
		if !ok || sous.A(ks) {
			return nil, refus("yarn.lock ligne %d", n)
		}
		v, err := chaineV1(m[2])
		if err != nil {
			return nil, err
		}
		sous.Ajouter(ks, v)
	}
	return r, nil
}

type espaceJS struct {
	chemin string
	pj     *valeur.Objet
}

// espacesJS suit _espaces : espaces de travail déclarés (chemin, package.json).
func espacesJS(base string, pj *valeur.Objet) ([]espaceJS, error) {
	w := pj.Get("workspaces")
	if !valeur.Vrai(w) {
		w = []any{}
	}
	if o, ok := w.(*valeur.Objet); ok {
		w = o.Get("packages")
		if !o.A("packages") {
			w = []any{}
		}
	}
	l, ok := w.([]any)
	if !ok {
		return nil, refus("espace de travail non prévu : %s", repr(w))
	}
	var r []espaceJS
	for _, mv := range l {
		motif, ok := mv.(string)
		if !ok || commun.A(commun.PartiesPosix(motif), "..") || strings.HasPrefix(motif, "/") {
			return nil, refus("espace de travail non prévu : %s", repr(mv))
		}
		ds := commun.Glob(base, motif)
		commun.TrierChemins(ds)
		for _, d := range ds {
			f := filepath.Join(d, "package.json")
			if commun.EstFichier(f) && !commun.A(commun.Parties(d), "node_modules") {
				o, err := dictFichier(f, "package.json")
				if err != nil {
					return nil, err
				}
				r = append(r, espaceJS{commun.RelatifPosix(base, d), o})
			}
		}
	}
	return r, nil
}

func yarn1(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "yarn.lock"))
	if err != nil {
		return Lecture{}, err
	}
	blocs, err := lireYarn1(t)
	if err != nil {
		return Lecture{}, err
	}
	pj, err := dictFichier(filepath.Join(base, "package.json"), "package.json")
	if err != nil {
		return Lecture{}, err
	}
	esp, err := espacesJS(base, pj)
	if err != nil {
		return Lecture{}, err
	}
	parDesc := map[string]int{}
	for i, b := range blocs {
		for _, d := range b.descs {
			if _, ok := parDesc[d]; ok {
				return Lecture{}, refus("yarn.lock : descripteur en double %s", repr(d))
			}
			parDesc[d] = i
		}
	}
	gr := map[int][]int{}
	type lien struct {
		vers   int
		portee string
	}
	liens := map[int][]lien{}
	for i, b := range blocs {
		for _, s := range [][2]string{{"dependencies", Execution}, {"optionalDependencies", Option}} {
			o, _ := b.champs.Get(s[0]).(*valeur.Objet)
			for _, n := range o.Cles() {
				if j, ok := parDesc[n+"@"+strPy(o.Get(n))]; ok {
					gr[i] = append(gr[i], j)
					liens[i] = append(liens[i], lien{j, s[1]})
				}
			}
		}
	}
	projets := append([]*valeur.Objet{pj}, func() []*valeur.Objet {
		var r []*valeur.Objet
		for _, e := range esp {
			r = append(r, e.pj)
		}
		return r
	}()...)
	var prod []int
	for _, p := range projets {
		ds, err := depsDe(p, "dependencies", "optionalDependencies")
		if err != nil {
			return Lecture{}, err
		}
		for _, n := range ds.Cles() {
			if j, ok := parDesc[n+"@"+strPy(ds.Get(n))]; ok {
				prod = append(prod, j)
			}
		}
	}
	internes := map[string]bool{}
	for _, p := range projets {
		if s, ok := p.Get("name").(string); ok {
			internes[s] = true
		}
	}
	for _, p := range projets {
		ds, err := depsDe(p, "dependencies", "devDependencies", "optionalDependencies")
		if err != nil {
			return Lecture{}, err
		}
		for _, n := range ds.Cles() {
			if _, ok := parDesc[n+"@"+strPy(ds.Get(n))]; !internes[n] && !ok {
				return Lecture{}, refus("yarn.lock ne suit pas package.json : %s@%s", n, strPy(ds.Get(n)))
			}
		}
	}
	servent := commun.Atteints(gr, prod)
	var r []commun.Entree
	var g graphe
	locaux := []string{cheminSous(sous)}
	for _, e := range esp {
		locaux = append(locaux, cheminSous(sous, e.chemin))
	}
	var tetes []Noeud
	for _, l := range locaux {
		e, err := localJS(racine, l)
		if err != nil {
			return Lecture{}, err
		}
		if e != nil {
			r = append(r, *e)
			tetes = append(tetes, NoeudDe(*e))
		}
	}
	noeudBloc := map[int]Noeud{}
	for i, b := range blocs {
		noms := map[string]bool{}
		portees := map[string]bool{}
		for _, d := range b.descs {
			n, portee := desc(d)
			if strings.HasPrefix(portee, "npm:") {
				n, _ = desc(portee[4:])
			}
			noms[n] = true
			gp, _, _ := strings.Cut(portee, ":")
			portees[gp] = true
		}
		if len(portees) == 1 && portees["link"] {
			for _, d := range b.descs {
				n, portee := desc(d)
				chemin := portee[5:]
				e, err := localJS(racine, cheminSous(sous, chemin))
				if err != nil {
					return Lecture{}, err
				}
				if e == nil {
					x, err := commun.NouvelleEntree("npm", n, nil, "local", commun.Opts{URL: commun.S(chemin)})
					if err != nil {
						return Lecture{}, err
					}
					e = &x
				}
				r = append(r, *e)
				noeudBloc[i] = NoeudDe(*e)
			}
			continue
		}
		if len(noms) != 1 || !b.champs.A("version") || !b.champs.A("resolved") {
			return Lecture{}, refus("yarn.lock : entrée non prévue %s", repr(b.descs))
		}
		var props []string
		if !servent[i] {
			props = []string{"dev"}
		}
		source, url, com, err := adresseJS(b.champs.Get("resolved"))
		if err != nil {
			return Lecture{}, err
		}
		var h commun.Empreintes
		if b.champs.A("integrity") {
			s, ok := b.champs.Get("integrity").(string)
			if !ok {
				return Lecture{}, refus("yarn.lock : integrity illisible")
			}
			if h, err = commun.SRI(s); err != nil {
				return Lecture{}, err
			}
		}
		res, _ := b.champs.Get("resolved").(string)
		_, fin, _ := strings.Cut(res, "#")
		if source != "git" && commun.EstCommit(fin) {
			h = commun.Empreintes{{Alg: "sha1", Hex: fin}}.Fusion(h)
		}
		var nomBrut string
		for k := range noms {
			nomBrut = k
		}
		nom, err := nomNpm(nomBrut)
		if err != nil {
			return Lecture{}, err
		}
		ver := b.champs.Get("version")
		var e commun.Entree
		if source == "git" {
			e, err = commun.NouvelleEntree("npm", nom, ver, "git", commun.Opts{Commit: com, Depot: commun.S(url), Props: props})
		} else {
			var nomF any = nom
			if source == "fichier" {
				f, err := commun.Dans(base, url)
				if err != nil {
					return Lecture{}, err
				}
				if commun.EstFichier(f) {
					n, _, err := commun.NomArchive(f)
					if err != nil {
						return Lecture{}, err
					}
					if n != nil && *n != "" {
						nomF = *n
					}
				}
			}
			e, err = commun.NouvelleEntree("npm", nomF, ver, source, commun.Opts{URL: commun.S(url), Hashes: h, Props: props})
		}
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, e)
		noeudBloc[i] = NoeudDe(e)
	}
	// arêtes : projet et espaces vers leurs dépendances déclarées, puis entre blocs
	for k, p := range projets {
		if k >= len(tetes) {
			break
		}
		for _, s := range [][2]string{{"dependencies", Execution}, {"devDependencies", Dev}, {"optionalDependencies", Option}} {
			o, _ := p.Get(s[0]).(*valeur.Objet)
			for _, n := range o.Cles() {
				if j, ok := parDesc[n+"@"+strPy(o.Get(n))]; ok {
					if nv, ok := noeudBloc[j]; ok {
						g.lier(tetes[k], nv, s[1])
					}
				}
			}
		}
	}
	for i := range blocs {
		for _, l := range liens[i] {
			de, ok1 := noeudBloc[i]
			vers, ok2 := noeudBloc[l.vers]
			if ok1 && ok2 {
				g.lier(de, vers, l.portee)
			}
		}
	}
	if len(tetes) > 0 {
		g.tete(tetes[0])
	}
	return g.lecture(r), nil
}

// --- yarn 2 et suivants ---

var (
	reEspaceBerry = regexp.MustCompile(`^(.+?)@workspace:(.+)$`)
	rePatchBerry  = regexp.MustCompile(`^(.+?)@patch:([^#]+)#.*$`)
	reSemverPJ    = regexp.MustCompile(`^[\^~]?\p{Nd}[0-9A-Za-z.+\-]*$`)
	reCommitBerry = regexp.MustCompile(`#(?:.*&)?commit=([0-9a-f]{40})`)
	reDepuis      = regexp.MustCompile(`locator=[^&]*?%40workspace%3A([^&]*)`)
	reChecksum    = regexp.MustCompile(`^(?:[0-9a-z]+/)?([0-9a-f]{128})$`)
	reDieseLoc    = regexp.MustCompile(`#|::`)
)

func lireYAML(t, quoi string) (any, error) {
	v, err := yamlstrict.Lire(t)
	if err != nil {
		return nil, err
	}
	return v, nil
}

func checksumYarn(c *valeur.Objet) (commun.Empreintes, error) {
	v := c.Get("checksum")
	if v == nil {
		return nil, nil
	}
	s, ok := v.(string)
	if !ok {
		return nil, refus("yarn.lock : checksum illisible %s", repr(v))
	}
	m := reChecksum.FindStringSubmatch(s)
	if m == nil {
		return nil, refus("yarn.lock : checksum illisible %s", repr(v))
	}
	return commun.Empreintes{{Alg: "sha512", Hex: m[1]}}, nil
}

func depuisBerry(ref string) string {
	if m := reDepuis.FindStringSubmatch(ref); m != nil {
		return commun.Unquote(m[1])
	}
	return "."
}

func yarn2(racine, sous string, o Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	if f := filepath.Join(base, ".yarnrc.yml"); commun.EstFichier(f) {
		t, err := commun.Texte(f)
		if err != nil {
			return Lecture{}, err
		}
		v, err := lireYAML(t, ".yarnrc.yml")
		if err != nil {
			return Lecture{}, err
		}
		rc, err := commun.EstDict(ouVide(v), ".yarnrc.yml")
		if err != nil {
			return Lecture{}, err
		}
		if x := rc.Get("lockfileFilename"); x != nil && x != "yarn.lock" {
			return Lecture{}, refus("autre verrou déclaré dans .yarnrc.yml : %s", repr(x))
		}
	}
	t, err := commun.Texte(filepath.Join(base, "yarn.lock"))
	if err != nil {
		return Lecture{}, err
	}
	v, err := lireYAML(t, "yarn.lock")
	if err != nil {
		return Lecture{}, err
	}
	d, err := commun.EstDict(v, "yarn.lock")
	if err != nil {
		return Lecture{}, err
	}
	mv, _ := d.Retirer("__metadata")
	meta, err := commun.EstDict(mv, "__metadata")
	if err != nil {
		return Lecture{}, err
	}
	switch meta.Get("version") {
	case "6", "7", "8", "9", "10":
	default:
		return Lecture{}, refus("yarn.lock de version %s non prévue", repr(meta.Get("version")))
	}
	champs := map[string]*valeur.Objet{}
	resolution := map[string]string{}
	parDesc := map[string]string{}
	type esp struct{ nom, chemin string }
	espaces := map[string]esp{}
	var ordreEsp []string
	for _, cle := range d.Cles() {
		c, ok := d.Get(cle).(*valeur.Objet)
		if !ok {
			return Lecture{}, refus("yarn.lock : entrée non prévue %s", repr(cle))
		}
		champs[cle] = c
		for _, x := range strings.Split(cle, ", ") {
			if _, ok := parDesc[x]; ok {
				return Lecture{}, refus("yarn.lock : descripteur en double %s", repr(x))
			}
			parDesc[x] = cle
		}
		res, _ := c.Get("resolution").(string)
		resolution[cle] = res
		if m := reEspaceBerry.FindStringSubmatch(res); m != nil {
			espaces[cle] = esp{m[1], m[2]}
			ordreEsp = append(ordreEsp, cle)
		}
	}
	cible := func(n, v string, e *esp) (string, bool) {
		loc := ""
		if e != nil {
			loc = "::locator=" + commun.Quote(e.nom+"@workspace:"+e.chemin, ".-_")
		}
		for _, x := range []string{n + "@" + v, n + "@npm:" + v, n + "@" + v + loc} {
			if k, ok := parDesc[x]; ok {
				return k, true
			}
		}
		return "", false
	}
	gr := map[any][]any{}
	deps := map[string][][2]string{} // arêtes déclarées : (cible, portée)
	for _, cle := range d.Cles() {
		o, _ := ouVide(champs[cle].Get("dependencies")).(*valeur.Objet)
		for _, n := range o.Cles() {
			if k, ok := cible(n, strPy(o.Get(n)), nil); ok {
				gr[cle] = append(gr[cle], k)
				deps[cle] = append(deps[cle], [2]string{k, Execution})
			}
		}
	}
	parNom := map[string][]string{}
	for _, cle := range d.Cles() {
		n, _ := desc(resolution[cle])
		parNom[n] = append(parNom[n], cle)
	}
	patchDe := map[string]string{}
	for _, cle := range d.Cles() {
		c := champs[cle]
		if _, ok := espaces[cle]; !ok {
			p, _ := ouVide(c.Get("peerDependencies")).(*valeur.Objet)
			for _, n := range p.Cles() {
				for _, k := range parNom[n] {
					gr[cle] = append(gr[cle], k)
				}
			}
		}
		if m := rePatchBerry.FindStringSubmatch(resolution[cle]); m != nil {
			bn, bv := desc(commun.Unquote(m[2]))
			for _, k := range d.Cles() {
				if champs[k].Get("resolution") == bn+"@"+bv {
					gr[cle] = append(gr[cle], k)
					if _, ok := patchDe[cle]; !ok {
						patchDe[cle] = k
					}
				}
			}
		}
	}
	type pour struct{ cle, nom string }
	var pours []pour
	for _, cle := range ordreEsp {
		e := espaces[cle]
		dd, err := commun.Dans(base, e.chemin)
		if err != nil {
			return Lecture{}, err
		}
		pj, err := dictFichier(filepath.Join(dd, "package.json"), "package.json")
		if err != nil {
			return Lecture{}, err
		}
		devs := map[string]bool{}
		if o, ok := ouVide(pj.Get("devDependencies")).(*valeur.Objet); ok {
			for _, k := range o.Cles() {
				devs[k] = true
			}
		}
		if o, ok := ouVide(pj.Get("dependencies")).(*valeur.Objet); ok {
			for _, k := range o.Cles() {
				delete(devs, k)
			}
		}
		dep, _ := ouVide(champs[cle].Get("dependencies")).(*valeur.Objet)
		voulu, err := depsDe(pj, "optionalDependencies", "devDependencies", "dependencies")
		if err != nil {
			return Lecture{}, err
		}
		if diff := difference(voulu.Cles(), dep.Cles()); len(diff) > 0 {
			if len(diff) > 3 {
				diff = diff[:3]
			}
			return Lecture{}, refus("yarn.lock ne suit pas package.json : %s %s", e.chemin, repr(diff))
		}
		for _, n := range voulu.Cles() {
			vs, ok := voulu.Get(n).(string)
			if !ok {
				return Lecture{}, refus("yarn.lock ne suit pas package.json : %s %s", e.chemin, n)
			}
			if reSemverPJ.MatchString(vs) {
				if x := dep.Get(n); x != vs && x != "npm:"+vs {
					return Lecture{}, refus("yarn.lock ne suit pas package.json : %s %s@%s", e.chemin, n, vs)
				}
			}
		}
		var run, dv []any
		deps[cle] = nil
		for _, n := range dep.Cles() {
			k, ok := cible(n, strPy(dep.Get(n)), &e)
			if !ok {
				continue
			}
			if devs[n] {
				dv = append(dv, k)
				deps[cle] = append(deps[cle], [2]string{k, Dev})
			} else {
				run = append(run, k)
				deps[cle] = append(deps[cle], [2]string{k, Execution})
			}
		}
		gr[cle] = run
		gr[[2]string{"dev", cle}] = dv
		pours = append(pours, pour{cle, e.nom})
	}
	var gardes []any
	if o.AWorkspaces {
		choisis := map[string]bool{}
		for _, w := range o.Workspaces {
			choisis[w] = true
		}
		for _, p := range pours {
			if choisis[p.nom] {
				gardes = append(gardes, p.cle)
			}
		}
		if len(gardes) != len(choisis) {
			return Lecture{}, refus("espace de travail inconnu : %s", repr(o.Workspaces))
		}
	} else {
		for _, p := range pours {
			gardes = append(gardes, p.cle)
		}
	}
	prod := commun.Atteints(gr, gardes)
	tousDepart := append([]any(nil), gardes...)
	for _, c := range gardes {
		tousDepart = append(tousDepart, [2]string{"dev", c.(string)})
	}
	tout := commun.Atteints(gr, tousDepart)
	var r []commun.Entree
	noeud := map[string]Noeud{}
	var g graphe
	for _, cle := range d.Cles() {
		c := champs[cle]
		res, ok1 := c.Get("resolution").(string)
		ver, ok2 := c.Get("version").(string)
		if !ok1 || !ok2 {
			return Lecture{}, refus("yarn.lock : entrée non prévue %s", repr(cle))
		}
		if o.AWorkspaces && !tout[cle] {
			continue
		}
		nom, ref := desc(res)
		var props []string
		if !prod[cle] {
			props = []string{"dev"}
		}
		genre, _, _ := strings.Cut(ref, ":")
		var e commun.Entree
		var err error
		switch {
		case genre == "workspace":
			x, err := localJS(racine, cheminSous(sous, ref[10:]))
			if err != nil {
				return Lecture{}, err
			}
			if x == nil {
				y, err := commun.NouvelleEntree("npm", nom, nil, "local", commun.Opts{URL: commun.S(ref[10:])})
				if err != nil {
					return Lecture{}, err
				}
				x = &y
			}
			e = *x
			if _, ok := espaces[cle]; ok && espaces[cle].chemin == "." {
				g.tete(NoeudDe(e))
			}
		case genre == "patch":
			continue
		case genre == "link" || genre == "portal":
			avant, _, _ := strings.Cut(ref[len(genre)+1:], "::")
			chemin := commun.Unquote(avant)
			x, err := localJS(base, cheminSous(depuisBerry(ref), chemin))
			if err != nil {
				return Lecture{}, err
			}
			if x == nil {
				y, err := commun.NouvelleEntree("npm", nom, nil, "local", commun.Opts{URL: commun.S(chemin)})
				if err != nil {
					return Lecture{}, err
				}
				x = &y
			}
			e = *x
		case genre == "file":
			chemin := commun.Unquote(reDieseLoc.Split(ref[5:], 2)[0])
			p := cheminSous(depuisBerry(ref), chemin)
			f, err := commun.Dans(base, p)
			if err != nil {
				return Lecture{}, err
			}
			if commun.EstDossier(f) {
				x, err := localJS(base, p)
				if err != nil {
					return Lecture{}, err
				}
				if x == nil {
					y, err := commun.NouvelleEntree("npm", nom, ver, "local", commun.Opts{URL: commun.S(p)})
					if err != nil {
						return Lecture{}, err
					}
					x = &y
				}
				e = *x
			} else {
				var n, v *string
				if commun.EstFichier(f) {
					if n, v, err = commun.NomArchive(f); err != nil {
						return Lecture{}, err
					}
				}
				var nn any = nom
				if n != nil && *n != "" {
					nn = *n
				}
				var vv any = ver
				if v != nil && *v != "" {
					vv = *v
				}
				h, err := checksumYarn(c)
				if err != nil {
					return Lecture{}, err
				}
				e, err = commun.NouvelleEntree("npm", nn, vv, "fichier", commun.Opts{URL: commun.S(p), Hashes: h, Props: props, Forme: commun.S(commun.YarnZip)})
				if err != nil {
					return Lecture{}, err
				}
			}
		case genre == "npm":
			v, reste, _ := strings.Cut(ref[4:], "::")
			if v != ver || (reste != "" && !strings.HasPrefix(reste, "__archiveUrl=")) {
				return Lecture{}, refus("yarn.lock : résolution non prévue %s", repr(res))
			}
			var motif *string
			if !valeur.Vrai(c.Get("checksum")) && valeur.Vrai(c.Get("conditions")) {
				motif = commun.S("sans empreinte, paquet à conditions")
			}
			n, err := nomNpm(nom)
			if err != nil {
				return Lecture{}, err
			}
			h, err := checksumYarn(c)
			if err != nil {
				return Lecture{}, err
			}
			var url *string
			if len(reste) > 13 {
				if u := commun.Unquote(reste[13:]); u != "" {
					url = &u
				}
			}
			e, err = commun.NouvelleEntree("npm", n, ver, "registre", commun.Opts{URL: url, Hashes: h, Props: props, Motif: motif, Forme: commun.S(commun.YarnZip)})
			if err != nil {
				return Lecture{}, err
			}
		case genre == "https" || genre == "http" || genre == "git" || genre == "git+ssh" || genre == "git+https" || genre == "ssh" || strings.HasPrefix(ref, "git@"):
			if m := reCommitBerry.FindStringSubmatch(ref); m != nil {
				depot, _, _ := strings.Cut(ref, "#")
				e, err = commun.NouvelleEntree("npm", nom, ver, "git", commun.Opts{Commit: commun.S(m[1]), Depot: commun.S(depot), Props: props})
			} else {
				source, url, com, err2 := adresseJS(ref)
				if err2 != nil {
					return Lecture{}, err2
				}
				h, err2 := checksumYarn(c)
				if err2 != nil {
					return Lecture{}, err2
				}
				e, err = commun.NouvelleEntree("npm", nom, ver, source, commun.Opts{URL: commun.S(url), Commit: com, Hashes: h, Props: props, Forme: commun.S(commun.YarnZip)})
			}
			if err != nil {
				return Lecture{}, err
			}
		default:
			return Lecture{}, refus("yarn.lock : protocole non prévu %s", repr(res))
		}
		r = append(r, e)
		noeud[cle] = NoeudDe(e)
	}
	for p, b := range patchDe {
		if n, ok := noeud[b]; ok {
			noeud[p] = n
		}
	}
	cles := d.Cles()
	for _, cle := range cles {
		de, ok := noeud[cle]
		if !ok {
			continue
		}
		for _, x := range deps[cle] {
			if vers, ok := noeud[x[0]]; ok {
				g.lier(de, vers, x[1])
			}
		}
	}
	return g.lecture(r), nil
}

// difference renvoie sorted(set(a) ^ set(b)).
func difference(a, b []string) []string {
	ea, eb := map[string]bool{}, map[string]bool{}
	for _, x := range a {
		ea[x] = true
	}
	for _, x := range b {
		eb[x] = true
	}
	var r []string
	for x := range ea {
		if !eb[x] {
			r = append(r, x)
		}
	}
	for x := range eb {
		if !ea[x] {
			r = append(r, x)
		}
	}
	sort.Strings(r)
	return r
}
