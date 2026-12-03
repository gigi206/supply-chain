# Brique 14, J3 : prédictions (écrites le 2026-12-03T08:55:00Z, avant tout lancement)

Statut : **préparation**, rien n'est lancé. Chaque étape demande l'accord nommé du propriétaire.

1. **Banc sur extras** (vault 9.7, 58 rpm, 3,6 Mo), par Pulp puis par reposync. Mesures :
   - signature de Rocky : le repomd et son `.asc` servis tels quels, ou des métadonnées republiées ;
   - immuabilité : ce qui empêche la copie de changer ;
   - place et charge, sans valeur pour 74 Go.
2. **Passage « métadonnées seules » sur AppStream et CRB**, pour les deux outils, avant toute synchronisation complète. Il vise à voir passer les métadonnées de modules et la taille des index, sans tirer de rpm. Prédiction : aucune n'est faite, les deux outils n'ont jamais tourné ici.
3. **Synchronisation complète** (74,11 Go) par l'outil retenu seulement, sur le disque de données attaché à `sc-stockage` (accords : sudo, configuration de la VM, téléchargement).
