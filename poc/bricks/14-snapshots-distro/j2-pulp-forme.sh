#!/usr/bin/env bash
# Brique 14, J2 (« Banc des deux », 2026-12-03T08:50:31Z) : formes d'installation de Pulp 3, lues avant tout choix ; rien n'est installé
# ni téléchargé d'autre que des réponses d'API et des fichiers texte des dépôts.
#   banc     hors ligne : gh remplacé par une doublure qui sert des fichiers fabriqués (jamais lus d'un dépôt) ; vérifie le relevé du
#            code HTTP (200, 404 admis, 403 arrête), les dépendances imprimées en entier, la branche « dependencies dynamiques ».
#   lecture  REQUÊTE EXTERNE, ACCORD NOMMÉ (ACCORD='<réponse>') : seul hôte joint api.github.com, par gh sans GITHUB_TOKEN mais avec
#            l'identifiant GitHub enregistré du propriétaire (comme J1). Pour pulp/pulpcore et pulp/pulp_rpm : dernière release,
#            toutes les dépendances déclarées dans pyproject.toml à cette étiquette (ou le fichier désigné si elles sont dynamiques).
#            Pour pulp/pulp-oci-images : dernière release, README (comptes de lignes par mot-clé), noms des workflows et comptes
#            de mots-clés de signature : un INDICE, un compte nul ne prouve pas que les images ne sont pas signées.
#            Pour pulp/pulp-operator : dernière release seulement.
#   Chaque appel relève son code HTTP ; 404 est noté comme absence ; tout autre échec (limite, identifiant expiré, réseau) arrête.
#   Les textes lus restent dans ~/.cache/supply-chain-poc/14/pulp-forme-<horodatage>/ ; le journal ne garde que des codes, des
#   comptes, des noms et des lignes de dépendances.
# Usage (racine du dépôt) : [ACCORD='…'] mise exec -- bash poc/bricks/14-snapshots-distro/j2-pulp-forme.sh <banc|lecture> > poc/bricks/14-snapshots-distro/resultats/j2-pulp-forme-<étape>.log 2>&1
set -euo pipefail
export LC_ALL=C
C=$HOME/.cache/supply-chain-poc/14
court() { echo "~/${1#"$HOME"/}"; }
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }

appel() { # $1 = chemin d'API, $2 = filtre jq (ou vide), $3 = fichier de sortie ; code dans CODE ; 0 si 200, 1 si 404, arrêt sinon
  local e=$W/gh-erreur.txt
  if [ -n "$2" ]; then
    if gh api "$1" --jq "$2" > "$3" 2> "$e"; then CODE=200; return 0; fi
  else
    if gh api "$1" > "$3" 2> "$e"; then CODE=200; return 0; fi
  fi
  CODE=$(grep -o -m1 -E 'HTTP [0-9]{3}' "$e" | awk '{print $2}' || true)
  CODE=${CODE:-sans-code}
  [ "$CODE" = 404 ] && return 1
  echo "KO   $1 : HTTP $CODE, arrêt (absence et erreur ne sont pas confondues)"
  exit 1
}

contenu() { # $1 = dépôt, $2 = chemin, $3 = référence, $4 = sortie décodée ; 0 si lu, 1 si 404
  appel "repos/$1/contents/$2?ref=$3" .content "$4.b64" || { echo "  $2 à $3 : HTTP 404"; return 1; }
  base64 -d < "$4.b64" > "$4"
  echo "  $2 à $3 : HTTP 200, $(wc -l < "$4") lignes"
}

release() { # $1 = dépôt ; écrit « étiquette date » dans REL, ou « aucune » sur 404
  if appel "repos/$1/releases/latest" '"\(.tag_name) \(.published_at[0:10])"' "$W/rel.txt"; then REL=$(cat "$W/rel.txt"); else REL="aucune (HTTP 404)"; fi
}

