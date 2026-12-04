package verrous

import (
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/valeur"
)

// --- bundler ---

var (
	reGemSomme   = regexp.MustCompile(`^  ([^` + commun.BlancPy + `]+) \(([^)]+)\)(?: (.+))?$`)
	reGemChamp   = regexp.MustCompile(`^  ([\p{L}\p{N}_]+):(?: (.*))?$`)
	reGemSpec4   = regexp.MustCompile(`^    [^` + commun.BlancPy + `].*$`)
	reGemSpec    = regexp.MustCompile(`^    ([^` + commun.BlancPy + `]+) \(([^)]+)\)$`)
	reGemSpec6   = regexp.MustCompile(`^      [^` + commun.BlancPy + `].*$`)
	reGemDep6    = regexp.MustCompile(`^      ([^` + commun.BlancPy + `(]+)(?: \(([^)]*)\))?$`)
	reGemDirecte = regexp.MustCompile(`^  ([^` + commun.BlancPy + `!(]+)!?(?: \(([^)]*)\))?$`)
)

type sectionGem struct {
	titre  string
	lignes []string
}

func bundler(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	if _, err := commun.Texte(filepath.Join(base, "Gemfile")); err != nil { // exigé, jamais lu : c'est du Ruby
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "Gemfile.lock"))
	if err != nil {
		return Lecture{}, err
	}
	var sections []*sectionGem
	var cour *sectionGem
	for n, l := range strings.Split(strings.ReplaceAll(t, "\r\n", "\n"), "\n") {
		switch {
		case commun.StripPy(l) == "":
			cour = nil
		case !strings.HasPrefix(l, " "):
			cour = &sectionGem{titre: l}
			sections = append(sections, cour)
		case cour == nil:
			return Lecture{}, refus("Gemfile.lock ligne %d", n+1)
		default:
			cour.lignes = append(cour.lignes, l)
		}
	}
	sommes := map[[2]string]commun.Empreintes{}
	for _, s := range sections {
		if s.titre != "CHECKSUMS" {
			continue
		}
		for _, l := range s.lignes {
			m := reGemSomme.FindStringSubmatch(l)
			if m == nil {
				return Lecture{}, refus("Gemfile.lock : somme illisible %s", repr(l))
			}
			var h commun.Empreintes
			for _, x := range strings.Split(m[3], ",") {
				if x == "" {
					continue
				}
				a, v, ok := strings.Cut(x, "=")
				if !ok {
					return Lecture{}, refus("Gemfile.lock : somme illisible %s", repr(l))
				}
				e, err := commun.Hexa(a, v)
				if err != nil {
					return Lecture{}, err
				}
				h = h.Fusion(e)
			}
			sommes[[2]string{m[1], m[2]}] = h
		}
	}
	var r []commun.Entree
	var g graphe
	parNom := map[string][]Noeud{}
	type depGem struct {
		de  Noeud
		nom string
	}
	var deps []depGem
	var directes []string
	for _, s := range sections {
		switch s.titre {
		case "DEPENDENCIES":
			for _, l := range s.lignes {
				if m := reGemDirecte.FindStringSubmatch(l); m != nil {
					directes = append(directes, m[1])
				}
			}
			continue
		case "CHECKSUMS", "PLATFORMS", "RUBY VERSION", "BUNDLED WITH":
			continue
		case "GEM", "GIT", "PATH":
		default:
			return Lecture{}, refus("Gemfile.lock : section non prévue %s", repr(s.titre))
		}
		champs := valeur.NouvelObjet()
		var specs [][2]string
		var depsSpec [][]string
		dans := false
		for _, l := range s.lignes {
			var m []string
			var v any // groupe 2 : None quand absent, comme re.fullmatch de Python
			if ix := reGemChamp.FindStringSubmatchIndex(l); ix != nil {
				m = []string{l, l[ix[2]:ix[3]]}
				if ix[4] >= 0 {
					v = l[ix[4]:ix[5]]
				}
			}
			switch {
			case m != nil && m[1] == "specs":
				dans = true
			case m != nil && !dans:
				l2, _ := champs.Get(m[1]).([]any)
				champs.Poser(m[1], append(l2, v))
			case reGemSpec4.MatchString(l):
				ms := reGemSpec.FindStringSubmatch(l)
				if ms == nil || !dans {
					return Lecture{}, refus("Gemfile.lock : %s", repr(l))
				}
				specs = append(specs, [2]string{ms[1], ms[2]})
				depsSpec = append(depsSpec, nil)
			case !reGemSpec6.MatchString(l):
				return Lecture{}, refus("Gemfile.lock : %s", repr(l))
			default:
				if md := reGemDep6.FindStringSubmatch(l); md != nil && len(depsSpec) > 0 {
					depsSpec[len(depsSpec)-1] = append(depsSpec[len(depsSpec)-1], md[1])
				}
			}
		}
		premier := func(k string, defaut any) any {
			l, ok := champs.Get(k).([]any)
			if !ok || len(l) == 0 {
				return defaut
			}
			return l[0]
		}
		for i, sp := range specs {
			nom, v := sp[0], sp[1]
			ver, plateforme, _ := strings.Cut(v, "-")
			var e commun.Entree
			var err error
			switch s.titre {
			case "GEM":
				rem, _ := champs.Get("remote").([]any)
				var url *string
				if len(rem) == 1 {
					if rs, ok := rem[0].(string); ok && rs != "" {
						url = commun.S(strings.TrimRight(rs, "/") + "/downloads/" + nom + "-" + v + ".gem")
					}
				}
				var props []string
				if plateforme != "" {
					props = []string{"binaire"}
				}
				e, err = commun.NouvelleEntree("gem", nom, ver, "registre", commun.Opts{URL: url, Hashes: sommes[[2]string{nom, v}], Props: props})
			case "GIT":
				var com *string
				if c, ok := premier("revision", nil).(string); ok {
					com = &c
				}
				e, err = commun.NouvelleEntree("gem", nom, v, "git", commun.Opts{Commit: com, Depot: optChaine(premier("remote", nil))})
			default:
				e, err = commun.NouvelleEntree("gem", nom, v, "local", commun.Opts{URL: optChaine(premier("remote", "."))})
				if premier("remote", ".") == "." {
					g.tete(NoeudDe(e))
				}
			}
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
			parNom[nom] = append(parNom[nom], NoeudDe(e))
			for _, dn := range depsSpec[i] {
				deps = append(deps, depGem{NoeudDe(e), dn})
			}
		}
	}
	// arêtes : les dépendances de chaque spec, par nom (toutes les plateformes du nom) ; portée non dite par le verrou
	for _, d := range deps {
		for _, n := range parNom[d.nom] {
			g.lier(d.de, n, Inconnue)
		}
	}
	for _, n := range directes {
		for _, x := range parNom[n] {
			g.lier(Noeud{Racine: true}, x, Inconnue)
		}
	}
	return g.lecture(r), nil
}

