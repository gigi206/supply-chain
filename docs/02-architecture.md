# Architecture cible

> Architecture de l'**assemblage** confirmé par les bancs de l'ADR 0000 : Tekton + Chains et des briques complémentaires. Le noyau est celui de Konflux (Tekton, Chains, Hermeto, Conforma), mais Konflux lui-même est éliminé (17 contre 57), OBS et Kyverno seul ne sont pas adoptés, et Nix est en veille.
> L'ADR 0000 partait de l'hypothèse d'un « Konflux allégé » ; la plateforme assemblée couvre plus que Konflux (deb, Forgejo, Dependency-Track, rebuild indépendant, OpenPGP, observabilité), sans son opérateur, son interface ni son cadre multi-tenant.
> Les choix encore ouverts sont signalés par **[ADR xxxx]**.

## 1. Zones et composants

```mermaid
flowchart LR
  subgraph SRC["Zone Sources"]
    UP[(Dépôts amont<br/>GitHub / GitLab)]
    SYNC["Job de sync<br/>no-prune, refs/archive/*"]
    FMIR[("Forgejo<br/>mirror/PROJET")]
    FWS[("Forgejo<br/>workspace/PROJET<br/>branches custom")]
    UP --> SYNC --> FMIR --> FWS
  end

  subgraph BUILD["Zone Build (nœuds de build isolés : Kata / gVisor / userns) [ADR 0001]"]
    PF[Pod prefetch<br/>Hermeto · mock lock · .buildinfo<br/>egress contrôlé]
    BLD[Pod build<br/>BuildKit éphémère · mock · sbuild<br/>egress = 0]
    PUSH[Pod push<br/>ORAS / registre]
    PF --> BLD --> PUSH
  end

  subgraph TRUST["Zone Confiance (nœuds dédiés)"]
    TRIG[Tekton Triggers<br/>EventListener · intercepteur HMAC Forgejo<br/>espace dédié, hors de la zone build<br/>+ rattrapage des webhooks perdus]
    CH[Tekton Chains<br/>provenance SLSA v1]
    BAO[(OpenBao Transit<br/>clé provenance)]
    TSA[Job TSA RFC 3161]
    PGP[Service OpenPGP + HSM]
    EC[Conforma<br/>porte de release]
    KY[Kyverno<br/>admission]
    CH --> BAO
  end

  subgraph STORE["Zone Stockage"]
    ZOT[("Zot<br/>artefacts · fermetures · attestations<br/>OCI referrers")]
    IDX[tools/index<br/>index de provenance]
    PULP[("Instantanés rpm<br/>archive de l'utilisé dans Zot<br/>2c, ADR 0002")]
    WORM[("Archive WORM<br/>2c, ADR 0006")]
  end

  subgraph ANA["Zone Analyse"]
    SBOM[Syft + SBOM Hermeto]
    GRY[Grype<br/>base datée]
    DT[Dependency-Track v5<br/>projection 2c]
    ORT[ORT + ScanCode<br/>2c]
    SC[tools/score]
  end

  subgraph REPLAY["Domaine de replay (administrateur distinct)"]
    RB[Rebuild indépendant<br/>caches froids · reprotest]
    VSA[VSA signée<br/>clé dédiée]
    RB --> VSA
  end

  subgraph OBS["Observabilité (lecture seule)"]
    PROM[Prometheus + Alertmanager]
    GRAF[Grafana]
    PROM --> GRAF
  end

  FWS -- webhook signé --> TRIG
  TRIG -. rattrapage : tête de main<br/>relue chaque minute .-> FWS
  TRIG -- PipelineRun<br/>bundles signés --> PF
  PF -- fermeture --> ZOT
  PUSH --> ZOT
  BLD -. résultats TaskRun .-> CH
  CH -- attestation (bundle) --> ZOT
  TSA -- horodatage --> ZOT
  ZOT --> SBOM --> GRY --> SC
  SBOM --> DT
  ZOT --> ORT
  ZOT --> RB
  VSA --> ZOT
  ZOT --> EC
  EC -- verdict --> ZOT
  ZOT --> IDX
  ZOT --> WORM
  PGP --> ZOT
  ZOT --> KY
```

