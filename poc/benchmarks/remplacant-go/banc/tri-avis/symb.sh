T=$1; W=${2:?dossier de travail}; find "$T/nix" "$T/bin" "$T/usr" -type f \( -perm -u+x -o -name '*.so*' \) -not -path '*-openssl-3.5.9/*' > $W/elf.txt
while read -r f; do [ "$(head -c4 "$f" | tail -c3)" = ELF ] && echo "$f"; done < $W/elf.txt > $W/elf2.txt
echo "ELF examinés : $(wc -l < $W/elf2.txt)"
for s in OSSL_QUIC_client_method OSSL_QUIC_client_thread_method OSSL_QUIC_server_method DTLS_method DTLS_client_method DTLS_server_method DTLSv1_2_method SSL_CTX_dane_enable SSL_dane_enable CMS_encrypt CMS_encrypt_ex CMS_verify PKCS7_verify PEM_X509_INFO_read_bio_ex PEM_X509_INFO_read_bio SSL_set_verify; do
  printf '  %-32s %s\n' $s "$(xargs -d '\n' grep -lE --binary-files=text "(^|[^A-Za-z0-9_])$s([^A-Za-z0-9_]|$)" < $W/elf2.txt 2>/dev/null | sed -E 's#.*/nix/store/[a-z0-9]{32}-##; s#^/home.*/racine##' | tr '\n' ' ')"; done
