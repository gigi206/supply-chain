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

rpm et deb sont hors périmètre : la plateforme les traite déjà sans Hermeto (05 et 06).

**Corpus** ([`corpus.py`](corpus.py)) : les scénarios d'intégration de Hermeto au tag 0.64.0 (archive contrôlée par sha256, lue dans le cache, jamais copiée ici : GPL-3.0). 103 scénarios : 68 avec un SBOM attendu, dont 8 rpm exclus, et 35 sans (refus attendus, ou réussite sans SBOM contrôlé). Les SBOM attendus sont ceux que la CI de Hermeto compare à sa sortie, à l'ordre près (`fetch_deps_and_check_output`) ; Hermeto n'est donc pas relancé pour la partie SBOM. Son code n'est ni exécuté, ni porté.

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

Syft 1.38.0, sans réseau ([`syft_source.py`](syft_source.py)), portées `entier` (comme en service) et `chemin` (mêmes chemins et types que Hermeto). 60 scénarios.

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
