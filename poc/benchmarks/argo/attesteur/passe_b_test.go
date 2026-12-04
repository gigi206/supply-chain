package main

import (
	"encoding/json"
	"errors"
	"os"
	"slices"
	"sort"
	"strings"
	"testing"
)

// Jalon 1a, passe B, PB1 et PB2 : écrits avant le code, sur le banc synthétique (pods 0 preparer, 1 construire, 2 publier).
// Sur le code de d052e2aa, les trois premiers cas sont attestés : PB1 (resultats/1a-passe-b-avant.log).
func TestPasseBPods(t *testing.T) {
	secret := func(nom, cle string) map[string]any {
		return map[string]any{"name": nom, "secret": map[string]any{"secretName": cle, "defaultMode": 420}}
	}
	avecSecret := func(k *cas) {
		m := k.c.Modeles["banc-v1"]
		m.Secret = &ConfigSecret{"zot", "zot-argo"}
		k.c.Modeles["banc-v1"] = m
	}
	publier := func(v map[string]any) func(*cas) {
		return func(k *cas) { k.pods[2].Spec.Volumes = append(k.pods[2].Spec.Volumes, v) }
	}
	l := []struct {
		nom, code string
		f         func(*cas)
	}{
		{"variable du gabarit absente de main", "pod-env", func(k *cas) {
			m := k.main(0)
			m.Env = slices.DeleteFunc(m.Env, func(v Variable) bool { return v.Name == "DEPOT" })
		}},
		{"Secret hors publication, monté par wait seul", "pod-secret", func(k *cas) {
			avecSecret(k)
			p := &k.pods[0]
			p.Spec.Volumes = append(p.Spec.Volumes, secret("zot", "zot-argo"))
			w := &p.Spec.Containers[0]
			w.VolumeMounts = append(w.VolumeMounts, Montage{Name: "zot", MountPath: "/mainctrfs/etc/zot", ReadOnly: true})
		}},
		{"source secret d'un volume projeté", "pod-secret", func(k *cas) {
			p := &k.pods[1]
			p.Spec.Volumes = append(p.Spec.Volumes, map[string]any{"name": "x", "projected": map[string]any{"sources": []any{
				map[string]any{"serviceAccountToken": map[string]any{"path": "token"}},
				map[string]any{"secret": map[string]any{"name": "zot-argo"}}}}})
		}},
		// PB2
		{"variable en double dans main", "pod-env", func(k *cas) { m := k.main(0); m.Env = append(m.Env, m.Env[0]) }},
		{"publication, Secret configuré (defaultMode ajouté)", "", func(k *cas) { avecSecret(k); publier(secret("zot", "zot-argo"))(k) }},
		{"publication, autre secretName", "pod-secret", func(k *cas) { avecSecret(k); publier(secret("zot", "zot-images"))(k) }},
		{"publication, autre nom de volume", "pod-secret", func(k *cas) { avecSecret(k); publier(secret("zot2", "zot-argo"))(k) }},
		{"publication, secret illisible", "pod-secret", func(k *cas) { avecSecret(k); publier(map[string]any{"name": "zot", "secret": "zot-argo"})(k) }},
		{"publication, Secret sans configuration", "pod-secret", publier(secret("zot", "zot-argo"))},
		{"volume projeté sans source secret", "", func(k *cas) {
			k.pods[1].Spec.Volumes = append(k.pods[1].Spec.Volumes, map[string]any{"name": "x", "projected": map[string]any{"sources": []any{
				map[string]any{"serviceAccountToken": map[string]any{"path": "token"}}, map[string]any{"configMap": map[string]any{"name": "c"}}}}})
		}},
	}
	for _, x := range l {
		t.Run(x.nom, func(t *testing.T) {
			k := base(t)
			x.f(k)
			r, err := Evaluer(k.c, k.wf, k.md, k.pods)
			if x.code == "" {
				if err != nil {
					t.Fatalf("admis attendu : %v", err)
				}
				return
			}
			var rf *Refus
			if r != nil || !errors.As(err, &rf) || rf.Code != x.code {
				t.Fatalf("attendu %s, obtenu %v", x.code, err)
			}
		})
	}
}

