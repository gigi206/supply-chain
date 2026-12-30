# Étape D : inscription des tâches de caddy dans la liste revue, prédictions

Écrit le 2026-12-30T11:31:21Z, avant le banc. Hôte seul : ni cluster, ni Zot, ni VM, ni signature. Script : [`caddy-liste-banc.sh`](../caddy-liste-banc.sh). Même méthode que la brique 16 ([modèle](../../16-matrice-complete/resultats/u24-q-predictions.md)).

**Ce que l'inscription change** : deux références ajoutées, aucune retirée ; la liste passe de 30 à 32.

| Clé | Référence | Tâche |
|---|---|---|
| `tekton/tasks/construire-image` | `37f0d395…` | privilégiée, sous Kata, sans réseau ; porte la recette de caddy |
| `tekton/tasks/preparer-entrees` | `3883ee29…` | non privilégiée ; ne nomme pas caddy |

| Id | Mesure | Prédiction |
|---|---|---|
| L-1 | empreintes lues au journal ; fichiers égaux à HEAD ; signatures | conformes ; 5 ; 2 |
| L-2 | liste de départ | `2a44a9dd`, 30 références, aucune des deux |
| L-3 | variante : ajouts, retraits, ordre sous chaque clé | 2, 0, nouvelles en dernier |
| L-4 | tests de la porte, sous les deux listes | 39/39, 39/39 |
| L-5 | provenances réelles : caddy avec la liste de HEAD, caddy et `sample-app` avec la variante | refusée ; admises |
| L-6 | caddy pour un autre dépôt, un autre commit, sans Kata | refusée, chaque fois pour ce seul motif |
| L-7 | déclaration de caddy | refusée avec la liste de HEAD, admise avec la variante |

**Bilan prédit** : 18 contrôles conformes. Confiance haute : le banc de l'étape C a déjà jugé ces provenances avec une liste étendue ; seuls la liste commentée, les tests de la porte et la déclaration sont nouveaux.

**Résultat** ([journal](caddy-liste-banc.log), 2026-12-30T11:31:26Z) : 18 sur 18, bilan prédit tenu.

**Ce que le banc ne prouve pas** : la porte réelle. Les signatures y sont simulées, et la lecture de Zot aussi.

**Portée de l'inscription, à dire au propriétaire** : la porte acceptera ces deux tâches dans toute provenance qu'elle juge, pas seulement pour caddy. C'est la source attendue, prise dans la déclaration, qui lie une image à son application.

**Après l'accord** : la marque est remplacée et la liste du dépôt enregistrée, rien de plus. Trois autres questions restent à part : la déclaration `applications/caddy.json`, la poussée, la pose dans le cluster.

## Préalables lus (2026-12-30T11:33:38Z, demandés par le conseiller)

Tous les scripts et programmes du dépôt qui nomment `taches.yml` ont été cherchés (`git grep`, fichiers `.sh`, `.py`, `.rego`).

| Façon de lire | Où | Effet de l'ajout |
|---|---|---|
| Égalité exacte d'une référence (`listee`, `liste_revue`) | 03, 05, 06, 07d, 08, 16 | aucun : les références d'avant restent |
| Référence unique pour un préfixe donné (`ref_revue`) | 05, 06 | aucun : aucun appel ne vise `construire-image` ni `preparer-entrees` |
| Première référence sous une clé | `preuves.sh` (l. 1210) et `predire-publier-essai.sh` (07c) | aucun : ils ne lisent que `publier-essai` |
| Fichier entier donné à la porte ou copié | 03, 06, 08, 09, 10, `rejeu.sh` par `politique.sh` | deux tâches admises de plus |
| Liste du cluster comparée au dépôt | `porte-go.sh`, `porte-go-4.sh`, `porte-go-9.sh` (07d), `s4d2.sh` (06), `essais-h5-figees.sh` (08c) | **échouent** entre l'enregistrement et la pose |
| Empreinte de la liste écrite en dur | `u24-q-pose.sh` (16) | **échoue** ; pose déjà faite, script terminé |
| Référence exigée absente de la liste | `caddy-porte.py`, donc `caddy-porte.sh` et `caddy-liste-banc.sh` (21) | **échouent** ensuite ; bancs terminés, journaux gardés |

- **Rejeu de zéro** : il poserait la liste nouvelle, qui nommerait deux bundles absents de Zot. Cela n'admet rien de plus.
- **Limite** : lecture, pas exécution. Les scripts des autres branches ne sont pas relus.

## Répétition de l'état final dans une copie du dépôt

Script : [`caddy-liste-copie.sh`](../caddy-liste-copie.sh), enregistré avant d'être lancé.

| Id | Mesure | Prédiction |
|---|---|---|
| L-8 | liste enregistrée, sans déclaration ; déclaration non enregistrée | 0 conforme ; refusée |
| L-9 | déclaration enregistrée : contrôle, source, recette | conforme ; dépôt et commit de caddy ; `37f0d395` |
| L-10 | tests d'`applications.py` ; politique de réserve (`generer.py`), références rendues | OK ; 30 puis 32 |

**Résultat** ([journal](caddy-liste-copie.log), 2026-12-30T11:33:44Z) : 7 sur 7, bilan prédit tenu. Copie effacée.

**Bilan prédit** : 7 contrôles. Confiance moyenne pour L-10 : `generer.py` peut rendre d'autres empreintes que celles de la liste.

## Inscription dans le dépôt

Accord : « Oui », verbatim, 2026-12-30T12:34:56Z, sur la question « J'inscris les deux tâches de caddy dans la liste revue du dépôt ? ». Il couvre la modification de la liste et un commit local ; ni la déclaration, ni la poussée, ni la pose. Script : [`caddy-liste-inscrire.sh`](../caddy-liste-inscrire.sh), enregistré avant d'être lancé.

| Id | Mesure | Prédiction |
|---|---|---|
| L-11 | variante du banc ; liste avant ; liste définitive | `ab2bba31` ; `2a44a9dd`, égale à HEAD ; `b7080d83`, aucune marque |
| L-12 | références ; lignes | 30 puis 32, 0 retirée, les deux de caddy ; 13 ajoutées, 0 retirée |
| L-13 | tests de la porte | 39/39 |
| L-14 | après l'enregistrement | `b7080d83` dans HEAD ; 0 déclaration en vigueur ; dossier absent |

**Résultat** : [7 sur 7](caddy-liste-inscrire-appliquer.log) (2026-12-30T12:36:01Z), puis [3 sur 3](caddy-liste-inscrire-apres.log) (2026-12-30T12:36:11Z). Bilan prédit tenu.

**Bilan prédit** : 7 contrôles, puis 3. Confiance haute : même liste que le banc, aux commentaires près.
