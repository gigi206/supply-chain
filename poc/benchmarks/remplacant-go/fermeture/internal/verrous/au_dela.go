package verrous

import (
	"encoding/hex"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/format/inistrict"
	"fermeture/internal/format/xmlarbre"
	"fermeture/internal/valeur"
)

// Partie B, hors de Hermeto : composer, conan, meson, CMake FetchContent, sous-modules git, poetry, Pipfile, Gradle,
// NuGet. Même lecture que verrous/au_dela.py.

// --- PHP ---

var (
	reNomComposer = regexp.MustCompile(`^[a-z0-9_.\-]+/[a-z0-9_.\-]+$`)
	// plateformes de composer : pas des paquets
	reComposerPlateforme = regexp.MustCompile(`^(?:php|php-64bit|hhvm|composer|composer-plugin-api|composer-runtime-api|ext-.+|lib-.+)$`)
)

func composer(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	d, err := dictFichier(filepath.Join(base, "composer.lock"), "composer.lock")
	if err != nil {
		return Lecture{}, err
	}
	if _, ok := d.Get("packages").([]any); !ok {
		return Lecture{}, refus("composer.lock : forme non prévue")
	}
	var r []commun.Entree
	var g graphe
	parNom := map[string]Noeud{}
	type req struct {
		de   Noeud
		deps *valeur.Objet
	}
	var reqs []req
	for _, sec := range []struct {
		liste string
		props []string
	}{{"packages", nil}, {"packages-dev", []string{"dev"}}} {
		l, err := iterOu(d.Get(sec.liste), sec.liste)
		if err != nil {
			return Lecture{}, err
		}
		for _, pv := range l {
			p, err := commun.EstDict(pv, sec.liste)
			if err != nil {
				return Lecture{}, err
			}
			nom, ver := p.Get("name"), p.Get("version")
			ns, _ := nom.(string)
			if _, ok := ver.(string); !reNomComposer.MatchString(ns) || !ok {
				return Lecture{}, refus("composer.lock : paquet %s %s", repr(nom), repr(ver))
			}
			s, err := commun.DictOuVide(p.Get("source"), "source")
			if err != nil {
				return Lecture{}, err
			}
			dist, err := commun.DictOuVide(p.Get("dist"), "dist")
			if err != nil {
				return Lecture{}, err
			}
			var e commun.Entree
			switch {
			case p.Get("type") == "metapackage":
				e, err = commun.NouvelleEntree("composer", nom, ver, "local", commun.Opts{URL: commun.S("metapackage")})
			case dist.Get("type") == "path":
				e, err = commun.NouvelleEntree("composer", nom, ver, "local", commun.Opts{URL: optChaine(dist.Get("url"))})
			case valeur.Vrai(dist.Get("shasum")) && (dist.Get("type") == "zip" || dist.Get("type") == "tar"):
				sh, _ := dist.Get("shasum").(string)
				h, err2 := commun.Hexa("sha1", sh)
				if err2 != nil {
					return Lecture{}, err2
				}
				ref, _ := s.Get("reference").(string)
				if s.Get("type") == "git" && commun.EstCommit(ref) {
					e, err = commun.NouvelleEntree("composer", nom, ver, "git", commun.Opts{Commit: commun.S(ref), Depot: optChaine(s.Get("url")), Hashes: h, Props: sec.props})
				} else {
					e, err = commun.NouvelleEntree("composer", nom, ver, "url", commun.Opts{URL: optChaine(dist.Get("url")), Hashes: h, Props: sec.props, Motif: commun.S("sha1 seulement")})
				}
			case s.Get("type") == "git":
				var com *string
				if c := s.Get("reference"); c != nil {
					cs, ok := c.(string)
					if !ok {
						return Lecture{}, refus("commit illisible : %s %s", ns, repr(c))
					}
					com = &cs
				}
				e, err = commun.NouvelleEntree("composer", nom, ver, "git", commun.Opts{Commit: com, Depot: optChaine(s.Get("url")), Props: sec.props})
			case valeur.Vrai(dist.Get("url")):
				e, err = commun.NouvelleEntree("composer", nom, ver, "url", commun.Opts{URL: optChaine(dist.Get("url")), Props: sec.props})
			default:
				return Lecture{}, refus("composer.lock : %s sans source", ns)
			}
			if err != nil {
				return Lecture{}, err
			}
			e.Licences = licencesListe(p.Get("license"))
			r = append(r, e)
			parNom[ns] = NoeudDe(e)
			if rq, ok := p.Get("require").(*valeur.Objet); ok {
				reqs = append(reqs, req{NoeudDe(e), rq})
			}
		}
	}
	for _, x := range reqs {
		for _, n := range x.deps.Cles() {
			if c, ok := parNom[strings.ToLower(n)]; ok {
				g.lier(x.de, c, Execution)
			}
		}
	}
	// composer.json (le projet) : require et require-dev, si présent
	if f := filepath.Join(base, "composer.json"); commun.EstFichier(f) {
		if pj, err := dictFichier(f, "composer.json"); err == nil {
			for _, sec := range [][2]string{{"require", Execution}, {"require-dev", Dev}} {
				o, _ := pj.Get(sec[0]).(*valeur.Objet)
				for _, n := range o.Cles() {
					if reComposerPlateforme.MatchString(n) {
						continue
					}
					if c, ok := parNom[strings.ToLower(n)]; ok {
						g.lier(Noeud{Racine: true}, c, sec[1])
					}
				}
			}
		}
	}
	return g.lecture(r), nil
}