const (
	depotSA    = "https://sc-stockage.poc.test:3000/workspace/sample-app.git"
	comSA      = "6391fd437f26696847041be3226bbbf633f55a2f"
	fermeture  = "sc-stockage.poc.test:5000/builds/fermetures/sample-app@sha256:74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd"
	webDist    = "sc-stockage.poc.test:5000/entrees/sample-app/web-dist@sha256:47f72275aa786c3c2d4393d7601e118fb2b1a17d928dca477f6dac89eb852bcb"
	builderGo  = "sc-stockage.poc.test:5000/plateforme/builder-go-voie-d@sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7"
	buildkitSA = "sc-stockage.poc.test:5000/amont/moby/buildkit@sha256:ace6811c21334fa502644b9711e0ea48e8539c5c2a843c2325dfb7b987ab260b"
	outilsSA   = "sc-stockage.poc.test:5000/plateforme/outils-horodatage@sha256:c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0"
)

func configSampleApp(d string) ConfigModele {
	m := ConfigModele{SpecSha256: d, DepotImage: "sc-stockage.poc.test:5000/argo/sample-app", Publication: "publier",
		Parametres: map[string]string{"depot": `https://sc-stockage\.poc\.test:3000/workspace/sample-app\.git`, "commit": `[0-9a-f]{40}`},
		Etapes: map[string]ConfigEtape{"sources": {}, "entrees": {Entrees: []string{"FERMETURE", "WEB_DIST", "BUILDER"}},
			"construire": {RuntimeClass: "kata", Privilegie: true}, "publier": {}},
		Secret: &ConfigSecret{"zot", "zot-argo"}}
	m.Source.Depot, m.Source.Commit = "depot", "commit"
	return m
}

// bancSampleApp : modeles/sample-app-v1.yaml (testdata/sample-app-v1.json), objets écrits d'après le code d'Argo v4.1.6 et
// les captures : main tiré du gabarit, wait et init de l'exécuteur, volumes d'Argo, du gabarit (createVolumes) et ceux montés.
// retouche : appliquée au modèle avant tout le reste (digest, spec figée et pods en suivent).
func bancSampleApp(t *testing.T, retouche func(*Modele)) *cas {
	t.Helper()
	return bancSampleAppDe(t, retouche, "sample-app-6391fd43", nil)
}

