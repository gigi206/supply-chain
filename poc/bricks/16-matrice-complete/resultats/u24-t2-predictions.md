# Brique 16, Ubuntu 24.04 : jalon T, envoi 2 (signature et bundles `16-u24`), prédictions

Préparé le 25/12/2026, à partir de 11:01:02Z ; ce texte est écrit à 2026-12-25T11:03:42Z (`date -u`). **À sec** : lectures du dépôt et des fichiers du banc. Aucune requête au cluster, à Zot ou à une VM, aucune signature. Modèle : l'envoi 2 de bookworm ([prédictions](d12-t2-predictions.md), [script](../d12-t2.sh)), passé à 0 écart le 07/12.

**Choix du propriétaire** : `construire-builder` est signée **telle que le banc l'a jugée**. Question posée à 2026-12-25T10:44:41Z (« Telle quelle (Reco.) » ou « Corriger, passage 4 »), réponse « Reco » à 2026-12-25T11:00:56Z (journal de la session). **Réserve acceptée** : l'échantillonneur du tmpfs s'arrête en route, et un pic faux paraîtra dans Grafana à chaque construction. Aucune sortie n'en dépend.

L'envoi 2 signe et publie. Il ne lance aucun PipelineRun : c'est le jalon B.

## Ce que fait l'envoi 2

| Objet | Source (non signée) | Nouveau fichier signé | Étiquette neuve |
|---|---|---|---|
| tâche `prefetch-deb` | [`prefetch-deb.yaml`](../ubuntu2404/taches/prefetch-deb.yaml) `2196f8f2…` | `ubuntu2404/taches/prefetch-deb.signee.yaml` | `tekton/tasks/prefetch-deb:16-u24` |
| tâche `preparer-builder` | [`preparer-builder.yaml`](../ubuntu2404/taches/preparer-builder.yaml) `6e840d80…` | `ubuntu2404/taches/preparer-builder.signee.yaml` | `tekton/tasks/preparer-builder:16-u24` |
| tâche `construire-builder` | [`construire-builder.yaml`](../ubuntu2404/taches/construire-builder.yaml) `84be09cd…` | `ubuntu2404/taches/construire-builder.signee.yaml` | `tekton/tasks/construire-builder:16-u24` |
| pipeline `builder-sbuild` | [`builder-sbuild.yaml`](../ubuntu2404/pipelines/builder-sbuild.yaml), 539 lignes, `c094adbe…` | `ubuntu2404/pipelines/builder-sbuild.signee.yaml` | `tekton/pipelines/builder-sbuild:16-u24` |

Les sha256 des tâches sont ceux du marqueur de `sec` et de la ligne 2 du [journal du banc](u24-t-banc.log). Les étiquettes `16-d12`, `16` et `07d` ne sont jamais déplacées. Les quatre dépôts existent déjà.

## Pipeline, écrite à sec

Elle part de la pipeline signée de bookworm (`433eeb03…`), annotation retirée. Ses valeurs viennent des fichiers d'environnement joués par le banc au passage 3 (`16/u24-t/banc/env-*.json`), copiées en JSON : `aec0f8c6…` (construire), `0f3ce35e…` (prefetch) et `35c7aa2e…` (preparer). Le dossier `16/u24-t/banc` est gardé jusqu'à la fin de l'envoi 2.

| Tâche | Contenu |
|---|---|
| `prefetch-noble` | `prefetch-deb`, 6 paramètres, workspace `sortie`. **Le nom est imposé** par la politique `prefetch-deb-noble-sortie`, qui n'ouvre le port 443 qu'à lui |
| `preparer` | `preparer-builder`, 4 paramètres (Go et Node) |
| `construire` | 10 paramètres, workspaces `entrees`, `go`, `node` et `sortie` aux sous-chemins du banc ; après `prefetch-noble` et `preparer` |
| `publier` | inchangée, sauf l'image : `builds/builders/sbuild-ubuntu2404` |

**Contrôlé à sec** : paramètres fournis et déclarés égaux par nom (6, 4 et 10) ; chacun relié à sa variable d'environnement dans la tâche, avec la valeur du banc **à l'octet près** ; sous-chemins égaux aux montages du banc ; `publier` et `preparer` égales à la source ailleurs. Le mot « debian » n'y reste que dans le paquet `debianutils`.