// licencesListe lit une licence déclarée : chaîne, ou liste de chaînes.
func licencesListe(v any) []string {
	switch x := v.(type) {
	case string:
		if x != "" {
			return []string{x}
		}
	case []any:
		var r []string
		for _, y := range x {
			if s, ok := y.(string); ok && s != "" {
				r = append(r, s)
			}
		}
		return r
	}
	return nil
}

// --- C et C++ ---

var (
	reConan    = regexp.MustCompile(`^([a-z0-9_+.\-]+)/([^@#%` + commun.BlancPy + `]+)(?:@([^#%` + commun.BlancPy + `]+))?(?:#([0-9a-f]{32}))?(?:%[0-9.]+)?$`)
	clesConan  = map[string]bool{"version": true, "requires": true, "build_requires": true, "python_requires": true, "config_requires": true, "overrides": true}
	reCommit40 = regexp.MustCompile(`^[0-9a-f]{40}$`)
)

func conan(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	d, err := dictFichier(filepath.Join(base, "conan.lock"), "conan.lock")
	if err != nil {
		return Lecture{}, err
	}
	if d.Get("version") != "0.5" {
		return Lecture{}, refus("conan.lock de version %s non prévue", repr(d.Get("version")))
	}
	for _, k := range d.Cles() {
		if !clesConan[k] {
			cs := d.Cles()
			sort.Strings(cs)
			return Lecture{}, refus("conan.lock : champs non prévus %s", repr(cs))
		}
	}
	var r []commun.Entree
	for _, sec := range []struct {
		cle   string
		props []string
	}{{"requires", nil}, {"build_requires", []string{"build"}}, {"python_requires", []string{"build"}}, {"config_requires", []string{"build"}}} {
		l, err := iterOu(d.Get(sec.cle), sec.cle)
		if err != nil {
			return Lecture{}, err
		}
		for _, xv := range l {
			x, _ := xv.(string)
			m := reConan.FindStringSubmatch(x)
			if m == nil {
				return Lecture{}, refus("conan.lock : %s", repr(xv))
			}
			q := map[string]string{}
			if m[4] != "" {
				q["rrev"] = m[4]
			}
			if m[3] != "" {
				u, ch, _ := strings.Cut(m[3], "/")
				q["user"] = u
				if ch != "" {
					q["channel"] = ch
				}
			}
			motif := "sans révision"
			if m[4] != "" {
				motif = "révision de recette (md5) seulement"
			}
			e, err := commun.NouvelleEntree("conan", m[1], m[2], "registre", commun.Opts{Props: sec.props, Qualif: q, Motif: commun.S(motif)})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		}
	}
	// conan.lock 0.5 aplatit le graphe : aucune arête n'y est lisible
	return Lecture{Entrees: r}, nil
}

