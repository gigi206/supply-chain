#!/usr/bin/env bash
# Banc du mandataire de registres (HERMETO_*__PROXY_URL ; décisions du propriétaire « Les honorer », « Oui, le mandataire »,
# « Oui, phase 2 », « Vrai Nexus (Recommandé) », 04/12/2026 ; cadrage-mandataire.md et cadrage-mandataire-2.md). Conduit par
# konflux-build-cli avec la configuration de plateforme en fichier INI (PLATFORM_CONFIG_FILE, section artifact-registry, les
# sept URL). Le mandataire est le vrai Nexus 3.94.0, rejoué par ses CAPTURES (nexus_capture.sh, hors git, manifeste
# banc/nexus-captures.sha256 vérifié d'abord) : ce banc ne demande ni Nexus ni conteneur. Projets : gomod (yq), npm
# (setup-node), pnpm (ni), yarn 4 (traefik webui, complément posé), bundler (propshaft), pip (sigstore install, crates de ses
# sdists comprises) et cargo (fd).
#   base   : sans mandataire (paramètre false), réseau ;
#   mesure : avec mandataire, sous unshare -rn, captures servies par le mandataire de banc (aucun autre hôte joignable) ; pip
#            seul tourne réseau ouvert, parce que pip-sigstore a une crate git (github.com, jamais par le mandataire, comme chez
#            Hermeto) : le client HTTP de closure y passe par HTTPS_PROXY vers un port mort (Go ne l'applique pas au bouclage),
#            git non (closure lui donne un environnement fixe) ; un témoin montre que pip échoue alors sans mandataire ;
#   X1/Z1/Z2 base = mesure hors marque (pip : seule l'url des fichiers pip diffère dans closure.json) ; X2 requêtes servies ;
#   X6 aucune URL du mandataire dans ce que lit la construction ;
#   X4 les sept URL sans celle de gomod : yq inchangé ; les sept URL, generic : inchangé ; X8 plateforme sans autorisation,
#   paramètre false : aucune variable ;
#   X5/Z5 témoins (façade seule) : archive altérée, redirection hors préfixe, identifiant, URL à identifiants, http, liste
#   gomod, URL du mandataire dans les sources, pas de repli (404, réseau ouvert), lien d'index pip hors du préfixe des
#   fichiers, dl de cargo sur une autre origine ; X7 mobster sur les SBOM marqués (CycloneDX et SPDX).
#   Les marques face à Hermeto (X3/Z3) sont mesurées par nexus_capture.sh, sur le vrai Nexus.
# Usage : bash konflux_mandataire.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
. "$BANC/mandataire_commun.sh"
if ! (cd "$CAP" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then
  echo "ARRÊT : captures du vrai Nexus absentes ou changées ($CAP ; refaire nexus_capture.sh)"; exit 1
fi
echo "captures vérifiées : $(wc -l < "$BANC/nexus-captures.sha256") fichiers"
# cargo par le vrai cargo (cadrage-cargo-binaire.md) : cargo lit l'index du mandataire, absent des captures validées ; la capture
# anonyme avec index (nexus_capture_cargo.sh, manifeste à part) sert le projet cargo et ses témoins
CAPC=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-cargo-anonyme
if ! (cd "$CAPC" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures-cargo-anonyme.sha256" > /dev/null 2>&1); then
  echo "ARRÊT : captures cargo anonymes absentes ou changées ($CAPC ; refaire nexus_capture_cargo.sh)"; exit 1
fi
echo "captures cargo vérifiées : $(wc -l < "$BANC/nexus-captures-cargo-anonyme.sha256") fichiers"
# bundler par le vrai gem (cadrage-bundler-binaire.md) : captures avec index rubygems (nexus_gem.sh, manifeste à part)
if ! (cd "$CAPG" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures-gem.sha256" > /dev/null 2>&1); then
  echo "ARRÊT : captures gem absentes ou changées ($CAPG ; refaire nexus_gem.sh)"; exit 1
fi
echo "captures gem vérifiées : $(wc -l < "$BANC/nexus-captures-gem.sha256") fichiers"
# sous unshare -rn : $1 journal, $2 options du mandataire (copie des captures), $3 commande
isole() {
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT ${CAPX:-$CAP} $1 $W/tls/srv.pem $W/tls/srv.key copie $2 > /dev/null 2>&1 &
    sleep 1; $3; r=\$?; kill %1; exit \$r"
}

for n in $PROJETS; do
  e=$(entree_de "$n")
  for cas in base mesure; do mkdir -p "$W/$n-$cas"; source_de "$n" "$W/$n-$cas/source"; done
  kbc "$W/$n-base" "$e" cyclonedx "" false; rb=$?
  if [ "$n" = pip ]; then
    mandataire "$CAP" copie "$W/$n-mesure.journal"
    kbc "$W/$n-mesure" "$e" cyclonedx "$W/plateforme.ini" true ac "HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9"; rm_=$?; arreter
  else
    CAPX=$(case $n in cargo) echo "$CAPC" ;; bundler) echo "$CAPG" ;; *) echo "$CAP" ;; esac) isole "$W/$n-mesure.journal" "" "kbc $W/$n-mesure '$e' cyclonedx $W/plateforme.ini true ac"; rm_=$?
  fi
  echo "$n : base code $rb ; mesure ($([ "$n" = pip ] && echo "HTTPS_PROXY mort" || echo "unshare -rn")) code $rm_ ; $(proxy_ligne "$W/$n-mesure/kbc.log")"
  echo "  X2 requêtes du mandataire (mesure) : $(awk '{print $1}' "$W/$n-mesure.journal" | sort | uniq -c | tr '\n' ' ' | tr -s ' ')"
  echo -n "  X1 "; python3 -I "$BANC/mandataire_compare.py" sorties "$W/$n-base/cachi2" "$W/$n-mesure/cachi2"
  echo "  X6 URL du mandataire dans ce que lit la construction : $(grep -rlF "127.0.0.1:$PORT" "$W/$n-mesure/cachi2/prefetch.env" \
    "$W/$n-mesure/cachi2/prefetch-env.json" "$W/$n-mesure/cachi2/output/.build-config.json" "$W/$n-mesure/cachi2/output/deps" \
    2>/dev/null | wc -l) fichier(s) ; dans bom.json hors marque : $(python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
