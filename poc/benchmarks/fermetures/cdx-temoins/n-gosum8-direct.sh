#!/usr/bin/env bash
# Bornes restantes, cinquième passe, gomod hors FOD (01/12/2026) : les essais directs de la quatrième passe
# (n-gosum7-direct.sh), rejoués avec la ligne hosts du POSTE au lieu de « hosts: files dns ». Le fichier
# /etc/nsswitch.conf du poste est recopié tel quel puis monté dans chaque espace, par n-gosum7-dedans.sh sans changement.
# Ce n'est PAS la FOD : Nix écrit « hosts: files dns » dans le /etc/nsswitch.conf de chaque FOD (lecture N2 de la cinquième
# passe). C'est go 1.27.4 lancé directement sur le poste, sans privilège, avec l'environnement que la FOD relève.
# Usage : n-gosum8-direct.sh sec|lancer
#   GH0 : témoin positif, réseau et résolveur de l'hôte ;
#   GHF : /etc/hosts de l'espace envoie sum.golang.org sur 192.0.2.1 (adresse de documentation, RFC 5737) ;
#   GHS : resolv.conf de l'espace sur 127.0.0.1, où rien n'écoute sur le poste ;
#   GHT : resolv.conf de l'espace sur 192.0.2.1 ;
#   GHN : espace réseau neuf (lo seule), faux DNS de banc (dns-nxdomain.py) qui répond NXDOMAIN à tout.
# Le mode sec prépare les fichiers, vérifie les entrées et le poste, puis joue sans réseau les mêmes témoins S1 à S4 que la
# quatrième passe (go avec le go.sum d'origine ; getent avec le faux DNS, le fichier hosts de GHF, le resolv.conf de GHS),
# ici avec la ligne hosts du poste.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-gosum8-direct; O=$T/sorties; Fi=$T/fichiers
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$Fi/module"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
GR=$W/n-gosum4/go.sum-gr
MOD=cloud.google.com/go/auth/oauth2adapt
IN=$D/n-gosum7-dedans.sh
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
cp /etc/nsswitch.conf "$Fi/nsswitch.conf"
{ cat /etc/hosts; printf '192.0.2.1 sum.golang.org\n'; } > "$Fi/hosts-f"
printf 'nameserver 127.0.0.1\n' > "$Fi/resolv-s"
printf 'nameserver 192.0.2.1\n' > "$Fi/resolv-t"
printf 'module banc.invalid/temoin\n\ngo 1.22\n' > "$Fi/module/go.mod"
grep "^$MOD v0.3.1" "$GR" > "$Fi/go.sum-absente"
grep "^$MOD v0.3.1" "$SRC/go.sum" > "$Fi/go.sum-origine"

h "mode $mode"
echo "  nsswitch.conf monté : copie du poste, identique : $(cmp -s /etc/nsswitch.conf "$Fi/nsswitch.conf" && echo oui || echo NON) ; ligne hosts « $(grep '^hosts:' "$Fi/nsswitch.conf" | tr -s ' ') » ; /etc/mdns.allow $([ -e /etc/mdns.allow ] && echo présent || echo absent)"
echo "  go : $(env -i PATH="$GO/bin" GOENV=off go version) ; GOROOT sous env -i $(env -i PATH="$GO/bin" GOENV=off go env GOROOT | court) ; réglages de construction de go : $("$GO/bin/go" version -m "$GO/bin/go" 2> /dev/null | grep -E 'CGO_ENABLED|-tags' | tr -s ' \t\n' ' ')"
echo "  ancienne sortie, $MOD@v0.3.1 : $(for x in info mod zip; do printf '.%s %s ; ' "$x" "$([ -f "$ANCIEN/$MOD/@v/v0.3.1.$x" ] && echo présent || echo ABSENT)"; done)sonde supported : $([ -e "$ANCIEN/sumdb/sum.golang.org/supported" ] && echo PRÉSENTE || echo absente)"
echo "  go.sum « absente » (de GR) : $(wc -l < "$Fi/go.sum-absente") ligne(s), ligne h1 du zip $(grep -c "^$MOD v0.3.1 h1:" "$Fi/go.sum-absente"), ligne /go.mod $(grep -c "^$MOD v0.3.1/go.mod h1:" "$Fi/go.sum-absente") ; « origine » : $(wc -l < "$Fi/go.sum-origine") lignes, ligne h1 du zip $(grep -c "^$MOD v0.3.1 h1:" "$Fi/go.sum-origine")"
echo "  /etc/hosts du poste : $(stat -c %F /etc/hosts), sum.golang.org $(grep -c 'sum\.golang\.org' /etc/hosts) fois ; fichier de GHF : $(wc -l < "$Fi/hosts-f") lignes, dernière « $(tail -1 "$Fi/hosts-f") »"
echo "  /etc/resolv.conf du poste : nameserver $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ')"
ecoute() { # proto : adresses locales en écoute sur le port 53 ; seules les adresses de bouclage sont écrites
  ss -"$1"lnH | awk '{print $4}' | grep -E ':53$' | sort -u > "$O/ecoute-$1.txt"
  echo "$(grep -E '^(127\.|\[::1\]|::1)' "$O/ecoute-$1.txt" | tr '\n' ' '); autres adresses : $(grep -vcE '^(127\.|\[::1\]|::1)' "$O/ecoute-$1.txt"), dont joker (0.0.0.0, *, [::]) : $(grep -cE '^(0\.0\.0\.0|\*|\[::\]):53$' "$O/ecoute-$1.txt")"
}
echo "  port 53 en écoute, UDP : $(ecoute u)"
echo "  port 53 en écoute, TCP : $(ecoute t)"

