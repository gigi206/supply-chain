# Remplaçant de Hermeto en Go : verdicts des prédictions du prototype

**Écrit** à partir de 2026-12-04T01:02:07Z (`date -u`). **Complété** à partir de 01:19:01Z, puis à 01:32:09Z, après deux relectures du conseiller. Cette relecture a élargi la pièce R à toutes les familles mesurables, rejoué les témoins de la section 6 du cadrage, ajouté le témoin négatif de la pièce E et corrigé l'écriture des licences multiples. Prédictions : [predictions-prototype.md](predictions-prototype.md), commitées avant le code (`57102cea`), non réécrites. Outil : [fermeture/](fermeture/README.md). Journaux : [resultats/](resultats/) (`final-*` : binaire final, rejeu complet).


> **Additif du 2026-12-04T10:37:37Z** : seconde passe dans [verdicts-suite.md](verdicts-suite.md). Plusieurs lignes ci-dessous sont périmées : la pièce E est désormais mesurée pour pip, Bundler, cargo, yarn 1, deb et rpm ; les arêtes sont vérifiées face aux gestionnaires ; xz est lu ; l'outil s'appelle `closure` et son code est en anglais.

## 1. Bilan

- **Tous les types de `fermer.py` sont tenus en Go**, sans dépendance tierce, à une exception écrite : xz.
- **Lecteurs** : égaux à l'oracle sur tout le corpus.
- **Pièce R** : égale à l'oracle sur **toutes les familles de `fermer.py`**. Exceptions : le chemin `.module` de Gradle et les sous-modules git, jamais exécutés (tableau 2).
- **Écrits et essayés sans oracle** : les pièces S et E et le type rpm. rpm est lu (15 verrous) et téléchargé sur trois scénarios (`rpm-1.txt`). Rien ne dit que ces trois-là sont justes au-delà des essais nommés.
- **Oracle vérifié gelé** à 01:29:51Z. Empreinte recalculée selon la recette de `tache/fermer-gomod.yaml` (l. 94) : `2c396824aaef…3147`, égale à celle du gel. Aucun changement sous `fermetures/` depuis le départ de la branche (`32bfd4a7`).

## 2. Couverture par type

« R mesuré » : au moins une fermeture comparée à l'oracle sur trois points : `deps/`, `fermeture.json` octet pour octet, et `bom.json` octet pour octet une fois ôtés les ajouts de S.

| Type | Lecteur face à l'oracle | R face à l'oracle (cas) | S : arêtes, portée, licences | E |
|---|---|---|---|---|
| gomod | égal | mesuré : sample-app, go-oras, go-yq, vendor ggcr et chains | arêtes (`go.mod`) ; licences : aucune déclarée | **construction hors réseau mesurée** |
| npm | égal | mesuré : sample-app, npm-setup-node, npm-cache, npm-chalk, npm-fecha, npm-positif (git) | arêtes, portée, licences | **construction mesurée** (`injecter`) |
| pnpm | égal | mesuré : pnpm-ni, pnpm-defu | arêtes, portée, licences | non couvert |
| yarn 1 | égal | mesuré : trois scénarios `yarn_classic` du corpus | arêtes, portée, licences | `injecter` écrit, non mesuré |
| yarn 4 | égal | mesuré : yarn-traefik, et N-TOFU sans complément | arêtes, portée | non couvert |
| cargo | égal | mesuré : ripgrep, fd, rand, randr, uuid, yazi (git) | arêtes, licences | dossier vendor écrit, non mesuré |
| pip | égal | mesuré : pip-sigstore, pip-certbot, pip-git (roues, git) | portée `build`, licences | variables écrites, non mesuré |
| uv | égal | mesuré : uv-sigstore, uv-docker | arêtes, licences | variables pip, non mesuré |
| bundler | égal | mesuré : arturo, gemspec, kamal, propshaft | arêtes ; licences des gems | variables écrites, non mesuré |
| Maven (maven-lockfile) | égal | mesuré : `maven_e2e` (636 fichiers, 372 refus égaux, sommes Maven) | arêtes, portées `test` et `build`, licences (POM) | `settings.xml` et sommes de confiance écrits, non mesuré |
| generic | égal | mesuré : `generic_e2e`, `generic_e2e_maven`, `generic_file_not_reachable` | aucune arête | non couvert (fichiers sous `deps/`) |
| composer | égal | mesuré : php-composer, php-symfony-demo | arêtes, portée, licences (verrou) | non couvert |
| conan | égal | mesuré : cpp-openvino (recettes contrôlées, sources de `conandata.yml`, complément) | portée `build` | non couvert |
| meson, CMake | égal | mesuré : c-glib, cpp-sfml | aucune arête | non couvert |
| poetry, Pipfile | égal | mesuré : py-poetry, py-pipenv | poetry : arêtes ; les deux : portée, licences | non couvert |
| Gradle | égal | mesuré : java-gradle, avec réglage de dépôts. **Chemin `.module` jamais exécuté** : seul Signal-Android (1,9 Go) l'emploie | aucune arête | non couvert |
| NuGet | égal | mesuré : dotnet-bitwarden (159 paquets « sans signature de dépôt ») | arêtes, licences | `nuget.config` écrit, non mesuré |
| sous-modules git | égal | **jamais exécuté** (`partie_b_fermer.py` ne les ferme pas non plus) | aucune arête | `deballer` mesuré sur les dépôts git, non sur des sous-modules |
| rpm | **sans oracle** (15 verrous lus, 290 entrées) | **essayé sans oracle** : `rpm_e2e` donne 4 fichiers contrôlés sous `deps/rpm/<arch>/<repoid>/`. `rpm_unmatched_checksum` et `rpm_missing_checksum` sont refusés, avec un réglage pour l'hôte | licences de l'en-tête rpm (« Vim and MIT », gardées en nom) ; aucune arête | non couvert |

