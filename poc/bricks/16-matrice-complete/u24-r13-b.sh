#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, racine Debian 13 : jalon B, premier PipelineRun de builder-sbuild:16-u24-r13 (prédictions RB-1 à RB-23 :
# resultats/u24-r13-b-predictions.md, commitées avant la question ; accord « Retirer et lancer (Reco.) », question 2026-12-25T22:42:34Z,
# réponse « 1 » 2026-12-25T22:46:07Z). Dérivé de u24-b.sh (VM, reprise, contrôles) et de d12-b.sh (deux prefetchs) ; garde de place
# reprise de u24-r13-t.sh ; relance d'Alloy extraite de 08-trust-plane/redemarrer.sh.
#   sec          hôte seul : valeurs lues dans les fichiers, fichiers signés, témoins dans un Zot jetable local, PipelineRun rendu,
#                attendus lus dans le journal du banc, témoins de la comparaison.
#   vm-demarrer  ACCORD : seuils de l'hôte, puis virsh (réseau, VM éteintes parmi les trois) ; attente de 600 s au plus, en lecture.
#   alloy        ACCORD (ssh, sudo sur sc-stockage) : Alloy relancé, événements Kubernetes de nouveau transmis. Arrêt fermé.
#   reprise      ACCORD : OpenBao descellé et contrôlé ; pods de la TSA et de Chains recréés s'il le faut ; jeton témoin ; un passage du
#                CronJob horodatage ; étiquettes, ConfigMap et politiques dont B dépend. Arrêt fermé.
#   retrait      ACCORD : archives sur l'hôte, puis suppression DÉFINITIVE de b-16-u24-builder-1 seul (uid relu, signé). Rien de forcé.
#   build        ACCORD : lectures et témoin de provenance (arrêt fermé), gardes, dry-run, un PipelineRun, comparaison au banc,
#                provenance, horodatage, Grafana. Après le create, tout est en mesure. Aucun delete, aucune couche tirée.
#   vm-arreter   ACCORD : virsh shutdown des seules VM démarrées par vm-demarrer, jamais destroy ; le réseau reste actif.
# Événements : comptes de lignes dans Loki seulement, jamais leur texte.
# Relance (une seule, accord) : si b-16-u24-r13-builder-1 existe dans le cluster, build exige RELANCE='raison' et lance -builder-2.
# Un refus d'avant le create ne crée aucun PipelineRun : le passage suivant reste un premier essai.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-r13-b.sh <étape>
#   (journal resultats/u24-r13-b-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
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
T=$HOME/.cache/supply-chain-poc/16/u24-r13-b
TV=$HOME/.cache/supply-chain-poc/16/u24-r13-b-vm   # marqueur des VM démarrées ; hors de T, effacé à chaque étape
ZJ=127.0.0.1:5078
ZJPID=""
NS=builds
PR='b-16-u24-r13-builder-1'
PR_D='b-16-d12-builder-1'
PR_A='b-16-u24-builder-1'   # ancienne exécution, seule retirée (étape retrait)
U=$h/ubuntu2404
SIGNEE=$U/racine-debian13/pipelines/builder-sbuild.signee.yaml
TPR=$AA/taches/prefetch-deb.signee.yaml   # prefetch trixie
TPU=$here/politique/taches/publier-image.signee.yaml
TPD=$U/taches/prefetch-deb.signee.yaml
TPP=$U/taches/preparer-builder.signee.yaml
TCB=$U/racine-debian13/taches/construire-builder.signee.yaml
POLITIQUE=$U/politiques/prefetch-deb-noble-sortie.yaml
POLITIQUE_T=$B/08c-durcissement/politiques/cilium-sortie/prefetch-deb-sortie.yaml
REDEM=$here/redemarrer.sh
PG=$B/07d-deb-go126/pipeline-go.sh
BL=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/builder.log
J_BANC=$RES/u24-r13-t-passage1.log
J_BT=$RES/u24-t2-bundles-taches.log        # envoi 16-u24 : prefetch-deb noble, preparer-builder, ancienne construire-builder
J_BP=$RES/u24-t2-bundles-pipeline.log      # envoi 16-u24 : ancienne pipeline
J_RT=$RES/u24-r13-t2-bundles-taches.log
J_RP=$RES/u24-r13-t2-bundles-pipeline.log
J_SP=$RES/u24-r13-t2-signer-pipeline.log
J_DB=$RES/d12-b-build.log
J_AB=$RES/u24-b-build.log                  # B précédent (b-16-u24-builder-1)
DEPOT_N=builds/builders/sbuild-ubuntu2404
DEPOT_D=builds/builders/sbuild-debian12
DEPOT_G=builds/builders/sbuild-debian13
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
PUB=$P/taches.pub
SHA_PR_PREDIT=e2018896967a69621d264576417fb16e6db34de10d7b75b4ed99522460a0a13a    # RB-2 (u24-r13-b-predictions.md)
SHA_PR_PREDIT2=0f265e61fc9d81313516ef75ab27344f7716cd06186bb34fa91b9e86db4ad1ae   # relance comprise dans l'accord
SHA_CA_PREDIT=b918b8b1   # RB-5, préfixe ; valeur entière lue dans le journal du banc
NET=supply-chain-poc
VMS="sc-stockage sc-confiance sc-build"
MEM_AUTRES=5500 MEM_MIN=3000   # Mo : autres charges de l'hôte, marge (u24-t-banc.sh)
DISQUE_SEUIL=15360             # Mo libres sur /home
BESOIN_MO=1500                 # Mio sur sc-build (u24-r13-t.sh ; contenu attendu du volume : 1 413 Mio)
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
TACHES_B="prefetch prefetch-noble preparer construire"
RESULTATS_B="prefetch prefetch-noble preparer"
declare -A BLOC=([prefetch]=essai-u24-r13-prefetch-racine/prefetch [prefetch-noble]=essai-u24-r13-prefetch-noble/prefetch
  [preparer]=essai-u24-r13-preparer/tirer [construire]="script de la tâche")
declare -A BLOC_RES=([prefetch]=essai-u24-r13-prefetch-racine/resultat [prefetch-noble]=essai-u24-r13-prefetch-noble/resultat [preparer]=essai-u24-r13-preparer/resultat)
declare -A NB_RES=([prefetch]=1 [prefetch-noble]=2 [preparer]=2)
declare -A PREFIXES=([prefetch]="uid=|index |miroir : " [prefetch-noble]="uid=|index |miroir : " [preparer]="archive Go tirée par digest|archive Node tirée par digest"
  [construire]="témoin |miroir revérifié|miroir du chroot revérifié|archive Go revérifiée|archive Node revérifiée|apt-get install hors ligne|mmdebstrap racine|bind-mounting|unmounting|trousseau du chroot|mmdebstrap chroot|lignes « skipping|./dev du chroot|chroot sans Go amont|chroot avec Go amont|chroot avec Go et Node amont|couche racine sha256:|image.tar :")
