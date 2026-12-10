#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon N1 : relevé de Node.js amont (lignes, sommes signées, clés des publieurs, santé). Plan et
# prédictions P1 à P10 : resultats/u24-node-n1-predictions.md (c414755c, retouché en e7cc152e). Accord nommé : « Lancer N1
# (Reco.) », question 2026-12-10T23:22:24Z, réponse 23:22:34Z (journal de la session).
#   reseau   ACCORD exigé ; une seule fois ; quatre hôtes (nodejs.org, raw.githubusercontent.com, api.github.com anonyme,
#            api.securityscorecards.dev), 27 requêtes de premier rang au plus, une redirection par requête vers le même
#            hôte ; curl -q, sans -L ; arrêt sur 5xx et 000, aucune reprise ; aucune archive ni binaire (R4 est un HEAD) ;
#            clés publiques importées dans un trousseau à part (sortie de l'import jetée : elle affiche des uid)
#   lecture  hors réseau, rejouable : candidates, signatures (gpgv), seconde source, santé, verdicts P1 à P10
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-node et du journal. Ni kubectl, ni VM, ni Zot, ni gh.
# Le journal ne porte que des comptes, des classes de domaines, des identifiants de clé et des empreintes : jamais de nom,
# d'adresse ni d'uid (les fichiers de tiers restent dans le cache, umask 077).
# Usage (racine du dépôt) : ACCORD="Lancer N1 (Reco.)" bash poc/bricks/16-matrice-complete/u24-node-n1.sh reseau
#                           bash poc/bricks/16-matrice-complete/u24-node-n1.sh lecture
set -uo pipefail
export LC_ALL=C
umask 077
E=${1:?étape : reseau ou lecture}
R=poc/bricks/16-matrice-complete
W=${W:-$HOME/.cache/supply-chain-poc/16/u24-node}
J=${J:-$R/resultats/u24-node-n1-$E.log}
UA='User-Agent: releve-sante-poc'
HOTES_ACCORD="api.github.com api.securityscorecards.dev nodejs.org raw.githubusercontent.com"
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
case $E in
  reseau) [ "${ACCORD:-}" = "Lancer N1 (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
          test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
          AUJ=$(date -u +%F); CSUF="" ;;
  lecture) test -s "$W/codes.tsv" && test -s "$W/date.txt" || { echo "relevé absent : $W/codes.tsv ou $W/date.txt"; exit 1; }
           AUJ=$(cat "$W/date.txt"); CSUF=-lecture ;;   # date gelée par reseau : seule reseau l'écrit
  *) echo "étape inconnue : $E"; exit 1 ;;
