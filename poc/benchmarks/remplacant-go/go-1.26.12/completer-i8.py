#!/usr/bin/python3 -I
"""Passage à Go 1.26.12, I8 : ce que epingler.py ne fait pas dans les scripts de la principale (chemins du layout, FIN_BUILD, dossier de la VSA,
attendus de releve-zot.sh, commentaires et messages devenus faux). S'applique à un ARBRE déjà passé par epingler.py, jamais à la principale.
Chaque ligne : fichier, ancien, nombre EXACT d'occurrences, neuf ; un compte différent arrête tout, rien n'est écrit.
Usage : completer-i8.py <arbre> <JJ/MM/AAAA>"""
import os, re, subprocess, sys
B = "poc/bricks/"; H = B + "08-trust-plane/"; Q = " (« Un seul digest ») : images d'essai et image réelle en Go "
def fin(m): print("ARRÊT :", m); sys.exit(1)
if len(sys.argv) != 3 or not re.fullmatch(r"\d\d/\d\d/20\d\d", sys.argv[2]): fin("usage : completer-i8.py <arbre> <JJ/MM/AAAA>")
A, J = sys.argv[1], sys.argv[2]
if os.path.exists(A + "/.git/worktrees") or os.path.realpath(A) == "/home/gigi/Documents/git/github/gigi206/supply-chain": fin("arbre de la principale : refusé")
L11, L12 = "w/b04-1.26.11/app-layout", "w/b04-1.26.12/app-layout"
T = [
    (H + "voie-d.sh", "toolchain Go 1.26.11 (brique 07c ;", 1, "toolchain Go 1.26.12 (1.26.11 : brique 07c ;"),
    (H + "voie-d.sh", "champ par champ à f5e6bcb0", 1, "champ par champ à 96f729be"),
    (H + "voie-d.sh", "# Brique 07c, étape 7 (2026-11-24) : Go 1.26.11 au lieu", 1, f"# Passage à Go 1.26.12 ({J}) : image de build c0499d43, binaire 4545963a, référence 96f729be ; les valeurs du 24/11 suivent.\n# Brique 07c, étape 7 (2026-11-24) : Go 1.26.11 au lieu"),
    (H + "voie-d.sh", "# 07c : 1.26.10 avant le 24/11/2026", 1, f"# 1.26.11 (07c) avant le {J}"),
    (H + "voie-d.sh", "(brique 04, Go 1.26.11 : 07c)", 1, "(brique 04, Go 1.26.12)"),
    (H + "voie-d.sh", "# binaire en Go 1.26.11 (07c ; 03 : e3749c68)", 1, "# binaire en Go 1.26.12 (03 : e3749c68)"),
    (H + "voie-d.sh", "(Go 1.26.11, image $APP_REF)", 1, "(Go 1.26.12, image $APP_REF)"),
    (H + "construction.sh", "image attendue f5e6bcb0 (3a7ca1b1 avant la 07c)", 1, "image attendue 96f729be (f5e6bcb0 avant Go 1.26.12)"),
    (H + "construction.sh", L11 + "}  # image sample-app de la brique 04, Go 1.26.11 (07c, étape 7 ; w/b04/app-layout avant)", 1, L12 + "}  # image sample-app de la brique 04, Go 1.26.12 (w/b04-1.26.11 avant)"),
    (H + "construction.sh", "Go 1.26.11 (07c, étape 7 ; 3a7ca1b1 avant)", 1, "Go 1.26.12 (f5e6bcb0 avant)"),
    (H + "construction.sh", "# binaire en Go 1.26.11 (07c ; e3749c68, brique 03, avant)", 1, "# binaire en Go 1.26.12 (56f3cd7d avant)"),
    (H + "construction.sh", "# voie-d.sh image, Go 1.26.11 (07c, étape 7 ; d50ae575 avant)", 1, "# voie-d.sh image, Go 1.26.12 (8c11e856 avant)"),
    (H + "stockage.sh", L11 + "}   # image sample-app de la brique 04, Go 1.26.11 (07c ; w/b04/app-layout avant)", 1, L12 + "}   # image sample-app de la brique 04, Go 1.26.12 (w/b04-1.26.11 avant)"),
    (H + "stockage.sh", "# 07c, étape 7" + Q + "1.26.11 ; 3a7ca1b1 avant le 24/11/2026", 1, "# 07c, étape 7" + Q + f"1.26.12 ; f5e6bcb0 avant le {J}"),
    (H + "tekton.sh", L11, 2, L12),
    (H + "tekton.sh", "# 07c, étape 7" + Q + "1.26.11 ; 3a7ca1b1 avant le 24/11/2026", 2, "# 07c, étape 7" + Q + f"1.26.12 ; f5e6bcb0 avant le {J}"),
    (H + "entrees-hote.sh", L11, 1, L12),
    (H + "buildkit.sh", "comparées à f5e6bcb0", 1, "comparées à 96f729be"), (H + "buildkit.sh", "comparée à f5e6bcb0", 1, "comparée à 96f729be"),
    (H + "buildkit.sh", "# Brique 07c, étape 7 (2026-11-24) : Go 1.26.11 ;", 1, f"# Passage à Go 1.26.12 ({J}) : image de build c0499d43, image attendue 96f729be, binaire 4545963a ; les valeurs du 24/11 suivent.\n# Brique 07c, étape 7 (2026-11-24) : Go 1.26.11 ;"),
    (H + "buildkit.sh", "# voie-d.sh image (Go 1.26.11, 07c)", 1, "# voie-d.sh image (Go 1.26.12)"), (H + "buildkit.sh", "# 07c (Go 1.26.11) ; 3a7ca1b1 avant le 24/11/2026", 1, f"# Go 1.26.12 ; f5e6bcb0 (07c) avant le {J}"),
    (H + "buildkit.sh", "# 07c ; e3749c68 avant", 1, "# Go 1.26.12 ; 56f3cd7d (07c) avant"),
    (H + "preuves.sh", "(f5e6bcb0 depuis la 07c, 3a7ca1b1 avant)", 1, "(96f729be depuis Go 1.26.12, f5e6bcb0 avant)"),
    (H + "preuves.sh", "image f5e6bcb0 (3a7ca1b1 avant la 07c)", 1, "image 96f729be (f5e6bcb0 avant Go 1.26.12)"),
    (H + "preuves.sh", "APP_DIGEST (politique.sh) = f5e6bcb0 pour", 1, "APP_DIGEST (politique.sh) = 96f729be pour"),
    (H + "rejeu.sh", "#\n# Usage (racine du dépôt) : [POUSSER_VSA=1]", 1, f"#\n# Additif du {J} (passage à Go 1.26.12, « Un seul digest ») : sample-app en Go 1.26.12, image 96f729be, image de build c0499d43, layout de\n"
        "# référence w/b04-1.26.12, VSA et VEX de 96f729be, publier-essai re-signée (ec4b9a4b, en tête de la liste revue). Un rejeu ne refait plus\n# l'image de build 8c11e856, que cite la tâche de caddy (brique 21). PAS ENCORE REJOUÉ.\n#\n# Usage (racine du dépôt) : [POUSSER_VSA=1]"),
    (H + "rejeu.sh", "lié au seul digest f5e6bcb0, que J7 construit", 1, "lié au seul digest 96f729be, que J7 construit"),
    (H + "rejeu.sh", "le journal r5-pousser_vsa.log de f5e6bcb0 existe", 1, "le journal r5-pousser_vsa.log de 96f729be existe"),
    (H + "rejeu.sh", "  # 07c, commit d'archive (2026-11-25T18:13:40Z) : VSA de f5e6bcb0 (resultats/f5e6bcb0 de la 10), défauts de replay.sh portés à f5e6bcb0.", 1,
        f"  # Passage à Go 1.26.12 ({J}) : VSA de 96f729be (resultats/96f729be de la 10), défauts de replay.sh portés à 96f729be ; f5e6bcb0 avant."),
    (H + "rejeu.sh", 'resultats/f5e6bcb0" mise run replay', 1, 'resultats/96f729be" mise run replay'),
    (B + "07a-sbom-grype/plateforme.sh", "# 07c, étape 7 : Go 1.26.11 (3a7ca1b1 avant)", 1, "# Go 1.26.12 (f5e6bcb0 avant)"),
    (B + "07a-sbom-grype/g7-etat.sh", "sujet du CronJob scan-sample-app (07c, v3)", 1, f"sujet du CronJob scan-sample-app (Go 1.26.12, {J} ; f5e6bcb0 avant)"),
    (B + "10-independent-replay/replay.sh", "\nRESULTATS_REPLAY=${RESULTATS_REPLAY:-$R/f5e6bcb0}   # défaut : dossier de f5e6bcb0 ;", 1,
        f"\n# Passage à Go 1.26.12 ({J}) : les défauts sont ceux de 96f729be / 3e0745a8 ; ceux de f5e6bcb0 / 9539952b restent en commentaire.\nRESULTATS_REPLAY=${{RESULTATS_REPLAY:-$R/96f729be}}   # défaut : dossier de 96f729be ;"),
    (B + "10-independent-replay/replay.sh", "# sujet de la provenance (07c, Go 1.26.11)", 1, "# sujet de la provenance (Go 1.26.12)"),
    (B + "10-independent-replay/replay.sh", "\nIMAGE=${IMAGE:-", 1, "\n# IMAGE=builds/sample-app@sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7   # Go 1.26.11 (07c, VSA du 25/11/2026)\nIMAGE=${IMAGE:-"),
    (B + "10-independent-replay/replay.sh", "\nINVOCATION=${INVOCATION:-", 1, "\n# INVOCATION=9539952b-07a7-4a0b-a6e1-084304d0e8af   # PipelineRun de f5e6bcb0 (07c, étape 7), fin 2026-11-24T13:27:42Z\nINVOCATION=${INVOCATION:-"),
    (B + "10-independent-replay/replay.sh", "}   # PipelineRun de f5e6bcb0 (07c, étape 7), fin 2026-11-24T13:27:42Z", 1, "}   # PipelineRun de 96f729be (I5), fin 2026-12-30T14:30:52Z"),
    (B + "10-independent-replay/replay.sh", "\nFIN_BUILD=${FIN_BUILD:-2026-11-24T13:27:42Z}   # finishedOn de 9539952b, vérifié en R3 le 24/11/2026 (07c)", 1,
        "\n# FIN_BUILD=2026-11-24T13:27:42Z   # finishedOn de 9539952b, vérifié en R3 le 24/11/2026 (07c)\nFIN_BUILD=${FIN_BUILD:-2026-12-30T14:30:52Z}   # finishedOn de 3e0745a8, vérifié en R3 le 31/12/2026"),
    (B + "20-kpi/releve-zot.sh", "# Deb 17cc214b : VSA 5bca79d7", 1, f"# Image 96f729be (Go 1.26.12, {J}) : une VSA, un VEX (30/12/2026), un scan au moins, provenance de Chains ; f5e6bcb0 reste dans Zot.\n"
        'attendu "VSA de 96f729be (builds/vsa/sample-app)" "$(compte builds/sample-app 96f729be29fb builds/vsa/sample-app)" 1\nattendu "VEX de 96f729be (builds/vex/sample-app)" "$(compte builds/sample-app 96f729be29fb builds/vex/sample-app)" 1\n'
        'attendu "au moins un scan de 96f729be" "$([ "$(compte builds/sample-app 96f729be29fb builds/scan/sample-app)" -ge 1 ] && echo oui || echo non)" oui\nattendu "provenance SLSA v1 dans le .att de 96f729be" "$(prov builds/sample-app 96f729be29fb)" oui\n# Deb 17cc214b : VSA 5bca79d7'),
]
x, ko = {}, 0
for f, v, n, w in T:
    if f not in x: x[f] = open(f"{A}/{f}", encoding="utf-8").read()
    c = x[f].count(v)
    if c != n: print(f"KO   {f} : « {v.strip()[:60]} » vu {c} fois, attendu {n}"); ko += 1; continue
    x[f] = x[f].replace(v, w)
if ko: fin(f"{ko} écart(s), rien écrit")
for f, t in x.items():
    r = subprocess.run(["bash", "-n"], input=t, text=True, capture_output=True)
    if r.returncode: fin(f"{f} : syntaxe, {r.stderr.strip()[:120]}")
for f, t in x.items(): open(f"{A}/{f}", "w", encoding="utf-8").write(t)
print(f"{len(T)} retouches, {sum(n for _, _, n, _ in T)} occurrences, {len(x)} fichiers")
