"""Cas du jugement des images : provenances de la forme réelle (f5e6bcb0, allégée), voie deb, verdicts réels rejoués, sélection, abîmes
systématiques. Un cas : {"ref", "source", "signatures", "enonces", "fermetures"} ; les contenus pipelineTask y sont des objets sous la clé
« _tache », encodés par prêt(). L'attendu vient de l'oracle."""
import base64, copy, json, re

REG = "sc-stockage.poc.test:5000"
D = "f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7"
DEPOT = f"{REG}/builds/sample-app"
GIT, REV = f"https://sc-stockage.poc.test:3000/workspace/sample-app.git", "6391fd437f26696847041be3226bbbf633f55a2f"
SOURCE = {"git": {"url": GIT, "revision": REV}}
F, FD = "74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd", "0" * 63 + "d"
DF, DFD = f"{REG}/builds/fermetures/sample-app", f"{REG}/builds/fermetures/deb"
AUTRE = "1" * 64
BUILDER = "https://supply-chain.example/builders/tekton-chains@v1"
V1, TEKTON = "https://slsa.dev/provenance/v1", "https://tekton.dev/chains/v2/slsa-tekton"
REVUS = {"preparer-entrees": "2070d601ae3c8df5f96500a3b05b1bdd8fb4441134cca31d20982a3fa098ebe4", "construire-image": "4dcbc4b7468137d894bb40085b32b9cc816a37bfece3204ed06466ee4741eb6b",
         "publier-image": "d21931f3807b4306a55a20488c9c6db1ef33613fa3143207f95fd7428c16b36b", "prefetch-gomod": "5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c",
         "publier-fermeture": "7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135", "prefetch-deb": "4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5",
         "preparer-deb": "588617b8382513c3aa5b2d79de8f45324ab6cfdc2b6009664ab0a50e1123c492", "construire-deb": "3726ff0b116cb6f4e13a44de69ca7a9be84061f4f70585783932f2685c79d10a",
         "publier-essai": "836cd080991d54ef49c86f5ae8c61421c4fddf615e2e981049c4febb6cea5849"}


def R(n, v):
    return {"name": n, "type": "string" if isinstance(v, str) else "array" if isinstance(v, list) else "object", "value": v}


def oci(depot, d):
    return {"uri": f"oci://{depot}", "digest": f"sha256:{d}"}


def tr(nom, pt, resultats=None, params=None, kata=False, digest=None, bundle=None):
    x = {"metadata": {"name": f"run-{pt}", "labels": {"tekton.dev/pipelineTask": pt, "tekton.dev/task": nom}},
         "spec": {"taskRef": {"resolver": "bundles", "params": [{"name": "bundle", "value": bundle or f"{REG}/tekton/tasks/{nom}@sha256:{digest or REVUS.get(nom, AUTRE)}"},
                                                               {"name": "name", "value": nom}, {"name": "kind", "value": "task"}]},
                  "serviceAccountName": "construction"},
         "status": {"conditions": [{"type": "Succeeded", "status": "True"}, {"type": "TrustedResourcesVerified", "status": "True"}], "steps": [{"name": "pas"}]}}
    if kata:
        x["spec"]["podTemplate"] = {"runtimeClassName": "kata"}
    if params:
        x["spec"]["params"] = [{"name": a, "value": b} for a, b in params]
    if resultats:
        x["status"]["results"] = resultats
    return x


def dep(x):
    return {"name": "pipelineTask", "uri": "oci://" + REG, "digest": {"sha256": AUTRE}, "_tache": x}


def prov(taches, sujet=DEPOT, digest=D, fin="2026-11-24T13:27:42Z", deps=None, run="pipelineRef"):
    return {"_type": "https://in-toto.io/Statement/v1", "subject": [{"name": sujet, "digest": {"sha256": digest}}], "predicateType": V1,
            "predicate": {"buildDefinition": {"buildType": TEKTON, "externalParameters": {"runSpec": {run: {"resolver": "bundles"}, "params": []}}, "internalParameters": {"labels": {"a": "b"}},
                                              "resolvedDependencies": [{"name": "pipeline", "uri": f"{REG}/tekton/pipelines/x", "digest": {"sha256": AUTRE}}] + [dep(x) for x in taches]
                                              + (deps if deps is not None else [{"name": "inputs/result", "uri": f"git+{GIT}", "digest": {"sha1": REV}},
                                                                                {"name": "inputs/result", "uri": f"oci://{DF}", "digest": {"sha256": F}}])},
                          "runDetails": {"builder": {"id": BUILDER}, "metadata": {"invocationId": "i", "startedOn": "2026-11-24T13:00:00Z", "finishedOn": fin},
                                         "byproducts": [{"name": "taskRunResults/x", "mediaType": "application/json", "content": "IngiCg=="}]}}}


def preparer(**k):
    return tr("preparer-entrees", "preparer", [R("CHAINS-GIT_URL", GIT), R("CHAINS-GIT_COMMIT", REV), R("FERMETURE_ARTIFACT_INPUTS", oci(DF, F))], [("depot", GIT), ("fermeture", f"{DF}@sha256:{F}")], **k)


def construire(**k):
    return tr("construire-image", "construire", [R("DIGEST_CONSTRUIT", f"sha256:{D}")], kata=k.pop("kata", True), **k)


def publier(resultats=None, params=None, **k):
    return tr("publier-image", "publier", [R("IMAGE_DIGEST", f"sha256:{D}"), R("IMAGE_URL", DEPOT)] if resultats is None else resultats,
              [("image", DEPOT), ("digest", f"sha256:{D}")] if params is None else params, **k)


def taskrun(fin="2026-11-24T13:27:42Z"):
    return prov([], run="taskRef", deps=[{"name": "task", "uri": f"{REG}/tekton/tasks/publier-image", "digest": {"sha256": AUTRE}}], fin=fin)


def fermeture(taches=None, depot=DF, digest=F, git=GIT, **k):
    return prov(taches if taches is not None else [tr("prefetch-gomod", "prefetch", [R("CHAINS-GIT_URL", git), R("CHAINS-GIT_COMMIT", REV)]),
                                                   tr("publier-fermeture", "publier", [R("IMAGE_URL", depot), R("IMAGE_DIGEST", f"sha256:{digest}")])], depot, digest, **k)


def fermeture_deb(taches=None):
    return fermeture(taches or [tr("prefetch-deb", "prefetch", [R("X", "y")]), tr("publier-fermeture", "publier", [R("IMAGE_URL", DFD), R("IMAGE_DIGEST", f"sha256:{FD}")])], DFD, FD)


NORMALE = [preparer(), construire(), publier()]
FERMES = {f"{DF}@sha256:{F}": [fermeture()]}
FERMES_DEB = {**FERMES, f"{DFD}@sha256:{FD}": [fermeture_deb()]}


def cas(enonces, source=SOURCE, signatures=1, fermetures=None, ref=f"{DEPOT}@sha256:{D}"):
    return {"ref": ref, "source": source, "signatures": signatures, "enonces": enonces, "fermetures": FERMES if fermetures is None else fermetures}


def seule(*taches, **k):
    s = {x: k.pop(x) for x in ("source", "signatures", "fermetures") if x in k}
    return cas([taskrun(), prov(list(taches), **k)], **s)


def preparer_deb(sans=None, **k):
    r = [R("CHAINS-GIT_URL", GIT), R("FERMETURE_DEB_ARTIFACT_INPUTS", oci(DFD, FD)), R("FERMETURE_SOURCES_ARTIFACT_INPUTS", oci(DF, F))]
    return tr("preparer-deb", "preparer", [x for x in r if x["name"] != sans], **k)


def construire_deb(**k):
    return tr("construire-deb", "construire", [R("DIGEST_CONSTRUIT", f"sha256:{D}")], kata=k.pop("kata", True), **k)


def modifie(x, f):
    x = copy.deepcopy(x)
    f(x)
    return x


def intruse(**k):
    return tr("intruse", "intruse", **k)


def ref_tache(**champs):
    """Tâche publier avec un autre taskRef."""
    return modifie(publier(), lambda x: x["spec"].__setitem__("taskRef", champs))


