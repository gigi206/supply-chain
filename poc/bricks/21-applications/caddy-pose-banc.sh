#!/usr/bin/env bash
# Brique 21, étape D : répétition de caddy-pose.sh sans cluster (faux kubectl caddy-pose-kubectl.py ; dérivé de u24-q-pose-banc.sh, 16). Hôte seul, sans réseau.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-pose-banc.sh   (journal resultats/caddy-pose-banc.log)
# Ne prouve ni les droits réels, ni le Job réel, ni Zot, ni les signatures, ni Loki.
set -uo pipefail
export LC_ALL=C
h=$PWD/poc/bricks/21-applications; P08=poc/bricks/08-trust-plane/politique/porte
LOG=$h/resultats/caddy-pose-banc${PASSAGE:+-passage$PASSAGE}.log
B=$HOME/.cache/supply-chain-poc/21/caddy-pose-banc
[ ! -e "$LOG" ] && [ ! -e "$B" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
N=0; KO=0
egal() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; KO=$((KO + 1)); fi; }
preparer() { # cas : ConfigMap d'avant = liste de 9fd27fcb, autres clés du dépôt
  F=$B/$1; mkdir -p "$F/bin"; echo "$1" > "$F/cas"; : > "$F/patchs"
  cp "$h/caddy-pose-kubectl.py" "$F/bin/kubectl"; chmod 755 "$F/bin/kubectl"
  git show "9fd27fcb:$P08/taches.yml" > "$F/avant.yml"
  [ "$1" != autre-liste ] || echo '# x' >> "$F/avant.yml"
  jq -n --rawfile t "$F/avant.yml" --rawfile p $P08/policy.yaml --rawfile r $P08/porte.rego '{data: {"taches.yml": $t, "policy.yaml": $p, "porte.rego": $r}}' > "$F/cm.json"
}
jouer() { # étape : code de sortie ; la ligne Y-9 « avant » (empreinte des vraies autres clés) est neutralisée dans la copie jouée
  FAUX=$F PATH=$F/bin:$PATH ACCORD=répétition DISTRO=rke2 bash "$B/script/21-applications/caddy-pose.sh" "$1" > "$F/sortie-$1" 2>&1; echo $?
}
etat() { echo "liste $(jq -j '.data["taches.yml"]' "$F/cm.json" | sha256sum | cut -c1-8), patchs $(grep -c . "$F/patchs")"; }
A=2a44a9dd Z=$(git show "HEAD:$P08/taches.yml" | sha256sum | cut -c1-8)
echo "# caddy-pose-banc.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script jugé $(sha256sum < "$h/caddy-pose.sh" | cut -c1-16)"
# copie du script à côté de liens vers les briques qu'il lit ; une seule ligne changée : l'empreinte des autres clés (inconnue du faux)
mkdir -p "$B/script/21-applications"
for x in 08-trust-plane 03-deps-closure 16-matrice-complete; do ln -s "$PWD/poc/bricks/$x" "$B/script/$x"; done
ln -s "$h/resultats" "$B/script/21-applications/resultats"
sed '/Y-9 autres clés, avant/d' "$h/caddy-pose.sh" > "$B/script/21-applications/caddy-pose.sh"
egal "lignes retirées de la copie jouée" "$(diff "$h/caddy-pose.sh" "$B/script/21-applications/caddy-pose.sh" | grep -c '^<')" 1

preparer conforme;         egal "R-1 témoin" "$(jouer temoin), $(etat)" "0, liste $A, patchs 0"
                           egal "R-1 pose" "$(jouer pose), $(etat)" "0, liste $Z, patchs 1"
                           egal "R-2 second lancement refusé" "$(jouer pose), $(etat)" "1, liste $Z, patchs 1"
                           egal "R-3 retour à la main" "$(jouer retour), $(etat)" "0, liste $A, patchs 2"
