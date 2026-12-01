# ADR 0001 : runtime, isolation des builds et infrastructure du PoC

- **Statut** : **Proposé (provisoire)**. Version définitive en phase 3, après les briques 05, 06 et 08.
- **Date** : 2026-10-28 ; infra du PoC inventoriée le 2026-10-29
- **Décideurs** : propriétaire du projet (à valider) et administrateur du domaine de replay (**à nommer**)

## Contexte

SLSA Build L3 (v1.2) exige :
- une provenance générée par un plan de contrôle hors de portée du build ;
- un environnement **éphémère** par build ;
- aucun accès des étapes utilisateur aux secrets de la plateforme ;
- aucun empoisonnement de cache entre builds.

Les outils de packaging (mock, sbuild unshare, Buildah, BuildKit rootless) demandent des privilèges ou des user namespaces. Un pod privilégié sur un nœud partagé casse l'isolation. L'infrastructure du PoC est maintenant connue : un laptop bare metal avec KVM ([inventaire](../../poc/infra/README.md)). Restent à fixer la topologie des nœuds dédiés et le modèle CPU x86-64-v3 des VM.

## Options

### Runtime

| Option | Niveau SLSA atteignable | Commentaire |
|---|---|---|
| **Kubernetes (k3s) + Tekton/Chains** | **L3** | Chains signe hors des pods ; RBAC, Kyverno, nœuds dédiés |
| docker compose seul | **L2** | La provenance est produite depuis le job. L3 seulement en écrivant soi-même un plan de contrôle et une isolation par VM |
| Les deux | L3 pour les builds | Les services de stockage (Forgejo, Zot, OpenBao, DT…) peuvent tourner en compose hors du cluster |

### Isolation (selon l'infrastructure)

| Infrastructure | Isolation recommandée | Prérequis |
|---|---|---|
| **Bare metal** | **Kata Containers** (`privileged_without_host_devices=true`) pour mock, sbuild et images ; pods en user namespace pour les builds Go | KVM |
| **VM avec virtualisation imbriquée** (Proxmox, VMware, cloud type AWS C8i/M8i/R8i) | Kata (pénalité de performance à mesurer), repli gVisor | `/dev/kvm` exposé dans la VM, CPU **x86-64-v3** exposé |
| **VM sans virtualisation imbriquée** | **gVisor** (plateforme systrap) ou **pods en user namespace** (K8s ≥ 1.36, noyau ≥ 6.3) ; mieux : une VM éphémère par build via l'API de l'hyperviseur | mock et sbuild sous gVisor ou en userns : **non documenté, à tester** (brique 05) |

À noter : **kind ne convient pas à Kata** (KVM imbriqué dans un nœud qui est lui-même un conteneur, noyau partagé), d'où **k3s**.

## Décision provisoire

1. **Runtime** : **k3s** pour le plan de build et de confiance, ce qui donne L3. Les services de stockage pourront sortir du cluster en compose (décision définitive en phase 3).
2. **Infrastructure du PoC** : **un laptop bare metal avec KVM** (inventaire du 29/10/2026, [`poc/infra`](../../poc/infra/README.md)) :
   - **bare metal vérifié** (`systemd-detect-virt` : `none`) ; Intel i7-11800H, 8 cœurs et 16 threads, x86-64-v4 (AVX-512), 61 Gi de RAM sans swap, NVMe 1 To ; Ubuntu 26.04.1, noyau 7.0, cgroup v2 ;
   - **prérequis de Kata présents** : `/dev/kvm` accessible, `vhost_vsock` chargé, **virtualisation imbriquée active** (`kvm_intel.nested=Y`). Kata n'est pas installé ;
   - user namespaces non privilégiés disponibles, sans restriction AppArmor ;
   - contraintes : environ 21 Gi de RAM et 90 Go de disque réellement disponibles au relevé, car l'hôte sert aussi de poste de travail.

   Dimensionnement minimal estimé en phase 1, pour un serveur ou une VM avec KVM et un CPU **x86-64-v3** exposé :

   | Rôle | vCPU | RAM | Disque |
   |---|---|---|---|
   | Nœud « confiance » (Chains, OpenBao, Kyverno, Conforma) | 4 | 8 Gi | 50 Go |
   | Nœud « build » (Kata) | 8 | 16 Gi | 150 Go |
   | Stockage (Forgejo, Zot) | 4 | 8 Gi | 300 Go |
   | **Domaine de replay** (hôte distinct, autre administrateur) | 8 | 16 Gi | 150 Go |

   Ce dimensionnement est estimé à **réviser après les benchmarks 2a** (Konflux demande au moins 12 Gi pour sa seule démo sur Kind). **Révision pour le laptop, validée par le propriétaire le 29/10/2026** ([`poc/infra/README.md`](../../poc/infra/README.md)) : une phase à la fois ; kind jetable pour le banc A1 ; pour la brique 08 et la suite, **trois VM libvirt avec k3s** (confiance 4 vCPU / 8 Gi, build 6 vCPU / 10 Gi avec Kata imbriqué, stockage 2 vCPU / 6 Gi ; 70 Go) et un modèle CPU nommé sans AVX-512 (`Haswell-v4` avec `vmx` exigé et `check='partial'`, vérifié au banc A2 le 29/10/2026 : x86-64-v3 sans v4, KVM imbriqué fonctionnel). kind est écarté pour la brique 08 : ses nœuds sont des conteneurs privilégiés qui partagent le noyau de l'hôte.
3. **Isolation** : Kata si KVM est disponible, ce qui est le cas sur le laptop (à installer et à mesurer, y compris en virtualisation imbriquée) ; sinon gVisor ou user namespace, selon les résultats de la brique 05.
4. **Domaine de replay** : hôte ou cluster distinct, **administré par une autre personne** (à nommer), avec sa propre clé de VSA. En 2b-1, ses images de build sont « indépendantes minimales » : toolchain Go officielle à checksum vérifié, image reconstruite dans ce domaine.

   > **Constat de la brique 10, R4 (03/11/2026), avec une image de build « indépendante minimale »** : toolchain Go de go.dev, busybox de Debian, `Env` déclaré, digest `dc20b752…`, différent de celui du plan de confiance. Le rebuild **hors ligne** dans la VM `sc-replay` (BuildKit 0.25.2, caches froids, lien coupé, aucune émission de la VM) redonne bit à bit l'image signée par Chains, `3a7ca1b1…` (`PASSED`). Un `go build` direct donne le même binaire ([README de la brique](../../poc/bricks/10-independent-replay/README.md)). L'administrateur reste le propriétaire, par écart documenté (D1 b) ; aucune note modifiée.

   > **Constat de la brique 10, R5 (03/11/2026)** : la VSA est écrite et signée **dans la VM, sans réseau** (`unshare -rn`), avec la clé du domaine. Elle porte `PASSED`, `SLSA_BUILD_LEVEL_3` et `POC_REPLAY_BIT_IDENTIQUE`, la politique au commit `309644f4…` et les sha256 du code du domaine. Elle est poussée par le compte `poc-replay` dans un dépôt séparé (`builds/vsa/sample-app`), où elle est relue et vérifiée. Les clés croisées sont refusées (N3), et la porte de la 08 rend le même verdict avant et après le push. Les contre-épreuves échouent comme prévu : une fermeture altérée est refusée par Go (N1), et une source altérée donne une autre image, qui ne diffère que d'un octet du binaire (N2). Aucune note modifiée.

> **Décision du propriétaire (05/11/2026) : RKE2 à la place de k3s, dans le PoC** (« A la place de k3s ce sera un rke2 plutot », puis « PoC maintenant »). Durci avec `profile: cis`, audit activé ; Cilium reste le CNI, avec `kubeProxyReplacement=true` ; anti-usurpation et test 6 à remesurer. Le point 1 ci-dessus reste écrit tel quel, mais il est **remplacé pour le PoC** dès que la [brique 08b](../../poc/bricks/08b-rke2/README.md) aura passé son seuil. **Rien n'est installé à cette date** : k3s reste en service, et les mesures de cet ADR ont été faites sous k3s. Au doc 04, RKE2 est « À surveiller » (Scorecard 5,9, images sans signature trouvée). Constats à sec : le contrôleur Helm de RKE2 ne se désactive pas, et RKE2 ne fournit pas de provisionneur de volumes.

> **Additif du 05/11/2026** : exigence du propriétaire de durcir le cluster au maximum (PSA, Kyverno, rôles, politiques Cilium, audit), préparée à sec dans la [brique 08c](../../poc/bricks/08c-durcissement/README.md). Rien n'est appliqué, et aucune note n'est modifiée. Le pare-feu d'hôte de Cilium y couvrirait pour la première fois Zot et Forgejo, processus de l'hôte hors de portée des NetworkPolicy.

> **Additif du 05/11/2026, 20:50 UTC** : les relevés de la [brique 08d](../../poc/bricks/08d-cert-manager/README.md) remettent en cause l'intérêt de cert-manager dans le PoC (D6 de la 08b), sans rien changer à cette décision : un seul consommateur direct, Hubble, dont le port n'a pas de client, et deux comptes de plus sur tous les Secrets du cluster. Décision D7 soumise au propriétaire.

> **Additif du 05/11/2026, 21:39 UTC** : relevé à sec pour S1 dans la [brique 08c](../../poc/bricks/08c-durcissement/README.md), sans décision et sans note. `bearer.oidc` existe dans Zot v2.1.22, mais la règle `zone-build` interdit les jetons dans `builds`, et l'émetteur du cluster est injoignable depuis l'hôte de Zot. Proposition soumise au propriétaire : `zot-chains` injecté, `forgejo-webhook` copié, `zot-images` et `zot-fermetures` copiés sauf assouplissement de `zone-build`.

> **Additif du 05/11/2026, 21:56 UTC** : S1 tranchée par le propriétaire (« Oui, valide S1 »), sans External Secrets. `zone-build` reste telle quelle, `zot-chains` est injecté par le motif de l'horodatage, `zot-images`, `zot-fermetures` et `forgejo-webhook` restent des Secrets copiés depuis OpenBao, l'OIDC de Zot est reporté. Aucune note ne change. Jalon préparé à sec dans la [brique 08c](../../poc/bricks/08c-durcissement/README.md), rien appliqué. OpenBao ne devient pas l'origine des valeurs : les mots de passe restent sur l'hôte, car `stockage.sh` tourne avant lui.

