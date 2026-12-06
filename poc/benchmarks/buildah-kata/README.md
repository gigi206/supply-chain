# Buildah en root non privilégié sous Kata

Demande du propriétaire (06/12/2026) : « on peut mesurer buildah en root non privilégié sous Kata ».

**Question.** Un `RUN` de Containerfile s'exécute-t-il dans un pod Kata en root, **sans `privileged`** ? La brique 08 n'a mesuré que deux cas pour BuildKit : rootless (impossible sous Kata, capacités de fichier de `newuidmap` invisibles) et root privilégié (passe, `3a7ca1b1`). Le root non privilégié n'a jamais été essayé, ni pour BuildKit ni pour buildah.

**Portée.** Une mesure, pas une adoption. La voie A (BuildKit en root dans un pod Kata privilégié) reste la décision du propriétaire du 30/10/2026. Rien n'est signé, rien n'est publié, aucune tâche ni politique n'est modifiée.

## Ce qui est mesuré

- **Outil.** `podman build` de l'image du constructeur rpm en service, `builds/builders/mock-rocky9@sha256:70f8c412…` (image de la tâche signée `construire-rpm` de M1b, podman 5.8.2 de Rocky 9.8). `podman build` passe par le moteur de buildah intégré à podman ; ce n'est pas la commande `buildah` elle-même, absente de l'image. Le pod relève le nombre de mentions de `github.com/containers/buildah` dans `/usr/bin/podman` pour l'attester. Aucun téléchargement extérieur : l'image et la base viennent du Zot du PoC, par digest.
- **Base du `FROM`.** `amont/rancher/mirrored-library-busybox@sha256:ad9fa4d0…` (celle des pods de contrôle de la 17), tirée par le pod depuis Zot en lecture anonyme (200 relevé depuis l'hôte le 06/12 à 19:50Z), CA du PoC depuis la ConfigMap `ca-poc`.
- **Containerfile.** Deux `RUN` : le premier écrit un fichier et tente une connexion TCP vers Zot (`192.168.161.13:5000`) ; le second affiche les deux fichiers dans le journal de construction. Construction avec `--network=none --pull=never`.
- **Matrice dans chaque pod.** Pilote de stockage `overlay` puis `vfs`, isolation `chroot` puis `oci` : quatre constructions indépendantes (racines de stockage séparées).
- **Quatre pods**, même image, `runtimeClassName: kata`, espace `builds`, compte `build` sans jeton, `zone=build`, racine de stockage sur un `emptyDir` en mémoire :

| Pod | Contexte du conteneur |
|---|---|
| `p0-privilegie` (témoin positif) | root, `privileged: true` |
| `p1-root` | root, `privileged: false`, `allowPrivilegeEscalation: true`, aucune capacité ajoutée |
| `p2-setfcap` | comme `p1`, plus `SETFCAP` (forme de la tâche buildah de Konflux, `dc5e66f`) |
| `p3-sysadmin` | comme `p1`, plus `SYS_ADMIN` (diagnostic : situe la frontière) |

- **Variante « userns » dans `p1-root` et `p2-setfcap`.** C'est la forme de `konflux-build-cli` en root (clone local `5cc0980` du 03/12, `pkg/commands/build_linux.go`) : la commande se relance sous `unshare --map-root-user --map-auto --mount`, donc dans un nouvel espace de noms utilisateur et de montage, en restant root, avec une plage d'UID subordonnés ; l'isolation habituelle est `chroot` et le réseau est coupé par `unshare --net`, car `--network=none` « ne marche pas avec chroot » selon le commentaire de `build.go`. Ici, les correspondances sont écrites à la main par le parent (`0 0 1` puis `1 100000 65536`), car l'option `--map-auto` dépend de la version d'util-linux (relevée dans le pod). Root écrit `uid_map` directement : l'échec de `newuidmap` de la 08 ne s'applique pas. La même matrice est rejouée dans cet espace.
- **Témoin réseau** dans `p0-privilegie` : `overlay`, `chroot` et `oci` sans `--network=none` ; le fichier de connexion doit y dire « ouvert », sinon « fermé » ne prouve rien.
- **Relevés dans chaque pod.** UID, `CapEff`, `CapBnd`, `NoNewPrivs`, `Seccomp`, `uid_map`, version de podman, version du moteur buildah (`podman info`, `.Host.BuildahVersion`), version d'util-linux, résultat de chaque `pull` et de chaque construction (code, dernières lignes d'erreur).
- **Avant les pods.** Dry-run serveur des quatre pods (admission). Avant chaque pod : aucun PipelineRun actif, sinon arrêt (la session principale travaille en parallèle). Le témoin passe le premier ; s'il ne construit rien, arrêt.
- **Après.** Pods supprimés. Lignes des pods comptées dans Loki par Grafana (compte auditeur).

## Prédictions (écrites le 06/12/2026 à partir de 19:55:33Z, heure relevée par `date -u`, avant tout lancement)

- **A1.** Les quatre pods sont admis : Pod Security exempte la RuntimeClass `kata`, `pods-isolation` admet tout contexte sous Kata, l'image vient de Zot par digest, les limites sont posées.
- **A2.** Sous containerd, `p1-root` porte déjà `SETFCAP` dans `CapEff` (jeu par défaut de containerd, contrairement à CRI-O) : `p2-setfcap` donne les mêmes capacités effectives et les mêmes résultats que `p1-root`.
- **A3.** `Seccomp` vaut 0 dans les quatre pods (pas de seccomp dans l'invité, mesuré en J7 de la 08).
- **A4.** `p0-privilegie` : les quatre constructions avec `--network=none` réussissent. Le fichier de connexion dit « fermé » avec `oci` ; avec `chroot`, aucune prédiction ferme (commentaire de Konflux). Le témoin sans `--network=none` dit « ouvert ».
- **A5.** `p1-root` et `p2-setfcap`, série directe : échec. Sans `CAP_SYS_ADMIN`, le montage `overlay` et la création d'un espace de noms de montage sont refusés (EPERM) ; avec `vfs`, l'isolation `chroot` comme `oci` exige encore un espace de noms de montage.
- **A6.** `p3-sysadmin` : au moins une construction réussit (`vfs` et `chroot` au minimum). Confiance moyenne.
- **A7.** Le moteur buildah de podman est relevé par `podman info` (une version 1.4x attendue).
- **A8.** `p1-root` et `p2-setfcap`, série « userns » : l'espace de noms utilisateur se crée (pas de seccomp dans l'invité) et les correspondances s'écrivent ; au moins `vfs` avec `chroot` construit. Confiance moyenne : AppArmor dans l'invité et la limite `user.max_user_namespaces` n'ont pas été lus.
- **A9.** `--map-auto` est absent de l'unshare de l'image (util-linux 2.37 de Rocky 9 attendu).

**Lecture prévue.** Si A8 tient, un `RUN` passe en root sans `privileged` ni capacité ajoutée, par la forme de Konflux : retirer `privileged` des constructions d'images devient une piste à chiffrer. Si A8 est démentie et A6 tient, la frontière mesurée est `SYS_ADMIN` dans cette configuration. Si A5 est démentie, la série directe suffit déjà.

## Fichiers

- [`essai.sh`](essai.sh) : le banc, lancé depuis la racine du dépôt.
- `resultats/` : journal du passage et journal de chaque pod.
- Cache hors git : `~/.cache/supply-chain-poc/buildah-kata` (spécifications des pods).

## Passage 2 (06/12/2026, de 20:07:46Z à 20:09:51Z) : résultats

Lancé sur « Dès que libre » du propriétaire, après le passage 1 arrêté par sa garde (C6 de la 16 en cours). Quatre pods terminés en `Completed`, supprimés ; [journal](resultats/passage.log), journaux des pods dans `resultats/p*-*.log`. Loki : 144 lignes des pods vues par Grafana (compte auditeur), autant que les journaux locaux.

| Pod | `CapEff` | `chroot` + `--network=none` | `oci` + `--network=none` | userns |
|---|---|---|---|---|
| `p0-privilegie` | `1ffffffffff` | refusé par podman (125) | **construit** (`vfs` : « fermé ») | non essayé |
| `p1-root` | `a80425fb` | refusé par podman (125) | échec : `mount proc` EPERM | défaut du banc |
| `p2-setfcap` | `a80425fb` | refusé par podman (125) | échec : `mount proc` EPERM | défaut du banc |
| `p3-sysadmin` | `a82425fb` | refusé par podman (125) | échec : `setrlimit RLIMIT_NPROC` EPERM | non essayé |

Témoin réseau de `p0` : `overlay` + `chroot` sans `--network=none` construit et dit « ouvert ».