**Principes :**
- **Séparation des zones.** La clé de provenance (OpenBao) et Chains ne tournent jamais sur les nœuds de build. Le domaine de replay a son propre administrateur et sa propre clé.
- **Aucun secret dans la zone build.** Quiconque crée un TaskRun peut monter un secret de son espace, sans droit RBAC sur les secrets. Le secret HMAC du webhook et l'EventListener vivent donc dans un espace de la zone Confiance, et les identifiants de registre de Chains dans l'espace de Chains. Le compte des TaskRuns n'a aucun droit ni jeton monté. L'EventListener ne peut que créer des PipelineRuns dans l'espace des builds (brique 08, J6).
- **Tout est adressé par digest.** Commit git, images de build, tâches Tekton (bundles), fermetures de dépendances, snapshots, artefacts.
- **Les attestations sont la source de vérité.** Index, score, Dependency-Track et métriques en sont des **projections reconstructibles**.
- **Les métriques informent, elles ne décident jamais.** Les portes sont Conforma (release) et Kyverno (admission).

## 2. Flux d'un build

```mermaid
sequenceDiagram
  autonumber
  participant F as Forgejo (workspace)
  participant T as Tekton Triggers (HMAC)
  participant P as Pod prefetch
  participant B as Pod build (egress=0)
  participant Z as Zot
  participant C as Chains (+OpenBao)
  participant S as Job TSA
  participant A as Analyse (Syft/Grype/licences)
  participant R as Domaine de replay
  participant E as Conforma

  F->>T: push sur branche custom (webhook signé)
  T->>T: vérifie HMAC + anti-rejeu, crée le PipelineRun (bundles signés)
  T->>F: rattrapage chaque minute (Forgejo ne relivre jamais un webhook en échec) : tête de main lue, PipelineRun créé s'il manque, même gabarit [brique 08, J6]
  T->>P: prefetch (Hermeto / mock lock / .buildinfo)
  P->>Z: fermeture des dépendances (OCI, fichier par fichier) + SBOM Hermeto
  T->>B: build hermétique (SOURCE_DATE_EPOCH, images par digest)
  B->>Z: artefacts (binaire, image, rpm, deb via ORAS)
  B-->>C: résultats *_ARTIFACT_* / IMAGE_DIGEST
  C->>C: provenance SLSA v1 (slsa/v2alpha4), signée via OpenBao
  C->>Z: signature + attestation (mode dsse en attendant chains#2096, puis bundle en referrer ; en dsse, écritures du tag .att non atomiques : brique 08 ; contrôle exécutions/enveloppes : une enveloppe vérifiée par exécution signée à sujet image, brique 08, J8 ; en dsse, le compte de Chains garde le droit de réécrire les tags : mesuré, brique 08, J8)
  S->>Z: horodatage RFC 3161 par réconciliation périodique (CronJob, chaque minute, lecture de Zot seule) : par enveloppe de Chains vérifiée (clé de Chains, sujet = digest de l'image) avant toute demande au TSA, jeton du TSA (clé Transit tsa) sur la signature, bundle v0.3 réémis dans un dépôt séparé de celui de l'image [brique 08, J5 ; automatique en J6]
  Z->>A: SBOM, scan Grype (base datée), licences
  A->>Z: SBOM, résultats, VEX appliqués (attestations)
  Z->>R: provenance + entrées épinglées
  R->>R: rebuild offline, caches froids, ≥ 24 h, comparaison sha256
  R->>Z: VSA signée (clé du domaine de replay) + diffoscope si écart
  Z->>E: provenance + VSA + SBOM + vulns + licences
  E->>Z: verdict de la porte (attestation) → release ou rejet
```

## 3. Modèle de provenance (SLSA v1.0, produite par Chains)

Esquisse des champs attendus. Chains remplit la structure ; les tâches de confiance fournissent les résultats typés.

