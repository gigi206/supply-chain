#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon I : tirage du manifeste amd64 de ubuntu:24.04 (b7521181, lu dans u24-releve-image.log), lecture
# de sa couche sur l'hôte, copie par digest dans Zot sous amont/library/ubuntu (sans tag, modèle de la 06). Prédictions I1 à I9 et
# liste des commandes : resultats/u24-i-predictions.md (dbe79141, retouché en 19947efa). Accord nommé : « Autoriser I (Reco.) »,
# question 2026-12-11T11:02:49Z, réponse 11:53:32Z (journal de la session).
#   reseau   ACCORD ; une seule fois (refusé si le layout existe) : oras cp --debug depuis docker.io en anonyme vers un layout OCI ;
#            noms d'hôte extraits en tube (méthode de K1 de la 15), aucun fichier brut (I1)
#   lecture  hors réseau, rejouable (sous-dossier neuf lecture.XXXXXX) : chaîne des digests (I2, I3), versions installées (I4),
#            outils (I5), trousseau d'apt (I6) ; couche lue en flux par tarfile, sans extraction (seuls status et trousseau écrits)
#   publier  ACCORD ; une seule fois : exige « bilan : publication admise » de lecture ; GET anonyme (404 exigé), copie par
#            poc-ecriture (ÉCRITURE DÉFINITIVE), recopie depuis Zot dans tire.XXXXXX, copie d'authentification effacée (I7, I8)
#   grafana  ACCORD ; au moins 5 min après la ligne « # fin » de publier : compte des lignes d'audit de Zot (I9)
# Ni VM, ni kubectl, ni sudo, ni signature. Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-i, du vrai Zot (publier)
# et du journal resultats/u24-i-<étape>.log (jeton|token, $HOME, IPv4, adresses masqués). Le journal ne porte que des noms de
# paquets, des versions, des comptes, des digests et des empreintes ; status (champs Maintainer) reste dans le cache.
# Usage (racine du dépôt) : [ACCORD="Autoriser I (Reco.)"] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-i.sh <étape>
set -euo pipefail
export LC_ALL=C
umask 077
e=${1:-}
case $e in reseau|lecture|publier|grafana) ;; *) echo "usage : $0 <reseau|lecture|publier|grafana>" >&2; exit 2 ;; esac
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, P, S, auth_zot
R16=$h/resultats
C16=$HOME/.cache/supply-chain-poc/16
T=$C16/u24-i
OCI=$T/oci
U24=$C16/u24
RELEVE_LOG=$R16/u24-releve-image.log
AMD64_JSON=$U24/image/amd64.json
J2KR=$C16/j2/u24-gnupg/cles.gpg
UBU_FPR=F6ECB3762474EDA9D21B7022871920D1991BC93C   # empreinte publique d'Ubuntu (J2), relue dans le trousseau de J2 ci-dessous
DEPOT=amont/library/ubuntu
JLE=$R16/u24-i-lecture.log
JP=$R16/u24-i-publier.log
j=$R16/u24-i-$e.log
CA=$P/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
OCI_MANIFESTE=application/vnd.oci.image.manifest.v1+json
OUTILS="bash apt-get awk cat chmod cp cut date du find grep head id kill mkdir mv nproc rm sha256sum sleep sort stat tail tar timeout touch wc gzip"
trap 'find ~/.cache/supply-chain-poc/16/u24-i/auth -mindepth 1 -delete 2> /dev/null' EXIT   # copie d'authentification, même en cas d'échec

D=$(sed -n 's/^  descripteur amd64 de l.index proposé (digest, created, revision) : \(sha256:[0-9a-f]\{64\}\) .*/\1/p' "$RELEVE_LOG")
[ "$(grep -cE '^sha256:[0-9a-f]{64}$' <<< "$D")" = 1 ] || { echo "digest amd64 illisible dans ${RELEVE_LOG##*/}" >&2; exit 1; }
[ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
case $e in
  reseau|publier|grafana) [ "${ACCORD:-}" = "Autoriser I (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire" >&2; exit 1; } ;;
esac
case $e in
  reseau) test ! -e "$OCI" || { echo "existe déjà : $OCI (reprise à demander, dossier neuf)" >&2; exit 1; } ;;
  lecture) for x in "$OCI/index.json" "$AMD64_JSON" "$J2KR" "$U24/noble/main/Packages" "$U24/noble-security/main/Packages" \
                    "$U24/noble-updates/main/Packages"; do test -s "$x" || { echo "entrée absente : $x" >&2; exit 1; }; done ;;
  publier) test -s "$S/zot-poc-ecriture.password" || { echo "mot de passe de poc-ecriture absent" >&2; exit 1; }
           grep -q '^bilan : publication admise' "$JLE" 2> /dev/null || { echo "lecture non tenue : $JLE" >&2; exit 1; } ;;
  grafana) test -s "$S/grafana-auditeur.password" || { echo "mot de passe de l'auditeur absent" >&2; exit 1; } ;;