> **Additif du 05/11/2026, 22:21 UTC** : protocoles des briques [05](../../poc/bricks/05-rpm-mock/README.md) et [06](../../poc/bricks/06-deb-sbuild/README.md) préparés à sec, rien installé. Ils proposent mock et sbuild en voie A, pod Kata privilégié et sans sortie, ce qui reste à mesurer ; décisions au propriétaire. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 05/11/2026, 22:37 UTC** : audit au doc 04 de podman, skopeo et des images de base, rien installé, aucun verdict « Risqué ». La plage amont d'un avis critique sur `podman run` couvre le podman de Rocky 9.7 et 9.8 ; mock n'emploie pas `podman run`, d'après son code au tag. Rien n'est mesuré sous Kata : la ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 12:14 UTC** : D1 des briques [05](../../poc/bricks/05-rpm-mock/README.md) et [06](../../poc/bricks/06-deb-sbuild/README.md) décidée en (a) par le propriétaire : mock et sbuild en pod Kata privilégié (voie A), aucun pod privilégié hors Kata. Pour la 06, (b) (Kata non privilégié) redevient à examiner si S1 le permet. Aucun jalon n'est lancé.

> **Additif du 06/11/2026, 13:10 UTC** : RKE2 v1.35.9+rke2r1 mesuré dans le PoC en profil `cis`, [bilan de la 08b](../../poc/bricks/08b-rke2/README.md) : image `3a7ca1b1`, 8 tests négatifs, test 6 et anti-usurpation sous `kubeProxyReplacement=true`, 0 compte de service lié à `cluster-admin`. Chaque étape passe, pas encore d'un seul tenant : décision non confirmée tant que le passage complet de zéro n'est pas fait.

> **Additif du 06/11/2026, 16:00 UTC** : passage de zéro sous RKE2 fait, avec un arrêt à `J8 (contrôleurs)` et une reprise, écart accepté par le propriétaire (« Reprends à J8 »). 0 KO sur le reste, [bilan de la 08b](../../poc/bricks/08b-rke2/README.md). Les journaux de la 08 portent désormais les mesures RKE2 : les liens de cet ADR vers des mesures k3s réécrites sont épinglés au commit `d357f4d`.

> **Additif du 10/11/2026, 13:30 UTC** : S1 de la [brique 06](../../poc/bricks/06-deb-sbuild/README.md) mesuré sous RKE2 ([résultats](../../poc/bricks/06-deb-sbuild/resultats/s1-predictions.md)). **D1 (a) est confirmé** : `sbuild --chroot-mode=unshare` construit sample-app dans un pod Kata privilégié, sous l'UID 1000, et le deb est identique à celui d'OBS. Sous Kata privilégié, **le bit setuid de `newuidmap` agit** : `/` est en virtio-fs sans `nosuid`. Les capacités de fichier, elles, n'y étaient pas visibles (J7 de la 08). **D1 (b) est écarté** : en pod Kata non privilégié avec `allowPrivilegeEscalation`, `newuidmap` échoue (EPERM sur `uid_map`), cause non diagnostiquée. La ligne d'isolation de cet ADR n'est pas modifiée. Constat sans décision : un pod de `builds` sans label a joint `snapshot.debian.org` en http.

> **Additif du 10/11/2026, 13:40 UTC** : à la suite du constat P3 de la brique 06, l'option (a) est préparée à sec dans la [brique 08c](../../poc/bricks/08c-durcissement/resultats/sortie-predictions.md), NON APPLIQUÉE : refus pur des adresses publiques pour les pods de `builds`, sauf `prefetch-gomod`. Elle ne ferme ni l'API de RKE2 (ouverte aux pods par `hote-confiance`), ni OpenBao, ni sc-stockage, ni le DNS. L'option (b), un vrai refus par défaut avec une autorisation par tâche, est décrite. Le choix revient au propriétaire. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 13:49 UTC** : décision du propriétaire, « (a), avec (ii) ». Le refus d'Internet devient une propriété de l'espace `builds`, et plus seulement de la construction. Le test 6 est adapté en conséquence. Rien n'est encore appliqué. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 14:04 UTC** : `builds-sans-internet` appliquée à 13:55 UTC ([résultats](../../poc/bricks/08c-durcissement/resultats/sortie-predictions.md)). Les pods de `builds` sans label ne joignent plus Internet, et la construction de bout en bout est inchangée (`3a7ca1b1`). Le test 6 sous la règle reste à rejouer, car le premier passage a échoué par défaut d'invocation. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 14:07 UTC** : le test 6 passe sous `builds-sans-internet`. La construction sous Kata est refusée partout ; vers l'adresse externe, le motif est le refus explicite (`POLICY_DENY`). L'option (a) est en service ; son intégration au rejeu de zéro reste à décider. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 14:24 UTC** : sortie dédiée de la brique 06 préparée à sec ([prédictions](../../poc/bricks/08c-durcissement/resultats/sortie-deb-predictions.md)), non appliquée. Seuls les pods au label `tekton.dev/task=prefetch-deb` sortiraient, vers le DNS et vers les adresses publiques en 80. Ce label est exclu de `builds-sans-internet`. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 14:28 UTC** : la règle de refus et la sortie dédiée doivent être posées ensemble, sinon le label exclu n'aurait aucune règle. Un invariant le vérifie désormais (E0 bis tenue, hors réseau). La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 14:35 UTC** : `prefetch-deb-sortie` est en service. Un pod de `builds` au label `prefetch-deb` joint l'instantané Debian en 80, et rien d'autre parmi les destinations testées. Les autres pods de `builds` sont inchangés. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 14:41 UTC** : l'étape `racine` de la brique 06 repasse en pod Kata privilégié au label `prefetch-deb`. Ses archives sont identiques à celles de S1. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 10/11/2026, 15:58 UTC** : l'étape `racine` de S2 de la brique 06 tient dans le même cadre : pod Kata privilégié, root, au label `prefetch-deb` (15:53:52 à 15:57:40 UTC). Il construit deux fois le chroot de sbuild, sans dépendances, et télécharge la fermeture du `.buildinfo`. La ligne d'isolation de cet ADR n'est pas modifiée.

> **Additif du 09/11/2026, 13:11 UTC** : [brique 08c](../../poc/bricks/08c-durcissement/README.md) close par décision du propriétaire, documentation seulement. Aucune note ne change. Seuil tenu sur les 8 tests, la porte et les contrôles 6 et 7 sous RKE2 durci H1 à H5 ; ports d'hôte tenus sur les ports essayés seulement, sans balayage. Non couverts écrits dans le README de la brique, dont la jonction d'un nœud et H6 (WireGuard), retirée après mesure.

> **Additif du 01/12/2026, 21:51 UTC** : [brique 08b](../../poc/bricks/08b-rke2/README.md) close par décision du propriétaire (« Clore la 08b », verbatim, sur la question « Clôt-on la 08b avec cet écart ? »). Seuil atteint avec un écart accepté : aucun rejeu de zéro d'un seul tenant sous RKE2 (06/11, S5b du 11 au 13/11, 23/11, 01/12, tous allés au bout après des reprises ou plusieurs passages). Aucune note ne change : RKE2 `v1.35.9+rke2r1` en profil `cis` reste la distribution du PoC.

## Conséquences

- La brique 08 ne démarre qu'une fois l'infrastructure fixée. L'administrateur du replay doit être nommé **avant la brique 10** : la brique 08 ne touche ni au domaine de replay ni à la clé de VSA (verrou levé par le propriétaire le 29/10/2026).
- Un test négatif vérifie qu'**aucun pod privilégié ne tourne sur l'hôte** (Kyverno + brique 05). **Mesuré en brique 08 (J8, test 4, [journal](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/preuves-test4.log))**, avec des pods créés pour de vrai dans `builds` au nom du contrôleur de Tekton :
  - un pod runc privilégié est refusé par Pod Security avant Kyverno. Kyverno n'est pas consulté, donc aucun événement : la trace est la réponse et l'audit de l'API ;
  - les pods Kata, exemptés de Pod Security, ont Kyverno (`pods-isolation`) pour seule barrière contre `hostPath` et `hostNetwork`. Ces deux pods sont refusés, avec un événement chacun.
