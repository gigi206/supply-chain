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

**Sans aucune cible**, deux bornes, toutes deux des **extrapolations** depuis le relevé de R (06/12) :

- **par composants** (Loki environ 0,17 Go par jour, base Grype au plus 0,2 Go par jour) : **pas avant environ 16 jours**. C'est un plancher, pas un plafond : Loki plafonne le 31/12 (+4,1 Go), et Grype à son palier (environ 2,2 Go en tout, dont une part déjà écrite, non lue). Si le reste de Grype jusqu'au palier est sous 1,79 Go (5,89 − 4,1), ces deux composants seuls **n'atteignent jamais** l'alerte ;
- **au rythme total mesuré avant le retrait** (0,51 Go en 18 h, soit environ 0,68 Go par jour, qui porte aussi 0,10 à 0,16 Go par 18 h non attribués) : **environ 8,7 jours**, vers le 15/12.

Sans la 16, l'alerte peut donc être franchie **dès environ 8,7 jours** (rythme total), ou **jamais** (composants seuls, si le reste de Grype tient sous 1,79 Go). **La recommandation d'agrandir ne repose pas sur cette échéance**, mais sur les quatre cibles (−0,9 Go ; 1,5 Go avec Loki à 15 jours).

## Lecture

**L'addition ne tient pas.** La matrice complète ne tient pas sous l'alerte de `sc-stockage` d'ici le 31/12 sans une décision. Les deux décisions possibles sont **déjà en attente** chez le propriétaire depuis le 06/12 ; elles ne s'excluent pas :

1. **la rétention de Loki** : 30 jours, décision D13 (a) du propriétaire du 02/11 ; les options écrites alors étaient 15 jours (b) et l'agrandissement du disque (c) ;
2. **la taille du disque de `sc-stockage`** : passé de 20G à 30G à chaud le 20/11 sur « Agrandir maintenant » (05, AG1 à AG5 ; `vm.sh`, ligne 25).

Aucune mesure préalable n'est proposée : aucun de ces deux choix n'en dépend (vérifié ci-dessous).

- **Une première cible tient dans la marge actuelle** : environ 0,97 Go pour une cible deb, d'après la 06, face à 5,89 Go.
- **Le point bloque les quatre cibles ensemble.**

## Les deux choix sont-ils indépendants, et une mesure en change-t-elle un ?

- **Loki réduit à 15 jours** (environ 2,55 Go au palier, soit 1,7 Go de plus que les 0,865 Go écrits) : 5,89 − 1,7 − 2,7 = **1,5 Go**. Ce chiffre vient avant la base Grype, les images de build rpm et les écritures non attribuées, qui le dépassent vraisemblablement. Il faut donc agrandir le disque même avec Loki réduit : **la recommandation sur le disque ne change pas avec Loki**.
- **L'inverse ne tient pas.** Si le disque n'est pas agrandi, réduire Loki devient le seul levier : 1,5 Go au lieu de −0,9 Go. La recommandation sur Loki dépend donc de la réponse sur le disque. **Deux envois** : le disque (avec la cible), puis Loki **seulement si le disque est refusé**. Si le disque est accepté, D13 (a), soit 30 jours, reste la décision en vigueur, sans question.
- **Attendre la première cible pour fixer la taille** : le précédent du 20/11 est de +10G, sur un qcow2 fin, à chaud. Avec 40G, la marge sous l'alerte gagne environ 8,6 Go (0,8 × 10 Gio). On obtient 5,89 + 8,6 − 4,1 − 2,7 = **environ 7,7 Go** avant la base Grype (palier d'environ 2,2 Go), les images rpm et les itérations (extrapolation). Le coût mesuré d'une cible devrait dépasser l'ordre de grandeur lu de deux à trois fois pour faire changer de pas. **Attendre la première cible ne change donc pas le choix** : cette option n'est pas recommandée (règle du propriétaire sur les mesures préalables).

## Options, avec leur prix

