package main

import (
	"context"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"os"
	"strings"
	"testing"
)

// TestZot : le client de registre face à un vrai Zot (essais-cosign.sh). Sauté sans ARGO_BANC_ZOT.
// Image a : signature et provenance, par passage (deux fois). Image b : provenance seule (constat du banc C).
func TestZot(t *testing.T) {
	zot, dir := os.Getenv("ARGO_BANC_ZOT"), os.Getenv("ARGO_BANC_DIR")
	if zot == "" || dir == "" {
		t.Skip("ARGO_BANC_ZOT absent")
	}
	ctx := context.Background()
	m := monter(t)
	depot := zot + "/builds/banc"
	cm := m.k.c.Modeles["banc-v1"]
	cm.DepotImage = depot
	m.k.c.Modeles["banc-v1"] = cm
	pousser := func(contenu string) string {
		vide, err1 := m.a.r.blob(ctx, depot, []byte("{}"))
		l, err2 := m.a.r.blob(ctx, depot, []byte(contenu))
		if err1 != nil || err2 != nil {
			t.Fatal(err1, err2)
		}
		b, _ := json.Marshal(map[string]any{"schemaVersion": 2, "mediaType": typeManifeste, "artifactType": "application/octet-stream",
			"config": descOCI{MediaType: typeVide, Digest: vide, Size: 2},
			"layers": []descOCI{{MediaType: "application/octet-stream", Digest: l, Size: int64(len(contenu))}}})
		d := "sha256:" + sha(b)
		st, _, _, err := m.a.r.appel(ctx, "PUT", m.a.r.url(depot, "/manifests/"+d), map[string]string{"Content-Type": typeManifeste}, b)
		if err != nil || st != 201 {
			t.Fatal(st, err)
		}
		return d
	}
	a, b, c1, c2, d := pousser("a"), pousser("b"), pousser("c1"), pousser("c2"), pousser("d")
	fin := func(d string) { m.k.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = d }

	fin(a)
	for range 2 {
		if err := m.a.passage(ctx); err != nil {
			t.Fatal(err)
		}
	}
	fin(b)
	k, err := Evaluer(m.k.c, m.k.wf, m.k.md, m.k.pods)
	if err != nil {
		t.Fatal(err)
	}
	charge, _ := json.Marshal(k.Provenance)
	sig, _ := m.cl.Signer(ctx, pae(charge))
	bd, err := assembler(&m.cl.k.PublicKey, charge, sig)
	if err != nil {
		t.Fatal(err)
	}
	img, err := m.a.r.Image(ctx, depot, b)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := m.a.r.Publier(ctx, depot, img, typeProvenance, m.k.wf.Status.FinishedAt, bd); err != nil {
		t.Fatal(err)
	}
	// PR12 : deux provenances de notre clé sur le même digest, l'une d'un autre commit, dans les deux ordres.
	provenance := func(digest, commit string) {
		x := base(t)
		x.c = m.k.c
		x.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = digest
		for _, s := range []map[string]any{x.wf.Spec, x.wf.Status.Stocke} {
			s["arguments"].(map[string]any)["parameters"].([]any)[1].(map[string]any)["value"] = commit
		}
		x.main(0).Env[1].Value = commit
		k, err := Evaluer(x.c, x.wf, x.md, x.pods)
		if err != nil {
			t.Fatal(err)
		}
		charge, _ := json.Marshal(k.Provenance)
		sig, _ := m.cl.Signer(ctx, pae(charge))
		bd, err := assembler(&m.cl.k.PublicKey, charge, sig)
		if err != nil {
			t.Fatal(err)
		}
		img, err := m.a.r.Image(ctx, depot, digest)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := m.a.r.Publier(ctx, depot, img, typeProvenance, x.wf.Status.FinishedAt, bd); err != nil {
			t.Fatal(err)
		}
	}
	autre := strings.Repeat("0", 40)
	provenance(c1, comV)
	provenance(c1, autre)
	provenance(c2, autre)
	provenance(c2, comV)
	der, _ := x509.MarshalPKIXPublicKey(&m.cl.k.PublicKey)
	ecrire := func(n string, c []byte) {
		if err := os.WriteFile(dir+"/"+n, c, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	ecrire("cle.pub", pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: der}))
	ecrire("image-a", []byte(depot+"@"+a))
	ecrire("image-b", []byte(depot+"@"+b))
	ecrire("image-c1", []byte(depot+"@"+c1))
	ecrire("image-c2", []byte(depot+"@"+c2))
	ecrire("image-d", []byte(depot+"@"+d))
	ecrire("provenance-b.bundle", bd)
	ecrire("digest-b", []byte(strings.TrimPrefix(b, "sha256:")))
}

// TestExporter : objets du cas intègre, pour la commande « enonce » (essais-cosign.sh). Sauté sans ARGO_BANC_EXPORT.
func TestExporter(t *testing.T) {
	dir := os.Getenv("ARGO_BANC_EXPORT")
	if dir == "" {
		t.Skip("ARGO_BANC_EXPORT absent")
	}
	k := base(t)
	for n, v := range map[string]any{"config": k.c, "workflow": k.wf, "modele": k.md, "pods": listePods{k.pods}} {
		b, err := json.Marshal(v)
		if err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(dir+"/"+n+".json", b, 0o600); err != nil {
			t.Fatal(err)
		}
	}
}
