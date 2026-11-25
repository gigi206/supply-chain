package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

var (
	regles = []Regle{
		{"a.un", []string{"col"}, "refus", false, ""}, {"a.deux", []string{"col"}, "refus", false, ""}, {"b.trois", nil, "refus", false, "b.garde"},
		{"b.garde", nil, "refus", true, ""}, {"b.info", nil, "avertissement", false, ""},
	}
	t0    = time.Date(2026, 11, 24, 12, 0, 0, 0, time.UTC)
	dg    = "sha256:" + strings.Repeat("a", 64)
	autre = "sha256:" + strings.Repeat("b", 64)
	img   = "reg:5000/builds/app@" + dg
)

func codesTest() map[string]Regle {
	m := map[string]Regle{}
	for _, x := range regles {
		m[strings.ReplaceAll(x.Code, ".", "-")] = x
	}
	return m
}

func sortie(resume string, res ...string) []byte {
	return []byte(fmt.Sprintf(`{"summary":%s,"results":[%s]}`, resume, strings.Join(res, ",")))
}

func res(p, r, m string) string {
	b, _ := json.Marshal(m)
	return fmt.Sprintf(`{"policy":%q,"result":%q,"message":%s}`, p, r, b)
}

func TestLireRapport(t *testing.T) {
	ok := []string{res("a-un", "pass", "success"), res("a-deux", "pass", "success"), res("b-trois", "pass", "success"), res("b-garde", "pass", "success"), res("b-info", "pass", "success")}
	avec := func(i int, s string) []string { l := append([]string{}, ok...); l[i] = s; return l }
	r0 := `{"pass":5,"fail":0,"warn":0,"error":0,"skip":0}`
	r1 := `{"pass":4,"fail":1,"warn":0,"error":0,"skip":0}`
	for _, c := range []struct {
		nom    string
		sortie []byte
		code   int
		termes string // "" : panne attendue
	}{
		{"tout passe", sortie(r0, ok...), 0, "map[]"},
		{"un refus", sortie(r1, avec(0, res("a-un", "fail", `["x","y"]`))...), 1, "map[a.un:[x y]]"},
		{"refus, code 0", sortie(r1, avec(0, res("a-un", "fail", `["x"]`))...), 0, ""},
		{"aucun refus, code 1", sortie(r0, ok...), 1, ""},
		{"politique absente du rapport", sortie(`{"pass":4,"fail":0,"warn":0,"error":0,"skip":0}`, ok[:4]...), 0, ""},
		{"aucun résultat", sortie(`{"pass":0,"fail":0,"warn":0,"error":0,"skip":0}`), 0, ""},
		{"politique inconnue", sortie(`{"pass":6,"fail":0,"warn":0,"error":0,"skip":0}`, append(avec(0, ok[0]), res("z", "pass", ""))...), 0, ""},
		{"politique en double", sortie(r0, avec(1, ok[0])...), 0, ""},
		{"politique inconnue à la place d'une autre", sortie(r0, avec(4, res("z", "pass", ""))...), 0, ""},
		{"liste de termes mêlée", sortie(r1, avec(0, res("a-un", "fail", `["x",7]`))...), 1, ""},
		{"toutes présentes, et une en double", sortie(`{"pass":6,"fail":0,"warn":0,"error":0,"skip":0}`, append(avec(0, ok[0]), ok[0])...), 0, ""},
		{"erreur", sortie(`{"pass":4,"fail":0,"warn":0,"error":1,"skip":0}`, avec(0, res("a-un", "error", "no such key"))...), 1, ""},
		{"erreur, code 0", sortie(`{"pass":4,"fail":0,"warn":0,"error":1,"skip":0}`, avec(0, res("a-un", "error", "no such key"))...), 0, ""},
		{"ignorée", sortie(`{"pass":4,"fail":0,"warn":0,"error":0,"skip":1}`, avec(0, res("a-un", "skip", "skip"))...), 0, ""},
		{"avertie", sortie(`{"pass":4,"fail":0,"warn":1,"error":0,"skip":0}`, avec(0, res("a-un", "warn", "x"))...), 1, ""},
		{"exception Kyverno maquillée en pass", sortie(r0, avec(0, `{"policy":"a-un","result":"pass","message":"rule is passed due to policy exception: default/ex","properties":{"exceptions":"ex"}}`)...), 0, ""},
		{"exception Kyverno, trace vide", sortie(r0, avec(0, `{"policy":"a-un","result":"pass","message":"success","properties":{"exceptions":""}}`)...), 0, ""},
		{"message qui n'est pas une liste", sortie(r1, avec(0, res("a-un", "fail", "refus"))...), 1, ""},
		{"liste vide", sortie(r1, avec(0, res("a-un", "fail", "[]"))...), 1, ""},
		{"message nul", sortie(r1, avec(0, res("a-un", "fail", "null"))...), 1, ""},
		{"bilan faux", sortie(r0, avec(0, res("a-un", "fail", `["x"]`))...), 1, ""},
		{"bilan absent", []byte(`{"results":[` + strings.Join(ok, ",") + `]}`), 0, ""},
		{"vide", nil, 0, ""},
		{"pas du JSON", []byte("pass: 5"), 0, ""},
		{"deux documents", append(sortie(r0, ok...), sortie(r0, ok...)...), 0, ""},
	} {
		v, err := lireRapport(c.sortie, c.code, codesTest())
		if (c.termes == "") != (err != nil) || err == nil && fmt.Sprint(v) != c.termes {
			t.Errorf("%s : %v, %v", c.nom, v, err)
		}
	}
}