func meson(racine, sous string, _ Options) (Lecture, error) {
	d, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	base := filepath.Join(d, "subprojects")
	fs := commun.Glob(base, "*.wrap")
	commun.TrierChemins(fs)
	var r []commun.Entree
	for _, f := range fs {
		t, err := commun.Texte(f)
		if err != nil {
			return Lecture{}, err
		}
		c, err := inistrict.Lire(t)
		if err != nil {
			return Lecture{}, refus("%s : %v", filepath.Base(f), err)
		}
		switch {
		case c.ASection("wrap-file"):
			for _, a := range []string{"source", "patch"} {
				url, ok := c.Get("wrap-file", a+"_url")
				if !ok {
					continue
				}
				var h commun.Empreintes
				if hx, ok := c.Get("wrap-file", a+"_hash"); ok {
					if h, err = commun.Hexa("sha256", hx); err != nil {
						return Lecture{}, err
					}
				}
				nom, ok := c.Get("wrap-file", a+"_filename")
				if !ok || nom == "" {
					nom = commun.NomFinal(url)
				}
				e, err := commun.NouvelleEntree("generic", nom, nil, "url", commun.Opts{URL: commun.S(url), Hashes: h, Props: []string{"meson"}})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			}
		case c.ASection("wrap-git"):
			rev, _ := c.Get("wrap-git", "revision")
			var ver any
			var com *string
			if reCommit40.MatchString(rev) {
				ver, com = rev, commun.S(rev)
			} else if rev != "" {
				ver = rev
			}
			var depot *string
			if u, ok := c.Get("wrap-git", "url"); ok {
				depot = &u
			}
			e, err := commun.NouvelleEntree("generic", tige(filepath.Base(f)), ver, "git", commun.Opts{Commit: com, Depot: depot, Props: []string{"meson"}})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		case !c.ASection("wrap-redirect"):
			return Lecture{}, refus("%s : wrap non prévu %s", filepath.Base(f), repr(c.Sections()))
		}
	}
	return Lecture{Entrees: r}, nil
}

// tige suit Path.stem.
func tige(nom string) string {
	i := strings.LastIndexByte(nom, '.')
	if i <= 0 {
		return nom
	}
	return nom[:i]
}

var (
	reAppelCMake = regexp.MustCompile(`(?i)(?:^|[^\p{L}\p{N}_])(FetchContent_Declare|ExternalProject_Add|file)[` + commun.BlancPy + `]*\(`)
	reComCMake   = regexp.MustCompile(`(?m)#.*$`)
	reMotsCMake  = regexp.MustCompile(`"((?:[^"\\]|\\.)*)"|([^` + commun.BlancPy + `"()]+)`)
	clesCMake    = map[string]bool{"URL": true, "URL_HASH": true, "URL_MD5": true, "GIT_REPOSITORY": true, "GIT_TAG": true, "SOURCE_DIR": true}
)

// sansCrochets retire les commentaires #[[ … ]] et #[=[ … ]=] (renvoi \1 de l'oracle, écrit à la main pour RE2).
func sansCrochets(t string) string {
	var b strings.Builder
	i := 0
	for i < len(t) {
		if strings.HasPrefix(t[i:], "#[") {
			j := i + 2
			for j < len(t) && t[j] == '=' {
				j++
			}
			if j < len(t) && t[j] == '[' {
				fin := "]" + strings.Repeat("=", j-i-2) + "]"
				if k := strings.Index(t[j+1:], fin); k >= 0 {
					i = j + 1 + k + len(fin)
					continue
				}
			}
		}
		b.WriteByte(t[i])
		i++
	}
	return b.String()
}

type appelCMake struct {
	fonction string
	mots     []string
}

// argumentsCMake suit _arguments.
func argumentsCMake(t string) []appelCMake {
	t = reComCMake.ReplaceAllString(sansCrochets(t), "")
	var r []appelCMake
	pos := 0
	for pos <= len(t) {
		loc := reAppelCMake.FindStringSubmatchIndex(t[pos:])
		if loc == nil {
			break
		}
		debutNom, fin := pos+loc[2], pos+loc[1]
		i, prof, q := fin, 1, false
		for i < len(t) && prof > 0 {
			c := t[i]
			if c == '"' && t[i-1] != '\\' {
				q = !q
			}
			if !q {
				if c == '(' {
					prof++
				} else if c == ')' {
					prof--
				}
			}
			i++
		}
		var mots []string
		hautFin := i - 1
		if hautFin < fin {
			hautFin = fin
		}
		for _, m := range reMotsCMake.FindAllStringSubmatch(t[fin:hautFin], -1) {
			if m[1] != "" {
				mots = append(mots, m[1])
			} else {
				mots = append(mots, m[2])
			}
		}
		r = append(r, appelCMake{strings.ToLower(t[debutNom : pos+loc[3]]), mots})
		pos = fin
	}
	return r
}

