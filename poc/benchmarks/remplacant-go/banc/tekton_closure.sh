#!/usr/bin/env bash
# closure dans Tekton (cadrage-tekton.md) : pipeline prefetch-sources-sample-app de closure et trois bundles. HÔTE SEUL : ni cluster, ni
# vrai Zot, ni liste revue. Méthode de benchmarks/fermetures/{pipeline,bundles}.sh (26 et 27/11/2026, non touchés).
#   repetition  deux clés jetables, effacées à la fin ; bundles dans un Zot jetable (127.0.0.1:5077)
#   signer      même chemin avec la clé des tâches (lue par tkn, jamais affichée), SUR ACCORD du propriétaire : ACCORD='<réponse>' ;
#               empreintes de la répétition exigées ; écrit pod/prefetch-sources-sample-app.closure-da50a7cc.signee.yaml (celle du 25/12/2026 reste à côté)
# Usage (racine du worktree) : bash tekton_closure.sh repetition | signer
set -uo pipefail
export LC_ALL=C TZ=Europe/Paris KUBECONFIG=/dev/null; unset SOURCE_DATE_EPOCH   # tkn écrit l'époque 0 en heure locale : le digest en dépend
ici=$(cd "$(dirname "$0")/.." && pwd); B=$ici/../../bricks; cd "$ici/../../.." || exit 1
mode=${1:-}; case $mode in repetition|signer) ;; *) sed -n 2,8p "$0"; exit 64 ;; esac
O=$HOME/.cache/supply-chain-poc/08; CLE=$O/secrets/taches.key; PUB=$O/pki/taches.pub; REG=sc-stockage.poc.test:5000; R=127.0.0.1:5077; TAG=closure-da50a7cc   # le tag « closure » du 25/12/2026 reste en place
GABARIT=$B/06-deb-sbuild/fermetures/prefetch-sources-sample-app.yaml; NOM=prefetch-sources-sample-app
SERVICE=$O/travail/s4b-06/$NOM-signee.yaml   # pipeline en service (rejeu du 01/12/2026), lue seulement
SORTIE=$ici/pod/$NOM.closure-da50a7cc.signee.yaml
T1=$ici/pod/prefetch-gomod.closure-da50a7cc.signee.yaml; T2=$ici/pod/publier-fermeture.closure.signee.yaml
S1=$B/06-deb-sbuild/fermetures/prefetch-gomod.signee.yaml; S2=$B/08-trust-plane/politique/taches/publier-fermeture.signee.yaml
SHA1=a29d3000ead86778424d4480c9b2f16e830b1e2a8b481f4e303e936d8d94a93f; SHA2=582b4299a321f70a0eadbf1880681302851588c3e4b8ee765601665281b3c1b4
D1=sha256:6a97118d4241c997e8246c649fbf43422b185d3ee168067b16e0679a225e71ff; D2=sha256:0765bf9886388b8e7929238f53e80486ea7bc38b574de8846f639723c47e2db0
E1=sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f; E2=sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
E3=sha256:d35343581a0558e37dee592e058693109104728bfd1ba7797ff1ee60fcf83b71
PAQUETS='[{"type": "gomod"}, {"type": "npm", "path": "web"}]'; DEPOT=$REG/builds/fermetures/essai
# objet de l'accord, épinglé après la répétition : sha256 du rendu, puis de la signée hors ligne de signature
RENDU=cbc857ace1def446295bd378407d4f902a9115ffd0810713109a331076f31bb3
SANS_SIG=3c9f8a33311fe736757fdf64a13065349fd247e8cf89d3e13ac38289bbc96d34
N=0; KO=0; pid=
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verifie() { tkn "$1" verify "$2" -K "$3" < /dev/null > "$W/verif.out" 2>&1 && echo acceptée || echo refusée; }
refus() { attendu "$1" "$(verifie pipeline "$2" "$3")" refusée; echo "     raison : $(grep -m1 -i error "$W/verif.out" | cut -c1-160)"; }
sans() { grep -v 'tekton.dev/signature:' "$1" | sha256sum | cut -c1-64; }
rendre() { # prefetch publication dépôt : gabarit de la 06, commentaires d'en-tête retirés
  grep -v '^#' "$GABARIT" | sed -e "s#@PREFETCH_GOMOD@#$1#" -e "s#@PUBLIER_FERMETURE@#$2#" -e "s#@PAQUETS@#$PAQUETS#" -e "s#@DEPOT_FERMETURE@#$3#"; }
