#!/usr/bin/env bash
# Garde du rejeu de zéro : écrit garde-rejeu/principale.patch, puis l'éprouve (cadrage-garde-rejeu.md, GR-0 à GR-14). rejeu.sh ne tourne
# que dans deux clones jetables, sous env -i, HOME déplacé, mise et virsh factices en tête de PATH. Ni VM, ni cluster, ni réseau.
# Usage (racine du worktree) : mise exec -- bash poc/benchmarks/remplacant-go/banc/garde_rejeu.sh
# shellcheck disable=SC2015,SC2016  # « A && B || C » voulu ; motifs littéraux
set -uo pipefail
export LC_ALL=C
ici=$(cd "$(dirname "$0")/.." && pwd); D=$(git -C "$ici" rev-parse --show-toplevel); cd "$D" || exit 1
PRINC=$(git rev-parse "${PRINC:-claude/focused-fermi-ul5y20}"); G=$ici/garde-rejeu; BR=poc/bricks; T8=$BR/08-trust-plane
V=$HOME/.cache/supply-chain-poc; PDEPOT=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go" garde.XXXXXX) || exit 1; N=0; KO=0
trap 'chmod -R u+w -- "${W:?}"; rm -r -f --one-file-system -- "${W:?}"' EXIT
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
etat() { (cd "$V" && find 05/rejeu-entrees 07a/secrets 08/telechargements 08/secrets 08b/telechargements 19 19b w/b03 w/b04-1.26.11 03/f2/cloture.txt -printf '%p %s %m %T@\n' | sort | sha256sum | cut -c1-16); }
outils() { (cd "$V" && find 08/kyverno-correctif/v1.19.2 08/kyverno-correctif/gomodcache outils/gomodcache/golang.org outils/hermeto 07a/telechargements -printf '%p %s %m %T@\n' | sort | sha256sum | cut -c1-16); }
princ() { git -C "$PDEPOT" status --porcelain -- poc/bricks/08-trust-plane mise.toml | sha256sum | cut -c1-16; }   # les dossiers visés : une autre session écrit ailleurs
cloner() { git clone -q --shared --no-checkout "$(git rev-parse --path-format=absolute --git-common-dir)" "$1" && git -C "$1" checkout -q --detach "$PRINC"; }
echo "# garde_rejeu.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) ; worktree $(git rev-parse --short=8 HEAD) ; principale ${PRINC:0:8} ; entrees-hote.sh $(sha256sum < "$G/entrees-hote.sh" | cut -c1-16)"
e0=$(etat); u0=$(outils); p0=$(princ); av=$W/avant; ap=$W/apres; cloner "$av"; cloner "$ap"

# --- correctif : un fichier neuf et un appel, avant les contrôles d'entrée de la 05 et de la 07d
install -m 0755 "$G/entrees-hote.sh" "$ap/$T8/entrees-hote.sh"
/usr/bin/python3 -I - "$ap/$T8/rejeu.sh" <<'P' || exit 1
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read(); a = 'if [ -n "${TAG_05:-}" ] && [ "$DISTRO" = rke2 ] && [ "$RESEAU" = cilium ]; then   # M5b'
assert s.count(a) == 1
s = s.replace(a, '''# Additif du 2026-12-28 (pertes sur l'hôte du 11/12/2026) : entrées lues après la destruction, relues avant elle sous toutes les
# distributions ; les gardes qui suivent ne valent que sous RKE2 et Cilium. Avant elles : un refus ne consomme ni TAG_05 ni TAG_07D.
# Sautée si la reprise (DEPUIS=) saute le démontage.
if [ -z "$DEPUIS" ] || [ "$DEPUIS" = démontage ]; then
  "$here/entrees-hote.sh" || { echo "KO   entrées de l'hôte (entrees-hote.sh, DISTRO=$DISTRO) : rien n'est démonté" >&2; exit 1; }
fi
''' + a)
open(p, "w", encoding="utf-8").write(s)
P
git -C "$ap" add -A; git -C "$ap" diff --cached --no-color > "$G/principale.patch"
attendu "correctif : fichiers, lignes ajoutées à rejeu.sh, retirées" "$(git -C "$ap" diff --cached --name-only | wc -l) $(git -C "$ap" diff --cached --numstat -- $T8/rejeu.sh | cut -f1,2 | tr '\t' ' ')" "2 6 0"
attendu "shellcheck des deux scripts" "$(shellcheck -S warning "$ap/$T8/rejeu.sh" "$ap/$T8/entrees-hote.sh" | wc -l)" 0

