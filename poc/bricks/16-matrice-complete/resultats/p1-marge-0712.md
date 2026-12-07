# Brique 16, point 1 relu le 07/12/2026 : la marge de `sc-stockage` après le chantier d'auto-amorçage

Écrit le 07/12/2026, à partir de 08:12:31Z, sur le « continue » du propriétaire (2026-12-07T08:08:23Z), qui ne vaut que la préparation à sec. **Lecture locale seulement** : résultats archivés du chantier d'auto-amorçage et constats du 04/12. Aucune requête externe, aucun ssh, aucun `kubectl`, aucune lecture du vrai Zot. Direction relue par le conseiller avant l'écriture.

Ce relevé met à jour [`p1-place-sc-stockage.md`](p1-place-sc-stockage.md) et [`p1-sc-build-memoire.md`](p1-sc-build-memoire.md), écrits le 04/12, sans les réécrire. Comme eux, il ne fixe aucun seuil.

## Ce qui a changé depuis le 04/12 (lu dans les fichiers)

| Fait | Valeur | Source |
|---|---|---|
| Taille réelle de `/` sur `sc-stockage` | 31 491 104 768 octets (et non 30 Go) | [`disque-ssh.log`](../auto-amorcage/disque-ssh.log), ligne 5 ; [`disque-predictions.md`](../auto-amorcage/disque-predictions.md), ligne 98 |
| Images de Rook et de Ceph laissées par la 15 | **retirées** le 06/12 : 4,396 Go rendus, disque 0,7511 → 0,6115 | [`disque-predictions.md`](../auto-amorcage/disque-predictions.md), ligne 158 |
| Dernier relevé du disque | 0,6129, après R, le 06/12 | [`r-predictions.md`](../auto-amorcage/r-predictions.md), ligne 185 (R-19) |
| Loki | 0,865 Go le 06/12 ; environ 0,17 Go par jour ; rien n'est effacé avant le 31/12 (rétention de 720 h) | [`disque-predictions.md`](../auto-amorcage/disque-predictions.md), lignes 70, 99 et 117 |
| Base Grype | environ 0,2 Go par jour (`vulndb/grype` +0,216 Go en 18 h) ; 11 étiquettes gardées ; date du palier non établie | [`disque-predictions.md`](../auto-amorcage/disque-predictions.md), lignes 65 et 69 |

Le premier déblocage que proposait le README (ligne 51), la purge des images de la 15, est donc **fait**. La ligne 51 est périmée sur ce point ; elle n'est pas réécrite.

## L'addition, étiquetée « extrapolation »

Chaque terme vient des fichiers ci-dessus ; leur somme est une **extrapolation**, pas une mesure.

| Terme | Go | Nature |
|---|---|---|
| Marge sous l'alerte à 0,8, au dernier relevé (0,8 − 0,6129, sur 31 491 104 768 octets) | **+5,89** | calcul sur un relevé |
| Loki jusqu'à 30 jours : environ 5 Go (ligne 118), moins les 0,865 Go déjà écrits | **−4,1** | extrapolation au rythme mesuré |
| Quatre cibles, borne basse du 04/12 | **−2,7** | ordre de grandeur lu, non mesuré |
| **Reste** | **−0,9** | extrapolation |

Ne sont **pas** comptés, et tous font baisser ce reste :

- la base Grype jusqu'à son palier : jusqu'à 0,2 Go par jour, pendant une durée non établie ;
- les deux images de build rpm, de taille non trouvée ;
- le coût des itérations des briques. Le « 2,4 Go en trois jours » relevé le 04/12 ne s'ajoute pas tel quel : il contenait déjà Loki et la base Grype de ces jours-là ;
- ce que le disque a pris depuis le relevé du 06/12, non lu.

L'alerte à 0,8 n'est pas le disque plein : il reste 6,30 Go entre 0,8 et 1 (0,2 × 31 491 104 768 octets). Le reste négatif dit que **l'alerte serait franchie avant la fin de la brique**, pas que le disque serait plein.

