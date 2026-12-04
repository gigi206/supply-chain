package sbom

import (
	"crypto/sha256"
	"encoding/hex"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"

	"fermeture/internal/commun"
	"fermeture/internal/format/jsonstrict"
	"fermeture/internal/valeur"
	"fermeture/internal/verrous"
)

func proprietes(l [][2]string) []any {
	r := make([]any, len(l))
	for i, p := range l {
		r[i] = valeur.De("name", p[0], "value", p[1])
	}
	return r
}

// reExpression : forme d'une expression de licence SPDX (identifiants, AND, OR, WITH, parenthèses). La liste des
// licences SPDX n'est pas embarquée : un identifiant inconnu de la liste passe la forme.
var reExpression = regexp.MustCompile(`^\(*[A-Za-z0-9.+\-]+\)*(?: +(?:AND|OR|WITH|and|or) +\(*[A-Za-z0-9.+\-]+\)*)*$`)

// EstExpression dit si une licence déclarée a la forme d'une expression SPDX.
func EstExpression(s string) bool {
	return reExpression.MatchString(s) && strings.Count(s, "(") == strings.Count(s, ")")
}

// licencesCDX suit licenseChoice de CycloneDX 1.6 : une expression SPDX est seule dans la liste ; plusieurs licences
// déclarées (dont le sens, ET ou OU, n'est pas établi) sont écrites par leur nom, sans les combiner.
func licencesCDX(l []string) []any {
	if len(l) == 1 && EstExpression(l[0]) {
		return []any{valeur.De("expression", l[0])}
	}
	r := make([]any, len(l))
	for i, x := range l {
		r[i] = valeur.De("license", valeur.De("name", x))
	}
	return r
}

// licenceSPDX : licenseDeclared et licenseComments. Une seule licence en forme d'expression est déclarée telle quelle ;
// sinon NOASSERTION, les licences lues étant dites en commentaire (rien n'est combiné ni deviné).
func licenceSPDX(l []string) (string, string) {
	switch {
	case len(l) == 0:
		return "NOASSERTION", ""
	case len(l) == 1 && EstExpression(l[0]):
		return l[0], ""
	case len(l) == 1:
		return "NOASSERTION", "licence déclarée hors de la forme SPDX : " + l[0]
	}
	return "NOASSERTION", "licences déclarées, sens de la liste non établi : " + strings.Join(l, " ; ")
}

// CycloneDX écrit le SBOM en CycloneDX 1.6, octet pour octet comme l'oracle pour ce qu'il écrit, plus la portée et
// les licences des composants, et les arêtes (dependencies).
func (m *Modele) CycloneDX() []byte {
	var comps []any
	for _, c := range m.Composants {
		o := valeur.De("type", "library", "bom-ref", c.Ref, "name", c.Nom, "purl", c.Purl)
		if len(c.Hashes) > 0 {
			var hs []any
			for _, h := range c.Hashes {
				hs = append(hs, valeur.De("alg", h[0], "content", h[1]))
			}
			o.Ajouter("hashes", hs)
		}
		if c.Version != "" {
			o.Ajouter("version", c.Version)
		}
		if len(c.Props) > 0 {
			o.Ajouter("properties", proprietes(c.Props))
		}
		if c.Portee != "" {
			o.Ajouter("scope", c.Portee)
		}
		if len(c.Licences) > 0 {
			o.Ajouter("licenses", licencesCDX(c.Licences))
		}
		comps = append(comps, o)
	}
	if comps == nil {
		comps = []any{}
	}
	meta := valeur.De("component", valeur.De("type", "application", "name", m.Nom, "bom-ref", "racine"),
		"tools", valeur.De("components", []any{valeur.De("type", "application", "name", "fermeture")}),
		"properties", proprietes(m.Tete))
	b := valeur.De("bomFormat", "CycloneDX", "specVersion", "1.6", "version", 1, "metadata", meta, "components", comps)
	if len(m.Liens) > 0 {
		dep := map[string][]string{}
		for _, l := range m.Liens {
			de := l.De
			if de == "" {
				de = "racine"
			}
			if !commun.A(dep[de], l.Vers) {
				dep[de] = append(dep[de], l.Vers)
			}
		}
		var refs []string
		for k := range dep {
			refs = append(refs, k)
		}
		sort.Strings(refs)
		var ds []any
		for _, k := range refs {
			vs := dep[k]
			sort.Strings(vs)
			ds = append(ds, valeur.De("ref", k, "dependsOn", valeur.Liste(vs)))
		}
		b.Ajouter("dependencies", ds)
	}
	return append(jsonstrict.Ecrire(b, jsonstrict.Options{Retrait: 1}), '\n')
}

// spdxAlg : algorithmes de checksum de SPDX 2.3.
var spdxAlg = map[string]string{"MD5": "MD5", "SHA-1": "SHA1", "SHA-256": "SHA256", "SHA-384": "SHA384", "SHA-512": "SHA512",
	"SHA3-256": "SHA3-256", "SHA3-384": "SHA3-384", "SHA3-512": "SHA3-512"}