func lire(t *testing.T, s string) (*Reglages, error) {
	f := filepath.Join(t.TempDir(), "r.json")
	if err := os.WriteFile(f, []byte(s), 0o600); err != nil {
		t.Fatal(err)
	}
	return lireReglages(f, regles)
}

func TestValider(t *testing.T) {
	ex := func(plus string) string {
		return `{"exceptions":[{"valeur":"a.un","digest":"` + dg + `","jusquA":"2026-12-01T00:00:00Z","motif":"m","reference":"r"` + plus + `}]}`
	}
	for _, c := range []struct {
		nom, s string
		ok     bool
	}{
		{"vide", `{}`, true},
		{"exception complète", ex(""), true},
		{"exception, dépôt au lieu du digest", strings.Replace(ex(""), `"digest":"`+dg+`"`, `"depot":"reg:5000/builds/app"`, 1), true},
		{"exception, les deux portées", ex(`,"depot":"reg:5000/builds/app"`), false},
		{"exception, aucune portée", strings.Replace(ex(""), `"digest":"`+dg+`",`, "", 1), false},
		{"exception, digest tronqué", strings.Replace(ex(""), dg, "sha256:aa", 1), false},
		{"exception, dépôt avec étiquette", strings.Replace(ex(""), `"digest":"`+dg+`"`, `"depot":"reg:5000/builds/app:v1"`, 1), false},
		{"exception, dépôt tout", strings.Replace(ex(""), `"digest":"`+dg+`"`, `"depot":"*"`, 1), false},
		{"exception, dépôt préfixe", strings.Replace(ex(""), `"digest":"`+dg+`"`, `"depot":"reg:5000/builds/"`, 1), false},
		{"exception sans échéance", strings.Replace(ex(""), `"jusquA":"2026-12-01T00:00:00Z",`, "", 1), false},
		{"exception sans motif", strings.Replace(ex(""), `"motif":"m"`, `"motif":" "`, 1), false},
		{"exception sans référence", strings.Replace(ex(""), `"reference":"r"`, `"reference":""`, 1), false},
		{"exception, début après l'échéance", ex(`,"aPartirDe":"2026-12-02T00:00:00Z"`), false},
		{"exception, début avant", ex(`,"aPartirDe":"2026-11-01T00:00:00Z"`), true},
		{"règle inconnue", strings.Replace(ex(""), "a.un", "a.zut", 1), false},
		{"collection inconnue", strings.Replace(ex(""), "a.un", "@zut", 1), false},
		{"exception d'une intouchable", strings.Replace(ex(""), "a.un", "b.garde", 1), false},
		{"exception large qui touche une intouchable", strings.Replace(ex(""), "a.un", "b", 1), false},
		{"exception de tout", strings.Replace(ex(""), "a.un", "*", 1), false},
		{"exception d'un terme d'une intouchable", strings.Replace(ex(""), "a.un", "b.garde:x", 1), false},
		{"exclure", `{"exclure":[{"valeur":"a","motif":"m"}]}`, true},
		{"exclure sans motif", `{"exclure":[{"valeur":"a"}]}`, false},
		{"exclure une intouchable", `{"exclure":[{"valeur":"b.garde","motif":"m"}]}`, false},
		{"exclure tout", `{"exclure":[{"valeur":"*","motif":"m"}]}`, false},
		{"inclure sans l'intouchable", `{"inclure":[{"valeur":"a","motif":"m"}]}`, false},
		{"inclure avec l'intouchable", `{"inclure":[{"valeur":"a","motif":"m"},{"valeur":"b.garde","motif":"m"}]}`, true},
		{"adoucir", `{"adoucir":[{"valeur":"a.un","jusquA":"2027-01-01T00:00:00Z","motif":"m"}]}`, true},
		{"adoucir sans échéance", `{"adoucir":[{"valeur":"a.un","motif":"m"}]}`, false},
		{"adoucir une intouchable", `{"adoucir":[{"valeur":"b.garde","jusquA":"2027-01-01T00:00:00Z","motif":"m"}]}`, false},
		{"champ inconnu", `{"exceptoins":[]}`, false},
		{"deux objets", `{}{}`, false},
		{"date illisible", strings.Replace(ex(""), "2026-12-01T00:00:00Z", "demain", 1), false},
		{"pas du JSON", `exclure: []`, false},
	} {
		if _, err := lire(t, c.s); (err == nil) != c.ok {
			t.Errorf("%s : %v", c.nom, err)
		}
	}
	if _, err := lireReglages(filepath.Join(t.TempDir(), "absent.json"), regles); err == nil {
		t.Error("fichier absent admis")
	}
}