**Déclarations des tâches, comparées aux pods du banc** (bâtis à la main, donc à vérifier) : image, volumes, montages, contexte de sécurité et ressources déclarées sont les mêmes, dont le ConfigMap `ca-snapshot-ubuntu` sous `/etc/ca-ubuntu`, le tmpfs de 4 Gi et les 6 Gi de `construire`. Restent propres au banc : `HOME=/tmp` posé à la main pour `prefetch` (la copie le déclare aussi), les ressources des deux premières tâches (non déclarées, prises au défaut de l'espace), et Kata avec seccomp, que le PipelineRun de B devra poser.

**Épingles provisoires** : `c97c73d4…`, `b4635986…` et `fda4f065…` (tâches en service). Elles sont remplacées à la signature ; un oubli se verrait.

**Différence avec le banc** : il a joué `prefetch` puis `preparer` en série. La pipeline les lance ensemble, comme celles de trixie et de bookworm. Lu dans les deux scripts : `prefetch` n'écrit que sous `miroir/`, `preparer` que sous `go/` et `node/`, et aucun n'efface. Jugé à B.

## Ce dont l'envoi 2 dépend

- **Deux VM** : `sc-stockage` (Zot, Grafana) et `sc-confiance` (API, webhooks de Tekton et de Kyverno). `sc-build` ne porte que les TaskRuns (tableau du [README de la 08](../../08-trust-plane/README.md)) et reste éteinte. **Autre issue** : si un webhook ne répond pas sans elle, l'admission s'arrête et rien n'est signé.
- **Ni OpenBao, ni Chains, ni la TSA** : `tkn` signe sur l'hôte avec la clé des tâches, et Zot lit ses propres comptes. OpenBao peut donc rester scellé. Sa reprise appartient à B.
- **Hôte** : il a manqué de mémoire le 24/12, et `/home` est descendu à 5,4 Go libres le 25/12 à 10:37Z. Seuils avant de démarrer : **23 Go de mémoire disponible** (14 pour les deux VM, 5,5 pour les autres charges, 3 de marge) et **15 Go libres** sur `/home`. En dessous, rien n'est démarré.

## Étapes (script `u24-t2.sh`, écrit après l'accord)

Même ordre que bookworm, imposé par les digests : la pipeline épingle les bundles, donc elle se signe après leur poussée. Chaque étape exige que le journal de la précédente soit commité et terminé sans écart. **Une mesure en écart arrête avant la poussée suivante.**

| Ordre | Étape | Lieu | Accord |
|---|---|---|---|
| 1 | `sec`, `repetition` | hôte seul, sans la clé, VM éteintes | aucun |
| 2 | démarrage des deux VM, puis attente bornée | hôte (`virsh`), cluster et Zot en lecture | **accord** |
| 3 | `admission` | cluster : lectures, quatre dry-run, rien créé | **accord** |
| 4 | `signer-taches` | hôte : trois signatures, Zot jetable | **accord** |
| 5 | `bundles-taches` | vrai Zot : six poussées | **accord** |
| 6 | `signer-pipeline` | hôte : une signature ; lecture anonyme de Zot | **accord** |
| 7 | `bundles-pipeline` | vrai Zot : deux poussées ; Grafana | **accord** |
| 8 | arrêt des VM que l'étape 2 a démarrées | hôte (`virsh shutdown`) | **accord** |

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| U2-1 | `sec` : sources égales au marqueur et au journal du banc, suivies par git ; contrôles ci-dessus refaits par le script, déclarations comparées aux pods du banc comprises | haute |
| U2-2 | Témoins du Zot jetable : les quatre fichiers signés en service redonnent `c97c73d4…`, `b4635986…`, `fda4f065…` et `433eeb03…` | haute |
| U2-3 | `repetition` : signatures en service acceptées, copies altérées refusées | haute |
| U2-4 | Deux nœuds `Ready` ; aucun objet de ces noms dans `builds`, avant comme après | moyenne |
| U2-5 | Quatre `create --dry-run=server` admis. Le webhook juge chaque objet seul et **ne résout pas les bundles** ; l'accord entre pipeline et tâches n'est jugé que sur l'hôte | haute (trois de même forme admis le 07/12) ; moyenne pour `preparer-builder`, sans précédent |
| U2-6 | Trois signatures acceptées par la clé publique, copie altérée refusée, contenu signé égal à la source, script au bit près | haute |
| U2-7 | Avant : `16-u24` absente des quatre dépôts ; `prefetch-deb`, `construire-builder` et `builder-sbuild` ont `16-d12`, `16` et `07d` en place ; `preparer-builder` n'a que `07d` parmi elles (`b4635986…`) | haute ; moyenne pour l'absence de `16` et `16-d12` sur `preparer-builder` (lue dans les scripts) |
| U2-8 | Chaque bundle : deux poussées au digest prédit par le Zot jetable (arrêt fermé sinon) | haute |
| U2-9 | Rendu de la pipeline : seules les trois épingles changent, par nom de tâche ; aucune épingle provisoire ne reste | haute |
| U2-10 | Signature de la pipeline acceptée ; la copie qui ré-épingle `fda4f065…` est refusée | haute |
| U2-11 | Après : `16-u24` sur les digests prédits, autres étiquettes inchangées, catalogue sans dépôt nouveau ni disparu | haute |
| U2-12 | Les poussées se voient dans l'audit de Zot par Grafana, pour les quatre dépôts ; disque de `sc-stockage` : écart de 0,001 au plus | haute ; moyenne pour le disque (la VM vient de démarrer) |
| U2-13 | `politique/porte/taches.yml` et `rejeu-bloc.sh` inchangés | haute |

**Relevé sans être jugé** : lignes d'audit de l'API pour les dry-run ; comparaison stricte du contenu signé.

## Arrêt, reprise et prix d'un défaut

- Un arrêt après l'étape 5 laisse trois bundles que rien ne référence. Zot n'a pas de `delete` : ils restent.
- Une signature déjà faite est reprise, jamais refaite. **Toute poussée au-delà des huit nommées est une nouvelle question.**
- **Ce qui sera signé n'a jamais tourné sous Tekton.** Un défaut vu à B coûterait une étiquette neuve, et jusqu'à quatre signatures et huit poussées.

## Jugé à B, pas ici

- Substitutions par Tekton, second résultat de `preparer-builder`, workspace `node`, provenance de Chains.
- Droit d'écrire `builds/builders/sbuild-ubuntu2404`.
- **Manifeste attendu : `4f4bc2bc…`**, confiance moyenne : une seule construction à ce jour.
- Taille du volume : 3 Gi au banc, contre 2 Gi dans le gabarit.
- DNS : résolu au premier essai aux deux bancs qui ont fini le prefetch, mais une autre session a mesuré des refus dans les dix premières secondes sur un cluster juste allumé. La tâche n'attend pas et ne réessaie pas : B ne se lancera pas dans la foulée d'un démarrage.
- Motifs du script de B : `^ *W:` pour les points de montage, et tmpfs jugé sur les relevés par étape, pas sur le pic affiché.
- Reprise d'OpenBao, de Chains et de la TSA, et relecture de l'état en service après l'arrêt brutal de `sc-confiance`.

## Accord demandé (un seul envoi)

- **VM** : `virsh` pour démarrer le réseau `supply-chain-poc`, `sc-stockage` et `sc-confiance`, puis arrêter proprement à la fin, même en cas d'échec, **celles que j'ai démarrées** ; une VM trouvée allumée le reste. L'autre session, qui partage ces VM, est prévenue avant et après. Ni ssh, ni `sc-build`, ni `sc-replay`.
- **Attente au démarrage** : dix minutes au plus, par lectures répétées, jusqu'à ce que l'API, les webhooks de Tekton et de Kyverno, Zot et la mesure du disque répondent. Cette attente n'est pas une reprise ; au-delà, arrêt sans rien signer.
- **Cluster** : lectures (nœuds, état de l'API et des webhooks, absence des objets dans `builds`) et quatre `kubectl create --dry-run=server`. Aucun objet créé, aucun pod.
- **Quatre signatures** par la clé des tâches : trois `tkn task sign`, un `tkn pipeline sign`.
- **Huit poussées** dans Zot par `poc-ecriture`, étiquette `16-u24` seulement, deux par dépôt.
- **Lectures anonymes** de Zot (étiquettes des quatre dépôts, catalogue) et **Grafana** par le compte auditeur (Loki et disque).
- Des commits locaux, un par étape. Aucune poussée git.
- **Reprises** : non comprises.

**Accord donné** : « Tout lancer », question posée à 2026-12-25T11:07:12Z, réponse à 2026-12-25T12:19:15Z (journal de la session). Script [`u24-t2.sh`](../u24-t2.sh) écrit ensuite. Deux étapes s'ajoutent à celles du modèle, `vm-demarrer` et `vm-arreter` ; la seconde n'éteint que les VM démarrées par la première, sans jamais forcer, et laisse le réseau actif.

**Autre option** : s'arrêter après l'admission. Signatures et poussées feraient l'objet d'un second envoi.

**Durée** : l'envoi 2 de bookworm a pris 11 min 46 s après l'accord, script et relecture compris, VM déjà allumées.

## Budget

À 2026-12-25T11:07:06Z (`date -u`), la cible Ubuntu en est à **169.0 h** de calendrier depuis la décision « Finir Ubuntu ». La borne haute de 80 h est **dépassée depuis le 21/12 à 18:09:50Z**, avec une interruption du 18 au 24/12. Restent T (envoi 2), B, L2, P, D, Q, S et RV.

## Relectures

- Orientation relue par le conseiller avant l'écriture.
- Texte relu par le conseiller **après** `40674874`. Retouches faites ensuite, **non relues** : VM partagées, attente au démarrage, déclarations comparées aux pods, écritures lues dans les scripts, budget.
- Script relu par le conseiller **après** `b42a47d1`. Deux retouches faites avant le premier lancement, **non relues** : étiquettes de Zot (U2-7) lues dès `admission`, donc avant toute signature ; seuil de mémoire relevé si les VM définies pèsent plus de 14 Go. Les étapes longues sont lancées en arrière-plan.

## Résultat (25/12/2026) : envoi 2 fait, 0 écart

Neuf étapes jouées une fois chacune, dans l'ordre, un commit par journal. Aucune reprise.

| Étape | Fin (UTC) | Résultat |
|---|---|---|
| [`sec`](u24-t2-sec.log) | 12:33:57Z | U2-1 et U2-2 tenues : sources, valeurs du banc à l'octet, déclarations égales aux pods, quatre témoins du Zot jetable |
| [`repetition`](u24-t2-repetition.log) | 12:34:18Z | U2-3 tenue |
| [`vm-demarrer`](u24-t2-vm-demarrer.log) | 12:37:36Z | `sc-stockage` et `sc-confiance` démarrées à 12:34:38Z, tout répond après 178 s ; `sc-build` éteinte |
| [`admission`](u24-t2-admission.log) | 12:38:01Z | U2-4, U2-5 et U2-7 tenues : quatre dry-run admis sans `sc-build`, rien créé ; quatre lignes dans l'audit de l'API |
| [`signer-taches`](u24-t2-signer-taches.log) | 12:38:08Z | U2-6 tenue : trois signatures |
| [`bundles-taches`](u24-t2-bundles-taches.log) | 12:38:22Z | U2-8 tenue : six poussées aux digests prédits |
| [`signer-pipeline`](u24-t2-signer-pipeline.log) | 12:38:30Z | U2-9 et U2-10 tenues : seules les trois épingles changent |
| [`bundles-pipeline`](u24-t2-bundles-pipeline.log) | 12:38:39Z | U2-8, U2-11, U2-12 et U2-13 tenues : deux poussées, catalogue et autres étiquettes inchangés, audit de Zot en hausse pour les quatre dépôts, disque 0,5714 avant et après |
| [`vm-arreter`](u24-t2-vm-arreter.log) | 12:40:19Z | les deux VM éteintes en 94 s, sans forcer ; le réseau reste actif, comme trouvé |

**Publié sous `16-u24`** (digests complets dans les lignes `BUNDLE POUSSÉ` des journaux) :
- `tekton/tasks/prefetch-deb` → `18d7f11a…` ;
- `tekton/tasks/preparer-builder` → `a4ec4cde…` ;
- `tekton/tasks/construire-builder` → `3a3c57c4…` ;
- `tekton/pipelines/builder-sbuild` → `858edfad…`.

**Erreur dans ce texte, corrigée par la mesure** : les deux VM pèsent **18 432 Mo** (somme lue par le script) et non 14 Go. Le partage, 12 Go pour `sc-confiance`, est déduit de `vm.sh` et n'a pas été lu. Le seuil honnête était donc 26 932 Mo et non 23 Go. Le script l'a calculé avant de démarrer ; 39 516 Mo étaient disponibles.

**Ce que ce résultat ne dit pas**
- **Tekton n'a encore exécuté ni ces tâches ni cette pipeline** : c'est B. Le dry-run juge chaque objet seul.
- La porte ne connaît pas ces tâches (`taches.yml` inchangé).
- Le nombre de lignes d'audit de Zot n'est pas un total (délai d'ingestion) ; seule la hausse est établie.
- **Ces lignes ont été lues avant l'arrêt des VM.** Leur survie n'est pas vérifiée : une autre session soupçonne une perte de traces à l'arrêt du 23/12. À relire au prochain allumage, avec les quatre étiquettes `16-u24` (préalable de B).

**Lancement réel** : `sec` et `repetition` par la commande écrite en tête du script. Les sept autres par `systemd-run --user --wait --collect --unit=u24-t2-<étape>` autour de la même commande, avec `-E PATH`, `-E DISTRO=rke2` et `-E ACCORD="Tout lancer"`, pour survivre à un arrêt de l'application.

**Temps** : 21 min 04 s, de l'accord (12:19:15Z) à la fin de l'arrêt des VM (12:40:19Z), script et relecture compris.

**Gardés pour B** : `16/u24-t/banc` (environnements du banc) et `16/u24-t2` (fichiers signés, état initial).

Cette consignation et les deux retouches du script ont été relues par le conseiller **après** leurs commits (`0d32b224`, `86e8b5e8`). Trois précisions en sont issues (mémoire déduite, survie de l'audit, lancement réel), non relues.
