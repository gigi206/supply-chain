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

**Après l'accord** : la marque est remplacée, la liste du dépôt est enregistrée, puis la déclaration. La pose dans le cluster est une autre question.