esac

attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; exit 1; fi; }
s64() { sha256sum < "$1" | cut -c1-64; }

etape_reseau() { # I1
  local rc hors n
  mkdir -p "$T"; printf '{}\n' > "$T/vide.json"
  echo "référence : docker.io/library/ubuntu@$D ; $(oras version | head -1)"
  set +e
  oras cp --debug --from-registry-config "$T/vide.json" "docker.io/library/ubuntu@$D" --to-oci-layout "$OCI@$D" < /dev/null 2>&1 \
    | grep -oE 'https://[A-Za-z0-9.-]+' | sort -u > "$T/hotes.txt"
  rc=${PIPESTATUS[0]}
  set -e
  echo "hôtes joints (noms seulement, mode débogage d'oras, méthode de K1) :"; sed 's/^/    /' "$T/hotes.txt"
  n=$(wc -l < "$T/hotes.txt")
  hors=$(grep -cvxE 'https://(auth\.docker\.io|registry-1\.docker\.io|production\.cloudfront\.docker\.com)' "$T/hotes.txt" || true)
  if [ "$n" = 0 ]; then echo "I1 hôtes : non établis (aucun nom extrait)"; else echo "I1 hôtes hors des trois noms prédits : $hors"; fi
  attendu "I1 code de oras cp" "$rc" 0
  echo "bilan : tirage fait"
}

