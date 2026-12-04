package fermeture

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"crypto/md5"
	"encoding/hex"
	"fmt"
	"io"
	"path"
	"regexp"
	"sort"
	"strings"

	"fermeture/internal/commun"
	"fermeture/internal/empreinte"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// Une méthode par source : renvoie l'entrée complétée (sha256 du fichier écrit, nom réel…), ou un refus.

func (f *Fermeture) ecrireEntree(e commun.Entree, rel string, b []byte, url string, preuve []string) (commun.Entree, error) {
	s, err := f.Ecrire(rel, b, url, preuve, []string{commun.Purl(e)})
	if err != nil {
		return commun.Entree{}, err
	}
	e.SHA256 = &s
	return e, nil
}

func (f *Fermeture) telechargerVerifier(e commun.Entree, url string) ([]byte, []string, error) {
	b, err := f.Net.Get(url, "")
	if err != nil {
		return nil, nil, err
	}
	ok, err := empreinte.Verifier(b, e.Hashes)
	return b, ok, err
}

func version(e commun.Entree) string {
	if e.Version == nil {
		return "None"
	}
	return *e.Version
}

func (f *Fermeture) npm(e commun.Entree) (commun.Entree, error) {
	base := e.Nom[strings.LastIndex(e.Nom, "/")+1:]
	url := commun.Val(e.URL)
	if url == "" {
		url = "https://registry.npmjs.org/" + e.Nom + "/-/" + base + "-" + version(e) + ".tgz"
	}
	plat := NpmPlat(e)
	if r, ok := f.collisions[plat]; plat != "" && ok {
		return commun.Entree{}, commun.Refuser("%s", r)
	}
	b, ok, err := f.telechargerVerifier(e, url)
	if err != nil {
		return commun.Entree{}, err
	}
	nf := nomURL(url)
	var rel string
	switch {
	case plat != "":
		if _, err := Sur("npm/" + e.Nom + "/-/" + nf); err != nil {
			return commun.Entree{}, err
		}
		rel = plat
	case e.Source == "registre":
		rel = "npm/" + e.Nom + "/-/" + nf
	default:
		rel = "npm-url/" + empreinte.SHA256([]byte(url))[:16] + "/" + nf
		n, v, err := commun.NomNpm(b)
		if err != nil {
			return commun.Entree{}, commun.Refuser("archive npm illisible : %v", err)
		}
		if n != nil && *n != "" {
			e.Nom = *n
		}
		if v != nil && *v != "" {
			e.Version = v
		}
	}
	return f.ecrireEntree(e, rel, b, url, ok)
}

// yarn : le verrou de yarn 2+ donne l'empreinte du zip que fabrique yarn. Le .tgz est contrôlé ici par l'empreinte
// que publie le registre (confiance au relevé), et à la construction par yarn (preuve « différée »).
func (f *Fermeture) yarn(e commun.Entree) (commun.Entree, error) {
	if e.Source != "registre" || e.URL != nil && *e.URL != "" {
		return commun.Entree{}, commun.Refuser("yarn 2+ : archive par URL, l'empreinte du verrou est celle du zip de yarn")
	}
	m, err := f.Net.Get("https://registry.npmjs.org/"+e.Nom+"/"+version(e), "")
	if err != nil {
		return commun.Entree{}, err
	}
	v, err := commun.LireJSON(string(m))
	if err != nil {
		return commun.Entree{}, err
	}
	d, _ := v.(*valeur.Objet)
	dist, _ := d.Get("dist").(*valeur.Objet)
	integ, ok := dist.Get("integrity").(string)
	if !ok {
		return commun.Entree{}, commun.Refuser("registre : integrity absente pour %s %s", e.Nom, version(e))
	}
	h, err := commun.SRI(integ)
	if err != nil {
		return commun.Entree{}, err
	}
	base := e.Nom[strings.LastIndex(e.Nom, "/")+1:]
	url := "https://registry.npmjs.org/" + e.Nom + "/-/" + base + "-" + version(e) + ".tgz"
	b, err := f.Net.Get(url, "")
	if err != nil {
		return commun.Entree{}, err
	}
	okv, err := empreinte.Verifier(b, h)
	if err != nil {
		return commun.Entree{}, err
	}
	purl := commun.Purl(e)
	e.Hashes = nil
	s, err := f.Ecrire("npm/"+e.Nom+"/-/"+base+"-"+version(e)+".tgz", b, url, append(okv, "registre", "différée : checksum de yarn.lock"), []string{purl})
	if err != nil {
		return commun.Entree{}, err
	}
	e.SHA256 = &s
	return e, nil
}