func cmake(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	fs := append(commun.RGlob(base, "CMakeLists.txt"), commun.RGlobMotif(base, "*.cmake")...)
	commun.TrierChemins(fs)
	var r []commun.Entree
	for _, f := range fs {
		t, err := commun.Texte(f)
		if err != nil {
			return Lecture{}, err
		}
		for _, a := range argumentsCMake(t) {
			mots := a.mots
			if len(mots) == 0 || (a.fonction == "file" && strings.ToUpper(mots[0]) != "DOWNLOAD") {
				continue
			}
			o := map[string]string{}
			var nom string
			if a.fonction == "file" {
				if len(mots) < 2 {
					return Lecture{}, refus("CMake : file(DOWNLOAD) sans adresse dans %s", filepath.Base(f))
				}
				nom = commun.NomFinal(mots[1])
				o["URL"] = mots[1]
				for i, k := range mots[:len(mots)-1] {
					if strings.ToUpper(k) == "EXPECTED_HASH" {
						o["URL_HASH"] = mots[i+1]
					}
				}
			} else {
				nom = mots[0]
				for i, k := range mots[:len(mots)-1] {
					if clesCMake[strings.ToUpper(k)] {
						o[strings.ToUpper(k)] = mots[i+1]
					}
				}
			}
			var e commun.Entree
			switch {
			case strings.Contains(o["URL"]+o["URL_HASH"]+o["GIT_REPOSITORY"]+o["GIT_TAG"], "${"):
				url := o["URL"]
				if url == "" {
					url = o["GIT_REPOSITORY"]
				}
				var u *string
				if url != "" {
					u = &url
				}
				e, err = commun.NouvelleEntree("generic", nom, nil, "url", commun.Opts{URL: u, Props: []string{"cmake"}, Motif: commun.S("valeur calculée par CMake, non évaluée")})
			case hasCle(o, "GIT_REPOSITORY"):
				tag := o["GIT_TAG"]
				var ver any
				if tag != "" {
					ver = tag
				}
				var com *string
				if reCommit40.MatchString(tag) {
					com = commun.S(tag)
				}
				e, err = commun.NouvelleEntree("generic", nom, ver, "git", commun.Opts{Commit: com, Depot: commun.S(o["GIT_REPOSITORY"]), Props: []string{"cmake"}})
			case hasCle(o, "URL"):
				var h commun.Empreintes
				if x, ok := o["URL_HASH"]; ok {
					alg, v, _ := strings.Cut(x, "=")
					if h, err = commun.Hexa(alg, strings.ToLower(v)); err != nil {
						return Lecture{}, err
					}
				}
				e, err = commun.NouvelleEntree("generic", nom, nil, "url", commun.Opts{URL: commun.S(o["URL"]), Hashes: h, Props: []string{"cmake"}})
			default:
				continue
			}
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		}
	}
	return Lecture{Entrees: r}, nil
}

func hasCle(m map[string]string, k string) bool { _, ok := m[k]; return ok }

// splitlines suit str.splitlines().
func splitlines(s string) []string {
	var r []string
	rs := []rune(s)
	cour := []rune{}
	for i := 0; i < len(rs); i++ {
		c := rs[i]
		switch c {
		case '\r':
			r = append(r, string(cour))
			cour = cour[:0]
			if i+1 < len(rs) && rs[i+1] == '\n' {
				i++
			}
		case '\n', '\v', '\f', 0x1c, 0x1d, 0x1e, 0x85, 0x2028, 0x2029:
			r = append(r, string(cour))
			cour = cour[:0]
		default:
			cour = append(cour, c)
		}
	}
	if len(cour) > 0 {
		r = append(r, string(cour))
	}
	return r
}

