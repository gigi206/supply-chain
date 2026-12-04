package common

import (
	"strconv"
	"strings"
)

// Address is the split of urllib.parse.urlsplit, with the properties the oracle reads.
type Address struct {
	Scheme, Netloc, Path, Query, Fragment string
}

// URLSplit follows urlsplit: scheme, //netloc, path, ?query, #fragment. Tabs and line breaks
// are removed as Python does (security fix of 3.9), leading blanks removed.
func URLSplit(u string) Address {
	u = strings.TrimLeft(u, "\x00\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f ")
	u = strings.NewReplacer("\t", "", "\r", "", "\n", "").Replace(u)
	var a Address
	if i := strings.IndexByte(u, ':'); i > 0 && validScheme(u[:i]) {
		a.Scheme = strings.ToLower(u[:i])
		u = u[i+1:]
	}
	if strings.HasPrefix(u, "//") {
		u = u[2:]
		end := len(u)
		for _, c := range "/?#" {
			if j := strings.IndexRune(u, c); j >= 0 && j < end {
				end = j
			}
		}
		a.Netloc, u = u[:end], u[end:]
	}
	if i := strings.IndexByte(u, '#'); i >= 0 {
		a.Fragment, u = u[i+1:], u[:i]
	}
	if i := strings.IndexByte(u, '?'); i >= 0 {
		a.Query, u = u[i+1:], u[:i]
	}
	a.Path = u
	return a
}

func validScheme(s string) bool {
	c := s[0]
	if !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z') {
		return false
	}
	for i := 1; i < len(s); i++ {
		c := s[i]
		if !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '+' || c == '-' || c == '.') {
			return false
		}
	}
	return true
}

// AUser tells whether netloc carries a non-empty user name (Python's p.username is then true).
func (a Address) AUser() bool {
	i := strings.LastIndexByte(a.Netloc, '@')
	if i < 0 {
		return false
	}
	u, _, _ := strings.Cut(a.Netloc[:i], ":")
	return u != ""
}

// Host returns p.hostname: lowercase, without user or port; "" if absent.
func (a Address) Host() string {
	h := a.Netloc
	if i := strings.LastIndexByte(h, '@'); i >= 0 {
		h = h[i+1:]
	}
	if strings.HasPrefix(h, "[") {
		if j := strings.IndexByte(h, ']'); j >= 0 {
			return strings.ToLower(h[1:j])
		}
	}
	if j := strings.IndexByte(h, ':'); j >= 0 {
		h = h[:j]
	}
	return strings.ToLower(h)
}

// Port returns p.port: -1 if absent, -2 if unreadable (Python then raises ValueError).
func (a Address) Port() int {
	h := a.Netloc
	if i := strings.LastIndexByte(h, '@'); i >= 0 {
		h = h[i+1:]
	}
	if strings.HasPrefix(h, "[") {
		j := strings.IndexByte(h, ']')
		if j < 0 {
			return -2
		}
		h = h[j+1:]
	}
	_, p, ok := strings.Cut(h, ":")
	if !ok || p == "" {
		return -1
	}
	n, err := strconv.Atoi(p)
	if err != nil || n < 0 || n > 65535 {
		return -2
	}
	return n
}

// FinalName returns PurePosixPath(path).name.
func FinalName(pathname string) string {
	p := PosixParts(pathname)
	if len(p) == 0 {
		return ""
	}
	return p[len(p)-1]
}

// PosixParts returns PurePosixPath(p).parts without the root ("." and empty ones removed).
func PosixParts(p string) []string {
	var r []string
	for _, x := range strings.Split(p, "/") {
		if x != "" && x != "." {
			r = append(r, x)
		}
	}
	return r
}