```json
{
  "_type": "https://in-toto.io/Statement/v1",
  "subject": [{ "name": "zot.example/artifacts/app/rpm", "digest": { "sha256": "…" } }],
  "predicateType": "https://slsa.dev/provenance/v1",
  "predicate": {
    "buildDefinition": {
      "buildType": "https://tekton.dev/chains/v2/slsa-tekton",
      "externalParameters": {
        "git": { "url": "forgejo.example/workspace/app", "ref": "refs/heads/custom/el9", "commit": "…" },
        "target": "rocky-9", "SOURCE_DATE_EPOCH": "…"
      },
      "internalParameters": { "…": "drapeaux de Pipelines, labels et annotations du PipelineRun ; ni hermetic, ni isolation, ni cpuModel (option (c), 30/10/2026)" },
      "resolvedDependencies": [
        { "uri": "git+forgejo.example/workspace/app@refs/heads/custom/el9", "digest": { "sha1": "…" } },
        { "uri": "oci://zot.example/builders/mock-rocky9", "digest": { "sha256": "…" } },
        { "uri": "oci://zot.example/deps/app/hermeto", "digest": { "sha256": "…" } },
        { "uri": "oci://zot.example/deps/app/mock-buildroot-lock", "digest": { "sha256": "…" } },
        { "uri": "oci://zot.example/tekton/tasks/build-rpm", "digest": { "sha256": "…" } }
      ]
    },
    "runDetails": {
      "builder": { "id": "https://supply-chain.example/builders/tekton-chains@v1" },
      "metadata": { "invocationId": "…", "startedOn": "…", "finishedOn": "…" },
      "byproducts": [{ "name": "sbom-hermeto", "digest": { "sha256": "…" } }]
    }
  }
}
```

Points à valider en brique 08 :
- `internalParameters.hermetic` et `isolation` doivent être inscrits **par la plateforme** (configuration Chains et paramètres de la tâche de confiance), pas par le code de build. **Mesuré en brique 08 (J6)** : Chains v0.29.9 n'a aucune clé de configuration pour `internalParameters`, et les paramètres d'une tâche ou d'un PipelineRun vont dans `externalParameters`. En `slsa-tekton`, `internalParameters` contient les drapeaux de Pipelines et les labels et annotations du PipelineRun au moment de la signature. Ce sont des déclarations de son créateur (ou de la Pipeline signée, dont Pipelines recopie les labels sans écraser ceux du PipelineRun), que Chains signe sans les vérifier. Le choix du canal (labels posés par les créateurs de confiance, labels de la Pipeline signée, ou contrôle de l'isolation sur le TaskRun signé plutôt que dans `internalParameters`) a d'abord été reporté à J7. **Décision du propriétaire (30/10/2026, validation du plan de J8) : option (c).** Rien n'est inscrit dans `internalParameters`. La porte juge l'isolation sur le TaskRun signé : `runtimeClassName: kata` du TaskRun de `construire-image`, signé deux fois dans la provenance (mesuré en J7). Trous : un `runtimeClassName` venu d'un `default-pod-template` ou d'une mutation n'est pas écrit dans la spec ; `hermetic` repose sur la NetworkPolicy `construction-sans-sortie`, un état du cluster absent de la provenance ; `cpuModel` passerait par un `nodeSelector` du gabarit, à mesurer. **Mesuré en J8** ([journal](../poc/bricks/08-trust-plane/resultats/preuves-reglec.log)) : la règle `porte.construction_kata` de la porte exige `kata` dans le TaskRun de `construire-image` signé, et ignore les `taskRunSpecs` déclarés. Sur des témoins signés par une clé jetable, munis de la provenance réelle, un TaskRun sans `runtimeClassName` ou en `runc` est refusé par cette seule règle, même quand les `taskRunSpecs` disent `kata`. Sans TaskRun de `construire-image`, la règle passe à vide. La spec du TaskRun n'est pas le pod : la RuntimeClass réelle du pod n'est pas dans la provenance, et l'exécution sous Kata reste garantie par l'admission (Pod Security). `hermetic` et `cpuModel` restent sans preuve dans la provenance ;
- un sujet non-image (rpm) passe par la référence ORAS avec `isBuildArtifact: true` (déduit du code de Chains, à tester).
- **buildType** (brique 08, J6) : la bibliothèque de Conforma ne lit les tâches (`trusted_task`, `tasks`) que dans le TaskRun complet que Chains écrit en buildType `https://tekton.dev/chains/v2/slsa-tekton`. Avec `…/v2/slsa`, `trusted_task` passe à vide. **Décision du propriétaire (30/10/2026) : `slsa-tekton`** (ci-dessus). La provenance porte alors le TaskRun complet de chaque tâche (environ 12 ko au lieu de 2,5 ko) et les labels et annotations du PipelineRun dans `internalParameters`, qui diffèrent selon le chemin de création. Mesuré : entre le rattrapage et l'EventListener, seuls les labels de chaque créateur diffèrent, et la porte rend le même verdict.

