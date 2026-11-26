# Étape 5 : pipeline builder-sbuild, variante Go amont, prédictions (2026-11-26T18:55:07Z)

Écrites avant tout lancement de `pipeline-go.sh`, et commitées avant lui. Le script ne touche ni `builder-go.sh` (étape 4) ni `s4a.sh` (06), et lit le cache de s4a sans y écrire. Le PipelineRun, la provenance et la comparaison de l'image seront ajoutés au script plus tard. Leurs prédictions sont écrites dès maintenant (E1 à E12) et ne changeront pas.

Accords nommés, un par geste :
1. la signature de la pipeline (`signer`) ;
2. la poussée de son bundle dans le vrai Zot (`bundle`) ;
3. le PipelineRun : pods, publication de l'image par `publier-image` sous `builds/builders/sbuild-debian13`, par digest et sans tag, et signature de Chains.

`prealables` et `reseau` ne demandent pas d'accord : le premier n'utilise que l'hôte et un Zot jetable, le second ne fait que lire le cluster.

## prealables (hôte seul, Zot jetable sur 127.0.0.1:5078)

- **P1.** Les cinq références sont dans la liste revue : `prefetch-deb@4dac0609`, `publier-image@d21931f3`, `construire-builder@746c2e11` (06), `construire-builder@ee7e49ac` (07d) et `preparer-builder@b4635986`. Les deux dernières sont égales aux références poussées à l'étape 4.
- **P2.** La liste compte 199 paquets et l'amorce 20 ; toutes deux sont égales au cache de s4a.
- **P3.** Témoin de la 06 :
  - le gabarit de la 06, rendu ici avec ses références, est identique octet pour octet au rendu de `s4a.sh` (cache) ;
  - on compte 2 `description: ""` dans la signature et 0 dans le rendu ;
  - la comparaison sémantique donne « égal » ;
  - la copie altérée (première valeur de `sde`) est refusée ;
  - la pipeline signée du cache, poussée dans le Zot jetable, donne `5b9ca419` (bundle en service) ;
  - sa signature est vérifiée par la clé publique.
- **P4.** Le gabarit 07d est rendu sans variable restante et lisible (`Pipeline builder-sbuild`). Par rapport au rendu de la 06 :
  - 31 lignes ajoutées et 2 retirées, en 6 blocs ;
  - les deux lignes retirées sont `runAfter: [prefetch]` et la valeur `construire-builder@746c2e11` ;
  - elles sont remplacées par `runAfter: [prefetch, preparer]` et `construire-builder@ee7e49ac`.
- **P5.** Contrôles par nom de tâche :
  - tâches dans l'ordre `prefetch preparer construire publier`, et `runAfter` de construire égal à `prefetch preparer` ;
  - pour chacune des quatre tâches, le bundle, les paramètres passés et les workspaces passés sont égaux à la déclaration de la tâche signée ;
  - `go-sha256` est la même chaîne (`!!str`) dans preparer et dans construire, et `go-archive` vaut `entrees/builders/go@2dfbca42` ;
  - workspaces de construire : `entrees=sortie/miroir go=sortie/go sortie=sortie/image`. Preparer reçoit la racine du PVC ;
  - la liste est rendue à l'identique dans prefetch et dans construire.
- **P6.** Place sur le PVC : environ 1 184 877 276 octets sur 2 Gi (55 %), soit le miroir, l'archive Go et `image.tar`.

## reseau (cluster, lecture seule)

- **N1.** `preparer-builder` n'est sélectionné que par la CiliumNetworkPolicy `builds-sans-internet`, et par aucune NetworkPolicy.
- **N2.** `construire-builder` est sélectionné par `builds-sans-internet` (Cilium) et par `builder-sans-sortie` (NetworkPolicy).
- **N3.** `coschedule` de Tekton vaut `workspaces`.
- **N4.** La VerificationPolicy `taches-plateforme` (enforce) couvre `tekton/pipelines/builder-sbuild`, `tekton/tasks/preparer-builder` et `tekton/tasks/construire-builder`.

## signer (accord nommé)