// bancSampleAppDe : le même banc, avec le nom du Workflow et, si spec n'est pas nil, la spec soumise (jalon 1b : corps du
// rattrapage). Les paramètres de la spec figée suivent ceux de la spec soumise.
func bancSampleAppDe(t *testing.T, retouche func(*Modele), wfn string, spec map[string]any) *cas {
	t.Helper()
	k := &cas{md: &Modele{}, wf: &Workflow{}}
	if err := lireFichier("testdata/sample-app-v1.json", k.md); err != nil {
		t.Fatal(err)
	}
	if retouche != nil {
		retouche(k.md)
	}
	d, err := digestSpec(k.md.Spec)
	if err != nil {
		t.Fatal(err)
	}
	k.c = &Config{Constructeur: "https://supply-chain.example/builders/argo-attesteur@v1", TypeConstruction: "https://supply-chain.example/buildtypes/argo-workflow/v1",
		Cluster: "rke2", Espace: "builds-argo", VersionArgo: "v4.1.6", ImageExecuteur: execV, CompteBuild: "build",
		Modeles: map[string]ConfigModele{"sample-app-v1": configSampleApp(d)}}
	if err := k.c.preparer(); err != nil {
		t.Fatal(err)
	}
	params := []any{map[string]any{"name": "depot", "value": depotSA}, map[string]any{"name": "commit", "value": comSA}}
	if spec == nil {
		spec = map[string]any{"workflowTemplateRef": map[string]any{"name": "sample-app-v1"}, "arguments": map[string]any{"parameters": params}}
	} else if a, ok := spec["arguments"].(map[string]any); ok {
		params, _ = a["parameters"].([]any)
	}
	k.wf.APIVersion, k.wf.Kind = "argoproj.io/v1alpha1", "Workflow"
	k.wf.Metadata = Meta{Name: wfn, Namespace: "builds-argo", UID: uidV}
	k.wf.Spec = spec
	k.wf.Status.Phase, k.wf.Status.StartedAt, k.wf.Status.FinishedAt = "Succeeded", "2026-12-04T10:00:00Z", "2026-12-04T10:04:00Z"
	k.wf.Status.Stocke = copie[map[string]any](t, k.md.Spec)
	k.wf.Status.Stocke["arguments"] = map[string]any{"parameters": copie[[]any](t, params)}
	k.wf.Status.Stocke["workflowTemplateRef"] = map[string]any{"name": "sample-app-v1"}
	faux := false
	g, _ := gabaritsParNom(k.md.Spec)
	v := map[string]string{"depot": depotSA, "commit": comSA}
	jeton := map[string]any{"name": "exec-sa-token", "projected": map[string]any{"defaultMode": 292, "sources": []any{
		map[string]any{"serviceAccountToken": map[string]any{"path": "token", "expirationSeconds": 3600}},
		map[string]any{"configMap": map[string]any{"name": "kube-root-ca.crt"}},
		map[string]any{"downwardAPI": map[string]any{"items": []any{}}}}}}
	for _, e := range []string{"sources", "entrees", "construire", "publier"} {
		ct := g[e]["container"].(map[string]any)
		var p Pod
		p.APIVersion, p.Kind = "v1", "Pod"
		p.Metadata = Meta{Name: nomPod(wfn, wfn+"."+e, e), Namespace: "builds-argo", UID: "uid-" + e,
			Labels: map[string]string{etiquetteWF: wfn}, Annotations: map[string]string{noteNoeud: wfn + "." + e},
			OwnerReferences: []Proprietaire{{"argoproj.io/v1alpha1", "Workflow", wfn, uidV, true}}}
		p.Spec.ServiceAccountName, p.Spec.Automount, p.Spec.NodeName = "build", &faux, "sc-build"
		main := copie[Conteneur](t, ct)
		main.Name = "main"
		main.Command = append([]string{argoexec, "emissary", "--loglevel", "info", "--"}, main.Command...)
		for i := range main.Env {
			main.Env[i].Value = substituer(main.Env[i].Value, v)
		}
		main.Env = append(main.Env, Variable{Name: "ARGO_CONTAINER_NAME", Value: "main"}, Variable{Name: "TRACEPARENT"},
			Variable{Name: "ARGO_POD_NAME", ValueFrom: map[string]any{"fieldRef": map[string]any{"fieldPath": "metadata.name"}}})
		main.VolumeMounts = append(main.VolumeMounts, Montage{Name: "var-run-argo", MountPath: "/var/run/argo"})
		jm := []Montage{{Name: "exec-sa-token", MountPath: "/var/run/secrets/kubernetes.io/serviceaccount", ReadOnly: true}, {Name: "var-run-argo", MountPath: "/var/run/argo"}}
		p.Spec.Containers = []Conteneur{{Name: "wait", Image: execV, Command: []string{"argoexec", "wait"}, VolumeMounts: jm}, main}
		p.Spec.InitContainers = []Conteneur{{Name: "init", Image: execV, Command: []string{"argoexec", "init"}, VolumeMounts: jm}}
		p.Spec.Volumes = []map[string]any{{"name": "var-run-argo", "emptyDir": map[string]any{}}, {"name": "tmp-dir-argo", "emptyDir": map[string]any{}}}
		for _, x := range lstVolumes(g[e]) { // createVolumes : volumes du gabarit, sans condition ; l'API ajoute defaultMode
			w := copie[map[string]any](t, x)
			if s, ok := w["secret"].(map[string]any); ok {
				s["defaultMode"] = 420
			}
			p.Spec.Volumes = append(p.Spec.Volumes, w)
		}
		p.Spec.Volumes = append(p.Spec.Volumes, jeton, map[string]any{"name": "travail", "persistentVolumeClaim": map[string]any{"claimName": wfn + "-travail"}})
		if e != "construire" {
			p.Spec.Volumes = append(p.Spec.Volumes, map[string]any{"name": "ca-poc", "configMap": map[string]any{"name": "ca-poc", "defaultMode": 420}})
		} else {
			p.Spec.RuntimeClassName = "kata"
		}
		p.Status.Phase = "Succeeded"
		for _, n := range []string{"main", "wait"} {
			s := Statut{Name: n, ImageID: main.Image}
			if n == "wait" {
				s.ImageID = execV
			}
			s.State.Terminated = &Termine{Reason: "Completed"}
			p.Status.ContainerStatuses = append(p.Status.ContainerStatuses, s)
		}
		if e == "publier" {
			p.Status.ContainerStatuses[0].State.Terminated.Message = "sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7"
		}
		k.pods = append(k.pods, p)
	}
	return k
}

