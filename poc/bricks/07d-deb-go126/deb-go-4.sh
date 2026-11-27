#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (27/11/2026), pas R2 : COPIE de deb-go.sh (sur avis du conseiller), qui reste figé sur la 1.0.0-3.
# Changements, tous consignés par le diff (resultats/revision-4-predictions.md) : dossier de travail 07d/deb-go-4 (deb-go.sh efface
# 07d/deb-go par des find à racine littérale, et construction-go.sh le lit) ; journaux deb-go-4-<étape>.log ; packaging d4b7f14c
# (mesuré à la main, deux layouts) ; SOURCE_DATE_EPOCH du changelog 1.0.0-4 ; version 1.0.0-4 ; copyright validé d8a1747f épinglé
# (P2, A6 et U0) ; L1 sans les lignes N: ; deb neuf différent aussi du deb 1.0.0-3 (A4) ; L0 : deb égal à celui de la couche (analyse), .dsc égal à celui refait
# sur l'hôte (source-lintian-4-2.log) ; publier sous le tag neuf 07d-4 (R3), 07d gardé sur b11c99a9. scan : à ne pas rejouer si le
# binaire est inchangé (R8 le couvre).
# Brique 07d, étape 6 de la carte : deb de sample-app construit sur l'image de builder avec Go amont (627a3614, étape 5), depuis le
# packaging corrigé de la variante (packaging/, décision « Variante dans la 07d » du 26/11/2026). Première partie, écrite à sec le
# 26/11/2026 : packaging, entrées et pod d'essai avant toute signature (levier e). Les gabarits de la 06 sont rendus avec les
# nouvelles références ; rien n'est écrit sous les caches de la 06 (s4b-06, s4c-06, s4d-06 : lus seulement), que s4d3.sh et le
# rejeu lisent.
#   prealables  hôte seul, hors ligne : témoin du packaging de la 06 (copie de poc/packaging de HEAD poussée en layout local par
#               la commande de s4c.sh : f0ed7a71) ; variante égale au correctif appliqué à cette copie ; verrou de 158 lignes, égal
#               au verrou de HEAD moins les 4 paquets Go et à celui du banc ; digest du packaging corrigé dans deux layouts ;
#               construire-deb de la 06 rendu avec l'image 749d746c (égal au rendu du cache de s4d) et avec 627a3614 (une ligne
#               de différence) ; entrées d'essai : celles de s4d (reprise du 23/11) avec debian/ et verrou de la variante (modes
#               de preparer-deb) et le pool sans les 4 paquets Go ; script de l'essai tiré du rendu
#   admission   cluster, dry-run serveur (rien créé) : pod d'essai rendu accepté (webhooks compris), absent avant et après
#   essai       CLUSTER, ACCORD NOMMÉ (ACCORD='<réponse>') : pod Kata privilégié comme l'étape essai de s4d.sh (label
#               tekton.dev/task construire-deb, image 627a3614), entrées copiées par morceaux, script de construire-deb ; racine
#               de sbuild de l'image relevée avant ; image.tar, sbuild.out, /w/sortie et paquet source rapatriés ; journal de la
#               construction suffixé comme celui de l'étape ; pod supprimé
#   analyse     hôte seul : valeurs du journal de l'essai, deb extrait de image.tar, binaire, .buildinfo, contenu du deb,
#               comparés aux prédictions (écarts comptés, KO à la fin) ; digest attendu de l'artefact écrit pour la suite
#   lintian     hôte seul, hors réseau : lintian 2.122.0 de la racine de la 06 (comme lintian-go.sh) sur le paquet source et le
#               deb rapatriés de l'essai, avec --show-overrides
#   scan        hôte seul, réseau coupé pour Grype : base du 26/11 lue dans le vrai Zot en anonyme (comme scan-hote.sh), arbre
#               du deb de l'essai ; comparé au scan du deb go-1 du banc
#   publier     ÉCRITURE dans le vrai Zot (poc-ecriture), ACCORD NOMMÉ : packaging corrigé sous entrees/sample-app/packaging-deb:07d
#               (pas s4c : f0ed7a71 garde son tag), deux poussées, digest égal au layout local, tiré par digest et relu
# Prédictions : resultats/deb-go-predictions.md, commitées avant tout lancement.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/deb-go-4.sh <étape>   (journal : resultats/deb-go-4-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, W, KUBECONFIG
R=$h/resultats
PKGV=$h/packaging                                   # variante (correctif appliqué, commit bf5ad049)
D06=$h/../06-deb-sbuild
S4D=$W/s4d-06                                       # cache de s4d (reprise du 23/11) : lu, jamais écrit
BANC=$HOME/.cache/supply-chain-poc/07d/banc-pod     # banc de la 07d : lu, jamais écrit
T=$HOME/.cache/supply-chain-poc/07d/deb-go-4
mkdir -p "$T" "$R"

