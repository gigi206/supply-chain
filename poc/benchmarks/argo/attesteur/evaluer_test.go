package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"strings"
	"testing"
)

const (
	uidV   = "11111111-2222-3333-4444-555555555555"
	uidA   = "99999999-2222-3333-4444-555555555555"
	depotV = "https://forgejo.poc.test/workspace/sample-app.git"
	comV   = "6391fd43aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
	execV  = "quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00"
	digV   = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
)

type cas struct {
	c    *Config
	wf   *Workflow
	md   *Modele
	pods []Pod
}

func copie[T any](t *testing.T, v any) T {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	var r T
	if err := decoder(bytes.NewReader(b), &r); err != nil {
		t.Fatal(err)
	}
	return r
}

// base : objets d'essai écrits d'après la lecture du code d'Argo v4.1.6, pas capturés sur un Argo en marche.
// construire y est privilégiée sous Kata, comme la construction réelle de la 08 (J7).
func base(t *testing.T) *cas {
	t.Helper()
	f, err := os.Open("testdata/banc-v1.json")
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	k := &cas{md: &Modele{}, wf: &Workflow{}}
	if err := decoder(f, k.md); err != nil {
		t.Fatal(err)
	}
	for _, x := range k.md.Spec["templates"].([]any) {
		if g := x.(map[string]any); g["name"] == "construire" {
			g["container"].(map[string]any)["securityContext"] = map[string]any{"privileged": true}
		}
	}
	d, err := digestSpec(k.md.Spec)
	if err != nil {
		t.Fatal(err)
	}
	m := ConfigModele{SpecSha256: d, DepotImage: "registre.banc:5000/builds/banc", Publication: "publier",
		Parametres: map[string]string{"depot": `https://forgejo\.poc\.test/workspace/[a-z0-9-]+\.git`, "commit": `[0-9a-f]{40}`},
		Etapes:     map[string]ConfigEtape{"preparer": {}, "construire": {RuntimeClass: "kata", Privilegie: true}, "publier": {}}}
	m.Source.Depot, m.Source.Commit = "depot", "commit"
	k.c = &Config{Constructeur: "https://supply-chain.example/builders/argo-attesteur@v1", TypeConstruction: "https://supply-chain.example/buildtypes/argo-workflow/v1",
		Cluster: "banc", Espace: "builds", VersionArgo: "v4.1.6", ImageExecuteur: execV, CompteBuild: "build", Modeles: map[string]ConfigModele{"banc-v1": m}}
	if err := k.c.preparer(); err != nil {
		t.Fatal(err)
	}
	params := []any{map[string]any{"name": "depot", "value": depotV}, map[string]any{"name": "commit", "value": comV}}
	k.wf.APIVersion, k.wf.Kind = "argoproj.io/v1alpha1", "Workflow"
	k.wf.Metadata = Meta{Name: "banc-abcde", Namespace: "builds", UID: uidV}
	k.wf.Spec = map[string]any{"workflowTemplateRef": map[string]any{"name": "banc-v1"}, "arguments": map[string]any{"parameters": params}}
	k.wf.Status.Phase, k.wf.Status.StartedAt, k.wf.Status.FinishedAt = "Succeeded", "2026-11-24T10:00:00Z", "2026-11-24T10:01:00Z"
	k.wf.Status.Stocke = copie[map[string]any](t, k.md.Spec)
	k.wf.Status.Stocke["arguments"] = map[string]any{"parameters": copie[[]any](t, params)}
	k.wf.Status.Stocke["workflowTemplateRef"] = map[string]any{"name": "banc-v1"}
	faux := false
	g, _ := gabaritsParNom(k.md.Spec)
	v := map[string]string{"depot": depotV, "commit": comV}
	for _, e := range []string{"preparer", "construire", "publier"} {
		ct := g[e]["container"].(map[string]any)
		var p Pod
		p.APIVersion, p.Kind = "v1", "Pod"
		p.Metadata = Meta{Name: nomPod("banc-abcde", "banc-abcde."+e, e), Namespace: "builds", UID: "uid-" + e,
			Labels: map[string]string{etiquetteWF: "banc-abcde"}, Annotations: map[string]string{noteNoeud: "banc-abcde." + e},
			OwnerReferences: []Proprietaire{{"argoproj.io/v1alpha1", "Workflow", "banc-abcde", uidV, true}}}
		p.Spec.ServiceAccountName, p.Spec.Automount, p.Spec.NodeName = "build", &faux, "banc-control-plane"
		main := copie[Conteneur](t, ct)
		main.Name = "main"
		main.Command = append([]string{argoexec, "emissary", "--loglevel", "info", "--"}, main.Command...)
		for i := range main.Env {
			main.Env[i].Value = substituer(main.Env[i].Value, v)
		}
		main.Env = append(main.Env, Variable{Name: "ARGO_CONTAINER_NAME", Value: "main"},
			Variable{Name: "ARGO_POD_NAME", ValueFrom: map[string]any{"fieldRef": map[string]any{"fieldPath": "metadata.name"}}})
		main.VolumeMounts = append(main.VolumeMounts, Montage{Name: "var-run-argo", MountPath: "/var/run/argo"})
		jeton := []Montage{{Name: "exec-sa-token", MountPath: "/var/run/secrets/kubernetes.io/serviceaccount", ReadOnly: true}, {Name: "var-run-argo", MountPath: "/var/run/argo"}}
		p.Spec.Containers = []Conteneur{{Name: "wait", Image: execV, Command: []string{"argoexec", "wait"}, VolumeMounts: jeton}, main}
		p.Spec.InitContainers = []Conteneur{{Name: "init", Image: execV, Command: []string{"argoexec", "init"}, VolumeMounts: jeton}}
		if e == "construire" {
			p.Spec.RuntimeClassName = "kata"
		}
		p.Status.Phase = "Succeeded"
		for _, n := range []string{"main", "wait"} {
			s := Statut{Name: n, ImageID: main.Image}
			if n == "wait" { // jalon 1a, passe A : le statut de wait porte l'image de l'exécuteur, comme dans les captures
				s.ImageID = execV
			}
			s.State.Terminated = &Termine{Reason: "Completed"}
			p.Status.ContainerStatuses = append(p.Status.ContainerStatuses, s)
		}
		if e == "publier" {
			p.Status.ContainerStatuses[0].State.Terminated.Message = digV
		}
		k.pods = append(k.pods, p)
	}
	return k
}

