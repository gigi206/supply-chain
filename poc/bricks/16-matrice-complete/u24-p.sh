#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon P : artefact de packaging noble et fermeture deb noble (prédictions UP-7 à UP-15 :
# resultats/u24-p-predictions.md, commitées avant la question ; accord « P et banc de D », question du 2026-12-27T12:47:55Z reposée
# ensuite, réponse « 1 » 2026-12-28T16:23:26Z). L'étape sec est u24-p-sec.sh (journal u24-p-sec.log). Dérivé de d12-p.sh (signer,
# publier, fermeture) et de u24-r13-b.sh (VM, Alloy, reprise, gardes).
#   signer       ACCORD, hôte seul : tkn pipeline sign (clé des tâches lue par tkn seul), contrôles, bundle prédit dans un Zot jetable.
#   vm-demarrer  ACCORD : seuils de l'hôte, puis virsh (réseau, VM éteintes parmi les trois) ; attente de 600 s au plus, en lecture.
#   alloy        ACCORD (ssh, sudo sur sc-stockage) : Alloy relancé, événements Kubernetes de nouveau transmis. Arrêt fermé.
#   reprise      ACCORD : OpenBao descellé et contrôlé ; pods de la TSA et de Chains recréés s'il le faut ; témoin ; un passage du
#                CronJob horodatage ; objets, ConfigMap et politique dont P dépend. Arrêt fermé.
#   publier      ACCORD : vrai Zot, poc-ecriture : packaging et bundle sous 16-u24, deux poussées chacun, étiquettes avant et après.
#   fermeture    ACCORD : lectures et témoin de provenance (arrêt fermé), gardes, dry-run, un PipelineRun, comparaison au calcul,
#                provenance, horodatage, Grafana. Après le create, tout est en mesure. Aucun delete.
#   vm-arreter   ACCORD : virsh shutdown des seules VM démarrées par vm-demarrer, jamais destroy ; le réseau reste actif.
#                À jouer après le banc de D (u24-d.sh), même après un échec, une fois les journaux lus.
# Relance (une seule, accord) : si p-16-u24-fermeture-1 existe, fermeture exige RELANCE='raison' et lance -2.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-p.sh <étape>
#   (journal resultats/u24-p-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, KUBECONFIG, auth_zot, bundle, signe, passage_ok
B=$repo/poc/bricks
AA=$h/auto-amorcage
RES=$h/resultats
OUT=$h/u24-p-outils.py
T=$HOME/.cache/supply-chain-poc/16/u24-p
TV=$HOME/.cache/supply-chain-poc/16/u24-p-vm   # marqueur des VM démarrées ; hors de T, effacé à chaque étape
U=$h/ubuntu2404
PKG=$U/packaging
VERROU=$PKG/verrou-deb.txt
COP=$U/pipelines/prefetch-deb-sample-app.yaml
SIGNEE=$U/pipelines/prefetch-deb-sample-app.signee.yaml
SRC_D=$h/debian12/pipelines/prefetch-deb-sample-app.signee.yaml   # témoin : P de Debian 12
TPD=$U/taches/prefetch-deb.signee.yaml
POLITIQUE=$U/politiques/prefetch-deb-noble-sortie.yaml
REDEM=$here/redemarrer.sh
FG=$B/07d-deb-go126/fermeture-go.sh
RB=$B/07d-deb-go126/rejeu-bloc.sh
DG4=$B/07d-deb-go126/deb-go-4.sh
IR_N=$HOME/.cache/supply-chain-poc/16/u24/noble/InRelease
IR_NS=$HOME/.cache/supply-chain-poc/16/u24/noble-security/InRelease
INDEX=main/binary-amd64/Packages.xz,universe/binary-amd64/Packages.xz
CA=$P/ca-poc.crt
PUB=$P/taches.pub
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
ZJPID=""
ETIQ=16-u24
PR='p-16-u24-fermeture-1'
PR_D='p-16-d12-fermeture-1'
DEPOT=builds/fermetures/sample-app-ubuntu2404
DEPOT_D=builds/fermetures/sample-app-deb12
D_PKG_REPO=entrees/sample-app/packaging-deb
D_PIPE=tekton/pipelines/prefetch-deb-sample-app
CREE=1970-01-01T00:00:00Z
NET=supply-chain-poc
VMS="sc-stockage sc-confiance sc-build"
MEM_AUTRES=5500 MEM_MIN=3000   # Mo : autres charges de l'hôte, marge (u24-r13-b.sh)
DISQUE_SEUIL=15360             # Mo libres sur /home
BESOIN_MO=310                  # Mio sur sc-build : deux fois la fermeture (u24-d-predictions.md)
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
une() { # libellé fichier motif-sed : valeur unique extraite, arrêt sinon
  local v; v=$(sed -n "$3" "$2")
  attendu "$1 : une seule valeur" "$(grep -c . <<< "$v")" 1 >&2   # sur stderr : la sortie standard est la valeur
  printf '%s' "$v"
}
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}
sans_ecart() { [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) avant $1 : arrêt fermé" >&2; exit 1; }; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }; echo "accord du propriétaire, recopié : « $ACCORD »"; }
precedent() { # étape… : journal suivi, égal à HEAD et terminé (la ligne de fin n'est écrite que sans écart)
  local x f
  for x in "$@"; do
    f=$RES/u24-p-$x.log
    attendu "étape $x : journal" "$(suivi_git "$f")" "suivi et égal à HEAD"
    attendu "étape $x : ligne de fin" "$(grep -c "^# fin de l'étape $x : " "$f" || true)" 1
  done
}
param() { N=$2 M=$3 yq '.spec.tasks[] | select(.name == strenv(N)) | .params[] | select(.name == strenv(M)) | .value' "$1"; }
verifie() { tkn pipeline verify "$1" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# norme des pipelines (normep de d12-t2.sh) ; stricte : annotation de signature seule retirée
norme() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
  | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)
  | if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'; }
stricte() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end'; }
egal() { cmp -s <("$1" "$2") <("$1" "$3") && echo égal || echo différent; }
zj_ouvrir() { # Zot jetable local, fermé par zj_fermer ou nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/u24-p/zot -delete
  ! curl -q -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -q -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ)"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/u24-p/zot -delete; echo "Zot jetable arrêté et effacé"; }
nettoyer() { [ -z "$ZJPID" ] || zj_fermer > /dev/null; [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-p -delete; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
fichiers_pkg() { (cd "$1" && { find debian -type f; echo verrou-deb.txt; } | sort); }
pousser_pkg() { # dossier cible [options oras…] : digest ; commande de pousser() de deb-go-4.sh (lignes 84 à 90)
  local d=$1 c=$2 fl=() x; shift 2
  while IFS= read -r x; do fl+=("$x:$TYPE_PKG.file"); done < <(fichiers_pkg "$d")
  (cd "$d" && oras push "$@" --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE_PKG" \
    --annotation "org.opencontainers.image.created=$CREE" "$c" "${fl[@]}")
}
empreinte_pkg() { (cd "$1" && fichiers_pkg . | xargs sha256sum | sha256sum | cut -c1-64); }

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  local v x
  echo "## valeurs lues dans les fichiers"
  PD_N=$(une "prefetch-deb noble (u24-t2-bundles-taches.log)" "$RES/u24-t2-bundles-taches.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  PD_D=$(une "prefetch-deb bookworm (d12-t2-bundles-taches.log)" "$RES/d12-t2-bundles-taches.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  PD_TRIX=$(une "prefetch-deb de C2" "$AA/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  PIPE_D=$(une "pipeline de P de Debian 12" "$RES/d12-p-publier.log" 's/^BUNDLE POUSSÉ prefetch-deb-sample-app : //p')
  PIPE_B=$(une "pipeline 16-u24-r13 (témoin de Zot)" "$RES/u24-r13-t2-bundles-pipeline.log" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  PF=$(une "publier-fermeture (PF de fermeture-go.sh)" "$FG" 's/^PF=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PKGGO=$(une "packaging de la 07d (PKGGO de deb-go-4.sh)" "$DG4" 's/^PKGGO=\(sha256:[0-9a-f]\{64\}\) .*/\1/p')
  PKG_D=$(une "packaging de Debian 12" "$RES/d12-p-publier.log" "s#^PACKAGING POUSSÉ : $REG/$D_PKG_REPO@##p")
  TYPE_PKG=$(une "type du packaging (TYPE de deb-go-4.sh)" "$DG4" 's/^TYPE=\(application\/[a-z0-9.-]*\) .*/\1/p')
  FERM_D=$(une "fermeture de Debian 12" "$RES/d12-p-fermeture.log" 's/^OK   P-18 IMAGE_DIGEST = FERMETURE PRÉDITE : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  UID_D=$(une "uid de $PR_D" "$RES/d12-p-fermeture.log" 's/^uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p')
  GRAINE=$(une "graine (c2-taches-pods.log)" "$AA/c2-taches-pods.log" 's/^  graine : //p')
  FP=$(une "fermeture prédite" "$RES/u24-p-sec.log" "s#^FERMETURE PRÉDITE : $REG/$DEPOT@\\(sha256:[0-9a-f]\\{64\\}\\)\$#\\1#p")
  PP=$(une "packaging prédit" "$RES/u24-p-sec.log" "s#^PACKAGING PRÉDIT : $REG/$D_PKG_REPO@\\(sha256:[0-9a-f]\\{64\\}\\)\$#\\1#p")
  OUTILS_H=$(yq '.spec.steps[0].image' "$here/politique/taches/publier-fermeture.signee.yaml")
  AMORCE=$(yq '.spec.steps[0].image' "$TPD")
  INREL_N=$(param "$COP" prefetch-noble inrelease); INREL_NS=$(param "$COP" prefetch-noble inrelease-securite)
  INSTANTANE=$(param "$COP" prefetch-noble instantane); CA_SHA=$(param "$COP" prefetch-noble ca-sha256)
  INREL_D=$(param "$SRC_D" prefetch inrelease); INREL_DS=$(param "$SRC_D" prefetch inrelease-securite)
  for v in PD_N PD_D PD_TRIX PIPE_D PIPE_B PF PKGGO PKG_D TYPE_PKG FERM_D UID_D GRAINE FP PP OUTILS_H AMORCE INREL_N INREL_NS INSTANTANE CA_SHA INREL_D INREL_DS; do
    x=${!v}; [ -n "$x" ] && [ "$x" != null ] || { echo "KO   valeur vide : $v" >&2; exit 1; }
    echo "  $v=$x"
  done
  for v in OUTILS_H AMORCE GRAINE; do attendu "$v épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "${!v}")" 1; done
  attendu "préfixes prédits (fermeture, packaging, prefetch-deb, amorce)" "${FP:7:8} ${PP:7:8} $(sed 's/.*@sha256://' <<< "$PD_N" | cut -c1-8) $(sed 's/.*@sha256://' <<< "$AMORCE" | cut -c1-8)" "b150110f ab1cede7 18d7f11a b7521181"
  attendu "bundles de la pipeline (prefetch-noble, publier)" "$(bref "$COP" prefetch-noble) $(bref "$COP" publier | sed 's/.*@//')" "$PD_N $PF"
}
calcul() { python3 -I "$OUT" verrou "$1" "$2" "$VERROU" "$INDEX" "noble=$IR_N" "noble-security=$IR_NS"; }   # manifeste couches : digest en sortie
rendu_pr() { # bundle : PipelineRun rendu par pr_json de fermeture-go.sh (extrait tel quel), comparé au rendu de Debian 12
  local x
  python3 -I - "$FG" "$T/pr_json.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
  attendu "pr_json extrait de fermeture-go.sh (lignes)" "$(grep -c . "$T/pr_json.sh")" 9
  for x in "neuf:$PR:$1" "d12:$PR_D:$PIPE_D"; do
    ( n=${x%%:*}; r=${x#*:}; T=$T/$n; mkdir -p "$T"; . "$T/../pr_json.sh"; echo "${r#*:}" > "$T/pipeline.ref"; pr_json "${r%%:*}" )
  done
  cp "$T/neuf/pr-$PR.json" "$T/pr.json"
  attendu "UP-6 chemins qui diffèrent entre le rendu de Debian 12 et celui de P" "$(python3 -I - "$T/d12/pr-$PR_D.json" "$T/pr.json" <<'PY'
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
  attendu "UP-6 bundle et nom du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $1"
}

etape_signer() {
  local s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  attendu "étape sec : journal et ligne de fin" "$(suivi_git "$RES/u24-p-sec.log") $(grep -c "^# fin de l'étape sec : " "$RES/u24-p-sec.log" || true)" "suivi et égal à HEAD 1"
  valeurs
  attendu "copie de la pipeline" "$(suivi_git "$COP")" "suivi et égal à HEAD"
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  zj_ouvrir   # avant la signature : un arrêt ici ne coûte aucune signature
  attendu "UP-7 témoin : pipeline signée de Debian 12 redonnée dans le Zot jetable" "$(zj_digest "$SRC_D" "$D_PIPE" temoin)" "${PIPE_D#*@}"
  if [ -s "$SIGNEE" ]; then   # reprise : la signature n'est jamais refaite, ses contrôles sont rejoués
    echo "UP-7 prefetch-deb-sample-app (noble) : signature REPRISE (non refaite) du $(date -u -r "$SIGNEE" +%FT%TZ), sha256 $(sha "$SIGNEE")"
  else
    s=$T/signee.yaml
    timeout 120 tkn pipeline sign "$COP" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn pipeline sign" >&2; exit 1; }
    echo "UP-7 prefetch-deb-sample-app (noble) : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    attendu "UP-7 signature vérifiée par la clé publique des tâches (avant écriture)" "$(verifie "$s")" acceptée
    cp "$s" "$SIGNEE"   # écrit dès sa vérification : un arrêt plus loin ne perd pas la signature
    attendu "UP-7 fichier signé écrit sous ubuntu2404/pipelines/" "$(cmp -s "$s" "$SIGNEE" && echo oui)" oui
  fi
  attendu "UP-7 signature vérifiée par la clé publique des tâches" "$(verifie "$SIGNEE")" acceptée
  sed '0,/^        [0-9a-f]\{64\} /s//        '"$(printf '0%.0s' {1..64})"' /' "$SIGNEE" > "$T/alteree.yaml"
  attendu "UP-7 la copie altérée diffère" "$(cmp -s "$SIGNEE" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "UP-7 copie altérée (première ligne de liste) refusée" "$(verifie "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "UP-7 contenu signé = copie (norme des pipelines)" "$(egal norme "$SIGNEE" "$COP")" égal
  echo "relevé (non compté) UP-7, comparaison stricte (annotation seule retirée) : $(egal stricte "$SIGNEE" "$COP")"
  a=$(zj_digest "$SIGNEE" "$D_PIPE" a); b=$(zj_digest "$SIGNEE" "$D_PIPE" b)
  attendu "UP-7 deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
  echo "BUNDLE PRÉDIT prefetch-deb-sample-app : $REG/$D_PIPE@$a"
  zj_fermer
  echo "ubuntu2404/pipelines/prefetch-deb-sample-app.signee.yaml : sha256 $(sha "$SIGNEE")"
  sans_ecart "la fin"
}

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
  else echo "KO   .$3 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
enveloppes() { # clé dépôt@digest fichier : énoncés vérifiés (un JSON par ligne) ; nombre en sortie
  if anon cosign verify-attestation --key "$1" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG_HOTE/$2" > "$T/att.json" 2> "$T/cosign.err"; then
    jq -c '.payload | @base64d | fromjson' "$T/att.json" > "$3"; grep -c . "$3"
  else : > "$3"; echo refusée; fi
}
referrers() { # digest : bundles d'horodatage (referrers, anonyme)
  curl -fsS --noproxy '*' --max-time 30 --cacert "$CA" "https://$REG_HOTE/v2/horodatage/bundles/referrers/$1" 2> /dev/null \
    | jq -e '.manifests | if type == "array" then length else error("sans tableau") end' 2> /dev/null || echo illisible
}
etiquettes() { # dépôt fichier : « étiquette digest » triées (anonyme) ; vide si le dépôt n'existe pas
  local e
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if e=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane ls "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then
    for x in $e; do echo "$x $(present "$1:$x")"; done | sort > "$2"
  elif grep -q NAME_UNKNOWN "$T/crane.err"; then : > "$2"
  else echo "KO   étiquettes de $1 : lecture NON CONCLUANTE" >&2; exit 1; fi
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
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
audit() { nombre loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT\" [$(( $(date -u +%s) - DEBUT_FENETRE ))s]))"; }

# --- VM (accord) ---
v() { virsh -c qemu:///system "$@" < /dev/null; }
vm_active() { # lecture de virsh en échec : arrêt, jamais « éteinte »
  local l; l=$(v list --name) || { echo "KO   virsh list illisible" >&2; exit 1; }
  grep -xF "$1" <<< "$l" > /dev/null
}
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
  accord; precedent signer
  [ ! -e "$TV" ] || { echo "KO   16/u24-p-vm existe déjà : VM déjà démarrées une fois par ce script (une reprise est une nouvelle question)" >&2; exit 1; }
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
    if [[ " $a " == *" $x "* ]]; then
      ! vm_active "$x" || { echo "KO   $x allumée depuis la première lecture, pas par ce script : arrêt" >&2; exit 1; }
      echo "$x" >> "$TV/vm-demarrees"   # avant le démarrage : une coupure ici laisse la VM à arrêter
      v start "$x" > /dev/null || {
        ! vm_active "$x" || { grep -vxF "$x" "$TV/vm-demarrees" > "$TV/marque" || true; mv "$TV/marque" "$TV/vm-demarrees"; echo "$x : active malgré l'échec du démarrage, retirée des VM à arrêter" >&2; }
        echo "KO   virsh start $x" >&2; exit 1; }
      echo "$x : démarrée à $(date -u +%FT%TZ)"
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
  echo "OK   API, trois nœuds, webhooks de Tekton et de Kyverno, Zot, disque et Loki répondent : $((SECONDS - t0)) s"
  echo "après : $(etat_vm)"
}
etape_vm_arreter() {
  local x t0 l
  accord
  [ -e "$TV/vm-demarrees" ] || { echo "KO   16/u24-p-vm/vm-demarrees absent : aucune VM démarrée par ce script" >&2; exit 1; }
  l=$(paste -sd' ' "$TV/vm-demarrees")
  echo "avant : $(etat_vm)"
  echo "VM démarrées par vm-demarrer, seules arrêtées : ${l:-aucune}"
  t0=$SECONDS
  for x in $l; do if vm_active "$x"; then v shutdown "$x" > /dev/null && echo "$x : arrêt demandé à $(date -u +%FT%TZ)" || echo "W: $x : demande d'arrêt refusée"; else echo "$x : déjà éteinte"; fi; done
  for x in $l; do
    while vm_active "$x" && [ $((SECONDS - t0)) -lt 600 ]; do sleep 3; done
    mesure "$x" "$(vm_active "$x" && echo "encore allumée après $((SECONDS - t0)) s (rien de forcé)" || echo éteinte)" éteinte
  done
  echo "après : $(etat_vm) ; $((SECONDS - t0)) s"
  sans_ecart "la fin"
  mv "$TV/vm-demarrees" "$TV/vm-arretees-$(date -u +%Y%m%dT%H%M%SZ)"   # consommée : rejouer l'étape n'arrête plus rien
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
  accord; precedent signer vm-demarrer alloy
  valeurs
  export RESULTATS=$RES/u24-p-reprise
  [ ! -e "$RESULTATS" ] || { echo "KO   $RESULTATS existe déjà : rien n'est écrasé" >&2; exit 1; }
  mkdir -p "$RESULTATS"
  echo "## OpenBao, TSA, Chains"
  o=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")')
  tsa=$(prets tsa "$SEL_TSA"); ch=$(prets tekton-chains "$SEL_CHAINS")
  echo "avant : openbao-0 Ready=$o (sonde : bao status, prêt = descellé) ; TSA $tsa ; Chains $ch"
  d=$(date -u +%FT%TZ)
  mise run confiance:openbao -- deverrouiller controle
  if [ "$o" != True ] || [ "${tsa%% *}" != 1/1 ] || [ "${ch%% *}" != 1/1 ]; then
    recreer tsa "$SEL_TSA" timestamp-authority
    recreer tekton-chains "$SEL_CHAINS" tekton-chains-controller
    tsa=$(prets tsa "$SEL_TSA"); ch=$(prets tekton-chains "$SEL_CHAINS")
    attendu "pods de la TSA et de Chains nés après le descellement ($d)" "$([[ ! ${tsa#* } < $d && ! ${ch#* } < $d ]] && echo oui || echo non)" oui
  else echo "OpenBao trouvé descellé, TSA et Chains prêtes : pods laissés"; fi
  ob=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")')
  for _ in $(seq 15); do [ "$ob" = True ] && break; sleep 2; ob=$(kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")'); done
  attendu "openbao-0 prêt" "$ob" True
  attendu "TSA et Chains prêtes" "${tsa%% *} ${ch%% *}" "1/1 1/1"
  mise run confiance:tsa -- temoin
  attendu "témoin de la TSA : lignes OK du journal, sans KO" "$(grep -c '^OK ' "$RESULTATS/tsa-temoin.log" || true) $(grep -c '^KO' "$RESULTATS/tsa-temoin.log" || true)" "4 0"
  attendu "empreinte de la clé chains relue" "$(grep -c 'clé publique identique (empreinte 815d0fbe' "$RESULTATS/openbao-controle.log" || true)" 1
  echo "## un passage du CronJob horodatage après la reprise"
  t=$(date -u +%FT%TZ); passage_ok horodatage horodatage "$t"
  echo "## objets, ConfigMap et politique de noble"
  attendu "tekton/tasks/prefetch-deb:16-u24" "$(present tekton/tasks/prefetch-deb:16-u24)" "${PD_N#*@}"
  attendu "publier-fermeture servie par digest" "$(present "tekton/tasks/publier-fermeture@$PF")" "$PF"
  attendu "amorce noble servie par digest" "$(present "${AMORCE#"$REG"/}")" "${AMORCE#*@}"
  attendu "outils-horodatage servie par digest" "$(present "${OUTILS_H#"$REG"/}")" "${OUTILS_H#*@}"
  attendu "ConfigMap ca-snapshot-ubuntu" "$(kc get configmap -n "$NS" ca-snapshot-ubuntu -o json | jq -j '.data["ca-certificates.crt"]' | sha256sum | cut -c1-64)" "$CA_SHA"
  while read -r n x; do
    kc get ciliumnetworkpolicy -n "$NS" "$n" -o json > "$T/pol-lue.json"; yq -o=json '.' "$x" > "$T/pol-depot.json"
    echo "relevé (non compté) : différences entre les spec entières de $n"; diff <(jq -S .spec "$T/pol-depot.json") <(jq -S .spec "$T/pol-lue.json") | sed 's/^/     /' || true
    attendu "politique $n (sélecteur, CIDR, ports) = dépôt" "$(jq -Sc "$PROJ" "$T/pol-lue.json")" "$(jq -Sc "$PROJ" "$T/pol-depot.json")"
  done <<< "prefetch-deb-noble-sortie $POLITIQUE"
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
  accord; precedent signer vm-demarrer
  sed -n '/^# debut-b1$/,/^# fin-b1$/p' "$REDEM" > "$T/alloy.sh"
  attendu "redemarrer.sh" "$(suivi_git "$REDEM")" "suivi et égal à HEAD"
  attendu "fonctions extraites de redemarrer.sh" "$(grep -c -E '^alloy_(debut|evenements)\(\) ' "$T/alloy.sh")" 2
  . "$T/alloy.sh"
  d=$(date -u +%s)
  if alloy_evenements; then n=oui; else n=non; fi
  attendu "Alloy relancé, événements transmis, observateur sans erreur" "$n" oui
  for _ in $(seq 18); do n=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"}[$(( $(date -u +%s) - d + 5 ))s]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] && break; sleep 10; done
  attendu "lignes d'événements lues dans Loki par Grafana ($n)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  sans_ecart "la fin"
}

# --- publier (accord) ---
etape_publier() {
  local dpkg bp d1 d2 e
  accord
  precedent signer vm-demarrer alloy reprise
  valeurs
  attendu "fichier signé" "$(suivi_git "$SIGNEE")" "suivi et égal à HEAD"
  dpkg=$PP
  bp=$(une "BUNDLE PRÉDIT" "$RES/u24-p-signer.log" "s#^BUNDLE PRÉDIT prefetch-deb-sample-app : $REG/$D_PIPE@\\(sha256:[0-9a-f]\\{64\\}\\)\$#\\1#p")
  attendu "signature du fichier signé" "$(verifie "$SIGNEE")" acceptée
  mkdir -p "$T/l"
  attendu "packaging recalculé (layout local) = digest prédit" "$(pousser_pkg "$PKG" "$T/l/r:s4c" --oci-layout)" "$dpkg"
  zj_ouvrir
  attendu "bundle recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$SIGNEE" "$D_PIPE" c)" "$bp"
  zj_fermer
  echo "## UP-8 avant (lectures anonymes)"
  etiquettes "$D_PKG_REPO" "$T/pkg-avant"; etiquettes "$D_PIPE" "$T/pipe-avant"
  sed "s#^#  $D_PKG_REPO : #" "$T/pkg-avant"; sed "s#^#  $D_PIPE : #" "$T/pipe-avant"
  attendu "UP-8 $D_PKG_REPO:$ETIQ absente" "$(grep -c "^$ETIQ " "$T/pkg-avant" || true)" 0
  attendu "UP-8 $D_PIPE:$ETIQ absente" "$(grep -c "^$ETIQ " "$T/pipe-avant" || true)" 0
  mesure "UP-8 $D_PKG_REPO:07d-4" "$(awk '$1 == "07d-4" {print $2}' "$T/pkg-avant")" "$PKGGO"
  mesure "UP-8 $D_PKG_REPO:16-d12" "$(awk '$1 == "16-d12" {print $2}' "$T/pkg-avant")" "$PKG_D"
  mesure "UP-8 $D_PIPE:16-d12" "$(awk '$1 == "16-d12" {print $2}' "$T/pipe-avant")" "${PIPE_D#*@}"
  [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) avant les poussées : arrêt fermé, décision du propriétaire" >&2; exit 1; }
  echo "## UP-8 poussées par poc-ecriture (TZ=$TZ)"
  (umask 077 && mkdir -p "$T/auth/docker")
  auth_zot "$T/auth/docker/config.json"
  d1=$(pousser_pkg "$PKG" "$REG_HOTE/$D_PKG_REPO:$ETIQ" --ca-file "$CA" --registry-config "$T/auth/docker/config.json")
  attendu "UP-8 packaging : première poussée = digest prédit (arrêt fermé sinon)" "$d1" "$dpkg"
  d2=$(pousser_pkg "$PKG" "$REG_HOTE/$D_PKG_REPO:$ETIQ" --ca-file "$CA" --registry-config "$T/auth/docker/config.json")
  mesure "UP-8 packaging : seconde poussée, même digest" "$d2" "$d1"
  echo "PACKAGING POUSSÉ : $REG/$D_PKG_REPO@$d1"
  d1=$(bundle "$SIGNEE" "$D_PIPE" "$ETIQ")
  attendu "UP-8 bundle : première poussée = digest prédit (arrêt fermé sinon)" "$d1" "$bp"
  d2=$(bundle "$SIGNEE" "$D_PIPE" "$ETIQ")
  mesure "UP-8 bundle : seconde poussée, même digest" "$d2" "$d1"
  echo "BUNDLE POUSSÉ prefetch-deb-sample-app : $REG/$D_PIPE@$d1"
  find ~/.cache/supply-chain-poc/16/u24-p/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
  echo "## UP-8 packaging relu par digest (anonyme)"
  mkdir -p "$T/tire" "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  (cd "$T/tire" && oras pull --no-tty --ca-file "$CA" --registry-config "$T/anonyme/config.json" "$REG_HOTE/$D_PKG_REPO@$dpkg" > /dev/null)
  mesure "UP-8 fichiers tirés = fichiers du dépôt" "$(empreinte_pkg "$T/tire")" "$(empreinte_pkg "$PKG")"
  echo "## UP-8 après (lectures anonymes)"
  etiquettes "$D_PKG_REPO" "$T/pkg-apres"; etiquettes "$D_PIPE" "$T/pipe-apres"
  for e in pkg pipe; do
    { cat "$T/$e-avant"; echo "$ETIQ $([ $e = pkg ] && echo "$dpkg" || echo "$bp")"; } | sort > "$T/$e-attendu"
    mesure "UP-8 étiquettes de ${e/pkg/$D_PKG_REPO} = avant + $ETIQ" "$(cmp -s "$T/$e-attendu" "$T/$e-apres" && echo égal || echo différent)" égal
  done
  mesure "UP-8 taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml "$RB" && echo inchangés || echo modifiés)" inchangés
  echo "aucun appel au cluster dans cette étape"
  sans_ecart "la fin"
}

# --- fermeture (accord) ---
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
  for i in "$AMORCE" "$OUTILS_H"; do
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
controle_prov() { # mode fichier dépôt digest pipeline prefetch-deb « inrelease… » « absents… » image-de-prefetch
  local m=$1 f=$2 v
  "$m" "UP-14 sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$f")" "$REG/$3@$4"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | select((.name // "") | startswith("pipelineTask")) | (.content // empty) | @base64d | fromjson
    | "\(.metadata.labels["tekton.dev/task"] // ([.spec.taskRef.params[]? | select(.name == "name") | .value] | join(",")))|\([.spec.taskRef.params[]? | select(.name == "bundle") | .value] | join(","))|\([.status.results[]? | select(.name == "IMAGE_URL" or .name == "IMAGE_DIGEST") | .name + "=" + .value] | sort | join(","))"' "$f" 2> /dev/null | sort > "$T/taches"
  sed 's/^/     tâche : /' "$T/taches" | cut -c1-260
  "$m" "UP-14 tâches de la provenance" "$(cut -d'|' -f1 "$T/taches" | paste -sd' ')" "prefetch-deb publier-fermeture"
  "$m" "UP-14 publier-fermeture : IMAGE_DIGEST et IMAGE_URL" "$(grep '^publier-fermeture|' "$T/taches" | cut -d'|' -f3)" "IMAGE_DIGEST=$4,IMAGE_URL=$REG/$3"
  "$m" "UP-14 prefetch-deb : bundle" "$(grep '^prefetch-deb|' "$T/taches" | cut -d'|' -f2)" "$6"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | "  \(.name // "-") \(.uri) \(.digest | to_entries | map(.key + ":" + .value) | join(","))"' "$f" | cut -c1-200
  for v in "${5#*@sha256:}" "${6#*@sha256:}" "${9#*@sha256:}" "${PF#sha256:}" "${OUTILS_H#*@sha256:}" $7; do
    "$m" "UP-14 dépendance résolue ${v:0:8}" "$(jq --arg d "$v" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d)] | length > 0' "$f")" true
  done
  echo "relevé (non compté) : nom sous lequel l'image de prefetch-deb est citée : $(jq -r --arg d "${9#*@sha256:}" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d) | .uri] | unique | join(" ")' "$f")"
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null; } > "$T/texte"
  for v in $8; do
    "$m" "UP-14 occurrences de ${v:0:8} (énoncé et contenus décodés)" "$(grep -o "$v" "$T/texte" | grep -c . || true)" 0
  done
}
etape_fermeture() {
  local j t0 bp fp fd f s0 uid r t p tache img d n0 au0 au1 ra0 ra1 hb0 hb1 c v x fin_s
  accord
  precedent signer vm-demarrer alloy reprise publier
  x=$(kc get pipelinerun -n "$NS" p-16-u24-fermeture-1 p-16-u24-fermeture-2 --ignore-not-found -o name)   # lecture en échec : arrêt (set -e)
  echo "PipelineRuns de P déjà créés : ${x:-aucun}"
  if [ -n "$x" ]; then
    attendu "relance : p-16-u24-fermeture-1 seul créé jusqu'ici" "$x" pipelinerun.tekton.dev/p-16-u24-fermeture-1
    [ -n "${RELANCE:-}" ] || { echo "KO   relance sans raison (RELANCE='…')" >&2; exit 1; }
    attendu "relance : premier essai terminé en échec" "$(kc get pipelinerun -n "$NS" p-16-u24-fermeture-1 -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')" False
    attendu "relance : prefetch-noble seul en échec" "$(kc get taskrun -n "$NS" -l tekton.dev/pipelineRun=p-16-u24-fermeture-1 -o json | jq -r '[.items[] | select(.status.conditions[0].status == "False") | .metadata.labels["tekton.dev/pipelineTask"]] | join(" ")')" prefetch-noble
    kc logs -n "$NS" "$(kc get taskrun -n "$NS" -l tekton.dev/pipelineRun=p-16-u24-fermeture-1,tekton.dev/pipelineTask=prefetch-noble -o jsonpath='{.items[0].status.podName}')" --all-containers > "$T/echec-1"
    attendu "relance : échec de téléchargement ou de DNS au journal du premier essai" "$(grep -cE 'téléchargement refusé : |Temporary failure resolving|Could not resolve' "$T/echec-1" | awk '{print ($1 > 0) ? "oui" : "non"}')" oui
    attendu "relance : ni somme, ni taille, ni signature en cause" "$(grep -ciE 'sha256 différent|taille différente|hash sum mismatch|unexpected size|lot de certificats absent' "$T/echec-1" || true)" 0
    PR='p-16-u24-fermeture-2'; echo "relance (une seule comprise dans l'accord), raison : $RELANCE"
  fi
  valeurs
  bp=$(une "BUNDLE POUSSÉ" "$RES/u24-p-publier.log" 's/^BUNDLE POUSSÉ prefetch-deb-sample-app : //p')
  fp=$FP
  attendu "fermeture recalculée = FERMETURE PRÉDITE du journal de sec" "$(calcul "$T/calcul.json" "$T/calcul.couches")" "$fp"
  rendu_pr "$bp"
  DEBUT_FENETRE=$(( $(date -u +%s) - 300 ))
  echo "## UP-8 avant (lectures)"
  attendu "UP-8 $PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  attendu "UP-8 $DEPOT@${fp:7:8} absent (anonyme)" "$(present "$DEPOT@$fp")" absent
  attendu "UP-8 bundle de la pipeline servi" "$(present "$D_PIPE:$ETIQ")" "${bp#*@}"
  attendu "UP-8 .att de la fermeture prédite" "$(couches "$DEPOT" "$fp" att)" 0
  s0=$(couches "$DEPOT" "$fp" sig)
  hb0=$(referrers "$fp"); au0=$(audit); ra0=$(ratio)
  [ "$hb0" != illisible ] || { echo "horodatage avant : referrers illisibles pour un sujet encore absent, comptés 0"; hb0=0; }
  echo "horodatage avant : $hb0 referrer(s) ; audit de Zot ($DEPOT, fenêtre depuis $(date -u -d @"$DEBUT_FENETRE" +%TZ)) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hb0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  attendu "disque_utilise_ratio lu et positif" "$(python3 -I -c 'import sys; print("oui" if float(sys.argv[1]) > 0 else "non")' "$ra0")" oui
  attendu "disque_utilise_ratio sous 0,80" "$(python3 -I -c 'import sys; print("oui" if float(sys.argv[1]) < 0.80 else "non")' "$ra0")" oui
  echo "## témoin : contrôles de UP-14 joués sur la provenance de $PR_D (valeurs de Debian 12, arrêt fermé)"
  attendu "témoin : enveloppes de Debian 12 lues" "$([ "$(enveloppes "$CLE_CHAINS" "$DEPOT_D@$FERM_D" "$T/d12.json")" != refusée ] && echo oui)" oui
  jq -c --arg u "$UID_D" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/d12.json" | head -1 > "$T/temoin.json"
  attendu "témoin : provenance de $PR_D" "$(grep -c . "$T/temoin.json")" 1
  controle_prov attendu "$T/temoin.json" "$DEPOT_D" "$FERM_D" "$PIPE_D" "$PD_D" "$INREL_D $INREL_DS" "${PD_N#*@sha256:} $INREL_N $INREL_NS ${AMORCE#*@sha256:}" "$GRAINE"
  echo "## UP-8 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "UP-8 dry-run serveur" "$r" admis
  echo "## gardes, juste avant le lancement"
  disque_build
  for _ in $(seq 60); do j=$(jeunesse); [ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && break; sleep 10; done
  attendu "sc-build, son agent Cilium et CoreDNS prêts depuis 300 s au moins ($j s)" "$([ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && echo oui || echo non)" oui
  t0=$SECONDS   # mémoire de l'hôte : 30 min d'attente au plus, seuil inchangé
  while ! ( seuils 0 ) > "$T/seuils.out" 2>&1; do [ $((SECONDS - t0)) -lt 1800 ] || break; sleep 30; done
  echo "attente de la mémoire : $((SECONDS - t0)) s"
  seuils 0
  sans_ecart "le PipelineRun"
  echo "## PipelineRun"
  kc create -f "$T/pr.json" > /dev/null
  set +e   # après le create, plus rien n'arrête le script : tout est en mesure
  echo "$PR créé à $(date -u +%TZ) ($bp)"
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}')
  echo "uid du PipelineRun : $uid"
  r=$(fin_pr)
  fin_s=$(date -u +%s)
  echo "fin à $(date -u +%TZ) : $r"
  mesure "UP-9 $PR réussi" "$r" "True|Succeeded"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "UP-9 durée sous 360 s ($d s)" "$([ "$d" -lt 360 ] 2> /dev/null && echo oui || echo non)" oui
  mesure "UP-10 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 2
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    p=$(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.podName}')
    kc get pod -n "$NS" "$p" -o json > "$T/pod.json"
    tache=$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod.json")
    img=$(jq -r '[.spec.containers[] | select(.name | startswith("step-")) | .image] | join(" ")' "$T/pod.json")
    echo "### TaskRun $t ($(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.conditions[0].reason}')), pod $p sur $(jq -r '.spec.nodeName' "$T/pod.json"), runtimeClassName « $(jq -r '.spec.runtimeClassName // ""' "$T/pod.json") », tekton.dev/task=$tache"
    echo "     image : $img"
    kc logs -n "$NS" "$p" --all-containers 2>&1 | grep -viE 'jeton|token' > "$T/log-$tache" || true
    grep -vE '^\s*$' "$T/log-$tache" | grep -vE 'INFO (Downloading|Retrieving)' | tail -n 10 | cut -c1-220 | sed 's/^/     /'
    mesure "UP-10 $tache : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod.json")" "sc-build|"
    echo "$p" >> "$T/pods"
    case $tache in
      prefetch-deb) mesure "UP-10 prefetch-deb : image de l'étape = amorce noble" "$img" "$AMORCE"
        mesure "UP-10 prefetch-deb : label pipelineTask" "$(jq -r '.metadata.labels["tekton.dev/pipelineTask"] // "-"' "$T/pod.json")" prefetch-noble
        mesure "UP-11 uid, instantané et lot de certificats" "$(grep -c "uid=65532 .*instantané $INSTANTANE ; lot de certificats sha256 $CA_SHA\$" "$T/log-$tache" || true)" 1
        mesure "UP-11 apt" "$(grep -o 'apt [0-9.]* (amd64)' "$T/log-$tache" | head -1)" "apt 2.8.4 (amd64)"
        for x in noble noble-security; do
          while read -r c v n; do
            mesure "UP-11 index $x/${n#miroir/dists/$x/}" "$(grep -c "^index $x/${n#miroir/dists/$x/} : sha256 $c, $v octets (InRelease)\$" "$T/log-$tache" || true)" 1
          done < <(awk -v s="miroir/dists/$x/" 'index($1, s) == 1 && $1 !~ /by-hash|InRelease$/ {print $2, $3, $1}' "$T/calcul.couches")
        done
        mesure "UP-11 miroir" "$(grep -o 'miroir : [0-9]* paquets, [0-9]* octets' "$T/log-$tache" | head -1)" "miroir : 152 paquets, 119185640 octets" ;;
      publier-fermeture) mesure "UP-10 publier-fermeture : image de l'étape" "$img" "$OUTILS_H"
        mesure "UP-12 couches publiées (journal de publier)" "$(grep -o '([0-9]* couches, relue en lecture anonyme)' "$T/log-$tache" | head -1)" "(162 couches, relue en lecture anonyme)" ;;
      *) mesure "UP-10 étiquette tekton.dev/task attendue" "$tache" "prefetch-deb ou publier-fermeture" ;;
    esac
  done
  mesure "UP-10 pods de tâches lus (prefetch-deb et publier-fermeture)" "$(grep -c . "$T/pods" 2> /dev/null || true)" 2
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
  mesure "UP-12 IMAGE_DIGEST = FERMETURE PRÉDITE" "$d" "$fp"
  fd=${d:-$fp}   # UP-13 à UP-15 portent sur le digest publié s'il diffère du prédit
  [ "$fd" = "$fp" ] || echo "UP-13 à UP-15 lus sur le digest publié $fd"
  if anon crane manifest "$REG_HOTE/$DEPOT@$d" > "$T/publie.json" 2> "$T/crane.err"; then
    jq -r '.layers[] | "\(.annotations["org.opencontainers.image.title"]) \(.digest | ltrimstr("sha256:")) \(.size)"' "$T/publie.json" > "$T/publie.couches"
    mesure "UP-12 couches du manifeste publié" "$(grep -c . "$T/publie.couches")" 162
    mesure "UP-12 couches publiées = couches calculées (titre, sha256, taille)" "$(cmp -s "$T/publie.couches" "$T/calcul.couches" && echo égal || echo différent)" égal
    cmp -s "$T/publie.couches" "$T/calcul.couches" || diff "$T/calcul.couches" "$T/publie.couches" | head -n 10 | sed 's/^/     /'
  else mesure "UP-12 manifeste publié lu (anonyme)" non oui; fi
  mesure "UP-13 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do mesure "UP-13 TaskRun $t signé par Chains" "$(signe taskrun "$t")" true; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod.json")
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  for _ in $(seq 12); do [ "$(couches "$DEPOT" "$fd" att)" -ge 2 ] 2> /dev/null && break; sleep 5; done
  mesure "UP-13 couches .att" "$(couches "$DEPOT" "$fd" att)" 2
  mesure "UP-13 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT@$fd" "$T/apres.json")" 2
  echo "couches .sig : $s0 → $(couches "$DEPOT" "$fd" sig) (non prédit)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "UP-13 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "UP-14 predicateType, buildType, builder.id = ceux du témoin" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/temoin.json")"
    controle_prov mesure "$T/neuve.json" "$DEPOT" "$fd" "$bp" "$PD_N" "$INREL_N $INREL_NS" \
      "${PD_D#*@sha256:} ${PD_TRIX#*@sha256:} ${PIPE_D#*@sha256:} $INREL_D $INREL_DS ${GRAINE#*@sha256:}" "$AMORCE"
  fi
  mesure "UP-13 clé des tâches refusée" "$(enveloppes "$PUB" "$DEPOT@$fd" "$T/autre.json")" refusée
  echo "## UP-15 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hb1=$(referrers "$fd"); [ "$hb1" != illisible ] && [ "$hb1" -ge $((hb0 + 2)) ] && break; sleep 15; done
  echo "horodatage : $hb0 → $hb1 referrer(s) à $(date -u +%TZ)"
  mesure "UP-15 bundles d'horodatage ajoutés" "$([ "$hb1" != illisible ] && echo $((hb1 - hb0)) || echo illisible)" 2
  echo "## UP-15 Grafana (au moins 180 s après la fin du PipelineRun : délai d'ingestion)"
  while [ $(( $(date -u +%s) - fin_s )) -lt 180 ]; do sleep 10; done
  echo "relevé à $(date -u +%TZ)"
  while read -r p; do
    n0=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    echo "Loki, pod $p : $n0 ligne(s)"
    mesure "UP-15 lignes du pod $p dans Loki" "$([ "$n0" != illisible ] && [ "$n0" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  done < "$T/pods"
  n0=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"} |= \"$PR\" [1h]))")
  mesure "UP-15 événements Kubernetes du run dans Loki ($n0 lignes)" "$([ "$n0" != illisible ] && [ "$n0" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  au1=$(audit); ra1=$(ratio)
  echo "audit de Zot ($DEPOT, même fenêtre) : $au0 → $au1 ; disque_utilise_ratio : $ra0 → $ra1"
  mesure "UP-15 audit de Zot en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] 2> /dev/null && echo oui || echo non)" oui
  mesure "UP-15 hausse du disque sous 0,005" "$(python3 -I -c 'import sys; a, b = sys.argv[1:3]; print("oui" if float(b) - float(a) < 0.005 else "non")' "$ra0" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## fin, objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  mesure "fin, taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml "$RB" && echo inchangés || echo modifiés)" inchangés
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
}

e=${1:-}
case $e in signer|vm-demarrer|alloy|reprise|publier|fermeture|vm-arreter) ;; *) echo "usage : $0 signer|vm-demarrer|alloy|reprise|publier|fermeture|vm-arreter" >&2; exit 2 ;; esac
j=$RES/u24-p-$e.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
exec 9> "$HOME/.cache/supply-chain-poc/16/u24-p-d.verrou"   # une seule étape à la fois, P et D confondus
flock -n 9 || { echo "KO   une autre étape de u24-p.sh ou de u24-d.sh tourne : rien n'est touché" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-p -delete
mkdir -p "$T/anonyme"; echo '{}' > "$T/anonyme/config.json"
{ set -e; trap nettoyer EXIT   # dans le sous-shell du tube : le Zot jetable y est lancé
  echo "# u24-p.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), outil $(sha256sum < "$OUT" | cut -c1-16)"
  "etape_${e//-/_}"; fin "$e"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | sed -u "s#${REG_HOTE%:*}#[adresse du registre]#g" \
  | sed -u -E 's#192\.168\.[0-9]+\.[0-9]+#[adresse privée]#g' | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