**Sans aucune cible**, il reste 5,89 − 4,1 = **1,79 Go** avant la base Grype et les itérations (extrapolation). La base Grype ajoute jusqu'à 0,2 Go par jour jusqu'à son palier, dont la date n'est pas établie. **Que l'alerte soit franchie sans la 16 n'est donc pas établi, mais c'est possible** : la 16 n'en est pas la seule cause.

## Lecture

**L'addition ne tient pas.** La matrice complète ne tient pas sous l'alerte de `sc-stockage` d'ici le 31/12 sans une décision. Les deux décisions possibles sont **déjà en attente** chez le propriétaire depuis le 06/12 :

1. **la rétention de Loki** (720 h, décision D13 de la 19b) ;
2. **la taille du disque de `sc-stockage`** (passé de 20 à 30 Go à la demande de la 05, le 20/11).

Aucune mesure préalable n'est proposée : aucun de ces deux choix n'en dépend.

- **Une première cible tient dans la marge actuelle** : environ 0,97 Go pour une cible deb, d'après la 06, face à 5,89 Go. Le point 1 ne bloque donc pas la première cible.
- **Il bloque les quatre ensemble.**
- Le build réel d'une première cible donnerait la seule mesure de coût par cible que la lecture ne peut pas donner.

## Options, avec leur prix

Chacune est un accord à part. Aucune n'est appliquée ici.

| Option | Ce qu'elle rend | Prix | Accord demandé |
|---|---|---|---|
| **Agrandir le disque après la première cible** | la taille est fixée sur le coût mesuré d'une cible | Le rythme mesuré avant le retrait (0,51 Go en 18 h, soit environ 0,68 Go par jour, Loki et Grype compris) donne environ **8,7 jours** de marge depuis le relevé de R, soit vers le 15/12. **Extrapolation** : l'option ne tient que si le premier build passe avant. | action sur la VM (arrêt, agrandissement, sudo), comme « Agrandir maintenant » du 20/11 (AG1 à AG5, `vm.sh`, ligne 25) |
| **Agrandir le disque maintenant** | la marge tout de suite | taille choisie sans coût mesuré par cible | même action sur la VM |
| **Réduire la rétention de Loki** (par exemple de 720 h à 336 h) | environ 2,6 Go au palier (environ 2,4 Go à 14 jours contre 5 Go à 30 jours, au rythme de 0,17 Go par jour : extrapolation) | **historique d'audit raccourci dans Grafana** : l'exigence « tout consultable dans Grafana » perd 16 jours | changement de configuration du cluster (D13 de la 19b) |

**Place sur l'hôte** (`df -B1` local, 2026-12-07T08:21:23Z) : 40 652 341 248 octets libres sur `/` (40,7 Go), 78 230 130 688 sur `/home` (78,2 Go). L'emplacement du pool libvirt `supply-chain-poc` n'est pas écrit dans le dépôt. Le lire demanderait `virsh`, qui n'est employé que sur demande. On ne sait donc pas encore quelle partition l'agrandissement prendrait.

## `sc-build` : ce que le chantier a laissé (lu dans les fichiers, rien relu sur la VM)

- **PipelineRun de C6** : gardé avec son PVC `pvc-4bee5b5689` de 1 Gi ([`c6-predictions.md`](../auto-amorcage/c6-predictions.md), ligne 155).
- **PipelineRun de R** : gardé avec son PVC `pvc-ee032c97ea` de 2 Gi, dont environ 1,2 Go prévus, non mesurés ([`r-predictions.md`](../auto-amorcage/r-predictions.md), lignes 116 et 187).
- **Autres PipelineRuns gardés** : ceux de la 07d et du rejeu, « comme les précédents ». Leur nombre n'est pas relu.
- **Disque de `sc-build`** : jamais relu depuis J9 de la 17, le 04/12, qui donnait environ 13,8 Go libres sous `/var/lib`. Ni C6 ni R ne l'ont lu.
- **Les PVC ne sont pas retirés** : `purger_pr` supprime, et la session ne l'appelle jamais.
