#!/usr/bin/env python3
"""closure : corrections de la branche principale pour la bascule (cadrage-bascule.md). Aucune n'est appliquée ici : le script écrit
dans l'arbre qu'on lui donne, une copie jetable. Chaque remplacement est compté.
  corriger <arbre>                              correctif, valeurs inconnues sous la forme A_REMPLIR_<nom>
  remplir <arbre> <nom>=<valeur>…               remplace chaque A_REMPLIR_<nom> ; refuse un nom absent
  pipeline <source> <destination> <ancre>=><valeur>…   pipeline sans signature, valeurs remplacées une fois chacune"""
import re
import sys

T1 = "6a97118d4241c997e8246c649fbf43422b185d3ee168067b16e0679a225e71ff"
T2 = "0765bf9886388b8e7929238f53e80486ea7bc38b574de8846f639723c47e2db0"
S1 = "a29d3000ead86778424d4480c9b2f16e830b1e2a8b481f4e303e936d8d94a93f"
S2 = "582b4299a321f70a0eadbf1880681302851588c3e4b8ee765601665281b3c1b4"
IMAGE = "6f9359b159527b146504c7c85b33801ec0532607f332eb0979e1a1ce426eb265"
H = "50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21"
F = "7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372"
PD = "8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af"
PR = "7d361cb1d5ea9b7994727f839bc4365a29e4ebdc7948fceff4176b4a371abd6a"
D = "06-deb-sbuild/fermetures/closure"
B = "poc/bricks/"


def editer(arbre, fichier, paires):
    with open(f"{arbre}/{B}{fichier}", encoding="utf-8") as f:
        s = f.read()
    for a, b in paires:
        if s.count(a) != 1:
            sys.exit(f"{fichier} : {s.count(a)} occurrence(s) de « {a[:80]} » (attendu : 1)")
        s = s.replace(a, b)
    with open(f"{arbre}/{B}{fichier}", "w", encoding="utf-8") as f:
        f.write(s)


