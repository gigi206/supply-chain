// Package inistrict lit un fichier INI comme configparser.RawConfigParser(strict=True).read_string de Python 3.13
// (réglages par défaut) : c'est ce que l'oracle fermer.py utilise pour les .wrap de meson et les .gitmodules.
//
// Règles reprises : sections dans l'ordre, section DEFAULT héritée, clés en minuscules, délimiteurs « = » et « : »
// (le premier rencontré), valeurs sur plusieurs lignes (lignes plus indentées que la clé, lignes vides gardées sauf en
// fin de valeur), commentaires de ligne entière « # » et « ; » (aucun commentaire en fin de ligne), section ou option en
// double refusée, ligne avant toute section refusée, aucune interpolation.
package inistrict

import (
	"fmt"
	"strings"
	"unicode"
)

// Erreur est une faute de forme ; le message suit celui de configparser.
type Erreur struct{ Message string }

func (e *Erreur) Error() string { return e.Message }

type section struct {
	cles []string
	vals map[string][]string
}

func nouvelleSection() *section { return &section{vals: map[string][]string{}} }

func (s *section) poser(k string, v []string) {
	if _, ok := s.vals[k]; !ok {
		s.cles = append(s.cles, k)
	}
	s.vals[k] = v
}

// Fichier est un INI lu.
type Fichier struct {
	noms     []string
	sections map[string]*section
	defaut   *section
}

const defaut = "DEFAULT"

// espace suit str.isspace de Python (les séparateurs \x1c à \x1f compris).
func espace(r rune) bool { return unicode.IsSpace(r) || r >= 0x1c && r <= 0x1f }

func strip(s string) string { return strings.TrimFunc(s, espace) }

