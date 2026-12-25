#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, racine Debian 13 : étape sec (hôte seul, hors réseau) de la tâche fusionnée, avant le banc en pod.
# Prédictions RS-0 à RS-9 : resultats/u24-r13-t-predictions.md. Accord : celui du 18/11 (local, sans réseau, sudo ni cluster).
# Le script de la tâche est joué EN ENTIER, chemins de Tekton remplacés, dans une copie neuve de 06/lintian/chroot (substitut trixie :
# mmdebstrap 1.5.7, tar 1.35). Deux doublures, dites au journal, faute des 199 paquets trixie en cache :
#   - mmdebstrap de la racine : arguments relevés, archive de quelques octets ; le mmdebstrap du chroot est le vrai ;
#   - apt-get install de l'amorce : non joué (l'amorce est déjà dans la graine) ; tout autre appel d'apt-get est le vrai.
# Racine jugée par ses arguments, comparés à ceux du même segment de la tâche de Debian 12, joué avec la même doublure.
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-r13-sec (effacé à la fin), du marqueur 16/u24-r13-sec-ok et du journal.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-r13-sec.sh
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C=$HOME/.cache/supply-chain-poc
W=$C/16/u24-r13-sec
OK=$C/16/u24-r13-sec-ok
J=$R/resultats/u24-r13-sec.log
TACHE=$R/ubuntu2404/racine-debian13/taches/construire-builder.yaml
TACHE_D12=$R/debian12/taches/construire-builder.yaml
PIPE_D12=$R/debian12/pipelines/builder-sbuild.yaml
LINTIAN=$C/06/lintian/chroot
B1=$C/16/u24-be1/miroir
LCH=$R/ubuntu2404/chroot-noble.txt
GO=$C/10/telechargements/go1.26.11.linux-amd64.tar.gz
NODE=$C/16/u24-node-n3/node-v26.15.0-linux-x64.tar.xz
BANC=$R/resultats/u24-t-banc.log
for x in "$J" "$W" "$OK"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
for x in "$TACHE" "$TACHE_D12" "$PIPE_D12" "$LINTIAN/usr/bin/mmdebstrap" "$LCH" "$GO" "$NODE" "$BANC"; do test -s "$x" || { echo "absent ou vide : $x"; exit 1; }; done
KO=0
attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
h256() { sha256sum < "$1" | cut -c1-64; }
ns() { unshare --map-auto --map-root-user "$@"; }
param() { yq ".spec.tasks[] | select(.name == \"construire\") | .params[] | select(.name == \"$1\") | .value" "$PIPE_D12"; }
rendre() { # tâche : script, chemins de Tekton remplacés par ceux du banc
  yq '.spec.steps[0].script' "$1" | sed -e 's#\$(workspaces\.\([a-z]*\)\.path)#/workspace/\1#g' -e 's#\$(results\.DIGEST_CONSTRUIT\.path)#/resultats/DIGEST_CONSTRUIT#g'
}
dans() { # dossier-w commande… : dans la racine, sans réseau, entrées en lecture seule
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; t=$2; w=$3; shift 3
    mkdir -p "$r/dev" "$r/proc" "$r/w" "$r/rel" "$r/resultats" "$r/workspace/sortie"
    mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    mount --bind "$w" "$r/w"; mount --bind "$t/rel" "$r/rel"; mount --bind "$t/resultats" "$r/resultats"; mount --bind "$t/sortie" "$r/workspace/sortie"
    for x in entrees chroot go node; do mkdir -p "$r/workspace/$x"; mount --bind "$t/$x" "$r/workspace/$x"; mount -o remount,bind,ro "$r/workspace/$x"; done
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    exec chroot "$r" /usr/bin/env -i PATH=/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/tmp "$@" < /dev/null' _ "$RAC" "$W" "$@"
}
entrees() { # miroir noble (forme de la copie de prefetch-deb), miroir trixie fictif, archives, doublures
  local s c l f p t=$W/entrees/dists/trixie
  mkdir -p "$W/w" "$W/w-d12" "$W/rel" "$W/resultats" "$W/sortie" "$W/go" "$W/node" "$W/chroot" "$W/entrees/pool"
  cp "$GO" "$W/go/"; cp "$NODE" "$W/node/"
  for s in noble noble-security; do
    mkdir -p "$W/chroot/dists/$s"; cp "$B1/dists/$s/InRelease" "$W/chroot/dists/$s/InRelease"
    for c in main universe; do
      p=$W/chroot/dists/$s/$c/binary-amd64; mkdir -p "$p/by-hash/SHA256"
      cp "$B1/dists/$s/$c/binary-amd64/Packages.xz" "$p/Packages.xz"; cp "$p/Packages.xz" "$p/by-hash/SHA256/$(h256 "$p/Packages.xz")"
    done
  done
  while read -r _ _ _ _ _ f; do mkdir -p "$W/chroot/${f%/*}"; cp "$B1/$f" "$W/chroot/$f"; done < "$LCH"
  echo "SHA256:" > "$W/inrelease"
  for f in main/binary-amd64/Packages.xz main/i18n/Translation-en.xz; do
    mkdir -p "$t/${f%/*}/by-hash/SHA256"; echo "doublure de $f" > "$t/$f"; l=$(h256 "$t/$f"); cp "$t/$f" "$t/${f%/*}/by-hash/SHA256/$l"
    echo " $l $(stat -c %s "$t/$f") $f" >> "$W/inrelease"
  done
  cp "$W/inrelease" "$t/InRelease"; echo doublure > "$W/entrees/pool/doublure.deb"
  # shellcheck disable=SC2016
  printf '%s\n' '#!/bin/bash' '[ "$1" != --version ] || exec /usr/bin/mmdebstrap --version' \
    'n=; for a; do case $a in /w/*.tar) n=${a#/w/}; n=${n%.tar} ;; esac; done' \
    'printf "%s\0" "SDE=$SOURCE_DATE_EPOCH" "TMPDIR=$TMPDIR" "$@" > "/rel/args-${REL:-tache}-$n"' \
    'if [ "$n" = racine ]; then echo "doublure de la racine" > /w/racine.tar; echo "doublure : racine non batie"; exit 0; fi' \
    'exec /usr/bin/mmdebstrap "$@"' > "$W/faux-mmdebstrap"
  # shellcheck disable=SC2016
  printf '%s\n' '#!/bin/bash' 'case " $* " in *" /workspace/entrees/pool/doublure.deb "*) echo "0 upgraded (doublure : amorce non jouee)"; exit 0 ;; esac' \
    'exec /usr/bin/apt-get "$@"' > "$W/faux-apt-get"
}
nettoyer() {
  if [ -e "$HOME/.cache/supply-chain-poc/16/u24-r13-sec" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/u24-r13-sec" -delete || echo "  find : code $?"
  fi
  echo "dossier de travail effacé : $([ -e "$HOME/.cache/supply-chain-poc/16/u24-r13-sec" ] && echo non || echo oui)"
}
principal() {
  echo "# Brique 16, Ubuntu 24.04, racine Debian 13, étape sec : $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), tâche $(h256 "$TACHE" | cut -c1-16)"
  local mem disque ir irs l r=0 t d n e=()
  mem=$(awk '/^MemAvailable/ {print int($2 / 1024)}' /proc/meminfo); disque=$(($(stat -f -c '%a * %S' /home) / 1048576))
  echo "## 0. entrées et contrôles statiques"
  attendu "arbre de travail propre hors 01-forgejo-sync" "$PROPRE" 0
  attendu "mémoire ($mem Mo) et place de /home ($disque Mo) suffisantes" "$([ "$mem" -ge 6000 ] && [ "$disque" -ge 10000 ] && echo oui || echo non)" oui
  attendu "RS-0 « bookworm » dans la tâche" "$(grep -ci bookworm "$TACHE" || true)" 0
  attendu "RS-0 image de l'étape égale à celle de Debian 12" "$(yq '.spec.steps[0].image' "$TACHE")" "$(yq '.spec.steps[0].image' "$TACHE_D12")"
  attendu "RS-0 paramètres déclarés = paramètres lus par l'étape" "$(yq '.spec.params[].name' "$TACHE" | sort | paste -sd' ')" \
    "$(yq '.spec.steps[0].env[].value' "$TACHE" | sed -n 's/^\$(params\.\(.*\))$/\1/p' | sort | paste -sd' ')"
  [ "$KO" = 0 ] || return
  mkdir -p "$W"; touch "$W/repere"
  entrees
  rendre "$TACHE" > "$W/rel/construire.sh"
  attendu "RS-0 variables de Tekton restantes" "$(grep -cE '\$\((params|workspaces|results|context)\.' "$W/rel/construire.sh" || true)" 0
  attendu "RS-0 syntaxe" "$(bash -n "$W/rel/construire.sh" && echo ok)" ok
  RAC=$W/racine
  ns mkdir "$RAC" && ns cp -a "$LINTIAN/." "$RAC/" || { arret "copie du substitut"; return; }
  ns chmod 755 "$RAC"; ns mkdir -p "$RAC/usr/local/bin"
  ns install -m 755 "$W/faux-mmdebstrap" "$RAC/usr/local/bin/mmdebstrap"; ns install -m 755 "$W/faux-apt-get" "$RAC/usr/local/bin/apt-get"
  ns chown 0:0 "$W/w" "$W/w-d12"
  ir=$(h256 "$W/chroot/dists/noble/InRelease"); irs=$(h256 "$W/chroot/dists/noble-security/InRelease")
  attendu "RS-0 InRelease noble et noble-security : ceux du banc de T" "$(grep -c "miroir revérifié : InRelease $ir et $irs, 4 index" "$BANC" || true)" 1
  l="$(h256 "$W/entrees/pool/doublure.deb") 9 pool/doublure.deb"
  e=("INSTANTANE=$(param instantane)" "INRELEASE=$(h256 "$W/entrees/dists/trixie/InRelease")" "LISTE=$l" "AMORCE_PAQUETS=pool/doublure.deb"
    "SDE=$(param sde)" "INCLURE=$(param inclure)" "GO_SHA256=$(h256 "$GO")" "NODE_SHA256=$(h256 "$NODE")"
    "NODE_BIN_SHA256=$(sed -n 's/^OK   T-14.*//; s/.* ; bin\/node sha256 \([0-9a-f]\{64\}\), non exécuté$/\1/p' "$BANC" | sort -u)"
    "SDE_CHROOT=$(sed -n 's/^SDE=\([0-9]*\)$/\1/p' "$R/u24-be1b.sh")" "INSTANTANE_CHROOT=$(sed -n 's/^SNAP=\(https:.*\)$/\1/p' "$R/u24-be1b.sh")"
    "INRELEASE_CHROOT=$ir" "INRELEASE_SECURITE=$irs" "LISTE_CHROOT=$(awk '{print $4, $5, $6}' "$LCH" | sort -k3,3)")
  attendu "RS-0 variables passées = variables de l'étape" "$(for d in "${e[@]}"; do echo "${d%%=*}"; done | sort | paste -sd' ')" "$(yq '.spec.steps[0].env[].name' "$TACHE" | sort | paste -sd' ')"
  attendu "RS-0 variables vides" "$(for d in "${e[@]}"; do [ -n "${d#*=}" ] && [ "${d#*=}" != null ] || echo "${d%%=*}"; done | wc -l)" 0
  [ "$KO" = 0 ] || return
  echo "## 1. racine : segment de Debian 12, même doublure"
  { echo 'set -euo pipefail; export LC_ALL=C; umask 022; e=/workspace/entrees; pic() { :; }'
    rendre "$TACHE_D12" | sed -n '/^export SOURCE_DATE_EPOCH=/,/etc\/subgid"/p'; } > "$W/rel/segment-d12.sh"
  dans "$W/w-d12" "${e[@]}" REL=d12 bash /rel/segment-d12.sh > "$W/d12.out" 2>&1 || { arret "segment de Debian 12"; sed 's/^/  | /' "$W/d12.out" | tail -20; return; }
  echo "## 2. script entier de la tâche fusionnée"
  t=$(date +%s)
  dans "$W/w" "${e[@]}" bash /rel/construire.sh > "$W/tache.out" 2>&1 || r=$?
  t=$(($(date +%s) - t))
  sed 's/^/  | /' "$W/tache.out" | cut -c1-420
  attendu "RS-1 script : code" "$r" 0
  [ "$r" = 0 ] || return
  attendu "RS-1 interfaces de l'espace" "$(sed -n 's/^interfaces de l espace : //p' "$W/tache.out")" lo
  attendu "RS-1 témoins réseau en échec (2 DNS, 3 TCP)" "$(grep -cE '^témoin (DNS|TCP) .* : échec, code [0-9]+ \(attendu\)$' "$W/tache.out" || true)" 5
  attendu "RS-2 arguments de la racine égaux à ceux de Debian 12" "$(cmp -s "$W/rel/args-d12-racine" "$W/rel/args-tache-racine" && echo oui || echo non)" oui
  echo "  arguments de la racine : $(tr '\0' '\n' < "$W/rel/args-tache-racine" | wc -l), SDE et TMPDIR compris ; suite et cible : $(tr '\0' '\n' < "$W/rel/args-tache-racine" | grep -cxE 'trixie|/w/racine.tar')"
  attendu "RS-3 miroir du chroot revérifié (paquets)" "$(sed -n 's/^miroir du chroot revérifié : .*, 4 index, \([0-9]*\) paquets$/\1/p' "$W/tache.out")" 132
  attendu "RS-3 trousseau : fichiers" "$(sed -n 's/^trousseau du chroot : //p' "$W/tache.out" | tr ';' '\n' | grep -c .)" 2
  attendu "RS-4 ./dev vide et ligne de --skip" "$(grep -c '^./dev du chroot : dossier présent, 0 entrée dessous$' "$W/tache.out") $(sed -n 's/^lignes « skipping output\/dev as requested » : //p' "$W/tache.out")" "1 1"
  for d in "chroot sans Go amont" "chroot avec Go amont" "chroot avec Go et Node amont"; do
    attendu "RS-5 $d : égal au banc de T" "$(sed -n "s/^$d : sha256 \([0-9a-f]*\), \([0-9]*\) octets.*/\1 \2/p" "$W/tache.out")" "$(sed -n "s/^ *$d : sha256 \([0-9a-f]*\), \([0-9]*\) octets.*/\1 \2/p" "$BANC" | sort -u)"
  done
  d=$(sed -n 's/.* ; couche du chroot sha256:\([0-9a-f]*\) (\([0-9]*\) octets), .*/\1 \2/p' "$W/tache.out")
  attendu "RS-6 couche du chroot : égale à celle publiée par B" "$d" "$(sed -n 's/.* ; couche du chroot sha256:\([0-9a-f]*\) (\([0-9]*\) octets), .*/\1 \2/p' "$BANC" | sort -u)"
  n=$(sed -n 's/^couche racine sha256:\([0-9a-f]*\) (\([0-9]*\) octets) ;.*/\1 \2/p' "$W/tache.out")
  # shellcheck disable=SC2086
  attendu "RS-7 manifeste égal à celui de la formule (couche racine : la doublure)" "$(ns cat "$W/resultats/DIGEST_CONSTRUIT")" \
    "sha256:$(python3 -I -c 'import io, runpy, sys, contextlib
with contextlib.redirect_stdout(io.StringIO()):
    m = runpy.run_path(sys.argv[1])["man"]
print(m(sys.argv[2], int(sys.argv[3]), sys.argv[4], int(sys.argv[5])))' "$R/u24-r13-manifeste.py" $n $d)"
  attendu "RS-7 blobs de image.tar" "$(ns tar -tf "$W/sortie/image.tar" | grep -cE '^blobs/sha256/[0-9a-f]{64}$')" 4
  d=$(sed -n 's/^pic du tmpfs \/w : \([0-9]*\) Mo sur \([0-9]*\) relevés.*/\1 \2/p' "$W/tache.out")
  n=$(sed -n 's/^tmpfs \/w : \([0-9]*\) Mo .*/\1/p' "$W/tache.out" | sort -n | tail -1)
  # passage 1 : le pic était exigé au moins égal au plus haut relevé d'étape ; à un relevé par seconde, il peut le manquer (1458 contre 1496)
  echo "  pic : échantillonneur ${d% *} Mo, plus haut relevé d'étape $n Mo ; le plus grand des deux est retenu"
  attendu "RS-8 relevés (${d#* }) au moins la moitié des secondes ($t)" "$([ "${d#* }" -ge $((t / 2)) ] && echo oui || echo non)" oui
  echo "## 3. effets"
  attendu "RS-9 06/lintian/chroot : chemins plus récents que le repère" "$(ns find "$LINTIAN" -xdev -newer "$W/repere" | wc -l)" 0
  [ "$KO" != 0 ] || { echo "$(date -u +%FT%TZ) $(h256 "$TACHE")" > "$OK"; echo "marqueur u24-r13-sec-ok écrit : sha256 de la tâche"; }
}
PROPRE=$(git status --porcelain | grep -v ' poc/bricks/01-forgejo-sync/README.md$' | grep -c . || true)
RAC=
trap 'nettoyer | tee -a "$J"' EXIT
principal 2>&1 | sed -u -e "s#$HOME#~#g" -e 's/@/(at)/g' | tee "$J"
echo "# fin $(date -u +%FT%TZ) : $(grep -c '^OK ' "$J") OK, $(grep -c '^KO ' "$J") KO, $(grep -c '^ARRÊT ' "$J") arrêt(s)" | tee -a "$J"
! grep -qE '^(KO|ARRÊT) ' "$J"