func lstVolumes(g map[string]any) []any { l, _ := g["volumes"].([]any); return l }

// estEntree : est_entree de poc/bricks/10-independent-replay/outils/verifier_entrees.py (e91e91eb), reproduite telle quelle.
func estEntree(uri, nom string) bool {
	return strings.HasSuffix(uri, nom) || nom == "fermeture" && strings.Contains(uri, "/fermetures/")
}

func provenanceDe(t *testing.T, k *cas) ([]byte, map[string]any) {
	t.Helper()
	r, err := Evaluer(k.c, k.wf, k.md, k.pods)
	if err != nil {
		t.Fatal(err)
	}
	b, err := json.Marshal(r.Provenance)
	if err != nil {
		t.Fatal(err)
	}
	var o map[string]any
	if err := json.Unmarshal(b, &o); err != nil {
		t.Fatal(err)
	}
	return b, o
}

// PB3, PB4, PB5, PB6 (modèle revu) et PB7 (ressources) sur sample-app-v1.
func TestSampleApp(t *testing.T) {
	k := bancSampleApp(t, nil)
	if l := Relire(k.md, k.c); len(l) != 0 {
		t.Fatalf("PB6 : sample-app-v1 refusé à la relecture : %v", l)
	}
	b, o := provenanceDe(t, k)
	bd := o["predicate"].(map[string]any)["buildDefinition"].(map[string]any)
	var uris []string
	for _, x := range bd["resolvedDependencies"].([]any) {
		d := x.(map[string]any)
		var dg []string
		for a, v := range d["digest"].(map[string]any) {
			dg = append(dg, a+":"+v.(string))
		}
		uris = append(uris, d["uri"].(string)+" "+strings.Join(dg, ","))
	}
	attendu := []string{
		"git+" + depotSA + " gitCommit:" + comSA,
		"workflowtemplate:builds-argo/sample-app-v1 sha256:" + k.c.Modeles["sample-app-v1"].SpecSha256,
		"oci://" + strings.Replace(fermeture, "@sha256:", " sha256:", 1),
		"oci://" + strings.Replace(webDist, "@sha256:", " sha256:", 1),
		"oci://" + strings.Replace(builderGo, "@sha256:", " sha256:", 1),
		"oci://" + strings.Replace(buildkitSA, "@sha256:", " sha256:", 1), // construire, puis sources : dédoublonnée
		"oci://" + strings.Replace(outilsSA, "@sha256:", " sha256:", 1),   // entrees, puis publier : dédoublonnée
	}
	if !slices.Equal(uris, attendu) {
		t.Errorf("PB3 : resolvedDependencies\n%s\nattendu\n%s", strings.Join(uris, "\n"), strings.Join(attendu, "\n"))
	}
	// PB4 : la 10 (e91e91eb) reconnaît une entrée par la fin de son URI ; construire-image n'a pas d'équivalent.
	for nom, n := range map[string]int{"construire-image": 0, "fermeture": 1, "web-dist": 1, "builder-go-voie-d": 1, "sample-app.git": 1} {
		c := 0
		for _, x := range bd["resolvedDependencies"].([]any) {
			if estEntree(x.(map[string]any)["uri"].(string), nom) {
				c++
			}
		}
		if c != n {
			t.Errorf("PB4 : %s trouvée %d fois, attendu %d", nom, c, n)
		}
	}
	for _, x := range []string{`"version":{"argoexec":"sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00","attesteur":"0.3.0"}`,
		`"id":"https://supply-chain.example/builders/argo-attesteur@v1"`, `"runtimeClass":"kata"`,
		`"name":"sc-stockage.poc.test:5000/argo/sample-app","digest":{"sha256":"f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7"}`} {
		if !strings.Contains(string(b), x) {
			t.Errorf("absent de la provenance : %s", x)
		}
	}
	if strings.Contains(string(b), "zot-argo") || strings.Contains(string(b), "tekton") {
		t.Error("nom du Secret ou de Tekton dans la provenance")
	}
	// PB7 : les ressources du modèle sont dans la spec figée, telles quelles, et la provenance les porte (spec soumise exceptée).
	g, _ := gabaritsParNom(k.wf.Status.Stocke)
	if r := g["construire"]["container"].(map[string]any)["resources"].(map[string]any)["limits"].(map[string]any); r["memory"] != "6Gi" || r["cpu"] != "2" {
		t.Errorf("PB7 : ressources de construire %v", r)
	}
}

