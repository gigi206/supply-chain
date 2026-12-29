#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Remise des archives de Grype 0.104.1 et de Syft 1.38.0 (07a/telechargements), relues par « 07a (G2) » du rejeu de zéro.
# Mêmes fichiers et mêmes vérifications que g2_telecharger et g2_verifier (07a-sbom-grype/plateforme.sh), mais dans un dossier à part :
# rien n'est rangé avant que tout soit vérifié, et aucun fichier déjà présent n'est remplacé (il doit être identique).
# Épingles lues dans plateforme.sh de la branche principale. Usage : mise exec -- bash remise_grype_syft.sh <racine de la principale>
set -uo pipefail
export LC_ALL=C
P=${1:?racine de la principale}
C=$HOME/.cache/supply-chain-poc/07a/telechargements
T=$HOME/.cache/supply-chain-argo-l3/remplacant-go/remise-grype-syft
S=$P/poc/bricks/07a-sbom-grype/plateforme.sh
[ -d "$C" ] || { echo "KO   dossier cible absent" >&2; exit 2; }
[ ! -e "$T" ] || { echo "KO   dossier de travail déjà présent : $T" >&2; exit 2; }
mkdir -p "$T/v"
echo "# remise_grype_syft.sh, $(date -u +%FT%TZ), principale $(git -C "$P" rev-parse --short=8 HEAD)"
ko=0
dit() { if [ "$2" = "$3" ]; then echo "OK   $1"; else echo "KO   $1 : $2 (attendu $3)"; ko=1; fi; }
epingle() { sed -n "s/^$1=\([0-9a-f]\{64\}\).*/\1/p" "$S"; }
somme() { sha256sum < "$1" | cut -c1-64; }
F=()
for o in grype:0.104.1:GRYPE_TGZ_SHA syft:1.38.0:SYFT_TGZ_SHA; do
  IFS=: read -r o v e <<<"$o"; e=$(epingle "$e"); b=${o}_${v}; a=${b}_linux_amd64.tar.gz; id="https://github.com/anchore/$o/.github/workflows/release.yaml"
  echo "## $o $v"
  dit "épingle lue dans plateforme.sh" "${#e}" 64
  for f in "$a" "${b}_checksums.txt" "${b}_checksums.txt.sig" "${b}_checksums.txt.pem"; do
    curl -fsSL --proto '=https' --max-time 300 -o "$T/$f" "https://github.com/anchore/$o/releases/download/v$v/$f" || { echo "KO   téléchargement de $f"; ko=1; }
    echo "     $f : $(stat -c %s "$T/$f" 2>/dev/null) octets, $(somme "$T/$f" | cut -c1-16)"; F+=("$f")
  done
  dit "archive égale à l'épingle" "$(somme "$T/$a")" "$e"
  dit "archive inscrite dans checksums.txt" "$(awk -v f="$a" '$2 == f {print $1}' "$T/${b}_checksums.txt")" "$e"
  if grep -q -- '-----BEGIN' "$T/${b}_checksums.txt.pem"; then cp "$T/${b}_checksums.txt.pem" "$T/v/$o.pem"; else base64 -d < "$T/${b}_checksums.txt.pem" > "$T/v/$o.pem"; fi
  verifie() { cosign verify-blob --certificate "$T/v/$o.pem" --signature "$T/${b}_checksums.txt.sig" --certificate-identity-regexp "$1" \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com "$2" > "$T/v/sortie" 2>&1; }
  verifie "^${id//./\\.}@refs/" "$T/${b}_checksums.txt"; r=$?; dit "signature sans clé de checksums.txt" "$r" 0; [ $r = 0 ] || head -3 "$T/v/sortie"
  echo "     $(openssl x509 -in "$T/v/$o.pem" -noout -ext subjectAltName | sed -n 's/^ *URI:/identité : /p')"
  verifie "^https://github\.com/anchore/autre/" "$T/${b}_checksums.txt"; dit "témoin : identité d'un autre dépôt refusée" "$([ $? != 0 ] && grep -c 'none of the expected identities matched' "$T/v/sortie" | sed 's/[1-9][0-9]*/refus/')" refus
  { cat "$T/${b}_checksums.txt"; echo; } > "$T/v/altere"; verifie "^${id//./\\.}@refs/" "$T/v/altere"; dit "témoin : checksums.txt altéré refusé" "$([ $? != 0 ] && echo refus)" refus; echo "     $(grep -m1 -i error "$T/v/sortie" | cut -c1-140)"
done
echo "## fichiers déjà présents"
for f in "${F[@]}"; do [ -e "$C/$f" ] && dit "$f présent, identique" "$(somme "$C/$f")" "$(somme "$T/$f")"; done
[ "$ko" = 0 ] || { echo "bilan : écart, rien n'est rangé ; dossier gardé"; exit 1; }
echo "## rangement"
for f in "${F[@]}"; do
  [ -e "$C/$f" ] && continue
  cp "$T/$f" "$C/.$f.neuf" && chmod 0644 "$C/.$f.neuf" && mv -n "$C/.$f.neuf" "$C/$f"; dit "$f rangé" "$(somme "$C/$f")" "$(somme "$T/$f")"
done
[ "$ko" = 0 ] && rm -r -f --one-file-system -- "${T:?}"
echo "bilan : $([ "$ko" = 0 ] && echo "0 écart" || echo écart) ; $(date -u +%FT%TZ)"
exit "$ko"
