package verrous

import (
	"path/filepath"
	"regexp"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/valeur"
)

// Registres JavaScript connus : une archive qui en vient est « registre », sinon « url ».
var registresJS = map[string]bool{"registry.npmjs.org": true, "registry.yarnpkg.com": true, "npm.jsr.io": true}

// Le « 9-~ » de l'oracle n'est pas une plage en Python : « - » y est littéral.
var reNomNpm = regexp.MustCompile(`^(?:@[a-z0-9~_.][a-z0-9\-~_.]*/)?[a-zA-Z0-9~_.\-]+$`)

var reGitCommitFin = regexp.MustCompile(`\.git#[0-9a-f]{40}$`)

// adresseJS suit javascript._url : (source, adresse, commit).
func adresseJS(u any) (string, string, *string, error) {
	s, ok := u.(string)
	if !ok {
		return "", "", nil, refus("resolved illisible : %s", repr(u))
	}
	if strings.HasPrefix(s, "git+") || strings.HasPrefix(s, "git:") || strings.HasPrefix(s, "git@") || reGitCommitFin.MatchString(s) {
		depot, com, _ := strings.Cut(s, "#")
		var c *string
		if com != "" {
			c = &com
		}
		return "git", strings.TrimPrefix(depot, "git+"), c, nil
	}
	if strings.HasPrefix(s, "file:") || strings.HasPrefix(s, "./") || strings.HasPrefix(s, "../") {
		p, _, _ := strings.Cut(strings.TrimPrefix(s, "file:"), "#")
		return "fichier", p, nil, nil
	}
	a := commun.Decouper(s)
	if (a.Scheme != "https" && a.Scheme != "http") || a.Hote() == "" || a.AUtilisateur() {
		return "", "", nil, refus("URL non prévue : %s", repr(s))
	}
	sans, _, _ := strings.Cut(s, "#")
	if registresJS[a.Hote()] {
		return "registre", sans, nil, nil
	}
	return "url", sans, nil, nil
}

func nomNpm(n any) (string, error) {
	s, ok := n.(string)
	if !ok || !reNomNpm.MatchString(s) {
		return "", refus("nom npm illisible : %s", repr(n))
	}
	return s, nil
}

// localJS suit _local : paquet interne d'après son package.json (sans nom : rien).
func localJS(racine, sous string) (*commun.Entree, error) {
	f, err := commun.Dans(racine, commun.Joindre(sous, "package.json"))
	if err != nil {
		return nil, err
	}
	if !commun.EstFichier(f) {
		return nil, nil
	}
	d, err := dictFichier(f, "package.json")
	if err != nil {
		return nil, err
	}
	if !valeur.Vrai(d.Get("name")) {
		return nil, nil
	}
	e, err := commun.NouvelleEntree("npm", d.Get("name"), d.Get("version"), "local", commun.Opts{URL: commun.S(sous)})
	if err != nil {
		return nil, err
	}
	return &e, nil
}

// cheminSous suit str(PurePosixPath(sous) / chemin) : « . » ôtés, pas de « / » final.
func cheminSous(sous string, autres ...string) string {
	p := append(commun.PartiesPosix(sous), []string{}...)
	for _, a := range autres {
		if strings.HasPrefix(a, "/") {
			p = nil
		}
		p = append(p, commun.PartiesPosix(a)...)
	}
	if len(p) == 0 {
		if strings.HasPrefix(sous, "/") {
			return "/"
		}
		return "."
	}
	r := strings.Join(p, "/")
	if strings.HasPrefix(sous, "/") {
		r = "/" + r
	}
	return r
}

var sectionsDeps = []string{"dependencies", "devDependencies", "optionalDependencies"}

