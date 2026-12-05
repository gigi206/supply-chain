# Brique 16 : grille des verdicts après J3, debuerreotype d'abord

Écrite le 04/12/2026, à partir de 23:28:44Z, après le « continue » du propriétaire, lu comme « préparer à sec la grille ». **Lecture locale seulement** : dépôt et journaux archivés. Aucune requête externe, aucune lecture dans Zot, sur une VM ou dans le cluster. Le conseiller a relu le cadrage **avant l'écriture**.

**Statut** : question 1 répondue, « Risqué au 09/12 (Reco.) », verbatim, réponse reçue à 2026-12-04T23:32:16Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde) ; inscrit en place au doc 04, ligne 137, à 2026-12-04T23:32:22Z. Question 2 répondue : « sbuild-debian13 (Reco.) », verbatim, réponse reçue à 2026-12-04T23:33:16Z (même méthode), sur la question « Brique 16 : quelle amorce pour la cible Debian 12 (bookworm) sous A ? (Préparation à sec seulement […]) ». Cette grille prépare deux questions, posées en deux envois : le verdict de debuerreotype au doc 04 d'abord, puis l'amorce de bookworm (à sec), après la réponse, car sa recommandation dépend du verdict. Les trois autres images viennent ensuite, chacune sous sa question.

## debuerreotype : grille du doc 04 (§1), à la lettre

Critères lus dans le doc 04, lignes 9 à 16 (après la relecture du conseiller qui a suivi `3e5abbda`).

Sources : [`j3-releve-passage1.log`](j3-releve-passage1.log), lignes 2 à 30 (relevé du 2026-12-04T23:13:18Z) ; [doc 04](../../../../docs/04-sante-projets.md), lignes 78 et 137.

| Critère | Mesure | Lecture |
|---|---|---|
| Release ≤ 6 mois | 0.17 du 2025-12-08T22:14:17Z, soit 361 jours au 04/12/2026 ; avant elle, la 0.16 du 02/09/2025, puis la 0.15 du 01/07/2022 | **manque** |
| Commits sur 90 jours | 2 depuis le 05/09/2026 ; dernier commit le 2026-09-08T23:50:54Z | tenu (le critère ne fixe pas de nombre) |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | 1 auteur humain sur 90 jours ; employeurs non relevés | **manque** |
| Processus de sécurité | SECURITY.md absent ou illisible ; 0 avis publié | **manque** |
| Releases signées avec provenance | non relevé par J3 ; l'image trixie relevée le 05/11 était sans signature ni provenance (doc 04, ligne 137) | **non établi** |
| Scorecard ≥ 6 | n/d (doc 04, ligne 78) | **non établi** |
| Délai de correction des CVE | non mesuré | — |
| CLA et éditeur unique | non relevé | — |
| Maturité | 0.x (0.17) | notée à part : À surveiller |
| Bus factor (fusions) | 100 des 100 dernières PR fusionnées par un même compte ; dernière fusion le 2026-09-08T23:50:55Z ; **période couverte par ces 100 fusions non relevée** | « bus factor de 1 » : au moins **À surveiller** |

## debuerreotype : règle « Risqué », au 04/12 et au 09/12

| Cas « Risqué » (doc 04, §1) | Au 04/12/2026 | Au 09/12/2026, sans nouvelle release |
|---|---|---|
| Aucune release depuis plus de 12 mois | non : 361 jours | **oui** : 366 jours |
| Projet archivé | non : `archivé false` | non mesuré à cette date |
| Mainteneur unique sans soutien | **non établi** : 1 auteur et 1 fusionneur mesurés ; 2 mainteneurs déclarés au 05/11 (doc 04, ligne 137), activité du second non mesurée ; soutien non mesuré | idem |
| Compromission non résolue | non recherchée | non recherchée |

- **Au 04/12** : la lecture à la lettre reste celle du doc 04 (ligne 137), « À surveiller », **verdict limite**. J3 durcit la mesure du mainteneur unique sans la trancher, faute de mesure du soutien.
- **Au 09/12** : sans nouvelle release, le premier cas est réalisé. La mesure ne dit pas si une release sortira : aucun commit depuis le 08/09/2026.
- **Précédent de pondération** : dnf 4, sans release amont depuis le 21/10/2025, critère « Risqué » levé par décision du propriétaire (doc 04, ligne 220).
- **Garder debuerreotype au-delà du 09/12** demanderait un nouveau relevé sur `api.github.com`, sous accord nommé (le doc 04, ligne 137, dit « à relever avant tout usage après cette date »).

## Portée d'un « Risqué » : le projet, pas une image

- Le verdict porte sur debuerreotype, donc sur **toutes** les images produites par lui dans le PoC :
  - l'amorce bookworm de A (`docker.io/library/debian:bookworm-slim`, index `sha256:e67eeead…`, lu dans [`j1-images.log`](j1-images.log), ligne 3) ;
  - **l'amorce trixie des 06 et 07d** (`amont/library/debian@sha256:7378260c…`, citée par [`construire-builder.signee.yaml`](../../06-deb-sbuild/builder/construire-builder.signee.yaml) de la 06, ligne 38).
