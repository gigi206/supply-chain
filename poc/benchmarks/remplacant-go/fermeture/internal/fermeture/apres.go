package fermeture

import (
	"archive/tar"
	"archive/zip"
	"bytes"
	"compress/bzip2"
	"compress/gzip"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"unicode/utf8"

	"fermeture/internal/commun"
	"fermeture/internal/empreinte"
	"fermeture/internal/format/yamlstrict"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// Ce qui se fait après les téléchargements : crates des archives source Python, sources des recettes conan,
// go.mod du graphe, vendor/ de Go, sommes de Maven. Port des fonctions du même nom de fermer.py.

// locksDans suit locks_dans : les Cargo.lock d'une archive source (tar.gz, tgz, tar.bz2, zip). xz n'est pas lu
// (pas de décodeur dans la bibliothèque standard de Go) : refus dit, écart connu avec l'oracle.
func locksDans(p string) ([]string, error) {
	n := filepath.Base(p)
	nonUTF8 := func() error { return commun.Refuser("%s : Cargo.lock non UTF-8", n) }
	switch {
	case strings.HasSuffix(n, ".tar.xz"):
		return nil, commun.Refuser("%s : xz non lu (aucun décodeur xz dans la bibliothèque standard de Go)", n)
	case strings.HasSuffix(n, ".tar.gz") || strings.HasSuffix(n, ".tgz") || strings.HasSuffix(n, ".tar.bz2"):
		fh, err := os.Open(p)
		if err != nil {
			return nil, commun.Refuser("%s : %v", n, err)
		}
		defer fh.Close()
		var r io.Reader
		if strings.HasSuffix(n, ".tar.bz2") {
			r = bzip2.NewReader(fh)
		} else {
			z, err := gzip.NewReader(fh)
			if err != nil {
				return nil, commun.Refuser("%s : %v", n, err)
			}
			r = z
		}
		t := tar.NewReader(r)
		var l []string
		for {
			h, err := t.Next()
			if err == io.EOF {
				return l, nil
			}
			if err != nil {
				return nil, commun.Refuser("%s : %v", n, err)
			}
			if h.Typeflag == tar.TypeReg && commun.NomFinal(h.Name) == "Cargo.lock" && h.Size < 1<<24 {
				b, err := io.ReadAll(t)
				if err != nil {
					return nil, commun.Refuser("%s : %v", n, err)
				}
				if !utf8.Valid(b) {
					return nil, nonUTF8()
				}
				l = append(l, string(b))
			}
		}
	case strings.HasSuffix(n, ".zip"):
		z, err := zip.OpenReader(p)
		if err != nil {
			return nil, commun.Refuser("%s : %v", n, err)
		}
		defer z.Close()
		var l []string
		for _, f := range z.File {
			if commun.NomFinal(f.Name) == "Cargo.lock" && f.UncompressedSize64 < 1<<24 {
				r, err := f.Open()
				if err != nil {
					return nil, commun.Refuser("%s : %v", n, err)
				}
				b, err := io.ReadAll(r)
				r.Close()
				if err != nil {
					return nil, commun.Refuser("%s : %v", n, err)
				}
				if !utf8.Valid(b) {
					return nil, nonUTF8()
				}
				l = append(l, string(b))
			}
		}
		return l, nil
	}
	return nil, nil
}

// cratesCachees suit crates_cachees : les Cargo.lock des archives source Python (extensions en Rust) donnent des
// dépendances de construction ; les crates internes sont dans l'archive elle-même (dans le SBOM, sans téléchargement).
func (f *Fermeture) cratesCachees(faits []commun.Entree) ([]commun.Entree, error) {
	var r []commun.Entree
	for _, e := range faits {
		if e.Type != "pypi" || e.SHA256 == nil {
			continue
		}
		for _, x := range f.Fichiers {
			if x.SHA256 != *e.SHA256 {
				continue
			}
			p := filepath.Join(f.Sortie, "deps", filepath.FromSlash(x.Chemin))
			locks, err := locksDans(p)
			if err != nil {
				return nil, err
			}
			for _, lock := range locks {
				l, err := verrous.CargoTexte(lock)
				if err != nil {
					return nil, err
				}
				note := "crate du Cargo.lock de " + filepath.Base(p)
				for _, c := range l.Entrees {
					if c.Source == "local" {
						c.Source, c.Motif = "registre", commun.S(commun.Embarque)
					}
					c.Note = commun.S(note)
					r = append(r, c)
				}
			}
		}
	}
	return commun.Fusion(r), nil
}

// sourcesConan suit sources_conan : les sources de conandata.yml des recettes fermées (une entrée par bloc url/sha256
// de la version du verrou) ; manques connus dits dans le SBOM.
func (f *Fermeture) sourcesConan(faits []commun.Entree) []commun.Entree {
	var r []commun.Entree
	vus := map[string]bool{}
	for _, e := range faits {
		if e.Type != "conan" || !strings.HasSuffix(commun.Val(e.URL), "/conan_export.tgz") {
			continue
		}
		rrev, _ := e.Qualif.Get("rrev")
		quoi := fmt.Sprintf("conan %s/%s#%s", e.Nom, version(e), premierCar(rrev, 8))
		var b []byte
		for _, x := range f.Fichiers {
			if e.SHA256 != nil && x.SHA256 == *e.SHA256 {
				b, _ = os.ReadFile(filepath.Join(f.Sortie, "deps", filepath.FromSlash(x.Chemin)))
				break
			}
		}
		texte, ok := membreTgz(b, "conandata.yml")
		if !ok {
			f.Manques = append(f.Manques, quoi+" : pas de conandata.yml, sources inconnues sans exécuter la recette")
			continue
		}
		v, err := yamlstrict.Lire(strings.ToValidUTF8(texte, "�"))
		if err != nil {
			f.Manques = append(f.Manques, fmt.Sprintf("%s : conandata.yml illisible (%v), sources non fermées", quoi, err))
			continue
		}
		d, _ := v.(*valeur.Objet)
		s, a := d.Lire("sources")
		if !a || s == nil {
			f.Manques = append(f.Manques, quoi+" : conandata.yml sans sources, sources inconnues sans exécuter la recette")
			continue
		}
		so, ok := s.(*valeur.Objet)
		if !ok || !so.A(version(e)) {
			f.Manques = append(f.Manques, quoi+" : version absente des sources de conandata.yml, sources non fermées")
			continue
		}
		var blocs []*valeur.Objet
		pile := []any{so.Get(version(e))}
		for len(pile) > 0 {
			x := pile[len(pile)-1]
			pile = pile[:len(pile)-1]
			switch y := x.(type) {
			case *valeur.Objet:
				if y.A("url") {
					blocs = append(blocs, y)
					continue
				}
				cles := y.Cles()
				sort.Sort(sort.Reverse(sort.StringSlice(cles)))
				for _, k := range cles {
					pile = append(pile, y.Get(k))
				}
			case []any:
				for i := len(y) - 1; i >= 0; i-- {
					pile = append(pile, y[i])
				}
			}
		}
		if len(blocs) == 0 {
			f.Manques = append(f.Manques, quoi+" : aucune adresse de source lisible dans conandata.yml")
		}
		for _, x := range blocs {
			var us []any
			if l, ok := x.Get("url").([]any); ok {
				us = l
			} else {
				us = []any{x.Get("url")}
			}
			bon := len(us) > 0
			for _, u := range us {
				if s, ok := u.(string); !ok || s == "" {
					bon = false
				}
			}
			if !bon {
				f.Manques = append(f.Manques, quoi+" : adresse de source illisible")
				continue
			}
			u := us[0].(string)
			for _, c := range us {
				if f.Net.Admise(c.(string)) {
					u = c.(string)
					break
				}
			}
			var h commun.Empreintes
			var motif *string
			switch sv := x.Get("sha256").(type) {
			case string:
				var err error
				if h, err = commun.Hexa("sha256", strings.ToLower(sv)); err != nil {
					motif = commun.S("sha256 illisible dans conandata.yml : " + commun.ReprChaine(premierCar(sv, 24)))
				}
			case nil:
				if x.A("commit") {
					motif = commun.S("source git (commit) dans conandata.yml : non prévue")
				}
			default:
				motif = commun.S("sha256 illisible dans conandata.yml")
			}
			k := u + "\x00" + h.Cle() + "\x00" + commun.Val(motif)
			if vus[k] {
				continue
			}
			vus[k] = true
			props := []string{"conan"}
			if commun.A(e.Props, "build") {
				props = append(props, "build")
			}
			en, err := commun.NouvelleEntree("generic", e.Nom, e.Version, "url", commun.Opts{URL: commun.S(u), Hashes: h, Motif: motif, Props: props})
			if err == nil {
				r = append(r, en)
			}
		}
	}
	return r
}

func premierCar(s string, n int) string {
	r := []rune(s)
	if len(r) > n {
		return string(r[:n])
	}
	return s
}

// membreTgz renvoie le contenu du membre nom d'un .tgz.
func membreTgz(b []byte, nom string) (string, bool) {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return "", false
	}
	t := tar.NewReader(z)
	for {
		h, err := t.Next()
		if err != nil {
			return "", false
		}
		if h.Name == nom {
			c, err := io.ReadAll(t)
			return string(c), err == nil
		}
	}
}

