package main

import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// faux : registre TLS et cosign dont les réponses sont des fichiers. Une réponse absente vaut 404, ou « no matching attestations ».
type faux struct {
	t     *testing.T
	d     string
	s     *httptest.Server
	pages map[string]func(http.ResponseWriter)
	c     *Collecte
	depot string
	ref   string
}

const manifesteFaux = `{"schemaVersion":2}`

func nouveauFaux(t *testing.T) *faux {
	f := &faux{t: t, d: t.TempDir(), pages: map[string]func(http.ResponseWriter){}}
	f.s = httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if p, ok := f.pages[r.URL.Path]; ok {
			p(w)
			return
		}
		w.WriteHeader(http.StatusNotFound)
	}))
	t.Cleanup(f.s.Close)
	ca := f.ecrire("ca.crt", string(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: f.s.Certificate().Raw})))
	// Les arguments sont notés ; la réponse dépend de la sous-commande, de la référence et du type.
	bin := f.ecrire("cosign", "#!/bin/sh\necho \"$@\" >> "+f.d+"/args\nenv > "+f.d+"/env\nt=-; for a in \"$@\"; do [ \"$p\" = --type ] && t=$a; p=$a; r=$a; done\n"+
		"n="+f.d+"/$(printf '%s %s %s' \"$1\" \"$r\" \"$t\" | sha256sum | cut -c1-16)\n"+
		"[ -e $n.out ] && cat $n.out\n[ -e $n.err ] && cat $n.err >&2 || echo 'Error: no matching attestations: rien' >&2\n[ -e $n.code ] && exit $(cat $n.code)\nexit 1\n")
	os.Chmod(bin, 0o700)
	var err error
	if f.c, err = nouvelleCollecte(bin, f.ecrire("cle.pub", "x"), ca, f.d); err != nil {
		t.Fatal(err)
	}
	f.depot = strings.TrimPrefix(f.s.URL, "https://") + "/builds/app"
	f.ref = fmt.Sprintf("%s@sha256:%x", f.depot, sha256.Sum256([]byte(manifesteFaux)))
	f.page("manifests/"+f.digest(), 200, manifesteFaux)
	f.page("referrers/"+f.digest(), 200, `{"manifests":[]}`)
	return f
}

func (f *faux) digest() string { return f.ref[strings.Index(f.ref, "@")+1:] }

func (f *faux) ecrire(n, s string) string {
	p := filepath.Join(f.d, n)
	if err := os.WriteFile(p, []byte(s), 0o600); err != nil {
		f.t.Fatal(err)
	}
	return p
}

func (f *faux) page(chemin string, code int, corps string, entetes ...string) {
	f.pages["/v2/builds/app/"+chemin] = func(w http.ResponseWriter) {
		for i := 0; i+1 < len(entetes); i += 2 {
			w.Header().Set(entetes[i], entetes[i+1])
		}
		w.WriteHeader(code)
		w.Write([]byte(corps))
	}
}

func (f *faux) cosign(sous, ref, typ, out, err string, code int) {
	n := fmt.Sprintf("%x", sha256.Sum256([]byte(sous+" "+ref+" "+typ)))[:16]
	f.ecrire(n+".out", out)
	f.ecrire(n+".err", err)
	f.ecrire(n+".code", fmt.Sprint(code))
}

func enveloppeTest(enonce string) string {
	return fmt.Sprintf(`{"payloadType":"application/vnd.in-toto+json","payload":%q,"signatures":[{"keyid":"k","sig":"s=="}]}`, b64(enonce))
}

func (f *faux) types(ref string, l ...string) {
	f.cosign("verify-attestation", ref, typeAucun, "", "Error: none of the attestations matched the predicate type: "+typeAucun+", found: "+strings.Join(l, ",")+"\nmain.go: error\n", 1)
}

