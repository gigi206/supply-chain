# Brique 15, correction de K5 : nom de Zot sur `sc-stockage` (prédictions écrites avant la question)

Écrites le 04/12/2026, après l'arrêt de K5 à A3, avant toute question et avant le script. Rien n'est accordé. Le script (`k5-hosts.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Cause et choix

Sur `sc-stockage`, `/etc/hosts` (ligne 8) associe `sc-stockage.poc.test` à `127.0.1.1`, où Zot n'écoute pas (il écoute sur `192.168.161.13:5000`). Le fichier est **géré par cloud-init** (en-tête : `manage_etc_hosts` à vrai) : toute modification est défaite au prochain démarrage de la VM.

**Recommandation (relue par le conseiller) : modifier `/etc/hosts` directement, pour la durée de l'essai.** La ligne 8 deviendrait `192.168.161.13 sc-stockage.poc.test sc-stockage`. C'est la cause nommée par la 08c, sans redémarrage de RKE2 ni écart au `registries.yaml` de la 08, et un redémarrage de la VM la défait de lui-même. Un redémarrage pendant l'essai ne casse pas Rook : aucun `imagePullPolicy` dans nos rendus, défaut `IfNotPresent` pour les démons Ceph (documentation de Rook gardée, `ceph-cluster-crd.md`, ligne 35) ; les images déjà tirées restent dans le cache du nœud. **Réserve** : `sc-stockage` a déjà redémarré seule le 03/12 (brique 17) ; un pod neuf après un redémarrage échouerait de nouveau à tirer.

Alternatives lues, non recommandées :
- **le gabarit de cloud-init** (`/etc/cloud/templates/hosts.debian.tmpl`) : la correction survivrait aux redémarrages, mais toucherait la configuration durable de la VM ;
- **un miroir containerd par adresse IP** dans `registries.yaml` de ce seul nœud : redémarrage de RKE2 sur `sc-stockage` et configuration qui diverge de celle de la 08 sur un nœud.

## Ce que le script ferait, s'il est accordé

1. **Avant** : empreinte sha256 de `/etc/hosts`, `getent hosts` des deux noms, `hostname -f`, sockets en écoute sur `127.0.1.1` (**arrêt s'il y en a**) ; copie d'origine sur la VM (`/etc/hosts.avant-k5`) et dans le cache de l'hôte.
2. **Correction** (sudo sur la VM) : la seule ligne 8 remplacée.
3. **Après** : mêmes lectures ; connexion TCP par le nom au port 5000 depuis le nœud, sans sudo.
4. **Reprise de K5** : journal `k5-pose.log` copié, pod de l'opérateur en `ImagePullBackOff` supprimé (son Deployment en recrée un), puis étapes `pose` et `lecture` de `k5-pose.sh` (pas `avant` : l'espace existe déjà).
5. **Retour arrière**, écrit avec le script, lancé à J7 ou sur demande : repose de la copie d'origine, prouvée par son empreinte.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| B1 | Rien n'écoute sur `127.0.1.1` sur `sc-stockage` | haute |
| B2 | Après correction, `getent hosts` donne `192.168.161.13` pour `sc-stockage.poc.test` et pour `sc-stockage` | haute |
| B3 | `hostname -f` reste `sc-stockage.poc.test` | moyenne |
| B4 | Depuis le nœud, une connexion TCP à `sc-stockage.poc.test:5000` aboutit | haute |
| B5 | À la reprise, le pod de l'opérateur tire son image de Zot et devient prêt en moins de 5 minutes (A3) | moyenne |

Les prédictions A4 à A7 de K5 restent celles écrites avant K5.
