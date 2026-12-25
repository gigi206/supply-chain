#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04 : jalon T, envoi 2 (prédictions U2-1 à U2-13 : resultats/u24-t2-predictions.md, commitées avant ce
# script ; accord « Tout lancer », 2026-12-25T12:19:15Z, question 2026-12-25T11:07:12Z, journal de la session ; reprises NON
# comprises). Modèle : d12-t2.sh.
#   sec              hôte seul : sources, pipeline comparée à sa source, aux tâches, au banc et à ses pods, témoins (Zot jetable)
#   repetition       hôte seul, sans la clé : chemin de signature joué sur les fichiers signés en service
#   vm-demarrer      ACCORD : seuils de l'hôte, puis virsh (réseau, sc-stockage, sc-confiance) ; attente de 600 s au plus, en lecture
#   admission        cluster, ACCORD : lectures et quatre create --dry-run=server dans builds (rien créé) ; étiquettes de Zot lues
#   signer-taches    hôte, ACCORD : trois tkn task sign (clé lue par tkn seul) ; fichiers à commiter avant bundles-taches
#   bundles-taches   vrai Zot, ACCORD : six poussées par poc-ecriture, étiquette 16-u24 ; état initial gardé pour la fin
#   signer-pipeline  hôte, ACCORD : trois épingles remplacées par nom de tâche, un tkn pipeline sign ; fichier à commiter ensuite
#   bundles-pipeline vrai Zot, ACCORD : deux poussées, relectures, catalogue, audit et disque par Grafana
#   vm-arreter       ACCORD : virsh shutdown des seules VM démarrées par vm-demarrer, jamais destroy ; le réseau reste actif
# Toute mesure en écart arrête avant la poussée qui suit. Aucun pod, aucun objet créé, aucun ssh, ni sc-build ni sc-replay.
# Usage (racine du dépôt) : DISTRO=rke2 ACCORD='…' mise exec -- bash poc/bricks/16-matrice-complete/u24-t2.sh <étape>
#   (journal resultats/u24-t2-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, O, S, P, KUBECONFIG, auth_zot, bundle
B=$repo/poc/bricks
RES=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/u24-t2
TB=$HOME/.cache/supply-chain-poc/16/u24-t/banc   # fichiers d'environnement et pods joués par le banc (passage 3)
U=$h/ubuntu2404
COP_PI=$U/pipelines/builder-sbuild.yaml
COP_PI_SHA=c094adbe9eb19ffa9d1f8b614755b459aa8725886f5cf917b93355d066c0784a   # u24-t2-predictions.md (c094adbe…)
SRC_PI=$h/debian12/pipelines/builder-sbuild.signee.yaml
J_BANC=$RES/u24-t-banc.log
J_C2B=$h/auto-amorcage/c2-taches-bundles.log
J_C3B=$h/auto-amorcage/c3-pipelines-bundles.log
BLOC=$B/07d-deb-go126/rejeu-bloc.sh   # sha256 et digest de preparer-builder.signee.yaml (ligne F_TACHES)
J_ST=$RES/u24-t2-signer-taches.log
J_BT=$RES/u24-t2-bundles-taches.log
J_SP=$RES/u24-t2-signer-pipeline.log
PUB=$P/taches.pub
CA=$P/ca-poc.crt
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
ETIQ=16-u24
TACHES="prefetch-deb preparer-builder construire-builder"
NET=supply-chain-poc
VMS="sc-stockage sc-confiance"
MEM_SEUIL=23552     # Mo, plancher : 23 Go (14 pour les deux VM, 5,5 pour les autres charges, 3 de marge) ; relevé si les VM définies pèsent plus
DISQUE_SEUIL=15360  # Mo libres sur /home
declare -A COP SRC POSTE=([prefetch-deb]=prefetch-noble [preparer-builder]=preparer [construire-builder]=construire)
for t in $TACHES; do COP[$t]=$U/taches/$t.yaml; SRC[$t]=$h/debian12/taches/$t.signee.yaml; done
SRC[preparer-builder]=$B/07d-deb-go126/builder/preparer-builder.signee.yaml
declare -A SHA_COP BSV SHA_SRC B16 B07 PREDIT NOUVEAU
ECARTS=0
mkdir -p "$T"

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
accord() { : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
sans_ecart() { [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) mesuré(s) avant $1 : arrêt fermé, décision du propriétaire" >&2; exit 1; }; }
verifie() { tkn "$1" verify "$2" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# norme de C2 (builder-go.sh de la 07d) ; normep de C3 (plus les « description: "" » de spec.results) ; stricte : annotation seule retirée
norme() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
  | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)'; }
normep() { norme "$1" | jq -S 'if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'; }
stricte() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end'; }
chemins() { # norme a b : chemins (scalaires) dont la valeur diffère, ou présents d'un seul côté, joints par une espace
  comm -3 <("$1" "$2" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) <("$1" "$3" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) \
    | sed 's/^\t//' | jq -r '.[0] | map(tostring) | join(".")' | sort -u | paste -sd' '
}
structure() { "$1" "$2" | jq -c '[paths] | map(map(tostring) | join(".")) | sort' | sha256sum | cut -c1-16; }
egal() { cmp -s <("$1" "$2") <("$1" "$3") && echo égal || echo différent; }
releve_strict() { # libellé a b : comparaison stricte relevée sans être comptée
  local c; c=$(chemins stricte "$2" "$3")
  echo "relevé (non compté) $1, comparaison stricte : $([ -z "$c" ] && echo égal || echo "chemins différents : $c")"
}
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}
precedent() { # étape… : journal de chaque étape précédente suivi, égal à HEAD et terminé (ligne de fin, écrite seulement sans écart)
  local x f
  for x in "$@"; do
    f=$RES/u24-t2-$x.log
    attendu "étape $x : journal" "$(suivi_git "$f")" "suivi et égal à HEAD"
    attendu "étape $x : ligne de fin" "$(grep -c "^# fin de l'étape $x : " "$f" || true)" 1
  done
}
une_ligne() { # libellé valeur : la valeur doit tenir sur une ligne non vide
  attendu "$1 : une valeur lue" "$(grep -c . <<< "$2")" 1
}

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  local t l
  echo "## valeurs lues dans les fichiers"
  echo "  $(yq --version) ; $(tkn version | head -1) ; crane $(crane version)"
  l=$(sed -n '2s/^OK   copies jugées par sec (sha256 du marqueur) : \([0-9a-f]\{64\} [0-9a-f]\{64\} [0-9a-f]\{64\}\)$/\1/p' "$J_BANC")
  une_ligne "sha256 des copies, ligne 2 de ${J_BANC##*/}" "$l"
  read -r "SHA_COP[prefetch-deb]" "SHA_COP[preparer-builder]" "SHA_COP[construire-builder]" <<< "$l"
  attendu "marqueur de sec (16/u24-t/sec-ok) : mêmes sha256" "$(cut -d' ' -f2- "$TB/../sec-ok")" "$l"
  for t in prefetch-deb construire-builder; do
    l=$(sed -n "s#^BUNDLE POUSSÉ $t : $REG/tekton/tasks/$t@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$RES/d12-t2-bundles-taches.log"); une_ligne "$t : bundle 16-d12" "$l"; BSV[$t]=$l
    l=$(sed -n "s#^debian12/taches/$t.signee.yaml : sha256 \([0-9a-f]\{64\}\)\$#\1#p" "$RES/d12-t2-signer-taches.log"); une_ligne "$t : sha256 du fichier signé de bookworm" "$l"; SHA_SRC[$t]=$l
    l=$(sed -n "s#^BUNDLE POUSSÉ $t : $REG/tekton/tasks/$t@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C2B"); une_ligne "$t : bundle 16" "$l"; B16[$t]=$l
    l=$(sed -n "s#^OK   C2-21 (avant) tekton/tasks/$t:07d : \(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C2B"); une_ligne "$t : bundle 07d" "$l"; B07[$t]=$l
  done
  t=preparer-builder
  l=$(sed -n "s#^07d-deb-go126/builder/$t.signee.yaml|tekton/tasks/$t|\([0-9a-f]\{64\}\)|\(sha256:[0-9a-f]\{64\}\)|07d.*\$#\1 \2#p" "$BLOC"); une_ligne "$t : ligne de rejeu-bloc.sh" "$l"
  SHA_SRC[$t]=${l% *}; BSV[$t]=${l#* }; B07[$t]=${l#* }; B16[$t]=absent
  for t in $TACHES; do echo "  $t : en service ${BSV[$t]:7:12}…, 16 ${B16[$t]#sha256:}, 07d ${B07[$t]:7:12}…, copie ${SHA_COP[$t]:0:12}…"; done
  l=$(sed -n "s#^BUNDLE POUSSÉ builder-sbuild : $REG/tekton/pipelines/builder-sbuild@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$RES/d12-t2-bundles-pipeline.log"); une_ligne "pipeline : bundle 16-d12" "$l"; PSV=$l
  l=$(sed -n "s#^debian12/pipelines/builder-sbuild.signee.yaml : sha256 \([0-9a-f]\{64\}\)\$#\1#p" "$RES/d12-t2-signer-pipeline.log"); une_ligne "pipeline : sha256 du fichier signé de bookworm" "$l"; SHA_SPI=$l
  l=$(sed -n "s#^BUNDLE POUSSÉ builder-sbuild : $REG/tekton/pipelines/builder-sbuild@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C3B"); une_ligne "pipeline : bundle 16" "$l"; P16=$l
  l=$(sed -n "s#^OK   C3-15 (avant) tekton/pipelines/builder-sbuild:07d : \(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C3B"); une_ligne "pipeline : bundle 07d" "$l"; P07=$l
  echo "  builder-sbuild : en service ${PSV:7:12}…, 16 ${P16:7:12}…, 07d ${P07:7:12}…"
}
etiquettes() { # moment tâche|pipeline… : étiquettes en place, lecture anonyme (« avant » arrête au premier écart, « après » compte)
  local m=$1 f=mesure x; shift
  [ "$m" = après ] || f=attendu
  for x in "$@"; do
    if [ "$x" = builder-sbuild ]; then
      $f "U2-7/U2-11 ($m) tekton/pipelines/$x:16-d12" "$(present "tekton/pipelines/$x:16-d12")" "$PSV"
      $f "U2-7/U2-11 ($m) tekton/pipelines/$x:16" "$(present "tekton/pipelines/$x:16")" "$P16"
      $f "U2-7/U2-11 ($m) tekton/pipelines/$x:07d" "$(present "tekton/pipelines/$x:07d")" "$P07"
    else
      $f "U2-7/U2-11 ($m) tekton/tasks/$x:16-d12" "$(present "tekton/tasks/$x:16-d12")" "$([ "$x" = preparer-builder ] && echo absent || echo "${BSV[$x]}")"
      $f "U2-7/U2-11 ($m) tekton/tasks/$x:16" "$(present "tekton/tasks/$x:16")" "${B16[$x]}"
      $f "U2-7/U2-11 ($m) tekton/tasks/$x:07d" "$(present "tekton/tasks/$x:07d")" "${B07[$x]}"
    fi
  done
}

# --- sec ---
sources() { # U2-1
  local t
  echo "## U2-1 : sources et ancres"
  for t in $TACHES; do
    attendu "U2-1 $t : sha256 de la copie = ligne 2 du journal du banc" "$(sha "${COP[$t]}")" "${SHA_COP[$t]}"
    attendu "U2-1 $t : copie" "$(suivi_git "${COP[$t]}")" "suivi et égal à HEAD"
    attendu "$t en service : sha256 du fichier signé (journal ou rejeu-bloc.sh)" "$(sha "${SRC[$t]}")" "${SHA_SRC[$t]}"
    attendu "$t en service : signature acceptée" "$(verifie task "${SRC[$t]}")" acceptée
  done
  attendu "U2-1 pipeline : copie" "$(suivi_git "$COP_PI")" "suivi et égal à HEAD"
  attendu "U2-1 pipeline : sha256 de la copie = prédictions" "$(sha "$COP_PI")" "$COP_PI_SHA"
  attendu "pipeline en service : sha256 (d12-t2-signer-pipeline.log)" "$(sha "$SRC_PI")" "$SHA_SPI"
  attendu "pipeline en service : signature acceptée" "$(verifie pipeline "$SRC_PI")" acceptée
  for t in $TACHES; do attendu "épingle provisoire de ${POSTE[$t]} = bundle en service de $t" "$(bref "$COP_PI" "${POSTE[$t]}")" "$REG/tekton/tasks/$t@${BSV[$t]}"; done
}
diff_ferme() { # U2-1 : pipeline contre sa source, les tâches, les environnements et les pods du banc (python sur le JSON de yq)
  local x t
  echo "## U2-1 : copie de la pipeline et déclarations des tâches"
  for x in construire:aec0f8c6 prefetch:0f3ce35e preparer:35c7aa2e; do   # préfixes écrits dans les prédictions
    attendu "env-${x%:*}.json du banc, sha256 (8 premiers)" "$(sha "$TB/env-${x%:*}.json" | cut -c1-8)" "${x#*:}"
  done
  yq -o=json '.' "$SRC_PI" > "$T/src-pi.json"; yq -o=json '.' "$COP_PI" > "$T/cop-pi.json"
  for t in $TACHES; do yq -o=json '.' "${COP[$t]}" > "$T/t-$t.json"; done
  python3 -I - "$T" "$TB" <<'PY'
import json, re, sys
T, TB = sys.argv[1:3]
L = lambda f: json.load(open(f))
src, cop = L(T + '/src-pi.json'), L(T + '/cop-pi.json')
ko = []
def ok(lib, v, a):
    print(('OK   ' if v == a else 'KO   ') + 'U2-1 %s : %s' % (lib, v) + ('' if v == a else ' (attendu : %s)' % (a,)))
    if v != a: ko.append(lib)
def clair(o):   # clés vides retirées (« resources: {} ») : même valeur pour Kubernetes
    if isinstance(o, dict): return {k: clair(v) for k, v in o.items() if v not in ({}, None) or k == 'emptyDir'}
    return [clair(x) for x in o] if isinstance(o, list) else o
par = lambda l: {x['name']: x for x in l}
S, C = par(src['spec']['tasks']), par(cop['spec']['tasks'])
ok('tâches de la copie, dans l\'ordre', ' '.join(C), 'prefetch-noble preparer construire publier')
ok('annotations de la copie', len(cop['metadata'].get('annotations', {})), 0)
hors = lambda d: ({k: v for k, v in d['metadata'].items() if k != 'annotations'}, d['apiVersion'], d['kind'], {k: v for k, v in d['spec'].items() if k != 'tasks'})
ok('hors des tâches : égal à la source, annotation exceptée', hors(src) == hors(cop), True)
for n in ('preparer', 'publier'):
    ok('%s : égale à la source hors paramètres' % n, {k: v for k, v in S[n].items() if k != 'params'} == {k: v for k, v in C[n].items() if k != 'params'}, True)
V = lambda n, d=C: {p['name']: p['value'] for p in d[n]['params']}
ok('publier : paramètres qui diffèrent', [k for k in V('publier') if V('publier')[k] != V('publier', S).get(k)], ['image'])
ok('publier : image', V('publier')['image'].split('/', 1)[1], 'builds/builders/sbuild-ubuntu2404')
ok('runAfter', [sorted(C[n].get('runAfter', [])) for n in C], [[], [], ['prefetch-noble', 'preparer'], []])
for n, t, e, cn in (('prefetch-noble', 'prefetch-deb', 'prefetch', 'prefetch'), ('preparer', 'preparer-builder', 'preparer', 'tirer'), ('construire', 'construire-builder', 'construire', 'essai')):
    tache, pod = L('%s/t-%s.json' % (T, t))['spec'], L('%s/pod-%s.json' % (TB, e))['spec']
    env = {x['name']: x['value'] for x in L('%s/env-%s.json' % (TB, e))}
    ok('%s : nom et genre dans taskRef' % n, [p['value'] for p in C[n]['taskRef']['params'] if p['name'] != 'bundle'], [t, 'task'])
    ok('%s : paramètres fournis = déclarés' % n, sorted(V(n)), sorted(p['name'] for p in tache['params']))
    ok('%s : paramètres avec défaut' % n, sum('default' in p for p in tache['params']), 0)
    et = {x['name']: x['value'] for x in tache['steps'][0]['env']}
    ok('%s : variables de la tâche = celles du banc' % n, sorted(et), sorted(env))
    lie = {k: re.fullmatch(r'\$\(params\.([a-z0-9-]+)\)', v) for k, v in et.items()}
    ok('%s : valeurs reçues = banc, à l\'octet' % n, all((V(n)[m.group(1)] if m else et[k]).encode() == env[k].encode() for k, m in lie.items()), True)
    ok('%s : chaque paramètre relié à une variable' % n, sorted(m.group(1) for m in lie.values() if m), sorted(V(n)))
    ok('%s : workspaces fournis = déclarés' % n, sorted(w['name'] for w in C[n]['workspaces']), sorted(w['name'] for w in tache['workspaces']))
    c = par(pod.get('initContainers', []) + pod['containers'])[cn]
    st, tpl = tache['steps'][0], tache.get('stepTemplate') or {}
    ws = {w['name'] for w in tache['workspaces']}
    # montages du banc : ceux des workspaces d'un côté, ceux de la tâche de l'autre (/resultats est propre au banc)
    mw = {m['mountPath'][11:]: (m.get('subPath'), m.get('readOnly', False)) for m in c['volumeMounts'] if m['mountPath'].startswith('/workspace/')}
    ro = {w['name']: w.get('readOnly', False) for w in tache['workspaces']}
    ok('%s : sous-chemins et lecture seule = montages du banc' % n, {w['name']: (w.get('subPath'), ro[w['name']]) for w in C[n]['workspaces']} == mw and set(mw) == ws, True)
    ok('%s : workspace de la pipeline' % n, {w['workspace'] for w in C[n]['workspaces']}, {'sortie'})
    tri = lambda l: sorted(l, key=lambda m: m['mountPath'])
    ok('%s : montages de la tâche = banc' % n, tri(tpl.get('volumeMounts', []) + st.get('volumeMounts', [])) == tri([m for m in c['volumeMounts'] if m['mountPath'] != '/resultats' and not m['mountPath'].startswith('/workspace/')]), True)
    vb = [v for v in pod['volumes'] if v['name'] != 'resultats' and 'persistentVolumeClaim' not in v]
    ok('%s : volumes de la tâche = banc' % n, sorted(tache['volumes'], key=lambda v: v['name']) == sorted(vb, key=lambda v: v['name']), True)
    ok('%s : image = banc' % n, st['image'] == c['image'], True)
    ok('%s : contexte de sécurité = banc' % n, {**tpl.get('securityContext', {}), **st.get('securityContext', {})} == c['securityContext'], True)
    r = clair({**(tpl.get('resources') or {}), **(st.get('resources') or {})})
    if r: ok('%s : ressources = banc' % n, r == c['resources'], True)
    else: print('     %s : ressources non déclarées (défaut de l\'espace), comme prévu' % n)
sys.exit(1 if ko else 0)
PY
}

ZJPID=""
nettoyer() { # Zot jetable arrêté et effacé, authentification effacée ; appelé à la sortie, même en échec
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/u24-t2/zot -delete
  [ ! -e "$T/auth" ] || find ~/.cache/supply-chain-poc/16/u24-t2/auth -mindepth 1 -delete
}
zj_ouvrir() {
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/u24-t2/zot -delete
  ! curl -q -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -q -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/u24-t2/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
zj_temoins() { # U2-2 : fichiers signés en service redonnent leurs bundles ; Zot jetable ouvert
  local t
  for t in $TACHES; do attendu "U2-2 $t : bundle du fichier signé en service" "$(zj_digest "${SRC[$t]}" "tekton/tasks/$t" temoin)" "${BSV[$t]}"; done
  attendu "U2-2 builder-sbuild : bundle du fichier signé en service" "$(zj_digest "$SRC_PI" tekton/pipelines/builder-sbuild temoin)" "$PSV"
}

etape_sec() {
  valeurs; sources; diff_ferme
  trap nettoyer EXIT
  zj_ouvrir; zj_temoins; zj_fermer
  echo "sec : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
  sans_ecart "la fin"
  fin sec
}

# --- contrôles de signature ---
alterer_tache() { sed '0,/set -eu/s//set -e/' "$1" > "$2"; }
controles_tache() { # libellé signé référence : signature, copie altérée, contenu (norme bloquante, stricte relevée), script au bit près
  attendu "U2-6 $1 : signature vérifiée par la clé publique" "$(verifie task "$2")" acceptée
  alterer_tache "$2" "$T/alteree.yaml"
  attendu "U2-6 $1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "U2-6 $1 : copie altérée (set -eu → set -e)" "$(verifie task "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "U2-6 $1 : contenu signé = référence (norme des tâches)" "$(egal norme "$2" "$3")" égal
  attendu "U2-6 $1 : chemins qui diffèrent (norme des tâches)" "$(chemins norme "$2" "$3")" ""
  attendu "U2-6 $1 : script au bit près" "$(cmp -s <(yq '.spec.steps[0].script' "$2") <(yq '.spec.steps[0].script' "$3") && echo égal || echo différent)" égal
  releve_strict "$1" "$2" "$3"
}
controles_pipeline() { # libellé signé référence de vers : signature, copie qui ré-épingle, contenu (normep bloquante, stricte relevée)
  attendu "U2-10 $1 : signature vérifiée par la clé publique" "$(verifie pipeline "$2")" acceptée
  attendu "U2-10 $1 : occurrences de ${4:0:8} à remplacer" "$(grep -c "$4" "$2" || true)" 1
  sed "s/$4/$5/" "$2" > "$T/alteree.yaml"
  attendu "U2-10 $1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "U2-10 $1 : copie qui ré-épingle construire-builder ${5:0:8}" "$(verifie pipeline "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "U2-10 $1 : contenu signé = référence (norme des pipelines)" "$(egal normep "$2" "$3")" égal
  attendu "U2-10 $1 : structure du signé = structure de la référence (norme des pipelines)" "$(structure normep "$2")" "$(structure normep "$3")"
  releve_strict "$1" "$2" "$3"
}
desannoter() { yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$1" > "$2"; }

etape_repetition() { # hôte seul, sans la clé : chemin de signature joué sur les fichiers signés en service
  local t
  precedent sec
  valeurs; sources
  trap nettoyer EXIT
  for t in $TACHES; do desannoter "${SRC[$t]}" "$T/$t-actuel.yaml"; controles_tache "$t (en service)" "${SRC[$t]}" "$T/$t-actuel.yaml"; done
  desannoter "$SRC_PI" "$T/pi-actuel.yaml"
  controles_pipeline "builder-sbuild (en service)" "$SRC_PI" "$T/pi-actuel.yaml" "${BSV[construire-builder]#sha256:}" "${B16[construire-builder]#sha256:}"
  zj_ouvrir; zj_temoins
  for t in $TACHES; do
    attendu "rodage $t : deux poussées, même digest" "$(zj_digest "${SRC[$t]}" "tekton/tasks/$t" a) $(zj_digest "${SRC[$t]}" "tekton/tasks/$t" b)" "${BSV[$t]} ${BSV[$t]}"
  done
  attendu "rodage builder-sbuild : deux poussées, même digest" "$(zj_digest "$SRC_PI" tekton/pipelines/builder-sbuild a) $(zj_digest "$SRC_PI" tekton/pipelines/builder-sbuild b)" "$PSV $PSV"
  zj_fermer
  echo "repetition : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
  sans_ecart "la fin"
  fin repetition
}

# --- VM ---
v() { virsh -c qemu:///system "$@" < /dev/null; }
vm_active() { v list --name | grep -xF "$1" > /dev/null; }
net_actif() { v net-list --name | grep -xF "$NET" > /dev/null; }
etat_vm() { # les trois VM du cluster et le réseau seulement ; aucune autre VM n'est nommée
  local x
  for x in sc-stockage sc-confiance sc-build; do printf '%s %s ; ' "$x" "$(vm_active "$x" && echo allumée || echo éteinte)"; done
  echo "réseau $NET $(net_actif && echo actif || echo inactif) ; mémoire disponible $(mem_dispo) Mo ; /home $(home_libre) Mo libres"
}
mem_dispo() { awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo; }
home_libre() { stat -f -c '%a %S' /home | awk '{print int($1 * $2 / 1048576)}'; }
pod_pret() { # espace préfixe depuis(époque) : « oui » si un pod du préfixe est prêt et a démarré après cette heure
  kc --request-timeout=10s get pods -n "$1" -o json 2> /dev/null | jq -r --arg p "$2" --argjson d "$3" '
    [.items[] | select(.metadata.name | startswith($p)) | select(.metadata.deletionTimestamp == null)
      | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))
      | select(all(.status.containerStatuses[]; (.state.running.startedAt // "1970-01-01T00:00:00Z" | fromdateiso8601) >= $d))] | if length > 0 then "oui" else "non" end' 2> /dev/null || echo non
}
manque() { # depuis(époque) : ce qui ne répond pas encore ; vide si tout répond. Un état d'avant l'arrêt des VM ne compte pas.
  local d=$1 n r x
  [ "$(kc --request-timeout=10s get --raw=/readyz 2> /dev/null || true)" = ok ] || { echo "API"; return; }
  for n in $VMS; do
    r=$(kc --request-timeout=10s get lease -n kube-node-lease "$n" -o jsonpath='{.spec.renewTime}' 2> /dev/null || true)
    [ -n "$r" ] && [ "$(date -d "$r" +%s)" -ge "$d" ] || { printf 'bail-%s ' "$n"; continue; }
    [ "$(kc --request-timeout=10s get node "$n" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2> /dev/null || true)" = True ] || printf 'nœud-%s ' "$n"
  done
  [ "$(pod_pret tekton-pipelines tekton-pipelines-webhook "$d")" = oui ] || printf 'webhook-tekton '
  [ "$(pod_pret kyverno kyverno-admission-controller "$d")" = oui ] || printf 'webhook-kyverno '
  x=$(present tekton/pipelines/builder-sbuild:16-d12 2> /dev/null || true); [ "$x" = "$PSV" ] || printf 'zot '
  x=$(disque); case $x in illisible|aucune) printf 'disque ' ;; esac
  x=$(loki_compte 'sum(count_over_time({noeud="sc-stockage", source="audit-zot"}[5m]))'); [ "$x" != illisible ] || printf 'loki '
}
etape_vm_demarrer() {
  local x d t0 m="" ok2=0
  accord
  precedent sec repetition
  [ ! -e "$T/vm-demarrees" ] || { echo "KO   16/u24-t2/vm-demarrees existe déjà (démarrage déjà fait : une reprise est une nouvelle question)" >&2; exit 1; }
  valeurs
  echo "avant : $(etat_vm)"
  for x in $VMS; do attendu "VM $x définie" "$(v list --all --name | grep -cxF "$x" || true)" 1; done
  x=0; for m in $VMS; do x=$((x + $(v dominfo "$m" | awk '/^Max memory:/ {print int($3 / 1024)}'))); done
  echo "mémoire définie des deux VM : $x Mo ; avec 5500 pour les autres charges et 3000 de marge : $((x + 8500)) Mo"
  [ $((x + 8500)) -le "$MEM_SEUIL" ] || MEM_SEUIL=$((x + 8500))
  m=$(mem_dispo); [ "$m" -ge "$MEM_SEUIL" ] || { echo "KO   mémoire disponible $m Mo sous le seuil de $MEM_SEUIL Mo : rien n'est démarré" >&2; exit 1; }
  x=$(home_libre); [ "$x" -ge "$DISQUE_SEUIL" ] || { echo "KO   /home : $x Mo libres sous le seuil de $DISQUE_SEUIL Mo : rien n'est démarré" >&2; exit 1; }
  echo "OK   seuils de l'hôte : $m Mo de mémoire disponible (seuil $MEM_SEUIL), $x Mo libres sur /home (seuil $DISQUE_SEUIL)"
  : > "$T/vm-demarrees"
  d=$(date -u +%s); t0=$SECONDS
  net_actif || { v net-start "$NET" > /dev/null; echo "réseau $NET démarré à $(date -u +%FT%TZ)"; }
  for x in $VMS; do
    if vm_active "$x"; then echo "$x : déjà allumée, laissée telle quelle (ne sera pas arrêtée)"
    else echo "$x" >> "$T/vm-demarrees"; v start "$x" > /dev/null; echo "$x : démarrée à $(date -u +%FT%TZ)"; fi
  done
  [ "$(grep -c . "$T/vm-demarrees" || true)" = 2 ] || d=0   # VM trouvée allumée : l'heure de démarrage de ses pods ne se juge pas
  while [ $((SECONDS - t0)) -lt 600 ]; do   # deux lectures complètes de suite, à 15 s d'intervalle
    m=$(manque "$d")
    if [ -z "$m" ]; then ok2=$((ok2 + 1)); [ "$ok2" -lt 2 ] || break; else ok2=0; fi
    echo "  $((SECONDS - t0)) s : ${m:-tout répond}"
    sleep 15
  done
  [ "$ok2" -ge 2 ] || { echo "KO   après $((SECONDS - t0)) s, ne répond pas : $m ; rien n'est signé (étape vm-arreter à lancer)" >&2; exit 1; }
  echo "OK   API, deux nœuds, webhooks de Tekton et de Kyverno, Zot, disque et Loki répondent : $((SECONDS - t0)) s après le démarrage"
  echo "après : $(etat_vm)"
  fin vm-demarrer
}
etape_vm_arreter() {
  local x t0 l
  accord
  [ -e "$T/vm-demarrees" ] || { echo "KO   16/u24-t2/vm-demarrees absent : aucune VM démarrée par ce script" >&2; exit 1; }
  l=$(paste -sd' ' "$T/vm-demarrees")
  echo "avant : $(etat_vm)"
  echo "VM démarrées par vm-demarrer, seules arrêtées : ${l:-aucune}"
  t0=$SECONDS
  for x in $l; do if vm_active "$x"; then v shutdown "$x" > /dev/null; echo "$x : arrêt demandé à $(date -u +%FT%TZ)"; else echo "$x : déjà éteinte"; fi; done
  for x in $l; do
    while vm_active "$x" && [ $((SECONDS - t0)) -lt 300 ]; do sleep 3; done
    mesure "$x" "$(vm_active "$x" && echo "encore allumée après $((SECONDS - t0)) s (rien de forcé)" || echo éteinte)" éteinte
  done
  echo "après : $(etat_vm) ; $((SECONDS - t0)) s"
  sans_ecart "la fin"
  fin vm-arreter
}

# --- admission (cluster) ---
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg u "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $u}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $u == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -q -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
loki_compte() { # expression LogQL de compte : nombre (0 si aucune série), « illisible » sinon
  local c; c=$(graf loki "$1")
  [ "$c" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
objets() { # objets Tekton de ces noms dans builds, triés (vide si aucun) ; « illisible » si un get échoue
  local a b c1=0 c2=0
  # shellcheck disable=SC2086
  a=$(kc get task $TACHES -n "$NS" --ignore-not-found -o name 2> "$T/get.err") || c1=$?
  b=$(kc get pipeline builder-sbuild -n "$NS" --ignore-not-found -o name 2>> "$T/get.err") || c2=$?
  [ "$c1" = 0 ] && [ "$c2" = 0 ] || { echo "illisible (codes $c1 $c2)"; return; }
  printf '%s\n%s\n' "$a" "$b" | grep . | sort | paste -sd' ' || true
}
dry_run() { # fichier attendu : stdout jugé, stderr (avertissements) journalisé à part
  local o c=0
  o=$(kc create --dry-run=server -n "$NS" -f "$1" -o name 2> "$T/dry.err") || c=$?
  sed 's/^/     stderr | /' "$T/dry.err" | cut -c1-220
  attendu "U2-5 dry-run serveur ${1##*/}" "$o (code $c)" "$2 (code 0)"
}

etape_admission() {
  local d n x t
  accord
  precedent sec repetition vm-demarrer
  valeurs; sources; diff_ferme
  d=$(date -u +%s)
  for x in $VMS; do attendu "U2-4 nœud $x Ready" "$(kc get node "$x" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')" True; done
  attendu "U2-4 objets de ces noms dans $NS, avant" "$(objets)" ""
  for t in $TACHES; do dry_run "${COP[$t]}" "task.tekton.dev/$t"; done
  dry_run "$COP_PI" pipeline.tekton.dev/builder-sbuild
  attendu "U2-4 objets de ces noms dans $NS, après" "$(objets)" ""
  echo "## U2-7 : étiquettes du vrai Zot, lues avant toute signature (anonyme)"
  for t in $TACHES; do attendu "U2-7 tekton/tasks/$t:$ETIQ" "$(present "tekton/tasks/$t:$ETIQ")" absent; done
  attendu "U2-7 tekton/pipelines/builder-sbuild:$ETIQ" "$(present "tekton/pipelines/builder-sbuild:$ETIQ")" absent
  # shellcheck disable=SC2086
  etiquettes avant $TACHES builder-sbuild
  echo "## audit de l'API dans Loki (relevé, non compté ; délai d'ingestion)"
  for _ in $(seq 1 8); do
    sleep 15
    n=$(( $(date -u +%s) - d + 60 ))
    x=$(loki_compte "sum(count_over_time({noeud=\"sc-confiance\", source=\"audit-k8s\"} |= \"dryRun\" | json | objectRef_namespace=\"$NS\" | verb=\"create\" | objectRef_resource=~\"tasks|pipelines\" [${n}s]))")
    [ "$x" != illisible ] && [ "$x" -ge 4 ] 2> /dev/null && break
  done
  echo "relevé (non compté) lignes d'audit de l'API, create en dry-run de tasks ou pipelines dans $NS : $x (quatre essais joués)"
  echo "admission : rien créé"
  sans_ecart "la fin"
  fin admission
}

# --- signer-taches ---
etape_signer_taches() {
  local t s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  for t in $TACHES; do [ ! -e "$U/taches/$t.signee.yaml" ] || { echo "KO   déjà écrit (jamais refait) : ubuntu2404/taches/$t.signee.yaml" >&2; exit 1; }; done
  precedent sec repetition vm-demarrer admission
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; sources
  trap nettoyer EXIT
  for t in $TACHES; do
    s=$T/$t-signee.yaml
    echo "## $t"
    if [ -s "$s" ]; then
      echo "U2-6 $t : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    else
      timeout 120 tkn task sign "${COP[$t]}" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn task sign $t" >&2; exit 1; }
      echo "U2-6 $t : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    fi
    controles_tache "$t" "$s" "${COP[$t]}"
  done
  zj_ouvrir; zj_temoins
  for t in $TACHES; do
    a=$(zj_digest "$T/$t-signee.yaml" "tekton/tasks/$t" a); b=$(zj_digest "$T/$t-signee.yaml" "tekton/tasks/$t" b)
    attendu "U2-8 $t : deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
    echo "BUNDLE PRÉDIT $t : $REG/tekton/tasks/$t@$a"
  done
  zj_fermer
  for t in $TACHES; do
    cp "$T/$t-signee.yaml" "$U/taches/$t.signee.yaml"
    echo "ubuntu2404/taches/$t.signee.yaml : sha256 $(sha "$U/taches/$t.signee.yaml")"
  done
  sans_ecart "la fin"
  fin signer-taches
}

# --- vrai Zot ---
present() { # dépôt:étiquette ou dépôt@digest : digest si présent (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane digest "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$T/crane.err" | head -c 160 | tr '\n' ' ')" >&2; exit 1; fi
}
catalogue() { # dépôts triés, lecture anonyme ; arrêt si illisible ou vide
  curl -q -sS --noproxy '*' --cacert "$CA" --max-time 30 "https://$REG_HOTE/v2/_catalog?n=10000" > "$T/catalogue.json" 2> /dev/null || { echo "KO   catalogue illisible" >&2; exit 1; }
  jq -r '.repositories[]' "$T/catalogue.json" | sort > "$1"
  [ -s "$1" ] || { echo "KO   catalogue vide" >&2; exit 1; }
}
disque() { # « point=valeur » par système de fichiers de sc-stockage
  local c; c=$(graf prometheus 'disque_utilise_ratio')
  [ "$c" = 200 ] || { echo "illisible"; return; }
  jq -r '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels.point)=\(.data.values[1][0])"] | if length == 0 then "aucune" else join(" ") end' "$T/r.json"
}
audit_depots() { # motif fenêtre-début : lignes d'audit de Zot qui citent les dépôts du motif (compte seulement)
  loki_compte "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |~ \"$1\" [$(( $(date -u +%s) - $2 ))s]))"
}
predit_de() { # journal nom : digest de la ligne BUNDLE PRÉDIT (une seule exigée)
  local l; l=$(sed -n "s#^BUNDLE PRÉDIT $2 : .*@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$1")
  attendu "$2 : une ligne BUNDLE PRÉDIT dans ${1##*/}" "$(grep -c . <<< "$l")" 1 > /dev/null; echo "$l"
}
pousser() { # fichier dépôt prédit libellé : deux poussées (première égale au prédit, arrêt fermé sinon) ; ligne BUNDLE POUSSÉ
  local d1 d2
  d1=$(bundle "$1" "$2" "$ETIQ")
  attendu "$4 $2 : première poussée, digest égal au digest prédit (arrêt fermé sinon)" "$d1" "$3"
  d2=$(bundle "$1" "$2" "$ETIQ")
  mesure "$4 $2 : seconde poussée, même digest" "$d2" "$d1"
  echo "BUNDLE POUSSÉ ${2##*/} : $REG/$2@$d1"
}
jamais_deplacee() { # dépôt prédit : 16-u24 absente, ou déjà sur le digest prédit ; arrêt sinon
  local d; d=$(present "$1:$ETIQ")
  [ "$d" = absent ] || [ "$d" = "$2" ] || { echo "KO   $1:$ETIQ déjà sur $d (attendu : absent ou $2) ; jamais déplacée" >&2; exit 1; }
  echo "U2-7 $1:$ETIQ avant : $d"
}
premier_passage() { # étape : une poussée déjà tentée ne se rejoue pas sans nouvelle question
  [ -z "$(find "$RES" -maxdepth 1 -name "u24-t2-$1-passage*.log")" ] || { echo "KO   $1 déjà passé une fois : une nouvelle poussée dépasse l'accord, question au propriétaire" >&2; exit 1; }
}
ouvrir_auth() { (umask 077 && mkdir -p "$T/auth/docker"); auth_zot "$T/auth/docker/config.json"; }
fermer_auth() {
  find ~/.cache/supply-chain-poc/16/u24-t2/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
}

etape_bundles_taches() {
  local t d av dav
  accord
  precedent sec repetition vm-demarrer admission signer-taches
  premier_passage bundles-taches
  valeurs; sources
  trap nettoyer EXIT
  for t in $TACHES; do
    attendu "$t : fichier signé" "$(suivi_git "$U/taches/$t.signee.yaml")" "suivi et égal à HEAD"
    controles_tache "$t" "$U/taches/$t.signee.yaml" "${COP[$t]}"
    PREDIT[$t]=$(predit_de "$J_ST" "$t")
  done
  zj_ouvrir; zj_temoins
  for t in $TACHES; do attendu "U2-8 $t : digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$U/taches/$t.signee.yaml" "tekton/tasks/$t" c)" "${PREDIT[$t]}"; done
  zj_fermer
  echo "## avant les poussées (lectures anonymes de Zot, Grafana)"
  for t in $TACHES; do jamais_deplacee "tekton/tasks/$t" "${PREDIT[$t]}"; done
  attendu "U2-7 tekton/pipelines/builder-sbuild:$ETIQ avant" "$(present "tekton/pipelines/builder-sbuild:$ETIQ")" absent
  # shellcheck disable=SC2086
  etiquettes avant $TACHES builder-sbuild
  # état initial, gardé pour bundles-pipeline (U2-11, U2-12)
  catalogue "$T/catalogue-initial"; echo "dépôts au catalogue : $(grep -c . "$T/catalogue-initial")"
  echo $(( $(date -u +%s) - 600 )) > "$T/fenetre-initiale"
  : > "$T/audit-initial"
  for d in tekton/tasks/prefetch-deb tekton/tasks/preparer-builder tekton/tasks/construire-builder tekton/pipelines/builder-sbuild; do
    av=$(audit_depots "$d" "$(cat "$T/fenetre-initiale")")
    [ "$av" != illisible ] || { echo "KO   Loki illisible avant les poussées" >&2; exit 1; }
    echo "$d $av" >> "$T/audit-initial"; echo "U2-12 lignes d'audit de Zot qui citent $d, avant : $av"
  done
  dav=$(disque); case $dav in illisible|aucune) echo "KO   disque illisible avant les poussées" >&2; exit 1 ;; esac
  echo "$dav" > "$T/disque-initial"; echo "U2-12 disque avant : $dav"
  sans_ecart "les poussées"
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  ouvrir_auth
  for t in $TACHES; do sans_ecart "la poussée de $t"; pousser "$U/taches/$t.signee.yaml" "tekton/tasks/$t" "${PREDIT[$t]}" U2-8; done
  fermer_auth
  echo "## après"
  for t in $TACHES; do mesure "U2-11 tekton/tasks/$t:$ETIQ (anonyme)" "$(present "tekton/tasks/$t:$ETIQ")" "${PREDIT[$t]}"; done
  # shellcheck disable=SC2086
  etiquettes après $TACHES
  sans_ecart "la fin"
  fin bundles-taches
}

# --- signer-pipeline ---
rendre_pipeline() { # U2-9 : copie dont seules les trois épingles changent (par nom de tâche)
  local l t
  attendu "journal de bundles-taches" "$(suivi_git "$J_BT")" "suivi et égal à HEAD"
  cp "$COP_PI" "$T/pi.yaml"
  for t in $TACHES; do
    l=$(sed -n "s#^BUNDLE POUSSÉ $t : $REG/tekton/tasks/$t@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_BT")
    une_ligne "U2-9 $t : BUNDLE POUSSÉ dans ${J_BT##*/}" "$l"
    attendu "U2-9 $t : égal au digest prédit (journal de signer-taches)" "$l" "$(predit_de "$J_ST" "$t")"
    NOUVEAU[$t]=$l
    N=${POSTE[$t]} V=$REG/tekton/tasks/$t@$l yq -i '(.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value) = strenv(V)' "$T/pi.yaml"
    attendu "U2-9 épingle de ${POSTE[$t]}" "$(bref "$T/pi.yaml" "${POSTE[$t]}")" "$REG/tekton/tasks/$t@$l"
  done
  for t in $TACHES; do
    attendu "U2-9 occurrences de ${BSV[$t]:7:8} ($t, provisoire)" "$(grep -c "${BSV[$t]#sha256:}" "$T/pi.yaml" || true)" 0
    attendu "U2-9 occurrences de ${NOUVEAU[$t]:7:8} ($t)" "$(grep -c "${NOUVEAU[$t]#sha256:}" "$T/pi.yaml" || true)" 1
  done
  attendu "U2-9 chemins qui diffèrent entre copie et rendu" "$(chemins norme "$COP_PI" "$T/pi.yaml")" "$EPINGLES"
  echo "rendu builder-sbuild : $(wc -l < "$T/pi.yaml") lignes, sha256 $(sha "$T/pi.yaml")"
}
EPINGLES="spec.tasks.0.taskRef.params.0.value spec.tasks.1.taskRef.params.0.value spec.tasks.2.taskRef.params.0.value"

etape_signer_pipeline() {
  local t s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  [ ! -e "$U/pipelines/builder-sbuild.signee.yaml" ] || { echo "KO   déjà écrit (jamais refait) : ubuntu2404/pipelines/builder-sbuild.signee.yaml" >&2; exit 1; }
  precedent sec repetition vm-demarrer admission signer-taches bundles-taches
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; sources
  trap nettoyer EXIT
  rendre_pipeline
  for t in $TACHES; do attendu "U2-9 tekton/tasks/$t:$ETIQ servie par le vrai Zot (anonyme)" "$(present "tekton/tasks/$t:$ETIQ")" "${NOUVEAU[$t]}"; done
  s=$T/pi-signee.yaml
  if [ -s "$s" ]; then
    echo "U2-10 builder-sbuild : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  else
    timeout 120 tkn pipeline sign "$T/pi.yaml" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn pipeline sign" >&2; exit 1; }
    echo "U2-10 builder-sbuild : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  fi
  controles_pipeline builder-sbuild "$s" "$T/pi.yaml" "${NOUVEAU[construire-builder]#sha256:}" "${BSV[construire-builder]#sha256:}"
  attendu "U2-10 contenu signé et copie, chemins qui diffèrent" "$(chemins normep "$s" "$COP_PI")" "$EPINGLES"
  zj_ouvrir; zj_temoins
  a=$(zj_digest "$s" tekton/pipelines/builder-sbuild a); b=$(zj_digest "$s" tekton/pipelines/builder-sbuild b)
  attendu "U2-8 builder-sbuild : deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
  echo "BUNDLE PRÉDIT builder-sbuild : $REG/tekton/pipelines/builder-sbuild@$a"
  zj_fermer
  cp "$s" "$U/pipelines/builder-sbuild.signee.yaml"
  echo "ubuntu2404/pipelines/builder-sbuild.signee.yaml : sha256 $(sha "$U/pipelines/builder-sbuild.signee.yaml")"
  sans_ecart "la fin"
  fin signer-pipeline
}

etape_bundles_pipeline() {
  local d p av ap dav dap f x t
  accord
  precedent sec repetition vm-demarrer admission signer-taches bundles-taches signer-pipeline
  premier_passage bundles-pipeline
  valeurs; sources
  trap nettoyer EXIT
  rendre_pipeline
  f=$U/pipelines/builder-sbuild.signee.yaml
  attendu "builder-sbuild : fichier signé" "$(suivi_git "$f")" "suivi et égal à HEAD"
  controles_pipeline builder-sbuild "$f" "$T/pi.yaml" "${NOUVEAU[construire-builder]#sha256:}" "${BSV[construire-builder]#sha256:}"
  p=$(predit_de "$J_SP" builder-sbuild)
  zj_ouvrir; zj_temoins
  attendu "U2-8 digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$f" tekton/pipelines/builder-sbuild c)" "$p"
  zj_fermer
  for x in catalogue-initial fenetre-initiale audit-initial disque-initial; do [ -s "$T/$x" ] || { echo "KO   état initial de bundles-taches absent : $x" >&2; exit 1; }; done
  echo "## avant les poussées (lectures anonymes de Zot)"
  jamais_deplacee tekton/pipelines/builder-sbuild "$p"
  etiquettes avant builder-sbuild
  sans_ecart "les poussées"
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  ouvrir_auth
  pousser "$f" tekton/pipelines/builder-sbuild "$p" U2-8
  fermer_auth
  echo "## après"
  mesure "U2-11 tekton/pipelines/builder-sbuild:$ETIQ (anonyme)" "$(present "tekton/pipelines/builder-sbuild:$ETIQ")" "$p"
  for t in $TACHES; do mesure "U2-11 tekton/tasks/$t:$ETIQ (anonyme)" "$(present "tekton/tasks/$t:$ETIQ")" "${NOUVEAU[$t]}"; done
  # shellcheck disable=SC2086
  etiquettes après $TACHES builder-sbuild
  catalogue "$T/catalogue-final"
  mesure "U2-11 dépôts nouveaux au catalogue (depuis bundles-taches)" "$(comm -13 "$T/catalogue-initial" "$T/catalogue-final" | grep -c . || true)" 0
  mesure "U2-11 dépôts disparus du catalogue (depuis bundles-taches)" "$(comm -23 "$T/catalogue-initial" "$T/catalogue-final" | grep -c . || true)" 0
  while read -r d av; do
    for _ in $(seq 1 8); do
      ap=$(audit_depots "$d" "$(cat "$T/fenetre-initiale")")
      [ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && break
      sleep 15
    done
    echo "U2-12 lignes d'audit de Zot qui citent $d, après : $ap (avant bundles-taches : $av)"
    mesure "U2-12 $d : audit en hausse" "$([ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && echo hausse || echo "pas de hausse")" hausse
  done < "$T/audit-initial"
  dav=$(cat "$T/disque-initial"); dap=$(disque); echo "U2-12 disque après : $dap (avant bundles-taches : $dav)"
  mesure "U2-12 écart du disque au plus 0,001 (par point)" "$(python3 -I -c '
import sys
a = dict(x.split("=") for x in sys.argv[1].split()); b = dict(x.split("=") for x in sys.argv[2].split())
print("oui" if a.keys() == b.keys() and all(abs(float(b[k]) - float(a[k])) <= 0.001 for k in a) else "non")' "$dav" "$dap" 2> /dev/null || echo illisible)" oui
  mesure "U2-13 taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml poc/bricks/07d-deb-go126/rejeu-bloc.sh && echo inchangés || echo modifiés)" inchangés
  echo "aucun appel au cluster dans cette étape"
  sans_ecart "la fin"
  fin bundles-pipeline
}

e=${1:?étape : sec, repetition, vm-demarrer, admission, signer-taches, bundles-taches, signer-pipeline, bundles-pipeline ou vm-arreter}
j=$RES/u24-t2-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
case $e in
  sec|repetition|vm-demarrer|admission|signer-taches|bundles-taches|signer-pipeline|bundles-pipeline|vm-arreter)
    { echo "# u24-t2.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"; "etape_${e//-/_}"; } 2>&1 \
      | sed -u '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed -u "s#$HOME#~#g" | tee "$j" ;;   # échec : pipefail et set -e
  *) echo "étape inconnue : $e" >&2; exit 2 ;;
esac
