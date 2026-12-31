# Après la brique 21 : quel chantier ensuite, question préparée à sec

Écrite le 2026-12-31T10:22:20Z. Lectures du dépôt seulement : ni VM, ni `kubectl`, ni Zot, ni réseau. Elle met à jour la [fiche du 29/12](../16-matrice-complete/resultats/chantier-suivant-question.md), écrite avant la brique 21.

## Ce qui a changé depuis le 29/12

- La brique 21 est close avec réserves. Une application réelle (caddy) est passée par toute la chaîne, en image, en 8,0 h d'effort relevées pour 28 h estimées.
- Trois points sont à rouvrir « à la deuxième application » : la recette par application (choix 2), la version inscrite dans la recette (choix 6), et les outils de rejeu générés pour chaque application ([ADR 0007](../../../docs/adr/0007-constructions-agnostiques.md)).
- Les scans de caddy et du deb Ubuntu expireront ; ils ne seront refaits qu'avant une mesure qui en a besoin (décision du 31/12).

## Les options

### 1. Deuxième application, avec une recette générique

- **Ce que cela apporte** : l'exigence « n'importe quel projet dans n'importe quel langage » n'est pas démontrée par caddy, dont la recette et les outils de rejeu ont été adaptés de ceux de `sample-app`. Une deuxième application dit si une tâche commune et une règle de porte qui compare la recette à la déclaration peuvent remplacer ces copies. C'est la réserve 1 de la brique 21, et en partie la 2.
- **Premier pas, à sec** : une note de cadrage. Elle propose l'application (langage et format), le dessin de la recette générique, une estimation et un seuil, à valider avant toute construction.
- **Limite connue** : la tâche en service qui fige les dépendances n'admet que Go et npm. Un autre langage pose la question de l'outil (Hermeto ou closure), qui touche l'autre session.
- **Risque** : modifier la règle de la porte et des tâches signées. Rien de tel dans le premier pas.

### 2. Brique 12 : sauvegarde et restauration

- **Seuil du plan** : « Restauration complète, puis replay d'un ancien build ». 2 pw.
- **Premier pas, à sec** : inventaire de ce qui est à sauver, prédictions.
- **Réserve** : le propriétaire a dit le 03/11 que perdre les données d'une démo n'est pas un enjeu. La brique prouverait une procédure.

### 3. Traefik de bout en bout

- **Plan** : phase 4, projet réel avec interface web yarn embarquée et branche de packaging.
- **Bloqué par** : le choix de l'outil qui fige yarn, et Go 1.27 que Traefik v3.7.17 demande alors que la chaîne est en 1.26 (détail et preuves dans la fiche du 29/12).
- **Premier pas** : cadrage, puis une décision qui touche l'autre session.

## Recommandation : 1

Elle attaque l'exigence la moins démontrée du PoC, et prépare Traefik : avec une recette commune, il ne demanderait pas une troisième série de copies. Son premier pas ne dépend de personne.

Répondre 1 n'ouvre que la note de cadrage. Ni construction, ni téléchargement, ni objet dans le cluster.

Non proposés, car rangés ou clos par le propriétaire : 13b, AlmaLinux 9, CentOS Stream 10, EL8, Konflux, reconstruction récursive, Keycloak, Dependency-Track, GUAC, Argo.