// npm suit javascript.npm (verrou v2 et v3). Arêtes : résolution des node_modules, comme le fait npm.
func npm(racine, sous string, _ Options) (Lecture, error) {
	base, err := commun.Dans(racine, sous)
	if err != nil {
		return Lecture{}, err
	}
	f := filepath.Join(base, "npm-shrinkwrap.json")
	if !commun.EstFichier(f) {
		f = filepath.Join(base, "package-lock.json")
	}
	d, err := dictFichier(f, "package-lock.json")
	if err != nil {
		return Lecture{}, err
	}
	paquets, ok := d.Get("packages").(*valeur.Objet)
	lv := d.Get("lockfileVersion")
	if !(valeur.EgalEntier(lv, 2) || valeur.EgalEntier(lv, 3)) || !ok {
		return Lecture{}, refus("verrou npm de version %s non prévue", repr(lv))
	}
	var r []commun.Entree
	noeuds := map[string]Noeud{}
	for _, chemin := range paquets.Cles() {
		p, err := commun.EstDict(paquets.Get(chemin), chemin)
		if err != nil {
			return Lecture{}, err
		}
		if !commun.A(strings.Split(chemin, "/"), "node_modules") {
			c := chemin
			if c == "" {
				c = "."
			}
			dd, err := commun.Dans(base, c)
			if err != nil {
				return Lecture{}, err
			}
			fp := filepath.Join(dd, "package.json")
			if !commun.EstFichier(fp) {
				return Lecture{}, refus("package-lock.json : %s sans package.json", c)
			}
			pj, err := dictFichier(fp, "package.json")
			if err != nil {
				return Lecture{}, err
			}
			for _, s := range sectionsDeps {
				if !valeur.Egal(ouVide(pj.Get(s)), ouVide(p.Get(s))) {
					return Lecture{}, refus("package-lock.json ne suit pas package.json : %s %s", c, s)
				}
			}
		}
		if !strings.Contains(chemin, "node_modules/") && !strings.HasPrefix(chemin, "node_modules") {
			var nom any = p.Get("name")
			if !valeur.Vrai(nom) {
				if chemin != "" {
					nom = chemin[strings.LastIndex(chemin, "/")+1:]
				} else {
					nom = d.Get("name")
				}
			}
			n, err := nomNpm(nom)
			if err != nil {
				return Lecture{}, err
			}
			u := chemin
			if u == "" {
				u = "."
			}
			e, err := commun.NouvelleEntree("npm", n, p.Get("version"), "local", commun.Opts{URL: commun.S(u)})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
			noeuds[chemin] = NoeudDe(e)
			continue
		}
		if b, _ := p.Get("link").(bool); b {
			cible := p.Get("resolved")
			cs, ok := cible.(string)
			if !ok || !paquets.A(cs) {
				return Lecture{}, refus("lien npm sans cible dans le verrou : %s -> %s", chemin, repr(cible))
			}
			continue
		}
		var nomBrut any = p.Get("name")
		if !valeur.Vrai(nomBrut) {
			i := strings.LastIndex(chemin, "node_modules/")
			nomBrut = chemin[i+len("node_modules/"):]
		}
		nom, err := nomNpm(nomBrut)
		if err != nil {
			return Lecture{}, err
		}
		var props []string
		if b, _ := p.Get("dev").(bool); b {
			props = []string{"dev"}
		}
		if b, _ := p.Get("inBundle").(bool); b && !p.A("resolved") {
			e, err := commun.NouvelleEntree("npm", nom, p.Get("version"), "registre",
				commun.Opts{Props: append(props, "bundled"), Motif: commun.S(commun.Embarque)})
			if err != nil {
				return Lecture{}, err
			}
			r = append(r, e)
			noeuds[chemin] = NoeudDe(e)
			continue
		}
		var h commun.Empreintes
		if p.A("integrity") {
			s, ok := p.Get("integrity").(string)
			if !ok {
				return Lecture{}, refus("integrity illisible : %s", chemin)
			}
			if h, err = commun.SRI(s); err != nil {
				return Lecture{}, err
			}
		}
		if !p.A("resolved") {
			return Lecture{}, refus("paquet sans adresse : %s", chemin)
		}
		source, url, com, err := adresseJS(p.Get("resolved"))
		if err != nil {
			return Lecture{}, err
		}
		var e commun.Entree
		if source == "git" {
			e, err = commun.NouvelleEntree("npm", nom, p.Get("version"), "git", commun.Opts{Commit: com, Depot: commun.S(url), Props: props})
		} else {
			e, err = commun.NouvelleEntree("npm", nom, p.Get("version"), source, commun.Opts{URL: commun.S(url), Hashes: h, Props: props})
		}
		if err != nil {
			return Lecture{}, err
		}
		r = append(r, e)
		noeuds[chemin] = NoeudDe(e)
	}
	return Lecture{Entrees: r}.avec(aretesNpm(paquets, noeuds)), nil
}

func (l Lecture) avec(g graphe) Lecture {
	l.Aretes, l.Tetes = g.aretes, g.tetes
	return l
}

// aretesNpm : pour chaque paquet du verrou, chaque dépendance déclarée est résolue comme le fait npm (node_modules du
// paquet, puis ceux des dossiers parents). Les liens d'espaces de travail sont suivis. Une dépendance non trouvée
// (facultative non installée, autre plateforme) n'a pas d'arête.
func aretesNpm(paquets *valeur.Objet, noeuds map[string]Noeud) graphe {
	var g graphe
	cible := func(chemin string) (string, bool) {
		for i := 0; i < 8; i++ {
			p, ok := paquets.Get(chemin).(*valeur.Objet)
			if !ok {
				return "", false
			}
			if b, _ := p.Get("link").(bool); !b {
				return chemin, true
			}
			chemin, _ = p.Get("resolved").(string)
		}
		return "", false
	}
	trouver := func(depuis, nom string) (string, bool) {
		cour := depuis
		for {
			cand := "node_modules/" + nom
			if cour != "" {
				cand = cour + "/node_modules/" + nom
			}
			if paquets.A(cand) {
				return cible(cand)
			}
			if cour == "" {
				return "", false
			}
			i := strings.LastIndex(cour, "node_modules/")
			if i < 0 {
				cour = ""
			} else {
				cour = strings.TrimSuffix(cour[:i], "/")
			}
		}
	}
	for _, chemin := range paquets.Cles() {
		de, ok := noeuds[chemin]
		if !ok {
			continue
		}
		p, _ := paquets.Get(chemin).(*valeur.Objet)
		interne := !strings.Contains(chemin, "node_modules/") && !strings.HasPrefix(chemin, "node_modules")
		if interne && chemin == "" {
			g.tete(de)
		}
		sections := [][2]string{{"dependencies", Execution}, {"optionalDependencies", Option}, {"peerDependencies", Pair}}
		if interne {
			sections = append(sections, [2]string{"devDependencies", Dev})
		}
		meta, _ := p.Get("peerDependenciesMeta").(*valeur.Objet)
		for _, s := range sections {
			deps, _ := p.Get(s[0]).(*valeur.Objet)
			for _, n := range deps.Cles() {
				vers, ok := trouver(chemin, n)
				if !ok {
					continue
				}
				nv, ok := noeuds[vers]
				if !ok {
					continue
				}
				portee := s[1]
				if s[0] == "peerDependencies" {
					if m, _ := meta.Get(n).(*valeur.Objet); m != nil {
						if b, _ := m.Get("optional").(bool); b {
							portee = Option
						}
					}
				}
				g.lier(de, nv, portee)
			}
		}
	}
	return g
}
