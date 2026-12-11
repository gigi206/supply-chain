# Brique 16, Ubuntu 24.04 : N2, second envoi, choix de la ligne de Node (préparé à sec)

Écrit le 11/12/2026, à partir de 08:27:08Z au plus tôt (heure de committer de `e4d90c4a`, borne lue par git), après le verdict « À surveiller, chemin critique » de Node.js amont (réponse à 2026-12-11T08:26:26Z, [grille](verdict-u24-node-amont.md)). **Lecture locale seulement** : mesures de N1 ([journal `reseau`](u24-node-n1-reseau.log), lignes 9 à 16 ; [résultat](u24-node-n1-predictions.md), P2 à P4).

## Candidates (critère du [cadrage](u24-node-cadrage.md), appliqué par N1)

| Ligne | Dernière release | Statut au 10/12/2026 | Fin de vie déclarée | Releases `security` sur 12 mois | Sommes signées |
|---|---|---|---|---|---|
| **26** « Lithium » | v26.15.0 du 2026-12-07 | LTS active depuis le 2026-10-28 | **2029-04-30** | 5 | oui, clé `5BE8A3F6…B168D356` |
| 24 « Krypton » | v24.24.0 du 2026-12-07 | maintenance depuis le 2026-10-20 | 2028-04-30 | 7 | oui, même clé |
| 22 « Jod » | v22.24.0 du 2026-12-07 | maintenance depuis le 2025-10-21 | 2027-04-30 | 7 | oui, même clé |

Le critère retient **26** : la fin de vie la plus lointaine. Les trois lignes ont la même clé et le même jour de release : hors statut et fin de vie, rien ne les départage dans les mesures.

Note sur la colonne `security` : la ligne 26 est née le 2026-05-05 (`schedule.json`) ; son compte porte donc sur environ 7 mois, pas 12.

## Ce qui n'est pas mesuré avant le choix

- **Les bibliothèques de noble** : savoir si le binaire `node` de la ligne choisie tourne dans noble n'est mesuré pour **aucune** des trois lignes. N3 le lit sans réseau : **toutes** les bibliothèques `NEEDED` (dont, s'il y en a, `libstdc++` et `libgcc`) et les versions de symboles requises (`GLIBC_*`, `GLIBCXX_*`, `readelf`), comparées aux paquets des index de noble du cache `16/u24`, puis leur présence **dans la liste du chroot** de noble, pas seulement dans l'index. Les exigences déclarées par l'amont pour chaque ligne ne sont pas lues.
- **L'exécution dans noble** : en N3, `build.mjs` tourne **sur l'hôte**. L'exécution de `node` dans le chroot de noble n'est vue qu'aux jalons T ou B. Le repli ci-dessous peut donc se déclencher **après** N3.
- **Le contenu de l'archive** (npm, corepack) : lu en N3, comme l'exige la portée du verdict.
- **La sortie de `build.mjs`** : prédite identique pour toute ligne (cadrage), mesurée en N3.

## Repli si la ligne choisie échoue en N3

Le repli n'est **pas automatique** : N3 ne télécharge que l'archive de la ligne choisie. Si les bibliothèques ou le contenu bloquent (en N3, ou plus tard en T ou B), le jalon s'arrête, consigne la mesure et pose une **nouvelle question** : la candidate suivante (24, puis 22), avec un nouveau téléchargement nommé, ou le retrait de la cible (plan de sortie du doc 04, additif de la ligne 226).

## Options

| Option | Effet |
|---|---|
| Ligne 26 (Reco.) | Critère du cadrage : fin de vie 2029-04-30, la plus lointaine ; moins de changements de ligne sur la durée de la cible (support de noble jusqu'au 2029-05-31). N3 prépare `node-v26.15.0-linux-x64.tar.xz` (34 798 980 octets) |
| Ligne 24 | Fin 2028-04-30 ; en maintenance depuis le 2026-10-20. Plus ancienne, mais sans appui mesuré sur la glibc |
| Ligne 22 | Fin 2027-04-30 ; un changement de ligne à prévoir dans moins de 5 mois |

**Recommandation : ligne 26.** C'est le critère écrit avant tout relevé ; aucune mesure ne départage autrement les trois lignes. La compatibilité avec les bibliothèques de noble n'est mesurée pour aucune des trois.

## Effet de la réponse

La réponse fixe la ligne de N3, et **ne télécharge rien**. N3 prend **v26.15.0** si la ligne 26 est choisie (la version relevée en N1, avec le sha256 lu dans le texte vérifié de N1), et non la dernière release du jour : une release plus récente demanderait un nouveau relevé. N3 est un jalon à accord nommé (téléchargement) : ses prédictions s'écrivent après cette réponse, et rien n'est téléchargé avant l'accord.

## Réponse

« Ligne 26 (Reco.) », verbatim, réponse reçue à 2026-12-11T08:36:04Z (question posée à 2026-12-11T08:29:30Z). N3 portera sur **v26.15.0** ; ses prédictions s'écrivent ensuite, à sec, avec le téléchargement nommé, et le budget « dans la 16 » (proposé au cadrage, non confirmé) est à poser avant son lancement.

## Erratum (11/12, préparation de N3)

- « puis leur présence **dans la liste du chroot** de noble » : aucune liste n'existe, L1 de noble n'est pas fait. Cette présence devient un critère de **L1**.
- « N3 le lit sans réseau [...] comparées aux paquets des index de noble » : un index ne donne pas les versions de symboles. N3 télécharge donc trois paquets de noble depuis `snapshot.ubuntu.com` ([prédictions de N3](u24-node-n3-predictions.md)). La réponse « Ligne 26 » n'a rien téléchargé.

## Relectures

- Relecture du conseiller faite **après** le commit `11b15787`, avant la question. Retouches faites ensuite : « non mesuré pour aucune des trois » ; « hors statut et fin de vie » ; toutes les `NEEDED` et leur présence dans le chroot ; exécution dans noble vue en T ou B, repli possible après N3 ; épinglage de v26.15.0 ; note sur le compte `security` de la ligne 26 ; heure de début ; la réponse ne télécharge rien.
- **Ces retouches ne sont pas relues** par le conseiller.
