#!/usr/bin/env bash
# Fermetures sans Hermeto (branche claude/argo-l3, 27/11/2026) : liste revue de la porte (politique/porte/taches.yml de la 08) sur la
# branche PRINCIPALE, dernière étape de l'ordre décidé par le propriétaire (17164cdf : pipeline, PipelineRun d'essai, liste revue).
# Ajout de deux références, rien de retiré : prefetch-gomod@cdcd0efb (version 3) en fin du bloc prefetch-gomod et
# publier-fermeture@da8ba68a (version 2) en fin du bloc publier-fermeture ; textes dans liste/ajout-*.txt. La base est TOUJOURS le
# fichier de la principale (git show), jamais celui de cette branche (12b140e2, sans les références de la 07d). La copie de travail
# de la principale appartient à la session 07d : ce script la lit comme un fichier et n'y écrit jamais ; le commit sur la principale
# n'est pas fait ici (diff liste/taches.diff, appliqué par qui le propriétaire désigne).
#   rendre      écrit liste/taches.yml (liste proposée) et liste/taches.diff (diff unifié a/ b/, applicable par git apply)
#   releve      lecture seule : principale, déployé et copie de travail égaux, ConfigMap (gestionnaires, autres clés), bundles
#               sans-hermeto dans Zot, provenance vérifiée du run d'essai, références absentes, lecteurs de la liste, bibliothèque
#   repetition  le relevé, puis, à sec : rendu égal aux fichiers versionnés, diff (ajouts seuls), git apply sur la principale,
#               analyse YAML (clés, références, première référence, expiration), ec opa check et ec opa test sous les deux listes,
#               porte évaluée sur l'hôte (_fermeture_prouvee, vraie vérification de signature, lecture anonyme de Zot) : fermeture
#               d'essai et f2 sous les deux listes, cinq témoins ; patch de la seule clé taches.yml en --dry-run=server, avec la
#               resourceVersion dans le corps, et son témoin (resourceVersion périmée refusée)
#   garde       lecture seule : la garde de poser, sans patch (avant le commit sur la principale : deux écarts attendus)
#   poser       SUR ACCORD NOMMÉ du propriétaire (ACCORD, recopié au journal), APRÈS le commit sur la principale : garde (rendu
#               depuis la base fixe BASE = liste proposée, principale et copie de travail = liste proposée, déployé = liste d'avant),
#               patch de la seule clé taches.yml (méthode de porte-taches.sh de la 07c et de porte-go.sh de la 07d) depuis le fichier
#               de la principale, resourceVersion lue par la garde dans le corps (un patch concurrent fait échouer le nôtre),
#               contrôles d'après et porte réévaluée sur la liste déployée. Retour arrière : la liste d'avant reposée de la même
#               façon, au choix du propriétaire. Aucun Job de la porte n'est lancé.
# Usage (dossier fermetures) : [ACCORD='<réponse>'] bash liste-revue.sh rendre|releve|repetition|garde|poser
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
O=$HOME/.cache/supply-chain-poc/08
P=$O/pki
REG_HOTE=192.168.161.13:5000                  # Zot depuis le poste (commun.sh l. 11)
REG=sc-stockage.poc.test:5000                 # Zot depuis les nœuds et les pods
M=claude/focused-fermi-ul5y20
PRINCIPALE=/home/gigi/Documents/git/github/gigi206/supply-chain   # copie de travail de la principale (session 07d), lue seulement
F=poc/bricks/08-trust-plane/politique/porte/taches.yml
R08=poc/bricks/08-trust-plane/politique/porte
CPOL=$O/telechargements/conforma-policy       # bibliothèque de l'image de la porte (s4d2.sh l. 33)
CPOL_COMMIT=ebd3fbd270297c15f590f4023360465ffb41d4fe   # v1.0.28 (politique.sh l. 102)
EC=$(mise which ec 2> /dev/null)              # binaire de mise.toml (le raccourci ec échoue hors du dépôt : répétition 1)
[ -x "$EC" ] || { echo "ARRÊT : ec introuvable par mise which" >&2; exit 1; }
AVANT=95a9f5faa9f65411362a8c26135cbd40b52f0b0c42a73f2928f00bfa6018a15d   # liste de la principale e0f94cf4, posée par la 07d (26/11 21:51:07Z)
BASE=e0f94cf43156290295addb01adb7ab3eb765e745  # dernier commit de la principale sur la liste (liste = AVANT), base fixe de poser
NOUVELLE=bdefa74d6add2f5d27e664ed5f61ac854f0bcd22a2d3462b6113125c2a4b4072  # liste/taches.yml (9bd3e3d1)
TACHE_PREFETCH=sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550
TACHE_PUBLIER=sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e
ANCRE_PREFETCH=sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f   # dernière référence du bloc prefetch-gomod
ANCRE_PUBLIER=sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135    # unique référence du bloc publier-fermeture
DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
FERMETURE=sha256:51a822e62ef19c9ab476f3de6ce50651c8837afe004e7537fc1f286151491235   # builds/fermetures/essai (PipelineRun d'essai)
F2_FERMETURE=sha256:74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd  # builds/fermetures/sample-app (f2, en service)
BUILDER_ID=https://supply-chain.example/builders/tekton-chains@v1