func sousmodules(racine, sous string, o Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	f := filepath.Join(base, ".gitmodules")
	if !commun.EstFichier(f) {
		return Lecture{}, nil
	}
	t, err := commun.Texte(f)
	if err != nil {
		return Lecture{}, err
	}
	var ls []string
	for _, l := range splitlines(t) {
		ls = append(ls, commun.StripPy(l))
	}
	c, err := inistrict.Lire(strings.Join(ls, "\n"))
	if err != nil {
		return Lecture{}, refus(".gitmodules : %v", err)
	}
	var r []commun.Entree
	for _, s := range c.Sections() {
		url, oku := c.Get(s, "url")
		chemin, okc := c.Get(s, "path")
		var com *string
		if okc {
			if x, ok := o.Arbre[chemin]; ok {
				com = &x
			}
		}
		var nom, ver any
		if okc {
			nom = chemin
		}
		if com != nil {
			ver = *com
		}
		var depot *string
		if oku {
			depot = &url
		}
		e, err := commun.NouvelleEntree("generic", nom, ver, "git", commun.Opts{Commit: com, Depot: depot, Props: []string{"sous-module"}})
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, e)
	}
	return Lecture{Entrees: r}, nil
}

// --- autres formats de langages couverts ---

func poetry(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "poetry.lock"))
	if err != nil {
		return Lecture{}, err
	}
	d, err := lireTOML(t)
	if err != nil {
		return Lecture{}, err
	}
	meta, _ := ouVide(d.Get("metadata")).(*valeur.Objet)
	lv := meta.Get("lock-version")
	if lvs := strPyNone(lv); strings.Split(lvs, ".")[0] != "2" {
		return Lecture{}, refus("poetry.lock de version %s non prévue", repr(lv))
	}
	var r []commun.Entree
	var g graphe
	paquets, err := iterGet(d, "package")
	if err != nil {
		return Lecture{}, err
	}
	parNom := map[string][]Noeud{}
	type depP struct {
		de   Noeud
		deps *valeur.Objet
	}
	var deps []depP
	for _, pv := range paquets {
		p, ok := pv.(*valeur.Objet)
		if !ok || !p.A("name") || !p.A("version") {
			return Lecture{}, refus("poetry.lock : paquet illisible")
		}
		ns, _ := p.Get("name").(string)
		nom, ver := commun.NomPypi(ns), p.Get("version")
		s, err := commun.DictOuVide(p.Get("source"), "source")
		if err != nil {
			return Lecture{}, err
		}
		var props []string
		gs := p.Get("groups")
		if p.Get("category") == "dev" || (valeur.Vrai(gs) && !contient(gs, "main")) {
			props = []string{"dev"}
		}
		avant := len(r)
		switch typ := s.Get("type"); {
		case typ == "git":
			var com *string
			if c := s.Get("resolved_reference"); c != nil {
				cs, _ := c.(string)
				com = &cs
			}
			e, err := commun.NouvelleEntree("pypi", nom, ver, "git", commun.Opts{Commit: com, Depot: optChaine(s.Get("url")), Props: props})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		case typ == "directory" || typ == "file":
			src := "fichier"
			if typ == "directory" {
				src = "local"
			}
			e, err := commun.NouvelleEntree("pypi", nom, ver, src, commun.Opts{URL: optChaine(s.Get("url"))})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
		case typ == nil || typ == "legacy" || typ == "url":
			fs, err := iterOu(p.Get("files"), "files")
			if err != nil {
				return Lecture{}, err
			}
			for _, fv := range fs {
				f, ok := fv.(*valeur.Objet)
				if !ok {
					return Lecture{}, refus("poetry.lock : fichier illisible")
				}
				hs, _ := f.Get("hash").(string)
				a, v, _ := strings.Cut(hs, ":")
				h, err := commun.Hexa(a, v)
				if err != nil {
					return Lecture{}, err
				}
				src, url := "registre", (*string)(nil)
				if typ == "url" {
					src, url = "url", optChaine(s.Get("url"))
				}
				e, err := commun.NouvelleEntree("pypi", nom, ver, src, commun.Opts{URL: url, Hashes: h, Props: props})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			}
			if len(fs) == 0 {
				e, err := commun.NouvelleEntree("pypi", nom, ver, "registre", commun.Opts{Props: props})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			}
		default:
			return Lecture{}, refus("poetry.lock : source non prévue %s", repr(s))
		}
		if len(r) > avant {
			n := NoeudDe(r[avant])
			parNom[nom] = append(parNom[nom], n)
			if o, ok := p.Get("dependencies").(*valeur.Objet); ok {
				deps = append(deps, depP{n, o})
			}
		}
	}
	// arêtes par nom (une seule version du nom dans le verrou) ; « optional = true » : facultative
	for _, x := range deps {
		for _, n := range x.deps.Cles() {
			cs := parNom[commun.NomPypi(n)]
			if len(cs) != 1 {
				continue
			}
			portee := Inconnue
			if o, ok := x.deps.Get(n).(*valeur.Objet); ok {
				if b, _ := o.Get("optional").(bool); b {
					portee = Option
				}
			}
			g.lier(x.de, cs[0], portee)
		}
	}
	return g.lecture(r), nil
}

