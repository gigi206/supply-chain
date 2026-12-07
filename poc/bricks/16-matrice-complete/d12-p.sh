#!/usr/bin/env bash
# Brique 16, Debian 12, jalon P : artefact de packaging bookworm et fermeture deb bookworm (prédictions P-1 à P-25 :
# resultats/d12-p-predictions.md, commitées avant la question ; accord « Tout lancer (Reco.) », 2026-12-07T21:32:06Z).
#   sec        hôte seul : packaging (P-1), témoin du packaging de la 07d (P-2), packaging bookworm en deux layouts (P-3),
#              copie de la pipeline (P-4), forme du manifeste sur l'oras de l'hôte (P-5a), témoin du calcul sur trixie (P-5 ;
#              en échec : lecture anonyme du manifeste de e47f8719, diff, arrêt), fermeture bookworm calculée (P-6),
#              PipelineRun rendu (P-7). Aucun appel au cluster ; vrai Zot lu seulement dans la branche d'échec de P-5.
#   signer     ACCORD='…' : tkn pipeline sign (clé des tâches lue par tkn seul), contrôles (P-8), bundle prédit dans un Zot
#              jetable (P-9), fichier signé écrit sous debian12/pipelines/
#   publier    ACCORD='…' : vrai Zot, poc-ecriture : étiquettes lues avant (P-10), packaging (P-11) et bundle (P-12) sous 16-d12,
#              deux poussées chacun, étiquettes relues après (P-13)
#   fermeture  ACCORD='…' : lectures avant (P-14), dry-run serveur, create du PipelineRun p-16-d12-fermeture-1, attente, get et
#              logs (P-15 à P-19), lectures après (P-20 à P-25). Aucun delete, aucun Event lu.
# Chaque étape exige le journal des précédentes suivi par git, égal à HEAD et terminé.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/d12-p.sh <étape>
#   (journal resultats/d12-p-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61), comme en C2, C3 et T
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, auth_zot, bundle, signe
B=$repo/poc/bricks
AA=$h/auto-amorcage
RES=$h/resultats
OUT=$h/d12-p-outils.py
T=$HOME/.cache/supply-chain-poc/16/p
PKG=$h/debian12/packaging
PKG07=$B/07d-deb-go126/packaging
VERROU=$h/debian12/verrou-deb.txt
COP=$h/debian12/pipelines/prefetch-deb-sample-app.yaml
SIGNEE=$h/debian12/pipelines/prefetch-deb-sample-app.signee.yaml
SRC_C3=$AA/pipelines/prefetch-deb-sample-app.signee.yaml
PI_BOOK=$h/debian12/pipelines/builder-sbuild.yaml   # lu par param() dans valeurs (eval)
FG=$B/07d-deb-go126/fermeture-go.sh
RB=$B/07d-deb-go126/rejeu-bloc.sh
DG4=$B/07d-deb-go126/deb-go-4.sh
IR_TRIX=$HOME/.cache/supply-chain-poc/06/rejeu-entrees/s1-06/hote/InRelease
IR_BOOK=$HOME/.cache/supply-chain-poc/16/d12/bookworm/InRelease
IR_SEC=$HOME/.cache/supply-chain-poc/16/d12/bookworm-security/InRelease
CA=$P/ca-poc.crt
PUB=$P/taches.pub
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
ETIQ=16-d12
PR="p-16-d12-fermeture-1"
DEPOT=builds/fermetures/sample-app-deb12
DEPOT_TRIX=builds/fermetures/sample-app-deb
D_PKG_REPO=entrees/sample-app/packaging-deb
D_PIPE=tekton/pipelines/prefetch-deb-sample-app
CREE=1970-01-01T00:00:00Z
ZJPID=""
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
accord() { : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
une() { # libellé fichier motif-sed : valeur unique extraite, arrêt sinon
  local v; v=$(sed -n "$3" "$2")
  attendu "$1 : une seule valeur" "$(grep -c . <<< "$v")" 1 >&2   # sur stderr : la sortie standard est la valeur
  printf '%s' "$v"
}
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }
param() { N=$2 M=$3 yq '.spec.tasks[] | select(.name == strenv(N)) | .params[] | select(.name == strenv(M)) | .value' "$1"; }
verifie() { tkn pipeline verify "$1" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# norme des pipelines (normep de d12-t2.sh) ; stricte : annotation de signature seule retirée
norme() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
  | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)
  | if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'; }
