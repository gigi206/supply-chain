# closure dans Tekton : deux bundles, une pipeline, un PipelineRun d'essai

Écrit avant le banc et toute mesure. **À sec** : hôte seul, VM éteintes. Rien dans le vrai Zot, rien dans le cluster, rien dans la liste revue.

## Ce qui manque

`prefetch-gomod` (closure) et `publier-fermeture` version 3 sont signées et essayées en pods simples. Tekton ne les a jamais jouées. Il faut trois choses :
1. **les deux bundles dans Zot** : un bundle seul ne fait rien tourner ;
2. **une pipeline signée** qui cite ces deux bundles par digest. Celle du 27/11 (`prefetch-sample-app.sans-hermeto`) cite d'autres tâches et ne passe pas `paquets`, que la tâche de closure exige. Le bon gabarit est celui de la brique 06, [prefetch-sources-sample-app.yaml](../../bricks/06-deb-sbuild/fermetures/prefetch-sources-sample-app.yaml) : même demande que l'essai en pod, `gomod` et `npm web` ;
3. **un PipelineRun d'essai**, qui publie dans `builds/fermetures/essai`.

Les digests des deux bundles se calculent depuis les fichiers signés : la pipeline se prépare donc avant toute écriture dans Zot, et **un seul allumage** suffit pour les trois.

## Ordre et accords

| Étape | Où | Accord |
|---|---|---|
| Répétition : pipeline rendue et signée par clé jetable, trois bundles dans un Zot jetable | hôte | non |
| Signature de la pipeline par la clé des tâches | hôte | **oui** |
| Relevé, poussée des trois bundles, PipelineRun d'essai | cluster et Zot, écriture définitive | **oui** |
| Liste revue | porte | **oui, à part** : elle admet la tâche pour toute fermeture |

## Prédictions de la répétition ([tekton_closure.sh](banc/tekton_closure.sh))

| N° | Prédiction | Démentie par |
|---|---|---|
| **TK-1** | Bundles refaits depuis les fichiers signés, `SOURCE_DATE_EPOCH` retirée : `fc02f34e…` et `0765bf98…`, comme annoncé à la signature ; témoins en service `170bef53…`, `7fa92ad3…` et pipeline `d3534358…` ; un autre digest sous `TZ=UTC` | un autre digest |
| **TK-2** | Gabarit rendu aux valeurs du service et signé par une clé jetable : égal, hors signature, à la pipeline en service gardée sur l'hôte | un écart |
| **TK-3** | Pipeline de closure : face à celle du service, **trois valeurs** changent et rien d'autre (bundle de prefetch, bundle de publication, dépôt) | une quatrième |
| **TK-4** | Signée par la clé a : acceptée par a, refusée par b et par la clé des tâches ; mêmes octets hors signature sous a et b | un écart |
| **TK-5** | Digest d'une tâche changé, demande `paquets` changée, dépôt changé, tâche `publier` retirée : quatre fois refusée | une seule acceptée |
| **TK-6** | Paramètres : ceux que passe la pipeline sont ceux que déclare chaque tâche, ni plus ni moins ; résultats et workspaces lus existent dans les tâches | un manque |
| **TK-7** | La pipeline relue dans le Zot jetable est le fichier signé, sa signature acceptée ; deux poussées, même digest | un écart |
| **TK-8** | Garde de poussée : tag occupé, digest déjà présent, refusés ; le tag occupé ne bouge pas | un tag déplacé |

**Non couvert à sec** : admission par le serveur, résolution des bundles, vérification par Tekton (`TrustedResourcesVerified`), Chains, horodatage. C'est l'objet de l'essai dans le cluster.

## Répétition jouée (2026-12-25, 11:09:55Z à 11:10:13Z)

**TK-1 à TK-8 tenues**, 53 contrôles, 0 écart au dernier passage. Journal des trois passages : [tekton-repetition.txt](resultats/tekton-repetition.txt).
- **Premier passage, 2 écarts, tous deux dans le banc** : le témoin de TK-2 portait le dépôt `sample-app-deb` au lieu de `sample-app-sources` ; un test coupait « écart » au milieu d'un caractère accentué. Le rendu de la pipeline de closure n'a pas changé entre les passages (`2f1d13d7…`).
- **Digests des deux tâches** refaits depuis les fichiers commités, `SOURCE_DATE_EPOCH` retirée : conformes à ceux annoncés à la signature.
- **Trois valeurs changent** face à la pipeline en service : bundle de `prefetch-gomod`, bundle de `publier-fermeture`, dépôt (`builds/fermetures/essai`).

