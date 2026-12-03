# Brique 11, J2 : reproduire le binaire officiel du contrôleur de Chains v0.29.9 (prédictions, écrites avant le passage)

Cible choisie : « Chains v0.29.9 », réponse du propriétaire à 2026-12-03T14:33:27Z, sur la question « Par quelle cible commence la reconstruction ? ». Ce choix ne vaut que la préparation à sec. Le passage attend un accord nommé.

Méthode, celle du précédent Kyverno (08, [`kyverno-correctif-c-reproduction.log`](../../08-trust-plane/resultats/kyverno-correctif-c-reproduction.log)) :

1. Lire le binaire officiel dans l'image en service.
2. Reconstruire au tag, hors réseau.
3. Comparer.

Ni ko, ni image, ni signature, ni mise en service. Script : [`j2-chains.sh`](../j2-chains.sh).

## Ce que le passage touche

| Étape | Touche | Accord |
|---|---|---|
| `officiel` | **Lecture anonyme du vrai Zot** (`192.168.161.13:5000`) : manifeste amd64 `2200972d…` de `amont/tektoncd/chains/…/cmd/controller` et ses couches (3 d'après la 19). Aucune écriture. Fichiers copiés sous `~/.cache/supply-chain-poc/11/j2` | **nommé, à demander** |
| `construire` | Hôte seul, dans un espace de noms réseau vide (`unshare --net`) : clone local du clone de la 08 (`src29`), Go de mise | compris dans le même accord |
| `comparer` | Hôte seul | idem |

## Bancs à sec (faits, sans lire Zot)

| Banc | Buildinfo d'entrée | Résultat |
|---|---|---|
| [1](j2-banc-a-sec-1.log) (14:35:33Z) | Fictif : go1.26.10, `-trimpath=true`, `CGO_ENABLED=0`, `vcs=git`, sans `-ldflags` | Construit hors réseau en 50 s ; sha256 `8bc86a27…` ; 306 modules `dep` ; `mod` en pseudo-version `v0.0.0-20261022071925-89219ea5443f` ; `vcs.modified=false` |
| [2](j2-banc-a-sec-2.log) | Le même, avec `mod … v0.29.9` | Étiquette locale `v0.29.9` posée sur le commit, mais **même sha256 et même pseudo-version** : l'étiquette locale ne change pas la version inscrite. Cause non établie |
| [3](j2-banc-a-sec-3.log) (14:43:22Z, après relecture du conseiller) | Fictif : `mod … v0.29.9+dirty`, `vcs.modified=true`, `-tags=essai` | Arbre rendu « sale » par un fichier non suivi vide : `vcs.modified=true` et suffixe `+dirty` reproduits ; version toujours en pseudo-version ; `-tags=essai` signalé « NON APPLIQUÉ » ; sha256 `5b46ea3d…` |

Le passage 3 suit la relecture du conseiller, qui a eu lieu **après** le commit `b582e709` :

- lecture rendue anonyme par une configuration docker vide ;
- nom du membre `ko-app/controller` toléré avec `./` ou `/` en tête (éprouvé sur deux couches fabriquées en local) ;
- restes des passages effacés en tête d'étape ;
- arbre « sale » traité, `GOAMD64` appliqué, réglages non appliqués listés.

Les caches des bancs (1,8 Go de cache de compilation) sont effacés : le passage repartira de zéro.

**Écart à signaler** : la préparation annoncée était « prédictions et script ». Les bancs ont aussi **compilé trois fois le contrôleur sur l'hôte**, en local et hors réseau, sans rien installer.

## Prédictions

| # | Prédiction | Ce qui la tranche |
|---|---|---|
| Q1 | Le manifeste lu a le digest `2200972d…`. Une seule couche porte `ko-app/controller`. Aucune sha256 du binaire officiel n'est archivée dans la 08 ni dans la 19 : `48b2a801…`, dans le journal de la 19, est le binaire de l'essai modifié. La valeur attendue n'est donc pas épinglée | `j2-officiel.log` |
| Q2 | Le binaire officiel est construit en **go1.26.10** (lecture de la 19), avec `-trimpath=true` et `CGO_ENABLED=0` | `j2-officiel-buildinfo.txt` |
| Q3 | La construction aboutit hors réseau, avec le Go lu en Q2, présent parmi les toolchains de mise | `j2-construire.log` |
| Q4 | **Le binaire reconstruit est identique au bit près à l'officiel.** Prédiction tenue avec une confiance moyenne. Risques connus : la ligne `mod` (bancs 1 à 3 : une étiquette locale ne change pas la pseudo-version ; si l'officiel porte `v0.29.9`, le premier test, local, sera de vérifier que git voit l'étiquette dans l'espace de noms de la construction), les `-ldflags` de la release, un réglage non appliqué | `j2-comparer.log` |
| Q5 | En cas d'écart, il porte sur les lignes du buildinfo (version du module, `-ldflags`, `vcs.*`), et la liste des modules `dep` est identique | `j2-comparer.log` |
| Q6 | Si `sc-stockage` est arrêtée ou si Zot refuse la lecture anonyme, `officiel` s'arrête en « NON JUGÉ » : la VM n'est pas démarrée et aucun identifiant n'est employé | `j2-officiel.log` |

## Passage 1 (« Lance J2 », réponse du propriétaire à 2026-12-03T15:02:16Z) : non jugé

De 15:02:21Z à 15:02:25Z ([officiel](j2-officiel-passage1.log), [construire](j2-construire-passage1.log), [comparer](j2-comparer-passage1.log)).

- `crane manifest` échoue sur `192.168.161.13:5000` : « no route to host », en https puis en http. crane retente en http clair, comme il le fait pour une adresse privée. Seule la requête `GET /v2/` est partie, sans identifiant ni contenu, et n'a pas abouti.
- **Q6 tenue** : arrêt en « NON JUGÉ », sans identifiant, sans démarrer de VM et sans rien tenter d'autre. `construire` et `comparer` s'arrêtent aussi en « NON JUGÉ ».
- **Q1 à Q5 : non jugées.**
- **Cause non établie.** `sc-stockage` peut être arrêtée, ou le réseau de l'hôte vers les VM peut être coupé. L'état des VM n'est pas lu : c'est une action sur les VM, soumise à l'accord du propriétaire.
