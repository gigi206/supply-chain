#!/usr/bin/env bash
# Phase 3 du chapitre bundler (décision du propriétaire « Nexus recréé (Reco.) », cadrage-bundler-binaire.md, prédictions NX-1
# à NX-3, BG-2b, BG-5 à BG-7, BG-9 écrites avant ce script) : vrai Nexus 3.94.0 (image présente, conteneur et volume neufs),
# configuré par nexus_banc.py (lecture anonyme, rubygems-proxy), derrière le frontal TLS du banc (mandataire_banc.py en relais
# AVEC capture, dans un dossier neuf nexus/captures-gem). gem fetch 3.6.7, une invocation par entrée, env -i, GEM_HOME neuf,
# gemrc vide, dossier courant vide. Réseau ouvert pour le Nexus seul. À la fin : conteneur, volume et mot de passe effacés.
# Usage : bash nexus_gem.sh <dossier de travail neuf> [<nom des captures>]
# Le second argument (ajouté le 18/12 pour rejouer la phase 3 sous rubygems 4.0) nomme un dossier de captures neuf sous nexus/
# et son manifeste banc/nexus-<nom>.sha256 ; sans lui, captures-gem et nexus-captures-gem.sha256 (ceux de 3.6.7, lus par les
# témoins) comme avant. La version de gem est celle du PATH (relevée en tête du journal).
set -u
W=$1
NOMCAP=${2:-captures-gem}
case $NOMCAP in captures-gem*) ;; *) echo "ARRÊT : nom de captures hors de captures-gem*"; exit 1 ;; esac
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
N=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus
CAPG=$N/$NOMCAP; MANI=$BANC/nexus-$NOMCAP.sha256
IMAGE=docker.io/sonatype/nexus3@sha256:2f5fe227cc673b2ac3ec8ac2ebe4c4e3dfa4717ac837396be4469917e5254849
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/ruby
PORT=18443; SRC=https://127.0.0.1:$PORT/repository/rubygems-proxy/
if podman container exists closure-nexus || podman volume exists closure-nexus-data || [ -e "$N/admin.secret" ]; then
  echo "ARRÊT : un Nexus de banc existe déjà (conteneur, volume ou $N/admin.secret)"; exit 1
fi
if [ -e "$CAPG" ]; then echo "ARRÊT : $CAPG existe déjà"; exit 1; fi
mkdir -p "$W"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; gem $(env -i PATH=/usr/bin:/bin HOME="$W" gem --version)"
bash "$BANC/ac_banc.sh" "$W/tls"
podman run -d --name closure-nexus -p 127.0.0.1:18081:8081 -v closure-nexus-data:/nexus-data "$IMAGE" > /dev/null || exit 1
mkdir -p "$N" && chmod 700 "$N"
python3 -I "$BANC/nexus_banc.py" http://127.0.0.1:18081 closure-nexus "$N/admin.secret" > "$W/nexus-banc.log" 2>&1 || {
  echo "ARRÊT : nexus_banc.py ($W/nexus-banc.log)"; podman rm -f closure-nexus > /dev/null; podman volume rm closure-nexus-data > /dev/null
  rm -f "$N/admin.secret"; exit 1; }
echo "Nexus : $(podman container inspect -f '{{.ImageName}}' closure-nexus | cut -c1-90) ; $(tail -1 "$W/nexus-banc.log")"

