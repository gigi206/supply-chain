// Package tomlstrict lit du TOML 1.0 comme tomllib de Python 3.13 (que l'oracle fermer.py utilise) : mêmes règles
// d'acceptation (clés en double, tables redéfinies, tables en ligne figées), mêmes valeurs, dans l'ordre du fichier.
//
// Valeurs rendues : string, bool, valeur.Nombre (entiers : forme décimale canonique ; flottants : Flottant vrai),
// valeur.Date (texte d'origine : date, date et heure, heure locale), []any, *valeur.Objet.
// Tout ce que tomllib refuse est refusé, avec un message de même sens et sa position.
package tomlstrict

import (
	"fmt"
	"math"
	"math/big"
	"regexp"
	"strconv"
	"strings"

	"fermeture/internal/valeur"
)

// Erreur est une faute de forme, avec sa position (comme suffixed_err de tomllib).
type Erreur struct{ Message string }

func (e *Erreur) Error() string { return e.Message }

// liste est un tableau en cours de construction : un tableau de tables reçoit des éléments après coup.
type liste struct{ elems []any }

// Drapeaux de tomllib : figé (table en ligne, tableau statique) et déclaré (en-tête de table ou clé pointée).
const (
	fige    = 0
	declare = 1
)

type noeud struct {
	drapeaux  [2]bool
	recursifs [2]bool
	fils      map[string]*noeud
}

type drapeaux struct {
	racine  map[string]*noeud
	attente []attente
}

type attente struct {
	cle []string
	d   int
}

func nouveauxDrapeaux() *drapeaux { return &drapeaux{racine: map[string]*noeud{}} }

func (f *drapeaux) ajouterAttente(cle []string, d int) {
	f.attente = append(f.attente, attente{append([]string(nil), cle...), d})
}

func (f *drapeaux) appliquerAttente() {
	for _, a := range f.attente {
		f.poser(a.cle, a.d, false)
	}
	f.attente = nil
}

func (f *drapeaux) oterTout(cle []string) {
	c := f.racine
	for _, k := range cle[:len(cle)-1] {
		n, ok := c[k]
		if !ok {
			return
		}
		c = n.fils
	}
	delete(c, cle[len(cle)-1])
}

func (f *drapeaux) poser(cle []string, d int, recursif bool) {
	c := f.racine
	for _, k := range cle[:len(cle)-1] {
		if _, ok := c[k]; !ok {
			c[k] = &noeud{fils: map[string]*noeud{}}
		}
		c = c[k].fils
	}
	k := cle[len(cle)-1]
	if _, ok := c[k]; !ok {
		c[k] = &noeud{fils: map[string]*noeud{}}
	}
	if recursif {
		c[k].recursifs[d] = true
	} else {
		c[k].drapeaux[d] = true
	}
}

func (f *drapeaux) est(cle []string, d int) bool {
	if len(cle) == 0 {
		return false
	}
	c := f.racine
	for _, k := range cle[:len(cle)-1] {
		n, ok := c[k]
		if !ok {
			return false
		}
		if n.recursifs[d] {
			return true
		}
		c = n.fils
	}
	if n, ok := c[cle[len(cle)-1]]; ok {
		return n.drapeaux[d] || n.recursifs[d]
	}
	return false
}

// nid suit NestedDict.get_or_create_nest : crée les tables manquantes ; dans un tableau, prend son dernier élément.
func nid(racine *valeur.Objet, cle []string, dansListes bool) (*valeur.Objet, bool) {
	c := racine
	for _, k := range cle {
		if !c.A(k) {
			c.Ajouter(k, valeur.NouvelObjet())
		}
		v := c.Get(k)
		if l, ok := v.(*liste); ok && dansListes {
			if len(l.elems) == 0 {
				return nil, false
			}
			v = l.elems[len(l.elems)-1]
		}
		o, ok := v.(*valeur.Objet)
		if !ok {
			return nil, false
		}
		c = o
	}
	return c, true
}

type lecteur struct {
	src []rune
	pos int
}

func (l *lecteur) faute(pos int, msg string) error {
	return &Erreur{msg + l.ou(pos)}
}