PKG06=sha256:f0ed7a71cfcc72e15f2c91d0ec6d81f4452bf6627d3dec40a5a7ceac6dcfe88f   # packaging en service (s4b.sh, s4d.sh)
PKGGO=sha256:d4b7f14ce56bd01f8ad9c198646e449b9383fa4f99e561a4de03613e2bdfe5d3   # packaging 1.0.0-4 (mesure à la main, 27/11 14:25:53Z)
TYPE=application/vnd.supply-chain.packaging-deb.v1                                # s4c.sh
BUILDER06=$REG/builds/builders/sbuild-debian13@sha256:749d746cc9e1a9cfa8c80feac8ff68eae96bd6752c73ae9e46b304c38ad0c590
BUILDER=$REG/builds/builders/sbuild-debian13@sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e   # étape 5
CHROOT=6e91a3c72bcf2c633231215b68d94799f104403db15e4e0e5a83ae8a711e7ff8   # racine de sbuild de 627a3614 (étape 5, comparaison)
DEB06=f66bbeb2aba31e5220b332ff3941697dce7660259aa182047a58e77f4f51892b    # deb en service (1.0.0-2)
DEBBANC=c665ebea47e750fbf1e2f17f191ab4e8fe9815e328f1784a08a2da5d1aa9806b  # deb go-1 du banc (debian/ de la variante G)
BINBANC=ce1a65029261632b1c816b467159e3a11a9f313f0373ef82133cb0f3f271ed24  # /usr/bin/sample-app du deb go-1 du banc
SDE=1795784193                                                            # 27/11/2026 12:56:33 UTC, changelog 1.0.0-4
DEB3=7d39e4281891213f60a6665d6214a10ea16e2f2de432389c2bad61bbb340f048    # deb 1.0.0-3 (essai et plateforme)
CR4=d8a1747ffc5499ca91c50744f331c679a0c42aa9db7c7b969e7e7fec2282310f     # copyright 1.0.0-4 validé (« Je valide », 14:22:37Z)
DSC4=cb3ac1caff2e6a5d5da6ecc7a2cb5f75c3b17302a49863df2f590cf94301b35c    # .dsc 1.0.0-4 reconstruit sur l'hôte APRÈS l'essai (source-lintian-4-3.log ;
#                                                                          37cb3aac du passage -2 était faux : dates de debian/)
LIMITES='{"cpu": "2", "memory": "6Gi"}'                                   # construire-deb, s4d.sh essai
MORCEAU_MIO=64
POD=essai-07d-deb
ECARTS=0
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
remplacer() { # source destination clé=valeur… : variables @CLE@ remplacées hors des commentaires (s4d.sh)
  python3 -I - "$@" <<'FIN'
import sys
src, dst, *kv = sys.argv[1:]
paires = [a.split('=', 1) for a in kv]
r = []
for ligne in open(src, encoding='utf-8').read().split('\n'):
    if not ligne.lstrip().startswith('#'):
        for k, v in paires:
            ligne = ligne.replace(f'@{k}@', v)
    r.append(ligne)
open(dst, 'w', encoding='utf-8').write('\n'.join(r))
FIN
  ! grep -n '@[A-Z_]*@' "$2" | grep -v '^[0-9]*:#' || { echo "KO   variable non rendue dans ${2##*/}" >&2; exit 1; }
}
pousser() { # dossier layout : digest du manifeste ; même commande que pousser() de s4c.sh, depuis un autre dossier
  local f=() x
  [ ! -e "$2" ] || { echo "KO   layout déjà présent : $2" >&2; exit 1; }
  while IFS= read -r x; do f+=("$x:$TYPE.file"); done < <(cd "$1" && { find debian -type f; echo verrou-deb.txt; } | sort)
  (cd "$1" && oras push --oci-layout --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE" \
    --annotation "org.opencontainers.image.created=1970-01-01T00:00:00Z" "$2:s4c" "${f[@]}")
}
pod_retirer() { kubectl delete pod -n builds "$1" --ignore-not-found --wait=false < /dev/null > /dev/null; echo "pod $1 supprimé"; }
copier_pod() { # pod fichier-hôte chemin-pod : morceaux de 64 Mio (banc-pod.sh, s4d.sh), taille après chaque morceau, sha256 final
  local n i k e m=$((MORCEAU_MIO * 1048576)) nb
  n=$(stat -c %s "$2"); nb=$(( (n + m - 1) / m )); [ "$nb" -gt 0 ] || nb=1
  kubectl exec -n builds "$1" -- sh -c ": > $3" < /dev/null
  for ((i = 0; i < nb; i++)); do
    k=$(( n - i * m < m ? n - i * m : m ))
    dd if="$2" bs=1M skip=$((i * MORCEAU_MIO)) count=$MORCEAU_MIO status=none \
      | timeout 120 kubectl exec -i -n builds "$1" -- sh -c "head -c $k >> $3" \
      || { pod_retirer "$1"; echo "KO   copie de ${2##*/}, morceau $((i + 1)) sur $nb" >&2; exit 1; }
    e=$(kubectl exec -n builds "$1" -- stat -c %s "$3" < /dev/null)
    [ "$e" = "$(( i * m + k ))" ] || { pod_retirer "$1"; echo "KO   copie de ${2##*/} : $e octets" >&2; exit 1; }
  done
  e=$(kubectl exec -n builds "$1" -- sha256sum "$3" < /dev/null | cut -c1-64)
  [ "$e" = "$(sha "$2")" ] && echo "OK   copie de ${2##*/} : $n octets en $nb morceau(x), sha256 conforme" \
    || { pod_retirer "$1"; echo "KO   copie de ${2##*/} : sha256 $e" >&2; exit 1; }
}

pod_json() { # fichier : pod d'essai (étape essai de s4d.sh, banc-pod.sh), image 627a3614
  jq -n --arg n "$POD" --arg i "$BUILDER" --argjson l "$LIMITES" '{
    apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "construire-deb"}},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      runtimeClassName: "kata",
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}}, {name: "e", emptyDir: {}}, {name: "o", emptyDir: {}}],
      containers: [{name: "essai", image: $i, command: ["sleep", "7200"],
        securityContext: {privileged: true, allowPrivilegeEscalation: true, runAsUser: 1000, runAsGroup: 1000, runAsNonRoot: true},
        resources: {requests: $l, limits: $l},
        volumeMounts: [{name: "w", mountPath: "/w"}, {name: "e", mountPath: "/e"}, {name: "o", mountPath: "/o"}]}]}}' > "$1"
}

