package fermeture

import (
	"os"
	"path/filepath"
	"sort"
	"time"

	"fermeture/internal/commun"
	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/licences"
	"fermeture/internal/pyrepr"
	"fermeture/internal/reseau"
	"fermeture/internal/sbom"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

// Options d'un passage.
type Options struct {
	Complement map[string]commun.Empreintes
	Roues      bool
	Reglage    Reglage
	Net        reseau.Telechargeur // nil : client réel limité aux hôtes revus
	Git        string              // "" : GitParDefaut()
	Date       time.Time           // date de création du SPDX
}

// Resultat d'un passage.
type Resultat struct {
	F      *Fermeture
	Faits  []commun.Entree
	Modele *sbom.Modele
}

// typesPortee : la portée « dev » de ces types est lue dans leur verrou (npm, yarn, pnpm, composer, poetry, Pipfile).
var typesPortee = map[string]bool{"npm": true, "yarn": true, "pnpm": true, "composer": true, "poetry": true, "pipfile": true}

// Fermer suit fermer de fermer.py : lecture, téléchargements contrôlés, crates cachées, sources conan, go.mod du graphe,
// vendor/ de Go, références git ; puis bom.json (CycloneDX 1.6), bom.spdx.json (SPDX 2.3), fermeture.json et les
// sommes de Maven.
func Fermer(src, sortie string, paquets []verrous.Paquet, o Options) (*Resultat, error) {
	src = commun.Resoudre(src)
	if es, err := os.ReadDir(sortie); err == nil && len(es) > 0 {
		return nil, commun.Refuser("sortie non vide")
	}
	if err := os.MkdirAll(sortie, 0o755); err != nil {
		return nil, err
	}
	if o.Net == nil {
		o.Net = reseau.Nouveau(o.Reglage.Hotes)
	}
	if o.Git == "" {
		o.Git = GitParDefaut()
	}
	if o.Date.IsZero() {
		o.Date = time.Now()
	}
	lu, err := Lire(src, paquets)
	if err != nil {
		return nil, err
	}
	es, err := fichiersPypi(lu.Entrees, o.Roues, o.Reglage.Roues, o.Net)
	if err != nil {
		return nil, err
	}
	es = gradleGroupes(es)
	f := Nouvelle(sortie, o.Complement, o.Roues, o.Reglage, o.Net, o.Git)
	f.modules = modulesGradle(es)
	f.collisions = collisionsNpm(es)
	faits := f.Lancer(es)
	for i := 0; i < 3; i++ {
		c, err := f.cratesCachees(faits)
		if err != nil {
			return nil, err
		}
		deja := map[string]bool{}
		for _, x := range faits {
			deja[commun.Purl(x)] = true
		}
		var cachees []commun.Entree
		for _, x := range c {
			if !deja[commun.Purl(x)] {
				cachees = append(cachees, x)
			}
		}
		if len(cachees) == 0 {
			break
		}
		faits = append(faits, f.Lancer(cachees)...)
	}
	if s := f.sourcesConan(faits); len(s) > 0 {
		faits = append(faits, f.Lancer(s)...)
	}
	nMods, modsLus, err := f.ModsGo(src, paquets)
	if err != nil {
		return nil, err
	}
	vend, ordreVend, err := f.VendorGo(src, paquets)
	if err != nil {
		return nil, err
	}
	refs, err := References(src, faits)
	if err != nil {
		return nil, err
	}
	os.RemoveAll(filepath.Join(sortie, "tmp-git"))

	// SBOM complet : les refus de Lancer avec leur entrée, les autres (vendor/) par PURL, les manques connus
	restants := map[[2]string]int{}
	for _, x := range f.Refusees {
		restants[[2]string{commun.Purl(x.Entree), x.Raison}]++
	}
	var autres []sbom.Refus
	for _, x := range f.Refus {
		k := [2]string{x.Purl, x.Raison}
		if restants[k] > 0 {
			restants[k]--
		} else {
			autres = append(autres, sbom.Refus{Purl: x.Purl, Raison: x.Raison})
		}
	}
	var notes []string
	for rel := range f.GitNotes {
		notes = append(notes, rel)
	}
	sort.Strings(notes)
	var manques []string
	for _, rel := range notes {
		manques = append(manques, rel+" : "+f.GitNotes[rel])
	}
	manques = append(manques, f.Manques...)
	refusees := append([]Refusee(nil), f.Refusees...)
	sort.SliceStable(refusees, func(i, j int) bool {
		pi, pj := commun.Purl(refusees[i].Entree), commun.Purl(refusees[j].Entree)
		if pi != pj {
			return pi < pj
		}
		return refusees[i].Raison < refusees[j].Raison
	})
	var rs []sbom.Refus
	for i := range refusees {
		e := refusees[i].Entree
		rs = append(rs, sbom.Refus{Entree: &e, Purl: commun.Purl(e), Raison: refusees[i].Raison})
	}
	lic := map[string][]string{}
	for _, x := range f.Fichiers {
		b, err := os.ReadFile(filepath.Join(sortie, "deps", filepath.FromSlash(x.Chemin)))
		if err == nil {
			if l := licences.Declarees(x.Chemin, b); len(l) > 0 {
				lic[x.SHA256] = l
			}
		}
	}
	aretes := append(append([]verrous.Arete(nil), lu.Aretes...), aretesGo(faits, modsLus)...)
	m, err := sbom.Construire(sbom.Donnees{Nom: filepath.Base(src), Faits: faits, Refusees: rs, Autres: autres, Manques: manques,
		Aretes: aretes, Tetes: lu.Tetes, Licences: lic})
	if err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(sortie, "bom.json"), m.CycloneDX(), 0o644); err != nil {
		return nil, err
	}
	if err := os.WriteFile(filepath.Join(sortie, "bom.spdx.json"), m.SPDX(o.Date), 0o644); err != nil {
		return nil, err
	}
	fj := f.journal(nMods, refs, vend, ordreVend)
	if err := os.WriteFile(filepath.Join(sortie, "fermeture.json"), append(jsonstrict.Ecrire(fj, jsonstrict.Options{Retrait: 1}), '\n'), 0o644); err != nil {
		return nil, err
	}
	if s := SommesMaven(f.fichiersTries()); s != "" {
		if err := os.MkdirAll(filepath.Join(sortie, "maven-sommes"), 0o755); err != nil {
			return nil, err
		}
		if err := os.WriteFile(filepath.Join(sortie, "maven-sommes", "checksums.sha256"), []byte(s), 0o644); err != nil {
			return nil, err
		}
	}
	return &Resultat{F: f, Faits: faits, Modele: m}, nil
}

