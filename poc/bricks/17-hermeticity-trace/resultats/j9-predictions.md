# Brique 17, J9 : prédictions du pod d'essai de la voie 1 (événements et sujet pour la trace signée)

Écrites le 04/12/2026, avant toute question sur J9 et avant le script. Celui-ci sera écrit après l'accord, sur le modèle de [`j7-tetragon.sh`](../j7-tetragon.sh), et commité avant le passage. Sources : les résultats de J7 ([prédictions et résultats](j7-predictions.md), [mesure](j7-mesure.log)), la spec relevée par J8 ([journal](j8-spec.log), [complément](j8-spec-complement.log)) et la relecture du conseiller après `e251c960`.

## Ce que J9 ferait, s'il est accordé

Un seul pod, celui du pod 1 de J7 (sans `shareProcessNamespace`) : `kata-essai`, `kube-system`, noyau `-debug`, image de l'archive de J6 (`bf5fbd96…`). Les étapes `avant`, `pose` et `retrait` sont celles de J7, avec deux changements : le retrait inclut le troisième nom ajouté par l'import (`sha256:18976367…`, le complément de J7), et les sorties brutes ne sont pas effacées.

Changements dans le pod et dans la mesure :
- **Sentinelle.** Après `tetra tracingpolicy add` (code 0), le même `kubectl exec` dans le conteneur `tetragon` crée un fichier sentinelle dans le volume `export`. Le témoin monte ce volume en lecture seule et attend la sentinelle : il ne commence qu'une fois la politique `tcp_connect` chargée, pas seulement l'agent démarré.
- **Deux shells.** Le `sh` principal du témoin naît avant l'agent. Après la sentinelle, il lance le marqueur A et un `nc` A, puis un **shell fils** (`sh -c`), né après l'agent. Ce fils lance le marqueur B, produit le **sujet** par `/bin/busybox tee` (contenu anodin, il part dans Loki), lance le `nc` B, puis écrit le sujet dans son journal, ligne par ligne avec un préfixe, avec sa somme `sha256sum` en recoupement.
- **Sujet.** Le digest qui fait foi est recalculé sur l'hôte à partir du journal du témoin ; la somme écrite dans le pod n'est qu'un recoupement, puisqu'une applet peut manquer (J7).
- **Relevé large**, pour ne pas payer un second pod :
  - UID du pod ;
  - identifiants des trois conteneurs ;
  - `startedAt` et `finishedAt` du témoin ;
  - sha256 du texte de la politique ;
  - chemins de clés (sans valeurs) d'un événement de chaque type ;
  - nombre de lignes et sha256 du fichier d'événements.