def ecrits():
    c = {}
    n = NORMALE
    c["normale"] = seule(*n)
    c["deux_taskruns"] = cas([taskrun(), taskrun("2026-11-24T14:00:00Z"), prov(n)])
    c["deb"] = seule(preparer_deb(), construire_deb(), publier(), fermetures=FERMES_DEB)
    # Entrée vide, signatures, source
    c["aucun_enonce"] = cas([])
    c["aucune_signature"] = seule(*n, signatures=0)
    c["taskrun_seul"] = cas([taskrun()])
    for nom, s in {"absente": {}, "revision": {"git": {"url": GIT, "revision": "df5e344157272eb01650c727c29c34be50807653"}}, "url": {"git": {"url": GIT.replace("sample-app", "autre"), "revision": REV}},
                   "sans_git": {"git": {"url": GIT[:-4], "revision": REV}}, "barre": {"git": {"url": GIT[:-4] + "/", "revision": REV}}, "git_barre": {"git": {"url": GIT + "/", "revision": REV}},
                   "git_git": {"git": {"url": GIT + ".git", "revision": REV}}, "majuscules": {"git": {"url": GIT.upper(), "revision": REV}}, "revision_courte": {"git": {"url": GIT, "revision": REV[:12]}}}.items():
        c[f"source_{nom}"] = seule(*n, source=s)
    for nom, d in {"aucun": [], "gitCommit": [{"uri": f"git+{GIT}", "digest": {"gitCommit": REV}}], "sha1_et_gitCommit": [{"uri": f"git+{GIT}", "digest": {"sha1": REV, "gitCommit": "a" * 40}}],
                   "hg": [{"uri": f"hg+{GIT}", "digest": {"sha1": REV}}], "sans_prefixe": [{"uri": GIT, "digest": {"sha1": REV}}], "sans_digest": [{"uri": f"git+{GIT}"}],
                   "sans_uri": [{"digest": {"sha1": REV}}], "sha1_court": [{"uri": f"git+{GIT}", "digest": {"sha1": "abc"}}], "sha1_41": [{"uri": f"git+{GIT}", "digest": {"sha1": REV + "0"}}],
                   "deux_depots": [{"uri": f"git+{GIT}", "digest": {"sha1": REV}}, {"uri": "git+https://x/y.git", "digest": {"sha1": "b" * 40}}], "vide": [{"uri": "", "digest": {"sha1": REV}}],
                   "sha256": [{"uri": f"git+{GIT}", "digest": {"sha256": F}}], "digest_majuscule": [{"uri": f"git+{GIT}", "digest": {"sha1": REV.upper()}}], "algo_inconnu": [{"uri": f"git+{GIT}", "digest": {"zut": "ab"}}]}.items():
        c[f"materiau_{nom}"] = seule(*n, deps=d)
        c[f"materiau_{nom}_revision_fausse"] = seule(*n, deps=d, source={"git": {"url": GIT, "revision": "d" * 40}})
    c["source_dans_taskrun_seulement"] = cas([modifie(taskrun(), lambda e: e["predicate"]["buildDefinition"]["resolvedDependencies"].append({"uri": f"git+{GIT}", "digest": {"sha1": REV}})), prov(n, deps=[])])
    # Builder, types, sujets
    for nom, v in {"autre": "https://tekton.dev/chains/v2", "vide": "", "prefixe": BUILDER + "x"}.items():
        c[f"builder_{nom}"] = cas([modifie(prov(n), lambda e: e["predicate"]["runDetails"]["builder"].__setitem__("id", v))])
    for nom, v in {"v01": "https://in-toto.io/Statement/v0.1", "autre": "https://in-toto.io/Statement/v2"}.items():
        c[f"type_{nom}"] = cas([modifie(prov(n), lambda e: e.__setitem__("_type", v))])
    for nom, s in {"autre_depot": [{"name": f"{REG}/builds/autre", "digest": {"sha256": D}}], "deux": [{"name": DEPOT, "digest": {"sha256": D}}, {"name": f"{REG}/builds/autre", "digest": {"sha256": AUTRE}}],
                   "etiquette": [{"name": DEPOT + ":v1", "digest": {"sha256": D}}], "sans_barre": [{"name": "sample-app", "digest": {"sha256": D}}], "deux_algos": [{"name": DEPOT, "digest": {"sha256": D, "sha512": "a" * 128}}],
                   "espace": [{"name": " " + DEPOT, "digest": {"sha256": D}}], "double_egal": [{"name": DEPOT, "digest": {"sha256": D}}] * 2,
                   "sha512_en_plus": [{"name": DEPOT, "digest": {"sha256": D}}, {"name": DEPOT, "digest": {"sha512": "a" * 128}}], "autre_casse": [{"name": DEPOT.replace("sample", "Sample"), "digest": {"sha256": D}}]}.items():
        c[f"sujet_{nom}"] = cas([modifie(prov(n), lambda e: e.__setitem__("subject", s))])
    # Résultats de la tâche de construction
    U, G = R("IMAGE_URL", DEPOT), R("IMAGE_DIGEST", f"sha256:{D}")
    X = f"{REG}/builds/autre"
    for nom, r in {"sans_url": [G], "sans_digest": [U], "aucun": [], "autre_url": [R("IMAGE_URL", X), G], "autre_digest": [U, R("IMAGE_DIGEST", f"sha256:{AUTRE}")], "url_etiquette": [R("IMAGE_URL", DEPOT + ":v1"), G],
                   "url_digest": [R("IMAGE_URL", f"{DEPOT}@sha256:{D}"), G], "espaces": [R("IMAGE_URL", DEPOT + "\n"), R("IMAGE_DIGEST", f" sha256:{D} ")], "url_vide": [R("IMAGE_URL", ""), G], "digest_vide": [U, R("IMAGE_DIGEST", " ")],
                   "prefixes": [R("A_IMAGE_URL", X), R("A_IMAGE_DIGEST", f"sha256:{AUTRE}"), U, G], "prefixes_croises": [R("A_IMAGE_URL", DEPOT), R("A_IMAGE_DIGEST", f"sha256:{AUTRE}"), R("B_IMAGE_URL", X), R("B_IMAGE_DIGEST", f"sha256:{D}")],
                   "prefixe_ambigu": [U, G, R("IMAGE_F_IMAGE_URL", X), R("IMAGE_F_IMAGE_DIGEST", f"sha256:{AUTRE}")], "prefixe_ambigu_2": [R("IMAGE_URL", X), R("IMAGE_DIGEST", f"sha256:{D}"), R("IMAGE_F_IMAGE_URL", DEPOT), R("IMAGE_F_IMAGE_DIGEST", f"sha256:{AUTRE}")],
                   "images": [R("IMAGES", f"{X}@sha256:{AUTRE},{DEPOT}@sha256:{D}")], "images_sans_digest": [R("IMAGES", f"{X},{DEPOT}@sha256:{D}")], "images_vide": [R("IMAGES", "")], "images_vide_et_paire": [R("IMAGES", ""), U, G],
                   "images_liste": [R("IMAGES", [f"{DEPOT}@sha256:{D}"])], "images_et_paire": [R("IMAGES", f"{DEPOT}@sha256:{AUTRE}"), U, G], "artifact_uri": [R("X_ARTIFACT_URI", DEPOT), R("X_ARTIFACT_DIGEST", f"sha256:{D}")],
                   "artifact_uri_seul": [R("X_ARTIFACT_URI", DEPOT)], "artifact_outputs": [R("X_ARTIFACT_OUTPUTS", {"uri": DEPOT, "digest": f"sha256:{D}"})], "artifact_outputs_sans_uri": [R("X_ARTIFACT_OUTPUTS", {"digest": f"sha256:{D}"})],
                   "artifact_outputs_oci": [R("X_ARTIFACT_OUTPUTS", {"uri": "oci://" + DEPOT, "digest": f"sha256:{D}"})], "url_decalee": [R("A_IMAGE_URL", X), U, G], "digest_decale": [R("A_IMAGE_DIGEST", f"sha256:{AUTRE}"), U, G],
                   "doublon": [U, G, R("IMAGE_URL", X)], "doublon_egal": [U, G, U], "url_liste": [R("IMAGE_URL", [DEPOT]), G], "type_menteur": [U, G, {"name": "X", "type": "string", "value": ["a"]}], "sans_type": [U, G, {"name": "X", "value": "a"}]}.items():
        c[f"resultats_{nom}"] = seule(n[0], n[1], publier(r))
    c["publier_absente"] = seule(n[0], n[1])
    c["aucune_tache"] = seule()
    c["deux_constructions"] = seule(*n, tr("publier-image", "publier2", [R("IMAGE_URL", X), R("IMAGE_DIGEST", f"sha256:{AUTRE}")]))
    # Référence des tâches
    T = f"{REG}/tekton/tasks/publier-image"
    P = f"sha256:{REVUS['publier-image']}"
    for nom, b in {"autre_digest": f"{T}@sha256:{AUTRE}", "etiquette": f"{T}:v1", "etiquette_et_digest": f"{T}:v1@{P}", "sans_digest": T, "autre_depot": f"{REG}/tekton/tasks/autre@{P}", "autre_registre": f"reg.example/tekton/tasks/publier-image@{P}",
                   "digest_d_une_autre": f"{T}@sha256:{REVUS['construire-image']}", "deux_digests": f"{T}@{P}@{P}", "espace": f" {T}@{P}", "vide": "", "prefixe": f"{T}x@{P}", "oci": f"oci://{T}@{P}", "majuscules": f"{T}@sha256:{REVUS['publier-image'].upper()}",
                   "etiquette_vide": f"{T}:@{P}"}.items():
        c[f"bundle_{nom}"] = seule(n[0], n[1], ref_tache(resolver="bundles", params=[{"name": "bundle", "value": b}, {"name": "name", "value": "publier-image"}, {"name": "kind", "value": "task"}]))
    for nom, f in {"git_epinglee": {"resolver": "git", "params": [{"name": "url", "value": "https://x/y"}, {"name": "revision", "value": "a" * 40}, {"name": "pathInRepo", "value": "t.yaml"}]},
                   "git_branche": {"resolver": "git", "params": [{"name": "url", "value": "https://x/y"}, {"name": "revision", "value": "main"}, {"name": "pathInRepo", "value": "t.yaml"}]}, "hub": {"resolver": "hub", "params": [{"name": "name", "value": "x"}]},
                   "nom_local": {"name": "publier-image"}, "nom_genre": {"name": "publier-image", "kind": "Task"}, "cluster": {"name": "publier-image", "kind": "ClusterTask"}, "vide": {}, "bundle_ancien": {"name": "publier-image", "bundle": f"{T}@{P}"},
                   "bundle_ancien_genre": {"name": "publier-image", "bundle": f"{T}@{P}", "kind": "Pipeline"}, "bundles_sans_bundle": {"resolver": "bundles", "params": [{"name": "name", "value": "publier-image"}]}, "bundles_sans_params": {"resolver": "bundles"},
                   "bundles_sans_genre": {"resolver": "bundles", "params": [{"name": "bundle", "value": f"{T}@{P}"}]}, "bundle_en_double": {"resolver": "bundles", "params": [{"name": "bundle", "value": f"{T}@{P}"}, {"name": "bundle", "value": f"{T}@sha256:{AUTRE}"}]},
                   "bundle_en_double_egal": {"resolver": "bundles", "params": [{"name": "bundle", "value": f"{T}@{P}"}] * 2}, "genre_majuscule": {"resolver": "bundles", "params": [{"name": "bundle", "value": f"{T}@{P}"}, {"name": "kind", "value": "Task"}]},
                   "genre_stepaction": {"resolver": "bundles", "params": [{"name": "bundle", "value": f"{T}@{P}"}, {"name": "kind", "value": "stepaction"}]}}.items():
        c[f"ref_{nom}"] = seule(n[0], n[1], ref_tache(**f))
    c["ref_absente"] = seule(n[0], n[1], modifie(publier(), lambda x: x["spec"].pop("taskRef")))
    for nom, f in {"sans_pipelineTask": lambda x: x["metadata"]["labels"].pop("tekton.dev/pipelineTask"), "sans_task": lambda x: x["metadata"]["labels"].pop("tekton.dev/task"), "sans_etiquettes": lambda x: x["metadata"].pop("labels"),
                   "task_menteuse": lambda x: x["metadata"]["labels"].__setitem__("tekton.dev/task", "construire-image"), "task_autre": lambda x: x["metadata"]["labels"].__setitem__("tekton.dev/task", "zut"),
                   "conditions_absentes": lambda x: x["status"].pop("conditions"), "conditions_vides": lambda x: x["status"].__setitem__("conditions", []), "echec": lambda x: x["status"]["conditions"][0].__setitem__("status", "False"),
                   "inconnu": lambda x: x["status"]["conditions"][0].__setitem__("status", "Unknown"), "vrai_et_faux": lambda x: x["status"]["conditions"].append({"type": "Succeeded", "status": "False"}),
                   "vrai_et_inconnu": lambda x: x["status"]["conditions"].append({"type": "Succeeded", "status": "Unknown"}), "sans_etapes": lambda x: x["status"].pop("steps"), "etapes_vides": lambda x: x["status"].__setitem__("steps", []),
                   "nom_au_sommet": lambda x: x.__setitem__("name", "zut"), "ref_au_sommet": lambda x: x.__setitem__("ref", {"name": "x"}), "taskRef_au_sommet": lambda x: x.__setitem__("taskRef", {"name": "x"}), "results_au_sommet": lambda x: x.__setitem__("results", []),
                   "params_au_sommet": lambda x: x.__setitem__("params", [{"name": "a", "value": "b"}]), "steps_au_sommet": lambda x: x.__setitem__("steps", [{"n": 1}]), "statut_texte": lambda x: x.__setitem__("status", "Succeeded")}.items():
        for i, t in enumerate(("preparer", "construire", "publier")):
            c[f"tache_{t}_{nom}"] = seule(*[modifie(x, f) if j == i else x for j, x in enumerate(n)])
        c[f"tache_intruse_{nom}"] = seule(*n, modifie(intruse(), f))
        c[f"tache_toutes_{nom}"] = seule(*[modifie(x, f) for x in n])
    # Tâche non approuvée, visible ou cachée (échecs ouverts mesurés)
    TA = f"oci:reg/x@sha256:{AUTRE}"
    c["intruse"] = seule(*n, intruse())
    c["intruse_artifact"] = seule(*n, intruse(resultats=[R("X_ARTIFACT", TA)]))
    c["intruse_artifact_dans_construire"] = seule(n[0], modifie(construire(), lambda x: x["status"]["results"].append(R("Y_ARTIFACT", TA))), n[2], intruse())
    c["intruse_test_output"] = seule(*n, intruse(resultats=[R("X_ARTIFACT", TA), R("TEST_OUTPUT", "{}")]))
    c["artifact_chaine"] = seule(*[modifie(x, lambda y: None) for x in n[:2]], publier(params=[("SRC_ARTIFACT", TA)]), intruse(resultats=[R("X_ARTIFACT", TA)]))
    c["artifact_entree_inconnue"] = seule(n[0], n[1], publier(params=[("SRC_ARTIFACT", TA)]))
    c["artifact_entree_connue"] = seule(n[0], modifie(construire(), lambda x: x["status"]["results"].append(R("SRC_ARTIFACT", TA))), publier(params=[("SRC_ARTIFACT", TA)]))
    c["artifact_entree_sans_resultats"] = seule(*n, modifie(intruse(params=[("SRC_ARTIFACT", TA)]), lambda x: None))
    c["artifact_autre_forme"] = seule(n[0], n[1], publier(params=[("SRC_ARTIFACT", "oci:reg/x")]))
    c["artifact_param_liste"] = seule(n[0], n[1], publier(params=[("SRC_ARTIFACT", [TA])]))
    # Paramètres de la construction
    for nom, p in {"digest_inconnu": [("base", f"reg/base@sha256:{AUTRE}")], "digest_de_l_image": [("d", f"sha256:{D}")], "liste_inconnue": [("l", ["a", f"reg/x@sha256:{AUTRE}"])], "objet_inconnu": [("o", {"a": f"sha256:{AUTRE}"})],
                   "deux": [("d", f"sha256:{D} sha256:{AUTRE}")], "artifact": [("x_ARTIFACT", f"sha256:{AUTRE}")], "court": [("d", "sha256:abc")], "nombre": [("d", 3)], "vide": [], "doublon": [("d", "a"), ("d", "b")], "liste_imbriquee": [("l", [["sha256:" + AUTRE]])]}.items():
        c[f"params_{nom}"] = seule(n[0], n[1], publier(params=p))
    c["params_digest_d_un_resultat"] = seule(n[0], n[1], publier([R("IMAGE_DIGEST", f"sha256:{D}"), R("IMAGE_URL", DEPOT), R("VU", [f"sha256:{AUTRE}"])], [("d", f"sha256:{AUTRE}")]))
    c["params_digest_d_un_resultat_non_approuve"] = seule(n[0], n[1], publier([R("IMAGE_DIGEST", f"sha256:{D}"), R("IMAGE_URL", DEPOT), R("VU", f"sha256:{AUTRE}")], [("d", f"sha256:{AUTRE}")], digest=AUTRE))
    c["params_hors_construction"] = seule(modifie(n[0], lambda x: x["spec"]["params"].append({"name": "z", "value": f"sha256:{AUTRE}"})), n[1], n[2])
    # Kata
    c["kata_absent"] = seule(n[0], construire(kata=False), n[2])
    c["kata_runc"] = seule(n[0], modifie(construire(), lambda x: x["spec"]["podTemplate"].__setitem__("runtimeClassName", "runc")), n[2])
    c["kata_vide"] = seule(n[0], modifie(construire(), lambda x: x["spec"]["podTemplate"].pop("runtimeClassName")), n[2])
    c["kata_autre_nom_meme_bundle"] = seule(n[0], modifie(construire(kata=False), lambda x: x["metadata"]["labels"].__setitem__("tekton.dev/task", "zut")), n[2])
    c["kata_meme_nom_autre_bundle"] = seule(n[0], tr("construire-image", "construire", kata=False, bundle=f"{REG}/tekton/tasks/zut@sha256:{AUTRE}"), n[2])
    c["kata_deux_dont_une_sans"] = seule(*n, modifie(construire(kata=False), lambda x: x["metadata"]["labels"].__setitem__("tekton.dev/pipelineTask", "construire2")))
    c["sans_construction"] = seule(n[0], n[2])
    # Fermetures
    ref = f"{DF}@sha256:{F}"
    pf, pu = fermeture()["predicate"]["buildDefinition"]["resolvedDependencies"][1]["_tache"], fermeture()["predicate"]["buildDefinition"]["resolvedDependencies"][2]["_tache"]
    for nom, l in {"absente": None, "aucune": [], "taskrun_seule": [prov([], DF, F, run="taskRef", deps=[])], "bonne_et_taskrun": [prov([], DF, F, run="taskRef", deps=[]), fermeture()], "trois_taches": [fermeture([pf, pu, intruse()])], "une_tache": [fermeture([pu])],
                   "prefetch_non_approuve": [fermeture([modifie(pf, lambda x: x["spec"]["taskRef"]["params"][0].__setitem__("value", f"{REG}/tekton/tasks/prefetch-gomod@sha256:{AUTRE}")), pu])], "autre_depot_git": [fermeture(git="https://x/autre.git")],
                   "builder": [modifie(fermeture(), lambda e: e["predicate"]["runDetails"]["builder"].__setitem__("id", "x"))], "builder_adresse": [modifie(fermeture(), lambda e: e["predicate"]["runDetails"]["builder"].__setitem__("id", "https://autre.example/x"))], "autre_type": [modifie(fermeture(), lambda e: e["predicate"]["buildDefinition"].__setitem__("buildType", "https://tekton.dev/chains/v2/slsa"))],
                   "autre_predicat": [modifie(fermeture(), lambda e: e.__setitem__("predicateType", "https://slsa.dev/provenance/v0.2"))], "sujet_autre_nom": [modifie(fermeture(), lambda e: e["subject"][0].__setitem__("name", DF + "x"))],
                   "url_publiee_autre": [fermeture([pf, tr("publier-fermeture", "publier", [R("IMAGE_URL", DF + "x"), R("IMAGE_DIGEST", f"sha256:{F}")])])], "digest_publie_autre": [fermeture([pf, tr("publier-fermeture", "publier", [R("IMAGE_URL", DF), R("IMAGE_DIGEST", f"sha256:{AUTRE}")])])],
                   "sans_prefetch": [fermeture([tr("prefetch-deb", "prefetch", [R("CHAINS-GIT_URL", GIT)]), pu])], "deux_publier": [fermeture([pu, modifie(pu, lambda x: x["metadata"].__setitem__("name", "z"))])], "deux_fois_la_meme": [fermeture([pf, pf, pu])],
                   "deux_prefetch": [fermeture([pf, modifie(pf, lambda x: x["metadata"].__setitem__("name", "z"))])], "git_absent": [fermeture([modifie(pf, lambda x: x["status"].__setitem__("results", [R("X", "y")])), pu])], "mauvaise_et_bonne": [fermeture(git="https://x/autre.git"), fermeture()],
                   "bonne_et_abimee": [fermeture(), {"predicateType": 3, "subject": [{"name": DF, "digest": {"sha256": F}}]}], "abimee_et_bonne": [{"predicateType": 3, "subject": [{"name": DF, "digest": {"sha256": F}}]}, fermeture()],
                   "predicat_inconnu": [modifie(fermeture(), lambda e: e.__setitem__("predicateType", "https://x/y"))],
                   "sujets_croises": [modifie(fermeture(), lambda e: e.__setitem__("subject", [{"name": DF, "digest": {"sha256": AUTRE}}, {"name": DF + "x", "digest": {"sha256": F}}]))],
                   "deux_sujets": [modifie(fermeture(), lambda e: e["subject"].append({"name": "x", "digest": {"sha256": AUTRE}}))],
                   "publier_genre_stepaction": [fermeture([pf, modifie(pu, lambda x: x["spec"]["taskRef"]["params"][2].__setitem__("value", "stepaction"))])],
                   "prefetch_genre_pipeline": [fermeture([modifie(pf, lambda x: x["spec"]["taskRef"]["params"][2].__setitem__("value", "Pipeline")), pu])],
                   "troisieme_genre_cache": [fermeture([pf, pu, modifie(pu, lambda x: x["spec"]["taskRef"]["params"][2].__setitem__("value", "stepaction"))])],
                   "publiee_par_prefetch": [fermeture([modifie(pf, lambda x: x["status"]["results"].extend([R("IMAGE_URL", DF), R("IMAGE_DIGEST", f"sha256:{F}")])), tr("publier-essai", "publier")])],
                   "sans_metadata": [modifie(fermeture(), lambda e: e["predicate"]["runDetails"].pop("metadata"))], "sans_date": [modifie(fermeture(), lambda e: e["predicate"]["runDetails"]["metadata"].pop("finishedOn"))],
                   "genre_cache": [fermeture([pf, pu, modifie(intruse(), lambda x: x["spec"]["taskRef"]["params"][2].__setitem__("value", "stepaction"))])],
                   "prefetch_en_echec": [fermeture([modifie(pf, lambda x: x["status"]["conditions"][0].__setitem__("status", "False")), pu])], "sans_runspec": [modifie(fermeture(), lambda e: e["predicate"]["buildDefinition"]["externalParameters"].pop("runSpec"))]}.items():
        c[f"fermeture_{nom}"] = seule(*n, fermetures={} if l is None else {ref: l})
    for nom, v in {"sans_resultat": None, "uri_sans_oci": {"uri": DF, "digest": f"sha256:{F}"}, "digest_court": {"uri": f"oci://{DF}", "digest": "sha256:abc"}, "texte": f"oci://{DF}@sha256:{F}", "sans_digest": {"uri": f"oci://{DF}"}, "hors_fermetures": oci(f"{REG}/entrees/sample-app/fermeture", F),
                   "autre_registre": oci("reg.example/builds/fermetures/sample-app", F), "uri_vide": {"uri": "oci://", "digest": f"sha256:{F}"}, "uri_autre_schema": {"uri": "https:" + DF, "digest": f"sha256:{F}"}, "uri_majuscules": {"uri": "OCI://" + DF, "digest": f"sha256:{F}"}, "digest_suivi": {"uri": f"oci://{DF}", "digest": f"sha256:{F}\n"}, "sous_dossier": oci(f"{REG}/x/builds/fermetures/sample-app", F)}.items():
        x = modifie(preparer(), lambda y: y["status"].__setitem__("results", [r for r in y["status"]["results"] if r["name"] != "FERMETURE_ARTIFACT_INPUTS"] + ([R("FERMETURE_ARTIFACT_INPUTS", v)] if v else [])))
        fs = dict(FERMES)
        if isinstance(v, dict) and re.fullmatch("sha256:[0-9a-f]{64}", v.get("digest", "")) and v["uri"].startswith("oci://") and len(v["uri"]) > 6:
            fs[f"{v['uri'][6:]}@{v['digest']}"] = [fermeture(depot=v["uri"][6:])]
        c[f"preparer_{nom}"] = seule(x, n[1], n[2], fermetures=fs)
    c["preparer_sans_git"] = seule(modifie(preparer(), lambda y: y["status"].__setitem__("results", [r for r in y["status"]["results"] if r["name"] != "CHAINS-GIT_URL"])), n[1], n[2])
    c["preparer_git_vide"] = seule(modifie(preparer(), lambda y: y["status"]["results"][0].__setitem__("value", "")), n[1], n[2], fermetures={ref: [fermeture(git="")]})
    c["preparer_git_objet"] = seule(modifie(preparer(), lambda y: y["status"]["results"].__setitem__(0, R("CHAINS-GIT_URL", {"a": "b"}))), n[1], n[2])
    c["preparer_absente"] = seule(n[1], n[2])
    c["preparer_deux"] = seule(*n, modifie(preparer(), lambda x: x["metadata"]["labels"].__setitem__("tekton.dev/pipelineTask", "preparer2")))
    c["preparer_deux_dont_une_hors_fermeture"] = seule(*n, tr("preparer-entrees", "preparer2", [R("CHAINS-GIT_URL", GIT)]))
    for nom, l, fs in (("deb_sans_deb", [preparer_deb("FERMETURE_DEB_ARTIFACT_INPUTS"), construire_deb(), publier()], FERMES_DEB), ("deb_sans_sources", [preparer_deb("FERMETURE_SOURCES_ARTIFACT_INPUTS"), construire_deb(), publier()], FERMES_DEB),
                       ("deb_sans_git", [preparer_deb("CHAINS-GIT_URL"), construire_deb(), publier()], FERMES_DEB), ("deb_sans_preparer", [preparer(), construire_deb(), publier()], FERMES_DEB), ("deb_sans_aucune_preparation", [construire_deb(), publier()], FERMES_DEB),
                       ("deb_fermeture_deb_absente", [preparer_deb(), construire_deb(), publier()], FERMES), ("deb_kata_absent", [preparer_deb(), construire_deb(kata=False), publier()], FERMES_DEB),
                       ("deb_prefetch_gomod", [preparer_deb(), construire_deb(), publier()], {**FERMES, f"{DFD}@sha256:{FD}": [fermeture(depot=DFD, digest=FD)]}),
                       ("deb_sources_par_prefetch_deb", [preparer_deb(), construire_deb(), publier()], {**FERMES_DEB, ref: [fermeture([tr("prefetch-deb", "p", [R("CHAINS-GIT_URL", GIT)]), pu])]})):
        c[nom] = seule(*l, fermetures=fs)
    # Sélection de la provenance
    bonne = lambda fin, **k: prov(n, fin=fin, **k)
    mauvaise = lambda fin: prov([*n, intruse()], fin=fin)
    for nom, l in {"recente_bonne": [mauvaise("2026-11-24T10:00:00Z"), bonne("2026-11-24T11:00:00Z")], "recente_mauvaise": [bonne("2026-11-24T10:00:00Z"), mauvaise("2026-11-24T11:00:00Z")], "egalite": [bonne("2026-11-24T10:00:00Z"), mauvaise("2026-11-24T10:00:00Z")],
                   "ordre_inverse": [bonne("2026-11-24T11:00:00Z"), mauvaise("2026-11-24T10:00:00Z")], "trois": [bonne("2026-11-24T10:00:00Z"), mauvaise("2026-11-24T09:00:00Z"), bonne("2026-11-24T10:00:00Z")], "fraction": [bonne("2026-11-24T10:00:00Z"), mauvaise("2026-11-24T10:00:00.5Z")],
                   "fuseau": [bonne("2026-11-24T10:00:00Z"), mauvaise("2026-11-24T12:00:00+01:00")], "date_impossible": [bonne("2026-11-24T10:00:00Z"), mauvaise("2026-02-30T10:00:00Z")], "an_1999": [bonne("2026-11-24T10:00:00Z"), mauvaise("1999-11-24T10:00:00Z")],
                   "sans_date_seule": [modifie(bonne("x"), lambda e: e["predicate"]["runDetails"]["metadata"].pop("finishedOn"))], "sans_date_deux": [bonne("2026-11-24T10:00:00Z"), modifie(bonne("x"), lambda e: e["predicate"]["runDetails"]["metadata"].pop("finishedOn"))],
                   "sans_date_mauvaise_seule": [modifie(mauvaise("x"), lambda e: e["predicate"]["runDetails"]["metadata"].pop("finishedOn"))], "sans_metadata": [modifie(bonne("x"), lambda e: e["predicate"]["runDetails"].pop("metadata"))],
                   "buildFinishedOn": [bonne("2026-11-24T10:00:00Z"), modifie(mauvaise("2026-11-24T09:00:00Z"), lambda e: e["predicate"]["runDetails"]["metadata"].__setitem__("buildFinishedOn", "2026-11-24T11:00:00Z"))],
                   "buildFinishedOn_ancien": [bonne("2026-11-24T10:00:00Z"), modifie(mauvaise("2026-11-24T11:00:00Z"), lambda e: e["predicate"].__setitem__("metadata", {"buildFinishedOn": "2026-11-24T09:00:00Z"}))],
                   "v2_slsa": [bonne("2026-11-24T10:00:00Z"), modifie(mauvaise("2026-11-24T11:00:00Z"), lambda e: e["predicate"]["buildDefinition"].__setitem__("buildType", "https://tekton.dev/chains/v2/slsa"))],
                   "buildType_inconnu": [bonne("2026-11-24T10:00:00Z"), modifie(mauvaise("2026-11-24T11:00:00Z"), lambda e: e["predicate"]["buildDefinition"].__setitem__("buildType", "https://x/y"))],
                   "buildType_v02_dans_v1": [bonne("2026-11-24T10:00:00Z"), modifie(bonne("2026-11-24T09:00:00Z"), lambda e: e["predicate"].__setitem__("buildType", "tekton.dev/v1/PipelineRun"))],
                   "buildType_v02_autre": [bonne("2026-11-24T10:00:00Z"), modifie(bonne("2026-11-24T09:00:00Z"), lambda e: e["predicate"].__setitem__("buildType", "https://x/y"))],
                   "v02": [bonne("2026-11-24T10:00:00Z"), {"_type": "https://in-toto.io/Statement/v0.1", "subject": [{"name": DEPOT, "digest": {"sha256": D}}], "predicateType": "https://slsa.dev/provenance/v0.2",
                                                          "predicate": {"buildType": "tekton.dev/v1/PipelineRun", "builder": {"id": BUILDER}, "buildConfig": {"tasks": []}, "invocation": {}}}],
                   "v02_taskrun": [bonne("2026-11-24T10:00:00Z"), {"_type": "https://in-toto.io/Statement/v0.1", "subject": [{"name": DEPOT, "digest": {"sha256": D}}], "predicateType": "https://slsa.dev/provenance/v0.2",
                                                                  "predicate": {"buildType": "tekton.dev/v1/TaskRun", "builder": {"id": BUILDER}, "buildConfig": {"steps": []}, "invocation": {}}}],
                   "sbom": [bonne("2026-11-24T10:00:00Z"), {"_type": "https://in-toto.io/Statement/v0.1", "subject": [{"name": "x", "digest": {"sha256": D}}], "predicateType": "https://spdx.dev/Document", "predicate": {"spdxVersion": "SPDX-2.3"}}],
                   "scan": [bonne("2026-11-24T10:00:00Z"), {"_type": "https://in-toto.io/Statement/v0.1", "subject": [{"name": "x", "digest": {"sha256": D}}], "predicateType": "https://supply-chain.example/scan/v1", "predicate": {}}],
                   "sans_runSpec": [modifie(bonne("2026-11-24T10:00:00Z"), lambda e: e["predicate"]["buildDefinition"]["externalParameters"].pop("runSpec"))], "pipelineSpec": [prov(n, run="pipelineSpec")],
                   "sans_runSpec_recente": [bonne("2026-11-24T10:00:00Z"), modifie(mauvaise("2026-11-24T11:00:00Z"), lambda e: e["predicate"]["buildDefinition"]["externalParameters"].pop("runSpec"))],
                   "runSpec_texte": [bonne("2026-11-24T10:00:00Z"), modifie(mauvaise("2026-11-24T11:00:00Z"), lambda e: e["predicate"]["buildDefinition"]["externalParameters"].__setitem__("runSpec", "x"))],
                   "taskrun_avec_taches": [prov(n, run="taskRef")], "materials_v02_dans_v1": [modifie(prov(n, deps=[]), lambda e: e["predicate"].__setitem__("materials", [{"uri": f"git+{GIT}", "digest": {"sha1": REV}}]))],
                   "builder_v02_dans_v1": [modifie(bonne("2026-11-24T10:00:00Z"), lambda e: (e["predicate"].__setitem__("builder", {"id": BUILDER}), e["predicate"]["runDetails"]["builder"].__setitem__("id", "https://x")))],
                   "trente_six": [bonne(f"2026-11-24T{h:02d}:00:00Z") for h in range(12)] + [taskrun() for _ in range(24)], "trente_six_egales": [bonne("2026-11-24T10:00:00Z") for _ in range(12)] + [taskrun() for _ in range(24)],
                   "egales_une_mauvaise": [bonne("2026-11-24T10:00:00Z")] * 3 + [mauvaise("2026-11-24T10:00:00Z")]}.items():
        c[f"selection_{nom}"] = cas(l)
    # Gardes que le premier passage des mutations n'avait pas vues (25/11)
    PR = "tekton.dev/v1/PipelineRun"
    for nom, e in {"buildType_v02_autre_predicat": {"_type": "https://in-toto.io/Statement/v0.1", "subject": [{"name": DEPOT, "digest": {"sha256": D}}], "predicateType": "https://x/y",
                                                    "predicate": {"buildType": PR, "builder": {"id": BUILDER}, "buildConfig": {"tasks": []}, "invocation": {}}},
                   "buildType_v02_dans_taskrun": modifie(taskrun(), lambda e: e["predicate"].__setitem__("buildType", PR)), "buildType_vide": modifie(mauvaise("2026-11-24T11:00:00Z"), lambda e: e["predicate"]["buildDefinition"].__setitem__("buildType", ""))}.items():
        c[f"selection_{nom}"] = cas([bonne("2026-11-24T10:00:00Z"), e])
    S0 = {"name": DEPOT, "digest": {"sha256": D}}
    for nom, s in {"nom_vide": [{**S0, "name": ""}], "second_nom_vide": [S0, {"name": "", "digest": {"sha256": AUTRE}}], "second_sans_digest": [S0, {"name": DEPOT}], "second_digest_vide": [S0, {"name": DEPOT, "digest": {}}], "second_digest_texte": [S0, {"name": DEPOT, "digest": "x"}],
                   "second_algo_inconnu": [S0, {"name": DEPOT, "digest": {"zut": "ab"}}], "second_digest_nombre": [S0, {"name": DEPOT, "digest": {"sha256": 7}}], "second_texte": [S0, "x"], "arobase": [{**S0, "name": f"{DEPOT}@sha256:{D}"}],
                   "arobase_autre": [{**S0, "name": f"{DEPOT}@sha256:{AUTRE}"}], "etiquette_invalide": [{**S0, "name": DEPOT + ":é"}], "etiquette_vide": [{**S0, "name": DEPOT + ":"}], "schema": [{**S0, "name": "oci://" + DEPOT}], "registre_seul": [{**S0, "name": REG}]}.items():
        c[f"sujet_{nom}"] = cas([modifie(prov(n), lambda e: e.__setitem__("subject", s))])
    for nom, (champ, v) in {"dependances_texte": ("builderDependencies", "x"), "dependances_nombres": ("builderDependencies", [3]), "dependances_bonnes": ("builderDependencies", [{"uri": "x"}]), "version_texte": ("version", "1"), "version_bonne": ("version", {"a": "1"})}.items():
        c[f"builder_{nom}"] = cas([modifie(prov(n), lambda e: e["predicate"]["runDetails"]["builder"].__setitem__(champ, v))])
    c["invocation_vide"] = cas([modifie(prov(n), lambda e: e["predicate"]["runDetails"]["metadata"].__setitem__("invocationId", ""))])
    for nom, f in {"nom_nombre": {"name": 7}, "nom_nombre_resolveur": {"name": 7, "resolver": "hub"}, "genre_nombre": {"name": "publier-image", "kind": 7}, "genre_nul": {"name": "publier-image", "kind": None}}.items():
        c[f"ref_{nom}"] = seule(n[0], n[1], ref_tache(**f))
        c[f"ref_{nom}_sans_task"] = seule(n[0], n[1], modifie(ref_tache(**f), lambda x: x["metadata"]["labels"].pop("tekton.dev/task")))
    sans_task = lambda x: modifie(x, lambda y: y["metadata"]["labels"].pop("tekton.dev/task"))
    ailleurs = tr("construire-image", "construire", kata=False, bundle=f"{REG}/tekton/tasks/zut@sha256:{AUTRE}")
    c["kata_nom_par_parametre"] = seule(n[0], sans_task(ailleurs), n[2])
    c["kata_nom_par_taskref"] = seule(n[0], sans_task(modifie(ailleurs, lambda x: x["spec"].__setitem__("taskRef", {"name": "construire-image"}))), n[2])
    c["kata_en_ligne_etiquetee"] = seule(n[0], modifie(ailleurs, lambda x: x["spec"].pop("taskRef")), n[2])
    c["kata_ref_vide_etiquetee"] = seule(n[0], modifie(ailleurs, lambda x: x["spec"].__setitem__("taskRef", {})), n[2])
    # Contenus
    for nom, v in {"non_base64": "%%", "non_json": base64.b64encode(b"x").decode(), "vide": "", "texte": base64.b64encode(b'"x"').decode(), "liste": base64.b64encode(b"[]").decode(), "nul": base64.b64encode(b"null").decode(), "nombre": 3, "base64_url": "-_-_"}.items():
        for k, l in (("en_plus", [*n, v]), ("a_la_place", [n[0], n[1], v])):
            e = prov([x for x in l if isinstance(x, dict)])
            e["predicate"]["buildDefinition"]["resolvedDependencies"].append({"name": "pipelineTask", "content": v})
            c[f"contenu_{nom}_{k}"] = cas([e])
    e = prov(n)
    e["predicate"]["buildDefinition"]["resolvedDependencies"][3].pop("name")
    c["contenu_sans_nom"] = cas([e])
    e = prov(n)
    del e["predicate"]["buildDefinition"]["resolvedDependencies"][3]["_tache"]
    c["contenu_absent"] = cas([e])
    # Lecture par in-toto (ec décode toute provenance v1 dans des structures Go, sans tenir compte de la casse des clés, avant son schéma)
    rd = lambda e: e["predicate"]["runDetails"]
    produit = lambda v: lambda e: rd(e)["byproducts"][0].__setitem__("content", v)
    for nom, f in {"octets_url": produit("-_-_"), "octets_sans_bourrage": produit("eA"), "octets_ligne": produit("eA==\n"), "octets_vides": produit(""), "octets_reste": produit("eB=="),
                   "octets_dependance": lambda e: e["predicate"]["buildDefinition"]["resolvedDependencies"][0].__setitem__("content", "%%"),
                   "octets_builder": lambda e: rd(e)["builder"].__setitem__("builderDependencies", [{"uri": "x", "content": "%%"}]),
                   "version_nombre": lambda e: rd(e)["builder"].__setitem__("version", {"a": 1}), "version_nulle": lambda e: rd(e)["builder"].__setitem__("version", {"a": None}),
                   "casse_produits": lambda e: rd(e).__setitem__("BYPRODUCTS", 3), "casse_produits_bons": lambda e: rd(e).__setitem__("BYPRODUCTS", []),
                   "casse_invocation": lambda e: rd(e)["metadata"].__setitem__("invocationID", 3), "casse_details": lambda e: e["predicate"].__setitem__("RunDetails", 3),
                   "casse_sujet": lambda e: e.__setitem__("SUBJECT", 3), "casse_predicat": lambda e: e.__setitem__("Predicate", 3), "casse_type": lambda e: e.__setitem__("_TYPE", "x"),
                   "seconde_60": lambda e: rd(e)["metadata"].__setitem__("startedOn", "2026-11-24T23:59:60Z")}.items():
        c[f"lecture_{nom}"] = cas([modifie(prov(n), f)])
    for nom, f in {"octets": produit("%%"), "uri_relative": lambda e: rd(e)["builder"].__setitem__("id", "x"), "uri_espace": lambda e: rd(e)["builder"].__setitem__("id", "https://a b/"),
                   "uri_ipv6": lambda e: rd(e)["builder"].__setitem__("id", "https://[::zz]/"), "uri_autre": lambda e: rd(e)["builder"].__setitem__("id", "https://autre.example/x"),
                   "fuseau": lambda e: rd(e)["metadata"].__setitem__("startedOn", "2026-11-24T13:00:00+00:00")}.items():
        c[f"lecture_taskrun_{nom}"] = cas([modifie(taskrun(), f), prov(n)])
    c["lecture_type_masque"] = cas([bonne("2026-11-24T10:00:00Z"), {**prov(n), "predicateType": "https://x/y", "PredicateType": V1}])
    c["lecture_type_masque_2"] = cas([bonne("2026-11-24T10:00:00Z"), {**prov(n), "PredicateType": "https://x/y"}])
    for nom, plus in {"champ": {"zut": 1}, "sujet": {"SUBJECT": []}, "type": {"PredicateType": "https://x/y"}}.items():   # la plus récente est mauvaise, et peut-être tue
        c[f"lecture_tue_{nom}"] = cas([bonne("2026-11-24T10:00:00Z"), {**mauvaise("2026-11-24T11:00:00Z"), **plus}])
    c["lecture_tue_second_sujet"] = cas([bonne("2026-11-24T10:00:00Z"), {**mauvaise("2026-11-24T11:00:00Z"), "subject": [{"name": DEPOT, "digest": {"sha256": D}}, {"name": "x", "digest": {"sha256": 7}}]}])
    c["lecture_tue_genre"] = cas([bonne("2026-11-24T10:00:00Z"), {**mauvaise("2026-11-24T11:00:00Z"), "_genre": "application/x"}])   # bout.py : signée sous ce payloadType
    c["lecture_tue_autre_sujet"] = cas([bonne("2026-11-24T10:00:00Z"), {**mauvaise("2026-11-24T11:00:00Z"), "subject": [{"name": DEPOT, "digest": {"sha256": AUTRE}}]}])
    autre = {**taskrun(), "predicateType": "https://x/y"}
    for nom, plus in {"temoin": {}, "type_nombre": {"_type": 7}, "type_inconnu": {"_type": "x"}, "sujet_casse": {"SUBJECT": 3}, "sujet_nom_nombre": {"subject": [{**S0, "name": 7}]}, "second_digest_nombre": {"subject": [S0, {"name": "x", "digest": {"sha256": 7}}]},
                      "champ": {"zut": 1}, "predicat_liste": {"predicate": []}, "predicat_texte": {"predicate": "x"}}.items():
        c[f"lecture_autre_{nom}"] = cas([prov(n), {**autre, **plus}])   # une attestation d'un autre type, en-tête illisible, à côté d'une bonne provenance
    c["lecture_fermeture_octets"] = cas([prov(n)], fermetures={f"{DF}@sha256:{F}": [modifie(fermeture(), produit("%%"))]})
    # Verdicts réels rejoués en forme (test 7, règle (c)) : l'image jugée n'est pas celle que la construction dit avoir produite
    c["reel_t7_non_listee"] = cas([modifie(prov([preparer(), construire(digest=AUTRE), publier()]), lambda e: e["subject"][0].__setitem__("name", f"{REG}/builds/test7"))], fermetures={})
    c["reel_t7_listee"] = cas([modifie(prov(n), lambda e: e["subject"][0].__setitem__("name", f"{REG}/builds/test7"))], fermetures={})
    c["reel_t7_sans_date"] = c["selection_sans_date_deux"]
    c["reel_t7_att_seule"] = {**c["reel_t7_listee"], "signatures": 0}
    c["reel_reglec_sans_kata"] = cas([modifie(prov([preparer(), construire(kata=False), publier()]), lambda e: e["subject"][0].__setitem__("name", f"{REG}/builds/regle-c"))], source={}, fermetures={})
    c["reel_essai_webhook"] = cas([prov([tr("publier-essai", "publier", [R("IMAGE_URL", DEPOT), R("IMAGE_DIGEST", f"sha256:{D}")])], deps=[])], source={}, fermetures={})
    return c


