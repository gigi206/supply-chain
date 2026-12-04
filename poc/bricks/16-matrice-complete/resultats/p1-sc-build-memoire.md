# Brique 16, point 1 : `sc-build` et mémoire, lus dans les résultats archivés

Écrit le 04/12/2026, à partir de 22:38:30Z. **Lecture locale seulement** : résultats archivés des briques 05, 08 et 17, scripts de la 08, ADR 0001 et journal de la session. Aucune requête externe, aucune lecture par ssh, `kubectl` ou `virsh`. Relecture du conseiller faite avant l'écriture.

Ce constat complète celui de [`sc-stockage`](p1-place-sc-stockage.md). Comme lui, il ne conclut pas que la matrice « tient » : le README ne fixe aucun seuil au point 1, et la session n'en propose pas.

## Mémoire de l'hôte : relevé corrigé

Le README de la 16 (ligne 51) écrivait « 61 Go de mémoire, dont 11 Go disponibles ». Ce relevé n'a **aucun journal archivé** ; il vient d'un `free -g` lancé par la session, retrouvé dans le journal de la session :

| Heure (journal de la session) | Total | Libre | Disponible | Contexte |
|---|---|---|---|---|
| 2026-12-04T15:30:37Z | 61 | 11 | **14** | brique 15, avant K4 et K5 (Rook absent) |
| 2026-12-04T16:07:42Z | 61 | 8 | 14 | brique 15, avant K4 |

- `free -g` compte en **Gio**, pas en Go : c'est la même confusion que le « 8,3 Go » de la 15.
- « 11 » était la colonne **libre**, pas la colonne disponible (14).
- Aucun relevé n'a été fait après le retrait de la 15. L'état de l'hôte au cadrage de la 16 n'est pas lu.

Corrigé dans ce commit : README de la 16, ligne 51, et constat de `sc-stockage`, ligne 7.

## Mémoire déclarée par les scripts (rien n'est lu sur les VM)

| VM | vCPU | Mémoire | Source |
|---|---|---|---|
| `sc-confiance` | 4 | 12 Gio sous RKE2 (8 Gio dans le XML, portés à 12 par `vm.sh` si `DISTRO` n'est pas `k3s`) | [`libvirt/sc-confiance.xml`](../../08-trust-plane/libvirt/sc-confiance.xml) ; [`vm.sh`](../../08-trust-plane/vm.sh), ligne 103 |
| `sc-build` | 6 | 10 Gio | [`libvirt/sc-build.xml`](../../08-trust-plane/libvirt/sc-build.xml) |
| `sc-stockage` | 2 | 6 Gio | [`libvirt/sc-stockage.xml`](../../08-trust-plane/libvirt/sc-stockage.xml) |

- `distro.sh` met `k3s` par défaut ; le cluster en service est sous RKE2 (`DISTRO=rke2` passé par les scripts). L'ADR 0001 (ligne 120) écrit les mêmes trois valeurs, « lus ».
- Le total déclaré est de 28 Gio. Les RSS de QEMU archivés par la 08 datent de k3s : ils ne disent pas ce que les VM prennent aujourd'hui.
- L'écart entre le total et le disponible de l'hôte n'est **pas** attribué au PoC : rien ne le mesure.

## Mémoire d'un build : la contrainte lue est la concurrence

- Les preuves de la 08 notent des « passages en séquence (mémoire de sc-build) » ([`preuves.sh`](../../08-trust-plane/preuves.sh), ligne 766).
- Un pod Kata de la 08 limité à 2 CPU et 3 Gi tourne avec QEMU en `-smp 3` et `-m 3104M`, invité à 2,89 Gio ([README de la 08](../../08-trust-plane/README.md), lignes 946 à 948) : la taille de l'invité suit les limites du pod. L'annotation `default_memory` est sans effet ([`kata.sh`](../../08-trust-plane/kata.sh), lignes 323 et 346).
- Quatre cibles construites **l'une après l'autre** n'ajoutent pas de mémoire en même temps ; elles ajoutent du temps. Construites en parallèle, elles en ajouteraient.
- Le nombre de builds par cible relève du point 5, encore ouvert. Ce constat ne propose ni seuil ni parallélisme.

## Disque de `sc-build`

| Relevé | Valeur | Point de mesure | Source |
|---|---|---|---|
| 01/12, 18:50Z, rejeu go-amont (avant M5b-8) | 18 138 075 136 octets | `/` | [`rejeu-go-amont-1-reprise-3.log`](../../08-trust-plane/resultats/rejeu-go-amont-1-reprise-3.log), ligne 503 |
| 04/12, 11:14:10Z, J9 de la 17 | 13 189 Mio (environ 13,83 Go ; le journal écrit « Mo », mais `df -B1M` compte en Mio) | `/var/lib` | [`j9-pose.log`](../../17-hermeticity-trace/resultats/j9-pose.log), ligne 15 |

- Les deux relevés ne portent pas sur le même chemin. Que `/var/lib` soit sur le système de fichiers de `/` n'est établi par aucune source lue.
- Le relevé du 04/12 date de J9 : archive de Tetragon et noyau d'essai posés. J10, J11, le retrait de la 17 et toute la 15 sont venus après.
- **Aucune consommation par jour n'est tirée de ces deux points**, à la différence de `sc-stockage`.

### Coût d'un build rpm sur `sc-build`

- M1b de la 05 : 10 701 484 032 octets libres avant le premier PipelineRun, 10 237 612 032 avant le second ([`m1b-predictions.md`](../../05-rpm-mock/resultats/m1b-predictions.md), ligne 2435), soit 463 872 000 octets.
- C'est proche de l'arbre de 462 194 425 octets que le constat de `sc-stockage` range « hors Zot ». La correspondance n'est **pas établie** : l'écart n'est mesuré qu'une fois, et il peut aussi venir d'images tirées.
- L'espace de travail d'un PipelineRun est un PVC `local-path` de 1 Gi tiré d'un `volumeClaimTemplate` ([`gabarit-sample-app.yaml`](../../08-trust-plane/politique/gabarit-sample-app.yaml), ligne 45). Sa libération suit le retrait du PipelineRun (`purger_pr`, [`commun.sh`](../../08-trust-plane/commun.sh), ligne 114) ; elle n'est pas mesurée build par build.
- Les tailles du constat de `sc-stockage` à ne pas additionner dans Zot (chroot de 509 Mo, arbre de 462 Mo) trouvent ici leur place : elles occupent `sc-build` pendant le build.
- Images de build tirées sur `sc-build` : non relevées. L'image de build deb fait 740 Mo dans Zot, et containerd la garde décompressée.

## Lecture

- **Mémoire** : aucune pression supplémentaire si les builds restent en séquence ; la question dépend du point 5.
- **`sc-build`** : environ 13,8 Go libres au dernier relevé, pris pendant un essai, avant la fin de la 17 et la 15. Un build rpm a pris environ 0,46 Go une fois. Les images de build des quatre cibles sur `sc-build` ne sont pas relevées.
- Aucune question n'est posée sur ce seul constat.