# --- banc : factices, cache copié
mkdir -p "$W/bin" "$W/vide" "$W/home/.cache/supply-chain-poc"; H=$W/home/.cache/supply-chain-poc
printf '#!/bin/bash\nprintf "mise %%s\\tDISTRO=%%s\\n" "$*" "${DISTRO-absent}" >> "$APPELS"\n' > "$W/bin/mise"
printf '#!/bin/bash\necho virsh >> "$APPELS"; exit 1\n' > "$W/bin/virsh"
chmod 0755 "$W/bin/mise" "$W/bin/virsh"
for x in "$av" "$ap"; do for f in 06-deb-sbuild/rejeu-entrees.sh 07a-sbom-grype/vex-openbao.sh; do
  printf '#!/bin/bash\nprintf "direct %%s %%s\\n" "${0##*/}" "$*" >> "$APPELS"\n' > "$x/$BR/$f"; chmod 0755 "$x/$BR/$f"; done; done
cas() { # nom clone variables… : code dans $C, appels dans $W/<nom>.appels
  local n=$1 c=$2; shift 2; : > "$W/$n.appels"
  env -i HOME="${HB:-$W/home}" PATH="$W/bin:/usr/bin:/bin" APPELS="$W/$n.appels" "$@" bash "$c/$T8/rejeu.sh" banc > "$W/$n.out" 2>&1; C=$?; sleep 0.3
  sed -i "s#$c#CLONE#g" "$W/$n.appels"; }
detruit() { grep -c 'confiance:vm -- detruire' "$W/$1.appels"; }
R2=(DISTRO=rke2 TAG_07D=banc ACCORD=banc TAG_05=banc POUSSER_VSA=1 REJOUER_09=1)

echo "## GR-0 isolement"
iso=$(env -i PATH="$W/bin:/usr/bin:/bin" bash -c 'type -P mise virsh' | sed "s#$W#~W#" | paste -sd' ')
attendu "GR-0 mise et virsh atteints" "$iso" "~W/bin/mise ~W/bin/virsh"
[ "$iso" = "~W/bin/mise ~W/bin/virsh" ] || exit 1
attendu "GR-0 chemins absolus de mise, virsh, ssh ou kubectl dans rejeu.sh" "$(grep -vE '^ *#' "$ap/$T8/rejeu.sh" | grep -cE '(/bin/|/shims/)(mise|virsh|ssh|kubectl)')" 0
attendu "GR-0 scripts appelés sans mise, hors garde et distro.sh" "$(grep -vE '^ *#' "$ap/$T8/rejeu.sh" | sed 's/  *#.*//' | grep -v 'mise ' | grep -E '\$(here|b0[0-9a-z]+)/' | grep -oE '[a-z0-9-]+\.sh' | grep -vE '^(entrees-hote|distro)\.sh$' | sort -u | paste -sd' ')" "rejeu-entrees.sh vex-openbao.sh"

echo "## GR-1 avant le correctif, sans variable, cache vide"
HB=$W/vide cas gr1 "$av"; attendu "GR-1 destruction appelée" "$(detruit gr1)" 1

echo "## cache jetable : copie, sans lien dur"
for x in 05/rejeu-entrees 07a/secrets 08/telechargements/debian 08/telechargements/cilium 08/telechargements/oci 08b/telechargements 19/amont 19b/amont w/b03/canon w/b03/build-apres/web/dist w/b04-1.26.11/app-layout \
  08/kyverno-correctif/v1.19.2 08/kyverno-correctif/gomodcache outils/hermeto outils/busybox outils/buildkit-nix outils/runc-nix; do
  mkdir -p "$H/$(dirname "$x")"; cp -a "$V/$x" "$H/$x"; done