func (f *Fermeture) pypi(e commun.Entree) (commun.Entree, error) {
	u := commun.Val(e.URL)
	if e.Source == "url" || strings.HasPrefix(u, "https://files.pythonhosted.org/") {
		b, ok, err := f.telechargerVerifier(e, u)
		if err != nil {
			return commun.Entree{}, err
		}
		return f.ecrireEntree(e, "pip/"+nomURL(u), b, u, ok)
	}
	return commun.Entree{}, commun.Refuser("pypi : sans adresse")
}

func (f *Fermeture) cargo(e commun.Entree) (commun.Entree, error) {
	u := commun.Val(e.URL)
	b, ok, err := f.telechargerVerifier(e, u)
	if err != nil {
		return commun.Entree{}, err
	}
	return f.ecrireEntree(e, "cargo/"+e.Nom+"-"+version(e)+".crate", b, u, ok)
}

func (f *Fermeture) golang(e commun.Entree) (commun.Entree, error) {
	u := commun.Val(e.URL)
	b, ok, err := f.telechargerVerifier(e, u)
	if err != nil {
		return commun.Entree{}, err
	}
	return f.ecrireEntree(e, GO+"/"+verrous.Echappe(e.Nom)+"/@v/"+verrous.Echappe(version(e))+".zip", b, u, ok)
}

func (f *Fermeture) gem(e commun.Entree) (commun.Entree, error) {
	u := strings.ReplaceAll(commun.Val(e.URL), "http://rubygems.org/", "https://rubygems.org/")
	b, ok, err := f.telechargerVerifier(e, u)
	if err != nil {
		return commun.Entree{}, err
	}
	return f.ecrireEntree(e, "gem/"+commun.NomFinal(u), b, u, ok)
}

func (f *Fermeture) maven(e commun.Entree) (commun.Entree, error) {
	u := commun.Val(e.URL)
	if !strings.Contains(u, "://") {
		return f.gradle(e)
	}
	b, ok, err := f.telechargerVerifier(e, u)
	if err != nil {
		return commun.Entree{}, err
	}
	g, a, _ := strings.Cut(e.Nom, "/")
	rel := "maven/" + strings.ReplaceAll(g, ".", "/") + "/" + a + "/" + version(e) + "/" + commun.NomFinal(commun.Decouper(u).Path)
	return f.ecrireEntree(e, rel, b, u, ok)
}

