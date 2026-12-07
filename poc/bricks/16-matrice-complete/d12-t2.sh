#!/usr/bin/env bash
# Brique 16, Debian 12 : jalon T, envoi 2 (prédictions : resultats/d12-t2-predictions.md, commitées avant ce script ; accord
# « Tout lancer (Reco.) », 2026-12-07T17:43:07Z, question 17:07:03Z). Modèle : C2 (tâches) et C3 (pipelines), fusionnés.
#   sec              hôte seul : T2-1 à T2-7 (sources, diff fermé de la copie de la pipeline par nom, croisement avec les tâches,
#                    paramètres égaux au banc, runAfter, témoins dans un Zot jetable 127.0.0.1:5078, effacé)
#   repetition       hôte seul, sans la clé : chemin de signature joué sur les fichiers signés en service (C2, C3)
#   admission        cluster, ACCORD : get --ignore-not-found avant et après, trois create --dry-run=server dans builds (rien
#                    créé) ; compte de l'audit de l'API dans Loki (Grafana, compte auditeur), relevé sans être compté
#   signer-taches    hôte, ACCORD : deux tkn task sign (clé lue par tkn seul), contrôles, digests prédits (Zot jetable),
#                    fichiers sous debian12/taches/ ; à commiter avant bundles-taches
#   bundles-taches   vrai Zot, ACCORD : quatre poussées par poc-ecriture, étiquette 16-d12 ; état initial gardé pour la fin
#   signer-pipeline  lecture anonyme du vrai Zot, rendu (deux épingles changées par nom de tâche), tkn pipeline sign, contrôles,
#                    digest prédit, fichier sous debian12/pipelines/ ; à commiter avant bundles-pipeline
#   bundles-pipeline vrai Zot, ACCORD : deux poussées, relectures, catalogue, audit et disque par Grafana
# Toute mesure en écart arrête avant la poussée qui suit (règle de C3, cb47260d). Ni pod, ni ssh, ni VM.
# Usage (racine du dépôt) : DISTRO=rke2 ACCORD='…' mise exec -- bash poc/bricks/16-matrice-complete/d12-t2.sh <étape>
#   (journal resultats/d12-t2-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, O, S, P, KUBECONFIG, auth_zot, bundle
B=$repo/poc/bricks
AA=$h/auto-amorcage
RES=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/t2
TB=$HOME/.cache/supply-chain-poc/16/t   # fichiers d'environnement joués par le banc de T
COP_PI=$h/debian12/pipelines/builder-sbuild.yaml
SRC_PI=$AA/pipelines/builder-sbuild.signee.yaml
LISTE=$h/debian12/chroot-bookworm.txt
LISTE_SHA=66cb6aec7e3036d6f5c7b94a50c75094d3846c177a2485de2989f16b34c7891f
RELEVE=$RES/d12-releve-reseau.log
RSANTE=$RES/d12-sante-reseau.log
J_BANC=$RES/d12-t-banc.log
J_C2B=$AA/c2-taches-bundles.log
J_C2S=$AA/c2-taches-signer.log
J_C3B=$AA/c3-pipelines-bundles.log
J_C3S=$AA/c3-pipelines-signer.log
J_ST=$RES/d12-t2-signer-taches.log
J_BT=$RES/d12-t2-bundles-taches.log
J_SP=$RES/d12-t2-signer-pipeline.log
PUB=$P/taches.pub
CA=$P/ca-poc.crt
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
ETIQ=16-d12
TACHES="prefetch-deb construire-builder"
declare -A COP=([prefetch-deb]=$h/debian12/taches/prefetch-deb.yaml [construire-builder]=$h/debian12/taches/construire-builder.yaml)
declare -A SRC=([prefetch-deb]=$AA/taches/prefetch-deb.signee.yaml [construire-builder]=$AA/taches/construire-builder.signee.yaml)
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
releve_strict() { # libellé a b : comparaison stricte relevée sans être comptée (T2-13, T2-20)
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
    f=$RES/d12-t2-$x.log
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
  l=$(sed -n '2s/^OK   copies jugées par sec (sha256 du marqueur) : \([0-9a-f]\{64\}\) \([0-9a-f]\{64\}\)$/\1 \2/p' "$J_BANC")
  une_ligne "sha256 des copies, ligne 2 de ${J_BANC##*/}" "$l"
  SHA_COP[prefetch-deb]=${l% *}; SHA_COP[construire-builder]=${l#* }
  for t in $TACHES; do
    l=$(sed -n "s#^BUNDLE POUSSÉ $t : $REG/tekton/tasks/$t@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C2B"); une_ligne "$t : bundle 16 (BUNDLE POUSSÉ, C2)" "$l"; B16[$t]=$l
    l=$(sed -n "s#^OK   C2-21 (avant) tekton/tasks/$t:07d : \(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C2B"); une_ligne "$t : bundle 07d (C2-21 avant)" "$l"; B07[$t]=$l
    l=$(sed -n "s#^taches/$t.signee.yaml : sha256 \([0-9a-f]\{64\}\)\$#\1#p" "$J_C2S"); une_ligne "$t : sha256 du fichier signé de C2" "$l"; SHA_SRC[$t]=$l
    echo "  $t : 16 ${B16[$t]:7:12}…, 07d ${B07[$t]:7:12}…, copie ${SHA_COP[$t]:0:12}…"
  done
  l=$(sed -n "s#^BUNDLE POUSSÉ builder-sbuild : $REG/tekton/pipelines/builder-sbuild@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C3B"); une_ligne "pipeline : bundle 16 (C3)" "$l"; P16=$l
  l=$(sed -n "s#^OK   C3-15 (avant) tekton/pipelines/builder-sbuild:07d : \(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C3B"); une_ligne "pipeline : bundle 07d (C3-15 avant)" "$l"; P07=$l
  l=$(sed -n "s#^pipelines/builder-sbuild.signee.yaml : sha256 \([0-9a-f]\{64\}\)\$#\1#p" "$J_C3S"); une_ligne "pipeline : sha256 du fichier signé de C3" "$l"; SHA_SPI=$l
  echo "  builder-sbuild : 16 ${P16:7:12}…, 07d ${P07:7:12}…"
  # valeurs du chroot redérivées comme valeurs() de d12-t.sh (journaux de relevé et liste), jamais recopiées
  I_MAIN=$(sed -n 's#^  https://\(snapshot\.debian\.org/archive/debian/[0-9]*T[0-9]*Z\)/dists/bookworm/InRelease : .*#http://\1#p' "$RELEVE" | head -n 1)
  I_SEC=$(sed -n 's#^  https://\(snapshot\.debian\.org/archive/debian-security/[0-9]*T[0-9]*Z\)/dists/bookworm-security/InRelease : .*#http://\1#p' "$RSANTE" | head -n 1)
  R_MAIN=$(grep -m1 "sha256 de l'InRelease égal à celui de J1" "$RELEVE" | grep -oE '[0-9a-f]{64}')
  R_SEC=$(grep -m1 "sha256 de l'InRelease :" "$RSANTE" | grep -oE '[0-9a-f]{64}')
  L_CHROOT=$(awk '{print $4, $5, $6}' "$LISTE")
  for l in I_MAIN I_SEC R_MAIN R_SEC L_CHROOT; do [ -n "${!l}" ] || { echo "KO   valeur vide : $l" >&2; exit 1; }; done
  attendu "liste du chroot (L1b)" "$(sha "$LISTE")" "$LISTE_SHA"
  echo "  chroot : $I_MAIN ($R_MAIN) ; $I_SEC ($R_SEC) ; liste $(grep -c . <<< "$L_CHROOT") lignes"
}
declare -A SHA_COP B16 B07 SHA_SRC PREDIT NOUVEAU

# --- sec ---
sources() { # T2-1, T2-2
  local t
  echo "## T2-1 et T2-2 : sources et ancres"
  for t in $TACHES; do
    attendu "T2-1 $t : sha256 de la copie = ligne 2 du journal du banc" "$(sha "${COP[$t]}")" "${SHA_COP[$t]}"
    attendu "T2-1 $t : copie" "$(suivi_git "${COP[$t]}")" "suivi et égal à HEAD"
    attendu "$t : sha256 du fichier signé de C2 (journal)" "$(sha "${SRC[$t]}")" "${SHA_SRC[$t]}"
    attendu "$t : signature de C2 acceptée" "$(verifie task "${SRC[$t]}")" acceptée
  done
  attendu "T2-1 pipeline : copie" "$(suivi_git "$COP_PI")" "suivi et égal à HEAD"
  echo "     copie de la pipeline : $(wc -l < "$COP_PI") lignes, sha256 $(sha "$COP_PI")"
  attendu "T2-2 pipeline en service : sha256 (c3-pipelines-signer.log)" "$(sha "$SRC_PI")" "$SHA_SPI"
  attendu "T2-2 pipeline en service : signature acceptée" "$(verifie pipeline "$SRC_PI")" acceptée
}
diff_ferme() { # T2-3, T2-4, T2-5, T2-6 : jugés en python sur le JSON (yq), par nom de tâche, de paramètre et de workspace
  echo "## T2-3 à T2-6 : copie de la pipeline (diff fermé par nom, croisement, valeurs, runAfter)"
  [ -e "$TB/env-prefetch-chroot.json" ] && [ -e "$TB/env-construire.json" ] || { echo "KO   fichiers d'environnement du banc absents de ~/.cache/supply-chain-poc/16/t" >&2; exit 1; }
  echo "     env-prefetch-chroot.json : sha256 $(sha "$TB/env-prefetch-chroot.json"), écrit le $(date -u -r "$TB/env-prefetch-chroot.json" +%FT%TZ) ; env-construire.json : sha256 $(sha "$TB/env-construire.json"), écrit le $(date -u -r "$TB/env-construire.json" +%FT%TZ) (banc : 12:49:02Z à 12:55:58Z)"
  yq -o=json '.' "$SRC_PI" > "$T/src-pi.json"; yq -o=json '.' "$COP_PI" > "$T/cop-pi.json"
  yq -o=json '.' "${COP[prefetch-deb]}" > "$T/t-pf.json"; yq -o=json '.' "${COP[construire-builder]}" > "$T/t-cb.json"
  jq -n --arg im "$I_MAIN" --arg rm "$R_MAIN" --arg is "$I_SEC" --arg rs "$R_SEC" --arg l "$L_CHROOT" \
    '{instantane: $im, inrelease: $rm, "instantane-securite": $is, "inrelease-securite": $rs, liste: $l}' > "$T/derive.json"
  python3 -I - "$T/src-pi.json" "$T/cop-pi.json" "$T/t-pf.json" "$T/t-cb.json" "$TB/env-prefetch-chroot.json" "$TB/env-construire.json" "$T/derive.json" <<'PY'
import json, sys
src, cop, tpf, tcb, epc, ec, der = (json.load(open(f)) for f in sys.argv[1:8])
ko = []
def ok(lib, v, a):
    print(('OK   ' if v == a else 'KO   ') + '%s : %s' % (lib, v) + ('' if v == a else ' (attendu : %s)' % (a,)))
    if v != a: ko.append(lib)
def plat(o, p=''):
    if isinstance(o, dict):
        for k, v in o.items(): yield from plat(v, p + '/' + k)
    elif isinstance(o, list):
        if all(isinstance(x, dict) and 'name' in x for x in o):
            for x in o: yield from plat({k: v for k, v in x.items() if k != 'name'}, p + '[' + x['name'] + ']')
        else: yield p, json.dumps(o)
    else: yield p, o
S = {t['name']: t for t in src['spec']['tasks']}; C = {t['name']: t for t in cop['spec']['tasks']}
ok('T2-3 tâches de la copie, dans l\'ordre', ' '.join(C), 'prefetch prefetch-chroot preparer construire publier')
att = {'prefetch': [], 'preparer': [],
       'construire': ['/params[inrelease-chroot]/value', '/params[inrelease-securite]/value', '/params[instantane-chroot]/value',
                      '/params[instantane-securite]/value', '/params[liste-chroot]/value', '/runAfter', '/workspaces[chroot]/subPath',
                      '/workspaces[chroot]/workspace'],
       'publier': ['/params[image]/value']}
for n, a in att.items():
    x = dict(plat(S[n])); y = dict(plat(C[n]))
    ok('T2-3 %s : chemins différents de la source' % n, ' '.join(sorted(k for k in set(x) | set(y) if x.get(k) != y.get(k))), ' '.join(a))
ok('T2-3 prefetch-chroot : chemins (tâche neuve)', len(dict(plat(C['prefetch-chroot']))), 13)
ok('T2-3 prefetch-chroot : taskRef égal à celui de prefetch (épingle provisoire)', C['prefetch-chroot']['taskRef'] == S['prefetch']['taskRef'], True)
s2 = {k: v for k, v in src.items() if k != 'spec'}; c2 = {k: v for k, v in cop.items() if k != 'spec'}
s2['metadata'] = {k: v for k, v in s2['metadata'].items() if k != 'annotations'}
ok('T2-3 hors des tâches : égal, annotation de signature exceptée', s2 == c2 and {k: v for k, v in src['spec'].items() if k != 'tasks'} == {k: v for k, v in cop['spec'].items() if k != 'tasks'}, True)
ok('T2-3 annotations de la copie', len(cop['metadata'].get('annotations', {})), 0)
ok('T2-3 publier : image', [p['value'] for p in C['publier']['params'] if p['name'] == 'image'][0].rsplit('/', 3)[1:], ['builds', 'builders', 'sbuild-debian12'])
for n, t in (('prefetch-chroot', tpf), ('construire', tcb)):
    dp = sorted(p['name'] for p in t['spec']['params']); fp = sorted(p['name'] for p in C[n]['params'])
    ok('T2-4 %s : paramètres fournis = déclarés (par nom)' % n, fp, dp)
    ok('T2-4 %s : paramètres déclarés sans défaut' % n, sum('default' in p for p in t['spec']['params']), 0)
    ok('T2-4 %s : workspaces fournis = déclarés (par nom)' % n, sorted(w['name'] for w in C[n]['workspaces']), sorted(w['name'] for w in t['spec']['workspaces']))
ok('T2-4 publier lit DIGEST_CONSTRUIT, déclaré par la copie de construire-builder',
   [p['value'] for p in C['publier']['params'] if p['name'] == 'digest'] == ['$(tasks.construire.results.DIGEST_CONSTRUIT)'] and [r['name'] for r in tcb['spec']['results']] == ['DIGEST_CONSTRUIT'], True)
ok('T2-4 workspace chroot de construire', [(w['workspace'], w.get('subPath')) for w in C['construire']['workspaces'] if w['name'] == 'chroot'], [('sortie', 'bookworm/miroir')])
ok('T2-4 workspace sortie de prefetch-chroot', [(w['workspace'], w.get('subPath')) for w in C['prefetch-chroot']['workspaces']], [('sortie', 'bookworm')])
P = lambda n: {p['name']: p['value'] for p in C[n]['params']}
E = lambda e: {x['name']: x['value'] for x in e}
ep, ecn, pc, k = E(epc), E(ec), P('prefetch-chroot'), P('construire')
m = {'instantane': 'INSTANTANE', 'inrelease': 'INRELEASE', 'instantane-securite': 'INSTANTANE_SECURITE', 'inrelease-securite': 'INRELEASE_SECURITE', 'liste': 'LISTE'}
for p, e in m.items():
    ok('T2-5 prefetch-chroot %s = banc (octets)' % p, pc[p] == ep[e], True)
    ok('T2-5 prefetch-chroot %s = valeur redérivée' % p, pc[p] == der[p], True)
mc = {'instantane-chroot': ('INSTANTANE_CHROOT', 'instantane'), 'inrelease-chroot': ('INRELEASE_CHROOT', 'inrelease'),
      'instantane-securite': ('INSTANTANE_SECURITE', 'instantane-securite'), 'inrelease-securite': ('INRELEASE_SECURITE', 'inrelease-securite'),
      'liste-chroot': ('LISTE_CHROOT', 'liste')}
for p, (e, d) in mc.items():
    ok('T2-5 construire %s = banc (octets)' % p, k[p] == ecn[e], True)
    ok('T2-5 construire %s = valeur redérivée' % p, k[p] == der[d], True)
ok('T2-5 listes de bookworm : octets, saut de ligne final', (len(k['liste-chroot'].encode()), k['liste-chroot'].endswith('\n')), (len(ecn['LISTE_CHROOT'].encode()), False))
mt = {'instantane': 'INSTANTANE', 'inrelease': 'INRELEASE', 'liste': 'LISTE', 'amorce': 'AMORCE_PAQUETS', 'sde': 'SDE', 'inclure': 'INCLURE', 'go-sha256': 'GO_SHA256'}
for p, e in mt.items():
    ok('T2-5 construire %s = banc (au saut de ligne final près)' % p, k[p].rstrip('\n') == ecn[e], True)
print('     liste trixie : %d octets dans la pipeline (saut final : %s), %d joués par le banc' % (len(k['liste'].encode()), k['liste'].endswith('\n'), len(ecn['LISTE'].encode())))
ok('T2-6 runAfter de prefetch-chroot', C['prefetch-chroot'].get('runAfter'), ['prefetch'])
ok('T2-6 runAfter de construire', sorted(C['construire'].get('runAfter', [])), ['prefetch', 'prefetch-chroot', 'preparer'])
sys.exit(1 if ko else 0)
PY
  attendu "épingle provisoire de prefetch-chroot = bundle 16 de prefetch-deb" "$(bref "$COP_PI" prefetch-chroot)" "$REG/tekton/tasks/prefetch-deb@${B16[prefetch-deb]}"
  attendu "épingle provisoire de construire = bundle 16 de construire-builder" "$(bref "$COP_PI" construire)" "$REG/tekton/tasks/construire-builder@${B16[construire-builder]}"
  attendu "épingle de prefetch (trixie) = bundle 16 de prefetch-deb" "$(bref "$COP_PI" prefetch)" "$REG/tekton/tasks/prefetch-deb@${B16[prefetch-deb]}"
}

ZJPID=""
nettoyer() { # Zot jetable arrêté et effacé, authentification effacée ; appelé à la sortie, même en échec
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/t2/zot -delete
  [ ! -e "$T/auth" ] || find ~/.cache/supply-chain-poc/16/t2/auth -mindepth 1 -delete
}
zj_ouvrir() {
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/t2/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/t2/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
zj_temoins() { # T2-7 : fichiers signés en service (C2, C3) redonnent leurs bundles 16 ; Zot jetable ouvert
  local t
  for t in $TACHES; do attendu "T2-7 $t : bundle du fichier signé de C2" "$(zj_digest "${SRC[$t]}" "tekton/tasks/$t" temoin)" "${B16[$t]}"; done
  attendu "T2-7 builder-sbuild : bundle du fichier signé de C3" "$(zj_digest "$SRC_PI" tekton/pipelines/builder-sbuild temoin)" "$P16"
}

etape_sec() {
  valeurs; sources; diff_ferme
  trap nettoyer EXIT
  zj_ouvrir; zj_temoins; zj_fermer
  echo "sec : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
  [ "$ECARTS" = 0 ]
  fin sec
}

# --- contrôles de signature ---
alterer_tache() { sed '0,/set -eu/s//set -e/' "$1" > "$2"; }
controles_tache() { # libellé signé référence : signature, copie altérée, contenu (norme bloquante, stricte relevée), script au bit près
  attendu "T2-12 $1 : signature vérifiée par la clé publique" "$(verifie task "$2")" acceptée
  alterer_tache "$2" "$T/alteree.yaml"
  attendu "T2-12 $1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "T2-12 $1 : copie altérée (set -eu → set -e)" "$(verifie task "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "T2-13 $1 : contenu signé = référence (norme de C2)" "$(egal norme "$2" "$3")" égal
  attendu "T2-13 $1 : chemins qui diffèrent (norme de C2)" "$(chemins norme "$2" "$3")" ""
  attendu "T2-13 $1 : script au bit près" "$(cmp -s <(yq '.spec.steps[0].script' "$2") <(yq '.spec.steps[0].script' "$3") && echo égal || echo différent)" égal
  releve_strict "$1" "$2" "$3"
}
controles_pipeline() { # libellé signé référence de vers : signature, copie qui ré-épingle, contenu (normep bloquante, stricte relevée)
  attendu "T2-19 $1 : signature vérifiée par la clé publique" "$(verifie pipeline "$2")" acceptée
  attendu "T2-19 $1 : occurrences de ${4:0:8} à remplacer" "$(grep -c "$4" "$2" || true)" 1
  sed "s/$4/$5/" "$2" > "$T/alteree.yaml"
  attendu "T2-19 $1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "T2-19 $1 : copie qui ré-épingle construire-builder ${5:0:8}" "$(verifie pipeline "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "T2-20 $1 : contenu signé = référence (norme des pipelines)" "$(egal normep "$2" "$3")" égal
  attendu "T2-20 $1 : structure du signé = structure de la référence (norme des pipelines)" "$(structure normep "$2")" "$(structure normep "$3")"
  releve_strict "$1" "$2" "$3"
}
desannoter() { yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$1" > "$2"; }

etape_repetition() { # hôte seul, sans la clé : chemin de signature joué sur les fichiers signés en service
  local t
  precedent sec
  valeurs; sources
  trap nettoyer EXIT
  for t in $TACHES; do desannoter "${SRC[$t]}" "$T/$t-actuel.yaml"; controles_tache "$t (C2, en service)" "${SRC[$t]}" "$T/$t-actuel.yaml"; done
  desannoter "$SRC_PI" "$T/pi-actuel.yaml"
  controles_pipeline "builder-sbuild (C3, en service)" "$SRC_PI" "$T/pi-actuel.yaml" "${B16[construire-builder]#sha256:}" "${B07[construire-builder]#sha256:}"
  zj_ouvrir; zj_temoins
  for t in $TACHES; do
    attendu "rodage $t : deux poussées, même digest" "$(zj_digest "${SRC[$t]}" "tekton/tasks/$t" a) $(zj_digest "${SRC[$t]}" "tekton/tasks/$t" b)" "${B16[$t]} ${B16[$t]}"
  done
  attendu "rodage builder-sbuild : deux poussées, même digest" "$(zj_digest "$SRC_PI" tekton/pipelines/builder-sbuild a) $(zj_digest "$SRC_PI" tekton/pipelines/builder-sbuild b)" "$P16 $P16"
  zj_fermer
  echo "repetition : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
  [ "$ECARTS" = 0 ]
  fin repetition
}

# --- admission (cluster) ---
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg u "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $u}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $u == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
loki_compte() { # expression LogQL de compte : nombre (0 si aucune série), « illisible » sinon
  local c; c=$(graf loki "$1")
  [ "$c" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
objets() { # objets Tekton de ces noms dans builds, triés (vide si aucun) ; « illisible » si un get échoue
  local a b c1=0 c2=0
  a=$(kc get task prefetch-deb construire-builder -n "$NS" --ignore-not-found -o name 2> "$T/get.err") || c1=$?
  b=$(kc get pipeline builder-sbuild -n "$NS" --ignore-not-found -o name 2>> "$T/get.err") || c2=$?
  [ "$c1" = 0 ] && [ "$c2" = 0 ] || { echo "illisible (codes $c1 $c2 : $(head -c 160 "$T/get.err" | tr '\n' ' '))"; return; }
  printf '%s\n%s\n' "$a" "$b" | grep . | sort | paste -sd' ' || true
}
dry_run() { # fichier attendu : stdout jugé, stderr (avertissements) journalisé à part
  local o c=0
  o=$(kc create --dry-run=server -n "$NS" -f "$1" -o name 2> "$T/dry.err") || c=$?
  sed 's/^/     stderr | /' "$T/dry.err" | cut -c1-220
  attendu "T2-9 dry-run serveur ${1##*/}" "$o (code $c)" "$2 (code 0)"
}

etape_admission() {
  local d n x
  accord
  precedent sec repetition
  valeurs; sources; diff_ferme
  echo "## T2-8 avant"
  d=$(date -u +%s)
  attendu "T2-8 objets prefetch-deb, construire-builder, builder-sbuild dans $NS, avant" "$(objets)" ""
  dry_run "${COP[prefetch-deb]}" task.tekton.dev/prefetch-deb
  dry_run "${COP[construire-builder]}" task.tekton.dev/construire-builder
  dry_run "$COP_PI" pipeline.tekton.dev/builder-sbuild
  echo "## T2-10 après"
  attendu "T2-10 mêmes objets dans $NS, après" "$(objets)" ""
  echo "## T2-10b audit de l'API dans Loki (relevé, non compté ; délai d'ingestion)"
  for _ in $(seq 1 8); do
    sleep 15
    n=$(( $(date -u +%s) - d + 60 ))
    x=$(loki_compte "sum(count_over_time({noeud=\"sc-confiance\", source=\"audit-k8s\"} |= \"dryRun\" | json | objectRef_namespace=\"$NS\" | verb=\"create\" | objectRef_resource=~\"tasks|pipelines\" [${n}s]))")
    [ "$x" != illisible ] && [ "$x" -ge 3 ] 2> /dev/null && break
  done
  echo "relevé (non compté) T2-10b lignes d'audit de l'API, create en dry-run de tasks ou pipelines dans $NS : $x (prédit : 3, confiance basse)"
  echo "admission : rien créé ; écarts mesurés : $ECARTS"
  [ "$ECARTS" = 0 ]
  fin admission
}

# --- signer-taches ---
etape_signer_taches() {
  local t s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  for t in $TACHES; do [ ! -e "$h/debian12/taches/$t.signee.yaml" ] || { echo "KO   déjà écrit (jamais refait) : debian12/taches/$t.signee.yaml" >&2; exit 1; }; done
  precedent sec repetition admission
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; sources
  trap nettoyer EXIT
  for t in $TACHES; do
    s=$T/$t-signee.yaml
    echo "## $t"
    if [ -s "$s" ]; then
      echo "T2-11 $t : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    else
      timeout 120 tkn task sign "${COP[$t]}" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn task sign $t" >&2; exit 1; }
      echo "T2-11 $t : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    fi
    controles_tache "$t" "$s" "${COP[$t]}"
  done
  zj_ouvrir; zj_temoins
  for t in $TACHES; do
    a=$(zj_digest "$T/$t-signee.yaml" "tekton/tasks/$t" a); b=$(zj_digest "$T/$t-signee.yaml" "tekton/tasks/$t" b)
    attendu "T2-14 $t : deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
    echo "BUNDLE PRÉDIT $t : $REG/tekton/tasks/$t@$a"
  done
  zj_fermer
  for t in $TACHES; do
    cp "$T/$t-signee.yaml" "$h/debian12/taches/$t.signee.yaml"
    attendu "T2-14 $t : fichier signé écrit sous debian12/taches/" "$(cmp -s "$T/$t-signee.yaml" "$h/debian12/taches/$t.signee.yaml" && echo oui)" oui
    echo "debian12/taches/$t.signee.yaml : sha256 $(sha "$h/debian12/taches/$t.signee.yaml")"
  done
  echo "écarts mesurés : $ECARTS"
  [ "$ECARTS" = 0 ]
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
  curl -sS --noproxy '*' --cacert "$CA" --max-time 30 "https://$REG_HOTE/v2/_catalog?n=10000" > "$T/catalogue.json" 2> /dev/null || { echo "KO   catalogue illisible" >&2; exit 1; }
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

etape_bundles_taches() {
  local t d av dav
  accord
  precedent sec repetition admission signer-taches
  [ ! -e "$RES/d12-t2-bundles-taches-passage1.log" ] || { echo "KO   bundles-taches déjà passé une fois : une nouvelle poussée dépasse l'accord, question au propriétaire" >&2; exit 1; }
  valeurs
  trap nettoyer EXIT
  attendu "T2-15 journal de signer-taches" "$(suivi_git "$J_ST")" "suivi et égal à HEAD"
  for t in $TACHES; do
    attendu "T2-15 $t : fichier signé" "$(suivi_git "$h/debian12/taches/$t.signee.yaml")" "suivi et égal à HEAD"
    attendu "T2-15 $t : copie" "$(suivi_git "${COP[$t]}")" "suivi et égal à HEAD"
    attendu "T2-15 $t : sha256 de la copie = ligne 2 du journal du banc" "$(sha "${COP[$t]}")" "${SHA_COP[$t]}"
    controles_tache "$t" "$h/debian12/taches/$t.signee.yaml" "${COP[$t]}"
    PREDIT[$t]=$(predit_de "$J_ST" "$t")
  done
  zj_ouvrir; zj_temoins
  for t in $TACHES; do attendu "T2-15 $t : digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$h/debian12/taches/$t.signee.yaml" "tekton/tasks/$t" c)" "${PREDIT[$t]}"; done
  zj_fermer
  echo "## avant les poussées (lectures anonymes de Zot, Grafana)"
  for t in $TACHES; do
    d=$(present "tekton/tasks/$t:$ETIQ")
    [ "$d" = absent ] || [ "$d" = "${PREDIT[$t]}" ] || { echo "KO   tekton/tasks/$t:$ETIQ déjà sur $d (attendu : absent ou ${PREDIT[$t]}) ; jamais déplacé" >&2; exit 1; }
    echo "T2-15 tekton/tasks/$t:$ETIQ avant : $d"
    attendu "T2-15 (avant) tekton/tasks/$t:16" "$(present "tekton/tasks/$t:16")" "${B16[$t]}"
    attendu "T2-15 (avant) tekton/tasks/$t:07d" "$(present "tekton/tasks/$t:07d")" "${B07[$t]}"
  done
  # état initial, gardé pour bundles-pipeline (T2-24 à T2-26)
  catalogue "$T/catalogue-initial"; echo "dépôts au catalogue : $(grep -c . "$T/catalogue-initial")"
  echo $(( $(date -u +%s) - 600 )) > "$T/fenetre-initiale"
  : > "$T/audit-initial"
  for d in tekton/tasks/prefetch-deb tekton/tasks/construire-builder tekton/pipelines/builder-sbuild; do
    av=$(audit_depots "$d" "$(cat "$T/fenetre-initiale")")
    [ "$av" != illisible ] || { echo "KO   Loki illisible avant les poussées" >&2; exit 1; }
    echo "$d $av" >> "$T/audit-initial"; echo "T2-25 lignes d'audit de Zot qui citent $d, avant : $av"
  done
  dav=$(disque); case $dav in illisible|aucune) echo "KO   disque illisible avant les poussées" >&2; exit 1 ;; esac
  echo "$dav" > "$T/disque-initial"; echo "T2-26 disque avant : $dav"
  sans_ecart "les poussées"
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  (umask 077 && mkdir -p "$T/auth/docker")
  auth_zot "$T/auth/docker/config.json"
  for t in $TACHES; do pousser "$h/debian12/taches/$t.signee.yaml" "tekton/tasks/$t" "${PREDIT[$t]}" T2-16; done
  find ~/.cache/supply-chain-poc/16/t2/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
  echo "## après"
  for t in $TACHES; do
    mesure "T2-17 tekton/tasks/$t:$ETIQ (anonyme)" "$(present "tekton/tasks/$t:$ETIQ")" "${PREDIT[$t]}"
    mesure "T2-17 tekton/tasks/$t:16 inchangée" "$(present "tekton/tasks/$t:16")" "${B16[$t]}"
    mesure "T2-17 tekton/tasks/$t:07d inchangée" "$(present "tekton/tasks/$t:07d")" "${B07[$t]}"
  done
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
  fin bundles-taches
}

# --- signer-pipeline ---
copie_admise() { # la copie de la pipeline est celle que le dry-run a jugée (sha256 du journal d'admission)
  attendu "copie de la pipeline : sha256 = celui du journal d'admission" "$(sha "$COP_PI")" \
    "$(sed -n 's/^     copie de la pipeline : [0-9]* lignes, sha256 \([0-9a-f]\{64\}\)$/\1/p' "$RES/d12-t2-admission.log")"
}
rendre_pipeline() { # T2-18 : copie dont seules les épingles de prefetch-chroot et construire changent (par nom de tâche)
  local l t
  attendu "T2-18 journal de bundles-taches" "$(suivi_git "$J_BT")" "suivi et égal à HEAD"
  for t in $TACHES; do
    l=$(sed -n "s#^BUNDLE POUSSÉ $t : $REG/tekton/tasks/$t@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_BT")
    attendu "T2-18 $t : une ligne BUNDLE POUSSÉ dans ${J_BT##*/}" "$(grep -c . <<< "$l")" 1
    NOUVEAU[$t]=$l
    attendu "T2-18 $t : égal au digest prédit (journal de signer-taches)" "$l" "$(predit_de "$J_ST" "$t")"
  done
  cp "$COP_PI" "$T/pi.yaml"
  N=prefetch-chroot V=$REG/tekton/tasks/prefetch-deb@${NOUVEAU[prefetch-deb]} yq -i '(.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value) = strenv(V)' "$T/pi.yaml"
  N=construire V=$REG/tekton/tasks/construire-builder@${NOUVEAU[construire-builder]} yq -i '(.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value) = strenv(V)' "$T/pi.yaml"
  attendu "T2-18 épingle de prefetch-chroot" "$(bref "$T/pi.yaml" prefetch-chroot)" "$REG/tekton/tasks/prefetch-deb@${NOUVEAU[prefetch-deb]}"
  attendu "T2-18 épingle de construire" "$(bref "$T/pi.yaml" construire)" "$REG/tekton/tasks/construire-builder@${NOUVEAU[construire-builder]}"
  attendu "T2-18 épingle de prefetch (trixie), inchangée" "$(bref "$T/pi.yaml" prefetch)" "$REG/tekton/tasks/prefetch-deb@${B16[prefetch-deb]}"
  attendu "T2-18 chemins qui diffèrent entre copie et rendu" "$(chemins norme "$COP_PI" "$T/pi.yaml")" "spec.tasks.1.taskRef.params.0.value spec.tasks.3.taskRef.params.0.value"
  attendu "T2-18 occurrences de ${B16[prefetch-deb]:7:8} (prefetch trixie)" "$(grep -c "${B16[prefetch-deb]#sha256:}" "$T/pi.yaml" || true)" 1
  attendu "T2-18 occurrences de ${B16[construire-builder]:7:8}" "$(grep -c "${B16[construire-builder]#sha256:}" "$T/pi.yaml" || true)" 0
  for t in $TACHES; do attendu "T2-18 occurrences de ${NOUVEAU[$t]:7:8} ($t)" "$(grep -c "${NOUVEAU[$t]#sha256:}" "$T/pi.yaml" || true)" 1; done
  echo "rendu builder-sbuild : $(wc -l < "$T/pi.yaml") lignes, sha256 $(sha "$T/pi.yaml")"
}

etape_signer_pipeline() {
  local t s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  [ ! -e "$h/debian12/pipelines/builder-sbuild.signee.yaml" ] || { echo "KO   déjà écrit (jamais refait) : debian12/pipelines/builder-sbuild.signee.yaml" >&2; exit 1; }
  precedent sec repetition admission signer-taches bundles-taches
  copie_admise
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; sources
  trap nettoyer EXIT
  rendre_pipeline
  echo "## T2-18 tâches servies par le vrai Zot (lecture anonyme)"
  for t in $TACHES; do attendu "T2-18 tekton/tasks/$t:$ETIQ" "$(present "tekton/tasks/$t:$ETIQ")" "${NOUVEAU[$t]}"; done
  s=$T/pi-signee.yaml
  if [ -s "$s" ]; then
    echo "T2-19 builder-sbuild : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  else
    timeout 120 tkn pipeline sign "$T/pi.yaml" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn pipeline sign" >&2; exit 1; }
    echo "T2-19 builder-sbuild : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  fi
  controles_pipeline builder-sbuild "$s" "$T/pi.yaml" "${NOUVEAU[construire-builder]#sha256:}" "${B16[construire-builder]#sha256:}"
  attendu "T2-20 contenu signé et copie, chemins qui diffèrent (norme des pipelines)" "$(chemins normep "$s" "$COP_PI")" "spec.tasks.1.taskRef.params.0.value spec.tasks.3.taskRef.params.0.value"
  zj_ouvrir; zj_temoins
  for t in $TACHES; do attendu "T2-21 $t : bundle signé en T2 redonné dans le Zot jetable" "$(zj_digest "$h/debian12/taches/$t.signee.yaml" "tekton/tasks/$t" temoin)" "${NOUVEAU[$t]}"; done
  a=$(zj_digest "$s" tekton/pipelines/builder-sbuild a); b=$(zj_digest "$s" tekton/pipelines/builder-sbuild b)
  attendu "T2-21 builder-sbuild : deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
  echo "BUNDLE PRÉDIT builder-sbuild : $REG/tekton/pipelines/builder-sbuild@$a"
  zj_fermer
  cp "$s" "$h/debian12/pipelines/builder-sbuild.signee.yaml"
  attendu "T2-21 fichier signé écrit sous debian12/pipelines/" "$(cmp -s "$s" "$h/debian12/pipelines/builder-sbuild.signee.yaml" && echo oui)" oui
  echo "debian12/pipelines/builder-sbuild.signee.yaml : sha256 $(sha "$h/debian12/pipelines/builder-sbuild.signee.yaml")"
  echo "écarts mesurés : $ECARTS"
  [ "$ECARTS" = 0 ]
  fin signer-pipeline
}

etape_bundles_pipeline() {
  local t d p av ap dav dap f
  accord
  precedent sec repetition admission signer-taches bundles-taches signer-pipeline
  [ ! -e "$RES/d12-t2-bundles-pipeline-passage1.log" ] || { echo "KO   bundles-pipeline déjà passé une fois : une nouvelle poussée dépasse l'accord, question au propriétaire" >&2; exit 1; }
  copie_admise
  valeurs; sources
  trap nettoyer EXIT
  attendu "T2-22 journal de signer-pipeline" "$(suivi_git "$J_SP")" "suivi et égal à HEAD"
  rendre_pipeline
  f=$h/debian12/pipelines/builder-sbuild.signee.yaml
  attendu "T2-22 fichier signé" "$(suivi_git "$f")" "suivi et égal à HEAD"
  controles_pipeline builder-sbuild "$f" "$T/pi.yaml" "${NOUVEAU[construire-builder]#sha256:}" "${B16[construire-builder]#sha256:}"
  p=$(predit_de "$J_SP" builder-sbuild)
  zj_ouvrir; zj_temoins
  for t in $TACHES; do zj_digest "$h/debian12/taches/$t.signee.yaml" "tekton/tasks/$t" temoin > /dev/null; done
  attendu "T2-22 digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$f" tekton/pipelines/builder-sbuild c)" "$p"
  zj_fermer
  for x in catalogue-initial fenetre-initiale audit-initial disque-initial; do [ -s "$T/$x" ] || { echo "KO   état initial de bundles-taches absent : $x" >&2; exit 1; }; done
  echo "## avant les poussées (lectures anonymes de Zot)"
  d=$(present "tekton/pipelines/builder-sbuild:$ETIQ")
  [ "$d" = absent ] || [ "$d" = "$p" ] || { echo "KO   tekton/pipelines/builder-sbuild:$ETIQ déjà sur $d (attendu : absent ou $p) ; jamais déplacé" >&2; exit 1; }
  echo "T2-22 tekton/pipelines/builder-sbuild:$ETIQ avant : $d"
  attendu "T2-22 (avant) tekton/pipelines/builder-sbuild:16" "$(present tekton/pipelines/builder-sbuild:16)" "$P16"
  attendu "T2-22 (avant) tekton/pipelines/builder-sbuild:07d" "$(present tekton/pipelines/builder-sbuild:07d)" "$P07"
  sans_ecart "les poussées"
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  (umask 077 && mkdir -p "$T/auth/docker")
  auth_zot "$T/auth/docker/config.json"
  pousser "$f" tekton/pipelines/builder-sbuild "$p" T2-23
  find ~/.cache/supply-chain-poc/16/t2/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
  echo "## après"
  mesure "T2-24 tekton/pipelines/builder-sbuild:$ETIQ (anonyme)" "$(present "tekton/pipelines/builder-sbuild:$ETIQ")" "$p"
  mesure "T2-24 tekton/pipelines/builder-sbuild:16 inchangée" "$(present tekton/pipelines/builder-sbuild:16)" "$P16"
  mesure "T2-24 tekton/pipelines/builder-sbuild:07d inchangée" "$(present tekton/pipelines/builder-sbuild:07d)" "$P07"
  catalogue "$T/catalogue-final"
  mesure "T2-24 dépôts nouveaux au catalogue (depuis bundles-taches)" "$(comm -13 "$T/catalogue-initial" "$T/catalogue-final" | grep -c . || true)" 0
  mesure "T2-24 dépôts disparus du catalogue (depuis bundles-taches)" "$(comm -23 "$T/catalogue-initial" "$T/catalogue-final" | grep -c . || true)" 0
  while read -r d av; do
    for _ in $(seq 1 8); do
      sleep 15
      ap=$(audit_depots "$d" "$(cat "$T/fenetre-initiale")")
      [ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && break
    done
    echo "T2-25 lignes d'audit de Zot qui citent $d, après : $ap (avant bundles-taches : $av)"
    mesure "T2-25 $d : audit en hausse" "$([ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && echo hausse || echo "pas de hausse")" hausse
  done < "$T/audit-initial"
  dav=$(cat "$T/disque-initial"); dap=$(disque); echo "T2-26 disque après : $dap (avant bundles-taches : $dav)"
  mesure "T2-26 écart du disque au plus 0,001 (par point)" "$(python3 -I -c '
import sys
a = dict(x.split("=") for x in sys.argv[1].split()); b = dict(x.split("=") for x in sys.argv[2].split())
print("oui" if a.keys() == b.keys() and all(abs(float(b[k]) - float(a[k])) <= 0.001 for k in a) else "non")' "$dav" "$dap" 2> /dev/null || echo illisible)" oui
  mesure "T2-27 taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml poc/bricks/07d-deb-go126/rejeu-bloc.sh && echo inchangés || echo modifiés)" inchangés
  echo "aucun appel au cluster dans cette étape"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
  fin bundles-pipeline
}

e=${1:?étape : sec, repetition, admission, signer-taches, bundles-taches, signer-pipeline ou bundles-pipeline}
j=$RES/d12-t2-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
case $e in
  sec|repetition|admission|signer-taches|bundles-taches|signer-pipeline|bundles-pipeline)
    { echo "# d12-t2.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"; "etape_${e//-/_}"; } 2>&1 \
      | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed "s#$HOME#~#g" | tee "$j" ;;   # échec : pipefail et set -e
  *) echo "étape inconnue : $e" >&2; exit 2 ;;
esac