etape_prealables() {
  local p=$T/p d1 d2 go
  find ~/.cache/supply-chain-poc/07d/deb-go-4/p ~/.cache/supply-chain-poc/07d/deb-go-4/layout-1 ~/.cache/supply-chain-poc/07d/deb-go-4/layout-2 -delete 2> /dev/null || true
  mkdir -p "$p/head" "$p/patch" "$p/E"
  # P1 : témoin du packaging de la 06
  git -C "$repo" archive HEAD poc/packaging/debian poc/packaging/verrou-deb.txt | tar -x -C "$p/head" --strip-components=2
  d1=$(pousser "$p/head" "$p/l-head-1"); d2=$(pousser "$p/head" "$p/l-head-2")
  attendu "P1 témoin : packaging de HEAD poussé depuis une copie, deux layouts" "$d1 $d2" "$PKG06 $PKG06"
  # P2 : variante = correctif appliqué à la copie ; verrou
  attendu "P2 variante sans modification hors commit" "$(git -C "$repo" status --porcelain -- "$PKGV" | wc -l)" 0
  cp -a "$p/head/." "$p/patch/"
  (cd "$p/patch" && patch -p1 --dry-run -s < "$h/correctif-go-amont.patch" && patch -p1 -s --no-backup-if-mismatch < "$h/correctif-go-amont.patch")
  attendu "P2 restes du correctif (.orig, .rej)" "$(find "$p/patch" -name '*.orig' -o -name '*.rej' | wc -l)" 0
  attendu "P2 variante du dépôt égale à HEAD corrigée" "$(diff -r "$p/patch" "$PKGV" > /dev/null && echo égal || echo différent)" égal
  attendu "P2 copyright de la variante = texte validé" "$(sha "$PKGV/debian/copyright")" "$CR4"
  attendu "P2 lignes du verrou de la variante" "$(grep -v '^#' "$PKGV/verrou-deb.txt" | grep -c .)" 158
  attendu "P2 paquets retirés du verrou de HEAD" "$(comm -23 <(sort "$p/head/verrou-deb.txt") <(sort "$PKGV/verrou-deb.txt") | awk '{print $1}' | paste -sd' ')" \
    "golang-1.24-go golang-1.24-src golang-go golang-src"
  attendu "P2 paquets ajoutés au verrou" "$(comm -13 <(sort "$p/head/verrou-deb.txt") <(sort "$PKGV/verrou-deb.txt") | wc -l)" 0
  attendu "P2 verrou égal à celui de la variante G du banc" "$(cmp -s "$PKGV/verrou-deb.txt" "$BANC/G/verrou-deb.txt" && echo égal || echo différent)" égal
  d1=$(pousser "$PKGV" "$T/layout-1"); d2=$(pousser "$PKGV" "$T/layout-2")
  attendu "P2 packaging corrigé, deux layouts" "$d1 $d2" "$PKGGO $PKGGO"
  echo "artefact : $(cd "$PKGV" && { find debian -type f; echo verrou-deb.txt; } | sort | paste -sd' ')"
  # P3 : construire-deb de la 06 rendu
  remplacer "$D06/deb/construire-deb.yaml" "$p/construire-deb-06.yaml" "BUILDER=$BUILDER06"
  attendu "P3 rendu avec 749d746c égal au rendu du cache de s4d" "$(cmp -s "$p/construire-deb-06.yaml" "$S4D/construire-deb.yaml" && echo égal || echo différent)" égal
  remplacer "$D06/deb/construire-deb.yaml" "$T/construire-deb.yaml" "BUILDER=$BUILDER"
  attendu "P3 différences avec le rendu de la 06" "$(diff "$p/construire-deb-06.yaml" "$T/construire-deb.yaml" | grep '^[<>]' | sed 's/^\([<>]\) *image: .*@sha256:\(.\{8\}\).*/\1 \2/' | paste -sd' ')" \
    "< 749d746c > 627a3614"
  # P4 : entrées d'essai
  tar -xf "$S4D/entrees.tar" -C "$p/E"
  echo "entrees.tar de s4d (reprise du 23/11) : $(stat -c %s "$S4D/entrees.tar") octets, sha256 $(sha "$S4D/entrees.tar")"
  attendu "P4 entrées de s4d : debian/ égal à poc/packaging/debian" "$(diff -r "$p/E/debian" "$repo/poc/packaging/debian" > /dev/null && echo égal || echo différent)" égal
  attendu "P4 entrées de s4d : verrou égal à celui de HEAD" "$(cmp -s "$p/E/verrou-deb.txt" "$p/head/verrou-deb.txt" && echo égal || echo différent)" égal
  attendu "P4 entrées de s4d : paquets du pool" "$(find "$p/E/fermeture/miroir/pool" -type f | wc -l)" 162
  grep -v '^#' "$p/head/verrou-deb.txt" | awk '$1 ~ /^golang-/ {print $6}' > "$p/go-retires"
  attendu "P4 chemins Go du verrou" "$(wc -l < "$p/go-retires")" 4
  # Corrigé le 26/11/2026 après les mesures (règle du dépôt : pas de rm sur une expansion de variable) : find à racine littérale,
  # sur les seuls noms des 4 paquets Go ; même effet (fichiers retirés, dossiers gardés)
  find ~/.cache/supply-chain-poc/07d/deb-go-4/p/E/fermeture/miroir/pool -type f \( $(sed 's#.*/##; s#.*#-name & -o#' "$p/go-retires" | paste -sd' ') -false \) -delete
  find ~/.cache/supply-chain-poc/07d/deb-go-4/p/E/debian -delete; cp -r "$PKGV/debian" "$p/E/debian"; cp "$PKGV/verrou-deb.txt" "$p/E/verrou-deb.txt"
  find "$p/E/debian" -type d -exec chmod 0755 {} \;
  find "$p/E/debian" -type f -exec chmod 0644 {} \; ; chmod 0755 "$p/E/debian/rules"; chmod 0644 "$p/E/verrou-deb.txt"   # preparer-deb
  attendu "P4 modes de debian/ (comme preparer-deb)" "$(find "$p/E/debian" -mindepth 1 -printf '%P %m\n' | sort | paste -sd',')" \
    "changelog 644,control 644,copyright 644,rules 755,sample-app.lintian-overrides 644,source 755,source/format 644"
  attendu "P4 paquets du pool" "$(find "$p/E/fermeture/miroir/pool" -type f | wc -l)" 158
  attendu "P4 pool conforme au verrou (sha256 de chaque ligne)" "$(grep -v '^#' "$p/E/verrou-deb.txt" | while read -r _ _ _ s _ q; do [ "$(sha "$p/E/fermeture/miroir/$q")" = "$s" ] && echo ok || echo ko; done | sort | uniq -c | awk '{print $1, $2}')" "158 ok"
  attendu "P4 fermeture égale à celle de la variante G du banc" "$(diff -r "$p/E/fermeture" "$BANC/G/fermeture" > /dev/null && echo égal || echo différent)" égal
  attendu "P4 src égal à celui des entrées de s4d (et du banc)" "$(diff -r "$p/E/src" "$BANC/G/src" > /dev/null && echo égal || echo différent)" égal
  tar -C "$p/E" --sort=name -cf "$T/entrees.tar" debian fermeture src verrou-deb.txt
  echo "entrées d'essai : $(stat -c %s "$T/entrees.tar") octets, sha256 $(sha "$T/entrees.tar")"
  # P5 : script de l'essai (étape essai de s4d.sh, banc-pod.sh)
  yq '.spec.steps[] | select(.name == "construire") | .script' "$T/construire-deb.yaml" \
    | sed -e 's#^! touch "\$e/.ecriture".*#echo "(essai : lecture seule des entrées non testée)"#' \
          -e 's#\$(workspaces.entrees.path)#/e#g' -e 's#\$(workspaces.sortie.path)#/o#g' -e 's#\$(results.DIGEST_CONSTRUIT.path)#/w/digest#g' > "$T/construire.sh"
  attendu "P5 variables Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\)\.' "$T/construire.sh" || true)" 0
  attendu "P5 sbuild sur la racine de l'image" "$(grep -c -- '--chroot=/opt/sbuild/trixie-amd64.tar' "$T/construire.sh")" 1
  sed 's#(banc : lecture seule#(essai : lecture seule#' "$BANC/scripts/T.sh" > "$p/T-banc.sh"
  attendu "P5 script égal à celui du témoin du banc (au libellé près)" "$(cmp -s "$T/construire.sh" "$p/T-banc.sh" && echo égal || echo différent)" égal
  echo "script : $(sha "$T/construire.sh")"
  find ~/.cache/supply-chain-poc/07d/deb-go-4/p -delete   # copies (quelques centaines de Mo) : seuls layouts, rendu, entrees.tar et script sont gardés
}

