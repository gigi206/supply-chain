# Brique 17, J4 : noyau d'essai sous un handler Kata d'essai (prédictions écrites avant la question)

Objet : première étape de la voie « politiques » (réponse du propriétaire à 2026-12-03T22:17:08Z). Elle dit si le noyau `-debug` livré par l'archive Kata 4.3.1 démarre sous Kata et expose BTF, sans toucher aux politiques ni au handler `kata` des cinq tâches. Si BTF n'apparaît pas, l'essai complet s'arrête là.

Accord : **aucun pour l'instant**. J4 attend un accord nommé. Le script serait écrit après l'accord et commité avant le passage.

## Ce que J4 ferait, s'il est accordé

Aucun hôte extérieur n'est joint : le noyau vient de l'archive du cache de la 08 (`kata-static-4.3.1-amd64.tar.zst`, présente, empreinte revérifiée par `sha256sum -c` avant l'extraction).

1. **Pose** (ssh sur `sc-build`, cluster) :
   - le binaire `vmlinux-6.18.56-208-debug` est copié dans un dossier d'essai hors de `/opt/kata` (`/var/lib/kata-essai/`), après un contrôle de la place libre ;
   - une configuration du shim d'essai y est posée : celle de l'archive, où seule la ligne `kernel =` change (le diff est journalisé) ;
   - un fichier d'appoint `kata-essai.toml` déclare le handler `kata-essai`, avec les mêmes clés que `kata` et ce seul `ConfigPath` changé ;
   - `rke2-agent` redémarre sur `sc-build`, rattrapage suspendu, comme `kata.sh installer` ;
   - une RuntimeClass `kata-essai` est créée (mêmes placement et surcoût que `kata`).
2. **Mesure** : deux pods restreints dans `builds`, bâtis comme celui de `temoin` (uid 65532, aucune capacité, seccomp `RuntimeDefault`, limites), l'un sous `kata`, l'autre sous `kata-essai`. Chacun lit `uname -r`, la présence et la taille de `/sys/kernel/btf/vmlinux`, `nproc` et `MemTotal`.
3. **Retrait** : RuntimeClass, fichier d'appoint et dossier d'essai supprimés, `rke2-agent` redémarré, puis contrôle du retour : handler `kata-essai` absent de `crictl info`, `/opt/kata` conforme au manifeste, pod sous `kata` qui rend `6.18.56` sans BTF.

Les journaux des pods partent vers Loki comme ceux de tout pod de `builds`. La présence des lignes de mesure dans Loki serait lue par une requête en lecture, sous le compte auditeur de Grafana.

## Prédictions

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | Le pod sous `kata-essai` se termine (`Succeeded`) : le shim accepte un noyau et une configuration posés hors de `/opt/kata` | moyenne | `j4-mesure.log` |
| P2 | Sous `kata-essai`, `/sys/kernel/btf/vmlinux` est présent ; sous `kata`, il est absent | haute (si P1 tient) | `j4-mesure.log` |
| P3 | `uname -r` rend la même chaîne (`6.18.56`) sous les deux handlers : il ne départage pas les noyaux | moyenne | `j4-mesure.log` |
| P4 | `/opt/kata` reste conforme au manifeste pendant l'essai (aucun fichier en trop) | haute | `j4-pose.log` |
| P5 | La section `kata` de `crictl info` est identique avant et après la pose (`ConfigPath` inchangé, aucune annotation transmise) | haute | `j4-pose.log` |
| P6 | Chaque redémarrage de `rke2-agent` se fait sans PipelineRun actif, et `sc-build` revient `Ready` en moins de 180 s | moyenne | `j4-pose.log`, `j4-retrait.log` |
| P7 | Après le retrait, l'état mesuré revient à celui d'avant : handler `kata-essai` et RuntimeClass absents, dossier d'essai effacé, `/opt/kata` conforme, pod sous `kata` en `6.18.56` sans BTF | haute | `j4-retrait.log` |
| P8 | Les lignes de mesure des deux pods sont lisibles dans Loki par Grafana | moyenne | `j4-mesure.log` |

**P1 et P2 comptent le plus** : si l'une tombe, la voie « politiques » s'arrête avant tout changement de politique. Le point 2 reviendrait alors au propriétaire.

**Ce que J4 ne mesure pas** :

- Tetragon : ni téléchargement, ni pod privilégié, ni écriture dans le vrai Zot ;
- un build sous le `-debug` ;
- ce qu'un agent verrait dans l'invité.
