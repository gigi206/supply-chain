#!/usr/bin/env bash
# Brique 16, J2, part B, variante réduite (prédictions : resultats/j2-predictions.md, 19d3a49c et additif 21d1b98f).
# Accord du propriétaire : « Réduite (Recommandé) », réponse reçue à 2026-12-04T22:51:56Z, cinq hôtes nommés :
#   ftp-master.debian.org, salsa.debian.org, repo.almalinux.org, www.centos.org, snapshot.ubuntu.com.
# Ne couvre ni gh, ni VM, ni pod, ni Zot, ni signature, ni installation, ni couche d'image.
# Gestes : B1 clés Debian (ftp-master, second canal salsa pour la clé « release 12 »), B2 gpgv sur l'InRelease de bookworm
#   gardé par J1, B3 clé d'AlmaLinux 9 et gpgv sur le repomd gardé, B4 clé de CentOS et gpgv sur le repomd gardé,
#   B5 InRelease de noble-updates à deux horodatages, vérifié avec la copie du trousseau d'Ubuntu de la part A.
# curl : HTTPS seul, sans -L, une redirection suivie au plus, vers le même hôte seulement (règle de la 14, comme J1).
# Journal public : VALIDSIG, NO_PUBKEY, ERRSIG, BADSIG et identifiants ; empreintes par le champ fpr ; ni GOODSIG ni uid.
set -uo pipefail
export LC_ALL=C
umask 077
here=$(cd "$(dirname "$0")" && pwd)
C=$HOME/.cache/supply-chain-poc/16
I=$C/j1/index
W=$C/j2/reseau
L=$here/resultats/j2-reseau.log
mkdir -p "$W/gnupg" && chmod 700 "$C/j2" "$W" "$W/gnupg"
ACCORDES="ftp-master.debian.org salsa.debian.org repo.almalinux.org www.centos.org snapshot.ubuntu.com"
FPR_ARCH12=B8B80B5B623EAB6AD8775C45B7C5D7D6350947F8   # banc OBS, depots.log ligne 9 (deux canaux)
FPR_ARCH13=04B54C3CDCA79751B16BC6B5225629DF75B188BD   # banc OBS, depots.log ligne 3 (deux canaux)
masque() { sed -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e "s#$HOME#~#g"; }
: > "$W/hotes.txt"; : > "$W/curl-err.txt"

lire() { # $1 = URL HTTPS, $2 = fichier ; une redirection suivie au plus, vers le même hôte seulement
  local u=$1 o=$2 h c l lh
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$W/hotes.txt"
  read -r c l < <(curl -sS --proto '=https' --max-time 30 -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" || echo "000 -")
  case "$c" in
    3??)
      lh=${l#https://}; lh=${lh%%/*}
      if [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
        echo "  $u : $c vers le même hôte, suivie une fois : ${l#https://$h}"
        read -r c l < <(curl -sS --proto '=https' --max-time 30 -o "$o" -w '%{http_code} %{redirect_url}\n' "$l" 2>>"$W/curl-err.txt" || echo "000 -")
        lh=${l#https://}; lh=${lh%%/*}
        case "$c" in 3??) echo "  code après la redirection : $c, vers l'hôte ${lh:-?}, non suivie" ;; *) echo "  code après la redirection : $c" ;; esac
      else
        echo "  $u : $c vers l'hôte ${lh:-?}, non suivie"
      fi ;;
    *) echo "  $u : $c" ;;
  esac
  [ "$c" = 200 ] && echo "  taille : $(wc -c < "$o") octets ; sha256 $(sha256sum < "$o" | cut -c1-64)"
  [ "$c" = 200 ]
}
blocs() { sed -n '/-----BEGIN PGP PUBLIC KEY BLOCK-----/,/-----END PGP PUBLIC KEY BLOCK-----/p' | sed 's/^.*<pubkey>//; s/^  //'; }
empreintes() { # $1 = fichier de clé : empreintes des clés principales (pub) et des sous-clés (sub), champ fpr seulement
  gpg --homedir "$W/gnupg" --batch --show-keys --with-colons "$1" 2>/dev/null \
    | awk -F: '$1 == "pub" || $1 == "sub" {t=$1; next} $1 == "fpr" && t {print "  " t, $10; t=""}'
}
principale() { gpg --homedir "$W/gnupg" --batch --show-keys --with-colons "$1" 2>/dev/null | awk -F: '$1 == "pub" {p=1; next} $1 == "fpr" && p {print $10; exit}'; }
trousseau() { # $1 = .asc, $2 = .gpg
  gpg --homedir "$W/gnupg" --batch --quiet --yes --dearmor -o "$2" "$1" 2>/dev/null
}
verifier() { # fichiers à vérifier (InRelease, ou signature puis données), --, trousseaux
  local a=() k=() f rc=0
  while [ "$1" != -- ]; do a+=("$1"); shift; done; shift
  for f in "$@"; do k+=(--keyring "$f"); done
  gpgv --homedir "$W/gnupg" --status-fd 1 "${k[@]}" "${a[@]}" 2>/dev/null > "$W/statut" || rc=$?
  awk '$2 == "VALIDSIG" {print "  VALIDSIG", $3, $4, "clé principale", $NF}
       $2 == "NO_PUBKEY" || $2 == "ERRSIG" {print "  " $2, $3}
       $2 == "BADSIG" {print "  BADSIG", $3}' "$W/statut"
  echo "  code de gpgv : $rc"
}
egal() { [ "$2" = "$3" ] && echo "  OK   $1 : $2" || echo "  KO   $1 : $2, attendu $3"; }