stricte() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end'; }
egal() { cmp -s <("$1" "$2") <("$1" "$3") && echo égal || echo différent; }
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}
precedent() { # étape… : journal suivi, égal à HEAD et terminé (ligne de fin, écrite seulement sans écart)
  local x f
  for x in "$@"; do
    f=$RES/d12-p-$x.log
    attendu "étape $x : journal" "$(suivi_git "$f")" "suivi et égal à HEAD"
    attendu "étape $x : ligne de fin" "$(grep -c "^# fin de l'étape $x : " "$f" || true)" 1
  done
}
nettoyer() { # Zot jetable arrêté, authentification effacée, dossier de travail effacé ; appelé à la sortie, même en échec
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/p -delete
}
zj_ouvrir() {
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/p/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/p/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
fichiers_pkg() { (cd "$1" && { find debian -type f; echo verrou-deb.txt; } | sort); }
pousser_pkg() { # dossier cible [options oras…] : digest ; commande de pousser() de deb-go-4.sh (lignes 84 à 90)
  local d=$1 c=$2 f=() x; shift 2
  while IFS= read -r x; do f+=("$x:$TYPE_PKG.file"); done < <(fichiers_pkg "$d")
  (cd "$d" && oras push "$@" --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE_PKG" \
    --annotation "org.opencontainers.image.created=$CREE" "$c" "${f[@]}")
}
empreinte_pkg() { (cd "$1" && fichiers_pkg . | xargs sha256sum | sha256sum | cut -c1-64); }

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  echo "## valeurs lues dans les fichiers"
  PD_BOOK=$(une "prefetch-deb bookworm (d12-t2-bundles-taches.log)" "$RES/d12-t2-bundles-taches.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  PD_TRIX=$(une "prefetch-deb de C2 (c2-taches-bundles.log)" "$AA/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  PIPE_C3=$(une "pipeline de fermeture de C3 (c3-pipelines-bundles.log)" "$AA/c3-pipelines-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb-sample-app : //p')
  PD_ANCIEN=$(une "ancienne prefetch-deb (PD de fermeture-go.sh)" "$FG" 's/^PD=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PF=$(une "publier-fermeture (PF de fermeture-go.sh)" "$FG" 's/^PF=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  INREL_TRIX=$(une "InRelease trixie (fermeture-go.sh)" "$FG" 's/^INRELEASE=\([0-9a-f]\{64\}\)$/\1/p')
  FERM_TRIX=$(une "fermeture trixie (FERMETURE_ATTENDUE de rejeu-bloc.sh)" "$RB" 's/^FERMETURE_ATTENDUE=\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PKGGO=$(une "packaging de la 07d (PKGGO de deb-go-4.sh)" "$DG4" 's/^PKGGO=\(sha256:[0-9a-f]\{64\}\) .*/\1/p')
  TYPE_PKG=$(une "type du packaging (TYPE de deb-go-4.sh)" "$DG4" 's/^TYPE=\(application\/[a-z0-9.-]*\) .*/\1/p')
  VERROU_SHA=$(une "verrou bookworm (d12-l2.log, ligne « écrit : »)" "$RES/d12-l2.log" 's/^écrit : .*verrou-deb\.txt, 167 lignes, sha256 \([0-9a-f]\{64\}\)$/\1/p')
  GRAINE=$(une "graine (c2-taches-pods.log)" "$AA/c2-taches-pods.log" 's/^  graine : //p')
  OUTILS_H=$(yq '.spec.steps[0].image' "$here/politique/taches/publier-fermeture.signee.yaml")
  AMORCE=$(yq '.spec.steps[0].image' "$B/06-deb-sbuild/builder/prefetch-deb.signee.yaml")
  : "$PI_BOOK"
  for v in instantane inrelease instantane-securite inrelease-securite; do
    eval "PB_${v//-/_}=\$(param \"\$PI_BOOK\" prefetch-chroot \"\$v\")"
  done
  for v in PD_BOOK PD_TRIX PIPE_C3 PD_ANCIEN PF INREL_TRIX FERM_TRIX PKGGO TYPE_PKG VERROU_SHA GRAINE OUTILS_H AMORCE \
    PB_instantane PB_inrelease PB_instantane_securite PB_inrelease_securite; do echo "  $v=${!v}"; done
  attendu "image de publier-fermeture épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$OUTILS_H")" 1
  attendu "amorce épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$AMORCE")" 1
  attendu "InRelease bookworm du cache = valeur de builder-sbuild" "$(sha "$IR_BOOK")" "$PB_inrelease"
  attendu "InRelease bookworm-security du cache = valeur de builder-sbuild" "$(sha "$IR_SEC")" "$PB_inrelease_securite"
  attendu "InRelease trixie du cache = INRELEASE de fermeture-go.sh" "$(sha "$IR_TRIX")" "$INREL_TRIX"
}
calcul_book() { # sortie couches : fermeture bookworm calculée (P-6), digest en sortie
  python3 -I "$OUT" verrou "$1" "$2" "$VERROU" "bookworm=$IR_BOOK" "bookworm-security=$IR_SEC"
}
rendu_pr() { # bundle : PipelineRun rendu par pr_json de fermeture-go.sh (extrait tel quel) ; P-7, comparé au rendu de C6
  python3 -I - "$FG" "$T/pr_json.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
  attendu "pr_json extrait de fermeture-go.sh (lignes)" "$(grep -c . "$T/pr_json.sh")" 9
  local x
  for x in neuf:$PR:$1 c6:c6-16-fermeture-1:$PIPE_C3; do
    ( n=${x%%:*}; r=${x#*:}; T=$T/$n; mkdir -p "$T"; . "$T/../pr_json.sh"; echo "${r#*:}" > "$T/pipeline.ref"; pr_json "${r%%:*}" )
  done
  cp "$T/neuf/pr-$PR.json" "$T/pr.json"
  attendu "P-7 chemins qui diffèrent entre le rendu de C6 et celui de P" "$(python3 -I - "$T/c6/pr-c6-16-fermeture-1.json" "$T/pr.json" <<'PY'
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
  attendu "P-7 bundle et nom du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $1"
}
diff_pipeline() { # a b : différences jugées par nom de tâche et de paramètre (signature retirée), triées
  python3 -I - <(stricte "$1") <(stricte "$2") <<'PY'
import json, sys
def canon(o):
    t = {}
    for x in o['spec']['tasks']:
        x = dict(x)
        x['params'] = {p['name']: p.get('value') for p in x.get('params', [])}
        x['taskRef'] = dict(x['taskRef'], params={p['name']: p['value'] for p in x['taskRef'].get('params', [])})
        t[x.pop('name')] = x
    o = dict(o); o['spec'] = dict(o['spec'], tasks=t)
    return o
def plat(o, p=()):
    if isinstance(o, dict):
        for k, v in o.items(): yield from plat(v, p + (k,))
    elif isinstance(o, list):
        for k, v in enumerate(o): yield from plat(v, p + (str(k),))
    else: yield '.'.join(p), o
a, b = (dict(plat(canon(json.load(open(f))))) for f in sys.argv[1:3])
print(' '.join(sorted(k for k in a.keys() | b.keys() if a.get(k, None) != b.get(k, None))))
PY
}

etape_sec() {
  local d1 d2 a f l v
  valeurs
  echo "## P-1 packaging bookworm"
  attendu "P-1 packaging : fichiers" "$(suivi_git "$PKG/debian/changelog") ; $(git -C "$repo" status --porcelain -- "$PKG" | grep -c . || true) modification(s) hors commit" "suivi et égal à HEAD ; 0 modification(s) hors commit"
  attendu "P-1 debian/ égal à la 07d hors changelog" "$(diff -rq "$PKG07/debian" "$PKG/debian" | sed "s#$repo/##g" | paste -sd' ')" "Files poc/bricks/07d-deb-go126/packaging/debian/changelog and poc/bricks/16-matrice-complete/debian12/packaging/debian/changelog differ"
  attendu "P-1 changelog : lignes ajoutées en tête" "$(diff "$PKG07/debian/changelog" "$PKG/debian/changelog" | head -1)" "0a1,8"
  attendu "P-1 changelog : reste égal à la 07d" "$(tail -n +9 "$PKG/debian/changelog" | cmp -s - "$PKG07/debian/changelog" && echo égal || echo différent)" égal
  attendu "P-1 verrou du packaging = verrou de L2" "$(cmp -s "$PKG/verrou-deb.txt" "$VERROU" && sha "$PKG/verrou-deb.txt")" "$VERROU_SHA"
  attendu "P-1 fichiers du packaging" "$(fichiers_pkg "$PKG" | grep -c .)" 7
  for l in Source=sample-app Version=1.0.0-4~deb12u1 Distribution=bookworm Timestamp=1796678785; do
    attendu "P-1 dpkg-parsechangelog ${l%%=*}" "$(dpkg-parsechangelog -l "$PKG/debian/changelog" -S"${l%%=*}")" "${l#*=}"
  done
  v=$(dpkg-parsechangelog -l "$PKG/debian/changelog" -SVersion)
  attendu "P-1 version amont (\${ver%-*} de construire-deb, ligne 55)" "${v%-*}" 1.0.0
  echo "## P-2 témoin : packaging de la 07d en deux layouts"
  mkdir -p "$T/l"
  d1=$(pousser_pkg "$PKG07" "$T/l/t1:s4c" --oci-layout); d2=$(pousser_pkg "$PKG07" "$T/l/t2:s4c" --oci-layout)
  attendu "P-2 packaging de la 07d, deux layouts" "$d1 $d2" "$PKGGO $PKGGO"
  echo "## P-3 packaging bookworm en deux layouts"
  d1=$(pousser_pkg "$PKG" "$T/l/b1:s4c" --oci-layout); d2=$(pousser_pkg "$PKG" "$T/l/b2:s4c" --oci-layout)
  attendu "P-3 packaging bookworm, deux layouts, même digest" "$d2" "$d1"
  attendu "P-3 couches du packaging bookworm" "$(jq '.layers | length' "$T/l/b1/blobs/sha256/${d1#sha256:}")" 7
  echo "empreinte des fichiers du packaging : $(empreinte_pkg "$PKG")"
  echo "PACKAGING PRÉDIT : $REG/$D_PKG_REPO@$d1"
  echo "## P-4 copie de la pipeline"
  attendu "P-4 copie" "$(suivi_git "$COP")" "suivi et égal à HEAD"
  attendu "P-4 chemins qui diffèrent de la pipeline de C3 (par nom)" "$(diff_pipeline "$SRC_C3" "$COP")" \
    "spec.tasks.prefetch.params.inrelease spec.tasks.prefetch.params.inrelease-securite spec.tasks.prefetch.params.instantane-securite spec.tasks.prefetch.params.liste spec.tasks.prefetch.taskRef.params.bundle spec.tasks.publier.params.depot"
  for v in instantane inrelease instantane-securite inrelease-securite; do
    a=PB_${v//-/_}
    attendu "P-4 $v = prefetch-chroot de builder-sbuild" "$(param "$COP" prefetch "$v")" "${!a}"
  done
  attendu "P-4 épingle de prefetch" "$(bref "$COP" prefetch)" "$PD_BOOK"
  attendu "P-4 épingle de publier (digest)" "$(bref "$COP" publier | sed 's/.*@//')" "$PF"
  attendu "P-4 dépôt de publier" "$(param "$COP" publier depot)" "$REG/$DEPOT"
  param "$COP" prefetch liste | grep . > "$T/liste"
  attendu "P-4 liste = colonnes 4 à 6 du verrou" "$(awk '!/^#/ && NF {print $4, $5, $6}' "$VERROU" | cmp -s - "$T/liste" && echo égal || echo différent)" égal
  attendu "P-4 lignes de la liste" "$(grep -c . "$T/liste")" 167
  attendu "P-4 lignes sous pool/updates/main/" "$(awk '$3 ~ /^pool\/updates\/main\//' "$T/liste" | grep -c . || true)" 19
  attendu "P-4 lignes hors des deux motifs admis par la tâche" "$(awk '$3 !~ /^pool\/(updates\/)?main\/.*\.deb$/' "$T/liste" | grep -c . || true)" 0
  attendu "P-4 occurrences de 0af5fd86, 4dac0609, 7378260c et 0584fba3" \
    "$(grep -c -e "${PD_TRIX#*@sha256:}" -e "${PD_ANCIEN#sha256:}" -e "${AMORCE#*@sha256:}" -e "$INREL_TRIX" "$COP" || true)" 0
  echo "## P-5a forme du manifeste : oras de l'hôte contre le calcul"
  echo "$(oras version | awk '/^Version/ {print "oras " $2}')"
  mkdir -p "$T/factice/miroir/dists/bookworm" "$T/factice/miroir/dists/bookworm-security" "$T/factice/miroir/pool/updates/main"
  printf 'a\n' > "$T/factice/miroir/dists/bookworm/InRelease"; printf 'b\n' > "$T/factice/miroir/dists/bookworm-security/InRelease"
  printf 'c\n' > "$T/factice/miroir/pool/updates/main/x_1~deb12u1_all.deb"; printf 'a\n' > "$T/factice/miroir/pool/z.deb"
  set --
  for f in $(cd "$T/factice" && find . -type f ! -name bom.json | sed 's#^\./##' | LC_ALL=C sort); do set -- "$@" "$f:application/vnd.supply-chain.deps-closure.file.v1"; done
  d1=$(cd "$T/factice" && oras push --no-tty --oci-layout --format go-template='{{.digest}}' --artifact-type application/vnd.supply-chain.deps-closure.v1 \
    --annotation "org.opencontainers.image.created=$CREE" "$T/l/f:fermeture" "$@")
  d2=$(python3 -I "$OUT" fichiers "$T/factice.json" "$T/factice.couches" "$T/factice")
  attendu "P-5a manifeste calculé = manifeste d'oras (digest)" "$d2" "$d1"
  attendu "P-5a manifeste calculé = manifeste d'oras (octets)" "$(cmp -s "$T/factice.json" "$T/l/f/blobs/sha256/${d1#sha256:}" && echo égal || echo différent)" égal
  echo "## P-5 témoin : fermeture trixie calculée"
  d1=$(python3 -I "$OUT" verrou "$T/trixie.json" "$T/trixie.couches" "$PKG07/verrou-deb.txt" "trixie=$IR_TRIX")
  echo "couches calculées : $(grep -c . "$T/trixie.couches") ; digest calculé : $d1"
  if [ "$d1" != "$FERM_TRIX" ]; then
    echo "P-5 témoin en échec : lecture anonyme du manifeste de $FERM_TRIX (branche d'échec écrite d'avance)"
    mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
    DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane manifest "$REG_HOTE/$DEPOT_TRIX@$FERM_TRIX" < /dev/null > "$T/e47.json" 2> "$T/crane.err" \
      || { echo "KO   manifeste de $FERM_TRIX illisible" >&2; exit 1; }
    echo "manifeste lu : sha256 $(sha "$T/e47.json"), $(jq '.layers | length' "$T/e47.json") couches"
    jq -r '.layers[] | "\(.annotations["org.opencontainers.image.title"]) \(.digest | ltrimstr("sha256:")) \(.size)"' "$T/e47.json" > "$T/e47.couches"
    diff "$T/trixie.couches" "$T/e47.couches" | head -n 20 | sed 's/^/     /'
    jq -S 'del(.layers)' "$T/e47.json" > "$T/e47.hors"; jq -S 'del(.layers)' "$T/trixie.json" > "$T/trixie.hors"
    diff "$T/trixie.hors" "$T/e47.hors" | head -n 20 | sed 's/^/     /'
  fi
  attendu "P-5 couches calculées (trixie)" "$(grep -c . "$T/trixie.couches")" 163
  attendu "P-5 témoin : fermeture trixie calculée = fermeture en service" "$d1" "$FERM_TRIX"
  echo "## P-6 fermeture bookworm calculée"
  d1=$(calcul_book "$T/book.json" "$T/book.couches")
  attendu "P-6 couches" "$(grep -c . "$T/book.couches")" 177
  attendu "P-6 ordre du calcul = LC_ALL=C sort des titres" "$(cut -d' ' -f1 "$T/book.couches" | sort -c 2>&1 && echo trié)" trié
  attendu "P-6 octets (toutes couches)" "$(awk '{s += $3} END {print s}' "$T/book.couches")" 162214893
  attendu "P-6 octets (blobs distincts)" "$(awk '!v[$2]++ {s += $3} END {print s}' "$T/book.couches")" 146685685
  attendu "P-6 couches sous miroir/pool/updates/main/" "$(grep -c '^miroir/pool/updates/main/' "$T/book.couches")" 19
  attendu "P-6 couches sous miroir/dists/" "$(grep -c '^miroir/dists/' "$T/book.couches")" 10
  attendu "P-6 première couche (bookworm-security avant bookworm, en locale C)" "$(head -1 "$T/book.couches" | cut -d' ' -f1)" "miroir/dists/bookworm-security/InRelease"
  echo "FERMETURE PRÉDITE : $REG/$DEPOT@$d1"
  echo "## P-7 PipelineRun rendu (bundle provisoire, digest nul : le bundle poussé le remplace à l'étape fermeture)"
  rendu_pr "$REG/$D_PIPE@sha256:$(printf '0%.0s' {1..64})"
  echo "sec : conforme ; aucun appel au cluster, ni au vrai Zot hors de la branche d'échec de P-5"
  fin sec
}

etape_signer() {
  local s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  precedent sec
  valeurs
  attendu "copie de la pipeline" "$(suivi_git "$COP")" "suivi et égal à HEAD"
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  zj_ouvrir   # avant la signature : un arrêt ici ne coûte aucune signature
  attendu "P-9 témoin : pipeline signée de C3 redonnée dans le Zot jetable" "$(zj_digest "$SRC_C3" "$D_PIPE" temoin)" "${PIPE_C3#*@}"
  if [ -s "$SIGNEE" ]; then   # reprise : la signature n'est jamais refaite, ses contrôles sont rejoués
    echo "P-8 prefetch-deb-sample-app (bookworm) : signature REPRISE (non refaite) du $(date -u -r "$SIGNEE" +%FT%TZ), sha256 $(sha "$SIGNEE")"
  else
    s=$T/signee.yaml
    timeout 120 tkn pipeline sign "$COP" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn pipeline sign" >&2; exit 1; }
    echo "P-8 prefetch-deb-sample-app (bookworm) : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    attendu "P-8 signature vérifiée par la clé publique des tâches (avant écriture)" "$(verifie "$s")" acceptée
    cp "$s" "$SIGNEE"   # écrit dès sa vérification : un arrêt plus loin ne perd pas la signature
    attendu "P-8 fichier signé écrit sous debian12/pipelines/" "$(cmp -s "$s" "$SIGNEE" && echo oui)" oui
  fi
  attendu "P-8 signature vérifiée par la clé publique des tâches" "$(verifie "$SIGNEE")" acceptée
  sed '0,/^        [0-9a-f]\{64\} /s//        '"$(printf '0%.0s' {1..64})"' /' "$SIGNEE" > "$T/alteree.yaml"
  attendu "P-8 la copie altérée diffère" "$(cmp -s "$SIGNEE" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "P-8 copie altérée (première ligne de liste) refusée" "$(verifie "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "P-8 contenu signé = copie (norme des pipelines)" "$(egal norme "$SIGNEE" "$COP")" égal
  echo "relevé (non compté) P-8, comparaison stricte (annotation seule retirée) : $(egal stricte "$SIGNEE" "$COP")"
  a=$(zj_digest "$SIGNEE" "$D_PIPE" a); b=$(zj_digest "$SIGNEE" "$D_PIPE" b)
  attendu "P-9 deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
  echo "BUNDLE PRÉDIT prefetch-deb-sample-app : $REG/$D_PIPE@$a"
  zj_fermer
  echo "debian12/pipelines/prefetch-deb-sample-app.signee.yaml : sha256 $(sha "$SIGNEE")"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
  fin signer
}

# --- lectures anonymes du vrai Zot ---
present() { # dépôt:étiquette ou dépôt@digest : digest si présent (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane digest "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$T/crane.err" | head -c 160 | tr '\n' ' ')" >&2; exit 1; fi
}
etiquettes() { # dépôt fichier : « étiquette digest » triées (anonyme) ; vide si le dépôt n'existe pas
  local e
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if e=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane ls "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then
    for x in $e; do echo "$x $(present "$1:$x")"; done | sort > "$2"
  elif grep -q NAME_UNKNOWN "$T/crane.err"; then : > "$2"
  else echo "KO   étiquettes de $1 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
ligne_de() { # journal motif-sed libellé : valeur unique
  local l; l=$(sed -n "$2" "$1")
  attendu "$3 : une seule ligne dans ${1##*/}" "$(grep -c . <<< "$l")" 1 >&2; printf '%s' "$l"
}

etape_publier() {
  local dpkg bp d1 d2 e
  accord
  precedent sec signer
  valeurs
  attendu "fichier signé" "$(suivi_git "$SIGNEE")" "suivi et égal à HEAD"
  dpkg=$(ligne_de "$RES/d12-p-sec.log" "s#^PACKAGING PRÉDIT : $REG/$D_PKG_REPO@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "PACKAGING PRÉDIT")
  bp=$(ligne_de "$RES/d12-p-signer.log" "s#^BUNDLE PRÉDIT prefetch-deb-sample-app : $REG/$D_PIPE@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "BUNDLE PRÉDIT")
  attendu "signature du fichier signé" "$(verifie "$SIGNEE")" acceptée
  mkdir -p "$T/l"
  attendu "packaging recalculé (layout local) = digest prédit" "$(pousser_pkg "$PKG" "$T/l/r:s4c" --oci-layout)" "$dpkg"
  zj_ouvrir
  attendu "bundle recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$SIGNEE" "$D_PIPE" c)" "$bp"
  zj_fermer
  echo "## P-10 avant (lectures anonymes)"
  etiquettes "$D_PKG_REPO" "$T/pkg-avant"; etiquettes "$D_PIPE" "$T/pipe-avant"
  sed "s#^#  $D_PKG_REPO : #" "$T/pkg-avant"; sed "s#^#  $D_PIPE : #" "$T/pipe-avant"
  attendu "P-10 $D_PKG_REPO:$ETIQ absente" "$(grep -c "^$ETIQ " "$T/pkg-avant" || true)" 0
  attendu "P-10 $D_PIPE:$ETIQ absente" "$(grep -c "^$ETIQ " "$T/pipe-avant" || true)" 0
  mesure "P-10 $D_PKG_REPO:07d-4" "$(awk '$1 == "07d-4" {print $2}' "$T/pkg-avant")" "$PKGGO"
  mesure "P-10 $D_PIPE:16" "$(awk '$1 == "16" {print $2}' "$T/pipe-avant")" "${PIPE_C3#*@}"
  [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) avant les poussées : arrêt fermé, décision du propriétaire" >&2; exit 1; }
  echo "## P-11 et P-12 poussées par poc-ecriture (TZ=$TZ)"
  (umask 077 && mkdir -p "$T/auth/docker")
  auth_zot "$T/auth/docker/config.json"
  d1=$(pousser_pkg "$PKG" "$REG_HOTE/$D_PKG_REPO:$ETIQ" --ca-file "$CA" --registry-config "$T/auth/docker/config.json")
  attendu "P-11 packaging : première poussée = digest prédit (arrêt fermé sinon)" "$d1" "$dpkg"
  d2=$(pousser_pkg "$PKG" "$REG_HOTE/$D_PKG_REPO:$ETIQ" --ca-file "$CA" --registry-config "$T/auth/docker/config.json")
  mesure "P-11 packaging : seconde poussée, même digest" "$d2" "$d1"
  echo "PACKAGING POUSSÉ : $REG/$D_PKG_REPO@$d1"
  d1=$(bundle "$SIGNEE" "$D_PIPE" "$ETIQ")
  attendu "P-12 bundle : première poussée = digest prédit (arrêt fermé sinon)" "$d1" "$bp"
  d2=$(bundle "$SIGNEE" "$D_PIPE" "$ETIQ")
  mesure "P-12 bundle : seconde poussée, même digest" "$d2" "$d1"
  echo "BUNDLE POUSSÉ prefetch-deb-sample-app : $REG/$D_PIPE@$d1"
  find ~/.cache/supply-chain-poc/16/p/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
  echo "## P-11 packaging relu par digest (anonyme)"
  mkdir -p "$T/tire" "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  (cd "$T/tire" && oras pull --no-tty --ca-file "$CA" --registry-config "$T/anonyme/config.json" "$REG_HOTE/$D_PKG_REPO@$dpkg" > /dev/null)
  mesure "P-11 fichiers tirés = fichiers du dépôt" "$(empreinte_pkg "$T/tire")" "$(empreinte_pkg "$PKG")"
  echo "## P-13 après (lectures anonymes)"
  etiquettes "$D_PKG_REPO" "$T/pkg-apres"; etiquettes "$D_PIPE" "$T/pipe-apres"
  for e in pkg pipe; do
    { cat "$T/$e-avant"; echo "$ETIQ $([ $e = pkg ] && echo "$dpkg" || echo "$bp")"; } | sort > "$T/$e-attendu"
    mesure "P-13 étiquettes de ${e/pkg/$D_PKG_REPO} = avant + $ETIQ" "$(cmp -s "$T/$e-attendu" "$T/$e-apres" && echo égal || echo différent)" égal
  done
  mesure "P-13 taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml "$RB" && echo inchangés || echo modifiés)" inchangés
  echo "aucun appel au cluster dans cette étape"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
  fin publier
}

# --- fermeture (cluster) ---
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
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
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant", maxLines: 1}]}' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
audit() { nombre loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT\" [$(( $(date -u +%s) - DEBUT_FENETRE ))s]))"; }
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
controle_prov() { # mode fichier dépôt digest pipeline prefetch-deb « inrelease… » « absents… »
  local m=$1 f=$2 v
  "$m" "P-21 sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$f")" "$REG/$3@$4"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | select((.name // "") | startswith("pipelineTask")) | (.content // empty) | @base64d | fromjson
    | "\(.metadata.labels["tekton.dev/task"] // ([.spec.taskRef.params[]? | select(.name == "name") | .value] | join(",")))|\([.spec.taskRef.params[]? | select(.name == "bundle") | .value] | join(","))|\([.status.results[]? | select(.name == "IMAGE_URL" or .name == "IMAGE_DIGEST") | .name + "=" + .value] | sort | join(","))"' "$f" 2> /dev/null | sort > "$T/taches"
  sed 's/^/     tâche : /' "$T/taches" | cut -c1-260
  "$m" "P-21 tâches de la provenance" "$(cut -d'|' -f1 "$T/taches" | paste -sd' ')" "prefetch-deb publier-fermeture"
  "$m" "P-21 publier-fermeture : IMAGE_DIGEST et IMAGE_URL" "$(grep '^publier-fermeture|' "$T/taches" | cut -d'|' -f3)" "IMAGE_DIGEST=$4,IMAGE_URL=$REG/$3"
  "$m" "P-21 prefetch-deb : bundle" "$(grep '^prefetch-deb|' "$T/taches" | cut -d'|' -f2)" "$6"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | "  \(.name // "-") \(.uri) \(.digest | to_entries | map(.key + ":" + .value) | join(","))"' "$f" | cut -c1-200
  for v in "${5#*@sha256:}" "${6#*@sha256:}" "${GRAINE#*@sha256:}" "${PF#sha256:}" "${OUTILS_H#*@sha256:}" $7; do
    "$m" "P-21 dépendance résolue ${v:0:8}" "$(jq --arg d "$v" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d)] | length > 0' "$f")" true
  done
  echo "relevé (non compté) : nom sous lequel la graine est citée : $(jq -r --arg d "${GRAINE#*@sha256:}" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d) | .uri] | unique | join(" ")' "$f")"
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null; } > "$T/texte"
  for v in $8; do
    "$m" "P-21 occurrences de ${v:0:8} (énoncé et contenus décodés)" "$(grep -o "$v" "$T/texte" | grep -c . || true)" 0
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

etape_fermeture() {
  local bp fp fd f s0 uid r t p tache img d n0 au0 au1 ra0 ra1 hb0 hb1 c v x fin_s
  accord
  precedent sec signer publier
  valeurs
  bp=$REG/$D_PIPE@$(ligne_de "$RES/d12-p-publier.log" "s#^BUNDLE POUSSÉ prefetch-deb-sample-app : $REG/$D_PIPE@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "BUNDLE POUSSÉ")
  fp=$(ligne_de "$RES/d12-p-sec.log" "s#^FERMETURE PRÉDITE : $REG/$DEPOT@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "FERMETURE PRÉDITE")
  attendu "fermeture recalculée = FERMETURE PRÉDITE du journal de sec" "$(calcul_book "$T/book.json" "$T/book.couches")" "$fp"
  rendu_pr "$bp"
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  DEBUT_FENETRE=$(( $(date -u +%s) - 300 ))
  echo "## P-14 avant (lectures)"
  attendu "P-14 $PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  attendu "P-14 $DEPOT@${fp:7:8} absent (anonyme)" "$(present "$DEPOT@$fp")" absent
  attendu "P-14 bundle de la pipeline servi" "$(present "$D_PIPE:$ETIQ")" "${bp#*@}"
  attendu "P-14 .att de la fermeture prédite" "$(couches "$DEPOT" "$fp" att)" 0
  s0=$(couches "$DEPOT" "$fp" sig)
  hb0=$(referrers "$fp"); au0=$(audit); ra0=$(ratio)
  [ "$hb0" != illisible ] || { echo "horodatage avant : referrers illisibles pour un sujet encore absent, comptés 0"; hb0=0; }
  echo "horodatage avant : $hb0 referrer(s) ; audit de Zot ($DEPOT, fenêtre depuis $(date -u -d @"$DEBUT_FENETRE" +%TZ)) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hb0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  attendu "disque_utilise_ratio lu et positif" "$(python3 -I -c 'import sys; print("oui" if float(sys.argv[1]) > 0 else "non")' "$ra0")" oui
  echo "## témoin : contrôles de P-21 joués sur la provenance de C6 (valeurs de C6, arrêt fermé)"
  attendu "témoin : enveloppes de C6 lues" "$([ "$(enveloppes "$CLE_CHAINS" "$DEPOT_TRIX@$FERM_TRIX" "$T/c6.json")" != refusée ] && echo oui)" oui
  x=$(une "uid du PipelineRun de C6 (c6-fermeture-fermeture.log)" "$AA/c6-fermeture-fermeture.log" 's/^uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p')
  jq -c --arg u "$x" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/c6.json" | head -1 > "$T/temoin.json"
  attendu "témoin : provenance du PipelineRun de C6" "$(grep -c . "$T/temoin.json")" 1
  controle_prov attendu "$T/temoin.json" "$DEPOT_TRIX" "$FERM_TRIX" "$PIPE_C3" "$PD_TRIX" "$INREL_TRIX" "${PD_BOOK#*@sha256:} $PB_inrelease $PB_inrelease_securite"
  echo "## P-14 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "P-14 dry-run serveur" "$r" admis
  echo "## PipelineRun"
  kc create -f "$T/pr.json" > /dev/null
  set +e   # après le create, plus rien n'arrête le script : tout est en mesure
  echo "$PR créé à $(date -u +%TZ) ($bp)"
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}')
  echo "uid du PipelineRun : $uid"
  r=$(fin_pr)
  fin_s=$(date -u +%s)
  echo "fin à $(date -u +%TZ) : $r"
  mesure "P-15 $PR réussi" "$r" "True|Succeeded"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "P-15 durée sous 300 s ($d s)" "$([ "$d" -lt 300 ] 2> /dev/null && echo oui || echo non)" oui
  mesure "P-16 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 2
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    p=$(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.podName}')
    kc get pod -n "$NS" "$p" -o json > "$T/pod.json"
    tache=$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod.json")
    img=$(jq -r '[.spec.containers[] | select(.name | startswith("step-")) | .image] | join(" ")' "$T/pod.json")
    echo "### TaskRun $t ($(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.conditions[0].reason}')), pod $p sur $(jq -r '.spec.nodeName' "$T/pod.json"), runtimeClassName « $(jq -r '.spec.runtimeClassName // ""' "$T/pod.json") », tekton.dev/task=$tache"
    echo "     image : $img"
    kc logs -n "$NS" "$p" --all-containers 2>&1 | grep -viE 'jeton|token' > "$T/log-$tache" || true
    grep -vE '^\s*$' "$T/log-$tache" | grep -vE 'INFO (Downloading|Retrieving)' | tail -n 10 | cut -c1-220 | sed 's/^/     /'
    mesure "P-16 $tache : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod.json")" "sc-build|"
    echo "$p" >> "$T/pods"
    case $tache in
      prefetch-deb) mesure "P-16 prefetch-deb : image de l'étape = graine" "$img" "$GRAINE"
        mesure "P-17 uid et instantané" "$(grep -c "uid=65532 .*instantané $PB_instantane\$" "$T/log-$tache" || true)" 1
        mesure "P-17 apt" "$(grep -o 'apt [0-9.]* (amd64)' "$T/log-$tache" | head -1)" "apt 3.0.3 (amd64)"
        for x in bookworm bookworm-security; do
          while read -r c v n; do
            mesure "P-17 index $x/${n#miroir/dists/$x/}" "$(grep -c "^index $x/${n#miroir/dists/$x/} : sha256 $c, $v octets (InRelease)\$" "$T/log-$tache" || true)" 1
          done < <(awk -v s="miroir/dists/$x/main/" 'index($1, s) == 1 && $1 !~ /by-hash/ {print $2, $3, $1}' "$T/book.couches")
        done
        mesure "P-17 miroir" "$(grep -o 'miroir : [0-9]* paquets, [0-9]* octets' "$T/log-$tache" | head -1)" "miroir : 167 paquets, 130970632 octets" ;;
      publier-fermeture) mesure "P-16 publier-fermeture : image de l'étape" "$img" "$OUTILS_H"
        mesure "P-18 couches publiées (journal de publier)" "$(grep -o '([0-9]* couches, relue en lecture anonyme)' "$T/log-$tache" | head -1)" "(177 couches, relue en lecture anonyme)" ;;
      *) mesure "P-16 étiquette tekton.dev/task attendue" "$tache" "prefetch-deb ou publier-fermeture" ;;
    esac
  done
  mesure "P-16 pods de tâches lus (prefetch-deb et publier-fermeture)" "$(grep -c . "$T/pods" 2> /dev/null || true)" 2
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
  mesure "P-18 IMAGE_DIGEST = FERMETURE PRÉDITE" "$d" "$fp"
  fd=${d:-$fp}   # P-20 à P-23 portent sur le digest publié s'il diffère du prédit
  [ "$fd" = "$fp" ] || echo "P-20 à P-23 lus sur le digest publié $fd"
  if anon crane manifest "$REG_HOTE/$DEPOT@$d" > "$T/publie.json" 2> "$T/crane.err"; then
    jq -r '.layers[] | "\(.annotations["org.opencontainers.image.title"]) \(.digest | ltrimstr("sha256:")) \(.size)"' "$T/publie.json" > "$T/publie.couches"
    mesure "P-18 couches du manifeste publié" "$(grep -c . "$T/publie.couches")" 177
    mesure "P-18 couches publiées = couches calculées (titre, sha256, taille)" "$(cmp -s "$T/publie.couches" "$T/book.couches" && echo égal || echo différent)" égal
    cmp -s "$T/publie.couches" "$T/book.couches" || diff "$T/book.couches" "$T/publie.couches" | head -n 10 | sed 's/^/     /'
  else mesure "P-18 manifeste publié lu (anonyme)" non oui; fi
  mesure "P-19 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do mesure "P-19 TaskRun $t signé par Chains" "$(signe taskrun "$t")" true; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod.json")
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  for _ in $(seq 12); do [ "$(couches "$DEPOT" "$fd" att)" -ge 2 ] 2> /dev/null && break; sleep 5; done
  mesure "P-20 couches .att" "$(couches "$DEPOT" "$fd" att)" 2
  mesure "P-20 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT@$fd" "$T/apres.json")" 2
  echo "couches .sig : $s0 → $(couches "$DEPOT" "$fd" sig) (non prédit)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "P-20 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "P-21 predicateType, buildType, builder.id = ceux de la provenance de C6" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/temoin.json")"
    controle_prov mesure "$T/neuve.json" "$DEPOT" "$fd" "$bp" "$PD_BOOK" "$PB_inrelease $PB_inrelease_securite" \
      "${PD_TRIX#*@sha256:} ${PD_ANCIEN#sha256:} ${PIPE_C3#*@sha256:} $INREL_TRIX"
  fi
  mesure "P-22 clé des tâches refusée" "$(enveloppes "$PUB" "$DEPOT@$fd" "$T/autre.json")" refusée
  echo "## P-23 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hb1=$(referrers "$fd"); [ "$hb1" != illisible ] && [ "$hb1" -ge $((hb0 + 2)) ] && break; sleep 15; done
  echo "horodatage : $hb0 → $hb1 referrer(s) à $(date -u +%TZ)"
  mesure "P-23 bundles d'horodatage ajoutés" "$([ "$hb1" != illisible ] && echo $((hb1 - hb0)) || echo illisible)" 2
  echo "## P-24 Grafana (au moins 180 s après la fin du PipelineRun : délai d'ingestion)"
  while [ $(( $(date -u +%s) - fin_s )) -lt 180 ]; do sleep 10; done
  echo "relevé à $(date -u +%TZ)"
  while read -r p; do
    n0=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    echo "Loki, pod $p : $n0 ligne(s)"
    mesure "P-24 lignes du pod $p dans Loki" "$([ "$n0" != illisible ] && [ "$n0" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  done < "$T/pods"
  au1=$(audit); ra1=$(ratio)
  echo "audit de Zot ($DEPOT, même fenêtre) : $au0 → $au1 ; disque_utilise_ratio : $ra0 → $ra1"
  mesure "P-24 audit de Zot en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] 2> /dev/null && echo oui || echo non)" oui
  mesure "P-24 hausse du disque sous 0,005" "$(python3 -I -c 'import sys; a, b = sys.argv[1:3]; print("oui" if float(b) - float(a) < 0.005 else "non")' "$ra0" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## P-25 objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  mesure "P-25 taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml "$RB" && echo inchangés || echo modifiés)" inchangés
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
  fin fermeture
}

e=${1:?étape : sec, signer, publier ou fermeture}
case $e in sec|signer|publier|fermeture) ;; *) echo "étape inconnue : $e" >&2; exit 2 ;; esac
j=$RES/d12-p-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/p -delete
mkdir -p "$T"
{ trap nettoyer EXIT   # dans le sous-shell du tube : le Zot jetable y est lancé
  echo "# d12-p.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), outils $(sha256sum < "$OUT" | cut -c1-16)"
  "etape_$e"; } 2>&1 | sed -u '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed -u "s#$HOME#~#g" | sed -u "s#${REG_HOTE%:*}#[adresse du registre]#g" | tee "$j"
exit "${PIPESTATUS[0]}"
