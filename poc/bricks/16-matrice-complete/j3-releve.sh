#!/usr/bin/env bash
# Brique 16, J3 : relevé de santé en lecture seule avant les verdicts du point 2 (prédictions : resultats/j3-predictions.md, 0464c68e).
# Accord du propriétaire : « Lancer J3, 3 hôtes (Reco.) », réponse reçue à 2026-12-04T23:11:23Z, trois hôtes nommés :
#   api.github.com, quay.io, git.launchpad.net.
# Ne couvre ni téléchargement d'image (seuls deux blobs de config, petits fichiers JSON), ni VM, ni pod, ni Zot, ni signature,
# ni installation, ni verdict.
# Gestes : G1 debuerreotype/debuerreotype et branches de docker-debian-artifacts (gh) ; G2 étiquettes des configs de
#   quay.io/centos/centos:stream10 et quay.io/almalinuxorg/almalinux:9 (amd64), arrêt sur 3xx vers un autre hôte ;
#   G3 références et journal d'ubuntu-base sur git.launchpad.net.
# curl : HTTPS seul, sans -L, une redirection suivie au plus, vers le même hôte seulement (règle de la 14, comme J1 et J2).
# Journal public : comptes, dates et domaines seulement ; aucun identifiant de compte, nom ni adresse de personne.
# Reprise de G2 (additif de resultats/j3-predictions.md, c28c470a) : « Reprendre G2 (Reco.) », réponse reçue à
#   2026-12-04T23:18:41Z, hôtes quay.io et cdn01.quay.io, deux blobs de config seulement. Usage : j3-releve.sh g2
#   (journal j3-releve-passage2.log) ; une redirection suivie au plus, vers cdn01.quay.io seulement, URL signée passée
#   par un fichier de config curl 0600 effacé aussitôt. Correction : digest de config de CentOS lu dans amd64.json
#   (il était recopié et tronqué au premier passage).
set -uo pipefail
export LC_ALL=C
umask 077
here=$(cd "$(dirname "$0")" && pwd)
C=$HOME/.cache/supply-chain-poc/16
W=$C/j3
ETAPES=${*:-g1 g2 g3}
L=$here/resultats/j3-releve.log
mkdir -p "$W" && chmod 700 "$W"
ACCORDES="api.github.com quay.io git.launchpad.net"; AUTRE=
if [ "$ETAPES" = g2 ]; then L=$here/resultats/j3-releve-passage2.log; ACCORDES="quay.io cdn01.quay.io"; AUTRE=cdn01.quay.io; fi
DEPUIS=2026-09-05T00:00:00Z          # même fenêtre que J1
UN_AN=2025-12-04
CENTOS_MAN=sha256:7425e78c14220527a40d90423349b45de4eeec3edfa42e02c96b2aabbd71f37e   # j1-images.log
CENTOS_CFG=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["config"]["digest"])' "$C/j1/amd64.json")   # lu, jamais recopié
ALMA_IDX_J1=sha256:b47d8370be0b2981b257c5ecbb02ead92be6c9a248502e84de149ee51c1eaf2f  # j1-images.log
ALMA_MAN_J1=sha256:dfdd539c4d7db1c675b69e28888c7f52007a82f5f6ab327dfb947f4870282527  # j1-images.log
DDA_REV=865e49bb5782df1fa4b4c4d8d474e3583b67bfda   # révision annotée sur debian:bookworm-slim (j1-images.log)
LP=https://git.launchpad.net/cloud-images/+oci/ubuntu-base
GH=$(command -v gh)
ACCEPT='Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json'
masque() { sed -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e "s#$HOME#~#g"; }
: > "$W/hotes.txt"; : > "$W/curl-err.txt"; : > "$W/gh-verbeux.txt"
gh() { GH_DEBUG=1 env -u GITHUB_TOKEN "$GH" "$@" 2>>"$W/gh-verbeux.txt"; }