preparer autre-liste;      egal "R-4 autre liste en place" "$(jouer temoin), $(grep -c '' "$F/patchs")" "1, 0"
preparer caddy-deja-admis; egal "R-5 témoin négatif déjà admis" "$(jouer temoin), $(etat)" "1, liste $A, patchs 0"
                           egal "R-6 pose sans témoin complet" "$(jouer pose), $(etat)" "1, liste $A, patchs 0"
preparer regression;       jouer temoin > /dev/null; egal "R-7 deb en service refusé après la pose : retour" "$(jouer pose), $(etat), $(grep -c '^RETOUR fait' "$F/sortie-pose")" "1, liste $A, patchs 2, 1"
preparer sans-verdict;     jouer temoin > /dev/null; egal "R-8 aucun verdict après la pose : retour" "$(jouer pose), $(etat), $(grep -c '^RETOUR fait' "$F/sortie-pose")" "1, liste $A, patchs 2, 1"
preparer patch-refuse;     jouer temoin > /dev/null; egal "R-9 patch refusé par l'API" "$(jouer pose), $(etat), $(grep -c 'rien à reposer' "$F/sortie-pose")" "1, liste $A, patchs 0, 1"
preparer autre-pose;       jouer temoin > /dev/null; x=$(jouer pose); egal "R-10 liste changée juste avant le patch : gardée, dite" "$x, $(grep -c . "$F/patchs"), $(grep -c '^KO   liste inconnue' "$F/sortie-pose")" "1, 0, 1"
preparer autre-cle;        jouer temoin > /dev/null; egal "R-11 autre clé modifiée : liste reposée, clé signalée" "$(jouer pose), $(etat), $(grep -c '^KO   autres clés' "$F/sortie-pose")" "1, liste $A, patchs 2, 1"
preparer caddy-refuse;     jouer temoin > /dev/null; egal "R-12 caddy encore refusé : consigné, liste laissée" "$(jouer pose), $(etat), $(grep -c '^ÉCART Y-11' "$F/sortie-pose")" "1, liste $Z, patchs 1, 2"
preparer conforme-2;       jouer temoin > /dev/null; echo 0000000000000000 > "$F/travail/apres.empreinte"
                           egal "R-13 liste du dépôt changée depuis les témoins : pose refusée" "$(jouer pose), $(etat), $(grep -c '^KO   liste de HEAD : celle des témoins' "$F/sortie-pose")" "1, liste $A, patchs 0, 1"
preparer conforme-4;       jouer temoin > /dev/null; jouer pose > /dev/null
sed -i 's#poc/bricks/21-applications/applications.py source caddy#poc/bricks/21-applications/applications.py source absente#' "$B/script/21-applications/caddy-pose.sh"
                           egal "R-15 déclaration refusée : le retour à la main marche quand même" "$(jouer retour), $(etat)" "0, liste $A, patchs 2"
preparer conforme-5;       egal "R-16 déclaration refusée : témoin arrêté" "$(jouer temoin), $(etat), $(grep -c '^KO   déclaration de caddy refusée' "$F/sortie-temoin")" "1, liste $A, patchs 0, 1"
sed -i 's#applications.py source absente#applications.py source caddy#' "$B/script/21-applications/caddy-pose.sh"
sed -i 's/^AJOUTEES=.*/AJOUTEES="37f0d395 3883ee29"/' "$B/script/21-applications/caddy-pose.sh"
preparer conforme-3;       egal "R-14 référence non prévue dans la liste du dépôt : arrêt" "$(jouer temoin), $(etat), $(grep -c '^KO   Y-2 références ajoutées' "$F/sortie-temoin")" "1, liste $A, patchs 0, 1"
egal "appels non prévus par le faux kubectl" "$(find "$B" -name imprevu | wc -l)" 0
if [ "$KO" = 0 ]; then sed 's/^/     | /' "$B/conforme/sortie-temoin" "$B/conforme/sortie-pose" | cut -c1-230; find "$HOME/.cache/supply-chain-poc/21/caddy-pose-banc" -delete; else echo "dossier gardé : $B"; fi
echo "# fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ]
