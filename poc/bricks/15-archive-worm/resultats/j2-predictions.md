# Brique 15, J2 : prédictions (écrites avant la question)

Écrites le 04/12/2026 (2026-12-04T15:47:29Z), après « Ceph (Recommandé) » (point 3, 2026-12-04T15:46:49Z), avant toute question sur J2 et avant le script. J2 n'est pas accordé. Le script, étape ajoutée à [`j1-releve.sh`](../j1-releve.sh) ou script frère, sera écrit après l'accord et commité avant le passage.

## Ce que J2 ferait, s'il est accordé

Une lecture à distance, en lecture seule, vers **un seul hôte** : `api.github.com` (`gh` sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire). Dépôt `ceph/ceph`, étiquette `v21.2.0` (la `vX.2.Z` la plus haute relevée par le complément de J1). Pages trouvées par leur chemin dans l'arbre à l'étiquette. Rien n'est téléchargé hors des textes de l'API, rien n'est installé. Les hôtes de distribution que citent ces pages sont **relevés, pas joints** : les joindre sera un autre jalon, sur accord nommé.

1. Déploiement sur un seul hôte : pages de `doc/cephadm` et `doc/install` (installation, conteneurs, paquets, archives, miroirs).
2. Forme de distribution : hôtes de paquets et d'images cités, clés et signatures décrites.
3. Journal des opérations de RGW : pages de `doc/radosgw` (Q4 du complément, non établie).
4. Outil d'administration face à Object Lock : lignes du source de `radosgw-admin`, trouvé par chemin sous `src/rgw`, qui citent lock, retention ou bypass.

## Prédictions

| N° | Prédiction | Confiance | Item |
|---|---|---|---|
| R1 | La documentation de cephadm décrit une option pour un cluster d'un seul hôte | moyenne | 1 |
| R2 | cephadm déploie Ceph en conteneurs ; la documentation nomme le registre et la forme des étiquettes d'image | haute | 1, 2 |
| R3 | La page des paquets cite un hôte de téléchargement propre au projet et une clé de signature des paquets (fichier `.asc`) | moyenne | 2 |
| R4 | Aucune page lue ne décrit une signature des images de conteneur (cosign ou autre) | basse | 2 |
| R5 | Le journal des opérations de RGW est documenté (option de configuration qui l'active, contenu par requête) | moyenne | 3 |
| R6 | Le source de `radosgw-admin` cite Object Lock ou la rétention au moins une fois | basse | 4 |
| R7 | Les prérequis d'un hôte cephadm citent un moteur de conteneurs (podman ou docker), python3, systemd et LVM | moyenne | 1 |

**R1, R6 et R7 comptent le plus** : R1 et R7 disent si l'essai tient sur une VM du laptop ; R6 prépare la mesure du point 1 (l'administrateur face à COMPLIANCE), sans la remplacer.

## Ce que J2 ne mesure pas

- Aucun hôte de distribution n'est joint : sommes et signatures réelles non vérifiées.
- Aucun comportement : rien n'est installé, aucune suppression n'est tentée.
