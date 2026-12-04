# ADR 0006 : archive WORM

- **Statut** : **Accepté** le 2026-12-04 (décision du propriétaire, verbatim : « Accepter l'ADR 0006 », réponse reçue à 2026-12-04T21:42:41Z à la question « Accepte-t-on l'ADR 0006 tel qu'il est rédigé ? »), avec ses réserves, ses prérequis de production, ses points non fixés et ses questions ouvertes. L'acceptation ne clôt pas la brique 15. Historique : Proposé (rédigé le 04/12/2026, commit `9893a28b`, corrigé après relecture du conseiller, `2cbe6553`) ; avant, À rédiger.
- **Date** : 2026-12-04
- **Décideurs** : propriétaire du projet
- **Références** : [README de la brique 15](../../poc/bricks/15-archive-worm/README.md), résultats de [J6](../../poc/bricks/15-archive-worm/resultats/j6-predictions.md), du [complément de J6](../../poc/bricks/15-archive-worm/resultats/j6b-predictions.md), de l'[audit](../../poc/bricks/15-archive-worm/resultats/j7-predictions.md) et du [retrait](../../poc/bricks/15-archive-worm/resultats/j7r-predictions.md), [docs/01](../01-exigences.md) (ligne 104), [doc 00](../00-etude-existant.md) (ligne 244), [doc 04](../04-sante-projets.md), [ADR 0000](0000-assembler-ou-adopter.md)

Cet ADR n'a pas de grille chiffrée : l'ADR 0000 n'en fixe aucune pour ce choix, et aucune note n'est donnée ici. Les décisions du propriétaire sont citées mot pour mot, avec l'heure de leur réponse. Ce qui est marqué « lecture de la session » n'a pas été décidé par le propriétaire.

## Contexte

**Énoncé d'origine** ([index des ADR](README.md)) : « Archive WORM (Ceph hors cluster ou S3 Object Lock compliance) ». Seuil de la brique 15 (README racine) : « Suppression refusée ». docs/01, ligne 104 : conservation de 10 ans pour les artefacts, attestations, sources GPL et bases de vulnérabilités datées, par une archive WORM, avec un test de restauration à la brique 12.

**Bornes tranchées par le propriétaire pendant la brique** :
- **Point 1, à qui la suppression doit résister** : « Borne de la 10 (Recommandé) » (2026-12-04T15:27:57Z) : au compte qui écrit l'archive et à l'administrateur de l'archive par son API S3, contournements compris ; root de l'hôte et des VM hors du PoC.
- **Point 2, où** : « Local (Recommandé) » (2026-12-04T15:34:50Z) : sur le laptop, d'abord un essai ; le hors site reste une option de production.
- **Point 3, candidat** : « Ceph (Recommandé) » (2026-12-04T15:46:49Z), puis « Rook (Recommandé) » (2026-12-04T16:47:57Z) : essai par Rook dans le cluster existant, sur une suggestion du propriétaire (« on pourrait simplifier pour le POC avec une seule VM et installer rook ? », 2026-12-04T16:21:16Z).

## Options lues

| Option | Ce que la brique en sait |
|---|---|
| **Ceph RGW par Rook, dans le cluster** | **Mesuré** (essai de la brique 15, retiré) : seuil tenu par l'API S3 (voir « Mesures ») |
| Ceph par cephadm, dans une VM à part | Lu (J1 à J3), préparé à sec, abandonné pour Rook ; même RGW, même API S3 |
| S3 Object Lock COMPLIANCE chez un fournisseur, hors site | Lu seulement ; option de production (point 2) |
| SeaweedFS | Écarté pour un WORM par le relevé B9 du banc Nix (deux contournements d'Object Lock dans ses avis, essayés contre Ceph d'après leur seul intitulé) |
| MinIO | « Risqué » au doc 04 : interdit |
| Garage | Sans Object Lock |
| versitygw, RustFS | Lus par B9, sans entrée au doc 04 |

## Décision proposée

Trois choses distinctes :
- **Mécanisme retenu** : **S3 Object Lock en mode COMPLIANCE**, avec versionnement. C'est ce que la brique 15 a mesuré.
- **Seule mise en œuvre mesurée** : **Ceph RGW (20.2.5) posé par Rook (v1.21.3) dans le cluster du PoC**, un nœud, retiré après l'essai. Ce n'est pas un emplacement de production.
- **Emplacement de production : non fixé et non mesuré** : Ceph hors du cluster de build, ou un fournisseur S3 hors site en COMPLIANCE. Un autre serveur S3 que RGW demanderait ses propres essais.

Verdicts du doc 04 (ligne 130 et 134) : Rook « Sain » (Scorecard 8,8) ; Ceph « À surveiller » (Scorecard 4,6).

## Mesures (brique 15, 04/12/2026)

- **J6** (bucket avec Object Lock, objet en COMPLIANCE de 10 minutes sur l'heure du serveur) : effacement par identifiant de version, rétention raccourcie, passage en GOVERNANCE, en-tête de contournement de gouvernance, clé à barre finale : **refusés (403) au compte d'écriture et au propriétaire du bucket** (« administrateur » de l'essai : un compte S3 créé par Rook, **sans capacité d'administration de RGW**) ; `DeleteBucket` refusé (409) ; témoin positif tenu (une version libre s'efface) ; effacement sans identifiant et écrasement acceptés sans rien détruire ; GOVERNANCE contourné par l'administrateur seul ; après l'échéance, la version s'efface.
- **Complément** (objet de l'administrateur, 3 minutes) : suspension du versionnement refusée (409), désactivation du verrou refusée (400, refus de forme) ; rétention par défaut GOVERNANCE et règle de cycle de vie acceptées **sans changer la rétention de l'objet** ; version toujours ineffaçable après chaque voie.
- **Audit** : les lignes d'accès de RGW, leurs refus et leur auteur sont consultables dans Grafana (18 lignes du compte d'écriture, 14 refus portant un compte), après une extension de la collecte (voir les prérequis).
- **Pose et retrait** : Rook v1.21.3 (signature cosign vérifiée), Ceph 20.2.5 (sans signature trouvée), un nœud, un OSD sur un disque de 10 Gio ; aucun refus d'admission pour les pods de Rook une fois son espace exclu de `pods-isolation` ; retrait complet (0 objet restant, politique égale au fichier de la 08).

## Ce qui n'est pas mesuré (réserves)

- **L'API d'administration de RGW** (« Admin Ops ») : sa page gardée par J2 (`doc/radosgw/adminops.rst`, ligne 2240) décrit « Remove Bucket » avec l'option `purge-objects` (« Remove a bucket's objects before deletion »), réservée à un compte de capacité `buckets=write`. **Non essayée** ; plus mesurable sans reposer Rook. C'est la voie d'un administrateur de RGW, distinct du propriétaire du bucket mesuré.
- **root de l'hôte ou des VM** : `radosgw-admin`, accès direct aux pools, effacement du disque. Hors du PoC (point 1) ; c'est la limite de tout WORM posé sur une machine qu'on administre.
- **L'effet d'une règle de cycle de vie** sur une version verrouillée (rythme du cycle de vie de RGW non lu).
- **La lecture des objets du compte d'écriture par l'administrateur** (refusée par la propriété d'objet S3 ; défaut de conception de l'essai).
- **La tenue dans la durée**, 10 ans compris ; la restauration (brique 12).
- **Les deux contournements de SeaweedFS** ne sont essayés que d'après leur intitulé.

## Prérequis de production (constats de l'essai)

- **Ce que le verrou ne couvre pas** (mesuré) : un objet déposé **sans rétention** s'efface (témoin positif de J6) ; le propriétaire du bucket peut changer la **rétention par défaut** des objets à venir (complément, E3). Il faut donc une rétention par défaut COMPLIANCE sur le bucket et un compte d'écriture qui ne peut pas la changer : **non mesuré**.
- **Capacités de RGW** : aucun compte du service d'écriture ne doit porter de capacité d'administration (`buckets=write`), sous peine de `purge-objects` (non essayé).
- **Séparation** : pour que root du cluster de build ne puisse pas détruire l'archive, la placer hors de ce cluster (Ceph à part ou hors site) ; c'est ce que l'essai dans le cluster ne fournit pas.
- **Audit** : `sc-stockage` ne collecte pas les journaux de ses pods (rôles de la 19b) ; un service d'archive sur ce nœud ne serait pas audité dans Grafana sans `pods.alloy`, posé puis retiré pendant l'essai. À son premier envoi, 15 933 lignes d'historique ont été refusées par Loki (« entry too far behind »), sans toucher l'essai.
- **Nom de Zot** : sur `sc-stockage`, `/etc/hosts` (géré par cloud-init) résout le nom de Zot en `127.0.1.1` : aucun pod de ce nœud ne peut tirer d'image de Zot sans correction (piège connu de la 08c).
- **Privilèges** : Rook demande des OSD privilégiés et des volumes `hostPath`, donc une exclusion de `pods-isolation` et un espace `privileged`.
- **Place** : après l'essai, 8,85 Go libres sur `sc-stockage` (13,3 Go avant), images décompressées non rendues.
- **Image de Ceph** : aucune signature trouvée ; seule son empreinte est vérifiée.

## Non fixé

- **Point 4, ce qui est archivé** (artefacts et referrers de Zot, bundles et rapports de la 01, bases de vulnérabilités datées, sources GPL) et sous quelle forme.
- **Point 5, durée de rétention** : 10 minutes et 3 minutes pour l'essai seulement ; une rétention COMPLIANCE ne se raccourcit pas, et Rook refuse de supprimer un object store qui contient des buckets.
- **Point 6, chemin critique** : la copie WORM comme condition de release serait un changement de verdict.
- **Emplacement de production** (Ceph à part ou hors site).

## Questions ouvertes (propriétaire)

- Emplacement de production de l'archive, et durée de rétention en service.
- Faut-il étendre la collecte des pods à `sc-stockage` dans la 19b, pour tout service posé sur ce nœud ?
- Faut-il retirer de Zot les deux dépôts `amont/` copiés pour l'essai (1,11 Go) ?
