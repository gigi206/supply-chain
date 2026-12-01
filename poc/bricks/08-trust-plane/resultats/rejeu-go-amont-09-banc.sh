#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont » : banc hors ligne de la 09 intégrée au rejeu (cadrage rejeu-go-amont-09-cadrage.md). Ni cluster, ni
# OpenBao, ni signature par une clé du PoC, ni écriture dans Zot. Dossier du banc : ~/.cache/supply-chain-poc/07d/banc-09 (refusé
# s'il existe ; effacé à la main après archivage).
#   A  variantes tirées par les fonctions de rejeu-bloc.sh (extraites par texte) : lignes changées, valeurs des chemins, restes du
#      26/11 et du 27/11, SPKI relue dans un faux journal cle_lien, refus sans ce journal ; lignes E3 et deb de deb.log relues par
#      la variante de lien-go-4.py (TAG go-amont-3, journal commité).
#   B  branchement dans rejeu.sh : bloc REJOUER_09 joué avec un faux etape, avec et sans la variable ; liste E de rejeu-bloc.sh.
#   C  openbao-lien-go-banc.sh (07d) rejoué sur la variante d'openbao-lien-go.sh (faux kubectl, faux bao).
#   D  variante d'openpgp-go-4.sh : prealables (deb 17cc214b tiré de Zot en anonyme) et repetition (clé jetable, hôte seul,
#      sans réseau), dans le dossier du banc.
#   E  signes-go-4-banc.sh (07d) rejoué sur la variante de signes-go-4.sh (faux Zot, faux cosign, faux OpenBao) ; pour ce banc
#      seulement, la variante de lien-go-4.py relit le dépôt signé du 27/11 (07d/openpgp-go-4/signer) et son journal, comme le
#      banc d'origine : leurs chemins de rejeu sont jugés en A.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-09-banc.sh > <journal>
# shellcheck disable=SC2016,SC2034  # motifs cherchés tels quels, sans expansion ; REJOUER_09 lue par le bloc sourcé en B
set -uo pipefail
export LC_ALL=C
racine=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
b=$racine/poc/bricks
h=$b/07d-deb-go126
RBS=$h/rejeu-bloc.sh
B=$HOME/.cache/supply-chain-poc/07d/banc-09
ok=0 ko=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; ok=$((ok + 1)); else echo "KO   $1 : $2 (attendu : $3)"; ko=$((ko + 1)); fi; }
echo "# rejeu-go-amont-09-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$racine" rev-parse --short=8 HEAD), rejeu-bloc.sh $(sha256sum < "$RBS" | cut -c1-16), rejeu.sh $(sha256sum < "$b/08-trust-plane/rejeu.sh" | cut -c1-16)"
[ ! -e "$B" ] || { echo "KO   $B existe déjà"; exit 1; }
mkdir -p "$B"
x=$B/fonctions.sh
for f in remplacer_texte variante_openbao variante_openpgp variante_lien_py variante_signes; do
  awk -v f="$f" '$0 ~ "^" f "\\(\\) \\{" {s = 1} s {print} s && /^}/ {s = 0}' "$RBS" >> "$x"
done
egal "A0 fonctions extraites de rejeu-bloc.sh" "$(grep -c -E '^(remplacer_texte|variante_[a-z_]+)\(\) \{' "$x")" 5
echec() { echo "KO   $*"; exit 1; }   # comme rejeu-bloc.sh : arrêt de la variante (appelée dans un sous-shell, sous set -euo pipefail comme le script)
# shellcheck disable=SC1090  # fonctions extraites à l'exécution
. "$x"
TAG=go-amont-3 TD=$B/td RB=$B/rb S09=$B/secrets09   # TAG du rejeu du 01/12 : deb.log commité, lu en A et E
mkdir -p "$RB"
diffs() { echo "$(diff "$1" "$2" | grep -c '^<') $(diff "$1" "$2" | grep -c '^>')"; }
val() { grep -m1 "^$1=" "$2" | cut -d' ' -f1; }

