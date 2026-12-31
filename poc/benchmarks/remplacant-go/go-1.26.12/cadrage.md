# Passage à Go 1.26.12 de l'image et du deb : préparation à sec

Demande du propriétaire (nuit du 29 au 30/12/2026, heure de Paris ; les heures de ce document sont en UTC) : « Prépare à sec le passage à Go 1.26.12 ». Écrit à 2026-12-29T23:06:21Z, avant toute mesure.

**À sec** : aucun téléchargement, aucune VM, aucune signature, rien dans Zot ni dans le cluster, rien sur la branche principale.
Go 1.26.12 n'est pas sur l'hôte. Ses empreintes ne sont donc pas connues, et même les lire est une requête externe : elle attend l'accord.

## Pourquoi

Les scans signés du 29/12 donnent 11 entrées par artefact, 0 KEV. Cinq portent sur la bibliothèque standard de Go 1.26.11
(`GO-2026-7037`, `7039`, `7049`, `7051`, `7052`) et sont corrigées en 1.26.12 (base Grype du 23/12, publiées le 08/12).

**Ce que le passage ne fait pas** : les six entrées de `chi` 5.2.3 restent (cinq couvertes par un VEX, `GO-2026-6824` sans VEX).

## Périmètre

| Artefact | Go actuel | Dans cette préparation |
|---|---|---|
| Image `builds/sample-app@f5e6bcb0` | 1.26.11 amont | oui |
| Deb `builds/sample-app-deb@17cc214b` (1.0.0-4) | 1.26.11 amont | oui |
| Debs de Debian 12 et d'Ubuntu 24.04 (brique 16) | 1.26.11 amont, même archive `9849f4e0` | non : même recette, à suivre |
| Caddy (brique 21) | 1.26.11, même image de build `8c11e856` | non : à l'autre session |
| Rpm (brique 05) | 1.25.9 de Rocky | non : correctif à venir de Rocky |

La source ne change pas : `go.mod` dit `go 1.24`, sans ligne `toolchain`. La fermeture des dépendances non plus.

## Deux chaînes, deux entrées

Go entre par deux chemins, à vérifier l'un par l'autre :
- **image** : le module `golang.org/toolchain@v0.0.1-go1.26.12.linux-amd64` (proxy.golang.org, vérifié par sum.golang.org) ;
- **deb et rejeu** : l'archive `go1.26.12.linux-amd64.tar.gz` de go.dev (sha256 publié, signature `.asc` de Google).

### Image (modèle : brique 07c, 2 h 13 min mesurées au plus)

| Étape | Contenu | Accord |
|---|---|---|
| I1 | Télécharger le module | nommé |
| I2 | `banc.sh 1.26.11 1.26.12` : digests prédits de l'image et de l'image de build | — |
| I3 | Pousser l'image de build dans Zot, étiquette neuve `go1.26.12` ; `8c11e856` reste (caddy en dépend) | nommé |
| I4 | Re-signer `construire-image`, publier son bundle et celui de la pipeline ; ajouter à la liste revue, sans rien retirer | nommé |
| I5 | PipelineRun, digest comparé à celui prédit ; porte ; cible du CronJob de scan | nommé |
| I6 | VEX neuf : le digest change, celui du 29/12 ne couvre pas la nouvelle image | propriétaire : contenu et signature |
| I7 | Rejeu indépendant (brique 10), au moins 24 h après la construction, puis VSA | nommé |
| I8 | Épinglages des scripts (`epingler.py`) | nommé (principale) |

### Deb (modèle : révision 1.0.0-4 de la brique 07d)

| Étape | Contenu | Accord |
|---|---|---|
| D1 | Télécharger l'archive et sa signature | nommé |
| D2 | `archive.sh` : empreinte, signature, comparaison avec le module, notices de licence | — |
| D3 | Archive dans Zot sous `entrees/builders/go`, étiquette neuve | nommé |
| D4 | Re-signer `builder-sbuild` (elle porte le sha256 de l'archive), la jouer : nouvelle image de builder | nommé |
| D5 | Table des licences de la 13a reliée à la nouvelle archive, puis révision 1.0.0-5 : changelog, `copyright` | propriétaire : revue de la table et du `copyright` |
| D6 | Re-signer `construire-deb` (image de builder) et sa pipeline ; liste revue ; construction | nommé |
| D7 | Signature OpenPGP, dépôt apt, attestations de lien | nommé |
| D8 | Cible du CronJob, scan, VEX neuf, relevés Grafana | nommé ; VEX : propriétaire |
| D9 | Rejeu indépendant, au moins 24 h après, puis VSA | nommé |

Le `copyright` cite la version et le sha256 de l'archive : la validation du 27/11 (`d8a1747f`) ne vaut pas pour la 1.0.0-5.
La table `13a-licences/traductions-go-amont.json` est liée à cette version et à ce sha256, avec la revue du propriétaire :
`copyright-go-amont.sh` refusera la nouvelle archive tant qu'elle n'est pas reliée.

## Contraintes relevées

- **VM de rejeu** : un seul Go officiel à la fois, dans `/usr/local/go`, aujourd'hui 1.26.11 (dit par l'autre session, non vérifié
  ici). Le rejeu de caddy en a besoin : il passe avant I7 et D9, ou les deux versions cohabitent. Prévenir l'autre session.
- **sc-build** : environ 5,7 Gio libres au 29/12, près du seuil de purge ; deux images de build de plus à y tirer.
- **Caddy et le rejeu de zéro** : dans Zot, `8c11e856` reste. Mais après I8, `voie-d.sh image` fabrique l'image de build en 1.26.12 : un rejeu
  de zéro ne referait plus `8c11e856`, dont caddy dépend. À régler avec l'autre session avant I8.
- **Disque de l'hôte** : `banc.sh` exige 20 Go libres. `/home` en avait 25 à 23:24Z (39 à 23:05Z) ; des compilations d'autres projets
  écrivent en ce moment, et rien de cette session n'est resté.
- **Entre D6 et D8, puis I5 et I6** : l'artefact neuf n'a pas de VEX. La porte ne bloque que les KEV ; Grafana montrera les entrées ouvertes.
- **Digest du deb** : non prédit. Il se construit dans un pod Kata avec l'image de builder neuve. Seul son binaire est prédit sur l'hôte.

## Prédictions

`banc.sh <témoin> <cible>` construit les deux versions. Le témoin doit redonner ses valeurs connues, sinon rien n'est cru.
La répétition se fait avec les versions déjà présentes : 1.26.10 puis 1.26.11 (valeurs connues des deux côtés), et 1.27.5 comme
version vraiment neuve, seulement pour voir le chemin « digests inconnus, 0 entrée de Go ».

| N° | Prédiction |
|---|---|
| G-1 | Image : 1.26.10 redonne `3a7ca1b1`, 1.26.11 redonne `f5e6bcb0` |
| G-2 | Binaire de l'image : `e3749c68` et `56f3cd7d` ; égal à une compilation hors BuildKit sans réseau |
| G-3 | Image de build de la voie D : `d50ae575` et `8c11e856` |
| G-4 | Binaire du deb refait sur l'hôte en 1.26.11 : `ce1a6502`. Jamais essayé hors de la racine Debian : incertain |
| G-5 | Scan (base du 23/12) : 1.26.10 et 1.26.11 montrent les cinq avis de Go ; les six de chi partout |
| G-6 | 1.27.5 : 0 entrée de Go, les six de chi ; digests nouveaux, identiques sur deux constructions |
| G-7 | Archive 1.26.11 : sha256 `9849f4e0`, signature valide ; archive et module ont le même contenu pour tous les fichiers communs, aux `go.mod` renommés près |
| G-8 | Notices : les cinq textes de la table et le bloc du domaine public ont les mêmes empreintes en 1.26.10 et en 1.26.11 ; 701 fichiers liés en 1.26.11 |
| G-9 | `epingler.py` : chaque épinglage trouvé le nombre de fois attendu sur la principale ; appliqué puis inversé, l'arbre est identique ; les scripts touchés passent `bash -n` |
| G-10 | `telecharger.sh` sans accord, avec une empreinte fausse, une signature fausse ou une archive tronquée : refus, et rien n'est gardé |

Pour 1.26.12, après téléchargement : témoin 1.26.11 conforme, digests neufs identiques sur deux constructions, 0 entrée de Go, six entrées de chi.

## Résultats de la répétition (écrits à 2026-12-29T23:19:50Z)

| N° | Verdict | Mesure |
|---|---|---|
| G-1 | tenue | `3a7ca1b1` et `f5e6bcb0` redonnés, deux constructions chacun |
| G-2 | tenue | `e3749c68` et `56f3cd7d`, égaux à la compilation hors BuildKit |
| G-3 | tenue | `d50ae575` et `8c11e856` redonnés |
| G-4 | **non tenue telle qu'écrite**, puis corrigée | La compilation seule donne `0388a121`. `dh_strip` réécrit le fichier ensuite ; avec le même `strip`, `ce1a6502` est redonné |
| G-5 | tenue | Les cinq avis de Go sont vus en 1.26.10 et 1.26.11 ; les six de chi partout |
| G-6 | tenue | 1.27.5 : six entrées, toutes de chi, 0 de Go |
| G-7 | tenue | Archive et module : 11 524 fichiers communs, 0 différence ; signature valide ; même binaire avec l'un ou l'autre |
| G-8 | tenue | Six textes identiques, 701 fichiers liés, aucune notice changée de 1.26.10 à 1.26.11 |
| G-9 | tenue, puis script revu | 25 remplacements, 29 occurrences, 14 scripts ; appliqué puis inversé : conforme ; trois témoins refusés. Après relecture, le script accepte des valeurs partielles (elles arrivent par étapes) et ajoute la tâche mise de 1.26.12 sans retirer celle de 1.26.11 |
| G-10 | tenue | 42 contrôles, 0 écart ; onze refus jugés sur leur motif, rien gardé |

Journaux dans [resultats/](resultats/). Bancs : [1.26.10 vers 1.26.11](resultats/banc-1.26.10-1.26.11.log) (23 contrôles, 0 écart),
[1.26.11 vers 1.27.5](resultats/banc-1.26.11-1.27.5.log) (20, 0) ; [archive](resultats/archive-1.26.10-1.26.11.log) (28, 0), avec deux témoins
qui échouent comme voulu ; [téléchargement](resultats/repetition-telecharger.log) ; [épinglages](resultats/epingler-essai.log).

### Fautes de la session, corrigées après la mesure (journaux `-passageN` gardés)

- Le banc jugeait `bench.sh` sur ses seules lignes KO. Le cache de la brique 03 a perdu `build-apres/sample-app` : `bench.sh` s'arrêtait
  à son étape 3, sans jouer ses deux essais négatifs, et mon contrôle ne le voyait pas. Il reçoit maintenant le binaire compilé hors
  BuildKit avec la même version, et le code 0 avec cinq OK est exigé.
- Le cache de la 03 lui-même n'est pas une faute de cette session : le fichier manquait déjà. Conséquence à connaître : `07c/banc-hote.sh` et
  `bench.sh` échoueraient aujourd'hui avec ce cache. `entrees-hote.sh` ne le contrôle pas ; le rejeu de zéro ne le lit pas dans les scripts
  relevés. `banc.sh` sait le refaire (`e3749c68`) ; l'écrire dans `w/b03` demande un accord.
- Nom de dépôt trop court pour `crane` ; compteur perdu dans un sous-shell (répétition du téléchargement).
- Avec `GOSUMDB=off`, `go` refuse toute toolchain : la répétition passe par une base de sommes signée locale (`sommes/`).

### Ce que la répétition ne prouve pas

- Rien sur 1.26.12 lui-même : ses digests seront prédits après le téléchargement.
- La clé de sum.golang.org et les vrais serveurs ne sont exercés qu'au vrai téléchargement.
- « 0 entrée de Go » en 1.26.12 : attendu d'après la base du 23/12 et le cas de 1.27.5. Le scanner du cluster aura une base plus récente.
- Rien dans le cluster : signatures, bundles, runs, porte, scans, OpenPGP, VEX et rejeu n'ont que leur carte.
- `banc.sh` scanne l'image avec Grype directement : 16 entrées en 1.26.11, contre 11 dans le scan signé (le scan direct ajoute des `CVE`
  de Go trouvées par CPE). Le nombre « 0 entrée de Go » se compare donc au scan direct seulement.

### Reste à écrire à la main après le téléchargement

Table de la 13a et `paquets.sh`, révision 1.0.0-5 (changelog, `copyright` généré), variantes « -5 » des scripts de la 07d, tâches et pipelines à re-signer, liste revue,
`rejeu.sh`, `entrees-hote.sh` et son layout `w/b04-1.26.12`, relevé de la 20, commentaires des lignes épinglées, qui citent encore 1.26.11.

