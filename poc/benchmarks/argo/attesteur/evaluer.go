package main

import (
	"fmt"
	"hash/fnv"
	"reflect"
	"regexp"
	"slices"
	"sort"
	"strings"
)

const (
	version        = "0.3.0" // à changer à chaque changement de forme de l'énoncé (règle de Deja, passe A)
	typeEnonce     = "https://in-toto.io/Statement/v1"
	typeProvenance = "https://slsa.dev/provenance/v1"
	typeSignature  = "https://sigstore.dev/cosign/sign/v1"
	etiquetteWF    = "workflows.argoproj.io/workflow"
	noteNoeud      = "workflows.argoproj.io/node-name"
	argoexec       = "/var/run/argo/argoexec"
)

var reImageID = regexp.MustCompile(`\A[^@]+@sha256:[0-9a-f]{64}\z`)

type Descripteur struct {
	URI    string            `json:"uri"`
	Digest map[string]string `json:"digest"`
}

type Sujet struct {
	Name   string            `json:"name"`
	Digest map[string]string `json:"digest"`
}

type Enonce struct {
	Type          string  `json:"_type"`
	Subject       []Sujet `json:"subject"`
	PredicateType string  `json:"predicateType"`
	Predicate     any     `json:"predicate"`
}

type preuvePod struct {
	Etape        string   `json:"etape"`
	Nom          string   `json:"nom"`
	UID          string   `json:"uid"`
	Noeud        string   `json:"noeud"`
	RuntimeClass string   `json:"runtimeClass"`
	Image        string   `json:"image"`
	ImageID      string   `json:"imageID"`
	ExecuteurID  string   `json:"executeurID"` // image de l'exécuteur tirée par le nœud (statut de wait)
	Entrees      []string `json:"-"`           // références épinglées passées à l'étape, dans l'ordre de la configuration
}

// Constat : ce que l'attesteur tient pour établi.
type Constat struct {
	Invocation string
	Depot      string // dépôt d'image, de la configuration
	Digest     string // sha256:…, message de fin de l'étape de publication
	Provenance Enonce
	Signature  Enonce
}

