# Brique 16, Ubuntu 24.04 : N2, second envoi, choix de la ligne de Node (préparé à sec)

Écrit le 11/12/2026, après le verdict « À surveiller, chemin critique » de Node.js amont (réponse à 2026-12-11T08:26:26Z, [grille](verdict-u24-node-amont.md)). **Lecture locale seulement** : mesures de N1 ([journal `reseau`](u24-node-n1-reseau.log), lignes 9 à 16 ; [résultat](u24-node-n1-predictions.md), P2 à P4).

## Candidates (critère du [cadrage](u24-node-cadrage.md), appliqué par N1)

| Ligne | Dernière release | Statut au 10/12/2026 | Fin de vie déclarée | Releases `security` sur 12 mois | Sommes signées |
|---|---|---|---|---|---|
| **26** « Lithium » | v26.15.0 du 2026-12-07 | LTS active depuis le 2026-10-28 | **2029-04-30** | 5 | oui, clé `5BE8A3F6…B168D356` |
| 24 « Krypton » | v24.24.0 du 2026-12-07 | maintenance depuis le 2026-10-20 | 2028-04-30 | 7 | oui, même clé |
| 22 « Jod » | v22.24.0 du 2026-12-07 | maintenance depuis le 2025-10-21 | 2027-04-30 | 7 | oui, même clé |

Le critère retient **26** : la fin de vie la plus lointaine. Les trois lignes ont la même clé et le même jour de release : rien d'autre ne les départage dans les mesures.

## Ce qui n'est pas mesuré avant le choix

- **La glibc de noble** : savoir si le binaire `node` de la ligne choisie tourne sur la glibc de noble ne se mesure qu'en N3, sans réseau : bibliothèques `NEEDED` et versions de symboles `GLIBC_*` requises (`readelf`), comparées au paquet `libc6` des index de noble du cache `16/u24`. Les exigences déclarées par l'amont pour chaque ligne ne sont pas lues.
- **Le contenu de l'archive** (npm, corepack) : lu en N3, comme l'exige la portée du verdict.
- **La sortie de `build.mjs`** : prédite identique pour toute ligne (cadrage), mesurée en N3.

## Repli si la ligne choisie échoue en N3

Le repli n'est **pas automatique** : N3 ne télécharge que l'archive de la ligne choisie. Si la glibc ou le contenu bloque, N3 s'arrête, consigne la mesure et pose une **nouvelle question** : la candidate suivante (24, puis 22), avec un nouveau téléchargement nommé, ou le retrait de la cible (plan de sortie du doc 04, additif de la ligne 226).

## Options

| Option | Effet |
|---|---|
| Ligne 26 (Reco.) | Critère du cadrage : fin de vie 2029-04-30, la plus lointaine ; moins de changements de ligne sur la durée de la cible (support de noble jusqu'au 2029-05-31). N3 prépare `node-v26.15.0-linux-x64.tar.xz` (34 798 980 octets) |
| Ligne 24 | Fin 2028-04-30 ; en maintenance depuis le 2026-10-20. Plus ancienne, mais sans appui mesuré sur la glibc |
| Ligne 22 | Fin 2027-04-30 ; un changement de ligne à prévoir dans moins de 5 mois |

**Recommandation : ligne 26.** C'est le critère écrit avant tout relevé ; aucune mesure ne départage autrement les trois lignes. Le risque sur la glibc est le même inconnu pour les trois.

## Effet de la réponse

La réponse fixe la ligne de N3. N3 est un jalon à accord nommé (téléchargement) : ses prédictions s'écrivent après cette réponse, et rien n'est téléchargé avant l'accord.

## Relectures

- Recommandation à relire par le conseiller avant la question.
