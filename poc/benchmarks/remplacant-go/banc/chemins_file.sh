#!/usr/bin/env bash
# Entrées file sur de vrais verrous (scénarios de Hermeto ; cadrage-chemins-file.md) : yarn 1 (yarn_classic_e2e, file: et ./),
# pnpm (pnpm_e2e_v10, tarball: file:) et uv (uv_sdist_only_sources, source path). closure fetch sous unshare -rn : la lecture
# (où le contrôle a lieu) précède tout téléchargement.
#   admis  : le verrou d'origine ne doit pas être refusé pour son chemin local (le réseau absent fait échouer la suite) ;
#   refusé : le même chemin envoyé hors de la racine (../../../hors/…) doit l'être, pour cette raison.
# Usage : bash chemins_file.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2; mkdir -p "$W"
S=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration
cas() {  # $1 nom, $2 type, $3 scénario, $4 verrou, $5 motif sed (chemin dans la racine -> hors de la racine)
  for v in admis refuse; do
    local d=$W/$1-$v; cp -r "$S/$3/in" "$d"
    if [ $v = refuse ]; then sed -i -E "$5" "$d/$4"; fi
    timeout 300 unshare -rn "$B" fetch "$d" "$d.out" "[{\"type\": \"$2\"}]" > "$d.log" 2>&1
    local r=$? n; n=$(grep -cE 'local path not in a plain relative form|path outside the sources' "$d.log")
    if [ $v = admis ]; then [ "$n" = 0 ] && echo "OK $1 admis : lecture passée (code $r, la suite échoue faute de réseau)" || echo "KO $1 admis : $(grep -m1 -oE 'REFUSED.*' "$d.log" | cut -c1-150)"
    else [ "$n" != 0 ] && [ $r != 0 ] && echo "OK $1 refusé : $(grep -m1 -oE '(local path|path outside)[^;]*' "$d.log" | cut -c1-150)" || echo "KO $1 refusé : code $r ; $(tail -1 "$d.log" | cut -c1-150)"; fi
  done
}
cas yarn1 yarn yarn_classic/scenarios/yarn_classic_e2e yarn.lock 's#resolved "file:external-packages/#resolved "file:../../../hors/#'
cas yarn1-point yarn yarn_classic/scenarios/yarn_classic_e2e yarn.lock 's#resolved "\./external-packages/#resolved "./../../../hors/#'
cas pnpm pnpm pnpm/scenarios/pnpm_e2e_v10 pnpm-lock.yaml 's#tarball: file:is-number#tarball: file:../../../hors/is-number#'
cas uv uv uv/scenarios/uv_sdist_only_sources uv.lock 's#path = "vendor/localpkg#path = "../../../hors/localpkg#'
