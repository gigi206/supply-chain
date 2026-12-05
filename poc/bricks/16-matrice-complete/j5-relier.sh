#!/usr/bin/env bash
# Brique 16, J5 : relier ou écarter l'archive container-base du compose CentOS Stream 10 du 30/11
# (prédictions : resultats/j5-predictions.md, 24b381dd).
# Accord du propriétaire : « L'archive seule (Reco.) », réponse reçue à 2026-12-05T13:07:52Z,
#   un hôte : composes.stream.centos.org, un fichier, 2 requêtes, pour la comparaison seulement.
# curl : HTTPS seul, sans -L, aucune redirection suivie. Chemin, taille et sha256 lus dans images.json gardé par J4.
# L'archive va dans un dossier vide du cache ; ses membres sont lus par Python sans extraire la racine ; elle est effacée
# après la lecture ; seuls index.json, le manifeste et la config sont gardés. Ni amorce, ni épinglage, ni Zot, ni pod, ni VM,
# ni signature, ni installation, ni verdict.
set -uo pipefail
export LC_ALL=C
umask 077
here=$(cd "$(dirname "$0")" && pwd)
C=$HOME/.cache/supply-chain-poc/16
W=$C/j5
L=$here/resultats/j5-relier.log
ACCORDES="composes.stream.centos.org"
BASE_URL=https://composes.stream.centos.org/stream-10/production/CentOS-Stream-10-20261130.0/compose/   # j4-releve.log
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$W" ] || [ -z "$(ls -A "$W")" ] || { echo "dossier non vide : $W" >&2; exit 1; }
mkdir -p "$W" && chmod 700 "$W"
masque() { sed -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e "s#$HOME#~#g"; }

