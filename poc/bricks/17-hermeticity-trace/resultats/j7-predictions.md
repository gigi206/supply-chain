# Brique 17, J7 : Tetragon dans l'invité Kata, sous le noyau d'essai, dans `kube-system` (prédictions écrites avant la question)

Écrites le 04/12/2026, après J6, avant toute requête au cluster ou aux VM. Commitées avant la question (`3c94d1a4`), puis retouchées après relecture du conseiller, avant la question (politique chargée après le démarrage, douze marqueurs, taille de la VM, jumeau sous deux formes, retrait par ensembles).

Objet : mesurer ce que voit Tetragon v1.8.0 quand il tourne **dans la VM de Kata**, sous le noyau `-debug` (BTF, kprobes), dans un pod **sans aucun champ `host*`**, seule forme admissible en service sous `kata` (`pods-isolation`, lignes 96 à 99). Variante `kube-system` (23:25:09Z) et image par archive sur `sc-build` (23:50:02Z), choisies par le propriétaire. Aucune politique n'est changée, rien n'est écrit dans Zot.

## Lectures locales faites pour ces prédictions (sans réseau ni ssh)

- **Image (archive de J6, extraite dans un dossier neuf sous `~/.cache`, rien exécuté, extraction effacée)** :
  - point d'entrée `/usr/bin/tetragon`, aucun `User` (root), aucun `Cmd` ;
  - l'image contient un shell (`/bin/busybox` et `/bin/bash`), `tetra`, `bpftool`, `gops`, les objets BPF sous `/var/lib/tetragon/`, et les dossiers `/etc/tetragon/tetragon.conf.d/` et `/etc/tetragon/tetragon.tp.d/` ;
  - parmi les objets BPF : `bpf_execve_event*.o`, `bpf_fork*.o`, `bpf_exit*.o`, `bpf_generic_kprobe*.o`, `bpf_generic_tracepoint*.o` ;
  - dans le binaire (`strings`, sans exécution) : les options `tracing-policy-dir`, `export-filename`, `export-file-perm`, `enable-k8s-api`, `enable-cri`, `procfs`, `bpf-lib`, `server-address`, `health-server-address`, `gops-address`, l'aide « Directory from where to load Tracing Policies » et la fonction `CheckOrMountFS` (montage de bpffs). Leurs valeurs par défaut ne sont pas lues, sauf `--procfs` (`/proc/`, J5).
