#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont », branchement du script frère de la 07d dans rejeu.sh (suite du 2026-12-01 de son en-tête), à sec :
# banc sur l'hôte seul. rejeu.sh n'est JAMAIS exécuté depuis le dépôt : une copie tourne dans un dossier jetable, avec HOME
# déplacé dans ce dossier, un mise factice (premier dans PATH) qui inscrit chaque appel (arguments, TAG, RESULTATS, ACCORD,
# DISTRO) sans rien lancer, et des factices pour les deux scripts que rejeu.sh appelle sans mise (rejeu-entrees.sh,
# vex-openbao.sh). Ni cluster, ni Zot, ni VM, ni ssh, aucun téléchargement.
#   Z  copie de rejeu.sh égale au dépôt et à HEAD ; shellcheck ; liste E des étapes lue dans rejeu-bloc.sh.
#   N  nominal (RKE2, Cilium, POUSSER_VSA=1, TAG_05, TAG_07D, ACCORD) : ordre des appels du script frère égal à E, variables
#      reçues, entree avant le démontage, RESULTATS sur B3, B6 et M5b seulement, étapes retirées absentes.
#   S  sans POUSSER_VSA ni TAG_05.   T  sans TAG_07D.   A  sans ACCORD.   K  k3s avec et sans TAG_07D.
#   E  entree du bloc 07d en échec.  D  reprise par DEPUIS= à « 07d (scan_periodique) ».
# Non couvert : le contenu des étapes (bancs B3 à B14 et banc du script frère), un RESULTATS exporté par le lanceur (rejeu.sh ne
# le retire pas), l'exécution réelle de mise exec.
# Passage 2 (01/12/2026, la 09 dans le rejeu, cadrage rejeu-go-amont-09-cadrage.md) : PASSAGE=2 ; liste E à 28 étapes (8 de la
# 09 en fin) ; N et S comparés à E sans la 09 (REJOUER_09 absent) ; ligne de saut de la 09 (N13, S5) ; cas R9 avec REJOUER_09=1.
# Additif du 2026-12-29 : factice de entrees-hote.sh (garde des entrées de l'hôte, appelée par rejeu.sh avant le démontage) ; son
# contenu n'est pas éprouvé ici.
# Usage (racine du dépôt) : [PASSAGE=<n>] mise exec -- bash poc/bricks/08-trust-plane/resultats/rejeu-go-amont-branchement-banc.sh
#         (journal : resultats/rejeu-go-amont-branchement-banc.log, jamais réécrit ;
#          dossier ~/.cache/supply-chain-poc/rejeu-go-amont/branchement-banc, effacé à la fin)
set -uo pipefail
export LC_ALL=C
RACINE=$PWD
RES=$RACINE/poc/bricks/08-trust-plane/resultats
LOG=$RES/rejeu-go-amont-branchement-banc${PASSAGE:+-$PASSAGE}.log   # passage 1 sans numéro
B=$HOME/.cache/supply-chain-poc/rejeu-go-amont/branchement-banc
SRC=$RACINE/poc/bricks/08-trust-plane/rejeu.sh
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
exec > >(tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# rejeu-go-amont-branchement-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD)"

BR=$B/bricks
mkdir -p "$B/bin" "$B/home" "$BR/08-trust-plane/resultats" "$BR/06-deb-sbuild" "$BR/07a-sbom-grype"
cp "$SRC" "$BR/08-trust-plane/rejeu.sh"
cp "$RACINE/poc/bricks/08-trust-plane/distro.sh" "$BR/08-trust-plane/distro.sh"
cat > "$B/bin/mise" <<'EOF'
#!/bin/bash
printf '%s\t%s\t%s\t%s\t%s\n' "mise $*" "TAG=${TAG-absent}" "RESULTATS=${RESULTATS-absent}" "ACCORD=${ACCORD-absent}" "DISTRO=${DISTRO-absent}" >> "$BANC_APPELS"
case "mise $*" in *"${FAUX_ECHEC:-@@@}"*) exit 1 ;; esac
exit 0
EOF
for f in 06-deb-sbuild/rejeu-entrees.sh 07a-sbom-grype/vex-openbao.sh 08-trust-plane/entrees-hote.sh; do
  cat > "$BR/$f" <<'EOF'
