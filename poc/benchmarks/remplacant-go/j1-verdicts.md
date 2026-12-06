# Remplaçant de Hermeto : verdicts du relevé à sec J1

**Accord** : « Lance J1 » (03/12). **Verdicts rédigés** à partir de 2026-12-03T23:34:40Z (`date -u`). Prédictions : [predictions.md](predictions.md), commitées avant toute mesure (edacf7d7, be51ce4d, 03c0f8ad).

**Ce qui a tourné**, en lecture seule, sans rien installer, construire ni exécuter du corpus :
- [`j1-releve.py`](j1-releve.py), par `python3 -I`, sur le corpus de Hermeto 0.64.0 (archive contrôlée par `corpus.py` en tête, sha256 `b54a4c4f…`) et le code de ses backends ;
- [`j1-biblio.sh`](j1-biblio.sh), par `gh api` : sources des bibliothèques Go à leur étiquette, téléchargées comme texte dans `~/.cache/supply-chain-argo-l3/remplacant-j1/` (hors du dépôt), lues par motifs. Une lecture par motifs dit « lu », jamais « marche ».

**Journaux** (`resultats/`) :

| Journal | Heures (UTC) | Note |
|---|---|---|
| `j1-releve-1.log` | 23:30:03 | **montage faux**, gardé : liens vers les espaces de travail npm et alias pnpm comptés « non atteints » par erreur du script |
| `j1-releve-2.log` | 23:30:45 | **montage faux**, gardé : descripteurs berry `link:` (suffixe `::locator=`) et `patch:` mal liés |
| `j1-releve-3.log` | 23:31:09 | **référence** jusqu'au 06/12 ; hors suivi depuis (voir Licence des journaux) |
| `j1-hermeto-extraits-1.log` | 23:31:34 | corps des contrôles de version de Hermeto (P16) ; hors suivi depuis le 06/12 (voir Licence des journaux) |
| `j1-releve-4.log` | 06/12 21:09:57 | **référence depuis le 06/12** : rejeu de `j1-releve.py` réduit ; lignes 2 à 158 égales à `j1-releve-3`, section Hermeto en fichier:ligne et mot relevé |
| `j1-hermeto-extraits-2.log` | 06/12 21:10:11 | plages lues de `j1-hermeto-extraits-1` (fichier et lignes), sans le code |
| `j1-biblio-1.log` | 23:32:33 | **montage bruité**, gardé : données d'essai `parse_testcase.go` de Trivy lues comme du code |
| `j1-biblio-2.log` | 23:33:12 | **montage en échec**, gardé : arrêt sur un fichier sans motif (`pipefail`) |
| `j1-biblio-3.log` | 23:33:23 à 23:33:34 | **référence** |

Chaque correction du script est annotée dans le script, avec le journal qu'elle corrige.

## Corpus et Hermeto