- **S1.** L'accord est recopié mot pour mot, et la signature de la 06 (témoin) est vérifiée.
- **S2.** La pipeline 07d est signée une seule fois ; si elle se trouve dans le cache, elle est reprise.
- **S3.** La signature est vérifiée par la clé publique.
- **S4.** Le contenu signé est égal au gabarit rendu (comparaison sémantique, avec la seule normalisation des `description: ""` des résultats).
- **S5.** La copie altérée est refusée.
- **S6.** Le témoin `5b9ca419` est reproduit dans le Zot jetable ; deux poussées de la pipeline 07d donnent le même digest (le BUNDLE PRÉDIT) ; la signature versionnée est écrite dans `builder/builder-sbuild.signee.yaml`.
- **Risque.** `tkn pipeline sign` pourrait réécrire un autre champ pour la tâche `preparer` (par exemple une description vide sur un paramètre). S4 s'arrêterait alors, comme S2 de l'étape 4. La normalisation serait corrigée à sec, la signature reprise sans être refaite, et le journal suffixé.

## bundle (accord nommé, écriture dans le vrai Zot)

- **B1.** La signature versionnée est égale au gabarit rendu et vérifiée.
- **B2.** Deux poussées sous `tekton/pipelines/builder-sbuild:07d` donnent le même digest, égal au BUNDLE PRÉDIT.

## PipelineRun, provenance et comparaison (accord nommé ; code à venir)

Un seul passage est prévu : son digest se compare à une prédiction tirée d'un pod indépendant (`builder-go-essai-construire.log`). La 06 avait fait deux passages pour montrer la reproductibilité ; ici, la prédiction tient ce rôle.

- **E1.** Le PipelineRun réussit. `prefetch` et `preparer` tournent en parallèle, en runc sur `sc-build` ; `construire` tourne en Kata sur `sc-build` ; `publier` en runc.
- **E2.** `preparer` tire l'archive par digest : `go1.26.11.linux-amd64.tar.gz`, 66 999 944 octets, sha256 `9849f4e0…`.
- **E3.** mmdebstrap donne la même racine qu'en 06 : 287 874 560 octets, sha256 `999a0ae4…`. Le chroot sans Go est le même aussi : 451 786 240 octets, `aec1c7a9…`.
- **E4.** Chroot avec Go amont : 696 913 920 octets, sha256 `6e91a3c7…`, `go version go1.26.11 linux/amd64`, GNU tar 1.35.
- **E5.** Couche du chroot `afb00709…` (696 924 160 octets), configuration `ff14a192…`.
- **E6.** Digest publié : **`sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e`**.
- **E7.** `image.tar` fait 984 811 520 octets (la valeur de la 06, en remplaçant la couche du chroot).
- **E8.** Le pic du tmpfs `/w` dépasse 1 330 Mo (l'essai, qui n'avait ni mmdebstrap ni `racine.tar`) et reste sous 4 Gi. `memory.peak` dépasse 1,80 G (la 06) et reste sous 6 Gi.
- **E9.** Chains signe le PipelineRun.
- **E10.** La provenance est vérifiée par cosign avec la clé de Chains, et une autre clé est refusée. Le sujet est l'image publiée, au digest E6.
- **E11.** `resolvedDependencies` contient :
  - `oci://sc-stockage.poc.test:5000/entrees/builders/go`, digest `sha256:2dfbca42…` (résultat `GO_ARCHIVE_ARTIFACT_INPUTS`) ;
  - l'amorce et l'InRelease, comme en 06 ;
  - les bundles `preparer-builder@b4635986` et `construire-builder@ee7e49ac`.
- **E12.** L'image `749d746c` en service n'est pas touchée : `publier-image` ne pose pas de tag, et aucune référence n'est changée avant l'étape 6.

