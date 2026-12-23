# Remplaçant de Hermeto en Go : verdicts de la seconde passe

**Écrit** le 2026-12-04, après les mesures de 08:53Z à 10:04Z (`date -u`) ; nombres du rejeu final : section 9. Demande du propriétaire, après la première passe ([verdicts-prototype.md](verdicts-prototype.md)) :

- « rien ne dit qu'une arête est juste » → « ben il est important de vérifier » ;
- « pour les autres types, les réglages sont seulement écrits » → « ben vérifie » ;
- « il ne fait pas de SPDX ? » ;
- « je veux en anglais dans le code source, pas de verbe en français comme deballer » ;
- « il faut que deb et rpm fonctionne ».

Prédictions écrites avant mesure : [predictions-suite.md](predictions-suite.md) (`b00210e6`). Référence de chaque vérification : le gestionnaire lui-même (npm, cargo, go, Bundler, apt, dnf, createrepo_c, mmdebstrap), lancé au banc seulement et hors réseau, jamais par l'outil.

## 1. Bilan

- **SPDX** : oui, `bom.spdx.json` (SPDX 2.3) est écrit à chaque `fetch`, à côté de `bom.json` (CycloneDX 1.6). Le contrôle règle par règle a trouvé une faute de l'outil : des licences déclarées de forme correcte mais hors de la liste SPDX (`BSD`, `GPLv2+`) écrites comme expressions. Corrigé ; section 5.
- **Code source en anglais** : identifiants, paquets, fichiers, commentaires, chaînes, sous-commandes, options, clés des sorties. Outil et module renommés `closure`. Égalité avec `fermer.py` reprouvée après le passage, section 2.
- **Arêtes vérifiées** face au gestionnaire de chaque type mesurable : égales pour npm, cargo, Bundler, deb ; Go et rpm à des écarts près, chacun nommé (section 3).
- **deb fonctionne** : verrou daté de la 06 fermé (162 paquets), contrôlé trois fois ; mmdebstrap construit hors réseau, depuis la seule fermeture, une racine qui contient exactement les 162 paquets du verrou (section 6).
- **rpm fonctionne** : buildroot de la 05 (222 rpm) ; mêmes fichiers et mêmes PURL que Hermeto 0.65.1 ; repodata écrit en Go égal à celui de createrepo_c ; dnf installe hors réseau les 222 paquets, signatures contrôlées (section 7).
- **Pièce E** mesurée par une installation ou une construction hors réseau, avec témoin négatif : Go, npm, deb, rpm, cargo, pip, Bundler, yarn 1. Non mesurés : NuGet, Maven, Gradle, pnpm, yarn 2+, composer, conan, CMake, meson (section 4). *Rectifié le 2026-12-23T19:28:40Z : périmé pour Maven, meson, CMake et pnpm, construits depuis la seule fermeture et avec témoin de refus au rejeu 45.*
- **Ni adoption ni poussée** : l'ADR 0009 reste « Proposé » ; rien n'est poussé.

## 2. Passage en anglais, prouvé en deux temps

| Temps | Ce qui change | Preuve |
|---|---|---|
| A (`210f2419`) | identifiants, paquets, fichiers, commentaires | renommage par objet (`go/types`) : 35 066 jetons renvoient au même objet avant et après, 121 méthodes ; flux de jetons hors commentaires inchangé ; bancs rejoués : lecteurs 251 et 13 980 cas, 0 écart ; 43 fermetures égales à `fermer.py` ; témoins 6 et 7 tenus ; sample-app aux mêmes empreintes |
| B (`3adda184`) | 651 littéraux de chaînes, dont le contrat : sous-commandes `fetch`, `propose`, `unpack`, `env`, `inject`, `read` ; options `--supplement`, `--settings`, `--wheels` ; `closure.json`, `closure.env` ; type `git-submodules` ; clés, preuves, propriétés du SBOM | seules des chaînes changent (contrôle des jetons) ; les sorties françaises de `fermer.py` sont traduites au banc par `banc/traduction.py`, table de 498 paires tirée du code et stricte : une clé ou un texte resté français fait un écart ; mêmes règles de tri réappliquées ; 43 fermetures sur 43 : `closure.json` égal octet pour octet à `fermeture.json` traduit, `bom.json` égal hors ajouts |

Le binaire testé au temps B a été reconstruit depuis l'arbre commité : même table des fonctions (`.gopclntab`). Les autres octets diffèrent par la révision VCS que Go inscrit : depuis un worktree, il cherche un dossier `.git`, saute le fichier `.git` du worktree et prend la révision du dépôt parent. Depuis, la construction se fait avec `-buildvcs=false`.

