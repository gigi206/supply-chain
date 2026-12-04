// Package yamlstrict est le port de verrous/yaml_strict.py (gelé à 2c396824) : un lecteur YAML strict, réduit à ce
// qu'écrivent yarn, pnpm et les listes de fichiers ; tout le reste est refusé.
//
// Lus : dictionnaires et listes en bloc, {a: b} et [a, b] sur une ligne, chaînes nues ou entre guillemets, blocs | et |-,
// commentaires. Refusés : tabulations, blocs > et |+, ancres, alias, étiquettes, clés en double, fusion <<, plusieurs
// documents, indentation incohérente, marqueurs de document (« --- » ou « ... » en colonne 0 suivi d'un blanc ou de la
// fin, sauf « --- » nu en ligne 1). Toute valeur est une chaîne, sauf {} [] et le vide (nil) : aucun type n'est deviné.
//
// Les positions sont comptées en points de code, et les blancs sont ceux de str.isspace() de Python, comme l'oracle.
package yamlstrict

import (
	"encoding/json"
	"fmt"
	"regexp"
	"strings"
	"unicode"

	"fermeture/internal/pyrepr"
	"fermeture/internal/valeur"
)

// Illisible : le texte sort de ce que le lecteur admet.
type Illisible struct{ Msg string }

func (e *Illisible) Error() string { return e.Msg }

func illisible(format string, a ...any) *Illisible { return &Illisible{Msg: fmt.Sprintf(format, a...)} }

// blancsPy : les caractères de str.isspace() de Python (et de \s de re), qui diffèrent de unicode.IsSpace.
const blancsPy = "\t\n\x0b\x0c\r\x1c\x1d\x1e\x1f \u0085                 　"

// classeBlancs : la même liste, écrite pour une classe RE2.
const classeBlancs = `\t\n\x0b\x0c\r\x1c-\x1f \x{85}\x{a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}`

func estBlanc(r rune) bool { return strings.ContainsRune(blancsPy, r) }

func strip(s string) string  { return strings.TrimFunc(s, estBlanc) }
func lstrip(s string) string { return strings.TrimLeftFunc(s, estBlanc) }
func rstrip(s string) string { return strings.TrimRightFunc(s, estBlanc) }

// imprimable suit str.isprintable() : aucun caractère de catégorie C ou Z, sauf l'espace.
func imprimable(s string) bool {
	for _, r := range s {
		if r != ' ' && !unicode.IsPrint(r) {
			return false
		}
	}
	return true
}

func nbRunes(s string) int { return len([]rune(s)) }

// coupe renvoie s[a:b] en points de code, bornes ramenées comme en Python.
func coupe(r []rune, a, b int) string {
	if a > len(r) {
		a = len(r)
	}
	if b > len(r) {
		b = len(r)
	}
	if a >= b {
		return ""
	}
	return string(r[a:b])
}

// --- une ligne ---

// ligne retire un commentaire hors guillemets ; refuse les tabulations d'indentation.
func ligne(s string, n int) (string, error) {
	tete := s[:len(s)-len(lstrip(s))]
	if strings.Contains(tete, "\t") {
		return "", illisible("ligne %d : tabulation", n)
	}
	r := []rune(s)
	var q rune
	for i, c := range r {
		if q != 0 {
			if c == '\\' && q == '"' {
				if coupe(r, i+1, i+2) == `"` {
					return ligneLente(r), nil
				}
			} else if c == q {
				q = 0
			}
		} else if (c == '\'' || c == '"') && (i == 0 || strings.ContainsRune(" {[,:-", r[i-1])) {
			q = c
		} else if c == '#' && (i == 0 || r[i-1] == ' ') {
			return rstrip(string(r[:i])), nil
		}
	}
	return rstrip(s), nil
}

// ligneLente : comme ligne, avec les échappements de guillemets.
func ligneLente(r []rune) string {
	var q rune
	for i := 0; i < len(r); {
		c := r[i]
		if q == '"' && c == '\\' {
			i += 2
			continue
		}
		if q != 0 {
			if c == q {
				q = 0
			}
		} else if (c == '\'' || c == '"') && (i == 0 || strings.ContainsRune(" {[,:-", r[i-1])) {
			q = c
		} else if c == '#' && (i == 0 || r[i-1] == ' ') {
			return rstrip(string(r[:i]))
		}
		i++
	}
	return rstrip(string(r))
}