# Codes des verdicts réels archivés (contrôles de ec compris), pour les cas rejoués en forme
REELS = {"reel_t7_non_listee": ["porte.fermeture_plateforme", "slsa_build_scripted_build.subject_build_task_matches", "trusted_task.trusted"],
         "reel_t7_listee": ["porte.fermeture_plateforme", "slsa_build_scripted_build.subject_build_task_matches"],
         "reel_t7_sans_date": ["attestation_type.pipelinerun_attestation_found", "porte.taches_vues"],
         "reel_t7_att_seule": ["porte.fermeture_plateforme", "porte.image_signature", "slsa_build_scripted_build.subject_build_task_matches"],
         "reel_reglec_sans_kata": ["porte.construction_kata", "porte.fermeture_plateforme", "slsa_build_scripted_build.subject_build_task_matches", "slsa_source_correlated.source_code_reference_provided"],
         "reel_essai_webhook": ["slsa_source_correlated.attested_source_code_reference", "slsa_source_correlated.source_code_reference_provided", "slsa_source_version_controlled.materials_format_okay"]}
VALEURS = {"retire": None, "texte": "x", "nombre": 7, "faux": False, "nul": None, "liste": [], "objet": {}}


def chemins(v, p=()):
    for k, w in v.items() if isinstance(v, dict) else enumerate(v) if isinstance(v, list) else ():
        yield p + (k,)
        yield from chemins(w, p + (k,))


