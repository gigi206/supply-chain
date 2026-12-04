package main

import (
	"bytes"
	"encoding/json"
	"os"
	"testing"
)

// Jalon 1c de l'ADR 0008, passe A : les quatre pods du banc sample-app-v1, sous le nom que crée le rattrapage, forment la
// seule source de pods pour les règles natives (admission/cas.py, mode service) et, en passe B, pour Kyverno. Écrits par
// ECRIRE_PODS=1 ; sinon comparés au fichier, octet pour octet. Le banc les atteste d'abord.
func TestPodsSampleAppExport(t *testing.T) {
	const f = "testdata/sample-app-pods.json"
	k := bancSampleAppDe(t, nil, "sample-app-"+comSA, nil)
	if _, err := Evaluer(k.c, k.wf, k.md, k.pods); err != nil {
		t.Fatal(err)
	}
	b, err := json.MarshalIndent(k.pods, "", "  ")
	if err != nil {
		t.Fatal(err)
	}
	b = append(b, '\n')
	if os.Getenv("ECRIRE_PODS") == "1" {
		if err := os.WriteFile(f, b, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	lu, err := os.ReadFile(f)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(lu, b) {
		t.Fatalf("%s diffère des pods du banc (relancer avec ECRIRE_PODS=1 après relecture)", f)
	}
}