N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; echo "## bilan : $N cas, $KO écart(s)"; exit 1; }
k() { kubectl "$@" < /dev/null; }
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$@" < /dev/null; }
empreinte() { sha256sum | cut -d' ' -f1; }
deploye() { k get cm -n porte porte -o json | jq -j '.data["taches.yml"]'; }
autres_cles() { k get cm -n porte porte -o json | jq -r '.data | to_entries[] | select(.key != "taches.yml") | "\(.key) \(.value | @base64)"' | empreinte; }
digest_de() { anonyme crane digest "$REG_HOTE/$1" 2> /dev/null || echo absent; }
refs() { # fichier : « clé référence » par ligne, dans l'ordre du fichier
  yq -o=json '.' "$1" | jq -r '.trusted_tasks | to_entries[] | .key as $k | .value[] | "\($k) \(.ref)"'
}

W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/liste-revue.XXXXXX") || exit 1
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/anonyme"

rendu() { # [révision] : $W/avant.yml (liste de la révision, la principale par défaut) -> $W/apres.yml (liste proposée) ; poser
  # rend depuis la base fixe BASE (après le commit, la tête de la principale contient déjà les ajouts : relecture du conseiller)
  git show "${1:-$M}:$F" > "$W/avant.yml" < /dev/null
  awk -v a1="    - ref: $ANCRE_PREFETCH" -v f1=liste/ajout-prefetch-gomod.txt -v a2="    - ref: $ANCRE_PUBLIER" -v f2=liste/ajout-publier-fermeture.txt '
    {print} $0 == a1 {while ((getline l < f1) > 0) print l; n1++} $0 == a2 {while ((getline l < f2) > 0) print l; n2++}
    END {if (n1 != 1 || n2 != 1) exit 3}' "$W/avant.yml" > "$W/apres.yml" || arret "ancres absentes ou répétées dans la liste de la principale"
  diff -u --label "a/$F" --label "b/$F" "$W/avant.yml" "$W/apres.yml" > "$W/taches.diff"
}