// --- cargo ---

var crates = map[string]bool{"registry+https://github.com/rust-lang/crates.io-index": true, "sparse+https://index.crates.io/": true}

var reGitCargo = regexp.MustCompile(`^git\+([^#?]+)(?:\?[^#]*)?#([0-9a-f]{40})$`)

func cargo(racine, sous string, _ Options) (Lecture, error) {
	d, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(d, "Cargo.lock"))
	if err != nil {
		return Lecture{}, err
	}
	return CargoTexte(t)
}

// CargoTexte lit un Cargo.lock donné en texte (aussi ceux des archives source Python). Arêtes : dependencies.
func CargoTexte(t string) (Lecture, error) {
	d, err := lireTOML(t)
	if err != nil {
		return Lecture{}, err
	}
	v, ok := d.Lire("version")
	if !ok {
		v = valeur.Nombre{Texte: "1"}
	}
	if !(valeur.EgalEntier(v, 3) || valeur.EgalEntier(v, 4)) {
		return Lecture{}, refus("Cargo.lock de version %s non prévue", repr(d.Get("version")))
	}
	var r []commun.Entree
	var g graphe
	paquets, err := iterGet(d, "package")
	if err != nil {
		return Lecture{}, err
	}
	type pk struct {
		n    Noeud
		deps []any
	}
	var tous []pk
	parNom := map[string][]Noeud{}
	for _, pv := range paquets {
		p, ok := pv.(*valeur.Objet)
		if !ok || !p.A("name") || !p.A("version") {
			return Lecture{}, refus("Cargo.lock : paquet illisible")
		}
		nom, ver, s := p.Get("name"), p.Get("version"), p.Get("source")
		ns, _ := nom.(string)
		vs, _ := ver.(string)
		var e commun.Entree
		switch {
		case s == nil:
			e, err = commun.NouvelleEntree("cargo", nom, ver, "local", commun.Opts{})
		case func() bool { x, ok := s.(string); return ok && crates[x] }():
			var h commun.Empreintes
			if p.A("checksum") {
				c, _ := p.Get("checksum").(string)
				if h, err = commun.Hexa("sha256", c); err != nil {
					return Lecture{}, err
				}
			}
			e, err = commun.NouvelleEntree("cargo", nom, ver, "registre",
				commun.Opts{URL: commun.S("https://static.crates.io/crates/" + ns + "/" + ns + "-" + vs + ".crate"), Hashes: h})
		default:
			ss, _ := s.(string)
			if !strings.HasPrefix(ss, "git+") {
				return Lecture{}, refus("Cargo.lock : source non prévue %s", repr(s))
			}
			m := reGitCargo.FindStringSubmatch(ss)
			if m == nil {
				return Lecture{}, refus("Cargo.lock : git sans commit %s", repr(s))
			}
			e, err = commun.NouvelleEntree("cargo", nom, ver, "git", commun.Opts{Commit: commun.S(m[2]), Depot: commun.S(m[1])})
		}
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, e)
		n := NoeudDe(e)
		ds, _ := p.Get("dependencies").([]any)
		tous = append(tous, pk{n, ds})
		parNom[ns] = append(parNom[ns], n)
		if s == nil {
			g.tete(n)
		}
	}
	// une dépendance s'écrit « nom », « nom version » ou « nom version (source) » ; portée non dite par le verrou
	for _, p := range tous {
		for _, x := range p.deps {
			s, _ := x.(string)
			mots := strings.Fields(s)
			if len(mots) == 0 {
				continue
			}
			for _, c := range parNom[mots[0]] {
				if len(mots) == 1 || c.Version == mots[1] {
					g.lier(p.n, c, Inconnue)
				}
			}
		}
	}
	return g.lecture(r), nil
}

