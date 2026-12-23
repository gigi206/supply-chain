#!/usr/bin/env bash
# Rejeu final de la seconde passe : binaire construit depuis le commit courant, puis tous les bancs, dans un dossier neuf daté
# sous ~/.cache (rien n'est effacé). Journaux : <dossier>/*.txt ; résumé sur la sortie.
# Dépend des captures du vrai Nexus (~/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures, hors git, vérifiées par
# banc/nexus-captures.sha256 ; refaites par banc/nexus_capture.sh) et du port 18443 libre.
# Usage : bash rejeu_final.sh   (depuis la racine du worktree)
set -u
W=$(pwd)
BANC=$W/poc/benchmarks/remplacant-go/banc
M=$W/poc/benchmarks/remplacant-go/fermeture
R=$HOME/.cache/supply-chain-argo-l3/remplacant-go
D=$R/rejeu-$(date -u +%Y%m%dT%H%M%SZ)
# chaîne qui compile closure : Go 1.27.3 (banc/go_closure.sh, GO_OUTIL pour une autre) ; sample-app reste construite en 1.24.7
GO=$(. "$BANC/go_closure.sh"; echo "$GO_CLOSURE")
# liste SPDX 3.29.0 écrite par banc/spdx_ids.py, la même que celle de closure ; schéma officiel SPDX 2.3 (somme contrôlée par le banc)
SPDX_LISTE=$BANC/spdx-license-list-3.29.0.json
SPDX_SCHEMA=$R/spdx-2.3/spdx-schema.json
# gomod par le vrai go (cadrage-gomod-binaire.md, B1) : closure prend le go du PATH ; go 1.27.3 de outils:go-1.27 (chains demande 1.27.3)
GO_FERMETURE=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin
# npm par le vrai npm (cadrage-npm-binaire.md) : closure prend le node du PATH (FindNode refuse la cale de mise), npm 10.9.4 à côté
NODE_FERMETURE=$HOME/.local/share/mise/installs/node/22.22.0/bin
# cargo par le vrai cargo (cadrage-cargo-binaire.md) : closure prend le cargo du PATH et refuse les cales de rustup et de mise
CARGO_FERMETURE=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin
# pnpm par le vrai pnpm (cadrage-pnpm-binaire.md) : closure prend le pnpm du PATH et refuse la cale de mise
PNPM_FERMETURE=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0
# pip par le vrai pip (cadrage-pip-binaire.md) : closure prend le python3 du PATH (refuse la cale de mise) et exige pip 26
PY_FERMETURE=$HOME/.local/share/mise/installs/python/3.13.12/bin
# Maven par le vrai mvn (cadrage-maven-binaire.md) : closure prend le mvn du PATH (refuse la cale de mise), Java de JAVA_HOME,
# et maven-dependency-plugin 3.11.0 du dépôt tiré le 14/12/2026 (liste épinglée banc/maven-greffon.sha256)
MVN_FERMETURE=$HOME/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2/bin
export JAVA_HOME=/home/linuxbrew/.linuxbrew/Cellar/openjdk/27.0.1.1/libexec
export CLOSURE_MAVEN_PLUGINS=$R/maven-greffon/depot
export PATH="$PY_FERMETURE:$GO_FERMETURE:$NODE_FERMETURE:$CARGO_FERMETURE:$PNPM_FERMETURE:$MVN_FERMETURE:$PATH"
# un rejeu écrit environ 60 Go (mesuré le 23/12/2026 ; disque plein au rejeu 42, deux bancs à rejouer)
libre=$(df -BG --output=avail "$R" | tail -1 | tr -dc 0-9)
[ "$libre" -ge "${LIBRE_MIN:-80}" ] || { echo "REFUS : $libre Go libres sous $R, ${LIBRE_MIN:-80} attendus"; exit 1; }
mkdir -p "$D/bin"
echo "début $(date -u +%FT%TZ) ; commit $(git rev-parse --short HEAD) ; dossier $D"
echo "go qui compile closure : $(env -u GOROOT "$GO" version)"
echo "go de closure (gomod) : $(command -v go) ; $(go version)"
echo "node de closure (npm) : $(command -v node) ; $(node --version)"
echo "cargo de closure : $(command -v cargo) ; $(cargo --version)"
echo "pnpm de closure : $(command -v pnpm) ; $(sha256sum "$(command -v pnpm)" | cut -c1-16)"
echo "python3 de closure (pip) : $(command -v python3) ; $(python3 -I -B -m pip --version | cut -d" " -f1,2)"
(cd "$M" && env -u GOROOT GOTOOLCHAIN=local CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" build -trimpath -buildvcs=false -ldflags='-s -w -buildid=' -o "$D/bin/closure" ./cmd/closure \
  && for p in yaml toml ini xz; do env -u GOROOT GOTOOLCHAIN=local CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" build -buildvcs=false -o "$D/bin/probe-$p" ./bench/probe-$p; done \
  && env -u GOROOT GOTOOLCHAIN=local CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" test ./... 2>&1 | grep -c '^ok' | sed 's/^/tests go : paquets ok /')
B=$D/bin/closure
sha256sum "$B" | cut -c1-64 | sed 's/^/binaire : /'
python3 -I "$BANC/diff_lecteurs.py" "$B" "$D/lecteurs.txt" | tail -1
python3 -I "$BANC/diff_lecteurs.py" "$B" "$D/lecteurs-alt.txt" --alterations 60 "$D/alt" | tail -1
python3 -I "$BANC/diff_yaml.py" "$D/bin/probe-yaml" "$D/yaml" | tail -1
python3 -I "$BANC/diff_toml.py" "$D/bin/probe-toml" | tail -1
python3 -I "$BANC/diff_ini.py" "$D/bin/probe-ini" | tail -1
python3 -I "$BANC/diff_fermetures.py" "$B" "$D/f" "$D/fermetures.txt" | tail -1
python3 -I "$BANC/temoins.py" "$B" "$W/poc/sample-app" "$R/e2e-1/sortie" "$D/temoins" "$D/temoins.txt" | tail -1
python3 -I "$BANC/temoins_suite.py" "$B" "$W/poc/sample-app" "$D/temoins-suite" "$D/temoins-suite.txt" | tail -1
# gomod : témoins des contrôles propres à closure après go (go de banc qui altère), binaire absent ou faux, exécutions
python3 -I "$BANC/gomod_corpus.py" "$B" "$D/gomod-corpus" > "$D/gomod-corpus.txt" 2>&1; echo "corpus gomod de Hermeto : $(grep -c '^== ' "$D/gomod-corpus.txt") scénarios ; $(grep -c 'égaux True' "$D/gomod-corpus.txt") égaux à Hermeto ; codes $(grep -o 'code [0-9]*' "$D/gomod-corpus.txt" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
bash "$BANC/gomod_temoins.sh" "$B" "$D/gomod-temoins" > "$D/gomod-temoins.txt" 2>&1; echo "témoins gomod de closure : $(grep -c '^OK' "$D/gomod-temoins.txt") OK, $(grep -c '^KO' "$D/gomod-temoins.txt") KO ; $(grep 'sources intactes' "$D/gomod-temoins.txt")"
# sample-app hors réseau
E=$D/e2e; mkdir -p "$E/maison"
rsync -a --exclude node_modules --exclude dist --exclude /sample-app "$W/poc/sample-app/" "$E/src/"
P='[{"type": "gomod", "path": "."}, {"type": "npm", "path": "web"}]'
"$B" fetch "$E/src" "$E/sortie" "$P" | tail -1 && "$B" env "$E/sortie" "$E/travail" >/dev/null && "$B" inject "$E/sortie" "$E/src" "$P" >/dev/null
unshare -rn bash -c ". $E/travail/closure.env; export PATH=$HOME/.local/share/mise/installs/node/22.22.0/bin:$HOME/.local/share/mise/installs/go/1.24.7/bin:/usr/bin:/bin HOME=$E/maison CGO_ENABLED=0 npm_config_update_notifier=false; cd $E/src/web && npm ci --offline --no-audit --no-fund --ignore-scripts >/dev/null && npm run -s build && cd $E/src && go build -trimpath -buildvcs=false -ldflags '-s -w -buildid= -X main.Version=1.0.0' -o sample-app ." 2>&1 | tail -2
(cd "$E/src" && sha256sum sample-app web/dist/index.html web/dist/marked.umd.js) | tee "$D/e2e.txt"
# deb : fermeture depuis le cache du premier passage (chaque fichier recontrôlé), arêtes face à apt, mmdebstrap hors réseau
"$B" fetch "$R/deb/src" "$D/deb" '[{"type": "deb"}]' --settings "$R/deb/settings.json" --cache "$R/deb/cache" | tail -1
python3 -I "$BANC/aretes_deb.py" "$D/deb" localhost/debian-amorce:o2 "$D/aretes-deb.txt" | sed -n 3,4p
"$B" env "$D/deb" "$D/deb-env" >/dev/null && . "$D/deb-env/closure.env" && mkdir -p "$D/deb-d2" \
  && podman run --rm --privileged --network none -v "$D/deb:$D/deb:ro" -v "$D/deb-d2:/out" -e SRC="$CLOSURE_APT_SOURCES" localhost/debian-amorce:o2 bash -c \
  'mmdebstrap --mode=root --variant=essential --include=build-essential,debhelper,golang-go,nodejs --hook-dir=/usr/share/mmdebstrap/hooks/file-mirror-automount --format=directory trixie /tmp/root "$SRC" > /out/mmdebstrap.log 2>&1 && chroot /tmp/root dpkg-query -W -f "\${Package} \${Version} \${Architecture}\n" | LC_ALL=C sort > /out/installes.txt'
awk '{print $1, $2, $3}' "$W/poc/packaging/verrou-deb.txt" | LC_ALL=C sort | diff -q - "$D/deb-d2/installes.txt" >/dev/null && echo "D2 : mmdebstrap installe les $(wc -l < "$D/deb-d2/installes.txt") paquets du verrou" || echo "D2 : ÉCART"
# rpm : fermeture depuis le cache, repodata face à createrepo_c (Hermeto), arêtes face à dnf, installation dnf
"$B" fetch "$R/rpm/src" "$D/rpm" '[{"type": "rpm"}]' --settings "$R/rpm/settings.json" --cache "$R/rpm/cache" | tail -1
"$B" env "$D/rpm" "$D/rpm-env" >/dev/null
python3 -I "$BANC/repodata_rpm.py" "$R/rpm/hermeto/out/deps/rpm/x86_64" "$D/rpm-env/rpm/x86_64" baseos appstream > "$D/repodata-rpm.txt"; tail -1 "$D/repodata-rpm.txt"
python3 -c "
import json; h=sorted(c['purl'] for c in json.load(open('$R/rpm/hermeto/out/bom.json'))['components']); g=sorted(c['purl'].split('&upstream=')[0] for c in json.load(open('$D/rpm/bom.json'))['components'])
print('PURL rpm face à Hermeto :', 'égales' if h == g else 'DIFFÉRENTES', len(h), len(g))"
python3 -I "$BANC/aretes_rpm.py" "$D/rpm" "$D/rpm-env" localhost/rocky98:o2 "$D/aretes-rpm.txt" | sed -n 4p
P=$(python3 -c "import json; print(' '.join(sorted(set(c['name'].split('/')[-1] for c in json.load(open('$D/rpm/bom.json'))['components']))))")
mkdir -p "$D/rpm-r1" && podman run --rm --network none -v "$D/rpm:$D/rpm:ro" -v "$D/rpm-env:$D/rpm-env:ro" -v "$D/rpm-r1:/out" -e R="$D/rpm-env/rpm/x86_64/repos.d" -e P="$P" localhost/rocky98:o2 bash -c \
  'rpm --root /tmp/r --initdb && rpm --root /tmp/r --import /etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9 && dnf -y --installroot=/tmp/r --releasever=9 --setopt=reposdir=$R --setopt=install_weak_deps=False install $P > /out/dnf.log 2>&1 && rpm --root /tmp/r -qa --qf "%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n" | grep -v "^gpg-pubkey" | LC_ALL=C sort > /out/installes.txt'
awk '{print $1}' "$W/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt" | sed -E 's#.*/##; s#\.rpm$##' | LC_ALL=C sort | diff -q - "$D/rpm-r1/installes.txt" >/dev/null && echo "R1 : dnf installe les $(wc -l < "$D/rpm-r1/installes.txt") paquets du verrou" || echo "R1 : ÉCART"
# arêtes face aux gestionnaires, sur les fermetures du rejeu
python3 -I "$BANC/aretes_gestionnaires.py" "$D/f" "$D/aretes-gest" "$D/aretes-gestionnaires.txt" > /dev/null; grep -c 'référence seule 0 \[\] ; outil seul 0' "$D/aretes-gestionnaires.txt" | sed 's/^/arêtes égales aux gestionnaires : cas /'
# témoins négatifs de fetch pour deb et rpm (cache altéré, verrou contredit)
python3 -I "$BANC/temoins_debrpm.py" "$B" "$R/deb" "$R/rpm" "$D/temoins-debrpm" "$D/temoins-debrpm.txt" | tail -1
# pièce E par type (pip, Bundler, cargo, yarn 1) et témoins
bash "$BANC/pieces_e.sh" "$D" | tee "$D/pieces-e.txt"
# pièce E des types mesurés le 04/12 (Maven, meson, CMake, pnpm 12 : env) et témoins
bash "$BANC/pieces_e_types.sh" "$D" | tee "$D/pieces-e-types.txt"
# closure à la place de la CLI hermeto dans Konflux : konflux-build-cli 5cc0980d et mobster 4e1b13c1 (tâches mise), le binaire appelé hermeto
mkdir -p "$D/bin-hermeto" && ln -s "$D/bin/closure" "$D/bin-hermeto/hermeto"
for f in spdx cyclonedx; do echo "== sample-app $f"; bash "$BANC/konflux_e2e.sh" "$D/bin-hermeto" "$D/konflux/e2e-$f" $f; done 2>&1 | tee "$D/konflux-e2e.txt"
for f in spdx cyclonedx; do echo "== rpm $f"; bash "$BANC/konflux_rpm.sh" "$D/bin-hermeto" "$D/konflux/rpm-$f" $f | grep -vE '^(\[|baseurl|gpgcheck|$)'; done 2>&1 | tee "$D/konflux-rpm.txt"
bash "$BANC/konflux_maven.sh" "$D/bin-hermeto" "$D/konflux/maven" 2>&1 | tee "$D/konflux-maven.txt"
bash "$BANC/konflux_pnpm.sh" "$D/bin-hermeto" "$D/konflux/pnpm" 2>&1 | tee "$D/konflux-pnpm.txt"
bash "$BANC/konflux_yarn.sh" "$D/bin-hermeto" "$D/konflux/yarn" 2>&1 | tee "$D/konflux-yarn.txt"
bash "$BANC/yarn_canaris.sh" "$D/bin/closure" "$D/konflux/yarn-canaris" 2>&1 | tee "$D/yarn-canaris.txt"
# yarn 2+ par le vrai registre (cadrage-yarn-registre.md) : yarn seul face au registre de banc et au vrai registre (YR-A à YR-E,
# YR-A4 à YR-A8, YR-C2), parents de la copie (YP0 à YP2), fichiers du projet hors des portes (YF0 par la façade, YP3, YE, YC, YS),
# .env.yarn (YE2), témoins par la façade (B6, B7, B8, YP4)
bash "$BANC/yarn_registre.sh" "$D/yarn/registre" 2>&1 | tee "$D/yarn-registre.txt"
bash "$BANC/yarn_autorite.sh" "$D/yarn/autorite" 2>&1 | tee "$D/yarn-autorite.txt"
bash "$BANC/yarn_parents.sh" "$D/yarn/parents" 2>&1 | tee "$D/yarn-parents.txt"
bash "$BANC/yarn_projet.sh" "$D/bin-hermeto/hermeto" "$D/yarn/projet" 2>&1 | tee "$D/yarn-projet.txt"
bash "$BANC/yarn_envyarn.sh" "$D/yarn/envyarn" 2>&1 | tee "$D/yarn-envyarn.txt"
bash "$BANC/yarn_temoins.sh" "$D/bin-hermeto/hermeto" "$D/yarn/temoins" 2>&1 | tee "$D/yarn-temoins.txt"
# nom des réglages de yarn cherché dans les parents (YP5 : yarn seul, nom fixe ; YP7 : closure, sortie dans les sources)
bash "$BANC/yarn_nom.sh" "$D/bin/closure" "$D/yarn/nom" 2>&1 | tee "$D/yarn-nom.txt"
# yarn 1 par le vrai yarn (cadrage-yarn1-binaire.md) : fetch, façade et construction, porte de l'ancêtre, sonde, témoins du contrôle
bash "$BANC/yarn1_closure.sh" "$D/bin/closure" "$D/bin-hermeto/hermeto" "$D/yarn1/closure" 2>&1 | tee "$D/yarn1-closure.txt"
# Maven par le vrai mvn (cadrage-maven-binaire.md) : fetch, façade, MV-13, greffon changé, sans complément, deux bases, enveloppes, cale, ${env}
bash "$BANC/maven_closure.sh" "$D/bin/closure" "$D/bin-hermeto/hermeto" "$D/maven/closure" 2>&1 | tee "$D/maven-closure.txt"
bash "$BANC/konflux_generic.sh" "$D/bin-hermeto" "$D/konflux/generic" 2>&1 | tee "$D/konflux-generic.txt"
bash "$BANC/konflux_temoins.sh" "$D/bin-hermeto" "$D/konflux/temoins" 2>&1 | tee "$D/konflux-temoins.txt"
bash "$BANC/konflux_mandataire.sh" "$D/bin-hermeto" "$D/konflux/mandataire" 2>&1 | tee "$D/konflux-mandataire.txt"
# identifiants des mandataires (cadrage-mandataires-identifiants.md) : témoins MT par la façade et par closure fetch, captures du
# vrai Nexus exigeant l'en-tête des canaris ; ports 18443 et 127.0.0.1:443 sous unshare -rn, pnpm par le vrai registre (MT-fetch-0)
bash "$BANC/mandataires_temoins.sh" "$D/bin-hermeto" "$D/mandataires" 2>&1 | tee "$D/mandataires-temoins.txt" | grep -E '^MT-'
# npm par le vrai npm (cadrage-npm-binaire.md) : témoins NB-T sur le binaire (mandataire et identifiants canaris, yarnpkg, O3, https
# sans integrity, version, http, inBundle, canaris .npmrc et scripts) ; port 18481 et 127.0.0.1:443 sous unshare -rn
bash "$BANC/npm_temoins.sh" "$B" "$D/npm-temoins" 2>&1 | tee "$D/npm-temoins.txt" | grep -E '^T[0-9]'
# cargo par le vrai cargo (cadrage-cargo-binaire.md) : témoins CT0 à CT11 (cales, parents, canaris, cache altéré), réseau (crates.io)
bash "$BANC/cargo_temoins.sh" "$B" "$D/cargo-temoins" 2>&1 | tee "$D/cargo-temoins.txt" | grep -E '^CT[0-9]'
# pnpm par le vrai pnpm (cadrage-pnpm-binaire.md) : témoins PT0 à PT15 (cale, réglages refusés, D-P5, canaris, .npmrc, parent,
# overrides, magasin et index altérés, paquet optionnel altéré, projet épinglé) ; port 18443 (PT14, PT15, réseau)
bash "$BANC/pnpm_temoins.sh" "$B" "$D/pnpm-temoins" 2>&1 | tee "$D/pnpm-temoins.txt" | grep -E '^PT[0-9]'
# pip par le vrai pip (cadrage-pip-binaire.md) : témoins PW0 à PW15 (interpréteur, garde des identifiants, netrc, portes avant pip,
# canaris de l'appelant, redirection) ; port 18443 et 127.0.1.1:18444, réseau ouvert, HTTPS_PROXY mort pour closure
python3 -I -B "$BANC/pip_temoins.py" "$B" "$D/pip-temoins" "$HOME/.cache/supply-chain-argo-l3/fermetures/reel/pip-sigstore/nous-roues" 2>&1 \
  | sed "s#$HOME#~#g" | tee "$D/pip-temoins.txt" | grep -E '^PW[0-9]'
bash "$BANC/chemins_file.sh" "$D/bin/closure" "$D/chemins-file" 2>&1 | tee "$D/chemins-file.txt"
bash "$BANC/file_racine.sh" "$D/bin/closure" "$D/file-racine" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" 2>&1 | tee "$D/file-racine.txt"
bash "$BANC/local_racine.sh" "$D/bin/closure" "$D/local-racine" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" 2>&1 | tee "$D/local-racine.txt"
bash "$BANC/pipfile_formes.sh" "$D/bin/closure" "$D/pipfile-formes" 2>&1 | tee "$D/pipfile-formes.txt"
python3 -I "$BANC/local_dev.py" "$D/bin/closure" "$D/local-dev" 2>&1 | tee "$D/local-dev.txt"
bash "$BANC/verrous_local_dev_js.sh" "$D/bin/closure" "$D/local-dev-js" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" 2>&1 | grep -v '^  |' | tee "$D/local-dev-js.txt"
# generic : trois SBOM et rangements (closure, façade, Hermeto 0.64.0), puis le format étendu closure-1.0 (cadrage-generic.md)
bash "$BANC/generic_sbom.sh" "$D/bin/closure" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" "$D/generic-sbom" 2>&1 | grep -v -E '^   (CDX|SPDX)' | tee "$D/generic-sbom.txt"
bash "$BANC/generic_etendu.sh" "$D/bin/closure" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" "$SPDX_LISTE" "$D/generic-etendu" 2>&1 | tee "$D/generic-etendu.txt"
# portée Maven provided et licences ajoutées par la liste 3.29.0 : absentes des corpus, témoins à part (cadrage-trois-retouches.md)
bash "$BANC/retouches_spdx.sh" "$D/bin/closure" "$SPDX_LISTE" "$SPDX_SCHEMA" "$D/retouches-spdx" 2>&1 | tee "$D/retouches-spdx.txt"
# C13 : sorties de closure et de l'oracle sur plusieurs passages, un même chemin écrit par deux artefacts (cadrage-c13.md)
bash "$BANC/c13_ordre.sh" "$D/bin/closure" 4 "$D/c13-ordre" 2>&1 | tee "$D/c13-ordre.txt"
# C14 : sous-dossiers de filename (closure, façade, Hermeto 0.64.0), cadrage-c14.md
bash "$BANC/c14_sous_dossiers.sh" "$D/bin/closure" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" "$D/c14-sous-dossiers" 2>&1 | tee "$D/c14-sous-dossiers.txt"
# C6 + C2 : clé lockfile d'un paquet generic (closure, façade, Hermeto 0.64.0), annotations backend (façade, Hermeto), cadrage-c6-c2.md
bash "$BANC/c6_lockfile.sh" "$D/bin/closure" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" "$D/c6-lockfile" 2>&1 | sed -E 's/20[0-9]{2}-[0-9]{2}-[0-9]{2} [0-9:,]+ //' | tee "$D/c6-lockfile.txt"
bash "$BANC/c2_backends.sh" "$D/bin/closure" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" "$D/c2-backends" 2>&1 | sed -E 's/@[0-9a-f]{40}/@<commit>/g; s/20[0-9]{2}-[0-9]{2}-[0-9]{2}T[0-9:]+Z/<date>/g' | tee "$D/c2-backends.txt"
# yarn 2+ workspaces : façade et Hermeto 0.64.0 sans option et avec l'option, témoins des scripts, formes, construction hors
# réseau, espaces hors de la source, konflux-build-cli (cadrage-yarn-workspaces.md W1 à W7, W11)
bash "$BANC/yw_apres.sh" "$D/bin/closure" "$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto" "$D/yw-apres" 2>&1 \
  | sed -E 's/%40[0-9a-f]{40}/%40<commit>/g; s/\(node:[0-9]+\)/(node:<pid>)/g; s/tmp[a-z0-9_]{8}\.hermeto-source-copy/<tmp>.hermeto-source-copy/g' | tee "$D/yw-apres.txt"
# SPDX et CycloneDX de toutes les sorties (C14 : celles du banc des sous-dossiers, closure et façade, cadrage-c14.md K12)
python3 -I "$BANC/spdx_controle.py" "$SPDX_LISTE" "$D"/f/go-*/bom.spdx.json "$D/deb/bom.spdx.json" "$D/rpm/bom.spdx.json" "$D"/c14-sous-dossiers/out-*-closure/bom.spdx.json "$D"/c6-lockfile/out-*-closure/bom.spdx.json > "$D/spdx.txt"; tail -1 "$D/spdx.txt"
n=0; k=0
for b in "$D"/f/go-*/bom.json "$D/deb/bom.json" "$D/rpm/bom.json" "$D"/c14-sous-dossiers/out-*-closure/bom.json "$D"/c14-sous-dossiers/out-*-facade/bom.json \
  "$D"/c6-lockfile/out-*-closure/bom.json "$D"/c6-lockfile/out-*-facade/bom.json "$D/c2-backends/out-facade-cyclonedx/bom.json" \
  "$D"/yw-apres/f-*.out/bom.json; do
  [ -f "$b" ] || continue
  n=$((n + 1))
  docker run --rm --network none -v "$(dirname "$b"):/b:ro" cyclonedx/cyclonedx-cli:latest validate --input-file /b/bom.json --input-format json --input-version v1_6 --fail-on-errors > /dev/null 2>&1 && k=$((k + 1)) || echo "CycloneDX invalide : $b"
done
echo "CycloneDX 1.6 (cyclonedx-cli 0.33.1) : $k valides sur $n" | tee "$D/cyclonedx.txt"
# C2 : annotations backend de tous les SBOM du rejeu (cadrage-c6-c2.md L6, L7) ; lignes des scénarios Konflux et des façades yarn 1
bash "$BANC/c2_annotations.sh" "$D" > "$D/c2-annotations.txt"
grep -E '^\./konflux/|file-racine/yarn1-ok/facade/' "$D/c2-annotations.txt"
# avis de Grype sur les SBOM deb, rpm et lodash, face aux paquets installés lus par syft (cadrage-noms-sbom.md)
bash "$BANC/grype_reference.sh" "$B" "$D/grype-reference" 2>&1 | sed "s#$HOME#~#g" | tee "$D/grype-reference.txt"
# dépôts deb à index .xz seul, backports, sid, testing, Ubuntu : fermeture, avis et vrai apt hors réseau
python3 -I -B "$BANC/grype_poches.py" "$B" "$D/grype-poches" 2>&1 | sed "s#$HOME#~#g" | tee "$D/grype-poches.txt"
echo "fin $(date -u +%FT%TZ)"
