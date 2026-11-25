package main

import (
	"encoding/json"
	"fmt"
	"os"
	"regexp"
	"slices"
	"sort"
	"strings"
	"time"
)

// Regle : ce que le générateur dit d'un code (codes.json).
type Regle struct {
	Code        string   `json:"code"`
	Collections []string `json:"collections"`
	Niveau      string   `json:"niveau"`      // refus ou avertissement
	Intouchable bool     `json:"intouchable"` // ni exclue, ni exemptée, ni adoucie
	Prealable   string   `json:"prealable"`   // règle sans laquelle celle-ci ne juge pas
}

// Choix : exclusion ou inclusion permanente, avec son motif.
type Choix struct {
	Valeur string `json:"valeur"`
	Motif  string `json:"motif"`
}

// Exception : une violation connue, tolérée pour une image ou un dépôt, jusqu'à une date. Tout est obligatoire, sauf aPartirDe.
type Exception struct {
	Valeur    string    `json:"valeur"`
	Digest    string    `json:"digest"`
	Depot     string    `json:"depot"`
	APartirDe time.Time `json:"aPartirDe"`
	JusquA    time.Time `json:"jusquA"`
	Motif     string    `json:"motif"`
	Reference string    `json:"reference"`
}

// Adoucissement : une règle neuve avertit jusqu'à sa date, puis refuse (effective_on de Conforma).
type Adoucissement struct {
	Valeur string    `json:"valeur"`
	JusquA time.Time `json:"jusquA"`
	Motif  string    `json:"motif"`
}

type Reglages struct {
	Inclure    []Choix         `json:"inclure"` // vide : tout
	Exclure    []Choix         `json:"exclure"`
	Exceptions []Exception     `json:"exceptions"`
	Adoucir    []Adoucissement `json:"adoucir"`
}

var (
	reDigest = regexp.MustCompile(`\Asha256:[0-9a-f]{64}\z`)
	reDepot  = regexp.MustCompile(`\A[a-z0-9.-]+(:[0-9]+)?(/[a-z0-9]+([._-]+[a-z0-9]+)*)+\z`)
)

func lireReglages(chemin string, regles []Regle) (*Reglages, error) {
	r := &Reglages{}
	if chemin == "" {
		return r, nil
	}
	f, err := os.Open(chemin)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	d := json.NewDecoder(f)
	d.DisallowUnknownFields() // une faute de frappe ne doit pas passer pour un réglage
	if err := d.Decode(r); err != nil {
		return nil, fmt.Errorf("réglages : %w", err)
	}
	if d.More() {
		return nil, fmt.Errorf("réglages : contenu après l'objet")
	}
	return r, r.valider(regles)
}

func (r *Reglages) valider(regles []Regle) error {
	verifier := func(genre, valeur, motif string, touche bool) error {
		if strings.TrimSpace(motif) == "" {
			return fmt.Errorf("%s %q : motif exigé", genre, valeur)
		}
		n := 0
		for _, x := range regles {
			if correspond(valeur, x, "", true) {
				n++
				if touche && x.Intouchable {
					return fmt.Errorf("%s %q : touche %s, intouchable", genre, valeur, x.Code)
				}
			}
		}
		if n == 0 {
			return fmt.Errorf("%s %q : ne désigne aucune règle connue", genre, valeur)
		}
		return nil
	}
	for _, c := range r.Inclure {
		if err := verifier("inclure", c.Valeur, c.Motif, false); err != nil {
			return err
		}
	}
	if len(r.Inclure) > 0 {
		for _, x := range regles {
			if x.Intouchable && meilleur(r.Inclure, x, "") == 0 {
				return fmt.Errorf("inclure : oublie %s, intouchable", x.Code)
			}
		}
	}
	for _, c := range r.Exclure {
		if err := verifier("exclure", c.Valeur, c.Motif, true); err != nil {
			return err
		}
	}
	for _, e := range r.Exceptions {
		if err := verifier("exception", e.Valeur, e.Motif, true); err != nil {
			return err
		}
		if (e.Digest == "") == (e.Depot == "") {
			return fmt.Errorf("exception %q : digest ou depot, l'un des deux", e.Valeur)
		}
		if e.Digest != "" && !reDigest.MatchString(e.Digest) || e.Depot != "" && !reDepot.MatchString(e.Depot) {
			return fmt.Errorf("exception %q : portée illisible", e.Valeur)
		}
		if e.JusquA.IsZero() || !e.APartirDe.IsZero() && !e.APartirDe.Before(e.JusquA) {
			return fmt.Errorf("exception %q : échéance exigée, après son début", e.Valeur)
		}
		if strings.TrimSpace(e.Reference) == "" {
			return fmt.Errorf("exception %q : référence exigée", e.Valeur)
		}
	}
	for _, a := range r.Adoucir {
		if err := verifier("adoucir", a.Valeur, a.Motif, true); err != nil {
			return err
		}
		if a.JusquA.IsZero() {
			return fmt.Errorf("adoucir %q : échéance exigée", a.Valeur)
		}
	}
	return nil
}