**Autres chemins exercés** :
- `proposer` sur yarn-traefik : 45 entrées, sortie identique octet pour octet à celle de l'oracle, et égale au complément figé de `reel.py` ;
- `deballer` : témoin N-npm-1 ;
- `vendor/` de Go : 3 refus égaux à l'oracle, sans altération.

**Jamais exécutés** :
- **client HTTP réel** : redirection hors de la liste revue, reprises sur 5xx et 429, refus « trop gros ». Le contrôle d'adresse et le cache ont des tests unitaires ; le client lui-même a servi sur le réseau pour sample-app, les index de PyPI, le registre npm, les dépôts git, la partie B et le corpus ;
- **xz** : refus écrit, sans essai.
- **Lecteurs** : les options `workspaces` et `arbre`, et un `go.work` au-dessus du module, ne sont jamais comparés à l'oracle. Le banc appelle chaque lecteur à la racine du verrou, sans option.
- **`essai_lecteurs.py` et `essai_fermer.py`** ne sont pas rejoués, alors que les prédictions annonçaient le premier.

## 3. Mesures égales à l'oracle

| Mesure | Journal | Résultat |
|---|---|---|
| Lecteurs, 251 verrous de cinq corpus (15 070 entrées) | `final-lecteurs.txt` | **0 écart** (entrées, ordre et refus) |
| Lecteurs, 13 980 textes altérés (60 par verrou, `random.Random(1)`) | `final-lecteurs-alt.txt` | **0 écart** ; 1 168 refus au texte différent, qui ne sont pas des écarts |
| YAML strict, 27 655 textes ; TOML, 800 fichiers ; INI, 38 textes | commit `1c249c88` | **0 écart** |
| Pièce R, 43 fermetures en sept familles : `reel.py` 13, bundler 4, git 7, pip-git 1, vendor 2, partie B légère 9, corpus de Hermeto 7 (generic, Maven, yarn 1) | `final-fermetures.txt` | **43 sur 43**. Seul passage fait avant la correction du tar (Q8) : 10 sur 13, sur les projets de `reel.py` |
| `bom.json` sans aucun ajout de S (7 cas : generic ×3, c-glib, cpp-sfml, java-gradle, pip-certbot) | `cmp` brut | **identique octet pour octet**. Ailleurs, « identique hors ajouts » se lit après retrait des ajouts et réécriture par `json.dumps(indent=1)`, la forme de l'oracle |
| `proposer` (yarn-traefik) | ci-dessus | identique octet pour octet |
| Tests unitaires Go, sur 12 paquets, dont `verrous` | `go test ./...` | tous passent |

Le **cache** du banc est en lecture seule et donné **aux deux côtés**. Il est fait des fichiers que l'oracle avait déjà reçus. Pour la partie B et le corpus, l'oracle télécharge d'abord, puis le Go relit ces fichiers et les contrôle comme des fichiers reçus. Ce qui manque au cache vient du réseau, pour les deux côtés. Conséquence : **les durées de la partie B et du corpus ne comparent rien** (l'oracle télécharge, le Go lit un cache).

## 4. Témoins de la section 6 du cadrage, un par un

