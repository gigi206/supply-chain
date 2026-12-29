#!/usr/bin/env bash
# Passage à Go 1.26.12 : contrôle de l'archive de go.dev face au module de proxy.golang.org, et notices de licence des fichiers liés.
#   1. archive : sha256 attendu, signature .asc ; tous les fichiers communs avec le module ont le même contenu ;
#   2. binaire du deb compilé avec le Go de l'ARCHIVE : égal à celui compilé avec le Go du MODULE (et à la valeur connue, connus.tsv) ;
#   3. fichiers de go/src liés à ce binaire (méthode de 07d/notices-liees-large.sh) : textes de licence du copyright validé, et
#      lignes au motif élargi, comparés entre la version témoin et la version cible. Une différence = le copyright est à relire.
# Lecture seule de ~/.cache/supply-chain-poc et de la principale (table et fonctions de la 13a, lues par git show). Sans réseau.
# Usage (racine du dépôt) : bash <ce fichier> <témoin> <cible> <sha256 cible> <dossier de l'archive cible> <dossier du .asc> <cache des modules> <journal>
set -uo pipefail
export LC_ALL=C.UTF-8
VT=$1 VC=$2 SC=$3 AC=$4 SIGC=$5 MC=$6 J=$7
h=$(cd "$(dirname "$0")" && pwd); C=$HOME/.cache/supply-chain-poc
W=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/archive-$VT-$VC
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
REF=claude/focused-fermi-ul5y20
declare -A SHA=([1.26.10]=ccfe7ae822d2c2f41f4fe7c956199967a4dac22d0ee0d2b2bfdb440aab3b20c5 [1.26.11]=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec)
SHA[$VC]=$SC; : "${SHA[$VT]:?témoin inconnu}"
CLE=$C/07d/asc-cle/google.gpg SOUS_CLE=0E225917414670F4442C250DFD533C07C264648F
ORIG=$C/07d/deb-go-4/lintian/src/sample-app_1.0.0.orig.tar.gz DIST=$C/w/b03/build-apres/web/dist
mkdir -p "$W/13a" "$W/maison"
git show "$REF:poc/bricks/13a-licences/paquets.py" > "$W/13a/paquets.py"; git show "$REF:poc/bricks/13a-licences/traductions-go-amont.json" > "$W/13a/table.json"
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
compiler() { # goroot dossier : binaire du deb, options de debian/rules
  mkdir -p "$2"; tar -xzf "$ORIG" -C "$2"; mkdir -p "$2/sample-app-1.0.0/web/dist"; cp -a "$DIST/." "$2/sample-app-1.0.0/web/dist/"
  (cd "$2/sample-app-1.0.0" && unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/maison" GOTOOLCHAIN=local GOPROXY=off CGO_ENABLED=0 \
    GOFLAGS="-mod=vendor -buildvcs=false -trimpath" GOCACHE="$2/cache" GOPATH="$2/gopath" "$1/bin/go" build \
    -ldflags "-s -w -buildid= -X main.Version=1.0.0" -o "$2/sample-app" .) > "$2/log" 2>&1 || tail -2 "$2/log"
  strip --remove-section=.comment --remove-section=.note "$2/sample-app"   # comme dh_strip
  sha256sum < "$2/sample-app" | cut -c1-64; }
{
echo "# archive et module, témoin Go $VT, cible Go $VC, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD), principale $(git rev-parse --short=8 "$REF")"
for v in "$VT" "$VC"; do
  a=$C/10/telechargements s=$C/07d/asc m=$C/outils/gomodcache; [ "$v" = "$VC" ] && a=$AC s=$SIGC m=$MC
  f=$a/go$v.linux-amd64.tar.gz; g=$m/golang.org/toolchain@v0.0.1-go$v.linux-amd64
  echo "## Go $v"
  attendu "sha256 de l'archive" "$(sha256sum < "$f" | cut -c1-64)" "${SHA[$v]}"
  attendu "signature .asc" "$(gpgv --keyring "$CLE" --status-fd 1 "$s/go$v.linux-amd64.tar.gz.asc" "$f" 2>/dev/null | awk '$2 == "VALIDSIG" {print $3}')" "$SOUS_CLE"
  mkdir -p "$W/$v/a"; tar -xzf "$f" -C "$W/$v/a"
  (cd "$g" && find . -type f -printf '%P\n' | sort) > "$W/$v/m.txt"; (cd "$W/$v/a/go" && find . -type f -printf '%P\n' | sort) > "$W/$v/a.txt"
  comm -12 "$W/$v/m.txt" "$W/$v/a.txt" > "$W/$v/c.txt"
  echo "fichiers : module $(wc -l < "$W/$v/m.txt"), archive $(wc -l < "$W/$v/a.txt"), communs $(wc -l < "$W/$v/c.txt")"
  attendu "fichiers communs de contenu différent" "$(while IFS= read -r x; do cmp -s "$g/$x" "$W/$v/a/go/$x" || echo "$x"; done < "$W/$v/c.txt" | wc -l)" 0
  attendu "fichiers du module absents de l'archive, hors go.mod renommés" "$(comm -23 "$W/$v/m.txt" "$W/$v/a.txt" | grep -vcE '(^|/)_go\.mod$')" 0
  attendu "go.mod renommés : même contenu dans l'archive" "$(comm -23 "$W/$v/m.txt" "$W/$v/a.txt" | grep -E '(^|/)_go\.mod$' | while IFS= read -r x; do cmp -s "$g/$x" "$W/$v/a/go/${x%_go.mod}go.mod" || echo "$x"; done | wc -l)" 0
  attendu "fichiers de l'archive absents du module, sous bin, pkg ou lib" "$(comm -13 "$W/$v/m.txt" "$W/$v/a.txt" | grep -cE '^(bin|pkg|lib)/')" 0
  ba=$(compiler "$W/$v/a/go" "$W/$v/ba") bm=$(compiler "$g" "$W/$v/bm")
  attendu "binaire du deb : Go de l'archive = Go du module" "$ba" "$bm"
  k=$(awk -F'\t' -v v="$v" '$1 == v {print $5}' "$h/connus.tsv")
  if [ -n "$k" ] && [ "$k" != - ]; then attendu "binaire du deb = valeur connue" "${ba:0:${#k}}" "$k"; else echo "PRÉDIT|$v|binaire du deb|$ba"; fi
done
echo "## notices des fichiers liés, $VT puis $VC"
python3 -I -B - "$W" "$VT" "$VC" <<'EOP'
import hashlib, importlib.util, json, os, re, sys
W, VT, VC = sys.argv[1:4]
sp = importlib.util.spec_from_file_location("paquets", W + "/13a/paquets.py"); P = importlib.util.module_from_spec(sp); sp.loader.exec_module(P)
table = json.load(open(W + "/13a/table.json", encoding="utf-8"))["entrees"] + [{"chemin": "go/src/crypto/internal/fips140/aes/aes_generic.go",
    "forme": "bloc", "debut": "rijndael-alg-fst.c", "fin": "EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.",
    "texte_sha256": "ee16f079f3bb6829f925c958917e455acef4b90d2939b5a32ae495563175c4df"}]
HABITUEL = [re.compile(r"^Copyright (\(c\) )?\d{4}(-\d{4})? The Go Authors\. All rights reserved\.$"),
            re.compile(r"^Use of this source code is governed by a BSD-style$"), re.compile(r"^license that can be found (in|src) the LICENSE file\.$")]
MOT = re.compile(r"copyright|\(c\) *\d|©|permission is|permission to|licen[cs]e|all rights reserved|public domain|derived from|"
                 r"based on|ported from|translated from|adapted from|taken from|came with|original c code|freely granted", re.I)
N = KO = 0
def attendu(lib, v, att):
    global N, KO
    N += 1; ok = v == att; KO += not ok
    print(f"{'OK  ' if ok else 'KO  '} {lib} : {v}" + ("" if ok else f" (attendu {att})"))
R = {}
for v in (VT, VC):
    g = f"{W}/{v}/a/go"; b = open(f"{W}/{v}/ba/sample-app", "rb").read(); lies, notes = [], {}
    for d, _, fs in os.walk(g + "/src"):
        for f in fs:
            c = os.path.relpath(f"{d}/{f}", g + "/src")
            if "testdata/" in c or f.endswith("_test.go") or not f.endswith((".go", ".s", ".h", ".c")) or c.encode() not in b: continue
            lies.append(c)
            l = []
            for x in open(f"{d}/{f}", encoding="utf-8", errors="replace").read().splitlines():
                s = re.sub(r"^\s*(//+|/\*+|\*+/?|#)?\s*", "", x).strip()
                if MOT.search(s) and not any(r.match(s) for r in HABITUEL): l.append(s)
            if l: notes[c] = l
    for e in table:
        t = open(f"{g}/{e['chemin'][3:]}", encoding="utf-8").read()
        try: t = t if e["forme"] == "fichier" else P.entete(t) if e["forme"] == "en-tête" else P.bloc(t, e["debut"], e["fin"])
        except P.Refus as x: t = f"refus : {x}"
        attendu(f"{v}, texte de {e['chemin']} = copyright validé", hashlib.sha256(t.encode()).hexdigest()[:16], e["texte_sha256"][:16])
    R[v] = (set(lies), notes)
    print(f"Go {v} : {len(lies)} fichiers liés, {len(notes)} avec au moins une ligne au motif élargi")
if VT == "1.26.11" or VC == "1.26.11": attendu("1.26.11 : fichiers liés (mesure de la 07d)", len(R["1.26.11"][0]), 701)
a, b = R[VT], R[VC]
print("fichiers liés en plus :", sorted(b[0] - a[0]) or "aucun"); print("fichiers liés en moins :", sorted(a[0] - b[0]) or "aucun")
diff = [c for c in sorted(set(a[1]) | set(b[1])) if a[1].get(c) != b[1].get(c)]
for c in diff: print(f"  ligne au motif changée dans {c} : {a[1].get(c)} -> {b[1].get(c)}")
print(f"NOTICES|{'à relire' if diff else 'inchangées'}|{len(diff)} fichier(s)")
print(f"## notices : {N} contrôles, {KO} écart(s)")
sys.exit(KO != 0)
EOP
[ $? = 0 ] || KO=$((KO + 1))
echo "## bilan : $N contrôles hors notices, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
chmod -R u+w "$W"; rm -r -f --one-file-system -- "${W:?}"
sed -i "s#$HOME#~#g" "$J"
cat "$J"
grep -q ', 0 écart(s), 20' "$J"