// relationSPDX : type de relation SPDX 2.3 et sens (vrai : « Vers TYPE De », comme DEV_DEPENDENCY_OF).
var relationSPDX = map[string]struct {
	genre   string
	inverse bool
}{
	verrous.Execution: {"RUNTIME_DEPENDENCY_OF", true},
	verrous.Dev:       {"DEV_DEPENDENCY_OF", true},
	verrous.Build:     {"BUILD_DEPENDENCY_OF", true},
	verrous.Test:      {"TEST_DEPENDENCY_OF", true},
	verrous.Option:    {"OPTIONAL_DEPENDENCY_OF", true},
	verrous.Pair:      {"DEPENDS_ON", false},
	verrous.Inconnue:  {"DEPENDS_ON", false},
}

// SPDX écrit le SBOM en SPDX 2.3 (JSON). La portée de chaque arête y est un type de relation ; la date de création
// vient de SOURCE_DATE_EPOCH quand elle est donnée (date), sinon de l'horloge.
func (m *Modele) SPDX(date time.Time) []byte {
	ids := map[string]string{"": "SPDXRef-racine"}
	h := sha256.New()
	for i, c := range m.Composants {
		ids[c.Ref] = "SPDXRef-Paquet-" + strconv.Itoa(i+1)
		h.Write([]byte(c.Ref + "\n"))
	}
	espace := "https://spdx.invalid/fermeture/" + nettoyer(m.Nom) + "-" + hex.EncodeToString(h.Sum(nil))[:16]
	paquets := []any{valeur.De("SPDXID", "SPDXRef-racine", "name", m.Nom, "downloadLocation", "NOASSERTION", "filesAnalyzed", false,
		"licenseConcluded", "NOASSERTION", "licenseDeclared", "NOASSERTION", "copyrightText", "NOASSERTION",
		"primaryPackagePurpose", "APPLICATION")}
	for _, c := range m.Composants {
		o := valeur.De("SPDXID", ids[c.Ref], "name", c.Nom)
		if c.Version != "" {
			o.Ajouter("versionInfo", c.Version)
		}
		dl := "NOASSERTION"
		if strings.HasPrefix(c.URL, "https://") || strings.HasPrefix(c.URL, "http://") {
			dl = c.URL
		}
		o.Ajouter("downloadLocation", dl)
		o.Ajouter("filesAnalyzed", false)
		var cs []any
		for _, x := range c.Hashes {
			if a, ok := spdxAlg[x[0]]; ok {
				cs = append(cs, valeur.De("algorithm", a, "checksumValue", x[1]))
			}
		}
		if len(cs) > 0 {
			o.Ajouter("checksums", cs)
		}
		o.Ajouter("licenseConcluded", "NOASSERTION")
		decl, comm := licenceSPDX(c.Licences)
		o.Ajouter("licenseDeclared", decl)
		if comm != "" {
			o.Ajouter("licenseComments", comm)
		}
		o.Ajouter("copyrightText", "NOASSERTION")
		o.Ajouter("externalRefs", []any{valeur.De("referenceCategory", "PACKAGE-MANAGER", "referenceType", "purl", "referenceLocator", c.Purl)})
		var notes []string
		for _, p := range c.Props {
			notes = append(notes, p[0]+"="+p[1])
		}
		if c.Portee != "" {
			notes = append(notes, "portee="+c.Portee)
		}
		if len(notes) > 0 {
			o.Ajouter("comment", strings.Join(notes, "\n"))
		}
		paquets = append(paquets, o)
	}
	rels := []any{valeur.De("spdxElementId", "SPDXRef-DOCUMENT", "relationshipType", "DESCRIBES", "relatedSpdxElement", "SPDXRef-racine")}
	for _, l := range m.Liens {
		r := relationSPDX[l.Portee]
		de, vers := ids[l.De], ids[l.Vers]
		if l.De == "" && l.Portee == verrous.Inconnue {
			rels = append(rels, valeur.De("spdxElementId", de, "relationshipType", "DEPENDS_ON", "relatedSpdxElement", vers))
			continue
		}
		o := valeur.De("spdxElementId", de, "relationshipType", r.genre, "relatedSpdxElement", vers)
		if r.inverse {
			o = valeur.De("spdxElementId", vers, "relationshipType", r.genre, "relatedSpdxElement", de)
		}
		if l.Portee == verrous.Pair {
			o.Ajouter("comment", "dépendance de pair (peerDependencies)")
		}
		rels = append(rels, o)
	}
	var tete []string
	for _, p := range m.Tete {
		tete = append(tete, p[0]+"="+p[1])
	}
	if m.SansCible > 0 {
		tete = append(tete, "supply-chain:aretes-sans-composant="+strconv.Itoa(m.SansCible))
	}
	doc := valeur.De("spdxVersion", "SPDX-2.3", "dataLicense", "CC0-1.0", "SPDXID", "SPDXRef-DOCUMENT", "name", m.Nom,
		"documentNamespace", espace,
		"creationInfo", valeur.De("created", date.UTC().Format("2006-01-02T15:04:05Z"), "creators", []any{"Tool: fermeture"}, "comment", strings.Join(tete, "\n")),
		"documentDescribes", []any{"SPDXRef-racine"},
		"packages", paquets, "relationships", rels)
	return append(jsonstrict.Ecrire(doc, jsonstrict.Options{Retrait: 1}), '\n')
}

var reNonID = regexp.MustCompile(`[^A-Za-z0-9.\-]`)

func nettoyer(s string) string {
	s = reNonID.ReplaceAllString(s, "-")
	if s == "" {
		return "projet"
	}
	return s
}
