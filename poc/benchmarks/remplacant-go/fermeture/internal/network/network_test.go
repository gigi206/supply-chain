package network

import (
	"os"
	"path/filepath"
	"testing"
)

func TestCheck(t *testing.T) {
	c := New([]string{"miroir.exemple.org"})
	for _, u := range []string{"https://registry.npmjs.org/x", "https://miroir.exemple.org/a", "https://proxy.golang.org:443/m"} {
		if err := c.Check(u); err != nil {
			t.Errorf("%s refusée : %v", u, err)
		}
	}
	for _, u := range []string{"http://registry.npmjs.org/x", "https://u@registry.npmjs.org/x", "https://registry.npmjs.org:8443/x", "https://exemple.org/x", "file:///etc/passwd"} {
		if err := c.Check(u); err == nil {
			t.Errorf("%s acceptée", u)
		}
	}
}

type falsy struct{ Downloader }

func (falsy) Get(u, accept string) ([]byte, error) { return []byte("réseau"), nil }

func TestCacheReadBeforeNetworkWithoutEscaping(t *testing.T) {
	d := t.TempDir()
	p := filepath.Join(d, "registry.npmjs.org", "x", "-", "x-1.tgz")
	os.MkdirAll(filepath.Dir(p), 0o755)
	os.WriteFile(p, []byte("cache"), 0o644)
	c := WithCache{Downloader: falsy{New(nil)}, Dir: d}
	if b, _ := c.Get("https://registry.npmjs.org/x/-/x-1.tgz", ""); string(b) != "cache" {
		t.Fatalf("cache non lu : %s", b)
	}
	if b, _ := c.Get("https://registry.npmjs.org/x/../x/-/x-1.tgz", ""); string(b) != "réseau" {
		t.Fatalf("« .. » servi par le cache : %s", b)
	}
	if _, err := c.Get("https://exemple.org/x", ""); err == nil {
		t.Fatal("hôte hors liste servi par le cache")
	}
}