### Pour information : Go 1.27.5

Il est déjà sur l'hôte et corrige aussi les cinq avis (mesuré ici). Changer de série est un autre choix, hors de la demande : la suite de la
chaîne n'a pas été étudiée avec lui.

## Prochain pas

```
ACCORD='<réponse>' bash poc/benchmarks/remplacant-go/go-1.26.12/telecharger.sh relever poc/benchmarks/remplacant-go/go-1.26.12/resultats/telecharger-relever.log
ACCORD='<réponse>' bash poc/benchmarks/remplacant-go/go-1.26.12/telecharger.sh prendre poc/benchmarks/remplacant-go/go-1.26.12/resultats/telecharger-prendre.log
```

Quatre hôtes : `go.dev` (liste des versions, archive, signature), `dl.google.com` si `go.dev` y renvoie, `proxy.golang.org`
(module), `sum.golang.org` (empreinte). Tailles de 1.26.12 inconnues ; pour 1.26.11, 67 Mo et 72 Mo, 373 Mo une fois le module extrait.
Le relevé dira aussi s'il existe une version plus récente : si une 1.26.x plus récente existe, arrêt et compte rendu avant `prendre`.
Une signature faite par une autre sous-clé de Google arrête le script sans rien garder ; un second accord serait demandé. Ensuite, toujours à sec : I2 et D2.

## Go 1.26.12 téléchargé et mesuré (écrit à 2026-12-29T23:34:24Z)

Accord du propriétaire : « Oui, télécharge ». [Relevé](resultats/telecharger-relever.log) : 1.26.12 est la dernière de la série 1.26 ; la série 1.27
en est à 1.27.5. [Prise](resultats/telecharger-prendre.log) : archive de 67 114 759 octets, sha256 `625e6b3f`, signature de Google valide (même
sous-clé), h1 du module égal à celui de sum.golang.org. Gardé dans `~/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/telecharge`.

I1, I2, D1 et D2 sont faits. [Banc](resultats/banc-1.26.11-1.26.12.log) : 20 contrôles, 0 écart, témoin 1.26.11 conforme.
[Archive](resultats/archive-1.26.11-1.26.12.log) : 28 contrôles, 0 écart ; archive et module ont le même contenu (11 539 fichiers communs).

| Prédit ([predits.tsv](predits.tsv)) | Go 1.26.11 | Go 1.26.12 |
|---|---|---|
| Image `sample-app` | `f5e6bcb0` | `96f729be` |
| Binaire de l'image | `56f3cd7d` | `4545963a` |
| Image de build de la voie D | `8c11e856` | `c0499d43` |
| Binaire du deb | `ce1a6502` | `7681a3d1` |
| Scan direct, base du 23/12 | 16 entrées, dont 10 de Go | 6 entrées, toutes de chi |

**Licences** : les six textes du `copyright` validé sont inchangés. 702 fichiers liés au lieu de 701 : `crypto/tls/policy.go` et
`internal/mediatype/mediatype.go` en plus (en-tête habituel de Go), `mime/multipart/multipart.go` en moins. Le banc signale
`crypto/tls/common.go` à relire : c'est un commentaire de code (« based on the current fips140tls enforcement setting »), pas une notice.

## Étapes I3 et I4 préparées à sec (prédictions, 2026-12-29T23:35:22Z)

- **P-1**, `pousser-builder.sh` (I3) : sur un Zot jetable, l'image `c0499d43` est poussée sous `go1.26.12` ; relue en anonyme, elle a
  le digest prédit et la couche du registre d'assemblage ; l'étiquette `go1.26.11` (`8c11e856`) ne bouge pas.
- **P-2** : sans accord, étiquette déjà prise, ou digest assemblé différent du prédit : rien n'est poussé.
- **P-3**, `rendu-tache.sh` (I4) : `construire-image` rendue avec `8c11e856` égale la tâche signée en service, signature exceptée ; rendue
  avec `c0499d43`, elle n'en diffère que par ce digest, à deux endroits. Signée par une clé jetable, elle passe `tkn task verify`.

**Résultats (écrits à 2026-12-29T23:39:15Z)** : les trois sont tenues.
- P-1 et P-2 : [répétition de la poussée](resultats/repetition-pousser.log), 10 contrôles, 0 écart. Deux passages ratés gardés, par ma faute : outil de
  hachage absent, puis `umask 022` oublié dans la répétition (les modes entrent dans le digest ; le vrai script le fixe). Le TLS et les vrais
  droits de Zot ne sont pas exercés.
- P-3 : [rendu de la tâche](resultats/rendu-tache.log), 8 contrôles, 0 écart : deux lignes changent, le digest de l'image de build. La clé des
  tâches n'a pas été lue.

**Déroulé prévu dans le cluster**, dans l'ordre retenu par la 07c (le scan passe avant la bascule, sinon la porte juge une image sans scan) :
1. I3 : `ACCORD='…' bash poc/benchmarks/remplacant-go/go-1.26.12/pousser-builder.sh <journal>` ;
2. I4 : dans un clone à part, `SIGNER=construire-image BUILDER=…@sha256:c0499d43… construction.sh taches` (lit la clé des tâches et le mot de passe de
   `poc-ecriture`), puis la référence neuve ajoutée à la liste revue, sur la principale, et posée dans la porte ;
3. I5 : `prov.json` mis à part, puis `construction.sh construire provenance` avec `APP_REF=sha256:96f729be…` ; cible du scan et Job ; bascule du gabarit ; porte.

Il faut encore écrire les variantes de `porte-taches.sh` et de `scan-cible.sh` de la 07c (elles portent les anciennes valeurs).

### Corrections après relecture (2026-12-29T23:44:10Z)

- **Étiquette `go1.26.11`** : la première version de `pousser-builder.sh` l'exigeait dans Zot. Or Zot a été refait par le rejeu du 01/12, et
  `voie-d.sh` ne pousse que sous `a` et `b` ; `go1.26.11` venait de la 07c. La répétition ne le montrait pas : elle posait elle-même cette
  étiquette. Le script cherche maintenant `8c11e856` par digest et exige que toutes les étiquettes présentes gardent le leur. Répétition
  refaite avec `a` et `b` : 11 contrôles, 0 écart, dont l'arrêt si `8c11e856` manque (journal précédent gardé, `-passage3`).
- **Images d'essai de la 08** : `epingler.py` les passait à la nouvelle image sans le dire. Leur digest est aussi dans la tâche signée
  `publier-essai` : les changer demande une signature de plus, une entrée de plus dans la liste revue (`preuves.sh:1210` lit cette tâche dans la
  liste) et un cas de posture à repointer. En 07c, le propriétaire avait choisi « Un seul digest ». C'est maintenant une clé à part,
  `image_essais` : absente, sept scripts restent en 1.26.11 et les essais aussi. **Choix du propriétaire, à poser avant I4.**
- **`construction.sh provenance` réécrit `08/travail/construction/prov.json`**, lu par les bancs de closure. `RESULTATS=` ne déplace que les
  journaux, et `CONFIANCE_DIR=` déplacerait aussi les secrets : avant I5, copier ce fichier à part et y faire pointer les bancs.
- **Licences** : les faits par nom de l'introduction du `copyright` sont remesurés sur les 702 fichiers
  ([journal](resultats/noms-copyright-1.26.12.log)) : 9 contrôles, 0 écart. `copyright-go-amont.sh` exige encore 701 fichiers : à porter en D3.
- **Binaire du deb `7681a3d1`** : prédit avec le `strip` de l'hôte, pas celui du chroot Debian. Le témoin 1.26.11 tient, rien de plus.
- **Layout de référence** : `banc.sh` a effacé celui de `96f729be`. Il faudra le refaire dans `w/b04-1.26.12/app-layout` avant I8. La
  prédiction de l'image par la voie D (`predire-voie-d.sh`) n'est pas portée non plus.
- **Module et archive** : les scripts de la principale les lisent sous `~/.cache/supply-chain-poc`. Les y copier demande un accord.
- **Côté deb, seuls D1 et D2 sont faits** ; D3 à D9 n'ont que leur carte.

## I3 faite : image de build dans Zot (écrit à 2026-12-30T09:14:39Z)

- Accord du propriétaire : « Oui », à « Voulez-vous que j'allume les trois VM et que je pousse l'image de build Go 1.26.12 dans Zot […] ? ».
- [Journal](resultats/pousser-builder.log) : 9 contrôles, 0 écart, de 09:13:51Z à 09:14:08Z. `plateforme/builder-go-voie-d:go1.26.12` =
  `c0499d43…`, le digest prédit, relu en anonyme. `a` et `b` valent toujours `8c11e856` : l'étiquette `go1.26.11` manquait bien, comme la
  relecture l'avait signalé.
- **Écart avec l'accord** : `sc-stockage` seule a servi, déjà allumée par l'autre session (essai de caddy). `sc-confiance` et `sc-build` sont
  restées éteintes, Alloy n'a pas été relancé, et l'autre session éteint `sc-stockage` elle-même.
- **Messages croisés** : l'autre session a d'abord écrit que la poussée ne la gênait pas, puis a demandé d'attendre ; ce second message est arrivé
  après la poussée. Elle est prévenue du dépôt et de l'étiquette touchés.
- **Traces** : à 09:14:20Z, Alloy avait lu 7 lignes du journal d'audit de Zot. Leur contenu n'a pas été relu dans Loki : la requête demande la
  clé `controle.key`, que l'accord ne nommait pas.

## Étape I4 préparée à sec (prédictions, 2026-12-30T11:28:13Z)

**Décision du propriétaire** : « Oui » à « Voulez-vous passer aussi les images d'essai de la brique 08 en Go 1.26.12 : « Oui, un seul digest » […] ? ».

Trois objets à signer : les tâches `construire-image` et `publier-essai`, et la pipeline `sample-app` qui cite la première. Trois scripts :
`signer-taches.sh` (hôte seul, lit la clé des tâches), `pousser-taches.sh` (Zot, lit `poc-ecriture`), `correctif-liste.py` (correctif de la
principale : signatures versionnées et liste revue).

- **S-1**, témoins : les trois objets rendus avec les valeurs de Go 1.26.11 égalent ceux en service, signature exceptée ; leurs signatures sont
  acceptées par la clé publique des tâches ; leurs bundles redonnent `4dcbc4b7`, `17b50c7c` et `2f0961fe` dans un Zot jetable.
- **S-2** : lignes changées, signature exceptée : 2 pour `construire-image`, 1 pour `publier-essai`, 2 pour la pipeline. Rien d'autre.
- **S-3** : une valeur remise à l'ancienne après signature est refusée ; deux poussées d'un même fichier donnent le même digest.
- **S-4** : rien n'est écrit dans le dossier de sortie sans accord, avec une mauvaise clé, ou au moindre écart.
- **S-5**, `pousser-taches.sh` : les trois bundles arrivent sous `go1.26.12` aux digests calculés ; étiquette déjà prise ou fichier modifié
  depuis la signature : rien n'est poussé ; les étiquettes présentes ne bougent pas.
- **S-6**, `correctif-liste.py` : liste revue de 30 à 32 références, aucune retirée ; la neuve de `publier-essai` est la première sous sa clé
  (`preuves.sh:1210` la lit) ; `ec opa test` passe 39 sur 39, avant et après.

Corrections de ce qui précède : le cas de posture `param-en-trop-par-bundle.yaml` **n'a pas à changer** (la 07c l'avait établi : sa référence n'est
jamais tirée). Et `construction.sh taches` refuserait aujourd'hui : `03/f2/fermeture-1.digest` manque dans le cache de l'hôte.

**Résultats (écrits à 2026-12-30T11:29:52Z)** : S-1 à S-6 tenues. [Répétition](resultats/repetition-taches.log) : 18 contrôles, 0 écart, dont 30 pour la
signature et 20 pour la poussée, à l'intérieur. Un premier passage, tenu lui aussi, est gardé : un de ses contrôles se comparait à lui-même, je l'ai
retiré. Non exercés : la vraie clé, le TLS et les droits du vrai Zot, la présence de `c0499d43` dans Zot (vue le 30/12 à 09:14Z).

