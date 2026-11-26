#!/usr/bin/env bash
# Fermetures sans Hermeto (branche claude/argo-l3, 26/11/2026) : signature LOCALE des deux tâches du remplaçant, rendues comme pour
# les pods d'essai (tache.py a_signer) : prefetch-gomod, 3e version sous ce nom (tache/fermer-gomod.yaml, décision « Garder
# prefetch-gomod »), et la variante de publier-fermeture qui garde bom.json (tache/publier-fermeture.yaml, décision « A : couche »).
# Rien n'est écrit dans le vrai Zot, dans le cluster (admission en --dry-run=server seulement) ni dans la liste revue (taches.yml) ;
# la pipeline prefetch-sample-app n'est ni rendue ni signée (prefetch.sh la signe à chaque passage, avec les références des bundles).
#   releve      lecture seule : liste revue déployée face aux deux branches, VerificationPolicy et tekton-references, objets
#               d'admission qui citeraient des tâches, bundles dans Zot, ConfigMap du code face au rendu, PVC, autres sessions
#   repetition  deux clés JETABLES (P-256, créées dans le dossier de travail puis effacées) : rendu, admission en dry-run serveur
#               (témoin refusé), témoins de vérification, signature, vérifications et négatifs, égalité au rendu, empreinte hors
#               signature égale sous les deux clés, scripts et images égaux à ceux des pods d'essai, écarts face aux versions en
#               service, bundles dans un Zot jetable (127.0.0.1:5077, compat docker2s2 comme le vrai) et ses trois témoins
#   signer      même chemin avec la clé des tâches (~/.cache/supply-chain-poc/08/secrets/taches.key, lue par tkn, jamais affichée),
#               SUR ACCORD NOMMÉ du propriétaire (ACCORD, recopié au journal) ; rendus et empreintes hors signature exigés égaux à
#               ceux de la répétition (constantes ci-dessous) ; si tout tient, signatures versionnées sous tache/ (absentes avant)
# Usage (dossier fermetures) : [ACCORD='<réponse>'] bash signature.sh releve|repetition|signer   (journal : lanceur du brouillon)
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
B=../../bricks
P=$HOME/.cache/supply-chain-poc/08/pki
CLE_TACHES=$HOME/.cache/supply-chain-poc/08/secrets/taches.key
PUB_TACHES=$P/taches.pub
REG=sc-stockage.poc.test:5000
ZOT=https://192.168.161.13:5000/v2
ACC='Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.v2+json'
R=127.0.0.1:5077
TACHE_PY="/usr/bin/python3 -I tache.py"
# versions en service (liste revue) et digest de leur bundle dans Zot : témoins de la méthode du Zot jetable
TEMOINS="$B/08-trust-plane/politique/taches/prefetch-gomod.signee.yaml|prefetch-gomod|sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
$B/06-deb-sbuild/fermetures/prefetch-gomod.signee.yaml|prefetch-gomod|sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f
$B/08-trust-plane/politique/taches/publier-fermeture.signee.yaml|publier-fermeture|sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135"
SERVICE_PREFETCH=$B/08-trust-plane/politique/taches/prefetch-gomod.signee.yaml      # version 1 (voie image)
SERVICE_PUBLIER=$B/08-trust-plane/politique/taches/publier-fermeture.signee.yaml
# ce que les pods d'essai ont joué (pod-essai-1, pod-essai-publier-1) : script placé, image, ConfigMap du code
PLACE_PREFETCH=7d13a8f40fc28469c81137dcd177a135851bfc55dc2dcea9406facd27b4e0f27
PLACE_PUBLIER=71c1946af975ac04d6c5d1951600c87e55080b0275181287df1e8938a02b7785
BRUT_PREFETCH=5f0d52b95849e6b1                                                       # tache-rendre-3 (16 premiers caractères)
IMAGE_PREFETCH=$REG/plateforme/outils-prefetch@sha256:68e0ae705de5a8f993f168d8252b3218d7d3ed76e704cf24d4414006aea7b8cc
IMAGE_PUBLIER=$REG/plateforme/outils-horodatage@sha256:c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0
CM=fermer-49f060449a
# objet de l'accord, épinglé après la répétition en brouillon du 26/11 (22:20:58 UTC, clés jetables a et b, 41 cas, 0 écart) :
# sha256 des deux rendus, puis des deux signées hors ligne de signature (égales sous les deux clés jetables)
RENDU_PREFETCH=ffb9777004a5f50ef3d3c8c33e93640752c4fc46b8b5596b34ad619bdcf2080b
RENDU_PUBLIER=ebe75319706350986d3c1b81f0d28afeb6dfc55462515f25d527313c0f8f8afb
SANS_SIG_PREFETCH=f2164646a0fd11c754b651c05a977f5d8c8e835f7f14639377baa889194a7885
SANS_SIG_PUBLIER=3bf6697ec6b96d8b4f2dc52a6d67752a5098ab3e45a5b3b2042d098bc905d73a
VERSION_PREFETCH=tache/prefetch-gomod.v3.signee.yaml
VERSION_PUBLIER=tache/publier-fermeture.v2.signee.yaml
TACHES="prefetch-gomod publier-fermeture"