// --- Go ---

var (
	reGoSum     = regexp.MustCompile(`^([^` + commun.BlancPy + `]+) ([^` + commun.BlancPy + `]+?)(/go\.mod)? h1:([A-Za-z0-9+/]{43}=)[` + commun.BlancPy + `]*$`)
	reComGo     = regexp.MustCompile(`//.*$`)
	reComGoTout = regexp.MustCompile(`//.*`)
	reUseBloc   = regexp.MustCompile(`(?ms)^use[` + commun.BlancPy + `]*\(([^)]*)\)`)
	reUseSeul   = regexp.MustCompile(`(?m)^use[` + commun.BlancPy + `]+([^` + commun.BlancPy + `(]+)`)
	reModTxt    = regexp.MustCompile(`^# ([^` + commun.BlancPy + `]+)(?: (v[^` + commun.BlancPy + `]+))?(?: => ([^` + commun.BlancPy + `]+)(?: (v[^` + commun.BlancPy + `]+))?)?$`)
	reMaj       = regexp.MustCompile(`[A-Z]`)
)

// ModVer est (module, version).
type ModVer struct{ Mod, Ver string }

// GoSum suit _gosum : empreintes des archives, et des go.mod seuls.
func GoSum(t string) (map[ModVer]string, map[ModVer]string, error) {
	zips, mods := map[ModVer]string{}, map[ModVer]string{}
	for n, l := range strings.Split(t, "\n") {
		if commun.StripPy(l) == "" {
			continue
		}
		m := reGoSum.FindStringSubmatch(l)
		if m == nil {
			return nil, nil, refus("go.sum ligne %d", n+1)
		}
		if m[3] != "" {
			mods[ModVer{m[1], m[2]}] = m[4]
		} else {
			zips[ModVer{m[1], m[2]}] = m[4]
		}
	}
	return zips, mods, nil
}

// cible de remplacement : (chemin ou module, version ou "" pour un chemin local)
type cibleGo struct {
	chemin  string
	version *string
}

type modGo struct {
	module *string
	req    []ModVer
	rempl  []struct {
		g, gv *string
		c     cibleGo
	}
}