for c in d.get("components", []):
    c.pop("externalReferences", None)
print(json.dumps(d).count("127.0.0.1:" + sys.argv[2]))' "$W/$n-mesure/cachi2/output/bom.json" "$PORT")"
done
# témoin de l'isolement de pip : sans mandataire, avec le même HTTPS_PROXY mort, pip doit échouer (sinon il joignait PyPI autrement)
d=$W/pip-sans-mandataire; mkdir -p "$d"; source_de pip "$d/source"
kbc "$d" "$(entree_de pip)" cyclonedx "" false "" "HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9"; r=$?
echo "témoin pip sans mandataire, HTTPS_PROXY mort : code $r ; $(grep -oE 'Error: [^"]*' "$d/kbc.log" | head -1 | cut -c1-140)"
d=$W/pnpm-spdx; mkdir -p "$d"; source_de pnpm "$d/source"
isole "$W/pnpm-spdx.journal" "" "kbc $d '$(entree_de pnpm)' spdx $W/plateforme.ini true ac"
echo "pnpm SPDX : code $? ; paquets avec sourceInfo : $(python3 -I -c 'import json,sys; print(sum(1 for p in json.load(open(sys.argv[1]))["packages"] if "sourceInfo" in p))' "$d/cachi2/output/bom.json")"

# X4 : les sept URL sauf gomod, yq ; X8 : plateforme sans autorisation, puis paramètre false (réseau direct)
for cas in sans-go:plateforme-sans-go.ini:true interdite:plateforme-interdite.ini:true parametre-false:plateforme.ini:false; do
  IFS=: read -r nom ini param <<< "$cas"; d=$W/gomod-$nom; mkdir -p "$d"; source_de gomod "$d/source"
  kbc "$d" '{"type": "gomod"}' cyclonedx "$W/$ini" "$param"; r=$?
  echo -n "X4/X8 gomod $nom : code $r ; variables passées : $(grep -c 'registry proxy for' "$d/kbc.log") ; "
  grep -o 'Not using package registry proxy because [a-z-]*' "$d/kbc.log" | head -1 | tr '\n' ' '
  python3 -I "$BANC/mandataire_compare.py" sorties "$W/gomod-base/cachi2" "$d/cachi2"
done
# X4 bis : generic, les sept URL posées
G=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/generic/scenarios/generic_e2e/in
for cas in base:"":false mandataire:$W/plateforme.ini:true; do
  IFS=: read -r nom ini param <<< "$cas"; d=$W/generic-$nom; mkdir -p "$d"; cp -r "$G" "$d/source"; kbc "$d" '{"type": "generic"}' cyclonedx "$ini" "$param"
  echo "X4 generic $nom : code $? ; variables passées : $(grep -c 'registry proxy for' "$d/kbc.log")"
done
echo -n "X4 generic : "; python3 -I "$BANC/mandataire_compare.py" sorties "$W/generic-base/cachi2" "$W/generic-mandataire/cachi2"

