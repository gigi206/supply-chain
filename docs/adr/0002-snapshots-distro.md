# ADR 0002 : fermeture des dépendances et instantanés de distribution (rpm)

- **Statut** : **Accepté** le 2026-12-03 (décision du propriétaire, verbatim : « Accepter l'ADR 0002 », réponse reçue à 2026-12-03T12:42:35Z à la question « Accepte-t-on l'ADR 0002 tel qu'il est rédigé ? » ; note de 2026-12-03T12:42:55Z), avec ses réserves, ses points non fixés et ses questions ouvertes. L'acceptation ne clôt pas la brique 14. Historique : Proposé (rédigé le 03/12/2026, 2026-12-03T12:39:35Z, jalon J5 de la brique 14 ; retouché après relecture du conseiller, commit `c6c35661`) ; avant, À rédiger.
- **Date** : 2026-12-03
- **Décideurs** : propriétaire du projet
- **Références** : [README de la brique 14](../../poc/bricks/14-snapshots-distro/README.md), [prédictions et résultats](../../poc/bricks/14-snapshots-distro/resultats/j3-predictions.md), [doc 00, §11](../00-etude-existant.md), [doc 04](../04-sante-projets.md), [ADR 0000, §1](0000-assembler-ou-adopter.md), [ADR 0001](0001-runtime-isolation.md)

Cet ADR ne porte que sur le **rpm**. Il n'a pas de grille chiffrée : l'ADR 0000 n'en fixe aucune pour ce choix, et aucune note n'est donnée ici. Les décisions du propriétaire sont citées mot pour mot, avec l'heure de leur réponse. Ce qui est marqué « lecture de la session » n'a pas été décidé par le propriétaire.

## Contexte

**Énoncé d'origine** ([index des ADR](README.md)) : fermeture des dépendances et instantanés de distribution, « Pulp ou aptly ». Seuil de la brique 14 (README racine) : « Rebuild offline depuis un snapshot ».

**Existant avant la 14** :
- **rpm (05)** : la fermeture de sample-app compte 222 rpm, tirés de vault 9.7 d'après une liste signée ([`m4b-liste.txt`](../../poc/bricks/05-rpm-mock/resultats/m4b-liste.txt)) et publiés dans Zot. M3 construit sans réseau depuis cette fermeture. Mais son repodata est recalculé par `createrepo_c` sur les 222 rpm seuls ([`prefetch-rpm.yaml`](../../poc/bricks/05-rpm-mock/fermeture/prefetch-rpm.yaml), lignes 134 à 138) : il ne porte pas la signature de Rocky, et rien hors de la liste ne s'y résout.
- **Source de résolution** : vault 9.7, en `baseurl` fixes. Le doc 00 (§11) dit que les vaults de Rocky n'ont **pas de durée de conservation garantie** et que les instantanés publics servent en secours seulement.
- **deb (06, 07d)** : résolution contre `snapshot.debian.org`, instantané `20261105T000000Z`, puis seule la fermeture compte.

**Ce qui manquait** : une source de résolution locale, figée et vérifiable, à la place de la source publique.

### Décisions du propriétaire pendant la brique 14

| Réponse (UTC) | Verbatim | Question | Effet |
|---|---|---|---|
| 2026-12-02T21:56:01Z | « Brique 14 (snapshots) » | « Par quelle brique de 2c commence-t-on ? » | ouverture ; ni outil ni installation choisis |
| 2026-12-02T22:10:44Z | « À surveiller » | verdict de pulpcore, pulp_rpm et pulp_deb | doc 04 : Pulp quitte « Sain » |
| 2026-12-02T22:22:12Z | « À surveiller » | verdict d'aptly | doc 04 complété |
| 2026-12-02T22:30:52Z | « À surveiller » | verdict de dnf-plugins-core | « Risqué » à la lettre, pondéré comme dnf 4 |
| 2026-12-03T08:29:09Z | « A : rpm complet » | lecture du seuil | instantané complet de la cible rpm ; deb inchangé |
| 2026-12-03T08:47:39Z | « 1 : complet » | périmètre de A, à 74 Go | vault 9.7 complet sur un disque de données |
| 2026-12-03T08:50:31Z | « Banc des deux » | outil | Pulp et reposync au banc ; aptly n'y est pas |
| 2026-12-03T09:12:24Z | « Risqué » | verdict de pulp-oci-images | image de Pulp écartée |
| 2026-12-03T09:17:54Z | « reposync d'abord » | suite du banc | Pulp revient si l'une de quatre conditions se réalise |
| 2026-12-03T09:37:56Z | « Mesurer Pulp quand même » | Pulp hors du banc ? | Pulp remis au banc, accord par étape |
| 2026-12-03T10:28:27Z | « Arrêter Pulp ici » | suite de Pulp | Pulp arrêté au verrou de ses dépendances ; reposync retenu pour le complet |
| 2026-12-03T10:59:18Z | « Archive de l'utilisé » | périmètre de l'instantané rpm | A et « 1 : complet » abandonnés |
| 2026-12-03T11:57:27Z | « Hôte » | lieu de J4 | J4 sur l'hôte, sans réseau ni accord |
| 2026-12-03T12:17:17Z | « Lance le témoin » | moitié positive du témoin | 7 fichiers tirés de vault 9.7 |

Un message du propriétaire, reçu à 2026-12-03T10:53:53Z et cité dans le [README de la 14](../../poc/bricks/14-snapshots-distro/README.md), a rouvert le périmètre complet pour son poids. Ce n'était ni une décision ni un accord ; la décision est venue à 10:59:18Z.

**Seuil relu** (lecture de la session : la question de 10:59:18Z portait sur le périmètre) : une archive locale des métadonnées signées de Rocky (vault 9.7 : BaseOS, AppStream, CRB, extras) et des rpm de chaque verrou, gardée dans Zot. sample-app doit s'y résoudre et s'y construire sans réseau. Le témoin `protobuf-compiler` (CRB, hors de la fermeture de la 05) doit s'y résoudre sans réseau, puis y être refusé au téléchargement tant qu'il n'a pas été tiré en ligne.

## Options

| Option | Ce qui est mesuré | Santé (doc 04) | Sort |
|---|---|---|---|
| **Pulp 3** (pulpcore, pulp_rpm) | santé (J1, J2) ; formes d'installation lues ; verrou de ses dépendances Python arrêté sur `drf-access-policy`, qui ne publie que des sources ([journal](../../poc/bricks/14-snapshots-distro/resultats/j3-pulp-verrou-verrou.log), [relecture du cache](../../poc/bricks/14-snapshots-distro/resultats/j3-verrou-cache.log)). **Jamais installé** ; les conditions 1 à 4 ne lui ont jamais été appliquées | pulpcore, pulp_rpm : « À surveiller » ; pulp-oci-images : « Risqué » ; 4 dépendances sur 17 lues sans dépôt depuis plus de 12 mois, « Risqué » à la lettre, sans verdict propre | **arrêté par décision** (« Arrêter Pulp ici »), non mesuré sur les conditions de comparaison. Ce n'est pas un échec au banc |
| **aptly** | santé (J1) ; il se décrit comme outil de dépôts Debian, et son README ne cite pas rpm | « À surveiller » | **jamais au banc** : « Banc des deux » n'a choisi que Pulp et reposync. Hors jeu pour le rpm : lecture de la session, d'après son README |
| **Instantané complet** par `dnf reposync` | cible comptée hors ligne : **13 579 rpm, 74,11 Go** ([lecture](../../poc/bricks/14-snapshots-distro/resultats/j2-meta97-lecture.log), [compte par `reposync --urls`](../../poc/bricks/14-snapshots-distro/resultats/j3-reposync-compte.log)) ; reposync tenu sur les quatre conditions, sur extras complet et sur les métadonnées d'AppStream et de CRB ([témoins](../../poc/bricks/14-snapshots-distro/resultats/j3-temoins.log), [extras](../../poc/bricks/14-snapshots-distro/resultats/j3-reposync-extras.log), [métadonnées](../../poc/bricks/14-snapshots-distro/resultats/j3-reposync-metadonnees.log)) ; reprise éprouvée hors ligne seulement | dnf-plugins-core : « Risqué » à la lettre, pondéré « À surveiller, chemin critique » | **jamais téléchargé** ; durée et reprise sur le réseau non mesurées. Retenu à 10:28:27Z, abandonné à 10:59:18Z. Prix : disque de données sur `/home`, sudo, changement de configuration de `sc-stockage` |
| **Fermeture seule** (statu quo de la 05) | témoin non résolu contre le repodata recalculé (R5, [journal](../../poc/bricks/14-snapshots-distro/resultats/j3-archive-banc.log)) | createrepo_c : « À surveiller, chemin critique » | reste en service pour mock (voir Conséquences) ; ne remplit pas le seuil |
| **Archive de l'utilisé** | J3 et J4 (ci-dessous) | dnf-plugins-core, dnf 4 : « À surveiller » par décision ; Zot et ORAS : « Sain » (Zot : image v2.1.22 non signée, doc 04, §5) | **retenue** (« Archive de l'utilisé ») |

