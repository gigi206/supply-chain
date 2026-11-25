package main

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func b64(s string) string { return base64.StdEncoding.EncodeToString([]byte(s)) }

func enonceTest(digest string, deps string) string {
	return fmt.Sprintf(`{"subject":[{"name":"x","digest":{"sha256":%q}}],"predicate":{"n":12345678901234567890,"buildDefinition":{"resolvedDependencies":[%s]}}}`,
		strings.TrimPrefix(digest, "sha256:"), deps)
}

func depTest(contenu string) string {
	return fmt.Sprintf(`{"name":"pipelineTask","content":%q}`, b64(contenu))
}

func brutTest(source string, fermetures string, enonces ...string) string {
	return fmt.Sprintf(`{"appelant":{"image":%q,"source":%s},"horloge":"2026-11-24T12:00:00Z","signatures":["s"],"enonces":[%s],"fermetures":%s}`,
		img, source, strings.Join(enonces, ","), fermetures)
}

const gitTest = `{"git":{"url":"https://h/x.git","revision":"abc"}}`

func TestConstruire(t *testing.T) {
	tr := `{"metadata":{"labels":{"a":"b"}},"status":{"results":[{"name":"F","value":{"uri":"oci://reg:5000/builds/fermetures/x","digest":"` + autre + `"}}]}}`
	bon := brutTest(gitTest, fmt.Sprintf(`{"reg:5000/f@%s":[%s]}`, autre, enonceTest(autre, depTest(`{"t":2}`))), enonceTest(dg, depTest(tr)+`,{"name":"autre","content":"pas du base64"},{"name":"pipelineTask"}`))
	r, err := lireBrut([]byte(bon))
	if err != nil {
		t.Fatal(err)
	}
	e, err := r.construire()
	if err != nil {
		t.Fatal(err)
	}
	b, _ := json.Marshal(e)
	for _, x := range []string{`"digest":"` + strings.Repeat("a", 64) + `"`, `"depot":"reg:5000/builds/app"`, `"taches":[{"metadata":{"labels":{"a":"b"}}`, `12345678901234567890`,
		`"reg:5000/f@` + autre + `":[{"enonce":`, `"taches":[{"t":2}]`, `"signatures":["s"]`, `"url":"https://h/x.git"`, `"horloge":"2026-11-24T12:00:00Z"`} {
		if !strings.Contains(string(b), x) {
			t.Errorf("entrée sans %s", x)
		}
	}
	if len(e.Provenances) != 1 || len(e.Provenances[0].Taches) != 1 {
		t.Errorf("une provenance et une tâche attendues : %v", e.Provenances)
	}
	l, err := r.References()
	if err != nil || fmt.Sprint(l) != "[reg:5000/builds/fermetures/x@"+autre+"]" {
		t.Errorf("références : %v %v", l, err)
	}
	// Deux tâches, une fermeture sans énoncé vérifié, un énoncé sans tâche
	r, _ = lireBrut([]byte(brutTest(gitTest, fmt.Sprintf(`{"reg/f@%s":[]}`, autre), enonceTest(dg, depTest(`{"t":1}`)+","+depTest(`{"t":2}`)), enonceTest(dg, ""))))
	e, err = r.construire()
	b, _ = json.Marshal(e)
	if err != nil || !strings.Contains(string(b), `"taches":[{"t":1},{"t":2}]`) || !strings.Contains(string(b), `"taches":[]`) || !strings.Contains(string(b), `"fermetures":{"reg/f@`+autre+`":[]}`) {
		t.Errorf("tâches et fermetures : %s %v", b, err)
	}
	// Rien de vérifié : listes vides, jamais null
	r, _ = lireBrut([]byte(strings.Replace(brutTest(`null`, `null`), `["s"]`, "null", 1)))
	e, err = r.construire()
	b, _ = json.Marshal(e)
	if err != nil || strings.Contains(string(b), "null") {
		t.Errorf("entrée vide : %s %v", b, err)
	}
}

