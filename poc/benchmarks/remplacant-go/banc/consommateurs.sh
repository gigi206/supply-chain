#!/usr/bin/env bash
# closure chez ses consommateurs (cadrage-consommateurs.md), à sec : aucun cluster, aucun registre.
#   image   CO-1, CO-2 : pas « assemblage » des tâches signées preparer-deb et preparer-rpm, sans réseau, dans la racine de l'image du service
#           (tache/racine, montée en surcouche jetable, jamais écrite), avec la fermeture de Hermeto, celle de closure, et trois témoins altérés
#   porte   CO-3 à CO-8 : règle de la porte (ec opa eval) sur des provenances réelles ; la liste revue n'est modifiée que dans une copie
# Usage : mise exec -- bash poc/benchmarks/remplacant-go/banc/consommateurs.sh image|porte …
set -euo pipefail
export LC_ALL=C.UTF-8
ici=$(cd "$(dirname "$0")/.." && pwd); D=$(git -C "$ici" rev-parse --show-toplevel); B=$D/poc/bricks
C=$HOME/.cache/supply-chain-argo-l3; P=$HOME/.cache/supply-chain-poc
RACINE=$C/tache/racine
F_CLOSURE=$C/remplacant-go/pod-publier/f/saine
F_HERMETO=$P/08/travail/construction/relu-fermeture
REEL=$C/remplacant-go/tekton-reel/enonces.jsonl
DEB4=$P/07d/construction-go-4/prov.json; FDEB=$P/07d/fermeture-go/prov.json; RPM=$P/05/banc-m4c-provenance-depot/deux/prov.json
VSRC=$P/chains-v0300/regles/verifs.json; F2=$P/03/f2/prov.json   # VSRC : banc de Chains v0.30.0 ; F2 : fermeture gomod de Hermeto, Chains 0.29.9, 01/12
DONNEES=$P/chains-v0300/regles/donnees.json
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f; MIROIR=$C/tache/forgejo/sample-app.git
CPOL_COMMIT=ebd3fbd270297c15f590f4023360465ffb41d4fe
PRINCIPALE=claude/focused-fermi-ul5y20; LISTE=f09d666e844b98f6   # liste en service, lue dans le cluster le 25/12 (tekton-cluster-reel.txt)
REG=sc-stockage.poc.test:5000
CLOSURE=$REG/builds/fermetures/essai@sha256:7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372
T1=fc02f34e5c76131c124e5a9e9eeca6a3cbe400c4ec4bc26b2ec1a541f874dcd7; T2=0765bf9886388b8e7929238f53e80486ea7bc38b574de8846f639723c47e2db0
W=$(mktemp -d "$C/remplacant-go/consommateurs.XXXXXX")
menage() { chmod -R u+w -- "$W" 2> /dev/null || true; rm -r -f --one-file-system -- "$W"; }
trap menage EXIT
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
empreinte() { (cd "$1" && find . -type f -printf '%P\n' | sort | while read -r f; do echo "$(sha256sum < "$f" | cut -c1-64) $(stat -c %a "$f") $f"; done) | sha256sum | cut -c1-16; }