// journal écrit fermeture.json : fichiers (adresse, taille, sha256, preuve), refus, go.mod, puis références git,
// notes git, vendor/ et réglage quand ils ne sont pas vides.
func (f *Fermeture) journal(nMods int, refs *valeur.Objet, vend map[string]ResumeVendor, ordreVend []string) *valeur.Objet {
	var fs []any
	for _, x := range f.fichiersTries() {
		fs = append(fs, objet("chemin", x.Chemin, "url", x.URL, "taille", x.Taille, "sha256", x.SHA256,
			"preuve", chaines(x.Preuve), "purls", chaines(x.Purls)))
	}
	if fs == nil {
		fs = []any{}
	}
	refus := append([]RefusPurl(nil), f.Refus...)
	cle := func(r RefusPurl) string {
		return "{'purl': " + pyrepr.Chaine(r.Purl) + ", 'raison': " + pyrepr.Chaine(r.Raison) + "}"
	}
	sort.SliceStable(refus, func(i, j int) bool { return cle(refus[i]) < cle(refus[j]) })
	var rs []any
	for _, r := range refus {
		rs = append(rs, objet("purl", r.Purl, "raison", r.Raison))
	}
	if rs == nil {
		rs = []any{}
	}
	o := objet("fichiers", fs, "refus", rs, "go.mod", nMods)
	if refs.Len() > 0 {
		o.Ajouter("references", refs)
	}
	if len(f.GitNotes) > 0 {
		g := valeur.NouvelObjet()
		var ks []string
		for k := range f.GitNotes {
			ks = append(ks, k)
		}
		sort.Strings(ks)
		for _, k := range ks {
			g.Ajouter(k, f.GitNotes[k])
		}
		o.Ajouter("git", g)
	}
	if len(vend) > 0 {
		v := valeur.NouvelObjet()
		for _, k := range ordreVend {
			r := vend[k]
			v.Ajouter(k, objet("modules", r.Modules, "comparés", r.Compares, "identiques", r.Identiques, "écarts", r.Ecarts, "refusés", r.Refuses))
		}
		o.Ajouter("vendor", v)
	}
	if rj := f.Reglage.JSON(); rj.Len() > 0 {
		o.Ajouter("reglage", rj)
	}
	return o
}

func objet(paires ...any) *valeur.Objet {
	o := valeur.NouvelObjet()
	for i := 0; i+1 < len(paires); i += 2 {
		o.Ajouter(paires[i].(string), paires[i+1])
	}
	return o
}

// aretesGo : arêtes des modules Go depuis leurs go.mod contrôlés (h1 de go.sum). La cible est la version du module
// dans la fermeture, quand elle y est seule ; sinon aucune arête (rien n'est deviné de la sélection de Go).
func aretesGo(faits []commun.Entree, mods map[verrous.ModVer][]byte) []verrous.Arete {
	versions := map[string][]string{}
	for _, e := range faits {
		if e.Type == "golang" && e.Source == "registre" && e.Version != nil {
			versions[e.Nom] = append(versions[e.Nom], *e.Version)
		}
	}
	choisie := func(m string) (string, bool) {
		v := commun.Ensemble(versions[m])
		if len(v) == 1 {
			return v[0], true
		}
		return "", false
	}
	var r []verrous.Arete
	for k, b := range mods {
		if v, ok := choisie(k.Mod); !ok || v != k.Ver {
			continue
		}
		de := verrous.Noeud{Type: "golang", Nom: k.Mod, Version: k.Ver}
		for _, q := range verrous.RequisGoMod(string(b)) {
			if v, ok := choisie(q.Mod); ok {
				r = append(r, verrous.Arete{De: de, Vers: verrous.Noeud{Type: "golang", Nom: q.Mod, Version: v}, Portee: verrous.Inconnue})
			}
		}
	}
	sort.Slice(r, func(i, j int) bool {
		a, b := r[i], r[j]
		return a.De.Nom+a.De.Version+a.Vers.Nom < b.De.Nom+b.De.Version+b.Vers.Nom
	})
	return r
}