def corriger(arbre):
    editer(arbre, "07d-deb-go126/rejeu-bloc.sh", [
        ("#   sources          B3 : après « s4b.sh taches_sources sources », fermeture des sources = 50dc73f7 ($W/s4b-06/sources-1.digest).\n",
         "#   closure_image, closure_taches, closure_pipeline  B3 (bascule vers closure, ADR 0009) : image d'outils de closure copiée depuis\n"
         "#                    l'hôte ; ses deux tâches et la pipeline prefetch-sources-sample-app republiées sans signature.\n"
         "#   sources          B3 : après « s4b.sh sources », fermeture des sources = 7959d4bb ($W/s4b-06/sources-1.digest).\n"),
        ("tkn, crane, oras, clé des tâches présente (test -s), archive Go (sha256), les 8 fichiers signés (sha256,",
         "tkn, crane, oras, clé des tâches présente (test -s), archive Go (sha256), les 11 fichiers signés (sha256,"),
        ("#   pipeline_deb     B5d : pipeline sample-app-deb (8ca3739a).\n", "#   pipeline_deb     B5d : pipeline sample-app-deb (fermeture de closure).\n"),
        (" sur la pipeline 8ca3739a.\n", " sur la pipeline de B5d.\n"),
        (f"SOURCES_ATTENDUES=sha256:{H}   # rejeu-06-reprise-a.log l. 438, B3\n",
         f"SOURCES_ATTENDUES=sha256:{F}   # fermeture de closure, B3 (50dc73f7 avec Hermeto)\n"
         "PIPE_SOURCES=$REG/tekton/pipelines/prefetch-sources-sample-app@sha256:A_REMPLIR_SOURCES\n"
         "CLOSURE_OCI=${CLOSURE_OCI:-$HOME/.cache/supply-chain-poc/08/telechargements/oci/plateforme/outils-prefetch-closure}   # hors de $W\n"
         "DEPOT_CLOSURE=plateforme/outils-prefetch-closure\n"
         f"CLOSURE_IMAGE=sha256:{IMAGE}\n"),
        (f"PIPE_DEB=$REG/tekton/pipelines/sample-app-deb@sha256:{PD}\n", "PIPE_DEB=$REG/tekton/pipelines/sample-app-deb@sha256:A_REMPLIR_DEB\n"),
        ('F_TACHE_DEB="',
         f'F_TACHES_CLOSURE="{D}/prefetch-gomod.signee.yaml|tekton/tasks/prefetch-gomod|{S1}|sha256:{T1}|bascule\n'
         f'{D}/publier-fermeture.signee.yaml|tekton/tasks/publier-fermeture|{S2}|sha256:{T2}|bascule"\n'
         f'F_PIPE_SOURCES="{D}/prefetch-sources-sample-app.signee.yaml|tekton/pipelines/prefetch-sources-sample-app|A_REMPLIR_SOURCES_SHA|sha256:A_REMPLIR_SOURCES|bascule"\n'
         'F_TACHE_DEB="'),
        (f"07d-deb-go126/deb/sample-app-deb-4.signee.yaml|tekton/pipelines/sample-app-deb|c5680efe4bdf67cfb8644fc1e80a190c83fe105c429b4dceed1429d720046033|sha256:{PD}|07d-4",
         "07d-deb-go126/deb/sample-app-deb-4.closure.signee.yaml|tekton/pipelines/sample-app-deb|A_REMPLIR_DEB_SHA|sha256:A_REMPLIR_DEB|bascule"),
        ('tekton/tasks/publier-image@sha256:d21931f3   J7 (construction)\nbuilds/fermetures/sample-app-sources@sha256:50dc73f7   B3 (sources)"',
         'tekton/tasks/publier-image@sha256:d21931f3   J7 (construction)"'),
        ('  for g in "F_TACHES|" "F_PIPE_FERMETURE|"',
         '  for g in "|$DEPOT_CLOSURE@${CLOSURE_IMAGE:0:15}" "F_TACHES_CLOSURE|" "F_PIPE_SOURCES|" "|builds/fermetures/sample-app-sources@${SOURCES_ATTENDUES:0:15}" \\\n'
         '           "F_TACHES|" "F_PIPE_FERMETURE|"'),
        ("  echo \"## fichiers signés, vérifiés contre la clé publique des tâches\"\n",
         "  attendu \"image de closure sur l'hôte (sha256 du manifeste)\" \"sha256:$(sha256sum < \"$CLOSURE_OCI/blobs/sha256/${CLOSURE_IMAGE#sha256:}\" | cut -c1-64)\" \"$CLOSURE_IMAGE\"\n"
         "  echo \"## fichiers signés, vérifiés contre la clé publique des tâches\"\n"),
        ('  done <<< "$F_TACHES\n$F_PIPE_FERMETURE\n', '  done <<< "$F_TACHES_CLOSURE\n$F_PIPE_SOURCES\n$F_TACHES\n$F_PIPE_FERMETURE\n'),
        ('  attendu "fichiers signés contrôlés" "$n" 8\n', '  attendu "fichiers signés contrôlés" "$n" 11\n'),
        ("etape_sources() { # B3, après s4b.sh taches_sources sources\n",
         "etape_closure_image() { # B3 : image d'outils de closure, compte poc-ecriture\n"
         "  auth_ouvrir\n"
         "  oras cp --from-oci-layout \"$CLOSURE_OCI@$CLOSURE_IMAGE\" \"$REG_HOTE/$DEPOT_CLOSURE@$CLOSURE_IMAGE\" --to-ca-file \"$P/ca-poc.crt\" --to-registry-config \"$TD/auth/docker/config.json\" \\\n"
         "    > \"$TD/oras-closure.out\" 2>&1 < /dev/null || echec \"oras cp de l'image de closure : $(tail -n 2 \"$TD/oras-closure.out\" | tr '\\n' ' ')\"\n"
         "  attendu \"image de closure relue (anonyme)\" \"$(present \"$DEPOT_CLOSURE@$CLOSURE_IMAGE\")\" \"$CLOSURE_IMAGE\"\n"
         "}\n"
         "etape_closure_taches() { republier \"$F_TACHES_CLOSURE\"; }   # B3, après closure_image\n"
         "etape_closure_pipeline() { # B3 : pipeline, puis sa référence là où s4b.sh sources la lit\n"
         "  republier \"$F_PIPE_SOURCES\"\n"
         "  attendu \"PIPE_SOURCES\" \"${PIPE_SOURCES#*@}\" \"$(cut -d'|' -f4 <<< \"$F_PIPE_SOURCES\")\"\n"
         "  mkdir -p \"$W/s4b-06\" && echo \"$PIPE_SOURCES\" > \"$W/s4b-06/prefetch-sources-sample-app.ref\"\n"
         "}\n\n"
         "etape_sources() { # B3, après s4b.sh sources\n"),
        ('E="entree graine sources ', 'E="entree graine closure_image closure_taches closure_pipeline sources '),
    ])
    editer(arbre, "08-trust-plane/rejeu.sh", [
        ("# gardées ; S4b réduite à taches_sources et sources (B3), S4a", "# gardées ; S4b réduite à sources (B3, après les étapes closure_* du script frère), S4a"),
        ('  etape "06 (S4b, sources)" env RESULTATS="$RB07D" mise exec -- "$b06/s4b.sh" taches_sources sources   # B3\n',
         "  # Bascule vers closure (ADR 0009) : ses tâches et sa pipeline, déjà signées, sont republiées ; s4b.sh ne signe plus celles de Hermeto\n"
         '  etape "07d (closure_image)" bloc07d closure_image               # B3\n'
         '  etape "07d (closure_taches)" bloc07d closure_taches             # B3\n'
         '  etape "07d (closure_pipeline)" bloc07d closure_pipeline         # B3\n'
         '  etape "06 (S4b, sources)" env RESULTATS="$RB07D" mise exec -- "$b06/s4b.sh" sources   # B3\n'),
    ])
    editer(arbre, "07d-deb-go126/construction-go-4.sh", [
        (f"\nSOURCES=$REG/builds/fermetures/sample-app-sources@sha256:{H}\n", f"\nSOURCES=$REG/builds/fermetures/sample-app-sources@sha256:{F}   # closure (50dc73f7 avec Hermeto)\n"),
        (f"\nPIPEGO=$REG/tekton/pipelines/sample-app-deb@sha256:{PD}   # pipeline 1.0.0-4 (construction-go-4-bundle_pipeline.log)\n",
         "\nPIPEGO=$REG/tekton/pipelines/sample-app-deb@sha256:A_REMPLIR_DEB   # pipeline 1.0.0-4, fermeture de closure (8ca3739a avec Hermeto)\n"),
    ])
    editer(arbre, "05-rpm-mock/m1b-construction.sh", [
        (f"\nFERMETURE_SOURCES=$REG/builds/fermetures/sample-app-sources@sha256:{H}   # m4c.sh\n",
         f"\nFERMETURE_SOURCES=$REG/builds/fermetures/sample-app-sources@sha256:{F}   # closure (50dc73f7 avec Hermeto, m4c.sh)\n"),
        (f"\nPIPELINE_REF=$REG/tekton/pipelines/sample-app-rpm@sha256:{PR}   #", "\nPIPELINE_REF=$REG/tekton/pipelines/sample-app-rpm@sha256:A_REMPLIR_RPM   # fermeture de closure ; avec Hermeto, 7d361cb1 :"),
    ])
    editer(arbre, "05-rpm-mock/m5b-republier.sh", [
        ("#   pipeline_construction  sample-app-rpm (construction/sample-app-rpm.m1b.signee.yaml)\n",
         "#   pipeline_construction  sample-app-rpm (construction/sample-app-rpm.closure.signee.yaml, fermeture de closure)\n"),
        (f"construction/sample-app-rpm.m1b.signee.yaml tekton/pipelines/sample-app-rpm 8b96852f970da6e1bccab3491587705cff16cafdf3649e312f9d6b87208e66e8 sha256:{PR} ",
         "construction/sample-app-rpm.closure.signee.yaml tekton/pipelines/sample-app-rpm A_REMPLIR_RPM_SHA sha256:A_REMPLIR_RPM "),
    ])
    editer(arbre, "05-rpm-mock/m5b-rejeu.sh", [
        (f"\nPIPE_CONSTRUCTION=tekton/pipelines/sample-app-rpm@sha256:{PR} ", "\nPIPE_CONSTRUCTION=tekton/pipelines/sample-app-rpm@sha256:A_REMPLIR_RPM "),
    ])


