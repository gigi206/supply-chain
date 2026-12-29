# Brique 16 : matrice complète (ouverte le 04/12/2026, close le 29/12/2026 avec un écart : seuil non atteint)

Seuil (README racine, ligne 136) : « debian-12, ubuntu-24.04, alma-9, centos-stream-10 ; EL8 documenté ». Estimation : 4 pw (règle des 2× : 8 pw).

## Ouverture

Ouverte le 04/12/2026 sur « Brique 16 (Recommandé) », verbatim. C'est la réponse du propriétaire, reçue à 2026-12-04T22:00:45Z (heure du message dans le journal de la session, tronquée à la seconde), à la question « Quel chantier ouvre-t-on après la brique 15 ? (Le choix ne vaut que la préparation à sec : aucun téléchargement, aucune VM touchée.) ».

Choix proposés :
- la 16, recommandée, avec une recommandation relue par le conseiller ;
- le chantier « une seule VM », avec son prix (README de la 15, ligne 191).

La 13b est restée hors des choix, car elle est en attente sur la parole du propriétaire.

Cette réponse choisit la brique et un **cadrage à sec**, rien de plus. Elle ne vaut :

- ni téléchargement, ni requête externe ;
- ni installation ;
- ni VM, ni action sur une VM ;
- ni pod, ni Job dans le cluster ;
- ni signature ;
- ni écriture dans le vrai Zot ;
- ni mise en service.

Elle ne tranche aucun des points ouverts plus bas. Le chantier « une seule VM » n'est ni retenu ni abandonné ; s'il vient après la 16, il devra aussi réécrire les cibles de la 16.

Le temps passé est relevé dans [`chrono.tsv`](resultats/chrono.tsv), pour que la règle des 2× puisse être jugée.

## Le seuil à la lettre, face à l'existant (lu, non mesuré ici)

| Seuil | État lu sur cette branche | Source |
|---|---|---|
| Exigence B8 | « Bit-identique sur rocky-9 et debian-13 (2b-2), puis debian-12, ubuntu-24.04, alma-9 et centos-stream-10 (2c). Signés en OpenPGP avec attestation de lien ». Briques citées : 05, 06, 09, 16 | [docs/01](../../../docs/01-exigences.md), ligne 17 |
| rocky-9 et debian-13 | **Faits en 2b-2.** rpm par mock dans un pod Kata (brique 05, close le 24/11) ; deb par sbuild et mmdebstrap (brique 06, close le 19/11) ; signature OpenPGP et attestation de lien (brique 09, close le 19/11) | [docs/03](../../../docs/03-validation-briques.md), lignes 29 à 31 |
| debian-12, ubuntu-24.04, alma-9, centos-stream-10 | **Aucun build.** Aucun dossier, aucune image de base, aucune fermeture dans le dépôt | — |
| « EL8 documenté » | **Non défini.** Le doc 00 conclut que « EL8 sera reproductible « au mieux » » (macros de reproductibilité de rpm absentes en 4.14) ; B1 dit « EL8 au mieux, avec les écarts documentés ». Ce que « documenté » demande (une lecture, ou un build avec ses écarts mesurés) n'est écrit nulle part | [doc 00](../../../docs/00-etude-existant.md), lignes 194 à 200 ; [docs/01](../../../docs/01-exigences.md), ligne 10 |
| Porte | B6 : la porte bloque la « non-reproductibilité hors EL8 » ; le doc 02 dit qu'EL8 « n'est pas mis automatiquement à 0 » | [docs/01](../../../docs/01-exigences.md), ligne 15 ; [doc 02](../../../docs/02-architecture.md), ligne 208 |

## Ce que les briques closes laissent à la 16 (lu, non adopté)

- **Sources de paquets** : l'[ADR 0002](../../../docs/adr/0002-snapshots-distro.md) couvre **Rocky 9.7 seulement** (ligne 57) : « Alma, CentOS Stream, Debian et Ubuntu ne sont pas couverts ». Le deb se résout contre un instantané daté de `snapshot.debian.org`, puis seule la fermeture compte (ligne 17).
- **AlmaLinux** : écartée de la brique 05 « faute de verdict dans docs/04 » ([ADR 0001](../../../docs/adr/0001-runtime-isolation.md), ligne 344).
- **Signature** : la brique 09 note que les cibles 2c ont leurs propres vérificateurs (rpm-sequoia, gpgv, apt 2.x), non relevés ([README de la 09](../09-openpgp-signing/README.md), ligne 147).
- **Images de base** : le doc 04 n'a d'entrée que pour les images Rocky et Debian (lignes 78, 194 et 195), toutes deux sans signature trouvée.
- **Phase 4** : la matrice complète revient sur le projet réel, Traefik (README racine, ligne 105). La 16 porte sur sample-app, comme les 05 et 06 ; c'est une lecture de la session, non écrite.

## Points qu'aucun document ne fixe

Ces points sont ouverts. Aucun n'est tranché ici, et la session n'y propose aucun seuil.

1. **Ressources : la matrice tient-elle sur le laptop ?** Rien ne le montre encore. Lu sur l'hôte le 04/12 à 15:30:37Z (`free -g`, sans journal archivé, avant K4 de la 15) : 16 processeurs, 61 Gio de mémoire, dont 14 Gio disponibles et 11 libres (corrigé le 04/12 : « 61 Go, dont 11 Go disponibles » mélangeait les unités et les colonnes). Lu à la fin de la 15 : 8,85 Go libres sur `/` de `sc-stockage`. Quatre cibles ajoutent quatre images de base, quatre fermetures et leurs archives dans Zot. Le premier déblocage à proposer, s'il en faut un, est la purge des images laissées par la 15 (environ 4,46 Go, sudo sur la VM), pas une refonte des VM. **Constat lu le 04/12** ([place sur `sc-stockage`](resultats/p1-place-sc-stockage.md), lecture locale, ordre de grandeur non mesuré) : au moins 2,7 Go dans Zot pour les quatre cibles, plus deux images de build rpm de taille non trouvée ; inconnus : le reste de la base grype et le coût des itérations (environ 2,4 Go en trois jours sur la dernière période) ; marge non établie. **Constat lu ensuite** ([`sc-build` et mémoire](resultats/p1-sc-build-memoire.md)) : mémoire déclarée de 28 Gio pour les trois VM ; builds en séquence, donc pas de mémoire en plus tant que le point 5 ne demande pas de parallélisme ; `sc-build` à environ 13,8 Go libres sous `/var/lib` au dernier relevé (J9 de la 17), un build rpm ayant pris environ 0,46 Go une fois ; images de build sur `sc-build` non relevées.
2. **Verdicts du doc 04** pour ce que la 16 introduit : distributions et images de base d'AlmaLinux, de CentOS Stream, d'Ubuntu et de Debian 12, et leurs outils s'ils diffèrent de ceux de la 05 et de la 06. Un projet sans entrée ne sert pas avant un verdict du propriétaire.
3. **Sources de paquets par cible** : instantanés ou dépôts versionnés pour Debian 12, Ubuntu 24.04, AlmaLinux 9 et CentOS Stream 10. Leur forme, leur durée de conservation et leurs signatures ne sont pas lues. CentOS Stream est une distribution continue : ce qu'on y fige est à dire.
4. **Ce qui est construit** : sample-app en rpm et en deb, sur le modèle des 05 et 06, et la chaîne Go de chaque cible (Go de la distribution, ou Go amont comme les 07c et 07d).
5. **« Bit-identique »** : deux builds par cible, comme pour les 05 et 06, ou davantage (rejeu indépendant de la 10).
6. **« EL8 documenté »** : une lecture des écarts, ou un build EL8 avec ses écarts mesurés. Quelle distribution EL8, et sous quel verdict du doc 04.
7. **Signature et lien** : rpm, deb et dépôts signés comme à la 09, avec les vérificateurs propres à chaque cible.
8. **Audit dans Grafana** : les builds de chaque cible doivent y être consultables (exigence du propriétaire).
9. **ADR** : aucun ADR n'est attaché à la 16 dans l'index ; un additif à l'ADR 0002 (sources) ou à l'ADR 0001 (isolation des builds) sera peut-être nécessaire.

**La porte reste hors de cette brique.**

## Accords nommés que la suite demandera

Chaque étape fera l'objet d'une question à part :

- requêtes externes (relevés de santé, lectures aux tags, instantanés) ;
- téléchargement des images de base et des paquets ;
- toute installation, toute action sur une VM (purge comprise) ;
- pods et Jobs dans le cluster ;
- signature avec une clé du PoC ;
- écriture dans le vrai Zot ;
- mise en service.

## J1 fait le 04/12/2026 : relevé à distance, en lecture seule

**Fait** sur « Lancer J1 (Recommandé) » (réponse à 2026-12-04T22:10:31Z), passage de 22:12:49Z à 22:13:24Z, code 0 ; résultats face à P1-P12 dans [`j1-predictions.md`](resultats/j1-predictions.md). Aucune signature trouvée par `cosign tree` sur les cinq images ; sources toutes signées (non vérifiées) ; aucune santé relevée pour CentOS Stream ni pour la base Ubuntu (hors GitHub) ; écart : `github.com` et `hub.docker.com` nommés par le mode verbeux de crane, hors liste accordée.

### Gestes de J1

Rien n'est installé ni exécuté depuis l'extérieur. Prédictions, gestes et hôtes nommés un par un : [`j1-predictions.md`](resultats/j1-predictions.md), écrites avant la question.

1. **Amont des images officielles et santé** : `docker-library/official-images` lu par `gh api`, puis `releve_depot` (repris de la 14) et Scorecard sur les dépôts GitHub trouvés.
2. **Images de base** : manifestes, attestations et annotations, par `crane` et `cosign tree`, sans lire de blob.
3. **Sources** : forme des instantanés ou des dépôts de chaque cible, lue sur leurs fichiers d'index (`InRelease`, `repomd.xml` et leur signature), gardés en cache hors de git ; vérification des signatures laissée à J2.

Les points 1 à 9 restent ouverts. Ils se tranchent après J1, avec le propriétaire, en commençant par le point 1.

## J2 préparé à sec le 04/12/2026 : signatures des sources et `noble-updates` à deux dates

Sur « Préparer J2 à sec » (réponse à 2026-12-04T22:39:47Z), qui ne vaut que la préparation. Prédictions Q1 à Q10, ancres et hôtes nommés un par un : [`j2-predictions.md`](resultats/j2-predictions.md), écrites avant la question, relecture du conseiller faite avant l'écriture.

