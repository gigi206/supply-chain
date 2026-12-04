#!/usr/bin/env python3
"""Banc Argo : chaque garde de l'attesteur, retirée seule, doit faire échouer au moins un test.

Usage : mutations.py <go> [attesteur|rattrapage]. Une mutation qui survit est une garde non testée (ou redondante), listée en
fin de journal. La cible rattrapage (jalon 1b de l'ADR 0008) porte sur rattrapage/.
"""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

go = sys.argv[1]
os.environ["GOROOT"] = str(pathlib.Path(go).parent.parent)   # le lanceur python de mise remet GOROOT en 1.24.7
cible = sys.argv[2] if len(sys.argv) > 2 else "attesteur"
if cible not in ("attesteur", "rattrapage"):
    sys.exit(f"cible inconnue : {cible}")
ici = pathlib.Path(__file__).resolve().parent / cible
E, D, C, M, F = "evaluer.go", "dsse.go", "clients.go", "main.go", "config.go"
mutations = [
    (E, 'wf.APIVersion != "argoproj.io/v1alpha1" || wf.Kind != "Workflow"', "false"),
    (E, "m.Namespace != c.Espace {", "false {"),
    (E, "!reNom.MatchString(m.Name) || ", ""),
    (E, " || !reUID.MatchString(m.UID)", ""),
    (E, 'wf.Status.Phase != "Succeeded" || ', ""),
    (E, ' || wf.Status.FinishedAt == ""', ""),
    (E, ' || m.DeletionTimestamp != ""', ""),
    (E, "len(valeurs) != len(cm.Parametres)", "false"),
    (E, "!ok || !r.MatchString(v)", "!ok || r == nil || len(v) < 0"),
    (E, "md == nil || ", ""),
    (E, " || md.Metadata.Name != nomModele", ""),
    (E, " || md.Metadata.Namespace != c.Espace", ""),
    (E, "err != nil || d != cm.SpecSha256", "err != nil"),
    (E, 'k != "workflowTemplateRef" && k != "arguments"', "false"),
    (E, 'len(ref) != 1 || nom == ""', 'nom == ""'),
    (E, '\t\tif k != "parameters" {\n\t\t\treturn "", nil, refus("spec"', '\t\tif false {\n\t\t\treturn "", nil, refus("spec"'),
    (E, "len(p) != 2 || !ok1", "!ok1"),
    (E, " || double || strings.Contains(v", " || double && false || strings.Contains(v"),
    (E, ' || strings.Contains(v, "{{")', ""),
    (E, " && !memeSpec(v, modele[k]) {", " && v == nil {"),
    (E, "present && !memeSpec(v, w) || ", "present && w == nil || "),
    (E, "!(vide && slices.Contains(ajoutsVides, k))", "!vide"),
    (E, "!(vide && slices.Contains(ajoutsVides, k))", "!(vide || slices.Contains(ajoutsVides, k))"),
    (E, "return ok && slices.EqualFunc(f, m, memeSpec)", "return ok && len(m) >= 0"),
    (E, "if _, ok := f[k]; !ok {", "if _, ok := f[k]; !ok && false {"),
    (E, 'k != "arguments" && !ok {', "!ok && false {"),
    (E, '\t\tif k != "parameters" {\n\t\t\treturn refus("fige"', '\t\tif false {\n\t\t\treturn refus("fige"'),
    (E, " || len(l) != len(valeurs)", ""),
    (E, "figes[n] != v || ", "len(v) < 0 || "),
    (E, "if !etiq && !proprio {", "if _ = proprio; !etiq {"),
    (E, "if !etiq && !proprio {", "if !proprio {"),
    (E, "p.Metadata.Namespace != c.Espace || !etiq", "!etiq"),
    (E, " || !etiq || len(o) != 1", " || len(o) != 1"),
    (E, "len(o) != 1 ||\n", "len(o) < 1 ||\n"),
    (E, 'wf.Metadata.UID, true})', 'wf.Metadata.UID, o[0].Controller})'),
    (E, "if !ok || !attendue {", "if _ = attendue; !ok {"),
    (E, "_, double := par[etape]; double", "_, double := par[etape]; double && false"),
    (E, 'p.Metadata.Name != nomPod(', '"" == nomPod('),
    (E, "if _, ok := par[e]; !ok {", "if false {"),
    (E, "!reDigest.MatchString(digest)", "false"),
    (E, "if etape == cm.Publication {\n\t\t\tdigest = msg", 'if msg != "" {\n\t\t\tdigest = msg'),  # passe B : motif allongé, un second « if etape == cm.Publication » existe
    (E, "s.ServiceAccountName != c.CompteBuild || s.Automount", "s.Automount"),
    (E, "s.Automount == nil || *s.Automount", "s.Automount != nil && *s.Automount"),
    (E, " || *s.Automount {", " {"),
    (E, "s.HostNetwork || ", ""),
    (E, "s.HostPID || ", ""),
    (E, "s.HostIPC || ", ""),
    (E, "s.ShareProcess || ", ""),
    (E, " || len(s.EphemeralContainers) > 0", ""),
    (E, "s.RuntimeClassName != ce.RuntimeClass", "false"),
    (E, 'v["hostPath"] != nil', "v == nil"),
    (E, 'k.Name == "main" && main == nil', 'k.Name == "main"'),
    (E, 'k.Name == "wait" && k.Image == c.ImageExecuteur', 'k.Name == "wait"'),
    (E, 'ImageExecuteur && !privilegie(k):', "ImageExecuteur:"),
    (E, 'k.Name != "init" || k.Image != c.ImageExecuteur', 'k.Name != "init"'),
    (E, 'c.ImageExecuteur || privilegie(k) {', "c.ImageExecuteur {"),
    (E, " || len(s.Containers) != 2", ""),
    (E, " || len(s.InitContainers) != 1", ""),
    (E, "main.Image != img || ", ""),
    (E, "privilegie(main) && !ce.Privilegie", "false"),
    (E, " || main.Command[0] != argoexec", ""),
    (E, ' || main.Command[1] != "emissary"', ""),
    (E, " || !slices.Equal(main.Command[i+1:], cmd)", ""),
    (E, '!slices.Equal(main.Args, textes(ct["args"], valeurs))', "false"),
    (E, "len(main.EnvFrom) > 0", "false"),
    (E, 'e.ValueFrom != nil && e.ValueFrom["fieldRef"] == nil || ', ""),
    (E, "!argo && !envDuGabarit(ct, e)", "!argo && ct == nil"),
    # passe B : « && substituer(val, valeurs) == v.Value » (envDuGabarit) retirée, redondante avec le contrôle de présence
    # (survivait au passage 16), avec sa mutation.
    (E, "!montageDuGabarit(ct, v) || ", ""),
    (E, ' || v.Name == "exec-sa-token"', ""),
    (E, ' && v.MountPath == "/var/run/argo"', ""),
    (E, " && sous == m.SubPath", " && len(sous) >= 0"),
    (E, " && ro == m.ReadOnly", " && (ro || !ro)"),
    (E, 'p.Status.Phase != "Succeeded"', "false"),
    (E, "t == nil || t.ExitCode != 0", "t == nil"),
    (E, " || st.RestartCount != 0", ""),
    # jalon 1a, passe A : garde « || !vus["wait"] » retirée, redondante avec celle du digest de l'exécuteur (survivait au passage 11)
    (E, ' || strings.HasPrefix(v.MountPath, "/var/run/secrets")', ""),
    (E, ' || strings.HasPrefix(v.MountPath, "/run/secrets")', ""),
    (E, " || vus[st.Name] {", " {"),
    (E, "len(vus) != 2 || ", ""),
    (E, " || !reImageID.MatchString(img)", ""),
    (E, 'if img[strings.Index(img, "@"):] != main.Image[strings.Index(main.Image, "@"):] {', "if false {"),
    (E, 'md.Spec["automountServiceAccountToken"] != false', "false"),
    (E, 'md.Spec["serviceAccountName"] != c.CompteBuild || ', ""),
    (E, "if slices.Contains(interdits, k) {", "if slices.Contains(interdits, k) && false {"),
    (E, '!strings.HasPrefix(e, "workflow.parameters.")', "false"),
    (E, '|| t["template"] != n ', ""),
    (E, "len(g) != len(cm.Etapes)+1", "false"),
    (E, "!vues[e] || !reImage.MatchString(img) || len(cmd) == 0", "!vues[e] || len(img) < 0 || len(cmd) == 0"),
    (E, "!reImage.MatchString(img) || len(cmd) == 0 {", "!reImage.MatchString(img) || len(cmd) < 0 {"),
    (E, "s.Privileged != nil && *s.Privileged || ", ""),
    (E, " || s.Capabilities != nil && len(s.Capabilities.Add) > 0", ""),
    (D, "if !verifier(k, charge, sig) {", "if false {"),
    (D, "err != nil || !verifier(k, charge, sig)", "err != nil || len(sig) == 0"),
    (C, 'st != 200 || "sha256:"+sha(b) != digest', "st != 200"),
    # jalon 1a, passe A (03/12) : l'ancienne mutation « err == nil && bytes.Equal(c, charge) » visait le code d'avant ;
    # remplacée par les gardes de dejaAtteste et d'invocation, puis celles de l'exécuteur observé dans jugerPod.
    (C, "if bytes.Equal(c, charge) {", "if !bytes.Equal(c, charge) && false {"),
    # passe A, suite (règle corrigée après la mesure de la montée 0.1.0 → 0.2.0) : trois mutations de la normalisation
    # retirée (« inv != "" && i == inv », « bytes.Equal(n, norme) », « delete(b, "version") ») remplacées par celles-ci.
    (C, 'if inv == "" || i != inv {', "if i != inv {"),
    (C, "if v != ver {", "if v != ver && false {"),
    (C, "divergent = true", "divergent = false"),
    (C, "e.Type != typeEnonce || ", ""),
    (C, " || e.PredicateType != typeProvenance", ""),
    (E, " || !reImageID.MatchString(exe)", ""),
    (E, 'exe[strings.Index(exe, "@"):] != c.ImageExecuteur[strings.Index(c.ImageExecuteur, "@"):]', "false"),
    (E, 'if st.Name == "wait" {', "if false {"),
    (C, "err != nil || u.Host != base.Host", "err != nil"),
    (C, "return http.ErrUseLastResponse", "return nil"),
    (M, "if err != nil || deja {", "if err != nil || deja && false {"),
    # jalon 1a, passe B (04/12) : entrées épinglées, environnement de main, Secret de publication, ordre de l'énoncé, configuration.
    (F, 'v == "" || ', ""),
    (F, 'strings.HasPrefix(v, "ARGO_") || ', 'strings.HasPrefix(v, "ARGO_") && false || '),
    (F, ' || v == "TRACEPARENT"', ""),
    (F, ' || v == "TRACESTATE"', ""),
    (F, " || vues[v] {", " {"),
    (F, 's.Volume == "" || ', ""),
    (F, 's.SecretName == "" || ', ""),
    (F, " || m.Etapes[m.Publication].Privilegie)", ")"),
    (E, "if etape == cm.Publication {\n\t\t\tsec = cm.Secret", 'if etape != "" {\n\t\t\tsec = cm.Secret'),
    (E, "sec == nil || v[", "false || v["),
    (E, ' || v["name"] != sec.Volume', ""),
    (E, ' || cle["secretName"] != sec.SecretName', ' || cle["secretName"] != sec.SecretName && false'),
    (E, 'y["secret"] != nil {', 'y["secret"] != nil && false {'),
    (E, " || noms[e.Name] {", " {"),
    (E, 'return v.Name == g["name"] && v.ValueFrom == nil && v.Value == substituer(val, valeurs)\n', "return len(val) >= 0\n"),
    (E, 'v.Name == g["name"] && v.ValueFrom == nil && ', 'v.Name == g["name"] && '),
    (E, ' && v.Value == substituer(val, valeurs)\n', " && len(val) >= 0\n"),
    (E, "r, ok := entreeDuGabarit(ct, v)\n\t\tif !ok {", "r, ok := entreeDuGabarit(ct, v)\n\t\tif !ok && false {"),
    (E, "len(r) != 1 || ", "len(r) == 0 || "),
    (E, " || !reImage.MatchString(r[0])", ""),
    (E, "if _, ok := entreeDuGabarit(ct, v); !ok {", "if _, ok := entreeDuGabarit(ct, v); !ok && false {"),
    (E, "if s := cm.Secret; s != nil {", "if s := cm.Secret; s != nil && false {"),
    (E, 't["name"] == publication && ', ""),
    (E, 'v["name"] == s.Volume && ', ""),
    (E, "len(v) == 2 && ", ""),
    (E, "len(cle) == 1 && ", ""),
    (E, ' && cle["secretName"] == s.SecretName', ""),
    (E, 't["name"] != publication || m["readOnly"]', 'm["readOnly"]'),
    (E, ' || m["readOnly"] != true)', ")"),
    (E, "!vues[ref] {", "true {"),
]
# Jalon 1b : gardes du rattrapage (rattrapage/). La borne de la boucle JOINT n'est pas mutée : une boucle sans fin
# bloquerait go test jusqu'à son délai.
R, MR = "rattrapage.go", "main.go"
mutations_rattrapage = [
    (R, "!reDNS.MatchString(r.Prefixe) || ", ""),
    (R, " || len(r.Prefixe)+1+40 > maxNom", ""),
    (R, "maxNom  = 52 //", "maxNom  = 53 //"),
    (R, "!reDNS.MatchString(r.Modele) || ", ""),
    (R, " || !reDNS.MatchString(r.Espace)", ""),
    (R, " || r.Essais < 1", ""),
    (R, ' || strings.TrimSpace(string(jeton)) == ""', ""),
    (R, "if !racines.AppendCertsFromPEM(pem) {", "if !racines.AppendCertsFromPEM(pem) && false {"),
    (R, "CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },", ""),
    (R, 'req.Header.Set("Authorization", "Bearer "+s.jeton)', "_ = s.jeton"),
    (R, "if err != nil || code != http.StatusOK {", "if err != nil {"),
    (R, "if e1 == nil && e2 == nil && a == http.StatusOK && b == http.StatusOK {", "if e1 == nil && e2 == nil {"),
    (R, "d.FullName != r.Depot || ", ""),
    (R, " || !reURL.MatchString(d.CloneURL)", ""),
    (R, "br.Name != r.Branche || ", ""),
    (R, " || !reCommit.MatchString(commit)", ""),
    (R, "json.Unmarshal(b, &w) != nil || ", ""),
    (R, " || !memeSpec(w.Spec, attendue(r.Modele, d.CloneURL, commit))", ""),
    (R, "return reflect.DeepEqual(a, b)", "return reflect.DeepEqual(a, a)"),   # passage 1 : « return true » ne compilait pas (import)
    (R, "case err != nil || code != http.StatusNotFound:", "case err != nil:"),
    (R, "case err == nil && code == http.StatusCreated:", "case err == nil:"),
    (R, "case err == nil && code == http.StatusConflict:", "case false:"),
    (R, 'map[string]string{label: "rattrapage"}', "nil"),
    (R, '[]parametre{{"depot", depot}, {"commit", commit}}', '[]parametre{{"commit", commit}, {"depot", depot}}'),
    (MR, 'if *x.v = get(x.nom); *x.v == "" {', "if *x.v = get(x.nom); false {"),
    (MR, 'if hote == "" || port == "" {', 'if hote == "" {'),
]
if cible == "rattrapage":
    mutations = mutations_rattrapage
