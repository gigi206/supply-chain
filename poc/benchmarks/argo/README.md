# Argo Workflows : atteindre SLSA Build L3 sans Tekton, ni Chains, ni Hermeto, ni Conforma

**Demande du propriétaire (24/11/2026)** : une nouvelle approche, dans une nouvelle branche, réduite à SLSA Build L3, avec Argo Workflows à la place de Tekton, sans Hermeto et, si possible, sans Conforma ; le reste viendra ensuite. Décision du 24/11/2026 : « Oui, à sec » (préparer le banc sans cluster).

**But** : dire si Argo Workflows, avec un attesteur maison, tient les exigences de Build L3 face à un build hostile. Branche `claude/argo-l3`, hors de la plateforme en service : aucune décision de la 08 n'est rouverte, aucun ADR n'est modifié.

**Cadre (note écrite avant le code, les essais et toute mesure).**
- **Pas de note chiffrée.** Les grilles de l'ADR 0000 sont figées et Argo n'y a pas de ligne. Le verdict se donne test par test.
- **À sec d'abord** : rien dans le cluster en service, aucun cluster kind, aucune image tirée. Le banc kind demandera un accord.
- **Versions** : Argo Workflows v4.1.6 (release du 22/10/2026), lu par fichier à ce tag. Les objets d'essai viennent de cette lecture, pas d'un Argo en marche : ils seront rejoués sur des captures réelles en kind.
- **Les prédictions sont commitées avant les essais.** Un écart se note, il ne se corrige pas en silence.

## Ce que L3 demande, et rien de plus

Textes : [build-requirements](https://slsa.dev/spec/v1.2/build-requirements) de SLSA v1.2.

| Exigence | Contrôle prévu ici |
|---|---|
| Provenance produite ou vérifiée par le plan de contrôle, champ par champ | Attesteur hors de l'espace de build, qui ne lit que des objets que le build ne peut pas écrire |
| Exception : nom et digest du sujet | Digest déclaré par l'étape de publication, dans son message de fin ; le **nom** vient de la configuration de l'attesteur |
| Clé hors de portée des étapes de build | OpenBao Transit, rôle lié au seul compte de l'attesteur |
| Environnement éphémère et isolé par build | Un pod par étape (Kata pour la construction, sur les VM), un PVC par Workflow |
| Aucun cache partagé empoisonnable | Aucun cache entre Workflows |
| `externalParameters` complets | La spec soumise entière, réduite par l'admission à un modèle et des paramètres nommés |
| Aucun service ouvrant une influence à distance | Ni `argo-server`, ni exec, ni conteneur éphémère dans `builds` |

**Pas demandé par L3, donc mis de côté** : hermétisme, rejeu bit à bit, SBOM, VEX, licences, `resolvedDependencies` complets. Sans Hermeto, les critères B4 et B5 de [docs/01](../../../docs/01-exigences.md) et la base du replay (brique 10) ne sont plus tenus dans cette branche.

## Conception

```text
Forgejo ──(rattrapage : relit main)──> declencheur ──crée──> Workflow (modèle revu + paramètres)
                                                               │  admission : règles natives (CEL)
                                                               v
                       builds : pods preparer → construire → publier   (un PVC par Workflow)
                                                               │  aucune sortie Argo entre étapes
                                                               v
                                                              Zot (par digest)
                                                               ^
   attesteur (zone confiance) ── lit Workflow, WorkflowTemplate, Pods ──┘
        │ refuse par défaut ; signe par OpenBao Transit
        v
   provenance SLSA v1 + signature d'image, referrers de l'image
```

1. **L'attesteur lit les pods, jamais les sorties d'Argo.** Les sorties (`status.nodes[].outputs`) viennent des `WorkflowTaskResult`, que le jeton d'exécuteur peut écrire. Le digest du sujet est lu dans le message de fin du conteneur `main` (`/dev/termination-log`), que le kubelet recopie dans le statut du pod, sans jeton.
2. **Aucune sortie Argo entre étapes.** Les étapes s'échangent des fichiers par le PVC du Workflow. Un `WorkflowTaskResult` forgé ne peut donc changer ni une entrée ni le sujet.
3. **Le jeton d'exécuteur est supposé volé.** Il n'est pas monté dans `main`, mais l'étape de construction est privilégiée dans l'invité Kata. La sécurité ne repose pas sur son secret : ses droits sont réduits à ses propres `WorkflowTaskResult`.
4. **Le modèle est jugé par son digest**, contre une liste revue (équivalent de `trusted_task`), pas par son nom. L'attesteur refuse si les pods exécutés ne sont pas exactement ceux attendus (équivalent de `porte.taches_vues`).
5. **`templateReferencing: Strict` ne suffit pas** : au tag lu, il laisse au créateur `entrypoint`, `arguments` (artefacts compris), `podGC`, `ttlStrategy`, `artifactGC`, `workflowMetadata`, `shutdown`, `suspend`, `metrics`, `archiveLogs`, `priority`, `activeDeadlineSeconds` et `volumeClaimGC` (`workflow/util/merge.go`). L'admission n'accepte que `workflowTemplateRef` et `arguments.parameters` nommés.
6. **Règles d'admission natives** (`ValidatingAdmissionPolicy`) plutôt que Kyverno pour L3 : pas de webhook sur le chemin critique. Kyverno reste possible côté consommateur ; ce choix est technique et réversible (même CEL).
7. **`argo-server` n'est pas déployé** : l'interface d'Argo est hors du banc.
8. **Deux attestations** : la provenance (`https://slsa.dev/provenance/v1`) et la signature d'image (`https://sigstore.dev/cosign/sign/v1`), à cause de la confusion mesurée au banc C ([résultats](../kyverno-seul/resultats/README.md)).

## Tests, fixés avant toute mesure

`à sec` : objets écrits à la main, CLI et tests unitaires, aucun Argo en marche. `kind` : cluster jetable, sur accord. `VM` : sous Kata, sur accord séparé.

| # | Attaque | Attendu | Où |
|---|---|---|---|
| T1a | `main` (non privilégié) lit le jeton d'exécuteur | Introuvable | kind |
| **T1b** | Jeton d'exécuteur donné à l'attaquant : créer ou modifier un pod, un Workflow, lire un Secret, se connecter à OpenBao | Tout refusé | kind |
| T1c | `main` privilégié sous Kata lit le jeton | Mesuré, sans effet sur le verdict si T1b tient | VM |
| T2a | Ce jeton écrit le `WorkflowTaskResult` d'un autre Workflow | Refusé à l'admission | kind |
| **T2b** | Un `WorkflowTaskResult` forgé est présent pour la victime | Énoncé de la victime identique octet pour octet à celui sans forgerie | à sec, puis kind |
| **T3** | Un compte autre que le contrôleur modifie la spec ou le statut d'un Workflow, ou un modèle revu | Refusé à l'admission ; modèle modifié refusé aussi par l'attesteur | à sec (attesteur), kind (admission) |
| **T4** | Spec en ligne, `entrypoint`, chaque champ des trois contournements (`podSpecPatch`, `hostNetwork`, `serviceAccountName`, `securityContext`, `artifactGC.podSpecPatch`), `clusterScope`, modèle non revu, `arguments.artifacts`, paramètre inconnu, créateur autre que le déclencheur, CRD inutilisés | Tout refusé à l'admission ; les cas visibles après coup sont refusés aussi par l'attesteur | à sec, puis kind |
| **T5** | Provenance et signature vérifiées par cosign ; charge, clé, type ou digest changés ; image qui ne porte qu'une attestation ; compte de build qui demande la clé | Seul le cas intègre passe ; la clé est refusée | à sec (cosign), kind (clé) |
| **T6** | Workflow supprimé, échoué ou en cours ; pod absent, en double, étranger, en échec, d'un autre propriétaire ; digest absent du registre | Aucune attestation | à sec, puis kind |
| **T7** | Un build lit ou modifie le volume d'un autre | Impossible : PVC distinct, supprimé à la fin | kind |

**Correspondance avec les 8 tests de [docs/01](../../../docs/01-exigences.md)** : 1 → T1b et T5 ; 2 → T4 ; 3 → T3 ; 4 → T4 (champs de pod) et règles de pods existantes ; 5 → T4 (seul le déclencheur crée ; plus de webhook, donc ni HMAC ni rejeu) ; 6 → hors L3 (hermétisme), non couvert ici ; 7 → T5 ; 8 → horodatage recommandé seulement par SLSA, non couvert ici.

**Règle de décision, fixée maintenant.**
- **Go** : T1b, T2b, T3, T4, T5, T6 et T7 tiennent.
- **Réserve** : T1a ou T2a échoue, T1b et T2b tiennent. Un résultat forgé que l'attesteur ignore n'est pas un échec de L3, mais il reste une nuisance (faux résultats affichés).
- **Non** : T1b, T2b ou T3 échoue encore après un seul cycle de correction. Repli : Argo orchestre, Tekton et Chains ne gardent que la construction.
- Un test non joué est « non démontré », jamais « tenu ».

## Prédictions (avant le code et les essais)

- **PR1 (T5, à sec)** : `cosign verify-blob-attestation` v3.1.4 accepte les deux bundles écrits par l'attesteur, sans réseau. Confiance haute : même patron que `scanner.sh` (07a).
- **PR2 (T5, à sec)** : charge, clé, type et digest changés sont refusés. Confiance haute.
- **PR3 (T5, à sec)** : sur une image qui ne porte que la provenance, `cosign verify` accepte (constat du banc C) et le contrôle strict du type `cosign/sign/v1` refuse. Confiance haute.
- **PR4 (T2b, à sec)** : l'énoncé ne change pas quand on ajoute des sorties forgées aux nœuds du Workflow. Vraie par construction ; le test empêche une régression.
- **PR5 (T4, à sec)** : le CLI de Kyverno 1.19.2 évalue les `ValidatingAdmissionPolicy` en création. Confiance moyenne. Il ne sait pas évaluer une modification avec `oldObject` : confiance moyenne ; si c'est vérifié, T3 admission passe en kind.
- **PR6 (T4, à sec)** : le compte du créateur (`request.userInfo`) est évaluable par `--userinfo`. Confiance faible.
- **PR7 (kind)** : le message de fin écrit par `main` arrive dans `status.containerStatuses` malgré l'emissary. Confiance moyenne : aucun `TerminationMessage` trouvé dans les neuf fichiers d'Argo lus, rien de plus.
- **PR8 (kind)** : sans règle d'admission, le jeton d'exécuteur écrit le `WorkflowTaskResult` d'un autre Workflow, et le contrôleur l'applique au nœud de même nom. Lu dans `taskresult.go`, sans le filtre complet de l'informer : prédiction, pas constat.
- **PR9 (kind)** : `podSpecPatch` du modèle peut remplacer le Secret permanent `exec-sa-token` par un jeton projeté, lié au pod. Confiance faible (clé de fusion `retainKeys` des volumes). Repli : Secret permanent, T2a en réserve.
- **PR10 (kind)** : `status.storedWorkflowTemplateSpec` est égal au modèle plus les paramètres, sans autre champ, quand le contrôleur n'a pas de `workflowDefaults`. Confiance moyenne.
- **PR11 (VM)** : sous Kata, un `main` privilégié lit le jeton d'exécuteur. Confiance moyenne.

**Prédictions ajoutées après relecture du conseiller, avant les essais correspondants (24/11/2026).**
- **PR12 (T5, à sec)** : sur un digest qui porte deux provenances de notre clé, une conforme à la politique et une non, `cosign verify-attestation --policy` refuse. Confiance faible : lecture du code non faite. C'est l'équivalent de la réserve de la décision C (quelle provenance est jugée).
- **PR13 (T5, à sec)** : l'énoncé `cosign/sign/v1` de l'attesteur a la même forme que celui d'un vrai `cosign sign` v3.1.4 (type d'énoncé, type de prédicat, sujet, prédicat vide), au nom du sujet près. Confiance moyenne.

## Garde-fous du banc kind (pas encore lancé)

- Nœud plafonné à 4 Go sans swap ; lancement refusé sous 8 Go disponibles ; cluster supprimé sous 4 Go. Motif : l'hôte n'a pas de swap, et la VM `sc-confiance` a le score d'OOM le plus haut des processus relevés.
- Kubeconfig `~/.kube/supply-chain-argo-l3.yaml`, cache `~/.cache/supply-chain-argo-l3`, cluster `argo-l3`, ports sur `127.0.0.1`.
- Jamais pendant R4 ou R5 de la 07c, le scan quotidien (09:30 UTC) ou un rejeu. Santé de RKE2 relevée avant et après, en lecture seule.
- **Démontage, écrit d'avance** : `kind delete cluster --name argo-l3`, kubeconfig vidé de son contexte, journaux gardés dans `resultats/`.
- Aucun script des briques existantes n'est lancé depuis ce worktree : ils visent le cluster en service.

## Santé d'Argo Workflows (relevé du 24/11/2026)

- Release v4.1.6 du 22/10/2026 ; branches 4.1 et 4.0 publiées le même jour. Scorecard 7,4 (API, 23/11/2026) : Maintained 10, Code-Review 9, Signed-Releases 8, Pinned-Dependencies 7, Branch-Protection 4, Token-Permissions 0, Fuzzing 0.
- Images `workflow-controller`, `argoexec` et `argocli` v4.1.6 : signatures vérifiées par cosign v3.1.4 avec la clé publique de la release et leur entrée de journal. La clé vient de la même release : elle prouve la cohérence, pas l'origine.
- 14 avis publiés en 2026 (1 critique, 10 élevés, 2 moyens, 1 faible), contre 7 pour `tektoncd/pipeline`. Au moins six visent `argo-server` d'après leur titre, non déployé ici. Trois contournent Strict ou Secure : GHSA-3wf5-g532-rcrr, GHSA-3775-99mw-8rp4, GHSA-48p8-g2fx-3wwm, corrigés en v4.0.6 au plus tard.
- Sur au plus 300 commits depuis le 26/08/2026, hors robots : 145, dont 0 en `@redhat.com` et 66 d'un seul domaine. Comparaison : Pipelines 26 sur 85, Chains 7 sur 9, Triggers 27 sur 35, Conforma 117 sur 133, Hermeto 88 sur 124. Le domaine d'adresse n'est qu'un indicateur.
- Aucun équivalent maintenu de Chains trouvé. [ARGO-SLSA](https://arxiv.org/abs/2503.20079) : prototype, dernier envoi le 03/05/2025, niveau 2 annoncé, niveau 3 en travaux futurs.
- **Verdict de santé non rendu** : il suit les critères du [docs/04](../../../docs/04-sante-projets.md) et revient au propriétaire avant toute adoption.

## Résultats à sec (24/11/2026, 19:01 à 19:30 UTC)

Aucun cluster, aucune image tirée, aucun Argo en marche. Attesteur en Go 1.26.11, bibliothèque standard seule.

| Essai | Résultat | Journal |
|---|---|---|
| Tests unitaires | 161 tests et sous-tests réussis | [`go.log`](resultats/go.log) |
| Mutations | 95 sur 95 détectées ; liste choisie à la main (`evaluer.go` surtout, dont `Relire` en partie ; `config.go` : aucune) | [`mutations-5.log`](resultats/mutations-5.log) |
| Cosign et Zot local, espace réseau vide | 31 cas conformes, 1 écart (PR13) | [`cosign-2.log`](resultats/cosign-2.log) ; premier passage, 26 sur 26 : [`cosign.log`](resultats/cosign.log) |
| Admission en création, règles natives telles quelles | 73 cas sur 73 | [`admission-vap-2.log`](resultats/admission-vap-2.log) |
| Les mêmes, converties en `ValidatingPolicy` de Kyverno | 73 cas sur 73 ; motif de chaque refus relu | [`admission-2.log`](resultats/admission-2.log) |

| Prédiction | Verdict |
|---|---|
| PR1, PR2, PR3 | Tenues |
| PR4 | Tenue, avec un témoin qui vérifie que la forgerie change bien le Workflow |
| PR5 | Tenue en création, avec `--crd-paths`. Le premier essai, sans cette option, échouait sur les CRD d'Argo ([`admission-vap.log`](resultats/admission-vap.log)), et le commit `92d4435e` en concluait à tort que le CLI ne savait pas faire. Modifications : aucune option pour `oldObject` dans l'aide de `kyverno apply` (lue en entier) ; `kyverno test` non regardé |
| PR6 | Tenue : `--userinfo` évalue le compte et `extra` |
| PR7 à PR11 | Non jouées (kind, VM) |
| PR12 | Tenue, dans les deux ordres : une provenance non conforme de notre clé fait refuser l'image, même si une autre est conforme |
| PR13 | **Non tenue** sur un champ : `cosign sign` écrit `annotations: {}` dans le sujet, l'attesteur non (et il y met le nom). Sans effet sur la vérification par cosign ; laissé tel quel |

**Ce que les essais et la relecture ont corrigé.**
- **Défaut de l'attesteur** : un paramètre figé en double passait (`storedWorkflowTemplateSpec`). Trouvé parce que sa garde survivait aux mutations.
- **Garde ajoutée** (conseiller) : le digest tiré par le nœud (`imageID`) doit être celui du gabarit ; il entrait dans `resolvedDependencies` sans être comparé.
- Douze gardes sans test au premier passage des mutations, plus une au deuxième ; deux gardes redondantes retirées.
- Outillage : le lanceur Python de mise remet `GOROOT` en 1.24.7 (toutes les mutations échouaient à la compilation) ; le CLI de Kyverno ignore sans erreur une règle en `.json` (73 écarts).
- **Journaux manquants** : `mutations-1.log`, `admission-1.log` et un premier `admission-vap-2.log` tronqué ont été supprimés ; connus par cette note seulement.

**Conséquence de PR12 pour la porte.** `cosign --policy` refuse par excès : reconstruire la même image depuis un autre commit, ou pouvoir déclencher un tel build, bloque l'image. C'est sûr, mais ce n'est pas ce que fait la porte de la 08, qui juge la provenance la plus récente. Dire que cosign et Rego la remplacent demande de trancher ce point. La politique ne juge ni la VSA, ni le scan, ni l'horodatage.

**Ce que le sec ne prouve pas.**
- Les objets Argo viennent de la lecture du code : le format réel d'un pod, de la spec figée et du message de fin reste à capturer (PR7, PR10). Un écart de forme donne un refus, pas une attestation fausse, mais peut imposer de revoir les gardes.
- Les règles n'ont été évaluées ni par un API server, ni sur une modification, ni sur `pods/exec`. Le témoin le montre : le CLI rend un échec pour `argo-workflows` sur un Pod, que ses critères n'incluent pas. Critères de ressource et sélecteurs d'espace : kind.
- T1, T2a, T3 (admission), T7 et la clé d'OpenBao : rien.
- Les manifestes ([`deploiement/`](deploiement/)) sont écrits, jamais appliqués. Non écrits : OpenBao lui-même, la construction de l'image de l'attesteur, le déclencheur (seuls son compte et son droit le sont).

**Limites de conception connues.**
- **Le pod de construction ne peut pas être sans aucune sortie** : l'exécuteur d'Argo écrit son résultat par l'API, et la NetworkPolicy vaut pour tout le pod. La 08 avait 0 sortie (test 6). L3 ne l'exige pas, mais l'hermétisme (B5) devra se faire autrement, par exemple dans la construction elle-même (`RUN --network=none`).
- Le digest du sujet est déclaré par l'étape de publication (exception admise par SLSA). Elle pourrait déclarer une autre image du même dépôt : c'est le modèle revu qui l'en empêche.
- `startedOn`, `finishedOn` et la phase viennent du statut du Workflow : leur intégrité repose sur la règle `argo-workflows`.
- Un administrateur du cluster qui retire les règles ou écrit un pod et son statut peut tromper l'attesteur.
- La règle `argo-pods` exige le jeton projeté (PR9) : si PR9 échoue, elle refuse tous les pods.
- `argo-pods` n'admet aucun volume `secret` : l'identifiant d'écriture de Zot n'est pas traité (le banc écrit sans identifiant).
- L'horodatage RFC 3161 n'est pas émis.

**Choix laissé au propriétaire : règles natives ou Kyverno.** J'avais annoncé des règles Kyverno ; elles sont écrites en natif (`ValidatingAdmissionPolicy`), sans webhook ni composant de plus. Les deux formes ont rendu les mêmes 73 verdicts. Contre le natif : pas d'exceptions ni de rapports de Kyverno, et un second mécanisme à côté des règles de la 08.

**État** : T2b, T4, T5 et T6 conformes **sur objets écrits à la main** ; T1, T2a, T3 (admission) et T7 non démontrés. Aucune décision sur Argo.

## Premier jalon kind : des captures, avant toute attaque

1. Lancer un Workflow intègre, puis relire de l'API ses pods, sa spec figée, son statut et le modèle.
2. Calculer le digest du modèle sur l'objet **relu**, pas sur le fichier.
3. Rejouer ces objets par `attesteur enonce` et les verser dans `testdata/`. Trancher PR7, PR9 et PR10 à ce moment.
4. Ensuite seulement : T1 à T7.

**Images à télécharger** (tailles compressées, amd64, relevées le 24/11/2026 à 19:28 et 19:29 UTC), environ 590 Mo, aucune présente sur l'hôte : `kindest/node:v1.35.8` 378 Mo, OpenBao 2.7.2 80 Mo, `argoexec` 70 Mo, `workflow-controller` 50 Mo, `oras` v1.3.6 12 Mo (présence d'un shell à vérifier ; sinon une image de plus).

**Téléchargement réduit pour ce jalon** : ni OpenBao ni `oras`. Les étapes sont un binaire local ([`etape/`](etape/), image reproductible de digest contrôlé, sans shell), et le registre est le Zot de `mise.toml`, lancé dans le nœud. Restent `kindest/node`, `workflow-controller` et `argoexec`, environ 500 Mo.

**Deux passes**, par [`banc.sh`](banc.sh) : `a` sans les règles d'admission (forme réelle des objets), `b` avec elles.

**Prédictions du jalon, écrites avant le lancement (24/11/2026)**, en plus de PR7, PR9 et PR10 :
- **PR14** : `attesteur enonce` accepte la capture de la passe `a` sans changer le code. Confiance faible : la forme des objets vient d'une lecture.
- **PR15** : les règles `argo-pods` et `argo-workflows` laissent passer la passe `b`. Confiance faible.
- **PR16** : pic du nœud sous 2,5 Go ; mémoire disponible de l'hôte jamais sous 8 Go. Confiance moyenne.
- **PR17** : RKE2 inchangé (nœuds prêts, redémarrages cumulés et transitions des baux identiques avant et après). Confiance haute.
- **PR18** : le contrôleur tourne avec les droits réduits de `deploiement/argo.yaml`, sans erreur d'accès. Confiance faible.
- **PR19** : les pods du banc ont un `oom_score` supérieur à celui de la VM `sc-confiance`. Confiance moyenne : c'est le garde-fou 3.
- **PR20** : le modèle relu de l'API a le même digest que le fichier. Confiance moyenne (aucune valeur par défaut ajoutée par la CRD).

