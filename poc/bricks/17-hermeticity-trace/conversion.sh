#!/usr/bin/env bash
# Brique 17, voie 1 : conversion des événements de J9 en prédicat runtime-trace v0.2, par trace_predicat.py. Local, sur
# l'hôte, sans réseau ni accord ; rien n'est signé. Prédictions : resultats/conversion-predictions.md.
# Entrées (relevé de J9, gardé) : ~/.cache/supply-chain-poc/17/j9/{j9-tetragon.events,j9-tetragon.pod.json,sujet.txt}.
# Sorties : resultats/j9-predicat.json (prédicat non signé), resultats/j9-sujet.txt (sujet), resultats/conversion.log.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/17-hermeticity-trace/conversion.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/17/j9
W=$HOME/.cache/supply-chain-poc/17/conversion
HOTE=https://supply-chain.example/poc/sc-build/kata-essai      # proposé, non décidé
TYPE=https://supply-chain.example/runtime-trace/essai/v1       # proposé, non décidé
SUJET_SHA=3c1d9f283e15e2b8bcc9759adb34523f412e2d8ca78e9c173d4bb514d95e6549   # J9, S8
EVENEMENTS_SHA=c4fd71ef50bd6568f35396ad07ef1846f7d496162aa2a4784ba401a58b111dc9   # J9

chrono() { printf '%s\t%s\t%s\n' "$1" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${2:-}" >> "$R/chrono.tsv"; }
masque() { sed -u -e "s#$HOME#~#g" -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]' -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }
verdict() { if eval "$2"; then echo "OK   $1"; else echo "KO   $1"; KO=1; fi; }

principal() {
  local p=$W/predicat-1.json q=$W/predicat-2.json sha
  KO=0
  mkdir -p "$W"
  echo "entrées : événements sha256 $(sha256sum < "$T/j9-tetragon.events" | cut -c1-64), sujet sha256 $(sha256sum < "$T/sujet.txt" | cut -c1-64)"
  verdict "événements égaux à ceux de J9" '[ "$(sha256sum < "$T/j9-tetragon.events" | cut -c1-64)" = "$EVENEMENTS_SHA" ]'
  sha=$(sed -n 's/^sha256 du texte de la politique : \([0-9a-f]\{64\}\)$/\1/p' "$R/j9-mesure.log")
  echo "politique : sha256 ${sha:-absent} (journal de mesure de J9)"
  for f in "$p" "$q"; do
    python3 -I "$here/trace_predicat.py" "$T/j9-tetragon.events" "$T/j9-tetragon.pod.json" temoin j9-connect "$sha" "$HOTE" "$TYPE" > "$f" \
      || { echo "KO   convertisseur : code $?"; return 1; }
  done
  echo "prédicat : $(wc -c < "$p") octets, sha256 $(sha256sum < "$p" | cut -c1-64)"
  verdict "C7 deux passages, mêmes octets" 'cmp -s "$p" "$q"'
  verdict "C1 sept champs requis et deux listes non vides" "jq -e '(.monitor.type | length > 0) and (.monitoredProcess.hostID | length > 0) and (.monitoredProcess.type | length > 0) and (.monitoredProcess.event | length > 0) and (.monitorLog.process | length > 0) and (.monitorLog.network | length > 0)' \"$p\" > /dev/null"
  echo "C2 exécutions gardées : $(jq '.monitorLog.process | length' "$p") ; par binaire : $(jq -r '.monitorLog.process[].processBinary' "$p" | sort | uniq -c | awk '{printf "%s %s ; ", $2, $1}')"
  echo "   connexions gardées : $(jq '.monitorLog.network | length' "$p") ; filtre : $(jq -c '.metadata["https://supply-chain.example/runtime-trace/filtre/v1"]' "$p")"
  verdict "C2 15 à 19 exécutions, 2 connexions" "jq -e '(.monitorLog.process | length) as \$n | \$n >= 15 and \$n <= 19 and (.monitorLog.network | length) == 2' \"$p\" > /dev/null"
  echo "C3 parents gardés : $(jq '[.monitorLog.process[] | select(.parent.execId)] | length' "$p") ; non observés : $(jq '[.monitorLog.process[] | select(.parent.statut)] | length' "$p")"
  jq -r '.monitorLog.process[] | select(.parent.execId) | "    \(.processBinary) \(.arguments | .[0:24]) ← \(.parent.binary) (PID \(.parent.pid))"' "$p"
  verdict "C3 8 parents gardés, tous /bin/sh" "jq -e '[.monitorLog.process[] | select(.parent.execId)] | length == 8 and all(.parent.binary == \"/bin/sh\")' \"$p\" > /dev/null"
  verdict "C3 marqueur A, nc A et shell fils sans parent gardé" "jq -e '[.monitorLog.process[] | select((.arguments | startswith(\"echo J9A\")) or (.processBinary == \"/bin/sh\"))] | length == 2 and all(.parent.statut == \"non observé\")' \"$p\" > /dev/null"
  echo "C4 réseau : $(jq -c '[.monitorLog.network[] | {ip, port, protocol, binaire: .invokingProcess.processBinary // .invokingProcess.binary, parent: (.invokingProcess.parent.binary // .invokingProcess.parent.statut)}]' "$p")"
  verdict "C4 deux entrées 127.0.0.1:9 tcp" "jq -e '.monitorLog.network | length == 2 and all(.ip == \"127.0.0.1\" and .port == 9 and .protocol == \"tcp\" and .invokingProcess.binary == \"/bin/busybox\")' \"$p\" > /dev/null"
  echo "C5 métadonnées : $(jq -c '{buildStartedOn: .metadata.buildStartedOn, buildFinishedOn: .metadata.buildFinishedOn}' "$p")"
  verdict "C5 heures du témoin et 52 événements vus" "jq -e '.metadata.buildStartedOn == \"2026-12-04T11:14:51Z\" and .metadata.buildFinishedOn == \"2026-12-04T11:14:56Z\" and .metadata[\"https://supply-chain.example/runtime-trace/filtre/v1\"].evenementsVus == 52' \"$p\" > /dev/null"
  echo "C6 configSource : $(jq -c '.monitor.configSource' "$p")"
  verdict "C6 nom j9-connect et sha256 du journal" "jq -e --arg s \"$sha\" '.monitor.configSource == {name: \"j9-connect\", digest: {sha256: \$s}}' \"$p\" > /dev/null"
  echo "monitoredProcess : $(jq -c '.monitoredProcess' "$p")"
  cp "$p" "$R/j9-predicat.json" && cp "$T/sujet.txt" "$R/j9-sujet.txt"
  verdict "C8 sujet archivé, sha256 de J9" '[ "$(sha256sum < "$R/j9-sujet.txt" | cut -c1-64)" = "$SUJET_SHA" ]'
  find "$W" -type f -delete && find "$W" -type d -empty -delete
  echo "dossier de travail effacé : $([ -e "$W" ] && echo non || echo oui) ; sorties : resultats/j9-predicat.json, resultats/j9-sujet.txt"
  return $KO
}

chrono "17 conversion"
{ echo "# conversion.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; principal; echo "code $?" > "$HOME/.cache/supply-chain-poc/17/conversion.rc"; } 2>&1 | masque | tee "$R/conversion.log"
rc=$(sed 's/code //' "$HOME/.cache/supply-chain-poc/17/conversion.rc"); find "$HOME/.cache/supply-chain-poc/17/conversion.rc" -delete
echo "# fin (code $rc), $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/conversion.log"
chrono "17 conversion faite" "code $rc"
exit "$rc"
