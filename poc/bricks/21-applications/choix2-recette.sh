#!/usr/bin/env bash
# Brique 21, choix 2, vérification 2, partie jouable sur l'hôte : la source de caddy avec la recette de sample-app (brique 04).
# Prédictions : resultats/choix2-recette-predictions.md. Ni cluster, ni Zot, ni VM, ni signature, ni téléchargement.
#   1. image : même construction que caddy-construire.sh (BuildKit 0.25.2 sans root, arrêté à la fin par son PID), recette de la 04
#   2. règles : provenance réelle de c2-caddy-1, où les deux tâches de caddy sont remplacées par celles de sample-app (empreintes de la
#      liste revue) ; FABRIQUÉE, jamais signée. Règles de la porte jouées par ec opa eval, sans interface réseau (banc de caddy-porte.sh)
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/choix2-recette.sh ; PASSAGE=N pour un passage suivant
#   passage 2 : témoin qui refuse (T-) et composants vus par Syft (R2-6), ajoutés après la relecture du premier
#   travail gardé : ~/.cache/supply-chain-poc/21/choix2-recette<N> (sources d'un tiers, jamais dans git) ; son dossier bk, l'état de
#   BuildKit (environ 1,5 Go), s'efface à la main ensuite, par chemin littéral
set -uo pipefail
export LC_ALL=C
umask 022
N=${PASSAGE:-1}; [[ $N =~ ^[1-9][0-9]*$ ]] || { echo "PASSAGE : chiffres seulement" >&2; exit 2; }
RACINE=$PWD
here=$RACINE/poc/bricks/21-applications
P08=$RACINE/poc/bricks/08-trust-plane
C=$HOME/.cache/supply-chain-poc
O=$C/outils
E=$C/21/caddy
W=$C/21/choix2-recette$N
LOG=$here/resultats/choix2-recette${PASSAGE:+-passage$PASSAGE}.log
LAYOUT=$C/08/travail/buildkit/layout/builder
BUILDER=sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7   # tâche 4dcbc4b7 (07c)
RECETTE=$RACINE/poc/bricks/04-hermetic-repro
GODIR=$O/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64
CADDY=$C/21/c1/construire-1/prov.jsonl
CADDY_F=$C/21/c1/prefetch-1/prov.jsonl
CPOL=$C/16/u24-q-cpol/depot
CPOL_ARBRE=$(sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p' "$P08/politique.sh")
bkn=$O/buildkit-nix/bin
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$W" ] || { echo "dossier déjà présent : $W" >&2; exit 2; }
[ "$(df -BM --output=avail "$HOME" | tail -1 | tr -dc 0-9)" -ge 20480 ] || { echo "moins de 20 Go libres" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0; pid=
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
fin() { [ -z "$pid" ] || { kill "$pid" 2> /dev/null; wait "$pid" 2> /dev/null; }; }
trap fin EXIT
sha() { sha256sum < "$1" | cut -c1-64; }
mkdir -p "$W/bk" "$W/src" "$W/oci" "$W/extrait" "$W/lib" "$W/e"
echo "# choix2-recette.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"

echo "## 1. source de caddy, recette de sample-app"
T4=$P08/politique/taches/construire-image.signee.yaml
egal "recette de la 04 : empreinte contrôlée par la tâche signée" "$(grep -c "$(sha "$RECETTE/Dockerfile")" "$T4" | awk '{print ($1 > 0) ? "oui" : "non"}')" oui
egal "image de build : digest du layout" "$(jq -r '.manifests[0].digest' "$LAYOUT/index.json")" "$BUILDER"
tar -C "$W/src" -xf "$E/src.tar"
"$(mise which rootlesskit)" --state-dir="$W/bk/rk" --net=host "$bkn/buildkitd" --rootless --root "$W/bk/root" --addr "unix://$W/bk/sock" \
  --oci-worker=true --containerd-worker=false --oci-worker-snapshotter=native --oci-worker-binary="$O/runc-nix/bin/runc" > "$W/bk/buildkitd.log" 2>&1 &
pid=$!
for _ in $(seq 30); do "$bkn/buildctl" --addr "unix://$W/bk/sock" debug workers > /dev/null 2>&1 && break; sleep 1; done
t=$(date +%s)
"$bkn/buildctl" --addr "unix://$W/bk/sock" build --frontend dockerfile.v0 --no-cache --opt build-arg:SOURCE_DATE_EPOCH=0 \
  --local context="$W/src" --local dockerfile="$RECETTE" --opt filename=Dockerfile \
  --oci-layout magasin="$LAYOUT" --opt "context:builder=oci-layout://magasin@$BUILDER" --local deps="$E/fermeture" --opt context:deps=local:deps \
  --output "type=oci,dest=$W/image.tar,rewrite-timestamp=true" > /dev/null 2> "$W/image.log"; c=$?
egal "R2-1 construction : code" "$c" 0
echo "  $(($(date +%s) - t)) s"
if [ "$c" = 0 ]; then
  tar -C "$W/oci" -xf "$W/image.tar"
  d=$(jq -r '.manifests[0].digest' "$W/oci/index.json"); m=$W/oci/blobs/sha256/${d#sha256:}
  for l in $(jq -r '.layers[].digest[7:]' "$m"); do tar -C "$W/extrait" -xzf "$W/oci/blobs/sha256/$l"; done
  x=$W/extrait/sample-app
  egal "contenu de l'image" "$(cd "$W/extrait" && find . -type f | paste -sd' ' -)" ./sample-app
  echo "  image $d ; fichier de $(stat -c %s "$x") octets"
  egal "R2-2 nature du fichier : premiers octets" "$(head -c 7 "$x" | tr -d '\n')" '!<arch>'
  "$GODIR/bin/go" version -m "$x" > "$W/buildinfo" 2>&1; echo "  go version -m : code $?, $(head -1 "$W/buildinfo" | sed 's#.*/##' | cut -c1-160)"
  chmod u+x "$x"; unshare -rn env -i "$x" version > "$W/essai.out" 2>&1; c=$?
  egal "R2-3 le fichier ne s'exécute pas" "$([ "$c" != 0 ] && echo oui || echo non)" oui
  echo "  code $c : $(tail -1 "$W/essai.out" | sed 's#.*/##' | cut -c1-160)"
  mkdir -p "$W/maison"
  unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/maison" SYFT_CHECK_FOR_APP_UPDATE=false "$(mise which syft)" scan "oci-dir:$W/oci" -o "cyclonedx-json=$W/sbom.cdx" -q
  egal "Syft : code" "$?" 0
  egal "R2-6 PURL versionnées dans l'image (scanner.sh, ligne 92, en exige une)" "$(jq '[.components[]? | select((.purl // "") | contains("@"))] | length' "$W/sbom.cdx")" 0
else grep -E 'ERROR|error|no Go|package' "$W/image.log" | tail -6 | cut -c1-300; fi
fin; pid=

echo "## 2. règles de la porte, liste revue du dépôt"
git -C "$CPOL" archive "$CPOL_ARBRE" policy/lib policy/release | tar -xf - -C "$W/lib"
find "$W/lib" -name '*_test.rego' -delete
cp "$P08/politique/porte/taches.yml" "$W/e/liste.yml"
python3 -I - "$CADDY" "$CADDY_F" "$W/e" "$(cd "$RACINE" && python3 -I poc/bricks/21-applications/applications.py source caddy)" <<'PY'
import base64, copy, json, sys
prov, ferm, sortie, source = sys.argv[1:]
lire = lambda f: [json.loads(x) for x in open(f, encoding="utf-8") if x.strip()]
CA, CAF, SRC = lire(prov), lire(ferm), json.loads(source)
liste = open(f"{sortie}/liste.yml", encoding="utf-8").read()
SA = {"construire-image": ("37f0d39526affb3c65eec2ab066203a9bf1c57dd28706ea07443f8515d597c9b", "4dcbc4b7468137d894bb40085b32b9cc816a37bfece3204ed06466ee4741eb6b"),
      "preparer-entrees": ("3883ee292b2c12c79f08d0da9957585742b72795f1a9b38617a7f1e8f33d4250", "2070d601ae3c8df5f96500a3b05b1bdd8fb4441134cca31d20982a3fa098ebe4")}
assert all(x in liste for c in SA.values() for x in c)
FAUSSE = "0" * 64
assert FAUSSE not in liste
def remplacer(provs, seulement=None, par=None):
    r, vus = copy.deepcopy(provs), []
    for p in r:
        for d in p["predicate"]["buildDefinition"]["resolvedDependencies"]:
            for t, (a, b) in SA.items():
                b = par or b
                if seulement and t != seulement:
                    continue
                if d.get("digest", {}).get("sha256") == a:
                    d["digest"]["sha256"] = b
                if d.get("content"):
                    x = base64.b64decode(d["content"]).decode()
                    if a in x:
                        d["content"] = base64.b64encode(x.replace(a, b).encode()).decode()
                        vus.append(t)
    assert set(vus) == ({seulement} if seulement else set(SA)), vus
    assert not any(SA[t][0] in json.dumps(r) for t in set(vus))
    return r
for nom, provs in {"T": CA, "R": remplacer(CA), "S": remplacer(CA, "construire-image"), "N": remplacer(CA, "construire-image", FAUSSE)}.items():
    s, f = provs[0]["subject"][0], CAF[0]["subject"][0]
    json.dump({"attestations": [{"statement": p} for p in provs],
               "image": {"ref": f"{s['name']}@sha256:{s['digest']['sha256']}", "source": SRC, "signatures": [{"keyid": "", "sig": "simulée par le banc"}]},
               "banc_fermeture": {"ref": f"{f['name']}@sha256:{f['digest']['sha256']}", "enonces": CAF}}, open(f"{sortie}/{nom}.json", "w"))
PY
egal "entrées du banc écrites" "$(find "$W/e" -name '*.json' | wc -l)" 4
evaluer() {
  (cd "$W" && unshare -rn "$(command -v ec)" opa eval -f json -d lib/policy -d "$P08/politique/porte/porte.rego" -d "$here/caddy-porte.rego" -d e/liste.yml -i "e/$1.json" "$2") \
    2> "$W/$1.err" | jq -c '.result[0].expressions[0].value'
}
codes() { evaluer "$1" 'data.banc21.refus' | jq -r 'if type != "array" then "ILLISIBLE" elif length == 0 then "aucun" else map(.code) | unique | join(" ") end'; }
egal "paquets de règles chargés" "$(evaluer T 'count(data.banc21.presents)')" 9
egal "témoin : caddy avec ses tâches" "$(codes T)" aucun
egal "témoin qui refuse : construction d'empreinte non inscrite" "$(codes N)" trusted_task.trusted
egal "R2-4 caddy avec les deux tâches de sample-app" "$(codes R)" aucun
egal "R2-5 caddy, seule la construction de sample-app" "$(codes S)" aucun
trap - EXIT
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