func TestAccessible(t *testing.T) {
	for _, c := range []struct {
		nom  string
		code int
		b    string
		ok   bool
	}{{"présente", 200, manifesteFaux, true}, {"autre contenu", 200, manifesteFaux + " ", false}, {"absente", 404, "", false}, {"absente, corps du bon digest", 404, manifesteFaux, false}, {"erreur", 500, manifesteFaux, false}} {
		f := nouveauFaux(t)
		f.page("manifests/"+f.digest(), c.code, c.b)
		if err := f.c.accessible(context.Background(), f.ref); (err == nil) != c.ok {
			t.Errorf("%s : %v", c.nom, err)
		}
	}
	f := nouveauFaux(t)
	for _, r := range []string{f.depot, f.depot + ":v1", f.depot + "@sha256:aa", "app@" + f.digest(), f.depot + "/../x@" + f.digest(), f.depot + "?x@" + f.digest(), ""} {
		if err := f.c.accessible(context.Background(), r); err == nil || !strings.Contains(err.Error(), "illisible") {
			t.Errorf("référence %q : %v", r, err)
		}
	}
	f.s.Close()
	if f.c.accessible(context.Background(), f.ref) == nil {
		t.Error("registre arrêté : admis")
	}
}

func TestSansBundle(t *testing.T) {
	const r = "referrers/"
	for nom, c := range map[string]struct {
		prep func(*faux)
		ok   bool
	}{
		"aucun":       {func(*faux) {}, true},
		"autre genre": {func(f *faux) { f.page(r+f.digest(), 200, `{"manifests":[{"artifactType":"application/x"}]}`) }, true},
		"bundle": {func(f *faux) {
			f.page(r+f.digest(), 200, `{"manifests":[{"artifactType":"application/vnd.dev.sigstore.bundle.v0.3+json","digest":"sha256:x"}]}`)
		}, false},
		"bundle après un autre": {func(f *faux) {
			f.page(r+f.digest(), 200, `{"manifests":[{"artifactType":"application/x"},{"artifactType":"application/vnd.dev.sigstore.bundle+json;version=0.2"}]}`)
		}, false},
		"plusieurs pages": {func(f *faux) { f.page(r+f.digest(), 200, `{"manifests":[]}`, "Link", `</v2/x>; rel="next"`) }, false},
		"illisible":       {func(f *faux) { f.page(r+f.digest(), 200, `x`) }, false},
		"erreur":          {func(f *faux) { f.page(r+f.digest(), 500, `{"manifests":[]}`) }, false},
		"redirection": {func(f *faux) {
			f.page(r+f.digest(), 302, ``, "Location", f.s.URL+"/v2/builds/app/manifests/"+f.digest())
		}, false},
		"sans l'API, sans repli": {func(f *faux) { f.page(r+f.digest(), 404, ``) }, true},
		"sans l'API, repli présent": {func(f *faux) {
			f.page(r+f.digest(), 404, ``)
			f.page("manifests/"+strings.Replace(f.digest(), ":", "-", 1), 200, `{}`)
		}, false},
		"sans l'API, repli en erreur": {func(f *faux) {
			f.page(r+f.digest(), 404, ``)
			f.page("manifests/"+strings.Replace(f.digest(), ":", "-", 1), 500, `{}`)
		}, false},
		"autre autorité": {func(f *faux) {
			c, err := nouvelleCollecte(f.c.cosign, f.c.cle, autreAutorite(f), f.d)
			if err != nil {
				f.t.Fatal(err)
			}
			f.c = c
		}, false},
	} {
		f := nouveauFaux(t)
		c.prep(f)
		if err := f.c.sansBundle(context.Background(), f.ref); (err == nil) != c.ok {
			t.Errorf("%s : %v", nom, err)
		}
	}
	for nom, s := range map[string]string{"vide": "", "pas un certificat": "x"} {
		f := nouveauFaux(t)
		if _, err := nouvelleCollecte("c", "k", f.ecrire("a", s), f.d); err == nil {
			t.Errorf("autorité %s : admise", nom)
		}
	}
	if _, err := nouvelleCollecte("c", "k", "/absent", "/"); err == nil {
		t.Error("autorité absente : admise")
	}
}

// autreAutorite : un certificat d'autorité valide, qui n'a pas signé celui du registre.
func autreAutorite(f *faux) string {
	b, err := os.ReadFile("testdata/autre-ca.crt")
	if err != nil {
		f.t.Fatal(err)
	}
	return f.ecrire("autre.crt", string(b))
}