- **Noyau `-debug`** ([`j2-noyau-debug.log`](j2-noyau-debug.log)) : `CONFIG_KPROBES=y`, `CONFIG_KPROBE_EVENTS=y`, `CONFIG_TRACEPOINTS=y`, `CONFIG_FTRACE_SYSCALLS=y`, `CONFIG_BPF_EVENTS=y`, `CONFIG_DEBUG_INFO_BTF=y`, JIT. `CONFIG_BPF_LSM` et `CONFIG_BPF_KPROBE_OVERRIDE` absents (sans effet sur l'observation). Le noyau posé n'a ni kprobes ni BTF.
- **Journaux des pods** : Alloy collecte `/var/log/pods/*/*/*.log` de tout nœud, avec les étiquettes `espace`, `pod` et `conteneur` ([`pods.alloy` de la 19b](../../19b-journalisation/config/alloy/noeud/pods.alloy)). Un pod de `kube-system` y entre comme les autres : ce que Tetragon écrit sur la sortie d'un conteneur est consultable dans Grafana.
- **Politiques d'images** : `images-zot-par-digest` exclut `kube-system` par son `namespaceSelector` ([`durcissement.yaml`](../../08c-durcissement/politiques/kyverno/durcissement.yaml), lignes 33 à 60 ; action `Audit` dans le fichier, `Deny` en service d'après le README, à relire). Les ImageValidatingPolicy en service ne sont pas lues.
- **Taille de la VM** : la configuration d'essai est celle de l'archive (seule la ligne `kernel` change, J4) ; elle a `static_sandbox_resource_mgmt = true`, `default_memory = 2048`, `default_vcpus = 1` (lecture de l'archive du cache de la 08, sans extraction sur disque). J4 a lu 188 356 kB de `MemTotal` sous le `-debug` pour une limite de 256Mi : la VM suit les limites du pod.
- **Relevés planifiés** : aucun script de la 07a ni de la 20 n'énumère les images des pods de tous les espaces (`git grep`) ; l'image de `quay.io` n'entrerait dans aucun relevé connu.
- **`imagePullPolicy: Never`** : seul précédent, le pod `dns` de [`stockage.sh`](../../08-trust-plane/stockage.sh) (ligne 246), qui cite busybox **par étiquette**, image venue de `agent/images`. Un pod qui cite une image **par digest** après un import par `ctr` n'a pas de précédent.

## Ce que J7 ferait, s'il est accordé

Le script exige `DISTRO=rke2`. Il reprend la pose et le retrait de J4 ([`j4-noyau.sh`](../j4-noyau.sh)), en ajoutant l'import et le retrait de l'image. Tout KO rend un code non nul (Loki illisible compris), et le retrait tourne toujours une fois la pose commencée.

1. **Avant tout ssh** :
   - lectures préalables : les trois nœuds `Ready` ; Grafana répond à une requête de comptage de `{espace="kube-system"}` sur une heure (compte auditeur, corps jamais affiché), ce qui tranche la collecte de `kube-system` avant tout ssh ; sinon arrêt, puisque J4 est resté aveugle sur ce point ; ImageValidatingPolicy en service et action d'`images-zot-par-digest` ;
   - pod de contrôle restreint sous `kata` dans `builds` (comme le pod 1 de J4) ;
   - RuntimeClass `kata-essai` créée, puis quatre dry-runs serveur produits par **la même fonction**, chacun sans puis avec `shareProcessNamespace` (le champ qu'aucune règle lue ne cite) : le pod d'essai dans `kube-system` sous `kata-essai`, et son jumeau dans `builds` sous `kata`, avec pour ses trois conteneurs l'image busybox du vrai Zot de J4 (déjà admise dans `builds`) et le compte `build`. Les différences (espace, RuntimeClass, image, compte de service) sont écrites au journal. Si l'un est refusé, arrêt : RuntimeClass supprimée, aucun ssh.
2. **Pose** (ssh et sudo sur `sc-build`), comme J4 : rattrapage suspendu sans PipelineRun actif ; noyau `-debug` et configuration d'essai dans `/var/lib/kata-essai/` ; fichier d'appoint `kata-essai.toml` ; `rke2-agent` redémarré ; rattrapage repris. **En plus** :
   - ensembles de référence avant l'import : noms d'images, digests des contenus et clés des instantanés de containerd (`ctr -n k8s.io`), snapshotter lu dans `crictl info` ;
   - l'archive est passée par tube dans `/var/lib/kata-essai/`, son sha256 recontrôlé sur l'hôte puis sur la VM (`bf5fbd96…`) ;
   - `ctr -n k8s.io images import` de l'archive (pas `agent/images`, qui demanderait un redémarrage de plus) ;
   - contrôles avant tout pod : `ctr images ls` rend les deux noms (étiquette et digest), `crictl inspecti quay.io/cilium/tetragon@sha256:ecd2dc7d…` trouve l'image. Sinon, arrêt et retrait.
3. **Mesure**, deux pods l'un après l'autre, dans `kube-system`, sous `kata-essai`, sur `sc-build` :
   - **forme commune** : aucun champ `host*`, aucun volume `hostPath`, `automountServiceAccountToken: false`, `enableServiceLinks: false`, limites sur chaque conteneur, placement `zone=build` (porté par la RuntimeClass), `restartPolicy: Never` ;
   - **conteneur `tetragon`** : `quay.io/cilium/tetragon@sha256:ecd2dc7d…`, `imagePullPolicy: Never`, **privilégié** (admis sous `kata` par `pods-isolation`), limites 1 CPU et 1Gi. Il lance `tetragon --enable-k8s-api=false --enable-cri=false --export-filename=/var/run/tetragon/tetragon.log --export-file-perm=644`, **sans politique** : un refus de la politique ne doit pas se confondre avec un échec de démarrage. Le dossier d'export est un `emptyDir`. Le script attend que `tetra status` réponde (`kubectl exec`, 120 s au plus), puis charge une politique `tcp_connect` (kprobe) par `tetra tracingpolicy add`, et journalise son code de retour et l'heure. **Le texte de cette politique vient de la mémoire de la session, pas d'une source lue.** Aucun objet de plus dans le cluster (ni ConfigMap, ni TracingPolicy) ;
   - **conteneur `temoin`** : busybox du vrai Zot par digest (celle de J4), uid 65532, aucune capacité, seccomp `RuntimeDefault`, limites 100m et 64Mi. Il écrit son PID, `nproc`, `MemTotal` et, si `/proc/config.gz` existe, les lignes kprobes et BPF du noyau. Il attend 20 s, puis, **douze fois** à 10 s d'intervalle : il construit un marqueur à l'exécution (absent du texte du pod), l'écrit avec l'heure sur sa sortie, lance `/bin/busybox echo <marqueur>` en processus fils et écrit le PID du fils, puis tente une connexion sur la boucle locale (`/bin/busybox nc -w 1 127.0.0.1 9`, refusée) et écrit le code de retour de `nc`, pour qu'une applet absente ne se lise pas comme une connexion non vue ;
   - **conteneur `lecteur`** : busybox du vrai Zot, uid 65532, limites 100m et 64Mi, qui recopie le fichier d'export sur sa sortie (`tail -F`). Les événements partent ainsi dans Loki, étiquetés `conteneur="lecteur"` ;
   - **pod 1** sans `shareProcessNamespace`, **pod 2** avec ;
   - **fenêtre** close par la fin du témoin, bornée à 240 s après le démarrage (Tetragon ne se termine pas), puis lecture de l'état de chaque conteneur (raison et code, jamais le message des Events), des sorties, de la mémoire de la VM (`MemTotal` lu par le témoin), puis suppression du pod avec attente. Les sorties brutes restent dans `~/.cache`, effacées après ; le journal garde des comptes et les champs utiles des événements retenus, adresses masquées ;
   - **comptage dans Loki** par `conteneur` (`lecteur` et `temoin`), sous le compte auditeur de Grafana.
4. **Retrait** : pods supprimés avec attente, avant la suspension du rattrapage (qui refuse tant qu'un pod hors DaemonSet tourne sur `sc-build`), sur le chemin d'échec aussi ; `ctr images rm --sync` des deux noms ; comparaison d'**ensembles**, pas de comptes (le rattrapage reprend après la pose et peut faire bouger les comptes globaux) : les noms, contenus et instantanés apparus entre avant et après l'import, dont probablement l'index annoté de l'archive, hors des 15 blobs, doivent tous être absents ; puis le retrait de J4 (fichier d'appoint et dossier d'essai effacés, `rke2-agent` redémarré, RuntimeClass supprimée, section `kata` et `/opt/kata` comparés), et un pod de contrôle restreint sous `kata`, sans BTF.

**Durée et lancement** : J4 a pris 4 min ; J7 ajoute l'import et deux fenêtres, soit environ 15 min estimées. Le script sera lancé en arrière-plan, son code de sortie écrit dans un fichier, avec un piège INT et TERM qui joue le retrait.

**Comment l'événement est jugé** : par égalité. Un exec compte s'il a le binaire `/bin/busybox` et les arguments `echo <marqueur>` exactement, pour un marqueur écrit par le témoin. Une connexion compte si c'est un événement de kprobe `tcp_connect` dont le processus a les arguments `nc -w 1 127.0.0.1 9`. Le **rattachement** (PID, parent, conteneur, pod) est relevé à part : `shareProcessNamespace` ne donne pas l'espace PID racine de l'invité, et sans l'API de Kubernetes le champ du pod doit manquer.

## Prédictions

| N° | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| R1 | Les deux dry-runs sont admis : le pod d'essai dans `kube-system` sous `kata-essai`, et son jumeau dans `builds` sous `kata` ; aucune ImageValidatingPolicy en service ne vise ces images | moyenne | étape `avant` |
| R2 | `ctr images import` réussit ; `ctr images ls` rend les deux noms et `crictl inspecti` trouve l'image par digest ; le snapshotter lu est `overlayfs` | moyenne | étape `pose` |
| R3 | Le conteneur `tetragon` démarre sans tirage : aucune raison `ErrImageNeverPull` ni `ImagePullBackOff` | moyenne (sans précédent par digest) | étape `mesure` |
| R4 | **Niveau 1** : Tetragon démarre et charge ses sondes de base dans l'invité (bpffs monté par lui-même), `tetra status` répond, et l'agent reste en marche pendant la fenêtre, dans les deux pods | moyenne à faible | état du conteneur, nombre de lignes d'erreur de son journal |
| R5 | **Niveau 2** : dans le pod 1, **au moins un** marqueur est vu à l'identique (binaire et arguments égaux) ; le rang du premier vu et le compte sur douze sont notés, et tous les marqueurs lancés après la réponse de `tetra status` sont vus | moyenne (si R4) | événements recopiés par `lecteur` |
| R6 | **Niveau 3** : `tetra tracingpolicy add` rend 0, et au moins une connexion lancée après le chargement est vue (code de `nc` non nul : connexion refusée, applet présente) | moyenne (si R4) | code du chargement, événements de kprobe |
| R7 | **Rattachement** : sans l'API, aucun champ de pod. Le PID rapporté diffère du PID écrit par le témoin dans les deux pods (espace PID de l'invité contre celui du bac à sable). Le parent est connu (le `sh` du témoin) | faible | champs des événements retenus |
| R8 | Pod 2 (avec `shareProcessNamespace`) : mêmes comptes que le pod 1 pour R5 et R6 ; le partage ne change pas la vue de Tetragon, qui passe par le noyau | moyenne | comparaison des deux pods |
| R9 | Les événements et les marqueurs sont comptés dans Loki, par Grafana, pour `lecteur` et `temoin` (au moins une ligne chacun, dans les deux pods). Cela tranche aussi P8 de J4 pour un pod de `kube-system` | moyenne | comptage dans Loki |
| R10 | `/proc/config.gz` est absent dans l'invité | faible | sortie du témoin |
| R10b | La VM suit les limites (1Gi + 64Mi + 64Mi = 1152Mi) : `MemTotal` lu par le témoin entre 1 050 000 et 1 180 000 kB, contre 188 356 kB pour 256Mi à J4 ; `nproc` rend 2 (1,2 CPU de limites, arrondi au-dessus) | faible | sortie du témoin |
| R11 | Retrait complet : aucun nom, contenu ni instantané apparu à l'import ne reste, handler et RuntimeClass `kata-essai` absents, dossier d'essai effacé, section `kata` identique, `/opt/kata` conforme, pod de contrôle sous `kata` sans BTF | haute | étape `retrait` |
| R12 | Chaque redémarrage de `rke2-agent` se fait sans PipelineRun actif, et `sc-build` revient `Ready` en moins de 180 s | moyenne | étapes `pose` et `retrait` |

**Branches d'échec, fixées d'avance**
- R1 refusée : arrêt avant tout ssh, RuntimeClass supprimée. Rien n'est élargi.
- R2 en écart (un nom manque, ou `crictl` ne voit pas l'image) : arrêt avant tout pod, retrait.
- R3 en écart (`ErrImageNeverPull`) : pas de second pod, retrait. Le constat dit que l'import par `ctr` ne suffit pas pour un pod cité par digest.
- R4 en écart : `OOMKilled` (code 137) est séparé d'un échec de chargement des sondes. Le journal de Tetragon garde ses lignes d'erreur (masquées), le second pod est quand même lancé (le partage d'espace PID ne devrait rien changer au chargement, c'est une mesure), puis retrait. Le point 2 reviendrait au propriétaire.
- R6 en écart avec R4 tenue (politique refusée) : l'agent continue ; le niveau 3 est rapporté seul, sans toucher aux niveaux 1 et 2.
- R5 en écart avec R4 tenue : c'est l'inconnue décisive. Le constat est rapporté tel quel, sans conclusion sur une autre forme.

## Ce que J7 ne mesure pas

- un build sous `kata-essai`, ni l'une des cinq tâches ;
- la signature de la trace ni le prédicat `runtime-trace` (le seuil) ;
- Tetragon sous le noyau posé de `kata` (sans BTF ni kprobes, il n'y a rien à mesurer) ;
- `pods-isolation` et l'exemption Pod Security : intouchées ;
- la reproductibilité de l'archive.

## Accords nommés que la question demandera

ssh et sudo sur `sc-build` ; `kubectl exec` dans le conteneur `tetragon` (`tetra status`, chargement de la politique) ; fichier d'appoint `kata-essai.toml` et import de l'image dans containerd ; deux redémarrages de `rke2-agent` ; suspension du CronJob `rattrapage` ; RuntimeClass `kata-essai` ; deux pods privilégiés dans `kube-system`, sous `kata-essai` ; deux pods de contrôle dans `builds` ; lectures préalables (`kubectl get nodes`, comptage dans Grafana, politiques en service) ; retrait.

## Résultats (« Lance J7 (Recommandé) », 2026-12-04T09:11:25Z)

Script [`j7-tetragon.sh`](../j7-tetragon.sh) commité avant le passage (`54964642`). Passage de 09:15:18Z à 09:22:59Z, en arrière-plan : `avant`, `pose` et `mesure` au code 0, `retrait` au code 1 (code final 1). Complément du retrait [`j7-retrait-complement.sh`](../j7-retrait-complement.sh), commité avant son passage (`90f3b27e`), de 09:23:57Z à 09:23:58Z, code 0. Journaux : [`j7-avant.log`](j7-avant.log), [`j7-pose.log`](j7-pose.log), [`j7-mesure.log`](j7-mesure.log), [`j7-retrait.log`](j7-retrait.log), [`j7-retrait-complement.log`](j7-retrait-complement.log).

**Les trois niveaux sont tenus dans les deux pods** : Tetragon démarre dans l'invité Kata, sans aucun champ `host*`, et voit les douze exécutions du marqueur et les douze connexions, par égalité.

| N° | Verdict | Mesure |
|---|---|---|
| R1 | **En partie** | Les quatre dry-runs sont admis (pod d'essai dans `kube-system` sous `kata-essai` et jumeau dans `builds` sous `kata`, sans puis avec `shareProcessNamespace`). Mais une ImageValidatingPolicy est en service, `horodatage-livraison`, en `Deny` avec le motif `*` : elle n'a pas refusé ces pods ; sa portée (`matchConstraints`) n'est pas lue. `images-zot-par-digest` est en `Deny` |
| R2 | **En partie** | Import par `ctr` réussi, les deux noms présents, `crictl inspecti` trouve l'image par digest (id `sha256:18976367…`). Mais l'import ajoute **un troisième nom**, `sha256:<configuration>`, et le snapshotter n'est pas lu (champ absent de `crictl info` à l'endroit cherché). Ajouts : 3 noms, 14 contenus, 12 instantanés |
| R3 | **Tenue** | Conteneur `tetragon` démarré en 8 s dans les deux pods, sans tirage (`imagePullPolicy: Never`, image citée par digest) |
| R4 | **Tenue** | `tetra status` : « Health Status: running » au premier essai ; aucun redémarrage ; journal de 56 et 52 lignes, une seule erreur dans chaque pod (sonde de fonctionnalité « detect modify return syscall », `__x64_sys_getcpu() is not modifiable`), sans effet sur la suite |
| R5 | **Tenue** | Pod 1 : 12 marqueurs vus sur 12, dès le premier ; pod 2 : 12 sur 12 |
| R6 | **Tenue** | `tetra tracingpolicy add` rend 0 ; 12 événements `tcp_connect` sur 12 pour `/bin/busybox nc -w 1 127.0.0.1 9`, dans chaque pod (code de `nc` : 1, connexion refusée, douze fois) |
| R7 | **En partie** | Aucun champ de pod (sans l'API) ; PID rapporté différent de celui vu dans le pod (242 contre 9 au pod 1, 244 contre 40 au pod 2) ; un champ `docker` (identifiant de conteneur tronqué) est présent. **Mais le parent est faux** : `/usr/bin/tetragon` au pod 1, `/pause` au pod 2, au lieu du `sh` du témoin |
| R8 | **Tenue** | Mêmes comptes dans les deux pods (168 événements, 80 exec, 76 exit, 12 kprobe) ; le partage d'espace PID ne change que le parent rapporté |
| R9 | **Tenue** | Dans Loki, par Grafana : témoin 32 lignes, lecteur 168, tetragon 65 et 61, pour chaque pod. Les journaux d'un pod de `kube-system` sont collectés : P8 de J4 est tranchée pour cet espace. Avant la pose, `{espace="kube-system"}` comptait 3363 lignes sur une heure |
| R10 | **Non tenue** | `/proc/config.gz` est présent dans l'invité : `CONFIG_BPF_SYSCALL=y`, `CONFIG_KPROBES=y`, `CONFIG_DEBUG_INFO_BTF=y` |
| R10b | **Tenue** | `MemTotal` 1 088 636 kB et `nproc` 2 dans les deux pods : la VM suit les limites (1152Mi, 1,2 CPU) |
| R11 | **Non tenue au premier passage, tenue après le complément** | Le retrait n'a ôté que les deux noms prévus ; le troisième nom retenait 14 contenus et 12 instantanés. Après le complément : 0 ajout restant, 79 noms, 221 contenus et 341 instantanés, comme avant l'import. Handler et RuntimeClass `kata-essai` absents, dossier d'essai effacé, section `kata` identique, `/opt/kata` conforme, pod de contrôle sous `kata` sans BTF |
| R12 | **Tenue** | Rattrapage suspendu sans attente aux deux suspensions ; `sc-build` `Ready` 23 s puis 22 s après les redémarrages de `rke2-agent` |

**Autres mesures** : parmi les exec vus figurent `/usr/bin/kata-agent` et `<kernel>` : l'agent voit toute la VM, pas seulement le pod. Exec par binaire au pod 1 : 36 `/bin/date`, 24 `/bin/busybox`, 12 `/bin/sleep`.

**Écarts**
- **Retrait incomplet au premier passage** : le script ne prévoyait que les deux noms de l'archive. Le complément, couvert par l'accord du retrait, a été écrit et commité avant son passage.
- **`$$` dans la commande du témoin** : Kubernetes réduit `$$` à `$` dans `command`. La ligne du PID du témoin affiche « $ », et le marqueur a perdu ce morceau. Il reste bâti à l'exécution (heure et rang) et unique, et le jugement par égalité n'en dépend pas.

*Lectures de la session, non mesurées* :
- **Le parent faux** vient sans doute de ce que Tetragon reconstruit les processus déjà présents à son démarrage par le `/proc` de son propre conteneur (`--procfs`), et non par celui de la racine de l'invité. Un parent né avant l'agent serait alors résolu par un PID qui désigne un autre processus. Un agent démarré avant le build, ou un `/proc` de la racine de l'invité, le corrigerait peut-être ; rien n'est mesuré.
- **Ce que J7 établit pour le point 2** : sous le noyau `-debug`, un Tetragon privilégié, dans le même pod que ce qu'il observe et sans aucun champ `host*`, voit les processus et les connexions de l'invité Kata. En service, il faudrait le noyau `-debug` pour le handler `kata` des cinq tâches, Tetragon en conteneur privilégié de chaque pod de build, son image dans Zot, et la signature de la trace (le seuil), rien de cela n'étant mesuré.

## Additif après relecture du conseiller (après le commit `28cd0fd0`) : relevé hors script, sur les sorties brutes du passage

Lectures locales des sorties brutes gardées dans `~/.cache/supply-chain-poc/17/j7` (aucune requête), annoncées, faites avant leur effacement.

- **Parent, selon l'âge du parent.** Les 12 marqueurs ont le même parent faux dans chaque pod (`/usr/bin/tetragon` au pod 1, `/pause` au pod 2) : leur `sh` est né avant l'agent. En revanche, les processus nés **après** l'agent par `kubectl exec` ont le bon parent : `/bin/cat` a pour parent `/bin/sh` (PID 228 au pod 1, 232 au pod 2), et `tetra` aussi. Le `sh` du `kubectl exec`, lancé par `kata-agent` qui était là avant l'agent, a de nouveau un parent faux. **Le parent est donc faux quand il est né avant le démarrage de Tetragon.** Tetragon l'écrit lui-même : « inode mismatch: procfs does not appear to be host procfs » (un avertissement dans chaque pod).
- **Avertissements de Tetragon** (8 au pod 1, 7 au pod 2), chacun une fois :
  - détection du mode de déploiement et des cgroups en échec, « advanced Cgroups tracking will be disabled » (rattachement aux conteneurs limité) ;
  - procfs qui n'est pas celui de l'hôte (ci-dessus) ;
  - **l'API gRPC de Tetragon écoute en TCP sans TLS ni vérification du client** ; l'avertissement dit que tout utilisateur non privilégié qui a un accès réseau peut modifier sa configuration. Dans un pod de build, le build partagerait l'espace réseau du pod, donc cette API.
- **Portée de `horodatage-livraison`** (lue dans le dépôt, pas dans le cluster) : son `namespaceSelector` ne vise que l'espace `livraison` ([`kyverno-permanent.sh`](../../08-trust-plane/kyverno-permanent.sh), lignes 26 et 45). Cela explique qu'elle n'ait refusé aucun des pods de J7.

*Lecture de la session, non mesurée* : un agent dans la VM où le build est root tend contre « signée hors du build » (README, ligne 67). J7 mesure ce que voit l'agent, pas ce qu'un build root ou un processus du pod peut lui faire ; l'API gRPC ouverte en est un premier exemple lu.

**Archive de J6** : gardée dans `~/.cache/supply-chain-poc/17/j6/tetragon-amd64.tar` (sha256 `bf5fbd96…`). La retélécharger demanderait un nouvel accord nommé, et la suite de la brique en aura sans doute besoin. Le cache de J7 (noyau extrait, sorties brutes, ensembles) est effacé.