| N° | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| P1 | — | retirée par l'erratum de 23:16:56Z | sans objet |
| P2 | toute entrée du registre npmjs porte une `integrity` sha512 ; aucune entrée git n'en porte | registre npmjs : 281 avec sha512, **8 sans** (`npm_multiple_packages/third_pkg`) ; git : 6 sans, **4 avec** sha512 ; en plus, 71 entrées d'un autre registre en **sha1** seul (`npm_yarn_registry_lockfile3`) | **démentie** (deux moitiés) |
| P3 | moins de 20 % des entrées portent `license` | 81 sur 441, soit 18,4 % (de 0 % à 93 % selon le verrou) | tenue |
| P4 | au moins un `Gemfile.lock` sans `CHECKSUMS` | 4 sur 6 sans | tenue |
| P5 | le graphe tiré du verrou seul atteint toutes les entrées, dans chaque scénario | npm, pnpm, yarn 1, cargo, uv : 0 non atteinte. **yarn berry** : 7 verrous sur 11 gardent 1 à 3 entrées `patch:` non atteintes : les patchs intégrés de yarn (`~builtin<compat/typescript>`, `<compat/fsevents>`), qu'aucun descripteur du verrou ne nomme, et un patch de `ccto-wo-deps` que ni le verrou ni `resolutions` du `package.json` ne nomment (origine non établie) | **démentie pour berry** ; tenue pour les cinq autres |
| P6 | checksums berry préfixés par une clé de cache (`10c0/`) ; au moins un verrou avec des entrées sans checksum | préfixe seulement dans 2 verrous sur 11 (`10/` pour cacheKey 10, `10c0/` pour cacheKey 10c0) ; les 8 de cacheKey 8 ont un hexadécimal nu. Entrées sans checksum : `workspace`, `link`, `patch`, `portal` | **démentie** sur la première moitié, tenue sur la seconde |
| P7 | plus de lignes `/go.mod` que de lignes de zip | 110 contre 88 sur 21 `go.sum` ; 5 fichiers en ont strictement plus, les autres autant | tenue |
| P8 | par paquet : adresse, empreinte, taille, dépôt ; ni licence ni paquet source | champs `url`, `checksum`, `size`, `repoid`, `name`, `evr` et **`sourcerpm`** ; aucune licence ; 3 entrées sans `checksum`, 1 sans `repoid` ; une section `source` (SRPM) dans `rpm_e2e_modularity` | **démentie** (paquet source présent) ; tenue pour la licence |
| P16a | Hermeto refuse `lockfileVersion` 1 | refus si la version n'est pas 2 ou 3 (`javascript/npm/project.py`, l. 192 à 195) | tenue (lu) |
| P16b | Hermeto accepte une version de verrou que `fermer.py` refuse, pour au moins un type | pnpm : toute version majeure 9 (`pnpm/project.py`, l. 137 et 138) contre `"9.0"` seul (`verrous/javascript.py`, l. 371) ; cargo : aucun contrôle de version chez Hermeto, qui s'en remet à cargo, contre 3 et 4 (`verrous/autres.py`, l. 82). npm et uv : mêmes versions. yarn : Hermeto contrôle la version de yarn (3 à 4, `yarn/main.py`, l. 275), pas celle du verrou | tenue (lu, aucun verrou essayé) |
| P17 | npm : marques `dev`, `optional`, `devOptional` ; ni build ni test | `dev` 114, `optional` 5, `peer` 3, `devOptional` 0 ; aucune autre marque | tenue |
| P18 | pnpm : `importers` séparés ; pas de portée par paquet indirect | `importers` : `dependencies`, `devDependencies`, `optionalDependencies` ; snapshots : `dependencies` et `optional` (1 cas) ; packages : sans portée | tenue |
| P19 | yarn : aucune marque de développement | v1 : `version`, `resolved`, `integrity`, `uid`, `dependencies` ; berry : `dependenciesMeta` et `peerDependenciesMeta` (optionnel), aucune marque de développement | tenue |
| P20 | `Cargo.lock` : aucune sorte de dépendance | champs `name`, `version`, `source`, `checksum`, `dependencies` | tenue |
| P21 | `uv.lock` : groupes et extras écrits ; dépendances de construction absentes | aucun groupe ni extra dans les 3 verrous ; mais aucun des 3 `pyproject.toml` n'en déclare (0 ligne). Dépendances de construction : hors de `uv.lock` (`uv_e2e` a un `requirements-build.txt`) | **non tranchée** : le corpus n'exerce pas les groupes |
| P22 | `Gemfile.lock` : aucun groupe | 0 ligne contenant « group » dans les 6 ; le `Gemfile` n'est pas lu | tenue pour le verrou |
| P23 | `go.mod` et `go.sum` : aucune distinction build, test, exécution | seuls `// indirect` (36) et `toolchain` (2) | tenue |
| P24 | maven-lockfile : une portée par dépendance | 1 190 artefacts sur 2 355 portent `scope` : `compile` 325, `runtime` 248, `test` 73, `provided` 544 ; les autres sont BOM, parents, greffons | tenue |
| P25 | `requirements.txt` sans portée ; Hermeto lit la construction dans un fichier à part | options rencontrées : `--hash` (716) et `--index-url` (1) ; les autres comptes du journal sont des morceaux de noms de paquets pris par le motif. Hermeto : `requirements-build.txt` (`pip/main.py`, l. 72 et 584) | tenue |

## Bibliothèques

