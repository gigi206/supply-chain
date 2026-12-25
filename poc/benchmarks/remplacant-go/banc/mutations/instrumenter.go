// Témoin N-mutations : pose une garde numérotée devant chaque refus du code Go de closure, dans une COPIE du module.
// Un refus = une instruction (return, appel ou affectation) qui fabrique une erreur : appel de l'une des fonctions de
// « fabricants », ou littéral de l'un des types de « types_ ». Seules des insertions sont faites, sur la même ligne :
// les numéros de ligne restent ceux du dépôt.
//
//	return a, Refuse(…)   ->  if !zzmut.Off(N) { return a, Refuse(…) }      la suite du code s'exécute (« raise -> pass »)
//	le même en fin de fonction  ->  if zzmut.Off(N) { return a, nil }; return a, Refuse(…)
//
// Hors champ, et listé : refus au niveau du paquet, dans l'en-tête d'un if, ou affecté par « := ». Non compté : « return err »,
// qui transmet une erreur déjà faite, et les erreurs nommées (var ErrX) rendues telles quelles.
//
// Usage : go run instrumenter.go <copie du module> <sites.tsv>
package main

import (
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

// communs : fabricants de tout le module. refuse et refuseAll de internal/closure rangent le refus au lieu de le rendre.
// Chaque paquet y ajoute les siens : toute fonction, ou fonction locale (« bad := func… »), dont le corps est un seul
// return qui fabrique une erreur. Elles sont reconnues à cette forme, pas à leur nom.
var communs = []string{"Refuse", "refuse", "refuseAll", "Errorf"}
var fabricants map[string]bool
var types_ = map[string]bool{"Refusal": true, "Error": true, "exitError": true, "YarnGateError": true, "Failure": true, "Unreadable": true, "ErrDuplicate": true}

func fabrique(n ast.Node) bool {
	r := false
	ast.Inspect(n, func(x ast.Node) bool {
		switch v := x.(type) {
		case *ast.FuncLit:
			return false
		case *ast.CallExpr:
			switch f := v.Fun.(type) {
			case *ast.Ident:
				r = r || fabricants[f.Name]
			case *ast.SelectorExpr:
				r = r || fabricants[f.Sel.Name]
				if p, ok := f.X.(*ast.Ident); ok && p.Name == "errors" && f.Sel.Name == "New" {
					r = true
				}
			}
		case *ast.CompositeLit:
			switch t := v.Type.(type) {
			case *ast.Ident:
				r = r || types_[t.Name]
			case *ast.SelectorExpr:
				r = r || types_[t.Sel.Name]
			}
		}
		return true
	})
	return r
}

// finales : les return qui terminent une fonction à résultats ; les ôter ne compilerait pas.
func finales(s ast.Stmt, m map[*ast.ReturnStmt]bool) {
	corps := func(l []ast.Stmt) {
		if len(l) > 0 {
			finales(l[len(l)-1], m)
		}
	}
	switch v := s.(type) {
	case *ast.ReturnStmt:
		m[v] = true
	case *ast.BlockStmt:
		corps(v.List)
	case *ast.LabeledStmt:
		finales(v.Stmt, m)
	case *ast.IfStmt:
		if v.Else != nil {
			finales(v.Body, m)
			finales(v.Else, m)
		}
	case *ast.SwitchStmt:
		for _, c := range v.Body.List {
			corps(c.(*ast.CaseClause).Body)
		}
	case *ast.TypeSwitchStmt:
		for _, c := range v.Body.List {
			corps(c.(*ast.CaseClause).Body)
		}
	}
}

func unReturn(b *ast.BlockStmt) bool {
	if b == nil || len(b.List) != 1 {
		return false
	}
	v, ok := b.List[0].(*ast.ReturnStmt)
	return ok && fabrique(v)
}

// rendErreur : le premier résultat est error, *Refusal, *Error ou *exitError (pas un booléen ni un texte).
func rendErreur(t *ast.FuncType) bool {
	if t.Results == nil || len(t.Results.List) != 1 {
		return false
	}
	switch v := t.Results.List[0].Type.(type) {
	case *ast.Ident:
		return v.Name == "error"
	case *ast.StarExpr:
		i, ok := v.X.(*ast.Ident)
		return ok && types_[i.Name]
	}
	return false
}

// apprendre remplit fabricants pour les fichiers d'un paquet, jusqu'au point fixe.
func apprendre(fs []*ast.File) (appris []string) {
	fabricants = map[string]bool{}
	for _, c := range communs {
		fabricants[c] = true
	}
	for avant := -1; avant != len(fabricants); {
		avant = len(fabricants)
		for _, f := range fs {
			ast.Inspect(f, func(x ast.Node) bool {
				nom := ""
				switch v := x.(type) {
				case *ast.FuncDecl:
					if rendErreur(v.Type) && unReturn(v.Body) {
						nom = v.Name.Name
					}
				case *ast.AssignStmt:
					if len(v.Lhs) == 1 && len(v.Rhs) == 1 {
						l, ok := v.Rhs[0].(*ast.FuncLit)
						if i, ok2 := v.Lhs[0].(*ast.Ident); ok && ok2 && unReturn(l.Body) {
							nom = i.Name
						}
					}
				}
				if nom != "" && !fabricants[nom] {
					fabricants[nom] = true
					appris = append(appris, nom)
				}
				return true
			})
		}
	}
	return
}

type ajout struct {
	off   int
	texte string
}

func main() {
	racine, sortie := os.Args[1], os.Args[2]
	var tsv, hors []string
	n := 0
	var fichiers []string
	dit := map[string]bool{}
	for _, d := range []string{"cmd", "internal"} {
		filepath.WalkDir(filepath.Join(racine, d), func(p string, e fs.DirEntry, err error) error {
			if err == nil && strings.HasSuffix(p, ".go") && !strings.HasSuffix(p, "_test.go") {
				fichiers = append(fichiers, p)
			}
			return err
		})
	}
	sort.Strings(fichiers)
	paquets := map[string][]*ast.File{}
	for _, p := range fichiers {
		f, err := parser.ParseFile(token.NewFileSet(), p, nil, parser.SkipObjectResolution)
		if err != nil {
			panic(err)
		}
		paquets[filepath.Dir(p)] = append(paquets[filepath.Dir(p)], f)
	}
	for _, p := range fichiers {
		src, err := os.ReadFile(p)
		if err != nil {
			panic(err)
		}
		fset := token.NewFileSet()
		f, err := parser.ParseFile(fset, p, src, parser.SkipObjectResolution)
		if err != nil {
			panic(err)
		}
		rel, _ := filepath.Rel(racine, p)
		if a := apprendre(paquets[filepath.Dir(p)]); len(a) > 0 && !dit[filepath.Dir(rel)] {
			dit[filepath.Dir(rel)] = true
			fmt.Printf("FABRICANTS %s : %s\n", filepath.Dir(rel), strings.Join(a, " "))
		}
		pos := func(x token.Pos) int { return fset.Position(x).Offset }
		fin := map[*ast.ReturnStmt]bool{}
		ast.Inspect(f, func(x ast.Node) bool {
			switch v := x.(type) {
			case *ast.FuncDecl:
				if v.Body != nil && v.Type.Results != nil {
					finales(v.Body, fin)
				}
			case *ast.FuncLit:
				if v.Type.Results != nil {
					finales(v.Body, fin)
				}
			}
			return true
		})
		var aj []ajout
		une := func(s ast.Node) string {
			return strings.Join(strings.Fields(string(src[pos(s.Pos()):pos(s.End())])), " ")
		}
		site := func(s ast.Stmt, genre string) int {
			n++
			t := une(s)
			if len(t) > 150 {
				t = t[:150]
			}
			tsv = append(tsv, fmt.Sprintf("%d\t%s\t%d\t%s\t%s", n, rel, fset.Position(s.Pos()).Line, genre, t))
			return n
		}
		garde := func(s ast.Stmt, genre string) {
			k := site(s, genre)
			aj = append(aj, ajout{pos(s.Pos()), fmt.Sprintf("if !zzmut.Off(%d) { ", k)}, ajout{pos(s.End()), " }"})
		}
		liste := func(l []ast.Stmt) {
			for _, s := range l {
				switch v := s.(type) {
				case *ast.ReturnStmt:
					if !fabrique(v) {
						continue
					}
					if !fin[v] {
						garde(v, "saut")
						continue
					}
					var rs []string
					for _, r := range v.Results {
						if fabrique(r) {
							rs = append(rs, "nil")
						} else {
							rs = append(rs, une(r))
						}
					}
					k := site(v, "fin")
					aj = append(aj, ajout{pos(v.Pos()), fmt.Sprintf("if zzmut.Off(%d) { return %s }; ", k, strings.Join(rs, ", "))})
				case *ast.ExprStmt:
					if fabrique(v) {
						garde(v, "appel")
					}
				case *ast.AssignStmt:
					if fabrique(v) && v.Tok == token.DEFINE {
						hors = append(hors, fmt.Sprintf("%s:%d %s", rel, fset.Position(v.Pos()).Line, une(v)))
					} else if fabrique(v) {
						garde(v, "affectation")
					}
				case *ast.IfStmt:
					if v.Init != nil && fabrique(v.Init) || fabrique(v.Cond) {
						hors = append(hors, fmt.Sprintf("%s:%d if %s", rel, fset.Position(v.Pos()).Line, une(v.Cond)))
					}
				}
			}
		}
		for _, d := range f.Decls {
			if g, ok := d.(*ast.GenDecl); ok && fabrique(g) && g.Tok == token.VAR {
				hors = append(hors, fmt.Sprintf("%s:%d %.120s", rel, fset.Position(g.Pos()).Line, une(g)))
			}
			fd, ok := d.(*ast.FuncDecl)
			if !ok || fd.Body == nil || (fabricants[fd.Name.Name]) {
				continue // la fonction qui fabrique le refus n'est pas un refus
			}
			ast.Inspect(fd.Body, func(x ast.Node) bool {
				switch v := x.(type) {
				case *ast.AssignStmt:
					if len(v.Rhs) == 1 {
						if l, ok := v.Rhs[0].(*ast.FuncLit); ok && unReturn(l.Body) {
							return false
						}
					}
				case *ast.BlockStmt:
					liste(v.List)
				case *ast.CaseClause:
					liste(v.Body)
				case *ast.CommClause:
					liste(v.Body)
				}
				return true
			})
		}
		if len(aj) == 0 {
			continue
		}
		aj = append(aj, ajout{pos(f.Name.End()), `; import zzmut "closure/internal/zzmut"`})
		sort.SliceStable(aj, func(i, j int) bool { return aj[i].off < aj[j].off })
		var b strings.Builder
		q := 0
		for _, a := range aj {
			b.Write(src[q:a.off])
			b.WriteString(a.texte)
			q = a.off
		}
		b.Write(src[q:])
		if err := os.WriteFile(p, []byte(b.String()), 0o644); err != nil {
			panic(err)
		}
	}
	d := filepath.Join(racine, "internal", "zzmut")
	os.MkdirAll(d, 0o755)
	if err := os.WriteFile(filepath.Join(d, "zzmut.go"), []byte(garde), 0o644); err != nil {
		panic(err)
	}
	os.WriteFile(sortie, []byte(strings.Join(tsv, "\n")+"\n"), 0o644)
	fmt.Printf("sites : %d ; hors champ : %d\n", n, len(hors))
	for _, h := range hors {
		fmt.Println("HORS", h)
	}
}

// garde : MUT_OFF nomme le refus neutralisé ; MUT_JOURNAL reçoit le numéro de chaque refus atteint, une fois par processus.
const garde = `package zzmut

import (
	"os"
	"strconv"
	"sync"
)

var actif, _ = strconv.Atoi(os.Getenv("MUT_OFF"))
var journal = os.Getenv("MUT_JOURNAL")
var vus sync.Map

func Off(n int) bool {
	if journal != "" {
		if _, deja := vus.LoadOrStore(n, true); !deja {
			if f, err := os.OpenFile(journal, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600); err == nil {
				f.WriteString(strconv.Itoa(n) + "\n")
				f.Close()
			}
		}
	}
	return n == actif
}
`
