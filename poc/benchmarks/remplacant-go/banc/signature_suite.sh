#!/usr/bin/env bash
# Signature LOCALE des deux pipelines d'essai (cadrage-publication.md, PB-1). Tiré de signature_publier.sh. Ni cluster, ni vrai Zot, ni liste revue.
#   repetition  clés jetables ; témoins, négatifs, bundles dans un Zot jetable
#   signer      même chemin avec la clé des tâches (lue par tkn, jamais affichée), SUR ACCORD : ACCORD='<réponse>' ; écrit suite/*.closure.signee.yaml
# Usage (racine du worktree) : mise exec -- bash signature_suite.sh repetition | signer
set -uo pipefail
export LC_ALL=C TZ=Europe/Paris KUBECONFIG=/dev/null; unset SOURCE_DATE_EPOCH   # le fuseau change le digest d'un bundle ; aucun cluster joint
ici=$(cd "$(dirname "$0")/.." && pwd); B=$ici/../../bricks; cd "$ici/../../.." || exit 1; S=$ici/suite
mode=${1:-}; case $mode in repetition|signer) ;; *) sed -n 2,6p "$0"; exit 64 ;; esac
CLE=$HOME/.cache/supply-chain-poc/08/secrets/taches.key; PUB=$HOME/.cache/supply-chain-poc/08/pki/taches.pub; PRINCIPALE=claude/focused-fermi-ul5y20; R=127.0.0.1:5083
# genre|sha256 de suite/ (objet de l'accord, commit 2cebeb19)|pipeline en service|son bundle
OBJETS="deb|32c863aee15a2b30dd1259b04d8879b2745b6730d38816814c7f706255c771f7|poc/bricks/07d-deb-go126/deb/sample-app-deb-4.signee.yaml|sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af
rpm|dad281cf78acfc6096bef5dc9c21950c8283075b50636d05e5516a9638f6ca04|poc/bricks/05-rpm-mock/construction/sample-app-rpm.m1b.signee.yaml|sha256:7d361cb1d5ea9b7994727f839bc4365a29e4ebdc7948fceff4176b4a371abd6a"
N=0; KO=0; pid=
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verifie() { tkn pipeline verify "$1" -K "$2" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée; }
egaux() { /usr/bin/python3 -I -c 'import sys, yaml
a, b = (yaml.safe_load(open(f, encoding="utf-8")) for f in sys.argv[1:])
for x in (a, b):
    n = x["metadata"].get("annotations", {}); n.pop("tekton.dev/signature", None)
    if not n: x["metadata"].pop("annotations", None)
print("égal" if a == b else "différent")' "$1" "$2"; }
[ "$mode" = repetition ] || : "${ACCORD:?accord du propriétaire requis}"
[ "$(ss -ltn | grep -c ':5083 ')" = 0 ] || { echo "port 5083 occupé"; exit 1; }
umask 077; W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/signature.XXXXXX")
fin() { [ -z "$pid" ] || { kill "$pid"; wait "$pid"; } 2>/dev/null; rm -r -f --one-file-system -- "${W:?}"; }; trap fin EXIT
for k in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/$k.key" 2>/dev/null; openssl pkey -in "$W/$k.key" -pubout -out "$W/$k.pub"; done
if [ "$mode" = signer ]; then cle=$CLE pub=$PUB autre=$W/a.pub; else cle=$W/a.key pub=$W/a.pub autre=$PUB; fi
echo "# $mode, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), tkn $(tkn version --component client 2>/dev/null)"; [ "$mode" = repetition ] || echo "accord du propriétaire : « $ACCORD »"
mkdir "$W/zot"; jq --arg d "$W/zot" '.storage.rootDirectory = $d | .http.port = "5083" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$W/zot.json"; zot serve "$W/zot.json" > "$W/zot.log" 2>&1 & pid=$!
for _ in {1..30}; do curl -fsS "http://$R/v2/" > /dev/null 2>&1 && break; sleep 0.5; done
b() { tkn bundle push "$R/tekton/pipelines/$1" -f "$2" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"; crane digest --insecure "$R/tekton/pipelines/$1" 2>&1; }
while IFS='|' read -r g h src bundle <&3; do f=$S/sample-app-$g.closure.yaml; s=$W/$g.signee.yaml; echo "== $g"
  attendu "fichier, objet de l'accord" "$(sha256sum < "$f" | cut -c1-64)" "$h"
  git show "$PRINCIPALE:$src" > "$W/service.yaml"; attendu "témoin, pipeline en service : clé des tâches, clé jetable, bundle" "$(verifie "$W/service.yaml" "$PUB") $(verifie "$W/service.yaml" "$W/b.pub") $(b "sample-app-$g:service" "$W/service.yaml")" "acceptée refusée $bundle"
  if [ "$mode" = signer ]; then [ ! -e "$S/sample-app-$g.closure.signee.yaml" ] || { attendu "sortie $g" "existe déjà" absente; continue; }; fi
  tkn pipeline sign "$f" -K "$cle" -f "$s" < /dev/null > "$W/sign.out" 2>&1; attendu "tkn pipeline sign, code" $? 0
  attendu "signée : sa clé, clé b, l'autre clé" "$(verifie "$s" "$pub") $(verifie "$s" "$W/b.pub") $(verifie "$s" "$autre")" "acceptée refusée refusée"
  attendu "signée, hors signature = fichier ; lignes de signature" "$(egaux "$s" "$f") $(grep -c 'tekton.dev/signature:' "$s")" "égal 1"
  sed "s#builds/essai-closure-$g#builds/sample-app-$g#" "$s" > "$W/n1.yaml"; sed 's/@sha256:7959d4bb/@sha256:7959d4bc/' "$s" > "$W/n2.yaml"
  for x in 1 2; do attendu "négatif $x : contenu, signature" "$(egaux "$W/n$x.yaml" "$s") $(verifie "$W/n$x.yaml" "$pub")" "différent refusée"; done
  d=$(b "sample-app-$g:1" "$s"); attendu "deux poussées, même digest" "$(b "sample-app-$g:2" "$s")" "$d"; [ "$mode" = repetition ] || echo "     bundle prévu : $d"
done 3<<< "$OBJETS"
if [ "$mode" = signer ]; then if [ "$KO" = 0 ]; then for g in deb rpm; do install -m 644 "$W/$g.signee.yaml" "$S/sample-app-$g.closure.signee.yaml"; echo "écrite : suite/sample-app-$g.closure.signee.yaml, sha256 $(sha256sum < "$S/sample-app-$g.closure.signee.yaml" | cut -c1-64)"; done; else echo "écart : rien n'est écrit"; fi; fi
echo "## bilan : $N contrôles, $KO écart(s), fin $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