echo "## A : variantes"
SPKI_FAUX=$(printf 'ab%.0s' $(seq 32))
egal "A1 refus sans journal cle_lien (variante_signes)" "$( (set -euo pipefail; variante_signes) 2>&1 | grep -c '^KO   SPKI de la clé lien absente')" 1
printf 'OK   clé publique exportée : resultats/banc/lien-cle-publique.pem (fichier sha256 %s ; SPKI sha256 %s)\n' "$(printf 'cd%.0s' $(seq 32))" "$SPKI_FAUX" > "$RB/openbao-lien-go-cle_lien.log"
v=$TD/variantes
egal "A2 variante_openbao : lignes OK" "$( (set -euo pipefail; variante_openbao) 2>&1 | grep -c '^OK   variante')" 1
egal "A3 openbao-lien-go.sh : lignes retirées, ajoutées" "$(diffs "$h/openbao-lien-go.sh" "$v/openbao-lien-go.sh")" "4 4"
egal "A4 openbao : R, S9, ESSAI, here" "$(val R "$v/openbao-lien-go.sh") $(val S9 "$v/openbao-lien-go.sh") $(val ESSAI "$v/openbao-lien-go.sh") $(val here "$v/openbao-lien-go.sh")" \
  "R=$RB S9=$S09 ESSAI=$TD/openbao-essai-signature here=$h"
egal "A5 variante_openpgp : lignes OK" "$( (set -euo pipefail; variante_openpgp) 2>&1 | grep -c '^OK   variante')" 1
egal "A6 openpgp-go-4.sh : lignes retirées, ajoutées" "$(diffs "$h/openpgp-go-4.sh" "$v/openpgp-go-4.sh")" "4 4"
egal "A7 openpgp : R, O4, ENTREE, here" "$(val R "$v/openpgp-go-4.sh") $(val O4 "$v/openpgp-go-4.sh") $(val ENTREE "$v/openpgp-go-4.sh") $(val here "$v/openpgp-go-4.sh")" \
  "R=$RB O4=$TD/openpgp-go-4 ENTREE=$TD/openpgp-go-4-entree here=$h"
egal "A8 variante_signes : lignes OK (SPKI, lien-go-4.py, signes-go-4.sh)" "$( (set -euo pipefail; variante_signes) 2>&1 | grep -c -E '^OK   (SPKI|variante)')" 3
egal "A9 signes-go-4.sh : lignes retirées, ajoutées" "$(diffs "$h/signes-go-4.sh" "$v/signes-go-4.sh")" "8 8"
egal "A10 signes : R, PY, S7, W, SPKI_LIEN, here" \
  "$(for n in R PY S7 W SPKI_LIEN here; do val $n "$v/signes-go-4.sh"; done | paste -sd' ')" \
  "R=$RB PY=$TD/variantes/lien-go-4.py S7=$S09 W=$TD/signes-go-4 SPKI_LIEN=$SPKI_FAUX here=$h"
egal "A11 signes : restes de CHAINS_REF dans le code, de b253b5ca, du chemin 07d/secrets" \
  "$(grep -c -F '"$CHAINS_REF' "$v/signes-go-4.sh") $(grep -c b253b5ca "$v/signes-go-4.sh") $(grep -c '^S7=$HOME' "$v/signes-go-4.sh")" "0 0 0"