Les commentaires ne citent plus l'oracle par ses noms de fonctions français : ils nomment le fichier (`fermer.py`) et le rôle. Seuls des chemins réels de l'oracle (`verrous/…`, `banc/…`) restent en français.

## 3. Arêtes face aux gestionnaires

Arêtes comparées comme paires « nom@version → nom@version », hors racine du SBOM. Journaux : `resultats/aretes-gestionnaires-1.txt`, `aretes-deb-1.txt`, `aretes-rpm-1.txt`.

| Type | Référence | Résultat |
|---|---|---|
| npm | `npm ls --all --package-lock-only` | npm-setup-node 1 045 et npm-cache 1 372 : **égales**. Cas git du corpus : un membre d'espace de travail (`foo`, `link: true`) que `npm ls` range sous la racine, l'outil sous la racine du SBOM ; un alias servi par une adresse git (`fecha-4.2.0`), que l'outil nomme par le paquet |
| cargo | `cargo metadata --locked --all-features`, sans réseau, sur l'environnement de l'outil | ripgrep 140, fd 170, rand 129, randr 138, uuid 2, yazi 1 933 : **égales**. Sans `--all-features`, cargo omet 7 arêtes optionnelles que `Cargo.lock` porte |
| Bundler | `Bundler::LockfileParser` | arturo 141, gemspec 95, kamal 108, propshaft 156 : **égales** |
| Go | `go mod graph` (go1.27.3 du cache de modules) sur le GOPROXY de la fermeture, sélection MVS refaite au banc | go-oras 70, go-yq 80 : toutes présentes ; l'outil en a 5 de plus chacun, exigences réelles de `go.mod` vérifiés (dépendances de test) que Go élague. Vendor : ggcr 115 **égales** ; chains 5 686 sur 5 688, les 2 manquantes viennent d'un module listé dans `modules.txt` sans aucun paquet vendorisé, donc sans archive à lire ; 1 en plus, un module remplacé que l'outil nomme par son remplaçant |
| deb | `apt-get -s install` sur un état vide (racine Debian 13 locale), ensemble atteint depuis chaque paquet | 162 ensembles sur 162 **égaux** ; témoin : une arête retirée fait 3 ensembles différents |
| rpm | solveur de dnf (libsolv) dans une racine vide, Rocky 9.8 locale | 217 ensembles sur 222 égaux ; les 5 autres : la seule branche conditionnelle, glibc → glibc-gconv-extra « si redhat-rpm-config », que dnf ajoute quand redhat-rpm-config est installé et que l'outil garde en arête optionnelle ; témoin vu |

Corrections faites par ces mesures : arêtes des modules Go vendorisés, tirées du `go.mod` des archives vérifiées par h1 ; dépendances riches de rpm évaluées (`and`, `or`, `if`, `unless`, `else`, `with`, `without`), branches conditionnelles en optionnelles.

Non vérifiées faute de référence locale : pnpm, yarn 2+, Maven, Gradle, composer, NuGet, uv, poetry, Pipfile.

## 4. Pièce E, type par type

Chaque essai sans réseau (`unshare -rn`, ou conteneur `--network none`), depuis la fermeture et `closure env` (ou `inject`). Témoin : une archive valide mais modifiée dans la fermeture après `env`. Journal : `resultats/e-types-1.log`.

