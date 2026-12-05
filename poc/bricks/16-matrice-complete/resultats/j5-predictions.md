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

## Résultats (écrits le 05/12/2026, à partir de 2026-12-05T13:13:47Z)

**Passage** sur « L'archive seule (Reco.) » (réponse à 2026-12-05T13:07:52Z), de 13:13:16Z à 13:13:22Z, code 0. Journal : [`j5-relier.log`](j5-relier.log). Script : [`j5-relier.sh`](../j5-relier.sh), `0c623b66`, corrigé en `9dbf9b3f` après la relecture du conseiller, **avant le passage**, et essayé hors réseau sur deux archives OCI fabriquées (gzip et zstd).

| N° | Verdict | Mesure |
|---|---|---|
| T1 | **Tenue** | 63 692 800 octets ; sha256 égal à celui d'`images.json` (même hôte : cohérence de l'hôte seulement) |
| T2 | **Tenue** | `index.json` désigne un seul manifeste ; 7 membres dans l'archive |
| T3 | **Tenue** | Digest du manifeste de l'archive **égal à `base.digest`** du manifeste de `quay.io/centos/centos:stream10` (`db7fc115…`) ; sha256 du blob recalculé |
| T4 | **Tenue** | Couche gzip, digest recalculé ; **`diff_id` recalculé égal** à celui de la config de l'archive et à celui que déclare la config de quay.io (`86dcf86e…`) |
| T5 | **Tenue** | Config de l'archive : `created` 2026-11-30T04:24:21Z ; historique : l'entrée d'osbuild (« input 'base' ») |
| T6 | **Tenue** | Un hôte, `composes.stream.centos.org`, par construction (HEAD et GET, sans redirection suivie) ; 0 erreur de curl ; environ 64 Mo lus |

**Lecture, au sens du critère fixé avant J4** : deux digests égaux. **L'image `quay.io/centos/centos:stream10` (relevée le 04/12) est reliée au compose `CentOS-Stream-10-20261130.0`** : sa base est l'archive OCI `container-base` publiée par ce compose, à laquelle buildah n'a ajouté que des étiquettes et une commande (historique de J3). Issue : **« compose relié »**.

**Limites.**
- Le `diff_id` de quay.io reste une **déclaration** de sa config : sa couche n'a pas été tirée. L'égalité du manifeste (T3), elle, porte sur un digest du manifeste de quay.io.
- Le compose et son `images.json` viennent du même hôte ; rien n'est signé dans ce que J5 a lu.
- L'archive est **effacée** (lecture allée au bout) ; `index.json`, le manifeste et la config sont gardés en octets bruts dans le cache de l'hôte.

**Pour la question de verdict (à préparer à sec)** : lecture par le précédent des images Rocky (doc 04, ligne 137), avec l'écart « sans source déclarée », désormais réduit à un lien mesuré au compose, et les **trois trous** : processus de sécurité de la distribution non relevé, osbuild sans entrée au doc 04, image non signée.