// ModsGo suit mods_go : les go.mod du graphe (lignes « /go.mod h1: » de go.sum), que Go lit avant de construire.
// Renvoie leur nombre, et les octets contrôlés de chacun (pour les arêtes du SBOM).
func (f *Fermeture) ModsGo(src string, paquets []verrous.Paquet) (int, map[verrous.ModVer][]byte, error) {
	n := 0
	lus := map[verrous.ModVer][]byte{}
	var mu sync.Mutex
	for _, pk := range paquets {
		if pk.Type != "gomod" {
			continue
		}
		base, err := commun.Dans(src, pk.Chemin)
		if err != nil {
			return 0, nil, err
		}
		dossiers := []string{base}
		wd, wu, aw, err := verrous.GoWork(base, src)
		if err != nil {
			return 0, nil, err
		}
		if aw {
			dossiers = nil
			for _, u := range wu {
				d, err := commun.Dans(wd, u)
				if err != nil {
					return 0, nil, err
				}
				dossiers = append(dossiers, d)
			}
		}
		var sommes []string
		for _, d := range dossiers {
			if commun.EstFichier(filepath.Join(d, "go.sum")) {
				sommes = append(sommes, filepath.Join(d, "go.sum"))
			}
		}
		if aw && commun.EstFichier(filepath.Join(wd, "go.work.sum")) {
			sommes = append(sommes, filepath.Join(wd, "go.work.sum"))
		}
		if commun.EstFichier(filepath.Join(base, "vendor", "modules.txt")) {
			continue
		}
		mods := map[verrous.ModVer]string{}
		for _, s := range sommes {
			t, err := commun.Texte(s)
			if err != nil {
				return 0, nil, err
			}
			_, o, err := verrous.GoSum(t)
			if err != nil {
				return 0, nil, err
			}
			for k, v := range o {
				mods[k] = v
			}
		}
		var cles []verrous.ModVer
		for k := range mods {
			cles = append(cles, k)
		}
		sort.Slice(cles, func(i, j int) bool {
			return cles[i].Mod < cles[j].Mod || cles[i].Mod == cles[j].Mod && cles[i].Ver < cles[j].Ver
		})
		erreurs := make([]error, len(cles))
		sem := make(chan struct{}, 8)
		var wg sync.WaitGroup
		for i, k := range cles {
			wg.Add(1)
			sem <- struct{}{}
			go func(i int, k verrous.ModVer) {
				defer func() { <-sem; wg.Done() }()
				u := "https://proxy.golang.org/" + verrous.Echappe(k.Mod) + "/@v/" + verrous.Echappe(k.Ver) + ".mod"
				b, err := f.Net.Get(u, "")
				if err != nil {
					erreurs[i] = err
					return
				}
				if empreinte.H1Mod(b) != mods[k] {
					erreurs[i] = commun.Refuser("go.mod de %s %s : empreinte fausse", k.Mod, k.Ver)
					return
				}
				if _, err := f.Ecrire(GO+"/"+verrous.Echappe(k.Mod)+"/@v/"+verrous.Echappe(k.Ver)+".mod", b, u, []string{"h1", "métadonnées du graphe"}, nil); err != nil {
					erreurs[i] = err
					return
				}
				mu.Lock()
				lus[k] = b
				mu.Unlock()
			}(i, k)
		}
		wg.Wait()
		for _, err := range erreurs {
			if err != nil {
				return 0, nil, err
			}
		}
		n += len(mods)
	}
	return n, lus, nil
}

