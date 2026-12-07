#!/usr/bin/env bash
# Brique 16, Debian 12, jalon T : copies bookworm de prefetch-deb et construire-builder (debian12/taches/*.yaml, non signées).
# Prédictions T-1 à T-17 : resultats/d12-t-predictions.md (d1e6eef0, retouches 72a6e79b). Accord de l'envoi 1 : « Banc complet
# (Reco.) », 2026-12-07T12:35:18Z (question 12:33:34Z). Script écrit après l'accord, commité, relu par le conseiller, puis lancé.
#   sec   hôte seul, sans accord : T-1 (signatures, Zot jetable : digests de C2 et C3), T-2 (diff normalisé, plages du script),
#         T-3 (segment de mm joué avec un faux mmdebstrap dans la racine de la graine, unshare -n -m, sans réseau), T-4 (simulation
#         et --print-uris sur un arbre unique), T-5 et T-6 ; marqueur sec-ok si T-4 garde la liste 66cb6aec
#   banc  cluster (accord « Banc complet ») : lecture de la politique de sortie en service ; PVC essai-d12-t (2Gi) ; pods nus de
#         builds, sans TaskRun ni Chains : essai-d12-prefetch (tâche trixie en service), essai-d12-prefetch-chroot (copie),
#         essai-d12-preparer (07d), essai-d12-construire (copie, Kata) ; T-7 à T-17 ; tout retiré à la fin, même en échec
# Rien n'est signé ni écrit dans Zot ; aucune VM n'est touchée ; taches.yml n'est pas lu en écriture.
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/d12-t.sh sec|banc
#   (journal : resultats/d12-t-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, O, S, P, KUBECONFIG
B=$repo/poc/bricks
R16=$B/16-matrice-complete
T=$HOME/.cache/supply-chain-poc/16/t
GR_DIR=$O/telechargements/oci/graines/builds/builders/sbuild-debian13
SRC_PF=$R16/auto-amorcage/taches/prefetch-deb.signee.yaml
SRC_CB=$R16/auto-amorcage/taches/construire-builder.signee.yaml
PI_Y=$R16/auto-amorcage/pipelines/builder-sbuild.signee.yaml
PR_Y=$B/07d-deb-go126/builder/preparer-builder.signee.yaml
COP_PF=$R16/debian12/taches/prefetch-deb.yaml
COP_CB=$R16/debian12/taches/construire-builder.yaml
LISTE=$R16/debian12/chroot-bookworm.txt
RELEVE=$R16/resultats/d12-releve-reseau.log
RSANTE=$R16/resultats/d12-sante-reseau.log
BW=$HOME/.cache/supply-chain-poc/16/d12/bookworm
SECD=$HOME/.cache/supply-chain-poc/16/d12/bookworm-security
PUB=$P/taches.pub
ZJ=127.0.0.1:5078
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
PVC=essai-d12-t
PODS="essai-d12-prefetch essai-d12-prefetch-chroot essai-d12-preparer essai-d12-construire"
LIMITES='{"cpu": "2", "memory": "6Gi"}'
DEFAUTS=$(yq -o=json '.default' "$B/08c-durcissement/politiques/tekton-defauts.yaml")
LISTE_SHA=66cb6aec7e3036d6f5c7b94a50c75094d3846c177a2485de2989f16b34c7891f
ECARTS=0
mkdir -p "$T"

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
ns() { unshare --map-auto --map-root-user "$@"; }
script_de() { yq '.spec.steps[0].script' "$1"; }
param() { yq ".spec.tasks[] | select(.name == \"$1\") | .params[] | select(.name == \"$2\") | .value" "$PI_Y"; }

valeurs() { # valeurs du chroot, lues dans les journaux de relevé et la liste, jamais recopiées
  I_MAIN=$(sed -n 's#^  https://\(snapshot\.debian\.org/archive/debian/[0-9]*T[0-9]*Z\)/dists/bookworm/InRelease : .*#http://\1#p' "$RELEVE" | head -n 1)
  I_SEC=$(sed -n 's#^  https://\(snapshot\.debian\.org/archive/debian-security/[0-9]*T[0-9]*Z\)/dists/bookworm-security/InRelease : .*#http://\1#p' "$RSANTE" | head -n 1)
  R_MAIN=$(grep -m1 "sha256 de l'InRelease égal à celui de J1" "$RELEVE" | grep -oE '[0-9a-f]{64}')
  R_SEC=$(grep -m1 "sha256 de l'InRelease :" "$RSANTE" | grep -oE '[0-9a-f]{64}')
  L_CHROOT=$(awk '{print $4, $5, $6}' "$LISTE")
  GRAINE=$(yq '.spec.steps[0].image' "$SRC_CB")
  OUTILS_IMG=$(yq '.spec.steps[0].image' "$PR_Y")
  for v in I_MAIN I_SEC R_MAIN R_SEC L_CHROOT GRAINE OUTILS_IMG; do [ -n "${!v}" ] && [ "${!v}" != null ] || { echo "KO   valeur vide : $v" >&2; exit 1; }; done
  echo "chroot : $I_MAIN ($R_MAIN) ; $I_SEC ($R_SEC) ; liste $(grep -c . <<< "$L_CHROOT") lignes, sha256 $(sha "$LISTE")"
  attendu "liste du chroot (L1b)" "$(sha "$LISTE")" "$LISTE_SHA"
}

