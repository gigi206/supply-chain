package fermeture

import (
	"fmt"
	"regexp"
	"sort"
	"strconv"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/pyrepr"
	"fermeture/internal/reseau"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// Ce qui se fait avant tout téléchargement d'archive : lecture des verrous, .pom dérivés, fichiers de PyPI,
// groupes de Gradle, noms à plat de npm. Port des fonctions du même nom de fermer.py.

// PomDerive : motif d'un .pom absent du verrou de maven-lockfile.
const PomDerive = ".pom absent du verrou (dérivé de l'artefact)"

// registresHermeto : hôtes dont une archive de package-lock prend le nom à plat de Hermeto.
var registresHermeto = map[string]bool{"registry.npmjs.org": true, "registry.yarnpkg.com": true}

// Lu est le résultat de la lecture de tous les paquets.
type Lu struct {
	Entrees []commun.Entree
	Aretes  []verrous.Arete
	Tetes   []verrous.Noeud
}

// Lire suit lire de fermer.py : un lecteur par paquet, .pom dérivés pour Maven, fusion, marque « à plat » des archives
// d'un package-lock.
func Lire(src string, paquets []verrous.Paquet) (Lu, error) {
	var lu Lu
	plats := map[string]bool{}
	for _, pk := range paquets {
		l, err := verrous.Lecteurs[pk.Type](src, pk.Chemin, pk.Options)
		if err != nil {
			return Lu{}, err
		}
		es := l.Entrees
		for i := range es {
			es[i].PorteeLue = typesPortee[pk.Type]
		}
		if pk.Type == "maven" || pk.Type == "x-maven" {
			d, err := pomsDerives(es)
			if err != nil {
				return Lu{}, err
			}
			es = append(es, d...)
		}
		if pk.Type == "npm" {
			for _, e := range es {
				plats[commun.CleFusion(e)] = true
			}
		}
		lu.Entrees = append(lu.Entrees, es...)
		lu.Aretes = append(lu.Aretes, l.Aretes...)
		lu.Tetes = append(lu.Tetes, l.Tetes...)
	}
	lu.Entrees = commun.Fusion(lu.Entrees)
	for i := range lu.Entrees {
		if plats[commun.CleFusion(lu.Entrees[i])] {
			lu.Entrees[i].Plat = true
		}
	}
	return lu, nil
}

// pomsDerives suit poms_derives : une entrée sans empreinte par .pom manquant d'un artefact Maven.
func pomsDerives(es []commun.Entree) ([]commun.Entree, error) {
	urls := map[string]bool{}
	for _, e := range es {
		if e.Type == "maven" && e.URL != nil {
			urls[*e.URL] = true
		}
	}
	var r []commun.Entree
	for _, e := range es {
		u := commun.Val(e.URL)
		if e.Type != "maven" || e.Source != "registre" || !strings.HasPrefix(u, "https://") || strings.HasSuffix(u, ".pom") {
			continue
		}
		_, a, _ := strings.Cut(e.Nom, "/")
		v := "None"
		if e.Version != nil {
			v = *e.Version
		}
		p := u[:strings.LastIndex(u, "/")] + "/" + a + "-" + v + ".pom"
		if urls[p] {
			continue
		}
		urls[p] = true
		x, err := commun.NouvelleEntree("maven", e.Nom, e.Version, "registre", commun.Opts{URL: commun.S(p), Motif: commun.S(PomDerive)})
		if err != nil {
			return nil, err
		}
		r = append(r, x)
	}
	return r, nil
}

// NpmPlat suit npm_plat : chemin à plat d'une archive de package-lock (« <nom>-<version>.tgz », @ ôté, / en -).
func NpmPlat(e commun.Entree) string {
	if !e.Plat || e.Type != "npm" || e.Source != "registre" || !registresHermeto[commun.Decouper(commun.Val(e.URL)).Hote()] {
		return ""
	}
	v := "None"
	if e.Version != nil {
		v = *e.Version
	}
	return "npm/" + strings.ReplaceAll(strings.TrimPrefix(e.Nom+"-"+v+".tgz", "@"), "/", "-")
}

// collisionsNpm suit collisions_npm : un chemin à plat partagé par plusieurs archives les fait toutes refuser.
func collisionsNpm(es []commun.Entree) map[string]string {
	par := map[string]map[string][2]string{}
	for _, e := range es {
		p := NpmPlat(e)
		if p == "" {
			continue
		}
		if par[p] == nil {
			par[p] = map[string][2]string{}
		}
		k := e.Nom + "\x00" + commun.Val(e.Version) + "\x00" + commun.Val(e.URL) + "\x00" + e.Hashes.Cle()
		par[p][k] = [2]string{e.Nom, commun.Val(e.Version)}
	}
	r := map[string]string{}
	for p, s := range par {
		if len(s) < 2 {
			continue
		}
		var noms []string
		for _, x := range s {
			noms = append(noms, x[0]+" "+x[1])
		}
		sort.Strings(noms)
		r[p] = fmt.Sprintf("nom à plat de Hermeto partagé : %s (%s)", p, strings.Join(noms, ", "))
	}
	return r
}

// RoueCompatible suit roue_compatible : sur-ensemble des roues qui peuvent servir sur la cible.
func RoueCompatible(nom string, c Cible) bool {
	t := strings.Split(nom[:len(nom)-4], "-")
	if len(t) < 5 {
		return true
	}
	py, abi, plat := strings.Split(t[len(t)-3], "."), t[len(t)-2], strings.Split(t[len(t)-1], ".")
	maj, mineur, _ := strings.Cut(c.Python, ".")
	reCp := regexp.MustCompile(`^cp` + regexp.QuoteMeta(maj) + `\p{Nd}+$`)
	okPy := false
	for _, p := range py {
		if p == "py"+maj || p == "py"+maj+mineur || p == "cp"+maj+mineur {
			okPy = true
		} else if reCp.MatchString(p) && strings.Contains(abi, "abi3") {
			a, e1 := strconv.Atoi(p[2+len(maj):])
			b, e2 := strconv.Atoi(mineur)
			if e1 == nil && e2 == nil && a <= b {
				okPy = true
			}
		}
	}
	okPlat := false
	for _, x := range plat {
		if x == "any" || (strings.HasPrefix(x, "manylinux") || strings.HasPrefix(x, "linux")) && strings.HasSuffix(x, "_"+c.Machine) {
			okPlat = true
		}
	}
	return okPy && okPlat
}

func garder(nom string, roues bool, c *Cible) bool {
	return !strings.HasSuffix(nom, ".whl") || (roues && (c == nil || RoueCompatible(nom, *c)))
}

// fichiersPypi suit fichiers_pypi : requirements.txt ne donne que des empreintes ; l'index dit quel fichier les porte.
// L'index n'est pas cru, l'empreinte si.
func fichiersPypi(es []commun.Entree, roues bool, c *Cible, net reseau.Telechargeur) ([]commun.Entree, error) {
	var r []commun.Entree
	type cle struct{ nom, ver string }
	par := map[cle][]commun.Entree{}
	var ordre []cle
	type direct struct {
		e    commun.Entree
		pris bool
	}
	directs := map[cle]*direct{}
	var ordreD []cle
	for _, e := range es {
		u := commun.Val(e.URL)
		k := cle{e.Nom, commun.Val(e.Version)}
		switch {
		case e.Type == "pypi" && e.Source == "registre" && !strings.HasPrefix(u, "https://files.pythonhosted.org/"):
			if _, ok := par[k]; !ok {
				ordre = append(ordre, k)
			}
			par[k] = append(par[k], e)
		case e.Type == "pypi" && e.Source == "registre":
			pris := garder(commun.Unquote(u[strings.LastIndex(u, "/")+1:]), roues, c)
			if directs[k] == nil {
				directs[k] = &direct{e: e}
				ordreD = append(ordreD, k)
			}
			directs[k].pris = directs[k].pris || pris
			if pris {
				r = append(r, e)
			}
		default:
			r = append(r, e)
		}
	}
	motif := func() *string {
		return commun.S(fmt.Sprintf("aucun fichier pour la cible %s %s", c.Python, c.Machine))
	}
	if c != nil {
		for _, k := range ordreD {
			if d := directs[k]; !d.pris {
				x := d.e
				x.URL, x.Hashes, x.Motif = nil, nil, motif()
				r = append(r, x)
			}
		}
	}
	sort.Slice(ordre, func(i, j int) bool {
		return ordre[i].nom < ordre[j].nom || ordre[i].nom == ordre[j].nom && ordre[i].ver < ordre[j].ver
	})
	for _, k := range ordre {
		l := par[k]
		index := l[0].URL
		if index != nil && *index != "https://pypi.org/simple" && *index != "https://pypi.org/simple/" {
			return nil, commun.Refuser("index non prévu : %s", *index)
		}
		voulues := map[string]bool{}
		for _, e := range l {
			if h, ok := e.Hashes.Get("sha256"); ok {
				voulues[h] = true
			}
		}
		if len(voulues) == 0 {
			r = append(r, l...)
			continue
		}
		b, err := net.Get("https://pypi.org/simple/"+k.nom+"/", "application/vnd.pypi.simple.v1+json")
		if err != nil {
			return nil, err
		}
		v, err := commun.LireJSON(string(b))
		if err != nil {
			return nil, err
		}
		d, err := commun.EstDict(v, "index")
		if err != nil {
			return nil, err
		}
		fs, ok := d.Get("files").([]any)
		if !ok {
			return nil, commun.Refuser("index : files illisible")
		}
		type fichier struct{ nom, url, sha string }
		var avec, pris []fichier
		for _, fv := range fs {
			f, ok := fv.(*valeur.Objet)
			if !ok {
				continue
			}
			hs, _ := f.Get("hashes").(*valeur.Objet)
			sha, _ := hs.Get("sha256").(string)
			if !voulues[sha] {
				continue
			}
			nom, _ := f.Get("filename").(string)
			url, _ := f.Get("url").(string)
			x := fichier{nom, url, sha}
			avec = append(avec, x)
			if garder(nom, roues, c) {
				pris = append(pris, x)
			}
		}
		if len(pris) == 0 && c != nil && len(avec) > 0 {
			x := l[0]
			x.URL, x.Hashes, x.Motif = nil, nil, motif()
			r = append(r, x)
			continue
		}
		if len(pris) == 0 {
			s := ""
			if !roues {
				s = " (archives source seulement)"
			}
			return nil, commun.Refuser("%s %s : aucun fichier de l'index n'a une empreinte du verrou%s", k.nom, k.ver, s)
		}
		for _, f := range pris {
			x := l[0]
			x.URL, x.Hashes = commun.S(f.url), commun.Empreintes{{Alg: "sha256", Hex: f.sha}}
			r = append(r, x)
		}
	}
	return r, nil
}

// gradleGroupes suit gradle_groupes : une entrée par fichier, avec les valeurs admises (also-trust compris) ;
// l'empreinte gardée par algorithme est la plus petite des admises (min de l'oracle).
func gradleGroupes(es []commun.Entree) []commun.Entree {
	var r []commun.Entree
	idx := map[string]int{}
	ordreAlg := map[int][]string{}
	for _, e := range es {
		u := commun.Val(e.URL)
		if e.Type == "maven" && u != "" && !strings.Contains(u, "://") && len(e.Hashes) > 0 {
			k := e.Nom + "\x00" + commun.Val(e.Version) + "\x00" + u
			i, ok := idx[k]
			if !ok {
				x := e
				x.Valeurs = map[string][]string{}
				r = append(r, x)
				i = len(r) - 1
				idx[k] = i
			}
			for _, h := range e.Hashes {
				if _, vu := r[i].Valeurs[h.Alg]; !vu {
					ordreAlg[i] = append(ordreAlg[i], h.Alg)
				}
				if !commun.A(r[i].Valeurs[h.Alg], h.Hex) {
					r[i].Valeurs[h.Alg] = append(r[i].Valeurs[h.Alg], h.Hex)
				}
			}
			continue
		}
		r = append(r, e)
	}
	for _, i := range idx {
		var hs commun.Empreintes
		for _, a := range ordreAlg[i] {
			sort.Strings(r[i].Valeurs[a])
			hs = append(hs, commun.Empreinte{Alg: a, Hex: r[i].Valeurs[a][0]})
		}
		r[i].Hashes = hs
	}
	return r
}

type cleModule struct{ nom, ver string }

// modulesGradle suit modules_gradle : l'entrée du .module de chaque composant, s'il n'y en a qu'une.
func modulesGradle(es []commun.Entree) map[cleModule]commun.Entree {
	par := map[cleModule][]commun.Entree{}
	for _, e := range es {
		if e.Type != "maven" || e.Valeurs == nil {
			continue
		}
		_, a, _ := strings.Cut(e.Nom, "/")
		if commun.Val(e.URL) == a+"-"+commun.Val(e.Version)+".module" {
			k := cleModule{e.Nom, commun.Val(e.Version)}
			par[k] = append(par[k], e)
		}
	}
	r := map[cleModule]commun.Entree{}
	for k, v := range par {
		if len(v) == 1 {
			r[k] = v[0]
		}
	}
	return r
}

var formeModule = regexp.MustCompile(`^(?:\.\./([A-Za-z0-9+._~\-]+)/)?([A-Za-z0-9@!+._~\-]+)$`)

// adresseModule suit adresse_module : files[] d'un module Gradle, une seule adresse pour le nom, sous deux formes.
func adresseModule(b []byte, nom string) (string, error) {
	v, err := commun.LireJSON(string(b))
	if err != nil {
		return "", err
	}
	j, err := commun.EstDict(v, "module Gradle")
	if err != nil {
		return "", err
	}
	nonPrevu := commun.Refuser("module Gradle : forme non prévue (variants, files, name, url)")
	vs, ok := j.Get("variants").([]any)
	if !ok {
		return "", nonPrevu
	}
	urls := map[string]bool{}
	for _, vv := range vs {
		vo, ok := vv.(*valeur.Objet)
		if !ok {
			return "", nonPrevu
		}
		fs := []any{}
		if vo.A("files") {
			if fs, ok = vo.Get("files").([]any); !ok {
				return "", nonPrevu
			}
		}
		for _, fv := range fs {
			f, ok := fv.(*valeur.Objet)
			if !ok {
				return "", nonPrevu
			}
			n, ok1 := f.Get("name").(string)
			u, ok2 := f.Get("url").(string)
			if !ok1 || !ok2 {
				return "", nonPrevu
			}
			if n == nom {
				urls[u] = true
			}
		}
	}
	if len(urls) != 1 {
		return "", commun.Refuser("module Gradle : %d adresses pour %s", len(urls), nom)
	}
	var u string
	for x := range urls {
		u = x
	}
	m := formeModule.FindStringSubmatch(u)
	if m == nil || m[1] == "." || m[1] == ".." || m[2] == "." || m[2] == ".." {
		return "", commun.Refuser("%s", truncRepr("module Gradle : adresse non prévue ", u, 200))
	}
	return u, nil
}

// truncRepr suit f"{texte}{v!r}"[:n].
func truncRepr(texte, v string, n int) string {
	return pyrepr.Tronque(texte+pyrepr.Chaine(v), n)
}