func TestConstruireRefuse(t *testing.T) {
	bon := brutTest(gitTest, `{}`, enonceTest(dg, depTest(`{}`)))
	for nom, s := range map[string]string{
		"autre digest dans l'énoncé":       brutTest(gitTest, `{}`, enonceTest(autre, "")),
		"énoncé sans sujet":                brutTest(gitTest, `{}`, `{}`),
		"énoncé nul":                       brutTest(gitTest, `{}`, `null`),
		"un énoncé bon, un autre étranger": brutTest(gitTest, `{}`, enonceTest(dg, ""), enonceTest(autre, "")),
		"contenu non base64":               brutTest(gitTest, `{}`, enonceTest(dg, `{"name":"pipelineTask","content":"%%"}`)),
		"contenu base64 puis autre chose":  brutTest(gitTest, `{}`, enonceTest(dg, `{"name":"pipelineTask","content":"e30=%%"}`)),
		"contenu vide":                     brutTest(gitTest, `{}`, enonceTest(dg, `{"name":"pipelineTask","content":""}`)),
		"source à url vide":                brutTest(`{"git":{"url":"","revision":"r"}}`, `{}`),
		"image à digest court":             strings.ReplaceAll(brutTest(gitTest, `{}`, enonceTest("sha256:aa", "")), dg, "sha256:aa"),
		"contenu nombre":                   brutTest(gitTest, `{}`, enonceTest(dg, `{"name":"pipelineTask","content":3}`)),
		"contenu nul":                      brutTest(gitTest, `{}`, enonceTest(dg, `{"name":"pipelineTask","content":null}`)),
		"contenu non JSON":                 brutTest(gitTest, `{}`, enonceTest(dg, depTest(`x`))),
		"contenu à deux valeurs":           brutTest(gitTest, `{}`, enonceTest(dg, depTest(`{} {}`))),
		"fermeture d'un autre digest":      brutTest(gitTest, fmt.Sprintf(`{"reg/f@%s":[%s]}`, autre, enonceTest(dg, ""))),
		"fermeture sans digest":            brutTest(gitTest, `{"reg/f":[]}`),
		"source d'un autre genre":          brutTest(`{"hg":{"url":"u","revision":"r"}}`, `{}`),
		"source sans révision":             brutTest(`{"git":{"url":"u"}}`, `{}`),
		"source à révision vide":           brutTest(`{"git":{"url":"u","revision":""}}`, `{}`),
		"source à champ en plus":           brutTest(`{"git":{"url":"u","revision":"r","x":"y"}}`, `{}`),
		"champ inconnu":                    strings.Replace(bon, `"horloge"`, `"x":1,"horloge"`, 1),
		"deux valeurs":                     bon + `{}`,
		"horloge illisible":                strings.Replace(bon, "2026-11-24T12:00:00Z", "hier", 1),
		"image sans digest":                strings.Replace(bon, "@"+dg, "", 1),
		"image à étiquette":                strings.Replace(bon, "app@", "app:v1@", 1),
	} {
		r, err := lireBrut([]byte(s))
		if err == nil {
			_, err = r.construire()
		}
		if err == nil {
			t.Errorf("%s : admis", nom)
		}
	}
	r, err := lireBrut([]byte(bon))
	if err == nil {
		_, err = r.construire()
	}
	if err != nil {
		t.Errorf("témoin : %v", err)
	}
	r, _ = lireBrut([]byte(brutTest(gitTest, `{}`, enonceTest(dg, `{"name":"pipelineTask","content":"%%"}`))))
	if _, err := r.References(); err == nil {
		t.Error("références d'un contenu illisible : admises")
	}
	// Un énoncé collecté n'est pas passé par lireBrut
	if _, err := lireProvenance([]byte(enonceTest(dg, "")+" {}"), dg); err == nil {
		t.Error("énoncé à deux valeurs : admis")
	}
}

func TestReferences(t *testing.T) {
	for nom, u := range map[string]string{"sans schéma": "reg/f", "avec étiquette": "oci://reg/f:v1", "avec digest": "oci://reg/f@" + autre, "majuscules": "oci://reg/F", "option": "oci://--reg /f", "vide": "", "remonte": "oci://reg/f/../g", "point": "oci://reg/./f", "autre chose devant": "docker+oci://reg/f"} {
		tr := fmt.Sprintf(`{"status":{"results":[{"value":{"uri":%q,"digest":%q}}]}}`, u, autre)
		r, _ := lireBrut([]byte(brutTest(gitTest, `{}`, enonceTest(dg, depTest(tr)))))
		if l, err := r.References(); err != nil || len(l) != 0 {
			t.Errorf("%s : %v %v", nom, l, err)
		}
	}
	for _, g := range []string{"sha256:aa", "", autre + "x"} {
		tr := fmt.Sprintf(`{"status":{"results":[{"value":{"uri":"oci://reg/f","digest":%q}}]}}`, g)
		r, _ := lireBrut([]byte(brutTest(gitTest, `{}`, enonceTest(dg, depTest(tr)))))
		if l, err := r.References(); err != nil || len(l) != 0 {
			t.Errorf("digest %q : %v %v", g, l, err)
		}
	}
}

