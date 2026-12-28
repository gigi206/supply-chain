#!/usr/bin/env bash
# Répétition de pose_liste.sh sans cluster (cadrage-pose-liste.md, R-1 à R-18) : le vrai script, un faux kubectl. Aucun réseau, aucun secret lu.
# Usage (racine du worktree) : mise exec -- bash poc/benchmarks/remplacant-go/banc/pose_liste_banc.sh
set -uo pipefail
export LC_ALL=C; export KUBECONFIG=/dev/null; export DISTRO=rke2
ici=$(cd "$(dirname "$0")" && pwd); C=$HOME/.cache/supply-chain-argo-l3/remplacant-go; Q=$HOME/.cache/supply-chain-poc/16/q-pose; E=$C/publication-reel
B=$C/pose-liste-banc; [ ! -e "$B" ] || { echo "KO   dossier de banc existant : $B" >&2; exit 1; }
PR=claude/focused-fermi-ul5y20; D8=poc/bricks/08-trust-plane/politique/porte; N=0; KO=0
egal() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; KO=$((KO + 1)); fi; }
preparer() { # cas : cluster factice neuf, avec l'ancienne liste
  F=$B/$1; mkdir -p "$F/bin" "$F/vrais" "$F/journaux" "$F/travail"; cp "$ici/pose_liste_kubectl.py" "$F/bin/kubectl"; chmod 0755 "$F/bin/kubectl"; echo "$1" > "$F/cas"; : > "$F/appels"
  for x in log:json horodatage:horodatage vsa:vsa scan-verifier:scan-verifier scan:scan; do cp "$Q"/porte-16-q-apres-trixie-114711."${x%:*}" "$F/vrais/deb.${x#*:}"; cp "$Q"/porte-16-q-apres-bookworm-114719."${x%:*}" "$F/vrais/sans-vsa.${x#*:}"; done
  jq -c . "$E"/ec-builds-essai-closure-deb-*-service.json > "$F/vrais/essai-avant.json"; jq -c . "$E"/ec-builds-essai-closure-deb-*-corrigee.json > "$F/vrais/essai-apres.json"
  git show "dbe91b51:$D8/taches.yml" > "$F/avant.yml"; for x in policy.yaml porte.rego; do git show "$PR:$D8/$x" > "$F/$x"; done
  jq -n --rawfile t "$F/avant.yml" --rawfile p "$F/policy.yaml" --rawfile r "$F/porte.rego" '{data: {"taches.yml": $t, "policy.yaml": $p, "porte.rego": $r}}' > "$F/cm.json"; }
jouer() { PATH="$F/bin:$PATH" FAUX=$F ACCORD=${ACC-répétition} bash "$ici/pose_liste.sh" "$@" > "$F/sortie-$1" 2>&1; echo $?; }
liste() { jq -j '.data["taches.yml"]' "$F/cm.json" | sha256sum | cut -c1-8; }
motif() { grep -h '^KO' "$F/journaux/pose-liste-$1.txt" "$F/sortie-$1" 2> /dev/null | head -1 | grep -c -- "$2" || true; }   # l'arrêt vient-il du contrôle visé ?
motif_sortie() { tail -1 "$F/sortie-$1" | grep -c -- "$2" || true; }
dit() { grep -c -- "$2" "$F/journaux/pose-liste-$1.txt" || true; }
bilan() { echo "code $1, liste $(liste), patchs $(grep '^patch cm' "$F/appels" | grep -vc dry-run || true)"; }
A=f09d666e; Z=1dbe9f5b
echo "# pose_liste_banc.sh, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
preparer conforme;            egal "R-1 témoin" "$(bilan "$(jouer temoin)")" "code 0, liste $A, patchs 0"; egal "R-1 pose" "$(bilan "$(jouer pose)")" "code 0, liste $Z, patchs 1"
                              egal "R-1 lignes KO ou ÉCART, deux étapes" "$(cat "$F"/journaux/* | grep -cE '^(KO|ÉCART)')" 0; egal "R-2 étape retour" "$(bilan "$(jouer retour)")" "code 0, liste $A, patchs 2"
                              egal "R-2 journal existant : refus" "$(bilan "$(jouer pose)"), $(motif_sortie pose 'journal existant')" "code 1, liste $A, patchs 2, 1"
