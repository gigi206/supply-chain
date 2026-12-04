package network

import (
	"os"
	"path/filepath"
	"strings"

	"closure/internal/common"
)

// WithCache first reads a local directory laid out by host and path (<directory>/<host>/<path>), read-only, then
// the network. The cache is not trusted: the address goes through the same check, and each file read is verified by
// the caller against the lockfile, like a file received from the network. An address with a query or fragment, or whose path
// climbs (".."), always goes to the network.
type WithCache struct {
	Downloader
	Dir string
}

// Get follows the order cache then network.
func (c WithCache) Get(u, accept string) ([]byte, error) {
	if err := c.Check(u); err != nil {
		return nil, err
	}
	a := common.URLSplit(u)
	if a.Query == "" && a.Fragment == "" && !common.A(strings.Split(a.Path, "/"), "..") && a.Path != "" {
		p := filepath.Join(c.Dir, a.Host(), filepath.FromSlash(strings.TrimPrefix(a.Path, "/")))
		if i, err := os.Stat(p); err == nil && i.Mode().IsRegular() && i.Size() <= Size {
			return os.ReadFile(p)
		}
	}
	return c.Downloader.Get(u, accept)
}

// Resolve and Admitted pass through to the downloader below when it resolves pip index links (a registry proxy); otherwise the
// link is returned as given and nothing is admitted.
func (c WithCache) Resolve(indexURL, href string) (string, error) {
	if r, ok := c.Downloader.(IndexResolver); ok {
		return r.Resolve(indexURL, href)
	}
	return href, nil
}

func (c WithCache) Admitted(u string) bool {
	if r, ok := c.Downloader.(IndexResolver); ok {
		return r.Admitted(u)
	}
	return false
}