{
  echo "# j2-reseau.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "## B1 : clés Debian"
  lire https://ftp-master.debian.org/keys/archive-key-12.asc "$W/archive-key-12.asc" && { empreintes "$W/archive-key-12.asc"; egal "archive 12, face au banc OBS" "$(principale "$W/archive-key-12.asc")" "$FPR_ARCH12"; }
  lire https://ftp-master.debian.org/keys/archive-key-13.asc "$W/archive-key-13.asc" && { empreintes "$W/archive-key-13.asc"; egal "archive 13, face au banc OBS" "$(principale "$W/archive-key-13.asc")" "$FPR_ARCH13"; }
  lire https://ftp-master.debian.org/keys/release-12.asc "$W/release-12.asc" && empreintes "$W/release-12.asc"
  if lire https://salsa.debian.org/release-team/debian-archive-keyring/-/raw/master/active-keys/add-bookworm-stable "$W/salsa-brut"; then
    blocs < "$W/salsa-brut" > "$W/salsa-bookworm-stable.asc"
    empreintes "$W/salsa-bookworm-stable.asc"
    [ -s "$W/release-12.asc" ] && egal "release 12, ftp-master face à salsa" "$(principale "$W/release-12.asc")" "$(principale "$W/salsa-bookworm-stable.asc")"
  fi
  echo "## B2 : debian12-InRelease (gardé par J1, sha256 $(sha256sum < "$I/debian12-InRelease" | cut -c1-16)…)"
  for f in archive-key-12 archive-key-13 release-12; do [ -s "$W/$f.asc" ] && trousseau "$W/$f.asc" "$W/$f.gpg"; done
  verifier "$I/debian12-InRelease" -- $(for f in archive-key-12 archive-key-13 release-12; do [ -s "$W/$f.gpg" ] && echo "$W/$f.gpg"; done)
  echo "## B3 : AlmaLinux 9 (une seule source, même hôte que le repomd)"
  lire https://repo.almalinux.org/almalinux/RPM-GPG-KEY-AlmaLinux-9 "$W/alma9.asc" && { empreintes "$W/alma9.asc"; trousseau "$W/alma9.asc" "$W/alma9.gpg"; }
  [ -s "$W/alma9.gpg" ] && verifier "$I/alma9-repomd.xml.asc" "$I/alma9-repomd.xml" -- "$W/alma9.gpg"
  echo "## B4 : CentOS Stream 10 (une seule source)"
  lire https://www.centos.org/keys/RPM-GPG-KEY-CentOS-Official-SHA256 "$W/centos.asc" && { empreintes "$W/centos.asc"; trousseau "$W/centos.asc" "$W/centos.gpg"; }
  [ -s "$W/centos.gpg" ] && verifier "$I/centos10-repomd.xml.asc" "$I/centos10-repomd.xml" -- "$W/centos.gpg"
  echo "## B5 : noble-updates à deux horodatages (trousseau : copie de la part A, sha256 $(sha256sum < "$C/j2/locale/ubuntu.gpg" | cut -c1-16)…)"
  for t in 20240601T000000Z 20261105T000000Z; do
    echo "### $t"
    if lire "https://snapshot.ubuntu.com/ubuntu/$t/dists/noble-updates/InRelease" "$W/noble-updates-$t"; then
      grep -E '^(Origin|Suite|Codename|Date|Valid-Until):' "$W/noble-updates-$t" | sed 's/^/  /'
      d=$(date -u -d "$(grep -m1 '^Date:' "$W/noble-updates-$t" | cut -d' ' -f2-)" +%s)
      r=$(date -u -d "${t:0:4}-${t:4:2}-${t:6:2}T${t:9:2}:${t:11:2}:${t:13:2}Z" +%s)
      [ "$d" -le "$r" ] && echo "  OK   Date antérieure ou égale à l'horodatage demandé (écart $(( (r - d) / 3600 )) h)" || echo "  KO   Date postérieure à l'horodatage demandé"
      verifier "$W/noble-updates-$t" -- "$C/j2/locale/ubuntu.gpg"
    fi
  done
  a=$(grep -m1 '^Date:' "$W/noble-updates-20240601T000000Z" 2>/dev/null); b=$(grep -m1 '^Date:' "$W/noble-updates-20261105T000000Z" 2>/dev/null)
  [ -n "$a" ] && [ -n "$b" ] && { [ "$a" != "$b" ] && echo "les deux Date diffèrent" || echo "les deux Date sont égales"; }
  echo "## hôtes joints par curl, face à la liste accordée"
  for h in $(sort -u "$W/hotes.txt"); do case " $ACCORDES " in *" $h "*) echo "  OK   $h" ;; *) echo "  ÉCART $h" ;; esac; done
  echo "## erreurs de curl : $(wc -l < "$W/curl-err.txt") ligne(s)"
  sed -E 's#https?://([A-Za-z0-9.-]+)[^ ]*#\1#g' "$W/curl-err.txt" | sed 's/^/  /'
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | masque > "$L"
cat "$L"
