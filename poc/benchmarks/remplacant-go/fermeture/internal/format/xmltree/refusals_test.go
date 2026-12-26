package xmltree

import "testing"

// Refusals never reached until then (cadrage-mutations.md, « 100 refus jamais atteints des lecteurs de formats »).
func TestRefusals(t *testing.T) {
	if e, err := Read([]byte("<?xml version=\"1.0\"?>\n<!-- c --><a x=\"1\"><b>t</b></a>\n")); err != nil || e.Name != "a" || len(e.Children) != 1 {
		t.Fatalf("%v %v", e, err)
	}
	for s, reason := range map[string]string{
		"<a/><b/>":                           "multiple roots",
		"<!DOCTYPE a><a/>":                   "DTD refused",
		"<!doctype a [<!ENTITY x 'y'>]><a/>": "DTD refused",
		"":                                   "no element",
		"<!-- c -->":                         "no element",
	} {
		if e, err := Read([]byte(s)); err == nil || err.Error() != reason {
			t.Errorf("%q: %q expected, got %v %v", s, reason, e, err)
		}
	}
}