// PB5 : vingt passages dans l'ordre des pods, vingt dans l'ordre inverse : mêmes octets.
func TestSampleAppStable(t *testing.T) {
	k := bancSampleApp(t, nil)
	ref, _ := provenanceDe(t, k)
	for i := range 40 {
		if i == 20 {
			slices.Reverse(k.pods)
		}
		if b, _ := provenanceDe(t, k); string(b) != string(ref) {
			t.Fatalf("passage %d : énoncé différent", i)
		}
	}
}

func gabaritDe(spec map[string]any, n string) map[string]any {
	for _, x := range spec["templates"].([]any) {
		if g := x.(map[string]any); g["name"] == n {
			return g
		}
	}
	return nil
}

func envDe(spec map[string]any, etape string) []any {
	return gabaritDe(spec, etape)["container"].(map[string]any)["env"].([]any)
}

// PB3 (refus) et PB7 (quantité non canonique) : chaque cas part de sample-app-v1 et n'en change qu'un point.
func TestSampleAppRefus(t *testing.T) {
	variable := func(n, v string) map[string]any { return map[string]any{"name": n, "value": v} }
	modele := func(f func(*Modele)) func(*testing.T) *cas {
		return func(t *testing.T) *cas { return bancSampleApp(t, f) }
	}
	config := func(f func(*ConfigModele)) func(*testing.T) *cas {
		return func(t *testing.T) *cas {
			k := bancSampleApp(t, nil)
			m := k.c.Modeles["sample-app-v1"]
			f(&m)
			k.c.Modeles["sample-app-v1"] = m
			return k
		}
	}
	reservee := func(f func(*Variable)) func(*testing.T) *cas {
		return func(t *testing.T) *cas {
			k := bancSampleApp(t, func(md *Modele) {
				c := gabaritDe(md.Spec, "sources")["container"].(map[string]any)
				c["env"] = append(c["env"].([]any), variable("ARGO_X", "a"))
			})
			m := &k.pods[0].Spec.Containers[1]
			f(&m.Env[slices.IndexFunc(m.Env, func(v Variable) bool { return v.Name == "ARGO_X" })])
			return k
		}
	}
	l := []struct {
		nom, code string
		f         func(*testing.T) *cas
	}{
		{"témoin : variable réservée du gabarit, même valeur dans main", "", reservee(func(*Variable) {})},
		{"entrée déclarée absente du gabarit", "entree", config(func(m *ConfigModele) {
			e := m.Etapes["entrees"]
			e.Entrees = append(slices.Clone(e.Entrees), "ABSENTE")
			m.Etapes["entrees"] = e
		})},
		{"entrée en double dans le gabarit", "entree", func(t *testing.T) *cas {
			k := bancSampleApp(t, func(md *Modele) {
				c := gabaritDe(md.Spec, "entrees")["container"].(map[string]any)
				c["env"] = append(c["env"].([]any), variable("FERMETURE", fermeture))
			})
			m := &k.pods[1].Spec.Containers[1] // main ne la porte qu'une fois : sinon pod-env (double) passerait avant
			m.Env = slices.Delete(m.Env, 3, 4)
			return k
		}},
		{"entrée par tag", "entree", modele(func(md *Modele) {
			envDe(md.Spec, "entrees")[0] = variable("FERMETURE", "sc-stockage.poc.test:5000/builds/fermetures/sample-app:v1")
		})},
		{"entrée par paramètre", "entree", modele(func(md *Modele) {
			envDe(md.Spec, "entrees")[1] = variable("WEB_DIST", "{{workflow.parameters.commit}}")
		})},
		{"entrée retirée de main", "pod-env", func(t *testing.T) *cas {
			k := bancSampleApp(t, nil)
			m := &k.pods[1].Spec.Containers[1]
			m.Env = slices.DeleteFunc(m.Env, func(v Variable) bool { return v.Name == "BUILDER" })
			return k
		}},
		{"entrée d'un autre digest dans main", "pod-env", func(t *testing.T) *cas {
			k := bancSampleApp(t, nil)
			m := &k.pods[1].Spec.Containers[1]
			m.Env[0].Value = strings.Replace(m.Env[0].Value, "74c265e7", "00000000", 1)
			return k
		}},
		{"Secret du modèle hors configuration", "pod-secret", config(func(m *ConfigModele) { m.Secret = nil })},
		// Un nom réservé échappe à envDuGabarit : seule la présence, à la valeur du gabarit et sans valueFrom, le juge.
		{"variable réservée du gabarit, autre valeur dans main", "pod-env", reservee(func(v *Variable) { v.Value = "b" })},
		{"variable réservée du gabarit, valueFrom dans main", "pod-env", reservee(func(v *Variable) {
			v.ValueFrom = map[string]any{"fieldRef": map[string]any{"fieldPath": "metadata.name"}}
		})},
		{"quantité non canonique dans le modèle, canonique figée", "fige", func(t *testing.T) *cas {
			k := bancSampleApp(t, func(md *Modele) {
				gabaritDe(md.Spec, "construire")["container"].(map[string]any)["resources"].(map[string]any)["limits"].(map[string]any)["memory"] = "6144Mi"
			})
			gabaritDe(k.wf.Status.Stocke, "construire")["container"].(map[string]any)["resources"].(map[string]any)["limits"].(map[string]any)["memory"] = "6Gi"
			return k
		}},
	}
	for _, x := range l {
		t.Run(x.nom, func(t *testing.T) {
			k := x.f(t)
			r, err := Evaluer(k.c, k.wf, k.md, k.pods)
			if x.code == "" {
				if err != nil {
					t.Fatalf("admis attendu : %v", err)
				}
				return
			}
			var rf *Refus
			if r != nil || !errors.As(err, &rf) || rf.Code != x.code {
				t.Fatalf("attendu %s, obtenu %v", x.code, err)
			}
		})
	}
}