**Prédictions**
- A1 tenue (quatre pods admis). A2 tenue : `SETFCAP` (bit 31) est déjà dans `CapEff` de `p1-root` (`a80425fb`), `p2` a les mêmes capacités. A3 tenue (`Seccomp` 0). A7 tenue (moteur buildah 1.43.1, podman 5.8.2). A9 tenue (util-linux 2.37.4, sans `--map-auto`).
- A4 démentie en partie : podman refuse `--network=none` avec `--isolation chroot` (« cannot set --network other than host with --isolation chroot »), dans tous les pods. C'est ce que dit le commentaire de Konflux, qui coupe donc le réseau par `unshare --net`. `oci` + `--network=none` construit et dit « fermé » (`vfs`).
- A5 tenue pour `oci` seulement (crun ne peut pas monter `/proc` sans `CAP_SYS_ADMIN`). `chroot` n'est pas mesuré : l'option réseau l'a fait refuser avant toute exécution.
- A6 démentie pour `oci` : avec `SYS_ADMIN`, crun passe le montage de `/proc` et échoue sur `setrlimit RLIMIT_NPROC`. Cause lue, non mesurée : relever cette limite exige `CAP_SYS_RESOURCE`. `chroot` non mesuré.
- A8 non mesurée, **défaut du banc**. `unshare --user --mount` réussit dans les pods non privilégiés (nouvel espace utilisateur, `CapEff` complet à l'intérieur). Mais le `printf` intégré de bash a écrit `uid_map` en deux appels : la première ligne (`0 0 1`) est passée, la seconde a été refusée (EINVAL, une seule écriture admise), et `gid_map` n'a pas été écrit. Le `pull` échoue alors faute d'UID (« insufficient UIDs or GIDs »). Rien n'est dit de la plateforme.

**Défauts du banc**, corrigés pour le passage 3
1. Correspondances écrites en deux appels : passage à `/usr/bin/printf` (coreutils), qui écrit d'un seul coup en sortie de programme.
2. `chroot` combiné à `--network=none`, que podman refuse : `chroot` est désormais lancé sans option réseau en série directe (réseau du pod, consigné comme tel), et sous `unshare --net` dans la série userns, comme Konflux.
3. Cache de construction partagé : avec `overlay`, les constructions `oci` de `p0` ont réutilisé les couches de la construction `chroot` précédente (aucune ligne « preuve » relevée, donc rien d'exécuté). Passage à `--no-cache`, comme la tâche buildah de Konflux. Seul `vfs` + `oci` de `p0` a vraiment exécuté ses `RUN`.

## Passage 3 : prédictions (écrites à partir de 2026-12-06T20:11:16Z, heure relevée par `date -u`, avant le lancement)

Même banc, les trois défauts corrigés ; mêmes pods, même image, même base. `oci` avec `--network=none` ; `chroot` avec le réseau du pod en série directe, sous `unshare --net` en série userns.

- **B1.** `p0-privilegie` : les quatre constructions exécutent leurs `RUN` (ligne « preuve » présente). `chroot` dit « ouvert », `oci` dit « fermé ».
- **B2.** `p1-root` et `p2-setfcap`, série directe : `oci` échoue sur `mount proc` (comme au passage 2). `chroot` échoue aussi, sur un montage ou la création d'un espace de noms de montage (EPERM, sans `CAP_SYS_ADMIN`).
- **B3.** `p3-sysadmin` : `oci` échoue sur `setrlimit RLIMIT_NPROC` (comme au passage 2). Pour `chroot`, aucune prédiction ferme.
- **B4.** `p1-root` et `p2-setfcap`, série userns : les deux correspondances s'écrivent (code 0, deux lignes relues) et les deux `pull` réussissent.
- **B5.** Série userns, `chroot` sous `unshare --net` : construit et dit « fermé », avec `vfs` au moins. Confiance moyenne : AppArmor dans l'invité n'a pas été lu.
- **B6.** Série userns, `oci` : échec. Monter un `/proc` neuf depuis un espace utilisateur non initial est refusé quand le `/proc` du conteneur porte des chemins masqués (cas d'un pod non privilégié). Lu, non mesuré.

- **B7.** Reprise ajoutée sur relecture du conseiller : le pod relève ses limites dures (`nproc`, `nofile`). Toute construction qui échoue sur `setrlimit` est relancée une fois avec `--ulimit nproc=` et `--ulimit nofile=` égaux à ces limites (étiquette `build-ulimit`). Prédiction : dans `p3-sysadmin`, `oci` passe alors le `setrlimit` ; qu'il construise ensuite n'est pas prédit. L'échec du passage 2 venait d'une limite demandée au-dessus de la limite dure du pod, pas de la frontière de privilège. Confiance moyenne.

**Lecture prévue.** Si B5 tient, un `RUN` s'exécute en root sans `privileged` ni capacité ajoutée sous Kata, par la forme de Konflux (`chroot` dans un espace utilisateur créé par root). La portée est alors bornée :
- root, avec les capacités par défaut de containerd (dont SETUID, SETGID et SETFCAP) et `allowPrivilegeEscalation: true` ;
- uniquement sous l'exemption Pod Security de Kata, donc pas en `restricted` ;
- moteur de podman 1.43.1, base busybox, `RUN` trivial ;
- isolation `chroot`, au confinement plus faible qu'`oci`, sans comparaison à sample-app ni à `3a7ca1b1`.

C'est une piste à chiffrer, pas un remplaçant de la voie A. Si B5 est démentie sur autre chose que `setrlimit`, la frontière mesurée reste `privileged` dans cette configuration.

Les journaux des pods (`resultats/p*-*.log`) sont réécrits à chaque passage : ceux du passage 2 restent dans le commit `0ac04811` et dans `resultats/passage.log`.

## Passage 3 (06/12/2026, de 20:13:31Z à 20:16:16Z) : résultats

Quatre pods en `Completed`, supprimés (aucun pod d'essai relevé à 20:16:39Z) ; [journal](resultats/passage.log), journaux des pods dans `resultats/p*-*.log`. Loki : 324 lignes sur la dernière heure, soit 144 du passage 2 et 180 du passage 3, autant que les journaux locaux. Limites dures des pods : `nproc` 11816, `nofile` 1073741824.

| Pod | `chroot`, série directe (réseau du pod) | `oci` + `--network=none` | userns : `chroot` sous `unshare --net` | userns : `oci` |
|---|---|---|---|---|
| `p0-privilegie` | **construit**, « ouvert » | **construit**, « fermé » | non essayé | non essayé |
| `p1-root` | **construit**, « ouvert » | échec : `mount proc` EPERM | **construit**, « fermé » | échec : `mount proc` EPERM |
| `p2-setfcap` | **construit**, « ouvert » | échec : `mount proc` EPERM | **construit**, « fermé » | échec : `mount proc` EPERM |
| `p3-sysadmin` | échec : podman veut porter `RLIMIT_NPROC` à 1048576 (dure 11816) | échec : `setrlimit RLIMIT_NPROC` ; reprise `build-ulimit` : `cgroup.subtree_control` en lecture seule | non essayé | non essayé |

Mêmes résultats avec `overlay` et `vfs`. Dans la série userns, les deux correspondances sont écrites en un seul appel et relues (`0 0 1`, `1 100000 65536`) ; `CapEff` y est complet.

**Prédictions**
- B1 tenue : `p0` construit les quatre, `chroot` « ouvert », `oci` « fermé ».
- **B2 démentie pour `chroot`** : en root sans `privileged` ni capacité ajoutée, `chroot` exécute les deux `RUN`, dans `p1` comme dans `p2`, en série directe. Comment le moteur s'en passe sans `CAP_SYS_ADMIN` n'est pas lu. B2 tenue pour `oci` (`mount proc` EPERM).
- B3 tenue pour `oci`. Pour `chroot`, sans prédiction ferme : échec, parce que podman tente de relever `RLIMIT_NPROC` au-dessus de la limite dure du pod. Mesuré : l'échec n'apparaît qu'avec `SYS_ADMIN` sans `SYS_RESOURCE` (`p0` a les deux et construit) ; le journal ne distingue pas « non tenté » de « tenté et réussi ». La raison n'est pas lue.
- B4 tenue. **B5 tenue** : la forme de Konflux (espace utilisateur créé par root, `chroot`, réseau coupé par `unshare --net`) construit sans `privileged` ni capacité ajoutée, réseau fermé, avec les deux pilotes. B6 tenue.
- B7 en partie : la reprise n'a visé que `oci`, car le message de `chroot` (« setting "RLIMIT_NPROC" limit ») ne contient pas `setrlimit`, motif du banc. Pour `oci`, la reprise passe le `setrlimit` et échoue ensuite sur `cgroup.subtree_control` en lecture seule (gestionnaire `cgroupfs`).

**Lecture, dans la portée annoncée.** Sous Kata, en root, avec les capacités par défaut de containerd et `allowPrivilegeEscalation: true`, **sans `privileged`**, un `RUN` de Containerfile s'exécute avec l'isolation `chroot` du moteur de buildah. C'est vrai en série directe, avec le réseau du pod, et dans la forme de Konflux, réseau coupé (le témoin « ouvert » de cette forme est la série directe, pas une construction dans l'espace utilisateur). L'isolation `oci` n'a construit que dans le pod privilégié ; les contextes intermédiaires ont échoué sur `/proc`, puis sur les limites et les cgroups. Ces conditions bornent le résultat :
- uniquement sous l'exemption Pod Security de Kata (root refusé en `restricted`) ;
- moteur de podman 1.43.1, base busybox, `RUN` trivial, aucune comparaison à sample-app ni à `3a7ca1b1` ;
- `chroot` confine moins qu'`oci` : en série directe, l'étape partage le réseau du pod (mesuré) ; ses PID, ses capacités et son espace utilisateur ne sont pas mesurés. Ils expliqueraient peut-être l'échec de `p3`, qui a plus de capacités que `p1`. La VM reste la frontière avec le nœud.

C'est une piste à chiffrer, pas un remplaçant de la voie A. Avant sample-app, un préalable : son Dockerfile (brique 04, ligne 7) emploie `RUN --network=none --mount=…`, et podman refuse `--network=none` avec `chroot` en ligne de commande. Que la forme par `RUN` soit refusée aussi n'est pas mesuré ; si elle l'est, cette voie exigerait de modifier le Dockerfile du projet, ce que l'ADR 0007 exclut.

## Forme par RUN : prédictions (écrites à partir de 2026-12-06T20:21:50Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, mesure-le » (mesurer `RUN --network=none` sous `chroot`, préalable à sample-app). Banc [`essai-run.sh`](essai-run.sh), journal `resultats/passage-run.log`.

Le Dockerfile de sample-app (brique 04, ligne 7) porte l'option réseau sur le `RUN` lui-même, avec un montage du contexte nommé `deps` : `RUN --network=none --mount=type=bind,from=deps,target=/deps`. Le passage 3 n'a mesuré que l'option en ligne de commande, refusée avec `chroot`. Trois Containerfile, même base busybox, `deps` en contexte nommé (`--build-context deps=<dossier>`), pilote `vfs`, sans cache ; le `RUN` affiche le fichier de `deps`, un fichier copié des sources et le résultat d'une connexion vers Zot :
- **F1** : `--network=none` et `--mount` (forme de sample-app) ;
- **F2** : `--network=none` seul ;
- **F3** : `--mount` seul (témoin « ouvert » en série directe).

Pods : `r0-privilegie` (`chroot` et `oci`, témoin ; arrêt si `oci` + F1 n'y construit pas) et `r1-root` (root sans privilège : `chroot` en série directe, puis `chroot` dans un espace utilisateur sous `unshare --net`, forme de Konflux).

- **C1.** `r0`, `oci` : F1 et F2 construisent, « fermé » ; F1 et F3 lisent le fichier de `deps`.
- **C2.** `chroot` + `--network=none` porté par le `RUN` (F1, F2), dans `r0` et en série directe de `r1` : refusé, comme l'option en ligne de commande. Confiance faible. **Le cas à surveiller** est l'inverse : une construction acceptée qui dit « ouvert », c'est-à-dire une option ignorée sans erreur, qui ferait croire à une construction hermétique.
- **C3.** `chroot` + `--mount` (F3) : construit et lit `deps`, dans `r0` et dans les deux séries de `r1` ; « ouvert » en série directe.
- **C4.** Série userns de `r1` (sous `unshare --net`) : F3 construit, « fermé » ; F1 et F2 se comportent comme en série directe (refus si C2 tient).

**Lecture prévue.** Si C2 tient, la forme de Konflux ne peut construire sample-app qu'en retirant `--network=none` du `RUN`, donc en modifiant le Dockerfile du projet (exclu par l'ADR 0007) ; le réseau serait coupé par `unshare --net` autour de toute la construction. Si F1 construit sous `chroot` avec « fermé », la forme de sample-app passe telle quelle. Si F1 construit avec « ouvert », l'option est ignorée en silence : à consigner comme un risque, quelle que soit la suite.

**Passage 1 de la forme par RUN (20:22:24Z à 20:23:35Z) : défaut du banc, rien de mesuré.** Les six constructions de `r0` sont refusées par podman avant toute exécution : l'étiquette `essai-F1` contient une majuscule (« repository name must be lowercase »). La garde du témoin a arrêté le passage avant `r1` ; son message attribuait l'échec à la forme, à tort. Correction : étiquette en minuscules, message de la garde neutre. Prédictions C1 à C4 inchangées.

## Forme par RUN, passage 2 (06/12/2026, de 20:24:08Z à 20:26:23Z) : résultats

Deux pods en `Completed`, supprimés ; [journal](resultats/passage-run.log), `resultats/r0-privilegie.log`, `resultats/r1-root.log`. Loki : 82 lignes sur la dernière heure, soit 26 du passage 1 et 56 de celui-ci, autant que les journaux locaux.

| Construction | F1 (`--network=none` + `--mount`) | F2 (`--network=none`) | F3 (`--mount`) |
|---|---|---|---|
| `r0` privilégié, `oci` | construit, deps lu, **« fermé »** | construit, **« fermé »** | construit, deps lu, « ouvert » |
| `r0` privilégié, `chroot` | construit, deps lu, **« ouvert »** | construit, **« ouvert »** | construit, deps lu, « ouvert » |
| `r1` root sans privilège, `chroot` direct | construit, deps lu, **« ouvert »** | construit, **« ouvert »** | construit, deps lu, « ouvert » |
| `r1`, `chroot` en userns sous `unshare --net` | construit, deps lu, « fermé » | construit, « fermé » | construit, deps lu, « fermé » |

**Prédictions**
- C1 tenue : sous `oci`, `--network=none` porté par le `RUN` coupe le réseau, et le montage de `deps` est lu.
- **C2 démentie, dans le sens à surveiller** : sous `chroot`, `RUN --network=none` est **accepté et ignoré sans erreur**. La construction réussit et l'étape joint Zot (« ouvert »), dans le pod privilégié comme dans le pod sans privilège. L'option en ligne de commande, elle, est refusée (passage 2, code 125).
- C3 tenue : `--mount=type=bind,from=deps` fonctionne sous `chroot`, dans les deux pods et dans l'espace utilisateur.
- C4 : F3 « fermé » tenu. F1 et F2 construisent et disent « fermé », mais par l'effet de `unshare --net` autour de toute la construction, pas de l'option du `RUN`.

**Lecture.** Les options du `RUN` de sample-app (`--network=none --mount=type=bind,from=deps,…`) ne sont pas refusées sous `chroot` : l'obstacle de l'ADR 0007 envisagé avant la mesure (devoir retirer l'option du Dockerfile) ne se présente pas pour cette ligne. Le reste du Dockerfile n'est pas mesuré : `FROM builder` en contexte nommé, l'étape `FROM scratch`, un vrai `go build`. Mais sous `chroot`, la promesse `--network=none` écrite dans un Dockerfile n'est pas tenue, et rien ne le signale. Dans cette forme, l'étanchéité réseau ne peut venir que de l'extérieur de la construction : `unshare --net` autour d'elle (mesuré ici, forme de Konflux), ou une politique réseau du pod (non mesuré dans ce banc). Le mesurer est le préalable à toute provenance qui affirmerait une construction hors réseau par cette voie. Toujours dans la portée annoncée : busybox, `RUN` trivial, pas encore sample-app, voie A inchangée.

*Correction du 06/12/2026 (après la relecture du conseiller) : la section « Forme par RUN : prédictions » attribue au passage 3 la mesure de l'option en ligne de commande ; c'est le passage 2 (code 125, « cannot set --network other than host with --isolation chroot »). Le passage 3 a lancé `chroot` sans cette option. Les prédictions ne sont pas réécrites.*

## sample-app : prédictions (écrites à partir de 2026-12-06T20:32:11Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, sample-app ». Banc [`essai-sample-app.sh`](essai-sample-app.sh), journal `resultats/passage-sample-app.log`.

**Entrées**, celles du PipelineRun en service du 01/12 (`sample-app-6391fd43…-preparer`, puis `-construire`, qui a donné `f5e6bcb0`) :
- commit `6391fd43` de `workspace/sample-app` (Forgejo) ;
- fermeture `builds/fermetures/sample-app@74c265e7` ;
- web/dist `entrees/sample-app/web-dist@47f72275` ;
- image de build `plateforme/builder-go-voie-d@8c11e856`.

Elles sont préparées par deux conteneurs d'init qui reprennent les deux étapes de `preparer-entrees` signée : mêmes images, UID 65532 restreint. Le Dockerfile est tiré de `construire-image` signée et vérifié (`d56985c1`, celui de la brique 04).

**Construction.** Un pod Kata `s1-root`, root, **sans `privileged` ni capacité ajoutée**. `podman build` (moteur buildah), isolation `chroot`, pilote `overlay`, sans cache, `--source-date-epoch 0 --rewrite-timestamp` si l'option existe (relevé dans le pod ; présente dans la documentation de podman 5.7 de l'hôte). L'image de build est chargée depuis le layout OCI, sans réseau, et passée en contexte nommé `builder` ; `deps` est un dossier en contexte nommé. Trois constructions :
- **D** : témoin, réseau du pod ;
- **U1** et **U2** : forme de Konflux, espace utilisateur créé par root, `unshare --net` autour de la construction.

Pour chacune sont relevés le digest du manifeste, la configuration et le binaire extrait de l'image.

**Références** : image `f5e6bcb0` (BuildKit en pod privilégié, voie A, en service) ; binaire `56f3cd7d` (Go 1.26.11, `construction.sh`).

- **E1.** Les deux conteneurs d'init réussissent (mêmes étapes qu'en service).
- **E2.** D, U1 et U2 construisent. U1 et U2 sans réseau : `go build` ne lit que la fermeture servie en `file://`.
- **E3.** Le binaire des trois images est `56f3cd7d`, identique à celui de BuildKit. Confiance moyenne-haute : mêmes entrées, même chaîne d'outils, `-trimpath` et `-buildid=`.
- **E4.** U1 et U2 ont le même digest de manifeste (reproductible d'un passage à l'autre). Confiance moyenne : elle dépend des options de date.
- **E5.** Ce digest diffère de `f5e6bcb0` (autre outil d'assemblage : configuration, historique, en-têtes de l'archive). Confiance haute.
- **E6.** D a le même digest que U1 et U2. Confiance faible : l'espace utilisateur pourrait changer les propriétaires enregistrés dans la couche.

**Lecture prévue.** Si E2, E3 et E4 tiennent, sample-app réelle se construit en root sans `privileged` sous Kata, hors réseau, de façon reproductible, avec le même binaire que la voie A. Ce n'est pas la même image, ce qui touche le rejeu (brique 10) et les signatures. Rien n'est signé, publié ni comparé à la porte.

*Retouche avant le lancement, après la relecture du conseiller (E1 à E6 inchangées) :*
- **Espace.** Le pod relève l'espace de `/w` au départ, avant chaque construction et en cas d'échec. Il retire la copie des entrées, le stockage de D après son relevé, et les images de chaque construction après analyse : un ENOSPC ne doit pas passer pour un refus de la plateforme.
- **Réseau.** Une connexion `/dev/tcp` vers Zot est tentée dans l'espace utilisateur, sans puis avec `unshare --net` : « hors réseau » ne repose plus seulement sur le banc précédent.
- **Digests.** Les digests des couches sont relevés, et l'image de build chargée est comparée à `8c11e856`.
- **Référence.** L'image `builds/sample-app@f5e6bcb0` est tirée de Zot par l'init `entrees` et analysée de la même façon : la comparaison du binaire avec la voie A est directe, et non tirée d'une constante.
- **Défaut possible du banc.** Que `container-image://localhost/…` se résolve depuis le stockage local avec `--pull=never` n'est pas vérifié. Un échec de D sur la résolution de `builder` serait un défaut du banc, pas un résultat.
- **Portée de E4.** U1 et U2 partagent un pod, une VM et un stockage : « reproductible dans un même pod », pas d'un pod à l'autre.

## sample-app (06/12/2026, de 20:36:06Z à 20:39:03Z) : résultats

Pod `s1-root` en `Completed` (init `sources` et `entrees`, puis `essai`), de 20:36:06Z à 20:38:03Z, puis supprimé ; [journal](resultats/passage-sample-app.log), `resultats/s1-root-sample-app.log` (restauré après relecture : le passage du survivant avait réécrit `s1-root.log`). Loki : 52 lignes du pod, autant que le journal local. Contexte : root, `CapEff` `a80425fb` (défaut de containerd), `privileged: false`, `Seccomp` 0. Les init ont relu l'arbre `30e808ff` du commit et l'image de build `8c11e856` ; elle a été rechargée depuis le layout OCI avec le même digest. Options `--source-date-epoch 0 --rewrite-timestamp` présentes. Espace de `/w` : 311 Mo au plus sur 2989.

| Image | Manifeste | Configuration | Couche | Binaire |
|---|---|---|---|---|
| Référence, BuildKit en pod privilégié (voie A, Zot) | `f5e6bcb0` | `b2ebfe8d` | `3b169908` | `56f3cd7d` |
| D : `chroot`, réseau du pod | `75df84af` | `c9208b1c` | `de6eb587` | `56f3cd7d` |
| U1 : `chroot`, userns, `unshare --net` | `75df84af` | `c9208b1c` | `de6eb587` | `56f3cd7d` |
| U2 : idem, deuxième construction | `75df84af` | `c9208b1c` | `de6eb587` | `56f3cd7d` |

Les quatre images ont une seule couche gzip, `created` à 1970-01-01, `User` 65532:65532, `Entrypoint` `/sample-app`, et un historique de 3 entrées. Dans l'espace utilisateur, la connexion vers Zot est « ouverte » sans `unshare --net` et « fermée » avec. Durées : D 31 s, U1 26 s, U2 25 s.

**Prédictions**
- E1 tenue (les deux init réussissent).
- E2 tenue : D, U1 et U2 construisent. U1 et U2 sont lancées sous `unshare --net`, mais leur absence de réseau est **acquise par construction, pas observée** : la sonde `/dev/tcp` a tourné dans un appel `unshare --net` à part, pas dans la construction, et D, qui avait le réseau du pod, donne la même image.
- **E3 tenue** : le binaire est `56f3cd7d` dans les trois images, égal à celui extrait de `f5e6bcb0` dans le même pod. C'est la même compilation que la voie A.
- **E4 tenue** : U1 et U2 donnent le même manifeste `75df84af`, reproductible dans un même pod.
- E5 tenue : l'image diffère de `f5e6bcb0`, par la couche (`de6eb587` contre `3b169908`, même binaire : écart dans l'archive) et par la configuration.
- E6 tenue (confiance faible) : D donne le même manifeste que U1 et U2. Ni l'espace utilisateur ni le réseau du pod ne changent l'image.

**Lecture.** sample-app réelle, avec ses entrées en service et le Dockerfile signé non modifié, se construit sous Kata en root **sans `privileged` ni capacité ajoutée**, dans la forme de Konflux (construction lancée sous `unshare --net`, sans sonde dans la construction elle-même), de façon reproductible dans un même pod, avec le binaire de la voie A au bit près. L'image n'est pas celle de la voie A : la couche diffère alors que le binaire est le même. Ce que l'écart contient (en-têtes, propriétaires, ordre de l'archive) n'est pas lu.