def abimes(base, prefixe):
    for ch in chemins(base):
        for nom, val in VALEURS.items():
            e = copy.deepcopy(base)
            o = e
            for k in ch[:-1]:
                o = o[k]
            if nom == "retire":
                del o[ch[-1]]
            else:
                o[ch[-1]] = copy.deepcopy(val)
            yield f"{prefixe}:{'/'.join(map(str, ch))}:{nom}", e


def reels(C, enonces):
    """Provenances réelles entières, dans l'ordre et à l'envers."""
    a = enonces(C / "reel/sample-app-f5e6bcb0.att.jsonl")
    b = enonces(C / "reel/sample-app-3a7ca1b1.att.jsonl")
    f = {f"{DF}@sha256:{F}": enonces(C / "reel/fermeture-74c265e7.att.jsonl")}
    o = f"{DEPOT}@sha256:{b[0]['subject'][0]['digest']['sha256']}"
    return {"reel:f5e6bcb0": cas(a, fermetures=f), "reel:f5e6bcb0:inverse": cas(a[::-1], fermetures=f), "reel:3a7ca1b1": cas(b, fermetures=f, ref=o), "reel:3a7ca1b1:inverse": cas(b[::-1], fermetures=f, ref=o),
            "reel:3a7ca1b1:40": cas(b * 5, fermetures=f, ref=o), "reel:3a7ca1b1:sans_la_plus_recente": cas(b[:6], fermetures=f, ref=o), "reel:f5e6bcb0:sans_fermeture": cas(a, fermetures={}), "reel:f5e6bcb0:sans_signature": cas(a, fermetures=f, signatures=0),
            "reel:f5e6bcb0:mauvaise_source": cas(a, source={"git": {"url": GIT, "revision": "d" * 40}}, fermetures=f), "reel:f5e6bcb0:sans_source": cas(a, source={}, fermetures=f)}


