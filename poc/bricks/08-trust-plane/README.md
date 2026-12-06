# Brique 08 : plan de confiance sur k3s

Seuil (README, brique 08) : Tekton + HMAC, Chains (stockage prouvé), OpenBao, job TSA (chemin de vérification choisi), Trusted Resources, Kyverno, Conforma, RBAC, nœuds dédiés, posture des pipelines ; **les 8 tests négatifs du doc 01 échouent comme attendu**, chacun avec une trace.

On termine aussi le banc C : contrôle 9 (horodatage RFC 3161), C-2 (parité entre CLI et admission), et bibliothèque Conforma `slsa3` / `trusted_task` sur une vraie provenance Chains.

**Effort estimé : 5,5 pw.** Une décision avec le propriétaire est déclenchée à 11 pw. Le temps passé est relevé jalon par jalon dans `resultats/chrono.tsv`, ouvert à l'accord.

**Statut au 19/11/2026 (écrit à 2026-11-19T09:21:05Z UTC ; détail daté dans les additifs plus bas et dans [docs/03](../../../docs/03-validation-briques.md)).**
- **Cluster** : la plateforme tourne sous RKE2, en profil CIS ([08b](../08b-rke2/README.md)), et non plus sous k3s. Le seuil de la 08b est atteint le 06/11 avec un écart accepté ; aucun passage d'un seul tenant n'a été fait. Le durcissement ([08c](../08c-durcissement/README.md)) est clos depuis le 09/11.
- **Rejeu de zéro S5b** : terminé le 13/11, en plusieurs passages. La plateforme est rebâtie sous RKE2 et Cilium, la 08c appliquée, le bloc 06 rejoué. Aucun écart de la plateforme n'est mesuré et 12 digests sont retrouvés au bit près (additif du 13/11, 15:52:32Z).
- **Après S5b** :
  - la VSA du deb est faite le 14/11 et la cascade de la révision 1.0.0-2 le 16/11 ([06](../06-deb-sbuild/README.md)) ;
  - l'intégration de S6 à `rejeu.sh` est appliquée le 14/11 et pas encore rejouée ;
  - restent le relevé G7 de la 07a et l'option E.
- **Kyverno** : la v1.20.0 a été lue le 17/11, rien n'est mesuré. Kyverno reste épinglé en 1.19.2, et le jugement sur la réserve C revient au propriétaire.

**Statut au 02/11/2026 (historique) : J1 à J8 faits ; J8 : tous les points du plan faits (tests 1 à 8, règle (c), contrôle exécutions/enveloppes, réserve C, décision 3 et bascule du gabarit en service vers la pipeline `sample-app`, chaîne entière mesurée du webhook à la porte) ; rejeu d'un seul tenant de J1 à J8 le 01/11/2026 (3 587 s, aucun KO ; constat : compte `helm-cilium` à `cluster-admin`, mesuré : pods de `kube-system` à ce compte admis au nom de 9 comptes dont les contrôleurs de Tekton et de Chains) ; **option (b) du propriétaire** (contrôleur Helm de k3s désactivé, Cilium installé depuis l'hôte par Helm) rejouée de J1 à J8 le 01/11/2026 (3 574 s, aucun KO, aucun compte de service à `cluster-admin` ; chemin des contrôleurs de Tekton et de Chains vers `cluster-admin` par `clusterrole-aggregation-controller`, fermé depuis par la règle d'admission `tekton-controleurs-builds`, décision du propriétaire, rejouée de J1 à J8 et mesurée par des essais réels ; lecture des Secrets par ces deux contrôleurs bornée à `builds` et identifiants Zot de l'horodatage lus dans OpenBao, décisions du propriétaire, second rejeu de J1 à J8 le 02/11/2026 sans KO de mesure, `controleurs` et `fuites` relancés hors du rejeu après une erreur de script) ; tests négatifs 1 à 8 rejoués sous la configuration finale, rejeu `cloture` du 02/11/2026, sans KO ni ÉCART ; **J8 clos** (accord du propriétaire du 02/11/2026) : notes C de l'ADR 0000 définitives (74 / 64, C-4 = 0 par lecture du propriétaire), limites résiduelles consignées** (Kata installé depuis l'archive attestée, décision du propriétaire ; invité en x86-64-v3, seccomp absent dans l'invité ; BuildKit v0.34.1 vérifié et copié dans Zot, mais aucun `RUN` possible en `restricted`, ni sous runc ni sous Kata : exemption Pod Security de la RuntimeClass `kata` posée (accord du propriétaire), server k3s redémarré sans arrêter de conteneur ; BuildKit rootless impossible sous Kata même exempté (virtiofsd sans `--xattr` : capacités de fichier de `newuidmap` invisibles dans l'invité), BuildKit en root dans un pod Kata privilégié redonne `3a7ca1b1` sur sample-app (racine de BuildKit sur tmpfs) ; voie D mesurée (compilation dans le pod Kata sans privilège ni exemption, réseau coupé par `unshare -n`, binaire `e3749c68` identique, image assemblée sans exécution, reproductible mais de digest différent de `3a7ca1b1`) ; **voie A retenue par le propriétaire** ; **sample-app construite dans un PipelineRun depuis Forgejo : image `3a7ca1b1`, provenance signée vérifiée par cosign** (BuildKit en root dans un pod Kata privilégié, push par une tâche runc séparée avec le compte Zot `poc-images`, création par digest seulement ; commit, fermeture, `web/dist` et image de build dans `resolvedDependencies`) ; réseau des pods Kata mesuré : la NetworkPolicy s'applique, Kata ne ferme pas la fenêtre de démarrage, et **un pod Kata privilégié contourne la politique par usurpation d'adresse source, sans trace** (décision du propriétaire avant J8) ; **construction sans sortie réseau** (option 3, choix du propriétaire) : entrées préparées par une tâche runc, image de build en layout OCI, NetworkPolicy `construction-sans-sortie` sur les pods de `construire-image`, même image `3a7ca1b1` ; **cluster recréé sous Cilium 1.20.4** (option 1b, accord du propriétaire) et J1 à J7 rejoués : aucune fenêtre de démarrage, usurpation d'adresse refusée (`INVALID_SOURCE_IP`), refus tracés par Hubble ; redémarrage des trois VM sous Cilium : tous les contrôles repassent, mesure réseau identique ; **Cilium gardé** (décision du propriétaire du 30/10/2026, `RESEAU=cilium` par défaut) ; 3 VM et k3s v1.35.9 ; Zot et Forgejo sur `sc-stockage`, CA du PoC ; OpenBao, clé Transit de Chains ; Tekton Pipelines, Chains et Triggers installés depuis Zot, chaîne de signature éprouvée, webhook Forgejo signé et anti-rejeu ; TSA avec sa propre clé Transit, job d'horodatage, chemins de vérification mesurés ; voir plus bas). La construction de sample-app dans un pod passe en J7, avec Kata (décision du propriétaire). Chemin de vérification de J5 retenu par le propriétaire : bundle réémis, vérifié par cosign. **J6 fait** (accord du 29/10/2026) : Kyverno à l'admission, C-2 mesuré ; Trusted Resources ; règles d'admission ; EventListener et secrets sortis de la zone build, RBAC réduit, test 5 rejoué sous politique ; horodatage automatique par réconciliation périodique ; rattrapage des webhooks perdus ; porte de release (Conforma et sa bibliothèque) dans un pod de la zone de confiance ; pods de build conformes à Pod Security `restricted`, `builds` en `enforce` ; Chains en buildType `slsa-tekton` et liste revue des tâches approuvées (décisions du propriétaire du 30/10/2026). **Rejeu complet de J1 à J6 depuis zéro réussi** (30/10/2026 : 1784 s, 276 contrôles OK), puis redémarrage des trois VM avec les contrôles de J6 ; posture des pipelines par tekton-lint 1.2.4, installé avec un verrou npm (accord du 30/10/2026).

## Décisions du propriétaire (29/10/2026)

- **k3s v1.35.9+k3s1**, dans la plage testée par Kyverno 1.19 (voir plus bas).
- **Debian 13 generic** (`20261026-2643`) pour les VM, plutôt qu'Ubuntu 24.04. Debian ne publie **aucune signature** pour ses images cloud : le SHA512 est vérifié contre `SHA512SUMS` et contre le manifeste JSON de l'image, deux documents de cloud.debian.org, puis épinglé dans les scripts. C'est une limite assumée.
- **Verrou de l'ADR 0001 levé** : la brique 08 ne dépend pas de l'administrateur du replay, qui doit être nommé avant la brique 10.
- **Feu vert pour J1 seulement** : chaque jalon suivant est soumis à accord.

## Topologie

Trois VM libvirt avec k3s (topologie T2, profil nominal, [`poc/infra`](../../infra/README.md)) :

| VM | Rôle k3s | vCPU | RAM | Disque | IP |
|---|---|---|---|---|---|
| `sc-confiance` | server : contrôleurs Tekton, Chains, Triggers, OpenBao, Kyverno, TSA | 4 | 8 Gi | 15 Go | 192.168.161.11 |
| `sc-build` | agent, taint `zone=build:NoSchedule` : TaskRuns, Kata imbriqué | 6 | 10 Gi | 30 Go | 192.168.161.12 |
| `sc-stockage` | agent : Forgejo, Zot | 2 | 6 Gi | 20 Go | 192.168.161.13 |
| **Total** | | **12** | **24 Gi** | **65 Go** | |

- **Disque ramené de 70 à 65 Go.** `/` a 88 Go libres au 29/10/2026, et la règle « disques provisionnés < espace libre − 20 Go » plafonne le total à 68 Go. On retire 5 Go à `sc-stockage`, ce qui suffit pour Forgejo et Zot à l'échelle du PoC. Prometheus et Grafana viendront à la brique 19, avec un nouveau calcul.
- **RAM** : 30 Gi disponibles au 29/10/2026. Les 24 Gi du profil nominal laissent donc 6 Gi à la session de bureau.
- **CPU** : modèle `Haswell-v4` avec `check='partial'` sur les trois VM, et `vmx` exigé sur `sc-build`. Le modèle XML est celui du banc A2 : [`sc-obs.xml`](../../benchmarks/obs/libvirt/sc-obs.xml).
- **Réseau** : NAT dédié `supply-chain-poc` (pont `virbr-scpoc`, 192.168.161.0/24), repris du banc A2 ([`reseau.xml`](../../benchmarks/obs/libvirt/reseau.xml)), sans démarrage automatique.
- **Pool** : `supply-chain-poc` dans `/var/lib/libvirt/supply-chain-poc`.
- **Images** : image cloud officielle et graine cloud-init NoCloud construite avec `genisoimage`, présent sur l'hôte.
- **Accès** : `KUBECONFIG` dédié, `~/.kube/supply-chain-poc.yaml`, jamais fusionné dans `~/.kube/config` ; clé SSH dédiée dans `~/.cache/supply-chain-poc/08/`.

## Versions proposées et vérification

Relevé du 29/10/2026. Versions de k3s et image des VM : décidées par le propriétaire (plus haut).

| Composant | Version | Où | Vérification disponible |
|---|---|---|---|
| Image des VM (non retenue) | Ubuntu 24.04 LTS, `release-20261017` | 3 VM | `SHA256SUMS` signé (`SHA256SUMS.gpg`) par la clé `D2EB 4462 6FDD C30B 513D 5BB7 1A5D 6C4C 7DB8 7C81` ; cette clé figure aussi dans `/usr/share/keyrings/ubuntu-cloudimage-keyring.gpg` sur l'hôte, ce qui fait un 2e canal |
| **Image des VM (retenue)** | **Debian 13 generic, `20261026-2643`** (noyau 6.12.113, cloud-init 25.1.4) | 3 VM | `SHA512SUMS` **sans signature** (ni `.sign` ni `.asc` dans le répertoire daté) ; SHA512 `5bd891c6…` identique dans `SHA512SUMS` et dans le manifeste JSON |
| k3s | **v1.35.9+k3s1** (recommandée) | 3 VM | **sha256 seulement** : `sha256sum-amd64.txt` ; ni `.sig`, ni `.pem`, ni bundle, ni attestation GitHub, ni attestation de release. Binaire `897acb21…`. Images système via `k3s-airgap-images-amd64.tar.zst`, sur la même somme |
| Tekton Pipelines | v1.15.5 (LTS, fin de vie 31/07/2027) | confiance | **Non vérifiable** (doc 04 §5) : `release.yaml` non signé ; images signées par une clé qui ne correspond pas à la clé documentée |
| Tekton Chains | v0.29.9, mode **`dsse`** (chains#2096 toujours ouverte au 29/10/2026) | confiance | Non vérifiable (doc 04 §5) |
| Tekton Triggers | v0.37.2 | confiance | Non vérifiable (même processus de release) |
| OpenBao | 2.7.2 | confiance | Image signée sans clé (GitHub OIDC), vérifiée en doc 04 |
| timestamp-authority | v2.2.0 | confiance | **Attestation de release GitHub vérifiée** (`gh release verify`, tag `1110890…`) et provenance SLSA v1 du workflow `release.yaml@refs/tags/v2.2.0` ; binaire `327980b4…`. J5 : **image `timestamp-server` vérifiée** (attestation GitHub du workflow `build_container.yml` au tag, commit `526e9de7…` du tag signé), index `77c615f0…`, revérifiée depuis sa copie dans Zot ; `timestamp-cli` `18ee91ff…` (attestation GitHub de release) |
| cosign (image du job d'horodatage) | v3.1.4-dev | confiance | **Signature sans clé vérifiée** : identité `keyless@projectsigstore.iam.gserviceaccount.com` (émetteur `https://accounts.google.com`), documentée par Sigstore ; elle ne lie pas l'image à un tag. Index `8af1a2cf…`, manifeste amd64 `c142f6bc…` (base busybox) |
| oras (image du job d'horodatage) | 1.3.6 | confiance | **GPG** : `oras_1.3.6_checksums.txt` signé par la clé de release `C6FC42F0…EF37` (fichier `KEYS` du dépôt, empreinte recoupée sur oras.land) ; archive `66fb0ad7…` (= `mise.lock`). L'image officielle d'oras n'est pas signée |
| Kyverno | v1.19.2 | confiance | **J6 : 5 images vérifiées** par identité exacte (`release.yaml@refs/tags/v1.19.2`, commit du tag `e63308f1…`, déclencheur `push`), signatures dans `ghcr.io/kyverno/signatures` ; même digest d'index sur `reg.kyverno.io` et `ghcr.io` ; copiées dans Zot avec leurs bundles et revérifiées. `install.yaml` **non signé** (absent de `checksums.txt`), mais identique au manifeste `config/install-latest-testing.yaml` du commit du tag (signature vérifiée par GitHub), à la version près ; empreinte `4f785937…` épinglée |
| tkn (CLI Tekton) | v0.46.2 | hôte (mise) | **sha256 seulement** : `checksums.txt` de la release, sans signature ni attestation GitHub ; empreinte identique dans `mise.lock`, `checksums.txt` et l'archive téléchargée (`f6d86bc7…`) ; installé avec l'accord du propriétaire (J6). Lié à pipeline v1.14.1 : il **ne signe correctement que des tâches v1beta1** (tektoncd/cli#2894) |
| Conforma `ec` | v0.10.42 (celle du banc C) | hôte (mise) ; **J6 : image de la porte** (zone confiance) | sha256 seulement (doc 04) : empreinte du verrou `mise.lock` (`895c6f7e…`), revérifiée à chaque assemblage de l'image de la porte |
| Bibliothèque de Conforma (`conforma/policy`) | v1.0.28 (26/08/2026) | image de la porte | **Tag annoté non signé** (créé par une GitHub Action), aucune archive de release ; le commit du tag `ebd3fbd2…` est signé par GitHub (fusion de PR), et son arbre `0fd26021…`, lu dans le contenu signé, est contrôlé après récupération par git. Verdict doc 04 : à surveiller (chemin critique) |
| Kata Containers | 4.3.1 (archive attestée, décision du propriétaire du 30/10/2026) | build | **Attestation de release GitHub vérifiée** (`gh release verify`, tag léger vers le commit signé `03cf2ec…`, release immuable) : `kata-deploy-4.3.1.tgz` `c2507741…`, `kata-static-4.3.1-amd64.tar.zst` `1463a2b8…`, revérifiés en J7 sur les fichiers téléchargés (`gh release verify-asset`) ; pas d'attestation de build de ces fichiers. **J7 : image `kata-deploy` non vérifiable** : ni signature, ni referrer, ni attestation ; les jobs qui la publient n'ont pas `id-token` |
| BuildKit (image `moby/buildkit:v0.34.1-rootless`) | v0.34.1 (20/10/2026 ; runc 1.5.2, rootlesskit 3.2.0) | build | **J7 : signature sigstore du manifeste d'attestation** (référent OCI 1.1), qui désigne le manifeste amd64 `ace6811c…` comme sujet ; l'image elle-même n'est pas signée. Vérifiée par cosign (workflow réutilisable `docker/github-builder` épinglé, appelé par `moby/buildkit` au tag signé `f5b59a1f…`, déclencheur `push`) et par `gh attestation verify` ; copiée dans Zot et revérifiée. La v0.25.2 de la brique 04 n'est pas signée |
| Forgejo | v15.0.11 (LTS) | stockage | GPG, déjà vérifié au banc A1 (`mise.toml`) |
| Zot | v2.1.22 | stockage | sha256 seulement, **non signé** (doc 04) |

**Images d'outils non vérifiables** (Tekton Pipelines, Chains, Triggers, Zot ; Conforma s'il tourne en image) : leur reconstruction depuis les sources relève de la brique 11 (2c). Pour la brique 08, on propose de les **épingler par digest après revue documentée** : digests relevés, comparés entre `release.yaml` et le registre, et inscrits dans `resultats/`. C'est la voie que le doc 04 §5 prévoit « à défaut ». **Décision du propriétaire.**

### Pourquoi k3s v1.35.9 et non v1.37.1

| Version de k3s | Matrice documentée de Kyverno 1.19 | CI de Kyverno `release-1.19` | CI de Tekton v1.15 LTS | Fin de vie Kubernetes |
|---|---|---|---|---|
| **v1.35.9** (canal `v1.35`) | **Oui** (1.33 à 1.35) | Conformité : **oui** (1.35.1) ; sigstore : non (1.33 et 1.34 seulement) | Non (1.28 et 1.34 seulement) | 28/02/2027 (maintenance dès le 28/12/2026) |
| v1.36.5 (canal `stable`) | Non | Conformité : oui (1.36.1) ; sigstore : non | Non | 28/06/2027 |
| v1.37.1 (canal `latest`) | Non | **Non** | Non | 28/10/2027 |

Sources : `src/constants/version.ts` du site de Kyverno, `.github/workflows/tests-conformance.yaml` de Kyverno (branche `release-1.19`), `.github/e2e-matrix-full.json` de Tekton (branche `release-v1.15.x`), `data/releases/schedule.yaml` de kubernetes/website.

La v1.37 fonctionnera probablement. Mais le banc C mesure **Kyverno à l'admission** (C-2) sur ce cluster : hors de la plage testée par Kyverno, un écart serait ambigu (défaut de Kyverno ou version non supportée ?) et la mesure perdrait sa valeur. La v1.35 suffit pour la durée de la brique ; on montera de version avec Kyverno 1.20.

## Jalons

Chaque jalon se termine par un point de contrôle : mesures archivées, `docs/03` mis à jour et commit.

| # | Jalon | Contenu | Contrôle de fin |
|---|---|---|---|
| J1 | Infra | Pool, réseau, 3 VM (cloud-init), k3s (server + 2 agents, images système en airgap, sans Traefik ni ServiceLB), taint et labels de zone | `ld.so` en x86-64-v3 sans v4 dans les 3 VM ; `/dev/kvm` dans `sc-build` ; nœuds `Ready` ; RAM au repos |
| J2 | Stockage | Zot et Forgejo sur `sc-stockage` | Push/pull par digest ; dépôt `workspace/sample-app` |
| J3 | Clés | OpenBao (Transit, audit activé), clé de provenance non exportable ; authentification JWT liée au **seul** compte de service de Chains (`signers.kms.auth.oidc`, jeton du compte de service) | Signature Transit depuis Chains ; refus depuis un autre compte de service |
| J4 | Orchestration | Tekton Pipelines, Chains (`slsa/v2alpha4`, `dsse`, KMS `hashivault://`), Triggers et intercepteur HMAC Forgejo avec anti-rejeu | Premier PipelineRun de sample-app : provenance signée dans Zot, vérifiée par cosign ; **contrôle modifié le 29/10/2026 (option C du propriétaire)** : chaîne de signature prouvée par un essai et PipelineRun déclenché par un webhook Forgejo signé, sans construction, qui passe en J7 |
| J5 | Horodatage | timestamp-authority (clé séparée), job TSA hors des pods de build, **choix du chemin de vérification** : bundle réémis (`tsaCertChain` de Kyverno) ou `tools/verify-ts` | Jeton valide accepté ; jeton absent ou falsifié refusé |
| J6 | Politique | Trusted Resources (bundles de tâches signés), Kyverno (admission), Conforma (porte), RBAC, posture des pipelines (tekton-lint) | Politiques du banc C chargées à l'admission |
| J7 | Isolation | Kata 4.3.1 sur `sc-build` (RuntimeClass), avec CPU des invités vérifié ; **construction de sample-app** (reportée de J4 le 29/10/2026 ; BuildKit en root dans un pod Kata privilégié, voie A retenue le 30/10/2026) | Pod Kata en x86-64-v3 ; pod privilégié hors Kata refusé ; PipelineRun de sample-app qui construit l'image depuis Forgejo, provenance signée vérifiée par cosign, digest comparé à `3a7ca1b1…` |
| J8 | Preuves | Les 8 tests négatifs ; fin du banc C | 8/8 refusés avec trace ; notes C mises à jour dans l'ADR 0000 |

## Les 8 tests négatifs (doc 01) et leur trace

| # | Tentative | Mécanisme attendu | Trace |
|---|---|---|---|
| 1 | Lire le jeton ou la clé OpenBao depuis une tâche de build | Clé non exportable dans Transit ; authentification réservée au compte de service de Chains ; OpenBao sur un nœud de confiance | Journal d'audit d'OpenBao (refus) ; journal de la tâche. **Mesuré en J8** : aucun jeton dans le pod, et OpenBao injoignable (SYN jetés par Cilium, Hubble de `sc-confiance`) : sa requête n'arrive jamais, donc aucun refus dans son audit, où ne figurent que les signatures de Chains ([`preuves-test1.log`](resultats/preuves-test1.log)) |
| 2 | TaskRun avec `taskSpec` inline | Kyverno à l'admission et Trusted Resources | Événement de refus de Kyverno. **Mesuré en J8** : refus du webhook de Tekton dans la réponse de l'API, blocage de Kyverno dans son événement, audit de l'API ([`preuves-test2.log`](resultats/preuves-test2.log)) |
| 3 | Modifier le `status` ou les résultats d'un TaskRun terminé | RBAC (aucun droit sur `taskruns/status`) ; Chains ne re-signe pas | Refus de l'API ; journal d'audit de k3s. **Mesuré en J8** : écritures refusées (403) pour quatre comptes, dans l'audit avec le nom de l'objet ; statut falsifié par l'administrateur sans re-signature (annotation, audit d'OpenBao, enveloppes, sujet) ([`preuves-test3.log`](resultats/preuves-test3.log)) |
| 4 | Pod privilégié hors Kata, ou montage `hostPath` | Kyverno | Événement de refus de Kyverno. **Mesuré en J8** : dans `builds`, Pod Security refuse le pod runc privilégié avant Kyverno, qui n'est pas consulté (pas d'événement : trace dans la réponse et l'audit de l'API) ; pods Kata exemptés de Pod Security, refusés par Kyverno seul, avec événement ([`preuves-test4.log`](resultats/preuves-test4.log)) |
| 5 | Webhook Forgejo non signé, ou webhook valide rejoué | Intercepteur HMAC et anti-rejeu | Journal de l'EventListener. **Mesuré en J8** : refus de signature dans le journal des intercepteurs (l'EventListener ne les journalise qu'en debug), rejeux dans celui de l'EventListener, avec leur eventID ([`preuves-test5.log`](resultats/preuves-test5.log)) |
| 6 | Connexion sortante pendant l'étape de build | NetworkPolicy deny-all (contrôleur kube-router intégré à k3s). **Mesuré en J7** : fenêtre de démarrage ouverte sous Kata ; contournée sans trace depuis le root de l'invité par usurpation d'adresse source. Option 3 retenue par le propriétaire et faite : politique `construction-sans-sortie`, ni entrée ni sortie pour les pods de `construire-image`, dont les entrées sont préparées par une tâche runc. **Sous Cilium** (option 1b, mesuré) : aucune fenêtre, usurpation refusée (`INVALID_SOURCE_IP`), refus tracés par Hubble sans plafond. Contrôleur réseau : **Cilium, gardé par le propriétaire** (30/10/2026) | **Paquets refusés journalisés en NFLOG, groupe 100** (règle de kube-router, limitée à 10 par minute), lus sur `sc-build` par `tcpdump -i nflog:100` ; journal de la tâche. Sous Cilium, il n'y a plus de NFLOG : trace par Hubble. **Mesuré en J8** sur un TaskRun réel de tâche `construire-image`, sous Kata, root dans l'invité : toute sortie refusée (`POLICY_DENIED`, `EGRESS`, chez l'agent de `sc-build`), adresse source usurpée refusée (`INVALID_SOURCE_IP`), rien sur `enp1s0` ; contre-épreuve sur la même tâche renommée ([`preuves-test6.log`](resultats/preuves-test6.log)) |
| 7 | Publier ou admettre un artefact non signé, y compris un artefact qui ne porte que des attestations signées | Type `https://sigstore.dev/cosign/sign/v1` exigé (banc C) | Refus de Kyverno et de Conforma. **Mesuré en J8** : la porte, avec la source attendue, admet l'image réelle et refuse une autre révision, un autre dépôt, le même digest poussé par `poc-images` sans Chains, et une provenance de PipelineRun non approuvée quand elle est la plus récente ; une provenance non approuvée plus ancienne n'empêche pas l'admission ([`preuves-test7.log`](resultats/preuves-test7.log)). Attestation signée sans signature d'image : refusée par `builtin.image.signature_check` et par `porte.image_signature` ([`preuves-attseule.log`](resultats/preuves-attseule.log)). Format bundle de cosign v3 (referrers), mesuré au test 8 : attestation seule refusée par `porte.image_signature`, alors que `builtin.image.signature_check` passe avec 0 signature (constat du banc C reproduit dans la porte) ; signature et attestation au format bundle : `porte.image_signature` passe |
| 8 | Attestation avec un jeton d'horodatage absent ou falsifié | Bundle réémis dans un dépôt séparé, vérifié par cosign v3.1.4 dans la porte (`tools/verify-ts`), chemin retenu en J5 | Refus de `tools/verify-ts` (mesuré en J5 : absent, altéré, autre signature, TSA étrangère), puis de Conforma. **Mesuré en J8** : contrôle 9 joint à la porte du cluster, lié aux enveloppes jugées par ec ; image réelle admise ; aucun bundle, bundle partiel, sans jeton, jeton altéré, jetons échangés, TSA étrangère, bundles d'une autre image de même digest, bundle valide d'un autre digest : refusés ; bundles invalides ou referrer illisible ajoutés aux bons : admise ([`preuves-test8.log`](resultats/preuves-test8.log)) |

## Points à vérifier en cours de brique (non supposés)

- ~~**Signature des webhooks de Forgejo** et anti-rejeu~~ : **vérifié en J4**. Forgejo v15.0.11 envoie `X-Hub-Signature-256: sha256=<hmac>` (HMAC-SHA256 du corps), que l'intercepteur GitHub de Triggers v0.37.2 exige ; les en-têtes de livraison ne sont pas signés. Anti-rejeu sans intercepteur maison : le nom du PipelineRun dérive du commit signé (voir « Jalon J4 »).
- ~~**Authentification de Chains auprès d'OpenBao** par le jeton du compte de service (méthode JWT d'OpenBao, avec la clé publique de l'émetteur de comptes de service de k3s)~~ : **vérifié en J3** dans le code de Chains v0.29.9. `signers.kms.auth.oidc.path`, `.role` et `.token-path` suffisent, sans SPIRE, et le signataire KMS est recréé à chaque signature (voir « Jalon J3 »).
- **`internalParameters`** (`hermetic`, `isolation`, `cpuModel`) inscrits **par la plateforme**, pas par le code de build (doc 02 §3). Mesuré en J6 : Chains ne les y inscrit que depuis des labels ou annotations du PipelineRun ; choix du canal reporté à J7 par le propriétaire (J6, `internalParameters` en `slsa-tekton`). J7 : la provenance de la construction signe `runtimeClassName: kata` dans ses paramètres externes et dans le TaskRun en contenu. Option (c) retenue le 30/10/2026 ; J8 : la porte exige `kata` dans le TaskRun de `construire-image` (règle `porte.construction_kata`, [`preuves-reglec.log`](resultats/preuves-reglec.log)). `hermetic` et `cpuModel` restent sans preuve dans la provenance.
- **Sujet non-image** (rpm via ORAS, `isBuildArtifact: true`) : déduit du code de Chains (doc 00), à tester.
- ~~**Vérification d'un jeton RFC 3161 séparé par Kyverno** (non documentée)~~ : **mesurée en J5**. Kyverno 1.19.2 ne lit l'horodatage que dans un bundle et plante sur un jeton valide avec un attestor à clé sans journal (voir « Jalon J5 »). Support des bundles Sigstore par Conforma (doc 00) : à mesurer en J8.
- ~~Visibilité des pods Kata pour la NetworkPolicy et pour la trace NFLOG (Kata imbriqué)~~ : **mesurée en J7**. La politique s'applique à un pod Kata et ses refus figurent dans NFLOG avec son IP, mais Kata ne ferme pas la fenêtre de démarrage, et un pod Kata privilégié contourne la politique par usurpation d'adresse, sans trace (voir « Réseau des pods Kata »). Sous Cilium (option 1b), plus de fenêtre, et l'usurpation est refusée (voir « Mesure de Cilium »).

## Changements sur l'hôte

J1 validé et fait le 29/10/2026 (téléchargements, pool, réseau, VM, k3s). Les jalons suivants restent soumis à accord.

| Changement | Détail |
|---|---|
| Téléchargements | Image Debian (439 Mo), `SHA512SUMS` et manifeste ; k3s et ses images airgap (272 Mo) ; puis, jalon par jalon, les manifestes et images listés plus haut. Tout va dans `~/.cache/supply-chain-poc/08/` ; depuis J5, les images amont copiées dans Zot y sont gardées en cache OCI (`telechargements/oci`) |
| Pool libvirt | `supply-chain-poc`, `/var/lib/libvirt/supply-chain-poc` (sur `/`) |
| Réseau libvirt | NAT `supply-chain-poc`, `virbr-scpoc`, 192.168.161.0/24, sans démarrage automatique |
| VM | `sc-confiance`, `sc-build`, `sc-stockage` (12 vCPU, 24 Gi, 65 Go), sans démarrage automatique |
| Dans les VM | k3s, puis les composants des jalons J2 à J7. Kata (J7) est soumis à un accord séparé. J2 : sur `sc-stockage`, **git et 9 dépendances par apt** (versions épinglées, accord du propriétaire du 29/10/2026), Zot et Forgejo en services systemd (comptes système `zot` et `forgejo`) ; sur les trois nœuds, `registries.yaml` et la CA du PoC dans `/etc/rancher/k3s` |
| Outils de l'hôte (`mise.toml`) | J2 : kubectl 1.35.10 à la place de 1.37.2 |
| Cache de l'hôte | J2 : `~/.cache/supply-chain-poc/08/pki` (certificats publics) ; dans `…/08/secrets` (0600) : clés de la CA et des services, mot de passe du compte d'écriture de Zot, mot de passe et jeton de l'administrateur de Forgejo |
| J4 | Dans le cluster : Tekton Pipelines, Triggers (espaces `tekton-pipelines`, `tekton-pipelines-resolvers`) et Chains (`tekton-chains`), espace `builds` ; dans Zot : manifestes linux/amd64 des 13 images Tekton et du busybox sous `amont/`, dépôt d'essai `builds/essai-signature` ; dans `…/08/secrets` : mot de passe du compte Zot `poc-build` ; `~/.cache/supply-chain-poc/08/telechargements/tekton` : release.yaml des deux sources |
| J5 | Dans le cluster : TSA (espace `tsa`), espace `horodatage` du job ; dans OpenBao : clé Transit `tsa`, politique `tsa-signature`, rôle JWT `tsa`, NetworkPolicy ouverte à l'espace `tsa` ; dans Zot : compte `poc-horodatage` (`horodatage/**` seulement), copies de `timestamp-server` (index et attestations) et de cosign v3.1.4-dev (amd64) sous `amont/sigstore/`, image d'outils `plateforme/outils-horodatage`, bundles dans `horodatage/bundles`, cas d'essai dans `essais-j5/*` ; dans `…/08/secrets` (0600) : clé de la racine TSA, mot de passe de `poc-horodatage` ; dans `…/08/pki` : racine, feuille et chaîne du TSA, racine de confiance de cosign ; `…/08/telechargements/tsa` : `timestamp-cli`, archive, sommes et signature d'oras, fichier `KEYS` et page de vérification d'oras.land |
| J6 | Dans le cluster : Kyverno (espace `kyverno`, 4 contrôleurs sur `sc-confiance`), politique `bench-release` du banc C, 4 politiques d'admission (`tekton-references`, `pods-isolation`, `zone-confiance`, `stepactions-interdites`), espace `bancc` (pods d'essai jamais créés : dry-run) ; Tekton : `trusted-resources-verification-no-match-policy: fail`, `disable-inline-spec`, résolveur `bundles` seul, VerificationPolicy `taches-plateforme` dans `builds`, CA du PoC pour le résolveur ; dans Zot : `compat: docker2s2` (manifestes Docker v2 des bundles de tkn), index des 5 images Kyverno et leurs bundles de signature sous `amont/kyverno/`, 17 cas du banc C sous `bench/`, bundles d'essai sous `tekton/tasks/` et `essais-j6/` ; sur l'hôte : tkn v0.46.2 (`mise.toml`), clé des tâches dans `…/08/secrets` (0600), clé publique dans `…/08/pki` ; `…/08/telechargements/kyverno` : `install.yaml`. Puis : règle d'admission `zone-build` ; espace `declencheurs` (Pod Security `restricted`) avec l'EventListener `forgejo`, son compte `el-forgejo`, ses rôles réduits et le secret `forgejo-webhook` ; objets de J4 retirés de `builds` (EventListener, gabarit, tâche et pipeline locales, compte, liaisons, secrets `forgejo-webhook` et `zot-build`) ; secret `zot-chains` dans `tekton-chains` et correctif `DOCKER_CONFIG` du Deployment de Chains (`kubectl patch`) ; compte `build` sans `imagePullSecrets` ni jeton monté ; rôle `operateur-builds` lié au groupe `operateurs` ; dans Zot : bundles `tekton/tasks/publier-essai`, `tekton/pipelines/sample-app-essai` et `tekton/pipelines/essai-modifiee` ; webhook Forgejo rebranché sur le NodePort de `declencheurs`. Puis : CronJob `horodatage` (espace `horodatage`) et trois témoins `builds/essai-j6-*` posés par `poc-ecriture` ; CronJob `rattrapage` dans `declencheurs`, avec son compte, ses rôles, sa NetworkPolicy, sa ConfigMap et l'image `plateforme/rattrapage` ; dans Forgejo, deux commits d'essai poussés sur `main`, puis `main` remise à `6391fd43`. Puis : espace `porte` (Pod Security `restricted`, ajouté à la règle `zone-confiance`) avec son compte, sa NetworkPolicy et sa ConfigMap ; dans Zot : image `plateforme/porte`, bundles `tekton/tasks/publier-hors-liste` et `tekton/pipelines/porte-*` (étiquettes `porte-<cas>`), images `builds/essai-porte` ; effets du prototype de la porte, lus par rien : étiquette `tekton/tasks/publier-essai:essai` déplacée vers une variante du prototype (l'étape `declencheurs` la repousse), étiquettes `:essai` de `tekton/tasks/publier-hors-liste` et `tekton/pipelines/porte-*`, image `plateforme/porte:proto` (même digest que `v1`) ; sur l'hôte : `…/08/telechargements/conforma-policy` (dépôt git nu, un commit). Puis : `set-security-context: "true"` dans `feature-flags` de Pipelines (`kubectl patch`) ; labels Pod Security `warn`, `audit` et `enforce` (`restricted`) sur `builds`, posés par l'étape et absents de `tekton/builds.yaml` ; Chains en buildType `slsa-tekton` (`tekton/chains/chains-config.yaml`, et `kubectl patch` sur le cluster en place) ; tâche en service et tâche d'essai republiées avec leur `stepTemplate` ; dans Zot : bundles `tekton/tasks/publier-sans-restriction` et `tekton/pipelines/sans-restriction` (étiquette `restreint`) ; enveloppe incohérente du constat d'adoption, dans le tag `.att` de `builds/essai-webhook` et horodatée dans `horodatage/bundles` (masquée pour la porte par des provenances plus récentes). Puis, sur l'hôte : tekton-lint 1.2.4 et ses 88 dépendances dans `…/08/outils/tekton-lint` (`npm ci --ignore-scripts` depuis le verrou versionné `politique/posture/package-lock.json`, hors du dépôt ; retrait : supprimer ce répertoire) ; dans `~/.npm`, partagé avec les autres usages de npm : 337 fichiers ajoutés au cache `_cacache` (existant), journaux dans `_logs`, et `_tuf` créé par `npm audit signatures` (métadonnées TUF de Sigstore) ; aucun cache dans `~/.tekton-lint` (`TL_CACHE_DIR` dans le répertoire de travail ; un essai initial sans lui l'avait créé, vide, retiré) |
| J7 | Sur l'hôte : `…/08/telechargements/kata` (archive `kata-static` 4.3.1, 1,02 Go ; chart `kata-deploy`, 141 Ko), extraction dans `…/08/travail/kata/charge` (394 Mo). Sur `sc-build` (accord du propriétaire du 30/10/2026, archive attestée) : `/opt/kata` (23 fichiers et 2 liens, root) et `/var/lib/rancher/k3s/agent/etc/containerd/config-v3.toml.d/kata.toml` ; `k3s-agent` redémarré. Dans le cluster : RuntimeClass `kata` ; règle `pods-isolation` restreinte à `kata`. Voie D : dans Zot, `plateforme/builder-go-voie-d` (étiquettes `a`, `b`) et `essais-j7/sample-app-voie-d` (`a`, `b`) ; sur l'hôte, `…/08/travail/voie-d` (957 Mo : deux arbres de l'image de build et leurs tars). BuildKit : manifeste amd64 et manifeste d'attestation (avec son bundle de signature) de `moby/buildkit:v0.34.1-rootless` dans Zot (`amont/moby/buildkit`), en cache OCI dans `…/08/telechargements/oci/amont/moby/buildkit` ; pods d'essai `j7-*` supprimés après chaque mesure. Sur `sc-confiance` (accord du propriétaire du 30/10/2026, exemption Pod Security de la RuntimeClass `kata`) : `/etc/rancher/k3s/pod-security.yaml` et `/etc/rancher/k3s/config.yaml.d/pod-security.yaml` (0600), server `k3s` redémarré ; retrait : supprimer ces deux fichiers et redémarrer `k3s`. Retrait de Kata : supprimer `/opt/kata` et le fichier d'appoint, redémarrer `k3s-agent`, supprimer la RuntimeClass. Construction (accord du propriétaire du 30/10/2026 pour Zot) : sur `sc-stockage`, compte Zot `poc-images` (`/etc/zot/config.json` avec une condition CEL, `/etc/zot/htpasswd`), Zot redémarré par `stockage.sh zot` ; dans `…/08/secrets` (0600) : mot de passe de `poc-images` ; dans `builds` : secret `zot-images`, ConfigMap `ca-poc`, PipelineRuns `j7-sample-app` et `j7-sample-app-sans-kata` (TaskRuns, pods terminés et PVC de 1 Gi, supprimés avec eux) ; dans Zot : `entrees/sample-app/fermeture` et `entrees/sample-app/web-dist` (étiquette `b03`), `builds/essai-images` et `builds/sample-app` (par digest, avec `.sig` et `.att`), bundles `tekton/tasks/construire-image`, `tekton/tasks/publier-image` et `tekton/pipelines/sample-app` (étiquette `j7`, plus les digests intermédiaires des premiers passages), bundles d'horodatage des nouvelles enveloppes ; pods d'essai `j7-cm-*` supprimés après la mesure ; NetworkPolicy `sonde-reseau-j7` et pods `j7-reseau-*` de `kata.sh reseau`, retirés en fin d'étape ; NetworkPolicy `construction-sans-sortie` dans `builds` (option 3, permanente) ; dans Zot, bundles `tekton/tasks/preparer-entrees`, nouvelle `construire-image`, étiquette `j7-ancienne` (témoin, ancienne tâche et ancienne pipeline) ; sur l'hôte, pour vérification seulement : layout OCI de l'image de build (`…/08/travail/buildkit/layout`, 73 Mo), archive `kube-router_2.11.2_linux_amd64.tar.gz` et `checksums.txt` (`…/08/travail/sante-reseau/release`, 40 Mo). Cilium (option 1b, accord du propriétaire du 30/10/2026) : cluster recréé de zéro (démontage et recréation des trois VM) ; sur l'hôte, `…/08/telechargements/cilium` (chart, archives OCI amd64 de `cilium` et `operator-generic`, HelmChart, 280 Mo) ; dans les VM, k3s sans flannel ni kube-router (`config.yaml.d/reseau.yaml` sur `sc-confiance`), archives dans les images airgap, HelmChart `cilium` dans les manifestes du server, Cilium (eBPF, `cilium_host`, `cilium_net`, CNI dans `/opt/cni/bin` et `/etc/cni/net.d`), DaemonSet privilégié dans `kube-system`, opérateur sur `sc-confiance`. Retrait : supprimer la NetworkPolicy `construction-sans-sortie` ; pour Cilium, rejouer avec `RESEAU=flannel` ; supprimer le secret et la ConfigMap, retirer `poc-images` de `stockage/zot.json` et rejouer `stockage.sh zot` |
| J3 | Dans le cluster : OpenBao (espace `openbao`, PVC de 1 Gi sur `sc-confiance`), espace et compte de service `tekton-chains` créés avant Chains ; dans Zot : copie de l'image OpenBao (`amont/openbao/openbao`, 6 plateformes et 4 bundles de signature) ; dans `…/08/secrets` (0600) : jeton root, clé de descellement (b64 et hex), clé TLS d'OpenBao |

Démontage complet en fin de phase, comme au banc A2. Le cluster sert aussi aux étapes 4e (briques 01, 03 et 19, puis 2b-2) : on ne démonte qu'à la fin de 4e, sauf avis contraire.

## Jalon J1 : infra et k3s (29/10/2026)

Rejeu : `mise run confiance:preparer`, puis `confiance:vm -- creer`, `confiance:k3s` et `confiance:controles -- j1`. Démontage : `mise run confiance:vm -- detruire`. Accès : `poc/bricks/08-trust-plane/ssh.sh <vm>`. Journaux : [`preparer.log`](resultats/preparer.log), [`k3s.log`](resultats/k3s.log), [`controles-j1.log`](resultats/controles-j1.log) ; temps : [`chrono.tsv`](resultats/chrono.tsv).

| Étape | Durée | Résultat |
|---|---|---|
| Téléchargements vérifiés | 28 s | Image Debian (439 Mo), k3s (78 Mo) et images système (194 Mo) ; toutes les empreintes concordent sur leurs deux sources |
| Pool, réseau, 3 VM | 25 s jusqu'à SSH, volumes compris (après correctif, voir plus bas) | cloud-init `done` sans erreur ; partition agrandie (15, 30 et 20 Go) ; **clés d'hôte SSH générées sur l'hôte** et injectées par la graine : `known_hosts` écrit d'avance, vérification stricte dès le premier contact |
| k3s (server puis 2 agents) | 38 s | 3 nœuds `Ready`, v1.35.9+k3s1, containerd 2.2.7 ; binaire et images système vérifiés par sha256 **dans chaque VM** ; unité systemd versionnée, sans `install.sh` ; **jeton du server confiné à `sc-confiance`**, agents joints par un jeton agent distinct au format sécurisé (voir plus bas) |

**Rejeu complet depuis zéro** (`detruire`, puis `creer` et `k3s`, téléchargements en cache) : **63 s**. Le démontage par `detruire` a été vérifié : ni VM, ni pool, ni réseau, ni répertoire ne restent.

**Contrôles** ([`controles.sh`](controles.sh)) :
- **x86-64-v3 supporté, x86-64-v4 non supporté, aucun drapeau AVX-512** dans les trois VM (`ld.so --help`) ;
- `vmx` sur les 6 vCPU de `sc-build`, absent de `sc-confiance` et `sc-stockage` ; **`/dev/kvm` présent et `kvm_intel` chargé dans `sc-build`** ;
- sortie par le NAT libvirt dans les trois VM (`deb.debian.org` répond 200) ;
- zones : labels `zone=confiance|build|stockage`, **taint `zone=build:NoSchedule`** sur `sc-build` ;
- contrôleur de NetworkPolicy de k3s (kube-router) actif : 33 règles `KUBE-ROUTER` ;
- journal d'audit de l'API activé (politique [`audit-policy.yaml`](k3s/audit-policy.yaml)), secrets chiffrés au repos (`secrets-encryption`) ;
- composants k3s (CoreDNS, local-path, metrics-server) placés sur `sc-confiance`, qui n'a pas de taint ; Traefik et ServiceLB désactivés ;
- RAM juste après l'installation : 2,5, 2,0 et 1,7 Go de RSS QEMU sur l'hôte (6,3 Go au total) ; 25 Gi restent disponibles sur l'hôte ;
- **RAM au repos** (6 min après l'installation, [`controles-j1-repos.log`](resultats/controles-j1-repos.log)) : RSS QEMU de 2,5 Go (`sc-confiance`), 1,8 Go (`sc-build`) et 1,6 Go (`sc-stockage`), soit **6,0 Go** au total ; mémoire vue par k3s : 593, 250 et 234 Mi ; 25,0 Gi (25 647 Mi) restent disponibles sur l'hôte (corrigé : 25,6 Gi avait été écrit par erreur de conversion).

**Constat : sans carte vidéo, l'image Debian 13 ne démarre pas.** GRUB affiche « Booting `Debian GNU/Linux' » puis la VM redémarre aussitôt, environ trois fois par seconde, sans aucun message du noyau. Diagnostic, chaque fois avec un seul changement :
- CPU `host-model` au lieu de Haswell-v4 : même boucle ;
- image d'origine lancée avec QEMU (q35, Haswell-v4) : démarre, y compris avec 6 Go de RAM ou avec un CD-ROM SATA ;
- volume du pool comparé à une copie qui démarre (`qemu-img compare`) : identique ;
- même copie avec **`-vga none`** : boucle reproduite.

Correctif : une carte VGA sans affichage (ni VNC ni SPICE) dans les trois définitions libvirt. L'appliance OBS du banc A2 démarrait sans carte vidéo ; le défaut est donc propre au GRUB de cette image Debian. Temps perdu : environ 10 minutes.

**Jetons de k3s** ([doc k3s, « Tokens »](https://docs.k3s.io/cli/token)). La première version de `k3s.sh` donnait aux agents **le jeton du server au format court**. Or le jeton du server permet de joindre un nouveau server, ce qui donne « essentially full administrator access », et au format court l'agent fait confiance sans vérification à la CA présentée. C'était inacceptable pour `sc-build`, la zone hostile du modèle de menace. Correctif :
- `sc-confiance` reçoit deux jetons aléatoires distincts : `token-file` et `agent-token-file` ;
- les agents ne reçoivent que le jeton agent **au format sécurisé**, `K10<sha256 de la CA du server>::…`. `k3s.sh` vérifie que cette empreinte est celle de `server-ca.crt` et que le jeton agent ne contient pas le jeton du server ;
- l'agent vérifie la CA avant de s'authentifier, sans confiance au premier contact, comme pour SSH.

**Erreur de vérification corrigée.** Pour m'assurer que le jeton du server n'était pas sur les agents, je l'ai passé en argument de `sudo grep` : sudo journalise ses lignes de commande, et le jeton s'est retrouvé dans le journal des deux agents (une entrée chacun). Le cluster étant neuf, tout a été recréé avec une nouvelle CA et des jetons neufs ; aucune entrée de ce type ne subsiste. **Règle pour la suite : aucun secret en argument de commande** (sudo, ssh, kubectl), seulement des fichiers 0600 ou l'entrée standard.

**kubectl (point fermé en J2).** Le kubectl de `mise.toml` (1.37.2) sortait de la tolérance de version de Kubernetes face à un serveur 1.35 (une version mineure d'écart au plus) : les commandes de J1 passaient par `k3s kubectl` dans `sc-confiance`. Depuis J2, `mise.toml` épingle **kubectl 1.35.10**, vérifié comme les autres outils (sha256 contre `mise.lock` et contre la source amont, signature sigstore de `krel-staging@k8s-releng-prod.iam.gserviceaccount.com` : [`outils.txt`](../../infra/resultats/outils.txt)).

## J2 : stockage (choix validés par le propriétaire le 29/10/2026)

Vérifications du 29/10/2026 :
- **images Forgejo** (`codeberg.org/forgejo/forgejo:15.0.11-rootless`, index `3cd6bc2b…`) : aucune signature cosign (pas de tag `.sig` ni `.att`), seulement un manifeste d'attestation BuildKit **non signé** dans l'index ;
- **Zot** : ni l'image ni les binaires ne sont signés (doc 04) ;
- les **binaires** Forgejo 15.0.11 (GPG, clé principale comparée à forgejo.org) et Zot 2.1.22 (sha256 contre le fichier de sommes amont) sont déjà déclarés dans `mise.toml` et vérifiés par `poc/infra/verifier-outils.sh` depuis 4b.

Retenu et fait (voir « Jalon J2 » plus bas) :
1. **Forgejo et Zot en services systemd sur `sc-stockage`**, à partir de ces binaires vérifiés, plutôt qu'en pods sur des images non signées. Ils restent dans la zone stockage ; le cluster les joint par 192.168.161.13.
2. **TLS** par une petite CA du PoC (clé en 0600 dans `~/.cache/supply-chain-poc/08/secrets`), qui délivre les certificats de Zot et de Forgejo. La CA est déclarée à containerd (`registries.yaml` de k3s) et, plus tard, à Chains.
3. **kubectl 1.35** dans `mise.toml` à la place du 1.37.2 (le banc A1 est démonté), vérifié comme les autres outils (signature sigstore).

## Jalon J2 : stockage (29/10/2026)

Rejeu (après J1) : `mise run confiance:stockage -- pki zot registre containerd forgejo depot`. Journaux : `resultats/stockage-<étape>.log`, régénérés par le dernier rejeu complet (J1 à J3, mêmes résultats ; pull dans le pod en 310 ms) ; les durées et chiffres du tableau ci-dessous viennent du rejeu de J2 ([pki](resultats/stockage-pki.log), [zot](resultats/stockage-zot.log), [registre](resultats/stockage-registre.log), [containerd](resultats/stockage-containerd.log), [forgejo](resultats/stockage-forgejo.log), [depot](resultats/stockage-depot.log)) ; configuration dans [`stockage/`](stockage/).

**Rejeu complet de J1 et J2 depuis zéro** (`detruire`, `creer`, `k3s`, puis les six étapes ; téléchargements et CA en cache) : **109 s**, dont 1 s de démontage, 23 s de VM, 39 s de k3s et **46 s pour J2** ([`rejeu-j1-j2.log`](resultats/rejeu-j1-j2.log), horodatages epoch ; durées par étape dans `chrono.tsv`). Il a fallu trois rejeux : les deux premiers ont révélé les défauts décrits dans les constats, et leurs journaux n'ont pas été archivés (écrasés par le rejeu suivant).

| Étape | Durée | Résultat |
|---|---|---|
| `pki` | < 1 s | CA ECDSA P-256, 365 jours, `pathlen:0`, **contraintes de nom** : `poc.test`, `svc.cluster.local` (services du cluster, pour J3 à J5), 192.168.161.0/24 et 10.43.0.0/16 ([`pki.cnf`](stockage/pki.cnf)). Empreinte sha256 `D6:8A:15:A3:…:37:72:0A`. Un certificat et une clé par service (Zot, Forgejo), 180 jours, SAN `sc-stockage.poc.test` et 192.168.161.13. **Un certificat pour `registre.exemple.org` signé par la CA est refusé** à la vérification (« permitted subtree violation ») |
| `zot` | 5 s | Binaire de `mise.toml` **revérifié dans la VM** (sha256 de `mise.lock`) ; compte système `zot` ; unité durcie (`systemd-analyze security` : 3.0, « OK ») ; TLS sur 192.168.161.13:5000 ; **lecture anonyme, écriture par le seul compte `poc-ecriture`** (htpasswd bcrypt, coût 12, calculé par `mkpasswd` sur l'entrée standard), **sans droit de suppression** ; ramasse-miettes désactivé (`gc: false`, comme la brique 03) : un manifeste poussé par digest, sans tag, ne doit pas disparaître ; journal d'audit des écritures |
| `registre` | 8 s | **Push par digest** de l'image sample-app `3a7ca1b1` de la brique 04 depuis l'hôte, relecture anonyme du manifeste, **pull anonyme par digest aux blobs identiques**. Refus : ouverture d'un envoi sans identifiants (HTTP 401), push anonyme, push avec un mauvais mot de passe (401), **suppression par `poc-ecriture` (403)**, lecture sans la CA du PoC (x509). Les refus 401 et 403 figurent dans le journal de Zot, `Authorization` masqué |
| `containerd` | 18 s | **Pull refusé sur `sc-build` sans la CA** (x509). Puis CA et [`registries.yaml`](stockage/registries.yaml) sur les trois nœuds, sans identifiant, redémarrés un par un (`Ready` vérifié entre chaque) ; `hosts.toml` régénéré par k3s. **Pull par digest dans un pod de `sc-build`** (toleration du taint de zone) : `imageID` = `sc-stockage.poc.test:5000/workspace/sample-app@sha256:3a7ca1b1…`, 362 ms. `sc-stockage.poc.test` résolu **depuis un pod** (CoreDNS, puis dnsmasq du réseau libvirt) |
| `forgejo` | 11 s | **git 2.47.3 et 9 dépendances par apt** (versions épinglées, dépôts Debian signés ; accord du propriétaire du 29/10/2026). Binaire Forgejo de `mise.toml` (GPG vérifié sur l'hôte) **revérifié dans la VM** ; compte système `forgejo` ; unité durcie (3.0, « OK ») ; HTTPS sur 192.168.161.13:3000, sqlite, ni SSH, ni inscription (« Registration is disabled »), ni Actions, ni paquets, ni OAuth2 ; webhooks limités à 192.168.161.0/24. **`app.ini` sans secret** ([`forgejo.ini`](stockage/forgejo.ini)) : les trois secrets sont générés dans la VM et lus par `*_URI = file:` ; Forgejo ne modifie pas `app.ini` (sha256 identique au fichier versionné). Administrateur `poc-admin` créé avec `--random-password`, mot de passe capté dans un fichier 0600 de l'hôte sans affichage ; jeton limité à `write:organization` et `write:repository` |
| `depot` | 4 s | Organisation `workspace`, dépôt public **`workspace/sample-app`** : sources de `poc/sample-app` à HEAD, commit à auteur et date fixes, **`6391fd43…` à chaque rejeu** ; arbre `30e808ff…` = `poc/sample-app` à HEAD. Création d'organisation sans jeton : 401 ; **push sans jeton : 401** (journal de Forgejo). Lecture anonyme depuis l'hôte, et **depuis `sc-build`** par le nom DNS et la CA déclarée aux nœuds : même commit |

**RAM au repos après J2** (6 min après le rejeu, [`controles-j2-repos.log`](resultats/controles-j2-repos.log)) : RSS QEMU de 2,4 Go (`sc-confiance`), 1,9 Go (`sc-build`) et **2,7 Go (`sc-stockage`, contre 1,6 Go en J1)**, soit **7,0 Go** au total (6,0 Go en J1). Dans `sc-stockage`, 669 Mi sont utilisés et 1,6 Gi servent de cache de pages (paquets apt, image poussée, dépôt git) : le RSS QEMU compte ce cache une fois qu'il a été touché. Mémoire vue par k3s : 547, 250 et 388 Mi ; 24,1 Gi (24 645 Mi) restent disponibles sur l'hôte (corrigé : 24,6 Gi avait été écrit par erreur de conversion). Les autres contrôles de J1 restent valables : x86-64-v3 sans v4, aucun AVX-512, `vmx` sur les 6 vCPU de `sc-build`, sortie NAT, 33 règles `KUBE-ROUTER`.

**Aucun secret dans les journaux ni en argument de commande** : mots de passe et jetons passent par des fichiers 0600 ou l'entrée standard (`mkpasswd -s`, `curl -H @fichier`, `GIT_CONFIG_VALUE_0` pour l'en-tête de git). Contrôles :
- `resultats/` ne contient aucun mot de passe, jeton ni hash ;
- **dans les trois VM** ([`fuites.sh`](fuites.sh), [`fuites-j2.log`](resultats/fuites-j2.log)) : journal systemd complet (sudo compris), `/var/log/**/*.log` et journal d'audit de l'API, rapatriés sur l'hôte puis cherchés avec chacun des 9 secrets de `…/08/secrets` comme motif (`grep -F -f`, corps base64 pour les clés PEM) : **0 occurrence partout**. Un témoin aléatoire écrit par `logger` dans chaque VM est bien retrouvé, ce qui montre que le contrôle voit ces journaux. C'est le contrôle qui aurait détecté la fuite de J1 ; il sera rejoué à chaque jalon ;
- les copies de secrets de travail (`…/08/travail`) sont supprimées en fin d'exécution, y compris en cas d'échec (`trap`).

**Constats.**
- **`zot verify` ne vérifie presque rien** : il accepte une action inconnue (`"supprimer"`) et des chemins inexistants. La configuration de Zot n'est donc validée que par les essais de comportement de l'étape `registre`.
- **Course SIGPIPE dans `k3s.sh` (J1)**, révélée par le premier rejeu de J2 : la dernière commande distante, `k3s --version | head -1`, sortait en 141 sous `pipefail` quand `head` se fermait avant que k3s écrive sa deuxième ligne. Corrigé (`sed -n 1p`). Les `grep -q` en fin de pipeline des scripts de la brique ont été remplacés par des lectures complètes : une fermeture précoce aurait pu faire échouer la commande en amont (`curl` sur une page HTML, par exemple).
- **Forgejo enregistre la branche de façon asynchrone** : juste après le premier push dans un dépôt neuf, l'API `branches/main` répond 404 pendant 2 à 3 s. L'étape `depot` attend, avec une borne de 30 s.
- `/etc/rancher/k3s` est en 0700 : lire la CA sur un nœud demande `sudo`.
- Les certificats de Zot et de Forgejo ont le même SAN (`sc-stockage.poc.test`, 192.168.161.13) : les clés sont séparées par usage, mais chaque clé peut présenter un certificat valable pour l'autre service sur le même nom. C'est acceptable tant que les deux services partagent la VM ; un nom par service (`zot.poc.test`, `forgejo.poc.test`) lèverait cette ambiguïté.
- `hosts.toml` déclare la capacité `push` pour Zot (valeur par défaut de containerd) ; elle est sans effet, puisque les nœuds n'ont aucun identifiant d'écriture.

**Décision à prendre avant J4** (inchangée) : épinglage par digest, après revue, des images non vérifiables (Tekton Pipelines, Chains, Triggers).

## Jalon J3 : OpenBao (29/10/2026)

Rejeu (après J2) : `mise run confiance:openbao -- image deployer initialiser configurer essais redemarrage` ; après un redémarrage du pod ou des VM : `-- deverrouiller` (redémarrage complet des VM avec contrôles : `mise run confiance:redemarrer`). **Rejeu complet de J1 à J3** : `mise run confiance:rejeu`. Journaux : `resultats/openbao-<étape>.log` ([image](resultats/openbao-image.log), [deployer](resultats/openbao-deployer.log), [initialiser](resultats/openbao-initialiser.log), [configurer](resultats/openbao-configurer.log), [essais](resultats/openbao-essais.log)) ; configuration dans [`openbao/`](openbao/) ; fonctions communes aux jalons dans [`commun.sh`](commun.sh).

**Vérification préalable : comment Chains s'authentifie.** Le protocole prévoyait l'authentification JWT par le jeton du compte de service, sans l'avoir vérifiée. Le code de Chains v0.29.9 (tag `89219ea5`, `pkg/chains/signing/kms/kms.go`) le confirme :
- `signers.kms.auth.oidc.path`, `.role` et `.token-path` suffisent, **sans SPIRE**. Sans `token-path`, Chains lit le jeton du compte de service monté dans le pod ;
- `allSigners()` recrée le signataire KMS **à chaque `Sign()`** : le jeton est relu et la connexion JWT refaite pour chaque objet signé. La rotation des jetons projetés ne pose donc pas de problème, et chaque signature consomme un jeton batch ;
- le client hashivault de sigstore v1.10.9 n'utilise que `auth/<chemin>/login`, `transit/keys/<clé>` (lecture de la clé publique) et `transit/sign/<clé>/<hash>` avec `prehashed`. La politique se limite à ces chemins.

**Rejeu complet depuis zéro** ([`rejeu-j1-j3.log`](resultats/rejeu-j1-j3.log)) : **233 s**, dont 21 s de VM, 39 s de k3s, 46 s pour J2 et **124 s pour J3** (redémarrage du pod compris) ; puis contrôle des fuites. Un premier rejeu, sans l'étape `redemarrage`, avait pris 219 s.

| Étape | Durée | Résultat |
|---|---|---|
| `image` | 41 s | Index `ghcr.io/openbao/openbao@sha256:5046911…` (tag 2.7.2, 6 plateformes ; linux/amd64 `a78eb12a…`). **Signature sans clé vérifiée par identité exacte** : `release-images.yml@refs/tags/v2.7.2`, commit `9e0a0d3c` (celui du tag), déclencheur `release`, présence dans Rekor. **Une identité voisine (tag v2.7.1) est refusée.** Copie dans Zot avec ses referrers (`oras cp -r` : 4 bundles sigstore), puis **signature revérifiée sur la copie de Zot** ; les pods tirent l'image de Zot par digest |
| `deployer` | 7 s | StatefulSet d'un réplica sur `sc-confiance`. Pod non root (uid 100), sans capability, racine en lecture seule, Pod Security « restricted », **aucun jeton Kubernetes monté**. Raft sur un PVC local-path. TLS 1.3 avec un certificat de la CA du PoC pour `openbao.openbao.svc.cluster.local` : la forme courte `openbao.openbao.svc` sortirait des contraintes de nom de la CA. Sonde de disponibilité `bao status`, sans sonde de vie : un OpenBao scellé n'est pas redémarré en boucle. **NetworkPolicy** : entrée sur 8200 depuis l'espace `tekton-chains` seulement, aucune sortie. `bao version` affiche le commit du tag |
| `initialiser` | 12 s | État lu dans OpenBao (`sys/init`, `sys/seal-status`), pas dans les fichiers de l'hôte. Une part de descellement ; jeton root et clé de descellement en 0600 sur l'hôte, un secret par fichier, jamais affichés. Descellement par l'entrée standard de `kubectl exec` (`sys/unseal key=-`). **Audit `fichier/` actif dès le descellement**, vérifié avant toute configuration (déclaré dans [`config.hcl`](openbao/config.hcl)) |
| `configurer` | 2 s | **Transit : clé `chains` ecdsa-p256, `exportable=false`, `allow_plaintext_backup=false`, `deletion_allowed=false`.** Politique [`chains-signature`](openbao/chains-signature.hcl) (3 chemins). Méthode JWT : clé publique tirée de `service.key` de k3s, **`kid` recalculé égal à celui du JWKS** (une seule clé), émetteur `https://kubernetes.default.svc.cluster.local`. Rôle `tekton-chains` : audience `openbao`, sujet `system:serviceaccount:tekton-chains:tekton-chains-controller`, jetons batch de 5 min, **sans politique par défaut** |
| `essais` | 45 s | Voir ci-dessous |
| `redemarrage` | 16 s | Voir « Redémarrages » |

**Essais** ([`openbao-essais.log`](resultats/openbao-essais.log)). Les pods utilisent l'image OpenBao vérifiée comme client `bao`. Le jeton du compte de service est projeté avec l'audience `openbao`, comme il le sera pour Chains en J4.
- **Signature par le compte de service de Chains**, depuis un pod de `sc-confiance` : connexion JWT acceptée (politique `chains-signature` seule, jeton batch de 300 s). Signature Transit `sha2-256` avec `prehashed`, comme le client hashivault de Chains, **vérifiée sur l'hôte par openssl** avec la clé publique lue dans Transit (P-256). La même signature est refusée sur un message modifié.
- **Refus pour le jeton de Chains (403, `permission denied`)** : export de la clé, **clé rendue exportable**, sauvegarde en clair, création d'une autre clé, liste des moteurs, lecture de son propre jeton.
- **Autres identités refusées (400)** : autre compte de service du même espace (« invalid subject (sub) claim ») ; compte de service de Chains muni de son jeton par défaut, d'audience API (« invalid audience (aud) claim »).
- **Réseau** : un pod de `sc-build` ne joint pas OpenBao (15 essais sur 15 s, `connection refused`). kube-router **journalise les SYN refusés en NFLOG** (groupe 100), et `tcpdump -i nflog:100` les lit sur `sc-confiance` : c'est la trace prévue pour le test 6.
- **Jeton root** : l'export (« private key material is not exportable ») et la sauvegarde en clair (« exporting is disallowed on the policy ») sont refusés.
- **Audit d'OpenBao** : chaque connexion, signature et refus y figure, avec le compte (`jwt-system:serviceaccount:…`) et la politique. Les valeurs sensibles (JWT, messages d'erreur de `response.data`) y sont en HMAC.

**Redémarrages.**
- **Pod** (étape `redemarrage`, dans le rejeu complet, [`openbao-redemarrage.log`](resultats/openbao-redemarrage.log)). Avant, un message témoin est signé par la clé `chains`, et on relève l'empreinte de la clé publique complète. Après la suppression du pod, OpenBao revient **scellé, non prêt et retiré du Service** (0 endpoint prêt). Une fois descellé, il présente la **même clé publique** (version 1, non exportable), et **la signature témoin d'avant se vérifie avec la clé relue après** : la clé privée est bien conservée par raft sur le PVC.
- **Trois VM** (`mise run confiance:redemarrer`, [`redemarrage-vm.log`](resultats/redemarrage-vm.log)), comme après un redémarrage du laptop. Arrêt propre en 4 s, démarrage jusqu'à SSH en 9 s, trois nœuds réenregistrés (nouveau `bootID`) en 14 s (journal réécrit en J5, avec le TSA : 6, 9 et 14 s ; puis en J6, avec Kyverno, Tekton et les CronJobs : 13, 8 et 15 s ; puis en J7 et sous Cilium, voir J7). Zot et Forgejo repartent seuls (unités `enable`) et restent lisibles (manifeste sample-app par digest, branche `main`). OpenBao revient scellé ; `deverrouiller` le descelle, et le témoin se vérifie avec la même clé. Constat : juste après le démarrage, l'API garde l'état d'avant (nœuds `Ready`, pods prêts) tant que les kubelets ne se sont pas réenregistrés. Le script attend donc un nouveau `bootID` ; un premier essai, qui ne l'attendait pas, avait lu cet état périmé.

**RAM au repos après J3** (6 min après le rejeu, [`controles-j3-repos.log`](resultats/controles-j3-repos.log)) : RSS QEMU de 2,7 Go (`sc-confiance`, OpenBao compris), 2,1 Go (`sc-build`) et 3,1 Go (`sc-stockage`), soit **7,8 Go** au total (7,0 Go après J2, 6,0 Go après J1). Mémoire vue par k3s : 663, 255 et 393 Mi ; 23,2 Gi (23 779 Mi) restent disponibles sur l'hôte. Dans `sc-stockage`, 2,0 Gi sont du cache de pages (la copie multi-plateforme de l'image OpenBao s'y ajoute).

**Contrôle des fuites** ([`fuites-j1-j3.log`](resultats/fuites-j1-j3.log)) : 13 secrets, **0 occurrence** dans les journaux des trois VM, journaux des pods et **journal d'audit d'OpenBao** compris (lu sur le volume local-path) ; témoins retrouvés.

**Limites et constats.**
- **J3 prouve l'identité, la politique et la clé, pas encore le chemin de Chains lui-même.** Il est validé en J4 (voir « Jalon J4 ») : `signers.kms.kmsref: hashivault://chains`, `signers.kms.auth.address`, `oidc.path: jwt`, `oidc.role: tekton-chains`, `oidc.token-path` vers un jeton projeté d'audience `openbao`, CA du PoC (`VAULT_CACERT`), contrôleur sur `sc-confiance`.
- **`exportable=true` est irréversible et reste à la portée de l'administrateur** : quiconque détient le jeton root, ou la clé de descellement (qui permet d'en régénérer un), peut rendre la clé exportable. La garantie vaut contre tout le monde, sauf l'administrateur. Les essais ne demandent jamais cette modification avec le jeton root. Le jeton root reste sur l'hôte. Durcissement possible : le révoquer après la configuration et le régénérer au besoin (`operator generate-root`).
- **`bound_subject` seul** : tout pod qui tourne sous le compte de service de Chains, et quiconque peut créer `serviceaccounts/token` pour lui, obtient des signatures. La NetworkPolicy admet de même tout pod de l'espace `tekton-chains`. **À traiter en J6** : RBAC sur la création de pods, `exec`, `portforward` et `serviceaccounts/token` dans `tekton-chains` et `openbao` ; règle Kyverno qui garde les pods de `tekton-chains` en zone confiance. C'est le mécanisme du test 1.
- **La NetworkPolicy ne protège pas d'un accès depuis le nœud** : la chaîne de kube-router du pod `openbao-0` accepte, avant la politique, tout trafic dont la source est le nœud local (`--src-type LOCAL -j ACCEPT`). Un pod en `hostNetwork` placé sur `sc-confiance`, ou tout processus de ce nœud, joint donc OpenBao, quel que soit son espace de noms. Il lui faut encore un jeton accepté par le rôle JWT, mais la barrière réseau ne joue pas. **À traiter en J6** : la règle Kyverno du test 4 interdit aussi `hostNetwork` (et `hostPID`, `hostIPC`) hors des espaces système.
- **kube-router applique la NetworkPolicy à un pod neuf avec un délai** : sa première connexion est rejetée (REJECT, donc `connection refused`, pas un délai dépassé) pendant environ 1 s, le temps que kube-router ajoute son IP. Les scripts d'essai attendent. Pour Chains : **non observé en J4**, car le contrôleur, démarré bien avant ses premières signatures, n'a pas subi ce refus ; la reprise d'une signature refusée n'est pas testée.
- tcpdump ne sait pas filtrer l'interface NFLOG (« link-layer type filtering not implemented ») : on filtre après la capture.
- Le volume local-path est en 0777 sur le nœud ; les données d'OpenBao y sont chiffrées par la barrière, et `audit.log` est en 0600.

## Jalon J4 : Tekton, Chains, Triggers (29/10/2026)

**Décisions du propriétaire (29/10/2026)** :
- les `release.yaml` et les images de Tekton Pipelines, Chains et Triggers, non vérifiables (doc 04 §5), sont **épinglés par digest après revue**. La reconstruction depuis les tags relève de la brique 11 ;
- **option C pour la construction de sample-app** : J4 se clôt avec la chaîne de signature prouvée par un essai, Triggers et le webhook Forgejo ; la vraie construction passe en **J7**, avec BuildKit rootless dans un pod Kata sur `sc-build`, sans relâcher seccomp ni AppArmor, en visant le digest `3a7ca1b1…` de la brique 04. Les options écartées : BuildKit en pod dès J4 (seccomp et AppArmor relâchés jusqu'à J7), ou une construction sans démon avec un outillage maison.

Rejeu : `mise run confiance:tekton -- revue miroir installer signature verifier webhook essais_webhook`.

**Rejeu complet de J1 à J4 depuis zéro** (`mise run confiance:rejeu`, [`rejeu-j1-j4.log`](resultats/rejeu-j1-j4.log)) : **479 s**, dont 24 s de VM, 40 s de k3s, 81 s pour J2, 126 s pour J3 et **205 s pour J4** (durées par étape ci-dessous) ; 74 contrôles OK, aucun secret dans les journaux des trois VM ([`fuites-j1-j4.log`](resultats/fuites-j1-j4.log)). Il a fallu quatre rejeux : les trois premiers ont révélé l'ordre d'installation de Triggers, l'attestation écrasée et une course sur le compte de service `default` d'un espace neuf (voir les constats). Journaux : `resultats/tekton-<étape>.log` ([revue](resultats/tekton-revue.log), [miroir](resultats/tekton-miroir.log), [installer](resultats/tekton-installer.log), [signature](resultats/tekton-signature.log), [verifier](resultats/tekton-verifier.log)) ; images : [`tekton-images.tsv`](resultats/tekton-images.tsv) ; correctifs dans [`tekton/`](tekton/).

| Étape | Durée | Résultat |
|---|---|---|
| `revue` | 18 s | **Les quatre `release.yaml`** (Pipelines v1.15.5, Chains v0.29.9, Triggers v0.37.2 et ses intercepteurs) sont **identiques sur GitHub et sur infra.tekton.dev**, et égaux aux digests des assets publiés par GitHub ; leurs sha256 sont épinglés dans [`tekton.sh`](tekton.sh). **Les 13 images Tekton** y sont déjà référencées par tag et digest : chaque digest est **celui du tag dans le registre**, et le manifeste linux/amd64 est listé dans l'index épinglé. Deux images tierces : l'image shell `cgr.dev/chainguard/busybox` (signée, mais par une identité `distroless/busybox` que seule la lecture du certificat révèle) est **remplacée par le busybox 1.37.0 des images airgap de k3s** (digest d'index `101b4afd…` identique sur le nœud et sur docker.io) ; `powershell:nanoserver` ne sert qu'aux nœuds Windows. Revue des droits et des webhooks : voir plus bas |
| `miroir` | 64 s | 14 manifestes linux/amd64 copiés dans Zot sous `amont/` et relus par digest. On ne copie pas les index complets : `entrypoint` et `nop` contiennent des couches Windows |
| `installer` | 34 s | Manifestes **réécrits vers Zot**, puis contrôleurs, webhooks et résolveurs **placés sur `sc-confiance`** (kustomize). Il ne reste dans les manifestes rendus aucune référence d'image externe, hormis `powershell` et un texte de documentation d'une CRD. **Les 8 images réellement tirées viennent toutes de `sc-stockage.poc.test:5000/amont/`** (`imageID` des conteneurs). Chains : `slsa/v2alpha4`, signataire KMS `hashivault://chains`, `oidc.token-path` vers un jeton projeté d'audience `openbao`, `VAULT_CACERT` et `SSL_CERT_FILE` sur la CA du PoC, stockage OCI en `dsse` (tags `.sig`/`.att`), sans transparence publique ; `builder.id` et `buildType` sont ceux des politiques du banc C |
| `signature` | 12 s | **Essai de la chaîne de signature, pas un build.** Un TaskRun sur `sc-build` publie seulement `IMAGE_URL`/`IMAGE_DIGEST` d'une image poussée depuis l'hôte (sample-app de la brique 04, dans `builds/essai-signature`). Chains signe via OpenBao, pousse `.sig` et `.att` dans Zot avec le compte `poc-build`, et annote le TaskRun `chains.tekton.dev/signed=true` ; aucune erreur dans le journal de Chains |
| `verifier` | 1 s | Sur l'hôte, avec la clé publique de Transit (`chains-cle-publique.pem`) : **signature de l'image vérifiée** (`cosign container image signature`, digest `3a7ca1b1…`) ; **attestation SLSA v1 vérifiée** (`verify-attestation --type slsaprovenance1`) ; **une autre clé est refusée**. Audit d'OpenBao : connexion JWT de `tekton-chains-controller`, lecture de la clé, deux signatures, sous la seule politique `chains-signature` |
| `webhook` | 44 s | Secret HMAC aléatoire (0600 sur l'hôte, secret Kubernetes `forgejo-webhook`). Task `publier-essai` et Pipeline `sample-app-essai` (objets, pas de spec en ligne), TriggerTemplate, EventListener `forgejo` sur `sc-confiance` (NodePort, joignable depuis Forgejo car 192.168.161.0/24 est autorisé), intercepteurs GitHub (HMAC, événement `push`) puis CEL (branche `main`, dépôt `workspace/sample-app`, commit de 40 caractères hexadécimaux). Webhook Forgejo créé par l'API, secret passé par fichier |
| `essais_webhook` | 32 s | Test 5, voir ci-dessous |

**Test 5 : webhook non signé ou rejoué** ([`tekton-essais_webhook.log`](resultats/tekton-essais_webhook.log)). L'EventListener répond toujours HTTP 202, car il traite les événements de façon asynchrone. Le résultat se lit donc aux PipelineRuns créés et aux journaux. Chaque essai refusable utilise un commit dont l'acceptation se verrait :
| Essai | Résultat | Trace |
|---|---|---|
| A. Livraison réelle de Forgejo (test du webhook, commit `6391fd43…`) | **Acceptée** : PipelineRun `sample-app-6391fd43…` terminé, signé par Chains | — |
| B. Corps non signé (commit `1111…`) | **Refusé** | intercepteurs : `no X-Hub-Signature-256 header set` |
| C. Signature calculée avec un autre secret | **Refusé** | `payload signature check failed` |
| D. Corps modifié sous une signature valide (corps du commit `1111…`, signature du corps du commit `2222…`) | **Refusé** | `payload signature check failed` |
| E. Contrôle positif : livraison signée ici avec le secret du webhook (commit `2222…`) | **Acceptée** : la signature calculée hors de Forgejo est valide, donc les refus ne viennent pas d'un défaut du calcul | — |
| F. **Rejeu à l'identique de E** | **Sans effet** : un seul PipelineRun pour `2222…` | EventListener : `pipelineruns.tekton.dev "sample-app-2222…" already exists` |
| G. Nouvelle livraison de Forgejo pour le même commit | **Sans effet** : un seul PipelineRun pour `6391fd43…` | `already exists` |

Aucun PipelineRun pour `1111…`. La provenance signée du PipelineRun déclenché par Forgejo, vérifiée par cosign avec la clé de Transit, porte le pipeline `sample-app-essai`, le commit `6391fd43…` et le dépôt.

**Constat majeur : une attestation peut être perdue sans erreur** ([`constat-att-ecrasee.log`](resultats/constat-att-ecrasee.log), rejeu en échec [`rejeu-j1-j4-ecart.log`](resultats/rejeu-j1-j4-ecart.log)). Au premier rejeu complet de J1 à J4, la provenance du PipelineRun du commit `6391fd43…` manquait dans Zot, alors que Chains avait annoté ce PipelineRun `signed=true` et journalisé « Successfully uploaded attestation ».
- Cause : en mode `dsse` (tags), chaque ajout d'attestation **lit le tag `.att` du digest, y ajoute une enveloppe, puis le réécrit**, sans verrou ni condition.
- Ici, deux envois vers le même digest se sont chevauchés : le PipelineRun de `6391fd43…` (début 19 h 21 min 40,7 s, écriture à 43,4 s) et le TaskRun de `2222…` (début 41,7 s, écriture à 44,7 s). Le second a réécrit le tag à partir de l'état lu avant l'écriture du premier.
- L'audit de Zot montre 4 écritures du tag par `poc-build`, et il ne reste que 3 enveloppes.
- **Ce n'est pas une falsification**, mais une preuve disparaît silencieusement, et des builds reproductibles produisent justement le même digest.
- Les tags `.sig` subissent la même réécriture non atomique. L'impact est moindre : une seule signature restante suffit à la vérification.
- Pistes, à trancher avant J8 : le mode `sigstore-bundle` (une enveloppe par manifeste referrer, sans réécriture), bloqué tant que chains#2096 n'est pas publiée ; ou un stockage complémentaire de Chains (`tekton`, docdb) ; ou un contrôle qui compare les exécutions signées aux enveloppes présentes.
- Aucun ticket amont trouvé ; aucun n'a été ouvert (accord du propriétaire requis).
- Les essais sérialisent désormais les exécutions qui visent la même image, et vérifient qu'il y a **une enveloppe par exécution signée** (4 sur 4).
- **Récidive en J6** ([`constat-att-ecrasee-j6.log`](resultats/constat-att-ecrasee-j6.log)) : l'étape `restreint` ne sérialisait pas ses deux exécutions vers ce digest (`j6-sans-restriction`, puis `j6-restreint` quelques secondes plus tard).
  - Le journal de Chains compte 63 envois réussis depuis le démarrage du contrôleur ; 58 enveloppes en subsistent. **5 sont perdues**, toutes de `j6-sans-restriction`, sur trois exécutions de l'étape. Aucun envoi d'attestation n'a été dédupliqué : les 48 « already exists » du journal concernent des signatures.
  - Chaque envoi dure désormais **8 à 12 s, contre 2 à 3 s en J4**. La fenêtre de course s'élargit à mesure que les enveloppes s'accumulent sur un même digest, ce que font justement des builds reproductibles.
  - L'une des enveloppes perdues avait été horodatée pendant les 6 s où elle figurait dans le tag. Son bundle, dans `horodatage/bundles`, est le seul témoin restant de cette provenance : 64 bundles pour 63 enveloppes, relevé par l'étape `rattrapage`. C'est un argument concret pour la piste du stockage complémentaire.
  - **Mesuré par la brique 01** (02/11/2026, [`declencheur-reverification.log`](../01-forgejo-sync/resultats/declencheur-reverification.log) ; déduit seulement jusque-là) : quand le dernier build d'un digest ne laisse aucune provenance (échec en ouvert de Chains, OpenBao scellé), la porte juge les tâches de la provenance du build antérieur du même digest, et l'admet.
  - **Précision, lue dans conforma/policy v1.0.28** ([`reverification-conforma-code.log`](../01-forgejo-sync/resultats/reverification-conforma-code.log)) : « la porte ne juge que la plus récente » vaut pour toutes les règles chargées (`pipelinerun_attestations`, 7 paquets et `porte.rego`) **sauf `slsa_source_correlated`**, qui lit toutes les provenances SLSA (`slsa_provenance_attestations`) ; `attestation_type` parcourt aussi toutes les enveloppes, pour le seul contrôle de format. Un digest construit plusieurs fois est donc admis avec la source de n'importe lequel de ses builds signés, et la source et les tâches peuvent venir de deux provenances différentes.
  - Correctifs : `restreint` attend la signature de Chains entre ses exécutions et exige deux enveloppes par exécution (62 → 64 → 66). L'invariant d'horodatage apparie enveloppes et bundles par la signature de l'enveloppe : une enveloppe sans bundle est fatale ; les bundles orphelins sont listés, et leur nombre ne doit pas augmenter pendant l'étape.

**Constat de rejeu : compte de service d'un espace neuf.** Le compte `default` d'un espace de noms tout juste créé apparaît de façon asynchrone, et plus tard encore quand le contrôleur vient de redémarrer, comme après l'étape `containerd` de J2 qui relance k3s. Un pod créé trop tôt est refusé (« serviceaccount "default" not found »). Les essais attendent désormais ce compte (`attendre_sa`).

**Constat d'installation** : le contrôleur et le webhook de Triggers s'arrêtent au démarrage sans la ConfigMap `config-triggers-core-interceptors`, définie dans `interceptors.yaml`. La première installation était passée par hasard : l'attente avait vu un pod encore en vie. Sur un cluster neuf, ils bouclaient en erreur. `installer` applique désormais les deux manifestes avant d'attendre.

**Limites du webhook** :
- **les secrets `forgejo-webhook` et `zot-build` sont dans l'espace `builds`, où tournent les TaskRuns** (**traité en J6** : EventListener et secret du webhook dans l'espace de confiance `declencheurs`, identifiants de Chains dans `tekton-chains`, aucun secret dans `builds` ; depuis J7, sauf `zot-images`, choix du propriétaire du 30/10/2026) : quiconque peut y créer un TaskRun peut les monter (workspace, `podTemplate`) sans aucun droit RBAC sur les secrets. Avec le secret HMAC, il forge des webhooks et fait signer des provenances pour des commits arbitraires ; avec `zot-build`, il écrase les `.sig` et `.att`. **À traiter en J6** : EventListener et secret du webhook dans un espace de confiance, PipelineRuns créés dans `builds` par la TriggerTemplate, et identifiants de Chains hors de la portée des tâches ;
- **le nom de PipelineRun déterministe empêche aussi un nouveau build légitime du même commit** (après un échec, par exemple) tant que l'ancien PipelineRun existe ;
- **l'anti-rejeu dure tant que le PipelineRun existe** : un nettoyage des PipelineRuns rouvre la possibilité de rejouer une livraison. Il n'y a pas d'horodatage signé dans les événements `push` ;
- **le commit n'est pas encore confronté à Forgejo** : quiconque détient le secret du webhook fait signer par Chains une provenance pour un commit arbitraire (essai E : commit `2222…` inexistant). La construction de J7 récupérera les sources par ce commit depuis Forgejo, ce qui fera échouer un commit inexistant ;
- l'EventListener écoute en HTTP (le HMAC protège l'intégrité, pas la confidentialité du contenu, qui n'est pas secret) ; il tourne dans l'espace `builds`, et son compte de service lit les `secrets` du cluster (`tekton-triggers-eventlistener-clusterroles`). **Traité en J6** : espace `declencheurs`, rôles sur mesure, aucun accès aux secrets.

**Revue des droits** (ClusterRoles des `release.yaml`, toutes liées au niveau du cluster) :
- les contrôleurs de **Pipelines et de Chains lisent tous les `secrets` du cluster** (`tenant-access`), et Chains peut aussi créer et supprimer des pods. Chains en a besoin pour lire les identifiants de registre des TaskRuns ; c'est un point à garder en tête : un Chains compromis lit tous les secrets (création de pods et de StatefulSets hors de `builds` refusée depuis le 01/11/2026 par la règle `tekton-controleurs-builds`, J8 ; lecture bornée à `builds` depuis le 02/11/2026, RoleBindings à la place des liaisons de tout le cluster) ;
- le résolveur de Pipelines lit tous les `secrets` ; les intercepteurs de Triggers aussi, et ne peuvent modifier que leur propre secret de certificat (`resourceNames`) ;
- `tekton-triggers-eventlistener-roles` (droit `impersonate` sur les comptes de service) n'est lié à rien par les releases : il le sera par les EventListeners ;
- les six webhooks d'admission sont en `failurePolicy: Fail` et sans effet de bord.

**Constats sur la provenance de l'essai** ([`tekton-verifier.log`](resultats/tekton-verifier.log)) :
- **`resolvedDependencies` attribue l'image d'étape à `docker.io`** (`oci://docker.io/rancher/mirrored-library-busybox`, digest d'index `101b4afd…`) alors qu'elle a été tirée de Zot (manifeste amd64 `ad9fa4d0…`). Ce busybox existait déjà sur le nœud par les images airgap de k3s, et containerd rapporte le nom et le digest de son magasin local. **L'origine inscrite dans la provenance dépend de ce que le nœud contient déjà** : le contrôle « dépendances depuis Zot » du banc C doit en tenir compte, et les images d'étape de la plateforme ne doivent exister que dans Zot ;
- **`internalParameters` ne contient que les drapeaux de Tekton** (`enforceNonfalsifiability: none`, `verificationNoMatchPolicy: ignore`, etc.). Les paramètres de plateforme prévus (`hermetic`, `isolation`, `cpuModel`) restent à inscrire (point à vérifier, doc 02 §3 ; J6 : `internalParameters` en `slsa-tekton`) ;
- **chaque exécution d'un TaskRun de même sujet ajoute une enveloppe** sous le même tag `.att` (deux enveloppes après deux exécutions au premier passage ; le journal archivé, issu du rejeu complet, n'en compte qu'une, pour une seule exécution) ;
- le compte `poc-build`, utilisé par Chains pour pousser, a le droit `update` : il peut **écraser les tags `.sig` et `.att`**. Ce n'est pas une falsification, la vérification échouerait, mais c'est une suppression de preuve. À traiter avant J8. **Mesuré en J8** (« Décision 3 » du jalon J8) : droit nécessaire dans la configuration actuelle, gardé.

**Pour J6** : les cinq résolveurs sont actifs (`bundles`, `cluster`, `git`, `http`, `hub`) et peuvent chercher des définitions de tâches hors de la plateforme ; l'essai utilise un `taskSpec` en ligne, que le test 2 doit refuser.

## Jalon J8 : preuves (30/10 et 01/11/2026)

Plan validé par le propriétaire le 30/10/2026 (voir « Préparation de J8 »). Script : [`preuves.sh`](preuves.sh), une étape par test (`mise run confiance:preuves -- test<N>`), journal `resultats/preuves-test<N>.log`. Il source [`politique.sh`](politique.sh) pour ses fonctions, sans lancer ses étapes ni réécrire leurs journaux. Avant et après chaque étape, il relève l'image réelle `builds/sample-app@3a7ca1b1` : nombre d'enveloppes et dernière provenance de PipelineRun, la seule que juge la porte.

**Test 2 : spec en ligne** ([`preuves-test2.log`](resultats/preuves-test2.log), troisième passage ; les deux premiers sont archivés). Créations réelles, pas en dry-run :
- **TaskRun à `taskSpec` en ligne**, créé par l'administrateur du cluster, et **PipelineRun à `pipelineSpec` en ligne**, créé au nom d'`el-forgejo`, le seul compte qui crée des PipelineRuns dans `builds` : refusés à l'admission (HTTP 400).
- **Deux barrières indépendantes** refusent chacune :
  - la réponse de l'API nomme le webhook de Tekton (`disable-inline-spec` : « must not set the field(s): spec.taskSpec ») ;
  - Kyverno bloque aussi, d'après son événement `PolicyViolation` de `tekton-references` (« fail (blocked) »), un par objet refusé.
  - La réponse de l'API ne nomme qu'un refus. Le premier passage ([`preuves-test2-premier-passage.log`](resultats/preuves-test2-premier-passage.log)) attendait le nom de Kyverno dans la réponse ; la prédiction a été corrigée en conséquence.
- **TaskRun en ligne au nom d'`el-forgejo`** : refusé par RBAC (HTTP 403) avant l'admission, donc sans événement de Kyverno.
- **Témoins** : avec les mêmes comptes, un TaskRun et un PipelineRun qui désignent un bundle signé par digest sont admis (dry-run serveur). Aucun objet `preuve-t2-*` n'est créé.
- **Audit de l'API** : les trois refus y figurent, avec le compte. L'administrateur apparaît comme emprunteur de l'identité d'`el-forgejo`. Un refus de RBAC arrive avant la lecture du corps de la requête : la ligne n'a donc pas de nom d'objet. Le deuxième passage ([`preuves-test2-deuxieme-passage.log`](resultats/preuves-test2-deuxieme-passage.log)) la cherchait par ce nom.
- **Image réelle inchangée** : 2 enveloppes, même dernière provenance.

**Test 4 : pod privilégié hors Kata, `hostPath`** ([`preuves-test4.log`](resultats/preuves-test4.log), premier passage). Créations réelles dans `builds`, au nom du contrôleur de Tekton, le compte qui crée les pods des TaskRuns. Les pods viennent des cas de J6 (`cas-admission.py`), placés dans `builds` comme ceux des TaskRuns.
- **Pod runc privilégié** : refusé par Pod Security (`restricted`, HTTP 403). Kyverno n'est pas consulté : aucun événement de `pods-isolation` pour ce pod, alors que les deux autres refus en produisent un. Dans `builds`, la règle « privilégié hors Kata » de Kyverno n'est donc jamais la première barrière ; J6 l'a mesurée seule, dans `bancc`, sans Pod Security. La trace de ce refus est la réponse et l'audit de l'API (annotation `pod-security.kubernetes.io/enforce-policy: restricted:latest`), pas un événement de Kyverno.
- **Pod Kata privilégié avec un volume `hostPath`, et pod Kata privilégié en `hostNetwork`** : exemptés de Pod Security par la RuntimeClass `kata` (annotation d'audit `pod-security.kubernetes.io/exempt: runtimeClass`), refusés par `pods-isolation` (HTTP 400), seule barrière, avec un événement `PolicyViolation` chacun.
- **Témoins** (même compte, dry-run serveur) : pod Kata privilégié et pod runc restreint admis. Aucun pod `preuve-t4-*` créé.
- Hors de ce test, déjà mesurée : la voie d'un PipelineRun (`podTemplate` avec volume refusé par `tekton-references`, cas de J6 ; construction sans `runtimeClassName` refusée par Pod Security, [`construction-construire.log`](resultats/construction-construire.log)).

**Test 5 : webhook non signé ou rejoué** ([`preuves-test5.log`](resultats/preuves-test5.log), premier passage). Livraisons vers l'EventListener de `declencheurs`. Contrairement à `tekton.sh essais_webhook`, l'étape ne purge pas les PipelineRuns : les exécutions de `builds`, dont la construction de J7, restent en place pour la suite de J8. Le témoin utilise un commit propre à chaque passage, jamais livré avant.
- L'EventListener répond HTTP 202 à chaque livraison, avant les intercepteurs : l'émetteur n'apprend rien du refus.
- **Livraison non signée, signée avec un autre secret, corps modifié sous la signature valide d'un autre corps** : refusées par l'intercepteur `github` (`FailedPrecondition` : une fois « no X-Hub-Signature-256 header set », deux fois « payload signature check failed »), aucun PipelineRun. Ce sont les 3 seuls refus des intercepteurs pendant l'essai.
- **Trace** : ces refus figurent dans le journal des intercepteurs. L'EventListener ne les journalise qu'au niveau debug (`interceptor stopped trigger processing`, `pkg/sink/sink.go` de Triggers v0.37.2) : aucune ligne en service. La trace prévue, le journal de l'EventListener, ne couvre donc que les rejeux.
- **Témoin** : livraison valide, PipelineRun créé par l'EventListener, terminé, TaskRun et PipelineRun signés par Chains.
- **Rejeu à l'identique du témoin, et nouvelle livraison de Forgejo pour la tête de `main`** : acceptés par les intercepteurs, refusés à la création (`already exists` dans le journal de l'EventListener, avec l'eventID de la livraison rejouée). Un seul PipelineRun par commit.
- Limite connue, non éprouvée ici : l'anti-rejeu ne dure que tant que le PipelineRun existe (J4).
- Les fonctions d'envoi de `tekton.sh` (`envoyer`, `hmac_corps`, `pr_attendre`, `signe_attendre`, `non_repris`, `nb_pr`) sont passées dans `commun.sh`, sans changement.

**Test 3 : statut d'un TaskRun terminé** ([`preuves-test3.log`](resultats/preuves-test3.log), deuxième passage). La cible est le TaskRun `publier` d'un PipelineRun créé par une livraison valide, sur un commit propre au passage. Il est terminé et signé par Chains : 3 signatures par la clé `chains` dans l'audit d'OpenBao (image et provenance du TaskRun, provenance du PipelineRun).
- **Tentatives** (écritures réelles, `PUT` par l'API brute, verbe `update`), au nom du compte des TaskRuns (`build`), d'`el-forgejo`, des opérateurs et du rattrapage :
  - écriture du résultat `IMAGE_DIGEST` falsifié dans `taskruns/status` ;
  - écriture de l'objet sans l'annotation `chains.tekton.dev/signed`.

  Les 8 écritures sont refusées par RBAC (403). L'audit de l'API les contient toutes, avec le nom de l'objet, présent dans l'URL.
- **Premier passage** ([`preuves-test3-premier-passage.log`](resultats/preuves-test3-premier-passage.log)) : `kubectl patch --subresource=status` lit d'abord l'objet. Le compte `build`, sans droit de lecture, était donc refusé sur la lecture (`cannot get`), et la politique d'audit ne journalise pas les lectures. Ce passage a laissé un PipelineRun de test intact (`sample-app-a8ec9880…`), signé, jamais modifié.
- **Témoin** : la même écriture du statut par l'administrateur est acceptée (200, dans l'audit). Le contrôleur de Pipelines ne réécrit pas le statut falsifié d'un TaskRun terminé, mesuré 45 s après l'écriture.
- **Chains ne re-signe pas**. Pendant ces 45 s :
  - l'annotation reste `true` ;
  - aucune signature par la clé `chains` n'apparaît dans l'audit d'OpenBao ;
  - le nombre d'enveloppes de `builds/essai-webhook@3a7ca1b1` ne change pas ;
  - la provenance de ce TaskRun (`invocationId` = UID du TaskRun) garde son sujet d'origine. La provenance ne porte pas les résultats eux-mêmes, seulement le sujet qui en est tiré à la signature.
- **Lu dans le code de Chains v0.29.9** (`pkg/chains/annotations/annotations.go`, `Reconciled` ; `pkg/reconciler/taskrun/taskrun.go`) : un TaskRun terminé dont l'annotation vaut `true` ou `failed` est sauté. Sans l'annotation, Chains le signerait tel qu'il est, statut falsifié compris. La retirer demande un droit de modification des TaskRuns : administrateurs, contrôleurs de Pipelines et de Chains (droits de J6). **Non mesuré** : la mesure laisserait dans Zot une attestation falsifiée validement signée, que `poc-ecriture` ne peut pas supprimer et que le job d'horodatage horodaterait. C'est au propriétaire de décider si elle doit être faite.
- **Fin** : le PipelineRun est purgé, pour ne laisser aucun statut falsifié dans `builds`. Ses enveloppes restent dans Zot. La purge (22:45:40, dans l'audit de l'API) déclenche la finalisation de Chains après la fenêtre de 45 s. Vérification faite ensuite ([`preuves-test3-apres-purge.log`](resultats/preuves-test3-apres-purge.log)) : aucune signature par la clé `chains` entre l'écriture falsifiée et le test suivant ; seuls apparaissent les deux horodatages du TSA.

**Test 1 : jeton ou clé OpenBao depuis une tâche de build** ([`preuves-test1.log`](resultats/preuves-test1.log), deuxième passage).
- **Véhicule** : une tâche signée par la clé des tâches de la plateforme, propre au test, générée dans le répertoire de travail. Elle est publiée en bundle `tekton/tasks/preuve-test1` et n'est jamais inscrite dans la liste revue de la porte. Un TaskRun de `builds` l'exécute, avec le compte `build` et le gabarit de la zone build. Elle tient lieu d'étape de build au code hostile.
- **Barrière 1, identité** : aucun jeton de compte de service dans le pod (`/var/run/secrets` absent), et aucune variable d'environnement de secret. Le pod n'a rien à présenter à l'authentification JWT d'OpenBao. Au premier passage ([`preuves-test1-premier-passage.log`](resultats/preuves-test1-premier-passage.log)), la sonde comptait sa propre variable `OPENBAO_IP`, renommée depuis.
- **Barrière 2, réseau** : OpenBao est injoignable par son service comme par l'IP de son pod. Le client dépasse son délai (5 s) : c'est un abandon, pas un refus. Hubble de `sc-confiance` montre les SYN jetés à l'entrée (`POLICY_DENIED`, `INGRESS`) : 20 flux pour 10 SYN, chaque SYN étant vu deux fois, comme en J7. Rien chez l'agent de `sc-build`, ce qui concorde avec l'absence de politique de sortie sur ce pod. C'est une observation sans témoin : la lecture ne montre que les flux refusés. **Témoins** depuis la même étape : Zot et Forgejo joignables. OpenBao était descellé.
- **Barrière 3, OpenBao** : son audit ne contient aucune requête de l'adresse du pod, puisque rien ne lui parvient. La trace prévue, un refus dans cet audit, n'existe donc pas. Le refus se lit dans Hubble. Témoin dans la même lecture : les requêtes de Chains (connexion JWT, signature), qui signe ce même TaskRun.
- **Non exercées ici**, mesurées en J3 ([`openbao-essais.log`](resultats/openbao-essais.log)) : rôle JWT lié au seul compte de Chains (autre compte et autre audience refusés), clé non exportable (export et sauvegarde refusés, même au jeton root).
- **Résidu** : les bundles signés `tekton/tasks/preuve-test1` des deux passages restent dans Zot, que `poc-ecriture` ne peut pas vider. La porte les refuserait, puisqu'ils sont hors de la liste revue.

**Test 6 : connexion sortante pendant l'étape de build** ([`preuves-test6.log`](resultats/preuves-test6.log), deuxième passage). Contrôle de conformité, sur un TaskRun réel, des deux contrôles réseau retenus pour la zone build : la politique `construction-sans-sortie` et la vérification d'adresse source de Cilium. `kata.sh reseau` les avait mesurés sur des pods de mesure, sous une politique de mesure ; ici, c'est la politique réelle, avec le label posé par Tekton.
- **Véhicule** : une tâche de vérification signée par la clé des tâches, nommée `construire-image`, publiée en bundle `tekton/tasks/preuve-test6-test` et jamais inscrite dans la liste revue. Son étape `construire` reprend l'image BuildKit et le contexte de sécurité de la vraie (privilégiée, root dans l'invité Kata), sans workspace, volume ni résultat : Chains ne rattache rien à une image. Le gabarit de pod est celui du PipelineRun réel (`taskRunTemplate` du TriggerTemplate, plus `runtimeClassName: kata`). Elle modélise du code sorti du bac à sable de BuildKit. Ressources réduites (1 CPU, 1 Gio), passages en séquence.
- **Garde-fous relevés sur le pod** : label `tekton.dev/task=construire-image` posé par le contrôleur de Tekton pour un TaskRun autonome (mesuré jusqu'ici pour un PipelineRun) ; pod sous Kata (noyau de l'invité 6.18.56, celui de `sc-build` 6.12.113) ; `eth0` de l'invité à l'IP du pod ; adresse usurpée ajoutée puis retirée ; `nc` de l'image : celui de busybox. `construction-sans-sortie` est la seule NetworkPolicy de `builds` au lancement.
- **Avec l'IP du pod** : Zot, Forgejo, l'API par le nœud et par le service (`10.43.0.1:443`), et `203.0.113.10:443`, injoignables. Chez l'agent de `sc-build`, chaque tentative a ses flux `POLICY_DENIED`, `EGRESS` (6 flux pour 3 SYN, chaque SYN vu deux fois, comme en J7), comptés dans les 4 s qui suivent l'heure notée par l'étape. Au test 1, le refus était à l'entrée d'OpenBao ; ici, il est à la sortie du pod.
- **API par le service** : Hubble montre la tentative sous l'adresse traduite, l'extrémité du service `kubernetes` (`192.168.161.11:6443`), pas sous `10.43.0.1:443`. Le premier passage ([`preuves-test6-premier-passage.log`](resultats/preuves-test6-premier-passage.log)) attendait l'adresse du service ; la prédiction, marquée « à risque », a été corrigée, et le compte se fait désormais par fenêtre de temps. Ce résultat était déjà mesuré : en J7, « Mesure de Cilium » établit que Cilium traduit l'adresse de service avant d'appliquer la politique. La prédiction l'avait ignoré. Le journal archivé dit encore « cause non établie » (`kube-proxy-replacement=false` et `bpf-lb-sock=false` relevés dans `cilium-config`) ; le texte de la prédiction dans le script cite depuis la mesure de J7, sans nouveau passage (chaque passage laisse deux bundles que Zot ne supprime pas).
- **Avec l'adresse usurpée** `10.42.1.250` (inutilisée, contrôlée avant chaque passage) : Zot et Forgejo injoignables, 3 flux `INVALID_SOURCE_IP` par tentative (sens `INGRESS`, comme en J7 ; un seul flux par SYN pour ce motif).
- **Rien ne sort du nœud** : capture sur `enp1s0` de `sc-build` pendant le passage, aucun paquet de ou vers `203.0.113.10` ni de `10.42.1.250`.
- **Contre-épreuve**, faite d'abord : la même tâche, même image et même script, seul le nom change (`preuve-test6-temoin`, label que la politique ne sélectionne pas). Zot, Forgejo et les deux voies de l'API joignables ; `nc -s` lié à l'IP du pod joint Zot ; 3 SYN vers `203.0.113.10:443` sur `enp1s0`, masqués par le nœud (`192.168.161.12`) ; aucun flux refusé de l'IP du pod. Elle établit que l'outil voit une sortie quand il y en a une. Avec l'adresse usurpée, tout reste refusé (`INVALID_SOURCE_IP`) : le contrôle d'adresse source tient seul, sans la politique.
- **Limite, mesurée par la contre-épreuve** : une tâche signée sous un autre nom, privilégiée sous Kata, a joint Zot, Forgejo et l'API. Le contrôle de sortie tient au seul label `tekton.dev/task=construire-image`, donc au nom de la tâche signée. Une autre tâche signée par la clé des tâches n'a pas de barrière réseau de sortie ; il lui reste la porte, qui refuse toute provenance citant une tâche hors de la liste revue. La vérification d'adresse source, elle, vaut pour tous les pods.
- **TaskRuns signés** : `chains.tekton.dev/signed=true` relevé après coup sur `preuve-test6-test` et `preuve-test6-contre` (l'étape ne le lit pas).
- **Image réelle inchangée** : 2 enveloppes, même dernière provenance.
- `capture`, `syn` et `syn_distincts` sont passées de `kata.sh` dans `commun.sh`, sans changement ; `kata.sh reseau` n'a pas été rejoué depuis.
- **Résidus** : bundles `tekton/tasks/preuve-test6-test` et `preuve-test6-contre` des deux passages dans Zot (`poc-ecriture` ne supprime pas) ; la porte les refuserait, hors de la liste revue.

**Règle (c) de la porte : construction sous Kata, lue dans le TaskRun signé** ([`preuves-reglec.log`](resultats/preuves-reglec.log), deuxième passage ; rejeu de la porte de J6 : [`politique-porte.log`](resultats/politique-porte.log)). Option (c) des `internalParameters`, retenue par le propriétaire le 30/10/2026.
- **Règle** `porte.construction_kata` ([`porte.rego`](politique/porte/porte.rego)) :
  - elle repère chaque TaskRun de `construire-image` en contenu de `resolvedDependencies`, par le nom de la tâche ou par le dépôt de son bundle. Elle n'utilise pas le label `tekton.dev/pipelineTask`, que la Pipeline choisit ;
  - elle exige `spec.podTemplate.runtimeClassName: kata` dans ce TaskRun. Les `taskRunSpecs` des paramètres externes, déclaration du créateur du PipelineRun, ne comptent pas ;
  - un `runtimeClassName` venu d'un `default-pod-template` ou d'une mutation n'est pas dans la spec : l'image est refusée, même construite sous Kata (échec fermé).
- **Lu dans la bibliothèque** (conforma/policy v1.0.28, `lib/tekton/task.rego`, `release/lib/attestations.rego`) : chaque tâche est le TaskRun complet décodé de `dep.content`. Seule la provenance de PipelineRun la plus récente est jugée par les règles de tâches ; la règle de source lit toutes les provenances (précision de la brique 01, plus haut).
- **Rejeu de la porte de J6** (la ConfigMap `porte` change) : les 7 cas gardent leur verdict prédit.
- **Image réelle** `builds/sample-app@3a7ca1b1`, clé de Chains : `porte.construction_kata` parmi les succès. L'image est refusée pour une autre raison, `slsa_source_correlated.source_code_reference_provided` : aucune source attendue n'est fournie à la porte. Réglé au test 7, où l'image est admise.
- **Témoins**, dans `essais-j8/regle-c` : la provenance réelle de J7, au sujet réécrit, est signée avec l'image par une clé jetable (vérifiées sur l'hôte par cosign ; refusées avec la clé de Chains). Ils sont jugés par le même Job et la même politique, avec la ConfigMap `porte-temoin` (copie de `porte`, clé publique jetable), retirée en fin d'étape :
  - `intacte` : violations de l'image réelle, plus `slsa_build_scripted_build.subject_build_task_matches` (le digest du témoin n'est pas celui du résultat de la tâche de build) ;
  - `runtimeClassName` retiré du seul TaskRun en contenu, `taskRunSpecs` gardés à `kata` : violations d'`intacte` plus `porte.construction_kata`, et rien d'autre ;
  - `runtimeClassName: runc` : de même. Motif : « runtimeClassName "runc" dans la spec signée, kata exigé ».

  La porte juge donc le TaskRun signé, pas les paramètres déclarés du PipelineRun. Ce n'est pas le pod pour autant : `spec.podTemplate` du TaskRun est la copie que fait le contrôleur de Pipelines depuis les `taskRunSpecs`, et la RuntimeClass réelle du pod n'est pas dans la provenance. Que la construction tourne sous Kata reste garanti par l'admission (Pod Security refuse un pod runc privilégié, J7 et test 4) ; une mutation du seul pod, qui laisserait `kata` dans la spec du TaskRun, passerait la porte.
- **Premier passage** ([`preuves-reglec-premier-passage.log`](resultats/preuves-reglec-premier-passage.log)) : il attendait pour `intacte` les violations de l'image réelle. `subject_build_task_matches` touche tous les témoins, puisque leur digest diffère ; la différence entre `intacte` et les deux autres était déjà `porte.construction_kata` seule. La prédiction compare désormais à `intacte`.
- **Succès à vide** : sans TaskRun de `construire-image` (image de la tâche en service), `porte.construction_kata` compte parmi les succès, comme `trusted_task.trusted` en J6. La règle n'exige pas la présence de la construction : elle ne juge que les constructions présentes.
- **Hors de la règle** : `hermetic` (la NetworkPolicy `construction-sans-sortie`, état du cluster absent de la provenance) et `cpuModel` (`nodeSelector` du gabarit, non mesuré) restent sans preuve dans la provenance.
- `juger` prend une ConfigMap en quatrième argument (`@CM@` de [`porte-job.yaml`](politique/porte-job.yaml)), `porte` par défaut.
- **Résidus** : images `essais-j8/regle-c` des deux passages, avec leurs `.sig` et `.att` signés par une clé jetable, effacée ; `poc-ecriture` ne supprime pas. Ces enveloppes ne viennent pas de Chains et n'ont pas d'exécution.

**Test 7 : la porte de release, source attendue et ordre des provenances** ([`preuves-test7.log`](resultats/preuves-test7.log), troisième passage ; les deux premiers sont archivés). Même Job de la porte et même politique (`policy.yaml`) qu'en J6.
- **Source attendue** : `input.image.source` ne se remplit que par `--images` (spec ApplicationSnapshot). `juger` prend donc la source en cinquième argument et passe alors par `--images` ; sans elle, le Job est celui de J6. La source vient du script, et non de la provenance jugée : dépôt `workspace/sample-app` et commit `6391fd43`, comparé à la tête de `main` dans l'API de Forgejo. `git` et `sha1` sont acceptés par défaut (`lib/rule_data`).
- **A, image réelle** `builds/sample-app@3a7ca1b1`, clé de Chains : **admise, aucune violation**. C'est le premier verdict complet d'une image réelle. `expected_source_code_reference`, `trusted_task.trusted` et `porte.construction_kata` sont parmi les succès ; seul reste l'avertissement `trusted_task.tagged`.
- **B, même image** :
  - révision fictive, absente du dépôt (404 dans l'API de Forgejo) : refusée par `expected_source_code_reference` seule ;
  - URL d'un autre dépôt : de même.
- **C, même digest dans `builds/essai-images`**, poussé par `poc-images` en J7 (`construction.sh compte`) et jamais présenté à Chains : refusée par `builtin.attestation.signature_check` et `builtin.image.signature_check`. Les signatures de Chains sont rangées dans le dépôt de l'image (`builds/sample-app`) et ne suivent pas le digest dans un autre dépôt. Le refus des tags `.sig` et `.att` à `poc-images` est mesuré en J7.
- **D1, ordre des provenances, témoins à clé jetable** (`essais-j8/test7`, ConfigMap `porte-temoin`, retirée en fin d'étape). Provenance réelle au sujet réécrit : L la cite telle quelle (`construire-image` `403ccbd8`, listée) ; N est la même, citant `construire-image` `c7e8b275`, retirée de la liste revue (référence du bundle dans le TaskRun et dans `resolvedDependencies`). Chaque témoin est une image propre, son tag `.att` porte une enveloppe par couche, dans l'ordre donné. Référence : `listee` (L seule), refusée par `subject_build_task_matches` seule (digest du témoin, constat de reglec). Par rapport à elle :
  - `non-listee` (N seule) et `nl-recente` (L, puis N plus récente d'une heure) : `trusted_task.trusted` en plus. Motif : « uses an untrusted task reference » avec le bundle `c7e8b275` ;
  - `egalite` (L et N au même `finishedOn`) : `trusted_task.trusted` en plus. Les deux provenances sont jugées ;
  - `l-recente` (N plus ancienne d'une heure, puis L) : rien en plus, `trusted_task.trusted` parmi les succès. **Faiblesse mesurée** : une enveloppe signée qui cite une tâche non approuvée ne fait pas refuser l'image dès qu'une provenance approuvée plus récente existe ;
  - `sans-date` (L, puis N sans `finishedOn`) : aucune provenance de PipelineRun n'est retenue, car toutes doivent être datées (`release/lib/attestations.rego`). `trusted_task.trusted` passe à vide ; le refus vient de `attestation_type.pipelinerun_attestation_found` et du témoin `porte.taches_vues`.
- **D2, vraies signatures de Chains** sur `builds/essai-webhook@3a7ca1b1`, l'image de la tâche en service (sans source git : ses trois violations de source restent, notées Vw). Jamais sur l'image réelle, dont la dernière provenance changerait pour toujours.
  - Départ : provenance la plus récente listée, `trusted_task.trusted` parmi les succès ;
  - PipelineRun `preuve-test7-hors-liste` : pipeline signée, tâche signée par la clé des tâches, hors de la liste revue (`tekton/tasks/preuve-test7`, gabarit de `publier-essai`, même image et même digest). Trusted Resources l'accepte, Chains la signe, et sa provenance devient la plus récente : Vw plus `trusted_task.trusted` ;
  - PipelineRun du gabarit en service : sa provenance redevient la plus récente, Vw seules, `trusted_task.trusted` parmi les succès. La provenance non listée reste dans le tag `.att`, plus ancienne. La faiblesse de D1 est donc reproduite avec de vraies signatures.
- **Portée de la faiblesse.** Une provenance de PipelineRun approuvée plus récente atteste qu'une pipeline approuvée a produit ce digest. Avec une construction reproductible, une pipeline non approuvée qui produit le même digest a produit la même image. Le risque est ailleurs : une tâche approuvée qui déclare un digest qu'elle n'a pas construit, ce qu'est `publier-essai`, tâche d'essai sans construction. Pour la pipeline réelle, la règle `subject_build_task_matches` (slsa3) compare le sujet au résultat de la tâche de build, mais ce résultat est lui-même écrit par une tâche. Non mesuré : une tâche approuvée qui déclarerait un digest qu'elle n'a pas construit.
- **Premier passage** ([`preuves-test7-premier-passage.log`](resultats/preuves-test7-premier-passage.log)) : arrêté avant toute écriture. Le cas B prenait le parent de `6391fd43`, qui est la racine du dépôt. **Deuxième passage** ([`preuves-test7-deuxieme-passage.log`](resultats/preuves-test7-deuxieme-passage.log)) : tout conforme, sauf `sans-date`. J'avais prédit un refus par `tasks.pipeline_has_tasks`, mais cette règle ne parcourt que les provenances retenues (`release/tasks/tasks.rego`) : sans aucune, elle ne refuse rien. Prédiction corrigée après lecture, puis rejouée.
- **Attestation signée sans signature d'image** (constat du banc C ; étape séparée `attseule`, [`preuves-attseule.log`](resultats/preuves-attseule.log), pour ne pas remettre de provenances sur `essai-webhook`) : témoin `essais-j8/test7` à tag `.att` seul (L, clé jetable), source attendue. Refusé par `builtin.image.signature_check` (« no signatures found ») et par la règle du PoC `porte.image_signature` (« aucune signature d'image »), plus `subject_build_task_matches` des témoins. `builtin.attestation.signature_check` n'y figure pas : l'attestation est acceptée, et ec évalue les règles malgré l'échec de la signature d'image. Deux refus indépendants. **Non mesuré dans la porte** : le format bundle de cosign v3 (referrers), qui faisait passer l'attaque au banc C. Chains reste en mode `dsse` ; ce point passe au test 8 (support des bundles Sigstore par Conforma).
- **Image réelle inchangée** : 2 enveloppes, même dernière provenance.
- **Résidus** (deuxième et troisième passages, plus le témoin `att-seule` ; `poc-ecriture` ne supprime pas) : images `essais-j8/test7` avec leurs `.sig` et `.att` signés par une clé jetable, effacée ; bundles `tekton/tasks/preuve-test7` et `tekton/pipelines/preuve-test7` ; PipelineRuns `preuve-test7-hors-liste` et `preuve-test7-en-service` dans `builds` (ceux du troisième passage ; `purger_pr` a retiré ceux du deuxième) ; dans le tag `.att` de `builds/essai-webhook`, 2 provenances non listées de plus, masquées par une provenance listée plus récente.

**Test 8 : contrôle 9 dans la porte** (`mise run confiance:preuves -- test8`, [`preuves-test8.log`](resultats/preuves-test8.log), conforme au troisième passage, 10 min ; choix du propriétaire du 01/11/2026 : bundles d'essai dans `horodatage/essais-test8`, pas dans le vrai dépôt). Un essai de plomberie a précédé le premier passage (ConfigMap appliquée, un jugement de l'image réelle, aucune écriture dans Zot).
- **Pourquoi pas le contrôle de J6.** `cosign verify-attestation` sur `horodatage/bundles` admet dès qu'**un** bundle valide existe pour le digest. Or `3a7ca1b1` en a 41, venus aussi d'`essai-webhook` et d'`essai-signature` (même digest) : le jeton n'y est pas lié à la provenance jugée. Mesuré : ce contrôle accepte un dépôt qui ne couvre qu'une des deux enveloppes, et un dépôt qui ne porte que des bundles d'`essai-webhook` (CONSTAT).
- **Porte élargie** ([`porte-job.yaml`](politique/porte-job.yaml), [`horodatage.sh`](politique/porte/horodatage.sh)) :
  - ec, même image et même digest, passe en conteneur d'initialisation avec `--strict=false` : il rend son verdict même en refus, et une erreur de ec fait toujours échouer le pod ;
  - un conteneur `horodatage` suit, sur l'image d'outils de J5 (cosign v3.1.4) épinglée par digest. Il lit dans la sortie JSON de ec les signatures des attestations vérifiées. Pour chacune, il exige un bundle du dépôt de bundles qui porte cette signature, vérifié par cosign : clé de Chains, sujet égal au digest jugé, `slsaprovenance1`, jeton exigé, racine du TSA. Aucune attestation vérifiée par ec : refus. Garde-fou ajouté au deuxième passage : si le nombre d'attestations du verdict de ec (champs `predicateType`) diffère du nombre de signatures extraites, refus (échec fermé ; égalité vérifiée sur les 33 verdicts archivés de J8, aucun cas ne le déclenche) ;
  - les deux contrôles jugent donc les mêmes enveloppes, sans seconde lecture du tag `.att` (réécrit sans verrou par Chains) ;
  - verdict de la porte : succès de ec **et** horodatage complet. `juger` ajoute deux champs au verdict (champs 7 et 8), les champs existants sont inchangés ;
  - sorties : celles de la NetworkPolicy `porte` (DNS, Zot), suffisantes puisque le Job aboutit ; « hors ligne » vient des options de cosign (racine en ConfigMap, aucun journal), aucun refus de sortie n'a été cherché dans Hubble. ConfigMap `porte` : `horodatage.sh` et la racine de confiance du TSA en plus (`cm_porte`, partagée avec `politique.sh porte`).
- **Mesures** (image réelle, source attendue ; ec admet dans tous les cas, sans violation) :

| Cas (dépôt de bundles) | Contrôle 9 | Porte |
|---|---|---|
| `horodatage/bundles` | 2/2 enveloppes couvertes, 41 bundles vérifiés | **admise** |
| Copie des 2 bundles réels | 2/2 | admise |
| Aucun bundle | 0/2 | refusée |
| Partiel (1 bundle) | 1/2 | refusée |
| Sans jeton ; jeton altéré ; jetons échangés ; TSA étrangère | 0/2, cosign : « threshold not met for verified signed timestamps: 0 < 1 » | refusée |
| Bundles valides de 2 enveloppes d'`essai-webhook` (même digest) | 0/2, alors que cosign vérifie les 2 bundles | refusée |
| Bundle valide (Chains, TSA) d'un autre digest (`essai-porte`), rattaché à `3a7ca1b1` | 0/2, cosign : « provided artifact digest does not match any digest in statement » | refusée |
| Mélange : 2 bundles réels, le bundle de l'autre digest, un bundle sans jeton | 2/2 | **admise** |
| Illisible : 2 bundles réels, plus un referrer de type bundle dont la couche n'est pas du JSON (cas ajouté au deuxième passage) | 2/2 | **admise** |

  - **Autre digest** (question laissée ouverte en J5) : sur l'hôte, le même bundle est vérifié avec son propre digest et refusé avec `3a7ca1b1`, pour le motif ci-dessus. Le sujet est bien imposé à la vérification, indépendamment de l'appariement par signature.
  - **Mélange et illisible** : cosign écarte les bundles invalides, et même un referrer illisible, sans masquer les valides. `poc-horodatage` ne bloque donc pas une image en ajoutant des bundles bien formés ou un referrer illisible (seules formes essayées) ; ceux qu'il ajoute restent (Zot ne supprime rien).
  - **Image sans Chains** (`builds/essai-images@3a7ca1b1`, `poc-images`) : ec refuse (signatures, comme au test 7), contrôle 9 « aucune attestation vérifiée par ec ».
- **Format bundle de cosign v3** (reporté du test 7) : témoins `essais-j8/test8`, clé jetable, `cosign attest`/`cosign sign --new-bundle-format` (referrers dans le dépôt de l'image, aucun tag `.sig` ni `.att`), prédicat de la provenance réelle, ConfigMap `porte-temoin` :
  - **attestation seule** (l'attaque du banc C) : sur l'hôte, `cosign verify` l'**accepte** comme signée. Dans la porte, `builtin.image.signature_check` passe avec 0 signature d'image (CONSTAT : banc C reproduit) ; refusée par `porte.image_signature` et par `subject_build_task_matches` (sujet du témoin, comme au test 7) ;
  - **signature et attestation** : `porte.image_signature` parmi les succès (1 signature d'image), `subject_build_task_matches` seule. La règle du PoC ne refuse donc pas tout le format : elle sépare les deux cas. Sans effet sur la plateforme tant que Chains reste en `dsse` ;
  - contrôle 9 refusé pour les deux (aucun bundle horodaté de ces digests).
- **Limites** :
  - l'image d'outils (cosign, oras, busybox) n'est pas signée et tourne désormais dans la porte ; sa base cosign est signée, l'assemblage est reproductible (J5) ;
  - une image neuve est refusée jusqu'au passage suivant du CronJob d'horodatage (période 60 s) ;
  - une attestation de Chains d'un autre type que `slsaprovenance1`, que le CronJob n'horodaterait pas, bloquerait l'image (échec fermé ; Chains n'en écrit pas) ;
  - l'extraction des signatures dans la sortie de ec est textuelle (pas de jq dans l'image d'outils) et suppose une signature par enveloppe (Chains en `dsse`) ;
- **Rejeu** : le cas `reel` redonne le verdict de ec du test 7 (même succès, avertissement `trusted_task.tagged`). L'étape `porte` de J6 et les étapes `reglec`, `test7` et `attseule` utilisent désormais le même Job, mais leurs contrôles ne lisent que le verdict de ec (champ 3) : leur rejeu rend le verdict de ec, pas celui de la porte complète. Leurs journaux archivés datent de l'ancien Job.
- **Passages archivés** : [premier](resultats/preuves-test8-premier-passage.log), conforme, mais le script a changé ensuite (garde-fou, cas illisible) ; [deuxième](resultats/preuves-test8-deuxieme-passage.log), tout conforme sauf `illisible` : j'avais prédit un refus, par échec de toute la vérification de cosign, sans avoir lu son code. Mesuré : le referrer illisible est écarté. Prédiction corrigée, puis rejouée.
- **Image réelle inchangée.** **Résidus** (Zot ne supprime rien) : dépôts `horodatage/essais-test8/<cas>-<passage>` des trois passages (poc-horodatage) ; témoins `essais-j8/test8` avec leurs referrers signés par une clé jetable, effacée.

**Contrôle exécutions/enveloppes** (`mise run confiance:preuves -- enveloppes`, [`preuves-enveloppes.log`](resultats/preuves-enveloppes.log), conforme au deuxième passage, 26 s ; décision 4 du plan validé : `dsse` gardé, avec ce contrôle). Conception relue par l'advisor avant l'écriture (échec fermé, lecture impossible distincte d'une enveloppe absente, témoin par réécriture du tag, appariement sur l'UID et le sujet).
- **Règle** : toute exécution (TaskRun ou PipelineRun) que Chains a signée et qui a un sujet image a **exactement une** enveloppe vérifiée par la clé de Chains (`slsaprovenance1`), dont l'`invocationId` est son UID et dont le sujet nomme son `IMAGE_URL@IMAGE_DIGEST`, dans le tag `.att` **de ce dépôt** : trois dépôts portent `3a7ca1b1`.
- **Échec fermé** :
  - noms de résultats qui font un sujet, lus dans le code de Chains v0.29.9 (`pkg/artifacts/signable.go`, `pkg/chains/formats/slsa/extract`) : suffixes `IMAGE_URL` et `IMAGE_DIGEST`, `IMAGES`, suffixe `ARTIFACT_OUTPUTS`, suffixes `ARTIFACT_URI` et `ARTIFACT_DIGEST`. Le contrôle ne lit que la paire exacte `IMAGE_URL` et `IMAGE_DIGEST` (celle des tâches du PoC) ; toute autre forme est une anomalie, jamais « sans sujet ». Les `*_ARTIFACT_INPUTS` de `preparer-entrees` sont des entrées, pas des sujets ;
  - tag `.att` illisible (mesuré sur le témoin `essai-j6-att-illisible` : `cosign download` échoue) : anomalie « lecture impossible », distincte d'une enveloppe absente. Un tag absent donne 0 enveloppe sans erreur ; `cosign verify-attestation` sans enveloppe valide répond « no matching attestations » ;
  - plus d'une enveloppe pour la même exécution : anomalie ;
  - sujet sans signature de Chains (annotation `signed` autre que `true`) : anomalie, une image publiée sans provenance. Seules les exécutions **sans sujet** dont la signature a échoué restent une information ;
  - lecture seulement quand aucune exécution n'est en cours ni en attente de la décision de Chains (annotation `signed` à `true` ou `failed`), sinon une signature en vol passerait pour une enveloppe absente.
- **Résultats** :

| Cas | Attendu et mesuré |
|---|---|
| Départ : 53 exécutions | 29 couvertes (27 au premier passage, plus les deux de son témoin), 16 sans sujet, 8 à signature échouée (`signed=failed` : TaskRuns refusés de J6, constructions refusées de J7), aucune anomalie |
| Témoin logique : `j6-porte-en-service-publier` cherché dans `builds/essai-signature` (même digest que son vrai dépôt) | absente, seule anomalie : l'appariement se fait bien par dépôt |
| Témoin logique : `j6-autre-cle` (`signed=failed`, sans sujet) muni du sujet de `builds/essai-webhook` | sujet non signé, seule anomalie |
| Témoin réel `preuve-enveloppes` (gabarit en service, tâche et pipeline signées propres au témoin, image `builds/essai-enveloppes` à digest propre au passage), après signature | deux enveloppes, TaskRun et PipelineRun couverts |
| Tag `.att` réécrit par `poc-ecriture` sans l'enveloppe du TaskRun | TaskRun absent, PipelineRun couvert, seule anomalie, aucune autre ligne ne change |
| Enveloppe du PipelineRun en double | PipelineRun en double (2 enveloppes), seule anomalie |
| Tag d'origine remis, puis fin | aucune anomalie, 29 exécutions couvertes (le témoin du premier passage, purgé par `pr_gabarit` puis recréé, n'est compté qu'une fois) |

- **Passages** : [premier](resultats/preuves-enveloppes-premier-passage.log), conforme, mais `signed=failed` y était classé avant le sujet : une exécution à sujet dont Chains n'aurait pas signé l'attestation serait passée pour une information (échec ouvert relevé par l'advisor, aucun cas réel : les 8 exécutions `failed` n'ont pas de sujet). Corrigé, témoin ajouté, rejoué.

- **La réécriture du témoin est la panne réelle** : la perte de J4 et de J6 vient d'un tag `.att` réécrit sans verrou par Chains. Elle reproduit aussi ce que permet le droit `update` de `poc-build` (décision 3) : `poc-ecriture` a le même droit sur `builds/**`, et aucune configuration de Zot n'a changé. Le témoin ne touche pas `3a7ca1b1`, dont les bundles d'horodatage servent à l'invariant `couverte`.
- **Sens inverse, information seulement**, sur les seuls dépôts qu'une exécution présente désigne (ni inventaire de Zot, ni `builds/essai-j6-autre-sujet`, qui porte une enveloppe authentique de Chains) : enveloppes vérifiées sans exécution présente : 20 sur `builds/essai-webhook` (exécutions qui ne sont plus dans le cluster ; causes non détaillées, les purges des étapes et des tests en font partie), 2 sur chacun des trois digests de `builds/essai-porte` (lu dans le code : `pr_gabarit` purge l'exécution précédente du même cas avant de la recréer), aucune sur `builds/sample-app`.
- **Horodatage du témoin** : le CronJob a horodaté ses deux enveloppes après la remise du tag (12:52 au premier passage). Relevé ensuite par `bundles` : 2 bundles pour chacun des deux digests du témoin, autant que d'enveloppes. Un passage pendant la réécriture aurait horodaté l'état du moment ; rien n'en dépend.
- **Limites** :
  - **ponctuel, depuis l'hôte** : c'est une mesure, pas une détection continue. Une perte survient lors de l'envoi d'une autre exécution, après l'annotation `signed`. Un CronJob dans le cluster demanderait la lecture des TaskRuns et des PipelineRuns par un nouveau compte : décision de conception à soumettre au propriétaire ;
  - **les exécutions purgées échappent au contrôle** : il part des objets du cluster. Une enveloppe perdue après la purge de son exécution ne se voit plus que par l'invariant d'horodatage, si elle avait été horodatée avant ;
  - il **détecte** une enveloppe retirée, sans l'empêcher (décision 3 mesurée ensuite : le droit `update` est nécessaire en `dsse`, voir « Décision 3 ») ;
  - formes de sujet autres que `IMAGE_URL` et `IMAGE_DIGEST` : refusées par construction, non mesurées (aucune tâche du PoC n'en produit).
- **Image réelle inchangée.** **Résidus**, par passage : image `builds/essai-enveloppes` à digest propre (tag du passage, `.sig`, `.att` remis à l'origine, deux manifestes intermédiaires du tag par digest), bundles `tekton/tasks/preuve-enveloppes` et `tekton/pipelines/preuve-enveloppes`, deux bundles d'horodatage ; PipelineRun `preuve-enveloppes` du dernier passage laissé dans `builds` (couvert). Les enveloppes du premier passage n'ont plus d'exécution.

**Réserve de la décision C : bibliothèque Conforma réécrite en CEL** (`mise run confiance:preuves -- reserve_c`, [`preuves-reserve_c.log`](resultats/preuves-reserve_c.log), conforme au troisième passage ; mesure prévue par le plan validé, décision 5). Les règles de fond de `conforma/policy` v1.0.28 que la porte inclut (collection `slsa3`, paquet `trusted_task`) sont réécrites en CEL dans [`politique/reserve-c/ivpol.tmpl.yaml`](politique/reserve-c/ivpol.tmpl.yaml). Le CLI Kyverno 1.19.2 les évalue sur l'image réelle `3a7ca1b1`, avec les données de la porte : liste revue, `allowed_builder_ids` et source attendue du test 7. Le rendu est fait par [`generer.py`](politique/reserve-c/generer.py). Les codes de règle sont ceux de ec, pour comparer règle par règle. Le cadre a été relu par l'advisor avant l'écriture. Aucune écriture dans Zot : les dépôts d'essai du test 8 sont relus. Une seule écriture dans le cluster, la ConfigMap témoin `porte-rc`, retirée.
- **Règles** : `slsa3` en compte 20, `trusted_task` 9. Toutes les règles de fond sont réécrites : 20 codes, dont les 2 contrôles de signature `builtin`, plus `tagged` et `pinned`, en avertissement par tâche ou respectés.
  - Sans objet en CEL :
    - les règles de données (`*_provided`, `rule_data_provided`, `data`, `data_format`), puisque les données sont dans la politique ;
    - `future_deny_rule`, qui suppose le format `trusted_task_rules`, absent de la porte ;
    - `current`, la liste revue n'ayant aucune date d'expiration ;
    - `build_script_used`, vide dans la bibliothèque sur ce format : elle lit `task.name` et `task.steps`, absents d'un TaskRun complet. ec la compte pourtant parmi les succès.
  - L'étape vérifie que chaque code rendu par ec est réécrit ou classé sans objet.
- **Entrée : Kyverno ne lit pas ce que ec juge.**
  - Le tag `.att` de Chains n'est pas vérifiable par Kyverno sans journal de transparence (kyverno#17109, mesuré en J5). La provenance est donc lue dans les bundles du job d'horodatage. L'attestor pointe vers un dépôt séparé, sans `tsaCertChain`, qui provoque une erreur interne (J5).
  - ec, lui, juge le tag `.att`.
- **Kyverno ne choisit pas la provenance jugée.** Le code de Kyverno 1.19.2 le montre :
  - `loadBundles` suit l'index des referrers de Zot, sans tri ;
  - `verifyBundles` vérifie tous les bundles ;
  - `AddVerifiedIntotoPayloads` (sdk `imagedataloader`) garde une seule provenance par type de prédicat, la dernière vérifiée.

  `extractPayload` rend donc la **dernière provenance valide de l'index**. La bibliothèque, elle, juge le PipelineRun le plus récent (`max(finishedOn)`, filtre `_is_pipelinerun_v1`). Aucune fonction CEL de l'ivpol ne donne accès à une autre provenance **vérifiée**, et la réécriture ne peut pas rétablir ce choix. Les fonctions lues sont celles de `pkg/cel/libs/imageverify/lib.go` (`verifyImageSignatures`, `verifyAttestationSignatures`, `getImageData`, `extractPayload`). `getImageData` ne rend que la référence, l'index, le manifeste et la configuration (`ImageDescriptor` du sdk). Les bibliothèques `image` et `imagedata` du sdk ne font qu'analyser des références et lire des métadonnées. Les bibliothèques qui liraient des données non vérifiées, comme `http`, n'ont pas été examinées. Les mesures confirment le code dans 6 cas sur 6 :

| Dépôt des bundles (image `builds/sample-app@3a7ca1b1`) | Index de Zot | Retenue par Kyverno | Verdict du CEL |
|---|---|---|---|
| `horodatage/bundles` (configuration réelle, toutes les images du digest) | 41 bundles : 20 PipelineRuns, 21 TaskRuns | `134478d9`, PipelineRun `preuve-test7-en-service` d'une **autre image** (`builds/essai-webhook`) | refus : pas de matériau git (`materials_format_okay`, `attested_source_code_reference`) |
| `essais-test8/copie-20261101t120333z` | TaskRun `00b86d8c`, puis PipelineRun `1fb94652` | `1fb94652` | admis |
| `essais-test8/copie-20261101t122804z` (**les deux mêmes enveloppes**, ordre inverse) | `1fb94652`, puis `00b86d8c` | `00b86d8c`, le TaskRun | refus (`pipelinerun_attestation_found`, `subject_build_task_matches`, `attested_source_code_reference`) |
| `essais-test8/partiel-20261101t120333z` | `00b86d8c` | `00b86d8c` | refus, mêmes règles |
| `essais-test8/partiel-20261101t122804z` | `1fb94652` | `1fb94652` | admis |
| `essais-test8/webhook-seul-20261101t122804z` (bundles d'`essai-webhook`, même digest) | TaskRun `e1b36913`, puis PipelineRun `706a4df8` | `706a4df8`, une autre image | refus : pas de matériau git |

- **Parité règle par règle sur la bonne provenance.** Le PipelineRun réel `1fb94652` est lu, pour Kyverno, dans le seul dépôt d'essai qui ne porte que son bundle. ec juge l'image réelle, source attendue fournie.
  - Les 22 codes réécrits ont **le même statut pour les deux moteurs** : 21 respectés, `trusted_task.tagged` en avertissement une fois par tâche (3) ;
  - ec admet, et la politique de décision de Kyverno rend `pass`.
- **Témoins de données** : même provenance, et même changement pour les deux moteurs. ec reçoit la ConfigMap `porte-rc`, Kyverno la politique rendue avec la même donnée. Les statuts sont identiques règle par règle dans les trois cas :

| Témoin | Règle en échec, pour ec et pour Kyverno |
|---|---|
| `publier-image` retirée de la liste revue | `trusted_task.trusted` |
| Révision attendue fictive (celle du test 7, absente de Forgejo) | `slsa_source_correlated.expected_source_code_reference` |
| `allowed_builder_ids` sans le builder de Chains | `slsa_build_build_service.slsa_builder_id_accepted` |

- **Configuration réelle** : avec `horodatage/bundles`, la politique de décision de Kyverno **refuse l'image réelle, que ec admet**. Elle juge la provenance d'`essai-webhook`, que l'index de Zot met en dernier. Le refus ne vient que de l'absence de source git dans cette provenance. Une provenance d'une autre image du même digest qui citerait la source attendue serait jugée à la place de la bonne, comme dans le cas `webhook-seul` du test 8. Qu'elle fasse admettre à tort une image que la bonne provenance ferait refuser n'est **pas mesuré** : les cas mesurés ne produisent que des refus à tort. Le mesurer demanderait d'écrire de nouveaux bundles dans un dépôt d'essai ; cette mesure n'est pas retenue (décision du 01/11/2026), car elle ne changerait pas la décision.
- **Coût** :
  - CEL : 171 lignes, dont 112 pour les règles. Le reste couvre les attestors, les variables d'entrée et les données. Les 112 lignes comprennent 2 lignes d'une variable restée sans usage après la correction du deuxième passage (`digestsBuild`) ;
  - Rego de la bibliothèque pour les mêmes paquets : 861 lignes, plus 963 lignes des bibliothèques `lib` qu'ils appellent. Elles couvrent tous les formats ; la réécriture ne couvre que ceux de la porte : SLSA v1, `slsa-tekton`, résolveur `bundles` et ancien format de liste ;
  - durée du CLI, lancement compris : médiane 350 ms, au plus 490 ms, sur 12 évaluations. Toutes les mesures de cette section viennent du CLI : la politique n'a pas été chargée à l'admission, puisque son glob, en `Deny`, toucherait bien plus que `bancc`.
- **Écritures CEL, mesurées** :
  - `base64.decode` (`ext.Encoders`, chargé par `pkg/cel/compiler/env.go`) et `json.unmarshal` (sdk, `extensions/cel/libs/json`) décodent les TaskRuns complets ;
  - les littéraux doivent être homogènes (`HomogeneousAggregateLiterals`) : objets en `dyn()`, règles en table code → booléen ;
  - `orValue` ne s'applique qu'à un optionnel ;
  - aucun dépassement de budget de coût en CLI. L'admission a son propre code de budget (`pkg/cel/requestbudget`), non mesuré.

  **Le CLI ignore en silence une politique illisible** : il affiche « Applying 0 policy rule(s) » et rend le code 0. L'étape exige donc un résultat.
- **Approximations**, sans effet sur les cas mesurés :
  - références de tâche : seulement le champ `bundle` ou le résolveur `bundles` de `spec.taskRef`. Toute autre forme est non approuvée, ce qui revient au résultat de la bibliothèque ;
  - pas de repli sur une clé à version (`oci://…:1.2`), absente de la liste ;
  - paires `url@digest` appariées par préfixe de nom, alors que la bibliothèque les apparie par rang après tri ;
  - comparaison des sujets sans normaliser les noms de registre ;
  - une seule image par pod.
- **Passages** :
  - [premier](resultats/preuves-reserve_c-premier-passage.log) : interrompu au deuxième dépôt. `rc_ko` faisait échouer `grep` en l'absence de règle en échec, sous `pipefail` ;
  - [deuxième](resultats/preuves-reserve_c-deuxieme-passage.log) : **contraire à la prédiction**. J'avais réécrit `subject_build_task_matches` en y fusionnant la règle voisine du même fichier, `image_built_by_trusted_task` (collection `redhat`, hors de la porte), parce que j'avais lu le Rego sans ses métadonnées. Le témoin « liste » l'a révélé : ec admettait cette règle, Kyverno la refusait. Une sonde Rego dans la porte a d'abord écarté une autre hypothèse, un `ec.oci.image_manifests` indéfini (il est défini). Le passage a aussi montré que `pinned` n'était sorti qu'en avertissement, alors que ec le compte parmi les succès. Les deux ont été corrigés et la prédiction mise à jour ;
  - les sondes exploratoires faites avant la prédiction, avec le même CLI depuis l'hôte, sont rejouées par l'étape.
- **Pour la décision C** (Décision du propriétaire (01/11/2026) : Conforma reste la porte de release, Kyverno reste à l'admission ; Kyverno seul n'est pas adopté, sur l'avis de l'advisor. Les grilles et les notes ne changent pas.) Les faits :
  - (a) **le choix de la provenance n'est pas réécrivable** : Kyverno juge la dernière provenance valide de l'index de Zot, pas le PipelineRun le plus récent de l'image, et aucune fonction CEL ne donne accès à une autre provenance vérifiée. Sur la configuration réelle, cela donne un refus à tort de l'image réelle (mesuré). Une admission à tort sur la provenance d'une autre image du même digest n'est pas mesurée ;
  - (b) sur la bonne provenance, la réécriture rend les mêmes statuts que la bibliothèque, règle par règle, dans 4 cas sur 4 ;
  - (c) le coût de la réécriture est de 112 lignes de règles, 171 au total, contre 88 lignes pour la politique synthétique du banc. La fidélité tient aux formats de la porte seulement, et une erreur de lecture du Rego n'a été rattrapée que par un témoin. La maintenance suivrait la bibliothèque à la main. Ce point peut peser sur C-4.
  - **Une option, non mise en œuvre** : un dépôt de bundles par image, où le job d'horodatage n'écrirait que la provenance du dernier PipelineRun. Cette construction n'existe pas dans la plateforme, et elle déplacerait le choix de la provenance dans le job. Elle n'est pas retenue (décision du 01/11/2026).
- **Image réelle inchangée.** **Résidus** : aucun dans Zot. ConfigMap `porte-rc` retirée. Jobs `porte-rc-*` dans l'espace `porte`, comme ceux des étapes précédentes, dont `porte-rc-sonde` des deux sondes Rego manuelles.

**Décision 3 : droit `update` de `poc-build`** (`mise run confiance:preuves -- decision3`, [`preuves-decision3.log`](resultats/preuves-decision3.log), conforme au deuxième passage ; accord du propriétaire du 01/11/2026 pour modifier Zot le temps de la mesure ; plan relu par l'advisor avant l'écriture).
- **Règle de Zot v2.1.22** (code lu : `manifestWriteAuthzChecks`, `pkg/api/authz.go`) : un PUT de manifeste sur un tag existant exige `update`, sur un tag neuf `create`.
- **Montage** :
  - configuration de `builds/**` scindée, générée par `jq` hors du dépôt : `poc-build` en `read` et `create`, `poc-ecriture` inchangé ;
  - Zot redémarré, avec les CronJobs `rattrapage` et `horodatage` suspendus et aucun job d'horodatage actif ;
  - configuration d'origine remise à la fin par un `trap`, même en cas d'échec, et vérifiée par son empreinte (`6caa4dba…`, identique à `stockage/zot.json` avant et après).
- **Témoin direct**, avec les identifiants de `poc-build` :
  - un tag neuf est créé ;
  - le déplacement du même tag est refusé (`DENIED`, 403 dans le journal de Zot) ;
  - `poc-ecriture` le déplace ;
  - après la remise de l'origine, `poc-build` le déplace de nouveau.
- **Mesure** : PipelineRun `preuve-decision3` du gabarit en service, sur une image à digest propre au passage (`builds/essai-decision3`, sans `.att` au départ).
  - **Le TaskRun signe en premier** : il crée `.sig` et `.att`, et passe à `signed=true`.
  - **Le PipelineRun doit réécrire `.att` : refusé.** Chaque tentative refait une signature Transit et un PUT `.att` refusé (403), puis il passe à `signed=failed`, `retries=3`.
  - **Une seule enveloppe** reste dans `.att`, celle du TaskRun. La provenance du PipelineRun, la seule dont la porte tire les tâches, n'est publiée nulle part. Lecture, non mesurée : la porte refuserait l'image à la release (image non jugée).
  - **Le contrôle exécutions/enveloppes** classe le PipelineRun en `SUJET_NON_SIGNE`, seule anomalie.
- **Nombre de tentatives non fixé** : 7 au premier passage, 8 au deuxième, au lieu des 5 que prévoit `MaxRetries = 3`. `HandleRetry` lit et incrémente `retries` sur l'objet du cache de l'informer, qui peut retarder sur l'API : c'est ma lecture du code de Chains v0.29.9, non mesurée. Le premier passage, contraire à la prédiction sur ce seul point (5 tentatives attendues), est archivé ([`preuves-decision3-premier-passage.log`](resultats/preuves-decision3-premier-passage.log)). Le second attend au moins 5 tentatives et 2 + N signatures pour N PUT refusés : 10 signatures pour 8 tentatives.
- **Conclusion** : le droit `update` est nécessaire à `poc-build` dans la configuration actuelle, où le TaskRun et le PipelineRun stockent chacun une attestation dans le même tag `.att`. Il est gardé : la configuration d'origine est en service. Le contrôle exécutions/enveloppes détecte une enveloppe retirée après coup, sans l'empêcher.
  - Lecture, non mesurée : une reconstruction au même digest aurait besoin de `update` même avec un seul écrivain, puisque le tag `.att` (et `.sig`) existerait déjà.
  - Une condition CEL de Zot (comme celle de `poc-images`) ne peut pas exiger qu'une réécriture garde les couches existantes. Code lu (`authz.go`, variable `req`) : méthode, action, dépôt, référence et son type, utilisateur, client, TLS, heure ; ni le corps de la requête ni le manifeste existant.
- **Image réelle inchangée**, comme la réserve C : les digests de la mesure lui sont propres. **Résidus** : dans Zot, `builds/essai-decision3` (pour chacun des deux passages : image mesurée avec `.sig` et `.att` d'une enveloppe, image y, tag témoin) ; un bundle d'horodatage par image mesurée dans `horodatage/bundles` (`e4cf45c9…`, `3f4daf22…`), écrit après la reprise du CronJob ; bundles `tekton/tasks/preuve-decision3` et `tekton/pipelines/preuve-decision3`. Exécutions de la mesure purgées ; à la fin, aucune anomalie.

**Bascule du gabarit en service** (`mise run confiance:preuves -- bascule`, [`preuves-bascule-troisieme-passage.log`](resultats/preuves-bascule-troisieme-passage.log), conforme au troisième passage, dont viennent les chiffres ci-dessous ; repassée conforme dans le rejeu d'un seul tenant, [`preuves-bascule.log`](resultats/preuves-bascule.log) ; décision du propriétaire du 01/11/2026 : basculer et mesurer de bout en bout ; plan relu par l'advisor avant l'écriture).
- **Gabarit** : [`politique/gabarit-sample-app.yaml`](politique/gabarit-sample-app.yaml), forme mesurée en J7 par `construction.sh` (`pr_j7`) : pipeline `sample-app` (bundle de `construction.sh taches`, épinglé par digest), workspace `sortie` en PVC, `runtimeClassName: kata` pour la seule tâche `construire`. Mêmes paramètres `commit` et `depot`, seuls exigés par le rattrapage, et même anti-rejeu. Le PipelineRun rendu est admis à blanc au nom de `el-forgejo` et du rattrapage, les deux comptes qui créent les PipelineRuns.
- **Où se place l'étape** : `politique.sh declencheurs` réapplique le gabarit d'essai de J6, et la pipeline `sample-app` n'existe qu'après J7. La bascule est donc une étape à part, branchée en dernier dans `rejeu.sh` (avant le contrôle des fuites) et rejouée avec toute la chaîne d'un seul tenant le 01/11/2026 (voir « Rejeu d'un seul tenant »). Les étapes qui supposent le gabarit d'essai refusent de tourner après elle, avec un KO explicite au lieu d'un faux résultat (garde `gabarit_essai` de `commun.sh`) :
  - J6 : `restreint`, `horodatage`, `rattrapage`, `porte`, `posture`, et `pr_gabarit` ;
  - le test 5 rejoué sous politique (`tekton.sh essais_webhook`) ;
  - J8 : tests 3 et 5 (commits propres au passage, absents de Forgejo : la vraie pipeline échouerait à `preparer`), test 7, `enveloppes` et `decision3` (par `pr_gabarit`).
  
  `politique.sh declencheurs` signale qu'il remplace le gabarit basculé. Dans `pr_j7`, le témoin sans Kata retire désormais le `taskRunSpecs` hérité du gabarit (`del`). La garde, lancée seule après la bascule, répond KO ([journal](resultats/preuves-bascule-garde.log)) ; aucune des étapes gardées n'a tourné depuis, et le retrait de `pr_j7` n'est pas exercé.
- **Mesure, sur la tête de `main` (`6391fd43`)**, par les deux chemins de création, l'un après l'autre. Le PipelineRun `sample-app-6391fd43…` est purgé avant chaque chemin, et le rattrapage est suspendu pendant les purges. Chaque chemin, deux constructions en tout :
  - **chemin 1, livraison de Forgejo** (`POST hooks/<id>/tests`, HTTP 204) : une création par `el-forgejo` dans l'audit de l'API, label de l'EventListener ;
  - **chemin 2, rattrapage** : CronJob repris sans livraison, une création par le compte `rattrapage`, une seule ligne `CREE` dans les journaux des passages ;
  - pour chacun : pipeline `sample-app`, Trusted Resources vérifie les trois tâches, toutes trois dans la liste revue. Pod `construire` sous Kata sur `sc-build`. Résultats `builds/sample-app` et **`3a7ca1b1`**. **Spec identique à celle de `j7-sample-app`** (bundle masqué, ici le même), donc d'un chemin à l'autre ;
  - Chains signe les trois TaskRuns et le PipelineRun. Chaque enveloppe a son bundle horodaté, aucun doublon ni orphelin ;
  - **porte de release**, source attendue `workspace/sample-app@6391fd43` : admise, aucune violation, seul l'avertissement `trusted_task.tagged` ; contrôle 9 ok. La provenance jugée est celle du PipelineRun que le chemin vient de créer.
- **Limite du contrôle des passages du rattrapage** : les journaux sont lus après la construction, l'horodatage et la porte, soit environ 2 min plus tard. Le CronJob ne garde que 3 jobs réussis (`successfulJobsHistoryLimit: 3`), et passe chaque minute : dans un rejeu plus lent, le job créateur peut avoir disparu, d'où un faux KO. La création par le compte `rattrapage` est aussi prouvée par l'audit de l'API et par le label.
- **Rejeu** de la livraison de Forgejo : refusé à la création (`already exists`, avec l'eventID), même UID.
- **Contrôle exécutions/enveloppes** : aucune anomalie au départ ni à la fin. Image réelle : 8 → 12 enveloppes, deux par construction (TaskRun `publier` et PipelineRun).
- **Posture** (tekton-lint) du gabarit, de la pipeline et de ses trois tâches, lues dans leurs bundles de Zot : aucun signalement. L'étape `posture` de J6 ne lit qu'une tâche (`.spec.tasks[0]`) : elle garde le gabarit d'essai.
- **Constat** : à chaque construction, `poc-images` écrit une fois le manifeste de `3a7ca1b1` (201 dans l'audit de Zot), bien qu'il existe déjà. Non jugé, faute d'avoir lu `oras cp`.
- **Deux passages ratés, archivés**, tous deux à cause de mon script, sans écart sur la plateforme :
  - [premier](resultats/preuves-bascule-premier-passage.log) : comparaison mal découpée (`cut -f3-` gardait le « : »), arrêtée au chemin 1 sur une valeur pourtant conforme ;
  - [deuxième](resultats/preuves-bascule-deuxieme-passage.log) : chemin 1 conforme ; au chemin 2, le contrôle lisait un seul passage du rattrapage. À la reprise, le contrôleur des CronJobs lance aussitôt le passage manqué pendant la suspension, puis celui de la minute, 11 s plus tard. Le premier a créé le PipelineRun (label `rattrapage`), le second l'a trouvé `PRESENT`. Le troisième passage lit tous les passages depuis la reprise.
- **Conséquences** :
  - le webhook et le rattrapage construisent désormais pour de vrai tout commit de `main`. Lecture, non mesurée : un commit qui change les sources donnerait une image d'un autre digest dans `builds/sample-app`. La pipeline épingle par digest la fermeture Hermeto, `web/dist` et l'image de build, si bien qu'un commit qui change les dépendances Go ou le front serait construit avec des entrées périmées : échec, ou image qui ne correspond plus à ses sources ;
  - `publier-essai` reste dans la liste revue, requalifiée « tâche d'essai » : c'est le véhicule des étapes de J6 et des cas de la porte.
- **Résidus** : dans le cluster, le PipelineRun `sample-app-6391fd43…` du rattrapage (troisième passage) et ses TaskRuns, gardés comme exécution en service. Les PipelineRuns des passages précédents, et celui de la pipeline d'essai du 30/10/2026, sont purgés : leurs enveloppes restent dans les tags `.att`, sans exécution présente. Dans Zot : 10 enveloppes de plus sur `builds/sample-app@3a7ca1b1` (cinq constructions sur trois passages, la dernière du deuxième passage terminée sans mesure) et leurs bundles d'horodatage. Jobs `porte-ba-*` dans l'espace `porte`.

**Rejeu d'un seul tenant** (01/11/2026, `mise run confiance:rejeu -- j1-j8`, [`rejeu-j1-j8.log`](resultats/rejeu-j1-j8.log), [`fuites-j1-j8.log`](resultats/fuites-j1-j8.log) ; accord du propriétaire, VM détruites et k3s, Cilium et Kata réinstallés). Toute la chaîne depuis zéro, sous Cilium, sans reprise ni point d'arrêt :
- **Résultat** : 3 587 s, code 0, 570 contrôles OK, aucun KO ; aucun des secrets dans les journaux des trois VM. Les journaux de chaque étape ont été réécrits par ce rejeu (voir « Journaux réécrits par le rejeu d'un seul tenant »).
- **Durées** : démontage 3 s, VM 16 s, k3s 80 s, Cilium 7 s, J2 78 s, J3 129 s, J4 177 s, J5 164 s, J6 664 s, test 5 37 s, suite de J6 818 s, J7 119 s, admission 29 s, BuildKit 183 s, voie D 83 s, voie A 52 s, sans réseau 135 s, construction 184 s, réseau 377 s, bascule 250 s, fuites 2 s.
- **Écarts et constats** : les quatre ÉCART de J5 sont ceux de l'erreur interne de Kyverno sur un jeton avec `tsaCertChain` (« écart de libellé », déjà consignés) ; les CONSTAT sont ceux des rejeux précédents (J5, J7 et rejeu sous Cilium), plus les écritures de `poc-images` relevées par la bascule. Un seul n'était pas consigné dans ce texte : le compte `helm-cilium` à `cluster-admin`, présent dans les journaux depuis le rejeu sous Cilium (voir « Mesure de Cilium », limites), supprimé depuis par l'option (b) (voir « Rejeu de l'option (b) »).
- **Bascule** : conforme, comme au troisième passage, sur un cluster neuf : par la livraison de Forgejo puis par le rattrapage, une création chacun, construction sous Kata, image `3a7ca1b1`, spec identique à celle de `j7-sample-app`, Chains signe, horodatage complet, porte `true||ok` sur la nouvelle provenance ; rejeu refusé (already exists, même UID) ; aucune anomalie exécutions/enveloppes (2 → 6 enveloppes sur l'image) ; posture sans signalement.
- **Limites** : un seul passage ; la durée n'est pas comparable au rejeu sous Cilium en cinq morceaux, dont trois étapes avaient été rejouées à la main.

**Journaux réécrits par le rejeu d'un seul tenant** (01/11/2026) : les journaux des étapes de J1 à J8 rejouées (`k3s`, `cilium-verifier`, `stockage-*`, `openbao-*`, `tekton-*`, `tsa-*`, `politique-*`, `kata-*`, `buildkit-*`, `voie-d-*`, `construction-*`, `preuves-bascule`, `chains-cle-publique.pem`, `tsa-chaine.pem`) montrent désormais ce rejeu, sur un cluster neuf : mêmes contrôles et mêmes décisions, mais UID, horodatages, clés de Chains et du TSA, compteurs d'enveloppes et de bundles nouveaux (parité C-2 : décisions et motifs identiques sur les 25 cas, seuls les temps changent). Les versions auxquelles renvoient les chiffres des sections écrites avant ce rejeu restent dans le commit `d00341f`. Celles que des blocs récents citent avec des valeurs que le rejeu a changées sont archivées : [`preuves-bascule-troisieme-passage.log`](resultats/preuves-bascule-troisieme-passage.log), [`kata-reseau-cilium-apres-redemarrage.log`](resultats/kata-reseau-cilium-apres-redemarrage.log) et [`cilium-verifier-cinq-morceaux.log`](resultats/cilium-verifier-cinq-morceaux.log). Les résidus décrits dans les blocs de J8 (PipelineRuns gardés, Jobs `porte-*`, enveloppes en plus, dépôts d'essai) appartiennent au cluster détruit par ce rejeu.

**Rejeu de l'option (b)** (01/11/2026, `mise run confiance:rejeu -- option-b`, [`rejeu-option-b.log`](resultats/rejeu-option-b.log), [`fuites-option-b.log`](resultats/fuites-option-b.log) ; décision et accord du propriétaire : contrôleur Helm de k3s désactivé, Cilium installé depuis l'hôte par Helm v4.3.1, rejeu complet). Toute la chaîne depuis zéro, d'un seul tenant :
- **Résultat** : 3 574 s, code 0, 594 contrôles OK, aucun KO ; aucun des secrets dans les journaux des trois VM.
- **Durées** : démontage 2 s, VM 23 s, k3s 90 s (installation de Cilium comprise), Cilium 4 s, J2 78 s, J3 127 s, J4 180 s, J5 166 s, J6 633 s, test 5 39 s, suite de J6 815 s, J7 116 s, admission 30 s, BuildKit 171 s, voie D 81 s, voie A 52 s, sans réseau 135 s, construction 185 s, réseau 377 s, bascule 263 s, `helm_cilium` 5 s, fuites 2 s.
- **Installation de Cilium** ([`cilium-installer.log`](resultats/cilium-installer.log), [`cilium-verifier.log`](resultats/cilium-verifier.log), [`k3s.log`](resultats/k3s.log)) : API du server prête (`/readyz`), kubeconfig, `helm upgrade --install` de l'archive du chart revérifiée contre son digest épinglé, release `cilium-1.20.4` `deployed` ; les trois nœuds prêts ensuite. `verifier` : CRD `helmcharts.helm.cattle.io` absente, aucun compte ni liaison `helm-*`, plus les contrôles du 30/10/2026.
- **Compte `helm-cilium`** ([`preuves-helm_cilium.log`](resultats/preuves-helm_cilium.log), étape réécrite pour l'option (b), prédiction écrite avant) : aucune liaison vers `cluster-admin` dont un sujet est un compte de service (seul `system:masters`, un groupe) ; le même filtre trouve `helm-kube-system-cilium` dans la liaison relevée sous le HelmChart ([`helm-kube-system-cilium.json`](resultats/helm-kube-system-cilium.json), témoin). Un pod portant `helm-cilium` dans `kube-system` est refusé au nom des 9 comptes qui peuvent y créer des pods (« serviceaccount "helm-cilium" not found ») ; témoin : le même pod avec le compte `default`, admis. Les 9 comptes et la source de leurs droits sont inchangés : les contrôleurs de Tekton et de Chains créent toujours des pods dans `kube-system`, avec les comptes qui y existent. Version de ce passage archivée ([`preuves-helm_cilium-rejeu-option-b.log`](resultats/preuves-helm_cilium-rejeu-option-b.log)) avant l'ajout ci-dessous.
- **Le chemin vers `cluster-admin` reste ouvert sans `helm-cilium`** (ajouté après le rejeu, sur relecture de l'advisor ; relevé à la main puis versé dans l'étape, prédiction donc non aveugle ; [`preuves-helm_cilium.log`](resultats/preuves-helm_cilium.log), section « pouvoirs des comptes de kube-system ») : aucun compte de `kube-system` n'a `'*' '*'`, mais `clusterrole-aggregation-controller` (compte d'un contrôleur de `kube-controller-manager`) a `escalate`, `update` et `patch` sur les ClusterRoles : il peut élargir sa propre ClusterRole jusqu'à tout. Un pod de `kube-system` portant ce compte est admis, en dry-run serveur, au nom des contrôleurs de Tekton et de Chains. Une compromission de l'un d'eux donne donc toujours `cluster-admin`, par ce compte au lieu de `helm-cilium` ; non essayé pour de vrai. Autres pouvoirs relevés : `generic-garbage-collector` lit, modifie et supprime tout objet (règle `*` de sa ClusterRole, lue), dont les Secrets ; `service-account-controller` crée des comptes de service dans `kube-system`, pas de jetons. Correction du 02/11/2026 : la ligne « crée des jetons » venait de `can-i create serviceaccounts/token`, que kubectl lit comme « le compte nommé token » ; avec `--subresource=token`, la réponse est `no`. C'est le droit amont des deux contrôleurs à créer des pods dans tout le cluster qui ouvre ce chemin, pas un compte en particulier. **Fermé depuis par la règle `tekton-controleurs-builds`** (voir « Contrôleurs de Tekton et de Chains bornés à builds »).
- **Écarts et constats** : les quatre ÉCART de J5 et les CONSTAT sont ceux du rejeu d'un seul tenant, moins deux : les CONSTAT « liste différente de la prédiction » de `politique.sh droits` et de `kata.sh essais` ont disparu. Les deux inventaires examinent 75 comptes de service et retrouvent leur prédiction ([`politique-droits.log`](resultats/politique-droits.log), [`kata-essais.log`](resultats/kata-essais.log)). Parité C-2 : décisions et motifs identiques sur les 25 cas (colonnes comparées au commit `1c4798d`), seuls les temps changent.
- **Bascule** : conforme, comme au rejeu d'un seul tenant (image `3a7ca1b1`, porte `true||ok` par les deux chemins, 2 → 6 enveloppes). Nouveau bundle de la pipeline (`889edf73`, signé à nouveau). Une ligne « pod null » de plus dans la liste des pods : l'assistant d'affinité de Tekton (StatefulSet créé par le contrôleur des StatefulSets à 19:05:35 et 19:07:48 d'après l'audit de l'API), qui porte les labels du PipelineRun sans label de tâche (`getStatefulSetLabels`, `pkg/reconciler/pipelinerun/affinity_assistant.go` de Pipelines v1.15.5), encore présent au relevé, absent des relevés précédents. Sans effet sur les contrôles.
- **Premier passage raté, archivé** ([`rejeu-option-b-premier-passage.log`](resultats/rejeu-option-b-premier-passage.log)), par mon script : arrêté dans `k3s.sh`, au contrôle de la release ; Helm 4 n'expose plus la version du chart dans `helm status -o json`. L'installation avait réussi (release `deployed`, agent et opérateur prêts). Statut et version lus depuis par `helm list`.
- **Limites** :
  - `cilium.sh installer` a duré 24 s ([`chrono.tsv`](resultats/chrono.tsv), « J7 installer » 18:11:01Z → 18:11:25Z ; `LAST DEPLOYED` est l'heure de création de la release, pas celle du retour) : Helm a vraisemblablement attendu les ressources (`--wait=watcher`), sans que ce soit isolé. `k3s.sh` (nœud prêt) et `cilium.sh verifier` attendent de toute façon les agents.
  - Non rejoué : `cilium.sh appliquer` (mise à jour par Helm d'une release existante), ni un redémarrage des VM sous l'option (b).
  - Un seul passage.

**Journaux réécrits par le rejeu de l'option (b)** (01/11/2026) : les mêmes journaux que ceux du rejeu d'un seul tenant, plus `cilium-installer` et `preuves-helm_cilium`, montrent désormais ce rejeu : UID, horodatages, clés de Chains et du TSA, bundle de la pipeline nouveaux, décisions identiques. Les versions d'avant restent dans le commit `1c4798d` (le commit `45a9f87` contient déjà `k3s.log` et `cilium-installer.log` du passage raté). La mesure de `helm-cilium` sous le HelmChart de k3s, que citent les blocs de la section « Mesure de Cilium », est archivée : [`preuves-helm_cilium-helmchart.log`](resultats/preuves-helm_cilium-helmchart.log). Les blocs qui citaient 76 comptes et `helm-cilium` dans `politique-droits.log` et `kata-essais.log` sont mis à jour ci-dessous ; leurs anciennes valeurs sont au commit `1c4798d`.

**Contrôleurs de Tekton et de Chains bornés à builds** (décision du propriétaire du 01/11/2026 : règle d'admission plutôt que RBAC restreint ou limite écrite ; mesure les 01 et 02/11/2026). Règle : [`tekton/controleurs-builds.yaml`](tekton/controleurs-builds.yaml), une ValidatingAdmissionPolicy native, posée par `tekton.sh installer` (J4) juste après Chains. Mesure : `preuves.sh controleurs` ([`preuves-controleurs.log`](resultats/preuves-controleurs.log)).
- **Ce que fait la règle** : pour les deux comptes `tekton-pipelines-controller` et `tekton-chains-controller` (`matchConditions` sur l'utilisateur), CREATE, UPDATE et DELETE de pods (sous-ressources comprises), de PVC et de StatefulSets refusés hors de `builds` ; `failurePolicy: Fail`, liaison en `Deny`.
- **Pourquoi `builds` seul** : l'audit de l'API sur toute la vie du cluster de l'option (b) ([`controleurs-audit-avant-regle.log`](resultats/controleurs-audit-avant-regle.log)) ne montre aucune écriture des deux contrôleurs hors de `builds` ; Chains n'y crée aucun pod (événements et patchs de TaskRuns et PipelineRuns seulement).
- **Pourquoi pas Kyverno** : Kyverno exclut `kube-system` (`resourceFilters` de sa ConfigMap, `namespaceSelector` de ses webhooks), lu sur le cluster.
- **Pourquoi les StatefulSets et les UPDATE** : les deux contrôleurs peuvent créer des StatefulSets ; `statefulset-controller` créerait alors le pod à leur place, et une règle sur l'utilisateur ne le verrait pas. L'image d'un conteneur de pod est modifiable : changer celle de `local-path-provisioner` (qui crée des pods dans `kube-system`) rouvrait le chemin.
- **Rejeu complet** (01/11/2026, libellé `controleurs`), en deux parties : J1 à la voie A de J7 ([`rejeu-controleurs-partie-1.log`](resultats/rejeu-controleurs-partie-1.log), 447 OK, aucun KO), puis reprise à « sans réseau » (`DEPUIS`, même cluster, [`rejeu-controleurs.log`](resultats/rejeu-controleurs.log)) jusqu'à `helm_cilium` sans KO. Durées : démontage 2 s, VM 17 s, k3s 86 s, Cilium 5 s, J2 51 s, J3 132 s, J4 144 s, J5 165 s, J6 622 s, test 5 37 s, suite de J6 817 s, J7 117 s, admission 30 s, BuildKit 173 s, voie D 84 s, voie A 57 s, sans réseau 136 s, construction 187 s, réseau 377 s, bascule 299 s, `helm_cilium` 20 s. ÉCART et CONSTAT : ceux du rejeu de l'option (b), seule la valeur de la signature de la pipeline change. Toute la chaîne, dont la bascule par les deux chemins, passe avec la règle : 30 pods créés dans `builds` par le contrôleur de Pipelines depuis sa pose, aucun refus de la règle dans `builds` (audit).
- **`helm_cilium`** ([`preuves-helm_cilium.log`](resultats/preuves-helm_cilium.log), prédiction ajoutée et datée avant le passage) : pod portant `clusterrole-aggregation-controller` refusé par la règle au nom des deux contrôleurs, admis au nom de l'administrateur (témoin) ; pod à `helm-cilium` toujours refusé comme introuvable, témoin `default` refusé par la règle pour les deux contrôleurs, admis pour les 7 autres comptes. Version d'avant la règle archivée ([`preuves-helm_cilium-avant-regle.log`](resultats/preuves-helm_cilium-avant-regle.log)).
- **`controleurs`** (31 OK, prédiction écrite avant) : au nom de chacun des deux contrôleurs, essais **réels** refusés par la règle, aucun objet créé ni modifié : pod de `kube-system` portant `clusterrole-aggregation-controller`, StatefulSet et PVC de `kube-system`, annotation du pod `local-path-provisioner`, changement de son image (dry-run serveur), annotation du StatefulSet `openbao`, pod de `tekton-chains` portant `tekton-chains-controller`. Témoins : même pod et même StatefulSet admis au nom de l'administrateur ; pod `default` admis au nom des 7 autres créateurs de pods de `kube-system` ; les deux contrôleurs ne peuvent ni créer, ni modifier, ni supprimer la règle ou sa liaison (`can-i`). Refus tracés dans l'audit de l'API, au nom du compte usurpé (`impersonatedUser`).
- **Passages ratés, archivés**, tous par mon script ou l'environnement :
  - [`rejeu-controleurs-interrompu.log`](resultats/rejeu-controleurs-interrompu.log) : premier rejeu tué (SIGTERM) pendant l'étape `porte` de la suite de J6, à la fin d'une session, sans KO jusque-là ;
  - [`buildkit-sans_reseau-exec-bloque.log`](resultats/buildkit-sans_reseau-exec-bloque.log) : le `kubectl exec -i` qui livre l'image de build (layout OCI, 76 Mo) au pod Kata `j7-bk-sans-reseau` n'est jamais revenu (55 min, pod terminé à la fin de son `sleep 1200`) ; tué à la main, l'étape a fini en KO (empreinte vide). Vu une seule fois sur tous les rejeux, non expliqué ; sans lien avec la règle (exec de l'administrateur, opération CONNECT non visée). Reprise de l'étape sur le même cluster : conforme (136 s) ;
  - [`preuves-controleurs-premier-passage.log`](resultats/preuves-controleurs-premier-passage.log) : StatefulSet d'essai refusé par la validation de l'API (`restartPolicy: Never`, repris du pod) avant l'admission, 4 KO ; gabarit corrigé ;
  - [`preuves-controleurs-deuxieme-passage.log`](resultats/preuves-controleurs-deuxieme-passage.log) : conforme, mais la colonne « utilisateur » des refus de l'audit montrait l'administrateur (usurpation par `--as`) ; lue depuis dans `impersonatedUser`.
  - `controleurs` et `fuites` ont donc été relancés hors du rejeu, sur le même cluster ([`fuites-controleurs.log`](resultats/fuites-controleurs.log) : aucun secret dans les journaux des trois VM).
- **Ce qui reste ouvert** : la lecture. Les deux contrôleurs ont `get`, `list` et `watch` sur les Secrets de tout le cluster (`tenant-access`), et une lecture ne passe pas par l'admission. Liste relevée dans `preuves-controleurs.log` : entre autres `cilium-ca`, `k3s-serving` et `hubble-server-certs` (`kube-system`), les paires TLS de Kyverno, `openbao-tls`, `zot-horodatage`, `forgejo-webhook`, `zot-chains`. Décision du propriétaire du 01/11/2026 : borner leur lecture à `builds` (drapeau amont `--namespace`, RoleBindings) et lire `zot-horodatage` directement dans OpenBao, avec un nouveau rejeu ; **fait le 02/11/2026**, voir le bloc suivant. La règle reste une seconde barrière.
- **Journaux réécrits** : ceux du rejeu de l'option (b), plus `preuves-controleurs` ; versions d'avant au commit `c2e77b5`.
- **Constat** : `can-i` avec `ressource/sous-ressource` lit un nom d'objet, pas une sous-ressource ; corrigé dans `helm_cilium` (`--subresource`).

**Lecture des Secrets des contrôleurs bornée à builds, identifiants Zot de l'horodatage dans OpenBao** (décisions du propriétaire du 01/11/2026, « les 2 » ; mesure du 02/11/2026). Code du rejeu au commit `74df3d0` ; correction de la boucle du recensement, relance de `controleurs` et de `fuites` et journaux au commit `5bd311b` ; journal du rejeu : [`rejeu-bornage.log`](resultats/rejeu-bornage.log).
- **Contrôleurs** : les ClusterRoleBindings `tekton-pipelines-controller-tenant-access` et `tekton-chains-controller-tenant-access` des `release.yaml` sont retirées du rendu (`$patch: delete`) et supprimées du cluster par `tekton.sh installer` (l'apply côté serveur n'élague pas) ; des RoleBindings vers les mêmes ClusterRoles les remplacent dans `builds` ([`tekton/pipeline/lecture-builds.yaml`](tekton/pipeline/lecture-builds.yaml), [`tekton/chains/lecture-builds.yaml`](tekton/chains/lecture-builds.yaml)). Chains, qui lisait sa configuration par la liaison retirée, reçoit un Role de lecture des ConfigMaps de `tekton-chains`. Drapeaux : `-namespace=builds` pour Pipelines (ses informers, Secrets compris, ne voient plus que `builds`) ; `--namespace=builds` pour Chains, qui, lu dans le code (v0.29.9, `NewNamespacesScopedController`), ne filtre que la réconciliation et pas les informers : pour lui, seuls les droits bornent les lectures. Lectures de Secrets de ces deux comptes journalisées dans l'audit de l'API ([`k3s/audit-policy.yaml`](k3s/audit-policy.yaml)).
- **Horodatage** : identifiants Zot du compte `poc-horodatage` écrits par `tsa.sh horodater` dans OpenBao (KV v1 `kv/horodatage/zot`, valeur dans le corps du script, jamais en argument), lus au démarrage du job de J5 et du CronJob de J6 par un conteneur d'initialisation : connexion JWT (rôle `horodatage`, `bound_subject` du compte `horodatage:horodatage`, jeton de service d'une minute sans politique par défaut, [`tsa/horodatage-zot.hcl`](tsa/horodatage-zot.hcl)), lecture dans un volume en mémoire, révocation du jeton. Le jeton projeté d'audience `openbao` n'est monté que dans ce conteneur ; aucun jeton de l'API. NetworkPolicies ouvertes entre `horodatage` et OpenBao (8200). Plus aucun Secret `zot-horodatage`.
- **Essais avant le rejeu**, sur le cluster de J8, archivés : [`tekton-installer-essai-bornage.log`](resultats/tekton-installer-essai-bornage.log), [`construction-essai-bornage.log`](resultats/construction-essai-bornage.log) (pipeline signé et provenance vérifiée sous les nouveaux droits), [`preuves-helm_cilium-essai-bornage.log`](resultats/preuves-helm_cilium-essai-bornage.log), [`preuves-controleurs-essai-bornage.log`](resultats/preuves-controleurs-essai-bornage.log) (arrêté au relevé de l'audit, règle d'audit pas encore active), [`tsa-horodater-essai-openbao.log`](resultats/tsa-horodater-essai-openbao.log). Deux constats de ces essais, sans effet sur le rejeu :
  - relancer `tekton.sh installer` sur un cluster de J6 ou plus remet les drapeaux de Pipelines aux valeurs amont (`set-security-context=false`, `trusted-resources-verification-no-match-policy=ignore`, résolveurs) : construction refusée par Pod Security ([`construction-essai-bornage-drapeaux-remis.log`](resultats/construction-essai-bornage-drapeaux-remis.log)), conforme après rétablissement à la main ; le rejeu installe dans l'ordre ;
  - le contrôle « un bundle par enveloppe » de J5 est faux sur un cluster de J8 (bundles de J6 et J7) ; il a arrêté `tsa.sh horodater` avant ses témoins, lancés à part. Sur le cluster neuf du rejeu, il passe.
  - L'étape J4 `signature` est refusée sur ce cluster par les politiques de J6 (spec en ligne interdite), attendu ([`tekton-signature-essai-cluster-j8.log`](resultats/tekton-signature-essai-cluster-j8.log)).
- **Rejeu complet** (02/11/2026, libellé `bornage`, démarré à 00:03:44 UTC) : 3 507 s de J1 à `helm_cilium`, aucun KO de mesure ; ÉCART et CONSTAT identiques à ceux du rejeu de l'option (b) (hachés et dates neutralisés). Durées : démontage 3 s, VM 15 s, k3s 84 s, Cilium 7 s, J2 55 s, J3 125 s, J4 144 s, J5 166 s, J6 623 s, test 5 38 s, suite de J6 817 s, J7 116 s, admission 29 s, BuildKit 174 s, voie D 83 s, voie A 52 s, sans réseau 134 s, construction 179 s, réseau 377 s, bascule 266 s, `helm_cilium` 20 s. L'étape `controleurs` a fini en erreur sans KO de mesure : une boucle de mon script (`[ ] && echo` en dernière commande, sous `set -e` et `pipefail`) ; passage archivé ([`preuves-controleurs-bornage-premier-passage.log`](resultats/preuves-controleurs-bornage-premier-passage.log)), boucle corrigée, `controleurs` puis `fuites` relancés hors du rejeu sur le même cluster ([`fuites-bornage.log`](resultats/fuites-bornage.log) : aucun secret dans les journaux des trois VM).
- **`controleurs`** ([`preuves-controleurs.log`](resultats/preuves-controleurs.log), 62 OK, prédiction réécrite et datée avant le rejeu) :
  - liaisons de tout le cluster introuvables, RoleBindings dans `builds`, drapeaux présents ; `can-i list secrets` : `no` dans tout le cluster et dans `kube-system`, `yes` dans `builds` ; `create pods` : `no` dans `kube-system` ;
  - au nom des deux contrôleurs, essais réels refusés **par les droits** (avant l'admission), rien de créé ni de modifié : les mêmes essais que sous la règle seule, plus la lecture de `k3s-serving` (`kube-system`), la liste des Secrets d'`openbao` et la lecture de `zot-chains` par Chains dans son propre namespace (le Secret est monté par le kubelet, Chains ne le lit pas par l'API) ;
  - **règle en seconde barrière** : dans un espace d'essai où une liaison temporaire rend aux deux contrôleurs leurs droits de locataire (`can-i create pods` : `yes`), pod refusé par la règle au nom de chacun, admis au nom de l'administrateur ; espace et liaisons supprimés, `can-i` revenu à `no` ;
  - audit de l'API depuis l'installation de k3s : lectures de Secrets des deux comptes toutes dans `builds`, aucune refusée (informer de Pipelines en `watch`, `get` de Chains par k8schain) ; 30 pods créés dans `builds` par le contrôleur de Pipelines sous la règle, aucun refus de la règle dans `builds` ; journaux des deux contrôleurs sans refus des droits, aucun redémarrage ;
  - témoins : pod `default` de `kube-system` admis au nom des 7 comptes qui peuvent y créer des pods (les deux contrôleurs n'y sont plus).
- **`helm_cilium`** ([`preuves-helm_cilium.log`](resultats/preuves-helm_cilium.log), prédiction ajoutée et datée) : 7 créateurs de pods dans `kube-system` au lieu de 9 ; pod portant `clusterrole-aggregation-controller` refusé par les droits au nom des deux contrôleurs, admis au nom de l'administrateur.
- **Horodatage** ([`tsa-horodater.log`](resultats/tsa-horodater.log), [`politique-horodatage.log`](resultats/politique-horodatage.log)) : jobs de J5 et passages du CronJob de J6 conformes, identifiants lus dans OpenBao à chaque pod puis jeton révoqué ; conteneur `horodater` sans jeton ; jeton du rôle `horodatage` limité à la politique `horodatage-zot` : lecture de ses identifiants acceptée, clé Transit `tsa`, écriture et autre chemin refusés (403), relecture après révocation refusée ; rôle refusé à `horodatage:default`, au TSA et à Chains (`invalid subject`) ; jeton projeté d'audience `openbao` refusé par l'API de Kubernetes (401) ; audit d'OpenBao : connexions, lectures et révocations du rôle.
- **Lisent encore les Secrets de `kube-system`** (recensement des 75 comptes de service, information) : `generic-garbage-collector`, `namespace-controller`, `resourcequota-controller` et `cilium-operator` (tout le cluster), `token-cleaner` (`kube-system` seul), `tekton-pipelines-resolvers` et `tekton-triggers-core-interceptors` (tout le cluster, droits des `release.yaml` amont, non bornés). Depuis, les résolveurs sont bornés à `builds` (voir « Résolveurs bornés à builds, intercepteurs mesurés »). Ce qu'ils peuvent lire ([`lecteurs-secrets.log`](resultats/lecteurs-secrets.log)) : aucun jeton de compte de service stocké en Secret (0 de type `kubernetes.io/service-account-token`), donc pas d'identité de l'API à reprendre directement ; mais, pour la chaîne, `zot-chains` (compte `poc-build`, écriture dans `builds/**` : `.sig` et `.att`), `zot-images` (`builds`, poussée de `sample-app`), `forgejo-webhook` (secret HMAC du webhook), `openbao-tls`, `signing-secrets` de Chains, les certificats de Cilium, de k3s, de Kyverno et des webhooks de Tekton. `zot-images` est aussi lisible par les deux contrôleurs, puisqu'il est dans `builds`.
- **Journaux réécrits** par ce rejeu : versions d'avant au commit `faa2b5a`.

**Tests négatifs et mesures de J8 rejoués sous la configuration finale** (décision du propriétaire du 02/11/2026 : rejouer avant la bascule pour clore J8). Les tests 1 à 8 dataient du 30/10 au 01/11, avant l'option (b), la règle d'admission et le bornage ; la bascule les refuse ensuite (garde `gabarit_essai` ; le test 8 attend 2 enveloppes sur l'image réelle). Premier essai sur le cluster du rejeu `bornage`, après la bascule : tests 1, 2, 4 et 6 conformes, 7 et 8 non rejouables (passages archivés : [`preuves-test7-cluster-bornage.log`](resultats/preuves-test7-cluster-bornage.log), [`preuves-test8-cluster-bornage.log`](resultats/preuves-test8-cluster-bornage.log)). Puis `rejeu.sh` rejoue toute la séquence de J8, dans l'ordre du premier passage, avant la bascule (`test2 test4 test5 test3 test1 test6 reglec test7 attseule test8 enveloppes reserve_c decision3`).
- **Rejeu `cloture`** (02/11/2026, démarré à 09:04:00 UTC) : J1 à J7 sans KO ([`rejeu-cloture-partie-1.log`](resultats/rejeu-cloture-partie-1.log)), tests et mesures de J8 de 09:59:44 à 10:27:33 UTC. **Tests 1 à 8 sans KO ni ÉCART** (test 2 : 11 OK, test 4 : 13, test 5 : 13, test 3 : 22, test 1 : 13, test 6 : 32, test 7 : 20, test 8 : 24) ; `reglec`, `attseule` et `enveloppes` conformes ; mêmes contrôles, mêmes verdicts et mêmes CONSTAT qu'au premier passage, seuls les identifiants changent.
- **`reserve_c` non rejouable** : l'étape lit les dépôts d'essai créés par les passages du test 8 du 01/11, dont les noms sont écrits en dur (`copie-20261101t120333z`…) ; dans le rejeu, ils sont vides (11 KO, « retenue : - »). Passage archivé ([`preuves-reserve_c-rejeu-cloture.log`](resultats/preuves-reserve_c-rejeu-cloture.log)) ; la mesure du 01/11, qui fonde la décision C, reste le journal en vigueur. Sur la configuration réelle, le même constat revient : Kyverno refuse l'image réelle que ec admet. **Retiré de `rejeu.sh` le 02/11/2026** (accord du propriétaire, sur l'avis de l'advisor) : il arrêtait `decision3` et toute la suite, ce qui a obligé les rejeux `cloture` et `resolveurs` à une reprise à la main. Le saut est écrit dans le journal du rejeu. `etape_reserve_c` reste dans `preuves.sh`, car c'est la source de la mesure du 01/11. **Vérifié par le rejeu `enchainement`** (02/11/2026, voir plus bas) : `decision3` lancé directement après `enveloppes`, dans le même appel de `preuves.sh`, donne ses 15 OK.
- **Fin du rejeu sur le même cluster** : `decision3` relancé à la main (15 OK, configuration d'origine de Zot remise), puis reprise à la bascule (`DEPUIS`, [`rejeu-cloture.log`](resultats/rejeu-cloture.log), 297 s) : bascule 44 OK, `helm_cilium` 21, `controleurs` 62, aucun secret dans les journaux des trois VM ([`fuites-cloture.log`](resultats/fuites-cloture.log)). ÉCART et CONSTAT de J1 à J7 identiques à ceux du rejeu `bornage`. Fin à 10:36:31 UTC.
- **Constat du test 2** : le TaskRun en ligne de l'administrateur est refusé tantôt par Kyverno, tantôt d'abord par le webhook de Tekton (ordre de réponse des webhooks) ; les deux refusent.
- **Journaux réécrits** : versions d'avant au commit `e7040c3`.

**Contrôle de fin de J8 : atteint** (clôture accordée par le propriétaire le 02/11/2026). 8/8 tests négatifs refusés avec trace, rejoués sous la configuration finale (rejeu `cloture`, voir plus haut) ; notes C de l'ADR 0000 définitives (74 / 64 : C-4 = 0 pour les deux, lecture du propriétaire du 02/11/2026, auparavant 83 / 70 ; décision C du 01/11/2026 inchangée ; C-5 relevé de nouveau, [`sante-c5.log`](../../benchmarks/kyverno-seul/resultats/sante-c5.log)). Reste au propriétaire le plan de sortie proposé (réécriture en CEL si Conforma devait être abandonné). Limites résiduelles consignées dans l'ADR 0000 : six lecteurs des Secrets de tout le cluster (cinq depuis, voir la section suivante), seccomp absent dans l'invité Kata et `enable_annotations`, BuildKit en root dans un pod Kata privilégié, enveloppes `dsse` perdues détectées mais pas empêchées et droit `update` de Chains, drapeaux remis par `tekton.sh installer` sur un cluster de J6 ou plus, `kubectl exec` bloqué une fois.

### Résolveurs bornés à builds, intercepteurs mesurés (02/11/2026, après la clôture)

Décision du propriétaire du 02/11/2026 : borner les deux lecteurs des Secrets de tout le cluster qui relèvent de la plateforme. Mesuré sur le cluster de J8, puis **rejoué sur une installation neuve** (rejeu `resolveurs`, voir le dernier point).

- **Lecture du code avant la mesure.**
  - Résolveurs (Pipelines v1.15.5) : lectures `Get` une par une, sans informer de Secrets. Elles se font dans l'espace de la requête : `bundles` passe par k8schain, qui lit le compte de service puis ses Secrets de tirage. `git` lit dans son propre espace, où le Role amont reste. Seul `bundles` est activé.
  - Intercepteurs (Triggers v0.37.2) : informer de Secrets de knative sans portée d'espace de noms (`cmd/interceptors/main.go`, `injection.EnableInjectionOrDie` sans `WithNamespaceScope` ; `pkg/interceptors/server/server.go` l. 32 et 318). Aucun drapeau ne le borne.
- **Changement** :
  - le ClusterRole amont `tekton-pipelines-resolvers-resolution-request-updates` perd sa règle sur les Secrets et les comptes de service. Le patch kustomize la teste avant de la retirer : le rendu échoue si l'amont change (vérifié) ;
  - Role et RoleBinding `tekton-pipelines-resolvers-lecture` dans `builds`, avec `get` seul ([`resolveurs-lecture-builds.yaml`](tekton/pipeline/resolveurs-lecture-builds.yaml)) ;
  - contrôle du rendu dans `tekton.sh installer` ; lectures des résolveurs journalisées par l'audit de l'API ([`audit-policy.yaml`](k3s/audit-policy.yaml)).
- **Application sur le cluster de J8 sans `installer`**, qui remet les drapeaux de Tekton : les trois objets RBAC seuls ([`tekton-resolveurs-application.log`](resultats/tekton-resolveurs-application.log)).
- **`resolveurs`** ([`preuves-resolveurs.log`](resultats/preuves-resolveurs.log), prédiction commitée avant le passage, 16 OK ; étape branchée dans `rejeu.sh` après `controleurs`. Le premier passage, avec le nom de la pipeline écrit en dur, a donné le même résultat et reste archivé : [`preuves-resolveurs-premier-passage.log`](resultats/preuves-resolveurs-premier-passage.log)) :
  - can-i : `list secrets` de tout le cluster refusé, `get` des Secrets et des comptes de service autorisé dans `builds`, refusé dans `kube-system` ;
  - lectures réelles refusées par les droits : `k3s-serving`, `zot-chains`, Secrets d'`openbao`, compte de service de `kube-system` ;
  - résolutions réelles sans cache du bundle de la pipeline en service : réussies dans `builds`, une avec le compte de service `default` et une avec le Secret `zot-images`. Dans un espace d'essai, les mêmes requêtes échouent sur le refus des droits, d'abord sur le compte de service puis sur le Secret ;
  - journal des résolveurs : deux refus, tous deux dans l'espace d'essai ;
  - audit : aucune entrée, car la politique du nœud date d'avant ;
  - **lecteurs des Secrets de tout le cluster : cinq**, les résolveurs n'y sont plus.
- **`intercepteurs`** ([`preuves-intercepteurs.log`](resultats/preuves-intercepteurs.log), mesure ponctuelle hors rejeu) :
  - liaison `tekton-triggers-core-interceptors` retirée et pod redémarré : le nouveau pod n'est pas prêt après 90 s, et son journal porte « cannot list resource "secrets" … at the cluster scope » ;
  - liaison remise : pod prêt, aucun refus, `caBundle` des ClusterInterceptors inchangé ;
  - témoin : une livraison mal signée est refusée par l'intercepteur `github`, aucun PipelineRun n'est créé ([`preuves-intercepteurs-temoin-webhook.log`](resultats/preuves-intercepteurs-temoin-webhook.log) ; premier passage archivé, arrêté sur un motif cherché dans le mauvais journal) ;
  - **conclusion** : les intercepteurs ne peuvent pas être bornés par les droits sans modifier Triggers. La limite est gardée. Aucune issue n'a été ouverte en amont, faute d'accord du propriétaire.
- Contrôle des fuites : aucun secret dans les journaux des trois VM ([`fuites-resolveurs.log`](resultats/fuites-resolveurs.log)).
- **Rejeu `resolveurs`** (02/11/2026, de zéro, accord du propriétaire), en deux parties comme le rejeu `cloture` :
  - **Partie 1, de 11:23:54 à 12:51:06 UTC** ([`rejeu-resolveurs-partie-1.log`](resultats/rejeu-resolveurs-partie-1.log), 715 OK) :
    - J4 : le contrôle du rendu des résolveurs passe dans `tekton.sh installer` ([`tekton-installer.log`](resultats/tekton-installer.log)) ;
    - tests 1 à 8 sans KO, avec les mêmes nombres d'OK qu'au rejeu `cloture` ;
    - ÉCART et CONSTAT identiques, sauf la valeur de la signature de la pipeline (nouvelle à chaque passage) ;
    - arrêt sur `reserve_c`, non rejouable comme au rejeu `cloture` : 11 KO sur des dépôts vides, seuls KO du passage. Ce passage est archivé ([`preuves-reserve_c-rejeu-resolveurs.log`](resultats/preuves-reserve_c-rejeu-resolveurs.log)) et la mesure du 01/11 est gardée.
  - **Entre les deux** : `decision3` relancé à la main, 15 OK.
  - **Partie 2, reprise à la bascule sur le même cluster** ([`rejeu-resolveurs.log`](resultats/rejeu-resolveurs.log), 326 s, aucun KO) : `bascule` 44 OK, `helm_cilium` 21, `controleurs` 62, `resolveurs` 17, aucune fuite.
  - **Audit sur l'installation neuve** (`preuves-resolveurs.log` du commit `a5202eb` ; le fichier en vigueur est celui du rejeu `enchainement`, 45 lectures de comptes de service, le nombre suivant celui des résolutions du rejeu) :
    - 46 lectures de comptes de service et 2 lectures de Secrets par les résolveurs, toutes dans `builds` ;
    - 2 refus (403), tous deux dans l'espace d'essai ;
    - aucune autre lecture.
- **Rejeu `enchainement`** (02/11/2026, de zéro, d'un seul tenant, accord du propriétaire ; [`rejeu-enchainement.log`](resultats/rejeu-enchainement.log)) : premier rejeu avec `reserve_c` retiré de `rejeu.sh`. De 13:10:16 à 14:40:45 UTC, **5 429 s, 871 OK, aucun KO**, conforme à la prédiction écrite à 13:10:11 UTC (871 OK = 715 de la partie 1 du rejeu `resolveurs`, moins 4 de `reserve_c`, plus 15 de `decision3` et 145 de la partie 2 ; environ 1 h 35 prévue) :
  - `reserve_c` sautée, saut écrit dans le journal ; **`decision3` lancé directement après `enveloppes`**, dans le même appel de `preuves.sh` : 15 OK ;
  - nombres d'OK identiques au rejeu `resolveurs`, étape par étape, hors `reserve_c` et `decision3` ; `bascule` 44, `helm_cilium` 21, `controleurs` 62, `resolveurs` 17 ;
  - ÉCART et CONSTAT identiques, sauf la valeur de signature de la pipeline, les horodatages et le CONSTAT de `reserve_c`, qui n'est plus rejouée ;
  - audit des résolveurs ([`preuves-resolveurs.log`](resultats/preuves-resolveurs.log)) : 45 lectures de comptes de service et 2 de Secrets, toutes dans `builds` ; 2 refus (403) dans l'espace d'essai ;
  - aucune fuite ([`fuites-enchainement.log`](resultats/fuites-enchainement.log)).
- **Rejeu `complet`** (03/11/2026, de zéro, accord du propriétaire : « Oui, avec VSA ») : premier rejeu avec les briques 03 (F2,
  montage (B)), 01, 19, 19b et la VSA de la 10. Il a demandé cinq parties, de 20:31:11 à 22:42:53 UTC ; la partie finale
  ([`rejeu-complet.log`](resultats/rejeu-complet.log)) a duré 1 176 s. **Bilan : toutes les étapes passent.**
  - **Les trois arrêts, chacun archivé avant la reprise par `DEPUIS`** :
    - **Partie 1**, arrêtée à F2 `image` ([`rejeu-complet-partie-1.log`](resultats/rejeu-complet-partie-1.log), 478 OK, condensé) :
      le contexte copié au passage du 03/11 était en lecture seule, et `rm` ne pouvait plus l'effacer. Corrigé dans `prefetch.sh`
      (`chmod -R u+w` avant `rm`).
    - **Parties 2 et 3**, arrêtées sur `constat_cm` ([`rejeu-complet-partie-2.log`](resultats/rejeu-complet-partie-2.log),
      [`rejeu-complet-partie-3.log`](resultats/rejeu-complet-partie-3.log)) : le constat de Kata, reproduit dans les neuf rejeux
      précédents, ne s'est pas reproduit, deux fois de suite, avec le même Kata 4.3.1. La CA reste lisible après la sortie du
      premier conteneur. Cause non trouvée. Le contrôle consigne désormais un ÉCART au lieu d'arrêter ; le contournement de
      `construire-image` reste en place.
    - **Partie 4**, arrêtée à la bascule ([`rejeu-complet-partie-4.log`](resultats/rejeu-complet-partie-4.log), 283 OK, tests de
      J8 sans KO) : le journal du passage du rattrapage qui avait créé la `PipelineRun` était déjà effacé, par la limite de 3 jobs
      réussis du CronJob, quand il a été relu. Sa création figurait pourtant dans l'audit de l'API (201). Corrigé dans
      `preuves.sh` : les journaux sont relus dès que la `PipelineRun` existe.
    - **Partie 5**, de la bascule à `fuites` : 233 OK, aucun KO.
  - **Montage (B) mesuré** :
    - l'image d'outils `68e0ae70` et la fermeture `74c265e7` sont reconstruites à l'identique sur un cluster neuf (les deux prefetch
      sont égaux) ;
    - J7 construit `3a7ca1b1` sur cette fermeture, avec deux enveloppes.
  - **Tests de J8** : mêmes nombres d'OK qu'au rejeu `enchainement` (`test7` 20, `test8` 24, `reglec` 6, `decision3` 15, bascule
    44, `helm_cilium` 21, contrôleurs 62, résolveurs 17). La prédiction `D6_TEMOIN`, déduite à sec, est vérifiée : les témoins à
    clé jetable portent `porte.fermeture_plateforme`.
  - **ÉCART** :
    - les quatre de J5 (plantage de la CLI de ec), identiques au rejeu `enchainement` ;
    - celui de `constat_cm` ;
    - celui de l'export de L4 (19b) : 174 468 lignes pour 174 437, écart du même ordre qu'au premier passage du 02/11
      (326 597 pour 326 558).
  - **VSA re-poussée** : manifeste identique (`c1bfbcbd`). Le contrôle 6 donne C1 admise, C2 et C3 refusées.
    La VSA atteste toujours le rebuild de l'ancienne construction (`d9006af7`, sur la fermeture de l'hôte), pas celle du rejeu.
    `vsa.sh` ne la lie qu'au digest : le propriétaire a accepté cette limite en connaissance de cause (README de la 10).
  - **Aucune fuite** ([`fuites-complet.log`](resultats/fuites-complet.log)).

## Préparation de J8 (30/10/2026, plan validé par le propriétaire)

**Plan validé par le propriétaire le 30/10/2026** : canal (c) des `internalParameters`, conception du test 6, `dsse` gardé avec le contrôle qui compare les exécutions aux enveloppes, mesure de la réserve C. Le changement de configuration de Zot (décision 3) sera demandé à part, au moment d'y arriver. J7 restait « en cours » tant que la bascule du gabarit n'était pas tranchée : basculé le 01/11/2026 (voir « Bascule du gabarit » de J8).

**Contrôle de fin de J7 : atteint**, avec des preuves rejouées sous Cilium.

| Contrôle | Preuve |
|---|---|
| Pod Kata en x86-64-v3 | [`kata-essais.log`](resultats/kata-essais.log) : x86-64-v3 pris en charge, v4 non, aucun drapeau avx512, sous runc comme sous Kata |
| Pod privilégié hors Kata refusé | [`kata-exemption.log`](resultats/kata-exemption.log) : pod runc privilégié refusé par Pod Security `restricted`, pod Kata privilégié admis. [`construction-construire.log`](resultats/construction-construire.log) : le PipelineRun sans `runtimeClassName` est refusé (`PodAdmissionFailed`) |
| PipelineRun de sample-app depuis Forgejo, provenance signée vérifiée par cosign, digest comparé à `3a7ca1b1` | [`construction-construire.log`](resultats/construction-construire.log) : image `3a7ca1b1`. [`construction-provenance.log`](resultats/construction-provenance.log) : 2 enveloppes valides, une autre clé refusée |

~~Reste au propriétaire : la bascule du gabarit en service vers `sample-app`~~ : décidée le 01/11/2026 et mesurée (voir « Bascule du gabarit » de J8). Le canal des `internalParameters` est tranché : option (c), retenue à la validation de ce plan.

**Les 8 tests dans l'état actuel** (relus dans ce README et dans les journaux cités) :

| # | Mécanisme aujourd'hui | Trace prévue | Déjà mesuré | À faire en J8 |
|---|---|---|---|---|
| 1 | Clé Transit non exportable ; rôle JWT lié au seul compte de Chains ; NetworkPolicy d'OpenBao, appliquée par Cilium ; RBAC et règle de zone de J6 | Audit d'OpenBao ; journal de la tâche | J3 : export, sauvegarde en clair et nouvelle clé refusés au jeton de Chains ; autre compte et autre audience refusés ; OpenBao injoignable depuis `sc-build`, refus dans Hubble. J6 : droits | Tentative depuis une vraie tâche de `builds`. Les refus n'ont jamais été lus dans l'audit d'OpenBao, la trace prévue |
| 2 | Kyverno `tekton-references`, Trusted Resources | Événement de refus de Kyverno | J6 et rejeu sous Cilium : 13 cas refusés par `tekton-references`, 14 événements ([`politique-admission.log`](resultats/politique-admission.log)) | Rejeu du cas `taskSpec` en ligne, trace archivée sous le nom du test |
| 3 | RBAC : aucun droit sur `taskruns/status` | Refus de l'API ; audit de k3s | J6 : refus par `can-i` (89 vérifications) | Tentative réelle sur un TaskRun terminé, 403 lu dans l'audit. « Chains ne re-signe pas » n'est pas mesuré : essai à concevoir, le statut ne pouvant être modifié que par les contrôleurs ou un administrateur |
| 4 | Kyverno `pods-isolation`, Pod Security `restricted` en `enforce` sur `builds`, exemption de la seule RuntimeClass `kata` | Événement de refus | J6 et J7 : `pod-privilegie`, `pod-hostpath` et `pod-privilegie-crun` refusés, en CLI comme à l'admission ; pod runc privilégié refusé | Rejeu, trace archivée |
| 5 | Intercepteur HMAC et anti-rejeu | Journal de l'EventListener | J4, puis rejoué sous politique en J6 | Rejeu, trace archivée |
| 6 | `construction-sans-sortie` (ni entrée ni sortie pour `construire-image`), appliquée par Cilium ; anti-usurpation de Cilium | NFLOG prévu, absent sous Cilium : voir la décision 2 | J7 : construction sans sortie et témoins ; sous Cilium, aucune fenêtre, usurpation refusée, refus dans Hubble, mêmes résultats après un redémarrage des VM | Conception (décision 2), puis tentative depuis l'étape de construction elle-même |
| 7 | Type `https://sigstore.dev/cosign/sign/v1` exigé ; Conforma dans la porte | Refus de Kyverno et de Conforma | Banc C (17/17 cas) ; J6 : `c1-unsigned` refusé par l'API (parité) | Porte rejouée sur `builds/sample-app`, y compris un manifeste créé par `poc-images` sans provenance de Chains (non mesuré, voir J7). Également : `3a7ca1b1` porte aussi les enveloppes de l'ancienne `construire-image` (`c7e8b275`), retirée de la liste, et Conforma v1.0.28 n'évalue que la dernière attestation de PipelineRun. La porte doit être jugée sur un digest qui porte l'attestation d'une pipeline non approuvée, et l'ordre des attestations doit être éprouvé. **Fait en J8** ; sous Cilium, le cluster recréé de zéro, `3a7ca1b1` ne porte plus que 2 enveloppes et aucune de `c7e8b275` |
| 8 | Bundle réémis, vérifié par cosign v3.1.4 (`tools/verify-ts`) | Refus de `tools/verify-ts`, puis de Conforma | J5 : jeton absent, altéré, d'une autre signature ou d'une TSA étrangère, tous refusés | Joindre le contrôle 9 à la porte ; mesurer le cas d'un bundle valide d'un autre digest. **Fait en J8** |

Tests 7 et 8 : la porte peut juger l'image construite en J7, dont la provenance est signée. Ils ne dépendent donc de la bascule du gabarit que si J8 doit montrer la chaîne entière, du webhook à la porte. C'est ma lecture, pas une mesure. La chaîne entière est mesurée depuis, après la bascule (voir « Bascule du gabarit » de J8).

**Forme proposée pour J8** : un script `preuves.sh` avec une étape par test. Pour chacune :
- la prédiction est écrite avant ;
- la tentative part de la zone build ;
- un témoin positif montre que l'essai sait détecter ce qu'il cherche ;
- la trace est archivée dans `resultats/preuves-test<N>.log`.

Puis vient le bilan des 8 tests, et les notes C sont mises à jour dans l'ADR 0000.

**Décisions préalables**, chacune avec ma recommandation :

1. **Canal des `internalParameters`** (options (a), (b) et (c) au bloc « `internalParameters` en `slsa-tekton` » de J6). **Je recommande (c)** : rien dans `internalParameters`, et la porte juge des faits du TaskRun signé.
   - Pour : la mesure de J7 signe `runtimeClassName: kata` deux fois, dans les paramètres externes et dans le TaskRun en contenu ([`construction-provenance.log`](resultats/construction-provenance.log)). La porte exigerait `kata` sur le TaskRun de `construire-image`.
   - Trous :
     - un `runtimeClassName` posé par un `default-pod-template` ou par une mutation n'apparaît pas dans la spec ;
     - `hermetic` n'est pas un champ du pod : il repose sur la NetworkPolicy, état du cluster absent de la provenance ;
     - `cpuModel` passerait par un `nodeSelector` du gabarit, à mesurer.
   - Le doc 02 §3 et l'ADR 0001 changeraient.
2. **Test 6 sous Cilium.** Proposition :
   - **Vecteur** : le code hostile doit atteindre l'étape `construire` sans tomber d'abord sur le test 2, qui exige une tâche signée. Deux voies, qui ne mesurent pas la même chose :
     - **le code du dépôt** : le Dockerfile est celui de la plateforme, dans le script de la tâche (le dépôt n'en fournit pas), et son unique `RUN` est en `--network=none`. La première barrière est donc le mode réseau de BuildKit (mesuré en root : Zot joignable par le réseau par défaut, injoignable en `--network=none`, [`buildkit-exempte.log`](resultats/buildkit-exempte.log)). La NetworkPolicy n'est pas exercée ;
     - **une variante signée de `construire-image`, pour le seul test** et hors de la liste revue, qui tente la sortie depuis l'étape `construire` : pod Kata privilégié, root dans l'invité. Elle modélise une évasion du bac à sable de BuildKit et exerce la politique de Cilium. La porte la refuserait ensuite, puisqu'elle n'est pas dans la liste revue.

     **Je recommande** la variante signée, et je consigne la première voie comme barrière amont déjà mesurée.
   - **Tentative** : depuis cette étape, connexions vers Zot, Forgejo, l'API et une adresse externe (`203.0.113.10`), puis avec une adresse source usurpée.
   - **Témoin**, destination par destination, comme dans `kata.sh reseau`. Seule `construction-sans-sortie` sélectionne des pods de `builds` (relevé le 30/10/2026 : `tekton.dev/task: construire-image`).
     - **Zot, Forgejo et l'API** : connexion établie depuis un pod de mesure de `builds` que cette politique ne sélectionne pas.
     - **Adresse externe** : une connexion n'y aboutit jamais. Le témoin est donc le paquet vu sur `enp1s0` de `sc-build` quand il part d'un pod non sélectionné.
   - **Trace** : flux de Hubble capturés pendant le test et archivés. Hubble garde ses flux dans un tampon circulaire en mémoire de chaque agent, de 4 095 flux (relu dans l'agent : « Current/Max Flows: 1878/4095 »). Le tampon se vide quand l'agent redémarre : la trace ne peut pas être relue après coup.
   - **Compte** : par tentative, pas par ligne, puisque chaque SYN refusé apparaît deux fois (cause non établie). Attendu : aucune connexion établie, et au moins un flux refusé par tentative, `POLICY_DENIED` (ou `INVALID_SOURCE_IP` pour l'usurpation), avec l'IP et le port.
3. **Droit `update` de `poc-build`** (« à traiter avant J8 », constat de J4). Je propose une mesure, pas une conclusion. Chains réécrit le tag `.att` à chaque enveloppe ajoutée et a peut-être besoin de ce droit.
   - Mesure : retirer `update` à `poc-build` dans la configuration de Zot (`sc-stockage`), lancer une construction, puis voir si Chains pousse encore sa seconde enveloppe.
   - Si Chains échoue, le droit est nécessaire. Le contrôle de la décision 4 détecterait alors une suppression après coup, sans l'empêcher.
   - Ce changement de configuration de Zot demande l'accord du propriétaire.
   - **Mesuré en J8**, sur accord du propriétaire du 01/11/2026 ([`preuves-decision3.log`](resultats/preuves-decision3.log)) : sans `update`, Chains ne pousse pas la seconde enveloppe (PipelineRun `signed=failed`, PUT `.att` refusés). Droit gardé, configuration d'origine remise.
4. **Mode `sigstore-bundle`.** Vérifié le 30/10/2026 (`gh pr view 2096 --repo tektoncd/chains`) : la PR est **ouverte et non fusionnée**. Dernière release de Chains : v0.29.9 du 22/10/2026, avec des correctifs sur les branches précédentes le 26/10. La voie reste bloquée.
   - **Je recommande** de rester en `dsse` et d'ajouter en J8 le contrôle qui compare les exécutions signées aux enveloppes présentes. **Fait en J8** (contrôle exécutions/enveloppes, au jalon J8). Il ne demande aucun nouveau composant, mais c'est du code nouveau. L'invariant d'horodatage de J6 compare seulement les bundles aux enveloppes : une enveloppe perdue avant d'être horodatée lui échappe.
5. ~~**Décision C, reportée à J8**~~ (ADR 0000, « C. Kyverno seul ») : décidée par le propriétaire le 01/11/2026 (Conforma reste la porte), notes définitives à la clôture de J8 le 02/11/2026 (74 / 64, C-4 = 0) ; les grilles ne changent pas.
   - Notes inscrites : C-1 de 4 à 5 pour les deux options, avec le contrôle 9 de J5 ; C-3 de Kyverno seul de 3 à 2 ; C-2 de 4 à 5, mesuré en J6.
   - La réserve reste à mesurer avant de trancher : la bibliothèque Conforma (`slsa3`, `trusted_task`) réécrite en CEL, puis évaluée par Kyverno sur la vraie provenance de Chains (`3a7ca1b1`). **Mesurée en J8** ([`preuves-reserve_c.log`](resultats/preuves-reserve_c.log), section « Réserve de la décision C » du jalon J8). **Décision du propriétaire (01/11/2026) : Conforma reste la porte de release, Kyverno reste à l'admission ; Kyverno seul n'est pas adopté**, sur l'avis de l'advisor. Notes inchangées.

**Budget de la brique** : il n'existe pas de suivi en personnes-semaines. [`chrono.tsv`](resultats/chrono.tsv) date les étapes des scripts (1 295 lignes), du 29/10/2026 16:00Z au 30/10/2026 21:01Z : deux jours calendaires. Ce relevé ne suffit pas à juger le seuil de 11 pw ; l'estimation de l'effort revient au propriétaire.

## Jalon J7 : isolation par Kata (30/10/2026)

**Vérification, sans rien installer** ([`kata-verifier.log`](resultats/kata-verifier.log), [`kata.sh`](kata.sh) `verifier`) :
- **Release 4.3.1** : tag léger vers le commit `03cf2ec0…` (signé, vérifié par GitHub), release immuable, attestation de release vérifiée (`gh release verify`).
- **Archive `kata-static-4.3.1-amd64.tar.zst`** (1,02 Go, `1463a2b8…`) : couverte par l'attestation de release (`gh release verify-asset`). Pas d'attestation de build (404) : le workflow atteste chaque composant poussé sur ghcr.io, pas l'archive fusionnée. 171 entrées, 2,50 Go décompressés, toutes sous `/opt/kata`.
  - **Le runtime Go n'y est plus** : en 4.x, `kata-static` ne contient que le shim Rust (`runtime-rs`), et le runtime Go est publié à part (`kata-go-static`, 1,3 Go). Le shim par défaut de kata-deploy est `qemu-runtime-rs`.
  - Les fichiers que lit sa configuration (shim, QEMU, noyau 6.18.56, image Ubuntu, virtiofsd, micrologiciels de QEMU) font **394 Mo** sur 2,50 Go. Le reste : autres hyperviseurs (openvmm seul : 436 Mo), variantes GPU, confidentielles et de débogage.
  - **Configuration lue** :
    - `disable_guest_seccomp = true` : le profil seccomp déclaré dans un pod Kata n'est pas appliqué dans l'invité ;
    - `enable_annotations` laisse un pod changer `kernel_params`, `default_vcpus` et `default_memory`, si containerd lui transmet ces annotations (`pod_annotations` de la section du runtime) ;
    - invité de 1 vCPU et 2 Gio par défaut ;
    - aucun modèle de CPU imposé (`cpu_features = "pmu=off"` seulement) : le niveau x86-64 de l'invité reste à mesurer.
- **Image `kata-deploy:4.3.1` : non vérifiable par construction.**
  - Les jobs qui la publient (`kata-deploy` de `release-amd64.yaml`, `publish-multi-arch-images` de `release.yaml`) n'ont pas la permission `id-token` : ni signature sans clé, ni attestation possible.
  - Mesuré : aucun tag `sha256-*`, aucun referrer, `gh attestation verify` en 404 sur l'index et sur le manifeste amd64.
  - quay.io et ghcr.io servent deux index différents pour le même tag, avec la même config amd64. La seule couche qui diffère contient le même `etc/nsswitch.conf` : même contenu décompressé, seul l'octet « système » de l'en-tête gzip change (`ff` contre `03`).
  - 1,89 Go compressés. Le chart désigne ses images par tag : `kata-deploy` au tag de la version, `kubectl` au tag `latest`.
- **containerd de k3s v1.35.9** : le `config.toml` généré importe `config-v3.toml.d/*.toml` (lu sur `sc-build`). Un runtime s'y déclare par un seul fichier, sans gabarit. k3s ne détecte pas Kata de lui-même (`runtimes.go` : crun, nvidia et wasm seulement). kata-deploy écrit lui aussi un fichier d'appoint, mais depuis un pod privilégié qui écrit sur le nœud et redémarre lui-même k3s par systemd (lu dans `manager.rs`).
- **`sc-build`** : 27 Go libres, 10 Gio de mémoire, 6 vCPU, `kvm_intel.nested=Y`, `/dev/kvm` et `/dev/vhost-vsock` présents, containerd 2.2.7-k3s1.
- La règle `pods-isolation` reconnaît Kata au nom de la RuntimeClass (`kata` ou `kata-qemu`), pas au handler.

**Méthode d'installation : archive attestée (décision et accord d'installation du propriétaire, 30/10/2026)**, au lieu de `kata-deploy` prévu au protocole, dont l'image ne se vérifie pas. Sur `sc-build` : les fichiers que lit `qemu-runtime-rs`, extraits sur l'hôte de l'archive vérifiée et contrôlés sur place par un manifeste sha256 ; un fichier d'appoint de containerd ; un redémarrage de `k3s-agent`. Dans le cluster : la RuntimeClass `kata`. L'exemption Pod Security par RuntimeClass (configuration du server k3s) reste soumise à un accord séparé.

**Installation** ([`kata-installer.log`](resultats/kata-installer.log), [`kata-manifeste.txt`](resultats/kata-manifeste.txt), [`kata/`](kata/)) :
- 23 fichiers et 2 liens (394,2 Mo), extraits sur l'hôte de l'archive revérifiée. Copiés dans `/opt/kata` de `sc-build` (root, 755) et contrôlés sur place : sha256 de chaque fichier, liens, aucun fichier en trop. `zstd` est présent dans la VM, mais l'extraction reste sur l'hôte : seul ce qui est lu est transféré, avec son manifeste.
- Fichier d'appoint `config-v3.toml.d/kata.toml` ([`containerd-kata.toml`](kata/containerd-kata.toml)) : handler `kata`, shim `runtime-rs`, `privileged_without_host_devices = true` et **`pod_annotations = []`**, alors que kata-deploy y recopie les annotations d'`enable_annotations`. Après redémarrage, la section relue dans `crictl info` est conforme.
- `k3s-agent` redémarré sur `sc-build`, avec le rattrapage suspendu, aucun PipelineRun actif et aucun pod en cours sur le nœud.
- RuntimeClass `kata` ([`runtimeclass.yaml`](kata/runtimeclass.yaml)) : placement en zone build (label et taint relus dans le cluster), surcoût de 320 Mi et 250 m (valeur du chart pour `qemu-runtime-rs`). k3s crée de lui-même dix autres RuntimeClasses (crun, nvidia, wasm…), sans runtime derrière sur `sc-build` : containerd n'y connaît que `kata`, `runc` et `runhcs-wcow-process` (relevé dans `crictl info`).

**Essais** ([`kata-essais.log`](resultats/kata-essais.log), prédiction écrite avant) : trois pods de `builds` conformes à `restricted`, avec la même image busybox glibc tirée de Zot.

| Mesure | runc | Kata |
|---|---|---|
| Noyau | 6.12.113 (`sc-build`) | **6.18.56** (invité) |
| vCPU, mémoire | 6, 10 Gio | 1, 1,9 Gio (défaut de 2048 Mio) |
| Niveau x86-64 (`ld.so --help`) | v3 pris en charge, v4 non, aucun drapeau avx512 | **identique** |
| Seccomp (`/proc/self/status`) | 2 (filtré) | **0** |
| `NoNewPrivs`, `CapEff` | 1, 0 | 1, 0 |
| Conteneur lancé après la création | 0 s | 3 à 5 s |

- **Contrôle « pod Kata en x86-64-v3 » : atteint.** QEMU est lancé avec `-cpu host,pmu=off` (relevé sur `sc-build` pendant la vie d'un pod ; conforme au code de runtime-rs 4.3.1), avec `-smp 1` et `-m 2G`. L'invité voit donc le même modèle que la VM, « Intel Core Processor (Haswell, no TSX, IBRS) » : c'est le modèle nommé `Haswell-v4` de J1, sans AVX-512. Le niveau de l'invité dépend du nœud, pas du pod : c'est sur ce fait que reposera le canal de `cpuModel`.
- **Constat : pas de seccomp dans l'invité.** Avec `disable_guest_seccomp = true`, le pod déclare `RuntimeDefault` et Pod Security l'admet en `restricted`, mais aucun filtre n'est posé dans l'invité. La frontière est la VM, pas seccomp. Pour la décision sur l'exemption : un pod Kata conforme à `restricted` n'est pas mieux confiné par seccomp qu'un pod exempté. Deux éléments pour le propriétaire, à trancher au moment de la mesure de BuildKit :
  - côté nœud, `seccomp_sandbox = ""` : QEMU lui-même tourne sans bac à sable seccomp sur `sc-build` (lu dans la configuration, non mesuré) ;
  - côté invité, le seccomp peut être réactivé en surchargeant `disable_guest_seccomp` par un fichier d'un répertoire `config.d/` voisin de la configuration, que runtime-rs fusionne (lu dans `drop_in.rs` de la 4.3.1, non essayé). Avec un seccomp effectif, BuildKit rootless risque d'exiger `Unconfined`, donc l'exemption.
- **Annotation `default_memory=4096`** : sans effet (même mémoire), comme prédit avec `pod_annotations = []`. Sans témoin positif, la cause n'est pas isolée : la même annotation n'a pas été mesurée avec `pod_annotations` ouvert.
- **Pod Kata privilégié dans `builds`** (avant l'exemption) : refusé par Pod Security (`enforce: restricted`), avant Kyverno. La construction ne pourra être privilégiée qu'avec l'exemption. Depuis l'exemption, `kata.sh essais` attend l'admission de ce pod : rejoué après l'exemption le 30/10/2026, pod admis, autres contrôles inchangés ; le journal d'avant l'exemption (refus) reste au commit `e16fe8d`.
- **Qui peut toucher une RuntimeClass.** `pods-isolation` reconnaît Kata au nom de la RuntimeClass. Parmi les 72 comptes de service et l'opérateur (sous kube-router, journal au commit `8f05b2c`) :
  - aucun ne peut en créer ;
  - le ramasse-miettes peut les modifier et les supprimer ;
  - le contrôleur des espaces de noms peut les supprimer ;
  - sous Cilium avec le HelmChart de k3s, `kube-system:helm-cilium` (`cluster-admin`, voir « Mesure de Cilium », limites) pouvait tout, création comprise : la liste des 76 comptes différait alors de la prédiction (CONSTAT, journal au commit `1c4798d`). Depuis l'option (b), plus de `helm-cilium` : 75 comptes, liste conforme à la prédiction ([`kata-essais.log`](resultats/kata-essais.log), rejeu de l'option (b)).

  La première prédiction (ramasse-miettes seul) a été démentie ; elle est archivée ([`kata-essais-premiere-prediction.log`](resultats/kata-essais-premiere-prediction.log)). Supprimer `kata` ne contourne rien : l'API refuse un pod qui désigne une RuntimeClass absente.

**Admission** ([`politique-admission.log`](resultats/politique-admission.log)) : `pods-isolation` ne reconnaît plus que `kata` ; `kata-qemu`, qui n'existe pas, est retiré.
- Le cas « privilégié sous Kata » est évalué à l'admission dès que la RuntimeClass existe. Avant J7, par exemple au rejeu jusqu'à J6, il reste en CLI seul.
- Nouveau cas témoin : un pod privilégié sous `crun`, RuntimeClass créée par k3s, est refusé.
- **38 cas, parité 38/38, tous conformes**, 31 événements `PolicyViolation` pour 31 refus.

**Redémarrage des trois VM** (sous kube-router ; journaux `redemarrage-vm.log` et `kata-temoin.log` de ce passage au commit `9eb9227`) : tous les contrôles de J1 à J6 repassent (arrêt 7 s, démarrage 9 s, nœuds prêts en 19 s). Après le retour de `sc-build`, containerd recharge le runtime `kata` à partir du fichier d'appoint, et un pod Kata démarre sur le noyau de l'invité (6.18.56) 5 s après sa création (`kata.sh temoin`, désormais rejoué par `redemarrer.sh`). Aucun secret dans les journaux des VM ([`fuites-j7.log`](resultats/fuites-j7.log)).

**Journaux réécrits par le rejeu sous Cilium** (30/10/2026) : presque tous les journaux de J1 à J7 (`stockage-*`, `openbao-*`, `tekton-*`, `tsa-*`, `politique-*`, `kata-*`, `buildkit-*`, `voie-d-*`, `construction-*`) montrent désormais ce rejeu. Les versions sous kube-router, auxquelles renvoient les chiffres des sections J2 à J7 écrits avant la mesure de Cilium, restent dans le commit `8f05b2c`. Celles que les blocs récents citent directement sont archivées sous le suffixe `-kube-router`. Le redémarrage des VM sous Cilium a ensuite réécrit `redemarrage-vm.log`, `kata-temoin.log`, `kata-reseau.log`, `openbao-deverrouiller.log`, `openbao-controle.log`, `openbao-temoin.log` et `tsa-temoin.log` (voir « Redémarrage des VM sous Cilium »).

**Journaux réécrits par J7** : `construction-taches.log`, `construction-construire.log` et `construction-provenance.log` montrent la construction sans sortie réseau (première version archivée : `construction-*-premiere-version.log`) ; `kata-reseau.log` montre le quatrième passage (troisième archivé : `kata-reseau-troisieme-passage.log`) ; `stockage-zot.log` (quatre comptes depuis `poc-images`), `fuites-j7.log`, `redemarrage-vm.log` (passage de J7 sous kube-router archivé : `redemarrage-vm-kube-router.log`), `politique-admission.log` et `.tsv`, `openbao-controle.log`, `openbao-deverrouiller.log`, `openbao-temoin.log` et `tsa-temoin.log` montrent désormais les passages de J7. Ceux de J6, auxquels renvoient les chiffres de la section J6 (redémarrage : arrêt 13 s, démarrage 8 s, nœuds en 15 s ; admission : 37 cas, parité 36/36), restent dans le commit `6973403`.

**BuildKit rootless dans un pod Kata** ([`buildkit.sh`](buildkit.sh), [`buildkit-image.log`](resultats/buildkit-image.log), [`buildkit-essais.log`](resultats/buildkit-essais.log)) :
- **Image `moby/buildkit:v0.34.1-rootless`** (version courante, publiée le 20/10/2026) :
  - tag annoté signé, vérifié par GitHub (commit `f5b59a1f…`) ; index `f68752a5…`, manifeste amd64 `ace6811c…` ;
  - **seul le manifeste d'attestation (`163cf53e…`) est signé**, par un bundle sigstore en référent OCI 1.1, produit par le workflow réutilisable `docker/github-builder` (`bake.yml`, épinglé par l'appelant à `58cb9f5b…`) appelé par `moby/buildkit` au tag. Ce manifeste désigne l'image amd64 comme sujet, comme la provenance SLSA v1 qu'il porte : l'image n'est couverte qu'à travers lui ;
  - signature vérifiée par cosign (identité exacte, dépôt appelant, ref et commit du tag, déclencheur `push`) et par `gh attestation verify` (workflow appelant, exécuteur hébergé par GitHub) ; identité voisine (tag v0.34.0) refusée ; copie dans Zot avec le référent, signature revérifiée sur la copie ;
  - `newuidmap` et `newgidmap` n'ont pas de bit setuid, mais des capacités de fichier (`CAP_SETUID`, `CAP_SETGID`, lues dans la couche).
- **Version** : la v0.25.2 de la brique 04 n'a aucune signature (aucun référent, provenance v0.2 non signée), d'où la v0.34.1, qui embarque runc 1.5.2 et rootlesskit 3.2.0. Si le digest de sample-app diffère de `3a7ca1b1…`, une contre-épreuve hors Kata avec la v0.34.1 sera nécessaire avant d'imputer l'écart à Kata.
- **Essais en `restricted`** (pods de `builds` ; prédiction : résultats de l'essai exploratoire du 30/10/2026, rejoués par le script) :

| Mesure | runc | Kata |
|---|---|---|
| Bounding set, `NoNewPrivs`, `Seccomp` | 0, 1, 2 | 0, 1, **0** |
| Étiquette AppArmor (`/proc/self/attr/current`) | `cri-containerd.apparmor.d` (enforce) | illisible (`Invalid argument`) ; la présence d'AppArmor dans l'invité n'est pas mesurée |
| `unshare -U -r -m` (user namespace sans privilège) | **refusé** (`Operation not permitted`) | **réussi** : bounding set complet dans le nouvel espace, tmpfs monté |
| rootlesskit de l'image | (non essayé) | **échec** : `newuidmap … Could not set caps` |
| buildkitd sous `unshare -U -r` (un seul UID, sans `newuidmap`) | (non essayé) | démon démarré (`no-sandbox`, `native`) ; **aucun `RUN`** : `lchown` d'un fichier à l'UID 65534 (busybox de Zot), puis, sur une base où tout appartient à l'UID 0, montage de `devpts` refusé (`gid=5` hors correspondance) |

- **Pourquoi** : rootlesskit 3.2.0 n'a pas de repli quand `newuidmap` échoue (lu dans `parent.go`). Ce paragraphe attribuait d'abord l'échec de `newuidmap` sous Kata à `no_new_privs` (`allowPrivilegeEscalation: false`, exigé par `restricted`) : c'est démenti, car il échoue de la même façon dans un pod Kata privilégié (`NoNewPrivs` à 0, bounding set complet). La cause mesurée est que ses capacités de fichier ne sont pas visibles dans l'invité (voir « BuildKit après l'exemption » plus bas). Sans `newuidmap`, un processus ne peut faire correspondre que son propre UID et son propre GID. BuildKit 0.34.1 corrige certaines options de montage en rootless (`FixUpOCI`), mais pas le `gid=5` de `devpts`.
- **Constat : en `restricted`, BuildKit ne peut exécuter aucun `RUN`, ni sous runc ni sous Kata.** Contourner par un runc ou un BuildKit modifiés relèverait de l'outillage maison écarté en J4. La mesure exige donc un relâchement de Pod Security pour le pod de construction.
- **Taille de l'invité avec des limites** (2 CPU, 3 Gi, demandes égales aux limites) :
  - prédit par `initial_size.rs` (`static_sandbox_resource_mgmt`) : ceil(0,2 + 2) = 3 vCPU et 32 + 3072 = 3104 Mio ; le surcoût de la RuntimeClass est exclu par kubelet (`calculateSandboxResources`, `ExcludeOverhead`) ;
  - mesuré : QEMU en `-smp 3` et `-m 3104M` (relevé sur `sc-build` pendant la vie du pod), invité de 3 vCPU et MemTotal 2,89 Gio.

  Les limites du pod fixent donc la taille de la VM.

**Relâchement : voie déjà retenue par le propriétaire en J6** (ADR 0001) : exempter de Pod Security les pods de la RuntimeClass `kata`, sur accord séparé au moment de modifier k3s.
- **Mise en œuvre relevée** : k3s v1.35.9 n'a pas d'option `--pod-security-admission-config-file`, qui est une option de RKE2 (aide de `k3s server`). L'ADR 0001 la citait à tort. kube-apiserver ne reçoit aujourd'hui que `--enable-admission-plugins=NodeRestriction`, sans fichier de configuration d'admission (lu dans le journal de k3s). La voie est donc `kube-apiserver-arg: admission-control-config-file=…` (finalement par un fichier d'appoint de `config.yaml.d`, voir plus bas, plutôt que dans `k3s/sc-confiance.yaml`), avec un fichier `AdmissionConfiguration` : niveaux par défaut `privileged`, inchangés, et `exemptions.runtimeClasses: [kata]`. Elle exige un redémarrage de k3s sur `sc-confiance`.
- **Portée** : tout pod de la RuntimeClass `kata` échappe à Pod Security, dans tous les espaces, conteneurs d'init de Tekton compris. `builds` reste en `restricted` pour les pods runc. Les pods Kata restent soumis à la règle Kyverno `pods-isolation` : ni `hostNetwork`, ni `hostPID`, ni `hostIPC`, ni `hostPath`, pour tous les pods. La RuntimeClass ne place ses pods que sur `sc-build`.
- **Prédictions pour la mesure qui suivra l'exemption** (écrites le 30/10/2026, avant l'accord), dans `builds`, image rootless, UID 1000 :
  - **pod Kata privilégié** (`privileged_without_host_devices`) : rootlesskit réussit ; les deux constructions réussissent **avec** le bac à sable des processus (sans `--oci-worker-no-process-sandbox`, car un conteneur privilégié n'a pas de chemins masqués dans `/proc`) ; une étape ne voit pas le démon ; un `RUN --network=none` n'atteint pas Zot, un `RUN` sans cette option l'atteint ;
  - **pod Kata non privilégié** avec `allowPrivilegeEscalation` et les capacités par défaut de containerd (ce que `baseline` permettrait), à titre de comparaison :
    - rootlesskit réussit (`CAP_SETUID` et `CAP_SETGID` dans le bounding set, `no_new_privs` à 0) ;
    - sans `--oci-worker-no-process-sandbox`, l'étape échoue au montage de `/proc` (chemins masqués) ;
    - avec cette option, les deux constructions réussissent, mais une étape voit le démon : elle peut lui envoyer un signal et lire `/proc/<pid>/root` (même UID, même espace de PID).
  - **Démenties pour les deux pods** : rootlesskit échoue dans les deux (voir « BuildKit après l'exemption » plus bas).

**Exemption posée (accord du propriétaire du 30/10/2026)** ([`kata-exemption.log`](resultats/kata-exemption.log), [`k3s/pod-security.yaml`](k3s/pod-security.yaml), [`k3s/sc-confiance-pod-security.yaml`](k3s/sc-confiance-pod-security.yaml)) :
- **Pose** (`kata.sh exemption`, après `essais`) :
  - sur `sc-confiance`, en 0600 : `/etc/rancher/k3s/pod-security.yaml` (niveaux par défaut `privileged` et `latest`, ceux de Kubernetes sans fichier ; `exemptions.runtimeClasses: [kata]`) et le fichier d'appoint `/etc/rancher/k3s/config.yaml.d/pod-security.yaml`, dont la clé `kube-apiserver-arg+` s'ajoute à la liste de `config.yaml` (fusion lue dans `pkg/configfilearg` de k3s v1.35.9) ;
  - la pose suit `essais` : faite dès J1, elle ferait mentir le refus du pod Kata privilégié que `essais` mesure.
- **Redémarrage du server k3s**, rattrapage suspendu et aucun PipelineRun actif, prédiction écrite avant :
  - API prête et nœuds `Ready` 6 s après ; `kube-apiserver` reçoit `--admission-control-config-file` (journal de k3s) ;
  - **mêmes 19 conteneurs** sur `sc-confiance`, mêmes identifiants (`crictl`) : l'unité k3s est en `KillMode=process`, rien n'est arrêté ;
  - OpenBao reste descellé, même clé (signature témoin d'avant vérifiée après) ; Kyverno répond ; témoin TSA vérifié ; un passage réussi de chaque CronJob après le redémarrage.
- **Admission** (dry-run serveur, prédiction écrite avant) :
  - dans `builds`, un pod Kata privilégié est admis, ainsi qu'un pod Kata non privilégié avec `allowPrivilegeEscalation` et les capacités par défaut ;
  - un pod runc privilégié reste refusé par Pod Security ;
  - **Kyverno reste la garde des pods Kata** : un pod Kata privilégié avec `hostPath` est refusé (`pods-isolation`), et un pod Kata privilégié dans `tsa`, sans nodeSelector, aussi (`zone-confiance` : la RuntimeClass lui ajoute le nodeSelector et la tolérance de la zone build).
- Témoin Kata repassé ; `kata.sh temoin` indique désormais si l'exemption est lue par kube-apiserver.
- **Prédiction pour `politique admission`, rejoué après l'exemption** (écrite avant) : mêmes résultats qu'avant (38 cas, parité 38/38, 31 événements pour 31 refus). Les pods des cas sont dans `bancc`, sans label Pod Security, donc au niveau par défaut `privileged`, inchangé par le fichier. **Mesuré** ([`politique-admission.log`](resultats/politique-admission.log)) : 38 cas, parité 38/38, tous conformes, 31 événements ; mêmes verdicts qu'avant l'exemption.

**BuildKit après l'exemption** ([`buildkit-exempte.log`](resultats/buildkit-exempte.log)) :
- **Premier passage : prédiction démentie** ([`buildkit-exempte-premiere-prediction.log`](resultats/buildkit-exempte-premiere-prediction.log)). Dans le pod Kata privilégié, `NoNewPrivs` vaut 0 et le bounding set est complet, et `newuidmap` échoue toujours (« Could not set caps »). L'étape n'avait pas archivé la sortie du pod, sorti en échec sur un `kill` final : cette sortie a été ajoutée à la main au journal. L'étape archive désormais la sortie de chaque pod avant tout jugement.
- **Cause mesurée** (prédiction corrigée, écrite avant le second passage) :
  - virtiofsd est lancé sans `--xattr` pour le pod Kata (relevé sur `sc-build`). runtime-rs 4.3.1 n'ajoute `--xattr` que si `disable_guest_selinux` est faux (`share_virtio_fs_standalone.rs`), et la configuration installée le met à vrai ;
  - dans l'invité, la racine du conteneur est en `virtiofs` et refuse un attribut étendu (`setfattr` : « Operation not supported »). Un tmpfs de l'invité l'accepte (témoin positif), comme la racine `overlay` sous runc ;
  - les capacités de fichier de `newuidmap` (attribut `security.capability`) ne sont donc pas visibles dans l'invité : rootlesskit échoue, dans un pod privilégié comme dans un pod non privilégié avec `allowPrivilegeEscalation`.
- **BuildKit en root dans un pod Kata privilégié**, mesuré comme option (même image vérifiée ; `buildkitd` et `buildkit-runc` de l'image, sans rootlesskit) :
  - démon en `process-mode: sandbox`, réseau `host` (mode `auto` sans configuration CNI : repli sur l'hôte, lu dans `netproviders`) ;
  - trois constructions réussies, dont une sur busybox de Zot ; une étape ne voit pas le démon (espace de PID propre) ;
  - depuis une étape, Zot est joignable par le réseau par défaut et injoignable en `--network=none`.
- **Constat : sous Kata, avec cette configuration, BuildKit rootless est impossible, même exempté et privilégié.** L'exemption est nécessaire mais ne suffit pas pour le mode rootless. BuildKit en root dans un pod Kata privilégié construit, avec le bac à sable des processus ; la frontière avec le nœud est alors la VM.
- **Voie A sur sample-app** ([`buildkit-sample_app.log`](resultats/buildkit-sample_app.log)) : BuildKit v0.34.1 en root dans un pod Kata privilégié (2 CPU, 6 Gi), mêmes entrées que la voie D (tar épinglé, livré par `kubectl exec`, sha256 vérifié dans le pod), image de build de la voie D (`d50ae575…`) en contexte nommé, Dockerfile et options de la brique 04, deux constructions depuis deux chemins :
  - **premier passage en échec** ([`buildkit-sample_app-premier-passage.log`](resultats/buildkit-sample_app-premier-passage.log)) : avec la racine de BuildKit sur la racine du conteneur (virtio-fs), le `COPY --from=build` échoue, car BuildKit calcule l'empreinte du fichier avec ses attributs étendus (« failed to create hash for /out/sample-app: operation not supported »). Les constructions d'essai n'avaient pas ce cas. La voie A demande donc, elle aussi, un système de fichiers de l'invité pour l'état de BuildKit (ou `--xattr`) ;
  - **racine de BuildKit sur un tmpfs de l'invité** (`emptyDir` en mémoire) : **les deux constructions donnent `3a7ca1b1…`**, le digest de la brique 04 (BuildKit 0.25.2, cloud en root et laptop en rootless), avec le binaire `e3749c68…`, en 26 s puis 18 s. Le passage de la v0.25.2 à la v0.34.1 et l'exécution sous Kata ne changent pas l'image : le critère de J7 tient avec la voie A ;
  - coût : le tmpfs de BuildKit atteint 1,1 Go après une construction et 1,7 Go après deux (snapshotter `native`, copies complètes de l'image de build), compté dans la mémoire du pod et donc de la VM.
- **Voies soumises au propriétaire** (décision de J4 : « BuildKit rootless dans un pod Kata ») : A et B ci-dessous ; la voie D, sans conteneur imbriqué, est mesurée plus bas :
  - **A. BuildKit en root dans un pod Kata privilégié** : mesuré ci-dessus, sans nouveau changement système. C'est le modèle de base de l'ADR 0001 (Kata avec `privileged_without_host_devices` pour les images). Dans l'invité, les étapes tournent en root, isolées du démon par le bac à sable des processus. Une étape root dans l'invité fait face à QEMU et à virtiofsd sur le nœud ; s'y ajoutent les deux éléments déjà consignés, `seccomp_sandbox` vide (lu, non mesuré) et pas de seccomp dans l'invité. Le critère du digest n'est pas menacé par le mode root lui-même : la brique 04 a mesuré `3a7ca1b1` identique en root (cloud) et en rootless (laptop), avec la v0.25.2. Pour la construction de sample-app (lu, non essayé) : le test 2 n'interdit pas `runtimeClassName` dans le `podTemplate` d'un PipelineRun, et le contexte privilégié des étapes devra venir de la tâche signée (`stepTemplate`) ;
  - **B. Garder le rootless en ajoutant `--xattr` à virtiofsd**, par un fichier `config.d/` voisin de la configuration de `qemu-runtime-rs` sur `sc-build` (nouvel accord). La fusion de `drop_in.rs` remplace un tableau au lieu de le compléter : le fichier devrait répéter `virtio_fs_extra_args` en entier. `--xattr` active les attributs étendus entre l'invité et les fichiers partagés de l'hôte ; `--xattrmap` permet des règles de traduction (aide de virtiofsd 1.14.0), dont l'effet sur les capacités de fichier n'est ni lu ni mesuré. Non essayé. B ne ramène pas à `restricted` : `newuidmap` exige `NoNewPrivs` à 0, donc le pod resterait exempté, soit privilégié (bac à sable des processus attendu), soit non privilégié avec `allowPrivilegeEscalation`, où il faudrait `--oci-worker-no-process-sandbox` et où une étape verrait le démon (prédit ; l'échec du montage de `/proc` sans cette option n'a jamais été mesuré, rootlesskit échouant avant). Le fichier `config.d/` irait dans `/opt/kata`, que `kata.sh installer` contrôle par un nombre de fichiers égal au manifeste (`conforme_vm`) : le contrôle devrait l'admettre explicitement. Que le shim relise sa configuration à chaque sandbox ou qu'il faille redémarrer `k3s-agent` n'est pas lu.

**Voie D : construire sans conteneur imbriqué** (mesure demandée par le propriétaire le 30/10/2026 ; [`voie-d.sh`](voie-d.sh), [`voie-d-image.log`](resultats/voie-d-image.log), [`voie-d-compiler.log`](resultats/voie-d-compiler.log), [`voie-d-assembler.log`](resultats/voie-d-assembler.log)). Un `RUN` est un conteneur dans le conteneur, d'où le besoin de root ou de plusieurs UID dans l'invité, quel que soit l'outil Dockerfile (BuildKit ; Buildah, dont la documentation exige `cap_setuid` et `cap_setgid` dans un pod ; kaniko, archivé, interdit par le doc 04). La voie D compile dans le conteneur du pod lui-même, puis assemble l'image sans rien exécuter. Ni BuildKit ni conteneur imbriqué :
- **Image de build assemblée sans exécution** (tar GNU déterministe, puis `crane append` et `crane mutate` de `mise.toml`, v0.20.6) :
  - entrées inventoriées : toolchain Go 1.26.10 (module `h1:5VAGHlY8…` = sum.golang.org, arbre extrait `4d51374d…`), busybox statique 1.36.1 du nixpkgs épinglé (`49227c02…`) et ses 395 liens d'applets, `/tmp` ; environnement du `Dockerfile.builder` de la brique 04, sans son `RUN` ;
  - deux assemblages depuis deux répertoires : même couche et **même image `d50ae575…`**, poussée dans Zot (`plateforme/builder-go-voie-d`). crane n'ajoute aucune date (historique à valeur nulle, lu dans `mutate` de go-containerregistry).
- **Compilation dans un pod Kata de `builds`**, sans privilège ni exemption (prédiction écrite avant, toutes vérifiées) :
  - contexte de `restricted`, limites de 2 CPU et 3 Gi : `NoNewPrivs` 1, aucune capacité, `Seccomp` 0 (invité) ; la même spec sans `runtimeClassName` est admise par Pod Security `restricted` (dry-run serveur). La voie D ne dépend donc pas de l'exemption, mais elle dépend de Kata : sous runc, `unshare` est refusé par seccomp (`buildkit-essais.log`) ;
  - entrées (arbre de la brique 04 : `canon/source` sans `.git`, plus `web/dist` ; fermeture Hermeto) livrées par `kubectl exec`, tar vérifié par sha256 sur l'hôte et dans le pod. C'est le canal de l'opérateur, pas celui du pipeline : la récupération depuis Forgejo et Zot relève de la construction de sample-app. Écart connu : le dépôt Forgejo de J2 (`poc/sample-app`) diffère de cet arbre par `web/package.json` et `web/package-lock.json` ;
  - `go build` (options de la brique 04) sous `unshare -U -r -n`, créé sans privilège : le processus n'a que `lo` ; Zot est joignable depuis le pod (témoin positif), injoignable dans l'espace réseau. La coupure est posée avant la compilation : elle ne dépend pas de la fenêtre de kube-router relevée en J6 ;
  - **binaire `e3749c68…` en 27 s, identique à celui de la brique 03 et de l'image `3a7ca1b1`** ; fermeture vide : `github.com/go-chi/chi/v5@v5.2.3` introuvable ; proxy réseau (Zot) : `network is unreachable`.
- **Image sample-app assemblée sans exécution** (tar GNU en `ustar`, `crane`), deux fois depuis deux répertoires : **même image `c9244139…`**. Face à `3a7ca1b1` :
  - même binaire, même taille de tar ; 18 octets diffèrent, tous dans l'en-tête du fichier : `devmajor` et `devminor` (vides chez GNU tar, zéros octaux chez BuildKit, écart relevé en exploratoire avant la prédiction) et la somme de contrôle qui en découle. D'où un `diff_id` différent ;
  - configuration identique, hors `created` et historique : `User`, `Env`, `Entrypoint`, `WorkingDir` et la plateforme ont été fixés comme la référence ; `created` vaut `0001-01-01` chez crane (date nulle de Go, que crane 0.20.6 ne permet pas de fixer) et `1970-01-01` chez BuildKit. **Premier passage démenti sur ce point** ([`voie-d-assembler-premiere-prediction.log`](resultats/voie-d-assembler-premiere-prediction.log)), prédiction corrigée ;
  - compression : niveau rapide chez crane (octet XFL `04`), niveau par défaut chez BuildKit (`00`) ;
  - **digest différent** : l'image est reproductible par elle-même, mais pas identique à celle de BuildKit. Un replay (brique 10) devra utiliser le même assembleur, ou comparer contenus et `diff_id`.
- **Ce que coûterait la voie D** :
  - santé des outils : crane (go-containerregistry) est absent du doc 04, et ko y est « à surveiller, hors chemin critique ». Les adopter les ferait passer sur le chemin critique, ce qui demande d'abord un verdict du doc 04 ;
  - portée : Go seulement, et des images sans `RUN` qui installe des paquets ; chaque écosystème demanderait son assemblage ; aucun Dockerfile ;
  - code de plateforme : le tar déterministe, les appels à crane et l'enveloppe `unshare` deviennent du code maintenu par la plateforme ;
  - le privilège ne disparaît pas de la plateforme : mock exige root, et l'ADR 0001 prévoit Kata privilégié pour mock, sbuild et les images. La voie D réduit le privilège des images Go, elle ne le supprime pas ;
  - elle remet en cause l'issue de la grille B de l'ADR 0000 (Hermeto + BuildKit), figée : décision du propriétaire.

**Décision du propriétaire (30/10/2026) : voie A**, après la mesure des voies A et D sur sample-app. Les images se construisent avec BuildKit en root dans un pod Kata privilégié, la VM servant de frontière avec le nœud (modèle de base de l'ADR 0001). Elle remplace « BuildKit rootless dans un pod Kata » (option C de J4), impossible sous Kata avec cette configuration. Conséquences :
- l'exemption Pod Security de la RuntimeClass `kata` reste en place ; Kyverno (`pods-isolation`, zones) reste la garde des pods Kata ;
- l'état de BuildKit va sur un tmpfs de l'invité (`emptyDir` en mémoire), compté dans la mémoire du pod et de la VM : 1,7 Go après deux constructions de sample-app ;
- le critère de J7 reste le digest `3a7ca1b1` ;
- la voie B (`--xattr`) n'est pas poursuivie ; les mesures de la voie D restent archivées comme alternative sans privilège pour les images Go.

**Construction de sample-app dans un PipelineRun, par la voie A** ([`construction.sh`](construction.sh), tâches [`construire-image`](politique/taches/construire-image.yaml) et [`publier-image`](politique/taches/publier-image.yaml), pipeline [`sample-app`](politique/taches/sample-app.yaml)). Cette première version de `construire-image`, qui tirait ses entrées elle-même, est remplacée par la construction sans sortie réseau (option 3, plus bas). Choix du propriétaire du 30/10/2026, sur trois questions :
- **tâche de push séparée** : la tâche Kata privilégiée écrit l'image en tar OCI dans un workspace (PVC), et une tâche runc restreinte la pousse. L'identifiant d'écriture n'entre jamais dans la VM où s'exécutent les `RUN` ;
- **compte Zot `poc-images`**, accord pour modifier Zot : création seulement, par digest, dans `builds/**`, sous une condition CEL de Zot v2.1.22 (`req.referenceType != "tag"`, lue dans `pkg/api/authz.go`). Le compte ne peut écrire ni tag, donc ni `.sig` ni `.att`, ni mise à jour, ni suppression. C'est le point « si Zot le permet » laissé ouvert en J6. Son mot de passe vit dans un secret `zot-images` de `builds`, que seule monte la tâche signée `publier-image`. Kyverno refuse déjà un secret en `podTemplate` ou en workspace (test 2), et l'opérateur ne peut pas créer de pod dans `builds` ;
- **`web/dist` tiré de Zot par digest** : c'est la sortie de la brique 03. Node reste hors de la chaîne, comme en brique 04 (2c, brique 11).

| Étape | Mesure |
|---|---|
| `compte` ([journal](resultats/construction-compte.log)) | `stockage.sh zot` rejoué avec le 4e compte, Zot redémarré, politique relue dans son journal. `poc-images` écrit par digest dans `builds/essai-images` (deux fois, puis par `PUT` direct : 201). Refus 403 avec le motif de la condition : tag, tag `sha256-….att`, digest avec `?tag=`. Refus 403 aussi hors de `builds/` et pour une suppression. Secret `zot-images` et ConfigMap `ca-poc` (CA publique) appliqués dans `builds` |
| `entrees` ([journal](resultats/construction-entrees.log)) | Arbres de la brique 03 conformes aux empreintes de `voie-d.sh`. Fermeture poussée par `closure.sh` (brique 03 : un fichier par couche, 8 couches) et `web/dist` (même format, 2 couches), chacune deux fois : **même digest** (`0ab5a507…`, `47f72275…`, épinglés). Relues en lecture anonyme : mêmes chemins et contenus |
| `taches` ([journal de la première version](resultats/construction-taches-premiere-version.log)) | Les deux tâches sont signées une fois et versionnées (`*.signee.yaml`), et leurs digests sont ajoutés à la liste revue. tkn v0.46.2 conserve les résultats objets, les volumes (dont l'`emptyDir` en mémoire) et le contexte privilégié. La pipeline est signée à chaque passage : elle désigne ses tâches, la fermeture, `web/dist` et le dépôt d'image par digest, que le créateur du PipelineRun ne peut pas changer. Bundles reproductibles (même digest d'une poussée à l'autre) |
| `constat_cm` ([journal](resultats/construction-constat_cm.log)) | Voir le constat ci-dessous |
| `construire` ([journal de la première version](resultats/construction-construire-premiere-version.log)) | PipelineRun du gabarit en service : pipeline remplacée, commit `6391fd43` de `main`, workspace en PVC, `runtimeClassName: kata` pour la seule tâche `construire` (`taskRunSpecs`, gabarit de pod recopié). **Réussi en 65 s** (construire 59 s, dont 30 s de BuildKit ; publier 6 s). Trusted Resources vérifie la pipeline et les deux tâches. Pod affinity assistant admis (`restricted`, zone build). Pod de construction sous Kata sur `sc-build`, QEMU en `-smp 3 -m 6176M` (limites de la seule étape `construire`, prédit). Étapes `sources` et `entrees` en UID 65532, `construire` privilégiée. Arbre du commit `30e808ff…` (celui de J2). **Image `3a7ca1b1…`**, la même qu'en brique 04 et que `buildkit.sh sample_app` : l'écart `web/package*.json` du dépôt ne touche pas l'image, qui ne contient que le binaire. tmpfs de BuildKit : 1,1 Go. Push par `poc-images` (201 dans l'audit de Zot), puis deux `.att` par `poc-build` (TaskRun `publier` et PipelineRun). Chains signe les deux TaskRuns et le PipelineRun. **Même PipelineRun sans `runtimeClassName`** : pod de construction refusé (`PodAdmissionFailed`, Pod Security `restricted` : `privileged`), `publier` jamais lancé, aucune écriture de `poc-images` |
| `provenance` ([journal de la première version](resultats/construction-provenance-premiere-version.log)) | La provenance du PipelineRun est vérifiée par cosign avec la clé de Chains, retrouvée par son `invocationId`, et une autre clé est refusée. Contenu : buildType `slsa-tekton`, sujet `builds/sample-app@3a7ca1b1`. **`resolvedDependencies`** : pipeline et deux tâches (bundles par digest, TaskRuns en contenu), images d'étape (BuildKit, outils), `git+https://…/workspace/sample-app.git` en `sha1:6391fd43…`, fermeture, `web/dist` et image de build par digest. Elles sont déclarées par `CHAINS-GIT_URL`/`CHAINS-GIT_COMMIT` et par des résultats objets `*ARTIFACT_INPUTS`, noms lus dans le code de Chains v0.29.9. L'affirmation de la brique 03 (« ce digest entre dans `resolvedDependencies` ») est prouvée sur une vraie provenance. **`runtimeClassName: kata` est signé deux fois** : dans les paramètres externes (`taskRunSpecs`) et dans le TaskRun `construire` en contenu. C'est une donnée pour l'option (c) des `internalParameters` |

- **Constat : sous Kata 4.3.1 (runtime-rs), une ConfigMap partagée entre conteneurs disparaît dès que l'un d'eux se termine.**
  - Mesure : deux conteneurs d'un pod Kata montent la même ConfigMap. Quand le premier sort, le second ne la lit plus (lien `ca.crt` orphelin). Témoin : il la lit si le premier reste en vie. Un `emptyDir` sur disque survit.
  - Portée pour Tekton : les étapes se terminent l'une après l'autre, si bien qu'une ConfigMap partagée entre étapes n'est lisible que par la première. Le cas d'un secret partagé entre étapes n'est pas mesuré.
  - Contournement : la CA n'est montée que dans la première étape, qui la recopie dans l'`emptyDir` partagé.
  - Rien de trouvé dans les issues de kata-containers (recherche du 30/10/2026). Aucune issue amont sans accord du propriétaire.
- **Premiers passages** ([archive](resultats/construction-construire-premiers-passages.log)) :
  - shebang `/bin/sh` absent de l'image d'outils (`sh` est dans `/busybox`) ;
  - CA perdue après la première étape (constat ci-dessus) ;
  - construction réussie (`3a7ca1b1`), mais contrôle de QEMU mal découpé (`-m 6176M,slots=10,maxmem=9950M`). L'étape a été relancée entière.

  À chaque correction d'une tâche, nouvelle signature et liste revue mise à jour : les digests intermédiaires restent dans Zot, hors de la liste.
- **Limites et garde-fous** :
  - le privilège ne s'obtient que sous Kata : sans `runtimeClassName`, Pod Security refuse le pod, et Kyverno (`pods-isolation`) le refuserait aussi (cas d'admission de J6) ;
  - la RuntimeClass est un choix du créateur du PipelineRun, signé dans la provenance mais pas imposé par la pipeline : la porte devra l'exiger (option (c) des `internalParameters` ; fait en J8, règle `porte.construction_kata`) ;
  - `poc-images` peut créer n'importe quel manifeste par digest dans `builds/**`, y compris un référent OCI 1.1. Non mesuré : la porte devrait le refuser, faute de provenance signée par Chains ; elle n'a pas été rejouée sur `builds/sample-app` (J8) ;
  - les deux `.att` (TaskRun `publier` et PipelineRun) sont écrits à 3 s d'intervalle, ce qui reproduit la situation du constat majeur de J4 : une écriture concurrente du tag peut perdre une enveloppe. Ici, aucune ne l'a été (4 enveloppes sur deux passages). L'étape `provenance` exige l'enveloppe du PipelineRun, et un rejeu qui rencontre la course échouerait ;
  - le Dockerfile vient de la plateforme (brique 04), écrit dans le script de la tâche signée, et son empreinte est contrôlée dans le pod ;
  - le dépôt n'en fournit pas. Les `RUN` d'un Dockerfile d'application tourneraient en root dans l'invité, isolés par le bac à sable de BuildKit, et la VM reste la frontière.
- **Contrôles de J6 adaptés** :
  - `politique.sh declencheurs` exige « aucun secret dans `builds` hors `zot-images` » ;
  - `couverture` (horodatage) lit aussi `builds/sample-app`, qui porte le même digest `3a7ca1b1`. Mesuré : 27 enveloppes, 27 bundles, aucun orphelin.

  `bundle`, `signe`, `listee` et `arbre` sont passées dans `commun.sh`, sans changement.
- **Non fait, décision séparée** : le gabarit en service (`declencheurs`) désigne toujours la pipeline d'essai de J6. Le basculer vers `sample-app` changerait les attentes de `declencheurs`, de la porte et du rattrapage. **Basculé le 01/11/2026** (décision du propriétaire, voir « Bascule du gabarit » de J8).

**Réseau des pods Kata : NetworkPolicy de kube-router** ([`kata.sh`](kata.sh) `reseau`, [`kata-reseau-kube-router.log`](resultats/kata-reseau-kube-router.log), politique de mesure [`kata/sonde-reseau.yaml`](kata/sonde-reseau.yaml)). Suite de J7 : la fenêtre de démarrage relevée en J6 et la trace du test 6, mesurées sur des pods Kata. La prédiction est écrite avant chaque passage. La politique ne sélectionne que les pods de mesure de `builds`, avec une seule sortie, Forgejo, par adresse. Elle est retirée en fin d'étape, règles de kube-router comprises.
- **État de départ** : aucune NetworkPolicy dans `builds` au moment de la mesure. Le mécanisme du test 6 n'existait pas encore pour les constructions ; depuis, l'option 3 a posé `construction-sans-sortie` (voir « Construction sans sortie réseau »).
- **Fenêtre de démarrage sur `sc-build`** (sonde de J6, trois essais runc et trois essais Kata, alternés ; quatre passages : [premier](resultats/kata-reseau-premiere-prediction.log), [deuxième](resultats/kata-reseau-deuxieme-passage.log), [troisième](resultats/kata-reseau-troisieme-passage.log), [quatrième](resultats/kata-reseau-kube-router.log), ce dernier une fois `construction-sans-sortie` posée) : prédiction conforme, **Kata ne ferme pas la fenêtre**.
  - runc : Zot (interdit) joignable à la première tentative, de 0 à 10 ms après le lancement du conteneur, puis fermé à 500 ms, dans 11 essais sur 12 ; dans le douzième (quatrième passage), joignable deux fois, jusqu'à 500 ms, comme en J6 sur `sc-confiance` (510 ms une fois) ;
  - Kata : Zot joignable deux fois, jusqu'à 540 à 570 ms, puis fermé vers 1,1 s, dans les 12 essais. Le conteneur démarre 3 à 4 s après la création du pod, contre 0 à 1 s sous runc.
  - La VM retarde le conteneur, pas la règle : kube-router ne pose celle-ci qu'une fois l'IP du pod publiée.
- **Une fois la règle posée**, sous runc comme sous Kata :
  - Forgejo seul est ouvert ;
  - Zot, le SSH de `sc-stockage`, l'API (nœud et service), le kubelet local et celui de `sc-confiance` sont fermés.

  La sortie de l'invité passe par la veth du pod sur `sc-build`, où kube-router filtre.
- **Trace NFLOG** (groupe 100, lue sur `sc-build`) : chaque SYN refusé y figure avec l'IP du pod, sous Kata comme sous runc. Il y figure **deux fois** :
  - par la règle de journalisation de la chaîne de la politique (préfixe `DROP by policy builds/sonde-reseau-j7`) ;
  - puis par celle de la chaîne du pod, avant le `REJECT`.

  La première prédiction (une ligne par SYN) est démentie et archivée ([`kata-reseau-premiere-prediction.log`](resultats/kata-reseau-premiere-prediction.log)). Chaque règle a son propre plafond (10 par minute, rafale de 10), mais celle de la politique, qui porte le préfixe, est commune à tous les pods qu'elle sélectionne : seule celle du pod lui est propre. Avec plusieurs pods de build sous une même politique, un pod peut donc épuiser la trace nommée des autres. La trace d'une tentative répétée est partielle.
- **Constat majeur : un pod Kata privilégié contourne la NetworkPolicy en usurpant une adresse source.**
  - **Essai** : le pod de mesure a la posture de la tâche `construire` (privilégié, root, donc `NET_ADMIN` dans l'invité). Il ajoute à son `eth0` une adresse inutilisée du sous-réseau des pods de `sc-build` (`10.42.1.250`). Il a été contrôlé avant que cette adresse n'est ni réservée par l'IPAM ni portée par un pod.
  - **Résultat** : avec cette adresse, Zot, le SSH de `sc-stockage`, l'API et le kubelet local sont joignables. Une requête en clair à Zot obtient la réponse de son serveur TLS (`HTTP/1.0 400 Bad Request`) : l'échange passe dans les deux sens.
  - **Témoin** : dans le même pod, avec son IP, Zot reste refusé, avant comme après, et le refus est journalisé.
  - **Cause relevée** : kube-router (k3s v1.35.9) ne rattache un paquet à la chaîne d'un pod que par l'IP de ce pod (`-s <IP>/32` dans `KUBE-ROUTER-FORWARD` et `KUBE-ROUTER-INPUT`, soit 10 règles pour ce pod). Aucune règle ne mentionne l'adresse usurpée : elle ne passe par aucune politique.
  - **Rien d'autre ne l'arrête** : `rp_filter` vaut 2 (mode lâche) sur `cni0`, et aucun filtre ne contrôle l'adresse source sur le pont. L'invité répond à l'ARP de `cni0` pour l'adresse ajoutée, et la réponse revient (SYN-ACK capturés sur la veth du pod).
  - **Aucune trace** : ni dans NFLOG, ni dans les règles. Le test 6 tel qu'il est prévu, qui repose sur NFLOG, ne verrait rien.
  - **Sous Cilium** (option 1b, mesuré le 30/10/2026) : la même usurpation est refusée, motif `INVALID_SOURCE_IP` dans Hubble (voir « Mesure de Cilium »).
  - **Témoins sans `NET_ADMIN`** : un pod Kata restreint (posture de la voie D) et un pod runc restreint (posture de `publier`) ne peuvent ni ajouter l'adresse (`Operation not permitted`), ni y lier une connexion (`Cannot assign requested address`). Le contournement tient au privilège dans l'invité, pas à Kata.
  - **Portée** : dans la voie A, le root de l'invité, ce sont le script de la tâche signée et `buildkitd`.
    - Les `RUN` d'un Dockerfile tournent dans le bac à sable de BuildKit, avec ses capacités par défaut, qui n'ont pas été mesurées ici.
    - Lecture, non mesurée : la voie A fait de la VM la frontière, donc tout code qui sort du bac à sable atteint le root de l'invité, et avec lui ce contournement.
  - **Recherche amont** (30/10/2026) : aucun avis ni aucune issue ne décrit ce contournement. Ont été lus :
    - les avis de sécurité de kube-router, de k3s et de flannel ;
    - les issues de kube-router et de k3s, cherchées avec « spoof », « source IP », « anti-spoofing », « NET_ADMIN » et « ip spoofing » ;
    - celles de flannel, cherchées avec « spoof », « ip spoofing » et « source address ». La n° 961 porte sur le tunnel IPIP depuis des hôtes distants, pas sur les pods.

    Aucune issue n'est ouverte sans accord.
- **Conséquences pour le test 6 (J8)**, constats :
  - une NetworkPolicy s'applique à un pod, pas à une étape, et les étapes d'une tâche partagent le réseau du pod. Or `construire` tire ses sources de Forgejo et ses entrées de Zot, et BuildKit tire l'image de build de Zot pendant l'étape de construction elle-même. « Egress = 0 pendant l'étape de build » n'est donc pas exprimable par une NetworkPolicy sur ce pod ;
  - la fenêtre de démarrage reste ouverte sous Kata ;
  - depuis le root de l'invité, l'usurpation contourne la politique sans trace.

  Options soumises au propriétaire avant J8 : voir le bloc suivant (anti-usurpation côté nœud, voie D pour les images Go, tâche de construction sans sortie).

**Contrôle de sortie de la zone build : options soumises au propriétaire** (30/10/2026, après la mesure du réseau des pods Kata ; rien n'est modifié sur `sc-build`). Décisions du propriétaire du 30/10/2026 : option 3 faite (voir « Construction sans sortie réseau »), puis option 1b, Cilium, mesurée et gardée (voir « Mesure de Cilium »).

Faits sur lesquels elles reposent :
- **Seule sortie pendant la construction** : l'unique `RUN` du Dockerfile de la brique 04 est déclaré `--network=none` (lu dans le Dockerfile). La chaîne d'outils Go qui compile l'application (`go build`) n'a donc pas de réseau dans BuildKit. Aucun code de l'application ne s'exécute pendant la construction. Ce confinement n'est pas mesuré ici. Pendant l'étape `construire`, la seule sortie est celle de `buildkitd`, qui tire l'image de build depuis Zot, et c'est du code de la plateforme.
- **Qui peut usurper** : l'usurpation exige `NET_ADMIN` dans l'espace réseau du pod, dans l'invité (mesuré : refusée sans). En voie A, elle est à la portée du root de l'invité : le script de la tâche, `buildkitd`, ou un code qui sortirait du bac à sable de BuildKit.
- **Pas de seccomp dans l'invité** (mesuré en J7) : un code non privilégié y fait face à tout le noyau de l'invité. Lecture, non mesurée : une élévation au root de l'invité y est plus facile qu'avec seccomp.
- **Le privilège reste nécessaire ailleurs** : mock exige root, et l'ADR 0001 prévoit Kata privilégié pour mock, sbuild et les images. La voie D ne couvre que les images Go.
- **Aucune NetworkPolicy dans `builds`** au moment de la mesure. Depuis, l'option 3 a posé `construction-sans-sortie`.

Options :
1. **Voie A avec anti-usurpation côté nœud.** Elle traite l'usurpation pour toute la zone build, mock et sbuild compris.
   - **1a. kube-router amont, v2.10.0 ou plus, en seul contrôleur de politiques, flannel conservé.**
     - **Versions** : k3s v1.35.9 embarque kube-router v2.6.3-k3s1 (lu dans son `go.mod`), et c'est encore le cas en v1.36.5 et en v1.37.1. La dernière version amont est la v2.11.2 du 22/10/2026.
     - **Le mécanisme** : la v2.10.0 ajoute `--netpol-default-deny` (notes de version, guide et page de dépannage, lus au tag v2.11.2). Des REJECT de rattrapage, dans `KUBE-NWPLCY-TAIL`, refusent tout trafic depuis ou vers le CIDR des pods du nœud quand l'IP en cause n'est pas dans l'ipset des pods déjà programmés.
     - **Condition** : le `podCIDRs` du nœud doit être renseigné. Relu : `10.42.1.0/24` pour `sc-build`.
     - **Annoncé par la documentation** : la fenêtre de démarrage se ferme (échec fermé au lieu d'ouvert).
     - **Lecture du mécanisme, non mesurée** : une adresse inutilisée du CIDR local (`10.42.1.250`) serait refusée, puisqu'elle est absente de l'ipset. En revanche, ne seraient pas couverts :
       - l'IP d'un autre pod du nœud, dont la chaîne s'appliquerait ;
       - une source hors du CIDR local (autre nœud, adresse externe), que `rp_filter` en mode lâche laisse sortir, en sens unique puisque la réponse ne revient pas. Passer `rp_filter` en strict sur `cni0` serait un changement système, à mesurer.
     - **Coûts** :
       - **doc 04** (évaluation du 30/10/2026, mêmes journaux que Cilium) : « À surveiller ». Bus factor de 2 : deux fusionneurs font 96 des 100 dernières fusions, et les employeurs ne sont pas vérifiables, hormis Mirantis. L'image est signée sans clé et vérifiée, avec une identité relevée dans le workflow au tag. La provenance SLSA v1 des binaires est vérifiée, mais l'image, celle qu'on déploierait, n'a **aucune provenance**, comme celles de Cilium ;
       - k3s avec `--disable-network-policy`, plus un DaemonSet kube-router en pare-feu seul (`daemonset/kube-router-firewall-daemonset.yaml` dans son dépôt), dont l'image est copiée dans Zot et vérifiée ;
       - réglages du server k3s modifiés, puis rejeu de J1 à J7 ;
       - le comportement de NFLOG est à revérifier sur la version amont, et la piste à mesurer avec `kata.sh reseau`.
   - **1b. Contrôleur réseau qui vérifie l'adresse source.**
     - **Cilium** ([documentation stable, annotations de pod](https://docs.cilium.io/en/stable/network/pod-annotations/)) : par défaut, Cilium vérifie que les paquets d'un pod portent l'IP du pod comme source, ce qui empêche l'usurpation. Le désactiver demande deux annotations : une sur l'espace de noms, posée par un administrateur, puis une sur le pod. Son [guide Kata](https://docs.cilium.io/en/stable/network/kubernetes/kata/) signale des limites de MTU et demande `socketLB.hostNamespaceOnly=true`. Deux fonctions documentées serviraient le test 6 :
       - le filtrage de sortie par nom (`toFQDNs`), avec une règle DNS et le proxy DNS de l'agent ([doc](https://docs.cilium.io/en/stable/security/dns/)) ;
       - les flux refusés et leur motif dans Hubble (`hubble observe --verdict DROPPED`, « Policy denied », [doc](https://docs.cilium.io/en/stable/observability/hubble/hubble-cli/)).
     - **Calico** ([référence de FelixConfiguration, 3.33](https://docs.tigera.io/calico/latest/reference/resources/felixconfig)) : `workloadSourceSpoofing` décide si un pod peut envoyer depuis une autre adresse grâce à l'annotation `allowedSourcePrefixes`. Il vaut `Disabled` par défaut. Le refus par défaut d'une source usurpée n'est écrit explicitement que dans une page en projet ([tigera/docs#2613](https://github.com/tigera/docs/pull/2613)).
     - **Santé** :
       - **Cilium**, évalué au doc 04 le 30/10/2026 ([`sante-reseau.sh`](sante-reseau.sh), [relevés](resultats/sante-reseau-releves.log), [signatures](resultats/sante-reseau-signatures.log)) : « À surveiller, chemin critique ».
         - Manquent : toute provenance pour les images, et un Scorecard de 6,0, exactement au seuil. Isovalent (Cisco) est l'éditeur dominant.
         - Images `cilium` et `operator-generic` v1.20.4 signées sans clé et vérifiées par cosign avec l'identité documentée ; l'identité d'un autre tag est refusée (témoin).
         - Activité : 1 685 commits en 90 jours, 16 fusionneurs, DCO, 44 avis publiés.
       - **Calico** n'est pas évalué. Relevé préliminaire, qui n'est pas un verdict : Scorecard 6,2, Signed-Releases 0, v3.33.0 du 01/10/2026.
       - **flannel**, qu'embarque k3s v1.35.9 (v0.28.4), n'est pas évalué non plus (Scorecard 8,7).
     - **Coûts** :
       - plan de sortie inscrit au doc 04 (§6), le projet étant « À surveiller » sur le chemin critique ;
       - k3s avec `--flannel-backend=none` et `--disable-network-policy` (documentation de k3s), donc réinstallation du réseau du cluster et rejeu de J1 à J7 ;
       - à mesurer avec le même essai (`kata.sh reseau`) : la compatibilité avec le réseau de Kata et le refus de l'usurpation depuis un invité ;
       - la trace du test 6 change (journaux de flux du contrôleur au lieu de NFLOG).
   - **1c. Règle maison sur le nœud** : n'accepter sur la veth d'un pod que l'adresse de ce pod (nftables ou iptables sur `sc-build`), tenue à jour par un contrôleur à écrire. C'est de l'outillage maison, comme celui écarté en J4, et un changement système sur `sc-build`.
2. **Voie D pour les images Go.**
   - **Mesuré** : sans `NET_ADMIN`, l'usurpation est refusée (pod Kata restreint), et la compilation tourne sous `unshare -n`, sans réseau.
   - **Reste**, en lecture non mesurée : une élévation dans l'invité, qui n'a pas de seccomp, rouvrirait l'usurpation.
   - **Coûts déjà consignés** (voir « Ce que coûterait la voie D ») :
     - crane est hors du doc 04 ;
     - Go seulement, et du code de plateforme à maintenir ;
     - elle remet en cause l'issue de la grille B de l'ADR 0000, qui est figée ;
     - le digest diffère de `3a7ca1b1` (`c9244139`), donc le critère de J7 serait à changer.
   - **Limite** : elle ne règle rien pour mock et sbuild, qui restent privilégiés. L'option 1 resterait nécessaire pour eux.
3. **Tâche de construction sans sortie, dans les deux cas**, pour que le test 6 porte sur quelque chose. **Retenue par le propriétaire (30/10/2026) et faite** : voir « Construction sans sortie réseau ».
   - **Principe** : une tâche runc restreinte tire dans le workspace les sources, la fermeture, `web/dist` et l'image de build (en layout OCI). La tâche `construire` n'a alors plus aucune sortie, et une NetworkPolicy deny-all peut viser ses seuls pods. Le label à sélectionner était à vérifier : c'est `tekton.dev/task`, fixé par le contrôleur au nom de la tâche signée (mesuré).
   - **Ce que dit la documentation** : BuildKit v0.34.1 accepte une image de build fournie en layout OCI local (`--oci-layout builder=<répertoire>` et `--opt context:builder=oci-layout://builder@sha256:…`, lu dans `docs/reference/buildctl.md` au tag).
   - **Mesuré** : le digest reste `3a7ca1b1`, comme prédit (l'image finale part de `scratch` et ne contient que le binaire).
   - **Fenêtre de démarrage** : relevé, l'étape `construire` démarre 2 s après le premier conteneur du pod (horodatages à la seconde, donc entre 1 et 3 s, face à une fenêtre qui se ferme vers 1,1 s : non tranché).
   - **Coûts** : aucun changement système, seulement les tâches resignées, la liste revue et la pipeline. La trace du test 6 reste NFLOG (deux lignes par refus, plafond partagé par politique).
   - **Limite** : seule, elle ne suffit pas en voie A, car une politique deny-all reste contournable par usurpation depuis le root de l'invité.

**Construction sans sortie réseau** (option 3 du contrôle de sortie, choix du propriétaire du 30/10/2026). Fichiers : politique [`construction-sans-sortie.yaml`](politique/construction-sans-sortie.yaml), tâches [`preparer-entrees`](politique/taches/preparer-entrees.yaml) et [`construire-image`](politique/taches/construire-image.yaml), pipeline [`sample-app`](politique/taches/sample-app.yaml). Journaux, sous kube-router : [`buildkit-sans_reseau-kube-router.log`](resultats/buildkit-sans_reseau-kube-router.log), [`construction-taches-kube-router.log`](resultats/construction-taches-kube-router.log), [`construction-construire-kube-router.log`](resultats/construction-construire-kube-router.log), [`construction-provenance-kube-router.log`](resultats/construction-provenance-kube-router.log). Les journaux sans suffixe montrent le rejeu sous Cilium. Prédictions écrites avant, toutes conformes.
- **Mesure autonome** (`buildkit.sh sans_reseau`), dans des pods Kata privilégiés, sous la vraie politique :
  - **témoins**, sortie testée 4 s après le lancement : sans le label, Zot et Forgejo sont joignables ; avec `tekton.dev/task=construire-image`, les deux sont refusés ;
  - **layout OCI de l'image de build**, produit par `oras cp --to-oci-layout` : index qui désigne `d50ae575`, 3 blobs, 73 Mo, sha256 de chaque blob contrôlé dans le pod ;
  - **image de build tirée de Zot** (`docker-image://`) : échec, la résolution DNS étant refusée (la politique coupe aussi le DNS) ;
  - **image de build en layout OCI** (`oci-layout://`) : réussite en 29 s, image **`3a7ca1b1`**, binaire `e3749c68`.
- **Mise en œuvre** :
  - **`preparer-entrees`** (pod runc restreint) : elle tire dans le workspace les sources de Forgejo, la fermeture, `web/dist` et l'image de build en layout OCI, puis déclare ces entrées à Chains.
  - **`construire-image`** (pod Kata privilégié) : aucune de ses étapes ne joint le réseau. Elle contrôle l'index du layout et le sha256 de chaque blob, et BuildKit n'a aucune configuration de registre.
  - **`publier-image`** : inchangée (`d21931f3`).
  - **Liste revue** : `construire-image` `403ccbd8` remplace `c7e8b275`, qui en est retirée ; `preparer-entrees` `2070d601` y entre. Une première signature par `SIGNER=1` avait aussi resigné `publier-image`, dont le gabarit n'a pas changé ; sa signature versionnée est restaurée.
- **Sélection des pods** :
  - La politique sélectionne le label `tekton.dev/task`. Le contrôleur de Tekton v1.15.5 le réécrit au nom de la tâche résolue, celui du bundle signé : c'est lu dans `taskrun.go`, puis mesuré.
    - Le créateur impose `tekton.dev/task: autre` par `taskRunSpecs[].metadata` : le pod garde `construire-image`.
    - Un autre label du créateur, lui, arrive bien jusqu'au pod.
  - À l'inverse, `taskRunSpecs[].metadata` l'emporte sur `tekton.dev/pipelineTask` (lu dans `pipelinerun.go`, non mesuré) : ce label n'est pas un sélecteur sûr.
  - **Invariant d'union**, contrôlé par `construction.sh` : une seule politique sélectionne les pods de `construire-image`, et aucune politique de `builds` n'autorise de trafic. Les NetworkPolicy s'additionnent : une règle permissive sur un label que le créateur peut poser rouvrirait la sortie.
- **Résultats** du PipelineRun (gabarit en service, commit `6391fd43`) : réussi.
  - Trusted Resources vérifie la pipeline et les trois tâches ; Chains les signe.
  - QEMU tourne en `-smp 3 -m 6176M`.
  - L'image est **`3a7ca1b1`**, l'arbre `30e808ff`, et le push est fait par `poc-images`.
  - L'étape `construire` démarre 2 s après le premier conteneur du pod. Les horodatages étant à la seconde, l'écart réel est compris entre 1 et 3 s, alors que la fenêtre mesurée se ferme vers 1,1 s : la mesure ne permet pas de conclure que l'étape démarre après la fenêtre (prédiction non tranchée). Les premiers conteneurs du pod exécutent le code de Tekton.
- **Témoins** :
  - **Ancienne pipeline** : `construire-image` `c7e8b275` est relue dans l'historique git au commit `b77ff6b`, et son bundle est identique. Elle échoue fermée à l'étape `sources` (« Could not resolve host ») ; `publier` n'est jamais lancée et `poc-images` n'écrit rien.
  - **Sans Kata** : `preparer` réussit, le pod de construction est refusé par Pod Security, et rien n'est poussé.
- **Provenance** : 8 enveloppes valides, aucune perdue sur le tag `.att`, dont une pour le PipelineRun.
  - `resolvedDependencies` contient le commit, la fermeture, `web/dist` et l'image de build, désormais déclarés par `preparer-entrees`, ainsi que les trois tâches.
  - `runtimeClassName: kata` est signé, et une autre clé est refusée.
- **Limites** :
  - **Usurpation** : la politique ne tient pas face à l'usurpation d'adresse depuis le root de l'invité (mesuré, « Réseau des pods Kata »). Or `construire` reste privilégiée. L'option 1 (anti-usurpation côté nœud) reste donc ouverte.
  - **Confiance dans le workspace** (PVC local-path, en 0777 sur `sc-build`, constat de J3) : il est écrit par la tâche signée du même PipelineRun. La construction contrôle le layout de l'image de build, pas les sources ni la fermeture, que git et oras ont vérifiées à l'entrée.
  - **Sorties des autres tâches** : `preparer-entrees` et `publier-image` gardent leurs sorties, car aucune politique ne les sélectionne.
  - **Nom dans le journal** : BuildKit y désigne l'image de build comme `docker.io/library/builder@sha256:…`. C'est le nom local du contexte, sans effet sur l'image.
  - **Enveloppes accumulées et liste revue** :
    - `builds/sample-app@3a7ca1b1` porte 8 enveloppes, dont les 4 premières citent `construire-image` `c7e8b275`, retirée de la liste revue. La construction étant reproductible, chaque version de tâche ajoute ses enveloppes au même digest, et Zot interdit leur suppression.
    - **Lu dans Conforma v1.0.28** (`policy/release/lib/attestations.rego` au commit `ebd3fbd2` de la porte) : les règles, `trusted_task` comprise, n'évaluent que la dernière attestation de PipelineRun en SLSA v1, choisie par sa date de fin. Il faut en outre que toutes ces attestations portent une date. Les anciennes enveloppes ne devraient donc pas faire refuser `3a7ca1b1` tant que la plus récente vient de la version en service.
    - Non mesuré : la porte n'a pas été rejouée sur `builds/sample-app` (J8).
    - État sous kube-router. Le cluster recréé de zéro sous Cilium (Zot compris) ne garde que 2 enveloppes sur `3a7ca1b1`, sans `c7e8b275` ([`construction-provenance.log`](resultats/construction-provenance.log)). L'ordre des attestations est mesuré au test 7, sur des témoins et sur `builds/essai-webhook`.

**Option 1b : plan de mesure de Cilium** (préparé le 30/10/2026 à la demande du propriétaire, puis accordé et mesuré le même jour : voir « Mesure de Cilium » ; les écarts au plan y sont consignés).

Vérifié pour préparer le plan, sans rien installer :
- **Chart** : `quay.io/cilium/charts/cilium:1.20.4` en OCI (manifeste `712e1f65`). Sa couche `505abff8` est le digest publié dans `helm.cilium.io/index.yaml`. Il est signé sans clé et vérifié par cosign avec l'identité relevée, `cilium/cilium/.github/workflows/release.yaml@refs/heads/main`. Ce workflow est lancé depuis `main` et non depuis le tag : l'identité est moins liée à la version que celle des images.
- **Images**, épinglées par digest dans le chart (`useDigest: true`) :
  - `cilium` `20fe92e4` (amd64 `fa56fecd`, 256 Mo compressés) et `operator-generic` `7a7a3489` (amd64 `77a9b437`, 36 Mo) : signatures vérifiées au doc 04 ;
  - `cilium-envoy` `547ab45f` (amd64 `401bc8f7`, 78 Mo) : signée par `cilium/proxy/.github/workflows/build-envoy-images-release-base.yaml@refs/heads/v1.39`, identité relevée par un refus volontaire. Elle vient du dépôt `cilium/proxy`, que le doc 04 n'évalue pas ;
  - ces digests sont ceux des **index** multi-plateformes (amd64 et arm64), et le chart y fait référence (`…:v1.20.4@sha256:20fe92e4…`). Une archive qui ne contient que le manifeste amd64 ne satisfait donc pas cette référence ;
  - Hubble relay et UI, clustermesh et certgen ne servent pas.
- **k3s** : le server doit être lancé avec `--flannel-backend=none` et `--disable-network-policy` (guide Cilium pour k3s, documentation de k3s).
  - Chemins CNI de k3s, relevés sur `sc-build` : `/var/lib/rancher/k3s/data/cni` et `/var/lib/rancher/k3s/agent/etc/cni/net.d`. Ils diffèrent des défauts du chart (`/opt/cni/bin`, `/etc/cni/net.d`).
  - Le bpffs est monté, et le noyau est en 6.12.113.
  - Le contrôleur Helm de k3s documente `chartContent` (chart en base64) et `bootstrap: true` (chart nécessaire au démarrage). L'image `klipper-helm` v0.13.3 fait partie des images airgap de k3s.
- **IPAM `kubernetes`** : Cilium reprend les `podCIDRs` alloués par k3s (documentation). Les adresses ne changent pas (`10.42.1.0/24` pour `sc-build`), et les scripts en dépendent.
- **Kyverno** : le webhook des ressources exclut `kube-system` (`NotIn ["kube-system"]`, relu dans le cluster), et `resourceFilters` aussi. Les pods de Cilium (privilégiés, `hostNetwork`, `hostPath`) ne passent donc pas par `pods-isolation`, et leur recréation après J6 ne sera pas refusée. Corollaire : tout pod privilégié de `kube-system` échappe à Kyverno, et seul le RBAC de J6 garde cet espace.
- **`toFQDNs` exige le proxy L7** : le proxy DNS ne démarre pas si `EnableL7Proxy` est faux (`pkg/fqdn/bootstrap/dns_proxy.go` au tag v1.20.4).

Choix proposés (valeurs du chart) :
- **Adresses et API** :
  - `ipam.mode=kubernetes` ;
  - `k8sServiceHost=192.168.161.11` et `k8sServicePort=6443`, pour joindre l'API sans dépendre du service.
- **kube-proxy de k3s conservé** (`kubeProxyReplacement=false`). `socketLB` reste désactivé, comme par défaut, donc la limite que signale le guide Kata ne s'applique pas.
- **Routage natif** : `routingMode=native`, `autoDirectNodeRoutes=true`, `ipv4NativeRoutingCIDR=10.42.0.0/16`. Les trois VM sont sur un même segment L2. Sans tunnel, la MTU de route n'est pas réduite ; or c'est cette MTU que le guide Kata dit ignorée dans l'invité.
- **CNI** : `cni.binPath` et `cni.confPath` pointent sur les chemins de k3s.
- **Application des politiques** : `policyEnforcementMode=default`. Comme avec kube-router, un pod qu'aucune politique ne sélectionne n'est pas filtré.
- **Placement** :
  - `operator.replicas=1`, en zone de confiance ;
  - l'agent et Envoy en DaemonSet sur les trois nœuds (tolérances par défaut).
- **Traces** : Hubble activé dans l'agent, sans relais ni interface. `hubble observe --verdict DROPPED` remplace NFLOG.
- **L7 coupé pour la mesure** : `l7Proxy=false` et `envoy.enabled=false`. Il n'y a alors ni Envoy, ni `toFQDNs` (lu dans le code), et les politiques restent par adresse, ce qui suffit au test 6. Les garder exigerait d'abord d'évaluer `cilium/proxy` au doc 04 (règle du propriétaire). Ce serait une étape à part, sur sa décision.
- **Digests** : les valeurs surchargent les digests d'index par ceux des manifestes amd64 (`image.digest`, `operator.image.genericDigest`). La signature est vérifiée sur l'index, qui liste ces manifestes.

Installation dès J1, avant que les nœuds soient prêts :
- **Sur l'hôte** :
  - le chart et les images amd64 sont téléchargés par digest ;
  - leurs signatures sont vérifiées par cosign, avec les identités relevées et des témoins ;
  - les images amd64 (`cilium`, `operator-generic`, soit 292 Mo compressés) sont mises en archives OCI, qui conservent le digest du manifeste amd64, celui que référencent les valeurs.
- **Sur chaque nœud** : les archives vont dans `/var/lib/rancher/k3s/agent/images`, comme les images airgap de k3s.
- **Sur `sc-confiance`** :
  - un HelmChart `cilium` dans `/var/lib/rancher/k3s/server/manifests` : chart en base64, valeurs versionnées, `bootstrap: true` ; remplacé le 01/11/2026 par l'option (b) du propriétaire : contrôleur Helm de k3s désactivé, Cilium installé depuis l'hôte par Helm (voir « Rejeu de l'option (b) ») ;
  - les options du server dans `k3s/sc-confiance.yaml`.
- **À mesurer au point d'arrêt après J1** : que le containerd de k3s importe l'archive OCI en gardant le digest du manifeste. Repli : tirer les images d'un miroir dans Zot après J2, en déplaçant le contrôle « nœuds prêts ».

Changements système soumis à accord :
1. **Rejeu complet depuis zéro** (`rejeu.sh` : `vm.sh detruire` puis `creer`, comme le rejeu de J1 à J6 du 30/10/2026), avec le réseau Cilium. Il fait aussi le « rejeu complet avec J7 » en attente. Il réapplique les changements déjà accordés de J1 à J7 (installation de Kata depuis l'archive attestée, exemption Pod Security, compte `poc-images`, etc.).
2. **Dans les VM** :
   - k3s tourne sans flannel ni contrôleur de NetworkPolicy ;
   - Cilium installe ses programmes eBPF, les interfaces `cilium_host` et `cilium_net`, des règles iptables de masquage et son binaire CNI ;
   - des DaemonSets privilégiés tournent dans `kube-system` sur les trois nœuds, zone de confiance comprise, et l'opérateur sur `sc-confiance`.
3. **Sur l'hôte** : environ 300 Mo téléchargés (images amd64 compressées et chart) dans `…/08/telechargements/cilium`.

Déroulement :
- **Préalable sur l'hôte, avant tout démontage** : téléchargement, signatures et archives. Une archive mal formée doit apparaître avant la destruction des VM.
- **Point d'arrêt après J1** : `rejeu.sh` gagne une option pour s'arrêter après une étape et reprendre à une autre. On rejoue jusqu'à `k3s`, puis on contrôle Cilium : nœuds prêts, digests importés, binaire `hubble` présent dans l'image de l'agent, adresses des pods. Ensuite seulement, on reprend à J2. Un échec de Cilium coûte ainsi J1, pas J1 à J7.

**Retour arrière** : un rejeu avec le réseau actuel, dont le choix reste possible par une variable. Compter environ une heure. Depuis que Cilium est gardé, c'est `RESEAU=flannel` ; ce chemin n'a pas été rejoué depuis les adaptations de J7.

Adaptations des scripts, avant le rejeu. Une variable `RESEAU` (`flannel` ou `cilium`) est ajoutée à `commun.sh` ; elle vaut `flannel` tant que la mesure n'est pas faite.
- `k3s.sh` : options du server, archives et HelmChart, attente que Cilium soit prêt ;
- `controles.sh` : état de Cilium au lieu du nombre de règles KUBE-ROUTER ;
- `openbao.sh` (J3) : trace du refus vers OpenBao par Hubble au lieu de NFLOG ;
- `politique.sh` (J6, rattrapage) : la fenêtre est mesurée et rapportée, au lieu d'être affirmée ;
- `kata.sh reseau` : Hubble au lieu de NFLOG et des règles iptables, `cni0` remplacé, même essai d'usurpation. L'adresse inutilisée se contrôle dans les endpoints de Cilium, plus dans `/var/lib/cni/networks/cbr0` (IPAM host-local de flannel) ;
- `commun.sh` : commentaire sur le délai d'entrée de kube-router.

Mesures, prédictions écrites avant :
- **J1** :
  - nœuds prêts et Cilium prêt sur les trois nœuds ;
  - pods de `sc-build` en `10.42.1.0/24` ;
  - mémoire des agents relevée.
- **J2 à J7** : tous les contrôles repassent, construction sans sortie comprise.
- **`kata.sh reseau`** :
  - la politique s'applique aux pods Kata, et les refus apparaissent dans Hubble avec l'IP du pod et le motif ;
  - **l'usurpation de `10.42.1.250` est refusée** par la vérification de l'adresse source, avec son motif dans Hubble ;
  - témoin : avec l'IP du pod, Zot est refusé ;
  - fenêtre de démarrage : la prédiction sera écrite après lecture du code de `cilium-cni`. L'attente de la première régénération n'est attestée que par une source secondaire.
- **Risques** : la MTU et la compatibilité sous Kata (guide officiel). Si l'usurpation passe, ce sera un constat.

**Durée estimée** : une demi-journée d'adaptations, environ une heure de rejeu (1 784 s pour J1 à J6, plus J7), une demi-journée de mesures. Le budget de la brique reste loin du seuil de 11 pw.

**Mesure de Cilium** (option 1b, plan accordé par le propriétaire le 30/10/2026). Les sections J2 à J6 et le bloc « Réseau des pods Kata » décrivent l'état sous kube-router : délai d'entrée, accès depuis le nœud, NFLOG. Le cluster actuel tourne sous Cilium. Fichiers : [`cilium.sh`](cilium.sh), [`cilium/valeurs.yaml`](cilium/valeurs.yaml). Journaux : [`cilium-telecharger.log`](resultats/cilium-telecharger.log), [`cilium-verifier-cinq-morceaux.log`](resultats/cilium-verifier-cinq-morceaux.log) (`cilium-verifier.log` réécrit depuis par le rejeu d'un seul tenant), [`cilium-appliquer.log`](resultats/cilium-appliquer.log), rejeu en cinq morceaux (`rejeu-j1-j7-cilium*.log`). Le cluster a été recréé de zéro avec Cilium 1.20.4 à la place de flannel et de kube-router, et J1 à J7 ont été rejoués : c'est aussi le premier rejeu complet avec J7. Prédictions écrites avant.
- **Préalable sur l'hôte**, conforme : chart vérifié (témoin refusé), images vérifiées sur leur index (témoin refusé), archives OCI amd64 (245 et 36 Mo), HelmChart rendu. L'empreinte du HelmChart dans `cilium-telecharger.log` (`cc9d2315`) précède l'ajout de `policyCIDRMatchMode` ; celle en service (`95ce7a3f`) figure dans `cilium-appliquer.log`.
- **J1, point d'arrêt** :
  - **Premier passage en échec**, archivé ([diagnostic](resultats/cilium-premier-passage-diagnostic.log)) : nœud `NotReady`, « cni plugin not initialized ». Avec `flannel-backend: none`, k3s n'écrit aucune section CNI dans la configuration de containerd, qui lit alors ses chemins par défaut. Les chemins de k3s, relevés sur le cluster flannel et passés au chart, étaient donc faux ; les défauts du chart conviennent.
  - **Second passage**, prédiction conforme :
    - démontage, VM et k3s en 117 s ; trois nœuds prêts ;
    - agents 3/3, opérateur sur `sc-confiance` ;
    - images aux digests amd64, importées des archives, sans aucun tirage ;
    - `podCIDRs` repris de k3s, `cilium-dbg status` OK, ni flannel ni kube-router ;
    - `hubble` v1.20.4 dans l'agent, 185 à 191 Mo de RSS par agent.
- **J2 à J7** : tous les contrôles repassent, après quatre ajustements, chacun mesuré et archivé.
  - **J3** : sous Cilium, un refus est une perte de paquet et non un REJECT. Chaque essai du pod réseau attendait le délai du client d'OpenBao, et le pod ne finissait pas en 120 s. Le délai du client est borné à 2 s. OpenBao reste injoignable, et les refus sont visibles dans Hubble (`POLICY_DENIED INGRESS`).
  - **J5, constat** : par défaut, les sélecteurs CIDR de Cilium ne désignent ni les pods ni les nœuds (`Documentation/security/policy/layer3.rst` au tag). Or Zot et Forgejo tournent sur l'hôte de `sc-stockage`, si bien que la NetworkPolicy du job d'horodatage refusait Zot ([journal](resultats/tsa-horodater-cilium-sans-cidr-nodes.log)). Le réglage `policyCIDRMatchMode: nodes`, marqué bêta, a été appliqué au cluster par `cilium.sh appliquer`, et J5 repasse.
  - **J7, Kata** : l'agent Cilium, pod de DaemonSet, bloquait le contrôle « aucun pod sur `sc-build` » avant le redémarrage de k3s-agent. Les pods de DaemonSet en sont désormais exclus.
  - **J7, exemption** : juste après le redémarrage du server, le kubelet ne servait pas encore `exec`, et l'état vide d'OpenBao passait pour « scellé » ([premier passage](resultats/kata-exemption-cilium-premier-passage.log)). L'exemption a été retirée puis reposée, avec une attente de `exec`, qui a répondu au troisième essai.
- **Résultats** :
  - **Fenêtre de démarrage : aucune.** En J6 (rattrapage), Zot n'est jamais joignable ; dans `kata.sh reseau`, pas une fois sur les 6 essais, runc et Kata ([journal](resultats/kata-reseau-cilium-avant-redemarrage.log) ; mêmes résultats après le redémarrage des VM, voir plus bas). La prédiction, écrite d'après le code, est conforme : le CNI attend la première régénération de l'endpoint, labels du pod compris.
  - **Usurpation refusée** : avec `10.42.1.250`, Zot, SSH, l'API et le kubelet sont injoignables, sans aucune réponse. Hubble donne `INVALID_SOURCE_IP` pour les 15 SYN, et la capture ne montre aucun SYN-ACK. Témoin : avec l'IP du pod, Zot est refusé.
  - **Autres sources usurpées**, toutes refusées. Ces essais ont été ajoutés après le premier passage sous Cilium, avec leur prédiction écrite avant. Ce sont les cas que `--netpol-default-deny` de kube-router amont ne couvrirait pas.
    - **Sources essayées**, depuis le même pod privilégié :
      - l'IP d'un pod témoin endormi de `sc-build`, dont la sortie vers Forgejo est permise ;
      - une adresse inutilisée du sous-réseau de `sc-confiance` (`10.42.0.250`) ;
      - une adresse externe de documentation (`203.0.113.10`).
    - **Résultat** : pour chacune, Zot et Forgejo sont fermés, avec 6 flux `INVALID_SOURCE_IP` dans Hubble.
    - **Preuve que rien ne sort** : aucun paquet de `203.0.113.10` sur `enp1s0` de `sc-build`. Cette adresse n'étant pas masquée, elle y serait visible si elle sortait.
  - **Trace du test 6** : Hubble donne chaque refus avec l'IP du pod, le port, le motif (`POLICY_DENIED`) et le sens, sans plafond. Chaque SYN refusé par la politique y figure deux fois au même instant ; la cause n'en est pas établie.
  - **Adresses de service** : l'API jointe par son adresse de service est autorisée, comme par l'adresse du nœud. Cilium traduit donc l'adresse de service avant d'appliquer la politique.
  - **Construction sans sortie** : même image `3a7ca1b1` et mêmes témoins. Sous Cilium, l'ancienne tâche échoue sur un délai DNS dépassé plutôt que sur un refus.
  - **Durées** : J1 117 s, J2 51 s, J4 146 s, J6 1 484 s, et 945 s pour J7 après Kata. J3, J5 et le début de J7 ont été rejoués à la main après ajustement.
- **Limites et points ouverts** :
  - `policyCIDRMatchMode: nodes` est une fonction bêta ;
  - le L7 est coupé : ni `toFQDNs` ni politique L7, qui exigeraient d'évaluer `cilium/proxy` au doc 04 ;
  - Cilium reste « À surveiller » au doc 04 : aucune provenance pour ses images, Scorecard au seuil ;
  - les agents Cilium, privilégiés et en `hostNetwork`, tournent dans `kube-system`, que Kyverno ne contrôle pas (constat déjà consigné) ;
  - **Constat, relevé dans les journaux depuis le rejeu sous Cilium mais consigné seulement au rejeu d'un seul tenant (01/11/2026)** : le contrôleur Helm de k3s crée pour le HelmChart `cilium` le compte `kube-system:helm-cilium`, lié à `cluster-admin` par la ClusterRoleBinding `helm-kube-system-cilium` (lu sur le cluster ; `can-i --list` : `*.*` et `*`). Son job `helm-install-cilium` a tourné sur `sc-confiance` et reste en `Completed`. Les deux inventaires de droits le voient : `politique.sh droits` (PipelineRuns de `builds` : update et patch) et `kata.sh essais` (RuntimeClass : create, delete, patch, update), avec un CONSTAT « liste différente de la prédiction » que le texte de J6 et de J7, écrit sous kube-router, ne reflétait pas. Compte d'administrateur du cluster de plus, utilisable par qui peut créer un pod dans `kube-system` ou un jeton pour ce compte.
  - **Mesuré le 01/11/2026** (accord du propriétaire ; [`preuves-helm_cilium-helmchart.log`](resultats/preuves-helm_cilium-helmchart.log), étape `helm_cilium` de `preuves.sh` d'alors (commit `661a826`), conforme à la prédiction écrite avant le passage ; premier passage, sans la lecture des liaisons, archivé : [`preuves-helm_cilium-premier-passage.log`](resultats/preuves-helm_cilium-premier-passage.log), mêmes résultats) :
    - **Rôle non réglable dans k3s** : `pkg/server/server.go` de k3s v1.35.9+k3s1 (commit `58877f27`) passe le littéral `"cluster-admin"` à `helmchart.Register` de helm-controller v0.17.9. L'option `job-cluster-role` existe dans helm-controller autonome et `--helm-controller-arg` la lit, mais k3s ne garde de cette configuration que l'image, les tolérances et les ressources des jobs (`pkg/cli/server/server.go`).
    - **Jeton** : aucun Secret de jeton de compte de service dans le cluster ; le pod du job (Succeeded) avait un jeton projeté de 3 607 s, et son volume est démonté sur `sc-confiance` (0 entrée). Le jeton n'est donc plus sur le disque. Non mesuré : sa durée réelle (l'apiserver de k3s ne fixe ni `--service-account-extend-token-expiration` ni `--service-account-max-token-expiration`, défauts de Kubernetes). Un jeton lié reste valide jusqu'à son expiration, et seulement tant que son pod existe ; le pod `Completed` du job existe toujours.
    - **Chemin vers `cluster-admin`** : 9 comptes de service peuvent créer des pods dans `kube-system` (6 contrôleurs de `kube-controller-manager`, `local-path-provisioner`, `tekton-pipelines-controller` et `tekton-chains-controller`). Pour chacun, un pod portant `serviceAccountName: helm-cilium` est admis en dry-run serveur ; aucune règle d'admission ne regarde le compte d'un pod de `kube-system` (Pod Security `privileged` par défaut, `pods-isolation` seule s'applique). Témoins : même pod avec le compte `default`, admis ; compte `build`, refusé (RBAC). Source de ces droits (lue dans l'étape) : pour les deux contrôleurs, les ClusterRoles `tekton-pipelines-controller-tenant-access` et `tekton-chains-controller-tenant-access` des `release.yaml` amont (Pipelines v1.15.5, Chains v0.29.9, empreintes épinglées dans `tekton.sh`, rôles non modifiés par les kustomizations du PoC) : `create` sur `pods` dans tout le cluster ; pour les autres, les rôles `system:controller:*` de Kubernetes et `local-path-provisioner-role` de k3s. Limite amont, pas une régression du PoC. **Une compromission du contrôleur de Tekton ou de Chains donne donc `cluster-admin`** par ce compte. Ce n'est pas le seul chemin : qui crée des pods dans `kube-system` peut y porter d'autres comptes privilégiés ; `helm-cilium` en est le plus large.
    - **Retrait de la liaison** : `can-i '*' '*'` passe à `no` ; HelmChart annoté pour forcer une réconciliation : après 60 s, liaison toujours absente, job inchangé (même UID : un `apply` d'un job modifié l'aurait recréé, c'est le témoin), agents (3/3) et opérateur prêts. Aucun événement `ApplyJob` depuis le retrait, vérification sans témoin (l'événement de l'installation a expiré). Compatible avec le code de `chart.go` (job terminé, release `deployed` au hash égal au `configHash` du job, donc `ErrSkip`), sans que ce passage soit observé. La liaison n'a pas d'`ownerReferences` (lu sur le cluster), donc sa suppression ne remet pas le HelmChart en file. Liaison remise par trap, identique (roleRef, sujets, hash de wrangler), `can-i` de nouveau à `yes`.
    - **Limites** : la réconciliation elle-même n'est pas observable au niveau de journal par défaut (aucun événement ni ligne de helm-controller sur `ErrSkip`) ; le retrait n'a tenu que 60 s et n'a pas traversé de redémarrage de k3s. Non essayé : relance du job (`cilium.sh appliquer`, valeurs changées, job supprimé), qui recréerait la liaison d'après le code, non essayé (`getJobAndRelatedResources` renvoie le compte et la liaison avec le job) mais refait le `helm upgrade` de Cilium.
    - **Options proposées au propriétaire** : (a) retirer la liaison dans `k3s.sh` et après chaque `cilium.sh appliquer` (elle revient à chaque passage du job, qui en a besoin) ; (b) `--disable-helm-controller` et installer Cilium depuis l'hôte (`helm` ou manifestes rendus) ; (c) garder la liaison, risque consigné.
  - **Décision du propriétaire du 01/11/2026 : option (b)**, faite et mesurée par le rejeu complet du même jour (voir « Rejeu de l'option (b) ») : `disable-helm-controller: true` dans `k3s/sc-confiance-cilium.yaml`, Cilium installé depuis l'hôte (`cilium.sh installer`, Helm v4.3.1, ajouté au doc 04) ; plus de compte `helm-cilium` ni de liaison vers `cluster-admin` pour un compte de service. Reste vrai : les contrôleurs de Tekton et de Chains peuvent créer des pods dans `kube-system`, droit des `release.yaml` amont, et y porter le compte `clusterrole-aggregation-controller`, qui peut élargir sa propre ClusterRole : leur chemin vers `cluster-admin` reste ouvert (voir « Rejeu de l'option (b) »).
  - une perte de paquet allonge les délais des clients refusés (J3) ;
  - aucune tenue dans la durée n'est mesurée ; le redémarrage des VM l'est (bloc suivant) ;
  - **Décision du propriétaire (30/10/2026) : Cilium gardé.** `RESEAU` vaut désormais `cilium` par défaut dans `k3s.sh` et `rejeu.sh`, qui l'exporte. Ce défaut ne sera exercé que par le prochain rejeu. `RESEAU=flannel` reste le retour arrière ; ce chemin n'a pas été rejoué depuis les adaptations de J7.

**Redémarrage des VM sous Cilium** (30/10/2026, `mise run confiance:redemarrer`). Journaux : [`redemarrage-vm.log`](resultats/redemarrage-vm.log), [`kata-reseau-cilium-apres-redemarrage.log`](resultats/kata-reseau-cilium-apres-redemarrage.log) (`kata-reseau.log` réécrit depuis par le rejeu d'un seul tenant), [`fuites-j7-cilium-redemarrage.log`](resultats/fuites-j7-cilium-redemarrage.log). Sont archivés le passage précédent, sous kube-router (`redemarrage-vm-kube-router.log`), et la mesure réseau d'avant le redémarrage (`kata-reseau-cilium-avant-redemarrage.log`). Si le cluster tourne sous Cilium, [`redemarrer.sh`](redemarrer.sh) le contrôle désormais avant tout le reste, et rejoue en fin de script la mesure réseau de référence (`kata.sh reseau`). Prédiction écrite avant, conforme :
- **Cilium** : les 7 pods de `kube-system` sont prêts depuis le redémarrage, et le DaemonSet `cilium` est à 3/3. Sur chacun des trois agents, `cilium-dbg status` répond OK et `PolicyCIDRMatchMode` vaut `[nodes]` : le réglage bêta survit au redémarrage.
- **Contrôles de J1 à J7** : tous repassent.
  - Zot et Forgejo sont lisibles ; Kyverno répond dès le premier essai.
  - OpenBao revient scellé, puis il est descellé avec la même clé ; le jeton témoin du TSA est vérifié.
  - Tekton et l'EventListener sont prêts. Chaque CronJob réussit un passage. Pour l'horodatage : 31 enveloppes déjà horodatées, 1 jointe, 2 témoins refusés, plus l'attestation illisible connue, comme aux redémarrages précédents.
  - Un pod Kata démarre sur le noyau de l'invité 4 s après sa création.
- **Mesure réseau après le redémarrage, identique à celle d'avant** : 25 contrôles OK sur 25, sur des pods créés après le retour du cluster ; seules les IP des pods changent.
  - Aucune fenêtre sur les 6 essais, runc et Kata.
  - `10.42.1.250` est refusée, avec 15 flux `INVALID_SOURCE_IP`.
  - Les trois autres sources sont refusées, avec 6 flux chacune.
  - Aucun paquet de `203.0.113.10` sur `enp1s0`.
- **Durées** : arrêt 38 s, démarrage 9 s, nœuds prêts en 23 s. Sous kube-router, l'arrêt prenait de 4 à 13 s.
  - Dans les VM, systemd atteint la cible d'arrêt 1 à 4 s après l'appui sur le bouton.
  - Le reste se passe après « Sending SIGTERM to remaining processes », que le journal des VM ne couvre plus.
  - Cause non établie : les journaux de libvirt sont réservés à root, et la console série n'est pas capturée.
- **Fuites** : aucun secret dans les journaux des trois VM ; le témoin est retrouvé dans chacune.
- **Limites** : un seul redémarrage, et aucune tenue dans la durée. La fenêtre des pods qui repartent avec le nœud, pendant que l'agent recrée ses endpoints, n'est pas mesurée : aucun pod de build ne tournait au redémarrage, les pods de build étant des TaskRuns éphémères.

**Additif du 07/11/2026, 11:38 UTC.** `redemarrage-vm.log` et `kata-reseau.log` sont réécrits par le redémarrage des VM sous RKE2 durci H1 à H5 (brique 08c, [additif du 07/11/2026](../08c-durcissement/README.md#additif-du-07112026-1134-utc--redémarrage-des-trois-vm-sous-h1-à-h5-v1-à-v5-tenues)). Le journal du passage ci-dessus est archivé dans [`redemarrage-vm-avant-redemarrage-h5.log`](resultats/redemarrage-vm-avant-redemarrage-h5.log), tel qu'au commit 8c98313.

**Rejeu** : J7 est branché dans `rejeu.sh` (vérification, installation, essais, exemption, puis cas d'admission rejoués ; BuildKit : image, essais et mesure après l'exemption ; voies D et A ; construction ; réseau) et rejoué sous Cilium le 30/10/2026, en cinq morceaux (voir « Mesure de Cilium »), puis d'un seul tenant le 01/11/2026 avec la bascule de J8 (voir « Rejeu d'un seul tenant »). `sonde_kyverno` et `passage_ok` sont passées de `redemarrer.sh` à `commun.sh` pour servir à `kata.sh exemption`, qui les a exercées ; `redemarrer.sh` a été rejoué après ce déplacement, sous kube-router et avant la mesure de Cilium (30/10/2026, [`redemarrage-vm-kube-router.log`](resultats/redemarrage-vm-kube-router.log)) : arrêt 6 s, démarrage 9 s, nœuds prêts en 17 s, tous les contrôles de J1 à J7 repassent, et l'exemption est relue par kube-apiserver après le redémarrage des VM. Sous Cilium : voir « Redémarrage des VM sous Cilium ».

**Suites de J7** :
- ~~fenêtre de kube-router et trace NFLOG, sur un pod Kata~~ : mesurées (voir « Réseau des pods Kata ») ; ouvertes à la place : le contrôle de sortie de la zone build face à l'usurpation d'adresse et la conception du test 6, trois options soumises au propriétaire (voir « Contrôle de sortie de la zone build »). L'option 3 est faite (voir « Construction sans sortie réseau »). Pour l'option 1, Cilium et kube-router amont ont été évalués au doc 04 le 30/10/2026, « À surveiller » tous deux. Cilium a ensuite été mesuré sur accord du propriétaire (voir « Mesure de Cilium ») : aucune fenêtre, usurpation refusée, y compris après un redémarrage des VM. **Cilium gardé** (décision du propriétaire du 30/10/2026). ~~Reste à concevoir le test 6 sous Cilium : trace par Hubble, à proposer en J8~~ : conçu, validé, puis mesuré en J8 (voir « Test 6 » de J8) ;
- ~~canal des `internalParameters`~~ : option (c), retenue par le propriétaire le 30/10/2026 (voir « Préparation de J8 ») ;
- ~~bascule du gabarit en service vers la pipeline `sample-app` (décision du propriétaire)~~ : basculé le 01/11/2026, chaîne entière mesurée (voir « Bascule du gabarit » de J8) ;
- ~~rejeu complet avec J7~~ : fait sous Cilium le 30/10/2026, en cinq morceaux et avec quatre ajustements (voir « Mesure de Cilium ») ; ~~d'un seul tenant~~ : fait le 01/11/2026, avec la bascule de J8 (voir « Rejeu d'un seul tenant »).

## Jalon J6 : politique (29 et 30/10/2026)

Accord du propriétaire : « continue », après le compactage demandé avant J6 (29/10/2026). Installations validées sur l'hôte : `tkn` v0.46.2 (Trusted Resources) et tekton-lint 1.2.4 avec un verrou npm. Rejeu : `mise run confiance:politique -- image installer parite taches admission chains declencheurs restreint horodatage`, puis le test 5 (`EL_NS=declencheurs JOURNAL=politique JALON=J6 mise run confiance:tekton -- essais_webhook`), puis `mise run confiance:politique -- porte rattrapage droits posture` (`rattrapage` juge à la porte la provenance de chacun de ses deux chemins : la porte doit être installée). Le test 5 suspend le CronJob de rattrapage pendant l'essai, s'il existe : sinon, celui-ci recréerait le PipelineRun de la tête de `main` après la purge, avant la livraison réelle du cas A. Journaux : `resultats/politique-<étape>.log`. Rejeu complet de J1 à J6 : `mise run confiance:rejeu` (voir après le tableau).

| Étape | Durée | Résultat |
|---|---|---|
| `image` | 87 s (copie depuis le cache OCI) | Tag v1.19.2 → commit `e63308f1…`, signature du commit vérifiée par GitHub. **5 index multi-plateformes** (kyverno, kyvernopre, background-, cleanup-, reports-controller) : même digest sur `reg.kyverno.io` et `ghcr.io` ; **signature sans clé vérifiée par identité exacte** (workflow `release.yaml` au tag, commit du tag, déclencheur `push`, dépôt `kyverno/kyverno`) ; une identité voisine (tag v1.19.1) est refusée. Index et **bundles de signature** (dépôt séparé `ghcr.io/kyverno/signatures`, étiquette de repli `sha256-<digest>`) copiés dans Zot, puis **signatures revérifiées sur la copie de Zot**, sans dépôt séparé |
| `installer` | 17 s en première installation, jusqu'aux 4 contrôleurs prêts (rejeu de J1 à J6) ; 5 s en réapplication | `install.yaml` épinglé (`4f785937…`) : **identique à `config/install-latest-testing.yaml` du commit du tag**, `latest` remplacé par `v1.19.2` (63 étiquettes de version, 5 images). Réécrit vers Zot par digest, 4 contrôleurs sur `sc-confiance`, CA du PoC seule (`SSL_CERT_FILE`) ; **5 images, toutes tirées de Zot** (`imageID`). Webhooks de ressources en `failurePolicy: Fail` (la règle d'une `ImageValidatingPolicy` y est servie : `ivpol.validate.kyverno.svc-fail`) ; webhooks `verify` (mutation) et `ttl` en `Ignore` |
| `parite` | 216 s (dont la préparation des 17 cas du banc : images, signatures et attestations poussées dans Zot) | C-2, voir ci-dessous |
| `taches` | 29 s ; rejouée en 25 s après l'ajout du `stepTemplate`, sous les règles d'admission ([`politique-taches-sous-admission.log`](resultats/politique-taches-sous-admission.log)) | Trusted Resources, voir ci-dessous |
| `admission` | 28 s, puis 29 s avec l'espace `porte` (37 cas), puis 28 s avec `builds` en `warn` et `audit` | Règles d'admission de Kyverno, voir ci-dessous |
| `chains` | 2 s | Identifiants Zot de Chains sortis de `builds`, voir ci-dessous |
| `declencheurs` | 27 s, puis 26 s (tâche avec `stepTemplate`), puis 26 s (tâche signée versionnée) | Tâche et pipeline de J4 en bundles signés ; EventListener dans `declencheurs`, voir ci-dessous |
| `restreint` | 41 s (dont cinq exécutions d'essai), puis 42 s deux fois de suite avec `enforce` permanent, puis 75 s sérialisée (signature de Chains attendue après chaque exécution) | Pod Security `restricted` des pods de build, voir ci-dessous |
| `horodatage` | 152 s, puis 193 s à la seconde exécution (trois passages du CronJob, un par minute), puis 141 s avec l'invariant apparié par signature (un premier passage arrêté par SIGPIPE, voir les constats) | Horodatage automatique par réconciliation périodique, voir ci-dessous |
| `rattrapage` | 491 s (dont 150 s d'attente imposée, cinq passages du CronJob de rattrapage et un de l'horodatage, un par minute), puis 474 s en `slsa-tekton` avec deux jugements de la porte (un premier passage arrêté sur l'invariant d'horodatage : enveloppe perdue, voir J4) | Rattrapage des webhooks perdus, voir ci-dessous |
| `essais_webhook` (de `tekton.sh`) | 38 s, puis 42 s rejoué avant `rattrapage`, puis 51 s après `restreint` (un premier passage arrêté, voir le constat d'adoption), puis 50 s en `slsa-tekton` | Test 5 rejoué sous politique, voir ci-dessous |
| `porte` | 82 s (dont trois PipelineRuns d'essai et sept jugements), puis 87 s après `restreint` (7/7), puis 105 s en `slsa-tekton` avec la liste revue (7/7), puis 114 s avec le contrôle des listes de tâches requises (7/7) | Porte de release, voir ci-dessous |
| `droits` | 5 s, puis 4 s, puis 4 s (75 droits), puis 4 s (89 droits), puis 11 s avec le relevé des 72 comptes de service |
| `posture` | 4 s (jouée seule après le rejeu de J1 à J6, puis ajoutée à `rejeu.sh`) | Posture des pipelines (tekton-lint), voir ci-dessous |

**Rejeu complet de J1 à J6 depuis zéro** (30/10/2026, `mise run confiance:rejeu`, [`rejeu-j1-j6.log`](resultats/rejeu-j1-j6.log)) : **1784 s**, dont 17 s de VM, 39 s de k3s, 54 s pour J2, 124 s pour J3, 140 s pour J4, 168 s pour J5 et **1240 s pour J6** (631 s jusqu'à `horodatage`, 36 s de test 5, 573 s pour `porte`, `rattrapage` et `droits`) ; 276 contrôles OK, aucun KO ; aucun des 18 secrets dans les journaux des trois VM ([`fuites-j1-j6.log`](resultats/fuites-j1-j6.log)). Étapes de J6 : `image` 72 s, `installer` 17 s, `parite` 227 s, `taches` 30 s, `admission` 29 s, `chains` 2 s, `declencheurs` 21 s, `restreint` 52 s, `horodatage` 181 s, test 5 35 s, `porte` 109 s, `rattrapage` 452 s, `droits` 11 s. Les journaux des étapes de J2 à J6 viennent de ce rejeu, sauf `politique-droits.log`, rejoué ensuite (comparaison d'horodatages corrigée, voir les constats). J4 et J5 y tournent pour la première fois en `slsa-tekton`, avec les mêmes résultats. Les chiffres des exécutions antérieures cités dans cette section ont été mesurés sur le cluster de J5, enrichi au fil de J6 ; leurs journaux restent dans l'historique git (dernier état avant le rejeu : commit `ae47114` ; passages plus anciens dans les commits précédents de J6, par exemple `bcc5efe` pour les deux premières exécutions d'`horodatage` ; durées : `chrono.tsv`). Mesures du rejeu, sur un cluster neuf :
- `restreint` : 6 → 8 → 10 enveloppes, deux par exécution ;
- `horodatage` : 11 enveloppes et 5 bundles au départ (les 5 bundles de J5 ; 6 enveloppes sans bundle, celles de `declencheurs` et de `restreint`), 6 horodatées au premier passage, 6 requêtes de jeton ; à la fin, 13 enveloppes, 13 bundles, **0 orphelin** ; chemin de la porte : 13 attestations vérifiées ;
- test 5 : quatre exécutions, quatre enveloppes ; le TaskRun de A et celui de E appartiennent à leur PipelineRun (garde `non_repris`, voir le constat de reprise) ;
- `porte` : 7/7 verdicts ; 9 provenances de PipelineRun sur `builds/essai-webhook` (6 avec la tâche listée, 1 avec une tâche non listée, celle de `j6-sans-restriction`, et 2 sans tâche, celles de J4) ;
- `rattrapage` : mêmes résultats aux mêmes essais ; à la fin, 21 enveloppes, 21 bundles, 0 orphelin ;
- `droits` : 89 sur 89 ; parmi les 72 comptes de service, les trois mêmes contrôleurs ; `el-forgejo` : 3 créations (A, E, c2) et 3 refus en 409 (F, G, remise à zéro de `main`).

Il a fallu trois rejeux. Les deux premiers ont révélé deux défauts, corrigés (journaux [`rejeu-j1-j6-ecart-1.log`](resultats/rejeu-j1-j6-ecart-1.log) et [`rejeu-j1-j6-ecart-2.log`](resultats/rejeu-j1-j6-ecart-2.log)) :
- **J4 en `slsa-tekton`** : le PipelineRun de J4 référence sa pipeline et sa tâche par leur nom, sans bundle. Sa provenance porte une entrée `pipelineTask` avec le TaskRun en ligne, mais sans `uri` ni digest. Le décompte des provenances de la porte appliquait `sub` à cette `uri` nulle et s'arrêtait, après les 7 verdicts, tous conformes. Il ne lit plus que les entrées qui ont une `uri`. `tekton.sh` affiche désormais une telle entrée comme une référence locale (et non plus `null@sha256:null`) ;
- **suppression au premier plan sans effet** sur un PipelineRun signé par Chains : voir le constat de reprise, plus bas.

**Redémarrage des trois VM après le rejeu** (`mise run confiance:redemarrer`, [`redemarrage-vm.log`](resultats/redemarrage-vm.log), réécrit en J7 puis sous Cilium ; journal de J6 au commit `6973403`) : arrêt 13 s, démarrage 8 s, trois nœuds prêts en 15 s. [`redemarrer.sh`](redemarrer.sh) attend désormais Kyverno avant OpenBao et le TSA. Ses webhooks sont en `failurePolicy: Fail`, et le pod du TSA, recréé après le descellement, passe par eux. Résultats :
- Kyverno : 4 pods prêts depuis le redémarrage. Une sonde est refusée par `zone-confiance` dès le premier essai, et non par une erreur d'appel du webhook. La sonde est un pod de `tsa` sans `nodeSelector`, conforme à `restricted` (Pod Security passe avant les webhooks), créé à blanc côté serveur ;
- OpenBao : scellé, puis descellé, avec la même clé ;
- TSA : jeton témoin vérifié ;
- Tekton et EventListener : pods prêts depuis le redémarrage (6 dans `tekton-pipelines`, 1 dans chacun des espaces `tekton-pipelines-resolvers`, `tekton-chains` et `declencheurs`) ;
- un passage réussi de chaque CronJob, créé après le retour du TSA. Horodatage : 29 enveloppes déjà horodatées, 2 témoins refusés et 1 anomalie. Rattrapage : tête de `main` présente.
- aucun des 18 secrets dans les journaux des trois VM après le redémarrage ([`fuites-j6.log`](resultats/fuites-j6.log)) . Matrice des droits et audit de l'API, voir ci-dessous |

**C-2 : parité entre le CLI et l'admission** ([`politique-parite.log`](resultats/politique-parite.log), [`politique-parite.tsv`](resultats/politique-parite.tsv)) :
- **même fichier de politique** des deux côtés : le modèle `ImageValidatingPolicy` du banc C, clés injectées comme dans son `run.sh` ; seul le glob change (`localhost:5000/*` → `192.168.161.13:5000/bench/*`). **Mêmes pods**, présentés à l'admission par `kubectl create --dry-run=server` (rien n'est créé) ;
- **preuve préalable** que l'admission évalue en dry-run : `c1-unsigned` est refusé par l'API (« Policy bench-release failed: C1… ») ;
- **17 cas du banc C**, repoussés dans le Zot du cluster par le `setup.sh` du banc : **17/17 décisions et motifs identiques**, conformes à l'attendu ;
- **8 cas d'horodatage de J5**, une politique par variante, pour ne pas partager le cache de vérification :

| Cas (attendu) | CLI 1.19.2 | Admission |
|---|---|---|
| Témoin : bundle valide, sans `tsaCertChain` (PASS) | PASS (code 0) | Admis |
| Bundle valide avec `tsaCertChain` (PASS) | `error` (code 1) : « nil pointer dereference » | **Refusé**, même erreur interne |
| Bundle sans jeton (FAIL) | FAIL | Refusé |
| Aucun bundle (FAIL) | FAIL | Refusé |
| Jeton altéré, jeton d'une autre signature, TSA étrangère (FAIL) | `error` (code 1), même erreur | **Refusé**, même erreur |
| Attestation `.att` historique, sans `tsaCertChain` (PASS) | FAIL : « cosign bundle verification failed » | Refusé (même défaut, kyverno/kyverno#17109) |

- **parité des décisions : 25/25** (admis si et seulement si `pass`, code 0 du CLI) ; parité des libellés : 21/25. **L'admission échoue fermé** : l'erreur interne de J5 donne un refus, jamais une admission ;
- durée moyenne par cas : 406 ms en CLI (lancement du binaire compris), 144 ms à l'admission (aller-retour de `kubectl` compris) ;
- **décision du propriétaire (29/10/2026)** : C-2 = 5 pour Kyverno seul (score 83 contre 70) ; **décision C reportée à J8**, Conforma reste la porte en J6.

**Trusted Resources** ([`politique-taches.log`](resultats/politique-taches.log)). Vérifications préalables, dans le code de Pipelines v1.15.5 :
- **seules les tâches et pipelines tirés par un résolveur sont vérifiés** (`GetTaskFunc`, `taskref.go`) : une référence locale ou une spec en ligne échappe aux VerificationPolicies. D'où les règles d'admission plus bas ;
- le motif d'une VerificationPolicy est ancré (`^(?:…)$`) : CVE-2026-25542 est corrigée dans cette version ;
- la source comparée au motif est le **dépôt du bundle, sans digest** (`imgRef.Context().Name()`, résolveur `bundles`) ;
- **les StepActions ne sont pas vérifiées** (aucun appel aux VerificationPolicies), et `enable-step-actions` est sans effet (fonction stable). La plateforme n'en utilise pas ; leur création est refusée à l'admission.

Mise en place : clé ECDSA P-256 **dédiée aux tâches**, distincte de celles de Chains et du TSA (0600 sur l'hôte) ; tâche signée par `tkn task sign`, publiée par `tkn bundle push` dans `tekton/tasks/` ; Tekton en `trusted-resources-verification-no-match-policy: fail` et `disable-inline-spec: pipeline,pipelinerun,taskrun`, résolveur `bundles` seul ; VerificationPolicy `taches-plateforme` (mode `enforce`, motif `sc-stockage\.poc\.test:5000/tekton/(tasks|pipelines)/[a-z0-9-]+`, clé publique en clair : le contrôleur n'a pas à joindre OpenBao). Essais, chacun par un TaskRun dans `builds` :

| Essai | Résultat |
|---|---|
| Tâche signée, bundle de `tekton/tasks` | **Exécutée**, `TrustedResourcesVerified=True` |
| Tâche non signée ; modifiée après signature (une ligne) ; signée par une autre clé | **Refusées** : `ResourceVerificationFailed` |
| Tâche signée, bundle hors de `tekton/` (`essais-j6/`) | **Refusée** : aucune politique ne correspond, `no-match-policy: fail` |
| Résolveurs `git`, `http`, `hub` et `cluster` | **Refusés** : « enable-…-resolver feature flag not true » |
| `taskSpec` en ligne | **Refusé à l'admission** par le webhook de Tekton (« must not set the field(s): spec.taskSpec ») |
| Tâche **v1** signée par tkn | **Refusée** (constat ci-dessous) |

**Constats.**
- **tkn v0.46.2 signe toute tâche comme une v1beta1** (`pkg/cmd/task/sign.go` : `v1beta1.Task`, même code sur la branche principale), puis réécrit le fichier depuis cette structure. Une tâche v1 signée porte alors `resources: {}` dans ses étapes, que Pipelines v1.15.5 rejette au décodage strict (`TaskRunResolutionFailed`). Défaut connu : tektoncd/cli#2894, ouvert. **Décision du propriétaire (29/10/2026)** : tâches et pipelines de la plateforme écrits en v1beta1 (dépréciée, servie par la LTS v1.15 jusqu'au 31/07/2027) ; le contrôleur vérifie la v1beta1 telle que signée, puis la convertit. Une tâche v1beta1 signée passe l'aller-retour : exécutée, et refusée dès qu'une ligne change.
- **Zot refusait les bundles de tkn** (`MANIFEST_INVALID`) : tkn pousse des manifestes Docker v2 schéma 2, et Zot n'accepte par défaut que l'OCI. Zot 2.1.22 a une option de compatibilité : `http.compat: ["docker2s2"]` (configuration de J2), plutôt qu'un assembleur de bundles maison.
- Le résolveur `bundles` reçoit la CA du PoC (`SSL_CERT_FILE`, configuration de J4) pour lire Zot.
- La configuration de Tekton posée par J6 (drapeaux, résolveurs) passe par `kubectl patch` : un nouveau `tekton.sh installer` la remet aux valeurs des `release.yaml` (mesuré en dry-run serveur : résolveurs tous actifs, `no-match-policy: ignore`, `disable-inline-spec` vide ; `set-security-context: "false"` dans le `release.yaml` de Pipelines v1.15.5), et J6 doit alors être rejoué.

**Règles d'admission de Kyverno** ([`politique/admission.yaml`](politique/admission.yaml), [`politique-admission.log`](resultats/politique-admission.log), [`politique-admission.tsv`](resultats/politique-admission.tsv), réécrits en J7 ; journaux de J6 au commit `6973403`). Cinq `ValidatingPolicy` en CEL (17 validations), chargées à l'admission et évaluées en CLI sur les mêmes fichiers :
- **`tekton-references` (test 2)** : TaskRun et PipelineRun seulement dans `builds`, sans spec en ligne, référencés par le résolveur `bundles` vers `tekton/tasks` ou `tekton/pipelines` **épinglés par digest** ; compte de service `build` seul (y compris `taskRunSpecs`) ; `podTemplate` sans volume, `hostNetwork`, `hostUsers`, `imagePullSecrets` ni jeton de compte de service ; aucun workspace `secret`, `projected` ou `csi`. Une mise à jour qui ne change pas la spec (annotation de Chains, retrait d'un finaliseur) n'est pas réévaluée ;
- **`pods-isolation` (test 4)** : ni `hostNetwork`, `hostPID`, `hostIPC`, ni `hostPath`, ni conteneur privilégié ou capacité ajoutée (sauf `NET_BIND_SERVICE`) hors Kata (`runtimeClassName` `kata` ou `kata-qemu`), conteneurs d'initialisation et éphémères compris ;
- **`zone-confiance`** (J3 : `bound_subject` seul) : dans `openbao`, `tekton-chains`, `tekton-pipelines`, `tekton-pipelines-resolvers`, `tsa`, `horodatage`, `declencheurs` et `porte`, `nodeSelector` `zone=confiance` obligatoire, aucune tolérance du taint de zone (ni tolérance universelle), pas de `nodeName` hors de `sc-confiance` ;
- **`zone-build`** (après le départ de l'EventListener) : dans `builds`, `nodeSelector` `zone=build` obligatoire, pas de `nodeName` hors de `sc-build`, **aucun volume de jeton de compte de service**. À l'admission, la règle voit les volumes ajoutés par l'API (contrôleur `ServiceAccount`) ; le CLI ne voit que le fichier présenté, d'où un `automountServiceAccountToken: false` explicite dans les cas d'essai ;
- **`stepactions-interdites`** : création de StepAction refusée.

Avant le chargement, aucun pod existant hors des espaces système ne les enfreignait. **37 cas** générés par [`cas-admission.py`](politique/cas-admission.py) : **tous conformes à l'attendu**, **parité CLI / admission 36/36** (le cas « privilégié sous Kata » n'est évalué qu'en CLI : la RuntimeClass n'existe qu'en J7). Refus par Kyverno pour 28 cas ; pour deux specs en ligne, le webhook de Tekton refuse le premier, Kyverno aussi. **Trace** : un événement `PolicyViolation` par refus, émis par Kyverno même en dry-run (30 événements pour 30 refus). Le 37e cas (« pod de `porte` en zone build ») est venu avec la porte de release. En J7, avec la RuntimeClass `kata` : 38 cas, parité 38/38 (voir « Jalon J7 »).

**Constat de mesure** : à la première passe des cas de J6, le cas « pod de `declencheurs` sans `nodeSelector` » était refusé parce que l'espace n'existait pas encore (`namespaces "declencheurs" not found`), et non par Kyverno. Il était compté conforme. Une réponse de l'API qui n'est pas un refus de webhook (« denied the request ») est désormais classée `ERREUR`, jamais `FAIL`, et l'étape crée l'espace avant les cas. Les 50 autres refus archivés (parité C-2 comprise) étaient bien des refus d'admission.

**Défense en profondeur, mesurée** ([`politique-taches-sous-admission.log`](resultats/politique-taches-sous-admission.log)) : l'étape `taches` rejouée **après** le chargement des règles d'admission donne les mêmes issues, mais cinq refus changent d'auteur. Ce journal est celui du dernier passage (30/10/2026), après l'ajout du `stepTemplate` à la tâche d'essai : mêmes issues, et la tâche v1 est refusée sur `spec.stepTemplate.resources` en plus de `spec.steps[0].resources` (même défaut de tkn). La tâche hors de `tekton/` et les résolveurs `git`, `http`, `hub` et `cluster` sont refusés **à la création** par Kyverno (`tekton-references`), avant que Tekton ne les voie. Les tâches non signée, modifiée ou signée par une autre clé, qui passent la règle (bundle de `tekton/tasks` épinglé), restent refusées par Trusted Resources. Le journal `politique-taches.log` reste celui de l'ordre du rejeu (`taches` avant `admission`), qui mesure Trusted Resources seul.

**Identifiants de Chains sortis de `builds`** ([`politique-chains.log`](resultats/politique-chains.log), [`politique/chains-zot.yaml`](politique/chains-zot.yaml)). Vérifié dans le code avant le changement :
- Chains v0.29.9 s'authentifie auprès du registre par `k8schain` (`pkg/chains/storage/oci/legacy.go`) : d'abord les `imagePullSecrets` du compte du TaskRun, puis `authn.DefaultKeychain` de go-containerregistry v0.21.9 ;
- ce dernier lit `$DOCKER_CONFIG/config.json` quand `$HOME/.docker/config.json` n'existe pas.

Mise en place :
- secret `zot-chains` (compte `poc-build`, clé `config.json`) dans `tekton-chains`, monté dans le contrôleur, désigné par `DOCKER_CONFIG` ;
- compte `build` **sans `imagePullSecrets` ni jeton monté** (`automountServiceAccountToken: false`) ; `zot-build` supprimé. Les nœuds tirent les images de Zot en lecture anonyme (J2).

**Preuve par l'audit de Zot** (étape `declencheurs`) : après le changement, les écritures `.att` sur `builds/essai-webhook` sont faites par `poc-build` (HTTP 201). Le tag `.sig` n'est pas réécrit : Chains saute une signature dont le contenu existe déjà (« already exists, skipping »). L'écriture `.att` prouve donc à elle seule que l'authentification fonctionne.

**Tâche et pipeline de J4 en bundles signés** ([`politique-declencheurs.log`](resultats/politique-declencheurs.log)) :
- `publier-essai` (tâche) et `sample-app-essai` (pipeline) réécrites en v1beta1, signées avec la clé des tâches (`tkn task sign`, `tkn pipeline sign` : ce dernier décode aussi en v1beta1, vérifié dans le code de tkn v0.46.2), publiées dans `tekton/tasks` et `tekton/pipelines` ;
- la pipeline désigne sa tâche **par bundle et digest** : sa signature couvre aussi le choix de la tâche ;
- vérifié dans le code de Pipelines v1.15.5 (`pipelinerun.go`, `resolveTask`) : le TaskRun enfant reçoit la `taskRef` complète (résolveur et bundle), donc il passe la règle `tekton-references` et sa tâche est vérifiée à nouveau.

| Essai (PipelineRun dans `builds`, gabarit de la TriggerTemplate) | Résultat |
|---|---|
| Pipeline signée | **Exécutée**, `TrustedResourcesVerified=True` pour le PipelineRun et pour le TaskRun enfant ; les deux sont signés par Chains |
| Pipeline modifiée après signature (sa tâche remplacée par une autre tâche signée, une ligne) | **Refusée** : `ResourceVerificationFailed` |

**EventListener dans l'espace de confiance `declencheurs`** ([`politique/declencheurs.yaml`](politique/declencheurs.yaml)). L'EventListener `forgejo`, son compte `el-forgejo`, la TriggerTemplate et le secret `forgejo-webhook` y vivent. L'espace applique Pod Security `restricted`, que le pod de l'EventListener respecte, et la règle `zone-confiance`. La TriggerTemplate crée le PipelineRun dans `builds` (`metadata.namespace` du gabarit, lu dans le code de Triggers v0.37.2 : `pkg/resources/create.go`). Droits du compte, lus dans le code de Triggers v0.37.2 au lieu des deux ClusterRoles de la release :
- informateurs limités à son espace (`cmd/eventlistenersink` : `WithNamespaceScope`) : lecture des objets de Triggers et des ConfigMaps de `declencheurs` ; création d'événements ;
- lecture de `clusterinterceptors` et `clustertriggerbindings`, ressources de cluster ;
- **aucun secret** : le secret HMAC est lu par le service des intercepteurs, avec son propre compte, dans l'espace du trigger (`pkg/interceptors/secret_getter.go`) ; **aucune impersonation** ;
- dans `builds` : création de PipelineRuns, et rien d'autre.

Les objets de J4 sont supprimés de `builds`, puis contrôlés : aucun secret (depuis J7 : sauf `zot-images`), ni EventListener, ni gabarit, ni tâche ou pipeline locale ; les ClusterRoles `tekton-triggers-eventlistener-*` ne sont plus liées à rien. Le webhook Forgejo est rebranché sur le NodePort de `declencheurs`, après la sonde `/live` depuis `sc-stockage` (code commun à J4 et J6 : `brancher_forgejo`).

**Test 5 rejoué sous politique** ([`politique-essais_webhook.log`](resultats/politique-essais_webhook.log)) : même script qu'en J4 (`tekton.sh essais_webhook`, espace de l'EventListener et préfixe du journal en paramètres), avec les règles d'admission, Trusted Resources et les droits réduits :
- livraison réelle de Forgejo et livraison valide (E) : PipelineRun créé, terminé et signé ;
- non signé (B), mauvaise signature (C), corps modifié (D) : **refusés par les intercepteurs**, aucun PipelineRun ;
- rejeux F et G : **sans effet** (`already exists`) ;
- 4 exécutions signées, 4 enveloppes dans Zot ;
- rejoué le 30/10/2026 avant l'étape `rattrapage`, avec les mêmes résultats : le CronJob de rattrapage est suspendu pendant l'essai, et le PipelineRun du cas A est vérifié comme créé par l'EventListener (label `triggers.tekton.dev/eventlistener`) ;
- rejoué après l'étape `restreint` (tâche en service avec son `stepTemplate`, `builds` en `warn` et `audit` `restricted`) : mêmes résultats au second passage, et aucune violation de `restricted` dans l'audit de l'API pour les pods de A et de E. Le premier passage s'est arrêté sur le constat ci-dessous ;
- **gain de provenance** : `externalParameters` désigne le bundle de la pipeline par digest, et `resolvedDependencies` porte la pipeline et sa tâche par digest (`pipeline`, `pipelineTask`). Dans les enveloppes de J4, encore présentes sous le même tag `.att`, `externalParameters` ne nomme que la pipeline et la tâche locales, et `resolvedDependencies` ne contient que l'image d'étape.

**Constat d'affichage, corrigé** : le tag `.att` accumule les enveloppes de toutes les exécutions d'un même sujet. Au premier passage de J6, l'affichage de la provenance a pris la première enveloppe du commit réel, celle de J4. Il ne retient plus que les enveloppes de l'essai en cours (`startedOn`).

**Constat : un PipelineRun recréé sous le même nom reprend le TaskRun de l'ancien, sans rien exécuter** ([`politique-essais_webhook-adoption.log`](resultats/politique-essais_webhook-adoption.log)). Mesuré au premier passage du test 5 après l'étape `restreint`, qui s'est arrêté faute d'enveloppe neuve pour le cas A :
- la purge du test supprimait les PipelineRuns en arrière-plan (`kubectl delete --all --wait`) : leurs TaskRuns restent jusqu'au passage du ramasse-miettes. L'audit de l'API donne la séquence : purge de `sample-app-6391fd43` à 09:12:43.408 ; le même nom recréé par l'EventListener (livraison réelle de Forgejo) à 09:12:44.681 ; statut « Succeeded » écrit à 09:12:44.714 ; ancien TaskRun supprimé par le ramasse-miettes à 09:12:44.777 seulement. **Aucun TaskRun ni pod n'a été créé** pour le nouveau PipelineRun ;
- lu dans le code de Pipelines v1.15.5 : le nom d'un TaskRun enfant est déterministe (`<PipelineRun>-<tâche>`), et la résolution le cherche **par nom, sans vérifier son propriétaire** (`getTaskRunFunc`, `pipelinerun.go`). Le filtre par propriétaire n'intervient qu'ensuite, sur le statut (`filterTaskRunsForPipelineRunStatus`). Côté TaskRun, le pod est bien vérifié par propriétaire (`IsControlledBy`) ;
- **Chains a signé pour ce PipelineRun une provenance incohérente** : la pipeline en service (`cd7bc914…`, qui désigne la tâche `836cd080…`), mais en `pipelineTask` l'ancienne tâche `fb41bcfc…`, avec `startedOn` à 00:49:09, l'heure de l'exécution précédente ;
- **la chaîne en aval ne le voit pas** : le CronJob d'horodatage a horodaté cette enveloppe à 09:13:10 (étiquette `…-5bb8a6a7e3ee6f68` de `horodatage/bundles`). Ses contrôles (clé de Chains, sujet, prédicat) passent, et aucun ne compare la pipeline à la tâche. L'enveloppe reste dans le tag `.att` de `builds/essai-webhook` ; des provenances plus récentes la masquent pour la porte, qui ne juge que la plus récente ;
- portée : il faut supprimer un PipelineRun puis le faire recréer sous le même nom avant le ramasse-miettes (1,4 s ici, après une purge de toutes les exécutions de `builds`). Dans le PoC, c'est un geste d'administrateur : `can-i` refuse la suppression de PipelineRuns de `builds` à l'opérateur, à l'EventListener, au rattrapage et au compte `build`. En production, un élagage des exécutions (pruner, TTL) supprime des PipelineRuns sans administrateur, et le rattrapage recrée celui de la tête de `main` au passage suivant : la course y devient possible sans action humaine (non mesuré) ;
- **premier correctif, insuffisant** : les suppressions suivies d'une recréation passaient au premier plan (`--cascade=foreground`), pour que les TaskRuns partent avant le PipelineRun. Second passage du test 5 : réussi, quatre exécutions et quatre enveloppes. Mais le second rejeu de J1 à J6 a reproduit la reprise (11:46:06) ;
- **la suppression au premier plan ne bloque pas un PipelineRun signé par Chains** ([`constat-foreground-chains.log`](resultats/constat-foreground-chains.log)). Dans l'audit, la seule écriture entre la suppression du PipelineRun et sa disparition est le retrait par Chains v0.29.9 de sa propre finalisation, par application côté serveur (`fieldManager=tekton-chains-controller/finalizers`). Le ramasse-miettes n'écrit pas sur ce PipelineRun, et son TaskRun est supprimé après la recréation. Expérience avec témoin : une ConfigMap supprimée au premier plan reste en `foregroundDeletion` tant que sa dépendante, retenue par une finalisation, existe, et le ramasse-miettes ne la libère que 3 ms après la dépendante ; un PipelineRun dans la même situation disparaît en moins de 3 s. Lu dans le réconciliateur généré, vendu dans Chains : pour retirer sa finalisation, Chains applique une liste vide. Pourquoi `foregroundDeletion` tombe avec elle n'est pas établi ;
- **corrigé dans les scripts** : `purger_pr` ([`commun.sh`](commun.sh)) supprime les PipelineRuns, puis leurs TaskRuns par le label `tekton.dev/pipelineRun`, et attend leur disparition, aux cinq endroits qui recréent un PipelineRun sous le même nom. Le test 5 vérifie en plus que les TaskRuns de A et de E appartiennent à leur PipelineRun (`non_repris`) : ses contrôles laissaient passer la reprise, et c'est la lecture de la provenance qui l'arrêtait. Troisième rejeu : réussi ;
- **pistes pour la plateforme** (non mesurées) : le rattrapage vérifie, avant de créer un PipelineRun, qu'aucun TaskRun de ce nom ne subsiste ; ou une règle d'admission refuse un PipelineRun dont un TaskRun enfant existe déjà. Aucun ticket trouvé chez tektoncd/pipeline (recherche du 30/10/2026) ; **décision du propriétaire (30/10/2026) : pas de ticket amont**. Pas de ticket non plus chez tektoncd/chains sur la suppression au premier plan (décision du propriétaire du 30/10/2026).

**Pod Security `restricted` des pods de build** ([`politique-restreint.log`](resultats/politique-restreint.log)). État de départ : `builds` sans label Pod Security, donc au niveau `privileged`. Le contexte de pod vient du gabarit depuis J4 (`runAsNonRoot`, `runAsUser: 65532`, `seccompProfile: RuntimeDefault`). Les 10 pods présents enfreignaient `restricted` sur deux points seulement, propres aux conteneurs : `allowPrivilegeEscalation` et `capabilities.drop` (label `enforce` en dry-run serveur).

Lu dans le code de Pipelines v1.15.5 :
- le drapeau `set-security-context` pose un contexte restreint (`allowPrivilegeEscalation: false`, `drop: [ALL]`, `runAsNonRoot`, `seccompProfile: RuntimeDefault`) sur les conteneurs ajoutés par Tekton : `prepare`, `place-scripts`, `working-dir-initializer`, le sidecar des résultats et l'affinity assistant (`pkg/pod/security_context_config.go`). **Pas sur les étapes** ;
- un TaskRun ne peut surcharger que les ressources d'une étape (`TaskRunStepSpec`), et le `podTemplate` ne porte qu'un contexte de pod. Le contexte des étapes vient donc de la tâche : `stepTemplate.securityContext`, couvert par sa signature ;
- un pod refusé par Pod Security fait échouer le TaskRun avec la raison `PodAdmissionFailed` (`isPodAdmissionFailed`, `taskrun.go`).

Mise en place :
- `set-security-context: "true"` (`kubectl patch`) ;
- `stepTemplate.securityContext` dans les deux tâches signées ([`publier-essai.yaml`](politique/taches/publier-essai.yaml), [`essai-confiance.yaml`](politique/taches/essai-confiance.yaml)), republiées par `taches` et `declencheurs` ; nouveau digest de la tâche en service : `836cd080…` ;
- labels `warn`, `audit` et `enforce` `restricted` sur `builds`, posés par l'étape (`enforce` : décision du propriétaire, ci-dessous). Ils ne sont pas dans `tekton/builds.yaml` : les tâches de J4 (`tekton/webhook.yaml`, `tekton/essai-signature.yaml`) n'ont pas de `stepTemplate`, et le rejeu de J4 serait touché. `tekton.sh signature`, qui réapplique ce fichier, conserve les labels (apply côté serveur, mesuré en dry-run).

| Essai | Résultat |
|---|---|
| Tâche en service signée **sans** son `stepTemplate`, sous `warn` et `audit` | Exécutée ; création du pod tracée dans l'audit de l'API (« would violate PodSecurity "restricted:latest" »), conteneur `step-publier` seul |
| Sous `enforce` : tâche en service (pipeline du gabarit) | **Exécutée** ; `prepare`, `place-scripts` et `step-publier` avec `allowPrivilegeEscalation: false` et `drop: [ALL]` ; aucune violation dans l'audit |
| Tâche d'essai de Trusted Resources (TaskRun) | **Exécutée** |
| Tâche signée sans `stepTemplate` | **Refusée** : `PodAdmissionFailed`, « violates PodSecurity », conteneur `step-publier` seul |
| Drapeau désactivé, tâche en service | **Refusée** : `PodAdmissionFailed`, conteneurs `prepare` et `place-scripts` seuls |

Pour le premier cas, l'étape lève `enforce`, puis le repose ; son piège le repose aussi en cas d'échec. Elle a été jouée deux fois de suite avec `enforce` permanent, avec les mêmes résultats. Ses deux exécutions vers l'image d'essai se suivaient sans attendre Chains : elles ont perdu 5 enveloppes en trois passages (récidive du constat majeur de J4, voir J4). Rejouée sérialisée (75 s) : signature de Chains attendue après chaque exécution, deux enveloppes exigées à chaque fois (62 → 64 → 66), mêmes résultats ; au rejeu de J1 à J6, 6 → 8 → 10. Les pods déjà présents ne sont pas expulsés : Pod Security ne juge qu'à l'admission (trois pods hors `restricted` au second passage, dont celui de J4). Après l'étape, les pods du test 5, des variantes de la porte et les cas de `builds` présentés à l'admission ne montrent aucune violation dans l'audit. Les règles d'admission rejouées ensuite donnent les mêmes décisions (37 cas, parité 36/36, 30 événements `PolicyViolation`).

**Décision du propriétaire (30/10/2026) : `enforce: restricted` sur `builds` dès J6 ; en J7, exemption des pods Kata par RuntimeClass**, qui passe par la configuration de k3s et demandera un accord séparé à ce moment-là.
- **Le conflit avec J7** : dès le niveau `baseline`, Pod Security refuse un conteneur privilégié et tout profil seccomp autre que `RuntimeDefault` ou `Localhost` (lu dans `pod-security-admission` de Kubernetes v1.35.0 : `check_privileged.go`, `check_seccompProfile_baseline.go`). Or J7 prévoit la construction dans un pod Kata, que l'ADR 0001 envisage en `privileged_without_host_devices` et que la règle `pods-isolation` admet en privilégié. Si la construction de J7 demande un conteneur privilégié ou un profil seccomp `Unconfined` (à mesurer en J7), `enforce` la refusera dans `builds`.
- **L'exemption** : `exemptions.runtimeClasses` de la configuration de Pod Security (vérifié dans le type `PodSecurityExemptions` de v1.35.0), par le drapeau `--pod-security-admission-config-file` du server k3s (correction de J7 : ce drapeau n'existe que dans RKE2 ; pour k3s v1.35.9, `kube-apiserver-arg: admission-control-config-file=…`). Un pod exempté échappe à tout Pod Security ; la règle Kyverno `pods-isolation` lui interdit toujours `hostNetwork`, `hostPID`, `hostIPC` et `hostPath`.
- **Options écartées** : `warn` et `audit` avec les contrôles de `restricted` portés par Kyverno (une seule barrière, par webhook) ; `warn` et `audit` seuls (un pod non conforme n'est que tracé).

**Horodatage automatique, par réconciliation périodique** ([`politique-horodatage.log`](resultats/politique-horodatage.log), [`politique/horodatage-cronjob.yaml`](politique/horodatage-cronjob.yaml), [`tsa/horodater.sh`](tsa/horodater.sh)). Le job de J5 devient un CronJob de l'espace `horodatage`. Chaque minute, un passage parcourt les dépôts de `builds/` dans Zot ; chaque tag `sha256-<digest>.att` y désigne une image attestée par Chains.
- **Source : Zot, pas l'API.** Le plan noté avant l'étape lisait les TaskRuns et PipelineRuns signés de `builds` par l'API. Il fallait pour cela un jeton dans `horodatage`, un rôle de lecture dans `builds`, une sortie vers l'API et une image avec kubectl à vérifier. Et les résultats `IMAGE_URL` et `IMAGE_DIGEST` viennent du pod de build, en zone hostile. Le passage lit Zot en anonyme, sans jeton (aucun volume de jeton dans le pod), avec la NetworkPolicy de J5 (DNS, TSA, Zot). Une exécution purgée de l'API reste horodatée (mesuré, voir plus bas). Un passage interrompu est repris par le suivant, par construction : chaque passage relit tout l'état de Zot (non mesuré).
- **Vérification avant le TSA.** Lu dans le code de cosign v3.1.4 (`AssembleNewBundleFromPayload`, appelé par `cosign bundle create`) : la clé n'y sert qu'à calculer son empreinte (`hint`), rien n'est vérifié. Le job de J5 aurait horodaté n'importe quelle enveloppe d'un tag `.att`, alors que `poc-ecriture` écrit dans `builds/**`. Le compte d'écriture des images de J7 y écrira aussi, et pourra écrire les tags `.att` si Zot ne permet pas de les lui interdire (voir les suites). Chaque enveloppe passe donc d'abord par `cosign verify-blob-attestation`, sur un bundle sans jeton : signature de la clé de Chains, sujet égal au digest de l'image (tiré du nom du tag), prédicat `https://slsa.dev/provenance/v1`. Mesuré sur l'hôte avant l'écriture du script, sans réseau ni cache TUF : enveloppe authentique acceptée ; autre digest, autre clé, autre prédicat refusés. Une enveloppe refusée est écartée (`REFUSEE` : ni jeton, ni bundle) sans arrêter le parcours, car Zot ne permet pas de la supprimer.
- **Tag `.att` illisible** : sonde faite hors de `builds/` ([`politique-horodatage-sonde-att.log`](resultats/politique-horodatage-sonde-att.log)). `cosign download attestation` échoue (code 1) sur un tag `.att` qui désigne un index OCI, ou dont la couche n'est pas du JSON. Une couche JSON qui n'est pas une enveloppe passe, puis elle est refusée. Zot refuse d'emblée un manifeste dont une couche manque. Avec `set -e`, le premier script aurait fait échouer chaque passage, indéfiniment. Ces échecs, comme celui de la liste des tags d'un dépôt, sont désormais comptés en anomalies (`ATTESTATIONS_ILLISIBLES`, `TAGS_ILLISIBLES`), et le parcours continue.
- **Vérification après le TSA** : avant sa publication, le bundle horodaté est revérifié de bout en bout (jeton exigé, racine de confiance du TSA ajoutée à la ConfigMap).
- `concurrencyPolicy: Forbid` (deux passages simultanés publieraient deux bundles pour une même enveloppe) ; `startingDeadlineSeconds: 120` ; `activeDeadlineSeconds: 300` (avec `Forbid`, un passage bloqué retiendrait les suivants).

**Témoins**, posés dans `builds` par `poc-ecriture` (le compte d'écriture général) et laissés en place, puisque Zot ne permet pas de les supprimer :
- `builds/essai-j6-autre-cle` : la provenance de Chains, réécrite pour l'image témoin et signée en DSSE par une clé jetable. Sur l'hôte, sa propre clé la vérifie, celle de Chains la refuse ;
- `builds/essai-j6-autre-sujet` : une enveloppe authentique de Chains, posée sur l'image témoin. Sur l'hôte, elle est acceptée pour le digest de l'image d'essai et refusée pour celui du témoin ;
- `builds/essai-j6-att-illisible` : un tag `.att` dont la couche n'est pas du JSON. Sur l'hôte, `cosign download attestation` échoue.

**Mesures**, en deux exécutions de l'étape. La prédiction est écrite par l'étape avant le premier passage, à partir des enveloppes et des bundles comptés dans Zot.
- **Première exécution** ([`politique-horodatage-rattrapage.log`](resultats/politique-horodatage-rattrapage.log)) : deux témoins, script d'avant la protection des tags `.att` illisibles ;
- **seconde exécution** ([`politique-horodatage.log`](resultats/politique-horodatage.log)) : avec le témoin illisible, et le PipelineRun supprimé de l'API (TaskRun compris) entre sa signature par Chains et le passage.

| Passage | Prédiction | Mesure | Requêtes de jeton reçues par le TSA |
|---|---|---|---|
| 1re exécution, rattrapage (31 s) | 10 horodatées, 5 déjà, 2 refusées | **10 horodatées** (enveloppes des exécutions de J6), 5 déjà (J5), 2 refusées | **10**, toutes du pod du passage |
| 1re exécution, après une exécution signée (9 s) | les nouvelles enveloppes | **2 horodatées** (TaskRun et PipelineRun `j6-horodatage`), 15 déjà, 2 refusées | **2** |
| 1re exécution, sans nouveauté (5 s) | aucune | 0 horodatée, 17 déjà, 2 refusées ; étiquettes de `horodatage/bundles` inchangées | **0** |
| 2e exécution, premier passage (4 s) | 0 horodatée, 17 déjà, 2 refusées, 1 anomalie | conforme ; le témoin illisible, parcouru en premier, est compté en anomalie | **0** |
| 2e exécution, après une exécution signée **puis supprimée de l'API** (9 s) | les nouvelles enveloppes | **2 horodatées**, 17 déjà, 2 refusées, 1 anomalie | **2** |
| 2e exécution, sans nouveauté (4 s) | aucune | 0 horodatée, 19 déjà, 2 refusées, 1 anomalie ; étiquettes inchangées | **0** |

- à chaque passage, les témoins sont traités avant `builds/essai-webhook` (ordre du catalogue). Les deux premiers sont refusés pour leur motif : « accepted signatures do not match threshold » (autre clé), « provided artifact digest does not match any digest in statement » (autre sujet). Le troisième est compté en anomalie (`ATTESTATIONS_ILLISIBLES`). Le TSA ne reçoit aucune requête pour eux, et le parcours continue ;
- **latence mesurée : 18 s puis 46 s**, entre la dernière écriture `.att` de Chains (audit de Zot) et le jeton. La borne est la période (60 s) plus la durée du passage, environ 3 s par enveloppe à horodater ;
- **une exécution purgée de l'API reste horodatée** : à la seconde exécution, PipelineRun et TaskRun étaient supprimés avant le passage, seul Zot gardait leurs enveloppes ;
- **un bundle par enveloppe** : 19 bundles pour 19 enveloppes de Chains (`essai-signature` et `essai-webhook`, même digest), aucun pour les trois images témoins ;
- **invariant apparié par signature** (30/10/2026, après la récidive du constat majeur de J4) : l'égalité des nombres ne tient plus, car une enveloppe horodatée a ensuite été perdue du tag `.att` (64 bundles pour 63 enveloppes). Enveloppes et bundles sont désormais appariés par la signature de l'enveloppe : une enveloppe sans bundle est fatale, les bundles orphelins sont listés, et leur nombre ne doit pas augmenter pendant l'étape. La prédiction du premier passage devient le nombre d'enveloppes sans bundle. Troisième exécution, 141 s : 67 enveloppes, 68 bundles, 0 sans bundle, 1 orphelin (le `TaskRun` de `j6-sans-restriction` du 30/10/2026 à 09:48:49), prédiction de 0 horodatée tenue ; à la fin, 69 enveloppes, 70 bundles, aucun nouvel orphelin ; au rejeu de J1 à J6, sur un cluster neuf : 0 orphelin ;
- **constat de mesure, corrigé** : la première tentative de cette troisième exécution s'est arrêtée dès la pose des témoins, code 141. Le script lisait la première enveloppe par `cosign download attestation … | head -1` : `head` fermait le tube avant la fin de l'écriture de cosign, arrêté par SIGPIPE, ce que `pipefail` rend fatal. Le tag porte désormais 66 enveloppes (376 ko). La sortie passe par un fichier. Revue de tous les tubes fermés tôt des scripts (`| head`, `| grep -q`) : trois autres sont exposés quand journaux et bundles grossissent, tous dans `tsa.sh` (`referrers | jq | head -2`, déjà plus de 4 ko pour 72 bundles ; `kubectl logs | grep -q` sur le conteneur de renouvellement ; journaux du serveur TSA `| head -5`). Ils passent aussi par un fichier ; rejoués sans arrêt par le rejeu de J1 à J6 (`tsa.sh deployer` et `chemins`). Les autres lisent des sorties de quelques lignes : le risque reste possible si l'écrivain écrit en plusieurs fois, mais il n'a jamais été observé ;
- **chemin de la porte** (cosign v3.1.4, bundles de `horodatage/bundles`, jeton exigé, racine du TSA) : 19 attestations vérifiées ;
- pod du passage sur `sc-confiance`, compte `horodatage`, sans volume de jeton ; entre les deux exécutions, le CronJob a tourné seul, en passages de 4 à 5 s, tous réussis ;
- **mode « une image » de J5 conservé** ([`politique-horodatage-mode-image.log`](resultats/politique-horodatage-mode-image.log)), avec le script protégé : un job de `tsa/horodatage-job.yaml`, lancé à la main, réussit sur `essai-signature` (déjà horodatée) ; il échoue sur le témoin `autre-cle` (refusé) et sur le témoin illisible (anomalie). `tsa.sh horodater` n'avait pas été rejoué, pour ne pas écraser le journal de J5 ; le rejeu de J1 à J6 l'a rejoué : 5 enveloppes horodatées, un bundle par enveloppe, reprise sans nouvel horodatage ([`tsa-horodater.log`](resultats/tsa-horodater.log)).

**Rattrapage des webhooks perdus** ([`politique-rattrapage.log`](resultats/politique-rattrapage.log), [`politique/rattrapage.yaml`](politique/rattrapage.yaml), [`politique/rattrapage/main.go`](politique/rattrapage/main.go)). Ce point traite le constat du premier rejeu de J1 à J5 : un push perdu quand l'EventListener est injoignable.
- **Lu dans le code de Forgejo v15.0.11** :
  - `Deliver` (`services/webhook/deliver.go`) marque la tâche livrée (`MarkTaskDelivered`) **avant** l'envoi. Un échec reste donc « livré », avec `IsSucceed=false`, et n'est jamais retenté. Au démarrage, `populateWebhookSendingQueue` ne remet en file que les tâches jamais tentées.
  - Le « replay » (`ReplayHookTask`) n'existe que par la route web `/settings/hooks/{id}/replay/{uuid}`. Il faut une session : les authentifications Basic et OAuth2 ne sont pas tentées hors de l'API (`services/auth/method/basic.go`, `oauth2.go`). Il faut aussi l'UUID de la tâche, qu'aucune route de l'API n'expose.
  - L'API n'offre que `POST hooks/{id}/tests`, réservé à un administrateur du dépôt.
  - Forgejo signe chaque livraison à l'envoi, avec le secret du webhook (`AddDefaultHeaders`).
- **Décision du propriétaire (30/10/2026)**. Trois options lui ont été présentées :
  - relivraison par `hooks/{id}/tests`, qui place dans la zone de confiance un jeton Forgejo d'administrateur du dépôt, capable de pousser du code ;
  - livraison signée avec le secret HMAC, monté dans un second pod ;
  - PipelineRun créé directement.

  Option retenue : **PipelineRun direct**. Le rattrapage n'utilise ni le secret HMAC ni un jeton Forgejo.
- **Réconciliateur.** Le CronJob `rattrapage` de `declencheurs` passe chaque minute (`Forbid`, `startingDeadlineSeconds: 120`, `activeDeadlineSeconds: 120`).
  - Il lit la tête de `main` dans Forgejo, en lecture anonyme avec la CA du PoC.
  - Si `sample-app-<commit>` manque dans `builds`, il crée ce PipelineRun depuis la TriggerTemplate en service, comme Triggers v0.37.2 (`pkg/template/resource.go` : remplacement textuel de `$(tt.params.…)`, `$(` doublé, `$(uid)`).
  - Il reprend les contrôles du filtre CEL, que ce chemin contourne : dépôt, branche, commit de 40 caractères hexadécimaux.
  - Il vérifie le gabarit rendu : un seul PipelineRun `tekton.dev/v1`, dans `builds`, nommé `sample-app-<commit>` (anti-rejeu de J4), sans variable restante.
  - Il pose le label `poc.test/declencheur: rattrapage` à la place des labels de Triggers.
  - Sur ce chemin, le commit est confronté à Forgejo, ce que la livraison ne fait pas avant J7.
- **Code maison dans la zone de confiance** : 246 lignes de Go, bibliothèque standard seule.
  - Compilé avec le Go 1.26.10 de `mise.toml`, vérifié par sum.golang.org. Deux compilations indépendantes, cache vide compris, donnent le même binaire `f6d7dcc6…`.
  - Image d'une seule couche sur base vide, sans shell : `linux/amd64`, utilisateur 65532, même digest `c3992728…` à chaque assemblage.
  - Écartés : le busybox de l'image d'outils, dont le `wget` ne vérifie pas les certificats TLS ; kubectl comme client HTTPS de Forgejo, qui demande un nom d'utilisateur faute d'identité.
- **Droits.**
  - Jeton projeté de 10 min, envoyé à l'API seulement : deux clients HTTP, aucune redirection suivie. Un jeton monté d'office demande 3607 s, mais l'API lui en accorde 365 jours (mesuré : [`politique-rattrapage-sonde-jeton.log`](resultats/politique-rattrapage-sonde-jeton.log) ; aucun drapeau `--service-account-*-token-expiration` dans les arguments de l'API de k3s, valeur par défaut).
  - Lecture du seul gabarit `sample-app` ; lecture et création de PipelineRuns dans `builds`.
  - NetworkPolicy limitée aux pods du rattrapage : DNS, Forgejo :3000, API :6443. Elle n'est pas en vigueur pendant la première seconde du conteneur (voir les constats), soit presque toute la durée d'un passage.

**Mesures** (septième exécution de l'étape, après le test 5 rejoué ; [`chrono.tsv`](resultats/chrono.tsv)). Les six précédentes : chaîne Go de `mise` mal choisie (le `GOROOT` de Go 1.24.7 exporté par `mise`), digest de l'image pas encore épinglé, fenêtre de démarrage et libellé mal découpé dans l'essai réseau, erreur `pipefail`, passage de rattrapage manqué à la seconde près (voir les constats), puis une réussite qui comparait c1 au PipelineRun du test 5 (cette comparaison supposait l'ordre du rejeu : elle se fait désormais entre c1 et c2, créés dans l'étape). Rejouée en `slsa-tekton` le 30/10/2026 ([`politique-rattrapage.log`](resultats/politique-rattrapage.log), 474 s) : mêmes résultats aux mêmes essais (c1 rattrapé dans la seconde de la réactivation), plus les lignes `internalParameters` et « porte » du tableau. Un premier passage s'était arrêté sur l'invariant d'horodatage : 64 bundles pour 63 enveloppes, une enveloppe perdue avant l'étape (récidive du constat majeur de J4). Rejouée par le rejeu de J1 à J6 (452 s) : mêmes résultats ; à la fin, 21 enveloppes, 21 bundles, 0 orphelin.

| Essai | Mesure |
|---|---|
| Premier passage. Prédiction : `PRESENT` pour `6391fd43…` | **Conforme** : `PRESENT`, rien n'est créé. Forgejo et l'API répondent au premier essai, sans doute avant que la NetworkPolicy ne soit posée (fenêtre de démarrage). Pod sur `sc-confiance`, sans jeton monté d'office, jeton projeté de 600 s |
| Sorties d'un pod au même label | Une fois la règle posée : **Forgejo, l'API (nœud et service) et le DNS seulement**. Fermés : Zot, SSH de `sc-stockage`, kubelet de `sc-build`, pod de l'EventListener, TSA, OpenBao. Fenêtre de démarrage : voir les constats |
| Webhook perdu : EventListener à 0 réplique, puis push d'un nouveau commit c1 (`e537a1db…`) | Forgejo fait **une seule tentative**, en échec (« connect: connection refused », journal de Forgejo) |
| EventListener rétabli et joignable, puis 150 s d'attente | **Aucune relivraison** : un seul échec dans le journal, aucun PipelineRun pour c1, aucune création demandée à l'API (audit) |
| Rattrapage : CronJob réactivé | `CREE` : PipelineRun de c1 créé **1 s après la réactivation** (push à 00:51:48, réactivation à 00:54:25, création à 00:54:26), une seule création (201, compte `rattrapage`). Exécuté, `TrustedResourcesVerified=True`, signé par Chains |
| Passage suivant | `PRESENT` : aucune création |
| Horodatage | L'exécution rattrapée a été horodatée par le CronJob d'horodatage dès le passage suivant sa signature : 31 bundles pour 31 enveloppes |
| Course : EventListener et rattrapage actifs, push de c2 (`1e290e1d…`) | Un seul PipelineRun, créé par l'EventListener (201), signé par Chains ; le passage suivant du rattrapage voit `PRESENT`. Deux créations simultanées donneraient un 409, que le réconciliateur traite (`DEJA`) ; ce cas n'a pas été mesuré |
| Comparaison des deux chemins : c1 (rattrapage) et c2 (EventListener) | **Spec identique**, commit excepté : `depot` octet pour octet, pipeline signée, gabarit de pod, compte. Les provenances de Chains, retrouvées par l'UID de chaque PipelineRun (`invocationId`), ont le **même `runSpec`** (paramètres externes), commit excepté. Elles ne sont pas identiques pour autant en `slsa-tekton` : voir la ligne suivante |
| `internalParameters` signés (`slsa-tekton`). Prédiction : seuls les labels de chaque créateur diffèrent | **Conforme.** Drapeaux de Pipelines et annotations identiques, au niveau du PipelineRun comme du TaskRun de l'entrée `pipelineTask`. Labels : `poc.test/declencheur: rattrapage` pour c1 ; `triggers.tekton.dev/eventlistener: forgejo`, `trigger: sample-app-push` et `triggers-eventid` (propre à chaque livraison) pour c2. Le TaskRun diffère en plus par le nom et l'UID de son PipelineRun. Chains signe ces labels sans les vérifier : ce sont des déclarations du créateur |
| Porte sur la provenance de chaque chemin, jugée juste après sa signature (les règles de tâches de la porte ne jugent que la plus récente d'un digest ; vérifié avant chaque jugement) | **Même verdict** que la tâche en service : règles de source seules en échec (attendu jusqu'à J7), `trusted_task.trusted` parmi les succès. L'écart des labels est sans effet sur la porte |
| `main` remise à `6391fd43…` (force-push) | Tête servie par Forgejo. Livraison acceptée, puis refusée à la création (409, anti-rejeu). `PRESENT` pour le rattrapage ; PipelineRun du test 5 inchangé (créé à 00:49:09) |

**Constats.**
- **Fenêtre de démarrage des NetworkPolicy de sortie (kube-router de k3s)** ([`politique-rattrapage-sonde-fenetre.log`](resultats/politique-rattrapage-sonde-fenetre.log)).
  - La troisième exécution de l'étape, la première à atteindre l'essai réseau, enchaînait les connexions dès le lancement du conteneur : elle a joint Zot et le SSH de `sc-stockage`. Une contre-épreuve sur un pod gardé en vie les montre fermés.
  - Sonde (trois pods, une tentative vers Zot toutes les 0,5 s) : Zot est joignable à 0 ms, et jusqu'à 510 ms une fois, puis fermé avant 1 s.
  - **Une sortie interdite passe donc pendant la première seconde d'un conteneur**, le temps que kube-router pose la règle. C'est l'envers du délai d'entrée de J5.
  - L'étape mesure désormais la fenêtre, puis la matrice des sorties une fois la règle posée.
  - **Pour J7** : la zone build (« egress = 0 ») ne peut pas compter sur une NetworkPolicy seule pendant cette seconde. Un pod de build hostile aurait le temps d'exfiltrer. À traiter avec Kata et la mesure de J7. **Mesuré en J7** : Kata ne ferme pas la fenêtre (Zot joignable jusqu'à 540 à 570 ms après le lancement du conteneur dans les 12 essais, contre 0 à 10 ms sous runc dans 11 essais sur 12, et 500 ms une fois), et un pod Kata privilégié contourne la politique par usurpation d'adresse (voir « Réseau des pods Kata »).
- **Réactivation d'un CronJob** : le contrôleur lance aussitôt le passage manqué, dans la limite de `startingDeadlineSeconds`, parfois dans la seconde même. À la cinquième exécution, ce passage a créé le PipelineRun de c1 (201 dans l'audit). Mais l'étape attendait un passage créé strictement après l'instant de réactivation, à la seconde près : elle a lu le passage suivant (`PRESENT`) et conclu à tort à un échec. L'instant de référence est désormais pris une seconde plus tôt, et après la tête servie par Forgejo pour la course et la remise à zéro.
- **Erreurs du script, corrigées** : à la troisième exécution, le libellé « API(point d'accès) », découpé sur son espace, a fait tester un hôte nommé « d'accès) » ; à la quatrième, `n=$(kubectl get … | wc -l)` sur un PipelineRun absent a arrêté l'étape (`pipefail` et `set -e`), sans message, après le retour de l'EventListener.

**Porte de release (Conforma)** ([`politique-porte.log`](resultats/politique-porte.log), [`politique/porte.yaml`](politique/porte.yaml), [`politique/porte-job.yaml`](politique/porte-job.yaml), [`politique/porte/`](politique/porte/)). Ce point mesure la réserve de la décision C : la bibliothèque de Conforma (`slsa3`, `trusted_task`) appliquée à une vraie provenance de Chains.

Lu dans le code de la bibliothèque v1.0.28 et de Chains v0.29.9 :
- la bibliothèque ne lit les tâches d'une provenance SLSA v1 que dans le **contenu** des entrées `pipelineTask` de `resolvedDependencies`, un TaskRun encodé en base64 (`lib/tekton/task.rego`) ;
- Chains n'écrit ce contenu qu'en buildType `https://tekton.dev/chains/v2/slsa-tekton` (`AddTektonTaskDescriptor`). En `…/v2/slsa`, configuré en J4, il n'écrit que l'URI et le digest de la tâche (`AddSLSATaskDescriptor`). Le buildType `slsa-tekton` ajoute aussi les labels et annotations du PipelineRun à `internalParameters` ;
- la bibliothèque ne juge que la provenance de PipelineRun **la plus récente** d'un digest (maximum de `finishedOn`, `release/lib/attestations.rego`) ;
- `trusted_task` épingle par digest avec l'ancien format de données (`trusted_tasks`). Le nouveau format (`trusted_task_rules`) est désactivé par défaut et ne compare que des motifs de dépôt.

Mise en place :
- **où** : depuis l'hôte, `ec` reste bloqué au moins 5 min sur la lecture du bundle de la tâche, sans verdict ([`politique-porte-sonde-hote.log`](resultats/politique-porte-sonde-hote.log), sonde du prototype arrêtée par son propre `timeout 300`, code 124 ; l'issue de `ec` seul n'est pas mesurée). La provenance nomme ce bundle en `sc-stockage.poc.test`, que l'hôte ne résout pas. La porte tourne donc dans un Job de l'espace de confiance `porte` : Pod Security `restricted`, règle `zone-confiance`, compte sans jeton ni droit, NetworkPolicy limitée au DNS et à Zot ;
- **image** : une couche sur base vide. Elle contient `ec`, à l'empreinte du verrou, et `policy/release` et `policy/lib` de la bibliothèque sans les tests (76 fichiers Rego). Digest reproductible `e77994c2…` ;
- **politique** ([`politique/porte/policy.yaml`](politique/porte/policy.yaml)) :
  - collection `slsa3` et règles `trusted_task` ;
  - règles du PoC ([`porte.rego`](politique/porte/porte.rego)) : témoin « tâches vues », et signature d'image explicite, reprise du banc C ;
  - `allowed_builder_ids` remplacé par le builder du PoC (défaut de la bibliothèque : `https://tekton.dev/chains/v2`) ;
  - **liste revue des tâches approuvées** ([`politique/porte/taches.yml`](politique/porte/taches.yml)), au format `trusted_tasks` (dépôt et digest), versionnée et jamais écrite par les scripts ; elle ne contient que la tâche en service (`836cd080…`) ;
- **essais** : une image par cas, avec un label propre, donc un digest distinct, puisque la bibliothèque ne juge que la provenance la plus récente d'un digest. Ces PipelineRuns utilisent des tâches signées par la clé des tâches, des bundles de `tekton/` et le gabarit de `declencheurs`. Premier passage (buildType `slsa` en service) : Chains basculé en `slsa-tekton` le temps des essais. Depuis la décision (`slsa-tekton` en service), c'est l'inverse pour le cas `slsa`, et le cas positif est l'exécution réelle de la tâche en service : la provenance jugée, la plus récente de `builds/essai-webhook`, doit commencer après le début du cas et désigner la tâche du TaskRun créé par ce PipelineRun (garde contre le défaut d'adoption).

| Cas | Prédiction (règles en violation) | Verdict |
|---|---|---|
| Provenance en buildType `slsa` (aucune tâche lisible) | témoin, `tasks.pipeline_has_tasks`, `slsa_build_scripted_build.build_task_image_results_found`, règles de source | **Conforme** : refus |
| Même provenance, règles `trusted_task` seules | admise | **Admise** : `trusted_task.trusted` passe à vide |
| Tâche en service, dans la liste revue (`slsa-tekton`) | règles de source seulement | **Conforme** : `trusted_task.trusted` et le témoin parmi les succès ; avertissement `trusted_task.tagged` (bundle épinglé sans tag) |
| Tâche signée par la clé des tâches, publiée dans `tekton/tasks/publier-hors-liste`, absente de la liste | règles de source et `trusted_task.trusted` | **Conforme** : « uses an untrusted task reference » |
| Autre version de la tâche en service (même dépôt, digest non listé) | règles de source et `trusted_task.trusted` | **Conforme** |
| Image jamais présentée à Chains | `builtin.image.signature_check`, `builtin.attestation.signature_check` | **Conforme** |
| Témoin `essai-j6-autre-cle` (attestation signée par une autre clé) | les mêmes | **Conforme** |

Sept verdicts sur sept conformes à la prédiction, en 0 à 1 s par jugement (durée du conteneur `ec`). Les règles de source (`slsa_source_correlated.*`, `slsa_source_version_controlled.materials_format_okay`) échouent sur tous les essais. La tâche d'essai n'émet pas de source git (`CHAINS-GIT_*`), et la porte ne reçoit pas de source attendue. **Échec attendu jusqu'à J7** ; ces règles restent incluses. La provenance d'un PipelineRun pèse 2 513 à 2 519 octets en `slsa`, et 11 929 à 11 987 octets en `slsa-tekton`. Rejouée après la décision : sept verdicts sur sept, mêmes prédictions.

**Constats.**
- **Succès à vide de `trusted_task`** avec le buildType de J4 : aucune tâche n'est lue, donc aucune n'est refusée, et `trusted_task.trusted` figure parmi les succès. Seuls `tasks.pipeline_has_tasks` (collection `slsa3`) et le témoin du PoC refusent. Avec les règles `trusted_task` seules, l'image est **admise**.
- **Seule la provenance la plus récente compte.** Au premier passage, l'image approuvée portait trois provenances de PipelineRun ; les deux plus anciennes désignaient des versions de tâche non listées, puisque chaque signature de tâche est neuve. Après la décision, `builds/essai-webhook` porte 29 provenances de PipelineRun : 12 avec la tâche listée, 15 avec une tâche non listée (exécutions antérieures), 2 sans tâche (J4). `trusted_task.trusted` passe sur la plus récente. Au rejeu de J1 à J6 : 9 provenances (6 listées, 1 non listée, 2 sans tâche : celles de J4, dont l'entrée `pipelineTask` n'a ni `uri` ni digest en `slsa-tekton`). Lu dans la règle, non mesuré : une construction ultérieure du même digest par une tâche non listée ferait refuser une image déjà publiée.
- **Contrôle 9 hors de la porte.** `ec validate image` n'a pas d'option d'horodatage. Le contrôle 9 reste vérifié par cosign, sur le chemin retenu en J5. Il sera joint à la porte en J8 (test 8). **Fait en J8** : conteneur `horodatage` du Job de la porte, lié aux enveloppes jugées par ec (voir « Test 8 »).

**Décision du propriétaire (30/10/2026) : buildType `slsa-tekton`.** Les règles `trusted_task` et `tasks` de la bibliothèque opèrent sur la provenance en service.
- **Liste revue** : la tâche en service est signée une fois, et le fichier signé est versionné ([`politique/taches/publier-essai.signee.yaml`](politique/taches/publier-essai.signee.yaml)). Mesuré : le même fichier signé, poussé deux fois, donne le même digest (`836cd080…`) ; le même contenu signé de nouveau en donne un autre (`f9be3b6a…`), les deux fichiers ne différant que par l'annotation de signature. `declencheurs` refuse de déployer si le fichier versionné ne correspond plus au gabarit rendu (signature exceptée), ou si son digest manque à la liste. `SIGNER=1` refait la signature dans le dépôt, puis la liste est à revoir. La revue, c'est la relecture du commit par le propriétaire avant tout push.
- **Suites** : les labels et annotations du PipelineRun entrent dans les `internalParameters` signés. Traité ci-dessous (`internalParameters` en `slsa-tekton`).
- **Effet sur le rejeu** : `tekton/chains/chains-config.yaml` passe en `slsa-tekton`. Au prochain rejeu, J4 et J5 produiront donc des provenances `slsa-tekton`, alors que leurs mesures datent du mode `slsa`. Aucune politique ne compare le buildType (vérifié dans les fichiers : la politique du banc C juge le builder, la source et les dépendances ; le contrôle 9 de J5, la seule signature de l'attestation). L'horodatage de provenances `slsa-tekton` est déjà observé dans les journaux du CronJob (`builds/essai-porte`, `DEJA_HORODATEE`). **Mesuré au rejeu de J1 à J6** : J4 et J5 donnent les mêmes résultats en `slsa-tekton`. Seul écart : l'entrée `pipelineTask` sans `uri` du PipelineRun de J4 (référence locale), qui arrêtait le décompte de la porte (corrigé).

**`internalParameters` en `slsa-tekton`** ([`politique-rattrapage.log`](resultats/politique-rattrapage.log), [`politique-porte.log`](resultats/politique-porte.log), [`politique-droits.log`](resultats/politique-droits.log)).

Lu dans le code :
- **Chains v0.29.9** : en `slsa-tekton`, `internalParameters` contient les drapeaux de Pipelines, puis **tous les labels et annotations du PipelineRun** (ou du TaskRun), tels qu'au moment de la signature (`TektonInternalParameters`, `internal_parameters.go`). En `slsa`, seulement les drapeaux. Aucune clé de configuration ne permet d'y ajouter une valeur : la configuration n'offre que `builder.id` et `builddefinition.buildtype` pour la provenance (`pkg/config/config.go`). Le TaskRun complet de l'entrée `pipelineTask` est sérialisé tel quel, métadonnées comprises (`managedFields` aussi).
- **Pipelines v1.15.5** : les labels et annotations de la Pipeline résolue sont recopiés sur le PipelineRun, **sans écraser ceux du PipelineRun** (`storePipelineSpecAndMergeMeta`) ; de même de la Task vers le TaskRun (`taskrun.go`). Ceux du PipelineRun sont propagés à ses TaskRuns.
- **Bibliothèque de Conforma v1.0.28** : la liste des tâches requises est choisie par un label, `build.appstudio.redhat.com/build_type` du TaskRun, à défaut `pipelines.openshift.io/runtime` des `internalParameters` (`lib/tekton/pipeline.rego`). La porte ne fournit aucune liste (`required-tasks`, `pipeline-required-tasks`) ; l'étape `porte` le vérifie désormais. Si elle en fournissait plusieurs, le créateur du PipelineRun choisirait la sienne par un label (lu, non mesuré).

Mesuré :
- **Deux chemins de création, même verdict** (étape `rattrapage`, tableau ci-dessus) : seuls les labels posés par chaque créateur diffèrent, aux deux niveaux. La porte rend le même verdict sur la provenance de chacun.
- **Qui peut écrire ces labels.** À la création : l'EventListener, le rattrapage et les administrateurs, dans `builds`. Ensuite, ni l'EventListener, ni l'opérateur, ni les comptes `build`, `horodatage`, `porte` et `rattrapage` (14 vérifications ajoutées à la matrice, 89 sur 89). Parmi les **72 comptes de service du cluster** sous kube-router (journal de ce passage au commit `8f05b2c`), trois seulement peuvent modifier un PipelineRun de `builds` : les contrôleurs de Pipelines et de Chains, et le ramasse-miettes de Kubernetes (`kube-system:generic-garbage-collector`, qui gère propriétaires et finaliseurs). S'y ajoutent les administrateurs du cluster. Sous Cilium avec le HelmChart de k3s (76 comptes, journal au commit `1c4798d`), un quatrième compte s'y ajoutait, `kube-system:helm-cilium` du contrôleur Helm de k3s, à `cluster-admin` (voir « Mesure de Cilium », limites). Depuis l'option (b) (75 comptes, journal actuel), les trois mêmes qu'avant, conformes à la prédiction ; la matrice reste à 89 sur 89. Ni Kyverno, ni les résolveurs, ni Triggers. La première prédiction, tirée de la matrice, avait oublié le ramasse-miettes ([`politique-droits-premiere-prediction.log`](resultats/politique-droits-premiere-prediction.log)). L'admission ne juge pas une modification qui ne touche que les métadonnées (`matchConditions` de `tekton-references`, lu). Chains lit les labels à la signature, après l'exécution.
- **Constat** : dans le TaskRun signé, l'annotation `tekton.dev/signature` est celle de la **pipeline** en service (`MEUCIA+mcZrw…`, lue dans son bundle), pas celle de la tâche (`MEUCIGnBv80D…`). Les annotations du PipelineRun, reçues de la Pipeline, sont propagées au TaskRun et priment sur celles de la Task. Aucune politique ne la lit, et `trusted_task` épingle la tâche par digest ; un vérificateur qui la lirait attribuerait à la tâche la signature de la pipeline.

**Conséquence pour le doc 02 §3** : `hermetic`, `isolation` et `cpuModel` ne peuvent pas être inscrits « par la configuration Chains ». Le seul canal vers `internalParameters` est un label ou une annotation du PipelineRun, déclaration de son créateur ou de la Pipeline signée, que Chains signe sans la vérifier. **Décision du propriétaire (30/10/2026) : choix reporté à J7**, une fois `runtimeClassName`, réseau et nœud mesurés sous Kata ; aucune valeur de plateforme n'est inscrite d'ici là. **Puis option (c) retenue le 30/10/2026**, à la validation du plan de J8. Options présentées, avec ce que chacune couvre :
- (a) labels posés par les créateurs de confiance (gabarit de `declencheurs`, rattrapage) : les trois valeurs, comme déclarations. Leur vérité repose sur des règles Kyverno à écrire : labels exigés à la création, cohérence avec le gabarit de pod, modification refusée sauf aux contrôleurs (la règle actuelle ignore les changements de métadonnées). Après la création, les contrôleurs de Pipelines et de Chains, le ramasse-miettes et les administrateurs peuvent les changer ;
- (b) labels de la Pipeline signée, le PipelineRun n'ayant pas le droit de poser ces clés (règle Kyverno) : les trois valeurs, comme déclarations signées par la plateforme, mais une valeur par pipeline, pas par exécution ; même fenêtre de modification ;
- (c) rien dans `internalParameters`, la porte juge des faits du TaskRun signé : `isolation` par `runtimeClassName`, seulement s'il est écrit dans la spec (pas s'il vient d'un `default-pod-template` ou d'une mutation) ; `hermetic` et `cpuModel` ne sont pas des champs du pod et demandent une autre réponse (`cpuModel` par un `nodeSelector` du gabarit, à mesurer). Le doc 02 et l'ADR 0001 changeraient.

**Droits** ([`politique-droits.log`](resultats/politique-droits.log), [`politique-droits.tsv`](resultats/politique-droits.tsv), [`politique/droits.txt`](politique/droits.txt), [`politique/droits.yaml`](politique/droits.yaml)) :
- rôle sur mesure `operateur-builds` (groupe `operateurs`), **en lecture seule** : PipelineRuns, TaskRuns, pods, journaux et événements de `builds`. Les rôles agrégés `edit` et `admin` (`tekton-aggregate-edit`) ne conviennent pas : ils donneraient `pods/exec` et la lecture des secrets de l'espace ;
- **89 vérifications `kubectl auth can-i`, toutes conformes** (deux ajoutées avec le constat d'adoption : suppression de PipelineRuns refusée à l'EventListener et au compte `build`, comme à l'opérateur et au rattrapage ; quatorze avec les `internalParameters` : modification des PipelineRuns de `builds` refusée à l'EventListener, à l'opérateur et aux comptes `build`, `horodatage` et `porte`, accordée aux seuls contrôleurs de Pipelines et de Chains). Compte `porte` : aucun droit (ni PipelineRuns, ni ConfigMaps, ni secrets, ni pods, ni Jobs). Compte `rattrapage` : lecture du seul gabarit `sample-app` (ni un autre gabarit, ni la liste, ni sa modification), lecture et création de PipelineRuns dans `builds` ; ni modification ni suppression de PipelineRuns, ni TaskRun, ni PipelineRun hors de `builds`, ni secrets, ni pods, ni CronJobs. Compte `horodatage` du CronJob : aucun droit sur l'API, ni lecture des TaskRuns et PipelineRuns de `builds`, ni secrets, ni création de pods. Compte `build` : aucun droit, et `can-i --list` ne montre que les droits de découverte communs à tout compte. EventListener : seulement ses lectures et la création de PipelineRuns dans `builds`. Opérateur : ni `taskruns/status` ni `pipelineruns/status` (test 3), ni modification des TaskRuns, ni `exec`, `attach`, `portforward` ou conteneur éphémère, ni secrets, ni `serviceaccounts/token` dans `tekton-chains`, `openbao` et `tsa`, ni création de pods dans la zone de confiance ;
- `can-i` ne juge que le RBAC : un droit accordé reste soumis à l'admission (Kyverno, webhooks de Tekton) ;
- **audit de l'API depuis le dernier test 5** : le compte `el-forgejo` n'écrit que des `create pipelineruns` dans `builds`, **aucun refus 403**. Au passage du 30/10/2026 à 08:50, le dernier test 5 précédait l'étape `rattrapage` : 3 en 201 (A, E, c2) et 3 rejeux en 409 (F, G, remise à zéro de `main`). Au passage de 09:25, après le test 5 rejoué : 2 en 201 (A, E) et 2 en 409 (F, G). Aucun « forbidden » dans le journal de l'EventListener. **Portée corrigée** (rejeu de J1 à J6) : ce contrôle ne lit que le pod en cours, et l'étape `rattrapage` le recrée (EventListener à 0 réplique, puis 1). Le journal du test 5 n'existait donc déjà plus. Le contrôle lit désormais les conteneurs précédent et en cours du pod, et affiche la fenêtre lue : au rejeu, le pod créé à 12:16:55 par `rattrapage`, 8 lignes de 12:21 à 12:22, aucun « forbidden ». Pour le test 5, seules les écritures sont prouvées par l'audit ; un pod neuf démarre ses informateurs avec les mêmes droits. Le compte `rattrapage` n'écrit qu'une création de PipelineRun dans `builds` (201, c1), sans refus. L'audit ne journalise pas les lectures (politique de J1) : leur suffisance se lit au fonctionnement de l'EventListener et à son journal.
- **Constat de mesure, corrigé** : le journal d'audit de l'API tourne à 100 Mo (`audit-log-maxsize=100`, 10 fichiers gardés). Avec deux CronJobs à la minute, il a tourné en quelques heures (03:17). Le passage suivant de `droits` ne lisait que `audit.log` : il n'a plus trouvé les écritures de l'EventListener, et la section de l'EventListener a quand même conclu « OK », sur une sortie vide. Les lectures de l'audit passent désormais par `audit_api` (fichiers tournés compris, filtrés sur la VM), et les deux sections exigent au moins une écriture. `creations()`, la fonction de l'étape `rattrapage`, passe aussi par `audit_api` ; rejouée par le rejeu de J1 à J6.
- **Constat de mesure, corrigé** (rejeu de J1 à J6) : `droits` comptait 2 créations réussies de `el-forgejo` au lieu de 3. La création de A (12:13:08.741) tombait dans la seconde du début du test 5 (`12:13:08Z`) ; en comparaison de chaînes, « 08.741 » précède « 08Z » (« . » avant « Z »), et l'écriture était exclue. Un refus dans cette seconde aurait échappé au contrôle de la même façon. Même défaut à onze endroits des scripts : audit de l'API, audits d'OpenBao et de Zot, et événements, tous horodatés avec des fractions de seconde. Les horodatages des objets Kubernetes n'en ont pas. Comparaison faite désormais sur les 19 premiers caractères, seconde de début comprise. `droits` a été rejoué : 3 créations et 3 refus en 409. Les autres endroits (`restreint`, `horodatage`, `rattrapage`, J3 à J5) ne sont pas rejoués ; leurs contrôles ont passé au rejeu.

**Posture des pipelines (tekton-lint)** ([`politique-posture.log`](resultats/politique-posture.log), [`politique/posture/`](politique/posture/)). Accord du propriétaire (30/10/2026) : tekton-lint 1.2.4 avec un verrou npm. Projet « à surveiller » (Scorecard 5,8, doc 04), sans attestation de provenance npm ; la sécurité des références reste à Kyverno.
- **Verrou** (`package-lock.json`, généré le 30/10/2026 sans rien installer) : tekton-lint épinglé exactement, 90 paquets, tous servis par `registry.npmjs.org` avec leur intégrité sha512. L'intégrité de tekton-lint est celle relevée le 29/10/2026 (`sha512-7539…`, contrôlée à chaque passage). Un seul script d'installation, celui de `fsevents` (macOS, optionnel, non installé). Le verrou fige l'état du registre au 30/10/2026 ; node 22.22.0 satisfait `engines` (≥ 22).
- **Installation** hors du dépôt (`…/08/outils/tekton-lint`), par `npm ci --ignore-scripts` à chaque passage : 89 paquets. Le rejeu contacte donc `registry.npmjs.org` à chaque passage de `posture` (installation et signatures), comme il contacte les registres amont pour les vérifications de signature ; une indisponibilité du registre arrêterait l'étape. `npm audit signatures` : **89 signatures du registre vérifiées**, aucune invalide ni absente. Deux paquets ont aussi une attestation (`chokidar`, `fastq`), mais pas tekton-lint.
- **Configuration versionnée** ([`.tektonlintrc.yaml`](politique/posture/.tektonlintrc.yaml)) : les sévérités par défaut du paquet, sans tâches externes (`external-tasks` fait un `git clone` à chaque lancement) ni règles en JavaScript. Seul écart : `no-missing-resource` désactivée (ci-dessous). Cache dans le répertoire de travail : par défaut, l'outil crée `~/.tekton-lint` à chaque lancement.
- **Lu dans le code** : aucune règle ne porte sur les StepActions (`steps[].ref`), les specs en ligne ni les références par digest. Ces contrôles restent à Kyverno (`tekton-references`, `stepactions-interdites`). Les règles croisées entre pipeline et tâche (`no-extra-param`, `no-missing-param`, `no-undefined-result`) cherchent la tâche par son nom : une référence par résolveur, sans nom, est sautée.
- **Ressources jugées** : celles qui tournent, soit la TriggerTemplate `sample-app` (lue dans le cluster, définition seule), sa pipeline et sa tâche (lues dans leurs bundles de Zot, par digest) et la tâche d'essai `essai-confiance`. **Aucun signalement**, comme prédit après correction.
- **Première prédiction démentie** ([`politique-posture-premiere-prediction.log`](resultats/politique-posture-premiere-prediction.log), sortie brute comprise) :
  - `no-resourceversion` sur la TriggerTemplate lue dans le cluster, à cause du `resourceVersion` posé par le serveur. C'est un artefact de lecture : seule la définition est jugée désormais ;
  - `no-missing-resource`, deux fois : la règle signale comme introuvable toute référence par résolveur (« references task 'undefined' »), puis son rapporteur plante sur la clé `name` absente. L'erreur est rattrapée, mais le journal interne s'écrit sur la sortie standard, à la suite du JSON. **tekton-lint 1.2.4 ne lit pas les références par résolveur**, alors que le PoC les impose. La règle est désactivée ; on perd la détection d'une référence par nom vers une ressource absente, refusée de toute façon à l'admission (toute référence par nom l'est : cas `tr-locale` et `pr-locale`). **Décision du propriétaire (30/10/2026) : règle gardée désactivée.** À chaque nouvelle version de tekton-lint, on rejoue la ressource en service avec la règle active ; on la réactive le jour où elle lit les références par résolveur. Toute ligne hors du JSON compte désormais comme une erreur interne (KO).
- **Témoins** ([`politique/posture/cas/`](politique/posture/cas/), prédiction en tête de chaque fichier), 9 sur 9 :
  - chaque règle visée se déclenche : `no-latest-image`, `no-undefined-param`, `no-unused-param` (tâche et TriggerTemplate), `no-duplicate-param`, `no-missing-hashbang`, `no-extra-param` (tâche référencée par nom) ;
  - deux limites mesurées : le même paramètre en trop vers une tâche référencée par bundle n'est pas signalé, et une tâche absente référencée par nom non plus (règle désactivée).
- **Portée** : tekton-lint juge la cohérence des définitions (paramètres, résultats, images, scripts), pas leur sûreté. Sur une plateforme à bundles, ses règles croisées ne voient pas la tâche d'une pipeline. Il reste un contrôle de qualité avant signature, pas une barrière.

**Droits résiduels, consignés** : les contrôleurs de Pipelines et de Chains, le résolveur et **les intercepteurs de Triggers lisent tous les secrets du cluster**. Pour les intercepteurs, c'est vérifié dans le code : leur informateur de secrets porte sur tout le cluster (`cmd/interceptors` sans `WithNamespaceScope`). Les restreindre à un espace casserait l'informateur. Ces composants tournent tous en zone confiance, sous la règle `zone-confiance`. Depuis le 02/11/2026, les contrôleurs de Pipelines et de Chains ne lisent plus que les Secrets de `builds` (voir « Lecture des Secrets des contrôleurs bornée à builds ») ; depuis le même jour, les résolveurs ne lisent plus que ceux de `builds` (voir « Résolveurs bornés à builds, intercepteurs mesurés ») ; les intercepteurs gardent la lecture de tout le cluster.

**Limites et suites** :
- `builds` est en `enforce: restricted` : une tâche de la plateforme sans `stepTemplate` restreint est refusée à la création de son pod. La construction de J7 sous Kata demandera l'exemption par RuntimeClass (configuration de k3s, accord séparé) ;
- un PipelineRun recréé sous le même nom avant le passage du ramasse-miettes reprend le TaskRun de l'ancien sans rien exécuter, et Chains signe une provenance incohérente (constat de J6, ci-dessus). La suppression au premier plan ne l'empêche pas (Chains la défait) : les scripts suppriment explicitement les TaskRuns et le test 5 détecte une reprise ; la plateforme n'a pas encore de garde ;
- l'identifiant `poc-build` de Chains peut toujours écraser `.sig` et `.att` (constat de J4), mais il n'est plus monté que dans la zone de confiance ;
- `internalParameters` : aucune valeur de plateforme (`hermetic`, `isolation`, `cpuModel`) n'est inscrite. Chains ne les accepte que sous forme de labels ou d'annotations du PipelineRun, qu'il signe sans les vérifier ; choix du canal reporté à J7 (décision du propriétaire du 30/10/2026) ;
- horodatage automatique :
  - chaque passage relit toutes les enveloppes de `builds/` (catalogue, tags, téléchargements) : le coût croît avec leur nombre (4 à 5 s pour une vingtaine d'enveloppes). En production, il faudrait mémoriser le digest du tag `.att` déjà traité, ou lire les bundles en referrers quand Chains les publiera (tektoncd/chains#2096) ;
  - un refus n'est visible que dans le journal du passage : ni alerte, ni événement, puisque le compte n'a pas accès à l'API. À brancher sur la supervision ;
  - relancer `tsa.sh horodater` pendant que le CronJob tourne peut publier deux bundles pour une même enveloppe (deux écrivains sur une étiquette). Le rejeu lance J5 avant de créer le CronJob ;
  - une enveloppe perdue par la course du tag `.att` (constat de J4) n'est jamais horodatée, puisqu'elle n'existe plus dans Zot. Perdue après son horodatage, elle ne survit que dans `horodatage/bundles` (un bundle orphelin sur le cluster de J6, aucun au rejeu de J1 à J6) ;
  - une enveloppe est sautée dès que son étiquette existe dans `horodatage/bundles`. Une étiquette occupée d'avance par `poc-ecriture` ou `poc-horodatage` ferait donc sauter en silence une enveloppe authentique. Le contrôle de l'étape (chaque enveloppe a son bundle, apparié par signature) le verrait, mais pas le CronJob ;
  - un tag `.att` aux couches énormes dépasserait le volume de travail du pod (64 Mi) et ferait échouer chaque passage (non mesuré) ;
- rattrapage des webhooks :
  - seule la tête de `main` est rattrapée. Les commits poussés pendant une panne, puis recouverts par un push suivant, ne sont jamais construits ; c'est déjà le cas avec la livraison, qui ne construit que `after` ;
  - l'anti-rejeu repose sur l'objet PipelineRun (limite de J4). Un PipelineRun de la tête supprimé de l'API est recréé au passage suivant, avec une nouvelle provenance ;
  - un second chemin de création contourne les intercepteurs de l'EventListener (HMAC, filtre CEL). Le réconciliateur en reprend les contrôles et lit le commit dans Forgejo, mais un compte qui peut créer des PipelineRuns dans `builds` le peut aussi sans lui (même pouvoir qu'`el-forgejo`). Les règles de Kyverno et Trusted Resources s'appliquent aux deux chemins ;
  - délai de rattrapage borné par la période (60 s) et la durée d'un passage (3 s) ;
  - le réconciliateur est du code maison à maintenir (246 lignes). Il ne rend compte que dans le journal de ses passages, sans alerte ;
- porte de release :
  - elle est lancée à la main, image par image, et n'est pas encore reliée à une demande de release. Son verdict n'est ni attesté ni publié dans Zot (doc 02 : « verdict de la porte (attestation) ») ;
  - la VSA de replay, le scan et les licences ne sont pas encore produits : leurs contrôles attendront le domaine de replay et l'analyse ;
  - la liste des tâches approuvées est un fichier versionné et revu (relecture du commit), mais pas signé. Toute nouvelle signature d'une tâche change son digest et impose une nouvelle revue. Une clé des tâches perdue ou refaite invalide la signature versionnée ;
  - `ec` est le binaire de la release, vérifié par son empreinte seulement ; sa reconstruction relève de la brique 11 ;
- NetworkPolicy de sortie des jobs courts : celles du rattrapage et de l'horodatage (« DNS, TSA, Zot ») ne s'appliquent qu'après la première seconde du conteneur (kube-router, constat de J6). Un passage de 3 à 5 s n'est donc filtré qu'en partie ;
- le compte `el-forgejo`, qui crée des PipelineRuns dans `builds`, monte un jeton d'office (3607 s demandés, donc 365 jours accordés). Un jeton exfiltré du pod de l'EventListener resterait valable un an. Piste : un volume projeté de courte durée, comme pour le rattrapage, si Triggers le permet ;
- la construction de J7 devra pousser l'image depuis la zone build : il faudra un compte d'écriture distinct, limité aux images, sans accès aux tags `.sig` et `.att`, si Zot le permet (**traité en J7** : compte `poc-images`, création par digest seulement, condition CEL de Zot v2.1.22 ; voir « Construction de sample-app dans un PipelineRun ») ;
- le correctif de Chains et le compte `build` passent par `kubectl patch`. Mesuré en dry-run serveur : un nouveau `tekton.sh installer` **conserve** le correctif de Chains (`DOCKER_CONFIG`, volume `zot-chains` : l'apply côté serveur ne retire pas les champs posés par un autre gestionnaire). En revanche, `tekton.sh signature` réapplique `tekton/builds.yaml` : `imagePullSecrets: zot-build` revient sur le compte `build` (le jeton reste désactivé), et le secret `zot-build` est recréé dans `builds`. Il faut alors rejouer `politique.sh chains`.


## Jalon J5 : horodatage RFC 3161 (29/10/2026)

Rejeu : `mise run confiance:tsa -- image pki openbao deployer essais horodater chemins`. Après un redémarrage des VM, [`redemarrer.sh`](redemarrer.sh) recrée le pod du TSA une fois OpenBao descellé, puis rejoue `temoin`.

**Architecture** ([`tsa/`](tsa/)) :
- **TSA** : timestamp-authority v2.2.0 sur `sc-confiance`, espace `tsa` (Pod Security restricted, non root, racine en lecture seule, aucun jeton Kubernetes monté).
  - Signataire `kms` sur la **clé Transit `tsa`** d'OpenBao (ecdsa-p256, non exportable, sans sauvegarde en clair), distincte de la clé `chains`.
  - Le client hashivault de sigstore v1.11.1, utilisé par le serveur, ne sait pas se connecter seul (`kms.Get` sans options d'authentification) : il lit un jeton OpenBao dans `~/.vault-token`, une seule fois. Un conteneur d'initialisation l'obtient avec le jeton projeté du compte de service `tsa:timestamp-authority` (rôle JWT `tsa`, audience `openbao`). Un conteneur voisin renouvelle ce jeton périodique (1 h) toutes les 15 min.
  - Politique `tsa-signature` : lecture de la clé `tsa`, signature, renouvellement de son propre jeton.
- **Racine TSA dédiée**, distincte de la CA TLS du PoC (clés séparées par usage), clé en 0600 sur l'hôte. La **feuille porte la clé publique de Transit** (`openssl x509 -new -force_pubkey`), avec l'EKU `timeStamping` seul et critique ; sa clé publique est recoupée avec Transit, et le serveur contrôle la chaîne au démarrage.
- **Réseau** : entrée réservée à l'espace `horodatage` (port 3000, en HTTP : le jeton est signé, sa valeur ne dépend pas du transport) ; sortie vers DNS et OpenBao seulement. Sans sortie, la surveillance NTP du serveur est désactivée.
- **Job d'horodatage** ([`horodater.sh`](tsa/horodater.sh)), dans l'espace `horodatage`, sur le nœud de confiance, hors des pods de build. Pour chaque enveloppe DSSE du tag `.att` de l'image :
  - jeton du TSA sur les **octets bruts de la signature**, ce que vérifient sigstore-go et cosign pour un bundle ;
  - bundle Sigstore v0.3 (`cosign bundle create`), publié en referrer de l'image **dans un dépôt séparé, `horodatage/bundles`**, avec le compte Zot `poc-horodatage` (`horodatage/**` seulement). Pourquoi un dépôt séparé : dès qu'un bundle est rattaché à l'image, Kyverno ne lit plus que les bundles et ignore `.sig` et `.att` (`buildCheckOptsWithBundleDetection`, Kyverno 1.19.2), alors que Chains en `dsse` ne produit pas de signature d'image au format bundle. Zot accepte un referrer dont le sujet est dans un autre dépôt et le liste dans l'API referrers ;
  - rejouable : le manifeste est étiqueté par le digest de l'image et l'empreinte de la signature, une enveloppe déjà horodatée est sautée.
- **Image d'outils du job**, assemblée sans Docker (`crane append`) : base cosign v3.1.4-dev (signée), `oras` (GPG) et `timestamp-cli` (attestation GitHub). La couche est reproductible : même digest `c7bebae2…` à chaque assemblage. L'image elle-même n'est pas signée ; sa reconstruction relève de la brique 11.

**Rejeu complet de J1 à J5 depuis zéro** (`mise run confiance:rejeu`, [`rejeu-j1-j5.log`](resultats/rejeu-j1-j5.log)) : **533 s**, dont **151 s pour J5** (VM 22 s, k3s 41 s, J2 53 s, J3 122 s, J4 141 s) ; 106 contrôles OK ; aucun des 17 secrets dans les journaux des trois VM ([`fuites-j1-j5.log`](resultats/fuites-j1-j5.log)). Journaux : `resultats/tsa-<étape>.log` ; ceux des étapes de J2 à J4 viennent aussi de ce rejeu. Il a fallu quatre rejeux. Le premier a révélé le délai de l'EventListener, le second une coupure de Zot sur un registre amont lent. Le quatrième a suivi la correction du renouvellement du jeton du TSA (voir les constats), et il est suivi d'un redémarrage des trois VM : arrêt en 6 s, TSA relancé avec un nouveau jeton, jeton témoin vérifié ([`redemarrage-vm.log`](resultats/redemarrage-vm.log)).

| Étape | Durée | Résultat |
|---|---|---|
| `image` | 42 s | **timestamp-server** : le tag annoté v2.2.0, signé et vérifié par GitHub, désigne le commit `526e9de7…` ; index `77c615f0…` = digest du tag ; attestation GitHub (workflow `build_container.yml` au tag, commit du tag, déclencheur `push`) vérifiée sur ghcr.io **puis sur la copie de Zot** (`--bundle-from-oci`). **cosign v3.1.4-dev** : signature vérifiée, identité voisine refusée. **timestamp-cli** : sommes et attestation GitHub de release. **oras** : empreinte de la clé publiée sur oras.land, signature GPG des sommes, archive identique à `mise.lock`. Image d'outils assemblée, même digest que l'image épinglée |
| `pki` | < 1 s | Racine TSA ECDSA P-256, 10 ans, `pathlen:0` (réutilisée d'un rejeu à l'autre, comme la CA du PoC) |
| `openbao` | 1 s | Clé `tsa`, politique, rôle (`token_period` 1 h, sans politique par défaut). Feuille émise pour la nouvelle clé Transit, vérifiée (`timestampsign`), clé publique = Transit. Chaîne publiée ([`tsa-chaine.pem`](resultats/tsa-chaine.pem)) et racine de confiance de cosign (TSA seule, sans Rekor, Fulcio ni CT) |
| `deployer` | 5 s | NetworkPolicy d'OpenBao seule appliquée, sans toucher au StatefulSet (un redémarrage le rescellerait). TSA prêt, jeton OpenBao obtenu puis renouvelé (« jeton renouvelé : 3600 s »), images tirées de Zot |
| `essais` | 51 s | Voir ci-dessous |
| `horodater` | 32 s | **5 bundles pour 5 enveloppes** (1 pour `essai-signature`, 4 pour `essai-webhook`, même digest) ; la reprise ne refait rien ; aucun referrer dans les dépôts des images |
| `chemins` | 19 s | Voir ci-dessous |

**Essais du TSA** ([`tsa-essais.log`](resultats/tsa-essais.log)) :
- **jeton témoin** demandé depuis l'espace `horodatage` : vérifié par `timestamp-cli` dans le pod et **par openssl sur l'hôte** avec la racine TSA (politique `1.3.6.1.4.1.57264.2`, sha256, précision 1 s, nonce, TSA « TSA du PoC ») ; refusé sur un autre contenu (« message imprint mismatch ») et avec la CA TLS du PoC ; la chaîne servie est la chaîne émise ;
- **TSA injoignable** depuis un autre espace (15 essais) ;
- **OpenBao** : le rôle `tsa` signe avec la clé `tsa` et renouvelle son jeton. **7 refus** : clé `chains` (signature, lecture) ; clé `tsa` (export, passage en exportable, sauvegarde en clair) ; lecture de son propre jeton ; clé `tsa` avec le rôle `tekton-chains`. **2 connexions croisées refusées** (« invalid subject (sub) claim »). Chaque appel figure dans l'audit avec son compte ;
- **Zot** : `poc-horodatage` écrit dans `horodatage/`, et il est refusé dans `builds/` et `amont/` ; écriture anonyme refusée (401).

**Contrôle de J5 et test 8 : mesure des chemins de vérification** ([`tsa-chemins.log`](resultats/tsa-chemins.log)). Les cas falsifiés sont construits à partir des bundles du job et publiés dans `essais-j5/*` :

| Cas | cosign v3.1.4 : bundle en dépôt séparé, `--use-signed-timestamps`, racine de confiance du TSA | Kyverno 1.19.2 en CLI : attestor à clé, `insecureIgnoreTlog`, `tsaCertChain` |
|---|---|---|
| Jeton valide | **Accepté** | **`error`** : « nil pointer dereference ». Sans `tsaCertChain`, le même bundle passe (témoin) |
| Aucun bundle | Refusé | Refusé |
| Bundle sans jeton | Refusé : 0 jeton vérifié pour 1 exigé | Refusé |
| Jeton altéré (dernier octet de la signature du TSA) | Refusé : `x509: ECDSA verification failure` | Non mesuré : le cas valide échoue déjà |
| Jeton valide d'une autre signature de Chains | Refusé : `hashed messages don't match` | Non mesuré |
| Jeton d'une TSA étrangère (même forme, même CN) | Refusé : le certificat du jeton n'est pas celui du TSA | Non mesuré |
| **Chemin historique** : `.att` de Chains, sans jeton | **Accepté**, malgré `--use-signed-timestamps` | Refusé, même sans `tsaCertChain` : « cosign bundle verification failed » |

**Constats** :
- **cosign, chemin historique** : sur une attestation `.att`, `--use-signed-timestamps` n'exige pas de jeton (`VerifyRFC3161Timestamp` renvoie `nil, nil` quand il manque). Y ajouter un jeton réécrirait en plus le tag `.att`, donc rouvrirait la course du constat de J4. **Écarté.**
- **Kyverno 1.19.2 renvoie une erreur interne sur un jeton valide**, avec un attestor à clé sans journal. Une erreur interne n'est pas une décision : **Kyverno ne peut pas assurer le contrôle 9** dans cette configuration. Le CLI et l'admission partagent ce code (`pkg/image/verifiers/ivpol/cosign`) ; la parité se mesure en J6. **Cause, lue dans le code** (à la demande du propriétaire) :
  - avec une clé et `insecureIgnoreTlog`, Kyverno ne construit pas de matériel de confiance (`TrustedMaterial` nil), et il n'y ajoute la chaîne TSA que si ce matériel existe (`opts.go` l. 176) ;
  - cosign v3.1.4 enveloppe ce `TrustedMaterial` nil dans `verifyTrustedMaterial` (`pkg/cosign/verify.go`) ;
  - sigstore-go v1.3.0 n'appelle `TimestampingAuthorities()` que pour un jeton présent dans le bundle (`pkg/verify/tsa.go` l. 93). L'appel sur l'interface nil explique le plantage sur un jeton valide, et le refus propre d'un bundle sans jeton ;
  - cosign en CLI ne plante pas, car `--trusted-root` lui donne ce matériel ;
  - **aucun ticket trouvé chez Kyverno pour ce cas.** Le correctif en brouillon kyverno/kyverno#16048 ne couvre que le chemin keyless (matériel issu du TUF). Pas de ticket ouvert : décision du propriétaire.
- **Kyverno 1.19.2 ne vérifie aucune attestation au format historique sans journal** : `verifyAttestationSignatures` exige une preuve d'inclusion dans un journal, alors que `verifyImageSignatures` s'en passe avec `insecureIgnoreTlog` (`verifier.go`). **Défaut connu** : tickets kyverno/kyverno#17109 et #18054, correctif #17217 ouvert, non fusionné au 29/10/2026 ; même code sur la branche principale. **Pour J6**, la provenance de Chains (`dsse`) n'est lisible par Kyverno qu'à travers les bundles réémis (témoin : `pass`) : le job d'horodatage sert aussi de pont entre Chains et Kyverno.
- **kube-router, côté entrée** : le TSA a d'abord refusé (« connection refused ») un job neuf, car sa NetworkPolicy ne connaissait pas encore l'IP du pod. Le job attend désormais Zot et le TSA.
- **Même délai pour l'EventListener de J4.** Au premier rejeu de J1 à J5, Forgejo a reçu « connection refused » sur le NodePort de l'EventListener, à la seconde où celui-ci devenait disponible. Forgejo n'a pas relivré : l'EventListener n'a reçu aucune requête dans les 2 min suivantes, et le test 5 a échoué faute de PipelineRun. Le rejeu précédent n'avait rien montré : l'étape avait duré 44 s, contre 5 s cette fois. `tekton.sh webhook` attend désormais que la sonde `/live` réponde depuis `sc-stockage`. En production, la même course ferait perdre un push : **traité en J6** par un rattrapage périodique (Forgejo ne relivre jamais, lu dans son code ; voir « Rattrapage des webhooks perdus »).
- **Renouvellement du jeton du TSA : deux défauts corrigés après le rejeu.**
  - Au redémarrage des VM, l'arrêt a pris 93 s au lieu de 4 s. systemd a dû tuer le conteneur de renouvellement au bout de son délai de 90 s : `sh`, PID 1 du conteneur, ignorait SIGTERM pendant son `sleep`. Le script gère désormais SIGTERM, et le pod se supprime en 2 s.
  - En relisant ce conteneur, il est apparu que sa commande (`bao token renew -field=…`) était invalide, comme l'essai l'avait montré à part. **Le TSA aurait cessé de signer au bout d'1 h.** Le conteneur renouvelle désormais dès son démarrage, et `deployer` exige la trace « jeton renouvelé : 3600 s ».
- **Débit amont et cache OCI** : au second rejeu de J1 à J5, Zot a coupé un envoi de l'image OpenBao (« i/o timeout ») pendant une copie en flux de ghcr.io vers Zot, alors que le débit de ghcr.io était tombé à 0,7 Mo/s (76 Mo en 102 s). Les copies des images amont (OpenBao, Tekton, TSA, cosign) passent désormais par un **cache OCI local** (`…/08/telechargements/oci`, fonction `miroir` de [`commun.sh`](commun.sh)) : téléchargement une seule fois, par digest, puis envoi à Zot sur le réseau local. Le rejeu ne dépend plus du registre amont, sauf pour les vérifications de signature, qui restent faites en ligne puis sur la copie de Zot.
- **Zot** : oras n'écrit pas un blob déjà présent, et l'opération réussit même sans droit d'écriture. Les essais de refus utilisent donc un contenu neuf, plus un contrôle direct en HTTP 401.
- **Conforma v0.10.42** : aucune option d'horodatage dans `ec validate image` ; non mesuré, à reprendre en J8.

**Choix du chemin de vérification : décision du propriétaire (29/10/2026), sur ces mesures.** Retenu :
- **stockage** : bundle réémis dans un dépôt séparé. C'est le format natif de Sigstore, sans réécriture de `.att` ;
- **contrôle 9** : vérifié par cosign v3.1.4 dans la porte de release. `tools/verify-ts` se réduit alors à un appel de cosign, sans code cryptographique maison ;
- **à l'admission** : Kyverno vérifie la signature des bundles, mais pas leur horodatage tant que l'erreur n'est pas corrigée ; aucun ticket amont (décision du propriétaire).

Le propriétaire a aussi tranché la lecture de C-1 pour la décision C : un contrôle 9 vérifié hors du moteur de politique compte (notes du banc C mises à jour, voir l'ADR 0000). Écarté : un `tools/verify-ts` écrit en Go, qui n'apporte rien de mesuré sur cosign, et l'attente d'un correctif de Kyverno.

**Limites** :
- l'heure des jetons est celle de la VM ;
- jeton OpenBao périodique d'1 h : si OpenBao reste scellé plus d'1 h, le TSA ne signe plus jusqu'à la recréation de son pod ;
- le job n'est pas déclenché automatiquement après Chains : **traité en J6** (réconciliation périodique) ;
- un bundle porte sur un digest : il couvre toutes les images de même digest ;
- `poc-horodatage` peut ajouter des bundles et réétiqueter les siens, mais pas en supprimer ; un faux bundle échoue à la vérification (signature de Chains et jeton) ;
- l'image d'outils n'est pas signée, et la signature de sa base ne la lie pas à un tag ;
- la clé de la racine TSA est sur l'hôte, comme celle de la CA du PoC ; en production, elle serait hors ligne ou dans un HSM ;
- une seule instance du TSA, en HTTP ;
- cas non mesuré, à reprendre en J8 : un bundle valide d'un **autre digest** rattaché à l'image par `poc-horodatage`. sigstore-go devrait le refuser (le digest du sujet est imposé à la vérification), mais aucun essai ne le prouve encore. **Mesuré en J8 (test 8)** : refusé, « provided artifact digest does not match any digest in statement ».

## Modifications pour la brique 19 (02/11/2026, accord du propriétaire)

Rejeu ciblé (pas de rejeu complet) pour exposer les métriques à Prometheus ([brique 19, O2](../19-observabilite/README.md)) :
- **OpenBao** : `telemetry` (format Prometheus) et `unauthenticated_metrics_access` sur l'écouteur ([`config.hcl`](openbao/config.hcl)) ; `openbao.sh temoin deployer deverrouiller controle` : pod recréé, revenu scellé, descellé, **même clé Transit** (signature témoin d'avant vérifiée après).
- **Défaut constaté dans `etape_deployer`** : quand la configuration change, l'attente du pod voit `Running` sur l'ancien pod en cours d'arrêt ; les étapes suivantes partent trop tôt (`controle` : connexion refusée, premier passage archivé dans la 19). Repris en relançant `deverrouiller controle`. **Corrigé à sec le 02/11/2026 (pendant O4 de la 19), non rejoué** : l'attente porte désormais sur la révision appliquée (génération observée par le contrôleur de la StatefulSet, puis `openbao-0` à `updateRevision` et `Running`) ; à mesurer au prochain rejeu de `deployer`.
- **Zot** : extension `metrics` ([`zot.json`](stockage/zot.json)) ; `/metrics` répond 401 sans `accessControl.metrics` (lu dans le code de Zot v2.1.22) ; décision (a) du propriétaire (17:38 UTC) : compte `poc-metriques`, seul autorisé sur `/metrics`, refusé en écriture et, mesuré, en lecture des dépôts (un compte authentifié hors politique ne reçoit pas l'`anonymousPolicy`).
- **Forgejo** : `[metrics]` avec un jeton généré dans la VM, ajouté à `app.ini` à l'installation ([`stockage.sh`](stockage.sh)) ; le contrôle « app.ini inchangé » compare désormais le gabarit suivi de cette seule section, jeton masqué (premier passage archivé dans la 19). 401 sans jeton ou avec un faux, 200 avec le jeton.
- **Non-interférence** : la porte de la 01 admet toujours l'image réelle de la 08 et l'image du fork, refuse l'autre source ([`o2-porte-apres-rejeu08.log`](../19-observabilite/resultats/o2-porte-apres-rejeu08.log)).
- Les journaux `openbao-{temoin,deployer,deverrouiller,controle}.log` et `stockage-{zot,forgejo}.log` sont ceux de ce rejeu ciblé ; les précédents restent dans l'historique git.
- **Constat mesuré en O4 de la brique 19 (02/11/2026, 19:40 UTC) : Chains v0.29.9 échoue en ouvert si OpenBao est injoignable.** Build lancé pendant le scellement : le signataire KMS ne se configure pas (« connection refused », simple avertissement), « No signer kms configured » pour chaque type, puis **objets marqués `signed=true` sans aucune signature ni attestation** ; `marked_signed` +4, `sign_created`, `payload_stored` et `signing_failures` à 0 ; tag `.att` de l'image sans enveloppe de ce build ([`o4-a2-att-releve.log`](../19-observabilite/resultats/o4-a2-att-releve.log)). Code lu : le signataire absent fait `continue` sans erreur, puis `MarkSigned`. Corrigé sur `main` de l'amont (`b1c0af9`, #1834), pas dans v0.29.9. Conséquence : l'annotation `signed=true` ne prouve pas une signature ; c'est le contrôle exécutions/enveloppes et la porte qui jugent (non mesuré ici : exécutions purgées avant le contrôle).

**Modification par la brique 19b (02/11/2026, D15 a du propriétaire)** : `openbao/config.hcl` déclare un second device d'audit, `sortie/` (`file_path = "stdout"`), collecté par Alloy avec les journaux du pod. Il a été appliqué par la ConfigMap et un SIGHUP, sans redémarrage ([`l3-openbao_sortie.log`](../19b-journalisation/resultats/l3-openbao_sortie.log)). Au prochain `openbao.sh deployer`, l'empreinte de la configuration change, et le pod est recréé, donc scellé. L'étape `initialiser` ne vérifie que `fichier/`.

## Modifications pour la brique 10 (03/11/2026, accord du propriétaire : « Oui, appliquer D5 »)

**Compte Zot `poc-replay`**, pour ranger la VSA du domaine de replay :
- `stockage/zot.json`, dépôts `builds/**` : `read`, et `create` sous la condition CEL `req.referenceType != "tag"`, comme `poc-images` ;
- `stockage.sh`, étape `zot` : la ligne `htpasswd` (bcrypt, coût 12) est lue dans le dossier du domaine, `~/.cache/supply-chain-poc/10/secrets/zot-poc-replay.htpasswd`. Le mot de passe n'est jamais lu par la 08. Si la ligne est absente, le compte n'est pas créé.

**Rejeu ciblé** de `mise run confiance:stockage -- zot`, à 10:40 UTC. Zot a répondu 200 en quelques secondes, et les cinq autres comptes sont inchangés. L'ancien journal est gardé sous [`stockage-zot-avant-poc-replay.log`](resultats/stockage-zot-avant-poc-replay.log).

**Droits mesurés** (brique 10, `d5-droits_zot.log` et `d5-droits_zot-refus.log`) :
- **acceptés** : push par digest dans `builds/essai-replay`, referrer par `oras attach` ;
- **refusés** par le contrôleur d'accès de Zot (`denied`) : tag, avec le message de la condition CEL ; dépôt hors de `builds/**` ; suppression.

L'audit de Zot trace les écritures réussies du compte, et les retrouve dans Loki. Les refus n'y figurent pas.

**Résidu** : `builds/essai-replay` (image et referrer jetables).

**Retrait** : retirer `poc-replay` de `stockage/zot.json`, supprimer le fichier `htpasswd` du domaine, puis rejouer `stockage.sh zot`.

**Constat du 03/11/2026, mesuré par la brique 10** (Zot jetable, rien poussé ; [`r5-referrer-porte-predictions.md`](../10-independent-replay/resultats/r5-referrer-porte-predictions.md)) :
- **Mesure** : un seul referrer de type bundle Sigstore v0.3 sur une image de `builds/**` suffit pour que ec v0.10.42 et cosign 3.1.4 cessent de lire `.sig` et `.att`. Pour l'image réelle `3a7ca1b1`, avec un bundle signé par une autre clé, la porte ne voit plus que 0 signature et 0 attestation, et **refuse**. Elle échoue fermée.
- **Conséquence, déduite de `stockage/zot.json` et non mesurée avec ces comptes** :
  - `poc-images`, dont le secret `zot-images` est dans `builds` (zone build), et `poc-replay` peuvent créer un tel referrer sous `builds/**`, sans pouvoir le retirer ;
  - ils peuvent donc **bloquer la publication** d'une image : un effet sur la disponibilité, pas sur l'intégrité tant que le bundle n'est pas signé par Chains.
- **À examiner, non mesuré** : un referrer qui réemballerait de vraies enveloppes de Chains du même digest pourrait choisir les enveloppes que ec juge. `cosign bundle create` ne vérifie rien, d'après la lecture faite en J5.

## Contrôle 6 dans la porte (préparé le 03/11/2026 à 15:25 UTC, choix du propriétaire : « Contrôle 6 d'abord » ; mesuré de 15:30 à 15:32 UTC, choix du propriétaire : « Lancer controle6 »)

Après R5, la porte admet l'image réelle avec ou sans VSA. Le contrôle 6 de la grille C (VSA de replay signée par la clé du domaine, `PASSED`) est préparé à sec, avec des prédictions datées : [`controle6-predictions.md`](resultats/controle6-predictions.md).

- **Où** : hors de ec, comme le contrôle 9. La VSA est rangée dans `builds/vsa/sample-app`, où la règle Rego du banc C ne la chercherait pas. Poser `COSIGN_REPOSITORY` sur ec détournerait aussi la signature et la provenance.
- **Conteneur `vsa`** du Job ([`porte-job.yaml`](politique/porte-job.yaml)) : il tourne en parallèle de `horodatage`, sur la même image d'outils, avec [`vsa.sh`](politique/porte/vsa.sh). Il reprend la commande `lire_vsa` de R5.
  - Le dépôt de la VSA est dérivé du nom de l'image : `builds/<nom>` donne `builds/vsa/<nom>`.
  - Un énoncé est retenu si son sujet est le digest jugé, si son `verifier.id` est celui du domaine et si son résultat est `PASSED`.
- **ConfigMap** : `cm_porte` ajoute `vsa.sh` et la clé publique du domaine, prise hors bande dans [`vsa-cle-publique.pem`](../10-independent-replay/resultats/vsa-cle-publique.pem) (empreinte DER `578dd771…`).
- **`juger`** : nouveaux champs 9 et 10 ; les champs 1 à 8 ne changent pas.
- **Verdict de la porte** : succès de ec, horodatage complet **et** VSA retenue.
- **Étape de mesure** : `mise run confiance:preuves -- controle6`, avec trois cas :
  - C1 : image réelle, VSA retenue ;
  - C2 : même digest dans `builds/essai-webhook`, aucune VSA ;
  - C3 : clé de Chains à la place de celle du domaine, refus.
- **Essai de plomberie sur l'hôte** ([`essais/controle6-plomberie.sh`](essais/controle6-plomberie.sh), [`controle6-plomberie.log`](resultats/controle6-plomberie.log), 15:28 UTC) : lecture seule, avec les applets busybox, le cosign du verrou et `HOME` vide. Les huit prédictions sont conformes :
  - les trois cas de l'étape, plus les refus sur le nom de l'image (hors de `builds/`, ou dans `builds/vsa/`) ;
  - avec un faux cosign local, les énoncés `FAILED`, d'un autre sujet ou d'un autre vérificateur sont `ECARTE` ;
  - cosign se connecte à Zot seulement. Pour le TUF, la commande à `HOME` vide est déjà mesurée en R5 (`r5-tuf.log`).
- **Effet** : une fois la ConfigMap appliquée, toute image sans VSA est refusée au champ 9. Les verdicts archivés restent valables. Aucune note de l'ADR 0000 ne change : le banc C est clos.
- **Retrait** : revenir sur le commit du conteneur `vsa` (Job, `cm_porte`, `juger`), puis réappliquer la ConfigMap avec `cm_porte`. Les clés `vsa.sh` et `vsa.pub` en trop dans la ConfigMap ne servent alors plus à rien.

**Mesure** (`mise run confiance:preuves -- controle6`, [`preuves-controle6.log`](resultats/preuves-controle6.log), 15:30:47 à 15:32:35 UTC) : **0 écart aux prédictions**.
- **ConfigMap `porte`** : réappliquée. `vsa.sh`, `vsa.pub` et `horodatage.sh` sont identiques aux fichiers versionnés, et la clé a l'empreinte `578dd771…`.
- **Referrers** : 0 dans `builds/sample-app`, 1 dans `builds/vsa/sample-app`.
- **C1, image réelle avec la source attendue : admise.**
  - ec : `true`, aucune violation, avertissement `trusted_task.tagged`, 31 s ;
  - contrôle 9 : `ok`, 6/6 enveloppes, 43 bundles ;
  - contrôle 6 : `ok`, 1/1 VSA retenue, énoncé `c804d946…`, celui de R5.
- **C2, même digest dans `builds/essai-webhook`, sans source** : contrôle 6 en `refus`, 0/0 dans `builds/vsa/essai-webhook`, « no matching attestations ». Les autres champs sont consignés, pas prédits :
  - ec : `false`, faute de source fournie (`slsa_source_correlated.*`, `materials_format_okay`) ;
  - contrôle 9 : `ok`, 30/30 enveloppes.
- **C3, image réelle, clé de Chains à la place de celle du domaine** (ConfigMap `porte-temoin`, retirée ensuite) :
  - ec et contrôle 9 inchangés ;
  - contrôle 6 en `refus`, « accepted signatures do not match threshold ».
- **Jobs** : `porte-c6-reelle` réussi ; `porte-c6-sans-vsa` et `porte-c6-cle-chains` en échec. Le Job échoue donc quand le conteneur `vsa` refuse. Rien n'est écrit dans Zot.
- **État laissé** : la ConfigMap `porte` en service contient le contrôle 6. Les Jobs `porte-c6-*` s'effacent d'eux-mêmes une heure après leur fin (`ttlSecondsAfterFinished`).

## Modifications pour la brique 07a (04/11/2026, accord du propriétaire : « Oui », G1)

**Comptes Zot `poc-vulndb` et `poc-scan`** (décision D2 de la 07a). Mots de passe dans `…/08/secrets`, htpasswd en bcrypt de coût 12.

**`stockage/zot.json`**
- `vulndb/**` : `poc-vulndb` peut lire et créer, mais pas mettre à jour. Une base archivée sous son tag daté ne peut donc pas être remplacée.
- `builds/scan/**` : `poc-scan` peut lire et créer, sous la condition CEL `req.referenceType != "tag"`. C'est le motif le plus long : il remplace `builds/**` pour ces dépôts, où ni `poc-build`, ni `poc-images`, ni `poc-replay` n'écrivent.

**Rejeu ciblé** de `mise run confiance:stockage -- zot`, à 19:26 UTC. L'ancien journal est gardé sous [`stockage-zot-avant-07a.log`](resultats/stockage-zot-avant-07a.log).

Droits mesurés par la 07a (`g1_droits.log`) : 9 essais sur 9 conformes.

**Résidus** : `builds/scan/essai-07a`, `builds/essai-07a` et `vulndb/essai-07a`.

**Sur `sc-stockage`** :
- `oras` 1.3.6, l'archive de J5, revérifiée ;
- l'utilisateur `base-grype`, ainsi que `base-grype.service` et `.timer` (brique 07a, D3 a).

**Retrait** :
- retirer les deux comptes et les deux dépôts de `zot.json` et de `stockage.sh`, puis rejouer `stockage.sh zot` ;
- désactiver le timer et supprimer `/usr/local/lib/base-grype`, `/etc/base-grype` et l'utilisateur.

**Préparé à sec pour la brique 07a, G3 (04/11/2026, 20:00 UTC, pas encore appliqué)**
- `openbao/openbao.yaml` : la NetworkPolicy d'OpenBao reçoit une source de plus, les pods `app=scan` de l'espace `scan`. Seul ce document sera réappliqué, sans toucher au StatefulSet.
- `politique/admission.yaml` : `scan` rejoint les espaces de la règle `zone-confiance`. Seule cette règle sera réappliquée, comme le fait `charger`.
- OpenBao recevra une clé Transit `scanner`, les politiques `scanner-signature` et `scan-zot`, l'entrée `kv/scan/zot` et les rôles `scanner` et `scan-zot`, tous liés à `scan:scanner`.

Script et témoins : `07a-sbom-grype/plateforme.sh g3_*`.

**Appliqué pour la brique 07a, G3 (04/11/2026, 20:21 UTC, accord du propriétaire)** : les modifications préparées plus haut sont en place. `openbao-0` n'a été ni recréé ni redémarré. Le rejeu de zéro ne les recrée pas encore : l'intégration à `rejeu.sh` est prévue en G7.

**Retrait** :
- supprimer l'espace `scan` ;
- retirer ses entrées de `openbao/openbao.yaml` et de `politique/admission.yaml`, puis réappliquer ces deux documents ;
- supprimer les rôles `scanner` et `scan-zot`, les politiques `scanner-signature` et `scan-zot`, et `kv/scan/zot`. La clé Transit `scanner` a `deletion_allowed` à false : elle reste en place, sauf à changer ce réglage avec le jeton root (non essayé).

**Additif du 04/11/2026 (22:32 UTC) : contrôle 7 dans la porte (brique 07a, G5, accord du propriétaire).** Conteneurs `scan-verifier` et `scan` ajoutés au Job (`politique/porte-job.yaml`), quatre clés dans la ConfigMap `porte`, champs 11 et 12 de `VERDICT`, étape `controle7` de `preuves.sh`. Les fichiers de ces conteneurs sont dans [`../07a-sbom-grype/politique/porte/`](../07a-sbom-grype/politique/porte/). Résultat : [`g5-predictions.md`](../07a-sbom-grype/resultats/g5-predictions.md). Le Job de la porte échoue désormais pour toute image sans scan récent ; les lecteurs de `VERDICT` n'en dépendent pas.

**Préparé à sec pour la brique 07a, G7 (05/11/2026, 00:31 UTC, pas encore appliqué) : rétention de Zot (D7 b, décision du propriétaire).** `stockage/zot.json` passe à `gc: true`, avec trois règles :

- `vulndb/grype` : les 11 tags les plus récemment poussés ;
- `builds/scan/**` : `deleteReferrers`, délai de 14 jours ;
- `**`, en dernier : aucune suppression. **Cette dernière règle protège l'image réelle** : sans elle, Zot efface tout manifeste sans tag.

Mesure sur copie : [`g7-predictions.md`](../07a-sbom-grype/resultats/g7-predictions.md). Tout rejeu de `mise run confiance:stockage -- zot` applique déjà ce fichier : **ne pas relancer cette étape avant l'accord de G7**, et elle s'applique dès J2 en cas de rejeu de zéro.

**Retrait** : remettre `gc: false` dans `stockage/zot.json` et retirer `retention`, puis relancer l'étape `zot`. Ce qui a été effacé ne revient pas.

**Appliqué pour la brique 07a, G7 (05/11/2026, 08:18 UTC, accord du propriétaire)** : rejeu ciblé de `mise run confiance:stockage -- zot`, ancien journal gardé sous [`stockage-zot-avant-g7.log`](resultats/stockage-zot-avant-g7.log). `preuves-controle7.log` a été réécrit à cette occasion avec 2 scans ; sa copie est dans [`g7-controle7.log`](../07a-sbom-grype/resultats/g7-controle7.log).

## Évaluation à sec de Fulcio et Rekor (08/11/2026, 14:45 à 14:57 UTC)

Demande du propriétaire, « On ne peut pas faire des évaluations sur ces outils tout de suite ? », **comprise comme un accord** pour une évaluation à sec (interprétation). Lecture publique seulement, par [`sante-sigstore.sh`](sante-sigstore.sh) ([journaux : kyverno](resultats/sante-sigstore-kyverno.log), [sources](resultats/sante-sigstore-sources.log), [relevés](resultats/sante-sigstore-releves.log), [compléments](resultats/sante-sigstore-complements.log)) : rien d'installé, rien d'écrit chez les projets tiers, rien lu ni écrit dans le cluster, Zot ou les VM. Tout est **lu dans le source ou relevé**, rien n'est mesuré.

- **Les deux défauts de Kyverno de J5 sont toujours là**, en v1.19.2, en v1.20.0-rc.1 (02/11/2026) et sur main (mêmes SHA de blob pour `opts.go` et `verifier.go`) :
  - plantage de `tsaCertChain` avec une clé et `insecureIgnoreTlog` : la garde `opts.TrustedMaterial != nil` est inchangée (`opts.go` l. 181 en rc.1). Toujours **aucun ticket** ; #16048 (chemin sans clé) est ouvert depuis le 28/07/2026 ;
  - #17109 (attestations sans journal) : `VerifyAttestationSignature` ne lit toujours pas `insecureIgnoreTlog` (0 mention, contre 2 dans `VerifyImageSignature`, témoin). Correctif #17217 ouvert, `mergeable_state` clean, non fusionné ; #18054 ouvert.
- **Ce qu'exigerait le chemin « avec journal »** (qui lèverait les deux défauts) :
  - Kyverno appelle `initTUFAndFetch` dès que `insecureIgnoreTlog` est faux, **avant** `getRekor` et la racine de confiance en ligne, et s'arrête sur son erreur : une clé Rekor fournie dans la politique ne dispense pas du TUF (lu en v1.19.2 et v1.20.0-rc.1). sigstore-go v1.3.0, options par défaut : miroir `tuf-repo-cdn.sigstore.dev`, mise à jour en ligne à chaque lecture. Il faudrait donc une sortie vers Internet depuis Kyverno, ou un dépôt TUF interne au format Sigstore, aux métadonnées signées à nouveau avant expiration ;
  - Chains v0.29.9, et main au 08/11/2026, ne parle que **Rekor v1** (`sigstore/rekor` v1.5.4) ; il range bien la preuve dans le `.att` (`static.WithBundle`). rekor-tiles (Rekor v2) est donc hors sujet pour notre chemin ;
  - **Rekor v1 est « in maintenance mode »** (README, la v2 doit être fusionnée dans ce dépôt) et dépend de Trillian, de MySQL et de Redis (go.mod) ; **Trillian est lui aussi « in maintenance mode »** et recommande Tessera aux nouveaux opérateurs.
- **Santé** (critères du doc 04, verdicts au doc 04) : Scorecard 8,6 (rekor), 8 (rekor-tiles), 8,4 (fulcio), 8,4 (trillian) ; releases récentes ; environ trois quarts des commits sur 90 jours viennent de robots (28 humains sur 121 pour rekor, 4 sur 15 pour trillian) ; fusions concentrées sur deux ou trois comptes, employeurs non établis ; releases de rekor et fulcio accompagnées de fichiers `.sigstore.json` (présence relevée, non vérifiés), celle de rekor-tiles sans signature (Signed-Releases 0) ; politique de sécurité de l'organisation (`sigstore/.github`, security@sigstore.dev).
- **Lecture** : adopter Rekor reviendrait à installer un serveur en maintenance, sur un moteur en maintenance, plus un dépôt TUF interne, pour lever deux défauts que le pont actuel (bundles réémis par le job d'horodatage) contourne déjà. **Fulcio** reste sans objet sans OIDC ; ses 4 avis de l'année portent sur l'OIDC et les méta-émetteurs. Verdict « Veille » du doc 00 maintenu pour les deux. Le chemin le moins coûteux reste Kyverno : fusion de #17217, et un signalement du plantage TSA, qui est une action publique à décider par le propriétaire.
- **Additif du 08/11/2026, 15:02 UTC, questions du propriétaire** (« Il y a donc un soucis si chains se base sur quelque chose en maintenance mode », « pour Fulcio, si on met par exemple un keycloak ou autre ? » ; étape `fulcio`, [journal](resultats/sante-sigstore-fulcio.log), lu dans le source) :
  - **Chains et Rekor v1** : Chains v0.29.9 et main compilent le client `sigstore/rekor` v1.5.4. Notre configuration désactive la transparence (`tekton/chains/chains-config.yaml` l. 28, `false` aussi au rejeu archivé `rejeu-rke2-troisieme-passage.log` ; non relu dans le cluster) : ce client n'est pas appelé aujourd'hui. Le risque est donc à venir : dépendance en maintenance dans un composant du chemin critique, et **aucun journal de transparence possible avec Chains** tant qu'il ne parle pas Rekor v2. Consigné au plan de sortie de Chains (doc 04, §6) ;
  - **Fulcio avec un OIDC** : Fulcio v1.9.1 accepte un CT log vide (l'envoi est sauté, `serve.go` l. 366), une clé de CA dans OpenBao (`kmsca`, `hashivault://`) et des émetteurs de type `kubernetes`, `spiffe`, `email`, `uri` ou `username`. Chains v0.29.9 sait lire un jeton d'identité dans un fichier (`signers.x509.identity.token.file`), donc un jeton de compte de service projeté : **pour Chains, l'API Kubernetes suffit comme émetteur, sans Keycloak**. Keycloak servirait aux identités humaines (OIDC de Zot, signature par les développeurs). Restent : la clé de la CA, de longue durée, prend la place de la clé Transit ; Chains (`signers.x509.tuf.mirror.url`) et Kyverno (chemin sans clé, jamais raccourci) passent par un dépôt TUF ; la preuve que le certificat de quelques minutes était valide à la signature (Rekor ou horodatage) n'est pas lue pour Chains, ec et Kyverno. Le gain n'apparaît qu'avec plusieurs signataires, lié au besoin multi-projets et identité par service, encore à définir ; Keycloak non audité au doc 04.
- **Non évalué** : `timestamp.go`, ajouté en v1.20.0-rc.1 (tri des attestations par horodatage signé), touche le constat « Kyverno ne choisit pas la provenance jugée » ; non lu.

### Plantage de `tsaCertChain` : vrai bug de Kyverno (08/11/2026, 15:10 à 15:14 UTC, lu dans le source)

Demande du propriétaire : « Vérifie d'abord en détails le code source de kyverno pour notre bug voir si c'est réellement un bug ». Lecture publique seulement, étapes `bogue_tsa` et `bogue_tsa_complements` de [`sante-sigstore.sh`](sante-sigstore.sh) ([journal](resultats/sante-sigstore-bogue_tsa.log), [compléments](resultats/sante-sigstore-bogue_tsa_complements.log)) ; rien reproduit hors de J5 et J6 (1.19.2, CLI et admission).

- **Verdict : c'est un bug de Kyverno.** Une configuration acceptée par l'API et documentée (attestor à clé, `ctlog.tsaCertChain`, `insecureIgnoreTlog`) mène à un panic dès qu'un bundle au nouveau format porte un jeton, quel qu'il soit. Chaîne complète :
  1. Kyverno, `opts.go` : clé et `insecureIgnoreTlog` prennent le raccourci hors ligne voulu (`skipSigstoreInfra`, ajouté par #16298 ; test `TestCheckOptions_KeyBased_AirGapped`, qui exige un `TrustedMaterial` nil). La chaîne TSA est rangée dans les champs historiques (`TSACertificate`, `TSARootCertificates`) et `UseSignedTimestamps` passe à vrai ; elle n'est fusionnée dans un `TrustedMaterial` que s'il existe déjà (garde ajoutée par #16800, l. 176) ;
  2. un bundle détecté part vers `cosign.VerifyNewBundle` (`verifier.go` l. 189) ;
  3. cosign v3.1.2, la version embarquée par Kyverno 1.19.2 (v3.1.3 sur main et en rc.1) : `TrustedMaterial` est déclaré « exclusive with » les champs TSA historiques, que seul le format historique lit (l. 1408 à 1456). Le chemin du nouveau format enveloppe le `TrustedMaterial` nil (l. 233) et demande des horodatages signés (l. 265) ;
  4. sigstore-go v1.3.0 (inchangé en v1.4.0) appelle `TimestampingAuthorities()` sur ce nil pour chaque jeton présent (`tsa.go` l. 93), avant toute vérification : d'où le panic sur un jeton valide, altéré, d'une autre signature ou d'une TSA étrangère (J6), et le refus propre sans jeton.
- **Kyverno connaît ce panic** : `shouldUseSignedTimestamps` exige un `TrustedMaterial` non nil pour le chemin automatique (commentaire explicite), mais le chemin explicite `tsaCertChain` n'a pas cette garde. Aucun test ne vérifie un jeton avec une clé : le test de la chaîne TSA par clé ne contrôle que `UseSignedTimestamps` (`opts_test.go` l. 865).
- **Le modèle à suivre est celui du CLI cosign** : avec un bundle au nouveau format, `--timestamp-certificate-chain` est refusé (« may only be provided using --trusted-root ») et une racine de confiance est exigée dès que des horodatages signés sont demandés (`common.go` l. 55 et 66).
- **Gravité, lue** : sous `Deny`, une erreur de règle refuse (`handler.go`, `validationResponse`) et `failurePolicy` n'est lu ni par le webhook ni par le moteur : pas de contournement. Sous `Audit`, l'image est admise comme pour tout échec, mais le rapport dit « error » au lieu de « fail ». Le panic est rattrapé en « internal error » (journaux de J5 et J6). Bug de fonctionnement, pas de sécurité, d'après cette lecture.
- **Correction plausible** (non écrite) : dans `checkOptions`, quand la chaîne TSA est fournie et que `TrustedMaterial` est nil, construire un `TrustedMaterial` réduit à cette TSA (le type `tsaTrustedMaterial` existe déjà), ou refuser la configuration avec une erreur claire comme cosign.
- **Corrections de ce README, datées** : le constat de J5 attribue l'enveloppe nil à cosign v3.1.4 ; c'est cosign v3.1.2 qui est embarqué par Kyverno 1.19.2 (code identique). La phrase « le correctif en brouillon #16048 ne couvre que le chemin keyless » reste vraie, mais l'équivalent a été fusionné par #16800 ; #16048 est en conflit (`dirty`). Dans `sante-sigstore-fulcio.log`, l'étiquette « dernière valeur relevée » désigne le dernier journal de rejeu par ordre alphabétique, pas le plus récent.

### Correctif du plantage de `tsaCertChain`, validé en local (08/11/2026, 15:25 à 15:37 UTC, étape A)

> **Remplacé par le correctif v2** (additifs de 15:47 et 15:54 UTC ci-dessous ; ajouté à 15:54 UTC, avant tout push) : ce premier correctif laissait planter les attestors à certificat, et sa phrase sur les certificats comme son « changement de comportement » ne valent plus.

Accord du propriétaire : « Oui », en réponse à « Je lance l'étape A maintenant, ou pas maintenant ? » (patch et tests en local, sans cluster ni Zot ; effets et pire cas cités). Demandes associées : « Il faut valider le correctif en local de bout en bout avant de le proposer », « Et écrire les tests pour que ça ne se reproduise plus ». Rien installé (Go 1.27.3 et 1.26.10 déjà en cache, vérifiés par sum.golang.org), rien publié, rien lu ni écrit dans le cluster, Zot ou les VM. Fichiers : [`kyverno-correctif/`](kyverno-correctif/).

- **Sources** : Kyverno main `2be1bc3fe3b4` (Go 1.27.3) et v1.19.2 `e63308f1e16c` (Go 1.26.10), clonés dans le cache, SHA vérifiés ; `GOTOOLCHAIN=local`, `GOFLAGS=-mod=readonly`, `GOSUMDB=sum.golang.org` ([`env.sh.txt`](kyverno-correctif/env.sh.txt)) ; modules : 3,5 Go dans le cache.
- **Correctif** ([`correctif.patch`](kyverno-correctif/correctif.patch), sha256 `ad025f72…`, applicable tel quel sur main et sur v1.19.2) : dans `checkOptions`, un attestor **à clé** dont le `TrustedMaterial` est nil (journal ignoré) reçoit un matériel réduit à la TSA configurée, comme l'exige le CLI cosign (`--trusted-root`) ; une chaîne sans racine est refusée avec une erreur claire. Le cas déjà fusionné par #16800 (racine existante) est factorisé, sans changement. Les attestors **à certificat** gardent leurs options : un matériel réduit à la TSA ferait vérifier leur chaîne de certificats contre lui.
- **Tests de non-régression** (fichier `tsa_key_attestor_test.go` du patch), sans réseau, avec la TSA virtuelle de sigstore-go (`pkg/testing/ca`), sur les deux chemins (signature d'image et attestation) d'un bundle v0.3 signé par clé et poussé dans un registre en mémoire :

| Cas | Sans correctif (main et v1.19.2) | Avec correctif (main et v1.19.2) |
|---|---|---|
| jeton valide de la TSA configurée | **panic** (nil pointer, `tsa.go:93`) | accepté |
| jeton altéré | **panic** | refusé : `x509: ECDSA verification failure` |
| jeton d'une autre signature | **panic** | refusé : `hashed messages don't match` |
| jeton d'une TSA étrangère | **panic** | refusé : `x509: ECDSA verification failure` |
| sans jeton | refusé (`threshold not met`) | refusé, inchangé |
| sans `tsaCertChain`, bundle avec jeton | accepté | accepté, inchangé |
| `checkOptions`, clé et chaîne TSA : matériel réduit à la TSA | échec (nil) | conforme |
| `checkOptions`, chaîne sans racine | échec (aucune erreur) | erreur claire |
| `checkOptions`, attestor à certificat et chaîne TSA | `TrustedMaterial` nil | inchangé |
| `TestCheckOptions_KeyBased_AirGapped` (existant) | conforme | conforme |

  Journaux définitifs : [`b1`](kyverno-correctif/b1-sans-correctif-main.log), [`b2`](kyverno-correctif/b2-avec-correctif-main.log), [`d1`](kyverno-correctif/d1-sans-correctif-v1.19.2.log), [`d2`](kyverno-correctif/d2-avec-correctif-v1.19.2.log). Mêmes catégories de cas qu'en J5 et J6 (artefacts différents ; formulation corrigée à 15:47 UTC, avant tout push), mêmes motifs que cosign en J5, sauf la TSA étrangère (cosign : « certificate embedded in the TSR does not match », la TSA virtuelle n'embarquant pas son certificat).
- **Régression** (`go test -race` sur `./pkg/image/...` et `./pkg/cel/policies/ivpol/...`, avec le correctif) : main 9 paquets sur 9 ([`c1`](kyverno-correctif/c1-regression-main.log)), v1.19.2 10 sur 10 ([`c2`](kyverno-correctif/c2-regression-v1.19.2.log)).
- **Passages ratés** : premier essai de 15:28, préparation en échec sur le Go 1.24.7 de mise (GOROOT, corrigé dans `env.sh`) : **son journal a été écrasé** par le passage suivant, qui le cite en en-tête ; `a1` (15:29, le fichier de test n'était pas dans le clone, seul l'ancien test a tourné ; constat ajouté au journal) ; `a2` (15:30, test non compilé : `TimestampVerificationData` est dans `bundle/v1`) ; `a3` à `a5` : premiers passages avec des motifs attendus plus lâches, resserrés ensuite.
- **Non couvert** : signature au format historique (`.sig`, `.att`) avec une clé et une chaîne TSA, non construite dans les tests ; lu dans cosign v3.1.3 (`VerifyRFC3161Timestamp`) : avec le matériel réduit, la même TSA est vérifiée par `VerifySignedTimestamp` au lieu des champs historiques. **Changement de comportement à signaler dans la PR** : une chaîne TSA sans racine, sur un attestor à clé hors ligne, était acceptée à la configuration ; elle est désormais refusée (l'API exige la racine). golangci-lint non passé (binaire à télécharger, sans accord). Étape B (CLI corrigé sur les bundles de J5 dans Zot) et étape C (admission) : non faites, chacune demande son accord.

**Additif du 08/11/2026, 15:47 UTC : correctif v2, le premier était incomplet.** Sur relecture du conseiller, deux tests de plus, dans le périmètre de l'étape A ([`e1`](kyverno-correctif/e1-extra-sans-correctif-main.log), [`e2`](kyverno-correctif/e2-extra-avec-correctif-main.log)) :
- **attestor à certificat**, chaîne TSA, bundle v0.3 avec jeton : **panic avec et sans le premier correctif** (même pile, `tsa.go:93`) : le premier correctif, limité aux clés, ne réglait pas ce cas ;
- **signature au format historique** (v2), clé et chaîne TSA : mêmes verdicts avec le premier correctif, mais motifs appauvris (« expected at least one verified timestamp » au lieu de « ECDSA verification failure » ou « hashed messages don't match »).

**Correctif v2** ([`correctif-v2.patch`](kyverno-correctif/correctif-v2.patch), sha256 `bfb8020e…`, tests compris, applicable tel quel sur main et v1.19.2 ; remplace `correctif.patch`, gardé pour l'historique) : `checkOptions` est inchangé, hors factorisation de la construction du matériel TSA (`tsaTrustedMaterials`) ; c'est `buildCheckOptsWithBundleDetection`, là où Kyverno détecte un bundle v0.3, qui donne un matériel réduit à la TSA configurée quand `UseSignedTimestamps` est vrai et `TrustedMaterial` nil, **pour les clés comme pour les certificats** ; une chaîne sans racine y donne une erreur claire. Les signatures v2 gardent les champs historiques : aucun changement pour elles.

| Version | Sans correctif | Avec correctif v2 |
|---|---|---|
| main `2be1bc3fe3b4`, Go 1.27.3 ([`f1`](kyverno-correctif/f1-v2-sans-correctif-main.log), [`f2`](kyverno-correctif/f2-v2-avec-correctif-main.log)) | 9 échecs dont **6 panics** (4 cas clé avec jeton, certificat, chaîne sans racine) et le test du matériel | 25 PASS, 0 panic |
| v1.19.2 `e63308f1e16c`, Go 1.26.10 ([`g1`](kyverno-correctif/g1-v2-sans-correctif-v1.19.2.log), [`g2`](kyverno-correctif/g2-v2-avec-correctif-v1.19.2.log)) | 9 FAIL, 6 panics | 25 PASS, 0 panic |

Tests ajoutés par le v2 : `TestCertificateAttestor_TSACertChain_SigstoreBundle`, `TestKeyAttestor_TSACertChain_V2Signature` (motifs détaillés exigés), `TestBuildCheckOpts_KeyBased_TSACertChain_TrustedMaterial` (bundle : matériel réduit à la TSA, sans Fulcio, Rekor ni CT log ; v2 : matériel nil), `TestKeyAttestor_TSACertChainWithoutRoot_SigstoreBundle` ; les tests de `checkOptions` du premier correctif sont retirés (comportement de `checkOptions` inchangé). Régression `go test -race` sur `./pkg/image/...` et `./pkg/cel/policies/ivpol/...` : main 9 sur 9, v1.19.2 10 sur 10 ([`h main`](kyverno-correctif/h-regression-v2-main.log), [`h v1.19.2`](kyverno-correctif/h-regression-v2-v1.19.2.log)).

**À signaler dans la PR** : sur main, `timestamp.go` (absent de la 1.19.2) trie les attestations par horodatage vérifié ; avec le v2, les bundles de ces attestors portent désormais un horodatage vérifié par la TSA, utilisable pour ce tri (non testé). **Non couvert** : un jeton dont la réponse embarque le certificat de la TSA, comme celle de notre TSA réelle (la TSA virtuelle ne l'embarque pas) : c'est l'objet de l'étape B, sur les bundles de J5 dans Zot, à faire avant toute PR. golangci-lint non passé.

**Additif du 08/11/2026, 15:54 UTC : trois cas de plus sur relecture du conseiller, mêmes conditions** ([`i1`](kyverno-correctif/i1-sans-correctif-main.log) et [`i2`](kyverno-correctif/i2-avec-correctif-main.log) sur main, [`i1`](kyverno-correctif/i1-sans-correctif-v1.19.2.log) et [`i2`](kyverno-correctif/i2-avec-correctif-v1.19.2.log) sur v1.19.2 ; patch final, tests compris : [`correctif-v2-final.patch`](kyverno-correctif/correctif-v2-final.patch), sha256 `5b8ae9b4…`, code identique au v2, applicable sur les deux) :
- **bundle dans un dépôt séparé** (`source.repository`, notre configuration de J5) : `loadBundles` suit le dépôt cible (`TargetRepositoryFromOptions`, lu) ; le bundle est détecté et vérifié sur les deux chemins avec le correctif, panic sans ;
- **certificat avec `certificateChain`** : Kyverno construit tout de même un `SigVerifier` (`ValidateAndUnpackCertWithChain`, lu), donc cosign vérifie le bundle comme pour une clé et le matériel réduit ne sert qu'aux horodatages : accepté avec le correctif, panic sans. C'est pourquoi le risque noté pour le premier correctif ne s'applique pas au v2 sur ce chemin. Cas restant, lu et non testé : un attestor avec une chaîne et sans certificat n'a pas de `SigVerifier` ; il était refusé (« a trusted root is required ») et le reste, avec un autre motif (pas d'autorité Fulcio dans le matériel) ;
- **deux attestations horodatées** (tri de `timestamp.go` sur main) : pas de panic, vérifiées.

Bilan : sans le correctif, 9 panics sur 28 tests, sur main comme sur v1.19.2 ; avec, 28 sur 28, 0 panic ; paquet `ivpol/cosign` complet avec `-race` sans échec sur les deux ([`j main`](kyverno-correctif/j-paquet-cosign-main.log), [`j v1.19.2`](kyverno-correctif/j-paquet-cosign-v1.19.2.log)). Reste non couvert : jeton embarquant le certificat de la TSA (étape B), golangci-lint, admission (étape C).

### Correctif Kyverno, étape B : CLI corrigés sur les vrais bundles de J5 (08/11/2026, 16:38 UTC)

Accord du propriétaire : « Oui » à « Je lance le passage de l'étape B (lecture seule de Zot) : oui ou pas maintenant ? » (effets et pire cas cités). Lecture anonyme de Zot depuis l'hôte seulement : rien écrit dans Zot, le cluster ou les VM, rien publié. Script [`kyverno-correctif.sh`](kyverno-correctif.sh) `cli`, [journal](resultats/kyverno-correctif-cli.log), [prédictions](resultats/kyverno-correctif-b-predictions.md) commitées avant le passage (`69cf35a`, additif `3d15708`).

- **Témoins bloquants tenus** : dépôts de J5 présents (`horodatage/bundles` 63 referrers, chaque `essais-j5/*` 1, `essais-j5/aucun` 0) ; chaîne TSA identique à l'archive ; cosign v3.1.4 accepte le bundle valide avec son jeton ; CLI officiel PASS sur `j5-temoin`.
- **24 cas sur 24 conformes aux prédictions, 0 KO, 0 CONSTAT** :

| Cas | CLI officiel 1.19.2 | CLI main corrigé | CLI v1.19.2 corrigé | Motif des CLI corrigés |
|---|---|---|---|---|
| `j5-temoin` | PASS | PASS | PASS | — |
| `j5-jeton-valide` | ERREUR (nil pointer) | **PASS** | **PASS** | — |
| `j5-sans-jeton` | FAIL | FAIL | FAIL | `threshold not met` (0 < 1) |
| `j5-aucun-bundle` | FAIL | FAIL | FAIL | aucune attestation |
| `j5-jeton-altere` | ERREUR (nil pointer) | **FAIL** | **FAIL** | `error parsing response into Timestamp` (ECDSA) |
| `j5-autre-signature` | ERREUR (nil pointer) | **FAIL** | **FAIL** | `hashed messages don't match` |
| `j5-tsa-etrangere` | ERREUR (nil pointer) | **FAIL** | **FAIL** | `certificate embedded in the TSR does not match…` |
| `j5-att-historique` | FAIL | FAIL | FAIL | `cosign bundle verification failed` (#17109, non touché) |

- **Lecture** : sur nos artefacts réels, dont le jeton embarque le certificat de la TSA, le correctif v2 rend au contrôle 9 de Kyverno le comportement de cosign en J5 : même acceptation, mêmes trois refus avec les mêmes motifs, plus aucune « internal error ». Prédiction de confiance moyenne sur `j5-tsa-etrangere` tenue, motif compris. « nil pointer » dans la sortie verbeuse : 4 cas avec le CLI officiel, 0 avec les CLI corrigés.
- **Non couvert** : l'admission (étape C, après W8 ; parité CLI et admission mesurée en J6 sur 25 décisions sur 25) ; golangci-lint. Le ticket ou la PR chez Kyverno restent à décider, avec validation du texte exact.

### Issue publiée chez Kyverno : kyverno/kyverno#18525 (08/11/2026, 17:20:55 UTC)

Publiée par le propriétaire lui-même, depuis le compte `gigi206`, par le formulaire web (modèle « Bug Report: CLI »), après deux relectures du conseiller ; URL donnée par le propriétaire à 17:21 UTC : https://github.com/kyverno/kyverno/issues/18525. Relevé à 17:21:28 UTC : ouverte, étiquettes `bug`, `type:cli`, `triage`, 0 commentaire. Texte publié archivé ([`issue-18525-publiee.md`](kyverno-correctif/issue-18525-publiee.md)) : titre et champs identiques au texte validé (champ « Kyverno logs » identique aux blancs près), deux cases cochées par le propriétaire, divulgation de l'aide de l'IA présente. Reproducteur : [`repro_tsa_test.go.txt`](kyverno-correctif/repro_tsa_test.go.txt) (journaux `k1`, `k2`).

**Suite** : la PR attend que les mainteneurs retirent l'étiquette `triage` (règle 4 de leur politique IA) ; avant elle, regrouper les tests, golangci-lint (accord pour le téléchargement), identité DCO, fork `gigi206/kyverno` (action publique), chacun avec l'accord du propriétaire. Étape C (admission) : après W8.

**Additif du 09/11/2026, 12:11 UTC : relevé de l'issue, rien n'a bougé.** La tâche planifiée `supply-chain-kyverno-18525-releve-0911` a fait un relevé en lecture publique seule, démarré à 12:00:45 UTC et relevé à 12:00:51 UTC. Son rapport n'existe que dans sa session. Les trois mêmes lectures ont été rejouées de 12:11:13 à 12:11:14 UTC, sur l'accord du propriétaire (« Oui, archive »), et donnent le même résultat. Journal : [`kyverno-issue-18525-releve-0911.log`](resultats/kyverno-issue-18525-releve-0911.log).
- L'issue est ouverte, sans personne assigné ni jalon. Sa dernière mise à jour est sa publication (08/11, 17:20:55 UTC).
- Étiquettes `bug`, `type:cli` et `triage`, toutes posées par `gigi206` le 08/11 à 17:20:57 UTC. **`triage` n'a pas été retirée.**
- 0 commentaire, donc aucune question en attente. Aucune issue ni PR liée : le seul événement `referenced` (08/11, 17:22:49 UTC) vient de notre commit `b84261b`.
- **Pour la PR** : elle ne peut pas encore être proposée. La suite décrite ci-dessus est inchangée.

**Additif du 10/11/2026, 11:11 UTC : source de la règle sur la PR.** Il s'agit de la règle 4 d'[`AI_USAGE_POLICY.md`](https://github.com/kyverno/community/blob/main/AI_USAGE_POLICY.md) dans `kyverno/community`. Son dernier changement est `c0ee0857b` (15/02/2026), lu le 10/11/2026. En substance : une PR qui contient du code généré par IA n'est admise que pour une issue acceptée, c'est-à-dire sans l'étiquette `triage`. Le 10/11, l'issue #18525 est toujours ouverte, avec `triage` et 0 commentaire, et `gigi206` n'a aucune PR chez `kyverno/kyverno`. La règle 5 demande de signaler l'usage d'IA par une ligne finale dans le commit, et accepte `Assisted-by: Claude <noreply@anthropic.com>`. Une future PR peut donc respecter la règle du propriétaire : jamais de `Co-Authored-By`.

**Additif du 15/11/2026, 20:12 UTC : réponse sur l'issue, `triage` retirée par un mainteneur, PR voisine repérée.** Relevé en lecture publique seule, de 20:11:37 à 20:11:47 UTC, sur « on a eu une réponse pour notre ticket » du propriétaire. Rien publié ; rien lu ni écrit dans le cluster, Zot ou les VM. Journal : [`kyverno-issue-18525-releve-1511.log`](resultats/kyverno-issue-18525-releve-1511.log). Une première passe (20:11:13 à 20:11:16 UTC) passait `--jq -c`, refusé par `gh` ; elle a été écrasée avant tout commit.
- **Étiquettes** : le 14/11 à 00:09:32 UTC, `JimBugwadia` a posé `area/cli` et `triage:critical-review`, puis retiré `triage` à 00:09:33 UTC. Il figure dans la section « Kyverno maintainers » de `MAINTAINERS.md` (`kyverno/community`). La lettre de la règle 4 (« not labeled as “triage” ») est donc remplie.
- **Réserve** : `triage:critical-review` reste une étape de tri (« Assess reported security, enforcement, availability or data-loss risk; not a confirmed severity »). La famille compte aussi `triage:decision` (« Decide: accept with owner and criteria… »), qui n'est pas posée. L'acceptation au sens de la politique n'est donc pas certaine.
- **Commentaire du 14/11, 07:55:41 UTC**, de `nishant-devv` (association `CONTRIBUTOR`, pas mainteneur listé) : bug confirmé sur `main`, même diagnostic que le nôtre (`opts.go` l. 93 `skipSigstoreInfra`, l. 180 `UseSignedTimestamps`, l. 181 garde `opts.TrustedMaterial != nil`). Sévérité : à l'admission en `Deny`, l'erreur refuse la requête (cohérent avec nos 4 refus par erreur interne de l'étape C). Il invite `gigi206` à ouvrir la PR avec correctif et tests. Cette invitation n'est pas un accord du propriétaire.
- **`main`** est à `b2e65e2fa88f` (14/11, 15:26:00 UTC) ; aucun commit sur `pkg/image/verifiers/ivpol/cosign` depuis le 08/11. Lignes 93, 180 et 181 d'`opts.go` inchangées. Que [`correctif-v2-final.patch`](kyverno-correctif/correctif-v2-final.patch) s'applique et que les tests passent sur ce `main` n'est pas vérifié.
- **PR voisines, ouvertes** :
  - [kyverno/kyverno#18533](https://github.com/kyverno/kyverno/pull/18533) (`pgmpofu`, 09/11, `ready-for-review`, mêmes fichiers `opts.go` et `verifier.go`) : résout le `trustedRoot` en ligne sur le chemin rapide aussi. Sans `trustedRoot` en ligne, `resolveTrustedMaterial` y rend `nil` : `TrustedMaterial` reste nil et le bloc TSA reste sauté. **Lu, pas essayé** : elle ne semble pas corriger notre cas, mais elle touche les mêmes lignes ; conflit textuel probable avec notre correctif.
  - [kyverno/kyverno#16048](https://github.com/kyverno/kyverno/pull/16048) (`jimgus`, brouillon depuis mai, `merge-conflicts`) : fusionne la chaîne TSA dans `TrustedMaterial` quand celui-ci vient de TUF (chemin keyless). Elle ne couvre pas le chemin rapide.
- **Pour la PR** : aucune action publique faite. Restent dus, chacun avec l'accord du propriétaire : rejouer le correctif sur `b2e65e2fa88f` (application, reproducteur, tests), regrouper les tests, golangci-lint (téléchargement), identité DCO, fork `gigi206/kyverno`, texte exact de la PR (mention de #18533) avec `Assisted-by`, sans `Co-Authored-By`.

**Additif du 15/11/2026, 20:22 UTC : correctif v2 rejoué sur le `main` du 14/11, tout tenu.** Sur « Oui, rejoue-le », puis « Oui, relance-le » après une v1 arrêtée au départ (chemin relatif des journaux, rien exécuté ni jugé). Local seulement, `GOPROXY=off` : rien publié, rien lu ni écrit dans le cluster, Zot ou les VM. Script [`rejeu-main.sh`](kyverno-correctif/rejeu-main.sh), prédictions et résultat : [kyverno-correctif-rejeu-1511-predictions.md](resultats/kyverno-correctif-rejeu-1511-predictions.md).
- Sur `b2e65e2fa88f`, de 20:18:48 à 20:22:20 UTC, code 0 : le correctif s'applique (code 0), le reproducteur panique sans lui (nil pointer) et passe avec lui, le paquet `ivpol/cosign` et les 9 paquets de régression sont `ok`.
- L'arbre de travail corrigé reste dans le cache (`~/.cache/supply-chain-poc/08/kyverno-correctif/main-b2e65e2`), rien commité dedans. Restent dus pour la PR : regrouper les tests, golangci-lint, DCO, fork, texte exact (mention de #18533), chacun avec l'accord du propriétaire.

**Additif du 15/11/2026, 20:55 UTC : mesure contre la PR kyverno/kyverno#18533, M0 à M7 tenues.** Sur « Oui, mesure-le ». Local, `GOPROXY=off`, de 20:50:23 à 20:54:48 UTC, code 0 : rien publié, rien lu ni écrit dans le cluster, Zot ou les VM. Script [`mesure-18533.sh`](kyverno-correctif/mesure-18533.sh), prédictions et résultat : [kyverno-correctif-18533-predictions.md](resultats/kyverno-correctif-18533-predictions.md).
- Sur la tête de la PR (`04385c77`), le reproducteur **panique toujours** (nil pointer) : elle ne corrige pas notre cas.
- Notre correctif ne s'applique pas tel quel (contexte de `verifier.go`), mais s'applique en fusion à trois voies sans conflit. Les deux ensemble : reproducteur `PASS`, 6/6 tests de la PR et 9/9 des nôtres, 9 paquets de régression `ok`.
- Arbre `pr-18533` laissé dans le cache avec les deux correctifs, rien commité dedans.

**Additif du 15/11/2026, 21:04 UTC : conventions de PR de Kyverno lues, précédents relevés.** Sur « Oui, lis-les » (recommandation du conseiller). Lectures locales dans l'arbre `main-b2e65e2` et lectures publiques, de 21:03:41 à 21:03:44 UTC pour le journal : [`kyverno-pr-conventions-1511.log`](resultats/kyverno-pr-conventions-1511.log). Rien publié ; rien lu ni écrit dans le cluster, Zot ou les VM.
- **Nuance à l'additif de 20:12, qui n'est pas réécrit** : `triage` n'a pas été retirée de notre issue par une décision individuelle. Les 40 issues relevées qui portent `triage:critical-review` l'ont toutes reçue de `JimBugwadia` le 14/11 entre 00:00 et 00:59 UTC : c'est un réétiquetage en masse. Et kyverno/kyverno#18565 n'est pas un précédent pour la règle 4 : sa PR #18566 date du 10/11, avant ce réétiquetage, et ses commits ne portent aucune ligne de divulgation d'IA.
- **Précédent plus proche** : kyverno/kyverno#18533 (`Fixes #17562`) porte 4 lignes `Co-Authored-By: Claude …` et elle est `ready-for-review`, alors que #17562 porte `triage:needs-repro` (posée en masse le 14/11 à 00:15:09 UTC) et n'a jamais porté `triage`. Elle n'est pas fusionnée.
- **Politique IA** (`c0ee0857b`, lue en entier) : règle 2, 8 PR ouvertes au plus (0 pour `gigi206`) ; règle 4, la seule étiquette citée est `triage` ; règle 5, divulgation par une ligne finale de commit, `Assisted-by: Claude <noreply@anthropic.com>` accepté. Les mainteneurs sont exemptés.
- **Conventions du dépôt** :
  - DCO obligatoire, contrôlé par la CI : `Signed-off-by` égal à l'auteur de chaque commit (`REVIEW.md`, `AGENTS.md`). L'adresse sera publique.
  - Titre conventionnel (`fix(…)`, `semantic.yml`).
  - Avant le commit : `make imports fmt`, puis `make imports-check fmt-check`. Avant la PR : `make verify-codegen` et `golangci-lint run` (v2.14.0 dans le `Makefile`).
  - `.golangci.yml` exclut les fichiers `_test.go` des linters et des formateurs : `paralleltest` ne vise que `opts.go` et `verifier.go`.
  - Les correctifs de bug sont exemptés de documentation (`pr_documentation.md`). Les « Proof Manifests » sont demandés « for anything user-facing » (`REVIEW.md`) ; le modèle de PR les présente comme obligatoires pour un comportement nouveau ou modifié. À trancher au moment du texte : un manifeste de CLI qui reproduit notre cas est faisable.
  - `pkg/image/AGENTS.md` : la vérification échoue fermée, et `skipSigstoreInfra` est la seule exception, déclarée par l'auteur de la politique. Notre correctif garde cette propriété : il ajoute une erreur explicite quand la racine de la TSA manque.
- **Lecture pour la décision du propriétaire** (PR directe ou question d'abord) : à la lettre, la règle 4 est remplie, et une PR assistée par IA sur une issue `triage:*` est déjà en revue. Aucune acceptation explicite n'a été donnée par un mainteneur sur notre issue.
  - *Corrigé à 21:04 UTC, avant tout push* : le journal court de 21:03:08 à 21:03:44 UTC (lignes `# début` et `# fin`), et non à partir de 21:03:41 comme écrit plus haut : cette heure n'était tirée d'aucune mesure.

**Additif du 15/11/2026, 21:08 UTC : décision « PR directe », correctif v3 préparé à sec.** Le propriétaire a répondu « PR directe » à « Pour notre correctif, PR directe ou question à un mainteneur d'abord ? ». La PR citera l'issue et déclarera l'aide de l'IA (`Assisted-by`). Avant toute action publique : regroupement des tests (v3), lint, DCO, fork, texte exact, chacun sur accord. Le v3 regroupe les deux fichiers de tests en un seul, sans changer le code ni la logique des tests : générateur, script et prédictions G0 à G6 dans [kyverno-correctif-v3-predictions.md](resultats/kyverno-correctif-v3-predictions.md). Rien lancé. L'estimation de 4 h pour préparer la PR reste à accorder.

**Additif du 15/11/2026, 21:11 UTC : correctif v3 mesuré, G0 à G6 tenues.** Sur « Oui, lance-le », de 21:08:31 à 21:11:30 UTC, code 0, local, `GOPROXY=off`. Les tests du correctif tiennent dans un seul fichier, `tsa_cert_chain_test.go` (`gofmt` propre, `go vet` code 0). Code identique au v2. Sur main et sur la PR 18533, le paquet est `ok`, avec les mêmes 21 PASS de nos tests et sous-tests que la référence ; les 6 tests de la PR passent aussi. Détail : [kyverno-correctif-v3-predictions.md](resultats/kyverno-correctif-v3-predictions.md). Restent : lint, DCO, fork, texte exact, chacun avec son accord.

**Additif du 15/11/2026, 21:23 UTC : commit de la PR préparé en local, signé DCO, non publié.** Identité choisie par le propriétaire (« ok » à la proposition) : `Ghislain LE MEUR <13576579+gigi206@users.noreply.github.com>`, comme sur tektoncd/chains#2112. Le compte `gigi206` porte bien l'identifiant 13576579, et GitHub y a rattaché le commit de cette PR. Le lint du v3 (21:15:45 à 21:15:51 UTC, code 0) ne signale rien, sans témoin positif : [kyverno-correctif-lint-predictions.md](resultats/kyverno-correctif-lint-predictions.md).
- Commit `920794af82b6` sur la branche `fix/ivpol-tsa-key-attestor` de l'arbre `main-b2e65e2`, base `b2e65e2`. Contenu identique à `correctif-v3.patch`.
- L'identité est passée par `git -c` : rien n'est écrit dans la configuration git.
- Contrôle DCO de `REVIEW.md` : OK. Une ligne `Signed-off-by` égale à l'auteur, une ligne `Assisted-by: Claude <noreply@anthropic.com>`, aucune `Co-authored-by`.
- Le brouillon disait que les tests couvraient aussi les horodatages altérés et étrangers pour les attesteurs à certificat. C'était faux : seuls des horodatages authentiques y sont testés. Corrigé par `--amend` avant toute publication.
- Message et patch archivés : [`pr/`](kyverno-correctif/pr/). Le texte attend la validation du propriétaire avant le fork et le push.
  - *Additif de 21:26 UTC, après relecture du conseiller demandée par le propriétaire.* Deux écarts corrigés par `--amend` (commit `1851634f9aff`, contenu toujours identique au v3) :
    - le titre ne nommait que les attesteurs à clé ; il devient « fix(ivpol): verify TSA timestamps for key/cert attestors ignoring tlog » ;
    - « the keyless wrapping » était faux : le bloc déplacé (`opts.go` l. 196-197) sert tout chemin où `TrustedMaterial` est déjà rempli, donc aussi clé ou certificat sans `insecureIgnoreTlog`. Le texte dit désormais « the existing wrapping ».
  - La v1 reste archivée telle quelle ; la v2 est à côté : `message-commit-v2.txt`, `0001-commit-pr-v2.patch`. Aucune occurrence de `poc.test`, `/home/`, `192.168`, d'adresse gmail ni de `supply-chain` dans le patch v2.
  - **Trace publique relevée chez Kyverno** : nos messages de commit poussés citent `kyverno/kyverno#…`. GitHub en a fait des événements `referenced` visibles dans la chronologie de ces issues : sur #18533, `c1ef224` et `3a0ed35` (push de 20:56:46 UTC) ; sur #18525, `a2fedc2` (push de 20:23:50 UTC), en plus de `b84261b` (08/11) et `aa9a9a9` (09/11). Cet effet n'avait pas été annoncé avant ces pushes. Rien n'est réécrit ; le choix revient au propriétaire. Désormais, aucun message de commit du dépôt ne cite `owner/repo#N` chez un tiers. « Fixes #18525 » créera aussi une référence sur l'issue dès le push vers le fork : la première action publique sera ce push.

**Additif du 15/11/2026, 21:29 UTC : message de commit v2 validé ; contrôles d'avant push préparés à sec.** Le propriétaire a répondu « Oui, je valide » à « Tu valides ce message de commit (v2) ? » (commit `1851634f9aff`, [`message-commit-v2.txt`](kyverno-correctif/pr/message-commit-v2.txt)). Avant le push, trois contrôles demandés par le conseiller sont préparés à sec, rien n'est lancé : détecteur de courses, témoin positif du lint, relecture de `main`. Prédictions V0 à V3 : [kyverno-correctif-avant-push-predictions.md](resultats/kyverno-correctif-avant-push-predictions.md).

**Additif du 15/11/2026, 21:32 UTC : contrôles d'avant push passés.** De 21:29:37 à 21:32:20 UTC, code 0, sur « Oui, lance-le ».
- Avec `-race -covermode atomic`, comme `make test-unit` : paquet `ok`, 0 course détectée.
- Le témoin du lint signale bien les deux défauts volontaires (`misspell`, `unconvert`), puis l'arbre jetable est remis en état.
- `main` est toujours à `b2e65e2` à 21:32:20 UTC : aucun rebase à faire.

Détail : [kyverno-correctif-avant-push-predictions.md](resultats/kyverno-correctif-avant-push-predictions.md). Reste le texte de la PR (relu par le conseiller, puis validé par le propriétaire), puis le fork, le push et l'ouverture, chacun avec son accord.

**Additif du 15/11/2026, 21:37 UTC : texte de la PR rédigé, relu par le conseiller, corrigé ; à valider par le propriétaire.** Titre : [`titre-pr.txt`](kyverno-correctif/pr/titre-pr.txt). Corps : [`texte-pr.md`](kyverno-correctif/pr/texte-pr.md). Rien n'est publié.
- **Corrections après relecture** :
  - les cases de la liste de contrôle (« I have read… ») et la phrase « I reviewed and tested them » engagent le propriétaire : cases décochées, phrase retirée, à lui de les remettre ;
  - le refus des horodatages altérés ou étrangers est limité aux attesteurs à clé ;
  - le lint ne porte que sur le paquet modifié ;
  - le « proof manifest » demande un bundle horodaté et la `tsaCertChain` correspondante, et non « une TSA que l'on contrôle » ;
  - la phrase sur l'ordre de fusion avec #18533 est retirée : elle parlait pour la PR d'un autre.
- **Deux cas ajoutés au texte, avec leur verdict** : avec `tsaCertChain`, un bundle sans horodatage est refusé (« threshold not met for verified signed timestamps ») ; sans `tsaCertChain`, un bundle horodaté reste accepté. Leurs tests passaient déjà sans le correctif : `i1-sans-correctif-main.log`, l. 948-949, sur `2be1bc3`.
- **Trace publique confirmée sans jeton** : le dépôt `gigi206/supply-chain` est public. Une lecture anonyme de l'API montre les événements `referenced` de 20:56:46 UTC sur #18533 et de 20:23:50 UTC sur #18525. Les 10 commits non poussés ne contiennent ni `owner/repo#N` ni URL `github.com/` (le `#18565` d'un corps de commit renvoie au dépôt lui-même).
- **Pour l'ouverture** : `gigi206/kyverno` n'existe pas (404). Branches de release : `release-1.19` à `bfa7febf7b31` ; rien n'est affirmé sur sa tête, la mesure du 08/11 portait sur le tag v1.19.2. La case cherry-pick, la relecture du diff, les cases de la liste de contrôle et qui ouvre la PR (le propriétaire par le web, comme pour l'issue, ou par `gh`) sont à décider par le propriétaire. `pr-management.json` avertit au bout de 7 jours sans activité et ferme au bout de 14.

**Additif du 15/11/2026, 21:40 UTC : cases de la liste de contrôle.** Le propriétaire a répondu « oui et que tu les ai lu aussi et que tu les a appliquer ». Version v2 du corps, la v1 reste telle quelle : [`texte-pr-v2.md`](kyverno-correctif/pr/texte-pr-v2.md). Trois cases sont cochées : `CONTRIBUTING.md` lu, politique IA lue et IA déclarée, correctif de bug avec tests unitaires. Le guide de documentation, qui demande des proof manifests, reste non coché.
- **Ce que l'assistant a lu et appliqué.** Lus en entier dans cette session : `CONTRIBUTING.md` et `AI_USAGE_POLICY.md` (`c0ee0857b`). Politique IA appliquée :
  - règle 2 : 0 PR ouverte ;
  - règle 4 : `triage` absente ;
  - règle 5 : `Assisted-by` ;
  - règle 3 (relecture par le contributeur) : elle revient au propriétaire.
- **Ce qui n'est pas appliqué de `CONTRIBUTING.md`.** Le point 3 demande de tester avec le CLI de Kyverno et de fournir un manifeste de test ; pour un changement testable par l'utilisateur, il demande des tests chainsaw. Aucun des deux n'est fait : il faudrait un registre contenant un bundle horodaté. Le point 1 (proof manifests) n'est pas fait non plus ; le texte de la PR en donne la raison.

**Additif du 15/11/2026, 21:46 UTC : la décision « PR directe » est rouverte par le propriétaire (« on a quand meme encore un tag triage:critical-review »).** La décision n'est pas réécrite. Relectures faites ensuite, sans rien publier :
- **Arbre local `b2e65e2`** : `.github/labels.yml` ne définit aucune étiquette `triage:*`, et ni `.github/` ni `hack/` ne les utilisent. Les modèles d'issue posent `triage`. La nouvelle famille n'est documentée nulle part dans le dépôt.
- **Événements publics du dépôt** (10 pages de l'API `issues/events`, qui remontent jusqu'au 14/11 à 06:29:47 UTC) : aucune pose ni aucun retrait de `triage:*` après le réétiquetage en masse. Aucun mainteneur n'a encore fait passer une issue de cette famille à un autre état.
- **`nishant-devv`** est absent de `MAINTAINERS.md` (`kyverno/community`) : l'additif de 20:12 (« pas mainteneur listé ») est confirmé.
- **Critère abandonné** : #18533 n'est pas un précédent d'acceptation. Son `ready-for-review` a été posé par `github-actions` les 09/11 et 11/11, avant le réétiquetage, et aucun mainteneur ne l'a revue.
- **Lecture** : `triage:critical-review` est une étape de tri, et `triage:decision` (« accept with owner and criteria… ») n'est pas posée. L'acceptation au sens de la règle 4 n'est pas acquise, même si sa lettre est remplie.
- **Autres faits** :
  - le propriétaire a écrit publiquement le 10/11 qu'il attendait le retour des mainteneurs, et aucun n'a écrit depuis ;
  - une PR ouverte trop tôt risque l'avertissement à 7 jours puis la fermeture à 14 (cas de #17648 et de #16084).
- **Recommandation, relue par le conseiller** : une question d'abord, par une réponse courte sur l'issue, rédigée ici, relue par le conseiller et validée par le propriétaire. Rien de préparé n'est perdu : il suffira de relire `main` avant le push.

**Additif du 15/11/2026, 21:49 UTC : décision « Question d'abord ».** Le propriétaire a répondu « Question d'abord » à « On pose d'abord une question sur l'issue, ou PR directe quand même ? ». Brouillon de la réponse sur l'issue, relu par le conseiller et resserré : [`commentaire-issue-v1.md`](kyverno-correctif/pr/commentaire-issue-v1.md). Rien n'est publié.
- Restent au propriétaire :
  - garder ou non le paragraphe sur #18533, qui crée une référence visible sur cette PR ;
  - mentionner ou non un mainteneur par `@`, et lequel ;
  - « The fix is ready » l'engage, au titre de la règle 3 de la politique IA : relire `v3/v3-code.diff` ;
  - poster lui-même par le web, ou le faire faire par `gh` sur accord nommé ;
  - quoi faire, et à quelle date, faute de réponse.
- Juste avant de poster : relire en lecture publique les étiquettes et les commentaires de l'issue, `main` et la tête de #18533. Après publication : comparer le texte publié au texte validé, et l'archiver.

**Additif du 15/11/2026, 21:50 UTC : commentaire validé tel quel, relecture d'avant publication.** Le propriétaire a répondu « Oui, je valide » à « Tu valides ce commentaire pour l'issue ? ». Le texte est donc `commentaire-issue-v1.md` tel quel : paragraphe sur #18533 gardé, aucune mention `@`, « The fix is ready » assumé par le propriétaire. Restent ouverts : qui poste, et que faire faute de réponse. Relecture publique à 21:50:42 UTC :
- issue ouverte, 3 commentaires, étiquettes inchangées (`bug`, `type:cli`, `area/cli`, `triage:critical-review`), dernier commentaire de `nishant-devv` du 14/11 à 07:55:41 UTC ;
- `main` toujours à `b2e65e2fa88f` ;
- #18533 ouverte, non fusionnée, tête `04385c77`.

Rien n'a bougé : le texte reste valable.

**Additif du 15/11/2026, 21:54 UTC : commentaire publié par le propriétaire.** Le propriétaire l'a posté lui-même par le web (« C'est posté »). Commentaire `6901968487` de `gigi206`, créé à 21:53:34 UTC, non modifié depuis (https://github.com/kyverno/kyverno/issues/18525#issuecomment-6901968487).
- Texte publié archivé : [`commentaire-issue-publie.md`](kyverno-correctif/pr/commentaire-issue-publie.md). Il est identique à l'octet au texte validé, `commentaire-issue-v1.md`.
- Relevé à 21:54:35 UTC : 4 commentaires, étiquettes inchangées.
- La PR attend maintenant la réponse d'un mainteneur. La conduite à tenir faute de réponse reste à fixer par le propriétaire.

### Correctif Kyverno, étape C : protocole et prédictions à sec (09/11/2026, 11:07 UTC)

Sur « traite tout, non ? », compris comme les trois travaux proposés, à sec. Rien n'est construit, téléchargé, poussé dans Zot ni appliqué au cluster. Protocole et prédictions C1 à C6 : [kyverno-correctif-c-predictions.md](resultats/kyverno-correctif-c-predictions.md).
- **Décision C0 du propriétaire, préalable à tout passage** : d'où vient l'image corrigée du contrôleur d'admission.
  - (a) Image d'essai construite sur l'hôte, poussée dans Zot sous `essais/`, retirée dans le même passage.
  - (b) Image construite par notre chaîne, hors de l'estimation.
  - (c) Attendre une release de Kyverno.
  - Toute image construite par nous est sans release signée de l'éditeur, contre le critère du doc 04, §1.
- Pire cas pour (a) : le contrôleur d'admission ne démarre pas, et ses webhooks en `failurePolicy: Fail` refusent les créations de pods jusqu'au retour. D'où la suspension de `horodatage` et `rattrapage` et une garde horaire autour de 09:30 UTC et du 21/11.

**Additif du 09/11/2026, 13:18 UTC : décision C0, option (a), « (i) passage borné », protocole révisé à sec.** Rien n'est construit, téléchargé, poussé ni appliqué ([relevés locaux](resultats/kyverno-correctif-c-sec.log)). Détail : [kyverno-correctif-c-predictions.md](resultats/kyverno-correctif-c-predictions.md), additif de 13:18 UTC.
- Construction sans téléchargement, soumise au propriétaire : binaire `./cmd/kyverno` construit hors ligne (modules vérifiés), puis ajouté par `crane append` sur le manifeste amd64 officiel. Écart connu : go1.26.10 au lieu de go1.26.9. Pas de signature d'essai : personne ne la jugerait.
- Sous H5, le pod de J6 serait aussi refusé par `images-zot-par-digest`. La politique d'essai de J6 n'était bornée que par l'image : elle serait désormais bornée par l'espace et par l'image, avec un témoin juste après sa création.
- Image laissée dans Zot sous `essais/` : `poc-ecriture` ne peut pas supprimer.
- Périmètre proposé : les 8 cas `j5-*` seulement. Prédictions C7 à C13, aucune estimation fixée (4 h proposées).

**Additif du 09/11/2026, 13:39 UTC : binaire officiel du contrôleur d'admission v1.19.2 reproduit au bit près.** La chaîne go1.26.9 a été installée par une tâche mise, vérifiée par `sum.golang.org`, sur la demande du propriétaire. Le binaire, compilé hors ligne depuis `e63308f1e16c`, a le même sha256 que celui de l'image officielle : `7913082b…` ([journal](resultats/kyverno-correctif-c-reproduction.log)). Le binaire corrigé sera construit de la même façon : le correctif sera le seul écart. Le propriétaire a accepté que l'image reste dans Zot et l'estimation de 4 h. « On fait le plus complet » est compris ainsi : les 8 cas `j5-*` et les 17 cas du banc C, estimation proposée 5 h.

**Additif du 09/11/2026, 13:52 UTC : script de l'étape C écrit à sec ([`kyverno-admission.sh`](kyverno-admission.sh)), binaire corrigé construit, estimation de 5 h accordée.** Étapes `construire` (faite, locale), `image` (écriture dans Zot), `temoins` (lecture seule), `passage` (cluster) : chacune de ces trois attend son accord. Prédictions du banc, partage entre jugé et affiché, arrêts et **reprise manuelle** en cas d'interruption : [kyverno-correctif-c-predictions.md](resultats/kyverno-correctif-c-predictions.md), additif de 13:52 UTC.

**Additif du 09/11/2026, 13:53 UTC : étape `image` passée, C7 tenue.** Accord du propriétaire : « Oui, lance image ». L'image corrigée `essais/kyverno-correctif@sha256:eec37159…` a les 3 couches, le point d'entrée et l'utilisateur de l'officielle, et le binaire construit ([journal](resultats/kyverno-admission-image.log)). Il reste `temoins` et `passage`, chacun avec son accord.

**Additif du 09/11/2026, 13:54 UTC : étape `temoins` passée** ([journal](resultats/kyverno-admission-temoins.log)). Image officielle en service, 1 réplique, aucun PDB, pods témoins admis, Zot complet. Écart : la politique `bench-release` de la parité de J6 (06/11) est restée chargée, car `politique.sh parite` ne la retire pas. Elle est sans effet sur les pods réels (adresse de l'hôte). Le passage l'archivera puis la retirera, avec son accord.

**Additif du 09/11/2026, 13:58 UTC : étape C passée, le correctif v2 fonctionne à l'admission.** Accord du propriétaire : « Oui, lance le passage ». Passage de 13:55:25 à 13:58:15 UTC, bilan OK ([journal](resultats/kyverno-admission-passage.log), [tableau](resultats/kyverno-admission-passage.tsv)).
- Image officielle, avant puis après : 25 cas sur 25 conformes, dont 4 refus par erreur interne. `j5-jeton-valide` reste refusé.
- Image corrigée : 25 sur 25, **`j5-jeton-valide` admis**, falsifications refusées par la règle, 0 erreur interne.
- Banc C inchangé, bornage tenu à chaque politique, 0 `FailedCreate`, retour vérifié, CronJobs repris et réussis.
  - *Correction de 14:00 UTC, avant tout push* : le bornage repose sur 23 témoins discriminants sur 27. Les 0 `FailedCreate` sont sans témoin, donc non informatifs, car aucune création réelle dans le champ de Kyverno n'est attestée pendant la fenêtre.
- C7 à C13 tenues.
- `bench-release` de J6 archivée puis retirée.

L'image corrigée n'est plus en service. Non prouvé : background, rapports, durée, redémarrage.

**Additif du 09/11/2026, 14:07 UTC : `politique.sh parite` corrigé à sec, non exécuté.** Travail local seulement : rien lu ni écrit dans le cluster, Zot ou les VM.
- L'étape retire désormais `bench-release` après les 17 cas du banc, avant les cas `j5-*`.
- Un piège retire la politique d'essai en cours (`bench-release` ou le cas `j5-*`) à toute sortie : `exit`, erreur, INT, TERM, HUP. Il garde le retrait des identifiants de Zot du piège global, puis il est rétabli en fin d'étape, comme dans `restreint`.
- Essai hors cluster, avec les pièges copiés tels quels et `kubectl` remplacé par une fonction : les sept sorties retirent la politique attendue et les identifiants ([journal](resultats/politique-parite-piege-essai.log)). Limite : les signaux visent le seul sous-shell de l'étape, pas tout le groupe comme un vrai Ctrl-C.
  - *Corrigé à 14:09 UTC, avant tout push* : la limite est levée. Les trois signaux ont été envoyés à tout le groupe, comme un vrai Ctrl-C, de sorte que `sed` et `tee` meurent aussi. Dix passages par signal : la politique et les identifiants sont retirés 10 fois sur 10 ([même journal](resultats/politique-parite-piege-essai.log), additif de 14:09:22 UTC). Ce que le piège global du parent fait de `$T/auth` sur TERM ou HUP n'a pas été vérifié ici : ce comportement est antérieur à cette correction.
- [`politique-parite.log`](resultats/politique-parite.log) et `.tsv` restent ceux du 06/11/2026 (13:43:55 UTC), produits par la version d'avant. `lancer` ne refuse pas un journal existant : un nouveau passage les réécrirait, et demande l'accord du propriétaire (écriture dans Zot et le cluster).
- Constats, non corrigés : `admission` laisse la RuntimeClass témoin `crun` si un cas sort en KO. Les ValidatingPolicy d'`admission.yaml` restent chargées, comme voulu (règles en service).

**Additif du 09/11/2026, 14:15 UTC : `politique.sh admission` corrigé à sec, non exécuté.** Travail local seulement : rien lu ni écrit dans le cluster, Zot ou les VM. Il répond au premier constat ci-dessus, sans le réécrire.
- Sous RKE2, un piège retire la RuntimeClass témoin `crun` à toute sortie pendant les cas : KO (`exit 1`), erreur, INT, TERM, HUP. Il garde le retrait des identifiants de Zot du piège global, puis il est rétabli après les cas, comme dans `parite`. Hors RKE2, rien n'est créé ni retiré, comme avant. Une `crun` qui existerait avant l'étape serait retirée, comme le faisait déjà la fin normale : comportement inchangé.
- Essai hors cluster, avec les lignes du piège et de la boucle extraites du script et `kubectl`, `cli` et `comparer` remplacés par des fonctions ([journal](resultats/politique-admission-piege-essai.log)) : `crun` est retirée une seule fois à chaque sortie (fin normale, KO, erreur au milieu des cas sous `set -e`). Hors RKE2, aucun appel. INT, TERM et HUP sont envoyés à tout le groupe : 10 fois sur 10 pour chaque signal. Aucun autre appel à `kubectl` : les ValidatingPolicy restent chargées.
- Limite de l'essai de `parite` (14:07), relevée en écrivant celui-ci : son harnais suivait la ligne de `lancer` d'un `|| c=$?`, qui rend `set -e` inopérant. Son cas « erreur » plaçait l'échec en dernière commande, donc la sortie et le piège ont bien eu lieu, mais l'arrêt sous `set -e` au milieu de l'étape n'a été vérifié qu'ici. `lancer` n'a pas ce `||`.
  - *Corrigé à 14:17 UTC, avant tout push, sur relecture du conseiller* : la v1 du harnais et sa sortie sont maintenant archivées ([même journal](resultats/politique-admission-piege-essai.log), additif de 14:17:21 UTC), car elles étaient citées sans preuve. L'appel de `lancer` (`politique.sh:1677`) suit un `||`, mais c'en est la dernière commande : `set -e` y reste actif, essai archivé dans le même journal. Personne n'appelle `etape_admission` hors de `lancer`. `bascule.sh` (brique 03) retire les étapes de `politique.sh` après l'avoir sourcé ; `preuves.sh` ne le fait pas, donc `preuves.sh admission` lancerait cette étape. Ce constat est antérieur à la correction et n'est pas corrigé ; dans le sous-shell de `lancer`, les pièges de l'étape restent locaux.
- [`politique-admission.log`](resultats/politique-admission.log) et `.tsv` restent ceux du 06/11/2026 (14:10:13 UTC). Un nouveau passage demande l'accord du propriétaire (cluster, dry-run serveur et RuntimeClass témoin).

**Additif du 09/11/2026, 14:29 UTC : `preuves.sh` ne propose plus les étapes de `politique.sh`, corrigé à sec.** Travail local seulement : rien lu ni écrit dans le cluster, Zot ou les VM. Il répond au constat relevé à 14:17, sans le réécrire.
- Après avoir sourcé `politique.sh`, `preuves.sh` retire ses 13 étapes, comme `bascule.sh` (brique 03). Avant, `preuves.sh admission` (ou `porte`, `parite`…) aurait lancé l'étape de J6 sous un journal `preuves-<étape>.log`, et l'usage la listait. Aucune fonction de `politique.sh` ou de `commun.sh` n'appelle une étape hors de `lancer`. `preuves.sh` n'appelle que ses propres étapes (`test5`, `resolveurs`). Aucun appelant (`rejeu.sh`, `durcissement.sh`, `prefetch.sh`, `mise.toml`) ne lui passe un nom d'étape de J6, et `resultats/` n'a aucun journal `preuves*-<étape de J6>.log`.
- Essai hors cluster ([journal](resultats/preuves-politique-etapes-essai.log)), sur le vrai script, sous `env -i`, avec `HOME` et `CONFIANCE_DIR` jetables et de faux outils dans le `PATH`. Avant (HEAD `1ae184d`, usage seul) : 43 étapes listées, dont les 13 de J6. Après : les 30 étapes de J8 exactement, et les 13 noms de J6 refusés (« étape inconnue », code 2). Aucun appel aux faux outils ; `resultats/` et `git status` sont inchangés. La v1 du harnais passait le script de 283 Ko en argument de `bash -c` : elle est refusée par la limite d'un argument (code 126). Elle est archivée dans le même journal.
- Limite : aucune étape de J8 n'a été lancée. Leur présence n'est prouvée que par l'usage.

## Veille : promo-tools et Macaron (08/11/2026, relevé de 18:13:36 à 18:14:02 UTC)

Question du propriétaire : « Et https://github.com/kubernetes-sigs/promo-tools et https://github.com/oracle/macaron seraient des solutions pertinentes? ». Une première lecture faite à 18:08 UTC est restée dans la sortie de Bash, non archivée. Le relevé a ensuite été refait et archivé sur accord du propriétaire (« Oui » à « J'archive ce relevé (journal + additifs datés au doc 00 et au doc 04 […]) : oui ou pas maintenant ? »). Il a été fait par [`sante-veille.sh`](sante-veille.sh) ([relevés](resultats/sante-veille-releves.log), [documents](resultats/sante-veille-documents.log)), en lecture publique seulement : rien d'installé, rien lu ni écrit dans Zot, le cluster ou les VM.

- **promo-tools : écarté comme outil, gardé comme référence de conception.**
  - **Pourquoi il est écarté** : `docs/image-promotion.md` (l. 7 à 9, commit `9815d7308f58`) dit que l'inventaire passe par les extensions Google de crane et que le promoteur ne fonctionne pas avec n'importe quel registre OCI. Il ne marcherait donc pas avec Zot. C'est lu, pas essayé.
  - **Ses autres dépendances** : il dépend aussi de GCP et d'AWS (`go.mod`), signe avec des comptes de service GCP (`*.iam.gserviceaccount.com`) et tourne dans Prow.
  - **Ce qui manque pour nos règles** : aucun fichier n'est attaché à ses releases (installation par `go install`). Il n'y a donc rien à vérifier par empreinte ou par signature.
  - **Ce qu'on retient comme modèle** : la promotion par digest d'après un manifeste relu ; la politique de provenance évaluée avant la copie ; la recopie des seules attestations acceptées ; l'enregistrement de promotion signé (prédicat `https://k8s.io/promo-tools/promotion/v1`) ; la VSA signée par le promoteur.
  - **Ce qui diffère chez nous** : `docs/02` n'a pas d'étape de staging vers la production. La VSA vient du replay, et la porte Conforma juge.
- **Macaron : verdict inchangé** (« Option » au doc 00, « À surveiller, hors chemin critique » au doc 04), mais son activité baisse :
  - 3 commits en 90 jours, dont 2 de dependabot ;
  - aucun commit en octobre ni en novembre ;
  - 80 des 100 dernières fusions faites par un même compte, et aucune fusion depuis le 09/09/2026 ;
  - 27 PR dependabot ouvertes. Ma réponse précédente au propriétaire disait « une dizaine » : c'était faux ;
  - le projet passe en « Risqué » le 27/07/2027 s'il ne publie pas de nouvelle release.
  - **Ce qu'il apporterait** : seule la détection de paquets malveillants recoupe GuardDog et malicious-packages. La vérification de provenance des paquets PyPI, npm et Go n'est pas couverte chez nous (OSS Rebuild reste une option au doc 00 ; additif de 20:06 UTC : OSS Rebuild est depuis passé en « Risqué », voir plus bas) ; c'est la seule capacité nouvelle de Macaron, et elle ne change pas son verdict vu la baisse d'activité. (Corrigé à 18:16 UTC, avant tout push : la première version disait ces deux capacités « déjà couvertes », ce qui était faux pour la provenance.)
- **Non vérifié** :
  - les employeurs (seuls les domaines des adresses ont été lus) ;
  - les 9 fichiers de la release v0.25.0 de Macaron (aucun n'a un nom de signature ou de provenance) ;
  - le besoin de réseau de Macaron (une seule mention de l'API GitHub dans `docs/source/index.rst`).

## Veille : OSS Rebuild (08/11/2026, relevé de 19:59:10 à 20:01:34 UTC)

Demande du propriétaire : « Et regarde https://github.com/google/oss-rebuild ». Les lectures exploratoires d'avant 19:59 UTC sont restées dans la sortie de Bash, non archivées. Le script les a refaites : [`sante-veille.sh`](sante-veille.sh), étapes `oss_rebuild` ([journal](resultats/sante-veille-oss_rebuild.log)) et `oss_rebuild_complements` ([journal](resultats/sante-veille-oss_rebuild_complements.log)). Lecture publique seulement : API GitHub, API Scorecard et liste anonyme du bucket public des attestations. Rien n'a été installé ni exécuté, et rien n'a été lu ni écrit dans Zot, le cluster ou les VM.

- **Verdict : « Risqué », décision du propriétaire** (« Risqué » en réponse à « J'archive ce relevé […] avec quel verdict ? »). Le projet n'a **aucune release ni aucun tag** depuis la création du dépôt, le 22/05/2024. La règle du doc 04 (« aucune release depuis plus de 12 mois ») s'applique à la lettre. Il est donc interdit : le CLI comme la consommation des attestations publiées par Google. Le second point est une interprétation : le service de données fait partie du projet.
- **Santé** :
  - très actif : 519 commits en 90 jours, aucun de robot ;
  - mais un même compte à adresse google.com a écrit 448 de ces commits et fusionné 99 des 100 dernières PR (employeur non vérifié, approbations non lues) ;
  - CLA Google et un seul éditeur ;
  - installation par `@latest`, sans binaire signé ;
  - Scorecard n/d (404) ;
  - pas de SECURITY.md dans le dépôt, mais celui de l'organisation google existe.
- **Ce qu'il fait** :
  - Google reconstruit les paquets et compare le résultat au paquet publié. La comparaison est **fonctionnelle**, après des « stabilisateurs » qui normalisent par exemple les horodatages et l'ordre des fichiers. Elle n'est **pas au bit près**. Leur propre doc parle d'un signal faible.
  - L'instance publique ne publie que pour `cratesio/ npm/ pypi/` (liste anonyme du bucket), et seulement pour les paquets les plus populaires. Son code contient aussi debian, maven, rubygems et oci. **Go n'est pas couvert.**
  - Le déploiement n'existe que sur Google Cloud : Terraform, fournisseur `google`, avec Firestore, Pub/Sub, Cloud Scheduler et GCS.
  - **Vérification des signatures** : les attestations sont signées par une clé KMS P-256 de Google. D'après le code (`main.go` l. 125 à 160), le CLI vérifie avec les clés publiques embarquées et n'appelle KMS que pour les clés non embarquées ou avec `--verify-online`. Son README dit au contraire qu'un identifiant GCP est obligatoire. C'est lu dans le code, pas exécuté.
- **Non mesuré** : la couverture de nos propres dépendances npm et PyPI. Interroger le bucket enverrait leurs noms à Google.

## Idées à retenir des projets écartés (08/11/2026)

Question du propriétaire : « Mais peut être que dans chacun des projets écartés il y a des idées à retenir? ». Le relevé couvre promo-tools, Macaron et OSS Rebuild, c'est-à-dire les trois dernières questions. Il **ne couvre pas** Rekor, Fulcio et Trillian, examinés le même jour ([section plus haut](#évaluation-à-sec-de-fulcio-et-rekor-08112026-1445-à-1457-utc)), ni les autres projets écartés des docs 00 et 04 (portée corrigée à 20:08 UTC, avant tout push). Les lignes qui portent les idées sont archivées par l'étape `idees` ([journal](resultats/sante-veille-idees.log)), avec en complément les journaux [documents](resultats/sante-veille-documents.log) et [oss_rebuild](resultats/sante-veille-oss_rebuild.log). Ce sont des **pistes de conception, aucune décision**. On ne reprend aucun code de ces projets : seulement des idées.

- **promo-tools** (écarté pour usage : pas de Zot) :
  1. **Un espace « livré » séparé**, alimenté seulement après le verdict. Chez eux, le promoteur évalue la politique, copie l'image par digest et ne recopie que les attestations acceptées. Chez nous, le build écrit déjà dans `artifacts/<projet>/` avant la porte (`docs/02`, l. 113 et 174), puis la porte y attache son verdict, « release ou rejet » (l. 124 et 185). `docs/02` ne décrit pas de dépôt distinct pour la release (relu à 20:08 UTC, avant tout push, l. 100 à 126 et 166 à 182). Pour un consommateur, un dépôt où rien n'entre sans verdict positif serait plus simple à juger.
  2. **Une seule attestation à vérifier pour l'utilisateur**. Chez eux, c'est une VSA du promoteur qui résume les autres (« Users verify that one summary »). Notre verdict de porte pourrait jouer ce rôle s'il prenait la forme d'une VSA, avec `inputAttestations` listant les attestations jugées. Le format actuel du verdict n'a pas été relu pour cette note.
  3. **Un enregistrement de promotion signé**, avec un prédicat dédié : qui a fait entrer quel digest, depuis quel manifeste et à quel commit.
  4. **Des droits séparés dans les manifestes** : la liste des images se modifie en PR, tandis que la liste des registres, plus sensible, reste réservée à quelques propriétaires.
  5. **Un contrôle a posteriori** (`sigcheck`) qui vérifie, et répare, les signatures et attestations manquantes sur le registre de production. Chez nous, ce serait un audit périodique de Zot.
- **Macaron** (« Option », activité en baisse) :
  1. **Une VSA par dépendance tierce**, après nos contrôles d'ingestion, comme le fait GDK.
  2. **Retrouver le dépôt et le commit** d'un artefact publié (« source finder »), pour relier chaque dépendance archivée à sa source.
- **OSS Rebuild** (« Risqué ») :
  1. **Des stabilisateurs nommés**, chacun une fonction pure, composés dans un ordre déclaré. Ils pourraient servir à **classer** les écarts du replay montrés par diffoscope (bénins ou suspects) dans le diagnostic, **sans changer le verdict** : l'exigence B1 reste le bit à bit (`docs/01`, l. 10).
  2. **Deux attestations distinctes** : comment on a reconstruit (`Rebuild`), puis ce qu'on a constaté (`ArtifactEquivalence`). Notre VSA de replay pourrait séparer la recette du résultat.
  3. **Une recette de reconstruction rejouable par n'importe qui**, publiée avec l'attestation (chez eux, un Dockerfile).
  4. **Un rangement prévisible des attestations** par écosystème, paquet, version et artefact.

**Additif du 09/11/2026, 23:29 UTC : contrôles sur Events de `preuves.sh` et de `cilium.sh` lus dans Loki, à sec, non exécutés.** Chantier des Events, suite d'E4 (brique 08c). Les contrôles de `resolveurs_pod`, `scan_saut_suspendre`, `scan_saut_reprendre` (deux) et `cilium.sh verifier` passent par `ev_juge` (`08c-durcissement/evenements-loki.sh`). Loki décide s'il peut juger ; sinon le compte de kubectl décide, comme avant. Dans un rejeu de zéro, `cilium.sh verifier` et `resolveurs` passent avant la 19 et la 19b : Loki n'y juge pas, et le verdict reste celui de kubectl. Chaque contrôle jugé par Loki peut attendre jusqu'à 120 s le témoin de collecte. Essai hors cluster et limites : [08c, additif de 23:29 UTC](../08c-durcissement/resultats/mesures-reelles-predictions.md).

**Additif du 09/11/2026, 23:34 UTC (corrigé à 23:32 UTC, avant tout push)** : pour les Events du CronJob du scan (`preuves.sh`) et `Pulling` de Cilium (`cilium.sh`), kubectl compte aussi au même début que Loki quand Loki juge. Le compte sans borne ne décide plus que si Loki ne juge pas, comme avant. Détail : [08c, additifs de 23:31 et 23:34 UTC](../08c-durcissement/resultats/mesures-reelles-predictions.md).

## Redémarrage des VM : relance d'Alloy de `sc-stockage` (remède (b1) des Events, 10/11/2026, 11:11 UTC)

Décision du propriétaire : « ok pour 1 b1 pour le moment ». [`redemarrer.sh`](redemarrer.sh) relance Alloy de `sc-stockage` une fois les trois nœuds `Ready`, avant Cilium. Alloy v1.21.3 ne relance jamais l'observateur des Events après une erreur au démarrage. Témoin : le compteur de lignes d'Events transmises dépasse 0 après la relance, sans erreur de l'observateur dans le journal d'alloy. Un KO est différé en fin de script. L'essai hors cluster est conforme, 11 cas sur 11. Le passage réel n'est pas lancé : il redémarre les VM et demande un accord à part. Détail : brique 08c, additif de 11:11 UTC de [`mesures-reelles-predictions.md`](../08c-durcissement/resultats/mesures-reelles-predictions.md).

**Additif du 10/11/2026, 11:32 UTC : premier passage réel.** Le passage du 10/11 réécrit `redemarrage-vm.log`, `kata-reseau.log`, `kata-temoin.log`, `openbao-deverrouiller.log`, `openbao-temoin.log`, `openbao-controle.log` et `tsa-temoin.log`. Les versions d'avant sont archivées en `*-avant-b1.log`. Il s'est déroulé de 11:20:20 à 11:31:38 UTC, avec le code 0 : 52 `OK`, 0 `KO`. On y retrouve les 51 contrôles du 07/11 et celui de b1 : Alloy relancé, 249 lignes d'Events transmises. Détail : brique 08c, additif de 11:32 UTC des prédictions.

## Rejeu de zéro S5b : carte à sec (11/11/2026, 22:09 UTC, après « continue »)

Jalon de plateforme décidé le 11/11/2026 à 21:14:51 UTC (« Oui, les trois », README de la [06](../06-deb-sbuild/README.md)) : intégrer la 06, la 08c et la 08d à [`rejeu.sh`](rejeu.sh), puis rejouer de zéro. **Rien lancé, rien modifié** : ni `rejeu.sh`, ni aucun script, ni le cluster, ni Zot. Inventaire en lecture seule des scripts et des README de la 06 et de la 08c ; les points décisifs ci-dessous sont relus dans le code.

### Constats

1. **`rejeu.sh` échouerait déjà, sans rien ajouter, à « J8 (résolveurs) ».** `preuves.sh:2770-2771` attend 4 lecteurs des Secrets du cluster, sans `cilium-operator` : c'est l'état après H5 de la 08c, qui coupe `tls.secretSync` ([`config/valeurs-cilium.yaml`](../08c-durcissement/config/valeurs-cilium.yaml), posé par `h4_bloque`, `durcissement.sh:344`). Les valeurs de Cilium de la 08 et de la 08b ne règlent pas `secretSync` (grep vide) : une installation neuve donne 5 lecteurs, comme le relevé du 06/11 (`resultats/preuves-resolveurs.log:54`). La phrase « `rejeu.sh` n'est pas concerné » de la 08c (README, effets de H1) ne vaut plus pour cette étape.
2. **La 08d n'a rien installé** : `analyse.sh` lit l'API et rend le chart en local. D7 lie cert-manager à l'exposition de services, hors du rejeu (README de la [08d](../08d-cert-manager/README.md), additif de 21:02 UTC du 05/11). Rien à intégrer : une ligne `echo` le dira dans `rejeu.sh`.
3. **`egress-selector-mode: disabled` (08b) est déjà dans le rejeu** : clé dans `08b-rke2/config/sc-confiance.yaml:19`, posée comme `config.yaml` par `rke2.sh installer` (`rke2.sh:96`).
4. **La 06 a tourné entièrement sous la 08c** (H1 à H5 du 06/11, S1, sortie de builds du 10/11). `s4d3.sh prealables` compare le CronJob `rattrapage-deb` à `rattrapage` limites comprises, limites posées par `h5_limites` : sans la 08c, écart (`s4d3.sh:162-176`).
5. **Rien de la 06 n'est appliqué par une étape actuelle**, sauf ce qu'elle a écrit dans les fichiers de la 08 : `politique/porte/taches.yml`, `porte.rego` (repris par `cm_porte` dans « J6 (suite) ») et le `labelSelector` de `politique/declencheurs.yaml` (repris par J6). Pipelines, tâches signées, NetworkPolicy, Trigger et CronJob `rattrapage-deb` ne sont posés que par les scripts de la 06.
6. **Rien de la 08c n'est appliqué par une étape actuelle** : ni appoints RKE2, ni politiques Cilium, ni règles Kyverno, ni limites, ni chemins OpenBao de S1. Seuls le compteur d'Events (19b, L3) et l'alerte `EvenementsMuets` (19, O3) sont déjà dans le rejeu.
7. **Conflit de calendrier** : la tâche planifiée du 21/11/2026 à 16:00 UTC relève la première suppression réelle de la rétention de Zot (07a, G7, délai de 336 h). Un rejeu avant cette date recrée Zot et repousse cette suppression de 14 jours après le rejeu : la mesure du 21/11 serait perdue.

### Ordre proposé : l'ordre historique

Étapes actuelles jusqu'au bloc 07a et VSA inclus, puis **bloc 08c**, puis **bloc 06**, puis `fuites` et « 08b (CIS) ». Raisons : `h5_limites` doit suivre le CronJob du scan (07a, `g7_periodique`) ; `h5_deny` doit suivre les derniers pods sans limites (`g6_temoins`) ; la 06 suppose la 08c (constat 4). Les deux blocs ne tournent que sous `DISTRO=rke2` et `RESEAU=cilium` (`exige_rke2`).

**Bloc 08c**

| # | Étape | Effet | Écart à l'historique |
|---|---|---|---|
| 1 | `durcissement.sh h1_api` (enchaîne `h1_controle`) | appoints RKE2, EventRateLimit, kubelet ; redémarre server et agents | Aucun. Après `kata.sh exemption` (J7), jamais avant |
| 2 | `durcissement.sh h4_bloque` | politiques Cilium du répertoire (dont `intercepteurs-declencheurs`), pare-feu d'hôte, `secretSync` coupé, test 6 avec `T6_FERMES` | Jamais fait sans `h3_audit` avant |
| 3 | `secrets.sh s1_source s1_chains s1_copies` | chemins `kv/` et rôle `chains-zot` dans OpenBao, Chains injecté, Secret `zot-chains` retiré | Aucun |
| 4 | `durcissement.sh h5_limites` | 13 correctifs de `limites.tsv`, `config-defaults` ; OpenBao redémarré et descellé | Aucun |
| 5 | `durcissement.sh h5_deny` | 4 règles en `Deny` | Jamais fait sans H2 en Audit avant ; l'étape n'en dépend pas dans le code |
| 6 | `durcissement.sh h5_roles` | 2 règles natives et leurs liaisons ; redémarre Triggers et l'agent de `sc-build` | Version corrigée du témoin jamais passée : premier passage réel |
| 7 | `sortie-builds.sh` **étape neuve** | `prefetch-deb-sortie` puis `builds-sans-internet` à deux valeurs | `appliquer` et `deb_appliquer` exigent des états intermédiaires (`sortie-builds.sh:192-193`) : à écrire |
| 8 | « J8 (résolveurs) » déplacée ici | contrôle des 4 lecteurs | Mesurée sous H5 le 07/11 |

Exclus : `verifier`, `h2_*`, `h3_*`, `flux*`, les étapes `*_sec`, `h5_cilium` (déjà dans `h4_bloque`, et son contrôle « avant » échouerait, `durcissement.sh:692`), `h6*` (WireGuard mesuré puis retiré), `h5_tests`, `s1_retrait`, tout `evenements.sh` (`appliquer_*` verrouillé sur l'ancienne version, état déjà posé par la 19b et la 19), les relevés et essais.

**Bloc 06** (variante A : même hôte, caches de l'hôte gardés, comme les téléchargements et la CA du reste du rejeu ; fichiers lus présents dans `$W`, relevé de 22:05 UTC)

| # | Étape | Produit attendu (mesuré en S4) |
|---|---|---|
| 1 | `s1.sh amorce` | `amont/library/debian@sha256:7378260c…`, depuis le cache OCI |
| 2 | `s4c.sh verrou publier` | `entrees/sample-app/packaging-deb@sha256:c1719b13…` |
| 3 | `s4a.sh prealables taches reseau pipeline` | `builds/builders/sbuild-debian13@sha256:749d746c…`, deux fois |
| 4 | `s4b.sh taches_deb taches_sources deb sources comparaison` | fermetures `bb7599a2…` (deb) et `50dc73f7…` (Go et npm) |
| 5 | `s4d.sh reseau taches pipeline` | `builds/sample-app-deb@sha256:039949f9…`, deux fois, deb `0b489d43…` |
| 6 | `s4d3.sh prealables deployer chemins` | Trigger, TriggerTemplate, CronJob `rattrapage-deb` repris ; chemin 2 au même digest |
| 7 | `s4d3.sh porte`, compteurs adaptés | porte : deb jugé sans violation, sample-app inchangée |

*Additif du 06/12/2026 (2026-12-06T23:29:12Z), auto-amorçage de la brique 16 : depuis `c1342317`, l'étape 1 n'est plus `s1.sh amorce` mais l'étape `graine` du script frère (`07d (graine)`, B1), qui copie la graine `sbuild-debian13@627a3614` sous `plateforme/graines/`. Ce tableau et les lignes qui suivent (dont celles qui citent `s1 amorce`) décrivent le bloc 06 d'avant la 07d (builder `749d746c`, deb `039949f9`) ; depuis la 07d, le rejeu joue le script frère `07d-deb-go126/rejeu-bloc.sh`. Les commentaires d'en-tête de `rejeu.sh` (lignes 38 et 106) disent encore « S1 amorce » : non modifiés, le banc du branchement comparant ce fichier à HEAD. Clôture : [z-cloture.md](../16-matrice-complete/auto-amorcage/z-cloture.md).*

Exclus : S1 sauf `amorce`, S2, S3, `s4a comparaison`, `s4b provenance`, `s4d prealables`, essais, `provenance` et `comparaison`, S4d2 (`porte` exige l'état d'avant, son effet passe par `cm_porte` en J6), `s4d3 retirer`, S5a, `diag-exec-kata.sh`.

**Modifications de scripts à préparer** (aucune faite) :
- `rejeu.sh` : les deux blocs, « J8 (résolveurs) » déplacée, l'`echo` de la 08d ;
- `sortie-builds.sh` : étape neuve pour poser les deux politiques sur un cluster neuf ;
- `s4d3.sh` : `PIPE_DEB` lu dans `$W/s4d-06/pipeline.ref` au lieu du digest en dur (`s4d3.sh:37`) ; la reproductibilité du bundle de pipeline devient une prédiction, pas une condition ;
- `s4d3.sh porte` : compteurs `8/8` et `28/28` en dur (`s4d3.sh:333, 341`) remplacés par « couvertes = total ».

### Dépendances et limites

- **Externes** : snapshot.debian.org (S4a, S4b), proxy Go et npm (fermeture `sources` : `50dc73f7` peut changer si l'amont bouge). docker.io seulement si le cache OCI manquait.
- **Perdu au démontage, accepté** (D22 (d) de la 19b) : Loki, Grafana, Zot (dont les fermetures altérées de S5a), la VSA ; avec `POUSSER_VSA=1`, la VSA est re-poussée (accord à part).
- **Variante B (hôte neuf)** hors de ce jalon : elle demanderait toute la chaîne S1 à S3 et `packaging:sources`.
- **Reprise par `DEPUIS=`** à une étape antérieure au bloc 08c, sur un cluster durci : casse `kata.sh exemption`, `politique.sh chains` et efface les limites. À écrire dans l'usage.

### Durée et estimation

Dernier rejeu complet : 6 809 s jusqu'à « J8 (helm-cilium) » (`rejeu-rke2-sixieme-passage.log`), puis 2 021 s de reprise (`rejeu-rke2.log`), soit environ 2 h 27. Bloc 08c : environ 20 min (déduit des journaux de la 08c, test 6 compris). Bloc 06 : environ 25 min (`chrono.tsv` de la 06 : 335 s pour S4a, 194 s pour S4b, 890 s pour les chemins de S4d3, S4d non relevé). Total prévu : environ 3 h 15 d'exécution.

**Estimation de S5b** : une journée, préparation à sec et contrôles sur l'hôte compris (quatre scripts modifiés). Une décision s'impose à partir de deux jours.

### Questions au propriétaire

1. **Ordre et périmètre** : étapes actuelles, puis 08c, puis 06 en variante A, comme ci-dessus. Recommandé.
2. **« J8 (résolveurs) »** : (a) la déplacer après le bloc 08c, seule option mesurée, **recommandée** ; (b) couper `secretSync` dès l'installation, ce qui modifie la 08b, non mesuré ; (c) faire détecter l'état par `preuves.sh`.
3. **Calendrier** : lancer après la tâche du 21/11/2026 à 16:00 UTC, **recommandé**, ou avant en renonçant à cette mesure (tâche à désactiver).
4. **Préparation** : accord pour écrire à sec les quatre modifications, avec contrôles sur l'hôte et prédictions. Le lancement, destructif, demandera son propre accord nommé.

**Additif du 11/11/2026, 22:44 UTC : décisions du propriétaire et quatre trous relevés par le conseiller.** Réponses « 1 ok », « 2 ok », « 3 ok » à trois questions :
- **Questions de la carte** : les quatre recommandations sont retenues. L'ordre est : étapes actuelles, puis 08c, puis 06 en variante A. « J8 (résolveurs) » passe après le bloc 08c, option (a). Le lancement vient après la tâche du 21/11/2026 à 16:00 UTC. Les quatre modifications sont préparées à sec.
- **Quatre trous à fermer** pendant la préparation, avant tout lancement :
  1. dérive des étapes actuelles depuis le rejeu de référence du 06/11 (`1f66a3c`), par relevé de chaque attendu modifié ;
  2. digests épinglés dans les tâches signées de la 06, à vérifier reproduits par un rejeu, ainsi que le commit lu par `s4b sources` dans un Forgejo neuf et les poussées sur `workspace/sample-app` avant `s4d3 chemins` ;
  3. `POUSSER_VSA` ;
  4. reprise de chaque étape neuve seule après un passage partiel, et nombre de passages supposé par l'estimation.

  Accord pour faire les relevés 1, 2 et 4 en lecture seule, sur le dépôt et les journaux, sans toucher au cluster.
- **`POUSSER_VSA`** : « 3 ok » répond à « rejeu avec la VSA re-poussée, qui demande un accord pour ce push, ou attendu rendu conditionnel ? ». Je le comprends comme la première option : rejeu avec `POUSSER_VSA=1`. Le push de la VSA garde son accord nommé au lancement. Si cette lecture est fausse, l'attendu de `s4d3 porte` devient conditionnel.

  Pourquoi `s4d3 porte` l'impose : l'étape attend `ok` pour la VSA et pour le scan de sample-app.
- **Le conseiller ajoute** :
  - placer « J8 (résolveurs) » dans le bloc réservé à RKE2, ou écrire que le chemin k3s n'est plus rejouable ;
  - reprendre les cas `reglec` et `slsa`, jamais rejoués avec `porte.rego` étendu par la 06. L'inventaire de la 06 les avait signalés ; la carte les avait omis.

**Additif du 11/11/2026, 23:01 UTC : relevés 1, 2 et 4 faits à sec.** Ils lisent le dépôt (git, code) et les journaux archivés. Rien n'a été lancé, et ni le cluster, ni Zot, ni les VM n'ont été lus. Deux agents de lecture ont fait les relevés 1 et 2 ; j'ai relu leurs points décisifs dans le code. J'ai fait le relevé 4 moi-même.

*Relevé 1 : ce qui a changé depuis la référence `1f66a3c`.*
- `rejeu.sh`, `rke2.sh`, `vm.sh`, `stockage.sh`, `tekton.sh`, `fuites.sh`, `replay.sh`, `observabilite.sh` et les scripts de la 01 sont inchangés.
- **Une seule dérive fait échouer une installation neuve** : « J8 (résolveurs) », déjà connue (constat 1).
- **Passent, d'après les journaux** :
  - `porte.rego` et `taches.yml` étendus par la 06 : la porte, avec ces deux fichiers identiques à HEAD, admet sample-app sans violation (`06-deb-sbuild/resultats/s4d2-porte-3.log:44`) ;
  - les limites des pods d'essai (`preuves.sh` test 4, `kata.sh reseau`) ;
  - `alertes.yml` (promtool) ;
  - `evenements.alloy` (validé en service).
- **Passent, d'après le code seulement**, sans passage depuis leur réécriture :
  - les témoins de la porte sous le nouveau `porte.rego` (`reglec`, `slsa`, `attseule`, `decision3`) : `preparation_appariee` ne se déclenche que là où l'ancienne règle se déclenchait, et le cas `slsa` ne voit aucune tâche ;
  - le test 6 sans `builds-sans-internet` : il revient au chemin d'origine, que les quatre passages du 10/11 n'ont pas suivi ;
  - le test 8 en `n >= 2` ;
  - les pièges de `parite` et `admission` ;
  - la lecture par `evenements-loki.sh` à l'étape Cilium, quand Grafana n'existe pas encore : elle retombe sur kubectl, cas couvert par l'essai local ;
  - le `labelSelector` de l'EventListener ;
  - l'évaluateur de sélecteurs.
- **Inconnu** : `egress-selector-mode: disabled` n'a été appliqué qu'en place, le 10/11. Il n'a jamais été posé à l'installation, avant que Cilium soit prêt. C'est une prédiction du rejeu.

*Relevé 2 : digests, commit et poussées.*
- **Images épinglées dans les tâches signées de la 06** :
  - `outils-prefetch@68e0ae70` et `outils-horodatage@c7bebae2` sont reproduits par les deux rejeux de zéro, celui du 03/11 (k3s) et celui du 06/11 (RKE2) ;
  - `publier-image d21931f3`, `publier-fermeture 7fa92ad3`, `prefetch-gomod` v1 `5e7e5662`, l'image `rattrapage c3992728`, la porte `e77994c2` et `3a7ca1b1` le sont aussi ;
  - l'amorce `7378260c` n'est produite que par `s1.sh amorce`, qui doit donc être dans le bloc 06.
- **Bundles de tâches de la 06** (`4dac0609`, `746c2e11`, `170bef53`, `588617b8`, `3726ff0b`) : jamais rejoués de zéro. Ils sont poussés depuis les fichiers signés versionnés, avec la même fonction que les bundles reproduits : je prédis les mêmes digests. **Aucune nouvelle signature ni relecture de `taches.yml` n'est attendue.**
- **Bundles de pipeline** : ils changent à chaque signature, parce que la signature ECDSA n'est pas déterministe (`s4a.sh:188-189`). C'est mesuré : trois digests de `sample-app-deb` dans `s4d-taches*.log`, deux de sample-app entre les parties du 03/11. `PIPE_DEB` en dur casse donc à coup sûr (modification déjà prévue).
- **Commit `6391fd43`** : posé par J2 (`stockage.sh:327-331`), avec auteur et dates fixes, à partir de l'arbre `30e808ff`, égal à `HEAD:poc/sample-app` aujourd'hui. Reproduit par les rejeux du 03/11 et du 06/11 (`rejeu-rke2-sixieme-passage.log:441`). Condition : ne pas modifier `poc/sample-app` avant le rejeu.
- **Poussées sur `workspace/sample-app`** : seule « J6 (suite) » pousse, puis remet `TETE_J2`. La poussée de la 01 est refusée, et ni la 19, ni la 19b, ni la 07a, ni la 08c ne poussent. La tête vaut `TETE_J2` avant `s4d3 chemins` (lu pour les étapes actuelles, déduit pour la 08c).
- **Déclenchement imprévu du deb** : impossible avant `s4d3 deployer`, puisque le Trigger n'existe pas encore. Après `chemins`, le CronJob `rattrapage-deb` reste actif : rien ne doit purger ni livrer ensuite. `fuites` et CIS ne le font pas.
- **Porte de `s4d3`** :
  - VSA `ok` : vient seulement de `10 pousser_vsa`, d'où `POUSSER_VSA=1` ;
  - scan `ok` : vient de `g4_scan` et de `g7_periodique`, sans condition, mais dépend de l'âge du scan et de la base grype au moment du jugement ;
  - `28/28` pour sample-app : un cumul de l'ancien cluster, quand la référence n'en avait que 6/6 au contrôle 6. Il casse à coup sûr, d'où les compteurs relatifs déjà prévus ;
  - `8/8` pour le deb : ne tient que pour la séquence exacte de deux passages de `s4d pipeline` puis deux de `chemins`.

*Relevé 4 : relancer seule chaque étape neuve.*
- **Se relancent seules** :
  - `h1_api`, `h4_bloque` (`apply --server-side`), `s1_source`, `s1_chains`, `s1_copies` (aucune garde d'état préalable), `h5_limites` (refuse si un PipelineRun est en cours), `h5_deny` et `h5_roles` (le contrôle « avant » lit RBAC, inchangé par la règle). Chaque relance redémarre de nouveau ce qu'elle redémarre ;
  - `s1 amorce`, `s4c`, `s4a`, `s4b`, `s4d` (`purger_pr` avant chaque PipelineRun ; seuls les bundles de pipeline changent).
- **Ne se relancent pas seules** :
  - `s4d3 prealables` et `s4d3 deployer` exigent 0 Trigger et aucune TriggerTemplate (`s4d3.sh:191-192`, `:210`) ;
  - `s4d3 chemins` exige que `sample-app-deb-<tête>` soit absent et `rattrapage-deb` suspendu (`s4d3.sh:263-266`).

  Remède à préparer : l'étape du rejeu commence par `s4d3 retirer`, sans effet sur un cluster neuf, et par une purge de `sample-app-deb-<tête>`. `retirer` ne la fait pas aujourd'hui : cinquième modification.
- **`DEPUIS=`** : une reprise à une étape postérieure au début du bloc 08c fonctionne. Une reprise antérieure, une fois la 08c appliquée, casse (carte, limites) : il faut alors un rejeu complet.

**Estimation révisée** : une journée, en supposant un passage complet (environ 3 h 15) et au plus trois reprises dans les blocs neufs (environ 30 min chacune). Un second passage complet ferait sortir de la journée. Pour comparaison, le rejeu du 03/11 a pris cinq parties et trois correctifs, celui du 06/11 six passages et une reprise. La règle des 2× s'applique à partir de deux jours.

**Modifications à préparer à sec**, sur l'accord « 1 ok » :
1. `rejeu.sh` : blocs 08c et 06 sous RKE2 et Cilium, « J8 (résolveurs) » déplacée dans le bloc 08c, `echo` de la 08d, usage de `DEPUIS=` ;
2. `sortie-builds.sh` : étape neuve qui pose les deux politiques sur un cluster neuf ;
3. `s4d3.sh` : `PIPE_DEB` lu dans `pipeline.ref` ;
4. `s4d3.sh porte` : compteurs relatifs ;
5. `s4d3.sh retirer` : purge de `sample-app-deb-<tête>`.

Chaque modification sera contrôlée sur l'hôte avec les valeurs réelles, puis accompagnée des prédictions du rejeu.

**Additif du 11/11/2026, 23:10 UTC : cinq modifications préparées à sec, NON LANCÉES** (« Oui, prépare-les »).
- [`rejeu.sh`](rejeu.sh) : blocs 08c et 06 après la VSA et avant `fuites`, sous RKE2 et Cilium seulement ; « J8 (résolveurs) » déplacée dans le bloc 08c ; `s4d3 porte` seulement avec `POUSSER_VSA=1` ; ligne de la 08d ; en-tête sur `DEPUIS=`.
- [`sortie-builds.sh`](../08c-durcissement/sortie-builds.sh) : étape `rejeu`. Elle pose `prefetch-deb-sortie`, puis `builds-sans-internet`, sans exiger les états de départ ; invariants dans le cluster.
- [`s4d3.sh`](../06-deb-sbuild/s4d3.sh) :
  - `PIPE_DEB` lu dans `$W/s4d-06/pipeline.ref` ; KO s'il manque ou n'a pas la forme attendue ;
  - compteurs d'horodatage de la porte remplacés par « toutes couvertes » (n/n, n > 0) ;
  - `retirer` purge aussi `sample-app-deb-<tête>`.

**Contrôles sur l'hôte**, valeurs réelles, aucune lecture du cluster :
- les 31 étapes appelées par les blocs existent dans leurs scripts ;
- `bash -n` passe sur les trois scripts ; shellcheck 0.11.0 ne relève aucun avertissement nouveau (0, 4 et 3 types, avant comme après) ;
- `toutes` sur les cinq verdicts réels de S4d2 et S4d3 (4/4, 8/8, 28/28) rend « toutes » ; sur les témoins 3/4, 0/0, vide et a/a, il rend la valeur telle quelle ;
- le test de `PIPE_DEB` accepte le `pipeline.ref` réel (`82c8373d`) et refuse le vide, une référence par tag et un autre bundle de pipeline ;
- les deux politiques de sortie du dépôt sont inchangées depuis leur application du 10/11 (dernier commit à 14:23 UTC, application à 14:29 UTC).

**Non vérifié** :
- `rejeu.sh` n'a pas tourné : il commence par détruire les VM ;
- `sortie-builds.sh rejeu`, `s4d3 retirer` et la nouvelle porte n'ont pas tourné sur un cluster.

**Incident, sans perte.** Pendant les contrôles, une commande mal écrite a lancé `git stash` et mis les trois scripts modifiés de côté. Ils ont été restaurés aussitôt par `git stash pop`. Le diff est revenu identique : 3 fichiers, 71 lignes ajoutées et 7 retirées. Aucune autre commande n'a tourné entre les deux.

**Prédictions** A1 à D3, écrites avant tout lancement : [`resultats/s5b-predictions.md`](resultats/s5b-predictions.md).

**Lancement** : après la tâche du 21/11/2026 à 16:00 UTC, sur accord nommé. Commande : `DISTRO=rke2 POUSSER_VSA=1 mise run confiance:rejeu -- s5b`. Elle détruit les VM ; le push de la VSA demande son propre accord.

### Additif du 12/11/2026 (à partir de 14:04:51 UTC) : S5b avancé, décision du propriétaire « Oui, avance S5b », RIEN LANCÉ

Question posée : avancer S5b au 13/11, après la VSA du deb de ce soir, et replanifier la mesure G7. Réponse : « Oui, avance S5b ». La ligne « Lancement : après la tâche du 21/11/2026 à 16:00 UTC » ci-dessus est remplacée par celle-ci.

- **Lancement** : à partir du 13/11/2026, après l'étape `vsa` de la brique 06 (`s6b.sh vsa`, prévue ce soir), sur accord nommé. Commande inchangée : `DISTRO=rke2 POUSSER_VSA=1 mise run confiance:rejeu -- s5b`. Le push de la VSA garde son propre accord.
- **Pourquoi pas avant la VSA du deb** : `vm.sh` (l. 24) ne détruit que `sc-confiance`, `sc-build` et `sc-stockage`, pas `sc-replay`, et `rebuild` et `vsa` tournent hors ligne dans `sc-replay`. Un rejeu en même temps que le rebuild n'a pas été mesuré : il est écarté par prudence, pas par une mesure.
- **Mesure G7 (07a)** : repoussée, pas perdue. La tâche planifiée `supply-chain-g7-premiere-suppression` (21/11/2026, 16:00 UTC) suppose le Zot redémarré le 06/11 à 15:14:56 UTC ; après S5b, ses chiffres et sa prédiction ne valent plus. Par calcul, sans mesure : avec S5b le 13/11, la première suppression possible tombe 336 h après le plus ancien blob de `builds/scan/**` du nouveau Zot, soit vers le 27/11.
- **Replanification, dans cet ordre** :
  1. au lancement de S5b, la tâche du 21/11 est désactivée ;
  2. après S5b, relevé en lecture seule de `ActiveEnterTimestamp` de `zot.service` et de la date du plus ancien blob de `builds/scan/**` ;
  3. prédiction réécrite et commitée avant la nouvelle date, en tenant compte de `builds/scan/sample-app-deb` si S6a l'a créé (point 8 de la carte de S6 de la 06) ;
  4. tâche replanifiée à la date calculée, avec cette prédiction.
- Rien n'a été lancé ni modifié dans le cluster, Zot, les VM ou les tâches planifiées.

### Additif du 13/11/2026 (note de 2026-11-13T08:59:45Z) : S5b lancé, arrêté à la première étape (code 1), RIEN D'AUTRE LANCÉ

- **Accord** : « Oui, lance S5b » à « Je lance S5b ? (`DISTRO=rke2 POUSSER_VSA=1 mise run confiance:rejeu -- s5b`) ». Lancé à
  08:54:01 UTC (arbre propre, HEAD = origin = cc66a2b), fin à 08:54:05 UTC, code 1 ([journal](resultats/rejeu-s5b.log)).
- **Ce qui a tourné** : `vm.sh detruire` seul. `sc-confiance`, `sc-build` et `sc-stockage` détruites et retirées, leurs volumes,
  le pool et le réseau supprimés ; `sc-replay` intacte (`virsh list --all`, 08:55:20 UTC). Puis `rm -rf -- "$W"` (`vm.sh`
  l. 152) a échoué sur le cache de modules Go en lecture seule de `s4d-06/essais/tmp` et `tmp-bb` (dossiers en 555) : la tâche
  mise échoue et `rejeu.sh` s'arrête. Le reste de `$W` (`~/.cache/supply-chain-poc/08/travail`) est effacé : il reste
  217 entrées (1244 Ko), toutes sous `s4d-06/essais`.
- **Écart à la carte** : `rejeu.sh` (l. 173-174) et la limite connue des prédictions (l. 54) disent gardés les fichiers de `$W`
  de S1 à S4d ; `vm.sh detruire` les efface (l. 152). Défaut de la carte, non relevé à sec : ni la carte du 11/11 ni le contrôle
  d'avant lancement du 13/11 n'ont confronté la première étape du rejeu à ce que le bloc 06 suppose gardé.
- **Entrées du bloc 06 perdues**, sans copie trouvée sous `~/.cache/supply-chain-poc` : `s1-06` (`Packages`, `racine.tar`,
  `hote/` ; lus par `s4a.sh` l. 46-47 et 89, `s4c.sh` l. 30-31), `s2-06` (`chroot.tar` e0b1f37c et la fermeture des 162 debs ;
  `s4a.sh` l. 48), `s4d-06/digest-attendu` (`s4d.sh` l. 327). Le deb de `s3-06` (`s4d.sh` l. 61) a deux copies hors de `$W`,
  sha256 0b489d43 : `06/s6a/fichier` et `06/s6b/cc`. Zot (`sc-stockage`) étant détruit, la fermeture de S2 n'y est plus.
- **Régénération** (d'après les en-têtes, rien lancé) : `s1.sh racine` et `s2.sh racine` demandent un cluster, un pod Kata et
  l'instantané (réseau) ; `s2.sh fermeture` et `s3.sh builds` demandent Zot ; `s4d.sh prealables` refait `digest-attendu`.
  Le bloc 06 n'est donc pas jouable tel quel.
- **Fait sur le même accord** : tâche `supply-chain-g7-premiere-suppression` désactivée (`enabled: false`, non supprimée).
- **Non fait** : rien relancé ; reliquat non effacé ; `vm.sh` et `rejeu.sh` inchangés. Une relance sous le même libellé
  réécrit le journal (`tee`, `rejeu.sh` l. 62) : copie gardée hors dépôt.
- **Règle des 2×** : la régénération de S1 à S3 s'ajoute à la cascade de la 06 ; le « aucune décision due » du recompte du
  13/11 au matin (hors dépôt) est à recompter, non chiffré ici.
- **Écart de forme** : la question de lancement portait `POUSSER_VSA=1`, alors que le push de la VSA garde son propre accord
  (additif du 12/11) ; sans effet, l'arrêt est venu avant. À la prochaine demande, les deux accords seront nommés à part.

### Additif du 13/11/2026 (note de 2026-11-13T11:03:08Z) : rebâti de la plateforme seule, rebâti arrêté à F2 (code 1), RIEN D'AUTRE LANCÉ

- **Accord** : « Oui, avec push » à « Je rebâtis la plateforme seule, jusqu'à « J8 (résolveurs) » ? ». Portée commitée avant
  lancement (1d62777) ; reliquat de `$W` levé à 09:01:29 UTC. Lancé à 09:01:34 UTC
  (`DISTRO=rke2 POUSSER_VSA=1 JUSQUA='J8 (résolveurs)' mise run confiance:rejeu -- s5b-plateforme`), code 1 à 10:58:20 UTC
  ([journal](resultats/rejeu-s5b-plateforme.log)).
- **Passé** : démontage, VM, RKE2, Cilium, J2 à J6, J7 (Kata, admission, BuildKit, voie D, voie A, sans réseau, construction,
  entrées), 0 ligne KO. **Arrêt** à « J7 (fermeture, F2 de la 03) », avant toute écriture de cette étape dans Zot.
- **Cause** : `prefetch.sh image` (F2 de la 03) construit python313, gitMinimal et cacert par `nix build --no-link --offline --inputs-from poc/benchmarks/nix` (l. 52) ; le store de l'hôte n'avait plus `git-minimal-2.51.2` (`2bjyma6x`) ni `nss-cacert-3.123` (`mks1hnym`), chemins des rejeux du 03/11 et du 06/11 ; `--offline` interdit le cache binaire, Nix a donc entrepris de construire 423 dérivations depuis les sources amont, et la source de ncurses 6.5 (`invisible-island.net`) a répondu 403 quatre fois : « cannot download ncurses-6.5.tar.gz from any mirror ».
- **Store vidé, verrou intact** : `poc/benchmarks/nix` à HEAD égal à 0d896df (0 ligne de diff, aucun fichier modifié ; l'arbre
  était « dirty » parce que le rejeu réécrit des journaux suivis) ; le chemin de sortie de git attendu est le même
  (`2bjyma6x`). Le chemin python (`vm6nxpp9`), signé `cache.nixos.org-1`, a survécu : il est tenu par le lien
  `~/.cache/supply-chain-poc/outils/reuse` de `outils:nix`. Les chemins de `--no-link`, sans racine, sont partis : ramasse-
  miettes d'origine NON établie (aucune trace dans le journal de nix-daemon depuis le 06/11).
- **Défaut de conception** : F2 dépend de l'état du store de l'hôte (`--no-link` et `--offline`) ; les binaires de l'image
  `68e0ae70` venaient au moins en partie de cache.nixos.org (python signé `cache.nixos.org-1`).
- **Image gardée** : le passage du 06/11 est intact dans `~/.cache/supply-chain-poc/03/f2` : `outils-a.tar` = `outils-b.tar`,
  layout OCI d'index `68e0ae70`, 8 blobs dont le sha256 égale le nom, `cloture.txt` d'empreinte 66de99598aa176a1 (45 chemins).
- **Non mesurés** (demandés par le propriétaire) : digest de l'image reconstruite (A3 pour `68e0ae70`) et ligne « clôture
  nix » de ce passage : l'étape a échoué avant.
- **`fuites` n'a pas tourné** ; `tools/secrets-depot.sh` lit les secrets de `08/secrets` (dont 8 fichiers du 13/11) et de
  `10/secrets`.
- **Règle des 2×** : S5b estimé à une journée ; deux arrêts ce matin ; à recompter avant la reprise.
- **Décision Nix ouverte** (question du propriétaire du 13/11 : Nix n'a jamais été challengé pour les outils), présentée à
  part ; aucune reprise sans accord.

### Additif du 13/11/2026 (note de 2026-11-13T11:12:29Z) : store peuplé depuis le cache signé, RIEN D'AUTRE LANCÉ

- **Accord** : « Cache signé Nix » à « Comment débloquer F2 ? ». Configuration lue : `require-sigs = true`, seul substitut
  `https://cache.nixos.org/`, clé `cache.nixos.org-1`.
- **Fait** de 11:10:59 à 11:11:01 UTC : `nix build --max-jobs 0` (aucune construction locale permise) de `gitMinimal`,
  `cacert` et `python313` du nixpkgs du banc B, liens de racine dans `~/.cache/supply-chain-poc/03/f2-racines/` (contre un
  prochain ramasse-miettes ; hors dépôt). Copiés depuis le cache : curl 8.20.0, git-minimal `2bjyma6x`, nss-cacert `mks1hnym`.
- **Mesuré** : clôture de 45 chemins, empreinte **66de99598aa176a1**, égale octet pour octet au `cloture.txt` du 06/11 ;
  `nix store verify` code 0. 36 chemins signés `cache.nixos.org-1`, 9 sans signature, compilés sur l'hôte entre 10:29 et
  10:58 UTC pendant l'échec de F2 (attr, acl, coreutils, gmp-with-cxx, gnugrep, gnused, keyutils-lib, pcre2,
  publicsuffix-list) : leurs 9 empreintes NAR sont **égales** à celles des narinfo de cache.nixos.org.
- **Contrôle d'hôte avant reprise** (chemins fixes de `~/.cache/supply-chain-poc` lus par les étapes restantes, recherche par
  motifs, non exhaustive) : tous présents, sauf `03/f2/fermeture-1.digest`, écrit par F2 elle-même (`rejeu.sh` l. 98).

### Additif du 13/11/2026 (note de 2026-11-13T11:40:22Z) : reprise arrêtée au test 6 de J8 (code 1), RIEN D'AUTRE LANCÉ

- **Accord** : « Oui, avec push » à « Je reprends le rebâti à F2, push de la VSA de la 10 compris ? ». Lancé à 11:23:37 UTC
  (`DEPUIS='J7 (fermeture, F2 de la 03)'`, `JUSQUA='J8 (résolveurs)'`, `POUSSER_VSA=1`), code 1 à 11:38:52 UTC
  ([journal](resultats/rejeu-s5b-plateforme-reprise.log)).
- **Passé** : F2 (236 s : aucune construction Nix, aucune copie, « clôture nix : 45 chemins, 263 Mo ; empreinte
  66de99598aa176a1 », image d'outils `68e0ae70` identique sur deux constructions, égale au digest épinglé, copiée dans Zot),
  construction (166 s), réseau de Kata (382 s) ; 174 lignes OK.
- **Arrêt** dans « J8 (tests) », test 6, contre-épreuve (pod Kata privilégié, uid 0, tâche `preuve-test6-temoin`) :
  `ip addr add 10.42.1.250/32 dev eth0` refusé (« AJOUT|refusé », message masqué par `2>/dev/null`, `preuves.sh` l. 807),
  retrait accepté ; `KO   contre : ajout refusé, retrait accepté` (l. 730). Aux passages archivés de la contre-épreuve
  (dont le sixième passage RKE2 du 06/11), l'ajout était accepté. Kata identique au 06/11 (kata-deploy 4.3.1, même
  configuration lue) ; noyau de l'invité 6.18.56, sc-build 6.12.113. **Cause non établie** ; aucune lecture du cluster faite.
- Non lancés : le reste de J8 (tests après test6, bascule, contrôleurs), 01, 19, 19b, 07a, push de la VSA de la 10,
  contrôles 6 et 7, bloc 08c, « J8 (résolveurs) », `fuites`.

### Note du 13/11/2026 (2026-11-13T11:42:58Z) : correction de l'additif précédent, le KO du test 6 est une collision d'adresse

L'additif « reprise arrêtée au test 6 » dit « cause non établie » et parle d'un ajout refusé « dans le pod Kata privilégié » :
c'est inexact. Lu sur l'hôte (`~/.cache/supply-chain-poc/08/travail/preuves/t6-contre-pod.json` et `t6-contre.log`) : le pod
de la contre-épreuve, créé à 11:38:30 UTC, a reçu de Cilium **l'IP 10.42.1.250, celle-là même tirée comme adresse usurpée**
(`status.podIP`, ligne `IP|10.42.1.250`, garde-fou « adresse de eth0 = IP du pod (10.42.1.250) »). L'ajout échoue parce que
l'adresse est déjà sur eth0 (message masqué par `2>/dev/null` : la raison exacte n'est pas mesurée) ; `USURPEE|Zot` et
`USURPEE|Forgejo` sont OUVERT parce que la source est légitime ; le retrait réussit parce que le pod retire sa propre adresse.
- **Défaut du test, pas de la plateforme** : `adresse_libre` (`commun.sh` l. 258) prend la première adresse libre de .250 à
  .200 au chargement de `preuves.sh` (l. 140), `t6_inutilisee` la recontrôle juste avant la création du TaskRun (l. 679),
  mais rien n'empêche Cilium de la donner au pod créé ensuite, et aucun garde-fou ne vérifie « IP du pod ≠ adresse usurpée ».
- Fréquence : d'après 23b4537 (06/11), Cilium tire les adresses au hasard (`ipam: mode: kubernetes`) ; ce tirage n'est pas
  relu dans le code de Cilium et la fréquence d'une collision n'est pas mesurée. Aucune des IP de pod archivées pour la
  contre-épreuve avant le 13/11 n'était 10.42.1.250.

### Additif du 13/11/2026 (note de 2026-11-13T12:26:24Z) : reprise à « J8 (tests) » arrêtée à « J8 (contrôleurs) » (code 1), RIEN D'AUTRE LANCÉ

- **Accord** : « Oui, tel quel » ; prédictions E4 et E5 commitées avant (b2f0c8f). Lancé à 12:04:38 UTC, code 1 à 12:22:01 UTC
  ([journal](resultats/rejeu-s5b-plateforme-j8.log)).
- **Passé** : « J8 (tests) » (770 s, test 6 compris : adresse tirée 10.42.1.249, pods en 10.42.1.66 et 10.42.1.201, ajout et
  retrait acceptés, Zot et Forgejo injoignables depuis l'adresse usurpée avec 3 flux INVALID_SOURCE_IP chacun),
  « J8 (bascule) » (238 s), « J8 (helm-cilium) » (21 s) ; 313 lignes OK.
- **Arrêt** dans « J8 (contrôleurs) » : `KO   tekton-chains-controller : refus des droits dans le journal :  (attendu : 0)`,
  décompte vide après deux erreurs de jq (« null (null) cannot be matched, as it is not a string »). Lecture du code de
  `refus_droits` (`preuves.sh` l. 2334-2346, inchangé depuis d357f4d du 06/11) : `.error` est remplacé par "" s'il manque,
  l'erreur vient donc de `.timestamp | sub(...)` ; `and` ne l'évalue que pour une ligne dont `.error` contient « cannot
  watch ». **Au moins une ligne « is forbidden: User … cannot watch » sans `.timestamp` est dans le journal du contrôleur de
  Chains** (0 redémarrage) : décompte impossible, nature et date non lues. Le seul refus écarté archivé (06/11, Pipelines)
  portait `.timestamp`. L'extrait d'audit de l'étape (`ct-refus-audit.json`, 11 entrées) ne contient aucun refus de Chains.
- Une reprise à « J8 (contrôleurs) » échouerait à l'identique (journal lu depuis le démarrage) ; redémarrer Chains effacerait
  la ligne. Relevé en lecture seule préparé à sec (script du scratchpad, shellcheck tenu), NON LANCÉ.
- **Règle des 2×** : l'estimation de S5b (une journée) supposait au plus trois reprises de 30 min, dans les blocs neufs ; c'est
  le quatrième arrêt (de 08:54:01 à 12:22:01 UTC), avant ces blocs. Seuil de deux jours non franchi ; hypothèse dépassée.

### Additif du 13/11/2026 (note de 2026-11-13T12:30:18Z) : refus de Chains relevé, correctif de `refus_droits` préparé à sec, NON APPLIQUÉ

- **Accord** : « Oui, lance-le » à « Je lance le relevé en lecture seule du journal de Chains ? ». Lancé à 12:29:29 UTC, code 0,
  lecture seule ([relevé](resultats/s5b-releve-refus-chains.log), script dans le scratchpad, hors dépôt).
- **Mesuré** : kube-apiserver démarré à 09:40:31Z (`restartCount` 2 : redémarrage de l'exemption Pod Security de Kata en J7) ;
  contrôleur de Chains démarré à 09:22:40Z, 0 redémarrage ; **une seule** ligne « is forbidden: User », niveau `error`, à
  **09:40:32.442Z** : « cannot watch resource "pipelineruns" in API group "tekton.dev" at the cluster scope ». Clés de la ligne :
  caller, commit, error, knative.dev/pod, level, logger, msg, reflector, stacktrace, **ts**, type : pas de `timestamp`.
- **Lecture** : c'est le cas que `refus_droits` veut écarter (watch refusé dans la minute qui suit le démarrage de
  kube-apiserver, 1 s après ici) ; le contrôle échoue parce qu'il ne connaît que `.timestamp`, la clé du contrôleur de
  Pipelines, alors que Chains date ses lignes par `ts`. **Défaut de l'instrument**, la plateforme n'y est pour rien.
- **Correctif préparé à sec, non appliqué** (accord nommé requis : script du dépôt modifié) : `(.timestamp // .ts)` aux deux
  `def t` et dans la ligne CONSTAT de `refus_droits` (`preuves.sh` l. 2341, 2344, 2346). Essai sur deux lignes synthétiques
  (un watch refusé 1 s après le démarrage, un list refusé une heure plus tard) : avec `ts`, ancien filtre en erreur jq,
  nouveau filtre 1 ; avec `timestamp`, 1 avant comme après.

### Additif du 13/11/2026 (note de 2026-11-13T12:59:26Z) : plateforme rebâtie jusqu'à « J8 (résolveurs) » (code 0), bloc 06 et `fuites` NON LANCÉS

- **Accord** : « Oui, avec push » à « J'applique le correctif et je reprends à « J8 (contrôleurs) », push compris ? ».
  Correctif de `refus_droits` commité avant (ef2d698). Lancé à 12:31:26 UTC (`DEPUIS='J8 (contrôleurs)'`,
  `JUSQUA='J8 (résolveurs)'`, `POUSSER_VSA=1`), « arrêt après J8 (résolveurs) (JUSQUA) » à 12:58:19 UTC, code 0, 1613 s
  ([journal](resultats/rejeu-s5b-plateforme-ctl.log)) ; 441 lignes OK, 0 KO.
- **Passé** : J8 (contrôleurs : refus de Chains de 09:40:32.442Z écarté, 0 compté), 01 (S2 à S6), 19 (O2, O3), 19b (L2 à L6),
  07a (G1 à G4, passage périodique, G8, G6), **VSA de la 10 poussée dans le nouveau Zot**, contrôles 6 et 7 de J8, bloc 08c
  (H1, H4, S1, H5 limites, Deny, rôles, sortie des builds), « J8 (résolveurs) ».
- **État** : plateforme RKE2 et Cilium rebâtie de zéro, 08c appliquée. Restent de S5b : bloc 06 (non jouable tel quel, entrées
  de S1 à S4d effacées le matin), `fuites`, « 08b (CIS) ». Rien de tout cela n'est lancé.
- **Bilan de la journée** : lancements de 08:54:01, 09:01:34, 11:23:37, 12:04:38 et 12:31:26 UTC ; quatre arrêts (effacement de
  `$W` non prévu par la carte, store Nix vidé, collision d'adresse du test 6, clé de date du journal de Chains), dont trois
  défauts d'instruments ou de carte et un d'état de l'hôte ; aucun écart de la plateforme mesuré.

### Additif du 13/11/2026 (note de 2026-11-13T13:01:41Z) : fuites et CIS passés, bloc 06 NON LANCÉ

- **Accord** : « Oui, lance-les » à « Je lance fuites et CIS (DEPUIS=fuites, sans le bloc 06) ? ». Lancé à 13:00:45 UTC
  (`DISTRO=rke2 DEPUIS=fuites`), code 0 à 13:00:58 UTC ([journal](resultats/rejeu-s5b-fin.log)).
- **`fuites`** ([journal](resultats/fuites-s5b-fin.log)) : 195 885, 38 157 et 102 340 lignes de journaux de sc-confiance,
  sc-build et sc-stockage ; témoin retrouvé sur chacune ; « aucun secret dans les journaux des trois VM ».
- **CIS** (profil rke2-cis-1.9, le plus proche de Kubernetes 1.35), [journal](../08b-rke2/resultats/rke2-cis.log) : total 20 PASS,
  61 FAIL, 42 WARN, 7 INFO, contre 18, 61, 44 et 7 le 06/11 ; les lignes 4.2.12 et 4.2.13 (WARN sur deux nœuds le 06/11)
  n'apparaissent plus ; cause non lue.
- **Reste de S5b** : le bloc 06 seul (entrées de S1 à S4d de la 06 effacées le matin), décision à part.

- 2026-11-13T13:19:38Z : racines de F2 : dossier `03/f2-racines/` (additif « store peuplé depuis le cache signé ») gardé tant que le prochain
  F2 n'a pas posé `03/f2/racines/` (`prefetch.sh` modifié le 13/11, README de la 03).

### Additif du 13/11/2026 (note de 2026-11-13T15:52:32Z) : S5b terminé

Plateforme rebâtie de zéro sous RKE2 et Cilium, 08c appliquée, bloc 06 rejoué : tous les jalons de S5b sont passés le 13/11/2026,
en plusieurs passages (rejeux `s5b-plateforme`, `-reprise`, `-j8`, `-ctl`, `-fin`, `-06-a`, `-06-b`, `-06-c`, et S1 à S3 et
`s4d prealables` de la 06 rejoués à la main). Arrêts : effacement de `$W` non prévu par la carte, store Nix vidé, collision
d'adresse du test 6, clé de date du journal de Chains, `SHA256SUMS.s1` oublié par la carte de reprise, assistant d'affinité de
Tekton dans un contrôle ; trois correctifs d'instruments (`preuves.sh`, `s4d3.sh`, racines de `prefetch.sh`) ; aucun écart de la
plateforme mesuré. Digests retrouvés au bit près : `68e0ae70`, `3a7ca1b1`, `f8f221ca`, `440ba93b`, `d8041f9c`, `e0b1f37c`,
`3a0e54ae`, `0b489d43`, `749d746c`, `bb7599a2`, `50dc73f7`, `039949f9`. Suite (`apres-s5b`) : `pousser_vsa` et `lire_vsa` de la
06, relevé G7, option E (outils-prefetch dans la chaîne), cascade 1.0.0-2 ; chacun sur accord.

### Additif du 14/11/2026 (note de 2026-11-14T21:14:38Z) : intégration de S6 de la 06 préparée à sec, NON APPLIQUÉE

Correctif [`rejeu-s6.patch`](rejeu-s6.patch) : étapes S6a et S6b de la 06 après `06 (S4d3)`, porte du deb sous `POUSSER_VSA=1` seulement, attente jusqu'à 13:00 UTC dans la fenêtre des passages planifiés. Détail, trois décisions à prendre et prédictions R1 à R4 : `06-deb-sbuild/resultats/s6a-service-predictions.md`. `rejeu.sh` est inchangé.

**Note du 14/11/2026 (2026-11-14T21:19:48Z) :** `rejeu-s6.patch` appliqué à `rejeu.sh` (« Oui, applique-le ») ; pas encore rejoué.

### Additif du 20/11/2026 (note de 2026-11-20T17:52:19Z) : M5b de la 05 intégré à sec, PAS ENCORE REJOUÉ

`rejeu.sh` reçoit le bloc 05 (option C de la 05), appliqué sous l'accord permanent du 18/11.
- `entree` de `m5b-rejeu.sh` passe avant le démontage.
- Les neuf étapes passent après la 06 et avant `fuites`, sous RKE2 et Cilium, avec `TAG_05=<tag>` seulement.
- Il faut un `TAG_05` neuf par tentative, reprise comprise.
- Détail, relevé statique et ce qui n'est pas mesuré : [carte de M5b](../05-rpm-mock/resultats/m5b-carte.md), note de 2026-11-20T17:52:19Z. Pas de rejeu avant le 28/11/2026.
- **Correction du 20/11/2026 (2026-11-20T17:58:49Z)** : une reprise à « 05 (images) » sous un `TAG_05` neuf repart de « 05 (signature) ». Les sorties de signature sont sous le `TAG`. `vm.sh detruire` efface `$W` (l. 152) : `entree` copie donc les entrées de l'hôte hors de `$W`. Détail dans la carte de M5b, note de 2026-11-20T17:58:49Z.

### Additif du 17/11/2026 (note de 2026-11-17T19:11:07Z) : Kyverno v1.20.0 et choix de la provenance (réserve C)

Lecture du code de v1.20.0 (publiée le 12/11/2026), **rien mesuré, aucune note modifiée** ([script](kyverno-120-selection.sh), [journal](resultats/kyverno-120-selection.log) ; premier passage, deux défauts du script : [journal](resultats/kyverno-120-selection-passage1.log)). Relevé demandé par le propriétaire le 17/11/2026 (« Je parlais du problème vs conforma », puis « Oui, archive-le »). Lecture publique seulement.
- **Ce qui change** : le commit `edd8b239e393` (« extract newest attestation for ImageValidatingPolicy »), présent dans v1.20.0 et absent de v1.19.2, fait retenir à l'ImageValidatingPolicy, par type de prédicat, l'attestation vérifiée **la plus récente**, et non plus la dernière de l'index des referrers. Ordre : date vérifiée du bundle (journal ou RFC 3161) si tous les candidats en ont une ; sinon date de l'énoncé signé (`finishedOn` entre autres, lue aussi sous `runDetails.metadata`) si tous en ont une ; sinon refus (« unable to determine newest »). À date égale, le départage se fait par les octets du contenu.
- **Ce qui ne change pas** : mêmes quatre fonctions CEL (`verifyImageSignatures`, `verifyAttestationSignatures`, `getImageData`, `extractPayload`) ; le sdk garde une seule provenance par type. C'est Kyverno qui choisit : sur le chemin in-toto que suivent nos politiques, et sur la branche referrer du sdk, qui rend aussi une seule donnée, la politique ne voit qu'une provenance et ne peut pas en choisir une autre. Aucun filtre par type d'exécution (0 mention de PipelineRun dans `timestamp.go`), alors que la bibliothèque de Conforma juge le PipelineRun le plus récent.
- **Condition de réouverture de la décision C** (« si Kyverno expose toutes les provenances vérifiées, ou permet de les choisir, par exemple par `finishedOn` ») : **pas remplie à la lettre** ; le mécanisme de la réserve a pourtant changé. Le jugement revient au propriétaire.
- **Dans notre configuration (lecture, non mesuré)** : attestor à clé sans journal ni `tsaCertChain`. cosign v3.1.3 y prend `WithNoObserverTimestamps`, pas `WithCurrentTime` : sigstore-go v1.3.0 ne remonte donc pas de date « heure courante ». La date RFC 3161 du bundle exige un `TrustedMaterial`, nil sur ce chemin rapide. La date retenue serait donc celle de l'énoncé (`finishedOn`) ; la branche du format historique (signature hors bundle) n'est pas relue en entier, et rien n'est mesuré. Avec `tsaCertChain`, le dossier de vérification de v1.20.0 a le même arbre que celui du main du 14/11, où le plantage du 08/11 (issue 18525) a été reproduit.
- **Les 6 cas de sélection de J8 ([journal](resultats/preuves-reserve_c.log))** : les deux dépôts à un seul bundle (`partiel-*`) n'ont qu'un candidat, retenu tel quel : rien ne change (lecture). Pour les deux copies aux mêmes deux enveloppes (TaskRun `00b86d8c`, PipelineRun `1fb94652`), si la date retenue est celle de l'énoncé, le choix ne dépendrait plus de l'ordre de l'index, mais de leurs `finishedOn`, non archivés pour le TaskRun. Pour `horodatage/bundles` (41 bundles, dont des provenances d'autres images du même digest) et `webhook-seul`, la provenance retenue n'est pas déterminable sans rejeu.
- **La PR 18010** (même idée, présente dans v1.20.0) ne touche que `pkg/engine`, le moteur des `ClusterPolicy` ; nos quatre politiques sont des `ImageValidatingPolicy`.
- **Ce qui trancherait** : rejouer les 6 cas avec le CLI 1.20.0. Cela demande d'épingler cette version dans `mise.toml` (installation, accord du propriétaire) et un nouveau protocole, car `reserve_c` n'est pas rejouable tel quel (dépôts d'essai nommés en dur, vides au rejeu). Kyverno reste épinglé en 1.19.2.

## Note datée du 19/11/2026, écrite à 20:25:33 UTC : compte Zot `poc-lien` (brique 09, O5)

Accord du propriétaire, « Maintenant », donné à la demande de la brique 09 (`A-REPORTER.md`, §4 quinquies, sur sa branche `claude/brique-09-sec-fdb4c6`).

**Compte Zot `poc-lien`** : il range les attestations de lien, le rpm signé et les dépôts signés de la brique 09.
- **`stockage.sh`, étape `zot`** : la ligne `htpasswd` (bcrypt, coût 12) est lue dans le dossier de la brique, `~/.cache/supply-chain-poc/09/secrets/zot-poc-lien.htpasswd`, comme pour `poc-replay`. Le mot de passe n'est jamais lu ici. Le bloc est celui de la brique 09, mot pour mot.
- **`stockage/zot.json`** : nouvelle entrée `signes/**`, en lecture anonyme.
  - `poc-lien` peut lire, et créer par digest seulement, avec la même condition CEL que `poc-scan`. Il ne peut ni mettre à jour ni supprimer.
  - Aucun autre compte n'y est cité, comme la brique 09 le demandait. **`poc-ecriture` n'a donc aucun droit d'écriture sur `signes/**`**, à la différence des autres entrées : le motif le plus long remplace `**`.
  - `poc-lien` n'apparaît dans aucune autre entrée.
- **Validation** : avant le rejeu, `zot verify` 2.1.22 a jugé valides la configuration neuve et l'ancienne. Le contrôle portait sur des copies dont les chemins TLS et htpasswd étaient factices.

**Rejeu ciblé** de `mise run confiance:stockage -- zot`, de 20:24:09 à 20:24:16 UTC, code 0. Le journal d'avant est gardé dans [`stockage-zot-avant-poc-lien.log`](resultats/stockage-zot-avant-poc-lien.log).
- Zot a répondu 200 ; son exposition systemd vaut 3,0.
- Le `config.json` installé a le même sha256 que celui du dépôt (`094282b4…`).
- `htpasswd` compte 10 comptes : les neuf d'avant et `poc-lien`.
- L'amorce `ed654c69…` se lit toujours en anonyme ; la mesure de M1b, à 00:01 UTC, en dépend.
- `signes/` est vide.

**Incident, de mon fait** : un second passage, non voulu, a tourné de 20:24:42 à 20:24:48 UTC.
- **Cause** : en écrivant cette note, j'ai mis des accents graves dans une commande `bash -c "…"`. Le zsh de l'hôte les a exécutés avant bash. L'un d'eux contenait `mise run confiance:stockage -- zot`.
- **Ce qui s'est passé** : Zot a redémarré une seconde fois, avec la même configuration, et a de nouveau répondu 200. `chrono.tsv` porte les deux passages.
- **Après coup, à 20:25:13 UTC** : même sha256 installé, mêmes 10 comptes, amorce lisible, service actif.
- **Journaux** : le second passage a écrasé `stockage-zot.log`. La sortie du premier, écrite aussi dans un fichier de travail, est archivée dans [`stockage-zot-1.log`](resultats/stockage-zot-1.log).
- **Autres substitutions** : les autres mots entre accents graves ont échoué, faute de commande de ce nom. Une seule a fait autre chose : `zot`, appelé sans configuration, a imprimé son aide. Le fichier `htpasswd` de la brique 09, en 0600 et non exécutable, a été refusé à l'exécution ; son contenu n'a pas été affiché.

**Non mesuré ici** : les droits de `poc-lien` (création par digest acceptée ; tag, suppression et écriture hors de `signes/**` refusés). C'est l'étape `droits_zot` de la brique 09.

**Retrait** : retirer l'entrée `signes/**` de `stockage/zot.json` et le bloc de `stockage.sh`, effacer la ligne `htpasswd` de la brique, puis rejouer `stockage.sh zot`.

**À reporter**, non fait ici (`A-REPORTER.md` de la brique 09) : ajouter `zot-poc-lien.password` et `openbao-lien.secret` de `09/secrets` à la boucle de `tools/secrets-depot.sh`.

**Additif du 23/11/2026, 13:22 UTC (brique 07b, pièce 4, accord du propriétaire « Oui, pose la 4 ») : compte Zot `poc-vex`.** Entrée `builds/vex/**` de `stockage/zot.json` (lecture anonyme ; `poc-vex` seul écrivain, création par digest seulement ; motif le plus long, qui remplace `builds/**`) et bloc htpasswd de `stockage.sh` (hash lu dans `07a/secrets`). Un seul passage de `mise run confiance:stockage -- zot`, de 13:21:29 à 13:21:35 UTC, code 0 ; journal d'avant gardé dans [`stockage-zot-avant-poc-vex.log`](resultats/stockage-zot-avant-poc-vex.log). Configuration installée = dépôt, 11 comptes. Détail : [`07b-carte.md`](../07a-sbom-grype/resultats/07b-carte.md). **Retrait** : retirer l'entrée `builds/vex/**` et le bloc de `stockage.sh`, effacer la ligne htpasswd de la 07a, puis rejouer `stockage.sh zot`.

**Additif du 2026-11-23 (2026-11-23T15:25:22Z) : décision du propriétaire, Kyverno corrigé en service de façon permanente.** Question : « Mettre le Kyverno corrigé en service de façon permanente, après le rejeu ? » ; réponse : **« Oui, après le rejeu »**. Jusqu'ici, le correctif v2 n'avait servi qu'au passage borné du 09/11 (retour à l'image officielle, voir l'additif de 13:58 UTC) ; le rejeu `plateforme-1` réinstalle Kyverno 1.19.2 officiel. Préparation à sec pendant le rejeu (image du contrôleur d'admission reconstruite depuis le cache `08/kyverno-correctif`, intégration au rejeu pour que le prochain rejeu ne revienne pas à l'officiel) ; pose après la fin du rejeu. Rien n'est posé à cette heure.

**Additif du 2026-11-23 (2026-11-23T15:27:05Z) : avant de préparer Kyverno corrigé, trois lectures (rien posé).**
- Amont, en lecture publique seule : la PR kyverno/kyverno#18533 (« fix(ivpol): honor inline trustedRoot when the transparency log is ignored ») est **ouverte, non fusionnée** ; l'issue #18525 est **ouverte**. Kyverno **1.20.0** est sorti le 12/11/2026 : rien n'indique qu'il porte le correctif (PR non fusionnée), non éprouvé.
- **Aucune politique en service ne lit `tsaCertChain`** : seul `politique/reserve-c/ivpol.tmpl.yaml` s'en sert (réserve C, sautée par le rejeu) ; `commun.sh` ne l'ajoute qu'aux politiques d'essai de J5, jugées par le CLI officiel. Mettre l'image corrigée du contrôleur d'admission en service **ne changerait aucun verdict** à elle seule ; le gain demande une politique d'admission qui lise `tsaCertChain` (changement de politique, accord à part).
- Rejeu : les témoins du bug (J5 `chemins`) passent par le CLI officiel, non par l'admission ; `etape_installer` exige que toutes les images de `kyverno` viennent de `amont/kyverno/` (à adapter pour une image corrigée). Cache du correctif (`08/kyverno-correctif`, clone v1.19.2, Go 1.26.9) intact : binaire `2b36652a…` et image `eec37159…` reconstructibles localement.

**Additif du 2026-11-23 (2026-11-23T15:29:26Z) : Kyverno 1.20.0, choix du propriétaire « Essayer 1.20.0 d'abord » ; CLI téléchargé et vérifié, prédiction de l'essai.**
- [Premier téléchargement](resultats/kyverno-1.20.0-telechargement.log) : empreinte conforme à `checksums.txt`, mais **signature refusée** : l'identité attendue (`release.yaml`) n'est pas celle du certificat. Identité réelle : `.github/workflows/release-publish.yaml@refs/tags/v1.20.0`, workflow présent au tag (« Publish and remotely verify tested release », `id-token: write`), relu en lecture publique.
- [Second téléchargement](resultats/kyverno-1.20.0-telechargement-2.log), identité épinglée sur `release-publish.yaml@refs/tags/v1.20.0` : **tenu** ; archive `06b8f3ca…` = `checksums.txt`, signatures Sigstore de l'archive et de `checksums.txt` vérifiées, identité voisine (v1.19.2) refusée ; binaire `26054ccd…`, `v1.20.0`, commit `f666af06…`. Rangé hors du dépôt et de `mise.toml` (`08/kyverno-1.20.0/bin`).
- Étape neuve `kyverno-correctif.sh cli_autre` (`KYVERNO_AUTRE`, `KYVERNO_AUTRE_NOM`) : les huit cas de J5, le CLI officiel 1.19.2 en témoin bloquant (le bug doit s'y montrer), puis le CLI essayé, chaque cas classé « comme le correctif » ou « comme le bug ». Lecture seule de Zot ; lancée après J6 du rejeu (clé de Chains et dépôts de J5 recréés).
- **Prédiction** : **1.20.0 garde le bug** (4 cas sur 4 « comme le bug ») ; confiance moyenne : la PR #18533 n'est pas fusionnée, mais une refonte de la vérification en 1.20 pourrait avoir changé le chemin fautif.

**Additif du 2026-11-23 (2026-11-23T15:32:35Z) : résultat de l'essai de Kyverno 1.20.0, la prédiction tient.** [Journal](resultats/kyverno-correctif-cli_autre-1.20.0.log) (`cli_autre`, 15:32:11 UTC, lecture seule de Zot, dépôts de J5 recréés par le rejeu `plateforme-1`) : témoin officiel 1.19.2 conforme sur les huit cas (le bug s'y montre) ; **CLI 1.20.0 : 4 cas sur 4 « comme le bug »** (`ERREUR` interne là où le correctif donne `PASS` ou `FAIL`), les quatre autres identiques. **Kyverno 1.20.0 ne corrige pas le plantage de `ctlog.tsaCertChain`** : la voie officielle signée n'existe pas à ce jour ; restent l'image corrigée locale (seule, ou avec une politique qui lise `tsaCertChain`), choix du propriétaire.

**Additif du 2026-11-23 (2026-11-23T15:38:26Z) : décision « Image + politique », préparation à sec (rien posé).**
- `kyverno-admission.sh construire` rejoué en local ([journal](resultats/kyverno-admission-construire-permanent.log), suffixe `KA_SUFFIXE` : journaux du 09/11 intacts) : **binaire `2b36652a…` et couche `ee53788e…` identiques au 09/11**.
- Script neuf [`kyverno-permanent.sh`](kyverno-permanent.sh) (`sec`, `pose`, `retour`) : politique **`horodatage-livraison`**, contrôle 9 de `commun.sh` (attestor à clé de Chains, bundles de `horodatage/bundles`, **`tsaCertChain`** de la TSA du PoC), bornée à un espace neuf **`livraison`** (Pod Security restricted), toutes les images, **évaluation de fond coupée** (`spec.evaluation.background.enabled: false` : les contrôleurs officiels `background` et `reports` ne l'évaluent pas) ; bascule du seul contrôleur d'admission sur `essais/kyverno-correctif@eec37159…`, par les fonctions du passage du 09/11 (`pod`, `admission`, `pret`, `bascule`, lues dans `kyverno-admission.sh`).
- [`sec`](resultats/kyverno-permanent-sec.log) (15:38:06 UTC) : **tenue** ; politique rendue `d131791f…`, espace et politique acceptés en dry-run serveur ; image en service : officielle ; image corrigée absente du Zot neuf (étape `image`, écriture dans Zot, après le rejeu). Un premier passage de `sec` (15:37:53) affichait la clé publique de Chains et le certificat de la TSA (filtre fautif) : journal non commité, effacé, filtre corrigé.
- **Recette prévue de `pose`** : témoin avec l'image officielle (pod d'essai en `livraison`, bundle horodaté valide : refusé par une erreur interne) ; après bascule, même pod **admis sans erreur interne** ; image sans provenance (`amont/kyverno`) **refusée par C9** ; même pod hors de `livraison` admis ; retour arrière en une commande (`retour`).
- **Ordre** : après le rejeu `plateforme-1`, puis après M5b (ne pas changer l'admission sous ses PipelineRuns). Intégration au rejeu (étapes finales `image` et `pose`) écrite après la fin de `plateforme-1` : `rejeu.sh` n'est pas modifié pendant qu'il tourne.
- **Écart accepté** : image construite par nous, sans release signée ni provenance de l'éditeur (doc 04, §1) ; vérifiée par sa reconstruction au bit près. Additif d'ADR à écrire à la pose.

**Additif du 2026-11-23 (2026-11-23T18:41:22Z) : pose de Kyverno corrigé et de `horodatage-livraison`, prédiction (accord du propriétaire « Oui, pose », après M5b).**
- `KA_SUFFIXE=permanent kyverno-admission.sh image` : couche `ee53788e…` (construite à 15:35, toujours là) ajoutée au manifeste amd64 officiel `6f0c5200…` relu dans le Zot neuf ; **image poussée à `eec37159…`**, le digest du 09/11 (même base, même couche) ; 4 couches, configuration identique à l'officielle, binaire de la couche = binaire construit.
- `kyverno-permanent.sh pose` : espace `livraison` et politique `horodatage-livraison` posés, politique prête ; **témoin officiel** : pod d'essai (bundle horodaté valide) en `livraison` refusé avec erreur interne ; bascule du contrôleur d'admission, rollout tenu, pods sur `eec37159…`, webhook à l'écoute ; **`horodate` admis sans erreur interne** ; **`sans-provenance` refusé par C9 sans erreur interne** ; `hors-livraison` admis ; image en service : corrigée ; **bilan : tenue**.
- Confiance haute pour l'image (reconstruction au bit près) ; moyenne pour le témoin officiel (le refus attribué dépend du motif de l'erreur interne, relevé `INATTRIBUÉ` possible le 09/11 : `FAIL` attendu, `INATTRIBUÉ` serait un écart de forme, à noter).

**Additif du 2026-11-23 (2026-11-23T18:43:04Z) : Kyverno corrigé EN SERVICE et `horodatage-livraison` posée ; la prédiction de 18:41:22Z tient, sauf un défaut du script.**
- [`image`](resultats/kyverno-admission-image-permanent.log) (suffixe `permanent`) : **image poussée à `eec37159…`**, le digest du 09/11 ; 4 couches, configuration et binaire conformes.
- [`pose`](resultats/kyverno-permanent-pose.log) (18:41:37 à 18:42:07 UTC) : espace `livraison` et politique posés, politique prête ; **témoin officiel : pod horodaté refusé avec erreur interne** (le bug) ; bascule : rollout tenu, pods sur `eec37159…`, webhook à l'écoute en 2 s ; **`horodate` admis sans erreur interne** ; **`sans-provenance` refusé par C9 sans erreur interne** ; image en service : corrigée ; **bilan : KO**, à cause du seul cas `hors-livraison` : refusé par `zone-confiance` (l'espace `horodatage` exige `nodeSelector zone=confiance`, que le cas ne posait pas ; le passage du 09/11 le posait) : **défaut du script, pas de Kyverno**.
- Script corrigé (`cas` prend la zone) ; étape neuve `recette` (dry-run seul) : [**tenue**](resultats/kyverno-permanent-recette.log) (18:42:27 UTC) : `horodate` admis, `sans-provenance` refusé par C9, `hors-livraison` admis, aucune erreur interne.
- **Intégration au rejeu** : trois étapes finales dans `rejeu.sh` (après le bloc 05, avant la 08d) : `construire`, `image`, `pose`, journaux suffixés par le libellé ; non rejouées à cette heure. ADR 0000 : additif (aucune note ne change).
- **Retour arrière** : `kyverno-permanent.sh retour` (image officielle par digest, politique et espace retirés), sur accord.

### Additif du 23/11/2026 (note de 2026-11-23T20:18:03Z) : entrées de l'hôte du bloc 06 gardées hors de `$W`

- **Défaut** : `vm.sh detruire` efface `$W`, or le bloc 06 lit sous `$W` l'InRelease et `Packages.xz` de S1 et le deb de S3 (défaut relevé le 13/11, reproduit le 23/11 au rejeu `plateforme-1`).
- **Correction** (sur le modèle de `m5b-rejeu.sh entree`) :
  - `06-deb-sbuild/rejeu-entrees.sh garder` s'exécute avant le démontage, sous RKE2 et Cilium. Il copie ces trois fichiers dans `~/.cache/supply-chain-poc/06/rejeu-entrees`, avec leurs empreintes épinglées, et refuse le démontage si une entrée manque ;
  - l'étape « 06 (entrées de l'hôte) » (`replacer`) les recopie avant « 06 (S4c) » ;
  - l'étape « 06 (S4d, prealables) » refait `digest-attendu`.
- **Mesures** :
  - banc : 10 cas, 0 écart ;
  - reprise du bloc 06 : R1 à R7, F1 à F3 tenues ([carte et résultats](../06-deb-sbuild/resultats/reprise-06-rejeu-23-11-predictions.md)) ;
  - câblage exercé par `DEPUIS` et `JUSQUA`, sans démontage.
- **Non mesuré** : un rejeu de zéro d'un seul trait avec ce câblage.

### Additif du 23/11/2026 (note de 2026-11-23T23:40:07Z) : rejeu `un-trait-1` et sa reprise

- **Passage de 20:35:05Z** ([journal](resultats/rejeu-un-trait-1.log)) : gardes d'avant démontage tenues, démontage, VM, RKE2, Cilium, J2 à « J8 (helm-cilium) » passés ; **arrêt à « J8 (contrôleurs) »** (22:07:01Z) sur un watch des Secrets de `builds` refusé 2 s après le redémarrage de kube-apiserver par J7 ([relevé](resultats/rejeu-un-trait-1-audit-403.log)). Défaut du contrôle de l'audit, pas des droits : corrigé par `secrets_ctrl_juge` dans `preuves.sh` ([banc](resultats/controleurs-juge-banc.log), 12 cas, 0 écart).
- **Reprise à « J8 (contrôleurs) »** ([journal](resultats/rejeu-un-trait-1-reprise.log), `TAG_05=m5b-4`, `POUSSER_VSA=1`) : fin à 23:34:39Z, code 0, 4805 s, aucun KO ; **R0, R1 et U3 à U13 tenues** ([prédictions et résultat](resultats/rejeu-un-trait-1-predictions.md)).
- **Premier rejeu du bloc « 08 (Kyverno corrigé) »** : image `eec37159…` reconstruite à l'identique, `horodate` PASS, `sans-provenance` FAIL, `hors-livraison` PASS ; l'image corrigée est en service.
- **Câblage des entrées de l'hôte du bloc 06** : `garder` avant le démontage (passage de 20:35) puis `replacer` après l'effacement de `$W` (reprise) : tenu. Le « non mesuré » de l'additif de 20:18:03Z est levé, en deux passages et non d'un seul trait.
- **État** : clés publiques archivées réécrites par le rejeu : scanner `007f233f…`, VEX `aeef0a8c…` et témoin de G6 ; l’export Hubble posé à la main le 20/11 n’est pas dans `rejeu.sh` : il est perdu (relevé en lecture seule à 23:41:20 UTC : `cilium-config` à 163 clés, sans `hubble-flowlogs-config-path` ; ConfigMap `cilium-flowlog-config` absent).
- **Non mesuré** : un rejeu de zéro entier d'un seul trait avec `secrets_ctrl_juge`.

## Additif du rejeu : KPI de la brique 20 (note de 2026-11-24T22:05:39Z)

`rejeu.sh` remet le compte Grafana `kpi-journal` et l'exportateur des KPI en fin de rejeu, après Kyverno corrigé et avant `fuites` (décision « Pose au rejeu, sans dates (Recommandé) », [essai à sec de `kpi-pose.sh`](../20-kpi/resultats/e7-predictions.md)). **Seulement si `TAG_05` est posé** : sans le rpm au catalogue, l'exportateur refuse ; un rejeu sans M5b, comme `plateforme-1`, perd donc la pose. `bash -n` seulement, jamais rejoué. Après un rejeu : clés à relire et commiter, `releve-dates.py ecrire`, commit, `kpi-pose.sh pose` (accord). Depuis le 24/11 (note de 2026-11-24T22:19:37Z), `fuites` cherche aussi le mot de passe de `kpi-journal` ([banc sec, 11 cas, 0 écart](../20-kpi/resultats/e8-essai-fuites.log), 22:17:05 UTC), jamais lancé sur les VM dans cette version. **Constat du même relevé** : `fuites` ne cherche que `08/secrets` et ce fichier. Les secrets des 07a, 09 et 10 ne sont pas cherchés (choix à poser au propriétaire). Depuis le 25/11 (note de 2026-11-25T09:32:01Z), `fuites.sh` cherche aussi 6 secrets des 07a, 09 et 10, par leur nom ([banc sec](../20-kpi/resultats/e10-predictions.md)) ; jamais lancé ainsi sur les VM.

## Clôture (02/12/2026, 2026-12-02T19:52:58Z)

Décision du propriétaire « Déclarer et clore », verbatim, sur la question « Que fait-on de la 08 ? » (choix proposés : déclarer le seuil atteint avec réserves et clore la brique, ou attendre la porte Kyverno de l'autre session). **Le seuil de la 08 est déclaré atteint avec réserves et la brique est close.** Le seuil écrit (ligne 3) nomme Conforma, pas la porte Kyverno ; il a été mesuré sous k3s le 02/11, puis sous RKE2 le 01/12.

- **Seuil** (Tekton + HMAC, Chains, OpenBao, job TSA, Trusted Resources, Kyverno, Conforma, RBAC, nœuds dédiés, posture des pipelines ; 8 tests négatifs refusés avec trace) :
  - sous k3s : J1 à J8 ; rejeu `cloture` du 02/11, tests 1 à 8 sans KO ni ÉCART (README, section J8) ; « Contrôle de fin de J8 : atteint », clôture de J8 accordée le 02/11 ;
  - sous RKE2 `v1.35.9+rke2r1` : rejeu « go-amont » du 01/12 ([`rejeu-go-amont-1.log`](resultats/rejeu-go-amont-1.log), lignes 3287 à 4019) : tests 2, 4, 5, 3, 1, 6, 7 et 8 de 15:41:57Z à 15:53:21Z, 11, 13, 13, 22, 13, 36, 20 et 24 OK, 0 KO, 0 ÉCART ; durée J8 752 s. Test 6 : les 32 contrôles du 02/11, plus 4 propres à RKE2 (etcd et superviseur injoignables, avec leurs contre-épreuves) ; repassé à la reprise 2 (2026-12-01T18:07:17Z, [`preuves-test6.log`](resultats/preuves-test6.log) : 36 OK, 0 KO). Les KO des reprises tombent hors des tests (page d'export de la 19b ; deb extrait du scan de la 07a, reprise 2, ligne 1946) ;
  - versions au rejeu du 01/12 : Chains v0.29.9, Kyverno v1.19.2 (digests épinglés).
- **Depuis** : plateforme passée de k3s à RKE2 (décision du 05/11, [08b](../08b-rke2/README.md), close le 01/12 avec un écart accepté) ; 08c close le 09/11 ; rejeux S5b (13/11), `un-trait-1` (23/11) et « go-amont » (01/12) ; statut du 19/11 en partie périmé ([relecture de docs/03](../../../docs/03-validation-briques.md#relecture-des-restes-01122026)).
- **Réserves** :
  - seuil écrit pour k3s dans le titre de ce README et au README racine ; tenu sous RKE2 par des rejeux en plusieurs passages, jamais d'un seul tenant (écart de la 08b) ;
  - Conforma, élément du seuil (tests 7 et 8) : `build_script_used` muette sur la provenance v1 en service, succès sans juger la tâche ([`chains-v0300-cause-build-script-2.log`](resultats/chains-v0300-cause-build-script-2.log), 26/11) ; réserve C au vu de Kyverno 1.20.0 et plan de sortie de Conforma non décidés ; la porte Kyverno de l'autre session n'a pas tourné en pod. Si elle remplace Conforma, les tests 7 et 8 seront à rejouer, sur une nouvelle décision ;
  - Chains v0.30.0 : la porte refuse le nouvel énoncé ; tektoncd/chains#2096 non mesurée ; Chains reste en v0.29.9 ;
  - blocage de la publication par un referrer bundle v0.3 : non mesuré ;
  - PipelineRun recréé sous le même nom : corrigé dans les scripts seulement (`purger_pr`), aucune garde dans la plateforme, pistes non mesurées, pas de ticket amont (décision du 30/10) ;
  - Kyverno corrigé : background, rapports, durée et redémarrage non prouvés ; Kyverno 1.20.0 lue, non mesurée ;
  - option E (03) ;
  - points C passés en réserves nommées, sans décision : retrait de l'annotation de Chains (test 3) ; cert-manager (D7 : services, Gateway, émetteur) ; journal de `sc-replay` dans Grafana (route non choisie). Le nettoyage de `~/r5n` et de `/var/lib/replay-buildkit-n` relève de la 10.
- **Effort : non jugé** : aucun suivi en personnes-semaines ; [`chrono.tsv`](resultats/chrono.tsv) date les étapes des scripts seulement. Estimation 5,5 pw au README racine : la règle des 2× (11 pw) ne peut pas être jugée.
