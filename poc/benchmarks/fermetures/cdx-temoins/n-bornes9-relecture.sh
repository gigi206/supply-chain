#!/usr/bin/env bash
# Bornes restantes, huitième passe (01/12/2026) : relecture des journaux bruts des essais (copies de travail sous ~/.cache)
# et des sources qui expliquent les écarts, sans réseau ni construction.
#   R1 : NE1 : comptes séparés, lignes de npm sur stderr et lignes du fichier de journal de npm (« npm-journal: ») ;
#   R2 : IR0 : importNpmLock, l. 130 à 165 (dépendances directes du package.json), dépendances du scénario, erreur complète ;
#   R3 : NG1 : lignes préfixées de la panique et journal du proxy ;
#   R4 : gomod : GV0, GV2 et GM2, messages de go ; GM0 et GM1, informations de construction des binaires ;
#   R5 : GL : requêtes et réponses du proxy à terminaison TLS ;
#   R6 : GG : issues des « # get », hôtes, commandes externes, tunnels.
#   R7 : GG : versions du go.mod d'origine des modules cherchés en plus dans la base de sommes (ajouté le 01/12/2026,
#        après relecture-1).
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
N=$W/n-npm-fetch9/sorties; G=$W/n-gomod9/sorties
MOD=cloud.google.com/go/auth/oauth2adapt
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
pref() { sed 's/\x1b\[[0-9;]*m//g' "$1" | grep "^$2> " | sed "s/^$2> //"; }

h "R1 : NE1, comptes par origine des lignes"
P1=cdx-temoin-n-npm-ne1
echo "  lignes préfixées : $(pref "$N/ne1.log" $P1 | wc -l) ; dont « npm-journal: » : $(pref "$N/ne1.log" $P1 | grep -c '^npm-journal: ') ; « npm-journal-fichier: » : $(pref "$N/ne1.log" $P1 | grep -c '^npm-journal-fichier: ')"
for m in 'seems to be corrupted' 'Refreshing cache' 'Trying again' 'no local data for' 'ENOTCACHED' 'EINTEGRITY' 'integrity checksum failed' 'Integrity verification failed'; do
  printf '  « %s » : stderr de npm %s ; fichier de journal de npm %s\n' "$m" "$(pref "$N/ne1.log" $P1 | grep -v '^npm-journal' | grep -c -- "$m")" "$(pref "$N/ne1.log" $P1 | grep '^npm-journal: ' | grep -c -- "$m")"
done
echo "  niveaux du fichier de journal de npm (deuxième champ) : $(pref "$N/ne1.log" $P1 | grep '^npm-journal: ' | awk '{print $3}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"

h "R2 : IR0, importNpmLock et dépendances directes"
num "$S/pkgs/build-support/node/import-npm-lock/default.nix" 130 165
echo "  dépendances du package.json du scénario (copie src-nr) : $(jq -c '.dependencies' "$W/n-npm-fetch9/src-nr/package.json")"
echo "  entrée node_modules/debug du verrou NR : $(jq -c '.packages["node_modules/debug"] | {version, resolved, integrity: (.integrity // "" | .[0:12])}' "$W/n-npm-fetch9/src-nr/package-lock.json")"
echo "  erreur complète de IR0 :"
sed 's/\x1b\[[0-9;]*m//g' "$N/ir0.err" | court | sed 's/^/    | /'

h "R3 : NG1"
pref "$N/ng1.log" cdx-temoin-n-npm-ng1-npm-deps | court | cut -c1-240 | sed 's/^/    | /'
echo "  journal du proxy :"; sed 's/^/    | /' "$N/journal-ng1.log"