def tous(C, enonces, abime=True):
    c = {**ecrits(), **reels(C, enonces)}
    if abime:
        for nom, e in abimes(prov(NORMALE), "seule"):
            c[nom] = cas([e])
        for nom, e in abimes(modifie(prov(NORMALE, fin="2026-11-24T14:00:00Z"), lambda e: None), "devant"):   # abîmée et plus récente qu'une bonne
            if ":_" not in nom and not re.search(r"/_tache/(metadata|spec/serviceAccountName|status/steps)", nom) and nom.rsplit(":", 1)[1] in ("retire", "texte", "objet"):
                c[nom] = cas([e, prov(NORMALE)])
        for nom, e in abimes(prov([*NORMALE, intruse()]), "intruse"):   # ce que l'oracle refuse ne doit jamais passer
            if "resolvedDependencies/4/" in nom or nom.count("/") < 5:
                c[nom] = cas([e])
        for nom, e in abimes(fermeture(), "fermeture"):
            if nom.rsplit(":", 1)[1] in ("retire", "texte", "objet"):
                c[nom] = cas([prov(NORMALE)], fermetures={f"{DF}@sha256:{F}": [e]})
    return c


def pret(e):
    """Énoncé prêt : contenus encodés. Un objet abîmé sans _tache reste tel quel."""
    if not isinstance(e, dict):
        return e
    e = copy.deepcopy(e)
    p = e.get("predicate")
    b = p.get("buildDefinition") if isinstance(p, dict) else None
    l = b.get("resolvedDependencies") if isinstance(b, dict) else None
    for d in l if isinstance(l, list) else []:
        if isinstance(d, dict) and "_tache" in d:
            d["content"] = base64.b64encode(json.dumps(d.pop("_tache")).encode()).decode()
    return e