## 4. Organisation du stockage (Zot)

| Dépôt OCI | Contenu | Referrers attachés |
|---|---|---|
| `sources/<projet>` | `git bundle` horodatés (copie WORM en 2c) | horodatage |
| `deps/<projet>/<type>` | Fermetures : Hermeto, verrou mock, paquets du `.buildinfo` (couches par fichier) | SBOM Hermeto |
| `builders/<image>` | Images de build construites par la plateforme | provenance, SBOM, signature |
| `tekton/{tasks,pipelines}/<nom>` | Bundles Tekton signés (Trusted Resources) ; la pipeline désigne ses tâches par bundle et digest | aucun : la signature est une annotation de l'objet dans le bundle (`tekton.dev/signature`, brique 08, J6) |
| `artifacts/<projet>/{bin,image,rpm,deb}` | Artefacts livrés | provenance, SBOM, VEX, résultats de scan, licences (NOTICE, SBOM « concluded »), **VSA de replay**, horodatage, verdict de la porte, **bundle de sources GPL**, attestation de lien OpenPGP |

**`tools/index`** se reconstruit à partir de Zot (listes et événements CloudEvents). Il répond en moins d'une minute à deux questions :
- « artefacts construits avec le digest X » (builder, dépendance, tâche) ;
- « attestations d'un sha256 brut » (rpm/deb).

## 5. Porte de politique et score

```mermaid
flowchart LR
  ATT[Attestations<br/>provenance · VSA · SBOM · vulns · VEX · licences · TSA] --> GATE{Conforma<br/>porte binaire}
  GATE -- OK --> REL[Release + verdict attesté]
  GATE -- KO --> REJ[Rejet + raison]
  ATT --> SCORE[tools/score v1<br/>informatif, versionné]
  SCORE --> MET[metrics-exporter → Grafana]
```

**La porte rejette** si l'une de ces conditions est vraie :
- provenance ou signature invalide ;
- tâche non approuvée (`trusted_task`). **Mesuré en brique 08 (J8, test 7)** : seule la provenance de PipelineRun la plus récente est jugée, et une provenance non approuvée plus ancienne n'empêche pas l'admission ([journal](../poc/bricks/08-trust-plane/resultats/preuves-test7.log)) ;
- source non attestée : la source attendue (dépôt et commit) vient de la plateforme, jamais de la provenance jugée (mesuré en J8 : `3a7ca1b1` admise avec la bonne source, refusée avec une autre révision ou un autre dépôt) ;
- VSA de replay absente ou KO (hors EL8) ;
- MAL- ;
- KEV sans VEX ;
- violation de licence ERROR ;
- horodatage invalide : chaque attestation jugée doit avoir un bundle horodaté valide (clé de provenance, sujet, jeton du TSA) qui porte sa propre signature ; un bundle valide du même digest, mais d'une autre enveloppe ou d'une autre image, ne suffit pas (mesuré en brique 08, J8, test 8 : [journal](../poc/bricks/08-trust-plane/resultats/preuves-test8.log)).

**Score informatif v1** :
- 35 % vulnérabilités après VEX (CVSS × EPSS) ;
- 25 % intégrité (L3 vérifié, reproduit, signé) ;
- 25 % santé amont (Scorecard ; posture CI en O8) ;
- 15 % licences, fraîcheur et qualité SBOM.

EL8 n'est pas mis automatiquement à 0.

## 6. Clés et confiance [ADR 0003]