etape_image() {
  local src n b f z m c
  echo "== entrées"
  attendu "Go de la racine" "$("$RACINE/usr/local/go/bin/go" env GOVERSION GOTOOLCHAIN 2> /dev/null | head -1)" go1.26.10
  attendu "go de la racine = celui du module golang.org/toolchain contrôlé" "$(sha256sum < "$RACINE/usr/local/go/bin/go" | cut -c1-64)" \
    "$(sha256sum < "$P/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/bin/go" | cut -c1-64)"
  attendu "python et git de la racine = ceux du magasin Nix (nix-store --verify-path)" "$(for m in vm6nxpp97fxgczw00bwkxdqdm2an3n95-python3-3.13.12 2bjyma6xy55jnvh5jnvnli6g0vha01sv-git-minimal-2.51.2; do
    nix-store --verify-path "/nix/store/$m" 2> /dev/null && diff -r --no-dereference "/nix/store/$m" "$RACINE/nix/store/$m" > /dev/null && echo égal || echo différent; done | paste -sd' ')" "égal égal"
  attendu "fichiers de la fermeture de closure = ceux de closure.json" "$(jq -r '.files[] | "\(.sha256) \(.path)"' "$F_CLOSURE/closure.json" | while read -r s f; do [ "$(sha256sum < "$F_CLOSURE/deps/$f" | cut -c1-64)" = "$s" ] && echo ok || echo ko; done | sort | uniq -c | xargs) sur $(find "$F_CLOSURE/deps" -type f | wc -l)" "4 ok sur 4"
  attendu "digest recalculé par la commande de publier-fermeture v3 = fermeture publiée le 25/12" "$(cd "$F_CLOSURE" && find . -type f | sed 's#^\./##' | sort | sed 's#$#:application/vnd.supply-chain.deps-closure.file.v1#' \
    | xargs oras push --no-tty --oci-layout --format go-template='{{.digest}}' --artifact-type application/vnd.supply-chain.deps-closure.v1 --annotation org.opencontainers.image.created=1970-01-01T00:00:00Z "$W/disposition:fermeture")" sha256:7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372
  attendu "busybox de la racine = celui du magasin Nix" "$(nix-store --verify-path /nix/store/md5ikacq7vzcr3xxx58i2miy4iz0dipj-busybox-static-x86_64-unknown-linux-musl-1.36.1 && cmp -s /nix/store/md5ikacq7vzcr3xxx58i2miy4iz0dipj-busybox-static-x86_64-unknown-linux-musl-1.36.1/bin/busybox "$RACINE/bin/busybox" && echo égal || echo différent)" égal
  attendu "fermeture de Hermeto = celle de s4b-comparaison.log, hors .build-config.json" \
    "$(cd "$F_HERMETO" && find deps -type f | sort | while read -r f; do echo "$(sha256sum < "$f" | cut -c1-16) $(stat -c %s "$f") $f"; done | sha256sum | cut -c1-16)" \
    "$(sed -n 's/^     \([0-9a-f]\{16\} [0-9]* deps\/.*\)$/\1/p' "$B/06-deb-sbuild/resultats/s4b-comparaison.log" | sort -k3 | sha256sum | cut -c1-16)"
  src=$W/src; mkdir "$src"; git -C "$D" archive HEAD:poc/sample-app | tar -x -C "$src"
  attendu "sources : arbre git du commit ${COMMIT:0:8} (miroir de la forge)" "$(git -C "$D" rev-parse HEAD:poc/sample-app)" "$(git --git-dir="$MIROIR" rev-parse "$COMMIT^{tree}")"
  echo "== fermetures altérées"
  for n in octet valide npm; do cp -r "$F_CLOSURE" "$W/f-$n"; done
  z=deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/v5.2.3.zip
  /usr/bin/python3 -I - "$W/f-octet/$z" "$W/f-valide/$z" "$W/f-npm/deps/npm/marked-16.4.1.tgz" <<'P'