# X5 et Z5 : témoins par la façade seule, sous unshare -rn sauf les refus de réglage
temoin() {  # $1 nom, $2 options du mandataire, $3 variables, $4 entrée, $5 source
  local d=$W/temoin-$1; mkdir -p "$d/maison"; cp -r "$5" "$d/source"
  isole "$d.journal" "$2" "env -i HOME=$d/maison PATH=$CARGO_FERMETURE:$PNPM_FERMETURE:/usr/bin:/bin SSL_CERT_FILE=$W/tls/ac.pem $3 $W/bin/hermeto fetch-deps '$4' --source $d/source --output $d/output > $d.log 2>&1"
  local r=$?
  local raison; raison=$(grep -m1 -oE '(ERROR|Error:) .*' "$d.log" | cut -c1-150)
  if [ $r != 0 ] && [ ! -e "$d/output/bom.json" ]; then echo "X5 OK $1 : code $r ; $raison"; else echo "X5 KO $1 : code $r ; bom.json : $([ -e "$d/output/bom.json" ] && echo oui || echo non) ; $raison"; fi
}
PN=$W/pnpm-base/source
# bundler par le vrai gem (cadrage-bundler-binaire.md) : archive altérée refusée par le contrôle de closure après gem ; redirection
# relative : gem plante (G4-R1), refus qui n'est pas une porte ; redirection absolue : gem suit, code 0 attendu (recul nommé)
GB=/gems/actionpack-8.1.3.gem; mkdir -p "$W/x5-bundler"; source_de bundler "$W/x5-bundler/s"  # source intacte
CAPX=$CAPG temoin altere "--altere $GB" "HERMETO_BUNDLER__PROXY_URL=$M/rubygems-proxy/" '{"type": "bundler"}' "$W/x5-bundler/s"
CAPX=$CAPG temoin redirige "--redirige $GB" "HERMETO_BUNDLER__PROXY_URL=$M/rubygems-proxy/" '{"type": "bundler"}' "$W/x5-bundler/s"
d=$W/temoin-redirige-absolue; mkdir -p "$d/maison"; cp -r "$W/x5-bundler/s" "$d/source"
CAPX=$CAPG isole "$d.journal" "--redirige-vers https://127.0.0.1:18444 $GB" "python3 -I $BANC/mandataire_banc.py 18444 $CAPG $d.journal2 $W/tls/srv.pem $W/tls/srv.key copie > /dev/null 2>&1 & m2=\$!; sleep 1; env -i HOME=$d/maison PATH=/usr/bin:/bin SSL_CERT_FILE=$W/tls/ac.pem HERMETO_BUNDLER__PROXY_URL=$M/rubygems-proxy/ $W/bin/hermeto fetch-deps '{\"type\": \"bundler\"}' --source $d/source --output $d/output > $d.log 2>&1; x=\$?; kill \$m2; (exit \$x)"  # second mandataire arrêté lui aussi
r=$?
echo "X5 redirige-absolue (recul nommé, code 0 attendu) : code $r ; bom.json $([ -e "$d/output/bom.json" ] && echo oui || echo non) ; 302 servis : $(grep -c '^302' "$d.journal") ; servi par le port 18444 : $(tr '\n' ' ' < "$d.journal2" 2>/dev/null)"
# le client de closure, éprouvé sur le porteur pip (deux sdists purs, cadrage-bundler-binaire.md, PP-1) : refus par ses portes
GP=/packages/mdurl/0.1.2/mdurl-0.1.2.tar.gz; mkdir -p "$W/x5-client"; source_de pip-porteur "$W/x5-client/s"
temoin client-altere "--altere $GP" "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/" '{"type": "pip", "path": "install"}' "$W/x5-client/s"
temoin client-redirige "--redirige $GP" "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/" '{"type": "pip", "path": "install"}' "$W/x5-client/s"
# pnpm, qui télécharge lui-même : altere refusé par pnpm, redirige suivi par pnpm (code 0 prévu : recul accepté)
temoin pnpm-altere "--altere /typescript/-/typescript-6.0.3.tgz" "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin pnpm-redirige "--redirige /typescript/-/typescript-6.0.3.tgz" "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin identifiant "" "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/ HERMETO_PNPM__PROXY_LOGIN=u" '{"type": "pnpm"}' "$PN"
temoin url-identifiants "" "HERMETO_PNPM__PROXY_URL=https://u:p@127.0.0.1:$PORT/repository/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin http "" "HERMETO_PNPM__PROXY_URL=http://127.0.0.1:$PORT/repository/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin liste-gomod "" "HERMETO_GOMOD__PROXY_URL=$M/go-proxy/,direct" '{"type": "gomod"}' "$W/gomod-base/source"
temoin pip-index-hors "--index-hors" "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/ HERMETO_CARGO__PROXY_URL=$M/cargo-proxy/" "$(entree_de pip)" "$W/pip-base/source"
CAPX=$CAPC temoin cargo-dl-hors "--dl-hors" "HERMETO_CARGO__PROXY_URL=$M/cargo-proxy/" '{"type": "cargo"}' "$W/cargo-base/source"
# URL du mandataire écrite dans les sources : le premier « resolved » du registre de package-lock.json pointe sous le préfixe
mkdir -p "$W/npm-source-mandataire"; source_de npm "$W/npm-source-mandataire/s"  # source intacte (inject-files a réécrit celle de la base)
python3 -I - "$W/npm-source-mandataire/s/package-lock.json" "$M/npm-proxy/" <<'PY'
import sys
p, m = sys.argv[1], sys.argv[2]; t = open(p).read(); a = '"resolved": "https://registry.npmjs.org/'
assert a in t; open(p, "w").write(t.replace(a, '"resolved": "' + m, 1))
PY
temoin url-sources "" "HERMETO_NPM__PROXY_URL=$M/npm-proxy/" '{"type": "npm"}' "$W/npm-source-mandataire/s"
# pas de repli : le mandataire répond 404 pour une archive, réseau ouvert (hors unshare) ; refus attendu, aucune requête au registre ;
# bundler (le client de closure), puis pnpm (registre fixé par closure)
sans_repli() {  # $1 nom, $2 source, $3 chemin absent, $4 variable, $5 entrée
  local d=$W/temoin-$1; mkdir -p "$d/maison"; cp -r "$2" "$d/source"; mandataire "${CAPX:-$CAP}" copie "$d.journal" --absent "$3"
  env -i HOME="$d/maison" PATH=$CARGO_FERMETURE:$PNPM_FERMETURE:/usr/bin:/bin SSL_CERT_FILE="$W/tls/ac.pem" "$4" \
    "$W/bin/hermeto" fetch-deps "$5" --source "$d/source" --output "$d/output" > "$d.log" 2>&1; local r=$?; arreter
  local raison; raison=$(grep -m1 -oE '(ERROR|Error:) .*' "$d.log" | cut -c1-150)
  if [ $r != 0 ] && [ ! -e "$d/output/bom.json" ]; then echo "X5 OK $1 (réseau ouvert) : code $r ; 404 servis : $(grep -c '^404' "$d.journal") ; $raison"
  else echo "X5 KO $1 : code $r ; $raison"; fi
}
CAPX=$CAPG sans_repli sans-repli "$W/x5-bundler/s" "$GB" "HERMETO_BUNDLER__PROXY_URL=$M/rubygems-proxy/" '{"type": "bundler"}'
sans_repli client-sans-repli "$W/x5-client/s" "$GP" "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/" '{"type": "pip", "path": "install"}'
sans_repli pnpm-sans-repli "$PN" /typescript/-/typescript-6.0.3.tgz "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/" '{"type": "pnpm"}'
for x in altere redirige client-altere client-redirige pnpm-altere pnpm-redirige; do
  echo "X5 requêtes servies par le témoin $x : $(awk '{print $1}' "$W/temoin-$x.journal" | sort | uniq -c | tr '\n' ' ' | tr -s ' ')"
done

# X7 : mobster sur les SBOM marqués (syft sur la source de pnpm)
"$SYFT" scan "dir:$W/pnpm-mesure/source" -o "cyclonedx-json=$W/syft.cdx.json" -o "spdx-json=$W/syft.spdx.json" -q 2> "$W/syft.log"
for x in cdx:pnpm-mesure spdx:pnpm-spdx; do
  IFS=: read -r f dd <<< "$x"
  "$MOB" -m mobster.main generate --output "$W/mobster-$f.json" oci-image --from-syft "$W/syft.$f.json" --from-hermeto "$W/$dd/cachi2/output/bom.json" \
    --image-pullspec example.org/ni:banc --image-digest "sha256:$(printf '%064d' 0)" --arch amd64 > "$W/mobster-$f.log" 2>&1
  echo "X7 mobster $f : code $? ; $(grep -ciE 'error|warning' "$W/mobster-$f.log") lignes error/warning ; marques gardées : $(python3 -I -c 'import sys; t = open(sys.argv[1]).read(); print(t.count("proxy URL") + t.count("\"sourceInfo\""))' "$W/mobster-$f.json")"
done
