# Brique 11 : builder-bootstrap (cadrage à sec)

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
| Toolchain Go StageX reproduite | **StageX n'est employé nulle part.** Il est « À surveiller, hors chemin critique ». Son dernier relevé porte sur sx2026.09.0 (30/09/2026) : 2 signataires, le minimum ; pas de SBOM ; vérification des signatures *lookaside* « Podman OK, Skopeo KO, Kubernetes inconnu ». Scorecard : n/a (hors GitHub). Le seuil le placerait sur le chemin critique : c'est **un changement de verdict, donc une décision du propriétaire**. | [doc 04](../../../docs/04-sante-projets.md), lignes 119, 134 et 161 |
| (même ligne) Go employés aujourd'hui | Go 1.24.7 (banc B) et Go 1.26.10 (tâche `outils:go-toolchain`), par `mise.toml`. Go amont 1.26.11 pour le deb de la 07d, « À surveiller, chemin critique » depuis le 26/11. La branche Nix (`claude/nix-flake-s3-cache-b7dd5c`, tête `e1304e95`), gardée à part, construit sample-app depuis hex0 (commit `809d369b`, jalon B15, lu dans le journal git local). Rien de cette branche n'est fusionné ici. | [`mise.toml`](../../../mise.toml), ligne 13 ; [doc 04](../../../docs/04-sante-projets.md), lignes 148 et 223 |
| Images mock et sbuild reconstruites | **Déjà reconstruites par la plateforme**, au sens de la 05 : images des builders `70f8c412…` et `6de899ac…` reconstruites sur une plateforme recréée de zéro. Elles partent d'une **amorce figée** : l'image Rocky épinglée par digest, non signée d'après la recherche du 05/11. Pour la 06, la provenance de l'image de build n'est pas jugée par la porte (réserve de clôture). | [docs/03](../../../docs/03-validation-briques.md), lignes 29 et 30 ; [doc 04](../../../docs/04-sante-projets.md), §5 (Rocky, Debian) |
| Images Tekton reconstruites | **Épinglées par digest après revue**, non reconstruites. Les trois `release.yaml` en service (Pipelines v1.15.5 LTS, Chains v0.29.9, Triggers v0.37.2) citent **14 images distinctes** : 8 de Pipelines, 1 de Chains, 4 de Triggers et un busybox, remplacé par l'image airgap de k3s. Signatures amont non vérifiables avec la clé documentée. Les images de base des images ko ne sont pas relevées. | [`tekton.sh`](../08-trust-plane/tekton.sh), lignes 2 à 5 et 33 à 39 ; [`tekton-images.tsv`](../08-trust-plane/resultats/tekton-images.tsv) (29/10/2026) ; [`tekton-revue.log`](../08-trust-plane/resultats/tekton-revue.log), lignes 8 et 23 ; [doc 04](../../../docs/04-sante-projets.md), lignes 183 et 186 |
| Image Conforma reconstruite | **Pas d'image amont en service.** La porte de release emploie le binaire de release `ec` v0.10.42, contrôlé par son empreinte dans `mise.lock`. Il est placé, avec la bibliothèque `conforma/policy` v1.0.28, dans une image d'une couche sur base vide, assemblée par nous. L'image amont (`quay.io/conforma/cli:latest`) ne documente pas sa vérification. L'avenir de la porte est évalué dans une autre session : cette brique n'y touche pas. | [`politique.sh`](../08-trust-plane/politique.sh), lignes 53 à 56 et 97 à 99 ; [`mise.toml`](../../../mise.toml), ligne 27 ; [doc 04](../../../docs/04-sante-projets.md), ligne 184 |
| Image Zot reconstruite | **Zot ne tourne pas en image.** Le binaire v2.1.22 sert sous systemd sur `sc-stockage`. Il est contrôlé par le sha256 d'un `checksums.sha256.txt` non signé : aucune signature n'est publiée. Le seuil dit « images ». | [`zot.service`](../08-trust-plane/stockage/zot.service), ligne 1 ; [`stockage.sh`](../08-trust-plane/stockage.sh), ligne 32 ; [`verifier-outils.sh`](../../infra/verifier-outils.sh), ligne 128 ; [doc 04](../../../docs/04-sante-projets.md), ligne 185 |