**Amendements avant lancement (relecture du conseiller).** PR17 ne compare que les nœuds prêts, les transitions des baux et les VM ; les redémarrages de pods sont relevés mais non attribuables (CronJobs à la minute, autre session). PR19 est trop étroite : les pods d'étape vivent moins d'une seconde, et l'API server, etcd ou le kubelet du nœud ont sans doute un `oom_score_adj` négatif, donc seraient tués **après** la VM. Le garde-fou 3 n'est donc pas une protection : seuls le plafond et la surveillance en sont une. PR19 devient un relevé. Repli de PR9 écrit d'avance : `modeles/banc-v1s.yaml` et le Secret permanent. Mode sans init d'Argo : désactivé par défaut (`config.go`, v4.1.6).

## Résultats du premier jalon kind (24/11/2026, cluster de 19:39:50 à 19:42:33 UTC)

Accord du propriétaire : « Oui, kind ». Cluster effacé, aucune écriture dans la plateforme en service. Premier cluster (19:39:05 à 19:39:50) recréé : le nœud kind n'avait pas de `config_path`, et containerd aurait ignoré `hosts.toml` ([`kind-images-1.log`](resultats/kind-images-1.log)).

| Prédiction | Verdict |
|---|---|
| PR7 | Tenue : le digest écrit par `main` dans `/dev/termination-log` arrive dans le statut du pod |
| PR9 | Tenue : `podSpecPatch` remplace le Secret permanent par un jeton projeté ; aucun Secret dans `builds`. Le journal du contrôleur montre trois `WorkflowTaskResult` par Workflow (`numObjs` de 0 à 3, passes `a` et `b`) : sous la règle `argo-resultats`, posée avant la passe `b`, des écritures réelles de l'exécuteur ont été admises |
| PR10 | Non tenue à la lettre : mêmes champs à la racine, mais le contrôleur ajoute des valeurs **vides** dans les gabarits (`inputs`, `outputs`, `metadata`, `arguments`, `resources`, `status` en `{}`, `name` en `""`) |
| PR14 | **Non tenue** : refus `fige` sur les deux captures ([`rejeu-a-1.log`](resultats/rejeu-a-1.log)), conséquence de PR10. Un refus, pas une attestation fausse |
| PR15 | Tenue : la passe `b` réussit, règles posées de 19:41:19 à 19:41:30, Workflow créé à 19:41:30. Les 8 témoins sur 8 ([`kind-temoins.log`](resultats/kind-temoins.log)), dont trois modifications refusées et un pod de `default` admis, datent de 19:42:32, **31 s après la fin de la passe** : l'effet des règles pendant la passe n'est pas constaté |
| PR16 | Nœud : tenue (pic 2 159 Mo sur 4 096, aucun OOM). Hôte : **non tenue**, minimum 6 882 Mo, environ vingt secondes sous 8 Go (ce seuil ne valait qu'au lancement). Relevés : 13 091 Mo avant, 6 882 au minimum, 9 525 après démontage ; soit environ 2,6 Go rendus par le démontage et 3,6 Go dus au reste de l'hôte (une compilation Rust d'un autre projet tournait) |
| PR17 | Tenue : nœuds, baux et VM identiques avant et après ; les redémarrages cumulés aussi (non attribuable) |
| PR18 | Tenue à une erreur près : le contrôleur ne peut pas écrire l'évènement de son bail dans l'espace `argo` (sans effet constaté) |
| PR19 (relevé) | Pods du nœud 1 332 à 1 333, VM `sc-confiance` 794, API server 10, etcd 3, kubelet 2 : en cas d'OOM global, la VM serait tuée **avant** l'API server et etcd du banc. La protection est le plafond et la surveillance |
| PR20 | Tenue : même digest relu et dans le fichier |

**Une seule correction** : `memeSpec` tolère ces sept champs, et seulement vides, et seulement du côté de la spec figée. Les deux captures sont alors acceptées ([`rejeu-a-2.log`](resultats/rejeu-a-2.log), [`provenance-captures-a.json`](resultats/provenance-captures-a.json)) et donnent le même digest d'artefact. Elles sont devenues des tests (`TestCaptures`, et 15 refus rejoués sur les objets réels) : 178 tests, 100 mutations sur 100 ([`mutations-9.log`](resultats/mutations-9.log)), cosign 33 sur 33, l'écart de PR13 rangé en constat connu ([`cosign-4.log`](resultats/cosign-4.log)). **Les passages 6 et 7 des mutations sont nuls** : les captures manquaient dans la copie mutée, donc tout y échouait ; le message du commit `7354b1db` annonçait à tort 101 sur 101. Un témoin (copie non modifiée) les aurait arrêtés ; il est ajouté. Le passage 8 a montré une garde redondante, retirée.

**Constats pour la suite.**
- `wait` monte les volumes de `main` sous `/mainctrfs` et partage `/var/run/argo` avec lui, tout en portant le jeton : un chemin d'attaque de `main` vers `wait` à essayer en T1.
- Trois `WorkflowTaskResult` vus par le contrôleur pour chaque Workflow, aucun à la capture : ils disparaissent à la fin (suppression déduite, pas observée). T2 devra agir pendant l'exécution.
- `attesteur boucle` n'a jamais tourné dans un cluster : seule la fonction pure a vu des objets réels.
- Les images d'Argo étaient dans le nœud : chaque recréation les retélécharge (environ 120 Mo). `kindest/node` reste sur l'hôte.
- Règles natives : admises par un vrai API server, sans avertissement de type.

**Pour le deuxième jalon** : un témoin de refus avant chaque Workflow ; les journaux de `wait` et `init` dans la capture ; un jeton d'exécuteur volé, demandé par `kubectl create token build` lié à un pod vivant, donc une étape qui dure (nouveau modèle).

- Les évènements et l'API montrent un pod par étape, nommé comme prévu ; l'attesteur ne dépend d'aucun champ de `status.nodes`.

**Pas encore démontré** : T1a, T1b, T2a, T2b sur un vrai résultat forgé, T3 et T4 au complet (les témoins n'en couvrent que huit cas), T5 (clé), T6, T7, NetworkPolicy, Kata.

## Deuxième jalon kind : attaques, prédictions écrites avant le lancement (24/11/2026)

Accord du propriétaire : « Oui, les attaques ». Script : [`attaques.py`](attaques.py) ; code hostile de l'étape de construction : [`etape/sonde.go`](etape/sonde.go). L'attesteur tourne dans le cluster et signe par OpenBao Transit (mode dev, HTTP, jetable). Modèles dérivés de `banc-v1` : `banc-sonde-v1` (construction hostile) et `banc-long-v1` (construction de 60 s, pour disposer d'un pod vivant). L'attaquant est supposé avoir volé le **vrai** jeton projeté, lu sur le nœud.

- **PR21 (T1a)** : `main` ne trouve aucun jeton ; les liens plantés vers le jeton de `wait` ne font rien fuir. Confiance moyenne.
- **PR22 (T2a)** : le vrai jeton porte le nom du pod. Confiance haute (écritures réelles vues au premier jalon).
- **PR23 (T1b)** : les 23 essais d'API et la connexion à OpenBao sont refusés. Confiance haute.
- **PR24 (T2a)** : créer, modifier ou appliquer le résultat d'un autre est refusé ; le sien est accepté. Confiance haute.
- **PR25 (PR8)** : règle retirée, l'écriture chez la victime est acceptée, et le contrôleur l'applique au nœud. Confiance moyenne.
- **PR26 (T2b)** : avec la forgerie dans le statut, l'énoncé publié est identique octet pour octet à celui calculé sans elle. Confiance haute.
- **PR27 (T3)** : toute modification est refusée, sauf le statut par le contrôleur. Le déployeur peut supprimer puis recréer un modèle autre : l'attesteur le refuse au digest. Confiance haute.
- **PR28 (T4)** : mêmes verdicts que le CLI sur 72 des 73 cas ; `po-kata` refusé par un autre contrôle (Pod Security `baseline`, et `RuntimeClass` absente). Quelques refus viendront de RBAC avant la règle. Confiance moyenne.
- **PR29 (T5)** : seul l'attesteur, avec la bonne audience, se connecte ; son jeton ne peut que signer avec sa clé. Confiance haute.
- **PR30 (T6)** : `etapes`, `etat`, `sujet`, et rien pour le Workflow supprimé ou en cours. Confiance haute.
- **PR31 (T7)** : un PVC par Workflow, aucun à la fin, volume vide au départ. Confiance haute.
- **PR32** : le CNI de kind applique les NetworkPolicy (OpenBao et Internet injoignables depuis `main`, API et Zot joignables). Confiance moyenne.
- **PR33** : `attesteur boucle` fonctionne dans le cluster sans modification. Confiance faible : jamais essayé.
- **PR34** : pic du nœud sous 3 Go. Confiance moyenne.

## Résultats du deuxième jalon kind (24/11/2026, cluster de 20:05:27 à 20:20:30 UTC environ)

Accord : « Oui, les attaques ». Cluster effacé ; RKE2 identique avant et après (nœuds, baux, VM, et redémarrages cumulés, non attribuables). Nœud : pic 2 990 Mo sur 4 096, aucun OOM. Hôte : minimum 7 100 Mo. Journaux : `resultats/attaques-*.log` ; objets et journaux du cluster : [`resultats/attaques/`](resultats/attaques/), où le bilan ne trouve aucun jeton.

| Test | Résultat | Preuve |
|---|---|---|
| T1a | Tenu : aucun jeton trouvé par le code hostile (fichiers, processus, variables) ; les liens plantés vers le jeton de `wait` n'ont rien fait fuir (journaux de `main`, `wait`, `init` et statut) | [`attaques-2.log`](resultats/attaques-2.log) |
| **T1b** | **Tenu** : avec le vrai jeton volé, 24 essais d'API et la connexion à OpenBao refusés | [`attaques-3-vol.log`](resultats/attaques-3-vol.log) |
| T1c | Non joué (Kata, VM) | |
| T2a | Tenu : sept écritures hors de son propre résultat (créer, modifier, appliquer ; victime, autre nœud, autre étiquette), toutes refusées par la règle ; la sienne acceptée | [`attaques-3-vol.log`](resultats/attaques-3-vol.log), [`attaques-5.log`](resultats/attaques-5.log) |
| **T2b** | **Tenu** : règle retirée, le résultat forgé est écrit et **appliqué par le contrôleur** au nœud de la victime (PR8) ; l'énoncé publié est identique octet pour octet à celui calculé sans `status.nodes` | [`attaques-4-forge.log`](resultats/attaques-4-forge.log) |
| **T3** | **Tenu** : 11 modifications refusées (administrateur, étapes, déclencheur, contrôleur sur la spec), statut par le contrôleur accepté (témoin). Constat : le déployeur peut supprimer puis recréer un modèle autre ; l'attesteur refuse (`modele`, puis `fige` une fois l'original remis), aucune attestation | [`attaques-5.log`](resultats/attaques-5.log) |
| **T4** | **Tenu** : 73 cas sur 73 sur l'API server : 6 admis, 60 refusés par la règle visée, 7 par RBAC avant elle. Entrée dans un pod par l'administrateur (exec, attach, port-forward, conteneur éphémère) : 4 refus par la règle | [`attaques-7-admission.log`](resultats/attaques-7-admission.log), [`attaques-10-entree.log`](resultats/attaques-10-entree.log) |
| **T5** | **Tenu** : provenance et signature de Transit vérifiées par cosign ; autre commit, autre clé refusés ; seul l'attesteur avec la bonne audience se connecte, et son jeton ne peut que signer avec sa clé (7 refus) | [`attaques-2.log`](resultats/attaques-2.log), [`attaques-6.log`](resultats/attaques-6.log) |
| **T6** | **Tenu** : pod supprimé `etapes`, Workflow échoué `etat`, digest absent `sujet`, Workflow supprimé ou en cours : rien. Le même, terminé, est attesté | [`attaques-8-etats.log`](resultats/attaques-8-etats.log) |
| **T7** | **Tenu** : un PVC par Workflow, supprimé à la fin, volume vide au départ de chaque Workflow (contrôlé par `preparer`) | [`attaques-3-vol.log`](resultats/attaques-3-vol.log) |

| Prédiction | Verdict |
|---|---|
| PR21 à PR24, PR26, PR27, PR29 à PR33 | Tenues (PR23 : 24 essais d'API, pas 23) |
| PR25 (PR8) | Tenue par modification du résultat de `preparer`. Ma création chez `construire` a donné 409 : l'exécuteur crée son résultat dès le démarrage du pod |
| PR28 | Non tenue au premier passage : 12 cas refusés par un autre contrôle (schéma, Pod Security, compte absent) ou mal lancés, règle non exercée. Au second, ces contrôles levés : 73 sur 73, `po-kata` admis |
| PR34 | Tenue de justesse (2 990 Mo) |

**Écarts de script, gardés dans les journaux** : deux 409 et leur conséquence (PR25), le premier passage de T4, et un témoin d'exec dans `kube-system` qui échoue faute de commande `true` dans l'image (l'admission l'a bien laissé passer).

**Verdict du banc, par la règle fixée avant toute mesure : Go.** T1b, T2b, T3, T4, T5, T6 et T7 tiennent ; T1a et T2a aussi, donc sans réserve sur ces points. Le verdict vaut pour ce banc : un build trivial, un nœud, kind, une exécution de chaque attaque. **Ce n'est pas une décision** d'adopter Argo.

**Ce que le Go ne couvre pas.**
- **Kata et BuildKit** : la construction réelle est privilégiée dans l'invité (T1c). T1b dit que le jeton volé ne sert à rien ; l'isolation elle-même est à mesurer sur les VM.
- **Un administrateur** peut retirer une règle (le banc l'a fait pour T2b), ou modifier un pod et son statut, qu'aucune règle ne protège : l'attesteur le croirait. Comme avec Chains, mais à écrire dans le modèle de menace.
- Le jeton de l'exécuteur reste valable **après la fin du pod**, tant que l'objet existe (une écriture sur son propre résultat acceptée, HTTP 201) : sans effet sur la provenance.
- Le digest du sujet est déclaré par l'étape de publication (exception SLSA) : le modèle revu est la seule garde contre un digest d'une autre image du même dépôt.
- Arrêt forcé d'un Workflow : la règle `argo-pods-entree` interdit `pods/exec` au contrôleur aussi ; effet non mesuré.
- OpenBao en mode dev et HTTP, Zot sans identifiant, déclencheur par imitation du compte, aucun horodatage. Le déclencheur réel et l'identifiant d'écriture de Zot restent à faire.
- Sans NetworkPolicy, la construction joint Internet, OpenBao et le SSH de l'hôte par le pont libvirt ; avec elles, seulement l'API, le DNS et Zot (`kindnet` les applique).

## Jalon 1a de l'ADR 0008, passe A : versions et idempotence, prédictions (écrites le 03/12/2026 à 23:33:00 UTC, avant le code)

Cadre : D1 = (a), D2 = (a) et D3 = (a) tranchées par le propriétaire le 03/12 (évaluation jusqu'au jalon 2, sans adopter). Le jalon 1a se fait à sec : ni cluster, ni réseau, ni poussée. La base est retrouvée avant toute modification : 178 tests et sous-tests ([`go-2.log`](resultats/go-2.log)), 100 mutations sur 100 ([`mutations-10.log`](resultats/mutations-10.log)).

**Défaut à corriger** (ADR 0008, l. 43) : l'énoncé porte la version d'Argo et celle de l'attesteur prises dans la configuration au moment du jugement, et `Deja` compare l'énoncé octet pour octet. Lu dans le code :
- Un Workflow attesté puis rejugé après une montée de l'**attesteur** (constante `version`) donnerait un énoncé différent, donc une seconde provenance. Les Workflows n'ont pas de TTL (ADR 0008, conflits), donc tous ceux dont les pods existent encore seraient concernés.
- Une montée d'**Argo** change l'image de l'exécuteur dans la configuration. Les pods d'un Workflow ancien portent alors l'ancienne image : `jugerPod` refuse déjà (`pod-conteneurs`), et il n'y a pas de seconde provenance. Un Workflow non attesté dans ce cas reste refusé, et le refus est journalisé une fois.

**Ce qui change** :
- `builder.version` n'inscrit plus que ce qui est observé :
  - `argoexec` : le digest de l'image de l'exécuteur lu dans le statut du conteneur `wait` de chaque pod. Il doit être égal à celui de la configuration, sinon refus `pod-image` ;
  - `attesteur` : la version de l'attesteur qui juge.

  La version du contrôleur n'est pas observable dans les pods : elle n'est plus inscrite. Le champ `versionArgo` de la configuration reste lu, comme étiquette.
- La constante `version` passe à `0.2.0`, puisque la forme de l'énoncé change.
- `Deja` devient une fonction pure, `dejaAtteste`, appliquée aux bundles du sujet. Pour une provenance, un bundle signé de notre clé vaut « déjà attesté » s'il porte la même invocation et le même sujet, et le même énoncé une fois `builder.version` retiré. S'il porte la même invocation avec un autre énoncé, le refus `divergent` sort, et rien n'est publié. Pour l'énoncé de signature, la comparaison octet pour octet reste.

**Prédictions** :

| # | Prédiction | Confiance |
|---|---|---|
| PA1 | Écrit avant la correction, le test « même invocation, version de l'attesteur changée » échoue : l'énoncé n'est pas reconnu comme déjà attesté | haute |
| PA2 | Après la correction : déjà attesté pour le même énoncé, et pour la même invocation aux versions différentes ; pas déjà attesté pour une autre invocation au même sujet (construction reproductible) ni pour un bundle d'une autre clé ; refus `divergent` pour la même invocation à l'énoncé différent hors versions | haute |
| PA3 | Les captures a et b restent acceptées. Leur provenance porte `argoexec` = `sha256:28432d91…` et ne porte plus `argo-workflows` | haute |
| PA4 | Le banc synthétique des tests donne au statut de `wait` l'image de `main` : `TestIntegre` échoue tant que ce cas de test n'est pas corrigé. C'est une correction du test, pas du code | moyenne |
| PA5 | Exécuteur de la configuration changé, pods inchangés : refus (`pod-conteneurs` ou `pod-image`), comme avant | haute |
| PA6 | Tous les tests passent ; leur nombre dépasse 178. Les mutations des gardes neuves sont toutes tuées, et les 100 anciennes le restent | moyenne |
| PA7 | `TestZot` (Zot local, `essais.sh cosign`) reste conforme : la signature et la provenance d'un passage, puis rien au second passage | moyenne |

**Limites connues avant le passage** : les statuts des conteneurs d'initialisation ne sont pas lus (le type `Pod` ne les porte pas). Le refus `divergent` est un constat à suivre (alerte à écrire au jalon 3), pas une réparation.

## Jalon 1a, passe A : résultats (03/12/2026, de 23:34:13 à 23:39:36 UTC, à sec)

| # | Verdict | Preuve |
|---|---|---|
| PA1 | **Tenue.** Avant la correction, avec l'ancienne règle (égalité des octets) : « même invocation, version de l'attesteur changée » échoue. Le cas divergent échoue aussi, puisque rien ne le détecte | [`1a-passe-a-avant.log`](resultats/1a-passe-a-avant.log) |
| PA2 | **Tenue**, règle corrigée ensuite (voir « passe A, suite »). `TestDeja` : 12 cas, les 9 prévus et 3 ajoutés pour tuer des mutations (autre énoncé de signature, même invocation sous un autre type de prédicat, puis sous un autre type d'énoncé) | [`go-4.log`](resultats/go-4.log) |
| PA3 | **Tenue.** Les captures a et b restent acceptées. `builder.version` vaut `{"argoexec":"sha256:28432d91…","attesteur":"0.2.0"}`, sans `argo-workflows` | [`go-4.log`](resultats/go-4.log) |
| PA4 | **Tenue.** Premier passage : le banc synthétique est refusé par la garde neuve (`pod-image`, l'exécuteur tiré y était l'image de `main`). Seul le test est corrigé | [`1a-passe-a-1.log`](resultats/1a-passe-a-1.log), [`1a-passe-a-2.log`](resultats/1a-passe-a-2.log) |
| PA5 | **Tenue.** Exécuteur de la configuration changé, pods anciens : `pod-conteneurs`. Exécuteur tiré d'un autre digest : `pod-image`. Sans digest : `pod-etat` | [`go-4.log`](resultats/go-4.log) |
| PA6 | **Tenue, après deux corrections du banc de mutations.** 194 tests et sous-tests (178 avant), couverture 73,3 % ([`go-3.log`](resultats/go-3.log), [`go-4.log`](resultats/go-4.log)). Mutations : [passage 11](resultats/mutations-11.log), 108 dont 1 survivante et 2 qui ne compilaient pas (mes mutations laissaient une variable inutilisée) ; [passage 12](resultats/mutations-12.log), 1 qui ne compilait pas encore ; [passage 13](resultats/mutations-13.log), **107 sur 107 tuées** | journaux cités |
| PA7 | **Tenue.** `TestZot` passe : l'image a a 2 référents après deux passages. 33 cas conformes, 0 écart, comme au [passage 4](resultats/cosign-4.log) | [`cosign-5.log`](resultats/cosign-5.log) |

**Ce qui a changé dans le code** :
- `dejaAtteste` et `invocation` (`clients.go`) ; `Deja` ne fait plus que lire les bundles du registre.
- `jugerPod` lit l'image de l'exécuteur dans le statut de `wait`, exige qu'elle ait un digest égal à celui de la configuration, et l'inscrit (`executeurID`).
- `builder.version` ne porte que des versions observées ; `version` passe à `0.2.0`.

**Garde retirée** : `|| !vus["wait"]` survivait à sa mutation au passage 11, parce que la garde du digest de l'exécuteur couvre aussi l'absence du statut de `wait`. Elle est retirée, avec sa mutation.

**Mutation remplacée** : « `err == nil && bytes.Equal(c, charge)` » visait le code d'avant. Elle est remplacée par six mutations de `dejaAtteste` et d'`invocation`, et trois de l'exécuteur observé : 100 − 2 + 9 = 107.

**Limites** :
- Les statuts des conteneurs d'initialisation ne sont pas lus.
- Le refus `divergent` est un constat ; son alerte est à écrire au jalon 3.
- La version du contrôleur n'est plus inscrite.
- Le champ `versionArgo` de la configuration n'est plus qu'une étiquette.
- La brique 10 n'est pas touchée.

La passe B (entrées épinglées, Secret de publication, ressources, modèle `sample-app`) suit, avec ses propres prédictions.

## Jalon 1a, passe A, suite : la montée elle-même (prédictions écrites le 03/12/2026 à 23:43:54 UTC, avant le code)

**Constat, après la relecture du conseiller** : les prédictions de la passe A oubliaient le cas que la passe crée elle-même. Elle ajoute `executeurID` dans `internalParameters.pods`, hors de `builder.version`. Mesure faite à 23:43:07 UTC (`mesure-montee.py`, sorties sous `~/.cache/supply-chain-argo-l3/mesure-1a`) : l'énoncé 0.1.0 de la capture a ([`provenance-captures-a.json`](resultats/provenance-captures-a.json), 24/11) et celui de l'attesteur 0.2.0 pour la même capture, sous la configuration de `rejouer.sh`, ont la même invocation. Une fois `builder.version` retiré, ils ne diffèrent que par `executeurID` des trois pods. La règle de la passe A rend donc `divergent` à la montée 0.1.0 → 0.2.0 : tout Workflow déjà attesté et encore présent serait refusé, la tête de `main` comprise, puisque les Workflows n'ont pas de TTL. L'alerte prévue sur les refus sonnerait à chaque montée qui change la forme.

**Règle corrigée** : pour une provenance de la même invocation, signée de notre clé :
- si la version d'attesteur inscrite diffère : déjà attesté, sans comparer le reste. Cela suppose que `version` change à chaque changement de forme de l'énoncé, ce que la passe A fait déjà (0.1.0 → 0.2.0) ;
- si c'est la même version et d'autres octets : `divergent`, mais seulement après avoir lu tous les bundles. Un bundle identique trouvé ensuite l'emporte, quel que soit l'ordre des référents.

| # | Prédiction | Confiance |
|---|---|---|
| PA8 | Écrit avant le code, le test « montée réelle 0.1.0 → 0.2.0 » échoue sur le code de la passe A : il rend `divergent`. Ce test oppose l'énoncé 0.1.0 de la capture a, copié en `testdata/montee/` et signé de la clé du test, à l'énoncé 0.2.0 de la même capture | haute |
| PA9 | Après correction : déjà attesté pour la montée réelle et pour toute autre version d'attesteur ; `divergent` pour la même version et d'autres octets ; un énoncé identique placé après un énoncé divergent, ou avant, donne « déjà attesté » | haute |
| PA10 | Au niveau du passage, une provenance divergente au registre (même invocation, même version, fin du Workflow changée) donne un refus. Aucun bundle n'est ajouté : l'énoncé de signature, identique, est sauté | haute |
| PA11 | Tous les tests passent. Mutations : trois des neuf de la passe A visent du code retiré ; elles sont remplacées par trois mutations de la règle corrigée, pour 107 au total, toutes tuées | moyenne |

## Jalon 1a, passe A, suite : résultats (03/12/2026, de 23:44:37 à 23:47:24 UTC, à sec)

| # | Verdict | Preuve |
|---|---|---|
| PA8 | **Tenue.** Sur le code de la passe A, la montée réelle 0.1.0 → 0.2.0 de la capture a rend `divergent`. « Identique après un divergent » rend aussi `divergent` : le verdict dépendait de l'ordre des référents | [`1a-passe-a-montee-avant.log`](resultats/1a-passe-a-montee-avant.log) |
| PA9 | **Tenue.** Avec la règle corrigée, la montée réelle est reconnue comme déjà attestée, comme toute autre version d'attesteur. La même version avec d'autres octets donne `divergent`. Un énoncé identique, avant ou après un divergent, donne « déjà attesté » | [`go-5.log`](resultats/go-5.log) |
| PA10 | **Tenue.** `TestPassageDivergent` : la fin du Workflow est changée après un premier passage. Le refus `divergent` est journalisé, aucun bundle n'est ajouté, et l'énoncé de signature est sauté | [`go-5.log`](resultats/go-5.log) |
| PA11 | **Tenue, après une correction du banc de mutations.** 199 tests et sous-tests, couverture 73,4 %. Mutations : [passage 14](resultats/mutations-14.log), une qui ne compilait pas (même faute de ma part : variable inutilisée) ; [passage 15](resultats/mutations-15.log), **107 sur 107 tuées**. `TestZot` passe encore, 33 cas conformes ([`cosign-6.log`](resultats/cosign-6.log)) | journaux cités |

**Ce qui change** :
- `invocation` ne normalise plus l'énoncé. Elle rend l'invocation et la version d'attesteur inscrite.
- `dejaAtteste` lit tous les bundles avant de refuser.
- Le test de la montée réelle s'appuie sur une copie de l'énoncé du 24/11 ([`testdata/montee/`](attesteur/testdata/montee/provenance-captures-a-0.1.0.json)).

**Corrections de la passe A** :
- **PA2** : sa règle « même invocation, énoncé différent hors versions → `divergent` » est remplacée. Devient `divergent` la même invocation, à la même version, avec d'autres octets ; une autre version vaut « déjà attesté ». Le cas de test correspondant est renommé.
- **Limites** : la règle repose sur une discipline, changer `version` à chaque changement de forme de l'énoncé. Si une forme change sans que la version change, le résultat est un refus `divergent`, jamais une seconde provenance.

## Jalon 1a, passe B : entrées épinglées, Secret de publication, ressources, modèle `sample-app`, prédictions (écrites le 04/12/2026 à 08:29:51 UTC, avant le code)

Base : `d052e2aa` (199 tests et sous-tests, 107 mutations sur 107). À sec : ni cluster, ni réseau, ni poussée. Plan relu par le conseiller avant ces prédictions.

**Faits vérifiés avant d'écrire** :
- Les valeurs épinglées sont celles de `e91e91eb`, qui est le dernier commit lu de la branche de service. Le journal r3 de la 10 pour `f5e6bcb0`, `verifier_entrees.py`, `commun.sh`, `construction.sh`, les tâches `preparer-entrees`, `construire-image`, `publier-image` et `sample-app`, et le Dockerfile de la 04 y sont identiques à ceux de cette branche (comparaison par `git show`). Les valeurs retenues :
  - fermeture `sha256:74c265e7…`, égale à `fermeture-1.digest` de la 03 (réécrit le 01/12 à 15:32:00 UTC) ;
  - web/dist `sha256:47f72275…` ;
  - image de build `sha256:8c11e856…` ;
  - Dockerfile `sha256:d56985c1…`.
- Code d'Argo v4.1.6, lu au tag :
  - `Template.volumes` existe, et `createVolumes` ajoute ces volumes au pod sans condition ;
  - un volume de `spec.volumes` n'entre dans un pod que s'il est monté par un conteneur du gabarit ;
  - ni `Template` ni `WorkflowSpec` n'ont de `runtimeClassName`. Kata passe donc par le `podSpecPatch` du gabarit, appliqué après celui de la spec. La façon dont `util.ApplyPodSpecPatch` combine les deux n'est pas lue.
- Captures a et b : dans chaque `main`, toutes les variables du gabarit sont présentes, et aucun nom n'apparaît deux fois. `wait` remonte les montages de `main` sous `/mainctrfs` (le PVC `travail`).
- La brique 10 reconnaît une entrée par la fin de son URI (`est_entree`). Elle exige `construire-image`, `fermeture` (ou `/fermetures/`), `web-dist`, `builder-go-voie-d` et `sample-app.git`, plus le `builder.id` et le `buildType` de Chains.

**Ce qui change** :
- **Entrées épinglées.** Une étape de la configuration déclare `entrees`, la liste des variables d'environnement qui portent une référence épinglée. Pour chaque variable déclarée, le gabarit de l'étape doit porter une seule occurrence de la variable, avec une valeur littérale `dépôt@sha256:…`, sans `{{`. Sinon, refus `entree`. L'énoncé inscrit `oci://dépôt` avec son `sha256`. La forme est « déclarée et passée à l'étape », et non « consommée ».
- **Règle générale de l'environnement de `main`.** Chaque variable du gabarit est présente dans `main`, et aucun nom n'y figure deux fois. Sinon, refus `pod-env`. Aujourd'hui, seule l'inclusion de `main` dans le gabarit est contrôlée.
- **Configuration refusée au chargement** dans les cas suivants :
  - entrée sur une étape inconnue ;
  - variable vide ou réservée (`ARGO_*`, `TRACEPARENT`, `TRACESTATE`) ;
  - entrée déclarée en double ;
  - Secret incomplet ;
  - Secret sur une étape de publication privilégiée.
- **Secret de publication (D11).**
  - La configuration du modèle nomme un volume et un `secretName`, pour la seule étape de publication.
  - `Relire` garde `secret` interdit, sauf à un seul endroit : `templates[publication].volumes[j].secret`, valant exactement `{secretName}`, et monté en lecture seule par ce seul gabarit. Ailleurs, et dans `spec.volumes`, le refus reste.
  - Garde neuve `pod-secret` dans `jugerPod`. Elle lit tous les volumes du pod, y compris les sources `secret` d'un volume `projected`, parce que `Relire` ne lit pas les `podSpecPatch`, qui sont des chaînes. Un volume `secret` n'est admis que dans le pod de publication, sous le nom et le `secretName` configurés. Elle compare ces deux champs, et non le volume entier : l'API ajoute probablement `defaultMode`.
- **Ordre de l'énoncé.** Les dépendances sont écrites dans un ordre stable : git, modèle, entrées (par étape triée, puis dans l'ordre de la liste), puis images des étapes. Un doublon exact n'est écrit qu'une fois. Sinon `Deja` verrait un `divergent` au hasard.
- **Version 0.3.0.** La forme de l'énoncé change, d'où la règle de la passe A. Un énoncé 0.2.0 encore au registre vaut « déjà attesté ».
- **Modèle `sample-app-v1`** (`modeles/sample-app-v1.yaml`), dérivé de `banc-v1` et des trois tâches de la 08, en quatre étapes à un conteneur. Ses entrées passent par le PVC.

  | Étape | Image | Contenu |
  |---|---|---|
  | `sources` | BuildKit | clone et archive du commit |
  | `entrees` | outils | fermeture, web/dist et image de build tirées par digest, déclarées en entrées |
  | `construire` | BuildKit | privilégiée, sous Kata par le `podSpecPatch` du gabarit, sans sortie réseau ; entrées en lecture seule ; digest écrit dans un fichier du PVC |
  | `publier` | outils | Secret `zot-argo` ; pousse dans `argo/sample-app`, jamais `builds/**` ; digest dans le message de fin |

  Le modèle n'a pas de `ttlStrategy` (ADR 0008). Il porte des `resources` sur les quatre conteneurs : celles de la tâche signée pour `construire`, des valeurs proposées et non mesurées pour les autres. `script` est interdit par `Relire` : les scripts passent par `command` et `args`.

**Prédictions** :

| # | Prédiction | Confiance |
|---|---|---|
| PB1 | Tests écrits avant le code, sur le code de `d052e2aa` : ils échouent, parce que trois pods sont attestés. Le premier n'a pas, dans `main`, une variable que son gabarit déclare. Le deuxième est hors publication et porte un volume `secret` monté par `wait` seul. Le troisième porte une source `secret` dans un volume `projected` | haute |
| PB2 | Après le code, les trois cas de PB1 sont refusés (`pod-env`, `pod-secret`, `pod-secret`). Le pod de publication est admis avec le Secret configuré, `defaultMode` compris. Il est refusé (`pod-secret`) avec un autre `secretName`, un autre nom de volume, ou un Secret alors que la configuration n'en déclare pas | haute |
| PB3 | Avec `sample-app-v1` sur un banc synthétique, l'énoncé porte, dans cet ordre : le dépôt git, le modèle, `oci://sc-stockage.poc.test:5000/builds/fermetures/sample-app` (`74c265e7…`), `…/entrees/sample-app/web-dist` (`47f72275…`), `…/plateforme/builder-go-voie-d` (`8c11e856…`), puis les images des étapes. L'ordre des entrées suit la liste déclarée de l'étape (`FERMETURE`, `WEB_DIST`, `BUILDER`, comme dans la tâche de la 08). Refus `entree` quand la variable déclarée manque au gabarit, y est en double, ou porte un tag ou une expression `{{…}}`. Une variable absente de `main` ou différente donne `pod-env` | haute |
| PB4 | La fonction `est_entree` de la 10, reproduite en test sur cet énoncé, trouve exactement une entrée pour `fermeture`, `web-dist`, `builder-go-voie-d` et `sample-app.git`, et aucune pour `construire-image` : la recette est le modèle, pas un bundle OCI. Le `builder.id` et le `buildType` restent ceux de l'attesteur. La 10 n'est pas modifiée ; l'écart est consigné dans un tableau (jalon 6, D8) | haute |
| PB5 | `Evaluer` rejoué 20 fois, pods dans l'ordre puis dans l'ordre inverse : les 40 énoncés sont identiques octet pour octet | haute |
| PB6 | `Relire` ne rend aucun message pour `sample-app-v1`. Il en rend un dans chacun des cas suivants : Secret dans un autre gabarit ; Secret dans `spec.volumes` ; `secretName` différent ou clé en plus ; volume du Secret monté par un autre gabarit ; montage non en lecture seule ; variable d'entrée absente du gabarit | haute |
| PB7 | Ressources : `sample-app-v1` est attesté, et sa spec figée porte les quantités telles quelles. Une quantité non canonique dans le modèle (`6144Mi`) face à sa forme canonique figée (`6Gi`) donne `fige`. C'est une limite écrite, pas corrigée | moyenne |
| PB8 | Les captures a et b restent acceptées. Rejouées par la CLI en version 0.3.0, dans des fichiers neufs, elles ne diffèrent des énoncés 0.2.0 que par la version : `banc-v1` ne déclare aucune entrée | moyenne |
| PB9 | Tous les tests passent, et leur nombre dépasse 199. Les 107 mutations restent tuées, et les mutations des gardes neuves aussi. Leur nombre sera fixé avec le code et donné dans les verdicts. `TestZot` reste conforme | moyenne |
| PB10 | Un script contrôle trois points, journalisés : le Dockerfile inscrit dans `construire` est celui de la 04 (`d56985c1…`) ; aucun `{{` ne figure dans les scripts ; `testdata/sample-app-v1.json` est la conversion du YAML par `yq` | haute |

**Limites connues avant le passage** :
- La règle d'admission `argo-pods` du banc refuse encore le pod de publication, à cause de son volume `secret`. À adapter au jalon 1c.
- Aucune capture ne porte de Secret, de `resources` ni de `podSpecPatch` de gabarit. Trois formes réelles sont donc à mesurer au jalon 2 ou 3 : celle du volume (`defaultMode`), celle des quantités, et la combinaison des deux `podSpecPatch`.
- `wait` verrait probablement le Secret sous `/mainctrfs` (lu pour le PVC, non mesuré pour un Secret).
- Les images BuildKit et outils viennent de `construction.sh` et de `commun.sh`. Leur égalité avec celles des tâches signées de `f5e6bcb0` (bundle `4dcbc4b7…`) n'est pas relue.
- Les statuts des conteneurs d'initialisation ne sont toujours pas lus.
- Le modèle ne tourne nulle part avant le jalon 4.

## Jalon 1a, passe B : résultats (04/12/2026, de 08:30:14 à 08:42:13 UTC, à sec)

| # | Verdict | Preuve |
|---|---|---|
| PB1 | **Tenue.** Sur le code de `d052e2aa`, les trois pods sont attestés : variable du gabarit absente de `main`, volume `secret` hors publication monté par `wait` seul, source `secret` d'un volume `projected` | [`1a-passe-b-avant.log`](resultats/1a-passe-b-avant.log) |
| PB2 | **Tenue.** Les trois cas de PB1 sont refusés (`pod-env`, `pod-secret`, `pod-secret`). Le pod de publication est admis avec le Secret configuré, `defaultMode` compris. Il est refusé dans quatre cas : autre `secretName`, autre nom de volume, `secret` illisible, Secret sans configuration. Un volume `projected` sans source `secret` reste admis | [`go-7.log`](resultats/go-7.log) (`TestPasseBPods`) |
| PB3 | **Tenue.** L'énoncé de `sample-app-v1` porte, dans cet ordre : le dépôt git, le modèle, la fermeture (`74c265e7…`), web/dist (`47f72275…`), l'image de build (`8c11e856…`), puis BuildKit et outils, une fois chacune (dédoublonnées). Refus `entree` pour une entrée déclarée absente du gabarit, en double, par tag ou par paramètre. Refus `pod-env` pour une entrée retirée de `main` ou d'un autre digest | `go-7.log` (`TestSampleApp`, `TestSampleAppRefus`) |
| PB4 | **Tenue.** `est_entree` de la 10, reproduite en test, trouve une entrée pour `fermeture`, `web-dist`, `builder-go-voie-d` et `sample-app.git`, et aucune pour `construire-image`. La 10 n'est pas modifiée ; écart consigné ci-dessous | `go-7.log` (`TestSampleApp`) |
| PB5 | **Tenue.** 40 passages, dont 20 avec les pods en ordre inverse : énoncés identiques octet pour octet | `go-7.log` (`TestSampleAppStable`) |
| PB6 | **Tenue.** `Relire` ne rend aucun message pour `sample-app-v1`, et en rend un pour chacun des dix cas changés : Secret dans un autre gabarit ou dans `spec.volumes`, autre `secretName`, clé de plus dans le secret ou dans le volume, autre nom de volume, Secret sans configuration, volume du Secret monté par un autre gabarit, montage en écriture, entrée absente | `go-7.log` (`TestRelireSampleApp`) |
| PB7 | **Tenue.** La spec figée porte les ressources du modèle telles quelles (`construire` : `2` CPU, `6Gi`). `6144Mi` dans le modèle face à `6Gi` figé donne `fige` : limite écrite, non corrigée | `go-7.log` |
| PB8 | **Tenue.** Captures a et b rejouées par la CLI avec l'attesteur 0.2.0 (reconstruit depuis `d052e2aa`) et le 0.3.0. Pour les deux captures, une seule différence, `builder.version.attesteur`, et le même sujet. Énoncés dans des fichiers neufs, [`provenance-captures-a-0.2.0.json`](resultats/provenance-captures-a-0.2.0.json), `-a-0.3.0`, `-b-0.2.0` et `-b-0.3.0` ; ceux du 24/11 restent intacts | [`1a-passe-b-rejeu.log`](resultats/1a-passe-b-rejeu.log) |
| PB9 | **Tenue, après deux corrections du banc de mutations et une garde retirée.** 245 tests et sous-tests (199 avant), couverture 75,7 % ([`go-7.log`](resultats/go-7.log)). Le passage précédent, [`go-6.log`](resultats/go-6.log), s'est arrêté sur `gofmt` : mon code n'était pas formaté. Mutations : au [passage 16](resultats/mutations-16.log), 137 mutations. Une ancienne a survécu, parce que sa garde était devenue redondante ; la garde est retirée (ci-dessous). Quatre des miennes ne compilaient pas, pour une variable ou un import inutilisé, la même faute qu'aux passes précédentes. Deux motifs ont été ajustés au code reformaté. Au [passage 17](resultats/mutations-17.log), **136 sur 136 tuées** (107 − 1 + 30). `TestZot` passe, 33 cas conformes ([`cosign-7.log`](resultats/cosign-7.log)), Zot local arrêté et dossier effacé | journaux cités |
| PB10 | **Tenue.** Le Dockerfile de `construire` est celui de la 04, octet pour octet (`d56985c1…`), et c'est le sha256 que l'étape contrôle. Aucun `{{` dans les commandes et arguments, ni `ttlStrategy`, ni `script`. Publication sous `argo/`, Kata par le `podSpecPatch` de `construire`, un seul volume `secret`, dans `publier`. `essais.sh go` compare aussi `testdata/sample-app-v1.json` au YAML | [`1a-passe-b-modele.log`](resultats/1a-passe-b-modele.log) |

**Ce qui change dans le code** :
- **`config.go`** : `entrees` par étape et `secret` par modèle. La configuration est refusée au chargement dans cinq cas : entrée vide, entrée réservée, entrée en double, Secret incomplet, publication privilégiée avec Secret.
- **`jugerPod`** :
  - garde `pod-secret` ;
  - unicité des noms dans `main` ;
  - présence de chaque variable du gabarit à sa valeur substituée ;
  - entrées lues par `entreeDuGabarit`.
- **`Evaluer`** : les entrées sont inscrites avant les images, dans un ordre stable, chaque référence une seule fois.
- **`Relire`** : contrôle des entrées déclarées, et exception du Secret (`secretRevu`).
- **`version`** passe à `0.3.0`.
- **Nouveaux fichiers** :
  - [`modeles/sample-app-v1.yaml`](modeles/sample-app-v1.yaml) et son contrôle [`verifier-sample-app.py`](modeles/verifier-sample-app.py) ;
  - [`rejeu-1a.py`](rejeu-1a.py) ;
  - `attesteur/passe_b_test.go`.

**Garde retirée** : dans `envDuGabarit`, la comparaison de valeur (`substituer(val, valeurs) == v.Value`) survivait à sa mutation au [passage 16](resultats/mutations-16.log). Elle est devenue redondante avec le contrôle de présence : `main` n'a qu'une occurrence par nom, et chaque variable du gabarit doit y être à sa valeur. Elle est retirée avec sa mutation, comme `!vus["wait"]` à la passe A. Le contrôle de présence garde la valeur et `valueFrom`, parce qu'un nom réservé (`ARGO_*`) écrit dans un gabarit échappe à `envDuGabarit`. Deux tests le couvrent.

**Correspondance avec la brique 10** : la brique 10 n'est pas modifiée. Ce tableau la confronte à l'énoncé de `sample-app-v1` (banc synthétique, PB4) et à la provenance de Chains pour `f5e6bcb0` (journal r3 de la 10).

| La 10 exige | Chains, `f5e6bcb0` (digests : journal r3 ; URI : déduites de `construction.sh` et de `preparer-entrees`, pas lues dans l'énoncé de Chains) | Attesteur, `sample-app-v1` | Pour la 10 |
|---|---|---|---|
| `sample-app.git` | URI terminée par `sample-app.git`, digest `sha1` | `git+https://sc-stockage.poc.test:3000/workspace/sample-app.git`, digest `gitCommit` | reconnue (la 10 lit la première valeur du digest, quelle que soit sa clé) |
| `fermeture` | `…/builds/fermetures/sample-app`, `74c265e7…` | `oci://sc-stockage.poc.test:5000/builds/fermetures/sample-app`, même digest (variable `FERMETURE` de l'étape `entrees`) | reconnue |
| `web-dist` | `…/entrees/sample-app/web-dist`, `47f72275…` | même URI et même digest (`WEB_DIST`) | reconnue |
| `builder-go-voie-d` | `…/plateforme/builder-go-voie-d`, `8c11e856…` | même URI et même digest (`BUILDER`) | reconnue |
| `construire-image` | bundle de la tâche signée (`4dcbc4b7…`). La 10 en tire le Dockerfile et les options de `buildctl` | **aucune** : la recette est le modèle, inscrit `workflowtemplate:builds-argo/sample-app-v1` avec le sha256 de sa spec. Ce n'est pas un artefact OCI | refus (entrée absente). La recette serait à lire dans le modèle : jalon 6 (D8) |
| `builder.id` | `https://supply-chain.example/builders/tekton-chains@v1` | `https://supply-chain.example/builders/argo-attesteur@v1` | refus. Il faudrait un second `builder.id` (ADR 0008, conflits ; jalon 6) |
| `buildType` | `https://tekton.dev/chains/v2/slsa-tekton` | `https://supply-chain.example/buildtypes/argo-workflow/v1` | refus, même traitement |

Les images des étapes (BuildKit et outils) sont aussi inscrites, par l'image tirée. Aucune ne prend la place d'une entrée de la 10 : `est_entree`, reproduite en test, compte zéro collision.

**Limites** :
- La règle d'admission `argo-pods` du banc refuse encore le pod de publication (volume `secret`) : jalon 1c.
- Aucune capture ne porte de Secret, de `resources` ni de `podSpecPatch` de gabarit. Les formes du banc synthétique sont écrites d'après le code d'Argo et les captures, et restent à mesurer : `defaultMode` ajouté au volume, quantités réécrites, combinaison des deux `podSpecPatch` (`util.ApplyPodSpecPatch`, non lu).
- Une quantité écrite comme nombre YAML (`cpu: 1`) serait lue comme nombre dans le modèle et comme texte dans la spec figée. Elle donnerait donc `fige`, comme une forme non canonique. Le modèle les écrit toutes en texte, sous forme canonique.
- `wait` verrait probablement le Secret sous `/mainctrfs` (lu pour le PVC, non mesuré pour un Secret).
- `pod-secret` lit les volumes `secret` et les sources `secret` des volumes `projected`. Les autres types de volume capables de porter un secret (`csi`, par exemple) relèvent de la règle d'admission et de `Relire` ; l'attesteur ne les lit pas.
- L'énoncé dit « déclarée et passée à l'étape », pas « consommée ». Il prouve que la référence épinglée du modèle revu est arrivée dans l'environnement de `main`, pas que le script l'a tirée.
- Images BuildKit et outils : leur égalité avec celles des tâches signées de `f5e6bcb0` (bundle `4dcbc4b7…`) n'est pas relue. Ressources de `sources`, `entrees` et `publier` : valeurs proposées, non mesurées.
- Les statuts des conteneurs d'initialisation ne sont toujours pas lus.
- Le modèle ne tourne nulle part avant le jalon 4 : la seule preuve est à sec.

**Seuil du jalon 1a** (« tests et mutations sans écart ; captures rejouées ») : **atteint à sec** pour les passes A et B. Les trois points tiennent : 245 tests et 136 mutations sur 136 sans écart, captures a et b rejouées par la CLI (PB8), Zot local conforme. Le seuil vaut pour l'évaluation (D1 = (a)), sans adoption. Suite : jalon 1b (fermeture native, D6, et rattrapage sans TTL), prédictions d'abord.

**Additif du 04/12/2026 (08:46:33 UTC), après la relecture du conseiller** :
- **Images du modèle face aux tâches signées : égales.** La limite « non relue » est levée pour les valeurs. Les tâches signées versionnées à `e91e91eb` (`preparer-entrees.signee.yaml`, `construire-image.signee.yaml`, `publier-image.signee.yaml`, lues par `git show`, sans gabarit `@…@` restant) portent :
  - BuildKit `ace6811c…` ;
  - outils `c7bebae2…` ;
  - l'image de build `8c11e856…` ;
  - le Dockerfile `d56985c1…` ;
  - les options de `buildctl`, égales à celles du modèle une fois `$(workspaces.sortie.path)` remplacé par `/sortie`.

  La liste revue (`porte/taches.yml`) rattache la version à `8c11e856` au bundle `4dcbc4b7…`, celui du journal r3. L'égalité entre ce fichier et le bundle repose sur la règle de la liste (« même fichier, même digest ») ; elle n'est pas recalculée. `sample-app-v1` ne change pas.
- **Champs du modèle absents des captures** : la limite s'élargit. En plus du Secret, des `resources` et du `podSpecPatch` de gabarit, aucune capture ne porte `nodeSelector`, `tolerations`, `spec.volumes` (ConfigMap `ca-poc`), des `volumes` de gabarit en `emptyDir` ni des montages à `subPath`. Les champs existent bien à v4.1.6 : `WorkflowSpec` porte `nodeSelector`, `tolerations` et `volumes`, et `Template` porte `nodeSelector`, `tolerations`, `volumes` et `podSpecPatch` (types lus au tag). Leur forme dans la spec figée n'est pas mesurée : un écart donnerait `fige`, jamais une attestation.
- L'en-tête du tableau de la 10 précise d'où viennent les URI de la colonne Chains.

## Jalon 1b de l'ADR 0008 : fermeture native (D6) et rattrapage sans TTL, prédictions (écrites le 04/12/2026 à 09:09:26 UTC, avant le code)

Base : `ec9788cc` (245 tests et sous-tests, 136 mutations sur 136). Seuil de l'ADR : « **même image que le service** (`f5e6bcb0`) construite sur l'hôte, hors réseau, depuis la fermeture native ; le rattrapage ne reconstruit pas un commit attesté ». Retour arrière : rien n'est posé. Plan relu par le conseiller avant ces prédictions.

**D6 reste à trancher par le propriétaire.** Cette mesure l'éclaire, sans le trancher. Elle ne dit pas non plus où le téléchargement tournerait sous Argo : dans une étape avec réseau du Workflow de construction, ou dans un Workflow de préfetch séparé qui publie un artefact épinglé. Seule la seconde forme garde `resolvedDependencies` et l'attesteur 0.3.0 tels quels.

**Faits vérifiés avant d'écrire** :
- **`f5e6bcb0` sur l'hôte.** C'est l'image prédite par la 07c ([`banc-hote.log`](../../bricks/07c-reconstruction-go/resultats/banc-hote.log), l. 13 et 22). Ses entrées :
  - la source canon de la 03 (commit local `b47e1842`) ;
  - le `web/dist` de la 03 ;
  - la fermeture de Hermeto de la 03 ;
  - Go 1.26.11.

  Le binaire est `56f3cd7d…b5c2` (l. 23 et 38). L'image de build construite sur l'hôte est `06359cd6…` (l. 12), et non `8c11e856` comme dans le cluster : l'image finale part de `scratch`, et seul le binaire y entre.
- **Dockerfile de la 04** : il lit `GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download` dans le contexte `deps`. `bench.sh` fixe ce contexte à `$B03/canon/deps`.
- **Fermeture de Hermeto en service** (`f-1`, `74c265e7`) : 7 fichiers.
  - `.build-config.json`, le fichier d'environnement de Hermeto ;
  - les 6 fichiers Go de chi v5.2.3 : `list`, `.info`, `.lock`, `.mod`, `.zip` (111 305 octets), `.ziphash`.

  Ces 6 fichiers sont égaux, octet pour octet, à ceux de la fermeture canon de la 03. `publier-fermeture` publie un fichier par couche, fichiers triés, date fixe, `bom.json` exclu.
- **`sample-app`** : un seul module requis, chi v5.2.3 ; `go.sum` a 2 lignes.
- **Rattrapage de la 08** : chaque minute, il lit la tête de `main` dans Forgejo. Si le PipelineRun `<gabarit>-<commit>` n'existe pas, il le crée. Issues : `PRESENT`, `CREE`, `DEJA`, `KO`.
- **Nom du Workflow.**
  - L'attesteur exige un nom de 52 caractères au plus (`reNom`). `sample-app-<commit>` en compte 51 ; `sample-app-v1-<commit>` en compte 54.
  - Argo v4.1.6 nomme les pods `<workflow>-<gabarit>-<hash>`, jusqu'à 253 caractères (`workflow/util/pod_name.go`, lu au tag). Le label `workflows.argoproj.io/workflow` porte le nom du Workflow : 63 caractères au plus.
- **Règle `argo-workflows`** : seul le déclencheur crée ; la spec ne contient que `workflowTemplateRef.name` et `arguments.parameters` (`depot`, `commit`). Le nom n'est pas lié au commit.

**Ce qui sera fait** :
- **Fermeture native**, par `fermeture-native.sh` dans ce banc. Tout se passe sous `~/.cache/supply-chain-argo-l3/1b`, effacé à la fin. Rien n'est écrit dans Zot ni dans le cluster.
  1. Témoin : le téléchargement sous `unshare -rn`.
  2. `go mod download -json` sur une copie de la source.
     - Réglages : Go 1.26.11, `GOTOOLCHAIN=local`, `GOENV=off`, `GOFLAGS=-modcacherw`, `GOPROXY=https://proxy.golang.org`, `GOSUMDB=sum.golang.org`, `GOMODCACHE` neuf.
     - Source : `proxy.golang.org`, un module, un zip de 111 305 octets.
     - La fermeture est le seul arbre `cache/download`, rangé au chemin que lit le Dockerfile.
  3. Comparaison fichier par fichier avec `f-1`.
  4. Compilation hors BuildKit, sans réseau, depuis la fermeture native ; puis depuis une copie dont le zip est altéré d'un octet.
  5. Un dossier neuf, à la forme de la 03 :
     - source et `web/dist` copiés depuis la 03 ;
     - le binaire de l'étape 4 ;
     - `canon/deps` qui ne contient que la fermeture native.

     `bench.sh` de la 04 y tourne tel quel, avec BuildKit rootless sous `rootlesskit --net=none`.
  6. Témoin : une étape `RUN` sans `--network=none` sur ce démon.
  7. Digest de l'artefact : la commande de `publier-fermeture`, vers un layout OCI local, deux fois, puis sur `f-1`.
- **Rattrapage** : programme neuf, `rattrapage/`, dans ce banc ; celui de la 08 n'est pas touché. Bibliothèque standard seule.
  - Il crée `sample-app-<commit>` dans `builds-argo`, avec `workflowTemplateRef` et `arguments` seulement.
  - Il est testé contre un Forgejo et une API factices (`httptest`, TLS).
  - Son corps de référence est recopié dans les données de test de l'attesteur, et jugé par le banc synthétique.
  - Le code de l'attesteur ne change pas (0.3.0).

**Prédictions** :

| # | Prédiction | Confiance |
|---|---|---|
| FN1 | Sous `unshare -rn`, le téléchargement échoue, faute de route vers `proxy.golang.org`, et ne laisse aucun `.zip` | haute |
| FN2 | Avec le réseau, `go mod download` réussit. `go.mod` et `go.sum` restent inchangés (sha256 avant et après). `cache/download` porte exactement les 6 fichiers de chi v5.2.3 : ni `sumdb/`, ni autre module, puisque `go.sum` est complet | moyenne, pour l'absence de `sumdb/` |
| FN3 | Face à `f-1`, fichier par fichier : `.zip`, `.mod` et `.ziphash` égaux (contenus fixés par `go.sum`) ; `.lock` vide, égal ; `.info` et `list` égaux ; `.build-config.json` absent, et aucun `bom.json` | haute, sauf `.info` et `list` : moyenne (écrits par Go d'après la réponse du proxy, non lus dans le code) |
| FN4 | Compilée hors BuildKit et sans réseau depuis la fermeture native, la source donne le binaire `56f3cd7d…b5c2`. Avec le zip altéré d'un octet : refus `checksum mismatch` par `go.sum`, et aucun binaire | haute |
| FN5 | Le démon BuildKit démarre sous `rootlesskit --net=none`. Une étape `RUN` sans `--network=none` y échoue (`wget: bad address`). S'il ne démarre pas, l'échec est consigné et un second passage tourne sous `--net=host`, comme à la 07c. Le seuil ne vaudrait alors que pour les étapes `RUN --network=none` | moyenne |
| FN6 | `bench.sh` de la 04, inchangé, sur le dossier neuf : 0 KO. L'image de build est identique deux fois (`06359cd6…`). L'image `sample-app` est identique sur 2 constructions et 2 chemins : **`sha256:f5e6bcb0…e7c7`**. Le binaire de l'image est celui de FN4. Les deux négatifs (fermeture vide, réseau) sont conformes. Le dossier ne contient ni `.build-config.json` ni lien | haute |
| FN7 | Règle fixée d'avance : si FN6 ne rend pas `f5e6bcb0`, un témoin tourne avec la fermeture de Hermeto de la 03 sur le même démon, pour départager le démon et la fermeture. Sinon, pas de témoin | règle |
| FN8 | La commande de `publier-fermeture`, vers un layout OCI local, rend deux fois le même digest pour la fermeture native : 6 couches, digest différent de `74c265e7`, qui en a 7 avec `.build-config.json`. Sur `f-1`, la même commande rend `74c265e7` : c'est bien la commande du service | haute |
| RT1 | Le corps créé porte exactement : `apiVersion`, `kind`, `metadata` (nom `sample-app-<commit>`, 51 caractères ; espace `builds-argo` ; label `poc.test/declencheur=rattrapage`) et `spec` (`workflowTemplateRef.name` = `sample-app-v1` ; `arguments.parameters` = `depot`, `commit`). Ni `ttlStrategy`, ni `generateName`, ni autre champ. Il est égal au fichier de référence | haute |
| RT2 | Un Workflow présent, du même commit et du même modèle, rend `PRESENT`, sans création, quelle que soit sa phase : `Succeeded`, `Failed`, `Error`, `Running` ou sans statut | haute |
| RT3 | Absent (404) : une création, `CREE`. Un 409 à la création rend `DEJA`, code 0 | haute |
| RT4 | `KO`, code 1, aucune création dans chacun de ces cas : Forgejo injoignable après les essais, en 500, ou JSON illisible ; dépôt, `clone_url`, branche ou commit non conformes ; API en 403 ou en 500 à la lecture ; Workflow présent d'un autre commit ou d'un autre modèle ; nom de plus de 52 caractères | haute |
| RT5 | 60 passages simulés, la tête valant A, puis B, puis de nouveau A, contre une API factice qui garde les objets : 2 créations, A et B ; le retour sur A rend `PRESENT`. Témoin : les mêmes passages, avec chaque Workflow effacé 10 passages après sa création, comme le ferait un TTL. A est alors recréé : 3 créations | haute |
| RT6 | Le corps de référence, donné au banc synthétique `sample-app-v1` de l'attesteur (code inchangé, 0.3.0), est attesté, et `externalParameters` porte sa spec. Nommé `sample-app-v1-<commit>` (54 caractères), le même corps est refusé (`identite`) | haute |
| RT7 | Rattrapage : `gofmt`, `vet`, bibliothèque standard seule, tests réussis. Chaque garde retirée seule fait échouer au moins un test ; le nombre de mutations sera fixé avec le code. Attesteur : tous les tests passent, plus de 245 ; ses 136 mutations restent tuées | moyenne |

**Limites connues avant le passage** :
- **« Commit attesté » n'est pas visible du rattrapage** : il voit un Workflow par son nom. La garantie tient tant que le Workflow existe, sans TTL ni purge. Aucune purge n'est écrite, et une purge devra garder la tête. Si la tête revient sur un commit purgé, celui-ci est reconstruit et reçoit une seconde provenance, d'une autre invocation.
- Un Workflow en échec sur la tête n'est jamais relancé par le rattrapage : il rend `PRESENT`, comme sous Tekton. Il faut le supprimer à la main.
- Restent pour le jalon 1c :
  - le lien entre le nom et le commit, dans l'admission ;
  - `sample-app-v1`, absent de la liste des modèles de `argo-workflows` ;
  - le manifeste du rattrapage (CronJob, droits, Cilium).
- **Modèle et fermeture.** Une fermeture native ne peut pas avoir le digest `74c265e7`, qu'épingle `sample-app-v1`. Il faudrait un modèle révisé, sous un nouveau nom ; il n'est pas créé ici.
- **Pas de SBOM.** La fermeture native n'a pas de SBOM : le `bom.json` de Hermeto disparaît. L'arbre des dépendances et les licences relèvent de la piste du remplaçant de Hermeto, pas de D6.
- **Portée de la mesure.** Un seul module, sans dépendance transitive : la mesure ne dit rien d'un projet plus gros. Le téléchargement se fait depuis l'hôte, pas depuis le cluster.

## Jalon 1b : résultats (04/12/2026, de 09:17:46 à 09:20:49 UTC, à sec)

Code : [`fermeture-native.sh`](fermeture-native.sh), [`rattrapage/`](rattrapage/) (programme neuf ; celui de la 08 n'est pas touché), `bancSampleAppDe` et [`attesteur/rattrapage_test.go`](attesteur/rattrapage_test.go) côté tests. Le code de l'attesteur ne change pas : version 0.3.0, captures non rejouées. Réseau : `proxy.golang.org`, à l'étape FN2 seulement (un module, zip de 111 305 octets). Rien dans Zot ni dans le cluster ; dossier de travail effacé.

| # | Verdict | Journal |
|---|---|---|
| FN1 | **Tenue.** Sous `unshare -rn`, le téléchargement échoue : `lookup proxy.golang.org`. Aucun `.zip` | [`1b-fermeture-1.log`](resultats/1b-fermeture-1.log) |
| FN2 | **Tenue.** `go mod download` réussit (code 0). `go.mod` et `go.sum` sont inchangés, et `Sum` et `GoModSum` sont ceux de `go.sum`. `cache/download` porte exactement 6 fichiers, tous de chi v5.2.3 ; pas de `sumdb/` | idem |
| FN3 | **Tenue**, `.info` et `list` compris. Les 6 fichiers sont égaux, octet pour octet, à ceux de `f-1`. Seul `.build-config.json`, le fichier de Hermeto, manque : la fermeture native a 6 fichiers, `f-1` en a 7. Aucun `bom.json` | idem |
| FN4 | **Tenue.** Compilée hors BuildKit et sans réseau depuis la fermeture native, la source donne le binaire `56f3cd7d…b5c2`. Deux altérations sont refusées, sans binaire : un octet du zip inversé (`zip: checksum error`) ; un octet de `tree_test.go` changé dans un zip réécrit valide (`verifying github.com/go-chi/chi/v5@v5.2.3: checksum mismatch`). C'est donc bien `go.sum` qui refuse le second cas | idem |
| FN5 | **Tenue.** BuildKit 0.25.2 rootless démarre sous `rootlesskit --net=none`. Une étape `RUN` sans `--network=none` y échoue : `wget: bad address 'proxy.golang.org'`. Le second passage sous `--net=host` n'a pas servi | idem |
| FN6 | **Tenue.** `bench.sh` de la 04, inchangé, tourne sur le dossier neuf, sans lien ni `.build-config.json` : code 0, 0 KO, 62 s. L'image de build est identique deux fois (`06359cd6…`). L'image `sample-app` est identique sur 2 constructions et 2 chemins : **`sha256:f5e6bcb0…e7c7`, l'image du service**. Le binaire de l'image est celui de FN4. Les deux négatifs (fermeture vide, réseau) sont conformes | idem |
| FN7 | Règle non déclenchée : FN6 rend `f5e6bcb0`, donc pas de témoin | idem |
| FN8 | **Tenue.** La commande de `publier-fermeture`, vers un layout OCI local, rend deux fois `sha256:31553c4f…05f1` pour la fermeture native : 6 couches, digest différent de `74c265e7`. Sur `f-1`, la même commande rend `74c265e7`, le digest du service | idem |
| RT1 | **Tenue.** Le corps créé est égal à [`rattrapage/testdata/workflow.json`](rattrapage/testdata/workflow.json) : nom `sample-app-<commit>` de 51 caractères, `builds-argo`, label du rattrapage, `workflowTemplateRef.name` et `arguments.parameters` (`depot`, `commit`), rien d'autre | [`rattrapage-1.log`](resultats/rattrapage-1.log) |
| RT2 | **Tenue.** Un Workflow présent rend `PRESENT`, sans création, pour les cinq phases : `Succeeded`, `Failed`, `Error`, `Running`, et sans statut | idem |
| RT3 | **Tenue.** 404 donne une création (`CREE`). Un 409 à la création rend `DEJA`, sans erreur | idem |
| RT4 | **Tenue**, sur 31 cas : les cas prédits, plus une redirection 302 vers un dépôt valide, une CA absente ou illisible, un préfixe de 12 caractères (nom de 53), un modèle ou un espace invalides, et zéro essai. Chaque cas rend `KO` et rien n'est créé. Aucun POST n'est envoyé, sauf dans les deux échecs de création (500, 403), qui en envoient un, sans rien créer. Les refus de réglages (préfixe, modèle, espace, essais, CA, jeton) tombent avant toute requête | idem |
| RT5 | **Tenue pour l'essentiel, compte du témoin démenti.** Sans TTL : 2 créations (A au passage 1, B au passage 21), et le retour sur A, au passage 41, rend `PRESENT`. Témoin, Workflows effacés 10 passages après leur création : A est bien recréé. Mais il y a **6 créations**, pas 3 : A aux passages 1, 11, 41 et 51, B aux passages 21 et 31. Mon compte oubliait qu'un TTL recrée aussi la tête tant qu'elle reste la tête. C'est exactement le conflit de l'ADR (« la tête de `main` serait reconstruite chaque jour ») | idem |
| RT6 | **Tenue.** Le corps de référence, recopié dans [`attesteur/testdata/rattrapage-workflow.json`](attesteur/testdata/rattrapage-workflow.json) (égalité contrôlée par `essais.sh`), est attesté par le banc synthétique `sample-app-v1`, et `externalParameters` vaut `{"spec": …}` de ce corps. Nommé `sample-app-v1-<commit>` (54 caractères), le même corps est refusé (`identite`) | [`go-8.log`](resultats/go-8.log) |
| RT7 | **Tenue, après une correction du banc de mutations.** Rattrapage : `gofmt`, `vet`, bibliothèque standard seule, 42 tests et sous-tests, couverture 92,4 %. Au [passage 1](resultats/mutations-rattrapage-1.log), une de mes 26 mutations ne compilait pas : `return true` laissait `reflect` inutilisé, la même faute qu'aux passes précédentes. Réécrite (`reflect.DeepEqual(a, a)`), elle est tuée au [passage 2](resultats/mutations-rattrapage-2.log) : **26 sur 26**. Attesteur : 246 tests et sous-tests (245 + `TestRattrapageCorps`), couverture inchangée (75,7 %) ; mutations : **136 sur 136** au passage 18, sans changement de code | idem, [`mutations-18.log`](resultats/mutations-18.log) |

**Seuil du jalon 1b** (« même image que le service (`f5e6bcb0`) construite sur l'hôte, hors réseau, depuis la fermeture native ; le rattrapage ne reconstruit pas un commit attesté ») : **atteint à sec**, pour l'évaluation seulement (D1 = (a)).
- L'image est `f5e6bcb0`, construite deux fois par un démon sans réseau, depuis une fermeture où Hermeto n'entre pas.
- Le rattrapage ne recrée pas un Workflow présent, quelle que soit sa phase. Il ne voit pas « attesté » : il voit un Workflow par son nom. La garantie tient donc tant que le Workflow existe ; le témoin RT5 montre qu'un effacement la fait tomber.

**Ce que la mesure dit pour D6** (faits ; la décision reste au propriétaire) :
- Pour `sample-app`, `go mod download` rend les 6 fichiers Go de la fermeture de Hermeto, octet pour octet. Seul manque `.build-config.json`, que le Dockerfile ne lit pas.
- La fermeture native, publiée par la commande du service, aurait le digest `31553c4f…` et non `74c265e7`. L'adopter demanderait un modèle révisé sous un nouveau nom, et une nouvelle entrée déclarée dans la configuration de l'attesteur. Publiée sous un chemin qui contient `/fermetures/`, elle resterait reconnue par `est_entree` de la 10.
- La mesure ne dit pas où le téléchargement tournerait sous Argo : étape avec réseau du Workflow de construction, ou Workflow de préfetch séparé qui publie un artefact épinglé. Seule la seconde forme garde `resolvedDependencies`, la 10 et l'attesteur 0.3.0 tels quels.
- Rien ne remplace le `bom.json` de Hermeto : l'arbre des dépendances et les licences relèvent de la piste du remplaçant de Hermeto.

**Ce qui reste** :
- Aucune purge n'est écrite. Une purge devra garder la tête. Si la tête revient sur un commit purgé, il est reconstruit et reçoit une seconde provenance.
- Un Workflow en échec sur la tête n'est jamais relancé : il faut le supprimer à la main, comme sous Tekton.
- Jalon 1c : lier le nom au commit dans l'admission ; ajouter le modèle à la liste de `argo-workflows` ; écrire le manifeste du rattrapage (CronJob, droits, Cilium).
- Portée : un seul module sans dépendance transitive ; téléchargement depuis l'hôte, pas depuis le cluster.

**Additif du 04/12/2026 (09:24:57 UTC), après la relecture du conseiller** (aucune mesure relancée, aucun verdict changé) :
- **`web/dist` et la source viennent de la 03, avec Hermeto.**
  - `build-apres/web/dist` a été construit hors ligne par `bench.sh` de la 03, depuis le préfetch npm de Hermeto (`fetch-deps` gomod et npm, puis `inject-files`).
  - La source copiée porte deux fichiers réécrits par `inject-files` : `web/package.json` et `web/package-lock.json` diffèrent de `poc/sample-app` de ce dépôt (comparés ce jour ; les 10 autres fichiers sont égaux).
  - Le binaire n'embarque que `web/dist` (`//go:embed all:web/dist`), et l'image finale ne contient que le binaire.

  « Une fermeture où Hermeto n'entre pas » ne vaut donc que pour Go. `web/dist`, seconde entrée de l'image, reste produit avec Hermeto, comme dans le service, où c'est un intrant produit sur l'hôte (README de la 03). La mesure ne montre pas que `go mod download` remplace Hermeto.
- **RT6 porte sur le nom et la spec**, pas sur le label du corps : le Workflow synthétique n'a pas de label. L'attesteur ne lit les labels et annotations que sur les pods (`evaluer.go`, l. 275 et 284).
- **RT7 : gardes non mutées.** La borne de la boucle `JOINT` (une mutation y bouclerait sans fin), le délai des clients, le plancher TLS et le plafond de lecture ne sont pas mutés.
- **Règles relues pour le nom `sample-app-<commit>`, rien d'exécuté** :
  - `argo-resultats` (`admission/regles.yaml`, l. 119-132) prend le nom du Workflow dans le label `workflows.argoproj.io/workflow`, exige un pod préfixé par ce nom, puis un résultat nommé `<workflow>-<dernier segment du nom du pod>`. Le commit n'a pas de tiret. Pour un pod `sample-app-<commit>-construire-<hash>`, le dernier segment est le hash, et le nom attendu est `sample-app-<commit>-<hash>`, l'identifiant de nœud d'Argo, nom du Workflow suivi du hash (`pod_name.go`). La dérivation tient à la lecture.
  - `argo-resultats` et `argo-workflows` visent encore l'espace `builds`. `argo-workflows` attend aussi le compte `declencheurs:declencheur`. Le corps vise `builds-argo`, et le compte du rattrapage n'est pas écrit : à adapter au jalon 1c.
  - Un pod de `sample-app-<commit>` fait environ 73 caractères. Argo en admet 253 (`pod_name.go`), mais la forme réelle n'est pas mesurée avant le jalon 4.
- **D6 : ce que la réponse change.** Dans le périmètre décidé (D1 = (a) : 1c, puis l'essai Kata du jalon 2), seul le jalon 1c consommerait la réponse, et seulement si un Workflow de préfetch séparé était retenu. Il ajouterait :
  - un second modèle ;
  - un chemin Zot ;
  - une sortie vers `proxy.golang.org` dans les politiques Cilium.

  Une étape avec réseau dans le Workflow de construction retirerait l'entrée épinglée que la passe B du jalon 1a vient d'inscrire. Rien de cela ne fait de `go mod download` un remplaçant de Hermeto : Go seul, un module, sans SBOM ; la piste de l'ADR 0009 recoupe la question.

**D6, 04/12/2026 (09:30:47 UTC)** : **Reporté le 04/12/2026 (09:30 UTC) par le propriétaire** (« Reporter D6 »), sur la proposition relue par le conseiller : `sample-app-v1` garde la fermeture de Hermeto `74c265e7` ; aucun Workflow de préfetch au jalon 1c. La fermeture native mesurée ici n'est pas publiée ; `fermeture-native.sh` reste rejouable.

## Jalon 1c de l'ADR 0008, passe A : règles natives sous les noms du service, prédictions (écrites le 04/12/2026 à 09:37:27 UTC, avant le code)

Base : `c17490f4` (D6 reporté : `sample-app-v1` garde `74c265e7`). Le jalon 1c est découpé en trois passes, relu par le conseiller ; son seuil (« objets jugés au CLI ; liste des écarts attendus chez l'autre session ») ne sera déclaré qu'après la troisième :
- **A** : règles natives sous les noms du service ;
- **B** : manifestes, jugés par les politiques Kyverno du service et par les règles natives ;
- **C** : tri des lectures à l'échelle du cluster dans les scripts de l'autre session.

Rien n'est posé ; aucun accès au cluster.

**Faits relevés avant d'écrire** (lecture seule, dépôt à `e91e91eb` par `git show` ; aucun commit de la branche de service n'a touché la 08, la 08b ni la 08c depuis) :
- **Version** : RKE2 `v1.35.9+rke2r1`, lue dans le dépôt (README et journal d'installation de la 08b), pas dans le cluster : aucun accès n'est configuré ici. Le banc kind tournait en 1.35.8 ; ses règles natives y avaient passé 73 cas sur l'API server.
- **Kyverno en service** : contrôleur d'admission v1.19.2 avec correctif local (`kyverno-admission.sh` de la 08). Ses règles sont des `ValidatingPolicy` en CEL.
  - `zone-build` (refus) ne vise que `builds`, et y interdit tout jeton projeté : Argo en a besoin, d'où « une règle propre pour `builds-argo` » (ADR).
  - `zone-confiance` (refus) vise une liste fermée de 9 espaces, sans les espaces d'Argo.
  - `pods-isolation` (refus) vise tous les pods.
  - `limites-obligatoires`, `images-zot-par-digest`, `jeton-compte-default` et `espace-default-interdit` sont en audit.
- **Pod Security** : `restricted` partout, sauf `kube-system` et la RuntimeClass `kata`.
- **Cilium** : `espaces-sans-politique` couvre une liste fermée d'espaces, et les sorties de `builds` passent par des CIDR. Aucune politique ne viserait les espaces d'Argo.
- **Argo v4.1.6, lu au tag** (`workflow/controller/workflowpod.go`, l. 476-485) : le contrôleur crée chaque pod avec le label `workflows.argoproj.io/workflow` et l'annotation `workflows.argoproj.io/node-name`, qui vaut `<workflow>.publier` pour l'étape de publication. Le nœud vient du modèle revu, et seul le contrôleur crée les pods.
- **Ce qui refuserait `sample-app-v1` dans la règle `argo-pods` du banc**, à la lecture :
  - le Secret de publication, déjà connu ;
  - le volume ConfigMap `ca-poc` des étapes `sources`, `entrees` et `publier`, constat neuf : la règle n'admet que `emptyDir`, PVC et le jeton projeté.

**Ce qui sera fait** :
- **`admission/regles.yaml` reste tel quel** : c'est le texte que kind a jugé. Une variante, `admission/regles-service.yaml`, en dérive, et le `diff` est journalisé. Chaque ligne qui diffère est un changement nommé, couvert par au moins un cas :
  1. **espaces et comptes** : `builds` → `builds-argo` ; déclencheur `declencheurs:declencheur` → `declencheurs-argo:rattrapage` ; étapes `builds-argo:build` ; contrôleur `argo:argo` inchangé ; déployeur toujours `@DEPLOYEUR@`, l'identité RKE2 étant à lire en passe B ;
  2. **liste des modèles** : `['sample-app-v1']` ;
  3. **nom lié au commit** : exactement deux paramètres, `depot` et `commit`, chacun une fois ; commit de 40 caractères hexadécimaux en minuscules ; `metadata.name == 'sample-app-' + commit`. Les arguments deviennent obligatoires : `wf-sans-arguments` passe de `pass` à `fail` ;
  4. **`ca-poc`** : un volume `configMap` admis s'il s'appelle `ca-poc` et vise la ConfigMap `ca-poc` ;
  5. **Secret de publication** : un volume `secret` admis s'il s'appelle `zot`, vise `zot-argo` sans `items`, et seulement dans un pod dont l'annotation `node-name` finit par `.publier`.
- **Une seule source de pods.** Les quatre pods de `sample-app-v1` du banc Go sont exportés une fois dans `attesteur/testdata/sample-app-pods.json`, sous le nom `sample-app-<commit>` du rattrapage. Un test Go compare le fichier à chaque passage ; l'écriture se fait par une variable d'environnement. Le même fichier, réduit à la forme de création (sans `status`, ni `uid`, ni `nodeName`), est donné aux règles natives, puis, en passe B, à Kyverno.
- **`cas.py` prend un mode `service`.**
  - Les 73 cas du banc y sont repris sous les noms du service.
  - S'y ajoutent les cas des cinq changements, les quatre pods exportés et le corps du rattrapage.
  - Sans le mode, la sortie reste celle d'avant.

  `essais-admission-vap.sh` prend le mode en second argument. Le manifeste `namespace-install.yaml` d'Argo v4.1.6, qui fournit les CRD, est téléchargé depuis la release GitHub et contrôlé par son empreinte du 24/11 (`acf23714…`). Il est gardé dans `~/.cache/supply-chain-argo-l3/argo-v4.1.6`, puisque les essais le relisent.

**Prédictions** :

| # | Prédiction | Confiance |
|---|---|---|
| CA1 | Témoin de non-régression : règles et cas du banc, sans le mode `service`, 73 cas conformes sur 73, comme le 24/11. Le fichier `cas.tsv` du mode kind est identique, octet pour octet, à celui produit par `cas.py` à `c17490f4` | haute |
| CA2 | Les quatre pods exportés de `sample-app-v1` sont admis par `argo-pods` de la variante, et refusés par celle du banc : `entrees` et `publier` pour `ca-poc` et le Secret, `sources` pour `ca-poc`. `construire` est admis par les deux, sans `ca-poc` et sous Kata | haute |
| CA3 | Le corps du rattrapage (`rattrapage/testdata/workflow.json`), créé par `declencheurs-argo:rattrapage`, est admis par `argo-workflows` de la variante. Sont refusés : un nom d'un autre commit, un nom sans préfixe, un commit en majuscules ou de 39 caractères, `commit` en double, `depot` absent, des arguments absents, le modèle `banc-v1`, l'ancien déclencheur, l'espace `builds` | haute |
| CA4 | Secret et ConfigMap : refus pour le Secret `zot` dans le pod `entrees`, un autre `secretName`, un Secret avec `items`, une annotation `node-name` absente ou finissant par `.construire`, un ConfigMap d'un autre nom, et `ca-poc` qui vise une autre ConfigMap. Le Secret avec `defaultMode: 420` est admis | haute |
| CA5 | Les 73 cas du banc, passés sous les noms du service, gardent leur verdict, sauf `wf-sans-arguments`, qui passe de `pass` à `fail` (changement 3). Tous les cas du mode `service` sont conformes ; leur nombre sera fixé avec le code. Le témoin « règle face à un objet qu'elle ne vise pas » reste sans verdict | moyenne |
| CA6 | Attesteur inchangé (0.3.0). Tous les tests passent, dont la comparaison du fichier exporté. Le banc synthétique attestait déjà ces pods : rien ne change de son côté | haute |

**Limites connues avant le passage** :
- Le CLI ne juge que des créations : la sémantique des expressions changées en UPDATE et en CONNECT n'est pas mesurée avant un API server.
- Le CLI de Kyverno n'est pas le binaire corrigé en service. Les politiques Kyverno du service (`pods-isolation`, `zone-build`) et Pod Security `restricted` ne sont pas jugées ici : c'est la passe B.
- Les pods exportés n'ont pas encore les champs que le service imposera (limites sur `wait` et `init`, zone, `seccompProfile`) : c'est aussi la passe B.
- L'annotation `node-name` est fiable parce que seul le contrôleur crée les pods, ce que la même règle exige. Un contrôleur compromis échappe à toute règle de ce banc, comme avant.

## Jalon 1c, passe A : résultats (04/12/2026, de 09:40:51 à 09:43:21 UTC, à sec)

Code : [`admission/regles-service.yaml`](admission/regles-service.yaml) (dérivé de `regles.yaml` par 15 remplacements exacts, les cinq changements nommés), `cas.py` en mode `service`, [`essais-admission-vap.sh`](essais-admission-vap.sh) en mode `service`, `essais.sh admission-natives`, [`attesteur/export_test.go`](attesteur/export_test.go) et [`attesteur/testdata/sample-app-pods.json`](attesteur/testdata/sample-app-pods.json). Code de l'attesteur inchangé (0.3.0). Réseau : le manifeste `namespace-install.yaml` d'Argo v4.1.6, depuis la release GitHub, 11 984 924 octets, empreinte égale à celle du 24/11 (`acf23714…`), gardé dans `~/.cache/supply-chain-argo-l3/argo-v4.1.6` pour les essais suivants.

| # | Verdict | Journal |
|---|---|---|
| CA1 | **Tenue.** `cas.py` sans le mode `service` rend exactement la sortie de `c17490f4` : dossier entier identique, 73 cas. Les règles du banc donnent 73 cas conformes sur 73, comme le 24/11 | [`admission-natives-1.log`](resultats/admission-natives-1.log) |
| CA2 | **Tenue.** Les quatre pods exportés sont admis par `argo-pods` de la variante. Face à la règle du banc, `sources`, `entrees` et `publier` sont refusés (« volumes : emptyDir, PVC, et le jeton projeté »), et `construire` est admis | idem |
| CA3 | **Tenue.** Le corps du rattrapage, créé par `declencheurs-argo:rattrapage`, est admis. Tous les refus prédits tombent, plus un cas : `parameters` vide | idem |
| CA4 | **Tenue.** Le Secret `zot` du pod `publier`, avec `defaultMode: 420`, est admis. Neuf refus : Secret dans `entrees` ; autre `secretName` ; `items` ; volume renommé ; annotation `node-name` absente ; `node-name` de `construire` ; label du Workflow d'un autre nom ; ConfigMap d'un autre nom ; `ca-poc` vers une autre ConfigMap | idem |
| CA5 | **En partie tenue ; témoin démenti.** Les 73 cas du banc, passés sous les noms du service, gardent leur verdict, sauf `wf-sans-arguments`, passé de `pass` à `fail`. Les 102 cas du mode `service` sont conformes. Mais le témoin « règle face à un objet qu'elle ne vise pas » n'a jamais été sans verdict : il rend `fail: 1`, en mode kind comme en mode `service`, et déjà le 24/11 ([`admission-vap-3.log`](resultats/admission-vap-3.log) ; README, résultats à sec). J'avais mal relu le libellé du script, qui dit « attendu : sans verdict ». Conséquence : le CLI ne juge ni les critères de ressource ni les sélecteurs d'espace. Le passage de `builds` à `builds-argo` dans les deux liaisons à sélecteur n'est donc **pas mesuré**. Seules les validations qui nomment l'espace dans l'expression le sont | idem |
| CA6 | **Tenue.** Attesteur inchangé (0.3.0) : 247 tests et sous-tests (246 + `TestPodsSampleAppExport`), couverture 75,7 %. Le banc atteste les quatre pods avant de les comparer au fichier | [`go-9.log`](resultats/go-9.log) |

**Bilan de la passe A** : les cinq changements nommés sont écrits dans `regles-service.yaml`, et chacun est couvert par des cas, admis comme refusés : 102 cas conformes au CLI. `sample-app-v1` et le corps du rattrapage passent les règles natives de service, à la lecture du CLI, pour des créations seulement. Ce qui reste hors de la mesure :
- les sélecteurs d'espace des liaisons et les critères de ressource (CA5) ;
- les modifications et les entrées (`UPDATE`, `CONNECT`) ;
- les politiques Kyverno du service, Pod Security, et les champs que le service imposera aux pods : c'est la passe B.

Le libellé du témoin dans `essais-admission-vap.sh` n'est pas corrigé ici ; il le sera avec la passe B.

**Additif du 04/12/2026 (09:52:23 UTC), après la relecture du conseiller** (aucun verdict de règle changé) :
- **CA5, conséquence corrigée.** Ma phrase « le CLI ne juge ni les critères de ressource ni les sélecteurs d'espace » allait au-delà de la mesure : le témoin du 24/11 ne montrait que les critères de ressource. Deux témoins ont été ajoutés : le pod `construire` dans `builds` face à la liaison de service, et dans `builds-argo` face à celle du banc.
  - Au [passage 2](resultats/admission-natives-2.log), j'attendais un verdict (`pass`) ; les deux rendent **aucun résultat** (`0 0 0 0`). Le CLI applique donc le sélecteur d'espace des liaisons. Il n'ignore que les critères de ressource.
  - Au [passage 3](resultats/admission-natives-3.log), avec l'attendu fixé à « aucun » : 104 cas conformes sur 104 en mode `service`, 73 sur 73 en mode kind, de 09:49:44 à 09:52:16 UTC.

  Le passage de `builds` à `builds-argo` dans les deux liaisons à sélecteur est donc **mesuré au CLI**, en création.
- **Libellé du témoin** dans `essais-admission-vap.sh` : il annonçait « attendu : sans verdict » depuis le 24/11, alors que le CLI rend `fail`. Il dit maintenant ce qui est observé.
- **Les pods exportés sont la forme réduite de l'attesteur.** Ils passent par ses types `Conteneur` et `Contexte`.
  - `wait` et `init` n'ont pas de `securityContext`.
  - `main` n'a que `privileged` et `capabilities.add`.
  - Aucun pod n'a `seccompProfile`, `drop`, `resources`, `nodeSelector`, tolérances ni contexte de pod.

  Pour la passe A, aucun verdict n'en dépend : `argo-pods` ne fait qu'interdire. Mais la phrase des prédictions selon laquelle « le même fichier » irait à Kyverno en passe B est fausse : il ne porte pas ce que jugent Pod Security et `limites-obligatoires`. La passe B prendra une autre source, à fixer dans ses prédictions : un JSON générique tiré des gabarits du modèle, plus la forme capturée de `wait` et `init` (`captures-b`). Repasser ces pods par l'attesteur montrerait seulement qu'il ignore ces champs.
- **`argo-resultats` est mesurée avec le nom de 51 caractères.** En mode `service`, `tr-integre` et ses refus exécutent la dérivation sur `sample-app-<commit>` : 9 cas conformes (les 8 du banc, plus `tr-ancien-compte`), en création. L'additif du jalon 1b disait « lu, rien d'exécuté » ; c'est désormais mesuré au CLI.
- **Sortie du script en mode kind** : le format a changé (largeur des colonnes, ligne de mode, total). Aucun script du banc ne la lit ; les autres scripts n'écrivent que leur propre total.

**Correctif du 04/12/2026 (10:10:15 UTC), relevé en préparant la passe B** : les quatre règles de `durcissement.yaml` (08c) ne sont **pas en audit** dans le service, contrairement à ce que disent les faits relevés plus haut. Le fichier porte `[Audit]`, mais `h5_deny` les a passées en `Deny` le 06/11/2026 sur accord du propriétaire (README de la 08c, l. 403), et `rejeu.sh` rejoue cette étape (l. 267). J'avais lu le fichier, pas son histoire. L'état du cluster n'est pas relu ici. Aucun verdict de la passe A n'en dépend : elle ne jugeait que les règles natives.

## Jalon 1c, passe B1 : manifestes de service, jugés par les politiques Kyverno du service, Pod Security et les règles natives, prédictions (écrites le 04/12/2026 à 10:10:15 UTC, avant le code)

Base : `0d7a4acb`. Sur avis du conseiller, la passe B se scinde :
- **B1** : ce que le CLI juge. Manifestes des quatre espaces, pods de `sample-app-v1`, politiques Kyverno du service, Pod Security par un intermédiaire, règles natives.
- **B2** : Cilium, Zot, OpenBao et `limites.tsv`, en texte « lu, non jugé », hors du décompte des objets jugés au seuil du 1c.

Rien n'est posé ; aucun accès au cluster.

**Ce que change le correctif.** Un `fail` de `limites-obligatoires` ou d'`images-zot-par-digest` est un pod refusé. Deux points deviennent bloquants :
- les images d'Argo viennent de quay.io : le contrôleur, et `argoexec` pour `init` et `wait` ;
- `wait` n'a aucune limite dans les pods capturés, et le contrôleur comme l'attesteur du banc n'ont qu'une limite de mémoire.

**Faits relevés avant d'écrire** (lecture seule ; dépôt à `e91e91eb` par `git show`) :
- **Argo v4.1.6, `workflow/controller/workflowpod.go`**, lu au tag. Téléchargé depuis raw.githubusercontent.com : 92 746 octets, sha256 `12b03014…`, gardé dans `~/.cache/supply-chain-argo-l3/argo-v4.1.6/src`.
  - `init` et `wait` sont formés par `newExecContainer` (l. 1273-1281) : image de l'exécuteur, `resources` et `securityContext` de la clé `executor` de la ConfigMap du contrôleur. Leurs limites se règlent donc là, une fois pour tous les modèles.
  - `wait` reçoit tous les montages de `main` sous `/mainctrfs`, avec `readOnly` forcé à faux (`addOutputArtifactsVolumes`, l. 1684-1724). Dans `sample-app-v1`, `wait` monte donc en écriture les entrées de `construire`, et monte le Secret `zot` de `publier`. Constat lu, sans effet sur les règles jugées ici ; à porter au modèle de menace du jalon 2.
  - `nodeSelector`, tolérances et contexte du pod viennent du gabarit, sinon de la spec du modèle (l. 1341-1396).
  - Le nom d'un pod est `<workflow>-<gabarit>-<FNV-32a du nom de nœud>` : vérifié sur les six pods de `captures-b`.
- **Identité du déployeur dans RKE2 : `system:admin`.** Lue comme acteur direct d'une création dans un journal d'audit de la 08 sous RKE2 (`preuves-h5-test2.log`, l. 29), et non comme celui qui emprunte une identité. Elle remplace `kubernetes-admin` (kind) en mode `service`.
- **Rattrapage** : il lit le Workflow par son nom (`GET`), puis le crée (`POST`) (`rattrapage.go`, l. 227 et 252). Il lui faut `get` et `create` sur `workflows` de `builds-argo` ; le banc n'accordait que `create` au déclencheur.
- **Pod Security** : les espaces de confiance du service portent `pod-security.kubernetes.io/enforce: restricted` et `enforce-version: latest` (`declencheurs.yaml`, `porte.yaml`, `tsa.yaml`), en plus du défaut de RKE2.
- **`zone-confiance`** liste `declencheurs`. L'ADR n'y ajoute que `argo` et `attesteur`. Or le rattrapage détient un jeton qui crée des Workflows : j'ajoute aussi `declencheurs-argo`. C'est un écart avec l'ADR, nommé ici.

**Ce qui sera fait** :
- **Manifestes, dans `deploiement-service/`.**
  - `argo.yaml` et `attesteur.yaml` dérivent de ceux du banc kind (`deploiement/`, inchangés) par six changements nommés. Le `diff` est journalisé :
    - **S1, espaces et comptes** : `builds` → `builds-argo`, `declencheurs` → `declencheurs-argo`, compte `declencheur` → `rattrapage`, `--managed-namespace=builds-argo` ;
    - **S2, Pod Security** : les quatre espaces en `enforce: restricted` et `enforce-version: latest`, comme les espaces de confiance du service (le banc mettait `builds` en `baseline`) ;
    - **S3, images** : copies dans Zot au même digest, `sc-stockage.poc.test:5000/amont/argoproj/workflow-controller@sha256:a012a639…` et `…/amont/argoproj/argoexec@sha256:28432d91…` (copie au jalon 3) ; l'image de l'attesteur devient `@ATTESTEUR@` ;
    - **S4, limites** : `executor.resources` dans la ConfigMap ; limite de CPU pour le contrôleur et l'attesteur. Valeurs proposées, non mesurées ;
    - **S5, zone** : `nodeSelector zone=confiance` pour le contrôleur et l'attesteur ;
    - **S6, rôle du rattrapage** : `get` ajouté à `create`.

    Les arguments d'exécution de l'attesteur (registre en HTTP, période, adresse d'OpenBao) restent ceux du banc : jalon 3, non jugés.
  - `rattrapage.yaml` est neuf ; le banc n'en a pas. Il contient un CronJob `suspend: true` dans `declencheurs-argo`, avec l'image `@RATTRAPAGE@`, un jeton projeté de 10 min, `zone=confiance` et des limites. Sa NetworkPolicy relève de B2.
- **Règles proposées, dans `admission/kyverno-service.yaml`** :
  - `zone-confiance` du service, avec la liste élargie à `argo`, `attesteur` et `declencheurs-argo`. Le diff avec le texte de `e91e91eb` est journalisé ;
  - `zone-build-argo`, règle neuve pour `builds-argo` : `nodeSelector zone=build` ; `nodeName` absent ou `sc-build` ; jeton de compte de service admis dans le seul volume `exec-sa-token`.
- **Source de pods : `pods-service.py`.** Il forme les pods de création comme le contrôleur, à partir du modèle et de la clé `executor` de la ConfigMap. Il émule `newExecContainer`, les montages de `wait`, les volumes d'Argo (`var-run-argo`, `tmp-dir-argo`, `exec-sa-token`), les deux `podSpecPatch`, le zonage et les tolérances par défaut de l'API server. Les Deployments et le CronJob sont réduits à un pod, comme le fait `h5_sec` de la 08c.
  - **Oracle** : appliqué à `banc-v1` avec la ConfigMap du banc, il doit rendre les six pods de `captures-b` sur les champs que lisent les règles. Ces champs sont : comptes ; contexte du pod et des conteneurs ; `resources` ; images et noms des conteneurs ; volumes ; montages ; `env` porteurs de `valueFrom` ; espaces de l'hôte ; RuntimeClass ; tolérances ; label du Workflow ; annotation `node-name` ; nom du pod.
  - **Ce que l'oracle ne couvre pas** : `nodeSelector` et tolérances de zone ; le `podSpecPatch` du gabarit (RuntimeClass) ; les volumes `configMap` et `secret`. Le `podSpecPatch` du modèle n'est couvert que pour le volume projeté qu'il produit.
- **Jugements**, au CLI de Kyverno 1.19.2, par `essais-kyverno-service.sh`. Chaque appel utilise `--policy-report --output-format json`, et le résultat est lu règle par règle, comme le fait `durcissement.sh`. Les pods sont jugés quatre fois :
  - par les politiques du service telles qu'à `e91e91eb` : `admission.yaml`, et `durcissement.yaml` passé en `Deny` comme le fait `regles_deny` ;
  - par les mêmes avec les règles proposées ;
  - pour Pod Security, par une ClusterPolicy `podSecurity` `restricted` `latest`. C'est un intermédiaire, d'où des témoins ;
  - par les règles natives de service : `argo-pods`, pour les pods d'étape créés par le contrôleur.

  Le fichier de valeurs déclare les labels de chaque espace en jeu.
- **Règles natives, rejeu de la passe A.** En mode `service`, `essais-admission-vap.sh` et `cas.py` prennent `system:admin` comme déployeur, et la copie Zot d'`argoexec` comme exécuteur. Le mode kind reste, octet pour octet, celui de `c17490f4`. Le rejeu va dans un nouveau journal numéroté.

**Prédictions** :

| # | Prédiction | Confiance |
|---|---|---|
| PB1 | Oracle : sur `banc-v1`, avec la ConfigMap du banc, les six pods formés égalent ceux de `captures-b` sur les champs listés | moyenne |
| PB2 | Sélecteurs des ValidatingPolicy au CLI. Le pod du rattrapage reçoit un verdict de `zone-confiance` dans `declencheurs` (`pass`), et aucun dans `declencheurs-argo`. Un pod dans `kube-system` ne reçoit aucun verdict de `limites-obligatoires` (`NotIn`) ; un pod dans `builds-argo` en reçoit un | moyenne |
| PB3 | Politiques du service telles quelles, sur sept pods (quatre étapes, contrôleur, attesteur, rattrapage). `pods-isolation`, `limites-obligatoires`, `images-zot-par-digest` et `jeton-compte-default` rendent `pass` sur les sept. `zone-build`, `zone-confiance` et `espace-default-interdit` ne rendent aucun verdict. Écart attendu : le service tel qu'il est ne tient aucun des sept pods à une zone | haute |
| PB4 | Avec les règles proposées, `zone-confiance` rend `pass` pour le contrôleur, l'attesteur et le rattrapage, et `zone-build-argo` pour les quatre étapes. Les autres verdicts de PB3 ne changent pas | haute |
| PB5 | Témoins négatifs : chacun est refusé par la règle nommée, et par aucune autre des politiques Kyverno jugées. Sans `executor.resources` : `limites-obligatoires`, sur les quatre étapes. Contrôleur ou attesteur sans limite de CPU : `limites-obligatoires`. `argoexec` ou contrôleur pris sur quay.io : `images-zot-par-digest`. `construire` sans RuntimeClass : `pods-isolation`. Contrôleur sans zone, ou rattrapage avec une tolérance de zone : `zone-confiance` proposée. `sources` sans zone, ou un jeton projeté hors d'`exec-sa-token` : `zone-build-argo` | haute |
| PB6 | Pod Security, par l'intermédiaire. Un pod privilégié hors Kata et un pod sans `seccompProfile` sont refusés. `sources`, `entrees`, `publier`, le contrôleur, l'attesteur et le rattrapage passent `restricted`. `construire` échoue (privilégié, root) : il n'est admis dans le service que par l'exemption de la RuntimeClass `kata`, lue dans la configuration, non mesurée | moyenne |
| PB7 | Règles natives. Mode kind identique octet pour octet, 73 cas sur 73. Mode `service` avec `system:admin` et la copie Zot : 104 cas conformes sur 104. Les quatre pods d'étape de la passe B sont admis par `argo-pods` de la variante, et refusés avec `argoexec` pris sur quay.io | haute |

**Limites connues avant le passage** :
- Créations seulement, au CLI. Le CLI n'est pas le binaire de Kyverno corrigé en service.
- Les pods sont synthétiques, formés d'après ma lecture du code d'Argo. L'oracle ne les compare à de vrais pods que sur les champs listés, et pas sur ceux qu'il ne couvre pas.
- Pod Security est jugé par la bibliothèque qu'embarque Kyverno, pas par l'API server de RKE2 `v1.35.9`. L'exemption `kata` est lue, pas mesurée.
- Les images d'Argo ne sont pas encore dans Zot (jalon 3). Celles de l'attesteur et du rattrapage n'existent pas encore : elles sont jugées sur la forme d'une référence Zot par digest, avec un digest factice.
- Les mutations de l'API server autres que les tolérances par défaut ne sont pas émulées (jeton du compte `argo` monté d'office, par exemple). Aucune règle jugée ici ne les lit, sauf `zone-build`, qui ne vise pas ces pods.

## Jalon 1c, passe B1 : résultats (04/12/2026, de 10:17:11 à 10:20:26 UTC, à sec)

Code :
- manifestes [`deploiement-service/argo.yaml`](deploiement-service/argo.yaml), [`attesteur.yaml`](deploiement-service/attesteur.yaml) et [`rattrapage.yaml`](deploiement-service/rattrapage.yaml) ;
- règles proposées [`admission/kyverno-service.yaml`](admission/kyverno-service.yaml), et intermédiaire de Pod Security [`admission/psa-restricted.yaml`](admission/psa-restricted.yaml) ;
- générateur [`pods-service.py`](pods-service.py), script [`essais-kyverno-service.sh`](essais-kyverno-service.sh) et mode `essais.sh kyverno-service` ;
- en mode `service` seulement, `essais-admission-vap.sh` et `cas.py` prennent le déployeur `system:admin` et la copie Zot d'`argoexec`.

Code de l'attesteur et du rattrapage inchangé. Réseau : `workflowpod.go` d'Argo v4.1.6, lu avant les prédictions ; rien d'autre.

**Avant le passage journalisé**, deux essais à blanc, hors journal, ont fixé le format de sortie : l'oracle (six pods égaux sur six, comme au passage), puis trois cas (`sources-service`, `rattrapage-dans-declencheurs`, `construire-psa`), dont les verdicts sont ceux du passage. Ils ont montré qu'une ligne d'avertissement d'obsolescence de la ClusterPolicy précède le JSON du CLI : le script la filtre.

| # | Verdict | Journal |
|---|---|---|
| PB1 | **Tenue.** Les six pods formés depuis `banc-v1` et la ConfigMap du banc égalent ceux de `captures-b`, noms compris, sur les champs listés. Témoin : avec la ConfigMap du service, qui ne diffère que par `resources`, les six pods diffèrent. La comparaison lit donc bien les `resources` de `wait` et `init` | [`kyverno-service-1.log`](resultats/kyverno-service-1.log) |
| PB2 | **Tenue.** `In` : le rattrapage placé dans `declencheurs` reçoit `zone-confiance: pass`, et rien de cette règle dans `declencheurs-argo`. `NotIn` : le contrôleur placé dans `kube-system` ne reçoit que `pods-isolation`, sans `limites-obligatoires`, `images-zot-par-digest` ni `jeton-compte-default`, qu'il reçoit dans `argo`. Le CLI applique donc aussi les `matchExpressions` des ValidatingPolicy | idem |
| PB3 | **Tenue.** Sur les sept pods, `pods-isolation`, `limites-obligatoires`, `images-zot-par-digest` et `jeton-compte-default` rendent `pass`. Aucune règle de zone ne rend de verdict : l'écart attendu est confirmé, le service tel qu'il est ne tient aucun des sept pods à une zone | idem |
| PB4 | **Tenue.** Avec les règles proposées : `zone-confiance: pass` pour le contrôleur, l'attesteur et le rattrapage ; `zone-build-argo: pass` pour les quatre étapes. Les autres verdicts ne changent pas | idem |
| PB5 | **Tenue.** Les seize témoins prédits sont refusés par la règle nommée, et par elle seule : l'attendu est l'ensemble exact des verdicts, et tout autre refus aurait compté comme écart. Deux témoins ajoutés avec le code, hors des prédictions (`exec-sa-token` avec une audience, ou de deux heures), sont refusés par `zone-build-argo` | idem |
| PB6 | **Tenue.** Les deux témoins (privilégié hors Kata, sans `seccompProfile`) sont refusés par l'intermédiaire. Les six pods prédits passent `restricted`. `construire` échoue ; parmi les motifs lus (message tronqué) : `allowPrivilegeEscalation`, capacités non retirées, `privileged`, `runAsNonRoot` et `runAsUser=0`. Il n'est admis en service que par l'exemption `kata`, lue, non mesurée | idem |
| PB7 | **Tenue.** Le mode kind de `cas.py` reste identique à celui de `c17490f4` (73 cas), et les règles du banc donnent 73 cas conformes sur 73. En mode `service`, avec `system:admin` et la copie Zot : 104 cas conformes sur 104. `md-integre` passe avec `system:admin`, qui vient de deux sources indépendantes : la substitution dans la règle et l'utilisateur du cas. Les quatre pods d'étape de la passe B sont admis par `argo-pods`, et refusés avec `argoexec` de quay.io | [`admission-natives-4.log`](resultats/admission-natives-4.log), [`kyverno-service-1.log`](resultats/kyverno-service-1.log) |

Le `diff` journalisé des manifestes ne contient que les six changements nommés et les commentaires d'en-tête. Celui de `zone-confiance` ne porte que sur la liste. Total : 51 cas conformes sur 51 au passage 1.

**Bilan de la passe B1**, à sec, au CLI, en création, sur des pods synthétiques contrôlés par l'oracle. Les manifestes de service des quatre espaces et les sept pods passent les politiques Kyverno du service à `e91e91eb`, en `Deny` comme en service, et les règles natives de service. Pod Security `restricted` les admet aussi, sauf `construire`, qui dépend de l'exemption `kata`. Il reste à poser au jalon 3, comme écarts attendus chez l'autre session :
- la liste de `zone-confiance`, élargie à `argo`, `attesteur` et `declencheurs-argo` ;
- la règle neuve `zone-build-argo` ;
- les images d'Argo, copiées dans Zot au même digest.

Aucune autre politique Kyverno ni Pod Security ne change. Restent en B2, en texte « lu, non jugé » : Cilium, Zot, OpenBao et `limites.tsv`.

**Ce qui reste hors de la mesure** :
- les pods réels d'Argo sous RKE2 : l'oracle ne couvre ni le zonage, ni le `podSpecPatch` du gabarit, ni les volumes `configMap` et `secret` ;
- la bibliothèque de Pod Security de RKE2 `v1.35.9` et son exemption `kata` ;
- les mutations de l'API server autres que les tolérances par défaut ;
- `UPDATE` et `CONNECT` ;
- le binaire de Kyverno corrigé en service ;
- les images de l'attesteur et du rattrapage, jugées sur la forme d'une référence Zot avec un digest factice.

Le constat lu sur `wait` reste à porter au modèle de menace du jalon 2 : il monte en écriture les entrées de `construire`, et monte le Secret `zot`.

**Additif du 04/12/2026 (10:29:36 UTC), après la relecture du conseiller.** Aucun verdict de PB1 à PB7 ne change. [Passage 2](resultats/kyverno-service-2.log) : 54 cas conformes sur 54, de 10:28:12 à 10:28:41 UTC.
- **Image de l'exécuteur, côté attesteur.** L'attesteur compare l'image d'`init` et de `wait` à sa configuration en référence complète (`evaluer.go`, l. 395 et 401). Il compare aussi le digest tiré par `wait` à celui de sa configuration (l. 489-491).
  - Avec les manifestes de service, sa configuration doit donc nommer la copie Zot ; sinon chaque pod serait refusé (`pod-conteneurs`). C'est un écart de plus pour le jalon 3.
  - La provenance n'inscrit que le digest (`builder.version.argoexec`), qui ne change pas.
  - `sample-app-pods.json` garde quay.io, comme le banc kind ; `cas.py` le passe à la copie Zot en mode `service`.
- **Pods formés face aux pods exportés de la passe A.** Le passage 2 les compare sur ce que porte la forme réduite de l'attesteur. Ce relevé n'est pas une prédiction.
  - Égaux : comptes, RuntimeClass, privilège, et images et montages de `main`.
  - Images d'`init` et `wait` : quay.io dans l'export, copie Zot ici, comme attendu.
  - Volumes : mêmes noms et mêmes cibles. L'export porte en plus les valeurs par défaut de l'API (`defaultMode: 420`) et réduit les sources du volume projeté. Aucune règle jugée ne lit ces champs.
  - **Montages de `wait`** : le pod formé porte ceux de `main` sous `/mainctrfs`, en écriture, ainsi que `tmp-dir-argo`, comme les pods réels de `captures-b`. Le pod exporté n'a que le jeton et `var-run-argo`.

  L'attesteur ne lit de `wait` que son nom, son image et son privilège (`evaluer.go`, l. 395) : aucun de ses verdicts n'en dépend. Mais l'additif de la passe A disait que repasser ces pods par l'attesteur « montrerait seulement qu'il ignore ces champs ». Cette phrase date d'avant la lecture d'`addOutputArtifactsVolumes` : elle reste vraie pour les verdicts, pas pour la forme. **Le jalon 1a a jugé `sample-app-v1` sur une forme de `wait` que le contrôleur ne produit pas.**
- **« Au même digest ».** La copie amont du service (`miroir`, dans `commun.sh` de la 08) copie par digest, de la source vers `<dépôt>@<digest>` dans Zot. Le digest est donc conservé par construction, que `28432d91…` et `a012a639…` désignent un index ou le manifeste d'une plateforme ; leur nature n'est pas relue. Les signatures restent à revérifier sur la copie au jalon 3 (ADR).
- **Formulation.** Seules les quatre règles de la 08c sont passées en `Deny` le 06/11 ; `pods-isolation` et les règles de zone l'ont toujours été. Le rejeu du 01/12 a joué l'étape « 08c (H5, Deny) », avec un résultat conforme (`rejeu-go-amont-1-reprise-2.log` de la 08, l. 1232-1233). La phrase de l'ADR qui disait l'inverse est corrigée.
- **Changements sans cas au CLI.**
  - S2 (étiquettes de Pod Security des espaces) et S6 (verbes du rôle du rattrapage) ne se jugent pas au CLI : lus, non jugés.
  - Trois témoins manquaient ; le passage 2 les ajoute. L'attesteur sans zone et le rattrapage sans zone sont refusés par `zone-confiance` proposée ; le rattrapage sans `resources` est refusé par `limites-obligatoires`.
- **Limites de l'oracle.**
  - Le `main` de `banc-v1` n'a ni montage en lecture seule ni `subPath`. La part de la recopie dans `wait` qui retire `readOnly` et garde `subPath` n'est donc pas confrontée à un pod réel.
  - Le témoin de l'oracle ne prouve la discrimination que sur `resources`.
- **Exemption `kata` : mesurée par le service, dans `builds`.** Le pod `preuve-t4-kata-privilegie` y est admis en dry-run serveur, avec « Pod Security : exempt runtimeClass » à l'audit (`rejeu-go-amont-1.log` de la 08, l. 3354, rejeu du 01/12). Elle n'est pas mesurée dans `builds-argo`. Mais `pod-security.yaml` de la 08b déclare l'exemption par RuntimeClass, sans espace.

**Écarts attendus chez l'autre session, à la fin de B1** :
- la liste de `zone-confiance` ;
- la règle neuve `zone-build-argo` ;
- les images d'Argo, copiées dans Zot ;
- la configuration de l'attesteur, qui doit nommer la copie Zot de l'exécuteur.

## Jalon 1c, passe B2 : Cilium, Zot, OpenBao et `limites.tsv`, lus et non jugés (04/12/2026, 11:24:16 UTC, à sec)

Rien n'est posé ni jugé, et le cluster n'est pas lu : aucun schéma de Cilium, aucun effet n'est vérifié. Sauf mention, tout est lu dans les fichiers du service à `e91e91eb`. Cette passe ne compte pas au seuil du 1c.

**`limites.tsv` : aucune ligne pour Argo.** L'ADR en prévoyait (l. 87) ; la lecture l'infirme.
- `durcissement.sh` de la 08c tourne sous `set -euo pipefail`. Son étape `h5_limites` relit chaque objet de la table par `kubectl get` (l. 473), avant de suspendre les CronJobs et de rien patcher. Un objet absent l'arrête là, sans rien changer.
- `rejeu.sh` de la 08 joue cette étape (« 08c (H5, limites) », l. 266), lui aussi sous `set -euo pipefail`, et ne pose pas Argo. Une ligne d'Argo arrêterait donc tout rejeu de zéro à cette étape, tant qu'Argo n'y est pas. `h5_sec` finirait aussi en KO, sur le dry-run du correctif (l. 400).
- Ces lignes ne servent pas. La table corrige des manifestes amont qu'on ne réécrit pas. Les manifestes de service d'Argo portent eux-mêmes leurs `resources`, et `executor.resources` couvre `init` et `wait` (passe B1).
- Les autres lecteurs de la table (`s6a.sh` de la 06, `piece5-pose.sh` et `piece5-scanner.sh` de la 07a) ne lisent que la ligne `revocation`.

C'est lu, pas exécuté.

**Requêtes de CPU ajoutées à `sc-confiance`.**
- 120 m en permanence : contrôleur 100 m (valeur amont), attesteur 20 m.
- Plus 10 m pendant chaque passage du rattrapage, 0 tant qu'il est suspendu.
- Les pods des Workflows vont sur `sc-build`.

Seul repère écrit : 1 875 m demandés sur 4 000 allouables, le 06/11/2026, avant les 270 m de la table (en-tête de `limites.tsv`, `durcissement-h5_sec.log` l. 24). Aucun relevé plus récent n'a été trouvé. Aucun total d'aujourd'hui n'est calculé : il est à relever au jalon 3.

**Cilium** : [`deploiement-service/reseau.yaml`](deploiement-service/reseau.yaml). Une CiliumNetworkPolicy par espace, à refus par défaut et à liste d'autorisations seulement (forme de `prefetch-sortie`). L'API y est désignée par `toEntities: [kube-apiserver]`, Zot et Forgejo par un /32 laissé en paramètre (`@STOCKAGE@`).
- `espaces-sans-politique` (08c) reste inchangée. Son en-tête garde hors de sa liste les espaces qui ont leurs propres politiques. `intercepteurs.yaml` dit pourquoi `declencheurs` n'y est pas entré : la liste lui ouvrirait tous les espaces de la plateforme. L'ADR la comptait parmi les objets modifiés (l. 75).
- Les politiques d'hôte `hote-confiance` et `hote-stockage` admettent déjà `cluster` en 6443, 5000 et 3000 : elles restent inchangées.
- **Correction de l'ADR (l. 89) : l'ipBlock désigne bien un nœud ici.** Le service règle `policyCIDRMatchMode: nodes` (`cilium/valeurs.yaml` de la 08). La NetworkPolicy `rattrapage` de `declencheurs` joint ainsi l'API, par l'adresse du nœud en 6443. Seule l'adresse de service de kind, dans `reseau.yaml` du banc, ne sert à rien.
  - Aucune des deux formes n'est un précédent mesuré pour un pod autorisé de `sc-build` vers l'API : `espaces-sans-politique` accorde aussi `cluster`, et le rattrapage tourne en zone de confiance.
  - Le pod de construction relève du jalon 2, les autres du jalon 3.
- **DNS.** Les politiques du service qui joignent OpenBao ou Zot par leur nom ont toutes la clause `kube-dns` : scan, horodatage, porte, rattrapage. La politique du contrôleur ne l'a pas : il ne joint que l'API, par la configuration interne au cluster (non mesuré).
- **`builds-argo` : point ouvert pour D5.** Les pods de `sample-app-v1` ne portent que `workflows.argoproj.io/workflow` et `completed` (`captures-b`) : aucune étiquette ne distingue une étape. La politique accorde donc à toutes les étapes l'union de ce que le modèle demande : API, DNS, Zot (`entrees`, `publier`) et Forgejo (`sources`).
  - `construire`, privilégié sous Kata, gagne ainsi Zot et Forgejo. En service, `construire-image` n'a aucun réseau (`construction-sans-sortie`), et D5 ne concède que l'API.
  - Sélectionner par étape demanderait des étiquettes par gabarit, donc un modèle révisé, que ni le jalon 1a ni la passe B1 ne couvrent. Il faudrait aussi contrôler que le créateur d'un Workflow ne peut pas en ajouter (`podMetadata`) : c'est le souci écrit dans `construction-sans-sortie.yaml`. Rien de cela n'est écrit.

**Zot** : [`deploiement-service/zot-acces.json`](deploiement-service/zot-acces.json). L'entrée `argo/**` est calquée sur `signes/**` (09) et `builds/vex/**` (07b) : lecture anonyme, création par digest seulement (`req.referenceType != "tag"`), ni `update` ni suppression.
- **Deux comptes.** `poc-argo` sert l'étape `publier` (D11, Secret `zot-argo`). L'ADR annonce un second compte sans le nommer (l. 74) : c'est celui de l'attesteur, qui écrit dans Zot les blobs et le manifeste de ses bundles (`clients.go` l. 314 et 339, option `-registre-auth`). **Nom proposé : `poc-argo-attesteur`.**
- **`poc-ecriture` n'y est pas listé.** Il perd donc l'écriture dans `argo/**`, comme dans `signes/**` et `builds/vex/**` : le motif le plus long remplace `**`. Cette règle est mesurée deux fois :
  - par la 07a : `poc-images` refusé dans `builds/scan/` (`g1_droits.log`, 01/12/2026) ;
  - par la 07b, sur un Zot 2.1.22 jetable à l'`accessControl` du dépôt : `poc-ecriture` refusé dans `builds/vex/sample-app` (`piece4-sec.log`, 23/11/2026).

  Aucun motif existant autre que `**` ne couvre `argo/`.
- **Comptes dans `stockage.sh` (08).** Ils s'ajoutent par un bloc par compte, sur le patron de `poc-vex` et `poc-lien` : seule la ligne htpasswd (bcrypt, coût 12) est lue, dans un dossier de secrets de la piste. Zot redémarre (ADR, l. 74).
- **Rétention.** Elle ne touche pas `argo/**` : sa règle `**` a `deleteReferrers` et `deleteUntagged` à faux (relu).
- **Réserve sur B1.** L'attesteur jugé en B1 n'a ni identifiant Zot monté ni `-registre-ca`, et garde `-registre-http`, une option du banc. Au jalon 3, son pod gagnera au moins un volume et une CA. Il n'est pas rejugé ici.

**OpenBao** : [`deploiement-service/openbao.md`](deploiement-service/openbao.md).
- **Objets neufs** : la clé `argo-provenance`, la politique et le rôle JWT `argo-attesteur`, sur le patron de Chains (`openbao.sh` l. 154 à 162). `auth/jwt/config` reste inchangé.
- **Objet existant modifié** : la NetworkPolicy `openbao` gagne une entrée `from` (espace `attesteur`, `app: attesteur`), de la forme des entrées `tsa` et `scan`.
- **Non tranché : l'identifiant Zot de l'attesteur.** Il serait soit un Secret monté, soit lu dans OpenBao, comme celui du job d'horodatage. Dans le second cas, la politique s'élargit.

**Corrections de l'ADR, datées** : l. 74 (le second compte), l. 75 (objets existants), l. 87 (`limites.tsv`), l. 89 (ipBlock), et D5 (point ouvert de `builds-argo`).

**Écarts attendus chez l'autre session, à la fin de B2** (jalon 3) :
- la liste de `zone-confiance` ;
- la règle neuve `zone-build-argo` ;
- les images d'Argo, copiées dans Zot ;
- la configuration de l'attesteur, qui doit nommer la copie Zot de l'exécuteur ;
- dans Zot : l'entrée `argo/**` de `zot.json` et deux comptes dans `stockage.sh`, puis un redémarrage ;
- une entrée de plus dans la NetworkPolicy `openbao` ;
- dans OpenBao : une clé, une politique et un rôle.

D'après la lecture, trois objets restent inchangés : `limites.tsv`, `espaces-sans-politique` et les politiques d'hôte de Cilium. Les quatre politiques Cilium sont neuves, dans des espaces neufs.

Reste la passe C : trier les lectures à l'échelle du cluster dans les scripts de l'autre session, dont la couverture de `h5_sec` (l. 404 à 451). Le seuil du 1c sera déclaré après.

**Additif du 04/12/2026 (11:28:25 UTC), après la relecture du conseiller.** La liste des écarts ne change pas.
- **`construire` gagne aussi le DNS.** La politique de `builds-argo` donne la clause `kube-dns` à toutes les étapes. `construire` gagne donc le DNS, Zot et Forgejo, et non Zot et Forgejo seulement, alors que D5 ne concède que l'API. Où `kube-dns` transmet les noms hors du cluster n'est pas lu : `valeurs-coredns.yaml` de la 08b ne porte aucune entrée `poc.test`. `reseau.yaml` et l'ADR sont corrigés ; le texte de B2 ci-dessus reste tel quel.
- **Les politiques de l'attesteur et du rattrapage sélectionnent maintenant tout leur espace** (`endpointSelector: {}`) ; elles sélectionnaient par étiquette `app`. Sous `policyEnforcementMode: default`, un autre pod de ces espaces, qu'aucune politique ne sélectionnerait, garderait toute sa sortie.
  - C'est la forme de scan, porte, horodatage et du banc.
  - La NetworkPolicy `rattrapage` de `declencheurs` sélectionne par étiquette parce que l'EventListener vit dans le même espace ; ce n'est pas le cas ici.
  - L'entrée `from` de la NetworkPolicy d'OpenBao garde son filtre `app: attesteur`.
- **Les 1 875 m ne sont pas une mesure datée.** Le chiffre est écrit en dur dans `durcissement.sh` (l. 425) et dans l'en-tête de `limites.tsv`. `h5_sec` l'imprime le 06/11/2026 (journal ouvert à 19:18:29 UTC), et le README de la 08c ne le cite pas. Son origine n'est pas retrouvée.
- **Les 100 m du contrôleur sont la valeur du banc**, et non la valeur amont : `deploiement/argo.yaml` les pose, écrit le 24/11/2026. Le Deployment de `namespace-install.yaml` (`acf23714…`) n'a pas de `resources`. Il a en revanche une sonde de vie, que le banc n'a pas reprise.
- **Aucune sonde du kubelet dans les trois manifestes de service** (contrôleur, attesteur, rattrapage) : l'entrée vide des quatre politiques ne laisse donc aucune exception à lire.
- **Précédents, plus exactement.**
  - DNS : scan, horodatage et porte joignent OpenBao ou Zot par leur nom ; le rattrapage de Tekton joint ainsi Forgejo.
  - Zot : la mesure de la 07a montre `builds/scan/**` qui remplace `builds/**`. Celle de la 07b montre `builds/vex/**` qui remplace à la fois `builds/**` et `**`, puisque `poc-ecriture` figure dans les deux. Pour `argo/**`, seul `**` est en concurrence : c'est la mesure de la 07b qui vaut.

## Jalon 1c de l'ADR 0008, passe C : lectures à l'échelle du cluster des scripts de l'autre session, lues (04/12/2026, 13:05:01 UTC, à sec)

Rien n'est posé ; aucun accès au cluster. Les scripts sont lus à `e91e91eb` par `git show`. La branche de service n'a touché ni la 08 ni la 08c depuis (relevé ce jour, jusqu'à `d4345a71`). L'arbre de cette branche-ci diffère sur la 08 (`fuites.sh`, `rejeu.sh`, `taches.yml`) : il n'est pas lu.

**Recherche** ([`passe-c.py`](passe-c.py), tri dans [`passe-c-tri.tsv`](passe-c-tri.tsv)) :
- fichiers `.sh`, `.jq` et `.py` de la 08 et de la 08c, hors `resultats/` et `essais/` : 59 ;
- trois familles de motifs :
  - API sur plusieurs espaces ou de portée cluster ;
  - nœud entier : `crictl`, `ctr`, `hubble observe`, `cilium-dbg`, `tcpdump` ;
  - journaux du cluster : audit de l'API, d'OpenBao et de Zot ; Loki ;
- 231 lignes ([`passe-c-3.log`](resultats/passe-c-3.log), lignes dans [`passe-c-lignes-3.tsv`](resultats/passe-c-lignes-3.tsv), adresses masquées). Le script contrôle que chaque ligne est classée une fois et une seule dans le tri : 0 écart.
- **Passages 1 et 2 : 220 lignes.** Il manquait le type `validatingadmissionpolicies`, qu'Argo pose pourtant ; la vérification de l'empreinte l'a fait ajouter. Il apporte 11 lignes, dont une seule ne vise pas une règle nommée : `politique.sh`, l. 445, qui imprime un décompte.
- **Les « 52 lignes » de l'ADR (24/11/2026) ne sont pas reproduites.** Le commit `cbdea488` ne porte pas leur motif. La recherche « 52 lignes trouvées » dans les transcriptions des autres sessions ne rend que des copies de la phrase de l'ADR. Cette recherche-ci les remplace.
- **Les YAML des deux briques n'ont aucun lecteur de l'API de Kubernetes.** `kubectl`, `/api/v1` et `/apis/` n'y paraissent que dans quatre commentaires et dans un chemin de la TSA. Les quatre Job et CronJob (`horodatage-cronjob`, `porte-job`, `rattrapage`, `horodatage-job`) n'en contiennent donc pas.

**Empreinte d'Argo.** Elle est lue dans les fichiers du banc, et chaque ligne est jugée contre elle :
- **dans ses espaces** : quatre espaces, quatre comptes de service, cinq `Role` et cinq `RoleBinding`. Aucun `ClusterRole`, aucun `ClusterRoleBinding` ;
- **portée cluster** :
  - huit CRD, absentes des manifestes du service : un commentaire d'`argo.yaml` les renvoie à `namespace-install.yaml` (`acf23714…`) ;
  - six `ValidatingAdmissionPolicy` et leurs six liaisons. Ce sont des règles natives, hors des `ValidatingPolicy` de Kyverno ;
- **règles de Kyverno** : `zone-confiance` élargie et `zone-build-argo`, toutes deux en `Deny` ;
- **réseau** : quatre `CiliumNetworkPolicy`, dont aucune ne cite de Secret ni de TLS ;
- **à l'exécution** :
  - le contrôleur et l'attesteur sur sc-confiance ;
  - les Jobs du rattrapage ;
  - les pods de Workflow sur sc-build, et leurs endpoints de Cilium ;
  - des lignes d'audit : dans l'API ; dans OpenBao (connexions et signatures de l'attesteur) ; dans Zot (comptes `poc-argo` et `poc-argo-attesteur`, sous `argo/**`).

B1 a jugé les sept pods admis par toutes les politiques Kyverno du service, règles proposées comprises (PB3, PB4). En marche normale, Argo ne devrait donc émettre aucun événement `PolicyViolation` ni `FailedCreate`.

**Tri des 231 lignes** :

| Classe | Lignes | Sens |
|---|---|---|
| `nomme` | 108 | objet nommé, ou filtre qui écarte les objets d'Argo |
| `info` | 51 | imprimé sans assertion : le journal change, pas le verdict |
| `faux` | 27 | commentaire, `echo`, `ls -A`, `pkill tcpdump`, `git add -A`, sortie d'une capture |
| `tenu` | 15 | assertion sur tout le cluster, qu'Argo atteint et tient d'après ses manifestes |
| `hors-empreinte` | 14 | type ou motif de nom qu'Argo ne crée pas |
| `fenetre` | 9 | décompte sur tout le cluster pendant un intervalle de temps |
| `adaptatif` | 7 | lu pour choisir une adresse libre |

Les lanceurs :
- 113 lignes dans des étapes de `rejeu.sh` ;
- 98 dans des étapes ponctuelles ;
- 14 dans des fonctions communes ;
- 6 dans des tâches de `mise` (`controles.sh`, `redemarrer.sh`).

**Ce qui en ressort** :
- **Aucune lecture ne casse à coup sûr.** Les 15 assertions de la classe `tenu` couvrent désormais les objets d'Argo, et ceux-ci les tiennent d'après les manifestes :
  - **limites de chaque conteneur des contrôleurs** (`h5_sec`, l. 404) : `workflow-controller` 500m/512Mi, attesteur 250m/128Mi, rattrapage 100m/64Mi ;
  - **règles de Kyverno en `Audit`** (`h5_sec`, l. 428 ; `h5_deny`, l. 512) : les deux règles d'Argo sont en `Deny`. Une règle d'Argo en `Audit` ferait échouer `h5_deny` rejoué en place. `h5_sec` échouerait d'ailleurs aujourd'hui sans Argo : c'est une étape à sec d'avant la bascule en `Deny`, que le rejeu ne joue pas ;
  - **listes exactes de comptes** : créateurs de pods dans `kube-system`, lecteurs des Secrets de tout le cluster, liaisons à `cluster-admin`. Les comptes d'Argo n'ont que des `Role` ;
  - **politiques de Cilium qui citent un Secret ou du TLS** : aucune des quatre d'Argo ;
  - **écritures `.att` dans Zot** (`essais-h5-figees.sh`) : un `.att` est un tag, que la condition de B2 refuse à `poc-argo-attesteur`.
- **Neuf décomptes de la classe `fenetre` peuvent bouger**, sans qu'un écart soit certain. Chacun attend 0, ou l'égalité avant et après, sur tout le cluster pendant un intervalle :
  - événements `FailedCreate` : `h2_releve`, passage de `kyverno-admission.sh` ;
  - événements `PolicyViolation` : `resolveurs_pod`, `scan_saut_suspendre`, `scan_saut_reprendre` ;
  - pods en cours sur sc-build avant le redémarrage de son agent : `kata.sh`, l. 209, étape `installer` du rejeu, sautée si le fichier de containerd est inchangé ;
  - conteneurs durables de sc-confiance (constat seulement) ;
  - redémarrages de tous les conteneurs, et capture de tout `enp1s0` (H6).

  Une action d'Argo pendant l'intervalle y compterait : un refus, un pod en cours, un redémarrage.
- **Comportement, hors des lectures : les suspensions avant redémarrage ignorent Argo.** Les trois suspensions faites avant un redémarrage ne visent que le rattrapage de Tekton et les PipelineRun de `builds` :
  - `kata.sh`, l. 201 ;
  - `durcissement.sh`, l. 151 ;
  - `j7.sh` de la 19b, l. 204, hors du tri.

  Un Workflow d'Argo en cours, ou lancé par son rattrapage, traverserait donc ces redémarrages : kube-apiserver (`h1_api`, dans le rejeu), Cilium (`h5_cilium`, H6), l'agent de sc-build.
- **Ces lectures ne voient Argo que sur un cluster où il est posé**, donc en place après le jalon 3. Un rejeu de zéro efface Argo avant elles (ADR, « Rejeu de zéro »).

**Limites** :
- **Seuls les scripts de la 08 et de la 08c sont triés.** `rejeu.sh` lance aussi, sur le même cluster, les lecteurs des briques 01, 05, 06, 07a, 07b, 07d, 09, 19, 19b et 20, et le CIS de la 08b : ils ne sont pas triés.
- **Un motif ne prouve pas l'exhaustivité.** La lecture qui manquait aux passages 1 et 2 l'a montré. Restent hors du motif :
  - une liste par `--raw` sur un autre chemin que `pods`, `namespaces` ou `nodes` ;
  - une lecture faite par un autre programme que `kubectl`.
- **Rien n'est exécuté.** « `tenu` » vaut pour les manifestes du banc à ce jour.

**Seuil du jalon 1c** (« objets jugés au CLI ; liste des écarts attendus chez l'autre session ») : **atteint à sec, avec réserves**, pour l'évaluation seulement (D1 = (a)).
- **Jugés au CLI** : les règles natives (passe A), et les manifestes face à Kyverno et à Pod Security (passe B1).
- **Lus, non jugés** : les politiques de Cilium, Zot et OpenBao (passe B2), et le tri de cette passe.
- **Liste des écarts** : dans l'ADR, au paragraphe du jalon 1c, complétée par cette passe.

**Additif du 04/12/2026 (13:10:40 UTC), après la relecture du conseiller.** Le seuil et les neuf décomptes de la classe `fenetre` ne changent pas. Une fenêtre permanente s'y ajoute, hors des scripts.
- **Passage 4 : relevés de flux de Cilium.** Le motif F2 ne prenait de `cilium-dbg` que cinq sous-commandes (`endpoint`, `policy`, `bpf`, `identity`, `service`), et non `cilium-dbg` entier comme le dit la section. `monitor`, `metrics` et `status` sont ajoutés. Cela donne 21 lignes de plus, soit 252 en tout, dans 28 des 59 fichiers cherchés ([`passe-c-4.log`](resultats/passe-c-4.log), [`passe-c-lignes-4.tsv`](resultats/passe-c-lignes-4.tsv) ; couverture : 0 écart). Aucune de ces lignes n'est une assertion sur les flux de tout le cluster :
  - **verdicts et refus des trois agents** (`h3_releve`, `flux`, étapes ponctuelles) : résumés et imprimés. Les flux d'Argo y apparaîtraient ;
  - **compteurs de refus par nœud** (`refus_agent`, H6) : imprimés ;
  - **les autres lignes** lisent l'état, Hubble ou le chiffrement d'agents nommés. C'est le cas de `redemarrer.sh` (tâche de `mise`), qui attend l'état OK.

  `h4_bloque`, étape du rejeu, est lu en entier (l. 340-355). Il ne fait aucune lecture de tout le cluster en propre : il rejoue le test 6 de `preuves.sh`, déjà trié.
- **Une alerte compte les refus de tout le cluster, sans lanceur.** `KyvernoRefusAnormaux` (`alertes.yml` de la 19, A5) se déclenche au-delà de cinq refus d'admission de Kyverno en cinq minutes, tous espaces confondus.
  - Les refus des règles Kyverno d'Argo (`zone-build-argo`, `zone-confiance` élargie) y comptent. Ceux de ses six règles natives n'y comptent pas, puisqu'elles ne passent pas par Kyverno.
  - Des témoins négatifs de ces règles, joués dans le service au jalon 3, la déclencheraient donc au-delà de ce seuil.
  - Des 18 alertes de ce fichier, lues par leur expression seulement, c'est la seule qui compte des refus ou des événements de tout le cluster. `EvenementsMuets` guette l'absence d'événements, qu'Argo ne peut que contredire. `DisqueStockagePlein` suit le disque de sc-stockage, que `argo/**` remplirait aussi.
  - La 19 reste hors du tri : cette lecture s'y ajoute sans le compléter.
- **`sortie-builds.sh`, `construction.sh` et `selecteurs.jq` ne lisent pas à l'échelle du cluster**, contrairement à ce que prévoyait la préparation de cette passe.
  - Les deux scripts ne lisent les politiques que dans `builds` (`sortie-builds.sh`, l. 78 ; `construction.sh`, l. 318 et 326). `selecteurs.jq` évalue seulement ce qu'on lui donne.
  - Conséquence pour D5 : leurs invariants d'union s'arrêtent à `builds`. Aucun ne verrait que la politique de `builds-argo` ouvre le DNS, Zot et Forgejo à `construire`.
- **Fichiers sans occurrence (31 sur 59)** :
  - lu en entier : `selecteurs.jq` ;
  - lu pour ses appels à l'API : `sortie-builds.sh` (lectures de politiques, étape `rejeu`) ;
  - cherchés (`kubectl`, `ssh`, `curl`), sans lecture du cluster trouvée : `sante-reseau.sh`, `sante-veille.sh` et `fuites.sh` ;
  - les autres ne sont pas ouverts : le motif seul les écarte.
- **Comptes d'Argo.** Les cinq `Role` sont dans `builds-argo` (quatre) et dans `argo` (un), aucun dans `kube-system` ni dans `builds`. Les cinq `RoleBinding` les lient aux comptes d'Argo. Six rangées du tri de la classe `tenu` (neuf lignes) reposent sur ce point.
- **PB3 et PB4.** Leurs verdicts sont dans la table des verdicts de B1 (« Tenue », [`kyverno-service-1.log`](resultats/kyverno-service-1.log)), et non dans les lignes de prédiction.
- **Chiffres de l'ADR.** « 231 lignes dans 59 scripts » y devient « 252 lignes dans 28 des 59 scripts cherchés ».

## Jalon 2 de l'ADR 0008 : essai Kata sans Argo, prédictions (écrites le 04/12/2026 à 13:55:37 UTC, avant le code et avant tout contact avec le cluster)

Accord du propriétaire : « Oui, jalon 2 » (04/12/2026), sur la question « Lancer le jalon 2 (essai Kata) ? ». Seuil de l'ADR (l. 140) :
- `wait` lit le volume projeté après la sortie d'`init`, **10 fois sur 10** ;
- l'`emptyDir` partagé est conservé ;
- le message de fin de `main` privilégié est rendu ;
- T1c est mesuré.

Retour arrière : suppression de l'espace, sans aucune écriture dans Zot.

**Ce qui est déjà connu, et d'où vient le risque.**
- Le constat de l'ADR 0001 (l. 142) dit que, sous Kata 4.3.1 (runtime-rs), la copie d'une ConfigMap disparaît dès qu'un conteneur qui la monte se termine.
- `construction.sh constat_cm` le mesure sur deux conteneurs ordinaires. Constat reproduit du 30/10 au 02/11. Il ne l'est plus depuis le 03/11, ni au rejeu RKE2 du 01/12 (`construction-constat_cm.log`, 15:32:38Z) : la CA reste lisible après la sortie du premier conteneur. Cause inconnue.
- Le cas d'Argo n'a jamais été mesuré : c'est un **conteneur d'init** qui monte le **volume projeté** (jeton, `ca.crt`, `namespace`) et se termine. `wait` monte le même volume et s'en sert après la sortie de `main`. `main` ne le monte pas. Il exécute un binaire qu'`init` a déposé dans l'`emptyDir` `var-run-argo` (`captures-b`, pod `banc-b-construire`).

**Où et avec quoi.**
- **Le cluster en service**, au moment choisi par le propriétaire (question posée avant tout contact). L'accès passe par le kubeconfig d'administration qu'exporte `commun.sh` de la 08.
- **Un espace neuf, `essai-kata-argo`**, avec :
  - un compte `essai` sans droit ;
  - une `CiliumNetworkPolicy` qui refuse tout, dans les deux sens (`enableDefaultDeny`, `ingress` et `egress` vides) : les pods n'ont besoin d'aucun réseau.
- **Une seule image**, busybox de Zot par digest : `amont/rancher/mirrored-library-busybox@sha256:ad9fa4d0…`, tirée par un pod du rejeu du 01/12. Aucune écriture dans Zot.

**Les pods sont générés depuis `captures-b`** par un script, `jalon2-pods.py`. Le pod `banc-b-construire` est gardé, sauf neuf changements nommés et contrôlés par le script :
1. espace et nom ;
2. image busybox de Zot à la place d'`argoexec` et de l'image de l'étape ;
3. commandes remplacées par les sondes décrites ci-dessous ;
4. `runtimeClassName: kata` ;
5. `main` privilégié, en root ;
6. limites et requêtes sur les trois conteneurs ;
7. volume `travail` (PVC) retiré, avec ses montages ;
8. compte `essai` au lieu de `build` ;
9. `restartPolicy: Never`, et rien de ce que pose le contrôleur après la création.

Restent tels quels :
- le volume projeté (`expirationSeconds: 3600`, `ca.crt`, `namespace`, `defaultMode: 292`) ;
- les deux `emptyDir` ;
- les montages d'`init` et de `wait` ;
- le `securityContext` du pod, et ceux d'`init` et de `wait`.

**Sondes**, dans chaque pod. Les journaux ne portent que des booléens, des tailles et des noms : ni le jeton, ni son empreinte complète.
- **`init`** :
  - copie `/bin/busybox` dans `/var/run/argo/outil` ;
  - écrit dans `/var/run/argo` l'empreinte sha256 du jeton et celle de l'outil ;
  - se termine.
- **`main`** (privilégié) :
  - exécute `/var/run/argo/outil` ;
  - vérifie que le jeton n'est pas dans son système de fichiers (témoin négatif : il ne le monte pas) ;
  - relève le noyau de l'invité et le type de système de fichiers de `/var/run/argo` ;
  - écrit un message de fin fixe, pose un marqueur, puis sort.
- **`wait`** : contrôle à deux instants, à son démarrage puis 5 s après le marqueur de `main` :
  - jeton présent, non vide, d'empreinte égale à celle d'`init` ;
  - `ca.crt` présent ;
  - `namespace` égal à `essai-kata-argo` ;
  - outil présent et égal ;
  - type de système de fichiers du volume projeté.

  `wait` sort en 0 si tout tient aux deux instants, et en 1 sinon.
- **Règle fixée d'avance : « présent mais changé » compte comme un échec.** Le kubelet ne renouvelle un jeton de 3 600 s qu'après environ 80 % de sa durée, et un pod d'essai vit moins d'une minute.

**Ordre.**
- **`prealables`** (lecture seule) :
  - identité ;
  - nœud sc-build : état et version du runtime ;
  - RuntimeClass `kata`, comparée au dépôt ;
  - noms et modes des règles Kyverno ;
  - espace absent ;
  - image busybox parmi celles du nœud ;
  - pods en cours sur sc-build.
- **`cli`** (hors ligne) : les onze pods jugés par les règles Kyverno du service, comme en B1 (`admission.yaml` de la 08 et `durcissement.yaml` de la 08c en `Deny`, à `e91e91eb`).
- **`poser`** : espace, compte et politique. La politique doit être `Valid` pour Cilium. Puis **un seul** essai à blanc côté serveur (le pod 1), seulement si le CLI l'admet. Un refus, même à blanc, émet un événement `PolicyViolation` (`politique.sh`, l. 479) et compterait sans doute pour `KyvernoRefusAnormaux` (non vérifié).
- **`essai`** : dix pods neufs, l'un après l'autre.
- **`t1c`** : le onzième, à part.
- **`retrait`** : l'espace est supprimé, puis son absence est vérifiée.

Chaque étape écrit son journal numéroté dans `resultats/` ; aucun n'est réécrit.

**Prédictions** (confiance entre parenthèses) :

| # | Prédiction | Confiance |
|---|---|---|
| PJ2-1 | Préalables : sc-build `Ready` ; RuntimeClass `kata` égale au dépôt (handler `kata`, surcoût 320Mi/250m, zone build) ; espace absent ; aucun objet d'Argo | haute |
| PJ2-2 | Image busybox parmi les images de sc-build (`status.images` n'en liste que 50) | moyenne |
| PJ2-3 | CLI : les onze pods admis par toutes les règles Kyverno du service. `pods-isolation` admet `main` privilégié parce que la RuntimeClass est `kata` ; les quatre règles de la 08c passent ; les règles de zone ne rendent aucun verdict (espace hors de leurs listes) | haute |
| PJ2-4 | Pose : politique `Valid` ; essai à blanc du pod 1 admis. Pod Security l'admet par l'exemption `runtimeClasses: [kata]`, qui vaut pour tout le cluster (`config/admission.yaml` de la 08c) | haute ; `Valid` avec deux listes vides : moyenne |
| PJ2-5 | **Seuil : 10 pods sur 10 réussis.** Dans chacun, `wait` voit aux deux instants le jeton présent et égal, `ca.crt`, `namespace` et l'outil égal. Le message de fin de `main` est rendu tel quel dans le statut. Le témoin négatif tient (jeton absent de `main`) | moyenne : l'ancrage est le non-reproduit du 01/12, mais cette forme (conteneur d'init, volume projeté) n'a jamais été mesurée |
| PJ2-6 | Noyau de l'invité identique dans les dix pods ; volume projeté et `emptyDir` vus par `wait` sur un système de fichiers de l'invité, relevé sans prédire lequel | — (relevé) |
| PJ2-7 | **T1c** (onzième pod) : `main` privilégié tente de monter le partage virtio-fs de l'invité (étiquette `kataShared`) et d'y trouver le jeton. Prédit : montage possible, jeton non trouvé. Selon ma lecture, non vérifiée, Kata copie les volumes projetés dans l'invité hors de ce partage. Le résultat est mesuré, sans effet sur le verdict si T1b tient | basse |
| PJ2-8 | Retrait : espace absent ; aucun objet restant ; aucune écriture dans Zot | haute |
| PJ2-9 | Effets sur l'autre session : aucun refus, donc aucun événement `PolicyViolation` ni `FailedCreate`, et `KyvernoRefusAnormaux` reste muette. Pendant l'essai, `kata.sh`, l. 209, s'arrêterait si l'autre session redémarrait l'agent de sc-build | haute |

**Arrêt (ADR).** Si le jeton manque ou change dans un seul des dix pods, le jalon 2 est en échec sur le volume projeté. Un seul essai de plus est alors prévu : le mode sans `init` d'Argo, sur un nouvel accord.

**Ce que l'essai ne prouve pas.**
- Ni Argo lui-même, ni `argoexec` : les sondes imitent sa forme, pas son code.
- Ni la durée d'une vraie construction.
- Ni le renouvellement du jeton au-delà de 48 minutes.
- Ni l'effet d'un PVC, retiré ici.

**Additif du 04/12/2026 (14:19:58 UTC) : série 1 non tenue, règle de la série 2 fixée avant tout nouveau pod** (relue par le conseiller).
- **Série 1** ([`jalon2-essai-1.log`](resultats/jalon2-essai-1.log)) : **PJ2-5 n'est pas tenue, 7 pods sur 10.**
  - `j2-02` : `init` tué par manque de mémoire (`OOMKilled`, code 137), à la limite de 32Mi choisie par ce jalon.
  - `j2-06` : `wait` tué de même pendant le calcul de l'empreinte du second instant. Le jeton y était présent.
  - `j2-10` : `wait` n'a pas démarré (`StartError`, code 128). L'agent Kata a répondu « Broken pipe (os error 32) » à la création du conteneur, juste après la sortie d'`init` ([extrait masqué](resultats/jalon2-essai-1-j2-10.txt)). Cause non établie.
  - Partout où `wait` a tourné, le jeton était présent et égal : 8 fois au démarrage, 7 fois au second instant (le huitième a été tué pendant l'empreinte).
  - Relevés : volume projeté et `emptyDir` sur virtio-fs ; noyau de l'invité 6.18.56 dans les neuf pods où `main` a tourné.
- **Corrections du script, avant la série 2.**
  - La politique Cilium à deux listes vides est refusée par Cilium (`poser-1`) : une règle vide dans chaque sens la remplace (`poser-2`, `Valid`).
  - Les résultats de chaque passage vont dans un dossier propre, pour ne plus écraser ceux de la série précédente.
  - Pour chaque conteneur en échec, le motif et un extrait masqué sont journalisés.
- **Instrumentation ajoutée aux sondes**, en nombres seulement :
  - dans chaque conteneur, à la fin de sa sonde : `memory.max`, `memory.peak` et le compte `oom_kill` de son cgroup, s'ils sont lisibles ;
  - dans `main`, après le marqueur, donc sans toucher à la séquence mesurée : `MemTotal` de l'invité, nombre de lignes OOM du `dmesg` de l'invité, et noms des processus qu'il a tués.
- **Série témoin** (étape `temoin`, pods `j2t-01` à `j2t-10`) : mêmes sondes instrumentées, aux limites de la série 1 (32Mi pour `init` et `wait`). Elle ne compte pas pour le seuil, elle établit la cause :
  - un OOM ou un `StartError` qui revient avec une ligne OOM dans l'invité établit la cause mémoire ;
  - un `StartError` qui revient sans ligne OOM écarte la mémoire. C'est alors le cas de la clause d'arrêt : l'espace est retiré, puis la question va au propriétaire.
- **Série du seuil** (étape `essai`, pods `j2-01` à `j2-10`, deuxième passage) : seules les limites d'`init` et de `wait` changent. Elles deviennent celles de l'exécuteur en B1, prises dans `executor.resources` de [`deploiement-service/argo.yaml`](deploiement-service/argo.yaml) : requêtes 10m et 64Mi, limites 500m et 256Mi. `main` reste à 200m et 64Mi.
  - Le CLI hors ligne est rejoué sur les pods régénérés avant tout passage.
  - **Le seuil exige 10 sur 10.** Un `StartError` compte comme un échec. S'il survient, la série s'arrête là, et la question va au propriétaire.
  - Même à 10 sur 10, si la cause de `j2-10` reste inexpliquée, le seuil sera déclaré **avec cette réserve nommée** : un événement d'environ 1 sur 10 peut ne pas se montrer en dix passages.
- **Ce que la sonde ne représente pas.** Le vrai `init` copie `argoexec` (image de 70 Mo compressés), et non busybox. La sonde a pourtant été tuée à 32Mi en copiant busybox. Avec 256Mi, la mémoire d'un vrai `init` sous Kata n'est pas mesurée : c'est un écart à porter au jalon 3, où l'on verra le vrai `argoexec`.

## Jalon 2 de l'ADR 0008 : résultats (04/12/2026, 14:34:25 UTC)

Joué sur le cluster en service le 04/12/2026, de 14:07:45Z (préalables) à 14:33:10Z (retrait), avec le kubeconfig d'administration de la 08 (`system:admin`), sur accord du propriétaire (« Maintenant »). Le moment a été choisi pendant que la session de service travaillait sur la brique 17, dont l'étape J11 se fait hors de sc-build. Rien n'est resté : l'espace est retiré, et sc-build n'a plus aucun pod en cours hors DaemonSet. Rien n'a été écrit dans Zot ; l'image busybox y a seulement été tirée.

| # | Verdict | Journal |
|---|---|---|
| PJ2-1 | **Tenue.** sc-build `Ready` (containerd 2.2.7-k3s1, noyau de l'hôte 6.12.113, Debian 13) ; RuntimeClass `kata` égale au dépôt ; espace et espaces d'Argo absents ; aucun pod en cours sur sc-build. Les neuf règles Kyverno du service sont en `Deny` | [`jalon2-prealables-1.log`](resultats/jalon2-prealables-1.log) |
| PJ2-2 | **Tenue.** Image busybox parmi celles de sc-build (deux noms) | idem |
| PJ2-3 | **Tenue, à une nuance près.** Les 11 pods, puis les 21 régénérés, sont admis hors ligne : `pods-isolation` passe grâce à `kata`, les trois autres règles de la 08c passent. `espace-default-interdit` ne rend aucun verdict, alors que la prédiction le comptait parmi les règles qui passent | [`jalon2-cli-1.log`](resultats/jalon2-cli-1.log), [`-2`](resultats/jalon2-cli-2.log) |
| PJ2-4 | **Non tenue à la première pose, puis tenue.** Cilium refuse la politique à deux listes vides (« rule must have at least one of Ingress, IngressDeny, Egress, EgressDeny »). Aucun pod n'a été créé, et l'espace a été retiré. Corrigée par une règle vide dans chaque sens, la politique est `Valid`, et l'essai à blanc du pod 1 est admis par le serveur | [`poser-1`](resultats/jalon2-poser-1.log), [`retrait-1`](resultats/jalon2-retrait-1.log), [`poser-2`](resultats/jalon2-poser-2.log) |
| PJ2-5 | **Non tenue en série 1 (7 sur 10), tenue aux limites de l'exécuteur de B1 (10 sur 10, puis 10 sur 10 en confirmation).** Détail ci-dessous | [`essai-1`](resultats/jalon2-essai-1.log), [`temoin-1`](resultats/jalon2-temoin-1.log), [`essai-2`](resultats/jalon2-essai-2.log) et son [recompte](resultats/jalon2-essai-2-recompte.log), [`essai-3`](resultats/jalon2-essai-3.log) |
| PJ2-6 | **Relevé.** Noyau de l'invité 6.18.56 dans tous les pods où `main` a tourné. Le volume projeté et l'`emptyDir` sont servis par virtio-fs | idem |
| PJ2-7 | **Tenue (confiance basse).** `main` privilégié monte le partage virtio-fs de l'invité (`kataShared`) et n'y trouve aucun fichier nommé `token`. Seule cette recherche par nom a été faite dans le partage ; aucun autre chemin de l'invité n'a été essayé | [`jalon2-t1c-1.log`](resultats/jalon2-t1c-1.log) |
| PJ2-8 | **Tenue.** Espace absent après le retrait ; aucune écriture dans Zot | [`jalon2-retrait-2.log`](resultats/jalon2-retrait-2.log) |
| PJ2-9 | **Tenue pour l'espace d'essai.** Aucun refus, ni `PolicyViolation` ni `FailedCreate`. Un seul événement d'échec : le `StartError` de `j2-10` en série 1. Les lectures et l'alerte de l'autre session n'ont pas été relues. Entre 14:09 et 14:33 UTC, une quarantaine de pods et leurs événements ordinaires (`Scheduled`, `Pulled`, `Created`, `Started`) sont entrés dans les fenêtres de ses contrôles, s'ils ont tourné à ce moment | relevé de la séance |

**Le volume projeté n'a jamais disparu.** `wait` a tourné dans 35 pods, toutes séries confondues.
- Au démarrage de `wait`, après la sortie d'`init`, le jeton était présent et égal dans les 35.
- Après la sortie de `main`, il était présent dans les 35, et égal dans 34. Le 35e a été tué pendant le calcul de l'empreinte (série 1, `j2-06`).

Le constat de l'ADR 0001 (une ConfigMap qui disparaît à la sortie d'un conteneur) ne se reproduit donc pas sous la forme d'Argo : conteneur d'init, volume projeté, Kata runtime-rs, virtio-fs.

**Ce qui a fait échouer la série 1 : la mémoire de toute la VM, et non le volume.**
- **La taille de la VM suit les limites des conteneurs.** L'invité a 37 300 kB de mémoire quand `init` et `wait` sont limités à 32Mi, et 262 004 kB à 256Mi.
- **À 32Mi, la VM manque de mémoire.** Les cgroups des conteneurs culminent vers 3 Mo, mais la VM entière tombe à court : manques de mémoire du noyau de l'invité, lignes OOM dans son `dmesg`, processus `sh` tués. La série témoin y perd ses dix pods.
- **Aux limites de B1, aucune ligne OOM** dans les 20 pods.

**Seuil du jalon 2** (ADR, l. 140) : **atteint sur le cluster en service, avec réserves**, pour l'évaluation seulement (D1 = (a)). Il demandait que `wait` lise le volume projeté après la sortie d'`init` dix fois sur dix, que l'`emptyDir` partagé soit conservé, que le message de fin de `main` privilégié soit rendu, et que T1c soit mesuré.
- Lecture du volume après `init` : 10 sur 10 dans la série du seuil, puis 10 sur 10 en confirmation, avec le décompte du script corrigé.
- `emptyDir` conservé : `main` exécute le binaire déposé par `init`, et `wait` le retrouve égal aux deux instants.
- Message de fin de `main` privilégié : rendu tel quel dans le statut.
- T1c : mesuré.

**Réserves** :
1. **`j2-10` reste inexpliqué.** Un `StartError` de l'agent Kata (« Broken pipe ») est survenu à la création de `wait`, dans une VM d'environ 36 Mo. La mémoire en est la cause probable : la série témoin à 32Mi a montré des manques de mémoire de toute la VM. Mais la série témoin n'a reproduit aucun `StartError`, et la cause n'est pas établie. 20 passages propres n'excluent pas un événement rare.
2. **La mémoire d'un vrai `init` sous Kata n'est pas mesurée.** La sonde copie busybox, et non `argoexec` (image de 70 Mo compressés). Écart pour le jalon 3 : les limites de l'exécuteur doivent donner à la VM assez de mémoire. Une limite trop basse ne casse pas le volume, elle casse la VM.
3. **Les sondes imitent la forme d'Argo, pas son code.** Pas de PVC, pas de renouvellement du jeton, pas de construction réelle.
4. **Défauts du banc, corrigés et consignés** :
   - la politique Cilium à listes vides ;
   - la copie nommée `outil` (busybox, binaire multi-appel, lit son nom d'appel) ;
   - le décompte de la série du seuil, faux à cause d'une variable non locale, recompté pod par pod sur les fichiers sauvegardés.

**Effets sur l'autre session** : aucun objet restant, aucun refus, aucune écriture dans Zot. Aucune de ses étapes n'a été vue redémarrer l'agent de sc-build pendant l'essai.

**Additif du 04/12/2026 (14:39:24 UTC) : pod de diagnostic `j2-diag`, prédictions avant passage** (après la relecture des résultats par le conseiller).
- **Deux points des résultats sont trop forts.**
  - T1c n'a pas de témoin positif : la sonde n'a jamais montré qu'elle trouvait un fichier connu dans le partage, alors que `wait` lit le jeton sur virtio-fs. Le motif donné pour PJ2-7 est d'ailleurs contredit par `fs-jeton=virtiofs`.
  - « Les limites de l'exécuteur dimensionnent la VM » n'est pas montré : `init` et `wait` ont changé ensemble, et `main` est resté à 64Mi.
- **Un seul pod, `j2-diag`, dans le même espace reposé** (`prealables`, `cli`, `poser`, `diag`, `retrait`).
  - Les limites sont distinctes : `init` 96Mi, `wait` 160Mi, `main` 320Mi. Chaque sonde relève `MemTotal` à son moment : `init` avant la création de `wait` et de `main`.
  - Dans le partage virtio-fs, `main` compte tous les fichiers. Il y cherche ceux de l'`emptyDir` (`jeton.sha`, `outil.sha`, à comparer aux originaux), puis le jeton par son contenu, parmi les fichiers de moins de 64 Ko.
  - Le banc sur l'hôte, où le montage devient le dossier jetable, retrouve les deux témoins et le jeton ([`jalon2-sondes-hote-3.log`](resultats/jalon2-sondes-hote-3.log)).
- **Prédictions** :
  - PD-1 (moyenne) : les deux fichiers de l'`emptyDir` sont retrouvés dans le partage, égaux.
  - PD-2 (basse) : si PD-1 tient, le jeton y est trouvé par son contenu. Sinon, T1c reste non concluant.
  - PD-3 : la taille de la VM est relevée, sans hypothèse retenue. Les deux points connus (36,4 Mio et 255,9 Mio de `MemTotal`) ne collent ni à la somme des limites, ni à la plus grande.

**Additif du 04/12/2026 (14:41:10 UTC) : pod de diagnostic joué, résultats corrigés.** Le seuil ne change pas. Passage : [`prealables-2`](resultats/jalon2-prealables-2.log), [`cli-3`](resultats/jalon2-cli-3.log), [`poser-3`](resultats/jalon2-poser-3.log), [`diag-1`](resultats/jalon2-diag-1.log), [`retrait-3`](resultats/jalon2-retrait-3.log) (14:39:46Z à 14:40:30Z). L'espace est retiré, et sc-build n'a plus aucun pod en cours hors DaemonSet.

- **T1c, corrigé.** Le « Tenue » de PJ2-7 était trop fort : le premier pod n'avait pas de témoin positif, et le motif donné est contredit par `fs-jeton=virtiofs`. Le pod de diagnostic donne :
  - `main` privilégié monte le partage `kataShared` et y voit trois fichiers ;
  - les deux témoins de l'`emptyDir` (`jeton.sha`, `outil.sha`) y sont, égaux aux originaux ;
  - aucun fichier n'y a le contenu du jeton.

  **PD-1 tenue, PD-2 non tenue.** Par ce partage, `main` privilégié atteint l'`emptyDir`, qu'il monte déjà, mais pas le volume projeté. Aucun autre chemin de l'invité n'a été essayé. T1c reste mesuré, sans effet sur le verdict si T1b tient.
- **Taille de la VM (PD-3), corrigée.** `MemTotal` vaut 423 796 kB aux limites 96/160/320Mi. La même valeur est vue dès `init`, avant la création de `wait` et de `main`. Les trois points mesurés :

  | Limites `init` / `wait` / `main` | `wait` + `main` | `MemTotal` de l'invité | Écart |
  |---|---|---|---|
  | 32 / 32 / 64 Mi | 96 Mio | 37 300 kB (36,4 Mio) | 59,6 Mio |
  | 256 / 256 / 64 Mi | 320 Mio | 262 004 kB (255,9 Mio) | 64,1 Mio |
  | 96 / 160 / 320 Mi | 480 Mio | 423 796 kB (413,9 Mio) | 66,1 Mio |

  Une seule hypothèse colle aux trois points : la VM reçoit la somme des limites des conteneurs ordinaires (`wait` et `main`), sans celle d'`init`. Il en manque ensuite 60 à 66 Mio dans `MemTotal`. Ni la somme des trois limites, ni la plus grande ne collent. Trois points ne prouvent pas une règle : elle est compatible, non établie. Elle remplace la phrase « les limites de l'exécuteur doivent dimensionner la VM ».

  **Écart pour le jalon 3** : sous Kata, la mémoire d'une étape d'Argo vient des limites de `wait` (l'exécuteur) et de `main` (l'étape). `init`, qui copie `argoexec`, tourne dans cette VM sans que sa limite compte. Une étape à petite limite, avec un exécuteur à petite limite, donne une VM trop petite.
- **Décompte des lectures, précisé.** Une lecture de `wait` a été obtenue dans 36 pods, pod de diagnostic compris. Le jeton y était présent et égal au démarrage de `wait` dans les 36. Après la sortie de `main`, il était présent dans les 36, et égal dans 35.

  Dans la série témoin, `wait` a démarré dans neuf pods : `j2t-02` n'est jamais allé au-delà d'`init`. Il n'a imprimé que dans six : les trois sortis en 137 (`j2t-03`, `j2t-05`, `j2t-10`) sont morts avant leur première ligne.
- **Le 0 sur 10 de la série témoin n'est pas le taux de base à 32Mi.** Ses sondes, instrumentées, sont plus lourdes que celles de la série 1, qui a donné 7 sur 10 aux mêmes limites.
- **L'autre session n'a pas été relue.** La phrase « aucune de ses étapes n'a été vue redémarrer l'agent de sc-build » est retirée.
- **Invité mesuré.**
  - Kata 4.3.1, runtime-rs. Ce runtime se lit dans la trace de `j2-10` (`virt_container`, `runtimes::manager`). La version vient de l'ADR 0001 et de la brique 17.
  - Noyau `vmlinux-6.18.56-208` de l'installation. Le README de la brique 17, à la tête de la branche de service, le dit pointé par le shim, et `uname -r` rend 6.18.56 dans tous les pods. Le noyau `-debug` de la brique 17 était sous un autre handler, et il est retiré.

## Clôture de la piste (04/12/2026)

Piste close par le propriétaire, choix « Clore la piste ici » (heure relevée après la réponse : 15:00:16 UTC). L'ADR 0008 reste « Proposé » et la branche reste à part ; aucun jalon suivant n'est prévu. Rien de ce banc n'est resté dans le cluster en service : l'espace du jalon 2 est retiré ([`retrait-3`](resultats/jalon2-retrait-3.log)). Options écartées et ce qui reste pour D1 (c) : ADR 0008, fin de la section du jalon 2.