h "R4 : gomod, messages de go"
for c in gv3 gv0 gv2 gm2; do
  echo "  $c : journal entier : « hash mismatch » $(grep -c 'hash mismatch' "$G/$c.log") ; « got: » $(grep -o 'got: *sha256-[A-Za-z0-9+/=]*' "$G/$c.log" | sort -u | tr '\n' ' ')"
  echo "  $c : lignes préfixées $(pref "$G/$c.log" cdx-temoin-n-gomod9-$c | wc -l) ; « go: downloading » $(pref "$G/$c.log" cdx-temoin-n-gomod9-$c | grep -c '^go: downloading ') ; dont le module $(pref "$G/$c.log" cdx-temoin-n-gomod9-$c | grep -c "^go: downloading $MOD ")"
  pref "$G/$c.log" cdx-temoin-n-gomod9-$c | grep -vE '^go: downloading |^(Running phase|unpacking|source root|patching|updating|configuring|building|@nix)' | court | head -20 | cut -c1-300 | sed 's/^/    | /'
done
for c in gm0 gm1; do
  s=$(court < "$G/$c.out" | head -1)
  echo "  $c : sortie $s ; lignes préfixées $(pref "$G/$c.log" cdx-temoin-n-gomod9-$c | wc -l) ; « go: downloading » $(pref "$G/$c.log" cdx-temoin-n-gomod9-$c | grep -c '^go: downloading ') ; dont le module $(pref "$G/$c.log" cdx-temoin-n-gomod9-$c | grep -c "^go: downloading $MOD ")"
  o=$(head -1 "$G/$c.out")
  [ -x "$o/bin/traefik" ] && "$GO/bin/go" version -m "$o/bin/traefik" 2>&1 | grep -E "^\s+(path|mod|build)|$MOD" | court | sed 's/^/    | /'
done

h "R5 : GL, proxy à terminaison TLS"
[ -f "$G/mitm-gl-seul.log" ] && grep -E ' (CONNECT|REQ|RÉP|REDIR|FERMÉ) ' "$G/mitm-gl-seul.log" | sed 's/ sha1 [0-9a-f]* sha512 \([0-9a-f]\{16\}\)[0-9a-f]*/ sha512 \1…/' | sed -E 's|(storage.googleapis.com )/[^ ]*|\1<chemin>|' | cut -d' ' -f2- | sed 's/^/    | /'

h "R6 : GG"
if [ -f "$G/gg.log" ]; then
  echo "  « # get » par issue :"; grep -o '^# get .*: [0-9][0-9]* [A-Za-z ]*' "$G/gg.log" | sed -E 's/.*: ([0-9]+ [A-Za-z ]+)$/\1/' | sort | uniq -c | sed 's/^/    | /'
  echo "  « # get » d'issue autre que 200 :"; grep '^# get .*: [0-9]' "$G/gg.log" | grep -v ': 200 OK' | sed -E 's/ \([0-9.]+m?s\)$//' | sed 's/^/    | /'
  echo "  « # get » de sum.golang.org par chemin (tuiles regroupées) :"; grep -o '^# get https://sum.golang.org/[^ :]*' "$G/gg.log" | sed 's|/tile/.*|/tile/…|' | sort | uniq -c | sed 's/^/    | /'
  echo "  issues de la lookup du module : $(grep "^# get https://sum.golang.org/lookup/$MOD@v0.3.1: " "$G/gg.log" | sed -E 's/ \([0-9.]+m?s\)$//' | sed "s|.*: ||" | tr '\n' ' ')"
  echo "  « # get » sans issue écrite : $(grep '^# get ' "$G/gg.log" | grep -vc ': [0-9][0-9]* ')"
  echo "  lignes autres que « # get » et « go: downloading » :"; grep -vE '^# get |^go: downloading ' "$G/gg.log" | court | cut -c1-300 | sed 's/^/    | /'
  echo "  journal du proxy (tunnels) :"; sed 's/^/    | /' "$G/journal-gg.log"
fi

h "R7 : GG, versions du go.mod d'origine des quatre modules cherchés en plus dans la base de sommes (ajouté le 01/12/2026)"
grep -nE 'google.golang.org/api |cloud.google.com/go/auth |enterprise-certificate-proxy |genproto/googleapis/rpc ' /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source/go.mod | sed 's/^/    /'
grep -o '^# get https://sum.golang.org/lookup/[^ :]*' "$G/gg.log" | sort -u | sed 's/^/    | /'
