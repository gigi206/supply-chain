// Package xmltree reads an XML document into a tree of elements (namespaces resolved), in the manner of
// xml.etree.ElementTree: enough for Gradle's verification-metadata.xml, POMs and nuspecs. A DTD is refused by the
// caller before reading.
package xmltree

import (
	"bytes"
	"encoding/xml"
	"errors"
	"io"
	"strings"
)

// Element is a node of the tree.
type Element struct {
	Space, Name string
	Attributes  map[string]string // attributes without a namespace
	Text        string
	Children    []*Element
}

// Read decodes b into a tree; a single root is allowed.
func Read(b []byte) (*Element, error) {
	d := xml.NewDecoder(bytes.NewReader(b))
	d.Strict = true
	var stack []*Element
	var root *Element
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
			e := &Element{Space: x.Name.Space, Name: x.Name.Local, Attributes: map[string]string{}}
			for _, a := range x.Attr {
				if a.Name.Space == "" {
					e.Attributes[a.Name.Local] = a.Value
				}
			}
			if len(stack) > 0 {
				p := stack[len(stack)-1]
				p.Children = append(p.Children, e)
			} else if root != nil {
				return nil, errors.New("plusieurs racines")
			} else {
				root = e
			}
			stack = append(stack, e)
		case xml.EndElement:
			stack = stack[:len(stack)-1]
		case xml.CharData:
			if len(stack) > 0 {
				stack[len(stack)-1].Text += string(x)
			}
		case xml.Directive:
			if strings.HasPrefix(strings.ToUpper(string(x)), "DOCTYPE") || strings.HasPrefix(strings.ToUpper(string(x)), "ENTITY") {
				return nil, errors.New("DTD refusée")
			}
		}
	}
	if root == nil {
		return nil, errors.New("aucun élément")
	}
	return root, nil
}

// Walk follows Element.iter(name): the element and its descendants of that name, in document order.
func (e *Element) Walk(space, name string) []*Element {
	var r []*Element
	var descend func(x *Element)
	descend = func(x *Element) {
		if x.Space == space && x.Name == name {
			r = append(r, x)
		}
		for _, c := range x.Children {
			descend(c)
		}
	}
	descend(e)
	return r
}

// Find follows findall(name): the direct children of that name.
func (e *Element) Find(space, name string) []*Element {
	var r []*Element
	for _, c := range e.Children {
		if c.Space == space && c.Name == name {
			r = append(r, c)
		}
	}
	return r
}

// Attr returns an attribute and whether it is present.
func (e *Element) Attr(name string) (string, bool) {
	v, ok := e.Attributes[name]
	return v, ok
}