// strPyNone suit str(v), None compris.
func strPyNone(v any) string {
	if v == nil {
		return "None"
	}
	return strPy(v)
}

// contient suit « x in v » pour une liste ou une chaîne.
func contient(v any, x string) bool {
	switch l := v.(type) {
	case []any:
		for _, y := range l {
			if y == x {
				return true
			}
		}
	case string:
		return strings.Contains(l, x)
	case *valeur.Objet:
		return l.A(x)
	}
	return false
}

var reVersionPipfile = regexp.MustCompile(`^==(.+)$`)

func pipfile(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	d, err := dictFichier(filepath.Join(base, "Pipfile.lock"), "Pipfile.lock")
	if err != nil {
		return Lecture{}, err
	}
	meta, _ := ouVide(d.Get("_meta")).(*valeur.Objet)
	if !valeur.EgalEntier(meta.Get("pipfile-spec"), 6) {
		return Lecture{}, refus("Pipfile.lock : forme non prévue")
	}
	var r []commun.Entree
	for _, sec := range []struct {
		cle   string
		props []string
	}{{"default", nil}, {"develop", []string{"dev"}}} {
		o, ok := ouVide(d.Get(sec.cle)).(*valeur.Objet)
		if !ok {
			return Lecture{}, refus("Pipfile.lock : %s illisible", sec.cle)
		}
		for _, nom := range o.Cles() {
			p, ok := o.Get(nom).(*valeur.Objet)
			if !ok {
				return Lecture{}, refus("Pipfile.lock : %s illisible", nom)
			}
			switch {
			case p.A("git"):
				var com *string
				if c := p.Get("ref"); c != nil {
					cs, _ := c.(string)
					com = &cs
				}
				e, err := commun.NouvelleEntree("pypi", commun.NomPypi(nom), nil, "git", commun.Opts{Commit: com, Depot: optChaine(p.Get("git")), Props: sec.props})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			case p.A("version"):
				vs, _ := p.Get("version").(string)
				m := reVersionPipfile.FindStringSubmatch(vs)
				if m == nil {
					return Lecture{}, refus("Pipfile.lock : %s %s", nom, repr(p.Get("version")))
				}
				hs, _ := p.Get("hashes").([]any)
				if len(hs) == 0 {
					hs = []any{nil}
				}
				for _, hv := range hs {
					var h commun.Empreintes
					if hv != nil {
						s, _ := hv.(string)
						a, v, ok := strings.Cut(s, ":")
						if !ok {
							return Lecture{}, refus("Pipfile.lock : empreinte illisible %s", repr(hv))
						}
						if h, err = commun.Hexa(a, v); err != nil {
							return Lecture{}, err
						}
					}
					e, err := commun.NouvelleEntree("pypi", commun.NomPypi(nom), m[1], "registre", commun.Opts{Hashes: h, Props: sec.props})
					if err != nil {
						return Lecture{}, err
					}
					r = append(r, e)
				}
			default:
				e, err := commun.NouvelleEntree("pypi", commun.NomPypi(nom), nil, "local", commun.Opts{URL: optChaine(p.Get("path"))})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
			}
		}
	}
	return Lecture{Entrees: r}, nil
}

const nsGradle = "https://schema.gradle.org/dependency-verification"

