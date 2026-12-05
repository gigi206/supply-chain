#!/usr/bin/env bash
# Auto-amorçage, G1 : garder la graine sbuild-debian13 (builder en service) hors de Zot, dans le cache OCI de l'hôte
# (prédictions : g1-predictions.md, ab229b80 retouché en f1803a0a).
# Accord du propriétaire : « Image et provenance (Reco.) », réponse reçue à 2026-12-05T19:47:44Z :
#   lecture anonyme du vrai Zot (une image par digest, liste des étiquettes de son dépôt, ses referrers, les objets de
#   signature et d'attestation qui la désignent, trois HEAD informatifs) ; écriture dans le cache de l'hôte seulement.
#   Ni pod, ni VM touchée, ni signature, ni écriture dans Zot, ni installation ; l'amorce trixie n'est pas tirée.
# Confinement : DOCKER_CONFIG vide (aucun identifiant), TUF_ROOT neuf, mandataire mort (127.0.0.1:9) avec la seule
# exception de l'adresse de Zot : toute requête vers un autre hôte échoue et se lit dans les erreurs.
# Digests et adresse lus dans les fichiers du dépôt, jamais recopiés.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/g1-graine.sh <étape>
#   sec       lectures locales seulement (valeurs lues), aucune requête
#   verifier  <disposition> <digest> : contrôles hors réseau d'une disposition OCI (essai)
#   graine    le passage (journal : g1-graine.log)
set -uo pipefail
export LC_ALL=C
umask 077
here=$(cd "$(dirname "$0")" && pwd)
B=$here/../..
O8=$HOME/.cache/supply-chain-poc/08
CA=$O8/pki/ca-poc.crt
CLE=$B/08-trust-plane/resultats/chains-cle-publique.pem
JREJEU=$B/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log
DEPOT=builds/builders/sbuild-debian13
DEST=$O8/telechargements/oci/graines/$DEPOT
W=$HOME/.cache/supply-chain-poc/16/g1
L=$here/g1-graine.log

REG=$(sed -n 's/^REG_HOTE=\([0-9.]*:[0-9]*\) .*/\1/p' "$B/08-trust-plane/commun.sh")
IP=${REG%%:*}
D=$(sed -n 's/^OK   E6 digest publié : sha256:\([0-9a-f]\{64\}\)$/\1/p' "$JREJEU")
read -r RAC_T RAC_D < <(sed -n 's/^OK   E3 mmdebstrap racine : \([0-9]*\) \([0-9a-f]\{64\}\)$/\1 \2/p' "$JREJEU")
read -r CHR_D CHR_T < <(sed -n 's/^OK   E5 couche du chroot, configuration : \([0-9a-f]\{64\}\) \([0-9]*\) [0-9a-f]\{64\}$/\1 \2/p' "$JREJEU")
AUTRES=$(grep -rhoE "sbuild-debian13@sha256:[0-9a-f]{64}" "$B" 2>/dev/null | sed 's/.*sha256://' | sort -u | grep -v "^$D$" | tr '\n' ' ')

masque() { sed -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e "s#$HOME#~#g" \
  | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]'; }

valeurs() {
  echo "## valeurs lues dans le dépôt"
  echo "  Zot : $REG (commun.sh de la 08) ; exception du mandataire : $IP"
  echo "  digest de la graine : ${D:-VIDE} (E6 du rejeu du 01/12)"
  echo "  couche racine : ${RAC_D:0:12}… ${RAC_T:-VIDE} octets (E3) ; couche du chroot : ${CHR_D:0:12}… ${CHR_T:-VIDE} octets (E5)"
  echo "  autres digests cités (HEAD informatifs) : $(for a in $AUTRES; do printf '%s… ' "${a:0:8}"; done)"
  echo "  clé de Chains : $(sha256sum < "$CLE" | cut -c1-12)… ; CA du PoC : $([ -s "$CA" ] && echo présente || echo ABSENTE)"
  local v
  for v in REG IP D RAC_T RAC_D CHR_D CHR_T; do [ -n "${!v}" ] || { echo "KO   valeur vide : $v ; rien n'est demandé"; return 1; }; done
  [ "$(wc -w <<<"$AUTRES")" = 3 ] || { echo "KO   $(wc -w <<<"$AUTRES") autres digests au lieu de 3"; return 1; }
  [ -s "$CA" ] && [ -s "$CLE" ] || { echo "KO   CA ou clé absente"; return 1; }
}