releve() {
  echo "## principale et liste en service"
  echo "     tête de $M : $(git log -1 --format='%h %cI' "$M" < /dev/null) (dernier commit : $(git log -1 --format='%s' "$M" < /dev/null | cut -c1-90))"
  echo "     derniers commits de la principale sur la liste : $(git log -3 --format='%h %cI' "$M" -- ":/$F" < /dev/null | paste -sd' ' -)"
  attendu "liste de la principale (git show), sha256" "$(git show "$M:$F" < /dev/null | empreinte)" "$AVANT"
  attendu "liste déployée (porte/porte, clé taches.yml), sha256" "$(deploye | empreinte)" "$AVANT"
  attendu "liste de la copie de travail principale (fichier lu), sha256" "$(empreinte < "$PRINCIPALE/$F")" "$AVANT"
  attendu "porte.rego : principale = déployé" "$(git show "$M:$R08/porte.rego" < /dev/null | empreinte | cut -c1-16) $(k get cm -n porte porte -o json | jq -j '.data["porte.rego"]' | empreinte | cut -c1-16)" "f16c81acc094b3f2 f16c81acc094b3f2"
  k get cm -n porte porte -o json --show-managed-fields > "$W/cm.json"
  attendu "ConfigMap porte : gestionnaires (dernier patch de taches.yml par la 07d)" "$(jq -r '[.metadata.managedFields[] | "\(.manager) \(.operation) \(.time)"] | join(" ; ")' "$W/cm.json")" "kubectl Apply 2026-11-23T22:31:20Z ; kubectl-patch Update 2026-11-26T21:51:07Z"
  echo "     resourceVersion $(jq -r '.metadata.resourceVersion' "$W/cm.json") ; clés : $(jq -r '.data | keys | length' "$W/cm.json") ; empreinte des $(jq -r '.data | keys | length - 1' "$W/cm.json") autres clés : $(autres_cles | cut -c1-16)"
  echo "## bundles et run d'essai"
  attendu "tekton/tasks/prefetch-gomod:sans-hermeto" "$(digest_de tekton/tasks/prefetch-gomod:sans-hermeto)" "$TACHE_PREFETCH"
  attendu "tekton/tasks/publier-fermeture:sans-hermeto" "$(digest_de tekton/tasks/publier-fermeture:sans-hermeto)" "$TACHE_PUBLIER"
  deploye > /dev/null
  k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/chains.pub"
  anonyme cosign verify-attestation --key "$W/chains.pub" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$P/ca-poc.crt" \
    "$REG_HOTE/builds/fermetures/essai@$FERMETURE" 2> "$W/cosign.err" | jq -c '.payload | @base64d | fromjson' > "$W/essai.jsonl"
  attendu "énoncés de essai@${FERMETURE:7:12} vérifiés par la clé de Chains" "$(grep -c . "$W/essai.jsonl")" 2
  attendu "tâches citées par la provenance du PipelineRun (pipelineTask)" "$(jq -r 'select(.predicate.buildDefinition.resolvedDependencies | map(.name) | index("pipeline")) | .predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask") | "\(.uri)@sha256:\(.digest.sha256)"' "$W/essai.jsonl" | sort | paste -sd' ' -)" "$REG/tekton/tasks/prefetch-gomod@$TACHE_PREFETCH $REG/tekton/tasks/publier-fermeture@$TACHE_PUBLIER"
  echo "## liste d'avant"
  git show "$M:$F" > "$W/avant.yml" < /dev/null
  attendu "références cdcd0efb et da8ba68a dans la liste d'avant" "$(grep -c "${TACHE_PREFETCH#sha256:}" "$W/avant.yml") $(grep -c "${TACHE_PUBLIER#sha256:}" "$W/avant.yml")" "0 0"
  attendu "liste d'avant : clés, références, expires_on ou effective_on" "$(yq -o=json '.trusted_tasks | keys | length' "$W/avant.yml") $(refs "$W/avant.yml" | grep -c .) $(grep -cE 'expires_on|effective_on' "$W/avant.yml")" "16 23 0"
  attendu "ancres : dernière référence de chaque bloc (ligne suivante de 2 espaces)" "$(awk -v a1="    - ref: $ANCRE_PREFETCH" -v a2="    - ref: $ANCRE_PUBLIER" 'p {print substr($0, 1, 3) == "  #" || substr($0, 1, 9) == "  oci://s"; p = 0} $0 == a1 || $0 == a2 {p = 1}' "$W/avant.yml" | paste -sd' ' -)" "1 1"
  echo "## lecteurs de la principale"
  attendu "témoin de la recherche : même motif sur publier-essai (preuves.sh l. 1210, predire-publier-essai.sh l. 46 et 48)" "$(git grep -hE 'tasks\\?/publier-essai:/ *\{ *getline' "$M" -- ':/poc/**/*.sh' ':/poc/**/*.py' < /dev/null | grep -c .)" 3
  attendu "lecteurs qui prennent la référence suivant la clé (getline) de prefetch-gomod ou publier-fermeture" "$(git grep -hE 'tasks\\?/(prefetch-gomod|publier-fermeture):/ *\{ *getline' "$M" -- ':/poc/**/*.sh' ':/poc/**/*.py' < /dev/null | grep -c .)" 0
  echo "     préfixes demandés par ref_revue sur ces deux clés : $(git grep -ohE 'ref_revue (prefetch-gomod|publier-fermeture) [0-9a-f]+' "$M" -- ':/poc/**/*.sh' < /dev/null | awk '{print $2 "@" $3}' | sort -u | paste -sd' ' -)"
  echo "     première référence (latest_trusted_ref, trusted.rego l. 650) : prefetch-gomod $(refs "$W/avant.yml" | awk '$1 ~ /prefetch-gomod$/ {print substr($2, 8, 8); exit}'), publier-fermeture $(refs "$W/avant.yml" | awk '$1 ~ /publier-fermeture$/ {print substr($2, 8, 8); exit}')"
  echo "## bibliothèque et versions signées"
  attendu "commit $CPOL_COMMIT présent dans $CPOL" "$(git -C "$CPOL" cat-file -t "$CPOL_COMMIT" < /dev/null)" commit
  attendu "versions signées de cette branche (tache/)" "$(ls tache/prefetch-gomod.v3.signee.yaml tache/publier-fermeture.v2.signee.yaml 2> /dev/null | grep -c .)" 2
}

