#!/usr/bin/env bash
# Bornes restantes, troisième passe (01/12/2026) : relecture faite après les verdicts, sans prédiction, sans privilège.
#   R1 : chemins du store laissés par GN, GV et NV2 (présence, validité, empreinte NAR, taille) ;
#   R2 : l'écart de GPX (un tunnel vers storage.googleapis.com) : deux requêtes HEAD vers proxy.golang.org, sans suivre
#        de redirection, pour deux zip de modules publics du go.sum de traefik. Seuls le statut et l'hôte de Location sont
#        écrits (la suite de l'adresse, qui peut porter une signature, ne l'est pas) ;
#   R3 : place du système de fichiers du store.
source "$(dirname "$0")/commun.sh"
X=$(grep -o 'got: » de Nix sha256-[^ ]*' "$F/resultats/cdx-temoin-n-gosum4-1.log" | head -1 | awk '{print $5}')
NH=$(grep -o '« got: » sha256-[^ ]*' "$F/resultats/cdx-temoin-n-npm-fetch3-1.log" | head -1 | awk '{print $4}')
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
etat() { # chemin
  local p=$1
  if nix path-info "$p" > /dev/null 2>&1; then
    echo "  $(echo "$p" | court) : présent, valide ; NAR $(nix path-info --json --json-format 1 "$p" | jq -r 'to_entries[0].value | "\(.narHash), \(.narSize) octets"')"
  else echo "  $(echo "$p" | court) : $([ -e "$p" ] && echo "présent, invalide ; du $(du -sb "$p" 2> /dev/null | cut -f1) octets" || echo "absent")"; fi
}
h "R1 : chemins du store"
etat "$(nix-store --print-fixed-path --recursive sha256 "$X" cdx-temoin-n-gosum-gn-go-modules)"
etat "$(nix-store --print-fixed-path --recursive sha256 "$X" cdx-temoin-n-gosum-gv-go-modules)"
etat "$(nix-store --print-fixed-path --recursive sha256 "$NH" cdx-temoin-n-npm-nv2-npm-deps)"
etat "$(nix-store --print-fixed-path --recursive sha256 "$FAUX" cdx-temoin-n-npm-nv2-npm-deps)"
for e in gd gt gln glv gpx; do q=$(nix-store --print-fixed-path --recursive sha256 "$FAUX" "cdx-temoin-n-gosum-$e-go-modules"); echo "  $e, chemin demandé : $([ -e "$q" ] && echo PRÉSENT || echo absent)"; done
h "R2 : proxy.golang.org, statut et hôte de redirection (HEAD, sans suivre)"
# (ajouté après le journal n-bornes4-relecture-1, où les deux premiers zip rendent 200 sans redirection : les trois plus gros
#  zip de l'ancienne sortie, par HEAD puis par GET des 100 premiers octets, toujours sans suivre)
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
GROS=$(find "$ANCIEN" -name '*.zip' -printf '%s %P\n' | sort -n | tail -3 | awk '{print $2}')
for m in "cloud.google.com/go/auth/oauth2adapt/@v/v0.3.1.zip" "cloud.google.com/go/auth/@v/v0.24.1-0.20261001053825-dbc26066f70a.zip" $GROS; do
  for meth in HEAD GET; do
    if [ "$meth" = HEAD ]; then o=(-I); else o=(-r 0-99); fi
    curl -sS -o /dev/null "${o[@]}" -w '%{http_code} %{redirect_url}\n' "https://proxy.golang.org/$m" > "$W/n-bornes4-r2.txt" 2>&1; r=$?
    read -r s u < "$W/n-bornes4-r2.txt"
    echo "  $m ($(stat -c %s "$ANCIEN/$m" 2> /dev/null || echo '?') octets dans l'ancienne sortie), $meth : curl code $r ; statut $s ; Location : $(echo "${u:-aucune}" | sed -E 's#^(https?://[^/]*).*#\1#')"
  done
done
rm -f "$W/n-bornes4-r2.txt"
h "R3 : place"
echo "  système de fichiers du store : $(df -BM --output=used,avail /nix/store | tail -1)"
h "fin"
