#!/usr/bin/env bash
# Signature LOCALE de prefetch-gomod par closure (cadrage-signature-tache.md). Ni cluster, ni vrai Zot, ni liste revue.
#   repetition  deux clés jetables, effacées à la fin ; témoins, négatifs, égalité au pod joué, bundles témoins dans un Zot jetable
#   signer      même chemin avec la clé des tâches (lue par tkn, jamais affichée), SUR ACCORD du propriétaire : ACCORD='<réponse>' ;
#               empreintes de la répétition exigées ; écrit pod/prefetch-gomod.closure-da50a7cc.signee.yaml
#   (la tâche signée le 24/12/2026, image 92150d07, reste dans pod/prefetch-gomod.closure.signee.yaml)
# Usage (racine du worktree) : bash signature_tache.sh repetition | signer
set -uo pipefail
export LC_ALL=C TZ=Europe/Paris KUBECONFIG=/dev/null   # le fuseau change le digest d'un bundle ; aucun cluster joint
ici=$(cd "$(dirname "$0")/.." && pwd); B=$ici/../../bricks; cd "$ici/../../.." || exit 1
mode=${1:-}; case $mode in repetition|signer) ;; *) sed -n 2,8p "$0"; exit 64 ;; esac
CLE=$HOME/.cache/supply-chain-poc/08/secrets/taches.key; PUB=$HOME/.cache/supply-chain-poc/08/pki/taches.pub
IMAGE=sc-stockage.poc.test:5000/plateforme/outils-prefetch-closure@sha256:6f9359b159527b146504c7c85b33801ec0532607f332eb0979e1a1ce426eb265
JOUE=$HOME/.cache/supply-chain-argo-l3/remplacant-go/pod-da50a7cc; SORTIE=$ici/pod/prefetch-gomod.closure-da50a7cc.signee.yaml; R=127.0.0.1:5077
V1=$B/08-trust-plane/politique/taches/prefetch-gomod.signee.yaml; V2=$B/06-deb-sbuild/fermetures/prefetch-gomod.signee.yaml
# objet de l'accord, épinglé après la répétition : sha256 du rendu, puis de la signée hors ligne de signature
RENDU=640a3801b8e78ee0aec4820edecd53345ec7c8108a557de49a6a4163fe80d248
SANS_SIG=02f83295b72cc890dece144236c8d9265cef171e797b3e74e871b0d965b74429
N=0; KO=0; pid=
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verifie() { tkn task verify "$1" -K "$2" > "$W/verif.out" 2>&1 && echo acceptée || echo refusée; }
refus() { attendu "$1" "$(verifie "$2" "$3")" refusée; echo "     raison : $(grep -m1 -i error "$W/verif.out" | cut -c1-160)"; }
sans() { grep -v 'tekton.dev/signature:' "$1" | sha256sum | cut -c1-64; }
if [ "$mode" = signer ]; then
  : "${ACCORD:?accord du propriétaire requis}"; [ -n "$RENDU" ] && [ -n "$SANS_SIG" ] || { echo "empreintes non épinglées"; exit 1; }
  [ ! -e "$SORTIE" ] || { echo "existe déjà : $SORTIE"; exit 1; }
fi
[ "$(ss -ltn | grep -c ':5077 ')" = 0 ] || { echo "port 5077 occupé"; exit 1; }
umask 077; W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/signature.XXXXXX")
fin() { [ -z "$pid" ] || { kill "$pid"; wait "$pid"; } 2>/dev/null; rm -r -f --one-file-system -- "${W:?}"; }; trap fin EXIT
for k in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/$k.key" 2>/dev/null; openssl pkey -in "$W/$k.key" -pubout -out "$W/$k.pub"; done
if [ "$mode" = signer ]; then cle=$CLE pub=$PUB autre=$W/a.pub; else cle=$W/a.key pub=$W/a.pub autre=$PUB; fi
echo "# $mode, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), tkn $(tkn version --component client 2>/dev/null)"
[ "$mode" = signer ] && echo "accord du propriétaire : « $ACCORD »"
echo "## rendu (commentaires d'en-tête retirés, image épinglée)"
grep -v '^#' "$ici/pod/prefetch-gomod.closure.yaml" | sed "s#@PREFETCH@#$IMAGE#" > "$W/rendu.yaml"
echo "     sha256 $(sha256sum < "$W/rendu.yaml" | cut -c1-64)"; [ -z "$RENDU" ] || attendu "rendu épinglé" "$(sha256sum < "$W/rendu.yaml" | cut -c1-64)" "$RENDU"
echo "## S-1 témoins en service"
for v in "$V1" "$V2"; do attendu "${v#"$B"/}, clé des tâches" "$(verifie "$v" "$PUB")" acceptée; refus "${v#"$B"/}, clé jetable" "$v" "$W/b.pub"; done
echo "## S-2 signature"
tkn task sign "$W/rendu.yaml" -K "$cle" -f "$W/signee.yaml" > "$W/sign.out" 2>&1; attendu "tkn task sign, code" $? 0
attendu "signée, sa clé" "$(verifie "$W/signee.yaml" "$pub")" acceptée; refus "signée, clé b" "$W/signee.yaml" "$W/b.pub"; refus "signée, l'autre clé" "$W/signee.yaml" "$autre"
attendu "lignes de signature" "$(grep -c 'tekton.dev/signature:' "$W/signee.yaml")" 1
echo "     hors signature : $(sans "$W/signee.yaml")"; [ -z "$SANS_SIG" ] || attendu "hors signature, épinglée" "$(sans "$W/signee.yaml")" "$SANS_SIG"
tkn task sign "$W/rendu.yaml" -K "$W/b.key" -f "$W/signee-b.yaml" > /dev/null 2>&1; attendu "hors signature, égale sous la clé b" "$(sans "$W/signee-b.yaml")" "$(sans "$W/signee.yaml")"
echo "## S-3 négatifs"
sed 's/6f9359b159527b14/6f9359b159527b15/' "$W/signee.yaml" > "$W/n1.yaml"; sed 's/closure fetch "\$src"/closure  fetch "$src"/' "$W/signee.yaml" > "$W/n2.yaml"
for x in 1 2; do attendu "négatif $x diffère de la signée" "$(cmp -s "$W/n$x.yaml" "$W/signee.yaml" && echo non || echo oui)" oui; done
refus "digest de l'image changé" "$W/n1.yaml" "$pub"; refus "script changé" "$W/n2.yaml" "$pub"
echo "## S-4 signé = joué dans le pod du 27/12"
/usr/bin/python3 -I - "$W/signee.yaml" "$W/rendu.yaml" "$JOUE/pod-fin.json" <<'P' > "$W/s4.txt" 2>&1
import base64, hashlib, json, sys, yaml
s, r = (yaml.safe_load(open(f)) for f in sys.argv[1:3]); pod = json.load(open(sys.argv[3]))["spec"]
def net(x):
    if isinstance(x, dict): return {k: v for k, v in ((k, net(v)) for k, v in x.items()) if v not in (None, "", {}, []) or k == "emptyDir"}
    return [net(v) for v in x] if isinstance(x, list) else x