gm=outils/gomodcache; mkdir -p "$H/$gm/golang.org" "$H/$gm/cache/download/golang.org/toolchain/@v"
for x in 9 10 11; do x=v0.0.1-go1.26.$x.linux-amd64; cp -a "$V/$gm/golang.org/toolchain@$x" "$H/$gm/golang.org/"; cp -a "$V/$gm/cache/download/golang.org/toolchain/@v/$x.ziphash" "$H/$gm/cache/download/golang.org/toolchain/@v/"; done
mkdir -p "$H/03/f2" "$H/08/telechargements/k3s" "$H/07a/telechargements"; cp "$V/03/f2/cloture.txt" "$H/03/f2/"
(umask 077; for x in 10/secrets/zot-poc-replay 09/secrets/zot-poc-lien; do mkdir -p "$H/${x%/*}"; echo banc > "$H/$x.password"; printf '%s:$2b$12$%053d\n' "${x##*zot-}" 0 > "$H/$x.htpasswd"; done)   # valeurs factices
k=$H/08/telechargements/k3s; echo binaire > "$k/k3s"; echo images > "$k/k3s-airgap-images-amd64.tar.zst"
for x in "K3S_SHA $k/k3s" "K3S_IMG_SHA $k/k3s-airgap-images-amd64.tar.zst"; do read -r n f <<< "$x"
  sed -i "s/^$n=[0-9a-f]*/$n=$(sha256sum < "$f" | cut -c1-64)/" "$ap/$T8/k3s.sh"; done
t7=$H/07a/telechargements; echo grype > "$t7/grype_0.104.1_linux_amd64.tar.gz"; echo syft > "$t7/syft_1.38.0_linux_amd64.tar.gz"   # absentes de l'hôte : fabriquées
for x in "GRYPE_TGZ_SHA $t7/grype_0.104.1_linux_amd64.tar.gz" "SYFT_TGZ_SHA $t7/syft_1.38.0_linux_amd64.tar.gz"; do read -r n f <<< "$x"
  sed -i "s/^$n=[0-9a-f]*/$n=$(sha256sum < "$f" | cut -c1-64)/" "$ap/$BR/07a-sbom-grype/plateforme.sh"; done
attendu "fichiers liés en dur" "$(find "$H" -type f -links +1 | wc -l)" 0

echo "## GR-2 cache complet : mêmes appels qu'avant"
cas k0 "$av"; cas k1 "$ap"; attendu "GR-2 k3s : code, destruction, appels identiques" "$C $(detruit k1) $(cmp -s "$W/k0.appels" "$W/k1.appels" && wc -l < "$W/k1.appels")" "0 1 $(wc -l < "$W/k0.appels")"
cas r0 "$av" "${R2[@]}"; cas r1 "$ap" "${R2[@]}"; attendu "GR-2 rke2 : code, destruction, appels identiques" "$C $(detruit r1) $(cmp -s "$W/r0.appels" "$W/r1.appels" && wc -l < "$W/r1.appels")" "0 1 $(wc -l < "$W/r0.appels")"
grep -h '^bilan : ' "$W/k1.out" "$W/r1.out" | sed 's/^/     /'

