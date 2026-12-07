#!/usr/bin/env bash
# Brique 16, Debian 12 : jalon B, premier PipelineRun de builder-sbuild:16-d12 (prédictions B-1 à B-23 :
# resultats/d12-b-predictions.md, commitées avant la question ; accord « Lancer B (Reco.) », 2026-12-07T19:46:24Z,
# question 19:12:32Z). Modèle : r-reconstruction.sh (R), cinq tâches au lieu de quatre, attendus pris au banc de T.
#   sec    hôte seul : valeurs lues dans les fichiers, fichier signé (sha256 de T2-19, tkn pipeline verify), épingles par nom
#          de tâche, témoins dans un Zot jetable local (127.0.0.1:5078, effacé), PipelineRun rendu par pr_json de
#          07d/pipeline-go.sh (extrait tel quel, sans purger_pr) et comparé au rendu de R, attendus lus dans le journal du banc.
#   build  ACCORD='…' : journal de sec suivi, égal à HEAD et terminé ; lectures avant (Zot anonyme, cosign, Grafana), témoin
#          sur la provenance de R (arrêt fermé), dry-run serveur, create du PipelineRun b-16-d12-builder-1, attente, lectures
#          get et logs (imageID compris), comparaison au banc, lectures après. Aucun delete, aucun Event, aucune couche tirée.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/d12-b.sh <étape>
#   (journal resultats/d12-b-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, KUBECONFIG, signe
B=$repo/poc/bricks
AA=$h/auto-amorcage
RES=$h/resultats
CA=$P/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
T=$HOME/.cache/supply-chain-poc/16/b
ZJ=127.0.0.1:5078
ZJPID=""
NS=builds
PR='b-16-d12-builder-1'
PR_R='r-16-builder-1'
SIGNEE=$h/debian12/pipelines/builder-sbuild.signee.yaml
TPD=$h/debian12/taches/prefetch-deb.signee.yaml
TCB=$h/debian12/taches/construire-builder.signee.yaml
PG=$B/07d-deb-go126/pipeline-go.sh
BL=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/builder.log
J_BANC=$RES/d12-t-banc.log
J_BT=$RES/d12-t2-bundles-taches.log
J_BP=$RES/d12-t2-bundles-pipeline.log
J_SP=$RES/d12-t2-signer-pipeline.log
J_RS=$AA/r-reconstruction-sec.log
J_RR=$AA/r-reconstruction-reconstruction.log
DEPOT_N=builds/builders/sbuild-debian12
DEPOT_G=builds/builders/sbuild-debian13
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
PUB=$P/taches.pub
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
declare -A BLOC=([prefetch]=essai-d12-prefetch/prefetch [prefetch-chroot]=essai-d12-prefetch-chroot/prefetch [preparer]=essai-d12-preparer/tirer [construire]="script de construire-builder")
declare -A BLOC_RES=([prefetch]=essai-d12-prefetch/resultat [prefetch-chroot]=essai-d12-prefetch-chroot/resultat [preparer]=essai-d12-preparer/resultat)
declare -A PREFIXES=([prefetch]="uid=|index |miroir : " [prefetch-chroot]="uid=|index |miroir : " [preparer]="archive Go tirée par digest"
  [construire]="témoin |miroir revérifié|miroir du chroot revérifié|archive Go revérifiée|apt-get install hors ligne|mmdebstrap racine|bind-mounting|unmounting|mmdebstrap chroot|chroot sans Go amont|chroot avec Go amont|couche racine sha256:|image.tar :")

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  echo "## valeurs lues dans les fichiers"
  PIPE_B=$(une "pipeline 16-d12 (d12-t2-bundles-pipeline.log)" "$J_BP" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  PD_B=$(une "prefetch-deb 16-d12 (d12-t2-bundles-taches.log)" "$J_BT" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  CB_B=$(une "construire-builder 16-d12 (d12-t2-bundles-taches.log)" "$J_BT" 's/^BUNDLE POUSSÉ construire-builder : //p')
  PIPE_C3=$(une "pipeline de C3 (c3-pipelines-bundles.log)" "$AA/c3-pipelines-bundles.log" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  PD_C2=$(une "prefetch-deb de C2 (c2-taches-bundles.log)" "$AA/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  CB_C2=$(une "construire-builder de C2 (c2-taches-bundles.log)" "$AA/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ construire-builder : //p')
  # pipeline 07d : ligne C3-15 (avant) du journal de C3, comme d12-t2.sh (rejeu-bloc.sh a été réécrit par C5 ; passage 1 de sec)
  PIPE07D=$REG/tekton/pipelines/builder-sbuild@$(une "pipeline 07d (C3-15 avant, c3-pipelines-bundles.log)" "$AA/c3-pipelines-bundles.log" 's#^OK   C3-15 (avant) tekton/pipelines/builder-sbuild:07d : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  PF_ANCIEN=$REG/tekton/tasks/prefetch-deb@$(une "ancienne prefetch-deb (PF de pipeline-go.sh)" "$PG" 's/^PF=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  CB_ANCIEN=$REG/tekton/tasks/construire-builder@$(une "ancienne construire-builder (CB de pipeline-go.sh)" "$PG" 's/^CB=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PB=$REG/tekton/tasks/preparer-builder@$(une "preparer-builder (PB de pipeline-go.sh)" "$PG" 's/^PB=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PU=$REG/tekton/tasks/publier-image@$(une "publier-image (PU de pipeline-go.sh)" "$PG" 's/^PU=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  GO_ARCHIVE=$(une "archive Go (GO_ARCHIVE de pipeline-go.sh)" "$PG" 's/^GO_ARCHIVE=\$REG\/\([^ ]*@sha256:[0-9a-f]\{64\}\) .*/\1/p')
  INREL=$(une "InRelease trixie (pipeline-go.sh)" "$PG" 's/^INRELEASE=\([0-9a-f]\{64\}\)$/\1/p')
  INREL_M=$(une "InRelease bookworm (banc)" "$J_BANC" 's/^     miroir du chroot revérifié : InRelease \([0-9a-f]\{64\}\) et [0-9a-f]\{64\}, .*/\1/p')
  INREL_S=$(une "InRelease bookworm-security (banc)" "$J_BANC" 's/^     miroir du chroot revérifié : InRelease [0-9a-f]\{64\} et \([0-9a-f]\{64\}\), .*/\1/p')
  GD=$(une "graine (E6 de builder.log du rejeu)" "$BL" 's/^OK   E6 digest publié : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  GRAINE=$(une "graine (c2-taches-pods.log)" "$AA/c2-taches-pods.log" 's/^  graine : //p')
  MANIF=$(une "manifeste du banc (d12-t-banc.log)" "$J_BANC" 's/^manifeste construit : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  SHA_SP=$(une "sha256 du fichier signé (T2-19, d12-t2-signer-pipeline.log)" "$J_SP" 's/^T2-19 builder-sbuild : signée à .*, sha256 \([0-9a-f]\{64\}\)$/\1/p')
  UID_R=$(une "uid du PipelineRun de R (r-reconstruction-reconstruction.log)" "$J_RR" 's/^uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p')
  SHA_PR_R=$(une "PipelineRun rendu de R (r-reconstruction-sec.log)" "$J_RS" 's/^PipelineRun rendu : sha256 \([0-9a-f]\{64\}\)$/\1/p')
  OUTILS_H=$(yq '.spec.steps[0].image' "$here/politique/taches/publier-image.signee.yaml")
  AMORCE=$(yq '.spec.steps[0].image' "$B/06-deb-sbuild/builder/prefetch-deb.signee.yaml")
  E8C=$(bornes 'E8 memory.peak (octets)')
  for v in PIPE_B PD_B CB_B PIPE_C3 PD_C2 CB_C2 PIPE07D PF_ANCIEN CB_ANCIEN PB PU GO_ARCHIVE INREL INREL_M INREL_S GD GRAINE MANIF SHA_SP UID_R SHA_PR_R OUTILS_H AMORCE E8C; do echo "  $v=${!v}"; done
  attendu "graine (C2) = digest attendu" "${GRAINE#*@}" "$GD"
  attendu "image de publier-image épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$OUTILS_H")" 1
  attendu "amorce épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$AMORCE")" 1
  cat_norme > "$T/norme.py"
}
rendu_pr() { # PipelineRun rendu par pr_json de pipeline-go.sh (extrait tel quel, sans purger_pr) ; B-4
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
  for x in neuf:$PR:$PIPE_B r:$PR_R:$PIPE_C3; do
    ( n=${x%%:*}; r=${x#*:}; T=$T/$n; mkdir -p "$T"; . "$T/../pr_json.sh"; echo "${r#*:}" > "$T/pipeline.ref"; pr_json "${r%%:*}" )
  done
  cp "$T/neuf/pr-$PR.json" "$T/pr.json"
  attendu "B-4 rendu de R = celui du journal de R (témoin de l'extraction)" "$(sha "$T/r/pr-$PR_R.json")" "$SHA_PR_R"
  attendu "B-4 chemins qui diffèrent entre le rendu de R et celui de B" "$(python3 -I - "$T/r/pr-$PR_R.json" "$T/pr.json" <<'PY'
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
  attendu "B-4 bundle et nom du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $PIPE_B"
  attendu "B-4 Kata pour la seule tâche construire" "$(jq -c '[.spec.taskRunSpecs[] | .pipelineTaskName + "=" + (.podTemplate.runtimeClassName // "")]' "$T/pr.json")" '["construire=kata"]'
  echo "PipelineRun rendu : sha256 $(sha "$T/pr.json")"
}
zj_ouvrir() { # Zot jetable local, fermé par zj_fermer ou nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/b/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ)"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/b/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:temoin" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:temoin"
}
nettoyer() { [ -z "$ZJPID" ] || zj_fermer > /dev/null; [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/b -delete; }

etape_sec() {
  local v x p n ps
  valeurs
  echo "## B-1 et B-2 : fichier signé de l'envoi 2"
  attendu "B-1 sha256 du fichier signé = T2-19" "$(sha "$SIGNEE")" "$SHA_SP"
  tkn pipeline verify "$SIGNEE" -K "$PUB" > "$T/verif.out" 2>&1 && v=acceptée || v=refusée
  attendu "B-1 signature vérifiée par la clé publique des tâches" "$v" acceptée
  attendu "B-2 épingle de prefetch" "$(bref "$SIGNEE" prefetch)" "$PD_C2"
  attendu "B-2 épingle de prefetch-chroot" "$(bref "$SIGNEE" prefetch-chroot)" "$PD_B"
  attendu "B-2 épingle de preparer" "$(bref "$SIGNEE" preparer)" "$PB"
  attendu "B-2 épingle de construire" "$(bref "$SIGNEE" construire)" "$CB_B"
  attendu "B-2 épingle de publier" "$(bref "$SIGNEE" publier)" "$PU"
  attendu "B-2 tâches de la pipeline, dans l'ordre" "$(yq '[.spec.tasks[].name] | join(" ")' "$SIGNEE")" "prefetch prefetch-chroot preparer construire publier"
  attendu "B-2 occurrences des anciennes références (C2, C3, 07d, amorce)" \
    "$(grep -c -e "${CB_C2#*@sha256:}" -e "${PIPE_C3#*@sha256:}" -e "${CB_ANCIEN#*@sha256:}" -e "${PF_ANCIEN#*@sha256:}" -e "${AMORCE#*@sha256:}" -e "${PIPE07D#*@sha256:}" "$SIGNEE" || true)" 0
  for x in "$TPD" "$TCB" "$AA/taches/prefetch-deb.signee.yaml" "$B/07d-deb-go126/builder/preparer-builder.signee.yaml" "$here/politique/taches/publier-image.signee.yaml"; do
    attendu "B-2 ${x#"$repo"/} : occurrences des références de la 07d et de l'amorce" \
      "$(grep -c -e "${CB_ANCIEN#*@sha256:}" -e "${PF_ANCIEN#*@sha256:}" -e "${AMORCE#*@sha256:}" -e "${PIPE07D#*@sha256:}" "$x" || true)" 0
  done
  for x in "$TPD" "$TCB" "$AA/taches/prefetch-deb.signee.yaml"; do
    attendu "B-2 ${x#"$repo"/} : image de chaque étape = graine" "$(yq '[.spec.steps[].image] | unique | join(" ")' "$x")" "$GRAINE"
  done
  echo "## B-3 : témoins dans un Zot jetable"
  zj_ouvrir
  attendu "B-3 bundle du fichier signé de la pipeline" "$(zj_digest "$SIGNEE" tekton/pipelines/builder-sbuild)" "${PIPE_B#*@}"
  attendu "B-3 bundle du fichier signé de prefetch-deb (T)" "$(zj_digest "$TPD" tekton/tasks/prefetch-deb)" "${PD_B#*@}"
  attendu "B-3 bundle du fichier signé de construire-builder (T)" "$(zj_digest "$TCB" tekton/tasks/construire-builder)" "${CB_B#*@}"
  zj_fermer
  echo "## B-4 : PipelineRun rendu"
  rendu_pr
  echo "## attendus du banc (d12-t-banc.log), lus avant tout appel au cluster"
  for x in prefetch prefetch-chroot preparer construire; do
    IFS='|' read -r -a ps <<< "${PREFIXES[$x]}"
    for p in "${ps[@]}"; do
      n=$(norme banc "$J_BANC" "${BLOC[$x]}" "$p" | grep -c . || true)
      attendu "banc, $x : lignes « $p » lues" "$([ "$n" -ge 1 ] && echo oui || echo non)" oui
    done
  done
  for x in prefetch prefetch-chroot preparer; do
    echo "  résultats du banc, $x :"; norme res-banc "$J_BANC" "${BLOC_RES[$x]}" | cut -c1-200 | sed 's/^/    /'
  done
  attendu "banc, prefetch-chroot : deux résultats d'instantané" "$(norme res-banc "$J_BANC" "${BLOC_RES[prefetch-chroot]}" | grep -c . || true)" 2
  attendu "banc : relevés du tmpfs" "$(norme tmpfs "$J_BANC" "${BLOC[construire]}" | grep -c . || true)" 4
  echo "## témoin de la comparaison : bloc prefetch du journal de R (même bundle de prefetch-deb, vrai journal de Tekton) face au banc"
  norme bloc "$J_RR" "TaskRun $PR_R-prefetch " > "$T/log-temoin"
  attendu "témoin : lignes du bloc prefetch de R" "$([ "$(grep -c . "$T/log-temoin")" -ge 3 ] && echo oui || echo non)" oui
  IFS='|' read -r -a ps <<< "${PREFIXES[prefetch]}"
  for p in "${ps[@]}"; do
    v=$(lignes "${BLOC[prefetch]}" "$p" "$T/log-temoin"); attendu "témoin : lignes « $p » de R face au banc" "${v%% *}" égales
  done
  sed 's/^\(index main\/binary-amd64\/Packages.xz : sha256 \)./\1x/' "$T/log-temoin" > "$T/log-temoin-altere"
  attendu "témoin : copie altérée (index) face au banc" "$(lignes "${BLOC[prefetch]}" 'index ' "$T/log-temoin-altere")" différentes
  attendu "témoin : préfixe absent du banc" "$(lignes "${BLOC[prefetch]}" 'préfixe absent' "$T/log-temoin")" "attendu vide"
  for v in object string; do
    norme res-fabrique "$J_BANC" "${BLOC_RES[prefetch-chroot]}" "$v" > "$T/tr-fabrique.json"
    attendu "témoin : résultats d'un TaskRun fabriqué (type $v) face au banc" "$(resultats "${BLOC_RES[prefetch-chroot]}" "$T/tr-fabrique.json")" égaux
  done
  norme res-fabrique "$J_BANC" "${BLOC_RES[prefetch-chroot]}" object | jq -c '.status.results[0].value.digest = "sha256:0"' > "$T/tr-altere.json"
  attendu "témoin : résultats altérés face au banc" "$(resultats "${BLOC_RES[prefetch-chroot]}" "$T/tr-altere.json")" différents
  attendu "banc : manifeste écrit dans la ligne des couches = manifeste construit" \
    "$(norme banc "$J_BANC" "${BLOC[construire]}" 'couche racine sha256:' | sed -n 's/.*; manifeste \(sha256:[0-9a-f]\{64\}\)$/\1/p')" "$MANIF"
  echo "sec : conforme ; aucun appel au cluster ni au vrai Zot"
}

# --- build (accord) ---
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
invocations() { jq -r '.predicate.runDetails.metadata.invocationId' "$1" | sort; }
referrers() { # digest : bundles d'horodatage (referrers, anonyme) ; 404 lu comme 0 (aucun referrer servi), « illisible » sinon
  local c
  c=$(curl -sS --noproxy '*' --max-time 30 --cacert "$CA" -o "$T/ref.json" -w '%{http_code}' "https://$REG_HOTE/v2/horodatage/bundles/referrers/$1" 2> /dev/null || true)
  case $c in
    200) jq -e '.manifests | if type == "array" then length else error("sans tableau") end' "$T/ref.json" 2> /dev/null || echo illisible ;;
    404) echo 0 ;;
    *) echo illisible ;;
  esac
}
catalogue() { # fichier : dépôts triés, lecture anonyme ; arrêt si illisible ou vide
  curl -sS --noproxy '*' --cacert "$CA" --max-time 30 "https://$REG_HOTE/v2/_catalog?n=10000" > "$T/catalogue.json" 2> /dev/null || { echo "KO   catalogue illisible" >&2; exit 1; }
  jq -r '.repositories[]' "$T/catalogue.json" | sort > "$1"
  [ -s "$1" ] || { echo "KO   catalogue vide" >&2; exit 1; }
}
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $s == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
audit() { nombre loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT_N\" [$(( $(date -u +%s) - DEBUT_FENETRE ))s]))"; }
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
controle_prov() { # mode libellé fichier sujet « tâches triées » « bundles prefetch-deb triés » construire-builder « dépendances » nom-graine « absents »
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
  v=$(jq -r --arg d "${GD#sha256:}" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d) | .uri] | unique | join(" ")' "$f")
  echo "     nom(s) sous lesquels la graine (digest ${GD#sha256:}) est citée : $v"
  "$m" "$l nom(s) de la graine" "$v" "$9"
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null; } > "$T/texte"
  for v in ${10}; do
    "$m" "$l occurrences de ${v:0:8} (énoncé et contenus décodés)" "$(grep -o "$v" "$T/texte" | grep -c . || true)" 0
  done
}
fin_pr() { # attend la fin (3600 s au plus) ; « statut|raison »
  local st=""
  for _ in $(seq 1800); do
    st=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.status)|\(.reason)"'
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

etape_build() {
  local a hg0 hn0 hn1 au0 au1 ra0 ra1 r uid d dc t p pt img x v fin_s c tm lib mo pa pb pc pd pe
  # disque : minuteur disque-metriques 1 min (19b/systemd) et collecte Prometheus 30 s (19/config/prometheus.yml) ; l'attente
  # de 180 s après la fin du PipelineRun couvre ce délai (la couche est écrite par publier, avant la fin)
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  attendu "étape sec : journal" "$(suivi_git "$RES/d12-b-sec.log")" "suivi et égal à HEAD"
  attendu "étape sec : ligne de fin" "$(grep -c "^# fin de l'étape sec : " "$RES/d12-b-sec.log" || true)" 1
  valeurs
  rendu_pr
  attendu "PipelineRun rendu identique à celui de sec" "$(sha "$T/pr.json")" "$(sed -n 's/^PipelineRun rendu : sha256 \([0-9a-f]\{64\}\)$/\1/p' "$RES/d12-b-sec.log")"
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  DEBUT_FENETRE=$(( $(date -u +%s) - 300 ))
  echo "## avant (lectures)"
  attendu "B-5 $PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  catalogue "$T/cat-avant"
  attendu "B-5 $DEPOT_N absent du catalogue" "$(grep -c -x -F "$DEPOT_N" "$T/cat-avant" || true)" 0
  mesure "B-5 dépôts au catalogue (prédit, sans arrêt)" "$(grep -c . "$T/cat-avant")" 162
  attendu "B-5 tekton/pipelines/builder-sbuild:16-d12" "$(present tekton/pipelines/builder-sbuild:16-d12)" "${PIPE_B#*@}"
  attendu "B-5 tekton/tasks/prefetch-deb:16-d12" "$(present tekton/tasks/prefetch-deb:16-d12)" "${PD_B#*@}"
  attendu "B-5 tekton/tasks/construire-builder:16-d12" "$(present tekton/tasks/construire-builder:16-d12)" "${CB_B#*@}"
  attendu "B-5 graine servie sous $DEPOT_G (anonyme)" "$(present "$DEPOT_G@$GD")" "$GD"
  a=$(couches "$DEPOT_G" "$GD" att)
  mesure "B-6 couches .att de la graine sous $DEPOT_G (prédit, sans arrêt)" "$a" 4
  attendu "B-6 enveloppes vérifiées par la clé de Chains = couches .att" "$(enveloppes "$CLE_CHAINS" "$DEPOT_G" "$GD" "$T/graine-avant.json")" "$a"
  hg0=$(referrers "$GD"); hn0=$(referrers "$MANIF"); au0=$(audit); ra0=$(ratio)
  mesure "B-6 referrers d'horodatage de la graine (prédit, sans arrêt)" "$hg0" 4
  echo "avant : referrers de $MANIF : $hn0 ; audit de Zot ($DEPOT_N, fenêtre depuis $(date -u -d @"$DEBUT_FENETRE" +%TZ)) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hg0" != illisible ] && [ "$hn0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  attendu "disque_utilise_ratio lu et positif" "$(python3 -I -c 'import sys; print("oui" if float(sys.argv[1]) > 0 else "non")' "$ra0")" oui
  echo "## B-7 témoin : contrôles de B-17 et B-18 joués sur la provenance de R, valeurs de R (arrêt fermé)"
  jq -c --arg u "$UID_R" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/graine-avant.json" > "$T/temoin.json"
  attendu "B-7 provenances de R (invocationId $UID_R)" "$(grep -c . "$T/temoin.json" || true)" 1
  controle_prov attendu "B-7" "$T/temoin.json" "$REG/$DEPOT_G@$GD" "construire-builder prefetch-deb preparer-builder publier-image" \
    "$PD_C2" "$CB_C2" "${PIPE_C3#*@sha256:} ${PD_C2#*@sha256:} ${CB_C2#*@sha256:} ${PB#*@sha256:} ${PU#*@sha256:} ${GO_ARCHIVE#*@sha256:} ${OUTILS_H#*@sha256:} $INREL ${GD#sha256:}" \
    "oci://$REG/$DEPOT_G" "${PD_B#*@sha256:} ${CB_B#*@sha256:} ${PIPE_B#*@sha256:}"
  echo "## B-8 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "B-8 dry-run serveur" "$r" admis
  echo "## PipelineRun"
  kc create -f "$T/pr.json" > /dev/null
  set +e   # après le create, plus rien n'arrête le script : tout est en mesure
  echo "$PR créé à $(date -u +%TZ) ($PIPE_B)"
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}')
  echo "uid du PipelineRun : $uid"
  r=$(fin_pr)
  fin_s=$(date -u +%s)
  echo "fin à $(date -u +%TZ) : $r"
  mesure "B-9 $PR réussi" "$r" "True|Succeeded"
  [ "$r" = "True|Succeeded" ] || echo "     message du PipelineRun : $(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.conditions[]? | select(.type == "Succeeded") | .message // "-"] | join(" ")' | tr '\n' ' ' | cut -c1-300)"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "B-9 durée sous 900 s ($d s)" "$([ "$d" -lt 900 ] 2> /dev/null && echo oui || echo non)" oui
  mesure "B-11 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 5
  : > "$T/pods"
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    kc get taskrun -n "$NS" "$t" -o json > "$T/tr-$t.json"
    pt=$(jq -r '.metadata.labels["tekton.dev/pipelineTask"] // "-"' "$T/tr-$t.json")
    cp "$T/tr-$t.json" "$T/tr-$pt.json"
    p=$(jq -r '.status.podName // ""' "$T/tr-$t.json")
    mesure "B-10/B-11 TaskRun $pt : raison" "$(jq -r '.status.conditions[0].reason // "-"' "$T/tr-$t.json")" Succeeded
    [ "$(jq -r '.status.conditions[0].reason // "-"' "$T/tr-$t.json")" = Succeeded ] || echo "     message du TaskRun $pt : $(jq -r '.status.conditions[0].message // "-"' "$T/tr-$t.json" | tr '\n' ' ' | cut -c1-300)"
    [ -n "$p" ] || { echo "     TaskRun $t sans pod"; continue; }
    kc get pod -n "$NS" "$p" -o json > "$T/pod.json"
    img=$(jq -r '[.spec.containers[] | select(.name | startswith("step-")) | .image] | unique | join(" ")' "$T/pod.json")
    echo "### TaskRun $t ($(jq -r '"\(.status.startTime) → \(.status.completionTime)"' "$T/tr-$t.json")), pod $p sur $(jq -r '.spec.nodeName' "$T/pod.json"), runtimeClassName « $(jq -r '.spec.runtimeClassName // ""' "$T/pod.json") », tekton.dev/task=$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod.json"), tekton.dev/pipelineTask=$pt"
    echo "     image : $img"
    v=$(jq -r '[.status.containerStatuses[]? | select(.name | startswith("step-")) | .imageID] | unique | join(" ")' "$T/pod.json")
    echo "     imageID (rapporté par le nœud) : $v"
    kc logs -n "$NS" "$p" --all-containers 2>&1 | grep -viE 'jeton|token' > "$T/log-$pt" || true
    grep -vE '^\s*$' "$T/log-$pt" | grep -vE 'INFO (Downloading|Retrieving)' | tail -n 18 | cut -c1-240 | sed 's/^/     /'
    case $pt in construire) x=kata ;; *) x="" ;; esac
    mesure "B-11 $pt : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod.json")" "sc-build|$x"
    echo "$p" >> "$T/pods"
    case $pt in
      prefetch|prefetch-chroot|construire)
        mesure "B-11 $pt : image de l'étape = graine" "$img" "$GRAINE"
        mesure "B-11 $pt : imageID (prédit, confiance moyenne-haute)" "$v" "$REG/$DEPOT_G@$GD" ;;
    esac
    [ "$pt" != prefetch-chroot ] || mesure "B-11 prefetch-chroot : étiquette tekton.dev/task" "$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod.json")" prefetch-deb
  done
  mesure "B-11 pods de tâches lus" "$(grep -c . "$T/pods" || true)" 5
  pa=$(debut_fin prefetch); pb=$(debut_fin preparer); pc=$(debut_fin prefetch-chroot); pd=$(debut_fin construire); pe=$(debut_fin publier)
  echo "début et fin : prefetch $pa ; preparer $pb ; prefetch-chroot $pc ; construire $pd ; publier $pe"
  mesure "B-11 prefetch et preparer en parallèle" "$([[ ${pa% *} < ${pb#* } && ${pb% *} < ${pa#* } ]] && echo oui || echo non)" oui
  mesure "B-11 prefetch-chroot après prefetch" "$([[ ! ${pc% *} < ${pa#* } ]] && echo oui || echo non)" oui
  mesure "B-11 construire après prefetch, prefetch-chroot et preparer" "$([[ ! ${pd% *} < ${pa#* } && ! ${pd% *} < ${pb#* } && ! ${pd% *} < ${pc#* } ]] && echo oui || echo non)" oui
  mesure "B-11 publier après construire" "$([[ ! ${pe% *} < ${pd#* } ]] && echo oui || echo non)" oui
  echo "## B-12 à B-14 : journaux et résultats comparés au banc de T (d12-t-banc.log)"
  for x in prefetch prefetch-chroot preparer construire; do [ -e "$T/log-$x" ] || : > "$T/log-$x"; compare_banc "$x"; done
  for x in prefetch prefetch-chroot preparer; do
    if [ -e "$T/tr-$x.json" ]; then
      v=$(resultats "${BLOC_RES[$x]}" "$T/tr-$x.json")
      if [ "$v" = égaux ]; then echo "OK   $x : résultats *ARTIFACT_INPUTS égaux au banc"
      else echo "ÉCART $x : résultats *ARTIFACT_INPUTS : $v"; cut -c1-220 "$T/diff.txt" | sed 's/^/     /'; ECARTS=$((ECARTS + 1)); fi
    else echo "ÉCART $x : TaskRun non lu"; ECARTS=$((ECARTS + 1)); fi
  done
  mesure "B-14 lignes émises « W: » (motif ^ *W:)" "$(grep -c -E '^ *W:' "$T/log-construire" || true)" 0
  while IFS='|' read -r lib mo; do
    tm=$(sed -n "s/^tmpfs \/w : \([0-9]*\) Mo ($lib)\$/\1/p" "$T/log-construire" | head -1)
    borne "B-14 tmpfs /w, $lib (Mo, banc $mo ± 10)" "$tm" $((mo - 10)) $((mo + 10))
  done < <(norme tmpfs "$J_BANC" "${BLOC[construire]}")
  borne "B-14 memory.peak (octets)" "$(sed -n 's/.*memory.peak du cgroup : \([0-9]*\).*/\1/p' "$T/log-construire" | head -1)" ${E8C% *} ${E8C#* }
  echo "     relevés : $(grep -E '^(invité|pic du tmpfs)' "$T/log-construire" | paste -sd'|' | cut -c1-200)"
  echo "## B-15 critère"
  dc=$(jq -r '[.status.results[]? | select(.name == "DIGEST_CONSTRUIT") | .value] | join(" ")' "$T/tr-construire.json" 2> /dev/null)
  mesure "B-15 DIGEST_CONSTRUIT du TaskRun construire (même si publier échoue) = manifeste du banc" "$dc" "$MANIF"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.results[]? | select(.name == "IMAGE_DIGEST") | .value] | join(" ")')
  echo "image publiée : $REG/$DEPOT_N@$d"
  mesure "B-15 CRITÈRE : IMAGE_DIGEST = manifeste du banc" "$d" "$MANIF"
  [ -n "$d" ] || d=$MANIF
  mesure "B-15 publier-image : publiée et relue" "$(grep -c -F "publiée : $REG/$DEPOT_N@$d (relue en lecture anonyme)" "$T/log-publier" 2> /dev/null || true)" 1
  mesure "B-15 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do echo "TaskRun $t signé par Chains : $(signe taskrun "$t")"; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod.json")
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), \(.spec.resources.requests.storage), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  catalogue "$T/cat-apres"
  echo "noms neufs au catalogue : $(comm -13 "$T/cat-avant" "$T/cat-apres" | paste -sd' ')"
  mesure "B-16 $DEPOT_N parmi les noms neufs" "$(comm -13 "$T/cat-avant" "$T/cat-apres" | grep -c -x -F "$DEPOT_N" || true)" 1
  mesure "B-16 noms retirés du catalogue" "$(comm -23 "$T/cat-avant" "$T/cat-apres" | grep -c . || true)" 0
  mesure "B-16 $d servi sous $DEPOT_N (anonyme)" "$(present "$DEPOT_N@$d")" "$d"
  for _ in $(seq 12); do [ "$(couches "$DEPOT_N" "$d" att)" -ge 2 ] 2> /dev/null && break; sleep 5; done
  mesure "B-17 couches .att sous $DEPOT_N" "$(couches "$DEPOT_N" "$d" att)" 2
  mesure "B-17 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT_N" "$d" "$T/apres.json")" 2
  echo "couches .sig sous $DEPOT_N : $(couches "$DEPOT_N" "$d" sig) (relevé, non jugé)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "B-17 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "B-17 predicateType, buildType, builder.id = ceux du témoin" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/temoin.json")"
    controle_prov mesure "B-17/B-18" "$T/neuve.json" "$REG/$DEPOT_N@$MANIF" "construire-builder prefetch-deb prefetch-deb preparer-builder publier-image" \
      "$(printf '%s\n' "$PD_C2" "$PD_B" | sort | paste -sd' ')" "$CB_B" \
      "${PIPE_B#*@sha256:} ${PD_C2#*@sha256:} ${PD_B#*@sha256:} ${CB_B#*@sha256:} ${PB#*@sha256:} ${PU#*@sha256:} ${GO_ARCHIVE#*@sha256:} ${OUTILS_H#*@sha256:} $INREL $INREL_M $INREL_S ${GD#sha256:}" \
      "oci://$REG/$DEPOT_G" "${CB_C2#*@sha256:} ${PIPE_C3#*@sha256:} ${PIPE07D#*@sha256:} ${CB_ANCIEN#*@sha256:} ${PF_ANCIEN#*@sha256:} ${AMORCE#*@sha256:}"
  else echo "ÉCART B-17/B-18 : aucune provenance du PipelineRun à contrôler"; ECARTS=$((ECARTS + 1)); fi
  mesure "B-19 clé des tâches refusée" "$(enveloppes "$PUB" "$DEPOT_N" "$d" "$T/autre.json")" refusée
  mesure "B-20 graine sous $DEPOT_G : couches .att inchangées" "$(couches "$DEPOT_G" "$GD" att)" "$a"
  echo "## B-21 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hn1=$(referrers "$d"); [ "$hn1" != illisible ] && [ "$hn1" -ge $((hn0 + 2)) ] 2> /dev/null && break; sleep 15; done
  echo "horodatage de $d : $hn0 → $hn1 referrer(s) à $(date -u +%TZ)"
  mesure "B-21 referrers de $d avant le PipelineRun" "$hn0" 0
  mesure "B-21 bundles d'horodatage ajoutés" "$([ "$hn1" != illisible ] && echo $((hn1 - hn0)) || echo illisible)" 2
  mesure "B-20 referrers d'horodatage de la graine inchangés" "$(referrers "$GD")" "$hg0"
  x=$(( 180 - ( $(date -u +%s) - fin_s ) ))
  [ "$x" -le 0 ] || { echo "attente de $x s : Grafana relevé au moins 180 s après la fin du PipelineRun (délai d'ingestion)"; sleep "$x"; }
  echo "## B-22 Grafana ($(date -u +%TZ))"
  while read -r p; do
    v=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    echo "Loki, pod $p : $v ligne(s)"
    mesure "B-22 lignes du pod $p dans Loki" "$([ "$v" != illisible ] && [ "$v" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  done < "$T/pods"
  au1=$(audit); ra1=$(ratio)
  echo "audit de Zot ($DEPOT_N, même fenêtre) : $au0 → $au1 ; disque_utilise_ratio : $ra0 → $ra1"
  mesure "B-22 audit de Zot en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] 2> /dev/null && echo oui || echo non)" oui
  mesure "B-22 hausse du disque entre 0,010 et 0,025 (extrapolation)" "$(python3 -I -c 'import sys; a, b = map(float, sys.argv[1:3]); print("oui" if 0.010 <= b - a <= 0.025 else "non (%.4f)" % (b - a))' "$ra0" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## B-23 objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  if [ "$ECARTS" -gt 0 ]; then
    mkdir -p ~/.cache/supply-chain-poc/16/b-pieces
    cp "$T"/log-* "$T"/tr-*.json "$T"/neuve.json "$T"/prov.json "$T"/apres.json "$T"/temoin.json ~/.cache/supply-chain-poc/16/b-pieces/ 2> /dev/null
    echo "pièces gardées pour lecture (écarts) : ~/.cache/supply-chain-poc/16/b-pieces ($(find ~/.cache/supply-chain-poc/16/b-pieces -type f | wc -l) fichiers)"
  fi
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
}

trap nettoyer EXIT
[ "$#" = 1 ] || { echo "usage : $0 sec|build" >&2; exit 2; }
case $1 in sec|build) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
j=$RES/d12-b-$1.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/b -delete
mkdir -p "$T"
{ set -e; trap nettoyer EXIT   # dans le sous-shell du tube : le Zot jetable y est lancé
  echo "# d12-b.sh $1, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_$1"; fin "$1"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | tee "$j"
exit "${PIPESTATUS[0]}"