etape_admission() { # dry-run serveur du pod d'essai, rien créé (avis du conseiller du 26/11 : l'image 627a3614 n'a jamais tourné)
  local x=$T/admission
  find ~/.cache/supply-chain-poc/07d/deb-go-4/admission -delete 2> /dev/null || true; mkdir -p "$x"
  pod_json "$x/pod.json"
  attendu "D1 pod $POD absent, avant" "$(kubectl get pod -n builds "$POD" -o name --ignore-not-found < /dev/null)" ""
  attendu "D1 dry-run serveur du pod d'essai" "$(kubectl create --dry-run=server -f "$x/pod.json" -o name < /dev/null)" "pod/$POD"
  attendu "D1 pod $POD absent, après" "$(kubectl get pod -n builds "$POD" -o name --ignore-not-found < /dev/null)" ""
  echo "pod rendu : $(sha "$x/pod.json"), image $(jq -r '.spec.containers[0].image' "$x/pod.json")"
}

etape_essai() {
  local x=$T/essai rc=0
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$T/entrees.tar" ] && [ -s "$T/construire.sh" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  find ~/.cache/supply-chain-poc/07d/deb-go-4/essai -delete 2> /dev/null || true; mkdir -p "$x"
  pod_json "$x/pod.json"
  kubectl delete pod -n builds "$POD" --ignore-not-found --wait=true < /dev/null > /dev/null
  trap "kubectl delete pod -n builds $POD --ignore-not-found --wait=false < /dev/null > /dev/null 2>&1 || true" EXIT
  kubectl create -f "$x/pod.json" < /dev/null > /dev/null
  echo "pod $POD créé à $(date -u +%H:%M:%S)"
  kubectl wait -n builds "pod/$POD" --for=condition=Ready --timeout=600s < /dev/null > /dev/null \
    || { pod_retirer "$POD"; echo "KO   pod non prêt" >&2; exit 1; }
  echo "runtime et nœud : $(kubectl get pod -n builds "$POD" -o jsonpath='{.spec.runtimeClassName} {.spec.nodeName}' < /dev/null)" | tee "$x/runtime"
  kubectl exec -n builds "$POD" -- sha256sum /opt/sbuild/trixie-amd64.tar < /dev/null | cut -c1-64 > "$x/racine"
  echo "racine de sbuild de l'image : $(cat "$x/racine")"
  copier_pod "$POD" "$T/entrees.tar" /e/entrees.tar
  kubectl exec -n builds "$POD" -- sh -c 'tar -xf /e/entrees.tar -C /e && rm /e/entrees.tar' < /dev/null || { pod_retirer "$POD"; echo "KO   déballage" >&2; exit 1; }
  copier_pod "$POD" "$T/construire.sh" /w/construire.sh
  echo "construction lancée à $(date -u +%H:%M:%S)"
  timeout 1800 kubectl exec -n builds "$POD" -- bash /w/construire.sh < /dev/null > "$x/construire.log" 2>&1 || rc=$?
  echo "fin à $(date -u +%H:%M:%S), code $rc"
  echo "$R/deb-go-4-essai-construire$SUF.log" > "$x/journal"
  grep -viE 'jeton|token' "$x/construire.log" > "$(cat "$x/journal")" || true
  echo "journal de la construction : $(basename "$(cat "$x/journal")")"
  grep -E '^(témoin|fermeture revérifiée|paquet source|sbuild :|deb produit|couche|image.tar)' "$(cat "$x/journal")" | cut -c1-240 | sed 's/^/  /' || true
  # Rapatriés en succès comme en échec (avis du conseiller) : sortie complète de sbuild, /w/sortie, paquet source (pour lintian)
  kubectl exec -n builds "$POD" -- sh -c 'cd /w && tar -cf - sbuild.out sortie $(cd /w && ls src/*.dsc src/*.tar.* 2> /dev/null)' < /dev/null > "$x/w.tar" 2> "$x/w.err" \
    && echo "rapatrié de /w : $(tar -tf "$x/w.tar" | grep -v '/$' | paste -sd' ')" || echo "rapatriement de /w incomplet : $(head -c 200 "$x/w.err")"
  if [ $rc = 0 ]; then
    kubectl exec -n builds "$POD" -- cat /o/image.tar < /dev/null > "$x/image.tar"
    attendu "image.tar rapatrié" "$(sha "$x/image.tar")" "$(kubectl exec -n builds "$POD" -- sha256sum /o/image.tar < /dev/null | cut -c1-64)"
  else
    tail -n 30 "$x/construire.log" | cut -c1-200 | sed 's/^/  erreur : /' || true
  fi
  echo "$rc" > "$x/code"
  pod_retirer "$POD"
  [ "$rc" = 0 ]
}