preparer sans-accord;         ACC=""; egal "R-3 sans accord nommé" "$(bilan "$(jouer temoin)"), $(motif temoin 'accord nommé absent')" "code 1, liste $A, patchs 0, 1"; unset ACC
preparer autre-liste;         jq '.data["taches.yml"] += "#\n"' "$F/cm.json" > "$F/x" && mv "$F/x" "$F/cm.json"; egal "R-4 cluster avec une autre liste, témoin" "$(bilan "$(jouer temoin)" | sed 's/liste [0-9a-f]*, //'), $(motif temoin 'PL-1 liste du cluster')" "code 1, patchs 0, 1"
preparer run-en-cours;        egal "R-5 construction en cours" "$(bilan "$(jouer temoin)"), $(motif temoin 'PipelineRuns en cours')" "code 1, liste $A, patchs 0, 1"
preparer job-en-cours;        egal "R-5 jugement en cours" "$(bilan "$(jouer temoin)"), $(motif temoin 'Jobs en cours')" "code 1, liste $A, patchs 0, 1"
preparer closure-deja-admise; egal "R-6 témoin négatif qui n'en est pas un" "$(bilan "$(jouer temoin)"), $(motif temoin 'PL-3 deb de closure')" "code 1, liste $A, patchs 0, 1"; egal "R-6 pose ensuite" "$(bilan "$(jouer pose)"), $(motif pose 'témoins complets')" "code 1, liste $A, patchs 0, 1"
for k in "deb-refuse|R-7|PL-5 deb en service" "image-refusee|R-8|PL-5 image en service" "sans-verdict|R-9|aucun verdict"; do IFS='|' read -r nom r m <<< "$k"; preparer "$nom"; jouer temoin > /dev/null; egal "$r $nom : retour automatique" "$(bilan "$(jouer pose)"), $(dit pose '^RETOUR fait'), $(motif pose "$m")" "code 1, liste $A, patchs 2, 1, 1"; done
preparer patch-refuse;        jouer temoin > /dev/null; egal "R-10 patch refusé par l'API" "$(bilan "$(jouer pose)"), $(dit pose 'déjà en place')" "code 1, liste $A, patchs 1, 1"
preparer course;              jouer temoin > /dev/null; egal "R-11 liste changée entre la lecture et le patch : ni écrasée, ni « reposée »" "$(bilan "$(jouer pose)" | sed 's/liste [0-9a-f]*, //'), $(dit pose 'liste inconnue'), $(jq -r '.data["taches.yml"]' "$F/cm.json" | grep -c "quelqu'un d'autre")" "code 1, patchs 1, 1, 1"
preparer autre-cle;           jouer temoin > /dev/null; egal "R-12 autre clé modifiée pendant la pose : liste reposée, clé signalée" "$(bilan "$(jouer pose)"), $(dit pose '^KO   autres clés')" "code 1, liste $A, patchs 2, 1"
preparer closure-refusee;     jouer temoin > /dev/null; egal "R-13 closure encore refusée : consigné, liste laissée" "$(bilan "$(jouer pose)"), $(dit pose '^ÉCART PL-6')" "code 1, liste $Z, patchs 1, 2"   # deux mesures PL-6 : le refus, et la règle absente des succès
preparer vsa-change;          jouer temoin > /dev/null; egal "R-14 VSA différente après la pose : consigné, liste laissée" "$(bilan "$(jouer pose)"), $(dit pose '^ÉCART PL-5')" "code 1, liste $Z, patchs 1, 2"
preparer perime;              jouer temoin > /dev/null; echo $(($(date -u +%s) - 7300)) > "$F/travail/temoin.ok"; egal "R-15 témoins de plus de deux heures" "$(bilan "$(jouer pose)"), $(motif pose 'témoins complets')" "code 1, liste $A, patchs 0, 1"
preparer temoin-rejoue;       jouer temoin > /dev/null; mv "$F/journaux/pose-liste-temoin.txt" "$F/passage1"; echo closure-deja-admise > "$F/cas"; jouer temoin > /dev/null; echo temoin-rejoue > "$F/cas"
                              egal "R-16 témoin rejoué et refusé : l'ancien ne sert plus" "$(bilan "$(jouer pose)"), $(motif pose 'témoins complets')" "code 1, liste $A, patchs 0, 1"
preparer blanc-sans-test;     egal "R-17 API qui ignorerait le test du patch" "$(bilan "$(jouer temoin)"), $(motif temoin 'malgré un test faux')" "code 1, liste $A, patchs 0, 1"
preparer deja-posee;          egal "R-18 essai seul, ancienne liste : arrêt" "$(bilan "$(jouer essai)"), $(motif essai 'référence 6a97118d')" "code 1, liste $A, patchs 0, 1"
                              rm "$F/journaux/pose-liste-essai.txt"; git show "4d10f2b7:$D8/taches.yml" > "$F/z.yml"; jq --rawfile t "$F/z.yml" '.data["taches.yml"] = $t' "$F/cm.json" > "$F/x" && mv "$F/x" "$F/cm.json"; egal "R-18 essai seul, closure déjà posée" "$(bilan "$(jouer essai)"), $(dit essai '^OK   PL-[67]')" "code 0, liste $Z, patchs 0, 3"
egal "appels non prévus par le faux kubectl" "$(cat "$B"/*/sortie-* | grep -c 'appel non prévu')" 0
if [ "$KO" = 0 ]; then sed 's/^/     | /' "$B/conforme/journaux/pose-liste-temoin.txt" "$B/conforme/journaux/pose-liste-pose.txt" | cut -c1-240; find "${B:?}" -delete; else echo "dossier gardé : $B"; fi
echo "# fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ]
