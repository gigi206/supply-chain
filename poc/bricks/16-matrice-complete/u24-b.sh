#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04 : jalon B, premier PipelineRun de builder-sbuild:16-u24 (prédictions BU-1 à BU-24 :
# resultats/u24-b-predictions.md, commitées avant la question ; accord « Lancer B (Reco.) », 2026-12-25T14:19:37Z,
# question 12:57:37Z). Modèles : d12-b.sh (contrôles, repris tels quels), u24-t2.sh (VM), u24-reprise-openbao.sh.
#   sec          hôte seul : valeurs lues dans les fichiers, fichiers signés, témoins dans un Zot jetable local, PipelineRun rendu,
#                attendus lus dans le journal du banc de T (passage 3), témoins de la comparaison.
#   vm-demarrer  ACCORD : seuils de l'hôte, puis virsh (réseau, VM éteintes parmi les trois) ; attente de 600 s au plus, en lecture.
#   reprise      ACCORD : OpenBao descellé et contrôlé ; pods de la TSA et de Chains recréés s'il le faut ; jeton témoin ; un passage du
#                CronJob horodatage ; étiquettes, ConfigMap, politique et label de pod dont B dépend. Arrêt fermé.
#   build        ACCORD : lectures et témoin de provenance (arrêt fermé), dry-run, un PipelineRun, comparaison au banc, provenance,
#                horodatage, Grafana. Après le create, tout est en mesure. Aucun delete, aucun Event, aucune couche tirée.
#   vm-arreter   ACCORD : virsh shutdown des seules VM démarrées par vm-demarrer, jamais destroy ; le réseau reste actif.
# Relance (une seule, accord) : si b-16-u24-builder-1 existe dans le cluster, build exige RELANCE='raison' et lance b-16-u24-builder-2.
# Un refus d'avant le create ne crée aucun PipelineRun : le passage suivant reste un premier essai.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-b.sh <étape>
#   (journal resultats/u24-b-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, KUBECONFIG, signe, passage_ok
B=$repo/poc/bricks
AA=$h/auto-amorcage
RES=$h/resultats
CA=$P/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
T=$HOME/.cache/supply-chain-poc/16/u24-b
TV=$HOME/.cache/supply-chain-poc/16/u24-b-vm   # marqueur des VM démarrées ; hors de T, effacé à chaque étape
ZJ=127.0.0.1:5078
ZJPID=""
NS=builds
PR='b-16-u24-builder-1'
PR_D='b-16-d12-builder-1'
U=$h/ubuntu2404
SIGNEE=$U/pipelines/builder-sbuild.signee.yaml
TPD=$U/taches/prefetch-deb.signee.yaml
TPP=$U/taches/preparer-builder.signee.yaml
TCB=$U/taches/construire-builder.signee.yaml
POLITIQUE=$U/politiques/prefetch-deb-noble-sortie.yaml
PG=$B/07d-deb-go126/pipeline-go.sh
BL=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/builder.log
J_BANC=$RES/u24-t-banc.log
J_BT=$RES/u24-t2-bundles-taches.log
J_BP=$RES/u24-t2-bundles-pipeline.log
J_SP=$RES/u24-t2-signer-pipeline.log
J_DB=$RES/d12-b-build.log
DEPOT_N=builds/builders/sbuild-ubuntu2404
DEPOT_D=builds/builders/sbuild-debian12
DEPOT_G=builds/builders/sbuild-debian13
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
PUB=$P/taches.pub
SHA_PR_PREDIT=5cfea240a21a46d6385e3173d7e142827a22eec623e993a8aba267457d6d7813   # BU-4 (u24-b-predictions.md)
SHA_CA_PREDIT=b918b8b1   # BU-9, préfixe ; valeur entière lue dans le journal du banc
NET=supply-chain-poc
VMS="sc-stockage sc-confiance sc-build"
MEM_AUTRES=5500 MEM_MIN=3000   # Mo : autres charges de l'hôte, marge (u24-t-banc.sh)
DISQUE_SEUIL=15360             # Mo libres sur /home
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
borne() { # libellé valeur min max (entiers)
  if [ -n "$2" ] && [ "$2" -ge "$3" ] 2> /dev/null && [ "$2" -le "$4" ]; then echo "OK   $1 : $2 (entre $3 et $4)"
  else echo "ÉCART $1 : ${2:-absent} (attendu entre $3 et $4)"; ECARTS=$((ECARTS + 1)); fi
}
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
une() { # libellé fichier motif-sed : valeur unique extraite, arrêt sinon
  local v; v=$(sed -n "$3" "$2")
  attendu "$1 : une seule valeur" "$(grep -c . <<< "$v")" 1 >&2   # sur stderr : la sortie standard est la valeur
  printf '%s' "$v"
}
bornes() { une "$1 (bornes, builder.log du rejeu)" "$BL" "s|^OK   $1 : [0-9]* (entre \\([0-9]*\\) et \\([0-9]*\\))\$|\\1 \\2|p"; }
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}

# Lecture du journal du banc de T et des journaux de Tekton (normalisés de la même façon) ; aucune valeur recopiée.
cat_norme() { cat <<'PY'
import json, re, sys
mode, f = sys.argv[1], sys.argv[2]
L = open(f, encoding='utf-8', errors='replace').read().split('\n')
def bloc(cle):
    out, dedans = [], False
    for l in L:
        if l.startswith('#'):
            dedans = l.startswith('### ' + cle)
            continue
        if dedans and l.startswith('     '):
            out.append(l[5:])
    return out
def norme(l): return re.sub(r' en [0-9]+ s', '', l.strip())
def canon(v):
    if isinstance(v, str): v = json.loads(v)
    return json.dumps(v, sort_keys=True, separators=(',', ':'))
if mode == 'banc':      # banc clé préfixe : lignes du bloc qui commencent par le préfixe
    for l in bloc(sys.argv[3]):
        if l.strip().startswith(sys.argv[4]): print(norme(l))
elif mode == 'bloc':    # journal clé : lignes brutes d'un bloc (témoin de sec : journal de R lu comme un journal de Tekton)
    print('\n'.join(bloc(sys.argv[3])))
elif mode == 'res-fabrique':  # banc clé type(object|string) : TaskRun fabriqué à partir des lignes « résultat » du banc (témoin de sec)
    r = []
    for l in bloc(sys.argv[3]):
        m = re.fullmatch(r'résultat ([A-Z_]+) : (.+)', l.strip())
        if m: r.append({'name': m.group(1), 'type': sys.argv[4], 'value': json.loads(m.group(2)) if sys.argv[4] == 'object' else m.group(2)})
    print(json.dumps({'status': {'results': r + [{'name': 'AUTRE', 'type': 'string', 'value': 'x'}]}}))
elif mode == 'tek':     # journal préfixe
    for l in L:
        if l.strip().startswith(sys.argv[3]): print(norme(l))
elif mode == 'tmpfs':   # banc clé : « libellé|Mo » des relevés du tmpfs
    for l in bloc(sys.argv[3]):
        m = re.fullmatch(r'tmpfs /w : ([0-9]+) Mo \((.+)\)', l.strip())
        if m: print(m.group(2) + '|' + m.group(1))
elif mode == 'res-banc':  # banc clé : résultats *ARTIFACT_INPUTS, triés
    r = []
    for l in bloc(sys.argv[3]):
        m = re.fullmatch(r'résultat ([A-Z_]+) : (.+)', l.strip())
        if m: r.append(m.group(1) + ' ' + canon(m.group(2)))
    print('\n'.join(sorted(r)))
elif mode == 'res-tek':   # taskrun.json : résultats *ARTIFACT_INPUTS, triés
    t = json.load(open(f, encoding='utf-8', errors='replace'))
    r = [x['name'] + ' ' + canon(x['value']) for x in t.get('status', {}).get('results', []) if x['name'].endswith('ARTIFACT_INPUTS')]
    print('\n'.join(sorted(r)))
PY
}
norme() { python3 -I "$T/norme.py" "$@"; }
# tâche du pipeline → bloc du banc, préfixes comparés
TACHES_B="prefetch-noble preparer construire"
declare -A BLOC=([prefetch-noble]=essai-u24-prefetch/prefetch [preparer]=essai-u24-preparer/tirer [construire]="script de construire-builder")
declare -A BLOC_RES=([prefetch-noble]=essai-u24-prefetch/resultat [preparer]=essai-u24-preparer/resultat)
declare -A PREFIXES=([prefetch-noble]="uid=|index |miroir : " [preparer]="archive Go tirée par digest|archive Node tirée par digest"
  [construire]="témoin |miroir revérifié|archive Go revérifiée|archive Node revérifiée|apt-get install hors ligne|mmdebstrap racine|bind-mounting|unmounting|mmdebstrap chroot|lignes « skipping|./dev du chroot|chroot sans Go amont|chroot avec Go amont|chroot avec Go et Node amont|couche racine sha256:|image.tar :")