h "S1 : go, go.sum d'origine (ligne présente), espace réseau neuf, resolv.conf sur 127.0.0.1, sans faux DNS"
unshare -rmn bash "$IN" s1 "$T" "$Fi/go.sum-origine" - "$Fi/resolv-s" 0 go; echo "  code de unshare : $?"
h "S2 : getent hosts, espace réseau neuf, faux DNS"
unshare -rmn bash "$IN" s2 "$T" - - "$Fi/resolv-s" 1 getent; echo "  code de unshare : $?"
h "S3 : getent ahostsv4, fichier hosts de GHF, réseau de l'hôte (adresses IPv4 seules : lecture de fichier)"
unshare -rm bash "$IN" s3 "$T" - "$Fi/hosts-f" - 0 getent4; echo "  code de unshare : $?"
h "S4 : getent ahostsv4, resolv.conf de GHS, réseau de l'hôte (bouclage seul)"
unshare -rm bash "$IN" s4 "$T" - - "$Fi/resolv-s" 0 getent4; echo "  code de unshare : $?"
echo "  /etc/resolv.conf du poste après : nameserver $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ') ; /etc/hosts du poste : sum.golang.org $(grep -c 'sum\.golang\.org' /etc/hosts) fois"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "gh0 : témoin positif, réseau et résolveur de l'hôte"
unshare -rm bash "$IN" gh0 "$T" "$Fi/go.sum-absente" - - 0 go; echo "  code de unshare : $?"
h "ghf : /etc/hosts envoie sum.golang.org sur 192.0.2.1"
unshare -rm bash "$IN" ghf "$T" "$Fi/go.sum-absente" "$Fi/hosts-f" - 0 go; echo "  code de unshare : $?"
h "ghs : resolv.conf sur 127.0.0.1 (rien n'y écoute)"
unshare -rm bash "$IN" ghs "$T" "$Fi/go.sum-absente" - "$Fi/resolv-s" 0 go; echo "  code de unshare : $?"
h "ght : resolv.conf sur 192.0.2.1"
unshare -rm bash "$IN" ght "$T" "$Fi/go.sum-absente" - "$Fi/resolv-t" 0 go; echo "  code de unshare : $?"
h "ghn : espace réseau neuf, faux DNS NXDOMAIN"
unshare -rmn bash "$IN" ghn "$T" "$Fi/go.sum-absente" - "$Fi/resolv-s" 1 go; echo "  code de unshare : $?"
echo "  /etc/resolv.conf du poste après : nameserver $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ') ; /etc/hosts du poste : sum.golang.org $(grep -c 'sum\.golang\.org' /etc/hosts) fois"
echo "  dossiers d'essai restants sous $(basename "$T") : $(find "$T" -mindepth 1 -maxdepth 1 -type d ! -name sorties ! -name fichiers | wc -l)"
h "fin"