| Type | Mesure | Témoin |
|---|---|---|
| gomod, npm | sample-app construit, empreintes de référence | `checksum mismatch`, `EINTEGRITY` |
| deb | mmdebstrap : racine avec exactement les 162 paquets du verrou | `Hash Sum mismatch` |
| rpm | dnf (`gpgcheck = 1`) installe les 222 paquets du verrou | `env` refuse un rpm changé ; après `env` : `incorrect checksum` |
| cargo | fd 10.5.2 construit (sans jemalloc : sa compilation C échoue au gcc de l'hôte, `make` Error 1, hors fermeture) ; dépendances git de quatre projets résolues par cargo depuis les dépôts nus de la fermeture | `the listed checksum … has changed` |
| pip | pip-git installé : dépendance git servie par la fermeture, outil de construction (`flit_core`) de `requirements-build.txt` | non fait |
| Bundler | propshaft installé (`bundle install --local`, 84 gems) | gem valide, sommes internes recalculées : refus par les `CHECKSUMS` du `Gemfile.lock` |
| yarn 1 | `yarn_classic_e2e` installé par yarn 1.22.22 (51 paquets), dépendance git servie par la fermeture | `Integrity check failed` |

Échecs et limites, dits tels quels :

- **pip-sigstore** : 26 sdists sans `requirements-build.txt`. La fermeture n'a donc pas les outils de construction (`hatchling` manque), comme avec Hermeto.
- **arturo** : l'extension native de psych ne compile pas, faute des en-têtes libyaml sur l'hôte.
- **yarn 1** : l'entrée `mkdirp` du verrou n'a qu'un sha1 ; il a fallu un complément de confiance au premier relevé, fait au banc.
- **NuGet** : non mesuré. Le cas du banc n'a pas de projet, et une restauration demanderait des packs de ciblage absents de la fermeture.

Corrections de l'outil faites par ces mesures :

- **cargo** : les dépendances git sont désormais servies (`git-fetch-with-cli`, renvoi vers les dépôts nus) au lieu du mode hors ligne, qui les interdisait.
- **yarn 1** : les adresses sont écrites en chemin brut, car yarn 1 ne décode pas `%40`.
- **Dépôts git servis** : leur `HEAD` est sur une branche, car yarn 1 lance `git pull` après le clonage.

## 5. SPDX et CycloneDX

- **Contrôle SPDX 2.3** règle par règle (`banc/spdx_controle.py`) : champs obligatoires, identifiants, relations, sommes, références externes, expressions de licences contre la liste SPDX de l'image cdxgen locale. Il n'existe pas de schéma JSON officiel de SPDX 2.3 sur la machine.
  - Premier passage : 39 documents sans faute sur 45. Toutes les fautes sont des licences de forme correcte mais hors liste.
  - Correction : la liste des identifiants est embarquée dans l'outil (729 licences et 85 exceptions, CC0). Une licence hors liste devient `NOASSERTION`, et le texte lu va dans `licenseComments`.
  - Rejeu final : 45 sur 45 sans faute (section 9).
- **CycloneDX 1.6** : `cyclonedx-cli validate` (image locale 0.33.1) : 45 `bom.json` valides sur 45.
- **Non fait** : lecture par grype. Il lui faut sa base de vulnérabilités, à télécharger, et je ne l'ai pas fait sans accord.

## 6. deb

- **Format** : Hermeto n'a pas de backend deb. Le format de verrou `debs.lock.yaml` est défini par l'outil (dépôts épinglés par le sha256 de leur `InRelease`, paquets par chemin, taille et sha256). `banc/verrou_deb.py` le tire du verrou de la 06 (`verrou-deb.txt`, instantané 20261105T000000Z, InRelease `0584fba3…`).
- **Contrôles** :
  - l'InRelease, contre l'épinglage ;
  - `Packages.gz` et `Packages.xz`, contre l'InRelease ;
  - chaque `.deb`, trois fois : verrou, paragraphe d'index, taille.
- **Fermeture** : 167 fichiers (230 Mo), 162 composants, 456 arêtes, 0 refus.
- **Licences DEP-5** : 117 paquets sur 162. Les 45 autres :
  - 16 ont un `copyright` en texte libre ;
  - 29 n'ont qu'un lien `/usr/share/doc` vers un tel paquet.
  - Rien n'est deviné. Une correspondance vers SPDX n'est faite que si le nom court Debian est sans ambiguïté.
- **Décodeur xz** écrit à la main (`internal/xz`) : égal à `xz -dc` sur les 324 fichiers xz des 162 paquets, et sur 66 combinaisons d'options. 300 octets altérés : jamais de sortie fausse acceptée.

## 7. rpm

- **Fichiers et PURL** : sur le même `rpms.lock.yaml`, les 222 fichiers et les 222 PURL sont égaux à ceux de Hermeto 0.65.1 (image locale). L'identité est lue dans l'en-tête de chaque rpm vérifié, comme le fait Hermeto.
- **Repodata** : écrit en Go, égal à celui de createrepo_c (lancé par `inject-files` de Hermeto) champ par champ. Le banc compare `primary` et `filelists` sur 222 paquets : 0 écart. Trois règles de createrepo_c ont été retrouvées par ce banc :
  - un seul require `libc.so.6`, le plus haut ;
  - pas de require satisfait par le paquet lui-même ;
  - `pre` pour les scriptlets de transaction.
- **Installation** : dnf 4.14.0 installe hors réseau, signatures contrôlées, exactement les 222 paquets du verrou.
- **Licences** déclarées : 222 sur 222 (champ License de l'en-tête). Arêtes : section 3.

## 8. Prédictions

| | Verdict |
|---|---|
| A1 npm | **tenue** sur les projets réels ; écarts nommés sur deux cas du corpus (espace de travail, alias git) |
| A2 cargo | **tenue**, avec `--all-features` ; la réserve « dépendances propres à une cible » ne s'est pas présentée |
| A3 Go | **démentie dans son sens** : ce n'est pas l'outil qui en a moins, c'est `go mod graph` (élagage) ; vendor d'abord très incomplet, corrigé |
| A4 deb | **tenue** (162 sur 162) ; aucun fournisseur multiple dans ce jeu |
| A5 témoin | **tenue** (deb, rpm) |
| S1 SPDX | **démentie au premier passage** (licences hors liste), corrigée ; grype non lancé |
| E1 | **tenue en partie** : pip (sdists sans outils de construction), arturo (en-têtes de l'hôte), NuGet (pas de projet) |
| E2 | **tenue** : non tentés, dits comme tels |
| D2 | **tenue** |
| R1 | **tenue** |
| R2 | **tenue** après trois corrections du repodata |
| X1 | **tenue** (324 sur 324) |

## 9. Rejeu final

`banc/rejeu_final.sh` sur le commit `57e0e841` (2026-12-04T10:38:20Z à 10:55:15Z), binaire `94dc899d…` construit depuis ce commit, tests Go : 15 paquets ok. Journaux : `resultats/rejeu-final-3.log` et `resultats/final-*.txt`.

| Banc | Résultat |
|---|---|
| lecteurs face à `fermer.py` | 251 cas, 0 écart ; 13 980 textes altérés, 0 écart (1 168 messages différents, autant qu'avant le passage en anglais) |
| sondes YAML, TOML, INI | 11 415, 432 et 38 textes, 0 écart |
| pièce R face à `fermer.py` | 43 fermetures sur 43 égales (traduites) |
| témoins de la première passe | 6 sur 6, 7 sur 7 |
| sample-app hors réseau | `99ddc97c`, `4edbd0c5`, `aced5612` |
| deb | 162 paquets, 0 refus ; arêtes 162 sur 162 égales à apt ; mmdebstrap : les 162 du verrou |
| rpm | 222 paquets, 0 refus ; repodata 0 écart avec createrepo_c ; PURL 222 sur 222 égales à Hermeto ; arêtes 217 sur 222 ; dnf : les 222 du verrou |
| témoins de `fetch` deb et rpm | 6 sur 6 : `.deb`, `Packages.gz`, InRelease et rpm altérés dans le cache, sha256 ou taille du verrou contredits par l'index : refus, rien d'altéré écrit |
| pièce E | pip-git, propshaft, fd, yarn 1 installés ou construits ; témoins Bundler, cargo, yarn 1 vus |
| arêtes face aux gestionnaires | 13 cas égaux ; les autres comme en section 3 |
| SPDX 2.3 | 45 documents sans faute sur 45 |
| CycloneDX 1.6 | 45 valides sur 45 (`cyclonedx-cli` 0.33.1) |

Fautes trouvées par les rejeux précédents, corrigées :
- **Liste SPDX embarquée** (rejeu de 10:04:02Z, 44 sur 45) : elle avait été coupée aux traits d'union à sa génération. Elle est régénérée, contrôlée identique à la source (729 et 85), et protégée par un test.
- **Traduction du banc** : deux refus distincts de l'outil donnaient le même texte anglais (`unexpected URL`). Celui de `generic` dit maintenant `unexpected address`. La table n'a plus de cible double, hors deux clés qui ne peuvent pas tomber dans le même champ (`refused`, `settings`).

Ajouts de cette fin de passe :
- `.tar.xz` des sources Python lus par le décodeur xz (test sur une archive réelle embarquée, et refus d'une archive altérée) ;
- test unitaire du lecteur `debs.lock.yaml`.

**Gel** : empreinte de l'oracle recalculée à 10:36:36Z, `2c396824…3147`, égale au gel ; `git diff 32bfd4a7 -- poc/benchmarks/fermetures` est vide. Seuls des caches `__pycache__` (ignorés par git) y apparaissent, créés par les imports des bancs.

**Écarts avec l'oracle créés par cette passe** :
- `unpack` met `HEAD` sur une branche `closure-head`, au commit verrouillé ; l'oracle écrit un `HEAD` détaché.
- Un rpm refusé garde l'espace de noms du verrou (`redhat`), car l'identité tirée de l'en-tête n'est lue qu'après le contrôle.

## 10. Choix à confirmer par le propriétaire

1. **Nom** `closure` pour l'outil, le module et le binaire (ex-`fermeture`).
2. **Format deb** `debs.lock.yaml`, défini par l'outil. Une variante serait de lire directement `verrou-deb.txt` avec l'instantané et l'InRelease en options.
3. **Dépendances riches conditionnelles de rpm** (`if`, `unless`) en arêtes optionnelles.
4. **Liste des identifiants SPDX** tirée de l'image cdxgen locale, dont la version n'est pas écrite. Le schéma 3.28.0 de la même image en contient 727 sur 729.
5. **Grype** (base à télécharger) et **schéma SPDX 2.3 officiel** pour une seconde validation des SPDX.
6. **Questions 2 à 9** de l'[état en vigueur](etat-en-vigueur.md), toujours ouvertes ; « `provided` vaut `build` ».

## 11. Les choix de la section 10, relus et mesurés (2026-12-23T18:55:36Z)

**Écart de méthode** : ces mesures ont été lancées sans prédiction commitée avant.

1. **Nom `closure`** : porté par le binaire, le module et tous les textes. Rien à mesurer.
2. **`debs.lock.yaml`** : aucun outil de la plateforme ne l'écrit ; seul `banc/verrou_deb.py` le tire de `poc/packaging/verrou-deb.txt`. Avant une mise en service pour deb, ce passage serait à
   mettre dans la chaîne.
3. **`if` et `unless` de rpm en arêtes optionnelles** : 225 arêtes `OPTIONAL_DEPENDENCY_OF` dans les 21 documents ci-dessous (toutes causes). Un seul cas de branche conditionnelle à Rocky 9.8 (section des arêtes). Le paquet reste
   dans le SBOM : seul le nom de l'arête en dépend.
4. **Liste SPDX** : 11 identifiants de licence de la version publiée v3.29.0 manquent (16 et une exception face à la branche `main`), aucun en trop. Effet : une licence déclarée
   avec l'un d'eux est écrite comme un nom, et une entrée `generic` est **refusée** (`others.go`:1200). Aucun n'est cité parmi les 342 licences des SBOM produits ici.
5. **Grype et schéma officiel** : ce n'est plus un choix, les deux sont joués. Grype : [cadrage-noms-sbom.md](cadrage-noms-sbom.md). Schéma SPDX 2.3 officiel (`banc/spdx_schema.py`,
   [spdx-schema-officiel.txt](resultats/spdx-schema-officiel.txt)) : **21 documents valides sur 21**, deux témoins refusés. Couverts : gomod, npm, yarn 1, pnpm, cargo, pip, bundler, Maven, generic, composer,
   poetry, deb, rpm. Non couverts : yarn 4, uv, la façade. Le schéma ne juge pas les expressions de licence.
6. **Questions 2 à 9** : tranchées depuis le 6 décembre, sauf ce qui suit. « Toujours ouvertes » est périmé.
   - **`provided` (et `system`) de Maven vaut `build`.** Aucun corpus n'en porte ; mesuré sur un verrou modifié, 27 dépendances passées de `compile` à `provided` : elles deviennent
     `BUILD_DEPENDENCY_OF`. Des arêtes `RUNTIME` restent, tirées des arbres de greffons du même verrou.
   - **SPDX 2.3 a le mot exact**, `PROVIDED_DEPENDENCY_OF`. L'emploi de `BUILD` perd donc l'information « fourni par le serveur à l'exécution ».
   - **Aucune faille cachée** : Grype rend les mêmes 108 avis pour `tomcat-embed-core` 9.0.30 avec `required`, `optional` ou `excluded`.
   - **Limite voisine** : pour Maven, closure n'écrit aucun `scope` dans le CycloneDX, même pour `test` ; la portée n'est que dans les arêtes du SPDX.

**Proposition** : confirmer les choix 1 à 3 ; régénérer la liste SPDX et écrire `PROVIDED_DEPENDENCY_OF` au prochain changement de l'outil, avec Go 1.27.5, pour un seul rejeu.

**Réponse du propriétaire (relevée le 2026-12-23T19:22:53Z)** : **« Confirmer et grouper (Reco.) »**. Les choix 1 à 3 sont confirmés : nom `closure`, format `debs.lock.yaml`, dépendances conditionnelles de rpm en
arêtes optionnelles. Trois retouches sont décidées et attendent le prochain changement de l'outil, pour un seul rejeu : liste SPDX régénérée, `PROVIDED_DEPENDENCY_OF` pour Maven `provided`, Go 1.27.5.

**Corrections du 2026-12-23T19:55:40Z** ([cadrage-trois-retouches.md](cadrage-trois-retouches.md)) : 1. la version 3.29.0 a 86 exceptions, il en manquait donc une aussi (`Spelling-Provider-LGPL-exception`) ;
2. « aucun corpus n'en porte » est faux pour `provided` : aucune dépendance de projet, mais 544 nœuds dans les arbres de greffons de `maven_e2e`.