# Motif de chaque écart avec l'oracle : (classes, noms de cas, raison). Le premier qui convient ; sans motif, la parité échoue.
_A = r"^(seule|devant|intruse):"
ECARTS = [
    ("FORME-REFUS|PANNE-REFUS", r"", "refusé des deux côtés : ici la forme (ou l'enveloppe) se prononce d'abord"),
    # Refus de forme que l'oracle admet
    ("FORME-ADMIS", _A + r".*/digest/sha256:texte$", "digest qui n'est pas hexadécimal"),
    ("FORME-ADMIS", _A + r"predicate/buildDefinition/externalParameters(/runSpec)?:|^selection_sans_runSpec$", "runSpec absent ou d'un autre type : Chains l'émet toujours en slsa-tekton (relevé 2 : 35 provenances sur 35)"),
    ("FORME-ADMIS", _A + r"predicate/runDetails/metadata(/finishedOn)?:|^selection_(sans_date_seule|sans_metadata)$", "date de fin absente : sans elle, la plus récente ne se choisit pas"),
    ("FORME-ADMIS", r"^selection_(an_1999|fraction)$|^lecture_taskrun_fuseau$", "date qui n'a pas la forme stricte émise par Chains (l'ordre du texte doit être celui des dates)"),
    ("FORME-ADMIS", _A + r"predicateType:", "énoncé dont le type n'est pas un texte, à côté d'une bonne provenance"),
    ("FORME-ADMIS", _A + r".*/taskRef/params/\d+/value:texte$|^bundle_(deux_digests|espace|etiquette_vide)$", "référence de bundle illisible ou ambiguë"),
    ("FORME-ADMIS", _A + r".*/_tache(/metadata|/spec/params/\d+/(name|value)|/spec/taskRef/params/\d+/(name|value)|/status/results/\d+/(name|type|value)):retire$",
     "champ que Tekton émet toujours (relevé 2 : 47 TaskRuns réels contrôlés ; type de résultat facultatif dans l'API, toujours présent)"),
    ("FORME-ADMIS", _A + r".*/_tache(/.*)?:(faux|nombre|nul|liste|objet|texte)$", "type que les structures Go de Tekton n'émettent pas"),
    ("FORME-ADMIS", r"^sujet_second_digest_vide$", "sujet sans digest : un exactement par sujet"),
    ("FORME-ADMIS", r"^contenu_(liste|nul|texte)_en_plus$", "contenu pipelineTask qui n'est pas un TaskRun"),
    ("FORME-ADMIS", r"^ref_bundle_ancien$", "taskRef.bundle, retiré de l'API v1 de Tekton"),
    ("FORME-ADMIS", r"^(ref_bundle_en_double_egal|resultats_doublon|resultats_doublon_egal)$", "nom en double : la valeur lue dépendrait du lecteur"),
    ("FORME-ADMIS", r"^resultats_prefixe_ambigu_2$", "préfixes ambigus : la bibliothèque apparie par rang après tri, pas par nom"),
    ("FORME-ADMIS", r"^resultats_(sans_type|type_menteur)$", "type du résultat absent, ou contraire à sa valeur"),
    ("FORME-ADMIS", r"^lecture_casse_details$", "clé en plus dans predicate, hors de buildDefinition et runDetails"),
    ("FORME-ADMIS", r"^selection_(buildFinishedOn_ancien|buildType_v02_autre|buildType_v02_dans_v1|builder_v02_dans_v1|v02_taskrun|buildType_v02_dans_taskrun)$", "champs de la v0.2, que Chains n'émet pas ici et que la bibliothèque lirait"),
    ("FORME-ADMIS", r"^tache_\w+_(nom|ref|taskRef|params|results|steps)_au_sommet$|^tache_\w+_statut_texte$", "clé hors d'un TaskRun, que la bibliothèque lirait à la place de la vraie"),
    # Refus d'une règle que l'oracle admet
    ("PLUS-STRICT", r"^intruse|^tache_intruse_sans_(etiquettes|pipelineTask)$", "échec ouvert de Conforma : tâche non approuvée cachée"),
    ("PLUS-STRICT", r"^(tache_\w+_(etapes_vides|sans_etapes)|seule:.*/status/steps(/0)?:(liste|retire))$", "échec ouvert de Conforma : build_script_used ne lit pas status.steps"),
    ("PLUS-STRICT", r"^fermeture:", "fermeture altérée : son énoncé et ses tâches doivent avoir la forme attendue, la règle Rego ne lit que les champs utiles"),
    ("PLUS-STRICT", r"^fermeture_(deux_fois_la_meme|genre_cache|troisieme_genre_cache)$", "tâche de fermeture en double ou d'un genre que Conforma ne voit pas : deux tâches exactement"),
    ("PLUS-STRICT", r"^preparer_git_vide$", "origine git vide des deux côtés : la règle Rego les trouve égales"),
    ("PLUS-STRICT", r"^resultats_url_digest$|^sujet_(espace|arobase|etiquette_invalide|etiquette_vide)$", "référence qui n'est pas dépôt[:étiquette]@digest : la bibliothèque la normalise"),
    ("PANNE-ADMIS", r"^contenu_\w+_en_plus$", "contenu pipelineTask illisible : l'oracle ignore la tâche, l'enveloppe s'arrête"),
    ("PANNE-ADMIS", r"^(seule|devant):subject/0/digest", "énoncé sans le sujet jugé : l'enveloppe s'arrête, ec l'ignore"),
    ("AVERTIS|TERMES", r"", "étiquette pipelineTask absente : Conforma se tait, ici la tâche est nommée"),
]