// gradle : verification-metadata.xml donne le nom du fichier, pas le dépôt : seuls les dépôts Maven du réglage relu
// sont essayés, dans l'ordre.
func (f *Fermeture) gradle(e commun.Entree) (commun.Entree, error) {
	depots := f.Reglage.DepotsMaven
	if len(depots) == 0 {
		return commun.Entree{}, commun.Refuser("Gradle : le verrou ne dit pas le dépôt, et le réglage relu n'en donne aucun")
	}
	if e.Valeurs == nil {
		return commun.Entree{}, commun.Refuser("Gradle : entrée sans empreinte")
	}
	g, a, _ := strings.Cut(e.Nom, "/")
	dossier := strings.ReplaceAll(g, ".", "/") + "/" + a + "/" + version(e)
	rel, err := Sur("maven/" + dossier + "/" + commun.Val(e.URL))
	if err != nil {
		return commun.Entree{}, err
	}
	var echecs []*commun.Refus
	for _, d := range depots {
		u := d + "/" + dossier + "/" + commun.Val(e.URL)
		b, err := f.Net.Get(u, "")
		if err != nil {
			r, _ := err.(*commun.Refus)
			if r == nil {
				r = commun.Refuser("%v", err)
			}
			echecs = append(echecs, r)
			continue
		}
		ok, err := empreinte.VerifierParmi(b, e.Valeurs)
		if err != nil {
			return commun.Entree{}, err
		}
		return f.ecrireGradle(e, rel, b, u, ok, nil, "")
	}
	pas404 := false
	for _, x := range echecs {
		if x.Code != 404 {
			pas404 = true
		}
	}
	if pas404 {
		vu := map[string]int{}
		for _, x := range echecs {
			if x.Code != 0 {
				vu[fmt.Sprint(x.Code)]++
			} else {
				vu[x.Raison]++
			}
		}
		var ks []string
		for k := range vu {
			ks = append(ks, k)
		}
		sort.Strings(ks)
		var parts []string
		for _, k := range ks {
			parts = append(parts, fmt.Sprintf("%s : %d", k, vu[k]))
		}
		m := fmt.Sprintf("Gradle : %s non servi par les %d dépôts du réglage (%s)", commun.Val(e.URL), len(depots), strings.Join(parts, " ; "))
		return commun.Entree{}, commun.Refuser("%s", tronque(m, 400))
	}
	if m, ok := f.modules[cleModule{e.Nom, commun.Val(e.Version)}]; ok && commun.Val(m.URL) != commun.Val(e.URL) {
		return f.gradleModule(e, m, depots, dossier)
	}
	return commun.Entree{}, commun.Refuser("Gradle : %s absent des %d dépôts du réglage", commun.Val(e.URL), len(depots))
}

func tronque(s string, n int) string {
	r := []rune(s)
	if len(r) > n {
		return string(r[:n])
	}
	return s
}

func (f *Fermeture) ecrireGradle(e commun.Entree, rel string, b []byte, u string, ok map[string]string, enPlus []string, note string) (commun.Entree, error) {
	purl := commun.Purl(e)
	var algs []string
	for a := range ok {
		algs = append(algs, a)
	}
	sort.Strings(algs)
	var hs commun.Empreintes
	for _, a := range algs {
		hs = append(hs, commun.Empreinte{Alg: a, Hex: ok[a]})
	}
	e.Valeurs = nil
	e.URL, e.Hashes = &u, hs
	if note != "" {
		e.Note = &note
	}
	s, err := f.Ecrire(rel, b, u, append(algs, enPlus...), []string{purl})
	if err != nil {
		return commun.Entree{}, err
	}
	e.SHA256 = &s
	return e, nil
}

// gradleModule : le verrou nomme parfois un fichier comme le fait le module Gradle de son composant ; l'adresse est
// alors dans files[] de ce .module, lu seulement après vérification de son empreinte (correction 14 de l'oracle).
func (f *Fermeture) gradleModule(e, m commun.Entree, depots []string, dossier string) (commun.Entree, error) {
	for _, d := range depots {
		bm, err := f.Net.Get(d+"/"+dossier+"/"+commun.Val(m.URL), "")
		if err != nil {
			continue
		}
		if _, err := empreinte.VerifierParmi(bm, m.Valeurs); err != nil {
			return commun.Entree{}, err
		}
		cible, err := adresseModule(bm, commun.Val(e.URL))
		if err != nil {
			return commun.Entree{}, err
		}
		chemin := path.Clean(dossier + "/" + cible)
		rel, err := Sur("maven/" + chemin)
		if err != nil {
			return commun.Entree{}, err
		}
		u := d + "/" + chemin
		b, err := f.Net.Get(u, "")
		if err != nil {
			return commun.Entree{}, err
		}
		ok, err := empreinte.VerifierParmi(b, e.Valeurs)
		if err != nil {
			return commun.Entree{}, err
		}
		note := fmt.Sprintf("adresse lue dans %s vérifié : %s -> %s", commun.Val(m.URL), commun.Val(e.URL), cible)
		return f.ecrireGradle(e, rel, b, u, ok, []string{"adresse du .module"}, note)
	}
	return commun.Entree{}, commun.Refuser("Gradle : %s absent des %d dépôts du réglage, et %s aussi", commun.Val(e.URL), len(depots), commun.Val(m.URL))
}

