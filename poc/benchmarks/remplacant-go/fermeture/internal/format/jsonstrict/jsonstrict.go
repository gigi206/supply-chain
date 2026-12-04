// Package jsonstrict lit du JSON dans l'ordre du fichier, en refusant les clés en double, et l'écrit comme
// json.dumps(indent=…, ensure_ascii=False) de Python : c'est la forme des fichiers de l'oracle (fermer.py).
package jsonstrict

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"sort"
	"strconv"
	"strings"
	"unicode/utf8"

	"fermeture/internal/valeur"
)

// ErrDouble est renvoyée pour une clé en double ; le message reprend celui de l'oracle.
type ErrDouble struct{ Cle string }

func (e ErrDouble) Error() string { return "clé JSON en double : " + reprCle(e.Cle) }

func reprCle(s string) string {
	if strings.Contains(s, "'") && !strings.Contains(s, `"`) {
		return `"` + s + `"`
	}
	return "'" + strings.ReplaceAll(s, "'", `\'`) + "'"
}

// Lire décode b ; toute erreur de forme est renvoyée (l'appelant la change en refus).
func Lire(b []byte) (any, error) {
	if !utf8.Valid(b) {
		return nil, errors.New("JSON illisible : UTF-8 invalide")
	}
	d := json.NewDecoder(bytes.NewReader(b))
	d.UseNumber()
	v, err := valeurDe(d)
	if err != nil {
		return nil, err
	}
	if _, err := d.Token(); err != io.EOF {
		return nil, errors.New("JSON illisible : données en trop")
	}
	return v, nil
}

func valeurDe(d *json.Decoder) (any, error) {
	t, err := d.Token()
	if err != nil {
		return nil, fmt.Errorf("JSON illisible : %v", err)
	}
	switch x := t.(type) {
	case json.Delim:
		switch x {
		case '{':
			o := valeur.NouvelObjet()
			for d.More() {
				k, err := d.Token()
				if err != nil {
					return nil, fmt.Errorf("JSON illisible : %v", err)
				}
				ks, ok := k.(string)
				if !ok {
					return nil, errors.New("JSON illisible : clé non textuelle")
				}
				v, err := valeurDe(d)
				if err != nil {
					return nil, err
				}
				if !o.Ajouter(ks, v) {
					return nil, ErrDouble{ks}
				}
			}
			if _, err := d.Token(); err != nil {
				return nil, fmt.Errorf("JSON illisible : %v", err)
			}
			return o, nil
		case '[':
			l := []any{}
			for d.More() {
				v, err := valeurDe(d)
				if err != nil {
					return nil, err
				}
				l = append(l, v)
			}
			if _, err := d.Token(); err != nil {
				return nil, fmt.Errorf("JSON illisible : %v", err)
			}
			return l, nil
		}
		return nil, errors.New("JSON illisible : délimiteur inattendu")
	case json.Number:
		s := string(x)
		return valeur.Nombre{Texte: s, Flottant: strings.ContainsAny(s, ".eE")}, nil
	case string, bool, nil:
		return x, nil
	}
	return nil, errors.New("JSON illisible : jeton inattendu")
}

// Options d'écriture : retrait (0 : une ligne, séparateurs « , » et « : »), clés triées.
type Options struct {
	Retrait  int
	TrierCle bool
}

// Ecrire encode v comme json.dumps(v, indent=Retrait, ensure_ascii=False, sort_keys=TrierCle).
// Types admis : ceux de valeur, plus int, int64, []string, map[string]string, map[string]any.
func Ecrire(v any, o Options) []byte {
	var b bytes.Buffer
	ecrire(&b, v, o, 0)
	return b.Bytes()
}

func ecrire(b *bytes.Buffer, v any, o Options, niv int) {
	switch x := v.(type) {
	case nil:
		b.WriteString("null")
	case bool:
		if x {
			b.WriteString("true")
		} else {
			b.WriteString("false")
		}
	case string:
		ecrireChaine(b, x)
	case int:
		b.WriteString(strconv.Itoa(x))
	case int64:
		b.WriteString(strconv.FormatInt(x, 10))
	case valeur.Nombre:
		b.WriteString(x.Texte)
	case valeur.Date:
		ecrireChaine(b, x.Texte)
	case []string:
		l := make([]any, len(x))
		for i, s := range x {
			l[i] = s
		}
		ecrire(b, l, o, niv)
	case []any:
		if len(x) == 0 {
			b.WriteString("[]")
			return
		}
		b.WriteByte('[')
		for i, e := range x {
			if i > 0 {
				b.WriteByte(',')
				if o.Retrait == 0 {
					b.WriteByte(' ')
				}
			}
			retour(b, o, niv+1)
			ecrire(b, e, o, niv+1)
		}
		retour(b, o, niv)
		b.WriteByte(']')
	case map[string]string:
		ob := valeur.NouvelObjet()
		for _, k := range clesTriees(x) {
			ob.Ajouter(k, x[k])
		}
		ecrire(b, ob, o, niv)
	case map[string]any:
		ob := valeur.NouvelObjet()
		for _, k := range clesTrieesAny(x) {
			ob.Ajouter(k, x[k])
		}
		ecrire(b, ob, o, niv)
	case *valeur.Objet:
		cles := x.Cles()
		if o.TrierCle {
			sort.Strings(cles)
		}
		if len(cles) == 0 {
			b.WriteString("{}")
			return
		}
		b.WriteByte('{')
		for i, k := range cles {
			if i > 0 {
				b.WriteByte(',')
				if o.Retrait == 0 {
					b.WriteByte(' ')
				}
			}
			retour(b, o, niv+1)
			ecrireChaine(b, k)
			b.WriteString(": ")
			ecrire(b, x.Get(k), o, niv+1)
		}
		retour(b, o, niv)
		b.WriteByte('}')
	default:
		panic(fmt.Sprintf("jsonstrict : type non prévu %T", v))
	}
}

func clesTriees(m map[string]string) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

func clesTrieesAny(m map[string]any) []string {
	r := make([]string, 0, len(m))
	for k := range m {
		r = append(r, k)
	}
	sort.Strings(r)
	return r
}

func retour(b *bytes.Buffer, o Options, niv int) {
	if o.Retrait > 0 {
		b.WriteByte('\n')
		b.WriteString(strings.Repeat(" ", o.Retrait*niv))
	}
}

// ecrireChaine suit json.encoder de Python avec ensure_ascii=False : seuls « " », « \ » et les caractères de contrôle
// sont échappés.
func ecrireChaine(b *bytes.Buffer, s string) {
	b.WriteByte('"')
	for _, r := range s {
		switch r {
		case '"':
			b.WriteString(`\"`)
		case '\\':
			b.WriteString(`\\`)
		case '\n':
			b.WriteString(`\n`)
		case '\r':
			b.WriteString(`\r`)
		case '\t':
			b.WriteString(`\t`)
		case '\b':
			b.WriteString(`\b`)
		case '\f':
			b.WriteString(`\f`)
		default:
			if r < 0x20 {
				fmt.Fprintf(b, `\u%04x`, r)
			} else {
				b.WriteRune(r)
			}
		}
	}
	b.WriteByte('"')
}