survivantes, absentes = [], []
# Témoin : la copie non modifiée doit passer. Sans lui, un fichier absent de la copie « tue » toutes les mutations (passages 6 et 7).
with tempfile.TemporaryDirectory(dir=pathlib.Path.home() / ".cache/supply-chain-argo-l3") as t:
    shutil.copytree(ici, pathlib.Path(t) / "a")
    r = subprocess.run([go, "test", "-count=1", "./..."], cwd=pathlib.Path(t) / "a", capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit("KO   témoin : la copie non modifiée échoue\n" + (r.stdout + r.stderr)[:600])
    print("témoin : copie non modifiée, tests réussis", flush=True)
for n, (f, avant, apres) in enumerate(mutations, 1):
    with tempfile.TemporaryDirectory(dir=pathlib.Path.home() / ".cache/supply-chain-argo-l3") as t:
        d = pathlib.Path(t) / "a"
        shutil.copytree(ici, d)
        s = (d / f).read_text()
        if s.count(avant) != 1:
            absentes.append((n, f, avant, s.count(avant)))
            continue
        (d / f).write_text(s.replace(avant, apres, 1))
        r = subprocess.run([go, "test", "-count=1", "./..."], cwd=d, capture_output=True, text=True)
        tuee = r.returncode != 0
        compile_ko = "[build failed]" in r.stdout + r.stderr
        etat = "COMPILE" if compile_ko else ("tuée" if tuee else "SURVIT")
        if etat != "tuée":
            survivantes.append((n, etat, f, avant, (r.stdout + r.stderr)[:200] if compile_ko else ""))
        print(f"{n:3} {etat:8} {f} : {avant[:90]!r} -> {apres[:40]!r}", flush=True)
print(f"mutations : {len(mutations)} ; non tuées : {len(survivantes)} ; motif introuvable ou multiple : {len(absentes)}")
for x in survivantes + absentes:
    print("    ", x)
sys.exit(1 if survivantes or absentes else 0)