dependances() { # $1 = dépôt, $2 = étiquette, $3 = pyproject décodé
  python3 -I - "$3" > "$W/dep.txt" <<'PY'
import sys, tomllib
d = tomllib.load(open(sys.argv[1], 'rb'))
p = d.get('project', {})
print(f"python requis : {p.get('requires-python')}")
if 'dependencies' in p.get('dynamic', []):
    f = d.get('tool', {}).get('setuptools', {}).get('dynamic', {}).get('dependencies', {}).get('file', [])
    for x in (f if isinstance(f, list) else [f]):
        print(f"DYNAMIQUE {x}")
else:
    dep = p.get('dependencies', [])
    print(f"dépendances déclarées : {len(dep)}")
    for x in dep:
        print(f"  {x}")
PY
  sed 's/^/  /' "$W/dep.txt" | grep -v '^  DYNAMIQUE ' || true
  local f
  for f in $(awk '$1 == "DYNAMIQUE" {print $2}' "$W/dep.txt"); do
    echo "  dépendances dynamiques, lues dans $f :"
    if contenu "$1" "$f" "$2" "$W/dyn-$(basename "$f")"; then
      grep -v -E '^[[:space:]]*(#|$)' "$W/dyn-$(basename "$f")" | sed 's/^/    /'
    fi
  done
}

releve() {
  local r e
  for r in pulp/pulpcore pulp/pulp_rpm; do
    release "$r"
    echo "## $r : dernière release $REL (HTTP $CODE)"
    e=${REL%% *}
    [ "$e" = aucune ] && continue
    contenu "$r" pyproject.toml "$e" "$W/${r#*/}-pyproject.toml" && dependances "$r" "$e" "$W/${r#*/}-pyproject.toml"
  done
  r=pulp/pulp-oci-images
  release "$r"
  echo "## $r : dernière release $REL (HTTP $CODE)"
  if appel "repos/$r/readme" .content "$W/oci-readme.b64"; then
    base64 -d < "$W/oci-readme.b64" > "$W/oci-readme.md"
    echo "  README : HTTP 200, $(wc -l < "$W/oci-readme.md") lignes ; lignes par mot-clé (indice) :"
    local k
    for k in 'pulp/pulp' 'pulp-minimal' 'single' 'postgres' 'redis' 'podman' 'docker' 'quay.io' 'ghcr.io' 'cosign' 'sign'; do
      echo "    « $k » : $(grep -ci -- "$k" "$W/oci-readme.md" || true)"
    done
  else echo "  README : HTTP 404"; fi
  if appel "repos/$r/contents/.github/workflows" '.[].name' "$W/oci-workflows.txt"; then
    echo "  workflows (HTTP 200) : $(tr '\n' ' ' < "$W/oci-workflows.txt")"
    local f
    while read -r f; do
      [ -n "$f" ] || continue
      if contenu "$r" ".github/workflows/$f" HEAD "$W/wf-$f" > /dev/null; then
        echo "    $f : cosign $(grep -ci cosign "$W/wf-$f" || true) ; sigstore $(grep -ci sigstore "$W/wf-$f" || true) ; attest $(grep -ci attest "$W/wf-$f" || true) (indice)"
      else echo "    $f : HTTP 404"; fi
    done < "$W/oci-workflows.txt"
  else echo "  workflows : HTTP 404"; fi
  release pulp/pulp-operator
  echo "## pulp/pulp-operator : dernière release $REL (HTTP $CODE)"
}