// Evaluer est une fonction pure. Elle ne lit jamais status.nodes : ses sorties viennent des WorkflowTaskResult, que le
// jeton d'exécuteur peut écrire. pods : tous les pods de l'espace de build, la sélection se fait ici.
func Evaluer(c *Config, wf *Workflow, md *Modele, pods []Pod) (*Constat, error) {
	m := &wf.Metadata
	if wf.APIVersion != "argoproj.io/v1alpha1" || wf.Kind != "Workflow" {
		return nil, refus("genre", "%s %s", wf.APIVersion, wf.Kind)
	}
	if m.Namespace != c.Espace {
		return nil, refus("espace", "%q", m.Namespace)
	}
	if !reNom.MatchString(m.Name) || !reUID.MatchString(m.UID) {
		return nil, refus("identite", "nom %q, uid %q", m.Name, m.UID)
	}
	if wf.Status.Phase != "Succeeded" || wf.Status.StartedAt == "" || wf.Status.FinishedAt == "" || m.DeletionTimestamp != "" {
		return nil, refus("etat", "phase %q, fin %q, suppression %q", wf.Status.Phase, wf.Status.FinishedAt, m.DeletionTimestamp)
	}
	nomModele, valeurs, err := specSoumise(wf.Spec)
	if err != nil {
		return nil, err
	}
	cm, ok := c.Modeles[nomModele]
	if !ok {
		return nil, refus("modele", "%q absent de la liste revue", nomModele)
	}
	if len(valeurs) != len(cm.Parametres) {
		return nil, refus("parametres", "%d soumis, %d attendus", len(valeurs), len(cm.Parametres))
	}
	for p, v := range valeurs {
		if r, ok := cm.exprs[p]; !ok || !r.MatchString(v) {
			return nil, refus("parametres", "%q refusé", p)
		}
	}
	if md == nil || md.APIVersion != "argoproj.io/v1alpha1" || md.Kind != "WorkflowTemplate" || md.Metadata.Name != nomModele || md.Metadata.Namespace != c.Espace {
		return nil, refus("modele", "objet %q absent ou étranger", nomModele)
	}
	d, err := digestSpec(md.Spec)
	if err != nil || d != cm.SpecSha256 {
		return nil, refus("modele", "digest %s, revu %s", d, cm.SpecSha256)
	}
	if err := specFigee(wf.Status.Stocke, md.Spec, valeurs); err != nil {
		return nil, err
	}
	preuves, digest, err := jugerPods(c, &cm, wf, md, valeurs, pods)
	if err != nil {
		return nil, err
	}
	inv := fmt.Sprintf("k8s://%s/%s/workflows/%s?uid=%s", c.Cluster, c.Espace, m.Name, m.UID)
	sujet := []Sujet{{cm.DepotImage, map[string]string{"sha256": strings.TrimPrefix(digest, "sha256:")}}}
	deps := []Descripteur{
		{"git+" + valeurs[cm.Source.Depot], map[string]string{"gitCommit": valeurs[cm.Source.Commit]}},
		{fmt.Sprintf("workflowtemplate:%s/%s", c.Espace, nomModele), map[string]string{"sha256": d}},
	}
	// Ordre stable (Deja compare des octets) : entrées par étape triée puis dans l'ordre déclaré, puis images ; un doublon une fois.
	vues := map[string]bool{}
	ajouter := func(ref string) {
		if uri, dg, _ := strings.Cut(ref, "@sha256:"); !vues[ref] {
			vues[ref] = true
			deps = append(deps, Descripteur{"oci://" + uri, map[string]string{"sha256": dg}})
		}
	}
	for _, p := range preuves {
		for _, r := range p.Entrees {
			ajouter(r)
		}
	}
	for _, p := range preuves {
		ajouter(p.ImageID)
	}
	pred := map[string]any{
		"buildDefinition": map[string]any{
			"buildType":          c.TypeConstruction,
			"externalParameters": map[string]any{"spec": wf.Spec},
			"internalParameters": map[string]any{
				"modele": map[string]any{"nom": nomModele, "specSha256": d},
				"pods":   preuves,
			},
			"resolvedDependencies": deps,
		},
		"runDetails": map[string]any{
			// Versions observées seulement : l'exécuteur tiré par les pods (égal à celui de la configuration, contrôlé par
			// jugerPod), et l'attesteur qui juge. La version du contrôleur ne se lit pas dans les pods : elle n'est pas inscrite.
			"builder":  map[string]any{"id": c.Constructeur, "version": map[string]string{"argoexec": preuves[0].ExecuteurID[strings.Index(preuves[0].ExecuteurID, "@")+1:], "attesteur": version}},
			"metadata": map[string]any{"invocationId": inv, "startedOn": wf.Status.StartedAt, "finishedOn": wf.Status.FinishedAt},
		},
	}
	return &Constat{inv, cm.DepotImage, digest,
		Enonce{typeEnonce, sujet, typeProvenance, pred},
		Enonce{typeEnonce, sujet, typeSignature, map[string]any{}}}, nil
}

// specSoumise : un modèle par son nom et des paramètres nom et valeur, rien d'autre. Couvre spec en ligne, entrypoint,
// podSpecPatch, serviceAccountName, artifactGC, arguments.artifacts, clusterScope, shutdown, suspend, etc.
func specSoumise(spec map[string]any) (string, map[string]string, error) {
	for k := range spec {
		if k != "workflowTemplateRef" && k != "arguments" {
			return "", nil, refus("spec", "champ %q interdit", k)
		}
	}
	ref, _ := spec["workflowTemplateRef"].(map[string]any)
	nom, _ := ref["name"].(string)
	if len(ref) != 1 || nom == "" {
		return "", nil, refus("spec", "workflowTemplateRef : seul name est admis")
	}
	args, ok := spec["arguments"].(map[string]any)
	if !ok && spec["arguments"] != nil {
		return "", nil, refus("spec", "arguments illisible")
	}
	for k := range args {
		if k != "parameters" {
			return "", nil, refus("spec", "arguments.%s interdit", k)
		}
	}
	liste, ok := args["parameters"].([]any)
	if !ok && args["parameters"] != nil {
		return "", nil, refus("spec", "arguments.parameters illisible")
	}
	vals := map[string]string{}
	for _, x := range liste {
		p, _ := x.(map[string]any)
		n, ok1 := p["name"].(string)
		v, ok2 := p["value"].(string)
		if _, double := vals[n]; len(p) != 2 || !ok1 || !ok2 || double || strings.Contains(v, "{{") {
			return "", nil, refus("spec", "paramètre %q : nom et valeur texte, une seule fois, sans expression", n)
		}
		vals[n] = v
	}
	return nom, vals, nil
}