sans_ecart() { [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) avant $1 : arrêt fermé" >&2; exit 1; }; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
precedent() { # étape… : journal suivi, égal à HEAD et terminé (la ligne de fin n'est écrite que sans écart)
  local x f
  for x in "$@"; do
    f=$RES/u24-r13-b-$x.log
    attendu "étape $x : journal" "$(suivi_git "$f")" "suivi et égal à HEAD"
    attendu "étape $x : ligne de fin" "$(grep -c "^# fin de l'étape $x : " "$f" || true)" 1
  done
}

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  local v
  echo "## valeurs lues dans les fichiers"
  PIPE_B=$(une "pipeline 16-u24-r13" "$J_RP" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  CB_B=$(une "construire-builder 16-u24-r13" "$J_RT" 's/^BUNDLE POUSSÉ construire-builder : //p')
  PD_B=$(une "prefetch-deb 16-u24" "$J_BT" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  PP_B=$(une "preparer-builder 16-u24" "$J_BT" 's/^BUNDLE POUSSÉ preparer-builder : //p')
  PIPE_A=$(une "ancienne pipeline 16-u24" "$J_BP" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  CB_A=$(une "ancienne construire-builder 16-u24" "$J_BT" 's/^BUNDLE POUSSÉ construire-builder : //p')
  SHA_SP=$(une "sha256 du fichier signé (u24-r13-t2-signer-pipeline.log)" "$J_SP" 's/^RP-5 builder-sbuild : signée à .*, sha256 \([0-9a-f]\{64\}\)$/\1/p')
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
  INREL_N=$(une "InRelease noble (banc)" "$J_BANC" 's/^     miroir du chroot revérifié : InRelease \([0-9a-f]\{64\}\) et [0-9a-f]\{64\}, .*/\1/p')
  INREL_NS=$(une "InRelease noble-security (banc)" "$J_BANC" 's/^     miroir du chroot revérifié : InRelease [0-9a-f]\{64\} et \([0-9a-f]\{64\}\), .*/\1/p')
  INREL=$(une "InRelease trixie (pipeline-go.sh)" "$PG" 's/^INRELEASE=\([0-9a-f]\{64\}\)$/\1/p')
  INREL_M=$(une "InRelease bookworm (d12-t-banc.log)" "$RES/d12-t-banc.log" 's/^     miroir du chroot revérifié : InRelease \([0-9a-f]\{64\}\) et [0-9a-f]\{64\}, .*/\1/p')
  INREL_S=$(une "InRelease bookworm-security (d12-t-banc.log)" "$RES/d12-t-banc.log" 's/^     miroir du chroot revérifié : InRelease [0-9a-f]\{64\} et \([0-9a-f]\{64\}\), .*/\1/p')
  GRAINE=$(une "graine trixie (c2-taches-pods.log)" "$AA/c2-taches-pods.log" 's/^  graine : //p')
  INREL_B=$(une "InRelease trixie (banc)" "$J_BANC" 's/^     miroir revérifié : InRelease \([0-9a-f]\{64\}\), .*/\1/p')
  attendu "InRelease trixie du banc = pipeline-go.sh" "$INREL_B" "$INREL"
  MANIF=$(une "manifeste du banc" "$J_BANC" 's/^OK   RT-10 manifeste : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  MANIF_A=$(une "ancienne image noble (u24-b-build.log)" "$J_AB" 's/^OK   BU-19 CRITÈRE : IMAGE_DIGEST = manifeste du banc : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  UID_A=$(une "uid de $PR_A" "$J_AB" 's/^uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p')
  SHA_PR_A=$(une "PipelineRun rendu de $PR_A (u24-b-sec.log)" "$RES/u24-b-sec.log" "s/^PipelineRun rendu ($PR_A) : sha256 \\([0-9a-f]\\{64\\}\\)\$/\\1/p")
  MANIF_D=$(une "manifeste de bookworm (d12-t-banc.log)" "$RES/d12-t-banc.log" 's/^manifeste construit : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  UID_D=$(une "uid de $PR_D" "$J_DB" 's/^uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p')
  SHA_PR_D=$(une "PipelineRun rendu de bookworm (d12-b-sec.log)" "$RES/d12-b-sec.log" 's/^PipelineRun rendu : sha256 \([0-9a-f]\{64\}\)$/\1/p')
  CA_SHA=$(une "lot de certificats (banc)" "$J_BANC" 's/^     uid=65532 .* ; lot de certificats sha256 \([0-9a-f]\{64\}\)$/\1/p')
  OUTILS_H=$(yq '.spec.steps[0].image' "$TPU")
  GRAINE_I=$(yq '.spec.steps[0].image' "$TCB")
  AMORCE=$(yq '.spec.steps[0].image' "$TPD")
  AMORCE_DEB=$(yq '.spec.steps[0].image' "$B/06-deb-sbuild/builder/prefetch-deb.signee.yaml")
  E8C=$(bornes 'E8 memory.peak (octets)')
  for v in PIPE_B PD_B PP_B CB_B SHA_SP PIPE_A CB_A MANIF_A UID_A SHA_PR_A GRAINE_I PIPE_D PD_D CB_D PIPE_C3 PD_C2 CB_C2 PIPE07D PF_ANCIEN CB_ANCIEN PB PU GO_A NODE_A INREL_N INREL_NS INREL INREL_M INREL_S GRAINE MANIF MANIF_D UID_D SHA_PR_D CA_SHA OUTILS_H AMORCE AMORCE_DEB E8C; do echo "  $v=${!v}"; done
  attendu "amorce noble : dépôt et préfixe prédit" "${AMORCE:0:$((${#REG} + 37))}" "$REG/amont/library/ubuntu@sha256:b7521181"
  attendu "graine de l'étape construire = graine trixie du dépôt (digest)" "${GRAINE_I#*@}" "${GRAINE#*@}"
  for v in OUTILS_H AMORCE AMORCE_DEB GRAINE GRAINE_I; do attendu "$v épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "${!v}")" 1; done
  attendu "lot de certificats : préfixe prédit" "${CA_SHA:0:8}" "$SHA_CA_PREDIT"
  # RB-20 : quinze empreintes que la provenance neuve ne doit pas citer
  EXCLUES="$(for v in "$PIPE_A" "$PIPE_D" "$PIPE_C3" "$PIPE07D" "$PD_D" "$PF_ANCIEN" "$PB" "$CB_A" "$CB_D" "$CB_C2" "$CB_ANCIEN" "$AMORCE_DEB" "@$MANIF_A"; do printf '%s ' "${v#*@sha256:}"; done)$INREL_M $INREL_S"
  attendu "empreintes exclues (RB-20)" "$(wc -w <<< "$EXCLUES") $(tr ' ' '\n' <<< "$EXCLUES" | cut -c1-8 | sort | paste -sd' ')" \
    "15 271dbb2f 3a3c57c4 433eeb03 4a50d537 4dac0609 4e91e6d9 4f4bc2bc 7378260c 77737fa4 858edfad ae07932d b4635986 c97c73d4 ee7e49ac fda4f065"
  cat_norme > "$T/norme.py"
}
rendu_pr() { # PipelineRun rendu par pr_json de pipeline-go.sh (extrait tel quel, sans purger_pr) ; RB-2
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
  for x in "neuf:$PR:$PIPE_B" "un:b-16-u24-r13-builder-1:$PIPE_B" "deux:b-16-u24-r13-builder-2:$PIPE_B" "ancien:$PR_A:$PIPE_A" "d12:$PR_D:$PIPE_D"; do
    ( n=${x%%:*}; r=${x#*:}; T=$T/$n; mkdir -p "$T"; . "$T/../pr_json.sh"; echo "${r#*:}" > "$T/pipeline.ref"; pr_json "${r%%:*}" )
  done
  cp "$T/neuf/pr-$PR.json" "$T/pr.json"
  attendu "RB-2 rendu de bookworm = celui de son journal (témoin de l'extraction)" "$(sha "$T/d12/pr-$PR_D.json")" "$SHA_PR_D"
  attendu "RB-2 rendu de $PR_A = celui de son journal" "$(sha "$T/ancien/pr-$PR_A.json")" "$SHA_PR_A"
  attendu "RB-2 rendu de b-16-u24-r13-builder-1 = prédit" "$(sha "$T/un/pr-b-16-u24-r13-builder-1.json")" "$SHA_PR_PREDIT"
  attendu "RB-2 rendu de b-16-u24-r13-builder-2 (relance) = prédit" "$(sha "$T/deux/pr-b-16-u24-r13-builder-2.json")" "$SHA_PR_PREDIT2"
  attendu "RB-2 chemins qui diffèrent entre le rendu de $PR_A et celui de B" "$(python3 -I - "$T/ancien/pr-$PR_A.json" "$T/pr.json" <<'PY'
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
  attendu "RB-2 bundle et nom du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $PIPE_B"
  attendu "RB-2 Kata pour la seule tâche construire" "$(jq -c '[.spec.taskRunSpecs[] | .pipelineTaskName + "=" + (.podTemplate.runtimeClassName // "")]' "$T/pr.json")" '["construire=kata"]'
  echo "PipelineRun rendu ($PR) : sha256 $(sha "$T/pr.json")"
}
zj_ouvrir() { # Zot jetable local, fermé par zj_fermer ou nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/u24-r13-b/zot -delete
  ! curl -q -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -q -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ)"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/u24-r13-b/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:temoin" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:temoin"
}
nettoyer() { [ -z "$ZJPID" ] || zj_fermer > /dev/null; [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-r13-b -delete; }

etape_sec() {
  local v x p n ps
  valeurs
  echo "## RB-1 : fichiers signés"
  for x in "$SIGNEE" "$TPR" "$TPD" "$TPP" "$TCB" "$TPU"; do attendu "RB-1 ${x#"$repo"/}" "$(suivi_git "$x")" "suivi et égal à HEAD"; done
  attendu "RB-1 sha256 du fichier signé = journal de signature" "$(sha "$SIGNEE")" "$SHA_SP"
  tkn pipeline verify "$SIGNEE" -K "$PUB" > "$T/verif.out" 2>&1 && v=acceptée || v=refusée
  attendu "RB-1 signature vérifiée par la clé publique des tâches" "$v" acceptée
  attendu "RB-1 épingle de prefetch" "$(bref "$SIGNEE" prefetch)" "$PD_C2"
  attendu "RB-1 épingle de prefetch-noble" "$(bref "$SIGNEE" prefetch-noble)" "$PD_B"
  attendu "RB-1 épingle de preparer" "$(bref "$SIGNEE" preparer)" "$PP_B"
  attendu "RB-1 épingle de construire" "$(bref "$SIGNEE" construire)" "$CB_B"
  attendu "RB-1 épingle de publier" "$(bref "$SIGNEE" publier)" "$PU"
  attendu "RB-1 tâches de la pipeline, dans l'ordre" "$(yq '[.spec.tasks[].name] | join(" ")' "$SIGNEE")" "prefetch prefetch-noble preparer construire publier"
  for x in "$SIGNEE" "$TPR" "$TPD" "$TPP" "$TCB" "$TPU"; do
    n=0; for v in $EXCLUES; do n=$((n + $(grep -c "$v" "$x" || true))); done
    attendu "RB-1 ${x#"$B"/} : occurrences des 15 empreintes exclues" "$n" 0
  done
  attendu "RB-1 prefetch-noble : image de chaque étape = amorce noble" "$(yq '[.spec.steps[].image] | unique | join(" ")' "$TPD")" "$AMORCE"
  for x in "$TPR" "$TCB"; do attendu "RB-1 ${x#"$B"/} : image de chaque étape = graine" "$(yq '[.spec.steps[].image] | unique | join(" ")' "$x")" "$GRAINE_I"; done
  echo "## RB-1 : témoins dans un Zot jetable"
  zj_ouvrir
  attendu "RB-1 bundle du fichier signé de la pipeline" "$(zj_digest "$SIGNEE" tekton/pipelines/builder-sbuild)" "${PIPE_B#*@}"
  attendu "RB-1 bundle du fichier signé de prefetch-deb (trixie)" "$(zj_digest "$TPR" tekton/tasks/prefetch-deb)" "${PD_C2#*@}"
  attendu "RB-1 bundle du fichier signé de publier-image" "$(zj_digest "$TPU" tekton/tasks/publier-image)" "${PU#*@}"
  attendu "RB-1 bundle du fichier signé de prefetch-deb (noble)" "$(zj_digest "$TPD" tekton/tasks/prefetch-deb)" "${PD_B#*@}"
  attendu "RB-1 bundle du fichier signé de preparer-builder" "$(zj_digest "$TPP" tekton/tasks/preparer-builder)" "${PP_B#*@}"
  attendu "RB-1 bundle du fichier signé de construire-builder" "$(zj_digest "$TCB" tekton/tasks/construire-builder)" "${CB_B#*@}"
  zj_fermer
  echo "## RB-2 : PipelineRun rendu"
  rendu_pr
  echo "## attendus du banc (u24-r13-t-passage1.log), lus avant tout appel au cluster"
  for x in $TACHES_B; do
    IFS='|' read -r -a ps <<< "${PREFIXES[$x]}"
    for p in "${ps[@]}"; do
      n=$(norme banc "$J_BANC" "${BLOC[$x]}" "$p" | grep -c . || true)
      attendu "banc, $x : lignes « $p » lues ($n)" "$([ "$n" -ge 1 ] && echo oui || echo non)" oui
    done
  done
  for x in $RESULTATS_B; do
    echo "  résultats du banc, $x :"; norme res-banc "$J_BANC" "${BLOC_RES[$x]}" | cut -c1-240 | sed 's/^/    /'
    attendu "banc, $x : résultats" "$(norme res-banc "$J_BANC" "${BLOC_RES[$x]}" | grep -c . || true)" "${NB_RES[$x]}"
  done
  attendu "banc : relevés du tmpfs" "$(norme tmpfs "$J_BANC" "${BLOC[construire]}" | cut -d'|' -f2 | paste -sd' ')" "275 643 1140 1315 1771"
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
  for x in $RESULTATS_B; do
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
  x=$(present tekton/pipelines/builder-sbuild:16-u24-r13 2> /dev/null || true); [ "$x" = "${PIPE_B#*@}" ] || printf 'zot '
  x=$(ratio); case $x in illisible|0) printf 'disque ' ;; esac
  x=$(nombre loki 'sum(count_over_time({noeud="sc-stockage", source="audit-zot"}[5m]))'); [ "$x" != illisible ] || printf 'loki '
}
etape_vm_demarrer() {
  local x d t0 m="" ok2=0 a="" s=0
  accord; precedent sec
  [ ! -e "$TV/vm-demarrees" ] || { echo "KO   16/u24-r13-b-vm/vm-demarrees existe déjà (une reprise est une nouvelle question)" >&2; exit 1; }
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
  echo "OK   RB-3 API, trois nœuds, webhooks de Tekton et de Kyverno, Zot, disque et Loki répondent : $((SECONDS - t0)) s"
  echo "après : $(etat_vm)"
}
etape_vm_arreter() {
  local x t0 l
  accord
  [ -e "$TV/vm-demarrees" ] || { echo "KO   16/u24-r13-b-vm/vm-demarrees absent : aucune VM démarrée par ce script" >&2; exit 1; }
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
  accord; precedent sec vm-demarrer alloy
  valeurs
  export RESULTATS=$RES/u24-r13-b-reprise
  [ ! -e "$RESULTATS" ] || { echo "KO   $RESULTATS existe déjà : rien n'est écrasé" >&2; exit 1; }
  mkdir -p "$RESULTATS"
  echo "## RB-4 : OpenBao, TSA, Chains"
  o=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")')
  tsa=$(prets tsa "$SEL_TSA"); ch=$(prets tekton-chains "$SEL_CHAINS")
  echo "avant : openbao-0 Ready=$o (sonde : bao status, prêt = descellé) ; TSA $tsa ; Chains $ch"
  d=$(date -u +%FT%TZ)
  mise run confiance:openbao -- deverrouiller controle
  if [ "$o" != True ] || [ "${tsa%% *}" != 1/1 ] || [ "${ch%% *}" != 1/1 ]; then
    recreer tsa "$SEL_TSA" timestamp-authority
    recreer tekton-chains "$SEL_CHAINS" tekton-chains-controller
    tsa=$(prets tsa "$SEL_TSA"); ch=$(prets tekton-chains "$SEL_CHAINS")
    attendu "RB-4 pods de la TSA et de Chains nés après le descellement ($d)" "$([[ ! ${tsa#* } < $d && ! ${ch#* } < $d ]] && echo oui || echo non)" oui
  else echo "OpenBao trouvé descellé, TSA et Chains prêtes : pods laissés"; fi
  ob=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")')
  for _ in $(seq 15); do [ "$ob" = True ] && break; sleep 2; ob=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")'); done
  attendu "RB-4 openbao-0 prêt" "$ob" True
  attendu "RB-4 TSA et Chains prêtes" "${tsa%% *} ${ch%% *}" "1/1 1/1"
  mise run confiance:tsa -- temoin
  attendu "RB-4 témoin de la TSA : lignes OK du journal, sans KO" "$(grep -c '^OK ' "$RESULTATS/tsa-temoin.log" || true) $(grep -c '^KO' "$RESULTATS/tsa-temoin.log" || true)" "4 0"
  attendu "RB-4 empreinte de la clé chains relue" "$(grep -c 'clé publique identique (empreinte 815d0fbe' "$RESULTATS/openbao-controle.log" || true)" 1
  echo "## RB-4 : un passage du CronJob horodatage après la reprise"
  t=$(date -u +%FT%TZ); passage_ok horodatage horodatage "$t"
  echo "## RB-5 : étiquettes, ConfigMap et politique de noble"
  attendu "RB-5 tekton/pipelines/builder-sbuild:16-u24-r13" "$(present tekton/pipelines/builder-sbuild:16-u24-r13)" "${PIPE_B#*@}"
  attendu "RB-5 tekton/tasks/prefetch-deb:16-u24" "$(present tekton/tasks/prefetch-deb:16-u24)" "${PD_B#*@}"
  attendu "RB-5 tekton/tasks/preparer-builder:16-u24" "$(present tekton/tasks/preparer-builder:16-u24)" "${PP_B#*@}"
  attendu "RB-5 prefetch-deb trixie servie par digest" "$(present "${PD_C2#"$REG"/}")" "${PD_C2#*@}"
  attendu "RB-5 tekton/tasks/construire-builder:16-u24-r13" "$(present tekton/tasks/construire-builder:16-u24-r13)" "${CB_B#*@}"
  attendu "RB-5 publier-image servie par digest" "$(present "${PU#"$REG"/}")" "${PU#*@}"
  attendu "RB-5 ConfigMap ca-snapshot-ubuntu" "$(kc get configmap -n "$NS" ca-snapshot-ubuntu -o json | jq -j '.data["ca-certificates.crt"]' | sha256sum | cut -c1-64)" "$CA_SHA"
  while read -r n x; do
    kc get ciliumnetworkpolicy -n "$NS" "$n" -o json > "$T/pol-lue.json"; yq -o=json '.' "$x" > "$T/pol-depot.json"
    echo "relevé (non compté) : différences entre les spec entières de $n"; diff <(jq -S .spec "$T/pol-depot.json") <(jq -S .spec "$T/pol-lue.json") | sed 's/^/     /' || true
    attendu "RB-5 politique $n (sélecteur, CIDR, ports) = dépôt" "$(jq -Sc "$PROJ" "$T/pol-lue.json")" "$(jq -Sc "$PROJ" "$T/pol-depot.json")"
  done <<< "prefetch-deb-noble-sortie $POLITIQUE
prefetch-deb-sortie $POLITIQUE_T"
  echo "## Kata et collecte des journaux de sc-build (lecture seule)"
  attendu "RuntimeClass kata : gestionnaire" "$(kc get runtimeclass kata -o jsonpath='{.handler}')" kata
  for _ in $(seq 12); do n=$(nombre loki 'sum(count_over_time({noeud="sc-build"}[5m]))'); [ "$n" != illisible ] && [ "$n" -gt 0 ] && break; sleep 10; done
  attendu "Loki reçoit les journaux de sc-build ($n lignes en 5 min)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  echo "## charges non prêtes (relevé, non compté)"
  for x in deploy sts ds; do
    kc get "$x" -A -o json | jq -r --arg k "$x" '.items[] | {ns: .metadata.namespace, n: .metadata.name, v: (.spec.replicas // .status.desiredNumberScheduled // 0), p: (.status.readyReplicas // .status.numberReady // 0)} | select(.p < .v) | "  \($k) \(.ns)/\(.n) : \(.p)/\(.v)"'
  done
  sans_ecart "la fin"
}

# --- alloy (accord : ssh et sudo sur sc-stockage) ---
etape_alloy() {
  local d n
  accord; precedent sec vm-demarrer
  sed -n '/^# debut-b1$/,/^# fin-b1$/p' "$REDEM" > "$T/alloy.sh"
  attendu "redemarrer.sh" "$(suivi_git "$REDEM")" "suivi et égal à HEAD"
  attendu "fonctions extraites de redemarrer.sh" "$(grep -c -E '^alloy_(debut|evenements)\(\) ' "$T/alloy.sh")" 2
  . "$T/alloy.sh"
  d=$(date -u +%s)
  if alloy_evenements; then n=oui; else n=non; fi
  attendu "RB-6 Alloy relancé, événements transmis, observateur sans erreur" "$n" oui
  for _ in $(seq 18); do n=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"}[$(( $(date -u +%s) - d + 5 ))s]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] && break; sleep 10; done
  attendu "RB-6 lignes d'événements lues dans Loki par Grafana ($n)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  sans_ecart "la fin"
}

# --- retrait (accord) : b-16-u24-builder-1 seul ---
SIENS='((.metadata.name == $p) or (.metadata.labels["tekton.dev/pipelineRun"] == $p) or any(.metadata.ownerReferences[]?; .uid == $u))'
objets() { # siens|autres (PipelineRuns, TaskRuns, volumes)|pods (étrangers) : « Genre/nom uid », triés ; lecture en échec : arrêt
  local f=$SIENS; case $1 in autres) f="($SIENS | not) and .kind != \"Pod\"" ;; pods) f="($SIENS | not) and .kind == \"Pod\"" ;; esac
  kc get pipelinerun,taskrun,pvc,pod -n "$NS" -o json > "$T/objets.json" || return 1
  jq -r --arg p "$PR_A" --arg u "$UID_A" ".items[] | select($f) | \"\(.kind)/\(.metadata.name) \(.metadata.uid)\"" "$T/objets.json" | sort
}
place_build() { kc get --raw /api/v1/nodes/sc-build/proxy/stats/summary | jq -r '.node.fs.availableBytes / 1048576 | floor'; }
etape_retrait() {
  local x p n a0 a1 pv ar=$HOME/.cache/supply-chain-poc/16/u24-b-archives
  accord; precedent sec vm-demarrer alloy reprise
  valeurs
  [ ! -e "$ar" ] || { echo "KO   16/u24-b-archives existe déjà : rien n'est écrasé ni retiré" >&2; exit 1; }
  echo "## avant (lectures)"
  attendu "RB-7 TSA et Chains prêtes" "$(prets tsa "$SEL_TSA" | cut -d' ' -f1) $(prets tekton-chains "$SEL_CHAINS" | cut -d' ' -f1)" "1/1 1/1"
  mkdir -p "$ar"
  kc get pipelinerun -n "$NS" "$PR_A" -o json > "$ar/pipelinerun.json"
  attendu "RB-7 $PR_A : uid, signé, terminé" "$(jq -r '"\(.metadata.uid) \(.metadata.annotations["chains.tekton.dev/signed"]) \([.status.conditions[]? | select(.type == "Succeeded") | .status] | join(""))"' "$ar/pipelinerun.json")" "$UID_A true True"
  objets siens > "$T/siens"; objets autres > "$T/autres-avant"; objets pods > "$T/pods-avant"
  sed 's/^/     à retirer : /' "$T/siens"
  attendu "RB-7 objets de $PR_A (genre, nombre)" "$(cut -d/ -f1 "$T/siens" | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ')" "PersistentVolumeClaim=1 PipelineRun=1 Pod=4 TaskRun=4"
  attendu "autres objets de builds lus" "$([ -s "$T/autres-avant" ] && echo oui || echo non)" oui
  echo "autres PipelineRuns, TaskRuns et volumes : $(grep -c . "$T/autres-avant") ; autres pods : $(grep -c . "$T/pods-avant" || true)"
  pv=$(jq -r --arg u "$UID_A" '.items[] | select(.kind == "PersistentVolumeClaim") | select(any(.metadata.ownerReferences[]?; .uid == $u)) | .spec.volumeName' "$T/objets.json")
  echo "volume : $pv, politique de récupération $(kc get pv "$pv" -o jsonpath='{.spec.persistentVolumeReclaimPolicy}')"
  attendu "RB-7 politique de récupération du volume" "$(kc get pv "$pv" -o jsonpath='{.spec.persistentVolumeReclaimPolicy}')" Delete
  echo "## archives sur l'hôte (16/u24-b-archives, jamais dans git)"
  jq -c --arg p "$PR_A" --arg u "$UID_A" "[.items[] | select($SIENS)]" "$T/objets.json" > "$ar/objets.json"
  attendu "archive : objets" "$(jq length "$ar/objets.json")" 10
  for p in $(sed -n 's#^Pod/\([^ ]*\) .*#\1#p' "$T/siens"); do
    kc logs -n "$NS" "$p" --all-containers > "$ar/$p.log" 2> /dev/null
    attendu "archive : journal de $p" "$([ -s "$ar/$p.log" ] && echo "non vide" || echo vide)" "non vide"
  done
  attendu "RB-7 ancienne image servie avant" "$(present "$DEPOT_N@$MANIF_A")" "$MANIF_A"
  a0=$(place_build); echo "sc-build : $a0 Mio libres avant"
  [[ "$a0" =~ ^[0-9]+$ ]] || { echo "KO   place de sc-build illisible : rien n'est retiré" >&2; exit 1; }
  attendu "RB-7 uid relu juste avant la suppression" "$(kc get pipelinerun -n "$NS" "$PR_A" -o jsonpath='{.metadata.uid}')" "$UID_A"
  echo "## suppression, à $(date -u +%FT%TZ)"
  kc delete pipelinerun -n "$NS" "$PR_A" --wait=true --timeout=300s || echo "W: suppression non confirmée par la commande ; jugée sur les objets restants"
  for _ in $(seq 60); do objets siens > "$T/siens" || echo illisible > "$T/siens"; x=$(kc get pv "$pv" --ignore-not-found -o name) || x=illisible; [ ! -s "$T/siens" ] && [ -z "$x" ] && break; sleep 5; done
  attendu "RB-7 objets restants de $PR_A et volume" "$(paste -sd' ' "$T/siens")$x" ""
  objets autres > "$T/autres-apres"; objets pods > "$T/pods-apres"
  echo "autres pods de builds disparus (relevé, non jugé) : $(comm -23 "$T/pods-avant" "$T/pods-apres" | paste -sd' ')"
  attendu "RB-7 autres PipelineRuns, TaskRuns et volumes de builds disparus" "$(comm -23 "$T/autres-avant" "$T/autres-apres" | paste -sd' ')" ""
  attendu "RB-7 ancienne image toujours servie" "$(present "$DEPOT_N@$MANIF_A")" "$MANIF_A"
  attendu "RB-7 enveloppes de l'ancienne image, vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT_N" "$MANIF_A" "$T/ancienne.json")" 2
  for _ in $(seq 20); do a1=$(place_build) || a1=illisible; [[ "$a1" =~ ^[0-9]+$ ]] && [ $((a1 - a0)) -ge 1100 ] && break; sleep 15; done
  attendu "place de sc-build relue après le retrait" "$([[ "$a1" =~ ^[0-9]+$ ]] && echo oui || echo non)" oui
  n=$((a1 - a0)); echo "sc-build : $a0 puis $a1 Mio libres, soit $n rendus"
  if [ "$n" -ge 1100 ] && [ "$n" -le 1400 ]; then echo "RB-8 tenue (entre 1100 et 1400)"; else echo "RB-8 NON TENUE (sans arrêt : la garde de build décide)"; fi
  sans_ecart "la fin"
}
disque_build() { # place libre de sc-build, seuil de purge lu dans la configuration du kubelet, images manquantes
  local r cap lib haut maxi nb petite besoin=$BESOIN_MO i m z o reste flou=non
  r=$(kc get --raw /api/v1/nodes/sc-build/proxy/stats/summary < /dev/null | jq -r '[.node.fs, .node.runtime.imageFs] | map(select(. != null)) | min_by(.availableBytes) | "\(.capacityBytes) \(.availableBytes)"')
  r="$r $(kc get --raw /api/v1/nodes/sc-build/proxy/configz < /dev/null | jq -r '.kubeletconfig | "\(.imageGCHighThresholdPercent) \(.nodeStatusMaxImages)"')"
  read -r cap lib haut maxi <<< "$r"
  [[ "$cap $lib $haut $maxi" =~ ^[0-9]+\ [0-9]+\ [0-9]+\ -?[0-9]+$ ]] || { echo "KO   disque ou réglages du kubelet de sc-build illisibles : $r" >&2; exit 1; }
  kc get node sc-build -o json < /dev/null > "$T/noeud.json"
  jq -r '.status.images[].names[]?' "$T/noeud.json" > "$T/images.txt"
  read -r nb petite <<< "$(jq -r '.status.images | "\(length) \(map(.sizeBytes) | min // 0)"' "$T/noeud.json")"
  echo "  images annoncées par le nœud : $nb (borne $maxi) ; la plus petite : $petite octets"
  for i in "$GRAINE_I" "$AMORCE" "$OUTILS_H"; do
    if grep -qF "${i#*@}" "$T/images.txt"; then echo "  image ${i#*/} : présente sur sc-build"; continue; fi
    m=$(anon crane manifest --platform linux/amd64 "$REG_HOTE/${i#*/}")
    # archive et arbre extrait : 2 fois la taille d'une couche non compressée, 4 fois celle d'une couche compressée (majorant choisi)
    z=$(jq '[.layers[] | .size * (if (.mediaType | test("gzip|zstd")) then 4 else 2 end)] | add / 1048576 | ceil' <<< "$m" 2> /dev/null || true)
    o=$(jq '[.layers[].size] | add' <<< "$m" 2> /dev/null || true)
    [[ "$z $o" =~ ^[0-9]+\ [0-9]+$ ]] || { echo "KO   taille de ${i#*/} illisible : aucun PipelineRun créé" >&2; exit 1; }
    # liste pleine : le kubelet garde les plus grosses images (à lire comme une hypothèse) ; plus petite que la dernière = présence inconnue
    if [ "$nb" -ge "$maxi" ] && [ "$maxi" -ge 0 ] && [ "$o" -le "$petite" ]; then flou=oui; echo "  image ${i#*/} : liste pleine, présence inconnue, $z Mio ajoutés au besoin"
    else echo "  image ${i#*/} : absente de la liste du nœud, $z Mio ajoutés au besoin"; fi
    besoin=$((besoin + z))
  done
  reste=$(((lib - besoin * 1048576) * 100 / cap))
  echo "sc-build : $((lib / 1048576)) Mio libres sur $((cap / 1048576)) ; besoin $besoin Mio ; resterait $reste % ; purge d'images sous $((100 - haut)) %"
  [ $(((lib - besoin * 1048576) * 100)) -gt $((cap * (100 - haut))) ] || { echo "KO   place de sc-build sous le seuil : aucun PipelineRun créé$([ "$flou" = non ] || echo " ; NON CONCLUANT, la présence d'une image n'a pas pu être lue")" >&2; exit 1; }
  echo "OK   place de sc-build"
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
etiquettes() { # étiquettes de DEPOT_N autres que celles de cosign ; « illisible » sinon
  anon crane ls "$REG_HOTE/$DEPOT_N" > "$T/tags" 2> "$T/crane.err" || { echo illisible; return; }
  { grep -v '^sha256-' "$T/tags" || true; } | sort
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
controle_prov() { # mode libellé fichier sujet « tâches triées » « bundles prefetch-deb triés » construire-builder « dépendances » « image>noms admis séparés par des virgules… » « absents »
  local m=$1 l=$2 f=$3 v x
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
  for x in $9; do   # image@sha256:… > noms admis
    v=$(jq -r --arg d "$(sed 's/.*@sha256:\([0-9a-f]*\)>.*/\1/' <<< "$x")" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d) | .uri] | unique | join(" ")' "$f")
    echo "     image d'étape ${x%%>*} citée sous : $v"
    "$m" "$l image d'étape citée sous un seul nom, admis" "$([ -n "$v" ] && [[ ",${x#*>}," == *",$v,"* ]] && echo oui || echo "non ($v)")" oui
  done
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null; } > "$T/texte"
  for v in ${10}; do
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
  local a hn0 hn1 au0 au1 ra0 ra1 r uid d dc t p pt img x v fin_s c tm lib mo pa pb pc pd pe j t0
  # disque : minuteur disque-metriques 1 min (19b/systemd) et collecte Prometheus 30 s ; l'attente de 180 s couvre ce délai
  accord; precedent sec vm-demarrer alloy reprise retrait
  x=$(kc get pipelinerun -n "$NS" b-16-u24-r13-builder-1 b-16-u24-r13-builder-2 --ignore-not-found -o name)   # lecture en échec : arrêt (set -e)
  echo "PipelineRuns de B déjà créés : ${x:-aucun}"
  if [ -n "$x" ]; then
    attendu "relance : b-16-u24-r13-builder-1 seul créé jusqu'ici" "$x" pipelinerun.tekton.dev/b-16-u24-r13-builder-1
    [ -n "${RELANCE:-}" ] || { echo "KO   relance sans raison (RELANCE='…')" >&2; exit 1; }
    PR='b-16-u24-r13-builder-2'; echo "relance (une seule comprise dans l'accord), raison : $RELANCE"
  fi
  valeurs
  rendu_pr
  DEBUT_FENETRE=$(( $(date -u +%s) - 300 ))
  echo "## avant (lectures)"
  if [ "$PR" = b-16-u24-r13-builder-2 ]; then
    attendu "relance : premier essai terminé en échec" "$(kc get pipelinerun -n "$NS" b-16-u24-r13-builder-1 -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')" False
    attendu "relance : un seul prefetch en échec" "$(kc get taskrun -n "$NS" -l tekton.dev/pipelineRun=b-16-u24-r13-builder-1 -o json | jq -r '[.items[] | select(.status.conditions[0].status == "False" and .status.conditions[0].reason != "TaskRunCancelled") | .metadata.labels["tekton.dev/pipelineTask"]] | sort | join(" ") | if . == "prefetch" or . == "prefetch-noble" then "oui" else "non (" + . + ")" end')" oui
    attendu "relance : labels du pod de prefetch-noble, s'il existe" "$(kc get pod -n "$NS" b-16-u24-r13-builder-1-prefetch-noble-pod --ignore-not-found -o json | jq -r '.metadata.labels | "\(.["tekton.dev/task"] // "-") \(.["tekton.dev/pipelineTask"] // "-")"' | grep -v -x "prefetch-deb prefetch-noble" || true)" ""
  fi
  attendu "RB-10 $PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  catalogue "$T/cat-avant"; echo "dépôts au catalogue : $(grep -c . "$T/cat-avant") (relevé)"
  attendu "RB-10 $DEPOT_N déjà au catalogue" "$(grep -c -x -F "$DEPOT_N" "$T/cat-avant" || true)" 1
  attendu "RB-10 image attendue absente de $DEPOT_N" "$(present "$DEPOT_N@$MANIF")" absent
  attendu "RB-10 ancienne image servie" "$(present "$DEPOT_N@$MANIF_A")" "$MANIF_A"
  etiquettes > "$T/tags-avant"; echo "étiquettes de $DEPOT_N hors sha256-* : $(paste -sd' ' "$T/tags-avant")"
  attendu "RB-10 tekton/pipelines/builder-sbuild:16-u24-r13" "$(present tekton/pipelines/builder-sbuild:16-u24-r13)" "${PIPE_B#*@}"
  attendu "RB-10 amorce noble servie par digest (anonyme)" "$(present "${AMORCE#"$REG"/}")" "${AMORCE#*@}"
  attendu "RB-10 graine servie par digest (anonyme)" "$(present "${GRAINE_I#"$REG"/}")" "${GRAINE_I#*@}"
  attendu "RB-10 témoin : $DEPOT_D servi (anonyme)" "$(present "$DEPOT_D@$MANIF_D")" "$MANIF_D"
  a=$(couches "$DEPOT_D" "$MANIF_D" att)
  attendu "RB-10 témoin : enveloppes vérifiées par la clé de Chains = couches .att" "$(enveloppes "$CLE_CHAINS" "$DEPOT_D" "$MANIF_D" "$T/d12-avant.json")" "$a"
  hn0=$(referrers "$MANIF"); au0=$(audit); ra0=$(ratio)
  echo "avant : referrers de $MANIF : $hn0 ; audit de Zot ($DEPOT_N, fenêtre depuis $(date -u -d @"$DEBUT_FENETRE" +%TZ)) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hn0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  attendu "disque_utilise_ratio lu, positif et sous 0,80" "$(python3 -I -c 'import sys; print("oui" if 0 < float(sys.argv[1]) < 0.80 else "non")' "$ra0")" oui
  echo "## RB-10 témoin : contrôles de RB-19 et RB-20 joués sur la provenance de $PR_D, avec ses valeurs (arrêt fermé)"
  jq -c --arg u "$UID_D" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/d12-avant.json" > "$T/temoin.json"
  attendu "RB-10 provenances de $PR_D (invocationId $UID_D)" "$(grep -c . "$T/temoin.json" || true)" 1
  controle_prov attendu "RB-10" "$T/temoin.json" "$REG/$DEPOT_D@$MANIF_D" "construire-builder prefetch-deb prefetch-deb preparer-builder publier-image" \
    "$(printf '%s\n' "$PD_C2" "$PD_D" | sort | paste -sd' ')" "$CB_D" \
    "${PIPE_D#*@sha256:} ${PD_C2#*@sha256:} ${PD_D#*@sha256:} ${CB_D#*@sha256:} ${PB#*@sha256:} ${PU#*@sha256:} $GO_A ${OUTILS_H#*@sha256:} $INREL $INREL_M $INREL_S ${GRAINE#*@sha256:}" \
    "$GRAINE>oci://$REG/$DEPOT_G" "${PIPE_B#*@sha256:} ${PD_B#*@sha256:} ${PP_B#*@sha256:} ${CB_B#*@sha256:} ${AMORCE#*@sha256:} $NODE_A $INREL_N $INREL_NS"
  echo "## RB-10 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "RB-10 dry-run serveur" "$r" admis
  echo "## place de sc-build (RB-9), garde du DNS et seuils de l'hôte, juste avant le lancement"
  disque_build
  for _ in $(seq 60); do j=$(jeunesse); [ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && break; sleep 10; done
  attendu "sc-build, son agent Cilium et CoreDNS prêts depuis 300 s au moins ($j s)" "$([ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && echo oui || echo non)" oui
  t0=$SECONDS   # mémoire de l'hôte : 30 min d'attente au plus, seuil inchangé (passage 1 : refus à la première lecture, 194 Mo manquants)
  while ! ( seuils 0 ) > "$T/seuils.out" 2>&1; do
    [ $((SECONDS - t0)) -lt 1800 ] || break
    [ $(( (SECONDS - t0) % 300 )) -ge 30 ] || echo "  $((SECONDS - t0)) s : $(grep '^mémoire' "$T/seuils.out" || true)"
    sleep 30
  done
  echo "attente de la mémoire : $((SECONDS - t0)) s"
  seuils 0
  ra0=$(ratio); echo "disque_utilise_ratio relu juste avant le lancement : $ra0"
  [ "$ra0" != illisible ] || { echo "KO   disque illisible avant le PipelineRun" >&2; exit 1; }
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
  mesure "RB-11 $PR réussi" "$r" "True|Succeeded"
  [ "$r" = "True|Succeeded" ] || echo "     message du PipelineRun : $(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.conditions[]? | select(.type == "Succeeded") | .message // "-"] | join(" ")' | tr '\n' ' ' | cut -c1-300)"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "RB-11 durée sous 1200 s ($d s)" "$([ "$d" -lt 1200 ] 2> /dev/null && echo oui || echo non)" oui
  mesure "RB-12 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 5
  : > "$T/pods"
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    kc get taskrun -n "$NS" "$t" -o json > "$T/tr-$t.json"
    pt=$(jq -r '.metadata.labels["tekton.dev/pipelineTask"] // "-"' "$T/tr-$t.json")
    cp "$T/tr-$t.json" "$T/tr-$pt.json"
    p=$(jq -r '.status.podName // ""' "$T/tr-$t.json")
    mesure "RB-12 TaskRun $pt : raison" "$(jq -r '.status.conditions[0].reason // "-"' "$T/tr-$t.json")" Succeeded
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
    mesure "RB-12 $pt : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod.json")" "sc-build|$x"
    echo "$p" >> "$T/pods"
    case $pt in
      prefetch-noble)
        mesure "RB-13 $pt : image de l'étape = amorce" "$img" "$AMORCE"
        mesure "RB-13 $pt : imageID" "$v" "$AMORCE" ;;
      prefetch|construire)
        mesure "RB-13 $pt : image de l'étape = graine" "$img" "$GRAINE_I"
        mesure "RB-13 $pt : imageID, digest" "${v#*@}" "${GRAINE_I#*@}"
        mesure "RB-13 $pt : imageID, nom parmi les deux admis" "$(case ${v%@*} in "$REG/$DEPOT_G"|"${GRAINE_I%@*}") echo oui ;; *) echo non ;; esac)" oui ;;
    esac
    [ "$pt" != prefetch-noble ] || mesure "RB-12 prefetch-noble : labels task et pipelineTask du pod" "$(jq -r '.metadata.labels | "\(.["tekton.dev/task"] // "-") \(.["tekton.dev/pipelineTask"] // "-")"' "$T/pod.json")" "prefetch-deb prefetch-noble"
  done
  mesure "RB-12 pods de tâches lus" "$(grep -c . "$T/pods" || true)" 5
  pa=$(debut_fin prefetch); pb=$(debut_fin preparer); pc=$(debut_fin prefetch-noble); pd=$(debut_fin construire); pe=$(debut_fin publier)
  echo "début et fin : prefetch $pa ; preparer $pb ; prefetch-noble $pc ; construire $pd ; publier $pe"
  mesure "RB-12 prefetch et preparer en parallèle" "$([[ -n $pa && -n $pb && ${pa% *} < ${pb#* } && ${pb% *} < ${pa#* } ]] && echo oui || echo non)" oui
  mesure "RB-12 prefetch-noble après prefetch" "$([[ -n $pc && -n $pa && ! ${pc% *} < ${pa#* } ]] && echo oui || echo non)" oui
  mesure "RB-12 construire après les deux prefetchs et preparer" "$([[ -n $pd && ! ${pd% *} < ${pa#* } && ! ${pd% *} < ${pb#* } && ! ${pd% *} < ${pc#* } ]] && echo oui || echo non)" oui
  mesure "RB-12 publier après construire" "$([[ -n $pe && ! ${pe% *} < ${pd#* } ]] && echo oui || echo non)" oui
  echo "## RB-14 à RB-16 : journaux et résultats comparés au banc (u24-r13-t-passage1.log)"
  for x in $TACHES_B; do [ -e "$T/log-$x" ] || : > "$T/log-$x"; compare_banc "$x"; done
  for x in $RESULTATS_B; do
    if [ -e "$T/tr-$x.json" ]; then
      v=$(resultats "${BLOC_RES[$x]}" "$T/tr-$x.json")
      if [ "$v" = égaux ]; then echo "OK   RB-15 $x : résultats *ARTIFACT_INPUTS égaux au banc"
      else echo "ÉCART RB-15 $x : résultats *ARTIFACT_INPUTS : $v"; cut -c1-220 "$T/diff.txt" | sed 's/^/     /'; ECARTS=$((ECARTS + 1)); fi
    else echo "ÉCART RB-15 $x : TaskRun non lu"; ECARTS=$((ECARTS + 1)); fi
  done
  mesure "RB-16 lignes émises « W: » (motif ^ *W:)" "$(grep -c -E '^ *W:' "$T/log-construire" || true)" 0
  while IFS='|' read -r lib mo; do
    tm=$(sed -n "s/^tmpfs \/w : \([0-9]*\) Mo ($lib)\$/\1/p" "$T/log-construire" | head -1)
    borne "RB-16 tmpfs /w, $lib (Mo, banc $mo ± 10)" "$tm" $((mo - 10)) $((mo + 10))
  done < <(norme tmpfs "$J_BANC" "${BLOC[construire]}")
  borne "RB-16 memory.peak (octets)" "$(sed -n 's/.*memory.peak du cgroup : \([0-9]*\).*/\1/p' "$T/log-construire" | head -1)" ${E8C% *} ${E8C#* }
  echo "     relevés (pic du tmpfs faux, réserve acceptée) : $(grep -E '^(invité|pic du tmpfs)' "$T/log-construire" | paste -sd'|' | cut -c1-240)"
  echo "## RB-17 critère"
  dc=$(jq -r '[.status.results[]? | select(.name == "DIGEST_CONSTRUIT") | .value] | join(" ")' "$T/tr-construire.json" 2> /dev/null)
  mesure "RB-17 DIGEST_CONSTRUIT du TaskRun construire = manifeste du banc" "$dc" "$MANIF"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.results[]? | select(.name == "IMAGE_DIGEST") | .value] | join(" ")')
  echo "image publiée : ${d:+$REG/$DEPOT_N@$d}"
  mesure "RB-17 CRITÈRE : IMAGE_DIGEST = manifeste du banc" "$d" "$MANIF"
  mesure "RB-17 publier-image : publiée et relue" "$(grep -c -F "publiée : $REG/$DEPOT_N@${d:-$MANIF} (relue en lecture anonyme)" "$T/log-publier" 2> /dev/null || true)" 1
  [ -n "$d" ] || d=$MANIF
  mesure "RB-19 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do mesure "RB-19 TaskRun $t signé par Chains" "$(signe taskrun "$t")" true; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod.json")
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), \(.spec.resources.requests.storage), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  ( catalogue "$T/cat-apres" ) || : > "$T/cat-apres"
  echo "noms neufs au catalogue : $(comm -13 "$T/cat-avant" "$T/cat-apres" | paste -sd' ')"
  mesure "RB-18 noms neufs au catalogue" "$(comm -13 "$T/cat-avant" "$T/cat-apres" | grep -c . || true)" 0
  etiquettes > "$T/tags-apres"
  mesure "RB-18 étiquettes de $DEPOT_N hors sha256-* inchangées" "$(cmp -s "$T/tags-avant" "$T/tags-apres" && echo oui || echo non)" oui
  mesure "RB-18 ancienne image toujours servie" "$(present "$DEPOT_N@$MANIF_A")" "$MANIF_A"
  mesure "RB-18 noms retirés du catalogue" "$(comm -23 "$T/cat-avant" "$T/cat-apres" | grep -c . || true)" 0
  mesure "RB-18 $d servi sous $DEPOT_N (anonyme)" "$(present "$DEPOT_N@$d")" "$d"
  for _ in $(seq 12); do [ "$(couches "$DEPOT_N" "$d" att)" -ge 2 ] 2> /dev/null && break; sleep 5; done
  mesure "RB-19 couches .att sous $DEPOT_N" "$(couches "$DEPOT_N" "$d" att)" 2
  mesure "RB-19 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT_N" "$d" "$T/apres.json")" 2
  echo "couches .sig sous $DEPOT_N : $(couches "$DEPOT_N" "$d" sig) (relevé, non jugé)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "RB-19 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "RB-20 predicateType, buildType, builder.id = ceux du témoin" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/temoin.json")"
    controle_prov mesure "RB-20" "$T/neuve.json" "$REG/$DEPOT_N@$MANIF" "construire-builder prefetch-deb prefetch-deb preparer-builder publier-image" \
      "$(printf '%s\n' "$PD_C2" "$PD_B" | sort | paste -sd' ')" "$CB_B" \
      "${PIPE_B#*@sha256:} ${PD_C2#*@sha256:} ${PD_B#*@sha256:} ${PP_B#*@sha256:} ${CB_B#*@sha256:} ${PU#*@sha256:} ${GRAINE_I#*@sha256:} ${AMORCE#*@sha256:} ${OUTILS_H#*@sha256:} $INREL $INREL_N $INREL_NS $GO_A $NODE_A" \
      "$GRAINE_I>oci://$REG/$DEPOT_G,oci://${GRAINE_I%@*} $AMORCE>oci://${AMORCE%@*}" "$EXCLUES"
  else echo "ÉCART RB-20 : aucune provenance du PipelineRun à contrôler"; ECARTS=$((ECARTS + 1)); fi
  mesure "RB-19 clé des tâches refusée" "$(enveloppes "$PUB" "$DEPOT_N" "$d" "$T/autre.json")" refusée
  echo "## RB-21 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hn1=$(referrers "$d"); [ "$hn1" != illisible ] && [ "$hn1" -ge 2 ] 2> /dev/null && break; sleep 15; done
  echo "horodatage de $d : $hn0 → $hn1 referrer(s) à $(date -u +%TZ)"
  mesure "RB-21 referrers avant et après" "$hn0 $hn1" "0 2"
  x=$(( 180 - ( $(date -u +%s) - fin_s ) ))
  [ "$x" -le 0 ] || { echo "attente de $x s : Grafana relevé au moins 180 s après la fin du PipelineRun (délai d'ingestion)"; sleep "$x"; }
  echo "## RB-22 Grafana ($(date -u +%TZ))"
  while read -r p; do
    v=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    mesure "RB-22 lignes du pod $p dans Loki ($v)" "$([ "$v" != illisible ] && [ "$v" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  done < "$T/pods"
  au1=$(audit); ra1=$(ratio)
  echo "audit de Zot ($DEPOT_N, même fenêtre) : $au0 → $au1 ; disque_utilise_ratio : $ra0 → $ra1"
  mesure "RB-22 audit de Zot en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] 2> /dev/null && echo oui || echo non)" oui
  v=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"$PR\" [1h]))")
  mesure "RB-22 événements Kubernetes du run dans Loki ($v lignes)" "$([ "$v" != illisible ] && [ "$v" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  v=$(nombre loki "sum(count_over_time({noeud=\"sc-confiance\", source=\"audit-k8s\"} | json | verb=\"delete\" | objectRef_resource=\"pipelineruns\" | objectRef_name=\"$PR_A\" [600s]))" "$(date -u -d 2026-12-25T23:45:00Z +%s)")
  mesure "RB-24 suppression de $PR_A dans l'audit de l'API, par Loki ($v lignes)" "$([ "$v" != illisible ] && [ "$v" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  echo "alerte LignesPerdues active (relevé, non jugé) : $(nombre prometheus 'count(ALERTS{alertname="LignesPerdues", alertstate="firing"})')"
  mesure "RB-23 variation du disque entre -0,003 et 0,005" "$(python3 -I -c 'import sys; a, b = map(float, sys.argv[1:3]); print("oui" if -0.003 <= b - a <= 0.005 else "non (%.4f)" % (b - a))' "$ra0" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  if [ "$ECARTS" -gt 0 ]; then
    mkdir -p ~/.cache/supply-chain-poc/16/u24-r13-b-pieces
    cp "$T"/log-* "$T"/tr-*.json "$T"/neuve.json "$T"/prov.json "$T"/apres.json "$T"/temoin.json ~/.cache/supply-chain-poc/16/u24-r13-b-pieces/ 2> /dev/null
    echo "pièces gardées pour lecture (écarts) : ~/.cache/supply-chain-poc/16/u24-r13-b-pieces ($(find ~/.cache/supply-chain-poc/16/u24-r13-b-pieces -type f | wc -l) fichiers)"
  fi
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
}

trap nettoyer EXIT
e=${1:-}
case $e in sec|vm-demarrer|alloy|reprise|retrait|build|vm-arreter) ;; *) echo "usage : $0 sec|vm-demarrer|alloy|reprise|retrait|build|vm-arreter" >&2; exit 2 ;; esac
j=$RES/u24-r13-b-$e.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-r13-b -delete
mkdir -p "$T/anonyme"; echo '{}' > "$T/anonyme/config.json"
{ set -e; trap nettoyer EXIT   # dans le sous-shell du tube : le Zot jetable y est lancé
  echo "# u24-r13-b.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_${e//-/_}"; fin "$e"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | tee "$j"
exit "${PIPESTATUS[0]}"