| Témoin | État | Mesure |
|---|---|---|
| P-corpus | **en partie** | lecteurs : tout le corpus. Fermetures : les scénarios du corpus seulement pour generic, Maven, yarn 1, cargo (git) et npm (git), pas « chaque scénario » |
| P-Traefik (`8fcaa7cd`, comptes de test2) | **non rejoué tel quel** | yarn-traefik (commit `1267c74a`, celui de `reel.py`) égal à l'oracle ; les comptes de test2 viennent de générateurs, une autre mesure |
| P-sample-app (`4d7cceff`, `a8921a2e`) | **rejoué** | zip `4d7cceff…` et `.mod` `a8921a2e…` retrouvés. Instrument : sha256 et `cmp`, pas `empreintes.py` ni `comparer_fermetures.py` |
| P-consommateurs (05, 06) | **non rejoué** | demande le cluster. Seul analogue : la construction hors réseau de sample-app |
| P-Grype | **non rejoué** | base de Grype absente du poste |
| P-hors-réseau | **rejoué, autre forme** | construction sous `unshare -rn`, espace réseau sans interface : aucune connexion n'est possible. Aucun relevé de connexions n'a été fait |
| N-Go-1 | **rejoué en partie** | zip altéré (octet, puis contenu) et ligne d'archive retirée de `go.sum` : refus égaux. Les « trois réglages » de construction : non rejoués |
| N-Go-2 | **rejoué en partie** | fichier modifié, puis fichier ajouté, dans `vendor/` (tektoncd/chains) : refus égaux. GD3, GD4C et GDP : non rejoués |
| N-Go-3 | **rejoué** | empreinte de tout l'arbre des sources avant et après chaque `fermer` : inchangée |
| N-npm-1 | **rejoué** | `.git.tar` altéré puis déballé : refus des deux côtés, sur le sha256 de `fermeture.json`. Le recalcul des objets a un test unitaire |
| N-npm-2 | **rejoué** | `integrity` fausse d'un caractère : refus égaux |
| N-yarn4 | **non rejoué** | le checksum de yarn 4 n'est pas vérifié à la récupération, ni par l'oracle ni par l'outil : preuve « différée » |
| N-TOFU | **rejoué** | yarn 4 sans complément : 45 refus égaux, aucune empreinte prise au registre |
| N-SBOM | **sans objet** | aucun générateur n'est employé ; sortie en CycloneDX 1.6, jamais en 1.7 |
| N-mutations | **non rejoué** | aucune mutation du code Go |
| E négatif (ajouté) | **rejoué** (`final-temoins-suite-2.txt`) | après `env` et `injecter`, archives **valides au contenu modifié** sous `deps/` (zip refait, tgz recompressé) : la construction sans réseau échoue sur le contrôle contre le verrou, « checksum mismatch » (`go.sum`) puis « EINTEGRITY » (`integrity`). Un premier passage avec des archives seulement corrompues échouait sur leur format, ce qui ne prouvait pas le contrôle |

## 5. Écrit sans oracle (essayé, non prouvé)

| Pièce | Essai | Résultat | Ce qui manque pour conclure |
|---|---|---|---|
| E (gomod, npm) | sample-app construit sans réseau depuis la fermeture Go, avec `env` et `injecter` | binaire `99ddc97c…`, `index.html` `4edbd0c5…`, `marked.umd.js` `aced5612…` : **les empreintes de référence** du banc B | les autres types : réglages écrits, aucune construction mesurée |
| S, arêtes | 36 fermetures, corpus des lecteurs | arêtes pour 11 types (Q9) | aucune référence pour dire qu'une arête est juste |
| S, licences | 36 fermetures | 4 694 licences sur 4 856, dans les 13 projets de `reel.py`, faites d'identifiants de la liste SPDX 3.23 (liste du cache) | aucun avis juridique (brique 13b) |
| S, formats | — | CycloneDX 1.6 identique à l'oracle hors ajouts. `licenses` suit `licenseChoice` (schéma 1.6 du cache) : une expression seule, sinon des noms ; corrigé après relecture, 53 composants concernés. SPDX 2.3 : plusieurs licences donnent `NOASSERTION` et un commentaire | aucun schéma SPDX 2.3 dans le cache, aucun validateur, aucune lecture par un consommateur |

## 6. Verdicts

