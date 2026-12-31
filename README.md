# supply-chain

Plateforme de **supply-chain logicielle** auto-hébergée. Elle vise à :
- rejouer un build **bit à bit** et le prouver ;
- archiver les artefacts et **toutes** les dépendances ;
- produire SBOM et provenance ;
- rejouer un build complet **offline** ;
- calculer un score de fiabilité (vulnérabilités, santé des projets amont) ;
- faire une **analyse de licences complète** ;
- synchroniser des dépôts git distants et y créer des **branches custom** ;
- produire des **rpm et deb** multi-distro (Debian, Ubuntu, Rocky, Alma, CentOS Stream) ;
- atteindre **SLSA Build L3**.

> **Statut au 02/12/2026 (écrit à 2026-12-02T19:56:57Z, complété à 2026-12-02T21:17:18Z pour la phase 3, puis à 2026-12-03T12:51:10Z pour la brique 14 et l'ADR 0002, et à 2026-12-03T13:19:31Z pour l'ouverture de la brique 11, puis à 2026-12-03T15:36:47Z pour ses jalons J1 à J3, à 2026-12-03T16:16:49Z pour J4, et à 2026-12-03T16:32:20Z pour sa clôture, puis à 2026-12-03T17:50:58Z pour l'ouverture de la brique 13b, et à 2026-12-03T18:20:57Z pour son relevé J1, puis à 2026-12-03T20:09:43Z pour l'ouverture de la brique 17, et à 2026-12-03T20:21:39Z pour son relevé J1, puis à 2026-12-03T20:55:58Z pour son point 2 et son relevé J2, puis à 2026-12-03T21:15:51Z pour son relevé J3, et à 2026-12-29T06:47:31Z pour la clôture de la brique 16, puis à 2026-12-29T22:54:41Z à 2026-12-30T09:20:19Z à 2026-12-30T12:37:35Z à 2026-12-30T12:55:04Z, à 2026-12-30T16:49:17Z, à 2026-12-30T22:00:51Z, à 2026-12-30T22:36:16Z, à 2026-12-30T22:50:22Z et à 2026-12-30T23:16:35Z pour la brique 21) : PoC sur un laptop (trois VM), sous RKE2, rebâti par le rejeu de zéro du 01/12 ; toutes les briques de 2b-1 et de 2b-2 sont closes ou ont leur seuil déclaré, avec réserves (04 close avec un seuil non atteint) ; en 2c, 07b close et seuil de la 20 atteint ; phase 3 close le 02/12 (ADR 0001 et 0003 acceptés, 0005 reporté à la 13b) et « go 2c » donné le 02/12.** L'avancement détaillé, daté et sourcé, est suivi dans [`docs/03-validation-briques.md`](docs/03-validation-briques.md) ; les restes y sont reclassés dans la [relecture des restes](docs/03-validation-briques.md#relecture-des-restes-01122026).
>
> - **Bancs de l'ADR 0000** : terminés (voir plus bas).
> - **Plateforme** :
>   - chaîne de confiance (08) : seuil déclaré atteint le 02/12, avec réserves ; 8 tests négatifs sans KO sous k3s (02/11) et sous RKE2 (01/12) ([clôture](poc/bricks/08-trust-plane/README.md)) ;
>   - cluster RKE2 en profil CIS (08b) : seuil atteint le 06/11 avec un écart accepté (aucun rejeu d'un seul tenant), close le 01/12 ;
>   - durcissement (08c) : close le 09/11 ;
>   - rejeu de zéro « go-amont » : allé au bout le 01/12, en plusieurs reprises ; chantier clos le 01/12 ;
>   - cert-manager (08d) : non installé.
> - **Phase 2b-1** (hors 08, rangée sous « Plateforme ») :
>   - seuils atteints : 01 (02/11), 10 (03/11, avec les écarts D1 (b) et D2 (a)), 19 et 19b (02/11, sous k3s ; closes le 01/12) ;
>   - closes avec réserves : 02 et 03 le 01/12, 07a le 02/12 ; 04 close le 01/12 avec un écart, seuil non atteint pour les paquets yarn conditionnels ; le scan de la 07a est en service.
> - **Phase 2b-2** :
>   - rpm (05) : seuil atteint le 24/11, avec réserves ([README](poc/bricks/05-rpm-mock/README.md)) ;
>   - deb (06) : seuil atteint le 19/11, avec réserves, dont un rejeu de zéro mesuré sur 1.0.0-1 seulement ([clôture](poc/bricks/06-deb-sbuild/README.md)) ;
>   - signature OpenPGP (09) : seuil atteint le 19/11, avec réserves ; la porte ne juge pas l'attestation de lien, et la clé OpenPGP est un fichier sur l'hôte, pour le PoC seulement ([clôture](poc/bricks/09-openpgp-signing/README.md)) ;
>   - licences (13a) : close le 02/12, avec réserves, dont le volet rpm, pas lancé, et l'absence de tout verdict de licences produit par la plateforme ([clôture](poc/bricks/13a-licences/README.md)).
> - **Briques ajoutées** : reconstruction de Go (07c), seuil atteint le 26/11 ; deb en Go 1.26 amont (07d), seuil atteint le 30/11 ; toutes deux avec réserves.
> - **Phase 3 (ADR)** : close le 02/12/2026. ADR [0001](docs/adr/0001-runtime-isolation.md) (version définitive) et [0003](docs/adr/0003-cles-signature.md) acceptés le 02/12, avec leurs réserves et leurs points non mesurés ; 0004 accepté le 24/11 ; 0005 reporté à la brique 13b ; 0000 et 0007 restent « Proposé », hors phase 3. Point de décision « go 2c » : « Go 2c », verbatim, sur la question « Lance-t-on la phase 2c ? » (2026-12-02T21:17:18Z) ; aucun critère n'était écrit pour ce point, la décision suit l'ordre du plan.
> - **Phase 2c** : 07b (VEX, [ADR 0004](docs/adr/0004-vulnerabilites-vex.md) accepté) close le 24/11, avec réserves, sans la projection Dependency-Track, reportée en fin de projet, ni score (des comptes à la place) ; KPI (20) : seuil atteint le 26/11, avec réserves ; brique 14 (instantanés rpm) close le 03/12, avec un écart accepté (vrai Zot vide) et des réserves, [ADR 0002](docs/adr/0002-snapshots-distro.md) accepté le 03/12 (archive de l'utilisé dans Zot, rpm seul) ; brique 11 (builder-bootstrap) **close le 03/12 avec deux écarts** (Go StageX non mesuré, Conforma non reproduit) ([README](poc/bricks/11-builder-bootstrap/README.md)) : relevé à distance J1 fait le 03/12, ko inscrit « À surveiller » au doc 04, J2 : binaire du contrôleur de Chains v0.29.9 reconstruit hors réseau en go1.27.1, identique au bit près à l'officiel (image de base non traitée) ; J3 : les 12 binaires de Triggers et Pipelines aussi, soit le binaire de chacune des 13 images de Tekton reproduit au bit près (couches de base et données de ko non traitées) ; J4 : binaire de Zot v2.1.22 reconstruit hors réseau, identique au bit près à celui de la release (`33b9b5bf…`) ; point 1 tranché « Binaire = amont » ; rien d'écrit dans Zot ni mis en service ; brique 13b (ORT + ScanCode) ouverte le 03/12 en cadrage à sec ([README](poc/bricks/13b-ort-scancode/README.md)), relevé à distance J1 fait le 03/12 (ScanCode v33.0.0 du 01/12, sans sommes ni signature ; ORT 100.0.0, signé en `.asc`), point 1 tranché (« Moi » : le propriétaire est le référent juridique), corpus de mesure choisi (oras, sample-app, deb 1.0.0-4, images d'outils), rien d'installé, **mise en attente le 03/12** (« ce n'est pas la priorité ») ; brique 17 (trace Tetragon) **close le 04/12 avec réserves** (trace signée d'un pod d'essai, pas d'un build), ouverte le 03/12 en cadrage à sec ([README](poc/bricks/17-hermeticity-trace/README.md)), relevé à distance J1 fait le 03/12 (Tetragon v1.8.0, documentation muette sur Kata ; prédicat `runtime-trace` v0.2), Tetragon « Sain » au doc 04 (décision du propriétaire), point 2 tranché à sec (la trace doit voir les processus dans l'invité Kata), relevés J2 et J3 faits (Tetragon exige BTF, absent du noyau invité posé, présent dans le `-debug` livré ; aucun avis sur la v1.8.0 ; images signées par cosign, signatures non vérifiées à J3, celle de Tetragon vérifiée à J6), essai complet du point 2 par la voie « politiques » puis, pour Tetragon, la variante `kube-system` (03/12, 23:25:09Z) et une image par archive importée sur `sc-build` (23:50:02Z) : J4 fait (le noyau `-debug` de Kata démarre sous un handler d'essai et expose BTF, puis tout est retiré), J5 fait (image de Tetragon v1.8.0 relevée, 97 657 124 octets), J6 fait le 04/12 (signature de l'index vérifiée par cosign, image téléchargée en archive sur l'hôte), J7 fait le 04/12 (Tetragon dans l'invité Kata sous le noyau `-debug`, sans champ `host*` : processus et connexions vus, parent rapporté faux, tout retiré), voie 1 « Essai signé » retenue à sec le 04/12 (trace signée d'un pod d'essai, en fichier, rien en service), J8 fait le 04/12 (spec du prédicat relevée au commit épinglé : sept champs requis, et non aucun comme écrit depuis J1), J9 fait le 04/12 (pod d'essai : événements et sujet de la future trace, parent juste après l'agent, tout retiré), convertisseur `runtime-trace` écrit et éprouvé (prédicat non signé), additif à l'ADR 0003 accepté et clé Transit `trace` créée (J10), puis trace signée et vérifiée, secret révoqué et clé supprimée (J11, le 04/12 : seuil atteint par la voie 1, réserve « pas la trace d'un build »), Tetragon non installé en service ; brique 15 (archive WORM) **close le 04/12 avec réserves** (« Clore avec réserves », 21:45:41Z ; seuil tenu dans ses bornes, ADR 0006 accepté, aucune archive en service) ; ouverte le 04/12 en cadrage à sec ([README](poc/bricks/15-archive-worm/README.md)) : aucune archive ni stockage objet dans le dépôt, sur cette branche, « suppression refusée » non définie, ADR 0006 à rédiger ; J1 fait en partie le 04/12 (relevé à distance de Ceph et SeaweedFS : Object Lock COMPLIANCE documenté chez Ceph, erreur COMPLIANCE définie dans le code de SeaweedFS, manuel de l'outil d'administration de Ceph sans Object Lock dans les 12 lignes montrées sur 15, effacement de bucket de SeaweedFS vérifiant les verrous, comportement réel à mesurer ; point 1 tranché le 04/12 (« Borne de la 10 (Recommandé) » : compte d'écriture et administrateur de l'archive par son API S3, root hors du PoC), point 2 aussi (« Local (Recommandé) » : sur le laptop, emplacement ouvert, d'abord un essai), et point 3 (« Ceph (Recommandé) » : Ceph pour l'essai local) ; J2 fait le 04/12 (lecture de Ceph à v21.2.0, d'après la documentation : un seul hôte possible, paquets vérifiés par une clé OpenPGP, images sans signature documentée ; outil d'administration sans ligne sur la rétention ; version à épingler non tranchée) ; J3 fait le 04/12 (distribution réelle : images v20.2.5 et v21.2.0 sans signature trouvée, paquets Debian 13 seulement pour 21.2.0 parmi les dossiers lus ; disque documenté au-delà de ce que l'hôte a de libre) ; emplacement lu, non tranché (nouvelle VM en bac à sable : « on a pas besoin d'autant de stockage pour faire quelques tests ! ») ; essai préparé à sec, suspendu après deux questions du propriétaire (Rook, une seule VM) ; relevé Rook fait (un seul nœud prévu, disque brut et hostPath requis, verrou par l'API S3) ; essai par Rook dans le cluster retenu le 04/12 (« Rook (Recommandé) »), préparé à sec ; K1 fait (lecture du cluster, de sc-stockage et des images : OSD privilégiés, aucun disque brut, kube-system hors des politiques) ; espace rook-ceph retenu le 04/12, préparation à sec ; K2 fait sur l'hôte (manifestes rendus et contrôlés, rien dans le cluster) ; signatures cosign de l'image de Rook trouvées et vérifiées ; K3 fait (images amd64 de Rook et Ceph dans Zot) ; K4 fait (disque brut de 10 Gio sur sc-stockage) ; K5 fait après correction de /etc/hosts de sc-stockage (Ceph HEALTH_OK, object store S3 prêt) ; J6 fait : seuil « Suppression refusée » tenu par l'API S3 (COMPLIANCE) pour le compte d'écriture et le propriétaire du bucket (API d'administration de RGW non essayée) ; audit de J6 dans Grafana fait (collecte des pods étendue à sc-stockage, puis retirée) ; essai retiré du cluster (état relu identique à K1) ; ADR 0006 accepté le 04/12 ; effort 4 h 49 min 41 s pour 2 pw ; SeaweedFS : 2 comptes de fusion, 57 avis en un an, releases sans signature), rien d'installé ; brique 16 (matrice complète) **close le 29/12 avec un écart, seuil non atteint** (« Clore la 16 ») : Debian 12 et Ubuntu 24.04 faits (deb rejoué au bit près, VSA, admis par la porte), avec réserves ; AlmaLinux 9, CentOS Stream 10 et « EL8 documenté » non faits, aucun rejeu rpm ([clôture](poc/bricks/16-matrice-complete/README.md#clôture-29122026)) ; brique 21 (applications déclarées) **close avec réserves, seuil atteint** (inscrit à 2026-12-30T23:16:35Z) : caddy, projet tiers au code non modifié, construit et signé par la plateforme, même image que sur l'hôte ; rejeu répété dans la VM indépendante le 30/12, même image, sans valeur de rejeu compté ; politique de rejeu validée et tâches de caddy inscrites dans la liste revue du dépôt et du cluster ; caddy reconstruit le 30/12 depuis sa déclaration, même image ; rejeu compté le 30/12, réseau coupé, identique au bit près, 23 h 07 min après la construction (délai de 24 h levé par le propriétaire), attestation signée et publiée ; caddy scanné et **admis par la vraie porte** le 30/12, refusé pour une autre source ; scan unique valable jusqu'au 06/01/2027 ; la porte ne lie pas la recette à l'application (essayé sur l'hôte seulement) ([README](poc/bricks/21-applications/README.md)) ; brique 22 (deuxième application) **ouverte le 31/12** : valkey, seuil et 18 h validés, sans le délai de 24 h avant le rejeu ; rien de construit à l'ouverture ; valkey 9.2.2 construit le 31/12 sur l'hôte seulement, deux fois à l'identique, encore invisible au scan en service ([README](poc/bricks/22-deuxieme-application/README.md)).
> - **Décisions du 18/11** :
>   - Tekton Triggers est gardé : Pipelines as Code n'est pas retenu ([`poc/benchmarks/pac`](poc/benchmarks/pac/README.md)) ;
>   - la plateforme reste déployée par ses scripts : Argo CD, Flux et helmfile ne sont pas retenus ([`poc/benchmarks/deploiement`](poc/benchmarks/deploiement/README.md)).

## Existe-t-il un projet open source qui fait tout ça ?

**Non.** Le plus proche est **[Konflux](https://github.com/konflux-ci/konflux-ci)** (Red Hat : Tekton, Chains, Hermeto, Conforma), mais il n'a pas les deb, ni une intégration Forgejo solide, ni Dependency-Track, ni l'analyse de licences complète, ni la vérification de rebuild indépendante. **[OBS](https://github.com/openSUSE/open-build-service)** couvre très bien les rpm et deb, mais pas le reste.

**Tekton Chains** est aujourd'hui le seul composant open source auto-hébergeable qui signe la provenance **hors de portée du build**, l'exigence clé de L3. Les autres options plafonnent plus bas :
- Argo Workflows : L1 à L2 ;
- GitLab self-managed : L2 ;
- Forgejo Actions, Woodpecker, Jenkins : L2 ;
- Witness : L2.

La plateforme s'assemble donc autour de Tekton + Chains, avec des briques complémentaires. Elle a le même noyau que Konflux (Tekton, Chains, Hermeto, Conforma), mais elle est assemblée autrement et couvre plus :
- deb (Konflux n'a que le rpm, en adoption), Forgejo, Dependency-Track, rebuild indépendant, OpenPGP, observabilité ;
- d'autres choix : BuildKit, Grype, Zot, Triggers ;
- ni l'opérateur, ni l'interface, ni le cadre multi-tenant de Konflux.

L'ADR 0000 partait de l'hypothèse d'un « Konflux allégé ». Ses bancs ont confirmé l'assemblage (score du candidat contre celui de la référence) :
- **Konflux** : éliminé, 17 contre 57 ;
- **OBS** : non adopté, 42 contre 55, seuil à 65 ;
- **Nix** : en veille, 74 contre 91, alors que la règle exige +15 ;
- **Kyverno seul** : non adopté malgré 74 contre 64, à cause d'une réserve mesurée ; Conforma reste la porte de release et Kyverno l'admission.

Détails, alternatives et sources : [`docs/00-etude-existant.md`](docs/00-etude-existant.md).

## Licence

[Apache-2.0](LICENSE). Le dépôt est conforme à la [spécification REUSE](https://reuse.software/) 3.3 (`REUSE.toml`, textes dans `LICENSES/`), ce que vérifie `make reuse`.

## Documents

| Document | Contenu |
|---|---|
| [`docs/00-etude-existant.md`](docs/00-etude-existant.md) | Étude des alternatives par domaine, avec pour, contre et sources |
| [`docs/01-exigences.md`](docs/01-exigences.md) | Besoins et critères vérifiables, modèle de menace, exigences SLSA L3 → contrôles → **tests négatifs** |
| [`docs/02-architecture.md`](docs/02-architecture.md) | Architecture cible, flux de build, modèle de provenance, stockage, porte et score, clés, observabilité |
| [`docs/03-validation-briques.md`](docs/03-validation-briques.md) | Résultats des bancs et des briques, et liste de ce qui reste à valider sur l'infra du PoC |
| [`docs/04-sante-projets.md`](docs/04-sante-projets.md) | Audit de santé des projets (Scorecard, activité, signatures), plans de sortie |
| [`docs/adr/`](docs/adr/README.md) | Décisions d'architecture (ADR 0000 : grilles et résultats des bancs ; ADR 0001 : version définitive acceptée le 02/12/2026) |
| [`tools/health/`](tools/health/) | Script de ré-audit trimestriel (`scorecard.sh`, `projects.tsv`) |

## Briques principales

| Domaine | Brique |
|---|---|
| Sources | Forgejo (miroir + fork `workspace/` à branches custom) + job de sync (pas de prune, détection des force-push, `git bundle`) |
| Orchestration et provenance | Tekton Pipelines LTS + Triggers (intercepteur HMAC Forgejo) + **Chains ≥ 0.29** (SLSA v1 ; mode **`dsse`** tant que [chains#2096](https://github.com/tektoncd/chains/pull/2096) n'est pas publiée (elle l'est dans v0.30.0 depuis le 05/11/2026, lu, non mesuré ; changement cassant #2041, voir [docs/04](docs/04-sante-projets.md)), puis `sigstore-bundle` en OCI referrers) ; contrôle strict de la signature d'image (`cosign/sign/v1`) |
| Dépendances | Hermeto (prefetch + SBOM), verrou natif mock, `.buildinfo` Debian ; snapshots Pulp en 2c |
| Construction | BuildKit avec démon éphémère par build (repli : Buildah), mock 6.x hermétique, sbuild unshare ; isolation Kata, gVisor ou user namespace |
| Stockage | Zot + ORAS (artefacts, fermetures, attestations) ; archive WORM en 2c |
| Signature | cosign + OpenBao Transit, horodatage RFC 3161, service OpenPGP isolé (HSM), TUF pour les clés publiques |
| Politique | Conforma (porte de release) + Kyverno ≥ 1.19.2 (admission) ; VSA émises par nous |
| SBOM et vulnérabilités | Syft, Grype (base datée), OSV, Dependency-Track v5 (projection), VEX (OpenVEX signé) |
| Licences | Syft + REUSE (2b), ORT + ScanCode (2c) |
| Vérification | Rebuild **dans un domaine d'administration distinct**, diffoscope, reprotest |
| Observabilité | Prometheus + Alertmanager + Grafana (exploitation, puis KPI supply-chain dérivés des attestations) ; Loki + Alloy (journalisation d'audit, consultable dans Grafana) |

## Phases et effort

Les efforts sont en personnes-semaines (pw), estimés au départ : le total ne compte ni la 19b, ni les briques 08b à 08d, ni les 07c et 07d, ajoutées depuis. Une brique qui dépasse 2× son estimation déclenche une décision.

| Phase | Contenu | Effort |
|---|---|---|
| **1. Étude** (faite) | Étude, exigences, architecture, audit de santé, ADR 0001 provisoire | ~2 pw |
| **2a. Adopter ou assembler** (bancs terminés) | Grille pondérée fixée d'avance ; benchmarks Konflux, OBS, Nix (build) et Kyverno seul (politique) → **ADR 0000** | ~2,5 pw |
| **2b-1. Cœur L3** | Briques 01, 08, 19, 03, 04, 02, 07a, 10 | ~14 pw |
| **2b-2. Packaging** | Briques 05, 06, 09, 13a | ~7 pw |
| **3. ADR** | ADR 0001 (définitif), 0003, 0004, 0005, puis **point de décision « go 2c »** ; 0001 et 0003 acceptés le 02/12/2026, 0005 reporté à la 13b le 02/12/2026 ; « go 2c » donné le 02/12/2026 | ~1 pw |
| **2c. Élargissement** | Briques 07b, 13b, 11, 14, 15, 16, 17, 20 ; ADR 0002 et 0006 | ~18,5 pw |
| **4. E2E** | Projet réel mirroré : **Traefik** (Go + interface web yarn 4 embarquée), avec branche custom de packaging ; matrice complète ; sauvegarde/restauration (12) | ~4 pw |
| Option O8 | Radar amont et tableau de bord (18) | ~3 pw |
| **Total** | | **≈ 49 pw (≈ 52 avec O8)** |

## Briques et seuils

| # | Brique | Phase | pw | Seuil go/no-go |
|---|---|---|---|---|
| 01 | forgejo-sync | 2b-1 | 1 | Branche custom buildée ; force-push amont détecté et archivé ; `git bundle` exporté |
| 08 | trust-plane (k3s, puis RKE2 en 08b) | 2b-1 | 5,5 | Tekton + HMAC, Chains (stockage prouvé), OpenBao, job TSA (chemin de vérification choisi), Trusted Resources, Kyverno, Conforma, RBAC, nœuds dédiés, posture des pipelines ; **8 tests négatifs** échouent comme attendu |
| 08b | RKE2 à la place de k3s, durci CIS (ajoutée le 05/11/2026, décision du propriétaire ; hors du total ci-dessus) | 2b-1 | — | Tout `rejeu.sh` repasse de zéro sur RKE2 en profil CIS, sans KO, avec la même image `3a7ca1b1` ; les 8 tests négatifs repassent, test 6 compris, avec `kubeProxyReplacement=true` ; aucun compte de service lié à `cluster-admin` |
| 08c | durcissement du cluster et plan des secrets (ajoutée le 05/11/2026, exigence du propriétaire ; hors du total ci-dessus) | 2b-1 | — | Les 8 tests négatifs, la porte et les contrôles 6 et 7 repassent, cluster durci ; tous les ports d'hôte non listés sont refusés ; aucune règle Kyverno n'est en Audit à la fin |
| 08d | cert-manager (ajoutée le 05/11/2026 ; hors du total ci-dessus) | à l'exposition de services | — | Pas de seuil fixé : jalon lié à l'exposition de services et au choix d'une Gateway |
| 19 | observabilité exploitation | 2b-1 | 0,5 | Les 5 alertes critiques se déclenchent sur incident simulé |
| 19b | journalisation d'audit (ajoutée le 02/11/2026, exigence du propriétaire ; hors du total ci-dessus) | 2b-1 | 1 | Chaque source retenue retrouvée dans Grafana en moins de 2 min ; aucun secret dans Loki ; alerte « source muette » |
| 03 | deps-closure | 2b-1 | 1 | Fermetures restaurables par digest ; déduplication ≥ 50 % |
| 04 | hermetic-repro | 2b-1 | 1,5 | 0 connexion sortante ; 2 builds → même sha256 (binaire, image) ; fermeture altérée → build refusé, pour chaque gestionnaire |
| 02 | artefact-store + index | 2b-1 | 1,5 | Attestations récupérables ; `tools/index` répond en moins d'une minute |
| 07a | sbom-grype | 2b-1 | 1 | Sans egress ; la porte bloque un cas KEV |
| 10 | independent-replay | 2b-1 | 2 | Domaine distinct, clé de VSA séparée, ≥ 24 h : bit-identique + VSA |
| 05 | rpm-mock (rocky-9) | 2b-2 | 2,5 | Bit-identique ; 0 pod privilégié sur l'hôte |
| 06 | deb-sbuild (debian-13) | 2b-2 | 2 | Bit-identique ; 0 pod privilégié sur l'hôte |
| 09 | openpgp-signing | 2b-2 | 1,5 | rpm, deb et dépôt signés ; attestation de lien vérifiée |
| 13a | licences déclarées + REUSE | 2b-2 | 1 | 0 `NOASSERTION`, 0 violation ERROR, sources GPL attachées |
| 07b | DT v5 + VEX + OSV + score | 2c | 3 | Ré-ingest testé ; test négatif sur la correspondance des PURL dans les VEX |
| 07c | reconstruction de sample-app en Go 1.26.11 (ajoutée le 24/11/2026 : « oui » du propriétaire à la reconstruction, puis « Chantier à part » sur l'enveloppe ; hors du total ci-dessus) | — | 10 h | Image reconstruite en Go 1.26.11 par la pipeline de la plateforme, signée (Chains), admise par la porte, scannée par le CronJob : 0 entrée stdlib, entrées chi écartées par un VEX signé |
| 07d | deb de sample-app compilé en Go 1.26 amont (ajoutée le 26/11/2026, choix du propriétaire « Deb en Go 1.26 » ; hors du total ci-dessus) | — | 16 h | Deb compilé par Go amont (go1.26.11, archive vérifiée par sha256 et `.asc`) dans la racine de sbuild de l'image de builder construite par la pipeline de la plateforme, signé (Chains, OpenPGP de la 09), admis par la porte, scanné par le CronJob `scan/scan-sample-app-deb` sans entrée `stdlib@1.24.4` (seuil réécrit le 26/11 : celui de l'ouverture nommait trixie-backports) |
| 13b | ORT + ScanCode | 2c | 3 | 0 egress hors plateforme ; précision et rappel ≥ 95 % (avec un référent juridique) |
| 11 | builder-bootstrap | 2c | 1,5 | Toolchain Go StageX reproduite ; images mock et sbuild reconstruites ; **images Tekton, Conforma et Zot reconstruites depuis les sources** (leurs signatures amont ne sont pas vérifiables, voir doc 04 §5) |
| 14 | snapshots-distro | 2c | 2 | Rebuild offline depuis un snapshot ; ADR 0002 |
| 15 | archive-worm | 2c | 2 | Suppression refusée ; ADR 0006 |
| 16 | matrice complète | 2c | 4 | debian-12, ubuntu-24.04, alma-9, centos-stream-10 ; EL8 documenté |
| 17 | hermeticity-trace | 2c | 1,5 | Trace Tetragon `runtime-trace` signée |
| 20 | KPI supply-chain | 2c | 1,5 | 0 écart avec le recalcul depuis les attestations |
| 12 | backup-restore | 4 | 2 | Restauration complète, puis replay d'un ancien build |
| 18 | radar (option O8) | 4 | 3 | Voir le plan |
| 21 | applications déclarées (ajoutée le 29/12/2026, mise en œuvre de l'[ADR 0007](docs/adr/0007-constructions-agnostiques.md) ; hors du total ci-dessus) | — | 0,7 | Validé le 29/12/2026 : une application réelle autre que `sample-app` (caddy) construite en image depuis une déclaration approuvée, admise par la porte et rejouée au bit près ; image d'une autre source que la source déclarée refusée |
| 22 | deuxième application (ajoutée le 31/12/2026, suite de la 21 ; hors du total ci-dessus) | — | 0,45 | Validé le 31/12/2026 : valkey (C) construit en image sans modifier son code, vu par le scan, admis par la porte, rejoué au bit près ; une seule tâche pour caddy et valkey ; image d'une autre recette que la recette déclarée refusée par la vraie porte ; seule une application déclarée sans fermeture externe passe sans fermeture |

## Principes

- **Les attestations signées sont la source de vérité.** Index, score, Dependency-Track et métriques en sont des projections reconstructibles.
- **Portes binaires** (Conforma, Kyverno) et **score informatif** (versionné) sont séparés.
- **Tout est épinglé par digest.** Renovate est prévu pour les mises à jour, mais n'est pas encore configuré dans ce dépôt. Un projet « Risqué » n'est jamais utilisé.
- L3, reproductibilité et hermétisme sont **trois propriétés distinctes**, prouvées séparément.

## Ré-audit de santé

```bash
tools/health/scorecard.sh > /tmp/scorecard.md
```