// lireGoMod suit _gomod.
func lireGoMod(t string) (modGo, error) {
	var r modGo
	bloc := ""
	for n, l := range strings.Split(t, "\n") {
		n++
		l = commun.StripPy(reComGo.ReplaceAllString(l, ""))
		if l == "" {
			continue
		}
		var mots []string
		if bloc != "" {
			if l == ")" {
				bloc = ""
				continue
			}
			mots = append([]string{bloc}, commun.SplitPy(l)...)
		} else {
			mots = commun.SplitPy(l)
			if len(mots) == 2 && mots[1] == "(" || strings.HasSuffix(l, "(") {
				bloc = strings.TrimRight(mots[0], "(")
				continue
			}
		}
		for i, x := range mots {
			mots[i] = strings.Trim(x, "\"`")
		}
		switch {
		case mots[0] == "module" && len(mots) == 2:
			r.module = commun.S(mots[1])
		case mots[0] == "require" && len(mots) == 3:
			r.req = append(r.req, ModVer{mots[1], mots[2]})
		case mots[0] == "replace" && commun.A(mots, "=>"):
			i := 0
			for mots[i] != "=>" {
				i++
			}
			gs, ds := mots[1:i], mots[i+1:]
			if len(gs) < 1 || len(gs) > 2 || len(ds) < 1 || len(ds) > 2 {
				return modGo{}, refus("go.mod ligne %d", n)
			}
			x := struct {
				g, gv *string
				c     cibleGo
			}{g: commun.S(gs[0]), c: cibleGo{chemin: ds[0]}}
			if len(gs) == 2 {
				x.gv = commun.S(gs[1])
			}
			if len(ds) == 2 {
				x.c.version = commun.S(ds[1])
			}
			// une clé déjà vue est remplacée sur place (dict de Python)
			pose := false
			for k := range r.rempl {
				if *r.rempl[k].g == *x.g && commun.Val(r.rempl[k].gv) == commun.Val(x.gv) && (r.rempl[k].gv == nil) == (x.gv == nil) {
					r.rempl[k].c, pose = x.c, true
				}
			}
			if !pose {
				r.rempl = append(r.rempl, x)
			}
		default:
			switch mots[0] {
			case "go", "toolchain", "exclude", "retract", "tool", "godebug", "ignore", "use":
			default:
				return modGo{}, refus("go.mod ligne %d : %s", n, repr(l))
			}
		}
	}
	return r, nil
}

// GoWork suit _gowork : (dossier de go.work, modules utilisés) de l'espace qui contient base.
func GoWork(base, racine string) (string, []string, bool, error) {
	d, racine := base, commun.Resoudre(racine)
	for {
		f := filepath.Join(d, "go.work")
		if commun.EstFichier(f) {
			t, err := commun.Texte(f)
			if err != nil {
				return "", nil, false, err
			}
			var r []string
			for _, b := range reUseBloc.FindAllStringSubmatch(t, -1) {
				for _, x := range commun.SplitPy(reComGoTout.ReplaceAllString(b[1], "")) {
					r = append(r, strings.Trim(commun.StripPy(x), `"`))
				}
			}
			for _, s := range reUseSeul.FindAllStringSubmatch(t, -1) {
				r = append(r, s[1])
			}
			return d, r, true, nil
		}
		if d == racine || d == filepath.Dir(d) {
			return "", nil, false, nil
		}
		d = filepath.Dir(d)
	}
}

// ModuleTxt est une ligne « # » de vendor/modules.txt.
type ModuleTxt struct {
	Chemin, Ver, Cible, CVer string
	AVer, ACible, ACVer      bool
}

// LigneModuleTxt lit une ligne « # module [version] [=> cible [version]] » de vendor/modules.txt.
func LigneModuleTxt(l string) (ModuleTxt, bool) {
	s := commun.RStripPy(l)
	m := reModTxt.FindStringSubmatchIndex(s)
	if m == nil {
		return ModuleTxt{}, false
	}
	g := func(i int) (string, bool) {
		if m[2*i] < 0 {
			return "", false
		}
		return s[m[2*i]:m[2*i+1]], true
	}
	x := ModuleTxt{}
	x.Chemin, _ = g(1)
	x.Ver, x.AVer = g(2)
	x.Cible, x.ACible = g(3)
	x.CVer, x.ACVer = g(4)
	return x, true
}

// ModulesTxt suit _modules_txt : les modules de vendor/modules.txt.
func ModulesTxt(t string) []ModuleTxt {
	var r []ModuleTxt
	for _, l := range strings.Split(t, "\n") {
		if x, ok := LigneModuleTxt(l); ok {
			r = append(r, x)
		}
	}
	return r
}

// Echappe suit l'échappement des majuscules du protocole GOPROXY.
func Echappe(x string) string {
	return reMaj.ReplaceAllStringFunc(x, func(s string) string { return "!" + strings.ToLower(s) })
}

