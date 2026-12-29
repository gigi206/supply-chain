# Brique 11 : builder-bootstrap (close le 03/12/2026, avec deux écarts)

Seuil (README racine, ligne 133) : « Toolchain Go StageX reproduite ; images mock et sbuild reconstruites ; **images Tekton, Conforma et Zot reconstruites depuis les sources** (leurs signatures amont ne sont pas vérifiables, voir doc 04 §5) ». Estimation : 1,5 pw (règle des 2× : 3 pw).

## Ouverture

Ouverte le 03/12/2026 sur « Brique 11 (à sec) », verbatim. C'est la réponse du propriétaire, à 2026-12-03T13:14:19Z (heure du message dans le journal de la session, tronquée à la seconde), à la question « Quelle brique de 2c ensuite ? ».

Cette réponse choisit la brique et un **cadrage à sec**, rien de plus. Elle ne vaut :

- ni téléchargement, ni requête externe ;
- ni installation ;
- ni pod, ni Job dans le cluster ;
- ni signature ;
- ni écriture dans le vrai Zot ;
- ni mise en service.

Elle ne tranche aucun des points ouverts plus bas.

Le temps passé est relevé dans [`chrono.tsv`](resultats/chrono.tsv), pour que la règle des 2× puisse être jugée.

## Le seuil à la lettre, face à l'existant (lu, non mesuré ici)

