#!/usr/bin/env bash
# Répétition de telecharger.sh sur un faux go.dev, un faux proxy et un faux sum.golang.org (127.0.0.1), avec les fichiers de
# Go 1.26.11 déjà sur l'hôte. Aucune requête externe. Chaque refus est jugé sur son MOTIF, et rien ne doit rester.
# La base de sommes est une vraie base signée, avec une clé jetable (sommes/main.go, paquet sumdb livré dans Go 1.26.11) : le go de
# mise la vérifie comme sum.golang.org. Une seconde base, au h1 faux, montre le refus de go lui-même.
# Limite : la clé de sum.golang.org, elle, n'est exercée qu'au vrai téléchargement.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1; h=$(cd "$(dirname "$0")" && pwd); test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
C=$HOME/.cache/supply-chain-poc W=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/rep-telecharger
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
V=1.26.11 A=go1.26.11.linux-amd64.tar.gz M=v0.0.1-go1.26.11.linux-amd64 PORT=5079
mkdir -p "$W/s/dl" "$W/j" "$W/sommes"
S=$W/s; Q=$S/proxy/golang.org/toolchain/@v; mkdir -p "$Q"
cat > "$W/serveur.py" <<'EOP'
import http.server, os, sys
class S(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        self.path = self.path.split("?")[0]
        if self.path == "/dl/": self.path = "/dl/index.json"
        open(sys.argv[2], "a").write(self.path + "\n"); super().do_GET()
    def log_message(self, *a): pass
os.chdir(sys.argv[1]); http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[3])), S).serve_forever()
EOP
sain() { # remet le faux serveur dans l'état sain
  cp "$C/10/telechargements/$A" "$S/dl/$A"; cp "$C/07d/asc/$A.asc" "$S/dl/$A.asc"
  jq -n --arg f "$A" --arg s "$(sha256sum < "$S/dl/$A" | cut -c1-64)" --argjson t "$(stat -c %s "$S/dl/$A")" \
    '[{version: "go1.27.5", stable: true, files: []}, {version: "go1.26.11", stable: true, files: [{filename: $f, sha256: $s, size: $t}]}]' > "$S/dl/index.json"
  cp "$C/outils/gomodcache/cache/download/golang.org/toolchain/@v/$M.zip" "$Q/$M.zip"
  printf 'module golang.org/toolchain\n' > "$Q/$M.mod"; printf '{"Version":"%s"}\n' "$M" > "$Q/$M.info"
  PS=5080 CLE=$W/cle-vraie
}
N=0 KO=0 n=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
jouer() { n=$((n + 1)); ( cd "$h" && env REPETITION=1 V_REP=$V URL_REP="http://127.0.0.1:$PORT" SUM_REP="http://127.0.0.1:$PS" CLE_REP="$(cat "$CLE")" DEST_REP="$W/d" ACCORD="répétition" bash "$h/telecharger.sh" "$1" "$W/j/$n" ) > "$W/j/$n.out" 2>&1; CODE=$?; }   # jamais dans $( ) : n et CODE seraient perdus
vide() { [ -d "$W/d" ] && { chmod -R u+w "$W/d"; rm -r -f --one-file-system -- "${W:?}/d"; }; true; }
refus() { # libellé étape motif : code 1, motif présent, aucun fichier pris
  jouer "$2"
  attendu "$1 : refus" "$CODE" 1
  attendu "$1 : motif" "$(grep -m1 -oE "$3" "$W/j/$n" || echo "autre : $(tail -2 "$W/j/$n" | tr '\n' ' ')")" "$(printf '%s' "$3" | sed 's/\\//g')"
  attendu "$1 : rien gardé" "$(ls -A "$W/d" 2>/dev/null | grep -vxE 'go-dl.json|sum.txt|releve.tsv' | wc -l) $(test -e "$W/d.provisoire" && echo provisoire || echo net)" "0 net"
}
python3 -I "$W/serveur.py" "$S" "$W/requetes" $PORT & pid=$!
GR=$C/outils/gomodcache/golang.org/toolchain@$M
cp "$h/sommes/main.go" "$W/sommes/"; cp -r "$GR/src/cmd/vendor/golang.org/x/mod/sumdb" "$W/sommes/sumdb"; chmod -R u+w "$W/sommes"
mkdir -p "$W/sommes/lazyregexp"
grep -rl 'golang.org/x/mod/' "$W/sommes/sumdb" | xargs -r sed -i 's#golang.org/x/mod/sumdb#sommes/sumdb#g; s#golang.org/x/mod/internal/#sommes/internal/#g; s#golang.org/x/mod/module#sommes/module#g'
cp -r "$GR/src/cmd/vendor/golang.org/x/mod/module" "$GR/src/cmd/vendor/golang.org/x/mod/internal" "$GR/src/cmd/vendor/golang.org/x/mod/semver" "$W/sommes/"; chmod -R u+w "$W/sommes"
grep -rl 'golang.org/x/mod/' "$W/sommes" | xargs -r sed -i 's#golang.org/x/mod/#sommes/#g'
printf 'module sommes\n\ngo 1.26\n' > "$W/sommes/go.mod"
(cd "$W/sommes" && env -i PATH=/usr/bin:/bin HOME="$W" GOTOOLCHAIN=local GOPROXY=off GOFLAGS=-mod=mod CGO_ENABLED=0 GOCACHE="$W/cache" "$GR/bin/go" build -o "$W/base" .) || { echo "base de sommes : compilation en échec"; kill $pid; exit 1; }
H1=$(cat "$C/outils/gomodcache/cache/download/golang.org/toolchain/@v/$M.ziphash")
"$W/base" 127.0.0.1:5080 golang.org/toolchain "$M" "$H1" "$W/cle-vraie" & p2=$!
"$W/base" 127.0.0.1:5081 golang.org/toolchain "$M" "h1:AAAAA${H1:8}" "$W/cle-fausse" & p3=$!
"$W/base" 127.0.0.1:5082 golang.org/toolchain autre "$H1" "$W/cle-vide" & p4=$!
trap 'kill $pid $p2 $p3 $p4 2>/dev/null' EXIT
sleep 2
{
echo "# répétition de telecharger.sh, $(date -u +%FT%TZ), script $(sha256sum < "$h/telecharger.sh" | cut -c1-16)"
sain
env -u ACCORD bash "$h/telecharger.sh" relever "$W/j/sans" > "$W/j/sans.out" 2>&1; attendu "sans accord : refus avant toute requête" "$? $(grep -c 'accord du propriétaire requis' "$W/j/sans.out") $(cat "$W/requetes" 2>/dev/null | wc -l)" "1 1 0"
ACCORD=x REPETITION=1 V_REP=$V URL_REP=http://127.0.0.1:1 SUM_REP=http://192.0.2.1:1 CLE_REP=x DEST_REP="$W/d" bash "$h/telecharger.sh" relever "$W/j/loin" > "$W/j/loin.out" 2>&1; attendu "répétition hors de 127.0.0.1 : refus" "$? $(cat "$W/j/loin.out")" "1 répétition : serveur local seulement"
refus "prendre sans relevé" prendre "relevé absent"
echo "## sain"
jouer relever; attendu "relever" "$CODE" 0; sed 's/^/  /' "$W/j/$n"
jouer prendre; attendu "prendre" "$CODE" 0; sed 's/^/  /' "$W/j/$n" | tail -9
attendu "contenu pris" "$(ls "$W/d" | tr '\n' ' ')" "go-dl.json $A $A.asc gomodcache releve.tsv sum.txt "
attendu "provisoire effacé" "$(test -e "$W/d.provisoire" && echo non || echo oui)" oui
jouer prendre; attendu "deuxième prise : refus" "$CODE $(grep -c 'déjà pris' "$W/j/$n")" "1 1"
jouer relever; attendu "deuxième relevé : refus" "$CODE $(grep -c 'existe déjà' "$W/j/$n")" "1 1"
vide
echo "## témoins négatifs"
sain; jq '.[1].files = []' "$S/dl/index.json" > "$W/x" && cp "$W/x" "$S/dl/index.json"; refus "version absente de go.dev" relever "relevé incomplet"; vide
sain; PS=5082 CLE=$W/cle-vide; refus "module inconnu de sum.golang.org" relever "lecture impossible"; vide
sain; jq '.[1].files[0].sha256 = ("0" * 64)' "$S/dl/index.json" > "$W/x" && cp "$W/x" "$S/dl/index.json"; jouer relever; refus "sha256 publié différent" prendre "KO   sha256 de l'archive"; vide
sain; jouer relever; truncate -s 1000000 "$S/dl/$A"; refus "archive tronquée" prendre "KO   taille de l'archive"; vide
sain; jouer relever; cp "$C/07d/asc/go1.26.10.linux-amd64.tar.gz.asc" "$S/dl/$A.asc"; refus "signature d'une autre archive" prendre "KO   signature \.asc"; vide
sain; PS=5081 CLE=$W/cle-fausse; jouer relever; refus "base de sommes au h1 faux : go lui-même refuse" prendre "SECURITY ERROR"; vide
sain; jouer relever; CLE=$W/cle-fausse; refus "base signée par une autre clé" prendre "note has no verifiable signatures"; grep "go: " "$W/j/$n" | cut -c1-240 | sed "s/^/  /"; vide
sain; jouer relever; sed -i "s#h1:.....#h1:AAAAA#" "$W/d/releve.tsv"; refus "relevé différent du module pris" prendre "KO   h1 du module : h1:KyINm"; vide
sain; jouer relever; cp "$C/outils/gomodcache/cache/download/golang.org/toolchain/@v/v0.0.1-go1.26.10.linux-amd64.zip" "$Q/$M.zip"; refus "proxy : zip d'une autre version" prendre "KO   h1 du module : vide"; vide
sain; jouer relever; rm "$S/dl/$A.asc"; refus "signature absente du serveur" prendre "KO   téléchargement de l'archive"; vide
attendu "journal existant : refus" "$(ACCORD=x bash "$h/telecharger.sh" relever "$W/j/1" 2>&1 | grep -c 'existe déjà')" 1
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
kill $pid $p2 $p3 $p4; chmod -R u+w "$W"; rm -r -f --one-file-system -- "${W:?}"
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ', 0 écart(s), 20' "$J"