func gomod(racine, sous string, _ Options) (Lecture, error) {
	racine = commun.Resoudre(racine)
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "go.mod"))
	if err != nil {
		return Lecture{}, err
	}
	if _, err := lireGoMod(t); err != nil {
		return Lecture{}, err
	}
	type cleR struct {
		g  string
		gv string
		a  bool
	}
	rempl := map[cleR]cibleGo{}
	var ordreR []cleR
	wd, wu, aw, err := GoWork(base, racine)
	if err != nil {
		return Lecture{}, err
	}
	tetes := []string{base}
	var sommes []string
	if aw {
		tetes = nil
		for _, u := range wu {
			d, err := commun.Dans(wd, u)
			if err != nil {
				return Lecture{}, err
			}
			tetes = append(tetes, d)
		}
		if !commun.A(tetes, base) {
			tetes, aw = []string{base}, false
		} else if commun.EstFichier(filepath.Join(wd, "go.work.sum")) {
			sommes = append(sommes, filepath.Join(wd, "go.work.sum"))
		}
	}
	var r []commun.Entree
	var req []ModVer
	var g graphe
	for _, d := range tetes {
		t, err := commun.Texte(filepath.Join(d, "go.mod"))
		if err != nil {
			return Lecture{}, err
		}
		m, err := lireGoMod(t)
		if err != nil {
			return Lecture{}, err
		}
		req = append(req, m.req...)
		for _, x := range m.rempl {
			k := cleR{*x.g, commun.Val(x.gv), x.gv != nil}
			c := x.c
			if c.version == nil {
				c.chemin = filepath.ToSlash(filepath.Join(d, c.chemin))
				if strings.HasPrefix(x.c.chemin, "/") {
					c.chemin = x.c.chemin
				}
			}
			if _, ok := rempl[k]; !ok {
				ordreR = append(ordreR, k)
			}
			rempl[k] = c
		}
		var nom any
		if m.module != nil {
			nom = *m.module
		}
		e, err := commun.NouvelleEntree("golang", nom, nil, "local", commun.Opts{URL: commun.S(commun.RelatifPosix(racine, d))})
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, e)
		g.tete(NoeudDe(e))
		for _, q := range m.req {
			vers := Noeud{Type: "golang", Nom: q.Mod, Version: q.Ver}
			if c, ok := rempl[cleR{q.Mod, q.Ver, true}]; ok && c.version != nil {
				vers = Noeud{Type: "golang", Nom: c.chemin, Version: *c.version}
			} else if c, ok := rempl[cleR{q.Mod, "", false}]; ok && c.version != nil {
				vers = Noeud{Type: "golang", Nom: c.chemin, Version: *c.version}
			}
			g.lier(NoeudDe(e), vers, Inconnue)
		}
		if commun.EstFichier(filepath.Join(d, "go.sum")) {
			sommes = append(sommes, filepath.Join(d, "go.sum"))
		}
	}
	zips, mods := map[ModVer]string{}, map[ModVer]string{}
	for _, f := range sommes {
		t, err := commun.Texte(f)
		if err != nil {
			return Lecture{}, err
		}
		z, o, err := GoSum(t)
		if err != nil {
			return Lecture{}, err
		}
		for _, p := range [][2]map[ModVer]string{{z, zips}, {o, mods}} {
			for k, v := range p[0] {
				if old, ok := p[1][k]; ok && old != v {
					return Lecture{}, refus("go.sum : deux empreintes pour ('%s', '%s')", k.Mod, k.Ver)
				}
				p[1][k] = v
			}
		}
	}
	for _, k := range ordreR {
		c := rempl[k]
		if c.version == nil {
			d, err := commun.Dans(racine, c.chemin)
			if err != nil {
				return Lecture{}, err
			}
			if !commun.EstFichier(filepath.Join(d, "go.mod")) {
				return Lecture{}, refus("go.mod : remplacement de %s sans go.mod", k.g)
			}
			e, err := commun.NouvelleEntree("golang", k.g, nil, "local", commun.Opts{URL: commun.S(commun.RelatifPosix(racine, d))})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		}
	}
	racineV := base
	if aw {
		racineV = wd
	}
	vend := filepath.Join(racineV, "vendor", "modules.txt")
	if commun.EstDossier(filepath.Dir(vend)) && !commun.EstFichier(vend) {
		for _, k := range req {
			c, ok := rempl[cleR{k.Mod, k.Ver, true}]
			if !ok {
				c, ok = rempl[cleR{k.Mod, "", false}]
			}
			if !ok || c.version != nil {
				return Lecture{}, refus("vendor/ sans modules.txt, alors que go.mod requiert des modules")
			}
		}
	}
	if commun.EstFichier(vend) {
		t, err := commun.Texte(vend)
		if err != nil {
			return Lecture{}, err
		}
		mt := ModulesTxt(t)
		la := map[ModVer]bool{}
		for _, x := range mt {
			if x.AVer {
				la[ModVer{x.Chemin, x.Ver}] = true
			}
		}
		for _, k := range trierModVer(req) {
			if !la[k] {
				return Lecture{}, refus("vendor/modules.txt ne suit pas go.mod : %s %s", k.Mod, k.Ver)
			}
		}
		for _, x := range mt {
			nom, v, av := x.Chemin, x.Ver, x.AVer
			if x.ACible && x.Cible != "" {
				nom, v, av = x.Cible, x.CVer, x.ACVer
			}
			if !av {
				continue
			}
			var h commun.Empreintes
			if z, ok := zips[ModVer{nom, v}]; ok {
				h = commun.Empreintes{{Alg: "h1", Hex: z}}
			}
			e, err := commun.NouvelleEntree("golang", nom, v, "fichier", commun.Opts{URL: commun.S("vendor/" + x.Chemin), Hashes: h, Props: []string{"vendor"}})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		}
	} else {
		cles := make([]ModVer, 0, len(zips))
		for k := range zips {
			cles = append(cles, k)
		}
		for _, k := range trierModVer(cles) {
			e, err := commun.NouvelleEntree("golang", k.Mod, k.Ver, "registre", commun.Opts{
				URL: commun.S("https://proxy.golang.org/" + Echappe(k.Mod) + "/@v/" + Echappe(k.Ver) + ".zip"), Hashes: commun.Empreintes{{Alg: "h1", Hex: zips[k]}}})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		}
		for _, q := range req {
			nom, v := q.Mod, q.Ver
			c, ok := rempl[cleR{nom, v, true}]
			if !ok {
				c, ok = rempl[cleR{nom, "", false}]
			}
			if ok {
				nom, v = c.chemin, commun.Val(c.version)
			}
			if _, ok := zips[ModVer{nom, v}]; v != "" && !ok {
				e, err := commun.NouvelleEntree("golang", nom, v, "registre", commun.Opts{Motif: commun.S("requis par go.mod, sans empreinte d'archive dans go.sum")})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			}
		}
	}
	return g.lecture(r), nil
}

