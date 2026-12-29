# Après la brique 16 : quel chantier ensuite, question préparée à sec le 29/12/2026

Lectures locales seulement : le dépôt, le cache de l'hôte et les journaux de session. Ni VM, ni `kubectl`, ni Zot, ni Grafana. Aucun réseau pour préparer cette fiche.

## Où en est le plan

- **Phase 2c** : 07b, 11, 14, 15, 17 et 20 closes, avec leurs réserves ou écarts. La **16 est close sous son seuil** (deux cibles sur quatre). La **13b est en attente** (licences « pas la priorité », 03/12).
- **Phase 4** (README racine, ligne 105) : Traefik de bout en bout, matrice complète, sauvegarde et restauration (brique 12). Environ 4 pw, dont 2 pour la 12.
- **Aucun critère d'entrée en phase 4 n'a été trouvé** dans le README ni dans `docs/` (motifs cherchés le 29/12 : « critère … phase 4 », « entrée en phase », « go phase 4 »), comme pour « go 2c ».
- **Applications déclarées en ressources Kubernetes** : hors du plan. Place donnée par le propriétaire le 10/12 (22:16:27Z, dans une session dérivée) : « après la brique 16 », verbatim.

## Deux échéances

Calculs, pas mesures ; le cluster est éteint et n'est pas relu.

- **Scans** : la porte refuse un scan de plus de 7 jours, ou fait avec une base de vulnérabilités construite plus de 3 jours avant lui (`policy-scan.yaml`, lignes 9 et 10 ; `scan.rego`, lignes 95 à 124). Ces deux règles ne nomment aucun artefact : elles ne visent pas que le deb Ubuntu. Aucun rpm n'est scanné à ce jour. Pour le deb Ubuntu, le délai tombe le 04/01/2027 vers 21:51Z ; pour les autres artefacts, la date du dernier scan n'est pas relue. Un nouveau scan sur une base fraîche, cluster allumé et OpenBao descellé, lève le refus.
- **VEX** : ils expirent le 31/12 vers 20:09Z. Sans effet sur la porte tant qu'aucun scan ne trouve de KEV. Les signer de nouveau demande les accès OpenBao du propriétaire ; selon l'autre session, ceux de l'hôte ont été recréés et ne sont plus ceux du cluster (non vérifié ici).

Laisser passer ces dates ne détruit rien : les preuves restent, la porte refuse jusqu'au scan suivant. **Répondre 1, 2 ou 3 à la question ci-dessous revient à les laisser passer pour l'instant** ; la remise à jour se redemandera à part, au plus tard avant la prochaine mesure qui passe par la porte.

## Les options

### Applications déclarées : choix de confiance

- **Acquis** : une étude du 10/12, hors git, qui décrit un modèle et le confronte à 17 applications réelles. Elle lit des fichiers de packaging à un instant donné ; **aucun build n'a été tenté**. Ses dernières corrections n'ont pas été relues.
- **Premier pas, à sec** : relire l'étude, puis écrire une note de cadrage avec une estimation et les choix à soumettre un par un :
  1. qui approuve ce qu'une équipe déclare, et où vivent ces objets (piste de l'étude : dans git, revus) ;
  2. dépendances prises dans la distribution, ou figées avec les sources ;
  3. refus, ou marquage, de ce que l'amont a déjà construit.
- **Ensuite**, chaque étape sous accord : une première application réelle construite à la main dans les pipelines signées (piste : caddy, en image), avant tout nouveau type d'objet Kubernetes.
- **Dépendance** : aucune pour ce premier pas. Le choix entre Hermeto et closure se posera plus tard, au plus tard pour les langages autres que Go et npm.
- **Prix** : élargit le PoC au-delà du plan ; pas d'estimation avant la note.

### Brique 12 : sauvegarde et restauration

- **Seuil** : « Restauration complète, puis replay d'un ancien build ». Elle répond aussi à docs/01, ligne 104 (test de restauration de l'archive).
- **Premier pas, à sec** : inventaire de ce qui est à sauver (Zot, Forgejo, OpenBao et ses clés, VSA), lecture du seuil, prédictions.
- **Dépendance** : aucune pour ce premier pas. La mesure demandera les VM et un emplacement de sauvegarde.
- **Réserve** : le propriétaire a dit le 03/11 que perdre les données d'une démo n'est pas un enjeu. La brique vaut donc pour prouver la procédure, pas pour protéger ces données.

### Traefik de bout en bout

- **Mesuré** : fermetures Go et yarn de Traefik avec Hermeto, **sur l'hôte seulement** (F1 de la 03).
- **Manque** : la tâche de la plateforme n'admet que `gomod` et `npm` ; l'interface n'est pas construite dans la chaîne ; Traefik v3.7.17 demande Go 1.27, celles de sample-app sont en 1.26 (07c et 07d) ; aucun packaging rpm ni deb n'a été trouvé par l'étude du 10/12 sous les noms essayés, il serait sans doute à écrire ; les paquets yarn sans somme de contrôle passent même altérés (constat de F1).
- **Matrice** : la « matrice complète » de la phase 4 hérite des deux cibles sur quatre de la 16.
- **Dépendance** : l'outil qui figera yarn, Hermeto ou closure. La bascule vers closure se prépare dans l'autre session et n'est pas décidée.

### Remettre le cluster à jour

- **Contenu** : allumer les trois VM, relancer Alloy, laisser `sc-stockage` rafraîchir la base de vulnérabilités, desceller OpenBao, laisser passer ou lancer les scans, relire la porte, éteindre.
- **Réseau** : la base vient de `grype.anchore.io` (environ 200 Mo). Le timer `base-grype` de `sc-stockage` la télécharge chaque jour à 08:00 UTC et rattrape un passage manqué au démarrage (`Persistent=true`, lu ; rattrapage non remesuré ici).
- **Effet** : repousse le délai des scans de 7 jours. Ne règle pas les VEX.
- **Prix** : un accord pour les VM, à redonner chaque semaine tant que le cluster reste éteint entre deux séances.

## Question

« Quel chantier ouvre-t-on maintenant ? »

| Option (libellé) | Premier pas | Accord demandé par ce premier pas |
|---|---|---|
| **1. « Applications (Reco.) »** | Relecture de l'étude, note de cadrage, estimation | Aucun autre : à sec |
| 2. « Brique 12 » | Inventaire et cadrage | Aucun autre : à sec |
| 3. « Traefik » | Cadrage, puis choix de l'outil pour yarn | À sec, puis une décision qui touche l'autre session |
| 4. « Cluster à jour » | Allumage, base fraîche, descellement, scans, extinction | VM, téléchargement de la base par `sc-stockage`, descellement, Jobs éventuels |

**Pourquoi la première** : les options 1 et 2 commencent toutes deux à sec, sans dépendre de l'autre session. Ce qui les départage est la place que le propriétaire a donnée au chantier « applications ». Répondre 1 n'ouvre que la note de cadrage : ni construction, ni objet dans le cluster.

Un simple « Continue » ne vaut pas le choix 1.

Non proposés, car rangés ou clos par le propriétaire : 13b, AlmaLinux 9, CentOS Stream 10, EL8, Konflux, reconstruction récursive, Keycloak, Dependency-Track, GUAC, Argo.

**Réponse** : « Ce que tu veux », verbatim (2026-12-29T14:13:42Z). La session a pris l'option recommandée, la 1 : [brique 21](../../21-applications/README.md).

*Relue par le conseiller après le premier commit de cette fiche (`44881956`) ; les retouches qui ont suivi ne sont pas relues.*