s2 = json.loads(json.dumps(s)); s2["metadata"].pop("annotations", None)
print("signée égale au rendu|", net(s2) == net(r))
p, g = s["spec"]["steps"][0], s["spec"]["stepTemplate"]; c = pod["containers"][0]; i = pod["initContainers"][0]
sc = p["script"].replace("$(workspaces.sortie.path)", "/workspace/sortie")
for x in s["spec"]["results"]: sc = sc.replace(f"$(results.{x['name']}.path)", f"/tekton/results/{x['name']}")
joue = base64.b64decode(next(e["value"] for e in i["env"] if e["name"] == "SCRIPT"))
print("script égal au script joué|", sc.encode() == joue); print("script-0|", hashlib.sha256(sc.encode()).hexdigest()[:8])
print("image|", p["image"] == c["image"] == i["image"])
print("variables, mêmes noms et même ordre|", [e["name"] for e in p["env"]] == [e["name"] for e in c["env"]])
print("contexte de sécurité du pas|", g["securityContext"] == c["securityContext"])
m = {(x["name"], x["mountPath"], x.get("readOnly", False)) for x in c["volumeMounts"]}
print("montages de la tâche présents|", {(x["name"], x["mountPath"], x.get("readOnly", False)) for x in g["volumeMounts"]} <= m)
print("montages du pod en plus|", sorted(x[0] for x in m - {(x["name"], x["mountPath"], x.get("readOnly", False)) for x in g["volumeMounts"]}))
P
while IFS='|' read -r t v; do v=${v# }; case $t in script-0) attendu "script-0" "$v" ea4bdd85 ;; "montages du pod en plus") echo "     $t : $v" ;; *) attendu "$t" "$v" True ;; esac; done < "$W/s4.txt"
attendu "comparaison menée au bout (lignes)" "$(wc -l < "$W/s4.txt")" 8
echo "## S-5 bundles témoins, Zot jetable"
mkdir -p "$W/zot"; jq --arg d "$W/zot" '.storage.rootDirectory = $d | .http.port = "5077" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$W/zot.json"
zot serve "$W/zot.json" > "$W/zot.log" 2>&1 & pid=$!
for _ in {1..30}; do curl -fsS "http://$R/v2/" > /dev/null 2>&1 && break; sleep 0.5; done
b() { tkn bundle push "$R/tekton/tasks/prefetch-gomod:$1" -f "$2" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"; crane digest --insecure "$R/tekton/tasks/prefetch-gomod:$1" 2>&1; }
attendu "bundle de la version 1" "$(b v1 "$V1")" sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
attendu "bundle de la version 2" "$(b v2 "$V2")" sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f
d=$(b n1 "$W/signee.yaml"); attendu "bundle de la signée, deux poussées" "$(b n2 "$W/signee.yaml")" "$d"
[ "$mode" = signer ] && echo "     bundle prévu : $d" || echo "     (digest sans valeur ici : il dépend de la signature)"
if [ "$mode" = signer ]; then [ "$KO" = 0 ] && install -m 644 "$W/signee.yaml" "$SORTIE" && echo "écrite : ${SORTIE#"$PWD"/}, sha256 $(sha256sum < "$SORTIE" | cut -c1-64)" || echo "écart : rien n'est écrit"; fi
echo "## bilan : $N contrôles, $KO écart(s), fin $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