// --- une valeur sur une ligne ---

type flux struct {
	s []rune
	i int
	n int
}

func (f *flux) ko(m string) error {
	return illisible("ligne %d : %s : %s", f.n, m, pyrepr.Chaine(coupe(f.s, 0, 120)))
}

func (f *flux) car() string { return coupe(f.s, f.i, f.i+1) }

func (f *flux) blancs() {
	for f.i < len(f.s) && f.s[f.i] == ' ' {
		f.i++
	}
}

func indexRune(r []rune, c rune, depuis int) int {
	for k := depuis; k < len(r); k++ {
		if r[k] == c {
			return k
		}
	}
	return -1
}

func (f *flux) guillemets() (string, error) {
	q, j := f.s[f.i], f.i+1
	if q == '\'' {
		var b strings.Builder
		for {
			k := indexRune(f.s, '\'', j)
			if k < 0 {
				return "", f.ko("guillemet non fermé")
			}
			b.WriteString(string(f.s[j:k]))
			if coupe(f.s, k+1, k+2) == "'" {
				b.WriteString("'")
				j = k + 2
				continue
			}
			f.i = k + 1
			return b.String(), nil
		}
	}
	for j < len(f.s) && f.s[j] != '"' {
		if f.s[j] == '\\' {
			j += 2
		} else {
			j++
		}
	}
	if j >= len(f.s) {
		return "", f.ko("guillemet non fermé")
	}
	brut := string(f.s[f.i : j+1])
	f.i = j + 1
	var r string
	if err := json.Unmarshal([]byte(brut), &r); err != nil {
		return "", f.ko("échappement non prévu")
	}
	return r, nil
}

var (
	reDeuxPointsBlanc = regexp.MustCompile(`:([` + classeBlancs + `]|$)`)
	reBlancDiese      = regexp.MustCompile(`[` + classeBlancs + `]#`)
)

var interditsTete = map[string]bool{"&": true, "*": true, "!": true, "|": true, ">": true, "%": true, "@": true, "`": true, "?": true,
	"]": true, "}": true, "{": true, "[": true, ",": true, "#": true, "'": true, `"`: true, "=": true}

// nu lit une chaîne nue jusqu'au premier caractère de fin (tout le reste si fin est vide).
func (f *flux) nu(fin string) (string, error) {
	j := f.i
	for j < len(f.s) && !strings.ContainsRune(fin, f.s[j]) {
		j++
	}
	r := strip(string(f.s[f.i:j]))
	f.i = j
	rr := []rune(r)
	if (len(rr) > 0 && interditsTete[string(rr[0])]) || r == "<<" || r == "-" || r == ":" {
		return "", f.ko("construction non prévue")
	}
	if reDeuxPointsBlanc.MatchString(r) || strings.HasPrefix(r, "- ") || reBlancDiese.MatchString(r) || strings.Contains(r, "\t") || !imprimable(r) {
		return "", f.ko("chaîne nue non prévue")
	}
	return r, nil
}

func (f *flux) valeur(dans bool) (any, error) {
	f.blancs()
	c := f.car()
	if c == "'" || c == `"` {
		return f.guillemets()
	}
	if c == "{" {
		f.i++
		r := valeur.NouvelObjet()
		for {
			f.blancs()
			if f.car() == "}" {
				f.i++
				return r, nil
			}
			var k string
			var err error
			if x := f.car(); x == "'" || x == `"` {
				k, err = f.guillemets()
			} else {
				k, err = f.nu(":,}{")
			}
			if err != nil {
				return nil, err
			}
			f.blancs()
			if coupe(f.s, f.i, f.i+2) != ": " {
				return nil, f.ko("dictionnaire en ligne")
			}
			f.i++
			if r.A(k) {
				return nil, f.ko("clé en double " + pyrepr.Chaine(k))
			}
			v, err := f.valeur(true)
			if err != nil {
				return nil, err
			}
			r.Ajouter(k, v)
			f.blancs()
			if f.car() == "," {
				f.i++
			} else if f.car() != "}" {
				return nil, f.ko("dictionnaire en ligne")
			}
		}
	}
	if c == "[" {
		f.i++
		r := []any{}
		for {
			f.blancs()
			if f.car() == "]" {
				f.i++
				return r, nil
			}
			v, err := f.valeur(true)
			if err != nil {
				return nil, err
			}
			r = append(r, v)
			f.blancs()
			if f.car() == "," {
				f.i++
			} else if f.car() != "]" {
				return nil, f.ko("liste en ligne")
			}
		}
	}
	fin := ""
	if dans {
		fin = ",]}"
	}
	r, err := f.nu(fin)
	if err != nil {
		return nil, err
	}
	if dans && r == "" {
		return nil, f.ko("valeur vide en ligne")
	}
	if r == "" || r == "null" || r == "~" {
		return nil, nil
	}
	return r, nil
}

