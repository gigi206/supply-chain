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
