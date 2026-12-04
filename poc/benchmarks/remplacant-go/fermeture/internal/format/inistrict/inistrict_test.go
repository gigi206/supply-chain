package inistrict

import "testing"

func TestRead(t *testing.T) {
	f, err := Read("[DEFAULT]\nk = d\n[wrap-git]\nURL = https://x\nrevision = abc\n  suite\n")
	if err != nil {
		t.Fatal(err)
	}
	if v, _ := f.Get("wrap-git", "url"); v != "https://x" {
		t.Fatalf("url: %q", v)
	}
	if v, _ := f.Get("wrap-git", "revision"); v != "abc\nsuite" {
		t.Fatalf("revision: %q", v)
	}
	if v, _ := f.Get("wrap-git", "k"); v != "d" || f.ASection("DEFAULT") {
		t.Fatalf("DEFAULT wrongly inherited")
	}
}

func TestRefusal(t *testing.T) {
	for _, s := range []string{"[a]\n[a]\n", "[a]\nx=1\nx=2\n", "x = 1\n", "[a]\nmauvaise\n"} {
		if _, err := Read(s); err == nil {
			t.Errorf("accepted: %q", s)
		}
	}
}