// motif d'octets de l'oracle : \s et \b y sont ASCII, comme en RE2
var reIgnore = regexp.MustCompile(`(?m)^//(go:build|\s*\+build).*\bignore\b`)

// ResumeVendor : ce qu'a donné le contrôle de vendor/ d'un dossier.
type ResumeVendor struct {
	Modules, Compares, Identiques, Ecarts, Refuses int
}

type fichierArchive struct {
	sha    string
	ignore bool
}

// VendorGo suit vendor_go : vendor/ face aux archives que go.sum contrôle (règle de go mod vendor). Un écart refuse
// le module ; rien n'est écrit. Renvoie {dossier: résumé}.
func (f *Fermeture) VendorGo(src string, paquets []verrous.Paquet) (map[string]ResumeVendor, []string, error) {
	r := map[string]ResumeVendor{}
	var ordre []string
	for _, pk := range paquets {
		if pk.Type != "gomod" {
			continue
		}
		base, err := commun.Dans(src, pk.Chemin)
		if err != nil {
			return nil, nil, err
		}
		wd, wu, aw, err := verrous.GoWork(base, src)
		if err != nil {
			return nil, nil, err
		}
		racine := base
		if aw {
			racine = wd
		}
		vend := filepath.Join(racine, "vendor")
		cle := commun.RelatifPosix(commun.Resoudre(src), racine)
		if _, deja := r[cle]; deja || !commun.EstFichier(filepath.Join(vend, "modules.txt")) {
			continue
		}
		dossiers := []string{base}
		if aw {
			dossiers = nil
			for _, u := range wu {
				d, err := commun.Dans(wd, u)
				if err != nil {
					return nil, nil, err
				}
				dossiers = append(dossiers, d)
			}
		}
		var sommes []string
		for _, d := range dossiers {
			if commun.EstFichier(filepath.Join(d, "go.sum")) {
				sommes = append(sommes, filepath.Join(d, "go.sum"))
			}
		}
		if aw && commun.EstFichier(filepath.Join(wd, "go.work.sum")) {
			sommes = append(sommes, filepath.Join(wd, "go.work.sum"))
		}
		z := map[verrous.ModVer]string{}
		for _, s := range sommes {
			t, err := commun.Texte(s)
			if err != nil {
				return nil, nil, err
			}
			zz, _, err := verrous.GoSum(t)
			if err != nil {
				return nil, nil, err
			}
			for k, v := range zz {
				z[k] = v
			}
		}
		t, err := commun.Texte(filepath.Join(vend, "modules.txt"))
		if err != nil {
			return nil, nil, err
		}
		mods := paquetsVendor(t)
		type res struct {
			m   modVendor
			fs  map[string]fichierArchive
			err error
		}
		resultats := make([]res, len(mods))
		sem := make(chan struct{}, 8)
		var wg sync.WaitGroup
		for i, m := range mods {
			wg.Add(1)
			sem <- struct{}{}
			go func(i int, m modVendor) {
				defer func() { <-sem; wg.Done() }()
				fs, err := f.contenuModule(m, racine, src, z)
				resultats[i] = res{m: m, fs: fs, err: err}
			}(i, m)
		}
		wg.Wait()
		arc := map[string]res{}
		refuses := map[string]bool{}
		purl := map[string]string{}
		for _, x := range resultats {
			nom, ver := x.m.chemin, x.m.version
			if x.m.cible != "" && x.m.aCVer {
				nom, ver = x.m.cible, x.m.cversion
			}
			var v any
			if ver != "" {
				v = ver
			}
			en, _ := commun.NouvelleEntree("golang", nom, v, "fichier", commun.Opts{Hashes: commun.Empreintes{{Alg: "h1", Hex: "x"}}})
			purl[x.m.chemin] = commun.Purl(en)
			if x.err != nil {
				refuses[x.m.chemin] = true
				f.refuser(purl[x.m.chemin], "vendor/ : "+x.err.Error())
			} else {
				arc[x.m.chemin] = x
			}
		}
		var noms []string
		for n := range arc {
			noms = append(noms, n)
		}
		for n := range refuses {
			noms = append(noms, n)
		}
		sort.SliceStable(noms, func(i, j int) bool { return len(noms[i]) > len(noms[j]) })
		ecarts := map[string][]string{}
		ident := 0
		var fichiers []string
		_ = filepath.Walk(vend, func(p string, i os.FileInfo, err error) error {
			if err != nil || p == vend {
				return nil
			}
			if i.Mode().IsRegular() || i.Mode()&os.ModeSymlink != 0 {
				fichiers = append(fichiers, p)
			}
			return nil
		})
		commun.TrierChemins(fichiers)
		for _, p := range fichiers {
			c := commun.RelatifPosix(vend, p)
			if c == "modules.txt" {
				continue
			}
			m := ""
			for _, n := range noms {
				if strings.HasPrefix(c, n+"/") {
					m = n
					break
				}
			}
			if refuses[m] {
				continue
			}
			var x fichierArchive
			trouve := false
			if m != "" {
				x, trouve = arc[m].fs[c[len(m)+1:]]
			}
			li, _ := os.Lstat(p)
			if !trouve || li.Mode()&os.ModeSymlink != 0 {
				ecarts[m] = append(ecarts[m], "en trop : "+c)
				continue
			}
			b, err := os.ReadFile(p)
			if err == nil && empreinte.SHA256(b) == x.sha {
				ident++
			} else {
				ecarts[m] = append(ecarts[m], "changé : "+c)
			}
		}
		for _, m := range sortedKeys(arc) {
			a := arc[m]
			for _, p := range a.m.paquets {
				sous := strings.TrimLeft(strings.TrimPrefix(p, m), "/")
				for _, c := range sortedKeysF(a.fs) {
					d, n := "", c
					if i := strings.LastIndex(c, "/"); i >= 0 {
						d, n = c[:i], c[i+1:]
					}
					if d != sous || strings.HasSuffix(n, "_test.go") || n == "go.mod" || n == "go.sum" || a.fs[c].ignore {
						continue
					}
					if _, err := os.Stat(filepath.Join(vend, filepath.FromSlash(m), filepath.FromSlash(c))); err != nil {
						ecarts[m] = append(ecarts[m], "absent : "+m+"/"+c)
					}
				}
			}
		}
		total := 0
		var ms []string
		for m := range ecarts {
			ms = append(ms, m)
		}
		sort.Strings(ms)
		for _, m := range ms {
			l := ecarts[m]
			total += len(l)
			p, ok := purl[m]
			if !ok {
				p = "vendor/ de " + cle
			}
			f.refuser(p, fmt.Sprintf("vendor/ ne suit pas l'archive contrôlée par go.sum : %d écarts (%s)", len(l), strings.Join(premiers(l, 3), " ; ")))
		}
		r[cle] = ResumeVendor{Modules: len(mods), Compares: len(arc), Identiques: ident, Ecarts: total, Refuses: len(ecarts) + len(refuses)}
		ordre = append(ordre, cle)
	}
	return r, ordre, nil
}