func (f *flux) tout() (any, error) {
	v, err := f.valeur(false)
	if err != nil {
		return nil, err
	}
	f.blancs()
	if f.i != len(f.s) {
		return nil, f.ko("reste non lu")
	}
	return v, nil
}

func lireFlux(s string, n int) (any, error) {
	f := &flux{s: []rune(s), n: n}
	return f.tout()
}

// --- clé d'un dictionnaire en bloc ---

var reCle = regexp.MustCompile(`^((?:'(?:[^']|'')*')|(?:"(?:[^"\\]|\\.)*")|[^` + classeBlancs + `'"#{}\[\],&*!|>%@` + "`" +
	`\-?:=][^#]*?|-[^` + classeBlancs + `#][^#]*?|\?[^` + classeBlancs + `#][^#]*?)[` + classeBlancs + `]*:(?:[` + classeBlancs + `]+(.*))?$`)

var reCleFin = regexp.MustCompile(`:(?:[` + classeBlancs + `]|$)`)

// cle renvoie (clé, reste, vrai) si la ligne est « clé: reste ».
func cle(t string, n int) (string, string, bool, error) {
	m := reCle.FindStringSubmatchIndex(t)
	if m == nil {
		return "", "", false, nil
	}
	k := t[m[2]:m[3]]
	if k[0] == '\'' || k[0] == '"' {
		v, err := lireFlux(k, n)
		if err != nil {
			return "", "", false, err
		}
		reste := ""
		if m[4] >= 0 {
			reste = t[m[4]:m[5]]
		}
		return v.(string), strip(reste), true, nil
	}
	// clé nue : s'arrêter au premier « : » suivi d'un blanc ou de la fin
	j := reCleFin.FindStringIndex(t)
	return strip(t[:j[0]]), strip(t[j[1]:]), true, nil
}

// --- le document ---

type ligneLue struct {
	n      int
	indent int
	t      string // ligne sans commentaire, sans blancs autour
	s      string // ligne brute
}

var reMarqueur = regexp.MustCompile(`^(?:---|\.\.\.)(?:[` + classeBlancs + `]|$)`)

type lecteur struct {
	lignes []ligneLue
	pos    int
}

// Lire lit un document ; renvoie nil pour un document vide.
func Lire(texte string) (any, error) {
	var lignes []ligneLue
	for i, s := range strings.Split(texte, "\n") {
		n := i + 1
		s = strings.TrimSuffix(s, "\r")
		t, err := ligne(s, n)
		if err != nil {
			return nil, err
		}
		lignes = append(lignes, ligneLue{n, nbRunes(t) - nbRunes(strings.TrimLeft(t, " ")), strip(t), s})
	}
	if len(lignes) > 0 && rstrip(lignes[0].s) == "---" {
		lignes[0] = ligneLue{1, 0, "", ""}
	}
	for _, l := range lignes {
		if reMarqueur.MatchString(l.s) {
			return nil, illisible("ligne %d : marqueur de document", l.n)
		}
	}
	l := &lecteur{lignes: lignes}
	l.sauter()
	if l.pos >= len(l.lignes) {
		return nil, nil
	}
	if l.lignes[l.pos].indent != 0 {
		return nil, illisible("ligne %d : indentation", l.lignes[l.pos].n)
	}
	r, err := l.bloc(0)
	if err != nil {
		return nil, err
	}
	l.sauter()
	if l.pos < len(l.lignes) {
		x := l.lignes[l.pos]
		return nil, illisible("ligne %d : reste non lu %s", x.n, pyrepr.Chaine(pyrepr.Tronque(x.t, 80)))
	}
	return r, nil
}

func (l *lecteur) sauter() {
	for l.pos < len(l.lignes) && l.lignes[l.pos].t == "" {
		l.pos++
	}
}