- **Garde.** Événements, journaux du témoin, sujet reconstruit et relevé restent dans `~/.cache/supply-chain-poc/17/j9`, jusqu'à l'enveloppe vérifiée (J11).
- **Journal.** Aucune valeur d'événement n'y est affichée au-delà de ce que J7 affichait (comptes, binaires, rattachement d'un marqueur, chemins de clés).

## Prédictions

| N° | Prédiction | Confiance | Où la lire |
|---|---|---|---|
| S1 | Les deux dry-runs sont admis : pod d'essai dans `kube-system` sous `kata-essai`, jumeau dans `builds` sous `kata` (comme R1 de J7) | haute | étape `avant` |
| S2 | L'import réussit et ajoute trois noms : l'étiquette, le digest et `sha256:18976367…` (configuration) | haute | étape `pose` |
| S3 | `tetragon` démarre sans tirage en moins de 15 s ; `tetra status` répond « running » | haute | étape `mesure` |
| S4 | La politique se charge (code 0) avant la sentinelle ; le témoin ne lance rien avant la sentinelle (heure de sa première ligne après l'heure du chargement) | moyenne | heures du journal du témoin et du chargement |
| S5 | **Parent, selon l'âge.** Marqueur A (fils du `sh` né avant l'agent) : vu, parent faux, `/usr/bin/tetragon` comme au pod 1 de J7. Exécution du shell fils : vue, parent faux pour la même raison. Marqueur B, `tee` du sujet et `nc` B (fils du shell né après l'agent) : vus, avec pour parent `/bin/sh` dont le PID est celui de l'exécution du shell fils | moyenne | rattachement des événements |
| S6 | Deux événements `tcp_connect`, un par `nc`, codes de `nc` à 1 (connexion refusée) | haute | événements de kprobe |
| S7 | L'argument `sock` de `tcp_connect` porte l'adresse et le port de destination. *De mémoire, non lue, à infirmer* : clé `sock_arg`, avec des champs `daddr` et `dport` | faible | chemins de clés de l'événement de kprobe |
| S8 | Le sujet reconstruit sur l'hôte a le même sha256 que la somme écrite dans le pod ; l'exécution de `tee` porte ses arguments, avec le chemin du sujet | moyenne | relevé, événement de `tee` |
| S9 | Le champ `docker` des événements du témoin est un préfixe (31 caractères, comme à J7) de l'identifiant de conteneur du témoin rapporté par Kubernetes, sans le préfixe `containerd://` | moyenne | relevé |
| S10 | UID du pod relevé (36 caractères) ; `finishedAt` moins `startedAt` du témoin entre 20 et 120 s | haute | relevé |
| S11 | Témoin, lecteur et tetragon comptent au moins une ligne chacun dans Loki, par Grafana | haute | comptage dans Loki |
| S12 | Retrait complet au premier passage, troisième nom compris : aucun nom, contenu ni instantané apparu à l'import ne reste ; handler et RuntimeClass `kata-essai` absents ; section `kata` identique ; pod de contrôle sous `kata` sans BTF | moyenne | étape `retrait` |
| S13 | Chaque redémarrage de `rke2-agent` se fait sans PipelineRun actif, et `sc-build` revient `Ready` en moins de 180 s | haute | étapes `pose` et `retrait` |
| S14 | Le dossier `~/.cache/supply-chain-poc/17/j9` existe après le retrait, avec les événements et le sujet | haute | fin du journal |

## Ce que J9 ne mesure pas

- Ce qu'un processus du pod pourrait faire à l'agent : aveuglement, API gRPC. C'est la limite de tête de la voie 1, inchangée.
- La conversion et la signature (convertisseur, J10, J11).
- La trace d'un build : la réserve de la voie 1 tient.

## Accords nommés que la question demandera

ssh et sudo sur `sc-build` ; repose du noyau `-debug` et du handler `kata-essai` (fichier d'appoint, deux redémarrages de `rke2-agent`, rattrapage suspendu) ; import de l'archive de J6 dans containerd ; RuntimeClass `kata-essai` ; un pod privilégié dans `kube-system` sous `kata-essai` ; `kubectl exec` dans le conteneur `tetragon` (`tetra status`, chargement de la politique, sentinelle) ; deux pods de contrôle dans `builds` sous `kata` (étapes `avant` et `retrait`) ; lectures préalables (`kubectl get nodes`, comptage dans Grafana, politiques en service) ; retrait, troisième nom compris.

## Résultats (« Lance J9 (Recommandé) », 2026-12-04T11:10:30Z)

Passage le 04/12 de 11:14:03Z à 11:16:07Z, les quatre étapes au code 0 (journaux [`avant`](j9-avant.log), [`pose`](j9-pose.log), [`mesure`](j9-mesure.log), [`retrait`](j9-retrait.log)), par [`j9-pod.sh`](../j9-pod.sh), commité avant le passage (`33a1c453`).

| N° | Tenue ? | Mesure |
|---|---|---|
| S1 | **Tenue** | Les deux dry-runs sont admis ; le pod de contrôle sous `kata` rend 6.18.56, sans BTF |
| S2 | **Tenue** | Trois noms ajoutés par l'import, dont `sha256:18976367…` ; 14 contenus et 12 instantanés ajoutés |
| S3 | **Tenue** | `tetragon` démarré en 8 s, sans tirage ; `tetra status` : « running » au premier essai |
| S4 | **Tenue** | Chargement de la politique et sentinelle lancés à 11:14:53 (code 0) ; le témoin voit la sentinelle à 11:14:55 et n'écrit rien avant |
| S5 | **Tenue** | Marqueur A : parent `/usr/bin/tetragon` (faux). Exécution du shell fils (PID 248) : parent `/usr/bin/tetragon` (faux). Marqueur B (PID 251) et `tee` (PID 254) : parent `/bin/sh`, PID 248, celui du shell fils. Ici, le parent est juste pour les processus dont le parent est né après que l'agent soit prêt (trois processus, un pod ; les trois conteneurs démarrent à 11:14:51Z, l'agent répond à 11:14:53) |
| S6 | **Tenue** | Deux `tcp_connect`, un par `nc`, codes 1 ; le `nc` A a pour parent `/usr/bin/tetragon` (faux), le `nc` B `/bin/sh` (PID 248) |
| S7 | **Tenue** | Argument `sock_arg` avec `daddr` et `dport`, plus `saddr`, `sport`, `family`, `protocol`, `type`, `state` et `cookie` (chemins de clés seulement) |
| S8 | **Tenue** | Sujet reconstruit sur l'hôte : 2 lignes, 65 octets, sha256 `3c1d9f28…`, égal à la somme écrite dans le pod ; un événement `tee` dont le parent est le shell fils |
| S9 | **Tenue** | Champ `docker` de 31 caractères, préfixe de l'identifiant de 64 caractères du conteneur témoin |
| S10 | **Non tenue** | UID relevé (36 caractères), mais le témoin a duré **5 s** (11:14:51Z à 11:14:56Z), pas 20 à 120 s : il ne fait plus que deux marqueurs et deux `nc`, sans les attentes de J7 |
| S11 | **Tenue** | Dans Loki, par Grafana : témoin 13 lignes, lecteur 52, tetragon 65 |
| S12 | **Tenue** au premier passage | Aucun nom, contenu ni instantané ajouté par l'import ne reste, troisième nom compris ; handler et RuntimeClass `kata-essai` absents ; section `kata` identique ; `/opt/kata` conforme ; pod de contrôle sans BTF |
| S13 | **Tenue** | Rattrapage suspendu sans attente ; `sc-build` `Ready` 21 s puis 22 s après les redémarrages |
| S14 | **Tenue** | 48 fichiers gardés dans `~/.cache/supply-chain-poc/17/j9`, dont les événements (52 lignes, sha256 `c4fd71ef…`) et le sujet |

**Écarts et constats**
- Le journal de mesure porte deux lignes « jq: error: writing output failed: Broken pipe ». Elles viennent du `jq … | head -1` des chemins de clés : sans effet sur les comptes, c'est un défaut cosmétique du script.
- Le premier événement `process_exec` n'a ni `arguments` ni `docker` dans ses clés. C'est sans doute un processus de l'invité vu au démarrage de l'agent (non vérifié). Les événements du témoin portent ces champs (rattachements ci-dessus). Le convertisseur lira les chemins sur les événements eux-mêmes.
- Les instantanés comptent 343 avant l'import et 341 après le retrait. Les deux de moins ne sont pas des ajouts de l'import (0 restant). Cause non relevée ; le pod de contrôle d'avant, supprimé entre-temps, est une piste non vérifiée.
- `/proc/config.gz`, `nproc` et `MemTotal` ne sont plus relevés : le témoin de J9 ne les lit pas.