egal "A12 lien-go-4.py : lignes retirées, ajoutées" "$(diffs "$h/lien-go-4.py" "$v/lien-go-4.py")" "4 4"
egal "A13 lien-go-4.py : pas de __pycache__ écrit à côté" "$(find "$v" -name __pycache__ | wc -l)" 0
egal "A14 deb.log de go-amont-3 relu par la variante (manifeste E3, fichier deb)" "$(python3 -I - "$v/lien-go-4.py" <<'PY'
import importlib.util, re, sys
t = open(sys.argv[1], encoding="utf-8").read()
p6 = re.search(r'p6 = "([^"]+)"', t).group(1); p4 = re.search(r'p4 = "([^"]+)"', t).group(1)
s = importlib.util.spec_from_file_location("v", sys.argv[1]); g = importlib.util.module_from_spec(s); s.loader.exec_module(g)
L = g.L
m = L.archive(p6, rf"^OK   E3 s6-07d-deb4-\d : artefact égal au digest attendu \(pod d'essai\) : (sha256:{L.H64})$")
f = L.archive(p6, rf"deb produit : {re.escape(g.DEB)} ({L.H64}) ")
print(m[7:19], f[:16], p4.split("/")[-2], g.H09.endswith("/poc/bricks/09-openpgp-signing"), g.O4.endswith("/td/openpgp-go-4/signer"))
PY
)" "17cc214b1e0f b87f58bde5308977 rejeu-bloc-go-amont-3 True True"

echo "## B : branchement"
RJ=$b/08-trust-plane/rejeu.sh
awk '/^  if \[ "\$\{REJOUER_09:-\}" = 1 \]; then$/ {s = 1} s {print} s && /^  fi$/ {exit}' "$RJ" > "$B/bloc09.sh"
etape() { echo "$1 -> $2 $3"; }
bloc07d() { :; }
# shellcheck disable=SC1091
egal "B1 REJOUER_09=1 : étapes du bloc" "$(REJOUER_09=1; . "$B/bloc09.sh" | awk '{print $NF}' | paste -sd' ')" \
  "lien_cle lien_acces openpgp_prealables openpgp_signer signes_construire signes_publier signes_attester signes_verifier"
# shellcheck disable=SC1091
egal "B2 sans REJOUER_09 : ligne visible de saut" "$(unset REJOUER_09; . "$B/bloc09.sh" | grep -c '^## 09 .* sautée (REJOUER_09=1 absent')" 1
egal "B3 liste E de rejeu-bloc.sh : dernière ligne" "$(sed -n '/^E="/,/"$/p' "$RBS" | tail -1)" \
  'lien_cle lien_acces openpgp_prealables openpgp_signer signes_construire signes_publier signes_attester signes_verifier"'
egal "B4 bloc 09 après pousser_vsa et avant le bloc 05 dans rejeu.sh" \
  "$(awk '/sautées \(POUSSER_VSA=1 absent/ {a = NR} /REJOUER_09:-/ && !c {c = NR} /if \[ -n "\$\{TAG_05:-\}" \]; then/ && NR > 250 && !d {d = NR} END {print (a < c && c < d) ? "oui" : "non"}' "$RJ")" oui
egal "B5 shellcheck -S warning : rejeu.sh, rejeu-bloc.sh (lignes)" "$(shellcheck -S warning "$RJ" "$RBS" 2>&1 | wc -l)" 0

echo "## C : banc d'openbao-lien-go.sh sur la variante"
cp "$h/openbao-lien-go-banc.sh" "$B/openbao-banc.sh"
(
  remplacer_texte "$B/openbao-banc.sh" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$h" 1
  remplacer_texte "$B/openbao-banc.sh" 'B=$HOME/.cache/supply-chain-poc/07d/openbao-lien-go-banc' "B=$B/openbao" 1
  remplacer_texte "$B/openbao-banc.sh" 'S=$here/openbao-lien-go.sh' "S=$v/openbao-lien-go.sh" 1
  remplacer_texte "$B/openbao-banc.sh" '"$here/resultats/openbao-lien-go-banc.log"' "\"$B/openbao-banc.log\"" 1
) && echo "     copie du banc redirigée (4 remplacements)"
bash "$B/openbao-banc.sh" > "$B/openbao-banc.sortie" 2>&1
egal "C1 bilan du banc d'openbao-lien-go.sh sur la variante (archivé le 26/11 : 33 OK, 0 KO)" "$(grep '^bilan' "$B/openbao-banc.log")" "bilan : 33 OK, 0 KO"
egal "C2 la variante est bien celle jouée" "$(grep -c "openbao-lien-go.sh $(sha256sum < "$v/openbao-lien-go.sh" | cut -c1-16)" "$B/openbao-banc.log" | awk '{print ($1 > 0) ? "en-tête lu" : "absent"}')" "en-tête lu"

