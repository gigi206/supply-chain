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