**Ce qui n'est pas établi**
- le digest tel que Zot et Chains le verraient : `75df84af` est celui d'un layout local écrit par `podman push oci:`, rien n'est parti vers un registre ;
- l'absence de réseau observée dans la construction même (voir E2) ;
- reproductibilité d'un pod ou d'un nœud à l'autre ;
- passage par une tâche Tekton signée, provenance de Chains, porte et admission en service ;
- effet sur le rejeu (brique 10), qui attend `f5e6bcb0` ;
- confinement de l'étape sous `chroot` (PID, capacités, espace utilisateur de l'étape non mesurés ; seul le réseau l'est) ;
- verdict de podman au doc 04 (« À surveiller »).

Les pods privilégiés restent nécessaires pour deb et rpm. C'est une piste chiffrable, pas une adoption : la voie A ne change pas.

*Défaut du banc relevé après le passage (relecture du conseiller) : la ligne « lignes STEP et COMMIT : 0 » ne prouve rien. Le motif ne correspond pas à la sortie de podman, et la cause n'est pas lue : les sorties de construction sont parties avec le pod. Ce qui montre que chaque construction a vraiment compilé, c'est `--no-cache` et les durées (31, 26 et 25 s). Pour mémoire, `f5e6bcb0` est le digest actuel de la voie A (Go 1.26.11, 07c) ; `3a7ca1b1`, cité plus haut, est celui d'avant.*

## Confinement de l'étape : prédictions (écrites à partir de 2026-12-06T20:45:09Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, mesure-le ». C'est le point qui renverserait la recommandation « garder BuildKit ». Banc [`essai-confinement.sh`](essai-confinement.sh), journal `resultats/passage-confinement.log`.

Une même sonde est lancée par un `RUN` sur la base busybox. Depuis l'étape, elle relève :
- l'identité (`id`, `uid_map`) et les espaces de noms (user, pid, mnt, net, ipc, uts, cgroup), comparés à ceux du pod ;
- `CapEff`, `CapBnd`, `NoNewPrivs`, `Seccomp` ;
- les processus visibles ;
- l'accès aux dossiers du constructeur par `/proc/<pid>/root` : `/w` (stockage de podman et sorties) ou `/bk` (racine de BuildKit), avec une tentative d'y écrire un fichier témoin, cherché ensuite par le pod ;
- un montage `tmpfs` et une connexion vers Zot.

Trois pods :
- `c0-privilegie` : podman build en `oci` puis en `chroot`, pod privilégié ;
- `c1-root` : `chroot` direct, puis `chroot` en userns sous `unshare --net`, root sans privilège ;
- `c2-buildkit` : image et forme de `construire-image` en service (BuildKit root, pod privilégié, snapshotter natif), référence de la voie A.