| N° | Prédiction | Mesuré (lu) | Verdict |
|---|---|---|---|
| P9 | x/mod a `modfile` et `module`, rien qui exporte MVS | paquets : `gosumcheck`, `modfile`, `module`, `semver`, `sumdb` (`dirhash`, `note`, `storage`, `tlog`), `zip` ; 0 dossier ni paquet `mvs` | tenue |
| P10 | x/mod au plus 2 `require` ; cyclonedx-go au plus 5 | x/mod : 1 ; cyclonedx-go : 4 directs **et 5 indirects** | **démentie** pour cyclonedx-go (9 lignes `require`) ; tenue pour x/mod |
| P11 | les lecteurs de Trivy (npm, pnpm, yarn, cargo, uv) rendent des arêtes | `DependsOn` rendu par les cinq (npm l. 212, pnpm l. 212, yarn l. 140, cargo l. 121 à 123, uv l. 202 à 204) | tenue |
| P12 | au plus 2 sur 5 rendent l'empreinte du verrou | aucun motif d'empreinte dans les cinq lecteurs ; le type `Package` a pourtant `Digest` et `Digests` | tenue (0 sur 5) |
| P13 | scalibr : empreinte ou arêtes pour au plus la moitié des types | empreinte : `requirements` seul (`--hash`, en métadonnée) ; arêtes : le type `Package` a `ParentIDs`, qu'aucun des 10 extracteurs lus ne remplit ; `generic` sans extracteur | tenue (1 sur 12) |
| P14 | Trivy, Syft et scalibr ont chacun plus de 80 `require` directs | Trivy 126 (+349 indirects), Syft 99 (+240), **scalibr 76** (+109) | **démentie** (scalibr) |
| P15 | aucun ne range ses lecteurs dans un module à part | aucun `go.mod` sous les dossiers des lecteurs ; ceux de Syft sont `.make/` et des données d'essai | tenue |

**Bilan des prédictions** : 25 rendues (P2 à P15, P16a et P16b, P17 à P25 ; P1 retirée). Tenues : 18. Démenties : 6 (P2, P5 pour berry, P6, P8, P10 pour cyclonedx-go, P14). Non tranchée : 1 (P21). P16a et P16b sont tenues à la lecture du code seulement.

## Ce que J1 établit pour la règle de choix du langage

La règle proposée (additif du cadrage, 23:25:15Z) : Go si un lecteur existant rend, sans tirer tout son module, l'empreinte, les arêtes et la portée pour au moins N types.

| Critère | Trivy v0.77.0 | osv-scalibr v0.5.4 | Syft v1.57.2 |
|---|---|---|---|
| Empreinte du verrou | 0 sur 5 lecteurs lus | 1 sur 10 extracteurs lus (`--hash` de pip) | non lu |
| Arêtes | 5 sur 5 | 0 sur 10 | non lu |
| Portée | `Dev` (booléen) et direct/indirect ; npm, pnpm, uv | `DepGroups` : npm, pnpm (`dev`), Maven (portée du POM) | non lu |
| Sans tirer tout le module | non : aucun module à part (P15) ; 126 directs, 349 indirects | non : 76 directs, 109 indirects | non : 99 directs, 240 indirects |

**Sur ces lectures, aucun des deux lecteurs relus ne remplit la règle**, quel que soit N ≥ 1 : aucun ne rend à la fois empreinte, arêtes et portée pour un même type, et aucun ne s'importe sans son module entier. Syft n'est pas lu (N). C'est une lecture par motifs, non un essai : un champ rempli ailleurs, hors des fichiers lus, n'est pas vu.

**Ce que J1 établit pour la portée**, sur le corpus :
- **Le verrou suffit** pour npm (développement, optionnel, pair), pnpm (dépendances directes de chaque `importer`) et Maven (portée par artefact, `test` compris).
- **Le verrou ne suffit pas** pour yarn 1 et berry, cargo, bundler, Go et pip : la portée est dans le manifeste (`package.json`, `Cargo.toml`, `Gemfile`), dans le graphe des paquets (Go), ou dans des fichiers séparés (`requirements-build.txt`). Pour bundler, le `Gemfile` est du code Ruby : le lire, c'est la classe 4.
- **Build et test** ne sont distingués que par Maven (`test`, `provided`) ; ailleurs, au mieux « développement ».
- **uv** : non tranché, le corpus n'a aucun groupe.

**Effets sur le cadrage** (à reporter, non reportés ici) :
- P2 : 8 entrées du registre sans `integrity` et 71 en sha1 seul dans le corpus. Un outil strict les refuse, ou demande un complément relu : c'est la contrainte B du cadrage, confirmée sur les verrous de Hermeto lui-même.
- P5 : pour yarn berry, le graphe tiré du verrou demande les règles de yarn (patchs intégrés). Le repli « depuis le verrou » de la section 4 n'est pas complet pour berry sans elles.
- P8 : `sourcerpm` est dans le verrou rpm : le PURL `upstream=` s'écrit sans autre source.

