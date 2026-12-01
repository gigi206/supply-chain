#!/usr/bin/env bash
# Bornes restantes, quatrième passe, gomod hors FOD (01/12/2026) : go 1.27.4 lancé directement, sans privilège, dans des
# espaces de noms utilisateur (n-gosum7-dedans.sh), sur un seul module. Ce n'est PAS la FOD : l'environnement est celui que
# la FOD relève (« gs-env: », env de la dérivation de GRI), avec GOFLAGS « -trimpath -x ».
# Usage : n-gosum7-direct.sh sec|lancer
#   GR0 : témoin positif, réseau et résolveur de l'hôte, go.sum de GR (ligne du zip retirée) : go doit consulter
#         sum.golang.org et accepter.
#   GRF : /etc/hosts de l'espace envoie sum.golang.org sur 192.0.2.1 (adresse de documentation, RFC 5737), réseau de
#         l'hôte : figure d'un pare-feu qui jette les paquets, sur sum.golang.org lui-même.
#   GRS : resolv.conf de l'espace sur 127.0.0.1, où rien n'écoute sur le poste : un résolveur qui refuse.
#   GRT : resolv.conf de l'espace sur 192.0.2.1 : un résolveur qui ne répond pas.
#   GRN : espace réseau neuf (lo seule), faux DNS de banc (dns-nxdomain.py) qui répond NXDOMAIN à tout : sum.golang.org
#         « n'existe pas ».
# Le mode sec prépare les fichiers, vérifie les entrées et le poste, puis joue sans réseau : S1, go avec le go.sum d'origine
# (ligne présente) dans un espace réseau neuf, qui doit réussir sans aucune ligne « # get » ; S2, getent avec le faux DNS
# dans un espace réseau neuf ; S3, getent avec le fichier hosts de GRF (lecture de fichier seule) ; S4, getent avec le
# resolv.conf de GRS (bouclage seul).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-gosum7-direct; O=$T/sorties; Fi=$T/fichiers
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$Fi/module"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
GR=$W/n-gosum4/go.sum-gr
MOD=cloud.google.com/go/auth/oauth2adapt
IN=$D/n-gosum7-dedans.sh
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
printf 'hosts: files dns\n' > "$Fi/nsswitch.conf"
{ cat /etc/hosts; printf '192.0.2.1 sum.golang.org\n'; } > "$Fi/hosts-f"
printf 'nameserver 127.0.0.1\n' > "$Fi/resolv-s"
printf 'nameserver 192.0.2.1\n' > "$Fi/resolv-t"
printf 'module banc.invalid/temoin\n\ngo 1.22\n' > "$Fi/module/go.mod"
grep "^$MOD v0.3.1" "$GR" > "$Fi/go.sum-absente"
grep "^$MOD v0.3.1" "$SRC/go.sum" > "$Fi/go.sum-origine"