func gradle(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "gradle", "verification-metadata.xml"))
	if err != nil {
		return Lecture{}, err
	}
	if strings.Contains(t, "<!DOCTYPE") || strings.Contains(t, "<!ENTITY") {
		return Lecture{}, refus("verification-metadata.xml : DTD refusée")
	}
	x, err := xmlarbre.Lire([]byte(t))
	if err != nil {
		return Lecture{}, refus("verification-metadata.xml : %v", err)
	}
	attr := func(e *xmlarbre.Element, k string) string {
		if v, ok := e.Attr(k); ok {
			return v
		}
		return "None"
	}
	var r []commun.Entree
	for _, c := range x.Parcourir(nsGradle, "component") {
		nom := attr(c, "group") + "/" + attr(c, "name")
		var ver any
		if v, ok := c.Attr("version"); ok {
			ver = v
		}
		for _, a := range c.Trouver(nsGradle, "artifact") {
			var url *string
			if v, ok := a.Attr("name"); ok {
				url = &v
			}
			for _, alg := range []string{"sha512", "sha256"} {
				for _, e := range a.Trouver(nsGradle, alg) {
					for _, el := range append([]*xmlarbre.Element{e}, e.Trouver(nsGradle, "also-trust")...) {
						v, _ := el.Attr("value")
						h, err := commun.Hexa(alg, v)
						if err != nil {
							return Lecture{}, err
						}
						en, err := commun.NouvelleEntree("maven", nom, ver, "registre", commun.Opts{URL: url, Hashes: h})
						if err != nil {
							return Lecture{}, err
						}
						r = append(r, en)
					}
				}
			}
			if len(a.Trouver(nsGradle, "sha512")) == 0 && len(a.Trouver(nsGradle, "sha256")) == 0 {
				en, err := commun.NouvelleEntree("maven", nom, ver, "registre", commun.Opts{URL: url, Motif: commun.S("signature PGP ou empreinte faible seulement")})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, en)
			}
		}
	}
	return Lecture{Entrees: r}, nil
}

func nuget(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	t, err := commun.Texte(filepath.Join(base, "packages.lock.json"))
	if err != nil {
		return Lecture{}, err
	}
	v, err := commun.LireJSON(strings.TrimLeft(t, "\ufeff"))
	if err != nil {
		return Lecture{}, err
	}
	d, err := commun.EstDict(v, "packages.lock.json")
	if err != nil {
		return Lecture{}, err
	}
	if !(valeur.EgalEntier(d.Get("version"), 1) || valeur.EgalEntier(d.Get("version"), 2)) {
		return Lecture{}, refus("packages.lock.json de version %s non prévue", repr(d.Get("version")))
	}
	var r []commun.Entree
	var g graphe
	cadres, _ := ouVide(d.Get("dependencies")).(*valeur.Objet)
	for _, cadre := range cadres.Cles() {
		ps, ok := cadres.Get(cadre).(*valeur.Objet)
		if !ok {
			return Lecture{}, refus("packages.lock.json : %s illisible", cadre)
		}
		ici := map[string]Noeud{}
		for _, nom := range ps.Cles() {
			p, ok := ps.Get(nom).(*valeur.Objet)
			if !ok {
				return Lecture{}, refus("packages.lock.json : %s illisible", nom)
			}
			if p.Get("type") == "Project" {
				e, err := commun.NouvelleEntree("nuget", nom, nil, "local", commun.Opts{})
				if err != nil {
					return Lecture{}, err
				}
				r = append(r, e)
				ici[strings.ToLower(nom)] = NoeudDe(e)
				continue
			}
			var h commun.Empreintes
			if valeur.Vrai(p.Get("contentHash")) {
				s, _ := p.Get("contentHash").(string)
				b, err := commun.B64Strict(s)
				if err != nil {
					return Lecture{}, refus("packages.lock.json : contentHash illisible %s", repr(s))
				}
				h = commun.Empreintes{{Alg: "sha512", Hex: hex.EncodeToString(b)}}
			}
			var forme *string
			if len(h) > 0 {
				forme = commun.S(commun.NugetSansSignature)
			}
			if !p.A("resolved") {
				return Lecture{}, refus("packages.lock.json : %s sans resolved", nom)
			}
			e, err := commun.NouvelleEntree("nuget", nom, p.Get("resolved"), "registre", commun.Opts{Hashes: h, Forme: forme})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
			ici[strings.ToLower(nom)] = NoeudDe(e)
		}
		for _, nom := range ps.Cles() {
			p, _ := ps.Get(nom).(*valeur.Objet)
			de := ici[strings.ToLower(nom)]
			if t, _ := p.Get("type").(string); t == "Direct" {
				g.lier(Noeud{Racine: true}, de, Inconnue)
			}
			ds, _ := p.Get("dependencies").(*valeur.Objet)
			for _, n := range ds.Cles() {
				if c, ok := ici[strings.ToLower(n)]; ok {
					g.lier(de, c, Inconnue)
				}
			}
		}
	}
	return g.lecture(r), nil
}