import io, sys, zipfile
def bit(p):
    b = bytearray(open(p, "rb").read()); b[len(b) // 2] ^= 1; open(p, "wb").write(bytes(b))
bit(sys.argv[1]); bit(sys.argv[3])
s, d, change = zipfile.ZipFile(io.BytesIO(open(sys.argv[2], "rb").read())), io.BytesIO(), None
with zipfile.ZipFile(d, "w", zipfile.ZIP_DEFLATED) as w:
    for i in s.infolist():
        x = s.read(i)
        if change is None and i.filename.endswith(".go"): change, x = i.filename, x + b"\n"
        w.writestr(i, x)
open(sys.argv[2], "wb").write(d.getvalue()); print("     zip valide changé :", change)
P
  for b in deb rpm; do
    [ $b = deb ] && f=$B/06-deb-sbuild/deb/preparer-deb.signee.yaml || f=$B/05-rpm-mock/construction/preparer-rpm.signee.yaml
    /usr/bin/python3 -I - "$f" "$W/assemblage-$b" <<'P'
import sys, yaml
s, = [p["script"] for p in yaml.safe_load(open(sys.argv[1], encoding="utf-8"))["spec"]["steps"] if p["name"] == "assemblage"]
s = s.replace("$(workspaces.sortie.path)", "/workspace/sortie")
assert not any(x in s for x in ("$(params.", "$(results.", "$(workspaces."))
open(sys.argv[2], "w", encoding="utf-8").write(s)
P
    chmod 555 "$W/assemblage-$b"
    echo "== assemblage signé de preparer-$b"
    for n in hermeto closure octet valide npm; do
      case $n in hermeto) f=$F_HERMETO ;; closure) f=$F_CLOSURE ;; *) f=$W/f-$n ;; esac
      m=$W/$b-$n; mkdir -p "$m/entrees/packaging" "$m-tmp"; chmod 1777 "$m-tmp"
      cp -r "$src" "$m/entrees/src"; cp -r "$f" "$m/entrees/sources"
      if [ $b = deb ]; then cp -r "$D/poc/packaging/debian" "$D/poc/packaging/verrou-deb.txt" "$m/entrees/packaging/"
      else mkdir "$m/entrees/fermeture"; cp "$D/poc/packaging/sample-app.spec" "$D/poc/packaging/verrou-rpm.json" "$m/entrees/packaging/"; fi
      c=0
      podman run --rm --network=none --cpus=1 --memory=512m --memory-swap=512m --cap-drop=ALL --security-opt=no-new-privileges --userns=keep-id:uid=65532,gid=65532 --user=65532 \
        --env-file <(jq -r '.Env[]' "$C/tache/racine-config.json") -v "$m:/workspace/sortie" -v "$m-tmp:/tmp" -v "$W/assemblage-$b:/assemblage:ro" \
        --rootfs "$RACINE:O" /assemblage > "$m.txt" 2>&1 || c=$?
      sed "s/^/     $n | /" "$m.txt" | cut -c1-230 | tail -6
      case $n in
        hermeto|closure) attendu "$b, $n : code" "$c" 0 ;;
        *) attendu "$b, témoin $n : l'assemblage" "$([ "$c" = 0 ] && echo réussit || echo échoue)" échoue ;;
      esac
    done
    attendu "$b : Go employé" "$(grep -ho 'go version go[0-9.]*' "$W/$b-closure.txt" "$W/$b-hermeto.txt" | sort -u)" "go version go1.26.10"
    attendu "$b : entrées de closure = entrées de Hermeto (octets, modes)" "$(empreinte "$W/$b-closure/entrees")" "$(empreinte "$W/$b-hermeto/entrees")"
    attendu "$b : diff -r, et nombre de fichiers" "$(diff -r "$W/$b-closure/entrees" "$W/$b-hermeto/entrees" | wc -l) $(find "$W/$b-closure/entrees" -type f | wc -l)" "0 $([ $b = deb ] && echo 47 || echo 43)"
  done
}