// correspond : sélecteurs de Conforma (*, @collection, paquet, paquet.*, paquet.règle, paquet.règle:terme).
// large : pour la validation, le terme d'un sélecteur n'est pas comparé.
func correspond(valeur string, x Regle, terme string, large bool) bool {
	if c, ok := strings.CutPrefix(valeur, "@"); ok {
		return slices.Contains(x.Collections, c)
	}
	v, t, avecTerme := strings.Cut(valeur, ":")
	if avecTerme && !large && t != terme {
		return false
	}
	paquet, regle, _ := strings.Cut(x.Code, ".")
	vp, vr, avecRegle := strings.Cut(v, ".")
	if vp != "*" && vp != paquet {
		return false
	}
	return !avecRegle || vr == "*" || vr == regle
}

// score : précision d'un sélecteur, comme ec (le plus précis l'emporte ; à égalité, l'exclusion).
func score(valeur string) int {
	if strings.HasPrefix(valeur, "@") {
		return 10
	}
	s := 0
	v, t, _ := strings.Cut(valeur, ":")
	if t != "" {
		s += 100
	}
	vp, vr, avecRegle := strings.Cut(v, ".")
	if vp == "*" {
		s++
	} else {
		s += 10
	}
	if avecRegle && vr != "*" && vr != "" {
		s += 100
	}
	return s
}

func meilleur(l []Choix, x Regle, terme string) int {
	m := 0
	for _, c := range l {
		if correspond(c.Valeur, x, terme, false) {
			m = max(m, score(c.Valeur))
		}
	}
	return m
}

// retenue : la règle (ou ce terme) est-elle jugée ?
func (r *Reglages) retenue(x Regle, terme string) bool {
	i := 1
	if len(r.Inclure) > 0 {
		i = meilleur(r.Inclure, x, terme)
	}
	return i > meilleur(r.Exclure, x, terme)
}

// motif : celui de l'exclusion la plus précise, ou l'absence d'inclusion.
func (r *Reglages) motif(x Regle, terme string) string {
	m, s := "non incluse", 0
	for _, c := range r.Exclure {
		if correspond(c.Valeur, x, terme, false) && score(c.Valeur) > s {
			m, s = c.Motif, score(c.Valeur)
		}
	}
	return m
}

type Constat struct {
	Code  string `json:"code"`
	Terme string `json:"terme,omitempty"`
}

// Exclue : écartée par un réglage, dont le motif reste dans le verdict.
type Exclue struct {
	Constat
	Motif string `json:"motif"`
}

// Juge : ce qui a rendu le verdict.
type Juge struct {
	Cosign     string `json:"cosign,omitempty"` // ce qu'il tait dépend de sa version
	Kyverno    string `json:"kyverno"`
	Politiques string `json:"politiques"`
	Reglages   string `json:"reglages,omitempty"`
}

type Exemptee struct {
	Constat
	Motif     string    `json:"motif"`
	Reference string    `json:"reference"`
	JusquA    time.Time `json:"jusquA"`
}

