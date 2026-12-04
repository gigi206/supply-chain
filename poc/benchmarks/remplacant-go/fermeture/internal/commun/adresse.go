package commun

import (
	"strconv"
	"strings"
)

// Adresse est le découpage de urllib.parse.urlsplit, avec les propriétés que lit l'oracle.
type Adresse struct {
	Scheme, Netloc, Path, Query, Fragment string
}

// Decouper suit urlsplit : schéma, //netloc, chemin, ?requête, #fragment. Les tabulations et retours à la ligne
// sont ôtés comme le fait Python (correctif de sécurité de 3.9), les blancs de tête ôtés.
func Decouper(u string) Adresse {
	u = strings.TrimLeft(u, "\x00\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f ")
	u = strings.NewReplacer("\t", "", "\r", "", "\n", "").Replace(u)
	var a Adresse
	if i := strings.IndexByte(u, ':'); i > 0 && schemaValide(u[:i]) {
		a.Scheme = strings.ToLower(u[:i])
		u = u[i+1:]
	}
	if strings.HasPrefix(u, "//") {
		u = u[2:]
		fin := len(u)
		for _, c := range "/?#" {
			if j := strings.IndexRune(u, c); j >= 0 && j < fin {
				fin = j
			}
		}
		a.Netloc, u = u[:fin], u[fin:]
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

func schemaValide(s string) bool {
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

// AUtilisateur dit si netloc porte un nom d'utilisateur non vide (p.username de Python est alors vrai).
func (a Adresse) AUtilisateur() bool {
	i := strings.LastIndexByte(a.Netloc, '@')
	if i < 0 {
		return false
	}
	u, _, _ := strings.Cut(a.Netloc[:i], ":")
	return u != ""
}

// Hote renvoie p.hostname : en minuscules, sans utilisateur ni port ; "" si absent.
func (a Adresse) Hote() string {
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

// Port renvoie p.port : -1 si absent, -2 si illisible (Python lève alors ValueError).
func (a Adresse) Port() int {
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

// NomFinal renvoie PurePosixPath(chemin).name.
func NomFinal(chemin string) string {
	p := PartiesPosix(chemin)
	if len(p) == 0 {
		return ""
	}
	return p[len(p)-1]
}

// PartiesPosix renvoie PurePosixPath(p).parts sans la racine (« . » et vides ôtés).
func PartiesPosix(p string) []string {
	var r []string
	for _, x := range strings.Split(p, "/") {
		if x != "" && x != "." {
			r = append(r, x)
		}
	}
	return r
}