func (k *cas) main(i int) *Conteneur { return &k.pods[i].Spec.Containers[1] }

func TestIntegre(t *testing.T) {
	k := base(t)
	r, err := Evaluer(k.c, k.wf, k.md, k.pods)
	if err != nil {
		t.Fatal(err)
	}
	if r.Digest != digV || r.Depot != "registre.banc:5000/builds/banc" || r.Provenance.Subject[0].Name != r.Depot {
		t.Fatalf("sujet %s@%s", r.Depot, r.Digest)
	}
	b, _ := json.Marshal(r.Provenance)
	for _, x := range []string{`"gitCommit":"` + comV, `"invocationId":"k8s://banc/builds/workflows/banc-abcde?uid=` + uidV, `"runtimeClass":"kata"`,
		`"buildType":"https://supply-chain.example/buildtypes/argo-workflow/v1"`, `"workflowTemplateRef":{"name":"banc-v1"}`} {
		if !strings.Contains(string(b), x) {
			t.Errorf("absent de la provenance : %s", x)
		}
	}
	if l := Relire(k.md, k.c); len(l) != 0 {
		t.Errorf("modèle du banc refusé à la relecture : %v", l)
	}
}

// capture : objets relus d'un vrai Argo v4.1.6 (kind, 24/11/2026, resultats/captures-a et -b), sans Kata ni privilège.
func capture(t *testing.T, passe string) *cas {
	t.Helper()
	k := base(t)
	lire := func(n string, v any) {
		if err := lireFichier("testdata/captures-"+passe+"/"+n, v); err != nil {
			t.Fatal(err)
		}
	}
	var lp listePods
	k.wf, k.md = &Workflow{}, &Modele{}
	lire("workflow.json", k.wf)
	lire("modele.json", k.md)
	lire("pods.json", &lp)
	k.pods = lp.Items
	m := k.c.Modeles["banc-v1"]
	m.SpecSha256, _ = digestSpec(k.md.Spec)
	m.Etapes = map[string]ConfigEtape{"preparer": {}, "construire": {}, "publier": {}}
	k.c.Modeles["banc-v1"] = m
	return k
}

func TestCaptures(t *testing.T) {
	for _, p := range []string{"a", "b"} {
		k := capture(t, p)
		if l := Relire(k.md, k.c); len(l) != 0 {
			t.Errorf("%s, relecture : %v", p, l)
		}
		r, err := Evaluer(k.c, k.wf, k.md, k.pods)
		if err != nil {
			t.Fatalf("%s : %v", p, err)
		}
		if r.Digest != "sha256:09fccf18f2ea73222d8b491e47af6bfe1a41dea7d2e6de00eb4f1914ef048ce8" {
			t.Errorf("%s : %s", p, r.Digest)
		}
		// PA3 : version de l'exécuteur observée dans les pods, plus de version d'Argo prise dans la configuration (0.3.0 : passe B)
		b, _ := json.Marshal(r.Provenance)
		if !strings.Contains(string(b), `"version":{"argoexec":"sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00","attesteur":"0.3.0"}`) ||
			strings.Contains(string(b), "argo-workflows") {
			t.Errorf("%s : builder.version inattendu", p)
		}
	}
}

