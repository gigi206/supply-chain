# Brique 17, J4 : noyau d'essai sous un handler Kata d'essai (prédictions écrites avant la question)

Objet : première étape de la voie « politiques » (réponse du propriétaire à 2026-12-03T22:17:08Z). Elle dit si le noyau `-debug` livré par l'archive Kata 4.3.1 démarre sous Kata et expose BTF, sans toucher aux politiques ni au handler `kata` des cinq tâches. Si BTF n'apparaît pas, l'essai complet s'arrête là.

Accord : « Lance J4 (Recommandé) », réponse du propriétaire à 2026-12-03T22:21:50Z. Prédictions écrites et commitées avant la question, inchangées ; script [`j4-noyau.sh`](../j4-noyau.sh) écrit après l'accord et commité avant le passage, avec le fichier d'appoint et la RuntimeClass d'essai ([`essai/`](../essai/)). Avant l'accord : J4 attendait un accord nommé.

*Retouches après relecture du conseiller, avant la question* (le commit précédent portait la première version) : témoin du noyau démarré (argument `-kernel` de QEMU), compte exact des pods (quatre, dont un avant la pose), dry-run serveur avant tout ssh, branches d'échec, `DISTRO=rke2` exigé, P8 jugée par comptage.

## Ce que J4 ferait, s'il est accordé

Le script exige `DISTRO=rke2` et s'arrête sinon. Aucun hôte extérieur n'est joint : le noyau vient de l'archive du cache de la 08 (`kata-static-4.3.1-amd64.tar.zst`, présente, empreinte revérifiée par `sha256sum -c` avant l'extraction). Le binaire (367 Mo) est extrait sous `~/.cache`, jamais sous `/tmp`, et passé par tube à `sc-build`, comme le fait `kata.sh installer` ; ce cache est effacé à la fin.

1. **Avant tout ssh** :
   - un pod restreint sous `kata` (pod 1) : état de départ et tirage de l'image de mesure depuis Zot. Zot était injoignable depuis l'hôte le 03/12 à 15:02Z : un échec de tirage se verrait ici, pas comme un échec de P1 ;
   - la RuntimeClass `kata-essai` est créée (mêmes placement et surcoût que `kata`), puis le pod d'essai est présenté à l'API en dry-run serveur. Si une règle le refuse, J4 s'arrête : RuntimeClass supprimée, aucun ssh, aucun redémarrage.
2. **Pose** (ssh sur `sc-build`) :
   - le CronJob `rattrapage` est suspendu d'abord, sans PipelineRun actif ni pod hors DaemonSet sur `sc-build`. Si la suspension refuse, rien n'est encore copié : J4 s'arrête et supprime la RuntimeClass ;
   - le binaire `vmlinux-6.18.56-208-debug` est copié dans `/var/lib/kata-essai/`, hors de `/opt/kata`, après un contrôle de la place libre ;
   - une configuration du shim d'essai y est posée : celle de l'archive, où seule la ligne `kernel =` change (le diff est journalisé) ;
   - un fichier d'appoint `kata-essai.toml` déclare le handler `kata-essai`, avec les mêmes clés que `kata` et ce seul `ConfigPath` changé ;
   - `rke2-agent` redémarre, puis le rattrapage reprend.
3. **Mesure** : deux pods restreints dans `builds` (pods 2 et 3), bâtis comme celui de `temoin` (uid 65532, aucune capacité, seccomp `RuntimeDefault`, limites), l'un sous `kata`, l'autre sous `kata-essai`. Chacun lit `uname -r`, la présence et la taille de `/sys/kernel/btf/vmlinux`, `nproc` et `MemTotal`, puis dort 30 s. Pendant ce temps, le script lit sur `sc-build` le seul argument `-kernel` de la ligne de QEMU du pod (comme `ligne_qemu` lit `-cpu`, `-machine`, `-m` et `-smp`). **C'est le témoin du noyau démarré.**
4. **Retrait**, qui tourne aussi si la mesure échoue (piège de sortie posé dès la première copie) : rattrapage suspendu, fichier d'appoint et dossier d'essai supprimés (`find` sur un chemin littéral), `rke2-agent` redémarré, rattrapage repris, RuntimeClass supprimée. Si la suspension refuse au retrait (un build en cours), le script attend la fin des PipelineRuns actifs, puis réessaie. S'il abandonne, il le dit : le handler `kata-essai` reste déclaré mais inutilisé, sans RuntimeClass qui y mène, et le retrait reste à faire.
5. **Contrôle du retour** : handler `kata-essai` absent de `crictl info`, `/opt/kata` conforme au manifeste, et un pod restreint sous `kata` (pod 4) qui rend `6.18.56`, sans BTF.