| N° | Prédiction (résumé) | Verdict | Mesure |
|---|---|---|---|
| Q1 | Bibliothèque standard seule, construction en `GOPROXY=off` | **tenue** | `go.mod` sans `require` ; toutes les constructions en `GOPROXY=off` |
| Q2 | ≥ 95 % des lecteurs égaux à la première mesure complète | **tenue** | 251 sur 251 ; premier passage altéré : 4 633 sur 4 660 (99,4 %) |
| Q3 | Premier écart dû au TOML ou à `quote` | **démentie** | TOML et `quote` : 0 écart. Premiers écarts : `Path.resolve()` sur un lien cassé, itération de Python sur un dictionnaire, `KeyError` de Python |
| Q4 | Port de `yaml_strict` égal sur tous les YAML | **tenue** | 0 écart sur 157 fichiers et leurs altérations |
| Q5 | sample-app : mêmes chemins et sha256 ; `comparer_fermetures.py` sans écart | **tenue, autre instrument** | 3 fichiers identiques, `fermeture.json` identique octet pour octet ; comparé par sha256 et `cmp`, pas par `comparer_fermetures.py` |
| Q6 | Trois témoins refusés pareil, aucun fichier altéré | **tenue** | 6 témoins, plus 7 de la section 6, tous tenus (`final-temoins.txt`, `final-temoins-suite-2.txt`) |
| Q7 | Mêmes composants ; S n'ajoute que `dependencies` et `scope` | **démentie en partie** | composants identiques ; S ajoute aussi `licenses` |
| Q8 | `.git.tar` égal octet pour octet | **démentie à la première mesure** | devmajor et devminor vides chez `tarfile`. Corrigé, puis égal ; le test unitaire garde la valeur de l'oracle |
| Q9 | Arêtes pour npm, pnpm, yarn 1 et 4, cargo, uv, poetry, composer, NuGet, bundler, Maven ; aucune pour pip, generic, rpm, conan ; gomod par `go.mod` | **tenue** | corpus : npm 653, pnpm 26, yarn 6 062, cargo 139, uv 12, poetry 80, composer 780, NuGet 315, bundler 7 756, Maven 1 438, gomod 87 ; pip, generic, rpm, conan : 0 |
| Q10 | `dev` pour npm, pnpm, yarn, composer, poetry, Pipfile ; `build` par requirements-build et conan ; `test` par Maven seul ; rien de deviné | **démentie en partie** | `test` : Maven seul (73). Mais `build` vient aussi de Maven : plugins, extensions, `provided`, `system` (553). « `provided` vaut `build` » est une **lecture de l'outil**, à confirmer |
| Q11 | Licences pour npm, cargo, Python, Maven (POM) ; aucune pour gomod | **tenue** | npm 474/474 et 584/584 ; cargo 54/54 et 88/88 ; Python 205/207 et 1 155/1 157 ; Maven : 156 dans `maven_e2e` ; gomod : 0 |
| Q12 | SPDX 2.3 validé par le schéma s'il est dans le cache | **non vérifiée** | le `spdx.schema.json` du cache est la liste des licences de CycloneDX |

## 7. Choix faits par défaut, à confirmer (questions 2 à 9 de l'état en vigueur)

- **q. 2** : même *résultat* que Hermeto, sans lancer d'outil, comme l'oracle. Seul `/usr/bin/git` est lancé.
- **q. 6** : yarn 4 passe par le registre, avec une preuve « différée ».
- **q. 3** : aucun générateur tiers n'a servi d'oracle.
- **q. 4** : rpm a un lecteur, sans oracle.
- **q. 8** : refus, ou complément relu.
- **q. 9** : rien n'est poussé.
- **injecter** : pour npm, même réécriture que Hermeto (lue dans `resolver.py`, l. 208-209) ; pour yarn 1, réécriture du verrou, choix de l'outil (Hermeto emploie un miroir hors ligne).
- **Maven** : les propriétés des sommes de confiance sont celles déjà mesurées par `hors_reseau_images.py`.

## 8. Limites connues

- xz non lu, à cause de la bibliothèque standard.
- Surrogates isolées dans le JSON : Go les remplace par U+FFFD, Python les garde.
- Unicode 15.0 pour Go, 15.1 pour Python 3.13.
- Le complément est relu entier au chargement : une empreinte illisible refuse le passage, là où l'oracle ne refuse que l'entrée.
- « Plus rapide » n'est pas mesuré. Sur un cache chaud partagé, les durées vont dans les deux sens : yarn-traefik 7,9 s en Go contre 21,3 s, mais pnpm-ni 3,8 s contre 0,7 s, car le Go relit chaque archive pour les licences.