**Précédent.** Le binaire de Kyverno v1.19.2 est construit depuis la source, puis posé en quatrième couche sur l'image officielle, dont les trois couches restent intactes. Décision « Image + politique », commit `6a093706`. C'est une reconstruction du binaire, pas de l'image entière ([`kyverno-admission.sh`](../08-trust-plane/kyverno-admission.sh), lignes 29, 30 et 54).

**Action écrite au doc 04** (ligne 194) : « reconstruire depuis les tags sources les images Tekton Pipelines, Chains et Triggers (ko), Conforma et Zot, puis les signer avec notre clé et inscrire leur provenance ; à défaut, les épingler par digest après revue documentée ». Le « à défaut » est déjà fait pour Tekton ; le seuil de la 11, lui, dit « reconstruites ».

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
- **docs/03**, lignes 60 et 143 : renvois de la 03 et de la 04.

Aucun de ces renvois n'est dans le seuil écrit de la 11, sauf les images citées. Les inclure ou non est une décision du propriétaire.

## Points qu'aucun document ne fixe

Ces points sont ouverts. Aucun n'est tranché ici, et la session n'y propose aucun seuil.

1. **Ce que « reconstruite » doit prouver.** Trois lectures sont possibles :
   - identique bit à bit à l'image amont ;
   - reproductible entre deux constructions chez nous ;
   - construite par la pipeline signée, avec provenance.

   Le doc 04 (ligne 194) ajoute « signer avec notre clé et inscrire leur provenance ».
2. **Où s'arrête la reconstruction.** Restent à situer :
   - les images de base des images ko, non relevées ;
   - le busybox ;
   - la toolchain Go qui construit les outils ;
   - les images de départ de mock et sbuild (amorce figée).
3. **Le Go de départ.** Trois candidats : StageX (le seuil), Go amont (en service pour la 07d) ou le Go construit depuis hex0 (branche Nix, gardée à part). **Aucune mesure archivée ne départage ces choix : la session ne fait pas de recommandation.**
4. **Zot.** Le seuil dit « image », mais le service est un binaire. Il faut choisir entre reconstruire le binaire et construire une image.
5. **Conforma.** Il faut dire s'il y a quelque chose à reconstruire, alors que la porte est évaluée dans une autre session.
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

## J1 proposé (non lancé) : relevé à distance, en lecture seule

Rien n'est installé ni exécuté depuis l'extérieur. Seuls des textes sont lus.

1. **Santé de ko** (`ko-build/ko`), absent du doc 04 : `tools/health/scorecard.sh` (`api.securityscorecards.dev`) et `gh api` (releases, dernier commit, signatures de release).
2. **Fraîcheur de StageX** : `codeberg.org/stagex/stagex` et `codeberg.org/stagex/signatures`, déjà cités au doc 00 (ligne 160). Points relus : dernière release, nombre de signataires, présence de Go.
3. **Recettes de construction aux tags en service**, par `gh api` (contenu de fichiers seulement) :
   - directive `go` ou `toolchain` des `go.mod` ;
   - `.ko.yaml` (image de base) de `tektoncd/pipeline` v1.15.5, `tektoncd/chains` v0.29.9 et `tektoncd/triggers` v0.37.2 ;
   - `go.mod`, `Makefile` et `Dockerfile` de `project-zot/zot` v2.1.22 ;
   - `go.mod` de `conforma/cli` v0.10.42.

Les points de périmètre 1 à 7 restent ouverts. Ils se tranchent après J1, avec le propriétaire.