echo "## GR-3 chaque entrée retirée, puis altérée"
o=$H/08/telechargements; a4=$H/w/b04-1.26.11/app-layout/blobs/sha256; gr=$o/oci/graines/builds/builders/sbuild-debian13; m4=$H/05/rejeu-entrees
sig() { python3 -I -c 'import json,sys; print([e["digest"][7:] for e in json.load(open(sys.argv[1]+"/index.json"))["manifests"] if (e.get("annotations") or {}).get("org.opencontainers.image.ref.name","").endswith(sys.argv[2])][0])' "$gr" "$1"; }
grand() { find "$1" -type f -printf '%s %p\n' | sort -n | tail -1 | cut -d' ' -f2-; }
COMMUNES="image Debian|$o/debian/debian-13-generic-amd64-20261026-2643.qcow2
Cilium, chart et deux|$o/cilium/cilium-amd64.tar
Cilium, chart et deux|$o/cilium/operator-generic-amd64.tar
Cilium, chart et deux|$o/cilium/sums.txt
image de sample-app|$a4/f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
image de sample-app|$(grand "$a4")
03, canon/deps|$(find "$H/w/b03/canon/deps" -type f | sort | head -1)
03, sources|$H/w/b03/canon/source/go.mod
03, chemins Nix|$H/03/f2/cloture.txt
19, Prometheus|$(find "$H/19/amont" -name 'prometheus*')
19, Alertmanager|$(find "$H/19/amont" -name 'alertmanager*')
19b, LOKI|$H/19b/amont/loki-linux-amd64.zip
19b, ALLOY|$H/19b/amont/alloy-linux-amd64.zip
19b, GRAFANA|$(find "$H/19b/amont" -name 'grafana*')
OpenBao, mot de passe|$H/07a/secrets/openbao-proprietaire.password
Zot, ligne htpasswd|$H/07a/secrets/zot-poc-vex.htpasswd
graine sbuild|$(grand "$gr/blobs")
graine sbuild|$gr/blobs/sha256/$(sig .sig)
graine sbuild|$gr/blobs/sha256/$(sig .att)
layout de M4a|$m4/m4a-05/layout-1/blobs/sha256/41c639b7f0f283cb245c61b315cc6f7842a00dc5d7a6819d5b96d08b3db3a5b8
banc-digest-o|$m4/m1bt-20-05/banc-digest-o
banc-digest-b|$m4/m1bt-20-05/banc-digest-b
07a, archive Grype|$t7/grype_0.104.1_linux_amd64.tar.gz
07a, archive Syft|$t7/syft_1.38.0_linux_amd64.tar.gz
chaîne Go, voie D|$H/$gm/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64/LICENSE
chaîne Go, F2|$H/$gm/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/src/cmd/go.mod
chaîne Go, Kyverno|$H/$gm/golang.org/toolchain@v0.0.1-go1.26.9.linux-amd64/LICENSE
Kyverno, sources|$H/08/kyverno-correctif/v1.19.2/README.md
Kyverno, sources|$H/08/kyverno-correctif/v1.19.2/CHANGELOG.md
Kyverno, modules|$(find "$H/08/kyverno-correctif/gomodcache/github.com/spf13" -path '*cobra@*/command.go' | head -1)
pip de Hermeto|$H/outils/hermeto/bin/pip
busybox|$H/outils/busybox
BuildKit et runc|$H/outils/buildkit-nix
BuildKit et runc|$H/outils/runc-nix"
K3S="k3s, binaire|$k/k3s
k3s, images|$k/k3s-airgap-images-amd64.tar.zst"
b8=$H/08b/telechargements
RKE2="RKE2, archive|$b8/rke2.linux-amd64.tar.gz
RKE2, images|$b8/rke2-images-core.linux-amd64.tar.zst
RKE2, CoreDNS|$(find "$b8" -maxdepth 1 -name 'rke2-coredns*.tgz')
RKE2, metrics|$(find "$b8" -maxdepth 1 -name 'rke2-metrics*.tgz')
RKE2, manifeste|$b8/local-path-storage.yaml
RKE2, kube-bench|$(find "$b8" -maxdepth 1 -name 'kube-bench*')
RKE2, local-path et|$b8/busybox-amd64.tar
RKE2, local-path et|$b8/local-path-amd64.tar
Zot, compte poc-replay|$H/10/secrets/zot-poc-replay.password
Zot, compte poc-replay|$H/10/secrets/zot-poc-replay.htpasswd
Zot, compte poc-lien|$H/09/secrets/zot-poc-lien.password
Zot, compte poc-lien|$H/09/secrets/zot-poc-lien.htpasswd"
alterer() { # un octet changé ; lien vers le store Nix : lien mort ; mot de passe de Zot : vidé ; liste Nix : un chemin absent en plus ; mot de passe : droits ouverts (sa valeur n'a pas d'empreinte)
  [ ! -L "$1" ] || { ln -sfn /nix/store/absent "$1"; return; }
  case ${1##*/} in
    zot-*.password) : > "$1" ;;
    cloture.txt) echo /nix/store/absent >> "$1" ;;
    openbao-proprietaire.password) chmod 0644 "$1" ;;
    *) printf '\001' | dd of="$1" bs=1 conv=notrunc status=none ;;
  esac; }