**Si P1 tombe**, le script relève la phase du pod et la raison d'attente ou de fin de son conteneur, jamais le message des Events. P1 change deux chemins à la fois, noyau et configuration : J4 ne dit pas lequel le shim refuse.

**Loki** : les journaux des pods partent vers Loki comme ceux de tout pod de `builds`. P8 se juge par un comptage de lignes, sous le compte auditeur de Grafana, par un chemin de lecture seule ; le corps des réponses n'est pas affiché.

## Prédictions

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | Le pod sous `kata-essai` se termine (`Succeeded`) : le shim accepte un noyau et une configuration posés hors de `/opt/kata` | moyenne | `j4-mesure.log` |
| P2 | Sous `kata-essai`, `/sys/kernel/btf/vmlinux` est présent ; sous `kata`, il est absent | haute (si P1 et P9 tiennent) | `j4-mesure.log` |
| P3 | `uname -r` rend la même chaîne (`6.18.56`) sous les deux handlers : il ne départage pas les noyaux | moyenne | `j4-mesure.log` |
| P4 | `/opt/kata` reste conforme au manifeste pendant l'essai (aucun fichier en trop) | haute | `j4-pose.log` |
| P5 | La section `kata` de `crictl info` est identique avant et après la pose (`ConfigPath` inchangé, aucune annotation transmise) | haute | `j4-pose.log` |
| P6 | Chaque redémarrage de `rke2-agent` se fait sans PipelineRun actif, et `sc-build` revient `Ready` en moins de 180 s | moyenne | `j4-pose.log`, `j4-retrait.log` |
| P7 | Après le retrait, l'état mesuré revient à celui d'avant : handler `kata-essai` et RuntimeClass absents, dossier d'essai effacé, `/opt/kata` conforme, pod 4 sous `kata` en `6.18.56` sans BTF | haute | `j4-retrait.log` |
| P8 | Les lignes de mesure des pods 2 et 3 sont comptées dans Loki, par Grafana (au moins une ligne par pod) | moyenne | `j4-mesure.log` |
| P9 | L'argument `-kernel` de QEMU désigne le noyau `-debug` du dossier d'essai sous `kata-essai`, et le noyau de `/opt/kata` sous `kata` | haute (si P1 tient) | `j4-mesure.log` |

**P1, P2 et P9 comptent le plus** : si l'une tombe, la voie « politiques » s'arrête avant tout changement de politique. Le point 2 reviendrait alors au propriétaire.

**Ce que J4 ne mesure pas** :

- Tetragon : ni téléchargement, ni pod privilégié, ni écriture dans le vrai Zot ;
- les politiques : `pods-isolation` et l'exemption Pod Security ne sont pas touchées ;
- un build sous le `-debug` ;
- ce qu'un agent verrait dans l'invité.

## Résultats (passage du 03/12/2026, 22:25:04Z à 22:29:13Z)

Journaux : [`j4-avant.log`](j4-avant.log), [`j4-pose.log`](j4-pose.log), [`j4-mesure.log`](j4-mesure.log), [`j4-retrait.log`](j4-retrait.log). Passage d'un trait, sans reprise : les quatre étapes rendent le code 0. Le dry-run serveur a admis le pod d'essai, puis le rattrapage s'est suspendu sans attente, à la pose comme au retrait. L'archive est revérifiée, et la configuration qu'elle livre est celle du manifeste. Le diff de la configuration d'essai ne touche que la ligne 17 (`kernel`). Cache local effacé après le passage.

| # | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue** | Le pod 3 sous `kata-essai` est prêt puis terminé : le shim accepte un noyau et une configuration posés dans `/var/lib/kata-essai/` |
| P2 | **Tenue** | Pod 3 (`kata-essai`) : `btf : présent, 5532558 octets`. Pods 1, 2 et 4 (`kata`) : `btf : absent` |
| P3 | **Tenue** | `uname -r` rend `6.18.56` sous les deux handlers |
| P4 | **Tenue** | `/opt/kata` conforme au manifeste avant la pose, après la pose et après le retrait |
| P5 | **Tenue** | Section `kata` de `crictl info` identique avant et après la pose, puis après le retrait (`ConfigPath` de `/opt/kata`, `PodAnnotations` vide) |
| P6 | **Tenue** | Aucun PipelineRun actif ni pod hors DaemonSet sur `sc-build` aux deux suspensions. *Additif* : aucun PipelineRun créé dans `builds` entre 22:25Z et 22:30Z (lecture `kubectl` après le passage ; `el-forgejo` n'était pas arrêté) ; `sc-build` `Ready` 23 s après le premier redémarrage de `rke2-agent`, 22 s après le second |
| P7 | **Tenue** | Après le retrait : `kata-essai` absent de `crictl info`, RuntimeClass absente, dossier d'essai effacé (0), seul `kata.toml` reste en fichier d'appoint, `/opt/kata` conforme, pod 4 sous `kata` en `6.18.56` sans BTF. *Additif* (lecture `kubectl` après le passage) : `rattrapage` a `spec.suspend` à `false`, aucun pod `j4-` ne reste dans `builds` |
| P8 | **Non tranchée** | Grafana injoignable depuis l'hôte (`192.168.161.13:3001`, « Could not connect to server », trois fois) : aucun compte lu. *Additif (lecture `kubectl` hors liste, après le passage, 22:32Z)* : **le nœud `sc-stockage`, qui porte Zot, Grafana et Loki, est `Ready=Unknown` (`NodeStatusUnknown`) depuis 2026-12-02T07:11:39Z ; dernier signal du kubelet à 07:05:59Z.** Les pods de J4 n'ont donc pas tiré leur image de Zot : leurs Events ne comptent aucun `Pulling`, l'image était déjà sur `sc-build`. Zot était injoignable depuis l'hôte le 03/12 à 15:02Z, ce qui va dans le même sens. Cause non établie (aucun ssh). Le script a rendu le code 0 malgré cet échec : la valeur « illisible » n'est pas comptée comme un échec |
| P9 | **Tenue** | `-kernel` de QEMU : `/var/lib/kata-essai/vmlinux-6.18.56-208-debug` pour le pod 3, `/opt/kata/share/kata-containers/vmlinux-6.18.56-208` pour les pods 1, 2 et 4 ; un seul processus QEMU par bac à sable à chaque lecture |

**Autres mesures** : 1 vCPU sous les deux handlers ; `MemTotal` de 188356 kB sous le `-debug`, contre 196852 kB sous le noyau posé (8496 kB de moins). Empreintes posées : noyau `a0272010e327…`, configuration d'essai `f74f440ff108…`.

**Écarts** :

- `shellcheck` a tourné sur le script avant le commit, sans être annoncé (binaire installé) ;
- le `test -s` sur l'archive du cache a tourné avant l'accord ;
- l'étape `mesure` rend le code 0 alors que P8 n'a pas été lue ;
- les lectures `kubectl` des additifs (Events comptés par raison, PipelineRuns, CronJob, nœuds) sont hors liste, annoncées dans le tour où elles ont tourné, sans accord. La reprise de la lecture de Loki n'est pas faite : `sc-stockage` ne répond pas au cluster.

*Lectures de la session* :

- Le noyau `-debug` livré par l'archive démarre sous Kata 4.3.1 et expose BTF dans l'invité. La première condition de Tetragon lue à J2 est remplie sous le handler d'essai. Les autres conditions ne sont pas mesurées, ni `tetra probe`.
- `uname -r` ne départage pas les noyaux ; l'argument `-kernel` de QEMU et la présence de BTF le font.
- J4 ne dit rien de Tetragon, des politiques ni d'un build sous le `-debug`. La suite de la voie « politiques » (pod privilégié, `pods-isolation`, exemption Pod Security, image dans le vrai Zot) reste à préparer et à accorder.