// specFigee : la spec que le contrôleur dit avoir exécutée est le modèle revu, plus les valeurs soumises.
func specFigee(stocke, modele map[string]any, valeurs map[string]string) error {
	for k, v := range stocke {
		if k != "arguments" && k != "workflowTemplateRef" && !memeSpec(v, modele[k]) {
			return refus("fige", "champ %q différent du modèle", k)
		}
	}
	for k := range modele {
		if _, ok := stocke[k]; k != "arguments" && !ok {
			return refus("fige", "champ %q du modèle absent", k)
		}
	}
	a, _ := stocke["arguments"].(map[string]any)
	for k := range a {
		if k != "parameters" {
			return refus("fige", "arguments.%s", k)
		}
	}
	l, _ := a["parameters"].([]any)
	figes := map[string]any{}
	for _, x := range l {
		p, _ := x.(map[string]any)
		n, _ := p["name"].(string)
		figes[n] = p["value"]
	}
	for n, v := range valeurs { // les noms attendus, une fois chacun, à la valeur soumise
		if figes[n] != v || len(l) != len(valeurs) {
			return refus("fige", "paramètre %q différent, ou %d figés pour %d soumis", n, len(l), len(valeurs))
		}
	}
	return nil
}

// ajoutsVides : champs que le contrôleur v4.1.6 ajoute, vides, en réécrivant la spec par ses types Go (captures du 24/11/2026).
var ajoutsVides = []string{"arguments", "inputs", "metadata", "name", "outputs", "resources", "status"}

// memeSpec : égalité stricte, aux ajouts vides près, et seulement du côté de la spec figée.
func memeSpec(fige, modele any) bool {
	switch f := fige.(type) {
	case map[string]any:
		m, ok := modele.(map[string]any)
		if !ok {
			return false
		}
		for k, v := range f {
			w, present := m[k]
			o, objet := v.(map[string]any)
			vide := v == "" || objet && len(o) == 0
			if present && !memeSpec(v, w) || !present && !(vide && slices.Contains(ajoutsVides, k)) {
				return false
			}
		}
		for k := range m {
			if _, ok := f[k]; !ok {
				return false
			}
		}
		return true
	case []any:
		m, ok := modele.([]any)
		return ok && slices.EqualFunc(f, m, memeSpec)
	}
	return reflect.DeepEqual(fige, modele)
}

// nomPod : nom v2 d'un pod d'Argo (workflow/util/pod_name.go, v4.1.6). Un identifiant élargi (collision) ou un nom tronqué
// ne correspond pas : refus.
func nomPod(wf, noeud, gabarit string) string {
	h := fnv.New32a()
	h.Write([]byte(noeud))
	return fmt.Sprintf("%s-%s-%d", wf, gabarit, h.Sum32())
}