bib() { # répertoire liste : bibliothèque du commit de la porte (sans ses tests), porte.rego et porte_test.rego de la principale (s4d2.sh)
  mkdir -p "$1"
  git -C "$CPOL" archive "$CPOL_COMMIT" policy/lib policy/release/lib < /dev/null | tar -xf - -C "$1"
  find "$1/policy" -name '*_test.rego' -delete
  git show "$M:$R08/porte.rego" > "$1/porte.rego" < /dev/null
  git show "$M:$R08/porte_test.rego" > "$1/porte_test.rego" < /dev/null
  cp "$2" "$1/taches.yml"
}

prouvee() { # liste clé dépôt digest git : 1 si _fermeture_prouvee, 0 sinon (vraie vérification, Zot lu depuis le poste) ; motif si 0
  local f q r
  f=$(jq -nc --arg r "$REG_HOTE/$3@$4" --arg d "$REG/$3" --arg g "$4" --arg s "$5" \
    '{ref: $r, depot: $d, digest: $g, git: $s, forme: "gomod", preparation: "preparer-entrees", resultat: "FERMETURE_ARTIFACT_INPUTS"}')
  q="f := $f; data.porte._fermeture_prouvee(f)"
  r=$(cd "$W/bib" && DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$EC" opa eval -f json -d policy -d porte.rego -d "$1" -d "donnees-$2.json" "$q" < /dev/null | jq '.result // [] | length')
  echo "$r"
  [ "$r" = 1 ] || (cd "$W/bib" && DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$EC" opa eval -f json -d policy -d porte.rego -d "$1" -d "donnees-$2.json" "f := $f; m := data.porte._motif(f)" < /dev/null \
    | jq -r '"       motif : " + (.result[0].bindings.m // "-" | .[0:220])') >&2
}

repetition() {
  echo "## rendu de la liste proposée (base : la principale)"
  rendu
  attendu "liste proposée = liste/taches.yml versionné ; diff = liste/taches.diff versionné" "$(cmp -s "$W/apres.yml" liste/taches.yml && echo égal) $(cmp -s "$W/taches.diff" liste/taches.diff && echo égal)" "égal égal"
  echo "     liste proposée : sha256 $(empreinte < "$W/apres.yml")"
  attendu "diff : lignes ôtées, lignes ajoutées" "$(grep -c '^-[^-]' "$W/taches.diff") $(grep -c '^+[^+]' "$W/taches.diff")" "0 $(( $(grep -c . liste/ajout-prefetch-gomod.txt) + $(grep -c . liste/ajout-publier-fermeture.txt) ))"
  mkdir -p "$W/appli/a"
  git show "$M:$F" > "$W/appli/a/taches.yml" < /dev/null
  mkdir -p "$W/appli/r/$(dirname "$F")" && cp "$W/appli/a/taches.yml" "$W/appli/r/$F"
  (cd "$W/appli/r" && git apply "$W/taches.diff" < /dev/null) 2> "$W/apply.err"
  attendu "git apply du diff sur la liste de la principale (hors dépôt) = liste proposée" "$(empreinte < "$W/appli/r/$F")" "$(empreinte < "$W/apres.yml")"
  echo "## analyse YAML (yq)"
  refs "$W/avant.yml" > "$W/refs-avant"; refs "$W/apres.yml" > "$W/refs-apres"
  attendu "clés : avant, après, mêmes noms" "$(yq -o=json '.trusted_tasks | keys | length' "$W/avant.yml") $(yq -o=json '.trusted_tasks | keys | length' "$W/apres.yml") $(cmp -s <(cut -d' ' -f1 "$W/refs-avant" | sort -u) <(cut -d' ' -f1 "$W/refs-apres" | sort -u) && echo mêmes)" "16 16 mêmes"
  attendu "références en plus (après moins avant), références en moins" "$(sort "$W/refs-apres" | comm -13 <(sort "$W/refs-avant") - | sed -E 's#^oci://[^ ]*/tekton/tasks/([a-z-]+) sha256:(.{8}).*#\1@\2#' | paste -sd' ' -) | $(sort "$W/refs-apres" | comm -23 <(sort "$W/refs-avant") - | grep -c .)" "prefetch-gomod@cdcd0efb publier-fermeture@da8ba68a | 0"
  attendu "première référence de chaque clé inchangée (latest_trusted_ref)" "$(cmp -s <(awk '!v[$1]++' "$W/refs-avant") <(awk '!v[$1]++' "$W/refs-apres") && echo inchangée)" inchangée
  attendu "ordre des références par clé : avant = début de après" "$(for c in $(cut -d' ' -f1 "$W/refs-avant" | sort -u); do a=$(awk -v c="$c" '$1 == c {print $2}' "$W/refs-avant" | paste -sd' ' -); b=$(awk -v c="$c" '$1 == c {print $2}' "$W/refs-apres" | paste -sd' ' -); case "$b" in "$a"*) ;; *) echo "$c";; esac; done | grep -c .)" 0
  attendu "après : références en tout, expires_on ou effective_on" "$(grep -c . "$W/refs-apres") $(grep -cE 'expires_on|effective_on' "$W/apres.yml")" "25 0"
  echo "## ec opa check et ec opa test, bibliothèque $CPOL_COMMIT (ec $("$EC" version 2> /dev/null | awk '/^Version/ {print $2}'))"
  bib "$W/bib-avant" "$W/avant.yml"; bib "$W/bib-apres" "$W/apres.yml"
  for v in avant apres; do
    (cd "$W/bib-$v" && "$EC" opa check policy porte.rego porte_test.rego < /dev/null > "$W/check-$v.out" 2>&1); echo "     ec opa check ($v) : code $?"
    (cd "$W/bib-$v" && "$EC" opa test -v policy porte.rego porte_test.rego taches.yml < /dev/null > "$W/test-$v.out" 2>&1)
    grep -E '^data\.porte_test\.[a-z0-9_]+: [A-Z]+' "$W/test-$v.out" | sed -E 's/ \([0-9.]+[µmn]?s\)$//' | sort > "$W/test-$v.res"
  done
  attendu "tests de porte_test.rego : PASS sous l'ancienne liste / tests" "$(grep -c ': PASS$' "$W/test-avant.res")/$(grep -c '^test_' "$W/bib-avant/porte_test.rego")" "$(grep -c '^test_' "$W/bib-avant/porte_test.rego")/$(grep -c '^test_' "$W/bib-avant/porte_test.rego")"
  attendu "résultats des tests identiques sous les deux listes (lignes, puis comparaison)" "$(grep -c . "$W/test-apres.res") $(cmp -s "$W/test-avant.res" "$W/test-apres.res" && echo identiques)" "39 identiques"
  echo "## porte évaluée sur l'hôte : _fermeture_prouvee (porte.rego de la principale, vraie vérification de signature)"
  mkdir -p "$W/bib" && cp -r "$W/bib-avant/policy" "$W/bib-avant/porte.rego" "$W/bib/"
  k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/bib/chains.pub"
  openssl ecparam -genkey -name prime256v1 2> /dev/null | openssl ec -pubout -out "$W/bib/autre.pub" 2> /dev/null
  for c in chains autre; do   # données comme ec les écrit (s4d2.sh l. 126 à 129) et ruleData de policy.yaml
    jq -n --rawfile p "$W/bib/$c.pub" --arg b "$BUILDER_ID" '{config: {default_sigstore_opts: {public_key: $p, ignore_rekor: true, certificate_identity: "",
      certificate_identity_regexp: "", certificate_oidc_issuer: "", certificate_oidc_issuer_regexp: "", rekor_url: ""}},
      rule_data__configuration__: {allowed_builder_ids: [$b]}}' > "$W/bib/donnees-$c.json"
  done
  attendu "builder.id de policy.yaml (principale)" "$(git show "$M:$R08/policy.yaml" < /dev/null | grep -c -- "- $BUILDER_ID")" 1
  cp "$W/avant.yml" "$W/bib/liste-avant.yml"; cp "$W/apres.yml" "$W/bib/liste-apres.yml"
  grep -v -F "${TACHE_PUBLIER#sha256:}" "$W/apres.yml" > "$W/bib/liste-prefetch-seule.yml"
  grep -v -F "${TACHE_PREFETCH#sha256:}" "$W/apres.yml" > "$W/bib/liste-publier-seule.yml"
  attendu "témoins de liste : une seule des deux références" "$(grep -c -F "${TACHE_PREFETCH#sha256:}" "$W/bib/liste-prefetch-seule.yml") $(grep -c -F "${TACHE_PUBLIER#sha256:}" "$W/bib/liste-prefetch-seule.yml") $(grep -c -F "${TACHE_PREFETCH#sha256:}" "$W/bib/liste-publier-seule.yml") $(grep -c -F "${TACHE_PUBLIER#sha256:}" "$W/bib/liste-publier-seule.yml")" "1 0 0 1"
  attendu "essai@${FERMETURE:7:12}, liste d'avant (prouvée ?)" "$(prouvee liste-avant.yml chains builds/fermetures/essai "$FERMETURE" "$DEPOT_GIT")" 0
  attendu "essai@${FERMETURE:7:12}, liste proposée" "$(prouvee liste-apres.yml chains builds/fermetures/essai "$FERMETURE" "$DEPOT_GIT")" 1
  attendu "f2 sample-app@${F2_FERMETURE:7:12}, liste d'avant" "$(prouvee liste-avant.yml chains builds/fermetures/sample-app "$F2_FERMETURE" "$DEPOT_GIT")" 1
  attendu "f2 sample-app@${F2_FERMETURE:7:12}, liste proposée" "$(prouvee liste-apres.yml chains builds/fermetures/sample-app "$F2_FERMETURE" "$DEPOT_GIT")" 1
  attendu "témoin : essai, liste proposée, autre clé" "$(prouvee liste-apres.yml autre builds/fermetures/essai "$FERMETURE" "$DEPOT_GIT")" 0
  attendu "témoin : essai, prefetch-gomod@cdcd0efb seule ajoutée" "$(prouvee liste-prefetch-seule.yml chains builds/fermetures/essai "$FERMETURE" "$DEPOT_GIT")" 0
  attendu "témoin : essai, publier-fermeture@da8ba68a seule ajoutée" "$(prouvee liste-publier-seule.yml chains builds/fermetures/essai "$FERMETURE" "$DEPOT_GIT")" 0
  attendu "témoin : essai, liste proposée, autre dépôt Forgejo" "$(prouvee liste-apres.yml chains builds/fermetures/essai "$FERMETURE" https://sc-stockage.poc.test:3000/workspace/autre.git)" 0
  attendu "témoin : essai, liste proposée, forme deb" "$(jq -nc --arg r "$REG_HOTE/builds/fermetures/essai@$FERMETURE" --arg d "$REG/builds/fermetures/essai" --arg g "$FERMETURE" --arg s "$DEPOT_GIT" \
    '{ref: $r, depot: $d, digest: $g, git: $s, forme: "deb", preparation: "preparer-deb", resultat: "FERMETURE_DEB_ARTIFACT_INPUTS"}' \
    | { read -r f; cd "$W/bib" && DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$EC" opa eval -f json -d policy -d porte.rego -d liste-apres.yml -d donnees-chains.json "f := $f; data.porte._fermeture_prouvee(f)" < /dev/null | jq '.result // [] | length'; })" 0
  echo "## patch de la seule clé taches.yml en --dry-run=server (resourceVersion dans le corps, comme poser)"
  local rv0 a0
  rv0=$(k get cm -n porte porte -o jsonpath='{.metadata.resourceVersion}'); a0=$(autres_cles)
  k patch cm -n porte porte --type merge -p "$(corps "$W/apres.yml" "$rv0")" --dry-run=server -o json > "$W/dry.json" 2> "$W/dry.err"
  attendu "dry-run : code, taches.yml rendu = liste proposée" "$(grep -c . "$W/dry.err") $(jq -j '.data["taches.yml"]' "$W/dry.json" | empreinte)" "0 $(empreinte < "$W/apres.yml")"
  attendu "dry-run : autres clés inchangées" "$(jq -r '.data | to_entries[] | select(.key != "taches.yml") | "\(.key) \(.value | @base64)"' "$W/dry.json" | empreinte)" "$a0"
  k patch cm -n porte porte --type merge -p "$(corps "$W/apres.yml" 1)" --dry-run=server -o name > /dev/null 2> "$W/conflit.err"
  attendu "témoin dry-run : resourceVersion périmée refusée (Conflict)" "$(grep -c -i 'conflict\|has been modified' "$W/conflit.err")" 1
  attendu "après le dry-run : liste déployée, resourceVersion" "$(deploye | empreinte) $(k get cm -n porte porte -o jsonpath='{.metadata.resourceVersion}')" "$AVANT $rv0"
}