// Faux Kyverno : ce qu'il reçoit (arguments, environnement, entrée) et ce que l'enveloppe fait de son rapport.
func TestJugerBout(t *testing.T) {
	d := t.TempDir()
	ecrire := func(n, s string, m os.FileMode) string {
		f := filepath.Join(d, n)
		if err := os.WriteFile(f, []byte(s), m); err != nil {
			t.Fatal(err)
		}
		return f
	}
	ecrire("codes.json", `{"a-un":{"code":"a.un","niveau":"refus"}}`, 0o600)
	ecrire("a-un.yaml", "x", 0o600)
	bin := ecrire("faux", "#!/bin/sh\necho \"$@\" > "+d+"/args\nenv > "+d+"/env\ncat \"$4\" > "+d+"/recu\n"+
		`echo '{"summary":{"pass":1,"fail":0,"warn":0,"error":0,"skip":0},"results":[{"policy":"a-un","result":"pass","message":"success"}]}'`+"\n", 0o700)
	f := ecrire("b.json", brutTest(gitTest, `{}`, enonceTest(dg, depTest(`{}`))), 0o600)
	t.Setenv("PORTE_ESSAI", "ne doit pas passer")
	v := juger(Options{Kyverno: bin, Politiques: d, Brut: f})
	if v.Verdict != "admis" || v.Image != img || v.Heure.Format("2006-01-02T15:04:05Z") != "2026-11-24T12:00:00Z" || fmt.Sprint(v.Succes) != "[a.un]" {
		t.Fatalf("%+v", v)
	}
	lu := func(n string) string { b, _ := os.ReadFile(filepath.Join(d, n)); return string(b) }
	if a := strings.Fields(lu("args")); len(a) != 7 || a[0] != "apply" || a[1] != filepath.Join(d, "a-un.yaml") || a[2] != "--json" || strings.Join(a[4:], " ") != "--policy-report --output-format json" {
		t.Errorf("arguments : %v", a)
	}
	if strings.Contains(lu("env"), "PORTE_ESSAI") || !strings.Contains(lu("env"), "KUBECONFIG=/dev/null") {
		t.Errorf("environnement : %s", lu("env"))
	}
	if !strings.Contains(lu("recu"), `"taches":[{}]`) || !strings.Contains(lu("recu"), `"horloge":"2026-11-24T12:00:00Z"`) {
		t.Errorf("entrée : %s", lu("recu"))
	}
}