CORRIGES = ["07d-deb-go126/rejeu-bloc.sh", "08-trust-plane/rejeu.sh", "07d-deb-go126/construction-go-4.sh", "05-rpm-mock/m1b-construction.sh",
            "05-rpm-mock/m5b-republier.sh", "05-rpm-mock/m5b-rejeu.sh"]


def remplir(arbre, valeurs):
    vus = dict.fromkeys(valeurs, 0)
    for fichier in CORRIGES:
        with open(f"{arbre}/{B}{fichier}", encoding="utf-8") as f:
            s = f.read()
        for nom, v in valeurs.items():
            s, n = re.subn(rf"A_REMPLIR_{nom}(?![A-Z_])", v, s)
            vus[nom] += n
        with open(f"{arbre}/{B}{fichier}", "w", encoding="utf-8") as f:
            f.write(s)
    if 0 in vus.values():
        sys.exit(f"valeur sans emplacement : {vus}")
    print(" ".join(f"{k}:{n}" for k, n in vus.items()))


def pipeline(source, destination, paires):
    with open(source, encoding="utf-8") as f:
        s = f.read()
    s, n = re.subn(r"  annotations:\n    tekton\.dev/signature: \S+\n", "", s)
    if n > 1 or "tekton.dev/signature" in s:
        sys.exit("signature : forme inattendue")
    for a, b in paires:
        if s.count(a) != 1:
            sys.exit(f"{source} : {s.count(a)} occurrence(s) de « {a} »")
        s = s.replace(a, b)
    with open(destination, "w", encoding="utf-8") as f:
        f.write(s)


if __name__ == "__main__":
    c, a = (sys.argv[1], sys.argv[2:]) if len(sys.argv) > 2 else ("", [])
    if c == "corriger":
        corriger(a[0])
    elif c == "remplir":
        remplir(a[0], dict(x.split("=", 1) for x in a[1:]))
    elif c == "pipeline":
        pipeline(a[0], a[1], [x.split("=>", 1) for x in a[2:]])
    else:
        sys.exit(__doc__)