// PB6 : Relire sur sample-app-v1, un point changé à la fois ; le message attendu est cherché par un extrait.
func TestRelireSampleApp(t *testing.T) {
	secret := func(nom, cle string) map[string]any {
		return map[string]any{"name": nom, "secret": map[string]any{"secretName": cle}}
	}
	pub := func(md *Modele) map[string]any { return gabaritDe(md.Spec, "publier") }
	l := []struct {
		nom, extrait string
		f            func(*Modele, *ConfigModele)
	}{
		{"Secret dans un autre gabarit", "spec.templates[1].volumes[0].secret interdit", func(md *Modele, _ *ConfigModele) {
			gabaritDe(md.Spec, "sources")["volumes"] = []any{secret("zot", "zot-argo")}
		}},
		{"Secret dans spec.volumes", "spec.volumes[1].secret interdit", func(md *Modele, _ *ConfigModele) {
			md.Spec["volumes"] = append(md.Spec["volumes"].([]any), secret("zot", "zot-argo"))
		}},
		{"autre secretName", "spec.templates[4].volumes[0].secret interdit", func(md *Modele, _ *ConfigModele) {
			lstVolumes(pub(md))[0] = secret("zot", "zot-images")
		}},
		{"clé de plus dans le secret", "spec.templates[4].volumes[0].secret interdit", func(md *Modele, _ *ConfigModele) {
			lstVolumes(pub(md))[0].(map[string]any)["secret"].(map[string]any)["items"] = []any{}
		}},
		{"clé de plus dans le volume", "spec.templates[4].volumes[0].secret interdit", func(md *Modele, _ *ConfigModele) {
			lstVolumes(pub(md))[0].(map[string]any)["csi"] = map[string]any{}
		}},
		{"autre nom de volume", "spec.templates[4].volumes[0].secret interdit", func(md *Modele, _ *ConfigModele) {
			lstVolumes(pub(md))[0].(map[string]any)["name"] = "zot2"
		}},
		{"Secret sans configuration", "spec.templates[4].volumes[0].secret interdit", func(_ *Modele, m *ConfigModele) { m.Secret = nil }},
		{"volume du Secret monté par un autre gabarit", `gabarit construire : volume zot monté hors publication`, func(md *Modele, _ *ConfigModele) {
			c := gabaritDe(md.Spec, "construire")["container"].(map[string]any)
			c["volumeMounts"] = append(c["volumeMounts"].([]any), map[string]any{"name": "zot", "mountPath": "/z", "readOnly": true})
		}},
		{"montage du Secret en écriture", `gabarit publier : volume zot monté hors publication ou en écriture`, func(md *Modele, _ *ConfigModele) {
			for _, x := range pub(md)["container"].(map[string]any)["volumeMounts"].([]any) {
				if m := x.(map[string]any); m["name"] == "zot" {
					delete(m, "readOnly")
				}
			}
		}},
		{"entrée absente du gabarit", `étape "entrees" : entrée ABSENTE absente`, func(_ *Modele, m *ConfigModele) {
			e := m.Etapes["entrees"]
			e.Entrees = append(slices.Clone(e.Entrees), "ABSENTE")
			m.Etapes["entrees"] = e
		}},
	}
	for _, x := range l {
		t.Run(x.nom, func(t *testing.T) {
			k := bancSampleApp(t, nil)
			m := k.c.Modeles["sample-app-v1"]
			x.f(k.md, &m)
			k.c.Modeles["sample-app-v1"] = m
			r := Relire(k.md, k.c)
			if !slices.ContainsFunc(r, func(s string) bool { return strings.Contains(s, x.extrait) }) {
				t.Fatalf("attendu « %s », obtenu %v", x.extrait, r)
			}
		})
	}
}