func TestJugerBrut(t *testing.T) {
	d := t.TempDir()
	f := filepath.Join(d, "b.json")
	for n, s := range map[string]string{"b.json": brutTest(gitTest, `{}`, enonceTest(autre, "")), "codes.json": `{"a-un":{"code":"a.un","niveau":"refus"}}`, "a-un.yaml": "x"} {
		if err := os.WriteFile(filepath.Join(d, n), []byte(s), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	if v := juger(Options{Kyverno: "/bin/true", Politiques: d, Brut: f}); v.Verdict != "panne" || !strings.Contains(v.Motif, "sans le sujet") {
		t.Errorf("%+v", v)
	}
	if v := juger(Options{Kyverno: "/bin/true", Politiques: d, Entree: "e", Brut: f}); v.Verdict != "panne" || !strings.Contains(v.Motif, "-brut") {
		t.Errorf("%+v", v)
	}
	if v := juger(Options{Kyverno: "/bin/true", Politiques: d, Brut: filepath.Join(d, "absent")}); v.Verdict != "panne" {
		t.Errorf("%+v", v)
	}
	if _, err := references(filepath.Join(d, "absent")); err == nil {
		t.Error("fichier absent : admis")
	}
	if l, err := references(f); err == nil {
		t.Errorf("énoncé étranger : %v", l)
	}
}

func TestLireScan(t *testing.T) {
	_, dg, _ := strings.Cut(img, "@sha256:")
	bon := `{"digest":"` + dg + `","statements":[{"a":{"n":1.50,"l":[1,{"a":2},{"a":3}]}},null]}`
	e, err := lireScan([]byte(bon), img, "h")
	if err != nil {
		t.Fatal(err)
	}
	b, _ := json.Marshal(e)
	if s := string(b); s != `{"appelant":{"digest":"`+dg+`"},"horloge":"h","statements":[{"a":{"l":[1,{"a":2},{"a":3}],"n":1.50}},null]}` {
		t.Errorf("entrée : %s", s)
	}
	for _, s := range []string{``, `null`, `[]`, `3`, `{}`, bon + `{}`, bon + ` x`, bon[:len(bon)-3], "\ufeff" + bon,
		strings.Replace(bon, `"digest"`, `"Digest"`, 1), strings.Replace(bon, dg, "", 1), strings.Replace(bon, dg, strings.Repeat("1", 64), 1), strings.Replace(bon, `"`+dg+`"`, `3`, 1),
		strings.Replace(bon, `{"digest"`, `{"x":1,"digest"`, 1), strings.Replace(bon, `{"digest"`, `{"digest":"x","digest"`, 1), strings.Replace(bon, `{"a":2}`, `{"a":2,"a":2}`, 1), strings.Replace(bon, `{"a":{`, `{"b":1,"c":2,"b":3,"a":{`, 1),
		`{"digest":"` + dg + `"}`, `{"digest":"` + dg + `","x":[]}`, `{"digest":"` + dg + `","statements":null}`, `{"digest":"` + dg + `","statements":{"a":{}}}`, `{"statements":[]}`} {
		if _, err := lireScan([]byte(s), img, "h"); err == nil {
			t.Errorf("admis : %.200s", s)
		}
	}
	if _, err := lireScan([]byte(`{"digest":"","statements":[]}`), "reg/app", "h"); err == nil {
		t.Error("image sans digest : admise")
	}
}

func TestJugerScan(t *testing.T) {
	d := t.TempDir()
	ecrire := func(n, s string, m os.FileMode) string {
		f := filepath.Join(d, n)
		if err := os.WriteFile(f, []byte(s), m); err != nil {
			t.Fatal(err)
		}
		return f
	}
	ecrire("codes.json", `{"a-un":{"code":"a.un","niveau":"refus"}}`, 0o600)
	ecrire("a-un.yaml", "x", 0o600)
	bin := ecrire("faux", "#!/bin/sh\ncat \"$4\" > "+d+"/recu\n"+
		`echo '{"summary":{"pass":1,"fail":0,"warn":0,"error":0,"skip":0},"results":[{"policy":"a-un","result":"pass","message":"success"}]}'`+"\n", 0o700)
	_, dg, _ := strings.Cut(img, "@sha256:")
	f := ecrire("s.json", `{"digest":"`+dg+`","statements":[{"a":1}]}`, 0o600)
	o := Options{Kyverno: bin, Politiques: d, Image: img, Scan: f}
	avant := time.Now().UTC().Truncate(time.Second)
	v := juger(o)
	if v.Verdict != "admis" || v.Image != img || v.Heure.Before(avant) {
		t.Fatalf("%+v", v)
	}
	if b, _ := os.ReadFile(d + "/recu"); string(b) != `{"appelant":{"digest":"`+dg+`"},"horloge":"`+v.Heure.Format(time.RFC3339)+`","statements":[{"a":1}]}` {
		t.Errorf("entrée : %s", b)
	}
	for nom, x := range map[string]struct {
		f     func(*Options)
		motif string
	}{
		"avec une entrée": {func(o *Options) { o.Entree = f }, "-scan"}, "avec une heure": {func(o *Options) { o.Heure = "2026-11-24T12:00:00Z" }, "-scan"}, "avec une source": {func(o *Options) { o.URL = "u" }, "-scan"},
		"avec une révision": {func(o *Options) { o.Revision = "r" }, "-scan"}, "avec une entrée brute": {func(o *Options) { o.Brut, o.Image = f, "" }, "-brut"},
		"avec cosign": {func(o *Options) { o.Cosign, o.Cle, o.CA = "/bin/true", f, f }, "-cosign"}, "fichier absent": {func(o *Options) { o.Scan = f + "x" }, "no such file"},
		"autre image": {func(o *Options) { o.Image = strings.Split(img, "@")[0] + "@" + autre }, "scan :"}, "illisible": {func(o *Options) { o.Scan = d + "/a-un.yaml" }, "scan :"},
	} {
		y := o
		x.f(&y)
		if v := juger(y); v.Verdict != "panne" || !strings.Contains(v.Motif, x.motif) {
			t.Errorf("%s : %+v", nom, v)
		}
	}
}