**Critères éliminatoires de l'ADR 0000, §1, lus pour l'option retenue** (lecture de la session, sans note) :
- point 2, fonctionnement hors ligne : mesuré sur l'hôte (H2, T4) ;
- point 4, santé : les composants employés par l'archive (dnf 4 et dnf-plugins-core, « À surveiller » par décision ; curl, « À surveiller, chemin critique » depuis le 19/11/2026 ; Zot et ORAS, « Sain ») n'ont pas de verdict « Risqué » en vigueur. Ceux qui en ont un (pulp-oci-images) ou qui le remplissent à la lettre sans verdict propre (quatre dépendances de Pulp) appartiennent à l'option écartée ;
- point 5, distributions cibles : **Rocky 9.7 seulement**. Alma, CentOS Stream, Debian et Ubuntu ne sont pas couverts ;
- points 1 et 3 : non mesurés ici. L'archive n'est pas un outil de construction, et la licence de Zot et d'ORAS n'a pas été relue dans la 14.

## Décision

Pour le rpm de la cible (vault 9.7) :

1. **L'instantané est une archive de l'utilisé, gardée dans Zot.**
   - Un artefact OCI par dépôt porte ses **métadonnées signées, telles que Rocky les publie** : `repomd.xml`, `repomd.xml.asc` et tous les fichiers cités par le repomd. Il est étiqueté par le début du sha256 de son repomd.
   - Un artefact par verrou porte ses **rpm**, chacun au chemin que cite le primary signé (`location href`).
   - Les verrous se cumulent : Zot ne stocke que la différence.
