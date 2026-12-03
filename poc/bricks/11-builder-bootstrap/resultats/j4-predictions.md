# Brique 11, J4 : reproduire le binaire officiel de Zot v2.1.22 (prédictions, écrites avant le passage)

Choix du propriétaire : « Zot », réponse reçue à 2026-12-03T15:38:24Z à la question « Quelle suite pour la brique 11 ? ». Ce choix ne vaut que la préparation à sec. Le réseau demande un accord nommé.

Script : [`j4-zot.sh`](../j4-zot.sh).

## Étape `officiel` : faite avant l'accord (hôte seul, 15:39:29Z)

Journal : [`j4-officiel.log`](j4-officiel.log) ; buildinfo sans les lignes `dep` : [`j4-officiel-buildinfo.txt`](j4-officiel-buildinfo.txt).

Le binaire `zot` de mise est l'asset `zot-linux-amd64` de la release v2.1.22, celui que sert `sc-stockage`. Sa sha256 est égale à l'épinglage de la 08 (`33b9b5bf…`).

- **Construction** : go1.27.1, module `zotregistry.dev/zot/v2` v2.1.22, paquet `cmd/zot`.
- **Réglages** : `-buildmode=pie`, `-tags=events,imagetrust,lint,metrics,mgmt,profile,scrub,search,sync,ui,userprefs`, `GOEXPERIMENT=jsonv2`, `-trimpath`, `CGO_ENABLED=0`.
- **Source** : `vcs.revision=6bbc7e56…`, `vcs.modified=false`.
- **Modules** : 473 lignes `dep`, toutes avec une somme `h1:` (pas de vendor), aucun remplacement.
- **Binaire strippé** (aucune section `.symtab`) : des `-ldflags` existent, mais Go ne les inscrit pas avec `-trimpath`.

## Ce que le passage touchera

| Étape | Touche | Accord |
|---|---|---|
| `sources` | **Réseau** : `git clone --depth 1 --single-branch --branch v2.1.22 https://github.com/project-zot/zot.git`, git sans configuration de l'hôte | **nommé** |
| `modules` | **Réseau** : `go mod download` de la **liste fermée** des 473 `module@version` des lignes `dep` de l'officiel, dans un cache propre à la brique (`~/.cache/supply-chain-poc/11/j4/gomodcache`), `GOPROXY=https://proxy.golang.org` sans `direct`, `GOSUMDB=sum.golang.org`. Puis `go mod verify`, sommes `h1:` comparées aux `ziphash`, arbre contrôlé propre. Sortie brute gardée hors git (chemins au nom de comptes), comptes seulement au journal. **Repli** `modules-graphe` (graphe entier du `go.mod`) si la construction en réclame d'autres | **nommé, même accord** |
| `recette` | Hôte seul : lecture du Makefile et du workflow de release au tag | — |
| `construire`, `comparer` | Hôte seul, hors réseau | — |

Le passage se fera en **deux temps**. D'abord `sources`, `modules` et `recette`. Ensuite, une fois les `-ldflags` écrits d'après la recette (`LDFLAGS_ZOT`), `construire` et `comparer`. Les `-ldflags` ne sont pas devinés : ils sont écrits au vu du Makefile.

## Prédictions

| # | Prédiction |
|---|---|
| Z1 | Le clone aboutit, et sa tête est égale au `vcs.revision` de l'officiel et au commit relevé en J1 (`6bbc7e56db2b`). Le dépôt n'a pas de dossier `vendor` |
| Z2 | `go mod download` et `go mod verify` aboutissent. Les 473 versions des lignes `dep` sont présentes dans le cache |
| Z3 | Le Makefile fixe des `-ldflags` avec `-s -w`, l'origine du binaire strippé, et des `-X` de version ou de commit |
| Z4 | **Risque fort** : l'étiquette `ui` embarque les fichiers de l'interface web (zui), que le Makefile télécharge à part, depuis une release d'un autre dépôt, et qui ne sont pas dans le clone. Si c'est le cas, la construction demandera ce téléchargement : nouvel accord, avec la version épinglée lue dans le Makefile |
| Z5 | Si Z4 est levée, le binaire reconstruit est **identique au bit près** (confiance **basse à moyenne**, plus basse que pour Tekton). Il y a plus de réglages, des `-ldflags` à reconstituer, des modules hors vendor, et une construction de release (workflow GitHub) peut-être différente du Makefile |

