# Brique 16, J5 : relier ou écarter l'archive du compose du 30/11 (prédictions)

Écrit le 05/12/2026, après les résultats de J4 ([`j4-predictions.md`](j4-predictions.md)). **Lecture locale seulement** : métadonnées gardées par J4 dans le cache de l'hôte. Aucune requête externe. Le conseiller a relu la lecture de J4 et ce cadrage **avant l'écriture**. Le script s'écrit après l'accord nommé, et se commite avant le passage.

## Pourquoi

J4 laisse un **candidat non relié** : l'archive `CentOS-Stream-Container-Base-10-20261130.0.x86_64.oci.tar` du compose du 30/11, seule voisine compatible avec l'historique de l'image `quay.io/centos/centos:stream10`. Seul un digest égal la relierait. Il faut lire l'archive elle-même.

## Ce que J5 peut produire

- **« Compose relié »** ou **« Rien »**, jamais « dépôt de définition » : l'archive ne nomme pas la définition de l'image.
- Même reliée, la question de verdict gardera **trois trous** : le processus de sécurité de la distribution (non relevé), osbuild sans entrée au doc 04, et l'image non signée.
- Le repli (décision du propriétaire ou amorçage croisé) fera l'objet d'un **second envoi, après le résultat**.

## Comparables, fixés avant le passage

| Comparaison | Comparable ? | Vaut « relié » si égal |
|---|---|---|
| Digest du manifeste de l'archive, face à `base.digest` du manifeste de quay.io (`db7fc115…`) | oui | **oui** |
| `diff_id` de la couche de l'archive, **recalculé** par le script (sha256 de la couche décompressée), face au `diff_id` déclaré dans la config de quay.io | oui, mais le côté de quay.io reste une **déclaration** (sa couche n'est pas tirée) | **oui**, avec cette limite écrite |
| Digest de la couche | **non** : la couche de quay.io (67 185 386 octets) est plus grosse que l'archive entière (63 692 800 octets) ; compressions différentes | — |

Sans aucune égalité, **le candidat tombe** : issue « Rien ».

**Autres limites** : le sha256 d'`images.json` vient du même hôte que l'archive ; il ne prouve que la cohérence de cet hôte avec lui-même. Si la couche est compressée dans un format que Python ne lit pas sans module externe (zstd), le `diff_id` n'est pas recalculé et la comparaison se limite à la déclaration de l'archive : écart à écrire.

## Geste (prévu ; le script le reprendra après l'accord)

- **Hôte** : `composes.stream.centos.org` seul (joint par J1 et J4). **Un fichier** : le chemin de l'archive lu dans `images.json` gardé par J4, jamais recopié. `HEAD` puis `GET`, **2 requêtes**, HTTPS, sans `-L`, aucune redirection suivie.
- Taille et sha256 contrôlés face à `images.json` avant toute lecture.
- L'archive va dans un **dossier vide** du cache (`~/.cache/supply-chain-poc/16/j5/`). Ses membres sont lus par Python (`tarfile`), **sans extraire la racine** : `oci-layout`, `index.json`, puis le manifeste et la config par leur digest ; sha256 de chaque blob lu recalculé. La couche est lue en flux pour le `diff_id`, jamais extraite.
- **Usage** : la comparaison seulement. Ni amorce, ni épinglage, ni Zot. Après la lecture, l'archive est **effacée** (`find` sur le chemin littéral, `-delete`) ; seuls `index.json`, le manifeste et la config (petits JSON) sont gardés.
- Pour mémoire : le propriétaire a écarté la couche d'AlmaLinux en J2 (second canal des clés). L'usage est différent ici : relier une image à son éditeur.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| T1 | Taille et sha256 de l'archive égaux à ceux d'`images.json` | haute |
| T2 | `index.json` désigne un seul manifeste | moyenne |
| T3 | Le digest de ce manifeste est égal à `base.digest` (`db7fc115…`) | moyenne |
| T4 | Le `diff_id` recalculé de la couche est égal à celui que déclare la config de quay.io | moyenne |
| T5 | L'historique de la config de l'archive porte l'entrée d'osbuild du 2026-11-30T04:24:21Z | moyenne |
| T6 | Hôte joint : `composes.stream.centos.org` seul ; 2 requêtes ; environ 64 Mo lus | haute |

**Lecture attendue si T3 ou T4 tient** : « compose relié » ; la question de verdict suivra, par le précédent Rocky, avec l'écart « sans source déclarée » et les trois trous.

## Variantes, pour la question

| Variante | Effet |
|---|---|
| **L'archive seule** (Recommandé) | Tranche « compose relié » ou « Rien » |
| L'archive, plus les listes `logs/` et `work/` du compose (5 requêtes de liste au plus, aucun fichier) | Seul endroit non lu chez l'éditeur ; n'ajoute aucun comparable fixé ici |
| Pas maintenant | Si la liste continue de glisser d'un compose par jour, celui du 30/11 n'y figure plus vers le 14/12 |

**Portée de l'accord** : un artefact d'environ 64 Mo sur un hôte nommé, pour la comparaison seulement. Ni pod, ni VM, ni Zot, ni signature, ni installation, ni verdict.