2. **Restauration et résolution sans réseau** : `oras pull` dans un même arbre, puis dnf avec `repo_gpgcheck=1` et `gpgcheck=1`.
3. **Dépendance nouvelle** : elle se résout sans réseau contre les métadonnées complètes. Ses rpm sont tirés **une fois** du vault public, par une liste fermée lue dans les métadonnées signées : https seul, un seul hôte admis, aucune redirection suivie, taille et sha256 du jeu signé. Ils forment un nouveau verrou ; la construction se fait ensuite sans réseau.
4. **Aucun outil de synchronisation de dépôt n'est retenu.** Pulp ne l'est pas. Le rôle de `dnf reposync` dans cette décision **n'est pas tranché** (lecture de la session) : dans l'archive mesurée, il n'a copié que les métadonnées d'AppStream et de CRB, et extras complet. Les métadonnées de BaseOS viennent du cache de la 05, complétées par curl en J4 ; les rpm viennent du dépôt local de la 05 et, pour le témoin, de curl.
5. **Le deb est hors de cette décision** : il reste sur `snapshot.debian.org`.
6. **`pulp_go`** : l'exigence du 30/10/2026 vaut « si Pulp est retenu ». Pulp ne l'étant pas, elle est sans objet ici (lecture de la session).

## Mesures