# Entrée de l'archive, lue dans images.json gardé par J4 (jamais recopiée)
read -r CHEMIN TAILLE SOMME < <(python3 -I - "$C/j4/c1-images.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); r = []
def m(x):
    if isinstance(x, dict):
        if x.get("subvariant") == "container-base" and x.get("arch") == "x86_64" and x.get("type") == "container": r.append(x)
        for v in x.values(): m(v)
    elif isinstance(x, list):
        for v in x: m(v)
m(d)
assert len({x["path"] for x in r}) == 1, r
x = r[0]; print(x["path"], x["size"], x["checksums"]["sha256"])
PY
)
ZSTD=$(command -v zstd)   # présent sur l'hôte (linuxbrew, v1.6.0), rien installé
BASE_DIGEST=$(sed -n '/^### quay.io\/centos\/centos:stream10/,/^cosign tree/s/.*base\.digest = sha256:\([0-9a-f]\{64\}\)$/\1/p' "$here/resultats/j1-images.log")
QUAY_CFG=$C/j3/centos-config.json
for v in CHEMIN TAILLE SOMME BASE_DIGEST ZSTD; do [ -n "${!v}" ] || { echo "valeur vide : $v ; rien n'est demandé" >&2; exit 1; }; done
[ ${#SOMME} = 64 ] && [ ${#BASE_DIGEST} = 64 ] || { echo "somme ou digest de longueur inattendue" >&2; exit 1; }
A=$W/archive.oci.tar

{
  echo "# j5-relier.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "## archive lue dans images.json (J4) : $CHEMIN ; $TAILLE octets ; sha256 ${SOMME:0:12}…"
  U=$BASE_URL$CHEMIN
  read -r c x t r < <(curl -sS --proto '=https' --max-time 30 -I -o /dev/null -w '%{http_code} %{exitcode} %header{content-length} %{redirect_url}\n' "$U" 2>>"$W/curl-err.txt")
  echo "  HEAD : HTTP ${c:-?}, curl ${x:-?}, taille annoncée ${t:-?}$( [ -n "${r:-}" ] && printf ' ; redirection vers l hôte %s, non suivie' "$(printf '%s' "$r" | sed -E 's#^https?://([^/]*).*#\1#')")"
  if [ "${x:-1}" = 0 ] && [ "$c" = 200 ] && [ "$t" = "$TAILLE" ]; then
    read -r c x < <(curl -sS --proto '=https' --max-time 300 --max-filesize 70000000 -o "$A" -w '%{http_code} %{exitcode}\n' "$U" 2>>"$W/curl-err.txt")
    echo "  GET : HTTP ${c:-?}, curl ${x:-?}, $(stat -c %s "$A" 2>/dev/null || echo 0) octets"
  else
    echo "  KO   HEAD non conforme : GET non fait"; x=1
  fi
  if [ "${x:-1}" = 0 ] && [ "$c" = 200 ]; then
    python3 -I - "$A" "$TAILLE" "$SOMME" "$BASE_DIGEST" "$QUAY_CFG" "$W" "$ZSTD" <<'PY'
import gzip, hashlib, json, os, subprocess, sys, tarfile, traceback
a, taille, somme, base, qcfg, w, zstd = sys.argv[1:8]
def ok(nom, v, attendu): print("  %s %s : %s%s" % ("OK  " if v == attendu else "KO  ", nom, str(v)[:19], "" if v == attendu else " (attendu %s)" % str(attendu)[:19]))
def etape(nom, f):
    try:
        return f()
    except Exception as e:
        print("  ÉCHEC de l'étape « %s » : %s %s" % (nom, type(e).__name__, str(e)[:120])); return None
h = hashlib.sha256()
with open(a, "rb") as f:
    for b in iter(lambda: f.read(1 << 20), b""): h.update(b)
ok("taille de l'archive face à images.json", str(os.path.getsize(a)), taille)
ok("sha256 de l'archive face à images.json", h.hexdigest(), somme)
if h.hexdigest() != somme: sys.exit(0)
complet = True
t = etape("ouverture de l'archive", lambda: tarfile.open(a))
if t is None: sys.exit(0)
mem = {m.name[2:] if m.name.startswith("./") else m.name: m for m in t.getmembers()}
print("  membres de l'archive : %d ; racine : %s" % (len(mem), " ".join(sorted(n for n in mem if "/" not in n))[:200]))
def lire(n): return t.extractfile(mem[n]).read()
def garde(nom, b): open(os.path.join(w, nom), "wb").write(b)   # octets bruts : sha256 redonne le digest
def blob(dg, nom):
    b = lire("blobs/sha256/" + dg.split(":")[1]); garde(nom, b)
    ok("sha256 du blob " + dg[7:19] + " (" + nom + ")", "sha256:" + hashlib.sha256(b).hexdigest(), dg)
    return b
etape("oci-layout", lambda: print("  oci-layout : %s" % lire("oci-layout").decode()[:80]))
idx = etape("index.json", lambda: lire("index.json"))
if idx is None: sys.exit(0)
garde("index.json", idx)
print("  sha256 de index.json : %s… ; égal à base.digest : %s" % (hashlib.sha256(idx).hexdigest()[:12], hashlib.sha256(idx).hexdigest() == base))
mans = etape("liste des manifestes", lambda: json.loads(idx)["manifests"]) or []
print("  T2 manifestes désignés par index.json : %d" % len(mans))
qdiff = etape("config de quay.io", lambda: json.load(open(qcfg))["rootfs"]["diff_ids"]) or []
for i, md in enumerate(mans):
    k = i + 1
    print("### manifeste %d : %s… (%s ; plateforme %s)" % (k, md["digest"][7:19], md.get("mediaType"), md.get("platform")))
    print("  T3 digest du manifeste égal à base.digest (%s…) : %s" % (base[:12], md["digest"] == "sha256:" + base))
    m = etape("manifeste %d" % k, lambda: json.loads(blob(md["digest"], "manifeste-%d.json" % k)))
    if m is None or "config" not in m:
        print("  manifeste %d sans config (index imbriqué ?) : %s" % (k, sorted(m.keys()) if m else "-")); complet = False; continue
    c = etape("config %d" % k, lambda: json.loads(blob(m["config"]["digest"], "config-%d.json" % k)))
    if c is None: complet = False; continue
    dids = c.get("rootfs", {}).get("diff_ids", [])
    print("  config : created %s ; diff_ids déclarés %d" % (c.get("created"), len(dids)))
    for e in c.get("history", []):
        print("  T5 historique : %s %s" % (e.get("created"), (e.get("created_by") or "-")[:70]))
    for j, ly in enumerate(m.get("layers", [])):
        mt = ly.get("mediaType", "")
        print("  couche %d : %s… ; %s octets ; %s" % (j + 1, ly["digest"][7:19], ly.get("size"), mt))
        def calcule():
            f = t.extractfile(mem["blobs/sha256/" + ly["digest"].split(":")[1]])
            hc = hashlib.sha256(); hd = hashlib.sha256()
            if mt.endswith("gzip"):
                class Tee:
                    def read(self, n=-1):
                        b = f.read(n); hc.update(b); return b
                g = gzip.GzipFile(fileobj=Tee())
                for b in iter(lambda: g.read(1 << 20), b""): hd.update(b)
            elif mt.endswith("zstd"):
                p = subprocess.Popen([zstd, "-dc"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
                import threading
                def nourrir():
                    for b in iter(lambda: f.read(1 << 20), b""): hc.update(b); p.stdin.write(b)
                    p.stdin.close()
                th = threading.Thread(target=nourrir); th.start()
                for b in iter(lambda: p.stdout.read(1 << 20), b""): hd.update(b)
                th.join(); assert p.wait() == 0, "zstd rc %s" % p.returncode
            elif mt.endswith("tar"):
                for b in iter(lambda: f.read(1 << 20), b""): hc.update(b); hd.update(b)
            else:
                raise ValueError("compression non prévue : " + mt)
            ok("digest de la couche recalculé", "sha256:" + hc.hexdigest(), ly["digest"])
            return "sha256:" + hd.hexdigest()
        dif = etape("diff_id de la couche %d" % (j + 1), calcule)
        dec = dids[j] if j < len(dids) else None
        if dif: ok("diff_id recalculé face à la config de l'archive", dif, dec)
        else: complet = False
        print("  T4 diff_id %s face au diff_id déclaré par quay.io (%s…) : %s" % ("recalculé" if dif else "déclaré (non recalculé)", qdiff[0][7:19] if qdiff else "-", (dif or dec) in qdiff))
if complet and mans:
    open(os.path.join(w, "lecture-complete"), "w").write("1\n")
    print("  lecture allée au bout")
else:
    print("  lecture incomplète : l'archive est gardée")
PY
  fi
  echo "## effacement de l'archive"
  if [ -e "$W/lecture-complete" ]; then
    find "$HOME/.cache/supply-chain-poc/16/j5" -maxdepth 1 -name 'archive.oci.tar' -delete
  else
    echo "  ÉCART : lecture incomplète ou non faite, archive gardée (si présente) pour une relecture hors réseau"
  fi
  echo "  restants : $(ls "$W" | tr '\n' ' ')"
  echo "## hôte joint, face à la liste accordée"
  h=${BASE_URL#https://}; h=${h%%/*}; case " $ACCORDES " in *" $h "*) echo "  OK   $h (par construction : seul hôte des 2 requêtes, HEAD et GET, sans redirection suivie)" ;; *) echo "  ÉCART $h" ;; esac
  echo "## erreurs de curl : $(wc -l < "$W/curl-err.txt" 2>/dev/null || echo 0) ligne(s)"
  sed -E 's#https?://([A-Za-z0-9.-]+)[^ ]*#\1#g' "$W/curl-err.txt" 2>/dev/null | sed 's/^/  /'
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | masque | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' > "$L"
cat "$L"