digest() { crane digest --insecure "$R/$1" < /dev/null 2> "$W/crane.err" || { grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err" && echo absent || echo "non concluant"; }; }
brut() { tkn bundle push "$R/$1" -f "$2" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"; }
pousse() { # dépôt tag fichier digest prévu : tag et digest absents exigés, puis poussée et digest relu
  local t d; t=$(digest "$1:$2"); d=$(digest "$1@$4")
  [ "$t $d" = "absent absent" ] || { echo "refus (tag : $t, digest prévu : $d)"; return 1; }
  brut "$1:$2" "$3"; d=$(digest "$1:$2"); [ "$d" = "$4" ] && echo "poussé, digest prévu" || { echo "écart : $d"; return 1; }; }
relue() { # dépôt@digest : l'unique objet du bundle, écrit dans $W/relu.yaml
  local l; crane manifest --insecure "$R/$1" < /dev/null > "$W/m.json"; [ "$(jq '.layers | length' "$W/m.json")" = 1 ] || { echo couches; return; }
  l=$(jq -r '.layers[0].digest' "$W/m.json"); rm -r -f -- "${W:?}/relu"; mkdir "$W/relu"; crane blob --insecure "$R/${1%@*}@$l" < /dev/null | tar -xz -C "$W/relu"
  [ "$(ls "$W/relu" | wc -l)" = 1 ] && cp "$W/relu/$(ls "$W/relu")" "$W/relu.yaml" && ls "$W/relu"; }
egaux() { /usr/bin/python3 -I -c 'import sys, yaml; a, b = (yaml.safe_load(open(f)) for f in sys.argv[1:]); print("égal" if a == b else "différent")' "$1" "$2"; }

if [ "$mode" = signer ]; then
  : "${ACCORD:?accord du propriétaire requis}"; [ -n "$RENDU" ] && [ -n "$SANS_SIG" ] || { echo "empreintes non épinglées"; exit 1; }
  [ ! -e "$SORTIE" ] || { echo "existe déjà : $SORTIE"; exit 1; }
fi
[ "$(ss -ltn | grep -c ':5077 ')" = 0 ] || { echo "port 5077 occupé"; exit 1; }
umask 077; W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/tekton.XXXXXX")
fin() { [ -z "$pid" ] || { kill "$pid"; wait "$pid"; } 2>/dev/null; rm -r -f --one-file-system -- "${W:?}"; }; trap fin EXIT
for k in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/$k.key" 2>/dev/null; openssl pkey -in "$W/$k.key" -pubout -out "$W/$k.pub"; done
if [ "$mode" = signer ]; then cle=$CLE pub=$PUB autre=$W/a.pub; else cle=$W/a.key pub=$W/a.pub autre=$PUB; fi
echo "# $mode, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), tkn $(tkn version --component client 2>/dev/null), époque 0 à $(date -d @0 +%:z)"
[ "$mode" = signer ] && echo "accord du propriétaire : « $ACCORD »"
attendu "tkn, fuseau" "$(tkn version --component client 2>/dev/null) $(date -d @0 +%:z)" "0.46.2 +01:00"
mkdir -p "$W/zot"; jq --arg d "$W/zot" '.storage.rootDirectory = $d | .http.port = "5077" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$W/zot.json"
zot serve "$W/zot.json" > "$W/zot.log" 2>&1 & pid=$!
for _ in {1..30}; do curl -fsS "http://$R/v2/" > /dev/null 2>&1 && break; sleep 0.5; done

echo "## TK-1 bundles des deux tâches"
attendu "fichiers signés" "$(sha256sum "$T1" "$T2" | cut -c1-64 | paste -sd' ' -)" "$SHA1 $SHA2"
for f in "$T1" "$T2"; do attendu "${f##*/}, clé des tâches" "$(verifie task "$f" "$PUB")" acceptée; done
P1=tekton/tasks/prefetch-gomod; P2=tekton/tasks/publier-fermeture; P3=tekton/pipelines/$NOM
brut "$P1:s4b" "$S1"; attendu "témoin en service, prefetch-gomod" "$(digest "$P1:s4b")" "$E1"
brut "$P2:f2" "$S2"; attendu "témoin en service, publier-fermeture" "$(digest "$P2:f2")" "$E2"
brut "$P3:s4b" "$SERVICE"; attendu "témoin en service, pipeline" "$(digest "$P3:s4b")" "$E3"
attendu "$P1:$TAG" "$(pousse "$P1" "$TAG" "$T1" "$D1")" "poussé, digest prévu"
attendu "$P2:$TAG" "$(pousse "$P2" "$TAG" "$T2" "$D2")" "poussé, digest prévu"
TZ=UTC brut "$P1:utc" "$T1"; attendu "sous TZ=UTC, digest" "$([ "$(digest "$P1:utc")" = "$D1" ] && echo égal || echo autre)" autre
for x in "$P1@$D1|$T1|$S1" "$P2@$D2|$T2|$S2"; do IFS='|' read -r a b c <<< "$x"
  attendu "$a, objet du bundle" "$(relue "$a")" "$(basename "${a%@*}")"; attendu "   égal au fichier signé, différent de la version en service" "$(egaux "$W/relu.yaml" "$b") $(egaux "$W/relu.yaml" "$c")" "égal différent"; done

echo "## TK-2 témoin : pipeline en service refaite depuis le gabarit"
attendu "pipeline en service, clé des tâches" "$(verifie pipeline "$SERVICE" "$PUB")" acceptée; refus "pipeline en service, clé jetable" "$SERVICE" "$W/b.pub"
rendre "$REG/$P1@$E1" "$REG/$P2@$E2" "$REG/builds/fermetures/sample-app-sources" > "$W/service.yaml"
tkn pipeline sign "$W/service.yaml" -K "$W/a.key" -f "$W/service-signee.yaml" > /dev/null 2>&1; attendu "hors signature, égale à celle en service" "$(sans "$W/service-signee.yaml")" "$(sans "$SERVICE")"

echo "## TK-3 rendu de la pipeline de closure"
rendre "$REG/$P1@$D1" "$REG/$P2@$D2" "$DEPOT" > "$W/rendu.yaml"
attendu "variables non rendues" "$(grep -c '@[A-Z_]*@' "$W/rendu.yaml")" 0; attendu "demande" "$(yq -r '.spec.tasks[0].params[] | select(.name == "paquets") | .value' "$W/rendu.yaml" < /dev/null)" "$PAQUETS"
echo "     sha256 $(sha256sum < "$W/rendu.yaml" | cut -c1-64)"; [ -z "$RENDU" ] || attendu "rendu épinglé" "$(sha256sum < "$W/rendu.yaml" | cut -c1-64)" "$RENDU"
diff "$W/service.yaml" "$W/rendu.yaml" | grep '^[<>]' | sed 's/^/     /' > "$W/diff.txt"; cat "$W/diff.txt"; attendu "lignes changées face au service (retirées, ajoutées)" "$(grep -c '<' "$W/diff.txt") $(grep -c '>' "$W/diff.txt")" "3 3"

echo "## TK-4 signature"
tkn pipeline sign "$W/rendu.yaml" -K "$cle" -f "$W/signee.yaml" > "$W/sign.out" 2>&1; attendu "tkn pipeline sign, code" $? 0
attendu "signée, sa clé" "$(verifie pipeline "$W/signee.yaml" "$pub")" acceptée; refus "signée, clé b" "$W/signee.yaml" "$W/b.pub"; refus "signée, l'autre clé" "$W/signee.yaml" "$autre"
attendu "lignes de signature" "$(grep -c 'tekton.dev/signature:' "$W/signee.yaml")" 1
echo "     hors signature : $(sans "$W/signee.yaml")"; [ -z "$SANS_SIG" ] || attendu "hors signature, épinglée" "$(sans "$W/signee.yaml")" "$SANS_SIG"
tkn pipeline sign "$W/rendu.yaml" -K "$W/b.key" -f "$W/signee-b.yaml" > /dev/null 2>&1; attendu "hors signature, égale sous la clé b" "$(sans "$W/signee-b.yaml")" "$(sans "$W/signee.yaml")"

echo "## TK-5 négatifs"
sed 's/@sha256:0765bf98/@sha256:0765bf99/' "$W/signee.yaml" > "$W/n1.yaml"; sed 's/"path": "web"/"path": "autre"/' "$W/signee.yaml" > "$W/n2.yaml"
sed 's#builds/fermetures/essai#builds/fermetures/sample-app#' "$W/signee.yaml" > "$W/n3.yaml"; yq 'del(.spec.tasks[1])' "$W/signee.yaml" > "$W/n4.yaml" < /dev/null
i=0; for t in "digest d'une tâche changé" "demande changée" "dépôt changé" "tâche publier retirée"; do i=$((i + 1))
  attendu "négatif $i diffère de la signée" "$(egaux "$W/n$i.yaml" "$W/signee.yaml")" différent; refus "$t" "$W/n$i.yaml" "$pub"; done

echo "## TK-6 accord entre la pipeline et les tâches"
/usr/bin/python3 -I - "$W/signee.yaml" "$T1" "$T2" <<'P' > "$W/tk6.txt" 2>&1
import re, sys, yaml
p, *ts = (yaml.safe_load(open(f)) for f in sys.argv[1:]); t = {x["metadata"]["name"]: x["spec"] for x in ts}; vus = {}
for e in p["spec"]["tasks"]:
    nom = next(x["value"] for x in e["taskRef"]["params"] if x["name"] == "name"); s = t[nom]; vus[e["name"]] = s
    print(f"{nom}, paramètres|", sorted(x["name"] for x in e["params"]) == sorted(x["name"] for x in s["params"]))
    print(f"{nom}, workspaces|", [x["name"] for x in e["workspaces"]] == [x["name"] for x in s["workspaces"]])
for r in p["spec"]["results"]:
    a, b = re.fullmatch(r"\$\(tasks\.(.+)\.results\.(.+)\)", r["value"]).groups(); print(f"résultat {r['name']}|", b in [x["name"] for x in vus[a]["results"]])
print("publier après prefetch|", p["spec"]["tasks"][1]["runAfter"] == ["prefetch"])
P
while IFS='|' read -r t v; do attendu "$t" "${v# }" True; done < "$W/tk6.txt"; attendu "comparaison menée au bout (lignes)" "$(wc -l < "$W/tk6.txt")" 7

echo "## TK-7 bundle de la pipeline"
brut "$P3:essai1" "$W/signee.yaml"; D3=$(digest "$P3:essai1"); brut "$P3:essai2" "$W/signee.yaml"; attendu "deux poussées" "$(digest "$P3:essai2")" "$D3"
attendu "objet du bundle" "$(relue "$P3@$D3")" "$NOM"; attendu "   égal à la signée" "$(egaux "$W/relu.yaml" "$W/signee.yaml")" égal; attendu "   relue, sa clé" "$(verifie pipeline "$W/relu.yaml" "$pub")" acceptée
[ "$mode" = signer ] && echo "     bundle prévu : $D3" || echo "     (digest sans valeur ici : il dépend de la signature)"

echo "## TK-8 garde de poussée"
attendu "tag occupé par un autre digest" "$(pousse "$P1" s4b "$T1" "$D1" | cut -d" " -f1)" refus; attendu "   le tag n'a pas bougé" "$(digest "$P1:s4b")" "$E1"
attendu "digest déjà présent, tag neuf" "$(pousse "$P1" neuf "$T1" "$D1" | cut -d" " -f1)" refus; attendu "   le tag neuf n'existe pas" "$(digest "$P1:neuf")" absent
attendu "digest prévu altéré : arrêt sur l'écart" "$(pousse "$P3" altere "$SERVICE" "sha256:$(printf 0%.0s {1..64})" | cut -d" " -f1)" écart

if [ "$mode" = signer ]; then [ "$KO" = 0 ] && install -m 644 "$W/signee.yaml" "$SORTIE" && echo "écrite : ${SORTIE#"$PWD"/}, sha256 $(sha256sum < "$SORTIE" | cut -c1-64)" || echo "écart : rien n'est écrit"; fi
echo "## bilan : $N contrôles, $KO écart(s), fin $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