Toutes sur l'hôte, sans réseau sauf T1, avec un Zot jetable (Zot 2.1.22 et oras 1.3.6 de `mise.toml`, sur 127.0.0.1). Prédictions écrites avant chaque passage ([prédictions](../../poc/bricks/14-snapshots-distro/resultats/j3-predictions.md)).

| Mesure | Résultat | Journal |
|---|---|---|
| R1 | 222 rpm sur 222 replacés au `location href` du primary signé, sha256 égaux (BaseOS 129, AppStream 93) | [j3-archive-banc.log](../../poc/bricks/14-snapshots-distro/resultats/j3-archive-banc.log) |
| R2 | aller et retour par Zot : 260 fichiers, mêmes chemins et mêmes sha256 | idem |
| R3 | racine de 222 paquets et la clé `gpg-pubkey` installée depuis l'archive, `gpgcheck=1` et code 0 de dnf. Aucun témoin de rpm altéré dans ce passage | idem |
| R4 | `protobuf-compiler` résolu puis refusé au téléchargement. **KO à la lettre** : 18 paquets au lieu des 19 prédits, à cause de `install_weak_deps=0` posé par le banc. Le fond tient | idem |
| R5 | contre le repodata recalculé de la 05, `protobuf-compiler` n'est pas résolu | idem |
| R6 | un octet changé dans un repomd : signature refusée par dnf | idem |
| H2, H3b | sample-app construit sans réseau dans une racine installée depuis l'archive. Par `rpm -i` du src.rpm puis `rpmbuild -bb` avec les macros de la 05, comme mock dans M3 : rpm binaire **égal bit à bit** à celui de M3 (`864d55f4…`). Le src.rpm diffère de celui de M3 (`c802e60a…`), cause non établie. Par `rpmbuild --rebuild`, seule la balise `Cookie` de l'en-tête du rpm binaire diffère | [j4-hote.log](../../poc/bricks/14-snapshots-distro/resultats/j4-hote.log) |
| H4 | témoin négatif : rpmbuild refuse sans `protobuf-compiler` ; dnf le résout contre l'archive, puis refuse le téléchargement de ses deux rpm absents | idem |
| T1 | 7 fichiers tirés de vault 9.7 en 2 s, 18 940 556 octets, tailles et sha256 du jeu signé | [j4-temoin-positif-reseau.log](../../poc/bricks/14-snapshots-distro/resultats/j4-temoin-positif-reseau.log) |
| T2 | BaseOS complété : 9 fichiers cités sur 9 présents ; les deux verrous (222 et 224 rpm) au sha256 du primary signé | [j4-cumul.log](../../poc/bricks/14-snapshots-distro/resultats/j4-cumul.log) |
| T3 | deux verrous (222 puis 224 rpm) restaurés dans le même arbre ; le second ajoute 1 994 519 octets au stockage de Zot | [j4-cumul.log](../../poc/bricks/14-snapshots-distro/resultats/j4-cumul.log) |
| T4 | `dnf builddep` installe `protobuf` et `protobuf-compiler` depuis l'archive (`gpgcheck=1`, code 0, aucun témoin de rpm altéré) ; spec témoin construit sans réseau. Le spec n'appelle pas `protoc` : la dépendance est installée et admise par rpmbuild, pas utilisée | idem |
| T5 | rpm binaire du spec témoin égal à celui de M3 | idem |
| Complément, après T5 | les 35 fichiers cités par les quatre repomd au sha256 déclaré, chaque `.asc` présent. Contrôle ajouté après relecture du conseiller, hors des prédictions | [j4-metadonnees-controle.log](../../poc/bricks/14-snapshots-distro/resultats/j4-metadonnees-controle.log) |
| Taille | 88 965 656 octets (88,97 Mo) cités par les quatre repomd, 88,99 Mo avec les repomd et leurs `.asc`. Le chiffre de 88,96 Mo écrit en J3 venait d'une somme d'arrondis | [j5-metadonnees-taille.log](../../poc/bricks/14-snapshots-distro/resultats/j5-metadonnees-taille.log) |

## Conséquences