lire() { # $1 = URL HTTPS, $2 = fichier, $3 = fichier de config curl (facultatif) ; une redirection au plus, même hôte
  local u=$1 o=$2 k=() h c l lh
  [ -n "${3:-}" ] && k=(-K "$3")
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$W/hotes.txt"
  read -r c l < <(curl -sS --proto '=https' --max-time 30 "${k[@]}" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" || echo "000 -")
  case "$c" in
    3??)
      lh=${l#https://}; lh=${lh%%/*}
      if [ -n "$AUTRE" ] && [ "${l#https://}" != "$l" ] && [ "$lh" = "$AUTRE" ]; then
        echo "  $c vers l'hôte $lh (accordé), suivie une fois"
        echo "$lh" >> "$W/hotes.txt"
        printf 'url = "%s"\n' "$l" > "$W/url-signee.cfg"
        read -r c l < <(curl -sS --proto '=https' --max-time 30 -K "$W/url-signee.cfg" -o "$o" -w '%{http_code} %{redirect_url}\n' 2>>"$W/curl-err.txt" || echo "000 -")
        find "$HOME/.cache/supply-chain-poc/16/j3" -maxdepth 1 -name 'url-signee.cfg' -delete
        lh=${l#https://}; lh=${lh%%/*}
        case "$c" in 3??) echo "  code après la redirection : $c, vers l'hôte ${lh:-?}, non suivie" ;; *) echo "  code après la redirection : $c" ;; esac
      elif [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
        echo "  $c vers le même hôte, suivie une fois"
        read -r c l < <(curl -sS --proto '=https' --max-time 30 "${k[@]}" -o "$o" -w '%{http_code} %{redirect_url}\n' "$l" 2>>"$W/curl-err.txt" || echo "000 -")
        lh=${l#https://}; lh=${lh%%/*}
        case "$c" in 3??) echo "  code après la redirection : $c, vers l'hôte ${lh:-?}, non suivie" ;; *) echo "  code après la redirection : $c" ;; esac
      else
        echo "  $c vers l'hôte ${lh:-?}, non suivie"
      fi ;;
    *) echo "  code : $c" ;;
  esac
  [ "$c" = 200 ]
}

comptes() { # stdin : un compte par ligne ; sortie : nombre de comptes et part du premier, sans identifiant
  sort | uniq -c | sort -rn | awk '{n++; t+=$1; if (n==1) p=$1} END {printf "%d compte(s), %d au total, le premier en fait %d\n", n, t, p}'
}

g1() {
  echo "## G1 : debuerreotype/debuerreotype (api.github.com, par gh)"
  local r=debuerreotype/debuerreotype v
  gh api "repos/$r" --jq '"  archivé \(.archived), licence \(.license.spdx_id), branche par défaut \(.default_branch), dernier push \(.pushed_at)"' || echo "  KO   dépôt illisible"
  v=$(gh api "repos/$r/releases/latest" --jq '"\(.tag_name) publiée le \(.published_at)"') || v="aucune (ou illisible)"
  echo "  dernière release : $v"
  echo "  releases publiées depuis $UN_AN (100 dernières lues) : $(gh api "repos/$r/releases?per_page=100" --jq '[.[] | select(.draft | not) | select(.published_at > "'"$UN_AN"'")] | length')"
  echo "  cinq releases les plus récentes (étiquette, date de publication) :"
  gh api "repos/$r/releases?per_page=5" --jq '.[] | "    \(.tag_name) \(.published_at) brouillon \(.draft) préversion \(.prerelease)"'
  echo "  étiquettes (ordre de l'API, non trié par date ; 10 premières, date du commit) :"
  gh api "repos/$r/tags?per_page=10" --jq '.[] | "\(.name) \(.commit.sha)"' > "$W/tags.txt"
  while read -r t s; do echo "    $t $(gh api "repos/$r/commits/$s" --jq '.commit.committer.date')"; done < "$W/tags.txt"
  gh api "repos/$r/commits?since=$DEPUIS&per_page=100" --paginate --jq '.[] | [(.author.login // "-"), (.commit.author.email | split("@")[1]), (.author.type // "-"), .commit.committer.date] | @tsv' > "$W/commits.tsv"
  echo "  commits depuis $DEPUIS sur la branche par défaut : $(wc -l < "$W/commits.tsv")"
  echo "  auteurs humains : $(awk -F'\t' '$3 != "Bot" && $1 !~ /bot/ {print $1}' "$W/commits.tsv" | comptes)"
  echo "  domaines des adresses : $(cut -f2 "$W/commits.tsv" | sort | uniq -c | sort -rn | awk '{printf "%s %d ; ", $2, $1}')"
  echo "  dernier commit de la branche par défaut : $(gh api "repos/$r/commits?per_page=1" --jq '.[0].commit.committer.date')"
  echo "  fusions des 100 dernières PR : $(gh pr list --repo "$r" --state merged --limit 100 --json mergedBy --jq '.[] | .mergedBy.login' | comptes)"
  echo "  date de la dernière PR fusionnée : $(gh pr list --repo "$r" --state merged --limit 1 --json mergedAt --jq '.[0].mergedAt')"
  echo "  SECURITY.md : $(gh api "repos/$r/contents/SECURITY.md" --jq .name 2>/dev/null | grep -x SECURITY.md || echo 'absent ou illisible')"
  echo "  avis publiés : $(gh api "repos/$r/security-advisories?per_page=100" --jq 'length')"

  echo "## G1 : debuerreotype/docker-debian-artifacts, branches"
  r=debuerreotype/docker-debian-artifacts
  gh api "repos/$r" --jq '"  branche par défaut \(.default_branch), dernier push \(.pushed_at)"'
  gh api "repos/$r/branches?per_page=100" --paginate --jq '.[] | "\(.name) \(.commit.sha)"' > "$W/branches.txt"
  echo "  branches : $(wc -l < "$W/branches.txt") (30 premières lues ci-dessous : nom, date du dernier commit)"
  local n=0 apres=0 b s d
  while read -r b s; do
    n=$((n + 1)); [ "$n" -gt 30 ] && break
    d=$(gh api "repos/$r/commits/$s" --jq '.commit.committer.date')
    [[ "$d" > "$DEPUIS" ]] && apres=$((apres + 1))
    echo "    $b $d"
  done < "$W/branches.txt"
  echo "  branches lues dont le dernier commit est postérieur à $DEPUIS : $apres"
  echo "  révision annotée sur debian:bookworm-slim (${DDA_REV:0:12}…) : $(gh api "repos/$r/commits/$DDA_REV" --jq '"commit du \(.commit.committer.date)"' 2>/dev/null || echo introuvable)"
}