N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
releve_ok() { echo "     $*"; }
empreinte_pub() { openssl pkey -pubin -in "$1" -outform DER 2>/dev/null | sha256sum | cut -c1-16; }
verifie() { # fichier clé-publique : acceptée | refusée (sortie de tkn dans $W/verif.out)
  tkn task verify "$1" -K "$2" > "$W/verif.out" 2>&1 && echo acceptée || echo "refusée"
}
refus() { # titre fichier clé-publique : « refusée » attendu, puis la raison donnée par tkn (première ligne d'erreur), au journal
  attendu "$1" "$(verifie "$2" "$3")" refusée
  echo "     raison (tkn) : $(grep -m1 -i 'error' "$W/verif.out" | cut -c1-200)"
}
admission() { # fichier : code de kubectl create --dry-run=server -n builds (rien n'est créé) ; message dans $W/admission.err
  local rc=0
  kubectl create --dry-run=server -n builds -f "$1" < /dev/null > "$W/admission.out" 2> "$W/admission.err" || rc=$?
  echo "$rc"
}
sans_sig() { grep -v 'tekton.dev/signature:' "$1" | sha256sum | cut -c1-64; }
champ() { # fichier nom position : champ « | »-séparé d'une ligne RENDU|…, SANS_SIGNATURE|… ou SCRIPT|… de cette tâche
  awk -F'|' -v n="$2" -v p="$3" '$2 == n {print $p}' "$1"
}
valeur() { champ "$@" | awk '{print $2}'; }   # second mot du champ (« brut <sha> », « image <réf> »…)