func sortedKeys[V any](m map[string]V) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

func sortedKeysF(m map[string]fichierArchive) []string { return sortedKeys(m) }

type modVendor struct {
	chemin, version, cible, cversion string
	aCVer                            bool
	paquets                          []string
}

var reVendorTete = regexp.MustCompile(`^# ([^` + commun.BlancPy + `]+)(?: (v[^` + commun.BlancPy + `]+))?(?: => ([^` + commun.BlancPy + `]+)(?: (v[^` + commun.BlancPy + `]+))?)?$`)

// paquetsVendor suit paquets_vendor : modules de vendor/modules.txt avec leurs paquets (ceux qui en ont).
func paquetsVendor(t string) []modVendor {
	var r []modVendor
	for _, l := range strings.Split(t, "\n") {
		s := commun.RStripPy(l)
		if ix := reVendorTete.FindStringSubmatchIndex(s); ix != nil {
			g := func(i int) (string, bool) {
				if ix[2*i] < 0 {
					return "", false
				}
				return s[ix[2*i]:ix[2*i+1]], true
			}
			m := modVendor{}
			m.chemin, _ = g(1)
			m.version, _ = g(2)
			m.cible, _ = g(3)
			m.cversion, m.aCVer = g(4)
			r = append(r, m)
		} else if l != "" && !strings.HasPrefix(l, "#") && len(r) > 0 {
			r[len(r)-1].paquets = append(r[len(r)-1].paquets, commun.StripPy(l))
		}
	}
	var avec []modVendor
	for _, m := range r {
		if len(m.paquets) > 0 {
			avec = append(avec, m)
		}
	}
	return avec
}