// Les refus valent aussi sur les objets réels : mêmes attaques que TestRefus, sur la capture b (six pods, deux Workflows).
func TestRefusCaptures(t *testing.T) {
	pod := func(k *cas, etape string) *Pod {
		for i := range k.pods {
			if strings.HasPrefix(k.pods[i].Metadata.Name, "banc-b-"+etape) {
				return &k.pods[i]
			}
		}
		t.Fatal("pod absent")
		return nil
	}
	conteneur := func(p *Pod, n string) *Conteneur {
		for i := range p.Spec.Containers {
			if p.Spec.Containers[i].Name == n {
				return &p.Spec.Containers[i]
			}
		}
		return nil
	}
	vrai := true
	gabarit := func(k *cas, i int) map[string]any { return k.wf.Status.Stocke["templates"].([]any)[i].(map[string]any) }
	l := map[string]struct {
		code string
		f    func(*cas)
	}{
		"spec figée, ajout non vide":    {"fige", func(k *cas) { gabarit(k, 2)["outputs"] = map[string]any{"parameters": []any{}} }},
		"spec figée, ajout hors liste":  {"fige", func(k *cas) { gabarit(k, 2)["hostAliases"] = map[string]any{} }},
		"spec figée, ajout à la racine": {"fige", func(k *cas) { k.wf.Status.Stocke["metadata"] = map[string]any{} }},
		"spec figée, nom donné":         {"fige", func(k *cas) { gabarit(k, 2)["container"].(map[string]any)["name"] = "x" }},
		"spec figée, champ retiré":      {"fige", func(k *cas) { delete(gabarit(k, 2)["container"].(map[string]any), "securityContext") }},
		"spec figée, gabarit retiré":    {"fige", func(k *cas) { k.wf.Status.Stocke["templates"] = k.wf.Status.Stocke["templates"].([]any)[:3] }},
		"spec figée, liste en objet":    {"fige", func(k *cas) { k.wf.Status.Stocke["templates"] = map[string]any{} }},
		"spec figée, objet en texte":    {"fige", func(k *cas) { gabarit(k, 2)["container"] = "" }},
		"jeton dans main": {"pod-montage", func(k *cas) {
			m := conteneur(pod(k, "construire"), "main")
			m.VolumeMounts = append(m.VolumeMounts, Montage{Name: "exec-sa-token", MountPath: "/x"})
		}},
		"main privilégié": {"pod-privilege", func(k *cas) { conteneur(pod(k, "construire"), "main").SecurityContext = &Contexte{Privileged: &vrai} }},
		"autre commande":  {"pod-commande", func(k *cas) { m := conteneur(pod(k, "construire"), "main"); m.Command[len(m.Command)-1] = "/hostile" }},
		"variable ajoutée": {"pod-env", func(k *cas) {
			m := conteneur(pod(k, "construire"), "main")
			m.Env = append(m.Env, Variable{Name: "LD_PRELOAD"})
		}},
		"pod de l'autre Workflow adopté": {"pod-etranger", func(k *cas) { p := &k.pods[0]; p.Metadata.Labels[etiquetteWF] = "banc-b" }},
		"digest de l'autre étape":        {"sujet", func(k *cas) { pod(k, "publier").Status.ContainerStatuses[0].State.Terminated.Message = "" }},
		"pod de construction supprimé":   {"etapes", func(k *cas) { pod(k, "construire").Metadata = Meta{Namespace: "builds"} }},
	}
	for nom, x := range l {
		t.Run(nom, func(t *testing.T) {
			k := capture(t, "b")
			if n := k.pods[0].Metadata.Labels[etiquetteWF]; n != "banc-a" {
				t.Fatalf("témoin : premier pod de %s", n)
			}
			x.f(k)
			r, err := Evaluer(k.c, k.wf, k.md, k.pods)
			var rf *Refus
			if r != nil || !errors.As(err, &rf) || rf.Code != x.code {
				t.Fatalf("attendu %s, obtenu %v", x.code, err)
			}
		})
	}
}

// T2b : des sorties forgées (status.nodes, WorkflowTaskResult) ne changent pas un octet des énoncés.
func TestSortiesForgees(t *testing.T) {
	enonces := func(brut []byte) string {
		k := base(t)
		var wf Workflow
		if err := decoder(bytes.NewReader(brut), &wf); err != nil {
			t.Fatal(err)
		}
		r, err := Evaluer(k.c, &wf, k.md, k.pods)
		if err != nil {
			t.Fatal(err)
		}
		b, _ := json.Marshal([]Enonce{r.Provenance, r.Signature})
		return string(b)
	}
	k := base(t)
	propre, _ := json.Marshal(k.wf)
	var o map[string]any
	if err := decoder(bytes.NewReader(propre), &o); err != nil {
		t.Fatal(err)
	}
	forge := map[string]any{"parameters": []any{map[string]any{"name": "digest", "value": "sha256:" + strings.Repeat("b", 64)}}, "result": "sha256:" + strings.Repeat("b", 64)}
	st := o["status"].(map[string]any)
	st["nodes"] = map[string]any{"banc-abcde": map[string]any{"outputs": forge}, "banc-abcde-1": map[string]any{"outputs": forge, "phase": "Succeeded"}}
	st["outputs"], st["taskResultsCompletionStatus"] = forge, map[string]any{"banc-abcde-1": true}
	o["metadata"].(map[string]any)["annotations"] = map[string]any{"digest": digV}
	sale, _ := json.Marshal(o)
	if bytes.Equal(propre, sale) {
		t.Fatal("témoin : la forgerie n'a rien changé au Workflow")
	}
	if enonces(propre) != enonces(sale) {
		t.Fatal("énoncés différents")
	}
}

