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
