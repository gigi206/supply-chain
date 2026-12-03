# Remplaçant de Hermeto en Go : prédictions du relevé à sec J1

**Écrites** à partir de 2026-12-03T23:10:37Z (`date -u`), **avant toute mesure**. Elles sont commitées à part, avant toute mesure de J1. Aucune n'est vérifiée. Une prédiction démentie sera consignée telle quelle, sans réécriture.

**Ce que J1 relèvera, s'il est accordé** : un script journalisé, en lecture seule, sans réseau sauf `gh api` pour les sources des bibliothèques, sans rien installer, construire ni exécuter du corpus.
- le corpus de Hermeto 0.64.0, dans `~/.cache/supply-chain-argo-l3/hermeto`, après contrôle de l'archive par `corpus.py` ; pour P16 (ajoutée par l'erratum), le code des backends de la même archive, sans rien en exécuter ;
- les sources des bibliothèques Go à leurs étiquettes : `golang.org/x/mod` v0.43.0, `cyclonedx-go` v0.12.0, Trivy v0.77.0, osv-scalibr v0.5.4, Syft v1.57.2.

**Déjà lu, donc hors des prédictions** : les dossiers des lecteurs de Trivy, scalibr et Syft ; `SpecVersion1_6` et `EncodeVersion` de cyclonedx-go ; les paquets `zip` et `sumdb/dirhash` de x/mod ; les comptes de `missing_hash:in_file` du corpus (l. 3123 du README des fermetures) ; les 6 licences sur 77 du verrou npm d'un scénario (l. 4112).

**Aucune prédiction du prototype** : elles seront écrites au dégel, si le propriétaire en décide un, avant la première mesure du prototype.

## Corpus

| N° | Prédiction | Confiance | Ce qui la démentirait |
|---|---|---|---|
| P1 | Chacun des 11 types de langage de la section 3 du cadrage a au moins un scénario dans le corpus, et rpm aussi | moyenne | un type sans aucun verrou dans le corpus |
| P2 | Dans les `package-lock.json` v2 et v3, toute entrée de `packages` résolue sur registry.npmjs.org porte une `integrity` sha512 ; aucune entrée git n'en porte | haute | une entrée du registre sans `integrity`, ou une entrée git avec |
| P3 | Sur l'ensemble des verrous npm, moins de 20 % des entrées de `packages` portent un champ `license` | moyenne | 20 % ou plus |
| P4 | Au moins un `Gemfile.lock` du corpus n'a pas de section `CHECKSUMS` | moyenne | tous l'ont |
| P5 | Pour npm (`packages.*.dependencies`), pnpm v9 (`snapshots`), yarn 1 et yarn berry (`dependencies`), `Cargo.lock` et `uv.lock` (`dependencies`), le graphe tiré du verrou seul atteint toutes les entrées depuis la racine, dans chaque scénario | moyenne | une entrée non atteinte, hors entrées optionnelles d'une autre plateforme |
| P6 | Chaque `yarn.lock` berry du corpus a ses `checksum` préfixés par une clé de cache (forme `10c0/`), et au moins un a des entrées sans `checksum` (`workspace:`, `patch:` ou `link:`) | moyenne | une autre forme de préfixe, ou aucune entrée sans checksum |
| P7 | Dans les `go.sum` du corpus, il y a plus de lignes `/go.mod h1:` que de lignes de zip : des modules du graphe ne sont jamais téléchargés | haute | autant ou moins |
| P8 | Les `rpms.lock.yaml` du corpus portent, par paquet, une adresse, une empreinte, une taille et un dépôt ; aucun n'a de champ de licence ni de paquet source | moyenne | un champ de licence ou de paquet source |

## Bibliothèques

| N° | Prédiction | Confiance | Ce qui la démentirait |
|---|---|---|---|
| P9 | x/mod v0.43.0 a les paquets `modfile` et `module`, et aucun paquet qui exporte la sélection de versions minimales (MVS) | haute | un paquet `mvs` exporté, ou `modfile` absent |
| P10 | Le `go.mod` de x/mod v0.43.0 a au plus 2 `require` ; celui de cyclonedx-go v0.12.0 au plus 5 | moyenne | davantage |
| P11 | Les lecteurs de Trivy pour npm, pnpm, yarn, cargo et uv rendent des arêtes (champ de dépendances par paquet) | moyenne | un de ces lecteurs sans arêtes |
| P12 | Ces mêmes lecteurs de Trivy ne rendent pas l'empreinte du verrou pour la plupart des types (au plus 2 sur 5) | basse | 3 types ou plus avec l'empreinte |
| P13 | Les extracteurs de scalibr rendent l'empreinte ou les arêtes pour au plus la moitié des types de la section 3 | basse | plus de la moitié |
| P14 | Les `go.mod` de Trivy, Syft et scalibr ont chacun plus de 80 `require` directs | moyenne | l'un d'eux en a 80 ou moins |
| P15 | Aucun des trois ne range ses lecteurs dans un module Go à part : les importer tire le module entier | moyenne | un `go.mod` propre au dossier des lecteurs |