**Objet de l'accord de signature** : rendu `2f1d13d74276b0a887c2a81cec281c647c687310fa0ae6b9aa03b0334e622d98` ; signée, hors ligne de signature, `6c9471bd3feeecbc5a39c76bd625f2d76eafc7642f57498b9e349bc6d78f91d8`. `signer` les exige et s'arrête sans `ACCORD`.
**À savoir** : la pipeline signée porte le même nom que celle du service, `prefetch-sources-sample-app`. Elle ne la remplace pas : un PipelineRun cite un bundle par digest. Le tag prévu est neuf, `closure`.

**Dû ensuite, à sec** : les modes du cluster (relevé, poussée des trois bundles, PipelineRun d'essai), écrits après la signature, car le digest du bundle de la pipeline en dépend.

## Signature réelle (2026-12-25, 12:19:05Z à 12:19:08Z)

Sur accord du propriétaire (« 1 », Signer la pipeline). 53 contrôles, 0 écart ; journal : [tekton-signature-reelle.txt](resultats/tekton-signature-reelle.txt). Relue à part à 12:19:12Z avec `taches.pub` : acceptée.
- **Fichier signé** : [prefetch-sources-sample-app.closure.signee.yaml](pod/prefetch-sources-sample-app.closure.signee.yaml), sha256 `fa76a56c2f20e5b379153851d56819d4e4d9a408e07b8292cb4b2be93d4558eb`.
- **Digest prévu de son bundle** : `sha256:b55e2ccad50f0af65f5785b0e9f87add3f55043b4388eee83ead79dff0a7e98c` (deux poussées au Zot jetable, même digest).
- Rien dans le vrai Zot, rien dans le cluster, VM éteintes. La pipeline en service n'est pas touchée.

## Essai dans le cluster : cadrage et prédictions, écrits avant le script et toute mesure

**Fait oublié au premier cadrage : OpenBao se rescelle à chaque arrêt des VM.** Tant qu'il est scellé, Chains et la TSA ne démarrent pas (lu le 18/12 par la brique 16 et le 25/12 ici). Un PipelineRun peut réussir, mais sa provenance n'est ni signée ni horodatée.
Le propriétaire choisit donc entre deux formes de l'essai :

| Option | Ce qui est fait en plus | Ce que l'essai couvre |
|---|---|---|
| **A, desceller** | `openbao.sh deverrouiller controle` (lit la clé de descellement et le jeton root, jamais affichés), puis pods de la TSA et de Chains recréés, comme le 18/12 | tout, provenance signée et horodatage compris |
| **B, sans desceller** | rien | admission, résolution des bundles, vérification des signatures par Tekton, digest publié |

**Risque commun, déduit et non mesuré** : au retour de Chains, les runs finis sans l'annotation `chains.tekton.dev/signed` seraient signés, avec des écritures définitives dans Zot. En A, il peut s'agir de runs d'autres sessions : le relevé les compte avant de desceller. En B, ce serait notre run, au prochain descellement, par n'importe quelle session.

**Ordre** : relevé, admission à blanc, reprise (A seulement), poussée des trois bundles, PipelineRun, Loki, extinction. L'admission passe avant la poussée : un refus doit tomber avant toute écriture définitive. Arrêt au premier écart.

| N° | Où | Prédiction | Démentie par |
|---|---|---|---|
| **TC-1** | hôte | PipelineRun rendu sous la forme de `s4b.sh` : égal à `s4b-sources-2` hors deux valeurs (nom, digest de la pipeline) ; admis par les règles Kyverno du dépôt ; cité par tag, refusé par `tekton-references` | une troisième valeur, un refus, un témoin admis |
| **TC-2** | hôte | Poussée jouée sur un Zot jetable en TLS, avec les droits de `stockage/zot.json` : trois digests prévus, relus ; seconde poussée refusée ; un tag occupé arrête tout avant la première écriture ; sans mot de passe, refusée | un écart |
| **TC-3** | hôte | Contrôle de provenance : une attestation conforme est acceptée ; tâche changée, autre clé, énoncé manquant : trois écarts signalés | un contrôle aveugle |
| **TC-4** | relevé | Témoins `s4b-sources-1` et `-2` : fermeture `50dc73f7…`, 1 `.sig`, 4 enveloppes, 6 dépendances, 4 horodatages ; tags en service aux digests connus ; OpenBao scellé, Chains et TSA non prêts ; **aucun** run fini sans signature | un écart ; un arriéré, qui se montre au propriétaire avant de desceller |
| **TC-5** | admission | PipelineRun admis par le serveur ; témoin par tag refusé par `tekton-references` ; rien n'est créé | un refus |
| **TC-6** | reprise (A) | OpenBao descellé, clé `chains` identique au témoin du 01/12, TSA et Chains prêtes, jeton témoin vérifié | un écart |
| **TC-7** | poussée | Trois bundles au tag neuf `closure`, digests `fc02f34e…`, `0765bf98…`, `b55e2cca…` ; aucun autre tag ne bouge | un écart |
| **TC-8** | essai | `Succeeded=True` et `TrustedResourcesVerified=True` pour le run et ses deux TaskRuns ; fermeture rendue `7959d4bb…`, celle du pod du 25/12 | un refus, un autre digest |
| **TC-9** | essai (A) | 1 `.sig`, 2 enveloppes vérifiées par la clé de Chains ; provenance : pipeline `b55e2cca…`, tâches `fc02f34e…` et `0765bf98…`, images `92150d07…` et `c7bebae2…`, commit `6391fd43…`, 6 dépendances | un écart |
| **TC-10** | essai (A) | 2 horodatages ; dans Loki, un manifeste écrit par `poc-fermetures`, trois par `poc-build` (comme le 27/11) | un écart |
| **TC-11** | après | Liste revue et tags en service inchangés ; restent dans `builds` : le run, 2 TaskRuns, 2 pods et un volume de 1 Gio | un autre changement |

**Nom du run** : `closure-prefetch-1`, hors de `s4b-*` (que `s4b.sh` purge) et hors du motif des lanceurs. La pipeline porte le nom de celle du service ; seul `s4b.sh` lit ce nom dans le code de la branche principale (lu, `git grep`).
**Réserve DNS du 23/12** : le délai entre « Cilium prêt » et la création du run est journalisé, dix minutes au moins comme le 25/12.

### Partie jouée sur l'hôte (2026-12-25T12:29:58Z)

[tekton_cluster.sh](banc/tekton_cluster.sh) `hote` : **TC-1 à TC-3 tenues**, 0 écart au troisième passage (30 contrôles), puis au quatrième (31), après relecture. Journal : [tekton-cluster-hote.txt](resultats/tekton-cluster-hote.txt).
- **Deux passages en écart avant, tous deux sur TC-3 et dans le banc** : le certificat jetable n'avait ni identifiant d'autorité ni usage de clé, et Python le refusait. Le certificat a été corrigé, pas la vérification.
- **Run rendu, objet de l'accord** : `df475a06838ac1cde4a168b3d764befa2ba1c7a679084303df8ebe8f3935d03c`. Face au dernier run du service, seuls changent le nom et le digest de la pipeline.
- **Ajouts après relecture** : `hote` se joue seul ; `reprise` s'arrête si OpenBao est déjà descellé ; l'essai exige l'état de confiance de son option ; en A, un passage réussi d'`horodatage` est attendu avant l'essai ; Loki est compté compte par compte.
- **Étapes qui écrivent** (`reprise`, `pousser`, `essai`) : arrêt sans `ACCORD`. TC-4 à TC-11 ne sont pas jouées ; les lectures du cluster n'ont tourné sur aucun objet réel.

**Objet de l'accord d'allumage**
- Allumer les trois VM, lire l'état, puis selon l'option : desceller OpenBao et recréer les pods de la TSA et de Chains (A), ou non (B).
- Lire le mot de passe `poc-ecriture` et pousser trois bundles au tag `closure` : écriture définitive dans Zot.
- Créer le run `closure-prefetch-1`. Il réécrit la fermeture `7959d4bb…` ; en A s'ajoutent une signature, deux attestations et deux horodatages, définitifs aussi. Restent dans `builds` le run, 2 TaskRuns, 2 pods et un volume de 1 Gio.
- Éteindre sans forcer, après lecture de Loki et si la session de la brique 16 n'utilise pas les VM.
- **Repli décidé d'avance** : si le relevé trouve des runs finis sans signature, Chains les signerait à son retour. Rien n'est descellé ni poussé, les VM sont éteintes proprement et la question revient au propriétaire. Pas d'attente VM allumées.
- **Premier passage** : `releve admission` seuls. Le contrôle de provenance n'a jugé que des attestations fabriquées par le banc ; `s4b-sources-1` sera sa première donnée réelle.

**Autres écrivains pendant l'allumage** (lus dans le code de la branche principale)
- `rattrapage`, chaque minute, avec ou sans OpenBao : crée le run du commit de tête s'il manque. Le relevé vérifie que ces runs existent.
- `horodatage`, chaque minute, réussit seulement si OpenBao est descellé : en A, il horodate aussi toute enveloppe en retard d'autres objets. Son premier bilan est journalisé.
- Scans planifiés : planning et dernier lancement affichés par le relevé.

### Cluster allumé : relevé du 2026-12-25T12:44:07Z, un écart, et correction du contrôle

Accord du propriétaire : « 1 » (option A, desceller). VM allumées de 12:41:30Z à 12:41:46Z, Cilium prêt à 12:44:00Z. Admission à blanc tenue (TC-5, 12:44:24Z).
- **Écart de TC-4** : 8 runs finis sans `signed=true` (attendu 0). Tous portent `signed=failed` et 3 essais, sans autre écriture de Chains depuis le 01/12. Ce sont des essais négatifs de la brique 08.
- **Ils n'attendent pas de signature** : `Reconciled` (Chains 0.29.9, `pkg/chains/annotations/annotations.go`) tient `failed` pour terminé, et le redémarrage de Chains du 18/12, OpenBao descellé, ne les a pas touchés.
- **Repli non appliqué** : la condition donnée au propriétaire était « d'anciens lancements attendent une signature ». Le contrôle comptait plus large ; il ne compte plus que les runs sans annotation, et affiche les autres. Correction faite après la mesure, dite comme telle.

### Essai joué (2026-12-25, 12:44:50Z à 12:55:18Z) : TC-4 à TC-11 tenues, après la correction dite plus haut

Journal : [tekton-cluster-reel.txt](resultats/tekton-cluster-reel.txt).
- **TC-4, TC-5** : relevé et admission rejoués après correction, 37 contrôles, 0 écart. La provenance de `s4b-sources-1`, première donnée réelle du contrôle, est conforme.
- **TC-6** : OpenBao descellé à 12:45:00Z, clé `chains` inchangée, TSA et Chains prêtes, jeton témoin vérifié. Premier passage d'`horodatage` : 0 horodatage rattrapé, 2 enveloppes refusées et 1 anomalie, les mêmes nombres que le 27/11 ; leur cause n'a pas été lue.
- **TC-7** : trois bundles poussés de 12:46:20Z à 12:46:23Z aux digests prévus, relus ; aucun autre tag n'a bougé.
- **TC-8** : `closure-prefetch-1`, de 12:54:06Z à 12:54:29Z. Run et TaskRuns : `Succeeded=True`, `TrustedResourcesVerified=True`. Fermeture `7959d4bb…`, **identique à celle du pod du matin**.
- **TC-9** : une signature et deux attestations, vérifiées par la clé de Chains ; provenance conforme (pipeline, deux tâches, deux images, commit, 6 dépendances).
- **TC-10** : deux horodatages ; dans Loki, 3 manifestes par `poc-ecriture`, 1 par `poc-fermetures`, 3 par `poc-build`, 2 par `poc-horodatage`.
- **TC-11** : liste revue et tags inchangés, un seul run créé. Chains n'a écrit que sur les trois objets de l'essai ; les 8 runs `failed` n'ont pas bougé.

**Réserves** : un seul run, un seul projet, `gomod` et `npm` ; dix minutes d'attente après « Cilium prêt », donc rien de neuf sur les refus DNS au démarrage. Aucune brique ne consomme cette fermeture. Alertes Grafana non lues.
**Reste dans le cluster et dans Zot** : le run, 2 TaskRuns, 2 pods, un volume de 1 Gio ; trois bundles au tag `closure` ; signature, attestations et horodatages de la fermeture.

**Extinction** : Loki lu avant ; `sc-build` et `sc-stockage` lues fermées à 12:55:45Z, `sc-confiance` à 12:57:19Z, sans forcer. OpenBao se rescellera donc au prochain allumage.

**Compléments (2026-12-25T12:59:01Z)**
- **Annotation `signed=true`** sur le run et ses deux TaskRuns : attendue par le banc, mais non contrôlée par lui ; relue dans la copie du run, trois sur trois.
- **Traces non relues avant l'extinction** : seul `audit-zot` l'a été. Le descellement (audit d'OpenBao), la suppression des pods de Chains et de la TSA et la création du run (`audit-k8s`) sont à relire dans Loki au prochain allumage ; des lignes ont pu se perdre à l'arrêt, comme le 23/12. *(Additif du 2026-12-25T19:40:58Z : relues dans Loki, présentes, voir [cadrage-consommateurs.md](cadrage-consommateurs.md).)*

## Seconde pipeline, avec la tâche `6a97118d…` : prédictions (2026-12-27T17:31:24Z, avant toute répétition)

La tâche `prefetch-gomod` a été signée de nouveau (image `6f9359b1…`). La pipeline cite son bundle par digest : elle est donc à signer de nouveau. `publier-fermeture` ne change pas. Le tag devient `closure-da50a7cc` ;
le tag `closure` et les fichiers signés du 25/12 restent en place.

| N° | Prédiction de la répétition (clés jetables) | Ce qui la démentirait |
|---|---|---|
| TK2-1 | Mêmes contrôles que le 25/12, sans écart ; la tâche signée redonne le bundle `6a97118d…` | un écart |
| TK2-2 | Hors signature, une seule ligne diffère de la pipeline signée le 25/12 : le digest de `prefetch-gomod` | une autre ligne |

### Verdicts de la répétition (2026-12-27T17:31:39Z)

**TK2-1 et TK2-2 tenues.** Première répétition : 51 contrôles, 0 écart ; empreintes épinglées ; seconde : 53 contrôles, 0 écart ([journal](resultats/tekton-da50a7cc-repetition.txt)). En changeant le seul digest de
`prefetch-gomod` dans la pipeline signée le 25/12, on retrouve l'empreinte hors signature. La clé des tâches n'a pas été lue ; `signer` sans accord s'arrête.

**Objet de l'accord à demander**
- rendu : `cbc857ace1def446295bd378407d4f902a9115ffd0810713109a331076f31bb3`
- signée, hors ligne de signature : `3c9f8a33311fe736757fdf64a13065349fd247e8cf89d3e13ac38289bbc96d34`
- écrite dans `pod/prefetch-sources-sample-app.closure-da50a7cc.signee.yaml`.

**Hors de cet accord** : bundles dans Zot, allumage, run Tekton, liste revue, mise en service. `tekton_cluster.sh` reste à adapter après la signature, qui fixe le digest du bundle ; `publier-fermeture` étant déjà dans Zot,
seuls deux bundles seront à pousser.

### Signature réelle de la seconde pipeline (2026-12-27T17:47:20Z)

**Pipeline signée avec la clé des tâches**, sur l'accord du propriétaire : « Oui », en réponse à « Je signe la pipeline `prefetch-sources-sample-app` avec la clé des tâches ? ».
- [Journal](resultats/tekton-da50a7cc-signature.txt), de 17:47:09Z à 17:47:11Z, 53 contrôles, 0 écart ; les deux empreintes de l'accord sont retrouvées.
- Fichier : [pod/prefetch-sources-sample-app.closure-da50a7cc.signee.yaml](pod/prefetch-sources-sample-app.closure-da50a7cc.signee.yaml), sha256 `3c780e4d94a7fa3a3de87339a16b78383eecb86554c04b65c18a8cc2a12777b9` ; relu à part, accepté par
  `taches.pub`. Hors signature, seul le digest de `prefetch-gomod` diffère de la pipeline du 25/12.
- Bundle prévu : `sha256:c8a081d255a7d337f01fea88539f4b2975ae517de9d1ce4ad598abb6d7367297`. **Ni publié, ni en service.**

## Second essai dans le cluster, image `6f9359b1…` : prédictions (2026-12-27T17:48:18Z, avant l'étape `hote` et tout allumage)

Même banc, même ordre et mêmes arrêts que le 25/12. Ce qui change : le run s'appelle `closure-prefetch-2` ; deux bundles à pousser au tag `closure-da50a7cc`, celui de `publier-fermeture` étant déjà dans Zot ; et la fermeture attendue,
`7959d4bb…`, est **déjà publiée, signée et horodatée** par `closure-prefetch-1`. Le run doit donc s'ajouter à ces preuves, comme `s4b-sources-2` après `s4b-sources-1`.

| N° | Où | Prédiction | Ce qui la démentirait |
|---|---|---|---|
| T2-1 | hôte | TC-1 à TC-3 tenues avec les nouvelles valeurs ; run rendu égal à celui du service hors nom et digest de la pipeline | un écart |
| T2-2 | relevé | tags du 25/12 inchangés ; fermeture : 1 `.sig`, 1 `.att`, 2 horodatages ; provenance de `closure-prefetch-1` conforme (tâche `fc02f34e…`, image `92150d07…`) ; aucun run en attente de signature | un écart |
| T2-3 | admission | run admis à blanc ; témoin par tag refusé | un refus |
| T2-4 | reprise | OpenBao descellé, clé `chains` inchangée, TSA et Chains prêtes, jeton témoin vérifié | un écart |
| T2-5 | poussée | `6a97118d…` et `c8a081d2…` aux digests prévus ; aucun autre tag ne bouge | un écart |
| T2-6 | essai | run et TaskRuns `Succeeded` et vérifiés ; fermeture rendue `7959d4bb…` | un autre digest |
| T2-7 | essai | 1 `.sig`, 1 `.att` portant 4 énoncés, 4 horodatages ; provenance du nouveau run : `c8a081d2…`, `6a97118d…`, `0765bf98…`, images `6f9359b1…` et `c7bebae2…`, commit, 6 dépendances ; `signed=true` sur les trois objets | un écart |
| T2-8 | Loki | manifestes écrits : 2 par `poc-ecriture`, 1 par `poc-fermetures`, 3 par `poc-build`, 2 par `poc-horodatage` | un autre compte |
| T2-9 | après | liste revue et autres tags inchangés ; un seul run créé ; restent le run, 2 TaskRuns, 2 pods, un volume de 1 Gio | un autre changement |

### Partie jouée sur l'hôte (2026-12-27T17:48:41Z)

**T2-1 tenue** : 27 contrôles sans écart, puis 28 avec le run épinglé ([journal](resultats/tekton-cluster-da50a7cc-hote.txt)). Run rendu, objet de l'accord : `9249ed79bb837bac5e1b9a0e195579e9d69b4137fa71fb38bc4d12606144a7b6`.
Les étapes qui écrivent s'arrêtent sans accord. T2-2 à T2-9 demandent le cluster et ne sont pas jouées.

**Objet de l'accord d'allumage à demander**
- Allumer les trois VM, relancer Alloy, lire l'état, desceller OpenBao et recréer les pods de la TSA et de Chains.
- Pousser deux bundles au tag `closure-da50a7cc`, puis créer le run `closure-prefetch-2` : écritures définitives dans Zot, dont une signature, deux attestations et deux horodatages de plus sur `7959d4bb…`.
- Lire Loki, puis éteindre. Restent dans `builds` le run, 2 TaskRuns, 2 pods et un volume de 1 Gio.
- **Repli** : un run d'une autre session en attente de signature, ou un écart au relevé, arrête tout avant de desceller.

**Heures** : OpenBao étant scellé à l'allumage, l'allumage se fait hors des fenêtres de rattrapage des scans (09:30 à 10:30, 11:15 à 12:15, 13:15 à 14:15 UTC).

### Retouches après relecture du conseiller (2026-12-27T17:52:05Z)

- **Course corrigée avant tout lancement** : l'essai exigeait `signed=true` sur trois objets, mais n'en attendait que deux. Il attend maintenant les trois. Étape `hote` rejouée : 28 contrôles, 0 écart.
- **Secrets lus par `reprise` et `pousser`, jamais affichés**, à nommer dans l'accord : clé de descellement et jeton root d'OpenBao, mot de passe `poc-ecriture` de Zot.
- **Deux générations de preuves sur `7959d4bb…`** : l'artefact d'essai portera pour toujours les attestations de `fc02f34e…` et de `6a97118d…`. Lu dans `porte.rego` (`_fermeture_prouvee`, l. 155) : une seule attestation valable suffit à la
  porte. Rien ne casse, mais une génération listée couvre alors l'artefact entier.
- **À reprendre plus tard** : `publication_cluster.sh`:119 attend « 1 1 2 », faux après ce run ; `suite/taches-closure.patch` liste `fc02f34e…`, à remplacer ou compléter par `6a97118d…` le jour d'une décision sur la liste revue.
- **Ordre de lancement** : `releve admission` seuls d'abord, car leurs contrôles neufs n'ont jugé aucun objet réel ; `loki` dans un appel à part, avant l'extinction, même si l'essai est en écart.

### Second essai joué (2026-12-28, 16:22:37Z à 16:41:32Z)

Accord du propriétaire : « 1 », en réponse à « J'allume les VM et je descelle OpenBao pour publier les deux bundles dans Zot et jouer l'essai `closure-prefetch-2` dans Tekton ? ».
Journal : [tekton-cluster-da50a7cc-reel.txt](resultats/tekton-cluster-da50a7cc-reel.txt).

| N° | Mesuré | Verdict |
|---|---|---|
| T2-2, T2-3 | relevé et admission, 40 contrôles, 0 écart ; provenance de `closure-prefetch-1` conforme ; aucun arriéré | **tenues** |
| T2-4 | OpenBao descellé à 16:25:56Z, clé `chains` inchangée, TSA et Chains prêtes, jeton témoin vérifié ; `horodatage` : 0 rattrapé, 2 enveloppes refusées et 1 anomalie, comme le 25/12 | **tenue** |
| T2-5 | `6a97118d…` et `c8a081d2…` publiés à 16:26:44Z et 16:26:46Z aux digests prévus ; aucun autre tag n'a bougé | **tenue** |
| T2-6 | `closure-prefetch-2`, de 16:35:45Z à 16:36:17Z : `Succeeded` et vérifié, run et TaskRuns ; fermeture `7959d4bb…` | **tenue** |
| T2-7 | 1 `.sig`, 1 `.att` à 4 énoncés, 4 horodatages ; provenance conforme (`c8a081d2…`, `6a97118d…`, `0765bf98…`, `6f9359b1…`, `c7bebae2…`, commit) ; `signed=true` trois fois | **tenue** |
| T2-8 | `poc-ecriture` 2, `poc-fermetures` 1, `poc-horodatage` 2, mais **`poc-build` 2 au lieu de 3** | **démentie** |
| T2-9 | liste revue et tags inchangés ; un seul run créé ; volume de 296 Kio réels | **tenue** |

- **T2-8, cause** : Chains n'a pas réécrit le `.sig`, déjà posé par `closure-prefetch-1` sur le même digest. Relu dans Loki, `s4b-sources-2` (Hermeto, 01/12) avait fait de même : deux `.att`, pas de `.sig`. La prédiction était fausse, pas
  l'essai. La signature en place est vérifiée par `cosign` avec la clé de Chains. Le code de Chains n'a pas été lu sur ce point.
- **DNS** : aucun flux refusé dans `builds` depuis 16:35:30Z (Hubble), le run partant dix minutes après « Cilium prêt ».
- **Traces lues avant l'extinction** : `audit-zot`, et 173 lignes d'`audit-k8s` sur le run. Le descellement n'a pas été cherché ligne à ligne.
- **Scans** : aucun Job créé.

**Ce que cela montre** : la tâche et la pipeline signées avec `da50a7cc…` passent par Tekton, sous vérification de signature, et rendent la même fermeture que la version précédente. **Ce que cela ne montre pas** : un autre projet, un
autre type que `gomod` et `npm`, une consommation par les briques 05 et 06 avec ces bundles. closure reste **hors service** : ni liste revue, ni pipeline de service changées.

**Restent** : le run, 2 TaskRuns, 2 pods et un volume dans `builds` ; deux tags dans Zot ; deux attestations et deux horodatages de plus sur `7959d4bb…`. Copies hors de git : `~/.cache/supply-chain-argo-l3/remplacant-go/tekton-reel-2`.