func jugerPods(c *Config, cm *ConfigModele, wf *Workflow, md *Modele, valeurs map[string]string, pods []Pod) ([]preuvePod, string, error) {
	gabarits, err := gabaritsParNom(md.Spec)
	if err != nil {
		return nil, "", err
	}
	par := map[string]preuvePod{}
	digest := ""
	for i := range pods {
		p := &pods[i]
		o := p.Metadata.OwnerReferences
		etiq := p.Metadata.Labels[etiquetteWF] == wf.Metadata.Name
		proprio := slices.ContainsFunc(o, func(x Proprietaire) bool { return x.UID == wf.Metadata.UID })
		if !etiq && !proprio {
			continue
		}
		if p.Metadata.Namespace != c.Espace || !etiq || len(o) != 1 ||
			o[0] != (Proprietaire{"argoproj.io/v1alpha1", "Workflow", wf.Metadata.Name, wf.Metadata.UID, true}) {
			return nil, "", refus("pod-etranger", "%s", p.Metadata.Name)
		}
		etape, ok := strings.CutPrefix(p.Metadata.Annotations[noteNoeud], wf.Metadata.Name+".")
		ce, attendue := cm.Etapes[etape]
		if !ok || !attendue {
			return nil, "", refus("etapes", "nœud %q inattendu", p.Metadata.Annotations[noteNoeud])
		}
		if _, double := par[etape]; double {
			return nil, "", refus("etapes", "étape %s en double", etape)
		}
		if p.Metadata.Name != nomPod(wf.Metadata.Name, wf.Metadata.Name+"."+etape, etape) {
			return nil, "", refus("pod-nom", "%s pour l'étape %s", p.Metadata.Name, etape)
		}
		var sec *ConfigSecret // le Secret de la configuration ne vaut que pour l'étape de publication
		if etape == cm.Publication {
			sec = cm.Secret
		}
		pr, msg, err := jugerPod(c, &ce, etape, gabarits[etape], p, valeurs, sec)
		if err != nil {
			return nil, "", err
		}
		par[etape] = *pr
		if etape == cm.Publication {
			digest = msg
		}
	}
	for e := range cm.Etapes {
		if _, ok := par[e]; !ok {
			return nil, "", refus("etapes", "pod de l'étape %s absent", e)
		}
	}
	if !reDigest.MatchString(digest) {
		return nil, "", refus("sujet", "message de fin de %s invalide", cm.Publication)
	}
	var l []preuvePod
	for _, p := range par {
		l = append(l, p)
	}
	sort.Slice(l, func(i, j int) bool { return l[i].Etape < l[j].Etape })
	return l, digest, nil
}

func gabaritsParNom(spec map[string]any) (map[string]map[string]any, error) {
	g := map[string]map[string]any{}
	l, _ := spec["templates"].([]any)
	for _, x := range l {
		t, _ := x.(map[string]any)
		n, _ := t["name"].(string)
		if _, double := g[n]; n == "" || double {
			return nil, refus("modele", "gabarit %q sans nom ou en double", n)
		}
		g[n] = t
	}
	return g, nil
}

func substituer(s string, valeurs map[string]string) string {
	var paires []string
	for n, v := range valeurs {
		paires = append(paires, "{{workflow.parameters."+n+"}}", v)
	}
	return strings.NewReplacer(paires...).Replace(s) // un seul passage : une valeur substituée n'est pas relue
}

func textes(v any, valeurs map[string]string) []string {
	l := []string{}
	a, _ := v.([]any)
	for _, x := range a {
		s, _ := x.(string)
		l = append(l, substituer(s, valeurs))
	}
	return l
}