corps() { # fichier resourceVersion : corps du patch merge de la seule clé taches.yml, refusé par l'API si la ConfigMap a changé
  jq -n --rawfile t "$1" --arg v "$2" '{metadata: {resourceVersion: $v}, data: {"taches.yml": $t}}'
}

garde() { # garde de poser, en lecture seule ; laisse RV (resourceVersion lue) et la liste de la principale dans $W/principale.yml
  echo "## garde"
  attendu "base fixe $BASE : liste = liste d'avant ; ancêtre de la principale" "$(git show "$BASE:$F" < /dev/null | empreinte) $(git merge-base --is-ancestor "$BASE" "$M" < /dev/null && echo ancêtre)" "$AVANT ancêtre"
  rendu "$BASE"
  attendu "rendu depuis la base fixe = liste/taches.yml versionné = NOUVELLE" "$(empreinte < "$W/apres.yml") $(empreinte < liste/taches.yml)" "$NOUVELLE $NOUVELLE"
  git show "$M:$F" > "$W/principale.yml" < /dev/null
  echo "     tête de la principale : $(git log -1 --format='%h %cI' "$M" < /dev/null) ; dernier commit sur la liste : $(git log -1 --format='%h %cI %s' "$M" -- ":/$F" < /dev/null | cut -c1-110)"
  attendu "liste de la principale (commit fait) = liste proposée" "$(empreinte < "$W/principale.yml")" "$NOUVELLE"
  attendu "liste de la copie de travail principale = liste proposée" "$(empreinte < "$PRINCIPALE/$F")" "$NOUVELLE"
  attendu "liste déployée = liste d'avant" "$(deploye | empreinte)" "$AVANT"
  RV=$(k get cm -n porte porte -o jsonpath='{.metadata.resourceVersion}')
  echo "     resourceVersion lue : $RV ; empreinte des autres clés : $(autres_cles | cut -c1-16)"
}