func TestSignatures(t *testing.T) {
	bonne := func(f *faux) string {
		return `{"critical":{"identity":{"docker-reference":"r/x"},"image":{"docker-manifest-digest":"` + f.digest() + `"},"type":"cosign container image signature"},"optional":null}`
	}
	for nom, c := range map[string]struct {
		out, err string
		code     int
		attendu  string // "" : panne ; "0", "1"… : nombre
	}{
		"une":                              {"[B]", "Verification for x\n", 0, "1"},
		"deux":                             {"[B,B]", "", 0, "2"},
		"aucune":                           {"", "Error: no signatures found\nmain.go\n", 10, "0"},
		"aucune de cette clé":              {"", "Error: no matching signatures: invalid signature\n", 12, "0"},
		"registre en erreur":               {"", "Error: Get \"https://x\": refused\n", 1, ""},
		"erreur qui cite l'absence":        {"", "Error: Get \"https://no signatures found/\"\n", 1, ""},
		"code 0, vide":                     {"", "", 0, ""},
		"code 0, liste vide":               {"[]", "", 0, ""},
		"code 0, illisible":                {"x", "", 0, ""},
		"échec avec une sortie":            {"[B]", "Error: no signatures found\n", 10, ""},
		"attestation prise pour signature": {`[{"critical":{"image":{"docker-manifest-digest":"DG"},"type":"https://slsa.dev/provenance/v1"}}]`, "", 0, ""},
		"autre digest":                     {`[{"critical":{"image":{"docker-manifest-digest":"sha256:aa"},"type":"cosign container image signature"}}]`, "", 0, ""},
		"référence nombre":                 {`[{"critical":{"identity":{"docker-reference":7},"image":{"docker-manifest-digest":"DG"},"type":"cosign container image signature"}}]`, "", 0, ""},
		"une bonne, une d'un autre type":   {`[B,{"critical":{"image":{"docker-manifest-digest":"DG"},"type":"x"}}]`, "", 0, ""},
	} {
		f := nouveauFaux(t)
		f.cosign("verify", f.ref, "-", strings.NewReplacer("B", bonne(f), "DG", f.digest()).Replace(c.out), c.err, c.code)
		l, note, err := f.c.signatures(context.Background(), f.ref)
		if (err != nil) != (c.attendu == "") || err == nil && fmt.Sprint(len(l)) != c.attendu || (c.attendu == "0") != (note != "") {
			t.Errorf("%s : %v %q %v", nom, l, note, err)
		}
	}
	f := nouveauFaux(t)
	f.cosign("verify", f.ref, "-", "["+bonne(f)+"]", "", 0)
	t.Setenv("PORTE_ESSAI", "ne doit pas passer")
	f.c.signatures(context.Background(), f.ref)
	if b, _ := os.ReadFile(f.d + "/env"); strings.Contains(string(b), "PORTE_ESSAI") || !strings.Contains(string(b), "HOME="+f.d+"\n") || strings.Contains(string(b), "X=1") {
		t.Errorf("environnement : %s", b)
	}
	b, _ := os.ReadFile(f.d + "/args")
	if string(b) != "verify --key "+f.c.cle+" --insecure-ignore-tlog --registry-cacert "+f.c.ca+" --output json "+f.ref+"\n" {
		t.Errorf("arguments : %s", b)
	}
}