etape_banc() {
  W=$C/j2/pulp-forme-banc-$(date -u +%Y%m%dT%H%M%SZ)
  local F=$W/doublure
  mkdir -p "$F"
  echo "sortie du banc : $(court "$W")"
  # fichiers fabriqués pour le banc, sans rapport avec le contenu réel des dépôts
  printf '[project]\nname = "fictif"\nrequires-python = ">=3.11"\ndependencies = ["a-fictif>=1", "b-fictif<2"]\n' > "$F/statique.toml"
  printf '[project]\nname = "fictif"\ndynamic = ["dependencies"]\n[tool.setuptools.dynamic]\ndependencies = {file = ["requirements.txt"]}\n' > "$F/dynamique.toml"
  printf '# commentaire\nc-fictif==3\n\nd-fictif\n' > "$F/requirements.txt"
  printf 'ligne avec cosign\nautre ligne\n' > "$F/wf.yml"
  printf 'pulp/pulp et postgres\n' > "$F/readme.md"
  gh() { # doublure : $1 = api, $2 = chemin, puis --jq filtre
    case $2 in
      repos/pulp/pulpcore/releases/latest) echo "v-fictif 2026-01-01" ;;
      repos/pulp/pulp_rpm/releases/latest) echo "w-fictif 2026-01-02" ;;
      repos/pulp/pulp-oci-images/releases/latest) echo "gh: Not Found (HTTP 404)" >&2; return 1 ;;
      repos/pulp/pulp-operator/releases/latest) echo "x-fictif 2026-01-03" ;;
      repos/pulp/pulpcore/contents/pyproject.toml*) base64 -w0 < "$F/statique.toml" ;;
      repos/pulp/pulp_rpm/contents/pyproject.toml*) base64 -w0 < "$F/dynamique.toml" ;;
      repos/pulp/pulp_rpm/contents/requirements.txt*) base64 -w0 < "$F/requirements.txt" ;;
      repos/pulp/pulp-oci-images/readme) base64 -w0 < "$F/readme.md" ;;
      repos/pulp/pulp-oci-images/contents/.github/workflows) printf 'wf.yml\nabsent.yml\n' ;;
      repos/pulp/pulp-oci-images/contents/.github/workflows/wf.yml*) base64 -w0 < "$F/wf.yml" ;;
      repos/pulp/pulp-oci-images/contents/.github/workflows/absent.yml*) echo "gh: Not Found (HTTP 404)" >&2; return 1 ;;
      repos/limite/*) echo "gh: API rate limit exceeded (HTTP 403)" >&2; return 1 ;;
      *) echo "gh: chemin imprévu (HTTP 599)" >&2; return 1 ;;
    esac
  }
  echo "## relevé sur la doublure"
  releve | tee "$W/releve.out"
  local ok=0
  grep -q '^    a-fictif>=1$' "$W/releve.out" && grep -q '^    b-fictif<2$' "$W/releve.out" && echo "OK   dépendances statiques imprimées en entier" || ok=1
  grep -q '^    c-fictif==3$' "$W/releve.out" && grep -q '^    d-fictif$' "$W/releve.out" && ! grep -q 'commentaire' "$W/releve.out" && echo "OK   dépendances dynamiques lues dans le fichier désigné" || ok=1
  grep -q 'pulp-oci-images : dernière release aucune (HTTP 404) (HTTP 404)' "$W/releve.out" && echo "OK   release absente notée HTTP 404" || ok=1
  grep -q 'absent.yml : HTTP 404' "$W/releve.out" && echo "OK   workflow absent noté HTTP 404" || ok=1
  echo "## témoin : HTTP 403 arrête"
  if ( appel repos/limite/x '' "$W/limite.txt" ) > "$W/limite.out" 2>&1; then ok=1; echo "KO   403 admis"; else grep '^KO' "$W/limite.out"; fi
  [ "$ok" = 0 ] && echo "OK   banc tenu" || { echo "KO   banc non tenu"; exit 1; }
}

etape_lecture() {
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD)"; exit 1; }
  echo "accord : « $ACCORD »"
  W=$C/pulp-forme-$(date -u +%Y%m%dT%H%M%SZ)
  mkdir -p "$W"
  echo "dossier : $(court "$W")"
  releve
}

for e in "$@"; do
  echo "# j2-pulp-forme.sh $e, début $(date -u +%FT%TZ)"
  "etape_$e"
  echo "# fin $(date -u +%FT%TZ)"
done