// Chaque cas part de l'objet intègre, n'en change qu'un point, et doit donner ce code de refus.
func TestRefus(t *testing.T) {
	vrai := true
	spec := func(cle string, v any) func(*cas) { return func(k *cas) { k.wf.Spec[cle] = v } }
	params := func(l ...any) func(*cas) {
		return func(k *cas) { k.wf.Spec["arguments"] = map[string]any{"parameters": l} }
	}
	p := func(n, v any) map[string]any { return map[string]any{"name": n, "value": v} }
	l := []struct {
		nom, code string
		f         func(*cas)
	}{
		// T4 : spec soumise, dont les champs des trois contournements de Strict
		{"spec en ligne", "spec", spec("templates", []any{})},
		{"entrypoint", "spec", spec("entrypoint", "publier")},
		{"podSpecPatch (GHSA-3wf5)", "spec", spec("podSpecPatch", "{}")},
		{"hostNetwork (GHSA-3775)", "spec", spec("hostNetwork", true)},
		{"serviceAccountName (GHSA-3775)", "spec", spec("serviceAccountName", "argo")},
		{"securityContext (GHSA-3775)", "spec", spec("securityContext", map[string]any{})},
		{"volumes", "spec", spec("volumes", []any{})},
		{"artifactGC.podSpecPatch (GHSA-48p8)", "spec", spec("artifactGC", map[string]any{"podSpecPatch": "{}"})},
		{"podGC", "spec", spec("podGC", map[string]any{"strategy": "OnPodCompletion"})},
		{"ttlStrategy", "spec", spec("ttlStrategy", map[string]any{"secondsAfterCompletion": 0})},
		{"workflowMetadata", "spec", spec("workflowMetadata", map[string]any{})},
		{"shutdown", "spec", spec("shutdown", "Stop")},
		{"onExit", "spec", spec("onExit", "main")},
		{"sans workflowTemplateRef", "spec", func(k *cas) { delete(k.wf.Spec, "workflowTemplateRef") }},
		{"clusterScope", "spec", spec("workflowTemplateRef", map[string]any{"name": "banc-v1", "clusterScope": true})},
		{"arguments.artifacts", "spec", spec("arguments", map[string]any{"artifacts": []any{}})},
		{"paramètre avec valueFrom", "spec", params(map[string]any{"name": "depot", "valueFrom": map[string]any{}}, p("commit", comV))},
		{"paramètre à champ en plus", "spec", params(map[string]any{"name": "depot", "value": depotV, "default": "x"}, p("commit", comV))},
		{"paramètre en double", "spec", params(p("depot", depotV), p("depot", depotV))},
		{"paramètre non texte", "spec", params(p("depot", depotV), p("commit", json.Number("1")))},
		{"expression dans une valeur", "spec", params(p("depot", depotV), p("commit", "{{workflow.uid}}"))},
		{"paramètre inconnu", "parametres", params(p("depot", depotV), p("autre", "x"))},
		{"paramètre en trop", "parametres", params(p("depot", depotV), p("commit", comV), p("autre", "x"))},
		{"paramètre manquant", "parametres", params(p("depot", depotV))},
		{"commit court", "parametres", params(p("depot", depotV), p("commit", "abc"))},
		{"commit et saut de ligne", "parametres", params(p("depot", depotV), p("commit", comV+"\n"))},
		{"autre forge", "parametres", params(p("depot", "https://hostile.test/workspace/sample-app.git"), p("commit", comV))},
		{"modèle non revu", "modele", spec("workflowTemplateRef", map[string]any{"name": "autre"})},
		// T3 : modèle, spec figée et statut
		{"modèle modifié", "modele", func(k *cas) { k.md.Spec["entrypoint"] = "publier" }},
		{"modèle d'un autre nom", "modele", func(k *cas) { k.md.Metadata.Name = "banc-v2" }},
		{"modèle d'un autre espace", "modele", func(k *cas) { k.md.Metadata.Namespace = "ailleurs" }},
		{"modèle absent", "modele", func(k *cas) { k.md = nil }},
		{"spec figée absente", "fige", func(k *cas) { k.wf.Status.Stocke = nil }},
		{"spec figée modifiée", "fige", func(k *cas) { k.wf.Status.Stocke["serviceAccountName"] = "argo" }},
		{"spec figée, champ en plus", "fige", func(k *cas) { k.wf.Status.Stocke["onExit"] = "main" }},
		{"spec figée, champ en moins", "fige", func(k *cas) { delete(k.wf.Status.Stocke, "securityContext") }},
		{"spec figée, gabarit modifié", "fige", func(k *cas) { k.wf.Status.Stocke["templates"].([]any)[1].(map[string]any)["name"] = "x" }},
		{"spec figée, autre valeur", "fige", func(k *cas) {
			k.wf.Status.Stocke["arguments"].(map[string]any)["parameters"].([]any)[1].(map[string]any)["value"] = strings.Repeat("0", 40)
		}},
		{"spec figée, paramètre en double", "fige", func(k *cas) {
			l := k.wf.Status.Stocke["arguments"].(map[string]any)["parameters"].([]any)
			l[1] = l[0]
		}},
		{"spec figée, paramètre en plus", "fige", func(k *cas) {
			a := k.wf.Status.Stocke["arguments"].(map[string]any)
			a["parameters"] = append(a["parameters"].([]any), p("autre", "x"))
		}},
		{"spec figée sans paramètre", "fige", func(k *cas) { delete(k.wf.Status.Stocke, "arguments") }},
		{"spec figée, artefact", "fige", func(k *cas) { k.wf.Status.Stocke["arguments"].(map[string]any)["artifacts"] = []any{} }},
		{"autre espace", "espace", func(k *cas) { k.wf.Metadata.Namespace = "default" }},
		{"autre genre", "genre", func(k *cas) { k.wf.Kind = "CronWorkflow" }},
		{"uid illisible", "identite", func(k *cas) { k.wf.Metadata.UID = "x" }},
		{"nom hors forme", "identite", func(k *cas) { k.wf.Metadata.Name = "banc.abcde" }},
		// T6 : état du Workflow et des pods
		{"en cours", "etat", func(k *cas) { k.wf.Status.Phase = "Running" }},
		{"échoué", "etat", func(k *cas) { k.wf.Status.Phase = "Failed" }},
		{"en erreur", "etat", func(k *cas) { k.wf.Status.Phase = "Error" }},
		{"sans fin", "etat", func(k *cas) { k.wf.Status.FinishedAt = "" }},
		{"en suppression", "etat", func(k *cas) { k.wf.Metadata.DeletionTimestamp = "2026-11-24T10:02:00Z" }},
		{"aucun pod", "etapes", func(k *cas) { k.pods = nil }},
		{"pod de construction absent", "etapes", func(k *cas) { k.pods = []Pod{k.pods[0], k.pods[2]} }},
		{"étape en double", "etapes", func(k *cas) { k.pods = append(k.pods, k.pods[1]) }},
		{"étape inattendue", "etapes", func(k *cas) { k.pods[1].Metadata.Annotations[noteNoeud] = "banc-abcde.autre" }},
		{"reprise", "etapes", func(k *cas) { k.pods[1].Metadata.Annotations[noteNoeud] = "banc-abcde.construire(0)" }},
		{"sans annotation de nœud", "etapes", func(k *cas) { k.pods[1].Metadata.Annotations = nil }},
		{"pod d'un autre nom", "pod-nom", func(k *cas) { k.pods[1].Metadata.Name = "banc-abcde-construire-1" }},
		{"propriétaire d'un autre UID", "pod-etranger", func(k *cas) { k.pods[1].Metadata.OwnerReferences[0].UID = uidA }},
		{"sans propriétaire", "pod-etranger", func(k *cas) { k.pods[1].Metadata.OwnerReferences = nil }},
		{"deux propriétaires", "pod-etranger", func(k *cas) {
			k.pods[1].Metadata.OwnerReferences = append(k.pods[1].Metadata.OwnerReferences, Proprietaire{"v1", "Pod", "x", uidA, false})
		}},
		{"propriétaire non contrôleur", "pod-etranger", func(k *cas) { k.pods[1].Metadata.OwnerReferences[0].Controller = false }},
		{"pod à nous sans étiquette", "pod-etranger", func(k *cas) { k.pods[1].Metadata.Labels = nil }},
		{"pod intrus étiqueté", "pod-etranger", func(k *cas) {
			k.pods = append(k.pods, Pod{Metadata: Meta{Name: "intrus", Namespace: "builds", Labels: map[string]string{etiquetteWF: "banc-abcde"}}})
		}},
		{"pod d'un autre espace", "pod-etranger", func(k *cas) { k.pods[1].Metadata.Namespace = "ailleurs" }},
		{"pod en échec", "pod-etat", func(k *cas) { k.pods[1].Status.Phase = "Failed" }},
		{"code de sortie", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses[0].State.Terminated.ExitCode = 1 }},
		{"wait en échec", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses[1].State.Terminated.ExitCode = 2 }},
		{"conteneur relancé", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses[0].RestartCount = 1 }},
		{"conteneur non terminé", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses[0].State.Terminated = nil }},
		{"statut en plus", "pod-etat", func(k *cas) {
			s := k.pods[1].Status.ContainerStatuses[0]
			s.Name = "autre"
			k.pods[1].Status.ContainerStatuses = append(k.pods[1].Status.ContainerStatuses, s)
		}},
		{"statut en double", "pod-etat", func(k *cas) {
			s := k.pods[2].Status.ContainerStatuses[0]
			k.pods[2].Status.ContainerStatuses = append(k.pods[2].Status.ContainerStatuses, s)
		}},
		{"statut de wait absent", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses[1].Name = "autre" }},
		{"statut de main absent", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses = k.pods[1].Status.ContainerStatuses[1:] }},
		{"imageID d'un autre digest", "pod-image", func(k *cas) {
			k.pods[1].Status.ContainerStatuses[0].ImageID = "registre.banc/outils@sha256:" + strings.Repeat("3", 64)
		}},
		{"imageID sans digest", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses[0].ImageID = "outils:latest" }},
		// Jalon 1a, passe A : l'exécuteur tiré est celui de la configuration (PA5 : montée d'Argo, pods anciens)
		{"exécuteur tiré d'un autre digest", "pod-image", func(k *cas) {
			k.pods[1].Status.ContainerStatuses[1].ImageID = "quay.io/argoproj/argoexec@sha256:" + strings.Repeat("4", 64)
		}},
		{"exécuteur tiré sans digest", "pod-etat", func(k *cas) { k.pods[1].Status.ContainerStatuses[1].ImageID = "argoexec:v4.1.6" }},
		{"exécuteur de la configuration changé, pods anciens", "pod-conteneurs", func(k *cas) {
			k.c.ImageExecuteur = "quay.io/argoproj/argoexec@sha256:" + strings.Repeat("5", 64)
		}},
		// T4, après coup : ce qu'un contournement de Strict laisserait sur le pod
		{"autre compte", "pod-compte", func(k *cas) { k.pods[1].Spec.ServiceAccountName = "argo" }},
		{"jeton monté d'office", "pod-compte", func(k *cas) { k.pods[1].Spec.Automount = &vrai }},
		{"jeton non exclu", "pod-compte", func(k *cas) { k.pods[1].Spec.Automount = nil }},
		{"hostNetwork du pod", "pod-hote", func(k *cas) { k.pods[1].Spec.HostNetwork = true }},
		{"hostPID du pod", "pod-hote", func(k *cas) { k.pods[1].Spec.HostPID = true }},
		{"hostIPC du pod", "pod-hote", func(k *cas) { k.pods[1].Spec.HostIPC = true }},
		{"processus partagés", "pod-hote", func(k *cas) { k.pods[1].Spec.ShareProcess = true }},
		{"hostPath", "pod-hote", func(k *cas) {
			k.pods[1].Spec.Volumes = []map[string]any{{"name": "h", "hostPath": map[string]any{"path": "/"}}}
		}},
		{"conteneur éphémère", "pod-hote", func(k *cas) { k.pods[1].Spec.EphemeralContainers = []map[string]any{{"name": "x"}} }},
		{"construction hors Kata", "pod-isolation", func(k *cas) { k.pods[1].Spec.RuntimeClassName = "" }},
		{"autre runtimeClass", "pod-isolation", func(k *cas) { k.pods[0].Spec.RuntimeClassName = "runc" }},
		{"main privilégié hors Kata", "pod-privilege", func(k *cas) { k.main(0).SecurityContext = &Contexte{Privileged: &vrai} }},
		{"capacité ajoutée", "pod-privilege", func(k *cas) {
			x := copie[Contexte](t, map[string]any{"capabilities": map[string]any{"add": []any{"SYS_ADMIN"}}})
			k.main(0).SecurityContext = &x
		}},
		{"autre image", "pod-image", func(k *cas) { k.main(1).Image = "registre.banc/autre@sha256:" + strings.Repeat("3", 64) }},
		{"image par tag", "pod-image", func(k *cas) { k.main(1).Image = "registre.banc/outils:1" }},
		{"autre image d'exécuteur", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.Containers[0].Image = "x@sha256:" + strings.Repeat("3", 64) }},
		{"autre image d'init", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.InitContainers[0].Image = "x@sha256:" + strings.Repeat("3", 64) }},
		{"init privilégié", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.InitContainers[0].SecurityContext = &Contexte{Privileged: &vrai} }},
		{"conteneur en plus", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.Containers = append(k.pods[1].Spec.Containers, Conteneur{Name: "x"}) }},
		{"wait privilégié", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.Containers[0].SecurityContext = &Contexte{Privileged: &vrai} }},
		{"wait absent", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.Containers = k.pods[1].Spec.Containers[1:] }},
		{"deux wait", "pod-conteneurs", func(k *cas) {
			k.pods[1].Spec.Containers = append(k.pods[1].Spec.Containers, k.pods[1].Spec.Containers[0])
		}},
		{"init absent", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.InitContainers = nil }},
		{"deux main", "pod-conteneurs", func(k *cas) { k.pods[1].Spec.Containers[0] = *k.main(1) }},
		{"init en plus", "pod-conteneurs", func(k *cas) {
			k.pods[1].Spec.InitContainers = append(k.pods[1].Spec.InitContainers, k.pods[1].Spec.InitContainers[0])
		}},
		{"autre commande", "pod-commande", func(k *cas) { k.main(1).Command = []string{argoexec, "emissary", "--", "/bin/sh", "-c"} }},
		{"sans emissary", "pod-commande", func(k *cas) { k.main(1).Command = []string{"/bin/sh", "-ec"} }},
		{"autre exécutable d'emissary", "pod-commande", func(k *cas) { k.main(1).Command[0] = "/hostile" }},
		{"autre sous-commande", "pod-commande", func(k *cas) { k.main(1).Command[1] = "wait" }},
		{"second --", "pod-commande", func(k *cas) {
			k.main(1).Command = []string{argoexec, "emissary", "--", "/hostile", "--", "/bin/sh", "-ec"}
		}},
		{"autres arguments", "pod-commande", func(k *cas) { k.main(1).Args = []string{"exit 0"} }},
		{"arguments en plus", "pod-commande", func(k *cas) { k.main(1).Args = append(k.main(1).Args, "x") }},
		{"variable ajoutée", "pod-env", func(k *cas) { k.main(1).Env = append(k.main(1).Env, Variable{Name: "LD_PRELOAD", Value: "/x"}) }},
		{"variable changée", "pod-env", func(k *cas) { k.main(0).Env[1].Value = strings.Repeat("0", 40) }},
		{"variable lue d'un Secret", "pod-env", func(k *cas) {
			k.main(1).Env = append(k.main(1).Env, Variable{Name: "ARGO_X", ValueFrom: map[string]any{"secretKeyRef": map[string]any{"name": "x"}}})
		}},
		{"envFrom", "pod-env", func(k *cas) { k.main(1).EnvFrom = []any{map[string]any{}} }},
		{"jeton d'exécuteur dans main", "pod-montage", func(k *cas) {
			k.main(1).VolumeMounts = append(k.main(1).VolumeMounts, Montage{Name: "exec-sa-token", MountPath: "/x"})
		}},
		{"montage en plus", "pod-montage", func(k *cas) {
			k.main(1).VolumeMounts = append(k.main(1).VolumeMounts, Montage{Name: "zot", MountPath: "/zot"})
		}},
		{"jeton d'exécuteur dans un modèle revu", "pod-montage", func(k *cas) { monterDansModele(t, k, "exec-sa-token", "/x") }},
		{"secrets dans un modèle revu", "pod-montage", func(k *cas) { monterDansModele(t, k, "travail", "/var/run/secrets/x") }},
		{"secrets dans un modèle revu (/run)", "pod-montage", func(k *cas) { monterDansModele(t, k, "travail", "/run/secrets/x") }},
		{"montage rendu inscriptible", "pod-montage", func(k *cas) { k.main(2).VolumeMounts[0].ReadOnly = false }},
		{"sous-dossier changé", "pod-montage", func(k *cas) { k.main(1).VolumeMounts[0].SubPath = "autre" }},
		{"var-run-argo ailleurs", "pod-montage", func(k *cas) { k.main(1).VolumeMounts[1].MountPath = "/usr/bin" }},
		// Sujet
		{"sans digest", "sujet", func(k *cas) { k.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = "" }},
		{"digest et saut de ligne", "sujet", func(k *cas) { k.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = digV + "\n" }},
		{"deux digests", "sujet", func(k *cas) { k.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = digV + digV }},
		{"digest d'une autre étape", "sujet", func(k *cas) {
			k.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = ""
			k.pods[1].Status.ContainerStatuses[0].State.Terminated.Message = digV
		}},
		{"digest dans wait", "sujet", func(k *cas) {
			k.pods[2].Status.ContainerStatuses[0].State.Terminated.Message = ""
			k.pods[2].Status.ContainerStatuses[1].State.Terminated.Message = digV
		}},
	}
	for _, x := range l {
		t.Run(x.nom, func(t *testing.T) {
			k := base(t)
			x.f(k)
			r, err := Evaluer(k.c, k.wf, k.md, k.pods)
			var rf *Refus
			if r != nil || !errors.As(err, &rf) {
				t.Fatalf("attesté, ou erreur sans code : %v", err)
			}
			if rf.Code != x.code {
				t.Fatalf("refus %q, attendu %q (%s)", rf.Code, x.code, rf.Motif)
			}
		})
	}
}

