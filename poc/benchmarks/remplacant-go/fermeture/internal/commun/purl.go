package commun

import (
	"fmt"
	"sort"
	"strings"
)

// Quote suit urllib.parse.quote(s, safe) : lettres, chiffres, « _.-~ » et les caractères de safe restent ;
// le reste est échappé octet par octet (UTF-8), en majuscules.
func Quote(s, safe string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		c := s[i]
		if c < 0x80 && (c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || strings.IndexByte("_.-~", c) >= 0 ||
			strings.IndexByte(safe, c) >= 0) {
			b.WriteByte(c)
		} else {
			fmt.Fprintf(&b, "%%%02X", c)
		}
	}
	return b.String()
}

// Unquote suit urllib.parse.unquote (séquences invalides laissées telles quelles, UTF-8 remplacé si invalide).
func Unquote(s string) string {
	if !strings.Contains(s, "%") {
		return s
	}
	var b []byte
	for i := 0; i < len(s); i++ {
		if s[i] == '%' && i+2 < len(s) && hexChiffre(s[i+1]) && hexChiffre(s[i+2]) {
			b = append(b, hexVal(s[i+1])<<4|hexVal(s[i+2]))
			i += 2
			continue
		}
		b = append(b, s[i])
	}
	return strings.ToValidUTF8(string(b), "�")
}

func hexChiffre(c byte) bool {
	return c >= '0' && c <= '9' || c >= 'a' && c <= 'f' || c >= 'A' && c <= 'F'
}

func hexVal(c byte) byte {
	switch {
	case c >= '0' && c <= '9':
		return c - '0'
	case c >= 'a' && c <= 'f':
		return c - 'a' + 10
	}
	return c - 'A' + 10
}

// Purl suit commun.purl : commit et adresse en qualificatifs, pas d'empreinte.
func Purl(e Entree) string {
	q := map[string]string{}
	if e.Source == "git" && e.Depot != nil && *e.Depot != "" {
		if e.Commit != nil && *e.Commit != "" {
			q["vcs_url"] = "git+" + *e.Depot + "@" + *e.Commit
		} else {
			q["vcs_url"] = "git+" + *e.Depot
		}
	} else if e.Source == "url" && e.URL != nil && *e.URL != "" {
		q["download_url"] = *e.URL
	}
	for _, x := range e.Qualif {
		q[x[0]] = x[1]
	}
	p := "pkg:" + e.Type + "/" + Quote(e.Nom, "/")
	if e.Version != nil && *e.Version != "" {
		p += "@" + Quote(*e.Version, "")
	}
	if len(q) == 0 {
		return p
	}
	cles := make([]string, 0, len(q))
	for k := range q {
		cles = append(cles, k)
	}
	sort.Strings(cles)
	parts := make([]string, len(cles))
	for i, k := range cles {
		parts[i] = k + "=" + Quote(q[k], ":/")
	}
	return p + "?" + strings.Join(parts, "&")
}

// cleCoord est (type, nom, version, commit, qualif) de fusion.
func cleCoord(e Entree) string {
	k := e.Type + "\x00" + e.Nom + "\x00" + optCle(e.Version) + "\x00" + optCle(e.Commit) + "\x00"
	for _, x := range e.Qualif {
		k += x[0] + "=" + x[1] + ";"
	}
	return k
}

func optCle(p *string) string {
	if p == nil {
		return "\x01"
	}
	return "\x02" + *p
}

// Fusion suit commun.fusion : une entrée par (type, nom, version, commit, qualif, source, adresse, empreintes) ;
// « dev », « build » et « bundled » ne restent que si toutes les entrées de mêmes coordonnées les portent.
func Fusion(es []Entree) []Entree {
	portees := map[string]map[string]bool{}
	for _, e := range es {
		c := cleCoord(e)
		ici := map[string]bool{}
		for _, p := range e.Props {
			if p == "dev" || p == "build" || p == "bundled" {
				ici[p] = true
			}
		}
		if old, ok := portees[c]; ok {
			for k := range old {
				if !ici[k] {
					delete(old, k)
				}
			}
		} else {
			portees[c] = ici
		}
	}
	var r []Entree
	vus := map[string]bool{}
	for _, e := range es {
		c := cleCoord(e)
		var props []string
		for _, p := range e.Props {
			if p != "dev" && p != "build" && p != "bundled" {
				props = append(props, p)
			}
		}
		for p := range portees[c] {
			props = append(props, p)
		}
		e.Props = Ensemble(props)
		k := c + "\x00" + e.Source + "\x00" + optCle(e.URL) + "\x00" + e.Hashes.Cle()
		if !vus[k] {
			vus[k] = true
			r = append(r, e)
		}
	}
	return r
}

// CleFusion suit cle_fusion de fermer.py.
func CleFusion(e Entree) string {
	return cleCoord(e) + "\x00" + e.Source + "\x00" + optCle(e.URL) + "\x00" + e.Hashes.Cle()
}