// ou suit suffixed_err : « (at line L, column C) » ou « (at end of document) ».
func (l *lecteur) ou(pos int) string {
	if pos >= len(l.src) {
		return " (at end of document)"
	}
	ligne := 1
	debut := -1
	for i := 0; i < pos; i++ {
		if l.src[i] == '\n' {
			ligne++
			debut = i
		}
	}
	col := pos + 1
	if ligne != 1 {
		col = pos - debut
	}
	return fmt.Sprintf(" (at line %d, column %d)", ligne, col)
}

func (l *lecteur) car(pos int) (rune, bool) {
	if pos < len(l.src) && pos >= 0 {
		return l.src[pos], true
	}
	return 0, false
}

func (l *lecteur) commence(pos int, s string) bool {
	i := pos
	for _, c := range s {
		if i >= len(l.src) || l.src[i] != c {
			return false
		}
		i++
	}
	return true
}

func estBlanc(c rune) bool         { return c == ' ' || c == '\t' }
func estBlancOuRetour(c rune) bool { return c == ' ' || c == '\t' || c == '\n' }
func estCleNue(c rune) bool {
	return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '-' || c == '_'
}
func estCtrl(c rune) bool { return c < 32 || c == 127 }

func (l *lecteur) sauter(pos int, f func(rune) bool) int {
	for pos < len(l.src) && f(l.src[pos]) {
		pos++
	}
	return pos
}

// interdit renvoie l'ensemble des caractères refusés : contrôles, sauf la tabulation (et le retour si multiligne).
func interdit(multiligne bool) func(rune) bool {
	return func(c rune) bool {
		return estCtrl(c) && c != '\t' && !(multiligne && c == '\n')
	}
}

// jusqua suit skip_until.
func (l *lecteur) jusqua(pos int, attendu string, refus func(rune) bool, fauteEnFin bool) (int, error) {
	r := []rune(attendu)
	fin := -1
	for i := pos; i+len(r) <= len(l.src); i++ {
		if l.commence(i, attendu) {
			fin = i
			break
		}
	}
	if fin < 0 {
		fin = len(l.src)
		if fauteEnFin {
			return 0, l.faute(fin, "Expected "+reprCourt(attendu))
		}
	}
	for i := pos; i < fin; i++ {
		if refus(l.src[i]) {
			return 0, l.faute(i, "Found invalid character "+reprRune(l.src[i]))
		}
	}
	return fin, nil
}