#!/bin/bash
printf '%s\t%s\t%s\t%s\t%s\n' "direct ${0##*/} $*" "TAG=${TAG-absent}" "RESULTATS=${RESULTATS-absent}" "ACCORD=${ACCORD-absent}" "DISTRO=${DISTRO-absent}" >> "$BANC_APPELS"
exit 0
EOF
done
chmod 0755 "$B/bin/mise" "$BR/06-deb-sbuild/rejeu-entrees.sh" "$BR/07a-sbom-grype/vex-openbao.sh" "$BR/08-trust-plane/entrees-hote.sh"

cas() { # nom variables… : copie de rejeu.sh sous un environnement vide (env -i), appels dans $B/<nom>.appels, sortie dans .out
  local c=$1; shift
  : > "$B/$c.appels"
  env -i HOME="$B/home" PATH="$B/bin:/usr/bin:/bin" BANC_APPELS="$B/$c.appels" RESEAU=cilium "$@" \
    bash "$BR/08-trust-plane/rejeu.sh" "banc-$c" > "$B/$c.out" 2>&1
  echo $? > "$B/$c.rc"
  sleep 1   # sortie de la substitution de processus (tee) de rejeu.sh
  sed -i "s#$BR/08-trust-plane/\.\./#B/#g; s#$BR/#B/#g" "$B/$c.appels"
  echo "## cas $c : code $(cat "$B/$c.rc"), $(wc -l < "$B/$c.appels") appels"
}
etapes() { awk -F'\t' '$1 ~ /rejeu-bloc\.sh / {sub(/.*rejeu-bloc\.sh /, "", $1); print $1}' "$B/$1.appels" | paste -sd' ' -; }
rang() { grep -n -F -m1 -- "$2" "$B/$1.appels" | cut -d: -f1; }
avant() { local a b; a=$(rang "$1" "$2"); b=$(rang "$1" "$3"); [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] && echo oui || echo "non ($a, $b)"; }

echo "## Z  entrées"
egal "Z1 copie égale au dépôt, dépôt égal à HEAD" \
  "$(cmp -s "$SRC" "$BR/08-trust-plane/rejeu.sh" && echo égale || echo différente) $(git -C "$RACINE" status --porcelain -- poc/bricks/08-trust-plane/rejeu.sh | wc -l)" "égale 0"
egal "Z2 shellcheck -S warning de rejeu.sh : lignes" "$(shellcheck -S warning "$SRC" 2>&1 | wc -l)" 0
E=$(sed -n '/^E="/,/"$/p' "$RACINE/poc/bricks/07d-deb-go126/rejeu-bloc.sh" | tr -d '"' | sed 's/^E=//' | tr -s ' \n' '  ' | sed 's/ *$//')
egal "Z3 liste E de rejeu-bloc.sh : étapes" "$(wc -w <<< "$E")" 28
E09="lien_cle lien_acces openpgp_prealables openpgp_signer signes_construire signes_publier signes_attester signes_verifier"
E_BASE=${E% "$E09"}   # passage 2 : étapes appelées sans REJOUER_09
egal "Z4 liste E : les 8 étapes de la 09 en fin" "$(wc -w <<< "$E_BASE")" 20
E_SANS=${E_BASE% pousser_vsa lire_vsa porte}

echo "## N  nominal : RKE2, Cilium, POUSSER_VSA=1, TAG_05=t5, TAG_07D=t7, ACCORD"
cas n DISTRO=rke2 POUSSER_VSA=1 TAG_05=t5 TAG_07D=t7 ACCORD=banc
egal "N1 code" "$(cat "$B/n.rc")" 0
egal "N2 étapes du script frère, dans l'ordre" "$(etapes n)" "$E_BASE"
egal "N3 appels du script frère avec TAG=t7, ACCORD=banc, DISTRO=rke2" \
  "$(awk -F'\t' '$1 ~ /rejeu-bloc\.sh / && $2 == "TAG=t7" && $4 == "ACCORD=banc" && $5 == "DISTRO=rke2"' "$B/n.appels" | wc -l)/$(grep -c 'rejeu-bloc\.sh ' "$B/n.appels")" 20/20
egal "N4 garder avant entree (07d), entree avant le démontage" \
  "$(avant n 'rejeu-entrees.sh garder' 'rejeu-bloc.sh entree') $(avant n 'rejeu-bloc.sh entree' 'confiance:vm -- detruire')" "oui oui"