- Le doc 04 (ligne 243, point 6) dit : « Tout passage en « Risqué » déclenche la mise en œuvre du plan de sortie. » Le plan de sortie inscrit pour les images Debian est la base reconstruite par mmdebstrap (ligne 223). La 06 l'applique déjà à la racine (D4 (a)), mais **l'amorce trixie sert à chaque reconstruction** de l'image du constructeur.
- Ce que ce passage implique pour les 06 et 07d n'est pas tranché ici. Il est signalé, et rien n'est proposé pour elles dans cette question.

## Fait lu pour l'amorce de bookworm : l'image `sbuild-debian13` porte mmdebstrap

- La racine de l'image du constructeur de la 06 est produite par `mm racine minbase --include="$INCLURE"` ([`construire-builder.signee.yaml`](../../06-deb-sbuild/builder/construire-builder.signee.yaml), ligne 115).
- `INCLURE` contient `mmdebstrap=1.5.7-1+deb13u1` ([`s4a.sh`](../../06-deb-sbuild/s4a.sh), ligne 42 ; même valeur dans la pipeline de la 07d, [`builder-sbuild.signee.yaml`](../../07d-deb-go126/builder/builder-sbuild.signee.yaml), ligne 474).
- Mesuré : `OK A17 versions des paquets inclus : … mmdebstrap=1.5.7-1+deb13u1 …` ([`s4a-comparaison.log`](../../06-deb-sbuild/resultats/s4a-comparaison.log), ligne 14) ; ligne `deb racine mmdebstrap_1.5.7-1+deb13u1_all.deb` dans [`s1c-racine.log`](../../06-deb-sbuild/resultats/s1c-racine.log), ligne 115.
- Le contenu de cette image vient de l'archive Debian signée, pas de debuerreotype. Quatre digests de `sbuild-debian13` sont cités dans les 06 et 07d ; aucun n'est dit « en service » ici.

**Limites, non mesurées** :
- `sbuild-debian13` est elle-même reconstruite à chaque rejeu **depuis l'amorce trixie**. L'employer comme amorce ne sort donc pas debuerreotype de la chaîne. Il n'en sortirait que si l'image se reconstruisait depuis elle-même : non mesuré.
- mmdebstrap 1.5.7 de trixie qui installe une racine bookworm : non mesuré.
- C'est un **écart à « A, amorce native »** ([`q-base-options.md`](q-base-options.md)) pour Debian : l'amorce ne serait plus native.

## Question 1 : verdict de debuerreotype au doc 04

| Option | Effet |
|---|---|
| **« Risqué » au 09/12, à la lettre** (Recommandé) | Confirme la ligne 137 avec la mesure du 04/12, sans pondération. Par défaut, debuerreotype est « Risqué » le 09/12/2026 ; seul un relevé montrant une nouvelle release le lèverait. Dès maintenant, la 16 ne prend aucune image de debuerreotype pour un nouvel usage. Le plan de sortie (doc 04, ligne 243) est à décider à part pour les 06 et 07d, où rien n'est modifié |
| Pondéré, comme dnf 4 | Garde « À surveiller » au-delà du 09/12, par décision du propriétaire. Demande un relevé sur `api.github.com` avant tout usage après cette date (accord nommé) |
| « Risqué » dès maintenant | Lit le bus factor de 1 comme « mainteneur unique sans soutien ». Le soutien n'est pas mesuré : ce serait une décision, pas une lecture |

## Question 2 : amorce de bookworm pour A (à sec)

Posée après la réponse à la question 1. La recommandation ci-dessous suppose « Risqué » ; si debuerreotype est pondéré, l'amorce native redevient A à la lettre, et la question sera réécrite.

| Option | Effet |
|---|---|
| **`sbuild-debian13` comme amorce** (Recommandé) | Aucune image de debuerreotype tirée pour bookworm ; écart à « amorce native » ; mmdebstrap de trixie pour bookworm non mesuré ; debuerreotype reste en amont, par l'amorce trixie de la 06 |
| `debian:bookworm-slim`, amorce native | Suit A à la lettre ; interdite après le 09/12 si debuerreotype est « Risqué » ; sinon, relevé avant usage |
| Debian 12 hors de la matrice | La 16 garde trois cibles ; le seuil (README de la 16, ligne 3 : « debian-12, ubuntu-24.04, alma-9, centos-stream-10 ») n'est plus tenu tel quel |

## Recommandation

Cadrage relu par le conseiller **avant l'écriture** ; grille relue **après `3e5abbda`**, justification de la question 1 corrigée ensuite :
- question 1 : la règle verbatim « rien de « Risqué » » et la mesure de J3 (aucun commit depuis le 08/09/2026) ; l'option confirme le verdict sans pondération et fait agir la 16 dès maintenant comme s'il était acquis. Elle dépend, elle aussi, du calendrier : seul un relevé montrant une release la lèverait ;
- question 2, si la question 1 donne « Risqué » : `sbuild-debian13` est la seule voie qui ne tire aucune image de debuerreotype pour bookworm ; sa limite (debuerreotype en amont, par la 06) est dite, non levée.

