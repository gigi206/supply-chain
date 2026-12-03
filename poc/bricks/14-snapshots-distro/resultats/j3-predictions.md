# Brique 14, J3 : prédictions (écrites le 2026-12-03T08:55:00Z, avant tout lancement)

Statut : **préparation**, rien n'est lancé. Chaque étape demande l'accord nommé du propriétaire.

1. **Banc sur extras** (vault 9.7, 58 rpm, 3,6 Mo), par Pulp puis par reposync. Mesures :
   - signature de Rocky : le repomd et son `.asc` servis tels quels, ou des métadonnées republiées ;
   - immuabilité : ce qui empêche la copie de changer ;
   - place et charge, sans valeur pour 74 Go.
2. **Passage « métadonnées seules » sur AppStream et CRB**, pour les deux outils, avant toute synchronisation complète. Il vise à voir passer les métadonnées de modules et la taille des index, sans tirer de rpm. Prédiction : aucune n'est faite, les deux outils n'ont jamais tourné ici.
3. **Synchronisation complète** (74,11 Go) par l'outil retenu seulement, sur le disque de données attaché à `sc-stockage` (accords : sudo, configuration de la VM, téléchargement).

## Prédictions du banc réseau de reposync (écrites le 2026-12-03T09:26:32Z, avant tout passage autorisé)

Un passage du banc a joint vault 9.7 extras sans accord ([incident](j3-incident.log)). Il a vu le chemin réseau aller jusqu'au bout et la copie contenir un `repomd.xml.asc`. Ce n'est pas une mesure : il fonde les prédictions ci-dessous, que le passage autorisé doit confirmer ou démentir.
- **P1, extras, condition 1** : repomd égal au relevé du 17/11 ; `.asc` présent, valide et identique à celui lu à 08:35. Prédit tenu.
- **P2, extras, comptes** : 58 rpm, chacun au sha256 du primary. Prédit tenu.
- **P3, AppStream et CRB, condition 1** : comme P1. Prédit tenu, par analogie avec extras.
- **P4, AppStream et CRB, condition 3** : chaque type cité par le repomd est copié à son checksum, fichier `modules` compris. Pas de pari : extras n'a pas de modules.
- **P5, transfert** : de l'ordre de 52 à 76 Mo pour l'ensemble.
