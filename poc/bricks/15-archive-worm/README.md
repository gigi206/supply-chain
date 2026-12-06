# Brique 15 : archive WORM (cadrage à sec, ouverte le 04/12/2026)

Seuil (README racine, ligne 135) : « Suppression refusée ; ADR 0006 ». Estimation : 2 pw (règle des 2× : 4 pw).

## Ouverture

Ouverte le 04/12/2026 sur « Brique 15 (Recommandé) », verbatim. C'est la réponse du propriétaire, à 2026-12-04T14:54:03Z (heure du message dans le journal de la session, tronquée à la seconde), à la question « Quelle brique de 2c ouvre-t-on ensuite, en cadrage à sec seulement (pas de téléchargement, ni de cluster, ni de VM) ? ». Choix proposés : 15 (recommandée, relue par le conseiller) et 16. La 13b est restée hors des choix : elle est en attente sur la parole du propriétaire.

Cette réponse choisit la brique et un **cadrage à sec**, rien de plus. Elle ne vaut :

- ni téléchargement, ni requête externe ;
- ni installation ;
- ni VM, ni action sur une VM ;
- ni pod, ni Job dans le cluster ;
- ni signature ;
- ni écriture dans le vrai Zot ;
- ni mise en service.

Elle ne tranche aucun des points ouverts plus bas.

Le temps passé est relevé dans [`chrono.tsv`](resultats/chrono.tsv), pour que la règle des 2× puisse être jugée.

## Le seuil à la lettre, face à l'existant (lu, non mesuré ici)

| Seuil | État lu sur cette branche | Source |
|---|---|---|
| Archive WORM (nom de la brique) | **Absente du dépôt, sur cette branche.** Aucun dossier, aucune ligne dans `mise.toml`, aucun script ni configuration de stockage objet (recherche de `ceph`, `rgw`, `seaweed`, `minio`, `garage`, `object lock`, `bucket` et `s3` dans `mise.toml`, `poc` et `tools`, le 04/12 : rien hors des noms de jalons S3 et de journaux sans rapport). Loki écrit sur disque (`object_store: filesystem`, [`loki.yaml`](../19b-journalisation/config/loki.yaml), lignes 52 à 65), Zot aussi (`rootDirectory` `/var/lib/zot`, [`zot.json`](../08-trust-plane/stockage/zot.json), ligne 4). Les VM ne sont pas relues (accord requis). Le doc 02 la dessine en aval de Zot (« ZOT --> WORM »), dans la zone Stockage. Le stockage en place est celui de l'ADR 0001 : Forgejo et Zot en services systemd sur `sc-stockage` | [doc 02](../../../docs/02-architecture.md), lignes 41 et 80 ; [ADR 0001](../../../docs/adr/0001-runtime-isolation.md), ligne 125 ; [`mise.toml`](../../../mise.toml) |
| « Suppression refusée » | **Non mesuré, et non défini.** Ni l'auteur de la suppression refusée (compte d'écriture, administrateur du stockage, root de l'hôte), ni l'objet (effacement, écrasement, rétention raccourcie), ni la durée ne sont écrits. Le doc 00 note que le mode governance d'Object Lock « peut être contourné », d'où le mode compliance | README racine, ligne 135 ; [doc 00](../../../docs/00-etude-existant.md), ligne 244 |
| Durée | **10 ans** pour les artefacts, les attestations, les sources GPL et les bases de vulnérabilités datées. Le test de restauration est renvoyé à la brique 12 (phase 4) | [docs/01](../../../docs/01-exigences.md), ligne 104 ; README racine, ligne 139 |
| ADR 0006 | **À rédiger.** Question posée : « Ceph hors cluster ou S3 Object Lock compliance », décision attendue en fin de 2c | [index des ADR](../../../docs/adr/README.md), ligne 11 ; [doc 02](../../../docs/02-architecture.md), ligne 244 |

## Candidats (lus au doc 00 et au doc 04, relevé du 28/10/2026)

| Candidat | Verdict au doc 04 | Lu au doc 00 |
|---|---|---|
| **Ceph** (`ceph/ceph`), hors du cluster de build | **« À surveiller (Scorecard < 6) »** : 4,6 (doc 04, lignes 63 et 134) | « lourd » ; option de l'ADR 0006 (ligne 244) |
| **S3 Object Lock, mode compliance, hors site** | Pas d'entrée : aucun fournisseur nommé | Option de l'ADR 0006 (ligne 244) |
| SeaweedFS | « À surveiller, hors chemin critique » (ligne 135) | Bus factor ~1 et failles Critical ; « repli léger » (ligne 245) |
| Garage | Pas d'entrée | Écarté : sans Object Lock (ligne 245) |
| MinIO | **« Risqué → interdit »**, archivé (ligne 153) | Archivé le 25/04/2026 (ligne 245) |

Le relevé date du 28/10. Le doc 04 demande de le régénérer chaque trimestre. Un candidat sans entrée au doc 04 ne peut pas servir avant un verdict du propriétaire. *Non lu dans le dépôt, non vérifié* : la session connaît d'autres passerelles S3 qui annoncent Object Lock (versitygw, RustFS) ; elles n'ont pas d'entrée au doc 04. *Correctif du 2026/12/04 (2026-12-04T16:19:55Z)* : elles **ont été lues** le 26/11/2026 par le relevé B9 du banc Nix, sur la branche `claude/nix-flake-s3-cache-b7dd5c` (`poc/benchmarks/nix/resultats/b9-etude-s3-worm.md`, lu par `git show`, sans réseau). Ce relevé lisait aussi : SeaweedFS **écarté pour un WORM** (57 avis en 12 mois, dont deux contournements d'Object Lock) ; versitygw candidat léger (rétention par défaut sûre seulement depuis v1.9.0, versionnement « expérimental » sur POSIX) ; RustFS « à lire plus avant » ; **Ceph RGW par Rook** candidat lourd : « Rook n'expose pas Object Lock » (le verrou se pose par l'API S3), Rook demande des disques bruts, son exemple d'object store veut 3 OSD sur 3 nœuds, et « Ceph hors cluster » de l'ADR 0006 « n'est pas Rook ». Rook est « Sain » au doc 04 (Scorecard 8,8). **Sur cette branche, rien n'installe Rook** : il n'apparaît qu'au doc 04 et dans `tools/health/projects.tsv` ; l'état du cluster n'est pas relu.

## Ce que d'autres documents renvoient à la 15 (listé, non adopté)

- **docs/01** ([exigences](../../../docs/01-exigences.md)) :
  - ligne 11 (B2) : « Copie en archive WORM (2c) » de chaque artefact de Zot et de ses referrers (provenance, SBOM, VEX, licences, VSA) ;
  - lignes 60 et 64 (menaces C et G) : `git bundle` en WORM ; WORM contre un registre ou un dépôt altéré ;
  - ligne 104 (conservation) : 10 ans, voir le seuil.
- **doc 02** ([architecture](../../../docs/02-architecture.md), ligne 171) : `sources/<projet>`, `git bundle` horodatés, « copie WORM en 2c ».
- **Brique 01** ([README](../01-forgejo-sync/README.md)) :
  - ligne 57 : bundles et rapports doivent être archivés ensemble, car c'est le rapport qui fait foi pour l'état des refs ;
  - ligne 93 : « [Ouvert] Signature des rapports et des bundles, puis archivage WORM (briques 09 et 15) ». Reste B de la 01 dans [docs/03](../../../docs/03-validation-briques.md), ligne 98.

## Points qu'aucun document ne fixe

Ces points sont ouverts. Aucun n'est tranché ici, et la session n'y propose aucun seuil.

1. **« Suppression refusée », à qui.** *Tranché le 04/12/2026 (« Borne de la 10 (Recommandé) », voir les décisions) : compte d'écriture et administrateur de l'archive par son API S3 ; root hors du PoC.* Au compte qui écrit l'archive seulement, ou aussi à l'administrateur du stockage. Sur le laptop, le propriétaire est root de l'hôte et des VM. Qu'un stockage local résiste ou non à root n'est pas lu ici : à relever en J1 (point 2). La brique 10 a accepté un domaine « séparé techniquement, pas organisationnellement » (D1 (b), [docs/03](../../../docs/03-validation-briques.md), ligne 28) ; il reste à dire si la 15 vise la même borne.
2. **Où.** *Tranché le 04/12/2026 (« Local (Recommandé) », voir les décisions) : sur le laptop, emplacement ouvert, d'abord un essai ; hors site en option de production dans l'ADR 0006.* « Hors du cluster de build » (Ceph) ou « hors site » (S3). *Lu sur l'hôte le 04/12 (2026-12-04T15:30:50Z, `free -g` et `df -h`, sans `virsh`) : 61 Gio de mémoire, 14 disponibles ; 44 Go libres sur `/`, 92 Go sur `/home` ; 16 processeurs. Les VM de l'ADR 0001 (ligne 120) en réservent 28 Gio pour le cluster et 6 pour `sc-replay`. Ceph documente 4 Gio par OSD par défaut, et une mémoire totale au-delà du double (complément de J1, Q3).* Le hors site suppose un fournisseur, un compte et des requêtes publiques : chacun est une décision du propriétaire. Le local suppose des ressources : Ceph est « lourd », et le laptop porte déjà les trois VM du cluster.
3. **Le candidat**, et son verdict au doc 04 (voir les candidats). *Tranché le 04/12/2026 (« Ceph (Recommandé) », voir les décisions) : Ceph pour l'essai local ; premier jalon, une lecture sur accord nommé.* Un candidat neuf passe d'abord par un relevé et un verdict. *Lu en local le 04/12 (2026-12-04T15:38:31Z, sans réseau, sur le cache de J1)* :
   - critères du doc 04 (§1) face à J1 : les deux candidats sont sous Scorecard 6 (Ceph 4,7 ; SeaweedFS sans score) ; signatures non lues pour Ceph, absentes pour SeaweedFS ; SECURITY.md chez les deux ; chez SeaweedFS, 2 comptes de fusion, le premier à 99 sur 100 (bus factor). Aucun critère écrit que Ceph manque et que SeaweedFS tienne ;
   - Ceph, pages d'installation trouvées par chemin à `v21.2.0` (`doc/cephadm/install.rst`, `doc/install/manual-deployment.rst`, `doc/install/containers.rst`, etc.) : **contenu non lu**, déploiement sur un seul hôte non lu ;
   - SeaweedFS 4.56 : l'API GitHub donne un `digest` sha256 pour chacune des 87 pièces. *Lecture de la session* : cette empreinte est calculée par GitHub au dépôt de la pièce ; elle ne remplace pas une signature de l'éditeur.