func TestAttestations(t *testing.T) {
	const A, B = "https://slsa.dev/provenance/v1", "https://x/y"
	ea, eb := `{"predicateType":"`+A+`"}`, `{"predicateType":"`+B+`"}`
	for nom, c := range map[string]struct {
		prep    func(*faux)
		attendu string // "" : panne
	}{
		"trois, deux types": {func(f *faux) {
			f.types(f.ref, A, B, A)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea)+"\n"+enveloppeTest(ea)+"\n", "", 0)
			f.cosign("verify-attestation", f.ref, B, enveloppeTest(eb)+"\n", "", 0)
		}, "3"},
		"aucune": {func(f *faux) {
			f.cosign("verify-attestation", f.ref, typeAucun, "", "Error: no matching attestations: \n", 1)
		}, "0"},
		"aucune de cette clé": {func(f *faux) {
			f.cosign("verify-attestation", f.ref, typeAucun, "", "Error: no matching attestations: accepted signatures do not match threshold\n", 1)
		}, "0"},
		"registre en erreur": {func(f *faux) {
			f.cosign("verify-attestation", f.ref, typeAucun, "", "Error: Get \"https://x\": refused\n", 1)
		}, ""},
		"erreur sans message":    {func(f *faux) { f.cosign("verify-attestation", f.ref, typeAucun, "", "", 1) }, ""},
		"type impossible réussi": {func(f *faux) { f.cosign("verify-attestation", f.ref, typeAucun, enveloppeTest(ea), "", 0) }, ""},
		"réussi avec la liste": {func(f *faux) {
			f.types(f.ref, A)
			f.cosign("verify-attestation", f.ref, typeAucun, "", "Error: none of the attestations matched the predicate type: "+typeAucun+", found: "+A+"\n", 0)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea), "", 0)
		}, ""},
		"liste au milieu d'une ligne": {func(f *faux) {
			f.cosign("verify-attestation", f.ref, typeAucun, "", "x Error: none of the attestations matched the predicate type: "+typeAucun+", found: "+A+"\n", 1)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea), "", 0)
		}, ""},
		"réussi sans rien": {func(f *faux) {
			f.cosign("verify-attestation", f.ref, typeAucun, "", "Error: no matching attestations: \n", 0)
		}, ""},
		"échec avec une sortie": {func(f *faux) {
			f.cosign("verify-attestation", f.ref, typeAucun, enveloppeTest(ea), "Error: none of the attestations matched the predicate type: "+typeAucun+", found: "+A+"\n", 1)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea), "", 0)
		}, ""},
		"une de moins qu'annoncé": {func(f *faux) {
			f.types(f.ref, A, A)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea)+"\n", "", 0)
		}, ""},
		"une de plus qu'annoncé": {func(f *faux) {
			f.types(f.ref, A)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea)+"\n"+enveloppeTest(ea), "", 0)
		}, ""},
		"un type échoue": {func(f *faux) {
			f.types(f.ref, A, B)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea), "", 0)
		}, ""},
		"un type échoue, sa sortie là": {func(f *faux) {
			f.types(f.ref, A)
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea), "Error: x\n", 1)
		}, ""},
		"type vide": {func(f *faux) {
			f.types(f.ref, A, "")
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea), "", 0)
			f.cosign("verify-attestation", f.ref, "", enveloppeTest(`{"predicateType":""}`), "", 0)
		}, ""},
		"énoncé que cosign ne lit pas": {func(f *faux) {
			f.cosign("verify-attestation", f.ref, typeAucun, "", "Error: converting to consumable policy validation: x\n", 1)
		}, ""},
		"type à virgule": {func(f *faux) {
			f.types(f.ref, "a,b")
			f.cosign("verify-attestation", f.ref, "a,b", enveloppeTest(`{"predicateType":"a,b"}`), "", 0)
		}, ""},
		"énoncé d'un autre type": {func(f *faux) { f.types(f.ref, A); f.cosign("verify-attestation", f.ref, A, enveloppeTest(eb), "", 0) }, ""},
		"énoncé illisible":       {func(f *faux) { f.types(f.ref, A); f.cosign("verify-attestation", f.ref, A, enveloppeTest(`x`), "", 0) }, ""},
		"ligne illisible":        {func(f *faux) { f.types(f.ref, A); f.cosign("verify-attestation", f.ref, A, "x", "", 0) }, ""},
		"autre payloadType": {func(f *faux) {
			f.types(f.ref, A)
			f.cosign("verify-attestation", f.ref, A, strings.Replace(enveloppeTest(ea), "in-toto", "x", 1), "", 0)
		}, ""},
		"sans signature": {func(f *faux) {
			f.types(f.ref, A)
			f.cosign("verify-attestation", f.ref, A, strings.Replace(enveloppeTest(ea), `{"keyid":"k","sig":"s=="}`, "", 1), "", 0)
		}, ""},
		"base64 puis autre chose": {func(f *faux) {
			f.types(f.ref, A)
			f.cosign("verify-attestation", f.ref, A, strings.Replace(enveloppeTest(ea), `","signatures`, `%%","signatures`, 1), "", 0)
		}, ""},
	} {
		f := nouveauFaux(t)
		c.prep(f)
		l, note, err := f.c.attestations(context.Background(), f.ref)
		if (err != nil) != (c.attendu == "") || err == nil && fmt.Sprint(len(l)) != c.attendu || (c.attendu == "0") != (note != "") {
			t.Errorf("%s : %d %q %v", nom, len(l), note, err)
		}
	}
	// Tous les appels, sans le contrôle des sujets de cosign ; celui des signatures d'image le garde
	f := nouveauFaux(t)
	f.types(f.ref, A)
	f.cosign("verify-attestation", f.ref, A, enveloppeTest(ea), "", 0)
	f.c.attestations(context.Background(), f.ref)
	f.c.signatures(context.Background(), f.ref)
	b, _ := os.ReadFile(f.d + "/args")
	l := strings.Split(strings.TrimSpace(string(b)), "\n")
	for i, x := range l {
		if strings.HasPrefix(x, "verify-attestation ") != strings.Contains(x, " --check-claims=false ") || len(l) != 3 || strings.HasPrefix(l[2], "verify-a") || i < 2 != strings.HasPrefix(x, "verify-a") {
			t.Errorf("appels : %q", l)
		}
	}
	// cosign absent
	f = nouveauFaux(t)
	f.c.cosign = "/absent"
	if _, _, err := f.c.attestations(context.Background(), f.ref); err == nil {
		t.Error("cosign absent : admis")
	}
	if _, _, err := f.c.signatures(context.Background(), f.ref); err == nil {
		t.Error("cosign absent : admis")
	}
}

