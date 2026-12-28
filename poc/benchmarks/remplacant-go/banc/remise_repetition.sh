#!/usr/bin/env bash
# Répétition à sec de remise_en_place.sh dans un cache jetable (cadrage-remise-en-place.md, RP-1 à RP-8). Ni VM, ni vrai Zot, ni
# téléchargement ; la principale est clonée, jamais modifiée. Usage (racine) : mise exec -- bash …/banc/remise_repetition.sh
# shellcheck disable=SC2015,SC1090  # « A && B || C » voulu ; fonctions extraites de la principale
set -uo pipefail
export LC_ALL=C KUBECONFIG=/dev/null TZ=Europe/Paris
unset SOURCE_DATE_EPOCH ACCORD BASE
ici=$(cd "$(dirname "$0")/.." && pwd); D=$(git -C "$ici" rev-parse --show-toplevel); cd "$D" || exit 1
P=$HOME/.cache/supply-chain-poc; PRINC=$(git rev-parse "${PRINC:-claude/focused-fermi-ul5y20}"); export PRINC; BR=poc/bricks; PORT=5083
PDEPOT=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go" remise.XXXXXX); B=$W/cache; N=0; KO=0; PIDS=()
fin() { local p; for p in "${PIDS[@]}"; do kill "$p" 2> /dev/null; done; wait 2> /dev/null; chmod -R u+w -- "$W"; rm -r -f --one-file-system -- "${W:?}"; }
trap fin EXIT
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
sha() { sha256sum < "$1" | cut -c1-64; }
rem() { bash "$ici/banc/remise_en_place.sh" "$@"; }   # sortie et code de l'étape
etat() { { (cd "$P" && find 05/rejeu-entrees w/b03 w/b04-1.26.11 07a 08/telechargements 08/secrets 08/travail/voie-d 08/travail/buildkit/app-layout 08/travail/m5b-8-artefact-05 -printf '%p %s %m %T@\n'; find 03/f2 -maxdepth 1 -printf '%p %T@\n') | sort; } | sha256sum | cut -c1-16; }
princ() { echo "$(git -C "$PDEPOT" rev-parse HEAD) $(git -C "$PDEPOT" status --porcelain | sha256sum | cut -c1-16)"; }

echo "# remise_repetition.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) ; worktree $(git rev-parse --short=8 HEAD) ; principale ${PRINC:0:8} ; script $(sha "$ici/banc/remise_en_place.sh" | cut -c1-16)"
e0=$(etat); p0=$(princ)

echo "## RP-1 contrôle du vrai cache"
rem controle > "$W/c.txt" 2>&1; c=$?
attendu "RP-1 code ; entrées absentes en A, B et C" "$c $(awk '/^## /{s=$2} /^KO/{n[s]++} END{print n["A."]+0, n["B."]+0, n["C."]+0}' "$W/c.txt")" "1 10 4 2"
grep -E '^(OK|KO|bilan)' "$W/c.txt" | sed 's/^/     /'

