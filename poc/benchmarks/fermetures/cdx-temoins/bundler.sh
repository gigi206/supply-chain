#!/usr/bin/env bash
# Témoin bundler (BU1 à BU4) : cyclonedx-ruby, dans la version que sert rubygems.org, en ligne puis hors réseau.
source "$(dirname "$0")/commun.sh"
T=$W/bundler; O=$T/sorties
mkdir -p "$O"
h "début du témoin bundler"
assembler bundler bundler_e2e_ruby33 "$T/src"
X=$(nix build --impure --no-link --print-out-paths --expr "(import $D/bundler.nix { }).outils" 2> "$O/outils.log")
echo "  outils : $X ; $("$X/bin/ruby" --version) ; gem $("$X/bin/gem" --version)"

h "BU1 : versions de cyclonedx-ruby servies par rubygems.org (API publique)"
curl -s --max-time 30 https://rubygems.org/api/v1/versions/cyclonedx-ruby.json > "$O/versions.json"
jq -r '.[0:6][] | "  \(.number) | publiée \(.created_at) | sha \(.sha[0:16]) | licences \(.licenses | join(","))"' "$O/versions.json"
V=$(jq -r '[.[] | select(.prerelease | not)][0].number' "$O/versions.json"); echo "  dernière version non préliminaire : $V"

h "installation de cyclonedx-ruby $V et de ses dépendances (gem install, réseau, HOME privé)"
chmod -R u+w "$T/outil" "$T/outil.home" 2> /dev/null; rm -rf "$T/outil" "$T/outil.home"; mkdir -p "$T/outil" "$T/outil.home"
# (journal 2 : --conservative seul n'a pas suffi, GEM_PATH masquait les gems fournis avec ruby. Journal 3 : GEM_PATH
#  comprend Gem.default_dir du ruby de Nix, où est json 2.9.1, qui satisfait « json ~> 2.2 » de cyclonedx-ruby 1.1.0.)
GD=$(env -i HOME="$T/outil.home" PATH="$X/bin:/usr/bin:/bin" "$X/bin/ruby" -e 'print Gem.default_dir'); echo "  gems fournis avec ruby : $GD"
# (journal 1 : gem install a voulu compiler json 2.21.2 ; le gcc du poste ne lie pas contre la glibc du ruby de Nix.
#  Journal 2 : --conservative, pour garder les gems déjà présents avec ruby (json par défaut) s'ils suffisent ;
#  aucun compilateur n'est installé, il n'est pas couvert par l'accord.)
# (journal 3 : gem install veut toujours json 2.21.2. Journal 4 : les dépendances déclarées de cyclonedx-ruby 1.1.0
#  (API v2 de rubygems.org) sont installées sauf json, puis cyclonedx-ruby sans résolution ; json est celui de ruby.)
curl -s --max-time 30 "https://rubygems.org/api/v2/rubygems/cyclonedx-ruby/versions/$V.json" > "$O/version-$V.json"
echo "  dépendances déclarées : $(jq -c '.dependencies.runtime' "$O/version-$V.json") ; sha de la version : $(jq -r .sha "$O/version-$V.json")"
gi() { env -i HOME="$T/outil.home" PATH="$X/bin:/usr/bin:/bin" GEM_HOME="$T/outil" GEM_PATH="$T/outil:$GD" gem install --conservative --no-document --install-dir "$T/outil" "$@"; }
{ gi rest-client:'~> 2.0' nokogiri:'~> 1.8' ostruct:'~> 0.1'; echo "CODE $?"; gi --ignore-dependencies cyclonedx-ruby -v "$V"; echo "CODE $?"; } > "$O/outil.log" 2>&1
echo "  codes : $(grep '^CODE' "$O/outil.log" | tr '\n' ' ') ; $(grep -c -i 'successfully installed' "$O/outil.log") gems installés ; extensions compilées : $(grep -c -i 'building native extensions' "$O/outil.log")"
echo "  json chargé : $(env -i HOME="$T/outil.home" PATH="$X/bin:/usr/bin:/bin" GEM_HOME="$T/outil" GEM_PATH="$T/outil:$GD" "$X/bin/ruby" -e 'gem "json", "~> 2.2"; require "json"; print JSON::VERSION')"
echo "  sha256 du paquet cyclonedx-ruby téléchargé : $(sha256sum "$T/outil/cache/cyclonedx-ruby-$V.gem" | cut -c1-64)"
grep -i -E 'successfully installed|building native|error' "$O/outil.log" | head -30 | sed 's/^/    /'
CLI=$(ls "$T/outil/bin/" | grep -i cyclonedx | head -1); echo "  commande : $CLI"
env -i HOME="$T/outil.home" PATH="$X/bin:/usr/bin:/bin" GEM_HOME="$T/outil" GEM_PATH="$T/outil:$GD" "$T/outil/bin/$CLI" --help > "$O/aide.log" 2>&1
sed 's/^/    /' "$O/aide.log" | head -15

lancer() { # nom réseau(oui|non) format(json|xml)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  (cd "$c" && env -i HOME="$c.home" PATH="$X/bin:/usr/bin:/bin" GEM_HOME="$T/outil" GEM_PATH="$T/outil:$GD" LC_ALL=C.UTF-8 \
     "${pre[@]}" "$T/outil/bin/$CLI" -p "$c" -o "$O/$1.cdx.xml" > "$O/$1.log" 2>&1)
  # (journal 4 : la 1.1.0 n'a pas d'option -f ; elle n'écrit que du XML. Journal 5 : XML, converti en JSON minimal
  #  par xml2json.py pour les comptes.)
  echo "  $1 : code $? ; fichier : $([ -s "$O/$1.cdx.xml" ] && echo oui || echo non) ; avertissements « couldn't be fetched » : $(grep -c "couldn't be fetched" "$O/$1.log") ; dernière ligne : $(tail -1 "$O/$1.log" | cut -c1-160)"
  [ -s "$O/$1.cdx.xml" ] && python3 -I "$D/xml2json.py" "$O/$1.cdx.xml" "$O/$1.cdx.json"
  return 0
}
h "BU2 : en ligne"; lancer enligne oui json
h "BU3 : hors réseau"; lancer hors non json
h "BU2 : contenu"
for f in enligne hors; do [ -s "$O/$f.cdx.json" ] && echo "  $f : $(stats "$O/$f.cdx.json") ; specVersion $(jq -r .specVersion "$O/$f.cdx.json")"; done
echo "  specs du Gemfile.lock principal : $(awk '/^(GEM|GIT|PATH)$/{s=1} /^$/{s=0} s && /^    [a-zA-Z0-9_.-]+ \(/' "$T/src/Gemfile.lock" | wc -l)"
echo "  en ligne, composants : $(jq -r '[.components[] | "\(.name)@\(.version)"] | join(" ")' "$O/enligne.cdx.json" 2> /dev/null | cut -c1-1500)"
h "BU4 : contre le SBOM attendu de Hermeto"
for f in enligne hors; do [ -s "$O/$f.cdx.json" ] && { echo " $f :"; ecarts "$I/bundler/scenarios/bundler_e2e_ruby33/out/bom.json" "$O/$f.cdx.json"; }; done
echo "  gems omis en ligne : $(grep "couldn't be fetched" "$O/enligne.log" | sed -E 's/.* ([^ ]+) couldn.t be fetched.*/\1/' | tr '\n' ' ')"
h "fin du témoin bundler ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.* 2> /dev/null) | sed 's/^/  /'