func jugerPod(c *Config, ce *ConfigEtape, etape string, gabarit map[string]any, p *Pod, valeurs map[string]string, sec *ConfigSecret) (*preuvePod, string, error) {
	s, n := &p.Spec, p.Metadata.Name
	if s.ServiceAccountName != c.CompteBuild || s.Automount == nil || *s.Automount {
		return nil, "", refus("pod-compte", "%s : compte %q ou jeton monté d'office", n, s.ServiceAccountName)
	}
	if s.HostNetwork || s.HostPID || s.HostIPC || s.ShareProcess || len(s.EphemeralContainers) > 0 {
		return nil, "", refus("pod-hote", "%s : espace de l'hôte, processus partagés ou conteneur éphémère", n)
	}
	if s.RuntimeClassName != ce.RuntimeClass {
		return nil, "", refus("pod-isolation", "%s : runtimeClass %q, attendue %q", n, s.RuntimeClassName, ce.RuntimeClass)
	}
	for _, v := range s.Volumes {
		if v["hostPath"] != nil {
			return nil, "", refus("pod-hote", "%s : hostPath", n)
		}
		// Passe B (D11) : un volume secret, seulement celui de la configuration, dans le pod de publication. Le nom et
		// secretName sont comparés, pas le volume entier (l'API ajoute defaultMode). Relire ne lit pas les podSpecPatch.
		cle, _ := v["secret"].(map[string]any)
		if v["secret"] != nil && (sec == nil || v["name"] != sec.Volume || cle["secretName"] != sec.SecretName) {
			return nil, "", refus("pod-secret", "%s : volume %v", n, v["name"])
		}
		pj, _ := v["projected"].(map[string]any)
		sources, _ := pj["sources"].([]any)
		for _, x := range sources {
			if y, _ := x.(map[string]any); y["secret"] != nil {
				return nil, "", refus("pod-secret", "%s : source secret du volume projeté %v", n, v["name"])
			}
		}
	}
	ct, _ := gabarit["container"].(map[string]any)
	if ct == nil {
		return nil, "", refus("modele", "gabarit %s sans container", etape)
	}
	var main *Conteneur
	for i := range s.Containers {
		k := &s.Containers[i]
		switch {
		case k.Name == "main" && main == nil:
			main = k
		case k.Name == "wait" && k.Image == c.ImageExecuteur && !privilegie(k):
		default:
			return nil, "", refus("pod-conteneurs", "%s : conteneur %q", n, k.Name)
		}
	}
	for i := range s.InitContainers {
		if k := &s.InitContainers[i]; k.Name != "init" || k.Image != c.ImageExecuteur || privilegie(k) {
			return nil, "", refus("pod-conteneurs", "%s : init %q", n, k.Name)
		}
	}
	if main == nil || len(s.Containers) != 2 || len(s.InitContainers) != 1 {
		return nil, "", refus("pod-conteneurs", "%s : main, wait et init attendus", n)
	}
	if img, _ := ct["image"].(string); main.Image != img || !reImage.MatchString(img) {
		return nil, "", refus("pod-image", "%s : %q", n, main.Image)
	}
	if privilegie(main) && !ce.Privilegie {
		return nil, "", refus("pod-privilege", "%s : main privilégié ou à capacités ajoutées", n)
	}
	// Commande : celle de l'emissary (argoexec emissary … --), puis celle du gabarit ; arguments du gabarit, substitués.
	i := slices.Index(main.Command, "--")
	cmd := textes(ct["command"], valeurs)
	if i < 2 || main.Command[0] != argoexec || main.Command[1] != "emissary" || len(cmd) == 0 || !slices.Equal(main.Command[i+1:], cmd) {
		return nil, "", refus("pod-commande", "%s : commande", n)
	}
	if !slices.Equal(main.Args, textes(ct["args"], valeurs)) {
		return nil, "", refus("pod-commande", "%s : arguments", n)
	}
	if len(main.EnvFrom) > 0 {
		return nil, "", refus("pod-env", "%s : envFrom", n)
	}
	noms := map[string]bool{}
	for _, e := range main.Env {
		argo := strings.HasPrefix(e.Name, "ARGO_") || e.Name == "TRACEPARENT" || e.Name == "TRACESTATE"
		if e.ValueFrom != nil && e.ValueFrom["fieldRef"] == nil || !argo && !envDuGabarit(ct, e) || noms[e.Name] {
			return nil, "", refus("pod-env", "%s : variable %s", n, e.Name)
		}
		noms[e.Name] = true // en double, le conteneur ne verrait que la dernière
	}
	// Passe B : chaque variable du gabarit est dans main, à sa valeur substituée (les captures a et b le font toutes).
	l, _ := ct["env"].([]any)
	for _, x := range l {
		g, _ := x.(map[string]any)
		val, _ := g["value"].(string)
		if !slices.ContainsFunc(main.Env, func(v Variable) bool {
			return v.Name == g["name"] && v.ValueFrom == nil && v.Value == substituer(val, valeurs)
		}) {
			return nil, "", refus("pod-env", "%s : variable %v du gabarit absente de main", n, g["name"])
		}
	}
	// Entrées : déclarées dans la configuration, passées à l'étape par le gabarit revu (dont main a les variables, ci-dessus).
	var entrees []string
	for _, v := range ce.Entrees {
		r, ok := entreeDuGabarit(ct, v)
		if !ok {
			return nil, "", refus("entree", "%s : %s absente du gabarit, en double, ou sans digest", n, v)
		}
		entrees = append(entrees, r)
	}
	for _, v := range main.VolumeMounts {
		if v.Name == "var-run-argo" && v.MountPath == "/var/run/argo" {
			continue
		}
		if !montageDuGabarit(ct, v) || v.Name == "exec-sa-token" || strings.HasPrefix(v.MountPath, "/var/run/secrets") || strings.HasPrefix(v.MountPath, "/run/secrets") {
			return nil, "", refus("pod-montage", "%s : %s sur %s", n, v.Name, v.MountPath)
		}
	}
	if p.Status.Phase != "Succeeded" {
		return nil, "", refus("pod-etat", "%s : %s", n, p.Status.Phase)
	}
	vus := map[string]bool{}
	var img, exe, msg string
	for _, st := range p.Status.ContainerStatuses {
		t := st.State.Terminated
		if t == nil || t.ExitCode != 0 || st.RestartCount != 0 || vus[st.Name] {
			return nil, "", refus("pod-etat", "%s : conteneur %s", n, st.Name)
		}
		vus[st.Name] = true
		if st.Name == "main" {
			img, msg = strings.TrimPrefix(st.ImageID, "docker-pullable://"), t.Message
		}
		if st.Name == "wait" {
			exe = strings.TrimPrefix(st.ImageID, "docker-pullable://")
		}
	}
	// Sans statut de wait, exe est vide : la garde de son digest couvre aussi l'absence (passe A, garde « !vus["wait"] » retirée).
	if len(vus) != 2 || !reImageID.MatchString(img) || !reImageID.MatchString(exe) {
		return nil, "", refus("pod-etat", "%s : statuts incomplets ou image sans digest", n)
	}
	// Le digest tiré par le nœud est celui du gabarit (à confirmer en kind sur une image multi-architecture).
	if img[strings.Index(img, "@"):] != main.Image[strings.Index(main.Image, "@"):] {
		return nil, "", refus("pod-image", "%s : tirée %s, gabarit %s", n, img, main.Image)
	}
	// L'exécuteur tiré est celui de la configuration : c'est lui que l'énoncé inscrit.
	if exe[strings.Index(exe, "@"):] != c.ImageExecuteur[strings.Index(c.ImageExecuteur, "@"):] {
		return nil, "", refus("pod-image", "%s : exécuteur tiré %s, configuration %s", n, exe, c.ImageExecuteur)
	}
	return &preuvePod{etape, n, p.Metadata.UID, s.NodeName, s.RuntimeClassName, main.Image, img, exe, entrees}, msg, nil
}