func TestClasser(t *testing.T) {
	tous := map[string][]string{"a.un": {"x", "y", "x"}, "b.trois": {"-"}, "b.info": {"-"}}
	ex := func(valeur, portee, jusqua, plus string) string {
		return `{"exceptions":[{"valeur":"` + valeur + `",` + portee + `,"jusquA":"` + jusqua + `","motif":"m","reference":"r"` + plus + `}]}`
	}
	D, J := `"digest":"`+dg+`"`, "2026-12-01T00:00:00Z"
	for _, c := range []struct{ nom, reglages, image, attendu string }{
		// violations / avertissements / exemptées / exclues / succès / alertes
		{"sans réglage", `{}`, img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[]"},
		{"un terme exempté", ex("a.un:x", D, J, ""), img, "[a.un:y b.trois:-]/[b.info:-]/[a.un:x]/[]/[a.deux b.garde]/[]"},
		{"une règle exemptée", ex("a.un", D, J, ""), img, "[b.trois:-]/[b.info:-]/[a.un:x a.un:y]/[]/[a.deux b.garde]/[]"},
		{"un paquet exempté", ex("a.*", D, J, ""), img, "[b.trois:-]/[b.info:-]/[a.un:x a.un:y]/[]/[a.deux b.garde]/[]"},
		{"une collection exemptée", ex("@col", D, J, ""), img, "[b.trois:-]/[b.info:-]/[a.un:x a.un:y]/[]/[a.deux b.garde]/[]"},
		{"par dépôt", ex("a.un", `"depot":"reg:5000/builds/app"`, J, ""), img, "[b.trois:-]/[b.info:-]/[a.un:x a.un:y]/[]/[a.deux b.garde]/[]"},
		{"autre dépôt", ex("a.un", `"depot":"reg:5000/builds/ap"`, J, ""), img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[]"},
		{"autre digest", ex("a.un", `"digest":"`+autre+`"`, J, ""), img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[]"},
		{"échéance atteinte", ex("a.un", D, "2026-11-24T12:00:00Z", ""), img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[exception échue : a.un]"},
		{"une seconde avant", ex("a.un", D, "2026-11-24T12:00:01Z", ""), img, "[b.trois:-]/[b.info:-]/[a.un:x a.un:y]/[]/[a.deux b.garde]/[]"},
		{"pas encore commencée", ex("a.un", D, J, `,"aPartirDe":"2026-11-24T12:00:01Z"`), img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[exception sans effet : a.un]"},
		{"commence maintenant", ex("a.un", D, J, `,"aPartirDe":"2026-11-24T12:00:00Z"`), img, "[b.trois:-]/[b.info:-]/[a.un:x a.un:y]/[]/[a.deux b.garde]/[]"},
		{"sans effet, signalée", ex("a.deux", D, J, ""), img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[exception sans effet : a.deux]"},
		{"terme inconnu", ex("a.un:z", D, J, ""), img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[exception sans effet : a.un:z]"},
		{"exclure un paquet", `{"exclure":[{"valeur":"a","motif":"m"}]}`, img, "[b.trois:-]/[b.info:-]/[]/[a.un:x a.un:y a.deux:]/[b.garde]/[]"},
		{"exclure un terme", `{"exclure":[{"valeur":"a.un:y","motif":"m"}]}`, img, "[a.un:x b.trois:-]/[b.info:-]/[]/[a.un:y]/[a.deux b.garde]/[]"},
		{"exclure, inclusion plus précise", `{"inclure":[{"valeur":"*","motif":"m"},{"valeur":"a.un","motif":"m"}],"exclure":[{"valeur":"a","motif":"m"}]}`, img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[a.deux:]/[b.garde]/[]"},
		{"à égalité, exclue", `{"inclure":[{"valeur":"a.un","motif":"m"},{"valeur":"b","motif":"m"}],"exclure":[{"valeur":"a.un","motif":"m"}]}`, img, "[b.trois:-]/[b.info:-]/[]/[a.un:x a.un:y a.deux:]/[b.garde]/[]"},
		{"un terme inclus malgré la règle exclue", `{"inclure":[{"valeur":"*","motif":"m"},{"valeur":"a.un:x","motif":"m"}],"exclure":[{"valeur":"a.un","motif":"m"}]}`, img, "[a.un:x b.trois:-]/[b.info:-]/[]/[a.un:y]/[a.deux b.garde]/[]"},
		{"paquet étoile", `{"exclure":[{"valeur":"a.*","motif":"m"}],"inclure":[{"valeur":"*","motif":"m"}]}`, img, "[b.trois:-]/[b.info:-]/[]/[a.un:x a.un:y a.deux:]/[b.garde]/[]"},
		{"adoucie", `{"adoucir":[{"valeur":"a.un:x","jusquA":"2027-01-01T00:00:00Z","motif":"m"}]}`, img, "[a.un:y b.trois:-]/[a.un:x b.info:-]/[]/[]/[a.deux b.garde]/[]"},
		{"adoucie, échue", `{"adoucir":[{"valeur":"a.un","jusquA":"2026-11-24T12:00:00Z","motif":"m"}]}`, img, "[a.un:x a.un:y b.trois:-]/[b.info:-]/[]/[]/[a.deux b.garde]/[]"},
	} {
		r, err := lire(t, c.reglages)
		if err != nil {
			t.Errorf("%s : %v", c.nom, err)
			continue
		}
		v := r.Classer(regles, tous, c.image, t0)
		f := func(l []Constat) string {
			s := []string{}
			for _, x := range l {
				s = append(s, x.Code+":"+x.Terme)
			}
			return "[" + strings.Join(s, " ") + "]"
		}
		e := []Constat{}
		for _, x := range v.Exemptees {
			e = append(e, x.Constat)
			if x.Motif == "" || x.Reference == "" || x.JusquA.IsZero() {
				t.Errorf("%s : exemptée sans motif, référence ou échéance", c.nom)
			}
		}
		x := []Constat{}
		for _, y := range v.Exclues {
			x = append(x, y.Constat)
			if (y.Motif == "non incluse") != (!strings.Contains(c.reglages, "exclure") || c.nom == "à égalité, exclue" && y.Code == "a.deux") || y.Motif == "" {
				t.Errorf("%s : %s exclue, motif %q", c.nom, y.Code, y.Motif)
			}
		}
		o := strings.Join([]string{f(v.Violations), f(v.Avertissements), f(e), f(x), fmt.Sprint(v.Succes), "[" + strings.Join(v.Alertes, ", ") + "]"}, "/")
		if o != c.attendu {
			t.Errorf("%s\n  obtenu  %s\n  attendu %s", c.nom, o, c.attendu)
		}
		if (v.Verdict == "admis") != (len(v.Violations) == 0) {
			t.Errorf("%s : verdict %s", c.nom, v.Verdict)
		}
	}
	// Tout exclu, ou tout exempté et le reste exclu : rien n'est jugé, donc panne (jamais admis).
	for _, s := range []string{`{"exclure":[{"valeur":"a","motif":"m"}]}`, `{"exclure":[{"valeur":"a.deux","motif":"m"}],"exceptions":[{"valeur":"a.un","digest":"` + dg + `","jusquA":"` + J + `","motif":"m","reference":"r"}]}`} {
		r, err := lire(t, s)
		if err != nil {
			t.Fatal(err)
		}
		if v := r.Classer(regles[:2], map[string][]string{"a.un": {"x"}}, img, t0); v.Verdict != "panne" {
			t.Errorf("rien de jugé : %s", v.Verdict)
		}
	}
	// Préalable refusé : ce qui en dépend n'est ni réussi ni en violation ; un préalable écarté laisserait tout passer, donc panne.
	v := (&Reglages{}).Classer(regles, map[string][]string{"b.garde": {"x"}}, img, t0)
	if v.Verdict != "refus" || fmt.Sprint(v.Succes) != "[a.un a.deux b.info]" || fmt.Sprint(v.NonJugees) != "[b.trois]" {
		t.Error("préalable refusé :", v)
	}
	if v := (&Reglages{}).Classer(regles, map[string][]string{}, img, t0); v.Verdict != "admis" || len(v.NonJugees) != 0 || len(v.Succes) != 5 {
		t.Error("préalable respecté :", v)
	}
	if v := (&Reglages{}).Classer(regles, map[string][]string{"b.garde": {"x"}, "b.trois": {"y"}}, img, t0); len(v.NonJugees) != 0 || len(v.Violations) != 2 {
		t.Error("préalable refusé et règle refusée :", v)
	}
	libres := []Regle{{"p.un", nil, "refus", false, ""}, {"q.deux", nil, "refus", false, "p.un"}, {"r.trois", nil, "refus", false, ""}}
	if v := (&Reglages{Exclure: []Choix{{"p.un", "m"}}}).Classer(libres, map[string][]string{"p.un": {"x"}}, img, t0); v.Verdict != "panne" {
		t.Error("préalable écarté :", v)
	}
	// Un jugement sans violation, avec seulement des avertissements, est admis.
	if v := (&Reglages{}).Classer(regles, map[string][]string{"b.info": {"-"}}, img, t0); v.Verdict != "admis" || len(v.Avertissements) != 1 {
		t.Error("avertissement seul :", v)
	}
}

func TestContrat(t *testing.T) {
	ecrire := func(s string) string {
		f := filepath.Join(t.TempDir(), "e.json")
		os.WriteFile(f, []byte(s), 0o600)
		return f
	}
	h := "2026-11-24T12:00:00Z"
	bonne := `{"appelant":{"digest":"` + strings.Repeat("a", 64) + `"},"horloge":"` + h + `"}`
	for _, c := range []struct {
		nom, s, image, heure string
		ok                   bool
	}{
		{"bonne", bonne, img, h, true}, {"sans heure imposée", bonne, img, "", true},
		{"autre image", bonne, "reg/app@" + autre, h, false}, {"autre heure", bonne, img, "2026-11-24T12:00:01Z", false},
		{"image sans digest", bonne, "reg/app", h, false}, {"image sans dépôt", bonne, "@" + dg, h, false}, {"image par étiquette", bonne, "reg/app:v1@" + dg, h, false},
		{"digest absent", `{"horloge":"` + h + `"}`, img, h, false}, {"horloge absente", `{"appelant":{"digest":"` + strings.Repeat("a", 64) + `"}}`, img, h, false},
		{"digest égal mais mal formé", `{"appelant":{"digest":"zz"},"horloge":"` + h + `"}`, "reg/app@sha256:zz", h, false},
		{"digest nombre", `{"appelant":{"digest":7}}`, img, "", false}, {"pas du JSON", "x", img, h, false}, {"vide", "", img, h, false},
	} {
		if err := contrat(ecrire(c.s), c.image, c.heure); (err == nil) != c.ok {
			t.Errorf("%s : %v", c.nom, err)
		}
	}
	if contrat(filepath.Join(t.TempDir(), "absent"), img, h) == nil {
		t.Error("entrée absente admise")
	}
}

func TestLireCodes(t *testing.T) {
	d := t.TempDir()
	ecrire := func(n, s string) { os.WriteFile(filepath.Join(d, n), []byte(s), 0o600) }
	essai := func(nom string, ok bool) {
		if _, _, err := lireCodes(d); (err == nil) != ok {
			t.Errorf("%s : %v", nom, err)
		}
	}
	essai("rien", false)
	ecrire("codes.json", `{}`)
	essai("aucune règle", false)
	ecrire("codes.json", `{"a-un":{"code":"a.un","niveau":"refus","collections":[],"intouchable":false}}`)
	essai("politique absente", false)
	os.Mkdir(filepath.Join(d, "a-un.yaml"), 0o700)
	essai("politique qui est un dossier", false)
	os.Remove(filepath.Join(d, "a-un.yaml"))
	ecrire("a-un.yaml", "x")
	essai("présente", true)
	ecrire("codes.json", `{"a-un":{"code":"a.un","niveau":"peut-être"}}`)
	essai("niveau inconnu", false)
	ecrire("codes.json", `{"a-un":{"code":"a.un","niveau":"refus","intouchables":true}}`)
	essai("champ inconnu", false)
	ecrire("codes.json", `{"a-un":{"code":"sanspoint","niveau":"refus"}}`)
	essai("code sans paquet", false)
	ecrire("b-un.yaml", "x")
	deux := func(p, b string) {
		ecrire("codes.json", `{"a-un":{"code":"a.un","niveau":"refus","intouchable":true,"prealable":"`+p+`"},"b-un":{"code":"b.un",`+b+`}}`)
	}
	deux("b.un", `"niveau":"refus","intouchable":true`)
	essai("préalable intouchable", true)
	deux("b.un", `"niveau":"refus"`)
	essai("préalable qui peut être écarté", false)
	deux("b.un", `"niveau":"avertissement","intouchable":true`)
	essai("préalable qui ne refuse pas", false)
	deux("b.zut", `"niveau":"refus","intouchable":true`)
	essai("préalable inconnu", false)
	deux("b.un", `"niveau":"refus","intouchable":true,"prealable":"a.un"`)
	essai("préalables en boucle", false)
}

func TestConclure(t *testing.T) {
	const img = "reg/app@sha256:1"
	f := filepath.Join(t.TempDir(), "v.json")
	for i, x := range []struct {
		verdict string
		admis   bool
		panne   bool
	}{
		{`{"verdict":"admis","image":"reg/app@sha256:1","succes":["a.b"]}`, true, false},
		{`{"verdict":"refus","image":"reg/app@sha256:1","succes":["a.b"],"violations":[{"code":"a.b"}]}`, false, false},
		{`{"verdict":"panne","image":"reg/app@sha256:1","motif":"x"}`, false, false},
		{`{"verdict":"","image":"reg/app@sha256:1","succes":["a.b"]}`, false, false},
		{`{"verdict":"admis","image":"reg/app@sha256:2","succes":["a.b"]}`, false, true},
		{`{"verdict":"admis","image":"reg/app@sha256:1","succes":[]}`, false, true},
		{`{"verdict":"admis","image":"reg/app@sha256:1","succes":["a.b"],"violations":[{"code":"a.b"}]}`, false, true},
		{`{"verdict":"admis","image":"reg/app@sha256:1","succes":["a.b"],"nonJugees":["a.c"]}`, false, true},
		{`{"verdict":"admis","image":"reg/app@sha256:1","succes":["a.b"],"motif":"x"}`, false, true},
		{`{"verdict":"admis","image":"reg/app@sha256:1","succes":["a.b"],"x":1}`, false, true},
		{`{"verdict":"admis","image":"reg/app@sha256:1","succes":["a.b"]} {}`, false, true},
		{``, false, true},
	} {
		os.Remove(f)
		if err := deposer(f, []byte(x.verdict)); err != nil {
			t.Fatal(err)
		}
		admis, err := conclure(f, img)
		if admis != x.admis || (err != nil) != x.panne {
			t.Errorf("%d : %v %v", i, admis, err)
		}
	}
	if err := deposer(f, nil); err == nil {
		t.Error("verdict écrasé")
	}
	if _, err := conclure(f+"x", img); err == nil {
		t.Error("verdict absent : lu")
	}
	os.WriteFile(f, []byte(`{"verdict":"admis","image":"","succes":["a.b"]}`), 0o600)
	if _, err := conclure(f, ""); err == nil {
		t.Error("sans image : lu")
	}
}