func sortModVer(l []ModVer) {
	sort.Slice(l, func(i, j int) bool { return l[i].Mod < l[j].Mod || l[i].Mod == l[j].Mod && l[i].Ver < l[j].Ver })
}

func trierModVer(l []ModVer) []ModVer {
	r := append([]ModVer(nil), l...)
	vus := map[ModVer]bool{}
	var u []ModVer
	for _, x := range r {
		if !vus[x] {
			vus[x] = true
			u = append(u, x)
		}
	}
	sortModVer(u)
	return u
}

// --- maven (verrou de maven-lockfile) ---

// portées Maven vers portées d'arête
var porteesMaven = map[string]string{"compile": Execution, "runtime": Execution, "test": Test, "provided": Build, "system": Build}

func maven(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	d, err := dictFichier(filepath.Join(base, "lockfile.json"), "lockfile.json")
	if err != nil {
		return Lecture{}, err
	}
	lv := d.Get("lockFileVersion")
	if !(valeur.EgalEntier(lv, 1) || valeur.EgalEntier(lv, 2)) {
		return Lecture{}, refus("lockfile.json de version %s non prévue", repr(lv))
	}
	vus := map[string]commun.Empreintes{}
	var r []commun.Entree
	var g graphe
	var noeud func(x any, racine bool, parent *Noeud, portee string) error
	noeud = func(x any, racine bool, parent *Noeud, portee string) error {
		o, err := commun.EstDict(x, "artefact maven")
		if err != nil {
			return err
		}
		gr, a, v := o.Get("groupId"), o.Get("artifactId"), o.Get("version")
		gs, ok1 := gr.(string)
		as, ok2 := a.(string)
		vs, ok3 := v.(string)
		if !ok1 || !ok2 || !ok3 || gs == "" || as == "" || vs == "" {
			return refus("artefact maven illisible : %s %s %s", repr(gr), repr(a), repr(v))
		}
		ici := Noeud{Type: "maven", Nom: gs + "/" + as, Version: vs}
		if !racine {
			url, ok := o.Get("resolved").(string)
			if !ok || commun.Decouper(url).Scheme != "https" {
				return refus("artefact maven sans adresse https : %s:%s:%s", gs, as, vs)
			}
			var h commun.Empreintes
			if valeur.Vrai(o.Get("checksum")) {
				alg, _ := o.Get("checksumAlgorithm").(string)
				c, _ := o.Get("checksum").(string)
				if h, err = commun.Hexa(alg, c); err != nil {
					return err
				}
			}
			if old, ok := vus[url]; ok && old.Cle() != h.Cle() {
				return refus("deux empreintes pour %s", url)
			} else if !ok {
				vus[url] = h
			}
			e, err := commun.NouvelleEntree("maven", gs+"/"+as, vs, "registre", commun.Opts{URL: commun.S(url), Hashes: h})
			if err != nil {
				return err
			}
			r = append(r, e)
			if parent != nil {
				p := portee
				if s, ok := o.Get("scope").(string); ok {
					if q, ok := porteesMaven[s]; ok && p == "" {
						p = q
					}
				}
				g.lier(*parent, ici, p)
			}
		}
		for _, k := range []string{"children", "boms", "dependencies"} {
			l, _ := ouVide(o.Get(k)).([]any)
			if l == nil && valeur.Vrai(o.Get(k)) {
				return refus("artefact maven : %s illisible", k)
			}
			for _, y := range l {
				if err := noeud(y, false, &ici, ""); err != nil {
					return err
				}
			}
		}
		if valeur.Vrai(o.Get("parentPom")) {
			if err := noeud(o.Get("parentPom"), false, nil, ""); err != nil {
				return err
			}
		}
		if p, ok := o.Get("parent").(*valeur.Objet); ok {
			if err := noeud(p, false, nil, ""); err != nil {
				return err
			}
		}
		return nil
	}
	var pomN *Noeud
	if pom, ok := d.Get("pom").(*valeur.Objet); ok {
		gs, _ := pom.Get("groupId").(string)
		as, _ := pom.Get("artifactId").(string)
		vs, _ := pom.Get("version").(string)
		pomN = &Noeud{Type: "maven", Nom: gs + "/" + as, Version: vs}
	}
	for _, k := range []string{"dependencies", "mavenPlugins", "mavenExtensions", "boms"} {
		l, _ := ouVide(d.Get(k)).([]any)
		portee := ""
		if k != "dependencies" {
			portee = Build
		}
		for _, y := range l {
			if err := noeud(y, false, pomN, portee); err != nil {
				return Lecture{}, err
			}
		}
	}
	if valeur.Vrai(d.Get("pom")) {
		if err := noeud(d.Get("pom"), true, nil, ""); err != nil {
			return Lecture{}, err
		}
		pom, _ := d.Get("pom").(*valeur.Objet)
		gs, _ := pom.Get("groupId").(string)
		as, _ := pom.Get("artifactId").(string)
		e, err := commun.NouvelleEntree("maven", gs+"/"+as, pom.Get("version"), "local", commun.Opts{URL: commun.S("pom.xml")})
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, e)
		g.tete(NoeudDe(e))
	}
	vusR := map[string]bool{}
	var u []commun.Entree
	for _, e := range r {
		k := e.Nom + "\x00" + commun.Val(e.Version) + "\x00" + commun.Val(e.URL)
		if !vusR[k] {
			vusR[k] = true
			u = append(u, e)
		}
	}
	return g.lecture(u), nil
}