# ---------------------------------------------------------------- sec
zj_ouvrir() {
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/t/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
ZJPID=""
nettoyer_sec() {
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/t/zot -delete
  [ ! -e "$T/racine" ] || unshare --map-auto --map-root-user find ~/.cache/supply-chain-poc/16/t/racine -delete
}
zj_digest() { # fichier dépôt : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:temoin" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:temoin"
}
t1() {
  echo "## T-1 sources ancrées hors d'elles-mêmes"
  local a b c
  attendu "T-1 prefetch-deb : signature (clé des tâches)" "$(tkn task verify "$SRC_PF" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  attendu "T-1 construire-builder : signature" "$(tkn task verify "$SRC_CB" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  attendu "T-1 builder-sbuild : signature" "$(tkn pipeline verify "$PI_Y" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  a=$(sed -n 's#^BUNDLE POUSSÉ prefetch-deb : .*@\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$R16/auto-amorcage/c2-taches-bundles.log")
  b=$(sed -n 's#^BUNDLE POUSSÉ construire-builder : .*@\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$R16/auto-amorcage/c2-taches-bundles.log")
  c=$(sed -n 's#^BUNDLE POUSSÉ builder-sbuild : .*@\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$R16/auto-amorcage/c3-pipelines-bundles.log")
  zj_ouvrir
  attendu "T-1 prefetch-deb : digest dans le Zot jetable = c2-taches-bundles.log" "$(zj_digest "$SRC_PF" tekton/tasks/prefetch-deb)" "$a"
  attendu "T-1 construire-builder : digest = c2-taches-bundles.log" "$(zj_digest "$SRC_CB" tekton/tasks/construire-builder)" "$b"
  attendu "T-1 builder-sbuild : digest = c3-pipelines-bundles.log" "$(zj_digest "$PI_Y" tekton/pipelines/builder-sbuild)" "$c"
  attendu "T-1 bundles de la pipeline en service" "$(yq '.spec.tasks[] | select(.name == "prefetch" or .name == "construire") | .taskRef.params[] | select(.name == "bundle") | .value' "$PI_Y" | sed 's/.*@//' | paste -sd' ')" "$a $b"
  kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""
  find ~/.cache/supply-chain-poc/16/t/zot -delete; echo "Zot jetable arrêté et effacé"
}
t2() { # source copie chemins-attendus décalage plages… : T-2 jugé (chemins JSON, image, blocs du script hors des plages)
  local s=$1 c=$2 ch=$3 nom=${2##*/}; shift 3
  echo "## T-2 ${nom%.yaml}"
  python3 -I - "$s" "$c" "$@" <<'PY' | tee "$T/t2-${nom%.yaml}.out"
import json, subprocess, sys, difflib
s, c, dec = sys.argv[1], sys.argv[2], int(sys.argv[3])
plages = [tuple(map(int, p.split('-'))) for p in sys.argv[4:]]
def charge(f):
    d = json.loads(subprocess.run(['yq', '-o=json', '.', f], capture_output=True, check=True, text=True).stdout)
    d.get('metadata', {}).pop('annotations', None)
    return d
a, b = charge(s), charge(c)
def chemins(x, y, p=''):
    if isinstance(x, dict) and isinstance(y, dict):
        r = []
        for k in sorted(set(x) | set(y)):
            r += chemins(x.get(k), y.get(k), p + '.' + k) if k in x and k in y else [p + '.' + k]
        return r
    if isinstance(x, list) and isinstance(y, list) and len(x) == len(y) and p.endswith('.steps'):
        r = []
        for i in range(len(x)): r += chemins(x[i], y[i], p + '[%d]' % i)
        return r
    return [] if x == y else [p]
print('chemins JSON différents :', ' '.join(chemins(a, b)) or 'aucun')
print('image : %s' % ('égale' if a['spec']['steps'][0]['image'] == b['spec']['steps'][0]['image'] else 'DIFFÉRENTE'))
sa = a['spec']['steps'][0]['script'].splitlines(); sb = b['spec']['steps'][0]['script'].splitlines()
hors = 0; touche = 0; ajout = 0
for op, i1, i2, j1, j2 in difflib.SequenceMatcher(None, sa, sb, autojunk=False).get_opcodes():
    if op == 'equal': continue
    touche += i2 - i1; ajout += j2 - j1
    lo, hi = i1 + 1 + dec, i2 + dec          # lignes du fichier source touchées (insertion : après la ligne i1 + dec)
    ok = any((op == 'insert' and p[0] - 1 <= i1 + dec <= p[1]) or (op != 'insert' and p[0] <= lo and hi <= p[1]) for p in plages)
    hors += 0 if ok else 1
    print('  %-7s lignes source %s, %d ligne(s) de la copie%s' % (op, ('après %d' % (i1 + dec)) if op == 'insert' else ('%d-%d' % (lo, hi)), j2 - j1, '' if ok else '  HORS DES PLAGES'))
print('script : %d ligne(s) source touchée(s), %d ligne(s) de copie ; blocs hors des plages : %d' % (touche, ajout, hors))
PY
  mesure "T-2 ${nom%.yaml} : chemins JSON différents" "$(sed -n 's/^chemins JSON différents : //p' "$T/t2-${nom%.yaml}.out")" "$ch"
  mesure "T-2 ${nom%.yaml} : image" "$(sed -n 's/^image : //p' "$T/t2-${nom%.yaml}.out")" égale
  mesure "T-2 ${nom%.yaml} : blocs du script hors des plages" "$(sed -n 's/.*blocs hors des plages : //p' "$T/t2-${nom%.yaml}.out")" 0
}
t3() { # segment de mm (de « export SOURCE_DATE_EPOCH » à « mm chroot buildd ») joué avec un faux mmdebstrap
  echo "## T-3 arguments de mm racine (faux mmdebstrap, racine de la graine, unshare -n -m)"
  local x f
  for x in source copie; do
    f=$SRC_CB; [ $x = source ] || f=$COP_CB
    script_de "$f" | sed -n '/^export SOURCE_DATE_EPOCH=/,/^mm chroot buildd$/p' > "$T/segment-$x.sh"
    echo "segment $x : $(wc -l < "$T/segment-$x.sh") lignes, sha256 $(sha "$T/segment-$x.sh" | cut -c1-12)"
    ns cp "$T/segment-$x.sh" "$T/racine/tmp/segment-$x.sh"
  done
  # faux mmdebstrap : chaque argument suivi d'un NUL, dans /tmp/args-<segment>-<nom de l'archive>
  printf '%s\n' '#!/bin/sh' 'n=x; for a in "$@"; do case $a in /w/*.tar) n=${a#/w/}; n=${n%.tar} ;; esac; done' \
    'printf "%s\0" "$@" > "/tmp/args-$SEGMENT-$n"' 'exit 0' > "$T/faux-mmdebstrap"
  ns mkdir -p "$T/racine/usr/local/bin"
  ns tee "$T/racine/usr/local/bin/mmdebstrap" < "$T/faux-mmdebstrap" > /dev/null
  ns chmod 0755 "$T/racine/usr/local/bin/mmdebstrap"
  for x in source copie; do
    # shellcheck disable=SC2016
    unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; x=$2
      mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
      chroot "$r" /usr/bin/env -i PATH=/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root SEGMENT="$x" \
        SDE=1789199741 INCLURE=inclure-temoin INSTANTANE=http://instantane-trixie INSTANTANE_CHROOT=http://instantane-bookworm \
        INSTANTANE_SECURITE=http://instantane-securite bash -c "set -euo pipefail; mkdir -p /w; e=/workspace/entrees; ch=/workspace/chroot
          pic() { :; }; . /tmp/segment-$x.sh"' _ "$T/racine" "$x" > "$T/segment-$x.out" 2>&1 \
      || { sed 's/^/  | /' "$T/segment-$x.out"; echo "KO   segment $x en échec" >&2; exit 1; }
  done
  for f in racine chroot; do ns cat "$T/racine/tmp/args-source-$f" > "$T/args-source-$f"; ns cat "$T/racine/tmp/args-copie-$f" > "$T/args-copie-$f"; done
  attendu "T-3 mm racine : arguments de la copie égaux à l'octet à ceux de la source" "$(cmp -s "$T/args-source-racine" "$T/args-copie-racine" && echo égaux || echo différents)" égaux
  echo "arguments de mm racine : $(tr -cd '\0' < "$T/args-copie-racine" | wc -c), sha256 $(sha "$T/args-copie-racine" | cut -c1-12)"
  echo "mm chroot, arguments différents (source < , copie >) :"
  diff <(tr '\0' '\n' < "$T/args-source-chroot") <(tr '\0' '\n' < "$T/args-copie-chroot") | grep '^[<>]' | sed 's/^/  /' || true
  attendu "T-3 mm chroot : arguments différents (suite, 1 source contre 2, crochet final, crochet rmdir)" \
    "$(diff <(tr '\0' '\n' < "$T/args-source-chroot") <(tr '\0' '\n' < "$T/args-copie-chroot") | grep -c '^[<>]' || true)" 9
}
xz_attendu() { awk '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == "main/binary-amd64/Packages.xz" {print $1, $2}' "$1"; }
index() { xz -dc "$1" | awk 'BEGIN {RS = ""; FS = "\n"} {n = v = a = h = z = f = ""
      for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
        if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^SHA256: /) h = substr($i, 9); if ($i ~ /^Size: /) z = substr($i, 7)
        if ($i ~ /^Filename: /) f = substr($i, 11) }
      print n, v, a, h, z, f}' | sort -u; }
t4() { # simulation et --print-uris sur un arbre unique (dists/bookworm et dists/bookworm-security sous /miroir-arbre)
  echo "## T-4 arbre unique"
  local s d l rs ru
  attendu "bookworm : InRelease (relevé)" "$(sha "$BW/InRelease")" "$R_MAIN"
  attendu "bookworm-security : InRelease (relevé de santé)" "$(sha "$SECD/InRelease")" "$R_SEC"
  for d in "bookworm $BW" "bookworm-security $SECD"; do
    s=${d% *}; l=$(xz_attendu "${d#* }/InRelease")
    attendu "$s : Packages.xz (InRelease)" "$(sha "${d#* }/Packages.xz") $(stat -c %s "${d#* }/Packages.xz")" "$l"
    ns mkdir -p "$T/racine/miroir-arbre/dists/$s/main/binary-amd64/by-hash/SHA256"
    ns cp "${d#* }/InRelease" "$T/racine/miroir-arbre/dists/$s/InRelease"
    ns cp "${d#* }/Packages.xz" "$T/racine/miroir-arbre/dists/$s/main/binary-amd64/Packages.xz"
    ns cp "${d#* }/Packages.xz" "$T/racine/miroir-arbre/dists/$s/main/binary-amd64/by-hash/SHA256/${l% *}"
  done
  ns chmod -R a+rX "$T/racine/miroir-arbre"
  local s1="deb [check-valid-until=no] file:///miroir-arbre bookworm main" s2="deb [check-valid-until=no] file:///miroir-arbre bookworm-security main"
  rs=0
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; shift
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp \
      mmdebstrap --simulate --mode=root --variant=buildd --debug bookworm /tmp/cible-t4 "$@"' _ "$T/racine" "$s1" "$s2" > "$T/sim.out" 2>&1 || rs=$?
  mesure "T-4 simulation : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$T/sim.out" | sed 's/.*: //')" lo
  mesure "T-4 simulation : code" "$rs" 0
  awk '$1 == "Inst" {n = $2; sub(/:.*/, "", n); v = ""; a = ""
         for (i = 3; i <= NF; i++) if (substr($i, 1, 1) == "(") { v = substr($i, 2); break }
         if (match($0, /\[[a-z0-9]+\]\)/)) a = substr($0, RSTART + 1, RLENGTH - 3)
         print n, v, a}' "$T/sim.out" | sort -u > "$T/sim.txt"
  mesure "T-4 simulation : triplets égaux à ceux de la liste de L1b" "$(comm -3 "$T/sim.txt" <(awk '{print $1, $2, $3}' "$LISTE" | sort -u) | wc -l)" 0
  awk '{print $1 "=" $2}' "$T/sim.txt" | ns tee "$T/racine/tmp/demandes" > /dev/null
  ru=0
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp sh -c "set -e; cd /tmp
      a=/tmp/apt-t4
      mkdir -p \$a/sources.list.d \$a/preferences.d \$a/state/lists/partial \$a/cache/archives/partial
      : > \$a/status; : > \$a/preferences
      printf \"%s\n\" \"\$1\" \"\$2\" > \$a/sources.list
      set -- -o Dir::Etc::SourceList=\$a/sources.list -o Dir::Etc::SourceParts=\$a/sources.list.d \
        -o Dir::Etc::Preferences=\$a/preferences -o Dir::Etc::PreferencesParts=\$a/preferences.d \
        -o Dir::State=\$a/state -o Dir::State::status=\$a/status -o Dir::Cache=\$a/cache \
        -o APT::Architecture=amd64 -o Acquire::Languages=none -o APT::Sandbox::User=root -o Debug::NoLocking=1
      apt-get \"\$@\" update
      echo == URI
      apt-get \"\$@\" download --print-uris \$(cat /tmp/demandes)" _ "$2" "$3"' _ "$T/racine" "$s1" "$s2" > "$T/uris.out" 2>&1 || ru=$?
  mesure "T-4 --print-uris : code" "$ru" 0
  sed -n '/^== URI$/,$p' "$T/uris.out" | grep -oE "^'file:/+miroir-arbre/pool/[^']+'" \
    | python3 -I -c 'import sys, urllib.parse; [print(urllib.parse.unquote(l.strip())) for l in sys.stdin]' \
    | sed -E "s#^'file:/+miroir-arbre/(pool/[^']+\.deb)'\$#\1#" | sort -u > "$T/uris.txt"
  index "$BW/Packages.xz" > "$T/index-main.txt"; index "$SECD/Packages.xz" > "$T/index-sec.txt"
  # ligne de la liste : celle de l'index dont le chemin est l'URI qu'apt nomme
  awk 'NR == FNR {u[$1] = 1; next} ($6 in u)' "$T/uris.txt" "$T/index-main.txt" "$T/index-sec.txt" \
    | awk 'NR == FNR {k[$1 " " $2 " " $3]; next} ($1 " " $2 " " $3) in k' "$T/sim.txt" - | sort -u > "$T/liste-t4.txt"
  echo "URI : $(wc -l < "$T/uris.txt") ; sous pool/updates/ : $(grep -c '^pool/updates/' "$T/uris.txt" || true)"
  mesure "T-4 une URI par triplet" "$(wc -l < "$T/liste-t4.txt") $(wc -l < "$T/uris.txt")" "$(wc -l < "$T/sim.txt") $(wc -l < "$T/sim.txt")"
  echo "sha256 de la liste selon apt (arbre unique) : $(sha "$T/liste-t4.txt")"
  if [ "$(sha "$T/liste-t4.txt")" = "$LISTE_SHA" ]; then
    echo "OK   T-4 liste inchangée (apt nomme main pour les 8 versions égales) : $LISTE_SHA"; T4=tenue
  else
    echo "ÉCART T-4 liste différente : T s'arrête avant le banc (à consigner)"; ECARTS=$((ECARTS + 1)); T4=écart
    diff "$LISTE" "$T/liste-t4.txt" | grep '^[<>]' | awk '{print "  " $1, $2, $3, $4, $7}' | head -n 40
  fi
}
t6() { # lignes neuves des copies (yq des deux côtés, annotation de signature retirée)
  echo "## T-6 lignes neuves des copies"
  local f
  for f in prefetch-deb construire-builder; do
    yq 'del(.metadata.annotations)' "$R16/auto-amorcage/taches/$f.signee.yaml" > "$T/src-$f.yaml"
    yq '.' "$R16/debian12/taches/$f.yaml" > "$T/cop-$f.yaml"
    python3 -I - "$T/src-$f.yaml" "$T/cop-$f.yaml" > "$T/neuves-$f.txt" <<'PY'
import sys
s = set(open(sys.argv[1]).read().splitlines())
for l in open(sys.argv[2]).read().splitlines():
    if l not in s: print(l)
PY
    echo "  $f : $(grep -c . "$T/neuves-$f.txt" || true) lignes neuves"
    mesure "T-6 $f : lignes neuves avec une adresse IPv4 ou un nom de VM (sc-)" "$(grep -cE '[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+|sc-' "$T/neuves-$f.txt" || true)" 0
  done
  mesure "T-6 prefetch-deb : occurrences de trixie dans la copie" "$(grep -c trixie "$COP_PF" || true)" 0
  echo "  lignes neuves de construire-builder avec trixie :"; grep trixie "$T/neuves-construire-builder.txt" | sed 's/^ */    | /' || true
  mesure "T-6 construire-builder : lignes neuves avec trixie (seule l'affectation de la racine)" \
    "$(grep trixie "$T/neuves-construire-builder.txt" | sed 's/^ *//' | paste -sd'|')" 'suite=trixie; sources=("$src")'
}