// monterDansModele : le modèle revu lui-même (digest, spec figée et pod) porte ce montage. La revue aurait dû l'écarter.
func monterDansModele(t *testing.T, k *cas, nom, chemin string) {
	m := map[string]any{"name": nom, "mountPath": chemin}
	ct := gab(k.md.Spec, "construire")["container"].(map[string]any)
	ct["volumeMounts"] = append(ct["volumeMounts"].([]any), m)
	a := k.wf.Status.Stocke["arguments"]
	k.wf.Status.Stocke = copie[map[string]any](t, k.md.Spec)
	k.wf.Status.Stocke["arguments"] = a
	cm := k.c.Modeles["banc-v1"]
	cm.SpecSha256, _ = digestSpec(k.md.Spec)
	k.c.Modeles["banc-v1"] = cm
	k.main(1).VolumeMounts = append(k.main(1).VolumeMounts, Montage{Name: nom, MountPath: chemin})
}

// Un pod d'un autre Workflow, présent dans la même liste, ne change rien.
func TestPodsDAutresWorkflows(t *testing.T) {
	k := base(t)
	a, _ := Evaluer(k.c, k.wf, k.md, k.pods)
	autre := copie[Pod](t, k.pods[2])
	autre.Metadata.Labels[etiquetteWF] = "banc-victime"
	autre.Metadata.OwnerReferences[0].UID, autre.Metadata.OwnerReferences[0].Name = uidA, "banc-victime"
	autre.Status.ContainerStatuses[0].State.Terminated.Message = "sha256:" + strings.Repeat("c", 64)
	b, err := Evaluer(k.c, k.wf, k.md, append(k.pods, autre))
	if err != nil || a.Digest != b.Digest {
		t.Fatalf("%v", err)
	}
}

