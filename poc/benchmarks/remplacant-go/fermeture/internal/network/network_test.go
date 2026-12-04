package network

import (
	"os"
	"path/filepath"
	"testing"
)

func TestCheck(t *testing.T) {
	c := New([]string{"mirror.example.org"})
	for _, u := range []string{"https://registry.npmjs.org/x", "https://mirror.example.org/a", "https://proxy.golang.org:443/m"} {
		if err := c.Check(u); err != nil {
			t.Errorf("%s refused: %v", u, err)
		}
	}
	for _, u := range []string{"http://registry.npmjs.org/x", "https://u@registry.npmjs.org/x", "https://registry.npmjs.org:8443/x", "https://example.org/x", "file:///etc/passwd"} {
		if err := c.Check(u); err == nil {
			t.Errorf("%s accepted", u)
		}
	}
}

type falsy struct{ Downloader }

func (falsy) Get(u, accept string) ([]byte, error) { return []byte("network"), nil }

func TestCacheReadBeforeNetworkWithoutEscaping(t *testing.T) {
	d := t.TempDir()
	p := filepath.Join(d, "registry.npmjs.org", "x", "-", "x-1.tgz")
	os.MkdirAll(filepath.Dir(p), 0o755)
	os.WriteFile(p, []byte("cache"), 0o644)
	c := WithCache{Downloader: falsy{New(nil)}, Dir: d}
	if b, _ := c.Get("https://registry.npmjs.org/x/-/x-1.tgz", ""); string(b) != "cache" {
		t.Fatalf("cache not read: %s", b)
	}
	if b, _ := c.Get("https://registry.npmjs.org/x/../x/-/x-1.tgz", ""); string(b) != "network" {
		t.Fatalf("\"..\" served by the cache: %s", b)
	}
	if _, err := c.Get("https://example.org/x", ""); err == nil {
		t.Fatal("unlisted host served by the cache")
	}
}