4. **Ce qui est archivé.** Artefacts et referrers de Zot, bundles et rapports de la 01, bases de vulnérabilités datées, sources GPL. Et sous quelle forme : copie OCI (`oras cp -r`) ou objets.
5. **Durée de rétention du PoC.** Les 10 ans de docs/01 ne se mesurent pas. Qu'une rétention compliance ne puisse pas être raccourcie n'est pas lu ici : à relever en J1 (point 2). La durée choisie fixerait alors ce qui reste indestructible sur la machine.
6. **Chemin critique.** Si la copie WORM devient une condition de release, le candidat passe sur le chemin critique : c'est un changement de verdict, donc une décision du propriétaire.
7. **Audit dans Grafana.** Les écritures et les refus de l'archive doivent être consultables dans Grafana (exigence du propriétaire). *Fait pour J6 le 04/12/2026, avec réserve : voir « J7, audit fait » (collecte des pods de `sc-stockage` posée puis retirée).*
8. **ADR 0006.** Sa rédaction revient à la 15 ; la restauration reste à la brique 12, sauf décision contraire. *Rédigé et accepté le 04/12/2026 (« Accepter l'ADR 0006 », 21:42:41Z).*

**La porte reste hors de cette brique.**

## Accords nommés que la suite demandera

Chaque étape fera l'objet d'une question à part :

- requêtes externes (relevés, lectures aux tags) ;
- téléchargement du candidat retenu et de ses dépendances ;
- toute installation, toute VM nouvelle, toute action sur une VM ;
- un compte chez un fournisseur, si le hors site est retenu ;
- pods et Jobs dans le cluster ;
- signature avec une clé du PoC ;
- écriture dans le vrai Zot ou dans l'archive ;
- mise en service.

## J1 proposé (non lancé) : relevé à distance, en lecture seule

Rien n'est installé ni exécuté depuis l'extérieur. Seuls des textes sont lus.

1. **Santé** de Ceph et de SeaweedFS, à rafraîchir, et des candidats sans entrée que le propriétaire voudra voir relever : `tools/health/scorecard.sh` (`api.securityscorecards.dev`) et `gh api` (releases, dernier commit, SECURITY.md, signatures ou attestations de release).
2. **Object Lock en mode compliance**, lu dans la documentation aux tags : pris en charge ou non, ce qui le contourne (root, compte d'administration), et comment un refus est journalisé.
3. **Forme de distribution** : paquets, images, sommes, signatures ; ressources minimales documentées.

Hôtes : `api.securityscorecards.dev` et `api.github.com`, et ceux d'un candidat hébergé hors de GitHub, à nommer dans la question de J1. Les points 1 à 8 restent ouverts. Ils se tranchent après J1, avec le propriétaire.

## J1 fait en partie (04/12/2026)

Accord : « Lance J1 (Recommandé) », réponse du propriétaire à 2026-12-04T15:15:39Z, sur la question « Je lance J1, le relevé à distance de Ceph et SeaweedFS ? ». Seuls Ceph et SeaweedFS ont été relevés ; aucun candidat sans entrée au doc 04. Script [`j1-releve.sh`](j1-releve.sh) commité avant le passage (`732a9c8b`) ; passage de 15:16:58Z à 15:19:02Z, code 0 ; détail dans les [prédictions et résultats](resultats/j1-predictions.md) (P1 à P11 : 9 tenues, dont P5 sans valeur et P10 en partie ; P8 et P9 fausses). **Items 2 et 3 du J1 proposé faits en partie** : ce qui contourne COMPLIANCE (l'administrateur), la journalisation d'un refus, les ressources minimales et la forme de distribution de Ceph ne sont pas lus ; un complément est prévu (même hôtes, mêmes dépôts).

- **Ceph** : Scorecard 4,7 ; aucune release GitHub, 280 étiquettes de version, dont trois aux commits d'octobre 2026 ; 183 comptes humains en 90 jours, 23 comptes de fusion ; SECURITY.md présent, 7 avis en un an. La documentation de RGW, à `v22.0.0`, décrit Object Lock avec les modes GOVERNANCE et COMPLIANCE. **Ce que peut l'administrateur face à COMPLIANCE n'est pas lu** (P5 sans valeur).
- **SeaweedFS** : Scorecard « n/d » ; 4.56 du 30/11, 51 releases en un an, sommes MD5 seulement, sans signature ; le compte le plus actif porte 73 % des commits humains en 90 jours, **2 comptes de fusion, le premier à 99 sur 100** ; **57 avis publiés en un an**. Son code, à 4.56, définit l'erreur « object is under COMPLIANCE mode retention and cannot be deleted or modified » (ligne 32 de `s3api_object_retention.go`) ; le comportement réel n'est pas mesuré.
- Comptes de santé contrôlés sur le cache local, sans réseau : chez Ceph, 87 commits sans compte GitHub lié forment un seul « compte » (compté dans les 183), jamais en tête ; chez SeaweedFS, aucun, et 217 commits de robots sont exclus ; le premier fusionneur n'est pas le premier commiteur, et son identifiant ne contient pas « bot ». *Constat* : les relevés de la 11 et de la 13b emploient la même fonction ; rien n'y est corrigé.
- **Complément** (même accord, mêmes hôtes, mêmes dépôts ; écart annoncé ; prédictions `3b75f36d`, étape `4b535cd1`, passage de 15:23:21Z à 15:23:34Z, code 0 ; Q1 à Q7) : Ceph `v21.2.0`, dernière `vX.2.Z`, documente toujours COMPLIANCE ; **le manuel de `radosgw-admin` décrit `object rm` et `bucket rm --purge-objects` sans citer Object Lock dans les lignes montrées** ; recommandations matérielles : 4 GiB par OSD par défaut, mémoire totale au-delà du double ; journal des opérations de RGW non trouvé. SeaweedFS : **`s3.bucket.delete` de `weed shell` vérifie les objets verrouillés** ; 42 commandes de l'outil non lues ; refus d'un contournement de GOVERNANCE journalisé en `glog.V(2)`, refus COMPLIANCE non vu dans les lignes montrées. Ce que peut l'administrateur face à COMPLIANCE reste à mesurer par un essai.
- Les verdicts du doc 04 ne changent pas. Les points 1 à 8 restent ouverts.

## J2 fait (04/12/2026) : Ceph à `v21.2.0`, lu par `api.github.com`

Accord : « Lance J2 (Recommandé) », réponse du propriétaire à 2026-12-04T15:51:22Z. Script [`j2-releve.sh`](j2-releve.sh) commité avant le passage (`0f929b1d`) ; passage de 15:52:19Z à 15:53:05Z, code 0 ; détail dans les [prédictions et résultats](resultats/j2-predictions.md) (R1 à R8 : 6 tenues, dont R2 pour le registre et R6 pour un fichier ; R5 et R8 en partie).

- **Un seul hôte**, d'après la documentation : `--single-host-defaults` au bootstrap de cephadm (fixe `osd_pool_default_size = 2`, `osd_crush_chooseleaf_type = 0`, `mgr_standby_modules = False` ; « generally not suitable for production ») ; prérequis : Python 3, systemd, Podman ou Docker, Chrony ou `ntpd`, LVM2.
- **Distribution**, d'après la documentation : images sur Quay (étiquettes `vRELNUM`, `vRELNUM.2` « latest stable », `vRELNUM.Y.Z`, `vRELNUM.Y.Z-YYYYMMDD`), paquets vérifiés par la clé OpenPGP `release.asc` de `download.ceph.com`, dépôt deb choisi par le nom de code de la distribution (`lsb_release -sc`, aucune liste de distributions dans la page) ; aucune signature d'image documentée. Rien de cela n'est vérifié. Hôtes cités relevés, non joints.
- **Administrateur face à COMPLIANCE** : le manuel de `radosgw-admin`, relu en entier, ne cite ni Object Lock ni rétention ; dans `radosgw-admin.cc`, `object rm` et `bucket rm` appellent des fonctions de suppression, sans aucune ligne sur la rétention dans ce fichier. *Constat* : `object rm` passe `yes_i_really_mean_it` à la fonction de suppression (ligne 8813 du source, `j2-admin.log`) : une garde existe, sa nature n'est pas lue. Les fonctions appelées ne sont pas lues : **seul l'essai tranche**.
- **Journal des opérations de RGW** : options documentées (`rgw_enable_ops_log` et trois autres), contenu par requête non décrit.
- **Version à épingler, non tranchée** : les versions nommées sont en `X.2.Z`, et la page des images nomme `vRELNUM.2` « latest stable ». À `v21.2.0`, `releases.yml` ne contient aucune version 21 et s'arrête à Tentacle 20.2.1, alors que l'étiquette `v20.2.5` existe : **la liste est en retard à cette étiquette, son silence ne dit rien du statut de 21.2.0**.
- *Relu en local après le passage* (2026-12-04T15:56:46Z, fichiers gardés par J2, sans réseau ; écart déclaré, comme la relecture locale de `releases.yml`) : section « Single Host » de `install.rst` (lignes 423 à 437), `containers.rst` en entier, lignes de distribution de `get-packages.rst`. Autre ligne vue : cephadm active par défaut `osd_memory_target_autotune`, à 0,7 de la mémoire de l'hôte (`install.rst`, ligne 385).

## J3 fait (04/12/2026) : distribution réelle de Ceph

Accord : « Lance J3 (Recommandé) », réponse du propriétaire à 2026-12-04T16:00:57Z. Script [`j3-releve.sh`](j3-releve.sh) commité avant le passage (`2810f70e`) ; passage de 16:02:22Z à 16:02:50Z, code 0 ; listes et manifestes seulement, aucune image, aucun paquet, aucune clé téléchargés ; détail dans les [prédictions et résultats](resultats/j3-predictions.md) (S1 à S8 : 7 tenues, dont S3 par la liste des étiquettes et S7 pour deux corps de fonction ; S5 fausse pour Tentacle et tenue pour 21.2.0).

- **Écart, défaut du script** : la vérification de l'objet de signature cosign a échoué à cause de l'avertissement de `cosign triangulate`, déprécié ; ses lignes « absent » ne valent rien. Remplacée par une relecture locale de la liste des 424 étiquettes (aucun objet cosign) ; referrers OCI mesurés : 0.
- **Images** (`quay.io/ceph/ceph`) : `v20.2.5` = `v20.2` (`sha256:4337ac8a…`), `v21.2.0` = `v21.2` (`sha256:c9e6ed4a…`), index amd64 et arm64 ; **aucune signature trouvée**. `v21.2` désigne, d'après la documentation, la dernière stable de la série : 21.2.0 est publiée comme stable.
- **Paquets** (`download.ceph.com`) : pour Debian 13 (`trixie`, celle des VM), parmi les dossiers lus, seul `debian-21.2.0` en a ; Tentacle (`debian-tentacle`, `debian-20.2.5`) s'arrête à `bookworm`, `jammy`, `noble`. Dépôt `trixie` de 21.2.0 avec `Release.gpg` et `InRelease` (contenu et signature non vérifiés). `rpm-tentacle` : `el9` et `el10`.
- **Administrateur face à COMPLIANCE** : aux deux étiquettes, les corps de `rgw_remove_object` et de `RGWBucketAdminOp::remove_bucket` ne citent ni rétention ni Object Lock ; les fonctions qu'ils appellent ne sont pas lues : **seul l'essai tranche**.
- **Mémoire et disque**, d'après la documentation (relu en local, écart déclaré) : `ceph-osd` 4 Go ou plus (2 à 4 Go « will be slow »), `ceph-mon` 5 Go ou plus (corrige « 5 Go en production ») et 100 Go de stockage ; OSD de 1 Tio recommandé, inefficace sous 100 Gio ; un bac à sable d'un OSD sur un laptop « will get by with fewer resources », sans chiffre. Hôte : 14 Gio disponibles, **44 Go libres sur `/`, où sont les disques des VM** (92 Go sur `/home`). Les chiffres documentés du disque dépassent ce qui est libre.
- « 21.2.0 stable » est une lecture (alias `v21.2`, tableau de la documentation ; `debian-umbrella` de même date que `debian-21.2.0`). Paquets Debian 13 : seulement pour 21.2.0 **parmi les dossiers lus**. Podman, exigé par cephadm, est « À surveiller, chemin critique » au doc 04.

## Essai Ceph par cephadm dans une VM, préparé à sec (proposé, rien de lancé ; suspendu le 04/12/2026, **abandonné** le 04/12/2026 pour Rook, voir les décisions)

*Suspendu* : les deux messages du propriétaire sur Rook et sur une seule VM (voir les décisions) rouvrent l'emplacement ; J4 n'est pas lancé.

Écrit le 04/12/2026, après la réponse sur l'emplacement (2026-12-04T16:12:03Z). Rien n'est créé, téléchargé ni installé. Chaque jalon ci-dessous demandera son accord nommé ; aucun n'est accordé.

**Bac à sable proposé** (sous les chiffres de disque documentés, sur la parole du propriétaire) : une VM `sc-worm`, sur le modèle de `sc-replay` ([`replay.sh`](../10-independent-replay/replay.sh), jalon R2 : image Debian 13 vérifiée par sha512, pool et réseau NAT propres, clés SSH propres, trois VM du PoC non touchées). Tailles proposées par la session (la remarque du propriétaire ne portait que sur le disque) : 4 vCPU, **8 Gio** de mémoire (OSD à 2 à 4 Go « may function but will be slow », moniteur à 5 Go et plus : la VM sera sous le total documenté), disque système de 20 Go et **deux disques d'OSD de 10 Go**, en qcow2 creux dans un pool sur `/` (44 Go libres). Deux OSD, parce que `--single-host-defaults` fixe des pools à 2 copies : un seul OSD laisserait cette inconnue ouverte pour un coût nul.

**Forme retenue par la session, avec sa réserve** : `cephadm` depuis le paquet du dépôt signé, et l'image de Ceph épinglée par le digest lu sur le registre lui-même (J3), **sans signature à vérifier**. Pour 20.2.5, la page des paquets cite aussi un `cephadm` autonome (`get-packages.rst`, ligne 33) : sa vérification n'est pas lue. La clé `release.asc` vient du même hôte que le dépôt ; une seconde source de son empreinte est cherchée à J4.

**Jalons proposés**

| Jalon | Ce qu'il fait | Accords qu'il demandera |
|---|---|---|
| J4 | Sur l'hôte : téléchargement et vérification des entrées (clé `release.asc`, `InRelease` du dépôt `trixie`, paquet `cephadm` et ses empreintes dans `Packages` ; index de l'image épinglé par digest, sans signature à vérifier) dans `~/.cache/supply-chain-poc/15` | téléchargements nommés, hôtes `download.ceph.com` et `quay.io` |
| J5 | VM `sc-worm` : pool, réseau, image Debian 13 ; paquets Debian (Podman, LVM2, Chrony) par apt ; `cephadm` depuis le paquet vérifié ; bootstrap `--single-host-defaults` avec l'image par digest ; un OSD ; RGW | VM, ssh, installations dans la VM, sortie réseau de la VM |
| J6 | Essai du seuil (point 1) : compte d'écriture et compte d'administration S3 ; bucket avec Object Lock, objet sous rétention COMPLIANCE courte ; **témoin positif** : le même compte efface un objet non verrouillé (un refus vient alors du verrou, pas d'un droit manquant) ; effacement **par identifiant de version**, écrasement, rétention raccourcie et contournement de gouvernance, refusés à chacun ? Un DELETE sans identifiant de version sur un bucket versionné peut être accepté et poser un marqueur d'effacement sans rien détruire (*souvenir de la session* ; les pages `objectops` et `bucketops` gardées par J2, relues en local à 2026-12-04T16:16:10Z, n'en disent rien) : les deux issues seront prédites. Puis, hors de la borne, `radosgw-admin object rm` mesuré à titre d'information ; journal des opérations de RGW lu | essai, durée de rétention de l'essai |
| J7 | Audit dans Grafana (point 7) : journaux de RGW vers Loki ; puis retrait de la VM | écriture dans Loki, retrait |

**Choix ouverts avant J4** : la version (voir J3 : parmi les dossiers lus, 21.2.0 seule a des paquets `trixie` ; pour 20.2.5, Tentacle, l'image et un `cephadm` autonome non lu ; **21.2.0 proposée par défaut** dans la question de J4), la durée de rétention de l'essai (point 5), et la façon d'amener l'image dans la VM (tirage par la VM depuis `quay.io`, ou archive vérifiée sur l'hôte puis importée, comme Tetragon à la brique 17).

## Relevé Rook fait (04/12/2026)

Accord : « Relevé Rook (Recommandé) », réponse du propriétaire à 2026-12-04T16:33:09Z. Script [`jr-releve.sh`](jr-releve.sh) commité avant le passage (`507fab0f`) ; passage de 16:34:24Z à 16:37:00Z, code 0 ; `api.github.com` seul ; détail dans les [prédictions et résultats](resultats/jr-predictions.md) (V1 à V7 : 4 tenues, V4 en partie, V6 fausse et contradictoire, V7 non établie).

- **Santé** : Rook `v1.21.3` du 24/11/2026, 46 comptes humains en 90 jours (le plus actif à 32 %), 6 comptes de fusion, SECURITY.md ; signature des images non documentée.
- **Un seul nœud prévu par Rook** : `cluster-test.yaml` (1 moniteur, 1 gestionnaire, pools de taille 1) et `object-test.yaml` (une passerelle RGW). Pas de paquet Debian : images de Ceph et de l'opérateur seulement.
- **Ce qu'il demande au nœud** : un disque brut, une partition brute ou un volume LVM sans système de fichiers (donc un disque ajouté à une VM), le module RBD, udev, et des volumes `hostPath` (`/var/lib/rook`, `/run/udev`). Le niveau Pod Security n'est pas documenté ; *lecture de la session* : `hostPath` est refusé par `baseline`, donc une exemption dans le cluster durci.
- **Object Lock** : aucun champ dans les ressources de Rook ; le verrou se pose par l'API S3 de RGW, comme prévu pour J6.
- **Version de Ceph** : Rook 1.21 dit prendre en charge Squid et Tentacle (20.2.1 et plus) dans sa page de maintenance, mais Umbrella aussi dans un commentaire de `cluster.yaml` ; son exemple épingle `v20.2.4`. Sous Rook, l'épingle serait Tentacle 20.2.x par le digest relevé à J3 (`v20.2.5`), dans ce qu'il documente : la contradiction sur Umbrella ne joue plus.
- *Bornes* (après relecture du conseiller) : « pas de paquet Debian, images seulement » ne vaut que pour Ceph et l'opérateur (`docker.io/rook/ceph:v1.21.3`, `quay.io/ceph/ceph:v20` dans les exemples) ; les pilotes CSI et leurs images ne sont pas lus. Le module RBD est documenté comme requis, non relu sur le noyau des VM. Le retrait n'est pas gratuit : la page de démontage demande d'effacer `dataDirHostPath` et les disques sur chaque nœud (action sur une VM). `cluster-test.yaml` abaisse `osd_memory_target` à 1 Gio (ligne 79, « several test OSDs share one small node »). J6 (témoin positif, effacement par identifiant de version) reste le même.

**Côté cluster, lu dans le dépôt le 2026-12-04T16:41:06Z (état en service non relu)** :
- **Pod Security** : `restricted` par défaut, exemptions : l'espace `kube-system` et la classe `kata` seulement ([`pod-security.yaml`](../08b-rke2/config/pod-security.yaml)). Un espace de Rook demanderait une étiquette `privileged` (ou de tourner dans `kube-system`, comme Tetragon à la 17).
- **Kyverno** ([`durcissement.yaml`](../08c-durcissement/politiques/kyverno/durcissement.yaml)) : `limites-obligatoires` (limites sur chaque pod) et **`images-zot-par-digest`** (toute image tirée de Zot par digest) s'appliquent à tout espace hors `kube-system`, `kube-public`, `kube-node-lease`, `kyverno` et `local-path-storage`. Rook dans le cluster demanderait donc soit **des copies des images dans le vrai Zot** (accord nommé), soit **une exclusion de ces politiques** (changement de politique du cluster).
- **Nœuds** : `sc-stockage` porte `zone=stockage` sans taint (doc 02 : l'archive est dans la zone Stockage), mais n'a que 6 Gi et sert Forgejo et Zot ; `sc-build` est la zone hostile (`zone-build`) ; `sc-confiance` est réservé aux espaces de confiance par `zone-confiance`, dont l'espace de Rook ne fait pas partie.

## K1 fait (04/12/2026) : lecture groupée

Accord : « Lance », réponse du propriétaire à 2026-12-04T17:24:58Z. Script [`k1-lecture.sh`](k1-lecture.sh) commité avant le passage (`819c12c4`) ; passage de 17:26:10Z à 17:26:20Z, code 0 ; rien d'écrit ; détail dans les [prédictions et résultats](resultats/k1-predictions.md) (L1 à L12 : 8 tenues, L3 et L7 fausses, L8 fausse en partie, L10 en partie).

- **Rook absent** du cluster.
- **`sc-stockage`** : 5,79 Gio allouables, 4,1 Gio disponibles (cache compris), seuls `cilium` et `coredns` (128 Mio) y tournent en pods ; **aucun disque brut** (un seul `vda` de 30 Go, 14 Go libres) ; module `rbd` présent, non chargé ; udev actif ; noyau `6.12.118` (les autres nœuds en `6.12.113`).
- **Rook demande bien des OSD privilégiés** (`osd/spec.go`, ligne 368) et des volumes `hostPath` (`/dev`, `/run/udev`, `/var/lib/rook`).
- **Exclusions lues** : les filtres de Kyverno écartent `kube-system` de toutes ses politiques, et Pod Security l'exempte. Rook dans `kube-system` : aucun changement de politique, mais il échappe aussi à `images-zot-par-digest` et `limites-obligatoires`. Rook dans `rook-ceph` : étiquette `privileged`, **exclusion de `pods-isolation`**, images dans Zot, limites.
- **Images** : `rook/ceph:v1.21.3` (`sha256:3956e9b9…`, 2 referrers OCI et 48 étiquettes d'objets cosign dans le dépôt : signatures possibles, non lues) et `ceph/ceph:v20.2.5` (`sha256:4337ac8a…`, sans signature trouvée) ; 1,11 Go de couches amd64 ensemble. `docker.io` passe par `auth.docker.io` et `registry-1.docker.io`.

### Espace de Rook : lectures locales et recommandation (2026-12-04T17:31:53Z, relue par le conseiller ; aucune décision)

**Lu dans le dépôt et les caches, sans réseau :**
- **Seul précédent d'exemption** : D9 de la 08b ([README](../08b-rke2/README.md), ligne 182 ; [`politique.sh`](../08-trust-plane/politique.sh), lignes 166 à 168) a sorti `local-path-storage` **de tous les webhooks de Kyverno**, parce que `pods-isolation` y refusait le pod auxiliaire à `hostPath`. Une exclusion plus étroite (un sélecteur `NotIn` sur `pods-isolation` seule) est possible techniquement, mais n'a pas de précédent : ce serait une modification de cette politique.
- `espaces-sans-politique` (Cilium) vise une liste d'espaces (`tekton-chains`, `tekton-pipelines`, `tekton-pipelines-resolvers`, `kyverno`, `local-path-storage`, `observabilite`) : un espace neuf n'y est pas (L10 précisée).
- **Placement** : `sc-confiance` n'a pas de taint, et `cluster-test.yaml` prend `useAllNodes` et `useAllDevices`. Sans réglage, des pods privilégiés avec `/dev` de l'hôte pourraient aller sur le nœud de confiance. Rook a des clés de placement (`all`, `mon`, `mgr`, `osd`, `prepareosd`, `cleanup`) et de ressources (`mon`, `osd`, `mgr`, `prepareosd`, `crashcollector`…) : l'essai épinglerait **tout** (opérateur compris) sur `zone=stockage`, un nœud et un disque nommés. Une exemption d'espace n'est pas liée à un nœud : la borne serait les manifestes et l'arrêt de K5 au premier écart.
- **Signature de Rook** : aucune étiquette d'objet cosign ne porte le digest de `v1.21.3` (`3956e9b9…`) ni celui du manifeste amd64 ; les 48 étiquettes `.sig` du dépôt visent d'autres digests ; les 2 referrers OCI de l'index ne sont pas lus (type, signataire) : à lire avant K3, la règle du propriétaire demandant de vérifier les signatures qui existent.
- **Place sur `sc-stockage`** : la copie dans Zot, les images décompressées et `/var/lib/rook` partagent les mêmes 14 Go libres que le vrai Zot et Forgejo ; la mémoire de l'essai serait plafonnée par des limites.
- Non lus : l'expression entière de `limites-obligatoires` (conteneurs d'initialisation compris ?), les trois politiques d'admission natives. *Lus depuis (fichiers du dépôt, pas les objets en service) : voir « K2 recadré ».*

**Recommandation : espace `rook-ceph`** plutôt que `kube-system`. Les manifestes de Rook restent tels quels ; le retrait est la suppression d'un espace (*trop court, corrigé dans « K2 recadré » : restent aussi les CRD, les rôles de cluster, les finaliseurs et `/var/lib/rook`*), comparée à l'état relevé par K1 ; `kube-system` porte Cilium et CoreDNS et y échapperait aussi à `images-zot-par-digest` et aux limites. **Son prix** : un changement de politique du cluster, l'étiquette `privileged` sur l'espace et son exclusion de `pods-isolation` (sélecteur sur cette seule politique, ou, comme D9, sortie de tous les webhooks), posé à K5 sous son propre accord et retiré à J7.
 2026-12-04T16:47:00Z, relue par le conseiller ; aucune décision)

**Rook dans le cluster existant maintenant ; une seule VM comme chantier à part, après la brique 15.**

- **Rook maintenant** : aucune VM de plus (`sc-worm` abandonnée), même essai J6. Empreinte compatible avec les règles en place : un espace étiqueté `privileged` (exception au test négatif 4 de docs/01, bornée à cet espace et retirée avec l'essai), limites posées dans la ressource du cluster (champ `resources`, `cluster.yaml`, ligne 253), **images copiées dans Zot par digest** plutôt qu'une exclusion d'`images-zot-par-digest`, un disque brut. *Relu en local* : un cluster object seul peut se passer de l'opérateur CSI (`ROOK_CREATE_CSI_OPERATOR_RESOURCES: "false"`, `operator.yaml`, lignes 91 à 94). Nœud à fixer après lecture de sa mémoire réelle : `sc-stockage` par défaut (zone Stockage), 6 Gi probablement juste ; seul repli : plus de mémoire pour elle. *Incomplète, voir la correction de l'essai par Rook : `pods-isolation` refuse aussi `hostPath`.*
- **Une seule VM ensuite** : gain réel, la mémoire mise en commun au lieu de trois parts fixes (non mesuré). Coût lu dans le dépôt : un nœud ne porte qu'une valeur de l'étiquette `zone`, donc 83 placements et les deux politiques de zone à réécrire, 126 scripts nommant les trois VM, un rejeu complet, les tests négatifs rejoués, un additif à l'ADR 0001.

## Essai par Rook dans le cluster, préparé à sec (proposé le 2026-12-04T16:48:41Z, rien de lancé)

Après « Rook (Recommandé) » (2026-12-04T16:47:57Z). Chaque jalon demandera son accord nommé ; aucun n'est accordé. L'essai J6 (témoin positif, effacement par identifiant de version, rétention raccourcie, contournement de gouvernance, `radosgw-admin` à titre d'information) ne change pas.

| Jalon | Ce qu'il fait | Accords qu'il demandera |
|---|---|---|
| K1 | Lecture groupée : état du cluster par `kubectl` en lecture (nœuds, mémoire allouable, étiquettes et taints, espaces et leurs étiquettes Pod Security, politiques d'admission en service, Rook absent ?) ; `sc-stockage` par ssh en lecture (`free`, noyau, module `rbd`, disques) ; digests et objets de signature des images (`docker.io/rook/ceph:v1.21.3` ; `quay.io/ceph/ceph:v20.2.5` déjà relevé à J3) | kubectl en lecture, ssh en lecture sur `sc-stockage`, hôte `docker.io` (nouveau) |
| K2 | Manifestes écrits (espace `rook-ceph` étiqueté `privileged`, opérateur sans CSI, cluster d'un nœud avec limites, object store), puis essai à blanc côté serveur (`--dry-run=server`), rien d'écrit dans le cluster. *Recadré hors cluster le 04/12, voir « K2 recadré »* | essai à blanc dans le cluster (retiré par le recadrage) |
| K3 | Images copiées dans le vrai Zot par digest (`oras cp`), pour tenir `images-zot-par-digest` | écriture dans le vrai Zot |
| K4 | Disque brut ajouté à la VM du nœud retenu. *Ce geste passe par libvirt, que la session n'emploie pas* : à faire par le propriétaire, ou sur son accord explicite pour cet outil | changement de configuration de la VM |
| K5 | Pose : espace, opérateur, cluster, object store, comptes S3 ; un OSD sur le disque brut | pods dans le cluster, changement de configuration du cluster |
| J6 | Essai du seuil (inchangé) | essai |
| J7 | Audit dans Grafana, puis retrait : ressources, espace, `/var/lib/rook` et disque effacés sur le nœud, images retirées de Zot si demandé | écriture dans Loki, action sur la VM, retrait |

**Choix ouverts** : le nœud (après K1 ; `sc-stockage` par défaut, seul repli : plus de mémoire pour elle, puisque `sc-confiance` porte l'API et les pods de confiance et que `sc-build` est la zone hostile), la durée de rétention de l'essai (point 5), l'espace de Rook (voir la correction).

**Correction (2026-12-04T16:52:20Z, après relecture du conseiller), à dire au propriétaire avant K1** : la recommandation disait « une exception, l'étiquette `privileged` de l'espace ». C'est incomplet. La politique `pods-isolation` ([`admission.yaml`](../08-trust-plane/politique/admission.yaml), lignes 70 à 105, sans `namespaceSelector`) refuse `hostNetwork`, **les volumes `hostPath`** et les conteneurs privilégiés hors Kata « hors des espaces système » (le mécanisme qui exclut les espaces système n'est pas lu). Rook, qui monte `/var/lib/rook` et `/run/udev`, y serait refusé. Il faut donc **soit exclure son espace de `pods-isolation` (changement de politique du cluster), soit le poser dans `kube-system`**, exempté de Pod Security et, d'après les messages de la politique, de ses règles, comme Tetragon à la brique 17. Que les OSD de Rook soient privilégiés n'est pas documenté : à lire dans son code (K1).

**Autres points relus en local** :
- Réseau : les politiques Cilium du dépôt sont par espace (OpenBao, TSA, constructions, porte…) plus une politique d'hôte (`cilium-h6`) ; aucune politique de refus pour tout le cluster n'a été trouvée par nom ; non relu en détail.
- Client S3 de J6 : le `curl` de l'hôte signe en AWS SigV4 (`--aws-sigv4`), aucun outil neuf ; les en-têtes Object Lock se passent par `-H`. D'où il parle à RGW (hôte ou pod) reste à fixer.
- K2 : l'essai à blanc côté serveur admet l'espace, l'opérateur et les ressources, **pas les pods que l'opérateur créera** ; K5 s'arrêtera au premier refus. *Corrigé le 04/12 (« K2 recadré ») : il n'admettrait même pas les ressources de Rook, faute de CRD et d'espace.*
- Les objets posés à K5 sont hors du rejeu de zéro.

## K2 recadré, puis fait sur l'hôte (04/12/2026)

Après « rook-ceph (Recommandé) » (2026-12-04T19:30:50Z), préparation à sec seulement. **Recadrage, sur relecture du conseiller** : l'essai à blanc côté serveur prévu à K2 ne testerait presque rien, puisque ni les CRD `ceph.rook.io` ni l'espace `rook-ceph` n'existent (K1) et qu'un Deployment à blanc ne fait pas passer ses pods par l'admission. K2 devient un jalon sur l'hôte seul ; **le vrai témoin d'admission passe au début de K5** (un pod privilégié à `hostPath` admis à blanc dans `rook-ceph`, refusé dans un autre espace, une fois l'espace et l'exclusion posés sous accord).

**Lu en local avant K2** (fichiers du dépôt, pas les objets en service) : `limites-obligatoires` ne vise que `containers` (pas les conteneurs d'initialisation) ; `images-zot-par-digest` vise aussi les conteneurs d'initialisation ; les trois politiques natives visent les requêtes de jetons de comptes de service, les webhooks de Triggers et les contrôleurs de Tekton hors de `builds`, pas les pods de Rook. Code de Rook gardé : outre `privileged` et `hostPath`, capacité `MKNOD` (conteneur `blockdevmapper`), `hostIPC` pour un disque chiffré, `hostNetwork` si le réseau du cluster est l'hôte ; l'exclusion de `pods-isolation` ouvre donc toute la politique dans l'espace. *Lu, non proposé* : l'opérateur a un réglage `ROOK_CEPH_ALLOW_LOOP_DEVICES` (`false` dans l'exemple) qui accepterait un périphérique de boucle au lieu d'un disque ajouté à la VM.

**Correction de la recommandation** : « le retrait est la suppression d'un espace » est trop court. Restent aussi 21 CRD, 8 ClusterRole, 6 ClusterRoleBinding (inventaire de K2), les finaliseurs des ressources de Rook, `/var/lib/rook` et le disque sur le nœud. Le choix n'en change pas : ce coût serait le même dans `kube-system`.

**K2 fait** ([prédictions et résultats](resultats/k2-predictions.md), N1 à N7 tenues ; script [`k2-manifestes.sh`](k2-manifestes.sh) commité avant le passage, `529be1f0`) : `crds`, `common` et `operator` de Rook tirés des blobs gardés (empreintes conformes) et modifiés par `yq`, rendus hors git ; nos manifestes [`rook/cluster.yaml`](rook/cluster.yaml) et [`rook/objectstore.yaml`](rook/objectstore.yaml). Deux images seulement, dans Zot par digest ; objets CSI retirés ; tout épinglé sur `zone=stockage` ; limites partout ; **3 200 Mio de limites** pour les pods permanents, sous les 4 156 Mio disponibles de K1. Dans le CLI de Kyverno, la variante de `pods-isolation` (sélecteur `NotIn [rook-ceph]`, tirée d'`admission.yaml` sans le modifier) refuse le témoin privilégié ailleurs et ne s'applique pas dans `rook-ceph`. Un faux KO du script au premier passage (limites de la passerelle), corrigé et repassé, premier journal gardé. Paramètres restant à fixer : le disque (après K4), les digests dans Zot (à confirmer à K3), le nom d'hôte du nœud (non relu).

**Relecture du conseiller après `0ced79a8`, et passage 3 de `controler`** (`95ffc225`, 19:44:10Z, 0 échec) : étiquettes Pod Security de l'espace rendu désormais contrôlées (non mesurées avant) ; 13 feuilles de l'exemple de test retirées sans raison de `rook/cluster.yaml`, rétablies, écarts voulus justifiés dans son en-tête ; réserve : l'OSD peut dépasser sa limite de 1 280 Mio (`osd_memory_target`, préséance non lue). **Écarts déclarés** : K2 passé sans question (il ne sort plus de l'hôte) ; passage 2 sur un script non commité ; `yq` non épinglé dans `mise.toml`.

**Digest de Rook dans Zot (point ouvert, lu en local)** : l'index de Rook est une liste de manifestes au format Docker (K1), celui de Ceph un index OCI. Le [`zot.json`](../08-trust-plane/stockage/zot.json) du dépôt active la compatibilité `docker2s2` (configuration en service non relue), et `miroir()` de la 08 ([`commun.sh`](../08-trust-plane/commun.sh), ligne 55) copie par `oras cp` au digest, referrers compris sur option. Le digest d'amont devrait donc survivre à K3 : à mesurer. S'il changeait, le paramètre de K2 et le lien avec les referrers tomberaient, et la signature serait à vérifier à la source, avant K3.

**Suite** : lire les 2 referrers de l'index de Rook (accord nommé, `docker.io`), avant K3.

## Referrers de Rook lus (04/12/2026)

Accord : « Lis les referrers », réponse du propriétaire à 2026-12-04T19:45:13Z. Script [`kr-referrers.sh`](kr-referrers.sh) commité avant le passage (`0c8fb8a3`) ; passage de 19:46:11Z à 19:46:19Z, étape `manifestes` repassée à 19:46:37Z après une erreur de `jq` dans le script (corrigée en `5dc281f5`, premier journal gardé) ; `docker.io` seul ; détail dans les [prédictions et résultats](resultats/kr-predictions.md) (M1, M2 et M4 tenues, M3 fausse).

- Les 2 referrers de l'index, et 2 autres sur le manifeste amd64 (M3 fausse), sont des **bundles Sigstore v0.3 de signature cosign** (DSSE, prédicat `https://sigstore.dev/cosign/sign/v1`), chacun avec son certificat, une entrée du journal de transparence et un horodatage.
- Identité des 4 certificats : le workflow `push-build.yaml` de `rook/rook` à l'étiquette `v1.21.3`, signé le 24/11/2026 ; ce workflow est dans l'arbre gardé par le relevé Rook (lu en local).
- **Aucune vérification cryptographique faite.** La prochaine étape proposée est `cosign verify` par digest, avec un témoin négatif, et la lecture du workflow ([prédictions W1 à W5](resultats/kv-predictions.md), écrites avant la question).

## Signatures de Rook vérifiées (04/12/2026)

Accord : « Vérifie », réponse du propriétaire à 2026-12-04T19:53:21Z. Script [`kv-verifier.sh`](kv-verifier.sh) commité avant le passage (`d9a9d609`) ; passage de 19:54:14Z à 19:54:28Z ; étape `signature` repassée de 19:55:16Z à 19:55:28Z après un faux KO du script (émetteur lu dans des champs que cosign 3.1.4 ne sort pas ; remplacé par un témoin négatif d'émetteur, `c667de0d`, premier journal gardé) ; détail dans les [prédictions et résultats](resultats/kv-predictions.md) (W1 à W3 et W5 tenues, W4 en partie).

- **`cosign verify` réussit par digest** pour l'index (`3956e9b9…`) et le manifeste amd64 (`bf09f463…`) : 2 signatures chacun, identité exacte `push-build.yaml@refs/tags/v1.21.3` de `rook/rook`, émetteur de GitHub Actions. Une fausse identité (`v1.21.2`) et un faux émetteur sont refusés, chacun pour sa cause.
- Le workflow installe cosign mais ne contient aucune commande `cosign sign` ; il appelle `tests/scripts/build-release.sh`, non lu.
- L'identité n'est ancrée que par le certificat et la présence du workflow dans l'arbre de l'étiquette : Rook ne documente pas sa signature.
- **Écart** : `production.cloudfront.docker.com`, où `docker.io` redirige les blobs, a été joint sans avoir été nommé dans la question (relevé par cosign en mode verbeux ; la lecture des referrers l'a sans doute joint aussi).
- L'image de Ceph reste sans signature trouvée (J3) : réserve pour K3.

**Point ouvert de K3 : index entier ou manifeste amd64 seul.** K2 épingle les digests des **index** (Rook et Ceph), alors que la 08 ne copie dans Zot que des manifestes linux/amd64 ([README de la 08](../08-trust-plane/README.md), ligne 285). *Corrigé : la 08 a aussi copié OpenBao en entier, 6 plateformes et 4 bundles de signature (ligne 139) ; « ne copie que » était faux, avancé par le conseiller et relayé tel quel.* **Tranché par la session (annoncé avec la question de K3)** : manifestes amd64 seuls (le nœud est en amd64, les deux digests de Rook sont vérifiés, la moitié arm64 n'est pas mesurée, essai dimensionné pour le test) ; K2 rendu de nouveau (passage 4, `48c0ad6a`, de 19:58:44Z à 19:58:48Z, 0 échec ; journaux des index gardés sous `k2-*-index.log`). [Prédictions de K3](resultats/k3-predictions.md) écrites avant la question.

**K4 (disque brut ajouté à la VM `sc-stockage`)** passe par libvirt, que la session n'emploie pas : c'est le geste du propriétaire, qu'il peut préparer pendant K3 ; le nom du disque vu par la VM fixera le paramètre `DISQUE` de K2. Le manifeste amd64 de Rook est signé lui aussi (M3 fausse) : les deux choix restent vérifiables. Le choix pèse sur les 14 Go libres de `sc-stockage` ; si l'amd64 seul est retenu, `IMAGE_ROOK` et `IMAGE_CEPH` changent et K2 est à rendre de nouveau.

## K3 fait (04/12/2026) : images amd64 dans le vrai Zot

Accord : « Lance K3 », réponse du propriétaire à 2026-12-04T20:02:39Z. Script [`k3-images.sh`](k3-images.sh) commité avant le passage (`3b5984fa`) ; passage de 20:03:42Z à 20:04:15Z, code 0, 0 contrôle en échec ; détail dans les [prédictions et résultats](resultats/k3-predictions.md) (X1 à X6 tenues).

- **Écrits dans le vrai Zot** par le compte `poc-ecriture` : `amont/rook/ceph@sha256:bf09f463…` (format Docker gardé) avec ses 2 bundles de signature, et `amont/ceph/ceph@sha256:b2f0255d…` ; digests relus en anonyme.
- **`cosign verify` de la copie dans Zot réussit** (2 signatures, identité exacte), sans joindre Sigstore (racine de confiance du cache).
- **Place** : 1,11 Go de moins sur la partition de `/var/lib/zot` de `sc-stockage` ; **13,3 Go libres** après K3.
- Non relevé : les hôtes joints par `oras` pendant les téléchargements, dont l'hôte de stockage de `quay.io`.
- Ces deux dépôts de Zot sont à retirer à J7 si le propriétaire le demande ; ils sont hors du rejeu de zéro.

- Le fichier d'accès de `poc-ecriture` écrit par le script (`15/k3/auth/zot.json`) a été effacé après le passage ; il se régénère.

**Suite** : K4, le disque brut ajouté à la VM `sc-stockage`, geste du propriétaire (libvirt). Demande de la session ([prédictions Y1 à Y3](resultats/k4-predictions.md), écrites avant la question) : 10 Gio (minimum non lu), vierge, bus virtio avec un numéro de série, pour un chemin stable `/dev/disk/by-id/virtio-<série>` accepté par Rook (champ `name`) ; puis une seule lecture par ssh (`lsblk`, `/dev/disk/by-id/`, `df`). Alternative lue, non recommandée : un périphérique de boucle (sudo sur la VM, fichier sur les 13,3 Go partagés, réglage réservé aux clusters de test). Lu en local avant K5 : CA et `registries.yaml` posés par la 08 sur les trois nœuds (aucun tirage depuis Zot mesuré sur `sc-stockage`) ; la rétention du `zot.json` du dépôt garde les manifestes sans étiquette.

## K4 fait (04/12/2026) : disque brut ajouté à `sc-stockage`

Sur la demande du propriétaire « ajoute toi le disque » (2026-12-04T20:08:29Z), la session a employé `virsh` (`qemu:///system`, sans sudo : compte dans le groupe `libvirt`). Script [`k4-disque.sh`](k4-disque.sh) et déclaration [`rook/disque-osd.xml`](rook/disque-osd.xml) commités avant le passage (`fb1705f9`) ; passage de 20:09:28Z à 20:09:29Z, 0 échec, sans redémarrage ; détail dans les [prédictions et résultats](resultats/k4-predictions.md) (Z1, Z2, Y1 à Y3 tenues).

- Volume `sc-stockage-rook-osd.qcow2` de 10 Gio dans le pool `supply-chain-poc` (200 704 octets alloués), attaché à chaud et en configuration persistante.
- Dans la VM : `vdb` vierge de 10G, série `rook-osd-1`, chemin stable `/dev/disk/by-id/virtio-rook-osd-1` ; `vda` inchangé, 13,3 Go libres sur `/`.
- K2 repassé avec ce chemin (passage 5, de 20:09:47Z à 20:09:51Z, 0 échec ; journaux du passage 4 gardés).
- Retrait à J7 : `detach-device --live --config`, puis suppression du volume.

**K5 préparé à sec** ([prédictions A1 à A7 et plan précisé](resultats/k5-predictions.md), écrites avant la question) : contrôle de `pods-isolation` en service face au fichier de la 08, variante et espace `privileged` posés comme la 08 pose ses politiques, témoin d'admission à blanc (`rook-ceph` admis, `bancc` refusé), pose de Rook avec arrêt au premier refus ou échec de tirage, lecture par champs choisis ; étape de retrait écrite avec le script. **Écart** : une lecture `kubectl` de `pods-isolation` en service faite sans annonce.

## K5 passé, arrêté à A3 (04/12/2026)

Accord : « Lance K5 », réponse du propriétaire à 2026-12-04T20:16:38Z. Script [`k5-pose.sh`](k5-pose.sh) commité avant le passage (`75bd0260`) ; passage de 20:18:21Z à 20:18:38Z ; détail dans les [prédictions et résultats](resultats/k5-predictions.md).

- **A1 et A2 tenues** : `pods-isolation` en service égale au fichier de la 08 ; variante posée et prête, espace `rook-ceph` `privileged` ; **témoin privilégié à `hostPath` admis à blanc dans `rook-ceph`, refusé dans `bancc` par `pods-isolation`** : le vrai témoin d'admission que K2 ne pouvait pas faire.
- **A3 fausse** : CRD, rôles et opérateur admis, mais le pod de l'opérateur, sur `sc-stockage`, n'a pas tiré son image (`ErrImagePull`). Cause mesurée : sur ce nœud, `/etc/hosts` (géré par cloud-init) résout `sc-stockage.poc.test` en `127.0.1.1`, où Zot n'écoute pas. **Piège connu de la 08c** ([README](../08c-durcissement/README.md), ligne 254), que la préparation de K5 n'a pas vu.
- **Restent posés** : variante de `pods-isolation`, espace `rook-ceph`, 21 CRD, 36 objets de rôles et comptes, opérateur (pod en `ImagePullBackOff`).
- **Écarts** : diagnostic hors script (deux lectures `kubectl`, deux par ssh avec la clé du PoC, réservée aux scripts) ; **`sudo -n true` lancé sur la VM sans accord** (commande vide, pour savoir si sudo demande un mot de passe).
- L'étape `retrait` de `k5-pose.sh` part désormais aussi d'un état partiel (`--ignore-not-found`).
- **Correction proposée** ([prédictions B1 à B5](resultats/k5c-predictions.md), écrites avant la question, recommandation relue par le conseiller) : `/etc/hosts` de `sc-stockage` modifié pour la durée de l'essai (défait par cloud-init au prochain démarrage), puis reprise de K5 à `pose lecture`.

## K5 fait après correction (04/12/2026) : Rook et l'object store en service

Sur « Corrige et reprends » (2026-12-04T20:25:28Z) : script [`k5-hosts.sh`](k5-hosts.sh) commité avant le passage (`1300bfb6`) ; [prédictions et résultats](resultats/k5c-predictions.md) (B1, B3 à B5 tenues, B2 en partie) ; reprise détaillée dans les [résultats de K5](resultats/k5-predictions.md).

- **Correction** (sudo sur la VM, de 20:26:12Z à 20:26:13Z) : ligne 8 de `/etc/hosts` de `sc-stockage` passée à `192.168.161.13 sc-stockage.poc.test sc-stockage` ; copie d'origine gardée (`1f908d57…`) ; connexion au port 5000 par le nom aboutie. **Défaite au prochain démarrage de la VM** (cloud-init).
- **Reprise** (de 20:26:18Z à 20:30:49Z, 0 arrêt) : opérateur prêt en 21 s ; **aucun refus d'admission** pour les pods que Rook crée (A4, la prédiction la moins sûre) ; `CephCluster` **`HEALTH_OK`**, un OSD sur `/dev/disk/by-id/virtio-rook-osd-1` ; `CephObjectStore` `Ready`, passerelle RGW en marche ; comptes `ecrivain` et `administrateur` `Ready` ; aucun conteneur tué pour mémoire.
- **`sc-stockage` après K5** : 3 655 Mio de mémoire disponible ; **8,87 Go libres sur `/`** (13,3 Go après K4) : environ 4,46 Go pris par les images décompressées et `/var/lib/rook`. Réserve.
- Restent posés jusqu'à J7 : tout Rook dans `rook-ceph`, la variante de `pods-isolation`, la correction de `/etc/hosts`, le disque, les deux dépôts de Zot.

**Suite** : J6, l'essai du seuil par l'API S3 (Object Lock). [Prédictions C1 à C12](resultats/j6-predictions.md) écrites avant la question : durée d'essai de 10 minutes (paramètre d'essai, pas le point 5 : Rook refuse de supprimer un object store qui contient des buckets, une durée longue bornerait J7), port-forward vers RGW, clés lues par le script et effacées après, bucket `archive-essai` avec Object Lock, quatre objets, essais par les deux comptes, contournements de B9 rejoués, vidage après l'échéance ; `radosgw-admin` retiré (il demanderait un `exec`).

## J6 fait (04/12/2026) : seuil « Suppression refusée » tenu par l'API S3

Accord : « Lance J6 », réponse du propriétaire à 2026-12-04T20:35:56Z. Script [`j6-seuil.sh`](j6-seuil.sh) commité avant le passage (`86dae0a6`) ; passage de 20:37:41Z à 20:48:14Z, code 0 ; détail dans les [prédictions et résultats](resultats/j6-predictions.md) (C1 à C12 tenues ; C4 et C5 non mesurées pour l'administrateur).

- Bucket `archive-essai` avec Object Lock ; `verrouille` en COMPLIANCE pour 10 minutes (heure du serveur).
- **Effacement par identifiant de version, rétention raccourcie, passage en GOVERNANCE, en-tête de contournement de gouvernance, clé à barre finale : tous refusés (403) pour `ecrivain` et pour `administrateur`** (propriétaire du bucket, compte S3 sans capacité d'administration de RGW ; l'API d'administration de RGW, `purge-objects`, n'est pas essayée). `DeleteBucket` refusé (409 `BucketNotEmpty` pour l'administrateur). Témoin positif : `ecrivain` efface une version libre (204).
- Effacement sans identifiant et écrasement acceptés, sans rien détruire (marqueur d'effacement, nouvelle version).
- GOVERNANCE contourné par l'administrateur (204), refusé à `ecrivain` : la différence avec COMPLIANCE est mesurée.
- Après l'échéance, la version s'efface (204) ; bucket vidé et supprimé.
- **Deux contrôles en échec, défaut de conception de l'essai** : l'administrateur ne peut pas **lire** les objets déposés par `ecrivain` (propriété d'objet S3) ; sa vérification de lecture (C4, C5) n'a pas pu se faire. La survie de la version malgré ses essais est établie par ses refus et par les 132 lignes d'accès de RGW, qui recoupent le plan.
- Clés jamais imprimées, fichiers d'accès effacés, port-forward arrêté.

- Contournements de B9 **essayés d'après leur seul intitulé** (avis non lus) ; non essayés, réserves de l'ADR 0006 : règle de cycle de vie, suspension du versionnement, modification de la configuration du verrou.

**Suite** : J7, audit dans Grafana **avant** tout retrait. **Constat (lu en local, sur la 19b, sans la rouvrir)** : `sc-stockage` ne porte pas le rôle « noeud » d'Alloy (`journalisation.sh`, ligne 262) ; les journaux des pods de ce nœud, dont les 132 lignes d'accès de RGW, ne partiraient pas vers Loki ; seuls les Events Kubernetes et le journal système y vont. [Prédictions D0 à D6](resultats/j7-predictions.md) écrites avant la question : lecture de Loki (comptes, témoin de sélecteur), auteur dans les lignes d'accès, et extension proposée (`pods.alloy` seul sur `sc-stockage`).

## J7, audit fait (04/12/2026) : J6 consultable dans Grafana

Accord : « Lis puis étends », réponse du propriétaire à 2026-12-04T20:58:08Z. Script [`j7-audit.sh`](j7-audit.sh) commité avant le passage (`ae5e479c`) ; passage de 20:59:22Z à 21:01:30Z, complément à 21:02:05Z ; détail dans les [prédictions et résultats](resultats/j7-predictions.md) (D0, D1, D3 à D5 tenues ; D2 fausse sur la fenêtre de J6, tenue sur celle de K5 ; D6 fausse).

- Avant : **0 ligne** des pods de `rook-ceph` dans Loki (témoin du sélecteur : 79 lignes d'OpenBao) ; les Events de l'espace y sont (163 sur la fenêtre de K5).
- `pods.alloy` de la 19b posé seul sur `sc-stockage` (sudo, validation, redémarrage d'Alloy). Alloy relit les fichiers existants : **les lignes d'accès de J6 sont dans Loki sans rejouer J6** ; 18 portent `ecrivain` et 14 refus (403) portent un compte, égaux aux comptes du pod.
- **15 933 lignes perdues** en envoyant l'historique des pods du nœud (« entry too far behind », lignes plus anciennes qu'une ligne déjà reçue dans le même flux) ; lignes de J6 intactes. **L'alerte `LignesPerdues` a dû sonner** (non relue).
- Écarts : deux lectures sans sudo refusées dans le script (liste de la configuration d'Alloy, empreinte après la pose), empreinte et journal d'Alloy relus par ssh et sudo hors script.
- **`pods.alloy` reste posé sur `sc-stockage`**, contre la ligne 262 de la 19b : à retirer avec l'essai ou à garder.

- **Alerte `LignesPerdues`** (règle lue dans la 19, `alertes.yml`, ligne 169) : elle sonne dès qu'une ligne est perdue sur 10 minutes, sans délai ; elle a donc sonné à la pose (vers 20:59Z) et s'éteint 10 minutes après la dernière perte. Lignes de J6 consultables dans Loki jusqu'à la fin de sa rétention (720 h).

**Suite, préparée à sec** : un [complément court de J6](resultats/j6b-predictions.md) (E1 à E5 : suspension du versionnement, modification du verrou du bucket, règle de cycle de vie, par l'administrateur ; 3 minutes de rétention), puis le [retrait](resultats/j7r-predictions.md) (F1 à F9 : Rook, politique, `/etc/hosts`, disque, `pods.alloy` en dernier ; dépôts de Zot et images du nœud hors du retrait). Ensuite l'ADR 0006, l'effort et la clôture.

## Complément de J6 et retrait faits (04/12/2026)

Accord : « Complément puis retrait », réponse du propriétaire à 2026-12-04T21:10:37Z.

**Complément de J6** ([`j6b-voies.sh`](j6b-voies.sh), commité avant, `ccde3d6c` ; de 21:11:28Z à 21:14:50Z, 0 échec ; [résultats](resultats/j6b-predictions.md)) : par l'administrateur, sur un objet en COMPLIANCE de 3 minutes, **suspension du versionnement refusée** (409 `InvalidBucketState`), **désactivation du verrou refusée** (400 `MalformedXML`, refus de forme), rétention par défaut GOVERNANCE et règle de cycle de vie **acceptées sans changer la rétention de l'objet** ; après chaque voie, effacement de la version toujours refusé (403). Effet réel du cycle de vie non mesuré.

**Retrait** ([`j7-retrait.sh`](j7-retrait.sh), commité avant, `b36a514e` ; de 21:16:20Z à 21:21:07Z, 0 échec ; [résultats](resultats/j7r-predictions.md), F1 à F9 tenues) :
- Rook : object store, cluster et nettoyage (`/var/lib/rook` vide), opérateur, rôles, CRD, espace ; **0 objet restant** sur les 36 de l'inventaire.
- `pods-isolation` reposée, **`spec` égale au fichier de la 08**, sans sélecteur.
- `/etc/hosts` de `sc-stockage` reposé (empreinte `1f908d57…`), copie retirée.
- Disque détaché, volume supprimé.
- `pods.alloy` retiré en dernier : plus de ligne de pod du nœud dans Loki.
- **Restent** : dépôts `amont/` de Zot (sur demande), images décompressées et `/var/lib/rook` vide sur `sc-stockage` (8,85 Go libres), lignes de l'essai dans Loki (720 h).

**ADR 0006 rédigé, Proposé** ([0006](../../docs/adr/0006-archive-worm.md)) : S3 Object Lock COMPLIANCE servi par Ceph RGW, emplacement de production non fixé ; mesures, réserves, prérequis de production, points 4 à 6 non fixés.

**Effort au 04/12 à 21:21:07Z** : 4 h 28 min 07 s ; **au 04/12 à 21:42:41Z (acceptation de l'ADR) : 4 h 49 min 41 s**, même règle ; premier chiffre au [chrono](resultats/chrono.tsv), pour **2 pw estimées** (règle des 2× : 4 pw), avec la règle de la 17 (écarts de plus d'une heure exclus ; un seul, de 17:31:53Z à 19:30:50Z). Aucune conversion des pw en heures n'est lue.

**ADR 0006 accepté** le 04/12/2026 (« Accepter l'ADR 0006 », 2026-12-04T21:42:41Z). **Suite** : clôture (question séparée), sans la poussée.

## Préparation de la clôture (04/12/2026, relue par le conseiller)

**Seuil** « Suppression refusée ; ADR 0006 » : les deux moitiés tenues dans leurs bornes. Refus mesuré par l'API S3 de RGW, en COMPLIANCE, pour le compte d'écriture et pour le propriétaire du bucket (J6 et son complément) ; ADR 0006 accepté.

**Réserves** :
- **Aucune archive en service** : la conservation de 10 ans de docs/01 (ligne 104) n'est pas tenue par le PoC ; emplacement et durée de production non fixés (points 4 à 6, ADR 0006).
- **API d'administration de RGW** (`purge-objects`) non essayée ; effet d'une règle de cycle de vie non mesuré ; root de l'hôte et des VM hors du PoC.
- **Audit** : les lignes de J6 restent consultables dans Grafana jusqu'à la fin de la rétention de Loki (720 h, lue dans le dépôt : vers le 03/01/2027), puis par leurs seuls comptes dans git ; les pods de `sc-stockage` sont de nouveau hors de Loki.
- **Alerte `LignesPerdues` non relue** : son extinction est une **déduction** (compteur inchangé entre 21:01:30Z et 21:16:20Z, règle sur 10 minutes, sans délai).
- Contournements de SeaweedFS essayés d'après leur seul intitulé ; lecture des objets d'`ecrivain` par le propriétaire du bucket non mesurée.

**Fenêtres d'exposition** (heures des journaux) :
- exclusion de `rook-ceph` de `pods-isolation` et espace `privileged` : de 20:18:22Z (étape `variante` de K5) à 21:18:28Z (politique reposée ; espace absent dans l'étape `rook` close à 21:18:26Z) ;
- `/etc/hosts` corrigé sur `sc-stockage` : de 20:26:12Z à 21:18:28Z ;
- disque de l'OSD : attaché à 20:09:29Z, détaché dans l'étape `disque` (21:18:28Z à 21:18:32Z) ;
- `pods.alloy` sur `sc-stockage` : posé dans l'étape `etendre` (20:59:23Z à 20:59:30Z), retiré dans l'étape `alloy` (commencée à 21:18:32Z, avant son attente de 150 s) ;
- dépôts `amont/rook/ceph` et `amont/ceph/ceph` de Zot : écrits à 20:04:14Z, **toujours présents**.

**État laissé** : deux dépôts `amont/` dans Zot (1,11 Go, retirés seulement sur demande) ; `sc-stockage` à 8,85 Go libres (8,3 Gio affichés par `df -h` ; unité corrigée le 04/12 par la brique 16) au lieu de 14 Go, partagés avec Zot et Forgejo (images de Rook et de Ceph décompressées ; leur purge demanderait sudo sur la VM, geste possible, non lancé) ; `/var/lib/rook` vide sur le nœud.

**Écarts de la brique** (chacun déclaré à son jalon) : `sudo -n true` lancé sur la VM sans accord ; clé ssh du PoC employée hors script (diagnostic de K5, journal d'Alloy, empreinte de `pods.alloy`) ; lectures `kubectl` non annoncées (`pods-isolation` avant K5) ; hôte `production.cloudfront.docker.com` joint sans être nommé ; `yq` non épinglé dans `mise.toml` ; passage 2 de `controler` de K2 sur un script non commité ; K2 passé sans question ; REUSE lancé après un commit (début de la brique).

**Recommandation (conseiller)** : « Clore avec réserves ». Plus rien ne se mesure à bas prix : Rook est retiré, et ce qui reste ouvert relève de décisions de production. « Garder ouverte » achèterait une nouvelle pose de Rook pour essayer l'API d'administration de RGW.

## Clôture (04/12/2026)

**Brique 15 close avec réserves** : « Clore avec réserves », réponse du propriétaire à 2026-12-04T21:45:41Z, sur la question « Que fait-on de la brique 15 ? » (recommandation du conseiller). Les réserves, les fenêtres d'exposition, l'état laissé et les écarts sont ceux de la section « Préparation de la clôture ». **Effort final : 4 h 52 min 41 s** au [chrono](resultats/chrono.tsv), pour 2 pw estimées (règle des 2× : 4 pw), avec la règle de la 17 (un seul écart de plus d'une heure exclu, de 17:31:53Z à 19:30:50Z). Rien n'est poussé par cette clôture.

## Décisions du propriétaire

| Heure (UTC) | Réponse, verbatim | Question | Effet |
|---|---|---|---|
| 2026-12-04T14:54:03Z | « Brique 15 (Recommandé) » | brique suivante de 2c | ouverture, cadrage à sec |
| 2026-12-04T15:15:39Z | « Lance J1 (Recommandé) » | relevé à distance de Ceph et SeaweedFS | J1, puis son complément (même accord) |
| 2026-12-04T15:27:57Z | « Borne de la 10 (Recommandé) » | « Brique 15, point 1 : à qui la « suppression refusée » doit-elle résister ? » (recommandation relue par le conseiller) | **point 1 tranché** : refus mesuré pour le compte qui écrit l'archive et pour l'administrateur de l'archive par son API S3, contournement compris ; root de l'hôte et des VM hors du PoC, comme D1 (b) de la 10 ; la séparation plus forte sera écrite dans l'ADR 0006 comme prérequis de production. Réserve portée par l'option : le manuel de `radosgw-admin` ne dit rien d'Object Lock |
| 2026-12-04T15:34:50Z | « Local (Recommandé) » | « Point 2 : où met-on l'archive WORM ? » (recommandation relue par le conseiller) | **point 2 tranché** : archive sur le laptop, emplacement ouvert (nouvelle VM, `sc-stockage` ou hôte : chacun demandera son accord) ; d'abord un essai, rien en service ; le hors site (S3 Object Lock compliance chez un fournisseur) sera écrit dans l'ADR 0006 comme option de production |
| 2026-12-04T15:46:49Z | « Ceph (Recommandé) » | « Brique 15, point 3 : quel candidat pour l'essai local de l'archive WORM ? » (recommandation relue par le conseiller ; la réponse ne vaut ni téléchargement, ni VM, ni installation) | **point 3 tranché** : Ceph est le candidat de l'essai local ; premier jalon, une lecture sur accord nommé (déploiement sur un seul hôte, forme de distribution) ; mémoire recommandée par la documentation de Ceph (« recommend » ; l'option disait « demande », formulation inexacte) face aux 14 Gio disponibles relevée comme réserve ; Ceph reste « À surveiller (Scorecard < 6) » |
| 2026-12-04T16:12:03Z | « on a pas besoin d'autant de stockage pour faire quelques tests ! » | « Où prépare-t-on l'essai Ceph, à sec ? » (choix : « Nouvelle VM (Recommandé) », « sc-stockage », « L'hôte », « Revoir le point 3 » ; recommandation relue par le conseiller) | **lue par la session** comme la nouvelle VM recommandée, en bac à sable sous les chiffres de disque documentés (100 Go par moniteur, 100 Gio par OSD), puisque le disque était la seule réserve de cette option ; point 3 non revu. Préparation à sec seulement : ni VM, ni installation, ni téléchargement. Lecture à corriger par le propriétaire s'il visait un autre emplacement |
| 2026-12-04T16:19:15Z | « mais sur notre cluster kube, on a pas installé rook pour le s3 ? » | question du propriétaire, posée à la place d'une réponse à « Je lance J4 … ? » | **question, pas une décision** : sur aucune branche, rien n'installe Rook (doc 04, `projects.tsv`, relevé B9 du banc Nix seulement) ; l'état du cluster n'est pas relu |
| 2026-12-04T16:21:16Z | « et garder autant de VM consomme RAM et stockage, on pourrait simplifier pour le POC avec une seule VM et installer rook ? » | message envoyé pendant le tour (heure de mise en file du journal de la session) | **question, pas une décision** ; emplacement rouvert, préparation de `sc-worm` suspendue. Lu : la séparation des nœuds est imposée (taint `zone=build` de `sc-build`, politique d'admission `zone-confiance`, [`admission.yaml`](../08-trust-plane/politique/admission.yaml), lignes 107 à 135 ; ADR 0001, lignes 15 et 23 ; « nœuds dédiés » au seuil de la 08) ; 260 fichiers suivis hors résultats nomment les trois VM, dont 126 scripts ; 83 fichiers portent un `nodeSelector`, un taint ou une tolérance. *Correctif (16:43:11Z, sur la remarque du propriétaire)* : la réponse de la session disait « sa sécurité de niveau L3 repose sur des nœuds dédiés » : **c'est faux tel quel**. SLSA Build L3 demande que le secret de signature soit hors de portée des étapes de build ([docs/01](../../../docs/01-exigences.md), §3, citation de SLSA v1.2) ; les nœuds dédiés sont **un des contrôles choisis par le projet** pour cela, pas une exigence de SLSA. L'objection qui reste contre une seule VM est son coût, pas SLSA |
| 2026-12-04T16:43:11Z | « ça fonctionne très bien sur 1 seul noeud aussi, il faut juste déclarer un disque brut pour l'osd » ; « c'est faux SLSA L3 ne recommande pas ça / lkonflux d'ailleurs n'a pas ça / openbao en production devra tourner en dehors du cluster de toute façon, ainsi que forgejo ou gitlab. Pour le poc on assemble tout pour les tests » ; « que recommandes-tu ? » | réponses du propriétaire à deux passages de la réponse de la session (« 3 OSD sur 3 nœuds », relayé du relevé B9 ; « nœuds dédiés » et L3) | **corrections acceptées** : un seul nœud tient (déjà lu dans `cluster-test.yaml`) ; les nœuds dédiés ne sont pas une exigence de SLSA L3 (docs/01, §3). Konflux sans nœuds dédiés : parole du propriétaire, non relue ici. Recommandation demandée |
| 2026-12-04T16:47:57Z | « Rook (Recommandé) » | « Rook dans le cluster maintenant, ou une seule VM d'abord ? » (recommandation relue par le conseiller ; préparation à sec seulement) | **essai par Rook dans le cluster existant** ; `sc-worm` abandonnée ; une seule VM reste un chantier à part, après la brique 15 |
| 2026-12-04T17:24:58Z | « Lance » | « Je lance K1, la lecture groupée du cluster, de sc-stockage et des images ? » | K1 (lecture seule), voir « K1 fait » ; ligne ajoutée au tableau le 04/12 après coup |
| 2026-12-04T19:30:50Z | « rook-ceph (Recommandé) » | « Dans quel espace pose-t-on Rook pour l'essai ? » (choix : « rook-ceph (Recommandé) », « kube-system » ; recommandation relue par le conseiller après `c9dc4763`) | **espace `rook-ceph` retenu**, préparation à sec seulement : ni l'étiquette `privileged`, ni l'exclusion de `pods-isolation` ne sont accordées (elles le seront, ou non, à K5) |
| 2026-12-04T19:45:13Z | « Lis les referrers » | « Je lis les 2 referrers de l'index de Rook sur docker.io ? » (choix : « Lis les referrers », « Pas maintenant » ; la réponse ne valait ni `cosign verify` ni K3) | lecture des referrers (`docker.io` seul), voir « Referrers de Rook lus » |
| 2026-12-04T19:53:21Z | « Vérifie » | « Je vérifie les signatures de Rook (cosign verify) et lis son workflow ? » (choix : « Vérifie », « Pas maintenant » ; la réponse ne valait pas K3) | vérification des signatures et lecture du workflow, voir « Signatures de Rook vérifiées » |
| 2026-12-04T20:02:39Z | « Lance K3 » | « Je lance K3, la copie des images amd64 de Rook et Ceph dans le vrai Zot ? » (choix : « Lance K3 », « Pas maintenant » ; choix des manifestes amd64 annoncé par la session) | K3, écriture dans le vrai Zot, voir « K3 fait » |
| 2026-12-04T20:08:29Z | « ajoute toi le disque » | « Ajoutes-tu le disque brut à sc-stockage (K4) ? » (choix : « Disque ajouté », « Pas maintenant ») | **la session ajoute le disque par `virsh`** (demande explicite pour cet outil, que la session n'employait pas), voir « K4 fait » |
| 2026-12-04T20:16:38Z | « Lance K5 » | « Je lance K5 : exclusion de politique, espace privileged et pose de Rook ? » (choix : « Lance K5 », « Pas maintenant ») | K5, changement de politique du cluster et pods ; arrêt à A3, voir « K5 passé, arrêté à A3 » |
| 2026-12-04T20:25:28Z | « Corrige et reprends » | « Je corrige /etc/hosts de sc-stockage (sudo) et je reprends K5 ? » (choix : « Corrige et reprends », « Retire tout » ; recommandation relue par le conseiller) | `/etc/hosts` de `sc-stockage` corrigé pour la durée de l'essai, puis reprise de K5, voir « K5 fait après correction » |
| 2026-12-04T20:35:56Z | « Lance J6 » | « Je lance J6, l'essai du seuil par l'API S3 (rétention de 10 minutes) ? » (choix : « Lance J6 », « Pas maintenant » ; durée d'essai annoncée comme paramètre, pas comme le point 5) | J6, voir « J6 fait » |
| 2026-12-04T20:58:08Z | « Lis puis étends » | « Pour l'audit de J6 dans Grafana, je lis Loki puis j'étends la collecte à sc-stockage ? » (choix : « Lis puis étends », « Lis seulement » ; recommandation relue par le conseiller) | lecture de Loki, puis `pods.alloy` posé sur `sc-stockage`, voir « J7, audit fait » |
| 2026-12-04T21:10:37Z | « Complément puis retrait » | « Je fais le complément S3 (3 voies de l'admin), puis le retrait complet ? » (choix : « Complément puis retrait », « Retire directement » ; recommandation relue par le conseiller) | complément de J6 puis retrait, `pods.alloy` retiré, voir « Complément de J6 et retrait faits » |
| 2026-12-04T21:42:41Z | « Accepter l'ADR 0006 » | « Accepte-t-on l'ADR 0006 tel qu'il est rédigé ? » (choix : « Accepter l'ADR 0006 », « Le revoir d'abord ») | **ADR 0006 accepté**, réserves comprises ; la brique 15 reste ouverte |
| 2026-12-04T21:45:41Z | « Clore avec réserves » | « Que fait-on de la brique 15 ? » (choix : « Clore avec réserves », « Garder ouverte » ; recommandation du conseiller) | **brique 15 close avec réserves** ; la poussée reste une question à part |

**Note du 06/12/2026** (écrite depuis le chantier d'auto-amorçage de la 16, sans rouvrir la brique) : le retrait de J7 n'avait pas retiré les images `amont/rook/ceph@bf09f463…` et `amont/ceph/ceph@b2f0255d…` de containerd sur `sc-stockage`. Les 4,46 Go pris par K5 sur `/` n'étaient pas rendus (`resultats/j7r-place.log`). Elles ont été retirées le 06/12 sur accord du propriétaire (4,396 Go rendus, disque de 0,7511 à 0,6115) ; Zot les sert toujours. Relevé : [`disque-predictions.md`](../16-matrice-complete/auto-amorcage/disque-predictions.md).