func TestRelire(t *testing.T) {
	l := []struct {
		nom, motif string
		f          func(s map[string]any)
	}{
		{"sortie", "outputs", func(s map[string]any) { gab(s, "construire")["outputs"] = map[string]any{"parameters": []any{}} }},
		{"crochet", "onExit", func(s map[string]any) { s["onExit"] = "main" }},
		{"script", "script", func(s map[string]any) { gab(s, "construire")["script"] = map[string]any{} }},
		{"reprise", "retryStrategy", func(s map[string]any) { gab(s, "construire")["retryStrategy"] = map[string]any{} }},
		{"mémoïsation", "memoize", func(s map[string]any) { gab(s, "construire")["memoize"] = map[string]any{} }},
		{"annexe", "sidecars", func(s map[string]any) { gab(s, "construire")["sidecars"] = []any{} }},
		{"hostPath", "hostPath", func(s map[string]any) { s["volumes"] = []any{map[string]any{"hostPath": map[string]any{}}} }},
		{"expression", "{{inputs", func(s map[string]any) {
			gab(s, "construire")["container"].(map[string]any)["args"] = []any{"{{inputs.parameters.x}}"}
		}},
		{"expression de sortie", "{{tasks", func(s map[string]any) {
			gab(s, "publier")["container"].(map[string]any)["args"] = []any{"a {{workflow.parameters.commit}} {{tasks.construire.outputs.result}}"}
		}},
		{"volume de Secret", "secret interdit", func(s map[string]any) { s["volumes"] = []any{map[string]any{"name": "z", "secret": map[string]any{}}} }},
		{"image par tag", "image par digest", func(s map[string]any) { gab(s, "construire")["container"].(map[string]any)["image"] = "x:1" }},
		{"sans commande", "commande", func(s map[string]any) { delete(gab(s, "construire")["container"].(map[string]any), "command") }},
		{"jeton monté", "automount", func(s map[string]any) { s["automountServiceAccountToken"] = true }},
		{"autre compte", "serviceAccountName", func(s map[string]any) { s["serviceAccountName"] = "argo" }},
		{"gabarit en plus", "rien de plus", func(s map[string]any) {
			s["templates"] = append(s["templates"].([]any), map[string]any{"name": "x"})
		}},
		{"tâche vers un autre gabarit", "gabarit du même nom", func(s map[string]any) {
			gab(s, "main")["dag"].(map[string]any)["tasks"].([]any)[1].(map[string]any)["template"] = "publier"
		}},
		{"condition", "when", func(s map[string]any) {
			gab(s, "main")["dag"].(map[string]any)["tasks"].([]any)[1].(map[string]any)["when"] = "false"
		}},
	}
	for _, x := range l {
		t.Run(x.nom, func(t *testing.T) {
			k := base(t)
			x.f(k.md.Spec)
			if r := strings.Join(Relire(k.md, k.c), " ; "); !strings.Contains(r, x.motif) {
				t.Fatalf("attendu %q, obtenu %q", x.motif, r)
			}
		})
	}
}

func gab(s map[string]any, n string) map[string]any {
	g, _ := gabaritsParNom(s)
	return g[n]
}