def raison(n, classe):
    return next((m for c, r, m in ECARTS if re.fullmatch(c, classe) and re.search(r, n)), None)


def entree_directe(c):
    """Entrée de Kyverno, comme l'enveloppe la construit ; None si elle aurait refusé (contenu illisible, sujet absent)."""
    def p(e, d):
        if not any(isinstance(s, dict) and isinstance(s.get("digest"), dict) and s["digest"].get("sha256") == d for s in (e.get("subject") if isinstance(e, dict) and isinstance(e.get("subject"), list) else [])):
            raise ValueError
        b = e.get("predicate")
        b = b.get("buildDefinition") if isinstance(b, dict) else None
        l = b.get("resolvedDependencies") if isinstance(b, dict) else None
        return {"enonce": e, "taches": [json.loads(base64.b64decode(x["content"], validate=True)) for x in (l if isinstance(l, list) else []) if isinstance(x, dict) and x.get("name") == "pipelineTask" and "content" in x]}
    b = entree_brute(c)
    depot, d = b["appelant"]["image"].split("@sha256:")
    try:
        return {"appelant": {"digest": d, "depot": depot, "source": b["appelant"]["source"]}, "horloge": b["horloge"], "signatures": b["signatures"], "provenances": [p(e, d) for e in b["enonces"]],
                "fermetures": {r: [p(e, r.split("@sha256:")[1]) for e in l] for r, l in b["fermetures"].items()}}
    except (ValueError, TypeError):
        return None