// entreeDuGabarit : la référence que le gabarit passe par la variable v, une seule fois, littérale et épinglée par digest
// (reImage exclut un tag seul et toute expression {{…}}).
func entreeDuGabarit(ct map[string]any, v string) (string, bool) {
	l, _ := ct["env"].([]any)
	var r []string
	for _, x := range l {
		if e, _ := x.(map[string]any); e["name"] == v {
			s, _ := e["value"].(string)
			r = append(r, s)
		}
	}
	if len(r) != 1 || !reImage.MatchString(r[0]) {
		return "", false
	}
	return r[0], true
}

func privilegie(k *Conteneur) bool {
	s := k.SecurityContext
	return s != nil && (s.Privileged != nil && *s.Privileged || s.Capabilities != nil && len(s.Capabilities.Add) > 0)
}

// envDuGabarit : le nom vient du gabarit, sans valueFrom. La valeur est jugée par le contrôle de présence de jugerPod (passe B :
// un nom une seule fois dans main, chaque variable du gabarit à sa valeur substituée) ; la comparer ici aussi était redondant
// (mutation survivante au passage 16), elle est retirée.
func envDuGabarit(ct map[string]any, v Variable) bool {
	l, _ := ct["env"].([]any)
	return slices.ContainsFunc(l, func(x any) bool {
		e, _ := x.(map[string]any)
		return e["name"] == v.Name && e["valueFrom"] == nil && v.ValueFrom == nil
	})
}

func montageDuGabarit(ct map[string]any, m Montage) bool {
	l, _ := ct["volumeMounts"].([]any)
	return slices.ContainsFunc(l, func(x any) bool {
		e, _ := x.(map[string]any)
		sous, _ := e["subPath"].(string)
		ro, _ := e["readOnly"].(bool)
		return e["name"] == m.Name && e["mountPath"] == m.MountPath && sous == m.SubPath && ro == m.ReadOnly
	})
}