func (f *Fermeture) nuget(e commun.Entree) (commun.Entree, error) {
	i, v := strings.ToLower(e.Nom), strings.ToLower(version(e))
	url := "https://api.nuget.org/v3-flatcontainer/" + i + "/" + v + "/" + i + "." + v + ".nupkg"
	b, err := f.Net.Get(url, "")
	if err != nil {
		return commun.Entree{}, err
	}
	rel, err := Sur("nuget/" + i + "/" + v + "/" + i + "." + v + ".nupkg")
	if err != nil {
		return commun.Entree{}, err
	}
	if commun.Val(e.Forme) == commun.NugetSansSignature {
		sans, err := empreinte.NugetSansSignature(b)
		if err != nil {
			return commun.Entree{}, err
		}
		ok, err := empreinte.Verifier(sans, e.Hashes)
		if err != nil {
			return commun.Entree{}, err
		}
		purl := commun.Purl(e)
		e.Hashes = nil
		e.Note = commun.S("contentHash du verrou vérifié (sha512 du paquet sans sa signature de dépôt)")
		s, err := f.Ecrire(rel, b, url, append(ok, "sans signature de dépôt"), []string{purl})
		if err != nil {
			return commun.Entree{}, err
		}
		e.SHA256 = &s
		return e, nil
	}
	ok, err := empreinte.Verifier(b, e.Hashes)
	if err != nil {
		return commun.Entree{}, err
	}
	return f.ecrireEntree(e, rel, b, url, ok)
}

// composer : distribution par adresse (zip ou tar), avec un complément relu (le verrou n'a au mieux qu'un sha1).
func (f *Fermeture) composer(e commun.Entree) (commun.Entree, error) {
	u := commun.Val(e.URL)
	b, ok, err := f.telechargerVerifier(e, u)
	if err != nil {
		return commun.Entree{}, err
	}
	n := nomURL(u)
	if n == "" {
		n = "dist"
	}
	return f.ecrireEntree(e, "composer/"+e.Nom+"/"+version(e)+"/"+n, b, u, ok)
}

func (f *Fermeture) generic(e commun.Entree) (commun.Entree, error) {
	u := commun.Val(e.URL)
	b, ok, err := f.telechargerVerifier(e, u)
	if err != nil {
		return commun.Entree{}, err
	}
	n := nomURL(u)
	var rel string
	switch {
	case commun.A(e.Props, "conan"):
		if n == "" {
			n = "archive"
		}
		rel = "conan-sources/" + e.Nom + "/" + version(e) + "/" + n
	case commun.A(e.Props, "cmake"):
		if n == "" {
			n = "archive"
		}
		rel = "cmake/" + e.Nom + "/" + n
	case commun.A(e.Props, "meson"):
		rel = "meson/" + e.Nom
	default:
		rel = "fichiers/" + e.Nom
	}
	return f.ecrireEntree(e, rel, b, u, ok)
}

// rpm : lecteur neuf, sans oracle. Arborescence de Hermeto : rpm/<arch>/<dépôt>/<fichier>.
func (f *Fermeture) rpm(e commun.Entree) (commun.Entree, error) {
	u := commun.Val(e.URL)
	b, ok, err := f.telechargerVerifier(e, u)
	if err != nil {
		return commun.Entree{}, err
	}
	arch, _ := e.Qualif.Get("arch")
	depot, _ := e.Qualif.Get("repository_id")
	if depot == "" {
		depot = "sans-depot"
	}
	return f.ecrireEntree(e, "rpm/"+arch+"/"+depot+"/"+nomURL(u), b, u, ok)
}

// --- conan : recettes de ConanCenter et sources de conandata.yml ---

const conanCenter = "https://center2.conan.io/v2/conans"

