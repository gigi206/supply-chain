#!/usr/bin/env bash
# Magasin TLS de gem (cadrage-bundler-binaire.md, « Relecture du conseiller après RG4 », TM-0 à TM-4) : sous env -i comme
# closure, ruby charge rubygems et appelle Gem::Request.configure_connection_for_https (code de gem) sur une connexion non
# ouverte, puis demande au magasin s'il valide P (racine publique ISRG_Root_X1 du système) et B (autorité de banc jetable).
# Aucune connexion, rien d'installé. Usage : bash gem_magasin.sh <dossier de travail neuf>
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/vide"
P=/etc/ssl/certs/ISRG_Root_X1.pem
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=autorite-de-banc-tm" -days 2 \
  -keyout "$W/b.key" -out "$W/b.pem" > /dev/null 2>&1 || { echo "ARRÊT : autorité de banc non créée"; exit 1; }
cat > "$W/sonde.rb" <<'RUBY'
require "rubygems"
require "rubygems/openssl"
require "rubygems/request"
require "net/http"
c = Net::HTTP.new("exemple.invalid", 443)
Gem::Request.configure_connection_for_https(c, Gem::Request.get_cert_files)
s = c.cert_store
p_ok = s.verify(OpenSSL::X509::Certificate.new(File.read(ARGV[0])))
b_ok = s.verify(OpenSSL::X509::Certificate.new(File.read(ARGV[1])))
puts "rubygems #{Gem::VERSION} ; ssl_ca_cert #{Gem.configuration.ssl_ca_cert.inspect} ; racines livrées #{Gem::Request.get_cert_files.map { |f| File.basename(f) }.inspect} ; P #{p_ok ? "validée" : "refusée"} ; B #{b_ok ? "validée" : "refusée"}"
RUBY
cas() {  # <nom> <gemrc : vide|b> <SSL_CERT_FILE : b|-> <SSL_CERT_DIR : vide|->
  local n=$1 d="$W/$1"
  mkdir -p "$d/maison" "$d/gemhome"
  if [ "$2" = b ]; then printf -- '---\n:ssl_ca_cert: %s\n' "$W/b.pem" > "$d/gemrc"; else : > "$d/gemrc"; fi
  local e=(env -i PATH=/usr/bin:/bin HOME="$d/maison" GEM_HOME="$d/gemhome" GEM_PATH="$d/gemhome" GEMRC="$d/gemrc" LANG=C.UTF-8)
  [ "$3" = b ] && e+=(SSL_CERT_FILE="$W/b.pem")
  [ "$4" = vide ] && e+=(SSL_CERT_DIR="$W/vide")
  echo "== $n (gemrc $2, SSL_CERT_FILE $3, SSL_CERT_DIR $4) : $("${e[@]}" ruby "$W/sonde.rb" "$P" "$W/b.pem" 2>&1 | tail -1)"
}
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $(dpkg-query -W -f='${Package} ${Version}' ruby-rubygems rubygems-integration | tr '\n' ' ')"
cas tm0 vide - -
cas tm1 vide b -
cas tm2 vide b vide
cas tm3 b b vide
cas tm4 b b -
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