verifier() { # disposition digest [taille-racine digest-racine digest-chroot taille-chroot]
  python3 -I - "$@" <<'PY'
import hashlib, json, os, sys
lay, d = sys.argv[1], sys.argv[2]
attendu = sys.argv[3:7]
ko = 0
def ok(n, v, a):
    global ko
    print("  %s %s : %s%s" % ("OK  " if v == a else "KO  ", n, str(v)[:24], "" if v == a else " (attendu %s)" % str(a)[:24]))
    ko += v != a
bl = os.path.join(lay, "blobs", "sha256")
n = t = 0; mauvais = []
for f in sorted(os.listdir(bl)):
    h = hashlib.sha256()
    with open(os.path.join(bl, f), "rb") as x:
        for b in iter(lambda: x.read(1 << 20), b""): h.update(b)
    n += 1; t += os.path.getsize(os.path.join(bl, f))
    if h.hexdigest() != f: mauvais.append(f[:12])
print("  blobs : %d ; %d octets ; sha256 différent du nom : %d %s" % (n, t, len(mauvais), " ".join(mauvais)))
ko += len(mauvais) > 0
idx = json.load(open(os.path.join(lay, "index.json")))
print("  index.json : %d entrée(s) : %s" % (len(idx.get("manifests", [])), " ; ".join(
    "%s… %s" % (m["digest"][7:19], (m.get("annotations") or {}).get("org.opencontainers.image.ref.name", "-")) for m in idx.get("manifests", []))))
def complet(dg, nom, prof=0):
    # chaque descripteur déclaré (config, couches, manifestes d'un index) présent sur le disque, à la bonne taille
    global ko
    f = os.path.join(bl, dg.split(":")[-1])
    if not os.path.exists(f):
        print("  KO   %s : manifeste %s… absent" % (nom, dg[-64:][:12])); ko += 1; return
    x = json.load(open(f)); manque = []
    descs = ([x["config"]] if "config" in x else []) + x.get("layers", []) + x.get("manifests", [])
    for de in descs:
        g = os.path.join(bl, de["digest"].split(":")[1])
        if not os.path.exists(g) or os.path.getsize(g) != de["size"]: manque.append(de["digest"][7:19])
    print("  %s complétude de %s (%s… ; %s ; artifactType %s) : %d descripteur(s), %d absent(s) ou de taille fausse %s" % (
        "OK  " if not manque else "KO  ", nom, dg[-64:][:12], x.get("mediaType"), x.get("artifactType") or (x.get("config") or {}).get("mediaType"),
        len(descs), len(manque), " ".join(manque)))
    ko += len(manque) > 0
    for de in x.get("manifests", []):
        if prof < 3: complet(de["digest"], nom + " > " + de["digest"][7:15], prof + 1)
complet("sha256:" + d, "la graine")
for e in idx.get("manifests", []):
    if e["digest"] != "sha256:" + d:
        complet(e["digest"], "entrée " + ((e.get("annotations") or {}).get("org.opencontainers.image.ref.name") or e["digest"][7:15]))
p = os.path.join(bl, d)
if not os.path.exists(p):
    print("  KO   manifeste %s… absent de la disposition" % d[:12]); sys.exit(1)
m = json.load(open(p))
print("  manifeste %s… : %s ; config %s… ; %d couche(s)" % (d[:12], m.get("mediaType"), m["config"]["digest"][7:19], len(m.get("layers", []))))
for i, ly in enumerate(m.get("layers", [])):
    print("    couche %d : %s… %s octets ; %s" % (i + 1, ly["digest"][7:19], ly["size"], ly["mediaType"]))
if attendu:
    rt, rd, cd, ct = attendu
    ly = m.get("layers", [])
    ok("G3 nombre de couches", len(ly), 2)
    if len(ly) == 2:
        ok("G4 couche racine (digest)", ly[0]["digest"], "sha256:" + rd); ok("G3 couche racine (taille)", str(ly[0]["size"]), rt)
        ok("G4 couche du chroot (digest)", ly[1]["digest"], "sha256:" + cd); ok("G3 couche du chroot (taille)", str(ly[1]["size"]), ct)
sys.exit(1 if ko else 0)
PY
}

case "${1:-}" in
  sec) valeurs | masque; exit ;;
  verifier) shift; verifier "$@"; exit ;;
  graine) ;;
  *) echo "usage : $0 sec|verifier <disposition> <digest>|graine" >&2; exit 2 ;;
esac