## Compléments avant l'accord (après relecture du conseiller, qui a eu lieu après le commit `cf06efaa`)

- **Valeurs injectées par `-X`, lues dans l'officiel** ([`j4-officiel-version.log`](j4-officiel-version.log)) :
  - `commit` : `v2.1.22-0-g6bbc7e5` ;
  - `binary-type` : `-events-imagetrust-lint-metrics-mgmt-profile-scrub-search-sync-ui-userprefs` ;
  - `go version` : `go1.27.1` ;
  - `distribution-spec` : `1.1.1`.

  Le relevé de la 08c donnait déjà ce commit. **Écart** : pour les lire, le binaire officiel de mise, déjà installé et déjà employé par les bancs, a été lancé avec `--version`, dans un espace de noms réseau vide. Le code cloné, lui, ne sera jamais exécuté.
- **Profondeur du clone.** Le `commit` a la forme d'un `git describe --tags --long`, avec un identifiant abrégé à **7** caractères. C'est le minimum de git, et un clone de profondeur 1 (peu d'objets) donne aussi 7. La profondeur 1 est gardée. Si le Makefile calcule autrement, la recette le montrera avant `construire`.
- **Étape `modules` réécrite** : liste fermée, codes de retour testés (arrêt sur échec), sommes comparées, arbre contrôlé, sortie brute hors git.
- **`construire`** : garde-fous de J2 et J3 remis (tête égale à `vcs.revision`, arbre propre).
- **`recette`** : règle `binary` entière, `fetch-depth` du workflow, `git check-ignore` sur `pkg/extensions/build`. L'officiel porte `vcs.modified=false` : les fichiers de l'interface sont donc dans le dépôt, ou exclus par git.
- **Contrôle de configuration de `sources`** éprouvé à sec, ligne exacte du script : vide.

| # | Prédiction ajoutée |
|---|---|
| Z3' | Les `-ldflags` du Makefile contiennent `-s -w` et des `-X` qui produisent exactement les quatre valeurs ci-dessus |

## Premier temps (« Lance J4 », réponse du propriétaire à 2026-12-03T15:44:23Z)

D'un trait, de 15:44:29Z à 15:45:53Z. Journaux : [officiel](j4-officiel.log), [sources](j4-sources.log), [modules](j4-modules-passage1.log), [recette](j4-recette.log) ; contrôle local refait : [modules-controle](j4-modules-controle.log) (15:46:45Z).

| # | Résultat |
|---|---|
| Z1 | **Tenue**. Clone de 17 Mo, sans `vendor`, arbre propre. Tête égale au `vcs.revision` de l'officiel et au commit de J1 (`6bbc7e56…`). L'étiquette `v2.1.22` est légère (objet `commit`). Le commit pointé porte **1 bloc de signature** (`gpgsig`), non vérifié faute de clé épinglée |
| Z2 | **Tenue après correction du script**. `go mod download` de la liste fermée : code 0, 473 modules, cache de 3,3 Go (espace libre avant : 133 Go). Arbre resté propre. Deux défauts du script au passage 1 : `go mod verify` n'accepte pas d'argument (code 123) ; la lecture des lignes `dep` décalait les champs (0 somme égale annoncée). Contrôle local refait : **473 sommes `h1:` sur 473 égales à celles de l'officiel**. Chaque `ziphash` est écrit par `go mod download` après contrôle contre `go.sum` et sum.golang.org |
| Z3 | **Tenue**. Règle `binary` (Makefile, ligne 206) : `-buildmode=pie`, `-tags $(BUILD_LABELS)`, `-trimpath`, `CGO_ENABLED=0`, `GOEXPERIMENT=jsonv2` et `-ldflags "-X …ReleaseTag=${RELEASE_TAG} -X …Commit=${COMMIT} -X …BinaryType=$(extended-name) -X …GoVersion=${GO_VERSION} -s -w"`. Paquet `pkg/buildinfo` de `zotregistry.dev/zot/v2` (`MODULE_PATH := $(shell go list -m)`) |
| Z4 | **Réalisée**. La règle `binary` dépend de la cible `ui` quand l'étiquette `ui` est posée. `pkg/extensions/extension_ui.go` embarque `pkg/extensions/build/`, exclu par `.gitignore`, ligne 15 : c'est pourquoi l'officiel porte `vcs.modified=false`. La cible `ui` télécharge `https://github.com/project-zot/zui/releases/download/commit-8e8457d/zui.tgz` (`ZUI_VERSION := commit-8e8457d`), **sans somme ni signature**. **Nouvel accord nécessaire** |

**Origine de l'asset de release** : `.github/workflows/build.yaml`, ligne 80, `make binary …` avec les valeurs par défaut du Makefile. Matrice `linux/amd64`, Go pris dans `.go-version` (`1.27.x`). Le `commit` de l'officiel (`v2.1.22-0-g6bbc7e5`) est celui de `git describe --always --tags --long`, et non le `COMMIT=<étiquette>-<sha>` de l'image stacker (`publish.yaml`).

**`-ldflags` reconstitués d'après la recette** (`LDFLAGS_ZOT`), avant toute construction :

```
-X zotregistry.dev/zot/v2/pkg/buildinfo.ReleaseTag=v2.1.22 -X zotregistry.dev/zot/v2/pkg/buildinfo.Commit=v2.1.22-0-g6bbc7e5 -X zotregistry.dev/zot/v2/pkg/buildinfo.BinaryType=-events-imagetrust-lint-metrics-mgmt-profile-scrub-search-sync-ui-userprefs -X zotregistry.dev/zot/v2/pkg/buildinfo.GoVersion=go1.27.1 -s -w
```

`ReleaseTag` vaut `git describe --tags --abbrev=0`, soit `v2.1.22` : c'est une prédiction, car `--version` ne l'affiche pas. Les trois autres valeurs sont lues dans l'officiel.

## Second temps, prédictions écrites avant l'accord pour zui

| # | Prédiction |
|---|---|
| Z6 | `zui.tgz` (`commit-8e8457d`) se télécharge et s'extrait sous `pkg/extensions/build`, et l'arbre reste propre pour git. Sa sha256 est relevée. Aucune somme publiée n'est connue : son contenu n'est vérifié que par l'égalité finale du binaire, puisqu'il est embarqué |
| Z7 | La construction hors réseau aboutit avec les 473 modules, sans réglage non appliqué. Si elle réclame d'autres fichiers `.mod` du graphe : repli `modules-graphe`, déjà accordé |
| Z5 | Binaire **identique au bit près**, confiance moyenne : la recette et toutes les valeurs injectées sauf une sont maintenant lues |

## Compléments du premier temps (après relecture du conseiller, qui a eu lieu après le commit `b9162f1e`)

- **Recette mesurée** ([`j4-recette.log`](j4-recette.log) ; passages précédents archivés : `-passage1`, `-passage2`). Mesuré dans le clone, hors réseau :
  - `MODULE_PATH` : `zotregistry.dev/zot/v2` ;
  - `git describe --always --tags --long` : **`v2.1.22-0-g6bbc7e5`**, égal à l'officiel ;
  - `git describe --tags --abbrev=0` : **`v2.1.22`**, donc `ReleaseTag` est mesuré, plus seulement prédit ;
  - arbre suivi non modifié ;
  - `.go-version` : `1.27.x`.

  Le journal reprend aussi la règle `add-extensions` (ordre des étiquettes), `build-metadata` (`go list`, sans effet sur l'arbre), les étapes de `build.yaml` jusqu'à `make binary` (lignes `uses:` exclues : noms de comptes tiers) et le `.gitignore` entier.
- **Entrées exclues de git.** Deux directives `//go:embed` dans tout le clone :
  - `pkg/debug/gqlplayground` (`index.html.tmpl`, présent, et l'étiquette `debug` n'est pas posée) ;
  - `pkg/extensions/extension_ui.go:20` (`build/*`, absent).

  Neuf fichiers Go générés sont suivis par git. Aucune autre entrée manquante n'apparaît au chargement du graphe.
- **Z7 jugée avant l'accord.** `go list -deps` de `./cmd/zot`, mêmes étiquettes, hors réseau : **17 erreurs de module manquant** avec la seule liste fermée.
  - **Repli `modules-graphe` lancé**, sous l'accord « Lance J4 » qui le nommait ([journal](j4-modules-graphe.log), 15:50:40Z) : graphe entier, code 0, **565 modules, 4,1 Go**, arbre resté propre.
  - Rechargement : 3 641 paquets, **0 module manquant**. Il ne reste qu'une erreur, le motif `build/*` sans fichier.
- **Étape `zui` réécrite** :
  - la redirection de GitHub est lue (`%{redirect_url}`, sans `-L`), puis suivie seulement si elle est en https vers `github.com` ou `*.githubusercontent.com`. Seul l'hôte est journalisé : l'adresse porte une signature temporaire ;
  - l'archive doit être non vide et un gzip valide ;
  - ses membres doivent tous être des fichiers ou dossiers ordinaires sous `build/`, sans chemin absolu, `..` ni lien. Ce contrôle a été **éprouvé à sec** sur trois archives fabriquées en local : la saine est acceptée, le lien et le fichier hors de `build/` sont refusés ;
  - après extraction, chaque fichier est cherché tel quel dans le binaire officiel ;
  - le garde-fou de `construire` teste la directive réelle (`build/*`), plus un nom deviné.

| # | Prédiction ajoutée |
|---|---|
| Z8 | La redirection mène à un hôte `*.githubusercontent.com`. Tous les fichiers extraits se retrouvent tels quels dans le binaire officiel (Go embarque les fichiers sans les compresser). Si c'est le cas, un écart final ne pourra plus venir de l'archive |

## Second temps (« Lance la suite de J4 », réponse du propriétaire à 2026-12-03T16:11:04Z) : **identique au bit près**

D'un trait, de 16:11:13Z à 16:12:42Z. Journaux : [zui](j4-zui.log), [construire](j4-construire.log), [comparer](j4-comparer.log).

| # | Résultat |
|---|---|
| Z6 | **Tenue**. Requête à github.com, HTTP 302 vers **`release-assets.githubusercontent.com`**, suivie en https. `zui.tgz` : 1 142 636 octets, gzip valide, sha256 `5221a4fa7749fb1ac925c840b2e68865b5e15967fdc9c58f0a7b65433c98a0dc`. 36 membres, tous ordinaires sous `build/`. Extrait ; arbre toujours propre pour git |
| Z8 | **Tenue** : **34 fichiers extraits sur 34 retrouvés tels quels dans le binaire officiel** |
| Z7 | **Tenue** : construction hors réseau en 87 s, avec le graphe complet. Réglages du buildinfo appliqués, `-ldflags` de la recette ; aucun réglage non appliqué |
| Z5 | **Tenue** : sha256 **`33b9b5bfe05d6788c076de951a01920477dbd6395c330146e23cc2340073e52e`** des deux côtés (226 423 084 octets), égale à l'épinglage de la 08 ; buildinfo complets égaux, avec les 473 `dep` |

**Précisions après relecture du conseiller** (qui a eu lieu après le commit `a976a630`) :

- Z2 mesure un téléchargement en code 0 et des sommes égales à celles de l'officiel. La consultation de sum.golang.org n'est pas tracée pour ces 473 modules, et le cache est effacé.
- La sha256 `33b9b5bf…` a été relevée sur `sc-stockage` par la 08c le 05/11/2026. `sc-stockage` n'est pas relu le 03/12.
- Une seule construction : la reproductibilité chez nous n'est pas mesurée pour Zot.
