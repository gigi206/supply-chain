package main

import (
	"errors"
	"reflect"
	"testing"
)

// RT6 (jalon 1b de l'ADR 0008) : le corps que crée le rattrapage (rattrapage/testdata/workflow.json, recopié ici sous
// testdata/rattrapage-workflow.json et comparé par essais.sh) est attesté par le banc synthétique sample-app-v1, et
// externalParameters porte sa spec. Sous un nom de 54 caractères (préfixe sample-app-v1), le même corps est refusé.
func TestRattrapageCorps(t *testing.T) {
	var w struct {
		Metadata struct {
			Name      string `json:"name"`
			Namespace string `json:"namespace"`
		} `json:"metadata"`
		Spec map[string]any `json:"spec"`
	}
	if err := lireFichier("testdata/rattrapage-workflow.json", &w); err != nil {
		t.Fatal(err)
	}
	if w.Metadata.Name != "sample-app-"+comSA || w.Metadata.Namespace != "builds-argo" || len(w.Spec) != 2 {
		t.Fatalf("corps du rattrapage : %s/%s, %d clés de spec", w.Metadata.Namespace, w.Metadata.Name, len(w.Spec))
	}
	k := bancSampleAppDe(t, nil, w.Metadata.Name, w.Spec)
	_, o := provenanceDe(t, k)
	ext := o["predicate"].(map[string]any)["buildDefinition"].(map[string]any)["externalParameters"].(map[string]any)
	if !reflect.DeepEqual(ext, map[string]any{"spec": w.Spec}) {
		t.Fatalf("externalParameters : %v", ext)
	}
	long := "sample-app-v1-" + comSA
	k = bancSampleAppDe(t, nil, long, w.Spec)
	r, err := Evaluer(k.c, k.wf, k.md, k.pods)
	var rf *Refus
	if r != nil || !errors.As(err, &rf) || rf.Code != "identite" {
		t.Fatalf("nom de %d caractères : %v", len(long), err)
	}
}