[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$DEST" ] || [ -z "$(ls -A "$DEST")" ] || { echo "disposition non vide : $DEST" >&2; exit 1; }
# dossier de travail : vide, ou restes d'un G1 en échec seulement (vide/ et tuf/ vides, curl.err)
[ ! -e "$W" ] || [ -z "$(ls -A "$W" | grep -vxE 'vide|tuf|curl.err')" ] && [ -z "$(find "$W/vide" "$W/tuf" -mindepth 1 2>/dev/null)" ] \
  || { echo "dossier de travail non vide : $W" >&2; exit 1; }
mkdir -p "$W/vide" "$W/tuf" && chmod 700 "$W" && : > "$W/curl.err"
export DOCKER_CONFIG=$W/vide TUF_ROOT=$W/tuf
export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9
export NO_PROXY=$IP no_proxy=$IP
ACC='application/vnd.oci.image.manifest.v1+json,application/vnd.docker.distribution.manifest.v2+json,application/vnd.oci.image.index.v1+json'

{
  echo "# g1-graine.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$here" rev-parse --short=8 HEAD), oras $(oras version 2>/dev/null | awk '/^Version/ {print $2}'), cosign $(cosign version 2>&1 | awk '/^GitVersion/ {print $2}')"
  valeurs || exit 1
  U=https://$REG/v2/$DEPOT
  echo "## G1 HEAD du manifeste par digest (anonyme ; échec fermé)"
  read -r c x ct < <(curl -sS --proto '=https' --cacert "$CA" --max-time 20 -I -o /dev/null -H "Accept: $ACC" \
    -w '%{http_code} %{exitcode} %{content_type}\n' "$U/manifests/sha256:$D" 2>>"$W/curl.err")
  echo "  HTTP ${c:-?}, curl ${x:-?}, type ${ct:-?}"
  [ "${c:-}" = 200 ] || { echo "KO   G1 : Zot ne sert pas la graine ; arrêt : rien n'est écrit dans le cache OCI (dossier de travail seulement), aucune VM démarrée"; exit 1; }
  echo "OK   G1 : la graine est servie en lecture anonyme"
  mkdir -p "$DEST"

  echo "## liste des étiquettes du dépôt et referrers du digest"
  c=$(curl -sS --proto '=https' --cacert "$CA" --max-time 20 -o "$W/etiquettes.json" -w '%{http_code}' "$U/tags/list?n=1000" 2>>"$W/curl.err")
  ETIQ=$(python3 -I -c 'import json,sys; t=json.load(open(sys.argv[1])).get("tags") or []; print(len(t)); print(" ".join(x for x in t if x.startswith("sha256-"+sys.argv[2])))' "$W/etiquettes.json" "$D" 2>/dev/null)
  echo "  étiquettes : HTTP $c ; $(head -1 <<<"$ETIQ") au total ; qui désignent la graine : $(sed -n 2p <<<"$ETIQ")"
  [ "$c" = 200 ] && [ -n "$(head -1 <<<"$ETIQ")" ] || echo "KO   liste des étiquettes illisible : objets de signature et d'attestation par étiquette non copiés"
  c=$(curl -sS --proto '=https' --cacert "$CA" --max-time 20 -o "$W/referrers.json" -w '%{http_code}' "$U/referrers/sha256:$D" 2>>"$W/curl.err")
  echo "  referrers : HTTP $c ; $(python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])).get("manifests") or []; print(len(m), "manifeste(s) :", " ; ".join("%s %s %s octets" % (x.get("artifactType") or "-", x["digest"][7:19], x.get("size")) for x in m)); h=[x for x in m if not any(k in (x.get("artifactType") or "") for k in ("sigstore", "in-toto", "dsse"))]; print("\nÉCART %d referrer(s) hors signatures et attestations (copiés par -r) : %s" % (len(h), " ; ".join("%s %s" % (x.get("artifactType") or "-", x["digest"][7:19]) for x in h)) if h else "")' "$W/referrers.json" 2>/dev/null || echo illisible)"

  echo "## copie par digest vers la disposition OCI (oras cp -r : referrers compris)"
  if oras cp -r --from-ca-file "$CA" "$REG/$DEPOT@sha256:$D" --to-oci-layout "$DEST@sha256:$D" > "$W/oras-image.out" 2> "$W/oras-image.err"; then
    echo "OK   image copiée"
  else
    echo "KO   oras cp de l'image : code $? ; disposition gardée en l'état pour lecture"; sed 's/^/  /' "$W/oras-image.err" | tail -5
  fi
  for e in $(sed -n 2p <<<"$ETIQ"); do
    if oras cp --from-ca-file "$CA" "$REG/$DEPOT:$e" --to-oci-layout "$DEST:$e" > "$W/oras-$e.out" 2> "$W/oras-$e.err"; then
      echo "OK   objet copié tel quel : $e ($(oras manifest fetch --oci-layout --descriptor "$DEST:$e" 2>/dev/null | python3 -I -c 'import json,sys; x=json.load(sys.stdin); print(x["digest"][7:19] + "…", x.get("size"), "octets")'))"
    else
      echo "KO   oras cp de $e : code $?"; sed 's/^/  /' "$W/oras-$e.err" | tail -5
    fi
  done

  echo "## G3, G4 : contrôles de la disposition, hors réseau"
  r=$(oras manifest fetch --oci-layout --descriptor "$DEST@sha256:$D" 2>/dev/null | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["digest"])' 2>/dev/null)
  [ "$r" = "sha256:$D" ] && echo "OK   G3 la disposition résout la graine : ${r:7:12}…" || echo "KO   G3 la disposition ne résout pas la graine : ${r:-rien}"
  verifier "$DEST" "$D" "$RAC_T" "$RAC_D" "$CHR_D" "$CHR_T"

  echo "## G2 : provenance (cosign verify-attestation, clé de Chains commitée, sans journal de transparence)"
  rc=0
  cosign verify-attestation --key "$CLE" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG/$DEPOT@sha256:$D" > "$W/att.json" 2> "$W/cosign.err" < /dev/null || rc=$?
  echo "  cosign : code $rc ; $(wc -l < "$W/att.json") enveloppe(s) valide(s)"
  python3 -I - "$W/att.json" "$D" <<'PY'
import base64, json, sys
n = 0
for l in open(sys.argv[1]):
    l = l.strip()
    if not l: continue
    s = json.loads(base64.b64decode(json.loads(l)["payload"]))
    sujets = [x.get("name", "") + "@" + (x.get("digest") or {}).get("sha256", "")[:12] for x in s.get("subject", [])]
    bon = any((x.get("digest") or {}).get("sha256") == sys.argv[2] for x in s.get("subject", []))
    n += bon
    print("  enveloppe : prédicat %s ; buildType %s ; sujets %s ; sujet = graine : %s" % (s.get("predicateType"),
        (s.get("predicate", {}).get("buildDefinition") or {}).get("buildType"), ", ".join(sujets), bon))
print("  %s G2 enveloppes valides dont le sujet est la graine : %d" % ("OK  " if n else "KO  ", n))
PY
  cp "$W/att.json" "$DEST/../sbuild-debian13.cosign-verify-attestation.json" 2>/dev/null && echo "  sortie de cosign gardée à côté de la disposition, pour lecture"
  grep -v '^$' "$W/cosign.err" | sed -E 's#https?://([A-Za-z0-9.:-]+)[^ ]*#\1#g' | sed 's/^/  cosign : /' | head -8

  echo "## HEAD informatifs (sans archivage)"
  for a in $AUTRES; do
    c=$(curl -sS --proto '=https' --cacert "$CA" --max-time 20 -I -o /dev/null -H "Accept: $ACC" -w '%{http_code}' "$U/manifests/sha256:$a" 2>>"$W/curl.err")
    echo "  ${a:0:12}… : HTTP $c"
  done

  echo "## G5 : confinement"
  echo "  TUF_ROOT : $([ -z "$(ls -A "$W/tuf")" ] && echo vide || echo "NON VIDE : $(ls "$W/tuf" | tr '\n' ' ')")"
  echo "  DOCKER_CONFIG : $([ -z "$(ls -A "$W/vide")" ] && echo vide || echo "NON VIDE")"
  m=$(cat "$W"/*.err 2>/dev/null | grep -ciE 'proxyconnect|127\.0\.0\.1:9')
  echo "  requêtes refusées par le mandataire mort (autre hôte que Zot) : $m"
  cat "$W"/*.err 2>/dev/null | grep -iE 'proxyconnect|127\.0\.0\.1:9' | sed -E 's#.*(https?://[A-Za-z0-9.:-]+).*#\1#' | sort | uniq -c | sed 's/^/   /'
  echo "  erreurs de curl : $(wc -l < "$W/curl.err" 2>/dev/null || echo 0) ligne(s)"
  echo "## G6 : place"
  echo "  disposition : $(du -sb "$DEST" | cut -f1) octets ; /home : $(df -BG --output=avail /home | tail -1 | tr -d ' ') libres (Gio)"
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | masque > "$L"
N=$(grep -cE '^ *(KO|ÉCART)' "$L")
echo "écarts : $N" >> "$L"
cat "$L"
[ "$N" = 0 ]