egal "N5 entree de M5b avant le démontage, RESULTATS de la 05" \
  "$(avant n 'm5b-rejeu.sh entree' 'confiance:vm -- detruire') $(grep -F 'm5b-rejeu.sh entree' "$B/n.appels" | cut -f3)" \
  "oui RESULTATS=B/05-rpm-mock/resultats"
egal "N6 appels de M5b avec RESULTATS de la 05" \
  "$(grep -E 'm5b-(rejeu|republier)\.sh ' "$B/n.appels" | awk -F'\t' '$3 == "RESULTATS=B/05-rpm-mock/resultats"' | wc -l)/$(grep -c -E 'm5b-(rejeu|republier)\.sh ' "$B/n.appels")" 9/9
egal "N7 appels de s4a.sh à s4d.sh (B3, B6) et leur RESULTATS" \
  "$(grep -E '/s4[a-d]\.sh ' "$B/n.appels" | awk -F'\t' '{sub(/.*06-deb-sbuild\//, "", $1); print $1 "|" $3}' | paste -sd' ' -)" \
  "s4b.sh taches_sources sources|RESULTATS=B/07d-deb-go126/resultats/rejeu-bloc-t7 s4a.sh reseau|RESULTATS=B/07d-deb-go126/resultats/rejeu-bloc-t7 s4d.sh reseau|RESULTATS=B/07d-deb-go126/resultats/rejeu-bloc-t7"
egal "N8 appels de s4c.sh, s4d3.sh, s6a.sh, s6b.sh" "$(grep -c -E '/(s4c|s4d3|s6a|s6b)\.sh' "$B/n.appels")" 0
egal "N9 appels avec RESULTATS (B3, B6, M5b seulement)" "$(awk -F'\t' '$3 != "RESULTATS=absent"' "$B/n.appels" | wc -l)" 12
egal "N10 entrees-scan pose entre scan_fraicheur et scan_grafana" \
  "$(avant n 'rejeu-bloc.sh scan_fraicheur' 'entrees-scan.sh pose') $(avant n 'entrees-scan.sh pose' 'rejeu-bloc.sh scan_grafana')" "oui oui"
egal "N11 suite de s4b.sh à reseau (07d)" \
  "$(awk -F'\t' '/s4b\.sh taches_sources/ {p = 1} p {sub(/.*\//, "", $1); print $1} /rejeu-bloc\.sh reseau/ {p = 0}' "$B/n.appels" | paste -sd'|' -)" \
  "s4b.sh taches_sources sources|rejeu-bloc.sh sources|s4a.sh reseau|s4d.sh reseau|rejeu-bloc.sh reseau"
egal "N12 fin atteinte, aucun message de S6 de la 06" \
  "$(grep -c '^## durée totale' "$B/n.out") $(grep -c '## 06 s6b\|06 s4d3 porte' "$B/n.out")" "1 0"
egal "N13 ligne de saut de la 09 (REJOUER_09 absent)" "$(grep -c '^## 09 (clé lien, OpenPGP, signes/\*\*) : sautée' "$B/n.out")" 1

echo "## R9  nominal avec REJOUER_09=1 (passage 2)"
cas r9 DISTRO=rke2 POUSSER_VSA=1 REJOUER_09=1 TAG_05=t5 TAG_07D=t7 ACCORD=banc
egal "R9-1 code" "$(cat "$B/r9.rc")" 0
egal "R9-2 étapes du script frère, dans l'ordre (liste E entière)" "$(etapes r9)" "$E"
egal "R9-3 appels du script frère avec TAG=t7, ACCORD=banc, DISTRO=rke2" \
  "$(awk -F'\t' '$1 ~ /rejeu-bloc\.sh / && $2 == "TAG=t7" && $4 == "ACCORD=banc" && $5 == "DISTRO=rke2"' "$B/r9.appels" | wc -l)/$(grep -c 'rejeu-bloc\.sh ' "$B/r9.appels")" 28/28
egal "R9-4 la 09 après porte, avant M5b" \
  "$(avant r9 'rejeu-bloc.sh porte' 'rejeu-bloc.sh lien_cle') $(avant r9 'rejeu-bloc.sh signes_verifier' 'm5b-rejeu.sh signature')" "oui oui"
