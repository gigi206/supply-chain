package common

import (
	"fmt"
	"sort"
	"strings"
)

// Quote follows urllib.parse.quote(s, safe): letters, digits, "_.-~" and the characters of safe are kept;
// everything else is escaped byte by byte (UTF-8), in uppercase.
func Quote(s, safe string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		c := s[i]
		if c < 0x80 && (c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || strings.IndexByte("_.-~", c) >= 0 ||
			strings.IndexByte(safe, c) >= 0) {
			b.WriteByte(c)
		} else {
			fmt.Fprintf(&b, "%%%02X", c)
		}
	}
	return b.String()
}

// Unquote follows urllib.parse.unquote (invalid sequences left as they are, UTF-8 replaced if invalid).
func Unquote(s string) string {
	if !strings.Contains(s, "%") {
		return s
	}
	var b []byte
	for i := 0; i < len(s); i++ {
		if s[i] == '%' && i+2 < len(s) && hexDigit(s[i+1]) && hexDigit(s[i+2]) {
			b = append(b, hexVal(s[i+1])<<4|hexVal(s[i+2]))
			i += 2
			continue
		}
		b = append(b, s[i])
	}
	return strings.ToValidUTF8(string(b), "�")
}

func hexDigit(c byte) bool {
	return c >= '0' && c <= '9' || c >= 'a' && c <= 'f' || c >= 'A' && c <= 'F'
}

func hexVal(c byte) byte {
	switch {
	case c >= '0' && c <= '9':
		return c - '0'
	case c >= 'a' && c <= 'f':
		return c - 'a' + 10
	}
	return c - 'A' + 10
}

// Purl mirrors the oracle PURL function (verrous/commun.py): commit and address as qualifiers, no digest.
func Purl(e Entry) string {
	q := map[string]string{}
	if e.Source == "git" && e.Repo != nil && *e.Repo != "" {
		if e.Commit != nil && *e.Commit != "" {
			q["vcs_url"] = "git+" + *e.Repo + "@" + *e.Commit
		} else {
			q["vcs_url"] = "git+" + *e.Repo
		}
	} else if e.Source == "url" && e.URL != nil && *e.URL != "" {
		q["download_url"] = *e.URL
	}
	for _, x := range e.Qualif {
		q[x[0]] = x[1]
	}
	p := "pkg:" + e.Type + "/" + Quote(e.Name, "/")
	if e.Version != nil && *e.Version != "" {
		p += "@" + Quote(*e.Version, "")
	}
	if len(q) == 0 {
		return p
	}
	keys := make([]string, 0, len(q))
	for k := range q {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	parts := make([]string, len(keys))
	for i, k := range keys {
		parts[i] = k + "=" + Quote(q[k], ":/")
	}
	return p + "?" + strings.Join(parts, "&")
}

// coordKey is the merge key (type, name, version, commit, qualif).
func coordKey(e Entry) string {
	k := e.Type + "\x00" + e.Name + "\x00" + optKey(e.Version) + "\x00" + optKey(e.Commit) + "\x00"
	for _, x := range e.Qualif {
		k += x[0] + "=" + x[1] + ";"
	}
	return k
}

func optKey(p *string) string {
	if p == nil {
		return "\x01"
	}
	return "\x02" + *p
}

// Merge mirrors the oracle merge step (verrous/commun.py): one entry per (type, name, version, commit, qualif, source, address, digests);
// "dev", "build" and "bundled" are kept only if all entries with the same coordinates carry them.
func Merge(es []Entry) []Entry {
	scopes := map[string]map[string]bool{}
	for _, e := range es {
		c := coordKey(e)
		here := map[string]bool{}
		for _, p := range e.Props {
			if p == "dev" || p == "build" || p == "bundled" {
				here[p] = true
			}
		}
		if old, ok := scopes[c]; ok {
			for k := range old {
				if !here[k] {
					delete(old, k)
				}
			}
		} else {
			scopes[c] = here
		}
	}
	var r []Entry
	seen := map[string]bool{}
	for _, e := range es {
		c := coordKey(e)
		var props []string
		for _, p := range e.Props {
			if p != "dev" && p != "build" && p != "bundled" {
				props = append(props, p)
			}
		}
		for p := range scopes[c] {
			props = append(props, p)
		}
		e.Props = SortedSet(props)
		k := c + "\x00" + e.Source + "\x00" + optKey(e.URL) + "\x00" + e.Hashes.Key()
		if !seen[k] {
			seen[k] = true
			r = append(r, e)
		}
	}
	return r
}

// MergeKey mirrors the oracle merge-key step (fermer.py).
func MergeKey(e Entry) string {
	return coordKey(e) + "\x00" + e.Source + "\x00" + optKey(e.URL) + "\x00" + e.Hashes.Key()
}