esac
N=0; KO=0; ARRET=0; REQ=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verdict() { echo "VERDICT $1 : $2"; }
h16() { sha256sum < "$1" | cut -c1-16; }
json_ok() { jq -e . "$1" > /dev/null 2>&1; }
lire() { # $1 = nom de la requête, $2 = URL HTTPS, $3 = fichier, $4 = HEAD (1) ou GET (0) ; code noté dans codes.tsv
  local nom=$1 u=$2 o=$3 tete=$4 h c l lh
  if [ "$ARRET" = 1 ]; then echo "  $nom $u : non tentée (arrêt)"; printf '%s\t%s\tnon tentée\n' "$nom" "$u" >> "$W/codes.tsv"; return 1; fi
  REQ=$((REQ + 1))
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$W/hotes.txt"
  c=000
  for essai in 1 2; do
    if [ "$tete" = 1 ]; then
      read -r c l < <(curl -q -sS --proto '=https' --max-time 60 -I -H "$UA" -D "$o.entetes" -o /dev/null -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" || echo "000 -")
    else
      read -r c l < <(curl -q -sS --proto '=https' --max-time 60 -H "$UA" -H 'Accept: application/vnd.github+json' -D "$o.entetes" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" || echo "000 -")
    fi
    case "$c" in
      3??)
        [ "$essai" = 1 ] || { echo "  $nom : seconde redirection, non suivie"; echo "${l:-?}" >> "$W/non-suivies.txt"; break; }
        lh=${l#https://}; lh=${lh%%/*}
        if [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
          echo "  $nom $u : $c vers le même hôte, suivie une fois : ${l#https://$h}"; echo "$lh" >> "$W/hotes.txt"; u=$l
        else
          echo "  $nom $u : $c vers l'hôte ${lh:-?}, non suivie"; echo "${lh:-?}" >> "$W/non-suivies.txt"; break
        fi ;;
      *) break ;;
    esac
  done
  echo "  $nom $u : $c"
  printf '%s\t%s\t%s\n' "$nom" "$u" "$c" >> "$W/codes.tsv"
  if [ -s "$o.entetes" ]; then
    awk 'tolower($1) == "x-ratelimit-remaining:" {gsub("\r", ""); print "    x-ratelimit-remaining : " $2}' "$o.entetes"
  fi
  if [ "$c" != 200 ] && [ -e "$o" ]; then mv -f "$o" "$o.corps-$c"; echo "    corps gardé dans le cache : $(stat -c %s "$o.corps-$c") octets"; fi
  case $c in 5??|000) ARRET=1; echo "ARRÊT : $nom a rendu $c ; aucune reprise sans nouvel accord" ;; esac
  [ "$c" = 200 ]
}
candidates() { # écrit $W/candidates$CSUF.tsv et $W/lts-recente$CSUF.txt à partir d'index.json et de schedule.json, à la date $AUJ
  python3 -I - "$W/index.json" "$W/schedule.json" "$AUJ" "$W" "$CSUF" <<'PY'
import datetime, json, os, re, sys
idx_p, sch_p, auj, w, suf = sys.argv[1], sys.argv[2], datetime.date.fromisoformat(sys.argv[3]), sys.argv[4], sys.argv[5]
def charge(p):
    try:
        return json.load(open(p, encoding="utf-8"))
    except Exception:
        return None
idx, sch = charge(idx_p), charge(sch_p)
if not isinstance(idx, list):
    print("  index.json absent ou illisible : candidates non établies")
    open(os.path.join(w, "candidates" + suf + ".tsv"), "w").close(); sys.exit(0)
if not isinstance(sch, dict):
    print("  schedule.json absent ou illisible : fins de vie non établies (repli sur le champ lts de R1)")
    sch = None
def vt(v):
    m = re.fullmatch(r"v(\d+)\.(\d+)\.(\d+)", v)
    return tuple(int(x) for x in m.groups()) if m else None
par = {}
for e in idx:
    v = e.get("version", ""); t = vt(v)
    if not t: continue
    par.setdefault(t[0], []).append(e)
def d(s):
    try: return datetime.date.fromisoformat(s)
    except Exception: return None
lignes, cand = [], []
for maj in sorted(par, reverse=True):
    l = par[maj]
    der = max(l, key=lambda e: (e.get("date", ""), vt(e["version"])))
    dd = d(der.get("date", "")); jours = (auj - dd).days if dd else None
    sec = sum(1 for e in l if e.get("security") is True and d(e.get("date", "")) and (auj - d(e["date"])).days <= 365)
    s = sch.get("v%d" % maj) if sch else None
    debut_lts = d(s.get("lts", "")) if s else None
    fin = d(s.get("end", "")) if s else None
    if sch is not None:
        if s is None: continue
        if fin is None or fin < auj: continue
        lts_ok = debut_lts is not None and debut_lts <= auj
    else:
        lts_ok = bool(der.get("lts"))
    lignes.append((maj, der["version"], der.get("date", ""), jours, str(der.get("lts")), sec,
                   s.get("start", "") if s else "non établi", s.get("lts", "") if s else "non établi",
                   s.get("maintenance", "") if s else "non établi", s.get("end", "") if s else "non établie"))
    if lts_ok and jours is not None and jours <= 183:
        cand.append((maj, der["version"], der.get("date", ""), jours, s.get("end", "") if s else "non établie"))
print("  lignes à fin de vie non passée (ou toutes, sans schedule.json) : ligne, dernière version, date, jours, lts, releases security sur 12 mois, début, début LTS, maintenance, fin")
for x in lignes:
    print("    " + " | ".join(str(y) for y in x))
if sch is not None:
    cand.sort(key=lambda x: x[4], reverse=True)
else:
    cand.sort(key=lambda x: x[0], reverse=True)
print("  candidates : %d" % len(cand))
with open(os.path.join(w, "candidates" + suf + ".tsv"), "w") as f:
    for x in cand[:3]:
        f.write("\t".join(str(y) for y in x) + "\n")
        print("    v%s : %s du %s (%s jours), fin %s" % x)
recente = max([x[0] for x in lignes if sch is not None and x[7] not in ("", "non établi") and x[7] <= str(auj)] or [0])
open(os.path.join(w, "lts-recente" + suf + ".txt"), "w").write(str(recente) + "\n")
PY
}
signataires_vides() { # $1 = fichier signé : identifiants des signataires, trousseau vide
  gpgv --homedir "$W/gnupg-vide" --keyring "$W/gnupg-vide/vide.gpg" --status-fd 1 "$1" 2>/dev/null \
    | awk '$2 == "ERRSIG" || $2 == "NO_PUBKEY" {if (!($3 in f)) f[$3] = "-"} $2 == "ERRSIG" && $9 ~ /^[0-9A-F]{40}$/ {f[$3] = $9} END {for (k in f) print k, f[k]}' | sort
}
etape_reseau() {
  local v tete="" kid fpr url ok p n r depuis
  mkdir -p "$W/gnupg-vide" "$W/gnupg" "$W/cles" "$W/commits"; : > "$W/gnupg-vide/vide.gpg"
  : > "$W/hotes.txt"; : > "$W/curl-err.txt"; : > "$W/non-suivies.txt"; : > "$W/codes.tsv"
  echo "$AUJ" > "$W/date.txt"; echo "date du relevé (gelée pour lecture) : $AUJ"
  echo "## R1, R2 : lignes de Node"
  lire R1 https://nodejs.org/dist/index.json "$W/index.json" 0 && { json_ok "$W/index.json" && echo "  index.json : JSON valide, sha256 $(h16 "$W/index.json")…, $(stat -c %s "$W/index.json") octets" || attendu "index.json : JSON valide" non oui; }
  lire R2 https://raw.githubusercontent.com/nodejs/Release/main/schedule.json "$W/schedule.json" 0 && { json_ok "$W/schedule.json" && echo "  schedule.json : JSON valide, sha256 $(h16 "$W/schedule.json")…" || attendu "schedule.json : JSON valide" non oui; }
  candidates
  : > "$W/signataires.tsv"
  while IFS=$'\t' read -r _ v _ _ _; do
    [[ $v =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { attendu "version de forme vN.N.N" "$v" "vN.N.N"; continue; }
    [ -n "$tete" ] || tete=$v
    mkdir -p "$W/$v"
    echo "## R3 : sommes signées de $v"
    if lire "R3-$v" "https://nodejs.org/dist/$v/SHASUMS256.txt.asc" "$W/$v/SHASUMS256.txt.asc" 0; then
      echo "  ligne node-$v-linux-x64.tar.xz dans le fichier : $(grep -cE "^[0-9a-f]{64}  node-$v-linux-x64\.tar\.xz$" "$W/$v/SHASUMS256.txt.asc")"
      signataires_vides "$W/$v/SHASUMS256.txt.asc" | while read -r kid fpr; do printf '%s\t%s\t%s\n' "$v" "$kid" "$fpr" >> "$W/signataires.tsv"; echo "  signataire (trousseau vide) : $kid, empreinte $fpr"; done
    fi
  done < "$W/candidates.tsv"
  echo "$tete" > "$W/tete.txt"
  if [ -n "$tete" ]; then
    echo "## R4, R5 : ligne de tête $tete"
    lire R4 "https://nodejs.org/dist/$tete/node-$tete-linux-x64.tar.xz" "$W/$tete/archive" 1 \
      && echo "  Content-Length : $(awk 'tolower($1) == "content-length:" {gsub("\r", ""); print $2}' "$W/$tete/archive.entetes" | tail -1)"
    lire R5 "https://nodejs.org/dist/$tete/" "$W/$tete/dossier.html" 0
  else echo "## R3 à R5, R7, R8, R11 : non tentées (aucune candidate)"; fi
  echo "## R6 : liste de nodejs/release-keys/keys (hypothèse de disposition)"
  if [ -s "$W/signataires.tsv" ] && lire R6 https://api.github.com/repos/nodejs/release-keys/contents/keys "$W/keys.json" 0 && json_ok "$W/keys.json"; then
    echo "  fichiers listés : $(jq -r 'if type == "array" then length else 0 end' "$W/keys.json")"
    while read -r kid; do
      n=$(jq -r --arg k "$kid" '.[] | select(.type == "file") | select((.name | ascii_upcase | sub("\\.[A-Z]+$"; "")) | endswith($k)) | .name' "$W/keys.json" | wc -l)
      echo "  $kid : $n fichier(s) correspondant(s)"
      [ "$n" = 1 ] || { echo "  $kid : clé non établie (aucune correspondance ou plusieurs) ; R7 non tentée"; continue; }
      url=$(jq -r --arg k "$kid" '.[] | select(.type == "file") | select((.name | ascii_upcase | sub("\\.[A-Z]+$"; "")) | endswith($k)) | .download_url' "$W/keys.json")
      case $url in
        https://raw.githubusercontent.com/nodejs/release-keys/*) ok=1 ;;
        *) ok=0 ;;
      esac
      case $url in *..*|*\?*|*' '*) ok=0 ;; esac
      [ "$ok" = 1 ] || { echo "  $kid : download_url refusée (hôte ou préfixe de chemin)"; continue; }
      echo "## R7 : clé $kid"
      if lire "R7-$kid" "$url" "$W/cles/$kid.asc" 0; then
        r=0; gpg --homedir "$W/gnupg" --batch --quiet --no-default-keyring --keyring "$W/gnupg/node.gpg" --import "$W/cles/$kid.asc" > /dev/null 2>&1 || r=$?
        echo "  import : code $r (sortie jetée : elle affiche des uid)"
        echo "  importée : empreintes primaires du trousseau : $(gpg --homedir "$W/gnupg" --batch --no-default-keyring --keyring "$W/gnupg/node.gpg" --with-colons --list-keys 2>/dev/null | awk -F: '$1 == "pub" {p = 1; next} $1 == "fpr" && p {print $10; p = 0}' | paste -sd' ')"
      fi
    done < <(cut -f2 "$W/signataires.tsv" | sort -u | head -3)
  else echo "  non tentée ou en écart (aucun signataire lu, ou réponse non conforme)"; fi
  echo "## R8 : README au tag (seconde source)"
  if [ -s "$W/candidates.tsv" ]; then
    while read -r v; do
      [[ $v =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue
      lire "R8-$v" "https://raw.githubusercontent.com/nodejs/node/$v/README.md" "$W/$v/README.md" 0 || true
    done < <(cut -f2 "$W/candidates.tsv")
  fi
  depuis=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
  echo "## R9 : commits de nodejs/node depuis $depuis (10 pages au plus)"
  : > "$W/commits/etat.txt"
  for p in 1 2 3 4 5 6 7 8 9 10; do
    if ! lire "R9-p$p" "https://api.github.com/repos/nodejs/node/commits?since=$depuis&per_page=100&page=$p" "$W/commits/p$p.json" 0 || ! json_ok "$W/commits/p$p.json"; then
      echo "non établi (page $p)" > "$W/commits/etat.txt"; break
    fi
    n=$(jq 'length' "$W/commits/p$p.json"); echo "  page $p : $n"
    [ "$n" = 100 ] || { echo "complet" > "$W/commits/etat.txt"; break; }
    [ "$p" = 10 ] && echo "plafond" > "$W/commits/etat.txt"
  done
  echo "## R10 : SECURITY.md"
  lire R10 https://api.github.com/repos/nodejs/node/contents/SECURITY.md "$W/security.json" 0 || true
  if [ -n "$tete" ]; then
    echo "## R11 : CONTRIBUTING.md au tag $tete"
    lire R11 "https://raw.githubusercontent.com/nodejs/node/$tete/CONTRIBUTING.md" "$W/$tete/CONTRIBUTING.md" 0 || true
  fi
  echo "## R12 : OpenSSF Scorecard"
  lire R12 https://api.securityscorecards.dev/projects/github.com/nodejs/node "$W/scorecard.json" 0 || true
  echo "## requêtes : $REQ de premier rang (27 au plus), $(wc -l < "$W/hotes.txt") lignes d'hôtes avec les redirections"
  attendu "requêtes de premier rang dans le plafond de l'accord (27)" "$([ "$REQ" -le 27 ] && echo oui || echo non)" oui
  echo "hôtes joints : $(sort -u "$W/hotes.txt" | paste -sd' ')"
  echo "redirections non suivies : $(wc -l < "$W/non-suivies.txt")"
  echo "erreurs de curl : $(wc -l < "$W/curl-err.txt") ligne(s)"
  echo "requêtes hors 200 ou non tentées : $(awk -F'\t' '$3 != "200"' "$W/codes.tsv" | wc -l) (ces écarts ne comptent pas dans le code de sortie : ils se lisent en P1, à l'étape lecture)"
}
etape_lecture() {
  local tete v kid maj f rm_v nsig st prim ligne rd x ret cl prov sec dco cla sc sr n200 hj nc rec p4 et nb pubs tot
  tete=$(cat "$W/tete.txt" 2>/dev/null)
  echo "## codes des requêtes"
  awk -F'\t' '{print "  " $1 " : " $3}' "$W/codes.tsv"
  echo "## candidates (recalculées hors réseau, à la date gelée $AUJ)"
  candidates
  attendu "candidates de lecture égales à celles de reseau" "$(sha256sum < "$W/candidates-lecture.tsv" | cut -c1-16)" "$(sha256sum < "$W/candidates.tsv" | cut -c1-16)"
  echo "## signatures (gpgv, trousseau des clés de R7)"
  : > "$W/retenue.tsv"
  while IFS=$'\t' read -r maj v _ _ _; do
    [[ $v =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue
    f=$W/$v/SHASUMS256.txt.asc
    if [ ! -s "$f" ]; then echo "  $v : sommes non tirées : signature non établie"; continue; fi
    nsig=$(awk -F'\t' -v v="$v" '$1 == v' "$W/signataires.tsv" | cut -f2 | sort -u | wc -l)
    rm_v=$W/$v/SHASUMS256.verifie; : > "$rm_v"
    if [ -s "$W/gnupg/node.gpg" ]; then
      gpgv --homedir "$W/gnupg" --keyring "$W/gnupg/node.gpg" --output - --status-fd 3 "$f" 3> "$W/$v/statut.txt" > "$rm_v" 2>/dev/null
      st=$(awk '$2 ~ /^(VALIDSIG|NO_PUBKEY|ERRSIG|BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG)$/ {print $2, $3, ($2 == "VALIDSIG" ? $NF : "")}' "$W/$v/statut.txt")
    else st="aucune clé importée"; fi
    echo "  $v : signataires lus $nsig ; statuts : $(echo "$st" | paste -sd';')"
    prim=$(echo "$st" | awk '$1 == "VALIDSIG" {print $3}' | sort -u | paste -sd' ')
    if [ "$(echo "$st" | awk '$1 ~ /^(BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG)$/' | wc -l)" != 0 ]; then
      echo "    VALIDSIG accompagné de BADSIG, EXPKEYSIG, REVKEYSIG ou EXPSIG : à trancher, la ligne n'est pas retenue"; prim=""
    fi
    ligne=$(grep -cE "^[0-9a-f]{64}  node-$v-linux-x64\.tar\.xz$" "$rm_v")
    echo "    ligne linux-x64.tar.xz dans le texte vérifié par gpgv : $ligne (dans le fichier brut : $(grep -cE "^[0-9a-f]{64}  node-$v-linux-x64\.tar\.xz$" "$f")) ; sha256 annoncé (préfixe, texte vérifié) : $(grep -E "  node-$v-linux-x64\.tar\.xz$" "$rm_v" | cut -c1-16)…"
    rd=non; if [ -s "$W/$v/README.md" ]; then
      rd=0; for x in $prim; do rd=$((rd + $(grep -ci "$x" "$W/$v/README.md"))); done
      [ -n "$prim" ] || for kid in $(awk -F'\t' -v v="$v" '$1 == v {print $2}' "$W/signataires.tsv"); do rd=$((rd + $(grep -ci "$kid" "$W/$v/README.md"))); done
    fi
    echo "    seconde source (README au tag) : lignes citant l'empreinte primaire (ou l'identifiant) : $rd"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$maj" "$v" "$nsig" "${prim:--}" "$ligne" "$rd" >> "$W/retenue.tsv"
  done < "$W/candidates.tsv"
  echo "## ligne retenue par le critère (première candidate, par fin de vie, avec VALIDSIG et la ligne linux-x64.tar.xz)"
  ret=$(awk -F'\t' '$4 != "-" && $5 == 1 {print $2; exit}' "$W/retenue.tsv")
  echo "  retenue : ${ret:-aucune}"
  echo "## R4, R5 : archive et dossier de la ligne de tête ${tete:-(aucune)}"
  cl=""; [ -n "$tete" ] && [ -s "$W/$tete/archive.entetes" ] && cl=$(awk 'tolower($1) == "content-length:" {gsub("\r", ""); print $2}' "$W/$tete/archive.entetes" | tail -1)
  echo "  Content-Length : ${cl:-non établi}"
  prov=""; if [ -n "$tete" ] && [ -s "$W/$tete/dossier.html" ]; then
    grep -oE 'href="[^"]+"' "$W/$tete/dossier.html" | sed 's/^href="//; s/"$//' | grep -iE 'asc|sig|intoto|sigstore|provenance|sbom' | sed 's/^/    /'
    prov=$(grep -oE 'href="[^"]+"' "$W/$tete/dossier.html" | grep -ciE 'intoto|sigstore|provenance|sbom')
  fi
  echo "  fichiers de provenance ou SBOM : ${prov:-non établi}"
  echo "## R9 : commits"
  python3 -I - "$W/commits" <<'PY'
import glob, json, os, sys
d = sys.argv[1]
etat = open(os.path.join(d, "etat.txt")).read().strip() if os.path.exists(os.path.join(d, "etat.txt")) else "non établi"
c = []
for p in sorted(glob.glob(os.path.join(d, "p*.json"))):
    try: c += json.load(open(p, encoding="utf-8"))
    except Exception: pass
pub = {"gmail.com", "outlook.com", "hotmail.com", "yahoo.com", "icloud.com", "protonmail.com", "proton.me"}
cl = {"relais de GitHub": 0, "messagerie publique": 0, "autres": 0}; autres = {}; auteurs = set()
for x in c:
    a = ((x.get("commit") or {}).get("author") or {}).get("email") or ""
    auteurs.add(a.lower()); dom = a.rsplit("@", 1)[-1].lower() if "@" in a else ""
    if dom.endswith("users.noreply.github.com"): cl["relais de GitHub"] += 1
    elif dom in pub: cl["messagerie publique"] += 1
    else: cl["autres"] += 1; autres[dom] = autres.get(dom, 0) + 1
with open(os.path.join(d, "domaines-autres.tsv"), "w") as f:
    for k, v in sorted(autres.items(), key=lambda kv: -kv[1]): f.write("%d\t%s\n" % (v, k))
if etat in ("complet", "plafond"):
    print("  état : %s ; commits : %d%s ; auteurs distincts (par adresse) : %d" % (etat, len(c), " (au moins, plafond)" if etat == "plafond" else "", len(auteurs)))
    for k, v in cl.items(): print("  %s : %d" % (k, v))
    print("  domaines de la classe « autres » : %d ; liste dans le cache seulement" % len(autres))
else:
    print("  état : %s ; aucun compte écrit (relevé incomplet)" % etat)
open(os.path.join(d, "resume.txt"), "w").write("%s %d %d %d\n" % (etat.replace(" ", "_"), len(c), cl["relais de GitHub"] + cl["messagerie publique"], len(c)))
PY
  echo "## R10, R11 : SECURITY.md, CONTRIBUTING.md"
  sec=$(awk -F'\t' '$1 == "R10" {print $3}' "$W/codes.tsv"); echo "  SECURITY.md : ${sec:-non tentée}"
  dco=non; cla=non
  if [ -n "$tete" ] && [ -s "$W/$tete/CONTRIBUTING.md" ]; then
    dco=$(grep -c 'Certificate of Origin' "$W/$tete/CONTRIBUTING.md"); cla=$(grep -cw 'CLA' "$W/$tete/CONTRIBUTING.md")
  fi
  if [ "$dco" = non ]; then echo "  CONTRIBUTING.md : non lu"; else echo "  CONTRIBUTING.md : « Certificate of Origin » $dco ligne(s), « CLA » $cla ligne(s)"; fi
  echo "## R12 : Scorecard"
  sc=""; sr=""
  if json_ok "$W/scorecard.json"; then
    jq -r '"  score \(.score), date \(.date[0:10])"' "$W/scorecard.json"
    jq -r '.checks[] | select(.name | IN("Maintained","Signed-Releases","Code-Review","Vulnerabilities","Security-Policy")) | "  \(.name) : \(.score)"' "$W/scorecard.json"
    sc=$(jq -r '.score' "$W/scorecard.json"); sr=$(jq -r '.checks[] | select(.name == "Signed-Releases") | .score' "$W/scorecard.json")
  fi
  echo "## verdicts"
  n200=$(awk -F'\t' '$3 != "200"' "$W/codes.tsv" | wc -l)
  hj=$(sort -u "$W/hotes.txt" | paste -sd' ')
  if [ "$n200" = 0 ] && [ ! -s "$W/non-suivies.txt" ] && [ "$hj" = "$HOTES_ACCORD" ]; then verdict P1 tenue
  else verdict P1 "non tenue ($n200 requête(s) hors 200 ou non tentées ; non suivies : $(wc -l < "$W/non-suivies.txt") ; hôtes : $hj)"; fi
  nc=$(wc -l < "$W/candidates.tsv")
  if [ "$(awk -F'\t' '$1 == "R1" {print $3}' "$W/codes.tsv")" != 200 ] || ! json_ok "$W/index.json"; then verdict P2 "non établie (R1 en écart)"
  elif [ "$nc" -ge 2 ]; then verdict P2 "tenue ($nc)"; else verdict P2 "non tenue ($nc)"; fi
  rec=$(cat "$W/lts-recente.txt" 2>/dev/null)
  if [ -z "${ret:-}" ]; then verdict P3 "non établie (aucune ligne retenue)"
  elif [ "${rec:-0}" = 0 ]; then verdict P3 "non établie (débuts LTS non lus)"
  elif [ "${ret#v}" != "${ret#v"$rec".}" ]; then verdict P3 "tenue (v$rec)"; else verdict P3 "non tenue (retenue $ret, plus récente LTS v$rec)"; fi
  p4=$(awk -F'\t' '!($3 == 1 && $4 != "-" && $6 != "non" && $6 >= 1)' "$W/retenue.tsv" | wc -l)
  if [ ! -s "$W/retenue.tsv" ]; then verdict P4 "non établie"; elif [ "$p4" = 0 ]; then verdict P4 tenue; else verdict P4 "non tenue ($p4 ligne(s))"; fi
  if [ -z "$cl" ] || [ "$tete" != "${ret:-}" ]; then verdict P5 "non établie (taille de la ligne retenue non lue)"
  elif [ "$cl" -ge 20000000 ] && [ "$cl" -le 40000000 ]; then verdict P5 "tenue ($cl octets)"; else verdict P5 "non tenue ($cl octets)"; fi
  if [ -z "$prov" ]; then verdict P6 "non établie"; elif [ "$prov" = 0 ]; then verdict P6 tenue; else verdict P6 "non tenue ($prov fichier(s))"; fi
  if [ -z "$sc" ]; then verdict P7 "non établie"
  elif python3 -I -c 'import sys; s, r = float(sys.argv[1]), float(sys.argv[2]); sys.exit(0 if s >= 6 and r < 5 else 1)' "$sc" "${sr:--1}"; then verdict P7 "tenue ($sc ; Signed-Releases ${sr:-absent})"
  else verdict P7 "non tenue ($sc ; Signed-Releases ${sr:-absent})"; fi
  read -r et nb pubs tot < "$W/commits/resume.txt"
  if [ "$et" != complet ] && [ "$et" != plafond ]; then verdict P8 "non établie (${et//_/ })"
  elif [ "$nb" -ge 300 ] && [ $((pubs * 2)) -gt "$tot" ]; then verdict P8 "tenue ($nb commits, $pubs sur des domaines sans employeur)"
  else verdict P8 "non tenue ($nb commits, $pubs sur des domaines sans employeur)"; fi
  if [ "$sec" = 200 ] && [ "$dco" != non ] && [ "$dco" -ge 1 ] && [ "$cla" = 0 ]; then verdict P9 tenue
  elif [ "$dco" = non ] || [ -z "$sec" ]; then verdict P9 "non établie"; else verdict P9 "non tenue (SECURITY.md $sec, DCO $dco, CLA $cla)"; fi
  verdict P10 "hôtes : voir P1 ; écritures hors du cache : non contrôlées par le script"
}
debut=$(date -u +%FT%TZ)
mkdir -p "$HOME/.cache/supply-chain-poc/16"
B=$(mktemp -p "$HOME/.cache/supply-chain-poc/16" u24-node-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# u24-node-n1.sh $E, $debut, $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  [ -z "${ACCORD:-}" ] || echo "accord du propriétaire, recopié : « $ACCORD »"
  "etape_$E"
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$B" 2>&1
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e '/jeton|token/I c\[ligne masquée : motif jeton|token]' "$B" > "$J"
find "$B" -delete
c=0; [ "$(grep -c '^KO   \|^ARRÊT' "$J")" = 0 ] || c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