// Chaque champ des structures d'in-toto : une valeur qui n'y entre pas est une panne, quelle que soit la casse de sa clé.
func TestLectureV1(t *testing.T) {
	const avant, rd = `{"_type":"x","predicateType":"https://slsa.dev/provenance/v1",`, `"predicate":{"runDetails":{`
	for _, x := range []struct {
		enonce string
		bon    bool
	}{
		{avant + `"subject":[{"name":"a","digest":{"sha256":"b"}}],"predicate":{"buildDefinition":{"buildType":"x","externalParameters":{},"internalParameters":[],"resolvedDependencies":[{"uri":"a","name":"b","downloadLocation":"c","mediaType":"d","digest":{"a":"b"},"content":"eA==","annotations":{"a":1}}]},"runDetails":{"builder":{"id":"x","version":{"a":"1","b":null},"builderDependencies":[]},"metadata":{"invocationId":"i","startedOn":"2026-11-24T13:00:00Z","finishedOn":null},"byproducts":[{"content":"eA==\n"}]}}}`, true},
		{avant + `"zut":3}`, true},
		{avant + rd + `"BYPRODUCTS":[]}}}`, true},
		{avant + `"_TYPE":3}`, false},
		{avant + `"subject":{}}`, false},
		{avant + `"subject":[{"name":3}]}`, false},
		{avant + `"subject":[{"digest":{"a":3}}]}`, false},
		{avant + `"predicate":3}`, false},
		{avant + `"Predicate":3}`, false},
		{avant + `"predicate":{"buildDefinition":{"buildType":3}}}`, false},
		{avant + `"predicate":{"buildDefinition":{"resolvedDependencies":{}}}}`, false},
		{avant + `"predicate":{"buildDefinition":{"resolvedDependencies":[{"content":"%%"}]}}}`, false},
		{avant + rd + `"byproducts":[{"content":"-_-_"}]}}}`, false},
		{avant + rd + `"byproducts":[{"content":"eA"}]}}}`, false},
		{avant + rd + `"byproducts":[{"Content":3}]}}}`, false},
		{avant + rd + `"byproducts":[{"uri":3}]}}}`, false},
		{avant + rd + `"byproducts":[{"name":3}]}}}`, false},
		{avant + rd + `"byproducts":[{"downloadLocation":3}]}}}`, false},
		{avant + rd + `"byproducts":[{"mediaType":3}]}}}`, false},
		{avant + rd + `"byproducts":[{"digest":{"a":3}}]}}}`, false},
		{avant + rd + `"byproducts":[{"annotations":[]}]}}}`, false},
		{avant + rd + `"BYPRODUCTS":3}}}`, false},
		{avant + rd + `"builder":{"id":3}}}}`, false},
		{avant + rd + `"builder":{"version":{"a":1}}}}}`, false},
		{avant + rd + `"builder":{"builderDependencies":[{"content":"%%"}]}}}}`, false},
		{avant + rd + `"metadata":{"invocationID":3}}}}`, false},
		{avant + rd + `"metadata":{"startedOn":"x"}}}}`, false},
		{avant + rd + `"metadata":{"finishedOn":"x"}}}}`, false},
		// Même type pour cosign (sans la casse) et pour les règles (clé exacte)
		{`{"predicateType":"https://x/y","PredicateType":"https://slsa.dev/provenance/v1"}`, false},
		{`{"PredicateType":"https://slsa.dev/provenance/v1"}`, false},
		{`{"predicateType":"https://slsa.dev/provenance/v1"} {}`, false},
	} {
		if _, err := enveloppe([]byte(enveloppeTest(x.enonce)), typeV1); (err == nil) != x.bon {
			t.Errorf("%s : %v", x.enonce, err)
		}
	}
	// Un autre type n'est pas décodé ainsi
	if _, err := enveloppe([]byte(enveloppeTest(`{"predicateType":"https://x/y","predicate":3}`)), "https://x/y"); err != nil {
		t.Error(err)
	}
	if _, err := enveloppe([]byte(enveloppeTest(`{"predicateType":"https://x/y"} {}`)), "https://x/y"); err == nil {
		t.Error("énoncé d'un autre type à deux valeurs : admis")
	}
}