var conanFichiers = []string{"conanmanifest.txt", "conanfile.py", "conan_export.tgz", "conan_sources.tgz"}

// membresTgz suit membres_tgz : {nom: md5} des fichiers ordinaires d'un .tgz de recette.
func membresTgz(b []byte) (map[string]string, error) {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return nil, commun.Refuser("conan : archive illisible : %v", err)
	}
	t := tar.NewReader(z)
	r := map[string]string{}
	for {
		h, err := t.Next()
		if err == io.EOF {
			return r, nil
		}
		if err != nil {
			return nil, commun.Refuser("conan : archive illisible : %v", err)
		}
		if h.Typeflag == tar.TypeDir {
			continue
		}
		nom := strings.TrimRight(h.Name, "/")
		if h.Typeflag != tar.TypeReg {
			return nil, commun.Refuser("conan : membre non ordinaire %s", commun.ReprChaine(tronque(nom, 80)))
		}
		if _, ok := r[nom]; ok {
			return nil, commun.Refuser("conan : membre en double %s", commun.ReprChaine(tronque(nom, 80)))
		}
		c, err := io.ReadAll(t)
		if err != nil {
			return nil, commun.Refuser("conan : archive illisible : %v", err)
		}
		s := md5.Sum(c)
		r[nom] = hex.EncodeToString(s[:])
	}
}

type fichierRecette struct {
	url string
	b   []byte
}

var (
	reChiffres  = regexp.MustCompile(`^[0-9]+$`)
	reManifeste = regexp.MustCompile(`^([^` + commun.BlancPy + `]+): ([0-9a-f]{32})$`)
)

// recetteConan suit recette_conan : recette à la révision du verrou, contrôlée en entier (révision = md5 du
// manifeste sans sa première ligne ; chaque fichier et membre au md5 du manifeste ; rien en plus ni en moins).
func (f *Fermeture) recetteConan(e commun.Entree) (map[string]fichierRecette, error) {
	if _, ok := e.Qualif.Get("user"); ok {
		return nil, commun.Refuser("conan : user/channel, recette hors de ConanCenter")
	}
	if _, ok := e.Qualif.Get("channel"); ok {
		return nil, commun.Refuser("conan : user/channel, recette hors de ConanCenter")
	}
	rrev, ok := e.Qualif.Get("rrev")
	if !ok {
		return nil, commun.Refuser("conan : entrée sans révision de recette")
	}
	base := conanCenter + "/" + commun.Quote(e.Nom, "") + "/" + commun.Quote(version(e), "") + "/_/_/revisions/" + rrev + "/files"
	lb, err := f.Net.Get(base, "")
	if err != nil {
		return nil, err
	}
	v, err := commun.LireJSON(strings.ToValidUTF8(string(lb), "�"))
	if err != nil {
		return nil, err
	}
	d, _ := v.(*valeur.Objet)
	fs, ok := d.Get("files").(*valeur.Objet)
	if d == nil || !ok {
		return nil, commun.Refuser("conan : liste des fichiers illisible")
	}
	var noms []string
	for _, n := range fs.Cles() {
		if !strings.HasPrefix(n, "metadata/") {
			noms = append(noms, n)
		}
	}
	sort.Strings(noms)
	for _, n := range noms {
		if !commun.A(conanFichiers, n) {
			return nil, commun.Refuser("conan : fichiers de recette non prévus %s", commun.ReprListe(premiers(noms, 6)))
		}
	}
	for _, n := range conanFichiers[:3] {
		if !commun.A(noms, n) {
			return nil, commun.Refuser("conan : fichiers de recette non prévus %s", commun.ReprListe(premiers(noms, 6)))
		}
	}
	bs := map[string]fichierRecette{}
	for _, n := range noms {
		b, err := f.Net.Get(base+"/"+n, "")
		if err != nil {
			return nil, err
		}
		bs[n] = fichierRecette{base + "/" + n, b}
	}
	man := bs["conanmanifest.txt"].b
	tete, corps, sep := bytes.Cut(man, []byte("\n"))
	if !sep || !reChiffres.Match(tete) || hexMD5(corps) != rrev {
		return nil, commun.Refuser("conan : la révision n'est pas le md5 du manifeste")
	}
	attendu := map[string]string{}
	var lignes []string
	if bytes.HasSuffix(corps, []byte("\n")) {
		lignes = strings.Split(strings.ToValidUTF8(string(corps), "�"), "\n")
		lignes = lignes[:len(lignes)-1]
	} else {
		lignes = []string{"\x00"}
	}
	for _, l := range lignes {
		m := reManifeste.FindStringSubmatch(l)
		if m == nil {
			return nil, commun.Refuser("conan : manifeste illisible")
		}
		if _, ok := attendu[m[1]]; ok {
			return nil, commun.Refuser("conan : manifeste illisible")
		}
		attendu[m[1]] = m[2]
	}
	vus := map[string]string{"conanfile.py": hexMD5(bs["conanfile.py"].b)}
	for _, x := range [][2]string{{"conan_export.tgz", ""}, {"conan_sources.tgz", "export_source/"}} {
		fr, ok := bs[x[0]]
		if !ok {
			continue
		}
		ms, err := membresTgz(fr.b)
		if err != nil {
			return nil, err
		}
		var cles []string
		for k := range ms {
			cles = append(cles, k)
		}
		sort.Strings(cles)
		for _, n := range cles {
			if _, ok := vus[x[1]+n]; ok {
				return nil, commun.Refuser("conan : %s en double", x[1]+n)
			}
			vus[x[1]+n] = ms[n]
		}
	}
	var diff []string
	for k := range union(vus, attendu) {
		if vus[k] != attendu[k] {
			diff = append(diff, k)
		}
	}
	if len(diff) > 0 {
		sort.Strings(diff)
		return nil, commun.Refuser("conan : fichiers et manifeste en désaccord (%d : %s)", len(diff), commun.ReprListe(premiers(diff, 3)))
	}
	return bs, nil
}

