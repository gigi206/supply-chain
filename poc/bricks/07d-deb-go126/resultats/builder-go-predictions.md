# Étape 4 : tâches de la variante Go amont, essais avant signature, prédictions (2026-11-26T16:22:30Z)

Écrites et commitées avant tout lancement de [builder-go.sh](../builder-go.sh). Rien n'est signé, rien n'est écrit dans Zot.

## Écart à la carte (lu, avant toute écriture de gabarit)

La carte disait « `construire-builder` modifiée (tirage par digest…) ». Ce n'est pas possible tel quel :
- `construire-builder` est sélectionnée par la NetworkPolicy `builder-sans-sortie` ;
- ses propres témoins exigent que Zot (5000) soit injoignable ;
- son image (l'amorce Debian) n'a pas oras.

Forme retenue, sur avis du conseiller :
- **nouvelle tâche `preparer-builder`** ([gabarit](../builder/preparer-builder.yaml)), sur le modèle de l'étape `entrees` de
  `preparer-deb` : pod runc restreint (UID 65532), sans secret, image d'outils (oras) ; tirage par digest, garde
  `sc-stockage.poc.test:5000/entrees/*@sha256:*`, un seul fichier, sha256 égal au paramètre fixé par la pipeline, résultat
  `GO_ARCHIVE_ARTIFACT_INPUTS` ;
- **`construire-builder`** ([gabarit 07d](../builder/construire-builder.yaml)) : même nom (sélection de `builder-sans-sortie`),
  second workspace `go` en lecture seule, paramètre `go-sha256` revérifié avant usage ; ajout de Go par les commandes du banc
  entre `mm chroot buildd` et le sha256 du chroot ; arbre extrait retiré avant la couche ;
- **pipeline** ([gabarit 07d](../builder/builder-sbuild.yaml), étape 5) : `preparer` en parallèle de `prefetch`, `construire`
  après les deux ;
- gabarits de la 06 **inchangés** (la 06 est close, ses signatures versionnées restent comparables).

Conséquence à porter au propriétaire **avec la demande de signature, pas avant** : une tâche signée de plus et une ligne de plus
dans la liste revue de la porte ; et le sort de l'ancienne référence de `construire-builder` dans la liste (gardée ou retirée).

## Lu avant prédiction

- Zot, configuration versionnée (`08-trust-plane/stockage/zot.json`, commit `1dd1b59e`) : motif `**` avec `anonymousPolicy`
  `read` ; aucun motif plus précis pour `entrees/`. Lecture anonyme de `entrees/builders/go` **attendue, jamais mesurée** (la
  relecture de l'étape 3 passait par l'identifiant d'écriture).
- `builds-sans-internet` (08c) n'exclut que les `prefetch-*` : `preparer-builder` garde l'accès à Zot, sans adresse publique.
- Archive go1.26.11 : 16 715 entrées, toutes en 0/0 ; 1 667 répertoires 0755, 14 994 fichiers 0644, 54 fichiers 0755. Aucun mode
  touché par un umask 022 : l'extraction en root (tâche) et celle sous l'UID 1000 (banc) donnent les mêmes modes ; `tar -r` force
  le propriétaire 0 et le mtime 0.
- tar 1.35+dfsg-3.1 dans les relevés de la racine (06) ; version dans l'amorce non relevée : imprimée par l'essai.
- Chroot de l'image en service `749d746c` : `aec1c7a9…` (deux passages de S4a), égal à la « racine de sbuild » du banc.
- Arbre Go extrait sur l'hôte : 232 821 816 octets. S4a : pic de `/w` 397 à 403 Mo (échantillonné), `memory.peak` 1,80 G.

## Prédictions

**prealables** (hôte seul) :
- P1. Aucune variable `@…@` restante hors commentaires ; les deux gabarits rendus se lisent comme `Task` de leur nom.
- P2. `construire-builder` 07d contre 06 : **0 ligne retirée ou modifiée** ; 33 lignes ajoutées en 6 blocs (en-tête,
  paramètre, workspace, env, contrôle de l'archive, ajout au chroot).
- P3. Paramètres, workspaces (`entrees=true go=true sortie=false`), variables Tekton des scripts, `GO_SHA256` lu de
  `go-sha256`, image de `preparer-builder` = image d'outils : conformes ; `bash -n` et `sh -n` passent ; ajout avant le sha256 du
  chroot ; options de `tar -r` identiques au banc.

**essai-tirer** (cluster : deux pods runc restreints, étiquette `tekton.dev/task=preparer-builder`) :
- T1. Pod `essai-07d-tirer` en `Succeeded`, sur sc-build, sans runtimeClassName. Risque nommé : lecture anonyme refusée par Zot
  (alors T1 échoue, `unauthorized` attendu dans le journal).
- T2. Résultat `GO_ARCHIVE_ARTIFACT_INPUTS` = `{"uri":"oci://sc-stockage.poc.test:5000/entrees/builders/go","digest":"sha256:2dfbca42…"}`.
- T3. Workspace : `./go` et `./go/go1.26.11.linux-amd64.tar.gz` seulement ; sha256 `9849f4e0…` ; 66 999 944 octets.
- T4. Témoin négatif `essai-07d-tirer-faux` (sha256 faux) : pod en `Failed`, message « archive différente du sha256 fixé par
  la pipeline », aucun résultat.

**essai-construire** (cluster : un pod Kata privilégié root, étiquette `tekton.dev/task=construire-builder`, image amorce) :
- C1. Pod prêt sur sc-build, runtimeClassName kata ; initContainer (image `749d746c`, copie du chroot) en code 0 ; deux copies
  depuis l'hôte à sha256 conforme.
- C2. Archive revérifiée par le script de la tâche (66 999 944 octets, `9849f4e0…`).
- C3. Chroot sans Go : `aec1c7a9…`.
- C4. **Chroot avec Go : `6e91a3c7…`, 696 913 920 octets** (égal au banc). Risque nommé : un tar de l'amorce différent de celui du
  builder ; l'écart serait alors consigné, et la racine prédite de l'étape 5 serait la valeur mesurée ici.
- C5. `go version go1.26.11 linux/amd64` ; `tar (GNU tar) 1.35`.
- C6. Arbre Go retiré ; `/w` ne contient plus que `couche-chroot.tar`.
- C7. Couche du chroot : valeur **nouvelle**, relevée ; elle donne la configuration et le manifeste **prédits pour l'étape 5**
  (couche racine `999a0ae4…` inchangée).
- C8. Pic de `/w` sous 4 096 Mo ; `memory.peak` sous 6 Gio (environ 1,5 G attendus : chroot 697 Mo, plus la couche, 697 Mo).

Non couvert par ces essais : mmdebstrap (inchangé depuis la 06, miroir absent de l'hôte) ; lecture seule des workspaces ;
résolution des bundles et provenance de Chains (étape 5).

Accords : `prealables` est hôte seul. `essai-tirer` et `essai-construire` créent trois pods dans le cluster : accord demandé.

## Additif (2026-11-26T16:23:14Z) : prealables tenu

[Premier passage](builder-go-prealables-1.log) (16:22:45Z) : arrêt sur un contrôle du script lui-même. L'attendu
avait 13 caractères, alors que la valeur relevée était coupée à 12 ; le gabarit n'était pas en cause. Le contrôle a été
réécrit sur les numéros de ligne : la ligne du sha256 du chroot doit suivre immédiatement la marque de fin de l'ajout.
[Second passage](builder-go-prealables.log) : P1, P2 (0 ligne retirée, 33 ajoutées en 6 blocs) et P3 tenus.
Gabarits rendus : `construire-builder` `f8700290…`, `preparer-builder` `7e9d3902…`.

Le script d'essai de `essai-construire` a aussi été assemblé à blanc sur l'hôte, hors journal : 31 lignes, 6 marques, syntaxe
bash correcte, aucune variable Tekton restante. `essai-tirer` et `essai-construire` attendent l'accord pour leurs trois pods.

## Additif (2026-11-26T16:32:10Z) : essais en pod faits (accord « J'autorise »)

Décision du propriétaire « J'autorise », verbatim, sur la question « J'autorise les trois pods d'essai (deux runc, un Kata root)
dans builds ? ».

[essai-tirer](builder-go-essai-tirer.log) (16:31:03Z), T1 à T4 tenus :
- `essai-07d-tirer` a fini en `Succeeded` en 6 s, sur sc-build, sous runc. La **lecture anonyme** de `entrees/builders/go` est
  mesurée pour la première fois.
- Résultat `GO_ARCHIVE_ARTIFACT_INPUTS` exact.
- Workspace : `./go/go1.26.11.linux-amd64.tar.gz` seul, sha256 `9849f4e0…`, 66 999 944 octets, mode 644.
- Témoin à sha256 faux : `Failed`, avec le message de refus attendu ; le conteneur suivant n'a pas démarré et aucun résultat n'a
  été écrit.

[essai-construire](builder-go-essai-construire.log) (16:31:18Z), pod Kata root, image amorce, 0 écart :
- C1 et C2 tenus.
- C3 : chroot sans Go `aec1c7a9…`, 451 786 240 octets.
- **C4 : chroot avec Go `6e91a3c7…`, 696 913 920 octets, égal au banc.**
- C5 : `go version go1.26.11 linux/amd64`, `tar (GNU tar) 1.35`.
- C6 : arbre retiré ; `/w` ne contient plus que `couche-chroot.tar`.
- C7 : couche du chroot `afb00709…`, 696 924 160 octets.
- C8 : pic de `/w` 1 330 Mo (deux relevés ponctuels du script, l'échantillonneur de la tâche n'était pas dans l'essai) ;
  `memory.peak` 1 022 328 832, sous 6 Gio. Il est en dessous des « environ 1,5 G » annoncés : ce chiffre n'était pas un seuil.
  Il ne compte que le conteneur d'essai, pas l'initContainer qui a copié le chroot.

**Image prédite pour l'étape 5** (pipeline 07d, si mmdebstrap reproduit `aec1c7a9…` comme en S4a) :
- couche racine `999a0ae4…` (287 874 560 octets, inchangée) ;
- couche du chroot `afb00709…` (696 924 160 octets) ;
- configuration `ff14a192…` ;
- **manifeste `sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e`**.

Non couvert : mmdebstrap, lecture seule des workspaces, bundles et provenance (étape 5). Aucun pod ne reste. Suite :
signatures de `preparer-builder` et de `construire-builder` 07d, sur accord nommé, puis liste revue.

## Additif (2026-11-26T16:33:52Z) : étapes signer et bundles écrites à sec, prédictions

Deux étapes de plus dans [builder-go.sh](../builder-go.sh), copiées sur `signer-publier-essai.sh` (07c). Chacune exige
`ACCORD`, la réponse du propriétaire, recopiée au journal.

**signer** (hôte seul ; la clé des tâches est passée à tkn, jamais lue) :
- S1. Témoin : la signature versionnée de la 06 (`construire-builder`) est acceptée par la clé publique des tâches.
- S2. Pour `preparer-builder` et `construire-builder` 07d :
  - `tkn task sign` réussit et la signature est acceptée ;
  - le contenu signé égale le gabarit rendu, annotation de signature exceptée ;
  - une copie altérée (`set -eu` → `set -e`) est refusée.
- S3. Témoin de méthode : dans un Zot jetable (127.0.0.1:5077), le bundle de la signature versionnée de la 06 a pour digest
  `746c2e11…`, la valeur de la liste revue.
- S4. Pour chaque tâche, deux poussées dans le Zot jetable donnent le même digest. Valeur nouvelle, relevée (« BUNDLE PRÉDIT »).
- S5. Les signatures versionnées `builder/preparer-builder.signee.yaml` et `builder/construire-builder.signee.yaml` ne sont
  écrites que sans écart. Elles ne seront jamais refaites : le script refuse si elles existent.

**bundles** (écriture dans le vrai Zot, compte poc-ecriture) :
- B1. Pour chaque tâche, deux poussées sous `tekton/tasks/<tâche>:07d` donnent le même digest, égal à celui prédit en S4.
- B2. Aucune des deux références n'est encore dans la liste revue : le script imprime « À AJOUTER ». La liste
  (`08-trust-plane/politique/porte/taches.yml`) est modifiée à la main, puis relue par le propriétaire.

Rien n'est déployé dans le cluster. La pipeline 07d (étape 5) n'est pas signée ici.

## Additif (2026-11-26T16:36:48Z) : défaut de `signer` corrigé à sec, répétition sans clé

Le conseiller a relevé un défaut avant toute demande d'accord. `tkn task sign` réécrit le YAML : champs réordonnés,
commentaires perdus. La signature versionnée de la 06 a 169 lignes, contre 188 pour son gabarit. La comparaison octet pour
octet de S2 et de `bundles` aurait donc échoué juste après la signature, et l'accord aurait été perdu.

Corrections :
- la comparaison passe par `yq -o=json` puis `jq -S`, sans l'annotation de signature ;
- les journaux de `signer` et de `bundles` ne sont jamais écrasés, puisqu'ils portent l'accord ;
- une étape `repetition` est ajoutée.

**repetition** (hôte seul, sans la clé privée) : tous les contrôles de `signer` sauf `tkn task sign`, sur la paire de la 06
(gabarit rendu contre `construire-builder.signee.yaml`) :
- R1. Signature versionnée de la 06 acceptée par la clé publique.
- R2. Comparaison sémantique : **égal**. Risque nommé : des champs ajoutés par tkn (valeurs par défaut) ; il faudrait alors
  normaliser, et l'écart serait consigné.
- R3. Comparaison octet pour octet : différente (pour mémoire, c'est le défaut corrigé).
- R4. Copie altérée : elle diffère du fichier signé et elle est refusée.
- R5. Zot jetable : bundle `746c2e11…`.

## Additif (2026-11-26T16:37:05Z) : répétition tenue

[repetition](builder-go-repetition.log) (16:36:50Z) : R1 à R5 tenus, 0 écart. Le gabarit rendu de la 06 a 188 lignes et sa
signature versionnée 169 : la comparaison octet pour octet les dit différents, la comparaison sémantique les dit égaux. Le Zot
jetable redonne `746c2e11…`, puis il est arrêté et effacé. `signer` peut être lancé sur accord nommé.

## Additif (2026-11-26T17:03:44Z) : premier passage de signer arrêté (risque R2 réalisé), reprise sans re-signature

Décision du propriétaire « J'autorise », verbatim, sur la question « J'autorise la signature de preparer-builder et de
construire-builder 07d par la clé des tâches ? ».

[Premier passage](builder-go-signer.log) (17:01:20Z) :
- signature de `preparer-builder` **produite à 17:01:20Z** et acceptée par la clé publique ;
- puis arrêt sur S2 (contenu signé contre gabarit rendu). `tkn task sign` a ajouté `resources: {}` au `stepTemplate` et à
  l'étape, qui n'en déclarent pas. C'est le risque nommé en R2. La répétition ne pouvait pas le montrer : la paire de la 06
  (`construire-builder`) déclare ses ressources et n'a pas de `stepTemplate`.
- Écart complet relevé hors journal : ces deux clés et une annotation vide, rien d'autre.
- `construire-builder` n'a pas été signée ; aucune signature versionnée n'a été écrite.

Corrections, sur avis du conseiller :
- **Normalisation étroite** : seules les clés `resources` valant exactement `{}` sont retirées, des deux côtés (`emptyDir: {}`
  garde son sens). Le nombre de clés retirées est journalisé.
- **Reprise sans re-signature** : une tâche n'est signée que si sa signature est absente du cache. Sinon elle est reprise telle
  quelle, avec sa date et son sha256. La signature de `preparer-builder` du premier passage (sha256 `8fc4c421…`) est donc
  reprise, non refaite ; `construire-builder` est signée une seule fois, sous le même accord.
- **Journaux jamais écrasés** : chaque nouveau passage écrit `-2`, `-3`…

Prédictions :
- **repetition, second passage** : R1 à R5 inchangés. R6, paire `prefetch-deb` de la 06 (même forme que `preparer-builder`) :
  2 `resources` vides dans la signature, 0 dans le gabarit rendu ; signature acceptée ; ancienne comparaison « différent »,
  comparaison corrigée « égal ». Pour `construire-builder` de la 06 : 0 et 0.
- **signer, second passage** :
  - `preparer-builder` reprise (17:01:20Z, `8fc4c421…`), resources vides 2 et 0 ;
  - `construire-builder` signée, resources vides 0 et 0 ;
  - S1 à S5 tenus pour les deux tâches.

## Additif (2026-11-26T17:04:12Z) : signatures faites

[repetition, second passage](builder-go-repetition-2.log) (17:03:46Z) : R1 à R6 tenus. Paire `prefetch-deb` de la 06 :
resources vides 2 et 0 ; comparaison du premier passage « différent » ; comparaison corrigée « égal ».

[signer, second passage](builder-go-signer-2.log) (17:03:54Z), même accord :
- **`preparer-builder`** : signature **reprise, non refaite** (produite à 17:01:20Z, sha256 `8fc4c421…`) ; resources vides 2 et
  0 ; acceptée, contenu égal au gabarit rendu, copie altérée refusée.
- **`construire-builder` 07d** : **signée une fois**, à 17:03:54Z (sha256 `069453d3…`) ; resources vides 0 et 0 ; acceptée,
  contenu égal, copie altérée refusée.
- Témoin du Zot jetable : `746c2e11…`. Bundles prédits, deux poussées identiques chacun :
  - `tekton/tasks/preparer-builder@sha256:b4635986e675e01bb82ce5f5e4cf817febac797356b12eb97ecd2496998cf347`
  - `tekton/tasks/construire-builder@sha256:ee7e49ac874057de91de7dbf22615980a09747e22f945529a59c52b979f8c6ed`
- Signatures versionnées écrites : [preparer-builder](../builder/preparer-builder.signee.yaml),
  [construire-builder](../builder/construire-builder.signee.yaml).

Rien n'est écrit dans le vrai Zot. Suite : `bundles`, sur accord nommé (écriture dans Zot), puis la liste revue.

## Additif (2026-11-26T17:07:02Z) : bundles poussés dans Zot

Décision du propriétaire « Pousse », verbatim, sur la question « J'autorise la poussée des deux bundles dans le vrai Zot
(tekton/tasks/…:07d) ? ». Prise comme l'accord pour ces bundles seuls ; aucune poussée git n'est faite.

[bundles](builder-go-bundles.log) (17:06:45Z), B1 et B2 tenus :
- contrôle avant poussée : signatures versionnées égales au gabarit rendu et acceptées ;
- pour chaque tâche, deux poussées sous `:07d` donnent le même digest, **égal au digest prédit** :
  `preparer-builder@sha256:b4635986…`, `construire-builder@sha256:ee7e49ac…` ;
- les deux références sont absentes de la liste revue : « À AJOUTER ».

La copie d'authentification a été effacée. Les bundles sont définitifs, car poc-ecriture n'a pas le droit de supprimer.
