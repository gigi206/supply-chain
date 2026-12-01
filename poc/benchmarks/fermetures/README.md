# Fermetures et SBOM : se passer de Hermeto

**Demande du propriétaire (24/11/2026)** : remplacer Hermeto après Conforma, « gérer tous les langages : php, ruby, python, c, c++, java, go, rust, etc », « et le sbom sera géré comment ? », et « il faudra comparer notre sbom par rapport à celui généré par conforma ». Cette dernière phrase est lue comme « celui de **Hermeto** » : Conforma ne produit pas de SBOM, il juge. Branche `claude/argo-l3`, hors de la plateforme en service.

## Cadre (écrit avant toute mesure, 25/11/2026)

**But** : dire ce qu'il faudrait pour se passer de Hermeto, et ce que vaut notre SBOM face au sien. Ce banc prouve ou réfute une faisabilité ; il ne recommande pas d'adopter.

**Ce que cela rouvrirait, sans rien rouvrir ici** : B3 et B4 ([docs/01](../../../docs/01-exigences.md)), la référence de la grille B (ADR 0000), l'ADR 0007, D6 de l'ADR 0008. Les tâches signées de la 03, de la 06 et de la 08 ne sont pas touchées.

**État en service, relevé** :
- Hermeto 0.64.0 y prefetche Go (03) et npm (06). Son `bom.json` **n'est pas publié** : `publier-fermeture` n'en journalise que l'empreinte.
- Le SBOM du scan vient de Syft 1.38.0, sur la source et sur l'image (D1 a de la 07a), fusionnés, puis **effacé** après le scan.
- Le SBOM de Hermeto n'a pas de champ `hashes` : son modèle de composant refuse tout champ non prévu (`extra="forbid"`, [`sbom.py` au tag](https://github.com/hermetoproject/hermeto/blob/0.64.0/hermeto/core/models/sbom.py)). Des empreintes n'apparaissent qu'en qualificatif de PURL, pour certains gestionnaires.
- Hermeto lance lui-même `go`, `cargo vendor`, `yarn` et un script Ruby qui charge Bundler (lu au tag : `run_cmd` et `run_yarn_cmd`) ; il neutralise avant cela la configuration du projet (`.cargo/config.toml`, `.bundle/`). Pour npm, pnpm, pip, uv, maven et les gems, il lit le verrou et télécharge lui-même. Il avertit et continue quand un gem n'a pas d'empreinte dans le verrou (`_verify_checksums` de `bundler/main.py`).

**Deux parties** (conseiller, 25/11/2026) :
- **A. Parité** : Go, npm, pnpm, yarn, pip, uv, bundler, cargo, maven, fichiers divers. L'oracle est Hermeto.
- **B. Au-delà** : PHP, C, C++ (et tout langage hors de Hermeto). **Il n'y a pas de SBOM de Hermeto à comparer.** L'oracle devient le verrou, la construction hors réseau et l'altération.

rpm et deb sont hors périmètre : la plateforme les traite déjà sans Hermeto (05 et 06). *(Révisé le 27/11 : le propriétaire exige deb et rpm, en image et en construction ; voir « Décision du propriétaire : deb et rpm, image et construction ».)*

**Corpus** ([`corpus.py`](corpus.py)) : les scénarios d'intégration de Hermeto au tag 0.64.0 (archive contrôlée par sha256, lue dans le cache, jamais copiée ici : GPL-3.0). 103 scénarios : 68 avec un SBOM attendu, dont 9 rpm exclus, et 35 sans (refus attendus, ou réussite sans SBOM contrôlé). Les SBOM attendus sont ceux que la CI de Hermeto compare à sa sortie, à l'ordre près (`fetch_deps_and_check_output`) ; Hermeto n'est donc pas relancé pour la partie SBOM. Son code n'est ni exécuté, ni porté.

**Comparateur** ([`comparer.py`](comparer.py)), figé avant la mesure : clé (type, nom, version), une variante par commit git ; catégories LOCAL, PAQUET (Go), RPM, DEP ; verdicts éliminatoires `ABSENT`, `DESACCORD`, `HERMETO_SEULE`, sauf motif écrit ; `EN_PLUS`, `NOTRE_SEULE` et `PROPRIETE` comptés et à expliquer. Éprouvé par [`mutations_comparateur.py`](mutations_comparateur.py) : 16 838 altérations, une à la fois, 0 non vue ; **0 paquet Go orphelin**, donc chaque paquet Go listé par Hermeto appartient à un module présent ou à la bibliothèque standard.

**Classes éliminatoires de tout le banc** :
1. composant de Hermeto absent chez nous sans motif écrit ;
2. fichier de la fermeture sans composant ;
3. source hors verrou acceptée (empreinte absente ou fausse, dépôt ou hôte non prévu) ;
4. code ou configuration du projet exécuté pendant le prefetch.

La classe 4 départage « outil natif » et « lecteur de verrou maison », par un cas hostile par écosystème joué aussi sur Hermeto.

**Ordre** : SBOM d'abord (candidat le moins cher : Syft, déjà en service), lecteurs de verrou seulement là où il échoue, puis fermeture Go de bout en bout (arbre comparé à celui de Hermeto, construction hors réseau, altérations), puis les autres écosystèmes déjà outillés sur le poste (npm, pip, cargo). Rien n'est installé dans ce jalon.

**Piste mise de côté** : un proxy enregistreur commun à tous les langages. BuildKit en a un depuis v0.31.0 ([`docs/proxy.md`](https://github.com/moby/buildkit/blob/v0.35.1/docs/proxy.md) : il capte les GET dans la provenance et applique une politique de sources ; avis GHSA-2f5p-x9ph-g97x corrigé en v0.33.1). Il enregistre ce qui a été demandé et ne prouve pas qu'un verrou l'épinglait ; il ne rejoue rien. Rôle possible plus tard : témoin de complétude, ou générateur d'un verrou « URL + sha256 » pour C et C++.

## Prédictions, candidat Syft (commitées avant le premier passage)

Syft 1.38.0, sans réseau ([`syft_source.py`](syft_source.py)), portées `entier` (comme en service) et `chemin` (mêmes chemins et types que Hermeto). 59 scénarios (« 60 » et « 8 rpm » dans le commit des prédictions : mauvais compte, corrigé).

- **F1 (cargo)** : 0 `ABSENT` sur les crates du registre, empreintes en accord ; les dépendances git sont trouvées, leur commit aussi. Confiance haute pour le registre, moyenne pour git.
- **F2 (npm, verrous v2 et v3)** : 0 `ABSENT` sur les paquets du registre. Les alias sont nommés par l'alias et non par le vrai paquet : `ABSENT` sur `npm_aliased_deps`. Confiance moyenne.
- **F3 (bundler)** : les 51 à 55 gems sont trouvés, sans empreinte (Hermeto n'en met pas dans son SBOM). Confiance moyenne.
- **F4 (Go)** : en portée `chemin`, 0 `ABSENT` quand les versions de `go.mod` sont celles retenues ; `EN_PLUS` fréquents (modules requis mais non importés). Les remplacements et les espaces de travail donnent des `ABSENT`. Confiance moyenne.
- **F5 (pip, uv)** : les `nom==version` sont trouvés ; les URL directes (`tomli @ https://…`) sont `ABSENT`. Confiance moyenne. Les dépendances Rust de `pip_e2e_rust_extensions` (430 crates, lues dans les sdists) sont toutes `ABSENT`. Confiance haute.
- **F6 (yarn, pnpm)** : paquets du registre trouvés ; `pnpm` outil (`pkg:generic`) `ABSENT` ; commits git `HERMETO_SEULE` en partie. Confiance moyenne.
- **F7 (maven)** : presque tout `ABSENT` (636 composants) : Syft ne lit pas le `lockfile.json` de maven-lockfile. Confiance haute.
- **F8 (fichiers divers)** : tout `ABSENT` : `artifacts.lock.yaml` n'est pas un verrou connu de Syft. Confiance haute.
- **F9 (empreintes)** : `NOTRE_SEULE` > 0 pour npm, cargo et Go (Syft lit `integrity`, `checksum`, `h1`) là où Hermeto n'a pas d'empreinte ; `DESACCORD` = 0 partout. Confiance moyenne.
- **F10** : en portée `entier`, plus d'`EN_PLUS` et pas moins d'`ABSENT` qu'en portée `chemin`, sauf pour les fichiers de construction de pip. Confiance moyenne.
- **F11** : Syft seul ne suffit pas (au moins un `ABSENT` sans motif dans pip, maven et les fichiers divers), et suffit pour cargo. Confiance haute.

## Résultats, candidat Syft (25/11/2026, 14:03 à 14:06 UTC)

Premier passage [arrêté](resultats/syft-chemin-1-arrete.log) au premier scénario à sous-module (arbre non assemblé ; corrigé). Deuxième ([`syft-chemin-2`](resultats/syft-chemin-2.log)) : 125 `DESACCORD`, tous dus à mon lecteur (le sha1 d'une URL yarn 1 lu comme un commit ; corrigé). Passages retenus :

| Portée | Scénarios en écart | `IDENTIQUE` | `ABSENT` | `HERMETO_SEULE` | `DESACCORD` | `NOTRE_SEULE` |
|---|---|---|---|---|---|---|
| [`chemin`](resultats/syft-chemin-3.log) (défauts de Syft) | 26 sur 59 | 1182 | 1230 | 12 | 0 | 312 |
| [`dev`](resultats/syft-dev-1.log) | 23 sur 59 | 1236 | 1176 | 12 | 0 | 315 |
| [`entier`](resultats/syft-entier-1.log) (comme en service) | 26 sur 59 | 1213 | 1199 | 13 | 0 | 340 |

Sur les 1176 `ABSENT` de la portée `dev`, 635 viennent de maven et 431 des crates cachées dans des sdists Python ; les 110 autres touchent yarn, Go (espaces de travail), pnpm, pip, fichiers divers et bundler.

**Constat, à signaler : Syft 1.38.0 n'est pas stable sur yarn 2+.** Huit passages sur le même `yarn.lock` donnent huit listes différentes ([journal](resultats/syft-stabilite-1.log)) : 136 paquets à chaque fois, alors que le verrou en a 139 du registre, dont 14 noms à plusieurs versions. Il garde une version par nom, pas toujours la même. Les CVE de la version perdue ne sont donc pas vues. Stable sur cargo, npm, pnpm et yarn 1 (8 passages identiques). En service, seul npm est utilisé : pas touché aujourd'hui.

**Autres constats** :
- **Dépendances de développement** : Syft écarte par défaut celles de JavaScript (49 absentes sur `npm_bundled_lockfile3`). Or ce sont elles qui construisent l'interface : elles sont dans la fermeture. En service, `scanner.sh` ne les demande pas.
- **Go** : Syft 1.38.0 appelle `go list` (`packages.Load`) quand un `go` est dans le PATH ; sans `go`, il lit `go.mod`. Le SBOM dépend donc de l'environnement. Banc fait sans `go`.
- **Empreintes** : là où les deux en ont, elles sont toutes égales. Syft en a 312 à 340 que Hermeto n'a pas (`integrity`, `h1`) ; il n'en a aucune pour pip, uv, pnpm, yarn 2+ et bundler.

| Prédiction | Verdict |
|---|---|
| F1 cargo | **Tenue** |
| F2 npm | **Non tenue** : 0 absent du registre seulement avec les dépendances de développement ; l'alias, lui, est bien nommé |
| F3 bundler | **En partie** : gems trouvés, mais variantes par plateforme nommées autrement (6 en plus), commit git perdu |
| F4 Go | **En partie** : peu d'`EN_PLUS` ; espaces de travail et vendoring vide manqués, comme prévu |
| F5 pip, uv | **Tenue** |
| F6 yarn, pnpm | **En partie** : l'instabilité sur yarn n'était pas prédite |
| F7 maven, F8 fichiers divers | **Tenues** |
| F9 empreintes | **Tenue** |
| F10 portées | **Non tenue** : la portée `entier` a moins d'`ABSENT` (1199 contre 1230) |
| F11 | **Tenue** |

**Suite** : des lecteurs de verrou à nous pour tous les formats de la partie A. Syft reste le second avis (il confirme cargo et npm), et le seul disponible pour une partie de B.

## Candidat 2 : nos lecteurs de verrou, prédictions (avant le premier passage)

[`verrous/`](verrous) : un lecteur par format (npm 2 et 3, yarn 1, yarn 2 et suivants, pnpm 9, pip, uv, bundler, cargo, Go, maven-lockfile, fichiers divers), Python, bibliothèque standard seule, sans réseau ni commande. Tout ce qui n'est pas prévu est refusé. Le YAML est lu par un lecteur strict à nous ([`yaml_strict.py`](verrous/yaml_strict.py)), éprouvé face à PyYAML ([journal](resultats/yaml-strict-1.log)) : 131 fichiers du corpus égaux, 4 refusés (blocs `|2` et `|+` des sorties de Hermeto, hors de nos entrées), 12 769 altérations, 0 acceptée avec une valeur différente. Deux scénarios mal lus par `corpus.py` sont corrigés (`legacy_…` réutilise les sources de cargo, `pip_binary_exclusions` n'est pas dans un `pytest.param`) : Syft y était jugé à tort.

- **V1** : cargo, npm, fichiers divers, maven, yarn 1, pip, uv, bundler, pnpm : 0 `ABSENT`, sauf les noms réels d'archives par URL (`npm-without-deps`, connu seulement après téléchargement) et les crates cachées dans des sdists Python. Confiance moyenne ; j'attends quelques formes non prévues, donc des `REFUS`.
- **V2** : yarn 2 et suivants, espaces de travail choisis compris : 0 `ABSENT` hors ces mêmes noms. Confiance moyenne.
- **V3** : Go : `ABSENT` sur les espaces de travail et les vendorings incomplets, parce que Hermeto suit `go list` et que nous lisons `go.sum` ; `EN_PLUS` sur les modules de `go.sum` non utilisés. Confiance haute.
- **V4** : `DESACCORD` = 0 partout ; `HERMETO_SEULE` = 0. Confiance haute.
- **V5** : dans les 35 cas sans SBOM (hors rpm), nous refusons ou demandons un complément partout où Hermeto refuse pour une raison visible dans le verrou (fichier absent, git sans commit, protocole interdit) ; pas quand il faut télécharger (empreinte fausse, fichier inaccessible) ou lancer l'outil (vendoring faux, verrou à mettre à jour). Confiance moyenne.

## Résultats, lecteurs de verrou (25/11/2026)

Premier passage ([`lecteurs-1`](resultats/lecteurs-1.log), 14:15:44 UTC) : 48 scénarios sans écart éliminatoire sur 59, 6 en écart, 5 refus. Corrections ([`lecteurs-2`](resultats/lecteurs-2.log), [`-3`](resultats/lecteurs-3.log), [`-4`](resultats/lecteurs-4-arrete.log) arrêté par une erreur du banc) : liens suivis dans l'arbre (comme Hermeto), chemins de remplacement de Go relatifs à leur `go.mod`, `link:` de yarn 1, paquets embarqués de npm, archives locales nommées par leur `package.json`, verrou comparé à `package.json` (npm, yarn, pnpm), `vendor/modules.txt` comparé à `go.mod`. Deux scénarios retirés de l'oracle : leur `bom.json` n'est pas comparé par la CI de Hermeto (`check_output=False`), et l'un est périmé. Comparateur : un composant local du candidat n'est plus `EN_PLUS` ; mutations rejouées, [16 028 altérations, 0 non vue](resultats/mutations-comparateur-2.log).

Passage retenu ([`lecteurs-5`](resultats/lecteurs-5.log)), 57 scénarios :

| | Nombre |
|---|---|
| Aucun écart éliminatoire | **50** |
| Écart motivé ([`motifs.py`](motifs.py)) | 5 |
| Refus plus strict que Hermeto (il ne les accepte qu'en mode permissif) | 2 |
| **Écart éliminatoire sans motif** | **0** |
| Dépendances identiques | 1882 |
| `ABSENT` motivés | 438 : 430 crates cachées dans des archives source Python, 5 modules Go non vendorés, 3 noms réels écrits dans une archive d'URL |
| `DESACCORD`, `HERMETO_SEULE` | 0 et 0 |
| Empreintes en accord | 256 |
| **Empreintes que Hermeto n'a pas dans son SBOM** (`NOTRE_SEULE`) | **1512** |
| Composants sans empreinte chez les deux | 114 |
| En plus chez nous | 8 (5 modules de `go.sum`, 3 noms d'alias des mêmes archives d'URL) |

**Refus attendus** (34 scénarios sans SBOM, hors rpm) : Hermeto en refuse 21. Nous en refusons 13 sur le verrou seul et demandons un complément pour 1 ; les 7 autres ne se voient qu'au téléchargement (empreinte fausse, fichier inaccessible, pas d'archive source, crates incohérentes), sauf `yarn_git_resolve_strict`, refus de principe de Hermeto que nous n'avons pas repris (une dépendance git épinglée par commit est acceptée). À l'inverse, nous refusons `cargo_missing_lockfile_permissive_mode`, où Hermeto fabrique le verrou lui-même.

**Ce que Hermeto accepte sans vérifier et que nous marquons « à compléter »** (122 entrées du corpus) : gems sans `CHECKSUMS` (49 dans `bundler_e2e_missing_gemspec` : Hermeto avertit et ne le note pas dans son SBOM), archive d'URL sans `integrity` (`semver` de `pnpm_e2e_v10`, non signalée), `requirements.txt` sans `--hash`, modules Go sans empreinte.

| Prédiction | Verdict |
|---|---|
| V1 | **Tenue au passage retenu**, pas au premier : 5 refus par formes non prévues (annoncés), et crates cachées comme prévu |
| V2 yarn 2+ | **Tenue** |
| V3 Go | **En partie** : espaces de travail trouvés ; 5 `ABSENT` motivés par le vendoring |
| V4 | **Tenue** : 0 et 0 (le `HERMETO_SEULE` du premier passage venait d'un `bom.json` périmé) |
| V5 | **Tenue** |

**Réserve principale** : ces lecteurs ont été mis au point en regardant le corpus. Ils lui sont ajustés ; il faut des verrous qu'ils n'ont jamais vus.

## Téléchargement et vrais projets, prédictions (avant le premier passage)

[`fermer.py`](fermer.py) : télécharge d'après les verrous, vérifie avant d'écrire, écrit un SBOM CycloneDX 1.6 dont chaque composant téléchargé porte le sha256 du fichier reçu. https et liste d'hôtes revue, redirections comprises ; une entrée sans empreinte est refusée, sauf complément relu. Pour pip, l'index ne sert qu'à trouver quel fichier porte une empreinte du verrou. Pour Go, les archives et les `go.mod` de `go.sum`, vérifiés par leur `h1` recalculé, sans lancer `go`. Les crates cachées dans des archives source Python sont lues après coup.

[`reel.py`](reel.py) : 12 vrais projets à un commit fixé, jamais vus par les lecteurs, vrai Hermeto 0.64.0 d'un côté, `fermer.py` de l'autre. Les fichiers sont comparés par leur contenu. [`inedits.py`](inedits.py) : 4 grands verrous (bundler, yarn) face à une extraction indépendante et à Syft, sans télécharger.

- **R1** (SBOM) : npm, pnpm, cargo, uv, pip à empreintes : 0 écart éliminatoire. Go : 0 `ABSENT`, des `EN_PLUS` (modules de `go.sum` inutilisés). Confiance moyenne ; j'attends au moins un `REFUS` pour une forme non prévue.
- **R2** (fichiers) : toutes les archives de Hermeto (npm, pip, uv, pnpm, `.zip` et `.mod` de Go, fichiers des crates) sont chez nous, au même contenu. Confiance moyenne.
- **R3** : aucune empreinte fausse ; un refus de pip si un paquet n'a pas d'archive source (Hermeto refuse aussi). Confiance haute.
- **R4** : nous ne sommes pas plus lents que Hermeto. Confiance moyenne.
- **R5** (verrous inédits) : 0 absent chez nous face à l'extraction indépendante ; Syft en manque sur yarn 2+ (Traefik). Confiance moyenne.

## Partie B, prédictions (avant le premier passage ; écrites pendant le passage des vrais projets)

[`verrous/au_dela.py`](verrous/au_dela.py), [`partie_b.py`](partie_b.py) : 14 vrais verrous (PHP, conan, meson, CMake, sous-modules, poetry, Pipfile, Gradle, NuGet), face à une extraction indépendante et à Syft. Pas de SBOM de Hermeto ici.

- **B1** : 0 absent chez nous face à l'extraction indépendante, sauf formes calculées par CMake. Confiance moyenne.
- **B2** (ce que le format épingle) : PHP est épinglé par commit git, presque jamais par une empreinte d'archive (`shasum` vide pour GitHub) ; conan n'épingle que la révision de recette (md5) : 100 % « à compléter » ; meson, Pipfile, poetry, NuGet : empreinte forte partout ; Gradle : forte en majorité, PGP seul pour une partie ; sous-modules et CMake : commit pour les uns, étiquette pour d'autres. Confiance moyenne.
- **B3** : Syft lit les mêmes paquets que nous pour composer, conan, poetry, NuGet. Confiance moyenne.

## Verrous inédits et partie B, résultats (25/11/2026, 14:23 et 14:26 UTC)

**Verrous inédits** ([`inedits-1`](resultats/inedits-1.log)) : Homebrew (73 gems) et Mastodon (347 gems) identiques à l'extraction indépendante et à Syft ; React (yarn 1, 2041 paquets), un seul écart : un paquet interne (`link:`), compté comme local chez nous. Traefik : refusé, `yarn.lock` de version 10 inconnue. La forme est la même que la 8 (champs comparés), acceptée ensuite. **Mastodon n'a aucune empreinte dans son verrou** : 346 entrées à compléter. C'est le cas courant en Ruby tant que `CHECKSUMS` n'est pas activé.

**Partie B** ([`partie-b-1`](resultats/partie-b-1.log)) :

| Langage, format | Vrais verrous | Absents chez nous | Ce que le verrou épingle | Syft 1.38.0 |
|---|---|---|---|---|
| PHP, composer | 3 (36, 155 et 236 paquets) | 0 | **commit git** (425 sur 427), jamais d'empreinte d'archive | manque les paquets de développement (6, 54 et 54) |
| C++, conan | 3 (36, 26 et 82) | 5, tous des versions **remplacées** (`overrides`), jamais construites | **rien de fort** : révision de recette (md5) | manque les outils de construction (8, 12 et 20) |
| C, meson (wraps) | 1 (glib, 11) | 0 | sha256 (7), commit (2), **rien** (2, git par branche) | format non lu |
| C++, CMake | 1 (SFML, 9) | 0 | sha256 (2), **rien** (7 : étiquettes git, valeurs calculées) | format non lu |
| C++, sous-modules git | 1 (gRPC, 20) | 0 | commit (20) | format non lu |
| Python, poetry et Pipfile | 2 (77 et 85) | 0 | sha256 partout | poetry complet ; Pipfile : 8 sur 85 |
| Java, Gradle (vérification) | 2 (106 et 1178) | 0 | sha256 (7 entrées par PGP seul) | format non lu |
| .NET, NuGet | 1 (159) | 0 | sha512 partout | complet |

B1 **tenue** (les 5 de conan vérifiés un à un dans `overrides`), B2 **tenue**, B3 **non tenue** (Syft écarte les dépendances de développement et de construction).

**Ce que cela change pour le propriétaire** : « tous les langages » n'a pas le même sens partout. Là où le verrou porte une empreinte forte (Go, npm, pnpm, yarn, cargo, pip à `--hash`, uv, poetry, Pipfile, Gradle vérifié, NuGet, meson), la fermeture est contrôlée sans rien ajouter. Là où il n'en porte pas (gems sans `CHECKSUMS`, conan, CMake par étiquette, Maven sans maven-lockfile, `requirements.txt` sans `--hash`), **Hermeto n'en invente pas non plus** : il faut un complément relu, hors du dépôt du projet (ADR 0007).

## Construction hors réseau, commandes lancées, complément : prédictions (avant tout passage)

- **H1** ([`hors_reseau.py`](hors_reseau.py)) : les 9 cas (npm 2, pnpm 2, Go 2, cargo 2, pip 1 avec roues) se construisent ou s'installent sans réseau depuis notre fermeture, sources inchangées, sans réécrire de verrou. Confiance moyenne : j'attends au moins un échec de banc (pnpm ou l'outil Go demandé par un projet).
- **H2** : la même fermeture avec un octet changé dans sa plus grosse archive est refusée par l'outil de construction, pour chaque format. Confiance haute.
- **H3** ([`execs.py`](execs.py)) : pendant le prefetch, `fermer.py` ne lance rien d'autre que `python3` (et `git` s'il y a des dépendances git) ; Hermeto lance `git` partout, `go` et `cargo` selon le type. Confiance haute.
- **H4** (dépôt hostile, `.cargo/config.toml` qui désigne un faux `rustc`) : marque absente chez nous et chez Hermeto (il neutralise cette configuration), présente avec `cargo` lancé tel quel dans le dépôt (témoin). Confiance haute pour nous, moyenne pour les deux autres.
- **H5** (complément) : sur les gems de `bundler_e2e_missing_gemspec` (49 sans empreinte), `fermer.py` refuse tout ; `--proposer` relève les empreintes publiées par rubygems.org ; avec ce complément, 0 refus ; une empreinte du complément changée, refus de ce seul gem. `mygem`, absent de rubygems.org ou non, est laissé tel quel. Confiance moyenne.

## `sample-app` de bout en bout, complément, essais du téléchargeur (25/11/2026, 14:32 à 14:36 UTC)

**`sample-app`** ([`sample_app.py`](sample_app.py), [journal retenu](resultats/sample-app-3.log) ; passages [1](resultats/sample-app-1.log) et [2](resultats/sample-app-2.log) : noms de dossiers à espaces et archive cassée au lieu d'altérée, fautes du banc) : fermeture de 3 fichiers, **deux fermetures du même commit identiques, SBOM compris** (chez Hermeto, les tuiles `sumdb` la font varier d'un jour à l'autre : constat de la brique 03). Construction hors réseau, sources inchangées, deux chemins : **binaire `99ddc97c…` et `web/dist` de la référence du banc B, retrouvés**. Altérations refusées 6 sur 6 pour la bonne raison : zip Go valide mais modifié, `go.mod` de module modifié, archive npm valide mais modifiée (`EINTEGRITY`), archive retirée (npm, Go), `go.sum` changé.

**Complément** ([`complement.py`](complement.py), [passage retenu](resultats/complement-2.log)) : 54 fichiers de gems refusés sans complément ; 54 empreintes relevées sur rubygems.org ; 0 refus avec ; une empreinte faussée, un seul refus. H5 **tenue au deuxième passage** : [au premier](resultats/complement-1.log), la clé était la PURL, alors qu'un gem a un fichier par plateforme (10 refus à tort). La clé est maintenant l'adresse du fichier. Ce complément est une **confiance au premier relevé** : il doit être relu et rangé hors du dépôt du projet.

**Essais du téléchargeur** ([`essai_fermer.py`](essai_fermer.py), [journal](resultats/essai-fermer-1.log)) : 26 sans réseau (adresses et redirections hors liste, http, empreintes fausses, faibles, absentes, doubles ; noms et chemins hostiles ; verrous hostiles ou pas à jour). Un défaut trouvé et corrigé : un nom de fichier commençant par `-`.

## Vrais projets face à Hermeto, résultats (25/11/2026, 14:23 à 14:40 UTC)

[Premier passage](resultats/reel-1.log), [deuxième](resultats/reel-2.log) après quatre corrections (crates internes d'un sdist, propriété `build` retirée des crates, un seul rapatriement par dépôt git et commit, fichiers cargo comparés aussi sous pip), [pip-sigstore seul](resultats/reel-pip-1.log) après une correction du banc (paquets Rust pris par dépôt git). 12 projets, 11 comparés.

| | Deuxième passage |
|---|---|
| Dépendances identiques à Hermeto | **2634** ; 0 `ABSENT`, 0 `DESACCORD`, 0 `HERMETO_SEULE` |
| Empreintes : en accord / chez nous seuls | 323 / **2294** |
| Fichiers de Hermeto retrouvés chez nous, même contenu | **tous** (25 178, plus 15 d'un paquet git comparés au passage suivant) ; un `Cargo.toml` réécrit par `cargo vendor` mis à part |
| `EN_PLUS` | 1853 crates cachées dans des sdists pris par uv (Hermeto ne les lit que pour pip), 16 modules Go d'essais, 1 crate interne |
| `pip-certbot` | Hermeto refuse (`pywin32` sans archive source) ; nous aussi (214 sans empreinte) |

**Verrous inédits, deuxième passage** ([journal](resultats/inedits-2.log)) : Traefik (yarn 4, verrou version 10), 661 paquets, 0 écart avec l'extraction indépendante. **Syft en manque 31.** 45 paquets n'ont pas de checksum (paquets à `conditions`) : ce sont les 45 relevés en F1 de la 03 ; ils demandent un complément.

| Prédiction | Verdict |
|---|---|
| R1 SBOM | **Tenue au deuxième passage** (au premier : 10 crates internes d'un sdist) ; le `REFUS` attendu est venu de Traefik |
| R2 fichiers | **Tenue** |
| R3 | **Tenue** |
| R4 durée | **Non tenue** : npm à égalité, Go plus rapide, pnpm et uv plus lents (55 s contre 42, 40 s contre 22) |
| R5 | **Tenue** (Traefik lu au deuxième passage) |

## Constructions hors réseau et commandes lancées, résultats (25/11/2026, 14:39 à 14:50 UTC)

**Hors réseau** ([passage 1](resultats/hors-reseau-1.log), puis [pnpm](resultats/hors-reseau-2-pnpm.log) et [pip](resultats/hors-reseau-2-pip.log) après corrections du banc ; essais pnpm [3](resultats/hors-reseau-3-pnpm.log) et [4](resultats/hors-reseau-4-pnpm.log)) :

| Projet | Depuis notre fermeture, sans réseau | Archive valide au contenu changé |
|---|---|---|
| npm : setup-node, cache | installés, sources et verrou inchangés | refusée (`EINTEGRITY`), 2 sur 2 |
| pnpm : defu | installé | refusée (`ERR_PNPM_TARBALL_INTEGRITY`) |
| pnpm : ni | **échec non expliqué** : pnpm 11.0.9 redemande l'index du registre ; le projet exige pnpm 11.20.0, absent du poste. Sans sa politique de confiance, même échec. Non conclu | non conclu |
| Go : oras, yq | construits (Go 1.27.3) | refusée (`checksum mismatch`), 2 sur 2 |
| cargo : ripgrep, fd | construits (8 s et 43 s) | refusée (`checksum … changed between lock files`), 2 sur 2 |
| pip : sigstore, roues | 26 paquets installés | refusée (empreinte) |

H1 **en partie tenue** (8 sur 9, l'échec attendu est bien pnpm), H2 **tenue** sur les 8 conclus.

**Commandes lancées** ([`execs-1`](resultats/execs-1.log), strace) : `fermer.py` ne lance que `python3`, plus `git` et `git-remote-https` quand il y a des dépendances git. Hermeto lance `git` partout, `cargo` pour cargo et pip, `go` (10 fois) et `sh` pour Go. H3 **tenue**.

**Dépôt hostile** : H4 **en partie tenue**. Aucune marque chez nous ni chez Hermeto. Mais le témoin ne sert qu'à moitié : `cargo vendor` lancé seul dans ce dépôt ne lance pas non plus le faux `rustc` ; seul `cargo build` le fait. L'essai ne prouve donc pas que la précaution de Hermeto était nécessaire ici. Chez nous, rien n'est lancé par construction.

**Défauts du banc corrigés** : altération d'une roue d'une autre plateforme (donc inutilisée), pnpm qui veut se mettre à jour lui-même. Le dernier point est un fait à retenir : **l'outil de construction lui-même** (pnpm, yarn, Go, cargo) est une entrée, que le projet épingle souvent (`packageManager`, `toolchain`). Il doit venir de l'image de construction ou de la fermeture.

**Complément, suite** : il vaut maintenant aussi quand le verrou n'a qu'une empreinte faible (sha1 de yarn 1) ou celle d'un zip de yarn ; il s'ajoute au verrou et ne peut pas le contredire. Une archive par URL prend le nom écrit dans son `package.json` (essai) : c'est le motif des 3 `ABSENT` de noms réels. Mutations rejouées : [120 refus, 120 tenus](resultats/mutations-3.log) ([33 sur 119](resultats/mutations-1.log) avant la table d'essais).

## Après l'avis du conseiller (25/11/2026, 14:53 UTC), prédictions avant passage

Trois corrections de méthode : comparer **le `bom.json` écrit** (et non les entrées internes), contrôler la classe 2 (fichier sans composant), et mesurer la preuve différée de yarn au lieu de la supposer.

- **Déjà mesuré en préparant** : relu dans le SBOM écrit, le corpus donne les mêmes classes (50 / 5 / 2, 0 sans motif, [`lecteurs-9`](resultats/lecteurs-9.log)) une fois les paquets internes remis dans le SBOM, marqués « interne » ; sans eux, un `ABSENT` apparaissait ([`lecteurs-8`](resultats/lecteurs-8.log) : le projet maven lui-même). Un composant par fichier désormais (gems par plateforme, archives Python), et les noms de propriétés CycloneDX de npm. Les catalogues pnpm sont comparés à `pnpm-workspace.yaml`.
- **Y1** : sur Traefik (`webui`, yarn 4.18.0, la version exacte demandée, lue dans le cache de la 03), le SBOM est identique à celui de Hermeto (0 écart éliminatoire), avec un complément pour les 45 paquets à conditions. Confiance moyenne.
- **Y2** : `yarn install --immutable` hors réseau, depuis nos `.tgz`, réussit sans réécrire de verrou ; une archive valide au contenu changé est refusée par yarn (`YN0018`). Confiance moyenne : le niveau de compression du cache (`10c0`) doit être le bon.
- **Y3** : classe 2, 0 fichier sans composant sur tous les vrais projets, `go.mod` du graphe mis à part (métadonnées sans composant). Confiance moyenne.
- **Y4** : les SBOM écrits des vrais projets sont conformes au schéma CycloneDX 1.6, un `purl` unique par composant, une empreinte au plus par algorithme, et Syft les relit en entier. Confiance moyenne.
- **Y5** : `lecteurs.py` sur tout le corpus, sous strace : `python3` seulement. Confiance haute.

## Bilan du jalon, code final (25/11/2026, 15:01:24 à 15:17:19 UTC)

Tous les bancs ont été repassés sur le même code : empreinte `61d86e3bd08f9ffd` (sha256 de `fermer.py` et de `verrous/*.py`, concaténés), relevée au début et à la fin. Y1 à Y5 **tenues**.

| Mesure | Résultat | Journal |
|---|---|---|
| Corpus de Hermeto, SBOM **écrit** relu et comparé | 57 scénarios : 50 sans écart, 5 motivés, 2 refus plus stricts ; 0 écart sans motif | [lecteurs-11](resultats/lecteurs-11.log) |
| Vrais projets face à Hermeto | 13 projets, 12 comparés : **3295 dépendances identiques, 0 absente, 0 désaccord** ; 2955 empreintes que Hermeto n'a pas | [reel-4](resultats/reel-4.log) |
| Fichiers de Hermeto, par contenu | **25 192 retrouvés, 0 absent** (hors yarn, dont Hermeto garde des zips convertis) | idem |
| Classe 2, fichier sans composant | 0 (`go.mod` du graphe à part) | idem |
| Schéma CycloneDX 1.6 | 13 SBOM, 5178 composants, 0 non conforme, tous relus en entier par Syft | [valider-2](resultats/valider-2.log) |
| Construits hors réseau, sources et verrous inchangés | 9 sur 10 ; les 9 refusent une archive valide au contenu changé | [hors-reseau-7](resultats/hors-reseau-7.log) |
| `sample-app` | `99ddc97c` retrouvé, deux fermetures identiques, 6 altérations refusées | [sample-app-4](resultats/sample-app-4.log) |
| Commandes lancées | `python3`, plus `git` pour les dépendances git ; corpus entier sous strace : `python3` seul, 0 connexion | [execs-2](resultats/execs-2.log), [execs-corpus-1](resultats/execs-corpus-1.log) |
| Refus neutralisés un à un | 121 sur 121 vus | [mutations-6](resultats/mutations-6.log) |
| Complément relu | 54 gems ; 45 paquets de Traefik, [archivé](resultats/complement-traefik.json) | [complement-3](resultats/complement-3.log) |

**pnpm-ni, expliqué en partie** : pnpm 11.0.9 fait 23 demandes d'index et aucune d'archive : il recalcule la résolution. Le projet exige pnpm 11.20.0. Pas un trou de fermeture (les 522 fichiers sont ceux de Hermeto), mais non vérifié avec la bonne version. *(**Explication fausse**, vérifiée depuis avec pnpm 11.20.0 : c'est un contrôle de politique qui interroge le registre, voir « Images officielles jetables, résultats ».)*

**Matrice par langage** (✔ mesuré et conforme ; partiel ; – rien) :

| | SBOM face à Hermeto | Fichiers face à Hermeto | Construit hors réseau | Altération refusée |
|---|---|---|---|---|
| Go | ✔ 2 projets, corpus | ✔ | ✔ 2 et `sample-app` | ✔ |
| JavaScript npm | ✔ 2, corpus | ✔ | ✔ 2 et `sample-app` | ✔ |
| JavaScript pnpm | ✔ 2, corpus | ✔ | 1 sur 2 | ✔ sur 1 |
| JavaScript yarn 2+ | ✔ 1, corpus | non comparable (zips) | ✔ 1 | ✔ (par yarn) |
| JavaScript yarn 1 | ✔ corpus | – | – | – |
| Rust cargo | ✔ 2, corpus | ✔ | ✔ 2 | ✔ |
| Python pip | ✔ 1, corpus | ✔ (archives source) | ✔ 1 (**roues**, pas les mêmes fichiers) | ✔ |
| Python uv | ✔ 2, corpus | ✔ | – | – |
| Ruby bundler | ✔ corpus ; 2 verrous inédits lus | – (55 gems téléchargés par complément) | – | – |
| Java maven | ✔ 1 scénario (636 composants) | – | – | – |
| PHP, C, C++ (et poetry, Pipfile, Gradle, NuGet) | **pas d'oracle** : verrou lu, face à une extraction indépendante | – | – | – |

**Réserves.**
1. **Dépendances git ou par URL** : rapatriées et contrôlées (commit), mais jamais consommées par une construction hors réseau. C'est là que « verrou non réécrit » sera le plus difficile. *(Mesuré depuis, voir « Suite sans image ni outil téléchargé » : le tar livré ne suffit pas.)*
2. **yarn 2+** : le `.tgz` est contrôlé au prefetch par ce que publie le registre ; le contrôle fort est fait par yarn à la construction (mesuré : `YN0018`). Un paquet sans checksum n’a que son complément.
3. **La liste de formats « contrôlés sans rien ajouter »** plus haut vaut pour les empreintes que porte le verrou ; pour poetry, Pipfile, Gradle, NuGet et meson, aucune fermeture n'a été faite.
4. **Complément** : confiance au premier relevé, à relire et à ranger hors du projet. Hermeto n'en a pas ; il accepte sans vérifier.
5. **Outil de construction** : il fait partie des entrées et doit être à la version que le projet demande (pnpm-ni).
6. **uv** : 1853 crates de `Cargo.lock` cachés dans des archives source sont dans le SBOM (notées par archive). Un scan signalera leurs CVE même si le projet installe des roues.
7. **Propriétés** (89 différences sur le corpus, non éliminatoires) : 49 gems que nous disons sans empreinte et pas Hermeto, 24 modules Go marqués « vendor », 12 paquets Python « binaire » (connu au téléchargement), 2 dépendances git d'uv, 1 archive pnpm et 1 paquet npm à deux verrous. **Internes absents** (44) : 36 modules Go que Hermeto nomme d’après l’origine git, et 8 autres (5 projets Python sans nom déclaré, 1 Ruby, 1 Go, 1 yarn).
8. **Dépôt hostile** : témoin incomplet (voir plus haut). Vendoring Go : `modules.txt` est comparé à `go.mod`, le contenu de `vendor/` ne l'est pas aux archives. *(Confirmé depuis, et une comparaison mesurée existe hors de l'outil, voir la suite.)*
9. **Tout est local** : ni tâche Tekton, ni BuildKit, ni publication du SBOM signé, ni image d'outils. Aucune brique en service n'est touchée, aucun ADR rouvert. Faisable n'est pas adopté.

**À signaler aux briques en service** (rien n'y est modifié) : Syft 1.38.0 est instable sur yarn 2+ et en manque 31 paquets sur Traefik ; il écarte par défaut les dépendances de développement (npm, composer) ; il lance `go list` si `go` est dans le PATH ; le SBOM de Hermeto n'a pas d'empreinte et n'est pas publié ; Hermeto accepte des gems et des archives sans empreinte sans le noter dans son SBOM.

## Suite sans image ni outil téléchargé, prédictions avant passage (25/11/2026, 18:10:38 UTC)

Le propriétaire n'a pas encore répondu sur les images podman. Ce passage n'utilise que ce qui est **déjà sur le poste** : cargo 1.99.1, npm (node 22.22.0), ruby 3.3.8 avec bundler 2.5.22, cmake 4.2.3, gcc, git. Rien n'est téléchargé comme outil, y compris par un chemin détourné (corepack, changement de version automatique de bundler, wrapper Maven). Restent donc hors de ce passage : **Java, uv, PHP, conan, meson, yarn 1, pnpm 11.20.0**, et les archives par URL de yarn 2+.

Le code final (`61d86e3b`) n'est pas touché : les bancs sont des fichiers neufs. Un essai qui montre qu'il faut changer un format est un résultat consigné, pas une correction au fil de l'eau.

**Lu avant de prédire** (code installé sur le poste, rien d'exécuté) :
- npm (`pacote/lib/git.js`) : pour un dépôt GitHub, il télécharge d'abord l'archive de `codeload.github.com` **sans contrôler d'empreinte** (`integrity: null`), et ne passe à `git clone` que sur une erreur HTTP.
- CMake (`ExternalProject/download.cmake.in`) : une archive déjà présente dans le dossier de téléchargement est reprise si son empreinte est bonne, sinon supprimée puis retéléchargée.
- bundler 2.5.22 : il calcule l'empreinte de chaque gem installé et la compare à `CHECKSUMS` (`ChecksumMismatchError`). Les projets Ruby actifs relevés qui ont `CHECKSUMS` demandent bundler 4.0.x : l'écart de version est connu d'avance (piège de pnpm-ni), et le résultat vaut pour 2.5.22.
- Notre fermeture livre une dépendance git en tar (`git archive`), qui ne peut pas répondre à un `git fetch` et qui suit `export-ignore` et `export-subst`.

**Trois formes d'une dépendance git sont mesurées**, verrou et manifestes inchangés : A le tar de la fermeture ; B un dépôt superficiel au commit du verrou (`git fetch --depth 1`) ; C un dépôt avec tout l'historique. B et C sont servis par `insteadOf` (réglage git de l'environnement), hors réseau. Deux altérations : un autre commit sous les mêmes noms de références, et un objet git au contenu changé sous son ancien nom.

| Prédiction | Confiance |
|---|---|
| **D1** Le tar (A) ne suffit que pour cargo, et seulement quand le paquet n'est pas dans un espace de travail (`uuid` non plus s'il en a un) ; npm et bundler ne peuvent rien en faire | basse |
| **D2** Avec A, une altération du tar n'est **pas** refusée par cargo (aucun commit contrôlé à la construction) ; seul le sha256 de `fermeture.json` la voit | moyenne |
| **D3** Le dépôt superficiel (B) suffit à npm et bundler, mais pas à cargo (racine superficielle refusée) ; l'historique entier (C) suffit aux trois | basse |
| **D4** Avec B ou C, les deux altérations sont refusées par git lui-même | moyenne |
| **D5** `git archive` perd ou change au moins un fichier sur au moins un des dépôts essayés (`export-ignore`, `export-subst`) | moyenne |
| **D6** Au moins un des deux vrais projets Rust (`cosmic-randr`, `yazi`) se construit hors réseau avec C | moyenne |
| **U1** Ruby avec `CHECKSUMS` (`propshaft`, `arturo`) : installés hors réseau par `bundle install --local`, verrou gelé | moyenne |
| **U2** Un gem au contenu changé, sommes internes refaites, est refusé par bundler quand `CHECKSUMS` existe (`ChecksumMismatchError`) | moyenne |
| **U3** Sans `CHECKSUMS` (`bundler_e2e_missing_gemspec`, `kamal`), le même gem altéré est **installé sans refus** : seul le complément, au prefetch, le voit | moyenne |
| **U4** Le gem par git (`json-schema`) est installé depuis B | basse |
| **M1** CMake, `ninja`, `spz`, `Hexi` : construits hors réseau, CMakeLists inchangé, par l'archive déposée d'avance ou par un fournisseur de dépendances | moyenne |
| **M2** `FETCHCONTENT_SOURCE_DIR_<NOM>` contourne `URL_HASH` : une altération passe | haute |
| **M3** Archive déposée d'avance et fournisseur : une altération est refusée par CMake | moyenne |
| **N1** `vendor/` de `go-containerregistry` : chaque fichier est identique à celui de l'archive contrôlée par `go.sum` ; un fichier changé, ajouté ou retiré est vu par comparaison, alors que `go build -mod=vendor` n'en voit aucun | moyenne |

## Suite sans image ni outil téléchargé, résultats (25/11/2026, 18:12 à 18:58 UTC)

Code inchangé (`61d86e3b`). Les bancs sont neufs : `hors_reseau_git.py`, `hors_reseau_ruby.py`, `hors_reseau_cmake.py`, `vendor_go.py`.

**Dépendances git** ([passage final](resultats/git-6.log) ; mises au point [1](resultats/git-1.log), [2 npm](resultats/git-2-npm.log), [2 rand](resultats/git-2-rand.log), [2 yazi](resultats/git-2-yazi.log), [3](resultats/git-3-npm.log), [4](resultats/git-4-npm.log)) :

| Projet | A : tar de la fermeture | B : dépôt superficiel | C : tout l'historique |
|---|---|---|---|
| cargo `uuid` | construit ; **altération acceptée** | construit ; 2 altérations refusées | idem |
| cargo `rand` (espace de travail) | construit ; **altération acceptée** | idem | idem |
| cargo `cosmic-randr` (vrai projet, 76 paquets) | construit ; **altération acceptée** | idem (90 Ko) | idem (**239 Mo**) |
| cargo `yazi` (vrai projet, 546 paquets) | **échec** : héritage d'espace de travail (`failed to find a workspace root`) | construit ; 2 altérations refusées (1,1 Mo) | idem (10,8 Mo) |
| npm `is-positive` | installé (tar servi à l'adresse de codeload) ; **altération acceptée** | installé ; 2 altérations refusées | idem |
| npm `fecha` (scripts de construction) | **échec** : npm veut installer les dépendances de développement du paquet git, hors du verrou. Avec la variable interne `_PACOTE_NO_PREPARE_` : installé ; altération acceptée | même échec, puis installé et altérations refusées avec cette variable | idem |
| npm `chalk`, avec deux archives par URL | installé ; **altération acceptée** | installé ; 2 altérations refusées | idem |
| bundler `json-schema` | – | installé ; autre commit refusé (`Revision … does not exist`) | – |

- **La bonne forme est le dépôt superficiel (B)** : 7 cas sur 8, verrou et manifestes intacts, altérations refusées par git ; le 8e (`fecha`) seulement avec `_PACOTE_NO_PREPARE_`, variable interne de npm. Cargo avertit (`rejected … shallow roots`) mais construit (cargo 1.99.1, git 2.53.0).
- **Ce que B demande à la construction** : un réglage git `insteadOf` pour chaque dépôt ; pour cargo `CARGO_NET_GIT_FETCH_WITH_CLI=true` ; pour npm un mandataire de la boucle locale qui répond 404 à codeload, sinon npm échoue ([3 sur 3, `ENOTFOUND`](resultats/git-8-sans-mandataire.log)) et ne passe jamais à git. Si codeload est servi, npm prend l'archive **sans contrôle** (forme A).
- **Pourquoi git refuse** ([`git-7-raisons`](resultats/git-7-raisons.log), avec témoin sain) : `not our ref` pour l'autre commit ; pour l'objet faussé, la copie en miroir échoue, mais **un simple `git fetch` du commit l'accepte** : l'objet manquant n'est vu qu'à l'extraction. Notre propre contrôle devra recalculer chaque objet. La colonne « git : » de `git-6` est fausse (ma sonde échouait sur elle-même) ; ce journal-ci la remplace.
- **npm ne contrôle pas les dépendances git** : il le dit (`skipping integrity check for git dependency`) et ignore l'empreinte du verrou. Servi par codeload, un contenu changé est installé sans refus.
- **Archives par URL de npm** : servies par un petit mandataire de rejeu TLS de la boucle locale (autorité jetable), sans réécrire le verrou ; npm contrôle leur `integrity`.

**D5, défaut de `fermer.py`** ([`git-5-archive`](resultats/git-5-archive.log)) : aucun écart sur les 10 commits des projets essayés, mais le témoin `symfony/console` **perd 435 fichiers sur 623** (`export-ignore`) et `versioneer` change un fichier (`export-subst`). Le tar n'est donc pas le contenu du commit. **Déterminisme** ([journal](resultats/git-5-determinisme.log)) : deux rapatriements donnent des paquets git différents à l'octet pour 1 dépôt sur 9 (`ratatui`), et les mêmes objets pour les 9.

**Ruby** ([`ruby-1`](resultats/ruby-1.log), bundler 2.5.22) :

| Projet | Verrou | Hors réseau, verrou gelé | Gem valide au contenu changé |
|---|---|---|---|
| `rails/propshaft` | bundler 4.0.16, `CHECKSUMS` | 82 gems installés | **refusé** (`mismatched checksums`) |
| `zendesk/arturo` | bundler 4.0.8, `CHECKSUMS` | **non conclu** : `psych` demande `yaml.h`, absent du poste (pas un trou de fermeture) | non conclu |
| `basecamp/kamal` | bundler 2.6.5, sans `CHECKSUMS` | 68 gems installés | **installé sans refus** |
| `bundler_e2e_missing_gemspec` | bundler 2.5.16, sans `CHECKSUMS`, un gem par git | 49 gems installés | **installé sans refus** |

Sans `CHECKSUMS`, seul le complément relu (au prefetch) protège. Les versions de bundler demandées par ces projets ne sont pas celle du poste.

**C et C++ par CMake** ([`cmake-1`](resultats/cmake-1.log), cmake 4.2.3) :

| Projet | a : `FETCHCONTENT_SOURCE_DIR` | b : archive déposée d'avance | c : déclaration posée d'avance |
|---|---|---|---|
| `ninja` (googletest) | construit ; **altération acceptée** | construit ; altération refusée ; rien déposé : échec | construit ; refusée |
| `spz` (zlib, zstd) | construit ; **altération acceptée** | construit ; refusée ; rien déposé : échec | **échec** : la déclaration posée d'avance perd `SOURCE_SUBDIR` |
| `Hexi` (googletest, SHA512) | construit ; **altération acceptée** | construit ; refusée ; rien déposé : échec | construit ; refusée |

- **La bonne voie est b** : c'est CMake qui contrôle l'`URL_HASH` du projet, et le `CMakeLists.txt` ne change pas. Le refus ne tient que **hors réseau** : CMake supprime l'archive fautive puis la retélécharge.
- **CMake prend les paquets du système s'ils sont là**, sans rien dire : mesuré sur `spz` ([journal](resultats/cmake-2-systeme.log)), rien de déposé, `zlib` du poste est prise et seul `zstd` manque. C'est une entrée hors de tout verrou ; les autres passages l'écartent (`CMAKE_DISABLE_FIND_PACKAGE_*`).
- **Limites de notre outil** : `zlib.net` hors de la liste d'hôtes (refus voulu, mais la liste est dans le code) ; `URL_HASH SHA3_256` de `postsrsd` fait refuser tout le projet ; les formats de la partie B ne sont pas branchés sur `fermer.py`.

**Contenu de `vendor/` (Go)** ([ggcr](resultats/vendor-go-3.log), [chains](resultats/vendor-go-3-chains.log), [référence](resultats/vendor-go-2-reference.log) ; les deux premiers passages, [ggcr](resultats/vendor-go-1.log) et [chains](resultats/vendor-go-1-chains.log), altéraient en partie des fichiers non compilés sous Linux : **témoins vides, remplacés**) :

- Notre comparaison, sans rien exécuter, donne **exactement les écarts de `go mod vendor`** sur deux vrais projets (1330 et 16 036 fichiers) : `go-containerregistry` a 4 fichiers en trop, `tektoncd/chains` 5 fichiers en moins (aucun source).
- Altérations, dans des fichiers que `go list` dit compilés sous Linux, sur les deux projets : la comparaison les voit toutes (28 sur 28). `go build -mod=vendor` compile **sans rien dire** le fichier changé et le fichier ajouté (binaires changés, 4 sur 4). Pour 24 retraits d'un seul fichier : 13 échecs de compilation, **11 silencieux, dont 4 changent le binaire** (par exemple `openpgp/packet/config_v5.go` de `chains`).
- **`fermer.py` n'en voit aucune** (réserve 8 confirmée) : il faut y mettre cette comparaison.

| Prédiction | Verdict |
|---|---|
| D1 | **Non tenue** : le tar suffit à cargo même pour un espace de travail sans héritage (`rand`), et à npm par rejeu de codeload ; il échoue sur l'héritage (`yazi`) |
| D2 | **Tenue** : cargo ne refuse pas (3 sur 3), npm non plus (3 sur 3) ; un octet changé dans un tar n'est plus l'empreinte de `fermeture.json` ni de `bom.json` ([10 sur 10](resultats/git-8-d2.log)) |
| D3 | **Non tenue, en mieux** : le dépôt superficiel suffit aussi à cargo ; l'historique entier n'apporte rien. `fecha` demande une variable interne dans les deux cas |
| D4 | **Tenue** (28 refus sur 28 : 7 projets, B et C, 2 altérations), avec la réserve du simple `git fetch` |
| D5 | **Non tenue** sur les dépôts essayés, **vraie** sur les témoins |
| D6 | **Tenue** (2 sur 2, et avec B) |
| U1 | **En partie** : `propshaft` oui, `arturo` non conclu |
| U2 | **Tenue** (1 projet) |
| U3 | **Tenue** (2 projets) |
| U4 | **Tenue** |
| M1, M2 | **Tenues** (M1 : b sur les 3 projets) |
| M3 | **Tenue pour b (3 sur 3) ; c : 2 sur 3**, son passage sain échoue sur `spz` |
| N1 | **En partie** : `vendor/` de `go-containerregistry` n'est pas propre (4 fichiers en trop) ; les altérations sont toutes vues par comparaison ; `go build` n'en voit aucune de changée ou d'ajoutée, mais 13 retraits sur 24 cassent la compilation |

**Ce qu'il faut changer dans l'outil** (consigné, non fait dans ce passage) : 1. dépendances git livrées en dépôt superficiel, sous une forme reproductible, objets recalculés par nous ; 2. contenu de `vendor/` comparé aux archives ; 3. empreintes SHA3 ; 4. hôtes ajoutés par réglage relu, hors du projet ; 5. formats de la partie B branchés sur `fermer.py`.

**Toujours pas fait** : Java, uv, PHP, conan, meson, yarn 1, pnpm 11.20.0, archives par URL de yarn 2+, pip par git (images ou outils : réponse du propriétaire attendue).

**Matrice, lignes changées par cette suite** (cases mesurées seulement ; les autres lignes du Bilan restent valables) :

| | Construit hors réseau, verrou intact | Altération refusée à la construction |
|---|---|---|
| Go, `vendor/` | 2 vrais projets (sans fermeture : le code est dans le dépôt) | **non** par `go build` ; oui par notre comparaison, **pas encore dans l'outil** |
| JavaScript npm, dépendances git | 3 scénarios de Hermeto, dont 1 avec une variable interne ; **hors de la forme livrée par l'outil** (tar) | ✔ avec le dépôt superficiel ; **non** avec le tar servi par codeload |
| JavaScript npm, archives par URL | 1 scénario (2 archives), par rejeu TLS | non mesurée |
| Rust cargo, dépendances git | 2 scénarios et 2 vrais projets, **hors de la forme livrée par l'outil** | ✔ avec le dépôt superficiel ; **non** avec le tar |
| Ruby bundler | 2 vrais projets et 1 scénario (dont 1 gem par git) | 1 sur 3 (celui qui a `CHECKSUMS`) |
| C et C++, CMake FetchContent | 3 vrais projets, par un banc (format non branché sur `fermer.py`) | ✔ hors réseau, voie b (3 sur 3) |

## Images officielles jetables, prédictions avant passage (25/11/2026, 19:31:42 UTC)

Accord du propriétaire le 25/11/2026 : « Oui pour les images podman ». Six images, épinglées par digest dans [`conteneurs.py`](conteneurs.py), tirées puis lancées sans réseau (`--network=none`, `--pull=never`, sans capacité, sources copiées, fermeture en lecture seule) : ruby 4.0.10 avec bundler 4.0.20, node 22.23.5 avec yarn 1.22.22, pnpm 11.20.0, uv 0.13.10, composer 2.11.3 avec PHP 8.5.13, Maven 3.9.16 avec Java 21. Témoin de réseau coupé dans chaque passage. Le code de l'outil reste gelé (`61d86e3b`).

**Limite** : il n'y a pas d'image officielle de meson ni de conan. Pour meson, l'outil (deux roues de PyPI, par version et empreinte) est monté dans l'image node : ce n'est pas « une image officielle », et c'est dit ici.

**Vérifié avant de prédire** :
- **composer** : aucun `shasum` dans les verrous relevés, adresses `api.github.com/…/zipball/<commit>`. Sur 4 paquets de `composer/composer`, notre tar a **exactement** les fichiers du zipball (21, 14, 12 et 111), et l'arbre du commit en a 38 à 279 de plus (`export-ignore`). **D5 n'est donc pas un défaut pour PHP** : le tar est le contenu de la distribution ; le dépôt superficiel est celui de `--prefer-source`.
- **Maven** : le verrou de maven-lockfile contient les plugins et les POM (263 et 268 `.pom`) ; seul le `pom.xml` du projet est sans empreinte.
- **uv** : `uv.lock` ne contient pas les dépendances de construction (`hatchling`, `uv_build`).

Mandataire de rejeu : un second conteneur partage la boucle locale et ne sert, en TLS avec une autorité jetable, que les adresses de la fermeture. C'est le même pour composer, uv, yarn 1 et pnpm.

| Prédiction | Confiance |
|---|---|
| **P1** PHP (`composer/composer`, `phpunit`) : `composer install` hors réseau, verrou intact, par rejeu de zips faits de nos tars | moyenne |
| **P2** Même installation par `--prefer-source` et dépôts superficiels (`insteadOf`) | moyenne |
| **P3** Un zip au contenu changé est **installé sans refus** (pas d'empreinte) ; avec `--prefer-source`, un autre commit est refusé | haute, moyenne |
| **J1** Java, scénario `maven_e2e` de Hermeto : `mvn -o package` depuis notre fermeture posée en dépôt local | moyenne |
| **J2** Java, vrai projet `chains-project/maven-lockfile` : `mvn -o package -DskipTests` | basse |
| **J3** Un jar changé, réellement utilisé, est accepté par Maven sans réglage ; refusé avec les sommes de confiance de Maven 3.9 (`trustedChecksums`) tirées de notre fermeture | moyenne |
| **W1** uv (`uv-docker-example`, `sigstore-python`) : `uv sync --frozen --no-install-project` par rejeu de roues, verrou intact ; une roue changée est refusée | moyenne |
| **W2** `uv sync --frozen` complet échoue : la construction du projet demande `hatchling` ou `uv_build`, hors verrou. `--locked` échoue aussi hors réseau | moyenne, basse |
| **Z1** yarn 1 (`webpack/loader-utils`, `webpack/webpack`) : `yarn install --frozen-lockfile` par rejeu ; archive changée refusée (`integrity`) | moyenne |
| **Z2** pnpm 11.20.0 sur `antfu/ni`, sans aucune surcharge : construit par rejeu. Si pnpm redemande l'index, l'explication « mauvaise version » est fausse | moyenne |
| **Q1** Ruby 4, bundler 4.0.20 : `propshaft` et `arturo` installés hors réseau, verrou gelé ; gem altéré refusé | moyenne |
| **Q2** Sans réglage, bundler 4.0.20 veut changer de version (4.0.16, 4.0.8) et échoue hors réseau | moyenne |
| **K1** meson (`SQLiteCpp`, `CLI11`) : `meson setup --wrap-mode=forcefallback` hors réseau par un cache de paquets hors des sources ; archive changée refusée (`source_hash`) | moyenne |
| **K2** conan : le verrou (`choll/xtr`) ne permet aucune fermeture sans exécuter de recette ; décision de conception à demander, pas de bricolage (**décidé le 26/11** : recettes et sources ; voir « SBOM complet, conan et réglages d'hôtes ») | moyenne |

## Images officielles jetables, état intermédiaire, **remplacé par la section suivante** (25/11/2026, 19:33 à 20:21:56 UTC, passage non terminé)

Sans réseau dans chaque essai (témoin : seule interface `lo`, aucune résolution). Sources et verrous inchangés partout.

| Sujet | Mesuré | Journal |
|---|---|---|
| Ruby 4, bundler 4.0.20 | `propshaft` (82 gems) et `arturo` (77 gems) installés, verrou gelé ; gem altéré refusé (2 sur 2), témoin sans contrôle : installé. Sans réglage, bundler essaie la version du verrou, échoue et **continue** avec 4.0.20. `arturo` au premier passage : échec dû à mon conteneur (`tar` sans droit de changer de propriétaire), corrigé | [1](resultats/img-1-ruby.log), [2](resultats/img-2-ruby.log) |
| yarn 1.22.22 | `loader-utils` (554 archives) et `webpack` (1342) installés par rejeu ; archive altérée refusée (2 sur 2) | [1](resultats/img-1-yarn.log), [2](resultats/img-2-yarn.log) |
| pnpm 11.20.0, `antfu/ni` | **L'explication « mauvaise version » était fausse.** 396 archives servies, puis refus : pnpm vérifie le verrou contre ses politiques (`trustPolicy: no-downgrade` du projet) et demande 980 métadonnées au registre. Surcharger `trustPolicy` ou `minimumReleaseAge` n'y change rien. Avec `trustLockfile=true` : construit ; archive altérée refusée ; **un paquet optionnel altéré est omis en silence** (code 0, non installé) | [1](resultats/img-1-pnpm.log), [2](resultats/img-2-pnpm.log), [3](resultats/img-3-pnpm.log) |
| uv 0.13.10 | `uv-docker` (42 roues) et `sigstore` (83) : `--frozen` **et `--locked`** sans le projet : installés ; roue altérée refusée (2 sur 2). Complet : échec pour `uv-docker` (`hatchling`, hors verrou), réussi pour `sigstore` (`uv_build` est dans uv). Fermeture avec **toutes** les roues : 2,8 Go pour `sigstore`, il faut un filtre de plateforme | [1](resultats/img-1-uv.log) |
| PHP, `composer/composer` | `install` par rejeu de zips faits de nos tars : 915 fichiers identiques ; zip altéré **installé sans refus**. `--prefer-source` : le dépôt superficiel échoue avec le cache de composer (`reference repository … is shallow`) et **réussit cache coupé** (915 fichiers identiques). Un paquet (`phpstan`) n'a ni source ni empreinte : refusé sans complément | [1](resultats/img-1-php.log) (arrêté sur erreur), [2](resultats/img-2-php.log), [3](resultats/img-3-php.log) (**arrêté par moi**) |
| PHP, `phpunit` | non conclu : l'archive de GitHub avait perdu les `tests` du projet (`export-ignore`) ; le banc prend désormais l'arbre du commit | [2](resultats/img-2-php.log) |
| Java | **non conclu**, deux échecs à expliquer : `maven_e2e`, le verrou donne `jooq-bom` en `.jar` alors que Maven demande le `.pom` ; `maven-lockfile`, son extension 5.19.0 n'est pas dans son propre verrou | [1](resultats/img-1-java.log) |
| meson, conan | pas encore passés | – |

**Reste de ce passage** : comprendre Java (comment Hermeto livre ce `.pom` ?) puis sommes de confiance ; finir PHP (historique entier, autre commit, `phpunit`) ; meson ; conan borné ; pip par git ; verdicts P, J, W, Z, Q, K ; matrice ; retirer les six images par digest.

## Images officielles jetables, résultats (25/11/2026, 19:33 à 22:00:05 UTC)

Code inchangé (`61d86e3b`). Tous les essais en conteneur ont leur témoin de réseau coupé (seule interface `lo`, aucune résolution) ; sources et verrous inchangés partout. Bancs : `conteneurs.py`, `hors_reseau_images.py`, `hors_reseau_pip_git.py` (poste), `conan_sonde.py` (lecture seule).

| Sujet | Construit hors réseau, verrou intact | Contenu changé |
|---|---|---|
| **PHP**, composer 2.11.3 : `composer/composer`, `phpunit` | 2 sur 2 par rejeu de zips faits de nos tars (915 et 831 fichiers identiques). `--prefer-source` : le dépôt superficiel **échoue avec le cache de composer** (`reference repository … is shallow`), réussit cache coupé (2 sur 2) ou avec l'historique entier (2 sur 2) | zip changé : **installé sans refus** (2 sur 2, aucun `shasum` dans ces verrous). Autre commit : refusé par git (`unable to read tree`, 2 sur 2, cache coupé ; avec cache, l'échec vient de la copie superficielle et ne prouve rien) |
| **Java**, Maven 3.9.16 : `maven_e2e` (scénario de Hermeto) | verrou seul : **échec**, maven-lockfile ne donne pas le `.pom` de chaque jar (372 ici ; Hermeto les télécharge sans empreinte). Avec ces `.pom` en [complément au premier relevé](resultats/complement-maven-e2e.json) et les tests sautés (comme Hermeto : le moteur de tests est choisi à l'exécution, hors verrou) : construit, 33 jars de la fermeture dans l'archive | sans réglage : jar changé **embarqué sans refus**, `.pom` changé accepté. Avec les **sommes de confiance de Maven** tirées de notre fermeture (1008) : les deux refusés |
| **Java**, vrai projet `maven-lockfile` | **échec** : son extension `.mvn` n'est pas dans son propre verrou. Sur 5 autres verrous relevés chez GitHub, aucun ne verrouille les plugins | – |
| **Python**, uv 0.13.10 : `uv-docker-example`, `sigstore-python` | dépendances : 2 sur 2, `--frozen` et `--locked`. Projet compris : 1 sur 2 (`hatchling` est hors verrou ; `uv_build` est dans uv) | roue changée refusée (2 sur 2) |
| **Python**, pip et dépendance git (cas écrit ici) | installé depuis le dépôt superficiel | autre commit refusé ; objet faussé refusé, mais par épuisement (`Argument list too long`), pas par un message clair |
| **JavaScript**, yarn 1.22.22 : `loader-utils`, `webpack` | 2 sur 2 par rejeu (554 et 1342 archives) | refusée (2 sur 2) |
| **JavaScript**, pnpm 11.20.0 : `antfu/ni` | seulement avec `trustLockfile=true` : sinon pnpm vérifie le verrou contre les politiques du projet en interrogeant le registre (980 demandes) | refusée ; **paquet optionnel changé : omis en silence**, code 0, non installé |
| **Ruby** 4.0.10, bundler 4.0.20 : `propshaft`, `arturo` | 2 sur 2 (82 et 77 gems) | refusé (2 sur 2), témoin sans contrôle : installé |
| **C, C++**, meson 1.12.1 : `SQLiteCpp`, `CLI11` | 2 sur 2, cache de paquets hors des sources, repli forcé ; rien déposé : échec. **Pas une image officielle de meson** : roues de PyPI montées dans l'image node | refusée (2 sur 2, `Incorrect hash`) |
| **C, C++**, conan : `xtr`, `clio` | pas construit. Le verrou ne donne ni adresse ni empreinte, mais la révision est le md5 du manifeste de la recette : vérifié sur **35 entrées sur 35** présentes dans ConanCenter (11 entrées de `clio` n’y sont pas à cette révision ; cause non vérifiée) | – |

Journaux : PHP [1](resultats/img-1-php.log) [2](resultats/img-2-php.log) [3](resultats/img-3-php.log) [4 composer](resultats/img-4-php-composer.log) [4 phpunit, coupure réseau](resultats/img-4-php-phpunit.log) [5 phpunit](resultats/img-5-php-phpunit.log) ; Java [1](resultats/img-1-java.log) [2](resultats/img-2-java.log) [3](resultats/img-3-java.log) ; uv [1](resultats/img-1-uv.log) ; yarn 1 [1](resultats/img-1-yarn.log) [2](resultats/img-2-yarn.log) ; pnpm [1](resultats/img-1-pnpm.log) [2](resultats/img-2-pnpm.log) [3](resultats/img-3-pnpm.log) ; Ruby [1](resultats/img-1-ruby.log) [2](resultats/img-2-ruby.log) ; meson [1](resultats/img-1-meson.log) [2](resultats/img-2-meson.log) ; [pip](resultats/pip-git-1.log) ; [conan](resultats/conan-1.log).

| Prédiction | Verdict |
|---|---|
| P1 | **Tenue** (2 sur 2 ; `phpunit` au second essai, mon banc prenait une archive amputée des `tests`) |
| P2 | **En partie** : pas avec le cache de composer |
| P3 | **Tenue** |
| J1 | **Non tenue** avec le verrou seul ; tenue avec 372 `.pom` en complément, sans les tests |
| J2 | **Non tenue** |
| J3 | **Tenue**, et vraie aussi pour un `.pom` (1 projet) |
| W1 | **Tenue** |
| W2 | **En partie** : le projet complet échoue pour un seul des deux ; `--locked` **réussit** hors réseau |
| Z1 | **Tenue** |
| Z2 | **Non tenue** : pnpm interroge encore le registre à la bonne version ; l'explication « mauvaise version » était fausse |
| Q1 | **Tenue** ; `arturo` au second essai (mon conteneur) |
| Q2 | **Non tenue** : bundler essaie la version du verrou, échoue, et continue avec la sienne |
| K1 | **Tenue**, hors image officielle |
| K2 | **Non tenue, en mieux** : une fermeture des recettes sans rien exécuter paraît possible (md5, à renforcer par complément) ; les sources et les binaires restent une décision de conception |

**Ce qui change dans la liste de corrections de l'outil** (5 points plus haut, plus) : 6. filtre de plateforme pour les roues (2,8 Go pour `sigstore`) ; 7. nouvel essai sur `git fetch` (une coupure réseau a fait refuser un paquet) ; 8. `.pom` des jars Maven par complément, et les sommes de confiance à livrer ; 9. deux formes pour une dépendance git : l'archive (PHP, par `dist`) **et** le dépôt superficiel (les autres).

**Réserves de ce passage.** 1. Un à deux projets par langage : ce n'est pas « le langage ». 2. `trustLockfile=true` coupe aussi la politique de confiance du projet : elle devrait être jouée au prefetch, ce n'est pas fait. 3. Le mandataire de rejeu demande une autorité de certification dans l'image de construction. 4. `composer` sans scripts ni plugins. 5. Java : un seul scénario, sans tests, aucun vrai projet. 6. conan : rien construit. 7. Rien dans un pod, ni Kata, ni Tekton.

## Corrections de l'outil, prédictions avant passage (25/11/2026, 22:05 UTC)

Les neuf corrections consignées plus haut entrent dans `fermer.py` et `verrous/`. Le code est ensuite gelé (empreinte relevée au début et à la fin), puis **un seul repassage** de tous les bancs. Les bancs neufs sont rebranchés **avant le gel** sur la forme que livre l'outil, et non sur ce que le banc fabrique lui-même (`depots()` de `hors_reseau_git.py`, `fermeture()` de `hors_reseau_images.py`, `archives()` de `vendor_go.py`). Les six images ont été retirées : leurs bancs les retireront par les mêmes digests (accord du 25/11), puis les retireront de nouveau.

**Vérifié avant de prédire** (sonde en lecture seule, 12 paquets de `bitwarden/server`) : le `contentHash` de `packages.lock.json` n'est **pas** le sha512 du `.nupkg` téléchargé (0 sur 12) ; il l'est quand on retire l'entrée `.signature.p7s` du zip et qu'on recale les en-têtes (12 sur 12). C'est le piège du zip de yarn, en plus simple : la forme vérifiée est calculée à partir du fichier téléchargé, sans rien exécuter.

**Contrat de sortie** (décidé avant le code) :

1. **Dépendance git** (sauf PHP) : `deps/git/<dépôt>-<commit>.git.tar`, un dépôt nu superficiel **écrit par l'outil** : chaque objet atteint depuis le commit (commit, arbres, blobs) est relu, son nom recalculé (sha1 de `type taille\0contenu`), puis écrit en objet libre, compressé sans perte de déterminisme (deflate « stocké », écrit par l'outil, sans dépendre de la version de zlib), avec `shallow`, `HEAD` détaché sur le commit et aucune référence. Ni pack, ni configuration. Tar trié, dates à 0, propriétaires à 0. Un fichier par dépôt et commit.
2. **Les noms de références** (`?branch=`, `?tag=` de `Cargo.lock`, `#ref` de `package.json`, `branch:` et `tag:` de `Gemfile.lock`) vont dans `fermeture.json`, pas dans le tar. Une fonction de l'outil, `deballer`, fait à la construction un dépôt nu par adresse (plusieurs commits d'un même dépôt réunis), pose ces références, et écrit le réglage git `insteadOf`. Un nom qui viserait deux commits est refusé.
3. **Sous-modules d'une dépendance git** : comptés et notés (`fermeture.json`, propriété du SBOM), pas rapatriés. Une construction qui en aurait besoin échoue hors réseau, elle ne prend rien d'autre.
4. **PHP par git** : `deps/git/<dépôt>-<commit>.tar`, archive (`git archive`) faite **depuis les objets vérifiés**, comme aujourd'hui : c'est le contenu de la distribution (`dist`), égal au zipball. Un seul fichier par composant ; pas de dépôt en plus.
5. **`vendor/` de Go** : comparé en mémoire aux archives contrôlées par `go.sum`, aucune archive écrite. Règle stricte, écrite avant de mesurer : tout fichier de `vendor/` est identique à celui de l'archive de son module, tout fichier que copie `go mod vendor` est présent (règle du banc `vendor_go.py`, qui a donné exactement les écarts de `go mod vendor` sur deux projets). Un écart refuse le module concerné.
6. **Maven** : le `.pom` de chaque jar ou plugin absent du verrou devient une entrée dérivée, sans empreinte, refusée sans complément. Sa PURL prend `type=pom` quand elle est partagée avec le jar. `maven/checksums.sha256` (format des sommes de confiance de Maven) est écrit **hors de `deps/`**, recalculé depuis `fermeture.json`.
7. **Réglage relu** (`--reglage f.json`, refusé s'il est dans les sources) : hôtes en plus, dépôts Maven pour Gradle, cible des roues. Il est recopié dans `fermeture.json`.
8. **Roues** : sans cible, `--roues` garde tout (inchangé). Avec une cible (Python, machine), le filtre garde un **sur-ensemble** : toutes les archives source, les roues `any`, et les roues `manylinux` ou `linux` de la machine dont la balise Python convient. Un paquet sans aucun fichier gardé est refusé.
9. **Reprise de `git fetch`** : trois essais sur erreur de transport seulement ; jamais sur `not our ref`, référence absente ou commit inattendu.
10. **Partie B** : `composer`, `conan`, `meson`, `cmake`, `sousmodules`, `poetry`, `pipfile`, `gradle`, `nuget` entrent dans les lecteurs de `fermer.py`. conan reste dans le SBOM et est refusé au téléchargement (révision md5 seulement). Gradle n'a pas de dépôt dans son verrou : refusé sans dépôts Maven donnés par le réglage. NuGet : `api.nuget.org` entre dans la liste d'hôtes.
11. **Empreintes** : SHA3 (224 à 512) et SHA-224 lues et vérifiées ; seules SHA3-256, 384 et 512 vont dans le SBOM (les autres n'existent pas en CycloneDX 1.6).

| Prédiction | Confiance |
|---|---|
| **R1** Sans option nouvelle, corpus (50 sans écart, 5 motivés, 2 refus plus stricts), vrais projets (3295 identiques, 0 absente, 0 désaccord ; fichiers de Hermeto 25 192 retrouvés, 0 absent, une fois la lecture des dépendances git adaptée au dépôt), `sample-app` (`99ddc97c`, 6 altérations refusées), schéma (0 non conforme) et hors réseau (9 sur 10) : **inchangés** | moyenne |
| **R2** Classe 2 (fichier sans composant) reste à 0 sur les vrais projets | moyenne |
| **G1** Deux rapatriements de chacun des 9 dépôts de `git-5-determinisme` donnent le **même sha256** du `.git.tar`, `ratatui` compris (9 sur 9) | moyenne |
| **G2** Chaque dépôt déballé passe `git fsck --full --strict` (9 sur 9) | moyenne |
| **G3** Depuis les dépôts déballés par l'outil (plus de dépôt fabriqué par le banc) : mêmes résultats que `git-6` en B, 7 cas sur 8 construits, le 8e (`fecha`) avec `_PACOTE_NO_PREPARE_`, et les deux altérations refusées par git (28 sur 28) | moyenne |
| **G4** Un objet faussé, un objet manquant ou un commit inattendu sont refusés **au prefetch** par l'outil (essai sans réseau) | haute |
| **G5** Ruby (`json-schema` par git) et pip (`itsdangerous` par git) s'installent depuis le dépôt déballé ; autre commit refusé | moyenne |
| **V1** `vendor/` : `go-containerregistry` **refusé** (4 fichiers en trop), `tektoncd/chains` **refusé** (5 fichiers absents, aucun source) ; les 28 altérations du banc sont toutes refusées par l'outil ; un projet sans `vendor/` ne change pas | haute |
| **S1** `postsrsd` (`URL_HASH SHA3_256`) n'est plus refusé à la lecture ; son archive est vérifiée par SHA3-256 | moyenne |
| **H1** `spz` : `zlib.net` refusé sans réglage ; accepté avec un réglage hors des sources ; un réglage posé dans les sources est refusé | haute |
| **B1** PHP (`composer/composer`, `phpunit`) : les tars sont **identiques à l'octet** à ceux du banc précédent (même `git archive`, mêmes objets) | moyenne |
| **B2** meson (`glib`), CMake (`ninja`, `spz` avec réglage, `Hexi`), poetry, Pipfile : fermés par `fermer.py`, sans refus autre que les entrées sans empreinte déjà comptées par la partie B | basse |
| **B3** NuGet (`bitwarden`, 159 paquets à `contentHash`) : 159 vérifiés par la forme sans signature, 0 refus | moyenne |
| **B4** Gradle sans réglage : tout refusé (aucun dépôt) ; conan : tout refusé, tout dans le SBOM | haute |
| **W1** `sigstore` (uv) avec la cible `cp313`, x86_64 : la fermeture passe de 2,8 Go à **moins de 300 Mo** ; `uv sync --frozen` hors réseau réussit toujours (image uv) | basse |
| **P1** Reprise : un échec de transport suivi d'un succès donne la fermeture ; `not our ref` n'est essayé qu'une fois (essai sans réseau) | haute |
| **J1** `maven_e2e` : **372** `.pom` dérivés ; sans complément, 372 refus ; avec le complément converti, 0 refus ; `checksums.sha256` a les mêmes lignes que le fichier fait par le banc (1008) ; la construction en image avec les sommes de confiance refuse jar et `.pom` changés, comme avant | moyenne |
| **M1** Mutations : chaque refus neuf est tué par au moins un essai (N sur N vus, N connu après le gel) | moyenne |
| **E1** Commandes lancées : toujours `python3`, plus `git` (et `git-remote-https`) pour les dépendances git ; rien d'autre | haute |

**Ce qui ne sera pas fait** : téléchargement des recettes conan (**inversé le 26/11** par le propriétaire : voir « SBOM complet, conan et réglages d'hôtes ») ; références git déduites d'un fichier autre que ceux nommés au point 2 ; zip PHP fait par l'outil (le zip reste fait à la construction depuis le tar, comme mesuré) ; contrôle de la signature `.signature.p7s` de NuGet (non couverte par `contentHash`).

## Corrections de l'outil, résultats du repassage unique (25/11/2026, 22:45 UTC, au 26/11/2026, 00:08 UTC)

Code gelé `011a49b9` (commit `034dab21`), empreinte relevée au début, à la fin de la partie sans conteneur et à la fin : identique ([suivi](resultats/repassage-1.log), 38 étapes). Avant le gel, en mise au point : 22 essais neufs (49 en tout) et mutations à 156 refus sur 156 (deux essais ajoutés pour deux survivants). Les six images ont été retirées par leurs digests, puis retirées de nouveau ; il ne reste ni image ni conteneur.

| Prédiction | Verdict | Journal |
|---|---|---|
| R1 | **Tenue** : corpus identique au jalon (même bilan, 0 éliminatoire sans motif) ; vrais projets 3295 identiques, 0 absente, 0 désaccord, 25 192 fichiers de Hermeto retrouvés, 0 absent ; `sample-app` `99ddc97c`, 9 sur 9 ; schéma 13 SBOM, 0 non conforme ; hors réseau 9 sur 10 (pnpm-ni, comme avant) ; complément identique | [lecteurs-12](resultats/lecteurs-12.log), [reel-5](resultats/reel-5.log), [sample-app-5](resultats/sample-app-5.log), [valider-3](resultats/valider-3.log), [hors-reseau-8](resultats/hors-reseau-8.log), [complement-4](resultats/complement-4.log) |
| R2 | **Tenue** : 0 fichier sans composant | reel-5 |
| G1 | **Tenue** : 11 `.git.tar` sur 11 (9 dépôts, `ratatui` compris) ont le même sha256 sur deux fermetures | [git-9-determinisme](resultats/git-9-determinisme.log) |
| G2 | **Tenue** : 9 dépôts déballés sur 9 passent `fsck --full --strict` ; un « commit sans référence » signalé (voir G3) | idem |
| G3 | **Non tenue** : 6 cas sur 7 construits depuis le dépôt livré (cargo 4 sur 4, `chalk`, `fecha` avec `_PACOTE_NO_PREPARE_`) ; les altérations des 6 sont refusées par git (12 sur 12). **`is-positive` échoue** : deux commits du même dépôt, `deballer` ne donne de nom qu'à celui de `HEAD`, et npm ne trouve pas l'autre par `ls-remote`. Vérifié hors chiffres, après le repassage : avec une référence par commit livré, il s'installe (correction 10) | [git-9](resultats/git-9.log) |
| G4 | **Tenue** : objet faussé, objet manquant, arbre ou blob absent, commit inattendu, échec de git : refusés au prefetch (essais sans réseau) | [essai-fermer-5](resultats/essai-fermer-5.log) |
| G5 | **Tenue** : `json-schema` (bundler) et `itsdangerous` (pip) installés depuis le dépôt livré ; autre commit refusé (2 sur 2) | [ruby-2](resultats/ruby-2.log), [pip-git-2](resultats/pip-git-2.log) |
| V1 | **Tenue** : l'outil refuse `go-containerregistry` (les 4 fichiers en trop) et `tektoncd/chains` (les 5 absents), les écarts exacts de `go mod vendor` ; chacune des 28 altérations ajoute un écart et un module refusé ; `go build -mod=vendor` en laisse passer plusieurs sans rien dire, dont certaines changent le binaire | [vendor-go-4](resultats/vendor-go-4.log), [référence](resultats/vendor-go-4-reference.log) |
| S1 | **Tenue** : `postsrsd` lu ; trois archives vérifiées par SHA3-256, `hiredis` livré en dépôt ; seul `sqlite.org` est refusé (hors de la liste d'hôtes) | [cmake-3](resultats/cmake-3.log) |
| H1 | **Tenue** : `zlib.net` refusé sans réglage, accepté avec le réglage relu ; le même réglage posé dans les sources est refusé (3 sur 3) ; voies de construction comme `cmake-1` | idem |
| B1 | **Tenue** : tars de l'outil identiques à l'octet à un `git archive` indépendant (35 sur 35, 26 sur 26) ; installés hors réseau (915 et 831 fichiers identiques) ; zip changé toujours installé sans refus | [img-6-php](resultats/img-6-php.log) |
| B2 | **Non tenue** : poetry et Pipfile fermés sans refus (avec 209 et 99 crates prises dans les archives source) ; ninja, spz (réglage) et Hexi fermés ; mais `glib` a 8 refus (6 adresses hors de la liste, sur 3 hôtes, dont une en `http` ; 2 dépendances git sans commit ; compte corrigé le 26/11) et `SFML` 7 (6 dépendances git par étiquette, 1 adresse calculée par CMake) | [partie-b-fermer-1](resultats/partie-b-fermer-1.log) |
| B3 | **Tenue** : NuGet, 159 paquets sur 159 vérifiés par la forme sans signature, 0 refus | idem |
| B4 | **En partie** : tout est refusé (Gradle 116 et 1830, conan 36, 26 et 82), mais le SBOM de la fermeture ne garde que ce qui est fermé : rien de ces verrous n'y est | idem |
| W1 | **En partie** : avec la cible `cp313`, x86_64, `sigstore` passe de 2,8 Go à **521 Mo** (et non moins de 300 : toutes les archives source sont gardées, avec leurs crates), `uv-docker` de 638 à 122 Mo ; constructions hors réseau comme avant, roue changée refusée (2 sur 2) | [img-6-uv](resultats/img-6-uv.log) |
| P1 | **Tenue** : un échec de transport puis un succès donnent la fermeture ; `not our ref` n'est essayé qu'une fois | essai-fermer-5 |
| J1 | **Tenue** : 372 `.pom` dérivés, refusés sans complément ; le relevé de l'outil est égal au complément archivé (372 sur 372) ; 0 refus avec lui ; `checksums.sha256` de l'outil égal à celui du banc (1008 lignes) ; jar et `.pom` changés refusés avec les sommes de confiance. `maven-lockfile` : 400 `.pom` dérivés, 1068 lignes, construction toujours en échec (extension hors de son verrou) | [img-6-java](resultats/img-6-java.log) |
| M1 | **Tenue** : 156 refus sur 156 tenus | [mutations-7](resultats/mutations-7.log) |
| E1 | **Tenue** : `python3`, plus `git` et `git-remote-https` ; corpus sous strace : `python3` seul, 0 connexion | [execs-3](resultats/execs-3.log), [execs-corpus-2](resultats/execs-corpus-2.log) |

Inchangés face au passage précédent : yarn 1, pnpm 11.20.0 (seulement avec `trustLockfile=true`, paquet optionnel changé omis en silence), Ruby 4, meson (les archives vont maintenant dans `deps/meson/`, réglage relu pour trois hôtes), partie B en lecture, verrous inédits, comparateur ([img-6-yarn](resultats/img-6-yarn.log), [img-6-pnpm](resultats/img-6-pnpm.log), [img-6-ruby](resultats/img-6-ruby.log), [img-6-meson](resultats/img-6-meson.log), [partie-b-4](resultats/partie-b-4.log), [inedits-4](resultats/inedits-4.log), [mutations-comparateur-4](resultats/mutations-comparateur-4.log)).

**Nouveau constat, hors des corrections** : le lecteur YAML strict (inchangé depuis le jalon) accepte une ligne `--- :` que PyYAML refuse ([yaml-strict-2](resultats/yaml-strict-2.log), 1 sur 22 243 altérations ; le premier passage en tirait 12 769 et ne l'avait pas vue).

**Corrections suivantes** (non faites : elles remettraient les chiffres à zéro) : 10. `deballer` pose une référence par commit livré (vérifiée hors chiffres sur `is-positive`) ; 11. le lecteur YAML refuse `--- :`. **Décisions à prendre** : faut-il garder dans le SBOM d'une fermeture les entrées refusées (marquées « à compléter ») ; quels hôtes ajouter au réglage relu (`sqlite.org`, ceux de `glib`) ; Gradle a besoin d'une liste de dépôts relue ; les recettes conan ne sont toujours pas téléchargées.

**Réserves** : un banc garde encore ses propres dépôts (`raisons` de `hors_reseau_git.py`, et le contrôle B1, qui le fait exprès) ; la taille d'une dépendance git grandit (dépôt non compressé : +0,4 Mo sur `pip-sigstore`) ; tout reste local, rien dans un pod ni dans Tekton ; faisable n'est pas adopté.

## Corrections 10 et 11, prédictions avant passage (26/11/2026, 07:57 UTC)

Demandées par le propriétaire le 26/11 (« Fais les corrections »). Écrites avant toute retouche de `fermer.py` et de `verrous/`, sur le code gelé `011a49b9`.

**10. `deballer` pose une référence par commit livré.** Pour chaque commit d'un dépôt (ceux qu'il écrit dans `shallow`), une référence `refs/commits/<sha>` vers ce commit. Ce nom n'entre dans aucune règle de nom court de git (`refs/<x>`, `refs/tags/`, `refs/heads/`, `refs/remotes/`) : pas d'ambiguïté avec le sha lui-même. Cause du constat G3 : npm cherche le commit voulu dans `git ls-remote`, qui ne montrait que `HEAD`. Vérifié hors chiffres après le repassage précédent : avec ces références, `is-positive` s'installe.

**11. Le lecteur YAML refuse les marqueurs de document.** Toute ligne qui commence en colonne 0 par `---` ou `...` suivi d'un blanc ou de la fin de ligne est refusée, sauf `---` nu en ligne 1 (déjà admis). Sonde hors chiffres sur le code gelé (`/usr/bin/python3`, PyYAML témoin) : **10 formes acceptées à tort, et non une** : `--- :`, `--- {a: b}`, `--- a: b`, `---<tab>:`, `... :`, `... {a: b}`, `--- :` avec CRLF, et en milieu de fichier `--- :`, `... x: y` et `--- : y` après un bloc `|`. La pire est `--- {a: b}`, que nous lisions `{'--- {a': 'b}'}` quand PyYAML lit `{a: b}`. `alterer` ne pouvait produire que la première. Les formes égales restent admises (`---` puis contenu, `---: x`, `...: x`, `--- : x` indenté).

Recherche dans les YAML lus (corpus de Hermeto et caches des bancs, 2673 fichiers) : 0 ligne de marqueur suivie d'un contenu ; 915 `---` nus en ligne 1 ; 2388 marqueurs seuls ailleurs (manifestes à plusieurs documents, déjà refusés, et que l'outil ne lit pas).

**Essais ajoutés**, à voir rouges sur `011a49b9` avant la retouche : deux commits d'un même dépôt livrés puis déballés, `git ls-remote` montre `refs/commits/<sha>` pour chacun et `fsck --full --strict` ne dit rien ; les dix formes ci-dessus refusées par `yaml_strict`, les quatre formes égales lues comme PyYAML. `essai_yaml.py` gagne ces cas fixes face à PyYAML, comptés à part, après le flux aléatoire : ni `alterer` ni la graine ne changent, les altérations restent comparables.

**Repassage** : le même script de bout en bout (empreinte du code changée, toute la partie 1 puis les images), journaux de noms neufs, suivi dans `repassage-2.log`.

| Prédiction | Énoncé |
|---|---|
| C1 (G3) | 7 cas sur 7 construits depuis le dépôt livré, `is-positive` compris ; altérations refusées par git, 14 sur 14 |
| C2 (G2) | 9 dépôts déballés sur 9 passent `fsck --full --strict` sans aucune sortie (plus de « dangling commit » pour `is-positive`) |
| C3 | Les 67 fermetures restées dans le cache après le passage précédent (14 805 fichiers : `fermeture.json`, `bom.json`, `maven-sommes/`, `deps/`) sont égales à l'octet après le repassage ; G1 inchangé (11 `.git.tar` sur 11, même sha256 sur deux fermetures) |
| C4 | `yaml-strict-3` : 135 fichiers, 131 égaux, 0 KO, 4 refusés ; 22 243 altérations, 12 022 acceptées à l'identique, **0 acceptée à tort** ; cas fixes : 0 accepté à tort |
| C5 | Corpus, vrais projets, `sample-app`, schéma, hors réseau (9 sur 10), complément, verrous inédits, partie B : mêmes bilans qu'au passage précédent |
| C6 | Mêmes verdicts ailleurs : B2 toujours non tenue, B4 et W1 toujours en partie, J1, V1, S1, H1, B1, B3, G4, G5, P1 tenues comme avant |
| C7 | Mutations : 156 refus sur 156 tenus. Réserve écrite d'avance : `mutations.py` ne lit pas `yaml_strict.py` et ne cherche que `raise Refus` ; le refus de la correction 11 est contrôlé à la main (ligne retirée, essai rouge) |
| C8 | Commandes lancées : `python3`, plus `git` et `git-remote-https` ; corpus sous strace : `python3` seul, 0 connexion |

## Corrections 10 et 11, résultats du repassage (26/11/2026, 08:00 à 09:24 UTC)

Code gelé `50ac5347` (commit `17804877`), empreinte identique au début, à la fin de la partie sans conteneur et à la fin ([suivi](resultats/repassage-2.log), 40 étapes, toutes à code 0). Images tirées par digest puis retirées : il ne reste ni image ni conteneur. Avant le gel : les essais neufs vus rouges sur `011a49b9` puis verts ; chaque correction neutralisée à la main fait échouer ses essais ; mutations 156 sur 156.

| Prédiction | Verdict | Journal |
|---|---|---|
| C1 (G3) | **Tenue** : 7 cas sur 7 construits depuis le dépôt livré, `is-positive` compris (11 paquets installés, deux commits du même dépôt) ; « autre commit » et « objet faussé » refusés dans les 7 cas (14 sur 14) | [git-10](resultats/git-10.log) |
| C2 (G2) | **Tenue** : 9 dépôts déballés sur 9 passent `fsck --full --strict`, code 0, sans aucune sortie (le « dangling commit » de `is-positive` a disparu) | [git-10-determinisme](resultats/git-10-determinisme.log) |
| C3 | **En partie** : 67 fermetures sur 67 égales à l'octet (14 805 fichiers) et G1 inchangé (11 `.git.tar` sur 11). Mais **30 des 67 n'ont pas été réécrites** : les bancs git, Ruby, images et la partie roues du banc hors réseau (`pip-sigstore/nous-roues`) gardent la fermeture déjà présente et ne la refont pas ; `vendor/fumee` est un reste de mise au point qu'aucun banc ne lit. Tenue sur les 37 réécrites, **à vide** sur les 30 autres : leurs constructions de ce repassage ont porté sur des fermetures faites par `011a49b9` (au repassage précédent) | [empreintes-c10](resultats/empreintes-c10.log) |
| C4 | **Tenue** : 135 fichiers, 131 égaux, 0 KO, 4 refusés ; 22 243 altérations, 12 022 acceptées à l'identique, **0 à tort** (1 avant) ; cas fixes : 10 refusés, 5 lus comme PyYAML, 0 à tort | [yaml-strict-3](resultats/yaml-strict-3.log) |
| C5 | **Tenue** : corpus identique au journal près ; vrais projets 3295 identiques, 0 absente, 25 192 fichiers retrouvés ; `sample-app` 9 sur 9 ; hors réseau 9 sur 10 ; complément, partie B identiques ; inédits même bilan (seul l'échantillon des 31 paquets que Syft manque change : Syft n'est pas stable, déjà vu). Schéma : 14 SBOM et non 13, 0 non conforme ; le quatorzième est celui que le banc pip-git du repassage précédent a laissé dans le cache avant la validation, pas un effet du code | [lecteurs-13](resultats/lecteurs-13.log), [reel-6](resultats/reel-6.log), [sample-app-6](resultats/sample-app-6.log), [hors-reseau-9](resultats/hors-reseau-9.log), [valider-4](resultats/valider-4.log), [inedits-5](resultats/inedits-5.log) |
| C6 | **Tenue** : mêmes verdicts ; partie B fermée identique (B2 toujours non tenue, B4 en partie), vendor/ identique (V1), CMake, Ruby, pip par git, images : mêmes bilans (les seules lignes qui changent sont les lignes « fermeture » absentes, puisque réutilisées, l'ordre des fils et la sortie des compilateurs) | [partie-b-fermer-2](resultats/partie-b-fermer-2.log), [vendor-go-5](resultats/vendor-go-5.log), [cmake-4](resultats/cmake-4.log), [ruby-3](resultats/ruby-3.log), [img-7-java](resultats/img-7-java.log) |
| C7 | **Tenue** : 156 refus sur 156. Réserve tenue : le refus de la correction 11 n'est pas couvert par `mutations.py` ; contrôlé à la main | [mutations-8](resultats/mutations-8.log) |
| C8 | **Tenue** : mêmes commandes ; corpus sous strace identique (`python3` seul, 0 connexion) | [execs-4](resultats/execs-4.log), [execs-corpus-3](resultats/execs-corpus-3.log) |

**Défaut du protocole, trouvé par C3** : un banc qui réutilise sa fermeture ne mesure pas le code en service. Ici sans effet (les 37 fermetures refaites sont identiques à l'octet), mais le lot suivant change `bom.json` : avant le prochain repassage, les fermetures gardées par ces bancs seront effacées pour être refaites, et la prédiction comptera les réécrites.

**Le premier repassage n'est pas touché** : les 30 fermetures réutilisées ici ont été écrites pendant ce passage-là (25/11 entre 22:58 et 00:08 UTC), donc par `011a49b9`, sauf `vendor/fumee` (22:42 UTC), qu'aucun banc ne lit.

## SBOM complet, conan et réglages d'hôtes : prédictions avant passage (26/11/2026, 09:43 UTC)

**Décisions du propriétaire (26/11)** : 1. « Il faut que le sbom soit complet » ; 2. hôtes par « réglage du projet » ; 4. conan : on ajoute les recettes, puis « Recettes et sources ». Elles **inversent** le K2 et la phrase « Ce qui ne sera pas fait : téléchargement des recettes conan » des sections du 25/11. Gradle (3) : question posée, pas de réponse ; Gradle reste refusé (aucun dépôt relu), mais ses entrées entrent dans le SBOM. Code de départ : `50ac5347`.

**12. SBOM complet.** Une entrée refusée entre dans `bom.json`, marquée `supply-chain:non-ferme` (sa raison), **sans `hashes`** : les valeurs du verrou y sont en propriétés `supply-chain:verrou:<alg>` (et `supply-chain:verrou-forme` quand l'empreinte ne porte pas sur le fichier : zip de yarn, NuGet sans signature). Un refus sans entrée (`vendor/` de Go) marque le composant de même PURL (`supply-chain:vendor-refuse`), sinon la tête (`supply-chain:refus-hors-composant`). Même PURL fermée et refusée : deux composants, `bom-ref` distincts, jamais un composant à la fois fermé et refusé (garde-fou : refus). La tête porte **toujours** `supply-chain:fermeture-complete` (« oui » seulement sans refus ni manque connu) et `supply-chain:refus` (nombre) ; les manques connus en `supply-chain:manque` (sous-modules non rapatriés, sources conan non lues). Pas de `compositions` : son `aggregate` dit si l'inventaire est complet (schéma 1.6 lu), ce que nous ne savons pas. Un verrou illisible ne donne toujours aucun SBOM.

**13. conan.** Le lecteur garde la révision et user/channel (qualificatifs PURL `rrev`, `user`, `channel` du type conan, définition lue dans purl-spec) : deux révisions d'un paquet sont deux composants. Recette de ConanCenter contrôlée en entier avant toute écriture : révision = md5 du manifeste sans sa ligne d'heure ; chaque fichier et chaque membre des archives (`export_source/` pour les sources) au md5 du manifeste, rien en plus, rien en moins ; md5 étant faible, un sha256 relu (complément, premier relevé par `proposer` après ces contrôles) est exigé pour chaque fichier. Sources de `conandata.yml` (version du verrou, tous les blocs) : adresse = première `https` dont l'hôte est revu ; sha256 en majuscules ramené en minuscules (même valeur) ; sans sha256, sha256 illisible ou source git (`commit`) : refusée avec sa raison (dans le SBOM) ; `conandata.yml` illisible, absent, sans `sources` ou sans la version : manque connu (une recette est du code : sans l'exécuter, rien ne dit qu'elle ne télécharge rien). Relevé à sec du 26/11 (112 recettes sur 133, 305 membres conformes, deux téléchargements identiques à l'octet sur 381 fichiers).

**Réglages du projet** (bancs, hors des sources, relus par `lire_reglage`) : `glib` : `wrapdb.mesonbuild.com`, `gitlab.gnome.org` ; `postsrsd` : `sqlite.org` ; conan : rippled 7 hôtes, openvino 4, memgraph 10 (liste dans `partie_b_fermer.py`) ; `ftp.gnu.org` et non `ftpmirror.gnu.org`, qui renvoie vers un miroir tiré au hasard.

**Protocole** (défaut trouvé par C3) : avant le repassage, `mettre_de_cote.py` copie chaque `bom.json` et `fermeture.json` du cache, puis déplace (sans rien effacer) les fermetures qu'aucun banc ne refait de lui-même (`reel/git/*/nous`, `reel/ruby/*/nous`, `reel/img/*/nous*`, `nous-roues`, restes de mise au point). Contrôles neufs : `sbom_complet.py` (invariants ci-dessus, `bom-ref` uniques, chaque fichier de `fermeture.json` porté par un composant ; rouge aujourd'hui : 71 fermetures sur 71 sans tête), `comparer_boms.py`, `empreintes.py --reecrites` et le détail de `--comparer`, `valider.py` sur les SBOM qui ont des refus (partie B fermée, Java sans complément, complément, vendor/). Essais : 55 dans `essai_fermer` (dont 3 refaits pour la décision 1), 13 dans `essai_lecteurs` ; vus rouges sur `50ac5347` (19 dans `essai_fermer`, 1 dans `essai_lecteurs`), verts sur le brouillon ; mutations 168 refus sur 168 (13 nouveaux, 1 retiré). Essai à sec du brouillon (glib, trois conan, deux Gradle) : `sbom_complet` 0 KO, schéma 6 SBOM et 2542 composants, 0 non conforme.

| Prédiction | Énoncé |
|---|---|
| D1 | `sbom_complet` : 0 fermeture KO dans tout le cache après le repassage (restes de mise au point mis de côté) ; chaque refus retrouvé dans `bom.json` ; 0 composant à la fois fermé et refusé ; `bom-ref` uniques ; 0 fichier sans composant ; marque « complète » juste partout. `valider` sur les SBOM à refus : 0 non conforme |
| D2 | `empreintes` (apres-c10 face à apres-c12) : 66 fermetures communes, 1 absente après (`vendor/fumee`, reste de mise au point, que rien ne refait) ; `deps/` égal 66 sur 66 (vide des deux côtés pour la partie B fermée, qui efface ses `deps/`) ; `fermeture.json` égal 62 sur 66 (différent pour `glib` et les trois conan) ; `bom.json` différent 66 sur 66 (la tête) ; `--reecrites` : 66 fermetures sur 66 réécrites pendant le repassage, dont les 29 mises de côté |
| D3 | `comparer_boms` : sans refus avant ni après, composants égaux partout ; avec refus, composants fermés égaux ou de mêmes empreintes (PURL changées par `file_name`), jamais différents, sauf `glib` et les trois conan, où des fichiers s'ajoutent |
| D4 | conan (`partie-b-fermer-3`) : rippled 126 fichiers (923 Mo), 135 composants, 9 refus (recettes absentes de ConanCenter), 1 manque ; openvino 116 fichiers, 117 composants, 1 refus (adresse `http`), 2 manques ; memgraph 318 fichiers, 333 composants, 15 refus (12 absentes, 1 `http`, 1 redirection SourceForge vers un miroir tiré au hasard, 1 source git), 3 manques ; les trois « complète : non ». BILAN du banc : 13 cas, 1624 fichiers, 1983 refus (1059 et 2107 au repassage 2) |
| D5 | `glib` : 8 fichiers, 3 refus (2 dépendances git par étiquette, `zlib.net` en `http`) ; `postsrsd` : `sqlite.org` accepté par le réglage, 0 refus sur ses 5 entrées |
| D6 | Gradle : toujours tout refusé (116 et 1830), désormais dans le SBOM en composants non fermés ; NuGet, poetry, Pipfile, PHP, meson : mêmes fichiers qu'avant |
| D7 | Mêmes bilans qu'au repassage 2 ailleurs : corpus, vrais projets (3295, 0 absente, 25 192), `sample-app` 9 sur 9, schéma 0 non conforme, hors réseau 9 sur 10, complément, inédits, partie B (même BILAN ; la ligne conan peut compter plus d'entrées : deux révisions ne sont plus fusionnées), git (7 sur 7, 14 sur 14, fsck muet), vendor/, Ruby, CMake, pip par git, images, YAML (0 à tort) |
| D8 | Mutations : 168 refus sur 168 ; commandes lancées : `python3`, `git`, `git-remote-https` ; corpus sous strace : `python3` seul, 0 connexion |

**Réserves écrites d'avance** : construction hors réseau avec conan non essayée (pas de conan sur le poste) ; sources de toutes les plateformes (909 Mo pour rippled, 2,1 Go pour memgraph) ; 21 recettes hors de ConanCenter refusées (dépôt inconnu) ; 5 `conandata.yml` illisibles par `yaml_strict` (texte sur plusieurs lignes dans `patches`) ; le complément conan est un premier relevé (confiance au premier téléchargement, après les contrôles md5) ; `yaml_strict` hors de `mutations.py`.

## Gradle, dépôts relevés dans les scripts : prédictions avant passage (26/11/2026, 11:01:22 UTC)

**Décision du propriétaire (26/11)** : « Relever les dépôts ». Le verrou de Gradle (`gradle/verification-metadata.xml`) donne le nom du fichier et son empreinte, jamais le dépôt ; les dépôts sont déclarés dans les scripts de build. Ils ont été relevés à la lecture de ces scripts au commit fixé de chaque projet (copie partielle des seuls scripts, rien exécuté), puis posés dans le réglage relu du banc (`DEPOTS_MAVEN` de `partie_b_fermer.py`, clé `depots_maven` que l'outil lit depuis la correction 7). **Aucune retouche de `fermer.py` ni de `verrous/`** : empreinte `3096d921`, celle du repassage 3.

**Dépôts retenus, dans l'ordre déclaré** (dépendances, puis greffons ; l'outil n'applique pas les filtres de groupe des scripts : tous les dépôts sont essayés dans cet ordre, le premier qui sert le nom décide, et une empreinte fausse refuse l'entrée sans essayer le suivant) :

- `gradle/gradle` : `repo.gradle.org/gradle/public`, Google (`dl.google.com/dl/android/maven2`), `releases.usethesource.io/maven`, Maven Central, `repo.gradle.org/gradle/enterprise-libs-release-candidates`, portail des greffons (`plugins.gradle.org/m2`). Écartés : le dépôt de développement de Kotlin (déclaré seulement pour une version de développement ; la version est 2.4.21), les dépôts Ivy (jquery sur `ajax.googleapis.com`, distributions de Gradle sur `services.gradle.org`), que l'outil ne lit pas, les dépôts que pose le greffon IntelliJ Platform (installateurs d'IDE, non lus), et `repo.gradle.org/gradle/repo`, nommé seulement dans la table des miroirs de l'intégration continue, jamais déclaré.
- `Signal-Android` : Google, Maven Central, `raw.githubusercontent.com/signalapp/maven/master/sqlcipher/release` et `…/aesgcmprovider/release`, `dl.cloudsmith.io/…/mobilecoin/mobilecoin/maven`, `build-artifacts.signal.org/libraries/maven`, portail des greffons. Écarté : `mavenLocal()` (le poste du développeur). L'adresse cloudsmith porte un jeton de lecture que Signal publie dans son propre `settings.gradle.kts`.
- Hôtes ajoutés au réglage : ceux de ces dépôts, plus `plugins-artifacts.gradle.org`, où `plugins.gradle.org` redirige (il renvoie aussi vers Maven Central, déjà dans la liste).

**Essai à sec** (26/11, 10:53:53 à 10:58:46 UTC, code gelé, sortie à part : le repassage 3 relit les sorties du banc) : c'est lui que les chiffres ci-dessous reprennent ; le passage mesure donc la reproduction, pas une prévision.

**Passage** : après les contrôles du repassage 3 (qui relisent `partie-b-fermer/*/bom.json` et prédisent encore 116 et 1830 refus), `partie_b_fermer.py java-` seul, puis `sbom_complet.py` sur tout le cache et `valider.py` sur les deux SBOM.

| Prédiction | Énoncé |
|---|---|
| G1 | `gradle/gradle` : réglage 5 hôtes et 6 dépôts ; 88 fichiers (150 566 367 octets), tous prouvés par sha256 ; 116 composants dont 28 non fermés ; 28 refus : 7 sans empreinte forte (signature PGP seule), 20 absents des 6 dépôts (9 installateurs d'IDE, dépôts du greffon IntelliJ Platform ; 4 archives node, dont la déclaration n'est pas dans les scripts lus ; jquery, dépôt Ivy ; 3 jars servis seulement par `repo.gradle.org/gradle/repo`, non déclaré ; 3 jars servis par aucun dépôt essayé), 1 empreinte fausse (`semver` 1.1.1 : Maven Central sert `f028546d…` (le portail des greffons redirige vers lui), le verrou attend `757eeb1c…`) ; « complète : non ». Servis : Maven Central 44, Google 29, portail 12, `repo.gradle.org/gradle/public` 3 |
| G2 | `Signal-Android` : réglage 6 hôtes et 7 dépôts ; 1647 fichiers (1 825 494 425 octets), tous prouvés par sha256 ; 1830 composants dont 183 non fermés ; 183 refus « absent des 7 dépôts », tous des noms de fichier tirés du module Gradle (`.module`) et non de l'adresse : 108 `<nom>-metadata-<version>.jar`, 75 sans version (`animation.aar`) ; « complète : non ». Servis : Google 903, Maven Central 731, `build-artifacts.signal.org` 6, portail 4, cloudsmith 2, `aesgcmprovider` 1 |
| G3 | `fermeture.json` et `bom.json` des deux projets égaux à l'octet à ceux de l'essai à sec |
| G4 | `sbom_complet` : 0 KO sur tout le cache ; `valider` sur les deux SBOM : 0 non conforme |
| G5 | BILAN du banc : 2 cas, 1735 fichiers, 211 refus ; empreinte du code `3096d921` avant et après ; les 11 autres cas de la partie B ne sont pas repassés |

**Réserves écrites d'avance** : les 183 refus de Signal ont pour raison « absent des 7 dépôts », alors que la cause est le nom de fichier du module Gradle (l'adresse réelle est dans le `.module`, lui-même dans le verrou et vérifié) : les fermer demande une retouche de l'outil, donc une décision et un dégel ; tout refus de `get` (404, redirection hors liste, erreur 5xx) devient « absent des N dépôts » ; filtres de groupe des scripts non appliqués ; `raw.githubusercontent.com/signalapp/maven/master` suit une branche (le contenu peut changer, l'empreinte le refuserait) ; dépôts Ivy non lus ; aucune construction Gradle hors réseau essayée.

## SBOM complet, conan et réglages d'hôtes : résultats du repassage (26/11/2026, 09:44 à 11:22 UTC)

Code gelé `3096d921` (commit `a82d3421`), empreinte identique au début, à la fin de la partie sans conteneur et à la fin ([suivi](resultats/repassage-3.log), 45 étapes, toutes à code 0). Avant le passage, `mettre_de_cote.py` a copié 71 couples `fermeture.json`/`bom.json` et mis de côté 33 dossiers : les 29 fermetures que leurs bancs ne refont pas d'eux-mêmes, plus 4 restes de mise au point ([mettre-de-cote-c12](resultats/mettre-de-cote-c12.log)). Images tirées par digest puis retirées. Verdicts rendus le 26/11 à 11:23:56 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| D1 | **Tenue** : 66 fermetures, 0 KO (refus retrouvés dans `bom.json`, aucun composant à la fois fermé et refusé, `bom-ref` uniques, aucun fichier sans composant, marque « complète » juste) ; 3028 refus portés par les SBOM ; 46 fermetures « complètes ». `valider` sur les SBOM à refus : 22 SBOM, 6490 composants, 0 non conforme | [sbom-complet-1](resultats/sbom-complet-1.log), [valider-formes-1](resultats/valider-formes-1.log) |
| D2 | **Tenue** : 67 fermetures avant, 66 après, 1 absente (`vendor/fumee`) ; `deps/` égal 66 sur 66 ; `fermeture.json` égal 62 sur 66, différent pour `glib`, rippled, openvino et memgraph ; `bom.json` différent 66 sur 66 ; **66 sur 66 réécrites** pendant le repassage, dont les 29 mises de côté (le défaut de C3 est levé) | [empreintes-c12](resultats/empreintes-c12.log), [reecrites-c12](resultats/reecrites-c12.log) |
| D3 | **Tenue** : sans refus, 49 fermetures aux composants égaux ; avec refus, 11 aux fermés égaux, 2 aux mêmes empreintes (PURL changées : vendor/ de chains et de ggcr), 4 différentes, celles où des fichiers s'ajoutent (`glib`, trois conan) ; 5 absentes : les restes mis de côté | [comparer-boms-c12](resultats/comparer-boms-c12.log) |
| D4 | **Tenue** : rippled 126 fichiers (923 808 755 octets), 135 composants, 9 refus (recettes absentes de ConanCenter), 1 manque ; openvino 116 fichiers, 117 composants, 1 refus (`http`), 2 manques ; memgraph 318 fichiers, 333 composants, 15 refus (12 absentes, `thrift` en `http`, `libuuid` redirigé vers un miroir SourceForge tiré au hasard, `gnu-config` en source git), 3 manques ; les trois « complète : non ». BILAN : 13 cas, 1624 fichiers, 1983 refus | [partie-b-fermer-3](resultats/partie-b-fermer-3.log) |
| D5 | **Tenue** : `glib` 8 fichiers (6 meson, 2 `.git.tar`), 3 refus (2 dépendances git sans commit, `zlib.net` en `http`) ; `postsrsd` : 5 fichiers dont l'amalgame `sqlite.org`, 0 refus | [partie-b-fermer-3](resultats/partie-b-fermer-3.log), [cmake-5](resultats/cmake-5.log) |
| D6 | **Tenue** : Gradle 116 et 1830 refus, désormais composants non fermés du SBOM ; PHP (trois cas), SFML, poetry, Pipfile, NuGet : mêmes fichiers et mêmes octets qu'au repassage 2 | [partie-b-fermer-3](resultats/partie-b-fermer-3.log) |
| D7 | **Tenue** : 19 journaux identiques au repassage 2 (horodatages neutralisés), tous les autres au même bilan. Seules changent : les lignes « fermeture » des bancs git, Ruby et images, présentes parce que leurs fermetures sont refaites ; l'ordre des compilations ; l'échantillon des paquets que Syft manque (inédits) ; `essai_fermer` (55 essais au lieu de 50) ; `valider` sur les vrais projets (5394 composants au lieu de 5180 : les 214 paquets refusés de certbot entrent dans son SBOM) ; complément (les refusés comptés en composants). Git 7 sur 7, 14 sur 14, `fsck` muet ; YAML 0 à tort | [essai-fermer-7](resultats/essai-fermer-7.log), [valider-5](resultats/valider-5.log), [git-11](resultats/git-11.log), [git-11-determinisme](resultats/git-11-determinisme.log), [ruby-4](resultats/ruby-4.log), [img-8-java](resultats/img-8-java.log), [yaml-strict-4](resultats/yaml-strict-4.log), [complement-6](resultats/complement-6.log) |
| D8 | **Tenue** : mutations 168 refus sur 168 ; commandes lancées par l'outil : `python3`, `git`, `git-remote-https` ; corpus sous strace : `python3` seul, 0 connexion | [mutations-9](resultats/mutations-9.log), [execs-5](resultats/execs-5.log), [execs-corpus-4](resultats/execs-corpus-4.log) |

**Constat** : la raison du refus de `libuuid` (memgraph) cite l'adresse du miroir SourceForge tiré au hasard, avec ses paramètres de session (`e=`, `st=`) : le `fermeture.json` de memgraph ne se reproduira donc pas à l'octet d'un passage à l'autre, alors que ses fichiers fermés, eux, sont stables.

## Gradle, dépôts relevés dans les scripts : résultats du passage (26/11/2026, 11:22 à 11:25 UTC)

Lancé après la fin du repassage 3 (le script le vérifie), code gelé `3096d921`, empreinte identique avant et après ([suivi](resultats/gradle-1.log)). Verdicts rendus le 26/11 à 11:26:21 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| G1 | **Tenue** : `gradle/gradle`, réglage 5 hôtes et 6 dépôts ; 88 fichiers (150 566 367 octets), tous par sha256 ; 116 composants dont 28 non fermés ; 28 refus (7 sans empreinte forte, 20 absents des 6 dépôts, `semver` 1.1.1 à l'empreinte fausse) ; « complète : non » | [partie-b-fermer-4](resultats/partie-b-fermer-4.log) |
| G2 | **Tenue** : `Signal-Android`, réglage 6 hôtes et 7 dépôts ; 1647 fichiers (1 825 494 425 octets), tous par sha256 ; 1830 composants dont 183 non fermés, les 183 noms de fichier tirés du module Gradle ; « complète : non » | [partie-b-fermer-4](resultats/partie-b-fermer-4.log) |
| G3 | **Tenue** : `fermeture.json` et `bom.json` des deux projets égaux à l'octet à ceux de l'essai à sec (4 sur 4), donc mêmes refus, mêmes dépôts servants | [gradle-face-essai-1](resultats/gradle-face-essai-1.log) |
| G4 | **Tenue** : `sbom_complet` 66 fermetures, 0 KO (1293 refus portés au lieu de 3028 : 1735 entrées Gradle de moins) ; `valider` : 2 SBOM, 1946 composants, 0 non conforme | [sbom-complet-2](resultats/sbom-complet-2.log), [valider-formes-2](resultats/valider-formes-2.log) |
| G5 | **Tenue** : BILAN 2 cas, 1735 fichiers, 211 refus ; empreinte `3096d921` avant et après ; les 11 autres cas de la partie B non repassés | [gradle-1](resultats/gradle-1.log) |

**Bilan** : des 1946 entrées des deux verrous Gradle, 1735 sont fermées (0 avant), chacune contre son sha256, depuis les seuls dépôts que déclarent les scripts du projet. Restent refusées, chacune avec sa raison dans le SBOM : 183 entrées de Signal dont le verrou donne le nom de fichier du module Gradle et non celui du dépôt (l'adresse est dans le `.module`, vérifié, mais l'outil ne le lit pas) ; 20 fichiers de `gradle/gradle` hors des dépôts Maven déclarés ; 7 entrées sans empreinte forte ; 1 fichier dont le seul contenu servi n'est pas celui du verrou.

**Défaut d'affichage du banc** (sans effet sur les chiffres) : `raison()` de `partie_b_fermer.py` ne ramène pas « absent des N dépôts » à une famille : le journal compte ces refus fichier par fichier.

**Vérification de la cause des 183 refus de Signal** (26/11, 11:28:30 à 11:32:43 UTC, lecture seule, ajoutée à 11:34:29 UTC ; la cause était jusqu'ici déduite de la forme des noms) : pour les 183, l'adresse construite par l'outil répond 404 sur les 6 premiers dépôts et 303 sur le portail des greffons (redirection, non suivie ici) ; le `.module` du composant est dans le verrou, et fermé ; son `files[]` donne ce nom avec une autre adresse, qui répond 200 : 180 dans le même dossier, 3 dans le dossier d'une autre version (`guava`, par exemple `../33.3.1-jre/guava-33.3.1-jre.jar` pour `33.3.1-android`, sans sha256 dans le `.module`) ; pour les 180 autres, le sha256 du `.module` est celui du verrou ; téléchargés en entier, 3 fichiers par famille et les 3 de `guava` ont le sha256 du verrou. L'essai à sec et cette vérification viennent de scripts de brouillon, hors du dépôt ; leurs journaux sont gardés tels quels : [essai à sec](resultats/gradle-essai-sec-1.log) (dépôts servants, refus un par un), [vérification](resultats/gradle-module-verif-1.log), [cas `guava`](resultats/gradle-module-cas-1.log).

## Correction 14 (adresse lue dans le module Gradle, raisons de refus) : prédictions avant passage (26/11/2026, 12:36:38 UTC)

**Décision du propriétaire (26/11)** : « Oui, faire la 14 », avec dans le même lot des raisons de refus plus justes. Code de départ : `3096d921`. Base de comparaison : relevé `apres-gradle` du cache, pris après le passage Gradle et avant toute retouche ([empreintes-apres-gradle](resultats/empreintes-apres-gradle.log), 66 fermetures).

**14. Nom de fichier du module Gradle.** Quand le nom donné par le verrou répond 404 sur tous les dépôts du réglage, et seulement dans ce cas (jamais après une empreinte fausse, ni si un dépôt a répondu autre chose), l'outil lit le module Gradle du même composant (`<artefact>-<version>.module`, nom exact, une seule fois dans le verrou, avec une empreinte forte). Ce module est vérifié contre le verrou avant d'être lu, sur le premier dépôt qui le sert. Son `files[]` doit donner pour ce nom une adresse et une seule, de l'une des deux formes mesurées : un nom nu (même dossier, 180 cas sur Signal) ou `../<version>/<fichier>` (autre version du même artefact, 3 cas `guava`). Tout le reste est refusé avec sa raison : schéma, `/` en tête, `%`, requête, `.` ou `..`, autre profondeur, forme inattendue de `variants` ou de `files`, aucune adresse ou plusieurs. Le fichier est pris sur le dépôt qui a servi le module, écrit sous son vrai chemin, et vérifié contre l'empreinte du verrou, seule preuve : le sha256 du module n'est pas utilisé (il manque pour `guava`). Preuve « sha256+adresse du .module », et note dans le SBOM (`supply-chain:note`) : module lu, nom du verrou, adresse. Hors lot : `available-at` et dépôts Ivy.

**Raisons de refus.** Une redirection hors de la liste est refusée sous l'adresse demandée (« redirection hors de la liste revue depuis … »), sans la cible : le miroir SourceForge tiré au hasard rendait la raison de `libuuid` différente à chaque passage. Gradle : « absent des N dépôts » seulement si tous ont répondu 404 ; sinon « non servi par les N dépôts du réglage (404 : n ; 503 : n ; …) ». Le banc compte ces familles à part (`raison()` de `partie_b_fermer.py`).

**Essais** : 56 dans `essai_fermer` (un neuf, `test_gradle_module`, et `test_redirection` renforcé), vus rouges sur `3096d921` (2 échecs), verts sur le brouillon ; le faux réseau sait rendre un code d'erreur ; mutations : 174 refus sur 174 (6 neufs). Collisions vérifiées à sec : les 183 cibles sont absentes du verrou sous leur nom et aucune n'est partagée.

**Essai à sec du brouillon** (empreinte `304aea5b`, 12:15:14 à 12:28:20 UTC, deux tours, sortie à part) : les deux tours égaux à l'octet pour les trois cas ; `gradle/gradle` égal au cache ; `sbom_complet` 0 KO ; `valider` 6 SBOM, 4558 composants, 0 non conforme.

**Repassage** : le même script de bout en bout (`repassage-4`, journaux neufs), avec `mettre_de_cote.py c14` au départ.

| Prédiction | Énoncé |
|---|---|
| H1 | Signal : 1830 fichiers sur 1830 (1 906 848 096 octets), 1647 prouvés par sha256 et 183 par « sha256+adresse du .module » (180 dans leur dossier, 3 `guava` dans celui d'une autre version) ; 1830 composants, 0 refus, **« complète : oui »** |
| H2 | `gradle/gradle` : inchangé, `fermeture.json` et `bom.json` égaux à l'octet à ceux du passage Gradle (88 fichiers, 28 refus, mêmes raisons : aucun des 20 absents n'a de module dans le verrou) |
| H3 | memgraph : `libuuid` refusé « redirection hors de la liste revue depuis https://downloads.sourceforge.net/project/libuuid/libuuid-1.0.3.tar.gz » ; c'est la seule ligne qui change dans `fermeture.json` et dans `bom.json` |
| H4 | Les trois cas égaux à l'octet à l'essai à sec ; BILAN de la partie B fermée : 13 cas, 3542 fichiers, 65 refus (1624 et 1983 au repassage 3, avant les dépôts Gradle) |
| H5 | `empreintes` (apres-gradle face à apres-c14) : 66 et 66, **64 égales à l'octet**, 2 différentes (Signal, memgraph), 0 absente ; `deps/` égal partout ; `--reecrites` : 66 sur 66 |
| H6 | `comparer_boms` : seule Signal a des composants fermés différents (183 de plus) ; ailleurs, égaux |
| H7 | `sbom_complet` : 66 fermetures, 0 KO, 1110 refus portés, 47 « complètes » ; `valider` sur les SBOM à refus : 22 SBOM, 6490 composants, 0 non conforme |
| H8 | Mêmes bilans qu'au repassage 3 ailleurs (corpus, vrais projets 3295 et 25 192, `sample-app` 9 sur 9, schéma, hors réseau, complément, inédits, partie B, git 7 sur 7 et 14 sur 14, Ruby, CMake, vendor/, pip par git, conan, images, YAML 0 à tort) ; essais 56 et 13 ; mutations 174 sur 174 ; commandes `python3`, `git`, `git-remote-https` ; corpus sous strace : `python3` seul, 0 connexion |

**Réserves écrites d'avance** : le fichier `guava` d'une autre version est écrit dans le dossier de cette version, mais sa PURL reste celle du composant qui le nomme dans le verrou (`@33.3.1-android`, `file_name=guava-33.3.1-jre.jar`) ; un dépôt qui flanche (5xx) donne « non servi » sans repli sur le module, et cette raison ne se reproduit pas ; aucune construction Gradle hors réseau n'est essayée : on sait que les fichiers sont fermés et vérifiés, pas que Gradle s'en contente.

## Correction 14 : résultats du repassage (26/11/2026, 12:37 à 14:16 UTC)

Code gelé `304aea5b` (commit `feefa79c`), empreinte identique au début, à la fin de la partie sans conteneur et à la fin ([suivi](resultats/repassage-4.log), 45 étapes, toutes à code 0). `mettre_de_cote.py c14` : 66 couples copiés, 29 fermetures mises de côté puis refaites. Verdicts rendus le 26/11 à 14:21:18 UTC. Les mesures faites à part, hors des contrôles prévus, sont signalées comme telles ([verif-c14-1](resultats/verif-c14-1.log), [verif-c14-2](resultats/verif-c14-2.log), scripts de brouillon hors du dépôt).

| Prédiction | Verdict | Journal |
|---|---|---|
| H1 | **Tenue** : Signal 1830 fichiers sur 1830 (1 906 848 096 octets), 1647 par sha256 et 183 par « sha256+adresse du .module » (180 dans leur dossier, 3 `guava` dans celui d'une autre version : partage recalculé du `fermeture.json`, mesure à part) ; 1830 composants, 0 refus, **« complète : oui »** | [partie-b-fermer-5](resultats/partie-b-fermer-5.log), [verif-c14-2](resultats/verif-c14-2.log) |
| H2 | **Tenue** : `gradle/gradle` égal à l'octet au passage Gradle et à l'essai à sec (88 fichiers, 28 refus) | [empreintes-c14](resultats/empreintes-c14.log), [verif-c14-1](resultats/verif-c14-1.log) |
| H3 | **Tenue** : `libuuid` refusé « redirection hors de la liste revue depuis https://downloads.sourceforge.net/project/libuuid/libuuid-1.0.3.tar.gz » ; seule cette ligne change dans `fermeture.json` et dans `bom.json` de memgraph | [verif-c14-1](resultats/verif-c14-1.log) |
| H4 | **En partie** : BILAN 13 cas, 3542 fichiers, 65 refus, comme prédit ; `gradle/gradle` et memgraph égaux à l'octet à l'essai à sec ; Signal : `bom.json` égal, mais `fermeture.json` différent d'**une adresse** : `nativeruntime-dist-compat-1.0.18.jar` (159 Mo) pris sur cloudsmith, déclaré après Maven Central, au lieu de Maven Central, même sha256. Cause probable, non mesurée pendant le passage : Maven Central répond 429 (trop de requêtes) à ce fichier, vu à 14:20 UTC, alors que son `.pom` et un autre fichier répondent 200 | [partie-b-fermer-5](resultats/partie-b-fermer-5.log), [verif-c14-1](resultats/verif-c14-1.log), [verif-c14-2](resultats/verif-c14-2.log) |
| H5 | **En partie** : 66 et 66, 64 égales à l'octet, 2 différentes (Signal, memgraph), 0 absente ; 66 sur 66 réécrites. L'énoncé disait « `deps/` égal partout » : vrai pour `deps/`, mais le contrôle compte avec `deps/` le fichier `maven-sommes/checksums.sha256`, différent pour Signal (183 sommes de plus, suite de H1), ce que l'énoncé n'annonçait pas | [empreintes-c14](resultats/empreintes-c14.log), [reecrites-c14](resultats/reecrites-c14.log) |
| H6 | **Non tenue** : le contrôle nommé rend 15 fermetures aux fermés « DIFFÉRENTS ». Cause : `comparer_boms.py` compare tous les composants d'avant aux seuls fermés d'après ; écrit pour le lot 12, où les SBOM d'avant n'avaient pas de refusés, il n'a pas été passé à l'essai à sec de ce lot. Sur le fond : 64 `bom.json` égaux à l'octet (H5) ; mesure à part, fermés d'avant face aux fermés d'après : 65 égaux, Signal seul différent (1647 puis 1830, 183 nouveaux, 0 disparu) | [comparer-boms-c14](resultats/comparer-boms-c14.log), [verif-c14-1](resultats/verif-c14-1.log) |
| H7 | **Tenue** : `sbom_complet` 66 fermetures, 0 KO, 1110 refus portés, 47 « complètes » ; `valider` : 22 SBOM, 6490 composants, 0 non conforme | [sbom-complet-3](resultats/sbom-complet-3.log), [valider-formes-3](resultats/valider-formes-3.log) |
| H8 | **Tenue** : 28 journaux identiques au repassage 3, les autres au même bilan ; seules changent l'ordre des compilations et des téléchargements, et, dans des cas d'échec attendu, le nombre de requêtes servies ou refusées avant l'échec (uv-docker : 6, 7, 20 puis 0 servies ; pnpm-ni : 348, 296, 174 puis 164 refusées, déjà variables aux passages précédents) ; essais 56 et 13, mutations 174 sur 174, mêmes commandes, corpus sous strace : `python3` seul, 0 connexion | [essai-fermer-8](resultats/essai-fermer-8.log), [mutations-10](resultats/mutations-10.log), [img-9-uv](resultats/img-9-uv.log), [img-9-pnpm](resultats/img-9-pnpm.log), [execs-corpus-5](resultats/execs-corpus-5.log) |

**Constat** : l'adresse notée dans `fermeture.json` dépend de la route (un dépôt qui limite ses clients passe la main au suivant), pas le contenu : `bom.json` et les sha256 sont les mêmes. Signal-Android est la première fermeture Gradle complète, 1830 fichiers sur 1830, chacun vérifié contre le verrou et pris sur un dépôt que le projet déclare. Journaux de l'essai à sec archivés : [tour 1](resultats/essai-sec-c14-1.log), [tour 2](resultats/essai-sec-c14-2.log), [contrôles](resultats/essai-sec-c14-controles.log).

**Contrôle corrigé après coup** (26/11, 14:22:04 UTC, commit séparé, hors des verdicts ci-dessus, qui restent tels quels) : `comparer_boms.py` compare désormais les fermés d'avant aux fermés d'après. Relancé sur `c14` ([comparer-boms-c14-2](resultats/comparer-boms-c14-2.log)) : 16 fermetures aux fermés égaux, Signal seule différente, 49 sans refus égales. Pour le lot 12, rien ne change par construction : ses SBOM d'avant n'avaient aucun composant non fermé (0 dans les 71 de la copie `c12`). Relancé sur `c12` ([comparer-boms-c12-2](resultats/comparer-boms-c12-2.log)), il rend 6 « DIFFÉRENTS » et non 4, parce que le cache a changé depuis : `java-gradle` et `java-signal` ont été refaites par le passage Gradle et par la 14 ; ce journal n'est donc pas comparable à celui du lot 12.

## Tâche Tekton `fermer-gomod`, à sec : prédictions avant passage (26/11/2026, 14:49:16 UTC)

Après la correction 14, la suite prévue était : la tâche Tekton, puis le SBOM signé publié. Ce lot ne fait que la tâche, pour Go seulement, et **à sec** : rien n'est appliqué, ni dans le cluster ni dans Zot, et aucun script de brique n'est lancé. `fermer.py` reste gelé à `304aea5b`. Le SBOM signé publié vient après.

**Ce qui est écrit** :
- [`tache/fermer-gomod.yaml`](tache/fermer-gomod.yaml) remplace `prefetch-gomod` (brique 03, F2). Elle garde la même interface, la même image d'outils, déjà dans la liste revue (`68e0ae70`), et le même pod runc restricted, sans secret. Seul l'outil change : `fermer.py` au lieu de Hermeto.
  - Le code arrive par une ConfigMap immuable, nommée d'après son contenu : `fermer-8e5b9268b6`, 8 fichiers, 145 390 octets, 13 % du plafond.
  - Le script contrôle l'empreinte du code avant tout accès au réseau.
  - L'interpréteur est celui de la clôture nix de l'image, appelé par son chemin. Ce n'est pas le venv de Hermeto, que le `PATH` de l'image met en tête.
- [`tache.py`](tache.py) et [`tache.sh`](tache.sh) rendent la tâche, extraient la racine de l'image et rejouent le pas sans cluster. Le pas est lancé comme kubelet et Tekton le feraient :
  - racine en lecture seule ;
  - ConfigMaps montées par des liens `..data` ;
  - `/tmp` et le workspace inscriptibles ;
  - utilisateur 65532, sans entrée passwd ;
  - variables de l'image, puis celles du pas ;
  - script extrait de la tâche rendue, avec ses substitutions Tekton.

**Mise au point, hors chiffres** ([rendu](resultats/tache-rendre-1.log), [racine](resultats/tache-racine-1.log)) :
- **Face à `prefetch-gomod`.** Les params, les workspaces, les résultats et le `securityContext` sont égaux. La tâche ajoute un volume et son montage (`code` sur `/etc/fermer`) et retire `HERMETO_GOMOD__PROXY_URL`. Le script perd 2 lignes, celles de Hermeto, et en gagne 5.
- **Racine.** Elle vient du layout OCI local de l'image (`~/.cache/supply-chain-poc/03/f2/outils-a.tar`, lu sans être modifié). Le digest du manifeste est celui qu'épingle `prefetch.sh`, et chaque blob est vérifié : 6 couches, 28 418 entrées. L'image n'a pas de `/usr/bin/git`. C'est pourtant le chemin que `fermer.py` appelle pour les dépendances git ; Go n'est pas concerné.
- **Empreinte.** `304aea5b` dépend de l'ordre des fichiers. C'est l'ordre de `cat fermer.py verrous/*.py` sous `fr_FR.UTF-8` : `au_dela`, `autres`, `commun`, `__init__`, etc. En locale C, la même commande donne `6cde236c`. La tâche nomme donc les fichiers un à un, dans cet ordre.
- **Consommateur.** `construire-image` lit la fermeture par `GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download`. L'image de build fixe `GOFLAGS=-mod=readonly` et `GOSUMDB=off` : c'est ce que dit le `Dockerfile.builder` de cette branche, mais le digest `8c11e856` n'a pas été relu. Notre fermeture range Go sous `deps/go/…`. Le chemin diffère, mais le contenu a le même format (`<module>/@v/<version>.zip` et `.mod`), sans `.info` ni `list`.

**Ajouts du banc, déclarés :**
- Le dépôt Forgejo est remplacé par un dépôt nu local (`GIT_CONFIG_COUNT`, `url.file:///depots/sample-app.git.insteadOf`). Il est fait des fichiers de `poc/sample-app`, en deux commits datés : le premier tel quel, le second avec l'empreinte `h1` du zip de chi changée dans `go.sum`.
- `/etc/resolv.conf`, `/etc/hosts`, `/dev` et `/proc` sont ceux du poste.
- Pour les essais seulement, `/usr/bin/git` est le git nix de l'image, monté par le banc.
- Les fichiers montés appartiennent à 65532, et non à root ; ils sont en lecture seule.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **T1** Passage 1, avec le réseau du poste. Code 0. Ligne `fermer.py 304aea5bfef31bea ; Python 3.13.12 ; git version 2.51.2 ; commit <c1>`, puis `2 fichiers, … octets, 1 composants, 0 refusés`. Fermeture de 4 fichiers : `bom.json`, `fermeture.json`, `deps/go/github.com/go-chi/chi/v5/@v/v5.2.3.zip` et `.mod` ; pas de `maven-sommes/`. Résultats : `CHAINS-GIT_URL` vaut le dépôt, `CHAINS-GIT_COMMIT` vaut c1. Aucun échec d'écriture sur la racine en lecture seule | `tache.sh passage 1` | haute |
| **T2** Passage 2. Arbre égal à l'octet au passage 1, `bom.json` compris. Le digest de publication est égal pour les deux passages ; il est calculé par la commande de `publier-fermeture` : un fichier par couche, `bom.json` hors des couches, date fixe, layout OCI local. 3 couches. `fermeture.json` a pour clés `fichiers`, `go.mod` et `refus`, et ses 2 adresses sont toutes sous `https://proxy.golang.org/` | `tache.sh passage 2`, `tache.sh comparer 1 2` | haute |
| **T3** Refus du script, 8 cas. Commit court, commit non hexadécimal, dépôt hors de Forgejo, dépôt sans `.git`, workspace déjà rempli, code altéré d'un octet : code 1, message du script, rien de cloné, aucun résultat, rien d'écrit. Commit absent du dépôt : code non nul, dépôt cloné, aucun résultat, rien d'écrit. `go.sum` altéré : code 2 (rendu par `fermer.py`), une ligne `REFUS` pour chi v5.2.3, aucun résultat ; le zip n'est pas écrit, mais le `.mod`, `bom.json` et `fermeture.json` le sont | `tache.sh cas` | haute ; moyenne pour les fichiers écrits du dernier cas |
| **T4** Consommateur, hors réseau. Commande du Dockerfile de `construire-image` (sha256 `d56985c1` contrôlé), variables de `Dockerfile.builder`, Go 1.26.10 de l'image. La fermeture de Hermeto (`f-1` du service, 03/11) et la nôtre, où seul le chemin de `GOPROXY` change, donnent **le même binaire**, avec le code 0. Zip altéré d'un bit : échec (`checksum mismatch`). Zip et `.mod` de chi égaux entre Hermeto et nous | `tache.sh consommer` | moyenne à haute (pas de `.info` ni de `list`) |
| **T5** Essais dans l'image, hors réseau : Python 3.13.12 (le poste a 3.14.4), git 2.51.2 (le poste a 2.53.0), utilisateur 65532. `essai_fermer` : 56 OK. `essai_lecteurs` : 13 OK. Mutations : 174 refus, 174 tenus. `essai_yaml` n'est pas lancé : son témoin PyYAML n'est pas dans la clôture nix | `tache.sh essais` | moyenne (autre interpréteur, autre git) |

**Réserves écrites d'avance :**
- **Politique réseau.** `prefetch-sortie` sélectionne les pods par `tekton.dev/task: prefetch-gomod` et ouvre tout le 443 public. Sous un autre nom, la tâche n'a aucune sortie. Sous le même nom, la liste d'hôtes n'est tenue que par `fermer.py`.
- **Écarts avec le service.** Le Go de la répétition (1.26.10, image de prefetch) n'est pas celui de l'image de build, qui n'a pas été relue. BuildKit n'est pas rejoué : seule la commande l'est. Le dépôt est local.
- **Hors de ce lot.** Pod, image dans Zot, signature de la tâche, liste revue, `taches.yml` : rien de tout cela ne se fait sans l'accord du propriétaire. Faisable n'est pas adopté.

**Prédiction ajoutée après `consommer-2` (26/11/2026, 14:55:10 UTC, avant son passage).** T4 ne couvre que le mode « proxy fichier » (`GOPROXY=file://…`), celui de `construire-image`, de `04/Dockerfile` et de `10/rebuild.sh`. Un second mode existe : `preparer-deb` et `preparer-rpm` copient `deps/gomod/pkg/mod` dans `/tmp/gomod`, puis lancent `go mod vendor && go mod verify` avec `GOPROXY=off GOFLAGS=-mod=mod`, dans l'image `@PREFETCH@`, celle de notre racine. Ajouté au banc : `tache.sh cachemod`, qui reprend ces lignes telles quelles dans le YAML, et `tache.sh verif`, qui journalise les lectures faites jusqu'ici à la main.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **T6** Mode « cache de modules », hors réseau, utilisateur 65532, lignes de `preparer-deb` (identiques à celles de `preparer-rpm`). La fermeture de Hermeto (`f-1`) passe avec le code 0. La nôtre, rangée au chemin de Hermeto (`deps/go/*` sous `cache/download`, donc seulement `.zip` et `.mod`, sans `.info`, `.ziphash`, `list` ni `.lock`), passe aussi avec le code 0, et son `vendor/` est égal à l'octet à celui de Hermeto | `tache.sh cachemod` | moyenne (Go doit recalculer `.ziphash` dans la copie) |

## Tâche Tekton `fermer-gomod`, à sec : résultats (26/11/2026, 14:49 à 14:55 UTC)

`fermer.py` est resté à `304aea5b` : l'empreinte a été contrôlée par le script de la tâche à chaque passage. Le banc a été corrigé une fois, dans un commit séparé (`7dadbcde`) ; la correction est décrite à T4. Le mode « cache de modules » (T6) a été ajouté après coup, avec sa prédiction commitée avant son passage (`757fff4d`). Les lectures faites d'abord à la main sont journalisées dans [verif-1](resultats/tache-verif-1.log). Verdicts rendus le 26/11 à 14:56:20 UTC.

**Erratum.** La fermeture de Hermeto prise comme témoin, `f-1`, date du passage du service du **23/11** (21:38 UTC, `f2-prefetch-1-prefetch.log`). Les prédictions et les journaux `consommer-1` et `consommer-2` disent à tort « 03/11 ».

| Prédiction | Verdict | Journal |
|---|---|---|
| **T1** | **En partie.** Le code, la ligne des versions, les 4 fichiers, l'absence de `maven-sommes/` et les résultats sont comme prédit, et rien n'échoue sur la racine en lecture seule. Seul écart : `fermer.py` compte **2** composants, et non 1 : le module de sample-app lui-même (`pkg:golang/example.com/supply-chain/sample-app`), puis chi | [passage-1](resultats/tache-passage-1.log), [verif-1](resultats/tache-verif-1.log) |
| **T2** | **Tenue.** Les deux arbres sont égaux (empreinte `58819554`) et le digest de publication est le même, `sha256:91683b1e…`, avec 3 couches. `fermeture.json` a les clés `fichiers`, `go.mod` et `refus`, et 2 adresses sous `proxy.golang.org`. Cela montre la stabilité d'un passage à l'autre, rien de plus. La question de la route (H4 de la correction 14) n'a pas d'objet pour Go, qui n'a qu'un hôte ; elle reste ouverte pour Maven et Gradle | [passage-2](resultats/tache-passage-2.log), [comparer-1](resultats/tache-comparer-1.log) |
| **T3** | **Tenue**, 8 cas sur 8. Les six premiers sortent avec le code 1, avant tout clone, sans résultat ni fichier écrit. Commit absent : code 128, dépôt cloné, rien d'écrit. `go.sum` altéré : code 2, une ligne `REFUS` « empreinte h1 fausse » pour chi. Le zip n'est pas écrit ; le `.mod`, `bom.json` (« complète : non », 1 refus) et `fermeture.json` le sont | [cas-1](resultats/tache-cas-1.log), [verif-1](resultats/tache-verif-1.log) |
| **T4** | **Non tenue.** Les deux constructions échouent au même endroit : `pattern all:web/dist: no matching files found`. `main.go` embarque `web/dist`, qu'en service `preparer-entrees` tire de Zot. Le banc ne le fournissait pas : c'est un défaut du banc. **Mesure à part, après correction** (le `web/dist` de `sample_app.py`, contrôlé par ses empreintes) : Hermeto et nous donnent le même binaire, `e3749c68`, avec le code 0. Zip altéré d'un bit : `zip: checksum error`, et non `checksum mismatch`, parce que l'altération casse le zip avant que `go.sum` soit lu. Zip valide au contenu changé (cas ajouté) : `SECURITY ERROR`, refusé par `go.sum`. Comme les zip de Hermeto et les nôtres sont identiques, cela montre seulement que `.zip` et `.mod` suffisent en mode proxy fichier | [consommer-1](resultats/tache-consommer-1.log), [consommer-2](resultats/tache-consommer-2.log) |
| **T5** | **Tenue.** Dans l'image : `essai_fermer` 56 OK, `essai_lecteurs` 13 OK, mutations 174 sur 174 | [essais-1](resultats/tache-essais-1.log) |
| **T6** | **Tenue.** Hermeto, et nous au chemin de Hermeto : code 0, `vendor/` de 17 fichiers, même empreinte `4f45e31b`, « all modules verified ». Go recalcule dans la copie ce qui manque (`.ziphash`, `.info`, `list`) | [cachemod-1](resultats/tache-cachemod-1.log) |

**Constat.** Une tâche Tekton qui garde l'interface, l'image et le pod de `prefetch-gomod` produit avec `fermer.py`, dans les conditions du pod, une fermeture Go stable d'un passage à l'autre. Les deux modes de consommation du service la lisent sans écart avec Hermeto, **à condition qu'elle soit rangée au chemin de Hermeto** (`deps/gomod/pkg/mod/cache/download`) et non sous `deps/go`. Rien n'a été appliqué : la tâche n'a tourné ni dans un pod, ni dans le cluster. Faisable n'est pas adopté.

### Carte de bascule (relevé du 26/11, rien de modifié)

**Consommateurs du chemin Go de Hermeto, par mode :**

| Mode | Fichier | Lu ou mesuré |
|---|---|---|
| Proxy fichier (`GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download`) | 08 `politique/taches/construire-image.signee.yaml` (Dockerfile contrôlé par son sha256 `d56985c1`) | lu, rejoué (T4) |
| | 04 `Dockerfile` l. 8 | trouvé par grep : même ligne |
| | 10 `outils/rebuild.sh` l. 109 | trouvé par grep |
| Cache de modules (`cp deps/gomod/pkg/mod`, `GOPROXY=off`) | 06 `deb/preparer-deb.yaml` l. 162 et sa version signée | lu, rejoué (T6) |
| | 05 `construction/preparer-rpm.yaml` l. 142 et sa version signée | lu, lignes identiques |
| Lecture directe du zip | 13a `licences.py` l. 171 | trouvé par grep |
| Non classés | 06 `rejeu/rebuild_deb.sh`, 07c `banc-hote.sh`, 08 `voie-d.sh`, et les bancs de 03, 04 et 13a | trouvés par grep seulement, non lus |

**Garde-fous liés au nom `prefetch-gomod`.** Aucun n'a été exercé ; sous un autre nom, chacun arrête la tâche ou la prive de sortie :
- 08 `politique/prefetch-sortie.yaml` : la CiliumNetworkPolicy sélectionne `tekton.dev/task: prefetch-gomod` ; c'est la seule sortie 443 publique ;
- 08c `politiques/cilium-sortie/builds-sans-internet.yaml` l. 31 : l'exception au refus de toute sortie publique ;
- 08 `politique/porte/porte.rego` l. 181 (et `porte_test.rego`) : la fermeture doit venir d'une tâche nommée exactement `prefetch-gomod`. Le banc de la porte Kyverno reprend cette règle.

**À changer quel que soit le nom** :
- 08 `porte/taches.yml` l. 39 : nouveau digest de bundle dans la liste revue ;
- 03 `prefetch.sh`, étape `taches` : rendu et signature ;
- 06 `fermetures/prefetch-gomod*.yaml` : copie de la version 2 pour deb ;
- 08 `selecteurs.jq`, `preuves.sh`, 05 `s1*.patch`, 08c `sortie-builds.sh` : à relire.

**Ce qui ne change pas** : `publier-fermeture` publie la fermeture telle quelle, et son digest est stable (T2). Ses couches changent : `fermeture.json` remplace le `.build-config.json` de Hermeto. Le texte « SBOM de Hermeto non publié » ne serait plus juste.

**Objet neuf** : la ConfigMap `fermer-8e5b9268b6`, immuable, dans `builds`.

**Réserves :**
- `metadata.component` du SBOM vaut `depot`, le nom du dossier de clone : c'est à corriger dans la tâche avant le SBOM signé, sans retoucher `fermer.py`.
- L'image n'a pas de `/usr/bin/git`, que `fermer.py` appelle pour les dépendances git : sans effet sur Go, bloquant pour les langages à dépendances git.
- Pour les autres langages, il faut décider où vit le réglage relu (hôtes, dépôts Maven), qui doit rester hors des sources du projet.
- Dans la répétition, les fichiers appartiennent à 65532 et non à root. Le Go est celui de l'image de prefetch, et non celui de l'image de build, qui n'a pas été relue. BuildKit n'est pas rejoué.

**Reste à décider avant tout pod** (rien de tout cela sans accord) :
- le chemin de Go ;
- le nom de la tâche ;
- la livraison du code : ConfigMap immuable comme ici, ou image dérivée sans Hermeto, construite par la plateforme ;
- le pod d'essai, puis la signature et la liste revue.

**Prédiction ajoutée après les verdicts (26/11/2026, 14:59:47 UTC, avant son passage).** Le constat ci-dessus dit plus que la mesure. En mode proxy fichier, T4 a mesuré `deps/go` avec un `GOPROXY` modifié. Le chemin de Hermeto n'a été mesuré qu'en mode cache (T6). Le cas direct est ajouté : `tache.sh chemin`. Il range nos `.zip` et `.mod` sous `deps/gomod/pkg/mod/cache/download` et lance la commande du Dockerfile sans retouche. Dans le même journal, une lecture compare les octets de `marked` chez Hermeto et chez nous.

**Lecture ajoutée.** Les étapes `assemblage` de deb et rpm lisent aussi npm, à plat : `$e/sources/deps/npm/marked-<version>.tgz`, chemin produit par la version 2 de `prefetch-gomod` (06, `paquets` gomod et npm). `licences.py` (l. 173) le lit aussi à plat. Le code gelé, lui, range npm sous `deps/npm/<nom>/-/<fichier>` (`fermer.py`, l. 637). T6 couvre les lignes Go de l'étape, pas l'étape entière.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **T7** Proxy fichier, commande du Dockerfile sans retouche, nos fichiers au chemin de Hermeto : code 0 et binaire `e3749c68`, celui de `consommer-2` | `tache.sh chemin` | haute |

**T7 : Tenue** (26/11/2026, 14:59:56 à 15:00:01 UTC, [chemin-1](resultats/tache-chemin-1.log)). Nos `.zip` et `.mod` sont rangés au chemin de Hermeto, et la commande du Dockerfile reste sans retouche : code 0, binaire `e3749c68`, le même que celui de Hermeto. Lecture du même journal : `marked-16.4.1.tgz` a les mêmes octets chez Hermeto (`f-hote`, à plat) et chez nous (`deps/npm/marked/-/`, fermeture sample-app en cache, faite par un code antérieur à `304aea5b`).

**Constat corrigé** (il remplace celui des résultats ci-dessus). Une tâche Tekton qui garde l'interface, l'image et le pod de `prefetch-gomod` produit avec `fermer.py`, dans les conditions du pod, une fermeture Go stable d'un passage à l'autre. Rangée au chemin de Hermeto, elle donne le même résultat que Hermeto avec les deux consommateurs Go du service, sans toucher à ces consommateurs :
- proxy fichier, commande sans retouche : T7 ;
- cache de modules, lignes Go de deb et rpm : T6.

Ce qui reste à mesurer :
- **npm.** Les étapes de deb et rpm, `rebuild_deb.sh` et `licences.py` lisent npm à plat (`deps/npm/<nom>-<version>.tgz`), alors que `fermer.py` le range sous `deps/npm/<nom>/-/`. Le nom à plat d'un paquet à portée (`@scope/nom`) chez Hermeto n'est pas relevé.
- **Pod et cluster.** Rien n'a tourné dans un pod ni dans le cluster.

**Ce que demande chaque voie :**
- **A. `fermer.py` adopte l'arborescence de Hermeto pour ce que le service consomme** (Go sous `deps/gomod/pkg/mod/cache/download`, npm à plat). Aucun consommateur ne change. Prix : un dégel de `fermer.py`, les bancs qui lisent `deps/go` ou `deps/npm/<nom>/-/` (`sample_app.py`, `hors_reseau.py`…) rebranchés avant le gel, prédictions, puis un repassage complet (environ 100 min, comme le repassage 4). Ce dégel peut porter aussi `/usr/bin/git`, absent de l'image. Le nom racine du SBOM se règle dans la tâche.
- **B. Les consommateurs changent de chemin.** Les tâches signées de 05, 06 et 08 sont touchées, avec leurs empreintes épinglées (Dockerfile `d56985c1`), ainsi que 04, 10 et 13a. Tout cela est sous `poc/bricks/**`, terrain de l'autre session.

## Correction 15 (arborescence de Hermeto pour ce que le service consomme, git nommé) : prédictions avant passage (26/11/2026, 15:56:06 UTC)

**Décision du propriétaire (26/11)** : « A : celle de Hermeto ». `fermer.py` adopte l'arborescence de Hermeto pour ce que le service consomme, Go et npm ; aucun consommateur du service ne change. Code de départ : `304aea5b`. Base de comparaison : le relevé `apres-c14`, pris à la fin du repassage 4.

**15. Arborescence de Hermeto 0.64.0**, lue dans son code (`npm/resolver.py`, `npm/utils.py`) et mesurée côté consommateurs (T6, T7) :
- **Go** : `deps/gomod/pkg/mod/cache/download/<module échappé>/@v/<version>.zip` et `.mod`, au lieu de `deps/go/…`. Ni `.info`, ni `.ziphash`, ni `list`, ni `.lock` : T6 et T7 ont montré qu'aucun des deux consommateurs n'en a besoin.
- **npm** : les archives du registre lues dans un `package-lock`, sur les deux hôtes que Hermeto classe « registry » (`registry.npmjs.org`, `registry.yarnpkg.com`, pas `npm.jsr.io`), deviennent `deps/npm/<nom>-<version>.tgz`, avec le `@` de tête ôté et `/` changé en `-`. La règle, lue dans le code de Hermeto, a été observée à l'essai à sec sur deux vrais projets, paquets à portée compris (voir plus bas).
- **Inchangé** : yarn 1, yarn 2+, pnpm, JSR, adresses https et dépendances git gardent leur arborescence. Hermeto les range autrement ou ne les a pas, et aucun consommateur du service ne les lit.
- **Collision** : deux archives différentes pour un même nom à plat sont toutes refusées, avant tout téléchargement, avec une raison triée qui ne dépend pas de l'ordre (« nom à plat de Hermeto partagé : … »). Relevé à sec sur le cache : 0 collision sur 5 167 noms à plat, tous verrous confondus.
- Le nom npm passe le même contrôle qu'avant la mise à plat : un nom `..` reste refusé.

**git nommé** (porté par ce dégel, comme l'annonçait la description de A dans la section précédente) : `fermer.py` lance `FERMER_GIT` (chemin absolu) ou, à défaut, `/usr/bin/git`, jamais une recherche dans le `PATH`. Un chemin relatif ou absent donne un refus, et non plus un plantage. Les aides des essais lancent le même git.

**SBOM** : `bom.json` ne porte aucun chemin de fichier, il ne change pas.

**Bancs rebranchés avant le gel** :
- le serveur npm de `hors_reseau.py`, `sample_app.py` et `hors_reseau_git.py` sert par une table adresse → archive lue dans `fermeture.json`, et ne suppose plus que l'arborescence recopie les adresses du registre ;
- `GOPROXY` suit le nouveau chemin, et les motifs d'altération de `hors_reseau.py` aussi ;
- `empreintes.py --comparer` compare aussi `deps/` par contenu, chemins ignorés ;
- `comparer_fermetures.py`, neuf, compare `fermeture.json` d'avant et d'après en ignorant les chemins, et classe les chemins changés.

**Essais** : 61 dans `essai_fermer` (5 neufs : `test_binaire_git`, et `Arborescence` pour Go, npm, yarn inchangé et collision). Vus rouges sur `304aea5b` : 3 échecs, et 9 erreurs, faute de `F.GIT`. Verts sur le brouillon, avec le Python 3.13.12 du dépôt. Un essai ancien a servi : la mise à plat rendait anodin le nom hostile `..`, d'où le contrôle gardé. Mutations : 177 refus sur 177, dont 3 neufs.

**Essai à sec du brouillon** (empreinte `2c396824`, 26/11 de 15:27:19 à 15:41:03 UTC). Les bancs du brouillon ont tourné avec un **cache fantôme** : `syft_source.CACHE` était fixé avant leur import, et seules les sources des sept projets touchés y avaient été recopiées. Le cache des bancs n'a été que lu. Journaux archivés : `essai-sec-c15-*`.
- **Vrais projets** (`reel.py`, Hermeto relancé) : npm et pnpm 4 cas, 2 080 fichiers retrouvés ; Go et cargo 4 cas, 10 950 ; yarn 661 identiques. 0 KO, 0 absent.
- **Arborescence observée face à Hermeto** : pour `npm-setup-node` et `npm-cache`, nos `deps/npm` et les siens sont identiques, chemins et octets, 474 sur 474 et 584 sur 584, dont 22 paquets à portée. Pour Go, chaque chemin commun a les mêmes octets (59 pour `go-oras`, 76 pour `go-yq`). Nos fichiers en plus sont des modules de `go.sum` que Hermeto ne télécharge pas, comme avant. Hermeto a en plus `.info`, `.ziphash`, `list`, `.lock` et les tuiles sumdb. Il range pnpm sous `deps/pnpm/npm/` à plat ; c'est hors de la décision, et rien ne change pour pnpm.
- **Hors réseau, sample-app, dépôts git** : verdicts identiques au repassage 4. Ne diffèrent que des messages déjà variables (paquet cité par `pnpm-ni`, ordre de compilation), les chemins du cache fantôme et le nouveau chemin Go dans le message de sample-app. La taille déballée du banc git augmente de 9 octets par dépôt : c'est l'écart de longueur entre `brouillon-c15-cache` et `fermetures`, que le réglage git écrit en chemin absolu.
- **Faux départ** : le premier lancement de sample-app a échoué, parce que le banc calcule ses sources depuis son propre emplacement, et cet emplacement ne tient pas depuis un brouillon placé dans `~/.cache`. Relancé avec ce seul chemin fixé : 9 sur 9, binaire `99ddc97c`.
- **Contrôles** :
  - `comparer_fermetures` (cache des bancs face au cache fantôme) : 8 fermetures égales hors chemins avec chemins changés, Go 167 et npm à plat 1 069 ; 6 égales avec les mêmes chemins (pnpm, yarn, `npm-positif`, cargo) ;
  - `bom.json` égal à l'octet pour les 14 fermetures refaites ;
  - le marqueur interne de mise à plat ne paraît dans aucune sortie ;
  - `empreintes --comparer` a été essayé sur `apres-c12` face à `apres-c14` : le détail par contenu rend 66 « deps par contenu égal ».
- **Deux défauts du rebranchement, trouvés en relisant ce premier tour**, puis corrigés dans le brouillon :
  - `comparer_fermetures` rendait 14 dossiers « sans avant ». C'étaient de **fausses fermetures** : pour servir sa table au serveur npm, le banc recopiait `fermeture.json` à côté des `deps/` altérés (9 dossiers `altere` du banc hors réseau, 5 `alt-*` de sample-app). Les contrôles comptent tout dossier qui porte un `fermeture.json` ; au repassage, ils en auraient vu 15 de trop. Désormais, la table d'une copie altérée est lue dans la fermeture d'origine, et aucun `fermeture.json` n'est recopié.
  - `conteneurs.py` fabrique le mandataire des bancs d'images en remplaçant une ligne du serveur du banc git. Ma première version faisait disparaître cette ligne et changeait la forme de la carte : le remplacement aurait été sans effet, sans erreur, et le mandataire des images aurait cessé de fonctionner. Désormais, le serveur du banc git garde cette ligne mot pour mot, ainsi que la carte plate des images ; la table du registre passe sous une clé à part, absente pour les images. `conteneurs.py` n'est pas modifié.
- **Second tour** (15:46:30 à 15:55:23 UTC, même cache fantôme). Il a repris le hors réseau npm, Go et yarn, sample-app et, cette fois, le banc git **entier**, avec ses cinq sous-étapes :
  - mêmes verdicts qu'au premier tour ;
  - les cinq sous-étapes git sont identiques ligne à ligne au repassage 4 ; dans le banc principal, ne diffèrent que les chemins du cache fantôme (9 octets par dépôt, chemin cité par cargo) ;
  - aucun `fermeture.json` sans `bom.json` ;
  - `comparer_fermetures` : 8 fermetures aux chemins changés (Go 167, npm à plat 1 069), 10 aux mêmes chemins, 0 sans avant ;
  - `sbom_complet` sur le cache fantôme : 18 fermetures, 0 KO.

**Repassage** : le même script de bout en bout (`repassage-5`, journaux neufs), avec `mettre_de_cote.py c15` au départ.

| Prédiction | Énoncé |
|---|---|
| A1 | Essais : `essai_fermer` 61 OK, `essai_lecteurs` 13 OK ; mutations 177 sur 177 |
| A2 | `empreintes` (`apres-c14` face à `apres-c15`) : 66 et 66, **58 égales à l'octet** (57 si Signal change de route, voir la réserve), 8 différentes (9 dans ce cas), 0 absente. Les 8 : `reel/npm-setup-node`, `reel/npm-cache`, `reel/git/npm-chalk`, `reel/git/npm-fecha`, `reel/go-oras`, `reel/go-yq`, `sample-app/fermeture`, `sample-app/fermeture-2`. Pour elles, `bom.json` égal et `deps/` égal par contenu ; seuls les chemins de `deps/` et `fermeture.json` changent. `--reecrites` : 66 sur 66. Réserve : Signal peut changer d'une adresse dans `fermeture.json` si Maven Central limite encore ses clients (constat de H4) |
| A3 | `comparer_fermetures` : toutes égales hors chemins (Signal excepté si la route change, voir A2) ; chemins changés : **Go 167** (74 `go-oras`, 89 `go-yq`, 2 et 2 sample-app), **npm à plat 1069** (584 `npm-cache`, 474 `npm-setup-node`, 7 `npm-chalk`, 2 `npm-fecha`, 1 et 1 sample-app), autre 0 |
| A4 | `comparer_boms` : 0 fermeture aux fermés différents ; 16 avec refus aux fermés égaux, 50 sans refus aux composants égaux (Signal, complète depuis la 14, passe chez les sans refus) |
| A5 | Fermetures yarn et pnpm inchangées à l'octet : `reel/pnpm-ni`, `reel/pnpm-defu`, `reel/yarn-traefik`, `reel/img/pnpm-ni`, `reel/img/yarn1-loader-utils`, `reel/img/yarn1-webpack` |
| A6 | Vrais projets (`reel`) : même bilan qu'au repassage 4 (12 cas, 0 KO, 3295 identiques, 25 192 fichiers retrouvés, 0 absent, 2955 empreintes que Hermeto n'a pas) ; `valider` 14 SBOM, 0 non conforme |
| A7 | Hors réseau : même bilan (9 construits, 9 altérés refusés, 2 KO, les mêmes qu'au repassage 4). Pour les archives npm à portée, seul le nom de l'archive altérée peut changer dans le journal (`types-…` au lieu de `…`) ; `sample-app` 9 sur 9 ; dépôts git (`hors_reseau_git` et ses cinq sous-étapes) : mêmes verdicts ligne à ligne qu'au repassage 4, hormis ce qui variait déjà |
| A8 | Ailleurs, mêmes bilans qu'au repassage 4 : corpus, inédits, partie B, comparateur (16 028 essais, 0 KO), YAML (0 accepté à tort), complément, commandes lancées, partie B fermée (13 cas, 3542 fichiers, 65 refus), Ruby, CMake, vendor/, pip par git, conan, images ; corpus sous strace : `python3` seul, 0 connexion |
| A9 | `sbom_complet` : 66 fermetures, 0 KO, 1110 refus portés, 47 « complètes » ; `valider` sur les SBOM à refus : 22 SBOM, 6490 composants, 0 non conforme |

**Réserves écrites d'avance** :
- La collision est jugée sur (nom, version, adresse, empreintes) : une même archive déclarée sous deux registres serait refusée, plutôt que de laisser l'ordre des téléchargements choisir l'adresse notée dans `fermeture.json`.
- Les autres fichiers de Hermeto (`.info`, `.ziphash`, `list`, `.lock` pour Go ; `.build-config.json`) ne sont pas produits. Aucun consommateur du service ne les lit.
- Après ce repassage, la tâche `fermer-gomod` doit être reprise : empreinte épinglée, nom racine du SBOM, `FERMER_GIT`. Ses passages dans l'image, avec la demande de `s4b` (Go et npm) et l'étape `assemblage` de deb rejouée entière, viendront ensuite, avec leurs propres prédictions.

## Tâche `fermer-gomod` reprise sur le code de la correction 15 : prédictions avant passage (26/11/2026, 15:57:18 UTC)

La tâche épingle désormais l'empreinte du code gelé `2c396824aaefa862`. Elle clone sous `/tmp/src/<nom du dépôt>`, après avoir refusé un nom vide, commençant par un point ou hors de `[A-Za-z0-9._-]`, et le SBOM prend ce nom pour racine. Elle nomme son git par `FERMER_GIT`, le git nix de l'image. Le banc gagne trois choses :
- `passage_s4b`, la demande de la version 2 de `prefetch-gomod` (06, `s4b.sh` l. 43 : Go et npm `web`), substituée à la demande Go seule du script, comme son paramètre `paquets` ;
- `assemblage`, l'étape de `preparer-deb` **entière**, script du YAML, empaquetage `poc/packaging` ;
- un cas de refus de plus, le dépôt au nom vide.

`consommer` et `cachemod` lisent la fermeture telle quelle, sans retouche ni rangement du banc. Les essais dans l'image ne montent plus `/usr/bin/git`.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **T8** Rendu : face à `prefetch-gomod`, params, workspaces, résultats et `securityContext` égaux ; env en plus `FERMER_GIT`, en moins `HERMETO_GOMOD__PROXY_URL` ; l'empreinte du script est celle du code gelé | `tache.sh rendre` | haute |
| **T9** Passages 3 et 4 (Go) : code 0, `fermer.py 2c396824aaefa862 ; Python 3.13.12 ; git version 2.51.2`, 2 fichiers, 2 composants, 0 refus. Fermeture : `bom.json`, `fermeture.json`, `deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/v5.2.3.zip` et `.mod`, aux mêmes octets qu'au passage 1 (`4d7cceff`, `a8921a2e`). `metadata.component` vaut `sample-app`. Les deux passages sont égaux à l'octet, avec le même digest de publication | `passage 3`, `passage 4`, `comparer 3 4`, `verif` | haute |
| **T10** Refus du script : les 8 cas d'avant, mêmes codes et mêmes messages. Le nouveau cas, « dépôt au nom vide », sort avec le code 1, « nom de dépôt invalide », sans clone | `tache.sh cas` | haute |
| **T11** Demande de `s4b` (Go et npm) : code 0, 0 refus ; `deps/npm/marked-16.4.1.tgz` à plat, sha256 `9144f0e2…`, le même que chez Hermeto | `passage_s4b 1` | haute |
| **T12** Consommateur proxy fichier, commande **sans retouche** : Hermeto et nous, même binaire `e3749c68`, code 0 ; zip altéré d'un bit refusé (`zip: checksum error`), zip valide changé refusé (`SECURITY ERROR`) | `consommer passage-3` | haute |
| **T13** Cache de modules, copie **telle quelle** : Hermeto et nous, code 0, `vendor/` de 17 fichiers, empreinte `4f45e31b` | `cachemod passage-3` | haute |
| **T14** Étape `assemblage` de deb **entière**, hors réseau : avec la fermeture de Hermeto (`f-hote`) et avec la nôtre (`passage-s4b-1`), code 0, « marked 16.4.1 : integrity conforme au lockfile », `sources/` retiré, et des entrées égales à l'octet entre les deux | `assemblage passage-s4b-1` | moyenne à haute (première fois entière) |
| **T15** Essais dans l'image, sans `/usr/bin/git` (git de l'image par `FERMER_GIT`) : 61 OK, 13 OK, mutations 177 sur 177 | `tache.sh essais` | moyenne à haute |

Réserves : ces passages tournent pendant le repassage 5, sur le code gelé `2c396824` ; si ce repassage impose un autre dégel, leurs verdicts tombent avec lui. Rien de tout cela ne tourne dans un pod ni dans le cluster, et l'étape `assemblage` est rejouée avec l'empaquetage du dépôt, non avec celui que le service tire de Zot.

## Tâche `fermer-gomod` reprise : résultats (26/11/2026, 15:57 à 15:58 UTC)

Les passages ont tourné sur le code gelé `2c396824`, pendant le repassage 5 : leurs verdicts tombent si ce repassage impose un autre dégel. Ils ont écrit seulement dans le cache de la tâche (`~/.cache/supply-chain-argo-l3/tache`) et sous de nouveaux journaux. Verdicts rendus le 26/11 à 15:59:16 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| **T8** | **Tenue.** Face à `prefetch-gomod`, params, workspaces, résultats et `securityContext` sont égaux. L'env gagne `FERMER_GIT` et perd `HERMETO_GOMOD__PROXY_URL`. L'empreinte `2c396824` est dans le script | [rendre-2](resultats/tache-rendre-2.log) |
| **T9** | **Tenue.** Passages 3 et 4 : code 0, `fermer.py 2c396824aaefa862 ; Python 3.13.12 ; git version 2.51.2`, 2 fichiers, 2 composants, 0 refus. Fermeture : `bom.json`, `fermeture.json`, `deps/gomod/pkg/mod/cache/download/…/v5.2.3.zip` et `.mod`, aux octets du passage 1 (`4d7cceff`, `a8921a2e`). `metadata.component` vaut `sample-app` ; il valait `depot` au passage 1. Les deux arbres sont égaux, avec le même digest de publication `sha256:f1fa7a3e…`, en 3 couches | [passage-3](resultats/tache-passage-3.log), [passage-4](resultats/tache-passage-4.log), [comparer-2](resultats/tache-comparer-2.log), [verif-2](resultats/tache-verif-2.log) |
| **T10** | **Tenue**, 9 cas sur 9. Les 8 cas d'avant rendent les mêmes codes et les mêmes messages. Le nouveau, « dépôt au nom vide », sort avec le code 1, « nom de dépôt invalide », sans clone. Dans le cas `go.sum` altéré, le SBOM porte maintenant la racine `sample-app` | [cas-2](resultats/tache-cas-2.log), [verif-2](resultats/tache-verif-2.log) |
| **T11** | **Tenue.** Demande de `s4b` : code 0, 3 fichiers, 4 composants, 0 refus. `deps/npm/marked-16.4.1.tgz` est à plat, avec le sha256 `9144f0e2…` de Hermeto | [passage-s4b-1](resultats/tache-passage-s4b-1.log) |
| **T12** | **Tenue.** Proxy fichier, commande sans retouche : Hermeto et nous donnent `e3749c68`, code 0. Le zip altéré d'un bit est refusé (`zip: checksum error`), le zip valide changé aussi (`SECURITY ERROR`) | [consommer-3](resultats/tache-consommer-3.log) |
| **T13** | **Tenue.** Cache de modules, copie telle quelle : Hermeto et nous, code 0, `vendor/` de 17 fichiers, empreinte `4f45e31b` | [cachemod-2](resultats/tache-cachemod-2.log) |
| **T14** | **Tenue.** L'étape `assemblage` de deb, entière, avec la fermeture de Hermeto (`f-hote`) puis avec la nôtre : code 0 des deux côtés, « marked 16.4.1 : integrity conforme au lockfile, 12 membres extraits », `sources/` retiré, 47 fichiers d'entrées égaux à l'octet (empreinte `1d28969e`) | [assemblage-1](resultats/tache-assemblage-1.log) |
| **T15** | **Tenue.** Dans l'image, sans `/usr/bin/git` monté, avec le git de l'image par `FERMER_GIT` : 61 OK, 13 OK, mutations 177 sur 177 | [essais-2](resultats/tache-essais-2.log) |

**Constat.** La tâche reprise remplace `prefetch-gomod` sans qu'aucun consommateur du service ne change. Sur sample-app, avec la demande Go seule ou Go et npm, les deux consommateurs Go et l'étape `assemblage` de deb entière rendent, avec notre fermeture, exactement ce qu'ils rendent avec celle de Hermeto. Rien n'a tourné dans un pod ni dans le cluster ; l'empaquetage est celui du dépôt. Faisable n'est pas adopté.

## Correction 15 : résultats du repassage (26/11/2026, 15:56 à 18:02 UTC)

Code gelé `2c396824` (commit `e6c6ea3b`), empreinte identique au début, à la fin de la partie sans conteneur et à la fin ([suivi](resultats/repassage-5.log), 46 étapes, les 45 à code de sortie toutes à 0). `mettre_de_cote.py c15` au départ. Verdicts rendus le 26/11 à 18:03:41 UTC. Comparaison journal par journal au repassage 4 : script hors du dépôt, horodatages et durées neutralisés.

| Prédiction | Verdict | Journal |
|---|---|---|
| A1 | **Tenue** : 61 essais OK, 13 OK ; mutations 177 sur 177 | [essai-fermer-9](resultats/essai-fermer-9.log), [essai-lecteurs-8](resultats/essai-lecteurs-8.log), [mutations-11](resultats/mutations-11.log) |
| A2 | **Tenue**, Signal compris : 66 et 66, **58 égales à l'octet**, 8 différentes, exactement les 8 annoncées, 0 absente. `bom.json` égal 66 sur 66, `deps/` égal par contenu 66 sur 66 ; seuls les chemins de `deps/` et `fermeture.json` changent, pour ces 8. Réécrites : 66 sur 66 | [empreintes-c15](resultats/empreintes-c15.log), [reecrites-c15](resultats/reecrites-c15.log) |
| A3 | **Tenue** : 66 égales hors chemins, 0 sans avant ; chemins changés : Go 167, npm à plat 1069, autre 0 | [comparer-fermetures-c15](resultats/comparer-fermetures-c15.log) |
| A4 | **Tenue** : 16 avec refus aux fermés égaux, 50 sans refus aux composants égaux, 0 différente | [comparer-boms-c15](resultats/comparer-boms-c15.log) |
| A5 | **Tenue** : les 6 fermetures yarn et pnpm sont parmi les 58 égales à l'octet | [empreintes-c15](resultats/empreintes-c15.log) |
| A6 | **Tenue** : 12 cas, 0 KO, 3295 identiques, 25 192 fichiers retrouvés, 0 absent, 2955 empreintes que Hermeto n'a pas ; `valider` 14 SBOM, 0 non conforme | [reel-9](resultats/reel-9.log), [valider-7](resultats/valider-7.log) |
| A7 | **Tenue** : hors réseau 9, 9, 2 KO (les mêmes) ; même nom d'archive altérée partout ; sample-app 9 sur 9, seul le chemin Go change dans un message ; le banc git et ses cinq sous-étapes sont identiques ligne à ligne au repassage 4 | [hors-reseau-12](resultats/hors-reseau-12.log), [sample-app-9](resultats/sample-app-9.log), [git-13](resultats/git-13.log) |
| A8 | **Tenue** : corpus, YAML, comparateur, complément, partie B, Ruby, vendor/, pip par git, conan, et les images php, java, yarn, ruby et meson sont identiques ligne à ligne. Les autres journaux gardent le même bilan ; n'y changent que des messages déjà variables : liste de Syft, nom temporaire de Hermeto, ordre de téléchargement ou de compilation, requêtes de `uv-docker` (26 servies) et de `pnpm-ni` (204 refusées). Deux variations sont neuves, aucune de notre côté : Hermeto lance `go` 8 fois au lieu de 11 sur `go-oras`, et la partie B affiche les refus de `cpp-rippled` dans un autre ordre (mêmes 9 refus, `fermeture.json` égal). Corpus sous strace : `python3` seul, 0 connexion | [lecteurs-16](resultats/lecteurs-16.log), [execs-7](resultats/execs-7.log), [execs-corpus-6](resultats/execs-corpus-6.log), [partie-b-fermer-6](resultats/partie-b-fermer-6.log) |
| A9 | **Tenue** : `sbom_complet` 66 fermetures, 0 KO, 1110 refus portés, 47 « complètes » ; `valider` 22 SBOM, 6490 composants, 0 non conforme | [sbom-complet-4](resultats/sbom-complet-4.log), [valider-formes-4](resultats/valider-formes-4.log) |

**Constat.** `fermer.py` range désormais ce que le service consomme comme Hermeto : Go sous `deps/gomod/pkg/mod/cache/download`, archives npm d'un `package-lock` à plat. Sur les deux vrais projets `package-lock`, les chemins et les octets sont ceux de la sortie de Hermeto (essai à sec). Rien d'autre n'a bougé : même contenu, mêmes SBOM, mêmes verdicts de tous les bancs. Avec la tâche reprise (sections précédentes, « Tâche `fermer-gomod` reprise »), aucun consommateur du service n'a à changer pour lire notre fermeture. Faisable n'est pas adopté : rien n'a tourné dans un pod ni dans le cluster.

**Brouillons effacés après ces verdicts** : `brouillon-c15`, `brouillon-c15-cache`, `fermetures-c15-de-cote`. Gardé : `fermetures-c15-copie`, que relisent `comparer_boms.py c15` et `comparer_fermetures.py c15`.

## SBOM signé publié : relevés avant le choix de la forme (26/11/2026, 18:58:38 UTC)

Étape prévue après la tâche : publier, signé, le SBOM que `fermer-gomod` écrit. Ce relevé est en lecture seule : rien n'est écrit hors de ce README, rien n'est lancé, ni dans le cluster ni dans Zot. `fermer.py` reste gelé à `2c396824`.

**Relevés.**
1. **Le service ne publie aucun SBOM.** `publier-fermeture` écarte `bom.json` des couches et n'en journalise que l'empreinte (`08-trust-plane/politique/taches/publier-fermeture.yaml`, l. 63 et 71). Le scan de la 07a (D1 a) refait un SBOM par Syft, sur l'image et sur la source, puis l'efface : seul le prédicat de scan est signé, par la clé du scanner.
2. **Le document 02** prévoit le SBOM de la fermeture en referrer du dépôt `deps/<projet>/<type>` (§ 4), et son empreinte en `byproducts` de la provenance (`sbom-hermeto`, § 3).
3. **Notre `bom.json` est stable.** Passages 3 et 4 de la tâche : égaux à l'octet (`1e31d954…`, 1252 octets), sans `serialNumber` ni horodatage. Son nom racine vient du dossier de clone : `sample-app`, et `depot` au passage 1. Toute empreinte qui contient le SBOM suit donc ce nom. Les plus gros du corpus font 927 437 octets (`yarn1-webpack`) et 851 458 (Signal).
4. **Ce que Chains signe déjà autour de la fermeture.** La vraie fermeture `74c265e7` (`~/.cache/supply-chain-argo-l3/porte/reel`) a 4 enveloppes. Deux sont des provenances de TaskRun (`publier-fermeture`), sans `byproducts`. Les deux autres sont des provenances de PipelineRun (pipeline `prefetch-sample-app`) : leurs `byproducts` portent les résultats de la tâche de prefetch (`taskRunResults/f2-prefetch-1-prefetch/CHAINS-GIT_COMMIT` et `…/CHAINS-GIT_URL`), parce que `enable-deep-inspection` vaut `"true"` (`08-trust-plane/tekton/chains/chains-config.yaml`, l. 18). Lu dans Chains v0.29.9 (`results.go`, `GetResultsWithoutBuildArtifacts` ; `pipelinerun.go`, `byproducts`) : tout résultat qui n'est ni artefact ni image y entre, avec sa valeur JSON pour contenu. Un résultat `SBOM_SHA256` de la tâche serait donc signé dans la provenance de PipelineRun de la fermeture. La forme est mesurée pour `CHAINS-GIT_*`, pas pour ce nom. Un nom en `…ARTIFACT_OUTPUTS` marqué artefact en serait exclu.
5. **La provenance de TaskRun de la tâche de prefetch n'est rangée nulle part** : le stockage est `oci` seulement (l. 13), cette tâche n'a pas de sujet, et Chains saute alors l'envoi au registre (`storage/oci/legacy.go`, l. 114 à 116, « No image subject to attest »). Les octets du SBOM doivent donc passer par `publier-fermeture`, la seule tâche qui a un compte Zot (création par digest sous `builds/fermetures/**`).
6. **Second sujet de Chains** (lu, non mesuré) : un résultat `X_ARTIFACT_OUTPUTS` marqué `isBuildArtifact: "true"` devient un sujet signé, avec `.sig` et `.att` (`signable.go`, `ExtractOCIImagesFromResults` ; `storage/oci/legacy.go`, l. 194 à 196, une attestation par sujet). C'est la forme de résultat d'un échec ouvert de Conforma (tâche non approuvée admise si elle émet un `X_ARTIFACT`), et cela ajoute un sujet au compte d'enveloppes de la porte.
7. **Mesuré contre tout ajout dans le dépôt d'un digest signé** : un bundle en referrer y fait ignorer `.sig` et `.att` (R5 de la 10). Et cosign tait sans erreur une attestation signée qu'il ne sait pas lire (porte Kyverno).
8. **Consommateurs.** Si `bom.json` devient une couche, la fermeture tirée est exactement le dossier `sortie/fermeture`. Le banc `consommer` copie ce dossier entier, `bom.json` compris : la construction de l'image n'en est pas gênée (T12). `assemblage` l'écarte (« tous ses fichiers sauf `bom.json` ») : l'étape de deb avec `bom.json` n'est pas mesurée. `cachemod` ne copie que `deps/gomod/pkg/mod`.
9. **Ce SBOM décrit la fermeture, pas l'image.** Pour sample-app (demande Go seule) : 2 composants, le module principal et chi, ni stdlib Go ni `marked` ; le SBOM fusionné de la 07a a les deux. Posé sur l'image et marqué `fermeture-complete: oui`, il se lirait comme le SBOM complet de l'image.

**Formes possibles.**

| Forme | Signataire et sujet | Ce qui change | Prix |
|---|---|---|---|
| **A. Couche de la fermeture** (recommandée) | Chains, comme aujourd'hui ; sujet : la fermeture, que la provenance de l'image nomme déjà (`resolvedDependencies`) | `publier-fermeture` : `! -name bom.json` retiré (tâche signée, liste revue) | Le digest de la fermeture change (4 couches au lieu de 3) et suit le texte du SBOM. Le document 02 et la brique 03 le tenaient hors des couches, à cause de l'instabilité du SBOM de Hermeto. L'étape `assemblage` de deb est à mesurer avec `bom.json` |
| **B. Empreinte en `byproducts`, octets à part** (forme du document 02) | Chains, dans la provenance de PipelineRun de la fermeture | La tâche émet `SBOM_SHA256` ; `publier-fermeture` pousse `bom.json` comme artefact à part sous `builds/fermetures/**` | Digest de la fermeture inchangé. Mais la vérification doit lire l'attestation de la fermeture et y trouver le bon `byproduct` : c'est le terrain des silences mesurés de cosign |
| **C. Attestation CycloneDX par une clé dédiée** | Nouvelle clé Transit ; sujet : l'image | Clé, rôle et job de confiance (OpenBao, Zot) ; séparation des clés de l'ADR 0003 encore « À rédiger » | Ne décrit pas l'image (relevé 9). C'est la question D1 de la 07a, pas ce lot |

Écartée : le second sujet de Chains (relevé 6).

**Banc à sec prévu pour la forme choisie**, sur le modèle de `bout.sh` : Zot jetable, clé jetable gardée dans le cache (jamais dans le dépôt) à la place de Chains, script réel de `publier-fermeture` rendu. La vérification se fait de l'extérieur :
- le SBOM est tiré par digest ;
- la signature est vérifiée, avec le compte des attestations contrôlé ;
- ses octets sont ceux du `bom.json` du passage ;
- chaque empreinte du SBOM est retrouvée dans les couches de la fermeture.

Les négatifs : SBOM altéré après signature, autre sujet, clé étrangère, attestation absente, attestation plus récente illisible. Les prédictions seront commitées avant le passage.

Question laissée à la 07a, non posée ici : le scan pourrait lire ce SBOM au lieu de refaire celui de la source par Syft.

## SBOM signé publié, forme A (couche de la fermeture), à sec : prédictions avant passage (26/11/2026, 19:14:23 UTC)

**Décision du propriétaire (26/11/2026)** : « A : couche ». `bom.json` devient une couche de la fermeture, et Chains le signe avec elle : même digest, mêmes `.sig` et `.att`. Rien n'est appliqué, ni dans le cluster ni dans Zot, et aucune tâche signée n'est touchée. `fermer.py` reste gelé à `2c396824`.

**Ce qui est rejoué.**
- [`tache/publier-fermeture.yaml`](tache/publier-fermeture.yaml) : variante à sec de la tâche du service. Hors commentaires, deux lignes changent : `find` n'écarte plus `bom.json`, et le message le dit.
- [`sbom_publie.py`](sbom_publie.py), lancé par [`sbom.sh`](sbom.sh) dans un espace réseau vide :
  - Zot jetable en TLS sous `sc-stockage.poc.test:5000` (`zone.py` de la porte Kyverno) ;
  - le vrai script de l'étape `publier`, sous le busybox statique du nixpkgs épinglé, avec l'oras de mise. C'est le même binaire que dans l'image d'outils (`2be7e2b6`, journaux de la 08) ;
  - les chemins fixes du pod sont remplacés, la liste est imprimée ;
  - à la place de Chains, une clé jetable écrit `.sig` et `.att` au format de cosign d'avant les bundles.
- `lire()` modélise un consommateur, dans cet ordre :
  1. cosign 3.1.4 vérifie `.sig`, puis `.att` avec `--check-claims=false`. Les attestations rendues sont comptées face aux couches `.att`, et leur sujet est contrôlé ;
  2. le manifeste est tiré par digest, et son `artifactType` contrôlé ;
  3. la seule couche `bom.json` est tirée par digest ;
  4. le document doit être un CycloneDX 1.6 ;
  5. la fermeture est tirée comme le fait `preparer-entrees` (`oras pull -o`). Chaque empreinte du SBOM doit s'y retrouver. Dans l'autre sens, chaque fichier sous `deps/` doit être déclaré dans `fermeture.json`, avec son sha256 ; hors de `deps/`, seuls `bom.json`, `fermeture.json` et `maven-sommes/` sont admis.
- Fermetures : sample-app (passages 3, 4 et `s4b` de la tâche), et trois fermetures du repassage 5 : `npm-cache`, `go-oras`, et `php-composer` sans complément, incomplète avec 1 refus.
- `tache.sh assemblage passage-s4b-1 avec-bom` : l'étape `assemblage` de deb, avec notre fermeture telle qu'oras la tire sous la forme A, `bom.json` compris.

Quatre essais à sec ont précédé, dans un brouillon hors du dépôt :
- un défaut du banc corrigé : `--no-tty` est refusé par `oras manifest fetch` ;
- `java-gradle` est passé des positifs aux négatifs. `partie_b_fermer.py` efface `deps/` après sa mesure (l. 92), donc cette fermeture n'a plus ses fichiers ;
- des cas ajoutés pour que chaque code de refus soit tenu ;
- le contrôle d'inventaire ajouté.

Les deux derniers essais sont identiques ligne à ligne.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **SB1** Rendu : hors commentaires, 65 lignes de chaque côté et 2 changées (`find` et le message). Script de l'étape : service `c0b524ea7204031f`, variante `2e5e874af5898f39` | `sbom.sh rendre` | haute |
| **SB2** Oracle réel : le script du service, rejoué par ce banc sur `f-1` (les 7 fichiers publiés par le service le 23/11), rend `sha256:74c265e7…`, le digest publié en service, en 7 couches. La variante, sur cette sortie sans `bom.json`, rend le même digest avec le code 0, et journalise sans refuser `can't open bom.json` | `sbom.sh passage 1` (`ORACLE`) | haute |
| **SB3** Publication en forme A, code 0 partout. sample-app 3 et 4 : `sha256:51a822e6…` tous les deux, 4 couches (`bom.json`, `.mod`, `.zip`, `fermeture.json`), un seul type de couche. Le script du service sur le passage 3 rend `f1fa7a3e` en 3 couches, celui de T9. `s4b` `bb644f00` (5 couches), `npm-cache` `e8b6f600` (586), `go-oras` `6167b8ae` (76), `php-composer` `8c81c277` (37) | `PUBLIÉE`, `REPRODUCTIBLE`, `SERVICE` | haute |
| **SB4** Lecture des 6 fermetures signées, toutes OK, 1 attestation chacune. Le SBOM tiré a les octets du passage : `1e31d954` deux fois, `2d6e8648`, `01a2a917`, `a04805f3`, `25b15b35`. Empreintes retrouvées : 1/1, 1/1, 3/3 (SHA-256 et SHA-512), 1168/1168, 35/35, 35/35. Inventaire : 2, 2, 3, 584, 74, 35 fichiers sous `deps/` déclarés. Complète `oui` partout, sauf `php-composer` (`non`, 1 refus). La vue tirée égale la sortie de `fermer.py` | `LU` | haute |
| **SB5** 18 négatifs, chacun refusé par son code, 0 admis à tort. Le service tel quel, signé : `SBOM_ABSENT`. SBOM changé, sans signature : `SIGNATURE` (« no signatures found »). SBOM changé, avec `.sig` et `.att` recopiés : `SIGNATURE` (« invalid or missing digest in claim »). Octets de `bom.json` changés dans le stockage : `BLOB`. Clé étrangère : `SIGNATURE`. Sans attestation : `ATTESTATION` (HTTP 404). Attestation illisible : `ATTESTATION` (erreur de cosign). Autre sujet : `SUJET`. Seconde attestation d'une autre clé, puis d'un autre type : `COMPTE` (1 sur 2) deux fois. Deux couches `bom.json` : `SBOM_DOUBLE`. Autre `artifactType` : `MANIFESTE`. `.zip` changé dans le stockage : `COUCHES`. `bom.json` vide : `FORME`. Empreinte BLAKE3 : `EMPREINTE` (algorithme inconnu). Fichier non déclaré sous `deps/` : `INVENTAIRE`. Empreinte dans aucune couche : `EMPREINTE`. Fermeture sans ses fichiers (`java-gradle`) : `EMPREINTE` | `NÉGATIF` | haute |
| **SB6** Les passages 1 et 2 rendent les mêmes 38 lignes ; seuls les horodatages d'en-tête et de fin du journal changent | `passage 1`, `passage 2` | haute |
| **SB7** `assemblage` de deb avec `bom.json` : code 0 avec la fermeture de Hermeto et avec la nôtre, 47 fichiers d'entrées, la même empreinte `1d28969e52a92d48` qu'en T14, `sources/` retiré | `tache.sh assemblage passage-s4b-1 avec-bom` | haute |

**Réserves, écrites d'avance.**
- **Rien du service ne tourne.**
  - Chains est remplacé par une clé jetable, qui écrit une seule enveloppe là où la vraie fermeture en porte quatre.
  - L'image d'outils n'est pas reprise : le busybox est celui du nixpkgs épinglé (`49227c02`), pas celui de l'image ; l'oras est le même binaire.
  - Les chemins du pod sont remplacés. SB2 montre que ces différences ne changent pas le digest.
- **`lire()` est un modèle de banc** : aucun lecteur du SBOM n'existe en service, et sa place n'est pas décidée (porte, scan de la 07a).
- **Une seule famille d'attestations est comptée** (`slsaprovenance1`) : toute autre couche `.att` fait refuser.
- **D'autres fichiers du service écartent `bom.json`** et suivront à l'étape du pod :
  - les bancs `s4b.sh` (l. 169 et 178) et `s5.sh` (l. 191) de la 06 ;
  - `prefetch.sh` (l. 57 et 58) et `closure.sh` (l. 10, 28, 33 et 37) de la 03, cette dernière attachant le SBOM en referrer ;
  - les README de la 06 (l. 589) et de la 07a.
- **Rejeux partiels** : `assemblage` est rejoué pour deb seulement. Le digest de la fermeture de sample-app passe de `f1fa7a3e` à `51a822e6`, et toute référence épinglée suivra.
- **Sortie sans `bom.json`** (la fermeture deb) : la variante publie quand même, sans refus. Faut-il refuser alors ? C'est une question pour l'étape du pod.

## SBOM signé publié, forme A : résultats (26/11/2026, 19:14 UTC)

Le passage a tourné sur le banc commité avec les prédictions (`6d1f9cd8`), de 19:14:35 à 19:14:46 UTC pour le rendu et les deux passages. Il n'a écrit que dans le cache du banc (`~/.cache/supply-chain-argo-l3/sbom`) et sous de nouveaux journaux. Verdicts rendus le 26/11 à 19:15:42 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| **SB1** | **Tenue.** 65 lignes hors commentaires de chaque côté, 2 changées : `find` et le message. Script de l'étape : service `c0b524ea7204031f`, variante `2e5e874af5898f39` | [sbom-rendre-1](resultats/sbom-rendre-1.log) |
| **SB2** | **Tenue.** Rejoué par ce banc sur `f-1`, le script du service rend `sha256:74c265e7…`, le digest publié en service le 23/11, en 7 couches. La variante rend le même digest avec le code 0, et journalise `can't open bom.json` sans refuser | [sbom-passage-1](resultats/sbom-passage-1.log) |
| **SB3** | **Tenue.** Code 0 partout. sample-app 3 et 4 : `sha256:51a822e6…`, 4 couches (`bom.json`, `.mod`, `.zip`, `fermeture.json`), un seul type de couche. Le script du service rend `f1fa7a3e` en 3 couches. `s4b` `bb644f00` (5), `npm-cache` `e8b6f600` (586), `go-oras` `6167b8ae` (76), `php-composer` `8c81c277` (37) | [sbom-passage-1](resultats/sbom-passage-1.log) |
| **SB4** | **Tenue.** Les 6 fermetures sont lues, 1 attestation chacune. Les SBOM tirés ont les octets des passages : `1e31d954` deux fois, `2d6e8648`, `01a2a917`, `a04805f3`, `25b15b35`. Empreintes retrouvées : 1/1, 1/1, 3/3, 1168/1168, 35/35, 35/35. Inventaire : 2, 2, 3, 584, 74, 35 fichiers. `php-composer` est lue `complète non`, avec 1 refus, les autres `oui`. Chaque vue tirée égale la sortie de `fermer.py` | [sbom-passage-1](resultats/sbom-passage-1.log) |
| **SB5** | **Tenue.** 18 négatifs, 18 refusés, chacun par le code prédit, 0 admis à tort | [sbom-passage-1](resultats/sbom-passage-1.log) |
| **SB6** | **Tenue.** Les passages 1 et 2 rendent les mêmes 38 lignes ; seuls les horodatages d'en-tête et de fin changent | [sbom-passage-1](resultats/sbom-passage-1.log), [sbom-passage-2](resultats/sbom-passage-2.log) |
| **SB7** | **Tenue.** Étape `assemblage` de deb, `bom.json` compris : code 0 avec la fermeture de Hermeto et avec la nôtre, 47 fichiers d'entrées, empreinte `1d28969e52a92d48` des deux côtés, `sources/` retiré | [tache-assemblage-2](resultats/tache-assemblage-2.log) |

**Constat.** Sous la forme A, la variante de `publier-fermeture` ne change que deux lignes. Le SBOM complet de `fermer.py` est alors publié dans la fermeture, et signé avec elle par la même signature et la même attestation. Rejoué par ce banc, le script du service redonne le digest réellement publié en service. Un lecteur qui vérifie la signature, compte les attestations, tire la couche par digest et confronte le SBOM aux couches retrouve les octets du passage. Il refuse chacun des 18 cas altérés.

Pour les consommateurs du service, la vue tirée est le dossier de sortie de `fermer.py` : la construction de l'image (T12) et l'étape `assemblage` de deb (SB7) n'en sont pas changées.

Faisable n'est pas adopté. Rien n'a tourné dans un pod, ni dans le cluster, ni dans le Zot du service, et la signature est celle d'une clé jetable, pas celle de Chains. Les réserves de la section des prédictions tiennent.

**Brouillon effacé après ces verdicts** : le dossier de travail du banc (`~/.cache/supply-chain-argo-l3/sbom/run`, 450 Mo : Zot jetable, clés d'essai, copies). Chaque passage le recrée.

## SBOM signé publié, forme A : erratum et compléments SB8 et SB9, prédictions avant passage (26/11/2026, 19:20:41 UTC)

**Erratum.** Le relevé 8 de la section « relevés avant le choix de la forme » et le constat des résultats ci-dessus sont faux sur un point. Ils disent que le banc `consommer` copie la fermeture entière, `bom.json` compris, et que T12 couvre donc la construction de l'image avec `bom.json`. En réalité, `construire()` de `tache.py` copie la fermeture **sans** `bom.json`. T12 ne dit rien de `bom.json` à la racine de `/deps`. SB9 le mesure.

**Relu après les verdicts.**
- **Le busybox du banc est bien celui du nixpkgs épinglé.** C'est le lien de sortie de la tâche mise `outils:nix` (`nixpkgs#pkgsStatic.busybox`, entrées de `poc/benchmarks/nix`) : `~/.cache/supply-chain-poc/outils/busybox` pointe vers `/nix/store/md5ikacq…-busybox-static-x86_64-unknown-linux-musl-1.36.1`, le chemin qu'emploie le banc.
- **Une seule branche de l'inventaire était tenue**, le fichier non déclaré. Le `.mod` n'a pas de purl : aucune empreinte du SBOM ne le couvre, et l'inventaire est son seul contrôle.

**Ajouts au banc**, déjà commités avec cette section :
- `sbom_publie.py` gagne quatre négatifs d'inventaire, insérés avant le cas `java-gradle` ;
- `tache.sh consommer <passage> avec-bom` construit avec `bom.json` dans `/deps`.

Un essai à sec a précédé : ses 38 premières lignes sont celles du passage 2, plus 4 lignes neuves.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **SB8** Passage 3 : 42 lignes. Les 38 lignes du passage 2 s'y retrouvent à l'identique, et 4 négatifs s'ajoutent, tous refusés en `INVENTAIRE`, chacun par sa branche : `.mod` retiré (« absents »), `.mod` aux octets changés (« empreinte différente »), `notes.txt` à la racine (« hors deps/ »), `fermeture.json` illisible. Au total, 22 négatifs et 0 admis à tort | `sbom.sh passage 3` | haute |
| **SB9** Construction de l'image, `bom.json` compris dans `/deps`, commande du Dockerfile sans retouche. Hermeto et nous (passage 3) donnent le binaire `e3749c68`, code 0. Le zip altéré d'un bit est refusé (`zip: checksum error`), le zip valide changé aussi (`SECURITY ERROR`), comme en T12 | `tache.sh consommer passage-3 avec-bom` | haute |

## SBOM signé publié, forme A : résultats de SB8 et SB9 (26/11/2026, 19:20 à 19:21 UTC)

Ces passages tournent sur le banc commité avec les prédictions (`b1761a51`). Le banc SBOM a tourné de 19:20:53 à 19:21:09 UTC, la construction de 19:21:09 à 19:21:40 UTC. Verdicts rendus le 26/11 à 19:22:01 UTC. Le dossier de travail du banc est effacé après le passage.

| Prédiction | Verdict | Journal |
|---|---|---|
| **SB8** | **Tenue.** 42 lignes. Les 38 du passage 2 sont à l'identique, et les 4 négatifs neufs sont refusés en `INVENTAIRE`, chacun par sa branche : « absents » pour le `.mod` retiré, « empreinte différente » pour le `.mod` changé, « hors deps/ » pour `notes.txt`, « fermeture.json illisible ». Au total, 22 négatifs et 0 admis à tort | [sbom-passage-3](resultats/sbom-passage-3.log) |
| **SB9** | **Tenue.** Avec `bom.json` dans `/deps` : Hermeto et nous donnent `e3749c68`, code 0. Le zip altéré d'un bit est refusé (`zip: checksum error`), le zip valide changé aussi (`SECURITY ERROR`) | [tache-consommer-4](resultats/tache-consommer-4.log) |

**Constat, corrigé par l'erratum.** Avec la forme A, `bom.json` arrive à la racine des fermetures tirées. Il ne change ni la construction de l'image (SB9) ni l'étape `assemblage` de deb (SB7), qui rendent ce qu'elles rendent avec la fermeture de Hermeto. Le lecteur modèle tient désormais ses cinq branches d'inventaire, en plus des autres codes de refus. Ses deux contrôles de cohérence, empreintes et inventaire, n'ont tourné que sur 6 fermetures sur 66. Les archives notées par archive, comme les crates d'uv, sont les plus susceptibles de faire refuser `EMPREINTE` ailleurs.

## SBOM signé publié, forme A : le lecteur sur les 66 fermetures, prédictions avant passage (20:04:33)

**Erratum (dénominateur).** Le constat ci-dessus dit que les contrôles d'empreintes et d'inventaire n'ont tourné que « sur 6 fermetures sur 66 ». Trois seulement des six sont parmi les 66 du repassage 5 : `npm-cache`, `go-oras` et `php-composer` sans complément. Les trois autres sont des sorties de la tâche (passages 3, 4 et `s4b`), hors des 66. `java-gradle` n'y était qu'un négatif. Le lecteur avait donc tourné sur 3 des 66.

**But.** Lever la réserve « 6 sur 66 » sans retoucher ni `lire()` ni `fermer.py` (gelé à `2c396824`) : un refus d'`EMPREINTE` ou d'algorithme serait un constat sur la règle du lecteur, pas un défaut à faire passer au vert dans ce lot.

**Relevé, en lecture seule** (script hors du dépôt, 26/11 de 19:53:12 à 19:53:42 UTC) :
- **Population.** 66 dossiers portent un `fermeture.json` sous `~/.cache/supply-chain-argo-l3/fermetures`. Tous ont été écrits pendant le repassage 5 : le fichier le plus récent date de 18:01:08 UTC, le repassage a fini à 18:02:17 UTC, et A2 compte 66 réécrites sur 66 (code gelé `2c396824`).
- **13 fermetures de la partie B n'ont plus leurs fichiers.** `partie_b_fermer.py` efface `deps/` après sa mesure (l. 92) : il reste `bom.json`, `fermeture.json`, et `maven-sommes/` pour les deux Java. Elles ne peuvent pas être lues en positif ; `java-gradle` est déjà le négatif de ce cas.
- **Les 3 fermetures CMake portent un fichier du banc à leur racine.** `fichiers.json` est écrit par `hors_reseau_cmake.py` (l. 114), pas par `fermer.py`, et le lecteur n'admet hors de `deps/` que `bom.json`, `fermeture.json` et `maven-sommes/`. Le banc les lit telles quelles, puis dans une copie sans ce fichier.
- **3 fermetures ne déclarent aucun fichier** : `pip-certbot` (214 refus, « aucune empreinte dans le verrou »), `vendor/chains` (1 refus) et `vendor/ggcr` (2 refus), dont `vendor/` ne suit pas l'archive contrôlée par `go.sum`. Ces deux-là jugent le `vendor/` du dépôt et n'ont aucun fichier sous `deps/`. Aucun de leurs composants ne porte d'empreinte.
- **`complement/altéré`** est le complément relu à l'empreinte fausse pour `rake` : 1 refus, porté par le SBOM. Son nom de dépôt perd l'accent.
- **Algorithmes** : SHA-1 (yarn 1), SHA-256 et SHA-512, aucun inconnu. Rejoués à plat sur les dossiers, les deux contrôles passent pour les 50 autres fermetures, crates d'uv comprises.
- **Disque** : 11,9 Go de fermetures, 58 Go libres. Le premier passage, sur 6 fermetures, avait occupé 450 Mo pour environ 115 Mo de sources.

**Ajouts au banc**, commités avec cette section :
- `sbom.sh tout <n>` : chaque fermeture dans un banc neuf (Zot, clés, copies et vue tirée effacés avant la suivante), publiée par la variante, signée par la clé jetable et lue par `lire()`, inchangé. Le disque occupé est mesuré juste après la lecture ;
- à la fin, les 4 énoncés réels de Chains de `74c265e7` (2 de TaskRun, 2 de PipelineRun, relevés le 24/11 dans `~/.cache/supply-chain-argo-l3/porte/reel`) sont re-signés tels quels par la clé jetable sur `f-1`, puis, sujet remplacé, sur la fermeture du passage 3 ;
- `passage` n'est pas changé.

**Trois essais à sec ont précédé**, journaux archivés avec cette section :
- [essai 1](resultats/sbom-tout-essai-1.log) : un défaut du banc. La zone monte `/etc/hosts` depuis son dossier, que le banc suivant efface, et le second montage échoue. `tout` démonte désormais `/etc/hosts` entre deux bancs ;
- [essai 2](resultats/sbom-tout-essai-2.log) et [essai 3](resultats/sbom-tout-essai-3.log) : 74 lignes chacun, identiques sauf le champ « disque » de `pip-sigstore/nous-roues` et du bilan (3103 et 3104 Mio). Ils redonnent exactement le relevé à plat ;
- avant l'essai 2, `sbom.sh passage 0` a rendu les 42 lignes de [sbom-passage-3](resultats/sbom-passage-3.log) à l'identique.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **ST1** Population : 66 fermetures, fichier le plus récent à 18:01:08 UTC, outils ceux du passage 3 (cosign v3.1.4, oras 1.3.6 `2be7e2b6`, zot 2.1.22, busybox `49227c02`). 69 cas : les 66, plus les 3 copies CMake sans `fichiers.json`. Publication à code 0 partout | `sbom.sh tout 1` (`POPULATION`, `OUTILS`, `BILAN`) | haute |
| **ST2** 53 cas lus : les 50 fermetures lisibles telles quelles, plus les 3 copies CMake. Pour chacun, le SBOM tiré a les octets du passage, la vue tirée égale la sortie de `fermer.py` (moins `fichiers.json` pour les copies), 1 attestation, toutes les empreintes sont retrouvées et tout `deps/` est déclaré. 43 sont lus `complète oui` et 10 `complète non`, avec les refus que porte leur SBOM. Parmi eux : yarn 1 à trois algorithmes (`SHA-1`, `SHA-256`, `SHA-512` : 1662/1662 et 4017/4017), pnpm et npm à deux (`pnpm-ni` 1044/1044), les deux uv (1157/1157 et 1253/1253, 617/617 et 664/664), Java à plus de 1000 couches (`java-maven-lockfile` 1071), et 3 fermetures sans aucune empreinte (`pip-certbot`, `vendor/chains`, `vendor/ggcr` : 0/0, 0 fichier). Les digests déjà publiés au lot précédent reviennent : `go-oras` `6167b8ae`, `npm-cache` `e8b6f600`, `php-composer` sans complément `8c81c277` | `LU … OK` | haute |
| **ST3** 16 refus, 0 admis à tort. Les 13 fermetures de la partie B, sans leurs fichiers : `EMPREINTE`, la première empreinte du SBOM étant absente des couches. Les 3 CMake telles quelles : `INVENTAIRE`, « hors deps/ ['fichiers.json'] », rien d'autre | `LU … REFUSÉ` | haute |
| **ST4** Quatre enveloppes réelles. `f-1` publié par la variante rend `74c265e7`, le digest du service ; ses 4 énoncés, tous de sujet `74c265e7`, re-signés par la clé jetable, passent la signature, le compte (4 attestations pour 4 couches `.att`) et le sujet, puis sont refusés en `SBOM_ABSENT` (« aucune couche bom.json parmi 7 ») : `f-1` est la sortie de Hermeto, sans `bom.json`. Les mêmes énoncés, sujet remplacé par la fermeture du passage 3 (`51a822e6`) : lue, 4 attestations, SBOM `1e31d954` | `QUATRE` | haute |
| **ST5** Le passage rend les 74 lignes de l'essai 3, à l'identique hors des champs « disque ». Pic de disque d'environ 3,1 Go (`pip-sigstore/nous-roues`), cache du banc vide à la fin | `tout 1` face à l'essai 3 | haute |
| **ST6** `passage` est inchangé : `sbom.sh passage 4` rend les 42 lignes de `sbom-passage-3` à l'identique | `passage 4` | haute |

**Réserves, écrites d'avance.**
- **Toujours rien du service.** Ce sont les sorties du banc, publiées dans un Zot jetable et signées par une clé jetable. Les 4 énoncés de Chains sont re-signés : leur vraie signature n'est pas vérifiée ici.
- **Le lecteur tourne en positif sur 50 des 66 telles quelles**, plus 3 copies. Les 13 de la partie B n'ont plus leurs fichiers et ne peuvent être que refusées.
- **La règle hors de `deps/` est stricte.** Un fichier à la racine qui ne vient pas de `fermer.py`, comme `fichiers.json` du banc CMake, fait refuser la fermeture entière. Tout nouveau fichier que `fermer.py` écrirait à la racine demanderait d'élargir la règle.
- **Une seule famille d'attestations est comptée** (`slsaprovenance1`). Les 4 énoncés réels de `74c265e7` en sont tous ; une autre famille dans `.att` ferait refuser en `COMPTE`.

## SBOM signé publié, forme A : résultats du lecteur sur les 66 fermetures (26/11/2026, 20:04 à 20:09 UTC)

Le passage tourne sur le banc commité avec les prédictions (`8a8afbb2`). `tout 1` a tourné de 20:04:49 à 20:08:55 UTC, `passage 4` de 20:08:55 à 20:09:12 UTC. Verdicts rendus le 26/11 à 20:09:58 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| **ST1** | **Tenue.** 66 fermetures, fichier le plus récent à 18:01:08 UTC, les outils du passage 3, 69 cas, aucune publication en échec | [sbom-tout-1](resultats/sbom-tout-1.log) |
| **ST2** | **Tenue.** 53 lus, 43 `complète oui` et 10 `complète non`. Les 53 ont les octets du passage, une vue tirée égale à la sortie de `fermer.py` et 1 attestation, avec les comptes d'empreintes et d'inventaire prédits. `go-oras` `6167b8ae`, `npm-cache` `e8b6f600` et `php-composer` sans complément `8c81c277` reviennent | [sbom-tout-1](resultats/sbom-tout-1.log) |
| **ST3** | **Tenue.** 16 refus, 0 admis à tort : 13 en `EMPREINTE` (partie B), 3 en `INVENTAIRE`, « hors deps/ ['fichiers.json'] » (CMake telles quelles) | [sbom-tout-1](resultats/sbom-tout-1.log) |
| **ST4** | **Tenue.** `f-1` rend `74c265e7`, et ses 4 énoncés re-signés sont refusés en `SBOM_ABSENT`, « aucune couche bom.json parmi 7 ». Sujet remplacé, la fermeture du passage 3 (`51a822e6`) est lue avec 4 attestations, SBOM `1e31d954` | [sbom-tout-1](resultats/sbom-tout-1.log) |
| **ST5** | **Tenue.** Les 74 lignes sont celles de l'essai 3, champ « disque » compris (pic de 3104 Mio). Que `tout` laisse le cache vide n'est mesuré qu'aux essais 2 et 3 : au passage, la mesure a suivi `passage 4`, qui laisse son dossier (453 Mo) | [sbom-tout-1](resultats/sbom-tout-1.log), [essai 3](resultats/sbom-tout-essai-3.log) |
| **ST6** | **Tenue.** `passage 4` rend les 42 lignes de `passage 3` à l'identique | [sbom-passage-4](resultats/sbom-passage-4.log) |

**Constat.** Le lecteur modèle lit sans erreur les 50 fermetures du repassage 5 qui ont encore leurs fichiers : SBOM aux octets du passage, empreintes retrouvées, `deps/` entièrement déclaré. Elles couvrent Go, npm, pnpm, yarn 1 et 2+, pip, uv, Cargo, Ruby, PHP, Maven, meson, les dépendances git, et CMake par ses copies. Les crates d'uv ne posent pas le problème craint. Conan, NuGet, Gradle, Pipenv et Poetry n'ont que des fermetures de la partie B : ils ne sont lus qu'en refus. Il refuse les 13 fermetures dont `deps/` est effacé, et les 3 qui portent un fichier du banc à leur racine. Il compte aussi les 4 énoncés réels de Chains d'une fermeture comme autant d'attestations. La réserve « 6 sur 66 », en réalité 3 sur 66, est levée pour ce banc ; les réserves des prédictions tiennent.

Faisable n'est pas adopté. Rien n'a tourné dans un pod, ni dans le cluster, ni dans le Zot du service.

**Brouillon effacé après ces verdicts** : le dossier de travail laissé par `passage 4` (`~/.cache/supply-chain-argo-l3/sbom/run`, 453 Mo). `tout` efface le sien à la fin.

## Décisions du propriétaire avant le pod d'essai (26/11/2026, consignées à 20:18:30 UTC)

Quatre questions posées après les verdicts ST1 à ST6, réponses reprises telles quelles :

| Question | Réponse | Ce qui suit |
|---|---|---|
| Nom de la tâche qui remplace Hermeto pour sample-app | « Garder prefetch-gomod » | Une troisième version sous ce nom dans `taches.yml`, à côté des deux de Hermeto ; aucune politique en service touchée (`porte.rego` l. 181, `prefetch-sortie`, `builds-sans-internet` de la 08c). Les versions ne se distinguent que par leur digest |
| Livraison du code de `fermer.py` | « ConfigMap immuable » | Celle de la tâche à sec (T8 à T15) : ConfigMap `fermer-49f060449a`, rendue à la reprise pour le code `2c396824` ([tache-rendre-2](resultats/tache-rendre-2.log)), empreinte contrôlée par l'étape, image d'outils `68e0ae70` inchangée. La question posée citait `fermer-8e5b9268b6`, le nom du code `304aea5b`, périmé ; la décision ne dépend pas du nom |
| Sortie sans `bom.json` (deb et rpm passent par `publier-fermeture`) | « Publier sans refus » | La variante mesurée, à deux lignes : l'absence est journalisée, la fermeture publiée. Seul un lecteur la voit (`SBOM_ABSENT`) |
| Lecteur du SBOM en service | « que recommande l'advisor ? », puis « Plus tard » (20:36:07 UTC) | Aucun lecteur pour l'instant : le SBOM est publié et signé avec la fermeture, rien ne le lit en service (le scan de la 07a garde D1 (a), Syft sur l'image et la source). Plus tard, la cohérence irait dans `preparer-entrees`, qui tire déjà les octets, et l'usage dans la 07a, en rouvrant D1 après une comparaison à sec de Grype sur notre `bom.json`. Prix accepté : une fermeture de sample-app publiée sans `bom.json` passerait inaperçue en service ; le lot du pod en fera une prédiction explicite |

Rien n'est appliqué. La tâche `tache/fermer-gomod.yaml` doit d'abord prendre le nom `prefetch-gomod` (son en-tête est aussi périmé), ce qui change son rendu : nouveau rendu, essai à sec et prédictions avant tout pod.

## Tâche renommée `prefetch-gomod`, à sec : prédictions avant passage (20:39:44)

**Ce qui change**, commité avec cette section :
- [`tache/fermer-gomod.yaml`](tache/fermer-gomod.yaml) : `metadata.name` passe de `fermer-gomod` à `prefetch-gomod`. Le fichier garde son nom de banc, pour que les liens des sections précédentes restent justes. L'en-tête est corrigé : il citait le code `304aea5b` et `deps/go/`, et cite maintenant `2c396824`, `deps/gomod/pkg/mod/cache/download/` et les deux décisions. Les commentaires n'entrent pas dans l'objet rendu ;
- `tache.py rendre` imprime en plus l'empreinte du script de l'étape, et sa comparaison au service commence par le nom ;
- `tache.sh comparer_rendus <a> <b>` (neuf) liste, champ par champ, ce qui diffère entre deux rendus.

**Référence** : le rendu de la reprise (15:57:35 UTC, [tache-rendre-2](resultats/tache-rendre-2.log)), copié avant tout nouveau rendu sous `~/.cache/supply-chain-argo-l3/tache/rendu/avant-renommage.yaml` (sha256 `a7e266f3…`).

**Essai à sec** (20:38:54 à 20:38:58 UTC, journaux dans le brouillon) : il donne exactement ce qui suit. Le nom n'entre pas dans le script, mais `passage` et `cas` sont rejoués quand même, parce qu'ils ne coûtent que quelques secondes.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **N1** Rendu, code 0 : ConfigMap `fermer-49f060449a` (8 fichiers, 148139 octets), empreinte `2c396824` dans le script, image `68e0ae70`, script de l'étape `5f0d52b95849e6b1`. Face au service : « nom : prefetch-gomod -> prefetch-gomod (égal) », puis les lignes de `tache-rendre-2` à l'identique | `tache.sh rendre` | haute |
| **N2** Les deux rendus : 0 écart pour la ConfigMap ; 1 seul pour la tâche, `.metadata.name`, de `fermer-gomod` à `prefetch-gomod`. Script identique (`5f0d52b95849e6b1` des deux côtés). Nouveau rendu : sha256 `d2643126…` | `tache.sh comparer_rendus` | haute |
| **N3** `passage 5` rend les lignes de `passage 4` au numéro près : commit `16194d0c`, code 0, 4 fichiers, `bom.json` `1e31d954`, empreinte de l'arbre `bd1ff52e15ab54a2` | `tache.sh passage 5` | haute |
| **N4** `cas` rend les 9 lignes de `tache-cas-2` à l'identique : chaque cas refusé par le même code, avec le même message | `tache.sh cas` | haute |

**Réserves, écrites d'avance.**
- **Rien du service n'est rejoué.** Ni le libellé `tekton.dev/task` posé sur le pod, ni la résolution du bundle par son nom, ni la politique `prefetch-sortie` qui choisit ses pods. Ce sera le pod d'essai.
- **La troisième version de `taches.yml`** n'a pas encore de digest : il viendra à la signature. Les pipelines qui citent la tâche par digest (`prefetch-sample-app`) seront rendues à nouveau.
- **Prédiction promise au lot du pod** (décision « Plus tard ») : la présence de `bom.json` dans la fermeture de sample-app, puisqu'aucun lecteur ne la verra en service.

## Tâche renommée `prefetch-gomod` : résultats (26/11/2026, 20:39 à 20:40 UTC)

Le passage tourne sur le banc commité avec les prédictions (`c42369e3`), de 20:39:59 à 20:40:03 UTC. Verdicts rendus le 26/11 à 20:40:24 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| **N1** | **Tenue.** ConfigMap `fermer-49f060449a`, empreinte `2c396824` dans le script, image `68e0ae70`, script `5f0d52b95849e6b1`. Face à `tache-rendre-2`, seules s'ajoutent la ligne du script et celle du nom (« prefetch-gomod -> prefetch-gomod (égal) ») | [tache-rendre-3](resultats/tache-rendre-3.log) |
| **N2** | **Tenue.** ConfigMap : 0 écart. Tâche : 1 écart, `.metadata.name`. Script identique. Nouveau rendu `d2643126…` | [tache-comparer-rendus-1](resultats/tache-comparer-rendus-1.log) |
| **N3** | **Tenue.** `passage 5` égal à `passage 4` au numéro près : `bom.json` `1e31d954`, arbre `bd1ff52e15ab54a2` | [tache-passage-5](resultats/tache-passage-5.log) |
| **N4** | **Tenue.** Les 9 cas de `tache-cas-2`, à l'identique | [tache-cas-3](resultats/tache-cas-3.log) |

**Constat.** La tâche à sec porte désormais le nom des deux versions de Hermeto, sans autre changement : même ConfigMap, même script, même fermeture, mêmes refus. Les sections « Tâche `fermer-gomod` reprise » restent donc valables pour elle. Faisable n'est pas adopté : rien n'a tourné dans un pod ni dans le cluster.

**Réserve : elle ne remplace que la version 1.** Ses paramètres sont ceux de la version 1 (`depot`, `commit` : 08, voie image, sample-app). La version 2 (06, deb) prend en plus `paquets` ; `passage_s4b` n'en a imité la demande qu'en la substituant dans le texte du script. Sous le même nom, la troisième version ne couvre donc pas deb, qui reste sur Hermeto par la version 2. Remplacer celle-ci demanderait une quatrième version, avec `paquets`.

**Brouillon effacé** : `~/.cache/supply-chain-argo-l3/tache/passage-5` (et `passage-r0` de l'essai). Gardé : `rendu/avant-renommage.yaml` (173 Ko), la référence de N2.

**Suite** : le pod d'essai, sous accord. Il demande d'écrire dans le cluster (ConfigMap dans `builds`, puis le pod) ; son lot commencera par un relevé de l'état en service et ses prédictions, dont la présence de `bom.json`.

## Pod d'essai de `prefetch-gomod` (premier pod) : relevé, préparation à sec et prédictions avant passage (21:07:22)

Levier (e) du 10/11/2026 : une tâche neuve est d'abord mise au point dans un pod d'essai, puis signée. Ce premier pod lance l'étape `fermer` dans le cluster, sous la politique réseau du service. Le second pod, `publier-fermeture`, viendra ensuite : il écrit dans Zot, ce qui est définitif, et demandera un accord à part.

**Relevé de l'état déployé**, en lecture seule ([pod-releve-1](resultats/pod-releve-1.log), 20:59:54 UTC). Il est écrit par un script du brouillon, repris dans `pod.sh releve` avec les mêmes commandes, plus une ligne sur les objets de l'essai (voir l'additif plus bas).
- **Espace `builds`.** Pod Security `restricted` en enforce. Ni LimitRange ni ResourceQuota. Le compte `build` a `automountServiceAccountToken: false`. Aucune ConfigMap `fermer-*`, aucun PVC `essai-*`.
- **Pods.** Rien ne tourne. À 20:52:33 UTC, un premier relevé, non journalisé, montrait le pod `essai-07d-deb` de l'autre session en cours (tâche `construire-deb`) ; il avait fini à 20:59:54.
- **Réseau.** `prefetch-sortie` déployée est identique à `08-trust-plane/politique/prefetch-sortie.yaml`. `builds-sans-internet` est identique au dépôt de la 08c, avec un NotIn de quatre labels dont `prefetch-gomod`. Avec le seul label `tekton.dev/task=prefetch-gomod`, une seule politique de `builds` sélectionne le pod, `prefetch-sortie` (`selecteurs.jq`) ; avec les labels complets du pod en service, la même.
- **Admission.** Neuf ValidatingPolicies Kyverno et une ImageValidatingPolicy (`horodatage-livraison`), **toutes en Deny**. Le fichier de la 08c dit Audit pour quatre d'entre elles, mais le cluster fait foi : on ne raisonne pas sur le dépôt, le `--dry-run=server` juge. Parmi elles, `tekton-references` n'admet que des bundles signés ; elle exclut un TaskRun d'essai, d'où un pod nu. `zone-build` exige `nodeSelector zone=build` ; `limites-obligatoires` exige des limites ; `images-zot-par-digest` exige une image de Zot épinglée.
- **Tekton.** `config-defaults` donne à tout conteneur sans ressources 50m/64Mi demandés et 1 CPU/512Mi au plus. Le pod de la version 1 du 23/11 (21:38) n'a aucune ressource ; celui de s4b (22:50) porte exactement ces valeurs. Une TaskRun d'aujourd'hui les recevrait.
- **Pod de référence** : `f2-prefetch-1-prefetch-pod`, version 1 en service, Hermeto. Sa copie est dans `~/.cache/supply-chain-argo-l3/tache/pod/service-pod.json` (sha256 `95423395…`), et la comparaison champ par champ se fait contre elle. Les quatre TaskRuns de `prefetch-gomod` encore présents ont tous le commit `6391fd43` (`TETE_J2` de `prefetch.sh`).
- **Ailleurs.** `ca-poc` de `builds` est égale à la pki de l'hôte. Classe de stockage par défaut `local-path`, en WaitForFirstConsumer. Image `68e0ae70` lisible sans compte dans Zot.

**Ce qui change**, commité avec cette section, sans rien dans le cluster :
- [`pod.sh`](pod.sh) (neuf). Étapes `releve`, `miroir` et `admission` en lecture seule ; `essai` et `nettoyer`, qui écrivent, exigent `ACCORD`.
- `tache.py pod`. Il rend la ConfigMap du code (`fermer-49f060449a`, celle de la décision), un PVC de 1Gi (`essai-prefetch-gomod-sortie`, la taille du `volumeClaimTemplate` du service) et le pod `essai-prefetch-gomod`.
  - **Le script** est `script_tekton()` de la tâche rendue, celui du banc (sha256 `7d13a8f4…`). Un conteneur d'initialisation, `placer`, le pose depuis du base64 dans `/tekton/scripts`, comme `place-scripts` de Tekton. Ni le base64 ni les commandes ne contiennent `$(` : kubelet n'y substitue rien.
  - **Le conteneur `step-fermer`** lance le script inchangé, puis un `bilan.py` (sha256 `d8c9b86f…`) qui imprime les empreintes entières de la fermeture comme `arbre()`, les résultats et la mémoire de son cgroup. Il garde le code du script.
- `tache.py passage_forgejo` : le pas sur un miroir nu du vrai dépôt de Forgejo, au commit `6391fd43`. Le miroir est écrit par `pod.sh miroir`. Le paramètre `depots` de `pas()` est ajouté, et l'affichage de `passage` est mis en commun (`rapport()`) sans changer ses lignes.
- `tache.py repetition_pod` : les deux conteneurs du pod rendu, rejoués l'un après l'autre comme le pas. Mêmes commandes, variables et montages ; le PVC et les emptyDir sont partagés entre eux.

**Le pod face au pod en service** ([pod-admission-1](resultats/pod-admission-1.log)). Égaux : compte `build`, `nodeSelector`, tolérance de zone, `securityContext` du pod et du pas, image, absence de `runtimeClassName` et de `host*`, jeton non monté, `restartPolicy`. Écarts, chacun voulu :

| Champ | Essai | Service | Raison |
|---|---|---|---|
| `activeDeadlineSeconds` | 900 | 5400 | Borne de l'essai |
| `affinity` | aucune | assistant d'affinité de Tekton | Un seul pod ; `local-path` attache le PVC au nœud |
| variables du pas | `FERMER_GIT` | `HERMETO_GOMOD__PROXY_URL` | La tâche neuve |
| ressources | 50m/64Mi, 1/512Mi | aucune (23/11, avant `config-defaults`) | Valeurs que Tekton donnerait aujourd'hui ; `limites-obligatoires` les exige |
| montages | `/etc/fermer` en plus ; sans `/tekton/{bin,steps,downward,run/0,creds,home,artifacts}` ni `/workspace` | ceux de Tekton | Pas d'entrypoint de Tekton : le script est lancé directement |
| labels | `tekton.dev/task=prefetch-gomod` seul | ceux de Tekton | Le seul label lu par une politique (relevé) ; précédent : `f2-sonde-avec` de la brique 03 |

**Essai à sec** (21:03:21 à 21:03:54 UTC, brouillon, puis la répétition des conteneurs), et ensuite les journaux, de 21:04:53 à 21:04:56 UTC. Quatre journaux n'ont pas de ligne d'heure, par défaut de l'enveloppe du brouillon, corrigée ensuite : `tache-passage-forgejo-1`, `-repetition-pod-1`, `-passage-6` et `-rendre-4`. Leur heure d'écriture (`date -u -r`) va de 21:04:54 à 21:04:56.
- [pod-miroir-1](resultats/pod-miroir-1.log) : `main` de Forgejo est à `6391fd43`. À ce commit, `go.mod` et `go.sum` sont égaux à ceux de `poc/sample-app`, que le banc copie ; 12 fichiers.
- [tache-passage-forgejo-1](resultats/tache-passage-forgejo-1.log) : sur le vrai commit, la même fermeture qu'au banc. 4 fichiers, arbre `bd1ff52e15ab54a2` ; les empreintes entières sont dans le journal.
- [pod-admission-1](resultats/pod-admission-1.log) : `kubectl create --dry-run=server` rend le code 0 et aucun avertissement, pour la ConfigMap (148139 octets de données), le PVC et le pod. Le pod admis est égal au rendu, sauf `defaultMode: 420` que le serveur ajoute aux volumes ConfigMap : aucune mutation. Aucun jeton monté. Hubble lisible dans l'agent de `sc-build`.
- [tache-repetition-pod-1](resultats/tache-repetition-pod-1.log) : `placer` rend code 0, avec les deux empreintes ; `step-fermer` rend code 0, `bom.json` présent, arbre `bd1ff52e15ab54a2`. `/sys` n'est pas monté au banc, donc la mémoire y est illisible.
- Non-régression : [tache-passage-6](resultats/tache-passage-6.log) est égal à `passage 5` au numéro près, et [tache-rendre-4](resultats/tache-rendre-4.log) égal à `tache-rendre-3`.

**Prédictions** du passage : `ACCORD='…' ./pod.sh essai`, journal `pod-essai-1`.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **PD1** Les trois `kubectl create` réussissent : ConfigMap `fermer-49f060449a` (immuable), PVC `essai-prefetch-gomod-sortie`, pod `essai-prefetch-gomod`. Aucun objet de ces noms avant | sortie de `create` ; garde de `pod.sh` | haute |
| **PD2** Le pod est placé sur `sc-build`. Le PVC est lié (Bound, 1Gi). Les deux conteneurs tournent sur l'image `68e0ae70` (imageID) | état final du pod | haute |
| **PD3** `placer` : code 0, `script-0` sha256 `7d13a8f40fc28469…` et `bilan.py` sha256 `d8c9b86fe8dfe3a9…`, comme la répétition | journal de `placer` | haute |
| **PD4** `step-fermer` : code 0 et pod Succeeded. Le clone TLS depuis Forgejo et les modules de `proxy.golang.org` passent. Les deux premières lignes sont celles de la répétition : « fermer.py 2c396824aaefa862 ; Python 3.13.12 ; git version 2.51.2 ; commit 6391fd43… », puis « 2 fichiers, 111454 octets, 2 composants, 0 refusés ». La taille en Kio de la troisième n'est pas prédite (système de fichiers du volume) | journal de `step-fermer` | haute |
| **PD5** La fermeture compte 4 fichiers, **`bom.json : présent`** (la prédiction promise par « Plus tard »), arbre `bd1ff52e15ab54a2`. Les sha256 entiers sont ceux de `tache-passage-forgejo-1` : `bom.json` `1e31d954…c835`, `v5.2.3.mod` `a8921a2e…97ae`, `v5.2.3.zip` `4d7cceff…846e`, `fermeture.json` `9a851a54…8611`. Le `.mod` et le `.zip` sont aussi ceux de la fermeture de Hermeto en service (`f-1`, `74c265e7`) | bilan | haute |
| **PD6** Résultats : `CHAINS-GIT_URL` = `https://sc-stockage.poc.test:3000/workspace/sample-app.git`, `CHAINS-GIT_COMMIT` = `6391fd437f26696847041be3226bbbf633f55a2f` | bilan | haute |
| **PD7** `memory.max` = 536870912 (512 Mi). `memory.peak` est lisible et reste sous 256 Mi. Pas d'OOMKilled | bilan ; état final | moyenne (lecture du cgroup jamais faite dans ce cluster ; pic jamais mesuré) |
| **PD8** Flux de Hubble émis par l'IP du pod : rien que FORWARDED, vers trois destinations seulement : le DNS du cluster (53), `192.168.161.13:3000` et des adresses publiques en 443. 0 DROPPED | `flux` de `pod.sh` | moyenne (Hubble peut perdre des flux, ou ne plus les avoir en mémoire à la lecture) |
| **PD9** Le pod finit en moins de 60 s après sa création (les TaskRuns de Hermeto : 10 à 11 s) | heures de `pod.sh` | moyenne |
| **PD10** Après le passage : le pod est supprimé ; le PVC (Bound) et la ConfigMap restent, gardés pour le second pod. Rien d'autre ne change dans `builds` | fin de `pod.sh essai` ; relevé `pod-releve-2` | haute |

**Réserves, écrites d'avance.**
- **Un pod nu, pas une TaskRun.** Ni entrypoint de Tekton, ni résultats en message de fin, ni Chains, ni bundle signé, ni porte. Le label `tekton.dev/task` est posé à la main pour que `prefetch-sortie` choisisse le pod. Ce que le pod mesure, c'est l'étape dans le cluster : kubelet, ConfigMap, PVC, réseau, mémoire.
- **La signature vient après**, avec la troisième version de `taches.yml` et la pipeline `prefetch-sample-app` rendue de nouveau ; chacune demande son accord. Elle ne remplace toujours que la version 1 (réserve de 6e7b9b8d).
- **Le second pod** (`publier-fermeture`, variante à deux lignes qui garde `bom.json`) lira ce PVC et écrira dans Zot : accord à part. `pod.sh nettoyer` supprime le PVC et la ConfigMap par leur nom, sur accord.
- **Fichiers du service qui écartent `bom.json`** (`s4b.sh`, `s5.sh`, `prefetch.sh`, `closure.sh`) : non traités ici.

**Additif avant l'accord (21:11:36).** Après une relecture du conseiller, le lanceur est corrigé et `pod.sh releve` lancé, avant tout passage. Les rendus ne changent pas : configmap `54e219bf…`, pvc `6c2e8af4…`, pod `3abb40a7…`, comme dans `pod-admission-1`. Les prédictions tiennent donc, avec les deux précisions ci-dessous.
- **`pod.sh essai` va toujours jusqu'à la suppression du pod.** Une fois les objets créés, aucune erreur de collecte n'arrête plus l'étape : échec de `placer`, pod jamais démarré, appel à l'API manqué. Les événements du pod sont gardés, et l'attente est bornée à 240 tours, soit environ 4 minutes. Sans cela, un échec laissait le pod en place, et la garde « existe déjà » bloquait toute reprise.
- **`pod.sh releve` a été lancé** ([pod-releve-2](resultats/pod-releve-2.log), 21:10:58 UTC ; la boucle Kyverno tolère un type absent). Il rend `pod-releve-1`, aux deux comptes près : 75 pods terminés au lieu de 71, et 25 PVC au lieu de 23. Ces deux PipelineRuns sont de la session de la 07d : `s6-07d-fermeture-1` et `-2`, `prefetch-deb` puis `publier-fermeture`, de 21:08:19 à 21:09:26 UTC, tous réussis. Aucun nom ne recoupe ceux de l'essai.
- **PD8 précisée.** Une liste de flux vide, ou l'absence d'une des trois destinations, et PD8 n'est pas tenue.
- **PD10 :** le relevé d'après le passage s'appellera `pod-releve-3`, puisque `pod-releve-2` est pris.

## Pod d'essai de `prefetch-gomod` (premier pod) : résultats (26/11/2026, 21:13 UTC)

Accord du propriétaire : « J'autorise », sur la question qui nommait les trois objets, leurs empreintes, la sortie vers le 443 public et Forgejo, et l'exec en lecture dans l'agent Cilium. Le passage tourne sur le lanceur de `fd646dc6`, de 21:13:03 à 21:13:13 UTC ([pod-essai-1](resultats/pod-essai-1.log)). Il est suivi de deux lectures : [pod-verif-1](resultats/pod-verif-1.log) (21:13:34) et [pod-releve-3](resultats/pod-releve-3.log). Verdicts rendus le 26/11 à 21:14:14 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| **PD1** | **Tenue.** `configmap/fermer-49f060449a created`, `persistentvolumeclaim/essai-prefetch-gomod-sortie created`, `pod/essai-prefetch-gomod created`. La garde n'a trouvé aucun objet de ces noms | pod-essai-1 |
| **PD2** | **Tenue.** Pod placé sur `sc-build` (Scheduled à 21:13:08). PVC Bound, 1Gi, volume `local-path` attaché à `sc-build`. Les deux conteneurs ont l'imageID `68e0ae70…`, image déjà présente sur le nœud | pod-essai-1, pod-verif-1 |
| **PD3** | **Tenue.** `placer` : code 0, `script-0` `7d13a8f40fc28469…`, `bilan.py` `d8c9b86fe8dfe3a9…` | pod-essai-1 |
| **PD4** | **Tenue.** `step-fermer` : code 0, raison Completed ; pod Succeeded. Clone TLS depuis Forgejo et modules de `proxy.golang.org` passés. Les lignes sont celles de la répétition, y compris « fermeture : 2 fichiers, 160 Kio » (taille non prédite) | pod-essai-1 |
| **PD5** | **Tenue.** 4 fichiers, **`bom.json : présent`**, arbre `bd1ff52e15ab54a2`. Les quatre sha256 entiers sont ceux de `tache-passage-forgejo-1`. Le `.mod` et le `.zip` sont ceux de `f-1`, comparés en entier sur le poste (erratum ci-dessous) | pod-essai-1, [pod-f1-1](resultats/pod-f1-1.log) |
| **PD6** | **Tenue.** `{"CHAINS-GIT_COMMIT": "6391fd437f26696847041be3226bbbf633f55a2f", "CHAINS-GIT_URL": "https://sc-stockage.poc.test:3000/workspace/sample-app.git"}` | pod-essai-1 |
| **PD7** | **Tenue.** `memory.max` 536870912, `memory.peak` 66981888 (64 Mio environ, un huitième de la limite). Pas d'OOMKilled | pod-essai-1 |
| **PD8** | **Tenue.** 50 flux, tous FORWARDED, 0 DROPPED. Ils vont vers les trois destinations prévues, et seulement elles : 18 et 14 vers `10.42.2.238:53` et `10.42.0.109:53`, les deux pods `rke2-coredns` (`k8s-app=kube-dns`) ; 11 vers `142.251.142.17:443`, une adresse publique ; 7 vers `192.168.161.13:3000`, Forgejo | pod-essai-1, pod-verif-1 |
| **PD9** | **Tenue.** Créé à 21:13:04, Succeeded au plus tard à 21:13:12, soit 8 s. Les conteneurs ont tourné de 21:13:09 à 21:13:10 | pod-essai-1 |
| **PD10** | **Tenue.** Pod supprimé à 21:13:12 (NotFound ensuite). La ConfigMap reste (`immutable=true`, 8 fichiers), le PVC aussi (Bound). Face à `pod-releve-2`, seules changent trois lignes : la ConfigMap `fermer-*`, le PVC et le nombre de PVC, de 25 à 26 | pod-verif-1, pod-releve-3 |

**Constat.** L'étape `fermer` de la tâche à sec tourne dans le cluster avec son script inchangé, sous `prefetch-sortie` et les règles d'admission en service, et tout s'y passe comme au banc :
- **la fermeture** de sample-app au commit en service est égale, octet pour octet, à celle du banc. Face à celle de Hermeto (`f-1`), le `.mod` et le `.zip` de chi sont égaux ; Hermeto livre en plus `list`, `.info`, `.lock` et `.ziphash`, et `.build-config.json` ;
- **`bom.json` y est**, comme promis par la décision « Plus tard » ;
- **le réseau** ne va que vers le DNS du cluster, Forgejo et une adresse publique en 443 ;
- **la mémoire** reste à un huitième de la limite que Tekton donnerait. Ce pic de 64 Mio est mesuré sur sample-app seul, soit deux fichiers Go ; un projet plus gros n'est pas mesuré.

Faisable n'est pas adopté : c'est un pod nu, sans Tekton, sans Chains, sans signature ni porte.

**Gardé dans le cluster** pour le second pod : `configmap/fermer-49f060449a` et `pvc/essai-prefetch-gomod-sortie` (la fermeture y est). Rien n'est écrit dans Zot. `pod.sh nettoyer` les supprime par leur nom, sur accord.

**Gardé sur le poste** : `~/.cache/supply-chain-argo-l3/tache/pod`. Il contient les rendus, `service-pod.json` et `pod-fin.json` ; `pod.sh nettoyer` y lit le nom de la ConfigMap. Le miroir `~/.cache/supply-chain-argo-l3/tache/forgejo` est gardé aussi, pour `passage_forgejo` et `repetition_pod`.

**Erratum (21:16:32).** Deux phrases de la première version de ces résultats (`6f9be4e2`) allaient au-delà des journaux.
- La clause de PD5 sur `f-1` ne s'appuyait que sur une lecture du brouillon, à 16 caractères. Elle est maintenant journalisée en entier dans [pod-f1-1](resultats/pod-f1-1.log), 21:16:04 UTC. `f-1` compte 7 fichiers, dont 6 sous `deps/`. Le `.mod` et le `.zip` sont égaux à ceux du pod, sha256 entiers ; le verdict reste « Tenue ».
- Le constat disait « sa part Go est celle de Hermeto ». C'est faux pour les fichiers d'à côté : la phrase est corrigée plus haut.
- Deux lignes sont ajoutées : la portée du pic mémoire, et ce qui reste sur le poste.

**Suite** : le second pod, `publier-fermeture` (variante à deux lignes qui garde `bom.json`), qui lira ce PVC et écrira dans Zot. Il demande un relevé de ce qu'il touche (compte `poc-fermetures`, secret `zot-fermetures`, politique de sortie de ses pods), ses prédictions, puis un accord à part, puisque l'écriture est définitive.

## Second pod d'essai, `publier-fermeture` : relevé, préparation à sec et prédictions avant passage (21:51:14)

Le second pod lance l'étape `publier` de la variante à deux lignes ([`tache/publier-fermeture.yaml`](tache/publier-fermeture.yaml), décision « A : couche ») sur la fermeture que le premier pod a laissée dans le PVC. Il pousse dans Zot avec le compte `poc-fermetures`. C'est une écriture définitive, d'où un accord à part, sur l'objet rendu ci-dessous.

**Relevé de l'état déployé**, en lecture seule ([pod-releve-publier-1](resultats/pod-releve-publier-1.log), 21:41 UTC).
- **Pods de `publier-fermeture`.** Neuf, tous réussis. Le pod de référence est `f2-prefetch-1-publier-pod`, celui du PipelineRun qui a servi de référence au premier pod ; sa copie est dans `~/.cache/supply-chain-argo-l3/tache/pod2/service-pod.json`. Sa TaskRun a publié `builds/fermetures/sample-app@sha256:74c265e7…`.
- **Réseau.** Avec ses labels complets comme avec le seul `tekton.dev/task=publier-fermeture`, une seule politique de `builds` le sélectionne : `builds-sans-internet`. Elle refuse les adresses publiques et laisse passer les plages privées, donc Zot sur `192.168.161.13:5000`.
- **Secret `zot-fermetures`.** Seuls les noms de clés sont affichés : une clé, `config.json`. Les neuf pods qui le montent sont tous des pods de `publier-fermeture`.
- **Admission et droits.** Une seule expression déployée nomme un secret : `tekton-references` refuse un workspace de type secret dans une TaskRun. **Rien ne refuse un pod qui monte `zot-fermetures`.** Le commentaire de la tâche (« monté par cette seule tâche signée ») tient par les droits, pas par l'admission. Le compte `build` ne peut ni créer de pod dans `builds` ni lire le secret ; le contrôleur de Tekton et le kubeconfig du poste peuvent les deux.
- **Image de l'étape.** `outils-horodatage@c7bebae2`, la même dans la tâche signée et dans le pod de référence. Elle porte un busybox statique 1.37.0 sous `/busybox` (sha256 `62035898…`, 381 applets) et `oras` sous `/usr/local/bin` (`2be7e2b6…`, le binaire de mise). Hors de `/busybox`, le PATH de l'image ne porte que `cosign`, `oras` et `timestamp-cli` : rien ne masque les applets du script et du bilan, tous présents ([pod-image-path-1](resultats/pod-image-path-1.log)). Le busybox du banc SBOM était un autre binaire (nixpkgs 1.36.1, `49227c02…`) : la répétition ci-dessous prend celui de l'image.
- **Image de `place-scripts`** : `mirrored-library-busybox@ad9fa4d0`, avec `sh`, `base64` et `sha256sum`.
- **Zot**, en lecture anonyme. 157 dépôts, dont 5 sous `builds/fermetures/`. `builds/fermetures/essai` existe, le dépôt d'essai de la brique 03 (`prefetch.sh compte`), avec un tag, `chains`.
- **`zot.json` du dépôt.** Aucune règle n'accorde `delete`, et il n'y a pas d'`adminPolicy`. Sous `builds/fermetures/**`, `poc-fermetures` lit, et ne crée que par digest (condition CEL `req.referenceType != "tag"`). La rétention de `**` garde les manifestes sans tag (`deleteUntagged=false`). Le fichier fait 8068 octets, comme le `config.json` posé le 23/11 à 21:37:28 par `stockage.sh`. Son dernier changement, sur toutes les branches, est `1dd1b59e`, à 13:19:57 UTC le même jour, et il est égal sur les deux branches ([pod-zot-json-1](resultats/pod-zot-json-1.log)). `stockage.sh` a changé depuis (`e61a4da6`, 24/11). La configuration déployée n'est pas relue, il faudrait `sudo`.
- **Objets gardés.** Le PVC `essai-prefetch-gomod-sortie` est Bound, sur `sc-build`, et aucun pod ne le monte ; `configmap/fermer-49f060449a` est immuable.
- **Autre session (07d).** `s6-07d-fermeture-1` et `-2` ont publié dans `builds/fermetures/sample-app-deb` (21:08 à 21:09 UTC), puis `s6-07d-deb-1` et `-2` ont tourné de 21:25 à 21:38 UTC. Aucun nom ne recoupe ceux de l'essai.
- **Exportateur des KPI** (brique 20). Le code de la branche principale (`exportateur-zot.sh` l. 29, `recalcul.py` l. 196 à 227, [pod-kpi-lecture-1](resultats/pod-kpi-lecture-1.log)) ne lit que le catalogue et les tags de `builds/sample-app`, `-deb` et `-rpm`. Un manifeste sans tag sous `builds/fermetures/` ne lui parvient pas. Le service déployé n'est pas relu.
- **Audit dans Loki.** Le journal d'audit de Zot (`{source="audit-zot"}`) montre chaque écriture avec son sujet, son action, son objet et son code. Exemple relu : le PUT du manifeste `e47f8719` par `poc-fermetures` à 21:09:34, pour la 07d ([pod-audit-zot-1](resultats/pod-audit-zot-1.log)).

**Ce qui change**, commité avec cette section, sans rien dans le cluster ni dans Zot :
- `pod.sh`, quatre étapes neuves. `releve_publier` et `admission_publier` lisent seulement ; `essai_publier` exige `ACCORD`.
  - **La garde d'`essai_publier`** : pod absent, PVC Bound et monté par personne, manifeste prévu absent de Zot (404).
  - **Après le pod, quel que soit son code**, l'étape relit Zot depuis le poste : écrit ou non, couches face aux fichiers du PVC, tags, catalogue. Elle relit aussi l'audit de Zot dans Loki, avec le client de contrôle de la 19b.
- `tache.py pod_publier` rend le pod `essai-publier-fermeture` depuis la variante, avec l'image de la tâche signée.
  - **`placer`** pose le script (`script_tekton`, sha256 `71c1946a…`) et un `bilan.sh` (`160f39d2…`) depuis du base64, avec l'image et le securityContext de `place-scripts`.
  - **`step-publier`** imprime l'état d'avant (montage du PVC, empreintes, noms des fichiers de `/etc/zot`), lance le script inchangé, puis imprime les résultats, l'index du layout et la mémoire.
  - **Rien n'imprime le contenu de `/etc/zot`.**
- `sbom.sh pod2` (`sbom_publie.py repetition_pod2`) rejoue les conteneurs rendus contre le Zot jetable : octets du script et du bilan décodés de l'env de `placer`, busybox de l'image (empreinte contrôlée) avec ses applets, `oras` de mise, et la fermeture de `tache.sh passage_forgejo 2` montée en lecture seule.

**Le pod face au pod en service** ([pod-admission-publier-1](resultats/pod-admission-publier-1.log)). Égaux : compte `build`, `nodeSelector`, tolérance de zone, `securityContext` du pod et du pas, image du pas, image et securityContext de `placer` face à `place-scripts`, absence de `runtimeClassName`, de `host*` et de `hostAliases`, jeton non monté, volumes `ca-poc`, `zot` et `layout`. Écarts, chacun voulu :

| Champ | Essai | Service | Raison |
|---|---|---|---|
| `DEPOT` | `sc-stockage.poc.test:5000/builds/fermetures/essai` | `…/builds/fermetures/sample-app` | Dépôt d'essai ; le choix fait partie de l'accord |
| `activeDeadlineSeconds` | 900 | 5400 | Borne de l'essai |
| `affinity` | aucune | assistant d'affinité de Tekton | Un seul pod ; `local-path` attache le PVC à `sc-build` |
| ressources | 50m/64Mi, 1/512Mi | aucune (23/11) | `config-defaults` d'aujourd'hui ; `limites-obligatoires` |
| montages | sans `/tekton/{bin,steps,downward,run/0,creds,home,artifacts}` ni `/workspace` | ceux de Tekton | Script lancé directement, sans entrypoint |
| PVC | `readOnly` au volume et au montage | `readOnly` au montage | Double garde : le pod ne peut pas changer la preuve |
| labels | `tekton.dev/task=publier-fermeture` seul | ceux de Tekton | La même politique les sélectionne, `builds-sans-internet` |

**Essai à sec et journaux.** Les étapes sont d'abord essayées dans le brouillon (dès 21:40:02 UTC), puis journalisées de 21:41:34 à 21:50:53 UTC, deux lectures du brouillon comprises (`pod-image-path-1`, `pod-audit-zot-1`).
- [tache-passage-forgejo-2](resultats/tache-passage-forgejo-2.log) : la fermeture du miroir de Forgejo, refaite. Arbre `bd1ff52e15ab54a2`, celui du PVC, avec les mêmes quatre sha256 que `pod-essai-1`.
- [sbom-pod2-1](resultats/sbom-pod2-1.log) : la répétition rend code 0. Le PVC rejoué est monté `ro`. Le pas publie `builds/fermetures/essai@sha256:51a822e62ef19c9ab476f3de6ce50651c8837afe004e7537fc1f286151491235`, 4 couches, `bom.json` en couche, chaque couche égale à son fichier. Le dépôt n'a aucun tag. C'est le digest de SB3 (`51a822e6`), recalculé ici depuis les octets du PVC.
- [pod-admission-publier-1](resultats/pod-admission-publier-1.log) : `kubectl create --dry-run=server` rend code 0, sans avertissement. Le pod admis est égal au rendu, sauf le `defaultMode: 420` que le serveur ajoute aux volumes ConfigMap et secret. Aucun jeton monté. Le manifeste prévu répond 404. Hubble est lisible dans l'agent de `sc-build`.

**Prédictions** du passage : `ACCORD='…' ./pod.sh essai_publier`, journal `pod-essai-publier-1`. Le rendu est le pod `e7108608…`.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **PP1** La garde passe : pod absent, PVC Bound monté par personne, `essai@51a822e6` en 404, tags `["chains"]`, 157 dépôts. Puis `pod/essai-publier-fermeture created` | sortie de `essai_publier` | haute |
| **PP2** Pod placé sur `sc-build`. `placer` tourne sur `ad9fa4d0` et `step-publier` sur `c7bebae2` (imageID). Pod Succeeded moins de 60 s après sa création | état final, heures | haute |
| **PP3** `placer` : code 0, `script-0` `71c1946af975ac04…`, `bilan.sh` `160f39d23478aa62…` | journal de `placer` | haute |
| **PP4** Avant le script : `/workspace/sortie` monté `ro`, 4 fichiers aux sha256 de `pod-essai-1` (`bom.json` `1e31d954…`, `.mod` `a8921a2e…`, `.zip` `4d7cceff…`, `fermeture.json` `9a851a54…`), `/etc/zot` ne contient que `config.json`, `/layout` et `/tekton/results` sont vides | journal du pas | haute |
| **PP5** Le pas rend code 0 et la ligne « publiée : sc-stockage.poc.test:5000/builds/fermetures/essai@sha256:51a822e6… (4 couches, relue en lecture anonyme) ; SBOM en couche : 1e31d954… ». `IMAGE_URL` et `IMAGE_DIGEST` sont ceux de la répétition, et l'index du layout est le même (manifeste de 1406 octets) | journal du pas | haute (mêmes binaires et mêmes octets ; seuls le compte et le réseau diffèrent) |
| **PP6** Zot relu depuis le poste : `essai@51a822e6` répond 200, le sha256 du manifeste est le digest, `artifactType` `application/vnd.supply-chain.deps-closure.v1`. Ses 4 couches sont les 4 fichiers du PVC, chemins et sha256, `bom.json` compris | fin de `essai_publier` | haute |
| **PP7** Aucun tag ni signature : les tags de `builds/fermetures/essai` restent `["chains"]`, il n'y a ni `.sig` ni `.att` pour `51a822e6` (pas de TaskRun, donc pas de Chains), et le catalogue ne change pas. Ce sont les seules entrées de Zot que lit l'exportateur des KPI | fin de `essai_publier` | haute |
| **PP8** Audit dans Loki : les écritures sur `/v2/builds/fermetures/essai/` depuis la création du pod sont toutes du sujet `poc-fermetures`. On y trouve les envois de couches et un PUT du manifeste par digest `sha256:51a822e6…`, en 201, sans aucun PUT de tag | fin de `essai_publier` | moyenne (délai d'expédition par Alloy, borné à 60 s) |
| **PP9** Flux de Hubble émis par l'IP du pod : rien que FORWARDED, vers deux destinations seulement, le DNS du cluster (53) et `192.168.161.13:5000`. Aucune adresse publique, 0 DROPPED | `flux` de `pod.sh` | moyenne (Hubble peut perdre des flux) |
| **PP10** `memory.max` = 536870912. `memory.peak` est lisible et reste sous 128 Mi. Pas d'OOMKilled | journal du pas, état final | moyenne |
| **PP11** Après le passage : le pod est supprimé ; le PVC (Bound, monté par personne) et la ConfigMap restent. Face à `pod-releve-publier-1`, le relevé suivant (`pod-releve-publier-2`) ne change que par les heures et par les PipelineRuns d'autres sessions | relevé `pod-releve-publier-2` | haute |

**Réserves, écrites d'avance.**
- **L'écriture est définitive.** Aucun compte de `zot.json` ne peut supprimer, et la rétention garde les manifestes sans tag. Seul un rejeu de zéro l'effacerait (perte acceptée en démo). La configuration déployée n'est pas relue (voir le relevé).
- **Le pod monte `zot-fermetures` hors de la tâche signée.** L'accord porte aussi sur cela. L'admission ne l'empêche pas ; seuls les droits le font (constat du relevé).
- **Un pod nu, pas une TaskRun** : ni Chains, ni signature, ni porte. La fermeture publiée reste **non signée**. La forme A dit « Chains signe le SBOM avec la fermeture » : ce pod ne l'exerce pas.
- **Le dépôt est un choix.** `builds/fermetures/essai`, le dépôt d'essai de la 03, est rendu ici ; il porte déjà un artefact de test et le tag `chains`. Un autre dépôt demande un nouveau rendu et une nouvelle admission. Le digest ne change pas, puisqu'il ne dépend pas du dépôt. Les prédictions PP1, PP6 et PP7 nommeraient alors ce dépôt, et un dépôt neuf ajouterait une entrée au catalogue.
- **La répétition ne rejoue ni le compte ni la condition CEL** : le Zot jetable est ouvert. Ces deux points sont mesurés par la brique 03 (`f2-compte`). Le script y est lancé par `sh`, pas par son `#!`.
- **`pod.sh nettoyer` reste hors de cet accord** : le PVC sert de preuve jusqu'aux verdicts.

**Additif avant l'accord (21:55:50).** Après une relecture du conseiller, le lanceur est corrigé sans que le rendu change : pod `e7108608…`, comme dans `pod-admission-publier-1`. Les prédictions tiennent, avec la précision de PP6.
- **La relecture de Zot ne teste plus le seul digest prévu.** Un manifeste sans tag n'apparaît ni dans `tags/list` ni dans le catalogue. `essai_publier` lit donc d'abord l'audit, puis relit chaque digest connu :
  - le digest prévu ;
  - ceux que le pas imprime (`IMAGE_DIGEST`, index du layout) ;
  - ceux des PUT de manifeste de l'audit.
  
  Les couches sont comparées sur le digest écrit, celui du pas d'abord. L'extraction a été essayée hors cluster, sur les lignes de `sbom-pod2-1` plus une ligne d'audit inventée.
- **Le passage tourne en arrière-plan.** Au pire, l'attente (240 tours), la suppression (120 s) et l'audit (60 s) dépassent la limite d'une commande au premier plan.
- **Le digest est prévu, pas imposé.** Le pod publie ce que contient le PVC, et rien ne l'arrête si une empreinte diffère. PP6 compare les couches aux fichiers que le pas a lus.
- **PP6 précisée** : aucun autre digest connu n'est écrit, c'est-à-dire aucune ligne « NON PRÉVU » en 200.
- **Un mot corrigé dans le relevé.** `kubectl` lit l'objet secret entier ; seuls les noms de clés sont affichés. « Lus » devient « affichés » plus haut et dans `pod.sh`. Le journal `pod-releve-publier-1` garde son titre d'origine.

## Second pod d'essai, `publier-fermeture` : résultats (26/11/2026, 21:56 UTC)

Accord du propriétaire : « J'autorise, dépôt essai (Recommandé) ». La question nommait :
- le pod et le hash de son rendu ;
- `builds/fermetures/essai@sha256:51a822e6…`, digest prévu et non imposé ;
- une écriture définitive et non signée ;
- le montage de `zot-fermetures` hors de la tâche signée ;
- la sortie réseau ;
- les quatre PipelineRuns de la 07d.

Le passage tourne en arrière-plan, sur le lanceur de `457f98ef`, de 21:56:47 à 21:56:54 UTC ([pod-essai-publier-1](resultats/pod-essai-publier-1.log)). Il est suivi de [pod-verif-publier-1](resultats/pod-verif-publier-1.log) (21:57:20) et de [pod-releve-publier-2](resultats/pod-releve-publier-2.log) (21:57:22). Verdicts rendus le 26/11 à 21:58:25 UTC.

| Prédiction | Verdict | Journal |
|---|---|---|
| **PP1** | **Tenue.** Garde : `essai@51a822e6` en 404, tags `["chains"]`, 157 dépôts ; pod absent, PVC Bound monté par personne. Puis `pod/essai-publier-fermeture created` | pod-essai-publier-1 |
| **PP2** | **Tenue.** Pod placé sur `sc-build`. `placer` a l'imageID `ad9fa4d0…`, `step-publier` `c7bebae2…`, toutes deux déjà présentes sur le nœud. Créé à 21:56:48, Succeeded au plus tard à 21:56:54 : 6 s | pod-essai-publier-1 |
| **PP3** | **Tenue.** `placer` : code 0, `script-0` `71c1946af975ac04…`, `bilan.sh` `160f39d23478aa62…` | pod-essai-publier-1 |
| **PP4** | **Tenue.** `/workspace/sortie` monté `ro`. Les 4 fichiers ont les sha256 de `pod-essai-1`, arbre `bd1ff52e15ab54a2` recalculé depuis le journal. `/etc/zot` ne contient que `config.json` ; `/layout` et `/tekton/results` sont vides | pod-essai-publier-1, pod-verif-publier-1 |
| **PP5** | **Tenue.** Code 0. La ligne est « publiée : sc-stockage.poc.test:5000/builds/fermetures/essai@sha256:51a822e6… (4 couches, relue en lecture anonyme) ; SBOM en couche : 1e31d954… ». `IMAGE_URL` et `IMAGE_DIGEST` sont ceux de la répétition, et l'index du layout est le même, au caractère près (manifeste de 1406 octets) | pod-essai-publier-1, sbom-pod2-1 |
| **PP6** | **Tenue.** `essai@51a822e6` répond 200 ; le sha256 du manifeste relu est le digest ; `artifactType` `application/vnd.supply-chain.deps-closure.v1`. Les 4 couches sont les 4 fichiers du PVC, chemins et sha256, `bom.json` compris (1252 octets). Seul digest connu : le prévu, donc aucune ligne « NON PRÉVU » | pod-essai-publier-1 |
| **PP7** | **Tenue.** Tags `["chains"]` inchangés ; 0 `.sig` et 0 `.att` pour `51a822e6` ; catalogue inchangé | pod-essai-publier-1 |
| **PP8** | **Tenue.** Loki montre 9 écritures, toutes de `poc-fermetures`, de 21:56:51 à 21:56:52 : 4 POST d'envoi (202), 4 PUT de couche (201, aux digests des 4 fichiers) et le PUT du manifeste `sha256:51a822e6…` (201). Aucun PUT de tag. Aucun envoi pour le config vide : on en déduit que Zot l'avait déjà, puisque le PUT du manifeste a réussi sans lui | pod-essai-publier-1 |
| **PP9** | **Tenue.** 46 flux, tous FORWARDED, 0 DROPPED, vers deux destinations et seulement elles. 16 et 16 vers `10.42.2.238:53` et `10.42.0.109:53`, les deux pods `rke2-coredns` ; 14 vers `192.168.161.13:5000`, l'adresse de `sc-stockage` où le lanceur lit Zot. `pod-verif-publier-1` lui associe `cilium-zzqkh`, un pod hostNetwork qui partage l'adresse du nœud. Aucune adresse publique | pod-essai-publier-1, pod-verif-publier-1 |
| **PP10** | **Tenue.** `memory.max` 536870912 ; `memory.peak` 11595776, environ 11 Mio. Raison Completed, pas d'OOMKilled | pod-essai-publier-1 |
| **PP11** | **Tenue.** Pod supprimé à 21:56:54 (NotFound ensuite). Le PVC reste Bound et monté par personne ; la ConfigMap reste immuable. `pod-releve-publier-2` ne diffère de `-1` que par les heures et par le titre de la ligne du secret (le mot corrigé dans l'additif). Aucun PipelineRun d'une autre session entre les deux | pod-verif-publier-1, pod-releve-publier-2 |

**Constat.** L'étape `publier` de la variante tourne dans le cluster avec son script inchangé, sous `builds-sans-internet`, le compte `poc-fermetures` et l'image de la tâche signée, et tout s'y passe comme dans la répétition :
- **la fermeture de sample-app est publiée avec son SBOM en couche**, au digest calculé d'avance depuis les octets du PVC (`51a822e6`, celui de SB3). C'est la forme A de la décision « A : couche » ;
- **le compte ne fait que ce que `zot.json` lui permet** : création par digest, aucun tag. L'audit nomme chaque écriture. Il est lu dans Loki, la source que Grafana interroge (19b), et pas dans Grafana même ;
- **le réseau** ne va que vers le DNS du cluster et Zot ;
- **la mémoire** reste vers 11 Mio, mesurée sur sample-app seul (4 fichiers, 111 Kio de zip).

Faisable n'est pas adopté : c'est un pod nu, sans Tekton ni Chains, sans signature ni porte. La fermeture publiée **n'est pas signée**, et la promesse de la forme A, « Chains signe le SBOM avec la fermeture », reste à mesurer, avec une TaskRun signée.

**Écrit dans Zot, définitivement** : `builds/fermetures/essai@sha256:51a822e62ef19c9ab476f3de6ce50651c8837afe004e7537fc1f286151491235`, sans tag ni signature. Les tags et le catalogue n'ont pas changé, et le code de l'exportateur des KPI ne lit que les tags des trois dépôts de produits. La porte et le rejeu indépendant ne sont pas relus ici.

**Gardé dans le cluster** : `configmap/fermer-49f060449a` et `pvc/essai-prefetch-gomod-sortie`. `pod.sh nettoyer` les supprime par leur nom, sur un accord à part.

**Gardé sur le poste** : `~/.cache/supply-chain-argo-l3/tache/pod2`, 85 Mo. On y trouve les rendus, `service-pod.json`, `pod-fin.json`, `step-publier.log`, `manifeste.json`, et les layouts des deux images, que `sbom.sh pod2` relit. La fermeture de `passage-forgejo-2` est gardée aussi, pour la répétition.

**Suite, sans décision** :
- la signature de la tâche renommée : troisième version de `taches.yml`, pipeline `prefetch-sample-app` rendue de nouveau. Chaque étape demande son accord ;
- le nettoyage du PVC et de la ConfigMap. `fermer-49f060449a` est aussi la ConfigMap que monterait la tâche signée ; la supprimer obligerait à la recréer, à l'identique puisqu'elle est immuable ;
- le constat du relevé sur `zot-fermetures` : le secret n'est gardé que par les droits, et l'admission laisse un pod nu le monter. Aucune règle n'est proposée ici ;
- les fichiers du service qui écartent `bom.json` (`s4b.sh`, `s5.sh`, `prefetch.sh`, `closure.sh`), toujours non traités.

**Erratum (22:02:22).** Après une relecture du conseiller, cinq phrases de la première version de ces résultats et du relevé (`07e80713`) sont ramenées aux journaux. Les verdicts ne changent pas.
- **Lecteurs du dépôt d'essai.** Elle disait : « aucun lecteur du service ne le voit : la porte, l'exportateur des KPI et le rejeu indépendant… ». Seul le code de l'exportateur a été lu, et c'était par un script du brouillon. La lecture est maintenant journalisée ([pod-kpi-lecture-1](resultats/pod-kpi-lecture-1.log)). La porte et le rejeu sont marqués « non relus ».
- **`zot.json`.** La date et le commit cités dans le relevé étaient tapés dans `pod.sh`, pas mesurés par le journal. [pod-zot-json-1](resultats/pod-zot-json-1.log) les mesure : aucun changement du fichier sur aucune branche depuis `1dd1b59e`, fichier égal sur les deux branches, 8068 octets. `stockage.sh` a changé le 24/11 ; son effet sur la configuration déployée n'est pas relu.
- **PP9.** `192.168.161.13` est l'adresse du nœud `sc-stockage`. `pod-verif-publier-1` l'attribue à un pod hostNetwork, `cilium-zzqkh`. Dans le même journal, `artifactType: null` est celui du descripteur rendu par `oras manifest fetch --descriptor` ; le manifeste relu par le lanceur porte bien `application/vnd.supply-chain.deps-closure.v1`.
- **Grafana.** L'audit a été lu dans Loki avec le client de contrôle, et pas dans Grafana.
- **Config vide.** Son absence parmi les envois est une déduction, désormais écrite comme telle.
- **Ajout à la suite** : le nettoyage supprimerait aussi la ConfigMap que monterait la tâche signée.

## Signature locale des deux tâches : relevé, répétition et prédictions avant passage (22:23:49)

**Ce qui serait signé.** Deux objets, rendus comme pour les pods d'essai (`tache.py a_signer`) :
- **`prefetch-gomod`**, troisième version sous ce nom (décision « Garder prefetch-gomod ») : rendu `ffb97770…` ;
- **la variante de `publier-fermeture`**, qui garde `bom.json` (décision « A : couche ») : rendu `ebe75319…`. Sans elle, la forme A n'est jamais exercée, puisque la version en service écarte `bom.json`.

La clé est celle des tâches (`~/.cache/supply-chain-poc/08/secrets/taches.key`), lue par `tkn` et jamais affichée. Les deux signées seraient versionnées sous `tache/` : `prefetch-gomod.v3.signee.yaml` et `publier-fermeture.v2.signee.yaml`.

**Ce qui n'est pas dans ce lot** :
- le vrai Zot : aucun bundle poussé ;
- le cluster : admission en `--dry-run=server` seulement ;
- la liste revue `taches.yml` ;
- la pipeline `prefetch-sample-app`. `prefetch.sh` la signe à chaque passage, avec les références des bundles, et elle ne figure pas dans la liste.

**Ce qui change**, commité avec cette section :
- [`signature.sh`](signature.sh), neuf, avec trois étapes :
  - `releve`, en lecture seule ;
  - `repetition`, avec deux clés jetables P-256 créées puis effacées ;
  - `signer`, avec la clé des tâches et sur accord (`ACCORD`, recopié au journal). Rendus et empreintes hors signature doivent égaler ceux épinglés par la répétition, et les versions doivent être absentes avant.

  Sans accord, `signer` s'arrête avant de lire la moindre clé ([signature-garde-1](resultats/signature-garde-1.log)). La répétition et le passage suivent le même chemin ; seule la clé change ;
- `tache.py` : `a_signer`, `cm_egale`, `egale_signee`, `ecarts_taches` et `scripts`. Ce sont des aides de lecture ; le rendu de la tâche et celui de la variante ne changent pas.

**Relevé** (22:21:44 UTC, [signature-releve-1](resultats/signature-releve-1.log), égal au brouillon de 22:20:32 à deux lignes près, celles de `taches.yml` et de `porte.rego`, corrigées : la recherche de commit prenait le chemin depuis le dossier courant ; complété par [signature-releve-2](resultats/signature-releve-2.log), voir l'additif) :
- **Liste revue déployée.** La ConfigMap `porte/porte` porte le `taches.yml` de la branche principale au commit `e0f94cf4` ; elle a été modifiée par `kubectl-patch` à 21:51:07 UTC. Ce fichier a trois références que cette branche n'a pas, ajoutées ce soir par des commits de la 07d (relevé 2) : `construire-builder@ee7e49ac` et `preparer-builder@b4635986` (`9d730488`), `construire-deb@fc29f221` (`e0f94cf4`). Cette branche n'en a aucune que la principale n'a pas. `porte.rego` est le même partout (`eecaf46c`).
- **Vérification par Tekton.** Une seule `VerificationPolicy`, `builds/taches-plateforme`, en `enforce`, avec le motif `sc-stockage.poc.test:5000/tekton/(tasks|pipelines)/…`. Sa clé est `taches.pub` (`9e118e03…`). Le feature-flag `trusted-resources-verification-no-match-policy` vaut `fail`.
- **`tekton-references`** (Deny) exige un bundle de `tekton/tasks` ou `tekton/pipelines` épinglé par digest, sans regarder lequel. Aucun autre objet d'admission relevé ne cite `tekton/tasks` : les 8 autres ValidatingPolicies, l'ImageValidatingPolicy, les 3 ValidatingAdmissionPolicies. Il n'y a ni ClusterPolicy ni Policy de Kyverno. Aucune des 9 ValidatingPolicies ne porte de digest littéral ni le mot « taches » (cela n'est compté que pour elles).
- **Zot.** `tekton/tasks/prefetch-gomod` a les tags `f2` (`5e7e5662`) et `s4b` (`170bef53`), `publier-fermeture` `f2` (`7fa92ad3`) et la pipeline `f2` (`17aff581`). Les trois digests des tâches sont ceux de la liste déployée.
- **Builds.** `fermer-49f060449a` est immuable et égale au rendu, à l'octet. Le PVC est Bound et monté par personne.
- **Autres sessions.** Les seuls PipelineRuns depuis 20:00 UTC sont les quatre de la 07d (`s6-07d-*`), finis à 21:38:45. Aucun TaskRun en cours.

**Conséquence du relevé.** D'après ce relevé, rien de déployé ne lie une tâche exécutable à `taches.yml`. Seule la ConfigMap `porte/porte` porte ce fichier : c'est la seule, tous espaces confondus, dont une clé nomme `taches` ou `porte` (relevé 2). Une fois signée, `prefetch-gomod` v3 ne serait plus arrêtée que par deux choses : un bundle poussé dans `tekton/tasks`, et la création d'un PipelineRun. La liste revue ne gouverne que ce que la porte accepte ensuite. Et une signature ne se retire pas, sauf en changeant la clé des tâches.

**Répétition** (22:21:45 à 22:21:48 UTC, [signature-repetition-1](resultats/signature-repetition-1.log)) : 45 cas, 0 écart. Rejouée après l'additif (22:28:30 à 22:28:33 UTC, [signature-repetition-2](resultats/signature-repetition-2.log)) : 46 cas, 0 écart, mêmes rendus et mêmes empreintes hors signature, d'autres digests de bundle. Ces répétitions donnent le contenu des prédictions qui suivent.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **SG1** Gardes passées, accord recopié ; clé publique de signature `9e118e036265b4de`, l'autre clé est jetable | en-tête du journal | haute |
| **SG2** Rendus égaux aux épinglés : `prefetch-gomod` `ffb9777004a5f50e…`, `publier-fermeture` `ebe75319706350986…`. `fermer-49f060449a` immuable et égale au rendu | étape 1 | haute |
| **SG3** Les deux rendues et les deux signées admises en dry-run serveur (code 0). Le témoin au nom de pas invalide est refusé par `validation.webhook.pipeline.tekton.dev` | étapes 2 et 4 | haute |
| **SG4** Témoins : `prefetch-gomod` v1 en service est acceptée par `taches.pub` et refusée par une clé jetable | étape 3 | haute |
| **SG5** Chaque `tkn task sign` rend 0. Chaque signée est acceptée par `taches.pub`, refusée par une clé jetable, a une seule ligne de signature, et est égale au rendu une fois normalisée. Sont retirés : la signature, les annotations vides, `stepTemplate.resources` et `steps[0].resources` (`{}` écrits par tkn) | étape 4 | haute |
| **SG6** **Empreinte hors ligne de signature** : `prefetch-gomod` `f2164646a0fd11c754b651c05a977f5d8c8e835f7f14639377baa889194a7885`, `publier-fermeture` `3bf6697ec6b96d8b4f2dc52a6d67752a5098ab3e45a5b3b2042d098bc905d73a`. Ce sont les valeurs de la répétition, égales sous les clés jetables a et b | étape 4 | haute |
| **SG7** Trois négatifs refusés : ConfigMap du code renommée, empreinte `2c396824` changée d'un caractère, image de `publier` changée d'un caractère | étape 4 | haute |
| **SG8** Signé = joué. `prefetch-gomod` : script brut `5f0d52b95849e6b1…`, script placé `7d13a8f4…` (le `script-0` de `pod-essai-1`), image `68e0ae70`, ConfigMaps `ca-poc` et `fermer-49f060449a`. `publier-fermeture` : script placé `71c1946a…` (le `script-0` de `pod-essai-publier-1`), image `c7bebae2` | étape 5 | haute |
| **SG9** Écarts face aux versions en service, normalisées. `prefetch-gomod` face à la v1 : 6, à savoir le volume et le montage du code, `HERMETO_GOMOD__PROXY_URL` remplacé par `FERMER_GIT` (nom et valeur, 2 écarts), le pas `prefetch` renommé `fermer`, et le script (5 lignes ôtées, 12 ajoutées). `publier-fermeture` : 1, les 2 lignes de `bom.json` | étape 6 | haute |
| **SG10** Zot jetable : les trois témoins redonnent `5e7e5662`, `170bef53` et `7fa92ad3`. Pour chaque nouvelle signée, deux poussées donnent le même digest. Ce digest n'est pas prévisible : la signature ECDSA est aléatoire, et les deux répétitions journalisées ont donné d'autres digests (`df82163e`/`4b57f32d`, puis `6cd5d35f`/`d7d6e547`) | étape 7 | haute |
| **SG11** Versions écrites sous `tache/` et égales aux signées ; bilan de 42 cas, 0 écart, code de sortie 0. La répétition 2 a 46 cas : elle écrit aussi les versions, dans son dossier de travail ; la vérification sous la clé b (4 cas) n'est pas rejouée au passage | étape 8 | haute |
| **SG12** Rien d'autre. Le dossier de travail est effacé, clés jetables comprises. Un relevé d'après ne diffère de `signature-releve-2` que par les heures, la tête du dépôt dans l'en-tête et la dernière ligne, où les deux versions deviennent « PRÉSENTE ». Cela vaut si aucune autre session n'écrit entre-temps. Le dépôt ne gagne que les deux versions et les journaux | `signature.sh releve`, `git status` | haute |

**Réserves, écrites d'avance.**
- **La liste revue appartient à la branche principale.** Ajouter les deux digests ici, puis déployer la ConfigMap `porte` depuis cette branche, retirerait les trois références de la 07d. L'ajout se fera dans la branche principale, ou après une fusion. Rien de tout cela n'est fait ici.
- **Les étapes suivantes demandent chacune leur accord** :
  - les bundles dans le vrai Zot, sous un tag neuf, jamais `f2` ni `s4b` ;
  - la pipeline rendue avec leurs références ;
  - un PipelineRun d'essai, avec le choix du dépôt de la fermeture (`builds/fermetures/sample-app` ou `essai`) ;
  - la liste revue.
- **Le pas change de nom** (`prefetch` devient `fermer`, donc `step-fermer`). La recherche par grep du relevé 2 ne trouve aucun lecteur de ce nom pour `prefetch-gomod`. `step-prefetch` ne vise que les journaux de `prefetch-rpm` (05), et le `"prefetch"` de `cas_image.py` est le libellé `tekton.dev/pipelineTask` (deuxième argument de `tr()`), pas le pas. Ce n'est pas une preuve.
- **Le proxy Go n'est plus imposé par variable.** `HERMETO_GOMOD__PROXY_URL` disparaît, et la v3 s'en remet à la liste interne de `fermer.py` (`proxy.golang.org`). `prefetch-sortie` ouvre toujours tout le 443 public.
- **deb reste sur Hermeto**, par la v2 qui prend `paquets`.

**Additif avant l'accord (22:29:18).** Après une relecture du conseiller, avant toute question :
- **`signature.sh`** :
  - chaque refus de `tkn task verify` journalise sa raison. Les six refus de la répétition 2 donnent tous « invalid signature when validating ASN.1 encoded signature », la bonne raison pour SG4, SG5 et SG7, et non une erreur de lecture ;
  - l'étape 8 tourne aussi en répétition, vers le dossier de travail. Seules la clé et la destination diffèrent alors du passage ;
  - le code de sortie vaut 0 seulement sans écart ;
  - le relevé ajoute trois lectures : le dépôt et le commit de chaque référence de la branche principale absente d'ici ; les ConfigMaps de tous les espaces ; le grep des lecteurs du nom de pas.
- **Journaux** : [signature-releve-2](resultats/signature-releve-2.log) (22:28:28 UTC). Il ne diffère du relevé 1 que par les heures, la tête du dépôt et ces trois ajouts. S'y ajoute [signature-repetition-2](resultats/signature-repetition-2.log).
- **Prédictions** : SG10 cite les digests des deux répétitions journalisées ; le brouillon n'est plus cité. SG11 et SG12 sont précisées : 46 cas en répétition, et les lignes qui changeront dans le relevé d'après. Les quatre empreintes épinglées sont inchangées, et la répétition 2 les retrouve.
- **Texte** : les trois références de la 07d sont nommées par leur dépôt et leur commit. La phrase sur la ConfigMap `porte` et la réserve sur le nom de pas citent désormais le relevé 2.

## Signature locale des deux tâches : résultats (26/11/2026, 22:30 UTC)

Accord du propriétaire : « J'autorise (Recommandé) ». La question nommait :
- les deux objets, par leurs rendus et leurs empreintes hors signature ;
- les deux fichiers écrits, et ce qui reste hors du lot (Zot, cluster, `taches.yml`, pipeline) ;
- les deux changements acceptés face à la v1 : le pas renommé et la variable du proxy retirée ;
- l'irrévocabilité de la signature, sauf changement de clé ;
- l'activité de la 07d. Les relevés 2 (22:28:28) et 3 (22:30:06), qui encadrent la question, montrent les mêmes faits : les quatre PipelineRuns `s6-07d-*` et aucun autre depuis 20:00, aucun TaskRun en cours, ConfigMap `porte` modifiée pour la dernière fois à 21:51:07.

Le passage tourne sur le script de `19930757`, de 22:30:03 à 22:30:06 UTC ([signature-signer-1](resultats/signature-signer-1.log)). Il est suivi de [signature-releve-3](resultats/signature-releve-3.log) (22:30:06) et de [signature-verif-1](resultats/signature-verif-1.log) (22:30:23). Verdicts rendus le 26/11 à 22:31:13 UTC.

| Prédiction | Verdict |
|---|---|
| **SG1** | **Tenue.** Gardes passées, accord recopié tel quel. Clé publique de signature `9e118e036265b4de` ; l'autre clé, jetable, est `d3e2a0f8…` |
| **SG2** | **Tenue.** Rendus `ffb97770…` et `ebe75319…`, égaux aux épinglés. `fermer-49f060449a` est immuable et égale au rendu |
| **SG3** | **Tenue.** Les deux rendues et les deux signées sont admises (code 0). Le témoin est refusé par `validation.webhook.pipeline.tekton.dev` |
| **SG4** | **Tenue.** La v1 en service est acceptée par `taches.pub` et refusée par la clé jetable (« invalid signature ») |
| **SG5** | **Tenue.** Les deux `tkn task sign` rendent 0. Chaque signée est acceptée par `taches.pub`, refusée par la clé jetable (« invalid signature »), porte une seule ligne de signature, et est égale au rendu une fois normalisée, avec les quatre retraits prévus |
| **SG6** | **Tenue.** Hors ligne de signature : `f2164646…` et `3bf6697e…`. Ce sont les valeurs des deux répétitions sous clés jetables |
| **SG7** | **Tenue.** Les trois copies altérées sont refusées, chacune pour « invalid signature » |
| **SG8** | **Tenue.** Script brut `5f0d52b9…`. Scripts placés `7d13a8f4…` et `71c1946a…`, ceux des deux pods d'essai. Images `68e0ae70` et `c7bebae2`. ConfigMaps `ca-poc` et `fermer-49f060449a` |
| **SG9** | **Tenue.** 6 écarts pour `prefetch-gomod` face à la v1, 1 pour `publier-fermeture` (ses 2 lignes), comme prévu |
| **SG10** | **Tenue.** Les trois témoins redonnent `5e7e5662`, `170bef53` et `7fa92ad3`. Deux poussées, même digest : `prefetch-gomod` `sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550`, `publier-fermeture` `sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e`. Comme prévu, ce ne sont pas ceux des répétitions |
| **SG11** | **Tenue.** Versions écrites sous `tache/` et égales aux signées. 42 cas, 0 écart, code de sortie 0 |
| **SG12** | **Tenue.** `signature-releve-3` ne diffère du relevé 2 que par les heures, la tête du dépôt (`19930757`) et la dernière ligne, où les deux versions sont « PRÉSENTE ». [signature-apres-1](resultats/signature-apres-1.log) (22:34:02, ajouté par l'erratum) : aucun dossier de travail de `signature.sh` ; le commit des verdicts `a3d1c567` ne contient que le README, les deux versions et trois journaux |

**Vérification indépendante** ([signature-verif-2](resultats/signature-verif-2.log), refaite par l'erratum ; signature-verif-1 ne pouvait pas échouer). Les fichiers versionnés, relus hors du script :
- sont acceptés par `tkn task verify` et `taches.pub` : code 0, « passes verification » ;
- ont les empreintes hors signature prévues ;
- échouent aux deux témoins, avec le code 1 et « invalid signature » : une clé publique jetable, et une copie dont le port du registre est changé (1 ligne pour `prefetch-gomod`, 2 pour `publier-fermeture`).

Les fichiers :
- [`tache/prefetch-gomod.v3.signee.yaml`](tache/prefetch-gomod.v3.signee.yaml), sha256 `a90febef…` ;
- [`tache/publier-fermeture.v2.signee.yaml`](tache/publier-fermeture.v2.signee.yaml), sha256 `e3e6e070…`.

**Constat.** Les deux tâches du remplaçant sont signées par la clé que la `VerificationPolicy` de `builds` exige. Ce sont les textes joués par les deux pods d'essai, à l'octet près pour les scripts placés, sous les images et la ConfigMap de ces pods. Leurs bundles, calculés dans un Zot qui redonne les trois digests de la liste en service, auraient les digests `cdcd0efb` et `da8ba68a`.

Faisable n'est pas adopté. Rien ne tourne : aucune TaskRun, aucun bundle dans le vrai Zot, et ni la liste revue ni la porte ne connaissent ces versions. La promesse de la forme A, « Chains signe le SBOM avec la fermeture », reste à mesurer.

**Réserves.**
- **`tkn task verify` est expérimental.** `tkn` l'annonce lui-même à chaque appel (signature-verif-1). La vérification par Tekton dans le cluster, à la résolution du bundle, n'est pas exercée ; elle le sera au premier PipelineRun.
- **Les digests de bundle sont ceux d'un Zot jetable.** Les trois témoins justifient la méthode, mais la poussée dans le vrai Zot reste à mesurer. Ce sera la prédiction de ce lot.
- **La signature ne se retire pas.** Si un défaut apparaissait plus tard, il faudrait une nouvelle signature, et celle-ci resterait valide pour Tekton.

**Écrit** : les deux versions et trois journaux (passage, relevé d'après, vérification), sur cette branche, sans rien pousser. Rien dans Zot ni dans le cluster.

**Suite, sans décision ni ordre fixé.** Chaque étape demande son accord :
- **les deux bundles dans le vrai Zot**, compte `poc-ecriture`, sous un tag neuf (jamais `f2` ni `s4b`). C'est une écriture définitive, et la prédiction porte sur `cdcd0efb` et `da8ba68a` ;
- **la pipeline `prefetch-sample-app`**, rendue avec ces deux références, signée, puis son bundle. Il faut d'abord choisir le dépôt de la fermeture, `builds/fermetures/sample-app` ou `essai` ;
- **un PipelineRun d'essai.** C'est la première mesure de la forme A avec Chains, et la vérification par Tekton dans le cluster ;
- **la liste revue**, dans la branche principale, avec la porte (07d). Sa place dans cet ordre est à choisir : les briques la mettent avant la pipeline. `prefetch.sh` s'arrête si le digest d'une tâche n'est pas listé, et la M1b ne signe ses pipelines qu'une fois les deux tâches listées ;
- **le nettoyage du PVC.** La ConfigMap `fermer-49f060449a` doit rester, puisque la tâche signée la monte ;
- le constat sur `zot-fermetures`, et les fichiers du service qui écartent `bom.json`.

**Erratum (22:35:07).** Après une relecture du conseiller. Les verdicts SG1 à SG12 ne changent pas :
- **Vérification indépendante.** signature-verif-1 lisait le code de `head` et non celui de `tkn`, et ne citait que l'avertissement « experimental ». Elle ne pouvait donc pas échouer. [signature-verif-2](resultats/signature-verif-2.log) prend le code de `tkn` lui-même et ajoute deux témoins qui échouent, pour chaque fichier. Le paragraphe ci-dessus cite désormais celle-ci.
- **SG12.** L'absence du dossier de travail et l'état du dépôt n'avaient été lus qu'au terminal. Ils sont maintenant journalisés dans [signature-apres-1](resultats/signature-apres-1.log).
- **07d.** La relecture de 22:29:24 était une commande hors journal. Ce sont les relevés 2 et 3 qui sont cités.
- **En-têtes des gabarits.** `tache/fermer-gomod.yaml` et `tache/publier-fermeture.yaml` disaient « jamais appliqué », et « ni signée » pour la variante. Ils disent maintenant ce qui a été joué et signé. Les commentaires n'entrent pas dans le rendu : [signature-repetition-3](resultats/signature-repetition-3.log) (22:34:16) retrouve les rendus `ffb97770…` et `ebe75319…` et les deux empreintes hors signature, avec 46 cas et 0 écart.
- **Suite.** L'ordre écrit n'est pas un plan ; la place de la liste revue est un choix du propriétaire, comme le dépôt de la fermeture.

## Bundles des deux tâches dans le vrai Zot : relevé, répétition et prédictions avant passage (22:56:43)

**Ce qui serait écrit.** Deux manifestes dans le vrai Zot, par le compte `poc-ecriture`, au tag neuf `sans-hermeto` :
- `tekton/tasks/prefetch-gomod:sans-hermeto`, bundle de [`tache/prefetch-gomod.v3.signee.yaml`](tache/prefetch-gomod.v3.signee.yaml) (sha256 `a90febef…`), digest prévu `sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550` ;
- `tekton/tasks/publier-fermeture:sans-hermeto`, bundle de [`tache/publier-fermeture.v2.signee.yaml`](tache/publier-fermeture.v2.signee.yaml) (sha256 `e3e6e070…`), digest prévu `sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e`.

Rien n'est signé et aucune clé de signature n'est lue. Ni la liste revue, ni la pipeline, ni le cluster ne sont touchés. Les tags `f2` et `s4b` restent sur leurs digests.

**C'est définitif.** `stockage/zot.json` n'accorde `delete` à personne. La rétention de `**` garde les manifestes, même sans tag (`deleteUntagged` à `false`). Le compte `poc-ecriture` a `update` sur `**` : il pourrait déplacer un tag, mais le script ne le fait jamais ([bundles-lecteurs-tags-1](resultats/bundles-lecteurs-tags-1.log)).

**Ce que cela ouvre.** Une fois poussées, les deux tâches se résolvent par digest depuis `tekton/tasks`, dans le motif de la `VerificationPolicy` `taches-plateforme`, et leur signature est celle que cette politique exige. `tekton-references` admet tout bundle de `tekton/tasks` épinglé par digest. D'après le relevé de la signature, rien de déployé ne lie une tâche à `taches.yml`. Entre ces bundles et une exécution, il ne reste que la création d'un run dans `builds`.

**Ce qui change**, commité avec cette section, sans rien dans Zot ni dans le cluster : [`bundles.sh`](bundles.sh), neuf, frère de `signature.sh` (non touché) et de `bricks/05-rpm-mock/m5b-republier.sh`, le précédent de la republication de bundles signés. Il a trois étapes :
- **`releve`**, en lecture seule. Il ne fait que `test -s` sur le mot de passe de `poc-ecriture`.
- **`repetition`.** Le relevé utile, puis un Zot jetable (`127.0.0.1:5077`, compat `docker2s2`). Aucune écriture dans le vrai Zot, mot de passe non lu.
- **`pousser`**, sur accord (`ACCORD`, recopié au journal). Il rejoue d'abord la répétition entière dans le même passage, et ne touche au vrai Zot que si elle tient.
  - **Juste avant chaque poussée**, en lecture anonyme : les tags en service sont inchangés, et le tag et le digest prévus sont absents.
  - **Après chaque poussée**, le digest relu doit égaler le prévu, sinon le script s'arrête sans pousser le suivant. Celui qui est poussé reste.
  - **Après les deux**, il relit les couches, la liste revue déployée, les PipelineRuns et l'audit de Zot dans Loki.

  L'authentification est écrite sous le dossier de travail (0700, fichier 0600, forme d'`auth_zot` de `commun.sh` l. 49 à 53). Elle est retirée après les poussées, et le dossier est effacé à la sortie, même en échec.

  `pousser` impose l'environnement de M5b : `TZ=Europe/Paris` et `SOURCE_DATE_EPOCH` absente, contrôlées comme des cas (`tkn` 0.46.2 écrit l'époque 0 en heure locale, et le digest en dépend). `signature.sh` ne fixait pas le fuseau : `cdcd0efb` et `da8ba68a` y tenaient parce que le poste est à l'heure de Paris.

**Ce qu'est une couche de bundle.** Mesuré au Zot jetable par une sonde ([bundles-sonde-couche-1](resultats/bundles-sonde-couche-1.log)), puis par les répétitions : une couche, un fichier nommé comme la tâche. C'est une resérialisation JSON du fichier signé. Les octets diffèrent, mais l'objet chargé est égal, signature comprise. La date de création est `1970-01-01T01:00:00+01:00`.

**Relevé** (22:52:29 à 22:52:32 UTC, [bundles-releve-2](resultats/bundles-releve-2.log), 28 cas, 0 écart). Il est égal au relevé 1 (22:51:43) sur Zot. Le relevé 1 n'excluait pas les journaux du `git grep`, et ne détaillait pas l'audit.
- **Environnement.** Décalage `+01:00`, `SOURCE_DATE_EPOCH` absente, `tkn` 0.46.2, `crane` 0.20.6.
- **Fichiers.** Les deux versions ont les sha256 attendus et une ligne de signature. Elles sont acceptées par `taches.pub` (`9e118e03…`) et refusées par une clé jetable.
- **Références du contenu signé dans Zot.** `outils-prefetch@68e0ae70` et `outils-horodatage@c7bebae2` sont présentes. `fermer-49f060449a` est immuable et égale au rendu.
- **Zot.**
  - Les tags en service sont ceux du relevé de la signature : `prefetch-gomod` `f2` `5e7e5662` et `s4b` `170bef53`, `publier-fermeture` `f2` `7fa92ad3`, pipeline `f2` `17aff581`.
  - Le tag `sans-hermeto` et les deux digests prévus sont absents.
- **Liste revue.** Le `taches.yml` déployé a l'empreinte `95a9f5fa…`. Les deux digests prévus n'y sont pas, ni dans les `taches.yml` des deux branches.
- **Poste et stockage.**
  - Le mot de passe de `poc-ecriture` est présent (droits 600, non lu).
  - Le port 5077 est libre.
  - Il reste 11 621 744 640 octets libres sur `/` de `sc-stockage` ; le seuil de la poussée est 1 Gio.
- **Autres sessions.**
  - Les seuls PipelineRuns depuis 20:00 UTC sont les quatre `s6-07d-*`, et aucun TaskRun n'est en cours.
  - L'audit de Zot dans Loki compte 21 écritures sous `/v2/tekton/` depuis 20:00, toutes de `poc-ecriture` et toutes de la 07d. Ses trois PUT de manifeste portent le tag `07d` (201), entre 21:07:42 et 21:20:36 : `pipelines/prefetch-deb-sample-app`, `tasks/construire-deb` et `pipelines/sample-app-deb`. Aucune n'est dans nos deux dépôts. Ce chemin de lecture sera celui d'après la poussée.
- **Lecteurs des tags de Zot** ([bundles-lecteurs-tags-1](resultats/bundles-lecteurs-tags-1.log)). Seize fichiers lisent `tags/list` ou `_catalog`, mais aucune de ces lignes ne nomme `tekton/`. Huit scripts de brique citent à la fois `tekton/` et une lecture de tags ; ce sont des scripts de mesure, non relus un par un. L'exportateur des KPI ne lit que `builds/sample-app`, `-deb` et `-rpm` ([pod-kpi-lecture-1](resultats/pod-kpi-lecture-1.log)).

**Répétition** (22:53:44 à 22:53:48 UTC, [bundles-repetition-4](resultats/bundles-repetition-4.log)) : 48 cas, 0 écart.
- **Relecture dans le vrai Zot**, éprouvée en lecture anonyme sur le bundle en service `prefetch-gomod@5e7e5662`. Une couche, objet égal à la v1 versionnée et différent de la v3 (témoin), accepté par `taches.pub`, refusé par la clé jetable.
- **Zot jetable.**
  - Les trois témoins redonnent `5e7e5662`, `170bef53` et `7fa92ad3`.
  - Au tag `sans-hermeto`, `cdcd0efb…` et `da8ba68a…`, égaux aux prévus. Les couches relues sont égales aux fichiers versionnés, différentes des v1, acceptées par `taches.pub` et refusées par la clé jetable.
  - Témoin du fuseau : sous `TZ=UTC`, la v3 donne `73559430…`, un autre digest.
  - Refus rejoués : un tag déjà sur le prévu est refusé, sans poussée. Un tag occupé par un autre digest est refusé aussi, et ce tag ne bouge pas. Avec un digest prévu altéré d'un caractère, la poussée s'arrête sur l'écart.
  - Le Zot jetable est arrêté à la fin.
- **Répétitions 1 à 3** (22:52:46 à 22:53:26) : 42, 26 et 43 cas, sans écart. La 2 s'est arrêtée sur une erreur du script : une espace perdue entre deux arguments, « $3 unbound variable », code 1. La 1 précède l'attente de l'arrêt du Zot jetable et la correction d'un libellé. La 3 précède la relecture dans le vrai Zot.

Le passage ajoute, à la suite de ces 48 cas : 2 poussées, 4 tags en service relus, 2 × 6 contrôles de la poussée (tag relu, puis les cinq de la couche) et la liste revue, soit 19 cas.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **BP1** Gardes passées : accord recopié, mot de passe présent. Décalage `+01:00`, `SOURCE_DATE_EPOCH` absente, `tkn` 0.46.2 | en-tête, entrée | haute |
| **BP2** La répétition entière tourne dans le même passage, avant toute écriture dans le vrai Zot : 48 cas, 0 écart, comme bundles-repetition-4 | « avant le vrai Zot » | haute |
| **BP3** Avant les poussées : plus de 1 Gio libre sur `sc-stockage`, `taches.yml` déployé `95a9f5fa…`. Les PipelineRuns depuis 20:00 et les TaskRuns en cours sont nommés dans la même lecture. Le relevé 2 montre les quatre `s6-07d-*` et aucun TaskRun ; un run de plus de la 07d ne changerait pas les poussées, qui visent d'autres dépôts | avant les poussées | haute |
| **BP4** Juste avant chaque poussée, tags en service inchangés et garde « libre » | poussées | haute |
| **BP5** `prefetch-gomod:sans-hermeto` → `sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550`, puis `publier-fermeture:sans-hermeto` → `sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e`. `tkn bundle push` rend 0 les deux fois | poussées | haute |
| **BP6** Après : `f2`, `s4b` et la pipeline `f2` sont inchangés. Les tags sont `f2 s4b sans-hermeto` pour `prefetch-gomod` et `f2 sans-hermeto` pour `publier-fermeture` | après | haute |
| **BP7** Couches relues dans le vrai Zot : une couche, un fichier nommé comme la tâche. L'objet est égal au fichier versionné et différent de la v1 (témoin), accepté par `taches.pub`, refusé par la clé jetable | après | haute |
| **BP8** `taches.yml` déployé inchangé (`95a9f5fa…`). Ce passage ne crée aucun PipelineRun ; ceux d'une autre session, s'il y en a, sont nommés | après | haute |
| **BP9** L'audit de Zot dans Loki montre les écritures du passage sous `/v2/tekton/tasks/`, du seul `poc-ecriture`. Deux sont des PUT de manifeste par le tag `sans-hermeto`, code 201, de la même forme que les trois de la 07d | après | moyenne : Alloy expédie en 60 s au plus, et le script attend autant |
| **BP10** Bilan : 67 cas, 0 écart, code de sortie 0. Le dossier de travail est effacé, authentification comprise. Le dépôt ne gagne que le journal du passage | bilan, `ls`, `git status` | haute |

**Réserves, écrites d'avance.**
- **L'authentification de `poc-ecriture` n'est exercée qu'au passage.** Elle n'est pas sondée avant. Un refus (401) n'écrit rien : la première poussée échoue, et le script s'arrête avant la seconde.
- **La vérification par Tekton dans le cluster n'est toujours pas exercée.** Une poussée ne la déclenche pas, et un dry-run serveur d'une TaskRun ne la déclencherait pas non plus. Elle le sera au premier run.
- **La configuration déployée de Zot n'est pas relue** (il faudrait `sudo`) ; c'est le `zot.json` du dépôt qui est cité.
- **La 07d travaille en parallèle**, et ses écritures de ce soir visent d'autres dépôts. Le passage la nomme dans la même lecture que ses gardes.

**Deux choix du propriétaire, posés avec l'accord.** Aucun ne change ce qui serait poussé :
- **Le dépôt de la fermeture d'essai** (pour la pipeline, plus tard). Dans la porte, la seule règle qui nomme le dépôt, `_prefetch` (l. 164), exige le préfixe `builds/fermetures/`, et les deux dépôts y répondent ([bundles-porte-fuseau-1](resultats/bundles-porte-fuseau-1.log), voir l'additif). Ce qui les distingue, d'après le relevé 2 :
  - **`builds/fermetures/sample-app`** contient la fermeture F2 en service (`74c265e7`, 1 `.sig` et 1 `.att`). Le code de la branche principale le lit toujours par digest : `bascule.sh` l. 47 (épinglé), `construction.sh` l. 216 (digest lu dans un fichier du poste), les tests de `porte_test.rego` l. 86 et 88. `prefetch.sh` l. 45 y écrit. `replay.sh` l. 57 le nomme comme fermeture de la plateforme du rejeu ; c'est cité, non relu. Aucun objet du cluster ne le cite.
  - **`builds/fermetures/essai`** sert aux essais du compte `poc-fermetures` (`prefetch.sh` l. 152 à 164). Il a un tag, `chains`, et le second pod y a déjà écrit `51a822e6`, non signé. Aucun objet du cluster ne le cite.
- **La place de la liste revue**, qui se modifie sur la branche principale, celle de la 07d. Pousser les bundles avant de les lister suit le précédent : `prefetch.sh` pousse le bundle, puis contrôle la liste (l. 244 à 246, `SIGNER=1` : « à ajouter … après revue, puis relancer sans SIGNER »). Reste à placer la liste avant ou après le PipelineRun d'essai.

**Additif avant l'accord (23:02:17).** Après une relecture du conseiller, avant toute question :
- **Porte** ([bundles-porte-fuseau-1](resultats/bundles-porte-fuseau-1.log), 23:01:06 UTC).
  - La seule règle qui nomme le dépôt de fermeture est `_prefetch`, l. 164 : `regex.match(^[^/]+/builds/fermetures/, f.depot)`. Les deux dépôts y répondent.
  - La même règle exige deux tâches et `count(tekton.untrusted_task_refs(taches, {})) == 0` (l. 169), qui n'est pas relu en détail.
  - `porte.rego` a le même contenu ici, sur la branche principale et dans la ConfigMap déployée (`f16c81ac`). Le `eecaf46c` du relevé de la signature est le commit, pas l'empreinte.
  - Cela remplace « la porte accepte les deux », qui ne reposait que sur une recherche au terminal.
- **Rejeu indépendant.** `replay.sh` l. 57, sur la branche principale, nomme `builds/fermetures/sample-app` comme fermeture de la plateforme (INVOCATION `c4242a11`, J7). C'est cité, non relu. La ligne manquait à la liste des lecteurs ; elle y est ajoutée.
- **Ordre de la liste revue : une phrase incomplète, la mienne.** Elle figure dans mon dernier message et dans la « Suite » de la signature : « `prefetch.sh` s'arrête si le digest d'une tâche n'est pas listé ». C'est vrai sans `SIGNER`. Avec `SIGNER=1`, `prefetch.sh` pousse le bundle de la tâche puis celui de la pipeline, et demande l'ajout à la liste après revue (l. 236 à 269). « Les briques la mettent avant la pipeline » ne tient donc que pour un passage sans `SIGNER`.
- **Fuseau du poste**, journalisé : sans `TZ`, l'époque 0 est à `+01:00`, et `/etc/localtime` mène à `Europe/Paris`.
- **`bundles.sh`** journalise la raison de chaque refus de `tkn`, comme l'additif de la signature, sans ajouter de cas. [bundles-repetition-5](resultats/bundles-repetition-5.log) (23:01:28 UTC) donne 48 cas, 0 écart, et cinq refus « invalid signature when validating ASN.1 encoded signature ». BP2 renvoie désormais à cette répétition, et le passage tournera sur ce script, commité avec l'additif.

## Bundles des deux tâches dans le vrai Zot : résultats (26/11/2026, 23:05 UTC)

**Réponses du propriétaire**, à une question qui nommait les deux digests complets, le tag, le compte, la permanence, ce que la poussée ouvre, et les deux points non exercés (l'authentification et la vérification par Tekton dans le cluster) :
- **Accord** : « J'autorise (Recommandé) ».
- **Dépôt de la fermeture d'essai** : `builds/fermetures/essai`. C'est consigné pour la pipeline à venir ; rien n'en est fait ici.
- **Place de la liste revue** : « que recommande l'advisor ? ». Il n'y a pas de décision ; la recommandation est donnée au propriétaire, hors de ce lot.

Le passage tourne sur le script de `0dbd2291`, de 23:05:26 à 23:05:35 UTC ([bundles-pousser-1](resultats/bundles-pousser-1.log)). Il est suivi de [bundles-apres-1](resultats/bundles-apres-1.log) (23:05:35). Verdicts rendus le 26/11 à 23:06:35 UTC.

| Prédiction | Verdict |
|---|---|
| **BP1** | **Tenue.** Accord recopié tel quel. Décalage `+01:00`, `SOURCE_DATE_EPOCH` absente, `tkn` 0.46.2 |
| **BP2** | **Tenue.** 48 cas, 0 écart avant toute écriture dans le vrai Zot. Le Zot jetable redonne `cdcd0efb…` et `da8ba68a…`, et les refus rejoués tiennent |
| **BP3** | **Tenue.** 11 617 660 928 octets libres sur `sc-stockage`, `taches.yml` déployé `95a9f5fa…`. La même lecture nomme les quatre `s6-07d-*`, et aucun TaskRun en cours |
| **BP4** | **Tenue.** Juste avant chaque poussée, les tags en service sont inchangés, et la garde vaut « libre » |
| **BP5** | **Tenue.** `tkn bundle push` rend 0 les deux fois. `prefetch-gomod:sans-hermeto` → `sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550`, `publier-fermeture:sans-hermeto` → `sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e`, relus en lecture anonyme |
| **BP6** | **Tenue.** `f2` (`5e7e5662`), `s4b` (`170bef53`), `publier-fermeture:f2` (`7fa92ad3`) et la pipeline `f2` (`17aff581`) sont inchangés. Les tags sont `f2 s4b sans-hermeto` et `f2 sans-hermeto` |
| **BP7** | **Tenue.** Pour chacun : une couche, un fichier nommé comme la tâche. L'objet est égal au fichier versionné et différent de la v1 (témoin). Il est accepté par `taches.pub` et refusé par la clé jetable (« invalid signature when validating ASN.1 encoded signature ») |
| **BP8** | **Tenue.** `taches.yml` déployé inchangé (`95a9f5fa…`). Aucun PipelineRun créé depuis 23:05:26 dans `builds`, aucun TaskRun en cours |
| **BP9** | **Tenue.** Loki montre 14 écritures, toutes de `poc-ecriture`, de 23:05:31 à 23:05:33. Pour chaque dépôt : deux POST, deux PATCH, deux PUT de blob (201), puis le PUT du manifeste par le tag `sans-hermeto` (201). L'expédition par Alloy a pris moins de 4 s après la dernière écriture |
| **BP10** | **Tenue.** 67 cas, 0 écart, code de sortie 0. Aucun dossier de travail de `bundles.sh` ne reste, et le port 5077 est libre. Le dépôt ne gagne que les journaux (bundles-apres-1) |

**En-têtes des gabarits.** `tache/fermer-gomod.yaml` et `tache/publier-fermeture.yaml` disaient « jamais poussé en bundle ». Ils nomment maintenant le bundle, son tag et son digest. Les commentaires n'entrent pas dans le rendu : [signature-repetition-4](resultats/signature-repetition-4.log) (23:06:02) retrouve les rendus `ffb97770…` et `ebe75319…` et les deux empreintes hors signature, avec 46 cas et 0 écart.

**Constat.** Les deux tâches du remplaçant sont dans le vrai Zot, sous `tekton/tasks`, signées par la clé des tâches, aux digests prédits par le Zot jetable. Elles peuvent être citées par digest, dans le motif de la `VerificationPolicy` de `builds` ; aucun résolveur ne les a encore tirées (voir l'erratum). Les versions en service et leurs tags n'ont pas bougé.

Faisable n'est pas adopté. Rien ne tourne : aucune pipeline ne cite ces digests, et ni la liste revue ni la porte ne les connaissent.

**Réserves.**
- **La vérification par Tekton dans le cluster n'est pas exercée.** Elle le sera au premier run.
- **C'est définitif.** Les deux manifestes et le nom de tag `sans-hermeto` restent dans Zot.
- **Entre ces bundles et une exécution**, il ne reste que la création d'un run dans `builds`.

**Écrit** : deux manifestes dans Zot, puis, sur cette branche, les journaux, les deux en-têtes et ce README. Rien n'est poussé dans git. Rien dans le cluster ni dans la liste revue.

**Suite, sans décision ni ordre fixé.** Chaque étape demande son accord :
- **la pipeline**, rendue avec ces deux références et le dépôt `builds/fermetures/essai`, signée, puis son bundle ;
- **un PipelineRun d'essai.** C'est la première mesure de la forme A avec Chains, et de la vérification par Tekton dans le cluster ;
- **la liste revue**, dans la branche principale, dont la place est à décider ;
- **le nettoyage du PVC.** La ConfigMap `fermer-49f060449a` reste ;
- le constat sur `zot-fermetures`, et les fichiers du service qui écartent `bom.json`.

**Erratum (23:10:00).** Après une relecture du conseiller. Les verdicts BP1 à BP10 ne changent pas :
- **Ordre de la liste revue dans les briques** ([bundles-ordre-liste-1](resultats/bundles-ordre-liste-1.log), 23:09:37 UTC ; ces lignes n'avaient été lues qu'au terminal). La correction de l'additif était trop large : elle ne valait que pour `prefetch.sh`.
  - **M1b** (`m1b-signature.sh`). Avec `SIGNER=1`, les bundles des tâches sont poussés avant la liste (l. 105 à 111). Les pipelines ne sont signées qu'une fois les deux tâches listées (l. 113). `m1b-pipeline.sh` le contrôle encore avant de lancer (l. 151 à 165).
  - **03** (`prefetch.sh`). Avec `SIGNER=1`, la tâche et la pipeline sont poussées, puis le script demande l'ajout à la liste et un nouveau passage sans `SIGNER` (l. 247). Ce que l'étape `prefetch` (l. 288) a lancé entre les deux n'est pas relu.
  - **Dans les deux briques, la liste précède donc le run.** L'option « Après le PipelineRun » de la question disait « comme `prefetch.sh` avec `SIGNER=1` ». Ce précédent n'existe pas : `SIGNER=1` liste après les bundles, mais avant le run.
- **Recommandation du conseiller sur la place de la liste revue**, à la demande du propriétaire (« que recommande l'advisor ? »). C'est une recommandation, pas une décision : **après le PipelineRun d'essai**.
  - **Elle repose sur une contrainte mesurée, pas sur un précédent.** Rien de déployé ne lie une tâche à `taches.yml` (relevé de la signature). La liste ne change que ce que la porte en service acceptera ensuite : c'est l'acte d'adoption, pas une condition de la mesure.
  - **Lister d'abord**, ce serait modifier le fichier de la branche principale et redéployer la porte partagée avec la 07d, pour des tâches que Tekton n'a jamais vérifiées ni lancées. Et la fermeture d'essai va dans `essai`, un dépôt d'essai.
  - **Ce que cela coûte** : aucune brique ne lance avant de lister.
  - **Ce qui ferait basculer vers « avant »** : quelque chose en service qui juge un run de `builds` face à la liste et qui alerte, ou une fermeture d'essai destinée à nourrir une construction. Le premier point sera contrôlé dans le relevé du PipelineRun.
  - **Aucun refus de la porte n'est promis avant la liste.** `porte.rego` l. 169 (`untrusted_task_refs`) reste non relu. S'il consulte la liste, ce sera une prédiction du lot du PipelineRun.
- **« Se résolvent par digest »**, dans le constat et dans « Ce que cela ouvre » (prédictions), allait trop loin : aucun résolveur n'a tiré ces bundles. Les tâches peuvent être citées par digest et répondent au motif de la `VerificationPolicy`. Le constat est corrigé ; le texte des prédictions reste tel qu'il a été commité.

**Décision du propriétaire sur la place de la liste revue (consignée à 23:12:10 UTC)** : « Après le PipelineRun ». La question suivait la recommandation du conseiller et l'erratum ci-dessus, qui disait que les deux briques listent avant le run.
- **Ordre retenu.** Pipeline (dépôt `builds/fermetures/essai`), puis PipelineRun d'essai, puis ajout des deux digests à `taches.yml` sur la branche principale. Chaque étape garde son propre accord.
- **Contrôle reporté au relevé du PipelineRun.** Rien en service ne doit juger un run de `builds` face à la liste ni alerter dessus. S'il y a un tel lecteur, la question revient avant le run.
- **Rien n'est fait ici**, ni dans la liste, ni dans la porte, ni dans le cluster.

## Pipeline vers `builds/fermetures/essai` : relevé, répétition et prédictions avant la signature (08:34:33)

**Ce qui serait signé.** La pipeline `prefetch-sample-app`, rendue depuis le gabarit du service sans le toucher (`bricks/08-trust-plane/politique/taches/prefetch-sample-app.yaml`, `760d8b0a…`, le même sur les deux branches, dernier commit `4763cde1` du 03/11). Le rendu suit `prefetch.sh taches` (l. 264 et 265) avec trois valeurs :
- `@PREFETCH_TACHE@` : `tekton/tasks/prefetch-gomod@sha256:cdcd0efb…` ;
- `@PUBLIER_FERMETURE@` : `tekton/tasks/publier-fermeture@sha256:da8ba68a…` ;
- `@DEPOT_FERMETURE@` : `sc-stockage.poc.test:5000/builds/fermetures/essai` (choix du propriétaire).

Le rendu vaut `19b9f946…`. La clé est celle des tâches, lue par `tkn` et jamais affichée. La signée serait versionnée sous `tache/prefetch-sample-app.sans-hermeto.signee.yaml`. Le nom `prefetch-sample-app` reste celui de f2 : le tag `sans-hermeto` distinguera les deux bundles. `porte.rego` ne cite ni `pipelineRef` ni ce nom (grep) ; sa règle `_prefetch` (l. 160 à 177) lit les tâches de la provenance, pas la pipeline. La bibliothèque qu'elle appelle n'est pas relue sur ce point.

**Deux accords, comme pour les tâches.** Le bundle de la pipeline n'est pas dans ce lot. Son digest n'existe qu'une fois la vraie signature faite, car la signature ECDSA est aléatoire : les deux répétitions ont donné `37255799…` puis `4eade272…`. La garde de la poussée exige un digest prévu ; c'est celui que le passage de signature calculera dans son Zot jetable. La poussée demandera ensuite son propre accord, avec une nouvelle étape et sa répétition. Recommandation du conseiller, suivie ici.

**Ce qui n'est pas dans ce lot** : le vrai Zot (aucun bundle), le cluster (admission en `--dry-run=server` seulement), la liste revue (elle ne liste aucune pipeline, ni déployée ni sur les deux branches), le PipelineRun.

**Ce qui change**, commité avec cette section : [`pipeline.sh`](pipeline.sh), neuf, frère de `signature.sh` et de `bundles.sh`, qui ne sont pas touchés. Trois étapes :
- `releve`, en lecture seule ;
- `repetition`, avec deux clés jetables P-256 créées puis effacées ;
- `signer`, avec la clé des tâches et sur accord (`ACCORD`, recopié au journal). Le gabarit, le rendu et l'empreinte hors signature doivent égaler ceux épinglés par la répétition, et la version doit être absente avant.

**Relevé** (08:32:11 UTC, [pipeline-releve-1](resultats/pipeline-releve-1.log)) : 9 cas, 0 écart.
- **Zot.** `tekton/tasks/prefetch-gomod:sans-hermeto` est sur `cdcd0efb…` et `publier-fermeture:sans-hermeto` sur `da8ba68a…`. `tekton/pipelines/prefetch-sample-app` n'a que le tag `f2`, sur `17aff581…`. `sans-hermeto` y est absent.
- **Qui cite ce dépôt de pipeline.** Dans le code de la branche principale : `prefetch.sh` l. 268, qui pousse au tag `f2`, et l'en-tête du gabarit. Ici s'y ajoutent les lectures de `bundles.sh` et de `signature.sh`. Aucun TriggerTemplate, CronJob, ConfigMap, Pipeline ni Task du cluster ne le cite. Le TriggerTemplate `sample-app` tire `tekton/pipelines/sample-app@da76d95b…`, la construction, et non cette pipeline ([pipeline-sonde-1](resultats/pipeline-sonde-1.log), voir l'additif). `builds` n'a aucun objet Pipeline.
- **Vérification par Tekton.** `taches-plateforme` est en `enforce` et sa clé est `taches.pub` (`9e118e03…`). Son motif ancré couvre `sc-stockage.poc.test:5000/tekton/pipelines/prefetch-sample-app`. `trusted-resources-verification-no-match-policy` vaut `fail`. `tekton-references` exige pour un PipelineRun un bundle de `tekton/pipelines` épinglé par digest.
- **Liste revue.** La liste déployée est `95a9f5fa…`, inchangée depuis la poussée des tâches.
- **Dépôt de la fermeture.** `builds/fermetures/essai` porte le tag `chains`, déjà là avant le pod 2 (artefact de test de la 03, voir le second pod d'essai). Il porte aussi `51a822e6`, non signé. Les prédictions sur ce dépôt viendront avec le lot du PipelineRun.
- **Autres sessions.** Depuis 20:00 UTC le 26/11, il n'y a que les quatre PipelineRuns de la 07d (`s6-07d-*`, 21:08 à 21:32 UTC), et aucun TaskRun en cours. L'audit de Zot dans Loki compte 22 écritures depuis 23:06:00 UTC le 26/11, toutes par `poc-lien`, `poc-scan` et `poc-vulndb`, sur `builds/scan/sample-app-deb`, `signes/depot-apt`, `signes/sample-app-deb` et `vulndb/grype`. Aucune ne touche `tekton/`. Le chemin de lecture est vivant : 5 écritures dans la dernière heure.

**Répétition** en brouillon (08:32:12 UTC, [pipeline-repetition-1](resultats/pipeline-repetition-1.log)) : 51 cas, dont 4 écarts, exactement les quatre constantes encore vides. Elles ont été épinglées, puis la répétition a été rejouée ([pipeline-repetition-2](resultats/pipeline-repetition-2.log)) : 52 cas, 0 écart. Ce qu'elle établit, en plus des prédictions ci-dessous :
- **Le gabarit de la branche est celui que le service a signé.** Rendu aux valeurs de f2 et signé par une clé jetable, il égale, hors ligne de signature, le fichier signé le 23/11 par `prefetch.sh` (cache de la 03, `6295996d…`, lu seulement).
- **Ce que tkn ajoute.** La signée diffère du rendu par deux champs vides seulement, `description: ""` sur les deux résultats. La couche du bundle f2 égale le fichier signé : 0 écart, même signature.
- **Le digest de f2 est reproduit**, depuis le fichier en cache comme depuis l'objet extrait de la couche. Sous `TZ=UTC`, il diffère.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **PL1** Gardes passées, accord recopié. La clé publique de signature est `9e118e036265b4de` ; l'autre clé, celle des négatifs, est jetable. Fuseau `+01:00`, `SOURCE_DATE_EPOCH` absente, tkn 0.46.2 | en-tête du journal | haute |
| **PL2** Gabarit `760d8b0a2bda9faaa498e4ee39bf359e74c065215db2ec99fae8ca8dc8f1c8d3`, égal à celui de la branche principale. Rendu `19b9f946109b58438c9ab29f7a83def38c5d5b44f353805585b3f59aef6746ca`. Aucune variable restante. Références `cdcd0efb…` et `da8ba68a…`, dépôt `builds/fermetures/essai`, nom `prefetch-sample-app` | étape 1 | haute |
| **PL3** Le rendu et la signée sont admis en dry-run serveur (code 0). Le témoin au nom de tâche invalide est refusé par `validation.webhook.pipeline.tekton.dev` | étapes 2 et 4 | haute |
| **PL4** Témoins sur f2. Le fichier en cache vaut `6295996d…`, est accepté par `taches.pub` et refusé par une clé jetable. Le gabarit rendu aux valeurs f2 et signé l'égale hors signature. La couche du bundle f2 l'égale (0 écart, même signature) et est acceptée par `taches.pub` | étape 3 | haute |
| **PL5** `tkn pipeline sign` rend 0. La signée est acceptée par `taches.pub`, refusée par la clé jetable et n'a qu'une ligne de signature. Face au rendu : 0 écart hors champs vides, et 2 écarts stricts (`description: ""`) | étape 4 | haute |
| **PL6** **Empreinte hors ligne de signature** : `c87ecbd79a3bd2d54931b5e106da789c9acc8f6a1a57b596220b36c4eb019496`, la valeur de la répétition, égale sous les clés jetables a et b | étape 4 | haute |
| **PL7** Trois négatifs refusés pour signature invalide : référence de `prefetch-gomod` changée d'un chiffre, dépôt remis à `sample-app`, `runAfter` de `publier` retiré | étape 4 | haute |
| **PL8** Face à f2, exactement trois chemins diffèrent : les deux références de tâches et le dépôt (`.spec.tasks[0].taskRef.params[0].value`, `.spec.tasks[1].params[0].value`, `.spec.tasks[1].taskRef.params[0].value`) | étape 5 | haute |
| **PL9** Zot jetable. Les deux témoins redonnent `17aff581…`, et celui de `TZ=UTC` diffère. Deux poussées de la signée donnent le même digest, d'une seule couche nommée `prefetch-sample-app`, annotée `pipeline`. Cette couche égale la signée, avec la même signature, et `taches.pub` l'accepte. Ce digest, imprévisible avant, devient la prédiction de la poussée | étape 6 | haute (sauf le digest) |
| **PL10** Vrai Zot inchangé en lecture anonyme : `f2` sur `17aff581…`, `sans-hermeto` absent du dépôt de pipeline, tags `sans-hermeto` des tâches inchangés. Version écrite sous `tache/` et égale à la signée. Bilan : 50 cas, 0 écart, code de sortie 0 ; la répétition a deux cas de plus, ceux de la clé b | étapes 6 et 7 | haute |
| **PL11** Rien d'autre. Le dossier de travail est effacé, clés jetables comprises, et le port 5077 est libre. Le relevé d'après ne diffère de `pipeline-releve-1` que par les heures, la tête du dépôt, les lignes d'audit et la version devenue « PRÉSENTE », si aucune autre session n'écrit entre-temps. Le dépôt ne gagne que la version et les journaux | `pipeline.sh releve`, `git status` | haute |

**Réserves, écrites d'avance.**
- **Une signature ne se retire pas**, sauf en changeant la clé des tâches. Une fois poussée sous `tekton/pipelines/`, la signée sera acceptée par `taches-plateforme` sans limite de durée. La version, comme celles des tâches, ira dans ce dépôt public : une signature n'est pas un secret.
- **Les tâches citées ne sont pas dans la liste revue.** C'est la décision « Après le PipelineRun ». Ni l'admission ni Tekton ne lisent la liste (relevé de la signature).
- **La vérification par Tekton dans le cluster reste non exercée.** Elle le sera au PipelineRun d'essai.
- **Suite**, chacune sur son accord : le bundle de la pipeline (tag `sans-hermeto`, nouvelle étape et sa répétition), puis le PipelineRun d'essai, puis la liste revue sur la branche principale.

**Erratum d'une citation (même lecture).** Dans le relevé des bundles et dans l'erratum de 23:10:00, `porte.rego` l. 169 désigne `untrusted_task_refs`. Le fichier relu aujourd'hui donne `count(taches) == 2` à la l. 169 et `count(tekton.untrusted_task_refs(taches, {})) == 0` à la l. 170 ([pipeline-sonde-1](resultats/pipeline-sonde-1.log)). La règle elle-même reste non relue en détail. Rien d'autre ne change.

**Additif avant l'accord (08:38:42).** Après une relecture du conseiller, avant toute question :
- **`pipeline.sh` s'arrête avant toute signature** si une étape précédente a un écart (étapes 1 à 3). La clé ne signe ainsi qu'un objet tenu, en répétition comme au passage. Jusqu'ici, seule l'écriture de la version était retenue. Répétition 3 sur ce script ([pipeline-repetition-3](resultats/pipeline-repetition-3.log), 08:37:15 UTC) : 52 cas, 0 écart, mêmes empreintes, un troisième digest de bundle (`7bf003b7…`).
- **Garde journalisée** ([pipeline-garde-1](resultats/pipeline-garde-1.log), 08:37:14 UTC). Sans `ACCORD`, `signer` s'arrête avant de créer les clés jetables et de lire la clé des tâches. Code 1, aucun dossier de travail restant, version absente.
- **Faits lus jusqu'ici au terminal, journalisés** ([pipeline-sonde-1](resultats/pipeline-sonde-1.log), 08:37:14 UTC) :
  - les deux TriggerTemplates du cluster tirent `sample-app@da76d95b…` et `sample-app-deb@517161f1…`, aucun cette pipeline ;
  - `porte.rego` (`f16c81ac`) a 0 ligne citant `pipelineRef`, `pipeline_name` ou `prefetch-sample-app`, et ses l. 160 à 177 sont recopiées ;
  - aucun des sept scripts du banc (`tache.py`, `tache.sh`, `pod.sh`, `sbom.sh`, `signature.sh`, `bundles.sh`, `pipeline.sh`) ne parcourt `tache/` par motif ou par `find`. Tous nomment leurs fichiers un par un, si bien qu'une Pipeline posée dans `tache/` n'est lue par aucun d'eux.
- **Relevé 2 sur la tête commitée** ([pipeline-releve-2](resultats/pipeline-releve-2.log), 08:37:56 UTC, `ba6cd001`) : 9 cas, 0 écart. Il ne diffère du relevé 1 que par trois choses :
  - les heures et la tête du dépôt ;
  - les 4 lignes de `pipeline.sh`, désormais suivi par git, que trouve le `git grep` de cette branche ;
  - **une autre session** : un PipelineRun `sample-app-deb-6391fd437f26696847041be3226bbbf633f55a2f`, créé à 08:37:03 UTC (label `tekton.dev/pipeline=sample-app-deb`, en cours), et son TaskRun `…-construire`. Il ne cite ni cette pipeline ni les deux bundles, et la signature n'écrit rien dans le cluster.
- **PL11 recalée sur le relevé 2.** Le relevé d'après ne diffère de `pipeline-releve-2` que par :
  - les heures et la tête du dépôt ;
  - les lignes d'audit et des autres sessions ;
  - la version, devenue « PRÉSENTE ».

  Le reste de PL11 est inchangé.

## Pipeline vers `builds/fermetures/essai` : résultats de la signature (27/11/2026, 08:40 UTC)

Accord du propriétaire : « J'autorise (Recommandé) ». La question nommait :
- le rendu `19b9f946…` et l'empreinte hors signature `c87ecbd7…` ;
- les trois valeurs qui changent face à f2 ;
- le fichier écrit sous `tache/` ;
- l'absence d'écriture dans Zot et dans le cluster ;
- une signature qui ne se retire qu'en changeant de clé ;
- le bundle, renvoyé à l'accord suivant ;
- le PipelineRun `sample-app-deb` de l'autre session.

**Passage** (08:40:48 à 08:40:54 UTC, [pipeline-signer-1](resultats/pipeline-signer-1.log), tête `4fb7bb90`) : 50 cas, 0 écart, code de sortie 0.

| Prédiction | Verdict |
|---|---|
| **PL1** | **Tenue.** Accord recopié, clé publique `9e118e036265b4de`, autre clé jetable (`73f06ae9…`), `+01:00`, `SOURCE_DATE_EPOCH` absente, tkn 0.46.2 |
| **PL2** | **Tenue.** Gabarit `760d8b0a…`, égal à la branche principale ; rendu `19b9f946…` ; aucune variable restante ; références `cdcd0efb…` et `da8ba68a…`, dépôt `essai`, nom `prefetch-sample-app` |
| **PL3** | **Tenue.** Rendu et signée admis (code 0) ; témoin refusé par `validation.webhook.pipeline.tekton.dev` |
| **PL4** | **Tenue.** Cache f2 `6295996d…`, accepté par `taches.pub`, refusé par la clé jetable ; gabarit aux valeurs f2 égal hors signature ; couche f2 : 0 écart, même signature, acceptée |
| **PL5** | **Tenue.** `tkn pipeline sign` rend 0 ; signée acceptée par `taches.pub`, refusée par la clé jetable, une seule ligne de signature ; face au rendu, 0 écart hors champs vides et les 2 `description: ""` |
| **PL6** | **Tenue.** Empreinte hors signature `c87ecbd79a3bd2d54931b5e106da789c9acc8f6a1a57b596220b36c4eb019496` |
| **PL7** | **Tenue.** Trois négatifs refusés pour « invalid signature when validating ASN.1 encoded signature » |
| **PL8** | **Tenue.** Exactement les trois chemins prévus diffèrent de f2 |
| **PL9** | **Tenue.** Témoins `17aff581…` (cache et couche), `TZ=UTC` différent. Deux poussées donnent **`sha256:5820e5e7db551158a41b22cc39c32fd7924a9bdbe6724b5f0ef78aee621e4597`** : une couche `prefetch-sample-app` annotée `pipeline`, égale à la signée, même signature, acceptée par `taches.pub`. C'est la prédiction de la poussée |
| **PL10** | **Tenue.** Vrai Zot inchangé : `f2` sur `17aff581…`, `sans-hermeto` absent du dépôt de pipeline, tags `sans-hermeto` des tâches inchangés. Version écrite, égale à la signée : [`tache/prefetch-sample-app.sans-hermeto.signee.yaml`](tache/prefetch-sample-app.sans-hermeto.signee.yaml), `983f20801b81e7113294a58cfba856e65b7eacd87f0acc460cf3c62ca4417675`. 50 cas, 0 écart |
| **PL11** | **Tenue.** Dossier de travail effacé, port 5077 libre. Le relevé d'après ([pipeline-releve-3](resultats/pipeline-releve-3.log), 08:40:54 UTC, 9 cas, 0 écart) ne diffère du relevé 2 que par les heures, la tête du dépôt et la version « PRÉSENTE ». Les lignes d'audit et des autres sessions sont restées identiques : le PipelineRun `sample-app-deb-6391fd43…` et son TaskRun `…-construire` étaient encore en cours. Le dépôt ne gagne que la version et les journaux |

**Constat.** La pipeline qui tire les deux tâches sans Hermeto et publie dans `builds/fermetures/essai` est signée par la clé des tâches et versionnée. Elle ne diffère de f2 que par ses trois valeurs. Rien d'autre n'est écrit : ni Zot, ni le cluster, ni la liste revue.

**Réserves.**
- **La signature est définitive.** Elle ne se retire qu'en changeant la clé des tâches.
- **La vérification par Tekton dans le cluster n'est toujours pas exercée.** `tkn pipeline verify` est une commande expérimentale. La première mesure en cluster sera le PipelineRun d'essai.
- **Le digest prévu de la poussée (`5820e5e7…`) vient du Zot jetable**, avec le même tkn et le même fuseau. La méthode est éprouvée sur f2 : deux témoins redonnent `17aff581…`.

**Écrit** : la version signée, les journaux et ce README, sur cette branche. Rien n'est poussé dans git.

**Suite**, chacune sur son accord :
- **le bundle de la pipeline**, au tag `sans-hermeto`, avec le digest prévu `5820e5e7…`. Il demande une nouvelle étape, poussée et garde comme `bundles.sh`, et sa répétition ;
- **le PipelineRun d'essai**, avec son relevé : un lecteur en service qui juge les runs de `builds` face à la liste, les prédictions sur `essai` (`51a822e6`, `.sig` et `.att` de Chains), et l'activité des autres sessions ;
- **la liste revue**, sur la branche principale ;
- **le nettoyage du PVC.** La ConfigMap `fermer-49f060449a` reste.

**Erratum (08:44:51).** Après une relecture du conseiller. Les verdicts PL1 à PL11 ne changent pas.
- **Le PipelineRun `sample-app-deb-6391fd43…` ne vient pas d'une autre session.** Je l'avais attribué ainsi dans l'additif, la question d'accord, ces résultats et deux messages de commit. Ce n'était pas vérifié. Il vient d'un **rattrapage du service** ([pipeline-lanceur-1](resultats/pipeline-lanceur-1.log), 08:44:17 UTC) :
  - il porte le label `poc.test/declencheur=rattrapage` ;
  - il a été créé à 08:37:03 UTC par le gestionnaire `Go-http-client`, sans `ownerReferences`, avec le compte `build` ;
  - il tire `tekton/pipelines/sample-app-deb@517161f1…`, sur le commit `6391fd43…`.

  Les CronJobs `declencheurs/rattrapage` et `declencheurs/rattrapage-deb` tournent chaque minute. Leur Job de 08:37 n'est plus listé, et je n'ai pas lu lequel des deux pose ce label : l'attribution repose sur le label et le gestionnaire. Ce run ne touche toujours ni cette pipeline ni les bundles. **Pour le lot du PipelineRun d'essai**, ces deux CronJobs sont des lanceurs récurrents dans `builds`. Le relevé devra les nommer et lire ce qu'ils lancent.
- **Faits du verdict PL11 lus jusqu'ici au terminal, journalisés** ([pipeline-apres-1](resultats/pipeline-apres-1.log), 08:44:19 UTC) : 0 dossier de travail `pipeline-*`, 0 écoute sur 5077, et le contenu de `a7d6f077` (README, deux journaux, la version). La version du dépôt elle-même, et non plus seulement sa copie de travail, est acceptée par `taches.pub` (`tkn pipeline verify`, code 0). Une clé jetable la refuse (code 1, signature invalide).
- **L'en-tête de [pipeline-releve-3](resultats/pipeline-releve-3.log)** dit « relevé avant la signature de la pipeline ». Ce relevé est pourtant fait après, à 08:40:54 UTC : le texte de l'en-tête est fixe dans `pipeline.sh`. Le journal n'est pas retouché.

## Bundle de la pipeline dans le vrai Zot : relevé, répétition et prédictions avant passage (09:01:00)

**Ce qui serait écrit.** Un seul manifeste dans le vrai Zot, par le compte `poc-ecriture` : `tekton/pipelines/prefetch-sample-app:sans-hermeto`. C'est le bundle de la version signée [`tache/prefetch-sample-app.sans-hermeto.signee.yaml`](tache/prefetch-sample-app.sans-hermeto.signee.yaml) (sha256 `983f2080…`, `a7d6f077`), et son digest prévu est `sha256:5820e5e7db551158a41b22cc39c32fd7924a9bdbe6724b5f0ef78aee621e4597`.
- Rien n'est signé, et aucune clé de signature n'est lue.
- Le tag `f2` de la pipeline reste sur `17aff581…`, et les tags des deux tâches ne bougent pas.
- Ni la liste revue ni le cluster ne sont touchés.

**C'est définitif.** `stockage/zot.json` n'accorde `delete` à personne. Pour `**`, la rétention garde les manifestes sans tag (`deleteUntagged` à `false`). Le manifeste reste donc, d'après le `zot.json` du dépôt ; la configuration déployée n'est pas relue, il faudrait `sudo`.

Que le tag reste n'est pas mesuré. La politique de `**` n'a pas de `keepTags`. Il faudrait un tag de `tekton/` plus vieux que le délai de 336 h, et sa date n'est pas lisible : `/var/lib/zot` est fermé au compte `poc` ([bundle-pipeline-sonde-1](resultats/bundle-pipeline-sonde-1.log)).

**Ce que cela ouvre.** Un PipelineRun de `builds` qui citerait `tekton/pipelines/prefetch-sample-app@sha256:5820e5e7…` répondrait au motif de `tekton-references` (bundle de `tekton/pipelines` épinglé par digest). Il répondrait aussi au motif de `taches-plateforme`, avec une signature de `taches.pub`. Rien de cela n'est exercé : ce le sera au PipelineRun d'essai. Les deux tâches tirées ne sont pas dans la liste revue (décision « Après le PipelineRun »).

Rien en service ne cite ce digest :
- aucun objet du cluster ne cite le dépôt de la pipeline ;
- les seuls PipelineRuns qui le citent sont `f2-prefetch-1` et `-2`, de la brique 03 (23/11, terminés), sur `17aff581…` par digest ;
- le run de rattrapage relevé tire `sample-app-deb@517161f1…`.

**Ce qui change**, commité avant le relevé (`09b2773e`, puis `ab44ae6a`) : [`bundle-pipeline.sh`](bundle-pipeline.sh), neuf. C'est un frère de `bundles.sh` et de `pipeline.sh`, qui ne sont pas touchés. Il a les trois étapes de `bundles.sh` : `releve`, `repetition`, et `pousser` sur accord (`ACCORD`, recopié au journal), qui rejoue la répétition entière avant le vrai Zot. Il s'en distingue par ce qui suit :
- un seul bundle, et `tkn pipeline verify` au lieu de `tkn task verify` ;
- la version contrôlée dans la copie de travail **et** dans la tête du dépôt, avec son empreinte hors signature (`c87ecbd7…`) ;
- les annotations de la couche contrôlées ;
- le relevé de qui cite le dépôt (code, objets, PipelineRuns) et des lecteurs de tags ;
- l'activité du cluster lue avec le label de déclencheur et les gestionnaires, et les deux CronJobs de rattrapage nommés ;
- l'audit de Zot lu sous `/v2/tekton/pipelines/`, avec une attente jusqu'à un PUT de manifeste.

**Garde** ([bundle-pipeline-garde-1](resultats/bundle-pipeline-garde-1.log), 08:56:51 UTC) : `pousser` sans `ACCORD` rend le code 1. Il ne reste aucun dossier de travail, et le port 5077 est libre.

**Relevé 1** (08:56:51 UTC, [bundle-pipeline-releve-1](resultats/bundle-pipeline-releve-1.log), `09b2773e`) : 34 cas, 1 écart, venu de mon contrôle.
- Le cas comptait les PipelineRuns parmi les objets qui ne doivent pas citer le dépôt. Or `f2-prefetch-1` et `-2` le citent, par le digest `f2`.
- Le cas est maintenant séparé en deux : les objets (aucun) et les PipelineRuns (digests cités, tag et digest prévus absents).
- Le « premier gestionnaire » lisait `managedFields[0]`, qui n'est pas le créateur : pour le run de rattrapage, c'est `tekton-chains-controller/finalizers` ([bundle-pipeline-sonde-1](resultats/bundle-pipeline-sonde-1.log)). Tous les gestionnaires sont désormais listés, sans désigner de créateur.

**Relevé 2** (08:57:57 UTC, [bundle-pipeline-releve-2](resultats/bundle-pipeline-releve-2.log), `ab44ae6a`) : 36 cas, 0 écart.
- **Environnement.** Décalage `+01:00`, `SOURCE_DATE_EPOCH` absente, `tkn` 0.46.2, `crane` 0.20.6.
- **Version.** Elle a le sha256 `983f2080…` dans la copie de travail comme dans la tête, une ligne de signature, `Pipeline prefetch-sample-app`, et l'empreinte hors signature `c87ecbd7…`. Elle est acceptée par `taches.pub` (`9e118e03…`) et refusée par une clé jetable. Ses deux références de tâches, `cdcd0efb…` et `da8ba68a…`, sont présentes dans Zot.
- **Zot.**
  - Les six tags en service sont à leur place : `prefetch-gomod` `f2`, `s4b` et `sans-hermeto` ; `publier-fermeture` `f2` et `sans-hermeto` ; pipeline `f2` `17aff581`.
  - La garde vaut « libre », et le dépôt de la pipeline n'a que le tag `f2`.
  - La relecture dans le vrai Zot est éprouvée sur `f2` : une couche, un fichier `prefetch-sample-app`, des annotations `v1beta1` / `pipeline` / `prefetch-sample-app`. L'objet égale le fichier `f2` en cache et diffère de la version. Il est accepté par `taches.pub` et refusé par la clé jetable.
- **Liste revue.** Le `taches.yml` déployé vaut `95a9f5fa…`. `5820e5e7` n'y est pas, ni dans les deux branches.
- **Droits de Zot.** Aucune règle n'est propre à `tekton/`. Sur `**`, la lecture est anonyme, et `poc-ecriture` a `read`, `create` et `update`.
- **Poste.** Le mot de passe est présent (600, non lu), le port 5077 est libre, et il reste 11 335 835 648 octets libres sur `sc-stockage`.
- **Qui cite le dépôt.**
  - Sur la branche principale : `prefetch.sh` l. 268, qui pousse au tag `f2`, et l'en-tête du gabarit. Ici s'ajoutent les scripts du banc.
  - Aucun objet du cluster ne le cite. Les PipelineRuns `f2-prefetch-1` et `-2` citent `17aff581…`. Aucun ne cite le tag `sans-hermeto` ni le digest prévu.
- **Lecteurs de tags.** Sur la branche principale, 31 lignes de 18 fichiers lisent `tags/list` ou `_catalog`, et aucune ne nomme `tekton/`.
  - Les lignes `tekton/pipelines` des huit scripts « non relus un par un » nomment d'autres dépôts ou des variables. `m1b-pipeline.sh` lit le tag `m1b` de ses pipelines (`$nom`, l. 154 à 160). `preuves.sh` vise `preuve-enveloppes` et `preuve-decision3` (l. 1555 et 1939).
  - Aucune ne nomme `prefetch-sample-app`.
- **Activité.**
  - `rattrapage` et `rattrapage-deb` tournent chaque minute, sans suspension ; leur dernier lancement est à 08:58:00 UTC.
  - Depuis 08:00 UTC, un seul PipelineRun : `sample-app-deb-6391fd43…` (08:37:03, terminé `Succeeded`, déclencheur `rattrapage`).
  - Aucun TaskRun n'est en cours.
- **Audit de Zot dans Loki.**
  - Depuis le 26/11 à 20:00 UTC, 14 écritures sous `/v2/tekton/pipelines/`, toutes de `poc-ecriture`. Les deux PUT de manifeste sont ceux de la 07d (21:07:42 et 21:20:36, tag `07d`).
  - Le chemin est vivant : 20 écritures sur `/v2/` dans la dernière heure, par `poc-build`, `poc-images` et `poc-vulndb`.

**Répétition** (08:58:04 UTC, [bundle-pipeline-repetition-2](resultats/bundle-pipeline-repetition-2.log), `ab44ae6a`) : 41 cas, 0 écart. [bundle-pipeline-repetition-1](resultats/bundle-pipeline-repetition-1.log) (08:56:58, `09b2773e`) donne de même 41 cas sans écart.
- **Relecture dans le vrai Zot**, éprouvée sur `f2` (voir le relevé).
- **Zot jetable.**
  - Le fichier `f2` en cache redonne `17aff581…`.
  - La version **versionnée**, poussée au tag `sans-hermeto`, donne `5820e5e7…`, le digest prévu. La prédiction calculée à la signature depuis la copie de travail se retrouve donc depuis le fichier du dépôt.
  - Couche relue : une couche, un fichier `prefetch-sample-app`, les annotations attendues. L'objet égale la version et diffère de `f2`, il est accepté par `taches.pub` et refusé par la clé jetable.
  - Témoin du fuseau : sous `TZ=UTC`, la version donne `ab054088…`.
  - Refus rejoués : un tag déjà sur le prévu est refusé. Un tag occupé est refusé, et il ne bouge pas. Avec un digest prévu altéré, la poussée s'arrête sur l'écart.
  - Le Zot jetable est arrêté à la fin.

Le passage ajoute, après ces 41 cas, 15 cas, soit 56 au total :
- la poussée ;
- les six tags en service ;
- le tag poussé, relu ;
- les six contrôles de la couche ;
- la liste revue.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **BU1** Gardes passées : accord recopié, mot de passe présent. Décalage `+01:00`, `SOURCE_DATE_EPOCH` absente, `tkn` 0.46.2 | en-tête, entrée | haute |
| **BU2** La répétition entière tourne dans le même passage, avant toute écriture dans le vrai Zot : 41 cas, 0 écart, comme bundle-pipeline-repetition-2. La version versionnée redonne `5820e5e7…` au Zot jetable | « avant le vrai Zot » | haute |
| **BU3** Avant la poussée : plus de 1 Gio libre, `taches.yml` déployé `95a9f5fa…`. Les PipelineRuns créés depuis 08:00 UTC sont nommés avec leur déclencheur et leurs gestionnaires. Un run de rattrapage de plus est possible ; il tirerait une autre pipeline et ne change pas la poussée | avant la poussée | haute |
| **BU4** Juste avant la poussée, les six tags en service sont inchangés, et la garde vaut « libre » | poussée | haute |
| **BU5** `tekton/pipelines/prefetch-sample-app:sans-hermeto` → `sha256:5820e5e7db551158a41b22cc39c32fd7924a9bdbe6724b5f0ef78aee621e4597`, relu en lecture anonyme. `tkn bundle push` rend 0 | poussée | haute |
| **BU6** Après : les six tags en service sont inchangés, et le dépôt de la pipeline a les tags `f2 sans-hermeto` | après | haute |
| **BU7** Couche relue dans le vrai Zot : une couche, un fichier `prefetch-sample-app`, annotations `v1beta1` / `pipeline` / `prefetch-sample-app`. L'objet égale la version et diffère de `f2` (témoin). Il est accepté par `taches.pub` et refusé par la clé jetable | après | haute |
| **BU8** `taches.yml` déployé inchangé (`95a9f5fa…`). Le passage ne crée aucun PipelineRun ; ceux créés depuis son début, s'il y en a, sont nommés avec leur déclencheur | après | haute |
| **BU9** L'audit de Zot dans Loki montre les écritures du passage sous `/v2/tekton/pipelines/prefetch-sample-app/`, du seul `poc-ecriture`. Par analogie avec les tâches (7 écritures par dépôt) : deux POST, deux PATCH et deux PUT de blob, puis un PUT de manifeste par le tag `sans-hermeto`, en 201 | après | moyenne : nombre déduit par analogie ; Alloy expédie en 60 s au plus, et le script attend autant |
| **BU10** Bilan : 56 cas, 0 écart, code de sortie 0. Le dossier de travail est effacé, authentification comprise, et le port 5077 est libre. Le dépôt ne gagne que les journaux | bilan, `ls`, `git status` | haute |

**Réserves, écrites d'avance.**
- **L'authentification de `poc-ecriture` n'est exercée qu'au passage.** Un refus (401) n'écrit rien, et le script s'arrête.
- **Pas de reprise sans nouvel accord.** Un échec avant le manifeste n'écrit rien, mais un second passage demandera un nouvel accord. Un échec après l'écriture du manifeste, par exemple sur la relecture, laisse le tag ; la garde refusera alors toute nouvelle poussée.
- **La vérification par Tekton dans le cluster n'est pas exercée.** Elle le sera au PipelineRun d'essai.
- **La configuration déployée de Zot n'est pas relue**, et la permanence du tag n'est pas mesurée (voir « C'est définitif »).
- **Après la poussée, deux relevés auront un écart attendu**, puisque `sans-hermeto` sera présent : `pipeline.sh releve` (cas « absent ») et `bundle-pipeline.sh releve` (garde « tag sur »). L'état d'après est la section « après » du passage lui-même.
- **Les CronJobs de rattrapage lancent des runs dans `builds` chaque minute.** Le passage nomme ceux créés depuis son début. Ceux relevés tirent d'autres pipelines.

**Additif avant l'accord (09:05:09).** Après une relecture du conseiller, avant toute question :
- **Motif d'audit resserré.** `pousser` attendait un PUT de manifeste sous `/v2/tekton/pipelines/` : la poussée d'une autre pipeline, par exemple par la 07d, aurait terminé l'attente. Il attend désormais sous `/v2/tekton/pipelines/prefetch-sample-app/`, le dépôt que nomme BU9 (`c877c244`).
  - **Témoin dans Loki** ([bundle-pipeline-sonde-2](resultats/bundle-pipeline-sonde-2.log), 09:04:04 UTC). Depuis le 23/11 à 21:00 UTC, le motif resserré donne 7 écritures, dont un seul PUT de manifeste : `f2`, le 23/11 à 21:38:31 UTC, par `poc-ecriture`, en 201. Le motif large en donne 189, sur 19 dépôts.
  - **BU9 gagne un précédent direct.** La poussée de `f2` dans ce même dépôt a fait 7 écritures, comme chaque tâche. Le texte de BU9 ne change pas, et sa confiance reste moyenne, à cause du délai d'Alloy.
- **BU2 renvoie à la répétition 3** ([bundle-pipeline-repetition-3](resultats/bundle-pipeline-repetition-3.log), 09:04:19 UTC, `c877c244`) : 41 cas, 0 écart, `5820e5e7…` retrouvé depuis la version versionnée. Le passage tournera sur ce script, commité avec cet additif.
- **Lecteurs de tags : la limite de la mesure.** « Aucune ligne ne nomme `tekton/` » n'écarte pas un lecteur de `_catalog` qui parcourt tous les dépôts sans en nommer aucun. Rien ici ne dit donc qu'aucun lecteur ne verra ce tag. L'exposition n'est pas neuve : les deux tags `sans-hermeto` des tâches, poussés le 26/11, sont dans le même cas.

## Bundle de la pipeline dans le vrai Zot : résultats (27/11/2026, 09:11 UTC)

Accord du propriétaire : « J'autorise (Recommandé) ». La question nommait :
- l'objet : le digest complet, le dépôt et le tag, le compte `poc-ecriture`, le fichier `983f2080…` et la tête `51f71663` ;
- la permanence : le manifeste reste, la permanence du tag n'est pas mesurée, et le droit `update` n'est pas utilisé par le script ;
- ce que la poussée ouvre ;
- les deux points non exercés : l'authentification et la vérification par Tekton dans le cluster ;
- l'activité relevée à 08:57:57 UTC.

**Passage** (09:11:10 à 09:11:24 UTC, [bundle-pipeline-pousser-1](resultats/bundle-pipeline-pousser-1.log), tête `51f71663`) : 56 cas, 0 écart, code de sortie 0. Il est suivi de [bundle-pipeline-apres-1](resultats/bundle-pipeline-apres-1.log) (09:11:24 UTC). Verdicts rendus le 27/11 à 09:12:11 UTC.

| Prédiction | Verdict |
|---|---|
| **BU1** | **Tenue.** Accord recopié tel quel, mot de passe présent. Décalage `+01:00`, `SOURCE_DATE_EPOCH` absente, `tkn` 0.46.2 |
| **BU2** | **Tenue.** 41 cas, 0 écart avant toute écriture dans le vrai Zot. Le Zot jetable redonne `5820e5e7…` depuis la version versionnée, et les refus rejoués tiennent |
| **BU3** | **Tenue.** 11 326 545 920 octets libres sur `sc-stockage`, `taches.yml` déployé `95a9f5fa…`. La même lecture nomme le seul PipelineRun créé depuis 08:00 UTC, `sample-app-deb-6391fd43…` (`Succeeded`, déclencheur `rattrapage`), et aucun TaskRun en cours |
| **BU4** | **Tenue.** Juste avant la poussée, les six tags en service sont inchangés, et la garde vaut « libre » |
| **BU5** | **Tenue.** `tkn bundle push` rend 0. `tekton/pipelines/prefetch-sample-app:sans-hermeto` → `sha256:5820e5e7db551158a41b22cc39c32fd7924a9bdbe6724b5f0ef78aee621e4597`, relu en lecture anonyme |
| **BU6** | **Tenue.** Les six tags en service sont inchangés. Le dépôt de la pipeline a les tags `f2 sans-hermeto` |
| **BU7** | **Tenue.** Une couche, un fichier `prefetch-sample-app`, annotations `v1beta1` / `pipeline` / `prefetch-sample-app`. L'objet égale la version et diffère de `f2` (témoin). Il est accepté par `taches.pub` et refusé par la clé jetable (« invalid signature when validating ASN.1 encoded signature ») |
| **BU8** | **Tenue.** `taches.yml` déployé inchangé (`95a9f5fa…`). Aucun PipelineRun créé dans `builds` depuis 09:11:10, aucun TaskRun en cours |
| **BU9** | **Tenue.** 7 écritures, toutes de `poc-ecriture`, de 09:11:20.104 à 09:11:21.271 : deux POST (202), deux PATCH (202), deux PUT de blob (201 ; `841e2bea…` et `0f961778…`), puis le PUT du manifeste par le tag `sans-hermeto` (201). Lues à 09:11:24, moins de 3 s après la dernière écriture. C'est la même forme que la poussée de `f2` |
| **BU10** | **Tenue.** 56 cas, 0 écart, code de sortie 0. Il ne reste aucun dossier de travail, et le port 5077 est libre (bundle-pipeline-apres-1). Le dépôt ne gagne que les deux journaux |

**Constat.** Dans le vrai Zot, la pipeline sans Hermeto est sous `tekton/pipelines/prefetch-sample-app:sans-hermeto`, au digest prédit par le Zot jetable (`5820e5e7…`). Elle tire les deux tâches sans Hermeto, publie dans `builds/fermetures/essai` et est signée par la clé des tâches. Le tag `f2` et les tags des tâches n'ont pas bougé.

Faisable n'est pas adopté. Rien ne tourne : aucun PipelineRun ne cite ce digest, et ni la liste revue ni la porte ne connaissent les deux tâches.

**Réserves.**
- **C'est définitif.** Le manifeste et le nom de tag `sans-hermeto` restent dans Zot ; la permanence du tag n'est pas mesurée.
- **La vérification par Tekton dans le cluster n'est toujours pas exercée.** La première mesure sera le PipelineRun d'essai.
- **Entre ce bundle et une exécution**, il ne reste que la création d'un run dans `builds`.
- **Désormais, `pipeline.sh releve` et `bundle-pipeline.sh releve` ont un écart attendu**, puisque `sans-hermeto` est présent.

**Écrit** : un manifeste et ses deux blobs dans Zot, puis, sur cette branche, les journaux et ce README. Rien n'est poussé dans git. Rien dans le cluster ni dans la liste revue.

**Suite**, chacune sur son accord :
- **le PipelineRun d'essai.** Son relevé doit couvrir :
  - un éventuel lecteur en service qui jugerait les runs de `builds` face à la liste (s'il existe, la question de la liste revient avant le run) ;
  - les CronJobs de rattrapage : ce qu'ils lancent, et lequel pose le label ;
  - les prédictions sur `essai` (`51a822e6`, `.sig` et `.att` de Chains) ;
  - la vérification par `taches-plateforme` et l'admission par `tekton-references` ;
  - la règle `_prefetch` de la porte (l. 170, `untrusted_task_refs`, non relue en détail) ;
- **la liste revue**, sur la branche principale ;
- **le nettoyage du PVC.** La ConfigMap `fermer-49f060449a` reste ;
- le constat sur `zot-fermetures`, et les fichiers du service qui écartent `bom.json`.

**Erratum (09:13:54).** Après une relecture du conseiller. Les verdicts BU1 à BU10 ne changent pas ; le texte du verdict de BU9 et la dernière réserve sont corrigés ici :
- **« Moins de 3 s » n'est pas établi.** La dernière écriture est à 09:11:21.271, et la lecture est notée 09:11:24, à la seconde près. L'écart est donc compris entre 2,7 et 3,8 s : il faut lire « moins de 4 s ».
- **« La même forme que la poussée de `f2` » va trop loin.** [bundle-pipeline-sonde-2](resultats/bundle-pipeline-sonde-2.log) ne donne pour `f2` que le nombre d'écritures (7) et l'unique PUT de manifeste, sans le détail des POST, PATCH et PUT de blob. Il faut lire « le même nombre d'écritures, dont un PUT de manifeste ».
- **L'écart attendu touche plus que les relevés.** `zot_reel` tourne aussi dans les répétitions. `pipeline.sh repetition` et `bundle-pipeline.sh repetition` ont donc le même écart attendu que leurs relevés, et un nouveau `bundle-pipeline.sh pousser` s'arrêterait sur la garde (« tag sur »), avant le vrai Zot.

## PipelineRun d'essai : relevé, répétition et prédictions avant l'accord (09:45:00)

**Ce qui serait créé.** Un PipelineRun, `builds/sans-hermeto-prefetch-1`, rendu comme `pr_f2` de la brique 03 (`prefetch.sh` l. 271 à 279) depuis le gabarit `sample-app` en service :
- le bundle `tekton/pipelines/prefetch-sample-app@sha256:5820e5e7…` ;
- `commit=6391fd437f26696847041be3226bbbf633f55a2f` et `depot=https://sc-stockage.poc.test:3000/workspace/sample-app.git`, ceux du pod d'essai 1 ;
- le workspace `sortie` en volumeClaimTemplate de 1Gi, le compte `build`, le nœud `zone=build`, sans Kata (seule la tâche `construire` du gabarit en a) et sans label ajouté.

L'empreinte de l'objet rendu (`jq -S`) est `f45e5d8d73ea03df` : c'est l'objet de l'accord. Le nom est hors du motif des lanceurs (`<gabarit>-<commit>`), et le script ne purge jamais : il s'arrête si le nom existe.

**Trois écrivains définitifs dans Zot** (aucun `delete` dans `zot.json`) :
- **`publier-fermeture`** (`poc-fermetures`) republie `builds/fermetures/essai@sha256:51a822e6…`, déjà écrit par le pod d'essai 2. Le digest prévu est le même : un PUT de manifeste, rien de neuf.
- **Chains** (`poc-build`) écrit les tags `sha256-51a822e6….sig` (une couche) et `.att` (deux énoncés : le run et le TaskRun `-publier`). Une fermeture **signée par Chains**, construite par deux tâches absentes de la liste revue, existera donc sous `builds/fermetures/`.
- **Le CronJob `horodatage`** (`poc-horodatage`, chaque minute, `PREFIXES=builds`) horodate ces deux énoncés : deux bundles dans `horodatage/bundles`, qui en compte 102 aujourd'hui.

Dans le cluster, restent dans `builds` : le run, ses deux TaskRuns, deux pods terminés et un PVC `local-path` attaché au run (récupération `Delete`). Rien n'est nettoyé sans accord.

**La question de la liste ne revient pas.** La décision `17164cdf` la faisait revenir avant le run si un service jugeait les runs de `builds` face à la liste, ou si la fermeture d'essai nourrissait une construction. Ni l'un ni l'autre n'est vrai :
- **Mesuré par le contenu.** Les 23 digests de `taches.yml` ne sont cités que par la ConfigMap `porte/porte`, sur quinze sortes d'objets lus (ConfigMaps, politiques Kyverno et natives, gabarits, EventListener, CronJobs, Jobs, contrôleurs, Pipelines, Tasks, VerificationPolicies ; hors runs et pods).
- **La porte ne tourne que sur une image**, en Job dans l'espace `porte`. Aucun Job n'y est présent, seul `cluster-admin` peut en créer, et aucun CronJob ni aucune minuterie des trois VM ne la lance.
- **Les quinze sujets RBAC qui agissent sur les runs** sont Kyverno, les contrôleurs de Tekton et de Chains, `el-forgejo`, les deux rattrapages, le groupe `operateurs`, `system:masters` et des contrôleurs système. Aucun ne lit la liste.
- **Admission.** `tekton-references` (Deny) juge la forme de la référence. `taches-plateforme` vérifie la signature par `taches.pub` (même empreinte `9e118e03…`), pas la liste.
- **Aucune construction ne lit `essai`.** Les pipelines en service épinglent `builds/fermetures/sample-app@74c265e7`, `sample-app-deb@e47f8719` et `sample-app-sources@50dc73f7`.
- **L'exportateur des KPI déployé** (`fc0b8e0d`, `sc-stockage`, toutes les 15 min) ne lit que `builds/sample-app`, `-deb` et `-rpm` (`PRODUITS`) et leurs familles. Sa fonction `genre()` classe une dépendance « fermeture » sans la lire.
- **Route de la porte.** Les données déployées ont `trusted_tasks`, pas `trusted_task_rules` : `untrusted_task_refs` prend la route héritée (`trusted.rego` de conforma/policy, l. 107 à 112). La copie locale `36deb804` est identique dans quatre caches ([sonde 3](resultats/pipelinerun-essai-sonde-3.log)), mais elle n'est pas comparée à l'image en service. Si la porte jugeait un jour une image construite sur cette fermeture, la règle `_prefetch` (l. 170) la tiendrait pour non prouvée tant que `cdcd0efb` et `da8ba68a` ne sont pas listés. C'est une déduction de lecture, non exercée.

L'ordre décidé (« Après le PipelineRun ») tient donc.

**Ce qui est mesuré du service** ([sonde 1](resultats/pipelinerun-essai-sonde-1.log) à [sonde 7](resultats/pipelinerun-essai-sonde-7.log), en lecture seule) :
- **Rattrapage.** `rattrapage` et `rattrapage-deb` tournent chaque minute. Ils lisent la tête de main, créent `<gabarit>-<commit>` s'il manque (gabarits `sample-app` et `sample-app-deb`, seuls permis par leur Role) et posent seuls le label `poc.test/declencheur=rattrapage`. La tête de main est `6391fd43`, et son run existe.
- **Horodatage.** Dernier passage : 24 images, 104 enveloppes, 102 déjà horodatées, 2 refusées et 1 anomalie, toutes trois sur des dépôts d'essai de la 08.
- **Scan.** `scan-sample-app` a tourné à 09:30 UTC ; `scan-sample-app-deb` tournera à 11:15 UTC.
- **Chains.** Format `slsa/v2alpha4`, inspection profonde, signataire KMS. OpenBao est prêt, et le dernier run de `builds` est signé.
- **Barrières des pods.** La VAP `tekton-controleurs-builds` n'exige que l'espace `builds`. Parmi les politiques de pods, seules `pods-isolation` (`hostPath`) et `zone-build` (jeton projeté) citent des volumes. Aucune ne refuse un volume ConfigMap. C'est prédit par lecture : aucun pod créé par le contrôleur n'a encore monté cette ConfigMap (les pods d'essai étaient nus, et f2 portait l'ancienne tâche).

**Précédent f2** (23/11, même gabarit, même méthode, bundles `f2`) :
- `Succeeded=True` et `TrustedResourcesVerified=True` sur chaque run et sur ses deux TaskRuns ; pods étiquetés `prefetch-gomod` et `publier-fermeture` ; runs de 25 s et de 17 s.
- Sur la fermeture `74c265e7` : `.sig` à une couche, `.att` à quatre énoncés pour deux runs (le run et son TaskRun `-publier`, chaque fois), et quatre bundles d'horodatage, écrits 10 s à 70 s après chaque run.
- La provenance du run a six dépendances : deux images d'étapes, la source (`sha1`), la pipeline et deux `pipelineTask`.
- Audit : chaque run fait un PUT du manifeste de la fermeture par `poc-fermetures`, même déjà présente. Au premier run, `poc-build` écrit `.att`, `.sig` puis `.att` ; au second, deux `.att`.
- **Loki date une ligne à son arrivée.** Le 23/11, l'audit de ces écritures est arrivé 41 min après ([sonde 7](resultats/pipelinerun-essai-sonde-7.log)), si bien qu'une fenêtre bornée par l'heure des écritures ne le voyait pas ([sonde 6](resultats/pipelinerun-essai-sonde-6.log)). Le relevé filtre donc sur le champ `time` de l'audit. Le passage lit sans borne de fin, depuis sa création.

**Défauts des sondes**, journaux gardés :
- [sonde 1](resultats/pipelinerun-essai-sonde-1.log) : la répartition par déclencheur a échoué dans jq, avec un code de sortie 0 ;
- [sonde 2](resultats/pipelinerun-essai-sonde-2.log) : le gabarit est coupé à 260 colonnes ;
- [sonde 4](resultats/pipelinerun-essai-sonde-4.log) : un `$(tt.params…)` dans un `echo` a été exécuté par le shell, sans effet (« commande introuvable »).

Le relevé lit tous ces points en entier.

**Ce qui change**, commité avant la répétition 3 (`9ec11c17`) : [`pipelinerun-essai.sh`](pipelinerun-essai.sh), neuf, avec les modes `releve`, `repetition` (`--dry-run=server`) et `essai` sur accord (`ACCORD`, recopié au journal). `essai` rejoue le relevé et la répétition dans le même passage, et s'arrête au premier écart. Les relevés 1 et 2 et les répétitions 1 et 2 ont tourné sur la copie de travail, avant ce commit ; leurs journaux portent la tête `3774cc18`, qui ne contient pas le script.

**Garde** ([pipelinerun-essai-garde-1](resultats/pipelinerun-essai-garde-1.log), 09:42:42 UTC) : `essai` sans `ACCORD` rend le code 1, aucun run n'est créé et aucun dossier de travail ne reste.

**Relevé 1** ([pipelinerun-essai-releve-1](resultats/pipelinerun-essai-releve-1.log), 09:36:23 UTC) : 55 cas, 0 écart, mais deux défauts de lecture du précédent f2, corrigés au relevé 2 :
- l'énoncé du run, cherché par son uid, était celui du TaskRun, qui cite aussi l'uid du run (désormais `enonce_de`, sur le champ d'invocation) ;
- la fenêtre d'audit passait par `date -d "…Z +12 min"`, qui peut lire `+12` comme un fuseau (désormais en secondes).

**Relevé 2** ([pipelinerun-essai-releve-2](resultats/pipelinerun-essai-releve-2.log), 09:37:30 UTC) : 55 cas, 0 écart.
- **Zot.** Les sept tags en service sont à leur place. La couche de `5820e5e7` est vérifiée par `taches.pub` et épingle `cdcd0efb` et `da8ba68a` ; elle fixe le dépôt `builds/fermetures/essai`. Les deux images des tâches (`outils-prefetch@68e0ae70`, `outils-horodatage@c7bebae2`) sont présentes.
- **Code et source.** `prefetch-gomod` v3 cite la ConfigMap `fermer-49f060449a`, immuable. Le commit `6391fd43` est dans Forgejo.
- **Cluster.** Le nom est libre, et aucun run ne cite `5820e5e7` ni le tag `sans-hermeto`.
- **Admission et liste.** Voir plus haut, ainsi que les sujets RBAC, les lecteurs de la liste, la route de la porte, les constructions et l'exportateur.
- **`builds/fermetures/essai`.** Le seul tag est `chains` (contrôle des droits de la brique 03). `51a822e6` est présent, sans `.sig`, sans `.att`, sans horodatage.
- **Place.** 9 995 722 752 octets libres sur `sc-build`. La classe par défaut est `local-path`, en `Delete`.
- **Activité.** Aucun PipelineRun depuis 09:00 UTC, aucun TaskRun en cours.

**Répétition 3** ([pipelinerun-essai-repetition-3](resultats/pipelinerun-essai-repetition-3.log), 09:42:08 UTC, `9ec11c17`) : 63 cas, 0 écart. [Répétition 2](resultats/pipelinerun-essai-repetition-2.log) (copie de travail) donne de même 63 cas ; [répétition 1](resultats/pipelinerun-essai-repetition-1.log), 62, avant que l'empreinte soit figée.
- **Rendu.** Empreinte `f45e5d8d…`, nom, aucun label, sans `taskRunSpecs` ni variable restante, `pipelineRef` et paramètres attendus, compte `build`, zone `build`, sans Kata.
- **Dry-run serveur.** Le rendu est admis. Le témoin par tag (`prefetch-sample-app:sans-hermeto`) est refusé par `tekton-references` (« test 2 : référence obligatoire… »). Aucun run n'est créé.
- **Hors de portée du dry-run** : la résolution des bundles, la vérification par Trusted Resources, l'admission des pods, Chains et l'horodatage. Les prédictions les couvrent.

Le passage ajoute 30 cas aux 63, soit 93.

| Prédiction | Contrôle | Confiance |
|---|---|---|
| **PR1** Accord recopié. Le relevé et la répétition tournent dans le même passage : 63 cas, 0 écart, empreinte du rendu `f45e5d8d…`. La garde est libre : nom absent, ni `.sig`, ni `.att`, ni horodatage de `51a822e6` | « avant la création », garde | haute |
| **PR2** Le run finit `Succeeded`, avec `TrustedResourcesVerified=True` sur le run et sur ses deux TaskRuns. C'est la première vérification, par Tekton dans le cluster, de `5820e5e7`, `cdcd0efb` et `da8ba68a` avec `taches.pub` | run et TaskRuns | haute : même méthode et même clé que f2, jamais exercées sur ces trois bundles |
| **PR3** Deux TaskRuns, `-prefetch` et `-publier`, dont les pods sont étiquetés `prefetch-gomod` et `publier-fermeture`, sur `sc-build`. Le run dure moins de 2 min (f2 : 25 s ; pods d'essai : 8 s et 6 s) | run et TaskRuns | haute pour la forme, moyenne pour la durée |
| **PR4** Résultats : `IMAGE_URL=sc-stockage.poc.test:5000/builds/fermetures/essai` et `IMAGE_DIGEST=sha256:51a822e6…`, le digest du pod d'essai 2 : même code `2c396824` par la ConfigMap, même commit, même dépôt Forgejo, donc même nom de clone et même `bom.json` | résultats | haute : seul le réseau change (proxy Go, contenu adressé par `go.sum`) |
| **PR5** Chains : `chains.tekton.dev/signed=true` sur le run et ses deux TaskRuns. Pour `51a822e6`, `.sig` a une couche et `.att` deux. Deux enveloppes sont vérifiées par la clé de Chains (`cosign verify-attestation`) ; leurs invocations sont l'uid du run et celui du TaskRun `-publier`. Le TaskRun de prefetch, sans sujet, n'a pas d'énoncé stocké | Chains | haute : précédent f2, par run |
| **PR6** Provenance du run : sujet `essai@51a822e6`, buildType `slsa-tekton`, builder `tekton-chains@v1`, et six dépendances : la source `sha1:6391fd43…`, la pipeline `5820e5e7`, les tâches `cdcd0efb` et `da8ba68a`, les images `outils-horodatage@c7bebae2` et `outils-prefetch@68e0ae70`. Face à f2, seuls changent les trois digests de bundles | provenance | haute |
| **PR7** Horodatage : deux étiquettes `51a822e6…-…` dans `horodatage/bundles` en moins de 5 min (f2 : 10 à 70 s), soit deux PUT de `poc-horodatage` | horodatage, audit | haute |
| **PR8** Audit de Zot sur `builds/fermetures/essai` depuis la création. Sujets : `poc-build` et `poc-fermetures` seuls. PUT de manifeste : `.att` deux fois et `.sig` une fois par `poc-build` ; le manifeste `sha256:51a822e6…` une fois par `poc-fermetures`. Le nombre de blobs n'est pas prédit | audit | moyenne : précédent f2. L'audit peut arriver tard dans Loki (41 min le 23/11, moins d'une minute le 27/11), et le script attend 60 s |
| **PR9** Inchangés : les sept tags en service (les six, plus la pipeline `sans-hermeto`), `taches.yml` déployé (`95a9f5fa…`), la ConfigMap `fermer-49f060449a` (resourceVersion) et le PVC `essai-prefetch-gomod-sortie` (uid). Les tags de `essai` sont `chains` et les deux de Chains | objets inchangés | haute |
| **PR10** Le seul PipelineRun créé dans `builds` pendant le passage est `sans-hermeto-prefetch-1`. La tête de main reste `6391fd43`, dont le run de rattrapage existe déjà | activité | moyenne : un push sur la branche main de l'un des deux dépôts lancerait un rattrapage, qui serait nommé |
| **PR11** Bilan : 93 cas, 0 écart, code 0. Restent dans `builds` le run, ses deux TaskRuns, deux pods terminés et un PVC `local-path` attaché au run. Le dossier de travail est effacé | bilan | haute |

**Réserves, écrites d'avance.**
- **C'est définitif dans Zot** : `.sig`, `.att` et deux bundles d'horodatage. Une fermeture signée par Chains, issue de tâches absentes de la liste revue, existera sous `builds/fermetures/`. La porte ne la tiendrait pas pour prouvée (route héritée, l. 170) ; c'est déduit, non exercé.
- **Non mesuré par le passage** : les flux réseau (Hubble, mesurés pour les pods d'essai seulement), la mémoire des pods, et l'image en service de la porte face à la copie locale de conforma/policy.
- **Un refus Kyverno par passage** : le témoin du dry-run. L'alerte A5 demande plus de cinq refus en 5 min.
- **Activité concurrente** : `rattrapage`, `rattrapage-deb` et `horodatage` chaque minute ; `scan-sample-app-deb` à 11:15 UTC.
- **Pas de reprise sans nouvel accord.** Un échec du prefetch n'écrit rien dans Zot. Un échec après `publier` laisse ce que `publier` et Chains ont écrit. Dans les deux cas le run reste, et la garde refusera un nouveau passage sous ce nom.
- **Après l'essai, `pipelinerun-essai.sh releve` aura des écarts attendus** : nom pris, tags `.sig` et `.att`, étiquettes d'horodatage.

**Additif avant l'accord (09:52:53).** Après une relecture du conseiller, avant toute question. Les 63 cas de la répétition 3 ne couvraient que l'avant ; les contrôles d'après n'avaient jamais tourné, et un essai ne se rejoue pas. Retouches commitées en `114f2d70` :
- **Contrôles d'après répétés sur f2.** Ils sont sortis dans une fonction, `apres_zot`, qui sert à l'essai et à la répétition. La répétition la joue en lecture seule sur `f2-prefetch-1` et `-2` (fermeture `74c265e7`). Ce chemin n'avait jamais tourné dans ce script : `cosign verify-attestation` avec la clé tirée de `porte/porte`, les filtres de dépendances, le décompte des PUT.
- **Attente de l'audit de l'horodatage.** Le script attend les PUT de `poc-horodatage` dans Loki (60 s au plus), au lieu de les lire une seule fois juste après les étiquettes de Zot.
- **Deux horloges.** L'activité est bornée par le `creationTimestamp` du run, lu sur le serveur d'API, et non par l'heure du poste.
- **Si PR4 n'est pas tenue.** Le cas de PR4 reste, mais Chains, l'horodatage et l'audit sont contrôlés sur le digest **rendu** par le run, qui est ainsi journalisé. Si le run échoue ou ne rend pas de digest, ces attentes sont sautées.
- **Alertes.** Le relevé exige qu'aucune alerte de Chains (A2) ni des refus Kyverno (A5) ne soit en cours ; l'essai exige, après, qu'aucune alerte A2 ne le soit.

**Répétition 4** ([pipelinerun-essai-repetition-4](resultats/pipelinerun-essai-repetition-4.log), 09:52:04 UTC, `114f2d70`) : 78 cas, 0 écart.
- Le relevé compte 56 cas, avec les alertes : aucune n'est en cours.
- Sur f2, les quatorze contrôles d'après tiennent :
  - `.sig` à une couche et `.att` à quatre ;
  - quatre enveloppes vérifiées, aux invocations des deux runs et de leurs TaskRuns `-publier` ;
  - une provenance à six dépendances, avec les digests `f2` ;
  - quatre étiquettes et quatre PUT de `poc-horodatage` ;
  - les PUT de manifeste `poc-build` `.att`=4 et `.sig`=1, `poc-fermetures`=2.

**Refus Kyverno** ([sonde 8](resultats/pipelinerun-essai-sonde-8.log), 09:49:22 UTC). Les refus en `--dry-run` sont comptés : trois refus de `PipelineRun` après les répétitions 1 à 3, un quatrième après la répétition 4. Le passage en ajoute un, son témoin. L'alerte A5 demande plus de cinq refus en 5 min ; le passage aura lieu plus de 5 min après la répétition 4.

**Ce qui change dans les prédictions** (le tableau reste tel que commité) :
- **PR1** : 78 cas avant la création, et non 63, dont l'absence d'alertes A2 et A5.
- **PR5** : s'y ajoute, après, aucune alerte A2 en cours.
- **PR10** : l'activité est bornée par l'heure du serveur.
- **PR11** : 109 cas en tout, et non 93. Le passage en ajoute 31 aux 78.

**Corrections du texte de la section.**
- **« Quinze sortes d'objets ».** Le relevé en lit quatorze ; la [sonde 4](resultats/pipelinerun-essai-sonde-4.log) en lisait quinze, avec les TriggerBindings, dont il n'existe aucun.
- **Limites de la mesure des lecteurs.** Ni les Secrets ni les CRD absentes de la liste ne sont lus. Côté VM, seules les minuteries sont relevées, pas les services permanents.

**Réserve ajoutée.** Si PR4 n'est pas tenue, un second manifeste est écrit dans `essai`, puis signé et horodaté, définitivement.

## PipelineRun d'essai : résultats (27/11/2026, 09:57:46 UTC)

**Fait sur l'accord « J'autorise (Recommandé) »**, recopié au journal ([pipelinerun-essai-essai-1](resultats/pipelinerun-essai-essai-1.log), de 09:57:37 à 09:59:14 UTC, `17b825d1`). Le lanceur a attendu 310 s après la fin de la répétition 4, comme l'annonçait l'additif. **109 cas, 0 écart, code de sortie 0.** Verdicts rendus à 10:00:23 UTC.

| Prédiction | Verdict | Mesure |
|---|---|---|
| **PR1** | **Tenue.** 78 cas sans écart avant la création ; garde libre ; `taches.yml` `95a9f5fa…` ; aucune alerte en cours, compteur de refus Kyverno à 5 | « avant la création », garde |
| **PR2** | **Tenue.** `Succeeded=True` et `TrustedResourcesVerified=True` sur le run et ses deux TaskRuns. Tekton a vérifié dans le cluster, avec `taches.pub`, les bundles `5820e5e7`, `cdcd0efb` et `da8ba68a` | run et TaskRuns |
| **PR3** | **Tenue.** Deux TaskRuns, aux pods étiquetés `prefetch-gomod` et `publier-fermeture`, sur `sc-build`. Le run dure 16 s, de 09:57:46 à 09:58:02 : le prefetch 8 s, `publier` 7 s | run et TaskRuns |
| **PR4** | **Tenue.** `IMAGE_URL=sc-stockage.poc.test:5000/builds/fermetures/essai`, `IMAGE_DIGEST=sha256:51a822e6…`, le digest du pod d'essai 2. Journal du pod : `fermer.py 2c396824`, commit `6391fd43`, 2 fichiers, 111 454 octets, 2 composants, 0 refusé ; SBOM en couche `1e31d954` | résultats, journaux des pods |
| **PR5** | **Tenue.** `signed=true` sur le run et ses deux TaskRuns. `.sig` a une couche et `.att` deux. Deux enveloppes sont vérifiées par la clé de Chains, aux invocations `ef77fc59…` (le run) et `275b0df4…` (le TaskRun `-publier`). Aucune alerte A2 en cours | Chains, Zot |
| **PR6** | **Tenue.** Sujet `essai@51a822e6`, buildType `slsa-tekton`, builder `tekton-chains@v1`, six dépendances. Face à f2, seuls changent les trois digests de bundles : pipeline `5820e5e7`, tâches `cdcd0efb` et `da8ba68a` | provenance |
| **PR7** | **Tenue.** Deux étiquettes de `51a822e6` dans `horodatage/bundles`, lues à 09:59:12, soit au plus 62 s après le dernier PUT de Chains (09:58:10). Deux PUT de `poc-horodatage` | horodatage, audit |
| **PR8** | **Tenue.** 22 écritures sur `builds/fermetures/essai`, des seuls `poc-fermetures` et `poc-build`. PUT de manifeste : le manifeste par `poc-fermetures` (09:58:02), puis `.att` (09:58:05), `.sig` (09:58:07) et `.att` (09:58:10) par `poc-build`, dans l'ordre du premier run f2. L'audit est arrivé dans Loki pendant l'attente | audit |
| **PR9** | **Tenue.** Les sept tags en service, `taches.yml`, la ConfigMap `fermer-49f060449a` (resourceVersion 2508296) et le PVC `essai-prefetch-gomod-sortie` (uid) sont inchangés. Tags de `essai` : `chains` et les deux de Chains | objets inchangés |
| **PR10** | **Tenue.** Depuis 09:57:46 (heure du serveur), le seul PipelineRun créé est `sans-hermeto-prefetch-1`, sans label de déclencheur. Ses gestionnaires sont `kubectl-create`, `controller` et `tekton-chains-controller` | activité |
| **PR11** | **Tenue.** 109 cas, 0 écart. Restent dans `builds` le run, ses deux TaskRuns, deux pods `Succeeded` et le PVC `pvc-60fc45f9d5` (`local-path`, `Bound`). Le dossier de travail est effacé | bilan |

**Constat.** La pipeline sans Hermeto a tourné dans le service, par le vrai chemin :
- bundles signés, vérifiés par Tekton ;
- fermeture publiée avec son SBOM en couche ;
- provenance signée par Chains, puis horodatée.

La fermeture `builds/fermetures/essai@51a822e6` est la même que celle du pod d'essai 2. Faisable n'est pas adopté : aucune construction ne lit cette fermeture, et la liste revue ne connaît pas encore les deux tâches. Le compteur de refus Kyverno est passé de 5 à 6, à cause du témoin du passage ; aucune alerte ne s'est déclenchée.

**Réserves.**
- **C'est définitif dans Zot** : `.sig`, `.att`, deux bundles d'horodatage, et le manifeste de la fermeture republié à l'identique.
- **La porte ne tiendrait pas cette fermeture pour prouvée** tant que `cdcd0efb` et `da8ba68a` ne sont pas dans la liste revue (route héritée, l. 170). C'est déduit, non exercé.
- **Non mesuré** : les flux réseau (Hubble), la mémoire des pods, et l'image en service de la porte face à la copie locale de conforma/policy.
- **Une seule forme et un seul projet** : Go (`gomod`), sample-app. La version de la tâche n'a que les paramètres `depot` et `commit` ; le deb reste sur Hermeto (réserve `6e7b9b8d`).
- **`pipelinerun-essai.sh releve` a désormais des écarts attendus** : nom pris, tags `.sig` et `.att`, étiquettes d'horodatage.

**Écrit** :
- **dans Zot**, par Chains et l'horodatage : les tags `.sig` et `.att` de `essai@51a822e6`, et deux bundles dans `horodatage/bundles` ;
- **dans le cluster** : le run, ses deux TaskRuns, deux pods terminés et un PVC, tous dans `builds` ;
- **sur cette branche** : le journal et ce README.

Rien n'est poussé dans git, et rien n'est nettoyé.

**Suite**, chacune sur son accord :
- **la liste revue**, sur la branche principale : ajout des deux tâches à `taches.yml`, puis redéploiement de la porte, partagée avec la 07d ;
- **le nettoyage** de `builds` : le PVC des pods d'essai, puis le run et son PVC. La ConfigMap `fermer-49f060449a` reste ;
- **le constat sur `zot-fermetures`**, et les fichiers du service qui écartent `bom.json`.

**Erratum et état d'après (10:03:41).** Après une relecture du conseiller, en lecture seule ([pipelinerun-essai-apres-1](resultats/pipelinerun-essai-apres-1.log) à 10:02:48 UTC, [pipelinerun-essai-apres-2](resultats/pipelinerun-essai-apres-2.log) à 10:03:04 UTC). Aucun verdict ne change ; deux mesures sont mieux fondées, et trois phrases sont corrigées.
- **PR5, « aucune alerte A2 en cours ».** L'essai l'a lue vers 09:59:13, environ 60 s après la dernière écriture de Chains, et seulement à l'état `firing`. Or `ChainsMarqueSansSignature` a un `for: 1m` : à cet instant, elle n'aurait pu être que `pending`. La lecture ne prouvait donc rien.
  - Relue sur toute la fenêtre, de 09:57:00 à 10:02:48 UTC par pas de 30 s : aucune série `ALERTS`, ni `pending` ni `firing`. Les règles `ChainsEchecSignature`, `ChainsMarqueSansSignature` et `KyvernoRefusAnormaux` sont `inactive`, évaluées à 10:02:37.
  - **Limite** : la fenêtre de 10 min de ces règles court jusqu'à 10:08:10 ; la relecture s'arrête à 10:02:48.
- **PR2, « vérifié avec `taches.pub` ».** Deux choses sont mesurées : la condition `TrustedResourcesVerified=True`, posée par Tekton, et la clé de `taches-plateforme`, égale à `taches.pub`. Aucun témoin négatif n'a été rejoué dans le cluster, par exemple un bundle signé d'une autre clé. **Réserve ajoutée.**
- **PR10.** Le journal donne quatre gestionnaires, et non trois : `controller`, `kubectl-create`, `tekton-chains-controller` et `tekton-chains-controller/finalizers`.
- **PR11.** L'état d'après est maintenant journalisé :
  - aucun dossier `pipelinerun-essai-*` ne reste ;
  - la tête est `ef7a7004`, et la seule ligne de `git status` est le journal `apres-1` lui-même ;
  - le seul run créé depuis 09:57:46 est `sans-hermeto-prefetch-1`.
- **Horodatage, état stable.** Les trois derniers passages (10:00, 10:01, 10:02 UTC) comptent 25 images et 106 enveloppes, dont 104 déjà horodatées et 0 horodatée. Les 2 refus et l'anomalie sont les mêmes qu'avant l'essai, sur les dépôts d'essai de la 08 : la nouvelle `.att` n'en ajoute aucun.
- **Refus Kyverno.** Le compteur donne 5 refus de `PipelineRun`, les cinq témoins (répétitions 1 à 4 et le passage), et 1 refus de `Pod`, antérieur.
- **« De 09:57:37 »** est bien la première ligne du journal de l'essai ; le lanceur y a écrit son départ à la même seconde.
- **Suite, « ajout des deux tâches ».** C'est désormais mesuré. Le `taches.yml` déployé ne liste que des tâches : seize dépôts `tekton/tasks/`, aucun `tekton/pipelines/`, sous la seule clé `trusted_tasks`. La pipeline `f2` (`17aff581`) n'y est pas, ni sur la branche principale. Ajouter `cdcd0efb` (`prefetch-gomod`) et `da8ba68a` (`publier-fermeture`) suffit ; la pipeline `5820e5e7` n'a pas à être listée.

## Liste revue sur la branche principale : relevé et prédictions de la répétition (10:18:58)

**Objet.** Dernière étape de l'ordre décidé par le propriétaire (`17164cdf`) : ajouter les deux tâches sans Hermeto à la liste revue de la porte (`poc/bricks/08-trust-plane/politique/porte/taches.yml`), sur la branche principale, puis poser cette liste dans la ConfigMap `porte/porte`. Lister, c'est adopter : la porte accepte alors ces deux versions dans toute provenance qu'elle juge, pour la forme `gomod` seulement.

**Ce qui est préparé ici**, sans rien écrire hors de cette branche :
- [liste-revue.sh](liste-revue.sh), avec quatre modes :
  - `rendre` ;
  - `releve`, en lecture seule ;
  - `repetition`, à sec ;
  - `poser`, sur accord, après le commit sur la principale.
- [liste/taches.yml](liste/taches.yml), la liste proposée, sha256 `bdefa74d…`.
- [liste/taches.diff](liste/taches.diff), le diff proposé : 10 lignes ajoutées, 0 ôtée, applicable par `git apply`. Les textes ajoutés sont dans [liste/ajout-prefetch-gomod.txt](liste/ajout-prefetch-gomod.txt) et [liste/ajout-publier-fermeture.txt](liste/ajout-publier-fermeture.txt).

**Règles suivies** (relecture du conseiller) :
- **La base est la liste de la principale** (`git show`), jamais celle de cette branche. Celle-ci, `12b140e2`, n'a pas les références de la 07d : la poser retirerait ces références de la porte.
- **Les références sont ajoutées en fin de leur bloc**, sous les clés existantes. Une seconde clé `prefetch-gomod:` serait un doublon YAML, qui ferait perdre `5e7e5662` et `170bef53`. En fin de bloc, la première référence de chaque clé ne change pas ; c'est elle que conforma donne comme version à jour (`latest_trusted_ref`, `trusted.rego` l. 650).
- **Aucun `expires_on`.** Sans cette clé, aucune référence n'expire (`_unexpired_records`, l. 690 ; `trusted.rego` au commit `ebd3fbd2`, sha256 `36deb804…`, égal à la copie lue), et la règle `trusted_task.current` ne vise aucune tâche en service.
- **Le commit précède la pose, et ce sont deux accords.** Des scripts de la principale vérifient que la liste déployée égale le fichier versionné (`s4d2.sh` l. 197, `porte-go.sh` P1, P2 et J0).
- **La copie de travail de la principale appartient à la session 07d** (« Supply-chain SLSA L3 validation »). Ce script la lit comme un fichier et n'y écrit pas. Qui applique le diff sur la principale reste à décider par le propriétaire.
- **Aucun Job de la porte**, et pas de `politique.sh` l. 1322, qui reconstruirait toutes les clés depuis la copie de travail.

**Relevé** ([liste-revue-releve-2](resultats/liste-revue-releve-2.log) : 16 cas, 0 écart). Le relevé 1 ([liste-revue-releve-1](resultats/liste-revue-releve-1.log), gardé) avait un écart, venu de trois défauts du script :
- la valeur attendue portait `oci://`, que la provenance n'écrit pas ;
- `git log` et `git grep` partaient du dossier courant, si bien que le contrôle des lecteurs était vide. Les chemins sont désormais en `:/`, avec un témoin sur `publier-essai` qui trouve 3 lecteurs ;
- le motif de la première référence était faux.

Ce que le relevé 2 a mesuré :
- **La même liste partout.** La liste de la principale, la liste déployée et le fichier de la copie de travail principale valent tous les trois `95a9f5fa…a6018a15d` (`e0f94cf4`, posée par la 07d le 26/11 à 21:51:07 UTC). Le `porte.rego` est le même sur la principale et dans le cluster (`f16c81ac`).
- **La ConfigMap.** Ses gestionnaires sont `kubectl Apply` (23/11) et `kubectl-patch` (26/11 21:51:07). Elle a 14 clés, à resourceVersion `2530708` ; les 13 autres clés ont l'empreinte `4af753b9…`.
- **Les bundles et le run.** Les tags `sans-hermeto` de Zot donnent `cdcd0efb…` et `da8ba68a…`. La provenance du PipelineRun d'essai, vérifiée par la clé de Chains, cite exactement ces deux digests.
- **La liste d'avant.** Elle a 16 clés et 23 références, aucune date, et ne contient ni `cdcd0efb` ni `da8ba68a`. Les ancres retenues (`170bef53` et `7fa92ad3`) sont bien les dernières de leur bloc.
- **Les lecteurs de la principale.** Aucun ne prend « la référence qui suit la clé » pour ces deux tâches. `ref_revue` ne demande que `publier-fermeture@7fa92ad3`, par préfixe.
- **Activité concurrente.** La 07d commite sur la principale pendant ce relevé : la tête est passée de `ee6e41de` (10:05:14 UTC) à `bd49e9fc` (10:14:24 UTC). Aucun de ces commits ne touche la liste.

**Prédictions de la répétition** (`liste-revue.sh repetition`, journal `liste-revue-repetition-1`). Rien n'est écrit, sauf un dossier de travail effacé à la fin. Le `--dry-run=server` est inscrit au journal d'audit de l'API.

| Prédiction | Attendu |
|---|---|
| **LR1** | Le relevé redonne 16 cas sans écart, si la 07d n'a pas touché la liste entre-temps (sinon, l'écart est rapporté) |
| **LR2** | Le rendu égale `liste/taches.yml` et `liste/taches.diff` versionnés. Le diff a 0 ligne ôtée et 10 ajoutées. `git apply` du diff sur la liste de la principale, hors dépôt, redonne la liste proposée |
| **LR3** | Analyse par yq : 16 clés avant comme après, aux mêmes noms. Exactement 2 références en plus, `prefetch-gomod@cdcd0efb` et `publier-fermeture@da8ba68a`, et 0 en moins. Chaque clé garde sa première référence (`latest_trusted_ref`), et l'ordre d'avant est le début de l'ordre d'après. 25 références, aucune date |
| **LR4** | `ec opa check` passe sous les deux listes, avec la bibliothèque `ebd3fbd2` de l'image de la porte. `ec opa test` : 39 tests sur 39 passent sous l'ancienne liste, et les résultats sont identiques sous la nouvelle |
| **LR5** | **Première mesure de ce qui n'était que déduit.** `_fermeture_prouvee` est évaluée sur l'hôte, avec la vraie vérification de signature (`ec.sigstore.verify_attestation`, clé de Chains de `porte/porte`, lecture anonyme de Zot). Pour `essai@51a822e6` : 0 sous la liste d'avant, avec le motif « 2 provenance(s) vérifiée(s) par la clé de Chains, aucune conforme » ; 1 sous la liste proposée. Pour f2 `sample-app@74c265e7` : 1 sous les deux listes (non-régression) |
| **LR6** | Cinq témoins, tous à 0 : une autre clé ; la liste avec `cdcd0efb` seule ; la liste avec `da8ba68a` seule ; un autre dépôt Forgejo ; la forme `deb` |
| **LR7** | Le patch de la seule clé `taches.yml` en `--dry-run=server` passe sans message. La clé rendue vaut la liste proposée, et les 13 autres clés sont inchangées. Après coup, la liste déployée (`95a9f5fa…`) et la resourceVersion sont inchangées |
| **LR8** | Bilan : 40 cas, 0 écart, code 0 |

**Si LR5 ne donne pas 1 pour l'essai sous la liste proposée**, je le rapporte avant toute question d'accord. La liste n'est pas la seule condition de `_prefetch` : il faut aussi deux tâches, le résultat `CHAINS-GIT_URL`, le builder et le sujet.

**Limites.**
- `ec` v0.10.42, sur le poste. L'image en service de la porte n'est pas comparée à cette copie.
- Rien n'est jugé sur une image : aucune construction ne lit la fermeture d'essai.
- Les versions signées `tache/prefetch-gomod.v3.signee.yaml` et `tache/publier-fermeture.v2.signee.yaml` ne sont que sur cette branche, qui n'est pas poussée.

## Liste revue sur la branche principale : verdicts de la répétition (10:20:28)

**Répétition 1** ([liste-revue-repetition-1](resultats/liste-revue-repetition-1.log), de 10:19:03 à 10:19:05 UTC, journal gardé) : 40 cas, 10 écarts, tous dus au script. Dans son dossier de travail, hors du dépôt, le raccourci `ec` de mise ne trouve aucune version (« No version is set for shim: ec ») : ni `ec opa check`, ni les tests, ni les évaluations de la porte n'ont tourné. « Résultats identiques » passait alors à vide, deux listes vides étant égales. **Correction** : le binaire est figé par `mise which ec`, et ce cas compte désormais les lignes (39).

**Répétition 2** ([liste-revue-repetition-2](resultats/liste-revue-repetition-2.log), de 10:19:34 à 10:19:46 UTC) : **40 cas, 0 écart, code 0.** Rien n'est écrit ; le dossier de travail est effacé.

| Prédiction | Verdict | Mesure |
|---|---|---|
| **LR1** | **Tenue.** 16 cas sans écart. La tête de la principale est `bd49e9fc` (07d), et la liste n'a pas bougé depuis `e0f94cf4` | relevé |
| **LR2** | **Tenue.** Rendu égal aux fichiers versionnés ; 0 ligne ôtée, 10 ajoutées ; `git apply` redonne `bdefa74d…` | rendu |
| **LR3** | **Tenue.** 16 clés aux mêmes noms ; en plus `prefetch-gomod@cdcd0efb` et `publier-fermeture@da8ba68a`, 0 en moins ; premières références inchangées (`5e7e5662`, `7fa92ad3`) ; ordre gardé ; 25 références, aucune date | yq |
| **LR4** | **Tenue.** `ec opa check` code 0 sous les deux listes ; 39 tests sur 39 passent ; résultats identiques sur 39 lignes | bibliothèque `ebd3fbd2`, ec v0.10.42 |
| **LR5** | **Tenue.** La fermeture d'essai n'est pas prouvée sous la liste d'avant, avec le motif « 2 provenance(s) vérifiée(s) par la clé de Chains, aucune conforme » ; elle est prouvée sous la liste proposée. f2 `74c265e7` est prouvée sous les deux | `_fermeture_prouvee`, vraie vérification |
| **LR6** | **Tenue.** Les cinq témoins donnent 0. Avec une autre clé : « 0 provenance(s) vérifiée(s) », la signature ne correspond pas. Avec `cdcd0efb` seule, `da8ba68a` seule, ou un autre dépôt Forgejo : 2 provenances vérifiées, aucune conforme. La forme `deb` donne 0 aussi | témoins |
| **LR7** | **Tenue.** Dry-run sans message ; clé rendue `bdefa74d…` ; 13 autres clés inchangées (`4af753b9…`) ; après coup, liste déployée `95a9f5fa…` et resourceVersion `2530708` inchangées | `--dry-run=server` |
| **LR8** | **Tenue.** 40 cas, 0 écart, code 0 | bilan |

**Constat.** Ce qui était déduit au PipelineRun d'essai est maintenant mesuré sur l'hôte. Avec la liste en service, la porte ne tient pas la fermeture d'essai pour prouvée. Avec la liste proposée, elle la tient pour prouvée, et f2 reste prouvée. Il faut les deux références : une seule ne suffit pas.

**Ce que la pose changerait**, d'après ces mesures :
- **Gagné.** La porte accepterait les deux nouvelles versions dans toute provenance qu'elle juge. Une construction de l'image qui lirait une fermeture sans Hermeto pourrait donc passer la porte.
- **Inchangé.** Aucune construction en service ne lit cette fermeture. Les premières références, les tests de la porte et les autres clés ne bougent pas.

**Limites.**
- C'est mesuré avec la porte évaluée sur l'hôte (ec v0.10.42, bibliothèque `ebd3fbd2`), pas avec un Job de la porte sur une image.
- Le dry-run ne dit rien des lecteurs qui liraient la ConfigMap entre le commit et la pose.

**Reste**, chaque étape sur accord :
1. le commit du diff sur la principale. **Qui l'applique** est à décider par le propriétaire : la copie de travail est celle de la session 07d, qui commite en ce moment ;
2. la pose : `liste-revue.sh poser` sur accord nommé, juste après le commit, avec sa garde ;
3. la poussée, à part.

## Liste revue sur la branche principale : erratum et additif avant la question (10:24:59)

Relecture du conseiller, après les verdicts. Un défaut bloquait la pose, et une phrase sur la portée était fausse.

**Erratum sur la portée.** « Pour la forme `gomod` seulement » (section des prédictions, Objet) ne vaut que pour `prefetch-gomod@cdcd0efb`. Une fois listée, `publier-fermeture@da8ba68a` serait acceptée partout où la porte attend `publier-fermeture` :
- dans une pipeline `deb`, à côté de `prefetch-deb` (`_forme` deb ne nomme que `prefetch-deb`, `porte.rego` l. 185 à 188) ;
- dans toute provenance que jugent les règles `trusted_task`.

Le témoin « forme `deb` » de LR6 donne 0 parce que la provenance d'essai n'a pas de `prefetch-deb`, non parce que la version 2 serait refusée en `deb`. Lister, c'est donc adopter `prefetch-gomod` v3 pour `gomod`, et `publier-fermeture` v2 pour toute fermeture.

**Défaut de `poser`, corrigé avant toute pose.** `poser` refaisait le rendu depuis la tête de la principale. Après le commit, cette tête contient déjà les deux références : chaque ancre est toujours unique, et les ajouts auraient été insérés une seconde fois. La garde aurait alors arrêté la pose, ce qui est sans danger, mais aurait allongé le temps entre le commit et la pose, pendant lequel la liste déployée diffère du fichier versionné. Corrections :
- le rendu de `poser` part de la base fixe `BASE=e0f94cf4`, dont la liste vaut `95a9f5fa…`, et qui est un ancêtre de la principale ;
- la garde est sortie dans un mode `garde`, en lecture seule ;
- le patch porte la resourceVersion lue par la garde : si la 07d repatche la ConfigMap entre-temps, l'API refuse le nôtre.

**Lecteurs de l'empreinte.** Aucun script des deux branches ne fige l'empreinte `95a9f5fa` de la liste actuelle, hormis `liste-revue.sh` (`git grep`, scripts `.sh` et `.py`). La pose ne crée donc d'écart attendu dans aucun autre relevé. `pipelinerun-essai.sh` compare la liste avant et après dans un même passage.

**Prédictions de l'additif.**

| Prédiction | Attendu |
|---|---|
| **LR9** | Répétition 3 (`liste-revue-repetition-3`) : les 40 cas de la répétition 2, plus un témoin : le même patch en `--dry-run=server`, avec une resourceVersion périmée (`1`), est refusé (`Conflict`). Total 41 cas, 0 écart |
| **LR10** | Garde, avant le commit (`liste-revue-garde-1`, lecture seule) : 5 cas, **exactement 2 écarts attendus**, sur la liste de la principale et sur celle de la copie de travail, qui valent encore `95a9f5fa…` et non `bdefa74d…`. Tiennent : la base fixe (liste d'avant, ancêtre), le rendu depuis la base, égal à `liste/taches.yml`, et la liste déployée, égale à la liste d'avant. Code 1 |

**Verdicts de l'additif (10:25:36).**
- **LR9 tenue** ([liste-revue-repetition-3](resultats/liste-revue-repetition-3.log), de 10:25:07 à 10:25:19 UTC) : 41 cas, 0 écart. Le patch à resourceVersion périmée est refusé (`Conflict`). La liste déployée et la resourceVersion `2530708` restent inchangées.
- **LR10 tenue** ([liste-revue-garde-1](resultats/liste-revue-garde-1.log), à 10:25:19 UTC) : 5 cas, exactement les 2 écarts attendus (principale et copie de travail à `95a9f5fa…`). La base fixe, le rendu depuis la base (`bdefa74d…`) et la liste déployée tiennent. La resourceVersion lue est `2530708`.

**Prêt pour la question.** L'objet du premier accord est le diff [liste/taches.diff](liste/taches.diff), à appliquer sur la principale : 10 lignes ajoutées, liste résultante `bdefa74d…`. La pose sera un second accord, demandé juste après le commit.

## Liste revue sur la branche principale : retirée par le propriétaire (11:29:45)

**Décision.** Le propriétaire l'a prise dans un fork de cette session (« btw: que veux-tu faire ici ? »), pendant la question « qui applique ce diff ? » : « mais pour le moment on est qu'en évaluation ici dans un worktree afin de savoir si on remplace hermeto, tekton, et conforma ».

Le message de ce fork n'est pas arrivé dans cette session. La décision y est lue dans la mémoire partagée, où le fork l'a consignée avec ces mots. Le propriétaire y a renvoyé en réponse à la question.

**Conséquence.** Lister sur la principale et poser dans `porte/porte`, c'est adopter, ce qui sort du cadre de l'évaluation. Donc :
- aucun commit sur la principale ;
- aucune pose ;
- aucun message à la session 07d.

La question « qui applique ce diff ? » est caduque. `liste-revue.sh poser` ne doit pas être lancé.

**Ce qui reste**, comme pièces d'évaluation sur cette branche :
- le diff [liste/taches.diff](liste/taches.diff) (`bdefa74d…`) ;
- la mesure à sec : sous la liste en service, la porte ne tient pas la fermeture d'essai pour prouvée ; sous la liste proposée, elle la tient pour prouvée ; f2 reste prouvée sous les deux.

**État relevé après la décision** ([liste-revue-garde-2](resultats/liste-revue-garde-2.log), à 11:27:44 UTC, lecture seule). Rien n'a changé dans le service :
- la liste de la principale, la copie de travail et la liste déployée valent toujours `95a9f5fa…` ;
- la resourceVersion est toujours `2530708`, et l'empreinte des autres clés `4af753b9…`.

La tête de la principale est passée à `bf28e281` (11:08:25 UTC, 07d), sans toucher la liste. Les deux écarts de ce journal sont ceux, attendus, d'une garde lancée avant tout commit (LR10).

**Ce que ce retrait ne touche pas.** Dans Zot, les écritures définitives restent : bundles `sans-hermeto`, fermeture `essai@51a822e6`, ses `.sig` et `.att`, et l'horodatage. Dans `builds`, les objets laissés restent : le run, ses TaskRuns, ses pods, ses PVC et la ConfigMap `fermer-49f060449a`. Leur nettoyage demande un accord à part.

## Décisions du propriétaire du 27/11, relayées par un fork de cette session (11:42:30)

Ces décisions ont été prises dans le fork « btw: que veux-tu faire ici ? », après 10:26 UTC. Le fork les a consignées dans la mémoire partagée, puis relayées à cette session par deux messages : le second corrige le point sur Hermeto. Les citations sont les mots du propriétaire, tels que le fork les a relayés.

- **Exigence.** « go ce n'est carrément pas suffisant, il faut deb, rpm, etc ; enfin à minima tout ce que fait hermeto, en prise en charge et savoir générer les bons sbom ».
- **Critère.** « ça vaut le coup si on sait reprendre un projet ou des briques open source, si c'est pour au final réécrire hermeto... ». Conséquences :
  - `fermer.py` n'est plus étendu (ni rpm, ni maven, ni le reste) ;
  - le comparateur, le corpus et les cas hostiles restent le banc pour tout candidat.
- **Objections à Hermeto** : « redhat a la licence, il ne gère pas deb et dans le sbom on ne peut pas ajouter de version à généric et donc les outils ne savent pas remonter les cve... et le mainteneurs ont refusés une ancienne pr où on inscrit nous meme la version ».
  - Le refus de la PR est le dire du propriétaire, non vérifié. C'est une affirmation sur des tiers, dans un dépôt public : à vérifier ou à retirer avant toute poussée.
  - « Les outils ne savent pas remonter les CVE » n'est pas mesuré.
- **Hermeto n'est pas écarté.** « l'abandon de Hermeto : non pas forcement si on ne sait pas mieux faire ou trop lourd à maintenir ». Hermeto reste la référence et le repli. Une autre solution ne le remplace que si elle fait mieux sur ses manques, pour un coût d'entretien acceptable. « Hermeto + contrôles » est une option à chiffrer comme les autres.

## Ce dont le scanner a besoin pour remonter une CVE : relevé à sec (11:42:30)

**Question.** Ce relevé prépare l'étape proposée par le fork : définir « le bon SBOM » par ce que le scanner en service sait juger. Le propriétaire a accepté le relevé à sec (« Oui, relevé à sec »), pas encore la mesure. Le relevé se fait en lecture seule, sur les fichiers de la principale (`git show`), sur Zot (manifestes seulement) et sur le cluster. Aucun blob n'est tiré, rien n'est écrit.

**Le déployé est celui de la principale** (lu à 11:45:03 UTC) :
- le `scanner.sh` de la ConfigMap `scan/scan-config` vaut celui de la principale (`7251df15…`) ;
- les CronJobs `scan-sample-app` et `scan-sample-app-deb` utilisent l'image `outils-scan@b799feda…`, celle de `OUTILS_SCAN_DIGEST` dans `plateforme.sh`.

**Chemin du service** (`07a-sbom-grype/politique/scanner.sh`, mode `analyser`) :
- **Base.** La base est le tag daté le plus récent de `vulndb/grype` dans Zot. Il est résolu en digest et l'archive est vérifiée par son empreinte, puis importée hors ligne (`GRYPE_DB_AUTO_UPDATE=false`).
- **SBOM.** Syft produit deux SBOM :
  - l'un sur l'image (`syft scan oci-dir:`), ou sur le contenu extrait du `data.tar` pour un deb ;
  - l'autre sur l'arbre des sources au commit (`syft scan dir:source`).

  `scan-outil fusion` les fusionne, puis `grype sbom:sbom.json` juge le résultat, avec les VEX retenus.
- **Le SBOM de la fermeture n'est lu nulle part** : ni notre `bom.json`, ni celui de Hermeto. « Le bon SBOM » de la fermeture ne vaut donc, aujourd'hui, pour aucun scan en service.

**La fusion filtre** (`07a-sbom-grype/outil/main.go`, `cleDe` l. 32 et `fusion` l. 82) :
- elle ne garde qu'un composant au PURL versionné (`pkg:<type>/<nom>@<version>`) ;
- elle ne recopie que le type, le nom, la version, le PURL, les propriétés et les licences.

**Conséquence, lue dans le code et non mesurée** : dans le service, un composant `pkg:generic` sans version n'arrive pas jusqu'à Grype, et aucun CPE de Syft n'y arrive non plus. La 07a l'avait déjà mesuré pour le PURL sans version (additif du 12/11), pas pour les CPE.

**Déjà mesuré par la 07a** (README de la 07a, additifs des 12/11 et 20/11, Syft 1.38.0 et Grype 0.104.1 sur l'hôte) :
- Sur un `.deb` ou un `.rpm` isolé, Syft n'écrit pas `distro=` dans le PURL.
- Sans `--distro`, Grype ne trouve rien sur les rpm Rocky ; avec `--distro rocky:9.7`, il trouve (`openssl-libs` 49, `glibc` 19, `zlib` 1).
- Les dépendances deb de distribution n'ont pas été mesurées.

**Témoin positif.** Le scan du deb sur l'hôte par la 07d (`poc/bricks/07d-deb-go126/resultats/scan-hote-predictions.md`, sur la principale seulement, 26/11) a trouvé 5 entrées, toutes sur `github.com/go-chi/chi/v5@v5.2.3`. Le VEX du deb `734e2abd` les nomme : `GHSA-3fxj-6jh8-hvhx`, `GHSA-j6qf-3m9c-vwj3`, `GHSA-mqqf-5wvp-8fh8`, `GO-2026-5775` et `GO-2026-5777`.

**Outils et base, sur le poste.**
- **Aucune installation.** Syft 1.38.0 et Grype 0.104.1, les versions de l'image `outils-scan`, sont dans le `mise.toml` des deux branches et déjà installés. Go 1.24.7 (mise) peut construire `scan-outil` depuis les sources de la principale, qui n'utilisent que la bibliothèque standard (`go.mod` sans dépendance). Le binaire du 04/11 dans le cache est antérieur à la fusion actuelle.
- **Base du jour** : `vulndb/grype:2026-11-27`, manifeste `9026f342…`, créée à 06:22:11 UTC, schéma v6.1.10. La couche fait 209 854 479 octets (environ 210 Mo). Importée, elle occupe environ 3,4 Go, selon les journaux de la 07a (`IMPORT|3397 Mo`). Il reste 40 Go libres sous `~/.cache`.

**Mesure proposée**, sur l'hôte et sous `unshare -rn`, sur le modèle de `scan-hote.sh` de la 07d. Elle ne fait aucun Job, aucune écriture dans Zot et rien sur la principale. Chaque cas est un SBOM CycloneDX écrit à la main, à un seul composant, sans toucher `fermer.py`. Il est jugé deux fois : tel quel, puis passé par `scan-outil fusion`, qui est le chemin du service.
- **Témoin** : `pkg:golang/github.com/go-chi/chi/v5@v5.2.3`.
- **Un artefact générique**, choisi dans la base (`grype db search`) et non de mémoire, dans quatre formes :
  - sans version, comme chez Hermeto ;
  - avec une version sur `pkg:generic` ;
  - avec un CPE ;
  - avec un PURL typé, si son écosystème en a un.

  Une variante de réglage s'y ajoute : `--add-cpes-if-none`.
- **Un paquet deb de distribution**, choisi dans la base : `pkg:deb` avec et sans `distro=`.

Les prédictions sont commitées avant le passage, et la base est effacée à la fin.

**Conditions ajoutées par le conseiller, avant les prédictions :**
- **Un 0 ne compte que si le composant a été lu.** Tous les cas partent d'un même gabarit, où seul le composant change. Pour chacun, on relève ce que le décodeur a ingéré (`syft convert` en syft-json : type, version, nombre de CPE).
- **Le deb est nommé par son paquet source** dans les avis de Debian. On choisit dans la base un paquet dont les noms binaire et source sont égaux, ou qui porte `upstream=`, sur une version de Debian que la base connaît. Trois formes sont jugées :
  - sans distribution ;
  - avec `distro=` dans le PURL, qui passe la fusion puisque le PURL est recopié entier ;
  - avec l'option `--distro`, qui demanderait de changer le scanner.
- **Le même scanner, c'est le même binaire et le même réglage**, pas seulement le même numéro de version.
  - Les binaires de mise sont comparés aux archives épinglées par `plateforme.sh`, en cache dans la 07a.
  - Les cas tournent avec les seules variables que pose `scanner.sh`, et un `HOME` et un `XDG` vides.
- **La forme de Hermeto est prise chez Hermeto** : le composant générique est recopié d'un vrai `bom.json` du corpus d'oracle, et le produit est choisi dans la base.
- **Un cas en plus : `stdlib` de Go avec son CPE**, jugé tel quel puis par la fusion. Il mesure si la perte des CPE coûte déjà des correspondances sur ce que le service scanne. La note de la 07d (145 par `grype dir:`, contre 62 sur la plateforme) le laisse penser.
- **Ordre** :
  1. tirer et importer la base, une seule fois ;
  2. choisir les produits par `grype db search` (formes exactes lues dans `--help`, existence de `--add-cpes-if-none` vérifiée en 0.104.1) ;
  3. commiter les prédictions ;
  4. jouer les cas ;
  5. effacer la base.

**Ce que la mesure ne décide pas.** Elle ne choisit aucun candidat. Ensuite viendrait un tableau sur papier : candidats, face aux 11 types de Hermeto plus le deb, à la licence et à l'entretien. Le propriétaire le tranche avant tout banc.

## Ce dont le scanner a besoin : préparation, choix et prédictions (12:55:41)

**Accord** : « Oui, lance la mesure ». Script : [scanner-cve.sh](scanner-cve.sh). Son dossier de travail est `~/.cache/supply-chain-argo-l3/scanner-cve`, effacé à la fin.

**Préparation** ([scanner-cve-preparer-1](resultats/scanner-cve-preparer-1.log), de 12:49:18 à 12:52:16 UTC : 9 cas, 0 écart) :
- **Binaires.** Les archives en cache valent les empreintes épinglées par `plateforme.sh`. Les binaires `grype` et `syft` de mise sont, octet pour octet, ceux de ces archives. Grype 0.104.1 embarque Syft v1.38.0.
- **`scan-outil`** est construit depuis la principale (`a725fe3c`, go1.24.7), hors réseau.
- **Base `vulndb/grype:2026-11-27`.**
  - Le manifeste est `9026f342…` et la couche fait 209 854 479 octets.
  - La couche, son digest et l'empreinte annoncée valent tous trois `b1f98648…`.
  - Importée en 171 s, elle occupe 3 483 Mo. Construite à 06:22:11 UTC, schéma v6.1.10, état `valid`.

**Choix dans la base** ([scanner-cve-choisir-1](resultats/scanner-cve-choisir-1.log), [scanner-cve-plages-1](resultats/scanner-cve-plages-1.log), lecture seule) :
- **zlib 1.2.11**, l'archive C générique. Elle n'est connue que par CPE (`nvd:cpe`), et deux plages la contiennent : CVE-2018-25032 (`>= 1.2.2.2, < 1.2.12`) et CVE-2022-37434 (`<= 1.2.12`). Sous Debian, zlib est rangé sous son paquet source `zlib`, alors que le binaire s'appelle `zlib1g` : c'est le piège du nom.
- **lodash 4.17.20**, pour le PURL typé. Quatre avis npm la contiennent : GHSA-29mw-wpgm-hmr9, GHSA-35jh-r3h4-6jhm, GHSA-r5fr-rjxr-66jc et GHSA-xxjr-mmjv-4gpg.
- **curl de Debian 12, en 7.88.1-10.** Le paquet binaire et le paquet source portent le même nom. La base a 186 entrées `debian:distro:debian:12` pour curl.
- **Formes réelles.**
  - Syft, sur le binaire Go du banc de la 07d (go1.24.4) :
    - `stdlib` : version `go1.24.4`, PURL `pkg:golang/stdlib@1.24.4`, CPE `cpe:2.3:a:golang:go:1.24.4:-:…` ;
    - `chi` : PURL `pkg:golang/github.com/go-chi/chi@v5.2.3#v5`, avec un CPE.
  - Hermeto (`generic_e2e`) : type `file`, nom de fichier versionné, `pkg:generic/<fichier>?checksum=…&download_url=…`, sans champ `version`. Pour zlib, la forme est reprise telle quelle, avec le nom et l'adresse de zlib ; l'empreinte est remplacée par des zéros, Grype ne la lisant pas.
- **Une recherche par PURL de chi v5** dans `grype db search` ne rend rien : seul le scan dira si le témoin tient.

**Méthode.**
- **Le gabarit.** Chaque cas est un SBOM de la forme exacte de la fusion : CycloneDX 1.6, `metadata.component` de type `container`, un seul composant.
- **Deux passages par cas.** Il est jugé par `grype sbom:` tel quel, puis après `scan-outil fusion` (avec un SBOM vide en second).
- **L'ingestion.** Ce que lit le décodeur est relevé à chaque fois par `syft convert` : nombre d'artefacts, version, type, PURL et nombre de CPE.
- **L'environnement.** Grype tourne sous `unshare -rn`, avec les seules variables de `scanner.sh` et un `HOME` vide.

**Prédictions** (`scanner-cve.sh passage`, journal `scanner-cve-passage-1`) :

| Cas | Composant | Tel quel | Par la fusion |
|---|---|---|---|
| **T1** | témoin, chi v5.2.3, forme de Syft | les 5 identifiants du VEX du deb `734e2abd`, et eux seuls | les mêmes 5 |
| **G1** | zlib, forme de Hermeto (sans version) | aucun | aucun : la fusion écarte le composant (0 artefact ingéré) |
| **G1a** | G1, avec `--add-cpes-if-none` | aucun : pas de version à comparer | aucun |
| **G2** | zlib, `pkg:generic/zlib@1.2.11` | aucun : ni matcher de PURL, ni CPE | aucun |
| **G2a** | G2, avec `--add-cpes-if-none` | CVE-2018-25032 et CVE-2022-37434 | les mêmes 2 : le CPE est généré après la fusion |
| **G3** | G2 avec le CPE `zlib:zlib:1.2.11` | CVE-2018-25032 et CVE-2022-37434 | **aucun** : la fusion perd le CPE |
| **G4** | zlib, PURL typé `pkg:github/madler/zlib@v1.2.11` | aucun | aucun |
| **L1** | lodash, `pkg:generic/lodash@4.17.20` | aucun | aucun |
| **L2** | lodash, PURL typé `pkg:npm/lodash@4.17.20` | les 4 avis | les 4 mêmes |
| **D1** | curl, `pkg:deb/debian/curl@7.88.1-10?arch=amd64` (forme de Syft, sans distro) | aucun | aucun |
| **D2** | D1 avec `distro=debian-12` dans le PURL | au moins une, toutes `debian:distro:debian:12`, en correspondance directe | les mêmes |
| **D3** | D1, avec l'option `--distro debian:12` | les mêmes que D2 | les mêmes que D2 |
| **S1** | `stdlib` go1.24.4, forme de Syft (avec CPE) | N identifiants | **strictement moins**, tous inclus dans le tel quel ; les perdus sont exactement ceux que seul le CPE trouvait |

**Ce que chaque issue voudrait dire.**
- **G3 et S1 tenues.** La fusion de la 07a coûte déjà des correspondances : c'est un défaut du scanner, non de Hermeto. Il se corrige en gardant le CPE, ou par `--add-cpes-if-none`, si G2a tient.
- **G1 tenue.** Le composant generic de Hermeto, sans version, n'est jugeable par aucun réglage. L'objection du propriétaire est alors mesurée.
- **L2 tenue.** Un PURL typé suffit là où l'écosystème existe.
- **D1 et D2 tenues.** Pour un deb, il faut `distro=` (ou `--distro`), ce que Syft n'écrit pas sur un `.deb` isolé.

## Ce dont le scanner a besoin : verdicts du passage 1, erratum et additif (12:57:30)

**Passage 1** ([scanner-cve-passage-1](resultats/scanner-cve-passage-1.log), de 12:55:49 à 12:56:17 UTC) : **24 cas, 3 écarts.**

| Cas | Verdict | Mesure |
|---|---|---|
| **T1** | **Tenue** | Les 5 identifiants, tel quel et après la fusion (`github:language:go` et `govulndb:language:go`, correspondance directe). Le témoin est positif |
| **G1, G1a** | Tenues, **mais à vide** | 0 artefact ingéré, tel quel comme après la fusion |
| **G2** | Tenue, à vide | 0 artefact ingéré |
| **G2a** | **Non tenue** (tel quel et fusion) | 0 artefact ingéré : rien à juger |
| **G3** | **Non tenue tel quel** ; tenue à vide par la fusion | 0 artefact ingéré, même avec un CPE |
| **G4, L1** | Tenues, à vide | 0 artefact ingéré |
| **L2** | **Tenue** | `pkg:npm/lodash@4.17.20` est ingéré (type `npm`) et trouve les 4 avis, tel quel et après la fusion |
| **D1** | **Tenue** | Ingéré (type `deb`, 0 CPE), rien de trouvé sans distro |
| **D2, D3** | **Tenues** | 57 identifiants, tous `debian:distro:debian:12` en correspondance directe. Résultat égal avec `distro=` dans le PURL ou avec `--distro debian:12`, tel quel et après la fusion, qui garde le qualificatif |
| **S1** | **Tenue** | Tel quel, 145 identifiants (`govulndb` et `nvd:cpe`) ; après la fusion, 62 (`govulndb` seul). Les 83 perdus sont exactement ceux que seul le CPE trouvait |

**Erratum : la cause des trois écarts.** Mes variantes G2 à G4 et L1 avaient gardé le type `file` du composant de Hermeto. Le décodeur CycloneDX de Syft 1.38.0 (celui de Grype 0.104.1) n'ingère pas un composant de type `file` : 0 artefact, quels que soient sa version, son PURL ou son CPE. Les zéros de G1 à G4 et L1 ne disent donc rien de l'effet du PURL ou du CPE. Le relevé d'ingestion, ajouté sur avis du conseiller, l'a montré.

**Ce qui est déjà acquis.**
- **Un composant generic de Hermeto n'est pas lu du tout par Grype.** Il porte le type `file`, et c'est le type qui l'exclut, avant même la question de la version. La fusion garde le type tel quel (`t := c.Type`) : dans le service, le même composant serait exclu de la même façon. C'est mesuré.
- **La fusion de la 07a coûte déjà des correspondances sur ce que le service scanne.** Sur la `stdlib` de go1.24.4, elle en fait perdre 83 sur 145, toutes trouvées par CPE. Cela explique l'écart « 145 par `grype dir:` contre 62 sur la plateforme » relevé par la 07d.
- **Pour un deb, il faut la distribution**, par `distro=` dans le PURL (qui passe la fusion) ou par `--distro`.
- **Un PURL typé suffit** là où l'écosystème existe (npm).

**Additif : prédictions du passage 2** (`scanner-cve.sh passage2`, journal `scanner-cve-passage-2`). Ce sont les mêmes composants, au type près (`library` au lieu de `file`). [scanner-cve-plages-2](resultats/scanner-cve-plages-2.log) donne les plages NVD de lodash par CPE : CVE-2020-28500, CVE-2021-23337, CVE-2025-13465 et CVE-2026-4800 contiennent 4.17.20.

| Cas | Composant (type `library`) | Tel quel | Par la fusion |
|---|---|---|---|
| **G1L** | forme de Hermeto (sans version) | aucun : ingéré sans version | aucun : écarté par la fusion |
| **G1La** | G1L, avec `--add-cpes-if-none` | aucun | aucun |
| **G2L** | `pkg:generic/zlib@1.2.11` | aucun : ni matcher, ni CPE | aucun |
| **G2La** | G2L, avec `--add-cpes-if-none` | CVE-2018-25032 et CVE-2022-37434 | les mêmes 2 |
| **G3L** | G2L avec le CPE `zlib:zlib:1.2.11` | CVE-2018-25032 et CVE-2022-37434 | **aucun** : la fusion perd le CPE |
| **G4L** | `pkg:github/madler/zlib@v1.2.11` | aucun | aucun |
| **L1L** | `pkg:generic/lodash@4.17.20` | aucun | aucun |
| **L1La** | L1L, avec `--add-cpes-if-none` | les 4 CVE de NVD | les mêmes 4 |

Le passage 2 compte 16 cas. Le passage 1 n'est pas rejoué : ses cas tenus restent tenus, et ses trois écarts sont expliqués par le type.

## Ce dont le scanner a besoin : verdicts du passage 2 et constat (12:58:34)

**Passage 2** ([scanner-cve-passage-2](resultats/scanner-cve-passage-2.log), de 12:57:38 à 12:57:58 UTC) : **16 cas, 0 écart, toutes tenues.** Chaque composant est ingéré (type `UnknownPackage`), sauf la forme de Hermeto après la fusion, qui l'écarte : ici, un 0 compte. Le dossier de travail est effacé, base comprise ([scanner-cve-effacer-1](resultats/scanner-cve-effacer-1.log), 12:58:08 UTC).

| Cas | Tel quel | Par la fusion |
|---|---|---|
| **G1L**, forme de Hermeto sans version | aucun (ingéré, version vide) | aucun (écarté) |
| **G1La**, avec `--add-cpes-if-none` | aucun | aucun |
| **G2L**, `pkg:generic/zlib@1.2.11` | aucun | aucun |
| **G2La**, avec `--add-cpes-if-none` | CVE-2018-25032, CVE-2022-37434 (`nvd:cpe`) | les mêmes |
| **G3L**, avec le CPE `zlib:zlib:1.2.11` | CVE-2018-25032, CVE-2022-37434 | **aucun** : le CPE est perdu |
| **G4L**, `pkg:github/madler/zlib@v1.2.11` | aucun | aucun |
| **L1L**, `pkg:generic/lodash@4.17.20` | aucun | aucun |
| **L1La**, avec `--add-cpes-if-none` | les 4 CVE de NVD | les mêmes |

**Constat : ce dont Grype 0.104.1 a besoin**, base du 27/11 :

| Ce que porte le composant | Ce que Grype trouve |
|---|---|
| Type `file` (la forme generic de Hermeto) | **rien** : le composant n'est pas lu |
| `pkg:generic`, sans version | rien, quel que soit le réglage |
| `pkg:generic` avec version, sans CPE | rien, sauf avec `--add-cpes-if-none`, qui génère un CPE depuis le nom et la version |
| un CPE (`nvd:cpe`) | les CVE de NVD pour ce produit, si le nom du fournisseur et du produit est le bon |
| un PURL typé d'un écosystème connu (`npm`, `golang`) | les avis de cet écosystème |
| un PURL `pkg:github` | rien |
| un deb | rien sans la distribution ; avec `distro=` dans le PURL ou `--distro`, les avis de Debian |

**Ce que cela veut dire pour la décision.**
- **L'objection « generic sans version, donc pas de CVE » est fondée, et elle va plus loin.** La forme de Hermeto n'est pas lue du tout, à cause de son type `file`. Ajouter une version ne suffirait pas. Il faudrait :
  - le type `library` et une version ;
  - puis un CPE juste, ou `--add-cpes-if-none` côté scanner ;
  - ou un PURL typé, quand l'artefact est en fait un paquet d'un écosystème (une archive npm, une jar).
- **Une part du manque est dans le scanner de la 07a, pas chez Hermeto.**
  - Aucun scan ne lit le SBOM de la fermeture.
  - La fusion perd les CPE. Elle coûte déjà 83 correspondances sur 145 à la `stdlib` de Go, et elle annulerait un CPE juste mis sur un generic.
  - `--add-cpes-if-none` rattrape les génériques versionnés, mais il génère des CPE depuis des noms : sur des noms ambigus, il produit des faux positifs et des oublis (non mesuré ici).
- **Pour le deb**, il faut que le SBOM porte la distribution (`distro=`), ou que le scanner passe `--distro`. Syft ne l'écrit pas sur un `.deb` isolé, et le scanner ne le passe pas.

**Réserves.**
- **Un seul produit par forme.** zlib et lodash, choisis dans la base. La génération de CPE dépend du nom : `zlib` et `lodash` sont des cas favorables.
- **Les 83 correspondances perdues** sur `stdlib` ne sont pas triées entre vraies et fausses : la NVD attribue à `golang:go` des CVE que `govulndb` range ailleurs ou écarte.
- **Grype 0.104.1 seul**, et la base d'un seul jour.
- **Aucun changement du service.** Ni `scanner.sh` ni la fusion ne sont touchés : ce sont des constats, pas des correctifs.

**Ce que cela ne décide pas.** Aucun candidat n'est choisi. La suite proposée est un tableau sur papier, que tranche le propriétaire. Il croiserait les candidats (Hermeto + contrôles, outils natifs, Nix, autres générateurs) avec les 11 types de Hermeto plus le deb, la licence, l'entretien, et le critère mesuré ici : type `library`, version, PURL typé ou CPE juste, distribution pour le deb. Il pourrait aussi décider de corriger la fusion de la 07a, à part.

## Ce dont le scanner a besoin : erratum et prédictions du passage 3 (13:01:53)

**Erratum, sur relecture du conseiller.** Trois phrases de la section précédente vont au-delà de ce qui est mesuré.
- **« 83 correspondances sur 145 perdues ».** Ce sont des identifiants, non dédoublonnés. Le tel quel mêle les `GO-…` de `govulndb` et les `CVE-…` de NVD, souvent pour la même faille. Le vrai coût reste à mesurer, en retirant les alias des correspondances gardées. « Cela explique 145 contre 62 » devient « mêmes comptes, compatibles avec ». La comparaison de la 07d portait sur d'autres jours de base.
- **« Pour le deb, il faut la distribution ».** Ce n'est mesuré que pour un paquet dont le nom binaire égale le nom source (`curl`). Pour un paquet de bibliothèque comme `libcurl4`, issu de `curl`, `upstream=` n'est pas mesuré.
- **`--add-cpes-if-none` « rattrape ».** Ce n'est mesuré que sur des génériques. Son effet après la fusion, sur ce que le service scanne, n'est pas mesuré.

Deux précisions de forme s'y ajoutent :
- les dépendances de la fermeture atteignent tout de même Grype par Syft sur l'image et les sources (chi est trouvé en service) : ce qui échappe au scan, c'est ce que Syft ne voit pas ;
- le constat sur le type `file` porte sur la sortie CycloneDX de Hermeto.

**Prédictions du passage 3** (`scanner-cve.sh passage3`, journal `scanner-cve-passage-3`). La base est la même (manifeste `9026f342…`), tirée une seconde fois par `preparer`, puis effacée. Le cadre est celui de l'accord « Oui, lance la mesure ».

| Cas | Prédiction |
|---|---|
| **S1** | Mêmes comptes qu'au passage 1 : 145 tel quel, 62 par la fusion. Les 62 gardés sont journalisés. Une partie des 83 perdus sont des alias des gardés (`relatedVulnerabilities`) ; il en reste au moins un sans alias gardé, donc une vraie perte. Tous les perdus sans alias gardé ont été trouvés par CPE |
| **S1a** | La fusion, plus `--add-cpes-if-none`, redonne les 145 du tel quel |
| **T1a** | La fusion, plus `--add-cpes-if-none`, redonne les 5 du témoin |
| **D4** | `libcurl4@7.88.1-10` avec `distro=debian-12`, sans `upstream=` : aucun, tel quel comme par la fusion |
| **D5** | Le même, avec `upstream=curl` : les 57 de D2 (`curl`), en correspondance indirecte (`exact-indirect-match`), tel quel comme par la fusion |

## Ce dont le scanner a besoin : verdicts du passage 3 et constat révisé (13:06:18)

**Préparation 2** ([scanner-cve-preparer-2](resultats/scanner-cve-preparer-2.log), à partir de 13:02:03 UTC) : 9 cas, 0 écart. Ce sont les mêmes binaires, le même `scan-outil` et la même base (`9026f342…`, couche `b1f98648…`), importée en 191 s (3 483 Mo).

**Passage 3** ([scanner-cve-passage-3](resultats/scanner-cve-passage-3.log), de 13:05:27 à 13:05:43 UTC) : **6 cas, 1 écart.** La base est effacée ensuite ([scanner-cve-effacer-2](resultats/scanner-cve-effacer-2.log)).

| Cas | Verdict | Mesure |
|---|---|---|
| **S1** | **Tenue** | Les comptes sont les mêmes : 145 tel quel, 62 par la fusion, tous `GO-…`, journalisés. Sur les 83 identifiants perdus, **61 sont des alias** des correspondances gardées. **22 restent sans alias gardé**, tous trouvés par CPE seulement : CVE-2025-4674, CVE-2025-61731, CVE-2025-61732, CVE-2026-27140, … (liste au journal) |
| **S1a** | **Non tenue** | La fusion, plus `--add-cpes-if-none`, donne **62** et non 145. L'option ne régénère pas le CPE `golang:go` de la `stdlib` |
| **T1a** | **Tenue** | La fusion, plus `--add-cpes-if-none`, redonne les 5 du témoin |
| **D4** | **Tenue** | `libcurl4`, avec `distro=` mais sans `upstream=` : aucun, tel quel comme par la fusion |
| **D5** | **Tenue** | Avec `upstream=curl` : les 57 de `curl`, en correspondance indirecte, tel quel comme par la fusion |

**Constat révisé**, qui remplace les phrases corrigées par l'erratum :
- **La fusion de la 07a perd 22 vulnérabilités sur la `stdlib` de go1.24.4.** Ce sont les CVE que seul le CPE trouve, sans alias parmi les `GO-…` gardés. Les 61 autres identifiants perdus sont des doublons. Ces 22 ne sont pas triées entre vraies et fausses : la NVD peut attribuer à `golang:go` ce que `govulndb` range ailleurs ou n'a pas encore.
- **`--add-cpes-if-none` ne corrige pas la fusion.** Il génère un CPE pour un generic versionné (`zlib`, `lodash`), mais pas le `golang:go` de la `stdlib`. La correction serait que la fusion garde les CPE. Elle n'est pas faite : c'est un constat sur la 07a.
- **Pour un deb, il faut la distribution, et le nom du paquet source quand il diffère du binaire.** Les deux passent la fusion, dans le PURL (`distro=`, `upstream=`). Sans `upstream=`, `libcurl4` n'a aucune correspondance, alors qu'il porte les 57 failles de `curl`. Ce que Syft écrit sur les paquets deb d'une image (base dpkg) n'est pas mesuré ici ; sur un `.deb` isolé, il n'écrivait ni distribution ni espace de noms (07a, 12/11).
- **Le reste du constat du passage 2 tient** :
  - la forme generic CycloneDX de Hermeto (type `file`) n'est pas lue ;
  - `pkg:generic` sans version n'est jamais jugé ;
  - un PURL typé suffit (npm, golang) ;
  - un CPE fourni est perdu par la fusion (G3L).

**Erratum du constat révisé (13:08:55)**, sur relecture du conseiller :
- **« Perd 22 vulnérabilités ».** Ce qui est mesuré, ce sont 22 CVE trouvées par CPE seulement, sans équivalent parmi les `GO-…` gardés, et **non triées**. Certaines peuvent viser la chaîne d'outils (`cmd/go`) plutôt qu'un binaire compilé ; c'est non vérifié. La perte réelle de vulnérabilités n'est donc pas mesurée. Ce qui est mesuré : la fusion annule un CPE fourni (G3L), et retire les correspondances que seul un CPE apportait.
- **Un « défaut » de la 07a ?** Aucun choix d'écarter les CPE n'est consigné (`git grep -i cpe` sur la principale : README et résultats de la 07a, `outil/main.go`, `sbom_merge.py`, `docs/`). Seule une ligne du README de la 07a cite des correspondances `nvd:cpe`, mesurées sur l'hôte. La perte est donc non consignée ; rien ne dit si elle est voulue.
- **S1a et T1a disent moins que le tableau.** S1a mesure 62 après la fusion avec l'option. « Elle ne régénère pas le CPE `golang:go` » est une déduction, pas une lecture. T1a ne dit rien de l'option : tel quel, les CPE de chi n'ajoutaient déjà rien aux 5.
- **Réserve ajoutée** : la sortie SPDX de Hermeto, si elle existe, n'est pas mesurée.

**Cadre du tableau à venir.** D'après ces mesures, « le bon SBOM » (type `library`, version, PURL typé ou CPE juste, `distro=` et `upstream=` pour le deb) s'obtient en réécrivant les composants autour de n'importe quel téléchargeur. Ce critère ne départage donc pas les candidats à lui seul : la licence, la couverture de deb et de rpm, et l'entretien les départagent. *(Révisé le 27/11 : la prise en charge de deb et de rpm est celle de la 05 et de la 06, qui comptent pour le propriétaire ; voir « Décision du propriétaire : les chaînes de la 05 et de la 06 comptent ».)*

## Tableau des candidats, sur papier (14:38:38)

**Demande** : « continue », après l'annonce du tableau. C'est un relevé sur papier, sans mesure neuve : rien d'installé, rien dans le cluster ni dans Zot, rien sur la principale.

**Relevé** : [tableau-releve.sh](tableau-releve.sh), journal [tableau-releve-2](resultats/tableau-releve-2.log), de 14:37:01 à 14:37:10 UTC. Il lit :
- la copie contrôlée de Hermeto 0.64.0 et son corpus ;
- les tâches de la principale ;
- les flakes B15 et B18 de la branche `claude/nix-flake-s3-cache-b7dd5c` ;
- des métadonnées publiques du dépôt amont, par `gh` : numéro, titre, état, dates, plages de versions.

Le journal 1 (14:34:24 à 14:34:33 UTC) est la même lecture, sans les compléments de la section 5. Le journal 3, [tableau-releve-3](resultats/tableau-releve-3.log) (14:41:34 à 14:41:42 UTC), ajoute la section 6 après relecture du conseiller ; les cases corrigées par l'erratum plus bas le citent.

**Le tableau ne recommande rien.** Le propriétaire le tranche, et choisit les cases « non vérifié » à vérifier.

**Sources des cases** :
- **M** : mesuré dans ce dépôt (section ou journal cité) ;
- **C** : lu au code de Hermeto 0.64.0 ;
- **P** : lu sur la principale (tâches signées, porte), journal 3 ;
- **X** : lu dans nixpkgs `0dc498bf`, la révision de B18 (journaux nix-releve 1 et 2, section « Colonne Nix, à sec : verdicts ») ;
- **A** : lu amont, dans le journal ci-dessus ;
- **L** : source de l'outil natif lue sur le poste, à la version dite (journaux natifs-releve 1 à 6, section « Natifs sur les mêmes critères et la même grille : verdicts et chiffrage ») ;
- **T** : mesuré le 30/11 sur les essais du propriétaire (`~/test2`, Traefik `8fcaa7cd`, nixpkgs `9de57ddb`), hors de ce dépôt (journaux test2-releve 1 et 2, témoins dans `test2-temoins/`, section « Essais du propriétaire (test2) » plus bas) *(lettre ajoutée le 30/11)* ;
- **K** : lu le 30/11 dans nixpkgs `9de57ddb`, ou dans la source amont d'un générateur à l'étiquette dite (journaux cdx-types-releve 1 à 4, section « CycloneDX et Nix pour les types sans témoin, à sec : verdicts » plus bas). Une case K dit « lu », jamais « marche » *(lettre ajoutée le 30/11)* ;
- **N** : non vérifié.

**Deux sens de « rpm » et de « deb »**. Le propriétaire dira lequel il demande (« il faut deb, rpm ») :
- **image** : des paquets de distribution préchargés, puis installés hors réseau dans une image. C'est l'usage du backend `rpm` de Hermeto, avec son verrou `rpms.lock.yaml` (C). Sur la principale, c'est aussi celui des racines de construction de la 05 et de la 06 (voir la décision du 27/11 plus bas).
- **construction** : les dépendances de construction d'un paquet. C'est ce que font la 05 (mock hermétique, `buildroot_lock.json`) et la 06 (sbuild, instantané daté de `snapshot.debian.org`, fermeture depuis le `.buildinfo`).

### Prise en charge, par type

Les colonnes :
- **Sur la principale** : les tâches signées qui y existent (P). Leur déploiement n'est pas relu ici ; « — » : aucune tâche relevée.
- **Hermeto** : la version 0.64.0, celle du service. Ses critères a à d, et ceux de Nix à la même échelle, sont au côte-à-côte de « Hermeto aux mêmes critères, à sec : verdicts ».
- **Nos lecteurs** : `fermer.py` et `verrous/`, mesurés les 25 et 26/11 (bilan du 25/11 et « Images officielles jetables »). Ils ne sont plus étendus : c'est ce que le critère du propriétaire écarte (« réécrire hermeto »).
- **Natifs** : l'outil de l'écosystème fait lui-même le prefetch, puis le SBOM est réécrit.
- **Nix** : les constructeurs de nixpkgs.

| Type | Sur la principale | Hermeto | Nos lecteurs | Natifs | Nix |
|---|---|---|---|---|---|
| `gomod` | Hermeto, type `gomod` : tâche signée `prefetch-gomod` de la 08, nommée par la porte (P) | oui (C) | SBOM, fichiers, hors réseau, altération refusée (M) | `go mod download`, la commande de Hermeto : a oui ; b en partie, contrôle tiers (sum.golang.org pour un module absent de `go.sum`) ; c en partie (`GOTOOLCHAIN=auto`) ; d N (L, Go 1.26.0) | `buildGoModule` : sample-app construite (M : B15, `resultats/b15.md`, et B18, commit `e1e75f7e`, sur la branche Nix). Une seule empreinte (`vendorHash`) ; avec `proxyVendor`, cache de téléchargement servi en `GOPROXY=file://` (X). *Ajout du 30/11* : sur Traefik, avec `proxyVendor`, les mêmes modules que Hermeto, octet pour octet (T) |
| `npm` | Hermeto, type `npm` : tâche signée `prefetch-gomod` v2 de la 06, types `gomod` et `npm` seuls, verrou npm contrôlé avant Hermeto (P) | oui (C) | idem (M) | `npm ci --ignore-scripts` : a oui ; b en partie, silencieux (sans `integrity`, aucun contrôle) ; c en partie (`.npmrc` du projet, dépendances git préparées par `npm install`) ; d non, cache `_cacache` (L, npm 10.9.4) | `buildNpmPackage` et `importNpmLock` : web construit (M, B15 et B18). `importNpmLock` : une empreinte par paquet (`integrity`) ; une dépendance git n'est fixée que par son commit (X) |
| `pnpm` | — | oui (C) | SBOM ; hors réseau 1 sur 2 ; sans `trustLockfile`, pnpm interroge le registre ; un paquet optionnel changé est omis en silence (M) | `pnpm fetch --ignore-scripts` : a oui ; b contrôle si l'empreinte est là (M), sinon N ; c non sauf `--ignore-pnpmfile` (L, pnpm 11.0.9) | `fetchPnpmDeps` : `pnpm install --frozen-lockfile --ignore-scripts`, une seule empreinte (X) |
| `yarn` | — | oui, 1 et 2+ (C) | 2+ : SBOM, hors réseau 1, altération refusée par yarn. 1 : SBOM, rejeu 2 sur 2, altération refusée (M) | N : outils absents ; yarn 1 refuse un contenu changé (M, 1.22.22) | 1 : `fetchYarnDeps`, une seule empreinte, contrôle par paquet à l'intérieur (avertissement seul si l'empreinte manque). 2+ : `yarn-berry-fetcher` 1.3.2, outil hors de nixpkgs, une seule empreinte, et un fichier `missingHashes` fourni par la recette (X). *Ajout du 30/11* : la source de l'outil est hors de nixpkgs, mais il y est empaqueté ; sur Traefik (yarn 4), `fetchYarnBerryDeps` mesuré, dont 45 empreintes prises au premier téléchargement (T) |
| `cargo` | — | oui (C) | SBOM, fichiers, hors réseau 2, altération refusée (M) | N : cargo 1.99.1 sans source ; témoin H4 (M) | `importCargoLock` : une empreinte par crate, lue dans `Cargo.lock`. `fetchCargoVendor` : une seule (X) |
| `pip` | — | oui (C) | SBOM ; hors réseau 1, par des roues, pas les mêmes fichiers ; altération refusée (M) | `pip download --require-hashes --no-deps` : a oui ; b oui ; c non : backends des sdists lancés, dépendances de construction sans empreinte (L, pip 26.0.1) | **non** : aucun lecteur de verrou dans les aides lues (X) |
| `x-uv` | — | oui, expérimental (préfixe `x-`, C) | SBOM ; dépendances hors réseau 2 sur 2, projet entier 1 sur 2 (M) | N : absent ; uv refuse une roue changée (M, 0.13.10) | **non** : idem ; uv2nix est hors de nixpkgs (X) |
| `bundler` | — | oui ; un gem sans empreinte : il avertit et continue (C) | SBOM ; hors réseau 2 sur 2 ; bundler continue avec sa propre version (M, Q2) | `bundle cache --all --no-install` : a en partie (`Gemfile` évalué) ; b N (dans les lignes lues, le contrôle du fichier est posé à l'installation, que `--no-install` saute) ; c non (L, bundler 2.5.22) | `bundlerEnv` : exige un `gemset.nix`, conversion du verrou (X) |
| `x-maven` | — | oui, expérimental (préfixe `x-`, C) | SBOM d'un scénario ; verrou seul : échec, 372 `.pom` hors verrou ; plugins non verrouillés (M) | a non : pas de verrou ; jar changé embarqué sans `trustedChecksums` (M, 3.9.16) ; outil absent | `buildMavenPackage` : une seule empreinte (`mvnHash`) ; par défaut (`buildOffline ? false`), `mvn package` tourne dans la dérivation qui télécharge (X) |
| `generic` | — | URL et empreinte, ou attributs Maven (C) | N | aucun outil natif : un téléchargeur à écrire | `fetchurl` : une empreinte par adresse (X) |
| rpm, image | images de construction : pipeline `builder-rpm` de la 05, tâches signées `prefetch-racine-rpm` et `construire-racine-rpm` (`dnf --installroot` hors ligne) ; exécution non relue ; 0 mention de SBOM (P) | oui, backend `rpm` (C) ; ses 9 scénarios du corpus sont exclus du banc | hors du banc | c'est la 05, pour les racines | N |
| rpm, construction | 05, mock hermétique : tâches signées `prefetch-rpm` et `construire-rpm` ; la porte ne nomme pas `prefetch-rpm` (P). Brique CLOSE le 24/11 avec réserves | autre usage | — | c'est la 05 | N |
| deb, image | images de construction : pipelines `builder-sbuild` de la 06 et de la 07d, tâches signées `prefetch-deb` et `construire-builder` (apt et mmdebstrap hors ligne) ; exécution non relue ; 0 mention de SBOM (P) | **non** (C) : aucun backend ; aucun fichier des backends ne nomme `dpkg`, `apt-get` ou `debian`. Demande ouverte amont depuis le 12/03/2026 ([#1393](https://github.com/hermetoproject/hermeto/issues/1393), A) | hors du banc | c'est la 06, pour les racines | N |
| deb, construction | 06, sbuild, instantané daté, fermeture depuis le `.buildinfo` : tâches signées `prefetch-deb` et `construire-deb` ; la porte nomme `prefetch-deb` ; la même `prefetch-deb` que pour l'image, lancée par la pipeline `prefetch-deb-sample-app` (P) | autre usage | — | c'est la 06 | N |

*Ajout du 30/11* : la colonne Nix est relue à nixpkgs `9de57ddb` pour les neuf types sans témoin, avec les générateurs CycloneDX de chacun (K). Voir la section « CycloneDX et Nix pour les types sans témoin, à sec : verdicts ». *(Note déplacée par l'erratum de cette section : placée d'abord après la ligne `generic`, elle coupait le tableau avant ses quatre lignes deb et rpm.)*

### SBOM : la forme écrite par Hermeto, et ce que Grype en fait

Le corpus compte 66 SBOM attendus (oracle de `corpus.py`, journaux 2 et 3). Le juge est Grype 0.104.1, celui du service (passages du 27/11). Ces passages ont jugé des PURL nus, écrits à la main ; seule la forme generic a été recopiée d'un vrai `bom.json` de Hermeto.

| PURL | Composants | Dont sans version | Jugé par Grype |
|---|---|---|---|
| `pkg:golang` | 1972 | 1736, tous des paquets `?type=package` | Les 236 modules versionnés portent tous `type=module`, dont 65 avec `vcs_url` (journal 3). PURL nu de chi : oui (M) ; forme exacte de Hermeto : N. Paquets sans version : écartés par la fusion de la 07a (lu) ; tels quels, N |
| `pkg:npm` | 924 | 13 | 704 des 911 versionnés sont sans qualificatif, la forme jugée : oui, témoin lodash (M). Les 207 autres portent `checksum`, `repository_url`, `download_url` ou `vcs_url` (journal 3) : N |
| `pkg:cargo`, `pkg:pypi`, `pkg:gem`, `pkg:maven` | 528, 73, 161, 638 | 0, 5, 1, 0 | forme lue ; jugement N. *Ajout du 30/11 (témoin Grype, GR2)* : sur les SBOM attendus de `cargo_e2e`, `pip_e2e_wheels`, `bundler_e2e_ruby33` et `maven_e2e`, Grype 0.104.1 lit ces PURL qualifiés et trouve des correspondances ; les PURL npm qualifiés restent N (yarn 1 : 0 correspondance des deux côtés) |
| `pkg:rpm` | 284 | 0 | N. Aucun `distro=` ni `upstream=` : seulement `arch`, `checksum`, `epoch` et `repository_id`. La 07a a mesuré qu'un rpm Rocky sans distribution n'a aucune correspondance (Syft, rpm isolé). Cette forme-ci n'est pas mesurée |
| `pkg:generic` | 5 | 5 | **non lu** : type `file` (M). L'artefact par URL n'a pas de champ de version, et le modèle refuse tout champ non prévu (`extra="forbid"`, C). Seul un artefact à attributs Maven donne un `pkg:maven` versionné, de type `library` (C) ; jugement N |
| deb | — | — | aucune forme chez Hermeto. Il faut `distro=`, et `upstream=` quand le paquet source diffère du binaire (M) |

- **SPDX** : l'option `--sbom-output-type spdx` existe (C). Elle n'est pas mesurée.
- **Pour toutes les colonnes** : la fusion de la 07a perd les CPE (M), et aucun scan ne lit le SBOM de la fermeture (lu). La réécriture du SBOM serait la même brique autour de chaque candidat.
- **Le générateur en service, Syft 1.38.0**, a des limites mesurées (bilan du 25/11) :
  - il est instable sur yarn 2+ ;
  - il manque 31 paquets sur Traefik ;
  - il écarte par défaut les dépendances de développement (npm, composer) ;
  - il lance `go list` si `go` est dans le `PATH`.

  C'est une brique de la couche de réécriture, pas un candidat.

### Lignes transversales

| | Hermeto + contrôles | Nos lecteurs | Natifs | Nix |
|---|---|---|---|---|
| Licence | GPL-3.0-only (C) ; « stewarded by Red Hat, Inc. » (`SECURITY.md`, l. 33, C). Utiliser l'outil tel quel et distribuer un fork modifié n'engagent pas de la même façon ; aucune conclusion juridique ici | la nôtre | celle de chaque outil, utilisé tel quel (N) | nixpkgs : texte de la licence MIT (`COPYING`) ; Nix : LGPL-2.1+ d'après sa recette (X) |
| Pilotage amont | 5 versions du 09/09 au 26/11 (A). deb : demande ouverte (#1393) ; une PR de conception, [#1459](https://github.com/hermetoproject/hermeto/pull/1459), fermée le jour même sans fusion (A). generic : voir la PR 692 plus bas | nous seuls | chaque amont (N) | N |
| Code que nous porterions | les contrôles autour (celui du verrou npm avant Hermeto existe déjà, tâche de la 06) ; la réécriture du SBOM (generic, rpm) ; deb hors de Hermeto | un lecteur et un téléchargeur par écosystème : ce que le critère écarte | un adaptateur par écosystème (ADR 0007) : appel de l'outil, parade à la classe 4, réécriture du SBOM ; chiffré en pièces KT1 à KT7 (L, côte-à-côte à trois colonnes) | nixpkgs pour base ; au plus nos recettes pour les logiciels livrés (position provisoire du propriétaire, 27/11, relayée) ; couche SBOM non mesurée ; `pip` et `x-uv` : un lecteur à trouver hors de nixpkgs ou à écrire ; `bundler` : conversion vers `gemset.nix` (X) |
| Classe 3 : source hors verrou acceptée (avis classés d'après leur seul résumé) | gems sans empreinte acceptés, sans le noter au SBOM (M, bilan du 25/11, sur les gems). npm, pnpm, uv et bundler : avertissement seul si l'empreinte manque ; pip sans `--hash` : empreinte non exigée ; uv et pip notent l'absence au SBOM (`uv/main.py`, l. 188 à 197 ; `pip/main.py`, l. 295 à 306 ; C, voir le côte-à-côte). [GHSA-fwc7-5v7f-vgm4](https://github.com/hermetoproject/hermeto/security/advisories/GHSA-fwc7-5v7f-vgm4) : confusion de dépendances dans bundler avec un mandataire de registre, corrigée en 0.65.1 (A) | essais du téléchargeur (61 au 26/11) ; 121 refus neutralisés un à un, tous vus (M, 25/11) | npm : paquet sans `integrity`, ni contrôle ni message lus ; pip : dépendances de construction des sdists sans empreinte ; bundler : le contrôle n'est posé qu'à l'installation ; Go : module absent de `go.sum` contrôlé contre sum.golang.org (L) | `yarn` 1 : paquet sans empreinte accepté avec un avertissement ; `importCargoLock` : crate sans checksum refusée (X) |
| Classe 4 : code du projet exécuté au prefetch (avis classés d'après leur seul résumé) | il neutralise `.cargo/config.toml` et `.bundle/` (C). [GHSA-fx94-7jj8-99cw](https://github.com/hermetoproject/hermeto/security/advisories/GHSA-fx94-7jj8-99cw) : yarn lance les scripts de cycle de vie d'espaces de travail imbriqués, corrigé en 0.65.1 (A) | `python3` seul, 0 connexion, corpus entier sous strace (M) | témoin H4 incomplet : `cargo vendor` seul ne lance pas le faux `rustc` (M). Lu (L) : `Gemfile` et `gemspec` évalués (bundler) ; backends des sdists (pip) ; pnpmfile et `configDependencies` sauf `--ignore-pnpmfile`, et `packageManager` (pnpm) ; `.npmrc` du projet et dépendances git préparées par `npm install` (npm) ; `GOTOOLCHAIN=auto` (Go) | Maven, par défaut, construit le projet au prefetch ; pnpm : `--ignore-scripts`, configuration du projet non lue ; Go : les crochets de la recette entrent dans la dérivation des modules (X) |
| Fermeture consommable par les chaînes en service (ligne ajoutée le 27/11) : Go en proxy fichier (08, 04, 10) ou en cache de modules (05, 06), npm à plat (étapes d'assemblage de deb et de rpm, `licences.py`) | c'est la référence : ces chaînes lisent l'arborescence de Hermeto (P, carte de bascule) | Go et npm : mêmes résultats que Hermeto chez ces consommateurs (M, T7, T11 à T14) | Go : même dossier que Hermeto, consommation N (témoin à proposer, comme pour Nix) ; npm : cache `_cacache`, à assembler à plat (L) | Go avec `proxyVendor` : forme du dossier du proxy fichier (08), seule lue ; cache de modules (05, 06), publication dans Zot, porte (`prefetch-gomod`), pod : N ; npm : à assembler à plat (X). *Ajout du 30/11* : sur Traefik, les `.zip`, `.ziphash` et `.mod` de la sortie `proxyVendor` sont identiques au `cache/download` de Hermeto, de même que ses 410 `.info` (Hermeto en a 411) ; la consommation par la 05 et la 06 reste N (T7, T13 non lancés) (T) |

### Objections du propriétaire à Hermeto : ce qui est établi

- **« redhat a la licence »** : la licence est GPL-3.0-only et le projet se dit sous l'intendance de Red Hat (C). Ce sont les faits relevés ; le poids de l'objection revient au propriétaire.
- **« il ne gère pas deb »** : vérifié en 0.64.0 (C). La demande amont est ouverte depuis le 12/03/2026 (A).
- **« on ne peut pas ajouter de version à généric »** : vérifié (C). L'artefact par URL n'a que `filename`, `checksum` et `download_url` (plus `auth` en v2), et refuse tout autre champ.
- **« les outils ne savent pas remonter les CVE »** : mesuré pour Grype 0.104.1 (M). C'est le type `file` qui exclut le composant, avant même la question de la version.
- **« le mainteneurs ont refusés une ancienne pr »** : une candidate, non établie (ci-dessous).

### Constat d'entretien : Hermeto 0.65.1

- **0.65.1** est sortie le 26/11 à 15:32:30 UTC. Elle corrige trois avis de gravité haute, publiés le même jour (A) :
  - bundler, à partir de 0.60.0 : GHSA-fwc7-5v7f-vgm4 ;
  - yarn, à partir de 0.51.0 : GHSA-fx94-7jj8-99cw ;
  - pnpm, à partir de 0.56.0 : [GHSA-xwf3-xg63-p59r](https://github.com/hermetoproject/hermeto/security/advisories/GHSA-xwf3-xg63-p59r), un lien `.npmrc` suivi hors de l'arbre.
- **Le service est en 0.64.0**, dans les trois plages. Sur la principale, Hermeto est appelé par deux tâches et un banc (journal 3) :
  - la tâche de la 08, en `gomod` seul (l. 67) ;
  - la tâche de la 06, en `gomod` et `npm`, qui refuse tout autre type (l. 94) ;
  - le banc F1 de la 03, `traefik.sh`, sur l'hôte, en `gomod` et `yarn` (l. 136).

  D'après cette lecture, aucune tâche n'appelle les trois backends visés ; ce n'est pas mesuré. Le banc F1, lui, a lancé le backend yarn de Hermeto 0.64.0 sur l'interface de Traefik (README de la 03, l. 176). Ce n'est pas le service, et la présence d'espaces de travail imbriqués dans cette interface n'est pas vérifiée.
- **Monter de version** est une décision du propriétaire, hors de cette évaluation. Rien n'est changé.

### La « PR refusée » : une candidate, pas établie

[PR 692](https://github.com/hermetoproject/hermeto/pull/692), « Proposal: Enhanced purls for generic artifacts » (A) :
- c'est une proposition de conception, en un seul fichier, ouverte le 21/10/2024 par un membre du projet ;
- elle a reçu 1 approbation et 85 revues commentées ;
- son auteur l'a fermée sans fusion le 18/08/2026.

En substance, le commentaire de fermeture dit ceci. L'auteur ne pense pas qu'elle sera fusionnée. Il ne veut plus ajouter de PURL typés au fetcher generic, et envisage même d'en retirer l'extension Maven. Pour lui, Hermeto n'écrit dans le PURL que ce qu'il sait d'un fichier téléchargé par URL.

**Écarts avec le dire du propriétaire** :
- c'est la proposition d'un mainteneur, fermée par lui-même, et non le refus d'une contribution extérieure ;
- elle prend des PURL typés en entrée, version comprise. Cela rejoint « on inscrit nous meme la version », sans être la même chose.

La recherche s'est limitée aux titres qui contiennent « generic » et à quelques recherches plein texte. **Statut : non vérifié.** Le propriétaire donnera le numéro ; sinon la phrase sera retirée avant toute poussée.

### Ce que le propriétaire tranche

- **Le sens de deb et de rpm** : image, construction, ou les deux. *(Tranché le 27/11 : « Image et construction », puis « Oui, elles comptent » pour les chaînes de la 05 et de la 06 ; voir les deux décisions plus bas.)*
- **Les cases à vérifier** : celles de Natifs, celles de Nix, ou les jugements non mesurés des formes exactes de Hermeto (cargo, pypi, gem, maven, rpm, et les PURL qualifiés de npm et de golang).
- **Le numéro de la PR**, ou le retrait de la phrase.

Rien n'est lancé avant sa réponse.

### Erratum du tableau (14:43:10), sur relecture du conseiller

Le tableau ci-dessus est corrigé en place. La première version est au commit `b0337ae9`. Rien n'est mesuré de neuf : la section 6 du relevé (journal 3) lit seulement le corpus et la principale.

- **« Jugé par Grype : oui (M) » pour npm et golang était trop large.** Les passages n'ont jugé que des PURL nus.
  - Les 236 modules Go de Hermeto portent tous `type=module`.
  - 207 des 911 PURL npm versionnés portent des qualificatifs.
  - Pour ces formes exactes, le jugement est N.
- **rpm** : « même manque probable » était une supposition. Elle est retirée.
- **Colonne « En service »** : ses cases n'avaient pas de source pour la 05 et la 06. Elle devient « Sur la principale », sourcée par les tâches signées et par la porte (lettre P).
- **Constat 0.65.1** : le banc F1 de la 03 (`traefik.sh`, gomod et yarn, Hermeto 0.64.0, sur l'hôte) avait échappé au relevé. Il est ajouté. Le classement des avis en classes 3 et 4 vient de leur seul résumé.
- **Compte du corpus** : 66 est cité d'après le journal, sans arithmétique. Il y a 67 fichiers `bom.json` sous les tests, et le rapprochement avec ce compte n'est pas fait.

## Décision du propriétaire : deb et rpm, image et construction (14:54:42)

**Décision** : « Image et construction ». C'est le libellé proposé, choisi en réponse à la question « Pour « deb, rpm », parlez-vous de paquets installés dans une image, de construction, ou des deux ? ». Les quatre lignes rpm et deb du tableau comptent donc. Le cadre du 25/11 (« rpm et deb sont hors périmètre ») est révisé par cette exigence.

**Relevé**, en lecture seule sur la principale (`e4140eb4`), par le mode `paquets` du script :
- [tableau-releve-5](resultats/tableau-releve-5.log), à 14:51:37 UTC ;
- [tableau-releve-6](resultats/tableau-releve-6.log), à 14:53:31 UTC ;
- le journal [4](resultats/tableau-releve-4.log) (14:51:03 UTC) reste. Deux de ses sondes sont ratées : les paramètres sortent vides (indentation mal lue), et la liste des appelants est coupée avant ceux de la 06.

**Erreur corrigée dans le tableau.** J'avais écrit « — » sur la principale pour rpm et deb en image. Or des tâches signées y installent déjà des paquets hors ligne dans des images, celles de construction (P) :
- **deb** : les pipelines `builder-sbuild` de la 06 et de la 07d.
  - `prefetch-deb` télécharge depuis un instantané daté : l'InRelease est fixé par son sha256, et chaque paquet d'une liste par le sien.
  - `construire-builder` installe hors ligne par apt, puis mmdebstrap écrit l'image.
- **rpm** : la pipeline `builder-rpm` de la 05.
  - `prefetch-racine-rpm` vérifie `repomd.xml` par son sha256 et sa signature (gpgv), puis chaque rpm (`rpm -K`).
  - `construire-racine-rpm` installe hors ligne par `dnf --installroot`.

La même tâche `prefetch-deb` sert aussi la construction. La pipeline `prefetch-deb-sample-app` de la 06 la lance sur les dépendances de construction du deb de sample-app, avec une liste tirée de `poc/packaging/verrou-deb.txt` (en-tête lu).

**Bornes de ce relevé** :
- ce sont des images de construction : les appelants relevés sont trois pipelines de builder, aucune image livrée ;
- ce sont des tâches signées, dont l'exécution n'est pas relue ici ;
- ces quatre tâches ne mentionnent ni SBOM, ni CycloneDX, ni SPDX, ni PURL (0 mention) ;
- la porte nomme `prefetch-deb`, pas `prefetch-racine-rpm` (journal 3) ;
- `paquets.txt` (199 paquets) donne le nom, la version, l'architecture, le sha256, la taille et le chemin, mais pas le paquet source. `upstream=` ne s'écrit donc pas depuis cette liste seule ;
- qui produit les listes n'est pas lu (N). `bootstrap-liste.txt` (10 rpm : dépôt, fichier, sha256) est nommée par `m1b-builders.sh` ; `paquets.txt`, par `prefetch-deb.yaml` et des scripts de la 06 et de la 07d. C'est une part du code à porter, quel que soit le candidat ;
- rien ne compare ces chaînes au backend rpm de Hermeto.

**Ce qui revient au propriétaire.** Ces chaînes de la 05 et de la 06 comptent-elles pour la couverture de deb et de rpm, ou le remplaçant doit-il la porter lui-même ? Restent aussi les cases à vérifier et le numéro de la PR. *(Tranché : voir la décision suivante.)*

## Décision du propriétaire : les chaînes de la 05 et de la 06 comptent (15:03:58)

**Décision** : « Oui, elles comptent ». C'est le libellé proposé, choisi en réponse à la question « Les chaînes de la 05 et de la 06 comptent-elles pour la couverture de deb et rpm ? ».

**Portée : la prise en charge.** Le remplaçant de Hermeto n'a pas à porter deb et rpm, ni en image ni en construction. L'exigence avait deux moitiés : « en prise en charge et savoir générer les bons sbom ». Seule la première est tranchée. Sur ces quatre lignes, la seconde reste ouverte :
- les quatre tâches de racine ne mentionnent pas le SBOM ;
- `paquets.txt` ne porte pas le paquet source ;
- le producteur des listes n'est pas lu ;
- leur exécution n'est pas relue ;
- elles ne font que des images de construction.

La phrase du cadre du tableau, « la licence, la couverture de deb et de rpm, et l'entretien les départagent », est annotée comme révisée.

**Contrainte ajoutée au tableau.** Les chaînes qui comptent consomment elles-mêmes une fermeture de langage :
- la 06 appelle Hermeto, en `gomod` et `npm` (journal 3) ;
- ses étapes et celles de la 05 lisent Go en cache de modules et npm à plat (carte de bascule).

Tout candidat doit donc livrer une fermeture que ces chaînes consomment, ou payer leur adaptation. C'est mesuré pour nos lecteurs (T7, T11 à T14). Pour Natifs et Nix, c'est N. La ligne est ajoutée aux transversales.

**Suite proposée au propriétaire** (rien n'est lancé avant sa réponse) :
- **Nix, à sec** : lire nixpkgs, en lecture seule, à la révision épinglée par le `flake.lock` de B18, pour les types de langage du tableau. Ce que vaut un « oui », fixé avant toute lecture :
  - le verrou du projet est lu tel quel ; une conversion préalable vers un format Nix compte comme du code à porter ;
  - chaque dépendance a son empreinte ;
  - rien du projet n'est exécuté au prefetch (classe 4) ;
  - la fermeture est consommable par la 05 et la 06, ou le coût de l'adaptation est nommé ;
  - chaque case dit « oui », « non » ou N, avec la source lue. Aucune case de mémoire.
- **Formes exactes de Hermeto** : juger par Grype ses PURL de cargo, pypi, gem, maven et rpm, et ses PURL qualifiés de npm et golang. Il faudrait tirer la base une troisième fois, ce qui demande un accord. Cela chiffre la réécriture du SBOM, sans départager les candidats.

**La PR refusée.** Le numéro n'a pas été donné. Le défaut consigné tient : la phrase sera retirée avant toute poussée.

## Colonne Nix, à sec : relevé et prédictions (15:09:06)

**Accord** : « Nix, à sec ».

**Source** : nixpkgs épinglé par le `flake.lock` de B18 (branche `claude/nix-flake-s3-cache-b7dd5c`) :
- révision `0dc498bfe49baeb18b0f9891e800b53bb2603193`, branche `nixos-26.05` ;
- narHash `sha256-s/0jq8us…`.

Le chemin que donne ce narHash, `/nix/store/s9ai2k29jw25mk3xnbvl0j233ybc9rrm-source`, est déjà dans le store du poste (`.version` : 26.05), relevé à 15:08 UTC.

**Comment la lecture se fait** : hors réseau, sans évaluation Nix (aucun `nix eval` ni `nix build`), en lisant seulement les fichiers. Le script la journalise, et son intégrité est contrôlée d'abord (`nix-store --verify-path` et narHash comparé au `flake.lock`).

**Critères** (fixés dans la section précédente, avant toute lecture) :
- **a** : le verrou du projet est lu tel quel ; une conversion préalable vers un format Nix compte comme du code à porter ;
- **b** : chaque dépendance a son empreinte. Une empreinte unique sur toute la fermeture (dérivation à sortie fixe) ne compte pas ;
- **c** : rien du projet n'est exécuté au prefetch ;
- **d** : la fermeture est consommable par la 05 et la 06. Cela ne vaut que pour Go (cache de modules, ou proxy fichier pour la 08) et npm (à plat) : ce sont les seuls types que ces chaînes consomment.

**Prédictions**, écrites de mémoire **avant** la lecture. Ce ne sont pas des cases du tableau : seule la lecture remplira la colonne.

| Type | Outil attendu dans nixpkgs | a | b | c | d | Confiance |
|---|---|---|---|---|---|---|
| `gomod` | `buildGoModule` | oui | non : un `vendorHash` unique ; `go.sum` contrôlé par go à l'intérieur | oui pour go lui-même ; les crochets de la recette peuvent passer dans la dérivation des modules | oui avec `proxyVendor` (cache de téléchargement) ; non sans (`vendor/`) | moyenne |
| `npm` | `importNpmLock` ; `fetchNpmDeps` | oui | `importNpmLock` : oui, une par paquet ; `fetchNpmDeps` : non, empreinte unique | oui : `importNpmLock` est du Nix pur, et `prefetch-npm-deps` lit le verrou sans le projet | non sans adaptation : des chemins du store, pas le « à plat » de Hermeto | moyenne |
| `pnpm` | `pnpm.fetchDeps` | oui | non : empreinte unique | non garanti : pnpm tourne dans le projet et lit sa configuration | — | basse |
| `yarn` 1 | `fetchYarnDeps` | oui | non : empreinte unique | oui | — | moyenne |
| `yarn` 2+ | un récupérateur dédié à berry | oui | non garanti | N | — | basse |
| `cargo` | `importCargoLock` ; `fetchCargoVendor` | oui | `importCargoLock` : oui ; `fetchCargoVendor` : non | oui | — | moyenne |
| `pip` | aucun lecteur de `requirements.txt` épinglé : les paquets viennent de l'ensemble de nixpkgs | **non** | — | — | — | moyenne |
| `x-uv` | aucun lecteur de `uv.lock` dans nixpkgs (uv2nix est hors de nixpkgs) | **non** | — | — | — | moyenne |
| `bundler` | `bundlerEnv`, avec un `gemset.nix` produit par bundix | **non** : conversion | oui, dans `gemset.nix` | oui | — | moyenne |
| `x-maven` | `maven.buildMavenPackage` (`mvnHash`) | pas de verrou : le `pom.xml` | non : empreinte unique | **non** : Maven lance les plugins du projet | — | moyenne |
| `generic` | `fetchurl` | sans objet : la recette liste les adresses | oui | oui | — | haute |

**Ajouts lus au passage**, sans prédiction de case :
- la licence de nixpkgs (`COPYING`), et celle de Nix d'après sa recette ;
- la présence dans nixpkgs de générateurs de SBOM pour Nix (sbomnix, bombon), notée « présent » ou « absent » seulement.

## Colonne Nix, à sec : verdicts (15:14:10)

**Lecture** : [nix-releve.sh](nix-releve.sh), hors réseau, sans évaluation :
- [nix-releve-1](resultats/nix-releve-1.log), de 15:10:10 à 15:10:18 UTC : lignes clés par type ;
- [nix-releve-2](resultats/nix-releve-2.log), de 15:11:11 à 15:11:15 UTC : passages entiers aux lignes repérées (mode `extraits`).

**Intégrité**, contrôlée en tête des deux journaux : `nix-store --verify-path` rend 0, et le narHash du store est égal à celui du `flake.lock` de B18.

**Sources citées** : les numéros de ligne renvoient aux fichiers de nixpkgs `0dc498bf`. Dans le tableau, ces cases portent la lettre **X**. *(Le critère b est relu plus bas, à une échelle commune avec Hermeto : voir le côte-à-côte.)*

| Type | Lu dans nixpkgs | a | b | c | d | Verdict |
|---|---|---|---|---|---|---|
| `gomod` | `buildGoModule` (`go/module.nix`) | oui : `go mod download` ou `go mod vendor` sur le `go.mod` du projet (l. 157, 164) | **non** : une seule empreinte, `outputHash = vendorHash` (l. 200 à 204) | les crochets de la recette (`postPatch`, `preBuild`…) entrent dans la dérivation des modules (l. 108 à 116). Ce que go exécute lui-même ne se lit pas ici : N | avec `proxyVendor`, la sortie est `pkg/mod/cache/download` sans `sumdb` (l. 181 et 182), servie par `GOPROXY=file://` (l. 263) : la forme du proxy fichier de la 08. Le mode cache de modules de la 05 et de la 06 : N | a et b **tenues** ; c en partie N ; d : N pour la 05 et la 06, seule la forme du dossier pour la 08 est lue *(corrigé par l'erratum)* |
| `npm` | `importNpmLock` ; `fetchNpmDeps` | oui : `package-lock.json` lu par `importJSON` (l. 92) | `importNpmLock` : **oui**, un `fetchurl` par paquet avec `hash = module.integrity` (l. 48 à 52). Une dépendance git n'est fixée que par son commit, et sans commit, rien ne la fixe (l. 55 à 69). `fetchNpmDeps` : non, une seule empreinte (`npmDepsHash`) | `importNpmLock` : Nix pur, des `fetchurl`. `fetchNpmDeps` : son outil n'est pas lu, N | pas « à plat » tel quel : un chemin du store par archive, à assembler | **tenue**, avec la réserve git |
| `pnpm` | `fetchPnpmDeps` | oui : `pnpm install --frozen-lockfile` (l. 201 à 214) | **non** : une seule empreinte (l. 47 à 53) | **en partie** : `--ignore-scripts` coupe les scripts (l. 203). Que pnpm lise la configuration du projet n'est pas lu (N) ; le `prePnpmInstall` de la recette tourne (l. 180) | — | **tenue** |
| `yarn` 1 | `fetchYarnDeps` | oui : `yarn.lock` (l. 150 à 152) | **non** au niveau de Nix (une seule empreinte, l. 111 à 125 et 157). À l'intérieur, chaque paquet est contrôlé par le `#hash` de son adresse ou son `integrity`. Sans empreinte, seulement un avertissement (`index.js`, l. 44 et 45, 108 à 127) | oui : `prefetch-yarn-deps` ne lit que le verrou | — | **tenue** ; c'est une réserve de classe 3 |
| `yarn` 2+ | `fetchYarnBerryDeps` : `yarn-berry-fetcher` 1.3.2, outil tiré de GitLab, hors de nixpkgs | **en partie** : `yarn.lock`, plus un fichier `missingHashes` que fournit la recette (l. 55 et 56 ; `doc/languages-frameworks/javascript.section.md`, l. 704 à 706), au contenu non lu *(corrigé par l'erratum)* | **non** au niveau de Nix (une seule empreinte, l. 18 à 32 et 61) ; à l'intérieur, N | N : l'outil n'est pas dans nixpkgs | — | a **non tenue** (prédit oui) ; b tenue |
| `cargo` | `importCargoLock` ; `fetchCargoVendor` | oui : `Cargo.lock` lu par `fromTOML` (l. 58 à 60) | `importCargoLock` : **oui**, un `fetchurl` par crate avec le checksum du verrou, refus d'une crate sans checksum (l. 117 à 130). Une crate git prend son empreinte dans `outputHashes`, que fournit la recette, ou son seul commit si `allowBuiltinFetchGit` (l. 186 à 199). `fetchCargoVendor` : non, une seule empreinte (l. 95 à 97), avec un contrôle par crate à l'intérieur (`fetch-cargo-vendor-util.py`, l. 84 à 92) | `importCargoLock` : Nix pur. `fetchCargoVendor` lance `cargo metadata --no-deps` sur les crates git (l. 174) | — | **tenue** |
| `pip` | aucun fichier de `pkgs/build-support`, `pkgs/development/interpreters/python` ni `lib` ne nomme `requirements.txt`, `uv.lock` ou `pylock.toml` | **non** | — | — | — | **tenue**, dans ce périmètre de recherche |
| `x-uv` | idem. uv2nix, poetry2nix et pyproject-nix ne sont nommés que par deux fichiers, les recettes de nixops et de uv | **non** | — | — | — | **tenue**, idem |
| `bundler` | `bundlerEnv` (`bundled-common`) | **non** : il importe un `gemset.nix`, une expression Nix (l. 54 et 55) ; sans `gemset` donné, il prend `gemdir + "/gemset.nix"` (`functions.nix`, l. 40 à 45, journal 3) | N : l'empreinte des gems n'est pas dans les lignes lues | N | — | a **tenue** ; b et c non vérifiés |
| `x-maven` | `maven.buildMavenPackage` | pas de verrou : le `pom.xml` | **non** : une seule empreinte, `mvnHash` (l. 121 à 123) | **non** par défaut (`buildOffline ? false`, l. 14, journal 3) : `mvn package` tourne dans la dérivation à sortie fixe, celle qui télécharge vers `$out/.m2` (l. 99 à 101). En mode `buildOffline`, `go-offline-maven-plugin` sur le `pom` du projet (l. 82 et 83) : N | — | **tenue** |
| `generic` | `fetchurl` | sans objet : la recette liste les adresses | **oui** : une empreinte par adresse (`hash`, `sha256`, l. 133 à 139) | oui | — | **tenue** |

**Écarts aux prédictions** : une est démentie, a de `yarn` 2+ (prédit « oui », lu « en partie », voir l'erratum). Trois cases restent N :
- c pour `gomod` : ce que go exécute lui-même ;
- b et c pour `bundler` ;
- l'intérieur de `yarn-berry-fetcher`.

**Ajouts** :
- **Licences** : `COPYING` de nixpkgs porte le texte de la licence MIT (l. 3 à 8). Nix est sous LGPL-2.1+ d'après sa recette (`nix/common-meson.nix`, l. 264).
- **SBOM** : sbomnix 1.7.6 est présent (licences asl20, bsd3 et cc-by-30). bombon est absent : le seul fichier qui en approche le nom est la recette de `bombono`. Rien n'est mesuré : la forme des SBOM que sort une construction Nix reste N.

**Constat, pour la colonne Nix** (version corrigée par l'erratum ci-dessous ; la première est au commit `2f4771c8`) :
- **Deux comptes, à ne pas confondre**, sur les 10 types de langage :
  - **outil présent dans nixpkgs** : 8 types (`gomod`, `npm`, `pnpm`, `yarn`, `cargo`, `bundler` avec conversion, `x-maven`, `generic`). Rien pour `pip` ni `x-uv` dans les aides lues ;
  - **« oui » selon a, b et c réunis**, les critères fixés avant la lecture : 3 types. Ce sont `npm` par `importNpmLock` et `cargo` par `importCargoLock`, avec la réserve des dépendances git, puis `generic` par `fetchurl` (a sans objet).
- **Une empreinte unique** couvre toute la sortie, et vit dans la recette : elle est à mettre à jour quand le verrou change. « Sans conversion » ne veut donc pas dire « rien à porter ». `yarn` 1 et `fetchCargoVendor` contrôlent quand même chaque paquet à l'intérieur.
- **Classe 4** : par défaut (`buildOffline ? false`), Maven construit le projet pendant le prefetch.
- **Consommable par les chaînes en service** : seule est lue la forme du dossier. Avec `proxyVendor`, Go a celle du proxy fichier de la 08. Restent N :
  - le mode cache de modules de la 05 et de la 06 ;
  - la publication dans Zot ;
  - la porte, qui exige une tâche nommée `prefetch-gomod` (carte de bascule) ;
  - Nix dans un pod.

  B15 et B18 mesurent Nix qui construit tout, pas une fermeture livrée aux chaînes. npm demande un assemblage à plat.
- **Critères à sens unique.** a à d n'ont été appliqués qu'à Nix. Or Hermeto, lu au tag, lance lui-même go, `cargo vendor` et yarn, et accepte un gem sans empreinte (cadre, plus haut). La comparaison à critères égaux n'est pas faite : un « non » de Nix n'est pas un retard sur Hermeto tant qu'elle manque.

Faisable n'est pas adopté. Ce relevé ne dit rien de l'effort d'entretien, ni des SBOM produits.

**Erratum des verdicts (15:17:47)**, sur relecture du conseiller ; lectures complémentaires dans [nix-releve-3](resultats/nix-releve-3.log) (15:16:44 UTC, mode `complements`) :
- **« 7 types sur 10 »** comptait les outils présents, pas les « oui » définis d'avance. Il y a désormais deux comptes : 8 outils présents, 3 « oui ». Maven, compté avant parmi les 7, n'a ni verrou, ni empreinte par dépendance, et construit le projet.
- **Maven** : `buildOffline` vaut `false` par défaut (l. 14). La construction au prefetch est donc le comportement par défaut, pas un mode à part.
- **yarn 2+** : la recette fournit aussi un fichier `missingHashes` (doc, l. 704 à 706). a passe de « oui » à « en partie ».
- **bundler** : « exige » est maintenant sourcé (`functions.nix`, l. 40 à 45).
- **d pour Go** : « tenue » disait plus que la lecture. C'est N pour la 05 et la 06 ; seule la forme du dossier du proxy fichier de la 08 est lue.
- **Comparaison** : les critères n'ont été appliqués qu'à Nix. C'est maintenant écrit.

## Hermeto aux mêmes critères, à sec : prédictions (15:25:22)

**Accord** : « Hermeto, mêmes critères ».

**Source** : la copie de Hermeto 0.64.0 du poste, archive contrôlée par `corpus.py` (sha256 `b54a4c4f…`). Lecture seule, sans rien exécuter de Hermeto. Le script sera journalisé.

**Les mêmes critères, lus à l'identique pour les deux colonnes** :
- **a** : le verrou du projet est lu tel quel ;
- **b** : chaque dépendance est contrôlée contre sa propre empreinte avant d'entrer dans la fermeture, que ce contrôle soit fait par l'outil ou par celui qu'il lance, à condition qu'il soit lu. Une empreinte unique sur toute la sortie, comme celle d'une dérivation Nix à sortie fixe, est notée à part (**b2**) : elle fige le tout, mais ne contrôle aucune dépendance ;
- **c** : rien du projet n'est exécuté au prefetch ;
- **d** : la fermeture est consommable par la 05 et la 06 (Go et npm seulement).

**Ce que cela change pour la colonne Nix.** Elle a été notée « b : non » partout où une seule empreinte fige la sortie. À la mesure ci-dessus, ces cases deviennent :
- `gomod`, `fetchNpmDeps`, `pnpm` et `yarn` 2+ : N, car le contrôle par l'outil lancé n'est pas lu ;
- `yarn` 1 : **en partie**, avec un contrôle à l'intérieur et un avertissement seul si l'empreinte manque ;
- `fetchCargoVendor` : **oui**, avec un contrôle à l'intérieur ;
- Maven : **non**, faute de verrou.

La b2 de Nix reste « oui » pour ces récupérateurs. Ce réalignement sera reporté avec les verdicts de Hermeto, pas avant.

**Hors du relevé** : le mode `gomod-vendor` de Hermeto. Seul le mode par défaut de Go est lu.

**Prédictions**, de mémoire et d'après ce que ce README a déjà lu (cadre, l. 15), **avant** la lecture :

| Type | a | b | c | d | Confiance |
|---|---|---|---|---|---|
| `gomod` | oui : `go.mod`, `go.sum` | par go, sur `go.sum` ; non lu dans Hermeto, donc N probable | go seul est lancé ; ce que go exécute : N | **oui**, c'est la référence en service (P, carte de bascule) | moyenne |
| `npm` | oui | **oui** : `integrity` contrôlé par Hermeto | **oui** : aucun outil lancé | **oui**, la référence | moyenne |
| `pnpm` | oui | **oui** | **oui** : aucun outil lancé | — | moyenne |
| `yarn` 1 | oui | **oui** : `integrity` ou `#hash` | **en partie** : yarn est lancé | — | basse |
| `yarn` 2+ | oui | par yarn, sur les checksums du verrou : N probable | **non** en 0.64.0 pour un cas, d'après l'avis GHSA-fx94-7jj8-99cw (A), corrigé en 0.65.1 | — | moyenne |
| `cargo` | oui | par `cargo vendor`, sur `Cargo.lock` : N probable | **en partie** : `.cargo/config.toml` neutralisé (cadre) ; `cargo vendor` ne lance pas les scripts de construction | — | moyenne |
| `pip` | oui : `requirements.txt` | **en partie** : seulement si le verrou porte des `--hash` | **oui** : rien n'est construit | — | basse |
| `x-uv` | oui : `uv.lock` | **oui** : les empreintes de `uv.lock` | **oui** | — | basse |
| `bundler` | oui : `Gemfile.lock` | **non** : un gem sans empreinte est accepté avec un avertissement (cadre, `_verify_checksums`) | N : un script Ruby charge Bundler ; que le `Gemfile` soit évalué n'est pas lu | — | moyenne |
| `x-maven` | oui : un verrou de maven-lockfile | **en partie** : les jars ont leur empreinte ; les `.pom` sont téléchargés sans (« Images officielles jetables ») | **oui** : Maven n'est pas lancé | — | basse |
| `generic` | oui : `artifacts.lock.yaml` | **oui** : `checksum` obligatoire (C, `generic/models.py`, l. 162) | **oui** | — | haute |

## Hermeto aux mêmes critères, à sec : verdicts (15:29:08)

**Lecture** : [hermeto-releve.sh](hermeto-releve.sh), lecture seule de la copie 0.64.0, archive contrôlée en tête de chaque journal :
- [hermeto-releve-1](resultats/hermeto-releve-1.log), à 15:25:53 UTC : lignes clés par backend ;
- [hermeto-releve-2](resultats/hermeto-releve-2.log), à 15:26:56 UTC : passages entiers (mode `extraits`) ;
- [hermeto-releve-3](resultats/hermeto-releve-3.log), à 15:27:42 UTC : les backends qui lancent un outil, le contrôle npm, la lecture de `setup.py` (mode `complements`) ;
- [hermeto-releve-4](resultats/hermeto-releve-4.log), à 15:33:23 UTC, après relecture du conseiller : les variables passées à go, le clonage git de npm, l'appel de cargo par pip, l'en-tête de la tâche de la 06 (mode `complements2`).

Pour Go, seul le mode par défaut est relevé. Les numéros de ligne renvoient aux fichiers de `hermeto/core/package_managers/`.

**Échelle de b**, la même pour les deux colonnes :
- **oui** : contrôle par dépendance, et refus si l'empreinte manque ;
- **en partie** : contrôle quand l'empreinte est là, avertissement seul quand elle manque ;
- **en partie, contrôle tiers** *(cran ajouté par l'erratum des natifs)* : contrôle quand l'empreinte est là ; quand elle manque, contrôle contre une base publique (sum.golang.org), puis acceptation sans message ;
- **en partie, silencieux** *(idem)* : contrôle quand l'empreinte est là ; quand elle manque, ni contrôle ni message ;
- **N** : le contrôle est celui de l'outil lancé, et il n'est pas lu.

| Type | a | b | c | d | Face à la prédiction |
|---|---|---|---|---|---|
| `gomod` | oui : `go mod download -json` (`gomod/main.py`, l. 803) | N : `GOSUMDB=sum.golang.org` (l. 754), le contrôle des empreintes présentes est celui de go. Un module absent de `go.sum` est relevé par Hermeto : avertissement et marque au SBOM (l. 326 à 333 et 161 à 172, journal chiffrage-releve-4) | N : go est lancé. `_prepare_run_params` pose `GOSUMDB=sum.golang.org` et `GOTOOLCHAIN=auto` (l. 749 à 756, journal 4), et `go mod download -json` reçoit un `run_params` (l. 803). Ce que go fait de ces variables, chaîne d'outils comprise, n'est pas lu | **oui** : la référence en service (P) | tenue |
| `npm` | oui | **en partie** : contrôle après téléchargement si `integrity` est là, sinon avertissement (`npm/resolver.py`, l. 151 à 158). Une dépendance https sans `integrity` est refusée (l. 118 à 127) | **oui** pour les fichiers du backend : aucun appel direct d'outil (journal 3). Les dépendances git passent par `clone_as_tarball` (`js_utils.py`, l. 158, journal 4), non lu : N pour elles | **oui** : la référence | b démentie (prédit oui) |
| `pnpm` | oui | **en partie** : idem (`pnpm/main.py`, l. 115 à 121) | **oui** : aucun outil lancé. Le `.npmrc` du projet est recopié dans le gabarit de construction (l. 142 à 155) | — | b démentie |
| `yarn` 1 | oui : `--frozen-lockfile` (`yarn_classic/main.py`, l. 138 et 159) | N : Hermeto ne fait que reporter l'`integrity` au SBOM (`resolver.py`, l. 125 et 126) ; le contrôle est celui de yarn | **oui d'après les réglages** : `YARN_IGNORE_SCRIPTS`, `YARN_IGNORE_PATH` (l. 176 et 177), `--no-default-rc` (l. 134). Le reste du comportement de yarn : N | — | b démentie (prédit oui) ; c meilleure que prédite |
| `yarn` 2+ | oui | N : réglé pour échouer, `checksumBehavior = "throw"` (`yarn/main.py`, l. 342) ; le contrôle est celui de yarn | **en partie** : `enableScripts` à faux (l. 350), greffons du projet retirés sauf une liste (l. 193 et 307 à 327), `--mode skip-build` (l. 492) ; en mode `focus`, les scripts sont retirés des `package.json` (l. 457 à 470 et 488). Mais l'avis GHSA-fx94-7jj8-99cw (A) dit qu'en 0.64.0, `focus` lance des scripts d'espaces de travail imbriqués | — | tenue |
| `cargo` | oui : `--locked` (`cargo/main.py`, l. 128) | N : le contrôle est celui de `cargo vendor` | **en partie** : la configuration du projet est nettoyée et l'originale cachée à cargo (l. 139 à 142). Témoin H4 : aucune marque (M). Le reste du comportement de cargo : N | — | tenue |
| `pip` | oui | **en partie** : empreintes exigées si `--require-hashes` est donné ou si une ligne porte `--hash` (`pip/main.py`, l. 484 à 494), et contrôlées alors (l. 381 à 386) ; sinon non exigées, sauf pour les dépendances http(s) (l. 492) | **en partie** : `setup.py` est analysé par `ast` (`project_files.py`, l. 531 à 537), pas exécuté. Mais pour les dépendances qui portent du Rust, pip appelle le backend cargo, donc `cargo vendor` (`rust.py`, l. 160 ; `cargo/main.py`, l. 63 à 73, journal 4) : en partie, comme cargo | — | c démentie (prédit oui) |
| `x-uv` | oui | **en partie** : contrôle si l'empreinte est là, sinon avertissement (`uv/main.py`, l. 159 à 162) | **oui** : aucun outil lancé | — | b démentie (prédit oui) |
| `bundler` | oui : `Bundler::LockfileParser` sur le seul `Gemfile.lock` (`scripts/lockfile_parser.rb`, l. 6 et 7) | **en partie** : contrôle si l'empreinte est là, sinon avertissement et saut (`bundler/main.py`, l. 153 à 164) | **oui d'après la lecture** : le `Gemfile` n'est pas évalué, `.bundle/` est caché pour écarter les greffons (`parser.py`, l. 43 à 58), et l'environnement est réduit à `PATH` (l. 68 et 69) | — | b reformulée (même comportement, nouvelle échelle) ; c meilleure que prédite (prédit N) |
| `x-maven` | oui : `lockfile.json` de maven-lockfile (`maven/main.py`, l. 82) | **en partie** : les artefacts du verrou sont contrôlés (l. 164 à 171) ; les `.pom` sont téléchargés à part (l. 132, 138, 146 à 161), sans contrôle | **oui** : Maven n'est pas lancé | — | tenue |
| `generic` | sans objet : `artifacts.lock.yaml` est une liste écrite pour l'outil, comme la recette chez Nix | **oui** : contrôle (l. 107 à 109), et `checksum` obligatoire au modèle (l. 162) | **oui** | — | tenue ; a ramenée à « sans objet », comme pour Nix |

**Côte à côte**, la colonne Nix relue à la même échelle de b (sources : verdicts de la colonne Nix et leur erratum) :

| Type | Nix : a / b / c | Hermeto 0.64.0 : a / b / c | Natifs : a / b / c *(colonne ajoutée par l'erratum des natifs ; L et M)* |
|---|---|---|---|
| `gomod` | oui / N / en partie | oui / N / N | oui / en partie, contrôle tiers / en partie (Go 1.26.0) |
| `npm` | `importNpmLock` : oui / contrôle lu, refus sans `integrity` non lu / oui. `fetchNpmDeps` : oui / N / N | oui / en partie / oui, sauf les dépendances git (N) | oui / en partie, silencieux / en partie |
| `pnpm` | oui / N / en partie | oui / en partie / oui | oui / contrôle mesuré, refus sans empreinte non lu / non sauf `--ignore-pnpmfile` |
| `yarn` 1 | oui / en partie / oui | oui / N / oui d'après les réglages | N / contrôle mesuré, refus sans empreinte non lu / N |
| `yarn` 2+ | en partie / N / N | oui / N / en partie | N / N / N |
| `cargo` | `importCargoLock` : oui / oui / oui. `fetchCargoVendor` : oui / oui / en partie (`cargo metadata` sur les crates git) | oui / N / en partie | N / N / N (témoin H4 seul) |
| `pip` | rien dans nixpkgs | oui / en partie / en partie (Rust) | oui / oui / non |
| `x-uv` | rien dans nixpkgs | oui / en partie / oui | N / contrôle mesuré, refus sans empreinte non lu / N |
| `bundler` | non (conversion) / N / N | oui / en partie / oui | en partie / N pour la commande fixée / non |
| `x-maven` | pas de verrou / non / non par défaut | oui / en partie (`.pom`) / oui | non (pas de verrou) / non par défaut (M) / N |
| `generic` | sans objet / contrôle lu, refus sans empreinte non lu / oui | sans objet / oui / oui | aucun outil natif |

**Décompte par critère**, sur les 11 lignes, sans score global : un N n'est ni oui ni non.

| Critère | Nix | Hermeto 0.64.0 | Natifs *(colonne ajoutée par l'erratum des natifs)* |
|---|---|---|---|
| a | oui 5, en partie 1, non 2, sans objet 1, rien dans nixpkgs 2 | oui 10, sans objet 1 | oui 4, en partie 1, non 1, N 4, aucun outil 1 |
| b | oui 1, contrôle lu sans refus lu 2, en partie 1, non 1, N 4, rien 2 | oui 1, en partie 6, N 4 | oui 1, en partie (contrôle tiers) 1, en partie (silencieux) 1, contrôle mesuré sans refus lu 3, non 1, N 3, aucun outil 1 |
| c | oui 4, en partie 2, non 1, N 2, rien 2 | oui 6 (dont `yarn` 1 d'après les réglages et bundler d'après la lecture), oui sauf les dépendances git 1, en partie 3, N 1 | en partie 2, non 3, N 5, aucun outil 1 |

**Relecture du conseiller, intégrée avant de présenter** (journal 4) :
- le score global « 3 types contre 1 » est remplacé par ce décompte ;
- a de `generic` est « sans objet » des deux côtés ;
- c de Go passe à N ; c de pip à « en partie » (Rust) ; c de npm est borné aux fichiers du backend ;
- le contrôle npm de la 06 est sourcé par l'en-tête de sa tâche.

**Ce que montre ce relevé, sans recommander** :
- **Prise en charge** : Hermeto lit le verrou des 10 types de langage. Nix a un outil pour 8. Parmi eux, 2 ne lisent pas de verrou tel quel (bundler, Maven), et 1 ne le lit qu'en partie (yarn 2+). Nix n'a rien pour pip ni uv.
- **b** : le plus souvent, Hermeto est « en partie » : une dépendance sans empreinte passe avec un simple avertissement (npm, pnpm, uv, bundler, et pip sans `--hash`). Nix a surtout des N, parce que le contrôle y est celui de l'outil lancé et n'est pas lu.
- **« Hermeto + contrôles »** : sur la principale, l'en-tête de la tâche de la 06 annonce un contrôle du verrou npm avant Hermeto. Chaque paquet doit être résolu sur le registre avec une `integrity` sha512, et les entrées `link` et les paquets sans `resolved` sont refusés (journal 4, P).
- **c** : il n'y a aucun appel direct d'outil dans les fichiers des backends npm, pnpm, uv, Maven et generic. pip appelle le backend cargo pour le Rust, npm clone les dépendances git par un module non lu, et bundler ne lance que l'analyseur du verrou. Pour la plupart de ses récupérateurs, Nix lance un outil dans la dérivation qui télécharge :
  - celui de l'écosystème : go, pnpm, mvn ;
  - ou un outil écrit pour nixpkgs : `prefetch-yarn-deps`, `yarn-berry-fetcher`, `fetch-cargo-vendor-util`.

  Seuls `importNpmLock`, `importCargoLock` et `fetchurl` sont du Nix pur, et Maven construit le projet par défaut.
- **d** : Hermeto est la référence que lisent la 05 et la 06. Pour Nix, c'est N.
- **Licence** : Hermeto est sous GPL-3.0-only ; nixpkgs sous MIT et Nix sous LGPL-2.1+.

Faisable n'est pas adopté. L'entretien et les SBOM produits ne sont mesurés pour aucun des deux.

## Chiffrer « Hermeto + contrôles », à sec : grille et prédictions (15:41:38)

**Accord** : « Chiffrer Hermeto + contrôles ».

**Unités.** Le chiffrage compte des choses sur pièces :
- des contrôles, et des lignes de code qui existent ;
- des formats de verrou à suivre ;
- des étapes et des fichiers d'un cycle de mise à jour ;
- la cadence des versions amont.

Aucune heure n'est estimée. Si le propriétaire en veut, elles partiront d'un analogue nommé.

**La même grille servira à Nix et aux outils natifs.** Aucun chiffre n'est comparé à Nix tant que sa colonne ne l'a pas.

**Trois colonnes de coût** :
- **déjà sur la principale** : ce qui existe et tourne autour de Hermeto ;
- **propre à Hermeto + contrôles** : ce qui manque pour fermer ses cases « en partie » et N ;
- **commun à tout candidat** : listé, mais pas compté contre Hermeto. C'est la réécriture du SBOM (forme generic, distribution des rpm), la fusion de la 07a, et le SBOM des chaînes de la 05 et de la 06.

**Deux périmètres** :
- les types que les tâches appellent aujourd'hui, `gomod` et `npm` ;
- les 10 types de langage.

**Relevé d'orientation** (non journalisé, à reprendre dans la mesure) :
- la propriété `missing_hash:in_file` du SBOM est écrite par les backends `gomod`, `npm`, `pip`, `uv` et `rpm` ;
- elle ne l'est pas par `pnpm`, `bundler`, `yarn`, `maven` ni `cargo` ;
- le mode par défaut de Hermeto est `STRICT` ; aucun réglage qui rende fatale l'absence d'empreinte n'a été trouvé.

**Grille des contrôles** : un contrôle par case à fermer. Pour Go, seul le mode par défaut est traité.

| N° | Case qu'il ferme | Où il tourne | Périmètre |
|---|---|---|---|
| K1 | npm, b « en partie » et c des dépendances git : `integrity` sha512 pour chaque paquet, registre seul | sur le verrou, avant Hermeto | service |
| K2 | une dépendance sans empreinte, pour les backends qui écrivent `missing_hash:in_file` (gomod, npm, pip, uv) | sur le SBOM de sortie | service et 10 types |
| K3 | pnpm et bundler, b « en partie » : une empreinte pour chaque paquet du verrou | sur le verrou, un lecteur par format | 10 types |
| K4 | pip, b « en partie » : `--hash` sur chaque ligne | sur le verrou | 10 types |
| K5 | yarn 1, yarn 2+, cargo, b N : empreintes de la sortie face au verrou | sur la sortie | 10 types |
| K6 | yarn 2+, c (GHSA-fx94-7jj8-99cw) | version 0.65.1, ou refus du mode `focus` | 10 types |
| R1 | Maven, `.pom` sans empreinte | **aucun contrôle autour** : ces fichiers ne sont pas dans le verrou | — |
| R2 | gomod, c : ce que go fait de `GOTOOLCHAIN=auto` | **aucun contrôle autour sûr** : lecture de go, ou réserve acceptée | service |
| R3 | cargo et pip (Rust), c : comportement de `cargo vendor` | **aucun contrôle autour** : lecture de cargo, ou réserve acceptée | 10 types |

**Ce que la mesure relèvera, journalisé** :
1. qui écrit `missing_hash:in_file`, et combien de composants la portent dans les 66 SBOM attendus du corpus, par type ;
2. l'inventaire de ce qui existe déjà sur la principale autour de Hermeto, avec la taille de chaque pièce ;
3. le code de la branche qui ferait K3 à K5, compté en formats à suivre ;
4. où la principale épingle Hermeto, et ses montées de version passées ;
5. le cycle de mise à jour d'une tâche, compté sur celui que cette branche a joué : étapes, fichiers, durées journalisées.

**Prédictions**, avant la mesure :

| Point | Prédiction | Confiance |
|---|---|---|
| 1 | La propriété apparaît dans au moins un SBOM `npm` et un SBOM `pip` du corpus ; jamais pour `pnpm` ni `bundler` | moyenne |
| 2 | Sur la principale existent K1 (58 lignes de Python dans la tâche de la 06), le proxy Go imposé (tâche de la 08), la politique de sortie des pods de prefetch, et la porte qui nomme `prefetch-gomod` ; K2 à K6 n'existent pas | moyenne |
| 3 | `verrous/` couvre les formats de K3 à K5 (pnpm, bundler, pip, yarn 1 et 2+, cargo, go.sum), soit 7 formats à suivre ; ce code est gelé et mesuré pour comparer, pas pour refuser | haute |
| 4 | Hermeto est épinglé dans l'image de prefetch de la 03, en 0.64.0 ; une seule montée de version au plus dans l'historique de la principale | basse |
| 5 | Le cycle de la branche compte 6 étapes ou plus : pod d'essai, signature, bundles, pipeline, PipelineRun, liste revue. Chacune a un journal daté | moyenne |

## Chiffrer « Hermeto + contrôles » : mesure et chiffrage (15:44:44)

**Mesure** : [chiffrage-releve.sh](chiffrage-releve.sh), lecture seule, sans rien exécuter de Hermeto :
- [chiffrage-releve-1](resultats/chiffrage-releve-1.log), de 15:42:22 à 15:42:23 UTC : les cinq points ;
- [chiffrage-releve-2](resultats/chiffrage-releve-2.log), de 15:43:03 à 15:43:04 UTC : traces de K2 à K6, installation de Hermeto, vérificateurs Go, journaux du cycle (mode `complements`) ;
- [chiffrage-releve-3](resultats/chiffrage-releve-3.log), à 15:43:22 UTC : les fichiers derrière ces traces (mode `fichiers`).

La principale était en `b6f89e6d`, et l'archive de Hermeto contrôlée.

**Verdicts des prédictions** :

| Point | Verdict | Mesure |
|---|---|---|
| 1 | **Tenue** | La propriété est portée par 4 composants golang sur 1 972, 8 npm sur 924, 7 pypi sur 73 et 3 rpm sur 284. Elle apparaît dans 2 SBOM gomod, 1 npm, 1 pip, 2 uv et 3 rpm. Jamais pour pnpm ni bundler, dont les backends ne l'écrivent pas. Le mode par défaut est `STRICT` (`config.py`, l. 239), et aucun réglage d'absence fatale n'est trouvé dans `config.py` ni `models/` |
| 2 | **Tenue** | Sur la principale, les pièces existent : K1, le proxy Go imposé, la politique de sortie et la porte. Les traces des motifs de K2 à K6 sont toutes sans rapport (journal 3) : `pnpm-lock` vient d'une liste de fichiers de la 07a, `require-hashes` de l'installation de Hermeto lui-même, `h1:` de la 07c, du banc Traefik et d'un journal Kyverno |
| 3 | **Tenue** | `verrous/` lit les 7 formats : pnpm, bundler, requirements, yarn 1, yarn 2+, cargo, `go.sum`. Ce code est celui gelé pour le banc (« code gelé `2c396824` », plus haut), et il est mesuré face aux SBOM de Hermeto, pas comme un refus |
| 4 | **Tenue** | Hermeto est installé dans l'image de prefetch de la 03 (`Dockerfile.prefetch`, l. 5 à 7 et 23 à 25). Il vient du tag vérifié, avec des roues contrôlées par les empreintes de son `requirements.txt`. Sur le poste, c'est par `mise.toml` (l. 47 à 61, tag 0.64.0, commit `1f37e32d`). `Dockerfile.prefetch` n'a qu'un commit, sa création le 03/11 : aucune montée de version dans l'historique de la principale |
| 5 | **Tenue** | 7 étapes jouées : deux pods d'essai, signature locale, bundles, pipeline signée, bundle de la pipeline, PipelineRun. S'y ajoute la liste revue, répétée puis retirée, jamais posée. Toutes ont des journaux (88 en tout, journal 2) *(« 8 étapes » corrigé par l'erratum)* |

**Erratum de la grille.** K5 oubliait Go, dont le b est N comme celui de yarn et de cargo. Il est étendu à `gomod` : comparer les empreintes h1 des zips de la sortie à `go.sum`.

**Chiffrage par contrôle** (P : principale, M : branche ; les tailles sont celles des journaux 1 et 2) :

| N° | Déjà sur la principale | Propre à Hermeto + contrôles : ce qui manque | Code de la branche qui le ferait (option ; gelé, mesuré pour comparer) | Périmètre |
|---|---|---|---|---|
| K1 | **existe** : 58 lignes de Python dans la tâche de la 06 (P) | — | — | service |
| K2 | absent | lire un champ du SBOM de Hermeto, et refuser tout composant marqué `missing_hash:in_file`. Il couvre gomod, npm, pip et uv (et rpm). Sur le corpus, il aurait refusé 2 SBOM gomod, 1 npm, 1 pip et 2 uv. **Aucun format de verrou à suivre** | aucun : c'est la lecture d'une propriété | service et 10 types |
| K3 | absent | un lecteur par format, refusant une entrée sans empreinte : `pnpm-lock.yaml` et `Gemfile.lock`, **2 formats** | `pnpm` 59 lignes, `bundler` 56, avec `commun.py` (183) et `yaml_strict.py` (281) (M) | 10 types |
| K4 | absent | *(retiré par l'erratum : K2 couvre déjà pip)* `--hash` sur chaque ligne de `requirements.txt` : 1 format | `requirements` 20 lignes, `pip` 12 (M) | 10 types |
| K5 | absent | *(rangé avec les N par l'erratum : une lecture de l'outil les lèverait aussi)* comparer les empreintes de la sortie au verrou : yarn 1, yarn 2+, cargo, `go.sum`, 4 formats. Pour yarn 2+, Hermeto garde des zips convertis, que le banc n'a pas su comparer (bilan du 25/11) | `yarn1` 51 lignes, `yarn2` 109, `cargo` 22, `_gosum` 11 ; h1 de Go dans `fermer.py` (`h1_zip` 10, `h1_mod` 2, `verifier` 11) (M) | 10 types ; `gomod` : service |
| K6 | absent | monter en 0.65.1 (un cycle d'entretien), ou refuser `workspaces focus` dans la demande | — | 10 types |
| R1 | — | Maven : les `.pom` ne sont pas dans le verrou. Aucun contrôle autour : il faudrait un changement amont, ou une réserve acceptée | — | 10 types |
| R2 | — | Go : ce que go fait de `GOTOOLCHAIN=auto`. Il faudrait lire go, ou accepter une réserve | — | service |
| R3 | — | cargo, et pip pour le Rust : le comportement de `cargo vendor`. Il faudrait lire cargo, ou accepter une réserve | — | 10 types |

**En résumé, par périmètre** (version corrigée par l'erratum ci-dessous ; la première est au commit `1ce68db1`) :
- **Types du service (`gomod`, `npm`)** :
  - K1 existe pour npm ;
  - K2 ajoute gomod, pour un module absent de `go.sum` ;
  - pour fermer ces manques lus, **aucun format de verrou à suivre**.
- **Les 10 types**, manques lus : K2 (aucun format) et K3 (**2 formats** : `pnpm-lock.yaml`, `Gemfile.lock`). Il reste aussi la montée de version : c'est la seule voie relevée pour les trois avis de la 0.65.1, et aucun analogue mesuré n'existe.
- **Les N** (go pour les empreintes présentes, yarn 1, yarn 2+, cargo) : trois voies, à trancher par le propriétaire :
  - lire l'outil ;
  - accepter une réserve ;
  - contrôler la sortie (K5, 4 formats).

  La même règle vaudra pour les N de Nix.
- **Sans contrôle autour** : R1 (les `.pom` de Maven), R2 (`GOTOOLCHAIN=auto`) et R3 (`cargo vendor`).

**Déjà sur la principale autour de Hermeto** (P, journaux 1 et 3) :
- le proxy Go imposé, `https://proxy.golang.org` (tâche de la 08, l. 52 et 53) ;
- le contrôle npm de la tâche de la 06 (58 lignes) ;
- la politique de sortie `prefetch-sortie.yaml` (52 lignes), qui sélectionne les pods par le nom de tâche `prefetch-gomod` (l. 19), et son exception dans `builds-sans-internet.yaml` (43 lignes) ;
- la porte (`porte.rego`, 219 lignes), qui nomme `prefetch-gomod` (l. 181) et `prefetch-deb` (l. 187) ;
- `publier-fermeture` (73 lignes) ;
- l'installation contrôlée de Hermeto : tag vérifié et roues par empreinte (`Dockerfile.prefetch`, `mise.toml`, et `verifier-outils.sh`, l. 141).

**Entretien** :
- **Cadence amont** : 5 versions du 09/09 au 26/11, dont une de sécurité (0.65.1, trois avis) (A, journal tableau-releve-2).
- **Aucun analogue mesuré de montée de version** : la principale n'en a jamais fait.
- **Pièces qu'une montée toucherait**, nommées par la lecture et par la carte de bascule, sans les avoir jouées :
  - `mise.toml` (tag et commit) ;
  - `Dockerfile.prefetch` et `prefetch.sh` (roues, puis étape `taches` : rendu et signature) ;
  - `verifier-outils.sh` ;
  - les deux tâches et leurs versions signées ;
  - la liste revue de la porte (`porte/taches.yml`).
- **Analogue joué par cette branche**, pour remplacer une tâche (M) : 7 étapes jouées, plus la liste revue répétée puis retirée ; 7 scripts (2 336 lignes) ; 88 journaux. Entre prédictions et résultats, les sections du README sont datées :
  - pods d'essai : 21:07:22 → 21:13 et 21:51:14 → 21:56 (26/11) ;
  - signature : 22:23:49 → 22:30 ;
  - bundles : 22:56:43 → 23:05 ;
  - pipeline : 08:34:33 → 08:40 (27/11) ;
  - bundle de la pipeline : 09:01:00 → 09:11 ;
  - PipelineRun : 09:45:00 → 09:57:46.

  Ces durées ne comptent ni la préparation ni la relecture. Ce n'est pas une mesure d'effort.

**Commun à tout candidat**, listé sans être compté contre Hermeto :
- la réécriture du SBOM : la forme generic (type `file`, sans version) et la distribution des rpm ;
- la fusion de la 07a, qui perd les CPE ;
- le SBOM des chaînes de la 05 et de la 06 ;
- le jugement par Grype des formes exactes, N.

**Ce que ce chiffrage ne dit pas** : aucune heure n'est estimée. Nix et les outils natifs n'ont pas encore cette grille. Faisable n'est pas adopté.

**Erratum du chiffrage (15:48:19)**, sur relecture du conseiller ; lectures ajoutées dans [chiffrage-releve-4](resultats/chiffrage-releve-4.log) (15:47:27 UTC, mode `go-et-mode`) :
- **« 7 formats à suivre »** additionnait trois choses différentes : des manques lus, un doublon et des N.
  - K4 fait doublon : `pip` écrit la même propriété, et K2 le couvre (journal 1).
  - K5 ferme des N, que la lecture de l'outil lèverait aussi. Il est rangé avec R2 et R3, comme une voie parmi trois.
  - Il reste, pour les manques lus : aucun format sur le service, 2 sur les 10 types.
- **K2 et Go** : la couverture de Go reposait sur des lignes vues en orientation. Elle est maintenant journalisée. Un module absent de `go.sum` reçoit `missing_hash_in_file` (l. 326 à 331), un avertissement (l. 333), et la propriété au SBOM (l. 161 à 172).
- **K6** ne nommait qu'un avis sur trois. La 0.65.1 corrige aussi bundler et pnpm. Refuser `focus` ne ferme que yarn : sur les 10 types, la montée de version est la seule voie relevée.
- **Mode `STRICT`** : il ne rend fatale aucune des absences d'empreinte relevées.
  - Elles passent par `log.warning` : npm, `resolver.py` l. 158 ; pnpm, `main.py` l. 121 ; uv, `main.py` l. 162 ; bundler, `main.py` l. 159 ; Go, l. 333.
  - Elles ne passent pas par l'enveloppe du mode (`interface/logging.py`, l. 78 à 91). L'option `--mode` traite les « violations des exigences d'entrée » (`cli.py`, l. 196 à 200).
  - `docs/design/permissive-mode.md` ne nomme ni empreinte, ni checksum, ni integrity (0 ligne).
- **Cycle** : 7 étapes jouées, pas 8 ; la liste revue a été répétée puis retirée.

## Nix sur la même grille, à sec : grille et prédictions (15:54:16)

**Accord** : « Nix, même grille ».

**La grille est celle de Hermeto** :
- **unités** : des contrôles, des lignes existantes, des formats de verrou à suivre, des étapes, la cadence amont. Aucune heure ;
- **trois colonnes de coût** : déjà sur la principale ; propre à Nix + contrôles ; commun à tout candidat, listé mais pas compté ;
- **deux périmètres** : les types du service (`gomod`, `npm`), puis les 10 types ;
- **même tri des cases** : manques lus, N, et cases sans contrôle autour.

**Point de départ** : les cases de la colonne Nix au côte-à-côte (b à l'échelle commune), et le critère d.

**Contrôles et pièces de Nix + contrôles** :

| N° | Case qu'il ferme | Où il tourne | Périmètre |
|---|---|---|---|
| KN1 | npm : paquet sans `integrity`, ou dépendance git sans commit. C'est K1, qui tourne sur le verrou avant tout prefetch, donc pour n'importe quel candidat | sur le verrou | service |
| KN2 | yarn 1, b « en partie » : une entrée sans empreinte ne donne qu'un avertissement | sur le verrou (1 format), ou dans le journal de `prefetch-yarn-deps` | 10 types |
| KN3 | bundler, a « non » : il faut un `gemset.nix`, produit depuis `Gemfile.lock` | conversion : bundix s'il est dans nixpkgs, sinon la nôtre (1 format) | 10 types |
| KN4 | pip et uv : rien dans nixpkgs | un lecteur par verrou qui écrit des `fetchurl` (2 formats), ou un projet hors de nixpkgs (uv2nix, non évalué) | 10 types |
| KN5 | Maven : ni verrou, ni empreinte par dépendance, et le projet construit par défaut au prefetch | produire des `fetchurl` depuis un verrou maven-lockfile (1 format), ou `buildOffline` avec une réserve | 10 types |
| KN6 | yarn 2+, a « en partie » : le fichier `missingHashes` de la recette | le produire par l'outil (N) | 10 types |
| KN7 | d, et la place dans la plateforme : fermeture consommable par la 05 et la 06 (Go en cache de modules, npm à plat), publication dans Zot, tâche signée, politique de sortie, porte. Sur la principale, tout cela est écrit pour Hermeto | à écrire ou adapter | service |
| RN | les N : go, pnpm, `yarn-berry-fetcher`, bundler (b et c), Maven en mode `buildOffline` | lire l'outil, accepter une réserve, ou contrôler la sortie | — |

**Entretien propre à Nix** :
- une empreinte unique par recette, pour chaque récupérateur à sortie fixe (`vendorHash`, `npmDepsHash`, `hash` de pnpm, de yarn, de berry et de `fetchCargoVendor`, `mvnHash`), à recalculer à chaque changement de verrou ;
- l'épinglage de nixpkgs et ses montées ;
- les surcouches qu'exige un correctif de sécurité absent de la branche épinglée.

**Ce que la mesure relèvera, journalisé** :
1. sur la principale, toute pièce de prefetch par Nix (tâche, politique, porte) ;
2. sur la branche Nix, le code qui existe déjà (flakes B15 et B18, scripts de construction et de provenance), avec sa taille ;
3. dans nixpkgs `0dc498bf`, la présence de bundix, et d'un lecteur de verrou Maven ;
4. sur la branche Nix, la surcouche Go de B18 : ce qu'elle remplace, et pourquoi ;
5. les récupérateurs à empreinte unique, comptés depuis les journaux nix-releve.

**Prédictions**, avant la mesure :

| Point | Prédiction | Confiance |
|---|---|---|
| 1 | Aucune pièce de prefetch par Nix sur la principale : ni tâche, ni politique, ni porte | haute |
| 2 | La branche Nix a les flakes B15 et B18, un script de construction et un script de provenance, de quelques centaines de lignes en tout. Rien n'y est écrit pour la 05, la 06, Zot ou la porte | moyenne |
| 3 | bundix est dans nixpkgs (`pkgs/by-name`) ; aucun lecteur de verrou maven-lockfile n'y est | basse |
| 4 | La surcouche de B18 remplace le Go 1.26.10 de nixos-26.05 par Go 1.26.11, pour GO-2026-6859 | haute |
| 5 | 7 récupérateurs à empreinte unique : `buildGoModule`, `fetchNpmDeps`, pnpm, yarn 1, yarn 2+, `fetchCargoVendor`, Maven | haute |

## Nix sur la même grille : mesure et chiffrage (15:56:18)

**Mesure** : [chiffrage-nix.sh](chiffrage-nix.sh), lecture seule, sans évaluation Nix :
- [chiffrage-nix-1](resultats/chiffrage-nix-1.log), de 15:54:45 à 15:54:49 UTC ;
- [chiffrage-nix-2](resultats/chiffrage-nix-2.log), de 15:55:18 à 15:55:19 UTC (mode `details`).

La principale était en `b6f89e6d`, la branche Nix en `87dc8aab`. La session Nix y travaillait pendant la lecture : B19 et B20 sont arrivés depuis la lecture des flakes. La source nixpkgs a été contrôlée (`verify-path`, code 0).

**Verdicts des prédictions** :

| Point | Verdict | Mesure |
|---|---|---|
| 1 | **Tenue** pour le prefetch des dépendances | Aucune tâche, politique ni porte ne fait de prefetch par Nix. Mais la principale se sert déjà de Nix pour construire l'outillage de l'image de prefetch : `nix build … --inputs-from poc/benchmarks/nix "nixpkgs#…"` (`03-deps-closure/prefetch.sh`, l. 55) |
| 2 | **En partie** | Rien n'y vise la 05, la 06, Zot, Tekton ni la porte. Les 11 occurrences du journal 1 sont des faux positifs : « porte » au sens de « porter » (journal 2). Mais la taille est fausse : 46 fichiers, **4 056 lignes**, soit toute la forge depuis hex0, pas quelques centaines. `b20-publier.sh` publie la fermeture de construction dans `cache-openbao`, pas dans Zot |
| 3 | **Tenue** | bundix est dans nixpkgs (`pkgs/by-name/bu/bundix`). Aucun fichier de `maven` ni de `build-support` ne nomme maven-lockfile ou `lockfile.json` |
| 4 | **Tenue** | nixos-26.05 épingle Go 1.26.10 (`go/1.26.nix`, l. 28). B18 le remplace par 1.26.11 par surcouche, pour GO-2026-6859, avec la source de go.dev (`b18/flake.nix`, l. 2, 3 et 60 à 66). La même surcouche porte aussi l'amorce de Go par gccgo et l'épinglage de fakeroot : c'est la forge, pas le prefetch |
| 5 | **Tenue** | 7 récupérateurs à empreinte unique (journal 1, section 5) |

**Chiffrage de « Nix + contrôles »**, sur la grille de Hermeto :

| Pièce | Déjà sur la principale | Propre à Nix + contrôles : ce qui manque | Périmètre |
|---|---|---|---|
| KN1 (= K1) | **existe**, mais dans la tâche Hermeto de la 06 : 58 lignes de contrôle du verrou npm | le déplacer dans une tâche Nix | service |
| npm, refus sans `integrity` | — | N : `fetchurl` avec une empreinte absente n'est pas lu. À lire, ou fermé par K1 en amont | service |
| gomod, b | — | N : le contrôle de go dans la dérivation à sortie fixe | service |
| KN7 : place dans la plateforme | **rien pour Nix**. Tout est écrit pour Hermeto : 2 tâches (70 et 142 lignes), la politique de sortie et son exception (52 et 43 lignes), la règle de la porte qui nomme `prefetch-gomod`, `publier-fermeture` (73 lignes) | une tâche de prefetch par Nix, sa politique de sortie, son nom dans la porte, la publication. La forme pour la 05 et la 06 (Go en cache de modules) reste N, et npm doit être assemblé à plat | service |
| KN2 | — | yarn 1 : refuser une entrée sans empreinte, 1 format, ou lire le journal de `prefetch-yarn-deps` | 10 types |
| KN3 | — | bundler : la conversion vers `gemset.nix` par bundix, présent dans nixpkgs. Aucun format, mais le comportement de bundix est N | 10 types |
| KN4 | — | pip et uv : 2 formats, ou un projet hors de nixpkgs (uv2nix, non évalué) | 10 types |
| KN5 | — | Maven : 1 format (des `fetchurl` depuis maven-lockfile, aucun lecteur dans nixpkgs), ou `buildOffline` avec une réserve | 10 types |
| KN6 | — | yarn 2+ : produire `missingHashes` (N) | 10 types |
| RN | — | les N : go, pnpm, `yarn-berry-fetcher`, bundler (b et c), Maven en mode `buildOffline`. Lire l'outil, accepter une réserve, ou contrôler la sortie | 10 types |

**Entretien propre à Nix** :
- **7 empreintes uniques** (journal 1, section 5) : un champ par recette, à recalculer à chaque changement de verrou.
- **Épinglage de nixpkgs**, et ses montées.
- **Une surcouche de sécurité mesurée** : B18 a dû remplacer Go 1.26.10 par 1.26.11, absent de nixos-26.05.

**Côte à côte, même grille** :

| | Hermeto + contrôles | Nix + contrôles |
|---|---|---|
| Service, manques lus | K1 existe ; K2 à ajouter, sans format | K1 existe, à déplacer ; aucun format |
| Service, place dans la plateforme | **existe** : tâches signées, politique, porte, publication | **à écrire** : tâche, politique, nom dans la porte, publication ; forme pour la 05 et la 06 : N ; npm à assembler |
| 10 types sans récupérateur : un téléchargeur à écrire ou à trouver hors de l'outil *(ligne de l'erratum)* | **0** | **3** (pip, uv, Maven) ; bundler passe par bundix |
| 10 types, formats de contrôle sur un verrou déjà lu *(ligne de l'erratum)* | **2** (pnpm, bundler) | **1** (yarn 1), ou 0 par le journal de `prefetch-yarn-deps` |
| 10 types, N à lever | go, yarn 1, yarn 2+, cargo | go, pnpm, yarn 2+, bundler, Maven (`buildOffline`), refus de `fetchurl` |
| Sans contrôle autour | `.pom` de Maven, `GOTOOLCHAIN=auto`, `cargo vendor` | Maven construit par défaut au prefetch (fermé par `buildOffline`, qui laisse un N). `buildGoModule` pose `GOTOOLCHAIN = "local"` (l. 223), mais sa portée sur la dérivation des modules est N *(erratum)* |
| Entretien amont | 5 versions du 09/09 au 26/11, dont une de sécurité ; aucune montée mesurée | 5 empreintes uniques à recalculer sur les 10 types, 1 sur le service (`vendorHash`) ; une surcouche de sécurité mesurée (B18). L'épinglage de nixpkgs existe déjà sur la principale *(erratum)* |
| Licence | GPL-3.0-only | MIT (nixpkgs), LGPL-2.1+ (Nix) |
| Commun à tout candidat | réécriture du SBOM, fusion de la 07a, SBOM de la 05 et de la 06 | idem ; sbomnix présent, non mesuré |
| Production du SBOM *(ligne ajoutée au chiffrage des natifs : elle n'est pas commune à tout candidat)* | Hermeto écrit un `bom.json` pour ses 10 types (C) ; la forme generic n'est pas lue par Grype (M) | sbomnix présent, non mesuré (X) ; rien d'autre n'est relevé. *Ajout du 30/11* : sur Traefik, sbomnix 1.10.0 écrit des PURL `pkg:nix` sans empreinte ; les SBOM Go et yarn viennent de CycloneDX, hors de la dérivation (T) |

**Ce que ce chiffrage ne dit pas** :
- aucune heure n'est estimée ;
- les 4 056 lignes de la branche Nix servent la forge depuis hex0 (amorce, cache signé, provenance, publication), pas le prefetch des dépendances : elles ne sont comptées dans aucune case ;
- les outils natifs n'ont pas encore cette grille ;
- aucun candidat n'est recommandé. Faisable n'est pas adopté.

**Erratum du chiffrage de Nix (15:59:01)**, sur relecture du conseiller ; lectures ajoutées dans [chiffrage-nix-3](resultats/chiffrage-nix-3.log) (15:58:19 UTC, mode `complements`, branche Nix alors en `fa4fa640`) :
- **« 4 formats contre 2 » mêlait deux choses.** Les 2 formats de Hermeto sont des contrôles posés sur un verrou qu'il lit déjà. Pour pip, uv et Maven, Nix n'a pas de récupérateur : KN4 et KN5 reviennent à écrire un téléchargeur, ce que le critère du propriétaire écarte (« si c'est pour au final réécrire hermeto »). Le côte-à-côte sépare maintenant :
  - les types sans récupérateur : 0 chez Hermeto, 3 chez Nix ;
  - les formats de contrôle : 2 chez Hermeto, 1 ou 0 chez Nix.
- **« 7 empreintes uniques »** comptait `fetchNpmDeps` et `fetchCargoVendor`, que le côte-à-côte n'a pas retenus (il retient `importNpmLock` et `importCargoLock`). Restent 5 sur les 10 types (gomod, pnpm, yarn 1, yarn 2+, Maven), et 1 sur le service (`vendorHash`). Le point 5 tient pour l'existence des 7 récupérateurs.
- **L'épinglage de nixpkgs n'est pas propre à Nix.** La principale en a déjà un : le `flake.lock` de `poc/benchmarks/nix` (narHash `sha256-IWpaImuK…`, dernier commit le 28/10), que lit `prefetch.sh` (l. 55) pour l'outillage de l'image de Hermeto. Ce n'est pas la révision de B18.
- **`GOTOOLCHAIN` chez Nix** : `buildGoModule` pose `"local"` (l. 223). Que la dérivation des modules (l. 100 à 206) le reçoive n'est pas lu : N.
- **KN7, chiffré par l'analogue mesuré** : remplacer la tâche de Hermeto par une autre, c'est le cycle que cette branche a joué. Il compte 7 étapes, 7 scripts (2 336 lignes) et 88 journaux, plus les pièces que liste la carte de bascule (liste revue, rendu et signature, copie pour la 06, sélecteurs, politique de sortie).
- **Forme Go pour la 05 et la 06** : T7 et T13 ont mesuré que l'arborescence de Hermeto (zips et `.mod` sous `cache/download`) suffit aux deux consommateurs. Le témoin à proposer pour Nix est de comparer la sortie de `proxyVendor` à cette arborescence. Il n'est pas lancé.
- **Nom** : `cache-openbao`, le nom lu dans l'en-tête de `b20-publier.sh`.

## Natifs sur les mêmes critères et la même grille, à sec : cadrage et prédictions (16:28:22)

**Accord** : « Natifs, même grille ».

**Ce que juge la colonne** : l'outil de l'écosystème fait seul le prefetch, sans Hermeto. Les critères a à d et l'échelle de b sont ceux du côte-à-côte de Hermeto et de Nix. La grille de chiffrage est celle de « Hermeto + contrôles ». Le cadrage a été relu par le conseiller avant ces prédictions.

**On juge une commande, pas un outil.** Les critères dépendent des options et de l'environnement. Une commande est donc fixée par type, avant toute lecture :
- pour `gomod`, `yarn` 1, `yarn` 2+ et `cargo`, c'est celle que lance Hermeto (C). Ses réglages et ses neutralisations deviennent des parades à porter, comptées au chiffrage ;
- pour les autres types, c'est une commande choisie ici, la plus stricte que je connaisse, sans l'avoir relue ;
- Go : mode par défaut seulement.

| Type | Commande fixée | D'où vient la commande | Outil sur le poste |
|---|---|---|---|
| `gomod` | `go mod download -json`. Environnement réduit à `PATH`, `HOME` et `NETRC`, plus `GOPATH`, `GOCACHE` et `GOMODCACHE` (dossiers neufs), `GO111MODULE=on`, `GOSUMDB=sum.golang.org`, `GOTOOLCHAIN=auto` et `GOPROXY=https://proxy.golang.org`. Pas de `GOFLAGS` | Hermeto : `gomod/main.py`, l. 749 à 759 et 803 ; `gomod/utils.py`, l. 15 à 22 (C). Le proxy : tâche de la 08, l. 52 et 53 (P) | Go 1.26.0 : module `golang.org/toolchain` du cache de modules, en zip. Le service a Go 1.26.10 (`Dockerfile.prefetch`, l. 5, P) : **non lu**. Go 1.24.7 (mise) est aussi là, non retenu |
| `npm` | `npm ci --ignore-scripts --cache <dossier neuf>` | choisie ici | npm 10.9.4, avec node 22.22.0 (mise) |
| `pnpm` | `pnpm fetch --ignore-scripts`, magasin neuf | choisie ici | pnpm 11.0.9 (mise, `dist/pnpm.mjs`) |
| `yarn` 1 | `yarn install --frozen-lockfile --ignore-engines --no-default-rc`, avec `YARN_IGNORE_SCRIPTS`, `YARN_IGNORE_PATH` et un miroir hors ligne | Hermeto : `yarn_classic/main.py`, l. 133 à 138, 166, 167, 176 et 177 (C) | absent |
| `yarn` 2+ | `yarn install --mode skip-build`, avec `checksumBehavior: throw`, `enableScripts: false`, et les greffons du projet retirés | Hermeto : `yarn/main.py`, l. 307 à 327, 342, 350 et 492 (C) | absent |
| `cargo` | `cargo vendor --locked --versioned-dirs` | Hermeto : `cargo/main.py`, l. 128 et 129 (C) | cargo 1.99.1 : binaire seul, sans source |
| `pip` | `pip download --require-hashes --no-deps -r requirements.txt -d <dossier>` | choisie ici | pip 26.0.1, Python 3.13.12 (mise) |
| `x-uv` | à fixer si l'outil est lu | — | absent |
| `bundler` | `bundle cache --all --no-install`, avec `BUNDLE_FROZEN=true` | choisie ici | bundler 2.5.22, gem par défaut de Ruby 3.3.8 (paquet `libruby3.3`, commande `/usr/bin/bundle3.3`) |
| `x-maven` | `mvn dependency:go-offline` | choisie ici | absent |
| `generic` | aucun outil natif : un téléchargeur et `sha256sum`, du code à nous | — | — |

**Correction de l'orientation.** Mon message précédent, et la mémoire de la session, disaient bundler absent. C'est faux : bundler 2.5.22 est là, sous `bundle3.3`. pnpm n'est trouvé que par `mise where` : `mise which pnpm` ne rend rien, et son lancement n'est pas tenté.

**Lettre de source neuve** : **L**, la source de l'outil natif lue sur le poste, à la version dite.

Les mesures du 25/11 restent **M**, à leurs versions : les outils du poste pour npm, pnpm 11.0.9, cargo et pip ; les images pour yarn 1.22.22, pnpm 11.20.0, uv 0.13.10, bundler 4.0.20 et Maven 3.9.16. Elles disent ce que fait l'outil quand l'empreinte est là (contenu changé, refusé ou non). Elles ne disent pas ce qu'il fait quand elle manque.

**Intégrité, en tête de chaque journal** :
- **Go 1.26.0** : l'empreinte h1 du zip, recalculée, est comparée à son `.ziphash`. C'est la cohérence du cache, pas un contrôle contre sum.golang.org (hors réseau). Les fichiers sont lus dans le zip, pas dans l'arbre extrait.
- **pip 26.0.1** : le sha256 de chaque fichier lu est comparé au `RECORD` de son `dist-info`.
- **bundler 2.5.22** : `dpkg -V libruby3.3`.
- **npm 10.9.4 et pnpm 11.0.9** : aucun fichier d'empreintes relevé. Leur source est dite **non contrôlée**.
- **Aucun outil n'est lancé** : ni `go`, ni `npm`, ni `pnpm`, ni `pip`, ni `bundle`. Rien n'est téléchargé ni installé.

**Questions lues, et seulement elles**, pour chaque outil :
- **Q1** : une dépendance sans empreinte est-elle refusée, signalée, ou acceptée en silence ?
- **Q2** : quand l'empreinte est là, l'outil la contrôle-t-il, et contre quoi ?
- **Q3** : quels fichiers du projet la commande lit ou exécute (classe 4) ; pour Go, ce que fait `GOTOOLCHAIN=auto` ;
- **Q4** : la forme de la sortie, pour Go et npm (critère d) ;
- **Q5** : une commande qui écrit un SBOM, notée présente ou absente, sans rien mesurer.

**Périmètre** : d'abord les types du service (`gomod`, `npm`), puis les autres outils lisibles (pnpm, pip, bundler). yarn 1, yarn 2+, cargo, uv et Maven restent N. Pour eux, il y a trois voies, au choix du propriétaire :
- lire la source amont, à un tag ;
- installer l'outil, sur accord ;
- accepter une réserve.

**Ce que la lecture de Go ne fera pas.** Hermeto lance cette même commande : la lecture peut donc toucher ses cases N (b de `gomod`, R2). Ces cases restent N, car Go 1.26.10 n'est pas lu. Seul un renvoi, borné à la version lue, sera ajouté.

**Prédictions**, critères a à d, avant la lecture :

| Type | a | b | c | d | Confiance |
|---|---|---|---|---|---|
| `gomod` | oui : `go.mod`, `go.sum` | **en partie, sans avertissement** : chaque zip et chaque `go.mod` contrôlés contre `go.sum`. Un module absent de `go.sum` est contrôlé contre sum.golang.org, puis accepté | **en partie** : `go.mod` choisit la chaîne d'outils (lignes `go` et `toolchain`). Avec `auto`, elle est téléchargée, contrôlée par sum.golang.org, puis lancée | **oui** : `GOMODCACHE/cache/download` est la sortie de la commande de Hermeto, donc sa forme. Ce que Hermeto en recopie est à relire (C) | moyenne |
| `npm` | oui : `package-lock.json` | **en partie, sans avertissement** : `integrity` contrôlée si elle est là, sinon acceptée. Une dépendance git passe par `codeload`, sans contrôle (lu le 25/11, `pacote/lib/git.js`) | **en partie** : scripts coupés, mais le `.npmrc` du projet est lu, et une dépendance git peut lancer son `prepare` | **non** tel quel : un cache `cacache`, rangé par empreinte, pas à plat | moyenne |
| `pnpm` | oui | contrôle si elle est là (M : `ERR_PNPM_TARBALL_INTEGRITY`, 11.0.9). Sans empreinte : N, prédit accepté | **non** sans `--ignore-pnpmfile` : le `.pnpmfile.cjs` du projet est exécuté, et le `.npmrc` lu | — | basse |
| `yarn` 1 | N (absent) | contrôle si elle est là (M, 1.22.22) ; sans : N | N ; parades de Hermeto (C) | — | — |
| `yarn` 2+ | N | N | N ; parades de Hermeto (C) | — | — |
| `cargo` | N (binaire) | N | témoin H4 : le faux `rustc` n'est pas lancé (M) ; le reste N | — | — |
| `pip` | oui | **oui** pour les lignes du verrou : `--require-hashes` refuse une ligne sans `--hash` | **non** : pour un sdist, pip prépare les métadonnées en lançant le backend de construction de la dépendance. Les dépendances de construction viennent de l'index, **sans contrôle d'empreinte** : c'est aussi une case de classe 3 | — | moyenne |
| `x-uv` | N | contrôle si elle est là (M, 0.13.10) ; sans : N | N | — | — |
| `bundler` | **en partie** : `Gemfile.lock`, mais aussi le `Gemfile` | contrôle si le verrou a `CHECKSUMS` (M, 4.0.20). Sans, accepté en silence (M, 4.0.20 : témoin installé). 2.5.22 à lire | **non** : le `Gemfile` est du Ruby évalué (`instance_eval`, `dsl.rb`, l. 47, **vu pendant l'orientation, avant ces prédictions**). Les `gemspec` des gems par chemin aussi | — | moyenne |
| `x-maven` | non : pas de verrou | non par défaut (M, 3.9.16 : jar changé embarqué sans `trustedChecksums`) | non : greffons du projet lancés (N, absent) | — | — |
| `generic` | sans objet | aucun outil | aucun outil | — | — |

**Q5, SBOM** : `npm sbom` présent, en CycloneDX et en SPDX (`lib/commands/sbom.js`, vu pendant l'orientation). Prédits absents : Go, pip (`pip lock` écrit un `pylock.toml`, pas un SBOM), pnpm 11.0.9 (confiance basse) et bundler 2.5.22.

**Grille de chiffrage** : celle de Hermeto, avec deux lignes de plus (KT5 et KT6).

| N° | Case qu'il ferme | Où il tourne | Périmètre |
|---|---|---|---|
| KT1 (= K1) | npm : `integrity` sha512 pour chaque paquet, registre seul | sur le verrou ; existe dans la tâche Hermeto de la 06, à déplacer | service |
| KT2 | dépendance sans empreinte. Aucun outil natif n'écrit de marque comme `missing_hash:in_file` : K2 n'a pas d'équivalent. Pour chaque outil, une option stricte qui refuse, ou un contrôle par format de verrou, à compter | sur le verrou | service et 10 types |
| KT3 | classe 4 : les parades autour de la commande. Celles de Hermeto servent de référence (C). Les cas sans parade sont comptés à part | autour de la commande | service et 10 types |
| KT4 | d : Go en cache de modules ou en proxy fichier, npm à plat | assemblage de la sortie | service |
| KT5 | **SBOM** : un outil natif n'en écrit pas, sauf `npm sbom`. Il faut un générateur par écosystème, ou Syft (en service, limites mesurées). Hermeto en écrit un pour ses 10 types. Cette ligne **n'est pas** commune à tout candidat | après la commande | service et 10 types |
| KT6 | installation contrôlée de chaque outil dans l'image de prefetch, comme celle de Hermeto (tag vérifié, empreintes). L'outil lui-même est une entrée que le projet épingle (`packageManager`, `toolchain` ; M, 25/11) | image de prefetch | service et 10 types |
| KT7 | place dans la plateforme : tâche, politique de sortie, porte, publication. Même analogue que KN7 | à écrire | service |
| RT | les N : outils absents (yarn 1, yarn 2+, uv, Maven), cargo sans source, Go 1.26.10 non lu | lire la source amont, installer (sur accord), ou accepter une réserve | — |

**Erratum à venir, côté Nix et Hermeto.** La ligne KT5 manque à leurs côte-à-côte. Elle y sera ajoutée avec les verdicts. Pour Nix, seule la présence de sbomnix est relevée (X).

**Prédictions du chiffrage** :

| Point | Prédiction | Confiance |
|---|---|---|
| 1 | Sur la principale, aucune pièce de prefetch par un outil natif de langage. Go n'y est que dans l'image de Hermeto ; dnf et apt servent à la 05 et à la 06 | haute |
| 2 | KT2 sur le service : **1 format** à contrôler (`go.sum` : chaque module de la liste de construction y a sa ligne) ; K1 existe pour npm. Sur les autres outils lisibles : pip **0** (option stricte), pnpm et bundler 1 chacun | moyenne |
| 3 | KT3 : chaque parade de Hermeto a un équivalent à porter (au moins `GOTOOLCHAIN`, `.npmrc`, configuration de yarn, `.cargo/config.toml`, `.bundle/`). Parmi les outils lisibles, 2 cas **sans parade** : le `Gemfile` de bundler, et les backends des sdists de pip. `--only-binary` contournerait le second, mais il change la fermeture | moyenne |
| 4 | KT5 : 1 outil sur les 5 lisibles écrit un SBOM (npm) | moyenne |
| 5 | KT6 : 2 outils à installer et suivre sur le service (go, node avec npm), autant que Hermeto (Hermeto, go). Sur les 10 types : 10 outils, contre Hermeto et les outils qu'il lance (go, cargo, yarn 1 et 2+, Ruby pour bundler), à relire (C) | moyenne |

Aucune heure n'est estimée, et aucun candidat n'est recommandé.

## Natifs sur les mêmes critères et la même grille : verdicts et chiffrage (16:36:11)

**Lecture** : [natifs-releve.sh](natifs-releve.sh). Aucun outil n'est lancé, rien n'est téléchargé ni installé. Sept journaux, dont les deux derniers sont cités par l'erratum ([6](resultats/natifs-releve-6.log) et [7](resultats/natifs-releve-7.log)) :
- [natifs-releve-1](resultats/natifs-releve-1.log), de 16:30:08 à 16:30:11 UTC : lignes repérées par question ;
- [natifs-releve-2](resultats/natifs-releve-2.log), de 16:31:08 à 16:31:09 UTC : passages entiers (mode `extraits`) ;
- [natifs-releve-3](resultats/natifs-releve-3.log), [4](resultats/natifs-releve-4.log) et [5](resultats/natifs-releve-5.log), de 16:32:35 à 16:33:29 UTC : passages que les précédents laissaient coupés (modes `complements`, `complements2`, `complements3`).

La principale était en `96f4256f` pour les journaux 1 à 4, puis en `28332116` pour le journal 5 (la session de la 07d y travaillait). Seul le point 7 du journal 1 la lit.

**Intégrité** (journal 1) :
- **Go 1.26.0** : h1 du zip recalculé, égal à son `.ziphash` (11 488 fichiers) ;
- **pip 26.0.1** : 148 fichiers de `pip/_internal` égaux à leur `RECORD`, 0 différent ;
- **bundler 2.5.22** : `dpkg -V libruby3.3`, code 0, aucun écart ;
- **npm 10.9.4 et pnpm 11.0.9** : source non contrôlée, empreintes des fichiers lus notées pour trace.

**Sources** : **L**, suivie du fichier et de la ligne, à la version dite. Go : `cmd/go/internal/`, lu dans le zip. npm : `node_modules/npm/`. pnpm : `dist/pnpm.mjs`, un seul fichier assemblé de 271 631 lignes. pip : `pip/_internal/`. bundler : `/usr/lib/ruby/3.3.0/bundler/`.

| Type | a | b | c | d | Face à la prédiction |
|---|---|---|---|---|---|
| `gomod`, Go 1.26.0, commande de Hermeto | oui | **en partie, contrôle tiers** *(échelle : voir l'erratum)*. Une empreinte de `go.sum` différente arrête tout (`SECURITY ERROR`, `modfetch/fetch.go`, l. 807 à 834 et 1063 à 1071). Un module absent de `go.sum` est contrôlé contre sum.golang.org (l. 783 à 790 et 850 à 872), puis ajouté en mémoire, sans message (l. 792 à 800). Ce contrôle tiers tombe si `GOSUMDB=off` ou si le module correspond à `GONOSUMDB` (`modfetch/sumdb.go`, l. 66, journal 6) ; Hermeto pose `GOSUMDB` et ne passe pas `GONOSUMDB`. `go mod download` sans argument n'écrit pas `go.sum` et ne s'arrête pas (`modcmd/download.go`, l. 225 à 237 et 349 à 355 ; amont : TODO #64008) | **en partie**. Les lignes `go` et `toolchain` du `go.mod` choisissent une chaîne d'outils plus récente que la locale (`toolchain/select.go`, l. 174 à 237). Une erreur au chargement du graphe des dépendances (`modcmd/download.go`, l. 157 à 162) ou à leur liste (l. 188 et 214 à 219, journaux 6 et 7) peut aussi faire changer de chaîne d'outils. Que l'exigence de version d'une dépendance produise cette erreur n'est pas relu. Avec `auto`, go cherche d'abord un exécutable de ce nom dans le `PATH` et le lance (l. 344 à 349). Sinon, il télécharge le module `golang.org/toolchain` (l. 357 à 364), dont le contrôle par sum.golang.org est imposé, sauf `GOPROXY=file://` (`modfetch/sumdb.go`, l. 35 à 47). Le reste de ce que go exécute : N | **même commande, même dossier (C) ; consommation N** *(corrigé par l'erratum)*. Hermeto recopie le `pkg/mod/cache/download` de cette commande (`gomod/main.py`, l. 552 à 560). Mais d'autres appels de go l'alimentent aussi (`go list -e -m -json`, l. 870, journal 6), et T7 et T13 ont mesuré l'arborescence de Hermeto, pas celle d'un `go mod download` seul. Le témoin est le même que pour Nix : comparer les deux arborescences | a, b, c tenues ; d démentie (prédit oui) |
| `npm`, npm 10.9.4 | oui : `npm ci` exige le verrou et ne l'écrit pas (`ci.js`, l. 44 et 52 à 54) | **en partie, silencieux** *(corrigé par l'erratum)*. Pour un paquet du verrou, `npm ci` passe à pacote `nom@adresse` et l'`integrity` du verrou (`arborist/reify.js`, l. 759 à 763 et 791 à 795, journal 6). Pour une adresse http(s), `npm-package-arg` donne le type `remote` (`npa.js`, l. 421 à 425, journal 7), et pacote choisit `RemoteFetcher` (`fetcher.js`, l. 479 et 480), sans passer par le registre ni par son propre cache (`remote.js`, l. 24 à 28). L'`integrity` est contrôlée au téléchargement par make-fetch-happen, quand elle est donnée (`make-fetch-happen/lib/remote.js`, l. 60 à 78, journal 7). Un contenu changé est refusé (M : `EINTEGRITY`, 2 sur 2, banc du 25/11 servi par HTTP avec un cache vierge, `hors_reseau.py`, l. 85 à 93). Sans `integrity` au verrou, aucun contrôle et aucun message ne sont lus. Une dépendance git perd son empreinte, avec un avertissement (`git.js`, l. 32 à 36) | **en partie**. `--ignore-scripts` coupe les scripts (`ci.js`, l. 102 à 124 ; `arborist/rebuild.js`, l. 151 à 165). Mais le `.npmrc` du projet est lu (`@npmcli/config`, l. 625 à 632). Une dépendance git qui a des scripts est préparée par `npm install --force` dans sa copie (`git.js`, l. 152 à 189), avec des options qui ne portent pas `--ignore-scripts` (`fetcher.js`, l. 99 à 121), puis son `prepare` est lancé (`dir.js`, l. 30 à 50). Que le réglage du parent passe à cet enfant : N | **non** tel quel : un cache `_cacache` rangé par empreinte (`definitions.js`, l. 312 et 313), à assembler à plat | a, c, d tenues ; b plus faible que prédit (aucun contrôle sans `integrity`) ; la dépendance git est pire que prédit (préparation par `npm install`) |
| `pnpm`, pnpm 11.0.9 | oui : `pnpm fetch` ignore le manifeste (l. 165308 et 165346) | contrôle si l'empreinte est là (M : `ERR_PNPM_TARBALL_INTEGRITY`). Un paquet sans empreinte : N. Le refus lu (l. 162436 et 162437) ne vaut que pour les `configDependencies` | **non sauf `--ignore-pnpmfile`**. Au chargement de la configuration, pnpm installe les `configDependencies`, puis charge leurs pnpmfiles et ceux du projet, `.pnpmfile.mjs` ou `.pnpmfile.cjs` (l. 270688 à 270724, 163610 à 163628). Seul `ignorePnpmfile` l'empêche (l. 270713). Ce chargement est sur le chemin commun des commandes, juste avant leur appel (l. 271102 à 271110, journal 7). Le champ `packageManager` du projet peut aussi faire télécharger et lancer une autre version de pnpm (l. 271088 à 271092) ; la valeur par défaut de `onFail` n'est pas relue | — | tenue ; les `configDependencies` et `packageManager` sont deux cas de plus |
| `pip`, pip 26.0.1 | oui | **oui** pour les lignes du verrou. Avec `--require-hashes`, une ligne sans empreinte lève `HashMissing`, une ligne non épinglée `HashUnpinned`, une adresse VCS `VcsHashUnsupported` (`operations/prepare.py`, l. 338 à 368). Le fichier est contrôlé après téléchargement (l. 122, 147 et 148, 211 à 213, 628 et 629) | **non**. Chaque candidat est préparé (`resolvelib/candidates.py`, l. 327 à 329 ; `prepare.py`, l. 657 à 663). Pour un sdist, pip installe le backend et les dépendances de construction dans un environnement isolé, par défaut (`cli/cmdoptions.py`, l. 978 à 983). Puis il lance le backend pour les métadonnées (`distributions/sdist.py`, l. 41 à 71). Ces dépendances de construction viennent de l'index **sans contrôle d'empreinte** : le sous-processus ne reçoit pas `--require-hashes` (`build_env.py`, l. 180 à 252), et la préparation interne pose `require_hashes=False` (l. 312 à 314 ; amont : « deferred for later as it'd be a breaking change »). C'est aussi une case de classe 3 | — | tenue |
| `bundler`, bundler 2.5.22 | **en partie** : `Gemfile.lock`, et le `Gemfile` | **N pour la commande fixée** *(corrigé par l'erratum)*. Avec `--no-install`, le gem est téléchargé (`source/rubygems.rb`, l. 162, puis 418 à 439 et 475 à 480), puis la méthode rend la main (l. 165) avant que son empreinte soit calculée et rangée (l. 199 ; `rubygems_gem_installer.rb`, l. 138 et 139). `bundle cache` ne fait ensuite que copier le fichier (`source/rubygems.rb`, l. 214 à 219 ; `runtime.rb`, l. 125 à 129). `download_gem` ne calcule pas d'empreinte dans les lignes lues (`rubygems_integration.rb`, l. 412 à 438, journal 7). Une comparaison entre le verrou et l'empreinte annoncée par l'index existe (`endpoint_specification.rb`, l. 138 à 140 ; `fetcher.rb`, l. 144 ; `checksum.rb`, l. 190 à 201) ; qu'elle tourne sous cette commande n'est pas lu. Le fichier téléchargé, lui, n'est comparé à rien dans les lignes lues. **Sans `--no-install`**, c'est-à-dire avec installation, le contrôle est le suivant, en partie et silencieux. Les empreintes de `CHECKSUMS` sont enregistrées (`lockfile_parser.rb`, l. 228 à 247), celle de chaque gem calculée (`checksum.rb`, l. 12 à 28). Un écart lève `ChecksumMismatchError` (l. 230 à 243 ; `errors.rb`, l. 55 à 73). Sans empreinte au verrou, celle calculée est rangée sans message (l. 245 et 246). Le réglage `disable_checksum_validation` coupe tout (l. 13 et 32), et le message d'erreur propose de le poser dans la configuration locale (`errors.rb`, l. 71 et 72) | **non**. Le `Gemfile` est évalué en Ruby (`dsl.rb`, l. 44 à 47), et les `gemspec` aussi (`dsl.rb`, l. 69 ; `bundler.rb`, l. 541 à 551 et 658 et 659). `bundle cache` passe par `Install` (`cli/cache.rb`, l. 29 à 34). `--no-install` y évite l'installation des gems du registre et des gems git (`source/rubygems.rb`, l. 165 ; `source/git.rb`, l. 204), donc la construction de leurs extensions. Dans les lignes lues, il évite aussi le contrôle du fichier : la parade à la classe 4 et ce contrôle s'excluent | — | a et c tenues ; b démentie pour la commande fixée (N) ; avec installation, b rejoint la mesure de 4.0.20 |
| `yarn` 1, `yarn` 2+, `x-uv` | N : outils absents | contrôle quand l'empreinte est là : M (yarn 1.22.22, uv 0.13.10) ; le reste N | N | — | — |
| `x-maven` *(ligne séparée par l'erratum)* | **non** : Maven n'a pas de verrou, seulement le `pom.xml`. Le banc du 25/11 a joué le greffon tiers maven-lockfile, dont le verrou ne porte pas les `.pom` (M) | jar changé embarqué sans `trustedChecksums` (M, 3.9.16) ; le reste N (outil absent) | N | — | a tenue |
| `cargo`, cargo 1.99.1 | N : binaire sans source | N | témoin H4 : le faux `rustc` n'est pas lancé (M) ; le reste N | — | — |
| `generic` | sans objet | aucun outil natif : un téléchargeur à écrire | — | — | — |

**Q5, SBOM** :
- **npm** : `npm sbom`, en CycloneDX et en SPDX (`lib/commands/sbom.js`, l. 7 et 104 à 110), présent ;
- **pnpm** : `pnpm sbom`, en CycloneDX et en SPDX, y compris depuis le seul verrou (`--lockfile-only`, l. 201684 à 201699 et 201780 à 201790), **présent : prédiction démentie** ;
- **Go, pip, bundler** : aucun fichier ne nomme sbom ni cyclonedx (journal 1). `pip lock` écrit un `pylock.toml` (`commands/lock.py`, l. 56 et 57), pas un SBOM.

Aucun de ces SBOM n'est produit ni jugé.

**Renvoi aux cases N de Hermeto** : Hermeto lance cette même commande Go. À la version lue, 1.26.0, b serait « en partie, contrôle tiers ». Et `GOTOOLCHAIN=auto` laisse le `go.mod` choisir la chaîne d'outils, cherchée d'abord dans le `PATH` ; une erreur au chargement des dépendances peut aussi la changer. Ses cases b de `gomod` et R2 restent N : Go 1.26.10, celui du service, n'est pas lu.

**Verdicts des prédictions du chiffrage** :

| Point | Verdict | Mesure |
|---|---|---|
| 1 | **Tenue pour les tâches, en partie hors d'elles** | Aucune tâche ne fait de prefetch par un outil natif de langage (journal 1, point 7). Mais la principale lance déjà ces outils hors des tâches de prefetch, comme le montrent les lignes du journal 2 (E6) : `npm ci --ignore-scripts --registry=https://registry.npmjs.org/` sur un verrou d'outillage de la 08 (`politique.sh`, l. 1629 ; en-tête, l. 65 : 90 paquets, `integrity` sha512) ; `pip install --no-index --require-hashes --no-deps` pour installer Hermeto dans son image (`Dockerfile.prefetch`, l. 24 et 25). Les trois autres fichiers sont des bancs |
| 2 | **Tenue, bundler déplacé** *(erratum)* | Service : 1 format, `go.sum` (go accepte en silence un module absent, après sum.golang.org). npm : K1 suffit. Outils lisibles : pip 0 (option stricte) ; pnpm 1, ou 0 si l'outil refuse un paquet sans empreinte (N). bundler : 1 format, mais sur la **sortie** (les `.gem` face à `CHECKSUMS`), puisque la commande fixée ne compare rien |
| 3 | **Tenue, et un cas de plus** *(erratum)* | Deux cas sans parade : le `Gemfile` évalué par bundler, et les backends des sdists de pip (`--only-binary` les éviterait en changeant la fermeture). Un troisième vient de l'erratum : chez bundler, dans les lignes lues, ne pas installer saute le contrôle du fichier. S'y ajoutent des parades lues : `GOTOOLCHAIN` (Hermeto lui-même pose `auto`), le `.npmrc` du projet, le pnpmfile et les `configDependencies`, la configuration locale de bundler |
| 4 | **Démentie** | 2 outils sur les 5 lisibles écrivent un SBOM : npm et pnpm, pas seulement npm |
| 5 | **Tenue, recomptée** *(erratum)* | Unité : les outils d'écosystème lancés pour le prefetch, yarn 1 et yarn 2+ comptés à part des deux côtés. Les runtimes (node, Python, Ruby, Java) et git sont comptés à part, pour les deux. Service : 2 outils (go, npm), autant que Hermeto (Hermeto et go, déjà dans l'image, P) ; node est un runtime à ajouter. Sur les 10 types : 10 outils, contre **6** pour Hermeto. Ce sont Hermeto et ce qu'il lance : go (`gomod/go.py`, l. 291), yarn 1 et yarn 2+ (le `yarn` du `PATH`, `yarn/utils.py`, l. 38, journal 6), cargo (`cargo/main.py`, l. 168 à 194), et Bundler, chargé par un script Ruby (`bundler/parser.py`, l. 72 ; cadre) (journal 1, point 6, C). rpm est à part |

**Chiffrage de « Natifs + contrôles »**, sur la grille de Hermeto :

| Pièce | Déjà sur la principale | Propre à Natifs + contrôles : ce qui manque | Périmètre |
|---|---|---|---|
| KT1 (= K1) | **existe**, dans la tâche Hermeto de la 06 (58 lignes). D'après l'en-tête de la tâche, chaque paquet doit être résolu sur le registre (journal hermeto-releve-4, P) : une dépendance git serait donc refusée. Le code n'est pas relu ici | le placer devant `npm ci` | service |
| KT2 | — | service : **1 format**, `go.sum`, ou accepter le contrôle de sum.golang.org comme suffisant. Outils lisibles : `pnpm-lock.yaml` (1 ou 0) ; pip, aucun (`--require-hashes`) ; bundler, `Gemfile.lock` face aux `.gem` de la sortie (1), ou l'installation, qui rouvre la classe 4 (dans les lignes lues) *(erratum)* | service et 10 types |
| KT3 | `npm ci --ignore-scripts` dans un script de la 08 (P) | Go : `GOTOOLCHAIN=local`, ou refus d'un `go.mod` qui demande plus. npm : neutraliser le `.npmrc` du projet. pnpm : `--ignore-pnpmfile`, et refus des `configDependencies`. bundler : écarter `.bundle/`. **Sans parade** : le `Gemfile` (bundler), les backends des sdists et leurs dépendances de construction sans empreinte (pip) | service et 10 types |
| KT4 | — | Go : N, même dossier que Hermeto, sans ce qu'y ajoutent ses autres appels de go ; témoin à proposer, comme pour Nix *(erratum)*. npm : assembler à plat depuis `_cacache` | service |
| KT5 | aucun SBOM de fermeture publié (cadre) | npm et pnpm ont une commande, non mesurée. Go, pip et bundler n'en ont aucune : Syft (en service, limites mesurées) ou un générateur à écrire. Hermeto en écrit un pour ses 10 types | service et 10 types |
| KT6 | l'image de prefetch a Go 1.26.10, et installe Hermeto par `pip --require-hashes`, hors réseau (P) | service : npm à ajouter, avec son runtime node. 10 types : 10 outils à installer et suivre, contre 6 *(erratum)* ; runtimes et git à part | service et 10 types |
| KT7 | **rien pour des outils natifs**. Tout est écrit pour Hermeto | tâche, politique de sortie, nom dans la porte, publication. Même analogue que KN7 : 7 étapes, 7 scripts, 88 journaux | service |
| RT | — | yarn 1, yarn 2+, cargo, uv, Maven : N (absents, ou binaire seul). Go 1.26.10 : non lu. npm : le passage de `--ignore-scripts` aux dépendances git (fermé par K1). pnpm : un paquet sans empreinte, et la valeur par défaut de `onFail`. bundler : la comparaison du verrou à l'index sous `--no-install` | — |

**Côte à côte, même grille, trois colonnes** :

| | Hermeto + contrôles | Nix + contrôles | Natifs + contrôles |
|---|---|---|---|
| Service, manques lus | K1 existe ; K2 sans format | K1 à déplacer ; aucun format | K1 à placer ; 1 format (`go.sum`), ou 0 si sum.golang.org suffit |
| Service, place dans la plateforme | **existe** | **à écrire** ; forme pour la 05 et la 06 : N | **à écrire** ; forme Go pour la 05 et la 06 : N (même dossier que Hermeto, témoin à proposer) ; npm à assembler |
| 10 types sans outil | 0 | 3 (pip, uv, Maven) | 1 (`generic` : un téléchargeur à écrire) |
| Formats de contrôle, outils lus | 2 (pnpm, bundler) | 1 ou 0 (yarn 1) | 3 au plus (`go.sum` ; `pnpm-lock.yaml` ; `Gemfile.lock`, face à la sortie) ; 5 outils non lus |
| Sans contrôle autour, ou sans parade lue | `.pom` de Maven, `GOTOOLCHAIN=auto`, `cargo vendor` | Maven construit par défaut ; `GOTOOLCHAIN` des modules N | `Gemfile` évalué ; backends des sdists de pip ; bundler : contrôle du fichier ou parade à la classe 4, pas les deux (dans les lignes lues) |
| N à lever | go, yarn 1, yarn 2+, cargo | go, pnpm, `yarn-berry-fetcher`, bundler, Maven (`buildOffline`), refus de `fetchurl` | yarn 1, yarn 2+, cargo, uv, Maven ; pnpm sans empreinte ; bundler : comparaison du verrou à l'index sous `--no-install` |
| Production du SBOM | `bom.json` pour les 10 types (C) ; forme generic non lue par Grype (M) | sbomnix présent, non mesuré (X). *Ajout du 30/11* : sur Traefik, sbomnix 1.10.0 écrit des PURL `pkg:nix` sans empreinte ; les SBOM Go et yarn viennent de CycloneDX, hors de la dérivation (T) | npm et pnpm : commande présente, non mesurée (L) ; Go, pip, bundler : aucune |
| Outils à installer et suivre (runtimes et git à part) | service 2, existants ; 10 types 6 | Nix et nixpkgs (épinglage existant) | service 2, dont npm à ajouter (et node) ; 10 types 10 |
| Entretien amont | 5 versions du 09/09 au 26/11, dont une de sécurité | 5 empreintes uniques ; une surcouche de sécurité mesurée | un amont par outil ; cadences non relevées (N) |
| Licence | GPL-3.0-only | MIT (nixpkgs), LGPL-2.1+ (Nix) | celle de chaque outil (N) |

**Ce que ce chiffrage ne dit pas** :
- les versions lues ne sont pas toutes celles qui serviraient : Go 1.26.0 contre 1.26.10, bundler 2.5.22 contre 4.0.x mesuré ;
- la source de npm et de pnpm n'est pas contrôlée ;
- le fichier assemblé de pnpm est lu par extraits ;
- aucun SBOM n'est produit ni jugé ;
- aucune heure n'est estimée, et aucun candidat n'est recommandé. Faisable n'est pas adopté.

**Erratum des verdicts et du chiffrage des natifs (16:44:11)**, sur relecture du conseiller. Les lectures ajoutées sont dans [natifs-releve-6](resultats/natifs-releve-6.log), de 16:40:08 à 16:40:09 UTC (mode `complements4`, principale alors en `21b4ba4c`). Le texte est corrigé en place ; la première version est au commit `a07d7881`.
- **Échelle de b : deux crans ajoutés**, valables pour toutes les colonnes et écrits sous l'échelle de « Hermeto aux mêmes critères » :
  - **en partie, contrôle tiers** : quand l'empreinte manque au verrou, la dépendance est contrôlée contre une base publique (sum.golang.org), puis acceptée sans message. C'est plus qu'un avertissement, et moins qu'un refus ;
  - **en partie, silencieux** : quand l'empreinte manque, ni contrôle ni message. C'est moins que « en partie », qui avertit.
- **d de Go** : « oui » disait plus que la lecture. Le dossier est celui de Hermeto, mais d'autres appels de go l'alimentent (`go list -e -m -json`), et T7 et T13 ont mesuré l'arborescence de Hermeto. C'est N, avec le même témoin que pour Nix.
- **b de npm** : « celle du registre est prise » venait du chemin du manifeste. `npm ci` passe une adresse à `RemoteFetcher`, sans passer par le registre. Sans `integrity` au verrou, rien n'est contrôlé.
- **b de bundler** : il était lu sur l'outil, pas sur la commande fixée. Avec `--no-install`, l'empreinte du fichier n'est ni calculée ni comparée, dans les lignes lues (journaux 6 et 7). La parade à la classe 4 (ne pas installer) et ce contrôle s'excluent ; KT2 de bundler devient un contrôle de la sortie. Une comparaison du verrou à l'index existe ; sous cette commande, elle reste N.
- **c de Go** : une erreur au chargement des dépendances peut aussi faire changer de chaîne d'outils (`download.go`, l. 157 à 162, 188 et 214 à 219, journaux 6 et 7) ; que l'exigence de version d'une dépendance la produise n'est pas relu. Le contrôle tiers de Go tombe avec `GOSUMDB=off`, ou pour un module couvert par `GONOSUMDB` (`sumdb.go`, l. 66).
- **Outils à suivre** : « 10 contre 5 » mêlait deux unités. Recompté avec yarn 1 et yarn 2+ à part des deux côtés, c'est 10 contre 6. Les runtimes et git sont comptés à part.
- **Tableau du propriétaire** : la colonne Natifs de « Prise en charge, par type » et des lignes transversales est remplie depuis ces verdicts. La lettre L est ajoutée à la légende. La colonne Natifs est aussi ajoutée au côte-à-côte a / b / c et au décompte par critère.
- **`x-maven`** : sa ligne est séparée, et a « non : pas de verrou » est rétabli.

**Complément de l'erratum (16:49:17)**, seconde relecture du conseiller. Les lectures ajoutées sont dans [natifs-releve-7](resultats/natifs-releve-7.log), de 16:47:11 à 16:47:12 UTC (mode `complements5`) :
- **npm, empreinte présente** : la citation du cache de pacote était fausse, car `RemoteFetcher` n'y passe pas. Le contrôle est celui de make-fetch-happen au téléchargement (l. 60 à 78), et `npm-package-arg` donne bien le type `remote` à une adresse https (l. 421 à 425). La mesure `EINTEGRITY` du 25/11 vient d'un téléchargement par HTTP avec un cache vierge, et non d'une lecture de cache : elle vaut pour ce chemin.
- **bundler** : `download_gem` ne calcule pas d'empreinte dans les lignes lues. Une comparaison du verrou à l'empreinte annoncée par l'index existe, mais elle n'est pas lue sous `--no-install`. Les phrases sur l'exclusion portent maintenant « dans les lignes lues ».
- **Go** : le changement de chaîne d'outils sans argument vient d'une erreur au chargement du graphe ou de la liste des modules (l. 157 à 162 et 188). Le lien avec l'exigence de version d'une dépendance n'est pas relu ; la cellule le dit.
- **pnpm** : la réserve sur le pnpmfile est levée. Son chargement est sur le chemin commun des commandes (l. 271102 à 271110). Un cas de plus est lu : le champ `packageManager` peut faire télécharger et lancer une autre version de pnpm (l. 271088 à 271092).
- **Erreurs de mes messages d'étape, retirées** :
  - « pnpm refuse un verrou sans `integrity` » ne vaut que pour les `configDependencies` ;
  - « npm accepte l'`integrity` du registre » est faux pour `npm ci` ;
  - « bundler absent » était faux : bundler 2.5.22 est sur le poste.

## Essais du propriétaire (test2) : CycloneDX, Nix et sbomnix à la place de Hermeto, témoins sur Traefik (30/11/2026, consigné à 21:19:18 UTC)

**Demande du propriétaire**, citée telle quelle :

> je pense qu'on pourrait remplacer completement hermeto avec :
> * cyclonedx (mode app et bin) : app pour sbom source et bin pour le binaire livré (avec ses plugin comme https://github.com/CycloneDX/cyclonedx-gomod par exemple)
> * nix pour le build en reprenant les fichiers lock et sbomnix pour le source build provenant de nix (à fusionner avec celui de cyclonedx ?)
> * on a les licences et les arretes qui sont gérées par rapport à hermeto
> * Tu peux analyser le répertoire […] où j'ia fais quelques tests

Puis, après une première lecture : « oui pour builder traefik ça a fonctionné mais je n'ai pas terminé les tests pour deb/rpm qui restent à faire. Le but est de vérifier effectivement si ça pourrait completement remplacer hermeto et au gagne au passe l'arbre de dépendances complet (dépendances directes et indirectes) et les licences ».

Les témoins ont été lancés sur ses accords successifs : « Oui, installer » (`cyclonedx-gomod`), « Oui, yarn par Nix », « Oui, lancer le plugin » (téléchargement et exécution du plugin yarn de CycloneDX), puis « Oui, consigner ».

**Cadre.** C'est une évaluation, menée sur **un seul projet** (Traefik `8fcaa7cd`) et **deux types**, `gomod` et yarn 4. Rien n'est posé sur la principale, ni dans la porte, ni dans la 07d. **Aucune recommandation.** Les essais deb et rpm sont ceux du propriétaire, et ils ne sont pas terminés.

**Traçabilité** :
- La **lecture** des essais et les **comparaisons** sont rejouées par [test2-releve.sh](test2-releve.sh), en lecture seule. Le journal [test2-releve-2](resultats/test2-releve-2.log) couvre 21:15:21 à 21:15:47 UTC. Le journal [test2-releve-1](resultats/test2-releve-1.log) (21:14:31 à 21:15:02 UTC) a échoué sur les deux SBOM de Hermeto, qui n'ont pas de `metadata.component`. Le script a été corrigé, et le reste des deux journaux est identique.
- Les **témoins** (constructions, plugin) sont archivés tels qu'ils ont tourné dans [test2-temoins/](test2-temoins/) : scripts, expressions Nix, `missing-hashes.json`, petits journaux et trois fichiers de prédictions et verdicts.
  - Leurs **sorties lourdes** (SBOM, listes) restent dans `~/.cache/supply-chain-argo-l3/test2-temoin/`. Leur sha256 est dans `MANIFESTE-cache-sha256.txt`.
  - **Écart de protocole** : les prédictions ont été horodatées par `date -u` **hors de git**, avant chaque passage, puis complétées par les verdicts dans les mêmes fichiers. Elles n'ont pas été commitées avant les passages, comme le veut l'usage de ce dossier.
- **Sources** : la lettre **T** est ajoutée à la légende du tableau des candidats.
  - Les chemins du store cités n'ont pas de racine de ramasse-miettes.
  - Les outils de Nix viennent de nixpkgs `9de57ddb`, celui du flake du propriétaire, et non de `0dc498bf` (lettre X).

### Lecture des essais du propriétaire (journal 2)

| SBOM | Composants | Avec licence | Avec empreinte | Arêtes | Directes |
|---|---|---|---|---|---|
| Hermeto, Go (`bom.json`) | 3289 (PURL golang, paquets compris) | 0 | 0 | 0 | — |
| Hermeto, yarn | 662 | 0 | 0 | 0 | — |
| `cyclonedx-gomod app` | 368 | 361 | 367 | 2697 | 115 |
| `cyclonedx-gomod bin` | 367 | 0 | 366 | 367 (plat) | 367 |
| plugin yarn de CycloneDX 3.4.0 | 661 | 661 | 0 | 1688 | 46 |
| `sbomnix --buildtime` 1.10.0 | 1057 (`pkg:nix`) | 169 | 0 | 5675 | 5 |

- **Licences** :
  - **Go** : ce sont des détections de go-license-detector (seuil 0,85), que `-assert-licenses` (`run.sh` l. 243) écrit comme des licences, sans mention de reconnaissance. Il en manque 7 : 5 modules alibabacloud, `std` et le module local.
  - **yarn** : les licences sont déclarées par les paquets eux-mêmes.
- **Arbre Go** :
  - tous les composants sont atteignables depuis la racine ;
  - les arêtes sont les `require` de `go.mod` : 2692 sur 2697 se retrouvent dans `go mod graph`, et les 5 autres viennent de deux remplacements (`containous/*`) et de `std` ;
  - `go.mod` déclare 122 directs. 112 se retrouvent, 2 sous leur nom de remplacement, et 8 sont absents de `app` (dont `testcontainers-go`, `tidwall/gjson`, `gateway-api/conformance`) ;
  - rien ne marque une dépendance « directe » en clair : c'est sa position dans l'arbre.
- **Portée Go**, sur trois niveaux :
  - la liste de construction de Go (`go list -m -e all`, hors réseau) compte 904 lignes, dont 492 non résolues ;
  - Hermeto liste 412 modules, dont 410 téléchargés ; les 2 autres sont le module principal et le module local *(corrigé par l'erratum plus bas)* ;
  - `app` décrit ce qui est lié dans `cmd/traefik` en linux/amd64 : 366 de ces modules, plus `std` et le module local. 44 modules téléchargés sont hors de `app` (journal 3, section 4).
  - Hermeto est en 0.65.1 d'après le rapport du propriétaire (journal 3, section 11), ce qui n'est pas vérifié ici ; la colonne C du tableau lit 0.64.0.
- **Empreintes Go** : les « SHA-256 » de `app` sont les h1 de `go.sum`, décodés (366 sur 366, 1 composant absent de `go.sum`). L'accord entre `app` et `bin` montre que les deux viennent du même `go.sum`. Il ne montre pas que le contenu téléchargé a été contrôlé.
- **Hermeto restait dans la boucle des essais** :
  - par défaut, `run.sh` prend le cache de modules de Hermeto (l. 51-52) ;
  - l'interface décrite est `hermeto-src/webui` (manifeste du pipeline) ;
  - le cache yarn du flake (`nix-inputs/yarn-cache`) est celui de Hermeto, à `diff -rq` près vide.
- **Le binaire décrit n'est pas celui de Nix** :
  - `bin.cdx.json` décrit `traefik-clean` (`84f4e36c…`, 298 771 095 octets), construit par `go build` hors de Nix ;
  - le binaire Nix du flake est `f6816053…` (216 373 808 octets), en mode `vendor` de `buildGoModule`. Ses informations de construction n'ont ni h1 ni `vcs`.
- **sbomnix** : les modules Go y sont un seul composant sans version ni empreinte (`traefik-3.0.0-nix-go-modules`).

### Témoins Go (prédictions et verdicts : `test2-temoins/go-predictions-et-verdicts.md`, 20:23 à 20:39 UTC)

- **`cyclonedx-gomod` 1.12.0** vient du cache binaire de nixpkgs ; il se déclare `v0.0.0-unknown`. C'est le même binaire que celui du propriétaire (même SHA-256).
- **Sur le `vendor` de Nix**, sans dépôt git, réseau coupé et cache de modules vide :
  - `app` échoue sur `go mod graph`, qui demande le `go.mod` de chaque dépendance ;
  - `bin` sur le binaire `f6816053…` donne 367 composants, 0 empreinte et une version nulle.
- **Avec `proxyVendor`** (option de `buildGoModule`, dans une expression séparée qui ne touche pas au flake du propriétaire) :
  - la sortie de la FOD a la forme de `cache/download`. Ses `.zip` (410), `.ziphash` (410) et `.mod` (1501) sont identiques à ceux du cache de Hermeto, de même que ses 410 `.info` ; Hermeto a un `.info` de plus (journal 2, section 6) ;
  - `nix build --rebuild` redonne la même empreinte, de 20:54:29 à 20:55:12 UTC (script `test2-yarn-compl.sh`, sans prédiction écrite, voir l'erratum) ;
  - le contrôle de `go.sum` dans la FOD n'est pas lu (N). *(Mesuré le 01/12, GS2 : go refuse un `go.sum` altéré dans la FOD, « SECURITY ERROR » ; voir « Cases N : verdicts ».)*
- **`app` sur ce cache seul**, réseau coupé, est **identique** à celui du propriétaire : 368 composants sur 368 (empreinte et licence comprises), 2697 arêtes sur 2697. Il faut toutefois :
  - un dépôt git, car `app` exige une version du module principal et n'offre aucune option pour la donner. Le témoin a ajouté le `.git` du clone du même commit ;
  - le contrôle d'arbre de `run.sh`, pour relier ce checkout à la source de Nix.
  - **Écart de protocole** : le second passage a repris un cache de modules extrait au premier, venu du même cache de Nix, réseau coupé.
- **`bin` sur le binaire Nix `proxyVendor`** (`8a6a8bf6…`, 216 407 408 octets) concorde avec `app` sur 366 modules. Il reste plat et sans licence, avec une version nulle, faute de `vcs`. Le `check.js` du propriétaire le refuserait d'après ses lignes 247-248 (lu, non lancé).
- **`mod -test`** échoue hors réseau : il lance `go list -m all`, et 492 modules ne sont dans aucun cache, ni celui de Nix ni celui de Hermeto. L'arbre obtenu est donc celui du produit, pas celui de tout ce qui est récupéré.

### Témoins yarn 4 (`test2-temoins/yarn-predictions-et-verdicts.md`, 20:45 à 20:55 UTC)

- **Outils** : `fetchYarnBerryDeps` et `yarnBerryConfigHook` de nixpkgs `9de57ddb`, avec yarn 4.19.0 modifié pour fonctionner hors ligne (le projet épingle 4.18.1) et yarn-berry-fetcher 1.3.2. Tout vient du cache binaire.
  - **Lu dans l'outil** : il refuse une archive dont l'empreinte diffère de celle du verrou ou de `missing-hashes`. Aucun témoin d'altération n'a été lancé (N). *(Lancé le 01/12, YA2 et YA4, sur un petit projet fait à la main : refus, « got wrong hash », pour le verrou comme pour `missing-hashes` ; voir « Cases N : verdicts ».)*
  - **Adresses** : l'outil construit ses URL sur registry.npmjs.org ; un registre privé reste N. *(Mesuré le 01/12, YR : le registre de `.yarnrc.yml` ne reçoit aucune requête, l'outil télécharge depuis registry.npmjs.org ; voir « Cases N : verdicts ».)*
- **`missing-hashes`** : la commande tourne hors de toute dérivation, avec réseau. Elle télécharge les 45 paquets npm sans checksum dans le verrou et en calcule l'empreinte. Rien ne compare cette empreinte à une référence : c'est une **confiance au premier téléchargement**.
  - La 46e entrée sans checksum est un `patch:` de fsevents (macOS), que l'outil exclut.
  - Les 3 paquets natifs linux-x64 (rolldown, unrs-resolver, lightningcss), **installés pour cette plateforme**, ont l'empreinte des zips de Hermeto. Cela montre seulement que le registre a servi deux fois les mêmes octets.
- **Le cache de Nix** compte 661 zips (691 Mo, contre 345 Mo chez Hermeto), tous à une empreinte attendue :
  - les noms diffèrent de ceux de yarn et de Hermeto ;
  - par contenu, 619 sont communs avec Hermeto ;
  - 42 sont propres à Nix : les binaires des autres plateformes ;
  - 3 sont propres à Hermeto : les `patch:` intégrés à yarn (typescript, resolve ×2), que yarn reconstruit à l'installation (« 3 packages were added ») ;
  - `--rebuild` redonne la même empreinte, le même soir.
- **L'interface web** construite par Nix seul est identique à celle du flake : 26 fichiers, `diff -r` vide.
  - Le binaire `proxyVendor` qui l'embarque a le même SHA-256, `8a6a8bf6…`. Ce résultat découle du précédent : ce n'est pas une preuve de plus.
  - **Scripts de paquets** : aucun n'a tourné (YN0004), parce que le projet a `enableScripts: false`. Sans ce réglage, la seconde installation du crochet les lancerait.

### Témoin du SBOM yarn (`test2-temoins/plugin-predictions-et-verdicts.md`, 21:00 à 21:04 UTC)

- **Le plugin** `@cyclonedx/yarn-plugin-cyclonedx` 3.4.0 a été téléchargé par `curl`.
  - Son sha512 est égal à l'`integrity` du registre : tarball et métadonnées viennent du même registre. Sa signature et son attestation ne sont pas vérifiées (N).
  - **Mode de lancement** : son point d'entrée lance `yarn cyclonedx`. Il a été lancé **directement**, et non par `yarn dlx`, avec le yarn 4.19.0 hors ligne, un `HOME` privé et le réseau coupé.
- **Résultats** :

  | Essai | Cache de départ | Résultat |
  |---|---|---|
  | C1 | sortie brute de la FOD (661 zips), sans installation | aboutit ; **0 ligne de différence** avec le SBOM du propriétaire (document trié, sans numéro de série, horodatage ni outils) ; 661 licences, 1688 arêtes, 46 directes |
  | B | cache après installation, puis complété (665 zips) | aboutit, identique |
  | A | cache laissé par l'installation (622 zips) | échoue : « Missing sources for @rolldown/binding-android-arm-eabi@npm:1.2.15 » |
  | C2 | projet `hermeto-src/webui` du propriétaire (622 zips de Hermeto) | échoue de la même façon |

- **Le plugin lit le manifeste de chaque paquet du verrou, y compris ceux des autres plateformes.**
  - **Côté Nix**, ces 42 paquets sont dans le cache, contrôlés seulement par `missing-hashes`. Le SBOM doit tourner sur une copie de la sortie brute, hors de la construction, car le crochet de nixpkgs retire ces archives à l'installation. Le plugin dans une dérivation reste N. *(Mesuré le 01/12, YP : dans le bac à sable, même SBOM que le propriétaire, 0 ligne ; voir « Cases N : verdicts ».)*
  - **Côté Hermeto**, ils sont absents du cache. Le passage du propriétaire, réseau ouvert, les a donc obtenus en ligne au moment du SBOM, sans checksum du verrou. La manière exacte reste N. Les licences de ces 45 paquets dans sa référence (34 MIT, 11 MPL-2.0) sont égales à celles du témoin. Les octets des 42 paquets d'autres plateformes ne sont pas comparés ; ceux des 3 paquets linux-x64 l'ont été.

### Ce que ces témoins établissent, sur Traefik seulement

- **Ce qui marche sans Hermeto.** Pour Go et yarn 4, la récupération et la construction sont faites par Nix, et les SBOM par CycloneDX, avec l'arbre et les licences de la référence du propriétaire. Le binaire a le même SHA-256 (`8a6a8bf6…`) que celui dont l'interface venait du cache yarn de Hermeto.
- **Conditions** :
  - `proxyVendor` pour Go ;
  - `app` lancé hors de la dérivation, sur un checkout git du même arbre ;
  - le SBOM yarn produit sur la sortie brute du cache yarn de Nix.
- **Limites** :
  - **45 empreintes yarn** sont prises au premier téléchargement ;
  - **trois valeurs sont à refaire** à chaque changement de verrou : `vendorHash`, l'empreinte du cache yarn et `missing-hashes.json` ;
  - le cache yarn pèse le double ;
  - `bin` est plat, sans licences ni version ;
  - le SBOM yarn n'a pas d'empreinte ;
  - le SBOM de toute la fermeture Go (`mod -test`) échoue hors réseau.
- **Pas mesuré** :
  - les 8 autres types, deb et rpm ;
  - la place dans la plateforme (tâche, porte, publication) ;
  - la lecture par Grype du SBOM fusionné du propriétaire, avec ses composants imbriqués ;
  - le lien entre le SBOM yarn et l'artefact livré ;
  - la consommation de la sortie `proxyVendor` par la 05 et la 06 (T7, T13).

### Corrections des messages de la session

- **Licences Go de `app`** : 361 composants sur 368, et non 362. Le premier compte incluait la racine.
- **Les 3 paquets natifs linux-x64** sont « installés pour cette plateforme » ; le mot « tournent » est retiré, rien d'autre n'ayant été observé.
- **« L'interface web décrite vient de `hermeto-src/webui` »** était incomplet : le cache de Hermeto ne suffit pas à produire ce SBOM hors réseau (C2).
- **« `vendorHash` calculé une fois »** : `--rebuild` l'a depuis redonné à l'identique, le même soir.
- **Le rapport Nix du propriétaire** attribue aussi le cache yarn de son flake à des liens durs vers le cache Bazel (§ 9.2) ; ce cache est celui de Hermeto, octet pour octet.

### Modifications en place

- Légende du tableau des candidats : lettre **T**.
- Tableau « Prise en charge, par type », colonne Nix : lignes `gomod` et `yarn`.
- Ligne « Fermeture consommable par les chaînes en service », colonne Nix.
- Les deux lignes « Production du SBOM » (côte-à-côte de Nix, et côte-à-côte à trois colonnes), colonne Nix.

### Ce qui reste sur le poste

- **Store Nix**, sans racine de ramasse-miettes :
  - `cyclonedx-gomod` 1.12.0 (20 Mo) ;
  - les outils yarn de nixpkgs ;
  - la sortie `proxyVendor` (374 Mo) ;
  - le cache yarn (692 Mo) ;
  - l'interface web ;
  - deux copies du binaire `8a6a8bf6…` (216 Mo chacune).
- **`~/.cache/supply-chain-argo-l3/test2-temoin/`** : `sorties/`, `plugin-dl/` (le paquet téléchargé), les deux expressions Nix et `missing-hashes.json`.
- **`~/test2`** : non modifié depuis le début de la lecture (journal 2, section 10).

### Erratum de la section (30/11/2026, 21:23:31 UTC), sur relecture du conseiller

La section ci-dessus est corrigée en place ; sa première version est au commit `660f0a82`. Le journal [test2-releve-3](resultats/test2-releve-3.log) ajoute deux sections au relevé : la répartition des entrées propres à Hermeto (section 4) et les extraits des sources lues (section 11). Ses autres sections sont celles du journal 2.

- **« 46 modules récupérés hors de `app` » était faux, ici comme dans deux messages de la session.**
  - Parmi les 46 entrées propres à Hermeto, 44 sont des modules téléchargés (un `.zip`).
  - Les 2 autres sont le module principal et le module local, sans `.zip`.
  - Hermeto liste 412 modules, dont 410 téléchargés.
- **Un témoin n'était pas archivé.**
  - Le script `test2-yarn-compl.sh` a lancé la reconstruction de la FOD Go (20:54:29 à 20:55:12 UTC) et relu le journal de l'interface. Il a été écrit après la copie des scripts dans `sorties/`, donc oublié par l'archivage. Il est maintenant dans `test2-temoins/`.
  - Cette reconstruction n'avait ni prédiction ni verdict écrits ; seul `c1-gomod-rebuild.log` en garde la trace.
  - La phrase « scripts tels qu'ils ont tourné » ne valait donc pas pour lui.
- **Des lectures de source n'avaient pas d'extrait journalisé.** Le journal 3, section 11, les extrait maintenant :
  - dans yarn-berry-fetcher : le refus d'une empreinte fausse (`cache/fetch.rs`, l. 133 à 137), les entrées exclues et l'adresse npm (`main.rs`, l. 363 et 376) ;
  - dans le crochet de nixpkgs : les deux installations (l. 78 à 84) ;
  - dans l'aide de `cyclonedx-gomod` : les licences en « evidence », `-assert-licenses`, le seuil 0,85 et `-test`.
  - Le nom go-license-detector vient du README amont de `cyclonedx-gomod`, lu le 30/11 par `gh`, sans journal.
- **Bornes ajoutées** :
  - la version 0.65.1 de Hermeto est celle qu'annonce le rapport du propriétaire, non vérifiée ;
  - Nix a 410 `.info`, tous identiques ; Hermeto en a un de plus ;
  - les octets non comparés sont ceux de 42 paquets, et non 45.
- **Avant toute poussée**, le propriétaire devrait relire cette section : elle rend lisibles par tous ses essais privés et une correction de son rapport.

## CycloneDX et Nix pour les types sans témoin, à sec : cadrage et prédictions (30/11/2026, 21:29:17 UTC)

**Demande** : « continue », après la consignation de la section test2. Cette section n'annonçait pas d'étape suivante.

**Lecture retenue** : passer sur papier les types qui n'ont pas de témoin.
- La question du propriétaire est de « completement remplacer hermeto ». Seuls `gomod` et yarn 4 ont un témoin.
- Les autres points « Pas mesuré » de la section test2 restent pour plus tard : la lecture par Grype du SBOM fusionné, et la consommation par la 05 et la 06.

**Cadre** :
- **Types lus** : `npm`, `pnpm`, yarn 1, `cargo`, `pip`, `x-uv`, `bundler`, `x-maven` et `generic`.
- **deb et rpm** restent N : ce sont les essais du propriétaire.
- **Rien n'est installé ni construit.** `nix build` ou `nix shell` d'un générateur vaudrait installation.
- **Aucune recommandation.**

**Relevé** : `cdx-types-releve.sh`, journal `resultats/cdx-types-releve-1.log`. Il lit :
- **nixpkgs `9de57ddb`**, celui du flake du propriétaire, déjà dans le store, par `grep` ;
- **les sources amont des générateurs**, par `gh`, à une étiquette dite, avec leurs extraits dans le journal ;
- **le modèle de SBOM** de la copie de Hermeto 0.64.0 (C) ;
- **`~/test2`**, pour vérifier qu'il n'est pas modifié, car le propriétaire peut y travailler.

**Lettre K**, à ajouter à la légende : lu le 30/11 dans nixpkgs `9de57ddb`, ou dans la source amont d'un générateur à l'étiquette dite (journal cdx-types-releve). Une case K dit « lu », jamais « marche ». Les témoins Go et yarn ont chacun montré des conditions que la lecture ne montrait pas.

**Quatre faits par type, gardés séparés** :
1. **Récupérateur** : ce que nixpkgs `9de57ddb` offre pour récupérer depuis le verrou. La colonne X a été lue à `0dc498bf` : elle est relue, pas reprise.
2. **Générateur** : quel générateur CycloneDX, et s'il est empaqueté à `9de57ddb`.
3. **Besoins** : ce qu'il lui faut pour tourner. Verrou seul, arbre installé, checkout, outil de l'écosystème (critère c), réseau.
4. **Sortie** : ce qu'il écrit. Arêtes, licences (déclarées ou détectées), empreintes.

**Prédictions**, écrites avant toute lecture de ce passage :

| Type | 1. Récupérateur | 2. Générateur | 3. Besoins | 4. Sortie |
|---|---|---|---|---|
| `npm` | `importNpmLock` (une empreinte par paquet) et `fetchNpmDeps` (une seule), comme à `0dc498bf` | `@cyclonedx/cyclonedx-npm`, non empaqueté (incertain) ; `cdxgen` empaqueté | lance `npm ls` : npm requis ; arbre `node_modules` par défaut ; une option lit le verrou seul | arêtes ; licences déclarées, depuis l'arbre installé seulement ; empreintes : `integrity` du verrou |
| `pnpm` | `fetchPnpmDeps`, une seule empreinte | aucun générateur pnpm dans l'organisation CycloneDX hors de `cdxgen` ; `cyclonedx-npm` refuse un projet pnpm | `cdxgen` lit `pnpm-lock.yaml` ; licences : arbre installé ou réseau | arêtes et empreintes du verrou ; licences N sans réseau |
| yarn 1 | `fetchYarnDeps` et `yarnConfigHook` | le plugin yarn de CycloneDX exige yarn 2 ou plus ; aucun générateur dédié à yarn 1 ; `cdxgen` lit `yarn.lock` v1 | `cdxgen` : le verrou ; licences : arbre installé ou réseau | arêtes ; empreintes `integrity` ; licences N sans réseau |
| `cargo` | `importCargoLock` (une par crate), `fetchCargoVendor` (une seule) | `cargo-cyclonedx`, empaqueté | lance `cargo metadata` : cargo requis, avec les sources des crates (vendor de Nix) ; hors réseau ainsi | arêtes ; licences déclarées (`license` des `Cargo.toml`) ; empreintes : checksum de `Cargo.lock` (incertain) |
| `pip` | aucun lecteur de verrou, comme à `0dc498bf` | `cyclonedx-py`, empaqueté | mode `environment` : un environnement installé ; mode `requirements` : le fichier seul | `environment` : arêtes et licences déclarées, sans empreinte ; `requirements` : plat, sans licence, empreintes des `--hash` |
| `x-uv` | aucun (uv2nix hors de nixpkgs) | pas de mode uv dans `cyclonedx-py` ; `uv export --format cyclonedx1.5` existe en préversion, uv empaqueté | `uv export` : le verrou seul, hors réseau (incertain) | arêtes ; pas de licence ; empreintes N |
| `bundler` | `bundlerEnv` exige un `gemset.nix` ; rien ne lit `Gemfile.lock` seul | `cyclonedx-ruby`, non empaqueté | lit `Gemfile.lock`, puis interroge rubygems.org pour chaque gem : réseau requis | liste plate ; licences et empreintes venues du registre |
| `x-maven` | `buildMavenPackage`, une seule empreinte, `mvn package` dans la dérivation qui télécharge par défaut | `cyclonedx-maven-plugin` ; pas un paquet de nixpkgs : Maven le récupère comme plugin | Maven et un dépôt local complet ; le `pom.xml` du projet est évalué ; le plugin doit être dans la dérivation qui télécharge | arêtes ; licences déclarées (POM) ; empreintes calculées sur les jars |
| `generic` | `fetchurl`, une empreinte par adresse | aucun : pas d'écosystème | — | un SBOM écrit à la main, ou celui de sbomnix |

Deux prédictions transversales :
- **H1, Hermeto** : le modèle de SBOM de Hermeto 0.64.0 n'a aucun champ de licence ni d'arête, pour aucun type. L'écart « 0 licence, 0 arête » mesuré sur Go et yarn vaudrait donc pour tous les types (C).
- **S1, sbomnix** : un récupérateur à une empreinte par paquet (`importNpmLock`, `importCargoLock`, `fetchurl`) donne un composant par paquet dans sbomnix, mais avec un PURL `pkg:nix` seulement.

## CycloneDX et Nix pour les types sans témoin, à sec : verdicts (30/11/2026, 21:43:44 UTC)

Les prédictions ci-dessus sont au commit `807f80d1` (21:29:17 UTC), avant toute lecture de ce passage. Avant elles, seul le chemin de nixpkgs `9de57ddb` dans le store avait été cherché.

**Relevé** : [cdx-types-releve.sh](cdx-types-releve.sh), sept journaux (les journaux 5 à 7 viennent de l'erratum plus bas). Chacun relance tout le script. Les fichiers amont sont lus une fois, gardés dans `~/.cache/supply-chain-argo-l3/cdx-types/amont`, et leur sha256 est écrit à chaque extrait.
- [Journal 1](resultats/cdx-types-releve-1.log), 21:36:09 à 21:36:52 UTC : première lecture.
  - Sa section 5 compte 437 entrées de `~/test2` sans écarter `.bazel-cache` (voir plus bas).
  - `docs/reference/cli.md` d'uv n'a pas pu être lu.
- [Journal 2](resultats/cdx-types-releve-2.log), 21:38:27 à 21:38:50 UTC :
  - les en-têtes de licence Apache sont écartés des extraits, car ils masquaient d'autres lignes ;
  - la section 5 est corrigée ;
  - la section 6 ajoute des plages lues autour des lignes du journal 1.
- [Journal 3](resultats/cdx-types-releve-3.log), 21:39:30 à 21:39:54 UTC : section 7, compléments.
- [Journal 4](resultats/cdx-types-releve-4.log), 21:40:55 à 21:41:13 UTC : section 8, compléments. Ses sections 0 à 7 sont celles du journal 3, à l'heure près (comparaison journalisée au journal 5, section 9).
  - Une lecture de `builders.ts` de cyclonedx-npm (l. 500 à 530), sur la copie gardée, a précédé ce journal. Le journal 4 la reprend (section 8).
  - Un second fichier d'uv, `commands/project/export.rs`, n'a pas pu être lu. Ce qu'on en attendait est lu ailleurs.
- [Journal 5](resultats/cdx-types-releve-5.log), 21:46:07 à 21:46:38 UTC : section 9, dates de publication et étiquettes de chaque dépôt, étiquette v1.2.0 de cyclonedx-ruby-gem, comparaison des journaux 3 et 4. Le README de cyclonedx-node-module n'a pas pu être lu, faute de la bonne branche.
- [Journal 6](resultats/cdx-types-releve-6.log), 21:46:59 à 21:47:32 UTC : section 10, âge des étiquettes de cyclonedx-ruby-gem et README de cyclonedx-node-module.
- [Journal 7](resultats/cdx-types-releve-7.log), 21:47:56 à 21:48:35 UTC : section 11, `pnpm sbom` et branche `master` de cyclonedx-ruby-gem.

**`~/test2`** : 0 entrée modifiée hors de `.bazel-cache` depuis 19:57:00 UTC (journal 4, section 5).
- Les 437 entrées sont toutes sous `.bazel-cache`. Elles sont nées le 28/11 entre 21:38:00 et 21:38:01 UTC, et Bazel les date de 2036 (journal 3, section 7).
- Le relevé test2 écartait déjà ce dossier ; le journal 1 de ce passage ne l'écartait pas.

### Verdicts par type (K, sauf mention)

**`npm`**
- **Récupérateur** : tenue.
  - `importNpmLock` fait un `fetchurl` par paquet, avec `hash = module.integrity` (l. 53 à 56).
  - Une dépendance git passe par `fetchGit`, au commit du fragment s'il y en a un (l. 60 à 72). Tout autre schéma est refusé.
  - `fetchNpmDeps` donne une seule empreinte.
- **Générateur** : tenue.
  - `@cyclonedx/cyclonedx-npm` 7.0.1 : aucun fichier de nixpkgs ne le nomme.
  - `cdxgen` 13.7.0 est empaqueté. Son dépôt est `cdxgen/cdxgen`, **hors de l'organisation CycloneDX** : c'est le nom que l'API sert pour `CycloneDX/cdxgen`, et c'est le propriétaire écrit dans la recette.
- **Besoins** : tenue.
  - Il lance `npm ls --json --long --all` (l. 126 à 142), par node sur le `npm-cli.js` du système. Sans npm, il s'arrête sur « Missing system NPM » (`npmRunner.ts`, l. 136 à 138).
  - L'option `--package-lock-only` existe (README, l. 90 et 91).
- **Sortie** : en partie.
  - **Arêtes** : oui, l'arbre de `npm ls`.
  - **Licences** : déclarées. Elles viennent du `package.json` installé, ou, en mode verrou seul, du champ `license` que rend `npm ls` (l. 350, 437 à 461). Que `npm ls` le rende sans `node_modules` reste N.
  - **Empreintes** : démentie. L'`integrity` va sur la référence externe « distribution », pas sur le composant. Le code dit lui-même que ce n'est pas l'empreinte du fichier (l. 509 à 527). *(Borne ajoutée par l'erratum : lu dans les fichiers de cyclonedx-npm seulement ; la bibliothèque `@cyclonedx/cyclonedx-library`, qui construit le composant, n'est pas lue.)*

**`pnpm`**
- **Récupérateur** : tenue.
  - `fetchPnpmDeps` lance `pnpm install --frozen-lockfile --ignore-scripts` sur le registre `NIX_NPM_REGISTRY`, et donne une seule empreinte.
  - `fetcherVersion` est obligatoire : les versions 1 et 2 sont retirées en 26.11, et la 3 est refusée pour pnpm 11.
- **Générateur** : démentie *(corrigé par l'erratum)*.
  - Aucun des 57 dépôts non archivés de CycloneDX ne porte pnpm dans son nom (journal 4, section 8 ; noms seuls).
  - Mais le méta-paquet `cyclonedx-node-module` de l'organisation désigne, pour pnpm, la **sous-commande native `pnpm sbom`** (README, l. 17 à 21 ; journal 7, section 11). Pour npm et yarn, il désigne `cyclonedx-npm` et le plugin yarn.
  - `cdxgen` nomme aussi pnpm (`PROJECT_TYPES.md`, l. 16), hors de l'organisation.
  - Que `cyclonedx-npm` refuse un projet pnpm reste N : son README ne nomme pas pnpm.
- **`pnpm sbom`**, lu dans pnpm v12.23.0 (dernière publiée), sur l'implémentation TypeScript du dossier `pnpm11/deps/compliance/sbom` (journal 7, section 11) :
  - il parcourt le verrou, et a une option de verrou seul (`collectComponents.ts`, l. 29 à 66) ;
  - les licences viennent du manifeste et des fichiers de chaque paquet (`getPkgMetadata.ts`, l. 45 à 68) ;
  - les arêtes sont écrites (`serializeCycloneDx.ts`, l. 24 et 36) ;
  - l'`integrity` du verrou va sur la référence « distribution », comme chez cyclonedx-npm (l. 73 à 81) ;
  - il écrit aussi du SPDX 2.3.
- **Restent N pour `pnpm sbom`** :
  - l'implémentation Rust (`pnpm/crates/cli/src/cli_args/sbom*`), non lue ;
  - la présence de la commande dans les pnpm de nixpkgs (10.29.2 à 12.9.0) ;
  - les licences en mode verrou seul, et l'endroit où il lit les manifestes (store ou `node_modules`).
- **Besoins (`cdxgen`)** : en partie. Lus dans sa documentation, pas dans son code.
  - `cdxgen` installe les dépendances par défaut : `--install-deps` vaut true « for some projects » (`CLI.md`, l. 431 et 432), avec au plus 2 `npm install` (`NPM_INSTALL_COUNT`).
  - Les licences npm viennent du registre avec `FETCH_LICENSE` (`ENV.md`, l. 44).
  - Sans réseau ni installation : N.
- **Sortie (`cdxgen`)** : N. Ce point n'est pas lu.

**yarn 1**
- **Récupérateur** : tenue. `fetchYarnDeps` donne une seule empreinte. À l'intérieur :
  - l'`integrity` est contrôlée avec son algorithme ; à défaut, le sha1 du fragment d'URL (`index.js`, l. 120 à 139) ;
  - sans empreinte, il avertit, sans refuser (l. 56 et 57) ;
  - une adresse `file:` est ignorée, avec un avertissement (l. 141).
- **Générateur** : tenue.
  - Le plugin yarn 3.4.0 exige yarn 4 ou plus (`engines`, l. 115). Ses versions plus anciennes couvrent yarn 3 et au-delà (README, l. 24 à 26).
  - `cdxgen` traite les verrous de yarn 1, d'après une note sur les espaces de travail (`PROJECT_TYPES.md`, l. 101).
  - *(Ajout de l'erratum)* Le méta-paquet `cyclonedx-node-module` ne désigne, pour yarn, que le plugin (README, l. 21). Rien n'y vise yarn 1.
- **Besoins et sortie** : comme pnpm, par `cdxgen`. N.

**`cargo`**
- **Récupérateur** : tenue.
  - `importCargoLock` fait un `fetchurl` par crate, au checksum du verrou. Une crate sans checksum est refusée (l. 155 à 161). Les crates git passent par `outputHashes`.
  - `fetchCargoVendor` exige une seule empreinte.
- **Générateur** : tenue. `cargo-cyclonedx` 0.5.10, dans l'organisation CycloneDX, est empaqueté.
- **Besoins** : en partie.
  - Il lance `cargo metadata` (`main.rs`, l. 162 à 190). Ses options sont les features et `--filter-platform`, sans `--offline`, `--locked` ni `--frozen`. Cargo est donc requis.
  - Qu'il tourne hors réseau avec le vendor de Nix reste N : cela dépend de la configuration de cargo.
- **Sortie** : tenue.
  - **Arêtes** : oui (l. 207).
  - **Licences** : déclarées. C'est le champ `license`, analysé comme une expression SPDX (l. 418 à 438).
  - **Empreintes** : les SHA-256 de `Cargo.lock` (l. 140 à 152, 1015 à 1042). Sans `Cargo.lock`, il avertit et n'en écrit aucune.

**`pip`**
- **Récupérateur** : tenue. Aucun lecteur de verrou n'a été trouvé, dans ces limites *(bornes précisées par l'erratum)* :
  - `uv.lock`, `poetry.lock`, `pylock.toml` et `requirements.txt` ont été cherchés dans trois dossiers seulement : `pkgs/build-support`, `pkgs/development/interpreters/python` et `pkgs/top-level` ;
  - uv2nix, poetry2nix, pyproject-nix, pip2nix, mach-nix et dream2nix ont été cherchés dans `aliases.nix`, `all-packages.nix` et `python-aliases.nix`.
- **Générateur** : tenue. `cyclonedx-py` 7.6.0 est empaqueté. La 9.0.1 est publiée le 30/11 (journal 5, section 9).
- **Besoins** : tenue.
  - Le mode `environment` lance l'interpréteur cible (`environment.py`, l. 305 à 314). Il lui faut donc un environnement installé.
  - Le mode `requirements` lit le fichier. Ses options d'index (`-i`, `--extra-index-url`) existent ; leur usage du réseau reste N.
- **Sortie** : tenue.
  - **`environment`** : licences des métadonnées installées (l. 204) et arêtes depuis les dépendances déclarées (l. 215, 235 à 252). Aucune ligne de `environment.py` ne contient « hashes ».
  - **`requirements`** : empreintes des `--hash` (l. 165 à 212), sans texte de licence (l. 120). Aucune ligne de `requirements.py` ne contient « dependenc », hors un exemple de l'aide (l. 72).

**`x-uv`**
- **Récupérateur** : tenue, aucun.
- **Générateur** : tenue.
  - `cyclonedx-py` dit que le manifeste et le verrou d'uv ne sont « not explicitly supported », mais que ses environnements le sont (README, l. 27 et 28). Le README est identique à 7.6.0 et 9.0.1.
  - uv 0.13.9 est empaqueté ; la 0.13.10 est publiée le 24/11 (journal 5). `uv export` écrit du CycloneDX 1.5 JSON (`crates/uv-cli/src/lib.rs`, l. 4485). L'export est expérimental : uv avertit sauf si la fonction en préversion est demandée (`cyclonedx_json.rs`, l. 348 à 351).
  - uv n'est pas un outil de l'organisation CycloneDX.
- **Besoins** : N. L'usage du réseau et la relecture du verrou ne sont pas lus.
- **Sortie** : en partie. Les lignes citées sont celles de `crates/uv-lock/src/lock/export/cyclonedx_json.rs`.
  - **Arêtes** : oui, par `dependsOn` (l. 125 à 131).
  - **Licences** : aucune ligne du fichier ne nomme de licence.
  - **Empreintes** : la prédiction « N » est remplacée. Celles du verrou sont écrites, sur des références externes et non sur le composant, quand les empreintes sont demandées (l. 96 à 102, 288 à 314).

**`bundler`**
- **Récupérateur** : tenue.
  - `bundlerEnv` importe un `gemset.nix`, pris par défaut dans `gemdir` (`functions.nix`, l. 40 à 43 ; `default.nix`, l. 54 et 55).
  - `Gemfile.lock` n'y est que copié, pour bundler.
- **Générateur** : tenue. `cyclonedx-ruby` est absent de nixpkgs. *(Versions corrigées par l'erratum, journaux 5 à 7.)*
  - **Lu d'abord** : v1.1.0, que l'API marque « dernière publiée ». Son code date de 2019.
  - v1.0.1, v1.1.0 et v1.2.0 ont toutes été publiées le 01/06/2026. v1.2.0 l'a été en dernier, sur un code de 2023 : elle n'était pas « sans publication », contrairement à ce qu'écrivait la première version de cette section.
  - La branche `master` a des commits jusqu'au 23/07/2026, sans publication.
- **Besoins** : tenue, aux trois états lus.
  - Il lit `Gemfile.lock` avec `Bundler::LockfileParser`. Puis il interroge `rubygems.org/api/v1/versions/<nom>.json` pour chaque gem : v1.1.0 (`bom_helpers.rb`, l. 44 à 52), v1.2.0 (`bom_builder.rb`, l. 164), `master` (`lib/cyclonedx/bom_helpers.rb`, l. 108 à 111).
  - **Si l'appel échoue, il avertit et omet le gem du SBOM** : v1.1.0 (`bom_builder.rb`, l. 126 et 127) et v1.2.0 (l. 164 et 165). Hors réseau, les gems manquent donc, avec un simple avertissement. Sur `master`, ce point n'est pas lu.
- **Sortie** : tenue sur les arêtes, à revoir sur le format.
  - v1.1.0 : XML seul (`bom.xml`), au schéma CycloneDX 1.1 (`bom_helpers.rb`, l. 11). v1.2.0 : XML ou JSON, en 1.1. `master` : XML ou JSON, de 1.1 à 1.7 (README, l. 35 et 36).
  - Aucune ligne ne nomme `dependsOn` ou `dependencies`, à aucun des trois états : liste plate, lue par absence.
  - La première licence du registre.
  - Le « sha » du registre, écrit en SHA-256.

**`x-maven`**
- **Récupérateur** : tenue.
  - Par défaut, `mvn package` tourne dans la dérivation qui télécharge (l. 108 et 109).
  - Avec `buildOffline`, c'est `go-offline-maven-plugin` (l. 91 et 92).
  - Il donne une seule empreinte.
- **Générateur** : tenue. `cyclonedx-maven-plugin` 2.9.3 est absent de nixpkgs.
- **Besoins** : en partie.
  - C'est un but Maven, lancé dans la construction du projet (`makeBom`, `makeAggregateBom`).
  - Il collecte le graphe par Maven (`DefaultProjectDependenciesConverter.java`, l. 85) et calcule les empreintes sur le fichier de chaque artefact (`DefaultModelConverter.java`, l. 170). Les artefacts doivent donc être résolus.
  - Que le plugin doive être dans la dérivation qui télécharge est déduit, N.
- **Sortie** : tenue. Arêtes (`DefaultProjectDependenciesConverter.java`, l. 220), licences du POM (`DefaultModelConverter.java`, l. 189, 237 à 248), empreintes calculées (l. 170).

**`generic`**
- **Récupérateur** : tenue, `fetchurl` donne une empreinte par adresse.
- **Générateur** : aucun, puisqu'il n'y a pas d'écosystème. Le SBOM est celui de sbomnix (S1).

**H1, Hermeto 0.64.0 (C)** : tenue.
- **Composant** : `bom-ref`, `name`, `purl`, `version`, `properties`, `type`, `external_references` et `pedigree`, avec `extra="forbid"` (l. 167 à 186).
- **Document** : `annotations`, `components`, `metadata`, `specVersion` et `version`, avec `extra="forbid"` (l. 274 à 288).
- Aucun champ de licence ni d'arête. Les 3 lignes qui contiennent « licen » ou « depend » sont l'en-tête du fichier, une docstring et `dataLicense` du SPDX.
- **En SPDX** : `DESCRIBES` vers la racine, puis `CONTAINS` de la racine vers chaque paquet (l. 340 à 355). La liste reste plate.
- L'écart « 0 licence, 0 arête » vaut donc pour tous les types. Il est lu au modèle, et mesuré sur Go et yarn seulement.

**S1, sbomnix 1.10.0** : en partie.
- **PURL** : `pkg:nix/<pname>@<version>` (l. 439 à 441). Il est remplacé par `meta.identifiers.purl` quand les métadonnées sont lues (l. 377 à 380), ce qui est le défaut de la commande (`main.py`, l. 116).
- **Dans nixpkgs `9de57ddb`**, les fichiers de `build-support` qui posent `purlParts` sont ceux de `fetchgit`, `fetchgithub` et `fetchpypi`. `fetchurl`, `import-npm-lock` et `import-cargo-lock` n'y sont pas : leurs paquets restent en `pkg:nix`.
- **Restent N** :
  - un composant par paquet ;
  - le passage de ces métadonnées jusqu'à sbomnix, que son code dit « expérimental » côté Nix (l. 377).
- Les essais du propriétaire n'ont que des `pkg:nix` (T).

### Ce que ce passage établit, en lecture seulement

- **Récupération par Nix** :
  - **depuis le verrou** : `npm`, `pnpm`, yarn 1 et `cargo` ;
  - **par adresse** : `generic` ;
  - **par conversion** vers `gemset.nix` : `bundler` ;
  - **par la construction du projet**, dans la dérivation qui télécharge : `x-maven` ;
  - **rien** : `pip` et `x-uv`.
- **Générateur désigné par l'organisation CycloneDX** *(corrigé par l'erratum)* :
  - npm : `cyclonedx-npm`, non empaqueté ;
  - pnpm : la sous-commande native `pnpm sbom`, désignée par le méta-paquet de l'organisation ; sa présence dans les pnpm de nixpkgs est N ;
  - `cargo` et `pip` : empaquetés ;
  - `bundler` : réseau requis, liste plate ;
  - `x-maven` : un plugin de la construction.
  - **Rien pour yarn 1 ni uv.** `cdxgen` couvre les deux, hors de l'organisation, et installe les dépendances par défaut d'après sa documentation. uv écrit lui-même un CycloneDX expérimental.
- **Arbre et licences, d'après le code lu** :
  - **les deux** : npm (licences du `package.json` installé ; en mode verrou seul, N), `pnpm sbom` (licences des manifestes et fichiers des paquets), `cargo`, `pip` en mode `environment`, `x-maven` ;
  - **arêtes sans licences** : `uv export` ;
  - **licences sans arêtes** : `bundler`, d'après le registre ;
  - **ni l'un ni l'autre** : `pip` en mode `requirements` ;
  - **N** : yarn 1, car `cdxgen` n'est pas lu sur ce point.
- **Deux groupes de générateurs, et aucun ne prend la sortie du récupérateur de Nix comme source d'après le code lu** *(phrase scindée par l'erratum)* :
  - **le verrou ou le fichier seul**, sans les octets récupérés : `cyclonedx-npm --package-lock-only`, `pnpm sbom` en mode verrou seul, `pip` en mode `requirements`, `uv export`. Leurs licences : aucune (`requirements`, uv) ou N (npm et pnpm en verrou seul) ;
  - **plus que la sortie du récupérateur** : l'arbre installé (npm par défaut), `cargo metadata` (`cargo`), l'environnement installé (`pip` en mode `environment`), la construction Maven (`x-maven`), le registre (`bundler`), les manifestes et fichiers de chaque paquet (`pnpm sbom` par défaut, lieu de lecture N).
  - Les licences lues viennent toutes du second groupe, ou restent N. C'est pourtant le gain que vise le propriétaire.
- **Hermeto 0.64.0** n'écrit ni licence ni arête, pour aucun type (C).

**Pas établi** :
- Toutes les cases de ce passage sont « lu ». Aucun générateur n'a tourné.
- Le fonctionnement hors réseau de chaque générateur reste N. Seule l'omission de gems par `bundler`, avec un simple avertissement, est lue.
- deb et rpm restent N : ce sont les essais du propriétaire.
- Les autres points « Pas mesuré » de la section test2 restent ouverts.

**Aucune recommandation.** Le choix d'un témoin à lancer revient au propriétaire, car les installations commencent là.

**Modifications en place** :
- lettre **K** ajoutée à la légende ;
- une note sous le tableau « Prise en charge, par type », qui renvoie ici.

### Erratum de la section (30/11/2026, 21:50:34 UTC), sur relecture du conseiller

La section ci-dessus est corrigée en place ; sa première version est au commit `2a4acbec`. Les journaux 5 à 7 ajoutent les sections 9 à 11 du relevé. Leurs sections 0 à 8 sont produites par le même script, sans comparaison journalisée avec le journal 4.

- **La note ajoutée au tableau « Prise en charge, par type » le coupait.** Placée après la ligne `generic`, elle séparait du tableau ses quatre lignes deb et rpm. Elle est déplacée sous la dernière ligne.
- **Des faits de publication n'étaient pas journalisés.** « dernière publiée », « 9.0.1 publiée le 30/11 » et « v1.2.0 sans publication » venaient de scripts d'orientation, hors journal. Le journal 5 les relit.
  - « v1.2.0 sans publication » était faux : elle est publiée le 01/06/2026, comme v1.0.1 et v1.1.0 (journal 6).
  - v1.2.0 et la branche `master` de cyclonedx-ruby-gem sont lues. Le verdict de `bundler` tient sur le registre et les arêtes ; le format écrit varie selon la version.
- **« Rien pour pnpm » était faux.** Le méta-paquet `cyclonedx-node-module`, dans la liste du journal 4 mais non lu, désigne pour pnpm la sous-commande native `pnpm sbom`. Elle est lue dans pnpm v12.23.0 (journal 7).
- **La phrase « aucun générateur lu ne travaille sur la seule sortie du récupérateur » mêlait deux faits.** Elle est scindée en deux groupes : le verrou seul, et plus que la sortie du récupérateur. Les licences lues viennent du second groupe. Le message du commit `2a4acbec` garde l'ancienne phrase.
- **Bornes ajoutées** :
  - pip : les dossiers et fichiers cherchés ;
  - `cdxgen` : lu dans sa documentation, pas dans son code, avec « for some projects » ;
  - npm : l'empreinte hors du composant est lue dans cyclonedx-npm seulement ;
  - `x-uv` : le fichier de chaque ligne citée.
- La comparaison des journaux 3 et 4, d'abord affirmée sans trace, est journalisée (journal 5, section 9 : identiques).

## Six témoins CycloneDX et Nix, sur le corpus de Hermeto : cadrage et prédictions (30/11/2026, 21:58:09 UTC)

**Demande du propriétaire** : « oui compare tout les témoins ». Elle répond à la question qui listait six témoins (pnpm, cargo, npm, pip, bundler, Maven), chacun avec ce qu'il installerait.

**Installations couvertes par cet accord** : ce que nomme chaque ligne de la liste, plus l'interpréteur qu'il faut pour la lancer.
- **pnpm** : un pnpm de nixpkgs.
- **cargo** : cargo, rustc et `cargo-cyclonedx` de nixpkgs.
- **npm** : node et npm de nixpkgs, et `@cyclonedx/cyclonedx-npm` 7.0.1 avec ses dépendances, téléchargés du registre npm.
- **pip** : `cyclonedx-py` de nixpkgs.
- **bundler** : ruby de nixpkgs, et `cyclonedx-ruby` dans la version que sert rubygems.org, avec ses dépendances.
- **Maven** : Maven et son JDK de nixpkgs. Le plugin `cyclonedx-maven-plugin` 2.9.3 est récupéré par Maven dans la dérivation qui télécharge.
- **Pas couverts, donc pas lancés** : bundix, uv, `cdxgen`, un outil pour yarn 1, et le mode `environment` de `cyclonedx-py` (il installerait les dépendances et lancerait leurs backends).

**Scénarios** : un par type, pris dans le corpus de Hermeto 0.64.0 (copie contrôlée par `corpus.py`). Ni les sources ni les SBOM attendus n'entrent dans git. Les copies de travail et les sorties lourdes restent dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`.

| Type | Scénario | SBOM attendu de Hermeto |
|---|---|---|
| `cargo` | `cargo_e2e` : espace de travail, 92 paquets au verrou, dont 84 avec checksum, 4 locaux et 4 d'un même dépôt git | 92 composants |
| `npm` | `npm_smoketest_lockfile3` : verrou v3, 82 entrées, 7 avec un champ `license` (paquets locaux) | 77 composants |
| `pnpm` | `pnpm_e2e_v11` : `packageManager` pnpm@11.9.0 ; dépendances jsr, github, URL, fichier local ; un correctif ; un artefact `generic` | 14 composants (13 npm, 1 generic) |
| `bundler` | `bundler_e2e_ruby33` : 61 specs, deux sources de gems, un dépôt git, deux chemins locaux (`tmp`, `quux`) | 55 composants |
| `pip` | `pip_e2e_wheels` : `requirements.txt`, 11 lignes épinglées, avec empreintes | 12 composants |
| `x-maven` | `maven_e2e` : Spring Boot 4.0.0, Java 17, miroir Maven Central de Google | 636 composants, plugins compris |

Les six SBOM attendus n'ont **aucune licence ni aucune arête**.

**Protocole** :
- **Nixpkgs** : `9de57ddb`, celui du flake du propriétaire et des témoins test2.
- **Isolation de chaque passage hors réseau** : `unshare -rn`, `HOME` privé, caches d'outil vides.
- **Témoin négatif par type** : la même commande, réseau coupé, sans la sortie de Nix. Elle doit échouer ou perdre des composants ; sinon « hors réseau » ne prouve rien.
- **Deux comparaisons, jamais mêlées** :
  - hors réseau sur la sortie de Nix, contre un passage en ligne du même générateur. On cherche l'identité, comme C1 sur Traefik ;
  - contre le SBOM attendu de Hermeto : ensembles de composants seulement, avec les écarts classés. Il n'y a pas ici d'octets de Hermeto à comparer.
- **Empreintes** : chaque valeur obtenue par une première passe `fakeHash` est prise au premier téléchargement. Elles sont comptées par type.
- **Ordre** : cargo, npm, pnpm, bundler, pip, puis Maven, qui construit le projet.
- **Commits** : ces prédictions avant tout passage, puis un commit de verdicts par témoin.
- **Borne** : ce sont de petits scénarios d'intégration, pas un projet réel comme Traefik.

**Prédictions** :

*cargo*
- **CA1** : `importCargoLock` récupère les 84 crates au checksum du verrou. Le dépôt git de `rand` demande une valeur `outputHashes`, prise au premier téléchargement.
- **CA2** : `cargo cyclonedx` aboutit hors réseau sur un checkout qui pointe vers ces sources.
- **CA3** : hors réseau et en ligne, les SBOM sont identiques (composants, licences, empreintes, arêtes).
- **CA4** : il écrit un SBOM par membre de l'espace de travail. Leur union, pour la cible de l'hôte (défaut), est plus petite que les 92 de Hermeto : des crates propres à d'autres plateformes manquent.
- **CA5** : licences déclarées sur presque toutes les crates. Les empreintes sont celles du verrou pour les crates du registre, et aucune pour les crates git et locales.
- **CA6** : sans ces sources et hors réseau, l'échec vient de `cargo metadata`.

*npm*
- **NP1** : `importNpmLock` ne demande aucune empreinte au premier téléchargement : toutes les entrées du registre ont `integrity`.
- **NP2** : hors réseau, sur le projet et le `node_modules` construit par Nix, le SBOM est identique à celui d'un `npm ci` en ligne.
- **NP3** : en mode verrou seul, il n'y a que 7 licences, celles des paquets locaux.
- **NP4** : sans `node_modules` ni réseau, en mode par défaut, `npm ls` échoue.
- **NP5** : les empreintes sont sur les références externes, pas sur les composants.
- **NP6** : face à Hermeto, mêmes paquets du registre ; les écarts viennent des paquets locaux et des liens.

*pnpm*
- **PN1** : le pnpm 11 de nixpkgs (11.27.0) a la commande `sbom`.
- **PN2** : il veut d'abord passer à la version épinglée (11.9.0), donc au réseau, sauf réglage contraire (incertain).
- **PN3** : `fetchPnpmDeps` donne une seule empreinte, prise au premier téléchargement.
- **PN4** : hors réseau, sur l'arbre installé par Nix, `pnpm sbom` aboutit et égale un passage en ligne.
- **PN5** : en mode verrou seul, il n'y a pas de licence.
- **PN6** : face à Hermeto, il donne les 13 paquets npm, mais pas l'artefact `generic`.

*bundler (sans Nix : bundix n'est pas couvert)*
- **BU1** : rubygems.org sert une version de `cyclonedx-ruby` différente de la v1.1.0 marquée sur GitHub (incertain).
- **BU2** : en ligne, la liste est plate, avec les licences et le « sha » du registre.
- **BU3** : hors réseau, il avertit pour chaque gem et l'omet. Le SBOM n'a plus de gem, et la commande finit sans erreur.
- **BU4** : en ligne, face à Hermeto, il manque le gem git, `tmp`, et `quux` avec son propre verrou.

*pip (sans Nix : aucun lecteur de verrou)*
- **PI1** : `cyclonedx-py requirements`, hors réseau et en ligne, donne le même SBOM : il lit le fichier seul.
- **PI2** : la liste est plate, sans licence, avec les empreintes des `--hash`.
- **PI3** : face à Hermeto, mêmes 11 paquets ; le 12e de Hermeto est le projet lui-même.

*Maven*
- **MV1** : la dérivation qui télécharge lance `mvn package`, donc la construction du projet. `mvnHash` est pris au premier téléchargement.
- **MV2** : le plugin, appelé dans cette dérivation, y est récupéré avec ses dépendances.
- **MV3** : la construction hors réseau, dans le bac à sable de Nix, écrit le SBOM.
- **MV4** : il est identique à un passage en ligne hors de Nix.
- **MV5** : arêtes, licences déclarées et empreintes calculées sont présentes.
- **MV6** : face à Hermeto, il a beaucoup moins de composants : ni plugins ni POM parents.
- **MV7** : sans le dépôt de la dérivation qui télécharge, la construction hors réseau échoue.

## Six témoins CycloneDX et Nix : verdicts

Les prédictions sont au commit `da3cb7c9` (21:58:09 UTC). Scripts et expressions : [cdx-temoins/](cdx-temoins/) ; fonctions communes dans `commun.sh` (copie de travail par `corpus.arbre`, normalisation, comptes, écarts avec Hermeto). Les SBOM produits restent dans `~/.cache/supply-chain-argo-l3/cdx-temoins/<type>/sorties`, avec leur sha256 au journal.

### Témoin cargo (verdicts consignés à 22:02:33 UTC)

**Journaux** : [cdx-temoin-cargo-1](resultats/cdx-temoin-cargo-1.log) à [-5](resultats/cdx-temoin-cargo-5.log), de 21:59:14 à 22:02:03 UTC.
- **Journal 1** (code 1) : hors réseau, `cargo metadata` ne trouve pas le dossier des sources. La config produite par `importCargoLock` nomme un dossier **relatif**, `cargo-vendor-dir`, celui que place le crochet de nixpkgs dans le dossier de construction.
- **Journal 2** : le dossier est écrit en absolu dans le `config.toml` du `CARGO_HOME` du témoin. Mais `HOME` et `CARGO_HOME` n'étaient pas effacés entre deux lancements : le passage en ligne a profité du cache du journal 1, et les copies hors réseau ont buté sur un fichier en lecture seule. Ce journal ne compte pas.
- **Journal 3** : premier passage propre. Les seuls écarts entre hors réseau et en ligne sont les chemins des copies de travail.
- **Journal 4** : passage de référence, avec ces chemins remplacés avant comparaison.
- **Journal 5** : lecture des SBOM gardés, sans relance.

**Installé** : cargo 1.99.0, rustc et `cargo-cyclonedx` 0.5.10, du cache binaire de nixpkgs.

**Verdicts** :
- **CA1** : tenue.
  - `importCargoLock` récupère les 84 crates du registre, chacune au checksum du verrou (84 `.cargo-checksum.json` avec un `package` non nul).
  - Le dépôt git de `rand` demande **une valeur `outputHashes`**, `sha256-3sfuyPElbAQGjK4NYMCtGHS+o97J8R3qxuSwoQTqwLk=`. Elle est prise au premier téléchargement, et la même revient au journal 4.
- **CA2** : tenue, à une condition. `cargo cyclonedx` aboutit hors réseau (`unshare -rn`, `HOME` et `CARGO_HOME` neufs). Il faut toutefois réécrire en absolu le dossier de la config de Nix, ou reproduire le crochet.
- **CA3** : tenue. Hors réseau et en ligne, les 3 SBOM sont identiques, pour la cible de l'hôte comme pour toutes les cibles, une fois les chemins des copies de travail remplacés. Rien d'autre ne diffère.
- **CA4** : tenue, avec un écart de plus.
  - `cargo cyclonedx` écrit **un SBOM par paquet** de l'espace de travail : `rustic` (la racine), `bombadil` et `utils`.
  - **Cible de l'hôte** (défaut) : leur union compte 41 paquets, contre 92 chez Hermeto. Tous les 41 sont chez Hermeto.
  - **Toutes cibles** (`--target all`) : 89, tous chez Hermeto. Il manque `textwrap` et ses deux dépendances (`smawk`, `unicode-linebreak`). `textwrap` est une dépendance de développement de la racine, et le générateur les écarte par défaut.
- **CA5** : tenue.
  - **Licences** : déclarées, en expressions SPDX, sur tous les composants sauf les deux paquets locaux sans champ `license` (`bombadil`, `utils`).
  - **Empreintes** : SHA-256 sur 81 composants. Ce sont les 81 checksums du verrou des crates présentes, sans exception. Il n'y en a aucune pour les crates git (4) et locales (`bombadil`, `heck` remplacé, `utils`).
  - **Arêtes** : 125 pour `rustic` en toutes cibles, dont 7 directes.
  - **Le SBOM attendu de Hermeto** a 0 licence et 0 arête ; ses empreintes sont dans le qualificatif `checksum` du PURL.
- **CA6** : tenue. Sans les sources de Nix et hors réseau, `cargo metadata` échoue, faute de pouvoir joindre github.com pour `rand`.

### Témoin npm (verdicts consignés à 22:07:10 UTC)

**Journaux** : [cdx-temoin-npm-1](resultats/cdx-temoin-npm-1.log) à [-6](resultats/cdx-temoin-npm-6.log), de 22:03:44 à 22:06:36 UTC.
- **Journal 1** : `importNpmLock` échoue sur la dépendance `file:is-number-7.0.0.tgz`.
- **Journal 2** : `is-positive` est récupéré sans clé SSH ; le `node_modules` est refusé, pour des liens pendants.
- **Journal 3** : `npm ls` refuse le `node_modules` de Nix.
- **Journal 4** : passage de référence, avec en plus le mode `--ignore-npm-errors`.
- **Journaux 5 et 6** : lectures des SBOM gardés, sans relance. Le journal 6 compte aussi les composants imbriqués ; il recompte le témoin cargo avec cette fonction, et ses chiffres ne changent pas.

**Installé** : node 24.22.3 et npm 11.19.1 de nixpkgs. Puis `@cyclonedx/cyclonedx-npm` 7.0.1, téléchargé du registre npm avec 15 paquets de dépendances, sans scripts ; son `integrity` est `sha512-ad9Txz9j…`.

**Verdicts** :
- **NP1** : démentie. `importNpmLock` ne suit pas ce verrou tel quel, et il faut deux remplacements par `packageSourceOverrides` :
  - **`file:is-number-7.0.0.tgz`** : faute de « :// », il lit l'entrée comme un chemin relatif à la racine, qui n'existe pas (journal 1). Elle est remplacée par l'archive du scénario.
  - **`git+ssh://git@github.com/kevva/is-positive.git`** : `fetchGit` passe par SSH et échoue sans clé (« Permission denied (publickey) », journal 2). Elle est remplacée par `fetchFromGitHub` au même commit, ce qui fait **une empreinte prise au premier téléchargement**.
  - Les paquets du registre ont tous leur `integrity` : ils ne demandent aucune empreinte de plus.
  - **Construction du `node_modules`** : il faut aussi `dontCheckForBrokenSymlinks`. Les 5 liens des espaces de travail sont relatifs au projet, et ils pendent dans la sortie, qui ne garde que `node_modules`.
- **NP2** : démentie.
  - **Mode par défaut** : sur le `node_modules` de Nix, `npm ls` échoue (`ELSPROBLEMS`). `is-positive`, installé depuis le dossier de sa source GitHub, est « invalid », et ses dépendances de développement (`ava`, `xo`) sont « missing ».
  - **Avec `--ignore-npm-errors`** : le SBOM sort. Il a les mêmes 75 composants, 1 imbriqué, les mêmes 74 licences et les mêmes adresses de distribution qu'après un `npm ci` en ligne.
  - **Mais ce n'est pas le même SBOM** : 68 composants perdent l'empreinte de leur référence, et `is-positive` perd son adresse. *(Erratum, recompte du journal [cdx-temoins-recompte-2](resultats/cdx-temoins-recompte-2.log), imbriqués compris : 70 composants ont une empreinte de référence après `npm ci`, 69 au premier niveau plus `ms@2.1.3`, imbriqué. Ils la perdent tous. Seuls 6 des 76 composants sont identiques en tout : les cinq paquets des espaces de travail et `is-number`.)* Pourtant, le `.package-lock.json` caché du `node_modules` de Nix porte 70 `integrity`. La cause n'est pas lue.
  - En ligne, `--ignore-npm-errors` ne change rien au SBOM.
- **NP3** : tenue. En mode verrou seul, hors réseau comme en ligne (SBOM identiques), seuls les composants dont le verrou porte un `license` en ont un. Il y en a 6 : les cinq paquets des espaces de travail et `is-number`, plus la racine dans les métadonnées.
- **NP4** : tenue, avec un piège.
  - Sans `node_modules` et hors réseau, le mode par défaut échoue.
  - **Avec `--ignore-npm-errors`, il écrit un SBOM de 0 composant et finit sans erreur.**
- **NP5** : tenue. 0 empreinte sur les composants ; 70 composants avec une empreinte de référence, `ms@2.1.3` imbriqué compris (69 au premier niveau), après `npm ci` comme en mode verrou seul. *(Erratum : la première version disait 70 et 69, avec une fonction `stats` fautive ; recompte au journal [cdx-temoins-recompte-2](resultats/cdx-temoins-recompte-2.log).)*
- **NP6** : tenue. Composants imbriqués compris, les 77 nom@version de Hermeto se retrouvent tous dans chaque mode, et rien de plus. Le SBOM de Hermeto a 0 licence et 0 arête ; le SBOM après `npm ci` a 74 licences, 118 arêtes et 12 directes.

### Témoin pnpm (verdicts consignés à 22:18:10 UTC)

**Journaux** : [cdx-temoin-pnpm-1](resultats/cdx-temoin-pnpm-1.log) à [-3](resultats/cdx-temoin-pnpm-3.log), de 22:07:57 à 22:17:46 UTC.
- **Journal 1** : les variables `manage_package_manager_versions` ne figent pas pnpm 11.
- **Journal 2** : pnpm est figé par `pnpm_config_pm_on_fail=ignore`, le réglage du crochet de nixpkgs pour pnpm 11 (`pnpm-config-hook.sh`, l. 28 à 30).
- **Journal 3** : passage de référence, avec en plus le store de pnpm extrait de la sortie de Nix.

**Installé** : pnpm 11.27.0 et node 24.22.3 de nixpkgs. zstd et sqlite3, qui servent à extraire ce store, étaient déjà sur le poste.

**Verdicts** :
- **PN1** : tenue. pnpm 11.27.0 a `pnpm sbom`, en CycloneDX 1.5 à 1.7 (1.7 par défaut) ou en SPDX, avec `--lockfile-only` (« skip reading from the store »).
- **PN2** : tenue.
  - Sans réglage, pnpm veut passer à la version épinglée par `packageManager`. Hors réseau, chaque commande échoue sur `GET https://registry.npmjs.org/pnpm`, après environ 70 s.
  - En ligne, il télécharge et lance pnpm 11.9.0 (« using pnpm v11.9.0 »). Le SBOM est alors identique, à l'outil nommé près (`pnpm@11.9.0` au lieu de `pnpm@11.27.0`).
  - Avec `pnpm_config_pm_on_fail=ignore`, c'est le pnpm de nixpkgs qui tourne.
- **PN3** : tenue. `fetchPnpmDeps` (`fetcherVersion` 5, pnpm 11.27.0) donne **une empreinte prise au premier téléchargement**, la même aux trois journaux. Sa sortie est une archive du store de pnpm (`pnpm-store.tar.zst`).
- **PN4** : en partie.
  - **Sur le seul `node_modules` de Nix**, hors réseau : 11 composants et 11 arêtes, mais **0 licence**, contre 9 en ligne. `pnpm sbom` lit les métadonnées dans le store de pnpm, pas dans `node_modules`.
  - **Avec, en plus, le store extrait de la sortie de Nix** (comme le crochet de nixpkgs) : SBOM **identique** au passage en ligne (11 composants, 9 licences, 11 empreintes de référence, 11 arêtes dont 10 directes).
- **PN5** : tenue. En mode verrou seul, hors réseau comme en ligne (identiques) : 0 licence, et les mêmes 11 composants et arêtes.
- **Témoin négatif** : il n'échoue pas. Hors réseau, sans `node_modules` ni store, le mode par défaut écrit un SBOM de 11 composants **sans licence, et finit sans erreur**. Il ne diffère du mode verrou seul que de 2 lignes.
- **PN6** : en partie. 10 nom@version sont communs avec les 14 de Hermeto.
  - **Seulement chez Hermeto** : l'artefact `generic` (`pnpm-11.9.0.tgz`), le paquet de l'espace de travail `ui@1.0.0`, et les deux paquets jsr sous leur nom jsr (`@hono/hono`, `@hono/zod-validator`).
  - **Seulement chez pnpm** : ces deux paquets sous leur nom de compatibilité npm (`@jsr/hono__hono`, `@jsr/hono__zod-validator`).
  - **Licences et arêtes** : Hermeto en a 0 et 0, `pnpm sbom` 9 licences et 11 arêtes, quand il a le store.

### Témoin bundler (verdicts consignés à 22:22:17 UTC)

**Sans récupération par Nix** : bundix n'est pas couvert par l'accord, et `bundlerEnv` exige un `gemset.nix`.

**Journaux** : [cdx-temoin-bundler-1](resultats/cdx-temoin-bundler-1.log) à [-7](resultats/cdx-temoin-bundler-7.log), de 22:18:40 à 22:21:58 UTC.
- **Journaux 1 à 3** : l'installation échoue. `gem install` veut compiler json 2.21.2, et le gcc du poste ne lie pas contre la glibc du ruby de Nix. Ni `--conservative` ni l'ajout des gems de ruby au `GEM_PATH` n'y changent rien.
- **Journal 4** : les dépendances déclarées (API v2 de rubygems.org) sont installées sauf json, puis `cyclonedx-ruby` sans résolution de dépendances. Il utilise json 2.9.1, fourni avec ruby, qui satisfait « ~> 2.2 ». **Aucun compilateur n'a été installé.** Mais la 1.1.0 n'a pas d'option `-f`.
- **Journal 5** : passage de référence, en XML, converti en JSON minimal par `xml2json.py` pour les comptes.
- **Journaux 6 et 7** : lectures, sans relance. Le journal 7 interroge l'API publique de rubygems.org.

**Installé** :
- ruby 3.4.13 de nixpkgs ;
- `cyclonedx-ruby` 1.1.0. Le sha256 du paquet téléchargé est égal au `sha` publié par rubygems.org, `a6d2ee68…` ;
- 10 gems de dépendances, dont nokogiri 1.19.7 précompilé pour x86_64-linux ;
- racc, dont l'extension native a été construite à l'installation. *(Précisé par l'erratum, journal [cdx-temoins-erratum-1](resultats/cdx-temoins-erratum-1.log) : le gcc du poste, sur le `PATH` du témoin, a compilé et lié `cparse.so`. Le même gcc n'avait pas pu lier l'extension de json. Aucun compilateur n'a été installé.)*

**Verdicts** :
- **BU1** : démentie. rubygems.org ne sert qu'**une** version, la 1.1.0, publiée le 13/07/2019. Les v1.2.0 et `master` de GitHub n'y sont pas.
- **BU2** : tenue, avec deux défauts de plus.
  - **En ligne** : 59 composants (53 nom@version), 58 licences (`mygem` sans), 59 empreintes, **0 arête**. Le document est en CycloneDX 1.1.
  - **Gem git attribué au registre** : `json-schema` 3.0.0 vient du dépôt git `3scale/json-schema`, mais le SBOM lui donne le PURL nu, la licence et le `sha` du gem de même nom sur rubygems.org. Hermeto, lui, écrit `vcs_url` avec le commit.
  - **Plateforme** : pour chaque nom et version, l'outil prend la première entrée du registre. `nokogiri` apparaît 7 fois, une par plateforme du verrou, toujours avec l'empreinte de la variante `ruby`. Pour `date`, `nio4r`, `racc` et `websocket-driver`, l'empreinte écrite est celle de la variante **java**, alors que le verrou porte la variante `ruby` (journal 7).
  - **Contre le bloc `CHECKSUMS` du verrou** : 48 des 53 nom@version ont la même empreinte. Les 5 autres sont ces 4 gems java et `json-schema`.
- **BU3** : en partie. Hors réseau, il écrit **0 gem et finit sans erreur**. Sans `-v`, il n'affiche aucun avertissement : la seule trace est « 0 gems were written ».
- **BU4** : en partie. 53 des 55 nom@version de Hermeto sont présents.
  - Il manque les deux gems locaux (`tmp`, `quux`), comme prévu.
  - Le gem git n'est pas absent, contrairement à la prédiction : il est attribué au registre (voir BU2).
  - Le verrou propre à `quux` n'est pas lu, ce qui n'est pas mesuré à part.

### Témoin pip (verdicts consignés à 22:22:52 UTC)

**Sans récupération par Nix** : nixpkgs n'a aucun lecteur de verrou Python. Pas de témoin négatif, faute de sortie de Nix à retirer.

**Journal** : [cdx-temoin-pip-1](resultats/cdx-temoin-pip-1.log), de 22:22:37 à 22:22:41 UTC.

**Installé** : `cyclonedx-py` 7.6.0 de nixpkgs.

**Verdicts** :
- **PI1** : tenue. `cyclonedx-py requirements` donne le même SBOM hors réseau et en ligne. Le fichier n'a aucune option d'index.
- **PI2** : tenue.
  - 11 composants, **0 licence, 0 arête**.
  - Les 167 empreintes des `--hash` sont toutes là, mais sur les références externes et pas sur les composants (de 1 à 60 par paquet, une par fichier publié).
- **PI3** : tenue. Les 11 paquets sont ceux de Hermeto. Le 12e de Hermeto est le projet lui-même (`package@0.1.0`, avec `vcs_url`), que le mode `requirements` ne décrit pas : il n'a pas de racine.

### Témoin Maven (verdicts consignés à 22:30:35 UTC)

**Journaux** : [cdx-temoin-maven-1](resultats/cdx-temoin-maven-1.log) (22:23:37 à 22:25:24 UTC) et [-2](resultats/cdx-temoin-maven-2.log) (22:26:14 à 22:30:13 UTC).
- **Journal 1** : `makeAggregateBom` refuse le mode hors ligne de Maven, dans Nix comme hors de Nix.
- **Journal 2** : passage de référence, avec les variantes `makeBom`, et Maven sans `-o` mais sans réseau (`mvnOffline = false` dans Nix, `unshare -rn` hors de Nix).

**Installé** : Maven 3.10.2 et OpenJDK 21.0.13.1 de nixpkgs. Le plugin `cyclonedx-maven-plugin` 2.9.3 est récupéré par Maven, dans la dérivation qui télécharge pour Nix, et dans un dépôt local neuf pour le passage en ligne.

**Verdicts** :
- **MV1** : tenue. La dérivation qui télécharge construit le projet : 2 compilations (code et tests), le jar, le `repackage` de Spring Boot et le but CycloneDX. **`mvnHash` est pris au premier téléchargement**, et reste le même pour les trois variantes. Le dépôt pèse 81 Mo, avec 158 jar et 328 pom.
- **MV2** : tenue. `cyclonedx-maven-plugin-2.9.3.jar` est dans ce dépôt.
- **MV3** : démentie avec les réglages par défaut, tenue sans `-o`.
  - `makeAggregateBom` comme `makeBom` refusent le mode hors ligne de Maven : « Goal requires online mode for execution but Maven is currently offline ». C'est le cas dans le bac à sable de Nix, qui passe `-o` par défaut (`mvnOffline = true`), et hors de Nix avec `-o`.
  - **Avec `mvnOffline = false`**, Maven tourne sans `-o`, et la construction de Nix écrit le SBOM.
  - *(Borne ajoutée par l'erratum, journal [cdx-temoins-erratum-1](resultats/cdx-temoins-erratum-1.log))* : le poste a `sandbox = true`, mais aussi `sandbox-fallback = true`. Que cette construction ait vraiment tourné sans réseau n'est donc pas vérifié. Le passage hors de Nix sous `unshare -rn`, sur une copie du dépôt de Nix et sans `-o`, l'établit à sa place : il écrit le même SBOM.
- **MV4** : tenue, et plus. Ce SBOM de la construction de Nix, celui d'un passage hors de Nix sans réseau sur une copie du dépôt de Nix, et celui d'un passage en ligne sur un dépôt neuf ont **le même sha256** (`1e029a0c…`). Ils sont identiques octet pour octet, sans normalisation.
- **MV5** : tenue.
  - 39 composants, tous de portée `required` ; la portée test est écartée par défaut.
  - **39 licences**, tirées des POM.
  - **Empreintes calculées** sur chaque jar, en 8 algorithmes (de MD5 à SHA3-512).
  - **73 arêtes**, CycloneDX 1.6.
- **MV6** : tenue. Les 40 nom@version du témoin, racine comprise, sont tous chez Hermeto. Hermeto en a 596 de plus : les POM parents et les BOM, les plugins de construction (10 PURL de plugins) et leurs dépendances.
- **MV7** : tenue. Sans le dépôt de Nix et sans réseau, Maven ne peut même pas lire le projet : son POM parent manque.

### Côte à côte des huit types mesurés (consigné à 22:31:14 UTC)

`gomod` et yarn 4 viennent de la section test2 (Traefik). Les six autres viennent des témoins ci-dessus (scénarios du corpus de Hermeto).

**Légende** :
- **« 1er télé. »** : valeurs d'empreinte obtenues par une première passe `fakeHash`, donc prises au premier téléchargement. Une empreinte globale couvre toute la sortie : le contrôle interne contre le verrou n'est pas relu ici, sauf pour cargo et npm, qui récupèrent paquet par paquet.
- **« = en ligne »** : le SBOM produit hors réseau, sur la sortie de Nix, est-il identique au passage en ligne du même générateur ?

| Type | Récupération par Nix | 1er télé. | Générateur | = en ligne | Conditions | Licences | Arêtes | Empreintes | Face à Hermeto (nom@version) | Témoin négatif |
|---|---|---|---|---|---|---|---|---|---|---|
| `gomod` | `buildGoModule`, `proxyVendor` | 1 | `cyclonedx-gomod app` | oui (368/368, 2697 arêtes) | checkout git à côté, hors de la dérivation | 361/368, **détectées** | 2697 | h1 de `go.sum`, sur le composant | 366 modules liés, contre 410 téléchargés | non lancé (N) *(lancé le 01/12 : échec, code 1, aucun SBOM, hors réseau sans la sortie de Nix ; voir « Témoin négatif de `gomod` : verdicts »)* |
| yarn 4 | `fetchYarnBerryDeps` | 1 + 45 (`missing-hashes`) | plugin yarn de CycloneDX | oui | sortie brute de la FOD, avant installation | 661/661, déclarées | 1688 | aucune | 661 contre 662 | le cache de Hermeto ne suffit pas (échec) |
| `cargo` | `importCargoLock`, au checksum par crate | 1 (dépôt git) | `cargo-cyclonedx` | oui | config de Nix réécrite en absolu | 86/88, déclarées | 125 | checksums du verrou, sur le composant | 89/92 avec `--target all` ; 41/92 par défaut (cible de l'hôte) ; dépendances de développement écartées | échec |
| `npm` | `importNpmLock`, à l'`integrity` par paquet | 1 (git+ssh remplacé) | `cyclonedx-npm` | **non**, avec `importNpmLock` et ces deux remplacements : 70 empreintes de référence perdues, imbriqué compris (68 d'abord écrit, voir l'erratum du recompte). L'échec de `npm ls` vient du dossier de remplacement ; `fetchNpmDeps` n'a pas été essayé *(cause lue le 01/12, NC1 et NC2 : verrou caché rejeté, daté de l'époque 1 alors que la copie de la source est récente ; un second motif, un lien vers le store, demeure pour `importNpmLock`)* *(Deuxième passe : dans une vraie construction `importNpmLock`, le verrou caché est rejeté sur la date, et `cyclonedx-npm`, avec `--ignore-npm-errors`, écrit 0 empreinte, N2 et C1.)* | `file:` et `git+ssh` remplacés à la main ; erreurs de `npm ls` ignorées | 74/75, déclarées | 118 | `integrity`, sur la référence | 77/77 | échec ; **SBOM vide sans erreur** si les erreurs sont ignorées |
| `pnpm` | `fetchPnpmDeps` | 1 | `pnpm sbom` (natif) | oui | store de pnpm extrait de la sortie ; `pm_on_fail=ignore` | 9/11, déclarées ; **0 sans le store** | 11 | `integrity`, sur la référence | 10/14 ; `generic`, espace de travail et noms jsr | **SBOM sans licence, sans erreur** |
| `bundler` | aucune (bundix non couvert) | — | `cyclonedx-ruby` 1.1.0 | **non** : 0 gem hors réseau | registre requis | 58/59, du registre | **0** | du registre, parfois d'une autre plateforme | 53/55 ; gem git attribué au registre | **0 gem, sans erreur ni avertissement** |
| `pip` | aucune (pas de lecteur de verrou) | — | `cyclonedx-py requirements` | oui (sans sortie de Nix) | — | **0** | **0** | `--hash`, sur la référence | 11/12 ; le projet manque | sans objet |
| `x-maven` | `buildMavenPackage` (construit le projet) | 1 | `cyclonedx-maven-plugin` | oui, **octet pour octet** | `mvnOffline = false` : refuse `-o` | 39/39, déclarées | 73 | calculées (8 algorithmes), sur le composant | 40/636 ; ni POM parents ni plugins | échec |

**Ce que ces témoins établissent, sur ces scénarios seulement** :
- **Licences et arêtes** : là où le générateur tourne avec plus que le verrou, il en écrit, sauf bundler (0 arête) et pip en `requirements` (ni l'un ni l'autre). Le SBOM attendu de Hermeto n'en a aucune, pour les six scénarios.
- **Hors réseau, sur la sortie de Nix, le même SBOM qu'en ligne** : pour `gomod`, yarn 4, `cargo`, `pnpm` et `x-maven`, chacun à sa condition. npm n'y arrive pas tel quel, et bundler pas du tout.
- **Trois générateurs se dégradent sans échouer** : `cyclonedx-npm` avec `--ignore-npm-errors`, `pnpm sbom` sans store, et `cyclonedx-ruby` hors réseau écrivent un SBOM appauvri ou vide, avec le code 0. *(Une phrase de conseil est retirée ici par l'erratum.)*
- **Écarts de composants avec Hermeto** : ils viennent de choix de portée (dépendances de développement, cible de l'hôte, plugins Maven, artefact `generic`, paquets locaux) et de nommage. Les seuls composants absents du SBOM de Hermeto sont les deux paquets jsr de pnpm, qui y figurent sous un autre nom (`@jsr/hono__hono` pour `@hono/hono`, `@jsr/hono__zod-validator` pour `@hono/zod-validator`). *(Corrigé par l'erratum : la première version disait qu'aucun témoin ne nommait de composant absent de Hermeto.)*
- **Empreintes prises au premier téléchargement** : chaque récupérateur à empreinte globale en demande une, comme les remplacements git. yarn 4 y ajoute ses 45 `missing-hashes`.

**Restes** :
- **Pas couverts par l'accord, donc pas lancés** : bundix (bundler par Nix), uv, `cdxgen` (yarn 1 et uv), un outil pour yarn 1, le mode `environment` de `cyclonedx-py`. *(Vrai à 22:31 UTC ; tous lancés ensuite sur « tout », voir « Restes des témoins ».)*
- **Types de Hermeto sans témoin** *(ajouté par l'erratum)* : yarn 1, `x-uv`, `generic` (`fetchurl`, sans générateur) et rpm.
- **npm** *(ajouté par l'erratum)* : `fetchNpmDeps`, l'autre récupérateur de nixpkgs, n'a pas été essayé.
- **deb et rpm** : ce sont les essais du propriétaire.
- **Toujours ouverts** : la lecture par Grype des SBOM produits, la place dans la plateforme (tâche, porte, publication), et la consommation par la 05 et la 06.
- **Borne** : ce sont de petits scénarios d'intégration. Seuls `gomod` et yarn 4 ont été mesurés sur un projet réel.

**Ce qui reste sur le poste** :
- **Store de Nix**, sans racine de ramasse-miettes : les outils (cargo, rustc, `cargo-cyclonedx`, node, pnpm 11, ruby, `cyclonedx-py`, Maven, JDK 21), les sorties des récupérateurs et le projet Maven construit.
- **`~/.cache/supply-chain-argo-l3/cdx-temoins/`** : les copies de travail, les outils téléchargés (`cyclonedx-npm` et ses dépendances, `cyclonedx-ruby` et ses gems) et les SBOM, avec leur sha256 dans les journaux.

**Aucune recommandation.**

### Erratum des six témoins (30/11/2026, 22:34:32 UTC), sur relecture du conseiller

Les sections des témoins et le côte-à-côte sont corrigés en place ; leur première version va du commit `74c301cb` au commit `191a0e66`. Le journal [cdx-temoins-erratum-1](resultats/cdx-temoins-erratum-1.log) (22:33:45 UTC, script `cdx-temoins/erratum-controles.sh`) relit trois points.

- **Une phrase de synthèse était fausse.** Elle disait qu'aucun témoin ne nommait de composant absent du SBOM de Hermeto. pnpm en nomme deux : ce sont les deux paquets jsr, sous leur nom de compatibilité npm. La phrase est réécrite ; le message du commit `191a0e66` ne la contient pas.
- **Une phrase de conseil** s'était glissée dans la synthèse, qui se dit sans recommandation. Elle est retirée ; le fait reste.
- **« Sans réseau » dans le bac à sable de Nix n'était pas vérifié.** Le poste a `sandbox = true` et `sandbox-fallback = true`. MV3 et MV4 reposent sur le passage hors de Nix sous `unshare -rn`, qui donne le même SBOM. C'est le seul témoin où le bac à sable porte seul l'absence de réseau : ailleurs, la construction de Nix passe `-o` ou un équivalent, ou le générateur tourne hors de Nix sous `unshare -rn`.
- **Le fait « aucune licence ni aucune arête » dans les six SBOM attendus** venait d'un script hors journal. Il est relu au journal de l'erratum (section 3), avec le sha256 de chaque SBOM attendu.
- **Bornes ajoutées** :
  - npm : le « non » vaut pour `importNpmLock` avec les deux remplacements. `fetchNpmDeps` n'a pas été essayé ;
  - cargo : 89/92 demande `--target all`, et le défaut donne 41/92 ;
  - les types de Hermeto sans témoin (yarn 1, `x-uv`, `generic`, rpm) sont nommés ;
  - bundler : c'est le gcc du poste qui a compilé l'extension de racc.
- **Renvoi vers la section « à sec » sur les types sans témoin**, que ces témoins complètent :
  - **N levés** : `pnpm sbom` est dans le pnpm 11 de nixpkgs ; en mode verrou seul, npm n'a que les licences portées par le verrou ; `cargo metadata` tourne hors réseau sur le vendor de Nix ; le plugin Maven est récupéré dans la dérivation qui télécharge.
  - **Lu, mais pas confirmé** : bundler « avertit » quand un appel échoue. Sans `-v`, rien ne s'affiche.
  - **Pas lu du tout** : les buts du plugin Maven refusent le mode hors ligne de Maven (`-o`).

## Restes des témoins, sur « tout » : cadrage et prédictions (30/11/2026, 22:46:05 UTC)

**Demande du propriétaire** : « tout », puis « relance npm avec fetchNpmDeps ». Elle répond à la liste des restes.

**Lecture retenue** :
- **Lancés** : npm par `fetchNpmDeps` ; uv (`uv export`) ; `cdxgen` sur yarn 1 et sur uv ; `cyclonedx-py` en mode `environment` ; bundix ; Grype sur les SBOM produits.
- **Installations couvertes** : celles que nommait la liste (bundix, uv, `cdxgen`, et ce que pip installe en mode `environment`), plus un Python 3.12 de nixpkgs pour ce mode. Tout vient du cache binaire (`nix build --dry-run`, 0 construction).
- **Grype** : le 0.104.1 du service (`mise which grype`), avec une base téléchargée dans un dossier privé, figée, et dont la date est journalisée.
- **Pas lancés** : deb et rpm, qui sont les essais du propriétaire, et la place dans la plateforme, qui n'est pas un témoin. `~/test2` reste en lecture seule.

**Scénarios ajoutés** : `yarn_classic_e2e` (59 composants chez Hermeto) et `uv_e2e` (6).
- `yarn_classic_e2e` : 56 entrées, dont 52 avec `integrity` ; deux archives locales (`file:` et `./`), un dépôt git et une archive GitHub.
- `uv_e2e` : 4 paquets, avec une racine éditable, un dépôt git (`itsdangerous`), un paquet du registre et un sdist par URL.

**Prédictions** :

*npm, `fetchNpmDeps` (même scénario que NP)*
- **NB1** : une empreinte globale, prise au premier téléchargement. La dépendance `git+ssh` passe sans remplacement : `prefetch-npm-deps` traite ce cas (`main.rs`, l. 296) et retire son `integrity`. L'entrée `file:` est laissée au projet.
- **NB2** : le `node_modules` s'installe hors réseau par le crochet par défaut, sans remplacement à la main.
- **NB3** : `npm ls` passe, sans `--ignore-npm-errors`.
- **NB4** : le SBOM hors réseau égale celui d'après `npm ci` en ligne, sauf pour `is-positive`, dont l'`integrity` est retirée (incertain).

*uv, `uv export --format cyclonedx1.5`*
- **UV1** : hors réseau, avec un cache et un `HOME` neufs, il lit le seul verrou. Il ne le résout pas à nouveau et ne télécharge aucun interpréteur.
- **UV2** : hors réseau et en ligne, même SBOM.
- **UV3** : arêtes, aucune licence, empreintes sur les références (registre et URL), aucune pour le dépôt git.
- **UV4** : mêmes nom@version que Hermeto.

*cdxgen 13.7.0, toujours avec `--no-install-deps`*
- **CY1** : `fetchYarnDeps` donne une empreinte globale. Les deux archives locales posent problème à l'installation hors réseau par `yarnConfigHook` (incertain).
- **CY2** : sur le `node_modules` de Nix, hors réseau, `cdxgen` écrit les licences lues dans `node_modules`, et les arêtes du verrou.
- **CY3** : hors réseau et en ligne, avec les mêmes options, le SBOM est le même. Avec `FETCH_LICENSE`, en ligne, il y a plus de licences.
- **CY4** : sans `node_modules`, hors réseau, il écrit les composants du verrou sans licence, et finit sans erreur.
- **CY5** : sur `uv_e2e`, hors réseau, il lit `uv.lock`, tente le réseau et se dégrade sans échouer ; chaque hôte tenté est relevé.
- **CY6** : face à Hermeto, sur yarn 1, les mêmes nom@version, à la portée près.

*pip en mode `environment`*
- **PE1** : `pip install --require-hashes --only-binary=:all:` installe les 11 roues pour Python 3.12, sans sdist ni backend.
- **PE2** : `cyclonedx-py environment`, hors réseau, écrit les licences des métadonnées installées et les arêtes, sans empreinte.
- **PE3** : hors réseau et en ligne, même SBOM.
- **PE4** : face à Hermeto, les 11 paquets, plus pip lui-même, installé dans l'environnement.

*bundix 2.5.2*
- **BX1** : il produit `gemset.nix` en téléchargeant chaque gem. Les sha256 sont pris au premier téléchargement, et non dans le bloc `CHECKSUMS`. Ils égalent ce bloc pour les gems de plateforme `ruby`.
- **BX2** : il évalue le `Gemfile` par Bundler, donc du code du projet (critère c) (incertain).
- **BX3** : il ne garde qu'une plateforme par gem (`ruby`).
- **BX4** : le gem git passe par un téléchargement git ; les deux gems locaux sont de type `path`.
- **BX5** : le verrou est inchangé après.

*Grype 0.104.1*
- **GR1** : il lit le CycloneDX 1.7 de pnpm, le JSON tiré du XML 1.1 de bundler, et les composants imbriqués.
- **GR2** : sur les SBOM attendus de Hermeto, il lit les PURL `cargo`, `pypi`, `gem` et `maven` qualifiés. Ce sont des N du tableau « SBOM : la forme écrite par Hermeto ».
- **GR3** : à composants égaux, il trouve les mêmes correspondances dans le SBOM du générateur et dans celui de Hermeto.
- **GR4** : dans le SBOM fusionné du propriétaire (`release.cdx.json`, 3 composants, 2228 imbriqués), il lit les composants imbriqués.
- **Témoin positif** : un PURL connu vulnérable, écrit à la main, doit sortir. Sinon, 0 correspondance ne prouve rien.

## Restes des témoins : verdicts

Prédictions au commit `8b78d15a` (22:46:05 UTC).

### Témoin npm par `fetchNpmDeps` (verdicts consignés à 22:48:30 UTC)

**Journaux** : [cdx-temoin-npm-fetch-1](resultats/cdx-temoin-npm-fetch-1.log) à [-3](resultats/cdx-temoin-npm-fetch-3.log), de 22:46:40 à 22:47:37 UTC. Le générateur est le `cyclonedx-npm` 7.0.1 déjà installé, et la comparaison se fait avec le SBOM d'après `npm ci` du témoin npm (sha256 `f25d9ee9…`, journal npm 4).

**Verdicts** :
- **NB1** : tenue.
  - Une empreinte globale, `sha256-wPzw+IXw/kAsDnwX5/6TdfqwO1fSGfuh/0XSLMhxEtc=`, prise au premier téléchargement.
  - La dépendance `git+ssh` passe sans remplacement. L'outil avertit que 10 entrées sans `resolved`, les paquets locaux et leurs liens, ne sont pas mises en cache.
  - Le verrou de la sortie garde l'`integrity` d'`is-positive`. C'est le crochet qui le corrige à l'installation, et le verrou caché du `node_modules` ne l'a plus.
- **NB2** : démentie avec les réglages par défaut.
  - Le crochet pose le cache npm dans le store, en lecture seule, et `npm ci` veut y écrire : `EACCES` sur `_cacache/tmp`.
  - **Avec `makeCacheWritable = true`**, l'option documentée de `buildNpmPackage` pour ce cas, l'installation passe hors réseau : 70 paquets, 5 liens, sans remplacement à la main.
- **NB3** : tenue. `npm ls` passe sans `--ignore-npm-errors`.
- **NB4** : démentie.
  - Mêmes composants, licences, adresses, arêtes et métadonnées qu'après `npm ci`. L'adresse `git+ssh` d'`is-positive` est gardée, contrairement à `importNpmLock`.
  - Mais **aucune référence ne porte d'empreinte**, contre 70 après `npm ci`, imbriqué compris. Seuls 6 composants sur 76 sont identiques en tout : les cinq paquets des espaces de travail et `is-number`. La cause n'est pas lue. *(Localisée ensuite par NR3, dans la section « Témoin `generic`, et relectures npm et pnpm » : `npm ls --long` ne rapporte déjà aucune `integrity` dans les copies de Nix.)* *(Cause lue le 01/12 par NC1 : npm rejette le verrou caché, daté de l'époque 1 par le store, parce que les dossiers d'espaces de travail de la copie sont plus récents. Voir « Restes de `generic`, de npm et de sbomnix : verdicts ».)* *(Corrigé par l'erratum : la première version disait 69, et rangeait `npm-without-deps` parmi les identiques ; recompte au journal [cdx-temoins-recompte-2](resultats/cdx-temoins-recompte-2.log).)*
- **Face à Hermeto** : 77/77, composants imbriqués compris.

**Défaut de comptage trouvé en relisant ce témoin** (journal [cdx-temoins-recompte-1](resultats/cdx-temoins-recompte-1.log), 22:48:00 UTC) :
- La colonne « empreintes sur références » de la fonction `stats` comptait les composants qui ont une référence externe, et pas ceux dont une référence porte une empreinte. jq lisait `add // 0 > 0` comme `add // (0 > 0)`, et tient 0 pour vrai.
- La fonction est corrigée et tous les SBOM gardés sont recomptés. Les chiffres faux des sections précédentes sont corrigés par l'erratum de fin de passage.

### Témoins uv et cdxgen sur uv (verdicts consignés à 22:51:25 UTC)

**Journal** : [cdx-temoin-uv-1](resultats/cdx-temoin-uv-1.log), de 22:49:09 à 22:49:44 UTC. Pas de récupération par Nix, et donc pas de témoin négatif.

**Installé** : uv 0.13.9 et `cdxgen` 13.7.0, de nixpkgs.

**Verdicts** :
- **UV1** : en partie.
  - **Sans `--frozen`**, hors réseau, `uv export` échoue. Il veut lire les métadonnées du sdist `packaging` à son adresse (« error sending request »).
  - Il prend l'interpréteur Python du poste (`/usr/bin/python3`, 3.14.4), trouvé sur le `PATH`. Ce qu'il ferait sans interpréteur sur le poste reste N. *(Mesuré le 01/12, UV5, avec `--frozen` seulement : même SBOM sans interpréteur. Sans `--frozen`, le cas de cette ligne reste N ; voir « Cases N : verdicts ». Mesuré ensuite sans `--frozen`, UX : code 2, aucun interpréteur trouvé ; voir « Bornes des cases N : verdicts ».)* Avec `--frozen`, le journal ne montre aucun interpréteur utilisé. *(Borne précisée par l'erratum.)*
  - **Avec `--frozen`**, il aboutit hors réseau sur le seul verrou. Le verrou est inchangé dans tous les cas.
- **UV2** : en partie.
  - Avec `--frozen`, hors réseau et en ligne donnent le même SBOM.
  - Sans `--frozen`, en ligne, uv **résout à nouveau** (« Resolved 4 packages ») et remplit son cache (87 fichiers).
  - L'export reste marqué expérimental : uv avertit à chaque passage.
- **UV3** : en partie.
  - 3 composants, 3 arêtes, **0 licence**, CycloneDX 1.5.
  - Seul `idna` a des empreintes (2, sur des références). Le paquet git n'en a aucune, et le sdist par URL non plus.
  - Le projet lui-même n'est pas dans les composants.
- **UV4** : démentie. 3 des 6 nom@version de Hermeto. Il manque le projet (`uv-e2e@1.0.0`) et les deux `flit-core`, dépendances de construction que Hermeto lit dans `requirements-build.txt`.
- **CY5** : démentie sur le réseau.
  - `cdxgen -t python --no-install-deps` lit le verrou hors réseau. Son journal n'affiche aucune tentative réseau ; ce qu'il a tenté sous `unshare -rn` n'est pas mesuré. *(Formulation bornée par l'erratum.)*
  - Hors réseau et en ligne, le même SBOM, aux horodatages près : 3 composants, le projet en racine, 0 licence, 0 empreinte, 3 arêtes, CycloneDX 1.7.
  - Face à Hermeto : 4 sur 6, les `flit-core` manquent.

### Témoin yarn 1 avec cdxgen (verdicts consignés à 22:51:25 UTC)

**Journaux** : [cdx-temoin-yarn1-1](resultats/cdx-temoin-yarn1-1.log) (22:50:10 à 22:50:22 UTC) et [-2](resultats/cdx-temoin-yarn1-2.log) (22:50:44 à 22:50:58 UTC). Le journal 2 ajoute un `node_modules` installé en ligne par yarn 1, hors de Nix.

**Installé** : yarn 1 et node de nixpkgs, en plus de `cdxgen`.

**Verdicts** :
- **CY1** : démentie, et plus tôt que prévu. `fetchYarnDeps` échoue dès la récupération, avant même de rendre une empreinte : « don't know how to download "./external-packages/is-buffer-1.1.6.tgz" ».
  - L'entrée `file:` (`boxen`) est seulement ignorée, avec un message.
  - **Il n'y a donc pas de `node_modules` de Nix**, et les passages dits « hors » ont tourné sans `node_modules`.
- **CY2** : démentie. Même sur un `node_modules` installé par yarn 1, `cdxgen --no-install-deps` n'écrit **aucune licence** hors réseau. Son SBOM est identique à celui d'un passage sans `node_modules`.
- **CY3** : tenue.
  - Avec les mêmes options, hors réseau et en ligne donnent le même SBOM, aux horodatages près.
  - Avec `FETCH_LICENSE`, en ligne, les 58 composants ont une licence, prise au registre.
- **CY4** : tenue. Sans `node_modules` ni réseau : 58 composants, 0 licence, et le code 0.
- **Contenu** : 52 empreintes sur les composants (l'`integrity` du verrou), 117 arêtes, CycloneDX 1.7. Aucune tentative réseau n'apparaît dans les journaux de `cdxgen`.
- **CY6** : en partie. 57 nom@version communs sur 59.
  - Hermeto a `camelcase@8.0.0` et `leftpad@0.0.1`, là où `cdxgen` a `mkdirp@8.0.0` et `rightpad@0.0.1`.
  - Les versions sont les mêmes et les noms diffèrent. La cause n'est pas lue.

### Témoin pip en mode `environment` (verdicts consignés à 22:52:36 UTC)

**Journaux** : [cdx-temoin-pipenv-1](resultats/cdx-temoin-pipenv-1.log) (22:51:49 à 22:52:03 UTC) et [-2](resultats/cdx-temoin-pipenv-2.log) (22:52:15 UTC, lecture).
- Au journal 1, « hors contre en ligne : différents (246 lignes) » est un artefact. La comparaison remplaçait chaque « x » et chaque « y » des documents, au lieu de chemins de copie.
- Le journal 2 compare les SBOM bruts : ils sont identiques.

**Installé** : Python 3.12.16 de nixpkgs. L'environnement contient pip 25.0.1 et les 11 roues du verrou, téléchargées par pip.

**Verdicts** :
- **PE1** : tenue. 11 roues téléchargées, 0 sdist, 0 construction : aucun backend n'a tourné.
- **PE2** : en partie.
  - 12 composants (les 11 et pip), **11 arêtes**, aucune empreinte, pas de racine.
  - **11 licences**, `protobuf` n'en a pas. Mais 7 composants n'ont qu'un classifieur (« License :: OSI Approved :: BSD License »), pas un identifiant SPDX ; `MarkupSafe` a les deux (liste du journal 1).
- **PE3** : tenue. Hors réseau et en ligne, même SBOM.
- **PE4** : tenue. 11 nom@version communs avec Hermeto, plus pip lui-même ; le projet de Hermeto manque.
- **Témoin négatif** : sur un environnement vide, il décrit pip seul, avec le code 0.

### Témoin bundix (verdicts consignés à 22:53:37 UTC)

**Journal** : [cdx-temoin-bundix-1](resultats/cdx-temoin-bundix-1.log), de 22:53:09 à 22:53:19 UTC. bundix tourne sur une copie du scénario, réseau ouvert, avec un `HOME` privé. `bundlerEnv` n'est pas construit.

**Installé** : bundix 2.5.2 de nixpkgs (le gem embarqué se nomme 2.5.0).

**Verdicts** :
- **BX1** : tenue.
  - Chaque gem est téléchargé par `nix-prefetch-url`. Les extraits de `source.rb` ne lisent pas le bloc `CHECKSUMS` : **les 52 empreintes sont prises au premier téléchargement**.
  - Elles sont toutes égales à celles du verrou.
- **BX2** : tenue, à la lecture. bundix construit `Bundler::Definition.build(gemfile, lockfile, …)` (`bundix.rb`, l. 123), ce qui évalue le `Gemfile`, du code Ruby du projet. Ce n'est pas mesuré par un témoin.
- **BX3** : tenue, et plus. `gemset.nix` n'a **aucune entrée de plateforme**, et `nokogiri` n'y figure qu'une fois, en gem du registre. Les 6 variantes de plateforme du verrou disparaissent.
- **BX4** : tenue.
  - Le gem git est récupéré par `nix-prefetch-git`, au commit du verrou, avec un sha256 lui aussi pris au premier téléchargement.
  - Les deux gems locaux sont de type `path`, avec **le chemin absolu de la copie de travail** : `gemset.nix` dépend alors du poste où il a été produit.
- **BX5** : tenue. `Gemfile.lock` est inchangé. La liste des « fichiers nouveaux » du journal ne prouve rien : ce sont les dates de la copie.
- **Face à Hermeto** : les 55 nom@version de `gemset.nix` sont exactement ceux de Hermeto.
- **Ce que bundix ne fait pas** : ce n'est pas un générateur de SBOM. Après lui, le générateur lu (`cyclonedx-ruby`) reste lié au registre (témoin bundler).

### Témoin Grype (verdicts consignés à 22:58:13 UTC)

**Journaux** : [cdx-temoin-grype-1](resultats/cdx-temoin-grype-1.log) (22:54:19 à 22:56:30 UTC) et [-2](resultats/cdx-temoin-grype-2.log) (22:57:09 à 22:57:17 UTC). Le journal 2 relève les `specVersion`, régénère hors réseau en CycloneDX 1.6, sur les mêmes copies de travail, les SBOM refusés au journal 1, puis les rejuge.

**Outil et base** :
- Grype 0.104.1, celui du service (`mise which grype`).
- La base a été téléchargée dans `~/.cache/supply-chain-argo-l3/cdx-temoins/grype/db` (3,5 Go) : schéma v6.1.10, construite le 30/11/2026 à 06:29:54 UTC.
- Chaque jugement tourne ensuite sous `unshare -rn`, sans mise à jour.

**Témoin positif** : 5 PURL connus vulnérables, écrits à la main (npm, maven, pypi, cargo, gem). Les 5 paquets sortent, avec 84 vulnérabilités, toutes en correspondance exacte.

**Verdicts** :
- **GR1** : démentie pour CycloneDX 1.7.
  - Grype 0.104.1 refuse les SBOM en 1.7 : « sbom format not recognized ». C'est le défaut de `pnpm sbom`, de `cyclonedx-npm` 7.0.1 et de `cdxgen` 13.7.0.
  - **Régénérés en 1.6**, avec les mêmes composants, ils sont lus (`--sbom-spec-version`, `--sv` et `--spec-version`).
  - Le XML 1.1 de `cyclonedx-ruby` est lu. Les composants imbriqués le sont aussi : GR4 le montre, avec 36 correspondances exactes sur des composants imbriqués. *(Corrigé par l'erratum : la première version citait npm, mais `ms@2.1.3`, imbriqué, n'a aucune correspondance et ne prouve rien.)*
  - Le JSON minimal tiré de ce XML pour les comptes donne 0 correspondance : il n'a pas le champ `type` des composants. C'est un artefact du témoin, pas une forme d'un générateur.
- **GR2** : tenue. Les PURL qualifiés de Hermeto sont lus pour `cargo`, `pypi`, `gem` et `maven`. Ces cases N du tableau « SBOM : la forme écrite par Hermeto » sont levées pour ces scénarios.
- **GR3** : comparaison des couples (paquet, vulnérabilité), sans casse.

  | Type | Générateur | Hermeto | Communs | Écart |
  |---|---|---|---|---|
  | `cargo` | 3 | 3 | 3 | — |
  | `npm` (1.6) | 17 | 17 | 17 | — |
  | `bundler` (XML) | 132 | 132 | 132 | — |
  | `uv` (`uv export`, et `cdxgen` en 1.6) | 1 | 1 | 1 | — |
  | yarn 1 (`cdxgen` en 1.6) | 0 | 0 | 0 | aucun des deux n'a de correspondance |
  | pip (`environment`) | 18 | 12 | 12 | +6 pour pip lui-même, installé dans l'environnement |
  | `x-maven` | 116 | 186 | 116 | +70 chez Hermeto : plugins et dépendances de construction (`commons-collections`, `commons-compress`, …) |
  | `pnpm` (1.6) | 2 | 24 | 2 | **22 manquent** : `hono@4.12.23`, que `pnpm sbom` nomme `@jsr/hono__hono` et que Grype ne relie à rien. *(PG1 : chez Hermeto, correspondances exactes sur le nom court `hono`, le scope n'étant que dans le PURL.)* |

- **GR4** : tenue. Le SBOM fusionné du propriétaire (`release.cdx.json`, lu sur place, 3 composants de premier niveau et 4887 PURL imbriqués) est lu. *(Les 2228 des prédictions comptaient les composants du deuxième niveau ; les 4887 comptent les PURL à toutes les profondeurs.)*
  - 288 correspondances : 36 exactes (33 Go et 3 npm, les mêmes nombres que ses SBOM `app` et `yarn` jugés seuls) et **252 par CPE**, sur des composants `pkg:nix`.
  - Ces 252 ne sont pas vérifiées une à une : elles viennent des CPE que sbomnix écrit pour les dérivations de Nix.
  - `~/test2` est inchangé (0 entrée hors `.bazel-cache`).

### Côte à côte, complément des restes (consigné à 22:58:13 UTC)

Mêmes colonnes que le côte-à-côte des huit types, et la même légende. Les lignes y sont ajoutées le 30/11 après « tout ».

| Type | Récupération par Nix | 1er télé. | Générateur | = en ligne | Conditions | Licences | Arêtes | Empreintes | Face à Hermeto | Témoin négatif |
|---|---|---|---|---|---|---|---|---|---|---|
| `npm` (2e voie) | `fetchNpmDeps` | 1 | `cyclonedx-npm` | **non** : 0 empreinte de référence contre 70 *(01/12 : 69 une fois le verrou caché redaté dans une copie à part, erratum des restes E3 ; la perte tient à l'assemblage du témoin)* *(Deuxième passe, dans une vraie construction `fetchNpmDeps` : 0 avec la variable telle que la pose le crochet, N1 ; 69 si l'étape SBOM l'efface, C5.)* | `makeCacheWritable = true` | 74/75 | 118 | aucune | 77/77 | *(ajouté par NBN)* une `integrity` fausse passe la récupération ; **l'installation échoue** (« seems to be corrupted », puis `ENOTCACHED`) |
| yarn 1 | **échec** de `fetchYarnDeps` (entrée `./`) | — | `cdxgen` | oui, sans licence | `--no-install-deps` | **0**, 58 en ligne avec `FETCH_LICENSE` | 117 | `integrity`, sur le composant | 57/59 (deux noms différents) | **sans erreur ni licence** |
| `x-uv` | aucune | — | `uv export` (expérimental) | oui avec `--frozen` | sans `--frozen`, réseau requis | **0** | 3 | 2 (sur les références) | 3/6 | sans objet |
| `x-uv` | aucune | — | `cdxgen` | oui | — | **0** | 3 | aucune | 4/6 | sans objet |
| pip | aucune (environnement par pip, en ligne) | — | `cyclonedx-py environment` | oui | roues seules | 11/12, dont 7 en classifieurs | 11 | aucune | 11/12 + pip | pip seul, sans erreur |
| `bundler` (récupération) | bundix vers `gemset.nix` | 52 égales au verrou, + 1 pour le dépôt git (sans checksum au verrou) | — | — | `Gemfile` évalué | — | — | — | 55/55 | — |
| `generic` *(ajouté le 30/11 après « continue »)* | `fetchurl` par artefact, somme du verrou telle quelle | **0** | sbomnix 1.10.0 (aucun lecteur du verrou trouvé ; seul `cdxgen` cherché) | oui en mode par défaut ; en `--buildtime`, écart sur les CPE seulement | verrou YAML converti ; règle d'URL Maven réécrite | **0** (sans `meta` posé ; cible de flake non mesurée) *(mesuré le 01/12 : 0 aussi sur une cible de flake ; une licence posée à la main n'arrive au SBOM que si le fichier n'a pas un nom d'archive, SM2 bis)* | racine vers les fichiers | **aucune** ; somme absente | 3/3 par l'URL ; aucun PURL égal | échec (`hash mismatch`) |

**Ce que les restes ajoutent, sur ces scénarios** :
- **Grype 0.104.1 ne lit pas le CycloneDX 1.7**, le défaut de trois générateurs (`pnpm sbom`, `cyclonedx-npm` 7, `cdxgen` 13). Régénérés en 1.6, ils sont lus. *(Une phrase de conseil est retirée ici par l'erratum.)*
- **Le nommage pèse sur le scan** : avec les noms jsr de `pnpm sbom`, Grype ne relie pas 22 des 24 couples qu'il trouve chez Hermeto. Ces 22 couples relient `@hono/hono` (jsr) aux avis du paquet npm `hono`. Qu'ils concernent bien le paquet jsr n'est pas vérifié, comme pour les 252 correspondances par CPE. *(PG1 : ce sont des correspondances exactes sur le nom court `hono`, que Hermeto donne au composant sans groupe.)* Ailleurs, à composants égaux, Grype trouve les mêmes couples dans le SBOM du générateur et dans celui de Hermeto.
- **Les deux voies npm de Nix perdent les empreintes de référence** que `cyclonedx-npm` écrit après `npm ci`. La cause n'est pas lue. *(Localisée ensuite par NR3 : la perte se produit dans `npm ls`, en amont du générateur. Cause lue le 01/12 par NC1 : le verrou caché, daté de l'époque 1, est rejeté comme périmé.)*
- **`cdxgen` n'écrit aucune licence hors réseau**, pour yarn 1 comme pour Python. uv n'en écrit pas du tout.
- **bundix récupère les gems avec les empreintes du verrou**, mais les prend au premier téléchargement, ne garde qu'une plateforme, et écrit des chemins absolus.

**Restent non lancés** : deb et rpm (essais du propriétaire), et la place dans la plateforme (ce n'est pas un témoin). *(Incomplet : `generic`, nommé dans la liste des restes, manquait, et il a été lancé ensuite ; la consommation par la 05 et la 06 manquait aussi, et elle n'est toujours pas lancée.)*

**Renvoi vers la section « à sec » sur les types sans témoin** *(ajouté par l'erratum)* :
- **N levés** : les licences de `cdxgen` pour npm et yarn 1 viennent du registre (`FETCH_LICENSE`), pas de `node_modules` ; `uv export` écrit un CycloneDX sans licence ; `fetchNpmDeps` suit `git+ssh` sans remplacement ; Grype lit les PURL qualifiés de Hermeto pour `cargo`, `pypi`, `gem` et `maven`.
- **Lu, mais pas confirmé** : `cdxgen` documente `--install-deps` « true » par défaut ; avec `--no-install-deps`, rien n'a été installé, et le défaut n'a pas été lancé.
- **Pas lu du tout** : Grype 0.104.1 refuse le CycloneDX 1.7, et `fetchYarnDeps` échoue sur une entrée de verrou en `./`.

### Erratum des restes (30/11/2026, 23:02:21 UTC), sur relecture du conseiller

Les sections des restes, la section npm et le côte-à-côte des huit types sont corrigés en place. Le journal [cdx-temoins-recompte-2](resultats/cdx-temoins-recompte-2.log) (23:01:15 UTC, script `cdx-temoins/npm-compte.sh`) recompte les empreintes npm, composants imbriqués compris.
- **Chiffres npm** :
  - après `npm ci`, comme en mode verrou seul, 70 composants ont une empreinte de référence : 69 au premier niveau, plus `ms@2.1.3`, imbriqué ;
  - les deux voies de Nix (`importNpmLock` et `fetchNpmDeps`) en ont 0 ;
  - les 6 composants identiques en tout sont les cinq paquets des espaces de travail et `is-number`, et non `npm-without-deps`.
  - Les valeurs 68 et 69 écrites plus haut sont corrigées en place.
- **Une phrase de conseil** (« Il faut les régénérer en 1.6 ») est retirée ; le fait reste.
- **Les 22 couples de pnpm** sont bornés : qu'ils concernent le paquet jsr n'est pas vérifié.
- **Preuves mieux citées** :
  - GR4, et non npm, montre que Grype lit les composants imbriqués ;
  - pour `cdxgen`, « aucune tentative affichée » remplace « sans rien tenter » ;
  - pour uv, le cas d'un poste sans interpréteur reste N. *(Mesuré le 01/12, UV5 et UV6 ; voir « Cases N : verdicts ».)*
- **Annotations** : le tableau « SBOM : la forme écrite par Hermeto » reçoit le résultat de GR2 ; les 2228 et 4887 du SBOM fusionné sont expliqués ; la case de bundix distingue les 52 empreintes du verrou de celle du dépôt git ; un renvoi vers la section « à sec » est ajouté.
- **Données privées** : GR4 publie, dans le README, des résultats de Grype sur le SBOM fusionné privé du propriétaire. C'est à relire avant toute poussée, avec la section test2.

**Ce qui reste sur le poste, en plus** : bundix, uv, `cdxgen`, Python 3.12 et yarn 1 dans le store de Nix ; dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`, la base de Grype (3,5 Go), l'environnement Python et les copies de travail.

**Aucune recommandation.**

## Témoin `generic`, et relectures npm et pnpm : cadrage et prédictions (30/11/2026, 23:14:35 UTC)

**Demande du propriétaire** : « continue », lue comme la fin de « tout ».
- La liste des restes à laquelle il a répondu « tout » nommait `generic` parmi les types de Hermeto sans témoin.
- La lecture retenue l'a omis sans le dire, et le message de clôture aussi.

**Lecture retenue** :
- **Lancés** :
  - le témoin `generic`, sur `generic_e2e` (une URL) et `generic_e2e_maven` (deux entrées Maven) ;
  - le témoin négatif de `fetchNpmDeps`, que le complément du côte à côte marque « non relancé » ;
  - trois relectures de sorties gardées : la cause des empreintes npm perdues, et la nature des 22 couples pnpm de Grype.
- **Installations** : aucune.
  - sbomnix 1.10.0 est déjà dans le store. C'est la version qui a écrit le SBOM de `~/test2` (`metadata.tools`) ; `run.sh` l'y appelle en `--buildtime --cdx`.
  - `yq` 4.54.3, déjà sur le poste, convertit le verrou en JSON.
- **Pas lancés** :
  - les quatre scénarios d'authentification et d'URL injoignable ;
  - deb et rpm ;
  - la place dans la plateforme ;
  - la consommation par la 05 et la 06.

**Lu avant les prédictions (K)** :
- **Hermeto 0.64.0** :
  - **Vérification** : `generic/main.py` télécharge chaque artefact, puis vérifie sa somme (l. 107-110). Tout algorithme de `hashlib.algorithms_guaranteed` est accepté (`checksum.py`, l. 17).
  - **URL d'une entrée maven** : le groupe devient un chemin, puis vient `artifactId-version[-classifier].extension`, l'extension étant tirée du type (`models.py`, l. 270-320).
  - **Composant du SBOM** : `pkg:generic/<fichier>?checksum=…&download_url=…` ou `pkg:maven/…?checksum=…&repository_url=…&type=…`. Il a une référence `distribution`, et ni empreinte ni licence.
- **`fetchurl` de nixpkgs 9de57ddb** :
  - il accepte `hash = "sha256:<hex>"` et sépare l'algorithme de la valeur (`default.nix`, l. 317-333) ;
  - ses attributs nommés ne couvrent que sha1, sha256 et sha512 (l. 56 et 142-145) *(précisé par l'erratum : par `hash = "algo:…"`, l'ensemble accepté est celui de Nix, qui n'a pas été lu)* ;
  - si l'URL d'origine échoue, il essaie les miroirs par empreinte (`builder.sh`, l. 219-220).
- **Nix ne lit pas le YAML.** Le verrou est donc converti sur le poste, et la règle d'URL maven est réécrite dans [`generic.nix`](cdx-temoins/generic.nix). *(Affirmé sans lecture ; relu par l'erratum : Nix 2.34.9 a `fromJSON` et `fromTOML`, et pas de `fromYAML`.)*
- **sbomnix 1.10.0** :
  - **Empreintes et URL** : il n'écrit ni empreinte ni référence de distribution. L'URL de récupération va dans une propriété `nix:fetch_url` (`cdx.py`, l. 114-161).
  - **PURL** : `pkg:nix/<pname>@<version>`. Le PURL de `meta.identifiers.purl` n'est lu que par une fonction expérimentale de Nix (`derivation.py`, l. 376-381 et 439-441).
  - **CPE** : son dictionnaire est téléchargé depuis GitHub (`cpe.py`, l. 21).
- **Lecteur du verrou** : `cdxgen` 13.7.0 ne cite pas le nom `artifacts.lock` (0 fichier). Les générateurs essayés jusqu'ici lisent chacun le verrou de leur écosystème, et aucun autre outil n'a été cherché. Dans la proposition, sbomnix est donc la seule pièce qui décrive ces fichiers. *(Borné par l'erratum : seul `cdxgen` a été cherché ; c'est vrai parmi les pièces essayées, pas en général.)*
- **`prefetch-npm-deps`** (nixpkgs 9de57ddb) range chaque archive sous l'`integrity` du verrou, sans la recalculer (`cacache.rs`, l. 62-75 ; `main.rs`, l. 450-466).

**Prédictions** :

*generic*
- **GN1** : `fetchurl` prend la somme du verrou telle quelle. Il n'y a pas de passe `fakeHash`, donc rien n'est pris au premier téléchargement. La dérivation porte `sha256` et la valeur hexadécimale du verrou.
- **GN2** : `nix build --dry-run` annonce une construction, c'est-à-dire un téléchargement depuis l'URL, et non une substitution par le cache binaire (incertain).
- **GN3** : chaque fichier obtenu a la somme du verrou. Une reconstruction (`--rebuild`) le retélécharge et donne le même fichier.
- **GNN**, témoin négatif : un chiffre changé dans la première somme fait échouer la construction. L'empreinte obtenue est affichée.
- **GN5** : les URL calculées par `generic.nix` égalent les URL de distribution du SBOM de Hermeto, pour les 3 artefacts.
- **GN6** : en mode par défaut, sur le résultat, sbomnix décrit les fichiers récupérés et le lien qui les rassemble.
  - Chaque composant a un PURL `pkg:nix`, sans empreinte, licence ni référence `distribution`.
  - L'URL est dans `nix:fetch_url`.
  - Noms et versions sont devinés du nom de fichier (incertain pour `is-number-7.0.0.tgz` et `ant.jar`).
- **GN7** : en `--buildtime`, comme dans `~/test2`, il ajoute toute la fermeture de construction de `fetchurl` (curl, stdenv…), soit des centaines de composants.
- **GN8** : hors réseau, le SBOM est le même qu'en ligne, sauf les CPE (incertain).
- **GN9** : face à Hermeto, les mêmes fichiers sont retrouvés par l'URL. Aucun PURL n'est commun, et la somme du verrou est absente du SBOM de sbomnix.

*npm*
- **NBN** : `fetchNpmDeps` accepte l'`integrity` remplacée sans échouer et donne une autre empreinte globale. L'installation échoue ensuite sur l'integrity (incertain).
- **NR1** : dans les SBOM des deux voies de Nix, la référence `distribution` est présente, mais sans empreinte (incertain : elle peut manquer).
- **NR2** : la cause est dans le `node_modules` venu de Nix. Soit son verrou caché (`node_modules/.package-lock.json`) n'a pas d'`integrity`, soit npm ne le lit pas (incertain).
- **NR3** : hors réseau, `npm ls --long` ne rapporte aucune `integrity` dans les deux copies de Nix, et en rapporte dans la copie d'après `npm ci`.

*pnpm*
- **PG1** : les 22 couples que Grype trouve dans le SBOM de Hermeto, et pas dans celui de `pnpm sbom`, sont des correspondances par CPE, et non par nom de paquet (incertain).

**Bornes** :
- deux scénarios d'intégration ;
- sha256 seulement ;
- ni authentification ni URL injoignable.

Scripts : [`generic.sh`](cdx-temoins/generic.sh) et [`npm-relecture.sh`](cdx-temoins/npm-relecture.sh).

## Témoin `generic`, et relectures npm et pnpm : verdicts (30/11/2026, 23:18:12 UTC)

**Journaux** :
- [cdx-temoin-generic-1](resultats/cdx-temoin-generic-1.log), de 23:14:39 à 23:15:24 UTC ;
- [cdx-temoin-generic-2](resultats/cdx-temoin-generic-2.log), de 23:16:05 à 23:16:06 UTC, script [`generic-lecture.sh`](cdx-temoins/generic-lecture.sh). Au journal 1, la lecture des dérivations avait échoué : Nix 2.34 range `nix derivation show` sous `.derivations` ;
- [cdx-temoin-npm-relecture-1](resultats/cdx-temoin-npm-relecture-1.log), de 23:14:44 à 23:14:50 UTC.

### Témoin `generic`

**Verdicts** :
- **GN1** : tenue, pour 3 artefacts sur 3.
  - Aucune passe `fakeHash` : la première construction réussit.
  - Chaque dérivation porte la chaîne du verrou (`hash = "sha256:<hex>"`), avec `outputHashAlgo = sha256`. Son empreinte de sortie, convertie en hexadécimal, égale la somme du verrou (journal 2).
- **GN2** : tenue.
  - `--dry-run` annonce 2 et 3 constructions, et aucune substitution.
  - Le journal de construction montre le téléchargement depuis l'URL (« trying https://… »).
- **GN3** : tenue. Le sha256 de chaque fichier égale celui du verrou, et `--rebuild` retélécharge depuis l'URL (code 0).
- **GNN** : tenue, pour les deux scénarios.
  - La construction échoue (`hash mismatch in fixed-output derivation`, code 1) et ne produit rien.
  - Nix affiche l'empreinte attendue, celle qui a été modifiée, et l'empreinte obtenue, qui est celle du verrou.
- **GN5** : tenue. Les 3 URL calculées par `generic.nix` égalent celles de Hermeto, dont les 2 URL Maven tirées des attributs.
- **GN6** : tenue, avec une précision.
  - Un composant de type `file` par fichier ; le lien qui les rassemble est la racine (`metadata.component`), avec 1 et 2 arêtes.
  - Les PURL `pkg:nix/is-number-7.0.0.tgz`, `pkg:nix/ant.jar` et `pkg:nix/ant-launcher.jar` sont **sans version** : le nom est le nom de fichier entier. *(Borné le 01/12 : `generic.nix` ne passe que `name` à `fetchurl`. Avec `pname` et `version`, sbomnix écrit la version, erratum des restes E5.)* Pour les deux jar, le groupe, l'artefact et la version Maven disparaissent.
  - Aucun composant n'a d'empreinte, de licence, de référence externe ni de CPE. L'URL est dans `nix:fetch_url`.
- **GN7** : tenue.
  - En `--buildtime`, 619 et 620 composants, avec 3069 et 3073 arêtes.
  - 156 et 157 ont une URL de récupération, et 255 un CPE. Aucun n'a d'empreinte ni de licence.
- **GN8** : tenue.
  - En mode par défaut, hors réseau et en ligne donnent le même SBOM.
  - En `--buildtime`, les 62 lignes d'écart sont toutes des CPE. Hors réseau, sbomnix ne télécharge pas son dictionnaire (« Failed downloading cpedict ») et devine d'autres fournisseurs : `pcre2:pcre2` contre `pcre:pcre2`, `bison:bison` contre `gnu:bison`.
  - Des deux côtés, 255 composants ont un CPE.
- **GN9** : tenue.
  - Les 3 fichiers de Hermeto sont retrouvés par l'URL, en mode par défaut comme en `--buildtime`.
  - La somme du verrou n'est dans aucun SBOM de sbomnix. Elle figure 3 fois dans celui de Hermeto.
  - Aucun PURL n'est égal (`pkg:nix` contre `pkg:generic` et `pkg:maven`). Une fois le type retiré, seul le nom `is-number-7.0.0.tgz` coïncide.

**Licences à 0** : sbomnix dit au journal qu'il saute les métadonnées de nixpkgs pour une cible en chemin du store (« No nixpkgs metadata source is available for store-path targets »), et conseille une référence de flake. *(Borné par l'erratum : ce message explique l'absence de métadonnées de nixpkgs, pas celle des licences de ces trois artefacts. `generic.nix` ne leur pose aucun `meta`, et qu'une cible de flake leur donne une licence n'est pas mesuré.)* *(Mesuré le 01/12 par SM1, SM2 et SM2 bis : sur une cible de flake, 0 licence. Une licence posée à la main n'est pas reprise tant que le fichier porte un nom d'archive, `.tgz` ici, car sbomnix écarte ces noms des métadonnées.)*

### Relectures npm et pnpm

- **NBN** : tenue en partie.
  - `fetchNpmDeps` accepte l'`integrity` remplacée, celle d'un contenu vide, posée sur `@types/prop-types`. La passe `fakeHash` donne une autre empreinte globale (`sha256-xOMKx02X…` contre `sha256-wPzw+IXw…`), et la sortie se construit.
  - L'installation échoue (code 1), sur `ENOTCACHED` : npm, en mode « only-if-cached », ne trouve pas l'archive dans le cache. *(Corrigé par l'erratum : la première version disait que le message ne parlait pas d'integrity. Le journal complet, lu au journal [cdx-temoins-generic-erratum-2](resultats/cdx-temoins-generic-erratum-2.log), montre deux avertissements avant l'échec : les données de `@types/prop-types`, sous l'integrity remplacée, « seems to be corrupted » ; npm vide le cache, réessaie, et échoue hors réseau.)*
  - Le contrôle par paquet a donc lieu à l'installation, par npm, et non à la récupération.
- **NR1** : tenue.
  - Dans les deux voies de Nix, la référence `distribution` est présente : 69 avec `importNpmLock`, 70 avec `fetchNpmDeps`. Aucune ne porte d'empreinte.
  - Après `npm ci`, 70 sur 70 en portent une.
- **NR2** : démentie pour sa première branche.
  - Le verrou caché des deux copies de Nix a 70 `integrity`, contre 71 pour celui d'après `npm ci`.
  - Ses `resolved` sont des `file:` avec `importNpmLock` (70), et les adresses du registre avec `fetchNpmDeps`.
  - Dans les copies de Nix, le verrou caché et les dossiers des paquets datent tous de l'époque 1, celle du store. Aucun dossier n'est plus récent que le verrou caché.
- **NR3** : tenue.
  - Hors réseau, `npm ls --all --long` rapporte 0 `integrity` dans les deux copies de Nix, pour 141 nœuds. La copie d'après `npm ci` en rapporte 113, pour 119 nœuds. *(Corrigé par l'erratum : ces « nœuds » comptaient les objets du JSON qui ont une clé `version`. Les entrées de dépendance sont 118 après `npm ci`, 120 avec `importNpmLock` et 118 avec `fetchNpmDeps`.)*
  - **La perte se produit donc dans la vue de npm, en amont de `cyclonedx-npm`.**
  - Deux points ne sont pas lus : pourquoi npm ne tire pas les `integrity` du verrou caché, et d'où viennent les 22 objets de plus. *(Le premier est lu le 01/12 par NC1 : le verrou caché est rejeté comme périmé, « out of date, updated: bar ».)*
- **PG1** : démentie.
  - Les 22 correspondances sont exactes (`exact-direct-match`), cherchées par langage, espace et nom de paquet. Le composant n'a aucun CPE.
  - Chez Hermeto, le paquet jsr s'appelle `hono`, sans groupe. Le scope n'est que dans le PURL (`pkg:npm/%40hono/hono@4.12.23?repository_url=https://npm.jsr.io`).
  - Grype a donc cherché le paquet npm `hono`, et lui a relié ses avis, par exemple GHSA-8j4g-w8fx-2239 (« <4.12.34 »).
  - `pnpm sbom` nomme le même paquet `@jsr/hono__hono`, dans le groupe `@jsr`, et Grype n'y relie rien.
  - Que les avis du paquet npm `hono` concernent le paquet jsr `@hono/hono` 4.12.23 n'est toujours pas vérifié.

### Ce que ce passage établit, sur ces scénarios

- **`generic`** :
  - Nix récupère les artefacts avec la somme du verrou telle quelle. Rien n'est pris au premier téléchargement : c'est le seul type mesuré dont la colonne « 1er télé. » est à 0. *(Borné par l'erratum : `cargo` et `importNpmLock` prennent aussi dans le verrou les sommes des paquets du registre ; leur 1 vient de la dépendance git de leur scénario.)*
  - Le témoin a converti le verrou YAML en JSON sur le poste (`yq`), et réécrit la règle d'URL Maven de Hermeto dans `generic.nix`. *(Reformulé par l'erratum : la première version avait la forme d'un conseil.)*
- **Le SBOM de `generic`** : aucun générateur essayé ne lit ce verrou. sbomnix décrit les fichiers par leur URL seule, sans somme, version, coordonnées Maven ni licence (avec une cible en chemin du store, et sans `meta` posé).
- **npm** :
  - Avec `fetchNpmDeps`, une `integrity` fausse dans le verrou passe la récupération. Seule l'installation l'arrête : npm avertit que l'archive « seems to be corrupted », puis échoue sur un cache absent. *(Corrigé par l'erratum.)*
  - La perte des empreintes de référence se produit dans `npm ls`, avant le générateur.
- **Grype et le nommage des paquets jsr** : sur le SBOM de Hermeto, Grype relie le paquet jsr aux avis du paquet npm de même nom court ; sur celui de `pnpm sbom`, à rien. Que l'un ou l'autre soit juste n'est pas vérifié.

### Corrections de la clôture précédente

- **`generic` avait été omis.** La liste des restes à laquelle le propriétaire a répondu « tout » le nommait. Pourtant, la lecture retenue, la ligne « Restent non lancés » et le message de clôture n'en parlaient pas. Il est lancé ici.
- **La consommation par la 05 et la 06 manquait aussi** à la ligne « Restent non lancés ». Elle était encore ouverte au côte à côte des huit types, et elle n'est toujours pas lancée.
- **Annotations en place** :
  - le complément du côte à côte reçoit une ligne `generic`, et sa case « Témoin négatif » de `fetchNpmDeps` est remplie ;
  - la phrase « La cause n'est pas lue » (NB4, et la synthèse des restes) renvoie à NR3 ;
  - la ligne pnpm du tableau GR3 et la synthèse des restes reçoivent le mécanisme lu par PG1 ;
  - la ligne « Restent non lancés » est complétée.

**Restent non lancés** :
- deb et rpm, qui sont les essais du propriétaire ;
- la place dans la plateforme ;
- la consommation par la 05 et la 06 ;
- les quatre scénarios `generic` d'authentification et d'URL injoignable.

**Ce qui reste sur le poste, en plus** :
- dans le store, sans racine : les trois fichiers récupérés, leurs liens et la sortie de dépendances de NBN ;
- dans `~/.cache/supply-chain-argo-l3/cdx-temoins/` : `generic/` (copies, verrous en JSON et SBOM de sbomnix), `npm-relecture/` et `npm-fetch/negatif`.

**Aucune recommandation.**

### Erratum du témoin `generic` et des relectures (01/12/2026, 07:41:28 UTC), sur relecture du conseiller

Les deux sections qui précèdent et le complément du côte à côte sont corrigés en place. Leur première version va du commit `fd67e9e4` au commit `b411d813`. Les lectures nouvelles sont aux journaux [cdx-temoins-generic-erratum-1](resultats/cdx-temoins-generic-erratum-1.log) et [-2](resultats/cdx-temoins-generic-erratum-2.log), du 01/12/2026, de 07:40:11 à 07:40:17 UTC, script [`generic-erratum.sh`](cdx-temoins/generic-erratum.sh).

- **Un verdict corrigé, NBN** : la première version disait que le message d'échec ne parlait pas d'integrity. Le journal d'installation complet contient deux avertissements sur l'archive de `@types/prop-types` : sous l'integrity remplacée, elle « seems to be corrupted ». npm vide le cache, réessaie, puis échoue hors réseau sur `ENOTCACHED`. NBN reste « tenue en partie », mais le contrôle par npm est maintenant lu, et non plus déduit.
- **Faits qui étaient hors journal**, maintenant relus au journal 1 :
  - le nom du paquet jsr chez Hermeto (`hono`, sans groupe) et chez `pnpm sbom` (`hono__hono`, groupe `@jsr`) ;
  - le `metadata.tools` du SBOM sbomnix de `~/test2` (sbomnix 1.10.0) et l'appel de `run.sh` (`--buildtime --cdx --spdx`).
- **Une affirmation K sans lecture** : « Nix ne lit pas le YAML ». Elle est relue : Nix 2.34.9 a `fromJSON` et `fromTOML`, et pas de `fromYAML`.
- **Bornes ajoutées** :
  - « seul type à 0 au premier téléchargement » : `cargo` et `importNpmLock` prennent aussi dans le verrou les sommes du registre, et leur 1 vient de la dépendance git du scénario ;
  - « aucun lecteur du verrou » et « seule pièce » : seul `cdxgen` a été cherché ;
  - licences à 0 : le message de sbomnix explique l'absence de métadonnées de nixpkgs. `generic.nix` ne pose aucun `meta`, et une cible de flake n'est pas mesurée ;
  - `fetchurl` : seuls ses attributs nommés se limitent à sha1, sha256 et sha512. Par `hash = "algo:…"`, l'ensemble accepté est celui de Nix, non lu ;
  - NR3 : les « nœuds » comptaient les objets JSON qui ont une clé `version`. Les entrées de dépendance sont 118, 120 et 118. Le résultat (0 `integrity`) ne change pas.
- **Une phrase en forme de conseil** (« Il faut toutefois convertir le verrou… ») est réécrite en fait du témoin.
- **Date** : l'en-tête de `generic.nix` disait 01/12, alors qu'il a été écrit le 30/11 en UTC.

**Restent non lancés, complétés** :
- deb et rpm, qui sont les essais du propriétaire ;
- la place dans la plateforme ;
- la consommation par la 05 et la 06 ;
- les quatre scénarios `generic` d'authentification et d'URL injoignable ;
- pourquoi npm ne tire pas les `integrity` du verrou caché, dans les copies de Nix ;
- sbomnix sur une cible de flake, et avec un `meta` posé sur les artefacts.

*(Les trois derniers sont lancés le 01/12 : voir « Restes de `generic`, de npm et de sbomnix ».)*

**Données privées, à relire avant toute poussée** : le cadrage du témoin `generic` et le journal erratum-1 citent l'appel de sbomnix de `~/test2/sbom-pipeline/run.sh` et le `metadata.tools` de son SBOM. C'est à relire avec la section test2 et GR4.

**Aucune recommandation.**

## Restes de `generic`, de npm et de sbomnix : cadrage et prédictions (01/12/2026, 07:59:47 UTC)

**Demande du propriétaire** : « continue », après l'erratum. Lue comme : lancer les restes que la session peut lancer sans lui.

**Lecture retenue** :
- **Lancés** :
  - les quatre scénarios `generic` restants du corpus : authentification basique, porteur, identifiants faux, URL injoignable ;
  - un témoin des miroirs par empreinte, hors corpus ;
  - la cause des `integrity` perdues par `npm ls` (NR3) ;
  - sbomnix sur une cible de flake, sans puis avec `meta`, et `hello` de nixpkgs en témoin positif.
- **Installations** : aucune.
  - Le serveur de remplacement est un script Python de la bibliothèque standard, [`serveur-auth.py`](cdx-temoins/serveur-auth.py).
  - Le certificat auto-signé est fait par l'`openssl` déjà sur le poste (Homebrew, 4.1.0).
- **Pas lancés** :
  - deb et rpm, qui sont les essais du propriétaire ;
  - la place dans la plateforme ;
  - la consommation par la 05 et la 06 ;
  - la voie `netrcImpureEnvVars` de `fetchurl` : elle lit l'environnement du démon Nix, que seul `sudo` peut poser. Non lancée ne veut pas dire impossible ;
  - Hermeto lui-même : son côté est lu, avec le SBOM attendu du corpus. Le Nexus de ses essais n'est pas monté.

**Écarts au corpus** :
- **Serveur** : le Nexus des essais de Hermeto est remplacé par `serveur-auth.py`.
  - HTTPS sur 127.0.0.1 seulement, certificat auto-signé, un seul fichier servi, au chemin de l'URL du verrou.
  - Il exige l'authentification de la première entrée du verrou. Il journalise chaque requête (authentification absente, juste ou fausse, et statut), sans aucune valeur d'identifiant.
- **Ports** : le port 8443 du corpus est pris sur le poste par un service non identifié. Les URL des copies passent de 8443 à 18443 et de 8445 à 18445, pour qu'aucune construction n'envoie les identifiants du corpus à ce service. Elles ne diffèrent de celles de Hermeto que par le port.
- **Fichier servi** : la roue six 1.17.0, récupérée sur PyPI par un `fetchurl` à la somme du verrou.
- **Identifiants** : lus dans le verrou au moment de l'évaluation, jamais écrits dans git. Le journal passe par un masque et ne donne que des comptes.

**Lu avant les prédictions (K)** :
- **Hermeto 0.64.0** :
  - **Variables d'environnement** : les champs d'authentification acceptent des références `$NOM`, développées au téléchargement (`models.py`, l. 57-80). *(Corrigé par l'erratum : elles sont développées par les validateurs des champs, donc à la lecture du verrou (`models.py`, l. 93-96 et 110-113), juste avant le téléchargement (`main.py`, l. 87 puis 99).)* Le verrou peut donc ne porter que des références.
  - **En-têtes envoyés** : `Authorization: Basic <base64>`, ou l'en-tête choisi pour un porteur (l. 82-108).
  - **Essais** : ceux d'authentification ne tournent qu'avec un Nexus local (`HERMETO_TEST_LOCAL_NEXUS=1`, `test_generic.py`, l. 113-138). Ceux des identifiants faux et de l'URL injoignable attendent l'erreur « Could not download » (l. 21 et 133).
  - **SBOM attendu** : un composant `pkg:generic` avec l'URL de distribution, sans identifiant (relu au journal).
- **`fetchurl` de nixpkgs 9de57ddb** :
  - **Trois voies pour un identifiant** : `curlOpts` ou `curlOptsList`, écrits dans la dérivation ; `netrcPhase`, du code shell qui écrit un fichier netrc pendant la construction, avec `netrcImpureEnvVars` ; la variable `NIX_CURL_FLAGS`, dans `impureEnvVars` (`default.nix`, l. 114-118, 164, 187 et 387).
  - **TLS** : avec une somme connue et sans `netrcPhase`, `SSL_CERT_FILE` vaut `/no-cert-file.crt` (l. 335-350), et curl reçoit `--insecure` (`builder.sh`, l. 36-38). Le commentaire du code ne lève la vérification que si aucun identifiant n'est requis, mais un identifiant passé par `curlOptsList` ne change pas ce choix. Avec `netrcPhase`, `SSL_CERT_FILE` est le paquet `cacert` de nixpkgs.
  - **Échec à l'URL** : curl réessaie (`--retry 3 --retry-all-errors`, l. 28-29). Ensuite, `fetchurl` essaie les miroirs par empreinte, `https://tarballs.nixos.org/<algo>/<somme>` par défaut (l. 93-130 et 220 ; `config.nix`, l. 446-448).
- **Nix 2.34.9** : d'où viennent les `impureEnvVars` quand la construction passe par le démon n'a pas été lu.
- **npm 11.19.1 de nixpkgs** :
  - **Rejet du verrou caché** : arborist le rejette si un dossier est plus récent que lui, si un dossier manque au verrou, ou si une entrée du verrou manque au dossier (`shrinkwrap.js`, l. 131-208). Il écrit le motif en journal verbeux (« failed to load », l. 501).
  - **Espaces de travail** : leurs dossiers, hors de `node_modules`, sont aussi parcourus (l. 193-203).
  - **Correctif de nixpkgs** : il saute le verrou caché quand `NIX_NODEJS_BUILDNPMPACKAGE` est posée (`load-actual.js`, l. 124 ; `node-npm-build-npm-package-logic.patch`). Le crochet `npmConfigHook` la pose (`npm-config-hook.sh`, l. 7).
  - **Témoins** : NR3 a lancé `npm ls` sous `env -i`, donc sans cette variable. Les témoins npm lancent `cyclonedx-npm` sur le poste, hors de toute construction Nix.
  - **Dates** : dans les copies de Nix, le verrou caché date de l'époque 1 (NR2), et les dossiers d'espaces de travail de la source (`foo`, `bar`, `baz`…) datent de la copie.
- **sbomnix 1.10.0** : pour une cible de flake, il cherche les métadonnées dans les paquets du flake et de nixpkgs. Il n'accepte une ligne que si son `drvPath` ou son `outPath` égale celui du composant (`package_meta.nix`, l. 5-8).

**Prédictions** :

*`generic`, authentification et URL injoignable*
- **GA1**, basique par `curlOptsList` :
  - la construction réussit, avec la somme du verrou, et le serveur reçoit l'identifiant juste ;
  - le mot de passe est en clair dans le `.drv` du store, lisible par tous (`r--r--r--`).
- **GA2**, porteur par `curlOptsList` : de même, et le jeton est dans le `.drv`.
- **GA1 et GA2, TLS** : le certificat auto-signé est accepté, sans vérification. La dérivation porte `SSL_CERT_FILE = /no-cert-file.crt`.
- **GA3**, basique par `netrcPhase` :
  - la vérification TLS est active, et le certificat auto-signé est refusé : aucune requête HTTP n'arrive au serveur ;
  - les miroirs par empreinte n'ont pas le fichier, et la construction échoue (incertain) ;
  - les identifiants sont dans le `.drv`, dans le code de la phase.
- **GA3b**, `netrcPhase` avec le certificat du serveur posé par `env.SSL_CERT_FILE` (choix du témoin) : la construction réussit, et les identifiants sont dans le `.drv`.
- **GA4**, `NIX_CURL_FLAGS` posée dans l'environnement du client `nix`, sans identifiant dans la dérivation :
  - la variable n'atteint pas la construction, qui tourne sous le démon ;
  - le serveur ne reçoit aucune authentification, et la construction échoue (incertain : la source de l'environnement en mode démon n'est pas lue).
- **GA5**, identifiants faux :
  - le serveur répond 401 et curl réessaie : 4 requêtes avec l'identifiant faux (incertain sur le nombre) ;
  - puis les miroirs par empreinte, qui n'ont pas la roue (incertain) : échec, « cannot download … from any mirror ».
- **GA6**, URL injoignable avec la somme du corpus : 404, puis les miroirs, puis échec (incertain : dépend de `tarballs.nixos.org`).
- **GA7**, même URL, somme de la source de `hello` 2.12.3 (témoin hors corpus) : la construction réussit par `https://tarballs.nixos.org/sha256/…`, et le fichier a la somme de `hello` (incertain : la présence de cette source sur le miroir n'est pas lue).
- **GA8**, même nom et même somme que GA1, sans identifiant : la sortie est déjà dans le store. Rien n'est téléchargé, et le serveur ne reçoit aucune requête.
- **GA9**, sbomnix sur GA1, GA2, GA3b et GA7, en mode par défaut et en `--buildtime` :
  - aucun identifiant dans les SBOM CycloneDX, SPDX et CSV (incertain pour `--buildtime`) ;
  - `nix:fetch_url` porte l'URL du verrou, y compris pour GA7, dont le fichier vient du miroir.

*npm*
- **NC1** : en journal verbeux, npm dit rejeter le verrou caché dans les deux copies de Nix, et pas dans celle d'après `npm ci`. Motif prévu : « out of date, updated: » suivi d'un dossier d'espace de travail (incertain).
- **NC2** : dans des copies à part, le verrou caché redaté à maintenant est accepté, et `npm ls` rapporte des `integrity` (si le motif de NC1 est une date).
- **NC3** : dans la copie d'après `npm ci`, `NIX_NODEJS_BUILDNPMPACKAGE=1` fait sauter le verrou caché : 0 `integrity`.

*sbomnix*
- **SM1**, cible de flake sans `meta` : le message sur les cibles en chemin du store disparaît, et les licences restent à 0.
- **SM2**, licence posée par le témoin : le composant `is-number` porte MIT (incertain : appariement par `drvPath`). Ce serait le transport d'une licence écrite à la main, pas une licence tirée de l'artefact.
- **SM3**, `hello` : sa licence (GPL-3.0-or-later) est dans le SBOM.

**Bornes** :
- un artefact par scénario ; un serveur de remplacement, pas un Nexus ;
- les miroirs par empreinte par défaut seulement ; un miroir privé n'est pas essayé ;
- Hermeto lu, pas lancé.

Scripts : [`generic-auth.sh`](cdx-temoins/generic-auth.sh) avec [`generic-auth.nix`](cdx-temoins/generic-auth.nix) et [`serveur-auth.py`](cdx-temoins/serveur-auth.py) ; [`npm-cause.sh`](cdx-temoins/npm-cause.sh) ; [`sbomnix-flake.sh`](cdx-temoins/sbomnix-flake.sh) avec [`generic-flake.nix`](cdx-temoins/generic-flake.nix).

### Montage corrigé et prédictions complémentaires (01/12/2026, 08:06:04 UTC)

Écrits après les journaux [generic-auth-1](resultats/cdx-temoin-generic-auth-1.log), [generic-auth-2](resultats/cdx-temoin-generic-auth-2.log), [npm-cause-1](resultats/cdx-temoin-npm-cause-1.log) et [sbomnix-flake-1](resultats/cdx-temoin-sbomnix-flake-1.log), et avant le journal restes-complements-1. Les verdicts sont à la section suivante.

**Montage corrigé, prédictions inchangées** (journal generic-auth-2) :
- **GA3b** : le certificat du serveur était fusionné dans le résultat de `fetchurl`, et non dans ses arguments. La dérivation gardait donc le `cacert` de nixpkgs. Il passe maintenant par `derivationArgs`, et la dérivation de GA1 est inchangée (relu au journal 2).
- **GA7** : la somme de `hello` était écrite sous la forme SRI. `outputHashAlgo` restait vide, et l'URL du miroir devenait `https://tarballs.nixos.org//sha256-…`. GA7 est refait sous la forme du verrou, `sha256:<hex>`.

**Lu après les premiers journaux (K)** :
- **Filtre de sbomnix** : il écarte des métadonnées tout composant dont le nom ressemble à une archive (`.tgz`, `.tar.*`, `.zip`, `.whl`, `.gem`, `.crate`, `.deb`, `.rpm`…). Voir `artifacts.py`, l. 9-44, appelé par `package_meta.py`, l. 277. `.jar` n'y est pas.
- **Miroir** : `copy-tarballs.pl` range chaque fichier de `tarballs.nixos.org` sous `sha256/`, en base16 et en base32.

**Prédictions complémentaires** :
- **RC1** : sous la forme base32 aussi, le miroir répond 404 pour `hello` 2.12.3 et pour la roue six.
- **RC2** : la source de `hello` 2.10 (ancienne somme de nixpkgs, `0ssi1wpa…` en base32) est sur le miroir.
  - Avec l'URL injoignable du corpus, la construction réussit par `tarballs.nixos.org`.
  - sbomnix inscrit l'URL injoignable dans `nix:fetch_url`.
  - Incertain : cette somme est donnée de mémoire. Un HEAD la vérifie d'abord, et RC2 n'est pas lancé si le miroir ne l'a pas.
- **RC3** : le filtre écarte `is-number-7.0.0.tgz` et la roue, mais ni `is-number-7.0.0` ni les `.jar`.
- **SM2 bis** : le fichier est nommé `is-number-7.0.0`, sans extension, et exposé sous l'attribut `is-number` avec la licence posée par le témoin. Il porte alors MIT dans le SBOM (incertain : la recherche par attribut dans les paquets du flake n'est pas mesurée).

Script : [`restes-complements.sh`](cdx-temoins/restes-complements.sh). `generic-flake.nix` reçoit le paramètre `nomPaquet`, qui ne change rien quand il est absent.

## Restes de `generic`, de npm et de sbomnix : verdicts (01/12/2026, 08:08:50 UTC)

**Journaux**, du 01/12/2026 :
- [cdx-temoin-generic-auth-1](resultats/cdx-temoin-generic-auth-1.log), de 08:00:03 à 08:01:04 UTC ;
- [cdx-temoin-generic-auth-2](resultats/cdx-temoin-generic-auth-2.log), de 08:02:29 à 08:02:42 UTC, montage corrigé ;
- [cdx-temoin-npm-cause-1](resultats/cdx-temoin-npm-cause-1.log), de 07:59:52 à 07:59:55 UTC ;
- [cdx-temoin-sbomnix-flake-1](resultats/cdx-temoin-sbomnix-flake-1.log), de 08:03:02 à 08:03:51 UTC ;
- [cdx-temoin-restes-complements-1](resultats/cdx-temoin-restes-complements-1.log), de 08:06:22 à 08:06:44 UTC.

### `generic` : authentification et URL injoignable

**Montage** :
- La roue servie a la somme du verrou (`4721f391…`).
- Le curl du poste, sans `-k`, refuse le certificat (code 60). Avec `-k`, le serveur répond 401 sans identifiant et 200 avec l'identifiant juste.
- Aucune URL des copies ne vise 8443 ni 8445.

**Verdicts** :
- **GA1**, basique par `curlOptsList` : tenue.
  - La construction réussit, et la sortie a la somme du verrou. Le serveur a reçu une requête, avec l'identifiant juste (200).
  - Le mot de passe est en clair dans le `.drv` (1 ligne), lisible par tous (`-r--r--r--`).
- **GA2**, porteur par `curlOptsList` : tenue. Une requête juste ; le jeton est dans le `.drv`.
- **TLS de GA1 et GA2** : tenue. La dérivation porte `SSL_CERT_FILE = /no-cert-file.crt`, et le certificat auto-signé est accepté. L'identifiant part donc vers un serveur dont le certificat n'est pas vérifié.
- **GA3**, basique par `netrcPhase` : tenue.
  - `SSL_CERT_FILE` est le `nss-cacert-3.131.1` de nixpkgs. curl refuse le certificat auto-signé (code 60), réessaie, et le serveur ne reçoit aucune requête.
  - Fin : « cannot download … from any mirror ».
  - Les identifiants sont dans le `.drv`, dans le code de la phase.
- **GA3b** : tenue au journal 2, avec le montage corrigé.
  - Au journal 1, le certificat n'avait pas atteint la dérivation (`SSL_CERT_FILE` restait le `cacert`), et la construction a échoué comme GA3.
  - Au journal 2, `SSL_CERT_FILE` est le certificat du serveur, copié dans le store. La construction réussit, avec une requête juste, et les identifiants sont dans le `.drv`.
- **GA4**, `NIX_CURL_FLAGS` dans l'environnement du client : tenue. Le serveur reçoit 4 requêtes sans authentification (401), et la construction échoue. Que la variable soit lue dans l'environnement du démon n'est ni lu ni mesuré. *(Lu le 01/12 dans `derivation-builder.cc`, l. 1129-1139 : les variables impures d'une dérivation à sortie fixe prennent la valeur de l'environnement du démon. Le mécanisme est mesuré par P1 et P2, dans « Restes qui demandent sudo : verdicts », mais pas pour `NIX_CURL_FLAGS` elle-même.)*
- **GA5**, identifiants faux : tenue. Le serveur reçoit 4 requêtes avec l'identifiant faux (401), puis la construction échoue (« cannot download … from any mirror »). L'identifiant faux est aussi dans le `.drv`. *(Deuxième passe : après ces requêtes, `builder.sh` interroge les miroirs par empreinte avec le même tableau `curl`, et M2 mesure qu'un miroir reçoit alors l'en-tête `Authorization`. Une requête HEAD vers `tarballs.nixos.org`, avec ces faux identifiants, est donc probable. Elle est déduite, pas observée.)*
- **GA6**, URL injoignable du corpus : tenue. 4 réponses 404, puis échec. Le miroir répond 404 pour cette somme (HEAD, journal 2).
- **GA7** : démentie.
  - Au journal 1, la somme SRI de `hello` 2.12.3 laissait `outputHashAlgo` vide (lu dans la dérivation). *(Corrigé par l'erratum : l'URL `https://tarballs.nixos.org//sha256-DV9g…` est composée par le témoin, à partir de ces attributs et de `builder.sh`, l. 102. Aucune requête au miroir n'est journalisée, et le miroir répond 404 aussi sous la forme hexadécimale.)*
  - Au journal 2, sous la forme `sha256:<hex>`, la construction échoue aussi.
  - Le miroir n'a pas cette source : 404 en base16 et en base32 (RC1).
- **GA8**, même nom et même somme que GA1, sans identifiant : tenue. La sortie de GA1 est rendue sans aucune requête au serveur. La dérivation diffère, mais le chemin de sortie est le même.
- **GA9**, sbomnix : tenue.
  - Aucun identifiant dans les SBOM CycloneDX, SPDX et CSV de GA1, GA2 et GA3b, en mode par défaut comme en `--buildtime`.
  - `nix:fetch_url` porte l'URL du verrou. Pour GA7, sans sortie, la mesure est faite par RC2.
- **RC1** : tenue. Sous les formes base16 et base32, le miroir répond 404 pour `hello` 2.12.3 et pour la roue six.
- **RC2** : tenue.
  - La source de `hello` 2.10 est sur le miroir : HEAD 301. *(Identité vérifiée par l'erratum, E2 : l'archive a 315 entrées, qui commencent par `hello-2.10/`. La somme avait été donnée de mémoire.)*
  - Avec l'URL injoignable, curl essaie 4 fois (404), puis « trying https://tarballs.nixos.org/sha256/31e06613… », et la construction réussit.
  - La sortie a la somme attendue et commence par l'en-tête gzip (`1f 8b`).
  - sbomnix inscrit `http://example.com/this_path_should_definitely_not_exist` dans `nix:fetch_url`, alors que le fichier vient du miroir.

### npm : cause des `integrity` perdues

- **NC1** : tenue.
  - Dans les deux copies de Nix, npm journalise « failed to load node_modules/.package-lock.json out of date, updated: bar ». Rien de tel dans la copie d'après `npm ci`.
  - Le verrou caché date de l'époque 1. Les dossiers `bar`, `baz`, `eggs-packages`, `eggs-packages/eggs`, `foo` et `spam-packages/spam` datent de la copie.
- **NC2** : tenue en partie.
  - Copie de `fetchNpmDeps`, verrou caché redaté : accepté, et 112 `integrity`, contre 113 après `npm ci`. L'écart d'une unité n'est pas lu. *(Lu par la deuxième passe, G1 : c'est `is-positive`, la dépendance git.)*
  - Copie de `importNpmLock` : un second motif apparaît, « missing from lockfile: ../../../../../../../nix/store/5hnkq3ar…-source ». C'est un lien vers une source du store, que le verrou caché ne connaît pas. Toujours 0 `integrity`.
- **NC3** : tenue. Avec `NIX_NODEJS_BUILDNPMPACKAGE=1`, la copie d'après `npm ci` donne 0 `integrity`.
- **NC0** : les témoins npm lançaient `cyclonedx-npm` sur le poste, sous `env -i` : au journal pour `npm-fetch.sh` (l. 37), et dans le script pour `npm.sh` (tableau `run`, l. 45). Aucun de leurs journaux ne cite la variable.

### sbomnix : cible de flake et licences

- **SM1** : tenue.
  - Sur la cible de flake, le message sur les cibles en chemin du store disparaît. sbomnix dit « No package metadata matched component derivation or output paths ».
  - Licences 0.
- **SM2** : démentie.
  - La licence MIT est bien sur le fichier (`nix eval` la lit), et le fichier est exposé sous un attribut de même `drvPath`.
  - Pourtant le SBOM n'a aucune licence, avec le même message que SM1.
  - Cause, lue après coup (RC3) : sbomnix écarte des métadonnées les noms d'archive, dont `is-number-7.0.0.tgz`.
- **RC3** : tenue. Le filtre écarte `is-number-7.0.0.tgz` et la roue six, mais ni `is-number-7.0.0` ni `ant.jar` ni `ant-launcher.jar`.
- **SM2 bis** : tenue.
  - Le fichier, nommé `is-number-7.0.0` et exposé sous l'attribut `is-number`, porte MIT dans le CycloneDX et dans le SPDX (`licenseDeclared`).
  - Sa version reste vide : PURL `pkg:nix/is-number-7.0.0`.
  - Le contenu est le même (sha256 `7b75c105…`), mais le nom dans le store change, donc le chemin aussi.
- **SM3** : tenue. Pour `hello` de nixpkgs, sbomnix écrit GPL-3.0-or-later, et des licences pour 3 des 4 composants de sa fermeture : glibc, libidn2, libunistring ; xgcc n'en a pas.

### Ce que ce passage établit, sur ces scénarios

- **Identifiants avec `fetchurl` de nixpkgs** :
  - Dans les deux voies lancées, `curlOptsList` et `netrcPhase`, le témoin a écrit l'identifiant tel quel, lu dans le verrou (`generic-auth.nix`, l. 22, 23 et 28). Il est alors en clair dans le `.drv`, lisible par tous sur le poste. *(Borné par l'erratum : c'est vrai de valeurs littérales écrites ainsi, et pour le `fetchurl` de nixpkgs seulement. Le récupérateur intégré de Nix, avec `netrc-file`, n'est ni lu ni lancé.)* *(Deuxième passe : `builtins.fetchurl` à l'évaluation, avec le netrc du client, est lancé, B1 à B3. `builtin:fetchurl` ne l'est toujours pas.)* *(Lancé le 01/12 par le propriétaire, avec le netrc du démon : P3 à P5.)*
  - Celle qui passerait par l'environnement du démon n'est pas lancée. *(Lancée le 01/12 par le propriétaire, P1 et P2 : les identifiants restent hors du store, mais toute dérivation à sortie fixe qui nomme les variables les reçoit.)* L'environnement du client n'atteint pas la construction : la variable y était bien posée (29 caractères, exportée, erratum E4).
  - Hermeto lit l'identifiant dans le verrou, ou dans une variable d'environnement développée à la lecture du verrou, juste avant le téléchargement (lu, pas lancé). *(Corrigé par l'erratum : la première version disait « au téléchargement ».)* *(Lancé par la deuxième passe, H1 à H6, avec l'image 0.65.1.)*
  - Ni sbomnix ni le SBOM attendu de Hermeto ne contiennent d'identifiant.
- **TLS** : avec une somme connue et un identifiant par `curlOptsList`, le certificat du serveur n'est pas vérifié. Avec `netrcPhase`, il l'est, contre le `cacert` de nixpkgs. Pour GA3b bis, le témoin a fourni le certificat du serveur par `derivationArgs`. *(Reformulé par l'erratum : la première version avait la forme d'un conseil.)*
- **Échec à l'URL** : identifiants faux et URL injoignable font échouer la construction, comme ils font échouer Hermeto selon ses essais. Mais `fetchurl` essaie ensuite `tarballs.nixos.org` par la somme. *(Deuxième passe : les identifiants de `curlOptsList` partent aussi au miroir, M2.)*
  - Quand le miroir a le fichier, la construction réussit malgré l'URL du verrou (RC2). Le contenu reste contrôlé par la somme.
  - L'URL inscrite par sbomnix n'est alors pas celle d'où vient le fichier.
- **Une fois la sortie dans le store**, la reconstruire ne demande plus d'identifiant (GA8).
- **npm** *(borné par l'erratum : la première version généralisait aux « copies de Nix »)* :
  - **Assemblage du témoin** : `npm.sh` et `npm-fetch.sh` copient la source par `cp -r`, puis le `node_modules` de Nix par `cp -a` (`npm.sh`, l. 44 et 46 ; `npm-fetch.sh`, l. 34-35 ; journal erratum-2). Les dossiers d'espaces de travail datent donc de la copie, et le verrou caché de l'époque 1. Le rejet mesuré tient à cet assemblage.
  - **Copie `fetchNpmDeps`** : rejet sur la date. Une fois le verrou caché redaté, `npm ls` rapporte 112 `integrity`, et `cyclonedx-npm` écrit 69 empreintes de référence, contre 0 avant et 70 après `npm ci` (erratum E3).
  - **Copie `importNpmLock`** : un second motif apparaît, un lien vers une source du store absent du verrou caché, et il reste 0 `integrity`.
  - **Dans une construction** par `buildNpmPackage` : la variable du correctif de nixpkgs n'a été que posée à la main, hors construction (NC3). Ce qui se passe dans une vraie construction n'est pas mesuré. *(Mesuré par la deuxième passe : 0 `integrity` et 0 empreinte de référence dans les deux voies, avec la variable telle que la pose le crochet, N1, N2 et C1. Pour `fetchNpmDeps`, une étape SBOM qui efface la variable retrouve 112 `integrity` et 69 empreintes, C5.)*
- **Licences avec sbomnix** :
  - Elles viennent des `meta` de nixpkgs (SM3).
  - Pour un artefact récupéré par `fetchurl`, une seule disposition a donné une licence : `meta.license` écrite par le témoin, un nom sans extension d'archive, et le fichier exposé sous l'attribut `is-number` du flake (SM2 bis). *(Reformulé par l'erratum : la première version en tirait trois conditions nécessaires. Elles n'ont pas été isolées, et aucun essai n'a de `meta` sans attribut exposé.)* *(Isolé en partie par la deuxième passe : l'extension `.jar` ne bloque rien. sbomnix cherche l'attribut sous le `pname` qu'il tire du nom dans le store, X2 et C2.)*
  - La version reste vide quand le témoin ne passe que `name`. Avec `pname` et `version`, sbomnix écrit `pkg:nix/is-number@7.0.0`, avec MIT (erratum E5).

**Restent non lancés** :
- deb et rpm, qui sont les essais du propriétaire ;
- la place dans la plateforme ;
- la consommation par la 05 et la 06 ;
- la voie `netrcImpureEnvVars`, par l'environnement du démon *(lancée le 01/12 par le propriétaire, voir « Restes qui demandent sudo : verdicts »)* ;
- un miroir par empreinte privé *(lancé par la deuxième passe)* ;
- Hermeto face au serveur de remplacement *(lancé par la deuxième passe)* ;
- l'écart 112 contre 113 de NC2 et le lien vers le store de la copie `importNpmLock` *(lus par la deuxième passe)* ;
- les entrées Maven de `generic` sous une cible de flake *(lancées par la deuxième passe)* ;
- le récupérateur intégré de Nix (`builtins.fetchurl`, `builtin:fetchurl`) avec `netrc-file` *(ajouté par l'erratum ; `builtins.fetchurl` lancé par la deuxième passe, `builtin:fetchurl` non)* ;
- `npm ls` dans une vraie construction par `buildNpmPackage` *(ajouté par l'erratum ; lancé par la deuxième passe)*.

**Ce qui reste sur le poste, en plus** :
- **Dans le store, sans racine** jusqu'au prochain ramasse-miettes :
  - les dérivations de GA1 à GA8. Celles de GA1, GA2, GA3, GA3b, GA3b bis et GA5 contiennent en clair les identifiants d'essai du corpus de Hermeto ;
  - la roue six, les sorties de GA1, GA2 et GA3b bis, la source de `hello` 2.10 (RC2), les fichiers et liens des flakes, et `hello` 2.12.3 avec sa fermeture.
- **Dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `generic-auth/`, `npm-cause/`, `sbomnix-flake/` et `restes-complements/`. `generic-auth/` garde les verrous en JSON, avec les identifiants du corpus, ainsi que le certificat, sa clé, les SBOM et le journal du serveur.

**Aucune recommandation.**

### Erratum des restes (01/12/2026, 08:16:16 UTC), sur relecture du conseiller

Les sections de ce passage sont corrigées en place. Leur première version va du commit `d41a9d73` au commit `92ada85c`.

**Journaux** :
- [cdx-temoins-restes-erratum-1](resultats/cdx-temoins-restes-erratum-1.log), de 08:14:24 à 08:14:46 UTC, script [`restes-erratum.sh`](cdx-temoins/restes-erratum.sh). Ses prédictions sont en tête du script, commité avant le lancement (`8c54c9e4`).
- [-2](resultats/cdx-temoins-restes-erratum-2.log), à 08:15:52 UTC, script [`restes-erratum-lecture.sh`](cdx-temoins/restes-erratum-lecture.sh).

**Mesures nouvelles, toutes conformes aux prédictions** :
- **E2** : la sortie de RC2 est bien la source de `hello` 2.10 (315 entrées sous `hello-2.10/`). La somme avait été donnée de mémoire.
- **E3** : sur la copie `fetchNpmDeps` au verrou caché redaté, `cyclonedx-npm` écrit 69 empreintes de référence, contre 0 avant et 70 après `npm ci`.
- **E4** : pour GA4, `NIX_CURL_FLAGS` était bien posée et exportée dans l'environnement du client (29 caractères). Le serveur reçoit encore 4 requêtes sans authentification.
- **E5** : avec `pname` et `version` passés à `fetchurl`, sbomnix écrit `pkg:nix/is-number@7.0.0`, avec la licence posée par le témoin.

**Synthèse bornée** :
- **npm** : la cause mesurée tient à l'assemblage des copies du témoin (source par `cp -r`, `node_modules` par `cp -a`). Trois cas sont maintenant séparés : `fetchNpmDeps`, `importNpmLock`, et une vraie construction, non mesurée. *(Mesurée par la deuxième passe : N1, N2, C1 et C5.)*
- **Licences de sbomnix** : une seule disposition a donné une licence, et ses trois éléments n'ont pas été isolés. La version manquait parce que seul `name` était passé. *(Isolés en partie par la deuxième passe, X2 et C2.)*
- **Identifiants** : la synthèse vaut pour des valeurs littérales et pour le `fetchurl` de nixpkgs. Le récupérateur intégré de Nix, avec `netrc-file`, rejoint les restes. *(Lancé ensuite : `builtins.fetchurl` par la deuxième passe, B1 à B3 ; `builtin:fetchurl` par le propriétaire, P3 à P5.)*
- **GA7** : l'URL `//sha256-…` est composée par le témoin. Aucune requête au miroir n'est journalisée.
- **Hermeto** : les variables d'environnement sont développées à la lecture du verrou, par les validateurs des champs, et non « au téléchargement ».
- **Conseil** : la phrase « un certificat privé doit être fourni à part » est réécrite en fait du témoin.

**Faits jusqu'ici hors journal**, relus aux journaux 1 et 2 :
- la version d'`openssl` du poste ;
- les lignes de `test_generic.py`, de `default.nix` (l. 164, 187, 335-337, 387), de `shrinkwrap.js` (l. 193-203) et de `builder.sh` (l. 102) ;
- les lignes d'assemblage des copies npm.

**Annotations en place** : les cases « empreintes » des deux côte à côte (npm, `fetchNpmDeps`), et GN6 (version).

**À relire avant toute poussée, en plus** : ce passage entier. Il note :
- un service inconnu à l'écoute sur le port 8443 du poste ;
- des `.drv` du store qui portent en clair les identifiants d'essai du corpus de Hermeto ;
- dans `~/.cache`, des verrous en JSON avec ces identifiants, ainsi qu'un certificat et sa clé TLS.

**Aucune recommandation.**

## Restes, deuxième passe : cadrage et prédictions (01/12/2026, 08:39:43 UTC)

**Demande du propriétaire** : « continue », après l'erratum des restes. Lue comme : lancer les restes que la session peut lancer sans lui, sans `sudo` ni installation.

**Lancés dans cette passe** :
- **Hermeto face au serveur de remplacement** : script [`restes2-hermeto.sh`](cdx-temoins/restes2-hermeto.sh), H1 à H6.
- **Miroir par empreinte privé, et `builtins.fetchurl` avec `netrc-file`** : script [`restes2-nix.sh`](cdx-temoins/restes2-nix.sh), M0 à M3 et B1 à B3.
- **`npm ls` dans une vraie construction, écart 112 contre 113, lien vers le store** : script [`restes2-npm.sh`](cdx-temoins/restes2-npm.sh), N1, N2, G1 et G2.
- **Entrées Maven de `generic` sous une cible de flake** : script [`restes2-maven.sh`](cdx-temoins/restes2-maven.sh), X0 à X3.
- **Lectures faites pendant ce cadrage, relues au journal** : script [`restes2-lecture.sh`](cdx-temoins/restes2-lecture.sh), R0a à R0f.

**Restent hors de cette passe** :
- deb et rpm, la place dans la plateforme, et la consommation par la 05 et la 06 : ils reviennent au propriétaire.
- La voie `netrcImpureEnvVars`, par l'environnement du démon, et `builtin:fetchurl`, construit par le démon avec le `netrc-file` du démon. La session n'est pas utilisateur de confiance du démon (`trusted-users = root`), et `/etc/nix/netrc` est absent. Les deux demandent `sudo`.

**Montage** :
- **Hermeto** :
  - C'est l'image locale `ghcr.io/hermetoproject/hermeto` en 0.65.1 (digest `5ac14e12…`), jamais tirée ici.
  - Le code cité jusqu'ici est celui de la 0.64.0 du corpus. Dans l'image, `generic/main.py` est identique, `generic/models.py` ne diffère que par la table des classificateurs Maven, et `general.py` ajoute un en-tête `User-Agent`. Ces écarts sont relus au journal (R0a). *(Complété après la relecture du conseiller : `core/config.py` diffère aussi, de 179 lignes. `max_retries` y vaut toujours 5, lu dans l'image, R0a.)*
  - Le conteneur est sur le réseau de l'hôte, pour joindre 127.0.0.1. Le script s'arrête si un verrou garde une URL hors de 127.0.0.1:18443 et 18445, ou une trace de 8443 ou 8445. *(Corrigé après le journal hermeto-1 : l'URL de `generic_file_not_reachable` est `http://example.com/…`, sans identifiant. Le garde-fou ne vise plus que les artefacts qui portent des identifiants.)*
  - Le certificat du témoin est monté, jamais sa clé. L'autorité passe par `SSL_CERT_FILE`.
- **Miroir privé** :
  - [`serveur-miroir.py`](cdx-temoins/serveur-miroir.py) écoute en HTTP sur 127.0.0.1:18446. Il sert la roue six sous `sha256/<hex>`, et ne journalise que le schéma de l'en-tête `Authorization`.
  - `generic-auth.nix` reçoit le paramètre `miroirs`. Il remplace `config.hashedMirrors`, en important nixpkgs avec cette configuration. Absent, il ne change rien : le journal contrôle la dérivation de GA1.
  - La liste remplace celle de nixpkgs : `tarballs.nixos.org` n'est pas interrogé.
- **`builtins.fetchurl`** : l'appel se fait à l'évaluation, dans le client, avec `--option netrc-file`. Le netrc du témoin est dans `~/.cache`, en 0600. L'autorité passe par `NIX_SSL_CERT_FILE` et `--option ssl-cert-file`.
- **npm** : [`npm-construction.nix`](cdx-temoins/npm-construction.nix) reprend les dérivations `modules` des deux témoins npm, et ne change que l'installation. Celle-ci écrit dans la sortie :
  - la variable `NIX_NODEJS_BUILDNPMPACKAGE` ;
  - les dates du verrou caché et des dossiers du projet ;
  - le résultat de `npm ls` ;
  - le SBOM de `cyclonedx-npm` 7.0.1, depuis une copie de l'outil des témoins ajoutée au store.
- **Maven** : `generic-flake.nix` reçoit les entrées maven, avec la règle d'URL de `generic.nix`, `pname` et `version` tirés des attributs maven, et un paramètre `licence`. Sans entrée maven ni `licence`, il ne change rien (contrôle X0).
- **Contrôles positifs** : H1 et B1. Un refus TLS se lit au journal du serveur (aucune requête HTTP, et une ligne « ssl » de plus dans sa sortie), pas au message du client. Hermeto écrit « Could not download » pour un refus TLS comme pour un 401.

**Prédictions** : en tête de chaque script, commitées avant le lancement. En bref :
- **Hermeto** :
  - H1 et H2 réussissent, avec une requête juste chacun, et aucun identifiant dans la sortie de Hermeto.
  - H3 échoue sur TLS, sans requête HTTP.
  - H4 et H5 échouent après une seule requête (401, puis 404). Le nombre est incertain.
  - H6 réussit avec un verrou qui ne porte que des références à l'environnement.
- **Miroir privé** :
  - M1 réussit depuis le miroir (HEAD puis GET), sans en-tête `Authorization`.
  - M2 réussit aussi, mais le miroir reçoit un en-tête `Authorization: Basic`.
  - M3 : sbomnix nomme l'URL principale injoignable, pas le miroir.
- **`builtins.fetchurl`** :
  - B1 réussit, avec une requête juste, sans dérivation, et sans identifiant de plus dans les caches de Nix.
  - B2 échoue sur TLS, sans requête HTTP.
  - B3 échoue sur un 401.
- **npm** :
  - N1, `fetchNpmDeps` : la variable est posée, et `npm ls` rapporte 0 `integrity`, comme NC3. `cyclonedx-npm` écrit 0 empreinte de référence.
  - N2, `importNpmLock` : la variable est absente, et `npm ls` rapporte 0 `integrity`, par le second motif de NC2. Cette prédiction est incertaine.
- **Maven** :
  - X1 : ni version ni licence.
  - X2 : la licence est reprise malgré l'extension `.jar`, et la version reste vide. La version est incertaine.
  - X3 : `pkg:nix/ant@1.10.14`, avec Apache-2.0.
  - Le groupe Maven n'apparaît dans aucune PURL.

**Lecture du cadrage, à confirmer : GA5 a probablement envoyé les faux identifiants du corpus à `tarballs.nixos.org`.**
- `builder.sh` essaie les miroirs par empreinte après l'URL principale quand `preferHashedMirrors` est faux (l. 219-220).
- La requête HEAD part avec le tableau `curl`, qui contient `curlOptsList` (l. 48 et 101-104). Elle reste silencieuse sur un 404 (l. 117-119).
- La dérivation de GA5 a `preferHashedMirrors` faux et `outputHashAlgo` sha256 ; sa liste de miroirs est celle de nixpkgs, relue en R0d.
- Le journal de GA5 ne pouvait donc rien en montrer. C'est une déduction de lecture, pas une observation. M2 mesure le même chemin de code sur le miroir privé.
- Les valeurs en cause sont les faux identifiants écrits dans le scénario `generic_e2e_auth_wrong_creds` du corpus. La requête partait en HTTPS. *(Précisé par C6 : sans vérification du certificat. La dérivation de GA5 a `SSL_CERT_FILE=/no-cert-file.crt`, et `builder.sh` ajoute alors `--insecure`, l. 36-37.)*

**Aucune recommandation.**

## Restes, deuxième passe : verdicts (01/12/2026, 08:51:10 UTC)

**Journaux** :
- [cdx-temoins-restes2-lecture-1](resultats/cdx-temoins-restes2-lecture-1.log), de 08:39:47 à 08:39:49 UTC : lectures du cadrage (R0a à R0f).
- [cdx-temoin-restes2-hermeto-1](resultats/cdx-temoin-restes2-hermeto-1.log), à 08:39:55 UTC : le garde-fou arrête le script avant tout lancement de Hermeto.
- [cdx-temoin-restes2-hermeto-2](resultats/cdx-temoin-restes2-hermeto-2.log), de 08:40:32 à 08:42:11 UTC.
- [cdx-temoin-restes2-nix-1](resultats/cdx-temoin-restes2-nix-1.log), de 08:42:31 à 08:42:56 UTC.
- [cdx-temoin-restes2-npm-1](resultats/cdx-temoin-restes2-npm-1.log), de 08:43:15 à 08:43:24 UTC.
- [cdx-temoin-restes2-maven-1](resultats/cdx-temoin-restes2-maven-1.log), de 08:43:42 à 08:44:32 UTC.
- [cdx-temoins-restes2-lecture-2](resultats/cdx-temoins-restes2-lecture-2.log), à 08:45:19 UTC : lectures après coup, script [`restes2-lecture-apres.sh`](cdx-temoins/restes2-lecture-apres.sh).
- [cdx-temoin-restes2-complements-1](resultats/cdx-temoin-restes2-complements-1.log), de 08:46:58 à 08:47:14 UTC, script [`restes2-complements.sh`](cdx-temoins/restes2-complements.sh). Ses prédictions sont en tête du script, commité avant le lancement (`b883b975`).
- [cdx-temoins-restes2-lecture-3](resultats/cdx-temoins-restes2-lecture-3.log) et [-4](resultats/cdx-temoins-restes2-lecture-4.log), à 08:50:25 et 08:50:42 UTC, script [`restes2-lecture-sbomnix.sh`](cdx-temoins/restes2-lecture-sbomnix.sh) : la recherche des métadonnées par sbomnix. Au journal 3, l'import de `package_meta` échoue faute de `pandas` ; le journal 4 passe par le chemin de Python du lanceur de sbomnix.
- [cdx-temoin-restes2-complements-2](resultats/cdx-temoin-restes2-complements-2.log), de 08:54:29 à 08:54:32 UTC, script [`restes2-complements-2.sh`](cdx-temoins/restes2-complements-2.sh), lancé après la relecture du conseiller. Ses prédictions sont en tête du script, commité avant le lancement (`d54ec00a`).

**Montage corrigé** :
- **Garde-fou de Hermeto** : il visait toutes les URL des verrous. Celle de `generic_file_not_reachable` est `http://example.com/this_path_should_definitely_not_exist`, sans identifiant ; le cadrage la croyait locale. Le garde-fou ne vise plus que les artefacts qui portent des identifiants, et H5 interroge example.com, comme GA6. Hermeto passe aussi en `--log-level debug`, pour compter ses tentatives. Les prédictions n'ont pas changé (`5bf29a8f`).
- **Ajouts après coup** : `npm-construction.nix` reçoit `ignorer`, et `generic-flake.nix` reçoit `attrNom`. Absents, ils ne changent rien (contrôle C0).
- **Deux mesures du témoin étaient mal posées** :
  - la licence de l'archive ant était cherchée dans `META-INF/LICENSE`, alors que le fichier est `META-INF/LICENSE.txt`, qui commence par « Apache License Version » (L3) ;
  - la ligne « PURL qui nomment org.apache.ant » comptait tout le SBOM. Les deux mentions sont des propriétés des composants (L4), pas des PURL.

**Verdicts** :

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| H1 | réussite, 1 GET juste, 0 identifiant | code 0 ; 1 GET juste, 200, agent `hermeto/0.65.1` ; 0 identifiant dans la sortie et dans le journal de Hermeto | tenu |
| H2 | idem, porteur | code 0 ; 1 GET juste, 200, sur 18445 ; 0 identifiant | tenu |
| H3 | échec ; 0 requête HTTP ; refus TLS noté par le serveur | code 15 ; 0 requête HTTP ; `ClientConnectorCertificateError`, relancée 5 fois, de 08:40:37 à 08:42:09 ; rien dans la sortie du serveur | tenu en partie : `socketserver` écarte en silence les erreurs levées à l'acceptation (C3) |
| H4 | échec ; 1 GET faux, 401 | code 15 ; 1 GET faux, 401 ; aucune relance | tenu |
| H5 | échec ; 1 GET, 404 | code 15 ; une tentative, sans relance ; le statut n'est pas au journal de Hermeto | tenu en partie : statut non observé |
| H6 | verrou sans identifiant ; réussite | 0 identifiant dans la copie (fichiers et dépôt git) ; code 0 ; 1 GET juste, 200 ; 0 identifiant dans la sortie | tenu |
| M0 | HEAD et GET, 200 | 200 et 200, somme égale au verrou ; chemin absent, 404 | tenu |
| M1 | réussite par le miroir, sans `Authorization` | code 0 ; URL principale refusée 4 fois (connexion) ; miroir : HEAD 200 puis GET 200, sans en-tête ; liste des miroirs de la dérivation : `(http://127.0.0.1:18446)` | tenu |
| M2 | le miroir reçoit `Authorization: Basic` | code 0 ; miroir : HEAD et GET avec `Basic` ; mot de passe en clair dans le `.drv` | tenu |
| M3 | `nix:fetch_url` = l'URL injoignable | `http://127.0.0.1:18447/absent/…` ; aucune mention du miroir | tenu |
| B1 | réussite, 1 GET juste, pas de dérivation, 0 identifiant dans les caches de Nix | code 0 ; 1 GET juste, 200 ; `unknown-deriver` ; 0 identifiant dans les caches, avant et après | tenu |
| B2 | échec TLS ; 0 requête HTTP | code 1 ; curl 60 ; 0 requête au journal du serveur | tenu. Les 15 lignes « ssl » de sa sortie sont des traces de pile : elle ne contient, pour tout le journal, que 5 `BrokenPipeError` dans le gestionnaire (C3), et aucune erreur de poignée de main |
| B3 | échec, 401 | code 1 ; 1 GET sans identifiant, 401 | tenu |
| N1 | variable posée ; 0 `integrity` ; 0 empreinte | `NIX_NODEJS_BUILDNPMPACKAGE=1` ; aucun des 6 dossiers du projet n'est plus récent que le verrou caché ; `npm ls` : code 0, 118 entrées, 0 `integrity` ; `cyclonedx-npm` : 70 références distribution, 0 empreinte | tenu |
| N2 | variable absente ; 0 `integrity` par le second motif ; 0 empreinte | variable absente ; `npm ls` : code 1, 0 `integrity`, rejet « out of date, updated: node_modules » ; `cyclonedx-npm` échoue (code 254, « npm-ls exited with errors ») | **démenti** sur le motif et sur `cyclonedx-npm` ; tenu sur 0 `integrity` |
| C1 (N2 bis) | avec `--ignore-npm-errors` : code 0, 0 empreinte | code 0 ; 69 références distribution vers `registry.npmjs.org`, 0 empreinte | tenu |
| C4 | sans `effacerVariable`, la dérivation de N1 ne change pas | inchangée | tenu |
| C5 (N1 bis) | variable effacée avant l'étape SBOM : rejet sur la date, 0 `integrity`, 0 empreinte ; sinon, autour de 112 et de 69 | verrou caché accepté (un dossier du projet est plus récent d'une seconde) ; `npm ls` : 112 `integrity`, aucune pour `is-positive` ; `cyclonedx-npm` : 69 références distribution avec empreinte, sur 70 | **démenti** sur la prédiction principale ; l'alternative notée tient |
| G1 | une seule entrée | `is-positive@3.1.0` : `integrity` après `npm ci`, aucune dans la copie `fetchNpmDeps` redatée | tenu |
| G2 | `is-positive` ou `is-number` | `node_modules/is-positive` mène à la source GitHub du store, le remplacement du témoin | tenu |
| X0 | gabarit inchangé | 3 `drvPath` et listes d'attributs identiques | tenu |
| X1 | ni version ni licence | `pkg:nix/ant.jar`, `pkg:nix/ant-launcher.jar`, sans version ni licence | tenu |
| X2 | licence reprise malgré `.jar` | aucune licence | **démenti** |
| C2 (X2 bis) | licence reprise sous l'attribut `ant.jar` | Apache-2.0 pour les deux, version vide, `pkg:nix/ant.jar` | tenu |
| X3 | `pkg:nix/ant@1.10.14`, Apache-2.0 | les deux, avec Apache-2.0 | tenu |
| groupe Maven | absent des PURL | absent ; `org/apache/ant` n'apparaît que dans une propriété de chaque composant | tenu |

**Causes lues** :
- **N2** : le crochet d'`importNpmLock` travaille encore dans `node_modules` après `npm install` : `patchShebangs` deux fois, `npm rebuild`, puis la réécriture des liens (L5). npm nomme `node_modules`, mais le constat ne relève pas la date de ce dossier. Il relève seulement un dossier du projet plus récent d'une seconde que le verrou caché. L'étape en cause n'est pas isolée. *(Non confirmé hors de ce scénario : NY, avec le même crochet, n'a aucun rejet ; voir « Bornes des cases N : verdicts ».)*
- **X2** : le filtre des noms d'archive n'écarte pas `ant.jar` (L4). sbomnix cherche l'attribut du flake sous le `pname` qu'il tire du nom dans le store (`package_meta.py`, l. 309, 498 et 644, journal lecture-4) :
  - `ant.jar` donne `ant.jar`, alors que l'attribut exposé était `ant` ;
  - `ant-1.10.14` donne `ant`, et `is-number-7.0.0` donne `is-number`.
  C2 le confirme.

**Ce que la passe établit, sur ces scénarios** :
- **Hermeto 0.65.1** (image locale), face au serveur de remplacement :
  - Basique et porteur réussissent, avec une seule requête juste.
  - Aucun identifiant dans sa sortie, dans son journal en niveau debug, ni dans son SBOM.
  - Le verrou peut ne porter que des références à l'environnement (H6).
  - Il vérifie TLS : sans l'autorité du témoin, il échoue, après 5 relances (de 08:40:37 à 08:42:09).
  - Il ne relance ni le 401 ni l'échec sur example.com.
- **`fetchurl` de nixpkgs** :
  - Les identifiants de `curlOptsList` partent aussi aux miroirs par empreinte (M2). C'est mesuré pour l'identifiant basique par `curlOptsList` seulement. `netrcPhase` n'est pas couvert, car le miroir et l'entrée du netrc partageaient l'hôte 127.0.0.1. *(Couvert le 01/12 par MA3 à MA5 : par `netrcPhase`, les identifiants n'atteignent le miroir que si le netrc nomme son hôte. C'est mesuré pour une entrée `machine` et une paire d'hôtes ; une entrée `default` n'est pas mesurée. Voir « Restes, quatrième passe : verdicts ».)*
  - Un miroir par empreinte privé se pose sans `sudo`, par `config.hashedMirrors`, et remplace alors `tarballs.nixos.org` (M1).
  - sbomnix inscrit toujours l'URL du verrou, même quand le fichier vient du miroir (M3).
- **`builtins.fetchurl`**, à l'évaluation, avec le netrc du client :
  - Il réussit sans dérivation, et sans identifiant dans le store ni dans les caches de Nix comptés (`fetcher-cache-v*.sqlite*` et `eval-cache-v6`).
  - Il vérifie TLS (B2).
  - Le démon avertit qu'il ignore `netrc-file` et `ssl-cert-file`, mais le téléchargement se fait dans le client.
  - Mesuré seulement en `nix eval --impure`. *(Mesuré aussi sans `--impure` le 01/12, BP1 à BP5 : voir « Restes, quatrième passe : verdicts ».)*
- **npm dans une vraie construction** :
  - Avec la variable telle que la pose le crochet, `npm ls` rapporte 0 `integrity` dans les deux voies. Pour `fetchNpmDeps`, c'est la variable. Pour `importNpmLock`, dont le crochet ne la pose pas, c'est un rejet sur la date (« updated: node_modules »). *(Sur le scénario des témoins npm seulement. NY, sans dépendance hors registre, rend 110 `integrity` sans redatage ; voir « Bornes des cases N : verdicts ».)*
  - Les SBOM de `cyclonedx-npm` n'ont alors aucune empreinte (N1, C1).
  - Pour `fetchNpmDeps`, une étape SBOM qui efface la variable dans la construction retrouve 112 `integrity` et 69 empreintes de référence sur 70 ; seule manque `is-positive`, la dépendance git (C5, G1). Pour `importNpmLock`, aucune étape de ce genre n'est mesurée. *(Mesuré le 01/12, NS : le verrou caché redaté est accepté, mais `npm ls` échoue sur les dépendances hors registre, et `cyclonedx-npm` n'écrit aucune référence de distribution, donc 0 empreinte ; voir « Cases N : verdicts ».)*
  - Dans la voie `importNpmLock`, `cyclonedx-npm` demande `--ignore-npm-errors`.
- **Licences par sbomnix, sur un fichier de `fetchurl`** :
  - Dans les quatre essais où la licence est reprise (SM2 bis, X3, E5 et C2), le flake expose le fichier sous l'attribut que sbomnix tire du nom dans le store. X2, exposé sous un autre nom, n'en a pas.
  - Les noms d'archive (`.tgz`, `.whl`…) sont écartés avant, mais pas `.jar`.
  - La version demande `pname` et `version`.
  - Le groupe Maven n'entre dans aucune PURL.

**Restent non lancés** :
- deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06 : ils reviennent au propriétaire.
- La voie `netrcImpureEnvVars` et `builtin:fetchurl` avec le `netrc-file` du démon : ils demandent `sudo`. *(Lancés le 01/12 par le propriétaire, voir « Restes qui demandent sudo : verdicts ».)*
- `builtins.fetchurl` en évaluation pure, sans `--impure`. *(Lancé le 01/12, voir « Restes, quatrième passe : verdicts ».)*
- Un miroir par empreinte qui exige lui-même des identifiants. *(Lancé le 01/12 pour `curlOptsList` et `netrcPhase` ; les voies du démon restent non lancées.)*
- La requête de GA5 vers `tarballs.nixos.org` reste déduite : M2 mesure le chemin de code sur un miroir privé, pas sur le miroir public.

**Ce qui reste sur le poste, en plus** :
- **Dans le store, sans racine**, jusqu'au prochain ramasse-miettes :
  - la dérivation de M2, avec en clair le mot de passe d'essai du corpus ;
  - les sorties `mp1`, `mp2` et `bf1`, les listes de miroirs ;
  - les constats des constructions npm et la copie de l'outil `cyclonedx-npm` ;
  - les sorties des flakes Maven, dont `ant-1.10.14` et `ant-launcher-1.10.14`.
- **Dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`**, les dossiers `restes2-*` :
  - `restes2-hermeto/` : verrous YAML et JSON avec les identifiants du corpus, certificat et clé TLS, dépôts git des copies, sorties et journaux de Hermeto (0 identifiant compté) ;
  - `restes2-nix/` : un netrc en 0600 avec les identifiants du corpus, certificat et clé TLS, verrous JSON, dossier du miroir ;
  - `restes2-npm/`, `restes2-maven/`, `restes2-complements/`, `restes2-lecture/`.
- **Serveurs et conteneurs** : aucun port de 18443 à 18447 à l'écoute en fin de journal ; les conteneurs de Hermeto sont lancés en `--rm`.

**À relire avant toute poussée, en plus** : ce passage et le cadrage. Ils notent :
- la requête probable de GA5 vers `tarballs.nixos.org` avec les faux identifiants du corpus, en HTTPS sans vérification du certificat (C6). Elle est déduite.
- le constat M2, l'envoi des identifiants de `curlOptsList` aux miroirs par empreinte. Le propriétaire décide s'il reste dans un dépôt public ou s'il passe par un signalement privé, comme pour Hermeto. Le constat figure aussi dans les messages des commits `62069e64` et `82029e73` : corriger le README ne l'en retire pas.
- le netrc et la dérivation de M2, qui portent les identifiants d'essai du corpus.
- l'image de Hermeto utilisée, `ghcr.io/hermetoproject/hermeto:latest`, au digest `5ac14e12…`.

**Aucune recommandation.**

### Corrections après relecture du conseiller (01/12/2026, 08:55:53 UTC)

La première version de ces verdicts est au commit `82029e73`. Les changements sont faits en place :
- **npm** : la phrase « les SBOM de `cyclonedx-npm` n'ont donc aucune empreinte » allait au-delà de la mesure. Elle est bornée à la variable telle que la pose le crochet. C5 (N1 bis) mesure l'autre cas, et ses lignes sont ajoutées au tableau.
- **Cases npm périmées** : les deux côte à côte et la synthèse du premier erratum disaient encore la perte « tenant à l'assemblage du témoin », ou la vraie construction « non mesurée ». Elles sont annotées.
- **M2** : la portée est bornée à l'identifiant basique par `curlOptsList`.
- **GA5** : la requête déduite partait sans vérification du certificat (C6).
- **B1** : les caches comptés sont nommés.
- **Hermeto** : `core/config.py` de l'image diffère aussi de la 0.64.0, sur 179 lignes.
- **Relecture avant poussée** : les messages de deux commits portent le constat M2.

**Aucune recommandation.**

## Restes qui demandent sudo : préparation à sec (01/12/2026, 09:09:15 UTC)

**Demande du propriétaire** : « Oui, préparer à sec », pour les deux restes qui demandent `sudo` :
- **S1** : la voie `netrcImpureEnvVars` de `fetchurl`, par l'environnement du démon ;
- **S2** : `builtin:fetchurl`, avec le `netrc-file` du démon.

Rien n'est posé, et aucun serveur ni aucune construction n'est lancé : les dérivations sont seulement évaluées.

**Journaux** :
- [cdx-temoins-restes3-lecture-1](resultats/cdx-temoins-restes3-lecture-1.log), de 09:00:14 à 09:00:15 UTC, script [`restes3-lecture.sh`](cdx-temoins/restes3-lecture.sh). Il relit le démon, ses réglages, `fetchurl` de nixpkgs, et quatre fichiers source de Nix 2.34.9, lus sur GitHub et gardés en texte dans `~/.cache/supply-chain-argo-l3/nix-src-2.34.9`.
- [cdx-temoins-restes3-sec-1](resultats/cdx-temoins-restes3-sec-1.log), de 09:08:23 à 09:08:25 UTC, script [`restes3-sec.sh`](cdx-temoins/restes3-sec.sh) : l'évaluation seule et la syntaxe.

**Ce que disent les lectures** :
- **Démon** : `nix-daemon.service` lance le `nix-daemon` du store de Nix 2.34.9 (`ExecStart`), sans fichier de surcharge, sans `Environment`, avec `KillMode=process`. `/etc/nix/netrc` est absent. Seul `trusted-users = root` est de confiance, et `allowed-users = *`.
  - Les valeurs du démon pour `netrc-file` (`/etc/nix/netrc`) et `ssl-cert-file` sont déduites : le journal montre ce que voit le client, et le `nix.conf` du démon ne les change pas.
- **`impure-env`** : ce réglage ne vaut que pour un utilisateur de confiance, et demande la fonction expérimentale `configurable-impure-env`, absente ici. La voie sans changer de confiance passe par l'environnement du processus du démon.
- **Variables impures** (`derivation-builder.cc`, l. 1120-1139) : pour toute dérivation non isolée, donc à sortie fixe, les variables qu'elle nomme dans `impureEnvVars` reçoivent la valeur de l'environnement du démon (`getEnv`). Le client n'y est pour rien.
- **`builtin:fetchurl`** :
  - Le démon lit le netrc et l'autorité à chaque construction, en root, avant `enterChroot` et `setUser` (l. 1308-1321 et 1335). Un `/etc/nix/netrc` root en 0600 est donc lu, et, à la lecture du code, sans redémarrer le démon. P3 le mesure : `poser` installe le netrc après le redémarrage.
  - Ces données sont recopiées dans le bac à sable (`fetchurl.cc`, l. 16-22). curl reçoit `CURLOPT_CAINFO` et `CURLOPT_NETRC` (`filetransfer.cc`, l. 554 et 566-567). Aucune ligne de ce fichier ne nomme `SSL_VERIFYPEER`, `SSL_VERIFYHOST` ni `verifyTLS` : un serveur auto-signé devrait échouer (prédiction A4).
  - Les miroirs par empreinte du démon sont essayés d'abord, mais `hashed-mirrors` est vide.
- **nixpkgs** : sa documentation dit que les secrets écrits dans `netrcPhase` sont lisibles par tous, par conception, et renvoie à `netrcImpureEnvVars`. Celle-ci demande un réglage hors de ce que Nix contrôle (`fetchers.chapter.md`, l. 339-351).

**Vérification à sec** (journal `restes3-sec-1`) :
- La dérivation de S1 ne contient aucun identifiant. Son `netrcPhase` écrit le netrc à partir de `$CDX_TEMOIN_U` et `$CDX_TEMOIN_P`, nommées dans `impureEnvVars`. `SSL_CERT_FILE` est le certificat du témoin.
- La dérivation de `builtin:fetchurl` (`builder builtin:fetchurl`) ne contient aucun identifiant.
- La dérivation de GA1 est inchangée : le mode `netrc-env` ajouté à `generic-auth.nix` ne touche pas les autres modes.

**Pièces préparées** :
- [`restes3-root.sh`](cdx-temoins/restes3-root.sh), à lancer par `sudo`, en deux temps :
  - `poser` installe `/etc/nix/cdx-temoin.env` (root, 0600, `CDX_TEMOIN_U` et `CDX_TEMOIN_P`) et une surcharge de `nix-daemon.service` qui ne contient que `EnvironmentFile=` (0644, sans secret). Il recharge systemd et redémarre le démon, puis installe `/etc/nix/netrc` (root, 0600, une ligne `machine 127.0.0.1`).
    - Il refuse si un de ces fichiers existe, ou si la préparation n'a pas la forme attendue.
    - En cas d'échec, il affiche la commande de retrait. En fin de pose, il affiche l'étape suivante.
  - `retirer` enlève ce qui a la forme des fichiers du témoin, même sans la préparation, puis recharge et redémarre le démon. Il marche seul, quel que soit l'état laissé par `poser`.
  - Aucune valeur n'apparaît dans une ligne de commande du script root : les fichiers sont copiés depuis la préparation de la phase `avant`, en 0600 dans `~/.cache`. Le script de mesure, lui, passe les valeurs en argument de `sed` et de `grep` pour masquer et compter, comme tous les témoins précédents.
- [`restes3-mesurer.sh`](cdx-temoins/restes3-mesurer.sh), sans privilège, en trois phases (`avant`, `pendant`, `apres`). Chaque phase écrit son propre journal dans `resultats/`, sortie masquée, et arrête ses serveurs en fin de phase.
  - `pendant` affiche la commande de retrait au début, à la fin et sur interruption.
  - `apres` affiche l'état des trois fichiers, des propriétés du démon et des longueurs du témoin d'exposition. Il sort en erreur si la fenêtre n'est pas fermée.
- [`impure-temoin.nix`](cdx-temoins/impure-temoin.nix) : une dérivation à sortie fixe quelconque, qui nomme les deux variables. Son journal en donne la longueur, jamais la valeur.
- `serveur-auth.py` reçoit l'option `http` ; sans elle, rien ne change. `generic-auth.nix` reçoit le mode `netrc-env`.

**Lancement, par le propriétaire, depuis son terminal**. La fenêtre où les identifiants sont posés s'ouvre à `poser` et se ferme à `retirer`, sans tour de session entre les deux *(en fait, deux tours ont eu lieu, sans commande Nix : voir les verdicts)* :
1. `bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes3-mesurer.sh avant`
2. `sudo bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes3-root.sh poser`
3. `bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes3-mesurer.sh pendant`
4. `sudo bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes3-root.sh retirer`
5. `bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes3-mesurer.sh apres`

La phase `avant` passe par tous les chemins du code avec des contrôles qui échouent par construction. Un défaut s'y voit donc avant que la fenêtre s'ouvre. **Elle n'a jamais été lancée**, pas plus que les autres phases.

*(Complété après relecture du conseiller, avant tout lancement, sur la première version de `bd771880` : les commandes suivantes affichées par les scripts, la preuve du retrait par `apres`, le netrc posé après le redémarrage, la reconnaissance des fichiers par leur forme, A6 et P6, et les bornes sur les lignes de commande et sur l'unité. Vérification au journal [cdx-temoins-restes3-sec-2](resultats/cdx-temoins-restes3-sec-2.log).)*

**Ce que coûte le lancement** (constats, sans recommandation) :
- **Démon partagé** : le démon sert aussi les autres sessions, et il est redémarré deux fois. Avec `KillMode=process`, les processus déjà ouverts survivent. Un processus ouvert pendant la fenêtre garde les variables jusqu'à ce que son client le ferme.
- **Variables du démon** : pendant la fenêtre, toute dérivation à sortie fixe de tout utilisateur admis (`allowed-users = *`) peut lire `CDX_TEMOIN_U` et `CDX_TEMOIN_P` (l. 1129-1139). C'est la prédiction P2.
- **netrc du démon** : une entrée `machine` vaut pour tous les ports de l'hôte, donc aussi pour le service non identifié du port 8443. C'est la prédiction P5. *(Mesuré sur un seul autre port, en HTTP ; le port 8443 reste déduit.)*
- **Clients de toutes les sessions** : `/etc/nix/netrc` est aussi le chemin par défaut du client. Pendant la fenêtre, chaque téléchargement fait par un client trouve un fichier qu'il ne peut pas lire. `CURL_NETRC_OPTIONAL` (`filetransfer.cc`, l. 567) laisse penser qu'il est ignoré, mais ce n'est pas vérifié. C'est la prédiction P6.
- **Journaux de construction** : ils restent lisibles. Le témoin d'exposition n'y écrit que des longueurs.
- **Valeurs en cause** : ce sont les identifiants d'essai du scénario `generic_e2e_basic_auth` du corpus.

**Prédictions** : en tête de `restes3-mesurer.sh`, commitées avant tout lancement. En bref :
- **`avant`** :
  - Sans variable dans le démon, S1 échoue, sans identifiant juste.
  - Le témoin d'exposition reçoit des longueurs de 0.
  - `builtin:fetchurl` en HTTP échoue sur un 401, sans identifiant.
  - En HTTPS, il échoue sur TLS, sans requête HTTP.
  - Sur un autre port, il réussit sans en-tête `Authorization`.
  - `builtins.fetchurl`, côté client, réussit sans en-tête `Authorization`.
- **`pendant`** :
  - S1 réussit, avec une requête juste, et sans identifiant dans la dérivation.
  - Le témoin d'exposition reçoit des longueurs de 12 et 12.
  - `builtin:fetchurl` en HTTP réussit, avec une requête juste.
  - En HTTPS, il échoue toujours sur TLS.
  - Sur un autre port du même hôte, le serveur reçoit un en-tête `Authorization: Basic`.
  - `builtins.fetchurl`, côté client, réussit encore, sans en-tête `Authorization`, malgré le netrc illisible. Cette prédiction est incertaine.
- **`apres`** :
  - Les trois fichiers sont absents, et `DropInPaths` et `EnvironmentFiles` sont vides.
  - Le témoin d'exposition reçoit des longueurs de 0.
  - S1 et `builtin:fetchurl` en HTTP échouent à nouveau.

**À relire avant toute poussée, en plus** : ce passage, qui donne la forme des fichiers posés dans `/etc`. La décision sur le constat M2 reste ouverte.

**Aucune recommandation.**

### Phase `avant` (01/12/2026, 09:16:56 UTC)

**Lancée par la session** sur « Oui, lance avant », sans privilège. Journal : [cdx-temoin-restes3-avant-1](resultats/cdx-temoin-restes3-avant-1.log), de 09:16:07 à 09:16:25 UTC, code 0. Les trois fichiers du témoin étaient absents, et rien n'a été posé.

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| A0 | dérivations sans identifiant, variables nommées, GA1 inchangée | dérivation de S1 : 0 identifiant, `impureEnvVars` avec `CDX_TEMOIN_U` et `CDX_TEMOIN_P` ; dérivations de `builtin:fetchurl` : 0 identifiant ; GA1 inchangée | tenu |
| A1 | S1 échoue, 4 requêtes sans identifiant juste | code 1 ; 4 GET, identifiant faux, 401 : le netrc est écrit avec des valeurs vides, et curl envoie quand même un en-tête | tenu |
| A2 | longueurs 0 et 0 | 0 et 0 | tenu |
| A3 | HTTP : échec, 401 sans identifiant | code 1 ; 1 GET sans identifiant, 401, sur 18448 | tenu |
| A4 | HTTPS : échec TLS, 0 requête | code 1 ; curl 60 ; 0 requête HTTP | tenu |
| A5 | autre port : réussite, sans en-tête | code 0 ; 1 GET sans en-tête, 200, sur 18446 | tenu |
| A6 | côté client : réussite, sans en-tête | code 0 ; 1 GET sans en-tête, 200, sur 18446 | tenu |

**Remarques** :
- La ligne d'état du journal n'affiche pas `EnvironmentFiles` quand la propriété est vide. `systemctl show` ne l'imprime alors pas. Les contrôles de `pendant` et d'`apres` lisent sa valeur à part, avec `--value`.
- Les chemins de code de la fenêtre sont ainsi tous passés, sauf ceux de `restes3-root.sh`, qui ne peuvent tourner que sous `sudo`.

**Reste au propriétaire** : `poser`, `pendant`, `retirer` et `apres`, dans son terminal. *(Fait le même jour : voir la section suivante.)*

**Aucune recommandation.**

## Restes qui demandent sudo : verdicts (01/12/2026, 09:19:46 UTC)

**Lancement** : par le propriétaire, dans son terminal, après la phase `avant`.
- `poser` et `retirer` ne tiennent pas de journal dans `resultats/`. Leur sortie, lue par la session dans le terminal du propriétaire, donne l'heure de chaque étape par `date -u` :
  - **Pose** à 09:17:57 UTC : les trois fichiers sont en place (`root:root`, 600, 644 et 600), avec `DropInPaths` et `EnvironmentFiles` posés. Le démon a redémarré, et aucun processus fils n'était ouvert avant ni après.
  - **Retrait** à 09:18:40 UTC : les trois fichiers sont absents, `DropInPaths` est vide, le démon a redémarré, et aucun processus fils n'était ouvert.
- **La fenêtre** est donc restée ouverte de 09:17:57 à 09:18:40 UTC.
- **Tours de session dans la fenêtre** : la préparation voulait qu'il n'y en ait aucun. Il y en a eu deux, ouverts par les commandes du propriétaire.
  - Le premier a lu le terminal pour voir la sortie de `poser`.
  - Le second a seulement répondu.
  - Aucun n'a lancé de commande Nix ni lu de journal. *(Ajouté après relecture du conseiller.)*

**Journaux** :
- [cdx-temoin-restes3-pendant-1](resultats/cdx-temoin-restes3-pendant-1.log), de 09:18:10 à 09:18:18 UTC, code 0.
- [cdx-temoins-restes3-releve-1](resultats/cdx-temoins-restes3-releve-1.log), à 09:22:19-20 UTC, script [`restes3-releve.sh`](cdx-temoins/restes3-releve.sh), en lecture seule et après la fenêtre, à la demande du conseiller. Il relève :
  - **les identifiants** : aucun dans les journaux de construction gardés par Nix pour les dérivations de la phase `pendant`, ni dans les journaux et sorties du témoin ;
  - **les longueurs** : le nom et le mot de passe d'essai font 12 caractères ;
  - **l'état final** : `/etc/nix` réduit à `nix.conf` et `nix.custom.conf`, pas de `nix-daemon.service.d`, `EnvironmentFiles` et `DropInPaths` vides, démon actif depuis 09:18:40 UTC, aucun processus fils.
  - Le journal Nix du témoin d'exposition compte « 0 ligne » parce que sa seule ligne n'a pas de saut final. Elle porte bien les longueurs 12 et 12.
- [cdx-temoin-restes3-apres-1](resultats/cdx-temoin-restes3-apres-1.log), de 09:18:44 à 09:18:54 UTC, code 0. Dans le terminal, `apres` a affiché `EnvironmentFiles` et `DropInPaths` vides, les longueurs 0 et 0, puis « FENÊTRE FERMÉE ». Le journal ne porte pas `EnvironmentFiles` quand la propriété est vide (voir la phase `avant`).

**Verdicts** :

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| P1 | S1 réussit, 1 requête juste, 0 identifiant dans la dérivation | code 0 ; 1 GET juste, 200 ; dérivation sans identifiant, `impureEnvVars` avec les deux variables | tenu |
| P2 | longueurs 12 et 12 | 12 et 12, reçues par une dérivation à sortie fixe sans rapport avec le téléchargement | tenu |
| P3 | `builtin:fetchurl` en HTTP réussit, 1 requête juste | code 0 ; 1 GET juste, 200, sur 18448 ; dérivation sans identifiant. Le netrc avait été posé après le redémarrage : il est lu sans redémarrer le démon | tenu |
| P4 | HTTPS : échec TLS, 0 requête | code 1 ; curl 60 ; 0 requête HTTP | tenu |
| P5 | autre port : en-tête `Authorization: Basic` | code 0 ; 1 GET sur 18446 avec `Basic`, 200 | tenu |
| P6 | client : réussite sans en-tête, malgré le netrc illisible | code 0 ; 1 GET sans en-tête, 200, sur 18446 | tenu |
| R0 | fichiers absents, propriétés vides | trois fichiers absents ; `DropInPaths` vide au journal ; `EnvironmentFiles` vide dans le terminal | tenu |
| R1 | longueurs 0 et 0 | 0 et 0 | tenu |
| R2 | S1 échoue comme A1 | code 1 ; 4 GET, identifiant faux, 401 | tenu |
| R3 | HTTP échoue comme A3 | code 1 ; 1 GET sans identifiant, 401 | tenu |

**Ce que les deux restes établissent, sur ce poste** :
- **`netrcImpureEnvVars`** (S1) : les identifiants restent hors du store. La dérivation ne porte que les noms des variables, et les valeurs viennent de l'environnement du démon.
  - Cela demande `sudo`, un fichier root et une surcharge du service, avec un redémarrage du démon.
  - Pendant que les valeurs sont dans l'environnement du démon, **une dérivation à sortie fixe qui nomme ces variables les reçoit**. Le témoin d'exposition, sans rapport avec le téléchargement, a reçu les deux valeurs (P2). C'est mesuré avec un seul utilisateur. Que tout utilisateur admis les reçoive est lu dans le code (l. 1129-1139) et dans `allowed-users = *`, non mesuré.
- **`builtin:fetchurl` avec le netrc du démon** (S2) :
  - les identifiants restent hors du store, des dérivations et des journaux de construction (relevé V2) ;
  - le netrc est lu sans redémarrage ;
  - le certificat est vérifié avec l'autorité du démon : le refus du serveur auto-signé est mesuré (A4, P4). Ce qu'il faudrait changer pour l'accepter ne l'est pas ;
  - **l'entrée `machine` n'est pas liée au port** : un autre port de 127.0.0.1, en HTTP, a reçu l'en-tête `Authorization: Basic` (P5). Un seul autre port est mesuré. Que le service du port 8443 la reçoive aussi est déduit.
- **Client** : le netrc root illisible n'a pas empêché un téléchargement fait par le client (P6), sur ce cas sans authentification.
- **Hermeto**, pour comparaison : H6 mesure qu'un verrou qui ne porte que des références `$VARIABLE` suffit, les valeurs venant de l'environnement passé au conteneur de Hermeto. Qui d'autre peut lire cet environnement n'est pas mesuré. L'exposition de S1 tient, elle, à un démon partagé entre utilisateurs. La voie `impure-env`, réservée aux utilisateurs de confiance, n'est pas lancée.

**Ce qui reste sur le poste, en plus** :
- **Dans le store, sans racine** : les dérivations et sorties des phases (préfixes `r3-`, `r3h-`, `r3s-`, `r3m-`, `r3c-` et `cdx-temoin-impure-`). Aucun identifiant n'est compté dans les dérivations, ni dans les journaux de construction de la phase `pendant` (relevé V2).
- **Dans `~/.cache/supply-chain-argo-l3/cdx-temoins/restes3/`** : la préparation `prep/`, en 0700, avec `cdx-temoin.env` et `netrc` en 0600 et les identifiants d'essai du corpus ; le certificat et sa clé ; les journaux des serveurs.
- **Dans `/etc`** : rien. `nix-daemon` tourne sans surcharge.

**Restent non lancés** : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06 ; `builtins.fetchurl` en évaluation pure ; un miroir qui exige lui-même des identifiants. *(Les deux derniers sont lancés le 01/12, voir « Restes, quatrième passe : verdicts ».)*

**Corrections après relecture du conseiller** (première version au commit `88c3fea7`) :
- le relevé V1 à V4 est ajouté ;
- les deux tours de session dans la fenêtre sont dits ;
- quatre formulations sont bornées : les ports, les utilisateurs, l'autorité TLS et la comparaison avec Hermeto ;
- les phrases périmées des passages précédents sont annotées en place.

Le message de `88c3fea7` dit « envoyé à tous les ports de l'hôte ». Un seul autre port est mesuré.

**À relire avant toute poussée, en plus** : ce passage. La décision sur le constat M2 reste ouverte.

**Aucune recommandation.**

## Restes, quatrième passe : cadrage et prédictions (01/12/2026, 10:28:48 UTC)

**Demande du propriétaire** : « continue », après les verdicts des restes qui demandent `sudo`. Lue comme : lancer les deux restes encore ouverts que la session peut lancer sans `sudo` ni installation.

**Lancés dans cette passe** :
- **Un miroir par empreinte qui exige lui-même des identifiants** : script [`restes4.sh`](cdx-temoins/restes4.sh), MA0 à MA5.
- **`builtins.fetchurl` en évaluation pure**, et ce que sbomnix voit d'un fichier ainsi téléchargé : même script, BP0 à BP6b.
- **Lectures faites pendant ce cadrage, relues au journal** : script [`restes4-lecture.sh`](cdx-temoins/restes4-lecture.sh), L1 à L8, journal [cdx-temoins-restes4-lecture-1](resultats/cdx-temoins-restes4-lecture-1.log) (10:25:36 UTC).

**Restent hors de cette passe** :
- deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06 : ils reviennent au propriétaire.
- Un miroir qui exige des identifiants, servi par les voies du démon : `netrcImpureEnvVars`, ou `builtin:fetchurl` avec le `netrc-file` et les `hashed-mirrors` du démon. Elles demandent `sudo`.

**Montage** :
- **Serveurs**, tous sur la boucle locale :
  - `serveur-auth.py` en HTTPS auto-signé sur 127.0.0.1:18443, avec le scénario basique du corpus, pour les essais BP ;
  - `serveur-miroir.py` en HTTP, qui exige le basique du même scénario, sur 127.0.0.2:18446 (MA1 à MA4) et sur 127.0.0.1:18449 (MA5) ;
  - `serveur-miroir.py` sans option sur 127.0.0.1:18450, pour le contrôle MA0 seulement.
- **URL principale des essais MA** : `http://127.0.0.1:18447/…`, où rien n'écoute. La liste des miroirs de chaque essai ne nomme que le miroir privé, et le journal l'affiche : `tarballs.nixos.org` n'est pas interrogé.
- **`serveur-miroir.py`** reçoit deux options :
  - `exiger` demande le basique de la première entrée d'un verrou, et répond 401 sinon. Le journal note alors « absente », « Basic juste » ou « fausse », jamais une valeur ;
  - `hote` change l'adresse d'écoute, limitée à 127.0.0.0/8.
  - Sans elles, rien ne change (contrôle MA0).
- **`generic-auth.nix`** reçoit `netrcHote`, l'hôte de la ligne `machine` du netrc. Absent, il garde 127.0.0.1 : MA0 contrôle que les dérivations de GA1, GA3, M1 et M2 ne changent pas.
- **Sorties neuves** : les noms dans le store portent `r4-<n>`, et chaque essai dit si sa sortie était absente du store avant lui. Sinon, un chemin déjà valide réussirait sans requête et ne prouverait rien.
- **`builtins.fetchurl`** : sans `--impure`, avec le netrc du client par `--option netrc-file` et l'autorité du témoin. Le netrc est dans `~/.cache`, dossier 0700, fichier 0600.
- **Flake de BP5** : un flake `path:`, lu avec `--no-write-lock-file`. Son dossier ne contient que `flake.nix`, sans identifiant, car il est copié dans le store.

**Prédictions** : en tête du script, commitées avant le lancement. En bref :
- **Miroir qui exige des identifiants** :
  - MA1, sans identifiant : échec. Le miroir reçoit une seule requête HEAD, sans en-tête, 401, et aucun GET. Le journal de construction le dit, car le code n'est pas 404 (`builder.sh`, l. 117-120, journal de lecture L2).
  - MA2, par `curlOptsList` : réussite.
  - MA3, par `netrcPhase` qui nomme l'hôte du miroir : réussite.
  - MA4, par `netrcPhase` qui ne nomme que l'hôte de l'URL principale : échec, comme MA1.
  - MA5, par `netrcPhase` qui nomme 127.0.0.1, avec le miroir sur un autre port de cet hôte : réussite.
- **`builtins.fetchurl` en évaluation pure** :
  - BP1 réussit avec une requête juste, sans dériveur, et sans identifiant de plus dans les caches de Nix.
  - BP2, sans somme : refusé avant toute requête. Le message est lu en L6.
  - BP3, BP1 relancé : 0 requête, le chemin étant déjà valide.
  - BP4, somme fausse : échec après une requête. Que le fichier entre quand même dans le store sous sa vraie somme est incertain.
  - BP5, dans un flake : réussite, et aucun identifiant dans la copie du flake.
- **sbomnix** :
  - BP6a, sur le fichier sans dériveur : échec, faute de dériveur (L8).
  - BP6b, `--buildtime` sur une dérivation qui le prend pour `src` : incertain. Le fichier est absent du SBOM, ou il y figure sans version, sans `nix:fetch_url` ni licence.

**Bornes** : basique seulement ; miroir en HTTP ; une paire d'hôtes, 127.0.0.1 et 127.0.0.2, sur la boucle locale ; Nix 2.34.9, nixpkgs `9de57ddb`, sbomnix 1.10.0.

**À savoir avant le lancement** : comme celle de M2, les dérivations de MA2 à MA5 porteront en clair les identifiants d'essai du corpus.

**Aucune recommandation.**

## Restes, quatrième passe : verdicts (01/12/2026, 10:31:36 UTC)

**Journaux** :
- [cdx-temoin-restes4-1](resultats/cdx-temoin-restes4-1.log), de 10:28:51 à 10:29:44 UTC, code 0. Le script est commité avant le lancement (`52468a8b`).
- [cdx-temoins-restes4-lecture-2](resultats/cdx-temoins-restes4-lecture-2.log), à 10:30:15-16 UTC, script [`restes4-lecture-apres.sh`](cdx-temoins/restes4-lecture-apres.sh), en lecture seule. Il relève :
  - C1, le message d'échec de sbomnix pour BP6a ;
  - C2, les entrées de la dérivation de BP6b et leurs mentions dans son SBOM ;
  - C3, les lignes du journal de MA1 ;
  - C4, le chemin que BP4 laisse dans le store.

**Lecture des comptes de lignes** : pour MA1 et MA4, le journal compte 2 lignes « trying » vers 18447 et 2 lignes « error checking the existence ». Nix réimprime la fin du journal de construction dans son message d'erreur (C3, lignes préfixées par `>`). Il y a eu une seule tentative de l'URL principale et une seule requête HEAD, comme le journal du miroir le dit.

**Verdicts** :

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| MA0 | dérivations inchangées ; miroir sans option : 200 et 200 ; miroir qui exige : 401 sans identifiant, 401 avec un faux, 200 avec le juste | GA1, GA3, M1 et M2 inchangées ; 18450 : HEAD 200, GET 200, somme égale au verrou ; 127.0.0.2:18446 : 401, 401, 200 ; 18449 : 401 sans identifiant, 200 avec le juste | tenu |
| MA1 | échec ; 1 HEAD sans en-tête, 401, aucun GET ; « error checking the existence » au journal ; 0 identifiant dans la dérivation | code 1 ; 1 HEAD, en-tête absent, 401, aucun GET ; « error checking the existence of », puis « curl: (22) … 401 » ; 0 identifiant | tenu |
| MA2 | `curlOptsList` : réussite, basique juste | code 0, somme égale ; HEAD puis GET, basique juste, 200 ; mot de passe en clair dans la dérivation | tenu |
| MA3 | `netrcPhase` qui nomme 127.0.0.2 : réussite | code 0, somme égale ; HEAD puis GET, basique juste, 200 ; `machine 127.0.0.2` ; mot de passe en clair dans la dérivation | tenu |
| MA4 | `netrcPhase` qui ne nomme que 127.0.0.1 : échec comme MA1 | code 1 ; 1 HEAD, en-tête absent, 401, aucun GET ; `machine 127.0.0.1` ; mot de passe en clair dans la dérivation | tenu |
| MA5 | `netrcPhase` sur 127.0.0.1, miroir sur 18449 : réussite | code 0, somme égale ; HEAD puis GET sur 18449, basique juste, 200 | tenu |
| BP0 | sans `--impure` : false ; avec : true | false ; true | tenu |
| BP1 | réussite ; 1 GET juste ; chemin fixe attendu, sans dériveur ; 0 identifiant de plus dans les caches | code 0 ; 1 GET juste, 200 ; chemin égal, `unknown-deriver` ; caches (`fetcher-cache-v*.sqlite*`, `eval-cache-v6`) : 0 avant et après. Le démon avertit qu'il ignore `netrc-file` et `ssl-cert-file`, comme en B1 | tenu |
| BP2 | refus sans somme ; 0 requête | code 1 ; « in pure evaluation mode, 'fetchurl' requires a 'sha256' argument » ; aucune requête | tenu |
| BP3 | même chemin ; 0 requête | code 0 ; même chemin ; aucune requête | tenu |
| BP4 | échec sur l'empreinte après 1 GET juste ; chemin attendu absent ; chemin de la vraie somme incertain | code 102 ; « hash mismatch in file downloaded from » ; 1 GET juste, 200 ; chemin de la somme fausse absent ; **chemin de la vraie somme, sous le nom de l'essai, présent**, sans dériveur ni racine (C4) | tenu ; l'incertain est tranché : le fichier entre dans le store |
| BP5 | flake : réussite ; 1 GET juste ; 0 identifiant dans la copie du flake | code 0 ; 1 GET juste, 200 ; chemin égal ; copie du flake dans le store : `flake.nix` seul, 0 identifiant ; aucun `flake.lock` écrit | tenu |
| BP6a | sbomnix sur le fichier : échec faute de dériveur | code 1 ; « No derivation metadata found for » ; aucun SBOM (C1) | tenu |
| BP6b | incertain : fichier absent du SBOM, ou présent sans version, sans `nix:fetch_url` ni licence | code 0 ; 578 composants ; aucune mention du fichier, ni comme composant ni dans les dépendances. Les deux autres entrées sources de la dérivation, `stdenv.sh` et `default-builder.sh`, n'y sont pas non plus ; ses deux dérivations d'entrée y sont (C2) | tenu, première branche : absent |

**Ce que la passe établit, sur ces scénarios** :
- **Miroir par empreinte qui exige des identifiants**, avec `fetchurl` de nixpkgs :
  - Sans identifiant, l'échec se voit : une seule requête HEAD, refusée en 401, et une ligne « error checking the existence » au journal de construction. Un 404 serait passé sous silence (L2).
  - Par `curlOptsList`, les identifiants atteignent le miroir (MA2), comme en M2.
  - Par `netrcPhase`, ils ne l'atteignent que si le netrc nomme l'hôte du miroir (MA3 contre MA4). C'est mesuré pour une entrée `machine` et une paire d'hôtes ; une entrée `default` n'est pas mesurée. Une entrée a servi aussi sur un autre port de l'hôte qu'elle nomme (MA5, un seul autre port mesuré). Cela comble le trou noté après M2. *(Bornes ajoutées après relecture du conseiller.)*
  - Dans les trois essais qui réussissent, le mot de passe d'essai est en clair dans la dérivation. Les journaux de construction n'en portent aucun (K3). Une voie sans identifiant dans le store, `netrcImpureEnvVars`, passe par le démon. Elle n'est pas mesurée avec un miroir.
- **`builtins.fetchurl` en évaluation pure**, avec le netrc du client :
  - Il réussit sans `--impure`, avec une somme, à l'évaluation d'une expression comme d'un flake `path:` (BP1, BP5).
  - Sans somme, il est refusé avant toute requête (BP2).
  - Relancé à l'identique, il rend le même chemin sans aucune requête (BP3). La cause, chemin déjà valide ou cache du récupérateur, n'est pas isolée. *(Corrigé après relecture du conseiller.)*
  - Avec une somme fausse, il échoue, mais le fichier téléchargé reste dans le store sous sa vraie somme, sans dériveur ni racine (BP4).
  - Aucun identifiant n'est compté dans les caches de Nix comptés (`fetcher-cache-v*.sqlite*` et `eval-cache-v6`), ni dans la copie du flake.
- **sbomnix face à un fichier de `builtins.fetchurl`** *(complété et borné après relecture du conseiller)* :
  - Pris pour cible directe, il est refusé, faute de dériveur (BP6a). À cible égale, un fichier de `fetchurl` de nixpkgs (M3) ou de `builtin:fetchurl` avec le netrc du démon (K2) devient la racine du SBOM, avec `nix:fetch_url`.
  - En mode `--buildtime`, dans le SBOM d'une dérivation qui le prend pour `src`, il est absent, comme les autres entrées sources de cette dérivation (BP6b, C2).
  - En mode d'exécution, dans le SBOM d'une dérivation dont la sortie pointe vers lui, il est absent aussi, sans échec de sbomnix (K1).
  - Dans ces SBOM, il n'a donc ni PURL, ni URL, ni licence.
  - Dans X3, en mode d'exécution sur une cible de flake qui pointe vers des fichiers de `fetchurl` de nixpkgs, ces fichiers sont des composants. La cible de K1 est un chemin du store, pas une cible de flake : la comparaison n'est pas faite à cible égale.
  - BP6b compte 0 licence sur 578 composants, avec un chemin du store pour cible. Ce passage n'en mesure pas la cause.

**Restent non lancés** : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06 ; un miroir qui exige des identifiants, servi par les voies du démon (`sudo`). *(Ce dernier est lancé le 01/12 : voir « Restes, cinquième passe : verdicts ».)*

**Ce qui reste sur le poste, en plus** :
- **Dans le store, sans racine** :
  - les dérivations de MA2 à MA5, avec en clair les identifiants d'essai du corpus ;
  - les sorties `ma2`, `ma3` et `ma5` ;
  - les fichiers `bp1`, `bp4` (sous sa vraie somme) et `bp5`, sans dériveur ;
  - la sortie `bp6-r4-1` et la copie du flake de BP5 (`flake.nix` seul) ;
  - la sortie `bp7-r4c-1` de K1 ;
  - les journaux de construction de MA1 à MA5 gardés par Nix : 0 identifiant compté (K3).
- **Dans `~/.cache/supply-chain-argo-l3/cdx-temoins/restes4/`** :
  - `prep/`, en 0700, avec deux netrc en 0600 qui portent les identifiants d'essai du corpus ;
  - les verrous JSON, qui les portent aussi ;
  - le certificat et sa clé, le dossier du miroir, les sorties et les journaux des serveurs, les SBOM. Dans les journaux de construction copiés, les sorties des serveurs et les SBOM : 0 identifiant compté (K3) ;
  - `complements/`, les SBOM et journaux de K1 et K2.
- **Serveurs** : aucun port de 18443 à 18450 à l'écoute en fin de journal.

**À relire avant toute poussée, en plus** : ce passage. MA2 prolonge le constat M2, et MA3 à MA5 le bornent. La décision sur le constat M2 reste ouverte.

**Aucune recommandation.**

### Compléments et corrections après relecture du conseiller (01/12/2026, 10:35:49 UTC)

La première version de ces verdicts est au commit `36cf8138`.

**Journal** : [cdx-temoin-restes4-complements-1](resultats/cdx-temoin-restes4-complements-1.log), de 10:34:36 à 10:34:39 UTC, code 0, script [`restes4-complements.sh`](cdx-temoins/restes4-complements.sh). Ses prédictions sont en tête du script, commité avant le lancement (`a63f16f1`). Aucun serveur n'écoutait.

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| K1 | sbomnix en mode d'exécution, sortie qui pointe vers le fichier de BP1 : construction sans requête ; puis échec faute de dériveur, ou fichier absent du SBOM (incertain) | construction sans `--impure`, code 0, sans serveur ; clôture d'exécution : la sortie et le fichier de BP1 ; sbomnix : code 0, 0 composant, aucune mention du fichier | tenu, seconde branche : absent, sans échec |
| K2 | sbomnix sur la sortie de P3 : un composant, avec `nix:fetch_url` = l'URL de P3 | dérivation encore présente, constructeur `builtin:fetchurl` ; sbomnix : code 0, 0 composant ; le fichier est la racine du SBOM, avec `nix:fetch_url` = `http://127.0.0.1:18448/…` | tenu en partie : `nix:fetch_url` présente, mais sur la racine et non dans `components`. M3 avait la même forme |
| K3 | 0 identifiant dans les journaux de construction de MA1 à MA5 et dans les sorties des serveurs | 0 partout : journaux gardés par Nix (12 à 20 lignes), copies dans `~/.cache`, sorties et journaux des serveurs, SBOM des compléments | tenu |

**Corrections faites en place** :
- **sbomnix** : la comparaison avec M3 est reprise à cible égale (BP6a contre M3 et K2). K1 ajoute le mode d'exécution, et X3 est cité avec sa borne : sa cible est un flake.
- **MA3 à MA5** : la portée est bornée à une entrée `machine`, une paire d'hôtes et un seul autre port mesuré. L'annotation ajoutée après M2 est bornée de même.
- **BP3** : la cause du « 0 requête » n'est pas isolée.
- **Caches** : les caches comptés sont nommés.
- **Ce qui reste sur le poste** : les journaux de construction comptés (K3) et la sortie de K1 sont ajoutés.

**Aucune recommandation.**

## Restes, cinquième passe : cadrage et prédictions (01/12/2026, 10:52:45 UTC)

**Demande du propriétaire** : « continue », après la quatrième passe. Lue comme : préparer à sec le dernier reste qui ne lui revient pas, un miroir par empreinte qui exige des identifiants, servi par les voies du démon. Ce reste demande `sudo`. La session prépare, contrôle et lance la phase sans privilège ; la fenêtre revient au propriétaire.

**Deux voies, celles que nomme le cadrage de la quatrième passe** :
- **DA** : `fetchurl` de nixpkgs avec `netrcImpureEnvVars`. Le netrc est écrit avec les variables de l'environnement du démon, et le miroir vient de `config.hashedMirrors`. C'est la composition de P1 (restes qui demandent sudo) et de MA3/MA4. Ce qu'elle ajoute : un miroir qui exige des identifiants, servi sans identifiant dans la dérivation.
- **DB** : `builtin:fetchurl`, avec le `netrc-file` et les `hashed-mirrors` du démon. C'est le chemin neuf. Les miroirs y sont essayés **avant** l'URL principale, par GET, et leurs erreurs partent en `debug` (`fetchurl.cc`, l. 73-89).

**Ajout, hors de cette passe** : `fetchurl` de nixpkgs déclare `NIX_HASHED_MIRRORS` dans ses variables impures (`default.nix`, l. 120-122 ; `builder.sh`, l. 96-98). Placée dans l'environnement du démon, elle remplacerait la liste de miroirs de chaque `fetchurl` de nixpkgs, pour tout utilisateur. C'est lu pendant ce cadrage, non mesuré. Elle n'est pas dans la fenêtre : posée dans l'environnement du démon, elle changerait aussi la liste de miroirs des essais DA. Son ajout revient au propriétaire.

**Lectures** : journal [cdx-temoins-restes5-lecture-1](resultats/cdx-temoins-restes5-lecture-1.log), de 10:47:01 à 10:47:02 UTC, script [`restes5-lecture.sh`](cdx-temoins/restes5-lecture.sh). Sept fichiers source de Nix 2.34.9 y sont lus, et gardés en texte dans `~/.cache/supply-chain-argo-l3/nix-src-2.34.9`.
- **L1** : aucun fichier des témoins dans `/etc`. `nix.custom.conf` n'a aucune ligne active. Le client voit `hashed-mirrors` vide et `download-attempts` à 5.
- **L2** : le démon applique `NIX_CONFIG` au chargement de sa configuration (`globals.cc`, l. 149-151, appelé par `initLibStore`, l. 592).
- **L3** : un client hors confiance ne passe au démon que quelques réglages. Les autres, dont `hashed-mirrors`, sont ignorés avec un avertissement (`daemon.cc`, l. 296-308).
- **L4** : dans les fichiers lus, `hashed-mirrors` n'a qu'un lecteur, `builtin:fetchurl`. `fetchTree.cc`, qui porte `builtins.fetchurl`, ne le nomme pas, alors que la documentation du réglage nomme `builtins.fetchurl`.
- **L5** : un 401 n'est pas relancé (`filetransfer.cc`, l. 667-669). Un refus de connexion l'est, avec un avertissement, jusqu'à `download-attempts` essais (l. 747-767).
- **L6** : la déclaration de `NIX_HASHED_MIRRORS`, citée plus haut.
- **L7** : `<nix/fetchurl.nix>` donne une sortie plate, sauf avec `unpack` ou `executable`. Seule une sortie plate passe par les miroirs.
- **L8** : la ligne `NIX_CONFIG=hashed-mirrors = …` est lue telle quelle par systemd dans un `EnvironmentFile` (unité éphémère de l'utilisateur), puis par Nix côté client.

**Pièces préparées** :
- **`generic-auth.nix`** : le mode `netrc-env` suit maintenant `netrcHote`. Absent, il garde 127.0.0.1, et la dérivation de S1 ne change pas (contrôle C0).
- **[`restes5-root.sh`](cdx-temoins/restes5-root.sh)**, frère de `restes3-root.sh`, qui n'est pas touché :
  - `poser` **ajoute trois fichiers, sans en modifier aucun** :
    - `/etc/nix/cdx-temoin-r5.env` (root, 0600), avec les deux variables et la ligne `NIX_CONFIG` ;
    - une surcharge de `nix-daemon.service` qui ne contient que `EnvironmentFile=` (0644, sans secret) ;
    - puis, après le redémarrage, `/etc/nix/netrc` (root, 0600, une ligne `machine 127.0.0.1`).

    Il refuse si un fichier de ce témoin ou de celui des restes qui demandent sudo existe. En fin de pose, il compte dans l'environnement du processus du démon la ligne `NIX_CONFIG` et les deux variables, sans afficher de valeur.
  - `retirer` reconnaît les fichiers à leur forme, et marche seul, quel que soit l'état laissé par `poser`. Le dossier de surcharge, absent aujourd'hui, est retiré s'il est vide : `/etc` revient à l'origine.
  - `controler`, sans privilège, contrôle la forme de la préparation et l'absence des fichiers dans `/etc`. La phase `avant` le lance. Le code de la fenêtre tourne ainsi avant elle, sauf `install`, `systemctl` et la lecture de `/proc`.
- **[`restes5-mesurer.sh`](cdx-temoins/restes5-mesurer.sh)**, sans privilège, en trois phases (`avant`, `pendant`, `apres`), comme pour les restes qui demandent sudo. Chaque phase écrit son journal, masqué, et arrête ses serveurs.

**Montage** :
- **URL principale des essais DB** : 127.0.0.1:18448, en HTTP, basique exigé. **URL fermée** : 127.0.0.1:18447.
- **Miroirs du démon**, dans cet ordre : 127.0.0.2:18446 et 127.0.0.1:18449, qui exigent tous deux le basique.
- **Miroir sans option** sur 127.0.0.2:18450, pour B1 à B3.
- **netrc du démon** : il ne nomme que 127.0.0.1. Le premier miroir ne reçoit donc pas d'identifiant, le second si.

**Prédictions** : en tête de `restes5-mesurer.sh`, commitées avant tout lancement. En bref :
- **`avant`** :
  - C0 : contrôles tenus ;
  - B1 : `hashed-mirrors` passé par le client est ignoré par le démon, avec un avertissement, et le miroir ne reçoit rien ;
  - B2 : `NIX_HASHED_MIRRORS` du client n'atteint pas la dérivation ;
  - B3 : `builtins.fetchurl`, à l'évaluation, n'interroge pas le miroir que le client lui donne. C'est incertain : `libfetchers` n'est pas lu ;
  - B4 et B5 : sans réglage du démon, échecs sur 401 ;
  - B6 : longueurs 0 et 0.
- **`pendant`** :
  - Q0 : longueurs 12 et 12 ;
  - DA1 : réussite par le miroir, basique juste, sans identifiant dans la dérivation. DA2, dont le netrc ne nomme pas le miroir : échec bruyant, comme MA4 ;
  - DB1 : le premier miroir reçoit un GET sans en-tête, 401 ; le second, un GET basique juste, 200 ; l'URL principale ne reçoit rien. Le journal de construction ne dit rien du 401 (incertain) ;
  - DB2 : le second miroir répond 404, puis l'URL principale sert le fichier, avec le basique ;
  - DB3 : URL principale fermée, échec. Le message ne nomme que l'URL principale (incertain).
- **`apres`** : fichiers absents, longueurs 0, et échecs comme B4 et B5.

**Ce que coûte la fenêtre** (constats, sans recommandation) :
- **Démon partagé** : il est redémarré deux fois, avec `KillMode=process`, comme pour les restes qui demandent sudo.
- **Variables du démon** : toute dérivation à sortie fixe, de tout utilisateur admis, qui nomme `CDX_TEMOIN_U` ou `CDX_TEMOIN_P` les reçoit (P2).
- **netrc du démon** : il vaut pour tous les ports de 127.0.0.1, dont le service non identifié du port 8443 (P5, un seul autre port mesuré).
- **Miroirs du démon** : pendant la fenêtre, tout `builtin:fetchurl` à sortie plate construit par toute session interroge d'abord 127.0.0.2:18446, puis 127.0.0.1:18449.
  - Entre `poser` et `pendant`, rien n'y écoute. Chaque miroir est alors essayé jusqu'à cinq fois (quatre relances, mesurées en B1 sur l'URL principale), avec avertissements et délais croissants (L5), avant l'URL principale.
  - Les sorties déjà au store, ou prises au cache binaire, ne sont pas construites, donc pas touchées.
- **Valeurs en cause** : les identifiants d'essai du scénario `generic_e2e_basic_auth` du corpus.

**Lancement** :
1. **`avant`** : par la session, sans privilège.
2. **La fenêtre** : par le propriétaire, **en une seule ligne de son terminal, sans revenir à la session avant la fin**. La dernière fois, deux tours de session sont tombés dans la fenêtre.

```bash
sudo bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes5-root.sh poser && bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes5-mesurer.sh pendant ; sudo bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes5-root.sh retirer ; bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes5-mesurer.sh apres
```

Si `poser` échoue, `pendant` n'est pas lancé, mais `retirer` et `apres` le sont quand même. Si la ligne est interrompue, lancer `retirer`, puis `apres`. *(Ajouté après relecture du conseiller.)* `retirer` ne redémarre le démon que s'il trouve la surcharge. Si `apres` dit la fenêtre non fermée alors que `retirer` ne trouve plus rien, lancer `sudo systemctl daemon-reload` puis `sudo systemctl restart nix-daemon.service`, puis `apres`.

**Bornes** : basique seulement ; HTTP ; une paire d'hôtes sur la boucle locale ; un seul netrc du démon, avec une entrée `machine 127.0.0.1` ; Nix 2.34.9, nixpkgs `9de57ddb`. *(Ajouté après relecture du conseiller.)* Pour DB, le miroir servi (18449) est sur l'hôte de l'URL principale : c'est l'analogue de MA5, pas de MA3. Un netrc du démon qui nommerait l'hôte propre d'un miroir n'est pas mesuré pour `builtin:fetchurl`.

**À relire avant toute poussée, en plus** : ce passage. Il donne la forme des fichiers posés dans `/etc`, et il prolonge le constat M2. La décision sur le constat M2 reste ouverte.

**Aucune recommandation.**

### Phase `avant` (01/12/2026, 10:53:45 UTC)

**Lancée par la session**, sans privilège, après le commit des prédictions (`fee01733`). Journal : [cdx-temoin-restes5-avant-1](resultats/cdx-temoin-restes5-avant-1.log), de 10:52:49 à 10:53:19 UTC, code 0. Aucun fichier de témoin n'était dans `/etc`, et rien n'y a été posé. Chaque sortie était absente du store avant son essai.

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| C0 | dérivations de GA1, S1 et MA3 inchangées ; DA1 : netrc qui nomme 127.0.0.2, variables déclarées, miroir 127.0.0.2:18446, 0 identifiant ; DB : `builtin:fetchurl`, plate, sans `unpack`, 0 identifiant ; `controler` code 0 ; disposition 200, 401 | les trois inchangées ; DA1 (lue en B4) et DB (lues en B1 et B5) conformes ; `controler` code 0, dossier de surcharge absent ; 18450 sert `/sha256/<hex>` (200, même somme) ; 18446 et 18449 répondent 401 sans identifiant | tenu |
| B1 | `hashed-mirrors` du client ignoré, avec avertissement ; 0 requête sur 18450 ; échec après relances | avertissement « ignoring the client-specified setting 'hashed-mirrors' » ; 0 requête sur les miroirs ; 4 lignes « retrying » vers 18447 (5 essais) ; code 1 | tenu |
| B2 | `NIX_HASHED_MIRRORS` du client sans effet ; 0 requête ; échec | liste de miroirs de la dérivation vide ; 0 requête ; code 1 | tenu |
| B3 | `builtins.fetchurl` n'interroge pas le miroir du client ; échec (incertain) | 0 requête sur 18450 ; 4 lignes « retrying » vers 18447 ; code 1 | tenu, part incertaine tranchée |
| B4 | DA1 sans variable : 1 HEAD, basique faux, 401 ; ligne « error checking » ; 0 identifiant | 1 HEAD sur 18446, basique faux, 401 ; 2 lignes « error checking the existence » ; code 1 ; 0 identifiant dans la dérivation | tenu |
| B5 | DB1 sans réglage du démon : 0 requête aux miroirs ; 1 GET sans en-tête, 401, non relancé ; échec | 0 requête aux miroirs ; 1 GET sans en-tête sur 18448, 401 ; 0 ligne « retrying » ; code 1 | tenu |
| B6 | longueurs 0 et 0 | 0 et 0 | tenu |

**Remarques** :
- **B3** : le démon a aussi averti qu'il ignorait `hashed-mirrors`. Le client lui passe ses réglages en se connectant, ici pour le chemin du store. Côté client, le réglage valait pour l'évaluation (mesuré en L9, ci-dessous), et `builtins.fetchurl` ne s'en est pas servi. Ce comportement est mesuré sur un seul cas, contre la documentation du réglage.
- **B2 et B4** : l'URL principale fermée est relancée par curl lui-même (`Retrying in 1 second`…), et non par Nix.

**Compléments après relecture du conseiller, avant la fenêtre** :
- **L9** : journal [cdx-temoins-restes5-lecture-2](resultats/cdx-temoins-restes5-lecture-2.log), 11:00:00 UTC, mode `L9` de `restes5-lecture.sh`. Sans option, le client voit `hashed-mirrors` vide ; avec `--option hashed-mirrors http://127.0.0.2:18450/`, il voit cette valeur. La lecture de B3 tient donc sur une mesure, et non plus sur une déduction.
- **`apres` à blanc** : journal [cdx-temoin-restes5-apres-1](resultats/cdx-temoin-restes5-apres-1.log), de 11:00:00 à 11:00:11 UTC, code 0, sans rien de posé. R0 donne les longueurs 0 et 0, R1 se comporte comme B4 (1 HEAD, basique faux, 401) et R2 comme B5 (1 GET sans en-tête, 401, 0 requête aux miroirs). Le bloc de clôture conclut « FENÊTRE FERMÉE ». Le journal `apres` de la vraie fenêtre sera donc le numéro 2.
- **Chemins de code jamais lancés avant la fenêtre** : la garde d'entrée de `pendant`, le retrait du fichier de `miroir-b` entre DB1 et DB2, et, dans `restes5-root.sh`, tout ce qui demande `sudo` (`poser` et `retirer` : `install`, `forme`, `systemctl`, lecture de `/proc`). DA2 passe par le même hôte par défaut que S1, dont la dérivation est contrôlée en C0.

**Reste au propriétaire** : la ligne de lancement de la fenêtre, plus haut. *(Lancée le même jour : voir la section suivante.)*

**Aucune recommandation.**

## Restes, cinquième passe : verdicts (01/12/2026, 11:04:01 UTC)

**Lancement** : par le propriétaire, en une seule ligne dans le terminal de l'app. Les sorties de `poser` et de `retirer` y ont été lues par la session :
- **Pose** à 11:01:33 UTC : les trois fichiers sont en place (`root:root`, 600, 644 et 600), avec `DropInPaths` et `EnvironmentFiles` posés. Le démon passe du pid 456775 au pid 508067. Son environnement compte la ligne `NIX_CONFIG` du témoin (1) et les deux variables (2). Aucun processus fils n'était ouvert, ni avant ni après.
- **`pendant`** de 11:01:33 à 11:01:57 UTC : journal [cdx-temoin-restes5-pendant-1](resultats/cdx-temoin-restes5-pendant-1.log), code 0.
- **Retrait** à 11:01:58 UTC : les trois fichiers sont absents, `DropInPaths` est vide, et le démon passe au pid 509489. Son environnement compte 0 ligne `NIX_CONFIG` et 0 variable.
- **`apres`** de 11:01:58 à 11:02:09 UTC : journal [cdx-temoin-restes5-apres-2](resultats/cdx-temoin-restes5-apres-2.log), code 0, « FENÊTRE FERMÉE ».
- **La fenêtre** est donc restée ouverte de 11:01:33 à 11:01:58 UTC.
- **Tour de session dans la fenêtre** : un seul, ouvert par le message du propriétaire pendant que `pendant` tournait. Il a d'abord lu le terminal, puis, à 11:01:55 UTC, lancé `date` et un `ls` de `resultats/`, de `/etc/nix` et du dossier de surcharge de `nix-daemon`. Il a ensuite lu le terminal jusqu'à la fin de la ligne. Aucune commande Nix, aucun journal lu avant la fermeture. *(Précisé après relecture du conseiller.)*

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| Q0 | longueurs 12 et 12 | 12 et 12 | tenu |
| DA1 | réussite par le miroir : HEAD et GET, basique juste, 200 ; 0 identifiant dans la dérivation | code 0, sortie à la somme du verrou ; 18446 : 1 HEAD et 1 GET, basique juste, 200, après l'URL principale fermée (3 relances de curl) ; netrc qui nomme 127.0.0.2 ; 0 identifiant dans la dérivation | tenu |
| DA2 | échec ; 1 HEAD sans en-tête, 401 ; ligne « error checking » ; 0 identifiant | code 1 ; 1 HEAD sans en-tête, 401 ; 2 lignes « error checking the existence » ; 0 identifiant | tenu |
| DB1 | 18446 : 1 GET sans en-tête, 401 ; 18449 : 1 GET basique juste, 200 ; 18448 : rien ; aucun HEAD ; journal muet sur le 401 (incertain) ; 0 identifiant | exactement ces requêtes, aucun HEAD ; code 0 ; affichage du client : 0 ligne ne nomme 127.0.0.2 ni 18449 ; journal gardé par Nix : une activité « downloading » par miroir, avec son URL, et 0 mention de 401 (W1) ; 0 identifiant | requêtes tenues ; journal muet : tenu à l'affichage, démenti au journal gardé, qui nomme les miroirs essayés sans leur code |
| DB2 | 18446 : 401 ; 18449 : basique juste, 404 ; 18448 : basique juste, 200 ; réussite ; journal muet | exactement ces requêtes ; code 0 ; affichage : 0 ligne sur les miroirs ; journal gardé : les deux miroirs nommés, 0 mention de 401 ni de 404 (W1) | requêtes tenues ; journal muet : comme DB1 |
| DB3 | 18446 : 401 ; 18449 : 404 ; URL principale relancée ; échec ; le message ne nomme que l'URL principale (incertain) | 18446 : 401 ; 18449 : basique juste, 404 ; 4 lignes « retrying » vers 18447 ; code 1 ; message et affichage : 0 ligne ne nomme 127.0.0.2 ni 18449 ; journal gardé : les deux miroirs nommés, 0 mention de 401 ni de 404 (W1) | tenu pour le message ; journal : comme DB1 |
| R0 | fichiers absents, unité sans surcharge, longueurs 0 et 0 | absents, `EnvironmentFiles` et `DropInPaths` vides, dossier de surcharge absent ; 0 et 0 | tenu |
| R1 | échec comme B4 | 1 HEAD, basique faux, 401 ; code 1 | tenu |
| R2 | comme B5 | 0 requête aux miroirs ; 1 GET sans en-tête, 401 ; code 1 | tenu |

**Relevé après la fenêtre** : journal [cdx-temoins-restes5-releve-1](resultats/cdx-temoins-restes5-releve-1.log), 11:02:40 UTC, script [`restes5-releve.sh`](cdx-temoins/restes5-releve.sh), comptes seulement.
- **V1** : 0 identifiant dans les journaux de construction gardés par Nix des dix dérivations dont `sorties-*` garde le chemin (de 14 à 55 lignes), et 0 dans leurs copies. *(Les autres dérivations de la passe sont comptées en W2.)*
- **V2** : 0 dans les sorties et journaux des serveurs des trois phases, et 0 dans les sorties construites.
- **V3** : le journal du démon est lisible sans privilège. Sur la fenêtre, il compte 40 lignes et 0 identifiant. Elles sont toutes relues en W4 : des arrêts et démarrages de systemd, et des lignes « accepted connection from pid …, user gigi ».

**Relevé complémentaire, après relecture du conseiller** : journal [cdx-temoins-restes5-releve-2](resultats/cdx-temoins-restes5-releve-2.log), de 11:06:54 à 11:06:56 UTC, mode `complement` du même script.
- **W1 : ce que le journal gardé par Nix dit des miroirs.** Les essais DB n'étaient jugés que sur l'affichage du client (de 3 à 22 lignes). Le journal gardé par Nix en compte de 31 à 55. Il y écrit, en JSON interne (`@nix`, niveau 4), une activité « downloading » par miroir essayé, avec son URL, puis sa fin. Pour DB1 à DB3, chaque miroir y est nommé une fois. Les codes 401 et 404 n'y figurent jamais. B1 et B5, sans miroir du démon, n'en nomment aucun.
- **W2 : identifiants**. 0 dans les trois dossiers `sorties-*` entiers (16, 18 et 12 fichiers). 0 aussi dans le journal gardé et la dérivation des témoins d'exposition `b6`, `q0` (longueurs 12 et 12) et `r0`, de `b2`, et de `r1` et `r2` d'`apres-1`, dont les copies ont été écrasées par `apres-2`.
- **W3** : validité des chemins de sortie, ci-dessous.
- **W4** : les 40 lignes du journal du démon, citées en V3.
- **V4** : `/etc/nix` ne contient plus que `nix.conf` et `nix.custom.conf`, et le dossier de surcharge est absent : `/etc` est revenu à l'origine. Aucun port de 18446 à 18450 n'écoute.

**Fait non prévu** (W3) : les cinq échecs de `builtin:fetchurl` de la passe (B1, B5, DB3, et R2 d'`apres-1` et d'`apres-2`) laissent chacun, sous leur chemin de sortie, un fichier vide (`nixbld1`, 644) et un `.lock` (root, 600). Ces chemins ne sont pas valides (`nix-store --check-validity`) : le store ne les enregistre pas. Le relevé V2 a compté celui de DB3 parmi les sorties ; sa somme est celle d'un fichier vide. Les cinq échecs de `fetchurl` de nixpkgs de la passe (B2, B4, DA2, et R1 des deux `apres`) ne laissent qu'un `.lock`.

**Ce que la passe établit**, sur ces essais seulement :
- **DA** : avec `netrcImpureEnvVars`, un miroir qui exige des identifiants est servi sans identifiant dans la dérivation, si le netrc écrit nomme l'hôte du miroir (DA1 contre DA2). C'est la règle de MA3 et MA4. Le prix reste celui de P2 : toute dérivation à sortie fixe qui nomme les variables les reçoit (Q0).
- **DB** :
  - `builtin:fetchurl` essaie les miroirs du démon avant l'URL principale, par GET.
  - Il envoie le netrc du démon à un miroir dont l'hôte y figure (18449). Ce miroir, la dérivation ne le nomme pas : il vient du réglage du démon.
  - Un miroir qui refuse (401) ou n'a pas le fichier (404) est passé sans que son code apparaisse nulle part : ni à l'affichage du client, ni dans le journal gardé par Nix, ni dans le message d'erreur (DB1 à DB3, W1). Le journal gardé nomme seulement chaque miroir essayé, par son URL. `fetchurl` de nixpkgs, lui, écrit « error checking the existence » (MA1, DA2). *(Corrigé après relecture du conseiller : la première version disait « sans trace, ni dans le journal de construction », jugé sur l'affichage seul.)*
- **Client hors confiance** : il ne peut pas imposer de miroir au démon par `--option` (B1) ni par `NIX_HASHED_MIRRORS` dans son environnement (B2). `config.hashedMirrors` de nixpkgs, choisi à l'évaluation, reste à sa main (M2, MA1 à MA5). `builtins.fetchurl` n'utilise pas `hashed-mirrors` (B3, un cas).
- **Identifiants** : 0 dans les dérivations de DA et de DB (MA2 à MA5 en avaient), dans les journaux de construction, chez les serveurs et dans le journal du démon.

**Bornes** : basique seulement ; HTTP ; une paire d'hôtes sur la boucle locale ; un seul netrc du démon, avec une entrée `machine 127.0.0.1`. Le miroir servi par DB est sur l'hôte de l'URL principale (analogue de MA5) ; un netrc du démon qui nommerait l'hôte propre d'un miroir n'est pas mesuré. Un seul utilisateur ; Nix 2.34.9, nixpkgs `9de57ddb`.

**Restent non lancés** : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06 ; `NIX_HASHED_MIRRORS` par l'environnement du démon (lu, son ajout revient au propriétaire) ; pour `builtin:fetchurl`, un netrc du démon qui nomme l'hôte propre d'un miroir. *(Ce dernier est lancé le 01/12 : voir « Restes, sixième passe : verdicts ».)*

**Ce qui reste sur le poste, en plus** :
- **Dans le store, sans racine** : les dérivations de la passe (0 identifiant), les sorties `da1`, `db1` et `db2`, et les fichiers vides et `.lock` non valides des échecs.
- **Dans `~/.cache/supply-chain-argo-l3/cdx-temoins/restes5/`** :
  - `prep/`, en 0700, avec le fichier d'environnement et le netrc en 0600, qui portent les identifiants d'essai du corpus ;
  - `basic.json` et `miroir.json`, qui les portent aussi ;
  - les dossiers des miroirs, et les sorties des trois phases. Les journaux copiés et les sorties des serveurs ont 0 identifiant (V1, V2).
- **Dans `~/.cache/supply-chain-argo-l3/nix-src-2.34.9/`** : neuf fichiers source de Nix de plus, en texte. Trois sont les fichiers des restes qui demandent sudo, repris sous un autre nom (mêmes tailles). Deux, `globals.hh` et `config-global.cc`, ont été lus pendant l'exploration du cadrage, hors journal ; aucun verdict n'en dépend.
- **`/etc`** : revenu à l'origine. Le démon tourne sous un nouveau pid (509489).

**À relire avant toute poussée, en plus** : ce passage. DB prolonge le constat M2 au netrc du démon. La décision sur le constat M2 reste ouverte.

**Aucune recommandation.**

## Restes, sixième passe : cadrage et prédictions (01/12/2026, 11:59:11 UTC)

**Demande du propriétaire** : « continue », après la cinquième passe. Lue comme : préparer le dernier reste qui ne lui revient pas, `builtin:fetchurl` avec un netrc du démon qui nomme l'hôte propre d'un miroir. Ce reste demande `sudo`. La session prépare, contrôle et lance les phases sans privilège ; la fenêtre revient au propriétaire. Une fois ce reste lancé, il n'en restera aucun qui ne lui revienne pas. `NIX_HASHED_MIRRORS` par l'environnement du démon n'est pas dans cette passe : son ajout revient au propriétaire.

**Ce que la passe ajoute à DB** : à la cinquième passe, le miroir servi (18449) était sur l'hôte de l'URL principale (127.0.0.1), et le netrc du démon nommait cet hôte. Ici, le netrc du démon ne nomme que 127.0.0.2, l'hôte du premier miroir. La seule variable neuve est l'en-tête que reçoit un miroir dont l'hôte figure dans le netrc et diffère de celui de l'URL principale. L'ordre des miroirs, le GET seul, et la lecture de `NIX_CONFIG` et de `/etc/nix/netrc` par le démon sont déjà mesurés (DB1 à DB3).

**Lectures**, dans les sources de Nix 2.34.9 gardées dans `~/.cache/supply-chain-argo-l3/nix-src-2.34.9`, pendant ce cadrage, hors journal :
- **`unix/build/derivation-builder.cc`** :
  - l. 1301 : les miroirs passés au builtin sont ceux des réglages du démon ;
  - l. 1308-1312 : pour `builtin:fetchurl` seulement, le démon lit le fichier `netrc-file` et en passe le contenu au builtin ;
  - l. 2020-2027 : le dossier de construction d'un builtin n'est jamais gardé, même avec `keep-failed`. Le commentaire en donne la raison : il pourrait contenir une copie du netrc.
- **`libstore/builtins/fetchurl.cc`**, l. 13-18 : le builtin écrit ce contenu dans un fichier `netrc` de son dossier de construction (0600), parce que curl le veut dans un fichier.
- **`libstore/daemon.cc`** :
  - l. 236 : `keep-failed` est appliqué pour tout client, de confiance ou non ;
  - l. 296-308 : `netrc-file` et `hashed-mirrors`, passés par un client hors confiance, sont ignorés avec un avertissement.

**Sonde hors journal**, dans un store local sans privilège (`--store` sur un dossier de `~/.cache`) :
- à 11:52:29 UTC, un premier essai, par une URL `file://`, échoue (code 1) : le fichier n'est pas visible dans le bac à sable ;
- à 11:52:49 UTC, un `builtin:fetchurl` par HTTP sur 127.0.0.2:18460 est construit (1 GET reçu).

Le dossier de la sonde a été effacé ensuite ; aucun verdict n'en dépend. *(Précisé après relecture du conseiller : la première version donnait les deux heures sans dire que la première avait échoué.)*

**Pièces préparées** :
- **[`restes6-root.sh`](cdx-temoins/restes6-root.sh)**, frère de `restes5-root.sh`, qui n'est pas touché. `poser` **ajoute trois fichiers, sans en modifier aucun** :
  - `/etc/nix/cdx-temoin-r6.env` (root, 0600) : une seule ligne, sans secret, la même ligne `NIX_CONFIG` qu'à la cinquième passe. Aucune variable d'identifiant ;
  - une surcharge de `nix-daemon.service` qui ne contient que `EnvironmentFile=` (0644, sans secret) ;
  - puis, après le redémarrage, `/etc/nix/netrc` (root, 0600), une ligne `machine 127.0.0.2`.

  Il refuse si un fichier de ce témoin, de la cinquième passe ou des restes qui demandent sudo existe. `retirer` et `controler` font comme à la cinquième passe ; un netrc d'une autre forme est laissé, avec un message.
- **[`restes6-mesurer.sh`](cdx-temoins/restes6-mesurer.sh)**, sans privilège, en trois phases (`avant`, `pendant`, `apres`), dossier `~/.cache/supply-chain-argo-l3/cdx-temoins/restes6`, noms `r6-…` dans le store. Les scripts de la cinquième passe ne sont pas relancés : leur phase `avant` efface leur dossier, que « Ce qui reste sur le poste » décrit.
- **[`restes6-releve.sh`](cdx-temoins/restes6-releve.sh)** : relevé après la fenêtre, écrit avant elle. Il contient d'emblée les compléments que la cinquième passe a dû ajouter après coup : journaux gardés par Nix, dossiers entiers, store local, validité des sorties, journal du démon sur la fenêtre.

**Montage** :
- **URL principale** : 127.0.0.1:18448, en HTTP, basique exigé.
- **Miroirs du démon**, dans cet ordre : 127.0.0.2:18446 et 127.0.0.1:18449, qui exigent tous deux le basique, comme à la cinquième passe.
- **netrc du démon** : il ne nomme que 127.0.0.2. Le premier miroir reçoit donc l'identifiant ; le second et l'URL principale, non.
- **Store local** (essais L, phase `avant`, sans privilège) : le client y tient lui-même `netrc-file` et `hashed-mirrors`, sans démon. Ce n'est pas le netrc du démon : c'est le même code du builtin, avec les réglages du client.

**Prédictions** : en tête de `restes6-mesurer.sh`, commitées avant tout lancement. En bref :
- **`avant`** :
  - C0 : `controler` tenu ; avec le netrc préparé, curl obtient 200 de 18446 et 401 de 18449 et de 18448. Écoutes génériques comptées : chaque port sur 0.0.0.0 ou `*` est joignable par 127.0.0.2 ; ceux sur `[::]`, incertain ;
  - B1 : sans réglage du démon, 0 requête aux miroirs, 401 sans en-tête sur 18448, échec ;
  - B2 : `hashed-mirrors` et `netrc-file` passés au démon par le client sont ignorés, avec deux avertissements ; comme B1 ;
  - L1 : en store local, avec les mêmes options, 18446 reçoit un GET basique juste, 200, et rien d'autre n'est demandé. Incertain : que `--option netrc-file` atteigne le builtin ;
  - L2 : fichier retiré de 18446, `--keep-failed` : 18446 404 (basique juste), 18449 et 18448 401 sans en-tête, échec, aucun dossier de construction gardé.
- **`pendant`** : DC1 comme L1, et DC2 comme L2, cette fois par le netrc et les miroirs du démon. 0 identifiant dans les dérivations, l'affichage et les journaux gardés.
- **`apres`** : fichiers absents ; R1 comme B1.

**Ce que coûte la fenêtre** (constats, sans recommandation) :
- **Démon partagé** : il est redémarré deux fois, avec `KillMode=process`.
- **Variables du démon** : aucune variable d'identifiant n'y est posée. Le prix de P2 (Q0 à la cinquième passe) n'est pas payé ici.
- **netrc du démon** : il vaudrait pour tous les ports de 127.0.0.2, pour tout `builtin:fetchurl` de tout utilisateur admis. C'est déduit de P5, où un seul autre port a été mesuré, sur 127.0.0.1 ; cette passe ne le mesure pas. *(Ajouté après relecture du conseiller : la première version l'écrivait comme un fait.)* Les services qui écoutent sur 0.0.0.0, `*` ou `[::]` peuvent y répondre. À 11:52:19 UTC, 16 écoutes génériques sont relevées, dont 8443 sur `*` (le service non identifié de P5). C0 mesure celles que 127.0.0.2 joint, par une connexion TCP seule.
- **Copie du netrc** : pendant chaque `builtin:fetchurl`, le builtin en écrit une copie dans son dossier de construction. C'est lu, non mesuré. Le dossier est effacé à la fin, et n'est jamais gardé (prédit en L2 et DC2).
- **Miroirs du démon** : comme à la cinquième passe. Tout `builtin:fetchurl` à sortie plate, de toute session, essaie d'abord 18446, puis 18449. Entre `poser` et `pendant`, rien n'y écoute : chaque miroir est essayé jusqu'à cinq fois, avec avertissements.
- **Valeurs en cause** : les identifiants d'essai du scénario `generic_e2e_basic_auth` du corpus, dans le netrc seulement.

**Lancement** :
1. **`avant`, puis `apres` à blanc** : par la session, sans privilège.
2. **La fenêtre** : par le propriétaire, **en une seule ligne de son terminal, sans revenir à la session avant la fin**.

```bash
sudo bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes6-root.sh poser && bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes6-mesurer.sh pendant ; sudo bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes6-root.sh retirer ; bash /home/gigi/Documents/git/github/gigi206/supply-chain-argo-l3/poc/benchmarks/fermetures/cdx-temoins/restes6-mesurer.sh apres
```

Si `poser` échoue, `pendant` n'est pas lancé, mais `retirer` et `apres` le sont quand même. Si la ligne est interrompue, lancer `retirer`, puis `apres`. `retirer` ne redémarre le démon que s'il trouve la surcharge. Si `apres` dit la fenêtre non fermée alors que `retirer` ne trouve plus rien, lancer `sudo systemctl daemon-reload` puis `sudo systemctl restart nix-daemon.service`, puis `apres`.

3. **Relevé** : par la session, après la fenêtre, `restes6-releve.sh`.

**Bornes** : basique seulement ; HTTP ; une paire d'hôtes sur la boucle locale ; un netrc du démon d'une seule entrée ; un seul utilisateur ; Nix 2.34.9. Les essais L mesurent le builtin en store local, avec les réglages du client. La combinaison du netrc du démon et de l'hôte propre d'un miroir n'est mesurée que par DC1 et DC2.

**À relire avant toute poussée, en plus** : ce passage. Il donne la forme des fichiers posés dans `/etc`, et il prolonge le constat M2 au netrc du démon. La décision sur le constat M2 reste ouverte.

**Aucune recommandation.**

### Phase `avant` (01/12/2026, 12:01:09 UTC)

**Lancée par la session**, sans privilège, après le commit des prédictions (`83277a50`). Aucun fichier de témoin n'était dans `/etc`, et rien n'y a été posé. Chaque sortie était absente de son store avant son essai.

**Deux journaux** :
- **[cdx-temoin-restes6-avant-1](resultats/cdx-temoin-restes6-avant-1.log)**, de 11:59:14 à 11:59:17 UTC, code 0. Ses comptes de « 401 » dans les journaux gardés par Nix sont faux. Ces journaux colorent le code (`[35;1m401`), et le motif de mot isolé ne le reconnaissait pas. Les requêtes, les codes de retour et les comptes d'identifiants ne passent pas par ce motif.
- **Correction** : `garde()` retire maintenant les codes de couleur avant de compter, dans `restes6-mesurer.sh` et dans `restes6-releve.sh`.
- **Journal de référence** : [cdx-temoin-restes6-avant-2](resultats/cdx-temoin-restes6-avant-2.log), de 11:59:57 à 12:00:00 UTC, code 0. Il donne les mêmes requêtes et les mêmes codes de retour qu'`avant-1`. Le tableau le suit. *(Après relecture du conseiller, chaque cellule a été relue dans `avant-2` : sorties absentes avant chaque essai, comptes de l'affichage du client, somme de la sortie de L1, message de L2.)*

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| C0 | `controler` code 0 ; surcharge absente ; 18446 sans identifiant 401 ; avec le netrc préparé : 18446 200, somme du verrou, 18449 et 18448 401 ; ports sur 0.0.0.0 et `*` joignables par 127.0.0.2 ; ceux sur `[::]` incertains | tout cela ; 16 écoutes génériques : sur 0.0.0.0, 7 joignables sur 7 ; sur `*`, 2 sur 2 (8443 et 22000) ; sur `[::]`, 2 sur 7 | tenu ; part incertaine tranchée |
| B1 | 0 requête aux miroirs ; 18448 : 1 GET sans en-tête, 401, non relancé ; échec | exactement ; 0 ligne « retrying » ; code 1 | tenu |
| B2 | deux avertissements ; comme B1 | « ignoring the client-specified setting 'hashed-mirrors' » et « … 'netrc-file' » ; mêmes requêtes ; code 1 | tenu |
| L1 | 18446 : 1 GET basique juste, 200 ; rien sur 18449 ni 18448 ; réussite à la somme du verrou ; affichage muet sur les miroirs ; journal gardé : 18446 nommé, 0 code, 0 identifiant. Incertain : `--option netrc-file` atteint le builtin | exactement ; code 0, somme du verrou ; affichage : 3 lignes, 0 ne nomme 127.0.0.2 ; journal gardé : 16 lignes, 18446 nommé une fois, 0 code, 0 identifiant | tenu ; part incertaine tranchée (le basique juste est arrivé) |
| L2 | 18446 : GET basique juste, 404 ; 18449 : sans en-tête, 401 ; 18448 : sans en-tête, 401, non relancé ; échec ; le message ne nomme que l'URL principale, avec « HTTP error 401 » ; 0 ligne « keeping build directory » | exactement ; code 1 ; message conforme ; 0 ligne « keeping build directory » ; journal gardé : 48 lignes, chaque miroir nommé une fois, un seul « 401 » (la ligne d'erreur de l'URL principale), 0 « 404 » ; 0 identifiant | tenu |

**Remarques** :
- **C0, ports joignables** : 111 et 2049 écoutent aussi sur 0.0.0.0, donc 127.0.0.2 les joint forcément. Les deux ports de `[::]` comptés sont donc ceux-là, et les cinq autres ne sont pas joignables par 127.0.0.2. En tout, neuf ports distincts sont joignables par 127.0.0.2 : les sept de 0.0.0.0, plus 8443 et 22000. Le netrc du démon vaudrait pour chacun, pour tout `builtin:fetchurl` qui le viserait (déduit de P5, non mesuré ici). Les services ne sont pas identifiés.
- **B2** : un client hors confiance ne peut pas donner son netrc au démon. *(Corrigé après relecture du conseiller : la première version disait cet avertissement jamais vu. Il figure déjà aux restes, deuxième passe, journal `cdx-temoin-restes2-nix-1`, et quatrième passe, journal `cdx-temoin-restes4-1`.)*
- **L2 contre DB3** : en store local, l'échec ne laisse qu'un `.lock` (`gigi`, 600) sous le chemin de sortie, sans fichier vide (relevé à blanc, V3). Dans le store du démon, un échec de `builtin:fetchurl` laisse un fichier vide et un `.lock` (fait non prévu de la cinquième passe, revu ici sur B1, B2 et R1).

**Compléments, avant la fenêtre** :
- **`apres` à blanc** : journal [cdx-temoin-restes6-apres-1](resultats/cdx-temoin-restes6-apres-1.log), de 12:00:04 à 12:00:05 UTC, code 0, rien de posé. R1 se comporte comme B1, et le bloc de clôture conclut « FENÊTRE FERMÉE ». Le journal `apres` de la vraie fenêtre sera donc le numéro 2.
- **Relevé à blanc** : journal [cdx-temoins-restes6-releve-1](resultats/cdx-temoins-restes6-releve-1.log), de 12:00:09 à 12:00:10 UTC, code 0. Il donne 0 identifiant dans les journaux gardés, les copies, les dossiers `sorties-*` et le store local. V4 n'a rien à relever, faute de journal `pendant`. Le dossier de la cinquième passe compte 55 fichiers, comme en C0. Le relevé de la vraie fenêtre sera donc le numéro 2. *(Ajouté après relecture du conseiller.)* Le calcul des bornes de V4 a été essayé hors du script, sur la première ligne d'`avant-2` et la dernière d'`apres-1` : il donne 11:58:57 et 12:00:10 UTC.
- **Chemins de code jamais lancés avant la fenêtre** :
  - la garde d'entrée de `pendant` ;
  - un essai dans le store du démon avec `--keep-failed` (DC2) : `--keep-failed` n'a tourné qu'en store local (L2) ;
  - la branche de V4 qui lit le journal du démon ;
  - dans `restes6-root.sh`, tout ce qui demande `sudo` : `poser` et `retirer`, avec `install`, `forme`, `systemctl` et la lecture de `/proc`.

  Le retrait du fichier de `miroir-a` entre DC1 et DC2 est la même commande qu'entre L1 et L2.

**Reste au propriétaire** : la ligne de lancement de la fenêtre, dans le cadrage plus haut. *(Lancée le même jour : voir la section suivante.)*

**Aucune recommandation.**

## Restes, sixième passe : verdicts (01/12/2026, 12:40:34 UTC)

**Lancement** : par le propriétaire, en une seule ligne dans le terminal de l'app. Les sorties de `poser` et de `retirer` y ont été lues par la session :
- **Pose** à 12:38:54 UTC : les trois fichiers sont en place (`root:root`, 600, 644 et 600), avec `DropInPaths` et `EnvironmentFiles` posés. Le démon passe du pid 509489 au pid 570655. Son environnement compte la ligne `NIX_CONFIG` du témoin (1), et aucune variable `CDX_TEMOIN_*` (0). Aucun processus fils n'était ouvert, ni avant ni après.
- **`pendant`** de 12:38:54 à 12:38:56 UTC : journal [cdx-temoin-restes6-pendant-1](resultats/cdx-temoin-restes6-pendant-1.log), code 0.
- **Retrait** à 12:38:56 UTC : les trois fichiers sont absents, `DropInPaths` est vide, et le démon passe au pid 571414. Son environnement compte 0 ligne `NIX_CONFIG` et 0 variable.
- **`apres`** de 12:38:56 à 12:38:57 UTC : journal [cdx-temoin-restes6-apres-2](resultats/cdx-temoin-restes6-apres-2.log), code 0, « FENÊTRE FERMÉE ».
- **La fenêtre** est donc restée ouverte de 12:38:54 à 12:38:56 UTC.
- **Tour de session dans la fenêtre** : aucun. La ligne a tourné dans le terminal de l'app, et sa sortie n'a ouvert le tour de la session qu'après sa fin.
- **Requêtes reçues par les serveurs pendant `pendant`** : quatre en tout, exactement celles de DC1 et de DC2. Aucune autre session n'a touché les miroirs pendant qu'ils écoutaient. Entre la pose (12:38:54 UTC) et l'écoute des serveurs, relevée avant DC1 (12:38:55 UTC), rien n'est observable. *(Corrigé après relecture du conseiller : la première version donnait une durée qui n'était pas mesurée.)*

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| DC1 | 18446 : 1 GET basique juste, 200 ; rien sur 18449 ni 18448 ; réussite ; journal gardé : 18446 nommé, 0 code ; 0 identifiant | exactement ; code 0, sortie à la somme du verrou ; affichage : 3 lignes, 0 ne nomme 127.0.0.2 ; journal gardé : 16 lignes, 18446 nommé une fois, 0 code ; 0 identifiant dans la dérivation, l'affichage et le journal gardé | tenu |
| DC2 | 18446 : GET basique juste, 404 ; 18449 : sans en-tête, 401 ; 18448 : sans en-tête, 401, non relancé ; échec ; message de l'URL principale seule ; 0 ligne « keeping build directory » | exactement ; code 1 ; 0 ligne « retrying » ; message : « HTTP error 401 » sur l'URL principale, 0 ligne ne nomme 127.0.0.2 ni 18449 ; 0 ligne « keeping build directory » ; journal gardé : 48 lignes, chaque miroir nommé une fois, un seul « 401 » (la ligne d'erreur de l'URL principale), 0 « 404 » ; 0 identifiant | tenu |
| R0 | fichiers absents, unité sans surcharge | absents ; `EnvironmentFiles` et `DropInPaths` vides ; dossier de surcharge absent | tenu |
| R1 | comme B1 | 0 requête aux miroirs ; 18448 : 1 GET sans en-tête, 401 ; code 1 | tenu |

*(Après relecture du conseiller : `apres-2` a été relu en entier, ce qui confirme la ligne R1. L'absence de « 404 » à l'affichage a été comptée dans les copies de DC2 et de L2 : 0 chacune, et 0 ligne ne nomme 18446. Ces copies ne portent que les « 401 » de l'URL principale, 2 pour DC2 et 1 pour L2.)*

**Relevé après la fenêtre** : journal [cdx-temoins-restes6-releve-2](resultats/cdx-temoins-restes6-releve-2.log), 12:39:09 UTC, script [`restes6-releve.sh`](cdx-temoins/restes6-releve.sh), comptes seulement.
- **V1** : 0 identifiant dans les journaux gardés par Nix des huit dérivations de la passe dont un chemin est gardé (`b1`, `b2`, `l1`, `l2` d'`avant-2`, `dc1`, `dc2`, et `r1` d'`apres-1` et d'`apres-2`). 0 aussi dans les copies des sept qui en ont une : celle de `r1` d'`apres-1` a été écrasée par `apres-2` *(précisé après relecture du conseiller)*. Celles d'`avant-1` ont été comptées dans son journal (0). Les journaux gardés de DC1 et DC2 ont les mêmes comptes que ceux de L1 et L2.
- **V2** : 0 dans les dossiers `sorties-*` entiers (20, 12 et 9 fichiers) et dans le store local entier (16 fichiers).
- **V3** : la sortie de DC1 est valide (`root`, 444, 11 050 octets). Chaque échec dans le store du démon laisse un fichier vide (`nixbld1`, 644) et un `.lock` (`root`, 600), non valides : `b1` et `b2` d'`avant-1` et d'`avant-2`, `dc2`, et `r1` d'`apres-1` et d'`apres-2`. En store local, `l1` est valide, et `l2` ne laisse qu'un `.lock`.
- **V4** : le journal du démon, de 12:37:54 à 12:39:02 UTC, compte 23 lignes et 0 identifiant. Ce sont des arrêts et démarrages de systemd, et des connexions de l'utilisateur `gigi` : 9 au démon de la fenêtre, 5 au suivant. Le journal affiche l'heure locale (13:38).
- **V5** : `/etc/nix` ne contient plus que `nix.conf` et `nix.custom.conf`, et le dossier de surcharge est absent : `/etc` est revenu à l'origine. Aucun port de la passe n'écoute. Le dossier de la cinquième passe compte toujours 55 fichiers.

**Ce que la passe établit**, sur ces essais seulement :
- **Hôte propre d'un miroir** : `builtin:fetchurl` envoie le netrc du démon au miroir dont ce netrc nomme l'hôte, même quand cet hôte diffère de celui de l'URL principale (DC1). Ce miroir, ni la dérivation ni aucun netrc d'une dérivation ne le nomme : il vient du réglage du démon. Avec DB1 de la cinquième passe, les deux cas sont mesurés : le netrc du démon qui nomme l'hôte de l'URL principale, et celui qui nomme l'hôte propre d'un miroir.
- **Association par hôte** : un miroir ou une URL dont l'hôte n'est pas dans le netrc reçoit sa requête sans en-tête (DC2 : 18449 et 18448).
- **Miroir qui n'a pas le fichier** : son 404 est passé comme à la cinquième passe. Le code n'apparaît ni à l'affichage, ni au journal gardé, ni dans le message ; le journal gardé nomme seulement chaque miroir essayé.
- **`--keep-failed`** : qu'un client hors confiance puisse le demander est lu (`daemon.cc`, l. 236), non mesuré. Nix n'annonce aucun dossier de construction gardé pour le builtin (0 ligne, DC2 et L2), comme l'écrivent les sources. Ce zéro ne distingue pas une option appliquée, dont le builtin est exclu, d'une option non appliquée. Le dossier de construction du démon, réservé à root, n'a pas été lu. *(Borné après relecture du conseiller. Un témoin positif laisserait un dossier de construction gardé sur le poste : il n'est pas lancé.)*
- **Même code, deux voies** : le builtin donne les mêmes requêtes avec les réglages du client en store local (L1, L2) qu'avec ceux du démon (DC1, DC2).
- **Client hors confiance** : par `--option`, il ne peut imposer au démon ni son netrc ni ses miroirs (B2). Les voies propres à une dérivation (`netrcPhase`, `config.hashedMirrors` de nixpkgs) restent à sa main (M2, MA1 à MA5). *(Borné après relecture du conseiller.)*
- **Identifiants** : 0 dans les dérivations, l'affichage, les journaux gardés, les serveurs, le store local et le journal du démon.

**Bornes** : basique seulement ; HTTP ; une paire d'hôtes sur la boucle locale ; un netrc du démon d'une seule entrée ; un seul utilisateur ; Nix 2.34.9. La portée du netrc du démon sur les autres ports de 127.0.0.2, dont les neuf ports joignables relevés en C0, est déduite de P5, non mesurée.

**Restent non lancés** : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06 ; `NIX_HASHED_MIRRORS` par l'environnement du démon (son ajout revient au propriétaire). **Il ne reste plus aucun reste que la session puisse lancer seule** : chacun revient au propriétaire. *(Faux, corrigé le 01/12 dans « Témoin négatif de `gomod` : verdicts ». Le témoin négatif de `gomod` n'était dans aucune liste ; il est lancé ensuite. La phrase ne valait que pour les listes « Restent non lancés ». Plusieurs cases N des sections témoins n'y ont jamais été reprises.)*

**Ce qui reste sur le poste, en plus** :
- **Dans le store du démon, sans racine** : les dérivations de la passe (0 identifiant), la sortie de DC1, et les fichiers vides et `.lock` non valides des échecs.
- **Dans `~/.cache/supply-chain-argo-l3/cdx-temoins/restes6/`** :
  - `prep/`, en 0700, avec le netrc en 0600, qui porte les identifiants d'essai du corpus ;
  - `basic.json` et la copie de travail du scénario (`basic/artifacts.lock.yaml`), qui les portent aussi ;
  - les dossiers des miroirs, les sorties des trois phases (0 identifiant, V2) et le store local (0 identifiant).
- **`/etc`** : revenu à l'origine. Le démon tourne sous un nouveau pid (571414).

**À relire avant toute poussée, en plus** : ce passage. DC1 prolonge le constat M2 : le netrc du démon part vers un miroir que seul le réglage du démon nomme. La décision sur le constat M2 reste ouverte.

**Aucune recommandation.**

## Témoin négatif de `gomod`, puis synthèse : cadrage et prédictions (01/12/2026, 12:51:39 UTC)

**Demande du propriétaire** : « continue », après la sixième passe. Lue comme :
- **Lancer le témoin négatif de `gomod`.** Dans le côte à côte des huit types, sa case dit « non lancé (N) ». Depuis, aucune ligne « Restent non lancés » ne le nomme. La phrase « Il ne reste plus aucun reste que la session puisse lancer seule » était donc fausse : dans les verdicts de la sixième passe, dans le message de `905d6736` et dans la mémoire de la session. C'est la même omission que `generic` (erratum du 01/12, 07:41:28 UTC). Le témoin se lance sans privilège, comme `generic`.
- **Écrire ensuite une synthèse datée**, après les verdicts et sans recommandation. Elle reprend la phrase du propriétaire citée dans la section test2 (récupération hors réseau, arbre complet, licences), type par type, à partir des dernières valeurs.

Ces deux points peuvent être refusés en un mot.

**Installations** : aucune. Les entrées de X3' (section test2) sont encore sur le poste, vérifiées avant ce cadrage :
- dans le store : `cyclonedx-gomod` 1.12.0, go 1.27.4, la source de Nix et la sortie `proxyVendor` ;
- dans `~/test2` (lecture seule) : le `.git` du clone et le SBOM `app` du propriétaire.

**Montage** : celui de X3' (`test2-temoins/test2-temoin2-sbom.sh`).
- Chaque essai part d'une copie neuve de la source de Nix, à laquelle est ajouté le `.git` du clone.
- Réglages : `-mod=mod`, `GOSUMDB=off`, `GOTOOLCHAIN=local`, caches de modules et de construction neufs, réseau coupé par `unshare -rn`.
- Deux réglages s'ajoutent : un `HOME` privé et `GOENV=off`. Aucun fichier de configuration de Go n'existe sur le poste ; ces réglages l'écartent quand même pour GN2, qui garde la valeur par défaut de `GOPROXY`.
- Seule change d'un essai à l'autre la source des modules.

**Essais** (script [`gomod-negatif.sh`](cdx-temoins/gomod-negatif.sh), journal `cdx-temoin-gomod-negatif-1`) :
- **GP**, contrôle positif : `GOPROXY=file://` sur la sortie `proxyVendor` de Nix, comme X3'. Il montre que le montage marche encore aujourd'hui.
- **GN1**, négatif : `GOPROXY=file://` sur un dossier vide.
- **GN2**, négatif : `GOPROXY` retiré. Go prend sa valeur par défaut, `https://proxy.golang.org,direct`, avec le réseau coupé.

**Prédictions** :
- **GP1** : code 0. Le SBOM a 368 composants, 361 licences, 367 empreintes, 2697 arêtes et 115 directes. Il est identique au SBOM `app` du propriétaire : 368 lignes sur 368 (nom@version, empreinte, licence) et 2697 arêtes sur 2697.
- **GP2** : `go.mod` et `go.sum` de la copie sont inchangés.
- **GN1** : code non nul, aucun SBOM écrit, 0 `.zip` dans le cache de modules. Le message nomme un module introuvable par le proxy (forme incertaine).
- **GN2** : code non nul, aucun SBOM écrit, 0 `.zip`. Le message est une erreur réseau (forme incertaine).
- **Si GN1 ou GN2 écrit un SBOM avec le code 0**, c'est une dégradation silencieuse, comme celles de `cyclonedx-npm`, `pnpm sbom` et `cyclonedx-ruby`. Elle sera consignée telle quelle.

**Pas mesuré par ce témoin** :
- `bin`, car il décrit un binaire déjà construit ;
- `mod -test`, qui échoue déjà hors réseau (section test2).

**Sur le poste après le témoin** : le script efface les caches extraits et les copies, après comptage. Les SBOM et les journaux restent dans `~/.cache/supply-chain-argo-l3/cdx-temoins/gomod-negatif/`.

**Aucune recommandation.**

## Témoin négatif de `gomod` : verdicts (01/12/2026, 12:53:35 UTC)

**Journal** : [cdx-temoin-gomod-negatif-1](resultats/cdx-temoin-gomod-negatif-1.log), de 12:51:50 à 12:52:24 UTC, code 0. Aucune installation, aucun privilège. Chaque essai part d'une copie au commit `8fcaa7cd`, sans fichier suivi modifié, et d'un cache de modules vide (0 fichier).

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| GP1 | code 0 ; 368 composants, 361 licences, 367 empreintes, 2697 arêtes, 115 directes ; 368 lignes sur 368 et 2697 arêtes sur 2697 identiques au SBOM `app` du propriétaire | exactement | tenu |
| GP2 | `go.mod` et `go.sum` inchangés | inchangés | tenu |
| GN1 | code non nul ; aucun SBOM ; 0 `.zip` ; le message nomme un module introuvable (forme incertaine) | code 1 ; aucun SBOM ; 0 `.zip` et 0 `.mod` ; le message dit seulement que `go list -deps -json ./cmd/traefik` a échoué (« exit status 1 ») | tenu, sauf la forme du message |
| GN2 | code non nul ; aucun SBOM ; 0 `.zip` ; une erreur réseau (forme incertaine) | `GOPROXY` effectif `https://proxy.golang.org,direct` ; code 1 ; aucun SBOM ; 0 `.zip` et 0 `.mod` ; le même message que GN1, mot pour mot, sans erreur réseau | tenu, sauf la forme du message |

**Ce que le témoin établit**, sur Traefik seulement :
- **Hors réseau, `cyclonedx-gomod app` dépend de la sortie de Nix.** Sans elle, il échoue avec le code 1 et n'écrit aucun SBOM. Avec elle, il écrit le même SBOM que le passage du propriétaire. Comme ceux de `cargo` et de `x-maven`, ce négatif échoue : il ne se dégrade pas en silence.
- **Le message ne dit pas la cause.** Il rapporte l'échec de `go list` sans la sortie d'erreur de go. Rien n'y distingue un proxy vide d'un réseau coupé.
- **Cache de modules** :
  - après chaque négatif : 0 `.zip`, 0 `.mod`, 1,1 Mo. Ce contenu n'est pas relevé, car le script efface le dossier ;
  - après GP : 443 `.zip`, 1847 `.mod`, 2,1 Go. Ces comptes portent sur tout le cache et ne sont pas ventilés : ils ne se comparent pas aux 410 `.zip` de la sortie de Nix.

**Corrections** :
- **Côte à côte des huit types** : la case « Témoin négatif » de `gomod` est annotée.
- **Verdicts de la sixième passe** : la phrase « Il ne reste plus aucun reste que la session puisse lancer seule » est annotée. Le message du commit `905d6736` la contient aussi ; il n'est pas réécrit.
- **Cases N jamais reprises comme restes.** La phrase ne valait que pour les listes « Restent non lancés ». Plusieurs cases N des sections témoins n'y ont jamais figuré, par exemple :
  - dans la section test2 : le contrôle de `go.sum` dans la FOD `proxyVendor` (non lu), un témoin d'altération pour yarn 4, un registre privé, le plugin yarn dans une dérivation ;
  - pour uv : un poste sans interpréteur.
  
  Elles ne sont pas lancées ici. La synthèse qui suit les range avec le reste du non mesuré. *(Lancées ensuite, sur « Lancer les cases N » ; voir « Cases N : verdicts ».)*

**Aucune recommandation.**

## Synthèse : remplacer Hermeto, arbre complet et licences (01/12/2026, 12:56:16 UTC)

**Question du propriétaire**, citée dans la section test2 : « vérifier effectivement si ça pourrait completement remplacer hermeto et au gagne au passe l'arbre de dépendances complet (dépendances directes et indirectes) et les licences ».

**Portée** :
- **Projet réel** : seuls `gomod` et yarn 4 sont mesurés sur un projet réel, Traefik `8fcaa7cd`. Les autres types le sont sur de petits scénarios d'intégration du corpus de Hermeto.
- **Valeurs** : chacune vient de la dernière correction de sa section. La colonne « Où » renvoie à la section et à ses journaux.
- **Pas de verdict** : faisable n'est pas adopté, et la synthèse ne tranche pas « complètement ». Les faits sont rangés par type ; la conclusion revient au propriétaire.
- **Hermeto, en face** : chaque SBOM attendu a 0 licence et 0 arête, pour les six scénarios comme pour les deux SBOM de Traefik. Sur Traefik, il liste 412 modules Go, quand `go.mod` en déclare 122 directs : les indirects y sont, sans arête (`test2-releve-2`).

**Deux arbres, à ne pas confondre** :
- **Arbre du langage** : celui qu'écrit le générateur CycloneDX de l'écosystème. Il tourne sur la sortie de Nix, mais hors de la dérivation, avec deux exceptions :
  - `x-maven` : le but CycloneDX tourne dans la dérivation qui télécharge, avec `mvnOffline = false` ;
  - npm : une vraie construction, à la deuxième passe.
- **Fermeture de Nix** : celle qu'écrit sbomnix 1.10.0, en `pkg:nix` et sans empreinte.
  - Sur Traefik : 1057 composants, 169 licences, 5675 arêtes. Les modules Go y sont un seul composant, sans version.
  - Sur `generic` : 0 licence.

**Par type** (« 1er télé. » : empreinte prise au premier téléchargement, par une passe `fakeHash`) :

| Type | Récupération par Nix, hors réseau | Contrôle à la récupération | Arbre : arêtes ; composants face à Hermeto | Licences | Témoin négatif | Où |
|---|---|---|---|---|---|---|
| `gomod` | `buildGoModule` avec `proxyVendor`. Le SBOM hors réseau est identique à celui du propriétaire (368/368, 2697/2697), dont `run.sh` prenait par défaut le cache de modules de Hermeto. Il faut le `.git` du projet à côté | empreinte globale, 1er télé. ; le contrôle de `go.sum` dans la FOD n'est pas lu *(mesuré ensuite, GS2 : refus ; ligne `/go.mod` altérée, GM : refus ; ligne retirée, GR : module vérifié auprès de sum.golang.org)* *(deuxième passe des bornes restantes : T1B, un contenu déjà altéré au premier relevé, sans ligne dans `go.sum` et sous `GOSUMDB=off`, passe go et Nix, **altération acceptée** ; GP, proxy par défaut, refus comme GS2)* *(troisième passe, 01/12/2026 : **altération acceptée** aussi sous `GONOSUMDB` (GN) et sous `GOPRIVATE` avec `GONOPROXY=none` (GV) ; base de sommes injoignable par un nom qui ne se résout pas (GD) ou une adresse qui ne répond pas (GT) : refus ; GPX, à travers un proxy de banc : proxy.golang.org et storage.googleapis.com)* | 2697 arêtes, 115 directes ; 366 modules liés, contre 410 téléchargés par Hermeto | 361/368, **détectées** (go-license-detector), pas déclarées | échec, code 1, aucun SBOM | test2 ; témoin négatif de `gomod` (`gomod-negatif-1`) |
| yarn 4 | `fetchYarnBerryDeps`. Le SBOM est identique à celui du propriétaire (C1), sur une copie de la sortie brute. *(Le registre de `.yarnrc.yml` est ignoré, YR ; un paquet seulement privé est demandé à registry.npmjs.org, YQ.)* | empreinte globale et 45 `missing-hashes`, 1er télé. ; aucun témoin d'altération *(lancé ensuite sur un petit projet fait à la main, YA2 et YA4 : refus)* | 1688 arêtes, 46 directes ; 661 contre 662 | 661/661, déclarées | le cache de Hermeto ne suffit pas : échec | test2 (`test2-releve-2`) |
| `cargo` | `importCargoLock`. Même SBOM, avec la config de Nix réécrite en absolu | checksum du verrou par crate ; 1 empreinte au 1er télé. (dépôt git) | `rustic`, la racine, en toutes cibles : 125 arêtes ; 89/92 avec `--target all`, 41/92 par défaut | `rustic` : 86/88, déclarées | échec | six témoins (`cargo-3`, `cargo-4`) |
| `npm` | `importNpmLock` ou `fetchNpmDeps`. SBOM hors réseau **pas** identique tel quel. Dans une vraie construction `importNpmLock`, `cyclonedx-npm` échoue (code 254) ; avec `--ignore-npm-errors`, code 0 et 0 empreinte. *(Sur un scénario sans dépendance hors registre, NY : code 0 sans cette option, 0 empreinte.)* | `importNpmLock` : `integrity` par paquet ; 1 empreinte au 1er télé. (git+ssh remplacé). `fetchNpmDeps` : empreinte globale, 1er télé. ; une `integrity` fausse passe la récupération, l'installation échoue | 118 arêtes ; 77/77 | 74/75, déclarées | échec ; avec `--ignore-npm-errors`, SBOM vide, code 0 | six témoins ; deuxième passe, N1 à C5 (`restes2-npm-1`) |
| `pnpm` | `fetchPnpmDeps`. Même SBOM, avec le store de pnpm extrait de la sortie | empreinte globale, 1er télé. | 11 arêtes ; 10/14 (`generic`, espace de travail, noms jsr) | 9/11 avec le store ; **0 sans**, code 0 | SBOM sans licence, sans erreur | six témoins (`pnpm-2`, `pnpm-3`) |
| `bundler` | bundix vers `gemset.nix`, une conversion, réseau ouvert ; `bundlerEnv` n'est pas construit. `cyclonedx-ruby` ne tourne pas hors réseau | bundix prend 53 empreintes au 1er télé. Les 52 des gems du registre sont égales au verrou (comparaison du témoin) ; le gem git n'a pas de checksum au verrou | **0 arête** ; 53/55 en ligne ; bundix 55/55 | 58/59, du registre, en ligne seulement | 0 gem, code 0, sans avertissement | six témoins (`bundler-5`) ; restes (`bundix-1`) |
| `pip` | **aucune** : nixpkgs n'a pas de lecteur de verrou Python | — | `requirements` : 0 arête, 11/12. `environment`, après une installation par pip en ligne : 11 arêtes | `requirements` : 0. `environment` : 11/12, dont 7 par classifieurs | `environment` sur un environnement vide : pip seul, code 0 | six témoins (`pip-1`) ; restes (`pipenv-1`) |
| `x-uv` | **aucune** | — | 3 arêtes ; 3/6 (`uv export`), 4/6 (`cdxgen`) | 0 | sans objet | restes (`uv-1`) |
| `x-maven` | `buildMavenPackage`. Le SBOM est écrit dans la dérivation qui télécharge ; avec `sandbox-fallback = true`, qu'elle ait tourné sans réseau n'est pas vérifié. Hors de Nix, sous `unshare -rn` et sans `-o`, le même SBOM est écrit, **octet pour octet** | empreinte globale (`mvnHash`), 1er télé. ; les plugins du projet tournent dans la FOD | 73 arêtes ; 40/636 (ni POM parents, ni plugins) | 39/39, déclarées | échec | six témoins (`maven-1`, `maven-2`) |
| yarn 1 | **échec** de `fetchYarnDeps` (entrée `./` du verrou) | — | `cdxgen` : 117 arêtes ; 57/59 | 0 hors réseau ; 58 en ligne, du registre (`FETCH_LICENSE`) | sans erreur ni licence | restes (`yarn1-1`, `yarn1-2`) |
| `generic` | `fetchurl` par artefact, avec la somme du verrou telle quelle. Aucun générateur de langage : la ligne est celle de sbomnix | somme du verrou, rien au 1er télé. | sbomnix : arêtes de la racine vers les fichiers ; 3/3 par l'URL, aucun PURL égal | sbomnix : 0. Une licence posée à la main n'arrive au SBOM que si le fichier n'a pas un nom d'archive (SM2 bis) | une somme fausse : échec (`hash mismatch`) | `generic` (`generic-1`) ; restes de `generic` |
| deb, rpm | non mesurés ici : essais du propriétaire, non terminés. D'après la décision « Oui, elles comptent », le remplaçant n'a pas à les porter ; « savoir générer les bons sbom » reste ouvert | — | — | — | — | décision « Oui, elles comptent » |

**Faits transverses** :
- **Dégradations silencieuses** : sans leur entrée, trois générateurs écrivent un SBOM appauvri ou vide avec le code 0 (`cyclonedx-npm` avec `--ignore-npm-errors`, `pnpm sbom` sans store, `cyclonedx-ruby` hors réseau). S'y ajoutent `cdxgen` hors réseau (0 licence) et `cyclonedx-py environment` sur un environnement vide. `cyclonedx-gomod`, `cargo-cyclonedx` et `cyclonedx-maven-plugin` échouent.
- **Empreintes de npm dans une vraie construction** : 0 empreinte au SBOM dans les deux voies, telles que les posent les crochets. Pour `fetchNpmDeps`, une étape SBOM qui efface la variable du crochet en retrouve 69 sur 70 ; pour `importNpmLock`, aucune étape de ce genre n'est mesurée. *(Mesuré ensuite, NS : 0 empreinte, la date n'est pas le seul obstacle ; voir « Cases N : verdicts ». Puis NY, sans dépendance hors registre : 0 empreinte aussi. `cyclonedx-npm` ne pose aucune référence de distribution pour un `resolved` en `file:`, lu ; voir « Bornes des cases N : verdicts ».)*
- **Grype 0.104.1** ne lit pas le CycloneDX 1.7, le défaut de `pnpm sbom`, `cyclonedx-npm` 7 et `cdxgen` 13. Régénérés en 1.6, ils sont lus.
- **Licences** : parmi les générateurs de langage, seul `cyclonedx-gomod` les détecte. Ailleurs, elles sont déclarées par les paquets, ou viennent du registre en ligne. Celles de sbomnix viennent du `meta` des dérivations.
- **Portée de l'arbre du langage** : il décrit le produit, pas tout ce qui est récupéré. Hermeto, lui, liste ce qu'il télécharge. *(Ajouté après relecture du conseiller.)*
  - `gomod` : `app` décrit ce qui est lié dans `cmd/traefik`, en linux/amd64 (366 modules). 44 modules téléchargés sont hors de `app`. `mod -test` échoue hors réseau : 492 modules ne sont dans aucun cache.
  - `cargo` : 41/92 avec la cible de l'hôte, 89/92 avec `--target all` ; les dépendances de développement sont écartées.
  - `x-maven` : 40/636, ni POM parents ni plugins.
- **Consommation par la 05 et la 06** : la 06 appelle Hermeto en `gomod` et `npm`. Qu'elle consomme une fermeture de Nix n'est pas mesuré.
- **Identifiants et miroirs** : six passes de restes, du 01/12, avec le constat M2. Elles ne sont pas reprises ici.

**Non mesuré** (relevé dans le texte, sans prétendre à l'exhaustivité) :
- **Revient au propriétaire** : deb et rpm ; la place dans la plateforme (tâche, porte, publication) ; la consommation par la 05 et la 06 ; `NIX_HASHED_MIRRORS` par l'environnement du démon ; la décision sur le constat M2.
- **Cases N jamais reprises comme restes**, sans privilège :
  - `gomod` : le contrôle de `go.sum` dans la FOD `proxyVendor` (une lecture) ;
  - yarn 4 : un témoin d'altération pour `yarn-berry-fetcher`, un registre privé, le plugin yarn dans une dérivation ;
  - npm : une étape SBOM pour `importNpmLock` ;
  - uv : un poste sans interpréteur.

  *(Les six sont lancés ensuite, sur « Lancer les cases N » ; voir « Cases N : verdicts ».)*

### Corrections après relecture du conseiller (01/12/2026, 12:59:59 UTC)

Elles sont faites en place dans la synthèse ci-dessus :
- **`gomod`** : « même SBOM qu'en ligne » devient l'identité mesurée, avec le SBOM du propriétaire, dont `run.sh` prenait par défaut le cache de modules de Hermeto. Même chose pour yarn 4 (C1).
- **npm** :
  - la vraie construction `importNpmLock` est ajoutée : `cyclonedx-npm` échoue (code 254) sans `--ignore-npm-errors` ;
  - la case « Témoin négatif » retrouve « échec » ;
  - les empreintes prises au premier téléchargement sont ajoutées.
- **`x-maven`** : la borne de l'erratum revient. Le SBOM est écrit dans la dérivation qui télécharge, et `sandbox-fallback` laisse son passage hors réseau non vérifié. C'est le passage sous `unshare -rn` qui l'établit (MV4 : même sha256).
- **`bundler`** : les 53 empreintes de bundix sont prises au premier téléchargement ; l'égalité avec le verrou est une comparaison du témoin. `bundlerEnv` n'a pas été construit.
- **`cargo`** : 125 arêtes et 86/88 sont ceux de `rustic`, la racine.
- **`generic`** : les cases d'arbre et de licences sont celles de sbomnix.
- **deb et rpm** : la décision « Oui, elles comptent » est reportée dans la ligne.
- **Hermeto** : « liste les dépendances directes et indirectes à plat » n'avait pas de journal. La phrase est remplacée par les comptes de `test2-releve-2` (412 modules, 122 directs).
- **Portée de l'arbre du langage** : le fait est ajouté.

**À relire avant toute poussée, en plus** : les trois sections ouvertes après la sixième passe (cadrage et verdicts du témoin négatif de `gomod`, et cette synthèse). Elles reprennent des passages de la section test2.

**Aucune recommandation.**

## Cases N : cadrage et prédictions (01/12/2026, 13:15:06 UTC)

**Demande du propriétaire** : « Lancer les cases N ». C'est sa réponse à la question « Faut-il lancer les cases N listées dans la synthèse, sans privilège ? ». Six essais, un script et un journal chacun :

| Essai | Case N | Script |
|---|---|---|
| GS | `gomod` : le contrôle de `go.sum` dans la FOD `proxyVendor` | [`n-gosum.sh`](cdx-temoins/n-gosum.sh), [`n-gosum.nix`](cdx-temoins/n-gosum.nix) |
| YA | yarn 4 : un témoin d'altération pour `yarn-berry-fetcher`, sur le verrou et sur `missing-hashes` | [`n-yarn.sh`](cdx-temoins/n-yarn.sh), [`n-yarn.nix`](cdx-temoins/n-yarn.nix) |
| YR | yarn 4 : un registre privé | idem |
| YP | yarn 4 : le plugin yarn de CycloneDX dans une dérivation | [`n-plugin.sh`](cdx-temoins/n-plugin.sh), [`n-plugin.nix`](cdx-temoins/n-plugin.nix) |
| NS | npm : une étape SBOM pour `importNpmLock` | [`n-npm.sh`](cdx-temoins/n-npm.sh), option `redater` de [`npm-construction.nix`](cdx-temoins/npm-construction.nix) |
| UV | uv : un poste sans interpréteur | [`n-uv.sh`](cdx-temoins/n-uv.sh) |

**Passages à sec, avant ce cadrage** (journaux `cdx-temoin-n-*-sec-1`, de 13:13:44 à 13:13:59 UTC) :
- **Rien à télécharger.** `nix build --dry-run` ne construit que les dérivations des essais : 1 pour GS1, 2 pour GS2 (la source au `go.sum` altéré, puis les modules), 1 pour YA, 1 pour YP, 1 pour chaque essai NS. Aucun outil n'est donc installé. uv et `cdxgen` sont ceux du témoin uv, déjà dans le store.
- **C0 de NS, mesuré à sec** : sans le paramètre `redater`, comme avec `redater = false`, la sortie est celle de N2 (`9dd2yvhw…`). L'ajout de l'option ne change donc pas la dérivation de la deuxième passe.

**Le piège des sorties fixes.** Le chemin d'une FOD ne dépend que de son nom et de son empreinte. Un verrou altéré, donné avec une empreinte dont la sortie est déjà valide, ne construit rien et « réussit ». nixpkgs le note pour `go.sum` (`go/module.nix`, l. 88). Donc :
- chaque essai altéré part d'une **empreinte fausse**. Un constructeur qui aboutit finit en « hash mismatch … got: » : c'est une **altération acceptée**. Un refus de l'outil finit en échec du constructeur, **sans « got: »** ;
- GS1, le positif de `gomod`, garde le `vendorHash` connu, sous un nom propre à l'essai, pour forcer la construction.

**Lu avant les prédictions** (nixpkgs `9de57ddb`, et le binaire de l'outil) :
- **`go/module.nix`** :
  - la FOD des modules lance `go mod download` en `proxyVendor` (l. 155 à 160), puis retire `sumdb` de la sortie (l. 181 et 182) ;
  - `GOPROXY` est une variable impure (l. 121 à 125). Rien n'y règle `GOSUMDB`, `GONOSUMDB` ni `GOINSECURE` ;
  - c'est donc go lui-même, à ses réglages par défaut, qui contrôle `go.sum` dans la FOD.
- **`fetch-yarn-berry-deps.nix`** :
  - le nom de la sortie est fixé à `offline` ;
  - la construction lance `yarn-berry-fetcher fetch $yarnLock $missingHashes` : l'outil reçoit le verrou et `missing-hashes`, dans le dossier du projet.
- **Le binaire `yarn-berry-fetcher` 1.3.2**, lu par `strings` :
  - une seule adresse de registre, `https://registry.npmjs.org/` ;
  - aucune chaîne `yarnrc` ;
  - « writing yarn.lock » et « writing missing-hashes.json » : la sortie copie le verrou. Cette lecture est à confirmer par YA1. La valeur de « got: » ne se compare donc qu'entre projets au même verrou.

**Montages** :
- **GS** :
  - la FOD des modules de X3' (test2), avec `GOPROXY=file://` sur la sortie `proxyVendor` déjà construite : elle ne télécharge rien ;
  - `go env` est relevé dans le journal de construction ;
  - GS2 change un caractère au milieu du `h1` d'un module dont le `.zip` est dans cette sortie : `cloud.google.com/go/auth`, ligne 16 de `go.sum`.
- **YA, YR** :
  - **borne** : le projet est fait à la main, avec deux paquets feuilles, ms 2.1.3 et picocolors 1.1.1. Leurs entrées sont copiées telles quelles du `yarn.lock` de Traefik, sous le même en-tête ;
  - **YA1** : le projet intact ;
  - **YA2** : un chiffre du checksum de picocolors est changé, après `10c0/` ;
  - **YA3** : le checksum de ms est retiré du verrou, et donné juste par `missing-hashes.json` ;
  - **YA4** : comme YA3, mais la valeur de `missing-hashes.json` est changée d'un chiffre ;
  - **YR** : YA1, avec un `.yarnrc.yml` dont `npmRegistryServer` vise un registre local sur 127.0.0.1:18450. Ce registre sert les deux tarballs, téléchargés du registre npm par `curl`. Il journalise chaque requête, sans authentification.
- **YP** :
  - une dérivation lance le plugin sur une copie de la sortie brute de la FOD yarn de test2 (661 zips), comme C1, sans crochet ni installation ;
  - **sondes** : ce poste a `sandbox-fallback = true`. Une construction réussie ne prouve donc pas le bac à sable. Avant le plugin, la construction écrit ses interfaces réseau, puis tente une connexion TCP vers un serveur du poste sur 127.0.0.1:18451 ;
  - **contrôle** : la même sonde est lancée depuis le poste, avec le même bash.
- **NS** :
  - **définition de l'étape** : dans la vraie construction `importNpmLock` de N2 (deuxième passe), la date du verrou caché est relevée, puis portée à l'heure de la construction plus 60 s, avant `npm ls` et `cyclonedx-npm` ;
  - c'est l'analogue, pour cette voie, du verrou caché plus récent de C5. L'écart de 60 s évite l'égalité à la seconde qui avait décidé C5. Toutes les dates sont relevées ;
  - c'est un **témoin de cause** : le rejet sur la date est-il le seul obstacle aux `integrity` dans cette voie ? Ce n'est pas une étape proposée pour l'usage ;
  - **NS1** est lancé sans `--ignore-npm-errors`, **NS2** avec.
- **UV** :
  - le `PATH` ne contient que le dossier `bin` de l'outil. `unshare` est appelé avant `env -i` : sinon, c'est lui que le `PATH` réduit ne trouverait pas ;
  - `UV_PYTHON_DOWNLOADS=never` interdit le téléchargement d'un interpréteur, qui serait une installation ;
  - réseau coupé, `HOME` et caches privés et neufs ;
  - **UP** : `uv python find` ; **UV5** : `uv export --frozen` ; **UV6** : `cdxgen -t python --no-install-deps`.

**Prédictions** :

*GS, `gomod`*
- **GS1** :
  - `go env` dans la FOD : `GOPROXY` = `file://` de l'ancienne sortie, `GOSUMDB` = `sum.golang.org`, `GONOSUMDB` et `GOINSECURE` vides. `GOFLAGS` : vide ou `-trimpath` (incertain) ;
  - code 0 ; narHash égal au `vendorHash` de X3' et à celui de l'ancienne sortie ; 410 `.zip`, 1501 `.mod`, sans `sumdb`.
- **GS2** : échec du constructeur, 0 « got: ». Le message de go : « verifying cloud.google.com/go/auth@… : checksum mismatch », avec les deux `h1`, puis « SECURITY ERROR ».

*YA, YR, yarn 4*
- **YA1** : le constructeur aboutit (« got: »). Construite à l'empreinte obtenue, la sortie contient 2 zips et une copie du verrou (forme exacte incertaine).
- **YA2** : échec du constructeur, 0 « got: » ; message de l'outil (forme incertaine).
- **YA3** : le constructeur aboutit (« got: »).
- **YA4** : échec du constructeur, 0 « got: ».
- **YR** :
  - le constructeur aboutit ;
  - **0 requête** au registre local, contre 1 requête du contrôle, lancée depuis le poste ;
  - « got: » égal à celui de YA1 (incertain : le `.yarnrc.yml` n'est pas copié dans la sortie si l'outil ne le lit pas).

*YP, plugin dans une dérivation*
- **Sondes** :
  - la construction ne voit que `lo` ; sa connexion échoue ;
  - le serveur reçoit une seule requête, celle du contrôle (`/sonde-hote`), et aucune `/sonde-construction` ;
  - **si la connexion aboutit**, le bac à sable ne s'applique pas, et cela sera consigné tel quel.
- **Plugin** : code 0 ; 661 zips avant et après ; 661 composants, 661 licences, 1688 arêtes, 46 directes ; **0 ligne** de différence avec le SBOM du propriétaire, comme C1.

*NS, npm*
- **NS1** :
  - le verrou caché est plus récent que tous les dossiers du projet, et aucun n'est de la même seconde ;
  - `npm ls` : code 1, 0 `integrity`. Le rejet vient du second motif relevé hors construction par NC2 : un lien vers le store, absent du verrou caché (« missing from lockfile », incertain) ;
  - `cyclonedx-npm` : code 254.
- **NS2** : `cyclonedx-npm` : code 0, 0 empreinte (incertain).
- **Si `npm ls` rend des `integrity`** (autour de 112) et `cyclonedx-npm` des empreintes (autour de 69), la date était le seul obstacle. Cela sera consigné tel quel.

*UV, uv*
- **UP** : code non nul, aucun interpréteur trouvé (forme incertaine) ; 0 interpréteur dans le `HOME`.
- **UV5** : code 0 ; SBOM identique à `uv-frozen-hors` du témoin uv (0 ligne, après normalisation).
- **UV6** : code 0 ; SBOM identique à `cdxgen-hors` (incertain : `cdxgen` peut chercher un interpréteur).

**Si une altération est acceptée** (GS2, YA2 ou YA4) : le constat porte sur un outil de nixpkgs, pas sur Hermeto. Il sera consigné dans les verdicts, ajouté à la liste à relire avant toute poussée, et le message de commit restera neutre, comme pour M2.

**Téléchargements** :
- GS ne télécharge rien, ni YP, NS ou UV ;
- YA et YR téléchargent les deux tarballs depuis registry.npmjs.org, une fois par essai qui aboutit, et `curl` les télécharge une fois pour le registre local.

**Sur le poste après la passe** :
- des sorties sans racine dans le store : celle de GS1 (environ 374 Mo, contenu égal à l'ancienne), la source au `go.sum` altéré, les sorties de YA1, YP et NS ;
- dans `~/.cache/supply-chain-argo-l3/cdx-temoins/` : les dossiers `n-gosum`, `n-yarn`, `n-plugin`, `n-npm` et `n-uv`.

**Aucune recommandation.**

## Cases N : verdicts (01/12/2026, 13:19:41 UTC)

**Journaux**, tous sans privilège, de 13:15:11 à 13:17:53 UTC :

| Essai | Journal | Note |
|---|---|---|
| GS | [cdx-temoin-n-gosum-1](resultats/cdx-temoin-n-gosum-1.log) | — |
| YA, YR | [cdx-temoin-n-yarn-2](resultats/cdx-temoin-n-yarn-2.log) | référence |
| YA, YR | [cdx-temoin-n-yarn-1](resultats/cdx-temoin-n-yarn-1.log) | **montage en échec**, gardé (voir plus bas) |
| YP | [cdx-temoin-n-plugin-1](resultats/cdx-temoin-n-plugin-1.log) | — |
| NS | [cdx-temoin-n-npm-1](resultats/cdx-temoin-n-npm-1.log) | — |
| NS, relecture | [cdx-temoin-n-npm-relecture-1](resultats/cdx-temoin-n-npm-relecture-1.log) et [-4](resultats/cdx-temoin-n-npm-relecture-4.log) | sans prédiction ; les relectures -2 et -3 sont gardées, leur regroupement des `resolved` est faux |
| UV | [cdx-temoin-n-uv-1](resultats/cdx-temoin-n-uv-1.log) | — |
| YA, YR, relecture | [cdx-temoin-n-yarn-relecture-1](resultats/cdx-temoin-n-yarn-relecture-1.log) | après la relecture du conseiller : lignes « Success: » et « Fail: » de l'outil |

**Montage yarn en échec** (`n-yarn-1`, 13:15:28 UTC) : les cinq essais, positif compris, ont échoué à l'analyse du verrou (« descriptor does not end with : followed by newline »). Le verrou fait à la main avait deux lignes vides entre deux entrées. Ce journal ne mesure donc rien. Le script est corrigé et annoté, puis relancé (`n-yarn-2`, 13:15:55 UTC). Le même journal comparait aussi deux « got: » absents comme égaux ; c'est corrigé.

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| GS1 | `go env` : `GOPROXY` en `file://` sur l'ancienne sortie, `GOSUMDB=sum.golang.org`, `GONOSUMDB` et `GOINSECURE` vides, `GOFLAGS` vide ou `-trimpath` ; code 0 ; narHash égal au `vendorHash` et à l'ancienne sortie ; 410 `.zip`, 1501 `.mod`, sans `sumdb` | exactement, avec `GOFLAGS=-trimpath` ; 410 `.info` | tenu |
| GS2 | échec du constructeur, 0 « got: » ; « checksum mismatch » avec les deux `h1`, puis « SECURITY ERROR » | exactement : « verifying cloud.google.com/go/auth@v0.24.1-… : checksum mismatch », `downloaded: h1:jW1ZLFy9oa5ai…`, `go.sum: h1:jW1ZLFy9oaBai…`, « SECURITY ERROR » | tenu |
| YA1 | le constructeur aboutit ; sortie : 2 zips et une copie du verrou (forme incertaine) | « got: » `sha256-U+xh1t6…` ; construite à cette empreinte : `cache/ms-npm-2.1.3-…-d924b57e73.zip`, `cache/picocolors-npm-1.1.1-…-e2e3e8170a.zip`, `yarn.lock` | tenu |
| YA2 | échec, 0 « got: » ; message incertain | échec, sans « got: » de Nix. L'outil nomme l'adresse refusée (« Fail: …/picocolors-1.1.1.tgz »), affiche sa propre ligne « got: » avec le checksum calculé, égal à celui d'origine, puis « Error: fetching all sources », « got wrong hash » | tenu |
| YA3 | le constructeur aboutit | « got: » `sha256-kdK5uSU…` | tenu |
| YA4 | échec, 0 « got: » | échec, sans « got: » de Nix ; « Fail: …/ms-2.1.3.tgz », checksum calculé égal à celui d'origine, même message que YA2 | tenu |
| YR | aboutit ; 0 requête au registre local, 1 du contrôle ; « got: » égal à YA1 (incertain) | exactement : « got: » égal à celui de YA1 ; le registre local n'a reçu que la requête du contrôle | tenu |
| YP, sondes | la construction ne voit que `lo` ; connexion refusée ; le serveur ne reçoit que `/sonde-hote` | `/sys/class/net` est **absent** dans la construction : les interfaces ne sont pas relevées ; connexion refusée (« Connection refused ») ; le serveur ne reçoit que `/sonde-hote`. Depuis le poste, la même sonde se connecte | tenu, sauf la liste des interfaces |
| YP, plugin | code 0 ; 661 zips avant et après ; 661 composants, 661 licences, 1688 arêtes, 46 directes ; 0 ligne de différence | code 0 ; 661, 661, 1688, 46 ; **0 ligne** ; mais **661 zips avant, 665 après** | tenu, sauf le compte de zips |
| NS1 | verrou caché plus récent que tous les dossiers, aucun de la même seconde ; `npm ls` : code 1, 0 `integrity`, « missing from lockfile » (incertain) ; `cyclonedx-npm` : code 254 | dates : exactement (6 dossiers, 0 plus récent, 0 de la même seconde) ; `npm ls` : code 1, mais **112 `integrity`**, et aucune ligne « missing from lockfile » ; `cyclonedx-npm` : code 254 | **démenti** sur les `integrity` et sur le motif ; tenu sur les codes |
| NS2 | `cyclonedx-npm` : code 0, 0 empreinte (incertain) | code 0 ; 0 empreinte, et 0 référence de distribution | tenu |
| UP | code non nul, aucun interpréteur ; 0 dans le `HOME` | code 2 : « No interpreter found for Python >=3.12 in virtual environments, managed installations, or search path » ; 0 | tenu |
| UV5 | code 0 ; 0 ligne face à `uv-frozen-hors` | exactement | tenu |
| UV6 | code 0 ; 0 ligne face à `cdxgen-hors` (incertain) | code 0 ; 6 lignes, **toutes des dates** : le texte daté de l'annotation et deux horodatages, que la normalisation ne retire pas | tenu, aux dates près |

**Écarts expliqués** :
- **YP, zips** : C1 passait déjà de 661 à 665 zips (`c1-cache-avant.txt`, `c1-cache-apres.txt`). La sortie de YP ne garde que les deux comptes ; les quatre noms viennent de C1 : des `patch:` que yarn fabrique sur place (fsevents, resolve deux fois, typescript). La prédiction n'avait pas relu ce fichier.
- **NS1, `npm ls`** : la relecture (`n-npm-relecture-1` et `-4`) donne la cause.
  - **Le verrou caché est accepté**, et `npm ls` sort en `ELSPROBLEMS` pour une autre raison. 3 paquets sont « invalid » : les trois dépendances hors registre du scénario. Le témoin en remplace deux (is-number par l'archive du scénario, is-positive par une source GitHub, `npm.nix`) ; `npm-without-deps`, une archive https, n'est pas remplacé. 2 sont « missing » : `ava` et `xo`, que le `package.json` de la source GitHub d'is-positive déclare en `devDependencies` (lu dans le store).
  - **Ses `resolved` pointent vers le store.** Avec le verrou caché accepté : 113 chemins `file:` relatifs vers le store, 5 `file:` hors du store, aucune adresse de registre. Avec le verrou caché rejeté (N2, deuxième passe) : 68 adresses registry.npmjs.org, 1 GitHub, 6 `file:` hors du store, 1 vers le store.
  - **0 référence de distribution** chez `cyclonedx-npm`, donc 0 empreinte, malgré 112 `integrity` dans `npm ls`. Le lien avec les `resolved` vers le store est **déduit**, non lu dans `cyclonedx-npm`. *(Lu ensuite dans `cyclonedx-npm` 7.0.1 ; voir « Bornes des cases N : verdicts ».)* Il est cohérent en nombre avec C1 : 69 références de distribution, pour 69 `resolved` en https dans N2.
- **UV6, alerte** : `cdxgen` signale « running as root ». C'est `unshare -rn`, qui fait de l'utilisateur root dans son espace de noms ; le journal de `cdxgen-hors` porte la même alerte.

**Ce que la passe établit**, sur ces essais seulement :
- **`gomod`** : dans la FOD `proxyVendor`, go contrôle lui-même `go.sum`. Une ligne altérée fait échouer la construction avant toute sortie, avec un message qui nomme le module et les deux `h1`. C'est mesuré avec `GOPROXY=file://` sur la sortie de Nix. Avec le proxy par défaut, c'est lu (même go, mêmes réglages), non mesuré. Un seul module est altéré, sur la ligne `h1` de son zip : une ligne `/go.mod` altérée et une ligne retirée ne sont pas essayées. *(Essayées ensuite, GM : refus ; GR : module vérifié auprès de sum.golang.org ; voir « Bornes des cases N : verdicts ».)*
- **yarn 4, altération** : `yarn-berry-fetcher` refuse un checksum faux d'un chiffre, qu'il vienne du verrou ou de `missing-hashes`. Il nomme l'adresse refusée (« Fail: ») et affiche le checksum qu'il a calculé. Les valeurs de `missing-hashes` restent prises au premier téléchargement, comme le relève test2.
- **yarn 4, registre privé** : l'outil ne consulte pas le registre que nomme `.yarnrc.yml` (0 requête). Son affichage montre les deux téléchargements depuis registry.npmjs.org (« Success: »), et il obtient la même sortie que sans `.yarnrc.yml`. Un paquet présent seulement sur un registre privé n'est pas essayé. *(Essayé ensuite, YQ : l'outil le demande à registry.npmjs.org, puis échoue ; voir « Bornes des cases N : verdicts ».)*
- **Plugin yarn dans une dérivation** : dans le bac à sable (connexion refusée vers le serveur du poste ; les interfaces ne sont pas relevées), il écrit le même SBOM que le passage du propriétaire, comme C1 hors de Nix.
- **npm, `importNpmLock`** : la date n'est pas le seul obstacle. Le verrou caché redaté est accepté, mais `npm ls` échoue sur les dépendances hors registre *(corrigé au cadrage des bornes des cases N ; il y avait « les paquets remplacés »)*. Ses `resolved` vers le store ne donnent à `cyclonedx-npm` aucune référence de distribution. C'est un témoin de cause, pas une étape proposée. Les « invalid » sont les trois dépendances hors registre du scénario (`file:`, `github:`, archive https) : un projet sans dépendance hors registre n'est pas essayé. *(Essayé ensuite, NY : code 0 et 0 empreinte, cause lue dans `cyclonedx-npm` ; voir « Bornes des cases N : verdicts ».)*
- **uv** : sans interpréteur visible, `uv export --frozen` écrit le même SBOM, et `cdxgen` aussi, aux dates près. Le cas sans `--frozen`, celui qui avait utilisé l'interpréteur dans le témoin uv, demande le réseau ; sans interpréteur, il n'est pas mesuré. *(Mesuré ensuite, UX : code 2, cache réduit à sa structure ; voir « Bornes des cases N : verdicts ».)*
- **Aucune altération acceptée.** *(Sur les essais de cette passe. Borné par la deuxième passe des bornes restantes : T1B, altération acceptée au premier relevé, voir ses verdicts.)*

**Bornes** : Nix 2.34.9 et nixpkgs `9de57ddb` ; go 1.27.4, un seul module altéré ; `yarn-berry-fetcher` 1.3.2, sur deux paquets feuilles d'un projet fait à la main ; un seul scénario npm, celui des témoins npm, avec `cyclonedx-npm` 7.0.1 ; uv 0.13.9 et `cdxgen` 13.7.0, sur `uv_e2e` ; un seul poste.

**Sur le poste** :
- **dans le store, sans racine** : la sortie de GS1 (contenu égal à l'ancienne), la source au `go.sum` altéré, la sortie de YA1, celle de YP, et celles de NS1 et NS2 ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum`, `n-yarn` (projets, registre local et ses deux tarballs), `n-plugin`, `n-npm` et `n-uv`.

### Corrections après relecture du conseiller (01/12/2026, 13:24:59 UTC)

Elles sont faites en place dans les verdicts ci-dessus :
- **YA2, YA4** : l'outil nomme l'adresse refusée et affiche sa propre ligne « got: » (le checksum calculé). C'est le « got: » de Nix, qui suit un constructeur abouti, qui manque. Le cadrage disait « sans « got: » » ; le compteur du script ne cherchait que le « got: » de Nix, au format `sha256-`. La phrase « ne nomme pas le paquet » venait d'une vue filtrée, elle est retirée. Le journal [cdx-temoin-n-yarn-relecture-1](resultats/cdx-temoin-n-yarn-relecture-1.log) relève ces lignes.
- **YR** : le téléchargement depuis registry.npmjs.org est observé dans l'affichage de l'outil, et non plus déduit.
- **YP** : les interfaces ne sont pas relevées, puisque `/sys/class/net` est absent ; la preuve du bac à sable est la connexion refusée. Les quatre noms de zips viennent de C1, pas de YP.
- **NS** :
  - `npm-without-deps` n'est pas remplacé par le témoin. La borne devient « dépendances hors registre », ici et dans les deux annotations ;
  - `ava` et `xo` sont lus dans le `package.json` de la source du store ;
  - le lien entre les `resolved` vers le store et l'absence de référence de distribution est écrit comme déduit.
- **Bornes ajoutées** : GS (un module, sa ligne de zip) ; UV (sans `--frozen`, toujours N, et l'annotation de la ligne d'origine le dit) ; la ligne yarn 4 de la synthèse (petit projet fait à la main) ; une ligne « Bornes ».
- **Ports** 18450 et 18451 : plus rien n'y écoute (vérifié après la passe).

**À relire avant toute poussée, en plus** : ce passage et son cadrage. Ils reprennent des chemins et des passages de la section test2.

**Aucune recommandation.**

## Bornes des cases N : cadrage et prédictions (01/12/2026, 13:55:03 UTC)

**Lecture de la demande** : « continue », après la clôture des cases N. Comme pour le premier « continue », c'est lu comme : mesurer, sans privilège, les bornes que les verdicts des cases N laissent ouvertes. Rien d'autre n'est repris ; ce qui revient au propriétaire reste à lui.

**Bornes reprises**, chacune avec un script et un journal :

| Essai | Borne laissée par | Script |
|---|---|---|
| GM | GS : une ligne `/go.mod` altérée | [`n-gosum2.sh`](cdx-temoins/n-gosum2.sh), option `releverSumdb` de [`n-gosum.nix`](cdx-temoins/n-gosum.nix) |
| GR | GS : une ligne retirée | idem |
| YQ | YR : un paquet présent seulement sur un registre privé | [`n-yarn-prive.sh`](cdx-temoins/n-yarn-prive.sh) |
| NY | NS : un projet sans dépendance hors registre | [`n-npm-registre.sh`](cdx-temoins/n-npm-registre.sh) |
| UX | UV : `uv export` sans `--frozen`, sans interpréteur | [`n-uv2.sh`](cdx-temoins/n-uv2.sh) |

**Non lancé : GS avec le proxy par défaut.** Il retéléchargerait environ 374 Mo de modules pour un essai peu discriminant : le contrôle de `go.sum` est dans `modfetch` (`checkModSum`, lu ci-dessous), quelle que soit la source des modules. Ce cas reste lu, non mesuré.

**Reste d'une correction** : dans « Ce que la passe établit » des cases N, la phrase npm disait encore « échoue sur les paquets remplacés ». La correction `d02c8b6e` l'avait faite ailleurs, pas là. Elle est faite en place : « dépendances hors registre ».

**Passages à sec** (journaux `cdx-temoin-n-gosum2-sec-1`, `n-yarn-prive-sec-1`, `n-npm-registre-sec-1` et `n-uv2-sec-1`, de 13:50:57 à 13:52:50 UTC) :
- **C0 de `gomod`** : avec `releverSumdb` à sa valeur par défaut, les dérivations de GS1 et GS2 sont celles du journal `n-gosum-1`.
- **Module choisi** : le premier de `go.sum` à version publiée dont le `.zip` et le `.mod` sont dans la sortie `proxyVendor`, `cloud.google.com/go/auth/oauth2adapt@v0.3.1` :
  - GM : ligne 19, le `h1` de `/go.mod` est changé d'un caractère ;
  - GR : ligne 18, le `h1` du zip, est retirée.
- **YQ** : le nom `@prive-inexistant/feuille` rend 404 sur registry.npmjs.org (une requête GET du mode sec). Une seule dérivation à construire.
- **NY** :
  - le verrou : 72 paquets, 72 `integrity` (71 en sha1, 1 en sha512), 71 `resolved` sur registry.yarnpkg.com et 1 sur registry.npmjs.org, aucun lien *(corrigé par les bornes restantes, journal `n-bornes2-relecture-2` : ce compte, comme celui de `n-bornes-relecture-2`, ne lisait que la première empreinte de chaque champ. Comptés empreinte par empreinte, les 66 nom@version portent tous une sha512, et 65 portent aussi une sha1)* ;
  - aucun espace de travail. `foo`, `bar`, `baz` et `spam-packages/spam` ont un `package.json`, mais ne sont ni dans celui du projet, ni dans le verrou. Le relevé de dates les compte quand même : 5 dossiers, racine comprise ;
  - le SBOM attendu de Hermeto : 67 composants, 0 licence, 0 arête ;
  - 48 dérivations à construire, dont 46 archives, et 20 archives prises au cache binaire de NixOS (93,3 Kio).
- **UX** : uv 0.13.9 ; le dossier `bin` ne contient que `uv` et `uvx` ; `requires-python = ">=3.12"`.

**Lu avant les prédictions** (go 1.27.4, sources du store) :
- `modload/init.go`, l. 1574 à 1578 : `mod download` tourne en `-mod=mod`.
- `modfetch/fetch.go`, `checkModSum` (l. 863 et suivantes) :
  - une ligne présente et différente : `haveModSumLocked` arrête go par « checksum mismatch » ;
  - une ligne absente : si `useSumDB` le permet, go consulte la base de sommes (`checkSumDB`), puis ajoute la somme en mémoire. `mod download` sans argument ne l'écrit pas dans `go.sum` (`modcmd/download.go`, l. 224 à 238 et 351) ;
  - `GOSUMDB=sum.golang.org` et `GONOSUMDB` vide, relevés par GS1 : la consultation a lieu.
- `modfetch/sumdb.go`, l. 180 à 225 : go demande d'abord `<proxy>/sumdb/sum.golang.org/supported`. L'ancienne sortie n'a plus de `sumdb`, donc go passe en direct sur sum.golang.org. **GR contacte sum.golang.org depuis la FOD.**
- `go/module.nix`, l. 184 : l'installation efface `cache/download/sumdb`. Avec `releverSumdb`, la construction écrit, avant, les fichiers de ce cache et de `pkg/sumdb` (lignes « gs-sumdb: »).

**Le discriminant change pour GR.** Une ligne retirée n'est pas une somme fausse : la base de sommes peut la remplacer. Trois issues sont fixées avant de lancer :
- **(a)** le constructeur aboutit, « got: » égal au `vendorHash`, et des fichiers de la base de sommes sont relevés : go a vérifié le module ailleurs que dans `go.sum` ;
- **(b)** échec sur la consultation de la base de sommes ;
- **(c)** le constructeur aboutit sans aucun fichier de la base de sommes : le module serait accepté sans contrôle. Seule (c) serait traitée comme une altération acceptée (verdicts, liste avant poussée, message de commit neutre).

**Montages** :
- **GM, GR** : ceux de GS, empreinte fausse. GR ajoute `releverSumdb`.
- **YQ** :
  - YA1, plus `@prive-inexistant/feuille` 1.0.0. `.yarnrc.yml` rattache la portée à un registre local sur 127.0.0.1:18450 (`npmScopes`) ;
  - ce registre sert une archive faite ici et journalise chaque requête ; un contrôle depuis le poste précède l'essai ;
  - **borne** : le checksum de ce paquet dans le verrou est une valeur de remplissage (128 zéros), yarn n'ayant pas tourné. Il n'est lu que si l'outil télécharge le paquet ; c'est alors le journal du registre local qui dit d'où vient l'archive ;
  - **preuve que le montage tient** : ms et picocolors sont les entrées de YA1, sous le même en-tête. Une ligne « Fail: » qui nomme registry.npmjs.org, et des « Success: » pour ms et picocolors, montrent que l'outil a lu le verrou.
- **NY** : la vraie construction `importNpmLock` des cases NS, sur ce scénario, sans remplacement. Quatre essais : NY1 sans redatage, NY2 avec, et chacun avec `--ignore-npm-errors` (NY1i, NY2i). L'étalon est le verrou : 72 `integrity`.
- **UX** : le montage d'UV. UX1 est hors réseau (`unshare -rn`), UX2 en ligne. Le contrôle avec interpréteur existe déjà : UV1 hors réseau, UV2 en ligne.

**Prédictions** :

*GM, GR, `gomod`*
- **GM** : échec du constructeur, sans « got: » de Nix. « verifying cloud.google.com/go/auth/oauth2adapt@v0.3.1/go.mod: checksum mismatch », avec `downloaded: h1:B1nM4FJDxoDq…` et `go.sum: h1:B1nM4FJDxoBq…`, puis « SECURITY ERROR ».
- **GR** : issue (a). Le constructeur aboutit ; « got: » égal au `vendorHash` (`sha256-s0dd…`) ; des fichiers dans `cache/download/sumdb`, dont une recherche (`lookup`) pour `oauth2adapt@v0.3.1`, et dans `pkg/sumdb`.

*YQ, yarn 4*
- Échec du constructeur, sans « got: » de Nix.
- L'outil demande l'archive à registry.npmjs.org : une ligne « Fail: » qui nomme `https://registry.npmjs.org/@prive-inexistant/feuille/-/feuille-1.0.0.tgz` (forme exacte incertaine). Des « Success: » pour ms et picocolors (incertain : l'outil peut s'arrêter avant).
- 0 requête au registre local pendant l'essai ; 1 en tout, celle du contrôle.

*NY, npm, `importNpmLock`*
- **NY1** :
  - le verrou caché est rejeté comme dans N2 (« out of date, updated: node_modules ») : le crochet est le même ;
  - `npm ls` : code 0, puisqu'il n'y a aucune dépendance hors registre ; 0 `integrity`. Ses `resolved` sont les adresses du verrou du projet : 71 registry.yarnpkg.com et 1 registry.npmjs.org (incertain) ;
  - `cyclonedx-npm` : code 0 ; des références de distribution vers ces adresses (autour de 72), **sans empreinte**.
- **NY1i** : comme NY1.
- **NY2** :
  - le verrou caché redaté est accepté : `npm ls`, code 0, 72 `integrity`. Ses `resolved` vont vers le store ;
  - `cyclonedx-npm` : code 0, **0 référence de distribution**, donc 0 empreinte. Cela confirmerait le lien déduit en NS, cette fois sans `ELSPROBLEMS`.
- **NY2i** : comme NY2.
- **Face à Hermeto** : mêmes nom@version, à la racine près (incertain).
- **Si NY2 rend des références de distribution avec empreinte**, le lien déduit en NS est démenti. Cela sera consigné tel quel.

*UX, uv*
- **UX1** : code 2, « No interpreter found for Python >=3.12 … », comme UP ; 0 fichier dans le cache d'uv ; aucun SBOM ; verrou inchangé.
- **UX2** : même chose (incertain : uv peut joindre l'index avant de chercher l'interpréteur, puis échouer sur les métadonnées du sdist `packaging`, comme UV1).

**Téléchargements** :
- GM : rien ;
- GR : des requêtes à sum.golang.org depuis la FOD (recherche et tuiles) ;
- YQ : ms et picocolors depuis registry.npmjs.org, et la requête de l'outil pour le paquet inventé ;
- NY : 46 archives depuis registry.yarnpkg.com et registry.npmjs.org, et 20 depuis le cache binaire de NixOS ;
- UX2 : peut-être l'index de PyPI.

**Sur le poste après la passe** :
- **dans le store, sans racine** : les deux sources au `go.sum` changé, les archives de NY et les quatre sorties de NY. GM, GR et YQ, à empreinte fausse, ne laissent pas de sortie *(faux pour GR, corrigé par les bornes restantes, R1 du journal `n-bornes2-relecture-1` : Nix enregistre le résultat d'une sortie fixe dont l'empreinte ne concorde pas sous le chemin de son vrai hash. GR laisse une copie valide d'environ 358 Mo sous le `vendorHash`, et une copie invalide sous l'empreinte fausse. GM et YQ échouent dans le constructeur et ne laissent rien)* ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum2`, `n-yarn-prive`, `n-npm-registre` et `n-uv2`.

**Aucune recommandation.**

## Bornes des cases N : verdicts (01/12/2026, 13:59:16 UTC)

**Journaux**, tous sans privilège, de 13:55:07 à 13:57:19 UTC (cadrage commité à 13:55:03 UTC, `ff3db118`) :

| Essai | Journal | Note |
|---|---|---|
| GM, GR | [cdx-temoin-n-gosum2-1](resultats/cdx-temoin-n-gosum2-1.log) | — |
| YQ | [cdx-temoin-n-yarn-prive-1](resultats/cdx-temoin-n-yarn-prive-1.log) | son filtre cherchait « Fail: » ; l'outil écrit « Failed to fetch » (voir la relecture) |
| NY | [cdx-temoin-n-npm-registre-1](resultats/cdx-temoin-n-npm-registre-1.log) | — |
| UX | [cdx-temoin-n-uv2-1](resultats/cdx-temoin-n-uv2-1.log) | — |
| YQ, NY, UX, relecture | [cdx-temoin-n-bornes-relecture-1](resultats/cdx-temoin-n-bornes-relecture-1.log) et [-2](resultats/cdx-temoin-n-bornes-relecture-2.log) | sans prédiction, en lecture seule ; -2 ajoute l'étalon du verrou de NY en nom@version distincts |

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| GM | échec, sans « got: » de Nix ; « verifying …/oauth2adapt@v0.3.1/go.mod: checksum mismatch », les deux `h1`, « SECURITY ERROR » | exactement : `downloaded: h1:B1nM4FJDxoDq…`, `go.sum: h1:B1nM4FJDxoBq…` | tenu |
| GR | issue (a) : le constructeur aboutit, « got: » égal au `vendorHash`, des fichiers dans `cache/download/sumdb`, dont une recherche pour `oauth2adapt@v0.3.1`, et dans `pkg/sumdb` | exactement : « got: » `sha256-s0dd…`, égal au `vendorHash` ; 7 fichiers dans `cache/download/sumdb` (la recherche `lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1` et 6 tuiles), 1 dans `pkg/sumdb` (`latest`) | tenu |
| YQ | échec, sans « got: » de Nix ; une ligne « Fail: » qui nomme l'adresse sur registry.npmjs.org (forme incertaine) ; « Success: » pour ms et picocolors (incertain) ; 0 requête au registre local pendant l'essai, 1 en tout | échec, sans « got: » de Nix ; « Success: » pour ms et picocolors ; **5 tentatives** sur `https://registry.npmjs.org/@prive-inexistant/feuille/-/feuille-1.0.0.tgz` (« Failed to fetch (on try 0/5) » à « 4/5 »), puis « non-successful HTTP response: 404 Not Found » ; 0 requête au registre local pendant l'essai, 1 en tout, celle du contrôle | tenu, à la forme du message près |
| NY1 | verrou caché rejeté comme dans N2 ; `npm ls` : code 0, 0 `integrity`, `resolved` vers les registres du verrou ; `cyclonedx-npm` : code 0, autour de 72 références de distribution, sans empreinte | verrou caché **accepté** : aucune ligne de rejet, aucun dossier plus récent, un de la même seconde. `npm ls` : code 0 ; 110 objets avec `integrity`, soit 66 nom@version distincts, autant que dans le verrou ; 110 `resolved`, **tous vers le store**. `cyclonedx-npm` : code 0, **0 référence de distribution**, 0 empreinte | **démenti** sur le rejet, les `integrity`, les `resolved` et les références ; tenu sur les codes et sur 0 empreinte |
| NY1i | comme NY1 | comme NY1 mesuré | tenu, au sens « même résultat que NY1 » |
| NY2 | verrou caché accepté ; `npm ls` : code 0, 72 `integrity`, `resolved` vers le store ; `cyclonedx-npm` : code 0, 0 référence de distribution, 0 empreinte | comme prédit, sauf le compte : 110 objets avec `integrity` dans l'arbre de `npm ls`, soit 66 nom@version distincts. Le verrou compte 72 entrées et 66 nom@version distincts : la prédiction comptait les entrées | tenu, au compte près |
| NY2i | comme NY2 | comme NY2 | tenu |
| NY, face à Hermeto | mêmes nom@version, à la racine près (incertain) | 67 contre 67, racine comprise, 0 écart. Le SBOM de `cyclonedx-npm` a aussi 63 licences sur 63 composants, et 110 arêtes, dont 4 directes | tenu |
| UX1 | code 2, « No interpreter found for Python >=3.12 … » ; 0 fichier dans le cache d'uv ; aucun SBOM ; verrou inchangé | code 2, « No interpreter found for Python >=3.12 in managed installations or search path », avec l'indication que les téléchargements de Python sont réglés sur `never` ; **5 fichiers** dans le cache ; aucun SBOM ; verrou inchangé | tenu, sauf le compte du cache |
| UX2 | même chose (incertain) | identique à UX1, cache compris | tenu |

**Écarts expliqués** :
- **NY1, verrou caché** : dans N2, sur le scénario des témoins npm, le rejet disait « out of date, updated: node_modules ». Ici, aucune ligne de rejet. La cause de cette différence n'est pas lue. Ce scénario n'a ni lien, ni espace de travail, ni dépendance hors registre.
- **NY, `cyclonedx-npm`**, lu dans sa version 7.0.1 (`builders.js`, l. 355 à 368, et `_helpers.js`, l. 107, relevés par la relecture) :
  - un `resolved` en `file:` ne donne **aucune** référence de distribution (`npmResolvedIgnoreMatcher`, `/^(?:ignore|file):/i`) ;
  - dans `builders.js`, l'empreinte tirée de l'`integrity` n'est posée que sur cette référence. Le reste du code de l'outil n'est pas lu.
  - Avec des `resolved` vers le store, le SBOM n'a donc aucune empreinte, `integrity` ou pas. Le lien que NS donnait comme **déduit** est désormais **lu**.
- **YQ, message** : l'outil écrit « Failed to fetch (on try n/5) », et non « Fail: ». Le filtre du journal ne l'a pas vu ; la relecture le relève. Le journal brut de Nix répète chaque ligne : 10 lignes pour 5 tentatives, toutes sur la même adresse.
- **UX, cache** : les 5 fichiers sont la structure du cache d'uv (`CACHEDIR.TAG`, `.gitignore`, `.lock`, `sdists-v11/.git` et `sdists-v11/.gitignore`). Aucun contenu téléchargé.

**Ce que la passe établit**, sur ces essais seulement :
- **`gomod`** :
  - dans la FOD `proxyVendor`, go refuse une ligne `/go.mod` altérée, comme la ligne du zip (GS2) ;
  - une ligne **retirée** n'est pas refusée. go vérifie alors le module auprès de sum.golang.org, depuis la FOD, et la sortie est celle du `vendorHash`.
  - **Lu, non établi par la passe** : `useSumDB` (`modfetch/sumdb.go`, l. 66) n'autorise cette vérification que si `GOSUMDB` n'est pas `off` et que le module ne correspond pas à `GONOSUMDB`, qui prend `GOPRIVATE` par défaut (`cfg/cfg.go`, l. 483). nixpkgs ne règle aucune de ces variables (`go/module.nix`, lu aux cases N). La vérification demande aussi l'accès réseau de la FOD.
- **yarn 4, paquet seulement privé** :
  - `yarn-berry-fetcher` demande le paquet à registry.npmjs.org, cinq fois, puis échoue (404) ;
  - le registre que `.yarnrc.yml` rattache à la portée (`npmScopes`) n'est pas consulté ;
  - l'adresse demandée contient le nom et la version du paquet privé : ils partent vers le registre public. Dans cette passe, le nom inventé y est aussi parti par les deux requêtes GET de contrôle, en mode sec puis en mode lancer.
- **npm, `importNpmLock`, sans dépendance hors registre** :
  - les quatre constructions passent (code 0), et le verrou caché est accepté même sans redatage ;
  - `npm ls` rend l'`integrity` de chaque nom@version du verrou ; le SBOM en garde **0**, par la règle `file:` de `cyclonedx-npm`.
  - Dans cette voie, les empreintes manquent dans les deux branches mesurées. Verrou caché rejeté : des références de distribution sans `integrity` (N2, C1). Verrou caché accepté : des `integrity` sans référence de distribution (NS, NY). Licences et arêtes sont là, et les nom@version sont ceux de Hermeto.
- **uv** : sans `--frozen` et sans interpréteur, `uv export` échoue (code 2), hors réseau comme en ligne. Son cache n'a que sa structure ; le réseau n'est pas observé. Sans interpréteur, seul `--frozen` écrit un SBOM (UV5).
- **Aucune altération acceptée.** *(Sur les essais de cette passe. Borné par la deuxième passe des bornes restantes : T1B, altération acceptée au premier relevé, voir ses verdicts.)*

**Bornes** :
- go 1.27.4 : un seul module, `oauth2adapt` v0.3.1, avec `GOPROXY=file://` ;
- `yarn-berry-fetcher` 1.3.2 : un projet fait à la main, une portée inventée, un checksum de remplissage ;
- npm : un seul scénario du corpus, avec `cyclonedx-npm` 7.0.1 ;
- uv 0.13.9 : `uv_e2e` ;
- un seul poste.

**Restent non mesurés**, relevés dans cette passe et sans prétendre à l'exhaustivité :
- `gomod` :
  - le proxy par défaut : lu, non lancé (environ 374 Mo) ;
  - une ligne retirée quand sum.golang.org est injoignable depuis la FOD (issue b) ;
  - `GONOSUMDB`, `GOPRIVATE` ou `GOSUMDB=off` posés : d'après `useSumDB`, plus de vérification pour une ligne retirée (issue c). C'est lu, non mesuré.
- yarn 4 : un paquet privé sans portée, sous un `npmRegistryServer` global (YR montre seulement que ce réglage est ignoré pour des paquets publics) ; un vrai checksum pour le paquet privé.
- npm : `fetchNpmDeps` sur ce scénario.

Ce qui revient au propriétaire ne change pas : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06, `NIX_HASHED_MIRRORS` par l'environnement du démon, la décision sur le constat M2.

**Sur le poste** :
- **dans le store, sans racine** : les deux sources au `go.sum` changé, les archives de NY et ses quatre sorties *(et, relevé par les bornes restantes, les deux copies de GR : une valide sous le `vendorHash`, une invalide sous l'empreinte fausse, environ 358 Mo chacune)* ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum2`, `n-yarn-prive` (projet, registre local et archive), `n-npm-registre` et `n-uv2` ;
- le port 18450 n'écoute plus après YQ (relevé par le journal).

### Corrections après relecture du conseiller (01/12/2026, 14:02:58 UTC)

Elles sont faites en place :
- **Deuxième passe, deux phrases bornées par NY1** :
  - « pour `importNpmLock`, c'est un rejet sur la date » ne vaut que pour le scénario des témoins npm ;
  - la cause donnée pour N2 (le crochet qui travaille encore dans `node_modules`) n'est pas confirmée hors de ce scénario. NY a le même crochet, et aucun rejet.
- **npm, « par construction »** : la phrase écrasait deux branches. Elle les sépare : verrou caché rejeté, des références sans `integrity` (N2, C1) ; verrou caché accepté, des `integrity` sans référence (NS, NY).
- **Plage d'heures** : elle finit à 13:57:19 UTC, avec la relecture -2, lancée après les autres, et non à 13:57:04. Le message du commit `dddfb4b8` porte l'ancienne plage.
- **NY2** : « exactement » devient « tenu, au compte près ». La prédiction comptait les 72 entrées du verrou ; la mesure rend 66 nom@version distincts, comme le verrou.
- **`useSumDB`** : lu en entier (`sumdb.go`, l. 66, et `cfg.go`, l. 483). Ce qu'il dit de `GOSUMDB`, `GONOSUMDB` et `GOPRIVATE` est marqué comme lu, non établi par la passe, et la borne restante le reprend.
- **Formulations** :
  - la règle de l'empreinte est bornée à `builders.js` ;
  - pour UX, le cache n'a que sa structure : le réseau n'est pas observé, et « rien de téléchargé » est retiré ;
  - pour YQ, le nom inventé est aussi parti vers registry.npmjs.org par les deux requêtes GET de contrôle.

**À relire avant toute poussée, en plus** : ce passage et son cadrage. Ils reprennent des chemins de test2 et décrivent le comportement de `yarn-berry-fetcher` face à un paquet privé : son nom et sa version partent vers le registre public. Ce constat est de la même famille que ceux soumis à la décision du propriétaire sur ce qui est public ou privé.

**Aucune recommandation.**

## Bornes restantes : cadrage et prédictions (01/12/2026, 14:29:35 UTC)

**Lecture de la demande** : « continue », après la clôture des bornes des cases N. Comme les deux fois précédentes, c'est lu comme : mesurer, sans privilège, la liste « Restent non mesurés » de ces verdicts, et rien d'autre. Ce qui revient au propriétaire reste à lui.

**Bornes reprises** :

| Essai | Borne | Script |
|---|---|---|
| GB | `gomod` : ligne retirée, base de sommes injoignable (issue b) | [`n-gosum3.sh`](cdx-temoins/n-gosum3.sh), options `envSup` et `proxyAlt` de [`n-gosum.nix`](cdx-temoins/n-gosum.nix) |
| GC1, GC2, GC3 | `gomod` : ligne retirée sous `GOSUMDB=off`, `GONOSUMDB`, `GOPRIVATE` (issue c) | idem |
| GA, GAS | `gomod` : ajoutés pour l'issue (c), un contenu de module altéré (voir le critère) | idem |
| YU | yarn 4 : paquet privé sans portée, sous un `npmRegistryServer` global | [`n-yarn-sansportee.sh`](cdx-temoins/n-yarn-sansportee.sh) |
| NF | npm : `fetchNpmDeps` sur le scénario de NY | [`n-npm-fetch2.sh`](cdx-temoins/n-npm-fetch2.sh) |

**Toujours non lancé : GS avec le proxy par défaut**, pour la même raison qu'aux bornes des cases N (environ 374 Mo, contrôle de `go.sum` dans `modfetch` quelle que soit la source).

**Le vrai checksum du paquet privé de yarn reste lu, non mesuré.**
- `main.rs`, l. 376 : une seule forme d'adresse, `https://registry.npmjs.org/{}/-/{}-{}.tgz`.
- `cache/fetch.rs`, l. 133 à 137 : l'empreinte est comparée après le téléchargement.
- Le checksum n'est donc lu que sur ce que sert registry.npmjs.org, ici un 404. Il reste sur la liste ouverte.

**Lu avant les prédictions** (go 1.27.4, sources du store) :
- `cfg/cfg.go`, l. 481 à 483 : `GONOPROXY` et `GONOSUMDB` prennent `GOPRIVATE` par défaut. Avec `GOPRIVATE` seul, le module quitterait le proxy `file://` pour un accès direct depuis la FOD. GC3 pose donc `GONOPROXY=none`, la forme que donne l'aide de go (`alldocs.go`, l. 3340 à 3345) pour un proxy qui sert des modules privés.
- `modfetch/sumdb.go`, `dbDial` et `initBase` : une adresse donnée dans `GOSUMDB` (« nom URL ») sert de base tout de suite, sans la sonde `<proxy>/sumdb/…/supported`. **GB ne suit donc pas le chemin de GR** : c'est une borne de l'essai.
- `web/http.go`, `get`, et `web/api.go`, l. 29 à 31 : `GetBytes` est en `DefaultSecurity`, qui accepte `http://` quand l'adresse le dit. GB vise un port fermé de 127.0.0.1, contrôlé juste avant.
- `modfetch/fetch.go`, `checkSumDB`, l. 966 à 978 : une erreur de consultation donne « verifying … : <erreur> » ; un désaccord, « verifying … : checksum mismatch », avec `downloaded:` et le nom de la base.
- `modfetch/proxy.go`, `TryProxies`, et `web/http.go`, `getFile` : un fichier absent d'un proxy `file://` rend 404, donc « n'existe pas ». Avec « , », go passe alors au proxy suivant.
- `go/module.nix`, l. 121 à 125 : `GOPROXY` est dans `impureEnvVars`, pas `GOSUMDB`, `GONOSUMDB` ni `GOPRIVATE`. Ces trois-là n'entrent dans la FOD que par la recette (`env`, crochets). *(Borné après relecture du conseiller : d'après `impureEnvVars` seulement ; `GOENV` et le `go.env` de `GOROOT` ne sont pas lus.)*

**Critère de l'issue (c), fixé avant de lancer.**
- Le cadrage `ff3db118` disait que (c) « serait traitée comme une altération acceptée ». Sous `GOSUMDB=off`, `GONOSUMDB` ou `GOPRIVATE`, posés exprès, (c) est l'issue attendue d'après `useSumDB`. Avec un contenu intact, rien n'est altéré : GC1 à GC3 disent seulement si go contrôle encore.
- Une ligne retirée sur un contenu intact ne discrimine pas : « got: » égale le `vendorHash` par construction.
- **GA et GAS altèrent le contenu.** Le zip du module est servi par un proxy `file://` placé avant l'ancienne sortie, avec une ligne de commentaire ajoutée à `internal/version.go`. Le `.info` et le `.mod` sont ceux de l'ancienne sortie, donc la ligne `/go.mod` de `go.sum` tient.
- Le verdict sépare go et Nix :
  - GA (`GOSUMDB=off`, **vrai `vendorHash`**, nom neuf dont la sortie n'existe pas, relevé par le mode sec) dit qui refuse quand go ne contrôle plus ;
  - GAS (base de sommes par défaut) dit si go refuse avant Nix.
- **Seul un contenu altéré qui passe go et Nix serait une altération acceptée.**
- **Nommé, non mesuré** : si le `vendorHash` est relevé pour la première fois (empreinte fausse, puis « got: ») sur un proxy qui sert déjà le contenu altéré, sous `GOSUMDB=off`, rien ne refuse. Le « got: » de GA serait cette empreinte.

**Passages à sec** (journaux `cdx-temoin-n-gosum3-sec-1`, `n-npm-fetch2-sec-1`, `n-yarn-sansportee-sec-1` et `-sec-2`, de 14:27:25 à 14:28:00 UTC) :
- **C0 de `gomod`** : avec `envSup` et `proxyAlt` à leurs valeurs par défaut, les dérivations de GS1, GS2, GM et GR sont celles des journaux `n-gosum-1` et `n-gosum2-1`.
- **Module** : `cloud.google.com/go/auth/oauth2adapt@v0.3.1`, ligne 18 (h1 du zip `h1:BKLDdbWS…`) retirée, comme GR.
  - Le h1 recalculé ici du zip d'origine égale celui de `go.sum` : le calcul tient.
  - Zip altéré : 7 entrées, une ligne ajoutée à `internal/version.go`, h1 `h1:DNRXq2kN…`. `.info` et `.mod` identiques à l'ancienne sortie.
- **GA** : sortie `/nix/store/phg0cwjm…-cdx-temoin-n-gosum-ga-go-modules`, absente avant l'essai. Port 18459 : personne n'écoute.
- **YU** :
  - `prive-inexistant-feuille` rend 404 sur registry.npmjs.org ; une requête GET de contrôle par passage, deux en mode sec ;
  - les entrées de ms et picocolors sont celles de YQ. La comparaison de `-sec-1` disait « NON » à cause d'une ligne vide : picocolors est la dernière entrée de YQ, pas de YU. `-sec-2` les compare sans lignes vides : « oui ».
- **NF** : verrou à 72 entrées, 66 nom@version distincts avec `integrity` ; SBOM attendu de Hermeto : 67 composants, **0 licence, 0 empreinte**, 0 arête ; une dérivation à construire pour NF0.

**Montages** :
- **GB, GC1 à GC3, GA, GAS** : ceux de GR (`go.sum` refait ici par la même sélection, `releverSumdb` partout). Les variables passent par `envSup`, dans `env` de la FOD. La ligne « gs-env: » relève aussi `GOPRIVATE` et `GONOPROXY` dès qu'une option est donnée ; `GOPROXY` y est relevé à chaque essai.
- **YU** : celui de YQ, avec un nom sans portée et `npmRegistryServer` sur 127.0.0.1:18451.
- **NF** : `npm-construction.nix`, voie `fetch`. NF0 donne l'empreinte par un passage à empreinte fausse. NF1 laisse la variable du crochet ; NF1e l'efface ; NF2e redate aussi le verrou caché.

**Prédictions** :

*`gomod`*
- **GB** : échec du constructeur, sans « got: » de Nix. Une ligne « verifying cloud.google.com/go/auth/oauth2adapt@v0.3.1 : … » qui nomme `127.0.0.1:18459` et « connection refused » (forme exacte incertaine : la première lecture peut être `lookup` ou `latest`). 0 « checksum mismatch », 0 « SECURITY ERROR ». Aucune ligne « gs-sumdb: » : l'échec vient avant `postBuild`. **Issue (b).**
- **GC1, GC2, GC3** : le constructeur aboutit ; « got: » égal au `vendorHash` ; 0 fichier dans les deux caches de la base de sommes. **Issue (c)**, contenu intact. « gs-env: » :
  - GC1 : `GOSUMDB=off` ;
  - GC2 : `GONOSUMDB` = le module, `GOPRIVATE` et `GONOPROXY` vides ;
  - GC3 : `GOPRIVATE` = le module, `GONOPROXY=none`, `GONOSUMDB` = le module, pris de `GOPRIVATE`.
- **GA** : go ne refuse rien (0 « checksum mismatch », 0 « SECURITY ERROR ») ; **Nix refuse** : « hash mismatch in fixed-output derivation », `specified:` le `vendorHash`, `got:` une autre empreinte ; la sortie reste absente ; 0 fichier de la base de sommes. `GOPROXY` relevé : le proxy altéré, puis l'ancienne sortie.
- **GAS** : **go refuse** avant Nix : échec sans « got: », « verifying cloud.google.com/go/auth/oauth2adapt@v0.3.1: checksum mismatch », `downloaded: h1:DNRXq2kN…`, `sum.golang.org: h1:BKLDdbWS…`, puis « SECURITY ERROR ».

*YU, yarn 4*
- Échec du constructeur, sans « got: » de Nix ; « Success: » pour ms et picocolors.
- Cinq « Failed to fetch (on try n/5) » sur `https://registry.npmjs.org/prive-inexistant-feuille/-/prive-inexistant-feuille-1.0.0.tgz`, puis un 404.
- 0 requête au registre local pendant l'essai ; 1 en tout, celle du contrôle.

*NF, npm, `fetchNpmDeps`* (branches fixées d'avance ; N1 et C5 viennent d'un autre scénario, et NY1 a été démenti pour ce genre d'écart)
- **NF0** : le constructeur aboutit sur un « got: ».
- **Branche d'échec**, pour NF1, NF1e et NF2e : `npm ci` ou le crochet échoue avant le constat. L'`installPhase` ne tourne pas ; le script relève les lignes d'erreur du journal de Nix.
- **NF1**, comme N1 : `NIX_NODEJS_BUILDNPMPACKAGE=1` ; `npm ls`, code 0, 0 `integrity` ; `resolved` vers registry.yarnpkg.com et registry.npmjs.org ; `cyclonedx-npm`, code 0, des références de distribution vers ces registres, **0 empreinte**.
- **NF1e**, deux branches :
  - (i) verrou caché accepté, comme C5 (prédite, incertaine) : 66 nom@version avec `integrity` ; des références de distribution avec empreinte, en SHA-1 sauf au plus une en SHA-512 ;
  - (ii) rejet sur la date : comme NF1.
- **NF2e** : branche (i).
- **Les comptes** sont en nom@version distincts (66) et en composants du SBOM (63 pour NY), pas en entrées du verrou (72).
- **Face à Hermeto** : 67 contre 67, 0 écart. Le SBOM de Hermeto n'a, pour ce scénario, ni licence ni empreinte.

**Téléchargements** :
- GB, GC1 à GC3, GA : rien (proxys `file://`, port local) ;
- GAS : sum.golang.org (recherche et tuiles) ;
- YU : ms et picocolors depuis registry.npmjs.org, et les tentatives de l'outil pour le paquet inventé ;
- NF0 : les archives du verrou, depuis registry.yarnpkg.com et registry.npmjs.org ;
- NF1 à NF2e : rien de plus, sauf ce qui manque au store.

**Sur le poste après la passe** :
- **dans le store, sans racine** : le `go.sum` de GR (déjà là), le proxy altéré, la sortie de NF0 et celles de NF1, NF1e et NF2e. GA, à vrai `vendorHash`, ne doit pas laisser de sortie ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum3`, `n-yarn-sansportee` et `n-npm-fetch2`.

**À relire avant toute poussée** : GC3 (un réglage `GOPRIVATE`) et YU (le nom d'un paquet privé envoyé au registre public). Ils sont de la même famille que la décision du propriétaire sur ce qui est public ou privé.

**Aucune recommandation.**

## Bornes restantes : verdicts (01/12/2026, 14:39:32 UTC)

**Journaux**, tous sans privilège, de 14:29:39 à 14:37:18 UTC (cadrage commité à 14:29:35 UTC, `267c09ae`) :

| Essai | Journal | Note |
|---|---|---|
| GB à GAS | [cdx-temoin-n-gosum3-1](resultats/cdx-temoin-n-gosum3-1.log) | **montage en échec** pour GC1, GC2, GC3 et GA, gardé (voir ci-dessous) |
| GB à GAS | [cdx-temoin-n-gosum3-2](resultats/cdx-temoin-n-gosum3-2.log) | les six essais rejoués, de 14:31:16 à 14:32:23 UTC |
| YU | [cdx-temoin-n-yarn-sansportee-1](resultats/cdx-temoin-n-yarn-sansportee-1.log) | — |
| NF | [cdx-temoin-n-npm-fetch2-1](resultats/cdx-temoin-n-npm-fetch2-1.log) | — |
| relecture | [cdx-temoin-n-bornes2-relecture-1](resultats/cdx-temoin-n-bornes2-relecture-1.log) et [-2](resultats/cdx-temoin-n-bornes2-relecture-2.log) | sans prédiction, en lecture seule, sans réseau ; -2 ajoute R5 (empreintes du verrou comptées une à une) |

**Montage en échec, journal `n-gosum3-1`.**
- GC1, GC2, GC3 et GA s'arrêtent après `go mod download`, sans message de go ni de Nix, juste après la première ligne « gs-sumdb: ».
- Cause : stdenv lance les crochets sous `set -e` et `pipefail`. Le relevé de `releverSumdb` passe `find` sur un dossier de la base de sommes ; absent, `find` rend 1 et arrête la construction. Dans GR, les deux dossiers existaient.
- GB et GAS échouent avant ce relevé, avec les mêmes messages qu'en `-2`.
- Correction : l'option `releveTolerant` de `n-gosum.nix` ajoute « || true » au relevé. Le C0 du journal `-2` vérifie qu'à sa valeur par défaut, GR est inchangée. Les prédictions ne changent pas.

| Essai | Prédit | Mesuré (`-2`) | Verdict |
|---|---|---|---|
| GB | échec, sans « got: » ; « verifying … » avec `127.0.0.1:18459` et « connection refused » (forme incertaine) ; 0 « checksum mismatch », 0 « SECURITY ERROR » ; aucune ligne « gs-sumdb: » | échec, sans « got: » ; « verifying module: … Get "http://127.0.0.1:18459/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1": dial tcp 127.0.0.1:18459: connect: connection refused » ; 0 et 0 ; aucune ligne « gs-sumdb: » | tenu ; la première lecture est `lookup` |
| GC1 | aboutit ; « got: » égal au `vendorHash` ; 0 fichier de la base de sommes ; `GOSUMDB=off` | exactement | tenu |
| GC2 | idem ; `GONOSUMDB` = le module, `GOPRIVATE` et `GONOPROXY` vides | exactement | tenu |
| GC3 | idem ; `GOPRIVATE` = le module, `GONOPROXY=none`, `GONOSUMDB` = le module | exactement | tenu |
| GA | go ne refuse rien ; Nix refuse : « hash mismatch », `specified:` le `vendorHash`, `got:` une autre empreinte ; **la sortie reste absente** ; 0 fichier ; `GOPROXY` : proxy altéré, puis ancienne sortie | go : 0 « checksum mismatch », 0 « SECURITY ERROR » ; Nix : « hash mismatch in fixed-output derivation », `specified: sha256-s0dd…`, `got: sha256-L6dwmIZy…` ; 0 fichier ; `GOPROXY` comme prédit. **Le chemin demandé est présent, invalide ; le contenu altéré est enregistré, valide, sous le chemin de son vrai hash** | tenu sur go et sur le refus de Nix ; **démenti** sur la sortie |
| GAS | go refuse avant Nix : « verifying …: checksum mismatch », `downloaded: h1:DNRXq2kN…`, `sum.golang.org: h1:BKLDdbWS…`, « SECURITY ERROR » | exactement | tenu |
| YU | échec, sans « got: » ; « Success: » pour ms et picocolors ; 5 « Failed to fetch » sur `https://registry.npmjs.org/prive-inexistant-feuille/-/prive-inexistant-feuille-1.0.0.tgz`, puis 404 ; 0 requête au registre local pendant l'essai, 1 en tout | exactement ; le port 18451 n'écoute plus après | tenu |
| NF0 | aboutit sur un « got: » | `sha256-hzMwAy22…` | tenu |
| NF1 | variable posée ; `npm ls`, code 0, 0 `integrity`, `resolved` vers les deux registres ; `cyclonedx-npm`, code 0, références vers ces registres, 0 empreinte | exactement : 72 `resolved` (71 registry.yarnpkg.com, 1 registry.npmjs.org) ; 63 composants, 71 imbriqués compris, 71 références (70 et 1), 0 empreinte ; 63 licences, 110 arêtes, 4 directes | tenu |
| NF1e | branche (i) : 66 nom@version avec `integrity` ; références avec empreinte, **en SHA-1 sauf au plus une en SHA-512** | branche (i) : verrou caché accepté ; 110 objets avec `integrity`, 66 nom@version ; 71 références, 71 avec empreinte, **toutes en SHA-512** | tenu sur la branche et les comptes ; **démenti** sur l'algorithme |
| NF2e | branche (i) | comme NF1e, verrou caché redaté de 60 s | tenu ; algorithme comme NF1e |
| NF, face à Hermeto | 67 contre 67, 0 écart | 67 contre 67, 0 écart, pour NF1, NF1e et NF2e | tenu |

**Écarts expliqués** :
- **GA, sortie.** Lu dans Nix 2.34.9 (`derivation-builder.cc`, extraits dans R3 de la relecture) :
  - pour une sortie fixe, Nix calcule le chemin à partir de l'empreinte **obtenue** (l. 1794 à 1803 ; l. 1846 à 1851, « hash-mismatching fixed-output derivations ») ;
  - il enregistre ce résultat comme valide, « so if someone fixes the problem by just changing the wanted hash », le téléchargement n'est pas à refaire (l. 1937 à 1948) ;
  - puis il compare l'empreinte voulue et l'obtenue, et échoue (l. 1957 à 1960).
  - **Mesuré** (R1) : sous l'empreinte demandée, le chemin `phg0cwjm…` est présent et **invalide** ; sous l'empreinte obtenue, `5d4y177a…` est **valide**. Les deux font environ 358 Mo, et leur `.ziphash` du module est celui du zip altéré (`h1:DNRXq2kN…`). Pourquoi la copie invalide reste : non lu.
- **NF1e, algorithme.** Le verrou porte deux empreintes par champ pour 65 nom@version (sha1 et sha512), une seule (sha512) pour le dernier (R5).
  - Le compte du cadrage, comme celui des bornes des cases N, ne lisait que la première. Ces deux comptes sont corrigés en place.
  - `prefetch-npm-deps` garde la plus forte : `into_best`, sur des algorithmes rangés par préférence croissante (`parse/lock.rs`, l. 155 à 157 et 198 et 199 ; `parse/mod.rs`, l. 172 à 178). Le cache la reçoit (`cacache.rs`, l. 67 à 83) : l'index du cache de NF0 a 66 entrées, toutes en sha512 (R4).
  - Le crochet lance `--fixup-lockfile` (`npm-config-hook.sh`, l. 100), qui aligne les `integrity` du verrou sur le cache. Cette réécriture n'est pas observée : le verrou de la construction n'est pas gardé. `npm ls` rend ensuite 66 nom@version en sha512.
- **NF1, réutilisation** : la dérivation de NF1 prend en entrée le chemin de l'empreinte obtenue par NF0, déjà valide (R2). *(Établi par la relecture `-3`, R6 : le dériveur de ce chemin est la dérivation de NF0, à empreinte fausse, et le journal de NF1 ne construit aucune dérivation `npm-deps`.)* Le téléchargement n'a pas été refait.

**Ce que la passe établit**, sur ces essais seulement :
- **`gomod`** :
  - **base de sommes injoignable** (adresse donnée dans `GOSUMDB`, port fermé) : go refuse la ligne retirée, « verifying module: … connection refused ». C'est l'issue (b). Borne : ce n'est pas le chemin de GR (pas de sonde `supported`) ;
  - **`GOSUMDB=off`, `GONOSUMDB`, ou `GOPRIVATE` avec `GONOPROXY=none`** : go ne consulte plus la base pour la ligne retirée, et la sortie est celle du `vendorHash`. C'est l'issue (c), que `useSumDB` laissait attendre ; elle est maintenant mesurée ;
  - **contenu altéré** :
    - sous `GOSUMDB=off`, go l'accepte, et Nix refuse sur le `vendorHash` (GA) ;
    - avec la base par défaut, go refuse avant Nix, par « SECURITY ERROR » (GAS).
  - **Aucune altération acceptée** : aucun contenu altéré ne passe à la fois go et Nix. *(Sur les essais de cette passe. La deuxième passe des bornes restantes mesure le cas nommé ci-dessous : T1B, altération acceptée.)* *(La troisième passe, 01/12/2026, mesure aussi GN et GV, sous `GONOSUMDB` et sous `GOPRIVATE` : altérations acceptées.)*
  - **Mesuré sur npm, à contenu intact** (NF0 puis NF1, R6) : une empreinte relevée par « got: », puis recopiée, réutilise le chemin déjà valide sans reconstruire.
  - **Lu, non mesuré, pour un contenu altéré** : le cas nommé au cadrage. Le contenu refusé de GA est valide dans le store, sous son vrai hash ; si ce « got: » était recopié comme `vendorHash`, Nix trouverait ce chemin valide et ne reconstruirait pas. *(Mesuré à la deuxième passe : T1A, même nom, réutilise le chemin valide sans construire ; T1B, nom neuf, construit, et go comme Nix acceptent le contenu altéré.)*
- **Store** : une sortie fixe dont le constructeur aboutit sans que l'empreinte concorde laisse son résultat **valide** sous le vrai hash, et une copie **invalide** sous le hash demandé. C'est mesuré pour GR, GC1, GC2, GC3, GA et NF0 (R1, R2). Les essais à empreinte fausse des passes plus anciennes ne sont pas relevés.
- **yarn 4, paquet privé sans portée, sous un `npmRegistryServer` global** :
  - même comportement que YQ : `yarn-berry-fetcher` demande le paquet à registry.npmjs.org, cinq fois, puis échoue (404) ;
  - le registre local n'est pas consulté ;
  - avec ou sans portée, le nom et la version du paquet privé partent vers le registre public. Le nom inventé y est aussi parti par trois requêtes GET de contrôle (deux en mode sec, une en mode lancer).
- **npm, `fetchNpmDeps`, sur ce scénario** :
  - avec la variable telle que la pose le crochet : 0 `integrity`, des références de distribution sans empreinte (comme N1) ;
  - avec la variable effacée avant l'étape SBOM : 66 nom@version avec `integrity`, et 71 références sur 71 avec une empreinte SHA-512 ;
  - dans les deux cas : 63 licences sur 63 composants, 110 arêtes, et les nom@version de Hermeto (67 contre 67). Pour ce scénario, le SBOM de Hermeto n'a ni licence ni empreinte.
  - **Borne** : effacer la variable est une étape de l'essai (`effacerVariable`), pas le comportement par défaut de nixpkgs.

**Bornes** :
- go 1.27.4 : un module, `GOSUMDB` à adresse explicite ;
- `yarn-berry-fetcher` 1.3.2 : un projet fait à la main ;
- npm : un scénario, avec `cyclonedx-npm` 7.0.1 ;
- Nix 2.34.9 ;
- un seul poste.

**Restent non mesurés**, sans prétendre à l'exhaustivité *(repris par la deuxième passe des bornes restantes ; voir ses verdicts)* :
- `gomod` :
  - le proxy par défaut : lu, non lancé (environ 374 Mo) ;
  - une base de sommes injoignable par le chemin de GR (sonde `supported`, puis sum.golang.org injoignable par le DNS ou un pare-feu) ;
  - le cas du `vendorHash` relevé sur un contenu déjà altéré : lu, non mesuré.
- yarn 4 : le vrai checksum du paquet privé, lu, non mesuré.
- npm : la réécriture du verrou par `--fixup-lockfile`, non observée directement.

Ce qui revient au propriétaire ne change pas : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06, `NIX_HASHED_MIRRORS` par l'environnement du démon, la décision sur le constat M2.

**Sur le poste** :
- **dans le store, sans racine** :
  - `gomod` : 10 chemins, environ 2 277 Mo occupés par ces dix chemins comptés ensemble, liens durs comptés une fois (`auto-optimise-store` vaut `true`). Pour GR, GC1, GC2, GC3 et GA : une copie valide (vrai hash) et une invalide (hash demandé). *(Ajouté après relecture du conseiller : ce qu'un effacement libérerait n'est pas mesuré ; des fichiers peuvent être partagés avec d'autres chemins, l'ancienne sortie ou GS1.)* ;
  - les deux proxys altérés, un par journal : le zip est réécrit à chaque passage, avec le même h1, et les chemins diffèrent (cause non relevée). S'y ajoute la source au `go.sum` de GR ; *(Corrigé à la deuxième passe des bornes restantes, journal `n-bornes3-lecture-1`, L5 : il y en a **trois**, un par journal, `n-gosum3-sec-1` compris, enregistrés à 14:27:32, 14:29:47 et 14:31:24 UTC. Cause relevée : chaque entrée du zip porte l'heure de sa création (15:27:24, 15:29:38 et 15:31:16, heure locale), là où l'ancienne sortie porte 1980. `writestr`, appelé avec un nom, date l'entrée de l'heure courante : Python 3.13.12 du poste, `zipfile/__init__.py`, l. 1932 à 1934, lu.)*
  - npm : la sortie de NF0 (valide, `y1c2b2in…`) et sa copie invalide, puis les sorties de NF1, NF1e et NF2e ;
  - la sortie de GS1 des cases N, déjà relevée.
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum3`, `n-yarn-sansportee` et `n-npm-fetch2` ;
- rien n'est effacé.

**Corrigés en place** : le compte « 71 en sha1 » du cadrage des bornes des cases N, et « GM, GR et YQ, à empreinte fausse, ne laissent pas de sortie » (faux pour GR), avec son relevé du poste.

**À relire avant toute poussée, en plus** : ce passage et son cadrage (GC3, YU).

**Aucune recommandation.**

### Corrections après relecture du conseiller (01/12/2026, 14:45:22 UTC)

Relecture complémentaire : journaux [cdx-temoin-n-bornes2-relecture-3](resultats/cdx-temoin-n-bornes2-relecture-3.log) (R6 à R8) et [-4](resultats/cdx-temoin-n-bornes2-relecture-4.log) (R8 corrigé, R9), à 14:43:39 et 14:44:22 UTC. Les corrections sont faites en place ou ci-dessous :
- **GC2, GC3 et GA, « exactement »** : l'affichage que j'ai lu pendant la passe filtrait les lignes « gs-env: » et « gs-sumdb: » déjà vues. Le journal `n-gosum3-2`, relu brut, porte pour chacun les variables prédites et 0 fichier dans les deux caches, `GOSUMDB=off` compris pour GA. Les verdicts tiennent.
- **Réutilisation d'un « got: »** : elle n'était que déduite de R2. R6 l'établit : le chemin valide de NF0 a pour dériveur la dérivation de NF0 à empreinte fausse, et NF1 ne construit aucune dérivation `npm-deps`.
  - Elle est donc **mesurée sur npm, à contenu intact**. Le « lu, non mesuré » ne vaut plus que pour un contenu altéré (GA), et le texte des verdicts le dit.
  - Les chemins valides de GA, GR et GC1 à GC3 ont pour dériveur leur propre dérivation.
- **Portée rétroactive, nommée sans ré-audit** : toute construction faite à l'empreinte relevée par un passage à empreinte fausse, sous le même nom, réutilise ce résultat ; ce n'est pas un rejeu. Les verdicts plus anciens qui disent qu'une sortie « se construit » dans ce cas ne sont pas relus sous cet angle.
- **Arbre nixpkgs** : l'arbre que j'ai lu, `p8smj3p2…-source`, **n'est pas** celui du flake épinglé `9de57ddb`, qui est `y4qwlnkq…-source` (R7).
  - Les neuf fichiers cités dans cette passe sont identiques dans les deux arbres (R9). Les citations tiennent.
  - Les lectures des passes précédentes ne sont pas relevées sous cet angle.
- **Deux empreintes par champ, `importNpmLock`** :
  - `import-npm-lock/default.nix`, l. 56, passe le champ entier à `fetchurl`, qui le reprend comme `outputHash` (`fetchurl/default.nix`, l. 243 à 246) ;
  - mesuré (R8) : dans la fermeture de NY1, les archives npm sont fixées en **sha1 pour 65, en sha512 pour 1**. C'est la première empreinte du champ. Les 3 dérivations en sha256 de cette fermeture sont des sources d'outils (byacc, icu4c) ;
  - ce qui écarte la seconde empreinte n'est pas lu.
- **Relevé tolérant, sans témoin positif** : GR tournait avec l'ancien texte. Aucun essai n'a de fichier de la base de sommes sous `releveTolerant` : GB et GAS échouent avant le relevé, GC1 à GC3 et GA n'en ont pas. Il n'est pas relancé : un témoin positif coûterait environ 716 Mo de store de plus.
- **Bornes ajoutées en place** :
  - « n'entrent que par la recette » ne vaut que d'après `impureEnvVars` ; `GOENV` et le `go.env` de `GOROOT` ne sont pas lus ;
  - les 2 277 Mo sont la place occupée par les dix chemins ; ce qu'un effacement libérerait n'est pas mesuré.
- **Journal `-3`** : sa ligne R8 compte bien 69 dérivations d'archive, mais `jq` y écrit 68 erreurs sur les entrées, où `outputs` est une liste. Le décompte est refait par `-4`, à l'identique (65, 3, 1), sans erreur.

**Aucune recommandation.**

### Effacement des copies de banc, sur accord du propriétaire (01/12/2026, 14:47:53 UTC)

**Accord** : « Oui, efface-les », en réponse à : effacer du store les copies de banc nommées (`gomod` et NF), sans toucher aux entrées.

**Journaux** : [cdx-temoin-n-bornes2-nettoyage-sec-1](resultats/cdx-temoin-n-bornes2-nettoyage-sec-1.log) et [-1](resultats/cdx-temoin-n-bornes2-nettoyage-1.log), de 14:47:22 à 14:47:36 UTC, script [`n-bornes2-nettoyage.sh`](cdx-temoins/n-bornes2-nettoyage.sh), sans privilège.

**Liste**, 15 chemins recalculés comme dans la relecture. Le script s'arrête si l'ancienne sortie `ciqkgcyx…` ou la source `iqip331m…` y figure. Elle compte :
- pour GR, GC1, GC2, GC3 et GA, la copie valide et la copie invalide ;
- pour NF0, idem ;
- les sorties de NF1, NF1e et NF2e.

**Avant** (mode sec) : les 15 présents ; 0 racine et 0 référent hors de la liste pour les 9 chemins valides.

**Effacement** : `nix-store --delete` sur la liste entière, code 0, « 15 store paths deleted, 1.7 GiB freed ». Les copies invalides sont effacées aussi.

**Après** : les 15 absents. Place utilisée du système de fichiers du store : 95 387 Mo avant, 93 473 Mo après (`df`).

**Gardés** :
- les entrées ;
- les proxys altérés, les sources au `go.sum` changé, les dérivations ;
- la sortie de GS1 ;
- les restes des passes plus anciennes ;
- les dossiers de `~/.cache/supply-chain-argo-l3/cdx-temoins/`.

**Aucune recommandation.**

## Bornes restantes, deuxième passe : cadrage et prédictions (01/12/2026, 15:13:16 UTC)

**Lecture de la demande** : « continue », après l'effacement des copies de banc. Comme les trois fois précédentes, c'est lu comme : mesurer, sans privilège, la liste « Restent non mesurés » des verdicts des bornes restantes, et rien d'autre. Ce qui revient au propriétaire reste à lui.

**Bornes reprises** :

| Essai | Borne | Script |
|---|---|---|
| GRI | `gomod` : base de sommes injoignable par le chemin de GR | [`n-gosum4.sh`](cdx-temoins/n-gosum4.sh), option `releverProxy` de [`n-gosum.nix`](cdx-temoins/n-gosum.nix) |
| T0, T1A, T1B | `gomod` : `vendorHash` relevé sur un contenu déjà altéré | idem |
| GP | `gomod` : le proxy par défaut | idem |
| NV0, NV1 | npm : la réécriture du verrou par `--fixup-lockfile` | [`n-npm-fetch3.sh`](cdx-temoins/n-npm-fetch3.sh), option `garderVerrou` de [`npm-construction.nix`](cdx-temoins/npm-construction.nix) |
| F1 à F6, N1, N4 | npm : ce qui écarte la seconde empreinte dans `importNpmLock` | [`n-sri.sh`](cdx-temoins/n-sri.sh), évaluation seule |
| — | yarn 4 : le vrai checksum du paquet privé | **non lancé**, voir ci-dessous |

**Le proxy par défaut est lancé cette fois (GP).**
- Il avait été écarté deux fois pour son coût, pas pour un privilège : environ 374 Mo à télécharger depuis proxy.golang.org. *(Borné par la troisième passe, 01/12/2026 : c'était la taille des zip de l'ancienne sortie, pas un relevé. GPX, la même dérivation à travers un proxy de banc, relève 148 454 484 octets descendants, sur proxy.golang.org et storage.googleapis.com.)*
- Un échec du constructeur ne laisse pas de chemin dans le store : mesuré pour GB (relecture `n-bornes2-relecture-1`, R1 : chemin demandé absent et invalide). Le script le relève aussi pour GP et GRI. *(Borné le 01/12, quatrième passe : vrai pour ces FOD `gomod`. Pour la FOD npm de NV4, un échec du constructeur laisse le chemin demandé présent et invalide, des dossiers vides : contre-exemple, voir « Bornes restantes, quatrième passe : verdicts ».)* *(Cinquième passe, E1 à E3 et Q3 : le critère n'est pas l'écosystème, mais ce que le constructeur a créé sous sa sortie avant d'échouer. Nix sort du bac à sable toute sortie créée, FOD ou non. La FOD `goModules` ne crée `$out` qu'à l'installation, après `go mod download`.)*

**Le vrai checksum du paquet privé de yarn n'est pas lancé** ; il reste une borne lue.
- **Nom privé absent du registre public** (YQ, YU) :
  - `yarn-berry-fetcher` n'a qu'une forme d'adresse, registry.npmjs.org (`main.rs`, l. 376) ;
  - le téléchargement échoue (404) avant la comparaison (`cache/fetch.rs`, l. 133 à 137), quel que soit le checksum ;
  - un essai prédirait « identique à YU », et enverrait encore le nom au registre public.
- **Nom privé qui existe aussi sur le registre public, avec un autre contenu** :
  - l'outil télécharge l'archive publique et la compare au checksum du verrou ;
  - YA2 et YA4 ont mesuré le refus d'un checksum qui diffère de l'archive téléchargée ;
  - le refus du vrai checksum d'un paquet privé est **composé** de ces mesures et de la lecture. Il n'est pas mesuré tel quel.

**Lu avant les prédictions** (journal [cdx-temoin-n-bornes3-lecture-1](resultats/cdx-temoin-n-bornes3-lecture-1.log), 15:06:05 UTC). Trois fichiers de Nix 2.34.9 sont lus sur raw.githubusercontent.com, comme pour les restes qui demandaient sudo ; le reste est lu dans le store.

- **Nix, empreinte SRI** (L1) :
  - `derivationStrict` lit `outputHash` par `newHashAllowEmpty` (`primops.cc`, l. 1763), qui appelle `Hash::parseAny` (`hash.cc`, l. 287) ;
  - sans « : », le préfixe avant le premier « - » donne l'algorithme, et le reste est lu en base64 (`hash.cc`, l. 195 à 212) ;
  - `base64::decode` **s'arrête au premier « = »** (`base-n.cc`, l. 93 à 95). Seule la longueur décodée est contrôlée ensuite (`hash.cc`, l. 158 à 160) ;
  - un jeton sha1 de npm finit par « = » (33 caractères), un jeton sha512 par « == » (95). D'après cette lecture, tout ce qui suit le premier jeton est ignoré ;
  - côté nixpkgs, déjà lu : `import-npm-lock`, l. 56, et `fetchurl`, l. 243 à 246, passent le champ entier.
- **go, client de la base de sommes** (L2) :
  - la lecture distante passe par `http.DefaultClient` (`web/http.go`, l. 50 et 126) ;
  - son transport prend son proxy dans l'environnement (`net/http/transport.go`, l. 47 et 48) ;
  - sur la voie de GR, la sonde `supported` du proxy `file://` rend 404, et go se tourne vers la base directe (`modfetch/sumdb.go`, l. 200 à 225).
- **Variables impures** (L3) :
  - Nix pose d'abord l'environnement de la dérivation (`derivation-builder.cc`, l. 1091 à 1093), puis, pour une sortie fixe, chaque nom de `impureEnvVars` à la valeur du démon, ou à vide (l. 1134 à 1141). `HTTPS_PROXY` est dans cette liste (`lib/fetchers.nix`) ;
  - la FOD des modules de go a les attributs structurés (`go/module.nix`, l. 103), et `setup.sh` réexporte alors chaque entrée de `env` (l. 576 à 581) ;
  - une valeur posée par `envSup` doit donc l'emporter, comme `GOPROXY` jusqu'ici. `go env` ne donne pas ces variables : la ligne « gs-proxy: » les relève dans le shell.
- **`--fixup-lockfile`** (L4) :
  - pour chaque entrée qui a une `integrity` et dont l'adresse n'est pas `file:`, la valeur est remplacée par celle du cache quand elle en diffère (`prefetch-npm-deps/src/main.rs`, l. 240 à 265) ;
  - « Fixing lockfile » n'est écrit que si une entrée a changé ; le verrou est alors réécrit en JSON compact (l. 392 à 395) ;
  - **lu dans les journaux gardés** : « Fixing lockfile » figure une fois dans ceux de NF1, NF1e et NF2e, 0 fois dans celui de NF0. La réécriture a donc eu lieu dans ces trois constructions ; son contenu n'est pas observé.
- **Proxys altérés** (L5) : voir la correction faite en place dans les verdicts des bornes restantes (trois chemins, dates du zip).
- **Verrou de NY** (L6) : 72 entrées ; **71 à deux empreintes**, sha1 puis sha512 ; 1 à une seule, sha512. Par nom@version : 65 et 1.

**Critère, fixé avant de lancer** : celui du cadrage `267c09ae`. Un contenu altéré qui passe go et Nix est une **altération acceptée**.
- T1B est ce cas, déjà nommé là (« rien ne refuse ») : il est prédit accepté.
- T1A ne dit rien de go : à même nom, Nix réutilise le chemin valide sans construire.
- Si T1B passe, la phrase « aucune altération acceptée » de la synthèse et des passes précédentes reçoit en place une note datée. Elle nomme les trois conditions : ligne absente de `go.sum`, base de sommes coupée (`GOSUMDB=off`), `vendorHash` relevé sur le contenu déjà altéré. La mémoire suit.

**Passages à sec** (journaux `n-gosum4-sec-1`, `n-npm-fetch3-sec-1` et `-sec-2`, `n-sri-sec-1` et `-sec-2`, de 15:09:18 à 15:09:56 UTC) :
- **C0 de `gomod`** : avec `releverProxy` à sa valeur par défaut, les dérivations de GS1, GS2, GR, GB, GC1, GC2 et GC3 sont celles des journaux. GM n'est pas recalculée (son `go.sum` n'est pas refait ici).
- **Zip altéré** : 7 entrées, toutes datées de 1980 comme l'ancienne sortie, méthode 8 (deflate) ; h1 `h1:DNRXq2kN…`, comme à la passe précédente. Son chemin dans le store, `sj2wpjg6…`, ne dépend plus de l'heure.
- **Port 18459** : personne n'écoute.
- **npm** : la dérivation de NV0 est celle de NF0 ; C0 : NF1 inchangée avec `garderVerrou` à faux ; les deux chemins de NF0 sont absents (effacés à 14:47 UTC).
  - **Montage en échec, journal `-sec-1`, gardé** : le script lisait le mauvais champ du journal pour le « got: » de NF0, d'où un C0 « NON ». Corrigé dans `-sec-2`.
- **Sonde** : le champ de `@types/prop-types` 15.7.5 (registry.yarnpkg.com). `-sec-2` ajoute un contrôle du montage : `--read-only` et `getFlake` s'évaluent ensemble.
- Après `-sec-1` de `gomod`, le script a reçu deux relevés du mode lancer (chemin demandé de GRI et de GP) ; le mode sec n'a pas changé.

**Prédictions** :

*`gomod`*
- **GRI** :
  - échec du constructeur, sans « got: » de Nix ; chemin demandé absent et invalide ;
  - « gs-proxy: HTTPS_PROXY=http://127.0.0.1:18459 » ; `https_proxy`, `NO_PROXY` et `no_proxy` définies et vides : Nix les pose à vide, le démon n'ayant pas d'`Environment=` au relevé des restes qui demandaient sudo ;
  - « gs-env: » : `GOPROXY` = l'ancienne sortie seule, `GOSUMDB` = sum.golang.org ;
  - une ligne « verifying module: cloud.google.com/go/auth/oauth2adapt@v0.3.1: … » qui nomme `https://sum.golang.org/lookup/…`, « proxyconnect » et `127.0.0.1:18459` « connection refused » (forme exacte incertaine) ;
  - 0 « checksum mismatch », 0 « SECURITY ERROR », aucune ligne « gs-sumdb: ». **Issue (b)**, par le chemin de GR ;
  - borne : un proxy refusé, pas un échec du DNS ni un pare-feu.
- **T0** :
  - le constructeur aboutit ; go ne refuse rien (0 « checksum mismatch », 0 « SECURITY ERROR ») ; 0 fichier de la base de sommes ;
  - Nix : « hash mismatch », `got:` X. X diffère du `vendorHash`, et de celui de GA (`sha256-L6dwmIZy…`) puisque les dates du zip ont changé ;
  - sous X, un chemin **valide**, de dériveur la dérivation de T0 ; sous l'empreinte fausse, un chemin présent et invalide ;
  - dans le chemin valide : `.ziphash` du module `h1:DNRXq2kN…`, et le zip égal au zip altéré.
- **T1A** : la sortie de sa dérivation est le chemin valide de T0 ; code 0 ; **0 ligne « building »** ; aucune ligne de go ; le dériveur reste la dérivation de T0.
- **T1B** :
  - sortie absente avant ; **code 0** ; 1 ligne « building » ;
  - 0 « checksum mismatch », 0 « SECURITY ERROR », 0 « hash mismatch » ; 0 fichier de la base de sommes ;
  - sortie présente et valide, de dériveur la dérivation de T1B ; `.ziphash` `h1:DNRXq2kN…` ; zip égal au zip altéré ;
  - **altération acceptée**, au sens du critère.
- **GP** :
  - échec du constructeur, sans « got: » de Nix ; chemin demandé absent et invalide ; `GOPROXY=https://proxy.golang.org,direct` ;
  - comme GS2 : « verifying cloud.google.com/go/auth@v0.24.1-0.20261001053825-dbc26066f70a: checksum mismatch », `downloaded: h1:jW1ZLFy9oa5ai…`, `go.sum: h1:jW1ZLFy9oaBai…`, puis « SECURITY ERROR » ;
  - branche de montage : si go échoue sur autre chose (réseau, module absent du proxy), c'est noté comme un échec du montage, pas comme un verdict.

*npm*
- **NV0** : le constructeur aboutit sur un « got: » **égal à celui de NF0** (`sha256-hzMwAy22…`) : même verrou, mêmes archives, nouveau téléchargement.
- **NV1** :
  - code 0 ; « Executing npmConfigHook » 1, « Fixing lockfile » 1 ;
  - comme NF1 : variable posée ; `npm ls`, code 0, 0 `integrity` ; `cyclonedx-npm`, code 0, 63 composants, 63 licences, 0 empreinte, 110 arêtes, 4 directes ; 67 contre 67 face à Hermeto ;
  - **verrou après le crochet** : JSON valide, compact (0 ligne au sens de `wc -l`), moins d'octets que la source ; 72 entrées, mêmes clés ;
  - après : **72 entrées à une seule empreinte, sha512** ;
  - **71 entrées changées**, toutes à deux empreintes dans la source ; la valeur après est leur jeton sha512 pour les 71 ; 1 inchangée, à sha512 seule ;
  - hors `integrity`, les deux verrous sont égaux (comparaison d'objets JSON).

*Sonde des empreintes* (chemins de sortie comparés ; ils dépendent du nom, de l'algorithme et de la valeur)
- **F1 = F4** : le champ du verrou donne le chemin du jeton sha1 seul.
- **F2 = F5** : dans l'ordre inverse, le chemin du jeton sha512 seul. C'est le premier jeton qui compte, pas le plus faible ni le plus fort.
- **F3 = F4** : le texte qui suit le premier jeton est ignoré.
- **F6** : erreur, « invalid SRI hash », longueur 17 au lieu de 20.
- **N1 = N4** : même chose sans nixpkgs, avec une `derivation` nue. C'est Nix qui écarte la seconde empreinte.

**Téléchargements** :
- GRI : rien (sum.golang.org n'est pas joint, le proxy refuse) ;
- T0, T1A, T1B : rien (proxys `file://`) ;
- GP : proxy.golang.org, environ 374 Mo ; *(borné par la troisième passe : GPX relève 148 454 484 octets, sur proxy.golang.org et storage.googleapis.com)*
- NV0 : les archives du verrou, depuis registry.yarnpkg.com et registry.npmjs.org ;
- NV1 : rien de plus, sauf ce qui manque au store ;
- sonde : rien (évaluation seule, flake déjà dans le store).

**Sur le poste après la passe** :
- **dans le store, sans racine** :
  - `gomod` : deux copies de T0 (valide sous X, invalide sous l'empreinte fausse) et la sortie de T1B ; T1A n'ajoute rien ; le proxy altéré `sj2wpjg6…` ;
  - npm : deux copies de NV0 (valide et invalide) et la sortie de NV1 ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum4` et `n-npm-fetch3` ;
- l'effacement de ces copies sera demandé au propriétaire après les verdicts.

**À relire avant toute poussée** : ce passage, ses verdicts et ses corrections, surtout T1B s'il est tenu.

**Aucune recommandation.**

## Bornes restantes, deuxième passe : verdicts (01/12/2026, 15:17:28 UTC)

**Journaux**, tous sans privilège, de 15:13:23 à 15:15:29 UTC (cadrage commité à 15:13:16 UTC, `fe1c83c5`) :

| Essai | Journal | Note |
|---|---|---|
| GRI, T0, T1A, T1B, GP | [cdx-temoin-n-gosum4-1](resultats/cdx-temoin-n-gosum4-1.log) | de 15:13:23 à 15:14:26 UTC. La ligne « fin » est collée au relevé de GP : une édition du script, faite avant le cadrage, avait joint les deux lignes. Corrigé ensuite dans le script, sans effet sur les relevés |
| NV0, NV1 | [cdx-temoin-n-npm-fetch3-1](resultats/cdx-temoin-n-npm-fetch3-1.log) | de 15:13:33 à 15:13:40 UTC, pendant les essais `gomod` |
| F1 à F6, N1, N4 | [cdx-temoin-n-sri-1](resultats/cdx-temoin-n-sri-1.log) | de 15:13:25 à 15:13:29 UTC |
| relecture | [cdx-temoin-n-bornes3-relecture-1](resultats/cdx-temoin-n-bornes3-relecture-1.log) | sans prédiction, en lecture seule, sans réseau, à 15:15:28 UTC : chemins du store, empreintes NAR de T0 et T1B |

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| GRI | échec, sans « got: » ; chemin demandé absent et invalide ; « gs-proxy: HTTPS_PROXY=http://127.0.0.1:18459 », les trois autres définies et vides ; `GOPROXY` = l'ancienne sortie seule, `GOSUMDB` = sum.golang.org ; « verifying module: … » avec `https://sum.golang.org/lookup/…`, « proxyconnect », `127.0.0.1:18459`, « connection refused » (forme incertaine) ; 0 « checksum mismatch », 0 « SECURITY ERROR », aucune ligne « gs-sumdb: » | exactement. Message complet, relu dans le journal de construction gardé : « go: cloud.google.com/go/auth/oauth2adapt@v0.3.1: verifying module: cloud.google.com/go/auth/oauth2adapt@v0.3.1: Get "https://sum.golang.org/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1": proxyconnect tcp: dial tcp 127.0.0.1:18459: connect: connection refused » | tenu |
| T0 | aboutit ; go ne refuse rien ; 0 fichier de la base de sommes ; « hash mismatch », X différent du `vendorHash` et de celui de GA ; sous X, chemin valide de dériveur T0 ; sous l'empreinte fausse, présent et invalide ; `.ziphash` `h1:DNRXq2kN…`, zip égal au zip altéré | exactement : X = `sha256-WpEpVQ9o…` ; valide `2xwprv4b…`, invalide `ks2c1i01…` | tenu |
| T1A | sortie = chemin valide de T0 ; code 0 ; 0 ligne « building » ; aucune ligne de go ; dériveur T0 | exactement | tenu |
| T1B | absente avant ; code 0 ; 1 ligne « building » ; 0 « checksum mismatch », 0 « SECURITY ERROR », 0 « hash mismatch » ; 0 fichier de la base de sommes ; valide, de dériveur T1B ; `.ziphash` `h1:DNRXq2kN…` ; zip égal au zip altéré ; **altération acceptée** | exactement : `lf5gq2i3…`. Son empreinte NAR égale X, comme celle de T0 (relecture, R2) | **tenu : altération acceptée** |
| GP | échec, sans « got: » ; chemin demandé absent et invalide ; `GOPROXY=https://proxy.golang.org,direct` ; message de GS2, puis « SECURITY ERROR » | exactement : « verifying cloud.google.com/go/auth@v0.24.1-0.20261001053825-dbc26066f70a: checksum mismatch », `downloaded: h1:jW1ZLFy9oa5ai…`, `go.sum: h1:jW1ZLFy9oaBai…`, « SECURITY ERROR » ; 27 s | tenu |
| NV0 | « got: » égal à celui de NF0 (`sha256-hzMwAy22…`) | exactement ; 1 ligne « building » | tenu |
| NV1 | code 0 ; « Executing npmConfigHook » 1, « Fixing lockfile » 1 ; comme NF1 ; verrou JSON compact, moins d'octets, 72 entrées, mêmes clés ; 72 à sha512 seule ; 71 changées, toutes à deux empreintes dans la source, valeur après = leur jeton sha512 ; 1 inchangée, à sha512 seule ; égaux hors `integrity` | exactement : 0 ligne, 21 383 octets contre 29 339 ; variable posée ; `npm ls`, code 0, 0 `integrity` ; 63 composants, 63 licences, 0 empreinte, 110 arêtes, 4 directes ; 67 contre 67 | tenu |
| F1 = F4 | le champ donne le chemin du jeton sha1 seul | `1vdvv2vq…` pour les deux | tenu |
| F2 = F5 | ordre inverse : le chemin du jeton sha512 seul | `8wiz5qxg…` pour les deux | tenu |
| F3 = F4 | le texte qui suit le premier jeton est ignoré | `1vdvv2vq…` | tenu |
| F6 | erreur, « invalid SRI hash », longueur 17 au lieu de 20 | « invalid SRI hash '…', length 17 != expected length 20 » | tenu |
| N1 = N4 | même chose avec une `derivation` nue | `y3s8bdyp…` pour les deux | tenu |

**Aucun écart** avec les prédictions.

**Ce que la passe établit**, sur ces essais seulement :
- **`gomod`** :
  - **base de sommes injoignable par le chemin de GR** (sonde `supported` en 404, puis accès direct, ici refusé par le proxy HTTPS) : go refuse la ligne retirée, par « verifying module: … proxyconnect … connection refused ». C'est l'issue (b), mesurée maintenant aussi par la voie de GR. Borne : un proxy refusé, pas un échec du DNS ni un pare-feu ;
  - **`vendorHash` relevé sur un contenu déjà altéré** :
    - T0 : le premier « got: » est l'empreinte du contenu altéré ;
    - T1A : recopié sous le même nom, il désigne le chemin déjà valide, et Nix ne construit pas ;
    - T1B : recopié sous un nom neuf, Nix construit ; go accepte, Nix accepte. **C'est une altération acceptée**, la première mesurée dans ces passes ; *(Borné après relecture du conseiller : la première au sens du critère de `267c09ae`, go et Nix. Au sens du cadrage des cases N, où un constructeur qui aboutit sur une empreinte fausse vaut altération acceptée, T0 en est déjà une, côté go. Les tableaux du 25/11 (l. 333 à 367) emploient le mot pour d'autres bancs.)*
    - les trois conditions sont réunies : ligne absente de `go.sum`, base de sommes coupée (`GOSUMDB=off`), empreinte relevée sur le contenu déjà altéré. Quand l'une manque, le refus est mesuré : ligne présente qui ne correspond pas au contenu (GS2, GM), base par défaut (GAS), empreinte relevée sur le contenu intact (GA) ; *(Borné après relecture du conseiller : GS2 et GM changeaient la ligne, sur un contenu intact et sous la base par défaut. Le cas de la ligne d'origine présente, avec le zip altéré et `GOSUMDB=off`, n'était pas mesuré : c'est GL, ci-dessous.)* *(Borné par la troisième passe, 01/12/2026 : la base de sommes est aussi coupée pour ce module par `GONOSUMDB` (GN) ou par `GOPRIVATE` avec `GONOPROXY=none` (GV), et l'altération passe de même.)*
    - l'empreinte de la sortie fixe fige ce qui a été vu au premier relevé ; elle ne dit pas si c'était le bon contenu. Le contrôle du contenu, dans ces essais, vient de `go.sum` et de la base de sommes ;
  - **proxy par défaut** (GP) : go refuse une ligne de `go.sum` changée comme avec le proxy `file://` (GS2). Le contrôle de `go.sum` quelle que soit la source, lu jusqu'ici, est mesuré pour proxy.golang.org. *(Corrigé après relecture du conseiller : mesuré **avec `GOPROXY=https://proxy.golang.org,direct`** ; que le module vienne de proxy.golang.org ou d'un accès direct n'est pas relevé, comme le disent les bornes.)*
- **npm** :
  - **`--fixup-lockfile`, observé** : dans la construction, 71 entrées passent à leur seul jeton sha512, 1 reste telle quelle (sha512 seule déjà), et rien d'autre ne change dans le verrou. Le fichier devient du JSON compact. `npm ci` lit donc un verrou à sha512 seule ;
  - **NV0** : après l'effacement, `fetchNpmDeps` redonne la même empreinte que NF0 (`sha256-hzMwAy22…`), à 14:33 puis 15:13 UTC. Le journal ne nomme aucune archive : que NV0 les ait reprises sur le réseau est déduit (aucune autre source dans la sortie fixe), non relevé ;
  - **`importNpmLock`, seconde empreinte** : Nix 2.34.9 ne lit que le premier jeton d'une empreinte SRI. Le reste est ignoré, même un texte qui n'est pas une empreinte (F3). Il en va de même avec une `derivation` nue (N1 = N4) : c'est Nix, pas nixpkgs. Mécanisme lu : `base64::decode` s'arrête au premier « = ». Pour un champ npm « sha1-… sha512-… », l'archive est donc fixée par son jeton sha1, comme R8 l'avait relevé pour NY1 (65 en sha1, 1 en sha512).
- **yarn 4** : sans changement, le vrai checksum du paquet privé reste une borne composée (voir le cadrage).

**Bornes** :
- go 1.27.4 : un module ; l'altération acceptée l'est sous `GOSUMDB=off` seulement. `GONOSUMDB` et `GOPRIVATE` n'ont été mesurés que sur un contenu intact (GC2, GC3) ; *(Dépassé par la troisième passe, 01/12/2026 : altération acceptée aussi sous `GONOSUMDB` (GN) et sous `GOPRIVATE` avec `GONOPROXY=none` (GV).)*
- Nix 2.34.9 ; nixpkgs `9de57ddb` ;
- npm : un scénario ;
- un seul poste.

**Restent non mesurés**, sans prétendre à l'exhaustivité :
- `gomod` :
  - une base de sommes injoignable par le DNS ou un pare-feu (GRI passe par un proxy refusé) ;
  - un contenu altéré sous `GONOSUMDB` ou `GOPRIVATE` ;
  - GP : la source exacte du module (proxy.golang.org ou accès direct) et le volume téléchargé ne sont pas relevés.
- yarn 4 : le vrai checksum du paquet privé, borne composée.
- npm : la provenance réseau des archives de NV0, déduite.
- Nix : un texte collé après le « = » final, sans espace, n'est pas sondé (lu seulement).

*(Repris par la troisième passe des bornes restantes, 01/12/2026, qui donne ses propres restes.)*

Ce qui revient au propriétaire ne change pas : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06, `NIX_HASHED_MIRRORS` par l'environnement du démon, la décision sur le constat M2. S'y ajoute la relecture de T1B avant toute poussée.

**Sur le poste** :
- **dans le store, sans racine** (relecture, R1) :
  - `gomod` : T0, valide `2xwprv4b…` (NAR 358 Mo) et invalide `ks2c1i01…` (376 Mo selon `du`) ; T1B, valide `lf5gq2i3…` (NAR 358 Mo). GRI et GP ne laissent rien ;
  - npm : NV0, valide `y1c2b2in…` (NAR environ 1 Mo, même chemin que NF0) et invalide `6p3kncq1…` (3 Mo selon `du`) ; NV1, `9ws2d30l…` (moins d'1 Mo) ;
  - le proxy altéré `sj2wpjg6…`, à côté des trois de la passe précédente ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum4` et `n-npm-fetch3` ;
- rien n'est effacé ; l'effacement est demandé au propriétaire.

**Corrigés ou bornés en place** :
- la ligne `gomod` de la synthèse ;
- « Aucune altération acceptée » des cases N, des bornes des cases N et des bornes restantes ;
- le « lu, non mesuré » du contenu altéré, dans les bornes restantes ;
- la liste « Restent non mesurés » des bornes restantes, qui renvoie ici ;
- au cadrage : les proxys altérés (trois, dates du zip).

**À relire avant toute poussée, en plus** : ce passage et son cadrage, T1B surtout.

**Aucune recommandation.**

### Corrections après relecture du conseiller, et cadrage de GL (01/12/2026, 15:21:09 UTC)

Les corrections sont faites en place, ou ci-dessous :
- **« Trois conditions »** : la phrase disait le refus mesuré quand l'une manque. Pour la ligne de `go.sum`, elle citait GS2 et GM, qui changeaient la ligne sur un contenu intact, sous la base par défaut. Le vrai cas contraire n'était pas mesuré : la ligne d'origine présente, le zip altéré et `GOSUMDB=off`. Il est lancé ci-dessous (GL).
- **GP** : « mesuré pour proxy.golang.org » contredisait la borne sur la source. C'est mesuré avec `GOPROXY=https://proxy.golang.org,direct`.
- **« La première mesurée »** est bornée en place : la première au sens du critère de `267c09ae`. Au sens du cadrage des cases N, T0 en est déjà une, côté go.
- **Liste à relire avant toute poussée** : s'y ajoutent le constat sur les empreintes SRI et les messages des commits `fe1c83c5` et `cca847dc`, qui le nomment.
  - Le constat : Nix 2.34.9 ne lit que le premier jeton d'une empreinte SRI, et `importNpmLock` fixe donc en SHA-1 les archives dont le champ npm commence par sha1.
  - C'est un comportement d'un outil tiers, de la même famille que YQ et YU. Il reste dans git, à relire. Le dossier hors git des constats privés ne vise que Hermeto.
  - Les commits ne sont pas réécrits.

**GL, cadrage** (journal [cdx-temoin-n-gosum5-sec-1](resultats/cdx-temoin-n-gosum5-sec-1.log), 15:20:31 UTC ; script [`n-gosum5.sh`](cdx-temoins/n-gosum5.sh)) :
- **Montage** :
  - `go.sum` d'origine, dont la ligne `h1:BKLDdbWS…` du zip de `oauth2adapt` v0.3.1 ;
  - le proxy altéré de T0 et T1B (`sj2wpjg6…`, même chemin), placé avant l'ancienne sortie ;
  - `GOSUMDB=off`, empreinte fausse, nom neuf. La sortie demandée est absente.
- **Lu** (bornes des cases N) : une ligne présente et différente du contenu arrête go par « checksum mismatch », dans `haveModSumLocked`, avant toute base de sommes.
- **Prédiction** :
  - échec du constructeur, sans « got: » de Nix ; chemin demandé absent et invalide ;
  - « gs-env: GOSUMDB=off » ; aucune ligne « gs-sumdb: » ;
  - « verifying cloud.google.com/go/auth/oauth2adapt@v0.3.1: checksum mismatch », `downloaded: h1:DNRXq2kN…`, `go.sum: h1:BKLDdbWS…`, puis « SECURITY ERROR » ;
  - 0 « hash mismatch ».
- **Téléchargements** : rien (proxys `file://`). **Sur le poste** : rien de plus dans le store si go refuse ; `~/.cache/supply-chain-argo-l3/cdx-temoins/n-gosum5`.

**Aucune recommandation.**

### GL : verdict (01/12/2026, 15:21:34 UTC)

**Journal** : [cdx-temoin-n-gosum5-1](resultats/cdx-temoin-n-gosum5-1.log), de 15:21:13 à 15:21:15 UTC, sans privilège (cadrage commité à 15:21:09 UTC, `67c3a04d`).

| Prédit | Mesuré | Verdict |
|---|---|---|
| échec, sans « got: » ; chemin demandé absent et invalide ; `GOSUMDB=off` ; aucune ligne « gs-sumdb: » ; « verifying cloud.google.com/go/auth/oauth2adapt@v0.3.1: checksum mismatch », `downloaded: h1:DNRXq2kN…`, `go.sum: h1:BKLDdbWS…`, « SECURITY ERROR » ; 0 « hash mismatch » | exactement | tenu |

**Ce que GL établit** : sous `GOSUMDB=off`, une ligne de `go.sum` présente suffit à faire refuser par go le zip altéré.

Les trois conditions de T1B sont donc chacune mesurées comme nécessaires, sur ce module. Quand l'une manque, go ou Nix refuse :
- ligne d'origine présente : GL ;
- base de sommes par défaut : GAS ;
- empreinte relevée sur le contenu intact : GA.

*(Troisième passe, 01/12/2026 : GLN et GLV mesurent le refus par la ligne présente aussi sous `GONOSUMDB` et sous `GOPRIVATE` ; GN et GV montrent que ces deux réglages coupent la base comme `GOSUMDB=off`.)*

**Aucune recommandation.**

### Effacement des copies de banc, sur accord du propriétaire (01/12/2026, 15:29:43 UTC)

**Accord** : « Oui, efface-les », en réponse à : effacer du store les 6 copies de banc de cette passe.

**Journaux** : [cdx-temoin-n-bornes3-nettoyage-sec-1](resultats/cdx-temoin-n-bornes3-nettoyage-sec-1.log) et [-1](resultats/cdx-temoin-n-bornes3-nettoyage-1.log), de 15:29:04 à 15:29:17 UTC, script [`n-bornes3-nettoyage.sh`](cdx-temoins/n-bornes3-nettoyage.sh), sans privilège.

**Liste**, 6 chemins recalculés comme dans la relecture. Le script s'arrête si l'ancienne sortie `ciqkgcyx…`, la source `iqip331m…` ou un proxy altéré y figure. Elle compte :
- T0 : la copie valide (`2xwprv4b…`) et la copie invalide (`ks2c1i01…`) ;
- T1B (`lf5gq2i3…`) ;
- NV0 : la copie valide (`y1c2b2in…`) et la copie invalide (`6p3kncq1…`) ;
- NV1 (`9ws2d30l…`).

**Avant** (mode sec) : les 6 présents ; pour les 4 chemins valides, 0 racine et 0 référent hors de la liste.

**Effacement** : `nix-store --delete` sur la liste entière, code 0, « 6 store paths deleted, 358.4 MiB freed ». Les copies invalides sont effacées aussi.
- Le chiffre de Nix est proche d'une seule copie de 358 Mo, bien en dessous de la somme des tailles.
- Les sorties de T0 et de T1B ont la même empreinte NAR (relecture, R2), et `auto-optimise-store` vaut `true`. Que leurs fichiers aient été partagés par liens durs est déduit de ces deux faits, non relevé ; ce partage expliquerait l'écart. *(Troisième passe, 01/12/2026, relevé `n-bornes4-liens-1` : tous les fichiers de l'ancienne sortie ont au moins 4 liens durs, et la sortie de GS1 en partage les inodes. Une autre lecture est donc possible : les copies valides de T0 et T1B partageaient leurs fichiers avec l'ancienne sortie, et les 358.4 MiB viendraient de la copie invalide de T0, si elle n'était pas optimisée. Aucune des deux lectures n'est relevée.)*

**Après** : les 6 absents. L'ancienne sortie, la source et les quatre proxys altérés sont présents et valides.
- Place utilisée du système de fichiers du store : 100 347 Mo avant, 99 954 Mo après (`df`).
- Ce système de fichiers change aussi hors de ces essais : de 98 727 Mo à 15:15:29 UTC, il était passé à 100 347 Mo à 15:29:05 UTC sans construction de ma part. L'écart de `df` n'est donc pas attribué à l'effacement seul.

**Gardés** :
- les entrées ;
- les proxys altérés, les sources au `go.sum` changé, les dérivations ;
- la sortie de GS1 et les restes des passes plus anciennes ;
- les dossiers de `~/.cache/supply-chain-argo-l3/cdx-temoins/` (`n-gosum4`, `n-gosum5`, `n-npm-fetch3` compris).

**Aucune recommandation.**

## Bornes restantes, troisième passe : cadrage et prédictions (01/12/2026, 15:48:40 UTC)

**Lecture de la demande** : « continue », après l'effacement des copies de banc. Comme les quatre fois précédentes, c'est lu comme : mesurer, sans privilège, la liste « Restent non mesurés » des verdicts de la deuxième passe, et rien d'autre. Ce qui revient au propriétaire reste à lui. Le plan a été relu par le conseiller avant d'écrire les scripts ; ses corrections sont reprises ci-dessous.

**Bornes reprises** :

| Essai | Borne | Script |
|---|---|---|
| GD | `gomod` : base de sommes injoignable, un nom qui ne se résout pas | [`n-gosum6.sh`](cdx-temoins/n-gosum6.sh), [`n-gosum.nix`](cdx-temoins/n-gosum.nix) sans changement |
| GT | `gomod` : base de sommes injoignable, une adresse qui ne répond pas | idem |
| GN, GV | `gomod` : contenu altéré sous `GONOSUMDB`, puis sous `GOPRIVATE` | idem |
| GLN, GLV | `gomod` : la ligne d'origine présente, sous `GONOSUMDB` puis `GOPRIVATE` (le pendant de GL) | idem |
| GPX | `gomod` : source et volume de GP, au niveau de l'hôte | idem, et le proxy de banc [`proxy-journal.py`](cdx-temoins/proxy-journal.py) |
| NV2 | npm : provenance réseau des archives, au niveau de l'hôte | [`n-npm-fetch4.sh`](cdx-temoins/n-npm-fetch4.sh), [`npm-fetch-proxy.nix`](cdx-temoins/npm-fetch-proxy.nix), le proxy de banc |
| F7, F8, N5 | Nix : texte collé après le « = » final, sans espace | [`n-sri2.sh`](cdx-temoins/n-sri2.sh), évaluation seule |
| — | yarn 4 : le vrai checksum du paquet privé | **non lancé**, sans changement : borne composée (voir le cadrage de la deuxième passe) |

**Proxy de banc** (`proxy-journal.py`, écrit pour cette passe) :
- il n'écoute que sur 127.0.0.1 et n'accepte que CONNECT. Le TLS reste de bout en bout : le proxy ne voit que l'hôte, le port et les octets ;
- une ligne à l'ouverture et une à la fermeture de chaque tunnel, avec les octets relayés dans chaque sens, TLS et en-têtes compris ;
- 405 pour toute autre méthode, 502 pour une cible injoignable, et une ligne le note ;
- témoins à sec, sans réseau : un CONNECT vers un port local fermé donne 502 et une ligne « ÉCHEC » ; un GET donne 405 et une ligne « REFUS ».

**Lu avant les prédictions** (journal [cdx-temoin-n-bornes4-lecture-1](resultats/cdx-temoin-n-bornes4-lecture-1.log), 15:44:12 UTC, dans le store, l'arbre épinglé et les sources de Nix déjà gardées) :
- **`GOSUMDB` avec une URL** (L1) :
  - `dbDial` pose alors `base` à cette URL, « en contournant […] tout proxy » (`modfetch/sumdb.go`, l. 130 à 142) ;
  - `initBase` ne sonde rien quand `base` est posé (l. 176 à 179). **GD et GT passent donc par la voie de GB**, pas par celle de GR ; seul leur `go.sum` est celui de GR.
- **Délai** (L2) : le client de go est `http.DefaultClient`, dont la connexion abandonne après 30 s (`net/http/transport.go`, l. 49 et 50 ; `web/http.go`, l. 120 à 127).
- **`GONOSUMDB` et `GOPRIVATE`** (L3) :
  - `GONOSUMDB` prend `GOPRIVATE` par défaut (`cfg/cfg.go`, l. 483) ;
  - `useSumDB` est faux pour un module qui y correspond (`modfetch/sumdb.go`, l. 65) ;
  - `checkModSum` compare d'abord à `go.sum`, avant toute base de sommes (`modfetch/fetch.go`, l. 876 à 893).
- **Nix, `base64::decode`** (L4) : la boucle s'arrête au premier « = » (`base-n.cc`, l. 94 et 95) ; un caractère hors de l'alphabet n'est refusé que s'il le précède (l. 99 à 101).
- **fetchNpmDeps** (L5) :
  - la dérivation n'a pas d'attributs structurés : relevé sur la dérivation évaluée, au passage à sec de NV2, et non sur la ligne 23 de `prefetch-npm-deps/default.nix`, qui est celle du paquet de l'outil ;
  - son `buildPhase` joue le crochet `preBuild` (l. 271). `HTTPS_PROXY` et `https_proxy` sont dans `proxyImpureEnvVars`, que Nix remet à vide : NV2 les exporte donc dans `preBuild` ;
  - `prefetch-npm-deps` passe par isahc (libcurl). Il ne journalise pas les adresses qu'il télécharge, sauf un remplacement par un miroir ou un jeton (`src/util.rs`). **Comment isahc et libcurl prennent leur proxy n'est pas lu** : le témoin positif de NV2 en tient lieu ;
  - **certificats** (`src/util.rs`, l. 40 à 51 ; `default.nix`, l. 319 à 330) :
    - avec une empreinte réelle, `SSL_CERT_FILE` vaut `/no-cert-file.crt`, et l'outil accepte alors les certificats invalides (`DANGER_ACCEPT_INVALID_CERTS`), au motif que la sortie est déjà fixée par son empreinte ;
    - avec l'empreinte fausse de `lib.fakeHash`, que NV0 et NV2 emploient, `SSL_CERT_FILE` est le paquet cacert, et les certificats sont vérifiés.
- **Le poste** (L6) : 192.0.2.1 part par la passerelle par défaut ; un seul résolveur, 127.0.0.53 ; `getent hosts sumdb.invalid` rend le code 2 (introuvable).
- **Volumes de référence** (L7) :
  - le verrou de NY a 72 adresses `resolved` : 71 sur registry.yarnpkg.com, 1 sur registry.npmjs.org ;
  - l'ancienne sortie proxyVendor : 410 zip, 373 873 093 octets.

**Critère, fixé avant de lancer** : celui du cadrage `267c09ae`. Un contenu altéré qui passe go et Nix est une **altération acceptée**. GN et GV sont prédits acceptés. S'ils le sont, ce sont de nouvelles altérations acceptées, et non une reprise de T1B :
- la borne de la deuxième passe (« sous `GOSUMDB=off` seulement ») et la condition « base de sommes coupée » de T1B reçoivent en place une note datée ;
- la mémoire et son index suivent ;
- GV, un réglage `GOPRIVATE` de la famille de GC3, s'ajoute à la liste à relire avant poussée.

**Passages à sec** (journaux `n-gosum6-sec-1`, `n-npm-fetch4-sec-1` et `n-sri2-sec-1`, de 15:45:35 à 15:47:02 UTC) :
- **`gomod`** :
  - entrées gardées présentes : `go.sum` de GR (0 ligne h1 du zip du module), `go.sum` d'origine (1), `go.sum` de GS2, proxy altéré (zip `9546d02a…`) ;
  - les sept dérivations ont chacune 1 chemin à construire ;
  - GLN, GLV, GN et GV prennent le proxy altéré `sj2wpjg6…`, celui de T0, T1B et GL ;
  - les sorties de GN (`94191bqf…`) et de GV (`2g7y78s4…`) sous X sont absentes ;
  - ports 18459 et 18460 libres ;
  - `n-gosum.nix` n'a pas changé : pas de C0.
- **npm** :
  - le verrou de la nouvelle copie est celui de `n-npm-fetch3`, et la dérivation de NV0 recalculée est celle de NF0 ;
  - NV2 n'a pas d'attributs structurés, comme NV0. Entre les deux, seules diffèrent les clés `name`, `out` et `preBuild` ;
  - `SSL_CERT_FILE` est le paquet cacert ;
  - les deux chemins de NV2 sont absents.
- **Sonde** : même champ que `n-sri.sh` (`@types/prop-types` 15.7.5) ; F7 fait 128 caractères, sans espace ; le contrôle du montage passe.

**Prédictions** :

*`gomod`*
- **GD** :
  - échec du constructeur, sans « got: » de Nix ; chemin demandé absent et invalide ;
  - « gs-env: GOSUMDB=sum.golang.org https://sumdb.invalid » ;
  - une ligne « verifying module: cloud.google.com/go/auth/oauth2adapt@v0.3.1: … » qui nomme `https://sumdb.invalid/lookup/…` et « no such host » (forme exacte incertaine) ;
  - 0 « checksum mismatch », 0 « SECURITY ERROR », 0 « hash mismatch ». **Issue (b)** ;
  - branche : si le résolveur n'est pas joint depuis la FOD (refus ou délai sur le port 53), c'est le cas d'un résolveur injoignable, noté tel quel.
- **GT** :
  - échec, sans « got: » ; chemin demandé absent et invalide ;
  - trois branches, fixées avant de lancer :
    - prédite : « dial tcp 192.0.2.1:443: i/o timeout », après au moins 30 s. C'est la seule qui figure un pare-feu qui jette les paquets ;
    - « no route to host » ou « network is unreachable » : un autre échec, nommé tel quel ;
    - « connection refused » : identique à GB, n'apporte rien ;
  - 0 « checksum mismatch », 0 « SECURITY ERROR ». **Issue (b)**.
- **GLN** :
  - échec, sans « got: » ; chemin demandé absent et invalide ;
  - « gs-env: » : `GONOSUMDB` = le module, `GOSUMDB` = sum.golang.org, `GOPRIVATE` et `GONOPROXY` vides ;
  - comme GL : « verifying cloud.google.com/go/auth/oauth2adapt@v0.3.1: checksum mismatch », `downloaded: h1:DNRXq2kN…`, `go.sum: h1:BKLDdbWS…`, « SECURITY ERROR » ; 0 « hash mismatch ».
- **GLV** : comme GLN, avec `GOPRIVATE` = le module, `GONOPROXY=none` et `GONOSUMDB` = le module, pris de `GOPRIVATE`.
- **GN** :
  - **code 0** ; 1 ligne « building » ;
  - 0 « checksum mismatch », 0 « SECURITY ERROR », 0 « hash mismatch » ; 0 fichier dans les deux caches de la base de sommes ;
  - « gs-env: » comme GLN ;
  - sortie `94191bqf…` présente et valide, de dériveur la dérivation de GN ; `.ziphash` `h1:DNRXq2kN…` ; zip égal au zip altéré ;
  - **altération acceptée**, au sens du critère ;
  - branche, fixée avant de lancer : si go accepte et que Nix rend un « got: » différent de X, c'est noté comme un écart. Il n'y a pas de second essai dans cette passe.
- **GV** : comme GN, avec la sortie `2g7y78s4…` et le « gs-env: » de GLV.
- **GPX** :
  - échec, sans « got: » ; chemin demandé absent et invalide ;
  - « gs-proxy: HTTPS_PROXY=http://127.0.0.1:18460 » et « https_proxy=http://127.0.0.1:18460 » ; `NO_PROXY` et `no_proxy` définies et vides ; `GOPROXY=https://proxy.golang.org,direct` ;
  - le message de GS2 et de GP : « verifying cloud.google.com/go/auth@v0.24.1-0.20261001053825-dbc26066f70a: checksum mismatch », `downloaded: h1:jW1ZLFy9oa5ai…`, `go.sum: h1:jW1ZLFy9oaBai…`, « SECURITY ERROR » ;
  - proxy : au moins un tunnel, **tous vers proxy.golang.org:443** ; 0 tunnel vers un autre hôte ; 0 « ÉCHEC », 0 « REFUS » ;
  - octets descendants : **relevés, sans prédiction chiffrée**. Pour comparer : les zip de l'ancienne sortie font 373 873 093 octets ;
  - branche de montage : 0 tunnel (go ignore la variable) ou un échec de go sur autre chose, c'est un échec du montage, pas un verdict.

*npm*
- **NV2** :
  - échec sur « hash mismatch », avec un « got: » **égal à celui de NV0** (`sha256-hzMwAy22…`) ; 1 ligne « building » ;
  - « nv-proxy: HTTPS_PROXY=http://127.0.0.1:18461 » et « https_proxy=… » ; les six autres variables définies et vides ;
  - proxy : **au moins un tunnel** ; tous vers registry.yarnpkg.com:443 ou registry.npmjs.org:443, les hôtes des adresses `resolved` ; 0 autre hôte ; 0 « ÉCHEC » ;
  - octets descendants au moins égaux à la taille des contenus du cache de la sortie, où les archives sont gardées telles que reçues ; *(Borné après relecture du conseiller : « telles que reçues » est supposé, non lu dans `cacache.rs`.)*
  - sous le « got: », une sortie présente et valide ; sous l'empreinte fausse, un chemin présent et invalide, comme pour NV0 ;
  - **témoin positif** : code d'échec sur « hash mismatch » avec 0 tunnel est un échec du montage (libcurl n'a pas pris la variable), pas un verdict.

*Sonde des empreintes* (chemins de sortie comparés, comme à la deuxième passe)
- **F4, F5, N4** : les chemins du journal `n-sri-1` (`1vdvv2vq…`, `8wiz5qxg…`, `y3s8bdyp…`).
- **F7 = F4** : les deux jetons collés donnent le chemin du jeton sha1 seul.
- **F8 = F5** : « !!x » collé après « == » est ignoré, bien que hors de l'alphabet base64.
- **N5 = N4** : même chose avec une `derivation` nue.

**Bornes, posées avant de lancer** :
- GD et GT suivent la voie de GB (URL explicite). La voie de GR, sum.golang.org lui-même injoignable par le DNS ou par un pare-feu, reste non mesurée.
- GD mesure un nom inexistant, pas un résolveur injoignable.
- GT mesure une adresse de documentation qui ne répond pas, pas un vrai pare-feu.
- GPX et NV2 sont mesurés eux-mêmes ; ce qu'ils disent de GP et de NV0 se lit par la même dérivation, à la variable de proxy, au nom et au relevé près. Ils ne sont pas mesurés après coup.
- GPX dit la source du module au niveau de l'hôte. Il ne conclut rien sur la base de sommes : avec proxy.golang.org, ses lectures passeraient par le même hôte. Le relevé ne voit ni les adresses complètes ni les contenus.
- La nécessité de la ligne absente sous `GONOSUMDB` et `GOPRIVATE` : GLN et GLV la mesurent, sur ce module.

**Téléchargements et réseau** :
- GD : une résolution de sumdb.invalid, depuis la FOD, par le résolveur de l'hôte ;
- GT : des tentatives de connexion vers 192.0.2.1:443, par la passerelle par défaut, pendant environ 30 s ; rien de téléchargé ;
- GLN, GLV, GN, GV : rien (proxys `file://`, aucune base de sommes consultée d'après L3) ;
- GPX : proxy.golang.org à travers le proxy de banc, jusqu'à environ 374 Mo ;
- NV2 : les archives du verrou, depuis registry.yarnpkg.com et registry.npmjs.org, à travers le proxy de banc ;
- sonde : rien.

**Sur le poste après la passe** :
- **dans le store, sans racine** : les sorties de GN et de GV, environ 358 Mo chacune ; les deux copies de NV2, valide et invalide. GD, GT, GLN, GLV et GPX ne laissent rien ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum6` et `n-npm-fetch4` ;
- l'effacement de ces copies sera demandé au propriétaire après les verdicts.

**À relire avant toute poussée** :
- ce passage, ses verdicts et ses corrections ;
- GN et GV s'ils sont tenus, GV surtout (réglage `GOPRIVATE`) ;
- la lecture des certificats de `prefetch-npm-deps` (L5), un comportement d'outil tiers de la même famille que le constat SRI, qui reste dans git.

**Aucune recommandation.**

## Bornes restantes, troisième passe : verdicts (01/12/2026, 15:53:18 UTC)

**Journaux**, tous sans privilège, de 15:48:48 à 15:51:21 UTC (cadrage commité à 15:48:40 UTC, `ccc497fa`) :

| Essai | Journal | Note |
|---|---|---|
| GD, GT, GLN, GLV, GN, GV, GPX | [cdx-temoin-n-gosum6-1](resultats/cdx-temoin-n-gosum6-1.log) | de 15:48:48 à 15:50:22 UTC |
| NV2 | [cdx-temoin-n-npm-fetch4-1](resultats/cdx-temoin-n-npm-fetch4-1.log) | de 15:48:57 à 15:49:01 UTC, pendant les essais `gomod` (ports distincts) |
| F4, F5, F7, F8, N4, N5 | [cdx-temoin-n-sri2-1](resultats/cdx-temoin-n-sri2-1.log) | de 15:48:50 à 15:48:52 UTC |
| relecture | [cdx-temoin-n-bornes4-relecture-1](resultats/cdx-temoin-n-bornes4-relecture-1.log) et [-2](resultats/cdx-temoin-n-bornes4-relecture-2.log) | sans prédiction, après lecture des verdicts, à 15:50:56 et 15:51:20 UTC : chemins du store, empreintes NAR, et requêtes HEAD et GET sans suivre vers proxy.golang.org (voir l'écart de GPX). `-2` ajoute les trois plus gros zip de l'ancienne sortie ; `-1` est gardé |

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| GD | échec, sans « got: » ; chemin demandé absent et invalide ; `GOSUMDB=sum.golang.org https://sumdb.invalid` ; « verifying module: … » avec `https://sumdb.invalid/lookup/…` et « no such host » ; 0 « checksum mismatch », 0 « SECURITY ERROR », 0 « hash mismatch » | exactement : « go: cloud.google.com/go/auth/oauth2adapt@v0.3.1: verifying module: cloud.google.com/go/auth/oauth2adapt@v0.3.1: Get "https://sumdb.invalid/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1": dial tcp: lookup sumdb.invalid on 127.0.0.53:53: no such host » ; 7 s. Le résolveur a répondu : la branche du résolveur injoignable n'est pas prise | tenu |
| GT | échec, sans « got: » ; chemin demandé absent et invalide ; branche prédite « dial tcp 192.0.2.1:443: i/o timeout » après au moins 30 s ; 0 « checksum mismatch », 0 « SECURITY ERROR » | exactement : « … Get "https://192.0.2.1/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1": dial tcp 192.0.2.1:443: i/o timeout » ; 33 s | tenu (branche prédite) |
| GLN | échec, sans « got: » ; chemin demandé absent et invalide ; `GONOSUMDB` = le module, `GOSUMDB` = sum.golang.org, `GOPRIVATE` et `GONOPROXY` vides ; message de GL ; 0 « hash mismatch » | exactement : « verifying cloud.google.com/go/auth/oauth2adapt@v0.3.1: checksum mismatch », `downloaded: h1:DNRXq2kN…`, `go.sum: h1:BKLDdbWS…`, « SECURITY ERROR » | tenu |
| GLV | comme GLN, avec `GOPRIVATE` = le module, `GONOPROXY=none`, `GONOSUMDB` = le module | exactement | tenu |
| GN | code 0 ; 1 ligne « building » ; 0 « checksum mismatch », 0 « SECURITY ERROR », 0 « hash mismatch » ; 0 fichier de la base de sommes ; `94191bqf…` valide, de dériveur GN ; `.ziphash` `h1:DNRXq2kN…` ; zip égal au zip altéré ; **altération acceptée** | exactement. Empreinte NAR égale à X (relecture, R1) | **tenu : altération acceptée** |
| GV | comme GN, sortie `2g7y78s4…`, « gs-env: » de GLV | exactement. Empreinte NAR égale à X | **tenu : altération acceptée** |
| GPX | échec, sans « got: » ; chemin demandé absent et invalide ; « gs-proxy: » des deux casses vers 127.0.0.1:18460, `NO_PROXY` et `no_proxy` vides ; `GOPROXY=https://proxy.golang.org,direct` ; message de GS2 ; proxy : au moins un tunnel, **tous vers proxy.golang.org:443**, 0 « ÉCHEC », 0 « REFUS » | échec, chemin, variables et message : exactement ; 27 s. Proxy : 17 tunnels ouverts et fermés, **16 vers proxy.golang.org:443 et 1 vers storage.googleapis.com:443** ; 0 « ÉCHEC », 0 « REFUS », 0 « ERREUR » | **écart** (hôtes) |
| NV2 | « hash mismatch », « got: » égal à celui de NV0 ; 1 ligne « building » ; « nv-proxy: » des deux casses vers 127.0.0.1:18461, les six autres définies et vides ; au moins un tunnel, vers registry.yarnpkg.com ou registry.npmjs.org seulement ; 0 « ÉCHEC » ; octets descendants au moins égaux aux contenus du cache ; valide sous le « got: », invalide sous l'empreinte fausse | exactement : `sha256-hzMwAy22…` ; 16 tunnels, 15 vers registry.yarnpkg.com:443 et 1 vers registry.npmjs.org:443 ; 1 029 683 octets descendants, contre 947 124 octets de contenus (66 fichiers) ; valide `wgs30f56…`, invalide `533024jb…` | tenu |
| F4, F5, N4 | les chemins du journal `n-sri-1` | `1vdvv2vq…`, `8wiz5qxg…`, `y3s8bdyp…` | tenu |
| F7 = F4 | les deux jetons collés donnent le chemin du jeton sha1 seul | `1vdvv2vq…` | tenu |
| F8 = F5 | « !!x » collé après « == » est ignoré | `8wiz5qxg…` | tenu |
| N5 = N4 | même chose avec une `derivation` nue | `y3s8bdyp…` | tenu |

**Un écart, GPX** : un tunnel est allé vers storage.googleapis.com, que la prédiction excluait.
- **Relevé** : storage.googleapis.com:443, 1 tunnel, 58 557 146 octets descendants ; proxy.golang.org:443, 16 tunnels, 89 897 338 octets.
- **Relecture, faite après les verdicts, sans prédiction** (R2) :
  - proxy.golang.org renvoie par un 302 vers storage.googleapis.com les trois plus gros zip de l'ancienne sortie (42 à 53 Mo : `yaegi`, `huaweicloud-sdk-go-v3`, `google.golang.org/api`), par HEAD comme par GET ;
  - il sert directement les deux petits zip sondés (200, ou 206 pour une plage).
- **Ce qui en suit** :
  - que le tunnel de GPX soit une telle redirection est **déduit**, non relevé : le proxy de banc ne voit pas les adresses ;
  - aucun hôte d'origine des modules (github.com, cloud.google.com, etc.) n'apparaît. Au niveau de l'hôte, il n'y a pas d'accès direct ; *(Corrigé après relecture du conseiller : le relevé dit seulement qu'**aucun autre hôte n'est passé par le proxy de banc**. Un trafic qui ne prendrait pas la variable, comme du HTTP en clair, git par ssh ou un outil qui l'ignore, ne serait pas vu.)*
  - la prédiction ignorait cette redirection. C'est une erreur du cadrage, pas du montage.

**Ce que la passe établit**, sur ces essais seulement :
- **`gomod`** :
  - **base de sommes injoignable, par la voie de GB** : un nom qui ne se résout pas (GD) et une adresse qui ne répond pas (GT, après le délai de 30 s) font refuser par go la ligne retirée, par « verifying module: … ». C'est l'issue (b). Avec GB (connexion refusée) et GRI (proxy refusé), quatre formes d'une base injoignable donnent le refus ;
  - **altération acceptée sous `GONOSUMDB` (GN) et sous `GOPRIVATE` avec `GONOPROXY=none` (GV)** :
    - ligne absente de `go.sum`, zip altéré, empreinte X relevée par T0 sous `GOSUMDB=off` : go et Nix acceptent ;
    - l'empreinte NAR des deux sorties est X, celle de T0 et de T1B : le contenu ne dépend pas de la façon dont la base est coupée ;
    - la condition « base de sommes coupée » de T1B est donc remplie par l'un des trois réglages, pour ce module ;
  - **ligne d'origine présente** : go refuse le zip altéré sous `GONOSUMDB` (GLN) et sous `GOPRIVATE` (GLV), comme sous `GOSUMDB=off` (GL). La condition de la ligne absente est mesurée comme nécessaire sous les trois réglages ;
  - **GPX** :
    - au niveau de l'hôte, le module vient de proxy.golang.org, avec un tunnel vers storage.googleapis.com, redirection déduite ; *(Corrigé après relecture du conseiller : les téléchargements passés par le proxy de banc vont à ces deux hôtes. GPX ne relie aucun tunnel au module refusé, `cloud.google.com/go/auth` : l'hôte qui l'a servi n'est pas relevé. La relecture R2 montre que proxy.golang.org sert ce zip sans redirection ; ce n'est pas une mesure de GPX.)*
    - volume : 148 454 484 octets descendants, TLS compris (449 331 montants), contre 373 873 093 octets de zip dans l'ancienne sortie. Quels modules ont été pris avant le refus n'est pas relevé ;
    - ce que GPX dit de GP passe par la même dérivation, à la variable de proxy, au nom et au relevé près.
- **npm** : NV2 prend les archives sur le réseau, depuis registry.yarnpkg.com (15 tunnels) et registry.npmjs.org (1), les hôtes des adresses du verrou, avec au moins autant d'octets que le cache en garde. La provenance de NV0 se lit par la même dérivation, au nom, au crochet et à la variable de proxy près.
- **Nix** : le texte collé après le « = » final est ignoré, qu'il soit un second jeton (F7) ou des caractères hors de l'alphabet base64 (F8). Il en va de même avec une `derivation` nue (N5 = N4).

**Bornes** :
- go 1.27.4, un module ; Nix 2.34.9 ; nixpkgs `9de57ddb` ; npm, un scénario ; un seul poste ;
- GD et GT passent par la voie de GB (URL explicite). GD est un nom inexistant, pas un résolveur injoignable ; GT est une adresse de documentation, pas un vrai pare-feu ;
- GPX et NV2 au niveau de l'hôte seulement : ni adresses complètes ni contenus.
- *(Ajouté après relecture du conseiller.)* GPX et NV2 ne voient que le trafic qui passe par le proxy de banc : un trafic qui ignore la variable ne serait pas vu.

**Restent non mesurés**, sans prétendre à l'exhaustivité :
- `gomod` :
  - la voie de GR (sonde `supported`, puis sum.golang.org lui-même) avec sum.golang.org injoignable par le DNS ou par un pare-feu ;
  - un résolveur injoignable ;
  - GPX : la base de sommes (consultée ou non, et par quel hôte), quels modules ont été pris, et le lien entre le tunnel vers storage.googleapis.com et une redirection, déduit.
- yarn 4 : le vrai checksum du paquet privé, borne composée.
- npm : la provenance au niveau de l'adresse (NV2 la donne au niveau de l'hôte).
- *(Ajoutés après relecture du conseiller.)* npm :
  - les certificats non vérifiés par `prefetch-npm-deps` avec une empreinte réelle (L5) : lu, non mesuré ;
  - que le cache garde les archives telles que reçues : supposé, non lu (`cacache.rs`). La prédiction « au moins égaux » de NV2 tient de toute façon.
- *(Quatrième passe, 01/12 : ces points sont repris par « Bornes restantes, quatrième passe ». Le lien avec storage.googleapis.com y reste déduit, et la voie de GR par le DNS ou un pare-feu n'y est mesurée que pour go lancé directement, hors FOD.)*

Ce qui revient au propriétaire ne change pas : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06, `NIX_HASHED_MIRRORS` par l'environnement du démon, la décision sur le constat M2. S'y ajoute la relecture avant toute poussée de GN et GV, de la lecture des certificats de `prefetch-npm-deps` et de l'écart de GPX.

**Sur le poste** (relecture, R1) :
- **dans le store, sans racine** :
  - `gomod` : GN `94191bqf…` et GV `2g7y78s4…`, NAR de 375 448 528 octets chacun, même empreinte X. GD, GT, GLN, GLV et GPX ne laissent rien ;
  - npm : NV2, valide `wgs30f56…` (NAR de 1 081 792 octets) et invalide `533024jb…` (1 001 843 octets selon `du`) ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum6` et `n-npm-fetch4` ;
- rien n'est effacé. L'effacement est demandé au propriétaire.

**Corrigés ou bornés en place** :
- la ligne `gomod` de la synthèse ;
- « Aucune altération acceptée » des bornes restantes ;
- dans la deuxième passe : la phrase des trois conditions, la borne « sous `GOSUMDB=off` seulement », la liste « Restent non mesurés », qui renvoie ici ;
- « Ce que GL établit ».

**À relire avant toute poussée, en plus** : ce passage et son cadrage, GV surtout.

**Aucune recommandation.**

### Corrections après relecture du conseiller (01/12/2026, 15:56:35 UTC)

Les corrections sont faites en place, marquées en italique :
- **GPX** :
  - « pas d'accès direct » disait plus que le relevé. Aucun autre hôte n'est passé par le proxy de banc ; un trafic qui ignore la variable ne serait pas vu. Cette borne vaut aussi pour NV2 et s'ajoute aux « Bornes » ;
  - « le module vient de proxy.golang.org » : GPX ne relie aucun tunnel au module refusé. Les téléchargements passés par le proxy vont à deux hôtes, et l'hôte qui a servi ce module n'est pas relevé.
- **« Environ 374 Mo » de GP**, au cadrage de la deuxième passe (le motif de l'écart, et les téléchargements) : c'était la taille des zip de l'ancienne sortie, écrite comme un fait. Une note renvoie à GPX, qui relève 148 454 484 octets.
- **Lectures portées aux restes** :
  - les certificats non vérifiés par `prefetch-npm-deps` avec une empreinte réelle : lu, non mesuré ;
  - « les archives sont gardées telles que reçues », à la prédiction de NV2 : supposé, non lu.
- **Liste à relire avant toute poussée** : s'y ajoutent les messages des commits `ccc497fa` et `fce29329`, qui nomment GV, `GOPRIVATE` et les altérations acceptées. C'est le traitement déjà fait pour les messages du constat SRI ; les commits ne sont pas réécrits.

**Aucune recommandation.**

### Effacement des copies de banc, sur accord du propriétaire (01/12/2026, 16:00:21 UTC)

**Accord** : « Oui, efface-les », en réponse à : effacer du store les 4 copies de banc de cette passe.

**Journaux** : [cdx-temoin-n-bornes4-nettoyage-sec-1](resultats/cdx-temoin-n-bornes4-nettoyage-sec-1.log) et [-1](resultats/cdx-temoin-n-bornes4-nettoyage-1.log), de 15:59:00 à 15:59:08 UTC, script [`n-bornes4-nettoyage.sh`](cdx-temoins/n-bornes4-nettoyage.sh), sans privilège. Puis un relevé des liens durs, sans prédiction : [cdx-temoin-n-bornes4-liens-1](resultats/cdx-temoin-n-bornes4-liens-1.log), à 15:59:47 UTC, script [`n-bornes4-liens.sh`](cdx-temoins/n-bornes4-liens.sh).

**Liste**, 4 chemins recalculés comme dans la relecture. Le script s'arrête si l'ancienne sortie `ciqkgcyx…`, la source `iqip331m…` ou un proxy altéré y figure. Elle compte :
- GN (`94191bqf…`) et GV (`2g7y78s4…`) ;
- NV2 : la copie valide (`wgs30f56…`) et la copie invalide (`533024jb…`).

**Avant** (mode sec, puis mode lancer) : les 4 présents ; pour les 3 chemins valides, 0 racine et 0 référent hors de la liste.

**Effacement** : `nix-store --delete` sur la liste entière, code 0, « 4 store paths deleted, 1003.2 KiB freed ».
- Le chiffre de Nix est proche de la taille de la seule copie invalide de NV2 (1 001 843 octets selon `du`), et très en dessous d'une sortie de GN ou de GV (NAR de 375 448 528 octets).
- **Relevé après** : tous les fichiers de l'ancienne sortie, gardée, ont au moins 4 liens durs (2 554 fichiers, 374 328 774 octets, à 4 liens) ; un zip a le même inode dans l'ancienne sortie et dans la sortie de GS1, gardée elle aussi.
- Que les fichiers de GN et de GV aient partagé ces inodes, d'où le peu d'octets libérés, est déduit, non relevé : les deux sorties étaient effacées avant le relevé.

**Après** : les 4 absents. L'ancienne sortie, la source et les quatre proxys altérés sont présents et valides.
- Place utilisée du système de fichiers du store : 101 708 Mo avant, 101 691 Mo après (`df`). Ce système de fichiers change aussi hors de ces essais : l'écart n'est pas attribué à l'effacement seul.

**Gardés** :
- les entrées ;
- les proxys altérés, les sources au `go.sum` changé, les dérivations ;
- la sortie de GS1 et les restes des passes plus anciennes ;
- les dossiers de `~/.cache/supply-chain-argo-l3/cdx-temoins/` (`n-gosum6` et `n-npm-fetch4` compris).

**Borné en place** : l'explication de l'écart au premier effacement (bornes restantes, deuxième passe), qui reçoit l'autre lecture que permet ce relevé.

**Aucune recommandation.**

## Bornes restantes, quatrième passe : cadrage et prédictions (01/12/2026, 18:09:44 UTC)

**Lecture de la demande** : « continue », après la compaction de la session. Comme les fois précédentes, c'est lu comme : mesurer, sans privilège, la liste « Restent non mesurés » des verdicts de la troisième passe, et rien d'autre. Ce qui revient au propriétaire reste à lui. Le plan a été relu par le conseiller avant d'écrire les scripts ; ses corrections sont reprises ci-dessous.

**Bornes reprises** :

| Essai | Borne | Script |
|---|---|---|
| GRJ | `gomod` : voie de GR, sum.golang.org qui ne répond pas, dans la FOD (figure d'un pare-feu qui jette, posée au niveau d'un proxy) | [`n-gosum7.sh`](cdx-temoins/n-gosum7.sh), [`n-gosum.nix`](cdx-temoins/n-gosum.nix) sans changement, [`proxy-filtre.py`](cdx-temoins/proxy-filtre.py) |
| GR0, GRF, GRS, GRT, GRN | `gomod` : voie de GR avec sum.golang.org injoignable par le DNS ou par un pare-feu, et un résolveur injoignable ; **go lancé directement, hors FOD** | [`n-gosum7-direct.sh`](cdx-temoins/n-gosum7-direct.sh), [`n-gosum7-dedans.sh`](cdx-temoins/n-gosum7-dedans.sh), [`dns-nxdomain.py`](cdx-temoins/dns-nxdomain.py) |
| GPY | `gomod` : pour GPX, la base de sommes (consultée ou non), les modules pris avant le refus, le lien entre le tunnel vers storage.googleapis.com et une redirection | `n-gosum7.sh`, [`proxy-journal.py`](cdx-temoins/proxy-journal.py) |
| NV3, NV4 | npm : certificats non vérifiés par `prefetch-npm-deps` avec une empreinte réelle ; provenance au niveau de l'adresse ; forme du cache | [`n-npm-fetch5.sh`](cdx-temoins/n-npm-fetch5.sh), [`npm-fetch-proxy.nix`](cdx-temoins/npm-fetch-proxy.nix) sans changement, [`proxy-mitm.py`](cdx-temoins/proxy-mitm.py), [`npm-mitm-analyse.py`](cdx-temoins/npm-mitm-analyse.py) |
| — | yarn 4 : le vrai checksum du paquet privé | **non lancé**, sans changement : borne composée |

**Pourquoi go est lancé hors de la FOD pour le DNS et le pare-feu** :
- la FOD prend le réseau et le résolveur de l'hôte. Changer le résolveur du poste ou poser un pare-feu demande un privilège ;
- un pare-feu sans privilège ne figure pas un pare-feu qui jette : selon le conseiller, une règle nft qui jette en sortie rend EPERM à l'appelant, pas un silence (non mesuré ici). nft n'est donc pas employé ;
- un espace de noms utilisateur, lui, ne demande pas de privilège. Un espace de montage y remplace `/etc/hosts`, `/etc/resolv.conf` et `/etc/nsswitch.conf` pour les seuls processus de l'espace ; un espace réseau neuf y porte un faux résolveur. Le démon de Nix ne construit pas la FOD dans ces espaces.
- Les essais directs mesurent donc **le binaire go 1.27.4 avec l'environnement que la FOD relève**, pas la FOD. GR0 en est le témoin positif.

**Bancs écrits pour cette passe** :
- **`proxy-filtre.py`** : comme `proxy-journal.py` (127.0.0.1 seulement, CONNECT seulement, 405, 502), sauf pour une cible nommée. Pour elle, il lit le CONNECT, ne répond jamais et garde la connexion. Il note « RETENU » à la réception, puis « ABANDON » quand le client ferme, avec la durée de la retenue et les octets reçus. Au-delà de 900 s, il note « PLAFOND » et ferme.
- **`dns-nxdomain.py`** : écoute en UDP sur 127.0.0.1:53 dans un espace réseau neuf. Il répond NXDOMAIN à toute question et la note.
- **`proxy-mitm.py`** : termine le TLS du client sous un certificat de banc auto-signé.
  - Le certificat est en EC P-256, avec les SAN `registry.yarnpkg.com` et `registry.npmjs.org`. openssl le refait à chaque lancement sous `~/.cache` (dossier 700, clé 600). Ni le certificat ni la clé ne vont dans git ou dans un journal.
  - Vers l'amont, il ouvre sa propre connexion TLS, vérifiée par le magasin du poste avec le nom d'hôte. Les deux côtés sont en ALPN http/1.1 seulement.
  - Il relaie requêtes et réponses telles quelles et note :
    - CONNECT ;
    - REQ : méthode, hôte, chemin sans partie requête, `Accept-Encoding` ;
    - RÉP : statut, longueur, `Content-Encoding`, sha1 et sha512 du corps tel que reçu (découpage chunked retiré, aucun décodage) ;
    - RUPTURE, ÉCHEC 502, REFUS 405.
  - La connexion amont n'est ouverte qu'après une requête lue : un client qui refuse le certificat ne fait rien sortir.
- **`npm-mitm-analyse.py`** : lit ce journal face au verrou et au cache de la sortie, sans rien changer.

**Lu avant les prédictions** :
- **Sources** : le journal [cdx-temoin-n-bornes5-lecture-1](resultats/cdx-temoin-n-bornes5-lecture-1.log) (16:20:01 UTC, commit `34b1a0d6`), et les lectures ajoutées aux passages à sec `n-gosum7-sec-2` et `n-gosum7-direct-sec-2`.
- **go -x** (L1, puis `n-gosum7-sec-2`) :
  - « # get <adresse> » est écrit avant la requête (`web/http.go`, l. 111 et 112) ;
  - l'issue s'écrit « # get <adresse>: <statut> (<durée>) » (l. 254 et 255), ou « # get <adresse>: <erreur> » (l. 198 et 199) ;
  - l'adresse écrite est **celle demandée** (l. 196). go suit une redirection sans l'écrire (l. 55 à 76) ;
  - le schéma `file://` rend la main avant toute ligne (l. 81 à 83).
- **CONNECT** (L2, puis `n-gosum7-sec-2`) :
  - go attend la réponse au CONNECT pendant au plus une minute (`net/http/transport.go`, l. 1995) ;
  - au terme de ce délai, il rend l'erreur du contexte, sans préfixe « proxyconnect » (l. 2015 à 2019) ;
  - une réponse autre que 200 donne son texte (l. 2036 à 2042).
- **initBase** (L3) :
  - go sonde `/sumdb/<nom>/supported` sur chaque proxy ;
  - un 200 désigne ce proxy seul, sans repli ;
  - un 404 ou un 410 fait passer au suivant. Quand il n'en reste aucun, go joint la base directement (`modfetch/sumdb.go`, l. 185 à 225).
- **FOD goModules** (L4) :
  - attributs structurés (`module.nix`, l. 103) et `env = finalAttrs.env` (l. 119) ;
  - `go mod download` (l. 160) ;
  - `GOFLAGS` vaut « -trimpath » par défaut (l. 240 à 250). `envSup` le remplace : le passage à sec le relève.
- **prefetch-npm-deps** (L5) :
  - si `SSL_CERT_FILE` n'existe pas et que `outputHash` est posé, l'outil ne pose que `DANGER_ACCEPT_INVALID_CERTS`, aucune option sur le nom d'hôte (`src/util.rs`, l. 40 à 51) ;
  - une erreur réseau ou de délai est transitoire et reprise avec un recul exponentiel ; toute autre erreur est définitive (l. 77 à 96). **Comment isahc classe un refus de certificat n'est pas lu** : sa source n'est pas dans le store. *(Lu à la cinquième passe, à l'étiquette GitHub d'isahc 1.7.2 : `BadServerCertificate`, ni réseau ni délai, donc définitif ; lecture N3.)* La durée maximale des reprises n'est pas lue non plus ;
  - l'archive est le corps rendu par `get_url_body_with_retry` (`src/parse/mod.rs`, l. 189 à 191) ;
  - `put` écrit le corps tel quel, sous un chemin tiré de l'intégrité du verrou, sans le hacher (`src/cacache.rs`, l. 62 à 104). Sur le conseil du conseiller, on n'en tire rien sur une vérification faite ailleurs *(cinquième passe : aucune comparaison d'intégrité à la récupération, lecture P ; mesuré par NV5)* ;
  - `NPM_FETCHER_VERSION` vaut 1 par défaut : les archives seules, sans packuments (`src/main.rs`, l. 470 à 474).
- **Le poste** (L6, puis `n-gosum7-direct-sec-2`) :
  - sur le port 53, 127.0.0.53 et 127.0.0.54 écoutent, rien sur 127.0.0.1. Sept autres adresses écoutent, aucune en joker ;
  - `/etc/resolv.conf` est un lien vers `stub-resolv.conf`. La ligne `hosts` de `/etc/nsswitch.conf` est « files mdns4_minimal [NOTFOUND=return] dns mymachines » ;
  - `unshare -rm` et `unshare -rmn` fonctionnent sans privilège.
- **Résolveur de go 1.27.4** (`n-gosum7-direct-sec-2`) :
  - go est construit avec `CGO_ENABLED=0` : son propre résolveur lit `nsswitch.conf`, `hosts` et `resolv.conf` ;
  - il lit les fichiers d'abord et n'interroge pas le DNS quand `hosts` donne une adresse (`net/dnsclient_unix.go`, l. 638 à 655) ;
  - par défaut, il attend 5 s et essaie 2 fois (`net/dnsconfig_unix.go`, l. 19 à 24) ;
  - un NXDOMAIN donne `errNoSuchHost` (`net/dnsclient_unix.go`, l. 222 à 227).
- **Volumes de référence** (L7) :
  - le verrou de NY a 72 adresses `resolved`, dont 66 distinctes. Ses intégrités : 71 en sha1, 1 en sha512 ; *(Corrigé après les verdicts : L7 ne comptait que le premier jeton de chaque intégrité. 71 entrées en ont deux, sha1 puis sha512, et 1 n'a que sha512 ; relecture `n-bornes5-relecture-1`, R3.)*
  - l'ancienne sortie proxyVendor a quatre zip de plus de 30 Mo : 40 557 599, 42 134 044, 51 206 377 et 52 792 091 octets.

**Critère, fixé avant de lancer** : celui du cadrage `267c09ae`. Aucun essai de cette passe ne sert un contenu altéré :
- GRJ et les essais directs servent le zip d'origine, ligne absente ;
- NV3 et NV4 passent les archives des registres à travers le proxy de banc.

Une réussite de NV3 ne serait donc pas une altération acceptée ; un corps non conforme à l'intégrité du verrou serait un écart.

**Passages à sec** (journaux `n-gosum7-sec-1` et `-2`, `n-gosum7-direct-sec-1`, `-2` et `-3`, `n-npm-fetch5-sec-1` et `-2`, de 17:57:05 à 18:00:05 UTC, tous de code 0) :
- **`gomod` dans la FOD** :
  - GRI et GPX, recalculées, sont égales aux dérivations des journaux `n-gosum4-1` et `n-gosum6-1` ;
  - GRJ ne diffère de GRI que par `GOFLAGS` (« -trimpath -x »), `HTTPS_PROXY` (vers 127.0.0.1:18463), le nom et la sortie. GPY ne diffère de GPX que par `GOFLAGS`, les deux variables de proxy (vers 127.0.0.1:18464), le nom et la sortie ;
  - un chemin à construire chacune ; chemins demandés absents ; ports libres ;
  - témoins de `proxy-filtre.py`, sans réseau :
    - vers la cible retenue, `curl --max-time 3` rend le code 28, avec « RETENU » puis « ABANDON … durée 3.0 s reçus 0 » ;
    - vers un port fermé non retenu : 502 et « ÉCHEC » ;
    - un GET : 405.
  - `proxy-journal.py` : 502 vers un port fermé.
- **go lancé directement** :
  - go 1.27.4, GOROOT dans le store sous `env -i`, `CGO_ENABLED=0` ;
  - l'ancienne sortie a les `.info`, `.mod` et `.zip` du module, et pas de sonde `supported` ;
  - le go.sum de GR n'a, pour ce module, que la ligne `/go.mod`. Celui d'origine a les deux lignes ;
  - `/etc/hosts` du poste est un fichier, sans sum.golang.org ;
  - **S1** : go dans un espace réseau neuf, avec le go.sum d'origine. Code 0, 0 ligne « # get », zip en cache, 0 fichier de la base de sommes : le montage tient, sans réseau ;
  - **S2** : avec le faux DNS, `getent hosts` rend le code 2, et le faux DNS note deux questions sur sum.golang.org (A et AAAA) ;
  - **S3** : le fichier hosts de GRF donne 192.0.2.1. **S4** : le resolv.conf de GRS rend le code 2 ;
  - les fichiers du poste sont inchangés après.
  - **Trois corrections du montage**, sur les témoins seulement :
    - au passage `-sec-1`, S3 lançait `getent hosts`. Il demande d'abord IPv6, et sa question est **partie au résolveur du poste**, qui a rendu une adresse AAAA : une question DNS sur le réseau pendant un passage dit à sec. S3 et S4 passent à `getent ahostsv4` ;
    - au passage `-sec-2`, `getent ahostsv4` n'envoie aucune question dans un espace réseau neuf (AI_ADDRCONFIG, déduit, non lu dans la glibc). S2 revient à `getent hosts`, sans réseau dans cet espace. Le passage `-sec-3` est conforme ;
    - au passage `-sec-1`, le GOROOT écrit venait de l'environnement de mise du poste. Il est relevé sous `env -i` depuis `-sec-2`.
- **npm** :
  - la copie du verrou est celle de `n-npm-fetch3` ;
  - NV0 et NV2, recalculées, sont celles des journaux ;
  - NV3 ne diffère de NV2 que par `SSL_CERT_FILE`, `hash`, `outputHash`, `buildPhase` (qui passe `outputHash` à `prefetch-npm-deps`), `preBuild` (port du proxy), le nom et la sortie. NV4 ne diffère de NV2 que par `preBuild`, le nom et la sortie ;
  - le `SSL_CERT_FILE` de NV3 est `/no-cert-file.crt`, absent du poste. Qu'il soit absent du bac à sable est déduit. Celui de NV4 est le paquet cacert ;
  - la sortie de NV3 sous NH et le chemin demandé de NV4 sont absents ;
  - le certificat de banc a les deux SAN et `CA:TRUE` ;
  - **témoins sans réseau**, dans un espace réseau neuf :
    - T1, avec `--cacert` : la poignée de main aboutit, la requête est lue, l'amont ne se résout pas, et le proxy rend 502 ;
    - T2, sans `--cacert` : curl rend le code 60, « OpenSSL verify result: self-signed certificate (18) », et le proxy ne reçoit aucune requête ;
    - T3, un GET en clair : 405.
  - **Correction du banc** : curl vérifie le certificat **après** la poignée de main, qui aboutit donc côté proxy. Son refus se lit comme une rupture sans requête. Au passage `-sec-1`, le proxy le notait « ERREUR ConnectionResetError ». La ligne « RUPTURE … après 0 requêtes » est ajoutée, et le passage `-sec-2` est conforme.

**Prédictions** :

*`gomod`, dans la FOD*
- **GRJ** :
  - échec du constructeur, sans « got: » ; chemin demandé absent et invalide ; 1 ligne « building » ; aucune ligne « gs-sumdb: » ;
  - « gs-proxy: HTTPS_PROXY=http://127.0.0.1:18463 », les trois autres variables définies et vides ;
  - « gs-env: » : `GOFLAGS=-trimpath -x`, `GOPROXY` = l'ancienne sortie seule, `GOSUMDB=sum.golang.org` ;
  - lignes « # get » :
    - 0 vers `/sumdb/sum.golang.org/supported` (schéma `file://`, L1) ;
    - exactement une demande `# get https://sum.golang.org/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1`, et une issue « …: Get "https://sum.golang.org/lookup/…": context deadline exceeded » (forme incertaine) ;
    - 0 vers un autre hôte ;
  - message : « verifying module: cloud.google.com/go/auth/oauth2adapt@v0.3.1: Get "https://sum.golang.org/lookup/…": context deadline exceeded » (forme incertaine) ;
  - 0 « proxyconnect », 0 « Bad Gateway », 0 « checksum mismatch », 0 « SECURITY ERROR » ;
  - durée d'au moins 60 s ;
  - `proxy-filtre.py` : 1 « RETENU sum.golang.org:443 », puis 1 « ABANDON » après une durée comprise entre 59 et 61 s, 0 octet reçu ; 0 tunnel ouvert, 0 « ÉCHEC », 0 « REFUS », 0 « PLAFOND » ;
  - **issue (b)** : go refuse la ligne retirée ;
  - branche de montage, fixée avant de lancer : 0 « RETENU » ou un « # get » vers un autre hôte veut dire que go n'a pas pris le proxy. C'est un échec du montage, pas un verdict.
- **GPY** :
  - comme GPX : échec, sans « got: » ; chemin demandé absent et invalide ;
  - « gs-proxy: » des deux casses vers 127.0.0.1:18464, `NO_PROXY` et `no_proxy` définies et vides ; « gs-env: GOFLAGS=-trimpath -x » ;
  - le message de GS2 : « verifying cloud.google.com/go/auth@v0.24.1-0.20261001053825-dbc26066f70a: checksum mismatch », `downloaded: h1:jW1ZLFy9oa5ai…`, `go.sum: h1:jW1ZLFy9oaBai…`, « SECURITY ERROR » ;
  - lignes « # get » :
    - au moins une, toutes vers `https://proxy.golang.org/`. 0 vers un autre hôte ;
    - **0 vers `/sumdb/`** : le go.sum de GS2 a toutes ses lignes, et go ne sonde la base que pour une ligne à demander ;
  - le zip du module refusé : une demande, et une issue « 200 OK ». La relecture R2 de la troisième passe le voyait servi sans redirection ;
  - statuts des issues, modules pris avant le refus, zip de plus de 30 Mo rendus 200 : **relevés, sans prédiction chiffrée** ;
  - proxy : tunnels vers proxy.golang.org:443 ; vers storage.googleapis.com:443, relevé sans prédiction (un tunnel en GPX) ; 0 « ÉCHEC », 0 « REFUS » ;
  - **lien avec storage.googleapis.com** : go n'écrit pas les redirections (L1). Les octets descendants d'un tel tunnel sont comparés aux tailles des zip de plus de 30 Mo rendus 200. Le lien reste déduit, borné par ces tailles ;
  - branche de montage : 0 ligne « # get » veut dire que `GOFLAGS` n'a pas été pris. C'est un échec du montage, pas un verdict.

*`gomod`, go lancé directement* : `env -i`, l'environnement de la FOD, le go.sum de GR (ligne du zip absente), « hosts: files dns » dans chaque espace, un GOPATH neuf effacé après chaque relevé.
- **GR0**, témoin positif :
  - code 0 ;
  - la demande `# get https://sum.golang.org/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1`, puis son issue « 200 OK » ;
  - au moins une « # get » vers `https://sum.golang.org/tile/`, sans compte prédit ; 0 vers un autre hôte ; 0 « verifying » en erreur ;
  - au moins un fichier dans chacun des deux caches de la base de sommes ; zip présent dans le cache ;
  - la ligne h1 du zip ajoutée ou non au go.sum : relevée, sans prédiction ;
  - **branche de montage** : 0 demande vers `lookup`, ou un échec, et les quatre essais qui suivent ne valent rien.
- **GRF** :
  - échec ; une demande vers `lookup`, et une issue « …: dial tcp 192.0.2.1:443: i/o timeout » ;
  - « verifying module: … dial tcp 192.0.2.1:443: i/o timeout » ;
  - au moins 30 s ;
  - 0 « no such host », 0 « connection refused ». « no route to host » ou « network is unreachable » seraient un autre échec, nommé tel quel ;
  - zip en cache après l'échec : relevé, sans prédiction.
- **GRS** :
  - échec ; « lookup sum.golang.org on 127.0.0.1:53: » suivi d'une erreur de lecture UDP qui finit par « connection refused » (forme incertaine ; l'adresse locale est masquée) ;
  - moins de 5 s ; 0 « i/o timeout ».
- **GRT** :
  - échec ; « lookup sum.golang.org on 192.0.2.1:53: » suivi d'une erreur de lecture qui finit par « i/o timeout » (forme incertaine) ;
  - au moins 10 s (2 essais de 5 s) ; 0 « connection refused ».
- **GRN** :
  - échec ; « lookup sum.golang.org on 127.0.0.1:53: no such host » ; moins de 5 s ;
  - le faux DNS note au moins une question, toutes sur sum.golang.org ; 0 illisible.
- GRF, GRS, GRT et GRN : 0 « checksum mismatch », 0 « SECURITY ERROR ». **Issue (b)** : go refuse la ligne retirée.

*npm*
- **Témoins avec réseau, avant NV3** :
  - T4, avec `--cacert`, sur l'archive du verrou servie par registry.npmjs.org : code 0, statut 200, et le corps reçu par curl égal à l'intégrité sha512 du verrou. Le proxy note 1 REQ et 1 RÉP 200, de corps conforme ;
  - T5, sans `--cacert` : code 60, et « RUPTURE … après 0 requêtes » ;
  - **branche de montage** : un échec de T4 rendrait NV3 et NV4 sans valeur.
- **NV3** :
  - code 0 ; 1 ligne « building » ; sortie sous NH présente et valide, de dériveur NV3 ;
  - « nv-proxy: HTTPS_PROXY=http://127.0.0.1:18462 » et `https_proxy` pareil, les six autres définies et vides ;
  - proxy :
    - CONNECT vers registry.yarnpkg.com:443 et registry.npmjs.org:443 seulement ;
    - 0 « RUPTURE … après 0 requêtes », 0 « ÉCHEC », 0 « REFUS », 0 « TLS-CLIENT-ÉCHEC » ;
    - REQ toutes en GET ;
    - les chemins demandés sont exactement les 66 adresses distinctes du verrou : 0 non demandée, 0 hors du verrou. Le nombre de REQ est relevé (entre 66 et 72) ;
    - RÉP toutes en 200. Les encodages sont relevés, sans prédiction ;
  - corps reçus conformes à l'intégrité du verrou : **66 sur 66** ;
  - cache : 66 fichiers. Pour 66, l'empreinte est égale au chemin (« conforme au verrou ») ; pour 66, elle est égale à celle d'un corps reçu par le proxy (« tel que reçu ») ;
  - **ce que NV3 mesure** : avec une empreinte réelle, `prefetch-npm-deps` accepte un certificat qu'il ne peut pas vérifier (lecture L5). Les adresses demandées et les corps reçus deviennent visibles ;
  - branches, fixées avant de lancer :
    - un refus de certificat infirme la lecture L5 : c'est un écart ;
    - un « hash mismatch » ou un corps non conforme est un écart (proxy ou cache) ;
    - un `Content-Encoding` présent rend la comparaison des corps sans objet. C'est noté, pas un verdict.
- **NV4** :
  - échec du constructeur, sans « got: », 0 « hash mismatch » ; chemin demandé absent et invalide ; 1 ligne « building » ;
  - un message de `prefetch-npm-deps` « couldn't fetch … » avec une erreur de certificat (forme incertaine) ;
  - proxy : au moins un CONNECT ; **0 REQ**, 0 RÉP ; au moins une rupture sans requête ;
  - durée : sans prédiction. Si isahc tient le refus pour transitoire, l'outil reprend jusqu'à sa durée maximale, non lue. La garde de 960 s arrête l'essai : le code 124 est noté « garde atteinte ».

**Bornes, posées avant de lancer** :
- GRJ figure le pare-feu au niveau du proxy : le CONNECT reste sans réponse. Ce n'est pas un paquet IP jeté.
- Les essais directs sont **go 1.27.4 lancé directement** :
  - avec l'environnement que la FOD relève, sans le bac à sable de Nix ;
  - avec « hosts: files dns », et non la ligne du poste.
  Ce qu'ils disent de la FOD passe par ce binaire et cet environnement.
- GRF et GRT emploient une adresse de documentation qui ne répond pas, pas les vraies adresses de sum.golang.org derrière un pare-feu.
- GRN est un NXDOMAIN rendu par un faux résolveur, dans un espace sans aucun réseau.
- GPY : go n'écrit pas les redirections. Le lien avec storage.googleapis.com reste déduit, borné par les tailles.
- NV3 et NV4 : un scénario ; les SAN du certificat de banc correspondent aux hôtes. Un certificat au mauvais nom n'est pas mesuré : `util.rs` n'a pas d'option sur le nom d'hôte, et le contrôle du nom par libcurl n'est pas lu. L'amont du proxy est vérifié par le magasin du poste, en HTTP/1.1 seulement.

**Téléchargements et réseau** :
- GRJ : rien ne sort (sum.golang.org est retenu par le proxy, et le proxy de modules est en `file://`) ;
- GPY : proxy.golang.org, et storage.googleapis.com s'il y a redirection, à travers `proxy-journal.py`. GPX en a reçu 148 454 484 octets ;
- GR0 : sum.golang.org (`lookup` et quelques tuiles), par le résolveur du poste ;
- GRF : des tentatives de connexion vers 192.0.2.1:443 pendant environ 30 s ;
- GRS : la boucle locale seule ;
- GRT : des questions DNS vers 192.0.2.1:53 pendant environ 10 s ;
- GRN : rien (espace réseau neuf) ;
- T4 : une archive du verrou depuis registry.npmjs.org. T5 : rien ne sort (le refus précède toute requête) ;
- NV3 : les archives du verrou, depuis les deux registres, à travers le proxy à terminaison TLS ;
- NV4 : rien ne sort si le refus précède toute requête ;
- passages à sec : une question DNS (AAAA, sum.golang.org) par le résolveur du poste, au passage `n-gosum7-direct-sec-1` (S3, corrigé).

**Sur le poste après la passe** :
- **dans le store, sans racine** : la sortie valide de NV3 sous NH, de l'ordre du Mo. GRJ, GPY et NV4 ne laissent rien ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum7`, `n-gosum7-direct` (sorties et fichiers ; les dossiers d'essai sont effacés après chaque relevé) et `n-npm-fetch5`, avec le certificat et la clé de banc ;
- la clé de banc et les copies seront traitées après les verdicts : effacement de mes dossiers de banc, et effacement de la sortie de NV3 demandé au propriétaire.

**À relire avant toute poussée** :
- ce passage, ses verdicts et ses corrections ;
- NV3 s'il est tenu : un comportement d'outil tiers (certificat non vérifié avec une empreinte réelle), de la famille de la lecture des certificats de la troisième passe, qui reste dans git ;
- les messages des commits de cette passe.

**Aucune recommandation.**

## Bornes restantes, quatrième passe : verdicts (01/12/2026, 18:15:45 UTC)

**Journaux**, tous sans privilège, de 18:10:08 à 18:11:45 UTC (cadrage commité à 18:10:01 UTC, `de4a35b8`) :

| Essai | Journal | Note |
|---|---|---|
| GRJ, GPY | [cdx-temoin-n-gosum7-1](resultats/cdx-temoin-n-gosum7-1.log) | GRJ de 18:10:17 à 18:11:22 UTC, GPY de 18:11:22 à 18:11:45 UTC |
| GR0, GRF, GRS, GRT, GRN | [cdx-temoin-n-gosum7-direct-1](resultats/cdx-temoin-n-gosum7-direct-1.log) | de 18:10:10 à 18:10:51 UTC, pendant GRJ (ports et espaces distincts) |
| T4, T5, NV3, NV4 | [cdx-temoin-n-npm-fetch5-1](resultats/cdx-temoin-n-npm-fetch5-1.log) | de 18:10:12 à 18:10:21 UTC, pendant GRJ (port distinct) ; T4 et T5 à 18:10:16 UTC |
| relecture | [cdx-temoin-n-bornes5-relecture-1](resultats/cdx-temoin-n-bornes5-relecture-1.log) | sans prédiction, après lecture des verdicts, à 18:13:31 UTC : store, ligne d'issue de go -x, jetons d'intégrité du verrou, détail de GPY et de GRJ |

Dans les relevés des essais directs, le compte « dont lookup » compte des **lignes** : une demande et son issue font 2.

| Essai | Prédit | Mesuré | Verdict |
|---|---|---|---|
| GRJ | échec, sans « got: » ; chemin demandé absent et invalide ; 1 « building » ; « gs-proxy: » et « gs-env: » prédits ; 0 « # get » vers `supported` ; **exactement une** demande `lookup` et une issue « context deadline exceeded » ; 0 autre hôte ; « verifying module: … context deadline exceeded » ; 0 « proxyconnect », 0 « Bad Gateway », 0 « checksum mismatch », 0 « SECURITY ERROR » ; au moins 60 s ; 1 RETENU, 1 ABANDON entre 59 et 61 s, 0 octet ; issue (b) | tout, exactement, sauf **deux** demandes `lookup`, chacune avec son issue « Get "https://sum.golang.org/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1": context deadline exceeded ». *(Corrigé après relecture du conseiller : **une** demande et son issue. Les deux autres lignes sont la fin du journal que Nix répète dans son message d'erreur ; le relevé les comptait aussi. Relecture `n-bornes5-relecture2-1`, Q1.)* Message : « go: cloud.google.com/go/auth/oauth2adapt@v0.3.1: verifying module: cloud.google.com/go/auth/oauth2adapt@v0.3.1: Get "https://sum.golang.org/lookup/cloud.google.com/go/auth/oauth2adapt@v0.3.1": context deadline exceeded » ; 64 s ; proxy : 1 RETENU, 1 ABANDON après 60.1 s, 0 octet reçu | **tenu, avec un écart** (compte des demandes) *(corrigé : **tenu**, l'écart était une erreur de relevé)* |
| GPY | comme GPX ; « gs-env: GOFLAGS=-trimpath -x » ; au moins une « # get », toutes vers proxy.golang.org ; **0 vers `/sumdb/`** ; zip du module refusé : demande et « 200 OK » ; storage.googleapis.com relevé ; 0 « ÉCHEC », 0 « REFUS » | exactement : 4 097 lignes « # get », toutes vers proxy.golang.org, 0 vers `/sumdb/`. Demandes : 410 `.info`, 1 501 `.mod`, 141 `.zip`. Issues : 2 045, toutes « 200 OK ». *(Corrigé après relecture du conseiller : ces comptes prenaient aussi les 15 lignes de la fin du journal répétée par Nix. Sur les lignes de go seules : 4 082 lignes, 2 043 demandes (410 `.info`, 1 501 `.mod`, 132 `.zip`), 2 039 issues, toutes « 200 OK » ; Q2.)* Le zip du module refusé : demandé, « 200 OK ». Proxy : 16 tunnels vers proxy.golang.org:443 (88 791 966 octets descendants), 1 vers storage.googleapis.com:443 (6 173 860) ; 0 « ÉCHEC », 0 « REFUS » ; 22 s | tenu |
| GR0 | code 0 ; demande `lookup` et « 200 OK » ; au moins une « # get » vers `/tile/` ; 0 autre hôte ; caches de la base non vides ; zip en cache | exactement : « 200 OK (0.107s) » ; 6 tuiles, toutes « 200 OK » ; 1 et 7 fichiers dans les deux caches ; zip présent. La ligne h1 du zip n'est **pas** ajoutée au go.sum (relevé) | tenu |
| GRF | échec ; « dial tcp 192.0.2.1:443: i/o timeout » ; au moins 30 s ; 0 « no such host », 0 « connection refused » | exactement ; 30 s. Zip absent du cache après l'échec (relevé) | tenu |
| GRS | échec ; « lookup sum.golang.org on 127.0.0.1:53: » puis une lecture UDP « connection refused » ; moins de 5 s ; 0 « i/o timeout » | exactement : « dial tcp: lookup sum.golang.org on 127.0.0.1:53: read udp <adresse locale>->127.0.0.1:53: read: connection refused » ; 0 s | tenu |
| GRT | échec ; « lookup sum.golang.org on 192.0.2.1:53: » puis « i/o timeout » ; au moins 10 s ; 0 « connection refused » | exactement : « … read udp <adresse locale>->192.0.2.1:53: i/o timeout » ; 10 s | tenu |
| GRN | échec ; « lookup sum.golang.org on 127.0.0.1:53: no such host » ; moins de 5 s ; au moins une question, toutes sur sum.golang.org | exactement ; 0 s ; 2 questions (A et AAAA) | tenu |
| T4 | code 0, 200, corps conforme au sha512 du verrou ; 1 REQ, 1 RÉP conforme | exactement (`debug-4.3.4.tgz`) | tenu |
| T5 | code 60 ; rupture sans requête | exactement : « RUPTURE … après 0 requêtes (ConnectionResetError) » | tenu |
| NV3 | code 0 ; 1 « building » ; sortie sous NH valide, de dériveur NV3 ; « nv-proxy: » prédits ; CONNECT vers les deux registres seulement ; 0 rupture sans requête, 0 « ÉCHEC », 0 « REFUS » ; REQ en GET, entre 66 et 72 ; chemins = les 66 adresses du verrou ; RÉP en 200 ; corps conformes 66 sur 66 ; cache : 66 fichiers, 66 égaux à leur chemin, 66 égaux à un corps reçu | exactement : 17 CONNECT (16 vers registry.yarnpkg.com, 1 vers registry.npmjs.org) ; 66 REQ, `Accept-Encoding: deflate,gzip,br,zstd` ; 66 RÉP en 200, sans `Content-Encoding` ; 66 corps conformes, pour chaque jeton de l'intégrité ; cache : 66 fichiers sous sha512, 947 124 octets ; 2 s | tenu |
| NV4 | échec, sans « got: », 0 « hash mismatch » ; **chemin demandé absent** et invalide ; 1 « building » ; « couldn't fetch … » avec une erreur de certificat ; au moins un CONNECT, 0 REQ, 0 RÉP, au moins une rupture sans requête ; durée sans prédiction | tout, sauf le chemin demandé, **présent** et invalide. Message : « couldn't fetch node_modules/debug at https://registry.npmjs.org/debug/-/debug-4.3.4.tgz: the server certificate could not be validated », puis « [60] SSL peer certificate or SSH remote key was not OK » ; 16 CONNECT, 16 ruptures sans requête ; 2 s, garde non atteinte | **tenu, avec un écart** (état du store) |

**Trois écarts**, et une erreur du cadrage : *(Corrigé après relecture du conseiller : la liste compte un écart, NV4, une erreur de relevé, GRJ, et une erreur du cadrage, L7.)*
- **GRJ, deux demandes `lookup`** au lieu d'une : *(Retiré après relecture du conseiller : **erreur de relevé, pas un écart**. go n'a fait qu'une demande ; les deux autres lignes sont la copie de fin de journal que Nix met dans son message d'erreur (Q1). La déduction du CONNECT partagé et la question des deux demandes tombent avec.)*
  - les deux ont échoué sur le même délai. Le proxy n'a reçu qu'un CONNECT, retenu 60.1 s, et l'essai a duré 64 s : deux demandes à la suite auraient pris au moins 120 s ;
  - que les deux demandes aient attendu le même CONNECT est **déduit** ; le partage d'une connexion en cours par `net/http` n'est pas lu ;
  - pourquoi la FOD fait deux demandes, quand go lancé directement sur ce seul module n'en fait qu'une, n'est pas lu ;
  - l'issue (b) n'en dépend pas.
- **NV4, chemin demandé présent** :
  - la relecture (R1) trouve un dossier `_cacache` et 4 dossiers vides : 0 fichier, 0 octet selon `du`. Il est invalide pour Nix ;
  - la prédiction généralisait la mesure de GB (`gomod` : un échec du constructeur ne laisse rien). Elle ne vaut pas pour cette FOD ;
  - pourquoi Nix laisse ce chemin n'est pas lu. *(Lu et mesuré à la cinquième passe : à l'échec du constructeur, Nix sort du bac à sable la sortie créée, sans l'enregistrer (N1, E1 à E4) ; `prefetch-npm-deps` crée `_cacache` avant toute récupération (Q2).)*
- **Erreur du cadrage, L7** :
  - la lecture comptait le premier jeton de chaque intégrité. 71 entrées du verrou en ont deux (sha1 puis sha512), et 1 n'a que sha512 (R3) ;
  - `into_best` prend le plus fort (`parse/lock.rs`, l. 155 et 156) : les chemins du cache de NV3, tous en sha512, sont donc bien tirés du verrou ;
  - corrigé en place, dans le cadrage.

**Ce que la passe établit**, sur ces essais seulement :
- **`gomod`, base de sommes injoignable par la voie de GR** :
  - dans la FOD, un CONNECT vers sum.golang.org laissé sans réponse fait refuser la ligne retirée, après le délai d'une minute de go (GRJ). C'est l'issue (b) ;
  - go 1.27.4 lancé directement, avec l'environnement de la FOD, refuse la ligne retirée par « verifying module: … » dans quatre cas :
    - sum.golang.org mis sur une adresse qui ne répond pas, par `/etc/hosts` (GRF) ;
    - un résolveur qui refuse (GRS) ;
    - un résolveur qui ne répond pas (GRT) ;
    - un NXDOMAIN (GRN).
    Sur le même montage, sans obstacle, go joint sum.golang.org et accepte (GR0) ;
  - avec GD, GT, GB et GRI, **neuf formes d'une base injoignable donnent le refus**, sur ce module. Aucune ne donne l'acceptation. *(Précisé après relecture du conseiller : cinq formes dans la FOD (GD, GT, GB, GRI, GRJ) et quatre pour go lancé directement (GRF, GRS, GRT, GRN). Ce ne sont pas neuf mesures de la FOD.)*
- **`gomod`, GPY** :
  - **aucune requête vers la base de sommes** : 0 « # get » vers `/sumdb/`, et 0 vers un hôte autre que proxy.golang.org. Le go.sum de GS2 a toutes ses lignes ;
  - avant le refus, 141 zip sont demandés, et 134 ont une issue « 200 OK ». go écrit cette issue avant de lire le corps (R2) : « 200 OK » ne dit pas que le zip a été reçu en entier ; *(Corrigé après relecture du conseiller, sur les lignes de go seules (Q2, Q3) : 132 zip demandés, 128 avec l'issue « 200 OK », tous présents dans l'ancienne sortie, 176 947 180 octets. 4 zip restent sans issue au moment du refus. Le proxy a reçu 94 965 826 octets descendants, TLS compris, soit près de la moitié : cela s'accorde avec R2.)*
  - le zip du module refusé est demandé à proxy.golang.org, avec l'issue « 200 OK ». go n'écrit pas une éventuelle redirection : le chemin suivi n'est pas relevé ;
  - **lien avec storage.googleapis.com, toujours déduit** :
    - deux zip de plus de 30 Mo ont une issue « 200 OK » : `klauspost/compress` (40 557 599 octets) et `traefik/yaegi/v2` (42 134 044) ;
    - le tunnel vers storage.googleapis.com a reçu 6 173 860 octets, moins que chacun ;
    - un transfert coupé par le refus s'accorde avec ces chiffres, sans le prouver ;
  - ce que GPY dit de GPX et de GP passe par la même dérivation, à `GOFLAGS`, à la variable de proxy, au nom et au relevé près.
- **npm, NV3** :
  - avec l'empreinte réelle, `prefetch-npm-deps` a accepté le certificat de banc, qu'il ne peut pas vérifier. La FOD a réussi sous NH, à travers le proxy à terminaison TLS. La lecture L5 est mesurée ;
  - **provenance au niveau de l'adresse** : 66 GET, exactement les 66 adresses distinctes du verrou, sur les deux hôtes du verrou ; tous en 200, sans `Content-Encoding` ;
  - **forme du cache** : 66 fichiers. Chacun a l'empreinte sha512 de son chemin, tirée du verrou, et est identique à un corps reçu par le proxy. Les archives sont gardées **telles que reçues** et **conformes au verrou** ;
  - une altération à travers ce proxy n'est pas essayée.
- **npm, NV4** : avec l'empreinte fausse, le certificat est vérifié et refusé en 2 s, avant toute requête. Rien n'est passé par le proxy. Que isahc tienne ce refus pour définitif est **déduit de la durée** (aucune reprise visible) ; sa source n'est pas lue. *(Lue à la cinquième passe, N3 : le refus est classé définitif.)*

**Bornes** :
- go 1.27.4, un module ; Nix 2.34.9 ; nixpkgs `9de57ddb` ; npm, un scénario ; un seul poste.
- GRJ figure le pare-feu au niveau du proxy.
- Les essais directs sont go lancé directement, avec « hosts: files dns » et sans le bac à sable de Nix : **la FOD elle-même n'est pas mesurée sous un DNS ou un pare-feu changés**. GRF et GRT emploient une adresse de documentation ; GRN, un faux résolveur, dans un espace sans réseau. *(Cinquième passe, E1 : « hosts: files dns » est la ligne que Nix écrit dans le `/etc/nsswitch.conf` de la FOD. Avec la ligne du poste, go lancé directement donne les mêmes issues : GH0 à GHN.)*
- GPY : go n'écrit ni les redirections ni la fin des corps.
- NV3 et NV4 : certificat de banc aux bons noms ; amont vérifié par le magasin du poste.

**Restent non mesurés**, sans prétendre à l'exhaustivité *(repris par la cinquième passe : ligne `hosts` du poste, altération et mauvais nom avec l'empreinte réelle, classement isahc, chemin de NV4 ; voir ses verdicts)* :
- **`gomod`** :
  - la FOD elle-même avec un résolveur changé ou derrière un pare-feu qui jette les paquets. Le démon construit la FOD avec le réseau et le résolveur de l'hôte : **sans privilège, cela ne se mesure plus** ;
  - la ligne `hosts` du poste (mdns4_minimal, mymachines), remplacée dans chaque espace ;
  - pourquoi deux demandes `lookup` dans GRJ, et le partage d'un seul CONNECT ; *(Retiré après relecture du conseiller : erreur de relevé, une seule demande.)*
  - le lien entre le tunnel vers storage.googleapis.com et une redirection.
- **npm** :
  - une altération à travers le proxy, avec l'empreinte réelle ;
  - un certificat au mauvais nom ;
  - le classement d'un refus de certificat par isahc ;
  - pourquoi Nix garde le chemin invalide de NV4.
- **yarn 4** : le vrai checksum du paquet privé. Le mesurer demande d'envoyer un nom privé au registre public : **borne composée, non lancée**.

Ce qui revient au propriétaire ne change pas : deb et rpm, la place dans la plateforme, la consommation par la 05 et la 06, `NIX_HASHED_MIRRORS` par l'environnement du démon, la décision sur le constat M2. S'y ajoute la relecture avant toute poussée de cette passe, de NV3 surtout.

**Sur le poste** (relecture, R1) :
- **dans le store, sans racine** :
  - NV3 : la sortie valide `rhw9s654…`, NAR de 1 081 792 octets, 0 racine, 0 référent ;
  - NV4 : le chemin invalide `dkfcf452…`, des dossiers vides ;
  - GRJ et GPY ne laissent rien ;
- **dans `~/.cache/supply-chain-argo-l3/cdx-temoins/`** : `n-gosum7`, `n-gosum7-direct` et `n-npm-fetch5` (certificat et clé de banc compris). Les dossiers d'essai des essais directs sont déjà effacés ;
- rien d'autre n'est effacé. L'effacement des deux chemins du store est demandé au propriétaire.

**Corrigés ou bornés en place** :
- L7, dans le cadrage de cette passe ;
- la liste « Restent non mesurés » de la troisième passe, qui renvoie ici.

**À relire avant toute poussée, en plus** : ce passage et son cadrage, NV3 surtout (comportement d'outil tiers), et les messages des commits de cette passe.

**Aucune recommandation.**

### Corrections après relecture du conseiller (01/12/2026, 18:19:44 UTC)

**Seconde relecture**, sans prédiction : [cdx-temoin-n-bornes5-relecture2-1](resultats/cdx-temoin-n-bornes5-relecture2-1.log), à 18:18:26 UTC, script [`n-bornes5-relecture2.sh`](cdx-temoins/n-bornes5-relecture2.sh). Elle ne compte que les lignes « # get » préfixées par le nom de la dérivation, sans la fin du journal que Nix répète dans son message d'erreur.

Les corrections sont faites en place, marquées en italique :
- **GRJ** :
  - l'écart « deux demandes `lookup` » est une **erreur de relevé** : go a fait une demande et une issue (Q1). Les deux autres lignes venaient de la copie de fin de journal ;
  - le verdict devient « tenu ». La déduction d'un CONNECT partagé et la question « pourquoi deux demandes » tombent ;
  - le message du commit `371ce55b` nomme cet écart. Il n'est pas réécrit et s'ajoute à la liste à relire.
- **GPY**, recompté sur les lignes de go seules (Q2 et Q3) :
  - 4 082 lignes, 2 043 demandes (410 `.info`, 1 501 `.mod`, 132 `.zip`) et 2 039 issues, toutes « 200 OK » ;
  - 128 zip ont l'issue « 200 OK », tous présents dans l'ancienne sortie (176 947 180 octets) ;
  - 4 zip sont sans issue au moment du refus ;
  - 0 `/sumdb/`, tout vers proxy.golang.org, et le zip du module refusé : inchangés.
- **Journaux `n-gosum7-1` et `n-bornes5-relecture-1`** (R4), gardés tels quels :
  - « 126 présents » et « ? octets » viennent de l'échappement : les adresses écrivent « %21 », les chemins de l'ancienne sortie « ! ». Ce ne sont pas des modules absents ;
  - les « 8 demandes sans issue » de R4 sont les 4 zip, doublés par la copie de fin de journal.
- **Scripts** :
  - `n-gosum7.sh` ne garde plus que les lignes préfixées, et lit « %21 » comme « ! ». Le commentaire est daté ;
  - `n-bornes5-relecture.sh` reçoit une note : ses comptes R4 et R5 sont remplacés par ceux de la seconde relecture.
- **« Neuf formes d'une base injoignable »** : précisé en cinq formes dans la FOD (GD, GT, GB, GRI, GRJ) et quatre pour go lancé directement (GRF, GRS, GRT, GRN).
- **Deuxième passe** : la phrase « Un échec du constructeur ne laisse pas de chemin dans le store » est bornée aux FOD `gomod`. NV4 en est un contre-exemple pour la FOD npm.
- **Décompte des écarts** : un écart (NV4), une erreur de relevé (GRJ) et une erreur du cadrage (L7).

**À relire avant toute poussée, en plus** : les messages des commits `de4a35b8` (cadrage), `371ce55b` (verdicts, qui nomme l'écart retiré de GRJ) et de ce commit de corrections.

**Aucune recommandation.**

### Effacement des copies de banc, sur accord du propriétaire (01/12/2026, 18:28:44 UTC)

**Accord** : « Efface », en réponse à : effacer du store les deux copies de banc de NV3 et NV4.

**Journaux** : [cdx-temoin-n-bornes5-nettoyage-sec-1](resultats/cdx-temoin-n-bornes5-nettoyage-sec-1.log) et [-1](resultats/cdx-temoin-n-bornes5-nettoyage-1.log), de 18:28:18 à 18:28:27 UTC, script [`n-bornes5-nettoyage.sh`](cdx-temoins/n-bornes5-nettoyage.sh), sans privilège.

**Liste** : 2 chemins, recalculés comme dans la relecture. Le script s'arrête si l'ancienne sortie `ciqkgcyx…`, la source `iqip331m…` ou un proxy altéré y figure. Elle compte :
- NV3, la sortie valide sous NH (`rhw9s654…`) ;
- NV4, le chemin invalide sous l'empreinte fausse (`dkfcf452…`).

**Avant** (mode sec, puis mode lancer) :
- les 2 chemins sont présents ;
- NV3 est valide, avec 0 racine et 0 référent hors de la liste, et 1 001 843 octets selon `du` ;
- NV4 est invalide, avec 0 octet selon `du`.

**Effacement** : `nix-store --delete` sur la liste entière, code 0, « 2 store paths deleted, 24.8 KiB freed ». Ce chiffre est très en dessous de la taille de NV3 selon `du`. Que les fichiers de NV3 aient partagé leurs inodes avec d'autres chemins du store, par les liens durs que Nix dit lui faire économiser, est **déduit, non relevé**.

**Après** :
- les 2 chemins sont absents ;
- l'ancienne sortie, la source et les quatre proxys altérés sont présents et valides ;
- place utilisée du système de fichiers du store (`df`) : 112 316 Mo avant le mode lancer, 112 315 Mo après. Ce système de fichiers change aussi hors de ces essais : l'écart n'est pas attribué à l'effacement seul.

**Effacé aussi, hors du store, avant l'accord** : le dossier `certificat` de `~/.cache/supply-chain-argo-l3/cdx-temoins/n-npm-fetch5`, qui portait le certificat et la clé de banc. C'est un dossier de banc à moi, qu'aucun script ne relit : `n-npm-fetch5.sh` le refait à chaque lancement.

**Gardés** :
- les entrées ;
- les proxys altérés, les sources au `go.sum` changé, les dérivations ;
- les dossiers `n-gosum7`, `n-gosum7-direct` et `n-npm-fetch5` de `~/.cache/supply-chain-argo-l3/cdx-temoins/`, que lisent les relectures.

**Aucune recommandation.**

## Bornes restantes, cinquième passe : cadrage et prédictions (01/12/2026, 20:14:51 UTC)

**Lecture de la demande** : « continue », après la compaction de la session. C'est lu comme : mesurer, sans privilège, ce qui reste mesurable dans la liste « Restent non mesurés » de la quatrième passe, et rien d'autre.
- **Sont repris** :
  - la ligne `hosts` du poste ;
  - une altération à travers le proxy, avec l'empreinte réelle ;
  - un certificat au mauvais nom ;
  - le classement d'un refus de certificat par isahc ;
  - le chemin invalide que Nix garde après NV4.
- **Ne sont pas lancés** :
  - la FOD elle-même avec un résolveur changé ou derrière un pare-feu, qui demande un privilège ;
  - le paquet privé de yarn 4, qui demande d'envoyer un nom privé au registre public.

Ce qui revient au propriétaire reste à lui. Le plan a été relu par le conseiller après les lectures ; ses demandes sont reprises ci-dessous.

**Lectures**, avant toute prédiction (commit `f2eb4c18`), sans privilège. Seul accès réseau : des sources en texte, jamais exécutées, lues sur raw.githubusercontent.com comme dans `restes3-lecture.sh` :

| Journal | Script | Contenu |
|---|---|---|
| [cdx-temoin-n-bornes6-lecture-1](resultats/cdx-temoin-n-bornes6-lecture-1.log) | [`n-bornes6-lecture.sh`](cdx-temoins/n-bornes6-lecture.sh) | M1 à M5 : réglages de Nix vus par le client ; trois sources de Nix 2.34.9, deux d'isahc 1.7.2, une de curl 8.23.0, avec leurs sommes ; résolveur de go ; libcurl de `prefetch-npm-deps` ; l'archive à altérer |
| [cdx-temoin-n-bornes6-lecture2-1](resultats/cdx-temoin-n-bornes6-lecture2-1.log) | [`n-bornes6-lecture2.sh`](cdx-temoins/n-bornes6-lecture2.sh) | N1 à N4 : les passages entiers, sans réseau |
| [cdx-temoin-n-bornes6-lecture3-1](resultats/cdx-temoin-n-bornes6-lecture3-1.log) | [`n-bornes6-lecture3.sh`](cdx-temoins/n-bornes6-lecture3.sh) | P1 à P4 : `prefetch-npm-deps` contrôle-t-il les archives reçues ? (demandé par le conseiller) |

Dans le premier journal, « exécute exec -a » est un relevé tronqué (le motif ne gardait que deux mots), pas un constat. L'enveloppe lance `.prefetch-npm-deps-wrapped` ; le journal n'est pas retouché.

**Ce que les lectures disent** (lu, non mesuré) :
- **Nix 2.34.9, chemin demandé après l'échec du constructeur** (N1) :
  - le réglage `sandbox` vaut `true` pour le client. La construction se fait dans un dossier `<dérivation>.chroot` du store ; une sortie y est écrite sous son chemin définitif (`derivation-builder.cc`, l. 784 à 787 ; `chroot-derivation-builder.cc`, l. 150 à 155) ;
  - quand le constructeur échoue, `cleanupBuild(false)` **sort du bac à sable, vers le store, toute sortie que le constructeur a créée**, « for easier debugging of build failures », sans l'enregistrer (`chroot-derivation-builder.cc`, l. 157 à 176). Le chemin est donc présent et invalide ;
  - avant une nouvelle construction, Nix efface toute sortie présente et invalide (`derivation-building-goal.cc`, l. 433 à 443) ;
  - ce que le démon emploie vraiment (bac à sable ou repli, `sandbox-fallback` valant `true`) n'est pas lu : E1 le mesure.
- **Nix 2.34.9, /etc d'une FOD** (N2) :
  - pour une FOD, Nix **écrit** « hosts: files dns » et « services: files » dans `/etc/nsswitch.conf`, puis monte `/etc/resolv.conf`, `/etc/services` et `/etc/hosts` de l'hôte (`linux-derivation-builder.cc`, l. 658 à 673) ;
  - une dérivation ordinaire reçoit un `/etc/hosts` écrit par Nix, « 127.0.0.1 localhost » et « ::1 localhost » (`chroot-derivation-builder.cc`, l. 103 à 105).
  - **La ligne `hosts` du poste n'atteint donc pas la FOD.** Les essais directs de la quatrième passe, montés avec « hosts: files dns », avaient la ligne de la FOD.
- **go 1.27.4 sans cgo** (M3) :
  - `cgoAvailable` vaut `false` (`net/cgo_stub.go`, l. 12 et 20), donc go prend toujours son propre résolveur (`net/conf.go`, l. 196 à 199) ;
  - sans cgo, une source inconnue de la ligne `hosts`, comme `mdns4_minimal` ou `mymachines`, est ignorée quand une source `dns` existe. Les critères comme `[NOTFOUND=return]` ne sont lus que si cgo peut servir (l. 376 à 395, 444 à 481) ;
  - la ligne du poste, « files mdns4_minimal [NOTFOUND=return] dns mymachines », donne donc l'ordre « fichiers puis DNS », celui de « hosts: files dns ».
- **prefetch-npm-deps** (M4, N3, N4, P1 à P4) :
  - le binaire demande `libcurl.so.4`, du paquet curl 8.23.0 du store, lié à OpenSSL 3.5.9. `Cargo.toml` prend isahc 1.7.2 sans ses fonctions par défaut ;
  - **isahc 1.7.2** : `DANGER_ACCEPT_INVALID_CERTS` coupe la vérification du pair seule ; celle du nom d'hôte reste demandée, faute de `DANGER_ACCEPT_INVALID_HOSTS` (`config/ssl.rs`, l. 397 et 398) ;
  - **curl 8.23.0** : le nom d'hôte est contrôlé dès qu'il est demandé, que le pair soit vérifié ou non (`vtls/openssl.c`, l. 4822 à 4826). Un nom absent du certificat donne `CURLE_PEER_FAILED_VERIFICATION` (l. 2129 à 2138) ;
  - **classement isahc** : ce code devient `BadServerCertificate`, « the server certificate could not be validated » (`error.rs`, l. 110, 233 à 238). Ce genre n'est ni réseau ni délai (l. 331 à 336, 360 à 362) : `prefetch-npm-deps` le tient pour définitif, sans reprise. La lecture borne ainsi la durée de 2 s de NV4 ;
  - **aucun contrôle des archives reçues** : `get_url` ne regarde que le statut (`util.rs`, l. 64 à 75). Les archives vont telles quelles au cache (`main.rs`, l. 450 à 468), sous le chemin tiré du verrou. Les seules comparaisons d'intégrité sont dans `fixup_lockfile`, appelée par `--fixup-lockfile` seulement (`main.rs`, l. 212, 381, 392). `fetchNpmDeps` ne fait rien d'autre que lancer l'outil (`default.nix`, l. 270 à 295).
  - **Non lus** : la traduction de `ssl_verify_host` par le crate curl 0.4.49 ; isahc est lu à son étiquette GitHub, pas dans l'archive de crates.io.
- **L'archive à altérer** (M5) : `debug-4.3.4.tgz`, seule adresse du verrou servie par registry.npmjs.org, intégrité sha512 seule. Le proxy de NV3 l'a reçue en 200, 13 252 octets, sans `Content-Encoding`.

**Bornes reprises** :

| Essai | Borne | Script |
|---|---|---|
| E1, E2, E3, E4 | Nix : chemin demandé après l'échec du constructeur ; `/etc` d'une FOD et d'une dérivation ordinaire. Dérivations témoins **sans réseau** | [`n-nix-echec.sh`](cdx-temoins/n-nix-echec.sh), [`nix-echec.nix`](cdx-temoins/nix-echec.nix) |
| GH0, GHF, GHS, GHT, GHN | `gomod` : les essais directs de la quatrième passe avec la ligne `hosts` du poste. **go lancé directement, pas la FOD** | [`n-gosum8-direct.sh`](cdx-temoins/n-gosum8-direct.sh), `n-gosum7-dedans.sh` et `dns-nxdomain.py` sans changement |
| T4, T5, T6, NV5, NV6 | npm, empreinte réelle (NH) : une archive altérée par le proxy de banc (NV5) ; un certificat de banc au mauvais nom (NV6) | [`n-npm-fetch6.sh`](cdx-temoins/n-npm-fetch6.sh), `npm-fetch-proxy.nix` sans changement, `proxy-mitm.py` et `npm-mitm-analyse.py` complétés |

**Bancs** :
- **`nix-echec.nix`** : une dérivation dont le constructeur (bash et coreutils du nixpkgs épinglé) écrit en lignes « ne: » ce qu'il voit de `/etc` et du store, puis sort avec le code 1.
  - Il n'écrit de `/etc/hosts` et de `/etc/resolv.conf` que des comptes et le début d'une somme.
  - Avec `creer`, il crée d'abord `$out/a/jeton`, un jeton tiré de `/proc/sys/kernel/random/uuid` et écrit aussi au journal.
  - Avec `fixe`, c'est une FOD sous l'empreinte fausse de `commun.sh`.
  - E1 : FOD, crée `$out`. E2 : FOD, ne crée rien. E3 : dérivation ordinaire, crée `$out`. E4 : E1 reconstruite telle quelle, son chemin invalide étant présent.
- **`n-gosum8-direct.sh`** : `n-gosum7-direct.sh`, à ceci près que le `nsswitch.conf` monté est la copie du fichier du poste (identité vérifiée par `cmp`).
- **`proxy-mitm.py`**, complété : un 5e argument facultatif nomme un chemin.
  - Pour toute réponse à ce chemin, le proxy inverse le bit de poids faible de l'octet du milieu du corps, sans changer aucune longueur. En chunked, c'est l'octet du milieu du premier morceau non vide.
  - La ligne RÉP garde les empreintes du corps reçu de l'amont. Une ligne ALTÉRÉ donne la forme, la position et les empreintes du corps envoyé.
  - Sans 5e argument, rien ne change. Un test hors ligne, sur des paires de sockets, a vérifié les trois formes (longueur, chunked, fin de flux) : un seul octet change, à la position notée, la longueur est gardée ; sans altération, aucun octet ne change.
- **`npm-mitm-analyse.py`**, complété : il lit les lignes ALTÉRÉ, compare le corps envoyé au verrou, compte les fichiers du cache égaux à un corps altéré envoyé et nomme ceux dont l'empreinte n'est pas celle de leur chemin.
- **Certificats de banc** : deux, faits à chaque lancement par openssl, comme à la quatrième passe (EC P-256, sujet « banc-mitm-fermetures », sous `~/.cache`, dossier 700, clés 600, jamais dans git ni dans un journal). Ils ne diffèrent que par le SAN :
  - « bon » : `registry.yarnpkg.com` et `registry.npmjs.org` (NV5) ;
  - « faux » : `banc.invalid` seulement (NV6).

**Critère, fixé avant de lancer** : celui du cadrage `267c09ae`. **NV5 sert un contenu altéré, sous l'empreinte réelle** :
- une réussite de NV5 sous NH serait une **altération acceptée** ;
- un refus par « hash mismatch » serait un refus **par Nix**, la lecture P disant que l'outil ne contrôle rien ;
- un « couldn't fetch » serait un refus par l'outil, contraire à la lecture.

NV6 ne sert rien d'altéré. Une réussite y serait un certificat au mauvais nom accepté, contraire aux lectures N3 et N4.

**Passages à sec**, tous de code 0, de 20:10:44 à 20:13:03 UTC :
- **[cdx-temoin-n-nix-echec-sec-1](resultats/cdx-temoin-n-nix-echec-sec-1.log)** :
  - les trois dérivations s'évaluent ; chacune est à construire, aucun chemin n'est à récupérer ;
  - les chemins de E1 et de E2 sont les chemins fixes de l'empreinte fausse ;
  - les trois chemins sont absents, et aucun dossier `.chroot` n'est présent ;
  - poste : `/etc/hosts` de 20 lignes (somme `daaddbed01602187…`), `/etc/resolv.conf` avec 1 ligne `nameserver`, `/etc/services` présent, store de 12 317 entrées. `ssl-cert-file` vaut `/etc/ssl/certs/ca-certificates.crt` pour le client.
- **[cdx-temoin-n-gosum8-direct-sec-1](resultats/cdx-temoin-n-gosum8-direct-sec-1.log)** :
  - le `nsswitch.conf` monté est identique à celui du poste ; il porte « files mdns4_minimal [NOTFOUND=return] dns mymachines » dans chaque espace ;
  - S1 (go, ligne présente, sans réseau) réussit sans aucune ligne « # get » ;
  - S2 : 2 questions au faux DNS (A et AAAA) ;
  - S3 lit le fichier hosts ;
  - S4 échoue en 0 s.
- **[cdx-temoin-n-npm-fetch6-sec-1](resultats/cdx-temoin-n-npm-fetch6-sec-1.log)** :
  - la copie du verrou est celle de `n-npm-fetch3` ; NV0 et NV3, recalculées, sont égales à celles des journaux ;
  - NV5 et NV6 ne diffèrent de NV3 que par `name` et `out`. Leur `SSL_CERT_FILE`, `/no-cert-file.crt`, est absent du poste. `outputHash` vaut NH ;
  - chemins demandés absents ; port 18462 libre ;
  - témoins sans réseau : bon nom et `--cacert`, 502 (amont injoignable) ; mauvais nom et `--cacert`, code 60, « SSL: no alternative certificate subject name matches target hostname 'registry.npmjs.org' », et une rupture sans requête au proxy ; mauvais nom et `-k`, 502.

**Prédictions**. Pour les essais Nix, ne comptent que les lignes du journal préfixées par le nom de la dérivation :

| Essai | Prédit |
|---|---|
| E1 | `nix build` code 1 ; « failed with exit code 1 » ; 10 lignes « ne: » ; `/etc/nsswitch.conf` présent, « hosts: files dns\|services: files\| » ; `/etc` porte au moins `nsswitch.conf`, `resolv.conf`, `services`, `hosts`, `passwd` et `group` ; `hosts` de 20 lignes, somme `daaddbed01602187…` (celui du poste) ; `resolv.conf` avec 1 ligne `nameserver` ; `services` présent ; store visible de moins de 100 entrées ; `uid` sans prédiction ; sortie absente au départ ; après l'échec : **chemin présent, invalide, 1 fichier, jeton égal à celui du journal** ; pas de dossier `.chroot` |
| E2 | comme E1 pour `/etc` ; 9 lignes « ne: » ; **chemin absent**, invalide ; pas de dossier `.chroot` |
| E3 | code 1 ; 10 lignes « ne: » ; **`nsswitch.conf` absent**, `resolv.conf` absent, `services` absent ; `hosts` de 2 lignes, somme `b69b2c741be48691…` (« 127.0.0.1 localhost » et « ::1 localhost ») ; store visible de moins de 100 entrées ; chemin présent, invalide, 1 fichier, jeton égal à celui du journal |
| E4 | avant : le chemin de E1 présent, invalide ; code 1 ; après : présent, invalide, 1 fichier ; **jeton égal à celui de E4, différent de celui de E1** |
| GH0 | comme GR0 : code 0 ; demande `lookup` et « 200 OK » ; au moins une tuile ; 0 autre hôte ; caches de la base non vides ; zip en cache ; ligne h1 du zip non ajoutée |
| GHF | comme GRF : code 1 ; « dial tcp 192.0.2.1:443: i/o timeout » ; au moins 30 s ; 0 « no such host », 0 « connection refused » |
| GHS | comme GRS : code 1 ; « lookup sum.golang.org on 127.0.0.1:53: read udp <adresse locale>->127.0.0.1:53: read: connection refused » ; moins de 5 s ; 0 « i/o timeout » |
| GHT | comme GRT : code 1 ; « lookup sum.golang.org on 192.0.2.1:53: … i/o timeout » ; au moins 10 s ; 0 « connection refused » |
| GHN | comme GRN : code 1 ; « lookup sum.golang.org on 127.0.0.1:53: no such host » ; moins de 5 s ; au moins une question au faux DNS, toutes sur sum.golang.org |
| T4 | bon nom, `--cacert`, archive altérée : code 0, 200, 13 252 octets ; corps reçu par curl **non conforme** au sha512 du verrou, égal au corps ALTÉRÉ du journal ; au proxy : 1 REQ, 1 RÉP au corps conforme, 1 ALTÉRÉ ; position 6 626 si le corps vient avec une longueur |
| T5 | mauvais nom, `--cacert` : code 60, « no alternative certificate subject name matches » ; rupture sans requête |
| T6 | mauvais nom, `-k` : code 0, 200, corps conforme |
| NV5 | code 1 ; 1 « building » ; **« hash mismatch »**, `specified:` NH, `got:` une autre empreinte ; **0 « couldn't fetch »** ; les 8 lignes « nv-proxy: » de NV3 ; au proxy : CONNECT vers les deux registres seulement, 0 rupture sans requête, 0 « ÉCHEC », 0 « REFUS » ; 66 REQ, les 66 adresses du verrou ; 66 RÉP en 200, aux corps conformes ; **1 ALTÉRÉ**, sur `debug-4.3.4.tgz`, au corps envoyé différent du verrou ; chemin demandé (NH) présent et invalide ; **chemin du vrai hash présent et valide** (dériveur sans prédiction) ; son cache : 66 fichiers sous sha512, **65 égaux à leur chemin**, 65 égaux à un corps reçu, **1 égal au corps altéré envoyé**, celui dont l'empreinte n'est pas celle de son chemin |
| NV6 | code 1 ; 1 « building » ; 0 « got: », 0 « hash mismatch » ; lignes préfixées « couldn't fetch … the server certificate could not be validated » et « [60] SSL peer certificate or SSH remote key was not OK » ; les 8 lignes « nv-proxy: » ; moins de 30 s, garde non atteinte ; au proxy : au moins un CONNECT, 0 REQ, 0 RÉP, au moins une rupture sans requête ; chemin demandé (NH) présent, invalide, 0 fichier |

**Pourquoi ces prédictions** :
- E1 à E4 : lectures N1 et N2.
- GH0 à GHN : lecture M3.
- NV5 : lecture P et mesures des passes précédentes. Une sortie fixe dont le constructeur aboutit sans que l'empreinte concorde laisse son résultat valide sous le vrai hash et une copie invalide sous le hash demandé (relectures R1 et R2 de `n-bornes2-relecture-1`, dont NF0).
- NV6 : lectures N3 et N4. Son message de Nix ne distinguera sans doute pas un nom faux d'un émetteur inconnu : NV4 avait le même. Ce qui les sépare, c'est la paire NV5 et NV6, même proxy et même recette de certificat, au SAN près. NV5, avec ses 66 GET, est le témoin positif du bon nom. NV3 n'est pas rejouée.

**Copies de banc attendues dans le store**, dont l'effacement sera demandé :
- les chemins invalides de E1 et E3 ;
- les deux chemins de NV5 : l'invalide sous NH, et le valide, au contenu altéré, sous son vrai hash ;
- le chemin invalide de NV6.

**Restent hors de cette passe** :
- la FOD elle-même sous un DNS ou un pare-feu changés ;
- le paquet privé de yarn 4 ;
- un « got: » altéré recopié comme `npmDepsHash`, et l'installation (`npm ci`) depuis un cache altéré ;
- la raison du chemin invalide sous l'empreinte demandée après un « hash mismatch » (lu en partie seulement).

**Aucune recommandation.**

## Bornes restantes, cinquième passe : verdicts (01/12/2026, 20:17:10 UTC)

**Journaux**, tous sans privilège et de code 0, de 20:15:04 à 20:15:46 UTC. Le cadrage est commité à 20:14:58 UTC (`20f17775`). Les trois scripts ont tourné en même temps, sans port ni espace commun :

| Essais | Journal | Note |
|---|---|---|
| E1, E2, E3, E4 | [cdx-temoin-n-nix-echec-1](resultats/cdx-temoin-n-nix-echec-1.log) | de 20:15:04 à 20:15:06 UTC, sans réseau |
| GH0, GHF, GHS, GHT, GHN | [cdx-temoin-n-gosum8-direct-1](resultats/cdx-temoin-n-gosum8-direct-1.log) | de 20:15:05 à 20:15:46 UTC |
| T4, T5, T6, NV5, NV6 | [cdx-temoin-n-npm-fetch6-1](resultats/cdx-temoin-n-npm-fetch6-1.log) | de 20:15:07 à 20:15:17 UTC ; NV5 à 20:15:14, NV6 à 20:15:16 UTC |

| Essai | Prédit (résumé) | Mesuré | Verdict |
|---|---|---|---|
| E1 | code 1 ; 10 lignes « ne: » ; FOD : `nsswitch.conf` écrit par Nix, `hosts` du poste, `resolv.conf`, `services` ; store visible de moins de 100 entrées ; **chemin présent, invalide, 1 fichier, jeton du journal** ; pas de `.chroot` | exactement : « hosts: files dns\|services: files\| » ; `/etc` : `group hosts nsswitch.conf passwd resolv.conf services ssl` ; `hosts` de 20 lignes, somme `daaddbed01602187…` ; 1 ligne `nameserver` ; 16 entrées visibles du store (12 317 sur le poste) ; uid 1000, gid 100 ; chemin présent, invalide, 1 fichier, jeton égal | tenu |
| E2 | comme E1 pour `/etc` ; 9 lignes ; **chemin absent** | exactement | tenu |
| E3 | code 1 ; 10 lignes ; **`nsswitch.conf`, `resolv.conf` et `services` absents** ; `hosts` de 2 lignes, somme `b69b2c741be48691…` ; chemin présent, invalide, 1 fichier | exactement : `/etc` : `group hosts passwd` ; 16 entrées visibles | tenu |
| E4 | chemin de E1 présent et invalide avant ; après, présent, invalide, **jeton de E4, différent de celui de E1** | exactement | tenu |
| GH0 | comme GR0 | exactement : `lookup` en « 200 OK (0.067s) », 6 tuiles, 1 et 7 fichiers dans les caches de la base, zip en cache, ligne h1 non ajoutée | tenu |
| GHF | comme GRF : « dial tcp 192.0.2.1:443: i/o timeout », au moins 30 s | exactement ; 30 s | tenu |
| GHS | comme GRS : « … read: connection refused », moins de 5 s | exactement ; 0 s | tenu |
| GHT | comme GRT : « lookup sum.golang.org on 192.0.2.1:53: … i/o timeout », au moins 10 s | exactement ; 10 s | tenu |
| GHN | comme GRN : « no such host », moins de 5 s, questions sur sum.golang.org seulement | exactement ; 0 s ; 2 questions (A et AAAA) | tenu |
| T4 | 200, 13 252 octets, corps **non conforme** au verrou, égal au corps ALTÉRÉ ; amont conforme ; octet 6 626 si longueur | exactement : forme « longueur », octet 6 626 | tenu |
| T5 | code 60, « no alternative certificate subject name matches » ; rupture sans requête | exactement | tenu |
| T6 | code 0, 200, corps conforme | exactement | tenu |
| NV5 | code 1 ; **« hash mismatch »**, `specified:` NH, `got:` une autre ; **0 « couldn't fetch »** ; 8 « nv-proxy: » ; CONNECT vers les deux registres ; 66 REQ, les 66 adresses ; 66 RÉP en 200, conformes ; **1 ALTÉRÉ** ; chemin NH présent et invalide ; **chemin du vrai hash présent et valide** ; cache : 66 fichiers, 65 égaux à leur chemin, 65 tels que reçus, **1 égal au corps altéré** | exactement : `got: sha256-BwhPNujjIKWKGyWx/t/iOJCUZwtFst5rix5G0TPoGuI=` ; 17 CONNECT (16 vers registry.yarnpkg.com, 1 vers registry.npmjs.org) ; ALTÉRÉ sur `debug-4.3.4.tgz`, octet 6 626 ; chemin du vrai hash `p3i4di59…`, dériveur NV5 ; cache de 66 fichiers sous sha512, 947 124 octets ; le fichier `sha512/3d15851ee494dde0…`, de 13 252 octets, est le corps altéré ; 1 s | tenu |
| NV6 | code 1 ; 0 « got: », 0 « hash mismatch » ; « couldn't fetch … the server certificate could not be validated » et « [60] … » ; 8 « nv-proxy: » ; moins de 30 s ; au moins un CONNECT, 0 REQ, des ruptures sans requête ; chemin NH présent, invalide, 0 fichier | exactement : « couldn't fetch node_modules/debug at https://registry.npmjs.org/debug/-/debug-4.3.4.tgz: the server certificate could not be validated », puis « [60] SSL peer certificate or SSH remote key was not OK » ; 0 s ; 16 CONNECT, 16 ruptures sans requête ; chemin présent, invalide, 0 fichier, 4 dossiers | tenu |

**Aucun écart.** Hors prédiction :
- **une entrée `ssl` dans le `/etc` des FOD** E1, E2 et E4. Le cadrage disait « au moins » ces six entrées. Le fichier gardé `linux-derivation-builder.cc` (l. 675 à 678), relu après le cadrage et hors journal, y monte le fichier de `ssl-cert-file` quand ce réglage est posé. Le réglage du démon lui-même n'est pas relevé *(corrigé après relecture du conseiller : le passage est journalisé depuis, lecture Q1 de `n-bornes6-lecture4-1`)* ;
- **le chemin invalide sous NH de NV5** a 133 fichiers et 259 dossiers, les mêmes comptes que la copie valide. L'égalité des contenus n'est pas relevée.

**Ce que la passe établit**, sur ces essais seulement :
- **Nix, chemin laissé par un échec** (E1 à E4) :
  - quand le constructeur échoue, ce qu'il a créé sous sa sortie est sorti du bac à sable et reste dans le store, **présent et invalide**. C'est vrai pour une FOD (E1) comme pour une dérivation ordinaire (E3). Sans sortie créée, rien ne reste (E2) ;
  - à une nouvelle construction, Nix efface ce chemin avant de construire : le jeton de E4 a remplacé celui de E1. Le chemin invalide n'est pas repris *(borné après relecture du conseiller : seul le remplacement du jeton est mesuré. Que l'effacement ait lieu avant la construction est lu, N1, `derivation-building-goal.cc`, l. 433 à 443 ; « présente au départ : non », relevé dans le bac à sable, ne le montre pas)* ;
  - cela rend compte de NV4 : `prefetch-npm-deps` crée `_cacache` avant de récupérer quoi que ce soit (`main.rs`, l. 428 et 429, lecture P2). Pour GB, l'accord avec une FOD `goModules` qui n'aurait pas encore créé `$out` n'est pas relu ici. *(Complété après relecture du conseiller : `Cache::init`, journalisée (Q2), crée `content-v2` et `index-v5`. `goModules` ne crée `$out` qu'à l'installation, après `go mod download` (Q3, `module.nix`, l. 155 à 160 et 177 à 191) : cela s'accorde avec GB.)*
- **Nix, `/etc` d'une FOD** (E1, E2) :
  - le bac à sable est en service pour les FOD du démon : 16 entrées du store visibles, uid 1000 ;
  - la FOD voit « hosts: files dns », écrit par Nix, et non la ligne du poste. Elle voit le `/etc/hosts` du poste (même somme) et un `resolv.conf` à une ligne `nameserver` ;
  - une dérivation ordinaire n'a ni `nsswitch.conf` ni `resolv.conf`, et un `hosts` réduit à localhost (E3).
- **go lancé directement, ligne `hosts` du poste** (GH0 à GHN) : mêmes issues qu'avec « hosts: files dns » à la quatrième passe. go sans cgo ignore `mdns4_minimal` et `mymachines` (lecture M3). Cela vaut pour go lancé sur le poste ; **la FOD, elle, a « hosts: files dns »** (E1).
- **npm, empreinte réelle, archive altérée par le proxy** (NV5) :
  - **refus par Nix**, par « hash mismatch ». `prefetch-npm-deps` n'a rien refusé : 0 « couldn't fetch », 66 archives demandées et écrites ;
  - l'archive altérée est en cache **telle qu'envoyée par le proxy**, sous le chemin sha512 tiré du verrou, dont elle n'a pas l'empreinte. Les 65 autres sont conformes. Lecture P mesurée : l'outil ne contrôle pas les archives ;
  - **le contenu altéré est enregistré, valide, sous son vrai hash** (`p3i4di59…`, dériveur NV5), avec une copie invalide sous NH. C'est la forme déjà mesurée pour GA et NF0.
- **npm, empreinte réelle, certificat au mauvais nom** (NV6) :
  - **refus en moins d'une seconde, avant toute requête**. La vérification du pair est coupée, mais curl 8.23.0 contrôle le nom (lectures N3, N4) ;
  - isahc classe l'erreur en `BadServerCertificate`, ni réseau ni délai : aucune reprise. La lecture rend compte des 2 s de NV4 et des 0 s de NV6 ;
  - le message de NV6 est celui de NV4. Ce qui désigne le nom, c'est la paire NV5 et NV6 : même proxy, même recette de certificat, au SAN près. NV5 et ses 66 GET témoignent pour le bon nom ;
  - avec NV3, cela borne ce qu'un proxy à terminaison TLS doit présenter sous l'empreinte réelle : un certificat **au bon nom**, d'un émetteur quelconque. *(Borné après relecture du conseiller : un seul certificat auto-signé est mesuré au bon nom, celui de NV3 et NV5 ; « quelconque » ne vaut que pour lui.)*

**Bornes** :
- Nix 2.34.9, réglages vus par le client (ceux du démon ne sont pas relevés) ; un poste.
- go 1.27.4, un module ; npm, un scénario. Une seule altération : un bit d'une archive de 13 252 octets, servie avec une longueur.
- isahc est lu à son étiquette GitHub. La traduction de `ssl_verify_host` par le crate curl n'est pas lue : NV6 la mesure, avec le reste de la chaîne.
- GH0 à GHN sont go lancé directement, pas la FOD.

**Restent non mesurés**, sans prétendre à l'exhaustivité :
- la FOD elle-même sous un DNS ou un pare-feu changés : **sans privilège, cela ne se mesure plus** ;
- le paquet privé de yarn 4 : **borne composée, non lancée** ;
- npm : le `got:` de NV5 recopié comme `npmDepsHash` (pour `gomod`, T1A et T1B) ; l'installation (`npm ci`) depuis un cache dont un fichier n'a pas l'empreinte de son chemin ;
- Nix : pourquoi une copie invalide reste sous l'empreinte demandée après un « hash mismatch » (lu en partie) ; le réglage `ssl-cert-file` du démon ;
- `gomod` : le lien entre le tunnel vers storage.googleapis.com et une redirection (quatrième passe).

Ce qui revient au propriétaire ne change pas :
- deb et rpm ;
- la place dans la plateforme ;
- la consommation par la 05 et la 06 ;
- `NIX_HASHED_MIRRORS` par l'environnement du démon ;
- la décision sur le constat M2.

S'y ajoute la relecture de cette passe avant toute poussée, de NV5 et NV6 surtout.

**Sur le poste** :
- **dans le store**, copies de banc sans racine attendue *(relevé après relecture du conseiller, `n-bornes6-nettoyage-sec-1` : la copie valide de NV5 a 0 racine, 0 référent hors de la liste et un NAR de 1 081 792 octets ; les chemins invalides n'ont pas de racine à relever ; tailles selon `du` : 37, 37, 1 001 843, 1 001 843 et 0 octets)* :
  - E1 : le chemin invalide `8m61q62d…`, 1 fichier ;
  - E3 : le chemin invalide `dcw0z7gr…`, 1 fichier ;
  - NV5 : la copie invalide sous NH, `i5xcb9in…`, et la copie **valide, au contenu altéré**, sous son vrai hash, `p3i4di59…` ;
  - NV6 : le chemin invalide `kyjp3mng…`, des dossiers vides.
  E2 ne laisse rien. L'effacement de ces cinq chemins est demandé au propriétaire.
- **dans `~/.cache/supply-chain-argo-l3/`** :
  - `cdx-temoins/n-nix-echec`, `n-gosum8-direct` et `n-npm-fetch6` (journaux bruts) sont gardés ;
  - les sources relues par les scripts de lecture sont gardées : `nix-src-2.34.9`, `sources-tierces` ;
  - le dossier `certificat` de `n-npm-fetch6`, qui portait les deux certificats de banc et leurs clés, est **effacé** (20:16:24 UTC) : aucun script ne le relit, et `n-npm-fetch6.sh` le refait à chaque lancement.

**À relire avant toute poussée, en plus** :
- cette passe et son cadrage, NV5 et NV6 surtout (comportements d'outils tiers) ;
- les messages des commits `f2eb4c18` (lectures), `20f17775` (cadrage) et de ces verdicts.

**Aucune recommandation.**

### Corrections après relecture du conseiller (01/12/2026, 20:20:52 UTC)

Le conseiller tient les verdicts. Il a demandé trois choses :
- borner les phrases qui disaient plus que les journaux ;
- journaliser les passages lus hors journal ;
- poser les notes en place dans les passes antérieures.

**Quatrième lecture**, sans prédiction, sans réseau : [cdx-temoin-n-bornes6-lecture4-1](resultats/cdx-temoin-n-bornes6-lecture4-1.log), à 20:19:21 UTC, script [`n-bornes6-lecture4.sh`](cdx-temoins/n-bornes6-lecture4.sh) :
- **Q1** : `linux-derivation-builder.cc`, l. 675 à 679 : pour une FOD, Nix monte le fichier de `ssl-cert-file` sur `/etc/ssl/certs/ca-certificates.crt` quand ce fichier existe. Le client voit `/etc/ssl/certs/ca-certificates.crt` ; la clé n'est pas posée dans `/etc/nix/nix.conf`. Le réglage du démon reste non relevé ;
- **Q2** : `Cache::init` (`cacache.rs`, l. 55 à 60) crée `content-v2` et `index-v5`, appelée avant toute récupération (`main.rs`, l. 428 et 429) ;
- **Q3** : la FOD `goModules` lance `go mod download` à la construction (`module.nix`, l. 155 à 160). Elle ne crée `$out` qu'à l'installation (l. 177 à 191).

**Relevé du store**, en mode sec, sans rien effacer : [cdx-temoin-n-bornes6-nettoyage-sec-1](resultats/cdx-temoin-n-bornes6-nettoyage-sec-1.log), à 20:19:47 UTC, script [`n-bornes6-nettoyage.sh`](cdx-temoins/n-bornes6-nettoyage.sh).
- Les 5 chemins sont recalculés : E3 par sa dérivation, le vrai hash de NV5 par le « got: » du journal `n-npm-fetch6-1`. Le script s'arrête sur une entrée, un proxy altéré ou un nom hors banc ;
- E1, E3, NV5 sous NH et NV6 sont présents et invalides ;
- la copie au contenu altéré de NV5 est valide : 0 racine, 0 référent hors de la liste, NAR de 1 081 792 octets ;
- tailles selon `du` : 37, 37, 1 001 843, 1 001 843 et 0 octets.

**Corrections en place**, en italique :
- **cinquième passe, verdicts** :
  - l'entrée `ssl` cite maintenant Q1 ;
  - E4 est borné au remplacement du jeton. L'effacement avant la construction est lu, pas mesuré ;
  - NV4 et GB s'appuient sur Q2 et Q3 ;
  - « d'un émetteur quelconque » est borné au seul certificat auto-signé mesuré ;
  - « sans racine attendue » est relevé.
- **quatrième passe** :
  - cadrage : le classement isahc, lu (N3) ; l'absence de vérification par l'outil, lue (P) et mesurée (NV5) ;
  - verdicts : le chemin de NV4, lu et mesuré ; la durée de NV4, lue ; « hosts: files dns », la ligne de la FOD (E1) ;
  - liste « Restent non mesurés » : renvoi ici.
- **deuxième passe** : le critère du chemin laissé est ce que le constructeur a créé avant d'échouer, FOD ou non, et pas l'écosystème.

**Effacement demandé au propriétaire** : les 5 chemins du relevé. Le mode `lancer` du script ne sera joué que sur son accord. Il passe la liste entière à `nix-store --delete`, qui refuse tout chemin encore vivant.

**À relire avant toute poussée, en plus** : le message du commit des verdicts, `01cb9f07`, et celui de ces corrections.

**Aucune recommandation.**

### Effacement des copies de banc, sur accord du propriétaire (01/12/2026, 20:27:49 UTC)

**Accord** : « Efface », en réponse à : effacer du store les 5 copies de banc de la cinquième passe.

**Journal** : [cdx-temoin-n-bornes6-nettoyage-1](resultats/cdx-temoin-n-bornes6-nettoyage-1.log), de 20:27:34 à 20:27:39 UTC, script [`n-bornes6-nettoyage.sh`](cdx-temoins/n-bornes6-nettoyage.sh) en mode `lancer`, sans privilège. Le relevé en mode sec est celui des corrections (`n-bornes6-nettoyage-sec-1`).

**Liste** : les 5 chemins, recalculés par le script comme au relevé, qui s'arrête sur une entrée, un proxy altéré ou un nom hors banc :
- E1 (`8m61q62d…`) et E3 (`dcw0z7gr…`), invalides ;
- NV5 sous NH (`i5xcb9in…`), invalide ;
- NV5 sous son vrai hash (`p3i4di59…`), valide, au contenu altéré ;
- NV6 (`kyjp3mng…`), invalide.

**Avant** : comme au relevé en mode sec. La copie valide de NV5 a 0 racine et 0 référent hors de la liste.

**Effacement** : `nix-store --delete` sur la liste entière, code 0, « 5 store paths deleted, 1016.2 KiB freed ».

**Après** :
- les 5 chemins sont absents ;
- l'ancienne sortie `ciqkgcyx…`, la source `iqip331m…` et les quatre proxys altérés sont présents et valides ;
- place utilisée du système de fichiers du store (`df`) : 117 631 Mo avant, 117 628 Mo après. Ce système de fichiers change aussi hors de ces essais : l'écart n'est pas attribué à l'effacement seul.

**Gardés** :
- les entrées et les proxys altérés ;
- les dérivations des essais ;
- dans `~/.cache/supply-chain-argo-l3/`, les dossiers `cdx-temoins/n-nix-echec`, `n-gosum8-direct` et `n-npm-fetch6` (sans leur dossier `certificat`, déjà effacé), ainsi que `nix-src-2.34.9` et `sources-tierces`, que relisent les scripts de lecture.

**Aucune recommandation.**

## Bornes restantes, sixième passe : cadrage et prédictions (01/12/2026, 20:50:11 UTC)

**Lecture de la demande** : « continue », après une nouvelle compaction de la session. C'est lu comme à la cinquième passe : mesurer, sans privilège, ce qui reste mesurable dans la liste « Restent non mesurés » de la cinquième passe, et rien d'autre.
- **Sont repris** :
  - npm : le `got:` de NV5 recopié comme `npmDepsHash`, puis l'installation (`npm ci`) depuis ce cache ;
  - Nix : la copie invalide laissée sous l'empreinte demandée après un « hash mismatch » ;
  - Nix : le réglage `ssl-cert-file` du démon.
- **Ne sont pas lancés** :
  - la FOD elle-même sous un DNS ou un pare-feu changés, qui demande un privilège ;
  - le paquet privé de yarn 4, qui demande d'envoyer un nom privé au registre public ;
  - le lien entre le tunnel vers storage.googleapis.com et une redirection. Le conseiller le tient pour le point le moins utile : les deux hôtes sont déjà mesurés, seule la redirection reste déduite. Le mesurer demanderait de passer go par le proxy à terminaison TLS.

Le plan a été relu par le conseiller après une première orientation ; ses demandes sont reprises ci-dessous.

**Lectures**, avant toute prédiction (commit `4b037371`), sans privilège. Seul accès réseau : `derivation-check.cc` de Nix 2.34.9, en texte, jamais exécuté. Journal [cdx-temoin-n-bornes7-lecture-1](resultats/cdx-temoin-n-bornes7-lecture-1.log), script [`n-bornes7-lecture.sh`](cdx-temoins/n-bornes7-lecture.sh) :
- **L1, buildNpmPackage** :
  - `npmDeps` est un argument, passé tel quel à la dérivation (`default.nix`, l. 58 et 90) ;
  - le crochet de configuration compare le verrou de la source à celui du cache, et s'arrête sur « npmDepsHash is out of date » s'ils diffèrent (`npm-config-hook.sh`, l. 61 à 95) ;
  - son message dit lui-même : « Use `lib.fakeHash` », puis « Copy the 'got: sha256-' value back into the npmDepsHash field » (l. 89 à 91) ;
  - il lance ensuite `prefetch-npm-deps --map-cache`, puis `--fixup-lockfile` (l. 97 à 100), recopie le cache si `makeCacheWritable` est posé (l. 108 à 115), et lance `npm ci` hors ligne (l. 117 à 137).
- **L2, prefetch-npm-deps** :
  - `Cache::put` écrit à l'index l'intégrité **tirée du verrou** quand le verrou en porte une. Le contenu va sous le chemin tiré de cette intégrité. L'intégrité n'est calculée sur le contenu que si le verrou n'en porte pas (`cacache.rs`, l. 62 à 125) ;
  - `fixup_lockfile` ne réécrit une intégrité du verrou que si elle diffère de celle de l'index (`main.rs`, l. 251 à 264). `map_cache` lit l'index (l. 325 à 354). Pour une archive du verrou qui porte une intégrité, les deux sont donc égales : rien n'est réécrit. *(Démenti par les verdicts : vrai pour une entrée à une seule empreinte. Les 71 entrées du verrou à deux empreintes, sha1 et sha512, sont ramenées à leur jeton sha512, comme NV1 l'avait mesuré à la deuxième passe ; « Fixing lockfile » apparaît dans NC0 et NC1. L'entrée de `debug`, à sha512 seule, n'est pas réécrite.)* *(Borné après relecture indépendante : la réécriture des 71 entrées est mesurée sur NV1, même verrou ; pour NC0 et NC1, seul le compte « Fixing lockfile » est relevé, leur verrou réécrit n'est pas relu.)*
- **L3, npm de la dérivation** :
  - le nodejs de la dérivation `modules` est `b71pp6v8…-nodejs-24.22.3` : npm 11.19.1, pacote 21.5.1, cacache 20.0.4, make-fetch-happen 15.0.6, ssri 13.0.1. `makeCacheWritable` vaut 1, `NIX_NPM_FETCHER_VERSION` 1 ;
  - pacote lit d'abord l'archive au cache par l'intégrité du verrou (`fetcher.js`, l. 190 à 200, 296 à 300) ;
  - cacache la relit à travers `ssri.integrityStream`, avec cette intégrité (`read.js`, l. 37 à 69). Un écart donne `EINTEGRITY` (l. 159 à 162) *(Précisé après relecture indépendante : ces lignes sont l'erreur de la lecture en un bloc ; sur la lecture en flux, l. 37 à 69, l'`EINTEGRITY` vient de `ssri.integrityStream`, `index.js`, l. 115 à 122, imprimées au même journal.)* ;
  - pacote écrit alors « cached data for … seems to be corrupted. Refreshing cache. », efface le contenu (l. 300 à 307), puis reprend par l'adresse (l. 313 à 337) ;
  - hors ligne, npm demande au cache le mode `only-if-cached` (`npm-registry-fetch`, l. 208). Une réponse absente donne `ENOTCACHED` (`make-fetch-happen`, `errors.js`, l. 4 et 5). Un contenu illisible au cache fait effacer l'entrée (`entry.js`, l. 343 à 359) ;
  - le code d'erreur final de cette chaîne n'est pas lu jusqu'au bout.
- **L4, Nix 2.34.9, FOD dont l'empreinte ne concorde pas** :
  - pour une FOD, la sortie construite est **recopiée** par sérialisation dans un dossier temporaire du store, avant le calcul de l'empreinte (`derivation-builder.cc`, l. 1751 à 1767, 1795 à 1803) ;
  - c'est cette copie qui va sous le chemin du vrai hash (l. 1853 à 1871) et qui est enregistrée valide (l. 1947 et 1948). Le commentaire dit pourquoi : « if someone fixes the problem by just changing the wanted hash, the redownload … doesn't have to be done again » (l. 1941 à 1946) ;
  - le contrôle de l'empreinte vient **après**. `checkOutputs` lève « hash mismatch in fixed-output derivation » (`derivation-check.cc`, l. 30 à 45, « Throw an error after registering the path as valid ») ;
  - l'exception sort de `registerOutputs` avant `cleanupBuild(true)` (`derivation-builder.cc`, l. 602 à 606). *(Fonctions situées après relecture indépendante, `n-bornes7-lecture2-1`, S1 : la l. 1959 est dans `registerOutputs`, ouverte l. 1417 ; les l. 592 à 606 sont dans `unprepareBuild`, ouverte l. 545.)* Le but la prend et détruit le constructeur (`derivation-building-goal.cc`, l. 968 à 978). La destruction appelle `cleanupBuild(false)` (`derivation-builder.cc`, l. 137 à 159, 2069 à 2080) ;
  - celui du bac à sable sort alors vers le store l'original resté sous le chemin demandé, « for easier debugging » (`chroot-derivation-builder.cc`, l. 157 à 176) ;
  - d'où, lu : sous l'empreinte demandée, l'original, invalide ; sous le vrai hash, une copie, valide.
- **L5, ssl-cert-file** :
  - la valeur par défaut est `/etc/ssl/certs/ca-certificates.crt` s'il est accessible, sinon le paquet du profil par défaut. `NIX_SSL_CERT_FILE` ou `SSL_CERT_FILE` la remplacent (`filetransfer.cc`, l. 37 à 51) ;
  - sur le poste, sans privilège :
    - l'unité du démon n'a aucune ligne `Environment`, ni complément ;
    - le gestionnaire systemd ne porte que `LANG` et `PATH` ;
    - `nix.conf` et `nix.custom.conf` n'ont aucune clé ssl ou cert ;
  - les deux candidats diffèrent : `ca-certificates.crt` du poste, 180 744 octets, `67518dcdea3c2d09…` ; paquet du profil, 530 886 octets, `1f3bd399c0b37191…`. La mesure peut donc trancher. L'environnement réel du processus démon n'est pas lisible sans privilège.

Déjà journalisés, repris tels quels : le choix de `SSL_CERT_FILE` par `fetchNpmDeps`, qui donne le paquet cacert sous une empreinte fausse et `/no-cert-file.crt` sinon (`n-bornes6-lecture3-1`, P1, `default.nix`, l. 319 à 330). Et l'usage qu'en fait `prefetch-npm-deps` : fichier présent, vérification par ce fichier ; fichier absent et `outputHash` posé, `DANGER_ACCEPT_INVALID_CERTS` (`n-bornes5-lecture-1`, L5, `util.rs`, l. 40 à 51).

**Essais** :

| Essai | Borne | Script |
|---|---|---|
| E5, E6 | Nix : copie laissée sous l'empreinte demandée ; réutilisation sous un `got:` recopié ; fichier de certificats d'une FOD. **Sans réseau** | [`n-nix-mismatch.sh`](cdx-temoins/n-nix-mismatch.sh), [`nix-echec.nix`](cdx-temoins/nix-echec.nix) complété |
| T7, NV8, NC0, NC1 | npm : le `got:` de NV5 recopié, puis `npm ci` | [`n-npm-fetch7.sh`](cdx-temoins/n-npm-fetch7.sh), [`npm-consommateur.nix`](cdx-temoins/npm-consommateur.nix) (nouveau), `npm-fetch-proxy.nix`, `npm-fetch.nix` et `proxy-mitm.py` sans changement |

**Bancs** :
- **`nix-echec.nix`**, complété de deux options dont les valeurs par défaut ne changent pas les dérivations de E1 à E3 (vérifié à sec) :
  - `reussir` : le constructeur relève `/etc/ssl` (liste de `/etc/ssl/certs`, taille et début de la somme de `ca-certificates.crt`), puis sort avec le code 0 ;
  - `empreinte` : remplace l'empreinte fausse de la FOD.
- **E5** : FOD sous l'empreinte fausse, `creer` et `reussir`. Son constructeur aboutit ; l'empreinte ne concorde pas.
- **E6** : E5, même nom, sous le `got:` de E5 recopié. C'est la marche que le crochet npm indique.
- **NV8** : NV5 telle quelle, même nom, sous son `got:` (G5) recopié, à travers le même proxy de banc qui altère `debug-4.3.4.tgz`. La copie valide de NV5 sous G5 a été effacée sur accord (`932d4781`). NV8 récupère donc de nouveau : c'est le cas où celui qui altère est encore là. Sous une empreinte qui n'est pas fausse, `SSL_CERT_FILE` vaut `/no-cert-file.crt`, absent : le certificat de banc est accepté, comme pour NV3 et NV5.
- **`npm-consommateur.nix`** : la dérivation `modules` de `npm-fetch.nix` (buildNpmPackage, crochet par défaut, cache rendu écrivable comme dans `npm-construction.nix`), sous un nom propre. Avec `depsHash`, `npmDeps` est remplacé par la FOD de `npm-fetch-proxy.nix` sous cette empreinte et ce nom.
  - **NC0**, témoin positif apparié : les dépendances de `npm-fetch.nix` sous l'empreinte réelle NH. Elles sont absentes du store et seront récupérées des registres, sans proxy ;
  - **NC1** : `npmDeps` = le chemin de NV8. Lancé seulement si ce chemin est valide.
- **T7** : l'archive à altérer à travers le proxy, par curl, comme T4.

**Premiers passages à sec, écartés** :
- [cdx-temoin-n-npm-fetch7-sec-1](resultats/cdx-temoin-n-npm-fetch7-sec-1.log) prévoyait une NV7, la FOD sous l'empreinte fausse (`lib.fakeHash`) à travers le proxy. Son `SSL_CERT_FILE` est le paquet cacert : elle aurait refait NV4, refus de certificat déjà mesuré. *(Relevé après relecture indépendante, `n-bornes7-lecture2-1`, S2 : le journal `n-npm-fetch7-sec-1` ne disait que la clé différente. Réévaluée, NV7 a pour `SSL_CERT_FILE` le `ca-bundle.crt` de `nss-cacert-3.131.1`, et l'empreinte fausse de `commun.sh` est le `lib.fakeHash` du nixpkgs épinglé.)* Elle est retirée. Le témoin sans réseau de ce passage avait ses arguments décalés (« can't open file ») ; il est corrigé ;
- [cdx-temoin-n-nix-mismatch-sec-1](resultats/cdx-temoin-n-nix-mismatch-sec-1.log) précède l'option `empreinte` et E6.

**Passages à sec retenus**, de code 0, de 20:48:16 à 20:48:25 UTC :
- **[cdx-temoin-n-nix-mismatch-sec-2](resultats/cdx-temoin-n-nix-mismatch-sec-2.log)** :
  - E1, E2 et E3 recalculées gardent les dérivations du journal `n-nix-echec-1`. E5 garde celle du premier passage ;
  - E5 : chemin demandé `6ky17hf8…`, chemin fixe de l'empreinte fausse, absent ; à construire. Son constructeur finit par « exit 0 » ;
  - le client voit `sandbox`, `auto-optimise-store` à `true`, et `ssl-cert-file` à `/etc/ssl/certs/ca-certificates.crt`.
- **[cdx-temoin-n-npm-fetch7-sec-2](resultats/cdx-temoin-n-npm-fetch7-sec-2.log)** :
  - le verrou est celui de `n-npm-fetch3`, 72 entrées, toutes avec une intégrité. NV5 recalculée est égale à celle du journal `n-npm-fetch6-1` ;
  - NV8 ne diffère de NV5 que par `buildPhase` (qui passe `outputHash`), `hash`, `outputHash` et la sortie. Son `SSL_CERT_FILE` est `/no-cert-file.crt`, absent du poste ;
  - son chemin est `p3i4di59…`, celui de la copie effacée, absent ;
  - NC0 et NC1 ne diffèrent que par le nom et `npmDeps`. Le `npmDeps` de NC1 est le chemin de NV8. Celui de NC0, `y1c2b2in…`, chemin fixe de NH sous le nom de `npm-fetch.nix`, est absent. Même nodejs, `makeCacheWritable` 1, `--ignore-scripts` ;
  - témoin sans réseau : 502, l'amont étant injoignable.

**Critère, fixé avant de lancer** (demandé par le conseiller) :
- **NC1** :
  - une réussite serait une **altération acceptée** de bout en bout ;
  - un échec qui nomme `debug` ou l'intégrité serait un **refus par npm** ;
  - tout autre échec (EACCES…) serait **non concluant**.
- NC0 doit réussir. Sinon, NC1 ne prouve rien.

**Prédictions**. Ne comptent que les lignes du journal préfixées par le nom de la dérivation :

| Essai | Prédit |
|---|---|
| E5 | code 1 ; 1 ligne « hash mismatch in fixed-output derivation » ; 0 « failed with exit code » ; 12 lignes « ne: » ; `/etc/ssl/certs` ne porte que `ca-certificates.crt`, de 180 744 octets, somme `67518dcdea3c2d09…` (candidat 1, pas le 2) ; `specified:` l'empreinte fausse, `got:` une autre ; **chemin demandé présent, invalide, 1 fichier, jeton du journal** ; **chemin du vrai hash présent, valide, 1 fichier, jeton du journal, dériveur E5** ; jetons identiques, **inodes différents** ; empreintes NAR des deux chemins égales au `got:` et à celle enregistrée ; liens du fichier jeton relevés sans prédiction ; pas de `.chroot` |
| E6 | dérivation différente de E5, sortie égale au chemin du vrai hash de E5, présent et valide avant ; à sec, rien à construire ni à récupérer ; code 0 ; **0 « building »**, 0 ligne « ne: » ; sortie imprimée : ce chemin ; jeton inchangé ; dériveur toujours E5 |
| T7 | code 0, 200, 13 252 octets ; corps **non conforme** au verrou, égal au corps ALTÉRÉ ; au proxy : 1 REQ, 1 RÉP au corps conforme, 1 ALTÉRÉ, forme « longueur », octet 6 626 |
| NV8 | **code 0** ; 1 « building » ; 0 « hash mismatch », pas de `got:` ; 8 « nv-proxy: », 0 « couldn't fetch » ; sortie `p3i4di59…` **valide**, dériveur NV8, empreinte NAR G5 ; au proxy : CONNECT vers les deux registres seulement, 66 REQ, 66 RÉP en 200 aux corps conformes, **1 ALTÉRÉ** sur `debug-4.3.4.tgz` ; cache : 66 fichiers, 65 égaux à leur chemin, **1 égal au corps altéré** |
| NC0 | **code 0** ; 2 « building » (les dépendances sous NH, puis NC0) ; « Validating consistency » 1, « npmDepsHash is out of date » 0, **« Fixing lockfile » 0**, « Making cache writable » 1, « Installing dependencies » 1, « seems to be corrupted » 0, « npm error » 0, « npm failed to install dependencies » 0 ; sortie valide, `debug` 4.3.4 ; nombre d'entrées de `node_modules` sans prédiction |
| NC1 | **code 1** ; 1 « building » (NC1 seule) ; « Validating consistency » 1, « npmDepsHash is out of date » 0, **« Fixing lockfile » 0**, « Making cache writable » 1, « Installing dependencies » 1, **au moins une « seems to be corrupted » qui nomme `debug`**, au moins une « npm error », « npm failed to install dependencies » 1 ; code d'erreur final de npm sans prédiction ; sortie de NC1 absente ; **chemin de NV8 toujours présent et valide après** |

**Pourquoi ces prédictions** :
- E5 et E6 : lecture L4. Le nombre de liens dépend de l'optimisation du store (`optimisePath`, l. 1928 et 1929), qui n'est pas lue au-delà de son appel.
- Fichier de certificats : lecture L5 et Q1 de `n-bornes6-lecture4-1`.
- NV8 : NV5 a rendu G5 avec la même altération. Sous une empreinte qui n'est pas fausse, le certificat de banc est accepté (P1, L5 de `n-bornes5-lecture-1`). Un amont qui changerait une archive ferait un « hash mismatch » : ce serait un écart.
- NC0 et NC1 : lectures L1 à L3. Pour NC1, le verrou porte l'intégrité sha512 de l'archive. L'index du cache porte la même (L2), donc `--fixup-lockfile` ne réécrit rien. npm relit l'archive par cette intégrité (L3).

**Bornes, déjà connues** : le refus attendu de NC1 tient à l'intégrité **du verrou**. Pour une entrée sans intégrité (L2, `cacache.rs`, l. 76 à 83), l'index porterait l'empreinte du contenu reçu, altéré ou non. Ce cas reste lu, non mesuré : c'est l'analogue, pour npm, de la ligne `go.sum` absente de T1B.

**Copies de banc attendues dans le store**, dont l'effacement sera demandé :
- E5 : l'original invalide sous l'empreinte fausse, et la copie valide sous le vrai hash ;
- NV8 : `p3i4di59…`, valide, **au contenu altéré** ;
- NC0 : ses dépendances `y1c2b2in…` (conformes) et sa sortie.

Le dossier `certificat` de `n-npm-fetch7` sera effacé après le lancement : aucun script ne le relit.

**À relire avant toute poussée, en plus** : cette passe (comportements de npm, pacote, cacache et `prefetch-npm-deps`) et les messages de ses commits.

**Aucune recommandation.**

## Bornes restantes, sixième passe : verdicts (01/12/2026, 20:54:32 UTC)

**Journaux**, tous sans privilège et de code 0. Le cadrage est commité à 20:50:12 UTC (`4649601a`) :

| Essais | Journal | Note |
|---|---|---|
| E5, E6 | [cdx-temoin-n-nix-mismatch-1](resultats/cdx-temoin-n-nix-mismatch-1.log) | de 20:50:18 à 20:50:21 UTC, sans réseau |
| T7, NV8, NC0, NC1 | [cdx-temoin-n-npm-fetch7-1](resultats/cdx-temoin-n-npm-fetch7-1.log) | de 20:50:25 à 20:50:36 UTC ; NV8 à 20:50:31, NC0 à 20:50:33, NC1 à 20:50:35 UTC |
| NC0, NC1 : comptes des lignes préfixées | [cdx-temoin-n-npm-fetch7-relecture-1](resultats/cdx-temoin-n-npm-fetch7-relecture-1.log) | à 20:51:05 UTC, sans réseau, sur les journaux bruts gardés |
| la même, complétée du verrou | [cdx-temoin-n-npm-fetch7-relecture-2](resultats/cdx-temoin-n-npm-fetch7-relecture-2.log) | à 20:53:59 UTC : forme des intégrités du verrou, intégrité de `debug` face à celle que nomme npm |

**Erreur de montage, corrigée par relecture** : le journal `n-npm-fetch7-1` ne compte aucune ligne préfixée pour NC0 et NC1. Le script cherchait le préfixe « `<name>`> », dont le nom porte la version (`-0`). Or Nix préfixe les lignes par le nom sans version (`cdx-temoin-n-npm-nc0`).
- Les journaux bruts de Nix, gardés dans `~/.cache`, sont relus par [`n-npm-fetch7-relecture.sh`](cdx-temoins/n-npm-fetch7-relecture.sh), avec les comptes du cadrage, inchangés ; chaque somme est relevée.
- Le script corrigé porte une note datée *(date ajoutée à la note après relecture indépendante)* ; NC0 et NC1 ne sont pas rejouées.
- Le code de sortie, l'état des chemins et la sortie de NC0 viennent du journal `n-npm-fetch7-1`.

| Essai | Prédit (résumé) | Mesuré | Verdict |
|---|---|---|---|
| E5 | code 1 ; 1 « hash mismatch in fixed-output derivation » ; 12 « ne: » ; `/etc/ssl/certs` : `ca-certificates.crt` seul, 180 744 octets, `67518dcdea3c2d09…` ; **chemin demandé présent, invalide, jeton du journal** ; **chemin du vrai hash présent, valide, jeton du journal, dériveur E5** ; jetons identiques, **inodes différents** ; empreintes NAR égales au `got:` et à celle enregistrée | exactement. `got:` `sha256-z25AU7Jn…` ; chemin demandé `6ky17hf8…`, chemin du vrai hash `58l97by5…` ; inodes 43 215 et 43 226 ; 0 s | tenu |
| E6 | dérivation différente, sortie = chemin du vrai hash de E5 ; rien à construire ; code 0 ; **0 « building »**, 0 « ne: » ; jeton inchangé ; dériveur toujours E5 | exactement : dérivation `nx8vav4m…`, sortie `58l97by5…`, dériveur `m9awpivg…` (E5) ; 0 s | tenu |
| T7 | 200, 13 252 octets, corps **non conforme**, égal au corps ALTÉRÉ ; amont conforme ; octet 6 626, forme « longueur » | exactement | tenu |
| NV8 | **code 0** ; 1 « building » ; 0 « hash mismatch » ; 8 « nv-proxy: », 0 « couldn't fetch » ; `p3i4di59…` **valide**, dériveur NV8, NAR G5 ; CONNECT vers les deux registres ; 66 REQ, 66 RÉP 200 conformes ; **1 ALTÉRÉ** ; cache : 66 fichiers, 65 égaux à leur chemin, 1 égal au corps altéré | exactement : 17 CONNECT (16 vers registry.yarnpkg.com, 1 vers registry.npmjs.org) ; ALTÉRÉ sur `debug-4.3.4.tgz`, octet 6 626 ; le fichier `sha512/3d15851ee494dde0…` est le corps altéré ; 1 s | tenu |
| NC0 | **code 0** ; 2 « building » ; « Validating consistency » 1, « out of date » 0, **« Fixing lockfile » 0**, « Making cache writable » 1, « Installing dependencies » 1, « corrupted » 0, « npm error » 0, « npm failed » 0 ; sortie valide, `debug` 4.3.4 | tout, sauf **« Fixing lockfile » 1**. Sortie `4949pdjv…`, 62 entrées dans `node_modules` ; 2 s | **écart** (« Fixing lockfile ») |
| NC1 | **code 1** ; 1 « building » ; « Validating consistency » 1, « out of date » 0, **« Fixing lockfile » 0**, « Making cache writable » 1, « Installing dependencies » 1, **au moins une « seems to be corrupted » qui nomme `debug`**, au moins une « npm error », « npm failed to install dependencies » 1 ; sortie absente ; **chemin de NV8 toujours valide** | tout, sauf **« Fixing lockfile » 1**. 2 « seems to be corrupted », 3 « npm error » ; code final de npm `ENOTCACHED` (sans prédiction) ; 1 s | **écart** (« Fixing lockfile ») ; **critère : refus par npm** |

**Un écart, le même dans NC0 et NC1** : « Fixing lockfile » apparaît une fois, alors que le cadrage prédisait 0.
- **Cause, déjà mesurée** : 71 des 72 entrées du verrou portent deux empreintes, sha1 et sha512. Une seule, celle de `debug`, porte sha512 seule (`n-npm-fetch7-relecture-2`). À la deuxième passe, sur le même verrou, NV1 a observé que `--fixup-lockfile` ramène ces 71 entrées à leur seul jeton sha512 et laisse l'autre telle quelle. *(Borné après relecture indépendante : pour NC0 et NC1, seul le compte est relevé. La lecture de `into_best`, qui garde la plus forte des empreintes d'une entrée, était journalisée aux premières bornes restantes (verdicts de 14:39:32 UTC) : l'écart était prévisible, le cadrage l'a omise.)*
- **Ce qui manquait au cadrage** : la lecture L2 concluait que l'intégrité de l'index et celle du verrou sont égales. C'est vrai pour une entrée à une seule empreinte, pas pour une entrée à deux. Le choix du jeton par `prefetch-npm-deps` (`parse`) n'est pas relu ici ; NV1 en a mesuré l'effet.
- **Effet sur NC1** : aucun. L'entrée de `debug` n'est pas réécrite. L'intégrité que nomme npm, `sha512-PRWFHuSU…`, est celle du verrou de la source ; en hexadécimal, elle commence par `3d15851ee494dde0`, le chemin du fichier altéré du cache (`n-npm-fetch7-relecture-2`). *(Précisé après relecture indépendante : que l'entrée de `debug` ne soit pas réécrite s'accorde avec NV1, sans être relu ici. La comparaison avec le chemin du fichier altéré, relevé dans `n-npm-fetch7-1`, est journalisée par `n-bornes7-lecture2-1`, S3.)*

**Hors prédiction** :
- liens du fichier jeton de E5 : 1 pour l'original sous l'empreinte demandée, 2 pour la copie sous le vrai hash. Cela s'accorde avec l'optimisation du store (`auto-optimise-store` à `true`), qui n'est pas lue au-delà de son appel ;
- **NC1, ordre des messages** :
  - d'abord « npm warn tar zlib: invalid distance too far back » ;
  - puis « cached data for debug@… (sha512-PRWFHuSU…) seems to be corrupted. Refreshing cache. » ;
  - puis « tarball data for debug@… seems to be corrupted. Trying again. » ;
  - enfin `ENOTCACHED`, « cache mode is 'only-if-cached' but no cached response is available ».

  Le message de zlib dit que la décompression a cassé : le bit inversé est au milieu du flux compressé. pacote tient pour données corrompues `EINTEGRITY` et `Z_DATA_ERROR`, code des erreurs de zlib (`fetcher.js`, l. 252 à 254, journal `n-bornes7-lecture-1`). Que l'erreur relevée porte ce code est déduit : il n'est pas écrit au journal. *(Précisé après relecture indépendante : que `Z_DATA_ERROR` soit le code de cette erreur de zlib n'est pas lu. Le journal brut de NC1 n'a aucune ligne `EINTEGRITY` ni `Z_DATA_ERROR`, `n-bornes7-lecture2-1`, S4.)* **Le premier signal relevé est donc l'erreur de zlib, non le contrôle d'intégrité seul** ;
- « lignes qui nomment debug » : 4 dans NC1. L'une est le nom du journal de npm (`…-debug-0.log`) ; trois nomment l'archive.

**Ce que la passe établit**, sur ces essais seulement :
- **Nix, FOD dont l'empreinte ne concorde pas** (E5, lecture L4) :
  - sous l'empreinte demandée reste **l'original**, invalide, sorti du bac à sable par le nettoyage ;
  - sous le vrai hash, **une copie**, valide : même contenu (jetons et empreintes NAR égaux), inodes différents.
  - La raison, restée « lue en partie » à la cinquième passe, est ainsi lue et mesurée. *(Borné après relecture indépendante : E5 mesure deux fichiers de même contenu, d'inodes différents, l'un invalide sous l'empreinte demandée, l'autre valide sous le vrai hash. Lequel est l'original, l'ordre entre l'enregistrement et le contrôle, et la sortie par le nettoyage sont lus (L4), non mesurés : la mesure s'accorde avec la lecture. Le commentaire de Nix sur l'enregistrement était déjà lu aux premières bornes restantes, R3 ; ce qui est neuf ici, c'est la copie par sérialisation et le nettoyage par destruction.)* Nix enregistre la copie avant de contrôler l'empreinte, pour qu'on n'ait pas à tout récupérer de nouveau en recopiant le `got:` (commentaire l. 1941 à 1946).
- **Nix, `got:` recopié** (E6) : sous ce `got:`, même nom, **rien n'est reconstruit**. Nix rend le chemin déjà valide, dont le dériveur reste la dérivation de l'empreinte fausse. Un contenu reçu à la première construction devient ainsi, sans nouvelle récupération, le résultat sous l'empreinte recopiée. *(Borné après relecture indépendante : E5 ne reçoit rien, son jeton est créé par le constructeur ; « reçu » vaut ici « produit ». E6 rejoint T1A (`gomod`, deuxième passe) et NF1 (npm, contenu conforme).)*
- **Nix, `ssl-cert-file` du démon** (E5, L5) :
  - la FOD voit, sous `/etc/ssl/certs/ca-certificates.crt`, le fichier de même nom du poste, de même taille et de même somme, et non le paquet du profil par défaut *(borné après relecture indépendante : seuls les 16 premiers caractères hexadécimaux de la somme sont comparés)* ;
  - avec l'unité sans `Environment` et `nix.conf` sans clé, cela s'accorde avec la valeur par défaut lue ;
  - l'environnement réel du processus démon reste non lu (privilège).
- **npm, `got:` de NV5 recopié** (NV8, NC0, NC1) :
  - **Nix accepte** : sous G5, la FOD aboutit avec le contenu altéré, valide (NV8). Ici, celui qui altère était encore là. Dans le cas où la copie de NV5 serait restée dans le store, E6 montre que rien ne serait même récupéré ; *(Borné après relecture indépendante : déduit de E6, T1A et NF1, non mesuré pour la copie altérée de NV5 ; NV8 a récupéré de nouveau, 66 requêtes.)*
  - **npm refuse à l'installation** : NC1 échoue sur `debug`, sous l'intégrité sha512 du verrou, alors que NC0, même recette sur le cache conforme, réussit. **Critère du cadrage : refus par npm.** L'archive altérée n'atteint pas `node_modules` ;
  - la sortie de la FOD altérée, elle, reste **valide dans le store** après NC1.
  - **Pour `gomod`, la même marche passait** (T1B, deuxième passe : ligne `go.sum` absente et `GOSUMDB=off`). Pour npm, c'est l'intégrité du verrou, relue à l'installation, qui arrête l'altération. *(Corrigé après relecture indépendante : T1B ne mesurait que la FOD `goModules`, où go et Nix acceptaient le contenu altéré ; la construction qui la consomme n'est pas mesurée. La comparaison ne vaut qu'au niveau de la FOD, où Nix accepte aussi NV8. Et ce qui arrête l'altération chez npm n'est pas isolé : le premier signal est l'erreur de zlib, et le journal brut n'a aucune ligne `EINTEGRITY`. npm tient pour corrompue l'archive de `debug`, lue au cache sous l'intégrité du verrou.)*

**Bornes** :
- un scénario npm, une seule archive altérée, un seul bit, au milieu du flux compressé ;
- le refus de NC1 passe d'abord par zlib : **le contrôle d'intégrité seul n'est pas isolé**. Une altération qui garde un flux gzip valide (par exemple dans l'en-tête, hors de tout contrôle de gzip) l'isolerait ; elle n'est pas mesurée ;
- une entrée du verrou **sans intégrité** reste lue, non mesurée. L'index porterait alors l'empreinte du contenu reçu (`cacache.rs`, l. 76 à 83). C'est l'analogue, pour npm, de la ligne `go.sum` absente ;
- les consommateurs autres que `npm ci` (un outil qui lirait le cache ou la sortie de la FOD) ne sont pas mesurés. Que le SBOM de cyclonedx-npm, fait après l'installation, manque est déduit de l'échec, non mesuré ;
- Nix 2.34.9, un poste ; npm 11.19.1.

**Restent non mesurés**, sans prétendre à l'exhaustivité :
- la FOD elle-même sous un DNS ou un pare-feu changés : **sans privilège, cela ne se mesure plus** ;
- le paquet privé de yarn 4 : **borne composée, non lancée** ;
- `gomod` : le lien entre le tunnel vers storage.googleapis.com et une redirection ;
- npm : le contrôle d'intégrité seul, avec un flux gzip resté valide ; une entrée sans intégrité ;
- Nix : l'environnement du processus démon (privilège).

Ce qui revient au propriétaire ne change pas :
- deb et rpm ;
- la place dans la plateforme ;
- la consommation par la 05 et la 06 ;
- `NIX_HASHED_MIRRORS` par l'environnement du démon ;
- la décision sur le constat M2.

S'y ajoute la relecture de cette passe avant toute poussée.

**Sur le poste** :
- **dans le store**, copies de banc relevées en mode sec : [cdx-temoin-n-bornes7-nettoyage-sec-1](resultats/cdx-temoin-n-bornes7-nettoyage-sec-1.log), à 20:52:41 UTC, script [`n-bornes7-nettoyage.sh`](cdx-temoins/n-bornes7-nettoyage.sh). Toutes sont sans racine, et les valides sans référent hors de la liste : *(Borné après relecture indépendante : les quatre chemins valides ont 0 racine ; celles du chemin invalide de E5 ne sont pas relevées.)*
  - E5 : l'original invalide `6ky17hf8…` et la copie valide `58l97by5…` (NAR de 488 octets) ;
  - NV8 : `p3i4di59…`, **valide, au contenu altéré** (NAR de 1 081 792 octets) ;
  - NC0 : ses dépendances conformes `y1c2b2in…` (NAR de 1 081 792 octets) et sa sortie `4949pdjv…` (NAR de 4 121 648 octets).

  L'effacement de ces cinq chemins est demandé au propriétaire. Le mode `lancer` du script ne sera joué que sur son accord.
- **dans `~/.cache/supply-chain-argo-l3/`** :
  - `cdx-temoins/n-nix-mismatch` et `n-npm-fetch7` sont gardés : journaux bruts, que relit `n-npm-fetch7-relecture.sh`, et copie du scénario, que relit `n-bornes7-nettoyage.sh` ; *(Corrigé après relecture indépendante : aucun script ne relit `n-nix-mismatch`, qui est effacé à 21:07:50 UTC, heure de la commande d'effacement ; son absence est relevée par `n-bornes7-lecture2-1`, S5. `n-npm-fetch7` reste gardé.)*
  - le dossier `certificat` de `n-npm-fetch7`, qui portait le certificat de banc et sa clé, est **effacé** (20:52:12 UTC) *(heure de la commande d'effacement, hors journal ; absence relevée par `n-bornes7-lecture2-1`, S5)* : aucun script ne le relit.

**À relire avant toute poussée, en plus** :
- cette passe, NC1 surtout (comportements de npm, pacote, cacache et `prefetch-npm-deps`) ;
- les messages des commits `4b037371` (lectures), `4649601a` (cadrage) et de ces verdicts.

**Aucune recommandation.**

### Corrections après relecture indépendante (01/12/2026, 21:09:43 UTC)

**Le conseiller n'a pas pu relire ces verdicts** : son outil était indisponible. À sa place, un sous-agent a relu les deux sections, **en lecture seule** : sans git, sans rien construire, sans le raisonnement de la session. Il avait les journaux, les scripts et les sources gardées.

**Son relevé** : 15 points.
- Aucun « tenu » n'est contredit. Chaque compte, code, chemin, inode, taille de NAR, heure de journal et durée est porté tel quel.
- Tous les numéros de ligne de source cités correspondent au passage imprimé, sauf un, imprécis.
- Les points portent sur des phrases plus fortes que les journaux, sur des faits relevés hors journal et sur une erreur.

**Seconde lecture**, sans prédiction, sans réseau, rien construit : [cdx-temoin-n-bornes7-lecture2-1](resultats/cdx-temoin-n-bornes7-lecture2-1.log), à 21:08:15 UTC, script [`n-bornes7-lecture2.sh`](cdx-temoins/n-bornes7-lecture2.sh). Elle porte au journal ce que les verdicts disaient sans lui :
- **S1** : dans `derivation-builder.cc`, la l. 1959 (`checkOutputs`) est dans `registerOutputs`, ouverte l. 1417 ; les l. 592 à 606 sont dans `unprepareBuild`, ouverte l. 545 ;
- **S2** : NV7, réévaluée, a pour `SSL_CERT_FILE` le `ca-bundle.crt` de `nss-cacert-3.131.1`. L'empreinte fausse de `commun.sh` est le `lib.fakeHash` du nixpkgs épinglé ;
- **S3** : l'intégrité de `debug` au verrou commence, en hexadécimal, comme le chemin du fichier altéré relevé dans `n-npm-fetch7-1` ;
- **S4** : le journal brut de NC1 n'a **aucune** ligne `EINTEGRITY` ni `Z_DATA_ERROR` ; il a 2 lignes « zlib » et 2 « ENOTCACHED » ;
- **S5** : les dossiers `n-npm-fetch7/certificat` et `n-nix-mismatch` sont absents ; `n-npm-fetch7/sorties` et `src` sont présents.

**Corrections en place**, en italique :
- **cadrage** :
  - L3 : sur la lecture en flux, l'`EINTEGRITY` vient de `ssri` (`index.js`, l. 115 à 122), pas des l. 159 à 162 de `read.js` ;
  - L4 : les fonctions sont situées (S1) ;
  - NV7 : son `SSL_CERT_FILE` est relevé (S2) ; il était déduit ;
  - la note de l'écart est bornée : la réécriture des 71 entrées est mesurée sur NV1, pas relue dans NC0 et NC1.
- **verdicts** :
  - **écart « Fixing lockfile »** : la lecture de `into_best` était journalisée aux premières bornes restantes. L'écart était prévisible ; le cadrage l'a omise ;
  - **E5** : la mesure, ce sont deux fichiers de même contenu, d'inodes différents, l'un invalide, l'autre valide. Lequel est l'original, et la sortie par le nettoyage, sont lus, non mesurés. Le commentaire de Nix sur l'enregistrement était déjà lu aux premières bornes restantes ;
  - **E6** : E5 ne reçoit rien, son jeton est produit par le constructeur. E6 rejoint T1A (`gomod`) et NF1 (npm). Pour la copie altérée de NV5, la reprise sans récupération est déduite, non mesurée ;
  - **comparaison avec T1B, corrigée** : T1B ne mesurait que la FOD `goModules`. La construction qui la consomme, côté `gomod`, n'est pas mesurée : la comparaison ne vaut qu'au niveau de la FOD, où Nix accepte aussi NV8 ;
  - **ce qui arrête l'altération chez npm, corrigé** : ce n'est pas isolé. Le premier signal est l'erreur de zlib, et aucune ligne `EINTEGRITY` n'apparaît. npm tient pour corrompue l'archive de `debug`, qu'il lit au cache sous l'intégrité du verrou ;
  - `Z_DATA_ERROR` comme code de cette erreur : non lu ;
  - fichier de certificats : seuls les 16 premiers caractères de la somme sont comparés ;
  - racines : relevées pour les quatre chemins valides seulement ;
  - heures d'effacement : celles des commandes, hors journal ; l'absence est relevée par S5.
- **`~/.cache`, erreur corrigée** : aucun script ne relit `n-nix-mismatch`. Ce dossier de banc a été **effacé** à 21:07:50 UTC. Les mesures sont au journal `n-nix-mismatch-1`, et `n-nix-mismatch.sh` le refait à chaque lancement.
- **`n-npm-fetch7.sh`** : la note de correction porte maintenant sa date.

**Ce que la passe établit, après correction**, sur ces essais seulement :
- **Nix** :
  - après un « hash mismatch », le contenu se trouve sous les deux chemins, avec des inodes différents : invalide sous l'empreinte demandée, valide sous le vrai hash. Lu : le second est une copie, enregistrée avant le contrôle ; le premier est l'original, sorti par le nettoyage ;
  - un `got:` recopié, même nom, reprend le chemin valide sans rien reconstruire (E6, comme T1A et NF1) ;
  - la FOD voit le `ca-certificates.crt` du poste (début de somme et taille).
- **npm, `got:` de NV5 recopié** :
  - Nix accepte le contenu altéré sous G5 (NV8) ;
  - **l'installation échoue**. npm tient pour corrompue l'archive de `debug`, lue au cache sous l'intégrité du verrou, et s'arrête (NC1). NC0, sur le cache conforme, réussit ;
  - **le contrôle d'intégrité seul n'est pas isolé** : le bit inversé casse d'abord la décompression.

**Restent non mesurés** : inchangés depuis les verdicts. S'y ajoute la construction qui consomme la FOD `gomod` de T1B.

**Copies de banc** : inchangées, les cinq chemins du relevé `n-bornes7-nettoyage-sec-1`. **Leur effacement est demandé au propriétaire.**

**À relire avant toute poussée, en plus** :
- cette passe, NC1 surtout ;
- les messages de `4b037371`, `4649601a`, `0489c19f` et de ces corrections.

Le conseiller n'a pas relu cette passe : c'est à savoir pour cette relecture.

**Aucune recommandation.**

### Effacement des copies de banc, sur accord du propriétaire (01/12/2026, 21:11:19 UTC)

**Accord** : « Efface », en réponse à : effacer du store les 5 copies de banc de la sixième passe.

**Journal** : [cdx-temoin-n-bornes7-nettoyage-1](resultats/cdx-temoin-n-bornes7-nettoyage-1.log), de 21:11:02 à 21:11:05 UTC, script [`n-bornes7-nettoyage.sh`](cdx-temoins/n-bornes7-nettoyage.sh) en mode `lancer`, sans privilège. Le relevé en mode sec est `n-bornes7-nettoyage-sec-1`.

**Liste** : les 5 chemins, recalculés par le script comme au relevé. Le script s'arrête sur une entrée, un proxy altéré ou un nom hors banc :
- E5 : l'invalide `6ky17hf8…` et le valide `58l97by5…` ;
- NV8 : `p3i4di59…`, valide, au contenu altéré ;
- NC0 : ses dépendances `y1c2b2in…` et sa sortie `4949pdjv…`, valides.

**Avant** : comme au relevé en mode sec. Les quatre chemins valides ont 0 racine et 0 référent hors de la liste.

**Effacement** : `nix-store --delete` sur la liste entière, code 0, « 5 store paths deleted, 511.6 KiB freed ». Selon `du`, ces chemins faisaient environ 5,8 Mo. Nix ne compte libéré que ce que ne partagent plus d'autres liens durs ; l'écart n'est pas relevé plus avant.

**Après** :
- les 5 chemins sont absents ;
- l'ancienne sortie `ciqkgcyx…`, la source `iqip331m…` et les quatre proxys altérés sont présents et valides ;
- place utilisée du système de fichiers du store (`df`) : 117 692 Mo avant, 117 691 Mo après. Ce système de fichiers change aussi hors de ces essais : l'écart n'est pas attribué à l'effacement seul.

**Gardés** :
- les entrées et les proxys altérés ;
- les dérivations des essais ;
- dans `~/.cache/supply-chain-argo-l3/`, le dossier `cdx-temoins/n-npm-fetch7` (journaux bruts et copie du scénario), que relisent `n-npm-fetch7-relecture.sh` et `n-bornes7-lecture2.sh`.

**Aucune recommandation.**