| Seuil | État lu sur cette branche | Source |
|---|---|---|
| Toolchain Go StageX reproduite | **StageX n'est employé nulle part.** Il est « À surveiller, hors chemin critique ». Son dernier relevé porte sur sx2026.09.0 (30/09/2026) : 2 signataires, le minimum ; pas de SBOM ; vérification des signatures *lookaside* « Podman OK, Skopeo KO, Kubernetes inconnu ». Scorecard : n/a (hors GitHub). Le seuil le placerait sur le chemin critique : c'est **un changement de verdict, donc une décision du propriétaire**. | [doc 04](../../../docs/04-sante-projets.md), lignes 119, 135 et 163 |
| (même ligne) Go employés aujourd'hui | Go 1.24.7 (banc B) et Go 1.26.10 (tâche `outils:go-toolchain`), par `mise.toml`. Go amont 1.26.11 pour le deb de la 07d, « À surveiller, chemin critique » depuis le 26/11. La branche Nix (`claude/nix-flake-s3-cache-b7dd5c`, tête `e1304e95`), gardée à part, a reconstruit Go 1.26.10 depuis hex0, « sans aucun binaire tiers » (commit `46954028`, jalon B7), puis sample-app depuis hex0 (commit `809d369b`, jalon B15) : lu dans le journal git local, non mesuré ici. Cette branche n'est pas fusionnée ; seuls deux réglages en ont été repris tels quels (README de la [19](../19-observabilite/README.md), ligne 379 depuis l'additif du 03/12, et de la [19b](../19b-journalisation/README.md), ligne 688). | [`mise.toml`](../../../mise.toml), ligne 13 ; [doc 04](../../../docs/04-sante-projets.md), lignes 149 et 225 |
| Images mock et sbuild reconstruites | **mock (05) : déjà construites par la plateforme.** Quatre PipelineRuns publient `builds/builders/mock-rocky9@sha256:70f8c412…` et `builds/builders/rocky9-bootstrap@sha256:6de899ac…`, chacune deux fois au même digest, avec une provenance signée par Chains. Elles sont reconstruites au rejeu de zéro. Elles partent d'une **amorce** : l'image `rockylinux:9.8`, copiée par digest dans Zot à l'étape `amorce` de S1 (16/11), non signée d'après la recherche du 05/11. **sbuild (06, 07d) : non relu en détail ici.** Le README de la 06 retient D4 (a), une base produite par mmdebstrap depuis l'instantané. Le seuil de la 07d parle d'une « image de builder construite par la pipeline de la plateforme ». La provenance de l'image de build de la 06 n'est pas jugée par la porte (réserve de clôture). | [README de la 05](../05-rpm-mock/README.md), lignes 389 et 545 ; [docs/03](../../../docs/03-validation-briques.md), lignes 29 et 30 ; [README de la 06](../06-deb-sbuild/README.md), ligne 99 ; README racine, ligne 131 ; [doc 04](../../../docs/04-sante-projets.md), §5 (Rocky, Debian) |
| Images Tekton reconstruites | **Épinglées par digest après revue**, non reconstruites. Les trois `release.yaml` en service (Pipelines v1.15.5 LTS, Chains v0.29.9, Triggers v0.37.2) citent **14 images distinctes** : 8 de Pipelines, 1 de Chains, 4 de Triggers et un busybox, remplacé par l'image airgap de k3s. Signatures amont non vérifiables avec la clé documentée : le doc 04 l'a relevé le 28/10 sur Pipelines **v1.17.1** (pas la v1.15.5 en service) et sur Chains v0.29.9 ; Triggers n'a pas de ligne au §5 du doc 04, et le README de la 08 (ligne 275) le range avec les deux autres. Les images de base des images ko ne sont pas relevées. | [`tekton.sh`](../08-trust-plane/tekton.sh), lignes 2 à 5 et 33 à 39 ; [`tekton-images.tsv`](../08-trust-plane/resultats/tekton-images.tsv) (29/10/2026) ; [`tekton-revue.log`](../08-trust-plane/resultats/tekton-revue.log), lignes 8 et 23 ; [doc 04](../../../docs/04-sante-projets.md), lignes 186 et 189 ; [README de la 08](../08-trust-plane/README.md), ligne 275 |
| Image Conforma reconstruite | **Pas d'image amont en service.** La porte de release emploie le binaire de release `ec` v0.10.42, contrôlé par son empreinte dans `mise.lock`. Il est placé, avec la bibliothèque `conforma/policy` v1.0.28, dans une image d'une couche sur base vide, assemblée par nous. L'image amont (`quay.io/conforma/cli:latest`) ne documente pas sa vérification. Cette brique ne touche pas à la porte ; reconstruire Conforma reste un point ouvert. | [`politique.sh`](../08-trust-plane/politique.sh), lignes 53 à 56 et 97 à 99 ; [`mise.toml`](../../../mise.toml), ligne 27 ; [doc 04](../../../docs/04-sante-projets.md), ligne 187 |
| Image Zot reconstruite | **Zot ne tourne pas en image.** Le binaire v2.1.22 sert sous systemd sur `sc-stockage`. Il est contrôlé par le sha256 d'un `checksums.sha256.txt` non signé : aucune signature n'est publiée. Le seuil dit « images ». | [`zot.service`](../08-trust-plane/stockage/zot.service), ligne 1 ; [`stockage.sh`](../08-trust-plane/stockage.sh), ligne 32 ; [`verifier-outils.sh`](../../infra/verifier-outils.sh), ligne 128 ; [doc 04](../../../docs/04-sante-projets.md), ligne 188 |

**Précédent.** Le binaire de Kyverno v1.19.2 est construit depuis la source, puis posé en quatrième couche sur l'image officielle, dont les trois couches restent intactes. Décision « Image + politique », commit `6a093706`. C'est une reconstruction du binaire, pas de l'image entière ([`kyverno-admission.sh`](../08-trust-plane/kyverno-admission.sh), lignes 29, 30 et 54).

**Action écrite au doc 04** (ligne 197) : « reconstruire depuis les tags sources les images Tekton Pipelines, Chains et Triggers (ko), Conforma et Zot, puis les signer avec notre clé et inscrire leur provenance ; à défaut, les épingler par digest après revue documentée ». Le « à défaut » est déjà fait pour Tekton ; le seuil de la 11, lui, dit « reconstruites ».

## Renvois hérités vers la brique 11 (listés, non adoptés)

- **03**, [README](../03-deps-closure/README.md), lignes 75 et 76 : interface de Traefik construite dans l'image de build (Node) ; entrées de l'image de build archivées par digest.
- **04**, [README](../04-hermetic-repro/README.md) :
  - ligne 16 : la 04 se décrit comme « une version réduite de la brique 11 » ;
  - ligne 57 : Node dans l'image de build ;
  - ligne 83 : image de build `8c11e856` assemblée sur l'hôte, sans provenance propre ; écart cloud et laptop de l'ancienne image de build jamais expliqué.
- **08**, [README](../08-trust-plane/README.md) :
  - lignes 71 et 275 : images Tekton, Chains, Triggers et Zot ;
  - ligne 1027 : Node hors de la chaîne ;
  - ligne 1724 : `ec`, binaire de release vérifié par son empreinte seulement.
- **19**, [README](../19-observabilite/README.md), ligne 96 : Alertmanager v0.34.2, sans signature ni attestation.
- **docs/03**, lignes 66 et 149 : renvois de la 03 et de la 04 (numéros recalés le 03/12/2026, après l'insertion des lignes de la 13b et de la 17 ; 61 et 144 avant ; puis le 04/12/2026, après celle de la 15 ; 63 et 146 avant ; puis le 04/12/2026, après celle de la 16 ; 64 et 147 avant ; puis le 29/12/2026, après celle de la 21 ; 65 et 148 avant).

Aucun de ces renvois n'est dans le seuil écrit de la 11, sauf les images citées. Les inclure ou non est une décision du propriétaire.

## Points qu'aucun document ne fixe

Ces points sont ouverts. Aucun n'est tranché ici, et la session n'y propose aucun seuil.

1. **Ce que « reconstruite » doit prouver.** Trois lectures sont possibles :
   - identique bit à bit à l'image amont ;
   - reproductible entre deux constructions chez nous ;
   - construite par la pipeline signée, avec provenance.

   Le doc 04 (ligne 197) ajoute « signer avec notre clé et inscrire leur provenance ».
2. **Où s'arrête la reconstruction.** Restent à situer :
   - les images de base des images ko, non relevées ;
   - le busybox ;
   - la toolchain Go qui construit les outils ;
   - les images de départ de mock et sbuild (amorce figée).
3. **Le Go de départ.** Trois candidats : StageX (le seuil), Go amont (en service pour la 07d) ou Go 1.26.10 reconstruit depuis hex0 (branche Nix, gardée à part, jalon B7). **Aucune mesure archivée ne départage ces choix : la session ne fait pas de recommandation.**
4. **Zot.** Le seuil dit « image », mais le service est un binaire. Il faut choisir entre reconstruire le binaire et construire une image.
5. **Conforma.** Il faut dire s'il y a quelque chose à reconstruire, la porte restant hors de cette brique.
6. **Renvois hérités.** Il faut dire lesquels entrent dans la 11.
7. **Mise en service.** Remplacer les images ou le binaire en service change le cluster et `sc-stockage`. C'est une décision à part, avec son propre accord.

## Accords nommés que la suite demandera

Chaque étape fera l'objet d'une question à part :

- requêtes externes (relevés, lectures aux tags) ;
- téléchargement des sources et des fermetures de modules Go ;
- toute installation (ko, ou un outil de StageX) ;
- pods et Jobs de construction dans le cluster ;
- signature avec une clé du PoC ;
- écriture dans le vrai Zot ;
- mise en service.

## J1 tel que proposé : relevé à distance, en lecture seule (fait, voir plus bas)

Rien n'est installé ni exécuté depuis l'extérieur. Seuls des textes sont lus.

1. **Santé de ko** (`ko-build/ko`), absent du doc 04 et de `projects.tsv` : `tools/health/scorecard.sh` lancé sur un fichier d'une seule ligne (ko), passé en argument (hôte `api.securityscorecards.dev`), et `gh api` (hôte `api.github.com` : releases, dernier commit, signatures de release).
2. **Fraîcheur de StageX** (hôte `codeberg.org`) : `codeberg.org/stagex/stagex` et `codeberg.org/stagex/signatures`, déjà cités au doc 00 (ligne 160). Points relus : dernière release, nombre de signataires, présence de Go.
3. **Recettes de construction aux tags en service**, par `gh api` (hôte `api.github.com`, contenu de fichiers seulement) :
   - directive `go` ou `toolchain` des `go.mod` ;
   - `.ko.yaml` (image de base) de `tektoncd/pipeline` v1.15.5, `tektoncd/chains` v0.29.9 et `tektoncd/triggers` v0.37.2 ;
   - `go.mod`, `Makefile` et `Dockerfile` de `project-zot/zot` v2.1.22 ;
   - `go.mod` de `conforma/cli` v0.10.42.

Les points de périmètre 1 à 7 restent ouverts. Ils se tranchent après J1, avec le propriétaire.

## J1 : relevé à distance (fait le 03/12/2026)

Lancé sur « Lance J1 », réponse du propriétaire à 2026-12-03T13:23:34Z, à la question « Je lance J1, le relevé à distance en lecture seule ? ». Passage de 13:24:44Z à 13:28:42Z.

- **Hôtes joints** : les trois prévus, pas d'autre (`api.securityscorecards.dev`, `api.github.com`, `codeberg.org`).
- **Lectures hors de la liste annoncée**, sur ces mêmes hôtes (écart consigné) :
  - le `Dockerfile` de `conforma/cli` v0.10.42 ;
  - le `package.toml` du Go de StageX (sa version) ;
  - `digests/core.txt` de StageX à quatre étiquettes ;
  - l'arbre git de `stagex/signatures` ;
  - des sondes de fichiers absents (`.ko.yaml` de Zot et de Conforma, `Dockerfile` et `Containerfile` des dépôts de Tekton).

  La liste annoncée nommait : la santé de ko, la dernière release de StageX, ses signataires et la présence de Go, puis les `go.mod`, les `.ko.yaml`, le `Makefile` et le `Dockerfile` de Zot.
- **Rien d'installé ni d'exécuté.** Les réponses brutes restent sous `~/.cache/supply-chain-poc/11/j1`, hors de git.
- **Aucun identifiant de personne** dans les journaux : auteurs, fusionneurs et signataires sont comptés, pas nommés.
- **Script** : [`j1-releve.sh`](j1-releve.sh).
- **Prédictions et résultats** : [`j1-predictions.md`](resultats/j1-predictions.md). P1, P3, P4 et P6 tiennent, P7 avec un écart. P2 est fausse, et P5 l'est pour Pipelines.

### ko (`ko-build/ko`), absent du doc 04 ([journal](resultats/j1-ko.log))

| Critère | Mesure |
|---|---|
| Scorecard | **n/d** (absent de l'analyse automatique) |
| Dépôt | Non archivé, Apache-2.0, dernier push le 03/12/2026 |
| Releases | Dernière : **v0.19.1 du 29/06/2026**. Trois en un an |
| Pièces de la v0.19.1 | `checksums.txt` et `multiple.intoto.jsonl` (provenance). Ni `.sig`, ni `.pem`, ni bundle |
| Activité sur 90 jours | 34 commits, 10 comptes humains ; le plus actif fait 48 % des commits humains |
| Fusions | **2 comptes** pour les 100 dernières PR fusionnées, dont un pour 76 |
| Sécurité | **SECURITY.md absent**, 0 avis publié |

Les colonnes « construction » et « non » du tableau Scorecard sont posées par le script, sur un fichier d'une ligne : ce n'est pas un classement au chemin critique.

Un verdict au doc 04 est à donner avant tout usage de ko, si la reconstruction de Tekton passe par lui ; il revient au propriétaire. La grille à la lettre est dans [`verdict-ko.md`](resultats/verdict-ko.md). Contrôle local fait dans le cache : aucun des deux comptes de fusion n'est un robot d'après son nom.

### StageX ([journal](resultats/j1-stagex.log), [Go](resultats/j1-stagexgo.log), [signatures](resultats/j1-stagexsig.log))

- **Activité.** `stagex/stagex` est non archivé, avec un dernier commit le 28/11/2026. Pour `stagex/signatures`, le dernier commit de `main` date du 24/11/2026, et le dépôt est mis à jour le 28/11 : une autre branche n'est pas lue.
- **Releases.** Trois étiquettes sont venues après 2026.09.0, la release relevée au doc 04 : 2026.10.0, 2026.11.0 et 2026.11.1 (commit daté du 28/11).
- **Go.** `packages/core/go` est à **`version = "1.27.4"`** à l'étiquette 2026.11.1. Le `package.toml` porte deux autres lignes de version, 1.4 et 1.19.11, lues comme une chaîne d'amorçage, non vérifiée. 489 paquets sont listés sous quatre familles : `bootstrap`, `core`, `pallet` et `user`.
- **Signatures de l'image `core-go`**, via `signatures/stagex`, lue par l'API des arbres git :
  - 2026.09.0, 2026.10.0 et 2026.11.0 portent le même digest, `e9000876…`, avec **3 fichiers de signature**. La session ne sait pas si un fichier correspond à un signataire : non vérifié.
  - **Écart avec le doc 04** (ligne 164) : il compte 2 signataires sur sx2026.09.0, J1 lit 3 fichiers pour l'image Go de la même étiquette. L'écart n'est pas expliqué, et le doc 04 n'est pas modifié.
  - Le digest de 2026.11.1, `750948d5…` (Go 1.27.4), **n'a aucune entrée sur la branche `main`** du dépôt de signatures, dont le dernier commit est antérieur à l'étiquette. Les autres branches ne sont pas lues.
  - La version de Go des trois étiquettes signées n'est pas lue.
- **Passages ratés, archivés** :
  - filtre d'étiquettes sur `sx` (`j1-stagex-passage1.log`) ;
  - listage par l'API `contents`, en délai dépassé puis en 504 (`j1-stagexgo-passage1.log`, `j1-stagexgo.log`) ;
  - format de `digests/core.txt` mal lu, puis dernière étiquette seule (`j1-stagexsig-passage1.log`, `-passage2.log`).

### Recettes aux tags en service ([journal](resultats/j1-recettes.log))

| Dépôt, tag | Directive `go` | Image de base ou de construction |
|---|---|---|
| tektoncd/pipeline v1.15.5 | **1.27.3** | `.ko.yaml` : `static-base@sha256:e150c890…` par défaut ; `entrypoint`, `nop` et `workingdirinit` sur **`combined-base-image:latest`** (étiquette mobile) ; `resolvers` sur `tini-git@sha256:2c18f0b3…` |
| tektoncd/chains v0.29.9 | 1.26.10 | `static-base@sha256:e150c890…` |
| tektoncd/triggers v0.37.2 | 1.26.10 | `static-base@sha256:e150c890…` |
| project-zot/zot v2.1.22 | **1.27.0** | `build/Dockerfile` : `ghcr.io/project-zot/golang:1.27` (**sans digest**), puis `$BASE_IMAGE` ; pas de `.ko.yaml` |
| conforma/cli v0.10.42 | 1.26.7 | `Dockerfile` : `golang:1.26.7@sha256:e30143be…`, puis `ubi9/ubi-minimal@sha256:c4c285d4…` |

Aucun `go.mod` ne porte de directive `toolchain`. Ces recettes sont celles des tags : les images de base réellement employées par les 14 images en service ne sont pas lues.

### Ce que J1 change pour les points ouverts (lecture de la session, rien de tranché)

- **Point 3, le Go de départ.** J1 fixe un **plancher** : Pipelines v1.15.5 et Zot v2.1.22 déclarent `go 1.27.3` et `go 1.27.0`.
  - Aucun Go employé aujourd'hui sur nos chaînes n'atteint ce plancher : 1.26.10 par mise, 1.26.11 en Go amont, 1.26.10 au jalon B7 de la branche Nix. *Correction du 03/12 (2026-12-03T16:36:50Z) : c'est faux, mise porte aussi go1.27.3 (tâche `outils:go-1.27`, brique 03), employé en J3.*
  - **J1 n'écarte aucun candidat.** Go amont et la branche Nix sont des sources, pas des versions figées : une version 1.27 y serait à tirer ou à construire, ce qui n'est pas mesuré.
  - Le Go de StageX est à 1.27.4 à l'étiquette 2026.11.1, sans entrée de signature sur `main` au 03/12.
- **Point 2, où s'arrête la reconstruction.** D'après les `.ko.yaml` des tags, les images de base de Tekton sont elles-mêmes des images du projet (`static-base`, `combined-base-image`, `tini-git`), dont une sur une étiquette mobile. Ce que la release a réellement employé n'est pas lu.
- **ko.** Il n'avait pas de verdict au doc 04, et son relevé montre deux comptes de fusion et pas de SECURITY.md.

### Verdict de ko inscrit au doc 04

« À surveiller », verbatim : c'est la réponse du propriétaire, reçue à 2026-12-03T13:33:50Z, à la question « Quel verdict pour ko au doc 04 ? ». Cette option était la lecture de la grille à la lettre ([`verdict-ko.md`](resultats/verdict-ko.md)).

L'inscription a été faite à 2026-12-03T13:34:18Z :

- au doc 04, une ligne au tableau Scorecard et une ligne de verdict ;
- dans `tools/health/projects.tsv`, avec « construction » et « non ».

Le chemin critique n'est pas tranché : ko n'y entrerait que si la reconstruction des images de Tekton passe par lui. Ce verdict ne choisit pas ko pour la brique.


**Note du 03/12/2026** : les numéros de ligne du doc 04 cités dans ce README sont ceux d'après l'inscription de ko, qui a ajouté deux lignes au doc 04 (lignes 120 et 152).
Les autres renvois du dépôt au doc 04 par numéro de ligne ne sont pas recalés : 09 (`A-REPORTER.md`, ligne 322), 14 (README, lignes 13 et 19 ; `verdict-j1.md`, lignes 39, 66 et 67). Ce sont des relevés de brique datés. La recherche n'a porté que sur deux formes d'écriture (« `04-sante-projets.md`), ligne N » et « doc 04 … ligne N ») ; un renvoi écrit autrement n'est pas trouvé.

## Lectures locales après J1 (03/12/2026)

**Plancher de Go par cible.** Les Go déjà employés et vérifiés par mise sont go1.26.9, go1.26.10 et go1.26.11 *(correction du 03/12, 2026-12-03T16:36:50Z : et go1.27.3, tâche `outils:go-1.27` de la brique 03, omis ici)* : modules `golang.org/toolchain` contrôlés par sum.golang.org, tâches `outils:go-1.26.9`, `outils:go-toolchain` et `outils:go-1.26.11` de [`mise.toml`](../../../mise.toml).

| Cible | Directive `go` (J1) | Go déjà employé qui l'atteint |
|---|---|---|
| Chains v0.29.9 | 1.26.10 | oui (1.26.10, 1.26.11) |
| Triggers v0.37.2 | 1.26.10 | oui (1.26.10, 1.26.11) |
| conforma/cli v0.10.42 | 1.26.7 | oui |
| Pipelines v1.15.5 | 1.27.3 | oui : module go1.27.3 de mise (tâche `outils:go-1.27`, brique 03), employé en J3 ; l'archive `go-dl` de la 08 en est une autre copie |

*Annotation du 03/12 (après J2)* : sous la lecture « identique à l'amont », ce tableau ne dit rien d'utile. C'est le buildinfo du binaire officiel qui fixe le Go, pas la directive `go` : Chains déclare 1.26.10 et sort en go1.27.1. Les Go réels sont dans l'inventaire plus bas.

| Zot v2.1.22 | 1.27.0 | oui : go1.27.3 de mise (le binaire officiel est en go1.27.1, voir l'inventaire) |

Le plancher 1.27 ne touche donc que deux cibles sur cinq, et un Go 1.27.3 est déjà sur l'hôte. Que le même Go suffise à reproduire les binaires officiels n'est pas mesuré : la version de Go des binaires officiels n'est pas lue.

**Précédent Kyverno, relu.** Le binaire officiel de Kyverno v1.19.2 a été **reproduit au bit près**, le 09/11/2026 ([`kyverno-correctif-c-reproduction.log`](../08-trust-plane/resultats/kyverno-correctif-c-reproduction.log)) :

- construction par `go build -trimpath -ldflags "-s -w -X …BuildVersion=v1.19.2"`, sans ko, avec go1.26.9 ;
- clone du tag et modules du cache, hors ligne ;
- sha256 `7913082b…` égal au binaire extrait de la couche de l'image officielle, avec l'arbre « sale » comme l'officiel. L'arbre propre donne `b36353ea…`.

C'est la seule mesure relue ici d'un **outil amont reproduit à l'identique** : un binaire égal à l'officiel, posé en couche sur l'image officielle, sans reconstruire l'image de base. Les deux autres lectures du point 1 ont aussi des précédents : les images mock de la 05, publiées deux fois au même digest avec une provenance signée par Chains (reproductibilité chez nous, construction par la pipeline signée).


**Chains, déjà dans les caches de la 08 et de la 19 (lu en local, rien lancé).**

- **Source au tag.** `~/.cache/supply-chain-poc/chains-v0300/src29` est un clone de Chains au commit `89219ea5443f`, celui de l'étiquette v0.29.9 relevé en J1. Il porte deux dossiers ajoutés par la 08 (`cmd/banc`, `cmd/banc-signature`).
- **Modules.** Chains v0.29.9 embarque ses modules dans `vendor/` (188 Mo) : aucun téléchargement de modules n'est à prévoir pour cette cible.
- **Go 1.27.3 déjà local.** `~/.cache/supply-chain-poc/chains-correctif/go-dl/go.tgz` a pour sha256 `65efbc80fdc1…`, relu le 03/12. Le 25/11, la 08 l'a déclaré égal à celui que publie go.dev ([`chains-v0300-predictions.md`](../08-trust-plane/resultats/chains-v0300-predictions.md), ligne 7). Le binaire de banc `banc29` est compilé en go1.27.3 (`go version`, lu le 03/12).
- **Go de la release officielle.** La 19 écrit que « la release est construite avec 1.26.10 » ([README de la 19](../19-observabilite/README.md), ligne 323). go1.26.10 est la version de `outils:go-toolchain`. *Additif du 03/12 : c'est inexact. Le buildinfo officiel, lu en J2, porte go1.27.1.*
- **Reconstruction déjà faite, mais modifiée.** La 19 a construit le 02/11 une image d'essai du contrôleur :
  - v0.29.9, plus #1834, plus son correctif, compilés en Go 1.27.3 avec les options de ko ;
  - posés en couche sur l'image officielle (`8aa1200d…`, [`o4-correctif_image.log`](../19-observabilite/resultats/o4-correctif_image.log)).

  Ce n'est pas une reproduction : le code et le Go diffèrent de la release. Le binaire officiel n'y est pas comparé à un binaire reconstruit au même code.

## J2 : reproduire le binaire officiel du contrôleur de Chains v0.29.9 (préparé à sec)

Cible choisie par le propriétaire : « Chains v0.29.9 », verbatim, réponse reçue à 2026-12-03T14:33:27Z à la question « Par quelle cible commence la reconstruction ? ». Ce choix ne vaut que la préparation à sec.

La méthode est celle de Kyverno :

1. lire le binaire officiel dans l'image en service, au miroir Zot ;
2. le reconstruire au tag, hors réseau, avec le Go et les réglages lus dans son buildinfo ;
3. comparer les deux binaires.

Script : [`j2-chains.sh`](j2-chains.sh). Prédictions et bancs : [`j2-predictions.md`](resultats/j2-predictions.md).

- **Bancs à sec** : trois bancs, sur un buildinfo fictif, sans lecture de Zot. Le troisième, passé après la relecture du conseiller, couvre l'arbre « sale ». Écart à signaler : la préparation annoncée était « prédictions et script », mais les bancs ont aussi **compilé trois fois le contrôleur sur l'hôte**, en local et hors réseau, sans rien installer.
  - La construction tourne hors réseau en 50 s, avec go1.26.10 de mise et les modules embarqués.
  - Une étiquette locale `v0.29.9` ne change pas la version inscrite (pseudo-version). Cause non établie : c'est un risque connu pour Q4.
- **Passage** : il attend un accord nommé, parce que l'étape `officiel` lit le vrai Zot (lecture anonyme, aucune écriture).
- **Ce que J2 ne traite pas** : la clause « Go StageX », l'image de base (`static-base`), Pipelines, Triggers, Zot et Conforma.

### Passage 1 de J2 : non jugé (03/12/2026)

Le passage est lancé sur « Lance J2 », verbatim, réponse reçue à 2026-12-03T15:02:16Z à la question « Je lance J2, lecture anonyme de Zot comprise ? ». Il dure de 15:02:21Z à 15:02:25Z.

- **Zot ne répond pas.** `192.168.161.13:5000` renvoie « no route to host ». crane a retenté en http clair, comme il le fait pour une adresse privée, sans identifiant ni contenu.
- **Q6 tenue.** Le script s'arrête en « NON JUGÉ », sans démarrer de VM. Q1 à Q5 ne sont pas jugées.
- **État des VM non lu.** C'est une action sur les VM, soumise à l'accord du propriétaire.

Détail dans [`j2-predictions.md`](resultats/j2-predictions.md).

### Passage 2 de J2 : binaire officiel lu, construction non jugée (03/12/2026)

L'image au digest épinglé par la 08 (en service d'après le tsv de la 08 ; le cluster n'est pas relu le 03/12) est lue dans le cache OCI local du miroir de la 08, sur l'hôte, sans réseau ni VM. C'est un écart de méthode, écrit avant le passage.

- **Binaire officiel** : sha256 `c564579f…`, construit en **go1.27.1**, avec `v0.29.9+dirty` et un arbre modifié. La 19 écrivait 1.26.10 : un additif daté la corrige.
- **Construction** : non jugée, car go1.27.1 n'est pas sur l'hôte.
- **Diagnostic local** : avec go1.27.3 sur le même arbre, la version `v0.29.9+dirty` est reproduite, alors que go1.26.10 donnait une pseudo-version. C'est la version de Go qui comptait, pas l'étiquette. Que go1.27.1 fasse de même est une prédiction du passage 3. Écart : cette quatrième compilation sur l'hôte n'était pas annoncée.
- **Suite** : la tâche `outils:go-1.27.1` est préparée dans `mise.toml`, non lancée, en attente d'un accord nommé.

Détail dans [`j2-predictions.md`](resultats/j2-predictions.md).

~~**Conséquence, lecture de la session (rien de tranché).** Si « reconstruite » veut dire « identique à l'amont » (point 1, première lecture), le Go est imposé par l'amont pour chaque cible : go1.27.1 pour Chains. Le choix entre StageX, Go amont et le Go de hex0 (point 3) ne reste ouvert que sous les deux autres lectures.~~ *Corrigé le 03/12 (point d'étape n° 1, après relecture du conseiller)* : l'amont impose une **version** de Go, pas un constructeur. Le choix entre StageX, Go amont et hex0 reste ouvert sous toutes les lectures, pourvu que le Go candidat ait la même version, ce que la sha256 du binaire reproduit permet de juger.

**Renvois décalés.**

- L'additif au README de la 19 y ajoute deux lignes après la ligne 323 : le renvoi de ce README est recalé (ligne 379).
- La tâche `outils:go-1.27.1` ajoute dix lignes à `mise.toml` après la ligne 71. Les renvois de ce README à `mise.toml` portent sur les lignes 13 et 27, avant les lignes ajoutées.
- Sous les formes cherchées, le dépôt n'a aucun autre renvoi par numéro de ligne au README de la 19.

### Passage 3 de J2 : binaire du contrôleur de Chains v0.29.9 reproduit au bit près (03/12/2026)

Passage lancé sur « Lance le passage 3 », verbatim, réponse reçue à 2026-12-03T15:13:40Z à la question « Je télécharge go1.27.1 et je lance le passage 3 ? ».

- **go1.27.1** : téléchargé par la tâche `outils:go-1.27.1`, module `golang.org/toolchain` vérifié par sum.golang.org, `ziphash` archivé.
- **Construction** : hors réseau, en 59 s, depuis le clone au commit de l'étiquette v0.29.9. Avec une étiquette locale, un fichier non suivi vide et les modules embarqués.
- **Résultat** : le binaire est **identique au bit près** au binaire officiel `/ko-app/controller` de l'image au digest `2200972d…`. sha256 `c564579f…` des deux côtés, buildinfo complets égaux.
- **Écart** : un bug de copie (fichiers en lecture seule) a fait échouer la première lecture du passage. Corrigé, puis `officiel` et `comparer` ont été rejoués. Le journal raté est archivé.

**Ce que cela établit** : le binaire `/ko-app/controller` de l'image au digest épinglé par la 08 (`2200972d…`) correspond à sa source au tag v0.29.9, compilée par go1.27.1. Le cluster n'est pas relu le 03/12 et Zot est injoignable : que ce soit le binaire qui tourne n'est pas remesuré. C'est la première des trois lectures du point 1 (« identique à l'amont »), pour le binaire seulement.

**Ce que cela n'établit pas** :

- l'image de base (`static-base`) et les deux autres couches de l'image ; l'arbre modifié de la release n'a pas touché le binaire, mais a pu toucher ces couches ;
- la provenance du Go employé (module de proxy.golang.org, sans `.asc`) ;
- la clause « Go StageX » du seuil ;
- les 13 autres images de Tekton, Zot et Conforma ;
- une image reconstruite, signée ou mise en service.

Détail dans [`j2-predictions.md`](resultats/j2-predictions.md).

### Passage 4 de J2 : rejeu d'un trait (03/12/2026)

Le passage 3 s'était fait en deux morceaux : `construire` avec le script d'avant la correction, puis `officiel` et `comparer` rejoués, et une ligne ajoutée à la main au journal. Après la relecture du conseiller, qui a eu lieu après le commit `a08d05df` :

- l'égalité des buildinfo complets est passée dans le script ;
- les trois étapes sont rejouées d'un trait (`SOURCE=layout`, 15:19:06Z à 15:19:56Z), avec un cache de compilation vide.

Résultat ([officiel](resultats/j2-officiel.log), [construire](resultats/j2-construire.log), [comparer](resultats/j2-comparer.log)) :

- **sha256 `c564579f…` des deux côtés** ;
- **buildinfo complets égaux, dep compris** ;
- **identique au bit près**.

La construction du passage 3 et celle du passage 4 sont indépendantes, et donnent la même sha256. Pour ce binaire, cela mesure aussi la deuxième lecture du point 1 (reproductible chez nous).

**Vérification de go1.27.1.** Le cache de modules de mise garde la consultation de sum.golang.org (`cache/download/sumdb/sum.golang.org/lookup/golang.org/toolchain@v0.0.1-go1.27.1.linux-amd64`). Son empreinte `h1:MeqkXdYl…` est égale au `ziphash` du module. `go env` ne pose ni `GONOSUMDB`, ni `GONOSUMCHECK`, ni `GOINSECURE`, ni `GOPRIVATE`.

## Inventaire local des autres cibles (03/12/2026)

Script [`j2-inventaire.sh`](j2-inventaire.sh), [journal](resultats/j2-inventaire.log), 15:20:29Z, hôte seul. Les images de Tekton sont lues dans le cache OCI local du miroir de la 08, contrôlées par digest. Les binaires `zot` et `ec` sont ceux de mise, contrôlés contre les sha256 épinglées dans la 08.

| Cible | Go du binaire officiel | Go sur l'hôte | Modules | Arbre | Ce que la reproduction demanderait |
|---|---|---|---|---|---|
| Chains (1 binaire) | go1.27.1 | oui | vendor | modifié | **fait (J2)** |
| Triggers v0.37.2 (4 binaires) | go1.27.1 | **oui** | vendor (0 `h1:`) | propre | clone de la source au tag |
| Pipelines v1.15.5 (8 binaires) | go1.27.3 | **oui** | vendor (0 `h1:`) | propre | clone de la source au tag |
| Zot v2.1.22 | go1.27.1 | **oui** | **non vendor** (473 `h1:`) | propre | clone, plus téléchargement de 473 modules |
| ec v0.10.42 | **go1.26.7** | non | **non vendor** (347 `h1:` sur 348) | propre ; version en pseudo-version | clone, téléchargement de go1.26.7 et des modules |

Les 13 binaires de Tekton portent la version de leur étiquette (`v1.15.5`, `v0.37.2`). `ec` porte `v0.10.42-0.20261023151807-5d22a0b51844` : la release n'a pas été construite depuis l'étiquette elle-même, ou sans qu'elle soit visible.

## J3 : Triggers v0.37.2 et Pipelines v1.15.5, 12 binaires (préparé)

Choix du propriétaire : « Triggers et Pipelines », verbatim, réponse reçue à 2026-12-03T15:22:13Z à la question « Quelle suite pour la brique 11 ? ».

- **Script** : [`j3-tekton.sh`](j3-tekton.sh), même méthode que J2.
- **Prédictions** : [`j3-predictions.md`](resultats/j3-predictions.md).
- **Étape `officiel`, faite sur l'hôte seul** : les 12 binaires officiels sont lus dans le cache OCI local, conformes à leurs digests. Arbres propres, aucun `-ldflags` enregistré (non concluant avec `-trimpath`), go1.27.3 pour Pipelines et go1.27.1 pour Triggers, deux Go déjà locaux.
- **Banc de profondeur, hors réseau** : un clone de profondeur 1 de la source de Chains, aux options exactes de `sources`, redonne `c564579f…`. Le risque R4 est levé.
- **Étape `sources` durcie** : git sans configuration de l'hôte ni identifiants, commit contrôlé contre `vcs.revision`, étiquette décrite sans vérification de signature.
- **Images de base** : 6 couches autres que la dernière, distinctes sur les 12 images, non traitées.
- **Passage** : il attend l'accord nommé pour les deux clones depuis github.com.

### Passage de J3 : 12 binaires sur 12 identiques au bit près (03/12/2026)

Passage lancé sur « Lance J3 », verbatim, réponse reçue à 2026-12-03T15:29:28Z à la question « Je clone triggers et pipeline et je lance J3 ? ». Il s'est fait d'un trait, de 15:29:34Z à 15:31:32Z.

- **Clones anonymes** depuis github.com, sans configuration git de l'hôte, en profondeur 1 : triggers 133 Mo, pipeline 141 Mo. Têtes égales au `vcs.revision` des binaires officiels.
- **Étiquettes légères**, sans signature.
- **Reconstruction** des 12 binaires hors réseau (go1.27.3 et go1.27.1), puis comparaison : **identiques au bit près**, buildinfo complets égaux. Pipelines : `controller`, `entrypoint`, `events`, `nop`, `resolvers`, `sidecarlogresults`, `webhook`, `workingdirinit`. Triggers : `controller`, `eventlistenersink`, `interceptors`, `webhook`.

Avec Chains (J2), **le binaire `ko-app/*` de chacune des 13 images de Tekton est reproduit au bit près** depuis son étiquette, pour les digests épinglés par la 08. Les autres couches ne sont pas reconstruites, et le cluster n'est pas relu le 03/12. Les étiquettes étant légères, la source n'est authentifiée que par GitHub et par l'identifiant du commit.

**Restent hors de J3** :

- les couches autres que le binaire : 3 couches de base (`static-base` dans 12 images, `tini-git` en deux couches pour `resolvers`) et 4 couches de données de ko (`var/run`). Classement dans [`j3-predictions.md`](resultats/j3-predictions.md), section « Compléments » ;
- l'image busybox ;
- la provenance des Go employés (modules de proxy.golang.org vérifiés par sum.golang.org, sans `.asc`) ;
- la clause « Go StageX » ;
- Zot et Conforma ;
- toute image reconstruite, signée ou mise en service.

Détail dans [`j3-predictions.md`](resultats/j3-predictions.md).

**Zot et ec, d'après les compléments** : tous deux sont strippés, donc construits avec des `-ldflags` que le buildinfo n'inscrit pas. zot porte en plus `-buildmode=pie`, onze `-tags` et `GOEXPERIMENT=jsonv2`. Leur recette est à lire dans leurs sources au tag.

## J4 : Zot v2.1.22 (préparé)

Choix du propriétaire : « Zot », verbatim, réponse reçue à 2026-12-03T15:38:24Z à la question « Quelle suite pour la brique 11 ? ».

- **Script** : [`j4-zot.sh`](j4-zot.sh). **Prédictions** : [`j4-predictions.md`](resultats/j4-predictions.md).
- **Étape `officiel`, faite sur l'hôte seul.** Le binaire de mise, celui de la release et de `sc-stockage`, est conforme à l'épinglage de la 08. Il est construit en go1.27.1, en `pie`, avec onze `-tags` et `GOEXPERIMENT=jsonv2`, et il est strippé. Ses 473 modules ne sont pas embarqués.
- **Passage, en deux temps.** D'abord le clone et les modules (réseau, accord nommé), puis la lecture de la recette. Ensuite la construction et la comparaison, avec des `-ldflags` écrits d'après le Makefile.
- **Risque fort** : l'interface web (`-tags ui`) peut demander un téléchargement de plus.

### Premier temps de J4 : clone, modules et recette (03/12/2026)

Passage lancé sur « Lance J4 », verbatim, réponse reçue à 2026-12-03T15:44:23Z.

- **Clone et modules** : clone anonyme conforme au `vcs.revision` de l'officiel ; 473 modules téléchargés, 473 sommes égales à celles de l'officiel.
- **Défauts du script, corrigés** : `go mod verify` appelé avec des arguments, et une lecture décalée des sommes. Le contrôle a été refait en local, et le journal raté est archivé.
- **Recette lue** : les `-ldflags` sont reconstitués d'après la règle `binary` du Makefile, et ils produisent les valeurs lues dans l'officiel.
- **Z4 réalisée** : l'interface web embarquée vient de `zui.tgz` (release `commit-8e8457d` de `project-zot/zui`), téléchargée par le Makefile sans somme ni signature. **La construction attend un accord pour ce téléchargement.**

**Compléments, après relecture du conseiller** :

- les valeurs injectées sont mesurées dans le clone (`git describe`) et égales à l'officiel ;
- le graphe de paquets chargé hors réseau réclamait 17 modules de plus : le repli « graphe entier », nommé dans l'accord, a été lancé (565 modules, 4,1 Go), et le graphe est maintenant complet ;
- l'étape `zui` contrôle la redirection et l'archive (contrôle éprouvé à sec), puis compare chaque fichier extrait au binaire officiel.

### Second temps de J4 : Zot v2.1.22 reproduit au bit près (03/12/2026)

Passage lancé sur « Lance la suite de J4 », verbatim, réponse reçue à 2026-12-03T16:11:04Z à la question « Je télécharge zui.tgz et je lance la construction de Zot ? ».

- **`zui.tgz`** (`commit-8e8457d`) : servi par `release-assets.githubusercontent.com` après la redirection de github.com, sha256 `5221a4fa…`, archive contrôlée. **Ses 34 fichiers se retrouvent tels quels dans le binaire officiel.**
- **Reconstruction** hors réseau, en go1.27.1, avec les réglages du buildinfo et les `-ldflags` de la recette : le binaire est **identique au bit près** au `zot` de la release, celui de mise et de `sc-stockage` (sha256 `33b9b5bf…`, épinglée par la 08). Buildinfo complets égaux.

**Ce que cela établit** : le binaire de sha256 `33b9b5bf…` correspond à la source au tag v2.1.22, aux 473 modules et à l'archive `zui.tgz` lue ce jour. Cette sha256 est épinglée par la 08, et la 08c l'a relevée sur `sc-stockage` (`/usr/local/bin/zot`) le 05/11/2026 ([`releve-secrets-zot.log`](../08c-durcissement/resultats/releve-secrets-zot.log)). Depuis, `stockage.sh` n'installe ce binaire qu'après contrôle de cette sha256. `sc-stockage` n'est pas relu le 03/12. Les 473 modules sont mesurés ainsi : téléchargement en code 0, et sommes `h1:` égales à celles inscrites dans l'officiel ; la consultation de sum.golang.org n'est pas tracée pour eux. *Lecture de la session, non tranchée (point 4)* : pour Zot, qui tourne en binaire, c'est toute la clause du seuil sous la lecture « identique à l'amont ».

**Ce que cela n'établit pas** :

- la provenance de `zui.tgz` au-delà de GitHub (sans somme ni signature publiées, et sa construction depuis les sources de zui n'est pas refaite) ;
- la provenance de go1.27.1 (module de proxy.golang.org, sans `.asc`) ;
- la signature du commit (non vérifiée) ;
- la reproductibilité chez nous : une seule construction, contrairement à Chains ;
- toute reconstruction par la pipeline, signature ou mise en service.

Détail dans [`j4-predictions.md`](resultats/j4-predictions.md).

**ec (Conforma), lecture locale du binaire de mise après J4.**

- Version inscrite : `v0.10.42-0.20261023151807-5d22a0b51844`, une pseudo-version de **cause non établie**. Deux hypothèses : l'étiquette v0.10.42 était invisible à la construction, ou c'est le comportement de go1.26, puisqu'aux bancs 1 à 3 de J2, go1.26.10 inscrivait une pseudo-version alors que l'étiquette était posée sur le commit. Dans les deux cas, la reproduction demanderait un clone avec historique (lecture de la session, non mesurée).
- Une ligne `dep` sans somme, remplacée par une ligne `=>` (pseudo-version, somme présente).
- Ses autres traits : go1.26.7, à télécharger ; 347 modules hors vendor ; binaire strippé ; recette non lue.

## Point d'étape n° 1 (03/12/2026, à sec)

Choix du propriétaire : « Point d'étape à sec », verbatim, réponse reçue à 2026-12-03T16:19:02Z. Le tableau du seuil, clause par clause, est dans [`point-etape-1.md`](resultats/point-etape-1.md). En bref :

- **Binaires reproduits au bit près** : 14 binaires amont (Chains, Pipelines, Triggers, Zot).
- **Images mock et sbuild** : construites par la plateforme, reproductibles, signées. C'est mesuré par les briques 05, 06 et 07d, depuis des amorces non signées.
- **Non faits** : la clause « Go StageX », les couches de base et les données de ko des images de Tekton, Conforma, la signature et la provenance des reconstructions, la mise en service.

Temps : 3 h 5 min 11 s, pour un seuil de 3 pw à la règle des 2×.

## Décision sur le point 1 (03/12/2026)

**« Binaire = amont »**, verbatim : c'est la réponse du propriétaire, reçue à 2026-12-03T16:26:58Z, à la question « Que doit prouver « reconstruite » pour Tekton, Conforma et Zot ? ». L'option, telle qu'affichée : « mesuré pour 14 binaires sur 15. À mon avis, sans que ce soit tranché, les images épinglées restent alors en place, et il n'y a rien à signer ni à remplacer. Restent `ec`, et la question de savoir où s'arrête la reconstruction ».

**Ce qui en découle, à la lettre de l'option** :

- la clause « reconstruites depuis les sources » est **mesurée pour le binaire** de Tekton (13 images) et de Zot (J2 à J4). Pour les images de Tekton, le reste dépend du point 2, laissé ouvert par l'option ;
- *point 4, lecture de la session, non tranché explicitement* : Zot tourne en binaire, donc sa clause est couverte ;
- **Conforma (`ec`) ne l'est pas** ;
- *lecture de la session, non tranchée* : les images épinglées restent en place, et rien n'est à signer ni à remplacer pour ces outils. L'action du doc 04 (§5, ligne 197 : « puis les signer avec notre clé et inscrire leur provenance ») n'est pas réécrite. Si elle doit changer, c'est au propriétaire de le dire.

**Ce que la décision ne tranche pas** :

- le point 2, où s'arrête la reconstruction (couches de base, données de ko, busybox) ;
- le point 3, la clause « Go StageX » ;
- le point 5, Conforma ;
- le point 4, sauf la lecture de la session ci-dessus ;
- les points 6 et 7, renvois hérités et mise en service.

La décision vaut pour les outils amont ; les images mock et sbuild restent jugées sous les lectures 2 et 3.

## Clôture (03/12/2026)

**« Clore avec écarts »**, verbatim : c'est la réponse du propriétaire, reçue à 2026-12-03T16:31:53Z, à la question « Que fait-on de la brique 11 ? ». Close à 2026-12-03T16:32:20Z.

- **Seuil atteint pour les binaires de Tekton et de Zot**, sous la lecture « Binaire = amont » (point 1) : les binaires des 13 images de Tekton (Chains, 8 de Pipelines, 4 de Triggers) et de Zot sont reconstruits hors réseau depuis leurs étiquettes, **identiques au bit près**.
- **Deux écarts acceptés** au seuil, par le libellé de l'option choisie :
  - la clause « Toolchain Go StageX reproduite » n'est pas mesurée ;
  - Conforma (`ec`) n'est pas reproduit.
- **Réserves** :
  - couches de base et données de ko des images de Tekton non reconstruites (point 2 ouvert) ;
  - une seule construction pour Pipelines, Triggers et Zot (deux pour Chains) ;
  - provenance de `zui.tgz` et des Go limitée à GitHub, proxy.golang.org et sum.golang.org ;
  - ni signature ni provenance des reconstructions (action du doc 04, non réécrite) ;
  - images mock et sbuild mesurées par les 05, 06 et 07d, depuis des amorces non signées ;
  - journaux hors de Grafana, étapes hors du rejeu de zéro ;
  - Zot injoignable depuis l'hôte à 15:02Z, non remesuré.
- **Restent ouverts** : les points 2, 3, 5, 6 et 7 du cadrage. Le point 4 n'est clos qu'en lecture de la session.
- **Temps** : 3 h 17 min 42 s, de 13:14:19Z à 16:32:01Z (heure de fin prise par python dans la commande de mesure), en temps écoulé. Estimation : 1,5 pw ; seuil de la règle des 2× : 3 pw.
- **Nettoyage** : tous les caches de la brique sous `~/.cache/supply-chain-poc/11` sont effacés. Les modules Go `golang.org/toolchain` go1.27.1, ajoutés au cache de mise par la tâche `outils:go-1.27.1`, restent, comme les autres Go de mise.

**Additifs de l'ouverture** (docs/03, puces B ; README de la 04, ligne 83) : ils disent « en cadrage à sec ». La 11 est close sans traiter ces renvois (Node dans l'image de build, entrées de l'image de build archivées par digest).