etape_lecture() { # I2 à I6
  local L mf cfg ly lf
  L=$(mktemp -d "$T/lecture.XXXXXX"); echo "passage : ${L##*/}"
  attendu "I2 manifeste nommé dans l'index du layout" "$(jq -r --arg d "$D" '[.manifests[] | select(.digest == $d)] | length' "$OCI/index.json")" 1
  mf=$OCI/blobs/sha256/${D#sha256:}
  attendu "I2 sha256 du manifeste" "sha256:$(s64 "$mf")" "$D"
  attendu "I2 manifeste égal à celui du relevé (amd64.json)" "$(s64 "$mf")" "$(s64 "$AMD64_JSON")"
  cfg=$(jq -r '.config.digest' "$mf")
  attendu "I3 sha256 de la configuration" "sha256:$(s64 "$OCI/blobs/sha256/${cfg#sha256:}")" "$cfg"
  attendu "I3 une seule couche" "$(jq '.layers | length' "$mf")" 1
  ly=$(jq -r '.layers[0].digest' "$mf"); lf=$OCI/blobs/sha256/${ly#sha256:}
  attendu "I3 sha256 de la couche" "sha256:$(s64 "$lf")" "$ly"
  attendu "I3 taille de la couche" "$(stat -c %s "$lf")" 29793821
  python3 -I - "$lf" "$L" <<'PY'
import os, re, sys, tarfile
lf, L = sys.argv[1:3]
os.mkdir(os.path.join(L, "cles"), 0o700)
noms, apt = [], []
with tarfile.open(lf, "r|gz") as t:
    for m in t:
        n = m.name
        while n.startswith("./"): n = n[2:]
        n = n.lstrip("/")
        genre = "lien" if (m.issym() or m.islnk()) else ("fichier" if m.isfile() else "autre")
        if n.startswith("usr/bin/") or n.startswith("bin/"): noms.append(n + "\t" + genre)
        if n == "var/lib/dpkg/status" and m.isfile():
            with open(os.path.join(L, "status"), "wb") as f: f.write(t.extractfile(m).read())
        if n == "usr/share/keyrings/ubuntu-archive-keyring.gpg" or (n.startswith("etc/apt/trusted.gpg.d/") and n.count("/") == 3):
            apt.append(n + "\t" + genre)
            if m.isfile():
                with open(os.path.join(L, "cles", re.sub(r"[^A-Za-z0-9._-]", "_", n)), "wb") as f: f.write(t.extractfile(m).read())
with open(os.path.join(L, "membres.tsv"), "w") as f: f.write("".join(x + "\n" for x in noms))
with open(os.path.join(L, "trousseau.tsv"), "w") as f: f.write("".join(x + "\n" for x in apt))
PY
  attendu "I4 status lu dans la couche" "$(test -s "$L/status" && echo oui || echo non)" oui
  echo "## I4 versions installées contre le maximum de noble et noble-security (main et universe, index à T)"
  python3 -I - "$L/status" "$U24" <<'PY'
import subprocess, sys
st, u = sys.argv[1:3]
def blocs(p):
    for b in open(p, encoding="utf-8", errors="replace").read().split("\n\n"):
        d = {}
        for l in b.split("\n"):
            if ": " in l and not l.startswith(" "):
                k, v = l.split(": ", 1); d[k] = v
        if "Package" in d: yield d
def gt(a, b): return subprocess.run(["dpkg", "--compare-versions", a, "gt", b]).returncode == 0
def index(poches):
    r = {}
    for po in poches:
        for c in ("main", "universe"):
            for d in blocs("%s/%s/%s/Packages" % (u, po, c)):
                v = d.get("Version")
                if v and (d["Package"] not in r or gt(v, r[d["Package"]])): r[d["Package"]] = v
    return r
base, upd = index(["noble", "noble-security"]), index(["noble-updates"])
inst = [(d["Package"], d["Version"]) for d in blocs(st) if d.get("Status") == "install ok installed"]
cl = {"égale": [], "plus ancienne": [], "plus récente": [], "absente des index": []}
for p, v in sorted(inst):
    if p not in base: cl["absente des index"].append((p, v, ""))
    elif v == base[p]: cl["égale"].append((p, v, ""))
    elif gt(v, base[p]): cl["plus récente"].append((p, v, "noble-updates à T : " + ("même version" if upd.get(p) == v else upd.get(p, "absent"))))
    else: cl["plus ancienne"].append((p, v, "max noble/security : " + base[p]))
print("  installés : %d" % len(inst))
for k, l in cl.items():
    print("  %s : %d" % (k, len(l)))
    if k != "égale":
        for p, v, x in l: print("    %s %s%s" % (p, v, (" (" + x + ")") if x else ""))
PY
  echo "## I5 outils (membres usr/bin/ ou bin/, liens d'alternatives non suivis)"
  local o abs="" pre=0
  for o in $OUTILS; do
    if grep -qE "^(usr/)?bin/$o	" "$L/membres.tsv"; then pre=$((pre + 1)); else abs="$abs $o"; fi
  done
  echo "  présents : $pre sur $(wc -w <<< "$OUTILS") ; absents :${abs:- aucun}"
  if grep -qE '^(usr/)?bin/xz	' "$L/membres.tsv"; then echo "  xz : présent ($(grep -E '^(usr/)?bin/xz	' "$L/membres.tsv" | cut -f2 | head -1))"; else echo "  xz : absent"; fi
  echo "## I6 trousseau d'apt de l'image (empreintes seules)"
  sed 's/^/  membre : /' "$L/trousseau.tsv"
  mkdir -m 700 "$L/gnupg"
  local f ki kj
  ki=$(for f in "$L"/cles/*; do [ -f "$f" ] && gpg --homedir "$L/gnupg" --no-default-keyring --with-colons --show-keys "$f" 2> /dev/null; done | awk -F: '$1 == "pub" {p = 1; next} $1 == "fpr" && p {print $10; p = 0}' | sort -u)
  kj=$(gpg --homedir "$L/gnupg" --no-default-keyring --with-colons --show-keys "$J2KR" 2> /dev/null | awk -F: '$1 == "pub" {p = 1; next} $1 == "fpr" && p {print $10; p = 0}' | sort -u)
  echo "  clés principales de l'image : $(echo "$ki" | grep -c . || true) ; de J2 : $(echo "$kj" | grep -c . || true)"
  echo "$ki" | sed 's/^/    image : /'
  echo "$kj" | sed 's/^/    J2    : /'
  attendu "I6 clé d'Ubuntu de J2 dans le trousseau de J2" "$(grep -cx "$UBU_FPR" <<< "$kj" || true)" 1
  attendu "I6 clé d'Ubuntu de J2 dans le trousseau de l'image" "$(grep -cx "$UBU_FPR" <<< "$ki" || true)" 1
  echo "bilan : publication admise (I2, I3, I6 tenues)"
}

etape_publier() { # I7, I8
  local code Tr c
  code=$(curl -q -sS --proto '=https' --max-time 30 --cacert "$CA" -H "Accept: $OCI_MANIFESTE" -o /dev/null \
    -w '%{http_code}' "https://$REG_HOTE/v2/$DEPOT/manifests/$D" 2>> "$T/curl-err.txt" || true)
  attendu "I7 GET anonyme de $DEPOT@$D avant écriture (tout autre code arrête sans écrire)" "${code:-000}" 404
  (umask 077 && mkdir -p "$T/auth") && auth_zot "$T/auth/config.json"
  oras cp --from-oci-layout "$OCI@$D" "$REG_HOTE/$DEPOT@$D" --to-ca-file "$CA" --to-registry-config "$T/auth/config.json" < /dev/null > /dev/null
  echo "copie dans Zot faite : $DEPOT@$D"
  Tr=$(mktemp -d "$T/tire.XXXXXX")
  oras cp "$REG_HOTE/$DEPOT@$D" --from-ca-file "$CA" --from-registry-config "$T/auth/config.json" --to-oci-layout "$Tr/oci@$D" < /dev/null > /dev/null
  attendu "I8 manifeste recopié depuis Zot" "sha256:$(s64 "$Tr/oci/blobs/sha256/${D#sha256:}")" "$D"
  for c in $(jq -r '.config.digest, .layers[].digest' "$OCI/blobs/sha256/${D#sha256:}"); do
    attendu "I8 blob recopié ${c:7:12}" "sha256:$(s64 "$Tr/oci/blobs/sha256/${c#sha256:}")" "$c"
  done
  find ~/.cache/supply-chain-poc/16/u24-i/auth -mindepth 1 -delete
  attendu "I8 copie d'authentification effacée" "$(find "$T/auth" -mindepth 1 | wc -l)" 0
  echo "UBUNTU_AMORCE=$REG/$DEPOT@$D"
  echo "bilan : tout OK"
}

graf() { # expression début fin (secondes) : nombre de lignes dans la fenêtre (jamais de corps de réponse) ; repris de u24-node-n4.sh
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -q -sS -K - --max-time 30 --cacert "$CA" "$GRAF/api/ds/query" -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg e "sum(count_over_time($1 [$(( $3 - $2 + 60 ))s]))" --arg f "$(( ($2 - 60) * 1000 ))" --arg t "$(( ($3 + 60) * 1000 ))" \
        '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:$f,to:$t}')" \
    | jq -r '[.results.A.frames[]? | (.data.values[1] // [])[-1]] | add // 0'
}
fenetre() { # journal : « début fin » en secondes (première ligne « # … AAAA-MM-JJTHH:MM:SSZ, … » et ligne « # fin … »)
  local d f
  d=$(sed -n '1s/^# .*, \([0-9-]\{10\}T[0-9:]\{8\}Z\),.*/\1/p' "$1")
  f=$(sed -n 's/^# fin \([0-9-]\{10\}T[0-9:]\{8\}Z\).*/\1/p' "$1" | tail -1)
  [ -n "$d" ] && [ -n "$f" ] || { echo "fenêtre illisible dans ${1##*/}" >&2; return 1; }
  echo "$(date -u -d "$d" +%s) $(date -u -d "$f" +%s)"
}
etape_grafana() { # I9
  local d f n
  read -r d f < <(fenetre "$JP")
  n=$(graf "{noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT\" |= \"poc-ecriture\"" "$d" "$f")
  echo "     $n ligne(s), fenêtre de ${JP##*/} ($(date -u -d "@$d" +%H:%M:%S) à $(date -u -d "@$f" +%H:%M:%S) UTC, ± 60 s)"
  attendu "I9 lignes d'audit de Zot (poc-ecriture sous $DEPOT), au moins une" "$([ "${n:-0}" -gt 0 ] 2> /dev/null && echo oui || echo "non (${n:-0})")" oui
  echo "bilan : tout OK"
}

if [ "$e" = grafana ]; then   # garde des 5 min AVANT l'ouverture du journal (un lancement trop tôt n'en laisse aucun)
  read -r _ fp < <(fenetre "$JP" || true)
  [ -n "${fp:-}" ] && [ $(( $(date -u +%s) - fp )) -ge 300 ] \
    || { echo "KO   publier sans fin lisible, ou moins de 5 min depuis sa fin : aucun journal écrit" >&2; exit 1; }
fi
set +e   # la ligne « # fin » est écrite même si l'étape échoue
( set -e; echo "# u24-i.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"; "etape_$e" ) 2>&1 \
  | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#\b([0-9]{1,3}\.){3}[0-9]{1,3}\b#[adresse]#g' \
  | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
rc=${PIPESTATUS[0]}
set -e
echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"
exit "$rc"