Portée des réponses : la préparation à sec seulement. Ni téléchargement, ni pod, ni écriture dans Zot, ni modification des 06 et 07d. L'inscription au doc 04 suit la réponse à la question 1.

## Réponses du propriétaire

- **Question 1** : « Risqué au 09/12 (Reco.) », 2026-12-04T23:32:16Z ; inscrit au doc 04, ligne 137.
- **Question 2** : « sbuild-debian13 (Reco.) », 2026-12-04T23:33:16Z. Pour la préparation à sec seulement, l'amorce de la cible Debian 12 sous A est l'image `sbuild-debian13` de la 06, et non `debian:bookworm-slim`. C'est un écart à « amorce native » pour Debian. Restent non mesurés : mmdebstrap 1.5.7 qui installe une racine bookworm, et le choix du digest de `sbuild-debian13` à employer. debuerreotype reste en amont, par l'amorce trixie de la 06. Aucun téléchargement, pod, écriture dans Zot ni modification des 06 et 07d.

## Ubuntu 24.04 : verdict de l'image (préparé le 05/12/2026, à partir de 09:07:57Z)

Lecture locale seulement, comme plus haut. Le conseiller a relu le cadrage **avant l'écriture**. Le verdict se tranche par la lettre du doc 04 et par le précédent des images Rocky et Debian (doc 04, ligne 137), pas par la cohérence avec le choix fait pour Debian.

**Image relevée par J1** ([`j1-images.log`](j1-images.log), lignes 23 à 42) : `docker.io/library/ubuntu:24.04`, index `sha256:168a88cc…`, **relevé le 04/12, non épinglé** (étiquette mobile). Source annotée : `git.launchpad.net/cloud-images/+oci/ubuntu-base`, révision `0816ddea…`, étiquette `dist-noble-amd64-20261120.1-0816ddea` ([`j3-predictions.md`](j3-predictions.md), limites de J3). Rôle sous A : **amorce seulement**, comme `debian:trixie` dans la 06 ([`q-base-options.md`](q-base-options.md)).

### Grille du doc 04 (§1), à la lettre

Sources : J1 ([`j1-images.log`](j1-images.log), [`j1-predictions.md`](j1-predictions.md), P2, P5, P6) ; J3 ([`j3-releve-passage1.log`](j3-releve-passage1.log), section G3) ; J2 ([`j2-locale.log`](j2-locale.log), ligne 8).

| Critère | Mesure | Lecture |
|---|---|---|
| Release ≤ 6 mois | Pas de release : l'image vient d'une étiquette datée du 20/11/2026 (annotation `created` du même jour) | **non établi** (pas de release au sens du critère) |
| Commits sur 90 jours | 3 depuis le 05/09/2026 sur la branche `noble-24.04` ; une branche `oci-noble-24.04` existe aussi ; **lien entre l'étiquette de l'image et la branche lue non établi** ; date la plus récente de la page des références : 2026-12-02 | **non établi** |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | 5 auteurs distincts sur une page de 14 commits qui va du 30/08/2022 au 02/12/2026, **pas sur 90 jours** ; employeurs et domaines non relevés | **non établi** |
| Processus de sécurité | non relevé (avis de sécurité d'Ubuntu non lus) | **non établi** |
| Releases signées avec provenance | `cosign tree` : 0 entrée ; 6 manifestes d'attestation présents, ni lus ni vérifiés | **manque** (aucune signature trouvée) |
| Délai de correction des CVE | non mesuré | — |
| CLA et éditeur unique | non relevé | — |
| Scorecard ≥ 6 | hors GitHub : pas de Scorecard (P2) | **non établi** |
| Bus factor | non mesuré | **non établi** |

**Ancre des sources** : l'`InRelease` de noble gardé par J1 est `VALIDSIG` par `F6ECB376…871920D1991BC93C`, avec une copie du trousseau du paquet `ubuntu-keyring` de l'hôte seulement (J2, part A). Ce n'est pas une source indépendante.

### Règle « Risqué »

| Cas | Mesure |
|---|---|
| Aucune release depuis plus de 12 mois | non réalisé : étiquette du 20/11/2026, commits jusqu'au 02/12/2026 |
| Projet archivé | non relevé ; page servie (200) et commits récents |
| Mainteneur unique sans soutien | non réalisé sur la page lue (5 auteurs), soutien non mesuré |
| Compromission non résolue | non recherchée |

**Lecture à la lettre : « À surveiller ».** Un critère manque de façon mesurée (aucune signature trouvée) ; aucun cas de « Risqué » n'est réalisé parmi ceux que J1 et J3 mesurent ; le reste est « non établi ». Aucun relevé de plus ne ferait passer l'image en « Sain » tant qu'elle n'est pas signée : aucun n'est proposé.

**Précédent** : les images Rocky et `debian:trixie` sont « À surveiller, chemin critique » (doc 04, ligne 137), non signées (lignes 194 et 195), avec pour plan de sortie la base reconstruite (ligne 223).

**Chemin critique et plan de sortie** : sous A, l'amorce exécute la construction de la racine ; elle est donc au chemin critique, comme l'amorce trixie de la 06. Le doc 04 (ligne 4) exige alors un plan de sortie. Celui qui existe déjà pour Debian 12 : `sbuild-debian13` comme amorce de noble. Non mesurés : mmdebstrap 1.5.7 de trixie qui installe une racine noble, et le trousseau d'Ubuntu ancré par l'hôte seul.

### Question 3 : verdict de l'image Ubuntu au doc 04

| Option | Effet |
|---|---|
| **« À surveiller », chemin critique** (Recommandé) | Lecture à la lettre et précédent de la ligne 137. L'amorce native `ubuntu:24.04` reste celle de A ; plan de sortie : `sbuild-debian13` comme amorce de noble, non mesuré |
| Pas d'image Ubuntu | `sbuild-debian13` sert d'amorce à noble dès maintenant : **second écart à A**, que rien de mesuré ne déclenche pour Ubuntu, contrairement à Debian. Aucun verdict d'image à inscrire |
| « Risqué » | Aucun cas de « Risqué » n'est mesuré : ce serait une décision, pas une lecture |

**Inscription prévue, en place pour garder les 243 lignes du doc 04 et ses renvois** : ligne 137 (verdict), ligne 195 (signatures : `ubuntu:24.04`, `cosign tree` 0 entrée, relevé le 04/12), ligne 223 (plan de sortie : « Images de base Rocky, Debian et Ubuntu »). Le digest n'est pas épinglé : le relevé des digests des amorces reste sous accord nommé.

**Recommandation** : « À surveiller », chemin critique, relue par le conseiller **avant l'écriture**.

**Réponse du propriétaire** : « À surveiller (Reco.) », verbatim, reçue à 2026-12-05T09:28:29Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde). Inscrit en place au doc 04, lignes 137, 195 et 223, à 2026-12-05T09:28:33Z. Le digest n'est pas épinglé.