- Le modèle CPU et le mode d'isolation sont inscrits dans la provenance (`internalParameters`). Mesuré en brique 08 (J6) : Chains v0.29.9 ne les y inscrit que depuis des labels ou annotations du PipelineRun, déclarations qu'il ne vérifie pas. **Option (c) retenue par le propriétaire le 30/10/2026** : rien dans `internalParameters`, et la porte juge `runtimeClassName` sur le TaskRun signé. **Mesuré en brique 08 (J8, [journal](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/preuves-reglec.log))** : la règle `porte.construction_kata` refuse une provenance dont le TaskRun de `construire-image` n'a pas `runtimeClassName: kata` dans sa spec signée, même si les `taskRunSpecs` déclarés disent `kata` (témoins signés par une clé jetable) ; l'image réelle passe cette règle. Un `runtimeClassName` posé par un `default-pod-template` ou une mutation serait refusé (échec fermé). La règle lit la spec du TaskRun, pas le pod : l'exécution sous Kata reste garantie par l'admission (Pod Security refuse un pod runc privilégié). `hermetic` et `cpuModel` restent sans preuve dans la provenance ([doc 02 §3](../02-architecture.md)).
- **Services de stockage hors des pods** (brique 08, J2, choix du propriétaire du 29/10/2026) : Forgejo et Zot tournent en services systemd durcis sur le nœud de stockage, à partir des binaires vérifiés de `mise.toml` (GPG pour Forgejo, sha256 pour Zot). Les images Forgejo et Zot ne sont pas signées. TLS par une CA du PoC à contraintes de nom, déclarée à containerd ([résultats](../../poc/bricks/08-trust-plane/README.md#jalon-j2--stockage-29102026)).
- **Fenêtre de démarrage des NetworkPolicy de sortie** (brique 08, J6, mesuré sur kube-router embarqué dans k3s v1.35.9 : [sonde](../../poc/bricks/08-trust-plane/resultats/politique-rattrapage-sonde-fenetre.log)) : une sortie interdite passe pendant la première seconde d'un conteneur, avant que la règle ne soit posée. L'« egress = 0 » de la zone build ne peut donc pas reposer sur une NetworkPolicy seule : entrée à mesurer en J7, avec Kata (réseau de la VM invitée) ou un filtrage posé avant le lancement du conteneur. **Mesuré en J7** : Kata ne ferme pas la fenêtre (voir « Réseau des pods Kata »).
- **Pod Security et builds privilégiés sous Kata** (brique 08, J6, [résultats](../../poc/bricks/08-trust-plane/README.md#jalon-j6--politique-29-et-30102026)) : les pods de build actuels respectent `restricted`, et l'espace `builds` est en `enforce: restricted` (décision du propriétaire du 30/10/2026). Dès le niveau `baseline`, Pod Security refuse un conteneur privilégié et un profil seccomp `Unconfined` ; un build Kata privilégié (`privileged_without_host_devices`) y serait donc refusé sous `enforce`. Voie retenue par le propriétaire : exemption des pods Kata par RuntimeClass dans la configuration de Pod Security du server k3s, en J7, sur accord séparé au moment de modifier k3s. Correction (J7, 30/10/2026) : k3s v1.35.9 n'a pas d'option `--pod-security-admission-config-file`, qui est une option de RKE2 ; la configuration passe par `kube-apiserver-arg: admission-control-config-file=…` (aide de `k3s server`, arguments de kube-apiserver relus dans le journal de k3s). **Exemption posée le 30/10/2026 (accord du propriétaire)** ([journal](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/kata-exemption.log)) : fichier d'admission sur `sc-confiance`, passé par un fichier d'appoint de `config.yaml.d` ; redémarrage du server sans arrêt de conteneur (`KillMode=process`) ; pod Kata privilégié admis dans `builds`, pod runc privilégié toujours refusé ; Kyverno reste la garde des pods Kata (`hostPath` et zone de confiance refusés). Un pod exempté reste soumis à la règle Kyverno `pods-isolation` (ni `hostNetwork`, `hostPID`, `hostIPC`, ni `hostPath`).
- **Installation de Kata** (brique 08, J7, [vérification](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/kata-verifier.log), [essais](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/kata-essais.log)) : l'image `kata-deploy` 4.3.1 n'est pas vérifiable (ses jobs de publication n'ont pas `id-token` : ni signature, ni attestation) ; l'archive `kata-static` l'est, par l'attestation de release GitHub. En 4.x, elle ne contient plus que le shim Rust (`qemu-runtime-rs` par défaut). **Décision du propriétaire (30/10/2026) : installation depuis l'archive attestée**, avec les seuls fichiers lus par le shim, un manifeste sha256, un fichier d'appoint de containerd sans transmission des annotations de pod et une RuntimeClass `kata` réservée à la zone build. Mesuré : l'invité est en x86-64-v3 sans v4, sur son propre noyau (6.18.56) ; QEMU est lancé en `-cpu host,pmu=off` (relevé sur le nœud), donc le modèle de CPU de l'invité est celui du nœud, pas un choix du pod. **Seccomp absent dans l'invité** (`disable_guest_seccomp = true`, `Seccomp: 0` mesuré malgré `RuntimeDefault`) : sous Kata, la frontière est la VM, et la conformité d'un pod à `restricted` ne dit rien de son confinement seccomp dans l'invité.
- **BuildKit et Pod Security** (brique 08, J7, [image](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/buildkit-image.log), [essais](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/buildkit-essais.log), [après l'exemption](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/buildkit-exempte.log)) : en `restricted`, BuildKit rootless ne peut exécuter aucune étape `RUN`, ni sous runc (seccomp refuse le user namespace) ni sous Kata (avec un seul UID, sans `newuidmap`, le montage de `devpts` en `gid=5` échoue). L'exemption Pod Security de la RuntimeClass `kata`, posée le 30/10/2026, est nécessaire mais ne suffit pas au mode rootless : sous Kata, `newuidmap` échoue même dans un pod privilégié, car virtiofsd est lancé sans `--xattr` (`disable_guest_selinux = true`) et les capacités de fichier ne sont pas visibles dans l'invité (mesuré : attribut étendu refusé sur la racine `virtiofs`, accepté sur un tmpfs). Une première attribution de cet échec à `no_new_privs` a été démentie. BuildKit en root dans un pod Kata privilégié construit, avec le bac à sable des processus (la VM est la frontière) ; garder le rootless exigerait `--xattr` dans la configuration de Kata. **Voie D**, mesurée à la demande du propriétaire ([compilation](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/voie-d-compiler.log), [assemblage](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/voie-d-assembler.log)) : sans conteneur imbriqué, la compilation tourne dans le conteneur du pod Kata, au contexte de `restricted` (sans exemption), le réseau coupé par `unshare -U -r -n` créé sans privilège, et donne le même binaire que BuildKit ; l'image s'assemble sans rien exécuter (tar GNU, crane), reproductible, mais d'un digest différent de celui de BuildKit (en-tête tar, `created`, compression). Elle dépend de Kata (sous runc, `unshare` est refusé), ne couvre que Go et les images sans `RUN` de paquets, et ne retire pas le privilège de la plateforme (mock). **Voie A sur sample-app** ([journal](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/buildkit-sample_app.log)) : BuildKit v0.34.1 en root dans un pod Kata privilégié redonne `3a7ca1b1`, le digest de la brique 04 (0.25.2), à condition de placer son état sur un tmpfs de l'invité (sur virtio-fs sans `--xattr`, le `COPY --from` échoue) ; 1,7 Go de tmpfs après deux constructions. **Décision du propriétaire (30/10/2026) : voie A**, BuildKit en root dans un pod Kata privilégié, état sur tmpfs de l'invité ; l'exemption reste en place, la voie D reste archivée comme alternative sans privilège pour les images Go. Les limites du pod fixent la taille de la VM (mesuré : 2 CPU et 3 Gi donnent `-smp 3` et `-m 3104M`).
- **Volumes en lecture seule sous Kata** (brique 03, F3, 03/11/2026, [journal](../../poc/bricks/03-deps-closure/resultats/f3-lecture_seule.log)) :
  - un volume `readOnly` (sous-dossier d'un PVC local-path) est monté `virtiofs ro` dans l'invité Kata 4.3.1, et l'écriture
    y est refusée ;
  - mais un conteneur privilégié en root le remonte en lecture-écriture (`mount -o remount,rw`), et son écriture atteint le
    PVC, relue depuis un autre pod. La lecture seule n'est pas appliquée côté hôte.
  - Pour l'étape de construction (BuildKit en root, pod privilégié, voie A), un `readOnly` protège donc des erreurs, pas d'une
    étape malveillante.
  - L'intégrité des entrées reste portée par leurs empreintes (`go.sum`, digests OCI) et par la porte (D6 de la brique 03).
  - Comportement non trouvé dans les issues de kata-containers (recherche du 03/11/2026 sur « readonly remount », « read-only »,
    « readOnly virtio-fs » ; la plus proche, #7268, traite d'une erreur de montage répété). Aucun signalement en amont sans
    l'accord explicite du propriétaire.
- **Construction dans un PipelineRun** (brique 08, J7, [résultats](../../poc/bricks/08-trust-plane/README.md#jalon-j7--isolation-par-kata-30102026), [construction](../../poc/bricks/08-trust-plane/resultats/construction-construire-premiere-version.log), [provenance](../../poc/bricks/08-trust-plane/resultats/construction-provenance-premiere-version.log)) :
  - **Mise en œuvre** : sample-app est construite depuis Forgejo par une pipeline signée de deux tâches signées, qui donne `3a7ca1b1`.
    - La tâche de construction s'exécute en pod Kata privilégié (BuildKit en root, état sur tmpfs de l'invité). Le `runtimeClassName` est posé par le créateur du PipelineRun (`taskRunSpecs`).
    - Sans lui, Pod Security refuse le pod.
    - **En service depuis le 01/11/2026** (brique 08, J8, bascule du gabarit, décision du propriétaire, [journal](../../poc/bricks/08-trust-plane/resultats/preuves-bascule-troisieme-passage.log), repassé au rejeu d'un seul tenant : [journal](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/preuves-bascule.log)). Le gabarit de `declencheurs` pose ce `runtimeClassName` : le webhook Forgejo et le rattrapage construisent sous Kata, avec la même spec qu'en J7 et la même image `3a7ca1b1`. La porte admet l'image sur la nouvelle provenance.
  - **Push dans une tâche runc restreinte séparée** (choix du propriétaire du 30/10/2026).
    - Son compte Zot ne peut que créer par digest dans `builds/**`, ce qui exclut tout tag, donc `.sig` et `.att`. C'est une condition CEL de Zot v2.1.22.
    - L'identifiant n'entre pas dans la VM où s'exécutent les `RUN`.
  - **Provenance signée** : elle contient `runtimeClassName: kata` et toutes les entrées (commit, fermeture, `web/dist`, image de build).
  - **Sans sortie réseau** (option 3 du contrôle de sortie, choix du propriétaire du 30/10/2026, [journal sous kube-router](../../poc/bricks/08-trust-plane/resultats/construction-construire-kube-router.log)) :
    - Une tâche runc restreinte prépare les entrées dans le workspace : sources, fermeture, `web/dist` et l'image de build en layout OCI.
    - La tâche Kata de construction n'a ni entrée ni sortie. La NetworkPolicy `construction-sans-sortie` sélectionne `tekton.dev/task`, que le contrôleur de Tekton fixe au nom de la tâche signée (mesuré : un label imposé par le créateur est écrasé).
    - Résultat : même image `3a7ca1b1`. L'ancienne version de la tâche échoue fermée.
    - Limite : depuis le root de l'invité, l'usurpation d'adresse contourne toujours la politique.
  - **Constat** : sous Kata 4.3.1, une ConfigMap partagée entre conteneurs d'un pod disparaît dès que l'un d'eux se termine. Une ConfigMap partagée entre étapes Tekton d'une tâche Kata n'est donc lisible que par la première étape (le cas d'un secret n'est pas mesuré). Les tâches de la plateforme doivent en tenir compte.
  - **Additif du 03/11/2026, 22:43 UTC** : au rejeu `complet` de la 08, ce constat **ne s'est pas reproduit**, deux fois de suite et avec le même Kata 4.3.1 : la CA reste lisible après la sortie du premier conteneur. Cause non trouvée. `constat_cm` consigne désormais un ÉCART au lieu d'arrêter. Le contournement (la CA recopiée par la première étape de `construire-image`) reste en place.
- **Réseau des pods Kata** (brique 08, J7, [journal sous kube-router](../../poc/bricks/08-trust-plane/resultats/kata-reseau-kube-router.log)) :
  - **Ce qui tient** : la NetworkPolicy de kube-router s'applique aux pods Kata, car la sortie de l'invité est filtrée sur la veth du pod, côté nœud. Une fois la règle posée, seule la sortie permise passe, et les refus figurent dans NFLOG avec l'IP du pod (deux lignes par SYN).
  - **Fenêtre de démarrage** : Kata ne la ferme pas. Zot (interdit) est joignable jusqu'à 540 à 570 ms après le lancement du conteneur dans les 12 essais, contre 0 à 10 ms sous runc dans 11 essais sur 12 (500 ms une fois).
  - **Constat majeur** : un pod Kata privilégié (`NET_ADMIN` dans l'invité, posture de la voie A) contourne la politique en ajoutant une adresse inutilisée du sous-réseau des pods.
    - kube-router ne rattache la sortie d'un pod à sa politique que par son IP source.
    - Résultat : échange de données avec Zot ; SSH, API et kubelet joignables ; aucune trace dans NFLOG ni dans les règles.
    - Sans `NET_ADMIN` (pods restreints, runc et Kata), l'usurpation est refusée.
  - **Sous Cilium 1.20.4** (option 1b, mesurée sur accord du propriétaire le 30/10/2026, cluster recréé et J1 à J7 rejoués, [journal](../../poc/bricks/08-trust-plane/resultats/kata-reseau-cilium-avant-redemarrage.log)) :
    - **Fenêtre** : aucune, sous runc comme sous Kata. Le CNI attend la première régénération de l'endpoint, d'après le code.
    - **Usurpation** : refusée, motif `INVALID_SOURCE_IP` dans Hubble, aucune réponse. C'est vrai pour une adresse inutilisée du nœud, pour l'IP d'un autre pod du nœud, pour une adresse d'un autre nœud et pour une adresse externe, cette dernière n'apparaissant pas sur l'interface du nœud.
    - **Traces** : chaque refus est tracé par Hubble, avec son motif et sans plafond.
    - **Après un redémarrage des trois VM** : mesure rejouée sur des pods créés après le redémarrage, mêmes constats ; le réglage bêta est relu par les trois agents ([journal](../../poc/bricks/08-trust-plane/resultats/redemarrage-vm.log)). Ni la fenêtre des pods qui repartent avec le nœud, ni la tenue dans la durée ne sont mesurées.
      Additif du 07/11/2026, 11:38 UTC (brique 08c, aucune décision ne change) : redémarrage des trois VM rejoué sous RKE2 durci H1 à H5, Cilium 1.20.4 sans WireGuard, mêmes constats : aucune fenêtre en 3 essais runc et Kata, usurpations refusées en `INVALID_SOURCE_IP`, pod témoin Kata relancé ([additif](../../poc/bricks/08c-durcissement/README.md#additif-du-07112026-1134-utc--redémarrage-des-trois-vm-sous-h1-à-h5-v1-à-v5-tenues)). Le journal cité ci-dessus est réécrit par ce passage ; celui du 30/10 est archivé dans [`redemarrage-vm-avant-redemarrage-h5.log`](../../poc/bricks/08-trust-plane/resultats/redemarrage-vm-avant-redemarrage-h5.log).
      Additif du 07/11/2026, 14:07 UTC (brique 08c, aucune décision ne change) : test 6 rejoué sous H1 à H5, sous Kata : `construire-image` est refusée sur ses 7 destinations, en `POLICY_DENIED EGRESS`, et l'usurpation en `INVALID_SOURCE_IP`, sans paquet sur `enp1s0` ; la contre-épreuve est conforme ([additif](../../poc/bricks/08c-durcissement/README.md#additif-du-07112026-1407-utc--test-6-et-intercepteurs-passés-sous-h1-à-h5-n1-à-n7-et-i1-à-i6-tenues--noyau-des-hôtes-mis-à-jour-par-unattended-upgrades)). Constat : le noyau des hôtes est en 6.12.115 depuis le redémarrage du 07/11, installé par `unattended-upgrades` sans décision. Le noyau de l'invité Kata reste en 6.18.56.
    - **Écarts au plan** : `policyCIDRMatchMode: nodes`, réglage bêta, est nécessaire parce que Zot et Forgejo tournent sur un nœud ; un refus étant une perte de paquet, les clients attendent leur délai ; le L7 est coupé.
  - **Conséquence** : sous kube-router, le contrôle de sortie de la zone build ne peut pas reposer sur cette NetworkPolicy dès que du code est root dans l'invité. De plus, une NetworkPolicy porte sur un pod et non sur une étape. La conception du test 6 est une décision du propriétaire avant J8.

## Questions ouvertes (propriétaire)

- [x] Infrastructure disponible : **bare metal** (laptop, KVM, virtualisation imbriquée active), vérifié le 29/10/2026.
- [x] Dimensionnement et topologie sur le laptop : **validés le 29/10/2026** (kind pour A1, trois VM libvirt + k3s pour 08 ; [`poc/infra`](../../poc/infra/README.md)).
- [x] Nom de l'administrateur du domaine de replay (avant la brique 10) : **le propriétaire**, par écart documenté (décision du 03/11/2026, brique 10, D1 b). La séparation est technique seulement : VM, clé SSH, clé de VSA et compte Zot propres. La séparation organisationnelle visée par docs/01 n'est pas démontrée dans le PoC, et la VSA le dit (`verifier.id`).
  - *Additif du 10/11/2026, 12:07 UTC* : décision du propriétaire, « 5 a à terme en prod mais b pour le moment pour le poc ». L'écart D1 (b) vaut pour le PoC ; en production, un autre administrateur nommé (D1 (a)) est un prérequis.
- [x] Hébergement du domaine de replay : **quatrième VM libvirt `sc-replay` sur le laptop** (4 vCPU, 6 Gi, 20 Go ; décision du 03/11/2026, brique 10, D2 a et D3). Même hyperviseur : le root de l'hôte peut lire son disque, clé de VSA comprise (écart consigné).
- [ ] Cluster final (note du propriétaire du 30/10/2026, à traiter lors de sa mise en place, pas dans le PoC) : Kubernetes sécurisé (durcissement RKE2, audit), journalisation, métriques et alertes, et mTLS entre services par un service mesh (Linkerd, Istio, ou Cilium : retenu pour le PoC, à confirmer pour le cluster final). Candidats à évaluer au doc 04 ([doc 02 §8](../02-architecture.md)).
  - Relevé de la brique 19b, L1 (02/11/2026, [`l1-releve.log`](../../poc/bricks/19b-journalisation/resultats/l1-releve.log)), à reprendre pour le cluster final ; aucune note modifiée :
    - l'audit de l'API (k3s), d'OpenBao et de Zot existe déjà dans le PoC (posé par la 08) ;
    - **le journal d'audit d'OpenBao, fichier sur le volume persistant, n'a pas de rotation**, et OpenBao refuse toute requête s'il ne peut plus écrire dans son seul device d'audit : un disque plein arrêterait les signatures (D15 a : second device vers la sortie standard, préparé en L3) ;
    - la politique d'audit de l'API ne journalise pas les lectures (`get`, `list`, `watch`), sauf celles de Secrets par Tekton, Chains et les résolveurs (D14 a : limite gardée dans le PoC) ;
    - Grafana OSS n'a pas de journal d'audit des actions de ses utilisateurs : seules les requêtes HTTP sont tracées (`router_logging`).
    - L3 de la 19b (02/11/2026, [README](../../poc/bricks/19b-journalisation/README.md)) : les nœuds n'écrivent leurs journaux que vers un relais en écriture seule, avec une autorité de certification par nœud et une étiquette de nœud imposée (D17). Un nœud de build compromis ne peut ni lire les journaux de la plateforme, ni se faire passer pour un autre nœud. L'audit d'OpenBao part aussi sur la sortie standard (D15 a), et le prochain `openbao.sh deployer` recréera le pod, donc le scellera. Aucune note modifiée.
- [x] Contrôle de sortie de la zone build (brique 08, J7, avant J8 et le test 6). **Décidé par le propriétaire le 30/10/2026** : voie A, avec construction sans sortie (option 3) et anti-usurpation côté nœud par Cilium, gardé après sa mesure (option 1b) ; voie D non retenue. Une NetworkPolicy de kube-router est contournée par usurpation d'adresse depuis le root de l'invité, et ne porte que sur un pod entier. Trois options sont soumises ([détail](../../poc/bricks/08-trust-plane/README.md#jalon-j7--isolation-par-kata-30102026), « Contrôle de sortie de la zone build ») :
  - voie A avec anti-usurpation côté nœud, par l'un de ces trois moyens :
    - kube-router amont v2.10.0 ou plus, en seul contrôleur de politiques avec `--netpol-default-deny`. k3s embarque la v2.6.3, et flannel serait conservé ;
    - un contrôleur réseau qui vérifie l'adresse source (Cilium ou Calico, avec réinstallation du réseau de k3s) ;
    - une règle maison.

    Évaluation au doc 04 du 30/10/2026 : Cilium et kube-router amont sont « À surveiller ». Il manque à Cilium toute provenance pour ses images, et son Scorecard est au seuil (6,0). kube-router a un bus factor de 2 et, lui non plus, aucune provenance pour son image : seuls ses binaires en ont une. Les signatures de leurs images sont vérifiées. Calico n'est pas évalué ;
  - voie D pour les images Go, qui ne règle rien pour mock et sbuild ;
  - dans les deux cas, une tâche de construction sans sortie. **Retenue par le propriétaire (30/10/2026) et faite** : voir « Construction dans un PipelineRun ». Cilium et kube-router amont ont été évalués au doc 04 le 30/10/2026 : « À surveiller » tous deux, plans de sortie au §6. Cilium a été mesuré (option 1b) : aucune fenêtre, et l'usurpation est refusée, y compris après un redémarrage des VM. **Décision du propriétaire (30/10/2026) : Cilium gardé**, avec un réglage bêta et sans L7 ; `RESEAU=cilium` par défaut, flannel reste le retour arrière.
  - Constat consigné au rejeu d'un seul tenant (01/11/2026, [README de la brique 08](../../poc/bricks/08-trust-plane/README.md), « Mesure de Cilium », limites) : installé par un HelmChart de k3s, Cilium laisse un compte `kube-system:helm-cilium` lié à `cluster-admin` (job d'installation sur `sc-confiance`). Mesuré le 01/11/2026 ([`preuves-helm_cilium-helmchart.log`](../../poc/bricks/08-trust-plane/resultats/preuves-helm_cilium-helmchart.log)), après lecture du code (rôle littéral dans k3s v1.35.9, non réglable) : un pod de `kube-system` portant ce compte est admis au nom des 9 comptes qui peuvent y créer des pods, dont les contrôleurs de Tekton et de Chains (droits des `release.yaml` amont) ; liaison retirée toujours absente 60 s après une annotation du HelmChart, job inchangé ; d'après le code, non essayé, le job d'installation la recrée à chaque passage. **Décision du propriétaire du 01/11/2026 : option (b)**, installer Cilium sans le contrôleur Helm de k3s (`disable-helm-controller`, Helm v4.3.1 depuis l'hôte) ; rejeu complet du même jour ([`rejeu-option-b.log`](../../poc/bricks/08-trust-plane/resultats/rejeu-option-b.log), 3 574 s, aucun KO) : aucun compte de service lié à `cluster-admin`, pod portant `helm-cilium` refusé (compte introuvable). Reste : les contrôleurs de Tekton et de Chains peuvent créer des pods dans `kube-system` (droits des `release.yaml` amont) et y porter `clusterrole-aggregation-controller`, qui peut élargir sa propre ClusterRole : leur chemin vers `cluster-admin` restait ouvert. **Fermé par une règle d'admission native** (décision du propriétaire du 01/11/2026 : ValidatingAdmissionPolicy `tekton-controleurs-builds`, pods, StatefulSets et PVC de ces deux contrôleurs refusés hors de `builds` ; Kyverno écarté car il exclut `kube-system`) : rejeu complet de J1 à J8 sans KO, essais réels refusés au nom des deux contrôleurs, témoins admis ([`preuves-controleurs.log`](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/preuves-controleurs.log)). Leur lecture des Secrets est bornée à `builds` depuis le 02/11/2026 (décision du propriétaire du 01/11/2026 : liaisons de tout le cluster retirées, RoleBindings dans `builds` ; la règle reste une seconde barrière, mesurée), second rejeu de J1 à J8 sans KO de mesure ([`rejeu-bornage.log`](../../poc/bricks/08-trust-plane/resultats/rejeu-bornage.log)) ; lisent encore les Secrets de tout le cluster quatre contrôleurs de Kubernetes et de Cilium et les intercepteurs de Triggers (informer de tout le cluster, mesuré : [`preuves-intercepteurs.log`](../../poc/bricks/08-trust-plane/resultats/preuves-intercepteurs.log)) ; les résolveurs de Tekton sont bornés à `builds` depuis le 02/11/2026 ([`preuves-resolveurs.log`](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/preuves-resolveurs.log), mesuré sur le cluster de J8, puis rejoué sur une installation neuve : rejeu `resolveurs` sans KO hors de `reserve_c`, non rejouable, audit des lectures des résolveurs toutes dans `builds`, [`rejeu-resolveurs.log`](../../poc/bricks/08-trust-plane/resultats/rejeu-resolveurs.log) ; puis rejeu `enchainement` d'un seul tenant, `reserve_c` retirée du rejeu, 871 OK et aucun KO ([`rejeu-enchainement.log`](../../poc/bricks/08-trust-plane/resultats/rejeu-enchainement.log))). Le choix de Cilium n'est pas remis en cause.
  - Constat sous RKE2 (06/11/2026, [README de la brique 08c](../../poc/bricks/08c-durcissement/README.md), rôles de H5) : une sortie de Kata jusqu'à root sur `sc-build` donne le certificat de `system:rke2-controller`, qui peut demander le jeton de n'importe quel compte de service. La frontière de Kata reste la barrière principale de la zone build ; ce relevé dit ce qu'elle protège. Non exercé. Règle native préparée, non appliquée à cette date.
  - Additif du 06/11/2026, 20:38 UTC : règle appliquée à 20:36 UTC sur accord du propriétaire, le jeton est désormais refusé à l'admission. Le constat de sortie de Kata reste valable pour les autres identifiants du nœud, non balayés sous cet angle.
- [x] Test 6 sous Cilium (brique 08, J8). **Conception validée par le propriétaire le 30/10/2026** (plan de J8) :
  - une variante signée de `construire-image`, pour le seul test, tente la sortie depuis l'étape de construction ;
  - un témoin par destination ;
  - les flux de Hubble sont capturés pendant le test, et le compte se fait par tentative.

  **Mesuré le 31/10/2026** ([`preuves-test6.log`](https://github.com/gigi206/supply-chain/blob/d357f4de836a2cb3f54f97dfeadce570209771ed/poc/bricks/08-trust-plane/resultats/preuves-test6.log), deuxième passage). Le pod de la tâche de vérification porte `tekton.dev/task=construire-image` et tourne sous Kata, privilégié, root dans l'invité. Résultats :
  - Zot, Forgejo, l'API (par le nœud et par le service) et une adresse externe sont injoignables. Chaque tentative laisse des flux `POLICY_DENIED`, `EGRESS` dans Hubble de `sc-build`.
  - Avec une adresse source usurpée, Zot et Forgejo sont injoignables, motif `INVALID_SOURCE_IP`.
  - Aucun paquet n'apparaît sur `enp1s0`.
  - Contre-épreuve : la même tâche, renommée, joint Zot, Forgejo et l'API, et sa sortie vers l'adresse externe se voit sur `enp1s0`. L'usurpation y reste refusée, donc la vérification d'adresse source de Cilium tient seule, sans la politique.
  - Le premier passage, archivé, attendait l'adresse du service dans Hubble. J7 l'avait pourtant déjà mesurée traduite avant la politique.
  - **Limite** : la politique ne ferme la sortie qu'aux pods des tâches nommées `construire-image`. Toute autre tâche signée par la clé des tâches garde sa sortie (mesuré par la contre-épreuve) ; seule la porte la refuse ensuite, hors de la liste revue. La vérification d'adresse source vaut pour tous les pods.

**Additif du 10/11/2026, 18:07 UTC : transfert par `kubectl exec` vers un pod Kata** (brique 06, S3, [sonde](../../poc/bricks/06-deb-sbuild/resultats/s3-sonde.log), [lecture](../../poc/bricks/06-deb-sbuild/resultats/s3-predictions.md)). Même nœud `sc-build`, même image, fichiers aléatoires envoyés par l'entrée standard de `kubectl exec` :
- **runc** (`restricted`) : 1, 8, 64 et 512 Mio passent ; 512 Mio en 3,6 s.
- **Kata 4.3.1** (privilégié) : jusqu'à 64 Mio, cela passe (7,2 s, environ 9 Mo/s). À 512 Mio, le pod reçoit tout le fichier, mais l'exec ne se termine pas en 120 s, en WebSocket comme en SPDY.

La cause n'est pas diagnostiquée. **Conséquence** : sous Kata, un gros fichier ne doit pas passer par l'entrée standard de `kubectl exec`. Par l'image (containerd), une couche de 349 Mo compressés a été tirée sans problème en S1. Le chemin de Tekton n'est pas concerné, car il ne passe pas par `exec`.

**Additif du 10/11/2026, 18:24 UTC : sbuild sous Kata, S3 de la brique 06 tenu** ([résultats](../../poc/bricks/06-deb-sbuild/resultats/s3-predictions.md)). Deux builds par `sbuild --chroot-mode=unshare` en pods Kata privilégiés sans label, depuis la fermeture restaurée, donnent le même deb octet pour octet, en 272 et 274 s. Dans ces pods, une connexion TCP vers une adresse publique échoue (code 124 au délai de 10 s), ce qui confirme la règle `builds-sans-internet`. Rien de nouveau sur l'isolation au-delà du transfert par `kubectl exec`, consigné plus haut.

**Additif du 10/11/2026, 18:48 UTC : transfert par `kubectl exec`, correction et diagnostic.** **Correction de lecture** : « le blocage est propre à Kata » n'est pas établi. La comparaison runc/Kata change deux choses à la fois, le runtime et la vitesse de lecture du pod (environ 150 Mo/s sous runc, 10 Mo/s sous Kata). Sous Kata, kubectl a tout envoyé bien avant que le pod ait tout lu, et des centaines de Mo restent en attente dans la chaîne. Ce cas n'a jamais été mesuré sous runc. De même, « la quantité compte, pas la durée » est trop fort : l'envoi lent ne portait que sur 32 Mio, sous les 64 Mio qui passent. **La règle d'exploitation reste vraie** : sous Kata, un gros fichier ne passe pas par l'entrée standard de `kubectl exec`.

Diagnostic ([prédictions et résultats](../../poc/bricks/06-deb-sbuild/resultats/diag-exec-predictions.md)) :
- **seuil** : entre 64 et 128 Mio par exec sous Kata ;
- **processus** : au bout de 60 s, le processus de l'exec est fini dans le pod ;
- **shim** : son journal sur sc-build montre qu'il a tout fait en 13 s. Il a transmis les 128 Mio, vu la fin du processus en code 0 et émis `TaskExit` ; containerd note « stdin closed » à la même seconde.

**Le blocage est en aval du shim**, dans la remontée de la fin de l'exec vers kubectl : containerd, kubelet ou apiserver. La cause n'est pas connue. Deux tests croisés sont préparés à sec : runc avec une lecture lente dans le pod, et Kata avec un envoi lent.

**Additif du 10/11/2026, 18:59 UTC : transfert par `kubectl exec`, Kata hors de cause.** **Étape `croise`** (18:54:38 à 18:58:13 UTC, code 0) :
- **(a) runc, lecture lente dans le pod** : code 124 au délai de 150 s, alors que les 134 217 728 octets sont reçus et que le sha256 est conforme. **Le blocage se reproduit hors de Kata.**
- **(b) Kata, envoi lent** (environ 5 Mio/s) : **code 0 en 26,6 s**, tout reçu.

**Kata n'est pas la cause.** L'exec ne rend pas la main quand une grande quantité de données d'entrée attend dans la chaîne de flux (kubectl, apiserver, kubelet, containerd) parce que le pod la lit moins vite qu'elle n'arrive. Le processus finit, et la fin de l'exec ne remonte pas. Kata n'y joue que par son débit plus faible (environ 10 Mo/s), qui crée cette attente. Le maillon exact de la chaîne n'est pas identifié. Aucun ticket Kubernetes, containerd ou Kata trouvé ne décrit ce cas.

Le choix de Kata n'est pas en cause pour ce point. La règle d'exploitation devient générale : ne pas faire passer un gros fichier par l'entrée standard de `kubectl exec` vers un pod qui le lit lentement, quel que soit le runtime.

**Additif du 10/11/2026, 19:42 UTC : transfert par `kubectl exec`, bisection.** **Bisection sur le nœud** (19:41:09 à 19:41:38 UTC, code 0 ; pod runc, 128 Mio tirés de `/dev/urandom` sur sc-build) :
- **B1** : `crictl exec`, lecture lente, **code 0 en 13,3 s** ;
- **B2** : `crictl exec`, lecture rapide, code 0 en 0,4 s ;
- **B3** : `ctr task exec`, lecture lente, code 0 en 13,4 s.

Tous les octets sont reçus dans les trois cas. **containerd, son serveur de flux CRI et le shim ne sont pas en cause** : la même lecture lente, qui bloque par `kubectl exec`, passe par `crictl exec` (crictl 1.35.0, containerd 2.2.7-k3s1). **Le maillon fautif est en amont, dans kubelet, l'apiserver ou kubectl**, et leur relais du flux. Il n'est pas encore identifié.

**Additif du 10/11/2026, 19:53 UTC : transfert par `kubectl exec`, étape amont.** **Étape amont** (19:47:37 à 19:52:40 UTC, code 0 ; pod runc, 128 Mio lus lentement dans le pod) :
- **C1** (kubectl de l'hôte, 1.35.10) : code 124 au délai de 150 s, tout reçu ;
- **C2** (kubectl de sc-confiance, 1.35.9+rke2r1, données tirées sur sc-confiance) : **code 124 au délai, tout reçu**.

**Le poste, son réseau vers les VM et sa version de kubectl sont hors de cause. Avec la bisection, le maillon est situé dans l'apiserver ou kubelet**, dans leur relais du flux d'exec, entre kubectl et le serveur de flux de containerd. Les journaux de kubelet et de kube-apiserver de la fenêtre ne disent rien de cet exec à leur verbosité actuelle. Kubelet n'a écrit qu'une ligne, sur la durée de démarrage du pod, sans rapport.

**Additif du 10/11/2026, 19:59 UTC : transfert par `kubectl exec`, exec direct sur kubelet.** **Étape kubelet** (19:58:33 à 19:58:35 UTC, code 0 du script) : **kubelet refuse les deux exec directs, `HTTP/1.1 403 Forbidden`**, en 8 et 5 ms, avant tout transfert. K2, le témoin, échoue ; K1 ne dit donc rien. Le maillon reste situé dans l'apiserver ou kubelet, sans être tranché. Le motif du refus n'a pas été lu, car le client n'affichait que la ligne de statut. Hypothèse non vérifiée : une autorisation de kubelet différente pour un exec par WebSocket (GET), alors que l'apiserver l'atteint autrement.

**Additif du 10/11/2026, 20:08 UTC : transfert par `kubectl exec`, piles de goroutines.** **Étape pile** (20:04:45 à 20:07:22 UTC, code 0 ; pod runc, 128 Mio lus lentement, exec en code 124, tout reçu) :
- **pile de kubelet disponible**, 224, 225 et 225 goroutines avant, pendant et après ;
- **pile de kube-apiserver indisponible** (`NotFound`) : son profilage est coupé. Le contrôle CIS 1.2.15 de la 08b en échec ne voulait donc pas dire profilage actif ;
- **pendant le blocage, kubelet n'a aucune goroutine de relais de flux en plus** : 11 avant, 11 pendant, 11 après, aux mêmes chaînes d'appels. Toutes piles confondues, la seule goroutine en plus est une tâche de statistiques de volumes (`volumeStatCalculator`), sans rapport.

**Lecture** : à 45 s, le processus est fini et kubelet ne relaie plus rien pour cet exec. Sa part semble achevée. Par élimination avec la bisection (containerd hors de cause) et l'étape amont (poste hors de cause), **le maillon probable est kube-apiserver**, qui garde l'exec ouvert vers kubectl. **Ce n'est pas prouvé** : la pile de l'apiserver manque, et les goroutines de kubelet pendant le transfert lui-même (avant 15 s) n'ont pas été relevées.

**Additif du 10/11/2026, 20:13 UTC : transfert par `kubectl exec`, connexions.** **Étape connexions** (20:09:24 à 20:12:01 UTC, code 0 ; pod runc, 128 Mio lus lentement, exec en code 124) :
- **aucune connexion directe entre kube-apiserver et kubelet** (sc-confiance vers sc-build:10250) : 0 avant, 0 pendant, 0 après ;
- connexions reçues sur 6443 : 44 avant, **46 pendant**, 44 après ;
- **sur l'hôte, le kubectl de l'exec garde 2 connexions établies pendant le blocage**.

**Lecture** : l'apiserver ne joint pas kubelet en direct. Sous RKE2, il passe vraisemblablement par le **tunnel de l'agent** : le sélecteur de sortie (« egress selector »), relayé par `remotedialer` entre rke2-server (port 9345 du superviseur) et rke2-agent. **Ce n'est pas vérifié** : ni la configuration du sélecteur, ni les journaux de rke2-server et rke2-agent n'ont été lus. Ce tunnel est un maillon de plus, propre à RKE2 et k3s, entre l'apiserver et kubelet. Il est **le nouveau suspect** : la pile de kubelet est vide de relais, et le relais de l'apiserver n'est pas observable.

**Additif du 10/11/2026, 20:27 UTC : transfert par `kubectl exec`, tunnel du superviseur RKE2.** **Étape tunnel** (20:24:26 à 20:27:04 UTC, code 0 ; pod runc, 128 Mio lus lentement, exec en code 124, tout reçu) :
- **sélecteur de sortie de kube-apiserver** (`/var/lib/rancher/rke2/server/etc/egress-selector-config.yaml`) : la sélection `cluster` passe par un proxy **HTTP CONNECT vers `https://127.0.0.1:9345`**, le superviseur de RKE2. Le fichier ne contient que des chemins de certificats, aucune valeur ;
- **2 connexions établies de sc-build vers 9345**, les mêmes avant, pendant et après le blocage : c'est le tunnel durable de l'agent ;
- **journaux de rke2-server et rke2-agent muets** dans la fenêtre, pour les mots cherchés.

**Lecture** : la chaîne d'un `kubectl exec` vers un pod de sc-build est kubectl, puis kube-apiserver, puis le proxy CONNECT du superviseur (rke2-server), puis le tunnel `remotedialer` jusqu'à rke2-agent, puis kubelet, puis containerd. Containerd est mis hors de cause par la bisection. Kubelet ne relaie plus rien pendant le blocage, d'après sa pile. Le poste est hors de cause par l'étape amont. **Le maillon fautif est donc kube-apiserver ou le tunnel du superviseur RKE2.** Le tunnel, propre à RKE2 et k3s, est le suspect principal, **sans preuve directe** : ni lui ni l'apiserver ne sont observables à la verbosité actuelle.

**Additif du 10/11/2026, 20:35 UTC : transfert par `kubectl exec`, cause située.** **Conclusion du diagnostic.** Un `kubectl exec` dont l'entrée attend dans la chaîne, parce que le pod lit moins vite qu'elle n'arrive, ne rend pas la main sur sc-build, bien que le processus ait fini et que tout soit reçu. Le même exec vers un pod de sc-confiance passe en 13,4 s (étape local, 20:34 UTC). Pour ce pod, d'après le code de k3s inclus dans RKE2 v1.35.9+rke2r1, le superviseur joint kubelet en direct, sans la session `remotedialer`. Kubectl, kube-apiserver et le relais `proxy.Proxy` du superviseur sont communs aux deux cas. Containerd et le shim sont hors de cause (bisection), kubelet ne relaie plus rien pendant le blocage (pile), et le poste est hors de cause (étape amont). **Le maillon fautif est le tunnel `remotedialer` entre rke2-server et rke2-agent** (remotedialer `v0.6.0-rc.1.0.20250916111157-f160aa32568d`, d'après le `go.mod` de RKE2). Kata n'y joue que par son débit plus faible, qui crée l'attente. **Limites** : c'est une preuve par différence, sur un essai par chemin. Le mécanisme exact dans `remotedialer` n'est pas identifié. Les deux nœuds diffèrent aussi par d'autres points que le tunnel, sans rôle connu dans un exec. Le choix de Kata pour l'isolation n'est pas en cause.

**Additif du 10/11/2026, 20:38 UTC, à la décision RKE2 de cet ADR.** Un `kubectl exec` qui envoie à un pod d'un nœud agent plus de données qu'il n'en lit (au-delà d'environ 64 à 128 Mio en attente) ne rend pas la main. Le maillon fautif est le chemin par le tunnel de l'agent RKE2 (`remotedialer` et `proxy.Proxy`), d'après une preuve par différence ([diagnostic](../../poc/bricks/06-deb-sbuild/resultats/diag-exec-predictions.md)). Cela ne remet pas en cause RKE2 ; c'est une contrainte d'exploitation.

**Additif du 10/11/2026, 20:41 UTC : décision du propriétaire sur le tunnel de RKE2.** « on ne veut pas du proxy avec cilium », consigné comme une interprétation : `egress-selector-mode: disabled` sur le server, pour que kube-apiserver joigne kubelet en direct. **Préparé à sec, NON APPLIQUÉ** ([prédictions](../../poc/bricks/08b-rke2/resultats/egress-selector-predictions.md)).

**Additif du 10/11/2026, 20:44 UTC : décision sur le tunnel de RKE2 appliquée** ([résultats](../../poc/bricks/08b-rke2/resultats/egress-selector-predictions.md)). **`egress-selector-mode: disabled` appliqué** (20:43:00 à 20:43:59 UTC, code 0) :
- configuration en place identique, avant la pose, à la version versionnée de `1227858` (`0d327c84…`) ; ancien sélecteur en HTTP CONNECT vers `127.0.0.1:9345` ;
- rke2-server redémarré (retour de la commande à 20:43:43 UTC) ; `/readyz` à 20:43:58 UTC ; trois nœuds Ready ;
- **argument `--egress-selector-config-file` absent** du manifeste de kube-apiserver. Le pod en cours, démarré à 20:43:18 UTC, après le début de la pose, n'a aucun argument de sélecteur.

Kube-apiserver joint désormais kubelet sans le proxy du superviseur ni le tunnel de l'agent. **Non encore mesuré** : l'exec à lecture lente vers sc-build et la connexion directe vers 10250 (E4, E5).

**Additif du 10/11/2026, 20:47 UTC : vérification après le retrait du tunnel.** **Vérification après `egress-selector-mode: disabled`** (20:45:02 à 20:47:14 UTC, code 0) :
- **`croise` (a), runc avec lecture lente de 128 Mio vers sc-build : code 0 en 13,3 s, sha256 conforme.** Avant le changement, cet exec bloquait à chaque essai : 6 sur 6 (croise, amont C1 et C2, pile, connexions, tunnel). **Le blocage a disparu**, sur un essai ;
- `croise` (b), Kata avec envoi lent : code 0 en 26,6 s, comme avant ;
- `connexions` : l'exec finit en code 0. **E5 n'est pas mesurée** : le relevé « pendant » tombe à 45 s, alors que l'exec s'est terminé vers 13 s. Aucune connexion de sc-confiance vers sc-build:10250 n'est vue aux trois relevés, ce qui ne prouve rien sur le chemin pendant l'exec.

Cela confirme, par l'effet, que le maillon fautif était sur le chemin par le proxy du superviseur et le tunnel de l'agent RKE2. **Non vérifié** : le chemin direct pendant l'exec (E5, relevé trop tardif), un gros exec sous Kata (512 Mio), et les pipelines Tekton après ce changement. Le découpage en morceaux de 64 Mio de `s3.sh` reste valable, mais n'est plus forcément nécessaire.

**Additif du 10/11/2026, 21:01 UTC : chemin direct observé, Kata à 512 Mio passe.** **Vérification complémentaire** (10/11/2026, 20:56:42 à 21:00:36 UTC, accord : « 3, les deux », code 0 à chaque commande) :
- **chemin direct observé (E5)** : pendant chacun des trois exec à lecture lente de 128 Mio vers sc-build, une connexion de sc-confiance vers sc-build:10250, vue des deux côtés, et une seule. Elle est vue à chaque relevé pendant l'exec, à l'incertitude d'horloge près (0,3 s) ; les relevés des 3 s d'avant et des 24 s d'après sont à 0 ;
- **exec à lecture lente vers sc-build : 3 sur 3** en code 0, 13,3 s chacun, sha256 conforme ;
- **Kata, 512 Mio à plein débit (sonde de S3 rejouée telle quelle) : code 0 en 54,8 s, sha256 conforme.** À 18:02 UTC, la même copie ne rendait pas la main en 120 s. runc : 512 Mio en 3,3 s.

Le blocage de S3 venait donc du chemin par le tunnel de l'agent RKE2, pas de Kata, sur un passage à 512 Mio. **Non vérifié** : les pipelines Tekton après ce changement. Le découpage en morceaux de 64 Mio reste dans `s3.sh` ; le retirer serait un changement à part.

**Additif du 10/11/2026, 21:14 UTC : pipelines Tekton revérifiées.** Le passage de bout en bout `preuves.sh construction_durcie` a tourné de 21:11:26 à 21:13:30 UTC, accord : « Oui, lance », code 0 :
- webhook Forgejo, PipelineRun de la tête de main réussi en 52 s, `construire` sous Kata sur sc-build ;
- Chains a signé (26 → 28 enveloppes), verdict de la porte `true||ok` ;
- refus du rejeu et de la livraison non signée ;
- aucune anomalie, prédictions T1 à T6 tenues.

C'est une vérification de non-régression, sur un passage. Le chemin direct vers le kubelet de sc-build reste couvert à part par E5. Les métriques ne sont pas vérifiées. Détail : [`egress-selector-predictions.md`](../../poc/bricks/08b-rke2/resultats/egress-selector-predictions.md).

**Additif du 10/11/2026, 23:39 UTC : construction privilégiée sous Kata dans une pipeline, sans réseau** (brique 06, S4a, [résultats](../../poc/bricks/06-deb-sbuild/resultats/s4a-predictions.md)). La tâche `construire-builder` lance `mmdebstrap --mode=root` dans un pod Kata privilégié et root. Une NetworkPolicy lui coupe toute entrée et toute sortie : DNS, Zot, Forgejo et adresse publique échouent par délai.
- **Entrées** : un miroir partiel en lecture seule (virtiofs), préparé par une tâche runc restreinte.
- **Mesures** : pic mémoire de l'invité d'environ 1,7 Gio sur 6, et image reproductible sur deux exécutions.
- **Conséquence pour cet ADR** : le schéma « entrées préparées en runc, construction privilégiée sous Kata sans réseau, publication en runc » de la voie image (construire-image) s'applique aussi à une construction par mmdebstrap.

**Additif du 17/11/2026, 12:13 UTC : mock dans un pod Kata privilégié et root** (brique 05, S1, étape `essais`, [résultat](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Le 17/11/2026 de 12:06:56 à 12:09:00 UTC, mock 6.9 a construit sample-app dans un pod Kata privilégié, en uid 0, avec sortie vers vault 9.7.
- **podman imbriqué** : stockage overlay sur le tmpfs `/w` de l'invité, image de bootstrap tirée de Zot et montée.
- **Isolation** : `--isolation=nspawn` échoue en 5 s (« Failed to open system bus ») ; `--isolation=simple` produit le src.rpm et le rpm (53 s et 43 s).
- **Limites** : un seul passage ; build non hermétique (dépendances lues sur vault 9.7 pendant l'essai) ; la cause de l'échec de nspawn n'est pas mesurée au-delà de son message.
- **Conséquence pour cet ADR** : la voie A (mock en pod Kata privilégié) a fonctionné pour mock sur ce passage, avec l'isolation `simple`. Le verrou et le mode hermétique restent à mesurer (étape `verrou`, puis M2).

**Additif du 17/11/2026, 12:52 UTC : verrou de mock avec une image de bootstrap « prête »** (brique 05, S1, étape `verrou`, [résultat](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Le 17/11/2026 de 12:47:47 à 12:48:49 UTC, dans le même type de pod Kata privilégié et root, avec `--isolation=simple` et `bootstrap_image_ready = True` :
- `--buildsrpm` passe en 50 s, avec le même src.rpm qu'`essais` ;
- `--calculate-build-dependencies` échoue en 6 s : le dnf de `rockylinux:9.7` brut n'a pas la commande `dnf builddep` (greffon `dnf-plugins-core`) ; aucun verrou n'est produit.
- **Conséquence pour cet ADR** : l'isolation n'est pas en cause. Le verrou et le mode hermétique demandent au moins une image de bootstrap qui contient `builddep` (nécessaire, pas suffisant : la suite du calcul n'a pas été atteinte) ; son origine reste à décider. Rien n'est mesuré sur le mode hermétique.

**Additif du 17/11/2026, 13:16 UTC : origine de l'image de bootstrap prête** (brique 05, S1, [note](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Deux décisions du propriétaire :
- « Image Rocky dérivée » : l'image prête sera `rockylinux:9.7` (`ee90dc0e…`) plus `python3-dnf-plugins-core` de vault 9.7. Elle garde la même base, la même clé (`350d275d`) et le même dépôt. AlmaLinux est écartée, faute de verdict dans docs/04.
- « Mesurer d'abord » : avant de construire, un calcul avec `bootstrap_image_ready = False` sur l'image brute. Il doit mesurer ce qu'une image dérivée ne corrigerait pas, et les paquets que mock ajoute lui-même. L'étape `verrou_brut` est préparée à sec, NON APPLIQUÉE, rien n'est lancé.
- **Conséquence pour cet ADR** : aucune pour l'instant ; l'isolation reste `simple`, celle qu'`essais` a vue construire.

**Additif du 17/11/2026, 13:41 UTC : verrou de mock sur l'image brute** (brique 05, S1, étape `verrou_brut`, [résultat](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Le 17/11/2026 de 13:34:25 à 13:36:06 UTC, dans le même type de pod Kata privilégié et root, avec `--isolation=simple` et `bootstrap_image_ready = False` :
- mock installe lui-même `builddep` dans le bootstrap, et `--calculate-build-dependencies` écrit un verrou en 26 s : 222 rpm, tous adressés dans vault 9.7. Ce verrou est inutilisable en mode hermétique, qui exige une image prête (lecture de code).
- Par rapport à `rockylinux:9.7` brut, mock ajoute six paquets et en met quatre à jour (famille dnf). Ces dix lignes sont la référence de l'image dérivée ; le choix entre les six ajouts seuls et les dix reste au propriétaire.
- **Conséquence pour cet ADR** : aucune ; l'isolation `simple` a tenu sur ce passage aussi.

**Additif du 17/11/2026, 13:53 UTC : contenu de l'image dérivée décidé** ([détail](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Décision du propriétaire « Dix lignes » : l'image de bootstrap dérivée reprend `rockylinux:9.7` plus les six paquets ajoutés par mock et les quatre mises à jour de dnf, aux versions mesurées à `verrou_brut`. Avec cette image marquée prête, mock n'installerait plus rien dans le bootstrap (lecture de code).
- **Conséquence pour cet ADR** : aucune pour l'instant ; rien n'est construit.

**Additif du 17/11/2026, 14:53 UTC : image de bootstrap dérivée construite** ([détail](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Dans un pod Kata privilégié et root, le `dnf-3` de l'image d'essai a installé en `--installroot` les dix paquets décidés dans une copie de `rockylinux:9.7` (vault 9.7, signatures vérifiées) ; l'archive, assemblée sur l'hôte sans rien exécuter, est dans Zot : `essais-05/rocky9-bootstrap@sha256:f0ccf105…`.
- **Conséquence pour cet ADR** : aucune ; l'isolation n'est pas en jeu tant que mock n'a pas tourné avec cette image.

**Additif du 17/11/2026, 15:29 UTC : verrou calculé avec l'image de bootstrap dérivée** ([détail](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Dans un pod Kata privilégié et root, isolation `simple`, mock a tiré `essais-05/rocky9-bootstrap@sha256:f0ccf105…` marquée prête, n'a rien installé dans le bootstrap (153 paquets, égaux à ceux de l'image) et a écrit un verrou de 222 rpm avec `bootstrap_image_ready=True`.
- **Conséquence pour cet ADR** : aucune ; mêmes conditions d'isolation qu'à `essais`. `--hermetic-build` (M2) reste à mesurer.

**Additif du 17/11/2026, 16:24 UTC : `--hermetic-build` mesuré, réseau présent** ([détail](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Dans un pod Kata privilégié et root, isolation `simple`, mock 6.9 a construit sample-app en mode hermétique : rpm du verrou téléchargés et vérifiés par nous (`rpm -K` 222 OK, clé de Rocky), dépôt hors ligne (seul dépôt de la configuration ; le dépôt servi n'est pas journalisé), image de bootstrap chargée depuis un dossier `dir:` copié par digest, digest affirmé tenu, aucun repli. Le rpm binaire a le même sha256 que celui d'`essais`. Le réseau du pod était ouvert : ce n'est pas une preuve d'hermétisme.
- **Conséquence pour cet ADR** : aucune ; la voie A (mock en pod Kata privilégié, isolation `simple`) suffit aussi au mécanisme du mode hermétique, réseau ouvert. Le build sans réseau reste à mesurer (M3).

**Additif du 17/11/2026, 17:55 UTC : fermeture de M2 écrite dans Zot et restaurée par digest** ([détail](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Dans le pod `s1-05-mf` (Kata, uid 0, privilégié, d'après le journal de `collecte`), sans mock, les rpm du verrou ont été retéléchargés et vérifiés (`rpm -K` 222 OK), le dépôt reconstruit, l'image de bootstrap dérivée copiée par digest en dossier `dir:` et le rpm de mock vérifié avec la seule clé d'EPEL ; la fermeture (235 fichiers) a été contrôlée sur l'hôte, puis poussée depuis l'hôte dans Zot (`deps/sample-app/mock-buildroot-lock@sha256:f235a98b…`, un fichier par couche) et restaurée par digest, conforme à la liste.
- **Conséquence pour cet ADR** : aucune ; l'écriture dans Zot et la restauration se font depuis l'hôte, sans mock. Aucun build n'a encore été fait à partir de la fermeture restaurée ; le build sans réseau reste à mesurer (M3).

**Additif du 17/11/2026, 20:23 UTC : M3 de la brique 05 tenu** ([détail](../../poc/bricks/05-rpm-mock/resultats/s1-predictions.md)). Deux `mock --hermetic-build` (mock 6.9, isolation `simple`, image de bootstrap dérivée chargée depuis un dossier `dir:`) ont tourné depuis deux restaurations par digest de la fermeture de M2. Chacun avait son pod Kata privilégié, en uid 0, au label `construire-rpm`, sélectionné par une NetworkPolicy sans règle posée pour M3. Avant mock, les quatre témoins (DNS, adresse publique, Zot, API) n'ont reçu aucune réponse. Les deux builds donnent les mêmes NEVRA et les mêmes sha256 (src.rpm `c802e60a…`, rpm `864d55f4…`).
- **Conséquence pour cet ADR** : aucune décision ne change. Le build hermétique tourne dans le pod Kata privilégié retenu, isolation `simple`, avec podman imbriqué, sans réseau de pod. La fermeture et les sources entrent par `kubectl exec`, qui reste ouvert.

**Additif du 18/11/2026, 13:05 UTC : M4b de la brique 05 tenu** ([détail](../../poc/bricks/05-rpm-mock/resultats/m4b-predictions.md)). La plateforme produit la fermeture rpm de sample-app. Deux PipelineRuns de la pipeline signée `prefetch-rpm-sample-app` ont tourné le 18/11/2026 de 11:01:19 à 11:03:53 UTC. Ils ont exécuté la tâche neuve `prefetch-rpm` et `publier-fermeture`, toutes deux tirées de leurs bundles signés de la liste revue.
- Les pods de `prefetch-rpm` ont tourné sous **runc** (`runtimeClassName` vide, relevé), sur `sc-build`. Le `podTemplate` du PipelineRun demande `runAsNonRoot` et l'uid 65532 (lecture du script).
- Les deux PipelineRuns ont publié la même fermeture, `builds/fermetures/sample-app-rpm@sha256:2a9e2ea7…` (230 fichiers). Tirée de Zot, elle est égale fichier par fichier à l'arbre mesuré dans les pods d'essai.
- Chaque PipelineRun a une provenance SLSA signée par Chains, vérifiée par clé sans journal de transparence. L'image de bootstrap y figure en `inputs/result`, déclarée par la tâche signée après contrôle de son manifeste.
- **Conséquence pour cet ADR** : aucune décision ne change. Le prefetch, ouvert au réseau, tourne sous runc sans root, comme `prefetch-deb` de la 06. Le build par mock, sans réseau, reste prévu dans le pod Kata privilégié retenu (M4c, pas encore passé).

**Additif du 18/11/2026, 18:05 UTC : M4c de la brique 05 tenu** ([détail](../../poc/bricks/05-rpm-mock/resultats/m4c-predictions.md)). La plateforme construit le rpm de sample-app depuis ses fermetures. Deux PipelineRuns de la pipeline signée `sample-app-rpm` ont tourné le 18/11/2026 de 15:39:39 à 15:44:02 UTC (début et fin lus dans leurs provenances).
- Les pods de `construire-rpm` ont tourné sous **Kata**, sur `sc-build` (`runtimeClassName` relu sur le pod, journal de `pipeline`), en uid 0 dans l'invité (journaux de `construire`). Le pas est privilégié d'après la tâche signée (lecture). Les entrées y étaient en lecture seule, les quatre témoins réseau ont échoué, `mock --hermetic-build` a rendu 0, sans repli en chroot (journal de `pipeline`).
- Le rpm publié, seul dans la couche de `builds/sample-app-rpm@sha256:07b7bd6f…`, est égal à celui de M3 à l'octet près (journal de `comparaison`).
- Chaque PipelineRun a une provenance SLSA signée par Chains, vérifiée par clé sans journal de transparence. La spec signée de `construire-rpm` y porte `runtimeClassName: kata`, celles de `preparer-rpm` et de `publier-image` n'en portent pas (journal de `provenance`).
- **Conséquence pour cet ADR** : aucune décision ne change. Le build rpm sans réseau tourne dans le pod Kata privilégié retenu, désormais par une TaskRun de la plateforme. La porte ne nomme encore aucune tâche rpm : `construction_kata` ne s'applique pas à cette provenance (« succès à vide », carte de M4), d'où aucun déclencheur avant son extension.

**Additif du 18/11/2026, 19:04 UTC : M5a de la brique 05 tenu** ([détail](../../poc/bricks/05-rpm-mock/resultats/m5-predictions.md)).
- **Mesuré** : un TaskRun isolé de `construire-rpm` signée, lancé sans `runtimeClassName`, est refusé par Pod Security (`PodAdmissionFailed`, aucun pod ; journal de `sans_kata`). Le pas privilégié ne tourne donc que sous Kata, comme `construire-deb` (N7 de la 06).
- **Mesuré** : dans un pod Kata privilégié, `mock --isolation=simple` laisse à `%build` l'interface `eth0` et la connexion à Zot (bras a de R7). Sous le label `construire-rpm`, la même connexion est refusée pendant `%build` (bras b).
- **Conséquence pour cet ADR** : l'isolation réseau du build rpm repose sur la seule NetworkPolicy du pod. Le build deb en a deux, la politique et sbuild `--chroot-mode=unshare`. Aucune décision ne change ici ; une seconde barrière pour la voie rpm reste à décider avec le propriétaire.

**Additif du 18/11/2026, 19:07 UTC : portée du constat réseau de M5a** ([détail](../../poc/bricks/05-rpm-mock/resultats/m5-predictions.md)). Le constat ci-dessus porte sur la seule configuration mesurée : mock 6.9, `--hermetic-build`, `--isolation=simple`, pod Kata privilégié. La cause est lue dans le code de mock 6.9 (lecture) : rpmbuild n'est placé dans un espace de noms réseau à part qu'avec nspawn (`condUnshareNet`), et nspawn échoue dans ce pod (étape `essais`).

**Additif du 19/11/2026, écrit à 15:24:58 UTC : brique 06 close** ([clôture](../../poc/bricks/06-deb-sbuild/README.md)), sur le choix du propriétaire « Clore maintenant ».
- **Mesuré** : dans les fichiers de la 06, tout usage privilégié est sous Kata ou n'est qu'une lecture (16 lignes classées) ; les pods `construire` tournent sous Kata en S4a, S4d et S4d3 ; hors Kata, Pod Security refuse `construire-deb` (N7) et la porte refuse la provenance (U12).
- **Conséquence pour cet ADR** : la voie A (pod Kata privilégié, D1 a) tient pour le deb jusqu'au seuil. La clause « 0 pod privilégié sur l'hôte » se lit avec cette décision : le pod est privilégié dans la VM de Kata, pas sur l'hôte.

**Additif du 20/11/2026, écrit à 09:23 UTC : M1b de la brique 05 tenu** ([carte](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md), [prédictions et résultats](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)). La plateforme construit les deux images d'outillage rpm. Quatre PipelineRuns des pipelines signées `builder-mock-rocky9` et `builder-rocky9-bootstrap` ont tourné le 20/11/2026, de 09:02:23 à 09:11:45 UTC.
- **`prefetch-racine-rpm`** tourne sous **runc** sans root (uid 65532, capacités retirées). Sa sortie est limitée au DNS, aux adresses publiques en 443 et à Zot (témoin NT2).
- **`construire-racine-rpm`** est un pas privilégié en root. Il tourne sous **Kata** (`runtimeClassName` `kata`, relevé pod par pod sur sc-build), sans aucune entrée ni sortie réseau : NetworkPolicy `construction-racine-rpm-sans-sortie` (témoin NT3), et la tâche relève elle-même ses trois témoins coupés.
- **Provenance** : chaque PipelineRun a une provenance signée par Chains. Elle porte Kata pour la seule tâche `construire` dans la spec signée.
- **Conséquence pour cet ADR** : aucune décision ne change. Comme `construire-deb` et `construire-rpm`, la seule tâche privilégiée de M1b tourne dans la VM de Kata, sans réseau.
- **Non mesuré** : le refus d'un pod `construire-racine-rpm` hors Kata, et le jugement de ces images par la porte, qui ne connaît pas encore ce nom.

**Additif du 20/11/2026, écrit à 2026-11-20T14:40:14Z UTC : R1 à R8 rejoués sur le bundle de la cascade de M1b** ([détail](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)).
- **Mesuré**, avec l'image d'outillage `70f8c412…` construite par la plateforme :
  - un TaskRun de `construire-rpm@ca03f189…` sans `runtimeClassName` est refusé par Pod Security (`PodAdmissionFailed`, aucun pod) ;
  - dans le pod Kata privilégié, `mock --isolation=simple` laisse encore `eth0` et la connexion à Zot à `%build` (bras a). Sous le label `construire-rpm`, la connexion est refusée (bras b).
- **Conséquence pour cet ADR** : aucune décision ne change. Le constat réseau de M5a vaut aussi pour l'outillage de M1b, et une seconde barrière pour la voie rpm reste à décider avec le propriétaire.

**Additif du 20/11/2026, écrit à 2026-11-20T21:07:59Z UTC : une barrière réseau sur la voie rpm** (décision du propriétaire « Ok i », dossier 5 de la 05, [dossiers](../../poc/bricks/05-rpm-mock/resultats/dossiers-decision.md)).
- Aucune seconde barrière n'est ajoutée. La NetworkPolicy `construction-rpm-sans-sortie` reste la seule coupure du réseau de `%build` dans le pod Kata. Aucune décision de cet ADR ne change.
- Réserve écrite de la 05 :
  - les témoins des tâches signées arrêteraient la construction si la politique manquait au démarrage. C'est lu, pas provoqué ;
  - aucun contrôle continu de la politique n'a été trouvé ;
  - les deux politiques vers Internet passent par le même moteur, Cilium.

**Additif du 20/11/2026 (2026-11-20T22:52:08Z UTC) : flux Hubble des pods de construction mesurés (J7 de la 19b).** Un export dynamique de Hubble, filtré sur `builds/`, est posé depuis le 20/11 à 22:46 UTC. Ce qu'il voit :
- **Pod d'essai au label `construire-rpm`** : 46 flux refusés et aucun autorisé.
- **Pod Kata** : ses flux portent l'espace de noms et le nom du pod, comme sous runc.
- **Invité Kata** : `tcp_syn_linear_timeouts=4`, d'où 7 SYN en 10 s par connexion refusée.

Mesuré sur des pods d'essai, pas sur une construction. Détail : [résultats](../../poc/bricks/19b-journalisation/resultats/j7-predictions.md).