juge() { # construction(jsonl) verifs(json) liste(yml) : codes et messages porte.* (une ligne par refus)
  jq -sc '{attestations: [.[] | {statement: .}]}' "$1" > "$W/entree.json"; jq -c '{verifs: .}' "$2" > "$W/verifs.json"
  (cd "$W/r" && ec opa eval -f json -d policy -d porte.rego -d "$3" -d "$DONNEES" -d "$W/verifs.json" -d reel.rego -i "$W/entree.json" \
    'd := data.porte.deny with ec.sigstore.verify_attestation as data.reel.verif') > "$W/deny.json"
  jq -r '[.result[0].bindings.d[] | select(.code | IN("porte.fermeture_plateforme", "porte.construction_kata", "porte.preparation_appariee"))] | sort_by(.msg)[] | "\(.code) \(.msg)"' "$W/deny.json"
}
remplace() { # énoncé réf@sha256:digest : fermeture applicative remplacée dans les résultats de la préparation
  jq -c --arg u "oci://${2%@*}" --arg d "${2#*@}" '.predicate.buildDefinition.resolvedDependencies |= map(if .name == "pipelineTask" then .content |= (@base64d | fromjson
    | if .status.results then .status.results |= map(if .name == "FERMETURE_SOURCES_ARTIFACT_INPUTS" then .value = {uri: $u, digest: $d} else . end) else . end | tojson | @base64) else . end)' "$1"
}
etape_porte() {
  local q s d x h
  echo "== pièces"
  mkdir "$W/r" "$W/cpol"; git -C "$W/cpol" init -q; git -C "$W/cpol" fetch -q --depth 1 https://github.com/conforma/policy.git "$CPOL_COMMIT"
  attendu "bibliothèque conforma/policy, commit de la porte" "$(git -C "$W/cpol" rev-parse FETCH_HEAD)" "$CPOL_COMMIT"
  git -C "$W/cpol" archive FETCH_HEAD policy/lib policy/release/lib | tar -x -C "$W/r"; find "$W/r/policy" -name '*_test.rego' -delete
  git -C "$D" show "$PRINCIPALE:poc/bricks/08-trust-plane/politique/porte/porte.rego" > "$W/r/porte.rego"
  git -C "$D" show "$PRINCIPALE:poc/bricks/08-trust-plane/politique/porte/taches.yml" > "$W/service.yml"
  attendu "liste revue = celle lue en service le 25/12" "$(sha256sum < "$W/service.yml" | cut -c1-16)" "$LISTE"
  printf '%s\n' 'package reel' '' 'import rego.v1' '' 'verif(ref, _) := data.verifs[ref]' > "$W/r/reel.rego"
  echo "     $(ec version 2> /dev/null | head -1) ; $(find "$W/r/policy" -name '*.rego' | wc -l) modules"
  q="$REG/tekton/tasks"
  /usr/bin/python3 -I - "$W" "$q" "$T1" "$T2" <<'P'
import sys, yaml
w, q, t1, t2 = sys.argv[1:]
s = open(f"{w}/service.yml", encoding="utf-8").read()
def liste(nom, ajouts):
    y = yaml.safe_load(s)
    for t, d in ajouts: y["trusted_tasks"][f"oci://{q}/{t}"].append({"ref": f"sha256:{d}"})
    yaml.safe_dump(y, open(f"{w}/{nom}.yml", "w", encoding="utf-8"))
a = ("prefetch-deb", "4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5")   # isole la fermeture applicative (cadrage)
liste("base", [a]); liste("deux", [a, ("prefetch-gomod", t1), ("publier-fermeture", t2)])
liste("un", [a, ("prefetch-gomod", t1)]); liste("autre", [a, ("publier-fermeture", t2)])
P
  s=$REG/builds/fermetures/sample-app-sources@sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21
  d=$REG/builds/fermetures/sample-app-deb@sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7
  attendu "énoncés de closure : sujet, tâches (TaskRun puis PipelineRun)" "$(jq -r '"\(.subject[0].name)@sha256:\(.subject[0].digest.sha256) \([.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask")] | length)"' "$REEL" | sort | paste -sd' ')" "$CLOSURE 0 $CLOSURE 2"
  h=$(jq -r 'select([.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask")] | length == 2) | "\(.subject[0].name)@sha256:\(.subject[0].digest.sha256)"' "$F2" | sort -u)
  attendu "fermeture de Hermeto de la brique 03, provenance de PipelineRun" "$(wc -l <<< "$h") ${h%%@*}" "1 $REG/builds/fermetures/sample-app"
  jq -n --arg s "$s" --arg d "$d" --arg c "$CLOSURE" --arg h "$h" --slurpfile g "$F2" --slurpfile v "$VSRC" --slurpfile f "$FDEB" --slurpfile e "$REEL" \
    '{($s): $v[0].verifs[$s], ($d): {success: true, errors: [], attestations: [$f[] | {statement: .}]}, ($c): {success: true, errors: [], attestations: [$e[] | {statement: .}]},
    ($h): {success: true, errors: [], attestations: [$g[] | {statement: .}]}}' > "$W/v.json"
  jq --arg c "$CLOSURE" '.[$c].attestations |= map(select([.statement.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask")] | length == 0))' "$W/v.json" > "$W/v-taskrun.json"
  jq -c . "$DEB4" > "$W/deb.jsonl"; remplace "$W/deb.jsonl" "$CLOSURE" > "$W/deb-closure.jsonl"
  attendu "construction modifiée : lignes de résultat changées" "$(diff <(res "$W/deb.jsonl") <(res "$W/deb-closure.jsonl") | grep -c '^>')" 1
  echo "== liste en service telle quelle, deb réel (constat, sans prédiction)"
  juge "$W/deb.jsonl" "$W/v.json" "$W/service.yml" | cut -c1-260 | sed 's/^/     /'
  echo "== CO-3 à CO-7 (liste en service, plus prefetch-deb@4dac0609)"
  remplace "$W/deb.jsonl" "$h" > "$W/deb-h.jsonl"
  verdict "CO-3 fermeture de Hermeto (brique 03, Chains 0.29.9)" "$(juge "$W/deb-h.jsonl" "$W/v.json" "$W/base.yml")" 0
  jq --arg s "$s" '.[$s].attestations[].statement.predicate.buildDefinition.resolvedDependencies[] |= (if (.name // "") | startswith("pipelineTask/") then .name = "pipelineTask" else . end)' "$W/v.json" > "$W/v-nom.json"
  verdict "CO-3 deb réel tel quel, énoncé du banc v0.30.0 ramené au nom de 0.29.9" "$(juge "$W/deb.jsonl" "$W/v-nom.json" "$W/base.yml")" 0
  verdict "témoin ajouté : même énoncé, nom de v0.30.0 laissé" "$(juge "$W/deb.jsonl" "$W/v.json" "$W/base.yml")" 1
  verdict "CO-4 fermeture de closure, liste sans closure" "$(juge "$W/deb-closure.jsonl" "$W/v.json" "$W/base.yml")" 1
  verdict "CO-5 fermeture de closure, deux digests listés" "$(juge "$W/deb-closure.jsonl" "$W/v.json" "$W/deux.yml")" 0
  verdict "CO-6 prefetch-gomod seul listé" "$(juge "$W/deb-closure.jsonl" "$W/v.json" "$W/un.yml")" 1
  verdict "CO-6 publier-fermeture seul listé" "$(juge "$W/deb-closure.jsonl" "$W/v.json" "$W/autre.yml")" 1
  verdict "CO-7 attestation de TaskRun seule, deux digests listés" "$(juge "$W/deb-closure.jsonl" "$W/v-taskrun.json" "$W/deux.yml")" 1
  echo "== CO-8 rpm"
  jq -c . "$RPM" | sed -n 1p > "$W/rpm.jsonl"; x=$REG/builds/fermetures/inventee@sha256:$(printf '0%.0s' {1..64}); remplace "$W/rpm.jsonl" "$x" > "$W/rpm-invente.jsonl"
  attendu "rpm : fermeture inventée en place" "$(res "$W/rpm-invente.jsonl" | grep -c 'inventee')" 1
  verdict "CO-8 rpm, fermeture inventée" "$(juge "$W/rpm-invente.jsonl" "$W/v.json" "$W/service.yml")" 0
  attendu "taches.yml du dépôt inchangé" "$(git -C "$D" status --porcelain -- poc/bricks | wc -l)" 0
}
res() { jq -r '.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask") | .content | @base64d | fromjson | .metadata.name as $n | .status.results[]? | "\($n) \(.name) \(.value | tostring)"' "$1"; }
verdict() { # titre refus nombre : tout refus doit viser la seule fermeture applicative
  [ -z "$2" ] || cut -c1-300 <<< "$2" | sed 's/^/     /'
  attendu "$1 : refus, dont sur FERMETURE_SOURCES_ARTIFACT_INPUTS" "$(grep -c . <<< "$2") $(grep -c '^porte.fermeture_plateforme .*FERMETURE_SOURCES_ARTIFACT_INPUTS' <<< "$2")" "$3 $3"
}

[ $# -gt 0 ] || { sed -n '2,6p' "$0"; exit 64; }
for e in "$@"; do case $e in image|porte) ;; *) echo "étape inconnue : $e" >&2; exit 64 ;; esac; done
for e in "$@"; do
  echo "## $e, début $(date -u +%FT%TZ), $(git -C "$D" rev-parse --short=8 HEAD)"
  "etape_$e"
  echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"
done
[ "$KO" = 0 ]