// Configuration refusée au chargement (passe B).
func TestConfigPasseB(t *testing.T) {
	l := map[string]func(*ConfigModele){
		"entrée vide":                     func(m *ConfigModele) { m.Etapes["entrees"] = ConfigEtape{Entrees: []string{""}} },
		"entrée ARGO_":                    func(m *ConfigModele) { m.Etapes["entrees"] = ConfigEtape{Entrees: []string{"ARGO_X"}} },
		"entrée TRACEPARENT":              func(m *ConfigModele) { m.Etapes["entrees"] = ConfigEtape{Entrees: []string{"TRACEPARENT"}} },
		"entrée TRACESTATE":               func(m *ConfigModele) { m.Etapes["entrees"] = ConfigEtape{Entrees: []string{"TRACESTATE"}} },
		"entrée en double":                func(m *ConfigModele) { m.Etapes["entrees"] = ConfigEtape{Entrees: []string{"A", "B", "A"}} },
		"Secret sans volume":              func(m *ConfigModele) { m.Secret = &ConfigSecret{"", "zot-argo"} },
		"Secret sans secretName":          func(m *ConfigModele) { m.Secret = &ConfigSecret{"zot", ""} },
		"Secret, publication privilégiée": func(m *ConfigModele) { m.Etapes["publier"] = ConfigEtape{RuntimeClass: "kata", Privilegie: true} },
	}
	noms := []string{}
	for n := range l {
		noms = append(noms, n)
	}
	sort.Strings(noms)
	for _, n := range noms {
		t.Run(n, func(t *testing.T) {
			m := configSampleApp(strings.Repeat("a", 64))
			l[n](&m)
			c := &Config{Constructeur: "x", TypeConstruction: "x", Cluster: "x", Espace: "x", VersionArgo: "x", CompteBuild: "x",
				ImageExecuteur: execV, Modeles: map[string]ConfigModele{"m": m}}
			if err := c.preparer(); err == nil {
				t.Fatal("configuration acceptée")
			}
		})
	}
	m := configSampleApp(strings.Repeat("a", 64))
	c := &Config{Constructeur: "x", TypeConstruction: "x", Cluster: "x", Espace: "x", VersionArgo: "x", CompteBuild: "x",
		ImageExecuteur: execV, Modeles: map[string]ConfigModele{"m": m}}
	if err := c.preparer(); err != nil {
		t.Fatalf("témoin refusé : %v", err)
	}
}

// PB10 se contrôle hors des tests (modeles/verifier-sample-app.py) ; ici, le fichier lu est bien celui du modèle versionné.
func TestSampleAppFichier(t *testing.T) {
	b, err := os.ReadFile("testdata/sample-app-v1.json")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(b), `"name": "sample-app-v1"`) || strings.Contains(string(b), "ttlStrategy") || strings.Contains(string(b), "/builds/sample-app") {
		t.Fatalf("testdata/sample-app-v1.json inattendu (%d octets)", len(b))
	}
}
