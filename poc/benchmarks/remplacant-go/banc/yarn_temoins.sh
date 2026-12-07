#!/usr/bin/env bash
# Témoins par la façade du chapitre « yarn 2+ par le vrai registre » (cadrage-yarn-registre.md, B6, B7, B8 et YP4) : Traefik webui
# (yarn 4.18.0, complément posé), registre de banc en https (registre_tls.py) donné comme mandataire du type yarn
# (HERMETO_YARN__PROXY_URL), autorité par SSL_CERT_FILE (closure et yarn, décision « Magasin système »).
#   B8 : mandataire sans altération : code 0, zips égaux à ceux de Hermeto ;
#   B6 : archive conditionnelle altérée servie à tous : refus par le complément, aucun bom.json ;
#   B7 : archive conditionnelle altérée servie à tout client sauf celui de closure (User-Agent « closure »), l'archive d'origine
#        à ce dernier : seule la
#        comparaison archive-zip peut refuser ;
#   B9 : B8 avec CLOSURE_CACHE garni des 3 archives conditionnelles : le cache n'est pas lu pour yarn 2+ ;
#   YS8 : lien symbolique dans le paquet : code 8, yarn jamais lancé ;
#   YP4 : façade nouvelle, sortie sous un parent piégé (.yarnrc.yml à yarnPath et plugins canaris), vrai registre : aucun canari.
# Usage : bash yarn_temoins.sh <exécutable hermeto de la façade> <dossier de travail neuf>
set -u
HB=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
NPM=$T/nous/deps/npm
P1=18471
L=lightningcss-linux-x64-gnu/-/lightningcss-linux-x64-gnu-1.33.0.tgz
bash "$BANC/ac_banc.sh" "$W/tls"
AC=$W/tls/ac.pem
python3 -I - "$NPM/$L" "$W/altere.tgz" <<'PY'
import io, sys, tarfile
src, dst = sys.argv[1], sys.argv[2]
with tarfile.open(src) as t, tarfile.open(dst, "w:gz") as o:
    fait = None
    for m in t.getmembers():
        b = t.extractfile(m).read() if m.isfile() else None
        if b is not None and fait is None and m.name.endswith("LICENSE"):
            b += b"\n// altere par le banc\n"; m.size = len(b); fait = m.name
        o.addfile(m, io.BytesIO(b) if b is not None else None)
print(f"archive altérée : {fait}")
PY
facade() {  # $1 nom, $2 sortie, $3… variables en plus
  local n=$1 out=$2; shift 2
  mkdir -p "$W/$n.maison"; cp -r "$T/src/webui" "$W/$n.src"; cp "$T/complement.json" "$W/$n.src/closure-supplement.json"
  env -i "HOME=$W/$n.maison" "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 "$@" \
    timeout 900 "$HB" fetch-deps '{"type": "yarn"}' --source "$W/$n.src" --output "$out" > "$W/$n.log" 2>&1
}
mandate() {  # $1 nom, $2… options de registre_tls.py
  local n=$1; shift
  python3 -I "$BANC/registre_tls.py" "$NPM" "$P1" "$W/$n.registre.log" "$W/tls/srv.pem" "$W/tls/srv.key" "$@" &
  local rp=$!; sleep 1
  facade "$n" "$W/$n.out" "HERMETO_YARN__PROXY_URL=https://127.0.0.1:$P1/" "SSL_CERT_FILE=$AC"; local r=$?
  kill $rp; wait $rp 2>/dev/null
  echo "$n : code $r ; bom.json : $([ -e "$W/$n.out/bom.json" ] && echo oui || echo non) ; demandes de yarn $(grep -c ' yarn /' "$W/$n.registre.log"), de closure $(grep -v -c ' yarn /' "$W/$n.registre.log") ; remplacées $(grep -c 'remplacé' "$W/$n.registre.log") ; $(grep -m1 -oE '(ERROR|Error:) .*' "$W/$n.log" | cut -c1-200)"
}
mandate B8
if [ -d "$W/B8.out/deps/yarn/cache" ]; then
  a=$(cd "$W/B8.out/deps/yarn/cache" && sha256sum -- *.zip | LC_ALL=C sort -k2 | sha256sum | cut -c1-16)
  b=$(cd "$T/hermeto/deps/yarn/cache" && sha256sum -- *.zip | LC_ALL=C sort -k2 | sha256sum | cut -c1-16)
  echo "   B8 zips : $(ls "$W/B8.out/deps/yarn/cache" | wc -l), empreinte de la liste $a, Hermeto $b ; $(grep -o 'yarn cache: [^"]*' "$W/B8.log" | head -1)"
