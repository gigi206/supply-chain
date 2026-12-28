#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, RV : rejeu du deb noble 9a39e898 dans sc-replay et VSA. GÉNÉRÉ par u24-rv-copie.py depuis le script de
# rejeu de Debian 12 (remplacements listés dans resultats/u24-rv-copie.diff). Ne pas éditer à la main : modifier le générateur.
# Dessin et prédictions : resultats/u24-rv-dessin.md. Étapes, chacune sur accord nommé du propriétaire :
#   transporter, verifier, repetition, vsa_essai   session A (lectures anonymes de Zot et de Forgejo ; sudo dans la VM ; rien signé)
#   rebuild                             session B, sans délai minimal (dérogation) (virsh domif-setlink : lien coupé)
#   vsa, pousser_vsa, lire_vsa          session B, après la poussée git qui fige la politique
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/rejeu-u24.sh <étape>   (journal :
#   resultats/u24-rv-<étape>.log, refusé s'il existe ; adresses de Zot et de la VM masquées)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/u24-rv
# sujet et invocation lus dans le journal de D2, jamais recopiés
DEB_DIGEST=$(sed -n 's/^ *publiée : [^ ]*builds\/sample-app-ubuntu2404@\(sha256:[0-9a-f]\{64\}\) .*/\1/p' "$R/u24-d2-build.log")
INVOCATION=$(sed -n 's/^ *uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p' "$R/u24-d2-build.log")
[[ $DEB_DIGEST =~ ^sha256:[0-9a-f]{64}$ && $INVOCATION =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] \
  || { echo "REFUS : sujet ou invocation illisibles dans u24-d2-build.log" >&2; exit 1; }
DEB_SUJET=builds/sample-app-ubuntu2404@$DEB_DIGEST
ZOT=$(sed -n 's/^REG_HOTE=\([0-9.]*:[0-9]*\).*/\1/p' "$h/../08-trust-plane/commun.sh")   # Zot depuis l'hôte, lecture anonyme
VM_IP=$(sed -n 's/^VM_IP=//p' "$h/../10-independent-replay/replay.sh")
[[ $ZOT =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$ && $VM_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] \
  || { echo "REFUS : REG_HOTE (commun.sh de la 08) ou VM_IP (replay.sh de la 10) illisibles" >&2; exit 1; }
CA=$HOME/.cache/supply-chain-poc/10/ca-poc.crt                                  # copie publique de la CA du PoC (brique 10)
URL_TSA=http://timestamp-authority.tsa.svc.cluster.local:3000/api/v1/timestamp   # identifiant de la TSA (replay.sh de la 10)
R08=$h/../08-trust-plane/resultats                    # clé publique de Chains et chaîne de la TSA
VM=sc-replay
REG_NOM=sc-stockage.poc.test:5000                    # nom du registre dans la provenance (sujet), repris dans la VSA
TYPE_VSA=https://slsa.dev/verification_summary/v1
ATTENTE_HORS_LIGNE=${ATTENTE_HORS_LIGNE:-1200}       # secondes lien coupé ; le rebuild doit finir avant le rétablissement
SSH_DIR=$HOME/.cache/supply-chain-poc/10/ssh
SSH_OPTS=(-i "$SSH_DIR/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_DIR/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur() { ssh "${SSH_OPTS[@]}" "replay@$VM_IP" "$@"; }
vider() { # chemin littéral sous ~/.cache/supply-chain-poc/16/u24-rv seulement (jamais une variable vide ni un autre dossier)
  case $1 in "$HOME"/.cache/supply-chain-poc/16/u24-rv/?*) find "$1" -delete 2> /dev/null || true ;; *) echo "REFUS : vider $1" >&2; exit 1 ;; esac
}

v() { virsh -c qemu:///system "$@"; }

etape_transporter() { # SUR L'HÔTE, transport non fiable (modèle : etape_transporter de la 10, R3) : la VM vérifie tout
  local x=${T:?}/transport t n nom ref
  vider ~/.cache/supply-chain-poc/16/u24-rv/transport && mkdir -p "$x/layout" && chmod 0700 "$x"
  oc() { oras copy --from-ca-file "$CA" "$ZOT/$1" --to-oci-layout "$x/layout:$2" > /dev/null && echo "copié : $1 -> $2"; }
  oc "$DEB_SUJET" sujet
  oc "${DEB_SUJET%@*}:${DEB_DIGEST/:/-}.att" att
  n=0
  for t in $(oras repo tags --ca-file "$CA" "$ZOT/horodatage/bundles" | grep "^${DEB_DIGEST#sha256:}-"); do
    n=$((n + 1)); oc "horodatage/bundles:$t" "bundle-${t##*-}"
  done
  echo "bundles horodatés du deb : $n"
  # digests des entrées lus dans la provenance NON vérifiée de l'invocation retenue (transport seulement ; la VM vérifie)
  for t in $(oras manifest fetch --ca-file "$CA" "$ZOT/${DEB_SUJET%@*}:${DEB_DIGEST/:/-}.att" \
             | python3 -I -c 'import json,sys; print(" ".join(x["digest"] for x in json.load(sys.stdin)["layers"]))'); do
    oras blob fetch --ca-file "$CA" --output - "$ZOT/${DEB_SUJET%@*}@$t" | python3 -I -c '
import base64, json, sys
e = json.loads(base64.b64decode(json.load(sys.stdin)["payload"]))
if e["predicate"]["runDetails"]["metadata"].get("invocationId") != sys.argv[1]:
    sys.exit()
noms = {"tekton/tasks/construire-deb": "construire-deb", "tekton/tasks/preparer-deb": "preparer-deb",
        "builds/builders/sbuild-ubuntu2404": "sbuild-ubuntu2404", "plateforme/outils-prefetch": "outils-prefetch",
        "builds/fermetures/sample-app-ubuntu2404": "fermeture-deb", "builds/fermetures/sample-app-sources": "fermeture-sources",
        "entrees/sample-app/packaging-deb": "packaging"}
for d in e["predicate"]["buildDefinition"]["resolvedDependencies"]:
    u = d.get("uri", "").removeprefix("oci://").replace("sc-stockage.poc.test:5000/", "")
    if u in noms and "sha256" in d.get("digest", {}):
        print(noms[u], u + "@sha256:" + d["digest"]["sha256"])' "$INVOCATION" >> "$x/entrees.txt"
  done
  echo "entrées lues (non vérifiées) : $(wc -l < "$x/entrees.txt")"
  while read -r nom ref; do
    if [ "$nom" = sbuild-ubuntu2404 ]; then   # image de build : manifeste seul (le chroot est reconstruit dans le domaine)
      oras manifest fetch --ca-file "$CA" "$ZOT/$ref" > "$x/sbuild-ubuntu2404.manifeste.json" && echo "manifeste seul : $ref"
    else
      oc "$ref" "$nom"
    fi
  done < "$x/entrees.txt"
  vider ~/.cache/supply-chain-poc/16/u24-rv/transport/entrees.txt
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 git -c http.sslCAInfo="$CA" clone -q --mirror "https://${ZOT%:*}:3000/workspace/sample-app.git" "$x/git" < /dev/null
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$x/git" bundle create -q "$x/sample-app.bundle" --all < /dev/null && vider ~/.cache/supply-chain-poc/16/u24-rv/transport/git
  echo "bundle git : $(du -h "$x/sample-app.bundle" | cut -f1) (toutes les références)"
  cp "$R08/chains-cle-publique.pem" "$x/chains.pub"
  cp "$R08/tsa-chaine.pem" "$x/tsa-chaine.pem"
  cp "$h/rejeu-u24/verifier_deb.py" "$x/"
  ( cd "$x" && sha256sum chains.pub tsa-chaine.pem sample-app.bundle sbuild-ubuntu2404.manifeste.json verifier_deb.py \
      && tar -cf r3.tar layout chains.pub tsa-chaine.pem sample-app.bundle sbuild-ubuntu2404.manifeste.json verifier_deb.py )
  echo "archive transportée : $(du -h "$x/r3.tar" | cut -f1)"
  sur 'rm -rf -- /home/replay/u24rv/r3 && mkdir -m 0700 /home/replay/u24rv/r3'
  scp -q "${SSH_OPTS[@]}" "$x/r3.tar" "replay@$VM_IP:/home/replay/u24rv/r3/" < /dev/null
  sur 'cd /home/replay/u24rv/r3 && tar -xf r3.tar && rm r3.tar && du -sh /home/replay/u24rv/r3 | cut -f1 | sed "s/^/taille dans la VM : /"'
  vider ~/.cache/supply-chain-poc/16/u24-rv/transport
}

etape_verifier() { # DANS LA VM (verifier_deb.py, transporté ; son sha256 est journalisé)
  sur "cd /home/replay/u24rv/r3 && sha256sum verifier_deb.py && python3 -I verifier_deb.py '$DEB_SUJET' '$INVOCATION' '$URL_TSA' /home/replay/u24rv/noble-amd64-go-node.tar"
}

transporter_r4() { # rebuild_deb.sh (ou sa copie de répétition) copié dans ~/u24rv/r4 de la VM, vidé d'abord
  # en root (corrigé avant tout lancement, après b50b6ad) : go mod vendor laisse des modules en lecture seule, et un sbuild
  # interrompu des fichiers des subuid, que replay ne peut pas supprimer ; chemins littéraux
  sur 'sudo rm -rf --one-file-system -- /home/replay/u24rv/r4 /var/tmp/u24rv-r4 && mkdir -m 0700 /home/replay/u24rv/r4'
  scp -q "${SSH_OPTS[@]}" "$1" "replay@$VM_IP:/home/replay/u24rv/r4/rebuild_deb.sh" < /dev/null
  echo "rebuild_deb.sh transporté : sha256 local $(sha256sum < "$1" | cut -c1-64) ; dans la VM $(sur 'sha256sum < /home/replay/u24rv/r4/rebuild_deb.sh | cut -c1-64')"
}

etape_repetition() { # lien ÉTABLI, non comptée (comme la répétition de R4) : copie sans l'attente de 20 s ni le refus de porteuse
  local c=$T/rebuild-repetition.sh
  sed -e '/^sleep 20 /d' -e '/non coupé"; exit 1; }$/d' "$h/rejeu-u24/rebuild_deb.sh" > "$c"
  echo "## lignes retirées de rejeu-u24/rebuild_deb.sh"; { diff "$h/rejeu-u24/rebuild_deb.sh" "$c" || true; } | sed -n 's/^< /  /p'
  [ "$(diff "$h/rejeu-u24/rebuild_deb.sh" "$c" | grep -c '^[<>]')" = 2 ] || { echo "REFUS : copie inattendue"; exit 1; }
  transporter_r4 "$c"; vider ~/.cache/supply-chain-poc/16/u24-rv/rebuild-repetition.sh
  sur 'sudo systemd-run --unit=u24rv-repetition --collect --wait --property=Type=exec --uid=replay --gid=replay /bin/bash /home/replay/u24rv/r4/rebuild_deb.sh' 2>&1 | tail -4 || true
  echo "## résultat (écrit dans la VM)"; sur 'cat /home/replay/u24rv/r4/resultat.txt'
  echo "## journal (fin)"; sur 'tail -25 /home/replay/u24rv/r4/rebuild.log'
  # code 1 sauf verdict PASSED (corrigé avant tout lancement, après b50b6ad)
  sur "grep -qx 'verdict=PASSED' /home/replay/u24rv/r4/resultat.txt" && echo "bilan : PASSED (répétition, non comptée)" || { echo "bilan : pas de PASSED"; exit 1; }
}

etape_rebuild() { # lien COUPÉ (modèle : etape_rebuild de la 10, R4) ; sans délai minimal (dérogation du 28/12/2026, politique, section 3), mais après finishedOn
  local iface s0 s1 s2 e1 e2 coupe retabli fin fo ok=0
  fo=$(sur "sed -n 's/^finishedOn=//p' /home/replay/u24rv/r3/verifie.txt")
  [ -n "$fo" ] || { echo "REFUS : finishedOn absent de verifie.txt (étape verifier)"; exit 1; }
  if [ "$(date -u +%s)" -lt $(( $(date -u -d "$fo" +%s) )) ]; then
    echo "REFUS : fin du build postérieure à maintenant ($fo, provenance vérifiée)"; exit 1
  fi
  echo "## délai : $(( ($(date -u +%s) - $(date -u -d "$fo" +%s)) / 60 )) min depuis la fin du build ($fo)"
  transporter_r4 "$h/rejeu-u24/rebuild_deb.sh"
  iface=$(v domiflist "$VM" | awk '$3 == "supply-chain-replay" {print $1}')
  [ -n "$iface" ] || { echo "REFUS : interface de $VM sur supply-chain-replay introuvable"; exit 1; }
  echo "## interface de $VM côté hôte : $iface"
  echo "en cas d'arrêt de ce script lien coupé : virsh -c qemu:///system domif-setlink $VM $iface up"
  st() { v domifstat "$VM" "$iface" | awk '{printf "%s=%s ", $2, $3}'; }
  sortie() { v domifstat "$VM" "$iface" | awk '$2 ~ /^tx_(bytes|packets)$/ {printf "%s=%s ", $2, $3}'; }
  s0=$(st)
  sur 'sudo systemd-run --unit=u24rv-rebuild --collect --property=Type=exec --uid=replay --gid=replay /bin/bash /home/replay/u24rv/r4/rebuild_deb.sh' 2>&1 | tail -1
  # shellcheck disable=SC2064   # développement à la pose, voulu (la VM ne reste jamais coupée sans surveillance)
  trap "v domif-setlink '$VM' '$iface' up > /dev/null 2>&1 || true" EXIT
  v domif-setlink "$VM" "$iface" down > /dev/null
  coupe=$(date -u +%FT%TZ)
  s1=$(st); e1=$(sortie)
  echo "lien coupé à $coupe ($(v domif-getlink "$VM" "$iface" | awk '{print $NF}'))"
  echo "compteurs avant le lancement : $s0"
  echo "compteurs juste après la coupure : $s1"
  sleep "$ATTENTE_HORS_LIGNE"
  s2=$(st); e2=$(sortie)
  echo "compteurs juste avant le rétablissement ($ATTENTE_HORS_LIGNE s plus tard) : $s2"
  [ "$e1" = "$e2" ] && echo "OK   sortie de la VM inchangée pendant la coupure ($e2)" || { echo "KO   la VM a émis pendant la coupure : $e1 -> $e2"; ok=1; }
  v domif-setlink "$VM" "$iface" up > /dev/null
  retabli=$(date -u +%FT%TZ)
  echo "lien rétabli à $retabli"
  for _ in $(seq 60); do sur true 2> /dev/null && break; sleep 2; done
  echo "## sortie de rebuild_deb.sh : $(sur "sed -n 's/^sortie=//p' /home/replay/u24rv/r4/resultat.txt" || true)"
  echo "## résultat (écrit dans la VM)"
  sur 'cat /home/replay/u24rv/r4/resultat.txt'
  fin=$(sur "sed -n 's/^fin=//p' /home/replay/u24rv/r4/resultat.txt")
  if [ -n "$fin" ] && [ "$(date -u -d "$fin" +%s)" -lt "$(date -u -d "$retabli" +%s)" ]; then
    echo "OK   rebuild terminé ($fin) avant le rétablissement du lien ($retabli)"
  else
    echo "KO   rebuild non terminé avant le rétablissement du lien ($retabli) : résultat non valable hors ligne"; ok=1
  fi
  echo "## journal (fin)"; sur 'tail -25 /home/replay/u24rv/r4/rebuild.log'
  # code 1 sauf PASSED et les deux contrôles de l'hôte (corrigé avant tout lancement, après b50b6ad)
  sur "grep -qx 'verdict=PASSED' /home/replay/u24rv/r4/resultat.txt" || ok=1
  [ $ok = 0 ] && echo "bilan : PASSED, lien coupé, fini avant le rétablissement" || { echo "bilan : au moins un KO ou pas de PASSED"; exit 1; }
}

transporter_r5() { # politique (fichier $1) et vsa_deb.py copiés dans ~/u24rv/r5 de la VM, vidé d'abord (~/u24rv/r3 et r4 non touchés)
  local x=${T:?}/r5
  vider ~/.cache/supply-chain-poc/16/u24-rv/r5 && mkdir -p "$x" && chmod 0700 "$x"
  cp "$1" "$x/politique-replay-deb.md" && cp "$h/rejeu-u24/vsa_deb.py" "$x/"
  ( cd "$x" && sha256sum politique-replay-deb.md vsa_deb.py && tar -cf r5.tar politique-replay-deb.md vsa_deb.py )
  sur 'rm -rf -- /home/replay/u24rv/r5 && mkdir -m 0700 /home/replay/u24rv/r5'
  scp -q "${SSH_OPTS[@]}" "$x/r5.tar" "replay@$VM_IP:/home/replay/u24rv/r5/" < /dev/null
  sur 'cd /home/replay/u24rv/r5 && tar -xf r5.tar && rm r5.tar && sha256sum vsa_deb.py politique-replay-deb.md'
  vider ~/.cache/supply-chain-poc/16/u24-rv/r5
}

etape_vsa_essai() { # essai de vsa_deb.py (levier e), RIEN SIGNÉ : politique de l'arbre de travail (projet, non figée), résultat de
  # la répétition (lien établi). Attendu (délai de 24 h levé) : refus, exactement sur les deux conditions que la
  # répétition ne peut pas tenir (lien établi au départ et à la fin), postérieure à finishedOn, Go du domaine go1.26.10, et aucun énoncé écrit
  local o
  transporter_r5 "$h/rejeu-u24/politique-replay-u24.md"
  echo "## vsa_deb.py (dans la VM, unshare -rn), sur le résultat de la répétition"
  o=$(sur "cd /home/replay/u24rv/r5 && unshare -rn python3 -I vsa_deb.py '$REG_NOM' '$DEB_SUJET' '$INVOCATION' 'essai-non-figee' '$URL_TSA'; echo \"code \$?\"; ls enonce.json 2>/dev/null || echo 'aucun énoncé'")
  echo "$o"
  # fichiers de la clé du domaine : présence seulement (test -s), jamais lus (corrigé avant tout lancement, après 1b36f83)
  local cle; cle=$(sur 'for f in /home/replay/vsa/cosign.key /home/replay/vsa/cosign.pub /home/replay/vsa/mot-de-passe; do test -s "$f" && echo "présent, non lu : $f" || echo "ABSENT : $f"; done')
  echo "$cle"
  local k; k=$(grep -c '^KO ' <<< "$o" || true)
  if grep -qx 'code 1' <<< "$o" && grep -qx 'aucun énoncé' <<< "$o" && [ "$k" = 2 ] && [ "$(grep -c '^présent, non lu' <<< "$cle")" = 3 ] \
     && grep -q '"verificationResult": "PASSED"' <<< "$o" && grep -q '"vsa_deb.py": "[0-9a-f]\{64\}"' <<< "$o" \
     && grep -q '^KO   lien coupé au départ' <<< "$o" && grep -q '^KO   lien toujours coupé à la fin' <<< "$o" \
     && grep -q '^OK   timeVerified .* postérieur à finishedOn' <<< "$o" && grep -q '"go": "go1.26.10"' <<< "$o"; then
    echo "bilan : refus attendu (2 KO : lien établi au départ et à la fin ; postérieure à finishedOn ; go1.26.10), énoncé construit mais non écrit, clé présente"
  else
    echo "bilan : écart à l'attendu ($k KO)"; exit 1
  fi
}

etape_vsa() { # DANS LA VM, sous unshare -rn : rejeu-u24/vsa_deb.py (énoncé), signé par la clé du domaine comme etape_vsa de la 10 ;
  # énoncé et bundle archivés dans resultats/. POLITIQUE_COMMIT : commit qui fige rejeu-u24/politique-replay-deb.md, déjà poussé ;
  # vsa_deb.py doit être celui de HEAD, poussé (son sha256 entre dans verifier.version). Rien n'est poussé dans Zot ici.
  local c=${POLITIQUE_COMMIT:?commit qui fige la politique du deb} f=poc/bricks/16-matrice-complete/rejeu-u24/politique-replay-u24.md u x=${T:?}/politique
  grep -q . <<< "$(git -C "$h" branch -r --contains "$c")" || { echo "REFUS : $c absent des branches distantes"; exit 1; }
  [ -z "$(git -C "$h" status --porcelain -- rejeu-u24/vsa_deb.py)" ] || { echo "REFUS : rejeu-u24/vsa_deb.py modifié hors commit"; exit 1; }
  grep -q . <<< "$(git -C "$h" branch -r --contains HEAD)" || { echo "REFUS : HEAD ($(git -C "$h" rev-parse --short HEAD)) non poussé"; exit 1; }
  grep -q '^OK   sortie de la VM inchangée' "$R/u24-rv-rebuild.log" && grep -q '^OK   rebuild terminé' "$R/u24-rv-rebuild.log" \
    && grep -q '^bilan : PASSED' "$R/u24-rv-rebuild.log" || { echo "REFUS : rebuild non valable hors ligne (resultats/u24-rv-rebuild.log)"; exit 1; }
  # le journal doit porter sur le sujet (ajouté le 16/11/2026, correctif 7 : celui du 12/11, sur 039949f9, passait la garde)
  grep -qx "manifeste_reconstruit=$DEB_DIGEST" "$R/u24-rv-rebuild.log" || { echo "REFUS : resultats/u24-rv-rebuild.log ne porte pas sur $DEB_DIGEST"; exit 1; }
  u=https://github.com/gigi206/supply-chain/blob/$c/$f
  mkdir -p "$x" && git -C "$h" show "$c:$f" > "$x/politique-replay-deb.md"
  ! grep -qiE 'non figé|projet du|à décider|question au propriétaire' "$x/politique-replay-deb.md" \
    || { echo "REFUS : la politique de $c porte encore une mention de projet"; exit 1; }   # corrigé avant tout lancement, après 1b36f83
  echo "politique : $u"
  echo "vsa_deb.py de HEAD ($(git -C "$h" rev-parse --short HEAD)) : $(git -C "$h" show "HEAD:poc/bricks/16-matrice-complete/rejeu-u24/vsa_deb.py" | sha256sum | cut -c1-64)"
  transporter_r5 "$x/politique-replay-deb.md"; vider ~/.cache/supply-chain-poc/16/u24-rv/politique
  echo "## vsa_deb.py (dans la VM, unshare -rn)"
  sur "cd /home/replay/u24rv/r5 && unshare -rn python3 -I vsa_deb.py '$REG_NOM' '$DEB_SUJET' '$INVOCATION' '$u' '$URL_TSA'"
  echo "## signature (dans la VM, unshare -rn ; clé du domaine de la 10)"
  sur bash -s "${DEB_DIGEST#sha256:}" "$TYPE_VSA" <<'EOS'
set -uo pipefail   # pas de -e : chaque code est lu et affiché (comme etape_vsa de la 10)
cd /home/replay/u24rv/r5
rc=0; unshare -rn cosign signing-config create --out vide.json > sc.err 2>&1 || rc=$?
echo "signing-config sans service : code $rc ; $(python3 -I -c 'import json; print(json.load(open("vide.json")))' 2>&1)"; [ "$rc" = 0 ] || { tail -3 sc.err; exit 1; }
rc=0; COSIGN_PASSWORD=$(cat ~/vsa/mot-de-passe) unshare -rn cosign attest-blob --statement enonce.json --key ~/vsa/cosign.key \
  --signing-config vide.json --bundle vsa.bundle.json --yes > ab.err 2>&1 || rc=$?
echo "attest-blob : code $rc"; [ "$rc" = 0 ] || { tail -3 ab.err; exit 1; }
rc=0; unshare -rn cosign verify-blob-attestation --bundle vsa.bundle.json --new-bundle-format --key ~/vsa/cosign.pub --insecure-ignore-tlog \
  --type "$2" --digest "$1" --digestAlg sha256 > vb.err 2>&1 || rc=$?
echo "verify-blob-attestation, clé du domaine : code $rc ; $(tail -1 vb.err)"; [ "$rc" = 0 ] || exit 1
python3 -I -c 'import json, base64; b = json.load(open("vsa.bundle.json")); print("bundle :", b["mediaType"], "; tlog :", b["verificationMaterial"].get("tlogEntries"), "; horodatage :", b["verificationMaterial"].get("timestampVerificationData"), "; énoncé identique à enonce.json :", json.loads(base64.b64decode(b["dsseEnvelope"]["payload"])) == json.load(open("enonce.json")))'
rm -f sc.err ab.err vb.err
sha256sum enonce.json vsa.bundle.json
EOS
  sur 'cat /home/replay/u24rv/r5/enonce.json' > "$R/u24-rv-vsa-enonce.json"
  sur 'cat /home/replay/u24rv/r5/vsa.bundle.json' > "$R/u24-rv-vsa.bundle.json"
  echo "## copies archivées"; ( cd "$R" && sha256sum u24-rv-vsa-enonce.json u24-rv-vsa.bundle.json )
}

# ---- VSA du deb dans Zot (préparée à sec le 12/11/2026 à partir de 11:58:09 UTC ; après S5b et vsa) ----
DEPOT_VSA=builds/vsa/sample-app-ubuntu2404    # dérivé par la porte de la 08 (politique/porte/vsa.sh) : builds/<nom> -> builds/vsa/<nom>
TYPE_BUNDLE=application/vnd.dev.sigstore.bundle.v0.3+json
R10=$h/../10-independent-replay/resultats    # vsa-cle-publique.pem : clé publique du domaine (étape cle_vsa de la 10)
SECRETS10=$HOME/.cache/supply-chain-poc/10/secrets   # mot de passe de poc-replay (D5) ; jamais affiché

hors_zot() { # trace strace (connect) : connexions vers autre chose que Zot, comptées par adresse (vide : aucune) ; reprise de la 10
  grep -E '^[0-9]+ +connect\(' "$1" | grep -vF "sin_port=htons(${ZOT#*:}), sin_addr=inet_addr(\"${ZOT%:*}\")" \
    | grep -oE 'sa_family=AF_[A-Z0-9]+(, sun_path="[^"]*"|, sin_port=htons\([0-9]+\), sin_addr=inet_addr\("[^"]*"\)|, sin6_port=htons\([0-9]+\)[^}]*inet_pton\(AF_INET6, "[^"]*")?' \
    | sort | uniq -c | sed 's/^ *//' | paste -sd';' - || true
}

connexions() { # libellé trace : ligne OK/KO du contrôle des connexions d'une commande cosign
  local h; h=$(hors_zot "$2")
  [ -z "$h" ] && echo "OK   $1 : aucune connexion hors de Zot ($(grep -cE '^[0-9]+ +connect\(' "$2" || true) connect())" \
    || { echo "KO   $1 : connexions hors de Zot : $h"; ko=1; }   # ko : drapeau local de l'étape appelante
}

anon() { curl -q -fsS --cacert "$CA" "$@"; }   # lecture anonyme de Zot

etape_pousser_vsa() { # SUR L'HÔTE, compte poc-replay (D5), ACCORD DU PROPRIÉTAIRE À CHAQUE PUSH (modèle : etape_pousser_vsa de la 10)
  local x=${T:?}/pousser s m a rc=0 ra ta ko=0
  [ -s "$R/u24-rv-vsa.bundle.json" ] && [ -s "$R/u24-rv-vsa-enonce.json" ] || { echo "REFUS : bundle ou énoncé de la VSA absent de resultats/ (étape vsa d'abord)"; exit 1; }
  cmp -s "$CA" "$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt" \
    || { echo "REFUS : la copie de la CA du PoC ($CA) diffère de celle de la 08 (recréée par S5b ?)"; exit 1; }   # certificats publics, non affichés
  test -s "$SECRETS10/zot-poc-replay.password" || { echo "REFUS : mot de passe de poc-replay absent (D5)"; exit 1; }
  vider ~/.cache/supply-chain-poc/16/u24-rv/pousser && (umask 077 && mkdir -p "$x")
  trap 'vider ~/.cache/supply-chain-poc/16/u24-rv/pousser' EXIT   # copie du mot de passe (auth.json) supprimée même en cas d'échec
  echo "## bundle archivé, revérifié sur l'hôte"
  strace -f -qq -e trace=connect -o "$x/trace" cosign verify-blob-attestation --bundle "$R/u24-rv-vsa.bundle.json" --new-bundle-format \
    --key "$R10/vsa-cle-publique.pem" --insecure-ignore-tlog --type "$TYPE_VSA" --digest "${DEB_DIGEST#sha256:}" --digestAlg sha256 > "$x/v.err" 2>&1 || rc=$?
  echo "verify-blob-attestation, clé de VSA (hôte) : code $rc ; $(tail -1 "$x/v.err")"; [ "$rc" = 0 ] || exit 1
  connexions "verify-blob-attestation (hôte)" "$x/trace"
  python3 -I - "$R/u24-rv-vsa.bundle.json" "$R/u24-rv-vsa-enonce.json" "${DEB_DIGEST#sha256:}" <<'EOP'
import base64, json, sys
e = json.loads(base64.b64decode(json.load(open(sys.argv[1]))["dsseEnvelope"]["payload"]))
p = e["predicate"]
ok = (e == json.load(open(sys.argv[2])) and [s["digest"]["sha256"] for s in e["subject"]] == [sys.argv[3]]
      and p["verificationResult"] == "PASSED" and p["verifiedLevels"] == ["POC_REPLAY_BIT_IDENTIQUE"])
print(("OK   " if ok else "KO   ") + f"énoncé du bundle identique à u24-rv-vsa-enonce.json ; sujet {e['subject'][0]['name']}@sha256:{e['subject'][0]['digest']['sha256'][:12]}… ; "
      f"{p['verificationResult']} ; {p['verifiedLevels']} ; timeVerified {p['timeVerified']}")
sys.exit(0 if ok else 1)
EOP
  echo "## sujet dans Zot (lecture anonyme)"
  # descripteur du layout du deb ; absent après une remise à zéro de Zot : refus, rien poussé
  s=$(anon -I -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$ZOT/v2/${DEB_SUJET%@*}/manifests/$DEB_DIGEST" \
    | tr -d '\r' | python3 -I -c 'import sys,json; h={l.split(": ",1)[0].lower(): l.split(": ",1)[1] for l in sys.stdin.read().splitlines() if ": " in l}; print(json.dumps({"mediaType": h["content-type"], "digest": h["docker-content-digest"], "size": int(h["content-length"])}))') \
    || { echo "REFUS : $DEB_SUJET absent de Zot (Zot remis à zéro ?)"; exit 1; }
  echo "sujet : $s"
  [ "$(python3 -I -c 'import json,sys; print(json.loads(sys.argv[1])["digest"])' "$s")" = "$DEB_DIGEST" ] || { echo "REFUS : digest du sujet différent"; exit 1; }
  ra=$(anon "https://$ZOT/v2/${DEB_SUJET%@*}/referrers/$DEB_DIGEST" | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin)["manifests"]))')
  ta=$(anon "https://$ZOT/v2/${DEB_SUJET%@*}/tags/list")
  echo "referrers du deb dans ${DEB_SUJET%@*}, avant : $ra"
  echo "étiquettes de ${DEB_SUJET%@*}, avant : $ta"
  printf '{"auths":{"%s":{"auth":"%s"}}}' "$ZOT" "$(printf 'poc-replay:%s' "$(cat "$SECRETS10/zot-poc-replay.password")" | base64 -w0)" > "$x/auth.json"
  a=(--registry-config "$x/auth.json" --ca-file "$CA")
  printf '{}' > "$x/config.json"
  printf '{"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","artifactType":"%s","config":{"mediaType":"application/vnd.oci.empty.v1+json","digest":"sha256:%s","size":2},"layers":[{"mediaType":"%s","digest":"sha256:%s","size":%s}],"subject":%s,"annotations":{"dev.sigstore.bundle.content":"dsse-envelope","dev.sigstore.bundle.predicateType":"%s"}}' \
    "$TYPE_BUNDLE" "$(sha256sum < "$x/config.json" | cut -c1-64)" "$TYPE_BUNDLE" "$(sha256sum < "$R/u24-rv-vsa.bundle.json" | cut -c1-64)" \
    "$(wc -c < "$R/u24-rv-vsa.bundle.json")" "$s" "$TYPE_VSA" > "$x/manifeste.json"
  m=sha256:$(sha256sum < "$x/manifeste.json" | cut -c1-64)
  cp "$x/manifeste.json" "$R/u24-rv-vsa-manifeste.json"
  echo "## push (poc-replay, par digest, dans $DEPOT_VSA)"
  oras blob push "${a[@]}" "$ZOT/$DEPOT_VSA" "$R/u24-rv-vsa.bundle.json" > /dev/null && echo "blob du bundle poussé"
  oras blob push "${a[@]}" "$ZOT/$DEPOT_VSA" "$x/config.json" > /dev/null && echo "config vide poussée"
  oras manifest push "${a[@]}" "$ZOT/$DEPOT_VSA@$m" "$x/manifeste.json" 2>&1 | tail -1
  vider ~/.cache/supply-chain-poc/16/u24-rv/pousser
  echo "## relecture anonyme"
  echo "referrers du deb dans $DEPOT_VSA : $(anon "https://$ZOT/v2/$DEPOT_VSA/referrers/$DEB_DIGEST" | python3 -I -c 'import json,sys; print([(m.get("artifactType"), m["digest"]) for m in json.load(sys.stdin)["manifests"]])')"
  echo "étiquettes de $DEPOT_VSA : $(curl -q -s --cacert "$CA" "https://$ZOT/v2/$DEPOT_VSA/tags/list")"
  [ "$(anon "https://$ZOT/v2/${DEB_SUJET%@*}/referrers/$DEB_DIGEST" | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin)["manifests"]))')" = "$ra" ] \
    && echo "OK   referrers du deb dans ${DEB_SUJET%@*} inchangés ($ra)" || { echo "KO   referrers du deb dans ${DEB_SUJET%@*} changés"; ko=1; }
  [ "$(anon "https://$ZOT/v2/${DEB_SUJET%@*}/tags/list")" = "$ta" ] \
    && echo "OK   étiquettes de ${DEB_SUJET%@*} inchangées" || { echo "KO   étiquettes de ${DEB_SUJET%@*} changées"; ko=1; }
  echo "manifeste poussé : $m (copie : resultats/u24-rv-vsa-manifeste.json)"
  # code 1 sur tout KO, connexions comprises (corrigé avant tout lancement, après 9521f0c)
  [ $ko = 0 ] && echo "bilan : tout OK" || { echo "bilan : au moins un KO"; exit 1; }
}

etape_lire_vsa() { # lecture anonyme, cosign sous strace (connect) ; clés croisées et témoins (modèle : etape_lire_vsa de la 10)
  local i=$ZOT/$DEB_SUJET c=$R08/chains-cle-publique.pem k=$R10/vsa-cle-publique.pem ko=0
  essai() { # libellé attendu(accepte|refus) commande… : verdict, puis contrôle des connexions
    local l=$1 att=$2 r; shift 2
    if strace -f -qq -e trace=connect -o "$T/lire.trace" "$@" > "$T/lire.out" 2> "$T/lire.err"; then r=accepte; else r=refus; fi
    [ "$r" = "$att" ] && echo "OK   $l : $r ($(grep -c '^{' "$T/lire.out" || true) vérifiée(s) ; $(grep -m1 '^Error' "$T/lire.err" | cut -c1-140))" \
      || { echo "KO   $l : $r (attendu $att) ; $(grep -m1 '^Error' "$T/lire.err" | cut -c1-140)"; ko=1; }
    connexions "$l" "$T/lire.trace"
  }
  mkdir -p "$T"
  essai "VSA par COSIGN_REPOSITORY, clé de VSA" accepte env COSIGN_REPOSITORY="$ZOT/$DEPOT_VSA" cosign verify-attestation \
    --key "$k" --insecure-ignore-tlog --type "$TYPE_VSA" --registry-cacert "$CA" "$i"
  essai "VSA par COSIGN_REPOSITORY, clé de Chains" refus env COSIGN_REPOSITORY="$ZOT/$DEPOT_VSA" cosign verify-attestation \
    --key "$c" --insecure-ignore-tlog --type "$TYPE_VSA" --registry-cacert "$CA" "$i"
  essai "provenance (tag .att), clé de VSA" refus cosign verify-attestation --key "$k" --insecure-ignore-tlog \
    --type slsaprovenance1 --registry-cacert "$CA" "$i"
  essai "témoin : provenance (tag .att), clé de Chains" accepte cosign verify-attestation --key "$c" --insecure-ignore-tlog \
    --type slsaprovenance1 --registry-cacert "$CA" "$i"
  vider ~/.cache/supply-chain-poc/16/u24-rv/lire.out; vider ~/.cache/supply-chain-poc/16/u24-rv/lire.err; vider ~/.cache/supply-chain-poc/16/u24-rv/lire.trace
  [ $ko = 0 ] && echo "bilan : tout OK" || { echo "bilan : au moins un KO"; exit 1; }
}

E="transporter verifier repetition vsa_essai rebuild vsa pousser_vsa lire_vsa"
[ $# = 1 ] && [[ " $E " == *" $1 "* ]] || { echo "usage : $0 ${E// /|}" >&2; exit 2; }
J=$R/u24-rv-$1.log
[ ! -e "$J" ] || { echo "existe déjà : $J (renommer un passage raté en -passageN)" >&2; exit 1; }
mkdir -p "$T"
# lectures anonymes garanties, comme anon() du script de D : configuration de registre vide (pousser_vsa passe la sienne par
# --registry-config, explicite)
mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
export DOCKER_CONFIG=$T/anonyme
IP_ZOT=$(sed 's/\./\\./g' <<< "${ZOT%:*}") IP_VM=$(sed 's/\./\\./g' <<< "$VM_IP")
{
  echo "# ${0##*/} $1, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  # pas de « || » autour du sous-shell : set -e y resterait sans effet
  set +e
  ( set -e; "etape_$1" ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ), code $rc"
  exit $rc
} | sed -u -e "s#$IP_ZOT#[adresse du registre]#g" -e "s#$IP_VM#[IP de sc-replay]#g" -e "s#$HOME#~#g" \
    -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g' | tee "$J"
exit "${PIPESTATUS[0]}"