## AlmaLinux 9 : registre, puis verdict de l'image (préparé le 05/12/2026, à partir de 10:00:51Z)

Lecture locale seulement, comme plus haut. Le conseiller a relu le cadrage **avant l'écriture**. Il a changé l'ordre prévu : le registre d'abord, le verdict ensuite. Il a aussi relevé que deux cas de « Risqué » ne sont pas écartés ici, contrairement à Ubuntu.

**Deux images relevées par J1** ([`j1-images.log`](j1-images.log), lignes 44 à 84), aucune épinglée (étiquette mobile `9`) :

| | `docker.io/library/almalinux:9` | `quay.io/almalinuxorg/almalinux:9` |
|---|---|---|
| Index, relevé le 04/12 | `sha256:02df0571…` | `sha256:b47d8370…` |
| Amont déclaré | annotation `source` : `AlmaLinux/container-images`, révision `4c7693ae…` ; entrée `library/almalinux` de `docker-library/official-images` (J1, P3) | aucun : 0 annotation (J1, P7), 0 étiquette dans la config (J3, R4) |
| Date | annotation `created` : 2026-11-16T21:44:12Z | champ `created` de la config : 2026-11-16T17:58:20Z |
| `cosign tree` | 0 entrée | 0 entrée |
| Manifestes d'attestation | 4, ni lus ni vérifiés | 0 |

- Même contenu ou non : **non établi** (J3, R4).
- Aucun relevé de couche ni de config n'est proposé pour les comparer : la couche d'AlmaLinux a été écartée par le propriétaire (J2), et aucun choix n'en dépend.

**Rôle sous A** : à la lettre du modèle de la 05 ([`q-base-options.md`](q-base-options.md), ligne 33), l'image rpm de la cible est l'amorce de la racine **et** la base du bootstrap de mock. Son contenu entre dans l'environnement de build : ce n'est pas « amorce seulement », comme pour Ubuntu.

### Question 4 : registre de l'image AlmaLinux (posée en premier)

La grille plus bas mesure `AlmaLinux/container-images`. Elle ne vaut que pour l'image dont l'annotation nomme ce dépôt : celle de docker.io. Pour celle de quay.io, l'amont n'est pas établi, et aucune grille n'est applicable, comme pour CentOS Stream. La recommandation du verdict dépend donc du registre : deux envois, le registre d'abord.

| Option | Effet |
|---|---|
| **`docker.io/library/almalinux`** (Recommandé) | Image reliée à un dépôt et à une révision par son annotation ; la grille s'applique. Le lien n'est qu'une annotation : il ne prouve pas le contenu |
| `quay.io/almalinuxorg/almalinux` | Amont non établi : aucune grille applicable ; un verdict porterait sur l'inconnu, comme pour CentOS Stream. La question 5 serait réécrite |

**Réponse du propriétaire à la question 4** : « docker.io (Reco.) », verbatim, reçue à 2026-12-05T10:31:20Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde). Elle retient `docker.io/library/almalinux` pour la préparation à sec : ni téléchargement, ni épinglage, ni verdict. La question 5 s'applique telle qu'écrite.

### Grille du doc 04 (§1), à la lettre, pour `AlmaLinux/container-images`