retablir() { rm -f -- "${1:?}"; cp -p -P -T "$W/garde" "$1"; }
serie() { # distribution liste variables…
  local d=$1 l=$2 n f m t=0 bon=0; shift 2
  while IFS='|' read -r n f; do for m in retirée altérée; do t=$((t + 1)); [ -e "$f" ] || { echo "     $d, $n : fichier du banc introuvable"; continue; }
    rm -f -- "${W:?}/garde"; cp -p -P -T "$f" "$W/garde"; chmod u+w "$(dirname "$f")"; [ -L "$f" ] || chmod u+w "$f"; if [ $m = retirée ]; then rm -f -- "${f:?}"; else alterer "$f"; fi
    cas s "$ap" "$@"; retablir "$f"
    if [ "$C $(detruit s) $(grep '^KO' "$W/s.out" | grep -vc "^KO   entrées de l'hôte (entrees-hote.sh") $(grep -c "^KO   $n" "$W/s.out") $(grep -c "rien n'est démonté" "$W/s.out") $(wc -l < "$W/s.appels")" = "1 0 1 1 1 0" ]; then bon=$((bon + 1))
    else echo "     $d, $n $m (${f##*/}) : code $C, destruction $(detruit s) ; $(grep '^KO' "$W/s.out" | cut -c1-110 | paste -sd';')"; fi; done; done <<< "$l"
  attendu "GR-3 $d : cas arrêtés avant la destruction, un seul écart, bon motif, aucun appel à mise" "$bon" "$t"; }