echo "## valeurs en dur du script, relues dans la principale (ajouté après le troisième passage)"
while read -r n f; do v=$(sed -n "s/^$n=//p" "$ici/banc/remise_en_place.sh" | sed -E 's/^\$\{[A-Z_0-9]+:-//; s/[} ].*//'); [ "$n" != DEB_URL ] || v=${v#*cloud.debian.org/images/}
  attendu "$n dans $f" "$([ ${#v} -gt 20 ] && grep -qF -- "$v" <<< "$(git show "$PRINC:$BR/$f")" && echo retrouvée)" retrouvée
done <<'L'
APP 08-trust-plane/voie-d.sh
A_SRC 08-trust-plane/voie-d.sh
A_DIST 08-trust-plane/voie-d.sh
A_DEPS 08-trust-plane/voie-d.sh
M4A 05-rpm-mock/m5b-rejeu.sh
BD_O 05-rpm-mock/m1b-pipeline.sh
BD_B 05-rpm-mock/m1b-pipeline.sh
GRAINE 07d-deb-go126/rejeu-bloc.sh
SIG 16-matrice-complete/auto-amorcage/c1-graine.log
ATT 16-matrice-complete/auto-amorcage/c1-graine.log
DEB_IMG 08-trust-plane/vm.sh
DEB_URL 08-trust-plane/preparer.sh
DEB_SHA512 08-trust-plane/vm.sh
CIL_CHART 08-trust-plane/cilium.sh
CIL_AGENT 08-trust-plane/resultats/cilium-telecharger.log
CIL_OP 08-trust-plane/resultats/cilium-telecharger.log
L

echo "## RP-7 accord"
rem hote > "$W/a.txt" 2>&1; attendu "RP-7 vrai cache sans ACCORD : code, motif" "$? $(grep -c 'sans ACCORD : rien' "$W/a.txt")" "1 1"
attendu "RP-7 vrai cache inchangé" "$(etat)" "$e0"

echo "## RP-2 remise depuis l'hôte, dans une copie du cache vidé"
export BASE=$B; mkdir -p "$B/w/b03" "$B/05"
cp -a "$P/w/b03/canon" "$B/w/b03/"; cp -a "$P/w/b04-1.26.11" "$B/w/"; cp -a "$P/05/rejeu-entrees" "$B/05/"
find "$B" -type f -printf '%P\n' | sort | (cd "$B" && xargs -d '\n' sha256sum) > "$W/avant.sha"
rem hote > "$W/h.txt" 2>&1; attendu "RP-2 hote : code, KO" "$? $(grep -c '^KO' "$W/h.txt")" "0 0"; grep -E 'remis|racine|ARRÊT|^KO' "$W/h.txt" | sed "s#$W#~W#;s/^/     /"
attendu "RP-2 fichiers déjà présents : inchangés" "$(cd "$B" && sha256sum -c --quiet "$W/avant.sha" 2>&1 | wc -l)" 0
git clone -q --shared --no-checkout "$(git rev-parse --path-format=absolute --git-common-dir)" "$W/p"; git -C "$W/p" checkout -q --detach "$PRINC"
( set -e; B03=$B/w/b03; T=$W/vd; mkdir -p "$T"   # texte exact du début de voie-d.sh compiler, sous son umask
  . <(sed -n '/^arbre() {/,/^}/p' "$W/p/$BR/08-trust-plane/commun.sh"); . <(grep -E '^(ARBRE_(SRC|DIST|DEPS)|ENTREES_SHA)=' "$W/p/$BR/08-trust-plane/voie-d.sh"); umask 022
  eval "$(sed -n '/^  rm -rf -- "${T:?}\/entrees"/,/^  attendu "tar des entrées/p' "$W/p/$BR/08-trust-plane/voie-d.sh")" ) > "$W/vd.txt" 2>&1
attendu "RP-2 voie-d.sh compiler, entrées : code, OK, KO" "$? $(grep -c '^OK' "$W/vd.txt") $(grep -c '^KO' "$W/vd.txt")" "0 2 0"; sed "s/^/     /" "$W/vd.txt" | cut -c1-200
( B03=$B/w/b03; . <(sed -n '/^arbre() {/,/^}/p' "$W/p/$BR/08-trust-plane/commun.sh"); . <(grep -E '^ARBRE_(DIST|DEPS)=' "$W/p/$BR/08-trust-plane/construction.sh")
  eval "$(grep -E '^  attendu "arbre de (la fermeture|web/dist) ' "$W/p/$BR/08-trust-plane/construction.sh")" ) > "$W/co.txt" 2>&1
attendu "RP-2 construction.sh, arbres : OK, KO" "$(grep -c '^OK' "$W/co.txt") $(grep -c '^KO' "$W/co.txt")" "2 0"
a=$(sed -n 's/^APP_REF=\(sha256:[0-9a-f]*\).*/\1/p' "$W/p/$BR/08-trust-plane/voie-d.sh")
attendu "RP-2 oras lit l'image dans app-layout" "$(oras manifest fetch --oci-layout --descriptor "$B/w/b04-1.26.11/app-layout@$a" 2>&1 | jq -r .digest)" "$a"
attendu "RP-2 oras recopie l'image entière" "$(oras cp --no-tty --from-oci-layout "$B/w/b04-1.26.11/app-layout@$a" --to-oci-layout "$W/recopie@$a" > /dev/null 2>&1 && find "$W/recopie/blobs" -type f | wc -l)" 3

echo "## RP-3 m5b-rejeu.sh entree, aucun contrôle neutralisé"
mkdir -p "$W/s" "$W/t"; echo jetable > "$W/s/taches.key"   # test -s seulement ; la vraie clé n'est pas lue
printf 'W=%s; S=%s\n' "$W/t" "$W/s" >> "$W/p/$BR/08-trust-plane/commun.sh"
attendu "RP-3 seul fichier modifié dans le clone" "$(git -C "$W/p" diff --name-only | paste -sd' ')" "$BR/08-trust-plane/commun.sh"
(cd "$W/p" && TAG=banc-remise DISTRO=rke2 E05=$B/05/rejeu-entrees bash $BR/05-rpm-mock/m5b-rejeu.sh entree) > "$W/m5b.txt" 2>&1
attendu "RP-3 entree : code, KO, fichiers signés, layout de M4a" "$? $(grep -c '^KO' "$W/m5b.txt") $(grep -c '^OK   fichiers signés contrôlés : 5' "$W/m5b.txt") $(grep -c '^OK   copie : layout de M4a' "$W/m5b.txt")" "0 0 1 1"; grep -E '^KO|rror' "$W/m5b.txt" | head -5
( . <(sed -n '/^layout() {/,/^}/p' "$ici/banc/remise_en_place.sh"); layout "$B/05/rejeu-entrees/m4a-05/layout-1" 41c639b7f0f283cb245c61b315cc6f7842a00dc5d7a6819d5b96d08b3db3a5b8 ) > "$W/m4a.txt" 2>&1
attendu "RP-3 oras lit M4a par son étiquette" "$(cat "$W/m4a.txt") $(oras manifest fetch --oci-layout --descriptor "$B/05/rejeu-entrees/m4a-05/layout-1:m4a" 2>&1 | jq -r .digest | cut -c1-15)" "conforme sha256:41c639b7"

echo "## rejeu-bloc.sh entree, garde avant le démontage, sans la graine (ajouté après le troisième passage)"
rb=$W/p/$BR/07d-deb-go126/rejeu-bloc.sh; sed -i "s#^GRAINE_OCI=.*#GRAINE_OCI=$B/08/telechargements/oci/graines/builds/builders/sbuild-debian13#" "$rb"
bloc() { (cd "$W/p" && TAG=$1 DISTRO=rke2 ACCORD=banc bash $BR/07d-deb-go126/rejeu-bloc.sh entree); }
bloc sans-graine > "$W/b1.txt" 2>&1; attendu "sans la graine, après hote : code, motif, autres KO" "$? $(grep -c '^KO   disposition de la graine' "$W/b1.txt") $(grep '^KO' "$W/b1.txt" | grep -vc 'disposition de la graine')" "1 1 0"; sed "s#$W#~W#g;s/^/     /" "$W/b1.txt" | tail -4 | cut -c1-220

echo "## RP-7 second passage, fichier altéré, source altérée"   # source altérée : ajoutée après le premier passage
x=$(find "$B" -printf '%p %s %m %T@\n' | sort | sha256sum); rem hote > "$W/h2.txt" 2>&1
attendu "RP-7 second passage : code, fichiers remis, cache" "$? $(grep -c ' : 0 fichier(s) remis' "$W/h2.txt") $([ "$x" = "$(find "$B" -printf '%p %s %m %T@\n' | sort | sha256sum)" ] && echo inchangé)" "0 5 inchangé"
f=$B/w/b03/canon/source/go.mod; chmod u+w "$f"; echo altéré >> "$f"; x=$(sha "$f"); rem hote > "$W/h3.txt" 2>&1
attendu "RP-7 fichier altéré : code, motif, non écrasé" "$? $(grep -c 'présent et différent, non écrasé.*go.mod' "$W/h3.txt") $([ "$x" = "$(sha "$f")" ] && echo gardé)" "1 1 gardé"
cp -p "$P/08/travail/voie-d/entrees/src/go.mod" "$f"   # état d'avant l'altération, pour le contrôle complet
mkdir -p "$W/src/buildkit" "$W/src/voie-d" "$W/src/m5b-8-artefact-05"; for x in buildkit/app-layout voie-d/entrees m5b-8-artefact-05/layout-temoin; do cp -a "$P/08/travail/$x" "$W/src/$x"; done
echo altéré >> "$W/src/voie-d/entrees/deps/$(cd "$W/src/voie-d/entrees/deps" && find . -type f | sort | head -1)"; mkdir "$W/neuf"
SRC=$W/src BASE=$W/neuf rem hote > "$W/h4.txt" 2>&1
attendu "RP-7 source altérée, cache neuf : code, motif, fichiers écrits" "$? $(grep -c "source absente ou altérée : rien n'est écrit" "$W/h4.txt") $(find "$W/neuf" -mindepth 1 | wc -l)" "1 1 0"

echo "## RP-5 image Debian et Cilium fabriqués, serveur local"
mkdir -p "$W/w3" "$W/cil"; i=debian-13-generic-amd64-20261026-2643.qcow2; head -c 2000000 /dev/urandom > "$W/w3/$i"; s=$(sha512sum < "$W/w3/$i" | cut -c1-128)
for x in cilium-1.20.4.tgz cilium-amd64.tar operator-generic-amd64.tar; do echo "$x" > "$W/cil/$x"; done
python3 -I -m http.server 5084 --bind 127.0.0.1 --directory "$W/w3" > /dev/null 2>&1 & PIDS+=($!); sleep 1
export DEB_URL=http://127.0.0.1:5084 PROTO='=http' CILIUM_DIR=$W/cil; dd=$B/08/telechargements/debian
rem amont > "$W/m1.txt" 2>&1; attendu "RP-5 fichier différent de l'empreinte : code, motif, fichiers" "$? $(grep -c 'sha512 différent, non posée' "$W/m1.txt") $(find "$dd" -type f | wc -l)" "1 1 0"
DEB_SHA512=$s rem amont > "$W/m2.txt" 2>&1; attendu "RP-5 Debian posée, Cilium altéré refusé : code, posée, motif, archives" "$? $(sha512sum < "$dd/$i" | cut -c1-128 | grep -c "$s") $(grep -c 'Cilium différentes : rien' "$W/m2.txt") $(find "$B/08/telechargements/cilium" -type f | wc -l)" "1 1 1 0"
DEB_SHA512=$s CIL_CHART=$(sha "$W/cil/cilium-1.20.4.tgz") CIL_AGENT=$(sha "$W/cil/cilium-amd64.tar") CIL_OP=$(sha "$W/cil/operator-generic-amd64.tar") rem amont > "$W/m3.txt" 2>&1
attendu "RP-5 Cilium posé : code, contrôle de rke2.sh (sums.txt)" "$? $(cd "$B/08/telechargements/cilium" && sha256sum -c --quiet sums.txt && echo tenu)" "0 tenu"

echo "## RP-6 secrets jetables"
rem secrets > "$W/s1.txt" 2>&1; attendu "RP-6 secrets : code, KO" "$? $(grep -c '^KO' "$W/s1.txt")" "0 0"; s7=$B/07a/secrets
attendu "RP-6 valeurs absentes de la sortie" "$(grep -c -F -f "$s7/openbao-proprietaire.password" -f "$s7/zot-poc-vex.password" -f "$s7/zot-poc-vex.htpasswd" "$W/s1.txt")" 0
attendu "RP-6 lire_mdp de vex-openbao.sh" "$( . <(sed -n '/^lire_mdp() {/,/^}/p' "$W/p/$BR/07a-sbom-grype/vex-openbao.sh"); REJEU=x MDP_FICHIER=$s7/openbao-proprietaire.password lire_mdp | grep -c '^OK .*24 caractères')" 1
attendu "RP-6 contrôle htpasswd de stockage.sh" "$(eval "h07=$s7/zot-poc-vex.htpasswd; $(grep -oE 'grep -qxE .poc-vex:[^"]*"\$h07"' "$W/p/$BR/08-trust-plane/stockage.sh")" && echo tenu)" tenu
attendu "RP-6 la ligne correspond au mot de passe" "$([ "poc-vex:$(mkpasswd -m bcrypt -R 12 -S "$(cut -c16-37 "$s7/zot-poc-vex.htpasswd")" -s < "$s7/zot-poc-vex.password")" = "$(cat "$s7/zot-poc-vex.htpasswd")" ] && echo oui)" oui
x=$(cat "$s7"/* | sha256sum); rem secrets > "$W/s2.txt" 2>&1; attendu "RP-6 second passage : code, motif, valeurs" "$? $(grep -c 'jamais réécrit' "$W/s2.txt") $([ "$x" = "$(cat "$s7"/* | sha256sum)" ] && echo gardées)" "1 1 gardées"

echo "## la graine en dernier (ajouté après le deuxième passage)"
export DEB_SHA512=$s CIL_CHART CIL_AGENT CIL_OP
CIL_CHART=$(sha "$W/cil/cilium-1.20.4.tgz"); CIL_AGENT=$(sha "$W/cil/cilium-amd64.tar"); CIL_OP=$(sha "$W/cil/operator-generic-amd64.tar")
mv "$dd/$i" "$W/deb"; rem zot > "$W/z0.txt" 2>&1
attendu "sans l'image Debian, zot : code, motif, dossiers laissés" "$? $(grep -c '1 entrée(s) de A manquante(s) : la graine se remet en dernier' "$W/z0.txt") $(find "$B/08/telechargements/oci" 2> /dev/null | wc -l)" "1 1 0"; mv "$W/deb" "$dd/$i"
echo "## RP-4 graine fabriquée, Zot jetable en TLS"
mkdir -p "$W/z" "$W/g"; openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 -keyout "$W/z.key" -out "$W/z.crt" 2> /dev/null
[ "$(ss -ltn | grep -c ":$PORT ")" = 0 ] || { echo "port $PORT occupé"; exit 1; }
jq -n --arg d "$W/z" --arg p $PORT --arg c "$W/z.crt" --arg k "$W/z.key" '{storage: {rootDirectory: $d, gc: false}, http: {address: "127.0.0.1", port: $p, tls: {cert: $c, key: $k}}, log: {level: "error"}}' > "$W/z.json"
zot serve "$W/z.json" > "$W/z.log" 2>&1 & PIDS+=($!)
for _ in {1..60}; do curl -sf --cacert "$W/z.crt" "https://127.0.0.1:$PORT/v2/" > /dev/null && break; sleep 0.2; done
r=127.0.0.1:$PORT/plateforme/graines/sbuild-debian13
pousser() { (cd "$W/g" && oras push --no-tty --ca-file "$W/z.crt" --format go-template='{{.digest}}' "$@"); }
echo '{}' > "$W/g/config.json"; head -c 3000000 /dev/urandom > "$W/g/racine"; head -c 5000000 /dev/urandom > "$W/g/chroot"; echo s > "$W/g/s"; echo a > "$W/g/a"
g=$(pousser --config config.json:application/vnd.oci.image.config.v1+json "$r:g" racine:application/vnd.oci.image.layer.v1.tar chroot:application/vnd.oci.image.layer.v1.tar); g=${g#sha256:}
sg=$(pousser "$r:sha256-$g.sig" s); at=$(pousser "$r:sha256-$g.att" a); sg=${sg#sha256:}; at=${at#sha256:}
export REG=127.0.0.1:$PORT CA=$W/z.crt; o=$B/08/telechargements/oci/graines/builds/builders/sbuild-debian13
REG=127.0.0.1:5085 rem zot > "$W/z00.txt" 2>&1
attendu "RP-4 Zot injoignable : code, motif propre, dossiers laissés" "$? $(grep -c 'Zot injoignable' "$W/z00.txt") $(find "$(dirname "$o")" 2> /dev/null | wc -l)" "1 1 0"
GRAINE=$(printf '0%.0s' {1..64}) SIG=0 ATT=0 rem zot > "$W/z1.txt" 2>&1
attendu "RP-4 digest absent : code, motif, dossiers laissés" "$? $(grep -c 'aucun dépôt ne sert' "$W/z1.txt") $(find "$(dirname "$o")" 2> /dev/null | wc -l)" "1 1 0"
GRAINE=$g SIG=${sg:0:12} ATT=000 rem zot > "$W/z2.txt" 2>&1
attendu "RP-4 .att inattendu : code, motif, graine posée" "$? $(grep -c 'copie incomplète ou différente' "$W/z2.txt") $([ -e "$o" ] && echo oui || echo non)" "1 1 non"
GRAINE=$g SIG=${sg:0:12} ATT=${at:0:12} rem zot > "$W/z3.txt" 2>&1
attendu "RP-4 reste d'un passage arrêté : code, motif" "$? $(grep -c "reste d'un passage arrêté" "$W/z3.txt")" "1 1"; rm -r -- "$o.partiel"
GRAINE=$g SIG=${sg:0:12} ATT=${at:0:12} rem zot > "$W/z4.txt" 2>&1; attendu "RP-4 graine copiée : code" "$?" 0; grep -E 'sbuild|graine' "$W/z4.txt" | sed 's/^/     /'
attendu "RP-4 vraie graine_disposition() de rejeu-bloc.sh" "$( . <(sed -n '/^graine_disposition() {/,/^}/p' "$W/p/$BR/07d-deb-go126/rejeu-bloc.sh"); GRAINE_OCI=$o GRAINE=sha256:$g; graine_disposition 2>&1 | tail -1)" "2 sha256:$(sha "$W/g/racine") $sg $at"
unset REG CA
sed -i -e "s/^GRAINE=sha256:[0-9a-f]*/GRAINE=sha256:$g/" -e "s/^RACINE_GRAINE=sha256:[0-9a-f]*/RACINE_GRAINE=sha256:$(sha "$W/g/racine")/" "$rb"
bloc avec-graine > "$W/b2.txt" 2>&1; attendu "rejeu-bloc.sh entree avec la graine fabriquée : code, KO, graine (témoin)" "$? $(grep -c '^KO' "$W/b2.txt") $(grep -c '^OK   graine ' "$W/b2.txt")" "0 0 1"; grep '^KO' "$W/b2.txt"

echo "## contrôle complet (ajouté après le premier passage)"
export GRAINE=$g SIG=${sg:0:12} ATT=${at:0:12}
rem controle > "$W/k1.txt" 2>&1; attendu "cache jetable complet : code, OK, KO" "$? $(grep -c '^OK' "$W/k1.txt") $(grep -c '^KO' "$W/k1.txt")" "0 17 0"; grep '^KO' "$W/k1.txt"
rm -f -- "$B/08/telechargements/debian/$i"; rem controle > "$W/k2.txt" 2>&1; attendu "sans l'image Debian : code, KO, motif" "$? $(grep -c '^KO' "$W/k2.txt") $(grep -c '^KO   image Debian' "$W/k2.txt")" "1 1 1"

echo "## RP-8 rien d'autre n'a changé"
attendu "RP-8 vrai cache" "$(etat)" "$e0"; attendu "RP-8 principale (tête et fichiers modifiés)" "$(princ)" "$p0"
echo "bilan : $N contrôles, $KO écart(s) ; $(date -u +%Y-%m-%dT%H:%M:%SZ)"
[ "$KO" = 0 ]