jeton() { # $1 = dépôt quay.io ; écrit un fichier de config curl 0600 portant l'en-tête, jamais affiché
  lire "https://quay.io/v2/auth?service=quay.io&scope=repository:$1:pull" "$W/jeton.json" > /dev/null || { echo "  KO   autorisation anonyme refusée"; return 1; }
  python3 -I -c 'import json,sys; t=json.load(open(sys.argv[1])).get("token",""); open(sys.argv[2],"w").write("header = \"Authorization: Bearer %s\"\n" % t) if t else sys.exit(1)' "$W/jeton.json" "$W/auth-quay.cfg" \
    || { echo "  KO   autorisation absente de la réponse"; return 1; }
  : > "$W/jeton.json"
}

etiquettes() { # $1 = blob de config ; étiquettes qui nomment une source, un vendeur, une URL, une version ; ni mainteneur ni auteur
  python3 -I -c '
import json, re, sys
c = json.load(open(sys.argv[1]))
lab = (c.get("config") or {}).get("Labels") or {}
print("  étiquettes : %d au total" % len(lab))
for k in sorted(lab):
    if re.search(r"maintainer|author", k, re.I):
        print("    %s : (non relevée)" % k); continue
    if re.search(r"source|url|vendor|vcs|revision|ref|version|release|name|build|created|license|description", k, re.I):
        print("    %s : %s" % (k, str(lab[k])[:160]))
print("  créée : %s" % c.get("created"))
' "$1"
}

blob() { # $1 = dépôt, $2 = digest, $3 = fichier
  echo "  blob ${2:0:19}… :"
  if lire "https://quay.io/v2/$1/blobs/$2" "$3" "$W/auth-quay.cfg"; then
    [ "sha256:$(sha256sum < "$3" | cut -c1-64)" = "$2" ] && echo "  OK   sha256 du blob égal au digest" || echo "  KO   sha256 du blob différent du digest"
    etiquettes "$3"
  else
    echo "  étiquettes non lues (arrêt du geste)"
  fi
}

g2() {
  echo "## G2 : quay.io/centos/centos:stream10, config amd64"
  [[ "$CENTOS_CFG" =~ ^sha256:[0-9a-f]{64}$ ]] && echo "  OK   digest de config lu dans amd64.json : 64 caractères hexadécimaux" || { echo "  KO   digest de config mal formé : arrêt"; return; }
  [ "sha256:$(sha256sum < "$C/j1/amd64.json" | cut -c1-64)" = "$CENTOS_MAN" ] && echo "  OK   manifeste gardé par J1 égal à ${CENTOS_MAN:0:19}…" || echo "  KO   manifeste gardé par J1 différent de ${CENTOS_MAN:0:19}…"
  if jeton centos/centos; then blob centos/centos "$CENTOS_CFG" "$W/centos-config.json"; fi
  echo "## G2 : quay.io/almalinuxorg/almalinux:9, index, manifeste et config amd64"
  if jeton almalinuxorg/almalinux; then
    printf 'header = "%s"\n' "$ACCEPT" >> "$W/auth-quay.cfg"
    echo "  index (étiquette 9) :"
    if lire "https://quay.io/v2/almalinuxorg/almalinux/manifests/9" "$W/alma-index.json" "$W/auth-quay.cfg"; then
      local d m cfg
      d="sha256:$(sha256sum < "$W/alma-index.json" | cut -c1-64)"
      [ "$d" = "$ALMA_IDX_J1" ] && echo "  OK   index égal à celui de J1" || echo "  NOTE index différent de celui de J1 (${ALMA_IDX_J1:0:19}…) : ${d:0:19}…"
      m=$(python3 -I -c 'import json,sys; print(next((x["digest"] for x in json.load(open(sys.argv[1])).get("manifests",[]) if x.get("platform",{}).get("architecture")=="amd64"), ""))' "$W/alma-index.json")
      echo "  manifeste amd64 : ${m:0:19}… ($( [ "$m" = "$ALMA_MAN_J1" ] && echo 'égal à J1' || echo 'différent de J1'))"
      if [ -n "$m" ] && lire "https://quay.io/v2/almalinuxorg/almalinux/manifests/$m" "$W/alma-man.json" "$W/auth-quay.cfg"; then
        [ "sha256:$(sha256sum < "$W/alma-man.json" | cut -c1-64)" = "$m" ] && echo "  OK   sha256 du manifeste égal" || echo "  KO   sha256 du manifeste différent"
        cfg=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["config"]["digest"])' "$W/alma-man.json")
        blob almalinuxorg/almalinux "$cfg" "$W/alma-config.json"
      fi
    fi
  fi
  find "$HOME/.cache/supply-chain-poc/16/j3" -maxdepth 1 -name 'auth-quay.cfg' -delete
  echo "  fichier d'en-tête effacé"
}