func TestCollecter(t *testing.T) {
	const A = "https://slsa.dev/provenance/v1"
	f := nouveauFaux(t)
	fer := f.depot + "@" + autre
	sans := f.depot + "@sha256:" + strings.Repeat("c", 64)
	for _, x := range []string{autre, "sha256:" + strings.Repeat("c", 64)} {
		f.page("referrers/"+x, 200, `{"manifests":[]}`)
	}
	tr := fmt.Sprintf(`{"status":{"results":[{"value":{"uri":"oci://%s","digest":%q}},{"value":{"uri":"oci://%s","digest":"sha256:%s"}}]}}`, f.depot, autre, f.depot, strings.Repeat("c", 64))
	enonce := strings.Replace(enonceTest(f.digest(), depTest(tr)), `{"subject"`, `{"predicateType":"`+A+`","subject"`, 1)
	enonceF := strings.Replace(enonceTest(autre, ""), `{"subject"`, `{"predicateType":"`+A+`","subject"`, 1)
	f.cosign("verify", f.ref, "-", `[{"critical":{"identity":{"docker-reference":"r/x"},"image":{"docker-manifest-digest":"`+f.digest()+`"},"type":"cosign container image signature"}}]`, "", 0)
	f.types(f.ref, A)
	f.cosign("verify-attestation", f.ref, A, enveloppeTest(enonce), "", 0)
	f.types(fer, A)
	f.cosign("verify-attestation", fer, A, enveloppeTest(enonceF), "", 0)
	src := map[string]map[string]string{"git": {"url": "u", "revision": "r"}}
	r, vues, notes, err := f.c.collecter(context.Background(), f.ref, src, "2026-11-24T12:00:00Z")
	if err != nil {
		t.Fatal(err)
	}
	if len(r.Enonces) != 1 || string(r.Enonces[0]) != enonce || len(r.Fermetures) != 1 || len(r.Fermetures[fer]) != 1 || len(r.Signatures) != 1 || r.Signatures[0] != "r/x@"+f.digest() || r.Appelant.Image != f.ref ||
		len(vues) != 1 || vues[0].PredicateType != A || vues[0].Signatures[0].Sig != "s==" || len(notes) != 1 || !strings.HasPrefix(notes[0], sans) {
		t.Errorf("%+v %v %v", r, vues, notes)
	}
	// Forme lue par le contrôle d'horodatage : champs dans cet ordre, sans espace
	if b, _ := json.Marshal(vues); string(b) != `[{"predicateType":"`+A+`","signatures":[{"keyid":"k","sig":"s=="}]}]` {
		t.Errorf("attestations : %s", b)
	}
	// Chaque étape en échec arrête tout
	for nom, casse := range map[string]func(){
		"image absente": func() { f.page("manifests/"+f.digest(), 404, "") },
		"bundle de l'image": func() {
			f.page("referrers/"+f.digest(), 200, `{"manifests":[{"artifactType":"application/vnd.dev.sigstore.bundle.v0.3+json"}]}`)
		},
		"bundle d'une fermeture": func() {
			f.page("referrers/"+autre, 200, `{"manifests":[{"artifactType":"application/vnd.dev.sigstore.bundle.v0.3+json"}]}`)
		},
		"signature illisible":   func() { f.cosign("verify", f.ref, "-", "x", "", 0) },
		"attestation illisible": func() { f.cosign("verify-attestation", f.ref, A, "x", "", 0) },
		"fermeture illisible":   func() { f.cosign("verify-attestation", fer, A, "x", "", 0) },
		"contenu illisible": func() {
			f.cosign("verify-attestation", f.ref, A, enveloppeTest(strings.Replace(enonce, b64(tr), "%%", 1)), "", 0)
		},
	} {
		p := map[string]func(http.ResponseWriter){}
		for k, v := range f.pages {
			p[k] = v
		}
		avant := map[string][]byte{}
		l, _ := filepath.Glob(f.d + "/*.*")
		for _, n := range l {
			avant[n], _ = os.ReadFile(n)
		}
		casse()
		if _, _, _, err := f.c.collecter(context.Background(), f.ref, src, "2026-11-24T12:00:00Z"); err == nil {
			t.Errorf("%s : admis", nom)
		}
		f.pages = p
		for n, b := range avant {
			os.WriteFile(n, b, 0o600)
		}
	}
	// Trop de références
	res := []string{}
	for i := 0; i <= maxReferences; i++ {
		res = append(res, fmt.Sprintf(`{"value":{"uri":"oci://%s","digest":"sha256:%064x"}}`, f.depot, i))
	}
	f.cosign("verify-attestation", f.ref, A, enveloppeTest(strings.Replace(enonceTest(f.digest(), depTest(`{"status":{"results":[`+strings.Join(res, ",")+`]}}`)), `{"subject"`, `{"predicateType":"`+A+`","subject"`, 1)), "", 0)
	if _, _, _, err := f.c.collecter(context.Background(), f.ref, src, "2026-11-24T12:00:00Z"); err == nil || !strings.Contains(err.Error(), "au plus") {
		t.Errorf("références : %v", err)
	}
}

