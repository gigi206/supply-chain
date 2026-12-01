#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Rejeu de zéro « go-amont » : banc hors ligne de fenetre_export (19b-journalisation/journalisation.sh), correction de l'arrêt
# du rejeu go-amont-1 à « 19b (L4) » (HTTP 400 de Loki sur une fenêtre de 736 h, au-delà de max_query_length, 721 h par défaut).
# Hôte seul : la fonction est extraite du script par texte et appelée avec des heures fixes ; ni cluster, ni Loki, ni VM.
set -euo pipefail
export LC_ALL=C TZ=UTC
racine=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
J=$racine/poc/bricks/19b-journalisation/journalisation.sh
ok=0 ko=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; ok=$((ok + 1)); else echo "KO   $1 : $2 (attendu : $3)"; ko=$((ko + 1)); fi; }
s() { date -u -d "$1" +%s; }
h() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
echo "# rejeu-go-amont-l4-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$racine" rev-parse --short=8 HEAD)"
egal "A1 journalisation.sh : syntaxe" "$(bash -n "$J" && echo OK)" OK
egal "A2 fonction fenetre_export définie une fois" "$(grep -c '^fenetre_export() {' "$J")" 1
egal "A3 date fixe hors de fenetre_export" "$(awk '/^fenetre_export\(\) \{/{f=1} f&&/^}/{f=0; next} !f' "$J" | grep -c '2026-11-01T00:00:00Z' || true)" 0
f=$(mktemp)
awk '/^fenetre_export\(\) \{/{f=1} f{print} f&&/^}/{exit}' "$J" > "$f"
# shellcheck disable=SC1090  # fonction extraite à l'exécution
. "$f"; rm -f "$f"
S0=$(s 2026-11-01T00:00:00Z)
egal "B1 23/11 22:00Z (rejeu un-trait-1) : début du schéma" "$(h "$(fenetre_export "$(s 2026-11-23T22:00:00Z)")")" 2026-11-01T00:00:00Z
egal "B2 01/12 00:00Z (720 h pile) : début du schéma" "$(h "$(fenetre_export "$(s 2026-12-01T00:00:00Z)")")" 2026-11-01T00:00:00Z
egal "B3 01/12 16:08:34Z (arrêt de go-amont-1) : maintenant - 720 h" "$(h "$(fenetre_export "$(s 2026-12-01T16:08:34Z)")")" 2026-11-01T16:08:34Z
n=$(s 2026-12-01T16:08:34Z)
egal "C1 fenêtre corrigée à l'arrêt, en heures (<= 721)" "$(( (n - $(fenetre_export "$n")) / 3600 ))" 720
egal "C2 ancienne fenêtre à l'arrêt, en secondes (> 721 h = 2595600 s)" "$(( n - S0 ))" 2650114
n=$(s 2027-06-01T12:00:00Z)
egal "C3 dans six mois : fenêtre de 720 h" "$(( (n - $(fenetre_export "$n")) / 3600 ))" 720
echo "bilan : $ok OK, $ko KO"
[ "$ko" = 0 ]
