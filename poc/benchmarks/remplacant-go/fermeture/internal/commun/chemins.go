package commun

import (
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"unicode"
)

// BlancPy est la classe \s de Python pour une chaîne (str.isspace), à placer entre crochets dans une expression RE2.
const BlancPy = `\t\n\x0b\x0c\r \x1c-\x1f\x{85}\x{a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}`

// EstBlancPy suit str.isspace pour un caractère.
func EstBlancPy(r rune) bool {
	return unicode.IsSpace(r) || (r >= 0x1c && r <= 0x1f)
}

// StripPy suit str.strip() sans argument.
func StripPy(s string) string { return strings.TrimFunc(s, EstBlancPy) }

// RStripPy suit str.rstrip() sans argument.
func RStripPy(s string) string { return strings.TrimRightFunc(s, EstBlancPy) }

// SplitPy suit str.split() sans argument.
func SplitPy(s string) []string { return strings.FieldsFunc(s, EstBlancPy) }

// ComparerChemins suit l'ordre des PurePath de Python 3.13 : par parties, puis par longueur.
func ComparerChemins(a, b string) bool {
	pa, pb := strings.Split(a, string(filepath.Separator)), strings.Split(b, string(filepath.Separator))
	for i := 0; i < len(pa) && i < len(pb); i++ {
		if pa[i] != pb[i] {
			return pa[i] < pb[i]
		}
	}
	return len(pa) < len(pb)
}

// TrierChemins trie comme sorted() sur des Path.
func TrierChemins(l []string) {
	sort.SliceStable(l, func(i, j int) bool { return ComparerChemins(l[i], l[j]) })
}

// motifSegment traduit un segment fnmatch (« * », « ? », « [..] », « [!..] ») en expression régulière.
func motifSegment(m string) *regexp.Regexp {
	var b strings.Builder
	b.WriteString(`(?s)^`)
	r := []rune(m)
	for i := 0; i < len(r); i++ {
		c := r[i]
		switch c {
		case '*':
			b.WriteString(`.*`)
		case '?':
			b.WriteString(`.`)
		case '[':
			j := i + 1
			if j < len(r) && r[j] == '!' {
				j++
			}
			if j < len(r) && r[j] == ']' {
				j++
			}
			for j < len(r) && r[j] != ']' {
				j++
			}
			if j >= len(r) {
				b.WriteString(`\[`)
				continue
			}
			cl, tete := string(r[i+1:j]), ""
			switch {
			case strings.HasPrefix(cl, "!"):
				tete, cl = "^", cl[1:]
			case strings.HasPrefix(cl, "^"):
				tete, cl = `\^`, cl[1:]
			}
			b.WriteString("[" + tete + strings.ReplaceAll(cl, `\`, `\\`) + "]")
			i = j
		default:
			b.WriteString(regexp.QuoteMeta(string(c)))
		}
	}
	b.WriteString(`$`)
	re, err := regexp.Compile(b.String())
	if err != nil {
		return regexp.MustCompile(`^` + regexp.QuoteMeta(m) + `$`)
	}
	return re
}

// Glob suit Path.glob(motif) de Python 3.13 (fichiers cachés compris, « ** » sans suivre les liens). L'ordre
// n'est pas garanti : l'appelant trie.
func Glob(base, motif string) []string {
	dossiers := strings.HasSuffix(motif, "/")
	segs := PartiesPosix(motif)
	var r []string
	var aller func(d string, segs []string)
	aller = func(d string, segs []string) {
		if len(segs) == 0 {
			if !dossiers || EstDossier(d) {
				r = append(r, d)
			}
			return
		}
		s := segs[0]
		switch {
		case s == "**":
			aller(d, segs[1:])
			_ = filepath.WalkDir(d, func(p string, e fs.DirEntry, err error) error {
				if err != nil || p == d {
					return nil
				}
				if e.IsDir() {
					aller(p, segs[1:])
				}
				return nil
			})
		case !strings.ContainsAny(s, "*?["):
			p := filepath.Join(d, s)
			if _, err := os.Lstat(p); err == nil {
				if len(segs) == 1 || EstDossier(p) {
					aller(p, segs[1:])
				}
			}
		default:
			re := motifSegment(s)
			es, err := os.ReadDir(d)
			if err != nil {
				return
			}
			for _, e := range es {
				if re.MatchString(e.Name()) {
					p := filepath.Join(d, e.Name())
					if len(segs) == 1 || EstDossier(p) {
						aller(p, segs[1:])
					}
				}
			}
		}
	}
	if EstDossier(base) {
		aller(base, segs)
	}
	return r
}

// RGlob suit Path.rglob(nom) pour un nom littéral : fichiers et dossiers de ce nom sous base, sans suivre les liens.
func RGlob(base, nom string) []string {
	var r []string
	_ = filepath.WalkDir(base, func(p string, e fs.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		if p != base && e.Name() == nom {
			r = append(r, p)
		}
		return nil
	})
	return r
}

// RGlobMotif suit Path.rglob(motif) pour un motif d'un segment (« *.cmake »).
func RGlobMotif(base, motif string) []string {
	re := motifSegment(motif)
	var r []string
	_ = filepath.WalkDir(base, func(p string, e fs.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		if p != base && re.MatchString(e.Name()) {
			r = append(r, p)
		}
		return nil
	})
	return r
}

// RelatifPosix renvoie p relatif à base, en « / » (Path.relative_to(base).as_posix()).
func RelatifPosix(base, p string) string {
	r, err := filepath.Rel(base, p)
	if err != nil {
		return p
	}
	return filepath.ToSlash(r)
}

// Parties renvoie les parties d'un chemin absolu (Path.parts sans la racine).
func Parties(p string) []string { return PartiesPosix(filepath.ToSlash(p)) }
