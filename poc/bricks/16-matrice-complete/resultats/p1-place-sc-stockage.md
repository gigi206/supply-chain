# Brique 16, point 1 : place sur `sc-stockage`, lue dans les résultats archivés

Écrit le 04/12/2026, à partir de 22:30:54Z. **Lecture locale seulement** : résultats archivés des briques 05, 06, 07a, 14 et 15, et cache de J1. Aucune requête externe, aucune lecture par ssh, aucune lecture du vrai Zot. Relecture du conseiller faite avant l'écriture.

C'est un **ordre de grandeur lu, non mesuré**. Il extrapole deux cibles construites (Rocky 9 et Debian 13, sample-app) vers quatre cibles qui n'ont jamais été construites. Il ne conclut pas que la matrice « tient » : le README ne fixe aucun seuil au point 1, et la session n'en propose pas.

Ce constat porte sur le disque de `sc-stockage` seulement. La mémoire de l'hôte et `sc-build` sont lus à part ([constat](p1-sc-build-memoire.md)) ; le « 11 Go disponibles » écrit ici d'abord était la colonne libre de `free -g`, en Gio (14 Gio disponibles).

## Place libre de référence

**8 853 774 336 octets (8,85 Go)**, relevés sur `/` de `sc-stockage` après le retrait de la 15 ([j7r, F9](../../15-archive-worm/resultats/j7r-predictions.md)).

- `df -h` affiche « 8.3G » : ce sont des Gio. Le « 8,3 Go » de la ligne 370 du README de la 15 mélangeait les unités ; il est corrigé dans ce même commit.
- Zot, Forgejo, `/var/lib/rancher` et les images décompressées partagent ce disque.
- Zot tourne avec `gc: true` et `dedupe: true` ([`zot.json`](../../08-trust-plane/stockage/zot.json)) : seuls les blobs distincts comptent.

## Ce que pèse une cible déjà construite

Chaque chiffre est rangé selon sa nature : dans Zot, hors Zot, ou nature non établie.

| Pièce | Chiffre lu | Nature | Source |
|---|---|---|---|
| Fermeture rpm (Rocky 9, M4b) | 317 955 662 octets, 230 couches | **dans Zot** (somme des couches du manifeste) | [`m4b-rpm-zot-apres.log`](../../05-rpm-mock/resultats/m4b-rpm-zot-apres.log) |
| Fermeture deb (Debian 13, `bb7599a2`) | 216 Mio, 167 couches | dans Zot, chiffre **lu dans une prédiction** (T3), origine non relue | [`s6b-rejeu-predictions.md`](../../06-deb-sbuild/resultats/s6b-rejeu-predictions.md), ligne 61 ; couches : [`s4b-predictions.md`](../../06-deb-sbuild/resultats/s4b-predictions.md), ligne 108 |
| Image de build deb (`sbuild-debian13@749d746c`) | 740 Mo publiés | **dans Zot** : couches non compressées (diff_ids égaux aux digests) | README de la 06, ligne 983 ; [`s4a-comparaison.log`](../../06-deb-sbuild/resultats/s4a-comparaison.log), ligne 4 |
| Image de build rpm (mock) | **non trouvée** | — | — |
| Image de base CentOS Stream 10 (amd64) | 67 185 386 octets, une couche compressée | taille du manifeste, non encore dans Zot | cache de J1 (`amd64.json`, empreinte égale au digest amd64 `7425e78c…` du [journal](j1-images.log)) |
| Images de base Debian 12, Ubuntu 24.04, AlmaLinux 9 | **non relevées** (le fichier du cache est écrasé à chaque image) | — | — |

**Hors Zot, à ne pas additionner** : le chroot de 509 Mo et l'arbre de 462 194 425 octets de la 05 (avec une couche de bootstrap non compressée de 242 Mo) sont des tailles sur disque pendant le build. La fermeture deb de 194 Mo (162 .deb) est la somme des paquets sur l'hôte. Ces deux tailles ne mesurent pas ce que Zot stocke.

Les signatures, attestations et artefacts finaux sont petits et ne sont pas comptés.

## Fourchette pour les quatre cibles

Deux cibles deb (Debian 12, Ubuntu 24.04) et deux cibles rpm (AlmaLinux 9, CentOS Stream 10), en supposant que chacune pèse comme son modèle :

- **deb**, d'après la 06 : environ 0,74 Go d'image de build et 0,23 Go de fermeture, soit environ **0,97 Go par cible**. L'image de base n'est pas comptée, car la 06 construit sa racine par mmdebstrap.
- **rpm**, d'après la 05 : 0,32 Go de fermeture et environ 0,07 Go d'image de base, si elle pèse comme celle de Stream 10. Cela donne environ **0,39 Go par cible, plus une image de build de taille non trouvée**.
- **Ensemble** : **au moins 2,7 Go, plus deux images de build rpm**. Dédupliquer ne réduit presque rien d'une distribution à l'autre.

**Ce chiffre dépend d'un choix pas encore posé** : image de base épinglée, ou base reconstruite depuis les dépôts signés (doc 04, ligne 223).

- La seule base reconstruite qui ait été mesurée est la racine faite par mmdebstrap dans l'image de build deb, comptée dans les 740 Mo.
- Une base rpm reconstruite pèserait comme une racine de build, pas comme une couche de 67 Mo. Ce poids n'est pas mesuré.

## Ce que les 8,85 Go ne disent pas

- **Base grype** : Zot garde 11 étiquettes de `vulndb/grype` (`mostRecentlyPushedCount: 11`), d'environ 200 Mo chacune ([07a, ligne 110](../../07a-sbom-grype/README.md)), soit un palier d'environ 2,2 Go.
  - Zot a été vidé par le rejeu de zéro du 01/12. Le nombre de bases présentes depuis n'est relu dans aucun journal archivé, car les relevés `e1-releve-zot*` de la 20 sont antérieurs au rejeu.
  - Il peut donc rester jusqu'à environ 200 Mo par jour à venir, jusqu'au palier. Ce n'est pas mesuré.
- **Autres occupants** : les scans (`builds/scan/**`, gardés 14 jours) et Forgejo.
- **Coût des itérations** : c'est la seule mesure du rythme réel. La place libre est passée :
  - de 16,85 Go au rejeu du 01/12 ([README de la 14](../../14-snapshots-distro/README.md), ligne 106) ;
  - à 14 440 931 328 octets avant K3 de la 15, le 04/12 ([k3, X5](../../15-archive-worm/resultats/k3-predictions.md)) ;
  - soit environ 2,4 Go en trois jours, pour les briques 14, 11 et 17 et les bases grype de ces jours-là.

  La 05 avait déjà demandé de passer le disque de 20 à 30 Go, le 20/11.

## Place récupérable connue (chiffres seulement, aucun geste proposé)

- **Images de Rook et de Ceph décompressées**, laissées par la 15 : environ 4,46 Go. Les purger demande sudo sur la VM.
- **Dépôts `amont/` dans Zot** : 1,11 Go, que le ramasse-miettes libérerait si les dépôts étaient retirés (non mesuré).

## Lecture

- La borne basse des artefacts (au moins 2,7 Go) ne dépasse pas les 8,85 Go libres.
- Restent inconnus : les deux images de build rpm, le reste de la base grype, et le coût des itérations, qui a pris environ 2,4 Go en trois jours sur la dernière période.
- La marge n'est donc pas établie. Aucune question n'est posée sur ce seul constat.