echo "## D : variante d'openpgp-go-4.sh, prealables et repetition"
bash "$v/openpgp-go-4.sh" prealables > "$B/openpgp-prealables.sortie" 2>&1
egal "D1 prealables : OK, KO (archivé le 27/11 : 11 OK, 0 KO)" "$(grep -c '^OK' "$RB/openpgp-go-4-prealables.log") $(grep -c '^KO' "$RB/openpgp-go-4-prealables.log")" "11 0"
egal "D2 deb tiré dans le dossier du banc" "$(sha256sum < "$TD/openpgp-go-4-entree/deb/sample-app_1.0.0-4_amd64.deb" | cut -c1-16)" b87f58bde5308977
bash "$v/openpgp-go-4.sh" repetition > "$B/openpgp-repetition.sortie" 2>&1
egal "D3 repetition : OK, KO (archivé le 27/11 : 66 OK, 0 KO)" "$(grep -c '^OK' "$RB/openpgp-go-4-repetition.log") $(grep -c '^KO' "$RB/openpgp-go-4-repetition.log")" "66 0"
egal "D4 dépôt de la répétition sous le dossier du banc" "$([ -f "$TD/openpgp-go-4/repetition/depot/dists/poc/InRelease" ] && echo présent || echo absent)" présent

echo "## E : banc de signes-go-4.sh sur la variante"
mkdir -p "$B/e"
cp "$v/lien-go-4.py" "$B/e/lien-go-4.py"; cp "$v/signes-go-4.sh" "$B/e/signes-go-4.sh"
(
  remplacer_texte "$B/e/lien-go-4.py" "O4 = \"$TD/openpgp-go-4/signer\"  # rejeu go-amont" 'O4 = os.path.expanduser("~/.cache/supply-chain-poc/07d/openpgp-go-4/signer")' 1
  remplacer_texte "$B/e/lien-go-4.py" "\"07d-deb-go126/resultats/rejeu-bloc-$TAG/openpgp-go-4-signer.log\"" '"07d-deb-go126/resultats/openpgp-go-4-signer.log"' 1
  remplacer_texte "$B/e/signes-go-4.sh" "PY=$TD/variantes/lien-go-4.py" "PY=$B/e/lien-go-4.py" 1
) && echo "     copies pour E : dépôt signé et journal du 27/11 (3 remplacements)"
cp "$h/signes-go-4-banc.sh" "$B/signes-banc.sh"
(
  remplacer_texte "$B/signes-banc.sh" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$h" 1
  remplacer_texte "$B/signes-banc.sh" 'B=$HOME/.cache/supply-chain-poc/07d/signes-go-4-banc' "B=$B/signes" 1
  remplacer_texte "$B/signes-banc.sh" 'S=$here/signes-go-4.sh' "S=$B/e/signes-go-4.sh" 1
  remplacer_texte "$B/signes-banc.sh" '"$here/lien-go-4.py"' "\"$B/e/lien-go-4.py\"" 2
  remplacer_texte "$B/signes-banc.sh" '"$here/resultats/signes-go-4-banc.log"' "\"$B/signes-banc.log\"" 2
) && echo "     copie du banc redirigée (7 remplacements)"
bash "$B/signes-banc.sh" > "$B/signes-banc.sortie" 2>&1
egal "E1 bilan du banc de signes-go-4.sh sur la variante (archivé le 27/11 : 24 OK, 0 KO)" "$(grep '^bilan' "$B/signes-banc.log")" "bilan : 24 OK, 0 KO"
echo "bilan : $ok OK, $ko KO"
echo "à effacer après archivage (chemin littéral) : ~/.cache/supply-chain-poc/07d/banc-09"
[ "$ko" = 0 ]