**Déroulé de I4** (`sc-stockage` seule suffit, à l'étape 2) :
1. `ACCORD='…' bash poc/benchmarks/remplacant-go/go-1.26.12/signer-taches.sh poc/benchmarks/remplacant-go/go-1.26.12/signees poc/benchmarks/remplacant-go/go-1.26.12/resultats/signer-taches.log` ; lit la clé des tâches ; VM éteintes ;
2. `ACCORD='…' bash poc/benchmarks/remplacant-go/go-1.26.12/pousser-taches.sh poc/benchmarks/remplacant-go/go-1.26.12/signees poc/benchmarks/remplacant-go/go-1.26.12/resultats/pousser-taches.log` ; lit le mot de passe de `poc-ecriture` ;
3. `python3 -I poc/benchmarks/remplacant-go/go-1.26.12/correctif-liste.py poc/benchmarks/remplacant-go/go-1.26.12/signees claude/focused-fermi-ul5y20 '<accord>' <correctif> construire-image:liste`, appliqué à la principale sur accord (à I8 : `construire-image:signature` et `publier-essai`) ;
4. pose de la liste dans la porte (ConfigMap), cluster allumé, sur accord : à écrire.

**Limites**
- `publier-essai` et la pipeline citent des digests **prédits**. Si I5 donne une autre image que `96f729be`, `publier-essai` est à re-signer.
- Les digests des bundles changent à chaque signature : ceux de la répétition ne valent rien.
- Comme en 07c, les scripts d'essai de la 08 portés à `96f729be` ne vaudront qu'après un rejeu de zéro ; le cluster en service garde ses images
  d'essai en 1.26.11. Le tag `j7` des bundles reste sur les versions 1.26.11.

### Corrections de I4 après relecture (prédictions, 2026-12-30T11:33:48Z)

- **`publier-essai` entre dans la principale à I8, pas à I4** : `politique.sh:523` s'arrête si la signature versionnée diffère du gabarit rendu avec
  `APP_DIGEST`. La 07c avait changé les deux dans le même commit. Signée dans la même séance, elle attend dans `signees/` ; son bundle n'est
  pas poussé (`politique.sh` le fait lui-même au rejeu). I5 aura alors confirmé `96f729be`.
- **S-7**, `correctif-liste.py … <objets>` : `construire-image` seule donne 31 références et 2 fichiers ; puis `publier-essai` seule, 2 fichiers
  et la neuve en premier ; un objet inconnu est refusé.
- **S-8**, `pousser-taches.sh` ne pousse que `construire-image` et la pipeline ; `publier-essai` est contrôlée, pas poussée.

**Résultats (écrits à 2026-12-30T11:34:18Z)** : S-7 et S-8 tenues, [répétition](resultats/repetition-taches.log) rejouée, 21 contrôles, 0 écart.

**I5, dessin retenu (pas écrit, à vérifier)** : `construction.sh construire` et `preuves.sh bascule` lisent leur pipeline dans
`08/travail/construction/pipeline.ref`, qui désigne l'ancienne (`2f0961fe`). Lancés tels quels, ils redonneraient `f5e6bcb0`. Plutôt que
`construction.sh taches` (il re-signe la pipeline à chaque passage, et refuse faute de `fermeture-1.digest`) : un `CONFIANCE_DIR` à part, avec
des liens vers les vrais dossiers et son propre `travail/construction` où `pipeline.ref` vient de `signees/refs.tsv`. `prov.json` serait ainsi
protégé. `construire` crée aussi trois PipelineRuns témoins, dont deux en échec voulu, qui déclenchent une alerte de Chains.

**Pose de la liste dans la porte (à écrire)** : le 28/12, le cluster avait 26 références (`1dbe9f5b`) ; le dépôt en a 30, dont les 4 d'Ubuntu 24.04,
et l'autre session prépare celles de caddy. Une pose emporterait donc plus que Go 1.26.12 : lire l'état en service et le dire dans la demande.

**Notés** : `20-kpi/releve/dates-git.tsv` ne suit plus la liste revue depuis le 28/12 (closure et Ubuntu 24.04 absentes), à refaire à I8 ; la trace
de la poussée du 30/12 à 09:14Z est à relire dans Loki au prochain accord, qui nommera `controle.key`.

### Signature faite le 30/12/2026 (accord « Oui »)

[Journal](resultats/signer-taches.log), 12:35:00Z à 12:35:02Z, VM éteintes : 30 contrôles, 0 écart. Fichiers dans `signees/`, relus à part avec la clé
publique des tâches : trois signatures acceptées. Bundles calculés dans un Zot jetable, **pas encore poussés** :

| Objet | Bundle |
|---|---|
| `tekton/tasks/construire-image` | `d55772f7d10b5d4d2a73a326b5d6c603d12c3e4b16f914618f2b4812ecf0fe41` |
| `tekton/tasks/publier-essai` | `ec4b9a4b02472b65f0ba6481c50280cff396c3dbcb4591b2ffa2e7a67fbba6d2` |
| `tekton/pipelines/sample-app` | `e6ad9386aabedec3266b009428cf97cd2331def27c6d06e62322e2822c66c968` |

### Seconde correction du correctif de la liste (prédictions, 2026-12-30T12:35:56Z)

Vu après la signature : `construction.sh:168` s'arrête si la signature **versionnée** de `construire-image` diffère du gabarit rendu avec `BUILDER`
(ligne 60, `8c11e856` jusqu'à I8). Le correctif prévu à I4 remplaçait ce fichier : il aurait cassé `construction.sh taches` entre I4 et I8. C'est le
défaut déjà relevé pour `publier-essai`. À I4, seule la **référence** entre dans la liste ; le fichier signé va à I8 avec `BUILDER`.

- **S-9** : `construire-image:liste` donne un seul fichier changé, la liste, une référence de plus, aucune retirée, tests de la porte passés ;
- **S-10** : `construire-image:signature` est refusée tant que la référence manque dans la liste ; après elle, un seul fichier changé, la signature,
  et la liste inchangée ;
- **S-11** : la comparaison de `construction.sh:168`, refaite avec `BUILDER` en `8c11e856`, passe avec la signature versionnée d'aujourd'hui et
  échoue avec la nouvelle ; c'est l'inverse avec `c0499d43`.

La branche principale reçoit en ce moment deux références de caddy (autre session, annoncé vers 12:35Z) : la liste passera de 30 à 32 avant la nôtre.

**Résultats (écrits à 2026-12-30T12:37:37Z)** : S-9 à S-11 tenues, [répétition par parties](resultats/repetition-liste.log), 11 contrôles, 0 écart, sur la tête
`c3c17975` qui porte déjà les deux références de caddy : 32 → 33 références, tests de la porte 39/39.

**Un défaut trouvé en rejouant la répétition complète** ([passage 4](resultats/repetition-taches-passage4.log), 13 écarts, gardé) : `signer-taches.sh`
supposait une seule référence sous `preparer-entrees` dans la liste revue. L'inscription de caddy en ajoute une seconde, et le rendu de la pipeline
échouait. La signature réelle avait lu la liste de `e6a6af45`, avant cet ajout : elle n'est pas touchée. Le script lit maintenant la référence que
cite la pipeline en service, et l'exige dans la liste. Correction faite après la mesure ; [répétition](resultats/repetition-taches.log) rejouée : 21
contrôles, 0 écart. Il faut ce script si I5 donne une autre image que `96f729be`.

### Bundles poussés dans Zot le 30/12/2026 (accord « Oui », écrit à 2026-12-30T12:56:19Z)

`sc-stockage` seule, allumée à 12:54:25Z, éteinte (constaté à 12:56:04Z). [Journal](resultats/pousser-taches.log), 12:55:00Z à 12:55:13Z : 19 contrôles,
0 écart. `tekton/tasks/construire-image:go1.26.12` = `d55772f7`, `tekton/pipelines/sample-app:go1.26.12` = `e6ad9386`, relus en anonyme ;
les huit étiquettes présentes des trois dépôts n'ont pas bougé. `publier-essai` n'est pas poussée (I8).

**Traces relues dans Loki** ([relevé](resultats/traces-loki.log), 12:50Z jusqu'à la relecture, et 09:10Z à 09:18Z pour la poussée de I3) : 14 et 7 lignes, toutes de
`poc-ecriture`, trois manifestes écrits, ceux de `go1.26.12`, statut 201. La réserve de I3 est levée.

Reste de I4 : la référence `d55772f7` dans la liste revue de la principale (correctif rejoué à sec sur `fd77017e` : 32 → 33, 39/39), puis la pose.

### Référence inscrite dans la liste revue (accord « Oui, inscris-la », écrit à 2026-12-30T12:57:51Z)

Principale, commit local `1ecd90e5`, non poussé : `taches.yml` seulement, 32 → 33 références, aucune retirée, empreinte `298a3dac`, celle du correctif testé à
sec juste avant (39/39). Le texte du correctif disait que les provenances de caddy dépendent de `4dcbc4b7` : faux (caddy a `37f0d395`), corrigé
avant l'application. Le cluster ne change pas. La pose portera 26 → 33 références, dont 4 d'Ubuntu 24.04 et 2 de caddy : une seule pose pour les deux
sessions, que l'autre prépare.

## Étape I5 : construction dans le cluster (dessin revu et prédictions, 2026-12-30T13:01:01Z)

**Le dessin de ce matin est abandonné** (`construction.sh construire` sous un `CONFIANCE_DIR` à part). Lu depuis : il supprime d'abord le run
`j7-sample-app` du 01/12 (`purger_pr`), réapplique la NetworkPolicy, et crée trois runs témoins, dont deux en échec voulu, qui déclenchent l'alerte
de Chains. Ces témoins portent sur Kata, le réseau et les étiquettes : Go 1.26.12 n'y change rien. À la place, `construire.sh`, sur le modèle de
`banc/tekton_cluster.sh` : **un seul PipelineRun**, `go-1-26-12-sample-app-1` (ni `j7-*`, ni `sample-app-<commit>` que lit le rattrapage).

À sec :
- **C-1** : le run rendu depuis le gabarit du dépôt, aux valeurs de Go 1.26.11, égale celui du 01/12 (`pr-j7-sample-app.json`) ; le nôtre en diffère par
  deux lignes, le nom et le bundle de la pipeline ; les règles Kyverno du dépôt l'admettent, et refusent un témoin par étiquette ;
- **C-2** : `verifier_prov.py` dit « conforme » sur la provenance du 01/12 avec les valeurs de Go 1.26.11, et nomme l'écart sur chaque mutation : sujet,
  tâche, image de build, commit, dépendance en trop ou absente, Kata retiré, pipeline non vérifiée, signature d'une autre pipeline, autre uid ;
- **C-3** : sans accord, ou au moindre écart avant la création, rien n'est créé.

Dans le cluster, sur accord :
- **C-4** : run et trois TaskRuns `Succeeded` et `TrustedResourcesVerified` ; arbre du commit `30e808ff` ; image `96f729be` ; construction en 1 à 2 min ;
- **C-5** : un manifeste écrit par `poc-images`, puis `.sig` et `.att` par `poc-build` (3 écritures), 2 horodatages ;
- **C-6** : provenance conforme : face à celle du 01/12, seuls changent la pipeline, `construire-image`, l'image de build, le sujet, l'uid et les heures ;
- **C-7** : `ec` refuse l'image avec la liste posée dans le cluster (`trusted_task`, `d55772f7` absente) et ne la refuse plus pour ce motif avec
  celle du dépôt. Joué seulement après la pose, avec le scan et la bascule.

**Arrêt net** si l'image n'est pas `96f729be` : ni scan, ni pose, ni `publier-essai` (à re-signer). Une image poussée dans Zot y reste.

**Résultats à sec (écrits à 2026-12-30T13:06:46Z)** : C-1 et C-2 tenues, [étape hote](resultats/construire-hote.log), 19 contrôles, 0 écart. C-3 tenue,
[répétition](resultats/repetition-construire.log), 9 contrôles, 0 écart, avec un faux `kubectl` : aucune création.
**Non exercés** : tout ce qui lit le vrai cluster (`releve`), et les contrôles d'après la construction (`controle`, `loki`). `releve` est en lecture seule et
passe avant la création ; `controle` et `loki` sont rejouables sans rien recréer.

**Déroulé de I5**, sur accord, les trois VM (`$P` : la principale ; `$D` : le chemin absolu de ce dossier) :
1. `banc/allumer_vm.sh` ; noter l'heure de « Cilium prêt ». Lancer après 14:15 UTC et finir avant 15:00 UTC, ou après 16:00 UTC (scans planifiés) ;
2. `ACCORD='…' mise -C $P exec -- bash $D/../banc/tekton_cluster.sh reprise` : clé de descellement et jeton root d'OpenBao lus, pods de la TSA et de Chains recréés ;
3. dix minutes après « Cilium prêt » : `ACCORD='…' CILIUM_PRET=… mise -C $P exec -- bash $D/construire.sh construire` ;
4. `DEPUIS=<epoch affiché> mise -C $P exec -- bash $D/construire.sh loki`, qui lit `controle.key` ; puis extinction sans forcer.

**Restera après** : dans Zot, définitivement, l'image `96f729be`, son `.sig`, son `.att` et deux horodatages ; dans `builds`, le PipelineRun, ses trois TaskRuns, leurs
pods et un volume de 1 Gio. L'image en service, la cible du scan et la porte ne changent pas.

**Seuil de place corrigé avant l'allumage** : `releve` exigeait 6 Go libres sur `sc-build`, un nombre non mesuré qui aurait arrêté l'étape (5 720 Mio libres le
29/12, relevé par l'autre session). Règle retenue, la sienne : après 600 Mio consommés, rester au-dessus de 15 % du disque, seuil de purge des images du
nœud. Répétition rejouée : 9 contrôles, 0 écart. Le besoin réel de sample-app n'est pas mesuré ; la place sera relevée avant et après.

### I5 faite le 30/12/2026 (accord « Oui », écrit à 2026-12-30T14:36:35Z)

**L'image construite dans le cluster est celle prédite sur l'hôte : `96f729be`.** VM allumées à 14:15:37Z, éteintes (constaté à 14:36:08Z).

| Étape | Journal | Contrôles |
|---|---|---|
| reprise d'OpenBao, de Chains et de la TSA | [reprise](resultats/construire-reprise.log) | 2, 0 écart |
| relevé avant création | [relevé](resultats/construire-releve.log) | 32, 0 écart |
| construction et contrôle | [construction](resultats/construire.log) | 44, 0 écart |
| traces dans Loki | [loki](resultats/construire-loki.log) | 2, 0 écart |
| porte jouée depuis l'hôte | [porte](resultats/juger-porte.log) | 7, 0 écart |

- **C-4** tenue : run de 14:29:20Z à 14:30:52Z, trois tâches réussies et vérifiées, arbre `30e808ff`, Kata, construction en 54 s.
- **C-5** tenue : un manifeste par `poc-images`, trois écritures par `poc-build`, deux horodatages, relus dans Loki.
- **C-6** tenue : face à la provenance du 01/12, seules changent les valeurs annoncées. Une autre clé est refusée.
- **C-7** tenue, jouée plus tôt que prévu, en lecture seule et sans VSA : `ec` refuse `96f729be` avec la liste du cluster (`trusted_task.trusted`, `d55772f7`) et ne
  la refuse plus avec celle du dépôt. `f5e6bcb0` passe avec les deux ; un autre commit annoncé est refusé. Le scan et les VEX ne sont pas jugés là.
- **Place sur `sc-build`** : 5 401 Mio avant, 5 323 après, sur 30 033.

**Correction** : la liste posée dans le cluster est `2a44a9dd` (30 références), pas `1dbe9f5b` (26) comme écrit plus haut. La pose ajoutera trois
références : deux de caddy (`37f0d395`, `3883ee29`) et `d55772f7`.

**Non vérifié** : l'état des alertes de Prometheus pendant l'essai (ma lecture n'a rien renvoyé). L'horodatage a compté, avant la construction, 2 enveloppes
refusées et 1 anomalie sur 112 : elles précèdent ce run, cause non cherchée ici.

L'image en service, la cible du scan, la porte et le gabarit ne changent pas.

### Scan de la nouvelle image (I5 bis) : dessin et prédictions, écrits avant le code

`signer-vex.sh` refuse un VEX sans scan signé de la même image : ce scan précède I6. `f5e6bcb0` reste en service, donc **un Job ponctuel**, et non la
bascule du CronJob (la cible, avec les unités `fraicheur-scan` et `entrees-scan` de `sc-stockage`, changera à la bascule, et il faudra alors un scan frais :
la porte refuse un scan de plus de 7 jours ou une base de plus de 3 jours au moment du scan).

Lu avant de choisir :

- **Admission** : les règles Kyverno regardent l'image des conteneurs, les limites et les jetons, pas la variable `IMAGE`. Le Job garde ceux du CronJob.
- **Alertes et relevés** : `fraicheur-scan` et `entrees-scan` suivent les digests de leur variable `SCANS`. Un scan de `96f729be` n'y entre pas. Le relevé
  complet des KPI comptera un scan de plus, sur un sujet qu'il voit déjà.
- **Écriture** : un manifeste dans `builds/scan/sample-app`, par `poc-scan`, gardé 14 jours par la rétention de Zot.

Le Job est tiré du CronJob en service ; seules les trois valeurs `IMAGE` changent. Il n'a pas de lien de propriété avec le CronJob, pour ne pas entrer
dans son historique. ~~Il s'efface seul une heure après sa fin.~~ (faux tel quel, voir « Corrections » plus bas)

| # | Prédiction |
|---|---|
| N-1 | Job rendu : trois valeurs `IMAGE` changées, rien d'autre ; `DEPOT` et `NOM` inchangés ; admis à blanc par le serveur |
| N-2 | `VEX|` : 0 énoncé vérifié (ceux du 29/12 visent `f5e6bcb0`) ; aucun `REPLI|` |
| N-3 | 6 entrées, toutes de chi (`GHSA-3fxj-6jh8-hvhx`, `GHSA-j6qf-3m9c-vwj3`, `GHSA-mqqf-5wvp-8fh8`, `GHSA-rjr7-jggh-pgcp`, `GO-2026-5775`, `GO-2026-6824`), 0 KEV, 0 écartée. **Condition** : base du jour. L'hôte n'a que celle du 23/12 ; une entrée de plus est un fait à rapporter, et arrête tout avant un VEX |
| N-4 | Un seul manifeste écrit, par `poc-scan` ; scan relu dans Zot, signature du scanner valide ; CronJob identique avant et après |
| N-5 | Répétition, VM éteintes : sans accord, cluster absent, cible inattendue ou run en cours, rien n'est créé ; une entrée de plus ou de moins est signalée |
| N-6 | Binaire de `96f729be` (`4545963a`) : comme `56f3cd7d`, aucun symbole de `chi/v5/middleware`, témoins liés présents |

Ce que la répétition ne peut pas exercer : l'admission réelle, la base du jour, OpenBao, l'écriture dans Zot.

**État à 2026-12-30T14:44:41Z, avant tout passage dans le cluster (résultat plus bas)** : [`scan-ponctuel.sh`](scan-ponctuel.sh) écrit ; [répétition](resultats/repetition-scan.log) : 17 contrôles, 0 écart, rejouée après les corrections ci-dessous.

- **N-5** tenue. Passages gardés avant celui-là, dont deux en écart : un Python sans module YAML, puis une comparaison d'images non triée. Deux fautes du banc. Le troisième
  passage, conforme, précède les corrections.
- **N-6** tenue, [mesure](resultats/mesurer-vex.log) (15, 0) : ni l'image neuve ni le binaire prédit du deb ne contiennent une chaîne du paquet
  `chi/v5/middleware` ; `RealIP`, `RedirectSlashes`, `ClientIPFromXFF`, `GetClientIP` et `SupressNotFound` absents. Un programme jetable qui lie ce
  paquet est bien reconnu. Ce sont des faits pour I6 ; aucun énoncé n'est écrit ici.
- **Référence refaite** ([banc](resultats/banc-1.26.11-1.26.12-reference.log), 20, 0, mêmes digests) et gardée hors de git, 15 Mo :
  `~/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/reference` (layout de `96f729be`, binaires de l'image et du deb). Elle servira à I8.
- **Horodatage** : les 2 enveloppes refusées et l'anomalie se lisent déjà dans les journaux d'avant, à 23 comme à 28 images. Rien de neuf avec I5.

**Corrections**, après relecture et avant tout passage réel :

- Le CronJob **n'a pas** de `ttlSecondsAfterFinished` (`plateforme.sh`, ligne 1532, le retire). Le Job tiré de lui, sans propriétaire, serait resté. Le script
  ajoute 3600 s. La répétition ne l'avait pas vu : son faux CronJob gardait cette durée ; il est maintenant rendu comme le vrai. N-1 devient : trois valeurs
  `IMAGE` changées et cette durée ajoutée. Le compte d'une heure ne court que VM allumées.
- « Gardé 14 jours » : c'est le réglage de `zot.json` (`builds/scan/**`, `deleteReferrers`, délai de 336 h). L'effacement lui-même n'a pas été observé ici.
- L'essai à blanc du serveur juge le Job, pas son pod : l'admission du pod repose sur la lecture des règles.

Déroulé, sur accord : allumer les trois VM (fenêtre sans scan planifié : après 16:00 UTC), `tekton_cluster.sh reprise`, `releve`, `scanner` dix minutes après
Cilium, `loki`, éteindre. Le scan échoit pour la porte au bout de 7 jours ; rétention de Zot réglée à 14 jours.

### Scan de `96f729be` fait le 30/12/2026 (accord « Oui », écrit à 2026-12-30T16:32:22Z)

**Six entrées, toutes de chi 5.2.3, celles prévues ; aucune KEV, aucune entrée de la bibliothèque standard de Go.** VM allumées à 16:12:46Z, éteintes
(constaté à 16:31:57Z).

| Étape | Journal | Contrôles |
|---|---|---|
| allumage | [allumage](resultats/scan-allumage.log) | 3 nœuds, 3 agents Cilium à 16:15:11Z |
| reprise d'OpenBao, de Chains et de la TSA | [reprise](resultats/scan-reprise.log) | 2, 0 écart |
| relevé seul | [relevé](resultats/scan-releve.log) | 12, 0 écart |
| scan et contrôle | [scan](resultats/scan.log) | 22, 0 écart |
| traces dans Loki | [loki](resultats/scan-loki.log) | 1, 0 écart |

- **N-1** tenue : trois valeurs `IMAGE` changées et la durée de vie ajoutée. Le Job et son pod ont été admis pour de vrai.
- **N-2** tenue : 0 énoncé VEX vérifié pour cette image, aucun repli.
- **N-3** tenue, avec la base Grype du jour (construite à 06:20:26Z) : [prédicat](resultats/scan-96f729be.json).
- **N-4** tenue : un seul manifeste, `f66ee47c`, écrit par `poc-scan` à 16:30:01Z ; signature du scanner vérifiée ; CronJob inchangé.
- **À quoi il sert, et jusqu'à quand** (lu, pas joué) : `signer-vex.sh` prend le scan signé le plus récent de l'image et n'impose aucun âge. La seule limite pour
  signer les VEX est la présence de ce scan dans Zot, dont la rétention est réglée à 14 jours (vers le 13/01/2027). Les 7 jours de la porte ne comptent pas
  ici : un VEX n'entre qu'au scan suivant, il faudra donc de toute façon un scan neuf après la signature, par le CronJob basculé.
- **`scan-ponctuel.sh` ne se rejoue pas tel quel** : son relevé exige 0 scan déjà publié pour l'image, son contrôle en attend 1. Un second passage s'arrêterait
  avant de créer quoi que ce soit. Pour un second scan ponctuel, retoucher ces deux attentes et rejouer la répétition.
- **Horodatage, question close** : les 2 enveloppes refusées et l'anomalie sont les témoins négatifs de la brique 08 (`essai-j6-autre-cle`,
  `essai-j6-autre-sujet`, `essai-j6-att-illisible`, `politique.sh` lignes 715 à 717), posés pour être refusés. Vu dans les 40 premières lignes du journal du passage de 16:16Z ; le compte égale celui de sa ligne `FIN`.
- **Alertes de Prometheus** : `KpiPassageEnRetard` en attente à 16:16Z, aucune à 16:25Z, juste avant le scan. **Non lues après** : que `fraicheur-scan`,
  `entrees-scan` et le relevé des KPI ne réagissent pas à ce scan reste une lecture du code. Celles de la construction (I5) ne sont toujours pas connues.
- **Place sur `sc-build`** : 5 322 Mio avant et après.

**Reste** : le Job terminé `scan-sample-app-go12612-162520` dans `scan` ; son effacement par Kubernetes n'a pas été observé (VM éteintes avant l'heure).

L'image en service, la cible du scan, la porte et la liste posée ne changent pas. Aucun VEX n'est écrit ni signé : I6 revient au propriétaire (ADR 0004).

### Liste revue posée dans le cluster par l'autre session (écrit à 2026-12-30T16:49:04Z)

D'après son compte rendu, non relu ici (VM éteintes à 16:48:44Z) : posée le 30/12 à 16:44:02Z, empreinte `298a3dac`, 33 références, dont `d55772f7` ; aucune
retirée. C'est l'étape 4 du déroulé de I4. La porte n'a pas été rejouée depuis sur `f5e6bcb0` ni `96f729be` ; avec cette même liste, prise dans le dépôt,
`juger-porte.sh` n'avait donné aucun refus pour les deux.

## Étape I6 préparée à sec : VEX de `96f729be` (accord « Oui », prédictions écrites à 2026-12-30T19:54:16Z, avant la mesure)

Objet : un document OpenVEX pour l'image neuve, avec les cinq entrées de chi déjà validées par le propriétaire le 29/12 pour `f5e6bcb0`. `GO-2026-6824` reste sans
énoncé. Le contenu et la signature restent au propriétaire (ADR 0004) : ceci est un brouillon, dates vides, rien n'est signé.

Les textes ne sont pas repris en changeant le digest : chacun cite une mesure, et celle du 24/11 porte sur un autre binaire (`56f3cd7d`). Elle est refaite sur
`4545963a`, avec les critères de `07c-reconstruction-go/vex-binaire.sh`, dans `resultats/vex-binaire.log` : c'est ce journal que les énoncés citeront.

Pas de VEX pour le deb : son artefact en Go 1.26.12 n'existe pas, et un énoncé cite un digest.

| # | Prédiction |
|---|---|
| V-1 | Binaire de `96f729be` : le seul paquet de chi lié est la racine ; les 7 mêmes fichiers sources ; aucune fonction, aucun fichier, aucune chaîne de `middleware` ; 0 pour `RealIP`, `RedirectSlashes`, `ClientIPFromXFF`, `GetClientIP`. Un programme témoin qui lie `middleware` échoue aux mêmes critères |
| V-2 | Source de chi 5.2.3 : `RealIP` et `RedirectSlashes` ne sont définies que sous `middleware/` ; `ClientIPFromXFF` et `GetClientIP` n'y existent pas (déjà vu en lisant l'archive, avant ce tableau) |
| V-3 | Face au document signé le 29/12, seuls changent l'`@id`, le produit, les textes et les dates ; noms, alias, sous-composants, statuts et justifications identiques |
| V-4 | Vrai `signer-vex.sh`, face à un Zot jetable qui porte la vraie image et le vrai prédicat du scan (signé d'une clé jetable) : accepté, exemption, 5 énoncés, aucun avis ; signé et publié avec une clé jetable, 5 énoncés relus |
| V-5 | Refusés : le document du 29/12 présenté pour l'image neuve ; le document neuf sans scan publié ; un sous-composant absent du scan |
| V-6 | Vrai Grype 0.104.1 sur le binaire neuf, base du 23/12 : les 6 mêmes entrées, 5 écartées, `GO-2026-6824` seule restante |

**Résultats (écrits à 2026-12-30T19:56:14Z)** : [document](vex/documents/sample-app-96f729be.json), sha256 `3926af2cfce7d36d…`, dates vides, **non signé, à relire par le
propriétaire**. [Mesure](resultats/vex-binaire.log) : 20 contrôles, 0 écart. [Répétition](resultats/repetition-vex.log) : 19 contrôles, 0 écart, premier passage.

- **V-1, V-2** confirmées (N-6 avait déjà mesuré l'absence de `middleware` et des quatre noms sur ce binaire ; seuls les 7 fichiers et le relevé des paquets sont neufs) : seul le paquet racine de chi est lié, 7 fichiers sources, rien de `middleware` ; le programme témoin, lui, est reconnu.
- **V-3** tenue : noms, alias, sous-composants, statuts et justifications identiques au document signé le 29/12.
- **V-4** tenue : accepté par le vrai `signer-vex.sh` face au prédicat du scan du 30/12, sans avis ; signé et publié sur le Zot jetable, clé jetable.
- **V-5** tenue : trois refus, chacun pour son motif.
- **V-6** tenue : 6 entrées, 5 écartées, `GO-2026-6824` seule restante.

**Quelle fonction vise chaque avis** (corrigé à 2026-12-30T19:58:32Z : les fiches de la 07c ne nommaient une fonction que pour `GO-2026-5775` et `GO-2026-5777`). Titres lus hors ligne
dans une copie de la base Grype du 23/12 :

| Entrée | Fonction nommée par le titre | Citée par l'énoncé |
|---|---|---|
| `GHSA-3fxj-6jh8-hvhx` | `middleware.RealIP` | `RealIP` |
| `GHSA-j6qf-3m9c-vwj3` | `ClientIPFromXFF` | `ClientIPFromXFF`, `GetClientIP` |
| `GHSA-mqqf-5wvp-8fh8` | `RedirectSlashes` | `RedirectSlashes` |
| `GHSA-rjr7-jggh-pgcp` (`GO-2026-5777`) | `RealIP` | `RealIP` |
| `GO-2026-5775` | aucune (« Chi Middleware ») ; la fiche du 24/11 nomme `RealIP` | `RealIP` |

**Fait sur le deuxième énoncé** : `ClientIPFromXFF` et `GetClientIP` n'existent pas dans la source de chi 5.2.3 (V-2). Leur absence du binaire ne distingue donc rien ;
c'est l'absence du paquet `middleware` qui porte. L'avis déclare pourtant 5.2.3 touchée.

**À savoir pour la signature**

- Les énoncés citent `poc/benchmarks/remplacant-go/go-1.26.12/resultats/vex-binaire.log`, qui n'est que sur cette branche, non poussée. Un lecteur du VEX publié ne le trouvera
  qu'une fois ce journal poussé, ou porté sur la principale à I8.
- La signature date le document : l'échéance de 30 jours part de là. Un VEX ne compte qu'au scan suivant de cette image, donc à la bascule du CronJob.
- **Le chemin de ce journal fait partie du texte** : le changer change l'empreinte `3926af2c`, et le registre est en ajout seul. À fixer avant la signature.
- **Non éprouvé** : la chaîne complète de signature avec ce document (OpenBao, compte `poc-vex`). `renouveler.sh` rangerait la copie signée et son journal sous
  `renouvellement-vex/`. À rejouer sur son banc avant de demander l'accord de signature.
- `renouveler.sh signer <chemin du document> 3926af2cfce7d36d` accepte ce document par son chemin (lu dans le code, non joué avec lui) ; il a servi pour de vrai le 29/12. Il lit
  les mots de passe de `proprietaire` et de `poc-vex`, et exige les VM allumées et OpenBao descellé.

### Énoncés validés par le propriétaire (« Oui, les 5 énoncés », écrit à 2026-12-30T20:31:11Z)

Le document `3926af2c` est validé tel quel, chemin du journal compris. Cela n'accorde pas la signature, demandée à part.

**Prédictions pour la chaîne complète, avant la répétition** (OpenBao 2.7.2 jetable, version du cluster ; Zot jetable avec le vrai `zot.json` et des comptes jetables ;
vrai `renouveler.sh signer`, inchangé) :

| # | Prédiction |
|---|---|
| V-7 | Sans `ACCORD`, ou avec une autre empreinte : rien n'est signé ni publié |
| V-8 | Avec `3926af2cfce7d36d` : 13 contrôles, 0 écart ; 0 énoncé publié avant, 5 après ; session d'OpenBao révoquée ; la copie signée ne diffère du document que par ses dates |
| V-9 | Audit d'OpenBao : une connexion, une signature par la clé `vex` ; Zot : un seul manifeste écrit par `poc-vex`, dans `builds/vex/sample-app` |
| V-10 | Aucun mot de passe ni jeton du banc dans les sorties ; une fuite injectée est vue |

**Résultats (écrits à 2026-12-30T20:32:47Z)** : [répétition de la signature](resultats/repetition-signature-vex.log), 13 contrôles, 0 écart. V-7, V-8 et V-10 tenues ; V-9 tenue après une
correction du banc. Au [premier passage](resultats/repetition-signature-vex-passage1.log), une révocation de trop était comptée : celle du premier jeton racine, que le serveur de
développement révoque lui-même en démarrant. Les deux sont maintenant comptées à part. `renouveler.sh` n'a pas changé.

**Déroulé de la signature**, sur accord (`$P` : la principale ; `$D` : le chemin absolu de ce dossier) :

1. `banc/allumer_vm.sh` ; aucune VM allumée au départ, donc hors du rejeu de caddy de l'autre session, et hors des scans planifiés (après 16:00, avant 09:30 UTC) ;
2. `ACCORD='…' mise -C $P exec -- bash $D/../banc/tekton_cluster.sh reprise` : clé de descellement et jeton root lus ;
3. `ACCORD='…' mise -C $P exec -- bash $D/../renouvellement-vex/renouveler.sh signer $D/vex/documents/sample-app-96f729be.json 3926af2cfce7d36d` : mots de passe de
   `proprietaire` et de `poc-vex` lus ; journal et copie signée rangés sous `renouvellement-vex/`, puis copiés ici ;
4. `DEPUIS=<epoch d'avant 3> bash $D/vex/lire-traces.sh` : `controle.key` lue ; ce script n'a pas été joué ;
5. en lecture seule : `juger-porte.sh` sur `f5e6bcb0` et `96f729be` avec la liste posée, et les alertes de Prometheus ; puis extinction.

**Restera après, définitivement** : un VEX signé dans `builds/vex/sample-app`, attaché à `96f729be`. Aucun scan n'est lancé : le VEX ne comptera qu'au prochain scan de cette
image. L'image en service ne change pas.

**Non éprouvé** : le vrai `kubectl port-forward` et les vrais comptes avec ce document (ils ont servi le 29/12), et la lecture des traces.

### Signature du VEX accordée (« Oui »), prédictions écrites à 2026-12-30T20:48:15Z, avant la signature

- **V-11** : `renouveler.sh signer` donne 13 contrôles, 0 écart, 0 énoncé publié avant et 5 après ; `lire-traces.sh`, 5 contrôles, 0 écart.
- **C-8** : la liste posée est celle du dépôt (`298a3dac`) ; `ec` n'oppose plus aucun refus à `96f729be` avec elle, ni à `f5e6bcb0` ; un autre commit annoncé reste refusé.
  `juger-porte.sh` attendait le refus d'avant la pose : attendu changé ici, avant la mesure.

### VEX de `96f729be` signé et publié le 30/12/2026 (écrit à 2026-12-30T20:54:59Z)

VM allumées à 20:48:07Z, éteintes (constaté à 20:54:37Z).

| Étape | Journal | Contrôles |
|---|---|---|
| allumage, reprise | [allumage](resultats/vex-allumage.log), [reprise](resultats/vex-reprise.log) | 2, 0 écart |
| signature et publication | [signature](resultats/signer-vex.log) | 13, 0 écart |
| traces dans Loki | [loki](resultats/vex-loki.log) | 5, 0 écart |
| porte jouée depuis l'hôte, liste posée | [porte](resultats/juger-porte-liste-posee.log) | 8, 0 écart |

- **VEX** : `builds/vex/sample-app@sha256:7f8bd8bf…`, daté 20:52:30Z, échéance 29/01/2027 20:52:30Z, 5 énoncés relus et vérifiés. [Copie signée](vex/signes/sample-app-96f729be.json),
  identique au document validé, dates à part (journal et copie déplacés de `renouvellement-vex/`, où le script les range).
- **V-11** tenue. **C-8** tenue : liste posée = liste du dépôt (`298a3dac`) ; aucun refus pour `96f729be` ni `f5e6bcb0` ; un autre commit reste refusé. Le scan et le VEX ne sont pas
  jugés par cet essai.
- **Alertes** ([relevé](resultats/vex-alertes.log)) : relues depuis 14:00Z, donc pendant I5 et autour du scan : toutes « en attente », aucune déclenchée. `ScanEnRetard` est en attente depuis cet
  allumage : dernier scan des artefacts en service vieux de 27 h, pour un seuil de 26 h. Notre scan de `96f729be` n'y a pas compté, comme prévu.
- **Job du scan ponctuel** : effacé par Kubernetes, constaté à cet allumage.
- **Place sur `sc-build`** : 4 992 Mio libres, après la construction de caddy par l'autre session. Le seuil de purge du nœud est à 4 505.

**Non vérifié** : que le scanner retient ce VEX dans un vrai scan de cette image (vu à sec seulement, V-6). Il faut un scan neuf, donc la bascule ou un second scan ponctuel.

L'image en service ne change pas.

## Bascule, préparée à sec (prédictions écrites à 2026-12-30T20:56:48Z, avant le script)

Deux parties, dans l'ordre de la 07c (le scan d'abord, le gabarit ensuite), chacune sur accord :

| Partie | Ce qui change | Outil |
|---|---|---|
| **A, scans** | cible du CronJob `scan/scan-sample-app`, un passage lancé aussitôt, puis `SCANS` de `fraicheur-scan` et de `entrees-scan` sur `sc-stockage` | `basculer-scan.sh`, ici (modèle : `07d/scan-go-4.sh`) |
| **B, construction** | gabarit `declencheurs/sample-app` vers la pipeline `e6ad9386` ; `preuves.sh bascule` purge un PipelineRun et reconstruit deux fois | `preuves.sh bascule` (08), voir plus bas |

La partie A seule est utile : elle donne le premier vrai scan qui tient compte du VEX. **Son prix** : `f5e6bcb0`, encore produite par le gabarit en service, n'est plus scannée ;
son dernier scan date du 29/12, la porte la refusera donc à partir du 05/01/2027 si la partie B n'est pas faite d'ici là. Un retour arrière est prévu dans le script.

| # | Prédiction, partie A |
|---|---|
| B-1 | CronJob : trois valeurs `IMAGE` changées, rien d'autre ; remplacement admis à blanc |
| B-2 | Scan : VEX retenu (1 énoncé vérifié, 1 retenu), 6 vulnérabilités, 0 KEV, 5 écartées, `GO-2026-6824` seule restante. **Condition** : base du jour sans entrée neuve ; sinon c'est un fait à rapporter |
| B-3 | Drop-in de `fraicheur-scan` : une ligne changée, le seul digest de `sample-app` ; horodatage de la série = dernier scan de `96f729be` |
| B-4 | `entrees-scan.sh pose` puis `verif`, inchangés, tirés de la principale : 44 séries, égales au scan relu dans Zot |
| B-5 | Répétition, VM éteintes : sans accord, cible inattendue, VEX absent, run en cours ou unité inattendue, rien n'est écrit ; le retour arrière redonne l'état de départ |

### Partie A : répétée à sec (note de 2026-12-30T20:58:29Z)

[`basculer-scan.sh`](basculer-scan.sh) et sa [`répétition`](repetition-bascule-scan.sh), VM du cluster éteintes : [passage 1](resultats/repetition-bascule-scan-passage1.log), 24 contrôles, 0 écart,
mais la fin de l'étape `entrees` s'y affichait « verif » (variable de boucle réutilisée, sans effet sur les contrôles). Corrigé : [passage 2](resultats/repetition-bascule-scan-passage2.log), 24/0.
Après relecture, ssh ignore l'agent de clés de l'hôte, comme dans les modèles, et le script écrit lui-même un journal neuf : [passage 3](resultats/repetition-bascule-scan-passage3.log), 25 contrôles,
1 écart, faute du banc (il attendait 10 lancements de `cible`, il y en a 11). Attendu corrigé après la mesure, puis [passage 4](resultats/repetition-bascule-scan.log) : **25 contrôles, 0 écart**. Le vrai drop-in (copie locale de la pose du 30/11) a la forme attendue : une ligne change.

- **B-5 tenue à sec** pour les refus (accord, délai, scan en cours, VEX absent, cible ou unité inattendue : aucune écriture) et pour le retour arrière (état de départ retrouvé).
- **B-1 à B-4 restent à mesurer** : cluster, Zot, sudo et systemd étaient de papier, et `entrees-scan.sh` un bouchon. Que le vrai scanner retienne le VEX n'est donc pas encore montré.
- Déroulé réel, sur accord : allumer et desceller ; `releve cible`, puis `fraicheur entrees` ; lire les traces ; éteindre. Secrets lus, jamais affichés : clé de descellement et jeton
  d'OpenBao, clé ssh de `sc-stockage` (avec sudo), `grafana-auditeur.password` (`verif`), `controle.key` (traces).
- `entrees-scan.sh` crée puis vide son dossier `~/.cache/supply-chain-poc/07a/entrees-scan` (absent aujourd'hui) : à nommer dans la demande.
- **Réserve d'audit** : le remplacement du CronJob ne laisse aucune trace dans Loki. Seule trace : le journal `resultats/bascule-scan-*.log`, à commiter. Le Job de scan, lui, écrit dans Loki.
- **Après un `retour`**, `cible` refuse de rejouer tant que `~/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/bascule-scan` existe : renommer ce dossier (il garde l'état d'avant), ne pas l'effacer.
- **Dérive possible entre A et I8** : la principale épingle encore `f5e6bcb0` (`07a/plateforme.sh:96`, `06/s6a.sh:55`). Reposer les scans par ces scripts ramènerait l'ancienne cible sans alerte.

### Partie B : ce que la lecture de `preuves.sh bascule` montre (rien d'écrit)

| Point lu | Conséquence |
|---|---|
| `APP` vient de `APP_REEL` s'il est donné (ligne 134) | appeler avec `APP_REEL=sha256:96f729be…` ; sinon l'étape attend `f5e6bcb0` |
| la pipeline est lue dans `08/travail/construction/pipeline.ref` (lignes 2225-2226), qui vaut `2f0961fe` | ce fichier du cache est à porter à `e6ad9386`, sur accord ; `preuves.sh` le relit aussi lignes 2984, 3091 et 3140 |
| le PipelineRun `sample-app-<tête>` est purgé deux fois et reconstruit par les deux chemins | deux constructions sur `sc-build`, quatre enveloppes de plus dans Zot ; disque à relire avant (4 992 Mio libres le 30/12) |
| `j7-sample-app` sert de forme de référence (bundle masqué) | présent et inchangé exigé |
| la porte juge le scan de l'image | partie A d'abord |
| VSA de I7 | **pas un préalable** : le 24/11, sans aucune VSA de `f5e6bcb0`, la porte a rendu « true » par les deux chemins (`07c/resultats/preuves-bascule.log`, lignes 59 et 90) |
| lit `forgejo-admin.token` (ligne 334) | à nommer dans la demande |

À ne pas lancer avant la fin du rejeu de caddy, ni sans relire ce tableau contre la version de `preuves.sh` du jour.

### Partie A : accord reçu, en attente (note de 2026-12-30T21:06:53Z)

Accord du propriétaire, mot pour mot : « Oui, après la fin du rejeu de caddy ». Il porte sur la question de 21:00 UTC : allumer les trois VM, desceller OpenBao, basculer le scan planifié,
lancer un scan (écrit dans Zot), modifier avec sudo les deux services de suivi de `sc-stockage`, lire les traces, éteindre. Rien n'est lancé avant le message de fin de l'autre session.

### Partie B : prédictions (écrites à 2026-12-30T21:06:53Z, avant le script)

`basculer-construction.sh` n'imite pas `preuves.sh bascule` : il l'appelle, tiré de la principale, avec `APP_REEL=sha256:96f729be…` et `RESULTATS` vers un dossier à lui.

| # | Prédiction, partie B |
|---|---|
| B-6 | Relevé préalable, sans écriture : gabarit en service = `pipeline.ref` = `2f0961fe` ; pipeline neuve `e6ad9386` dans Zot ; un scan de `96f729be` retenant le VEX (partie A faite) ; `j7-sample-app` présent ; place sur `sc-build` suffisante pour **deux** constructions |
| B-7 | `preuves.sh bascule` : code 0, aucun « KO » ; les deux chemins produisent `96f729be` ; quatre enveloppes de plus ; verdict « true » |
| B-8 | Après : gabarit et `pipeline.ref` = `e6ad9386`, rattrapage repris |
| B-9 | Répétition, VM éteintes : sans accord, partie A non faite, gabarit inattendu ou place insuffisante, rien n'est écrit ; échec de `preuves.sh` : signalé, rien n'est défait tout seul ; `retour` remet l'ancien gabarit et l'ancien `pipeline.ref` |

**Place** : 4 992 Mio libres le 30/12 pour un seuil de purge à 4 505. Une construction a été comptée 600 Mio (I5) ; B-6 a donc de bonnes chances d'échouer en l'état. À mesurer pendant la partie A, en lecture.

### Partie B : répétée à sec (note de 2026-12-30T21:08:16Z)

[`basculer-construction.sh`](basculer-construction.sh), [`répétition`](repetition-bascule-construction.sh), [passage 1](resultats/repetition-bascule-construction-passage1.log), 23 contrôles, 0 écart, **mais un défaut réel lui échappait** :
`preuves.sh` était tiré par `git archive`, or `commun.sh` (ligne 4) demande la racine d'un dépôt git. La vraie étape se serait arrêtée juste après l'écriture de `pipeline.ref`. Vu en chargeant
le vrai script hors de git. Corrigé : clone local jetable, et chargement du vrai `preuves.sh` essayé avant toute écriture. [Passage 2](resultats/repetition-bascule-construction.log) :
**24 contrôles, 0 écart**. La partie A n'a pas ce défaut : `entrees-scan.sh` ne lit que son propre dossier `systemd/`.

- **B-9 tenue à sec** : les refus prévus, tous sans aucune écriture, échec de `preuves.sh` signalé sans rien défaire, `retour` rend l'état de départ.
- **B-6 à B-8 restent à mesurer.** L'étape `bascule` de `preuves.sh` était un bouchon : la répétition ne dit rien de la vraie construction, ni des « anomalies » que l'étape relève au départ et qui l'arrêtent.
- **Place** : la construction du 30/12 n'a pris que 78 Mio (5 401 puis 5 323 libres). Les 600 Mio restent une marge pour chacune des deux, faites l'une après l'autre. Avec 4 992 Mio libres,
  le relevé refuse ; il en faut 5 105. Rien n'est à purger sans accord ; mesurer d'abord pendant la partie A.
- La partie A n'attend pas la partie B, mais la B exige un scan de `96f729be` de six jours au plus.

### Partie A : faite le 30/12/2026 (note de 2026-12-30T22:20:16Z)

| Étape | Journal | Résultat |
|---|---|---|
| allumage 22:01:11Z, reprise | [allumage](resultats/bascule-scan-allumage.log), [reprise](resultats/bascule-scan-reprise.log) | 2, 0 écart |
| relevé seul | [relevé](resultats/bascule-scan-releve.log) | 12, 0 écart |
| `cible fraicheur entrees`, 22:13:52 à 22:18:01Z | [journal](resultats/bascule-scan-cible-fraicheur-entrees.log) | 29, **1 écart**, sur le deb (plus bas) |
| écriture dans Zot, lue dans Loki | [loki](resultats/bascule-scan-loki.log) | 1, 0 écart |
| unités, alertes, Jobs, extinction 22:19:58Z | [état](resultats/bascule-scan-etat.log) | relevé |

- **B-1 tenue** : trois `IMAGE` changées, spec relue identique au rendu.
- **B-2 tenue** : VEX vérifié et **retenu par le vrai scanner**, 6 entrées, 5 écartées, 0 KEV, seule `GO-2026-6824` reste. Scan `builds/scan/sample-app@412cd9e3…`, publié à 22:16:43Z.
- **B-3 tenue** : une ligne changée ; horodatage de la série = dernier scan de `96f729be`.
- **B-4 tenue pour l'image, en écart pour le deb.** 44 séries, égales au scan relu. Mais `verif` compte les lignes de Loki **sur 24 h**, et le dernier scan du deb date du 29/12 à 17:31Z : 0 ligne au lieu de 11,
  0 document au lieu de 2. [Relu sur 72 h](resultats/bascule-scan-ecart-deb.log) : les 11 lignes et les 2 documents y sont, émis le 29/12 à 17:46:02Z. Ni la bascule ni le deb ne sont en cause ; je n'avais pas prévu
  cette limite de `verif`. L'écart a arrêté l'étape avant son dernier contrôle (`SCANS` de `entrees-scan`), lu à part : `96f729be` et `17cc214b`, conforme.
- **Alertes déclenchées** à l'extinction : `ScanEnRetard` du deb (temps VM éteintes) et `MiroirEnRetard`. Celle de l'image n'y est plus.
- **`f5e6bcb0`, encore produite par le gabarit en service, n'est plus scannée** : dernier scan le 29/12 à 17:28:41Z, refusée par la porte après le 05/01/2027 à cette heure.
- **Place sur `sc-build`** : 4 990 Mio libres ; il en manque 115 pour la partie B. Les volumes d'anciennes exécutions occupent 9 068 Mio, dont 76 pour `go-1-26-12-sample-app-1` (cette session).

### Partie B : libérer la place (prédictions écrites à 2026-12-30T22:24:02Z, avant le code)

Étape `liberer` ajoutée à `basculer-construction.sh`, sur accord. Elle supprime trois exécutions terminées et leurs volumes : `go-1-26-12-sample-app-1` (76 Mio, cette session, I5),
`j7-sample-app-etiquette` et `j7-sample-app-sans-kata` (74 Mio chacune, témoins du 01/12, l'une annulée et l'autre refusée **exprès**, **non créées par cette session**). Seul `construction.sh` les cite, et il
les purge avant de les refaire. Ce qui reste : leurs journaux dans git et Loki, la provenance signée de l'image dans Zot, une copie de chaque objet gardée hors de git.

| # | Prédiction |
|---|---|
| B-10 | trois exécutions supprimées avec leurs tâches et leurs trois volumes, aucune autre ; 224 Mio rendus, soit environ 5 214 libres pour 5 105 exigés |
| B-11 | répétition : sans accord, exécution encore en cours ou volume d'un autre propriétaire, rien n'est supprimé |

**Pourquoi pas une marge plus basse** : I5 n'a pris que 78 Mio et l'étape rend d'abord 76 Mio (volume de `sample-app-6391…`), mais le pic n'a jamais été mesuré, et la marge de 600 Mio est aussi celle de l'autre session.

**Libération répétée à sec (note de 2026-12-30T22:36:36Z)** : [passage 3](resultats/repetition-bascule-construction.log), **31 contrôles, 0 écart** ([passage 2](resultats/repetition-bascule-construction-passage2.log)
sans l'étape `liberer`). B-11 tenue à sec ; B-10 à mesurer. L'autre session dit que les briques 16 et 21 n'utilisent aucune des trois exécutions. Rien n'est supprimé.

Déroulé réel, sur accord : allumer et desceller ; `liberer` ; `releve` ; `basculer` dix minutes après Cilium prêt ; lire les écritures dans Zot ; éteindre. À nommer dans la demande :
suppression définitive des trois exécutions ; run `sample-app-6391…` supprimé et reconstruit deux fois (écrit dans Zot) ; gabarit remplacé ; Jobs `porte-ba-*` ; écritures sous
`~/.cache/supply-chain-poc/08/travail` (`construction/pipeline.ref`, `preuves/`) ; sudo en lecture sur `sc-stockage` ; secrets lus, jamais affichés : descellement et jeton d'OpenBao, clé ssh, `forgejo-admin.token`, `controle.key`.

### Partie B : faite le 30/12/2026 (note de 2026-12-30T22:57:03Z)

Accord du propriétaire, mot pour mot : « Oui » (allumer, desceller, supprimer définitivement les trois exécutions et leurs volumes, basculer la construction avec ses deux reconstructions, lire les traces, éteindre).

| Étape | Journal | Résultat |
|---|---|---|
| allumage 22:37:11Z, reprise | [allumage](resultats/bascule-construction-allumage.log), [reprise](resultats/bascule-construction-reprise.log) | 2, 0 écart |
| `liberer` | [journal](resultats/bascule-construction-liberer.log) | 8, 0 écart |
| `releve` | [journal](resultats/bascule-construction-releve.log) | 8, 0 écart |
| `basculer`, 22:50:12 à 22:54:38Z | [journal](resultats/bascule-construction-basculer.log) | 13, 0 écart ; `preuves.sh` code 0, aucun « KO » |
| traces dans Loki, attendus écrits avant | [loki](resultats/bascule-construction-loki.log) | 2, 0 écart |
| état, extinction 22:56:36Z | [état](resultats/bascule-construction-etat.log) | relevé |

- **B-6, B-7, B-8 et B-10 tenues.** Les deux chemins (webhook de Forgejo, rattrapage) construisent `96f729be`, prédite avant toute construction ; enveloppes 2 → 6, toutes horodatées ; 224 Mio rendus (4 987 → 5 211).
- **En service depuis 22:50Z** : gabarit `declencheurs/sample-app` → pipeline `e6ad9386`, donc tâche `construire-image@d55772f7` et image de build `c0499d43`. `pipeline.ref` du cache suit.
- **La porte n'est pas entièrement satisfaite.** `ec`, l'horodatage et le scan acceptent l'image ; le **contrôle 6 refuse** : aucune VSA de `96f729be`. Les Jobs `porte-ba-*` finissent donc en échec par leur
  seul conteneur `vsa`, comme le 24/11 pour `f5e6bcb0`. Les phrases « la porte admet `96f729be` » écrites plus haut ne valent que pour `ec`. C'est l'objet de I7.
- **L'échéance du 05/01/2027 tombe** pour la construction. Le scan de `96f729be` vaut jusqu'au 06/01/2027 vers 22:16Z ; le scan planifié ne le renouvelle que si les VM sont allumées à 09:30 UTC.
- **Jusqu'à I8**, les scripts de la principale épinglent encore `f5e6bcb0` et `8c11e856` : les rejouer ramènerait l'ancien état.
- Bruit vu et non traité : `grep` signale un journal d'audit de l'API du 25/12 « binaire » ; le compte cherché a été trouvé.
- À garder : `~/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/bascule-construction` (lu par `retour`) et `bascule-construction-liberation` (description des objets supprimés).

## I7 : rejeu indépendant de `96f729be` et VSA (préparé à sec, note de 2026-12-30T23:20:49Z)

But : lever le refus du contrôle 6. Le travail est celui de [replay.sh](../../../bricks/10-independent-replay/replay.sh) (brique 10), non modifié, tiré du commit poussé
`214d44c2` dans un clone jetable. `rejeu-independant.sh` l'entoure : valeurs, contrôles, ordre des étapes. Politique inchangée (`6c44219`, sha256 `143c6227…`).

**Provenance rejouée** : `3e0745a8-7bf4-4ad5-9031-51ef4cb669c8`, la construction dédiée (I5), finie le 30/12/2026 à 14:30:52Z, comme J7 le 24/11. **Au plus tôt : le 31/12/2026 à 14:30:52Z.**
`0aadd60f` (dernière construction de la bascule) ferait attendre 22:53:41Z sans rien changer pour la porte : le contrôle 6 ne lie la VSA qu'au digest de l'image.

### Vérifié à sec
- `verifier_entrees.py`, `rebuild.sh` et `vsa.py` du commit poussé ont les sha256 inscrits dans la VSA de `f5e6bcb0` ; `ls-remote` rend bien `214d44c2`.
- La tâche signée `d55772f7` passe dans les expressions du vérificateur : Dockerfile `d56985c1` (inchangé), options de `buildctl`, options de `go build`.
- `outils/entrees.py` sur l'attestation gardée de I5 rend les quatre entrées ci-dessous.
- L'archive Go 1.26.12 est déjà là, sha256 et signature de Google vérifiés le 29/12 : aucun téléchargement.
- Non vérifié à sec : que `go/VERSION` est dans la première couche de `c0499d43`, seule lue par le vérificateur. R3 le dira.

### Pièges trouvés
- `replay.sh` ne passe pas l'image à la porte : sans `APP_REEL`, `porte_avant` et `porte_apres` jugeraient `f5e6bcb0` et rendraient « même verdict ». Le pilote l'exporte et relit l'image dans le journal.
- `porte_apres` ne compare pas le contrôle 6. Le pilote le contrôle lui-même.
- Dans un clone, la garde « HEAD poussé » lit les branches locales. Le pilote lit le suivi local d'`origin`. (`ls-remote` a été joué trois fois pendant la préparation, puis retiré : requête externe inutile.)

### Prédictions
| N° | Étape | Prédiction |
|---|---|---|
| R-1 | R2, outils de `sc-replay` | 5 empreintes OK ; `go1.26.12 linux/amd64` |
| R-2 | R3, transport | 6 bundles horodatés ; 4 entrées : `construire-image@d55772f7`, `builder-go-voie-d@c0499d43`, fermeture `74c265e7`, web-dist `47f72275` |
| R-3 | R3, vérification dans la VM | 6 bundles sur 6, commit `6391fd43`, `finishedOn` 2026-12-30T14:30:52Z, 0 KO |
| R-4 | R4, reconstruction lien coupé 1 200 s | `PASSED`, image `96f729be`, les deux binaires `4545963a` ; rien émis par la VM. Digest de l'image de build du domaine : relevé, non prédit |
| R-5 | R5, énoncé et signature | un seul bundle pour l'invocation ; outils et politique aux sha256 de la VSA précédente ; `go1.26.12` ; clé du domaine inchangée |
| R-6 | porte avant | `true`, horodatage `ok`, contrôle 6 `refus`, 0 VSA sur 0 |
| R-7 | porte après | même verdict, contrôle 6 **`ok`, 1 VSA sur 1** |
| R-8 | lecture croisée | 10 OK : clé de Chains refusée sur la VSA, clé de VSA refusée sur la provenance |
| R-9 | Loki | un seul manifeste écrit sous `builds/vsa/sample-app`, par `poc-replay` |

### Déroulé, sur accord
1. `sc-stockage` et `sc-replay` seules : archive Go copiée dans `~/.cache/supply-chain-poc/10`, Go 1.26.11 remplacé dans `sc-replay`, R3. Possible avant 14:30:52Z.
2. `sc-replay` seule, à partir de 14:30:52Z : R4 (environ 21 min), puis VSA signée dans la VM. Extinction. *(Corrigé le 31/12 : `sc-stockage` allumée aussi, jusqu'à la coupure du lien ; voir « Joué le 31/12 ».)*
3. Les trois VM, après 16:00 UTC (aucun scan planifié en attente ; OpenBao reste scellé : `porte-job.yaml` n'en dépend pas à la lecture, non mesuré) : porte avant, VSA poussée dans Zot **définitivement** (compte `poc-replay`), porte après, lectures, Loki. Extinction.

Énoncé, bundle et manifeste de la VSA sont commités aussitôt : I8 en a besoin (défauts de `replay.sh`, `rejeu.sh:256`).

### Préparé et répété à sec (note de 2026-12-30T23:27:19Z)
- [rejeu-independant.sh](rejeu-independant.sh), étape `hote` : [12 contrôles, 0 écart](resultats/rejeu-hote.log), dont le chargement réel de `replay.sh` et de `preuves.sh`, et le refus réel de `replay.sh` avant 24 h.
- [Répétition](resultats/repetition-rejeu.log) : 23 cas, 0 écart. Un faux `replay.sh` rend les vrais journaux de novembre portés aux valeurs neuves : elle éprouve les contrôles du pilote, pas le rejeu lui-même.
- [allumer_rejeu.sh](../banc/allumer_rejeu.sh) : allume `sc-replay`, avec ou sans Zot, et n'éteint que ce qu'il a allumé. Jamais joué sur les vraies VM.
- Retouché après relecture, puis tout rejoué : `ls-remote` retiré, place dans `sc-replay` contrôlée, extinction ajoutée.

**Ce que l'étape 1 change** : réseau libvirt `supply-chain-replay` démarré (rendu inactif à la fin) ; fichiers sous `~/.cache/supply-chain-poc/10` (`telechargements`, `travail`) ; dans `sc-replay`, avec sudo,
BuildKit, runc, cosign et oras réinstallés aux mêmes versions et Go 1.26.11 remplacé par 1.26.12 ; `/home/replay/r3` réécrit. L'étape 2 réécrit `r4`, `r5` et `/var/lib/replay-buildkit`.
Aucune autre brique n'emploie ces dossiers (cherché dans les scripts de la principale). `caddyrv` et `vsa` (clé du domaine) ne sont pas modifiés.

**Go 1.26.11 à remettre au besoin** : un nouveau rejeu de caddy l'exige dans `/usr/local/go` (`verifier_image.py:159`). L'archive reste dans `10/telechargements`.

**R4 se lance en arrière-plan** (1 200 s lien coupé). S'il est interrompu : `virsh domif-getlink`, lien remis par `domif-setlink … up`, unité `replay-r4` arrêtée dans la VM, journal renommé en `-1`, puis nouvelle demande.

### Joué le 31/12, accord « Oui » (étapes 1 et 2)
| Étape | Journal | Résultat |
|---|---|---|
| allumage 09:21:30Z, `entrees` 09:21:49 à 09:22:02Z, `sc-stockage` éteinte à 09:22:46Z | [entrées](resultats/rejeu-entrees.log) | 10 contrôles, 0 écart : R-1, R-2, R-3 tenues |
| `rebuild`, 14:31:40Z | [première tentative](resultats/rejeu-rebuild-vsa-1.log), [r4-rebuild-1](resultats/rejeu-96f729be/r4-rebuild-1.log) | **arrêt avant toute reconstruction** : Zot injoignable |

- **Faute du déroulé, pas du rejeu** : `transporter_r4` (`replay.sh:361`) copie la tâche `preparer-entrees` depuis Zot au début de `rebuild`, avant de couper le lien. L'étape 2 (« `sc-replay` seule ») était donc fausse, et la
  répétition ne pouvait pas le voir : son `replay.sh` était un bouchon. La VM n'a pas été touchée (`r4` y datait encore du 25/11), aucune unité lancée, aucun lien coupé.
- **Reprise sous le même accord**, qui nomme l'allumage de `sc-stockage` pour ce rejeu : rallumée à 14:32:38Z, lue seulement, éteinte à 14:33:13Z, juste après la coupure du lien de `sc-replay` (14:33:06Z).
- **À retenir pour un autre rejeu** : garder `sc-stockage` allumée jusqu'à la ligne « lien coupé ».

| Étape rejouée | Journal | Résultat |
|---|---|---|
| `rebuild`, 14:33:04 à 14:53:07Z | [pilote](resultats/rejeu-rebuild-vsa.log), [r4](resultats/rejeu-96f729be/r4-rebuild.log) | 5 contrôles, 0 écart |
| `vsa`, 14:53:07 à 14:53:09Z | [r5](resultats/rejeu-96f729be/r5-vsa.log) | 5 contrôles, 0 écart |

- **R-4 tenue** : `PASSED`. Image reconstruite dans `sc-replay` = `96f729be…` au bit près ; binaire de l'image et binaire du `go build` direct = `4545963a…`. Reconstruction finie à 14:34:15Z, lien rétabli à 14:53:06Z,
  compteurs d'émission de la VM inchangés entre les deux (13 976 paquets). Image de build du domaine, relevée : `857a7770…`.
- **R-5 tenue** : [énoncé](resultats/rejeu-96f729be/r5-vsa-enonce.json) (`58ce21e1…`) et [bundle](resultats/rejeu-96f729be/r5-vsa.bundle.json) (`a4d87ac0…`), signés par la clé du domaine, qui n'est pas sortie de la VM ; vérifiés aussi
  sur l'hôte avec la clé publique du dépôt. Niveaux : `SLSA_BUILD_LEVEL_3`, `POC_REPLAY_BIT_IDENTIQUE`.
- **Pas encore publiée** : la VSA n'est que dans git. Le contrôle 6 de la porte refuse toujours `96f729be`. R-6 à R-9 restent à mesurer (étape 3, second accord).
- `sc-replay` éteinte, réseau `supply-chain-replay` inactif. Go 1.26.12 y reste installé.
- **Étape 3 relue dans le vrai code** (`politique.sh:1333`, `preuves.sh:2853`), après l'erreur ci-dessus : elle ne lit ni OpenBao ni aucun secret, sauf `zot-poc-replay.password` à la publication et `controle.key` pour Loki.
  Elle supprime et recrée les Jobs `porte-reelle-avant` et `porte-reelle-apres`. Limite d'affichage : `referrers()` compte les VSA d'`APP_DIGEST` (`f5e6bcb0`), pas de `96f729be` ; le pilote compte celles de `96f729be` lui-même (`vsa_zot`).

### Étape 3 jouée le 31/12, accord « Oui » : VSA publiée
| Étape | Journal | Résultat |
|---|---|---|
| allumage 16:01:20Z, OpenBao resté scellé | [allumage](resultats/rejeu-publication-allumage.log) | 3 nœuds, Cilium, Alloy relancé |
| `porte`, 16:04:19 à 16:04:37Z | [porte](resultats/rejeu-porte.log) | 5 contrôles, 0 écart |
| `pousser`, 16:04:48 à 16:05:08Z | [publication](resultats/rejeu-pousser.log) | 9 contrôles, 0 écart |
| `loki`, 16:05:09Z | [loki](resultats/rejeu-loki.log) | 1 contrôle, 0 écart |
| extinction, finie à 16:07:15Z | [extinction](resultats/rejeu-publication-extinction.log) | aucune VM allumée |

- **R-6 tenue** : avant, `ec` et horodatage acceptent, contrôle 6 en `refus`, 0 VSA sur 0.
- **R-7 tenue** : après, même verdict de `ec`, **contrôle 6 `ok`, 1 VSA sur 1**. La porte accepte donc `96f729be` sur ses quatre contrôles (`ec`, horodatage, VSA, scan).
- **R-8 tenue** (10 lectures, clés croisées refusées) ; **R-9 tenue** : un seul manifeste écrit, `builds/vsa/sample-app@627ef3ee…`, par `poc-replay` à 16:04:52Z.
- **Mesuré** : la porte juge avec OpenBao scellé. Le [manifeste](resultats/rejeu-96f729be/r5-vsa-manifeste.json) existe, I8 peut donc être préparée en entier.
- L'allumage prévu à 16:00:30Z manquait de mémoire à 15:15Z (constructions en échec d'une autre session, arrêtées par elle) ; réglé avant l'heure.

## I8 : épinglages de la principale, préparation à sec (prédictions écrites à 2026-12-31T09:24:43Z, avant le script)

But : que les scripts de la principale désignent `96f729be` au lieu de `f5e6bcb0`. Rien n'est écrit sur la principale : `preparer-i8.sh` construit un seul correctif dans un clone jetable.

### Trouvé à la lecture
- **`replay.sh:363`, `FIN_BUILD`** : oublié par `epingler.py`. Avec la date du 24/11 par défaut, la garde des 24 h laisserait passer une reconstruction trop proche de la construction.
- **Deux copies à faire sur l'hôte**, sinon `entrees-hote.sh` et `voie-d.sh` s'arrêtent : le module `toolchain@v0.0.1-go1.26.12.linux-amd64` dans `outils/gomodcache` (il n'est que dans `telecharge/`), et le layout de `reference/` vers `w/b04-1.26.12/app-layout`.
- **`controle6` de `preuves.sh` ne change pas** : `$n` y est le nombre de VSA lues dans Zot, pas une constante (1 pour `96f729be`).
- **La VSA** : `rejeu.sh:256` la repousse depuis `10/resultats/<image>` et la compare au manifeste archivé, qui n'existe qu'après la poussée dans Zot. I8 s'applique donc après l'étape 3 de I7.
- **`dates-git.tsv` vient après** : `releve-dates.py` lit Zot et l'historique git de la principale ; à relancer une fois I8 commitée, `sc-stockage` allumée. `releve-zot.sh` attend dès I8 les attestations de `96f729be`.
- **caddy** : après I8, un rejeu de zéro ne referait plus l'image de build `8c11e856`. Le choix revient au propriétaire et à l'autre session ; I8 ne le règle pas.
- `redemarrer.sh:27` cite encore `3a7ca1b1` : antérieur à ce passage, laissé et signalé.

### Prédictions
| N° | Objet | Prédiction |
|---|---|---|
| E-1 | Trois correctifs enchaînés sur la tête de la principale (`epingler.py`, `correctif-liste.py`, `completer-i8.py`) | s'appliquent ; 24 remplacements sur 25 pour le premier (le deb attend) |
| E-2 | Liste revue | une référence de plus (`publier-essai@ec4b9a4b`, en premier sous sa clé), aucune retirée ; tests de la porte tous passés |
| E-3 | Signatures versionnées contre gabarits rendus (`construction.sh:168`, `politique.sh:523`) | les deux passent après, et échouent si l'on garde l'ancien fichier signé |
| E-4 | `entrees-hote.sh` du clone, sur l'hôte tel quel | 2 écarts de plus qu'avant le correctif : l'image et la chaîne Go de la voie D |
| E-5 | `entrees-hote.sh` du clone, avec les deux copies simulées par des liens | aucun écart de plus qu'avant le correctif |
| E-6 | Anciennes valeurs dans le code vivant (hors commentaires) des briques 08, 10, 07a, 06 | aucune, sauf la liste revue, le VEX de `f5e6bcb0` et `releve-zot.sh` |
| E-7 | Sans la VSA archivée | correctif refusé, motif « VSA absente » ; avec `--essai`, produit et marqué incomplet |
| E-8 | Fichiers touchés | que des fichiers sous `poc/` et `mise.toml` ; README de la 01 jamais touché |

### Résultats de la préparation (écrits à 2026-12-31T09:27:23Z)
[Journal](resultats/preparer-i8-essai.log), sur la tête `3c5f3b9a` : 14 contrôles, 0 écart. E-1 à E-5, E-7 et E-8 tenues. Rien n'est appliqué.
- **E-6 corrigée après la mesure** : le premier passage trouvait six lignes dans `adr0004-cvss.sh`, mesure datée du scan de `f5e6bcb0`. À garder telle quelle ; le script l'écarte par son nom.
- La liste revue passe de 33 à 34 références, tests de la porte 39/39. 24 fichiers touchés, aucun supprimé.
- E-5 simule les deux copies par des liens : elle montre que ces deux fichiers suffisent à la garde, pas que le rejeu de zéro réussit.
- **Le correctif de cet essai est incomplet** (sans la VSA) et n'est pas gardé : à refaire après l'étape 3 de I7, sur la tête du jour.

**Déroulé de I8, sur accord** : `preparer-i8.sh` sans `--essai` ; les deux copies sous `~/.cache/supply-chain-poc` ; correctif appliqué et commité sur la principale (autre session prévenue) ; puis,
`sc-stockage` allumée, `releve-zot.sh` et `releve-dates.py ecrire`, et leur commit.

### Correctif complet, à blanc (31/12, 16:07:39 à 16:08:42Z)
[Journal](resultats/preparer-i8-complet-brouillon.log), sur la tête `93be87ee`, VSA comprise : **15 contrôles, 0 écart**, 43 fichiers (dont les pièces de la VSA), liste revue 33 → 34 références, aucune retirée. Rien n'est appliqué.
Le fichier produit est un brouillon (il porte « accord non donné ») : à refaire sur la tête du jour, une fois l'accord reçu.

**caddy, faits lus dans le dépôt** (signalés par l'autre session, vérifiés pour les deux premiers) :
- `rejeu.sh` et `entrees-hote.sh` ne nomment pas caddy : un rejeu de zéro ne le recrée déjà pas aujourd'hui (image, tâches, scan, VSA).
- I8 ajoute une chose : `8c11e856` ne serait plus recréée non plus. Elle est épinglée dans deux fichiers signés de la 21 (`construire-image.signee.yaml:35` et `:76`, `caddy.signee.yaml:32`). Refaire caddy à l'identique demanderait
  de la reconstruire d'abord ; l'archive Go 1.26.11 est gardée pour cela.
- `buildkit.sh:498` (étape `sample_app`) réécrit `08/travail/buildkit/layout/builder`, aujourd'hui `8c11e856`, lu par un banc de la 22 (`taches.sh:41`) : **prévenir l'autre session avant de lancer cette étape**. I8 ne la lance pas.
- Les tâches de caddy (`37f0d395`, `3883ee29`) restent dans la liste revue. L'image de caddy en place n'est pas touchée ; non mesuré après I8.

**Après I8, la liste du dépôt aura une référence de plus que celle du cluster** (`publier-essai@ec4b9a4b`), jusqu'à une pose sous accord. Seuls les essais emploient cette tâche.

**Relu après avis du conseiller (31/12), sans rien lancer** :
- **La re-poussée de la VSA au rejeu de zéro n'est pas gênée par les journaux archivés** : `rejeu.sh:256` pose `JALON=rejeu-<lib>-r5`, un nom à part, alors que `replay.sh` ne refuse qu'un journal du même nom. Le dossier suit celui de
  `f5e6bcb0`, déjà rejoué une fois (`rejeu-go-amont-1-reprise-2-r5-pousser_vsa.log`), sous-dossiers `porte-avant` et `porte-apres` compris. Le sha256 du manifeste archivé est bien `627ef3ee…`. Lu, pas joué pour `96f729be`.
- **E-6 ne couvrait que les briques 08, 10, 07a et 06.** Dans les autres, les anciens digests restent, et I8 n'y touche pas : la 07c et la 07d (mesures et rejeux datés), la 20 (`releve-zot.sh` garde aussi les attentes sur `f5e6bcb0`),
  la 21 et la 22 (caddy, ses bancs et leurs témoins, à l'autre session). Aucun de ces fichiers de la 21 et de la 22 n'est appelé par `rejeu.sh`.

### I8 appliquée le 31/12, accord « Oui, applique »
| Étape | Journal | Résultat |
|---|---|---|
| deux copies sous `~/.cache/supply-chain-poc`, 16:14:06Z | [copies](resultats/i8-copies.log) | arbres identiques, `go1.26.12`, layout `96f729be` ; module 1.26.11 gardé |
| correctif, tête `93be87ee` | [passage 1](resultats/preparer-i8-1.log), [passage 2](resultats/preparer-i8.log) | 15 contrôles ; 1 écart puis 0 |
| commit sur la principale : **`6c9aa077`**, 43 fichiers | [application](resultats/i8-appliquer.log) | arbre égal à celui contrôlé ; garde du rejeu de zéro : 36 entrées, 0 écart |
| relevé de la 20, `sc-stockage` seule, 16:16:44 à 16:18:56Z : **`6973d484`** | `20-kpi/resultats/e1-releve-zot-7.log` (principale) | 19 cas sur 20 ; `dates-git.tsv` : 5 clés, 27 pins, dont 3 neufs |

- **Écart du passage 1, faute du contrôle** : E-4 attendait l'hôte d'avant les copies, déjà faites. Attendu lié depuis à la présence de chaque copie, après la mesure.
- **Écart du relevé, sans lien avec I8** : 2 témoins négatifs au lieu de 4. Ceux de `builds/scan/essai-scan`, écrits le 01/12, ne sont plus dans Zot : ce dépôt relève de la règle de purge de `builds/scan/**` (`zot.json`). Les 8 cas de
  `f5e6bcb0` et `96f729be` sont tenus. L'attendu du script est à revoir (non fait).
- **Pas faits, chacun sur accord** : poser dans le cluster la liste revue (34 références au dépôt, 33 posées) ; poser `dates-git.tsv` sur la VM des indicateurs (`kpi-pose.sh pose`) ; pousser. Le rejeu de zéro avec ces valeurs n'a pas été joué.
