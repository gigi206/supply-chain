#!/usr/bin/env bash
# Phase 1 des mesures du chapitre pnpm (cadrage-pnpm-binaire.md, section 5, prédictions écrites avant ce script) : sans réseau
# (unshare -rn), vrai pnpm 12.26.0, environnement vidé et dossiers de pnpm sous le banc.
#   PB-O  : pnpm help fetch | install | store | config, dans un dossier vide ;
#   PB-V  : pnpm fetch sur pnpm-ni (épingle pnpm@11.20.0), réglages par défaut ;
#   PB-V2 : même chose, bascule coupée par pnpm_config_manage_package_manager_versions=false, puis par --pm-on-fail=ignore ;
#   PB-V3 : les deux coupures sur pnpm-defu (épingle pnpm@10.33.4).
# Aucune phase réseau ici : elle ne sera écrite qu'avec une coupure prouvée.
# Passage 2 (cadrage, additif du passage 1) : PB-V2b et PB-V3 seulement, avec pnpm_config_fetch_retries=0.
# Usage : bash pnpm_binaire1.sh <dossier de travail neuf> [2]
set -u
W=$1; P=${2:-1}
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
REP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "début $REP ; pnpm $(sha256sum "$PN" | cut -c1-16)"
mkdir -p "$W/bin"; ln -s "$PN" "$W/bin/pnpm"
# lance : $1 nom du cas, $2 dossier courant, puis variables (NOM=valeur) et arguments de pnpm ; sortie $W/$1/log, code rendu
lance() {
  local n=$1 cwd=$2; shift 2
  local d=$W/$n; mkdir -p "$d"/{home,config,cache,data,state,pnpm-home}
  local e=(env -i ${RET:+"$RET"} "PATH=$W/bin" "HOME=$d/home" "XDG_CONFIG_HOME=$d/config" "XDG_CACHE_HOME=$d/cache" "XDG_DATA_HOME=$d/data"
    "XDG_STATE_HOME=$d/state" "PNPM_HOME=$d/pnpm-home")
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do e+=("$1"); shift; done
  (cd "$cwd" && unshare -rn strace -f -o "$d/strace" -e trace=execve,connect "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1)
}
bilan() {  # $1 nom, $2 code
  local d=$W/$1
  local ex; ex=$(grep -oE 'execve\("[^"]*"' "$d/strace" | sed -E 's/execve\("//; s/"$//' | sed "s#$HOME#~#g" | sort | uniq -c | tr -s ' ' | tr '\n' ';')
  local co; co=$(grep -c -E 'connect\(.*AF_INET' "$d/strace")
  echo "$1 : code $2 ; execve :$ex ; connect AF_INET* : $co ; mentions 11.20.0 / 10.33.4 : $(grep -c -E '11\.20\.0|10\.33\.4' "$d/log") ; fin : $(grep -v '^\s*$' "$d/log" | tail -3 | tr '\n' ' ' | sed "s#$HOME#~#g; s#$W#<W>#g" | cut -c1-300)"
}
mkdir -p "$W/vide"
RET=; [ "$P" = 2 ] && RET=pnpm_config_fetch_retries=0
copie() { cp -r "$F/$1/depot" "$W/$2"; rm -rf "$W/$2/.git"; }
if [ "$P" = 1 ]; then
for c in fetch install store config; do lance "PB-O-$c" "$W/vide" help "$c"; r=$?; echo "== PB-O help $c (code $r)"; sed "s#$HOME#~#g" "$W/PB-O-$c/log"; done
copie pnpm-ni ni-V; lance PB-V "$W/ni-V" fetch --store-dir "$W/PB-V/store"; bilan PB-V $?
copie pnpm-ni ni-V2a; lance PB-V2a "$W/ni-V2a" pnpm_config_manage_package_manager_versions=false fetch --store-dir "$W/PB-V2a/store"; bilan PB-V2a $?
fi
copie pnpm-ni ni-V2b; lance PB-V2b "$W/ni-V2b" fetch --pm-on-fail=ignore --store-dir "$W/PB-V2b/store"; bilan PB-V2b $?
copie pnpm-defu defu-V; lance PB-V3-0 "$W/defu-V" fetch --store-dir "$W/PB-V3-0/store"; bilan PB-V3-0 $?
copie pnpm-defu defu-Va; lance PB-V3a "$W/defu-Va" pnpm_config_manage_package_manager_versions=false fetch --store-dir "$W/PB-V3a/store"; bilan PB-V3a $?
copie pnpm-defu defu-Vb; lance PB-V3b "$W/defu-Vb" fetch --pm-on-fail=ignore --store-dir "$W/PB-V3b/store"; bilan PB-V3b $?
echo "écrit depuis $REP sous les dossiers de pnpm de l'hôte : $(find "$HOME/.local/share/pnpm" "$HOME/.cache/pnpm" "$HOME/.local/state/pnpm" "$HOME/.local/share/mise/installs/aqua-pnpm-pnpm" -newermt "$REP" | wc -l) ; ~/.config/pnpm : $([ -e "$HOME/.config/pnpm" ] && echo présent || echo absent)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