serie k3s "$COMMUNES
$K3S"
serie rke2 "$COMMUNES
$RKE2" "${R2[@]}"
# Entrées liées : deux contrôles les relisent, donc deux écarts attendus
for x in "Cilium, chart|$o/cilium/cilium-1.20.4.tgz" "03, web/dist|$(find "$H/w/b03/build-apres/web/dist" -type f | sort | head -1)" \
  "Kyverno, fichier du correctif|$H/08/kyverno-correctif/v1.19.2/pkg/image/verifiers/ivpol/cosign/opts.go"; do n=${x%%|*}; f=${x#*|}
  rm -f -- "${W:?}/garde"; cp -p -P -T "$f" "$W/garde"; chmod u+w "$f"; alterer "$f"; cas s "$ap"; retablir "$f"
  attendu "GR-3 $n altéré (lu par deux contrôles) : code, destruction, écarts" "$C $(detruit s) $(grep '^KO' "$W/s.out" | grep -vc "^KO   entrées de l'hôte (entrees-hote.sh")" "1 0 2"; done
cas k2 "$ap"; attendu "GR-3 cache rétabli : code, destruction" "$C $(detruit k2)" "0 1"

echo "## GR-4 vrai cache, lecture seule, scripts de la principale"
cloner "$W/vrai"; install -m 0755 "$G/entrees-hote.sh" "$W/vrai/$T8/entrees-hote.sh"
for x in "rke2 1 2 0" "k3s 1 4 2"; do read -r d c n m <<< "$x"; DISTRO=$d "$W/vrai/$T8/entrees-hote.sh" > "$W/v-$d.txt" 2>&1; r=$?
  attendu "GR-4 $d : code, écarts, dont archives k3s" "$r $(grep -c '^KO' "$W/v-$d.txt") $(grep -c '^KO   k3s, ' "$W/v-$d.txt")" "$c $n $m"; grep -E '^(bilan|KO)' "$W/v-$d.txt" | sed 's/^/     /'; done

echo "## GR-5 reprise, GR-6 flannel, GR-7 épingle"
HB=$W/vide cas d0 "$av" DEPUIS=J2; HB=$W/vide cas d1 "$ap" DEPUIS=J2
attendu "GR-5 DEPUIS=J2, cache vide : code, destruction, garde, appels identiques" "$C $(detruit d1) $(grep -c '^# entrees-hote' "$W/d1.out") $(cmp -s "$W/d0.appels" "$W/d1.appels" && echo oui)" "0 0 0 oui"
HB=$W/vide cas d2 "$ap" DEPUIS=démontage; attendu "GR-5 DEPUIS=démontage, cache vide : code, destruction, garde" "$C $(detruit d2) $(grep -c '^# entrees-hote' "$W/d2.out")" "1 0 1"
mv "$o/cilium" "$W/cil"; cas f1 "$ap" RESEAU=flannel; attendu "GR-6 k3s et flannel sans Cilium : code, destruction" "$C $(detruit f1)" "0 1"
cas f2 "$ap" RESEAU=flannel DISTRO=rke2; attendu "GR-6 rke2 et flannel sans Cilium : code, destruction, écarts de Cilium" "$C $(detruit f2) $(grep -c '^KO   Cilium' "$W/f2.out")" "1 0 2"; mv "$W/cil" "$o/cilium"
sed -i 's/^ARBRE_DEPS=/ARBRE_FERMETURE=/' "$ap/$T8/voie-d.sh"; cas p1 "$ap"; attendu "GR-7 épingle renommée : code, destruction, motif" "$C $(detruit p1) $(grep -c '^KO   03, canon/deps : épingle introuvable' "$W/p1.out")" "1 0 1"
sed -i 's/^ARBRE_FERMETURE=/ARBRE_DEPS=/; s/^APP_REF=/APP_REFERENCE=/' "$ap/$T8/voie-d.sh"; cas p2 "$ap"; attendu "GR-7 épingle d'image renommée : code, destruction, motif" "$C $(detruit p2) $(grep -c '^KO   image de sample-app (app-layout) : épingle introuvable' "$W/p2.out")" "1 0 1"

echo "## GR-8 application du correctif"
for x in "a $G/principale.patch $ici/bascule/principale.patch" "b $ici/bascule/principale.patch $G/principale.patch"; do read -r n f g <<< "$x"; cloner "$W/$n"
  r=$(git -C "$W/$n" apply --index "$f" 2>&1 && git -C "$W/$n" apply --index "$g" 2>&1 && echo appliqués); attendu "GR-8 ordre $n" "$r" appliqués; done
attendu "GR-8 même arbre dans les deux ordres" "$(git -C "$W/a" write-tree)" "$(git -C "$W/b" write-tree)"

echo "## GR-9 banc de branchement existant"
bb=$T8/resultats/rejeu-go-amont-branchement-banc.sh
for x in 0 1; do cloner "$W/bb$x"; [ $x = 0 ] || { git -C "$W/bb1" apply "$G/principale.patch"; sed -i 's#^for f in 06-deb-sbuild/rejeu-entrees.sh 07a-sbom-grype/vex-openbao.sh; do#printf "\#!/bin/bash\\n" > "$BR/08-trust-plane/entrees-hote.sh"; chmod 0755 "$BR/08-trust-plane/entrees-hote.sh"\n&#' "$W/bb1/$bb"; }
  git -C "$W/bb$x" add -A; git -C "$W/bb$x" -c user.name=banc -c user.email=banc@example.invalid -c commit.gpgsign=false commit -qm banc --allow-empty; mkdir -p "$W/hb$x"
  (cd "$W/bb$x" && HOME=$W/hb$x PASSAGE=9 bash "$bb") > "$W/bb$x.txt" 2>&1; echo "code $?" >> "$W/bb$x.txt"; done
norme() { grep -E '^(OK|KO|##|code|bilan)' "$1" | sed -E "s#$W/[a-z0-9]+##g"; }
attendu "GR-9 même bilan avant et après, OK et KO" "$(diff <(norme "$W/bb0.txt") <(norme "$W/bb1.txt") > /dev/null && echo identique) $(grep -c '^OK' "$W/bb1.txt") $(grep -c '^KO' "$W/bb1.txt")" "identique $(grep -c '^OK' "$W/bb0.txt") $(grep -c '^KO' "$W/bb0.txt")"
diff <(norme "$W/bb0.txt") <(norme "$W/bb1.txt") | head -5 | cut -c1-200; tail -2 "$W/bb1.txt" | sed "s#$W#~W#g;s/^/     /" | cut -c1-200

echo "## GR-10 rien d'autre n'a changé"
attendu "GR-10 vrai cache" "$(etat)" "$e0"; attendu "GR-10 principale, 08-trust-plane et mise.toml" "$(princ)" "$p0"
attendu "GR-14 Kyverno, chaînes Go, Hermeto, 07a/telechargements" "$(outils)" "$u0"
attendu "GR-10 virsh appelé" "$(cat "$W"/*.appels | grep -c '^virsh')" 0
echo "bilan : $N contrôles, $KO écart(s) ; $(date -u +%Y-%m-%dT%H:%M:%SZ)"
[ "$KO" = 0 ]