etape_sec() {
  [ ! -e "$T/sec-ok" ] || find ~/.cache/supply-chain-poc/16/t/sec-ok -delete
  touch "$T/repere-sec"
  AVANT=$(git -C "$repo" status --porcelain | sort)
  valeurs
  trap nettoyer_sec EXIT
  t1
  t2 "$SRC_PF" "$COP_PF" ".spec.params .spec.results .spec.steps[0].env .spec.steps[0].script" 49 53-55 60-66 69-77 82-82 88-88
  t2 "$SRC_CB" "$COP_CB" ".spec.params .spec.steps[0].env .spec.steps[0].script .spec.workspaces" 51 56-58 76-89 112-124 133-134 147-148
  echo "## racine de la graine (couche 999a0ae4, sha256 contrôlé), pour T-3 et T-4"
  local gm lr
  gm=${GRAINE#*@sha256:}
  attendu "manifeste de la graine (sha256 = nom)" "$(sha "$GR_DIR/blobs/sha256/$gm")" "$gm"
  lr=$(jq -r '.layers[0].digest | sub("sha256:"; "")' "$GR_DIR/blobs/sha256/$gm")
  attendu "couche racine (sha256 = nom)" "$(sha "$GR_DIR/blobs/sha256/$lr")" "$lr"
  attendu "couche racine attendue" "${lr:0:8}" 999a0ae4
  [ ! -e "$T/racine" ] || { echo "KO   racine déjà extraite : $T/racine" >&2; exit 1; }
  ns mkdir "$T/racine"
  ns tar -xf "$GR_DIR/blobs/sha256/$lr" -C "$T/racine" --exclude='./dev/*'
  t3
  t4
  t6
  echo "## T-5 nettoyage"
  nettoyer_sec; trap - EXIT
  mesure "T-5 racine et Zot jetable effacés" "$(test -e "$T/racine" || test -e "$T/zot" && echo présents || echo absents)" absents
  mesure "T-5 fichiers écrits sous 16/ hors de 16/t" "$(find "$HOME/.cache/supply-chain-poc/16" -newer "$T/repere-sec" -type f -not -path "$T/*" | wc -l)" 0
  mesure "T-5 dépôt : chemins nouveaux ou modifiés (hors journal)" "$(comm -13 <(printf '%s\n' "$AVANT") <(git -C "$repo" status --porcelain | sort) | grep -vc 'resultats/d12-t-sec.log' || true)" 0
  find ~/.cache/supply-chain-poc/16/t/repere-sec -delete
  # marqueur : date et sha256 des deux copies jugées ; banc refuse de tourner sur un autre contenu
  [ "$ECARTS" = 0 ] && [ "$T4" = tenue ] && printf '%s %s %s\n' "$(date -u +%FT%TZ)" "$(sha "$COP_PF")" "$(sha "$COP_CB")" > "$T/sec-ok"
  echo "écarts : $ECARTS ; T-4 : $T4 ; marqueur sec-ok : $(test -s "$T/sec-ok" && echo écrit || echo absent)"
  [ "$ECARTS" = 0 ]
}

# ---------------------------------------------------------------- banc
loki() { # requête LogQL de compte sur une heure, par Grafana (compte auditeur) ; « illisible » sinon
  local t=$(date -u +%s)000 body
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}
loki_pod() { local n=0; for _ in 1 2 3 4 5 6 7; do n=$(loki "sum(count_over_time({espace=\"builds\", pod=\"$1\"}[1h]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && break; sleep 15; done; echo "$n"; }
pod_existe() { [ -n "$(kubectl get pod -n "$NS" "$1" --ignore-not-found -o name < /dev/null)" ]; }
retirer() {
  local p
  for p in $PODS; do kubectl delete pod -n "$NS" "$p" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du pod $p non confirmé"; done
  kubectl delete pvc -n "$NS" "$PVC" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du PVC non confirmé"
  echo "retrait à $(date -u +%H:%M:%S) : pods restants du banc $(for p in $PODS; do pod_existe "$p" && printf '%s ' "$p"; done; true); PVC $(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null | grep -c . || true)"
}
base_pod() {
  jq -n --arg n "$1" --arg t "$2" '{apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": $t, "essai": "d12-t"}},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}]}}'
}
attendre_fin() { local r=""; for _ in $(seq "$2"); do r=$(kubectl get pod -n "$NS" "$1" -o jsonpath='{.status.phase}' < /dev/null); case $r in Succeeded|Failed) echo "$r"; return ;; esac; sleep 2; done; echo "délai ($r)"; }
journaux() {
  local p=$1 c k; shift
  for c in "$@"; do
    k=$(kubectl get pod -n "$NS" "$p" -o json < /dev/null 2> /dev/null | jq -r --arg c "$c" '[.status.initContainerStatuses[]?, .status.containerStatuses[]?] | map(select(.name == $c)) | .[0].state.terminated.exitCode // "-"' 2> /dev/null || echo "?")
    echo "### $p/$c (code $k)"
    { kubectl logs -n "$NS" "$p" -c "$c" < /dev/null 2>&1 || true; } | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed 's/^/     /'
  done
}
rapatrier() {
  local sp np sh nh
  sp=$(kubectl exec -n "$NS" "$1" -- sha256sum "$2" < /dev/null 2> /dev/null | cut -c1-64 || true)
  np=$(kubectl exec -n "$NS" "$1" -- stat -c %s "$2" < /dev/null 2> /dev/null || true)
  [ -n "$sp" ] || { echo "     $2 : absent du pod"; return 0; }
  kubectl exec -n "$NS" "$1" -- cat "$2" < /dev/null > "$3" 2> /dev/null || true
  sh=$(sha "$3"); nh=$(stat -c %s "$3")
  mesure "transfert de $2" "$nh $sh" "$np $sp"
}
rendre() { # scripts rendus : variables de Tekton remplacées par les chemins que Tekton donne
  script_de "$SRC_PF" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.INSTANTANE_ARTIFACT_INPUTS\.path)#/resultats/INSTANTANE_ARTIFACT_INPUTS#g' > "$T/prefetch.sh"
  script_de "$COP_PF" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.INSTANTANE_ARTIFACT_INPUTS\.path)#/resultats/INSTANTANE_ARTIFACT_INPUTS#g' \
    -e 's#\$(results\.INSTANTANE_SECURITE_ARTIFACT_INPUTS\.path)#/resultats/INSTANTANE_SECURITE_ARTIFACT_INPUTS#g' > "$T/prefetch-chroot.sh"
  script_de "$PR_Y" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.GO_ARCHIVE_ARTIFACT_INPUTS\.path)#/resultats/GO_ARCHIVE_ARTIFACT_INPUTS#g' > "$T/preparer.sh"
  script_de "$COP_CB" | sed -e 's#\$(workspaces\.entrees\.path)#/workspace/entrees#g' -e 's#\$(workspaces\.go\.path)#/workspace/go#g' \
    -e 's#\$(workspaces\.chroot\.path)#/workspace/chroot#g' -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.DIGEST_CONSTRUIT\.path)#/resultats/DIGEST_CONSTRUIT#g' > "$T/construire.sh"
  local f
  for f in prefetch prefetch-chroot preparer construire; do
    attendu "$f.sh : variables de Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\|context\)\.' "$T/$f.sh" || true)" 0
  done
  attendu "syntaxes (sh, sh, sh, bash)" "$(sh -n "$T/prefetch.sh" && sh -n "$T/prefetch-chroot.sh" && sh -n "$T/preparer.sh" && bash -n "$T/construire.sh" && echo OK)" OK
  jq -n --arg i "$(param prefetch instantane)" --arg r "$(param prefetch inrelease)" --arg l "$(param prefetch liste)" \
    '[{name: "INSTANTANE", value: $i}, {name: "INRELEASE", value: $r}, {name: "LISTE", value: $l}, {name: "HOME", value: "/tmp"}]' > "$T/env-prefetch.json"
  jq -n --arg i "$I_MAIN" --arg r "$R_MAIN" --arg is "$I_SEC" --arg rs "$R_SEC" --arg l "$L_CHROOT" \
    '[{name: "INSTANTANE", value: $i}, {name: "INRELEASE", value: $r}, {name: "INSTANTANE_SECURITE", value: $is}, {name: "INRELEASE_SECURITE", value: $rs},
      {name: "LISTE", value: $l}, {name: "HOME", value: "/tmp"}]' > "$T/env-prefetch-chroot.json"
  jq -n --arg a "$(param preparer go-archive)" --arg s "$(param preparer go-sha256)" \
    '[{name: "GO_ARCHIVE", value: $a}, {name: "GO_SHA256", value: $s}]' > "$T/env-preparer.json"
  jq -n --arg i "$(param construire instantane)" --arg r "$(param construire inrelease)" --arg l "$(param construire liste)" \
    --arg a "$(param construire amorce)" --arg d "$(param construire sde)" --arg c "$(param construire inclure)" --arg g "$(param construire go-sha256)" \
    --arg ic "$I_MAIN" --arg rc "$R_MAIN" --arg is "$I_SEC" --arg rs "$R_SEC" --arg lc "$L_CHROOT" \
    '[{name: "INSTANTANE", value: $i}, {name: "INRELEASE", value: $r}, {name: "LISTE", value: $l}, {name: "AMORCE_PAQUETS", value: $a},
      {name: "SDE", value: $d}, {name: "INCLURE", value: $c}, {name: "GO_SHA256", value: $g}, {name: "INSTANTANE_CHROOT", value: $ic},
      {name: "INRELEASE_CHROOT", value: $rc}, {name: "INSTANTANE_SECURITE", value: $is}, {name: "INRELEASE_SECURITE", value: $rs},
      {name: "LISTE_CHROOT", value: $lc}]' > "$T/env-construire.json"
  attendu "paramètres vides ou absents" "$(jq -s '[.[][] | select(.value == "" or .value == "null")] | length' "$T"/env-*.json)" 0
  attendu "paquets des deux listes (trixie, bookworm)" "$(param construire liste | grep -c .) $(grep -c . <<< "$L_CHROOT")" "199 141"
}
json_prefetch() { # nom script env sous-chemin-du-PVC
  base_pod "$1" prefetch-deb | jq --arg i "$GRAINE" --rawfile s "$T/$2" --slurpfile e "$T/$3" --arg c "$PVC" --arg sp "$4" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsGroup: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "tmp", mountPath: "/tmp"}, ({name: "sortie", mountPath: "/workspace/sortie"} + (if $sp == "" then {} else {subPath: $sp} end)),
       {name: "resultats", mountPath: "/resultats"}] as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "tmp", emptyDir: {}}, {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      initContainers: [{name: "prefetch", image: $i, command: ["/bin/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, securityContext: $sc, volumeMounts: $vm, resources: $r,
        command: ["/bin/sh", "-c", "set -eu; for f in /resultats/*; do echo \"résultat ${f##*/} : $(cat \"$f\")\"; done; cd /workspace/sortie/miroir; echo \"miroir : $(find . -type f | wc -l) fichiers, $(du -sb . | cut -f1) octets ; .deb sous pool/main : $(find pool/main -name \"*.deb\" | wc -l), sous pool/updates : $(find pool -path \"pool/updates/*\" -name \"*.deb\" | wc -l)\""]}]}'
}
json_preparer() {
  base_pod essai-d12-preparer preparer-builder | jq --arg i "$OUTILS_IMG" --rawfile s "$T/preparer.sh" --slurpfile e "$T/env-preparer.json" --arg c "$PVC" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "ca-poc", mountPath: "/etc/ca-poc", readOnly: true}, {name: "tmp", mountPath: "/tmp"},
       {name: "sortie", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | .spec += {securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "ca-poc", configMap: {name: "ca-poc"}}, {name: "tmp", emptyDir: {}}, {name: "sortie", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      initContainers: [{name: "tirer", image: $i, command: ["/busybox/sh", "-c", $s], env: $e[0], securityContext: $sc, volumeMounts: $vm, resources: $r}],
      containers: [{name: "resultat", image: $i, securityContext: $sc, volumeMounts: $vm, resources: $r,
        command: ["/busybox/sh", "-c", "set -eu; echo \"résultat GO_ARCHIVE_ARTIFACT_INPUTS : $(cat /resultats/GO_ARCHIVE_ARTIFACT_INPUTS)\"; cd /workspace/sortie/go; for f in *; do echo \"go/$f : $(wc -c < \"$f\") octets, sha256 $(sha256sum \"$f\" | cut -c1-64)\"; done"]}]}'
}
json_construire() {
  base_pod essai-d12-construire construire-builder | jq --arg i "$GRAINE" --slurpfile e "$T/env-construire.json" --arg c "$PVC" --argjson l "$LIMITES" '
    {privileged: true, allowPrivilegeEscalation: true, runAsUser: 0, runAsNonRoot: false} as $sc
    | .spec += {runtimeClassName: "kata", securityContext: {seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}},
        {name: "pvc", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
      containers: [{name: "essai", image: $i, command: ["sleep", "3600"], env: $e[0], securityContext: $sc,
        resources: {requests: $l, limits: $l},
        volumeMounts: [{name: "w", mountPath: "/w"},
          {name: "pvc", mountPath: "/workspace/entrees", subPath: "miroir", readOnly: true},
          {name: "pvc", mountPath: "/workspace/chroot", subPath: "bookworm/miroir", readOnly: true},
          {name: "pvc", mountPath: "/workspace/go", subPath: "go", readOnly: true},
          {name: "pvc", mountPath: "/workspace/sortie", subPath: "image"}, {name: "resultats", mountPath: "/resultats"}]}]}'
}
pod_court() { # nom fichier-json conteneurs… : création, fin, journaux dans $T/<nom>.log ; phase renvoyée dans $PHASE
  kubectl create -f "$T/$2" < /dev/null > /dev/null
  echo "## pod $1 créé à $(date -u +%H:%M:%S)"
  PHASE=$(attendre_fin "$1" 450)
  echo "pod $1 : $PHASE à $(date -u +%H:%M:%S), sur $(kubectl get pod -n "$NS" "$1" -o jsonpath='{.spec.nodeName}, runtimeClassName « {.spec.runtimeClassName} »' < /dev/null)"
  local n=$1; shift 2
  journaux "$n" "$@" | tee "$T/$n.log"
}
etape_banc() {
  local p x=$T/construire l rc=0 m l2 dbt
  [ -s "$T/sec-ok" ] || { echo "KO   étape sec non tenue (marqueur sec-ok absent) : rien n'est créé" >&2; exit 1; }
  attendu "copies jugées par sec (sha256 du marqueur)" "$(cut -d' ' -f2,3 "$T/sec-ok")" "$(sha "$COP_PF") $(sha "$COP_CB")"
  echo "étape sec tenue à $(cut -d' ' -f1 "$T/sec-ok")"
  valeurs
  rendre > "$T/rendre.log"; echo "rendu : $(grep -c '^OK' "$T/rendre.log") contrôles OK"
  echo "## politique de sortie en service (lecture seule)"
  kubectl get ciliumnetworkpolicy -n "$NS" prefetch-deb-sortie -o json < /dev/null \
    | jq -c '{selecteur: .spec.endpointSelector, sorties: [.spec.egress[]? | {vers: (.toCIDRSet // .toCIDR // .toFQDNs // .toEndpoints // .toEntities), ports: [.toPorts[]?.ports[]? | "\(.port)/\(.protocol)"]}]}' \
    || echo "W: politique prefetch-deb-sortie illisible"
  for p in $PODS; do ! pod_existe "$p" || { echo "KO   pod $p déjà présent : rien n'est créé" >&2; exit 1; }; done
  [ -z "$(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null)" ] || { echo "KO   PVC $PVC déjà présent" >&2; exit 1; }
  json_prefetch essai-d12-prefetch prefetch.sh env-prefetch.json "" > "$T/pod-prefetch.json"
  json_prefetch essai-d12-prefetch-chroot prefetch-chroot.sh env-prefetch-chroot.json bookworm > "$T/pod-prefetch-chroot.json"
  json_preparer > "$T/pod-preparer.json"; json_construire > "$T/pod-construire.json"
  for f in pod-prefetch pod-prefetch-chroot pod-preparer pod-construire; do
    kubectl create --dry-run=server -f "$T/$f.json" < /dev/null > "$T/dry.out" 2>&1 \
      && echo "OK   T-7 admission (dry-run serveur) : $(jq -r .metadata.name "$T/$f.json")" \
      || { echo "KO   T-7 admission refusée (rien n'est créé) : $(jq -r .metadata.name "$T/$f.json") : $(head -c 400 "$T/dry.out")" >&2; exit 1; }
  done
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-avant.txt"
  local t0; t0=$(date +%s)
  trap retirer EXIT
  jq -n --arg n "$PVC" '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: $n, namespace: "builds", labels: {"essai": "d12-t"}},
    spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "2Gi"}}}}' | kubectl create -f - > /dev/null
  echo "PVC $PVC créé à $(date -u +%H:%M:%S) (2Gi, classe par défaut)"
  pod_court essai-d12-prefetch pod-prefetch.json prefetch resultat
  attendu "T-8 prefetch trixie : phase" "$PHASE" Succeeded
  mesure "T-8 prefetch trixie : paquets et octets" "$(sed -n 's/^ *miroir : \([0-9]*\) paquets, \([0-9]*\) octets, en .*/\1 \2/p' "$T/essai-d12-prefetch.log" | head -n 1)" "199 133065812"
  pod_court essai-d12-prefetch-chroot pod-prefetch-chroot.json prefetch resultat
  attendu "T-9 prefetch-chroot : phase" "$PHASE" Succeeded
  mesure "T-9 prefetch-chroot : paquets et octets" "$(sed -n 's/^ *miroir : \([0-9]*\) paquets, \([0-9]*\) octets, en .*/\1 \2/p' "$T/essai-d12-prefetch-chroot.log" | head -n 1)" "141 107382124"
  mesure "T-9 prefetch-chroot : index lus (InRelease)" "$(grep -cE '^ *index bookworm(-security)?/main/' "$T/essai-d12-prefetch-chroot.log" || true)" 4
  mesure "T-9 prefetch-chroot : .deb sous pool/main et pool/updates" "$(sed -n 's/.*\.deb sous pool\/main : \([0-9]*\), sous pool\/updates : \([0-9]*\)$/\1 \2/p' "$T/essai-d12-prefetch-chroot.log")" "123 18"
  mesure "T-9 résultats d'instantané (deux)" "$(grep -cE '^ *résultat INSTANTANE(_SECURITE)?_ARTIFACT_INPUTS : [{]"uri":"http://snapshot[.]debian[.]org/archive/debian(-security)?/[0-9TZ]+/dists/bookworm(-security)?/InRelease","digest":"sha256:[0-9a-f]{64}"[}]$' "$T/essai-d12-prefetch-chroot.log" || true)" 2
  pod_court essai-d12-preparer pod-preparer.json tirer resultat
  attendu "préparation de l'archive Go : phase" "$PHASE" Succeeded
  # construction : script entier par exec, sortie recopiée sur celle du conteneur pour Loki (comme V)
  mkdir -p "$x"
  kubectl create -f "$T/pod-construire.json" < /dev/null > /dev/null
  echo "## pod essai-d12-construire créé à $(date -u +%H:%M:%S)"
  kubectl wait -n "$NS" pod/essai-d12-construire --for=condition=Ready --timeout=900s < /dev/null > /dev/null || { echo "KO   pod essai-d12-construire non prêt" >&2; exit 1; }
  echo "pod prêt à $(date -u +%H:%M:%S) sur $(kubectl get pod -n "$NS" essai-d12-construire -o jsonpath='{.spec.nodeName}, runtimeClassName {.spec.runtimeClassName}' < /dev/null)"
  kubectl exec -i -n "$NS" essai-d12-construire -- sh -c 'cat > /tmp/construire.sh' < "$T/construire.sh"
  attendu "script copié (sha256)" "$(kubectl exec -n "$NS" essai-d12-construire -- sha256sum /tmp/construire.sh < /dev/null | cut -c1-64)" "$(sha "$T/construire.sh")"
  echo "### script de construire-builder (copie) dans le pod, de $(date -u +%H:%M:%S)"
  timeout 1500 kubectl exec -n "$NS" essai-d12-construire -- bash -c 'bash /tmp/construire.sh 2>&1 | tee -a /proc/1/fd/1; exit ${PIPESTATUS[0]}' < /dev/null > "$x/construire.log" 2>&1 || rc=$?
  echo "à $(date -u +%H:%M:%S), code $rc"
  sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' "$x/construire.log" | sed 's/^/     /'
  l=$x/construire.log
  m=$(kubectl exec -n "$NS" essai-d12-construire -- cat /resultats/DIGEST_CONSTRUIT < /dev/null 2> /dev/null || true)
  echo "manifeste construit : ${m:-aucun}"
  mesure "T-10 témoins réseau en échec" "$(grep -c '^témoin .* : échec, code [0-9]* (attendu)$' "$l" || true)" 4
  mesure "T-10 miroir trixie revérifié" "$(grep -c '^miroir revérifié : InRelease [0-9a-f]*, 2 index, 199 paquets$' "$l" || true)" 1
  mesure "T-10 miroir du chroot revérifié" "$(grep -c "^miroir du chroot revérifié : InRelease $R_MAIN et $R_SEC, 4 index, 141 paquets$" "$l" || true)" 1
  mesure "T-10 archive Go revérifiée" "$(grep -c '^archive Go revérifiée : ' "$l" || true)" 1
  mesure "T-11 couche racine" "$(sed -n 's/^mmdebstrap racine : rc 0 en [0-9]* s, \([0-9]*\) octets, sha256 \([0-9a-f]*\)$/\2 \1/p' "$l")" "999a0ae4593639e7a46e9290911151704588b9086a625d1659f0d35c397bd242 287874560"
  mesure "T-12 mmdebstrap chroot : code 0" "$(grep -c '^mmdebstrap chroot : rc 0 ' "$l" || true)" 1
  mesure "T-13 points de montage non retirés (W:)" "$(grep -c 'points de montage du miroir non retirés' "$l" || true)" 0
  echo "### chroot bâti : dpkg/status et sources.list, lus dans l'archive intérieure"
  l2=$(sed -n 's/^couche racine sha256:[0-9a-f]* ([0-9]* octets) ; couche du chroot sha256:\([0-9a-f]*\) .*/\1/p' "$l")
  if [ -n "$l2" ]; then
    kubectl exec -n "$NS" essai-d12-construire -- sh -c "tar -xOf /w/layout/blobs/sha256/$l2 opt/sbuild/bookworm-amd64.tar | tar -xOf - ./var/lib/dpkg/status > /w/status-chroot
      tar -xOf /w/layout/blobs/sha256/$l2 opt/sbuild/bookworm-amd64.tar | tar -xOf - ./etc/apt/sources.list > /w/sources-chroot" < /dev/null 2> "$x/extraction.err" \
      || echo "W: extraction en échec : $(head -c 300 "$x/extraction.err")"
    rapatrier essai-d12-construire /w/status-chroot "$x/status-chroot"
    rapatrier essai-d12-construire /w/sources-chroot "$x/sources-chroot"
    rapatrier essai-d12-construire /w/mm-chroot.log "$x/mm-chroot.log"
  fi
  awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; a = ""; st = ""
         for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
           if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^Status: /) st = substr($i, 9) }
         if (st == "install ok installed") print n, v, a}' "$x/status-chroot" 2> /dev/null | sort -u > "$x/installes.txt" || true
  echo "installés dans le chroot bâti : $(wc -l < "$x/installes.txt") ; liste : $(wc -l < "$LISTE")"
  comm -3 "$x/installes.txt" <(awk '{print $1, $2, $3}' "$LISTE" | sort -u) | sed 's/^/  diff | /'
  mesure "T-12 chroot bâti égal à la liste (différence symétrique)" "$(comm -3 "$x/installes.txt" <(awk '{print $1, $2, $3}' "$LISTE" | sort -u) | wc -l) $(wc -l < "$x/installes.txt")" "0 141"
  mesure "T-13 sources.list du chroot" "$(cat "$x/sources-chroot" 2> /dev/null | paste -sd'|')" "deb [check-valid-until=no] $I_MAIN bookworm main|deb [check-valid-until=no] $I_SEC bookworm-security main"
  echo "T-14 (relevés, non prédits) : $(grep -E '^(chroot sans Go amont|chroot avec Go amont|couche racine sha256|image.tar|pic du tmpfs)' "$l" | paste -sd'|' | sed 's/|/\n  /g')"
  dbt=$(loki_pod essai-d12-construire)
  kubectl exec -n "$NS" essai-d12-construire -- rm -f /workspace/sortie/image.tar < /dev/null 2> /dev/null && echo "image.tar effacé du PVC" || echo "W: image.tar non effacé"
  kubectl delete pod -n "$NS" essai-d12-construire --wait=true --timeout=300s < /dev/null > /dev/null && echo "pod essai-d12-construire retiré à $(date -u +%H:%M:%S)"
  echo "## T-15 Loki par Grafana (comptes sur une heure)"
  mesure "T-15 lignes de essai-d12-construire (au moins une)" "$([ "$dbt" != illisible ] && [ "$dbt" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$dbt")" "au moins une"
  for p in essai-d12-prefetch essai-d12-prefetch-chroot essai-d12-preparer; do
    mesure "T-15 lignes de $p (au moins une)" "$(n=$(loki_pod "$p"); [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$n")" "au moins une"
  done
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-apres.txt"
  mesure "T-16 TaskRuns et PipelineRuns apparus pendant le banc" "$(comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | grep -c . || true)" 0
  retirer; trap - EXIT
  mesure "T-16 pods et PVC du banc restants" "$(for p in $PODS; do pod_existe "$p" && echo "$p"; done | grep -c . || true) $(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null | grep -c . || true)" "0 0"
  mesure "T-17 durée du banc sous 900 s ($(( $(date +%s) - t0 )) s)" "$([ $(( $(date +%s) - t0 )) -lt 900 ] && echo oui || echo non)" oui
  mesure "script de construction : code" "$rc" 0
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

e=${1:-}
case $e in
  sec|banc)
    j=$R16/resultats/d12-t-$e.log
    [ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
    { echo "# d12-t.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
      "etape_$e"
      echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; } 2>&1 | sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
    exit "${PIPESTATUS[0]}" ;;
  *) echo "usage : $0 sec|banc" >&2; exit 2 ;;
esac