h "mode $mode"
echo "  go : $(env -i PATH="$GO/bin" GOENV=off go version) ; GOROOT sous env -i $(env -i PATH="$GO/bin" GOENV=off go env GOROOT | court) ; réglages de construction de go : $("$GO/bin/go" version -m "$GO/bin/go" 2> /dev/null | grep -E 'CGO_ENABLED|-tags' | tr -s ' \t\n' ' ')"
echo "  ancienne sortie, $MOD@v0.3.1 : $(for x in info mod zip; do printf '.%s %s ; ' "$x" "$([ -f "$ANCIEN/$MOD/@v/v0.3.1.$x" ] && echo présent || echo ABSENT)"; done)sonde supported : $([ -e "$ANCIEN/sumdb/sum.golang.org/supported" ] && echo PRÉSENTE || echo absente)"
echo "  go.sum « absente » (de GR) : $(wc -l < "$Fi/go.sum-absente") ligne(s), ligne h1 du zip $(grep -c "^$MOD v0.3.1 h1:" "$Fi/go.sum-absente"), ligne /go.mod $(grep -c "^$MOD v0.3.1/go.mod h1:" "$Fi/go.sum-absente") ; « origine » : $(wc -l < "$Fi/go.sum-origine") lignes, ligne h1 du zip $(grep -c "^$MOD v0.3.1 h1:" "$Fi/go.sum-origine")"
echo "  /etc/hosts du poste : $(stat -c %F /etc/hosts), sum.golang.org $(grep -c 'sum\.golang\.org' /etc/hosts) fois ; fichier de GRF : $(wc -l < "$Fi/hosts-f") lignes, dernière « $(tail -1 "$Fi/hosts-f") »"
echo "  /etc/resolv.conf du poste : nameserver $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ')"
ecoute() { # proto : adresses locales en écoute sur le port 53 ; seules les adresses de bouclage sont écrites
  ss -"$1"lnH | awk '{print $4}' | grep -E ':53$' | sort -u > "$O/ecoute-$1.txt"
  echo "$(grep -E '^(127\.|\[::1\]|::1)' "$O/ecoute-$1.txt" | tr '\n' ' '); autres adresses : $(grep -vcE '^(127\.|\[::1\]|::1)' "$O/ecoute-$1.txt"), dont joker (0.0.0.0, *, [::]) : $(grep -cE '^(0\.0\.0\.0|\*|\[::\]):53$' "$O/ecoute-$1.txt")"
}
echo "  port 53 en écoute, UDP : $(ecoute u)"
echo "  port 53 en écoute, TCP : $(ecoute t)"
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
N=$GO/share/go/src/net
echo "  lu (go 1.27.4, ajouté après le passage sec-1) : net/dnsclient_unix.go, fichiers d'abord, sans DNS si le fichier hosts donne une adresse :"; num "$N/dnsclient_unix.go" 638 655
echo "  net/dnsconfig_unix.go, délai et essais par défaut :"; num "$N/dnsconfig_unix.go" 19 24
echo "  net/dnsclient_unix.go, NXDOMAIN :"; num "$N/dnsclient_unix.go" 222 227

h "S1 : go, go.sum d'origine (ligne présente), espace réseau neuf, resolv.conf sur 127.0.0.1, sans faux DNS"
unshare -rmn bash "$IN" s1 "$T" "$Fi/go.sum-origine" - "$Fi/resolv-s" 0 go; echo "  code de unshare : $?"
h "S2 : getent hosts, espace réseau neuf, faux DNS"
unshare -rmn bash "$IN" s2 "$T" - - "$Fi/resolv-s" 1 getent; echo "  code de unshare : $?"
h "S3 : getent ahostsv4, fichier hosts de GRF, réseau de l'hôte (adresses IPv4 seules : lecture de fichier)"
unshare -rm bash "$IN" s3 "$T" - "$Fi/hosts-f" - 0 getent4; echo "  code de unshare : $?"
h "S4 : getent ahostsv4, resolv.conf de GRS, réseau de l'hôte (bouclage seul)"
unshare -rm bash "$IN" s4 "$T" - - "$Fi/resolv-s" 0 getent4; echo "  code de unshare : $?"
echo "  /etc/resolv.conf du poste après : nameserver $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ') ; /etc/hosts du poste : sum.golang.org $(grep -c 'sum\.golang\.org' /etc/hosts) fois"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "gr0 : témoin positif, réseau et résolveur de l'hôte"
unshare -rm bash "$IN" gr0 "$T" "$Fi/go.sum-absente" - - 0 go; echo "  code de unshare : $?"
h "grf : /etc/hosts envoie sum.golang.org sur 192.0.2.1"
unshare -rm bash "$IN" grf "$T" "$Fi/go.sum-absente" "$Fi/hosts-f" - 0 go; echo "  code de unshare : $?"
h "grs : resolv.conf sur 127.0.0.1 (rien n'y écoute)"
unshare -rm bash "$IN" grs "$T" "$Fi/go.sum-absente" - "$Fi/resolv-s" 0 go; echo "  code de unshare : $?"
h "grt : resolv.conf sur 192.0.2.1"
unshare -rm bash "$IN" grt "$T" "$Fi/go.sum-absente" - "$Fi/resolv-t" 0 go; echo "  code de unshare : $?"
h "grn : espace réseau neuf, faux DNS NXDOMAIN"
unshare -rmn bash "$IN" grn "$T" "$Fi/go.sum-absente" - "$Fi/resolv-s" 1 go; echo "  code de unshare : $?"
echo "  /etc/resolv.conf du poste après : nameserver $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ') ; /etc/hosts du poste : sum.golang.org $(grep -c 'sum\.golang\.org' /etc/hosts) fois"
echo "  dossiers d'essai restants sous $(basename "$T") : $(find "$T" -mindepth 1 -maxdepth 1 -type d ! -name sorties ! -name fichiers | wc -l)"
h "fin"