| Clé | Stockage | Usage | Rotation |
|---|---|---|---|
| Provenance | OpenBao Transit (zone Confiance) | Signatures Chains | Périodique ; horodatage pour la vérifiabilité dans le temps |
| Horodatage (TSA) | OpenBao Transit, clé `tsa` distincte de la clé de provenance (zone Confiance), certifiée par une **racine TSA dédiée**, hors de la CA TLS (brique 08, J5) | Jetons RFC 3161 du job d'horodatage | Certificat feuille annuel ; racine longue, hors ligne en production |
| Tâches et pipelines (Trusted Resources) | PoC : fichier 0600 sur l'hôte d'administration (brique 08, J6) ; en production, KMS ou HSM hors de la zone build | Annotation `tekton.dev/signature` des tâches et pipelines publiés en bundles dans `tekton/` (tkn), vérifiée par le contrôleur de Pipelines (VerificationPolicy, clé publique en clair) | Distincte des clés de provenance et du TSA ; rotation par republication des bundles |
| VSA | KMS du **domaine de replay** | Résultats de replay | Indépendante de la clé de provenance |
| OpenPGP dépôts et paquets | HSM du service de signature isolé | `rpmsign`, `debsign`, `Release`/`repomd` | Expiration planifiée, révocation |
| Racine TUF | **Hors ligne** (cérémonie) | Distribution des clés publiques | Seuils, cérémonie documentée |

## 7. Observabilité

- **Exploitation (2b-1)** : kube-prometheus-stack. Métriques de Tekton, Kyverno, Zot, OpenBao et Forgejo. **5 alertes critiques** :
  - OpenBao scellé ;
  - échec de signature Chains ;
  - replay non bit-identique ;
  - miroir en retard de plus de 24 h ;
  - refus Kyverno anormaux.
- **KPI supply-chain (2c)** : `tools/metrics-exporter` dérive les métriques **des attestations** (taux L3 vérifié, taux de replay identique, KEV ouvertes et délai de correction, couverture VEX, violations de licences, âge des pins et des clés). Seuil : 0 écart avec le recalcul.
- Grafana et Prometheus tournent en **lecture seule**, hors des nœuds de confiance. Les tableaux de bord sont versionnés dans git.

> **Additif du 05/11/2026 (état du PoC, briques 19 et 19b)** : kube-prometheus-stack n'a pas été déployé. Prometheus, Alertmanager et Grafana tournent en services systemd durcis sur `sc-stockage`, et les 5 alertes se sont déclenchées sur incident simulé. La journalisation d'audit, absente de ce document, a été ajoutée le 02/11/2026 sur exigence du propriétaire : Alloy collecte sur les nœuds, Loki stocke, et tout se consulte dans Grafana. Détails : [brique 19](../poc/bricks/19-observabilite/README.md), [brique 19b](../poc/bricks/19b-journalisation/README.md).

## 8. Choix ouverts

| ADR | Question | Quand |
|---|---|---|
| 0000 | Adopter Konflux ou OBS, ou assembler ? Challengers Nix (build) et Kyverno seul (politique). **Tranché par les bancs : assembler** | Fin de 2a (bancs terminés) |
| 0001 | Runtime et isolation (k3s, Kata, gVisor, userns) ; infra du PoC ; administrateur du replay | Provisoire en phase 1, définitif en phase 3 (version définitive acceptée le 02/12/2026) |
| 0002 | Snapshots de distros : Pulp ou aptly ; fermetures ; si Pulp, plugins manquants à écrire, comme `pulp_go` (exigence du propriétaire, 30/10/2026). **Additif du 03/12/2026** : [ADR 0002](adr/0002-snapshots-distro.md) accepté (« Accepter l'ADR 0002 ») ; Pulp non retenu (« Arrêter Pulp ici ») ; instantanés rpm = archive de l'utilisé dans Zot ; deb inchangé | Fin de 2c |
| 0003 | Clés, OpenPGP, TSA, TUF, PKI TLS (cert-manager et PKI d'OpenBao, reporté le 02/11/2026) | Phase 3 (accepté le 02/12/2026) |
| 0004 | Vulnérabilités et VEX (OpenVEX ou CSAF) | Phase 3 |
| 0005 | Licences (politique, curations) | Brique 13b (reporté de la phase 3 le 02/12/2026) |
| 0006 | Archive WORM (Ceph hors cluster ou S3 Object Lock compliance) | Fin de 2c |
| 0001 | **Cluster final** (note du propriétaire du 30/10/2026, hors PoC) : Kubernetes sécurisé (durcissement RKE2, audit), journalisation, métriques et alertes ; **mTLS entre services par un service mesh** (Linkerd, Istio, ou Cilium : retenu comme contrôleur réseau pour le PoC le 30/10/2026, à confirmer pour le cluster final). Chaque candidat est d'abord évalué au doc 04 | Mise en place du cluster final, pas dans le PoC |