La réponse ne vaut que le choix. **La taille, l'action sur la VM et tout changement de configuration feront chacun un accord nommé à part.** Le pool libvirt est déclaré sous `/var/lib/libvirt/supply-chain-poc` (`vm.sh`, ligne 22), sur le `/` de l'hôte (`df` local, voir [`ag-predictions.md`](ag-predictions.md)).

| Question | Option | Prix |
|---|---|---|
| Loki | **Garder 30 jours** (D13 a) | rien de rendu : environ 4,1 Go de plus d'ici le 31/12 (extrapolation) |
| Loki | **15 jours** (D13 b) | environ 2,5 Go rendus au palier ; **historique d'audit dans Grafana raccourci de 15 jours** ; changement de configuration du cluster |
| Disque | **Agrandir** | action sur la VM (sudo ; à chaud le 20/11), place prise sur l'hôte |
| Disque | **Ne pas agrandir** | les quatre cibles ne tiennent pas sous l'alerte (−0,9 Go, extrapolation) ; sans la 16, l'alerte peut être franchie dès environ 8,7 jours, ou jamais (bornes ci-dessus). L'alerte n'est pas le disque plein : 6,30 Go au-delà |

**Place sur l'hôte** (`df -B1` local, 2026-12-07T08:21:23Z) : 40 652 341 248 octets libres sur `/` (40,7 Go), 78 230 130 688 sur `/home` (78,2 Go). Le 20/11, la 05 notait 61G libres sous `/` ([`m1b-carte.md`](../../05-rpm-mock/resultats/m1b-carte.md), ligne 1131) . **Corrigé le 07/12, après le `df` local de 08:43:31Z** : le pool est déclaré par `vm.sh` (ligne 22) sous `/var/lib/libvirt/supply-chain-poc`, et le `df` local le place sur le `/` de l'hôte. La phrase d'avant (« non lu », « l'une ou l'autre partition ») était fausse. Le prix sur l'hôte (surengagement de 10,1 Go au pire à 40G) est dans [`ag-predictions.md`](ag-predictions.md).

## `sc-build` : ce que le chantier a laissé (lu dans les fichiers, rien relu sur la VM)

- **PipelineRun de C6** : gardé avec son PVC `pvc-4bee5b5689` de 1 Gi ([`c6-predictions.md`](../auto-amorcage/c6-predictions.md), ligne 155).
- **PipelineRun de R** : gardé avec son PVC `pvc-ee032c97ea` de 2 Gi, dont environ 1,2 Go prévus, non mesurés ([`r-predictions.md`](../auto-amorcage/r-predictions.md), lignes 116 et 187).
- **Autres PipelineRuns gardés** : ceux de la 07d et du rejeu, « comme les précédents ». Leur nombre n'est pas relu.
- **Disque de `sc-build`** : jamais relu depuis J9 de la 17, le 04/12, qui donnait environ 13,8 Go libres sous `/var/lib`. Ni C6 ni R ne l'ont lu.
- **Les PVC ne sont pas retirés** : `purger_pr` supprime, et la session ne l'appelle jamais.

*Note du 07/12/2026* : avec le gain réel du 20/11 (10 080 Mio pour +10 Gio), la marge gagnée à 40G vaut 8,46 Go et le reste pour les quatre cibles 7,55 Go (au lieu de 8,6 et 7,7 ci-dessus). Recalcul dans [`ag-predictions.md`](ag-predictions.md).

*Note du 07/12/2026, après l'agrandissement* ([`ag-predictions.md`](ag-predictions.md)) : la marge **mesurée** sous l'alerte vaut 14,09 Go (0,8 × 42 058 584 064 − 19 554 906 112 octets, `apres` à 09:27:48Z). Comme ce relevé compte déjà ce que Loki a écrit depuis le 06/12, l'addition se refait sur la base de 0,865 Go lue le 06/12. Elle donne 14,09 − 4,1 − 2,7 = **environ 7,3 Go** pour les quatre cibles, avant la base Grype jusqu'à son palier, les images de build rpm et les itérations. C'est une extrapolation ; Loki y est compté de façon prudente, puisque sa croissance depuis le 06/12 est déjà dans l'utilisé.