func reprCourt(s string) string {
	if strings.Contains(s, "'") && !strings.Contains(s, `"`) {
		return `"` + s + `"`
	}
	return "'" + strings.ReplaceAll(strings.ReplaceAll(s, `\`, `\\`), "\n", `\n`) + "'"
}

func reprRune(c rune) string {
	switch {
	case c == '\n':
		return `'\n'`
	case c == '\r':
		return `'\r'`
	case c == '\t':
		return `'\t'`
	case estCtrl(c):
		return fmt.Sprintf(`'\x%02x'`, c)
	case c == '\'':
		return `"'"`
	case c == '\\':
		return `'\\'`
	}
	return "'" + string(c) + "'"
}

func (l *lecteur) commentaire(pos int) (int, error) {
	if c, ok := l.car(pos); ok && c == '#' {
		return l.jusqua(pos+1, "\n", interdit(false), false)
	}
	return pos, nil
}

func (l *lecteur) commentairesEtBlancs(pos int) (int, error) {
	for {
		avant := pos
		pos = l.sauter(pos, estBlancOuRetour)
		var err error
		pos, err = l.commentaire(pos)
		if err != nil {
			return 0, err
		}
		if pos == avant {
			return pos, nil
		}
	}
}

// Lire décode texte comme tomllib.loads.
func Lire(texte string) (*valeur.Objet, error) {
	l := &lecteur{src: []rune(strings.ReplaceAll(texte, "\r\n", "\n"))}
	donnees := valeur.NouvelObjet()
	f := nouveauxDrapeaux()
	var entete []string
	pos := 0
	for {
		pos = l.sauter(pos, estBlanc)
		c, ok := l.car(pos)
		if !ok {
			break
		}
		if c == '\n' {
			pos++
			continue
		}
		var err error
		switch {
		case estCleNue(c) || c == '"' || c == '\'':
			pos, err = l.regleCleValeur(pos, donnees, f, entete)
			if err != nil {
				return nil, err
			}
			pos = l.sauter(pos, estBlanc)
		case c == '[':
			second, _ := l.car(pos + 1)
			f.appliquerAttente()
			if second == '[' {
				pos, entete, err = l.regleListe(pos, donnees, f)
			} else {
				pos, entete, err = l.regleTable(pos, donnees, f)
			}
			if err != nil {
				return nil, err
			}
			pos = l.sauter(pos, estBlanc)
		case c != '#':
			return nil, l.faute(pos, "Invalid statement")
		}
		pos, err = l.commentaire(pos)
		if err != nil {
			return nil, err
		}
		c, ok = l.car(pos)
		if !ok {
			break
		}
		if c != '\n' {
			return nil, l.faute(pos, "Expected newline or end of document after a statement")
		}
		pos++
	}
	return figer(donnees).(*valeur.Objet), nil
}

// figer remplace les listes en construction par des []any.
func figer(v any) any {
	switch x := v.(type) {
	case *liste:
		r := make([]any, len(x.elems))
		for i, e := range x.elems {
			r[i] = figer(e)
		}
		return r
	case *valeur.Objet:
		for _, k := range x.Cles() {
			x.Poser(k, figer(x.Get(k)))
		}
		return x
	}
	return v
}

func cleTexte(cle []string) string {
	p := make([]string, len(cle))
	for i, k := range cle {
		p[i] = reprCourt(k)
	}
	if len(p) == 1 {
		return "(" + p[0] + ",)"
	}
	return "(" + strings.Join(p, ", ") + ")"
}

func (l *lecteur) regleTable(pos int, d *valeur.Objet, f *drapeaux) (int, []string, error) {
	pos = l.sauter(pos+1, estBlanc)
	pos, cle, err := l.cle(pos)
	if err != nil {
		return 0, nil, err
	}
	if f.est(cle, declare) || f.est(cle, fige) {
		return 0, nil, l.faute(pos, "Cannot declare "+cleTexte(cle)+" twice")
	}
	f.poser(cle, declare, false)
	if _, ok := nid(d, cle, true); !ok {
		return 0, nil, l.faute(pos, "Cannot overwrite a value")
	}
	if !l.commence(pos, "]") {
		return 0, nil, l.faute(pos, "Expected ']' at the end of a table declaration")
	}
	return pos + 1, cle, nil
}

func (l *lecteur) regleListe(pos int, d *valeur.Objet, f *drapeaux) (int, []string, error) {
	pos = l.sauter(pos+2, estBlanc)
	pos, cle, err := l.cle(pos)
	if err != nil {
		return 0, nil, err
	}
	if f.est(cle, fige) {
		return 0, nil, l.faute(pos, "Cannot mutate immutable namespace "+cleTexte(cle))
	}
	f.oterTout(cle)
	f.poser(cle, declare, false)
	parent, ok := nid(d, cle[:len(cle)-1], true)
	if !ok {
		return 0, nil, l.faute(pos, "Cannot overwrite a value")
	}
	dernier := cle[len(cle)-1]
	if parent.A(dernier) {
		li, ok := parent.Get(dernier).(*liste)
		if !ok {
			return 0, nil, l.faute(pos, "Cannot overwrite a value")
		}
		li.elems = append(li.elems, valeur.NouvelObjet())
	} else {
		parent.Ajouter(dernier, &liste{elems: []any{valeur.NouvelObjet()}})
	}
	if !l.commence(pos, "]]") {
		return 0, nil, l.faute(pos, "Expected ']]' at the end of an array declaration")
	}
	return pos + 2, cle, nil
}

func joindre(a, b []string) []string {
	return append(append([]string(nil), a...), b...)
}

func (l *lecteur) regleCleValeur(pos int, d *valeur.Objet, f *drapeaux, entete []string) (int, error) {
	pos, cle, v, err := l.paire(pos)
	if err != nil {
		return 0, err
	}
	parent, tige := cle[:len(cle)-1], cle[len(cle)-1]
	absParent := joindre(entete, parent)
	for i := 1; i < len(cle); i++ {
		cont := joindre(entete, cle[:i])
		if f.est(cont, declare) {
			return 0, l.faute(pos, "Cannot redefine namespace "+cleTexte(cont))
		}
		f.ajouterAttente(cont, declare)
	}
	if f.est(absParent, fige) {
		return 0, l.faute(pos, "Cannot mutate immutable namespace "+cleTexte(absParent))
	}
	n, ok := nid(d, absParent, true)
	if !ok {
		return 0, l.faute(pos, "Cannot overwrite a value")
	}
	if n.A(tige) {
		return 0, l.faute(pos, "Cannot overwrite a value")
	}
	switch v.(type) {
	case *valeur.Objet, *liste:
		f.poser(joindre(entete, cle), fige, true)
	}
	n.Ajouter(tige, v)
	return pos, nil
}

func (l *lecteur) paire(pos int) (int, []string, any, error) {
	pos, cle, err := l.cle(pos)
	if err != nil {
		return 0, nil, nil, err
	}
	if c, ok := l.car(pos); !ok || c != '=' {
		return 0, nil, nil, l.faute(pos, "Expected '=' after a key in a key/value pair")
	}
	pos = l.sauter(pos+1, estBlanc)
	pos, v, err := l.valeur(pos)
	if err != nil {
		return 0, nil, nil, err
	}
	return pos, cle, v, nil
}

func (l *lecteur) cle(pos int) (int, []string, error) {
	pos, part, err := l.partieCle(pos)
	if err != nil {
		return 0, nil, err
	}
	cle := []string{part}
	pos = l.sauter(pos, estBlanc)
	for {
		if c, ok := l.car(pos); !ok || c != '.' {
			return pos, cle, nil
		}
		pos = l.sauter(pos+1, estBlanc)
		pos, part, err = l.partieCle(pos)
		if err != nil {
			return 0, nil, err
		}
		cle = append(cle, part)
		pos = l.sauter(pos, estBlanc)
	}
}

func (l *lecteur) partieCle(pos int) (int, string, error) {
	c, ok := l.car(pos)
	switch {
	case ok && estCleNue(c):
		fin := l.sauter(pos, estCleNue)
		return fin, string(l.src[pos:fin]), nil
	case ok && c == '\'':
		return l.litterale(pos)
	case ok && c == '"':
		return l.base(pos+1, false)
	}
	return 0, "", l.faute(pos, "Invalid initial character for a key part")
}

func (l *lecteur) litterale(pos int) (int, string, error) {
	debut := pos + 1
	fin, err := l.jusqua(debut, "'", interdit(false), true)
	if err != nil {
		return 0, "", err
	}
	return fin + 1, string(l.src[debut:fin]), nil
}

var echappements = map[string]string{`\b`: "\b", `\t`: "\t", `\n`: "\n", `\f`: "\f", `\r`: "\r", `\"`: `"`, `\\`: `\`}

func (l *lecteur) base(pos int, multiligne bool) (int, string, error) {
	refus := interdit(multiligne)
	var r strings.Builder
	debut := pos
	for {
		c, ok := l.car(pos)
		if !ok {
			return 0, "", l.faute(pos, "Unterminated string")
		}
		if c == '"' {
			if !multiligne {
				r.WriteString(string(l.src[debut:pos]))
				return pos + 1, r.String(), nil
			}
			if l.commence(pos, `"""`) {
				r.WriteString(string(l.src[debut:pos]))
				return pos + 3, r.String(), nil
			}
			pos++
			continue
		}
		if c == '\\' {
			r.WriteString(string(l.src[debut:pos]))
			var s string
			var err error
			pos, s, err = l.echappement(pos, multiligne)
			if err != nil {
				return 0, "", err
			}
			r.WriteString(s)
			debut = pos
			continue
		}
		if refus(c) {
			return 0, "", l.faute(pos, "Illegal character "+reprRune(c))
		}
		pos++
	}
}

func (l *lecteur) echappement(pos int, multiligne bool) (int, string, error) {
	fin := pos + 2
	if fin > len(l.src) {
		fin = len(l.src)
	}
	id := string(l.src[pos:fin])
	pos += 2
	if multiligne && (id == "\\ " || id == "\\\t" || id == "\\\n") {
		if id != "\\\n" {
			pos = l.sauter(pos, estBlanc)
			c, ok := l.car(pos)
			if !ok {
				return pos, "", nil
			}
			if c != '\n' {
				return 0, "", l.faute(pos, `Unescaped '\' in a string`)
			}
			pos++
		}
		return l.sauter(pos, estBlancOuRetour), "", nil
	}
	switch id {
	case `\u`:
		return l.hexa(pos, 4)
	case `\U`:
		return l.hexa(pos, 8)
	}
	if s, ok := echappements[id]; ok {
		return pos, s, nil
	}
	return 0, "", l.faute(pos, `Unescaped '\' in a string`)
}

func (l *lecteur) hexa(pos, n int) (int, string, error) {
	fin := pos + n
	if fin > len(l.src) {
		fin = len(l.src)
	}
	h := string(l.src[pos:fin])
	if len([]rune(h)) != n || strings.Trim(h, "0123456789abcdefABCDEF") != "" {
		return 0, "", l.faute(pos, "Invalid hex value")
	}
	pos += n
	v, _ := strconv.ParseUint(h, 16, 64)
	if !(v <= 0xD7FF || 0xE000 <= v && v <= 0x10FFFF) {
		return 0, "", l.faute(pos, "Escaped character is not a Unicode scalar value")
	}
	return pos, string(rune(v)), nil
}

func (l *lecteur) multiligne(pos int, litt bool) (int, string, error) {
	pos += 3
	if l.commence(pos, "\n") {
		pos++
	}
	var delim, res string
	if litt {
		delim = "'"
		fin, err := l.jusqua(pos, "'''", interdit(true), true)
		if err != nil {
			return 0, "", err
		}
		res = string(l.src[pos:fin])
		pos = fin + 3
	} else {
		delim = `"`
		var err error
		pos, res, err = l.base(pos, true)
		if err != nil {
			return 0, "", err
		}
	}
	if !l.commence(pos, delim) {
		return pos, res, nil
	}
	pos++
	if !l.commence(pos, delim) {
		return pos, res + delim, nil
	}
	return pos + 1, res + delim + delim, nil
}

var (
	heureRE  = `([01][0-9]|2[0-3]):([0-5][0-9]):([0-5][0-9])(?:\.([0-9]{1,6})[0-9]*)?`
	reNombre = regexp.MustCompile(`^(?:0(?:x[0-9A-Fa-f](?:_?[0-9A-Fa-f])*|b[01](?:_?[01])*|o[0-7](?:_?[0-7])*)|[+-]?(?:0|[1-9](?:_?[0-9])*)((?:\.[0-9](?:_?[0-9])*)?(?:[eE][+-]?[0-9](?:_?[0-9])*)?))`)
	reHeure  = regexp.MustCompile(`^` + heureRE)
	reDate   = regexp.MustCompile(`^([0-9]{4})-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])(?:[Tt ]` + heureRE + `(?:([Zz])|([+-])([01][0-9]|2[0-3]):([0-5][0-9]))?)?`)
)

func (l *lecteur) valeur(pos int) (int, any, error) {
	c, _ := l.car(pos)
	switch {
	case c == '"':
		if l.commence(pos, `"""`) {
			return l.multiligne(pos, false)
		}
		return l.base(pos+1, false)
	case c == '\'':
		if l.commence(pos, "'''") {
			return l.multiligne(pos, true)
		}
		return l.litterale(pos)
	case c == 't' && l.commence(pos, "true"):
		return pos + 4, true, nil
	case c == 'f' && l.commence(pos, "false"):
		return pos + 5, false, nil
	case c == '[':
		return l.tableau(pos)
	case c == '{':
		return l.tableEnLigne(pos)
	}
	// dates et nombres tiennent sur une ligne : l'expression ne voit que la fin de la ligne (borne de 4 096 caractères)
	fin := pos
	for fin < len(l.src) && fin-pos < 4096 && l.src[fin] != '\n' {
		fin++
	}
	reste := string(l.src[pos:fin])
	if m := reDate.FindStringSubmatchIndex(reste); m != nil {
		texte := reste[m[0]:m[1]]
		if !dateValide(reste, m) {
			return 0, nil, l.faute(pos, "Invalid date or datetime")
		}
		return pos + len([]rune(texte)), valeur.Date{Texte: texte}, nil
	}
	if m := reHeure.FindString(reste); m != "" {
		return pos + len([]rune(m)), valeur.Date{Texte: m}, nil
	}
	if m := reNombre.FindStringSubmatchIndex(reste); m != nil {
		texte := reste[m[0]:m[1]]
		return pos + len(texte), nombre(texte, m[3] > m[2]), nil
	}
	for _, s := range []string{"inf", "nan", "-inf", "+inf", "-nan", "+nan"} {
		if l.commence(pos, s) && (len(s) == 3 || s[0] == '+' || s[0] == '-') {
			f := math.Inf(1)
			switch {
			case strings.HasSuffix(s, "nan"):
				f = math.NaN()
			case s[0] == '-':
				f = math.Inf(-1)
			}
			return pos + len(s), valeur.Nombre{Texte: strconv.FormatFloat(f, 'g', -1, 64), Flottant: true}, nil
		}
	}
	return 0, nil, l.faute(pos, "Invalid value")
}

func nombre(texte string, flottant bool) valeur.Nombre {
	t := strings.ReplaceAll(texte, "_", "")
	if flottant {
		f, _ := strconv.ParseFloat(t, 64) // forme contrôlée par l'expression ; hors bornes : ±Inf, comme float()
		return valeur.Nombre{Texte: strconv.FormatFloat(f, 'g', -1, 64), Flottant: true}
	}
	n, _ := new(big.Int).SetString(t, 0)
	return valeur.Nombre{Texte: n.String()}
}

func dateValide(s string, m []int) bool {
	g := func(i int) int {
		n, _ := strconv.Atoi(s[m[2*i]:m[2*i+1]])
		return n
	}
	a, mo, j := g(1), g(2), g(3)
	if a < 1 {
		return false
	}
	jours := []int{31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}[mo-1]
	if mo == 2 && (a%4 == 0 && a%100 != 0 || a%400 == 0) {
		jours = 29
	}
	return j <= jours
}

func (l *lecteur) tableau(pos int) (int, any, error) {
	pos++
	r := &liste{elems: []any{}}
	pos, err := l.commentairesEtBlancs(pos)
	if err != nil {
		return 0, nil, err
	}
	if l.commence(pos, "]") {
		return pos + 1, r, nil
	}
	for {
		var v any
		pos, v, err = l.valeur(pos)
		if err != nil {
			return 0, nil, err
		}
		r.elems = append(r.elems, v)
		if pos, err = l.commentairesEtBlancs(pos); err != nil {
			return 0, nil, err
		}
		c, _ := l.car(pos)
		if c == ']' {
			return pos + 1, r, nil
		}
		if c != ',' {
			return 0, nil, l.faute(pos, "Unclosed array")
		}
		if pos, err = l.commentairesEtBlancs(pos + 1); err != nil {
			return 0, nil, err
		}
		if l.commence(pos, "]") {
			return pos + 1, r, nil
		}
	}
}

func (l *lecteur) tableEnLigne(pos int) (int, any, error) {
	pos = l.sauter(pos+1, estBlanc)
	d := valeur.NouvelObjet()
	f := nouveauxDrapeaux()
	if l.commence(pos, "}") {
		return pos + 1, d, nil
	}
	for {
		var cle []string
		var v any
		var err error
		pos, cle, v, err = l.paire(pos)
		if err != nil {
			return 0, nil, err
		}
		parent, tige := cle[:len(cle)-1], cle[len(cle)-1]
		if f.est(cle, fige) {
			return 0, nil, l.faute(pos, "Cannot mutate immutable namespace "+cleTexte(cle))
		}
		n, ok := nid(d, parent, false)
		if !ok {
			return 0, nil, l.faute(pos, "Cannot overwrite a value")
		}
		if n.A(tige) {
			return 0, nil, l.faute(pos, "Duplicate inline table key "+reprCourt(tige))
		}
		n.Ajouter(tige, v)
		pos = l.sauter(pos, estBlanc)
		c, _ := l.car(pos)
		if c == '}' {
			return pos + 1, d, nil
		}
		if c != ',' {
			return 0, nil, l.faute(pos, "Unclosed inline table")
		}
		switch v.(type) {
		case *valeur.Objet, *liste:
			f.poser(cle, fige, true)
		}
		pos = l.sauter(pos+1, estBlanc)
	}
}