**Risques**
- `prefetch` dépend de snapshot.debian.org (l'instantané `20261105T000000Z`). Une panne de ce service ferait échouer le PipelineRun sans rien publier.
- Le PVC de 2 Gi garde environ 0,96 Go de marge (P6).

## Additif du 2026-11-26T18:55:39Z : premier passage de prealables

`pipeline-go-prealables.log` s'arrête au premier contrôle par tâche (P5), sur une erreur du script : la boucle découpait ses champs sur « : », caractère présent aussi dans `sha256:<digest>`. Le bundle rendu est bien `prefetch-deb@sha256:4dac0609…`. P1 à P4 sont tenues, nombre de lignes et de blocs compris. Le séparateur devient « | ». Aucune prédiction ne change ; le passage suivant s'écrit en `-2`.

## Additif du 2026-11-26T19:00:31Z : P7 et E8 réécrite (avis du conseiller), avant tout lancement des étapes concernées

- **P7 (`admission`, ajoutée au script).** La pipeline rendue passe le webhook de Tekton en dry-run serveur (`pipeline.tekton.dev/builder-sbuild`). Rien n'est créé : aucune Pipeline `builder-sbuild` dans `builds`, ni avant ni après.
- **E8 réécrite.** L'échantillonneur de fond de la tâche n'est pas fiable. En 06, il donne un pic de 397 Mo sur 65 relevés, alors que la mesure ponctuelle « couche du chroot écrite » de la même tâche vaut 1 137 Mo (racine, chroot et couche, `s4a-builder-1-construire.log`). La borne « au-dessus de 1 330 Mo » comparait donc deux mesures différentes. Nouvelles prédictions, sur les mesures ponctuelles (`du -sm /w`) :
  - « Go amont ajouté au chroot » : 1 203 Mo, à 5 Mo près. C'est la racine (275) plus les 928 Mo de l'essai, qui n'avait pas la racine ;
  - « couche du chroot écrite » : 1 604 Mo, à 5 Mo près. C'est la racine (275), plus le chroot avec Go (665) et sa couche (665) ;
  - les deux restent sous les 4 Gi du tmpfs ;
  - `memory.peak` dépasse 1,80 G (la 06) et reste sous 6 Gi ;
  - la valeur de l'échantillonneur est seulement relevée, sans prédiction.

## Additif du 2026-11-26T19:03:08Z : signer

P7 tenue (`pipeline-go-admission.log`). S1 à S6 tenues (`pipeline-go-signer.log`, accord « J'autorise ») : signée une fois à 19:02:52Z, sha256 du fichier `afa2bf5e…` ; aucune autre réécriture de tkn que les `description: ""` des résultats (le risque nommé ne s'est pas réalisé). BUNDLE PRÉDIT : `sha256:271dbb2fe442216829966bfe1ec15ec55723f0749be6d6fccaec381446d20bd8`.

## Additif du 2026-11-26T19:08:41Z : bundle

B1 et B2 tenues (`pipeline-go-bundle.log`, accord « J'autorise ») : `tekton/pipelines/builder-sbuild@sha256:271dbb2f…`, deux poussées, égal au BUNDLE PRÉDIT.

## Additif du 2026-11-26T19:51:13Z : code du PipelineRun écrit à sec

Les étapes `pipeline`, `provenance` et `comparaison` sont ajoutées à `pipeline-go.sh` pendant `kata.sh reseau`. Rien n'est lancé. Les extractions des journaux ont été essayées sur `s4a-builder-1-construire.log` (06 : valeurs de la 06 retrouvées) et sur les journaux d'essai de l'étape 4. E1 à E12 ne changent pas. Deux précisions : un écart à une valeur prédite est compté, n'arrête pas l'étape et donne un KO à la fin ; la comparaison vérifie aussi que les entrées de `usr/local/go` du chroot sont en 0/0 (`tar --numeric-owner`) et que `VERSION` vaut `go1.26.11`.

## Additif du 2026-11-26T20:02:16Z : PipelineRun, provenance, comparaison

E1 à E12 tenues, 0 écart (`pipeline-go-pipeline.log`, `-provenance.log`, `-comparaison.log` ; accord « J'autorise »). Digest publié `sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e`. E8 : 1 202 et 1 604 Mo (prédits 1 203 et 1 604), `memory.peak` 2 357 383 168 ; échantillonneur 395 Mo sur 69 relevés (relevé seulement, comme prévu). cosign trouve deux enveloppes valides sur l'image, dont une seule du PipelineRun (contrôlée).

