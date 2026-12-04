# Remplaçant de Hermeto en Go : prédictions du prototype

**Écrites** à partir de 2026-12-04T00:14:05Z (`date -u`), **avant toute mesure du prototype** et avant sa première ligne de code. Elles sont commitées seules, avec le [verdict de faisabilité](faisabilite-go.md). Aucune n'est vérifiée. Une prédiction démentie restera écrite telle quelle, sans réécriture.

**Ce qui sera mesuré** :
- **Banc différentiel des lecteurs**, hors réseau. Un script Python neuf, hors de `fermetures/`, appelle `verrous.LECTEURS` (gelé). Le binaire Go a une sous-commande `lire`. Les deux lisent les verrous de cinq corpus du cache `~/.cache/supply-chain-argo-l3` : `hermeto/src`, `fermetures/partie-b`, `fermetures/inedits`, `fermetures/arbre` et `fermetures/sample-app`. Les cas de `essai_lecteurs.py` s'y ajoutent s'ils peuvent être rejoués sans modifier le gel.
- **Pièce R sur sample-app** (gomod et npm), avec le réseau : la fermeture Go est comparée à celle de `fermer.py` par `empreintes.py` et `comparer_fermetures.py`, sans modifier ces scripts, puis les témoins négatifs sont rejoués (archive npm modifiée, zip Go modifié, go.sum modifié).

| N° | Prédiction | Confiance | Ce qui la démentirait |
|---|---|---|---|
| Q1 | Le binaire n'a que la bibliothèque standard : `go.mod` sans `require`, construit avec `GOPROXY=off` et `GOFLAGS=-mod=mod`. | haute | un `require`, ou une construction qui demande le réseau |
| Q2 | Sur les verrous des corpus, au moins 95 % des appels de lecteur donnent la même liste d'entrées que l'oracle, dans le même ordre, ou le même refus. | moyenne | moins de 95 % égaux à la première mesure complète |
| Q3 | Le premier écart viendra du TOML (le lecteur strict refuse un fichier que `tomllib` lit) ou de l'échappement des PURL (`quote`). | moyenne | aucun écart sur ces deux points, ou un premier écart d'une autre cause |
| Q4 | Le port de `yaml_strict` donne, sur tous les YAML du corpus, la même valeur que l'oracle ou le même refus. | moyenne | un YAML lu autrement, ou refusé par un seul des deux |
| Q5 | Sur sample-app, le Go écrit les mêmes chemins sous `deps/`, avec les mêmes sha256, que `fermer.py` : `comparer_fermetures.py` ne relève aucun écart. | haute | un chemin ou une empreinte en plus, en moins ou différente |
| Q6 | Les trois témoins négatifs de sample-app (archive npm modifiée, zip Go modifié, go.sum modifié) sont refusés par le Go comme par l'oracle, et il n'écrit aucun fichier altéré. | haute | un témoin admis, ou un fichier altéré présent sous `deps/` |
| Q7 | Le `bom.json` de sample-app a les mêmes composants (PURL, empreintes, propriétés) que celui de l'oracle. La pièce S y ajoute seulement des arêtes (`dependencies`) et des `scope`, qui sont nouveaux. | moyenne | un composant ou une empreinte différente hors des champs nouveaux |
| Q8 | Le dépôt nu `.git.tar` écrit par le Go est égal octet pour octet à celui de l'oracle pour un même commit. | moyenne | un sha256 différent pour le même commit |
| Q9 | Arêtes : le Go en écrit pour npm, pnpm, yarn 1, yarn 4, cargo, uv, poetry, composer, NuGet, bundler et Maven (lockfile.json). Il n'en écrit aucune pour pip, generic, rpm et conan. Pour gomod, il les écrit depuis les `go.mod` contrôlés. | moyenne | un type de la première liste sans arête, ou une arête inventée pour un type de la seconde |
| Q10 | Portée : `dev` est lu dans le verrou pour npm, pnpm, yarn 1, yarn 4, composer, poetry et Pipfile ; `build` vient de `requirements-build.txt` et de conan ; `test` vient seulement de Maven, et à condition que `lockfile.json` porte la portée. Aucune portée n'est devinée. | moyenne | une portée écrite sans source dans le verrou |
| Q11 | Licences : déclarées pour npm (`package.json` des archives), cargo (`Cargo.toml`), Python (`METADATA` ou `PKG-INFO`) et Maven (POM). Absentes pour gomod. | moyenne | un type de la liste sans licence lue alors que l'archive en déclare une |
| Q12 | Le SPDX 2.3 produit passe la validation de forme du schéma JSON de SPDX 2.3, si ce schéma est dans le cache. Sinon : « non vérifié ». | basse | un refus du schéma |