frontal() {  # $1 journal
  python3 -I "$BANC/mandataire_banc.py" "$PORT" "$CAPG" "$1" "$W/tls/srv.pem" "$W/tls/srv.key" relais --nexus http://127.0.0.1:18081 \
    --capture > /dev/null 2>&1 &
  echo $! > "$W/frontal.pid"; sleep 1
}
arreter() { kill "$(cat "$W/frontal.pid")" 2>/dev/null; wait "$(cat "$W/frontal.pid")" 2>/dev/null; }
# entrees <Gemfile.lock> <tout|plateforme|noms:a,b> : « nom version plateforme version-du-verrou sha256-de-CHECKSUMS|- » par entrée GEM
entrees() {
  python3 -I - "$1" "$2" <<'PY'
import re, sys
sec, specs, cks, out = None, False, {}, []
for l in open(sys.argv[1]).read().splitlines():
    if l and not l.startswith(" "):
        sec, specs = l, False
        continue
    if sec == "CHECKSUMS":
        m = re.match(r"^  (\S+) \(([^)]+)\)(?: (.+))?$", l)
        if m and m.group(3):
            for x in m.group(3).split(","):
                a, _, v = x.partition("=")
                if a == "sha256":
                    cks[(m.group(1), m.group(2))] = v
    elif sec == "GEM":
        if l.strip() == "specs:":
            specs = True
        elif specs and (m := re.match(r"^    (\S+) \(([^)]+)\)$", l)):
            out.append((m.group(1), m.group(2)))
f = sys.argv[2]
for n, v in out:
    ver, _, p = v.partition("-")
    if (f == "plateforme" and not p) or (f.startswith("noms:") and n not in f[5:].split(",")):
        continue
    print(n, ver, p or "ruby", v, cks.get((n, v), "-"))
PY
}
duree() { awk -v a="$1" -v b="$2" 'BEGIN {printf "%.2f", b - a}'; }
# gf <dossier> <GEM_SPEC_CACHE> <nom> <version> <plateforme> [strace] : une invocation ; écrit « code durée » dans <dossier>/r
gf() {
  local d=$1; mkdir -p "$d/vide" "$P/maison" "$P/gemhome" "$P/xdg"
  local pre=(); [ "${6:-}" = strace ] && pre=(strace -f -qq -e trace=execve,openat,connect -o "$d/strace")
  local t0 t1 r; t0=$(date +%s.%N)
  (cd "$d/vide" && timeout 900 ${pre[@]+"${pre[@]}"} env -i "HOME=$P/maison" "GEM_HOME=$P/gemhome" "GEM_PATH=$P/gemhome" "GEM_SPEC_CACHE=$2" \
    "XDG_CONFIG_HOME=$P/xdg/config" "XDG_CACHE_HOME=$P/xdg/cache" "XDG_DATA_HOME=$P/xdg/data" PATH=/usr/bin:/bin LANG=C.UTF-8 \
    "SSL_CERT_FILE=$W/tls/ac.pem" gem fetch "$3" -v "$4" --platform "$5" --clear-sources --source "$SRC" --config-file "$P/gemrc" \
    < /dev/null > "$d/log" 2>&1); r=$?
  t1=$(date +%s.%N); echo "$r $(duree "$t0" "$t1")" > "$d/r"
}
# passage <nom> <cas> <filtre> <partage|neuf> <limite> [strace]
passage() {
  P=$W/$1; mkdir -p "$P"; : > "$P/gemrc"; : > "$P/resultats"
  entrees "$F/$2/src/Gemfile.lock" "$3" | head -n "$5" > "$P/entrees"
  frontal "$P/journal"
  local i=0 n v p nv ck d sc f sha o osha
  while read -r n v p nv ck; do
    i=$((i + 1)); d=$P/e$i
    if [ "$4" = partage ]; then sc=$P/speccache; else sc=$d/speccache; fi
    gf "$d" "$sc" "$n" "$v" "$p" "${6:-}"
    f=$(ls "$d/vide" | head -1); sha=-; [ -n "$f" ] && sha=$(sha256sum "$d/vide/$f" | cut -c1-64)
    o=$F/$2/nous/deps/gem/$n-$nv.gem; osha=-; [ -f "$o" ] && osha=$(sha256sum "$o" | cut -c1-64)
    echo "$n $nv code-durée $(cat "$d/r") fichier ${f:--} $([ "$f" = "$n-$nv.gem" ] && echo nom-oracle || echo nom-autre)" \
      "$([ "$ck" = - ] && echo ck-absent || { [ "$sha" = "$ck" ] && echo ck-égal || echo ck-différent; })" \
      "$([ "$osha" = - ] && echo oracle-absent || { [ "$sha" = "$osha" ] && echo oracle-égal || echo oracle-différent; })" >> "$P/resultats"
  done < "$P/entrees"
  arreter
  echo "== $1 ($2, $3, GEM_SPEC_CACHE $4) : $i invocations ; codes $(awk '{print $4}' "$P/resultats" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "   $(awk '{print $8}' "$P/resultats" | sort | uniq -c | tr -s ' ' | tr '\n' ';') $(awk '{print $9}' "$P/resultats" | sort | uniq -c | tr -s ' ' | tr '\n' ';') $(awk '{print $10}' "$P/resultats" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "   durées : $(awk '{print $5}' "$P/resultats" | sort -n | awk '{a[NR] = $1; s += $1} END {if (NR) printf "min %.2f s, médiane %.2f s, max %.2f s, total %.1f s", a[1], a[int((NR + 1) / 2)], a[NR], s}')"
  echo "   demandes au frontal : $(awk '{c = ($2 ~ /specs\.4\.8\.gz$/) ? "index" : (($2 ~ /\/quick\//) ? "quick" : (($2 ~ /\/gems\//) ? "gems" : "autre")); print c "/" $1}' "$P/journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "   index par invocation : $(awk '$2 ~ /specs\.4\.8\.gz$/' "$P/journal" | wc -l) demandes d'index pour $i invocations"
  grep -v -e ' nom-oracle ck-égal oracle-égal$' -e ' nom-oracle ck-absent oracle-égal$' "$P/resultats" | head -20 | sed 's/^/   écart : /'
  awk '$4 != 0 {print $1}' "$P/resultats" | head -3 | while read -r x; do
    e=$(grep -n "^$x " "$P/resultats" | head -1 | cut -d: -f1); echo "   sortie de $x : $(tail -c 300 "$P/e$e/log" | tr '\n' ' ' | sed "s|$W|<W>|g")"
  done
}

echo "-- NX-1, BG-5, BG-6, BG-9, NX-3 (partagé) : propshaft puis arturo, GEM_SPEC_CACHE partagé"
passage propshaft propshaft tout partage 1000
passage arturo arturo tout partage 1000
echo "-- BG-7 : entrées de plateforme de kamal et de gemspec"
passage kamal-plateformes kamal plateforme partage 1000
passage gemspec-plateformes gemspec plateforme partage 1000
echo "-- NX-3 (neuf) : 5 gems de propshaft, GEM_SPEC_CACHE neuf à chaque invocation"
passage propshaft-neuf propshaft tout neuf 5
echo "-- BG-2b : bigdecimal, json, prism, racc de propshaft, sous strace (execve, openat, connect)"
passage bg2b propshaft noms:bigdecimal,json,prism,racc neuf 10 strace
for s in "$W"/bg2b/e*/strace; do
  e=$(basename "$(dirname "$s")")
  echo "   $e : execve $(grep -c 'execve(' "$s") ($(grep -o 'execve("[^"]*"' "$s" | sort | uniq -c | tr -s ' ' | tr '\n' ';')) ;" \
    "connect : $(grep 'connect(' "$s" | grep -o -e 'sin_port=htons([0-9]*)' -e 'inet_addr("[^"]*")' -e 'sun_path="[^"]*"' | paste -sd' ' | tr -s ' ' | cut -c1-300) ;" \
    ".rb hors des dossiers de Ruby : $(grep 'openat(' "$s" | grep -v ENOENT | grep -o '"[^"]*\.rb"' | tr -d '"' | grep -v -e '^/usr/lib/ruby/' \
      -e '^/usr/share/rubygems-integration/' -e '^/usr/lib/x86_64-linux-gnu/ruby/' | sort -u | tr '\n' ' ') ;" \
    "écrits : $(grep 'openat(' "$s" | grep -v ENOENT | grep -E 'O_WRONLY|O_RDWR|O_CREAT' | grep -o 'openat([^"]*"[^"]*"' | grep -o '"[^"]*"' | tr -d '"' \
      | grep -v -e '^/dev/' | sed "s|$W/bg2b/$e|<e>|; s|$W/bg2b|<P>|" | sort -u | tr '\n' ' ' | cut -c1-400)"
done
echo "-- NX-2 : tailles des index capturés"
for x in specs.4.8.gz latest_specs.4.8.gz prerelease_specs.4.8.gz; do
  echo "   $x : $(stat -c %s "$CAPG/rubygems-proxy/$x.corps" 2>/dev/null || echo absent) octets ; $(cat "$CAPG/rubygems-proxy/$x.meta" 2>/dev/null)"
done
echo "   captures : $(find "$CAPG" -name '*.corps' | wc -l) fichiers, $(du -sh "$CAPG" | cut -f1)"
(cd "$CAPG" && find . -name '*.corps' -o -name '*.meta' | LC_ALL=C sort | xargs sha256sum) > "$MANI"
echo "   manifeste : $(wc -l < "$MANI") lignes dans banc/$(basename "$MANI")"
podman rm -f closure-nexus > /dev/null; podman volume rm closure-nexus-data > /dev/null; rm -f "$N/admin.secret"
echo "Nexus retiré : conteneur $(podman container exists closure-nexus && echo présent || echo absent), volume $(podman volume exists closure-nexus-data && echo présent || echo absent), mot de passe $([ -e "$N/admin.secret" ] && echo présent || echo absent)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