poser() {
  [ -n "${ACCORD:-}" ] || arret "ACCORD absent : rien n'est posé"
  echo "## accord du propriétaire : $ACCORD"
  local nouvelle=$NOUVELLE a0 t0
  garde
  [ "$KO" = 0 ] || arret "garde non tenue : rien n'est posé"
  a0=$(autres_cles); t0=$(date -u +%FT%TZ)
  echo "## patch (seule clé taches.yml, depuis le fichier de la principale, resourceVersion $RV) : $t0"
  k patch cm -n porte porte --type merge -p "$(corps "$W/principale.yml" "$RV")" > /dev/null; echo "     patch : code $?"
  attendu "liste déployée = liste proposée" "$(deploye | empreinte)" "$nouvelle"
  attendu "autres clés inchangées" "$(autres_cles)" "$a0"
  echo "     gestionnaires : $(k get cm -n porte porte -o json --show-managed-fields | jq -r '[.metadata.managedFields[] | "\(.manager) \(.operation) \(.time)"] | join(" ; ")')"
  echo "## porte réévaluée sur la liste déployée"
  mkdir -p "$W/bib" && bib "$W/bib-poser" "$W/principale.yml" && cp -r "$W/bib-poser/policy" "$W/bib-poser/porte.rego" "$W/bib/"
  k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/bib/chains.pub"
  jq -n --rawfile p "$W/bib/chains.pub" --arg b "$BUILDER_ID" '{config: {default_sigstore_opts: {public_key: $p, ignore_rekor: true, certificate_identity: "",
    certificate_identity_regexp: "", certificate_oidc_issuer: "", certificate_oidc_issuer_regexp: "", rekor_url: ""}},
    rule_data__configuration__: {allowed_builder_ids: [$b]}}' > "$W/bib/donnees-chains.json"
  deploye > "$W/bib/liste-deployee.yml"
  attendu "essai@${FERMETURE:7:12}, liste déployée" "$(prouvee liste-deployee.yml chains builds/fermetures/essai "$FERMETURE" "$DEPOT_GIT")" 1
  attendu "f2 sample-app@${F2_FERMETURE:7:12}, liste déployée" "$(prouvee liste-deployee.yml chains builds/fermetures/sample-app "$F2_FERMETURE" "$DEPOT_GIT")" 1
}

case "${1:-}" in
  rendre) rendu; cp "$W/apres.yml" liste/taches.yml; cp "$W/taches.diff" liste/taches.diff
          echo "liste/taches.yml : sha256 $(empreinte < liste/taches.yml) ; liste/taches.diff : $(grep -c '^+[^+]' liste/taches.diff) ligne(s) ajoutée(s), $(grep -c '^-[^-]' liste/taches.diff) ôtée(s)" ;;
  releve) releve ;;
  repetition) releve; repetition ;;
  garde) garde ;;
  poser) poser ;;
  *) echo "usage : [ACCORD='…'] bash liste-revue.sh rendre|releve|repetition|garde|poser" >&2; exit 2 ;;
esac
echo "## bilan : $N cas, $KO écart(s)"
[ "$KO" = 0 ]
