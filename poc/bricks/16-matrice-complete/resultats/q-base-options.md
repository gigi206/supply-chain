# Brique 16 : base des images de build, options avant la question

Écrit le 04/12/2026, à partir de 23:03:38Z, après le « continue » du propriétaire, lu comme « préparer à sec la question suivante ». **Lecture locale seulement** : dépôt et résultats archivés. Aucune requête externe, aucune lecture dans Zot, sur une VM ou dans le cluster. La relecture du conseiller a eu lieu **avant l'écriture**.

La question vient du doc 04, ligne 223 : « image de base épinglée ou base reconstruite ». C'est elle qui commande les verdicts du point 2 et la place du point 1 ([p1-place-sc-stockage.md](p1-place-sc-stockage.md), ligne 42).

## Ce que font déjà les 05 et 06 : un modèle hybride (lu)

Aucune des deux briques ne prend une image amont telle quelle comme base. Aucune ne s'en passe non plus.

| Brique | Racine | Image amont épinglée, et son rôle | Source |
|---|---|---|---|
| 06 (deb, debian-13) | mmdebstrap depuis l'instantané signé | `debian:trixie` slim (`7378260c…`) : **amorce seulement**, elle porte mmdebstrap et disparaît ensuite (D4 (a)) | [README de la 06](../../06-deb-sbuild/README.md), lignes 60 et 117 ; [`construire-builder.signee.yaml`](../../06-deb-sbuild/builder/construire-builder.signee.yaml), ligne 38 |
| 05 (rpm, rocky-9) | racine des outils par `dnf --installroot` depuis les dépôts signés | `rockylinux:9.8` (`ed654c69…`) : **amorce**, elle porte dnf | [`construire-racine-rpm.signee.yaml`](../../05-rpm-mock/builders/construire-racine-rpm.signee.yaml), ligne 39 |
| 05, suite | chroot de build installé par le bootstrap de mock | `rockylinux:9.7` (`ee90dc0e…`) : **base du bootstrap de mock**, plus dix lignes de rpm ; son contenu entre dans l'environnement de build | [README de la 05](../../05-rpm-mock/README.md), lignes 406 et 539 ; [`outillage-fichiers.txt`](../../05-rpm-mock/builders/outillage-fichiers.txt), ligne 14 |

- Côté deb, la base est reconstruite, et l'image amont n'est qu'une amorce.
- Côté rpm, il y a **deux** images amont. La seconde n'est pas qu'une amorce : elle est la base du bootstrap, déclarée dans la provenance (`BASE_ARTIFACT_INPUTS`).
- Le « à mesurer » du doc 04 (ligne 223) est donc mesuré pour debian-13. Pour rocky-9, il ne l'est qu'en partie, puisque le bootstrap repose sur l'image amont. Le doc 04 n'est pas réécrit ici.

## Ce que J1 et J2 apportent

- **J1** : aucune signature trouvée par `cosign tree` sur les cinq images relevées ([j1-predictions.md](j1-predictions.md)). Toute image neuve demande donc un verdict au doc 04, comme les images Rocky et Debian (doc 04, lignes 194 et 195).
- **J2** : les index des sources des quatre cibles sont signés par les clés relevées ([j2-predictions.md](j2-predictions.md)). Une base reconstruite déplace la confiance vers ces clés, qui deviennent des entrées fixées par sha256.
  - Limite : AlmaLinux et CentOS Stream n'ont qu'une source pour leur clé.
  - Limite : Ubuntu n'est ancré que par le trousseau de l'hôte.

## Options

### A. Base reconstruite, amorce native par cible (modèle des 05 et 06)

- Chaque cible reçoit sa propre amorce : `debian:bookworm`, `ubuntu:noble`, une image d'AlmaLinux 9 et une image de CentOS Stream 10, chacune épinglée par digest.
- Appliquée à la lettre du modèle de la 05, l'image rpm de chaque cible sert aussi de base au bootstrap de mock.
- **Quatre images neuves**, toutes sans signature trouvée : quatre verdicts au doc 04 avant usage.
- **AlmaLinux** : l'amorce d'alma-9 ramène l'image que le propriétaire a écartée de J2. Ce serait un autre usage, plus tard, sous accord nommé de téléchargement. Rien n'est demandé ici.
- CentOS Stream : l'amont de l'image n'a pas été trouvé par J1 (P4).

### B. Base reconstruite, avec les amorces déjà en service

- Rocky 9.8 (`ed654c69…`) installe les racines d'AlmaLinux 9 et de CentOS Stream 10 ; `debian:trixie` (`7378260c…`) installe celles de bookworm et de noble.
- **Aucune image neuve** comme amorce. Les verdicts du point 2 ne porteraient plus que sur les distributions et leurs dépôts.
- **Non mesuré** :
  - dnf 4 et rpm 4.16 d'el9 qui installent une racine el10 ;
  - le bootstrap de mock pour AlmaLinux et CentOS Stream sans image amont de la cible ;
  - mmdebstrap de trixie pour noble, avec le trousseau d'Ubuntu en entrée fixée.
- Si l'amorçage croisé échoue pour une cible, elle retombe en A ou en C.

### C. Image épinglée comme base, sans reconstruction

- L'image amont de chaque cible, épinglée par digest, sert directement de base à l'image de build.
- C'est le plan admis par le doc 04 pour l'image Debian (« Épingler par digest après revue », ligne 195), mais **la 06 l'a écarté** par D4 (a).
- **Quatre images neuves**, toutes sans signature trouvée ; leur contenu entre tel quel dans le build.
- Plus simple, et plus léger dans Zot côté rpm (environ 0,07 Go par image, [p1-place-sc-stockage.md](p1-place-sc-stockage.md)).

## Ce qui vaut pour toutes les options

- **Effort** : la 05 a pris 49,66 h de commits pour une seule cible ([README de la 05](../../05-rpm-mock/README.md), ligne 592), soit environ 1,24 pw sur une base de 40 h. La 06 a pris au moins 0,86 pw (0,70 pw au 14/11 plus 6 h 34 min de commits jusqu'au 19/11, borne basse ; [README de la 06](../../06-deb-sbuild/README.md), ligne 2140). Ces deux chiffres comprennent la mise au point du modèle. La 16 est estimée à 4 pw, et la règle des 2× tombe à 8 pw. **Aucune projection par option n'est faite.**
- **Ancres** : les clés de J2, fixées par sha256, avec leurs limites.
- **Portée de la réponse** : le choix ne vaut que la préparation à sec. Il ne vaut ni téléchargement d'image, ni installation, ni pod, ni écriture dans Zot, ni verdict au doc 04.

## Recommandation

**A** (Recommandé), relue par le conseiller avant l'écriture :
- elle suit D4 (a) de la 06 et la transposition de M1b de la 05 ;
- les images n'ont pas de signature trouvée, alors que J2 a vérifié les dépôts signés ;
- B dépend d'un amorçage croisé qui n'est pas mesuré ;
- C s'écarte de D4 (a).

## Réponse du propriétaire

« A, amorce native (Reco.) », verbatim, reçue à 2026-12-04T23:04:39Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde), sur la question « Brique 16 : quelle base pour les images de build des quatre cibles ? (Préparation à sec seulement : ni téléchargement, ni verdict au doc 04 ; détail dans q-base-options.md.) ».

Elle retient A pour la préparation à sec. Elle ne vaut ni téléchargement d'image, ni verdict au doc 04, ni installation, ni pod, ni écriture dans Zot. Suites, chacune sous sa propre question : verdicts des quatre images et des distributions au doc 04 (point 2), puis le relevé des digests des amorces.