def directes():
    """Entrées malformées données sans l'enveloppe qui les construit : aucune ne doit être admise. « témoin » : l'entrée normale, admise."""
    base = entree_directe(cas([prov(NORMALE)]))
    r = {"temoin": base}
    for k in ("appelant", "signatures", "provenances", "fermetures"):
        r[f"{k}:absent"] = {a: b for a, b in base.items() if a != k}
        for nom, v in (("texte", "x"), ("nul", None), ("nombre", 7), ("liste", []), ("objet", {}), ("textes", ["x"]), ("vides", [{}])):
            if not (k == "signatures" and nom in ("textes", "vides")):
                r[f"{k}:{nom}"] = {**base, k: v}
    for nom, f in {"source absente": lambda e: e["appelant"].pop("source"), "digest absent": lambda e: e["appelant"].pop("digest"), "taches absentes": lambda e: e["provenances"][0].pop("taches"), "taches vides": lambda e: e["provenances"][0].__setitem__("taches", []),
                   "taches texte": lambda e: e["provenances"][0].__setitem__("taches", "x"), "tache en moins": lambda e: e["provenances"][0]["taches"].pop(), "tache nulle": lambda e: e["provenances"][0]["taches"].__setitem__(0, None),
                   "tache en plus": lambda e: e["provenances"][0]["taches"].append(e["provenances"][0]["taches"][0]), "enonce absent": lambda e: e["provenances"][0].pop("enonce"), "enonce nul": lambda e: e["provenances"][0].__setitem__("enonce", None),
                   "sujet vide": lambda e: e["provenances"][0]["enonce"].__setitem__("subject", []), "fermeture texte": lambda e: e["fermetures"].update({k: "x" for k in e["fermetures"]}), "fermeture nulle": lambda e: e["fermetures"].update({k: None for k in e["fermetures"]}),
                   "fermeture sans taches": lambda e: [x.pop("taches") for l in e["fermetures"].values() for x in l], "fermeture, tache en moins": lambda e: [x["taches"].pop() for l in e["fermetures"].values() for x in l],
                   "fermeture, taches vides": lambda e: [x.__setitem__("taches", []) for l in e["fermetures"].values() for x in l]}.items():
        r[nom] = modifie(base, f)
    return r


def entree_oracle(c):
    return {"attestations": [{"statement": pret(e)} for e in c["enonces"]], "image": {"ref": c["ref"], "signatures": [{"keyid": "", "sig": "x"}] * c["signatures"], "source": c["source"]},
            "snapshot": {"components": [{"containerImage": c["ref"]}]}, "fermetures": {r: [pret(e) for e in l] for r, l in c["fermetures"].items()}}


def entree_brute(c):
    return {"appelant": {"image": c["ref"], "source": c["source"]}, "horloge": "2026-11-24T15:00:00Z", "signatures": ["x"] * c["signatures"], "enonces": [pret(e) for e in c["enonces"]],
            "fermetures": {r: [pret(e) for e in l] for r, l in c["fermetures"].items()}}
