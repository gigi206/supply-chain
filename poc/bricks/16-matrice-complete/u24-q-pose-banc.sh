#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, Q : répétition de u24-q-pose.sh sans cluster (faux kubectl u24-q-pose-kubectl.py). Hôte seul, sans réseau.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-q-pose-banc.sh   (journal resultats/u24-q-pose-banc.log)
# Ne prouve ni les droits réels, ni le Job réel, ni Zot, ni les signatures, ni Loki.
set -uo pipefail
export LC_ALL=C
h=$PWD/poc/bricks/16-matrice-complete; P08=poc/bricks/08-trust-plane/politique/porte
LOG=$h/resultats/u24-q-pose-banc${PASSAGE:+-passage$PASSAGE}.log
B=$HOME/.cache/supply-chain-poc/16/u24-q-pose-banc
[ ! -e "$LOG" ] && [ ! -e "$B" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
N=0; KO=0
egal() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; KO=$((KO + 1)); fi; }
preparer() { # cas : ConfigMap d'avant = liste de 4d10f2b7, autres clés du dépôt
  F=$B/$1; mkdir -p "$F/bin"; echo "$1" > "$F/cas"; : > "$F/patchs"
  cp "$h/u24-q-pose-kubectl.py" "$F/bin/kubectl"; chmod 755 "$F/bin/kubectl"
  git show "4d10f2b7:$P08/taches.yml" > "$F/avant.yml"
  [ "$1" != autre-liste ] || echo '# x' >> "$F/avant.yml"
  jq -n --rawfile t "$F/avant.yml" --rawfile p $P08/policy.yaml --rawfile r $P08/porte.rego '{data: {"taches.yml": $t, "policy.yaml": $p, "porte.rego": $r}}' > "$F/cm.json"
}
jouer() { # étape : code de sortie ; la ligne QS-9 « avant » (empreinte des vraies autres clés) est neutralisée dans la copie jouée
  FAUX=$F PATH=$F/bin:$PATH ACCORD=répétition DISTRO=rke2 bash "$B/script/16-matrice-complete/u24-q-pose.sh" "$1" > "$F/sortie-$1" 2>&1; echo $?
}
etat() { echo "liste $(jq -j '.data["taches.yml"]' "$F/cm.json" | sha256sum | cut -c1-8), patchs $(grep -c . "$F/patchs")"; }
A=1dbe9f5b Z=2a44a9dd
echo "# u24-q-pose-banc.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script jugé $(sha256sum < "$h/u24-q-pose.sh" | cut -c1-16)"
# copie du script à côté de liens vers les briques qu'il lit ; une seule ligne changée : l'empreinte des autres clés (inconnue du faux)
mkdir -p "$B/script/16-matrice-complete"
for x in 08-trust-plane 03-deps-closure; do ln -s "$PWD/poc/bricks/$x" "$B/script/$x"; done
ln -s "$h/auto-amorcage" "$B/script/16-matrice-complete/auto-amorcage"; ln -s "$h/resultats" "$B/script/16-matrice-complete/resultats"
sed '/QS-9 autres clés, avant/d' "$h/u24-q-pose.sh" > "$B/script/16-matrice-complete/u24-q-pose.sh"
egal "lignes retirées de la copie jouée" "$(diff "$h/u24-q-pose.sh" "$B/script/16-matrice-complete/u24-q-pose.sh" | grep -c '^<')" 1

preparer conforme;         egal "R-1 témoin" "$(jouer temoin), $(etat)" "0, liste $A, patchs 0"
                           egal "R-1 pose" "$(jouer pose), $(etat)" "0, liste $Z, patchs 1"
                           egal "R-2 second lancement refusé" "$(jouer pose), $(etat)" "1, liste $Z, patchs 1"
                           egal "R-3 retour à la main" "$(jouer retour), $(etat)" "0, liste $A, patchs 2"
preparer autre-liste;      egal "R-4 autre liste en place" "$(jouer temoin), $(grep -c '' "$F/patchs")" "1, 0"
preparer noble-deja-admis; egal "R-5 témoin négatif déjà admis" "$(jouer temoin), $(etat)" "1, liste $A, patchs 0"
                           egal "R-6 pose sans témoin complet" "$(jouer pose), $(etat)" "1, liste $A, patchs 0"
preparer regression;       jouer temoin > /dev/null; egal "R-7 deb en service refusé après la pose : retour" "$(jouer pose), $(etat), $(grep -c '^RETOUR fait' "$F/sortie-pose")" "1, liste $A, patchs 2, 1"
preparer sans-verdict;     jouer temoin > /dev/null; egal "R-8 aucun verdict après la pose : retour" "$(jouer pose), $(etat), $(grep -c '^RETOUR fait' "$F/sortie-pose")" "1, liste $A, patchs 2, 1"
preparer patch-refuse;     jouer temoin > /dev/null; egal "R-9 patch refusé par l'API" "$(jouer pose), $(etat), $(grep -c 'rien à reposer' "$F/sortie-pose")" "1, liste $A, patchs 0, 1"
preparer autre-pose;       jouer temoin > /dev/null; x=$(jouer pose); egal "R-10 liste changée juste avant le patch : gardée, dite" "$x, $(grep -c . "$F/patchs"), $(grep -c '^KO   liste inconnue' "$F/sortie-pose")" "1, 0, 1"
preparer autre-cle;        jouer temoin > /dev/null; egal "R-11 autre clé modifiée : liste reposée, clé signalée" "$(jouer pose), $(etat), $(grep -c '^KO   autres clés' "$F/sortie-pose")" "1, liste $A, patchs 2, 1"
preparer noble-refuse;     jouer temoin > /dev/null; egal "R-12 deb noble encore refusé : consigné, liste laissée" "$(jouer pose), $(etat), $(grep -c '^ÉCART QS-11' "$F/sortie-pose")" "1, liste $Z, patchs 1, 2"
egal "appels non prévus par le faux kubectl" "$(find "$B" -name imprevu | wc -l)" 0
if [ "$KO" = 0 ]; then sed 's/^/     | /' "$B/conforme/sortie-temoin" "$B/conforme/sortie-pose" | cut -c1-230; find "$HOME/.cache/supply-chain-poc/16/u24-q-pose-banc" -delete; else echo "dossier gardé : $B"; fi
echo "# fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ]