etape_analyse() {
  local x=$T/essai l d m b
  [ -s "$x/image.tar" ] && [ -s "$x/journal" ] || { echo "KO   lancer d'abord essai" >&2; exit 1; }
  l=$(cat "$x/journal"); echo "journal lu : ${l##*/}"
  mesure "A1 runtime et nœud du pod" "$(sed 's/^runtime et nœud : //' "$x/runtime")" "kata sc-build"
  mesure "A1 racine de sbuild de l'image 627a3614" "$(cat "$x/racine")" "$CHROOT"
  mesure "A2 témoins réseau en échec (DNS et 3 TCP)" "$(grep -c '^témoin .*: échec, code [0-9]* (attendu)$' "$l")" 4
  mesure "A2 fermeture revérifiée contre le verrou" "$(grep -o '^fermeture revérifiée contre le verrou : [0-9]* paquets' "$l" | awk '{print $7}')" 158
  mesure "A3 paquet source" "$(grep -o '^paquet source [^ ]* [^ ]* (SOURCE_DATE_EPOCH [0-9]*)' "$l")" "paquet source sample-app 1.0.0-4 (SOURCE_DATE_EPOCH $SDE)"
  grep '^paquet source' "$l" | cut -c1-400
  mesure "A3 sbuild : code, lignes apt en http(s)" "$(grep -o '^sbuild : rc [0-9]*' "$l" | awk '{print $4}') $(grep -o 'lignes apt Get, Hit, Ign ou Err en http(s) : [0-9]*' "$l" | awk '{print $NF}')" "0 0"
  find ~/.cache/supply-chain-poc/07d/deb-go-4/essai/lu ~/.cache/supply-chain-poc/07d/deb-go-4/essai/deb ~/.cache/supply-chain-poc/07d/deb-go-4/essai/x -delete 2> /dev/null || true
  mkdir -p "$x/lu" "$x/deb"
  tar -xf "$x/image.tar" -C "$x/lu"
  m=$(jq -r '.manifests[0].digest' "$x/lu/index.json")
  mesure "A4 manifeste de image.tar égal au journal" "$m" "$(grep -o 'manifeste sha256:[0-9a-f]*' "$l" | cut -d' ' -f2)"
  tar -xf "$x/lu/blobs/sha256/$(jq -r '.layers[0].digest' "$x/lu/blobs/sha256/${m#sha256:}" | cut -d: -f2)" -C "$x/deb"
  mesure "A4 couche : un seul fichier" "$(ls "$x/deb")" sample-app_1.0.0-4_amd64.deb
  d=$x/deb/sample-app_1.0.0-4_amd64.deb
  echo "deb : $(sha "$d") ($(stat -c %s "$d") octets)"
  mesure "A4 deb égal au journal" "$(sha "$d")" "$(grep -o '^deb produit : [^ ]* [0-9a-f]*' "$l" | awk '{print $5}')"
  mesure "A4 deb différent du deb en service, du deb du banc et du deb 1.0.0-3" "$([ "$(sha "$d")" != "$DEB06" ] && [ "$(sha "$d")" != "$DEBBANC" ] && [ "$(sha "$d")" != "$DEB3" ] && echo oui || echo non)" oui
  dpkg-deb -x "$d" "$x/x"
  mesure "A5 binaire égal à celui du deb go-1 du banc" "$(sha "$x/x/usr/bin/sample-app")" "$BINBANC"
  mesure "A5 binaire compilé par go1.26.11" "$("$BANC/go-amont-hote/go/bin/go" version "$x/x/usr/bin/sample-app" | awk '{print $2}')" go1.26.11
  mesure "A5 champs Static-Built-Using et Built-Using" "$(dpkg-deb -f "$d" Static-Built-Using Built-Using | wc -l)" 0
  mesure "A5 version du paquet" "$(dpkg-deb -f "$d" Version)" 1.0.0-4
  mesure "A6 contenu du deb (fichiers)" "$(dpkg-deb -c "$d" | awk '$1 !~ /^d/ {print $6}' | paste -sd' ')" \
    "./usr/bin/sample-app ./usr/share/doc/sample-app/changelog.Debian.gz ./usr/share/doc/sample-app/copyright ./usr/share/lintian/overrides/sample-app"
  mesure "A6 dérogation lintian installée, égale à la variante" "$(cmp -s "$x/x/usr/share/lintian/overrides/sample-app" "$PKGV/debian/sample-app.lintian-overrides" && echo égal || echo différent)" égal
  mesure "A6 copyright installé = texte validé" "$(sha "$x/x/usr/share/doc/sample-app/copyright")" "$CR4"
  mesure "A6 copyright installé, égal à la variante" "$(cmp -s "$x/x/usr/share/doc/sample-app/copyright" "$PKGV/debian/copyright" && echo égal || echo différent)" égal
  b=$(sed -n '/^----- .*buildinfo -----$/,/^----- fin du .buildinfo -----$/p' "$l")
  mesure "A7 .buildinfo : lignes qui nomment golang ou /usr/local/go" "$(grep -ciE 'golang|/usr/local/go' <<< "$b" || true)" 0
  mesure "A7 .buildinfo : champ Build-Tainted-By" "$(grep -c '^Build-Tainted-By' <<< "$b" || true)" 0
  printf '%s\n' "$b" > "$x/buildinfo"
  python3 -I - "$PKGV/verrou-deb.txt" "$x/buildinfo" > "$x/ibd-ecart" <<'PY' || true
import re, sys
t = open(sys.argv[2], encoding='utf-8').read()
m = re.search(r'^Installed-Build-Depends:\n((?: .*\n)+)', t, re.M)
ibd = sorted(re.sub(r' \(= ', '=', l.strip().rstrip(',')).rstrip(')') for l in m.group(1).splitlines()) if m else []
v = sorted(f"{l.split()[0]}={l.split()[1]}" for l in open(sys.argv[1]) if l.strip() and not l.startswith('#'))
print(len(ibd), len(set(ibd) ^ set(v)))
PY
  mesure "A7 Installed-Build-Depends : nombre, différences avec le verrou" "$(cat "$x/ibd-ecart")" "158 0"
  sha "$d" > "$T/deb-attendu"
  echo "$m" > "$T/digest-attendu"
  echo "digest attendu de l'artefact (manifeste de l'essai) : $m"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_lintian() { # lintian 2.122.0 de la racine de la 06 (comme lintian-go.sh), sur le paquet source et le deb rapatriés de l'essai
  local x=$T/essai X=$T/lintian C=$HOME/.cache/supply-chain-poc/06/lintian/chroot r f
  local NS=(/usr/bin/unshare --map-auto --map-root-user --mount --pid --fork --net)
  dans() {
    "${NS[@]}" --mount-proc="$C/proc" /bin/sh -c 'c=$1; shift; /usr/bin/mount --rbind /dev "$c/dev" && exec /usr/bin/chroot "$c" \
      /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"' sh "$C" "$@" < /dev/null
  }
  [ -s "$x/w.tar" ] && [ -s "$T/digest-attendu" ] || { echo "KO   lancer d'abord essai et analyse" >&2; exit 1; }
  find ~/.cache/supply-chain-poc/07d/deb-go-4/lintian -delete 2> /dev/null || true
  [ ! -e ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d-deb4 ] || "${NS[@]}" find ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d-deb4 -delete
  mkdir -p "$X"; tar -xf "$x/w.tar" -C "$X"
  attendu "L0 deb rapatrié égal au deb de la couche (analyse)" "$(sha "$X/sortie/sample-app_1.0.0-4_amd64.deb")" "$(cat "$T/deb-attendu")"
  attendu "L0 .dsc rapatrié égal à celui refait sur l'hôte" "$(sha "$X/src/sample-app_1.0.0-4.dsc")" "$DSC4"
  echo "lintian dans la racine : $(dans dpkg-query -W -f '${Version}' lintian)"
  "${NS[@]}" /bin/sh -c "mkdir -p '$C/tmp/07d-deb4' && cp '$X'/src/* '$X'/sortie/sample-app_1.0.0-4_amd64.deb '$C/tmp/07d-deb4/'"
  for f in "source /tmp/07d-deb4/sample-app_1.0.0-4.dsc" "deb /tmp/07d-deb4/sample-app_1.0.0-4_amd64.deb"; do
    set -- $f
    r=0; dans lintian -I --show-overrides "$2" > "$X/$1.out" 2> "$X/$1.err" || r=$?
    echo "## lintian -I --show-overrides $1 : code $r"
    sed 's/^/  /' "$X/$1.out"; sed 's/^/  err : /' "$X/$1.err" | head -5
    echo "$r" > "$X/$1.code"
  done
  "${NS[@]}" find ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d-deb4 -delete
  attendu "L0 copies retirées de la racine" "$(test -e "$C/tmp/07d-deb4" && echo non || echo oui)" oui
  mesure "L1 deb : code de lintian" "$(cat "$X/deb.code")" 0
  # 1.0.0-4 : lignes N: (commentaire de la dérogation, affiché par --show-overrides) hors comparaison ; la valeur attendue de deb-go.sh
  # les oubliait (même écart en 1.0.0-3, deb-go-lintian.log ; passages 1 et 2 de deb-go-4-lintian)
  mesure "L1 deb : étiquettes (hors lignes N:)" "$(grep -v '^N: ' "$X/deb.out" | sort | paste -sd'|')" \
    "O: sample-app: statically-linked-binary [usr/bin/sample-app]|W: sample-app: no-manual-page [usr/bin/sample-app]"
  mesure "L2 source : code de lintian" "$(cat "$X/source.code")" 0
  mesure "L2 source : étiquettes" "$(sort "$X/source.out" | paste -sd'|')" \
    "I: sample-app source: debian-rules-parses-dpkg-parsechangelog [debian/rules:12]|I: sample-app source: debian-watch-file-is-missing"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_scan() { # Grype hors ligne sur l'arbre du deb de l'essai, base du jour lue dans le vrai Zot en anonyme (comme scan-hote.sh)
  local x=$T/essai S=$T/scan CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt DB=192.168.161.13:5000/vulndb/grype:2026-11-26 d
  local BANC_SCAN=$HOME/.cache/supply-chain-poc/07d/scan-hote/grype-go-1.json   # étape 1 : deb go-1 du banc, même base
  hors() { unshare -rn env GRYPE_DB_CACHE_DIR="$S/dbcache" GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false \
    GRYPE_CHECK_FOR_APP_UPDATE=false grype "$@"; }
  [ -x "$x/x/usr/bin/sample-app" ] || { echo "KO   lancer d'abord analyse" >&2; exit 1; }
  find ~/.cache/supply-chain-poc/07d/deb-go-4/scan -delete 2> /dev/null || true; mkdir -p "$S"
  attendu "S0 arbre extrait : binaire de l'essai" "$(sha "$x/x/usr/bin/sample-app")" "$BINBANC"
  d=$(SSL_CERT_FILE=$CA crane manifest "$DB" | jq -r '.layers[] | select(.mediaType == "application/vnd.anchore.grype.db.v6+zstd") | .digest')
  SSL_CERT_FILE=$CA crane blob "${DB%:*}@$d" > "$S/db.tar.zst"
  attendu "S0 sha256 de la couche de la base" "sha256:$(sha "$S/db.tar.zst")" "$d"
  hors db import "$S/db.tar.zst" > /dev/null 2>&1
  attendu "S0 base construite le" "$(hors db status 2>&1 | awk '/^Built/ {print $2}')" "2026-11-26T06:22:34Z"
  echo "grype : $(grype version 2> /dev/null | awk '/^Version:/ {print $2}')"
  hors -q -o json "dir:$x/x" 2> /dev/null > "$S/grype.json"
  jq -r '[.matches[] | "\(.artifact.name)@\(.artifact.version) \(.vulnerability.id)"] | .[]' "$S/grype.json" | sed 's/^/  /'
  mesure "S1 entrées stdlib" "$(jq '[.matches[] | select(.artifact.name == "stdlib")] | length' "$S/grype.json")" 0
  mesure "S1 GO-2026-6859" "$(jq '[.matches[] | select(.vulnerability.id == "GO-2026-6859")] | length' "$S/grype.json")" 0
  mesure "S2 identifiants égaux à ceux du deb go-1 du banc (même base)" "$(jq -r '[.matches[].vulnerability.id] | sort | join(" ")' "$S/grype.json")" \
    "$(jq -r '[.matches[].vulnerability.id] | sort | join(" ")' "$BANC_SCAN")"
  mesure "S2 composants" "$(jq -r '[.matches[] | "\(.artifact.name)@\(.artifact.version)"] | unique | join(",")' "$S/grype.json")" "github.com/go-chi/chi/v5@v5.2.3"
  find ~/.cache/supply-chain-poc/07d/deb-go-4/scan/db.tar.zst ~/.cache/supply-chain-poc/07d/deb-go-4/scan/dbcache -delete
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_publier() { # ÉCRITURE dans le vrai Zot (compte poc-ecriture, comme s4c.sh publier), ACCORD NOMMÉ : packaging corrigé, tag 07d
  # R3 (1.0.0-4) : tag neuf 07d-4 ; 07d garde b11c99a9 (packaging de la 1.0.0-3, cité par la provenance de 734e2abd : construction-go-provenance.log, ligne 14) ; la rétention
  # de Zot ne supprime pas les manifestes sans tag (deleteUntagged false sur **), le choix du tag tient à la lisibilité
  local TAG4=07d-4 PKG3=sha256:b11c99a972a873eace24d8090ad50ae45c40e1d9aa531629b97223219d68e1db
  local d1 d2 a
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$T/layout-1/index.json" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  attendu "U0 variante sans modification hors commit" "$(git -C "$repo" status --porcelain -- "$PKGV" | wc -l)" 0
  attendu "U0 tag s4c avant (packaging en service)" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/entrees/sample-app/packaging-deb:s4c" < /dev/null)" "$PKG06"
  attendu "U0 copyright de la variante = texte validé (avant toute écriture)" "$(sha "$PKGV/debian/copyright")" "$CR4"
  attendu "U0 tag $TAG4 absent avant" "$(SSL_CERT_FILE=$P/ca-poc.crt crane ls "$REG_HOTE/entrees/sample-app/packaging-deb" < /dev/null | grep -cx "$TAG4" || true)" 0
  attendu "U0 tag 07d avant (packaging de la 1.0.0-3)" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/entrees/sample-app/packaging-deb:07d" < /dev/null)" "$PKG3"
  find ~/.cache/supply-chain-poc/07d/deb-go-4/auth ~/.cache/supply-chain-poc/07d/deb-go-4/tire -delete 2> /dev/null || true
  (umask 077 && mkdir -p "$T/auth/docker")
  trap 'find ~/.cache/supply-chain-poc/07d/deb-go-4/auth -delete 2> /dev/null || true' EXIT   # copie de secret, même en cas d'échec
  auth_zot "$T/auth/docker/config.json"
  a=(--ca-file "$P/ca-poc.crt" --registry-config "$T/auth/docker/config.json")
  publier_une() {
    local f=() x
    while IFS= read -r x; do f+=("$x:$TYPE.file"); done < <(cd "$PKGV" && { find debian -type f; echo verrou-deb.txt; } | sort)
    (cd "$PKGV" && oras push "${a[@]}" --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE" \
      --annotation "org.opencontainers.image.created=1970-01-01T00:00:00Z" "$REG_HOTE/entrees/sample-app/packaging-deb:$TAG4" "${f[@]}")
  }
  d1=$(publier_une); d2=$(publier_une)
  attendu "U1 deux poussées sous :$TAG4, même digest, égal au layout local" "$d1 $d2" "$PKGGO $PKGGO"
  mkdir -p "$T/tire"
  (cd "$T/tire" && oras pull "${a[@]}" --no-tty "$REG_HOTE/entrees/sample-app/packaging-deb@$d1" > /dev/null)
  attendu "U2 fichiers tirés par digest égaux à la variante" \
    "$(cd "$T/tire" && find . -type f -printf '%P\n' | sort | xargs sha256sum | sha256sum | cut -c1-64)" \
    "$(cd "$PKGV" && { find debian -type f; echo verrou-deb.txt; } | sort | xargs sha256sum | sha256sum | cut -c1-64)"
  attendu "U3 tag s4c après (inchangé)" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/entrees/sample-app/packaging-deb:s4c" < /dev/null)" "$PKG06"
  attendu "U3 tag 07d après (inchangé)" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/entrees/sample-app/packaging-deb:07d" < /dev/null)" "$PKG3"
  attendu "U4 copyright tiré = texte validé" "$(sha "$T/tire/debian/copyright")" "$CR4"
  echo "PACKAGING_GO=$REG/entrees/sample-app/packaging-deb@$d1"
  find ~/.cache/supply-chain-poc/07d/deb-go-4/tire -delete
}

for e in "$@"; do
  j=$R/deb-go-4-$e.log; k=2; SUF=
  while [ -e "$j" ]; do j=$R/deb-go-4-$e-$k.log; SUF=-$k; k=$((k + 1)); done
  case $e in
    prealables|admission|essai|analyse|lintian|scan|publier) { echo "# deb-go-4.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
