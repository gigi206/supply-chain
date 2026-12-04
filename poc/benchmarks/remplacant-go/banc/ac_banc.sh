#!/usr/bin/env bash
# Autorité et certificat TLS du mandataire de banc (127.0.0.1), aux extensions exigées par la vérification stricte de
# Python 3.13 (identifiants de clé, usages). Usage : bash ac_banc.sh <dossier neuf>
set -eu
D=$1; mkdir -p "$D"; cd "$D"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=ac-banc-mandataire -keyout ac.key -out ac.pem \
  -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj /CN=127.0.0.1 -keyout srv.key -out srv.csr 2>/dev/null
printf 'subjectAltName=IP:127.0.0.1\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n' > ext
openssl x509 -req -in srv.csr -CA ac.pem -CAkey ac.key -CAcreateserial -days 2 -extfile ext -out srv.pem 2>/dev/null
