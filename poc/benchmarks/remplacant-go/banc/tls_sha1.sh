#!/usr/bin/env bash
# Témoin des réglages TLS de closure (cadrage-modernisation.md, MO-2) : un mandataire qui ne signe sa négociation TLS 1.2 qu'en SHA-1
# (ECDSA+SHA1), puis le même en SHA-256 (témoin positif). Porteur pip à deux sdists : c'est closure lui-même qui télécharge, pas pip.
# Serveur : mandataire_banc.py tel quel, lancé par runpy avec TLS 1.2 au plus et niveau de sécurité 0 ; algorithmes par OPENSSL_CONF.
# Usage : bash tls_sha1.sh <exécutable closure> <dossier de travail neuf>
set -u
X=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/h"; cp "$X" "$W/h/hermeto"; H=$W/h
. "$BANC/mandataire_commun.sh" > /dev/null 2>&1
if ! (cd "$CAP" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then echo "ARRÊT : captures changées"; exit 1; fi
cat > "$W/serveur.py" <<'FIN'
import runpy, ssl, sys
charge = ssl.SSLContext.load_cert_chain
def faible(self, *a, **k):
    self.maximum_version = ssl.TLSVersion.TLSv1_2
    self.set_ciphers("ECDHE-ECDSA-AES128-GCM-SHA256:@SECLEVEL=0")
    return charge(self, *a, **k)
ssl.SSLContext.load_cert_chain = faible
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")
FIN
echo "binaire $(sha256sum < "$X" | cut -c1-16)"
for a in SHA1 SHA256; do
  d=$W/$a; mkdir -p "$d/maison"; source_de pip-porteur "$d/source"
  printf 'openssl_conf = c\n[c]\nssl_conf = s\n[s]\nsystem_default = d\n[d]\nSignatureAlgorithms = ECDSA+%s\n' "$a" > "$d/openssl.cnf"
  { printf 'cd %q\n' "$d"; printf '%q ' env -i "HOME=$d/maison" PATH=/usr/bin:/bin "SSL_CERT_FILE=$W/tls/ac.pem" SOURCE_DATE_EPOCH=1764547200 \
      "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/" "$W/bin/hermeto" fetch-deps '{"type": "pip", "path": "install"}' --source "$d/source" --output "$d/output"
    printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  unshare -rn bash -c "ip link set lo up; OPENSSL_CONF=$d/openssl.cnf python3 -I $W/serveur.py $BANC/mandataire_banc.py $PORT $CAP $d/journal $W/tls/srv.pem $W/tls/srv.key copie > $d/serveur.log 2>&1 &
    sleep 1; echo | openssl s_client -connect 127.0.0.1:$PORT -tls1_2 -cipher 'ALL:@SECLEVEL=0' -sigalgs ECDSA+SHA1:ECDSA+SHA256 2>/dev/null | grep -iE 'peer (signing digest|signature type)' > $d/sonde
    bash $d/cmd.sh; r=\$?; kill %1; exit \$r"; r=$?
  echo "$a : code $r ; négociation vue par openssl : $(tr '\n' ' ' < "$d/sonde") ; demandes servies : $(grep -c '^200' "$d/journal" 2>/dev/null) ; sdists : $(find "$d/output/deps" -name '*.tar.gz' 2>/dev/null | wc -l) ; $(grep -m1 -oE '(ERROR|remote error|tls:).*' "$d/log" | cut -c1-240)"
done
