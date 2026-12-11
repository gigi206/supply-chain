# Brique 16, Ubuntu 24.04 : poches de l'amorce et `xz` (question, préparée à sec)

Écrit le 11/12/2026 après le [jalon I](u24-i-predictions.md) (I1 à I9 tenues). **Lecture locale seulement** : journal de `lecture` de I et index de noble du cache `16/u24` (à T = `20261210T000000Z`). Deux choix indépendants, posés ensemble.

## 1. Poches de l'amorce

Le [dessin](u24-dessin.md) laissait les poches de l'**amorce** au jalon I, « au vu du contenu de l'image ». La racine et le chroot sont déjà fixés : `noble` et `noble-security` (« noble + security (Reco.) », 10/12).

**Mesuré par I4** sur les 92 paquets installés de l'image, comparés au maximum de `noble` et `noble-security` :
- 54 égaux ;
- 12 plus anciens (l'amorce ne les met pas à jour : elle n'installe que sa liste) ;
- **26 plus récents, tous égaux à `noble-updates` à T** (par exemple `libsystemd0` 255.4-1ubuntu8.19, `login` et `passwd`, `procps`, e2fsprogs) ;
- aucun absent des index.

**Non mesuré** : si apt peut installer hors ligne mmdebstrap 1.4.3 et ses dépendances, prises dans `noble` et `noble-security`, sur une image qui porte ces 26 versions. Une dépendance à version exacte vers l'un de ces 26 paquets (par exemple une bibliothèque de systemd) rendrait la liste insatisfiable. C'est ce que la simulation de L1 mesure.

| Option | Effet |
|---|---|
| **« Amorce noble + security (Reco.) »** | Mêmes poches que la racine et le chroot, un seul arbre. L1 simule l'installation sur l'image. **Si la liste est insatisfiable**, L1 s'arrête et une nouvelle question propose d'ajouter `noble-updates` à l'amorce seule |
| « Amorce avec noble-updates » | L'amorce lit aussi `noble-updates` (`main` et `universe`). Couvre d'avance les 26 versions ; deux index de plus par composant dans le miroir de la tâche, et un arbre qui diffère de celui de la racine et du chroot |

**Recommandation : noble + security.** C'est le précédent de la racine et du chroot, et l'écart n'est pas mesuré comme bloquant ; L1 le mesure avant toute tâche.

## 2. `xz` absent de l'image

**Mesuré par I5** : `xz` n'est pas dans l'image `ubuntu:24.04`. Or, sous la forme A, la variante noble de `construire-builder` doit extraire `bin/node` de `node-v26.15.0-linux-x64.tar.xz`, déjà publié dans Zot (N4, définitif). Ma phrase du tour précédent, « `xz` présent dans l'image de la tâche », ne valait que pour la tâche bookworm (graine `627a3614`) ; l'erratum est écrit dans la [question de la forme](u24-node-forme-question.md) et dans les [prédictions de N4](u24-node-n4-predictions.md).

**Lu dans les index** : `xz-utils` 5.6.1+really5.4.5-1ubuntu0.4 est dans `noble-security` (et `noble-updates`), 267 426 octets, `Depends: libc6 (>= 2.34), liblzma5 (>= 5.4.0)`. L'image a déjà `liblzma5` 5.6.1+really5.4.5-1ubuntu0.4 (même version) et `libc6` 2.39. Non mesuré : l'installation elle-même (L1 la simule, le pod d'essai de T l'exécute).

| Option | Effet |
|---|---|
| **« xz-utils dans l'amorce (Reco.) »** | `xz-utils` entre dans la liste d'amorce de L1 (`noble-security`). Il est installé hors ligne avec mmdebstrap, avant l'extraction de `bin/node`. Aucun nouveau téléchargement maintenant : le `.deb` vient par le miroir de la tâche, comme les autres. L'archive `.tar.xz` déjà dans Zot sert telle quelle |
| « Archive .tar.gz » | N5 prend `node-v26.15.0-linux-x64.tar.gz` (somme dans le même `SHASUMS256.txt.asc` signé, non téléchargée). Demande un nouveau téléchargement nommé et une **nouvelle écriture définitive** dans Zot ; le `.tar.xz` de N4 reste dans Zot sans usage |

**Recommandation : xz-utils dans l'amorce.** Un paquet de 267 Ko signé par l'archive d'Ubuntu, déjà présent dans la chaîne (`xz-utils` 5.4.1-1+deb12u1 figure dans la liste du chroot bookworm, [`d12-l1.log`](d12-l1.log), ligne 189), contre un second téléchargement et un artefact orphelin dans Zot.

## Effet des réponses

Elles ne valent que la préparation à sec : elles fixent les poches et la liste que lira L1. Rien n'est téléchargé, ni écrit dans Zot, ni lancé.

## Relectures

- Aucune à ce stade.
