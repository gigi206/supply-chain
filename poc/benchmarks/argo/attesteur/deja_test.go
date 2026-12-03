package main

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"os"
	"testing"
)

// Jalon 1a, passe A : « déjà attesté » se décide par l'invocation, lue dans une charge signée de notre clé, et non par
// l'égalité des octets de l'énoncé (une montée de version de l'attesteur donnait une seconde provenance).

func cleDeTest(t *testing.T) *ecdsa.PrivateKey {
	t.Helper()
	p, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	return p
}

func bundleDeTest(t *testing.T, p *ecdsa.PrivateKey, charge []byte) []byte {
	t.Helper()
	h := sha256.Sum256(pae(charge))
	sig, err := ecdsa.SignASN1(rand.Reader, p, h[:])
	if err != nil {
		t.Fatal(err)
	}
	b, err := assembler(&p.PublicKey, charge, sig)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

// PA8 : la montée réelle 0.1.0 → 0.2.0. L'énoncé 0.1.0 de la capture a (resultats/provenance-captures-a.json, copié en
// testdata/montee), signé de la clé du test, face à l'énoncé que l'attesteur actuel produit pour la même capture, sous la
// configuration de rejouer.sh (cluster argo-l3, dépôt zot.registre.svc:5055/builds/banc).
func TestDejaMontee(t *testing.T) {
	notre := cleDeTest(t)
	ancien, err := os.ReadFile("testdata/montee/provenance-captures-a-0.1.0.json")
	if err != nil {
		t.Fatal(err)
	}
	k := capture(t, "a")
	k.c.Cluster = "argo-l3"
	m := k.c.Modeles["banc-v1"]
	m.DepotImage = "zot.registre.svc:5055/builds/banc"
	k.c.Modeles["banc-v1"] = m
	r, err := Evaluer(k.c, k.wf, k.md, k.pods)
	if err != nil {
		t.Fatal(err)
	}
	charge, _ := json.Marshal(r.Provenance)
	ia, _ := invocation(ancien)
	in, _ := invocation(charge)
	if ia == "" || ia != in {
		t.Fatalf("invocations : %q et %q", ia, in)
	}
	deja, err := dejaAtteste(&notre.PublicKey, [][]byte{bundleDeTest(t, notre, ancien)}, charge)
	if err != nil || !deja {
		t.Fatalf("montée 0.1.0 → 0.2.0 : déjà attesté %v, %v", deja, err)
	}
}

// provenanceDeTest : un énoncé de provenance minimal, de la forme de celui d'Evaluer.
func provenanceDeTest(t *testing.T, uid, attesteur, commit string) []byte {
	t.Helper()
	e := Enonce{typeEnonce, []Sujet{{"registre.banc:5000/builds/banc", map[string]string{"sha256": "aa"}}}, typeProvenance, map[string]any{
		"buildDefinition": map[string]any{"resolvedDependencies": []Descripteur{{"git+https://forgejo.poc.test/workspace/x.git", map[string]string{"gitCommit": commit}}}},
		"runDetails": map[string]any{
			"builder":  map[string]any{"id": "https://supply-chain.example/builders/argo-attesteur@v1", "version": map[string]string{"argoexec": "sha256:bb", "attesteur": attesteur}},
			"metadata": map[string]any{"invocationId": "k8s://banc/builds/workflows/banc-abcde?uid=" + uid},
		},
	}}
	b, err := json.Marshal(e)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func TestDeja(t *testing.T) {
	notre, autre := cleDeTest(t), cleDeTest(t)
	e1 := provenanceDeTest(t, "u1", "0.1.0", "c1")
	signature, _ := json.Marshal(Enonce{typeEnonce, []Sujet{{"registre.banc:5000/builds/banc", map[string]string{"sha256": "aa"}}}, typeSignature, map[string]any{}})
	autreSignature, _ := json.Marshal(Enonce{typeEnonce, []Sujet{{"registre.banc:5000/builds/autre", map[string]string{"sha256": "aa"}}}, typeSignature, map[string]any{}})
	// même invocation, mais sous un autre type d'énoncé ou de prédicat : ne compte pas comme une provenance
	retype := func(cle, valeur string) []byte {
		var m map[string]any
		if err := json.Unmarshal(e1, &m); err != nil {
			t.Fatal(err)
		}
		m[cle] = valeur
		b, _ := json.Marshal(m)
		return b
	}
	for _, x := range []struct {
		nom     string
		bundles [][]byte
		charge  []byte
		deja    bool
		code    string
	}{
		{"même énoncé", [][]byte{bundleDeTest(t, notre, e1)}, e1, true, ""},
		{"même invocation, version de l'attesteur changée", [][]byte{bundleDeTest(t, notre, e1)}, provenanceDeTest(t, "u1", "0.2.0", "c1"), true, ""},
		{"autre invocation au même sujet (construction reproductible)", [][]byte{bundleDeTest(t, notre, e1)}, provenanceDeTest(t, "u2", "0.1.0", "c1"), false, ""},
		{"même énoncé signé d'une autre clé", [][]byte{bundleDeTest(t, autre, e1)}, e1, false, ""},
		{"même invocation, même version, autres octets", [][]byte{bundleDeTest(t, notre, e1)}, provenanceDeTest(t, "u1", "0.1.0", "c2"), false, "divergent"},
		{"même invocation, autre version et autre contenu (montée qui change la forme)", [][]byte{bundleDeTest(t, notre, e1)}, provenanceDeTest(t, "u1", "0.2.0", "c2"), true, ""},
		{"identique après un divergent", [][]byte{bundleDeTest(t, notre, provenanceDeTest(t, "u1", "0.1.0", "c2")), bundleDeTest(t, notre, e1)}, e1, true, ""},
		{"identique avant un divergent", [][]byte{bundleDeTest(t, notre, e1), bundleDeTest(t, notre, provenanceDeTest(t, "u1", "0.1.0", "c2"))}, e1, true, ""},
		{"charge signée illisible, puis le même énoncé", [][]byte{bundleDeTest(t, notre, []byte("pas du JSON")), bundleDeTest(t, notre, e1)}, e1, true, ""},
		{"énoncé de signature identique", [][]byte{bundleDeTest(t, notre, signature)}, signature, true, ""},
		{"énoncé de signature face à une provenance", [][]byte{bundleDeTest(t, notre, e1)}, signature, false, ""},
		{"énoncé de signature d'un autre sujet", [][]byte{bundleDeTest(t, notre, autreSignature)}, signature, false, ""},
		{"même invocation sous un autre type de prédicat", [][]byte{bundleDeTest(t, notre, retype("predicateType", "https://exemple.test/autre"))}, provenanceDeTest(t, "u1", "0.2.0", "c1"), false, ""},
		{"même invocation sous un autre type d'énoncé", [][]byte{bundleDeTest(t, notre, retype("_type", "https://exemple.test/autre"))}, provenanceDeTest(t, "u1", "0.2.0", "c1"), false, ""},
		{"aucun bundle", nil, e1, false, ""},
	} {
		t.Run(x.nom, func(t *testing.T) {
			deja, err := dejaAtteste(&notre.PublicKey, x.bundles, x.charge)
			var rf *Refus
			switch {
			case x.code != "" && (!errors.As(err, &rf) || rf.Code != x.code):
				t.Fatalf("refus %q attendu, obtenu %v", x.code, err)
			case x.code == "" && err != nil:
				t.Fatalf("erreur inattendue : %v", err)
			case deja != x.deja:
				t.Fatalf("déjà attesté : %v, attendu %v", deja, x.deja)
			}
		})
	}
}