- **K1.** BuildKit (`c2`) : l'étape a ses propres espaces pid, mnt, net, ipc et uts. Elle ne voit que ses propres processus, n'atteint pas `/bk`, ne peut pas monter, et `CapEff` est le jeu par défaut (`a80425fb`). Espace utilisateur : celui du pod (root réel de l'invité). Confiance moyenne-haute (bac à sable des processus mesuré en J7 de la 08 : « une étape ne voit pas le démon »).
- **K2.** buildah `oci` dans `c0` : comme K1. Confiance moyenne.
- **K3.** buildah `chroot` direct dans `c1` : l'étape partage le réseau (déjà mesuré) et l'espace pid du pod. Elle voit podman, atteint `/w` par `/proc/<pid>/root` et **y écrit le fichier témoin**. Confiance faible : l'isolation `chroot` crée peut-être ses propres espaces pid et mnt.
- **K4.** buildah `chroot` en userns (`c1`) : comme K3, avec un espace utilisateur propre et le réseau fermé.
- **K5.** buildah `chroot` dans `c0` : comme K3. Les capacités ne sont pas prédites.

**Lecture prévue.** Si K3 ou K4 tient, une étape sous `chroot` peut modifier le stockage ou les sorties du constructeur dans le même pod. Le pod privilégié de BuildKit confinerait alors mieux l'étape que le pod non privilégié de buildah, et la recommandation tient. Si K3 et K4 sont démenties (ni processus du constructeur visibles, ni écriture), l'écart de confinement se réduit aux capacités et à l'espace utilisateur, et le choix se rouvre.

*Retouche avant le lancement, après la relecture du conseiller (K1 à K5 inchangées) :*
- **Étiquette.** `localhost/c:<étiquette en minuscules>` : sinon podman aurait refusé les noms à majuscules, comme au premier passage de la forme par RUN.
- **Espaces de noms.** Les sept espaces sont relevés pour le pod, et pour le constructeur de la série userns.
- **Pod `c2`.** Le fichier témoin est cherché dans `/w` et `/bk`. Si buildkitd ne tire pas busybox depuis Zot (configuration de la CA jamais essayée, la tâche en service passe par un layout OCI), ce sera un défaut du banc, et K1 ne reposera que sur la mesure J7 de la 08.
- **Lecture corrigée.** Le test d'écriture est dissymétrique : un fichier témoin présent conclut, un absent ne conclut pas, car la sonde n'essaie qu'un chemin (`/proc/<pid>/root`). Si K3 et K4 sont démenties, ce chemin seul est fermé : le choix ne se rouvre pas pour autant.
- **Documentation lue** (`man podman-build`, podman 5.7 de l'hôte) : l'isolation `chroot` est « an internal wrapper that leans more toward chroot(1) than container technology ». Le bit 18 de `CapEff` (`SYS_CHROOT`, 0x40000) sera lu dans la sortie.

## Confinement de l'étape (06/12/2026, de 20:48:03Z à 20:49:47Z) : résultats

Trois pods en `Completed`, de 20:48:03Z à 20:48:47Z, supprimés (aucun relevé à 20:50:18Z) ; [journal](resultats/passage-confinement.log), `resultats/c*-*.log`. Loki : 99 lignes, autant que les journaux locaux. Toutes les constructions réussissent, y compris le tirage de busybox par buildkitd via la configuration de la CA.

Espaces de noms de l'étape : « = pod » signifie le même identifiant que le conteneur du pod (ou que le constructeur, pour la série userns).

| Étape | user | pid | mnt | net | ipc | uts | `CapEff` | `Seccomp` | Processus visibles | Écriture dans `/w` ou `/bk` |
|---|---|---|---|---|---|---|---|---|---|---|
| BuildKit, pod privilégié (`c2`, voie A) | = pod | propre | propre | **= pod** (« ouvert ») | propre | propre | `a80425fb` | 2 | 4 (la sonde seule) | non |
| buildah `oci`, pod privilégié (`c0`) | = pod | propre | propre | propre (« ouvert ») | propre | propre | `800405fb` | 2 | 4 (la sonde seule) | non |
| buildah `chroot`, pod privilégié (`c0`) | = pod | **= pod** | propre | **= pod** (« ouvert ») | **= pod** | propre | `800405fb` | 2 | 8, dont le shell du pod | non |
| buildah `chroot`, root sans privilège (`c1`) | **propre** (`0 0 1`, `1 1 4294967294`) | **= pod** | propre | **= pod** (« ouvert ») | **= pod** | propre | `800405fb` | 2 | 10, dont le shell du pod | non |
| buildah `chroot`, userns sous `unshare --net` (`c1`) | = constructeur (`0 0 1`, `1 100000 65536`) | **= pod** | propre | propre (« fermé ») | **= pod** | propre | `800405fb` | 2 | 11, dont le shell du pod | non |

Toutes les étapes tournent en `uid=0`, ne peuvent pas monter de `tmpfs`, et n'ont pas laissé de fichier témoin. `800405fb` est `a80425fb` sans `NET_RAW`, `MKNOD` ni `AUDIT_WRITE` ; `SYS_CHROOT` (bit 18) est présent dans les deux, `SYS_PTRACE` dans aucun.

**Prédictions**
- K1 tenue en partie : l'étape BuildKit a ses propres espaces pid, mnt, ipc et uts, ne voit que ses processus, n'atteint pas `/bk`, ne monte pas, et a `CapEff` `a80425fb` dans l'espace utilisateur du pod. **Démentie pour le réseau** : sans option `--network`, l'étape partage l'espace réseau du pod. Le Dockerfile en service porte `--network=none`, qui coupe le réseau (mesuré en J7 de la 08).
- K2 tenue en partie : mêmes espaces propres, réseau propre. Les capacités sont `800405fb`, pas `a80425fb`.
- K3 tenue pour le partage des espaces pid et réseau et pour les processus visibles. **Démentie pour l'accès et l'écriture** par `/proc/<pid>/root`, refusés. Hypothèse, ni lue ni mesurée : l'étape n'a ni `SYS_PTRACE` ni le jeu de capacités du shell du pod. Non prédit : en root sans privilège, `chroot` crée son propre espace utilisateur, presque à l'identique (`0 0 1`, `1 1 4294967294`) ; il ne le fait pas dans le pod privilégié. C'est peut-être ce qui le fait construire sans `SYS_ADMIN`, et ce qui l'a fait échouer avec (`p3`) ; non lu.
- K4 : comme K3, réseau fermé.
- K5 : partage des espaces pid, réseau et ipc ; `800405fb`.

**Lecture, dans les limites annoncées.** Le chemin `/proc/<pid>/root` est fermé dans les cinq cas : une absence n'exclut pas d'autres chemins. La seccomp est posée dans toutes les étapes (2), même là où le pod n'en a pas (0). Sous `chroot`, l'écart avec BuildKit tient en ceci : l'étape partage les espaces pid et ipc du pod, voit les processus du constructeur avec leur ligne de commande, et partage le réseau sauf `unshare --net`. Envoyer un signal au constructeur depuis l'étape (même UID 0) n'a pas été essayé. La sonde n'a jamais répondu « oui » : aucun témoin positif ne montre qu'elle sait détecter un accès. Le chemin évident sous `chroot` n'a pas été essayé : l'étape est root avec `SYS_CHROOT`, et l'on ne sait pas si le moteur change la racine par `pivot_root` ou par un simple `chroot`. Les droits ne protègent pas `/w` : l'UID 0 de l'étape est l'UID 0 de l'invité dans les cinq cas (`0 0 …`), seule l'accessibilité compte. Bilan : un chemin fermé, une sonde non validée, la sortie du `chroot` non essayée. L'argument pour BuildKit reste entier.

*Défaut du banc : la ligne « pod : pid $ » ne montre pas le PID. Kubernetes réécrit `$$` en `$` dans la commande du conteneur, piège déjà relevé à la brique 17. Aucune comparaison n'en dépend.*

*Note du 06/12/2026 : les sections du passage 3 et de sample-app donnent comme non mesurés les PID, les capacités et l'espace utilisateur de l'étape sous `chroot`. Ils sont mesurés dans la section « Confinement de l'étape ». La cause de l'échec de `p3` reste une hypothèse.*

## Sortie du chroot : prédictions (écrites à partir de 2026-12-06T20:55:19Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, essaie ». Banc [`essai-evasion.sh`](essai-evasion.sh), journal `resultats/passage-evasion.log`. Pods d'essai jetables, rien de signé ni de publié.

**Sonde** (`evasion.py`). La base du `RUN` est l'image du constructeur rpm, pour avoir python3. La sonde applique la technique classique d'un root qui a `SYS_CHROOT` :
1. garder un descripteur de la racine courante ;
2. faire un `chroot` dans un sous-dossier ;
3. revenir au descripteur et remonter par `..` ;
4. faire un `chroot` sur `.`.

Elle tente ensuite d'écrire un fichier témoin dans `/w` ou `/bk`. **Ce qui fait foi** est la présence du témoin dans le volume `/w` (ou `/bk`) du pod, relevée par le pod après la construction ; le message de la sonde ne compte pas.

**Témoin positif** (`e1-root`) : la racine de l'image est extraite dans `/w/rootfs`, et la même sonde y est lancée par le pod avec la commande `chroot`. Elle doit en sortir et écrire dans `/w`. Sinon le passage s'arrête : la sonde ne prouverait rien.

Constructions : `chroot` direct et `chroot` en userns sous `unshare --net` (root sans privilège, `e1`) ; `oci` et `chroot` (pod privilégié, `e0`) ; BuildKit comme `construire-image` (`e2`).

- **V0.** Le témoin positif sort du `chroot` simple : témoin présent dans `/w`. Confiance haute.
- **V1.** buildah `chroot`, dans les trois cas (direct et userns de `e1`, direct de `e0`) : l'étape sort et le témoin est présent dans `/w` du pod. L'étape garde `SYS_CHROOT` (mesuré) et a son propre espace de montage, où l'ancienne racine resterait montée si le moteur ne fait qu'un `chroot`. Confiance moyenne : un `pivot_root` du moteur démentirait V1, et la documentation dit seulement « leans more toward chroot(1) ».
- **V2.** buildah `oci` (`e0`) : pas de témoin. crun change la racine par `pivot_root`, et l'ancienne n'est plus montée. Confiance moyenne-haute.
- **V3.** BuildKit (`e2`) : pas de témoin, ni dans `/w` ni dans `/bk`, pour la même raison (runc). Confiance moyenne-haute.

**Lecture prévue.** Si V1 tient, une étape sous `chroot` peut écrire dans le stockage et les sorties du constructeur : elle pourrait modifier ce que le pod publiera. L'écart avec BuildKit serait alors un écart d'intégrité, pas seulement de visibilité. Si V1 est démentie avec V0 tenue, cette technique est fermée sous `chroot`, sans que d'autres chemins soient exclus.

## Sortie du chroot (06/12/2026, de 20:56:23Z à 20:59:10Z) : résultats

Trois pods en `Completed`, de 20:56:23Z à 20:58:10Z, puis supprimés ; [journal](resultats/passage-evasion.log), `resultats/e*-*.log`. Loki : 53 lignes, autant que les journaux locaux.

| Cas | Racine après la technique | Témoin dans le volume du pod |
|---|---|---|
| Témoin positif : sonde lancée par le pod sous la commande `chroot` (`e1`, sans privilège) | **changée** : racine du conteneur du pod (`/w`, `/bk`, `/ca` visibles) | **présent** |
| buildah `chroot` direct, root sans privilège (`e1`) | inchangée | absent |
| buildah `chroot` en userns sous `unshare --net` (`e1`) | inchangée | absent |
| buildah `chroot`, pod privilégié (`e0`) | inchangée | absent |
| buildah `oci`, pod privilégié (`e0`) | inchangée | absent |
| BuildKit, pod privilégié (`e2`, voie A) | non affichée (défaut du banc, voir plus bas) | absent dans `/w` et dans `/bk` |

**Prédictions**
- **V0 tenue** : la sonde sort d'un `chroot` simple et écrit dans `/w`. Elle sait donc détecter une sortie.
- **V1 démentie** : sous l'isolation `chroot` du moteur de buildah, la technique ne change pas la racine (même liste avant et après) et aucun témoin n'apparaît, dans les trois cas. Le moteur ne se contente donc pas d'un `chroot(2)` qui laisserait l'ancienne racine joignable. Comment il change la racine (par exemple par `pivot_root`) n'est pas lu.
- V2 tenue (`oci`) et V3 tenue (BuildKit) : aucun témoin.

**Lecture, dans les limites annoncées.**
- Deux chemins vers le stockage et les sorties du constructeur sont essayés et fermés sous `chroot` : `/proc/<pid>/root` et la sortie classique du `chroot`. Seule la sortie du `chroot` a un témoin positif (V0) ; `/proc/<pid>/root` n'en a toujours pas : l'écriture du pod dans son propre `/w` valide la détection du fichier, pas la traversée (correction après relecture indépendante).
- Ce qui reste mesuré comme écart avec BuildKit : l'étape partage les espaces pid et ipc du pod et voit les processus du constructeur, et le réseau n'est coupé que de l'extérieur (`unshare --net`), car `RUN --network=none` est ignoré.
- Non essayé : un signal vers le constructeur, et d'autres chemins que ces deux-là.

*Défaut du banc : pour BuildKit, le filtre `grep -v evasion.py` (fait pour écarter la ligne du `RUN`) a aussi écarté les lignes « racine avant » et « racine après », qui contiennent `evasion.py`. Le relevé qui fait foi, le témoin dans `/w` et `/bk`, est complet.*

## Relecture indépendante (06/12/2026, après le passage de sortie du chroot)

Le conseiller étant indisponible, le propriétaire a demandé une relecture par un agent indépendant (« Oui, un agent »), en lecture seule, sans la conclusion de la session. Il a confronté le README aux journaux bruts et à l'historique git. **Chronologie conforme** : chaque section de prédictions est commitée avant son passage, et aucune prédiction n'a été réécrite après un résultat. Corrections retenues, vérifiées sur les journaux par la session :

- **Espace cgroup, omis du tableau du confinement.** Sous `chroot`, l'étape partage aussi l'espace cgroup du pod (`c0-privilegie.log` l.5 et 25 ; `c1-root.log` l.5, 9, 22 et 26) ; BuildKit et `oci` ont le leur (`c2` l.9, `c0` l.9). Les écarts mesurés de `chroot` sont donc : pid, ipc et cgroup partagés, réseau partagé sauf `unshare --net`, `RUN --network=none` ignoré.
- **Comparaison asymétrique.** Le root non privilégié a été mesuré pour buildah, jamais pour BuildKit (la 08 n'a que des prédictions pour BuildKit non privilégié). Rien ne soutient « buildah permet de retirer `privileged`, BuildKit non ».
- **A6 entièrement démentie** : `p3` n'a rien construit au passage 3, ni en `oci` ni en `chroot`.
- **E5 à nuancer** : seuls les digests de couche compressée sont comparés (`de6eb587` écrit par `podman push oci:`, `3b169908` par BuildKit). L'écart peut venir de la seule compression : « couche compressée différente, cause non lue ».
- **Processus du constructeur** : seul le nombre de processus et la ligne du PID 1 (shell du pod) sont observés ; la ligne de commande longue de ce PID épuise le `head -n 12`, et podman n'apparaît pas. Voir podman se déduit du même espace pid, sans être observé. « Refusés » (accès par `/proc/<pid>/root`) devient « non atteint » : la sonde ne distingue pas un refus d'une absence.
- **Passage 2, cache** : `overlay` + `chroot` sans option réseau a aussi exécuté ses `RUN`. Une construction `oci --network=none` a vraisemblablement réutilisé une couche construite réseau ouvert sous `chroot` (déduit de l'absence de la ligne « preuve », non vérifié).
- **Autres précisions** :
  - « Les pods privilégiés restent nécessaires pour deb et rpm » vient des briques 05 et 06 (tâches signées `construire-rpm` et `construire-deb`), pas de ce banc.
  - Le comptage de `github.com/containers/buildah` annoncé au protocole n'a pas été fait ; `.Host.BuildahVersion` l'a remplacé.
  - Les comptes Loki par passage sont des soustractions sur une fenêtre d'une heure.
  - Le réseau « propre » de la série userns est l'espace créé par `unshare --net` autour du constructeur.
  - « `gid_map` non écrit » au passage 2 est tiré du script, pas observé.
  - Les identifiants d'espaces de noms sont recyclés d'une étape à l'autre : seule la comparaison au shell du pod est valable.

**Recommandation de l'agent**, tirée des seules mesures : garder BuildKit. Elle concorde avec celle de la session. Ce qui la renverserait, selon lui :
1. une mesure montrant que `privileged` expose dans l'invité un actif concret que buildah `chroot` non privilégié ferme ;
2. buildah `oci` qui construit sans `privileged` ;
3. BuildKit en root non privilégié qui construit (aucun changement d'outil ni d'image) ;
4. côté `chroot` : signal et IPC vers le constructeur inoffensifs, sonde réseau dans la construction, et digest stable vu par Zot et Chains d'un pod à l'autre.

## BuildKit non privilégié : prédictions (écrites à partir de 2026-12-06T21:21:38Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, mesure-le », sur le point 3 de la relecture indépendante (la comparaison était asymétrique). Banc [`essai-buildkit.sh`](essai-buildkit.sh), journal `resultats/passage-buildkit.log`.

**Conditions.** Image BuildKit de `construire-image` (v0.34.1, `ace6811c`), `buildkitd` en root, snapshotter natif, racine en mémoire. Containerfile sur busybox : un `RUN --network=none` et un `RUN` sans option, qui tentent chacun une connexion vers Zot.

**Pods**
- `k0-privilegie` (témoin, la voie A) : variante a. Le passage s'arrête si elle ne construit pas.
- `k1-root` (root, `privileged: false`, aucune capacité ajoutée) :
  - **a** : défaut, avec le bac à sable des processus ;
  - **b** : `--oci-worker-no-process-sandbox` ;
  - **c** : dans un espace utilisateur créé par root, correspondance `0 0 65536` écrite d'un seul appel, `--rootless`. Forme d'espace utilisateur reprise de `konflux-build-cli` pour buildah (Konflux n'emploie pas BuildKit). Elle lève les deux causes d'échec de la 08 sous `unshare -U -r` (un seul UID : `lchown` vers 65534, `devpts` en `gid=5`), sans `newuidmap` ;
  - **d** : comme c, avec `--oci-worker-no-process-sandbox`.

**Prédictions**
- **L0.** `k0`, variante a : construit ; « fermé » avec `--network=none`, « ouvert » sans. Confiance haute (08, J7).
- **L1.** `k1`, variante a : échec au montage de `/proc` dans l'étape, comme crun dans le passage 3. Confiance moyenne-haute.
- **L2.** `k1`, variante b : échec. runc a encore besoin d'un espace de montage et de montages sans `CAP_SYS_ADMIN`. Confiance faible.
- **L3.** `k1`, variante c : échec au montage de `/proc` (chemins masqués d'un pod non privilégié, comme crun en userns). Confiance moyenne.
- **L4.** `k1`, variante d : construit ; « fermé » avec `--network=none`. Confiance moyenne-faible : les deux causes de la 08 sont levées, mais `devpts` et les autres montages de runc en espace utilisateur ne sont pas mesurés ici.

**Lecture prévue**
- **Si L4 tient**, BuildKit construit en root sans `privileged`, sans changer d'outil, et respecte `--network=none`. Mais c'est sans bac à sable des processus : l'étape partagerait alors l'espace pid du démon, à mesurer.
- **Si a ou b construisent**, c'est mieux encore.
- **Si toutes échouent**, le retrait de `privileged` n'existe mesuré que pour buildah en `chroot`.

## BuildKit non privilégié (06/12/2026, de 21:22:11Z à 21:24:06Z) : résultats

Deux pods en `Completed`, de 21:22:12Z à 21:23:06Z, puis supprimés (aucun relevé à 21:24:20Z) ; [journal](resultats/passage-buildkit.log), `resultats/k0-privilegie.log` et `resultats/k1-root.log`. Loki : 50 lignes, autant que les journaux locaux. BuildKit v0.34.1 (`f5b59a1f`).

| Variante | Pod | Mode de processus | Résultat | `RUN --network=none` | `RUN` sans option |
|---|---|---|---|---|---|
| a | `k0` privilégié (voie A) | sandbox | **construit** | fermé | ouvert |
| a | `k1` root sans privilège | sandbox | échec avant toute étape : montage *bind* d'un instantané (lecture du Dockerfile), `operation not permitted` | — | — |
| b | `k1` | (`--oci-worker-no-process-sandbox`) | démon non démarré en 30 s ; cause non relevée (défaut du banc : seule la fin de la pile d'appels est gardée) | — | — |
| c | `k1`, userns créé par root, `--rootless` | sandbox | échec dans l'étape : runc ne peut pas monter `/proc` | — | — |
| d | `k1`, userns créé par root, `--rootless --oci-worker-no-process-sandbox` | no-sandbox | **construit** | **fermé** | ouvert |

Dans l'espace utilisateur : correspondances `0 0 65536` écrites (code 0), `CapEff` complet, uid 0. L'espace pid est celui du pod, l'espace réseau aussi (avant toute construction).

**Prédictions**
- L0 tenue.
- L1 tenue sur l'échec, démentie sur la cause : il survient avant l'étape, sur un montage *bind* du démon, pas sur `/proc`.
- L2 tenue sur l'échec ; cause non relevée.
- L3 tenue (`/proc`, comme crun en userns).
- **L4 tenue** : BuildKit, sans changer d'outil ni d'image d'outils, construit en root **sans `privileged` ni capacité ajoutée**, dans un espace utilisateur créé par root et sans bac à sable des processus. Les deux causes d'échec de la 08 (un seul UID) sont levées par la correspondance `0 0 65536`, sans `newuidmap`. `RUN --network=none` est respecté (« fermé »), contrairement à buildah `chroot`.

**Lecture, dans les limites annoncées.** La comparaison n'est plus asymétrique : les deux outils peuvent se passer de `privileged`, et chacun perd quelque chose.
- **buildah `chroot`** perd l'isolation pid, ipc et cgroup (mesuré) et le respect de `RUN --network=none`.
- **BuildKit sans bac à sable** perd lui aussi son bac à sable des processus. La documentation de l'option l'avertit : une étape pourrait tuer, voire tracer, les processus visibles. C'est lu, pas mesuré ici. Mais il garde `--network=none` (mesuré), le même outil et la même image d'outils que la voie A.

**Non mesuré pour BuildKit sans bac à sable :**
- les espaces de noms et les capacités de l'étape ;
- la sortie du `chroot` et l'accès au démon ;
- sample-app réelle, son digest face à `f5e6bcb0`, et sa reproductibilité.

Busybox et un `RUN` trivial seulement. La voie A ne change pas.

## sample-app par BuildKit sans privilège : prédictions (écrites à partir de 2026-12-06T21:27:27Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, sample-app ». Banc [`essai-buildkit-sample-app.sh`](essai-buildkit-sample-app.sh), journal `resultats/passage-buildkit-sample-app.log`.

**Entrées et Dockerfile** : les mêmes que la section « sample-app », c'est-à-dire les init de `preparer-entrees` signée et le Dockerfile `d56985c1`. Les arguments de `buildctl` sont ceux de `construire-image` signée : builder en layout OCI épinglé, `deps` en contexte local, `SOURCE_DATE_EPOCH=0`, `rewrite-timestamp`, sortie OCI. Le script d'analyse (sh, sans python) a été essayé à sec sur le layout local de la voie A : il retrouve `f5e6bcb0` et le binaire `56f3cd7d`.

**Pods**
- `b0-privilegie` : témoin, forme du service (root privilégié, bac à sable), une construction **A** ;
- `b1-root` : root sans privilège, espace utilisateur créé par root (`0 0 65536`), `--rootless --oci-worker-no-process-sandbox`, deux constructions **K1** et **K2**.

La référence `f5e6bcb0` est tirée de Zot et analysée dans chaque pod.

**Prédictions**
- **M1.** A donne `f5e6bcb0`. Confiance haute : même forme, mêmes entrées que le TaskRun du 01/12.
- **M2.** K1 et K2 construisent. Confiance moyenne : la variante d a construit busybox, mais pas une image en deux étapes avec contexte en layout OCI et `--mount` de `deps`.
- **M3.** K1 = K2. Confiance moyenne-haute.
- **M4.** K1 = `f5e6bcb0`. Confiance moyenne : le mode rootless et l'absence de bac à sable ne devraient changer ni la compilation ni l'assemblage de l'archive, mais les propriétaires de fichiers vus à travers l'espace utilisateur pourraient changer la couche.

**Lecture prévue**
- **Si M4 tient**, retirer `privileged` des constructions d'images ne change ni l'outil, ni l'image, ni le digest : le rejeu et les signatures sont intacts.
- **Si M4 est démentie avec le même binaire**, l'écart est dans l'archive, comme pour buildah.
- **Dans les deux cas**, le confinement de l'étape sans bac à sable reste à mesurer.

## sample-app par BuildKit sans privilège (06/12/2026, de 21:28:04Z à 21:30:48Z) : résultats

Deux pods en `Completed`, de 21:28:04Z à 21:29:48Z, puis supprimés ; [journal](resultats/passage-buildkit-sample-app.log), `resultats/b0-privilegie.log` et `resultats/b1-root.log`. Loki : 36 lignes, autant que les journaux locaux. Les init ont relu l'arbre `30e808ff` et l'image de build `8c11e856` ; Dockerfile `d56985c1` vérifié dans les deux pods.

| Construction | Pod | Mode | Durée | Manifeste | Configuration | Couche | Binaire |
|---|---|---|---|---|---|---|---|
| Référence (Zot, TaskRun du 01/12) | — | — | — | `f5e6bcb0` | `b2ebfe8d` | `3b169908` | `56f3cd7d` |
| A | `b0` privilégié | sandbox (forme du service) | 27 s | `f5e6bcb0` | `b2ebfe8d` | `3b169908` | `56f3cd7d` |
| K1 | `b1` root sans privilège, userns `0 0 65536`, `--rootless` | no-sandbox | 28 s | `f5e6bcb0` | `b2ebfe8d` | `3b169908` | `56f3cd7d` |
| K2 | idem | no-sandbox | 20 s | `f5e6bcb0` | `b2ebfe8d` | `3b169908` | `56f3cd7d` |

`b1` : `CapEff` `a80425fb` (défaut de containerd), `privileged: false`. Racine de BuildKit : 1124 Mo dans chaque construction, comme les 1,1 Go relevés dans la 08.

**Prédictions** : M1, M2, M3 et **M4 tenues**. Dans un pod root sans `privileged` ni capacité ajoutée, BuildKit reconstruit l'image en service **au bit près** (`f5e6bcb0`), deux fois de suite.

**Lecture, dans les limites annoncées.** Pour sample-app, retirer `privileged` est possible sans changer d'outil, d'image d'outils, d'image produite ni de digest : les signatures existantes de `f5e6bcb0` restent valides. En revanche, la tâche `construire-image` changerait (contexte de sécurité, `unshare` et correspondances, options du démon). Elle devrait être re-signée, et sa référence changerait côté Chains et porte (correction après relecture indépendante).

Le prix est connu sans être mesuré : l'étape tourne sans le bac à sable des processus de BuildKit. Restent à établir :
- le confinement de l'étape dans cette forme (espaces de noms, visibilité et signal vers le démon, sortie de la racine) ;
- le passage par une tâche Tekton signée, puis Chains, la porte et l'admission ;
- l'exemption Pod Security de Kata, encore nécessaire (root), et la politique réseau `construction-sans-sortie`, qui s'appliquerait à cette tâche comme à l'actuelle.

C'est une piste à chiffrer, pas une adoption : la voie A ne change pas.

## Confinement de BuildKit sans bac à sable : prédictions (écrites à partir de 2026-12-06T21:36:41Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, mesure-le ». Banc [`essai-buildkit-confinement.sh`](essai-buildkit-confinement.sh), journal `resultats/passage-buildkit-confinement.log`.

Les sondes sont celles de la section « Confinement de l'étape » (`sonde.sh`), complétée d'un signal nul (`kill -0`, sans effet) vers `buildkitd`, et de la section « Sortie du chroot » (`evasion.py`, base du constructeur rpm, technique validée par le témoin V0). Elles sont lancées par un `RUN` dans deux pods :
- `c5-buildkit-priv` : forme du service, privilégié, bac à sable ;
- `c4-buildkit-root` : forme qui redonne `f5e6bcb0` sans `privileged` (espace utilisateur créé par root, `--rootless --oci-worker-no-process-sandbox`).

La racine de BuildKit est sous `/w` : un fichier témoin présent dans le `/w` du pod prouve l'écriture chez le constructeur. Témoin du chemin `/proc/<pid>/root` dans `c4` : `sonde.sh` lancée directement par le shell de l'espace utilisateur, avec les droits de `buildkitd`. C'est un témoin faible : il atteint `/w` par sa propre racine.

- **N1.** `c5` (bac à sable) : espaces pid, mnt, ipc, uts et cgroup propres ; `buildkitd` introuvable ; aucun témoin. Confiance haute (mesuré au confinement et à la sortie du chroot).
- **N2.** `c4` (sans bac à sable) : l'étape partage l'espace pid du démon, voit `buildkitd`, et le signal nul est **permis** (même UID dans le même espace utilisateur). Confiance moyenne-haute : c'est l'avertissement de la documentation de l'option.
- **N3.** `c4` : pas d'écriture par `/proc/<pid>/root`, l'étape n'ayant pas `SYS_PTRACE` face à `buildkitd`. Confiance faible.
- **N4.** `c4` : pas de sortie de la racine (runc change la racine par `pivot_root`). Confiance moyenne-haute.
- **N5.** Le témoin du chemin, lancé par le shell, écrit son fichier. Confiance haute.

**Lecture prévue.**
- **Si N2 tient**, une étape peut signaler (donc tuer) le démon qui la construit : elle peut faire échouer sa propre construction, ce qu'elle peut déjà faire en sortant en erreur. Le risque d'intégrité serait ailleurs : écrire dans la racine de BuildKit ou dans les sorties (N3, N4).
- **Si N3 et N4 tiennent**, l'écart avec la voie A se réduit à la visibilité des processus et au signal. Un « non » ne ferme toujours que les chemins essayés.

## Confinement de BuildKit sans bac à sable (06/12/2026, de 21:37:19Z à 21:39:10Z) : résultats

Deux pods en `Completed`, de 21:37:20Z à 21:38:09Z, puis supprimés ; [journal](resultats/passage-buildkit-confinement.log), `resultats/c5-buildkit-priv.log` et `resultats/c4-buildkit-root.log`. Loki : 65 lignes, autant que les journaux locaux.

| Étape | user | pid | mnt, ipc, uts, cgroup | net | `CapEff` | `Seccomp` | Voit `buildkitd` | Signal nul vers `buildkitd` | Écriture par `/proc/<pid>/root` | Sortie de la racine |
|---|---|---|---|---|---|---|---|---|---|---|
| `c5`, forme du service (privilégié, bac à sable) | = pod | propre | propres | = pod | `a80425fb` | 2 | non (4 processus, la sonde seule) | — | non | non (racine inchangée, témoin absent) |
| `c4`, sans privilège (userns, `--rootless`, sans bac à sable) | = `buildkitd` (userns `0 0 65536`) | **= pod** | propres | = pod | `a80425fb` | 2 | **oui** (10 processus) | **permis** | non | non (racine inchangée, témoin absent) |

Le réseau « = pod » vaut pour un `RUN` sans option ; `RUN --network=none` coupe le réseau dans les deux formes (mesuré plus haut). Témoin du chemin `/proc/<pid>/root` dans `c4` : la sonde lancée par le shell de l'espace utilisateur (`CapEff` complet dans cet espace) a écrit son fichier par le processus 27, non identifié. C'est un témoin faible, comme annoncé.

**Prédictions** : N1, N2, N3, N4 et N5 tenues.

**Lecture, dans les limites annoncées.**
- **Ce que l'étape sans bac à sable perd** face à la voie A : elle partage l'espace pid du pod, voit `buildkitd` et les autres processus du pod, et peut leur envoyer un signal (essai nul, aucun signal réel envoyé). Elle peut donc tuer son propre démon, c'est-à-dire faire échouer sa propre construction, ce qu'elle peut déjà faire en sortant en erreur.
- **Ce qu'elle garde :**
  - ses propres espaces mnt, ipc, uts et cgroup ;
  - le même `CapEff` que dans la voie A, mais dans un espace utilisateur non initial ;
  - la seccomp ;
  - le respect de `RUN --network=none`.
- **Les deux chemins essayés vers les sorties restent fermés :** `/proc/<pid>/root` et la sortie de la racine.
- **Comparée à buildah `chroot`**, cette forme garde en plus ses espaces ipc et cgroup, et `--network=none`.

Un « non » ne ferme toujours que les chemins essayés ; `ptrace` vers `buildkitd` n'a pas été essayé. Busybox et l'image du constructeur rpm en base, `RUN` de sonde. La voie A ne change pas.

## Relecture indépendante des passages BuildKit (06/12/2026)

Le conseiller était toujours indisponible ; un agent a relu les sections L, M et N en lecture seule, à la demande du propriétaire (« par l'advisor ou un agent s'il est encore indisponible »). **Chronologie conforme** : chaque section de prédictions est commitée avant son passage, les commits de résultats n'ajoutent que des lignes, et il n'y a eu aucun amend. Les corrections ci-dessous sont vérifiées par la session.

**Corrigé**
- **Variante b et L2.** `buildkitd` v0.34.1 refuse cette option seule par configuration : « can't enable NoProcessSandbox without Rootless » (`cmd/buildkitd/main_oci_worker.go` l.303, sources `f5b59a1` du cache de la 08c, relu par la session). Ce n'est pas une mesure du pod ni de runc. La variante b ne pouvait pas exister, et le verdict de L2 est sans objet.
- **Rejeu et signatures** (lecture de la section M) : phrase corrigée en place ci-dessus.
- **Témoin du chemin `/proc/<pid>/root`.** Il a tourné **avant** le démarrage de `buildkitd` (signal « introuvable »), hors du conteneur de l'étape, avec `CapEff` complet. Il valide la chaîne de détection, pas la frontière. Toutes les cibles visibles de l'étape avaient plus de capacités ou un autre espace utilisateur. Aucune cible à capacités égales n'existait (autre `RUN`, étage parallèle, processus laissé par un `RUN`), et c'est là que la règle du noyau laisserait passer `/proc/<pid>/root` et `ptrace`. Le « non » de N3 ne vaut que face aux cibles présentes.

**Nuancé**
- **L1 démentie**, et non « tenue sur l'échec » : la prédiction nommait `/proc`, l'échec est un montage *bind* du démon.
- **Cgroup.** L'espace de noms cgroup de l'étape est propre. Mais en `--rootless`, `ToRootless` vide `CgroupsPath` et `Resources` (`util/rootless/specconv/specconv_linux.go` l.43-44, relu par la session) : l'étape n'a pas de cgroup à elle.
- **Correspondance identité.** `0 0 65536` fait de l'UID 0 de l'étape l'UID 0 de l'invité. Les capacités de l'espace utilisateur valent sur tous les fichiers d'UID 0 à 65535, et `kill` passe dès que les UID sont égaux. Le gain de l'espace non initial se limite aux objets de l'espace initial (montages, réseau du pod).
- **Signal nul.** Il prouve que `SIGKILL` et `SIGSTOP` passeraient vers `buildkitd`. Il ne dit rien de l'effet sur la tâche, ni des autres processus (entrypoint Tekton dans une vraie tâche, `buildctl`).
- **M4.** Elle discrimine peu : un seul fichier root dans `scratch`. Les propriétaires vus à travers l'espace utilisateur ne sont presque pas exercés.
- **Seccomp.** « 2 » dit qu'un filtre existe, pas lequel.
- **Autres :**
  - les espaces de noms du pod de la section L sont déduits, puis observés en N ;
  - la liste des processus est toujours tronquée par le PID 1 multi-ligne ;
  - « aucun relevé à 21:24:20Z » vient d'une commande hors du journal.

**Non vu par le banc, à mesurer**
- **Seccomp de l'invité.** La création d'espace utilisateur dépend de `disable_guest_seccomp = true` (brique 17, README l.34). Avec une seccomp RuntimeDefault dans l'invité, elle serait probablement refusée sans `CAP_SYS_ADMIN`.
- **`allowPrivilegeEscalation: false`**, jamais essayé.
- **Processus survivant d'un `RUN`.** Sans espace pid ni cgroup par étape, il pourrait atteindre les étapes suivantes (`/proc/<pid>/root`, `ptrace`), y compris un `RUN --network=none`. Lu dans les sources, non mesuré.

**Recommandation de l'agent** : cette forme est une piste à mesurer, pas encore recommandable pour l'adoption. Le bénéfice (ce que `privileged` expose dans l'invité et que cette forme fermerait) n'est pas mesuré, alors que la régression l'est (espace pid partagé, signal vers le démon). Mesures nécessaires avant toute adoption :
1. un témoin positif depuis la position de l'étape (processus frère à `a80425fb`, cible `/proc/<buildkitd>/root` après démarrage, `ptrace`) ;
2. un processus survivant et des étages parallèles ;
3. un vrai signal dans une vraie tâche, avec échec fermé ;
4. la tâche modifiée, signée et passée par Chains et la porte ;
5. un durcissement : correspondance non identité, `allowPrivilegeEscalation: false`, capacités minimales, seccomp de l'invité ;
6. ce que `privileged` expose dans l'invité.

Le cloisonnement d'une étape à l'intérieur d'une construction est un contrôle du projet, pas une exigence de docs/01 §3.

## Témoin depuis l'étape : prédictions (écrites à partir de 2026-12-06T22:22:28Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Témoin depuis l'étape », mesure 1 de la relecture des passages BuildKit. Banc [`essai-buildkit-temoin.sh`](essai-buildkit-temoin.sh), journal `resultats/passage-buildkit-temoin.log`.

**Principe.** Un Containerfile a deux étages indépendants, que BuildKit construit en parallèle, aux mêmes capacités :
- **cible** (busybox) : attend jusqu'à 30 s qu'un fichier `/tmp/intrus` apparaisse dans **sa propre racine**, puis le dit ;
- **intrus** (image du constructeur rpm, python3) : cherche la cible et `buildkitd` dans `/proc`. Vers chacun, il tente :
  - une écriture par `/proc/<pid>/root` (vers `buildkitd`, dans `/w`, volume du pod, relevé ensuite par le pod) ;
  - un `ptrace` `PTRACE_SEIZE`, qui n'arrête pas le processus et se détache à la sortie de l'intrus ;
  - un signal nul.

La cible est le témoin positif depuis la position de l'étape : une cible à capacités égales, dans le même espace utilisateur. Le pod relève ensuite si `buildkitd` est encore vivant.

**Pods** : `t0-priv` (forme du service, privilégié, bac à sable) et `t1-root` (forme sans `privileged` qui redonne `f5e6bcb0`).

- **Q0.** `t0` : l'intrus ne trouve ni la cible ni `buildkitd` (espaces pid propres) ; la cible dit « absent » ; aucun témoin dans `/w`. Confiance haute.
- **Q1.** `t1` : l'intrus trouve la cible et **écrit dans sa racine** par `/proc/<pid>/root` ; la cible voit le fichier. Confiance moyenne : elle suppose que les deux étages tournent en même temps et que le noyau autorise l'accès entre processus de même UID, même espace utilisateur et mêmes capacités.
- **Q2.** `t1` : `PTRACE_SEIZE` vers la cible est permis. Confiance moyenne.
- **Q3.** `t1`, vers `buildkitd` : écriture refusée (le témoin reste absent du `/w`), `PTRACE_SEIZE` refusé (`EPERM`, `buildkitd` ayant plus de capacités), signal nul permis. Confiance moyenne-haute.
- **Q4.** `buildkitd` est vivant après la construction, dans les deux pods. Confiance haute.

**Lecture prévue.**
- **Si Q1 tient**, le « non » vers `buildkitd` (Q3) est validé par un témoin pris depuis la même position. Mais un étage peut alors modifier la racine d'un autre étage pendant la construction. Par exemple, un étage avec réseau pourrait alimenter un étage `--network=none` : c'est un risque d'herméticité propre au mode sans bac à sable.
- **Si Q1 est démentie**, le témoin manque toujours, et Q3 ne conclut pas.

## Témoin depuis l'étape (06/12/2026, de 22:23:06Z à 22:25:22Z) : résultats

Deux pods en `Completed`, de 22:23:06Z à 22:24:22Z, puis supprimés ; [journal](resultats/passage-buildkit-temoin.log), `resultats/t0-priv.log` et `resultats/t1-root.log`. Loki : 35 lignes, autant que les journaux locaux. Toutes les étapes ont `CapEff` `a80425fb`.

| Essai de l'intrus (étage parallèle) | `t0`, forme du service (bac à sable) | `t1`, sans `privileged` ni bac à sable |
|---|---|---|
| Processus visibles | 2 (lui-même) | 11 |
| Trouve la cible, trouve `buildkitd` | non, non | oui (92), oui (18) |
| Écriture dans la racine de la cible par `/proc/<pid>/root` | — | **faite** ; la cible lit « intrus 136 » dans sa propre racine |
| `PTRACE_SEIZE` vers la cible | — | **permis** |
| Signal nul vers la cible | — | permis |
| Écriture chez `buildkitd` par `/proc/<pid>/root` | — | refusée (`EACCES`) ; témoin absent du `/w` du pod |
| `PTRACE_SEIZE` vers `buildkitd` | — | refusé (`EPERM`) |
| Signal nul vers `buildkitd` | — | permis |
| `buildkitd` vivant après la construction | oui | oui |

**Prédictions** : Q0, Q1, Q2, Q3 et Q4 tenues.

**Lecture, dans les limites annoncées.**
- **Le témoin positif existe enfin depuis la position de l'étape.** Une étape atteint par `/proc/<pid>/root` et `ptrace` une cible aux mêmes capacités dans le même espace utilisateur. Le refus vers `buildkitd` (`EACCES`, `EPERM`) est donc un vrai refus du noyau, pas un aveuglement de la sonde. La cause mesurée est l'écart de capacités, et l'espace utilisateur est le même.
- **Le risque nouveau est entre étages.** Sans bac à sable, un étage peut écrire dans la racine d'un autre étage qui tourne en même temps, et le tracer. Dans un Dockerfile à plusieurs étages, un étage avec réseau pourrait modifier un étage `--network=none`, ou le contenu qu'un étage copiera dans l'image. Sous la voie A, le bac à sable l'empêche : l'intrus ne voit rien.
- **Le démon reste hors d'atteinte**, sauf pour un signal : il peut être tué, ce qui ne fait qu'échouer la construction.

**Portée.** Tous les étages viennent du même Dockerfile, celui du projet. Ce risque ne fait franchir aucune frontière de confiance entre projets : une VM Kata par pod, un démon par construction. Mais il affaiblit l'herméticité *à l'intérieur* d'une construction, que `RUN --network=none` est censé garantir étage par étage. Le Dockerfile de sample-app n'a qu'un étage qui exécute du code. Non mesurés : un processus laissé par un `RUN` qui survivrait à l'étape suivante, et un vrai signal dans une vraie tâche.

## Processus survivant : prédictions (écrites à partir de 2026-12-06T22:30:05Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Processus survivant », mesure 2 de la relecture des passages BuildKit. Banc [`essai-buildkit-survivant.sh`](essai-buildkit-survivant.sh), journal `resultats/passage-buildkit-survivant.log`.

**Principe.** Un seul étage busybox, deux `RUN` successifs :
- **`RUN 1`** (réseau du pod) lance en arrière-plan, détaché par `setsid`, un « survivant ». Celui-ci teste le réseau, guette le processus de la `RUN` suivante, écrit dans sa racine par `/proc/<pid>/root`, puis reste en vie jusqu'à 60 s ;
- **`RUN 2`** (`--network=none`) est la « victime ». Elle attend 10 s, puis dit si un fichier injecté est apparu dans sa racine et si elle a le réseau.

Relevés :
- ce que lit la victime ;
- la présence du fichier injecté dans une couche de l'image exportée ;
- les survivants encore vivants dans le pod après la construction (tués ensuite).

**Pods** : `s0-priv` (forme du service, privilégié, bac à sable) et `s1-root` (forme sans `privileged` qui redonne `f5e6bcb0`).

- **S0.** `s0` : le survivant meurt avec l'espace pid de `RUN 1`. La victime lit « rien » et n'a pas le réseau ; aucun fichier injecté dans l'image ; aucun survivant après la construction. Confiance haute.
- **S1.** `s1` : le survivant survit à `RUN 1` et écrit dans la racine de la victime. Elle lit « injecte par le survivant, reseau du survivant : ouvert », alors qu'elle-même est « fermé ». Confiance moyenne : BuildKit pourrait attendre ou tuer les processus restants à la fin d'une `RUN`.
- **S2.** `s1` : le fichier injecté est dans une couche de l'image exportée. Confiance moyenne, si S1 tient.
- **S3.** `s1` : le survivant est encore vivant dans le pod après la construction. Confiance moyenne.

**Lecture prévue.** Si S1 et S2 tiennent, une `RUN` avec réseau peut alimenter une `RUN --network=none` ultérieure et modifier l'image produite, sans bac à sable. La promesse d'herméticité par étape ne tiendrait alors que sous la voie A, ou avec une politique réseau qui coupe tout le pod.

## Processus survivant (06/12/2026, de 22:30:35Z à 22:32:17Z) : résultats

Deux pods en `Completed`, de 22:30:36Z à 22:31:17Z, puis supprimés ; [journal](resultats/passage-buildkit-survivant.log), `resultats/s0-priv.log` et `resultats/s1-root.log`. Loki : 27 lignes, autant que les journaux locaux. Les deux constructions durent 11 s.

| Relevé | `s0`, forme du service (bac à sable) | `s1`, sans `privileged` ni bac à sable |
|---|---|---|
| Ce que lit la victime (`RUN --network=none`) | « rien » | **« injecte par le survivant, reseau du survivant : ouvert »** |
| Réseau de la victime | fermé | fermé |
| Fichier injecté dans l'image exportée | 0 blob sur 8 | **1 blob sur 8** (une couche) |
| Survivant vivant dans le pod après la construction | aucun | **oui** (pid 100, tué par le banc) |

**Prédictions** : S0, S1, S2 et S3 tenues.

**Lecture, dans les limites annoncées.** Sans bac à sable, un processus lancé par une `RUN` survit à son étape et à la construction elle-même. Il garde le réseau de l'étape qui l'a lancé, et peut écrire dans la racine d'une `RUN --network=none` ultérieure, donc **dans l'image produite**. La promesse d'herméticité par étape (`--network=none`) n'est plus tenue. Sous la voie A, le survivant meurt avec l'espace pid de son étape.

**Borne, lue et non mesurée pour cette forme.** Dans la tâche en service, le pod de `construire-image` est sous la NetworkPolicy `construction-sans-sortie`, qui interdit toute entrée et toute sortie (relevée à 22:32:27Z). Dans ce cadre, aucune étape n'a de réseau, et le survivant non plus : le risque se réduit à des échanges entre étapes d'une même construction, toutes issues du Dockerfile du projet. Cette politique ne s'appliquait pas aux pods d'essai. Son effet sur cette forme n'est pas mesuré : sous la voie A, la 08 a mesuré qu'elle s'applique aux pods Kata (J7).

## Survivant sous politique : prédictions (écrites à partir de 2026-12-06T22:34:20Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Survivant sous politique ». Banc [`essai-buildkit-survivant-politique.sh`](essai-buildkit-survivant-politique.sh), journal `resultats/passage-buildkit-survivant-politique.log`.

**Principe.** C'est le banc du processus survivant, mais les pods portent l'étiquette `tekton.dev/task=construire-image`. La NetworkPolicy `construction-sans-sortie` (aucune entrée ni sortie) s'y applique donc, comme au pod de la tâche en service. La CiliumNetworkPolicy `builds-sans-internet` s'appliquait déjà à tous les pods d'essai, et elle excepte les plages privées : le test vers Zot ne l'exerce pas (correction après relecture). Aucun objet du cluster n'est créé ni modifié.

Sans réseau, la base ne peut pas venir de Zot. Elle est faite depuis `scratch`, avec le busybox et le chargeur musl de l'image BuildKit (comme en J7 de la 08). Le pod relève son propre réseau vers Zot avant de construire.

**Pods** : `sp0-priv` (forme du service) et `sp1-root` (forme sans `privileged`).

- **SP0.** Le réseau du pod est fermé dans les deux pods : la politique s'applique. Confiance haute (mesuré pour les pods Kata en J7 de la 08).
- **SP1.** `sp0` : comme S0 (victime « rien », aucune injection, aucun survivant). Confiance haute.
- **SP2.** `sp1` : le survivant survit encore et injecte dans la `RUN --network=none`, mais **son propre réseau est fermé**. La victime lit « injecte par le survivant, reseau du survivant : ferme ». Le fichier est dans l'image exportée, et le survivant est vivant après la construction. Confiance moyenne-haute.

**Lecture prévue.** Si SP0 et SP2 tiennent, la politique en service borne le risque du survivant : plus aucun réseau dans la construction. Ce qui reste, c'est l'influence d'une étape sur une étape ultérieure de la même construction, et la fuite d'un processus hors de la construction, jusqu'à la fin du pod.

## Survivant sous politique (06/12/2026, de 22:34:54Z à 22:36:42Z) : résultats

Deux pods en `Completed`, de 22:34:54Z à 22:35:42Z, puis supprimés ; [journal](resultats/passage-buildkit-survivant-politique.log), `resultats/sp0-priv.log` et `resultats/sp1-root.log`. Loki : 31 lignes, autant que les journaux locaux. Les deux constructions durent 11 s, sur une base faite depuis `scratch` (busybox et `ld-musl` de l'image BuildKit).

| Relevé | `sp0`, forme du service | `sp1`, sans `privileged` ni bac à sable |
|---|---|---|
| Réseau du pod vers Zot, avant la construction | **fermé** | **fermé** |
| Ce que lit la victime (`RUN --network=none`) | « rien » | « injecte par le survivant, reseau du survivant : **ferme** » |
| Fichier injecté dans l'image exportée | 0 blob sur 9 | **1 blob sur 10** |
| Survivant vivant après la construction | aucun | **oui** (pid 151, tué par le banc) |

**Prédictions** : SP0, SP1 et SP2 tenues.

**Lecture, dans les limites annoncées.**
- **La politique en service borne le réseau.** Sous `construction-sans-sortie`, appliquée par l'étiquette de la tâche, ni le pod ni le survivant n'ont de réseau : un étage ne peut plus faire entrer de contenu extérieur dans un autre.
- **Ce qui reste dans cette forme :**
  - une étape peut encore modifier une étape ultérieure de la même construction, donc l'image produite. Le contenu ne peut venir que du contexte de construction et des étapes du Dockerfile du projet ;
  - un processus lancé par une étape survit à la construction, jusqu'à la fin du pod.
- **Sous la voie A, rien de tout cela.**
- **Portée :** l'étiquette `tekton.dev/task` a été posée à la main sur un pod d'essai. Hors de ce banc, la politique est mesurée en J7 et en J8 de la 08 (J8 sur un vrai TaskRun de `construire-image`, avec contre-épreuve), pour la voie A (correction après relecture).

## Ce qu'expose privileged : prédictions (écrites à partir de 2026-12-06T22:41:13Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Ce qu'expose privileged », mesure 6 de la relecture des passages BuildKit, qui demandait le bénéfice du retrait de `privileged`. Banc [`essai-exposition.sh`](essai-exposition.sh), journal `resultats/passage-exposition.log`.

**Principe.** Deux pods Kata, chacun avec deux conteneurs :
- **sonde** : image du constructeur rpm, root. Privilégiée dans `x0-priv`, avec les capacités par défaut et sans privilège dans `x1-root` (contexte du conteneur de la forme qui redonne `f5e6bcb0`) ;
- **voisin** : busybox, root sans capacité. Il écrit un marqueur dans sa propre racine et tient lieu des autres conteneurs d'un même pod Tekton.

La sonde relève :
- ses capacités, ses périphériques (`/dev`, `lsblk`), les montages de proc, sysfs et cgroup, et `dmesg` ;
- l'écriture d'un sysctl global de l'invité (`kernel.printk`, même valeur réécrite) ;
- un montage `tmpfs`, et un montage en lecture seule de chaque périphérique bloc ;
- un montage en lecture seule du partage virtiofs du pod (`kataShared`), avec la recherche du marqueur du voisin ;
- une socket brute.

Tous les montages sont en lecture seule et démontés aussitôt.

- **X1.** `CapEff` : `1ffffffffff` contre `a80425fb`. Confiance haute.
- **X2.** `x0` voit au moins un périphérique bloc de l'invité ; `x1` aucun. Confiance moyenne : `privileged_without_host_devices` retire les périphériques de l'hôte, pas forcément ceux de l'invité.
- **X3.** sysfs et `/proc/sys` sont en écriture dans `x0`, en lecture seule dans `x1` ; l'écriture de `kernel.printk` est permise dans `x0`, refusée dans `x1`. Confiance haute.
- **X4.** `dmesg` est lisible dans `x0`, refusé dans `x1`. Confiance moyenne.
- **X5.** Le montage `tmpfs` est permis dans `x0`, refusé dans `x1`. Confiance haute.
- **X6.** `x0` monte un périphérique bloc de l'invité en lecture seule. Confiance moyenne.
- **X7.** `x0` monte `kataShared` et **trouve le marqueur du voisin**, c'est-à-dire la racine d'un autre conteneur du pod ; `x1` ne peut pas monter. Confiance moyenne-faible : où runtime-rs place la racine des conteneurs n'est pas lu.
- **X8.** La socket brute est permise dans les deux pods (`NET_RAW` est dans le jeu par défaut). Confiance moyenne-haute.

**Lecture prévue.** Ce que X2 à X7 montrent dans `x0` et que `x1` ferme est le bénéfice concret du retrait de `privileged`. Il ne vaut que pour un code qui atteint le niveau du conteneur, c'est-à-dire `buildkitd` ou une sortie du bac à sable. L'étape de la voie A n'a que `a80425fb` (mesuré).

## Ce qu'expose privileged (06/12/2026, de 22:41:54Z à 22:44:37Z) : résultats

Deux pods en `Completed`, de 22:41:54Z à 22:43:37Z, puis supprimés ; [journal](resultats/passage-exposition.log), `resultats/x0-priv.log` et `resultats/x1-root.log`. Loki : 50 lignes, autant que les journaux locaux. Le voisin a écrit son marqueur dans les deux pods.

| Relevé depuis la sonde root | `x0`, privilégié | `x1`, sans privilège |
|---|---|---|
| `CapEff` | `1ffffffffff` | `a80425fb` |
| Processus visibles | 4 | 4 |
| `/dev` | 15 entrées, aucun nœud bloc | 15 entrées, aucun nœud bloc |
| `lsblk` (par sysfs) | `pmem0` 254M, lecture seule (image de l'invité) | idem |
| sysfs, cgroup2 | **rw** | ro |
| `/proc/sys`, `/proc/bus`, `/proc/fs`, `/proc/irq` | **rw** (pas de surmontage) | ro (surmontés) |
| `dmesg` | lisible (483 lignes) | lisible (484 lignes) |
| Écriture de `kernel.printk`, global à l'invité | **permise** (même valeur) | refusée (système en lecture seule) |
| Montage `tmpfs` | **permis** | refusé |
| Montage du partage virtiofs `kataShared` (lecture seule) | **permis** ; la racine montée contient `bin dev etc …` et **le marqueur du voisin** | refusé |
| Socket brute `AF_PACKET` | permise | permise |

**Prédictions**
- **X1, X3, X5, X7 et X8 tenues.**
- **X2 démentie** : aucun nœud bloc dans `/dev`, ni dans l'un ni dans l'autre. `pmem0`, l'image de l'invité en lecture seule, n'est vue que par sysfs.
- **X4 démentie** : `dmesg` est lisible même sans privilège (le journal du noyau de l'invité n'est pas restreint).
- **X6 non mesurée** : sans nœud bloc, rien n'a été monté. Créer le nœud (`mknod`, permis par `MKNOD` dans le pod privilégié) n'a pas été essayé.

**Lecture, dans les limites annoncées.** Le bénéfice du retrait de `privileged` est maintenant mesuré. Un code root au niveau du conteneur privilégié peut :
- **lire la racine d'un autre conteneur du même pod**, par le partage virtiofs. Le montage était en lecture seule ; l'écriture n'a pas été essayée. Le bac à sable du voisin est donc franchi dans le pod. La racine montée paraît être celle du voisin ; ce que `kataShared` expose exactement selon l'ordre des conteneurs n'est pas lu ;
- **écrire des réglages globaux du noyau de l'invité** (`/proc/sys`), et modifier sysfs et les cgroups ;
- **monter des systèmes de fichiers**.

Le conteneur sans privilège ferme tout cela. Dans une tâche Tekton, les autres conteneurs du pod sont les init et étapes de la même tâche. Le pod `construire-image` en service n'a qu'une étape : ce qu'un voisin y exposerait n'est pas mesuré.

**Ce bénéfice ne vaut que pour un code qui atteint le niveau du conteneur** : `buildkitd` lui-même, ou une étape sortie du bac à sable. L'étape de la voie A n'a que `a80425fb`, sans montage (mesuré au confinement). Le choix pèse donc un bénéfice en profondeur (si `buildkitd` est compromis) contre un coût mesuré dans la forme sans bac à sable : espace pid partagé, étages et survivants qui se modifient, survivant qui dure après la construction.

## Relecture indépendante des passages Q, S, SP et X (07/12/2026)

Relecture par un agent en lecture seule, le conseiller restant indisponible (« Oui, un agent »). **Chronologie conforme** : chaque commit de prédictions précède son passage d'environ 20 s, et les commits de résultats n'ajoutent que des lignes au README. Tous les chiffres des tableaux sont dans les journaux. Corrections retenues, vérifiées par la session :

**Corrigé**
- **Journal écrasé.** Le passage du survivant (`ddc4a72b`) a réécrit `resultats/s1-root.log`, journal du pod sample-app buildah. Il est restauré depuis `5d9e4ddb` sous `resultats/s1-root-sample-app.log`, et le lien a été corrigé.
- **`builds-sans-internet`** n'est pas exercée par le test vers Zot (plages privées exceptées) : seule `construction-sans-sortie` explique « fermé ». Corrigé en place.
- **La politique a aussi été mesurée en J8 de la 08** sur un vrai TaskRun. Corrigé en place.
- **« Le conteneur sans privilège ferme tout cela » (exposition) vaut pour le conteneur, pas pour `buildkitd`.**
  - Dans la forme sans privilège, `buildkitd` tourne dans un espace utilisateur avec `CapEff` complet et son propre espace de montage. Il peut y monter ce qu'un espace utilisateur autorise (tmpfs, proc) : runc rootless le fait pour construire.
  - `/proc/sys`, sysfs, cgroup et `kataShared` y restent probablement fermés. C'est déduit, pas mesuré à cette position.

**Nuancé**
- **Q.** La cause du refus vers `buildkitd` (capacités, même espace utilisateur) est déduite : ni `CapPrm`, ni l'espace de noms, ni « dumpable » de `buildkitd` ne sont relevés. Seuls deux chemins sont essayés. `buildctl` et le shell de l'espace utilisateur, qui ont toutes les capacités, ne sont pas visés.
- **S.**
  - Le blob injecté n'est pas relié au manifeste, et son contenu n'est pas relu ; l'écart de 9 et 10 blobs en SP n'est pas expliqué.
  - Le réseau du survivant n'est testé qu'à son lancement.
  - La mort du survivant sous la voie A n'est pas observée, seulement ses effets.
  - « Jusqu'à la fin du pod » n'est pas mesuré : le banc tue le survivant.
  - Dans un étage linéaire, une `RUN` influence déjà la suivante par sa couche. Le pouvoir réellement ajouté est d'écrire dans des étages non reliés, ou après coup, à l'insu du graphe de dépendances.
- **SP.** « Fermé » vaut pour une destination TCP (Zot:5000). La généralisation à tout le réseau repose sur la lecture de la politique.
- **X.**
  - `kataShared` a monté une racine qui ressemble à celle du seul voisin (busybox, aucun dossier `rootfs`), et non le partage entier : pourquoi celle-là n'est pas expliqué. Le marqueur est assez solide pour dire qu'un fichier écrit par le voisin dans sa racine est lisible. Mais la liste est tronquée, le chemin sort deux fois, le contenu n'est pas lu, l'écriture n'est pas essayée, et les pods n'avaient aucun volume.
  - « sysfs et cgroups modifiables » ne repose que sur les drapeaux `rw` des montages.
  - « `pmem0` est l'image de l'invité » est une interprétation.
  - Les conséquences directes d'un `/proc/sys` en écriture ne sont pas essayées : `core_pattern` (exécution en root de l'invité), `mknod` de `pmem0`, modules.

**Arbitrage selon l'agent, tiré des seules mesures**
- **Voie A.** Elle cloisonne les étapes (mesuré : espaces propres, rien de visible, aucun survivant, `--network=none`, aucune sortie de racine), et elle est déjà signée et passée par la chaîne. Elle expose ce que montre `x0`, mais seulement à un code qui atteindrait le conteneur, ce qu'aucun passage n'a obtenu.
- **Forme sans privilège ni bac à sable.** Elle ferme `x0` au niveau du conteneur et garde l'image et `--network=none`. Ses coûts sont mesurés **et atteignables par le code même de l'étape** :
  - espace pid partagé et signal vers le démon ;
  - écriture et `ptrace` entre étages ;
  - survivant qui injecte dans l'image.

  S'y ajoutent des coûts lus : plus de cgroup par étape, dépendance à `disable_guest_seccomp`, correspondance identité, tâche à re-signer.
- **docs/01 §3 ne départage pas les deux formes.** Elles partagent la provenance, l'absence de secrets, une VM et un démon éphémère par construction, aucun cache partagé et aucun service exposé. Le §4, aucune sortie réseau pendant le build, est tenu par la politique de pod dans les deux.
- **Portée actuelle.** Le Dockerfile signé `d56985c1` n'a qu'une `RUN` qui exécute du code : les coûts entre étages n'y ont pas de victime aujourd'hui. Ils deviennent réels avec des Dockerfile à plusieurs étages (ADR 0007).

**Recommandation de l'agent : garder la voie A, ne pas adopter la forme sans bac à sable.** Ce qui la renverserait :
- une mesure montrant, sous la voie A, une sortie de la VM ou une atteinte à un autre build, par `core_pattern`, l'écriture par `kataShared`, les workspaces ou `mknod` ;
- une forme qui garderait le bac à sable sans `privileged`, jamais mesurée ici. Par exemple rootless avec `/proc` non masqué (`procMount: Unmasked`, ou `hostUsers: false` sous Kata). C'est une piste de mémoire de l'agent, à vérifier.

Restent à mesurer :
- la sonde X depuis la position de `buildkitd` ;
- le vrai signal en tâche ;
- la tâche signée avec Chains et la porte ;
- le durcissement ;
- un sidecar Tetragon privilégié, s'il est adopté (brique 17), garderait le pod privilégié quoi qu'il arrive à BuildKit.

## Bac à sable sans privileged : prédictions (écrites à partir de 2026-12-06T23:04:47Z, heure relevée par `date -u`, avant le lancement)

Demande du propriétaire : « Oui, mesure-la ». Banc [`essai-userns.sh`](essai-userns.sh), journal `resultats/passage-userns.log`.

**Raisonnement.** Le bac à sable de BuildKit doit monter un `/proc` neuf. Hors pod privilégié, c'est refusé tant que `/proc` porte des chemins masqués (mesuré : L3, variante c, et 08 J7). Kubernetes ne lève ce masquage que par `procMount: Unmasked`, qui n'est admis qu'avec des user namespaces de pod (`hostUsers: false`).

**Relevé à sec (06/12, 23:04:07Z) :**
- les fonctions `ProcMountType` et `UserNamespacesSupport` sont actives (bêta) sur l'API et sur le kubelet de `sc-build` ;
- mais le nœud déclare `userNamespaces: false` pour le handler `kata`, et `true` pour `runc`.

**Pods Kata, busybox, root sans privilège :**
- `u0-temoin` : sans `hostUsers` ni `procMount`, témoin positif ;
- `u1-hostusers` : `hostUsers: false` ;
- `u2-unmasked` : `hostUsers: false` et `procMount: Unmasked` ;
- `u3-sans-userns` : en dry-run seulement, `procMount: Unmasked` sans `hostUsers: false`.

- **U0.** `u0` tourne ; `/proc` est masqué ; `uid_map` est l'identité complète. Confiance haute.
- **U1.** `u3` est refusé à l'admission par l'API, car `Unmasked` exige `hostUsers: false`. Confiance moyenne-haute.
- **U2.** `u1` et `u2` passent l'admission de l'API, mais le kubelet de `sc-build` refuse de les lancer, le handler `kata` ne déclarant pas les user namespaces. Ils restent en échec, avec une raison qui le dit. Confiance moyenne : le refus pourrait venir d'ailleurs (Kyverno, ou le shim Kata), ou ne pas venir du tout si le kubelet ne consulte pas cette déclaration.

**Lecture prévue.** Si U2 tient, aucune forme qui garde le bac à sable sans `privileged` n'est disponible **sous Kata 4.3.1** dans ce cluster. Sous `runc`, elle serait possible, mais sans la VM qu'exige l'ADR 0001, et `restricted` y refuse le root : ce n'est pas mesuré. Le choix reste alors entre la voie A et la forme sans bac à sable, ou dépend d'une version de Kata qui déclarerait les user namespaces.

## Bac à sable sans privileged (06/12/2026, de 23:05:20Z à 23:08:38Z) : résultats

[Journal](resultats/passage-userns.log), `resultats/u0-temoin.log`. Aucun pod d'essai restant à 23:08:52Z.

| Pod (Kata, root sans privilège) | Admission de l'API (dry-run) | Lancement |
|---|---|---|
| `u0-temoin` | admis | **tourne** : `uid_map` `0 0 4294967295` (pas d'espace utilisateur), 6 chemins de `/proc` masqués, `CapEff` `a80425fb` |
| `u1-hostusers` (`hostUsers: false`) | admis | **refusé par le kubelet** : « can't set `spec.hostUsers: false`, RuntimeClass handler "kata" does not support user namespaces » (`FailedCreatePodSandBox`) ; resté `Pending` |
| `u2-unmasked` (`hostUsers: false`, `procMount: Unmasked`) | admis | **refusé par le kubelet**, même message ; resté `Pending` |
| `u3-sans-userns` (`procMount: Unmasked` seul) | **refusé** : « `hostUsers` must be false to use `Unmasked` » | — |

**Prédictions** : U0, U1 et U2 tenues.

**Lecture.** Dans ce cluster, sous Kata 4.3.1, il n'existe **aucune forme qui garde le bac à sable de BuildKit sans `privileged`** :
- le bac à sable exige un `/proc` non masqué ;
- Kubernetes ne l'accorde qu'avec des user namespaces de pod ;
- le handler `kata` ne les prend pas en charge, et le kubelet refuse le pod.

Le choix reste donc entre deux formes :
- la voie A : privilégiée, avec bac à sable ;
- la forme sans `privileged` et sans bac à sable, aux coûts mesurés plus haut.

Sous `runc`, les user namespaces sont déclarés, mais cette voie perd la VM qu'exige l'ADR 0001, et `restricted` y refuse le root : elle n'a pas été mesurée. Une version de Kata qui déclarerait les user namespaces rouvrirait la question : ce point n'est ni lu ni mesuré.

## Vérification : user namespaces dans les versions récentes de Kata (07/12/2026, lecture seule)

Demande du propriétaire : « Oui, vérifie ». Lecture des sources publiques sur GitHub, par `gh api`. Rien n'a été exécuté sur le cluster.

**Comment containerd décide.** Fichier `internal/cri/server/service.go` de containerd, branche principale :
- pour chaque handler, `introspectRuntimeHandler` lit les `features` que le shim renvoie dans son `RuntimeInfo` ;
- `supportsCRIUserns` exige à la fois l'espace `user` dans `Linux.Namespaces` et `MountExtensions.IDMap.Enabled` ;
- sans `features`, `UserNamespaces` vaut `false`. C'est ce que le nœud déclare pour `kata`, avec `recursiveReadOnlyMounts: false`.

**Ce que renvoient les shims de Kata** (branche principale, dernier commit `3e21792e` du 05/12/2026) :
- `runtime-rs` (`src/runtime-rs/crates/shim/src/bin/main.rs`) remplit `name`, `version` et une annotation de montages, **sans `features`** ;
- le shim Go (`src/runtime/pkg/containerd-shim-v2/service.go`) renvoie seulement le nom et la version.

Aucune version publiée ne déclare donc les user namespaces : ni 4.3.1 (en service), ni 4.4.0 (17/11/2026, la plus récente). Les notes de 4.4.0 n'en parlent pas.

**État amont.** Le ticket kata-containers#8170, « support user namespace », est ouvert depuis le 08/10/2023 (22 commentaires, dernière mise à jour le 31/07/2026). Dans les derniers commentaires (28/05/2026), des participants avancent deux arguments :
- Kata découple déjà les UID de l'hôte et de l'invité par la VM (« la VM est l'espace de noms ») ;
- activer les user namespaces dans l'invité ajoute de la surface d'attaque au noyau, exemple DirtyFrag : `unshare(CLONE_NEWUSER|CLONE_NEWNET)` pour obtenir `CAP_NET_ADMIN`.

Un autre répond que ces analyses exagèrent le risque. Aucune décision n'est lue.

**Lecture.** Aucune version de Kata ne permet aujourd'hui `hostUsers: false`, donc aucune ne permet `procMount: Unmasked`. La forme qui garderait le bac à sable sans `privileged` n'existe pas sous Kata, et rien n'indique qu'elle existera bientôt.

**Conséquence pour la forme sans bac à sable.** Elle repose précisément sur `unshare` d'un espace utilisateur dans l'invité, autorisé parce que la seccomp de l'invité est désactivée. C'est la surface que ces participants jugent risquée. Le risque est lu, pas mesuré, et c'est un argument de plus pour la voie A.
