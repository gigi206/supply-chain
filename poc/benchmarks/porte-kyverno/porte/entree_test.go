package main

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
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
	// Rien de vérifié : listes vides, jamais null
	r, _ = lireBrut([]byte(brutTest(`null`, `null`)))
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
}

func TestReferences(t *testing.T) {
	for nom, u := range map[string]string{"sans schéma": "reg/f", "avec étiquette": "oci://reg/f:v1", "avec digest": "oci://reg/f@" + autre, "majuscules": "oci://reg/F", "option": "oci://--reg /f", "vide": ""} {
		tr := fmt.Sprintf(`{"status":{"results":[{"value":{"uri":%q,"digest":%q}}]}}`, u, autre)
		r, _ := lireBrut([]byte(brutTest(gitTest, `{}`, enonceTest(dg, depTest(tr)))))
		if l, err := r.References(); err != nil || len(l) != 0 {
			t.Errorf("%s : %v %v", nom, l, err)
		}
	}
}

func TestJugerBrut(t *testing.T) {
	d := t.TempDir()
	f := filepath.Join(d, "b.json")
	if err := os.WriteFile(f, []byte(brutTest(gitTest, `{}`, enonceTest(autre, ""))), 0o600); err != nil {
		t.Fatal(err)
	}
	if v := juger("/bin/true", d, "", "", "", "", f); v.Verdict != "panne" || !strings.Contains(v.Motif, "sans le sujet") {
		t.Errorf("%+v", v)
	}
	if v := juger("/bin/true", d, "e", "", "", "", f); v.Verdict != "panne" || !strings.Contains(v.Motif, "-brut") {
		t.Errorf("%+v", v)
	}
	if v := juger("/bin/true", d, "", "", "", "", filepath.Join(d, "absent")); v.Verdict != "panne" {
		t.Errorf("%+v", v)
	}
	if _, err := references(filepath.Join(d, "absent")); err == nil {
		t.Error("fichier absent : admis")
	}
	if l, err := references(f); err == nil {
		t.Errorf("énoncé étranger : %v", l)
	}
}