egal "R9-5 ligne de saut absente, fin atteinte" "$(grep -c '^## 09 .* sautée' "$B/r9.out") $(grep -c '^## durée totale' "$B/r9.out")" "0 1"

echo "## S  sans POUSSER_VSA ni TAG_05"
cas s DISTRO=rke2 TAG_07D=t7 ACCORD=banc
egal "S1 code" "$(cat "$B/s.rc")" 0
egal "S2 étapes du script frère, dans l'ordre" "$(etapes s)" "$E_SANS"
egal "S3 message des étapes sautées" "$(grep -c '^## 07d pousser_vsa, lire_vsa et porte : sautées' "$B/s.out")" 1
egal "S4 appels de M5b" "$(grep -c -E 'm5b-(rejeu|republier)\.sh ' "$B/s.appels")" 0
egal "S5 ligne de saut de la 09" "$(grep -c '^## 09 (clé lien, OpenPGP, signes/\*\*) : sautée' "$B/s.out")" 1

echo "## T  RKE2 et Cilium sans TAG_07D"
cas t DISTRO=rke2 POUSSER_VSA=1 TAG_05=t5 ACCORD=banc
egal "T1 code" "$(cat "$B/t.rc")" 1
egal "T2 appels (aucun : ni garder, ni entree, ni démontage)" "$(wc -l < "$B/t.appels")" 0
egal "T3 message" "$(grep -c '^KO   TAG_07D absent' "$B/t.out")" 1

echo "## A  sans ACCORD"
cas a DISTRO=rke2 TAG_07D=t7
egal "A1 code" "$(cat "$B/a.rc")" 1
egal "A2 appels" "$(wc -l < "$B/a.appels")" 0
egal "A3 message" "$(grep -c '^KO   ACCORD absent' "$B/a.out")" 1

echo "## K  k3s"
cas k DISTRO=k3s TAG_07D=t7 ACCORD=banc
egal "K1 code avec TAG_07D" "$(cat "$B/k.rc")" 1
egal "K2 appels avec TAG_07D" "$(wc -l < "$B/k.appels")" 0
egal "K3 message" "$(grep -c '^KO   TAG_07D=t7 exige DISTRO=rke2' "$B/k.out")" 1
cas k3s DISTRO=k3s
egal "K4 code sans TAG_07D" "$(cat "$B/k3s.rc")" 0
egal "K5 appels du script frère sans TAG_07D" "$(grep -c 'rejeu-bloc\.sh ' "$B/k3s.appels")" 0
egal "K6 appels de rejeu-entrees.sh sans TAG_07D" "$(grep -c 'rejeu-entrees\.sh ' "$B/k3s.appels")" 0

echo "## E  entree du bloc 07d en échec"
cas e DISTRO=rke2 TAG_07D=t7 ACCORD=banc FAUX_ECHEC='rejeu-bloc.sh entree'
egal "E1 code" "$(cat "$B/e.rc")" 1
egal "E2 démontage appelé" "$(grep -c 'confiance:vm -- detruire' "$B/e.appels")" 0
egal "E3 message" "$(grep -c '^KO   entree du bloc 07d (TAG_07D=t7)' "$B/e.out")" 1

echo "## D  reprise à « 07d (scan_periodique) »"
cas d DISTRO=rke2 POUSSER_VSA=1 TAG_07D=t8 ACCORD=banc 'DEPUIS=07d (scan_periodique)'
egal "D1 code" "$(cat "$B/d.rc")" 0
egal "D2 étapes du script frère" "$(etapes d)" "entree scan_periodique scan_fraicheur scan_grafana pousser_vsa lire_vsa porte"
egal "D3 démontage appelé" "$(grep -c 'confiance:vm -- detruire' "$B/d.appels")" 0
egal "D4 entrees-scan pose appelée" "$(grep -c 'entrees-scan\.sh pose' "$B/d.appels")" 1

echo "## appels du cas nominal (chemins du banc abrégés en B/)"
cut -f1-3 "$B/n.appels" | sed 's/^/  /'
find ~/.cache/supply-chain-poc/rejeu-go-amont/branchement-banc -delete
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "bilan : $n OK, $k KO"
[ "$k" = 0 ]