etape_releve() {
  local M=claude/focused-fermi-ul5y20 A=claude/argo-l3 F=poc/bricks/08-trust-plane/politique/porte/taches.yml w r t c
  w=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/signature-releve.XXXX")
  echo "# relevé avant la signature locale, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), $(tkn version --component client 2>/dev/null)"
  echo "## liste revue : déployée (ConfigMap porte/porte, clés lues par jq -j comme bascule.sh l. 212) face aux deux branches"
  kubectl get cm -n porte porte -o json --show-managed-fields > "$w/cm.json"
  jq -r '.metadata.managedFields[]? | "     gestionnaire \(.manager) \(.operation) \(.time)"' "$w/cm.json"
  for k in taches.yml porte.rego; do
    f=poc/bricks/08-trust-plane/politique/porte/$k
    jq -j --arg k "$k" '.data[$k]' "$w/cm.json" > "$w/dep"
    t=""
    for c in $(git log --format=%h "$M" -- ":/$f" | head -40); do cmp -s "$w/dep" <(git show "$c:$f") && { t="$c ($(git log -1 --format=%cI "$c"))"; break; }; done
    echo "     $k : déployé $(sha256sum < "$w/dep" | cut -c1-12), $M $(git show "$M:$f" | sha256sum | cut -c1-12), $A $(git show "$A:$f" | sha256sum | cut -c1-12) ; commit de $M égal au déployé : ${t:-aucun}"
  done
  for b in "$M" "$A"; do git show "$b:$F" | awk '/^  oci:/ {d = $1} /^ *- ref:/ {print d " " $3}' | sort > "$w/refs-${b##*/}"; done
  echo "     références de $M absentes de $A (dépôt de la liste, puis digest ; commit de $M qui les ajoute) :"
  comm -13 "$w/refs-${A##*/}" "$w/refs-${M##*/}" | while read -r d r; do
    echo "       $d $r ; $(git log -1 -S "${r#sha256:}" --format='%h %cI %s' "$M" -- ":/$F" | cut -c1-140)"
  done
  echo "     références de $A absentes de $M : $(comm -23 "$w/refs-${A##*/}" "$w/refs-${M##*/}" | grep -c .)"
  echo "     références de prefetch-gomod et publier-fermeture dans la liste déployée :"
  jq -j '.data["taches.yml"]' "$w/cm.json" | awk '/^  oci:/ {d = $1} /^ *- ref:/ && d ~ /prefetch-gomod:|publier-fermeture:/ {print "       " d " " $3}'
  echo "## ConfigMaps de tous les espaces dont une clé nomme taches ou porte"
  kubectl get cm -A -o json | jq -r '.items[] | select((.data // {}) | keys | any(test("taches|porte"))) | "     \(.metadata.namespace)/\(.metadata.name) : clés \([.data | keys[] | select(test("taches|porte"))] | join(","))"'
  echo "## vérification des tâches par Tekton (trusted resources)"
  kubectl get verificationpolicies.tekton.dev -A -o json | jq -r '.items[] | "     \(.metadata.namespace)/\(.metadata.name) : mode \(.spec.mode), motifs \([.spec.resources[].pattern] | join(" ")), autorités \([.spec.authorities[].name] | join(","))"'
  kubectl get verificationpolicies.tekton.dev -n builds taches-plateforme -o json | jq -r '.spec.authorities[0].key.data' > "$w/vp.pub"
  echo "     clé de taches-plateforme $(empreinte_pub "$w/vp.pub") ; taches.pub du poste $(empreinte_pub "$PUB_TACHES")"
  kubectl get cm -n tekton-pipelines feature-flags -o json | jq -r '.data | "     feature-flags : trusted-resources-verification-no-match-policy=\(.["trusted-resources-verification-no-match-policy"])"'
  echo "## tekton-references (Deny) : variables et règles"
  kubectl get validatingpolicies.policies.kyverno.io tekton-references -o json > "$w/tr.json"
  jq -r '.spec.validationActions | "     actions : \(join(","))"' "$w/tr.json"
  jq -r '.spec.variables[]? | "     variable \(.name) = \(.expression | gsub("\n"; " ") | .[0:220])"' "$w/tr.json"
  jq -r '.spec.validations[]? | "     règle : \(.message)"' "$w/tr.json"
  echo "## objets d'admission : citent-ils un dépôt de tâches ou un digest ?"
  kubectl get validatingpolicies.policies.kyverno.io -o json | jq -r '.items[] | "     VP \(.metadata.name) : « tekton/tasks » \(tostring | [match("tekton/tasks"; "g")] | length), digest sha256 littéral \(tostring | [match("sha256:[0-9a-f]{64}"; "g")] | length), « taches » \(tostring | [match("taches"; "g")] | length)"'
  kubectl get imagevalidatingpolicies.policies.kyverno.io -o json | jq -r '.items[] | "     IVP \(.metadata.name) : « tekton/tasks » \(tostring | [match("tekton/tasks"; "g")] | length)"'
  for k in validatingadmissionpolicies.admissionregistration.k8s.io clusterpolicies.kyverno.io policies.kyverno.io; do
    if kubectl get "$k" -A -o json > "$w/k.json" 2> "$w/k.err"; then
      echo "     $k : $(jq '.items | length' "$w/k.json") objet(s), dont $(jq '[.items[] | select(tostring | test("tekton/tasks"))] | length' "$w/k.json") citant tekton/tasks"
    else echo "     $k : illisible ($(head -c 100 "$w/k.err" | tr '\n' ' '))"; fi
  done
  echo "     ValidatingWebhookConfigurations : $(kubectl get validatingwebhookconfigurations -o jsonpath='{.items[*].metadata.name}')"
  echo "## Zot (lecture anonyme) : bundles"
  for r in tekton/tasks/prefetch-gomod tekton/tasks/publier-fermeture tekton/pipelines/prefetch-sample-app; do
    echo "     $r : tags $(curl -sS --fail --cacert "$P/ca-poc.crt" "$ZOT/$r/tags/list" | jq -c .tags)"
    for t in $(curl -sS --fail --cacert "$P/ca-poc.crt" "$ZOT/$r/tags/list" | jq -r '.tags[]?'); do
      echo "       $t -> $(curl -sS -I --cacert "$P/ca-poc.crt" -H "$ACC" "$ZOT/$r/manifests/$t" | tr -d '\r' | awk -F': ' 'tolower($1) == "docker-content-digest" {print $2}')"
    done
  done
  echo "## ConfigMap du code et PVC du premier pod (builds)"
  $TACHE_PY a_signer "$w/rendu" > /dev/null
  if kubectl get cm -n builds "$CM" -o json > "$w/cm-code.json" 2> /dev/null; then $TACHE_PY cm_egale "$w/cm-code.json" "$w/rendu/configmap.json" | sed 's/^/     /'
  else echo "     ConfigMap $CM : absente"; fi
  kubectl get pvc -n builds essai-prefetch-gomod-sortie -o json 2> /dev/null | jq -r '"     PVC \(.metadata.name) : \(.status.phase), \(.spec.resources.requests.storage)"' || echo "     PVC absent"
  echo "     pods qui montent ce PVC : $(kubectl get pods -n builds -o json | jq -r '[.items[] | select(any(.spec.volumes[]?; .persistentVolumeClaim.claimName == "essai-prefetch-gomod-sortie")) | .metadata.name] | join(",")')"
  echo "## autres sessions : PipelineRuns de builds créés depuis 2026-11-26T20:00:00Z, et TaskRuns en cours"
  kubectl get pipelinerun -n builds -o json | jq -r '.items[] | select(.metadata.creationTimestamp >= "2026-11-26T20:00:00Z") | "     \(.metadata.creationTimestamp) \(.metadata.name) \(.status.conditions[0].reason // "-") fin \(.status.completionTime // "-")"' | sort
  echo "     TaskRuns non terminés : $(kubectl get taskrun -n builds -o json | jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | join(",")')"
  echo "## dépôt : lecteurs du nom de pas « prefetch » (grep de step-prefetch et \"prefetch\" sous poc/bricks et porte-kyverno, hors resultats/)"
  grep -rn 'step-prefetch\|"prefetch"' --include='*.sh' --include='*.py' --include='*.rego' --include='*.yaml' --include='*.yml' --include='*.jq' \
    --include='*.json' "$B" ../porte-kyverno 2>/dev/null | grep -v '/resultats/' | cut -c1-170 | sed 's/^/     /'
  echo "## poste"
  echo "     clé des tâches : $(test -s "$CLE_TACHES" && echo présente || echo ABSENTE), droits $(stat -c %a "$CLE_TACHES" 2>/dev/null) ; tkn $(tkn version --component client 2>/dev/null) ; port 5077 : $(ss -ltn | grep -c ':5077 ') écoute(s)"
  echo "     versions à écrire : $VERSION_PREFETCH $(test -e "$VERSION_PREFETCH" && echo PRÉSENTE || echo absente), $VERSION_PUBLIER $(test -e "$VERSION_PUBLIER" && echo PRÉSENTE || echo absente)"
  find "$w" -delete
}

passage() { # mode : repetition (clés jetables) ou signer (clé des tâches, sur accord)
  local mode=$1 cle pub autre n f d a b x vp vq pid=
  W=$HOME/.cache/supply-chain-argo-l3/signature-$mode
  test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
  if [ "$mode" = signer ]; then
    : "${ACCORD:?accord nommé du propriétaire requis}"
    for x in "$RENDU_PREFETCH" "$RENDU_PUBLIER" "$SANS_SIG_PREFETCH" "$SANS_SIG_PUBLIER"; do [ -n "$x" ] || { echo "constantes de la répétition non épinglées"; exit 1; }; done
    for x in "$VERSION_PREFETCH" "$VERSION_PUBLIER"; do test ! -e "$x" || { echo "version déjà écrite : $x"; exit 1; }; done
    test -s "$CLE_TACHES" || { echo "clé des tâches absente"; exit 1; }
  fi
  [ "$(ss -ltn | grep -c ':5077 ')" = 0 ] || { echo "port 5077 occupé"; exit 1; }
  mkdir -p "$W/zot/data" && chmod 700 "$W"
  fin() { [ -z "$pid" ] || kill "$pid" 2>/dev/null; find "$W" -delete 2>/dev/null; }   # clés jetables comprises, même en échec
  trap fin EXIT
  (umask 077 && for k in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/jetable-$k.key" 2>/dev/null
     openssl pkey -in "$W/jetable-$k.key" -pubout -out "$W/jetable-$k.pub" 2>/dev/null; done)
  if [ "$mode" = signer ]; then cle=$CLE_TACHES; pub=$PUB_TACHES; autre=$W/jetable-a.pub
  else cle=$W/jetable-a.key; pub=$W/jetable-a.pub; autre=$PUB_TACHES; fi
  # garde : la clé des tâches n'est jamais lue sans accord
  if [ "$(readlink -f "$cle")" = "$(readlink -f "$CLE_TACHES")" ] && [ -z "${ACCORD:-}" ]; then echo "clé des tâches sans accord : refusé"; exit 1; fi
  echo "# signature locale ($mode), $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), tkn $(tkn version --component client 2>/dev/null)"
  [ "$mode" = signer ] && echo "accord du propriétaire (verbatim) : « $ACCORD »"
  echo "clé de signature : $([ "$mode" = signer ] && echo "clé des tâches" || echo "jetable a") ; publique $(empreinte_pub "$pub") (DER) ; autre clé des négatifs : $(empreinte_pub "$autre")"
  echo "## 1. rendu (tache.py a_signer)"
  $TACHE_PY a_signer "$W/rendu" | tee "$W/rendu.txt" | sed 's/^/     /'
  attendu "rendu de prefetch-gomod égal à celui épinglé" "$(champ "$W/rendu.txt" prefetch-gomod 3)" "$RENDU_PREFETCH"
  attendu "rendu de publier-fermeture égal à celui épinglé" "$(champ "$W/rendu.txt" publier-fermeture 3)" "$RENDU_PUBLIER"
  kubectl get cm -n builds "$CM" -o json > "$W/cm-code.json" 2> /dev/null && $TACHE_PY cm_egale "$W/cm-code.json" "$W/rendu/configmap.json" > "$W/cm.txt"
  attendu "ConfigMap $CM dans builds : immuable, égale au rendu" "$(cut -d'|' -f3- "$W/cm.txt" 2>/dev/null)" "nom égal|immuable True|données égales"
  echo "## 2. admission en dry-run serveur (rien n'est créé)"
  for n in $TACHES; do attendu "$n rendue admise (code de kubectl)" "$(admission "$W/rendu/$n.yaml")" 0; done
  /usr/bin/python3 -I -c 'import sys, yaml; t = yaml.safe_load(open(sys.argv[1])); t["spec"]["steps"][0]["name"] = "Pas_Invalide"; print(yaml.safe_dump(t), end="")' \
    "$W/rendu/prefetch-gomod.yaml" > "$W/invalide.yaml"
  attendu "témoin : nom de pas invalide refusé (code de kubectl non nul)" "$([ "$(admission "$W/invalide.yaml")" != 0 ] && echo refusé || echo admis)" refusé
  echo "     message : $(head -c 220 "$W/admission.err" | tr '\n' ' ')"
  echo "## 3. témoins de vérification (versions en service)"
  attendu "prefetch-gomod en service, clé publique des tâches" "$(verifie "$SERVICE_PREFETCH" "$PUB_TACHES")" acceptée
  refus "prefetch-gomod en service, clé jetable" "$SERVICE_PREFETCH" "$W/jetable-b.pub"
  echo "## 4. signatures (tkn task sign), vérifications, négatifs"
  for n in $TACHES; do
    tkn task sign "$W/rendu/$n.yaml" -K "$cle" -f "$W/$n-signee.yaml" > "$W/sign.out" 2>&1; attendu "$n : tkn task sign" "$?" 0
    attendu "$n signée : vérifiée par sa clé publique" "$(verifie "$W/$n-signee.yaml" "$pub")" acceptée
    refus "$n signée : refusée par l'autre clé" "$W/$n-signee.yaml" "$autre"
    $TACHE_PY egale_signee "$W/$n-signee.yaml" "$W/rendu/$n.yaml" > "$W/egale.txt"
    attendu "$n signée : égale au rendu, signature et champs vides exceptés" "$(cut -d'|' -f3 "$W/egale.txt" | head -1)" égale
    sed -n '1p' "$W/egale.txt" | cut -d'|' -f4- | sed 's/^/     /'
    echo "SANS_SIGNATURE|$n|$(sans_sig "$W/$n-signee.yaml")" | tee -a "$W/sans.txt"
    attendu "$n signée : une seule ligne de signature" "$(grep -c 'tekton.dev/signature:' "$W/$n-signee.yaml")" 1
  done
  sed "s/fermer-49f060449a/fermer-49f060449b/" "$W/prefetch-gomod-signee.yaml" > "$W/alteree-1.yaml"
  refus "négatif : prefetch-gomod, ConfigMap du code renommée" "$W/alteree-1.yaml" "$pub"
  sed "s/2c396824aaefa8625bf6de92a64e93f78b913d440045d19b7c1099bcc3e33147/2c396824aaefa8625bf6de92a64e93f78b913d440045d19b7c1099bcc3e33148/" \
    "$W/prefetch-gomod-signee.yaml" > "$W/alteree-2.yaml"
  refus "négatif : prefetch-gomod, empreinte du code changée" "$W/alteree-2.yaml" "$pub"
  sed "s/c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0/c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca1/" \
    "$W/publier-fermeture-signee.yaml" > "$W/alteree-3.yaml"
  refus "négatif : publier-fermeture, image du pas changée" "$W/alteree-3.yaml" "$pub"
  for x in 1 2 3; do attendu "négatif $x : le fichier altéré diffère bien de la signée" "$(cmp -s "$W/alteree-$x.yaml" "$W/$([ $x = 3 ] && echo publier-fermeture || echo prefetch-gomod)-signee.yaml" && echo identique || echo différent)" différent; done
  attendu "prefetch-gomod : empreinte hors signature égale à celle épinglée" "$(champ "$W/sans.txt" prefetch-gomod 3)" "$SANS_SIG_PREFETCH"
  attendu "publier-fermeture : empreinte hors signature égale à celle épinglée" "$(champ "$W/sans.txt" publier-fermeture 3)" "$SANS_SIG_PUBLIER"
  if [ "$mode" != signer ]; then
    for n in $TACHES; do
      tkn task sign "$W/rendu/$n.yaml" -K "$W/jetable-b.key" -f "$W/$n-signee-b.yaml" > /dev/null 2>&1
      attendu "$n : empreinte hors signature égale sous la clé b" "$(sans_sig "$W/$n-signee-b.yaml")" "$(champ "$W/sans.txt" "$n" 3)"
      attendu "$n : lignes de signature différentes sous les clés a et b" "$(cmp -s <(grep 'tekton.dev/signature:' "$W/$n-signee.yaml") <(grep 'tekton.dev/signature:' "$W/$n-signee-b.yaml") && echo égales || echo différentes)" différentes
    done
  fi
  for n in $TACHES; do attendu "$n signée admise (code de kubectl)" "$(admission "$W/$n-signee.yaml")" 0; done
  echo "## 5. signé = joué par les pods d'essai (script placé, image, ConfigMap)"
  $TACHE_PY scripts "$W/prefetch-gomod-signee.yaml" "$W/publier-fermeture-signee.yaml" | tee "$W/scripts.txt" | sed 's/^/     /'
  attendu "prefetch-gomod : script brut (tache-rendre-3)" "$(valeur "$W/scripts.txt" prefetch-gomod 3 | cut -c1-16)" "$BRUT_PREFETCH"
  attendu "prefetch-gomod : script placé = script-0 de pod-essai-1" "$(valeur "$W/scripts.txt" prefetch-gomod 4)" "$PLACE_PREFETCH"
  attendu "prefetch-gomod : image" "$(valeur "$W/scripts.txt" prefetch-gomod 5)" "$IMAGE_PREFETCH"
  attendu "prefetch-gomod : ConfigMaps montées" "$(valeur "$W/scripts.txt" prefetch-gomod 6)" "ca-poc,$CM"
  attendu "publier-fermeture : script placé = script-0 de pod-essai-publier-1" "$(valeur "$W/scripts.txt" publier-fermeture 4)" "$PLACE_PUBLIER"
  attendu "publier-fermeture : image" "$(valeur "$W/scripts.txt" publier-fermeture 5)" "$IMAGE_PUBLIER"
  echo "## 6. écarts face aux versions en service (normalisées)"
  $TACHE_PY ecarts_taches "$SERVICE_PREFETCH" "$W/prefetch-gomod-signee.yaml" | sed 's/^/     /'
  $TACHE_PY ecarts_taches "$SERVICE_PUBLIER" "$W/publier-fermeture-signee.yaml" | sed 's/^/     /'
  echo "## 7. bundles dans un Zot jetable ($R, compat docker2s2 comme stockage/zot.json)"
  jq --arg d "$W/zot/data" '.storage.rootDirectory = $d | .http.port = "5077" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$W/zot/config.json"
  mise exec -- zot serve "$W/zot/config.json" > "$W/zot/zot.log" 2>&1 &
  pid=$!
  for _ in $(seq 1 30); do curl -fsS "http://$R/v2/" > /dev/null 2>&1 && break; sleep 1; done
  while IFS='|' read -r f n d; do
    tkn bundle push "$R/tekton/tasks/$n:temoin" -f "$f" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
    attendu "témoin : bundle de ${f#$B/} = liste revue" "$(crane digest --insecure "$R/tekton/tasks/$n:temoin" < /dev/null 2>&1)" "$d"
  done <<< "$TEMOINS"
  for n in $TACHES; do
    for x in a b; do tkn bundle push "$R/tekton/tasks/$n:$x" -f "$W/$n-signee.yaml" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"; done
    a=$(crane digest --insecure "$R/tekton/tasks/$n:a" 2>&1); b=$(crane digest --insecure "$R/tekton/tasks/$n:b" 2>&1)
    attendu "$n : digest du bundle bien formé" "$(grep -cE '^sha256:[0-9a-f]{64}$' <<< "$a")" 1
    attendu "$n : deux poussées, même digest" "$b" "${a:-vide}"
    echo "BUNDLE|$n|$a"
  done
  kill "$pid" 2>/dev/null; pid=
  # répétition : même étape, vers le dossier de travail (effacé) ; passage : vers tache/, seulement si tout a tenu
  if [ "$mode" = signer ]; then vp=$VERSION_PREFETCH; vq=$VERSION_PUBLIER; else mkdir -p "$W/tache"; vp=$W/$VERSION_PREFETCH; vq=$W/$VERSION_PUBLIER; fi
  if [ "$KO" = 0 ]; then
    echo "## 8. signatures versionnées ($([ "$mode" = signer ] && echo "sous tache/" || echo "dans le dossier de travail, effacé"))"
    cp "$W/prefetch-gomod-signee.yaml" "$vp"; cp "$W/publier-fermeture-signee.yaml" "$vq"
    attendu "versions écrites, égales aux signées" "$(cmp -s "$W/prefetch-gomod-signee.yaml" "$vp" && cmp -s "$W/publier-fermeture-signee.yaml" "$vq" && echo oui)" oui
    for x in "$vp" "$vq"; do echo "     ${x#$W/} : sha256 $(sha256sum < "$x" | cut -c1-64)"; done
  else echo "écart : signatures NON versionnées"; fi
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}

case ${1:-} in
  releve) etape_releve 2>&1 | sed "s#$HOME#~#g" ;;
  repetition|signer) passage "$1" 2>&1 | sed "s#$HOME#~#g" ;;
  *) sed -n '2,16p' "$0"; exit 2 ;;
esac