- **Part A, locale** (Ubuntu avec le trousseau de l'hôte, témoin négatif) : **faite** le 04/12 à 22:44:38Z, sans réseau, code 0 ; Q1 et Q2 tenues : signature valide par `…871920D1991BC93C`, copie altérée refusée.
- **Part B, réseau** : **faite**, variante réduite, sur « Réduite (Recommandé) » (réponse à 2026-12-04T22:51:56Z, cinq hôtes nommés), de 22:53:09Z à 22:53:11Z, code 0. Q3 à Q10 tenues : les trois signataires de bookworm ancrés ; AlmaLinux et CentOS Stream valides par une clé d'une seule source (limite) ; `noble-updates` honore l'horodatage à deux dates, sans `Valid-Until`. La couche d'image de Stream 10 est sortie de J2 (hôte de stockage de `quay.io` jamais relevé).
- Deux des trois signataires de l'`InRelease` de bookworm sont déjà ancrés par le banc OBS ; le troisième, AlmaLinux et CentOS Stream ne le sont pas.

## Base des images de build : question préparée à sec le 04/12/2026

Après le « continue » du propriétaire, lu comme « préparer à sec la question suivante ». Options A, B et C dans [`q-base-options.md`](resultats/q-base-options.md), écrites avant la question ; la relecture du conseiller a eu lieu avant l'écriture. Les 05 et 06 suivent un modèle hybride : racine reconstruite depuis les dépôts signés, image amont épinglée en amorce ; côté rpm, `rockylinux:9.7` sert en plus de base au bootstrap de mock. Rien n'est téléchargé.

**A retenue à sec** sur « A, amorce native (Reco.) » (réponse à 2026-12-04T23:04:39Z) : racine reconstruite depuis les dépôts signés, une amorce native épinglée par cible. Elle ne vaut ni téléchargement ni verdict ; les quatre images demandent un verdict au doc 04 avant usage (point 2).

## Point 2 : relevé J3 préparé à sec le 04/12/2026

Après le « continue » du propriétaire. La relecture du conseiller a eu lieu avant l'écriture. La santé de deux images sur quatre n'est pas mesurée (Ubuntu, CentOS Stream), et J1 n'a pas lu `debuerreotype/debuerreotype`, sur lequel porte l'échéance du 09/12/2026 (doc 04, ligne 137). Les verdicts ne sont donc pas posés. J3 relève d'abord ce qui manque, sur trois hôtes à nommer dans l'accord : `api.github.com`, `quay.io` et `git.launchpad.net` ([prédictions](resultats/j3-predictions.md)). Les distributions et les outils propres aux cibles restent « non relevés ». Le choix entre `docker.io/library/almalinux` et `quay.io/almalinuxorg/almalinux` sera posé à part.

**J3 fait** le 04/12/2026 (« Lancer J3, 3 hôtes (Reco.) », réponse à 2026-12-04T23:11:23Z ; passage de 23:13:18Z à 23:14:08Z, code 0 ; [résultats](resultats/j3-predictions.md)). Seuls les trois hôtes accordés ont été joints.
- **debuerreotype** : la dernière release est toujours la 0.17 du 08/12/2025. Un seul auteur sur 90 jours, 100 fusions sur 100 par un même compte, aucun commit depuis le 08/09/2026. Sans nouvelle release, il passe en « Risqué » le 09/12/2026, comme annoncé par le doc 04.
- **`docker-debian-artifacts`** : il publie toujours (8 branches `dist-*` au 23/11/2026). Le « 0 commit » de J1 tenait à la branche lue.
- **Ubuntu** : la branche `noble-24.04` d'`ubuntu-base` compte 3 commits depuis le 05/09/2026, et 5 auteurs sur sa page. L'image vient de l'étiquette `dist-noble-amd64-20261120.1-0816ddea` (lu sans réseau dans `library/ubuntu`), dont le lien avec cette branche n'est pas établi.
- **CentOS Stream** : le geste n'a pas été fait. Le script demandait un digest de config tronqué (faute de recopie, trouvée par la relecture du conseiller après d5fb2964), et son 404 ne mesure rien. Reprise faite (« Reprendre G2 (Reco.) », 23:18:41Z ; quay.io et cdn01.quay.io) : 6 étiquettes (« CentOS Stream 10 Base Image », vendeur CentOS, Buildah 1.45.2), aucune ne nomme de dépôt source. L'amont reste inconnu.
- **AlmaLinux sur quay.io** : lu à la reprise, 0 étiquette ; l'image ne dit rien de son origine. Si elle a le même contenu que `docker.io/library/almalinux:9`, ce n'est pas établi.

Aucun verdict n'est posé par J3. La suite est une grille, puis une question par verdict.

**Verdict de debuerreotype inscrit** ([grille](resultats/verdict-j3.md), relue par le conseiller avant l'écriture et après `3e5abbda`) : « Risqué au 09/12 (Reco.) », réponse du propriétaire à 2026-12-04T23:32:16Z ; inscrit en place au doc 04, ligne 137. Debuerreotype est « Risqué » le 09/12/2026 sans pondération ; seul un relevé montrant une nouvelle release le lèverait. Aucune image de debuerreotype n'est prise pour un nouvel usage. L'amorce trixie des 06 et 07d n'est pas modifiée. **Son plan de sortie** ([options](resultats/q-amorce-trixie.md), relues par le conseiller avant l'écriture) : « Auto-amorçage (Reco.) », réponse à 2026-12-05T12:03:18Z, à sec, viabilité non mesurée, chantier à part hors du budget de la 16 ; « Passages seuls (Reco.) », réponse à 2026-12-05T12:04:12Z : après le 09/12, les passages qui tirent l'amorce sont interdits jusqu'à la fin de l'auto-amorçage, les images déjà bâties restent admises. Inscrit au doc 04, ligne 224. **Amorce de Debian 12 sous A** : « sbuild-debian13 (Reco.) », réponse à 2026-12-04T23:33:16Z, à sec. L'image du constructeur de la 06, qui porte mmdebstrap 1.5.7 dans sa racine, remplace `debian:bookworm-slim` ; écart à « amorce native » ; mmdebstrap de trixie pour bookworm et le digest à employer ne sont pas mesurés. **Image Ubuntu** : « À surveiller (Reco.) », réponse à 2026-12-05T09:28:29Z ; inscrite « À surveiller, chemin critique » au doc 04 (lignes 137, 195, 223), plan de sortie `sbuild-debian13` comme amorce de noble, non mesuré ; digest non épinglé. **Image AlmaLinux** : registre « docker.io (Reco.) », réponse à 2026-12-05T10:31:20Z, à sec ; verdict « À surveiller (Reco.) », réponse à 2026-12-05T11:07:41Z ; inscrite « À surveiller, chemin critique » au doc 04 (lignes 78, 137, 195, 223), par le précédent de `docker-debian-artifacts` (deux cas de « Risqué » non écartés) ; plan de sortie : amorce Rocky 9 en service, non mesuré ; digest non épinglé. **CentOS Stream 10** : aucune source déclarée ; la base de l'image vient d'osbuild (30/11), réétiquetée par buildah depuis une archive OCI (historique de la config gardée par J3) ; aucune grille applicable. Voie « Rechercher l'amont (Reco.) », réponse à 2026-12-05T12:18:19Z : J4 fait le 05/12 sur « Complète, 2 hôtes (Reco.) » (12:32:53Z ; passage de 12:38:31Z à 12:38:42Z, code 0 ; [résultats](resultats/j4-predictions.md)) : l'archive OCI `container-base` du compose du 30/11 est la seule voisine compatible, mais aucun digest de l'image ne figure dans les métadonnées : **candidat non relié** ; la recherche de code n'a rien trouvé qui porte la chaîne exacte. J5 fait le 05/12 sur « L'archive seule (Reco.) » (13:07:52Z ; passage de 13:13:16Z à 13:13:22Z, code 0 ; [résultats](resultats/j5-predictions.md)) : le digest du manifeste de l'archive est égal à `base.digest`, et son `diff_id` recalculé à celui de quay.io : **l'image est reliée au compose `CentOS-Stream-10-20261130.0`** ; archive effacée après lecture. Question 9 de verdict préparée à sec le 05/12 ([grille](resultats/verdict-j3.md), relue par le conseiller avant l'écriture) : comparée au précédent Rocky appui par appui, un seul des quatre appuis propres à Rocky est tenu (dépôts signés) ; aucun cas de « Risqué » mesurable ; osbuild sans entrée, comme l'outil de construction des images Rocky (buildah « Sain »). Recommandation : « À surveiller », chemin critique, par précédent, appuis partiels ; plan de sortie : amorçage croisé par une image Rocky 9, non mesuré. **Réponse : « À surveiller (Reco.) »** (2026-12-05T14:04:00Z) ; inscrit en place au doc 04, lignes 137, 195 et 223 (14:04:04Z) ; osbuild admis sans entrée ; digest non épinglé.

**Chantier d'auto-amorçage**, hors du budget de la 16 : dossier [`auto-amorcage/`](auto-amorcage/), chrono à part, [estimation](auto-amorcage/estimation.md) écrite le 05/12 (22 h, seuil 44 h ; jalons G1, V, O, C, R, Z ; témoin V0 au choix, daté : au plus tard le 09/12). G1, graine du rejeu (`sbuild-debian13@627a3614` gardée hors de Zot avant le 09/12), **fait** le 05/12 sur « Image et provenance (Reco.) » (19:47:44Z), 0 écart : [résultats](auto-amorcage/g1-predictions.md). Graine, `.att` et `.sig` gardés hors de Zot ; les trois autres digests cités ne sont plus servis. **V, viabilité, fait** le 05/12 (« V, V0 si écart (Reco.) », 20:34:11Z ; relance « Relancer, 2 reprises (Reco.) », 20:51:44Z), 0 écart : la graine rebâtit `627a3614` au bit près ([résultats](auto-amorcage/v-predictions.md)) ; V0 non joué. O (second vérificateur OpenPGP) **fait** le 05/12 sur « Graine (Reco.) » (21:18:03Z ; [question](auto-amorcage/o-question.md)) : le second passage de vérification se fera dans la graine, mise en œuvre en C. C (cascade) **cadré** le 05/12 ([cadrage](auto-amorcage/c-cadrage.md)) : anciennes tâches retirées de la liste après R, fermeture rejouée, graine sous `plateforme/graines/sbuild-debian13` (réponses de 21:47:02Z et 22:01:11Z) ; C à 12 h, total 24 h. C1 **fait** le 05/12 sur « Écrire (Reco.) » (22:18:21Z ; [résultats](auto-amorcage/c1-predictions.md), 0 écart) : graine servie sous `plateforme/graines/sbuild-debian13`, `.sig` et `.att` vérifiés par cosign à ce chemin. C2 **fait** le 05/12 (« Lancer les pods (Reco.) », 22:50:31Z ; « Signer et pousser (Reco.) », 23:04:18Z ; [résultats](auto-amorcage/c2-predictions.md), 0 écart) : deux tâches signées avec la graine pour image, fichiers sous [`auto-amorcage/taches/`](auto-amorcage/taches/), bundles `tekton/tasks/prefetch-deb@0af5fd86…` et `tekton/tasks/construire-builder@4a50d537…`. C3 **fait** le 06/12 (« Signer et pousser (Reco.) », 16:34:05Z ; [résultats](auto-amorcage/c3-predictions.md), 0 écart) : pipelines `builder-sbuild` et `prefetch-deb-sample-app` re-signées avec ces tâches, fichiers sous [`auto-amorcage/pipelines/`](auto-amorcage/pipelines/), bundles `tekton/pipelines/builder-sbuild@4e91e6d9…` et `tekton/pipelines/prefetch-deb-sample-app@5cdee245…`. C6 **fait** le 06/12 (« Lancer C6 (Reco.) », 19:46:07Z ; [résultats](auto-amorcage/c6-predictions.md), 1 écart de prédiction) : fermeture rejouée par la nouvelle pipeline, **`e47f8719…` reproduite** ; la provenance nomme la graine `builds/builders/sbuild-debian13@627a3614` (nom tenu par le nœud, même digest). R **fait** le 06/12 (« Lancer R (Reco.) », 20:29:04Z ; [résultats](auto-amorcage/r-predictions.md), 0 écart) : la nouvelle pipeline `builder-sbuild` **reconstruit `627a3614…`** au bit près, PipelineRun signé, provenance vérifiée par cosign ; les deux conditions du retrait des anciennes tâches sont remplies. C4 et C5 : banc à sec tenu (31 OK, 0 KO, [`auto-amorcage/c45-predictions.md`](auto-amorcage/c45-predictions.md)) ; liste de la porte (`0af5fd86`, `4a50d537` à la place de `4dac0609`, `ee7e49ac`), tests et rejeu **appliqués dans le dépôt** (« Appliquer (Reco.) », `c1342317`) ; **liste posée** dans la ConfigMap de la porte le 06/12 (« Poser (Reco.) » ; [`auto-amorcage/pose-predictions.md`](auto-amorcage/pose-predictions.md) : même verdict avant et après sur le deb en service, patch retrouvé dans Loki au second relevé) ; **OpenPGP fait** le 06/12 (« Lancer (Reco.) », « Appliquer (Reco.) » ; [`auto-amorcage/openpgp-predictions.md`](auto-amorcage/openpgp-predictions.md)) : `repetition` dans la couche racine de la graine, 12 OK, 1 KO de forme (R-4, gpgv à version vide), `variante_openpgp` du rejeu passée à la graine. **Chantier CLOS** le 06/12 (« Clore, réserves (Reco.) » ; [`auto-amorcage/z-cloture.md`](auto-amorcage/z-cloture.md)) : 12 réserves, en tête le rejeu réel non joué depuis C5 ; la brique 16 reste ouverte.

## Additif du 07/12/2026 : point 1 relu, cadrage d'une première cible (à sec)

Sur le « continue » du propriétaire (2026-12-07T08:08:23Z), qui ne vaut que la préparation à sec. Direction relue par le conseiller avant l'écriture. Les lignes 42, 44 et 51 ne sont pas réécrites ; elles sont périmées sur trois points :

- **ligne 42** : AlmaLinux a maintenant un verdict au doc 04 (« À surveiller », 05/12) ;
- **ligne 44** : les images Ubuntu, AlmaLinux et CentOS Stream ont maintenant leurs entrées au doc 04 ;
- **ligne 51** : la purge des images de la 15 est faite (06/12, 4,396 Go rendus).

**Point 1** ([relu le 07/12](resultats/p1-marge-0712.md)) : il reste 5,89 Go sous l'alerte à 0,8. Si l'on retire la croissance de Loki jusqu'à 30 jours (environ 4,1 Go) et la borne basse des quatre cibles (2,7 Go), on obtient **−0,9 Go**. C'est une **extrapolation**, avant même la base Grype, les images de build rpm et les itérations : **l'addition ne tient pas**. Le point 1 se ramène aux deux décisions déjà en attente, la rétention de Loki et la taille du disque de `sc-stockage`. Il ne bloque pas une première cible (environ 0,97 Go pour une cible deb).

**Première cible** ([cadrage](resultats/d12-cadrage.md)) : Debian 12 est la seule cible qui se prépare sans nouvelle image externe à tirer. Trois inconnues :

- mmdebstrap de trixie vers bookworm n'est pas mesuré ;
- le signataire `F8D2585B8783D481` n'a pas d'ancre dans le dépôt ;
- l'image décidée (« `sbuild-debian13` de la 06 ») n'a pas de digest, et le constructeur de la 06 n'est plus servi. La graine `627a3614` a la même racine ; faute d'autre option réelle, la session la retient pour la préparation à sec de Debian 12 seulement. Le propriétaire peut refuser.

**Inventaire complet à HEAD** (`d12-inventaire.py`, retouché après relecture) : les règles de la porte, la 09 et la 20 prennent pour clé les **noms** des tâches et des dépôts, pas la suite. Garder ces noms n'est pas exclu par ces clés, mais la cohabitation avec la chaîne trixie n'est pas lue (dépôt apt de la 09, même version sous les mêmes dépôts, `verifier_deb.py`, attendus de la 20). De nouveaux noms toucheraient la porte, qui reste hors de cette brique. Écart : 4 fichiers hors de `poc/bricks` sont tombés HORS CLASSE ; ils ont été lus après coup. Envoi 1 (question 08:28:40Z, réponses 08:33:07Z) : disque « **Agrandir (Reco.)** » (le choix seul ; taille et action sur la VM en accord nommé à part), cible « **Debian 12 (Reco.)** » (préparation à sec ; graine `627a3614` pour amorce). La rétention de Loki n'est posée que si le disque est refusé ; sinon D13 (a), soit 30 jours, reste en vigueur. Sans la 16, l'alerte du disque peut être franchie dès environ 8,7 jours après le 06/12, ou jamais selon le palier de Grype (extrapolation). Rien n'est lancé sur le cluster.

**Temps de la 16, hors chantier d'auto-amorçage** : borne haute de **6 h 32 min 5 s**, pauses comprises. Elle couvre deux plages : du 04/12 à 22:00:45Z (réponse d'ouverture) au commit `bd8160ce` (23:33:35Z), puis du 05/12 à 09:05:28Z (« Continue », journal de la session) au commit `b5c471c4` (14:04:43Z). Le temps de ce jour s'y ajoute (lignes du [chrono](resultats/chrono.tsv)). C'est loin de l'estimation de 4 pw et du seuil de 8 pw. Le chantier d'auto-amorçage (6 h 7 min 28 s) a son propre budget.

## Agrandissement du disque de `sc-stockage`, fait le 07/12/2026

Le propriétaire a répondu « **Lancer, 40G (Reco.)** » et « **vm.sh aussi (Reco.)** » à 09:22:41Z. L'accord a été préparé à sec, avec ses prédictions et ses tolérances : [`ag-predictions.md`](resultats/ag-predictions.md). Le script [`ag-agrandir.sh`](ag-agrandir.sh) a été relu par le conseiller et retouché avant tout lancement.

**Passage à chaud, de 09:27:40Z à 09:27:48Z, code 0 à chaque étape. Rien n'a été arrêté.**

- **AG-1 à AG-9 tenues** (AG-8 et AG-9 lues dans Grafana à 09:32:53Z : ratio 0,4649 dans Prometheus, lignes de `growpart` et `resize2fs` dans Loki ; le geste `virsh` de l'hôte n'y laisse aucune trace) :
  - `/` passe de 30 032 à 40 110 Mio ;
  - le ratio d'occupation passe de 0,6208 à 0,4649 ;
  - la marge sous l'alerte passe de 5,64 à 14,09 Go ;
  - les services et les dépôts de Zot sont inchangés ;
  - l'allocation sur l'hôte n'a pas bougé (+3,6 Mo).
- **Prix sur l'hôte** : surengagement de 10,1 Go au pire, sur un `/` d'hôte que rien ne surveille.
- **`vm.sh`** crée désormais `sc-stockage` à 40G. L'ADR 0001 (ligne 120) est mis à jour.

## Relevé de l'index de bookworm, fait le 07/12/2026

Accord « Lancer le relevé (Reco.) » (2026-12-07T09:49:21Z). [Prédictions et résultats](resultats/d12-releve-predictions.md) ; script [`d12-releve.sh`](d12-releve.sh), en trois étapes (`cles`, `reseau`, `lecture`), éprouvé hors réseau avant le passage.

- **R1 à R12 tenues.** Un seul hôte, `snapshot.debian.org`, 8 requêtes. `main` au 05/11, égal à J1, avec trois signatures valides ; rétroportages au 06/12, avec deux signatures valides.
- **Go** : 1.19 dans `main` et 1.23.5 au plus dans les rétroportages, sous la 1.24 qu'exige `go.mod`. Bookworm n'offre donc aucun plan de sortie à Go amont. La variante compilera avec Go amont, comme la 07d.
- **Verrou** : à résoudre à nouveau. 30 des 158 noms sont absents, et seules 8 lignes sont identiques.
- **Paquet** : debhelper 13.11.4 et nodejs 18.20.4 sont présents. L'effet de cette version de nodejs n'est pas lu.
- **Dossiers** : `16/d12` et `16/j2/d12-gnupg` sont gardés jusqu'à la fin du dessin des tâches.
- **Suite, à sec** : dessin des variantes de tâches, noms gardés ou non.

## Variantes de tâches bookworm, dessinées à sec le 07/12/2026

Sur le « continue » de 2026-12-07T10:13:21Z : [dessin](resultats/d12-dessin.md), lectures locales seulement, rien de lancé.

- **Noms gardés** : la porte s'accroche aux noms des tâches et reste hors de cette brique. Les variantes s'ajoutent sous les mêmes clés de `taches.yml`. Limite : la porte ne distingue pas la suite.
- **Copies figées de la suite**, sur le modèle de C2 : 6 lignes pour `prefetch-deb`, 2 pour `construire-deb`.
- **Constructeur** : racine trixie, chroot bookworm, depuis deux miroirs. Témoin à prédire : la couche racine égale à `999a0ae4`.
- **Levé** : les trois signataires de bookworm sont dans le trousseau apt de la graine (inconnue 2 du cadrage, pour l'apt extérieur). Go amont est statique.
- **Deux questions indépendantes** : l'origine des listes (résolution hors ligne ou build en réseau) et le rangement des produits (mêmes dépôts ou nouveaux). Recommandations : A1 (hors ligne) et B2 (nouveaux dépôts, un produit par cible). Le rangement vaudra précédent pour les trois autres cibles.
- **Réponses** (2026-12-07T10:32:58Z) : « Hors ligne (Reco.) » et « Nouveaux dépôts (Reco.) », préparation à sec seulement.
- **Avant T** : la question du verdict du doc 04 pour bookworm (`oldstable`) et nodejs 18.

## L1 : liste du chroot bookworm, faite le 07/12/2026

Accords « Sans crochet (usrmerge) » (10:39:02Z) et « Relire puis lancer » (10:42:25Z). [Prédictions et résultats](resultats/d12-l1-predictions.md) ; script [`d12-l1.sh`](d12-l1.sh). Simulation par mmdebstrap de la graine, sur l'hôte, sans réseau ni sudo.

- **Témoin tenu** : la simulation de trixie donne exactement les 122 paquets du vrai chroot de `627a3614`.
- **Liste écrite** : [`debian12/chroot-bookworm.txt`](debian12/chroot-bookworm.txt), 141 paquets, 107 207 816 octets (version à une source, `63e9824d`, remplacée par L1b).
- **Écart L1-10** : 141 au lieu de 140 au plus, prévu par extrapolation. Il s'explique par les noms (`usrmerge`, `gpgv`, piles Kerberos et GnuTLS) et n'est pas corrigé.
- **Passage 1** : liste non écrite, à cause d'un défaut de condition du script, corrigé avant le passage 2.
- **Suite** (retouchée le 07/12) : les verdicts sont posés (voir la section suivante). La liste a été refaite sur deux miroirs, `main` et `bookworm-security` (L1b, section suivante).

## L1b : liste du chroot bookworm sur deux miroirs, faite le 07/12/2026

Suite de « Ajouter -security (Reco.) » (11:24:47Z), lancée sous l'accord permanent du 18/11. [Prédictions et résultats](resultats/d12-l1b-predictions.md) ; script [`d12-l1b.sh`](d12-l1b.sh), frère de `d12-l1.sh`.

- **50 cas, 0 écart** (12:16:12Z à 12:16:28Z) ; le témoin trixie tient de nouveau.
- **Liste** : les mêmes 141 noms ; les 18 paquets corrigés sont pris dans `-security` (chemins `pool/updates/main/`). La liste fait 107 382 124 octets, avec le sha256 `66cb6aec…`, comme prédit.
- **Versions égales** : 8 paquets ont la même version dans les deux sources, avec le même sha256. `apt-get download --print-uris` les prend dans `main`, et la liste suit ce choix. Pour T, l'ordre des sources doit rester le même.
- **Dossiers** : l'index de `-security` est copié sous `16/d12/bookworm-security/` pour L2. `16/sante/` est effacé.

## T : copies bookworm essayées au banc le 07/12/2026

« Banc complet (Reco.) » (12:35:18Z). Voir les [prédictions et les résultats](resultats/d12-t-predictions.md), les copies non signées sous [`debian12/taches/`](debian12/taches/) et le script [`d12-t.sh`](d12-t.sh).

- **Correction du dessin** : `construire-deb` ne lit aucun miroir, et son diff reste de 2 lignes. `-security` est servi dans un **seul arbre** de miroir.
- **`sec`, 0 écart** : les arguments de `mm racine` sont égaux à l'octet, et l'arbre unique garde la liste `66cb6aec…`.
- **Banc, 414 s** :
  - couche racine `999a0ae4` ;
  - chroot bookworm bâti **égal à la liste** de L1 et L1b (141 paquets) ;
  - `sources.list` à deux lignes ;
  - manifeste `5b257f00…`.
- **Écart** : un seul, de mesure (T-13). Mon motif comptait aussi le texte cité des crochets ; aucun avertissement n'a été émis.
- **Envoi 2 préparé** : signature des deux copies et de la pipeline, puis bundles sous `16-d12` dans le vrai Zot. Prédictions écrites à sec le 07/12 ([`resultats/d12-t2-predictions.md`](resultats/d12-t2-predictions.md)), avec la copie non signée de la pipeline ([`debian12/pipelines/builder-sbuild.yaml`](debian12/pipelines/builder-sbuild.yaml)) : dry-run serveur, trois signatures, six poussées, à l'accord.
- **Envoi 2 fait** le 07/12 (« Tout lancer (Reco.) », 17:43:07Z ; [résultats](resultats/d12-t2-predictions.md), 0 écart, fin 17:54:53Z) : trois dry-run admis ; tâches `tekton/tasks/prefetch-deb:16-d12` (`c97c73d4…`) et `construire-builder:16-d12` (`fda4f065…`), pipeline `tekton/pipelines/builder-sbuild:16-d12` (`433eeb03…`), signées et publiées ; `16` et `07d` inchangées. Rien n'a encore tourné sous Tekton.
- **Suite** : B, fait le 07/12 (section suivante).

## B : premier PipelineRun de la pipeline bookworm, fait le 07/12/2026

« Lancer B (Reco.) » (19:46:24Z). [Prédictions et résultats](resultats/d12-b-predictions.md) ; script [`d12-b.sh`](d12-b.sh).

- **`sec`** : deux passages. Le premier s'est arrêté fermé à la lecture des valeurs : `rejeu-bloc.sh` avait été réécrit par C5. Le second est conforme (83 OK), témoin de la comparaison au banc compris.
- **`build`, 0 écart** (166 OK, de 19:59:26Z à 20:10:18Z) :
  - `b-16-d12-builder-1` a réussi en 468 s. Les trois bundles de T ont tourné pour la première fois sous Tekton, sous la VerificationPolicy en mode `enforce` (admission déduite du succès, condition non relevée) ;
  - **critère tenu** : `IMAGE_DIGEST` = `5b257f00…`, le manifeste du banc, publié sous le dépôt neuf `builds/builders/sbuild-debian12` ;
  - journaux des tâches égaux au banc, dont les couches `999a0ae4…` et `1690067a…` ;
  - provenance de Chains vérifiée. Elle cite la pipeline `433eeb03`, les deux `prefetch-deb`, `fda4f065` et les trois `InRelease`. Elle ne cite ni la pipeline de trixie `4e91e6d9`, ni son `construire-builder` `4a50d537`, ni les autres empreintes exclues ;
  - horodatage : 0 → 2 ; graine `627a3614` inchangée ;
  - Grafana relevé : Loki pour les cinq pods, audit de Zot de 0 à 28 lignes, disque de `sc-stockage` à +0,0169.
- **Objets gardés** : le PipelineRun, ses cinq TaskRuns et son PVC de 2 Gi, sur `sc-build`. Le dépôt neuf serait perdu par un rejeu de zéro ; la décision reste à part.
- **Non mesuré par B** : quelques clauses, déduites ou non relevées (liste dans le complément des résultats).
- **Suite** : L2, faite le 07/12 (section suivante).

## L2 : verrou bookworm, fait le 07/12/2026

« Lancer L2 (Reco.) » (20:51:47Z). [Prédictions et résultats](resultats/d12-l2-predictions.md) ; script [`d12-l2.sh`](d12-l2.sh) et outil [`d12-l2-outils.py`](d12-l2-outils.py). Sur l'hôte, réseau coupé, sans pod ; seule la couche du chroot bookworm a été lue dans le vrai Zot, en anonyme, une fois par passage (deux tirages, non relevés dans Grafana).

- **Deux passages.** Le premier : 51 contrôles OK, 1 écart (21:01:19Z à 21:01:53Z, journal [`-passage1`](resultats/d12-l2-passage1.log)). Le second (« Lancer le passage 2 », 21:06:16Z) : **53 OK, 0 écart** (21:08:34Z à 21:09:11Z).
- **Méthode** : les étapes de sbuild (core, principale, fakeroot) sont rejouées par `apt-get -s` dans le chroot, puis la clôture est calculée par le `dpkg-genbuildinfo` du chroot lui-même (`--admindir`).
- **Témoin trixie tenu** (sauf l'étape fakeroot, qu'il n'exerce pas) : 44 paquets installés et 158 déclarés, égaux au verrou et au `.buildinfo` de la 07d, sous les formes ouverte et fermée.
- **Constat fakeroot** : le dpkg-dev du chroot bookworm (1.21.23) est antérieur à 1.22.12. sbuild y joue donc une étape fakeroot, absente sur trixie. Le critère de D devient : verrou = `Installed-Build-Depends` ∪ F.
- **Au passage 1, écart** : apt satisfait `fakeroot:native` par `pseudo` (`Provides: fakeroot`), et non par `fakeroot`. F = {`pseudo`, `libpseudo`, `libsqlite3-0`}.
- **Au passage 1, F n'était pas établi** (relecture du conseiller après `76332bcc`) : en build natif, sbuild retire le qualificatif `:native` (`ResolverBase.pm`, lignes 1384 à 1396), ce que la simulation du passage 1 n'a pas fait. D n'aurait pas pu trancher : au build, apt ne voit que la fermeture.
- **Verrou candidat du passage 1** : [`debian12/verrou-deb-passage1.txt`](debian12/verrou-deb-passage1.txt), 168 lignes (clôture de 165, plus F de 3), `nodejs` 18 pris dans `-security`. Ce n'est pas encore l'entrée de P.
- **Second passage** : core et fakeroot demandés sans le qualificatif, comme sbuild. apt choisit alors `fakeroot` et `libfakeroot` : F est établi en simulation ouverte. Mesuré sur deux passages aux entrées égales, aux deux chaînes près (core et fakeroot ; core rend 0 `Inst` aux deux) : avec `:native`, `pseudo` ; sans, `fakeroot`. Le mécanisme n'est pas lu.
- **Verrou qui fait foi** : [`debian12/verrou-deb.txt`](debian12/verrou-deb.txt), 167 lignes (clôture de 165, plus F de 2), sha256 `ca4c668d…`. La boucle fermée tient. C'est l'entrée de P.
- **Reste à juger à D** : que sbuild joue l'étape fakeroot avec cette chaîne, et que le `.buildinfo` déclare les 165 paquets de la clôture.
- **Suite** : P (artefact de packaging bookworm et fermeture), puis D, Q et S. `16/d12` et `16/j2/d12-gnupg` sont gardés jusqu'à la fin de P.

## P : packaging et fermeture bookworm, fait le 07/12/2026

« Tout lancer (Reco.) » (21:32:06Z). [Prédictions et résultats](resultats/d12-p-predictions.md) ; script [`d12-p.sh`](d12-p.sh) et outil [`d12-p-outils.py`](d12-p-outils.py). Quatre étapes : `sec` (hôte), `signer` (clé des tâches), `publier` (vrai Zot), `fermeture` (un PipelineRun dans `builds`). **0 écart** aux quatre ; un premier passage de `publier` s'est arrêté avant toute écriture, sur une erreur du script.

- **Packaging** : [`debian12/packaging/`](debian12/packaging/), le `debian/` de la 07d avec une entrée de changelog `1.0.0-4~deb12u1` (bookworm, datée du 07/12 21:26:25Z), plus le verrou de L2. Publié sous `entrees/sample-app/packaging-deb:16-d12` (`5ab82372…`).
- **Pipeline de fermeture** : copie de celle de C3 avec deux miroirs et `prefetch-deb@c97c73d4`, signée ([`debian12/pipelines/prefetch-deb-sample-app.signee.yaml`](debian12/pipelines/prefetch-deb-sample-app.signee.yaml)) et publiée sous `tekton/pipelines/prefetch-deb-sample-app:16-d12` (`8a2c1124…`).
- **Fermeture** : `builds/fermetures/sample-app-deb12@2ba7f426…`, 177 couches (167 paquets, dont 19 de `-security`), publiée par le PipelineRun `p-16-d12-fermeture-1` en 257 s, signée par Chains et horodatée. Les deux InRelease sont cités dans sa provenance.
- **Fermeture prédite au bit près** : un calcul à sec du manifeste, sans tirer aucun paquet, avait donné ce digest avant le build ; le même calcul reproduit la fermeture trixie `e47f8719`.
- **Reste hors de P** : la porte n'admettra la fermeture qu'après Q ; l'étape fakeroot et les 165 paquets déclarés se jugent à D.
- **Dossiers** : `16/d12` et `16/j2/d12-gnupg` restent gardés ; `d12-l2.sh` et `d12-p.sh` lisent `16/d12`. Leur effacement reste à décider.
- **Suite** : D, à préparer à sec.

## Point 5 tranché le 10/12/2026 : rejeu indépendant et VSA pour chaque cible

Question préparée à sec sur « continue » ([`d12-suite-question.md`](resultats/d12-suite-question.md)), posée **sans recommandation** : le point 5 était ouvert, et la porte reste hors de cette brique. Réponse : « VSA à sec maintenant » (2026-12-10T15:55:37Z). Chaque cible aura un rejeu dans `sc-replay` et une VSA, comme le contrôle 6 joué par la 06. On commence par Debian 12 (`ca044da7`), à sec : dessin et prédictions. La VM, son réseau, sudo, la signature et la poussée de la VSA, et la poussée git demanderont chacun un accord à part.

RV de Debian 12, le 10/12 : le chroot bookworm est reconstruit dans la VM, identique à celui de la plateforme. La répétition puis la reconstruction lien coupé (envoi 4) donnent toutes deux le manifeste `ca044da7`, égal au sujet : `PASSED`. Un incident a coupé l'accès à Zot pendant l'envoi 3 (`sc-stockage` sans bail DHCP depuis le 09/12) ; il est réparé par un redémarrage, sans cause établie. À l'envoi 6, la VSA est signée par le domaine de rejeu et poussée dans Zot (`builds/vsa/sample-app-deb12`), et la porte admet le deb : VSA, scan, horodatage et `ec` sont `ok`. La trace est relue dans Grafana. À l'envoi 7, `sc-replay` et son réseau sont arrêtés (20:14:20Z à 20:14:24Z, `shutdown --mode acpi`, sans `destroy`). Détail : [`d12-rv-dessin.md`](resultats/d12-rv-dessin.md).

Cible suivante, le 10/12 : « Ubuntu 24.04 (Reco.) » (question à 20:26:13Z, réponse à 20:27:23Z ; [question](resultats/cible-suivante-question.md)). Le critère du 07/12 ne départage plus les trois cibles restantes. Ubuntu est la seule cible deb et reprend la chaîne de Debian 12. AlmaLinux 9 et CentOS Stream 10 demanderont un rejeu rpm, qu'aucune brique n'a encore fait. Seule la préparation à sec est lancée ; l'amorce fera l'objet d'une question à part. *Note du 10/12 : c'est inexact, l'amorce a été tranchée les 04 et 05/12 (voie A le 04/12, image `ubuntu:24.04` le 05/12). Le [cadrage d'Ubuntu](resultats/u24-cadrage.md) pose la question de sa réouverture.* Réouverture proposée par la session (graine pour noble), **refusée** : « Garder ubuntu:24.04 (A) » (question 20:45:07Z, réponse 20:45:46Z). L'amorce de noble reste l'image native ; l'égalité de couche avec le chroot rebâti dans la VM est un point ouvert du dessin. Relevé du 10/12 ([prédictions et résultats](resultats/u24-releve-predictions.md)), d'abord fait en partie, puis **complété par une reprise à T** (« Reprendre à T (Reco.) », 21:08:10Z ; 0 écart, 16 requêtes en cumul ; Go jusqu'à 1.26.8 dans `-updates` et `-security`, critère ligne 2, Go amont gardé). Premier passage : `noble` lue et vérifiée (Go 1.22.2, nodejs 18.19.1 dans `universe`, mmdebstrap 1.4.3 contre 1.5.7 dans la VM) ; erreurs serveur de `snapshot.ubuntu.com` sur l'`InRelease` de `noble-updates` et de `noble-backports` et sur les index de `noble-security` (son `InRelease` est lu) ; index à épingler `168a88cc…`, encore servi. [Dessin](resultats/u24-dessin.md) à sec le 10/12 : sous A, la racine et le chroot sont en noble et l'amorce sert aussi à `prefetch-deb` ; un seul arbre `main` + `universe` ; trois voies de rejeu, départagées par un banc (BE1 avant T, BE2 au banc de D) ; poches « noble + security (Reco.) » (question à 21:38:17Z, réponse à 21:38:22Z). [Santé SA](resultats/u24-sante-predictions.md) le 10/12 : `eol` de noble 2029-05-31, lu dans `distro-info-data` de l'archive à T (un 503, puis une reprise accordée) ; la source `nodejs` n'a aucune correction dans l'archive publique depuis la sortie de noble, et le précédent de dnf 4 perd son appui ; mmdebstrap 1.4.3 n'a aucune correction ; sbuild en a une dans `-updates`, non prise. [Verdict de noble](resultats/verdict-u24.md) : « À surveiller, chemin critique » (« À surveiller (Reco.) », réponse à 22:35:05Z), en additif au doc 04 (lignes 153 et 227) ; il ne couvre pas `universe`. [Verdict de nodejs de noble](resultats/verdict-u24-nodejs.md) : « Risqué → interdit » (« Risqué (Reco.) », réponse à 22:40:47Z), en additif au doc 04 (ligne 155) : la ligne amont 18.x est sans release depuis 623 jours, et Ubuntu n'a publié aucune correction de cette source. **La cible Ubuntu 24.04 est suspendue** jusqu'au choix de la sortie (retirer la cible ou évaluer Node amont). [Verdict de mmdebstrap 1.4.3 de noble](resultats/verdict-u24-mmdebstrap.md), posé d'abord parce que la sortie en dépend : « À surveiller » (« À surveiller (Reco.) », réponse à 22:51:06Z), en additif au doc 04 (lignes 167 et 211) ; Node amont reste possible. [Sortie](resultats/u24-sortie-question.md) : « Node amont (Reco.) » (question à 22:53:27Z, réponse à 22:56:47Z) : **cible suspendue**. [Cadrage de Node amont](resultats/u24-node-cadrage.md) écrit à sec : voie de Go amont à calquer, nodejs sort du verrou et de la fermeture du deb (pas du chroot), jalons N1 (relevé) à N5 (paquet et tâches), ligne choisie par le propriétaire en N2, budget proposé dans la 16. [N1](resultats/u24-node-n1-predictions.md), relevé de Node.js amont, fait le 10/12 (« Lancer N1 (Reco.) », question à 23:22:24Z, réponse à 23:22:34Z) après un banc hors réseau : 25 requêtes sur quatre hôtes, P1 à P10 tenues ; lignes 26, 24 et 22 candidates, **v26.15.0 retenue par le critère** (fin de vie 2029-04-30) ; sommes signées par une seule clé de publieur, citée par `release-keys` et le README au tag ; aucune provenance ; Scorecard 6, au seuil. N2, verdict : Node.js amont « À surveiller, chemin critique » (« À surveiller (Reco.) », réponse à 2026-12-11T08:26:26Z ; [grille](resultats/verdict-u24-node-amont.md) ; additifs du doc 04 lignes 149 et 226, ligne dans `tools/health/projects.tsv`) ; ligne **26** choisie (« Ligne 26 (Reco.) », réponse à 2026-12-11T08:36:04Z ; [question](resultats/u24-node-ligne-question.md))  : N3 portera sur v26.15.0 ; [N3](resultats/u24-node-n3-predictions.md) lancé le 11/12 (« Lancer N3 (Reco.) », réponse à 09:41:20Z ; budget « Dans la 16 (Reco.) ») : archive et trois paquets de noble vérifiés (P1 à P4 tenues), **arrêt en P5** : `libatomic.so.1` exigé par `node`, absent des trois paquets ; rien n'a été exécuté ; complément « Ajouter libatomic1 (Reco.) » (réponse à 09:59:39Z) : **passage 2, P1 à P10 tenues** (10:05:01Z) : `node` v26.15.0 tourne sous le chargeur et les bibliothèques de noble, `dist` identique à celui de Node 22 ; forme « A (Reco.) » (réponse à 10:09:05Z, [question](resultats/u24-node-forme-question.md)) : archive dans Zot, `bin/node` seul au chroot ; [N4](resultats/u24-node-n4-predictions.md) fait le 11/12 (« Autoriser N4 (Reco.) », réponse à 10:41:07Z) : archive revérifiée, puis publiée dans le vrai Zot (définitif) sous `entrees/builders/node@sha256:dcfc491f…`, digest égal au digest prédit par l'étape `local`, archive tirée identique ; 6 lignes d'audit de Zot relues dans Grafana ([journal](resultats/u24-node-n4-grafana.log)) : Q1 à Q9 tenues  ; **cible reprise** le 11/12 (« Reprendre (Reco.) », question à 10:54:14Z, réponse à 10:54:28Z) : la suite du [dessin](resultats/u24-dessin.md) reprend au jalon I (tirage de l'image `ubuntu:24.04`), puis L1, BE1, T, B, L2, P, D, Q, S et RV ; N5 (paquet de noble et variante de `construire-builder`) entre dans T et D. [Jalon I](resultats/u24-i-predictions.md) fait le 11/12 (« Autoriser I (Reco.) », réponse à 11:53:32Z) : manifeste amd64 `b7521181…` tiré de `docker.io` (trois hôtes prédits), lu sur l'hôte puis copié dans Zot sous `amont/library/ubuntu` (définitif, sans tag), 5 lignes d'audit relues dans Grafana ; I1 à I9 tenues. Lecture : 26 paquets de l'image sont aux versions de `noble-updates`, 12 sont plus anciens que `noble-security`, trousseau égal à J2, **`xz` absent**. Réponses du 11/12 à 12:48:33Z ([question](resultats/u24-amorce-question.md)) : amorce « noble + security (Reco.) », et « xz-utils amorce (Reco.) » (`xz-utils` de `noble-security` dans la liste de l'amorce) ; [L1](resultats/u24-l1-predictions.md) fait le 11/12. L'image n'a pas mmdebstrap : écart au dessin et à la question de l'amorce, d'où la question de forme, « Autoriser A (Reco.) » (question à 16:25:25Z, réponse à 17:09:41Z). Étape `amorce` : un passage 1 en **échec du miroir** (`docker-gzip-indexes` de l'image ne demande que `Packages.gz`, absent du cache ; A2b en écart ; [journal](resultats/u24-l1-amorce-passage1.log)), puis un passage 2 à 0 écart : l'amorce est **satisfiable** avec `noble` + `noble-security`, 21 paquets, aucune mise à jour des 12 plus anciens, seul mmdebstrap vient de `universe`. Étape `reseau` : 21 `.deb` depuis `snapshot.ubuntu.com` seul, 15 935 328 octets, conformes à l'index. Étape `local` (41 cas, 0 écart) : l'amorce s'installe hors ligne par la commande de `construire-builder`, sans `DEBIAN_FRONTEND` (debconf retombe sur Teletype, sans attente) ; `xz` 5.4.5 et mmdebstrap 1.4.3 présents ; racine (171 paquets, `--include` aux versions de l'index) et chroot (132 paquets, `build-essential`, `dpkg-dev` 1.22.6ubuntu6.6) simulés, chacun avec les 23 paquets `Essential: yes` ; critère de N3 tenu (quatre versions, sha256 égaux) ; listes sous [`ubuntu2404/`](ubuntu2404/). [BE1](resultats/u24-be1-predictions.md), le 11/12, forme A (« Autoriser A (Reco.) », réponse à 18:58:07Z) : la graine n'étant plus en cache, le 1.5.7 vient d'une copie du chroot lintian de la 06 (même `.deb` `df731ee9…` lu dans git, apt 3.0.3, `sqv`). `simulation` (16 cas, 0 écart) : liste résolue par 1.5.7 égale aux 132 paquets. `reseau` : 122 `.deb` depuis `snapshot.ubuntu.com` seul (91 857 784 octets). `local` (51 cas, 0 écart) : chroot bâti réellement deux fois par 1.4.3 (sha256 égaux, témoin tenu) et une fois par 1.5.7 ; `dpkg/status` égal à la liste dans les trois, `/usr` fusionné dans les trois ; tars de 386 055 680 octets, différents seulement par les 15 en-têtes `./dev` (champ magique `ustar  ` contre `ustar`+`00`), reste égal au bit près, aucune entrée différente. [Voies](resultats/u24-voies-question.md) : « Levier ./dev (Reco.) » (question le 11/12 à 20:07:47Z, réponse le 14/12 à 15:27:52Z) : voie 1 avec `--skip=output/dev` dans la recette de T et le script du rejeu ; la politique garde l'égalité de couche. Le levier est lu dans les deux versions (même logique ; l'attente des processus en fond n'existe qu'en 1.5.7 ; avec `mknod`, le retrait des liens `/proc/self/fd` dépend de l'environnement). **BE1b** le 14/12 ([journal](resultats/u24-be1b.log), 49 cas, 0 écart, 15:33:54Z-15:34:39Z) : outils et entrées égaux à ceux de BE1 ; les trois tars font 386 048 000 octets et ont le même sha256 `835c2f4a…` ; première entrée `./`, `./dev` en dossier vide ; face au a1 de BE1, seules les 14 entrées sous `./dev/` manquent. Non joués : le chemin avec `mknod` (pod de T, RV), BE2. [sbuild 0.85.7](resultats/u24-sbuild085-question.md) lu le 14/12 (« Télécharger (Reco.) », question à 15:37:21Z, réponse à 15:40:09Z) : `libsbuild-perl` et `sbuild` 0.85.7 venus de `snapshot.ubuntu.com` seul, conformes à `racine-noble.txt` ; pas de `sbuild-usernsexec` ; l'extraction écarte 8 nœuds par nom et chaque commande recrée les périphériques montés, les liens et `pts`/`shm` : le levier convient à 0.85.7 à la lecture, mesure au banc de D. [Prédictions de T](resultats/u24-t-predictions.md) écrites à sec le 14/12 : trois tâches, image `ubuntu:24.04`, un seul arbre de 205 chemins (`Packages.xz` seul, éprouvé hors ligne dans `sec`), témoin `835c2f4a…` du chroot sans Go ni Node, `./dev` vide exigé. Sonde H faite le 14/12 à 16:22:11Z ([journal](resultats/u24-t-sonde.log)) : 301 vers `https://`, HTTP non servi ; [question de la voie](resultats/u24-t-voie-question.md) (la porte exige un `prefetch-deb` dans le cluster pour P, donc 443 : « 443 avec certificats » recommandée, « 443 sans vérif TLS », « Hôte pour T seul »). **Seuil des 2× franchi** le 18/12 à 06:00:45Z (borne calendaire 323,7 h à 09:41:09Z, dont 89,1 h sans commit) : [décision](resultats/deux-fois-question.md) : « Finir Ubuntu (Reco.) » (réponse 10:09:50Z), nouvelle décision avant toute cible rpm ; voie de T : « 443 avec certificats (Reco.) » (réponse 10:35:14Z) ; étape `ca` faite le 18/12 (13:13:29Z, 34 cas, 0 écart, [journal](resultats/u24-t-ca.log)) : 112 certificats livrés un par un, lot fabriqué par `update-ca-certificates`. Lot bâti hors réseau (13:24:02Z, 15 cas, 0 écart, [journal](resultats/u24-t-lot.log)) : 167 431 octets, sha256 `b918b8b1…`, même algorithme témoin sur trixie au bit près. Sonde de l'`apt-helper` faite (13:50:49Z, 27 cas, 0 écart, [journal](resultats/u24-t-sonde443.log)) : HTTPS avec le lot, refus avec un lot étranger. ConfigMap et sortie 443 : « Sélecteur noble (Reco.) » (réponse 14:39:01Z, [question](resultats/u24-t-politique-question.md)), nouvelle politique `prefetch-deb-noble-sortie` sur `tekton.dev/pipelineTask: prefetch-noble`, préparée à sec (politique [`ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml`](ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml), étapes `noble_*` de `08c/sortie-builds.sh`, `noble_sec` sans KO le 18/12 à 14:42:23Z) ; posée le 18/12 à 15:06:12Z (ConfigMap `ca-snapshot-ubuntu` et politique en service ; témoins : 443 joint par le pod de noble, PS-0 à PS-9 tenues le 18/12 ; pose consultable dans Grafana (audit-k8s) ; OpenBao descellé, TSA et Chains repris le 18/12 à 15:49Z) ; ConfigMap hors rejeu de zéro pour l'instant (écart au prix annoncé). Copies noble des trois tâches ([`ubuntu2404/taches/`](ubuntu2404/taches/) : `prefetch-deb` en 443 avec le lot monté, `preparer-builder` pour Go et Node, `construire-builder` sur l'arbre unique) et étape `sec` tenue le 18/12 (16:32:30Z à 16:33:28Z, 73 cas, 0 écart, [journal](resultats/u24-t-sec-passage1.log)) : T-0a et T-0b redonnent `835c2f4a…`, forme `Packages.xz` seule établie pour le chroot. Banc (envoi 1, « Banc complet (Reco.) »), passage 1 le 18/12 (16:44:17Z à 17:11:57Z, [journal](resultats/u24-t-banc-passage1.log)) : T-7 à T-10, T-18 et T-19 tenues, dont le prefetch en 443 (215 fichiers) ; construction coupée par le délai de 1 500 s pendant l'installation de l'amorce (12 écarts) ; cause probable : debconf attend `tzdata`, la copie ne portant pas `DEBIAN_FRONTEND=noninteractive` prévu à L1 (non mesurée) ; tout retiré. Cause mesurée en local le 18/12 ([journal](resultats/u24-t-debconf.log) : 124 sans `DEBIAN_FRONTEND`, 0 avec, entrée ouverte) ; copie corrigée, `sec` rejoué (73 cas, 0 écart, [journal](resultats/u24-t-sec.log)) ; passage 2 le 24/12 (« Relance (Reco.) »), tué par manque de mémoire de l'hôte, aucune mesure ([journal vide](resultats/u24-t-banc-passage2.log), détail dans les [prédictions](resultats/u24-t-predictions.md)) ; banc retouché (seuil de mémoire, lancement hors de l'application), passage 3 le 25/12 (« Relance gardée ») **tenu** en 362 s ([journal](resultats/u24-t-banc.log)) : racine égale à sa liste (171 paquets), chroot `835c2f4a…`, Go et Node ajoutés, manifeste `4f4bc2bc…`, 1 écart de motif (faux positif). `construire-builder` sera signée telle quelle (choix du propriétaire, 25/12). Envoi 2 fait le 25/12 (« Tout lancer », [prédictions et résultat](resultats/u24-t2-predictions.md), [script](u24-t2.sh), 0 écart) : quatre signatures, huit poussées, `prefetch-deb` `18d7f11a…`, `preparer-builder` `a4ec4cde…`, `construire-builder` `3a3c57c4…` et pipeline `builder-sbuild` `858edfad…` sous `16-u24`. B fait le 25/12 (« Lancer B (Reco.) », [prédictions et résultat](resultats/u24-b-predictions.md), [script](u24-b.sh), 0 écart) : Tekton publie `builds/builders/sbuild-ubuntu2404@4f4bc2bc…`, égal au banc, signé par Chains et horodaté. Aucun deb n'est encore construit avec cette image. L2 faite le 25/12, sur l'hôte et sans réseau ([prédictions et résultat](resultats/u24-l2-predictions.md), [script](u24-l2.sh), 35 contrôles, 0 écart) : [verrou candidat](ubuntu2404/verrou-deb-sbuild085.txt) de 153 paquets, sans nodejs. sbuild 0.85.7 installe `fakeroot` et `dumb-init` dans l'étape unique des dépendances, et compile sous `dumb-init` ; ce paquet de `universe` n'a pas de verdict au doc 04. P attend ce verdict. [Relevé](resultats/u24-dumb-init-predictions.md) fait le 25/12 (« Lancer relevé (Reco.) », 7 requêtes, 0 écart) : dernière release le 2021-02-02 (2 151 jours), Scorecard 3,1 ; [grille](resultats/verdict-u24-dumb-init.md). Verdict du propriétaire, le 25/12 à 20:04:03Z : **« Risqué → interdit »** (doc 04, ligne 155). La cible est suspendue jusqu'à 20:12:55Z, puis reprise : **« Racine Debian 13 (Reco.) »** ([question et prix](resultats/u24-sortie2-question.md)), racine trixie et chroot noble ; préparation à sec faite le 25/12 : [L2c](resultats/u24-l2c-predictions.md) tenue (verrou de 152 paquets, sans `dumb-init` ni `universe`), [essai local de sbuild 0.89.3](resultats/u24-sb089-predictions.md) réussi sur le chroot noble (petit paquet, `fakeroot` doublé, un KO de motif), rien de publié ; script de la tâche fusionnée joué en entier en local, racine et amorce doublées : couche du chroot égale à celle de B, puis **banc en pod tenu, 0 écart, manifeste `c04cb4ae…` prédit** ([`sec` et banc](resultats/u24-r13-t-predictions.md) ; [tâche et pipeline signées et publiées sous `16-u24-r13`](resultats/u24-r13-t2-predictions.md) ; **[B](resultats/u24-r13-b-predictions.md) tenu le 27/12 : image `c04cb4ae…` construite et publiée par Tekton, égale au banc**, signée et horodatée ; un contrôle en écart, dû au scan quotidien et non à B, [tâche fusionnée](ubuntu2404/racine-debian13/taches/construire-builder.yaml)). P et le banc de D préparés à sec le 27/12 : [packaging](ubuntu2404/packaging/) `1.0.0-4~ubuntu2404u1` essayé en local (binaire `ce1a6502…`, celui de Debian 13 et 12), fermeture prédite `b150110f…` ([P](resultats/u24-p-predictions.md)), copie noble de `construire-deb` et critères du banc ([D](resultats/u24-d-predictions.md)). **P et banc de D tenus le 28/12, 0 écart** : fermeture `b150110f…` publiée par Tekton, égale au calcul, signée et horodatée ; premier deb noble construit sous Kata, verrou confirmé, artefact attendu `9a39e898…`. **[Envoi 2 de D](resultats/u24-d2-predictions.md) tenu le 28/12, 0 écart** : tâche et pipeline signées et publiées sous `16-u24` (`cb712b35…`, `e6d7be52…`), PipelineRun `d-16-u24-deb-1` : même digest qu'au banc, `9a39e898…`, deb signé et horodaté. **[Q](resultats/u24-q-predictions.md) appliqué au dépôt le 28/12** (`9fd27fcb`, quatre références ajoutées) **et posé dans la porte, 0 écart** (« 1 », 21:08:50Z) : ec sans violation sur `9a39e898…`, VSA et scan encore refusés ; additif à l'ADR 0002 ; borne de 80 h levée (« 1 », 20:46:03Z). **[S](resultats/u24-s-predictions.md) tenu le 28/12, 0 écart** (« 1 », 21:44:16Z) : dépôt apt signé, vérifié par l'apt 2.8.4 de noble ; attestations de lien ; scan quotidien, 11 vulnérabilités, 0 KEV. La porte ne refuse plus que faute de VSA. Reste le rejeu dans une VM à part (RV). **RV, session A, le 28/12** (22:18:57Z à 22:25:18Z, « 1 ») : dans `sc-replay`, chroot noble rebâti depuis le réseau égal au bit près à celui de la plateforme (`835c2f4a…`), puis Go et Node (`3ec94193…`) ; répétition `PASSED`, manifeste reconstruit `9a39e898…`, non comptée (lien établi, moins de 24 h) ; rien signé ([dessin et résultats](resultats/u24-rv-dessin.md), UR-1 à UR-13 tenues). **Session B, le 28/12** (22:54:14Z à 23:24:57Z, « 1 » et « Fait le tout de suite ») : délai de 24 h levé par le propriétaire pour ce deb ; reconstruction lien coupé égale au bit près, VSA signée (`f3176114…`) et publiée dans `builds/vsa/sample-app-ubuntu2404` (`3fd2bcec…`) ; **la porte admet le deb noble**, 0 violation. UR-14 à UR-24 tenues. **Cible Ubuntu 24.04 CLOSE avec réserves le 29/12** (« 1 », 2026-12-29T06:34:01Z ; [bilan et treize réserves](resultats/u24-bilan.md)). AlmaLinux 9 et CentOS Stream 10 ne sont pas faits : voir la [clôture](#clôture-29122026).

## S : signature OpenPGP, signes, scan et Grafana, fait le 08/12/2026

Préparé sur « continue » (2026-12-08T12:43:03Z) ; [prédictions et résultats](resultats/d12-s-predictions.md), script [`d12-s.sh`](d12-s.sh). Envoi 1 : « Chaîne complète (Reco.) », « CronJob neuf (Reco.) », « Ne pas toucher (Reco.) » (`fraicheur-scan`), réponses à 13:01:51Z.

- **2a, sur l'hôte** (« Lancer 2a (Reco.) », 13:16:43Z) : S-1 à S-4 tenus. Deb `a572a077` tiré en anonyme ; répétition à clé jetable (deux dépôts admis, sept témoins refusés) ; dépôt apt signé par la clé du PoC (`C0658591BCF03A86`) ; banc de la publication 24 OK, 0 KO.
- **2b** (« Lancer 2b (Reco.) », 13:24:31Z) : S-4b à S-13 tenus, 0 écart de prédiction (« neufs avant la publication » de S-6 non mesuré). Nouveau secret « lien » (72 h au plus) ; `signes/sample-app-deb12@ca044da7` et `signes/depot-apt-deb12@fa9c7f8d` publiés avec une attestation de lien chacun ; CronJob `scan-sample-app-deb12` (quotidien à 13:15 UTC) et un passage manuel : 5 vulnérabilités, 0 KEV, scan signé sous `builds/scan/sample-app-deb12`. La porte admet scan et horodatage, ec sans violation ; le Job reste en échec par la **seule VSA absente** (refus levé le 10/12 par l'envoi 6 de RV). Neuf comptes Grafana non nuls.
- **Limites** : vérification apt par l'apt 3.0.3 de la racine Debian 13, pas par l'apt 2.6.2 de bookworm ; aucun VEX bookworm ; `fraicheur-scan` non touché ; Chains et horodatage lus, non mesurés par S. Réserve « scan planifié » : seul le Job manuel a tourné ; le premier passage planifié (09/12, 13:15 UTC) n'est pas observé. Les comptes Grafana des étapes rapprochées se recouvrent (fenêtre réelle [début, fin + 60 s]) : « au moins une ligne » par étape, pas neuf mesures indépendantes. « Neufs avant la publication » (S-6) non mesuré.

## Q : liste revue de la porte, appliquée et posée le 08/12/2026

Préparé sur « continue » (2026-12-08T10:34:03Z) ; la préparation et le banc se font sans `kubectl` ni réseau, la pose a son propre accord ([prédictions et résultats du banc](resultats/d12-q-predictions.md)).

- **Liste** : trois références à ajouter, aucune retirée (21 → 24) : `prefetch-deb@c97c73d4` et `construire-builder@fda4f065` (T), `construire-deb@bde403c3` (D).
- **Banc sur l'hôte** ([`d12-q-banc.sh`](d12-q-banc.sh), [journal](resultats/d12-q-banc.log)) : 17 OK, 0 KO. `ec opa test` 39/39 sous les deux listes ; une fermeture faite par `prefetch-deb@c97c73d4` est admise sous la variante et refusée sous la liste en service.
- **Effet sur les rejeux** (lu, non mesuré) : aucun lecteur lu de la liste n'en compte les références ni ne les résout dans Zot ; un rejeu de zéro poserait trois références vers des bundles absents. Deux scripts d'essai ne sont relevés que par leur nom.
- **Appliqué dans le dépôt** (« Appliquer (Reco.) », 2026-12-08T11:27:52Z) : liste revue à 24 références (empreinte `f09d666e`), `ec opa test` 39/39. Additif de constat écrit à la fin de l'[ADR 0002](../../../docs/adr/0002-snapshots-distro.md) (« Constat (Reco.) »). La ConfigMap n'a été changée qu'à la pose (puce suivante).
- **Posé le 08/12** (« Poser (Reco.) », 2026-12-08T11:32:02Z ; [`d12-q-pose.sh`](d12-q-pose.sh), journaux [`temoin`](resultats/d12-q-temoin.log) et [`pose`](resultats/d12-q-pose.log)) : 0 écart, aucun retour. La ConfigMap `porte/porte` porte la liste `f09d666e`. Avant le patch, `ca044da7` est refusé par `porte.fermeture_plateforme` et `trusted_task.trusted` ; après, ec rend un verdict sans violation. Le Job reste en échec faute de VSA et de scan. `17cc214b` est jugé à l'identique avant et après. Les tâches retirées le 06/12 n'ont toujours pas été mesurées refusées dans le cluster ; `fda4f065` est listée sans effet mesuré.

## D, envoi 2 : deb bookworm signé, construit et publié sous Tekton, fait le 08/12/2026

« Tout lancer (Reco.) » (09:06:09Z). [Prédictions et résultats](resultats/d12-d2-predictions.md) ; script [`d12-d2.sh`](d12-d2.sh), sept étapes, **0 écart** à chacune.

- **Signés et publiés sous `16-d12`** : tâche [`construire-deb`](debian12/taches/construire-deb.signee.yaml) (bundle `bde403c3…`) et pipeline [`sample-app-deb`](debian12/pipelines/sample-app-deb.signee.yaml) (bundle `4720676e…`), aux digests prédits. Les étiquettes `07d` et `07d-4` sont inchangées.
- **PipelineRun `d-16-d12-deb-1`** : réussi en 375 s ; `construire` sous Kata, sbuild en 296 s, sans requête apt.
- **Critère tenu** : `IMAGE_DIGEST` = `ca044da7…`, le manifeste du banc. Deux builds indépendants donnent le même deb ; les 165 `Installed-Build-Depends` égalent le verrou hors fakeroot.
- **Publié** dans le dépôt neuf `builds/sample-app-deb12`, sans étiquette. La provenance de Chains cite la fermeture bookworm, le packaging, l'image de B et les deux bundles neufs ; elle est horodatée (0 → 2).
- **Gardés** : PipelineRun, trois TaskRuns et PVC de 1 Gi sur `sc-build`.
- **Limites** : la porte refuserait ce deb jusqu'à Q ; il est hors des KPI de la 20 ; un rejeu de zéro le perdrait.
- **Écart** : script relu par un agent délégué, le conseiller ayant expiré quatre fois.
- **Suite** : Q (pose de `taches.yml`), à préparer à sec.

## D, envoi 1 : banc du deb bookworm, fait le 08/12/2026

« Lancer le banc (Reco.) » (08:30:06Z). [Prédictions et résultats](resultats/d12-d-predictions.md) ; script [`d12-d.sh`](d12-d.sh). Deux étapes : `sec` (hôte) et `banc` (deux pods nus dans `builds`, sans Tekton). **0 écart** aux deux.

- **Copie de `construire-deb`** : [`debian12/taches/construire-deb.yaml`](debian12/taches/construire-deb.yaml), non signée ; deux lignes changent (image de B, chroot et suite bookworm).
- **Banc** : le vrai script de `preparer-deb` prépare les entrées, puis la copie tourne sous Kata, en UID 1000, sans aucune sortie réseau. sbuild réussit en 278 s.
- **Critères du verrou tenus** : 165 `Installed-Build-Depends`, égaux au verrou hors {`fakeroot`, `libfakeroot`} ; 43 paquets installés au build, égaux au verrou hors chroot. sbuild joue l'étape fakeroot, et la fermeture la satisfait (`fakeroot`, aucun `pseudo` : apt ne voit que la fermeture).
- **Binaire** : `ce1a6502…`, le même que sur trixie. Deb `sample-app_1.0.0-4~deb12u1_amd64.deb` (`a572a077…`). Manifeste attendu pour l'envoi 2 : `ca044da7…`.
- **Rien n'est signé ni écrit dans Zot** ; pods et PVC retirés. L'image de B reste dans le cache de `sc-build`.
- **Suite** : envoi 2 (signatures, bundles `16-d12`, PipelineRun, dépôt `builds/sample-app-deb12`), à préparer à sec.

## Santé de bookworm et de nodejs 18, relevé fait le 07/12/2026

Accord « Relevé S1-S4 (Reco.) » (11:05:37Z). [Plan, prédictions et résultats](resultats/d12-sante-predictions.md) ; script [`d12-sante.sh`](d12-sante.sh), étapes `reseau` (snapshot.debian.org et nodejs.org, 5 requêtes) et `lecture` (hors réseau, rejouable).

- **bookworm** : `eol` le 2026-07-11, `eol-lts` le 2028-06-30 (`distro-info-data` de `main`). `bookworm-security`, signé par les clés de la graine, porte 1 174 paquets binaires plus récents que `main`.
- **nodejs 18** :
  - nodejs est absent des listes de support restreint et de fin de support de `debian-security-support` (version du 30/06/2026, avant `eol`) ; depuis, seul `deb12u3` dans `-security` (sans date) témoigne d'une correction.
  - L'amont, lui, n'a plus publié de 18.x depuis le 2025-03-27.
- **Réserve** : aucune chaîne deb ne lit `-security` ; le build de bookworm prendrait `deb12u2`.
- **Verdict de bookworm** : « À surveiller, chemin critique » (« À surveiller (Reco.) », 11:17:33Z), inscrit au doc 04 avec la réserve, la définition de la release, le plan de sortie et le retour à « Risqué » ([grille](resultats/verdict-d12.md)).
- **Second passage de la lecture** : 18 des 141 paquets du chroot (dont `libssl3`, `zlib1g`, `xz-utils`, `perl`, `apt`) ont une correction dans `-security` que le build ne prendrait pas.
- **`-security`** : « Ajouter -security (Reco.) » (11:24:47Z) : le chroot et le build de bookworm liront `bookworm-security` ; L1 à refaire hors réseau sur deux miroirs, puis T.
- **Verdict de nodejs 18** : « À surveiller, chemin critique » (« À surveiller (Reco.) », 11:32:27Z), en additif au doc 04 (lignes 153 et 227).
- **Suite** : L1 refaite sur deux miroirs (L1b, section précédente) ; ensuite, diffs des copies bookworm à rechiffrer (T). `16/sante/` effacé le 07/12 après L1b.

## Clôture (29/12/2026)

**Brique 16 close avec un écart, seuil NON atteint** : « 3 » du propriétaire à 2026-12-29T06:46:32Z, soit « Clore la 16 », à la question « Que fait-on de la brique 16 ? » ([question et options](resultats/cible-rpm-question.md)). La recommandation de la session était l'étude à sec d'AlmaLinux 9.

**Seuil** (README racine) : « debian-12, ubuntu-24.04, alma-9, centos-stream-10 ; EL8 documenté ».

| Élément du seuil | État à la clôture |
|---|---|
| debian-12 | **Tenu** : deb `ca044da7…`, rejeu au bit près, VSA publiée, admis par la porte |
| ubuntu-24.04 | **Tenu, avec treize réserves** : deb `9a39e898…`, rejeu au bit près, VSA publiée, admis par la porte ([bilan](resultats/u24-bilan.md)) |
| alma-9 | **Non fait** : clés et sources lues, image au doc 04 ; aucune construction |
| centos-stream-10 | **Non fait** : idem, verdict sur appuis partiels |
| EL8 documenté | **Non fait** : aucun document propre ; seules restent les mentions « au mieux » des docs 00, 01 et 02 |

**Écarts et réserves acceptés par cette clôture** :
- **Aucune cible rpm.** L'exigence B8 (docs/01) n'est donc couverte en 2c que pour le deb.
- **Rejeu rpm jamais fait** dans `sc-replay`, pour aucune distribution ; pas de VSA de rpm (recherche du 10/12, non refaite).
- **La porte est moins stricte pour un rpm que pour un deb** (`porte.rego`, lignes 55 et 122 à 125) : ni Kata exigé, ni tâche de préparation exigée, ni lecture de la fermeture. La règle `trusted_task` juge toujours ses tâches (d'après le cadrage de closure, non remesuré ici). Le rpm Rocky 9 de la 05 est concerné : la clôture laisse ce trou ouvert.
- **Réserves de Debian 12** ([S](resultats/d12-s-predictions.md), [RV](resultats/d12-rv-dessin.md)) : scan planifié non observé, apt de bookworm non essayé, aucun VEX, hors des KPI, RV-42 tenue en partie.
- **Réserves d'Ubuntu 24.04** : les treize du bilan, dont le délai de 24 h levé et le scan à refaire avant le 04/01/2027 vers 21:51Z.
- **Auto-amorçage** : clos le 06/12 avec ses douze réserves, dont le rejeu réel non joué ([clôture](auto-amorcage/z-cloture.md)).
- **Un rejeu de zéro perdrait** les deux debs, leurs signes et leurs VSA : ni Debian 12 ni Ubuntu 24.04 ne sont dans `rejeu.sh`.

- **Sortie réseau sans autre consommateur prévu** : la politique `prefetch-deb-noble-sortie` (port 443) et la ConfigMap `ca-snapshot-ubuntu` restent dans `builds`. Les retirer serait un changement de politique, sur accord.

**État laissé** : lu dans les journaux et les prédictions de chaque jalon, **non relu dans le cluster**, qui est éteint. Rien n'est retiré par la clôture.
- **Cluster** : CronJobs quotidiens `scan-sample-app-deb12` et `scan-sample-app-ubuntu2404` ; sept références ajoutées à la liste de la porte (trois pour Debian 12, quatre pour Ubuntu) ; PipelineRuns gardés avec leurs volumes, dont `d-16-d12-deb-1`, `p-16-u24-fermeture-1` et `d-16-u24-deb-1` ; Jobs de la porte, dont `porte-16-rv-noble-231753`.
- **Zot** : les debs, fermetures, images de build, signes, scans et VSA des deux cibles ; les bundles sous `16-d12`, `16-u24` et `16-u24-r13` ; **sans usage** depuis « Racine Debian 13 », l'image `4f4bc2bc…` et les bundles `3a3c57c4…` et `858edfad…`.
- **`sc-replay`** : `~/d12rv`, `/var/tmp/d12rv-r4`, `/home/replay/u24rv` et `/var/tmp/u24rv-r4`.
- **`sc-stockage`** : disque porté à 40 Go.
- **Hôte** : dossiers de banc sous `~/.cache/supply-chain-poc/16/`. Leur tri sera annoncé avant tout effacement.

**Écarts de la brique**, chacun déclaré à son jalon (liste tirée du chrono et de ce README, sans les écarts de mesure expliqués) :
- J1 : `github.com` et `hub.docker.com` joints sans être nommés ; table GPT écrite au journal de l'agrandissement ;
- Debian 12 : `statuts.txt` écrit dans le cache de J1, puis effacé ; script de D relu par un agent délégué, le conseiller ayant expiré ; chrono non tenu le 10/12, complété après coup ;
- Ubuntu : dossier `sonde.iR6kqJ` effacé sans accord (corps vide) ; ConfigMap hors du rejeu de zéro, contre ce qui était annoncé ; script sudo de libvirtd non commité avant son lancement ; `vsa_essai` lancé en session A sans être nommé dans la question.

**Temps** ([mesure](resultats/temps-16-2912.log)) : 584,6 h d'horloge et 64,1 h d'effort jusqu'à `1354160e`, pour 160 h estimées. Le seuil des 2× (320 h) est dépassé en horloge, pas en effort ainsi mesuré.

**Reprise possible** : le cadrage des cibles rpm partirait de [`cible-rpm-question.md`](resultats/cible-rpm-question.md). Ce serait un chantier neuf, sur décision du propriétaire. Rien n'est poussé par cette clôture.

**Relecture** : le conseiller a relu cette section avant le commit. L'état laissé, les écarts, la sortie réseau et la puce sur la porte ont été complétés ensuite, **non relus**.