// contenuModule : fichiers d'un module de vendor/ (remplacement local : dossier du dépôt ; sinon archive contrôlée
// par go.sum), avec leur sha256 et la contrainte « ignore » des .go.
func (f *Fermeture) contenuModule(m modVendor, racine, src string, z map[verrous.ModVer]string) (map[string]fichierArchive, error) {
	r := map[string]fichierArchive{}
	ajouter := func(c string, b []byte) {
		r[c] = fichierArchive{empreinte.SHA256(b), strings.HasSuffix(c, ".go") && reIgnore.Match(b)}
	}
	if m.cible != "" && !m.aCVer {
		d := commun.Resoudre(commun.Joindre(racine, m.cible))
		s := commun.Resoudre(src)
		if d != s && !strings.HasPrefix(d, s+"/") {
			return nil, commun.Refuser("vendor/ : remplacement local hors des sources %s", m.cible)
		}
		err := filepath.Walk(d, func(p string, i os.FileInfo, err error) error {
			if err != nil || !i.Mode().IsRegular() {
				return nil
			}
			b, err := os.ReadFile(p)
			if err == nil {
				ajouter(commun.RelatifPosix(d, p), b)
			}
			return nil
		})
		return r, err
	}
	nom, ver := m.chemin, m.version
	if m.cible != "" {
		nom, ver = m.cible, m.cversion
	}
	h, ok := z[verrous.ModVer{Mod: nom, Ver: ver}]
	if !ok {
		return nil, commun.Refuser("sans empreinte d'archive dans go.sum")
	}
	b, err := f.Net.Get("https://proxy.golang.org/"+verrous.Echappe(nom)+"/@v/"+verrous.Echappe(ver)+".zip", "")
	if err != nil {
		return nil, err
	}
	if calc, err := empreinte.H1Zip(b); err != nil || calc != h {
		return nil, commun.Refuser("archive : empreinte h1 fausse")
	}
	a, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return nil, commun.Refuser("File is not a zip file")
	}
	for _, x := range a.File {
		if strings.HasSuffix(x.Name, "/") {
			continue
		}
		rc, err := x.Open()
		if err != nil {
			return nil, err
		}
		c, err := io.ReadAll(rc)
		rc.Close()
		if err != nil {
			return nil, err
		}
		ajouter(strings.TrimPrefix(x.Name, nom+"@"+ver+"/"), c)
	}
	return r, nil
}

// SommesMaven suit sommes_maven : « sha256  chemin » par fichier Maven (summaryFile de Maven).
func SommesMaven(fs []*Fichier) string {
	var b strings.Builder
	for _, x := range fs {
		if strings.HasPrefix(x.Chemin, "maven/") {
			b.WriteString(x.SHA256 + "  " + strings.TrimPrefix(x.Chemin, "maven/") + "\n")
		}
	}
	return b.String()
}