**Ce que la décision apporte** :
- les métadonnées gardées sont celles que Rocky signe : la vérification va jusqu'à la clé de Rocky, contrairement au repodata recalculé de la 05 ;
- une dépendance hors de la liste se résout sans réseau, ce que la fermeture de la 05 ne permet pas (R5) ;
- ni disque de données, ni sudo, ni changement de configuration de VM ;
- le poids suit l'usage : 88,97 Mo de métadonnées, plus les rpm des verrous. Dans le Zot jetable, métadonnées et deux verrous occupaient 312 695 815 octets ([j4-cumul.log](../../poc/bricks/14-snapshots-distro/resultats/j4-cumul.log)).

**Écart au doc 00, §11** :
- une dépendance nouvelle exige encore le vault public, une fois. Si vault 9.7 disparaissait avant ce tirage, la dépendance ne serait plus obtenable ;
- la forme est proche de l'option B de J2 (métadonnées complètes, rpm tirés à la demande), avec des rpm tirés d'avance et gardés. Le doc 00 dit qu'un instantané à la demande n'est pas une archive ; la session lit l'archive de l'utilisé comme une archive de ce qui a servi, pas de la distribution ;
- CentOS Stream, pour lequel le doc 00 rend un instantané local obligatoire, n'est pas couvert ;
- le deb reste sur `snapshot.debian.org`, en service malgré le doc 00 : écart hérité de la 06 et de la 07d.

**Rien n'est en service** :
- le vrai Zot ne contient rien. Chaque passage de banc réassemble l'archive depuis les caches de la 05 et du banc réseau, puis la jette avec le Zot jetable ;
- aucun script durable n'assemble l'archive hors des bancs ;
- mock contre l'archive n'a pas été joué. mock hermétique attend un seul dépôt à plat, avec `install *` ([`hermetic-build.cfg`](../../poc/bricks/05-rpm-mock/resultats/m2-releve.log) ; [`config.py`, lignes 835 à 868](../../poc/bricks/05-rpm-mock/resultats/m2-releve2.log)) : contre l'archive, il faudrait une mise à plat du verrou, qui recalcule le repodata ; mock ne lirait alors plus la signature de Rocky ;
- la chaîne signée (tâches de prefetch, pipelines, politiques Cilium) n'a pas été touchée. Toute voie de production demande de nouvelles tâches signées ;
- la fermeture de la 05 est inchangée.

**Plans de sortie** :
- **dnf-plugins-core** (`reposync`) : plan de sortie toujours **non mesuré**. Le miroir par curl et gpgv, sur le modèle de `prefetch-racine-rpm`, n'existe pas. `j4-temoin-positif.sh` contrôle les sha256 contre le jeu signé, mais ne vérifie pas lui-même la signature du repomd par gpgv : c'est dnf qui la vérifie ensuite ;
- **Zot** : l'archive reste faite de fichiers et de manifestes sha256 ; un autre registre OCI lu par oras la porterait (non mesuré) ;
- **retour au complet** : chiffré (74,11 Go, 13 579 rpm), il reste possible par un disque de données, sur décision du propriétaire.

## Non fixé

- **Étiquette du verrou** : deux schémas coexistent. En J3, c'est le début du sha256 de `m4b-liste.txt`, la liste signée de la 05 ; en J4, le début du sha256 de la liste des chemins du verrou.
- **Rétention dans Zot** : le modèle public ([`zot.json`](../../poc/bricks/08-trust-plane/stockage/zot.json)) active `gc` (délai 1 h, passage toutes les 24 h) ; la règle `**` met `deleteUntagged` et `deleteReferrers` à faux, sans `keepTags`. Ce que Zot fait des étiquettes sans `keepTags` n'a pas été lu. C'est à établir avant toute écriture dans le vrai Zot.
- **Renouvellement des métadonnées** : le passage à une autre version mineure (9.8) ou à une autre distribution n'est pas traité.
- **Qui tire une dépendance nouvelle**, depuis où et sous quelle signature : non décidé. En J4, c'était l'hôte, sous accord nommé.
- **Place dans le vrai Zot** : son disque fait 30 Go, dont 16,85 Go libres au relevé du 01/12/2026.

## Questions ouvertes (propriétaire)

