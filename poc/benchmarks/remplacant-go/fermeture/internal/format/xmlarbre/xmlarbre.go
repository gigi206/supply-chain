// Package xmlarbre lit un document XML en arbre d'éléments (espaces de noms résolus), à la manière de
// xml.etree.ElementTree : assez pour verification-metadata.xml de Gradle, les POM et les nuspec. Une DTD est refusée
// par l'appelant avant la lecture.
package xmlarbre

import (
	"bytes"
	"encoding/xml"
	"errors"
	"io"
	"strings"
)

// Element est un nœud de l'arbre.
type Element struct {
	Espace, Nom string
	Attributs   map[string]string // attributs sans espace de noms
	Texte       string
	Enfants     []*Element
}

// Lire décode b en arbre ; une seule racine est admise.
func Lire(b []byte) (*Element, error) {
	d := xml.NewDecoder(bytes.NewReader(b))
	d.Strict = true
	var pile []*Element
	var racine *Element
	for {
		t, err := d.Token()
		if err == io.EOF {
			break
		}
		if err != nil {
			return nil, err
		}
		switch x := t.(type) {
		case xml.StartElement:
			e := &Element{Espace: x.Name.Space, Nom: x.Name.Local, Attributs: map[string]string{}}
			for _, a := range x.Attr {
				if a.Name.Space == "" {
					e.Attributs[a.Name.Local] = a.Value
				}
			}
			if len(pile) > 0 {
				p := pile[len(pile)-1]
				p.Enfants = append(p.Enfants, e)
			} else if racine != nil {
				return nil, errors.New("plusieurs racines")
			} else {
				racine = e
			}
			pile = append(pile, e)
		case xml.EndElement:
			pile = pile[:len(pile)-1]
		case xml.CharData:
			if len(pile) > 0 {
				pile[len(pile)-1].Texte += string(x)
			}
		case xml.Directive:
			if strings.HasPrefix(strings.ToUpper(string(x)), "DOCTYPE") || strings.HasPrefix(strings.ToUpper(string(x)), "ENTITY") {
				return nil, errors.New("DTD refusée")
			}
		}
	}
	if racine == nil {
		return nil, errors.New("aucun élément")
	}
	return racine, nil
}

// Parcourir suit Element.iter(nom) : l'élément et ses descendants de ce nom, dans l'ordre du document.
func (e *Element) Parcourir(espace, nom string) []*Element {
	var r []*Element
	var aller func(x *Element)
	aller = func(x *Element) {
		if x.Espace == espace && x.Nom == nom {
			r = append(r, x)
		}
		for _, c := range x.Enfants {
			aller(c)
		}
	}
	aller(e)
	return r
}

// Trouver suit findall(nom) : les enfants directs de ce nom.
func (e *Element) Trouver(espace, nom string) []*Element {
	var r []*Element
	for _, c := range e.Enfants {
		if c.Espace == espace && c.Nom == nom {
			r = append(r, c)
		}
	}
	return r
}

// Attr renvoie un attribut et sa présence.
func (e *Element) Attr(nom string) (string, bool) {
	v, ok := e.Attributs[nom]
	return v, ok
}