sans_ecart() { [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) avant $1 : arrêt fermé" >&2; exit 1; }; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
precedent() { # étape… : journal suivi, égal à HEAD et terminé (la ligne de fin n'est écrite que sans écart)
  local x f
  for x in "$@"; do
    f=$RES/u24-b-$x.log
    attendu "étape $x : journal" "$(suivi_git "$f")" "suivi et égal à HEAD"
    attendu "étape $x : ligne de fin" "$(grep -c "^# fin de l'étape $x : " "$f" || true)" 1
  done
}

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  local v
  echo "## valeurs lues dans les fichiers"
  PIPE_B=$(une "pipeline 16-u24" "$J_BP" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  PD_B=$(une "prefetch-deb 16-u24" "$J_BT" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  PP_B=$(une "preparer-builder 16-u24" "$J_BT" 's/^BUNDLE POUSSÉ preparer-builder : //p')
  CB_B=$(une "construire-builder 16-u24" "$J_BT" 's/^BUNDLE POUSSÉ construire-builder : //p')
  SHA_SP=$(une "sha256 du fichier signé (u24-t2-signer-pipeline.log)" "$J_SP" 's/^U2-10 builder-sbuild : signée à .*, sha256 \([0-9a-f]\{64\}\)$/\1/p')
  # bookworm (16-d12), auto-amorçage (16) et 07d : témoin de provenance et empreintes exclues
  PIPE_D=$(une "pipeline 16-d12" "$RES/d12-t2-bundles-pipeline.log" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  PD_D=$(une "prefetch-deb 16-d12" "$RES/d12-t2-bundles-taches.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  CB_D=$(une "construire-builder 16-d12" "$RES/d12-t2-bundles-taches.log" 's/^BUNDLE POUSSÉ construire-builder : //p')
  PIPE_C3=$(une "pipeline de C3" "$AA/c3-pipelines-bundles.log" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  PD_C2=$(une "prefetch-deb de C2" "$AA/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  CB_C2=$(une "construire-builder de C2" "$AA/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ construire-builder : //p')
  PIPE07D=$REG/tekton/pipelines/builder-sbuild@$(une "pipeline 07d (C3-15 avant)" "$AA/c3-pipelines-bundles.log" 's#^OK   C3-15 (avant) tekton/pipelines/builder-sbuild:07d : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  PF_ANCIEN=$REG/tekton/tasks/prefetch-deb@$(une "ancienne prefetch-deb (PF de pipeline-go.sh)" "$PG" 's/^PF=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  CB_ANCIEN=$REG/tekton/tasks/construire-builder@$(une "ancienne construire-builder (CB de pipeline-go.sh)" "$PG" 's/^CB=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PB=$REG/tekton/tasks/preparer-builder@$(une "preparer-builder de la 07d (PB de pipeline-go.sh)" "$PG" 's/^PB=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PU=$REG/tekton/tasks/publier-image@$(une "publier-image (PU de pipeline-go.sh)" "$PG" 's/^PU=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  GO_A=$(une "archive Go (banc)" "$J_BANC" 's/^     résultat GO_ARCHIVE_ARTIFACT_INPUTS : .*"digest":"sha256:\([0-9a-f]\{64\}\)"}$/\1/p')
  NODE_A=$(une "archive Node (banc)" "$J_BANC" 's/^     résultat NODE_ARCHIVE_ARTIFACT_INPUTS : .*"digest":"sha256:\([0-9a-f]\{64\}\)"}$/\1/p')
  INREL_N=$(une "InRelease noble (banc)" "$J_BANC" 's/^     miroir revérifié : InRelease \([0-9a-f]\{64\}\) et [0-9a-f]\{64\}, .*/\1/p')
  INREL_NS=$(une "InRelease noble-security (banc)" "$J_BANC" 's/^     miroir revérifié : InRelease [0-9a-f]\{64\} et \([0-9a-f]\{64\}\), .*/\1/p')
  INREL=$(une "InRelease trixie (pipeline-go.sh)" "$PG" 's/^INRELEASE=\([0-9a-f]\{64\}\)$/\1/p')
  INREL_M=$(une "InRelease bookworm (d12-t-banc.log)" "$RES/d12-t-banc.log" 's/^     miroir du chroot revérifié : InRelease \([0-9a-f]\{64\}\) et [0-9a-f]\{64\}, .*/\1/p')
  INREL_S=$(une "InRelease bookworm-security (d12-t-banc.log)" "$RES/d12-t-banc.log" 's/^     miroir du chroot revérifié : InRelease [0-9a-f]\{64\} et \([0-9a-f]\{64\}\), .*/\1/p')
  GRAINE=$(une "graine trixie (c2-taches-pods.log)" "$AA/c2-taches-pods.log" 's/^  graine : //p')
  MANIF=$(une "manifeste du banc" "$J_BANC" 's/^manifeste construit : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  MANIF_D=$(une "manifeste de bookworm (d12-t-banc.log)" "$RES/d12-t-banc.log" 's/^manifeste construit : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  UID_D=$(une "uid de $PR_D" "$J_DB" 's/^uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p')
  SHA_PR_D=$(une "PipelineRun rendu de bookworm (d12-b-sec.log)" "$RES/d12-b-sec.log" 's/^PipelineRun rendu : sha256 \([0-9a-f]\{64\}\)$/\1/p')
  CA_SHA=$(une "lot de certificats (banc)" "$J_BANC" 's/^     uid=65532 .* ; lot de certificats sha256 \([0-9a-f]\{64\}\)$/\1/p')
  OUTILS_H=$(yq '.spec.steps[0].image' "$here/politique/taches/publier-image.signee.yaml")
  AMORCE=$(yq '.spec.steps[0].image' "$TPD")
  AMORCE_DEB=$(yq '.spec.steps[0].image' "$B/06-deb-sbuild/builder/prefetch-deb.signee.yaml")
  E8C=$(bornes 'E8 memory.peak (octets)')
  for v in PIPE_B PD_B PP_B CB_B SHA_SP PIPE_D PD_D CB_D PIPE_C3 PD_C2 CB_C2 PIPE07D PF_ANCIEN CB_ANCIEN PB PU GO_A NODE_A INREL_N INREL_NS INREL INREL_M INREL_S GRAINE MANIF MANIF_D UID_D SHA_PR_D CA_SHA OUTILS_H AMORCE AMORCE_DEB E8C; do echo "  $v=${!v}"; done
  attendu "amorce noble : dépôt et préfixe prédit" "${AMORCE:0:$((${#REG} + 37))}" "$REG/amont/library/ubuntu@sha256:b7521181"
  for v in OUTILS_H AMORCE AMORCE_DEB GRAINE; do attendu "$v épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "${!v}")" 1; done
  attendu "lot de certificats : préfixe prédit" "${CA_SHA:0:8}" "$SHA_CA_PREDIT"
  EXCLUES="$(for v in "$PIPE_D" "$PIPE_C3" "$PIPE07D" "$PD_D" "$PD_C2" "$PF_ANCIEN" "$CB_D" "$CB_C2" "$CB_ANCIEN" "$PB" "$GRAINE" "$AMORCE_DEB"; do printf '%s ' "${v#*@sha256:}"; done)$INREL $INREL_M $INREL_S"
  attendu "empreintes exclues (BU-22)" "$(wc -w <<< "$EXCLUES") $(tr ' ' '\n' <<< "$EXCLUES" | cut -c1-8 | sort | paste -sd' ')" \
    "15 0584fba3 0af5fd86 271dbb2f 433eeb03 4a50d537 4dac0609 4e91e6d9 627a3614 7378260c 77737fa4 ae07932d b4635986 c97c73d4 ee7e49ac fda4f065"
  cat_norme > "$T/norme.py"
}
rendu_pr() { # PipelineRun rendu par pr_json de pipeline-go.sh (extrait tel quel, sans purger_pr) ; BU-4
  local x
  python3 -I - "$PG" "$T/pr_json.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
  attendu "pr_json extrait de pipeline-go.sh (lignes)" "$(grep -c . "$T/pr_json.sh")" 10
  attendu "pr_json extrait : ni purger_pr ni kubectl" "$(grep -c -e purger_pr -e kubectl "$T/pr_json.sh" || true)" 0
  for x in "neuf:$PR:$PIPE_B" "un:b-16-u24-builder-1:$PIPE_B" "d12:$PR_D:$PIPE_D"; do
    ( n=${x%%:*}; r=${x#*:}; T=$T/$n; mkdir -p "$T"; . "$T/../pr_json.sh"; echo "${r#*:}" > "$T/pipeline.ref"; pr_json "${r%%:*}" )
  done
  cp "$T/neuf/pr-$PR.json" "$T/pr.json"
  attendu "BU-4 rendu de bookworm = celui de son journal (témoin de l'extraction)" "$(sha "$T/d12/pr-$PR_D.json")" "$SHA_PR_D"
  attendu "BU-4 rendu de b-16-u24-builder-1 = prédit" "$(sha "$T/un/pr-b-16-u24-builder-1.json")" "$SHA_PR_PREDIT"
  attendu "BU-4 chemins qui diffèrent entre le rendu de bookworm et celui de B" "$(python3 -I - "$T/d12/pr-$PR_D.json" "$T/pr.json" <<'PY'
import json, sys
def plat(o, p=()):
    if isinstance(o, dict):
        for k, v in o.items(): yield from plat(v, p + (k,))
    elif isinstance(o, list):
        for k, v in enumerate(o): yield from plat(v, p + (str(k),))
    else: yield '.'.join(p), o
a, b = (dict(plat(json.load(open(f)))) for f in sys.argv[1:3])
print(' '.join(sorted(k for k in a.keys() | b.keys() if a.get(k, None) != b.get(k, None))))
PY
)" "metadata.name spec.pipelineRef.params.0.value"
  attendu "BU-4 bundle et nom du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $PIPE_B"
  attendu "BU-4 Kata pour la seule tâche construire" "$(jq -c '[.spec.taskRunSpecs[] | .pipelineTaskName + "=" + (.podTemplate.runtimeClassName // "")]' "$T/pr.json")" '["construire=kata"]'
  echo "PipelineRun rendu ($PR) : sha256 $(sha "$T/pr.json")"
}
zj_ouvrir() { # Zot jetable local, fermé par zj_fermer ou nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/u24-b/zot -delete
  ! curl -q -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -q -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ)"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/u24-b/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:temoin" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:temoin"
}
nettoyer() { [ -z "$ZJPID" ] || zj_fermer > /dev/null; [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-b -delete; }

etape_sec() {
  local v x p n ps
  valeurs
  echo "## BU-1 et BU-2 : fichiers signés de l'envoi 2"
  for x in "$SIGNEE" "$TPD" "$TPP" "$TCB"; do attendu "BU-1 ${x#"$repo"/}" "$(suivi_git "$x")" "suivi et égal à HEAD"; done
  attendu "BU-1 sha256 du fichier signé = U2-10" "$(sha "$SIGNEE")" "$SHA_SP"
  tkn pipeline verify "$SIGNEE" -K "$PUB" > "$T/verif.out" 2>&1 && v=acceptée || v=refusée
  attendu "BU-1 signature vérifiée par la clé publique des tâches" "$v" acceptée
  attendu "BU-2 épingle de prefetch-noble" "$(bref "$SIGNEE" prefetch-noble)" "$PD_B"
  attendu "BU-2 épingle de preparer" "$(bref "$SIGNEE" preparer)" "$PP_B"
  attendu "BU-2 épingle de construire" "$(bref "$SIGNEE" construire)" "$CB_B"
  attendu "BU-2 épingle de publier" "$(bref "$SIGNEE" publier)" "$PU"
  attendu "BU-2 tâches de la pipeline, dans l'ordre" "$(yq '[.spec.tasks[].name] | join(" ")' "$SIGNEE")" "prefetch-noble preparer construire publier"
  for x in "$SIGNEE" "$TPD" "$TPP" "$TCB"; do
    n=0; for v in $EXCLUES; do n=$((n + $(grep -c "$v" "$x" || true))); done
    attendu "BU-2 ${x##*/} : occurrences des 15 empreintes exclues" "$n" 0
  done
  for x in "$TPD" "$TCB"; do attendu "BU-2 ${x##*/} : image de chaque étape = amorce noble" "$(yq '[.spec.steps[].image] | unique | join(" ")' "$x")" "$AMORCE"; done
  echo "## BU-3 : témoins dans un Zot jetable"
  zj_ouvrir
  attendu "BU-3 bundle du fichier signé de la pipeline" "$(zj_digest "$SIGNEE" tekton/pipelines/builder-sbuild)" "${PIPE_B#*@}"
  attendu "BU-3 bundle du fichier signé de prefetch-deb" "$(zj_digest "$TPD" tekton/tasks/prefetch-deb)" "${PD_B#*@}"
  attendu "BU-3 bundle du fichier signé de preparer-builder" "$(zj_digest "$TPP" tekton/tasks/preparer-builder)" "${PP_B#*@}"
  attendu "BU-3 bundle du fichier signé de construire-builder" "$(zj_digest "$TCB" tekton/tasks/construire-builder)" "${CB_B#*@}"
  zj_fermer
  echo "## BU-4 : PipelineRun rendu"
  rendu_pr
  echo "## attendus du banc (u24-t-banc.log), lus avant tout appel au cluster"
  for x in $TACHES_B; do
    IFS='|' read -r -a ps <<< "${PREFIXES[$x]}"
    for p in "${ps[@]}"; do
      n=$(norme banc "$J_BANC" "${BLOC[$x]}" "$p" | grep -c . || true)
      attendu "banc, $x : lignes « $p » lues ($n)" "$([ "$n" -ge 1 ] && echo oui || echo non)" oui
    done
  done
  for x in prefetch-noble preparer; do
    echo "  résultats du banc, $x :"; norme res-banc "$J_BANC" "${BLOC_RES[$x]}" | cut -c1-240 | sed 's/^/    /'
    attendu "banc, $x : deux résultats" "$(norme res-banc "$J_BANC" "${BLOC_RES[$x]}" | grep -c . || true)" 2
  done
  attendu "banc : relevés du tmpfs" "$(norme tmpfs "$J_BANC" "${BLOC[construire]}" | cut -d'|' -f2 | paste -sd' ')" "215 583 1079 1254 1710"
  attendu "banc : lignes au motif ^ *W:" "$(norme bloc "$J_BANC" "${BLOC[construire]}" | grep -c -E '^ *W:' || true)" 0
  echo "## témoins de la comparaison : bloc du banc relu comme un journal de Tekton, puis altéré"
  for x in $TACHES_B; do
    norme bloc "$J_BANC" "${BLOC[$x]}" | sed 's/ en [0-9]* s/ en 7 s/' > "$T/log-temoin"
    IFS='|' read -r -a ps <<< "${PREFIXES[$x]}"
    n=0; for p in "${ps[@]}"; do v=$(lignes "${BLOC[$x]}" "$p" "$T/log-temoin"); [ "${v%% *}" = égales ] || n=$((n + 1)); done
    attendu "témoin $x : préfixes non égaux (durées changées)" "$n" 0
    sed -E 's/sha256[: ]./&x/' "$T/log-temoin" > "$T/log-temoin-altere"
    n=0; for p in "${ps[@]}"; do [ "$(lignes "${BLOC[$x]}" "$p" "$T/log-temoin-altere")" != différentes ] || n=$((n + 1)); done
    attendu "témoin $x : empreintes altérées vues" "$([ "$n" -ge 1 ] && echo oui || echo non)" oui
  done
  attendu "témoin : préfixe absent du banc" "$(lignes "${BLOC[construire]}" 'préfixe absent' "$T/log-temoin")" "attendu vide"
  for x in prefetch-noble preparer; do
    norme res-fabrique "$J_BANC" "${BLOC_RES[$x]}" object > "$T/tr-fabrique.json"
    attendu "témoin : résultats d'un TaskRun fabriqué ($x) face au banc" "$(resultats "${BLOC_RES[$x]}" "$T/tr-fabrique.json")" égaux
    jq -c '.status.results[0].value.digest = "sha256:0"' "$T/tr-fabrique.json" > "$T/tr-altere.json"
    attendu "témoin : résultats altérés ($x) face au banc" "$(resultats "${BLOC_RES[$x]}" "$T/tr-altere.json")" différents
  done
  attendu "banc : manifeste écrit dans la ligne des couches = manifeste construit" \
    "$(norme banc "$J_BANC" "${BLOC[construire]}" 'couche racine sha256:' | sed -n 's/.*; manifeste \(sha256:[0-9a-f]\{64\}\)$/\1/p')" "$MANIF"
  echo "relevé de l'hôte : $(mem_dispo) Mo de mémoire disponible, $(home_libre) Mo libres sur /home"
  echo "sec : conforme ; aucun appel au cluster, au vrai Zot ni à virsh"
}

# --- VM (accord) ---
v() { virsh -c qemu:///system "$@" < /dev/null; }
vm_active() { v list --name | grep -xF "$1" > /dev/null; }
net_actif() { v net-list --name | grep -xF "$NET" > /dev/null; }
mem_dispo() { awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo; }
home_libre() { stat -f -c '%a %S' /home | awk '{print int($1 * $2 / 1048576)}'; }
etat_vm() { # les trois VM du cluster et le réseau seulement ; aucune autre VM n'est nommée
  local x
  for x in $VMS; do printf '%s %s ; ' "$x" "$(vm_active "$x" && echo allumée || echo éteinte)"; done
  echo "réseau $NET $(net_actif && echo actif || echo inactif) ; mémoire disponible $(mem_dispo) Mo ; /home $(home_libre) Mo libres"
}
mem_vm() { # Mo que les VM en marche peuvent encore prendre : somme des (alloué - RSS) des qemu (u24-t-banc.sh)
  local p a u t=0
  for p in $(pgrep -f '^/usr/bin/qemu-system'); do
    a=$(tr '\0' ' ' < "/proc/$p/cmdline" | sed -nE 's/.* -m size=([0-9]+)k .*/\1/p'); u=$(awk '/^VmRSS:/ {print $2}' "/proc/$p/status")
    [ -n "$a" ] && [ -n "$u" ] || { echo illisible; return; }
    [ "$a" -gt "$u" ] && t=$((t + (a - u) / 1024))
  done
  echo "$t"
}
seuils() { # Mo des VM à démarrer : mémoire et disque de l'hôte ; arrêt fermé, retentable, seuil jamais abaissé
  local g s m d
  g=$(mem_vm); case $g in ''|*[!0-9]*) echo "KO   mémoire des VM en marche illisible" >&2; exit 1 ;; esac
  s=$(($1 + g + MEM_AUTRES + MEM_MIN)); m=$(mem_dispo); d=$(home_libre)
  echo "mémoire : $m Mo disponibles ; seuil $s = VM à démarrer $1 + croissance possible des VM en marche $g + autres charges $MEM_AUTRES + marge $MEM_MIN ; /home : $d Mo libres (seuil $DISQUE_SEUIL)"
  [ "$m" -ge "$s" ] || { echo "KO   mémoire disponible sous le seuil : rien n'est touché" >&2; exit 1; }
  [ "$d" -ge "$DISQUE_SEUIL" ] || { echo "KO   place libre sous le seuil : rien n'est touché" >&2; exit 1; }
  echo "OK   seuils de l'hôte"
}
pod_pret() { # espace préfixe depuis(époque) : « oui » si un pod du préfixe est prêt et a démarré après cette heure
  kc --request-timeout=10s get pods -n "$1" -o json 2> /dev/null | jq -r --arg p "$2" --argjson d "$3" '
    [.items[] | select(.metadata.name | startswith($p)) | select(.metadata.deletionTimestamp == null)
      | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))
      | select(all(.status.containerStatuses[]; (.state.running.startedAt // "1970-01-01T00:00:00Z" | fromdateiso8601) >= $d))] | if length > 0 then "oui" else "non" end' 2> /dev/null || echo non
}
manque() { # depuis(époque) : ce qui ne répond pas encore ; vide si tout répond. Bail de nœud d'il y a 60 s au plus, et d'après l'allumage.
  local d=$1 n r x
  [ "$(kc --request-timeout=10s get --raw=/readyz 2> /dev/null || true)" = ok ] || { echo "API"; return; }
  for n in $VMS; do
    r=$(kc --request-timeout=10s get lease -n kube-node-lease "$n" -o jsonpath='{.spec.renewTime}' 2> /dev/null || true)
    [ -n "$r" ] && r=$(date -d "$r" +%s) && [ "$r" -ge "$d" ] && [ "$r" -ge $(($(date +%s) - 60)) ] || { printf 'bail-%s ' "$n"; continue; }
    [ "$(kc --request-timeout=10s get node "$n" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2> /dev/null || true)" = True ] || printf 'nœud-%s ' "$n"
  done
  [ "$(pod_pret tekton-pipelines tekton-pipelines-webhook "$d")" = oui ] || printf 'webhook-tekton '
  [ "$(pod_pret kyverno kyverno-admission-controller "$d")" = oui ] || printf 'webhook-kyverno '
  x=$(present tekton/pipelines/builder-sbuild:16-u24 2> /dev/null || true); [ "$x" = "${PIPE_B#*@}" ] || printf 'zot '
  x=$(ratio); case $x in illisible|0) printf 'disque ' ;; esac
  x=$(nombre loki 'sum(count_over_time({noeud="sc-stockage", source="audit-zot"}[5m]))'); [ "$x" != illisible ] || printf 'loki '
}
etape_vm_demarrer() {
  local x d t0 m="" ok2=0 a="" s=0
  accord; precedent sec
  [ ! -e "$TV/vm-demarrees" ] || { echo "KO   16/u24-b-vm/vm-demarrees existe déjà (une reprise est une nouvelle question)" >&2; exit 1; }
  valeurs
  echo "avant : $(etat_vm)"
  for x in $VMS; do
    attendu "VM $x définie" "$(v list --all --name | grep -cxF "$x" || true)" 1
    m=$(v dominfo "$x" | awk '/^Max memory:/ {print int($3 / 1024)}'); echo "  $x : $m Mo définis"
    vm_active "$x" || { a="$a $x"; s=$((s + m)); }
  done
  seuils "$s"
  mkdir -p "$TV"; : > "$TV/vm-demarrees"
  d=$(date -u +%s); t0=$SECONDS
  net_actif || { v net-start "$NET" > /dev/null; echo "réseau $NET démarré à $(date -u +%FT%TZ)"; }
  for x in $VMS; do
    if [[ " $a " == *" $x "* ]]; then echo "$x" >> "$TV/vm-demarrees"; v start "$x" > /dev/null; echo "$x : démarrée à $(date -u +%FT%TZ)"
    else echo "$x : déjà allumée, laissée telle quelle (ne sera pas arrêtée)"; fi
  done
  [ "$(grep -c . "$TV/vm-demarrees" || true)" = 3 ] || d=0   # VM trouvée allumée : l'heure de démarrage de ses pods ne se juge pas
  while [ $((SECONDS - t0)) -lt 600 ]; do   # deux lectures complètes de suite, à 15 s d'intervalle
    m=$(manque "$d")
    if [ -z "$m" ]; then ok2=$((ok2 + 1)); [ "$ok2" -lt 2 ] || break; else ok2=0; fi
    echo "  $((SECONDS - t0)) s : ${m:-tout répond}"
    sleep 15
  done
  [ "$ok2" -ge 2 ] || { echo "KO   après $((SECONDS - t0)) s, ne répond pas : $m ; rien n'est lancé (étape vm-arreter à jouer)" >&2; exit 1; }
  echo "OK   BU-6 API, trois nœuds, webhooks de Tekton et de Kyverno, Zot, disque et Loki répondent : $((SECONDS - t0)) s"
  echo "après : $(etat_vm)"
}
etape_vm_arreter() {
  local x t0 l
  accord
  [ -e "$TV/vm-demarrees" ] || { echo "KO   16/u24-b-vm/vm-demarrees absent : aucune VM démarrée par ce script" >&2; exit 1; }
  l=$(paste -sd' ' "$TV/vm-demarrees")
  echo "avant : $(etat_vm)"
  echo "VM démarrées par vm-demarrer, seules arrêtées : ${l:-aucune}"
  t0=$SECONDS
  for x in $l; do if vm_active "$x"; then v shutdown "$x" > /dev/null; echo "$x : arrêt demandé à $(date -u +%FT%TZ)"; else echo "$x : déjà éteinte"; fi; done
  for x in $l; do
    while vm_active "$x" && [ $((SECONDS - t0)) -lt 600 ]; do sleep 3; done
    mesure "$x" "$(vm_active "$x" && echo "encore allumée après $((SECONDS - t0)) s (rien de forcé)" || echo éteinte)" éteinte
  done
  echo "après : $(etat_vm) ; $((SECONDS - t0)) s"
  sans_ecart "la fin"
}

# --- reprise (accord) ---
prets() { # espace sélecteur : « prêts/total nés-le-plus-tôt » des pods non terminés du sélecteur
  kc get pods -n "$1" -l "$2" -o json | jq -r '[.items[] | select(.metadata.deletionTimestamp == null)] | "\([.[] | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))] | length)/\(length) \(([.[].metadata.creationTimestamp] | min) // "-")"'
}
PROJ='{selecteur: .spec.endpointSelector.matchLabels, sorties: [.spec.egress[]? | {vers: (.toCIDRSet // .toCIDR // .toFQDNs // .toEndpoints // .toEntities), ports: [.toPorts[]?.ports[]? | "\(.port)/\(.protocol)"]}]}'   # u24-t-banc.sh
SEL_TSA=app=timestamp-authority
SEL_CHAINS=app.kubernetes.io/part-of=tekton-chains,app.kubernetes.io/component=controller
recreer() { # espace sélecteur déploiement
  kc delete pod -n "$1" -l "$2" --wait=true > /dev/null
  kc rollout status -n "$1" "deployment/$3" --timeout=180s | tail -1
}
etape_reprise() {
  local o ob tsa ch d t x n
  accord; precedent sec vm-demarrer
  valeurs
  export RESULTATS=$RES/u24-b-reprise
  [ ! -e "$RESULTATS" ] || { echo "KO   $RESULTATS existe déjà : rien n'est écrasé" >&2; exit 1; }
  mkdir -p "$RESULTATS"
  echo "## BU-7 : OpenBao, TSA, Chains"
  o=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")')
  tsa=$(prets tsa "$SEL_TSA"); ch=$(prets tekton-chains "$SEL_CHAINS")
  echo "avant : openbao-0 Ready=$o (sonde : bao status, prêt = descellé) ; TSA $tsa ; Chains $ch"
  d=$(date -u +%FT%TZ)
  mise run confiance:openbao -- deverrouiller controle
  if [ "$o" != True ] || [ "${tsa%% *}" != 1/1 ] || [ "${ch%% *}" != 1/1 ]; then
    recreer tsa "$SEL_TSA" timestamp-authority
    recreer tekton-chains "$SEL_CHAINS" tekton-chains-controller
    tsa=$(prets tsa "$SEL_TSA"); ch=$(prets tekton-chains "$SEL_CHAINS")
    attendu "BU-7 pods de la TSA et de Chains nés après le descellement ($d)" "$([[ ! ${tsa#* } < $d && ! ${ch#* } < $d ]] && echo oui || echo non)" oui
  else echo "OpenBao trouvé descellé, TSA et Chains prêtes : pods laissés"; fi
  ob=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")')
  for _ in $(seq 15); do [ "$ob" = True ] && break; sleep 2; ob=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")'); done
  attendu "BU-7 openbao-0 prêt" "$ob" True
  attendu "BU-7 TSA et Chains prêtes" "${tsa%% *} ${ch%% *}" "1/1 1/1"
  mise run confiance:tsa -- temoin
  attendu "BU-7 témoin de la TSA : lignes OK du journal, sans KO" "$(grep -c '^OK ' "$RESULTATS/tsa-temoin.log" || true) $(grep -c '^KO' "$RESULTATS/tsa-temoin.log" || true)" "4 0"
  attendu "BU-7 empreinte de la clé chains relue" "$(grep -c 'clé publique identique (empreinte 815d0fbe' "$RESULTATS/openbao-controle.log" || true)" 1
  echo "## BU-8 : un passage du CronJob horodatage après la reprise"
  t=$(date -u +%FT%TZ); passage_ok horodatage horodatage "$t"
  echo "## BU-9 : étiquettes, ConfigMap et politique de noble"
  attendu "BU-9 tekton/pipelines/builder-sbuild:16-u24" "$(present tekton/pipelines/builder-sbuild:16-u24)" "${PIPE_B#*@}"
  attendu "BU-9 tekton/tasks/prefetch-deb:16-u24" "$(present tekton/tasks/prefetch-deb:16-u24)" "${PD_B#*@}"
  attendu "BU-9 tekton/tasks/preparer-builder:16-u24" "$(present tekton/tasks/preparer-builder:16-u24)" "${PP_B#*@}"
  attendu "BU-9 tekton/tasks/construire-builder:16-u24" "$(present tekton/tasks/construire-builder:16-u24)" "${CB_B#*@}"
  attendu "BU-9 publier-image servie par digest" "$(present "${PU#"$REG"/}")" "${PU#*@}"
  attendu "BU-9 ConfigMap ca-snapshot-ubuntu" "$(kc get configmap -n "$NS" ca-snapshot-ubuntu -o json | jq -j '.data["ca-certificates.crt"]' | sha256sum | cut -c1-64)" "$CA_SHA"
  kc get ciliumnetworkpolicy -n "$NS" prefetch-deb-noble-sortie -o json > "$T/pol-lue.json"; yq -o=json '.' "$POLITIQUE" > "$T/pol-depot.json"
  echo "relevé (non compté) : différences entre les spec entières"; diff <(jq -S .spec "$T/pol-depot.json") <(jq -S .spec "$T/pol-lue.json") | sed 's/^/     /' || true
  attendu "BU-9 politique prefetch-deb-noble-sortie (sélecteur, CIDR, ports) = dépôt" "$(jq -Sc "$PROJ" "$T/pol-lue.json")" "$(jq -Sc "$PROJ" "$T/pol-depot.json")"
  echo "## BU-10 bis : label de la politique 443, lu sur un pod de PipelineRun gardé"
  x=$(kc get pod -n "$NS" "$PR_D-prefetch-chroot-pod" --ignore-not-found -o json)
  if [ -z "$x" ]; then echo "relevé : pod $PR_D-prefetch-chroot-pod disparu ; label à lire sur le pod neuf"
  else attendu "BU-10 bis labels task et pipelineTask du pod" "$(jq -r '.metadata.labels | "\(.["tekton.dev/task"] // "-") \(.["tekton.dev/pipelineTask"] // "-")"' <<< "$x")" "prefetch-deb prefetch-chroot"; fi
  echo "## Kata et collecte des journaux de sc-build (lecture seule)"
  attendu "RuntimeClass kata : gestionnaire" "$(kc get runtimeclass kata -o jsonpath='{.handler}')" kata
  for _ in $(seq 12); do n=$(nombre loki 'sum(count_over_time({noeud="sc-build"}[5m]))'); [ "$n" != illisible ] && [ "$n" -gt 0 ] && break; sleep 10; done
  attendu "Loki reçoit les journaux de sc-build ($n lignes en 5 min)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  echo "## BU-10 (mesuré sans arrêt) : audit de Zot du 25/12, 12:30Z à 12:45Z, encore dans Loki"
  for x in tekton/tasks/prefetch-deb tekton/tasks/preparer-builder tekton/tasks/construire-builder tekton/pipelines/builder-sbuild; do
    n=$(nombre loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$x\" [900s]))" "$(date -u -d 2026-12-25T12:45:00Z +%s)")
    echo "BU-10 lignes qui citent $x : $n"
    case $n in illisible|0) echo "     relevé : BU-10 NON TENUE pour $x (sans arrêt)" ;; esac
  done
  echo "## charges non prêtes (relevé, non compté)"
  for x in deploy sts ds; do
    kc get "$x" -A -o json | jq -r --arg k "$x" '.items[] | {ns: .metadata.namespace, n: .metadata.name, v: (.spec.replicas // .status.desiredNumberScheduled // 0), p: (.status.readyReplicas // .status.numberReady // 0)} | select(.p < .v) | "  \($k) \(.ns)/\(.n) : \(.p)/\(.v)"'
  done
  sans_ecart "la fin"
}

# --- lectures (Zot anonyme, cosign, Grafana), reprises de d12-b.sh ---
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
present() { # dépôt:étiquette ou dépôt@digest : digest si servi (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  if d=$(anon crane digest "$REG_HOTE/$1" 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
couches() { # dépôt digest étiquette(att|sig) : couches du manifeste sha256-<h>.<étiquette>, 0 si absent
  local m
  if m=$(anon crane manifest "$REG_HOTE/$1:sha256-${2#sha256:}.$3" 2> "$T/crane.err"); then jq '.layers | length' <<< "$m"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo 0
  else echo "KO   $1 .$3 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
enveloppes() { # clé dépôt digest fichier : énoncés vérifiés (un JSON par ligne) ; nombre en sortie, « refusée » sinon
  if anon cosign verify-attestation --key "$1" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG_HOTE/$2@$3" > "$T/att.json" 2> "$T/cosign.err"; then
    jq -c '.payload | @base64d | fromjson' "$T/att.json" > "$4"; grep -c . "$4"
  else : > "$4"; echo refusée; fi
}
referrers() { # digest : bundles d'horodatage (referrers, anonyme) ; 404 lu comme 0 (aucun referrer servi), « illisible » sinon
  local c
  c=$(curl -q -sS --noproxy '*' --max-time 30 --cacert "$CA" -o "$T/ref.json" -w '%{http_code}' "https://$REG_HOTE/v2/horodatage/bundles/referrers/$1" 2> /dev/null || true)
  case $c in
    200) jq -e '.manifests | if type == "array" then length else error("sans tableau") end' "$T/ref.json" 2> /dev/null || echo illisible ;;
    404) echo 0 ;;
    *) echo illisible ;;
  esac
}
catalogue() { # fichier : dépôts triés, lecture anonyme ; arrêt si illisible ou vide
  curl -q -sS --noproxy '*' --cacert "$CA" --max-time 30 "https://$REG_HOTE/v2/_catalog?n=10000" > "$T/catalogue.json" 2> /dev/null || { echo "KO   catalogue illisible" >&2; exit 1; }
  jq -r '.repositories[]' "$T/catalogue.json" | sort > "$1"
  [ -s "$1" ] || { echo "KO   catalogue vide" >&2; exit 1; }
}
graf() { # source expression [instant] : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "${3:-$(date -u +%s)}000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $s == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -q -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression [instant] : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2" "${3:-}")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
audit() { nombre loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT_N\" [$(( $(date -u +%s) - DEBUT_FENETRE ))s]))"; }
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
controle_prov() { # mode libellé fichier sujet « tâches triées » « bundles prefetch-deb triés » construire-builder « dépendances » image-d-étape nom-de-l-image « absents »
  local m=$1 l=$2 f=$3 v
  "$m" "$l sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$f")" "$4"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | select((.name // "") | startswith("pipelineTask")) | (.content // empty) | @base64d | fromjson
    | "\(.metadata.labels["tekton.dev/task"] // ([.spec.taskRef.params[]? | select(.name == "name") | .value] | join(",")))|\([.spec.taskRef.params[]? | select(.name == "bundle") | .value] | join(","))|\([.status.results[]? | select(.name == "IMAGE_URL" or .name == "IMAGE_DIGEST") | .name + "=" + .value] | sort | join(","))"' "$f" 2> /dev/null | sort > "$T/taches"
  sed 's/^/     tâche : /' "$T/taches" | cut -c1-260
  "$m" "$l tâches de la provenance" "$(cut -d'|' -f1 "$T/taches" | paste -sd' ')" "$5"
  "$m" "$l publier-image : IMAGE_DIGEST et IMAGE_URL" "$(grep '^publier-image|' "$T/taches" | cut -d'|' -f3)" "IMAGE_DIGEST=${4#*@},IMAGE_URL=${4%@*}"
  "$m" "$l prefetch-deb : bundle(s)" "$(grep '^prefetch-deb|' "$T/taches" | cut -d'|' -f2 | sort | paste -sd' ')" "$6"
  "$m" "$l construire-builder : bundle" "$(grep '^construire-builder|' "$T/taches" | cut -d'|' -f2)" "$7"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | "  \(.name // "-") \(.uri // "-") \(.digest // {} | to_entries | map(.key + ":" + .value) | join(","))"' "$f" | cut -c1-200
  for v in $8; do
    "$m" "$l dépendance résolue ${v:0:8}" "$(jq --arg d "$v" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d)] | length > 0' "$f")" true
  done
  v=$(jq -r --arg d "${9#*@sha256:}" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d) | .uri] | unique | join(" ")' "$f")
  echo "     nom(s) sous lesquels l'image d'étape (digest ${9#*@sha256:}) est citée : $v"
  "$m" "$l nom(s) de l'image d'étape" "$v" "${10}"
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null; } > "$T/texte"
  for v in ${11}; do
    "$m" "$l occurrences de ${v:0:8} (énoncé et contenus décodés)" "$(grep -o "$v" "$T/texte" | grep -c . || true)" 0
  done
}
debut_fin() { kc get taskrun -n "$NS" "$PR-$1" -o json | jq -r '[.status.startTime, .status.completionTime] | join(" ")'; }
lignes() { # clé-du-banc préfixe journal : « égales (n) », « différentes » (diff dans $T/diff.txt) ou « attendu vide »
  norme banc "$J_BANC" "$1" "$2" > "$T/attendu.txt"
  norme tek "$3" "$2" > "$T/lu.txt"
  diff "$T/attendu.txt" "$T/lu.txt" > "$T/diff.txt" || true
  if [ ! -s "$T/attendu.txt" ]; then echo "attendu vide"
  elif cmp -s "$T/attendu.txt" "$T/lu.txt"; then echo "égales ($(grep -c . "$T/lu.txt"))"
  else echo différentes; fi
}
compare_banc() { # tâche : lignes du journal de Tekton comparées à celles du banc, préfixe par préfixe
  local x=$1 p ps v
  IFS='|' read -r -a ps <<< "${PREFIXES[$x]}"
  for p in "${ps[@]}"; do
    v=$(lignes "${BLOC[$x]}" "$p" "$T/log-$x")
    if [ "${v%% *}" = égales ]; then echo "OK   $x : lignes « $p » $v au banc"
    else echo "ÉCART $x : lignes « $p » : $v"; cut -c1-220 "$T/diff.txt" | sed 's/^/     /'; ECARTS=$((ECARTS + 1)); fi
  done
}
resultats() { # banc-clé taskrun.json : « égaux », « différents » ou « attendu vide »
  norme res-banc "$J_BANC" "$1" > "$T/res-attendu.txt"; norme res-tek "$2" > "$T/res-lu.txt"
  diff "$T/res-attendu.txt" "$T/res-lu.txt" > "$T/diff.txt" || true
  if [ ! -s "$T/res-attendu.txt" ]; then echo "attendu vide"; elif cmp -s "$T/res-attendu.txt" "$T/res-lu.txt"; then echo égaux; else echo différents; fi
}

# --- build (accord) ---
jeunesse() { # secondes depuis le dernier démarrage de ce dont dépend le DNS du pod : nœud sc-build Ready, son agent Cilium, CoreDNS ; « non prêt » sinon
  local n p
  n=$(kc get node sc-build -o json | jq -r '[.status.conditions[] | select(.type == "Ready" and .status == "True") | .lastTransitionTime] | join("")')
  p=$(kc get pods -n kube-system -o json | jq -r '
    ([.items[] | select(.metadata.labels["k8s-app"] == "kube-dns" and .metadata.deletionTimestamp == null)]) as $c
    | ([.items[] | select(.metadata.labels["k8s-app"] == "cilium" and .spec.nodeName == "sc-build" and .metadata.deletionTimestamp == null)]) as $a
    | if ($c | length) >= 1 and ($a | length) == 1 and all($c[], $a[]; any(.status.conditions[]?; .type == "Ready" and .status == "True"))
      then [($c[], $a[]) | .status.containerStatuses[].state.running.startedAt // "9999-01-01T00:00:00Z"] | max else "" end')
  [ -n "$n" ] && [ -n "$p" ] || { echo "non prêt"; return; }
  [[ $n > $p ]] && p=$n
  echo $(( $(date -u +%s) - $(date -u -d "$p" +%s) ))
}
fin_pr() { # attend la fin (3600 s au plus) ; « statut|raison » ; mémoire disponible de l'hôte, minimum relevé dans $T/mem-min
  local st="" m min=999999
  for _ in $(seq 1800); do
    m=$(mem_dispo); [ "$m" -ge "$min" ] || { min=$m; echo "$m" > "$T/mem-min"; }
    st=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.status)|\(.reason)"'
}
etape_build() {
  local a hn0 hn1 au0 au1 ra0 ra1 r uid d dc t p pt img x v fin_s c tm lib mo pa pb pd pe j
  # disque : minuteur disque-metriques 1 min (19b/systemd) et collecte Prometheus 30 s ; l'attente de 180 s couvre ce délai
  accord; precedent sec vm-demarrer reprise
  x=$(kc get pipelinerun -n "$NS" b-16-u24-builder-1 b-16-u24-builder-2 --ignore-not-found -o name)   # lecture en échec : arrêt (set -e)
  echo "PipelineRuns de B déjà créés : ${x:-aucun}"
  if [ -n "$x" ]; then
    attendu "relance : b-16-u24-builder-1 seul créé jusqu'ici" "$x" pipelinerun.tekton.dev/b-16-u24-builder-1
    [ -n "${RELANCE:-}" ] || { echo "KO   relance sans raison (RELANCE='…')" >&2; exit 1; }
    PR='b-16-u24-builder-2'; echo "relance (une seule comprise dans l'accord), raison : $RELANCE"
  fi
  valeurs
  rendu_pr
  DEBUT_FENETRE=$(( $(date -u +%s) - 300 ))
  echo "## avant (lectures)"
  if [ "$PR" = b-16-u24-builder-2 ]; then
    attendu "relance : premier essai terminé en échec" "$(kc get pipelinerun -n "$NS" b-16-u24-builder-1 -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')" False
    attendu "relance : prefetch-noble seul en échec" "$(kc get taskrun -n "$NS" -l tekton.dev/pipelineRun=b-16-u24-builder-1 -o json | jq -r '[.items[] | select(.status.conditions[0].status == "False" and .status.conditions[0].reason != "TaskRunCancelled") | .metadata.labels["tekton.dev/pipelineTask"]] | sort | join(" ")')" prefetch-noble
    attendu "relance : labels du pod du premier essai" "$(kc get pod -n "$NS" b-16-u24-builder-1-prefetch-noble-pod -o json | jq -r '.metadata.labels | "\(.["tekton.dev/task"] // "-") \(.["tekton.dev/pipelineTask"] // "-")"')" "prefetch-deb prefetch-noble"
  fi
  attendu "BU-11 $PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  catalogue "$T/cat-avant"; echo "dépôts au catalogue : $(grep -c . "$T/cat-avant") (relevé)"
  attendu "BU-11 $DEPOT_N absent du catalogue" "$(grep -c -x -F "$DEPOT_N" "$T/cat-avant" || true)" 0
  attendu "BU-11 tekton/pipelines/builder-sbuild:16-u24" "$(present tekton/pipelines/builder-sbuild:16-u24)" "${PIPE_B#*@}"
  attendu "BU-11 amorce noble servie par digest (anonyme)" "$(present "${AMORCE#"$REG"/}")" "${AMORCE#*@}"
  attendu "BU-12 témoin : $DEPOT_D servi (anonyme)" "$(present "$DEPOT_D@$MANIF_D")" "$MANIF_D"
  a=$(couches "$DEPOT_D" "$MANIF_D" att)
  attendu "BU-12 témoin : enveloppes vérifiées par la clé de Chains = couches .att" "$(enveloppes "$CLE_CHAINS" "$DEPOT_D" "$MANIF_D" "$T/d12-avant.json")" "$a"
  hn0=$(referrers "$MANIF"); au0=$(audit); ra0=$(ratio)
  echo "avant : referrers de $MANIF : $hn0 ; audit de Zot ($DEPOT_N, fenêtre depuis $(date -u -d @"$DEBUT_FENETRE" +%TZ)) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hn0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  attendu "disque_utilise_ratio lu, positif et sous 0,80" "$(python3 -I -c 'import sys; print("oui" if 0 < float(sys.argv[1]) < 0.80 else "non")' "$ra0")" oui
  echo "## BU-12 témoin : contrôles de BU-21 et BU-22 joués sur la provenance de $PR_D, avec ses valeurs (arrêt fermé)"
  jq -c --arg u "$UID_D" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/d12-avant.json" > "$T/temoin.json"
  attendu "BU-12 provenances de $PR_D (invocationId $UID_D)" "$(grep -c . "$T/temoin.json" || true)" 1
  controle_prov attendu "BU-12" "$T/temoin.json" "$REG/$DEPOT_D@$MANIF_D" "construire-builder prefetch-deb prefetch-deb preparer-builder publier-image" \
    "$(printf '%s\n' "$PD_C2" "$PD_D" | sort | paste -sd' ')" "$CB_D" \
    "${PIPE_D#*@sha256:} ${PD_C2#*@sha256:} ${PD_D#*@sha256:} ${CB_D#*@sha256:} ${PB#*@sha256:} ${PU#*@sha256:} $GO_A ${OUTILS_H#*@sha256:} $INREL $INREL_M $INREL_S ${GRAINE#*@sha256:}" \
    "$GRAINE" "oci://$REG/$DEPOT_G" "${PIPE_B#*@sha256:} ${PD_B#*@sha256:} ${PP_B#*@sha256:} ${CB_B#*@sha256:} ${AMORCE#*@sha256:} $NODE_A $INREL_N $INREL_NS"
  echo "## BU-12 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "BU-12 dry-run serveur" "$r" admis
  echo "## garde du DNS et seuils de l'hôte, juste avant le lancement"
  for _ in $(seq 60); do j=$(jeunesse); [ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && break; sleep 10; done
  attendu "sc-build, son agent Cilium et CoreDNS prêts depuis 300 s au moins ($j s)" "$([ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && echo oui || echo non)" oui
  seuils 0
  sans_ecart "le PipelineRun"
  echo "## PipelineRun"
  kc create -f "$T/pr.json" > /dev/null
  set +e   # après le create, plus rien n'arrête le script : tout est en mesure
  echo "$PR créé à $(date -u +%TZ) ($PIPE_B)"
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}')
  echo "uid du PipelineRun : $uid"
  r=$(fin_pr)
  fin_s=$(date -u +%s)
  echo "fin à $(date -u +%TZ) : $r ; mémoire disponible de l'hôte, minimum : $(cat "$T/mem-min") Mo"
  mesure "BU-13 $PR réussi" "$r" "True|Succeeded"
  [ "$r" = "True|Succeeded" ] || echo "     message du PipelineRun : $(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.conditions[]? | select(.type == "Succeeded") | .message // "-"] | join(" ")' | tr '\n' ' ' | cut -c1-300)"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "BU-13 durée sous 900 s ($d s)" "$([ "$d" -lt 900 ] 2> /dev/null && echo oui || echo non)" oui
  mesure "BU-14 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 4
  : > "$T/pods"
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    kc get taskrun -n "$NS" "$t" -o json > "$T/tr-$t.json"
    pt=$(jq -r '.metadata.labels["tekton.dev/pipelineTask"] // "-"' "$T/tr-$t.json")
    cp "$T/tr-$t.json" "$T/tr-$pt.json"
    p=$(jq -r '.status.podName // ""' "$T/tr-$t.json")
    mesure "BU-14 TaskRun $pt : raison" "$(jq -r '.status.conditions[0].reason // "-"' "$T/tr-$t.json")" Succeeded
    [ "$(jq -r '.status.conditions[0].reason // "-"' "$T/tr-$t.json")" = Succeeded ] || echo "     message du TaskRun $pt : $(jq -r '.status.conditions[0].message // "-"' "$T/tr-$t.json" | tr '\n' ' ' | cut -c1-300)"
    [ -n "$p" ] || { echo "     TaskRun $t sans pod"; continue; }
    kc get pod -n "$NS" "$p" -o json > "$T/pod.json"
    img=$(jq -r '[.spec.containers[] | select(.name | startswith("step-")) | .image] | unique | join(" ")' "$T/pod.json")
    echo "### TaskRun $t ($(jq -r '"\(.status.startTime) → \(.status.completionTime)"' "$T/tr-$t.json")), pod $p sur $(jq -r '.spec.nodeName' "$T/pod.json"), runtimeClassName « $(jq -r '.spec.runtimeClassName // ""' "$T/pod.json") »"
    echo "     image : $img"
    v=$(jq -r '[.status.containerStatuses[]? | select(.name | startswith("step-")) | .imageID] | unique | join(" ")' "$T/pod.json")
    echo "     imageID (rapporté par le nœud) : $v"
    kc logs -n "$NS" "$p" --all-containers 2>&1 | grep -viE 'jeton|token' > "$T/log-$pt" || true
    grep -vE '^\s*$' "$T/log-$pt" | tail -n 30 | cut -c1-240 | sed 's/^/     /'
    case $pt in construire) x=kata ;; *) x="" ;; esac
    mesure "BU-14 $pt : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod.json")" "sc-build|$x"
    echo "$p" >> "$T/pods"
    case $pt in
      prefetch-noble|construire)
        mesure "BU-15 $pt : image de l'étape = amorce" "$img" "$AMORCE"
        mesure "BU-15 $pt : imageID" "$v" "$AMORCE" ;;
    esac
    [ "$pt" != prefetch-noble ] || mesure "BU-14 prefetch-noble : labels task et pipelineTask du pod" "$(jq -r '.metadata.labels | "\(.["tekton.dev/task"] // "-") \(.["tekton.dev/pipelineTask"] // "-")"' "$T/pod.json")" "prefetch-deb prefetch-noble"
  done
  mesure "BU-14 pods de tâches lus" "$(grep -c . "$T/pods" || true)" 4
  pa=$(debut_fin prefetch-noble); pb=$(debut_fin preparer); pd=$(debut_fin construire); pe=$(debut_fin publier)
  echo "début et fin : prefetch-noble $pa ; preparer $pb ; construire $pd ; publier $pe"
  mesure "BU-14 prefetch-noble et preparer en parallèle" "$([[ -n $pa && -n $pb && ${pa% *} < ${pb#* } && ${pb% *} < ${pa#* } ]] && echo oui || echo non)" oui
  mesure "BU-14 construire après prefetch-noble et preparer" "$([[ -n $pd && ! ${pd% *} < ${pa#* } && ! ${pd% *} < ${pb#* } ]] && echo oui || echo non)" oui
  mesure "BU-14 publier après construire" "$([[ -n $pe && ! ${pe% *} < ${pd#* } ]] && echo oui || echo non)" oui
  echo "## BU-16 à BU-18 : journaux et résultats comparés au banc de T (u24-t-banc.log)"
  for x in $TACHES_B; do [ -e "$T/log-$x" ] || : > "$T/log-$x"; compare_banc "$x"; done
  for x in prefetch-noble preparer; do
    if [ -e "$T/tr-$x.json" ]; then
      v=$(resultats "${BLOC_RES[$x]}" "$T/tr-$x.json")
      if [ "$v" = égaux ]; then echo "OK   BU-17 $x : résultats *ARTIFACT_INPUTS égaux au banc"
      else echo "ÉCART BU-17 $x : résultats *ARTIFACT_INPUTS : $v"; cut -c1-220 "$T/diff.txt" | sed 's/^/     /'; ECARTS=$((ECARTS + 1)); fi
    else echo "ÉCART BU-17 $x : TaskRun non lu"; ECARTS=$((ECARTS + 1)); fi
  done
  mesure "BU-18 lignes émises « W: » (motif ^ *W:)" "$(grep -c -E '^ *W:' "$T/log-construire" || true)" 0
  while IFS='|' read -r lib mo; do
    tm=$(sed -n "s/^tmpfs \/w : \([0-9]*\) Mo ($lib)\$/\1/p" "$T/log-construire" | head -1)
    borne "BU-18 tmpfs /w, $lib (Mo, banc $mo ± 10)" "$tm" $((mo - 10)) $((mo + 10))
  done < <(norme tmpfs "$J_BANC" "${BLOC[construire]}")
  borne "BU-18 memory.peak (octets)" "$(sed -n 's/.*memory.peak du cgroup : \([0-9]*\).*/\1/p' "$T/log-construire" | head -1)" ${E8C% *} ${E8C#* }
  echo "     relevés (pic du tmpfs faux, réserve acceptée) : $(grep -E '^(invité|pic du tmpfs)' "$T/log-construire" | paste -sd'|' | cut -c1-240)"
  echo "## BU-19 critère"
  dc=$(jq -r '[.status.results[]? | select(.name == "DIGEST_CONSTRUIT") | .value] | join(" ")' "$T/tr-construire.json" 2> /dev/null)
  mesure "BU-19 DIGEST_CONSTRUIT du TaskRun construire = manifeste du banc" "$dc" "$MANIF"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.results[]? | select(.name == "IMAGE_DIGEST") | .value] | join(" ")')
  echo "image publiée : ${d:+$REG/$DEPOT_N@$d}"
  mesure "BU-19 CRITÈRE : IMAGE_DIGEST = manifeste du banc" "$d" "$MANIF"
  mesure "BU-19 publier-image : publiée et relue" "$(grep -c -F "publiée : $REG/$DEPOT_N@${d:-$MANIF} (relue en lecture anonyme)" "$T/log-publier" 2> /dev/null || true)" 1
  [ -n "$d" ] || d=$MANIF
  mesure "BU-21 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do mesure "BU-21 TaskRun $t signé par Chains" "$(signe taskrun "$t")" true; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod.json")
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), \(.spec.resources.requests.storage), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  ( catalogue "$T/cat-apres" ) || : > "$T/cat-apres"
  echo "noms neufs au catalogue : $(comm -13 "$T/cat-avant" "$T/cat-apres" | paste -sd' ')"
  mesure "BU-20 $DEPOT_N parmi les noms neufs" "$(comm -13 "$T/cat-avant" "$T/cat-apres" | grep -c -x -F "$DEPOT_N" || true)" 1
  mesure "BU-20 noms retirés du catalogue" "$(comm -23 "$T/cat-avant" "$T/cat-apres" | grep -c . || true)" 0
  mesure "BU-20 $d servi sous $DEPOT_N (anonyme)" "$(present "$DEPOT_N@$d")" "$d"
  for _ in $(seq 12); do [ "$(couches "$DEPOT_N" "$d" att)" -ge 2 ] 2> /dev/null && break; sleep 5; done
  mesure "BU-21 couches .att sous $DEPOT_N" "$(couches "$DEPOT_N" "$d" att)" 2
  mesure "BU-21 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT_N" "$d" "$T/apres.json")" 2
  echo "couches .sig sous $DEPOT_N : $(couches "$DEPOT_N" "$d" sig) (relevé, non jugé)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "BU-21 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "BU-22 predicateType, buildType, builder.id = ceux du témoin" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/temoin.json")"
    controle_prov mesure "BU-22" "$T/neuve.json" "$REG/$DEPOT_N@$MANIF" "construire-builder prefetch-deb preparer-builder publier-image" "$PD_B" "$CB_B" \
      "${PIPE_B#*@sha256:} ${PD_B#*@sha256:} ${PP_B#*@sha256:} ${CB_B#*@sha256:} ${PU#*@sha256:} ${AMORCE#*@sha256:} ${OUTILS_H#*@sha256:} $INREL_N $INREL_NS $GO_A $NODE_A" \
      "$AMORCE" "oci://${AMORCE%@*}" "$EXCLUES"
  else echo "ÉCART BU-22 : aucune provenance du PipelineRun à contrôler"; ECARTS=$((ECARTS + 1)); fi
  mesure "BU-21 clé des tâches refusée" "$(enveloppes "$PUB" "$DEPOT_N" "$d" "$T/autre.json")" refusée
  echo "## BU-23 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hn1=$(referrers "$d"); [ "$hn1" != illisible ] && [ "$hn1" -ge 2 ] 2> /dev/null && break; sleep 15; done
  echo "horodatage de $d : $hn0 → $hn1 referrer(s) à $(date -u +%TZ)"
  mesure "BU-23 referrers avant et après" "$hn0 $hn1" "0 2"
  x=$(( 180 - ( $(date -u +%s) - fin_s ) ))
  [ "$x" -le 0 ] || { echo "attente de $x s : Grafana relevé au moins 180 s après la fin du PipelineRun (délai d'ingestion)"; sleep "$x"; }
  echo "## BU-24 Grafana ($(date -u +%TZ))"
  while read -r p; do
    v=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    mesure "BU-24 lignes du pod $p dans Loki ($v)" "$([ "$v" != illisible ] && [ "$v" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  done < "$T/pods"
  au1=$(audit); ra1=$(ratio)
  echo "audit de Zot ($DEPOT_N, même fenêtre) : $au0 → $au1 ; disque_utilise_ratio : $ra0 → $ra1"
  mesure "BU-24 audit de Zot en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] 2> /dev/null && echo oui || echo non)" oui
  mesure "BU-24 hausse du disque entre 0,018 et 0,030 (extrapolation)" "$(python3 -I -c 'import sys; a, b = map(float, sys.argv[1:3]); print("oui" if 0.018 <= b - a <= 0.030 else "non (%.4f)" % (b - a))' "$ra0" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  if [ "$ECARTS" -gt 0 ]; then
    mkdir -p ~/.cache/supply-chain-poc/16/u24-b-pieces
    cp "$T"/log-* "$T"/tr-*.json "$T"/neuve.json "$T"/prov.json "$T"/apres.json "$T"/temoin.json ~/.cache/supply-chain-poc/16/u24-b-pieces/ 2> /dev/null
    echo "pièces gardées pour lecture (écarts) : ~/.cache/supply-chain-poc/16/u24-b-pieces ($(find ~/.cache/supply-chain-poc/16/u24-b-pieces -type f | wc -l) fichiers)"
  fi
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
}

trap nettoyer EXIT
e=${1:-}
case $e in sec|vm-demarrer|reprise|build|vm-arreter) ;; *) echo "usage : $0 sec|vm-demarrer|reprise|build|vm-arreter" >&2; exit 2 ;; esac
j=$RES/u24-b-$e.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-b -delete
mkdir -p "$T/anonyme"; echo '{}' > "$T/anonyme/config.json"
{ set -e; trap nettoyer EXIT   # dans le sous-shell du tube : le Zot jetable y est lancé
  echo "# u24-b.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_${e//-/_}"; fin "$e"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | tee "$j"
exit "${PIPESTATUS[0]}"