// blocTexte lit un bloc | ou |- : lignes plus indentées que la clé, brutes.
func (l *lecteur) blocTexte(genre string, indent int) (string, error) {
	var r []string
	base := -1
	for l.pos < len(l.lignes) {
		s := l.lignes[l.pos].s
		if strip(s) == "" {
			if s != "" {
				return "", illisible("bloc de texte : ligne de blancs")
			}
			r = append(r, "")
			l.pos++
			continue
		}
		ind := nbRunes(s) - nbRunes(strings.TrimLeft(s, " "))
		if ind <= indent {
			break
		}
		if base < 0 {
			base = ind
		}
		if ind < base {
			return "", illisible("bloc de texte : indentation")
		}
		r = append(r, string([]rune(s)[base:]))
		l.pos++
	}
	for len(r) > 0 && r[len(r)-1] == "" {
		r = r[:len(r)-1]
	}
	for _, x := range r {
		if strings.Contains(x, "\t") {
			return "", illisible("bloc de texte : tabulation")
		}
	}
	if l.pos == len(l.lignes) && l.lignes[len(l.lignes)-1].s != "" {
		return "", illisible("bloc de texte : fin de fichier sans retour à la ligne")
	}
	v := strings.Join(r, "\n")
	if genre == "|" && len(r) > 0 {
		v += "\n"
	}
	return v, nil
}

func (l *lecteur) valeur(reste string, n, indent int) (any, error) {
	if reste == "|" || reste == "|-" {
		return l.blocTexte(reste, indent)
	}
	if reste != "" {
		return lireFlux(reste, n)
	}
	l.sauter()
	if l.pos < len(l.lignes) {
		x := l.lignes[l.pos]
		if x.indent > indent || (x.indent == indent && strings.HasPrefix(x.t, "- ")) {
			return l.bloc(x.indent)
		}
	}
	return nil, nil
}

func (l *lecteur) bloc(indent int) (any, error) {
	l.sauter()
	if t := l.lignes[l.pos].t; strings.HasPrefix(t, "- ") || t == "-" {
		return l.liste(indent)
	}
	return l.dict(indent)
}

func (l *lecteur) liste(indent int) (any, error) {
	r := []any{}
	for {
		l.sauter()
		if l.pos >= len(l.lignes) || l.lignes[l.pos].indent < indent {
			return r, nil
		}
		x := l.lignes[l.pos]
		if x.indent != indent || !(strings.HasPrefix(x.t, "- ") || x.t == "-") {
			if x.indent == indent {
				return r, nil
			}
			return nil, illisible("ligne %d : indentation", x.n)
		}
		reste := lstrip(string([]rune(x.t)[1:]))
		dec := x.indent + (nbRunes(x.t) - nbRunes(reste))
		estCle := false
		if reste != "" {
			_, _, ok, err := cle(reste, x.n)
			if err != nil {
				return nil, err
			}
			estCle = ok && reste[0] != '{' && reste[0] != '['
		}
		if estCle {
			l.lignes[l.pos] = ligneLue{x.n, dec, reste, x.s}
			v, err := l.bloc(dec)
			if err != nil {
				return nil, err
			}
			r = append(r, v)
		} else {
			l.pos++
			v, err := l.valeur(reste, x.n, x.indent)
			if err != nil {
				return nil, err
			}
			r = append(r, v)
		}
	}
}

func (l *lecteur) dict(indent int) (any, error) {
	r := valeur.NouvelObjet()
	for {
		l.sauter()
		if l.pos >= len(l.lignes) || l.lignes[l.pos].indent < indent {
			return r, nil
		}
		x := l.lignes[l.pos]
		if x.indent != indent {
			return nil, illisible("ligne %d : indentation", x.n)
		}
		if strings.HasPrefix(x.t, "- ") {
			return r, nil
		}
		k, reste, ok, err := cle(x.t, x.n)
		if err != nil {
			return nil, err
		}
		if !ok {
			return nil, illisible("ligne %d : %s", x.n, pyrepr.Chaine(pyrepr.Tronque(x.t, 120)))
		}
		if r.A(k) || k == "<<" {
			return nil, illisible("ligne %d : clé en double ou fusion %s", x.n, pyrepr.Chaine(k))
		}
		l.pos++
		v, err := l.valeur(reste, x.n, x.indent)
		if err != nil {
			return nil, err
		}
		r.Ajouter(k, v)
	}
}