type Verdict struct {
	Image          string     `json:"image"`
	Heure          time.Time  `json:"heure"`
	Verdict        string     `json:"verdict"` // admis, refus ou panne
	Motif          string     `json:"motif,omitempty"`
	Violations     []Constat  `json:"violations"`
	Avertissements []Constat  `json:"avertissements"`
	Exemptees      []Exemptee `json:"exemptees"`
	Exclues        []Exclue   `json:"exclues"`
	Succes         []string   `json:"succes"`
	NonJugees      []string   `json:"nonJugees"` // préalable refusé : ni réussies, ni en violation
	Alertes        []string   `json:"alertes"`
	Attestations   []Attestee `json:"attestations"`
	Juge           Juge       `json:"juge"`
}

// Classer : tout a été jugé par Kyverno ; les réglages ne font que ranger les constats, et chaque rangement reste dans le verdict.
func (r *Reglages) Classer(regles []Regle, termes map[string][]string, image string, heure time.Time) *Verdict {
	v := &Verdict{Image: image, Heure: heure, Violations: []Constat{}, Avertissements: []Constat{}, Exemptees: []Exemptee{}, Exclues: []Exclue{}, Succes: []string{}, NonJugees: []string{}, Alertes: []string{}, Attestations: []Attestee{}}
	depot, digest, _ := strings.Cut(image, "@")
	servies := make([]bool, len(r.Exceptions))
	for _, x := range regles {
		l := slices.Clone(termes[x.Code])
		sort.Strings(l)
		l = slices.Compact(l)
		if len(l) == 0 {
			if len(termes[x.Prealable]) > 0 {
				v.NonJugees = append(v.NonJugees, x.Code)
			} else if r.retenue(x, "") {
				v.Succes = append(v.Succes, x.Code)
			} else {
				v.Exclues = append(v.Exclues, Exclue{Constat{x.Code, ""}, r.motif(x, "")})
			}
			continue
		}
		for _, t := range l {
			c := Constat{x.Code, t}
			if !r.retenue(x, t) {
				v.Exclues = append(v.Exclues, Exclue{c, r.motif(x, t)})
				continue
			}
			if i := slices.IndexFunc(r.Exceptions, func(e Exception) bool {
				return correspond(e.Valeur, x, t, false) && (e.Digest != "" && e.Digest == digest || e.Depot != "" && e.Depot == depot) &&
					!heure.Before(e.APartirDe) && heure.Before(e.JusquA)
			}); i >= 0 {
				servies[i] = true
				v.Exemptees = append(v.Exemptees, Exemptee{c, r.Exceptions[i].Motif, r.Exceptions[i].Reference, r.Exceptions[i].JusquA})
				continue
			}
			if x.Niveau == "avertissement" || slices.ContainsFunc(r.Adoucir, func(a Adoucissement) bool {
				return correspond(a.Valeur, x, t, false) && heure.Before(a.JusquA)
			}) {
				v.Avertissements = append(v.Avertissements, c)
				continue
			}
			v.Violations = append(v.Violations, c)
		}
	}
	for i, e := range r.Exceptions {
		if !heure.Before(e.JusquA) {
			v.Alertes = append(v.Alertes, fmt.Sprintf("exception échue : %s", e.Valeur))
		} else if !servies[i] && (e.Digest == digest || e.Depot == depot) {
			v.Alertes = append(v.Alertes, fmt.Sprintf("exception sans effet : %s", e.Valeur))
		}
	}
	v.Verdict = "admis"
	if len(v.Violations) > 0 {
		v.Verdict = "refus"
	}
	if len(v.Succes)+len(v.Violations)+len(v.Avertissements) == 0 { // rien de jugé (ec échoue de même)
		v.Verdict, v.Motif = "panne", "aucune règle jugée : tout est exclu ou exempté"
	}
	if len(v.NonJugees) > 0 && len(v.Violations) == 0 { // un préalable est intouchable : son refus est une violation
		v.Verdict, v.Motif = "panne", "règles non jugées sans refus"
	}
	return v
}