fi
# B9 : comme B8, avec un cache en lecture seule (CLOSURE_CACHE) qui contient les 3 archives conditionnelles à leur adresse
# canonique : le cache n'est pas lu pour yarn 2+, le client de closure demande toujours ses 3 archives au mandataire
for a in @rolldown/binding-linux-x64-gnu/-/binding-linux-x64-gnu-1.2.15.tgz @unrs/resolver-binding-linux-x64-gnu/-/resolver-binding-linux-x64-gnu-1.11.1.tgz "$L"; do
  mkdir -p "$(dirname "$W/cache/registry.yarnpkg.com/$a")"; cp "$NPM/$a" "$W/cache/registry.yarnpkg.com/$a"
done
python3 -I "$BANC/registre_tls.py" "$NPM" "$P1" "$W/B9.registre.log" "$W/tls/srv.pem" "$W/tls/srv.key" & rp=$!; sleep 1
facade B9 "$W/B9.out" "HERMETO_YARN__PROXY_URL=https://127.0.0.1:$P1/" "SSL_CERT_FILE=$AC" "CLOSURE_CACHE=$W/cache"; r=$?
kill $rp; wait $rp 2>/dev/null
echo "B9 : code $r ; demandes de yarn $(grep -c ' yarn /' "$W/B9.registre.log"), de closure $(grep -v -c ' yarn /' "$W/B9.registre.log") ; $(grep -o 'yarn 2+: the cache is not read[^"]*' "$W/B9.log" | head -1)"
# YS8 : lien symbolique dans le paquet yarn, par la façade : code 8 avant tout lancement de yarn
cp -r "$T/src/webui" "$W/YS8.src"; cp "$T/complement.json" "$W/YS8.src/closure-supplement.json"; ln -s package.json "$W/YS8.src/lien.json"; mkdir -p "$W/YS8.maison"
env -i "HOME=$W/YS8.maison" "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
  strace -f -qq -e trace=execve -o "$W/YS8.strace" "$HB" fetch-deps '{"type": "yarn"}' --source "$W/YS8.src" --output "$W/YS8.out" > "$W/YS8.log" 2>&1; r=$?
echo "YS8 : code $r ; yarn lancé : $(grep -c 'execve("[^"]*/yarn"' "$W/YS8.strace") ; $(grep -m1 -oE '(ERROR|Error:) .*' "$W/YS8.log" | cut -c1-140)"
mandate B6 --remplace "$L" "$W/altere.tgz"
mandate B7 --remplace-yarn "$L" "$W/altere.tgz"
echo "== YP4 : façade, sortie sous un parent piégé, vrai registre"
P=$W/YP4/parent; C=$W/YP4/canaris; mkdir -p "$P" "$C"
printf "require('fs').writeFileSync('%s/yarnpath', 'x');\n" "$C" > "$P/canari-path.cjs"
printf "require('fs').writeFileSync('%s/plugin', 'x');\nmodule.exports = {name: 'canari', factory: () => ({})};\n" "$C" > "$P/canari-plugin.cjs"
printf 'yarnPath: %s/canari-path.cjs\nplugins:\n  - path: %s/canari-plugin.cjs\n' "$P" "$P" > "$P/.yarnrc.yml"
facade YP4 "$P/sortie"; r=$?
echo "YP4 : code $r ; canaris [$(ls "$C" | tr '\n' ' ')] ; zips $(ls "$P/sortie/deps/yarn/cache" 2>/dev/null | wc -l) ; $(grep -o 'yarn cache: [^"]*' "$W/YP4.log" | head -1)"
echo "== YR13 : closure fetch, closure env, puis construction hors réseau avec closure.env seul"
B=$(readlink -f "$HB"); d=$W/YR13; mkdir -p "$d/maison" "$d/maison2"
env -i "HOME=$d/maison" "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 \
  "$B" fetch "$T/src" "$d/out" '[{"type": "yarn", "path": "webui"}]' --supplement "$T/complement.json" > "$d/fetch.log" 2>&1
echo "YR13 fetch : code $? ; $(grep -E '^[0-9]+ files' "$d/fetch.log")"
"$B" env "$d/out" "$d/travail" > "$d/env.log" 2>&1; echo "YR13 env : code $? ; $(grep -o 'YARN_[A-Z_]*=[^ ]*' "$d/travail/closure.env" | sed "s|$d/out|<sortie>|" | tr '\n' ' ')"
cp -r "$T/src/webui" "$d/src"; rm -rf "$d/src/node_modules" "$d/src/.yarn/cache" "$d/src/.yarn/install-state.gz"
timeout 900 unshare -rn bash -c ". $d/travail/closure.env; export HOME=$d/maison2 COREPACK_HOME=$CP COREPACK_ENABLE_NETWORK=0 PATH=$CP/bin:$NODE:/usr/bin:/bin; cd $d/src && yarn install --immutable > $d/build.log 2>&1"
echo "YR13 construction : code $? ; $(ls "$d/src/node_modules" 2>/dev/null | wc -l) entrées dans node_modules ; $(tail -1 "$d/build.log" | cut -c1-80)"