func TestJugerCollecte(t *testing.T) {
	const A = "https://slsa.dev/provenance/v1"
	f := nouveauFaux(t)
	f.ecrire("codes.json", `{"a-un":{"code":"a.un","niveau":"refus"}}`)
	f.ecrire("a-un.yaml", "x")
	kyv := f.ecrire("faux-kyverno", "#!/bin/sh\ncat \"$4\" > "+f.d+"/recu\necho '{\"summary\":{\"pass\":1,\"fail\":0,\"warn\":0,\"error\":0,\"skip\":0},\"results\":[{\"policy\":\"a-un\",\"result\":\"pass\",\"message\":\"success\"}]}'\n")
	os.Chmod(kyv, 0o700)
	f.types(f.ref, A)
	f.cosign("verify-attestation", f.ref, A, enveloppeTest(strings.Replace(enonceTest(f.digest(), ""), `{"subject"`, `{"predicateType":"`+A+`","subject"`, 1)), "", 0)
	f.cosign("verify", f.ref, "-", "", "Error: no signatures found\n", 10)
	o := Options{Kyverno: kyv, Politiques: f.d, Image: f.ref, Cosign: f.c.cosign, Cle: f.c.cle, CA: f.c.ca, URL: "u", Revision: "r"}
	avant := time.Now().UTC().Truncate(time.Second)
	v := juger(o)
	if v.Verdict != "admis" || v.Image != f.ref || len(v.Attestations) != 1 || v.Heure.Before(avant) || len(v.Alertes) != 1 || !strings.Contains(v.Alertes[0], "no signatures found") {
		t.Fatalf("%+v", v)
	}
	h := func(s string) string { return fmt.Sprintf("sha256:%x", sha256.Sum256([]byte(s))) }
	cos, _ := os.ReadFile(f.c.cosign)
	if b, _ := os.ReadFile(kyv); v.Juge.Kyverno != h(string(b)) || v.Juge.Cosign != h(string(cos)) || v.Juge.Politiques != h(h("x")+"  a-un.yaml\n"+h(`{"a-un":{"code":"a.un","niveau":"refus"}}`)+"  codes.json\n") || v.Juge.Reglages != "" {
		t.Errorf("juge : %+v", v.Juge)
	}
	b, _ := os.ReadFile(f.d + "/recu")
	var e entree
	if err := json.Unmarshal(b, &e); err != nil || e.Horloge != v.Heure.Format(time.RFC3339) || e.Appelant.Source["git"]["url"] != "u" || e.Appelant.Source["git"]["revision"] != "r" || len(e.Signatures) != 0 {
		t.Errorf("entrée : %s %v", b, err)
	}
	// Rien de vérifié : jugé quand même, et dit
	f.cosign("verify-attestation", f.ref, typeAucun, "", "Error: no matching attestations: \n", 1)
	if v := juger(o); len(v.Alertes) != 2 || !strings.Contains(v.Alertes[1], "attestations de l'image : Error: no matching attestations") || len(v.Attestations) != 0 {
		t.Errorf("aucune attestation : %+v", v)
	}
	f.types(f.ref, A)
	o.Reglages = f.ecrire("reglages.json", `{}`)
	if v := juger(o); v.Verdict != "admis" || v.Juge.Reglages != h(`{}`) {
		t.Errorf("réglages : %+v", v)
	}
	o.Reglages = ""
	sansSource := o
	sansSource.URL, sansSource.Revision = "", ""
	if v := juger(sansSource); v.Verdict != "admis" {
		t.Errorf("sans source : %+v", v)
	}
	for nom, x := range map[string]func(*Options){
		"sans cosign": func(o *Options) { o.Cosign = "" }, "sans clé": func(o *Options) { o.Cle = "" }, "sans autorité": func(o *Options) { o.CA = "" }, "avec une entrée": func(o *Options) { o.Entree = f.d + "/recu" },
		"avec une entrée brute": func(o *Options) { o.Brut = "b" }, "avec une heure": func(o *Options) { o.Heure = "2026-11-24T12:00:00Z" }, "url sans révision": func(o *Options) { o.Revision = "" }, "révision sans url": func(o *Options) { o.URL = "" },
		"autorité illisible": func(o *Options) { o.CA = f.d + "/codes.json" }, "autre image": func(o *Options) { o.Image = f.depot + "@" + autre }, "image sans digest": func(o *Options) { o.Image = f.depot }, "réglages absents": func(o *Options) { o.Reglages = "/absent" },
		"kyverno absent": func(o *Options) { o.Kyverno = "/absent" }, "politiques absentes": func(o *Options) { o.Politiques = "/absent" },
	} {
		y := o
		x(&y)
		if v := juger(y); v.Verdict != "panne" || v.Motif == "" {
			t.Errorf("%s : %+v", nom, v)
		}
	}
	if v := juger(Options{Kyverno: kyv, Politiques: f.d, Brut: "b", URL: "u"}); v.Verdict != "panne" {
		t.Errorf("entrée brute et source : %+v", v)
	}
}