Sources : J1 ([`j1-sante.log`](j1-sante.log), lignes 11 à 22 ; [`j1-predictions.md`](j1-predictions.md), P3, P5, P6, P12) ; J2 ([`j2-predictions.md`](j2-predictions.md), Q6r, ligne 164). Comptes seulement : aucun identifiant n'est écrit ici.

| Critère | Mesure | Lecture |
|---|---|---|
| Release ≤ 6 mois | Aucune release ni étiquette ; l'image publiée est datée du 16/11/2026 | **non établi** au sens du critère : le dépôt ne publie pas de release |
| Commits sur 90 jours | 17 depuis le 05/09/2026 ; dernier push le 19/11/2026 | **tenu** |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | 2 auteurs de commits depuis le 05/09/2026 ; employeurs non établis | **manque** |
| Processus de sécurité | SECURITY.md absent ; 0 avis publié ; le processus de la distribution (errata d'AlmaLinux) n'est pas relevé | **manque** pour le dépôt. La pondération « outil de distro » du §1 n'est pas invoquée, faute de relevé |
| Releases signées avec provenance | `cosign tree` : 0 entrée ; 4 manifestes d'attestation, ni lus ni vérifiés | **manque** (aucune signature trouvée) |
| Délai de correction des CVE | non mesuré | — |
| CLA et éditeur unique | non relevé | — |
| Scorecard ≥ 6 | « n/d », qui ne distingue pas une absence d'analyse d'une requête échouée (J1) | **non établi** |
| Bus factor | 65 des 69 fusions lues (100 dernières PR) par un même compte ; 2 auteurs de commits ; 1 mainteneur déclaré dans `library/almalinux` | **1 ou 2**, mesuré |

**Ancre des sources** : `repomd.xml` de BaseOS 9 valide, signé le 03/12/2026 par la clé `…D36CB86CB86B3716`, venue d'une seule source, le même hôte (J2, Q6r). Cela prouve la cohérence de cet hôte avec lui-même, pas plus.

### Règle « Risqué »

| Cas | Mesure | Lecture |
|---|---|---|
| Aucune release depuis plus de 12 mois | Aucune release ni étiquette, jamais | **rempli au sens littéral** (J1, P12, laissé non tranché) ; voir plus bas |
| Projet archivé | `archivé false` | non réalisé |
| Mainteneur unique sans soutien | 1 mainteneur déclaré, 65 fusions sur 69 par un même compte ; mais 2 auteurs et 3 comptes fusionneurs ; soutien (fondation ou employeur) non mesuré | **ni réalisé ni écarté** |
| Compromission non résolue | non recherchée | — |

Deux cas de « Risqué » ne sont pas écartés. Contrairement à Ubuntu, « Risqué » ne serait donc pas une décision sans appui dans la mesure.

**Pourquoi la règle des 12 mois ne s'applique pas ici comme à debuerreotype** :
- debuerreotype publie des releases (0.15, 0.16, 0.17) et a cessé d'en publier : la règle porte sur ce qu'il publie.
- `AlmaLinux/container-images`, comme `docker-debian-artifacts`, ne publie jamais de release : il publie des images. La dernière date du 16/11/2026.
- **Précédent** : `docker-debian-artifacts`, sans release ni étiquette, est « À surveiller » depuis le 05/11/2026 (doc 04, ligne 137). debuerreotype l'était aussi avant son échéance, à 100 fusions sur 100 par un même compte.

**Lecture** : « À surveiller », par ce précédent, **pas par la lettre seule**. Deux critères manquent de façon mesurée (contributeurs, signatures), un troisième pour le dépôt (sécurité), et le bus factor est de 1 ou 2.

**Chemin critique et plan de sortie** : base du bootstrap de mock, l'image est au chemin critique ; le doc 04 (ligne 4) exige un plan de sortie. Repli : une image Rocky 9 déjà en service dans la 05 comme amorce, qui installe la racine d'AlmaLinux 9 par `dnf --installroot` (el9 vers el9). Limites :
- cette image Rocky est elle-même « À surveiller » et non signée (doc 04, lignes 137 et 194) ;
- ni l'installation de la racine d'AlmaLinux par l'amorce Rocky, ni le bootstrap de mock sans image d'AlmaLinux ne sont mesurés ;
- aucun digest de Rocky n'est cité ici : le doc 04 et `q-base-options.md` n'en citent pas les mêmes, il sera lu dans les fichiers au moment voulu.

### Question 5 : verdict de l'image AlmaLinux au doc 04 (après la question 4, si docker.io)

| Option | Effet |
|---|---|
| **« À surveiller », chemin critique** (Recommandé) | Précédent de `docker-debian-artifacts` (ligne 137). L'amorce native reste celle de A ; plan de sortie : amorce Rocky 9 en service, non mesuré |
| Pas d'image AlmaLinux | L'amorce Rocky sert dès maintenant : écart à A, non mesuré. Aucun verdict d'image à inscrire |
| « Risqué » | Lecture stricte de deux cas non écartés (release au sens littéral, mainteneur unique au soutien non mesuré). Elle contredit le précédent de `docker-debian-artifacts` ; repli par l'amorce Rocky, non mesuré |

**Inscription prévue, en place pour garder les 243 lignes du doc 04 et ses renvois** : ligne 78 (tableau des dépôts : `AlmaLinux/container-images`, « n/d »), ligne 137 (verdict), ligne 195 (signatures : `almalinux:9`, `cosign tree` 0 entrée, relevé le 04/12), ligne 223 (plan de sortie). Le digest n'est pas épinglé : le relevé des digests des amorces reste sous accord nommé.

**Portée** : les réponses ne valent ni téléchargement, ni accord nommé, ni épinglage, ni installation, ni pod, ni écriture dans Zot.

**Recommandations** : docker.io, puis « À surveiller », chemin critique ; cadrage relu par le conseiller **avant l'écriture**.

**Réponse du propriétaire à la question 5** : « À surveiller (Reco.) », verbatim, reçue à 2026-12-05T11:07:41Z (même méthode). Inscrit en place au doc 04, lignes 78, 137, 195 et 223, à 2026-12-05T11:08:12Z. Le digest n'est pas épinglé.

## CentOS Stream 10 : quelle voie (préparé le 05/12/2026, à partir de 2026-12-05T12:10:51Z)

Lecture locale seulement : dépôt, journaux archivés et config gardée par J3 dans le cache de l'hôte. Après « Ce que tu préfères » du propriétaire, la session a choisi CentOS Stream avant les jalons de l'auto-amorçage ; le conseiller a relu ce choix **après son annonce et avant l'écriture**, avec le cadrage. Aucune question de verdict n'est posée ici : la question 8 porte sur la voie.

### Ce qui est lu

- **Image** : `quay.io/centos/centos:stream10`, index `sha256:abf577fc…`, manifeste amd64 `sha256:7425e78c…`, relevés le 04/12, non épinglés ([`j1-images.log`](j1-images.log)) ; `cosign tree` 0 entrée, 0 manifeste d'attestation (J1, P7).
- **Config** (`sha256:702e8d07…`, lue par J3, sha256 vérifié) : 6 étiquettes, dont `name` « CentOS Stream 10 Base Image », `vendor` « CentOS », `build-date` 20261130 et `io.buildah.version` 1.45.2 ; **aucune ne nomme un dépôt source** ([`j3-releve-passage2.log`](j3-releve-passage2.log), lignes 9 à 16).
- **Historique de la config**, lu le 05/12 dans la config gardée par J3 (non lu jusqu'ici) : 3 entrées. La première, du 2026-11-30T04:24:21Z, est une entrée d'**osbuild** (« input 'base' ») ; les deux suivantes, du 2026-12-01T01:27:14Z, ajoutent les étiquettes et la commande par buildah, avec le commentaire « FROM oci-archive ». La base est donc produite par osbuild, puis réétiquetée à partir d'une archive OCI.
- **Base** : l'annotation `org.opencontainers.image.base.digest` du manifeste (`sha256:db7fc115…`) dit qu'une base existe, **sans la nommer** : trou.
- **Piste, non une preuve** : J1 a listé 15 composes de Stream 10, du `20261120.0` au `20261204.0` ([`j1-sources.log`](j1-sources.log), ligne 36), sans écrire chaque nom. Qu'un compose du 30/11 porte cette base n'est pas établi.
- **Distribution** : `repomd.xml` de BaseOS signé le 30/11/2026 par la clé `…05B555B38483C65D`, venue d'une seule source, `www.centos.org` (J2, Q7r) ; composes publiés sur environ deux semaines (J1, P11).

### Pourquoi pas de grille

- La grille du doc 04 porte sur un projet. Ici, aucun projet n'est nommé : comme écrit à la question 4, sans amont **aucune grille n'est applicable**.
- Le précédent le plus proche est celui des **images Rocky** (doc 04, ligne 137) : source déclarée, errata publiés, security.txt signé, dépôts signés. **Écart** : ici, aucune source n'est déclarée. Ni `docker-debian-artifacts`, ni `AlmaLinux/container-images` ne s'appliquent.
- **Chemin critique** : sous A, l'image serait la base du bootstrap de mock ; quelle que soit la voie, un plan de sortie est exigé (doc 04, ligne 4).

### Question 8 : voie pour CentOS Stream 10

| Option | Effet |
|---|---|
| **Recherche de l'amont** (Recommandé) | Un jalon J4, écrit et prédit à sec : le compose du 30/11 et la définition de l'image. Les hôtes seront lus dans les journaux (J1 a joint `composes.stream.centos.org` et `quay.io`), jamais de mémoire, et feront l'objet d'un **accord nommé à part**. Plan de sortie : l'amorçage croisé |
| Amorçage croisé | Aucune image CentOS : une image Rocky 9 déjà en service installe la racine de Stream 10 par `dnf --installroot`, et le bootstrap de mock se passe d'image de la cible. **Écart à A**. Non mesuré, et plus exposé que le el9 vers el9 d'AlmaLinux : dnf 4 et rpm d'el9 pour une racine el10 ([`q-base-options.md`](q-base-options.md), option B). L'image Rocky deviendrait le repli des deux cibles rpm |
| Verdict sur l'inconnu | Une **décision** du propriétaire, pas une lecture : aucune grille n'est applicable |
| Hors de la matrice | La 16 garde trois cibles ; le seuil (README de la 16, ligne 3) et l'exigence B8 ([docs/01](../../../docs/01-exigences.md), ligne 17) ne sont plus tenus tels quels |

**Ce que chaque issue de la recherche changerait** :

| Issue | Suite |
|---|---|
| Dépôt de définition trouvé et relié à l'image | La grille du doc 04 s'applique ; question de verdict |
| Lien au compose seul | Lecture par le précédent Rocky (distribution, dépôts signés), avec l'écart « sans source déclarée » ; question de verdict |
| Rien | Décision du propriétaire (verdict sur l'inconnu) ou amorçage croisé ; nouvelle question |

**Portée** : la réponse ne vaut que la préparation à sec. Ni requête externe, ni accord d'hôte, ni téléchargement, ni verdict.

**Recommandation** : la recherche de l'amont, relue par le conseiller **avant l'écriture** : chacune de ses issues mène à un choix différent, et elle garde l'amorçage croisé comme plan de sortie.

**Réponse du propriétaire à la question 8** : « Rechercher l'amont (Reco.) », verbatim, reçue à 2026-12-05T12:18:19Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde). Pour la préparation à sec seulement : le jalon J4 sera écrit et prédit, puis ses hôtes demandés par un accord nommé à part. Ni requête, ni téléchargement, ni verdict.

## CentOS Stream 10 : verdict de l'image (préparé le 05/12/2026, à partir de 2026-12-05T13:53:04Z)

Lecture locale seulement : dépôt, journaux archivés de J1 à J5. Aucune requête externe. Le conseiller a relu le cadrage **avant l'écriture**. Il a remplacé les « trois trous » annoncés en J5 par une comparaison au précédent Rocky, appui par appui : l'écart est plus large que trois trous.

### Ce que J4 et J5 établissent, et leur portée

- **Image** : `quay.io/centos/centos:stream10`, index `sha256:abf577fc…`, manifeste amd64 `sha256:7425e78c…`, relevés le 04/12, **non épinglés** (étiquette mobile) ([`j1-images.log`](j1-images.log)).
- **Lien mesuré** : le digest du manifeste de l'archive `container-base` du compose `CentOS-Stream-10-20261130.0` est égal à `base.digest` de l'image ; le `diff_id` recalculé de sa couche est égal à celui que déclare la config de l'image ([`j5-predictions.md`](j5-predictions.md), T3 et T4).
- **Limites de J5** : `base.digest` et le `diff_id` sont des déclarations de l'image de quay.io sur elle-même ; sa couche n'a pas été tirée ; rien n'est signé dans ce qui a été lu ; l'archive et son `images.json` viennent du même hôte.
- **Portée** : le lien vaut pour **ce digest**. Un verdict porte sur le canal `quay.io/centos/centos:stream10`. Que les images suivantes soient bâties de la même façon (compose, puis buildah) est une **hypothèse**, non mesurée.
- **Rejouabilité** : le compose du 30/11 sortirait de la liste de l'éditeur vers le 14/12, si le glissement d'un compose par jour tient ([`j4-predictions.md`](j4-predictions.md), conservation lue à deux dates). Il restera le journal [`j5-relier.log`](j5-relier.log) dans git, et `index.json`, le manifeste et la config dans le cache de l'hôte, hors git.

### Face au précédent des images Rocky (doc 04, ligne 137), appui par appui

| Appui des images Rocky | Mesure pour CentOS Stream 10 | Lecture |
|---|---|---|
| Source déclarée (`sig_core/rocky-kiwi-descriptions`), activité mesurée (dernier commit, 8 auteurs sur 50 commits) | Aucune source déclarée. Le lien au compose (J5) dit **qui publie** la base, pas si sa définition est maintenue ni par combien de personnes | **manque** : contributeurs, employeurs et bus factor ne sont pas mesurables sans dépôt |
| security.txt signé | non relevé | **non établi** |
| Errata publiés | non relevé | **non établi** |
| Dépôts signés et vérifiés | `repomd.xml` de BaseOS valide, signé le 30/11/2026 par `…05B555B38483C65D` (J2, Q7r) ; clé d'une seule source (`www.centos.org`) ; fichier du miroir courant, pas du compose | **tenu**, avec ces deux limites |
| Images non signées (commun aux deux) | `cosign tree` : 0 entrée ; 0 manifeste d'attestation (J1, P7) | **manque**, comme pour Rocky |

**Substitut d'activité, pas le critère** : 15 composes listés à chacune des deux lectures, la liste glissant d'un compose par jour (J1 le 04/12, J4 le 05/12). Cela montre une publication quotidienne ; cela ne mesure ni contributeurs, ni employeurs, ni processus de sécurité.

Un seul des quatre appuis propres à Rocky est tenu ici (les dépôts signés), et l'image partage avec Rocky l'absence de signature.

### Règle « Risqué »

| Cas | Mesure |
|---|---|
| Aucune release depuis plus de 12 mois | sans objet : aucun projet nommé ; composes quotidiens |
| Projet archivé | sans objet |
| Mainteneur unique sans soutien | non établi : aucun dépôt à lire |
| Compromission non résolue | non recherchée |

**Aucun cas n'est mesurable.** « À surveiller » ne serait donc pas une lecture à la lettre : ce serait le **précédent Rocky, avec ses écarts**, comme pour AlmaLinux (« pas par la lettre seule »). Aucun relevé ne ferait passer l'image en « Sain » tant qu'elle n'est pas signée : aucun relevé préalable n'est proposé pour ce motif.

### osbuild : deux précédents divergent

- **debuerreotype** : le verdict a porté sur l'outil qui produit les images Debian (doc 04, ligne 137).
- **Rocky** : l'outil de construction des images Rocky **n'a pas d'entrée** au doc 04. Son nom n'est lu que dans celui du dépôt de la source déclarée, `sig_core/rocky-kiwi-descriptions` (doc 04, ligne 137 ; `sante-releves.log` de la 05, seule occurrence dans les relevés de santé de la 05, recherche du 05/12) ; l'outil lui-même n'a pas été relevé. Les images Rocky sont « À surveiller » sans verdict de leur outil de construction.
- **buildah** (1.45.2, deux entrées de l'historique, après celle d'osbuild) a une entrée : « Sain » (doc 04, ligne 130). Seul osbuild, dans la chaîne de l'image, n'en a pas.
- **README de la 16, ligne 52** : un projet sans entrée ne sert pas avant un verdict du propriétaire.

L'option recommandée **admet osbuild sans entrée, comme l'outil de construction des images Rocky** : c'est écrit dans l'option, pour que la réponse le couvre. La santé d'osbuild reste un relevé possible, avec son prix : un jalon prédit et des hôtes nommés, sous accord.

### Chemin critique et plan de sortie

Sous A, l'image serait l'amorce de la racine **et** la base du bootstrap de mock ([`q-base-options.md`](q-base-options.md), ligne 33) : chemin critique, plan de sortie exigé (doc 04, ligne 4). Plan : l'**amorçage croisé**. Une image Rocky 9 déjà en service dans la 05 installe la racine de Stream 10 par `dnf --installroot`, et le bootstrap de mock se passe d'image de la cible. Limites :
- non mesuré ;
- plus exposé que le el9 vers el9 d'AlmaLinux : dnf 4 et rpm d'el9 pour une racine el10 ([`q-base-options.md`](q-base-options.md), option B) ;
- l'image Rocky deviendrait le repli des **deux** cibles rpm (AlmaLinux et CentOS) : une concentration, elle-même « À surveiller » et non signée (doc 04, lignes 137 et 194).

### Question 9 : verdict de l'image CentOS Stream 10 au doc 04

| Option | Effet |
|---|---|
| **« À surveiller », chemin critique, par précédent, appuis partiels** (Recommandé) | Précédent Rocky avec ses écarts écrits (source non déclarée, sécurité et errata non relevés, clé d'une seule source, image non signée). **osbuild admis sans entrée, comme l'outil de construction des images Rocky** (buildah est « Sain », ligne 130). L'amorce native reste celle de A ; plan de sortie : l'amorçage croisé, non mesuré |
| Pas d'image CentOS | L'amorçage croisé sert dès maintenant : écart à A, el9 vers el10 non mesuré ; l'image Rocky devient le repli des deux cibles rpm. Aucun verdict d'image à inscrire |
| Relever d'abord osbuild | Un jalon de plus, prédit à sec, hôtes nommés sous accord ; le verdict de l'image vient ensuite. Ne mènerait pas à « Sain » (image non signée) ; ne change le choix que si osbuild tombait en « Risqué » (précédent de debuerreotype) |
| « Risqué » | Aucun cas mesuré : ce serait une décision, pas une lecture. Repli par l'amorçage croisé, non mesuré |

**Inscription prévue, après la réponse seulement, en place pour garder les 243 lignes du doc 04** : ligne 137 (verdict, additif), ligne 195 (signatures : `centos:stream10`, `cosign tree` 0 entrée, 0 attestation, relevé le 04/12), ligne 223 (plan de sortie). **Rien en ligne 78** : aucun dépôt n'est nommé. Le digest n'est pas épinglé : le relevé des digests des amorces reste sous accord nommé.

**Portée** : la réponse ne vaut ni téléchargement, ni accord nommé, ni épinglage, ni installation, ni pod, ni écriture dans Zot.

**Recommandation** : « À surveiller », chemin critique, par précédent, appuis partiels ; cadrage relu par le conseiller **avant l'écriture**. La première option tient la matrice à quatre cibles sous A ; les écarts restent écrits au doc 04, et osbuild y est nommé comme admis sans entrée.

**Réponse du propriétaire à la question 9** : « À surveiller (Reco.) », verbatim, reçue à 2026-12-05T14:04:00Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde). La question a été posée après la retouche `54016222`, faite sur la relecture du conseiller (après `114a37bc`). Inscrit en place au doc 04, lignes 137, 195 et 223, à 2026-12-05T14:04:04Z ; rien en ligne 78. osbuild est admis sans entrée par cette décision. Le digest n'est pas épinglé.