// repr suit repr() de Python pour une chaîne courte (messages d'erreur).
func repr(s string) string {
	q := "'"
	if strings.Contains(s, "'") && !strings.Contains(s, `"`) {
		q = `"`
	}
	var b strings.Builder
	b.WriteString(q)
	for _, r := range s {
		switch {
		case r == '\\':
			b.WriteString(`\\`)
		case string(r) == q:
			b.WriteString(`\` + q)
		case r == '\n':
			b.WriteString(`\n`)
		case r == '\r':
			b.WriteString(`\r`)
		case r == '\t':
			b.WriteString(`\t`)
		case r < 0x20 || r == 0x7f:
			fmt.Fprintf(&b, `\x%02x`, r)
		default:
			b.WriteRune(r)
		}
	}
	b.WriteString(q)
	return b.String()
}

// lignes suit l'itération de io.StringIO : coupe après chaque « \n », retour gardé.
func lignes(t string) []string {
	var r []string
	for t != "" {
		i := strings.IndexByte(t, '\n')
		if i < 0 {
			r = append(r, t)
			break
		}
		r = append(r, t[:i+1])
		t = t[i+1:]
	}
	return r
}

// Lire décode texte.
func Lire(texte string) (*Fichier, error) {
	f := &Fichier{sections: map[string]*section{}, defaut: nouvelleSection()}
	ajoutes := map[string]bool{}
	var cour *section
	var nomSection string
	optname := ""
	optAbsent := true
	retrait := 0
	var fautes []string
	for n, ligne := range lignes(texte) {
		numero := n + 1
		propre := strip(ligne)
		for _, p := range []string{"#", ";"} {
			if strings.HasPrefix(propre, p) {
				propre = ""
				break
			}
		}
		if propre == "" {
			commentaire := strip(ligne) != ""
			if !commentaire && cour != nil && !optAbsent && optname != "" {
				cour.vals[optname] = append(cour.vals[optname], "")
			}
			continue
		}
		indent := 0
		for i, r := range []rune(ligne) {
			if !espace(r) {
				indent = i
				break
			}
		}
		if cour != nil && !optAbsent && optname != "" && indent > retrait {
			cour.vals[optname] = append(cour.vals[optname], propre)
			continue
		}
		retrait = indent
		if entete, ok := enTete(propre); ok {
			nomSection = entete
			switch {
			case f.sections[entete] != nil:
				if ajoutes["s\x00"+entete] {
					return nil, &Erreur{fmt.Sprintf("While reading from '<string>' [line %2d]: section %s already exists", numero, repr(entete))}
				}
				cour = f.sections[entete]
				ajoutes["s\x00"+entete] = true
			case entete == defaut:
				cour = f.defaut
			default:
				cour = nouvelleSection()
				f.sections[entete] = cour
				f.noms = append(f.noms, entete)
				ajoutes["s\x00"+entete] = true
			}
			optname, optAbsent = "", true
			continue
		}
		if cour == nil {
			return nil, &Erreur{fmt.Sprintf("File contains no section headers.\nfile: '<string>', line: %d\n%s", numero, repr(ligne))}
		}
		option, val, ok := optionValeur(propre)
		if !ok {
			fautes = append(fautes, fmt.Sprintf("\n\t[line %2d]: %s", numero, repr(ligne)))
			continue
		}
		if option == "" {
			fautes = append(fautes, fmt.Sprintf("\n\t[line %2d]: %s", numero, repr(ligne)))
		}
		option = strings.ToLower(strings.TrimRightFunc(option, espace))
		if ajoutes["o\x00"+nomSection+"\x00"+option] {
			return nil, &Erreur{fmt.Sprintf("While reading from '<string>' [line %2d]: option %s in section %s already exists",
				numero, repr(option), repr(nomSection))}
		}
		ajoutes["o\x00"+nomSection+"\x00"+option] = true
		cour.poser(option, []string{strip(val)})
		optname, optAbsent = option, false
	}
	if len(fautes) > 0 {
		return nil, &Erreur{"Source contains parsing errors: '<string>'" + strings.Join(fautes, "")}
	}
	return f, nil
}

// enTete suit SECTCRE.match : « [ », au moins un caractère, puis le dernier « ] » de la ligne (la suite est ignorée).
func enTete(propre string) (string, bool) {
	if !strings.HasPrefix(propre, "[") {
		return "", false
	}
	j := strings.LastIndexByte(propre, ']')
	if j < 2 {
		return "", false
	}
	return propre[1:j], true
}

// optionValeur suit OPTCRE : option jusqu'au premier « = » ou « : » (blancs de fin ôtés), valeur après.
func optionValeur(propre string) (string, string, bool) {
	i := strings.IndexAny(propre, "=:")
	if i < 0 {
		return "", "", false
	}
	return strings.TrimRightFunc(propre[:i], espace), propre[i+1:], true
}

func joindre(v []string) string {
	return strings.TrimRightFunc(strings.Join(v, "\n"), espace)
}

// Sections renvoie les sections dans l'ordre du fichier, sans DEFAULT.
func (f *Fichier) Sections() []string { return append([]string(nil), f.noms...) }

// ASection dit si la section existe (DEFAULT n'en est pas une, comme has_section).
func (f *Fichier) ASection(nom string) bool { return f.sections[nom] != nil }

// Get renvoie la valeur de la clé (passée en minuscules) dans la section, sinon dans DEFAULT.
func (f *Fichier) Get(nom, cle string) (string, bool) {
	cle = strings.ToLower(cle)
	if s := f.sections[nom]; s != nil {
		if v, ok := s.vals[cle]; ok {
			return joindre(v), true
		}
	} else if nom != defaut {
		return "", false
	}
	if v, ok := f.defaut.vals[cle]; ok {
		return joindre(v), true
	}
	return "", false
}

// Cles renvoie les options de la section puis celles de DEFAULT qu'elle n'a pas (comme options()).
func (f *Fichier) Cles(nom string) []string {
	s := f.sections[nom]
	if s == nil {
		return nil
	}
	r := append([]string(nil), s.cles...)
	for _, k := range f.defaut.cles {
		if _, ok := s.vals[k]; !ok {
			r = append(r, k)
		}
	}
	return r
}

// ClesDefaut renvoie les clés de la section DEFAULT, dans l'ordre (comme defaults()).
func (f *Fichier) ClesDefaut() []string { return append([]string(nil), f.defaut.cles...) }
