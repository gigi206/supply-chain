package tomlstrict

import (
	"testing"

	"closure/internal/value"
)

func TestRead(t *testing.T) {
	d, err := Read("version = 4\n\n[[package]]\nname = \"a\"\ndependencies = [\n \"b\",\n]\n\n[[package]]\nname = \"b\"\n")
	if err != nil {
		t.Fatal(err)
	}
	if !value.EqualInt(d.Get("version"), 4) {
		t.Fatalf("version: %v", d.Get("version"))
	}
	p := d.Get("package").([]any)
	if len(p) != 2 || p[1].(*value.Object).Get("name") != "b" {
		t.Fatalf("package: %v", p)
	}
}

func TestRefusal(t *testing.T) {
	for _, s := range []string{"a = 1\na = 2\n", "[a]\n[a]\n", "a = {b = 1}\na.c = 2\n", "a = [1]\n[[a]]\n", "a = 01\n"} {
		if _, err := Read(s); err == nil {
			t.Errorf("accepted: %q", s)
		}
	}
}