// Relire : contrôle d'un modèle avant son entrée dans la liste revue. Interdit ce que l'attesteur ne sait pas juger.
func Relire(md *Modele, c *Config) []string {
	interdits := strings.Fields("outputs onExit hooks withItems withParam withSequence resource http plugin data suspend daemon " +
		"containerSet script retryStrategy sidecars initContainers templateRef inline envFrom valueFrom when steps memoize hostNetwork " +
		"hostPath podMetadata hostAliases inputs continueOn artifactRepositoryRef synchronization workflowTemplateRef templateDefaults secret projected")
	l := []string{}
	var visiter func(chemin string, v any)
	visiter = func(chemin string, v any) {
		switch x := v.(type) {
		case map[string]any:
			for k, w := range x {
				if slices.Contains(interdits, k) {
					l = append(l, chemin+"."+k+" interdit")
				}
				visiter(chemin+"."+k, w)
			}
		case []any:
			for i, w := range x {
				visiter(fmt.Sprintf("%s[%d]", chemin, i), w)
			}
		case string:
			for r := x; strings.Contains(r, "{{"); {
				_, r, _ = strings.Cut(r, "{{")
				var e string
				e, r, _ = strings.Cut(r, "}}")
				if !strings.HasPrefix(e, "workflow.parameters.") {
					l = append(l, chemin+" : expression {{"+e+"}}")
				}
			}
		}
	}
	visiter("spec", md.Spec)
	if md.Spec["serviceAccountName"] != c.CompteBuild || md.Spec["automountServiceAccountToken"] != false {
		l = append(l, "spec : serviceAccountName "+c.CompteBuild+" et automountServiceAccountToken false exigés")
	}
	cm, ok := c.Modeles[md.Metadata.Name]
	g, err := gabaritsParNom(md.Spec)
	if !ok || err != nil {
		return append(l, "modèle absent de la configuration ou gabarits illisibles")
	}
	entree, _ := md.Spec["entrypoint"].(string)
	dag, _ := g[entree]["dag"].(map[string]any)
	taches, _ := dag["tasks"].([]any)
	vues := map[string]bool{}
	for _, x := range taches {
		t, _ := x.(map[string]any)
		n, _ := t["name"].(string)
		if _, attendue := cm.Etapes[n]; !attendue || vues[n] || t["template"] != n || t["arguments"] != nil {
			l = append(l, fmt.Sprintf("tâche %q : une étape attendue, gabarit du même nom, sans arguments", n))
		}
		vues[n] = true
	}
	for e, ce := range cm.Etapes {
		ct, _ := g[e]["container"].(map[string]any)
		img, _ := ct["image"].(string)
		cmd, _ := ct["command"].([]any)
		if !vues[e] || !reImage.MatchString(img) || len(cmd) == 0 {
			l = append(l, fmt.Sprintf("étape %q : tâche, image par digest et commande exigées", e))
		}
		for _, v := range ce.Entrees {
			if _, ok := entreeDuGabarit(ct, v); !ok {
				l = append(l, fmt.Sprintf("étape %q : entrée %s absente, en double ou sans digest", e, v))
			}
		}
	}
	if len(g) != len(cm.Etapes)+1 {
		l = append(l, "gabarits : le DAG et les étapes attendues, rien de plus")
	}
	if s := cm.Secret; s != nil {
		l = secretRevu(md.Spec, cm.Publication, s, l)
	}
	sort.Strings(l)
	return l
}

// secretRevu (D11) : lève l'interdit de secret au seul endroit admis, templates[publication].volumes[j].secret valant
// exactement {secretName} ; ce volume n'est monté que par le gabarit de publication, en lecture seule.
func secretRevu(spec map[string]any, publication string, s *ConfigSecret, l []string) []string {
	gabarits, _ := spec["templates"].([]any)
	for i, x := range gabarits {
		t, _ := x.(map[string]any)
		vols, _ := t["volumes"].([]any)
		for j, y := range vols {
			v, _ := y.(map[string]any)
			cle, _ := v["secret"].(map[string]any)
			if t["name"] == publication && v["name"] == s.Volume && len(v) == 2 && len(cle) == 1 && cle["secretName"] == s.SecretName {
				l = slices.DeleteFunc(l, func(m string) bool { return m == fmt.Sprintf("spec.templates[%d].volumes[%d].secret interdit", i, j) })
			}
		}
		ct, _ := t["container"].(map[string]any)
		montages, _ := ct["volumeMounts"].([]any)
		for _, y := range montages {
			if m, _ := y.(map[string]any); m["name"] == s.Volume && (t["name"] != publication || m["readOnly"] != true) {
				l = append(l, fmt.Sprintf("gabarit %v : volume %s monté hors publication ou en écriture", t["name"], s.Volume))
			}
		}
	}
	return l
}