g3() {
  echo "## G3 : git.launchpad.net, cloud-images/+oci/ubuntu-base"
  echo "  page des références :"
  if lire "$LP/refs/" "$W/lp-refs.html"; then
    python3 -I -c '
import html, re, sys
t = open(sys.argv[1], encoding="utf-8", errors="replace").read()
br = re.findall(r"<a href=[^>]*?/log/\?h=([^\x27\"&>]+)", t)
seen = []
for b in br:
    b = html.unescape(b)
    if b not in seen: seen.append(b)
print("  branches citées : %d" % len(seen))
for b in seen[:40]:
    print("    " + b)
ages = re.findall(r"title=.(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} [+-]\d{4})", t)
print("  dates relevées sur la page : %d ; la plus récente : %s" % (len(ages), max(ages) if ages else "aucune"))
' "$W/lp-refs.html" | tee "$W/lp-refs.txt"
    local b
    b=$(awk '/^    / {print $1}' "$W/lp-refs.txt" | grep -m1 -E 'noble|24\.04' || true)
    if [ -n "$b" ]; then
      echo "  journal de la branche $b :"
      if lire "$LP/log/?h=$b" "$W/lp-log.html"; then
        python3 -I -c '
import re, sys
t = open(sys.argv[1], encoding="utf-8", errors="replace").read()
d = re.findall(r"title=.(\d{4}-\d{2}-\d{2}) \d{2}:\d{2}:\d{2} [+-]\d{4}", t)
rows = re.findall(r"<tr[^>]*>(.*?)</tr>", t, re.S)
auteurs = set()
for r in rows:
    cells = re.findall(r"<td[^>]*>(.*?)</td>", r, re.S)
    if len(cells) >= 3 and re.search(r"\d{4}-\d{2}-\d{2}", r):
        auteurs.add(re.sub(r"<[^>]+>", "", cells[2]).strip())
print("  commits listés sur la première page : %d ; depuis %s : %d" % (len(d), sys.argv[2][:10], sum(1 for x in d if x >= sys.argv[2][:10])))
print("  plus récent : %s ; plus ancien de la page : %s" % (max(d) if d else "aucun", min(d) if d else "aucun"))
print("  auteurs distincts sur la page (comptés, non nommés) : %d" % len([a for a in auteurs if a]))
' "$W/lp-log.html" "$DEPUIS"
      fi
    else
      echo "  aucune branche nommant noble ou 24.04 : journal non lu"
    fi
  fi
}

{
  echo "# j3-releve.sh $ETAPES, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for e in $ETAPES; do case "$e" in g1|g2|g3) "$e" ;; *) echo "étape inconnue : $e" ;; esac; done
  echo "## hôtes joints, face à la liste accordée"
  grep -oE 'https?://[A-Za-z0-9.-]+' "$W/gh-verbeux.txt" | sed -E 's#https?://##' >> "$W/hotes.txt" || true
  for h in $(sort -u "$W/hotes.txt"); do case " $ACCORDES " in *" $h "*) echo "  OK   $h" ;; *) echo "  ÉCART $h" ;; esac; done
  : > "$W/gh-verbeux.txt"
  echo "  journal verbeux de gh vidé"
  echo "## erreurs de curl : $(wc -l < "$W/curl-err.txt") ligne(s)"
  sed -E 's#https?://([A-Za-z0-9.-]+)[^ ]*#\1#g' "$W/curl-err.txt" | sed 's/^/  /'
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | masque | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' > "$L"
cat "$L"