// --- fichiers divers (artifacts.lock.yaml, la liste relue de Hermeto) ---

func fichiers(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "artifacts.lock.yaml"))
	if err != nil {
		return Lecture{}, err
	}
	v, err := lireYAML(t)
	if err != nil {
		return Lecture{}, err
	}
	d, err := commun.EstDict(v, "artifacts.lock.yaml")
	if err != nil {
		return Lecture{}, err
	}
	meta, err := commun.EstDict(d.Get("metadata"), "metadata")
	if err != nil {
		return Lecture{}, err
	}
	switch meta.Get("version") {
	case "1.0", "1.1", "2.0":
	default:
		return Lecture{}, refus("artifacts.lock.yaml de version non prévue")
	}
	var r []commun.Entree
	arts, err := iterOu(d.Get("artifacts"), "artifacts")
	if err != nil {
		return Lecture{}, err
	}
	for _, av := range arts {
		a, err := commun.EstDict(av, "artefact")
		if err != nil {
			return Lecture{}, err
		}
		alg, hx, _ := strings.Cut(strPy(a.Get("checksum")), ":")
		if a.Get("checksum") == nil {
			alg, hx = "None", ""
		}
		h, err := commun.Hexa(alg, hx)
		if err != nil {
			return Lecture{}, err
		}
		switch a.Get("type") {
		case "maven":
			at, err := commun.EstDict(a.Get("attributes"), "attributes")
			if err != nil {
				return Lecture{}, err
			}
			gs, ok1 := at.Get("group_id").(string)
			n, ok2 := at.Get("artifact_id").(string)
			ver, ok3 := at.Get("version").(string)
			repo, ok4 := at.Get("repository_url").(string)
			if !ok1 || !ok2 || !ok3 || !ok4 {
				return Lecture{}, refus("artifacts.lock.yaml : artefact maven illisible")
			}
			ext := "jar"
			if x, ok := at.Get("type").(string); ok && x != "" {
				ext = x
			}
			cl, _ := at.Get("classifier").(string)
			f := n + "-" + ver
			if cl != "" {
				f += "-" + cl
			}
			f += "." + ext
			url := strings.TrimRight(repo, "/") + "/" + strings.ReplaceAll(gs, ".", "/") + "/" + n + "/" + ver + "/" + f
			e, err := commun.NouvelleEntree("maven", gs+"/"+n, ver, "registre", commun.Opts{URL: commun.S(url), Hashes: h})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		case nil:
			url, ok := a.Get("download_url").(string)
			if !ok || (commun.Decouper(url).Scheme != "https" && commun.Decouper(url).Scheme != "http") {
				return Lecture{}, refus("adresse non prévue : %s", repr(a.Get("download_url")))
			}
			var f any = a.Get("filename")
			if !valeur.Vrai(f) {
				f = commun.NomFinal(commun.Decouper(url).Path)
			}
			fs, ok := f.(string)
			if !ok || fs == "" || strings.HasPrefix(fs, "/") || commun.A(commun.PartiesPosix(fs), "..") {
				return Lecture{}, refus("nom de fichier non prévu : %s", repr(f))
			}
			e, err := commun.NouvelleEntree("generic", commun.NomFinal(fs), nil, "url", commun.Opts{URL: commun.S(url), Hashes: h})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		default:
			return Lecture{}, refus("artefact de type non prévu : %s", repr(a.Get("type")))
		}
	}
	return Lecture{Entrees: r}, nil
}