**Bornes** : J1 lit des fichiers et des sources ; il ne dit rien du comportement d'un prototype, ni de l'effort d'entretien.

## Erratum et ajout (2026-12-03T23:16:56Z), sur relecture du conseiller, toujours avant toute mesure

- **P1 est retirée des prédictions.** Elle était déjà établie en grande partie par des lectures antérieures : 9 scénarios rpm (l. 2693 du README des fermetures) ; PURL golang, npm, cargo, pypi, gem, maven, rpm et generic dans les SBOM attendus du corpus (l. 2706 à 2710) ; témoins pnpm, yarn 1, uv et bundler sur des scénarios du corpus. Elle ne compte ni comme tenue ni comme démentie.
- **P16, ajoutée** : elle porte sur la lecture de « couvrir » du cadrage (section 1), qui dépend des versions de verrou acceptées.

| N° | Prédiction | Confiance | Ce qui la démentirait |
|---|---|---|---|
| P16a | Hermeto 0.64.0 refuse un `package-lock.json` de `lockfileVersion` 1 | moyenne | il l'accepte |
| P16b | Pour au moins un des types npm, pnpm, yarn, cargo et uv, Hermeto 0.64.0 accepte une version de verrou que `fermer.py` refuse (versions de `fermer.py` : section 3 du cadrage) | basse | les versions acceptées par Hermeto sont incluses dans celles de `fermer.py`, pour les cinq types |

## Additif (2026-12-03T23:25:15Z) : portée des arêtes, toujours avant toute mesure

**Motif** : le propriétaire demande la portée de chaque dépendance (build, test, run…) (additif du cadrage, même heure). Ces prédictions portent sur le fichier qui la porte, type par type, dans les verrous du corpus et, au besoin, dans les manifestes à côté. J1 les relève en même temps que les autres, sans rien lancer.

**Déjà lu, donc hors des prédictions** : les schémas CycloneDX 1.6 et 1.7 (portée par composant : `required`, `optional`, `excluded`), SPDX 2.3 (types de relation `BUILD_`, `TEST_`, `RUNTIME_`, `DEV_`, `OPTIONAL_`, `PROVIDED_DEPENDENCY_OF`) et le vocabulaire `LifecycleScopeType` de SPDX 3.0.1 ; la taxonomie des propriétés CycloneDX (npm, maven, poetry) ; l'état de SPDX 3 dans `spdx/tools-golang` v0.5.7 et `spdx/tools-python` v0.8.5.

| N° | Prédiction | Confiance | Ce qui la démentirait |
|---|---|---|---|
| P17 | `package-lock.json` v2 et v3 : les entrées de `packages` portent des marques `dev`, `optional` ou `devOptional` ; le verrou seul distingue développement et exécution, mais ni build ni test | moyenne | aucune marque, ou une marque propre au build ou au test |
| P18 | `pnpm-lock.yaml` v9 : les `importers` séparent `dependencies`, `devDependencies` et `optionalDependencies` ; la portée des dépendances indirectes n'y est pas écrite par paquet | moyenne | une portée écrite pour chaque paquet indirect |
| P19 | `yarn.lock`, v1 comme berry : aucune marque de portée ; il faut le `package.json` | moyenne | une marque de développement dans le verrou |
| P20 | `Cargo.lock` : aucune sorte de dépendance (normale, développement, build) ; elle est dans le `Cargo.toml` de chaque crate | haute | une sorte écrite dans `Cargo.lock` |
| P21 | `uv.lock` : les groupes de développement et les extras sont écrits (`dev-dependencies`, `optional-dependencies`) ; les dépendances de construction des sdists ne le sont pas | moyenne | groupes absents, ou dépendances de construction écrites |
| P22 | `Gemfile.lock` : aucun groupe ; les groupes (`:test`, `:development`) ne sont que dans le `Gemfile`, du code Ruby | haute | des groupes écrits dans `Gemfile.lock` |
| P23 | `go.mod` et `go.sum` : aucune distinction entre build, test et exécution ; elle exige le graphe des paquets | haute | une distinction écrite dans l'un des deux |
| P24 | `lockfile.json` de maven-lockfile : une portée Maven par dépendance (`compile`, `runtime`, `test`, `provided`) | moyenne | aucune portée par dépendance |
| P25 | `requirements.txt` : aucune portée ; Hermeto lit les dépendances de construction dans un fichier à part (`requirements-build.txt`) | haute | une portée dans le fichier, ou pas de fichier de construction à part dans le code de Hermeto |