- **Doc 00, lignes 234 et 235** : l'ADR 0002 devait trancher entre Athens et `pulp_go` pour Go, et le doc 00 écrit « devpi remplacé par Pulp ». Pulp n'étant pas retenu, ces deux choix sont rouverts ; ils ne sont pas tranchés ici.
- **Doc 02, ligne 40** : le nœud « Pulp snapshots » est renommé après l'acceptation (« Instantanés rpm, archive de l'utilisé dans Zot ») ; additifs datés au tableau des ADR du doc 02 et aux lignes 234 et 235 du doc 00.
- **Vrai Zot** : pousser l'archive dans le vrai Zot demande un accord nommé et, avant, la sémantique de la rétention.
- **deb** : l'écart au doc 00 reste ouvert ; aptly et pulp_deb n'ont jamais été mis au banc.

## Additif du 08/12/2026 (décision « Constat (Reco.) » du propriétaire, 2026-12-08T11:27:52Z) : Debian 12, brique 16

**Constat, sans changement de la décision.** Bookworm suit le point 5 comme trixie.

- Son verrou est résolu hors ligne, sur l'index de bookworm en cache (réponse « Hors ligne (Reco.) » du 07/12/2026, option A1 du [dessin](../../poc/bricks/16-matrice-complete/resultats/d12-dessin.md)).
- `prefetch-deb` tire ensuite les seuls paquets du verrou depuis deux instantanés datés de `snapshot.debian.org` : `debian/20261105T000000Z` et `debian-security/20261207T000000Z` (pipeline signée [`prefetch-deb-sample-app.signee.yaml`](../../poc/bricks/16-matrice-complete/debian12/pipelines/prefetch-deb-sample-app.signee.yaml) de la 16, lignes 19 et 23).
- Seule la fermeture compte ensuite : `builds/fermetures/sample-app-deb12@2ba7f426`.

Lecture de la session : l'écart au doc 00, §11, hérité de la 06 et de la 07d, s'étend à bookworm. Que la fermeture deb remplisse les critères de l'archive de l'utilisé (métadonnées signées complètes, résolution d'une dépendance nouvelle sans réseau) **n'est pas mesuré**. Question posée à 2026-12-08T10:50:38Z ([prédictions de Q](../../poc/bricks/16-matrice-complete/resultats/d12-q-predictions.md)).

## Additif du 28/12/2026 (réponse « 1 » du propriétaire, 2026-12-28T20:46:03Z) : Ubuntu 24.04, brique 16

La question nommait l'ajout de `snapshot.ubuntu.com` à cet ADR ; « 1 » valait « Continuer ». **La décision pour le rpm ne change pas.**

Le point 5 laisse le deb sur `snapshot.debian.org`. Ubuntu 24.04 (noble) y ajoute **un second hôte, `snapshot.ubuntu.com`**.

- Son verrou (152 paquets) est résolu hors ligne, par une simulation d'apt sur les index en cache ([L2c](../../poc/bricks/16-matrice-complete/resultats/u24-l2c-predictions.md)), puis confirmé par le [banc de D](../../poc/bricks/16-matrice-complete/resultats/u24-d-predictions.md).
- `prefetch-deb` tire ensuite les seuls paquets du verrou depuis un instantané daté unique, `ubuntu/20261210T000000Z`, qui sert `noble` et `noble-security`, en https avec un lot de certificats fixé par sha256 (pipeline signée [`prefetch-deb-sample-app.signee.yaml`](../../poc/bricks/16-matrice-complete/ubuntu2404/pipelines/prefetch-deb-sample-app.signee.yaml), lignes 19 et 23).
- Seule la fermeture compte ensuite : `builds/fermetures/sample-app-ubuntu2404@b150110f`.

Lecture de la session : l'écart au doc 00, §11, hérité de la 06 et de la 07d, s'étend à Ubuntu. Que la fermeture deb remplisse les critères de l'archive de l'utilisé (métadonnées signées complètes, résolution d'une dépendance nouvelle sans réseau) **n'est pas mesuré**. La durée de conservation de `snapshot.ubuntu.com` n'est pas établie ici.