// --- rpm (rpms.lock.yaml) : lecteur neuf, sans oracle dans fermer.py ---

func rpm(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "rpms.lock.yaml"))
	if err != nil {
		return Lecture{}, err
	}
	v, err := lireYAML(t)
	if err != nil {
		return Lecture{}, err
	}
	d, err := commun.EstDict(v, "rpms.lock.yaml")
	if err != nil {
		return Lecture{}, err
	}
	if d.Get("lockfileVersion") != "1" {
		return Lecture{}, refus("rpms.lock.yaml de version %s non prévue", repr(d.Get("lockfileVersion")))
	}
	vendeur, _ := d.Get("lockfileVendor").(string)
	if vendeur == "" {
		vendeur = "redhat"
	}
	arches, ok := d.Get("arches").([]any)
	if !ok && d.Get("arches") != nil {
		return Lecture{}, refus("rpms.lock.yaml : arches illisible")
	}
	var r []commun.Entree
	for _, av := range arches {
		a, err := commun.EstDict(av, "arche")
		if err != nil {
			return Lecture{}, err
		}
		arch, _ := a.Get("arch").(string)
		for _, sec := range []string{"packages", "source"} {
			l, ok := a.Get(sec).([]any)
			if !ok && a.Get(sec) != nil {
				return Lecture{}, refus("rpms.lock.yaml : %s illisible", sec)
			}
			for _, pv := range l {
				p, err := commun.EstDict(pv, "paquet rpm")
				if err != nil {
					return Lecture{}, err
				}
				url, ok := p.Get("url").(string)
				if !ok || commun.Decouper(url).Scheme != "https" {
					return Lecture{}, refus("rpm sans adresse https : %s", repr(p.Get("url")))
				}
				var h commun.Empreintes
				var motif *string
				if c, ok := p.Get("checksum").(string); ok {
					alg, hx, _ := strings.Cut(c, ":")
					if h, err = commun.Hexa(alg, hx); err != nil {
						return Lecture{}, err
					}
				}
				nom, _ := p.Get("name").(string)
				if nom == "" {
					nom = strings.TrimSuffix(commun.NomFinal(commun.Decouper(url).Path), ".rpm")
				}
				q := map[string]string{"arch": arch}
				if sec == "source" {
					q["arch"] = "src"
				}
				if rid, ok := p.Get("repoid").(string); ok && rid != "" {
					q["repository_id"] = rid
				}
				var props []string
				if sec == "source" {
					props = []string{"source"}
				}
				e, err := commun.NouvelleEntree("rpm", vendeur+"/"+nom, p.Get("evr"), "registre", commun.Opts{URL: commun.S(url), Hashes: h, Motif: motif, Qualif: q, Props: props})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			}
		}
	}
	return Lecture{Entrees: r}, nil
}

// RequisGoMod renvoie les « require » d'un go.mod (texte), pour les arêtes du SBOM ; nil s'il est illisible.
func RequisGoMod(t string) []ModVer {
	m, err := lireGoMod(t)
	if err != nil {
		return nil
	}
	return m.req
}