func hexMD5(b []byte) string {
	s := md5.Sum(b)
	return hex.EncodeToString(s[:])
}

func premiers(l []string, n int) []string {
	if len(l) > n {
		return l[:n]
	}
	return l
}

func union(a, b map[string]string) map[string]bool {
	r := map[string]bool{}
	for k := range a {
		r[k] = true
	}
	for k := range b {
		r[k] = true
	}
	return r
}

// conan : recette contrôlée en entier, puis un sha256 relu (complément, clé = adresse) exigé pour chaque fichier,
// avant la première écriture. Un composant par fichier.
func (f *Fermeture) conan(e commun.Entree) ([]commun.Entree, error) {
	bs, err := f.recetteConan(e)
	if err != nil {
		return nil, err
	}
	var noms []string
	for n := range bs {
		noms = append(noms, n)
	}
	sort.Strings(noms)
	sans := 0
	for _, n := range noms {
		if _, ok := f.Complement[bs[n].url]; !ok {
			sans++
		}
	}
	if sans > 0 {
		return nil, commun.Refuser("conan : sha256 relu absent du complément pour %d fichiers de la recette", sans)
	}
	oks := map[string][]string{}
	for _, n := range noms {
		ok, err := empreinte.Verifier(bs[n].b, f.Complement[bs[n].url])
		if err != nil {
			return nil, err
		}
		oks[n] = ok
	}
	rrev, _ := e.Qualif.Get("rrev")
	var r []commun.Entree
	for _, n := range noms {
		fait := e
		u := bs[n].url
		fait.URL, fait.Hashes, fait.Motif = &u, f.Complement[u], nil
		s, err := f.Ecrire("conan/"+e.Nom+"/"+version(e)+"/"+rrev+"/"+n, bs[n].b, u, append(oks[n], "révision et manifeste (md5)"), []string{commun.Purl(fait)})
		if err != nil {
			return nil, err
		}
		fait.SHA256 = &s
		r = append(r, fait)
	}
	return r, nil
}