**Bornes** : un seul corpus (scénarios d'intégration de Hermeto, petits) ; lecture par motifs des bibliothèques, sur les fichiers des dossiers nommés seulement ; aucun lecteur exécuté ; Syft non lu.

**Aucune recommandation** : les verdicts vont au conseiller, puis au propriétaire.

## Erratum du 2026-12-03T23:39:27Z, sur relecture du conseiller

**Contrôles refaits** (journaux ajoutés) :

| Journal | Heures (UTC) | Objet |
|---|---|---|
| `j1-controles-1.log` | 23:38:18 | [`j1-controles.py`](j1-controles.py) : `package.json` de `yarn_e2e` lu en entier ; `resolved` des entrées npm de P2 |
| `j1-biblio-4.log` | 23:38:37 à 23:39:04 | taille de chaque fichier lu, motifs élargis (`DepGroup`, `Groups`, `ParentIDs`, relations, `Requires`), Syft lu **sans prédiction** |

Montages faux ou incomplets gardés : `j1-releve-1`, `j1-releve-2` (hors suivi depuis le 06/12, dans l'historique à `a7e669a2`), `j1-biblio-1`, `j1-biblio-2` ; `j1-biblio-3` est complété par `j1-biblio-4`.

**Corrections** :
- **P5, `ccto-wo-deps`** : « origine non établie » était faux. La sortie lue avant était coupée à 700 caractères. Le patch est nommé par `resolutions` du `package.json` (l. 32). Les entrées berry non atteintes demandent donc deux règles de yarn hors du verrou : les patchs intégrés (`~builtin<compat/…>`) et `resolutions` du `package.json`. P5 reste démentie pour berry.
- **P5, borne** : la liaison berry du journal 3 a un repli par préfixe de descripteur, qui peut atteindre une entrée à tort. Les comptes « 0 non atteinte » de berry sont des bornes basses de ce qui manque.
- **P2, contrôlé** : les 4 entrées « git avec sha512 » sont des dépendances `git+ssh` qui portent une `integrity` (`npm_aliased_deps`, `npm_multiple_dep_versions` deux fois, `npm_smoketest_lockfile3`) ; les 8 entrées du registre sans `integrity` sont celles de `third_pkg` (chai et ses dépendances, sax). Verdict inchangé : démentie.
- **scalibr** : tous les fichiers ont été récupérés (2 040 à 14 063 octets). Avec les motifs élargis :
  - groupes : npm, pnpm (`dev`), uv (extras, `optional-dependencies`), Maven (portée du POM) ;
  - empreinte : `requirements` seul ;
  - arêtes : `ParentIDs` n'est rempli par aucun des fichiers lus ;
  - gomod, cargolock, gemfilelock et rpm : aucun motif.

  P13 reste tenue.
- **« Sans tirer tout le module : non »** était une déduction fausse. En Go, importer un paquet ne compile que les paquets qu'il importe, de proche en proche ; le nombre de `require` du `go.mod` ne mesure pas ce coût. P14 et P15 gardent leurs verdicts, mais la ligne du tableau devient **N** : la fermeture des `import` des lecteurs n'est pas lue.
- **« La portée est dans le manifeste »** : J1 établit son **absence du verrou** pour yarn 1 et berry, cargo, bundler, Go et pip. Où elle se trouve n'est pas lu : aucun manifeste ni `.crate` n'a été ouvert.
- **« Build et test ne sont distingués que par Maven »** : Maven distingue `test` ; `provided` n'est pas une portée de construction. La construction n'apparaît que par le fichier à part de pip (`requirements-build.txt`).

**Tableau corrigé** (Syft ajouté, lu par motifs ; `fermer.py` ajouté, lu dans son code) :

| Critère | `fermer.py` (Python, gelé) | Trivy v0.77.0 | osv-scalibr v0.5.4 | Syft v1.57.2 (sans prédiction) |
|---|---|---|---|---|
| Récupère et **contrôle** chaque fichier contre le verrou (moitié R) | **oui**, 19 lecteurs, 177 refus tenus | non : lecteur seul | non : lecteur seul | non : lecteur seul |
| Empreinte du verrou lue | oui, tous ses types | 0 sur 5 | 1 sur 10 (`--hash` de pip) | npm, pnpm, yarn (`integrity`, `checksum`), Go (h1), uv (`hash`), pip (`hashes`) ; cargo, bundler : aucun motif |
| Arêtes | **aucune** au SBOM (l. 1293 à 1351) | 5 sur 5 | 0 sur 10 | npm, pnpm, yarn, cargo (`Requires`), Go (relations), Python (`Requires`) ; bundler : aucun motif |
| Portée | `cdx:npm:package:development` seule (l. 1270) | `Dev` : npm, pnpm, uv | `DepGroups` : npm, pnpm, uv, Maven | `Dev` : npm, pnpm, yarn (par `package.json`), uv |
| Build et test distingués | non | non | Maven (`test`) par le POM | non |
| Coût d'import | sans objet | N | N | N |

**Ce que J1 montre, corrigé** :
- **L'existant Python tient la moitié R** (récupérer et contrôler) et rien de la moitié S : aucune arête.
- **L'existant Go tient une partie de la moitié S** : des arêtes et une marque de développement, pour 5 types chez Trivy, davantage chez Syft (lu par motifs). Aucun ne récupère ni ne contrôle.
- **Personne ne tient build et test**, sauf la portée `test` de Maven.
- **La règle de choix de l'additif de 23:25:15Z ne départage pas** telle qu'écrite : elle met l'empreinte au rang des arêtes, alors que l'empreinte est la pièce la moins chère (déjà écrite dans `fermer.py`), et c'est elle seule qui écarte Trivy. Elle n'est pas close : Syft n'a ni prédiction ni essai, et le coût d'import est N.
- **Syft 1.38.0 est en service** (scan), avec des limites mesurées : instable sur yarn 2+, 31 paquets manquants sur Traefik, dépendances de développement écartées par défaut, `go list` lancé si go est dans le `PATH` (README des fermetures, l. 2715 à 2719).

**Effets reportés au cadrage** : additif du cadrage de la même heure.

**Licence des journaux** : `j1-hermeto-extraits-1.log` et la section Hermeto de `j1-releve-*.log` recopient des lignes du code de Hermeto (GPL-3.0-only), comme les journaux `hermeto-releve-*` des fermetures, déjà poussés. Les journaux `j1-biblio-*` recopient des lignes de Trivy, scalibr et Syft (Apache-2.0). À trancher par le propriétaire avant toute poussée de cette branche.

*Additif du 2026-12-06T21:09:10Z* : tranché par le propriétaire, « Réduire » à la pointe et « Laisser l'historique »
(voir l'additif de même heure de [etat-en-vigueur.md](etat-en-vigueur.md)). Fait :
- `j1-releve.py` n'écrit plus, pour Hermeto, que `fichier:ligne: motif '<mot relevé>'` ; rejoué en `j1-releve-4.log`
  (21:09:57Z-21:09:58Z, code 0) : lignes 2 à 158 égales à `j1-releve-3`, mêmes 291 couples fichier:ligne dans la section Hermeto ;
  aucune des 4 716 lignes de 50 caractères ou plus du code Python de Hermeto n'y figure (`grep -F -f`) ;
- `j1-hermeto-extraits-2.log` garde les trois plages lues (fichier, lignes) de `j1-hermeto-extraits-1`, sans le code ;
- `j1-hermeto-extraits-1.log` et `j1-releve-1` à `3` sortent du suivi git ; copie hors git, sommes contrôlées, dans
  `~/.cache/supply-chain-argo-l3/remplacant-go/j1-gpl/` (fichier `SHA256SUMS`). Ils restent dans l'historique (`a7e669a2`).
- Même mesure sur les fichiers suivis de `remplacant-go` : plus aucune ligne recopiée du code de Hermeto (une seule ligne commune,
  l'espace de noms XML des réglages Maven dans `managers.go`, qui n'est pas du code de Hermeto) ; aucun fichier égal à un
  fichier de `tests/` de Hermeto (sha256).
  Mesure faite sur les lignes de 50 caractères ou plus de `hermeto/**/*.py`, sur les fichiers suivis de `remplacant-go` et ceux
  que la branche change hors de ce dossier (ADR 0009, `mise.toml`, `mise.lock`) : aucune. La section Hermeto de `j1-releve-4` ne
  garde que des mots-clés (le plus long : `requirements-build`).
- Les journaux `j1-biblio-*` (lignes de Trivy, scalibr et Syft, Apache-2.0) n'étaient pas dans la question posée : inchangés.
