# gomod téléchargé par le vrai go : cadrage et prédictions, à sec

Écrit le 2026-12-06, après les décisions relevées à 22:32:42Z (« gomod d'abord »), **avant le premier `go mod download`** et
avant tout code. Le cadre général est [cadrage-binaires-origine.md](cadrage-binaires-origine.md). La référence est Hermeto 0.64.0
(sources hors git, citées en fichier et ligne).

## 1. Mesures préalables (lectures seules, non prédites)

- **Sorties existantes** des cas go-oras et go-yq (`~/.cache/supply-chain-argo-l3/fermetures/reel`). `nous` est la sortie de
  closure, `hermeto` celle de Hermeto. Le go qui a fait la sortie de Hermeto n'est pas connu.

  | Cas | Zips de `go.sum` | `nous` : `.zip` et `.mod` | `hermeto` : `.zip` et `.mod` | `hermeto` : autres fichiers |
  |---|---|---|---|---|
  | go-oras | 35 | 35 et 39 | 27 et 32 | 27 `.info`, 27 `.ziphash`, 7 sous `sumdb/` |
  | go-yq | 41 | 41 et 48 | 33 et 43 | 33 `.info`, 33 `.ziphash`, 7 sous `sumdb/` |

- **Comparaison des modules** (tri `LC_ALL=C`) : tous les zips de la sortie de Hermeto sont dans celle de closure. closure a
  8 zips de plus dans chaque cas.
  - go-oras : quicktest, go-cmp, kr/pretty, kr/text, go-internal, testify, `go.yaml.in/yaml/v3`, `gopkg.in/check.v1`.
  - go-yq : alecthomas/assert, go-spew, go-test/deep, gotextdiff, go-difflib, testify, go-cty-debug, `gopkg.in/yaml.v3`.

  Ce sont surtout des modules de test. Hermeto prévient que d'autres commandes go téléchargent aussi, par effet de bord
  (`gomod/main.py`:732). On ne peut donc pas tirer « l'ensemble de `go mod download` » de ces sorties.
- **Lignes `go`** : sample-app `go 1.24`, go-yq `go 1.26.0`, go-oras `go 1.26.7`.
- **Chaînes Go présentes** :
  - par mise, la 1.24.7 seule (`1`, `1.24` et `latest` pointent sur elle) ;
  - sous `~/go/pkg/mod/golang.org/toolchain`, les 1.26.0, 1.26.6 et 1.27.3, téléchargées un jour par un `GOTOOLCHAIN=auto`.
    Leur origine n'est pas vérifiée.
- **Réglages du binaire** : `go env -json` de go 1.24.7 (`env -i`, `GOENV=off`) donne 46 clés. Deux d'entre elles lancent un
  programme : `GOAUTH`, qui peut nommer une commande, et `GOCACHEPROG`.
- **Plancher de Hermeto** : go reçoit le vrai `PATH` et le vrai `HOME` (`gomod/go.py`:163-170). Il lit donc le fichier de
  `go env -w` et le `.netrc` de l'utilisateur. Hermeto fixe `GOPATH`, `GO111MODULE`, `GOCACHE`, `GOMODCACHE`,
  `GOSUMDB=sum.golang.org` et `GOTOOLCHAIN=auto`, et `GOPROXY` seulement s'il y a un mandataire (`gomod/main.py`:749-760). Il
  choisit une chaîne installée de version au moins égale, sinon il en télécharge une (`gomod/go.py`:460-490).

**Correction du cadrage général** : « pour gomod, la forme ne change pas » est faux. L'arborescence `cache/download` reste
la même, mais le contenu change : plus `.info`, `.ziphash` et `sumdb/` chez Hermeto, et moins de modules.

## 2. Conception proposée

1. **Avant go, inchangé** :
   - lecteur gomod ;
   - refus d'un module requis sans ligne `h1:` ;
   - confinement de `go.work` ;
   - règles de `vendor/`.

   go travaille sur une **copie jetable** des sources. closure garde le `go.sum` lu **avant** go : son contrôle n'en dépend
   pas. Le README, section 3, mesure déjà pourquoi : T1B, GN, GV, et GT1 à GT4, où go recopie un h1 altéré.
2. **Une seule commande** : `go mod download -json`, avec ou sans arguments selon D-G2. Pas de `go list`, de
   `go telemetry`, de `go clean` ni de `go mod vendor`.
3. **Environnement** : `env -i`, puis chaque réglage en trois classes.
   - **Fixés** :
     - `GOTOOLCHAIN=local` ;
     - `GOENV=off` ;
     - `GOFLAGS` vide ;
     - `GOPROXY` : une URL seule, sans `direct` ni `off` (proxy.golang.org, ou le mandataire selon la règle validée) ;
     - `GONOPROXY`, `GOPRIVATE`, `GONOSUMDB` et `GOINSECURE` vides ;
     - `GOVCS=*:off` ;
     - `GOSUMDB=sum.golang.org` ;
     - `GOAUTH=off`, ou un `.netrc` temporaire en mode 0600 si le mandataire a un identifiant, comme Hermeto
       (`gomod/main.py`:767-769) ;
     - `GOCACHEPROG` vide ;
     - `GOMODCACHE`, `GOCACHE`, `GOPATH`, `GOTMPDIR` et `HOME` dans un dossier neuf ;
     - `GO111MODULE=on` ;
     - `GOWORK` : le `go.work` admis par closure, sinon `off` ;
     - `PATH` : le seul dossier de go.
   - **Vidés** : tout le reste (`env -i`).
   - **Refusés** (par go sous `local`) : une ligne `go` ou `toolchain` au-dessus de la chaîne choisie.
4. **Après go** :
   - `go.mod`, `go.sum` et `go.work` de la copie doivent être inchangés, sinon c'est un refus ;
   - chaque `.zip` et chaque `.mod` de `cache/download` est recontrôlé par closure (h1 recalculé) contre le `go.sum` lu
     avant ;
   - un `.zip` ou un `.mod` absent de ce `go.sum` est refusé ;
   - les autres fichiers relèvent de D-G3.
5. **Règles validées que le téléchargement par go contourne** :
   - **hôtes revus et redirections** : remplacés par le `GOPROXY` à une URL fixé par closure. Les hôtes réellement joints
     sont N, à relever par le journal du mandataire de banc ;
   - **mandataire** : gardé, avec la même règle (une URL, sans `direct`) ;
   - **`--cache`** : N. Une piste est `GOPROXY=file://<cache>,<proxy>`, avec repli sur 404 ou 410 seulement. Sans mesure, la
     clé est refusée pour gomod.

## 3. Décisions qui reviennent au propriétaire

- **D-G1, chaîne Go au prefetch** : `GOTOOLCHAIN=local` avec une chaîne présente de version au moins égale à la ligne `go`,
  sinon refus. L'autre voie est `auto`, où go télécharge et exécute une chaîne, vérifiée par sum.golang.org, comme Hermeto. Pour
  le banc, go-oras et go-yq demandent 1.26.x :
  - installer une chaîne 1.26 par mise, avec ton accord ;
  - ou prendre la 1.27.3 déjà présente sous `~/go/pkg/mod`, d'origine non vérifiée ;
  - ou mesurer d'abord sample-app seul, avec go 1.24.7.
- **D-G2, ensemble des modules** :
  - go décide : `go mod download` sans argument, comme Hermeto. La fermeture perd les 8 modules relevés en section 1.
    L'égalité avec l'oracle gelé ne tient plus pour gomod, et les composants du SBOM changent ;
  - ou go télécharge la liste de `go.sum` : `go mod download -json <module>@<version>…`, dans l'ordre du lecteur. C'est
    toujours le vrai go qui télécharge, et l'égalité avec l'oracle et le SBOM restent.
- **D-G3, fichiers en plus** :
  - n'entrent que les `.zip` et `.mod` contrôlés (forme actuelle de closure) ;
  - ou tout ce que go écrit (forme de Hermeto), avec `.info`, `.ziphash` et `sumdb/`, qu'aucun `go.sum` ne vérifie.
- **D-G4, `vendor/`** : Hermeto ne télécharge pas quand le projet vendorise (`gomod/main.py`:732), alors que la comparaison
  validée de closure demande les zips. Deux choix :
  - dans le chapitre : go télécharge aussi pour un projet vendorisé, ce qui est à mesurer ;
  - ou hors du chapitre : closure garde son téléchargement pour la comparaison de `vendor/`, comme exception nommée.

## 4. Prédictions (à tenir après les décisions, avant le code)

| N° | Prédiction |
|---|---|
| GM1 | Sous l'environnement de la section 2, la trace `strace -f -e execve` du téléchargement ne montre que go (et la chaîne choisie) : aucune exécution de git, ni d'un programme de `GOAUTH` ou de `GOCACHEPROG` |
| GM2 | Témoin VCS : avec `GOPROXY=<proxy>,direct` et sans `GOVCS`, un module absent du proxy de banc fait lancer git (execve vu). Sous la section 2, refus sans execve de git |
| GM3 | Témoin de chaîne : `toolchain go1.99.0` dans `go.mod`. Sous `local`, refus, et le journal du proxy n'a aucune requête `golang.org/toolchain`. Sous `auto`, la requête apparaît |
| GM4 | Témoin `GOAUTH` : une commande canari dans `GOAUTH` passée à go s'exécute (canari écrit). Avec `env -i` et `GOAUTH=off`, le canari reste muet |
| GM5 | Témoin `GOENV` : un fichier `go env -w` qui met `GOPROXY=direct` et `GOFLAGS=-mod=mod` est suivi par go s'il est lu. Sous `GOENV=off`, il est ignoré |
| GM6 | `go.mod`, `go.sum` et `go.work` de la copie sont inchangés après go, sur tous les cas Go du banc |
| GM7 | Zip altéré servi par un proxy `file://` de banc : go refuse (somme différente de `go.sum`) et closure aussi. Témoin du contrôle propre à closure : un zip altéré **après** go dans `cache/download` est refusé par closure seule |
| GM8 | Ensemble : sous D-G2 « go décide », les zips de go-oras et go-yq sont ceux de la sortie de Hermeto (27 et 33). Sous « liste de `go.sum` », ce sont ceux de closure (35 et 41), et la fermeture est égale à l'oracle (même deps/ et `closure.json`) |
| GM9 | Construction hors réseau de sample-app (rejeu, `GOFLAGS=-mod=readonly`, `GOPROXY` en `file://`) : mêmes sommes de binaires qu'au rejeu 24, quelle que soit D-G2 |
| GM10 | Les refus gomod de l'oracle et les témoins négatifs gomod restent tenus (module sans `h1:`, `vendor/` différent, `go.work` hors des sources) ; le banc des lecteurs garde 0 ÉCART |
| GM11 | La sortie des cas `gomod_*` du corpus de Hermeto par la façade est égale à celle de Hermeto 0.64.0 sous D-G2 « go décide » et D-G3 « forme de Hermeto » ; elle n'est pas égale sous les autres choix (écart nommé) |
| GM12 | `go mod download -json` fonctionne sur un proxy `file://` fait de la sortie de Hermeto (avec `.info`) ; sur la sortie de closure (sans `.info`) : N |

Les témoins sont mesurés avec go 1.24.7 sur sample-app, sauf GM8 et GM11, qui attendent D-G1. Rien n'est poussé ni installé
sans accord.

## Additif avant les questions, après relecture du conseiller

- **Chaîne Go 1.26.10 d'origine contrôlée** : la tâche `outils:go-toolchain` de `mise.toml` (l. 71-77) prend Go 1.26.10 comme
  module `golang.org/toolchain`, vérifié par sum.golang.org, dans `~/.cache/supply-chain-poc/outils/gomodcache`. On y trouve aussi
  1.26.9, 1.26.11, 1.27.1 et 1.27.3, dont la 1.27.3 par la tâche `outils:go-1.27` (l. 79-85). La 1.26.10 couvre go-oras (1.26.7)
  et go-yq (1.26.0) sans rien installer. La 1.27.3 de `~/go/pkg/mod`, d'origine non vérifiée, n'est pas proposée.
- **sumdb** : les 7 fichiers `sumdb/` de la sortie de Hermeto sont des tuiles (`sum.golang.org/tile/8/…`), et un dossier
  `lookup/golang.org` y existe. Cela fait penser à une recherche de chaîne d'outils sous `auto`, sans que ce soit établi.
  Prédiction **GM13** : sous la section 2, avec tous les modules dans `go.sum`, go ne fait aucune requête à `sum.golang.org` et
  n'écrit pas de `sumdb/`. Le téléchargement passe donc sous `unshare -rn` avec un `GOPROXY` en `file://`.
- **`--cache`** : son refus pour gomod est un **choix de session, à valider**. `diff_fermetures.py` donne un cache à go-oras, à
  go-yq et aux cas `vendor/`. Sans `--cache`, ces cas doivent être nourris par un proxy `file://` de banc, ou par le réseau.
- **`vendor/`** reste dans le chapitre, en mesure. Le propriétaire n'est consulté que si go ne peut pas télécharger dans un
  projet vendorisé.
- **GM8** : « 27 et 33 » est une prédiction. Sous « liste de `go.sum` », l'égalité avec l'oracle est N, car closure écrit 39 et
  48 `.mod` pour 35 et 41 zips. Que go télécharge aussi ces fichiers `go.mod` seuls quand on lui donne des arguments n'est pas
  mesuré.

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-06T22:57:41Z)

- **D-G1** : « local, sinon refus (Recommandé) ». `GOTOOLCHAIN=local` : aucune chaîne n'est téléchargée ni exécutée au
  prefetch. Une ligne `go` au-dessus de la chaîne présente fait refuser. Au banc, la chaîne est la 1.26.10 de
  `outils:go-toolchain`. L'image de prefetch devra porter une chaîne par ligne `go` des projets (Q7).
- **D-G2** : « go décide ». C'est `go mod download -json` sans argument, comme Hermeto. Pour gomod, la fermeture n'est plus
  égale à l'oracle gelé, et les composants du SBOM changent : ce sont des écarts attendus, à mesurer (GM8, prédiction 27 et 33).
- **D-G3** (fichiers en plus) : pas encore tranchée. Réponse : « la session btw va te dire quoi faire (attend sa réponse) ».
  Rien n'est codé ni mesuré avant cette réponse.

## D-G3 : réponse transmise par la session « btw » (message reçu après 22:57:41Z), et prédictions de mesure

Le propriétaire a renvoyé D-G3 à la session « btw » (« la session btw va te dire quoi faire (attend sa réponse) »). Elle
transmet l'avis de son conseiller : **ne pas trancher maintenant, fixer la liste par une mesure dans ce chapitre**, et garder la
règle validée « rien n'entre sans contrôle ». Ses lectures ont été vérifiées ici sur la sortie de Hermeto de go-oras
(`dario.cat/mergo` v1.0.2) :
- **`.ziphash`** : il vaut `h1:85+piFYR1tMbRrLcDwR18y4UKJ3aH1Tbzi24VRW1TK8=`, égal à la ligne de `go.sum`. Il est donc
  contrôlable. La question D-G3 disait à tort « qu'aucun `go.sum` ne vérifie » : c'est faux pour ce fichier.
- **`.info`** : il porte `Version` (contrôlable), `Time` et `Origin` (VCS, URL, empreinte, référence). Le verrou ne porte ni
  `Time` ni `Origin`. Le dossier a aussi un fichier `list` et un `.lock`.
- **Usage** : closure et la façade servent la fermeture en `GOPROXY=file://…/cache/download` avec `GOSUMDB=off`
  (`internal/environment/environment.go` l. 123-131). La façade prend ces variables par `environment.PrepareExcept`
  (`internal/hermeto/fetch.go` l. 273-283). Hermeto sert le même dossier en `GOPROXY` et s'en sert aussi comme `GOMODCACHE`
  (`gomod/main.py`:567-571).

Issue probable si les `.info` sont demandés : une voie médiane. Entreraient les `.ziphash` contrôlés contre `go.sum`, et les
`.info` dont la `Version` est contrôlée, avec `Time` et `Origin` déclarés non vérifiés. `sumdb/` resterait dehors : GM13 prévoit
que go n'en écrit pas sous `local`.

| N° | Prédiction |
|---|---|
| GM14 | go-oras et go-yq se construisent hors réseau (`unshare -rn`, go 1.26.10, `GOTOOLCHAIN=local`, `GOFLAGS=-mod=readonly`, `GOSUMDB=off`, `GOPROXY` en `file://` sur la sortie existante de closure, **sans `.info`**), avec `go build ./...`, code 0 |
| GM15 | Pendant ces constructions et celle de sample-app, la trace `openat` des fichiers lus sous le proxy `file://` ne montre que des `.mod` et des `.zip` ouverts avec succès. Les tentatives sur `.info` ou `list` (ENOENT) : N, relevées telles quelles |

## Mesure de D-G3 (2026-12-06T22:59:14Z à 22:59:46Z, `banc/gomod_info.sh`, journal `~/.cache/supply-chain-argo-l3/remplacant-go/gm14.txt`)

go 1.26.10 (`outils:go-toolchain`), hors réseau, sur la sortie existante de closure, sans `.info`. L'analyse de la trace
recolle les appels coupés de `strace -f` (`<unfinished ...>` puis `resumed`). Une première lecture les comptait à tort
comme ouverts.

| Cas | `go build ./...` | Ouverts sous le proxy `file://` | Absents (ENOENT) |
|---|---|---|---|
| go-oras (35 zips servis) | code 0 | 26 `.mod`, 26 `.zip` | 26 `.info` |
| go-yq (41 zips servis) | code 0 | 27 `.mod`, 27 `.zip` | 27 `.info` |
| sample-app (1 zip) | code 0 | 1 `.mod`, 1 `.zip` | 1 `.info` |

- **GM14 tenue** : les trois cas se construisent hors réseau sans `.info`.
- **GM15 tenue** : go n'ouvre avec succès que des `.mod` et des `.zip`. Il cherche le `.info` de chaque module dont il prend le
  zip (26, 27 et 1), puis passe outre quand il manque. Aucune tentative sur `list`.
- **Hors prédiction** : la construction ne prend que 26 et 27 zips, contre 27 et 33 dans la sortie de Hermeto, et 35 et 41
  servis par closure.

**Conclusion pour D-G3**, selon la consigne transmise par « btw » (garder la règle « rien n'entre sans contrôle » et fixer la
liste par la mesure) :
- n'entrent que les `.zip` et `.mod` contrôlés contre le `go.sum` lu avant go ;
- les `.info` ne sont pas nécessaires à la construction, et `sumdb/` est laissé dehors (GM13) ;
- le `.ziphash` est contrôlable, mais il n'est pas lu par la construction, donc il reste dehors ;
- la forme de la fermeture gomod est celle d'aujourd'hui. Seul l'ensemble des modules change, par D-G2.

Choix de session, à valider par le propriétaire.

## Correction et prédictions avant le second passage (relecture du conseiller)

- **Journal** : `gm14.txt` vient du premier passage et garde les comptes faux (`info` 16 et 19 « ouverts »). Les chiffres du
  tableau ci-dessus viennent d'une relecture des traces par l'analyse corrigée, faite à la main. Le script corrigé est rejoué en
  entier dans un dossier neuf (`gm14-2`).
- **Couverture** : la mesure n'a servi que la sortie de closure (35 et 41 zips). Sous D-G2 « go décide », la fermeture contiendra
  l'ensemble de go. La question D-G2 ne disait pas que go-oras et go-yq doivent encore se construire sur cet ensemble plus
  petit.
- **Commandes des consommateurs** : le banc de la 05 (sample-app) lance `go build`. Des `go test` et `go vet` existent ailleurs
  dans le dépôt (scripts de la 08 et de la 07a), mais ils ne sont pas lus : on ne sait pas s'ils sont nourris par une
  fermeture (N). La mesure ne couvre que `go build`.

| N° | Prédiction (second passage, `go build -trimpath -ldflags=-buildid= -o <dossier>/ ./...`) |
|---|---|
| GM16 | go-oras et go-yq se construisent hors réseau (code 0) sur la **sortie de Hermeto** servie en `file://` (27 et 33 zips, avec `.info`), et sur la même sortie **sans ses `.info`** |
| GM17 | Pour chaque cas, les binaires construits ont la même sha256 sur les trois proxys (closure, Hermeto avec `.info`, Hermeto sans `.info`) : ni les `.info` ni les zips en plus ne changent ce qui est construit |
| GM18 | Chemins uniques (et non plus appels `openat`) : chaque module ouvert avec succès est dans l'ensemble servi. Sur la sortie de Hermeto avec `.info`, les `.info` des modules pris sont lus |

Le résultat est étiqueté « sur la sortie de Hermeto ». L'ensemble réel de go sous `local` ne viendra qu'avec GM8.

## Second passage (2026-12-06T23:03:15Z à 23:04:41Z, `banc/gomod_info.sh` rejoué en entier, journal `gm14-2.txt`)

| Cas, proxy `file://` servi | Code | Binaires (empreinte de la liste) | Chemins uniques ouverts | Absents (ENOENT) | Zips servis, pris |
|---|---|---|---|---|---|
| go-oras, closure (sans `.info`) | 0 | 1 (`2b0c7887…`) | 26 `.mod`, 26 `.zip` | 26 `.info` | 35, 26 |
| go-oras, Hermeto (avec `.info`) | 0 | 1 (`2b0c7887…`) | 26 `.info`, 26 `.mod`, 26 `.zip` | aucun | 27, 26 |
| go-oras, Hermeto sans `.info` | 0 | 1 (`2b0c7887…`) | 26 `.mod`, 26 `.zip` | 26 `.info` | 27, 26 |
| go-yq, closure | 0 | 2 (`bbf80c03…`) | 27 `.mod`, 27 `.zip` | 27 `.info` | 41, 27 |
| go-yq, Hermeto (avec `.info`) | 0 | 2 (`bbf80c03…`) | 27 `.info`, 27 `.mod`, 27 `.zip` | aucun | 33, 27 |
| go-yq, Hermeto sans `.info` | 0 | 2 (`bbf80c03…`) | 27 `.mod`, 27 `.zip` | 27 `.info` | 33, 27 |
| sample-app, closure | 0 | 1 (`a410bcf7…`) | 1 `.mod`, 1 `.zip` | 1 `.info` | 1, 1 |

- **GM16 tenue** : go-oras et go-yq se construisent sur la sortie de Hermeto, avec et sans ses `.info`.
- **GM17 tenue** : pour chaque cas, les sha256 des binaires sont égales sur les trois proxys. Ni les `.info` ni les zips en
  plus ne changent ce qui est construit.
- **GM18 tenue** : chaque zip pris est dans l'ensemble servi. Quand les `.info` sont là, go lit ceux des modules qu'il prend,
  sans effet sur les binaires.
- Les tableaux du premier passage concordent (26, 27 et 1). Le journal `gm14.txt` du premier passage reste faux pour
  les `.info`, comme dit plus haut.
- **Portée** : ces mesures valent sur la sortie de Hermeto et pour `go build`. L'ensemble réel de go sous `local` viendra avec
  GM8.

## Mesure de plus avant D-G3 (demande transmise par la session « btw », faite dans cette session)

Relecture de son conseiller, reprise ici :
- La recommandation « `.zip` et `.mod` seuls » ne vaut que pour `go build`. go **demande** un `.info` par module ; c'est
  `go build` qui s'en passe.
- Différence d'usage : closure et la façade donnent à la construction un `GOMODCACHE` vide, nourri par `GOPROXY=file://`.
  Hermeto fournit un cache déjà rempli. Un Containerfile qui commence par `go mod download` ou `go mod vendor` lit donc la
  fermeture sans `.info`. GM12 laisse ce cas en N.
- Usages relevés (vérifiés ici) :
  - `go mod vendor` puis `go mod verify`, sous `GOTOOLCHAIN=local` et `GOFLAGS=-mod=mod`, dans `poc/packaging/sources.sh`
    (l. 41) ;
  - `go mod vendor` cité dans un commentaire de `poc/bricks/06-deb-sbuild/s6b.sh` (l. 563).

  On ne sait pas si ces commandes sont nourries par une fermeture.
- Le choix de D-G3 se révise facilement : c'est un filtre sur ce qui est copié, et aucun chapitre validé n'en dépend.
- Le `.info` est le seul fichier qui donne le dépôt d'origine et le commit d'un module (`Origin`). Il pourrait alimenter le SBOM,
  indépendamment de son entrée dans la fermeture. C'est **nommé, pas tranché**.

| N° | Prédiction |
|---|---|
| GM19 | Hors réseau, sous l'environnement de GM14, sur go-oras, go-yq et sample-app, et sur chaque proxy (sortie de closure sans `.info`, sortie de Hermeto, sortie de Hermeto sans ses `.info`) : `go mod download` passe (code 0) ; `go mod vendor` passe (code 0), puis `go mod verify` aussi. Même chose avec `GOFLAGS=-mod=mod`, comme `sources.sh` |
| GM20 | Pour un même cas, le `vendor/` produit est identique sur les trois proxys (même liste de fichiers et mêmes sha256) |

Règle de décision donnée par btw :
- si tout passe sans `.info`, on garde « `.zip` et `.mod` seuls » ;
- si une commande échoue sans `.info`, on recommande la voie médiane, au moins pour les `.info` dont la `Version` est
  contrôlée.

## Mesure GM19 et GM20 (2026-12-06T23:10:10Z à 23:10:53Z, `banc/gomod_cmds.sh`, journal `gm19.txt`)

Hors réseau, `GOMODCACHE` neuf à chaque passage, deux variantes de `GOFLAGS` (`-mod=readonly`, `-mod=mod`) :

| Proxy servi | `go mod download` | `go mod vendor` puis `go mod verify` | `vendor/` |
|---|---|---|---|
| go-oras : closure (sans `.info`) | **code 1** | code 0 | `88c91510…` (1 210 fichiers) |
| go-oras : Hermeto (avec `.info`) | code 0 (27 zips, 27 `.info` lus) | code 0 | `88c91510…` |
| go-oras : Hermeto sans `.info` | **code 1** | code 0 | `88c91510…` |
| go-yq : closure | **code 1** | code 0 | `277a8eaf…` (1 227 fichiers) |
| go-yq : Hermeto | code 0 (33 zips, 33 `.info` lus) | code 0 | `277a8eaf…` |
| go-yq : Hermeto sans `.info` | **code 1** | code 0 | `277a8eaf…` |
| sample-app : closure | **code 1** | code 0 | `83b885f4…` (17 fichiers) |

Les deux variantes de `GOFLAGS` donnent les mêmes résultats. `go.mod` et `go.sum` restent inchangés partout.
- **GM19 démentie en partie** :
  - `go mod download` échoue sans `.info`, par exemple
    `go: github.com/go-chi/chi/v5@v5.2.3: reading file://…/v5.2.3.info: no such file or directory`. Il passe dès que les `.info`
    sont là ;
  - `go mod vendor` et `go mod verify` passent sur tous les proxys.
- **GM20 tenue** : pour un même cas, le `vendor/` est identique sur les trois proxys.
- **Constat sur l'état en vigueur** (antérieur à ce chapitre) : la fermeture gomod que closure écrit aujourd'hui ne sert pas
  un Containerfile qui commence par `go mod download` hors réseau, alors que celle de Hermeto le sert. C'est un écart de
  closure face à Hermeto qui n'avait pas été relevé.

**Recommandation, selon la règle de décision transmise par btw** : la voie médiane, au moins pour les `.info`.
- **Entrent** : les `.zip` et `.mod` contrôlés contre `go.sum`, et le `.info` de chaque module dont closure garde le zip. La
  `Version` du `.info` est contrôlée : elle doit être égale à la version du chemin et du verrou. `Time` et `Origin` sont déclarés
  non vérifiés.
- **Pas nécessaires** : le `.ziphash`, contrôlable mais lu par aucune commande mesurée, et `sumdb/` (GM13).
- **Nommé, non tranché** : `Origin` (dépôt et commit) pourrait alimenter le SBOM.
- Ce choix se révise facilement : c'est un filtre sur ce qui est copié.

À valider par le propriétaire.

## Décision D-G3 (relevé `date -u` juste après la réponse : 2026-12-06T23:13:02Z)

« Voie médiane ». Pour gomod, la fermeture reçoit :
- les `.zip` et `.mod` contrôlés contre le `go.sum` lu avant go ;
- le `.info` de chaque module gardé, dont la `Version` est contrôlée (égale à la version du chemin et du verrou), avec `Time`
  et `Origin` déclarés non vérifiés.

Restent dehors : `.ziphash`, `sumdb/`, `list` et `.lock`. L'usage d'`Origin` dans le SBOM est nommé, pas tranché. Encore à
valider en fin de chapitre : le refus de `--cache` pour gomod.

**Suite** : mesurer go seul (GM1 à GM8, GM12, GM13 et `vendor/`), sans code de closure, puis écrire le code du chapitre.

## Prédictions complémentaires avant la mesure de go seul (`banc/gomod_go_seul.sh`)

Les commandes passent par le réseau réel (proxy.golang.org) pour GM8, GM13, GM1, GM6 et GM21. Elles se font hors réseau
(`unshare -rn`, proxy `file://` sur la sortie de Hermeto) pour GM2 à GM5 et GM7. Dans tous les cas, l'environnement est
celui de la section 2.

| N° | Prédiction |
|---|---|
| GM3b | Une ligne `go 1.99.0` dans `go.mod`, sous `local` : refus, et aucun `.info` de `golang.org/toolchain` cherché. Remarque écrite avant la mesure : pour une simple ligne `toolchain go1.99.0` avec `go 1.24` (GM3), go la tient peut-être pour une suggestion sous `local`, sans refus. GM3 est mesurée telle qu'elle est écrite |
| GM21 | Scénario `gomod_correct_vendor_passes_vendor_check` du corpus de Hermeto (projet vendorisé) : `go mod download -json` passe (code 0) et télécharge les zips des modules de `vendor/modules.txt` |

## Mesure de go seul (2026-12-06T23:14:52Z à 23:14:58Z, `banc/gomod_go_seul.sh`, journal `go-seul.txt`)

Environnement de la section 2, go 1.26.10. Le compte « toolchain cherchée 4 » du journal comprend le chemin du binaire go
lui-même, qui contient `golang.org/toolchain`. Il a été recompté sur les traces (requêtes `golang.org/toolchain/@v`), et le
script corrigé pour les passages suivants.

| N° | Mesure | Verdict |
|---|---|---|
| GM1 | Réseau réel : seul `go` est exécuté (go-oras, go-yq, sample-app, scénario vendor) | **tenue** |
| GM2 | Témoin (`GOPROXY=file://…,direct`, `GOVCS` par défaut, git dans le `PATH`) : `git ls-remote` puis `git-remote-https` exécutés. Sous la section 2 : refus (`.info` absent du proxy), sans exécution de git | **tenue** |
| GM3 | `toolchain go1.99.0` seul, avec `go 1.26.7`, sous `local` : **code 0**, aucune recherche de chaîne. go tient la ligne `toolchain` pour une suggestion. Sous `auto` : il cherche `golang.org/toolchain@v0.0.1-go1.99.0.linux-amd64`, puis « toolchain not available » | **démentie** (comme le prévoyait la remarque de GM3b) : il n'y a pas de refus, mais il n'y a pas non plus de téléchargement sous `local` |
| GM3b | `go 1.99.0` sous `local` : refus, « go.mod requires go >= 1.99.0 (running go 1.26.10; GOTOOLCHAIN=local) », aucune recherche de chaîne. Sous `auto` : recherche de chaîne | **tenue** |
| GM4 | Témoin : la commande de `GOAUTH` (canari) est exécutée dès la requête HTTPS, même sans réseau. Avec `GOAUTH=off`, le canari reste muet | **tenue** |
| GM5 | Témoin `GOENV=<fichier>` : go lit `GOPROXY=direct` et `GOFLAGS=-mod=mod`. Sous `GOENV=off`, ces valeurs sont ignorées (`https://proxy.golang.org,direct`, `GOFLAGS` vide) | **tenue** |
| GM6 | `go.mod` et `go.sum` inchangés après tous les passages | **tenue** |
| GM7 (côté go) | Un `doc.go` changé dans le zip de `dario.cat/mergo` v1.0.2 donne « checksum mismatch… SECURITY ERROR », code 1. Le témoin du contrôle propre à closure attend le code | **tenue pour go**, reste à mesurer pour closure |
| GM8 | Réseau réel : go télécharge 27 zips pour go-oras et 33 pour go-yq, **égaux** à la sortie de Hermeto, avec autant de `.info` | **tenue** |
| GM12 | `go mod download` passe sur un proxy `file://` fait de la sortie de Hermeto, et échoue sur celle de closure, qui n'a pas de `.info` (mesure GM19) | **tenue**, cas N levé |
| GM13 | Réseau réel avec `GOSUMDB=sum.golang.org` : aucun `sumdb/` écrit, tous les modules étant dans `go.sum` | **tenue** |
| GM21 | Scénario vendor de Hermeto : code 0, 3 zips pour les 3 modules de `vendor/modules.txt` | **tenue** |

**Conséquences pour le code** :
- La ligne `toolchain` ne fait pas refuser sous `local`, et il n'y a rien à ajouter : go ne télécharge rien. Seule la ligne `go`
  fait refuser.
- `PATH` réduit au dossier de go, `GOVCS=*:off`, `GOAUTH=off` et `GOENV=off` ont chacun leur témoin.
- L'ensemble de go est celui de Hermeto.
- Prochaine étape : le code du chapitre dans closure et la façade (`go mod download -json`, puis le contrôle de closure et la
  voie médiane), avec le témoin de closure de GM7, puis un rejeu complet.

## Relecture du conseiller avant le code, et prédictions des mesures qui manquent (écrites après le relevé `date -u` de 2026-12-06T23:21:45Z)

Le conseiller arrête le code : la section 2 ne fixe pas plusieurs choix que le code figerait. Il faut d'abord trois mesures de
go seul, puis un additif de conception.
- **`.mod`** : `gomod_go_seul.sh` efface le modcache et ne garde que la liste des zips. On ne sait pas si chaque `.mod` écrit par
  go a sa ligne `/go.mod h1:` dans `go.sum`. Sinon la règle 2.4 refuserait de vrais projets.
- **`go.work`** : aucun cas d'espace de travail n'a été mesuré.
- **Mandataire de banc** : les captures du vrai Nexus (`nexus/captures/go-proxy`) ont été faites par closure : 41 `.zip` et
  48 `.mod`, **aucun `.info`** (relevé). Sous `env -i`, go ne reçoit pas l'autorité du banc. Hermeto la reçoit par une cale shell
  (`mandataire_commun.sh`), qui lancerait `sh`.

Autres points du conseiller, repris dans l'additif de conception après les mesures :
- les trois téléchargements de closure à retirer (`golang()`, `GoMods`, `moduleContent`) ;
- le lecteur reste intact (GM10) ;
- deux fonctions séparées, « lancer go » et « contrôler le dossier » ;
- `File.URL` garde l'hôte `proxy.golang.org`, pour `markProxied` ;
- le nettoyage du modcache en lecture seule ;
- un témoin par contrôle ;
- la forme du refus de `--cache`, que le projet mixte gomod + npm départage ;
- go absent du `PATH` de `kbc()` (relevé : ni `/usr/bin/go` ni `/usr/local/go/bin/go` sur l'hôte) ;
- `aretes_gestionnaires.py` ;
- une référence nommée pour les écarts gomod face à l'oracle.

| N° | Prédiction (go 1.26.10, environnement de la section 2) |
|---|---|
| GM22 | Réseau réel, go-oras et go-yq : chaque `.mod` écrit par go a sa ligne `/go.mod h1:` dans `go.sum`, de même h1 recalculé ; chaque zip a sa ligne `h1:`, de même h1 ; la liste des `.mod` est celle de la sortie de Hermeto (32 et 43) ; un `.info` par zip, dont `Version` est égale à la version du chemin. Les octets des `.info` face à ceux de Hermeto : N |
| GM23 | Scénario `gomod_workspaces` du corpus de Hermeto, paquet `workspace_modules/hello`, `GOWORK` = le `go.work` de la copie : code 0 ; `go.work`, `go.work.sum`, les `go.mod` et `go.sum` inchangés ; les zips sont les 21 modules non locaux du `bom.json` attendu de Hermeto ; chaque zip et chaque `.mod` a sa ligne dans l'un des `go.sum` ou dans `go.work.sum` |
| GM24 | Mandataire de banc en mode copie (captures, sous `unshare -rn`), go-yq, `GOPROXY` = le dépôt `go-proxy` : sans l'autorité du banc, refus TLS ; avec `SSL_CERT_FILE` passé à go, refus sur le premier `.info` (404), les captures n'en ayant pas |
| GM25 | Témoin réaliste du contrôle « `go.sum` inchangé » : une ligne `h1:` de zip retirée du `go.sum` de la copie de go-oras, pour un module que go télécharge. Ce que fait go : N, relevé tel quel (refus « missing go.sum entry », ou téléchargement avec consultation de sum.golang.org, `sumdb/` écrit et `go.sum` changé) |

## Mesure GM22 à GM25 (2026-12-06T23:23:13Z à 23:23:26Z, `banc/gomod_go_seul_2.sh` et `banc/gomod_controle.py`, journal `go-seul-2.txt`)

`gomod_controle.py` applique au dossier `cache/download` le contrôle prévu pour closure. Il recalcule le h1 de chaque `.zip` et de
chaque `.mod` et le compare aux sommes lues **dans les sources d'origine**, jamais dans la copie. Il vérifie aussi la `Version`
de chaque `.info`.

| N° | Mesure | Verdict |
|---|---|---|
| GM22 | go-oras : 27 zips, 32 `.mod`, 27 `.info` ; go-yq : 33, 43 et 33. Aucun écart face à `go.sum`. Les noms des `.zip`, `.mod` et `.info` sont ceux de la sortie de Hermeto, et les **octets des `.info` sont égaux** (27 sur 27, 33 sur 33). Les `.info` portent `Version` et `Time`, et `Origin` dans 22 et 30 cas. go écrit aussi `list` (31 et 42), `.lock` et `.ziphash` | **tenue** |
| GM23 | `gomod_workspaces` : code 0, et les 21 zips sont ceux de Hermeto. Mais **`go.work.sum` a changé**, un `sumdb/` est écrit (24 fichiers), et le contrôle trouve 6 écarts : les zips de go-spew v1.1.1 et yaml.v3 v3.0.1, et quatre `.mod`, sont absents de toutes les sommes. Le scénario n'a pas toutes ses sommes : go les a prises à sum.golang.org et les a ajoutées à `go.work.sum` | **démentie** (« inchangés » et « chaque zip a sa ligne ») |
| GM24 | Sans l'autorité du banc : refus TLS (« x509: certificate signed by unknown authority »), aucune requête n'arrive au mandataire. Avec `SSL_CERT_FILE` : 43 réponses 200 (les `.mod`), puis 66 réponses 404, toutes sur des `.info`. Code 1. Les erreurs sont dans le flux `-json` (champ `Error`), pas sur la sortie d'erreur | **tenue** |
| GM25 | Ligne `h1:` du zip de mergo retirée : go télécharge quand même le zip et le vérifie par sum.golang.org (`sumdb/`, 8 fichiers). Code 0, et **`go.sum` reste inchangé**. Seul le contrôle fichier par fichier trouve l'écart (« zip hors des sommes : dario.cat/mergo v1.0.2 ») | N levé |

**Conséquences pour la conception** :
- **Contrôle fichier par fichier** : c'est le seul qui voit GM25. Le contrôle « `go.sum` inchangé » ne le voit pas, car `go mod
  download` ne réécrit pas `go.sum`. En espace de travail, il réécrit `go.work.sum` (GM23). Les deux contrôles restent, chacun
  avec son témoin : GM25 pour le premier, GM23 pour le second.
- **`sumdb/` présent** : il signale que go a consulté sum.golang.org, donc qu'un module manquait aux sommes. Les deux cas mesurés
  ont aussi un fichier hors des sommes.
- **Porte d'avant go** : dans les deux cas, le lecteur refuse déjà avant go, parce que le module est requis par un `go.mod` sans
  ligne `h1:`. C'est le cas de mergo, marqué `// indirect` dans le `go.mod` de go-oras, et de go-spew et yaml.v3 dans
  `echo/go.mod`. closure ne lance donc pas go quand cette porte refuse un module d'un paquet.
- **Mandataire de banc** : les captures n'ont pas de `.info`, donc le cas gomod de `konflux_mandataire.sh` échouera avec le
  nouveau code. Elles sont à refaire par `nexus_capture.sh`, avec la façade nouvelle, à travers le vrai Nexus. Le conteneur
  `closure-nexus`, lancé par son digest, n'est pas encore vérifié.
- **Autorité de certification** : sans transmission de `SSL_CERT_FILE`, go ne joint pas un mandataire sous une autorité privée.
- **Message de refus** : il se lit dans les champs `Error` du flux `-json`.

## Conception du code, après GM22 à GM25 (à sec, avant le code)

Elle complète la section 2. Les choix marqués « session » sont proposés ici ; ceux marqués « propriétaire » lui sont posés.

1. **Binaire go (session)** : le `go` trouvé dans le `PATH` de l'appelant, comme Hermeto, en chemin absolu. Le `PATH` de go est
   réduit à son dossier. S'il n'y a pas de go, les paquets gomod sont refusés (« go not found »). Le banc met la 1.26.10 de
   `outils:go-toolchain` en tête du `PATH` de closure et de `kbc()`.
2. **Environnement** : celui de la section 2. Ajout proposé (**propriétaire**) : `SSL_CERT_FILE` et `SSL_CERT_DIR` sont transmis
   à go quand l'appelant les a. Témoin : GM24.
3. **`GOPROXY`** : `https://proxy.golang.org`, ou la base du mandataire de la façade (une URL, sans `direct`). Les hôtes revus de
   closure ne s'appliquent pas à go.
4. **Porte d'avant go (session)** : le lecteur gomod est relu pour le paquet. Si l'un de ses modules porte le refus « requis sans
   ligne `h1:` », go n'est pas lancé pour ce paquet. Le refus reste celui de l'oracle (GM23, GM25).
5. **Lancement** :
   - copie de tout l'arbre des sources dans `<sortie>/tmp-go/<n>/src` ;
   - sommes (`go.sum`, `go.work.sum`) et fichiers `go.mod`, `go.work` lus une fois, dans les sources d'origine, avant la copie ;
   - `GOWORK` désigne le `go.work` **de la copie**, sinon `off` ;
   - `go mod download -json` dans le dossier du paquet de la copie.
6. **Contrôles après go, tous ou rien pour le paquet** (sinon, rien n'est écrit pour lui) :
   - code de go non nul : refus, avec les champs `Error` du flux `-json` ;
   - `go.mod`, `go.sum`, `go.work` ou `go.work.sum` de la copie différent de l'original : refus (témoin GM23) ;
   - `sumdb/` présent : refus ;
   - chaque `.zip` et chaque `.mod` doit avoir sa ligne dans les sommes, avec un h1 recalculé égal : sinon refus (témoins GM7
     côté closure et GM25) ;
   - chaque `.info` doit avoir le zip de son module, et une `Version` égale à la version du chemin ;
   - `list`, `.lock` et `.ziphash` sont ignorés (voie médiane). Tout autre chemin fait refuser.
7. **Écriture** sous `gomod/pkg/mod/cache/download` (disposition inchangée) :

   | Fichier | Preuve | URL |
   |---|---|---|
   | zip | `h1` | canonique `https://proxy.golang.org/…` |
   | `.mod` | `h1` et `graph metadata` | canonique `https://proxy.golang.org/…` |
   | `.info` | `version`, puis `unverified: Time, Origin` | canonique `https://proxy.golang.org/…` |

   L'URL reste canonique même par le mandataire, comme aujourd'hui, pour que `markProxied` marque les composants.
8. **Entrées et SBOM (go décide)** :
   - une entrée `golang` du registre dont go a téléchargé et contrôlé le zip est complétée ;
   - les autres sont retirées de la fermeture, sans refus, et nommées dans `closure.json` ;
   - les arêtes viennent des `.mod` contrôlés ;
   - la clé `go.mod` de `closure.json` compte les `.mod` écrits.
9. **Projet vendorisé (session)** : go télécharge aussi (GM21). La comparaison de `vendor/` lit les zips contrôlés du dossier de go
   au lieu de les télécharger. Comme avant, ils ne sont pas écrits.
10. **Retraits** : `golang()` (`sources.go`) ne télécharge plus. `GoMods` et `moduleContent` (`after.go`) lisent le dossier de go
    au lieu du réseau.
11. **Nettoyage** : `chmod u+w`, puis suppression de `tmp-go` en `defer`, aussi après un refus.
12. **`--cache` (propriétaire)** :
    - **A** : `--cache` (ou `CLOSURE_CACHE`) avec un paquet gomod refuse tout le passage ;
    - **B** : le cache sert les autres types, et gomod passe par go, au réseau ou au mandataire. C'est dit dans le journal et dans
      `closure.json`.

    Le projet mixte gomod + npm (sample-app) départage. Sous A, il perd le cache pour npm aussi. Un cache ne peut pas nourrir go
    en `file://` : il n'a pas de `.info` (GM19).
13. **Témoins de closure, chacun nommé** : par un « go » de banc placé en tête du `PATH`, qui lance le vrai go puis altère le
    dossier. Les cas sont :
    - zip altéré ;
    - `.mod` altéré ;
    - `Version` d'un `.info` changée ;
    - zip hors des sommes ajouté ;
    - `sumdb/` ajouté ;
    - `go.sum` de la copie changé.

    S'y ajoutent des tests unitaires de la fonction de contrôle.
14. **Banc (session)** :
    - `diff_fermetures.py` compare les cas gomod réels (go-oras, go-yq) à la sortie de Hermeto, par les noms et octets des
      `.zip`, `.mod` et `.info`. Il ne les compare plus à l'oracle ;
    - les cas vendor gardent la comparaison des refus avec l'oracle ;
    - `konflux_mandataire.sh` attend des captures refaites par `nexus_capture.sh` avec le nouveau binaire (conteneur
      `closure-nexus` lancé par son digest) ;
    - `aretes_gestionnaires.py` : N, prédit avant le rejeu.

## Seconde relecture du conseiller, vérifications et prédictions GM26 à GM28

**Vérification de la porte d'avant go**, avec le binaire du rejeu 24 (`closure read`). L'affirmation de la section précédente
venait d'une lecture ; elle est maintenant mesurée :
- `gomod_workspaces` : motifs « required by go.mod, no archive digest in go.sum » pour go-spew v1.1.1 et yaml.v3 v3.0.1 ;
- go-oras amputé : même motif pour mergo v1.0.2.

closure refuse donc ce scénario du corpus là où Hermeto passe, avant comme après ce chapitre.

**Chaîne du banc** : `vendor/chains` demande `go 1.27.3` (relevé), au-dessus de la 1.26.10. `vendor/ggcr` demande `go 1.26.0`
avec `toolchain go1.26.6`, et sample-app `go 1.24`. Le banc prendra la 1.27.3 de la tâche `outils:go-1.27`, vérifiée par
sum.golang.org comme la 1.26.10. Les mesures de go seul sont rejouées avec elle (GM28).

**Second hôte** : GM23 et GM25 montrent que go consulte sum.golang.org dès qu'une somme manque. La porte d'avant go ne voit que
les zips des modules requis. Une ligne `/go.mod` manquante, ou un module absent des `go.mod`, la contourne. Derrière un mandataire,
une requête vers sum.golang.org sortirait de l'URL unique, alors que la règle validée du mandataire est « pas de repli ».

| N° | Prédiction (environnement de la section 2 avec `SSL_CERT_FILE`, mandataire de banc, réseau ouvert, `strace -f -e trace=connect` sur go) |
|---|---|
| GM26 | Une ligne `/go.mod h1:` d'un module sans zip retirée du `go.sum` de go-oras. **(a)** Mandataire en mode amont : go demande `…/go-proxy/sumdb/sum.golang.org/supported` au mandataire (200) et fait ses recherches par lui ; go ne se connecte qu'à 127.0.0.1. **(b)** Mode copie, sans les réponses `sumdb/` : `supported` répond 404, et go se connecte **directement** à une adresse hors boucle locale, port 443 |
| GM27 | Comme GM26 (b), mais avec `GOSUMDB=off` : aucune connexion hors boucle locale. Le code de go : N. Le contrôle trouve le `.mod` hors des sommes |
| GM28 | Hors réseau, proxy `file://` dont un zip est altéré, ligne `h1:` présente dans `go.sum`, `GOSUMDB=off` : go refuse (« checksum mismatch », « SECURITY ERROR ») |
| GM29 | `gomod_go_seul.sh` et `gomod_go_seul_2.sh` rejoués avec go 1.27.3 : mêmes verdicts qu'avec la 1.26.10 |

## Mesure GM26 à GM29 (2026-12-06T23:29:28Z à 23:30:23Z, `banc/gomod_sumdb.sh`, journaux `sumdb.txt`, `go-seul-127.txt`, `go-seul-2-127.txt`)

| N° | Mesure | Verdict |
|---|---|---|
| GM26 | **(a)** En mode amont, le mandataire répond **404** à `sumdb/sum.golang.org/supported`. proxy.golang.org lui-même répond 404 à cette adresse (relevé par `curl`). go se connecte alors **directement** à une adresse de Google, port 443, et écrit 8 fichiers `sumdb/`. Le code est 0, et le contrôle trouve « `.mod` hors des sommes : blackfriday v2.1.0 ». **(b)** En mode copie : même chose, avec la même connexion directe | (a) **démentie** (pas de 200 ; la recherche ne passe pas par le mandataire) ; (b) **tenue** |
| GM27 | `GOSUMDB=off` : **aucune connexion hors boucle locale**, pas de `sumdb/`, code 0. go prend le `.mod` sans le vérifier, et le contrôle le trouve hors des sommes | **tenue** |
| GM28 | `GOSUMDB=off`, zip altéré, ligne `h1:` présente : code 1, « checksum mismatch… SECURITY ERROR ». Ce message sort sur la **sortie d'erreur**, pas dans le flux `-json` | **tenue** |
| GM29 | Rejoués avec go 1.27.3, les mêmes verdicts qu'avec la 1.26.10 : GM1 à GM8, GM12, GM13, GM21, GM22 (27, 32 et 27 ; 33, 43 et 33, `.info` égaux en octets), GM23, GM24 et GM25. Seuls changent l'ordre des requêtes et le nombre de zips pris avant l'arrêt de GM7 (5 ou 6) | **tenue** |

**Conséquences** :
- Sous `GOSUMDB=sum.golang.org`, une somme manquante fait joindre sum.golang.org **directement**, hors du `GOPROXY` et hors du
  mandataire. C'est le cas dès qu'une ligne `/go.mod` manque, et la porte d'avant go ne le voit pas. Le nom et la version du
  module partent alors vers un service public.
- Sous `GOSUMDB=off`, go ne joint que le `GOPROXY`. Il refuse toujours un fichier qui contredit une ligne de `go.sum` (GM28), et le
  contrôle de closure refuse ce qu'aucune ligne ne couvre (GM27). La vérification « sumdb » de go ne sert qu'aux modules absents
  de `go.sum`, que closure refuse de toute façon.
- **Message de refus** : il se lit dans les champs `Error` du flux `-json` (GM24) **et** sur la sortie d'erreur (GM28).
- **Nouvelle question pour le propriétaire** : `GOSUMDB=off` au lieu de `sum.golang.org` (la section 2 avait suivi Hermeto).

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-07T08:10:11Z)

- **`--cache`** : « B : servir les autres (Recommandé) ». Avec un paquet gomod, le cache (`--cache` ou `CLOSURE_CACHE`) sert les
  autres types. gomod passe par go, au réseau ou au mandataire, et le journal le dit, sur la sortie d'erreur et non dans
  `closure.json`, pour ne pas changer ce fichier.
- **Autorité TLS** : « Transmettre (Recommandé) ». `SSL_CERT_FILE` est transmis à go quand l'appelant l'a (témoin GM24).
  `SSL_CERT_DIR`, `HTTPS_PROXY` et `NO_PROXY` restent hors du chapitre, nommés N. Le client de closure honore déjà
  `HTTPS_PROXY` (`http.ProxyFromEnvironment`, `internal/network/network.go` l. 49), et go, sous `env -i`, ne le reçoit pas.
- **`GOSUMDB`** : « GOSUMDB=off (Recommandé) ». La section 2 change sur ce point : go ne joint que le `GOPROXY` (GM27), et le
  refus d'un fichier contredit par `go.sum` reste celui de go (GM28).

## Refus, changements du banc et prédictions du rejeu (avant le code)

**Refus, précisés après GM24 et GM28** :
- un champ `Error` du flux `-json` donne le module (`Path`, `Version`). Le refus est porté par le PURL de ce module, avec le
  message de go ;
- si go sort en erreur sans champ `Error` (cas de GM28, message sur la sortie d'erreur), le refus porte sur le module principal
  du paquet, avec les premières lignes de la sortie d'erreur ;
- un contrôle de closure qui échoue refuse le PURL du module du fichier en cause ;
- dans tous les cas, rien n'est écrit pour le paquet.

**Changements du banc** (avant le rejeu, chacun relu) :
- **B1** `rejeu_final.sh` : le dossier de go 1.27.3 (`outils:go-1.27`) en tête du `PATH`, et `go version` écrit au journal.
  Il est hérité par `diff_fermetures.py`, `temoins.py`, `temoins_suite.py` et les autres bancs qui lancent le binaire.
- **B2** `mandataire_commun.sh`, `kbc()` : même dossier de go dans le `PATH`. `konflux_e2e.sh` a déjà go 1.24.7 dans le sien,
  ce qui suffit pour sample-app (`go 1.24`).
- **B3** `diff_fermetures.py` : go-oras et go-yq sont comparés à la sortie de Hermeto, par les noms et les octets des `.zip`,
  `.mod` et `.info`. Pour eux, closure doit rendre le code 0 sans refus. Les cas vendor gardent la comparaison à l'oracle.
- **B4** `temoins.py` :
  - les trois témoins gomod servis par le cache (zip à octet changé, zip valide modifié, `.mod` modifié) ne visent plus closure,
    puisque gomod ne lit plus le cache (décision B). Attendu : l'oracle refuse, closure ne refuse pas pour gomod, et aucun fichier
    altéré sous `deps/` ;
  - le témoin « `go.sum` modifié dans les sources » : les deux refusent, et le refus de closure nomme le module refusé par
    l'oracle.
- **B5** `gomod_temoins.sh` (nouveau) : les témoins propres à closure, par un « go » de banc placé en tête du `PATH`. Ce script
  lance le vrai go par son chemin absolu, puis altère le dossier. Les cas sont :
  - zip altéré ;
  - `.mod` altéré ;
  - `Version` d'un `.info` changée ;
  - zip hors des sommes ajouté ;
  - `sumdb/` ajouté ;
  - `go.sum` de la copie changé ;
  - go absent du `PATH` ;
  - lien `go` vers un binaire d'un autre nom (cas d'un shim).

  Chacun doit refuser, avec rien d'écrit pour gomod.
- **B6** Captures du mandataire refaites par `nexus_capture.sh`, avec le nouveau binaire et le vrai Nexus 3.94.0 lancé par son
  digest (image présente, relevé). Les anciennes captures sont gardées sous un autre nom, et le manifeste
  `nexus-captures.sha256` est réécrit.

| N° | Prédiction du rejeu complet (après B1 à B6) |
|---|---|
| GM9 | e2e sample-app hors réseau : les trois sha256 du rejeu 24 (`99ddc97c…`, `4edbd0c5…`, `aced5612…`) ; de même pour konflux_e2e, en SPDX et en CycloneDX, avec mobster à 0 ligne error/warning |
| GM10 | Lecteurs : 0 ÉCART, altérations comprises (lecteur intact) |
| GM30 | Fermetures : go-oras et go-yq égaux à la sortie de Hermeto (27 `.zip`, 32 `.mod`, 27 `.info` ; 33, 43 et 33 ; mêmes octets), code 0 sans refus ; les 41 autres cas égaux à l'oracle comme au rejeu 24, vendor/ggcr et vendor/chains compris (mêmes refus) |
| GM31 | `temoins.py` : tous tenus sous les attendus de B4 ; `temoins_suite.py` : tous OK (N-Go-1 par la porte d'avant go, N-Go-2 par la comparaison de `vendor/` nourrie par go) |
| GM32 | `gomod_temoins.sh` : les 8 cas refusent, rien d'écrit pour gomod |
| GM33 | Mandataire : le cas gomod (go-yq) passe en mesure sous `unshare -rn` (code 0) ; X1 « 109 fichiers sous deps/ » (33 + 43 + 33, au lieu de 89), sortie identique hors marque, 33 composants marqués ; X4/X8 gomod : 109 fichiers, inchangés hors marque ; Z3 de la capture : marques de closure égales à celles de Hermeto pour gomod |
| GM34 | Arêtes : go-oras et go-yq passent à « outil seul 0 », car les arêtes en trop venaient des modules de test, que go ne télécharge pas. `arêtes égales aux gestionnaires` passe de 13 cas (rejeu 24, sur 19 lignes) à 15 |
| GM35 | SPDX et CycloneDX : toutes les sorties restent valides |

Les autres lignes du rejeu restent celles du rejeu 24. Hors rejeu, non mesuré : GM11, c'est-à-dire les scénarios gomod du corpus
de Hermeto par la façade.

## Code du chapitre (249eac7a, 93368e96) et constats faits en l'écrivant

Le code suit la conception, avec les décisions du 07/12 :
- `internal/closure/gomod.go` : `FindGo`, `runGo` (copie jetable, environnement, `go mod download -json`), `controlGoCache`
  (contrôle) et `goDownloads` (écriture) ;
- `golang()` ne télécharge plus ; `GoMods` est retiré ; `moduleContent` lit les archives contrôlées de go ;
- façade : `GOPROXY` pris du mandataire gomod, journal ;
- tests unitaires de chaque branche du contrôle, et un passage du vrai go de la chaîne de test, hors réseau, sur un proxy `file://`.

**Constats, mesurés pendant les essais** (binaire d'essai, avant le rejeu) :
1. **Télémétrie de go** : `go mod download` lance un fils détaché, le même binaire avec l'argument « ** telemetry ** ». Ce fils
   écrit des compteurs sous `$HOME/.config/go/telemetry/local`, parfois après le retour de go : le test unitaire perdait alors son
   nettoyage par intermittence. Mesuré avec go 1.24.7 et 1.27.3 :
   - `GOTELEMETRY=off` dans l'environnement est **ignoré** ;
   - un fichier `$HOME/.config/go/telemetry/mode` contenant `off` (ce qu'écrit `go telemetry off`) arrête le fils.

   closure pose ce fichier dans le `HOME` jetable. GM1 disait « seul go est exécuté » : c'est vrai, mais le second go était ce fils.
   `gomod_temoins.sh` compte désormais les fils « ** telemetry ** » d'un passage sain.
2. **Porte d'avant go** : seules les entrées **du registre** à motif la déclenchent. Un module vendorisé sans ligne `h1:`
   (motif « no digest in the lockfile ») ne doit pas empêcher go de nourrir la comparaison de `vendor/`. vendor/chains en a un,
   que l'oracle refuse seul. Le premier essai refusait ainsi les 485 modules de chains.
3. **Paquet vendorisé, contrôle souple** : rien n'en est écrit, et ses archives ne servent qu'à la comparaison. Un fichier sans
   ligne dans les sommes y est laissé de côté au lieu de faire refuser. Le module en cause est refusé par la comparaison, avec le
   message de l'oracle « no archive digest in go.sum ». Un fichier **contredit** par les sommes fait toujours refuser.
4. **Essais** sur le binaire d'essai :
   - go-oras et go-yq : `.zip`, `.mod` et `.info` **égaux en noms et en octets** à la sortie de Hermeto ;
   - vendor/ggcr : `closure.json` identique à celui du rejeu 24 ;
   - `temoins.py` : tous tenus ;
   - `gomod_temoins.sh` : 8 refus sur 8, et un passage sain sans fils de télémétrie.
5. **Reprise de `go mod download`** : sur vendor/chains (plusieurs centaines de modules, réseau réel), un premier essai a refusé
   5 modules. La cause était « lookup storage.googleapis.com on 127.0.0.53:53: i/o timeout » : proxy.golang.org redirige les zips
   vers storage.googleapis.com, et la résolution DNS a manqué sous la charge. Hermeto relance toute la commande jusqu'à 5 fois,
   avec les mêmes caches et une attente exponentielle (`gomod/go.py`:254-283, `download_max_tries` = 5 par défaut,
   `config.py`:171). closure fait de même : 5 passages, attentes de 1, 2, 4 et 8 s, et contrôles une seule fois après le
   passage réussi. La clé `download_max_tries` de la façade reste acceptée sans effet (N).
6. **`temoins_suite.py`** avec la reprise (2026-12-07T08:25:28Z à 08:29:46Z) : **7 tenus sur 7**. N-Go-1 est tenu par la porte
   d'avant go. Pour N-Go-2, vendor/chains a 1 refus sans altération et 2 avec ; les refus sont égaux à ceux de l'oracle, et
   la comparaison est nourrie par go. Le dossier jetable de go monte à environ 2,5 Go pour chains, et il est effacé ensuite.
7. **Captures du mandataire (B6)** : les anciennes captures sont gardées sous `nexus/captures-avant-gomod-20261207`, avec leur
   manifeste (`nexus-captures-avant-gomod.sha256`). La recapture a été lancée à 08:29:50Z (journal `nexus-capture-20261207.txt`),
   avec le binaire construit depuis `5a4471f5`.
8. **Recapture (B6) terminée** (de 08:29:53Z à 08:33:59Z) : 5 094 fichiers, contre 5 054 avant.
   - **gomod** par la façade et le vrai Nexus : code 0, 109 requêtes en 200, soit 33 `.info`, 43 `.mod` et 33 zips (avant :
     41 zips et 48 `.mod`, sans `.info`). Z3 gomod : 33 modules communs avec Hermeto, **0 marque différente**.
   - **Les autres types** donnent les mêmes Z3 qu'à la capture du 04/12 : 0 différence pour npm, pnpm, bundler et cargo, et
     10 crates locales des sdists de pip.
   - **Manifeste** : 616 réponses `npm-proxy` ont changé d'octets. Ce sont des métadonnées de version, où seuls changent les
     champs `created` et `modified` posés par Nexus (relu sur `@adobe/css-tools` 4.4.2). Aucun `.tgz` n'a changé.
   - Le conteneur `closure-nexus` et son volume ont été retirés ensuite, comme avant la capture.

Verdicts du rejeu 25 : [verdicts-gomod-binaire.md](verdicts-gomod-binaire.md).

## Relecture du conseiller après le rejeu 25 : second hôte et redirections (prédictions avant mesure)

**Correction** : « go ne joint que le `GOPROXY` » (question GOSUMDB, additif de l'ADR, README) est **faux sur le réseau réel**.
proxy.golang.org répond 302 vers `storage.googleapis.com` pour les zips les plus gros (relevé par `curl` en GET : chi v5.2.3 en
200, klauspost/compress v1.20.3 et azure-sdk-for-go v68.0.0 en 302), et go suit la redirection (message d'erreur de chains). GM27
ne l'avait pas vu : le mandataire de banc ne redirige pas. Ce qui reste vrai : sous `GOSUMDB=off`, go ne consulte pas
sum.golang.org.

La règle validée du mandataire dit : « une redirection reste sous le préfixe du mandataire ». closure l'applique à son client, et
X5 « redirige » la juge pour npm. go, lui, a son propre client.

| N° | Prédiction (façade, mandataire de banc en mode copie avec les nouvelles captures, `--redirige` sur le zip de go-ini v1.67.0, `unshare -rn`, go-yq) |
|---|---|
| GM36 | go suit la redirection hors du préfixe : le journal du mandataire montre un 302, puis un 200 sur `/hors-prefixe/…`. Le zip servi étant le vrai, les contrôles de closure passent : code 0. La règle « redirection sous le préfixe » n'est donc pas tenue pour gomod |
| GM37 | Scénarios gomod du corpus de Hermeto par `closure fetch` (go 1.27.3, réseau réel) : `gomod_e2e_1_22_workspace_vendoring` et `gomod_e2e_multiple_modules` passent par go (branche espace de travail, et plusieurs paquets). Codes et refus : N, relevés tels quels, face à la sortie attendue de Hermeto (modules du `bom.json`) |

## Mesure GM36 et GM37 (2026-12-07T09:17:54Z à 09:19:02Z, `banc/gomod_redirige.sh` et `banc/gomod_corpus.py`, journaux `gm36.txt`, `gm37.txt`)

| N° | Mesure | Verdict |
|---|---|---|
| GM36 | Témoin sans redirection : code 0, 109 réponses 200. Avec `--redirige` : un 302, puis un 200 sur `/hors-prefixe/…/v1.67.0.zip`. **go suit la redirection hors du préfixe** ; closure contrôle le zip (le vrai) et l'accepte, code 0, 33 zips | **tenue** : la règle « redirection sous le préfixe » n'est pas tenue pour gomod (écart nommé) |
| GM37 | **Premier passage** (binaire du rejeu 25) : `gomod_e2e_multiple_modules` **échoue (code 1)**, avec « lstat …/tmp-go/0/modcache/cache/download: no such file or directory ». Le module racine n'a pas de dépendance, go n'écrit donc pas de `cache/download`, et le contrôle s'arrêtait sur le dossier absent. **Corrigé** : un dossier absent ne donne rien à écrire et aucun refus (test unitaire ajouté). **Second passage** (binaire corrigé), sur les 19 scénarios gomod du corpus : voir ci-dessous | défaut trouvé et corrigé ; à rejouer |

Second passage, 19 scénarios :
- **Égaux à Hermeto (modules des zips)** : `gomod_with_deps` (3), `gomod_without_deps`, `gomod_local_deps`, `gomod_generate_imported`
  (0), `gomod_e2e_1_18` et `gomod_e2e_1_21` (7), `gomod_e2e_multiple_modules` (4, trois paquets), `mix_ordering_1` et `_2` (1, un
  paquet vendorisé et un qui ne l'est pas).
- **Branche espace de travail exécutée** : `gomod_e2e_1_22_workspace_vendoring` (paquet `hi/hiii`, `go.work` à la racine), code 0.
  go passe par le `go.work` de la copie, et la comparaison de `vendor/` porte sur 16 modules, tous identiques. Rien n'est écrit,
  puisque le paquet est vendorisé.
- **Écarts antérieurs au chapitre, inchangés** :
  - projets vendorisés : closure n'écrit pas les zips, Hermeto les liste ;
  - `missing file: go.mod` pour les deux scénarios « in_submodule » ;
  - refus de `vendor/` incohérent, y compris en mode permissif chez Hermeto ;
  - refus avant go de `gomod_missing_checksums` et de `gomod_workspaces` (sommes manquantes).
- `gomod_corpus.py` entre dans `rejeu_final.sh`.

**Corrections de texte** : l'additif de l'ADR du 07/12 et le README disaient que go ne joint que le `GOPROXY`. C'est corrigé :
sous `GOSUMDB=off`, go ne consulte pas sum.golang.org, mais il suit les redirections du `GOPROXY`, vers `storage.googleapis.com`
pour proxy.golang.org, ou hors du préfixe d'un mandataire (GM36).

| N° | Prédiction du rejeu 26 (code corrigé, `5db41919` ou suivant) |
|---|---|
| GM38 | Toutes les lignes du rejeu 25, plus la ligne du corpus gomod : 19 scénarios, 12 « égaux True », codes 0 ×11, 1 ×6, 2 ×2 (relevé du second passage de GM37) |

## Défaut trouvé après la validation : `go version` hors de l'environnement de go (mesures entre 2026-12-07T10:13:33Z et 10:17:39Z)

Le défaut a été trouvé après « Je valide » (09:59:56Z), en relevant un `go.sum` non suivi à la racine du dépôt.

**Constat.** Pour sa ligne de journal, `goDownloads` lance `exec.Command(goBin, "version")` (`internal/closure/gomod.go`:573). La
commande n'a ni `Dir` ni `Env` : elle hérite du dossier courant de closure et de tout l'environnement de l'appelant, hors de
l'environnement de la section 2. Son erreur est jetée. Les mesures sont faites avec le binaire du rejeu 26 (`22fe8f30…`), go
1.27.3 et le projet sample-app (dossier `~/.cache/supply-chain-argo-l3/remplacant-go/defaut-goversion`).

| N° | Mesure | Résultat |
|---|---|---|
| D1 | `closure fetch` lancé depuis un dossier qui contient un `go.mod` à `go 1.99`, sans `GOTOOLCHAIN`, avec `GOPROXY=off` chez l'appelant | `go version` tente de télécharger go1.99.0 et échoue (« toolchain not available »). L'erreur est jetée, et le journal écrit « (…/go ()) ». Le téléchargement par `runGo` passe : code 0, 3 fichiers |
| D2 | Même binaire, lancé directement avec `GOTOOLCHAIN=auto` puis `GOTOOLCHAIN=go1.99.0` dans ce dossier, `GOPROXY=off` | « go: downloading go1.99.0 », code 1 dans les deux cas. Avec le réseau et le `GOPROXY` de l'appelant, go chercherait donc une autre chaîne hors des hôtes de closure. Ce cas n'est pas mesuré, car il installerait une chaîne sur la machine |
| D3 | Dossier courant vide, `HOME` neuf, `strace -f -e trace=execve` | trois exécutions de go : `version`, `** telemetry **`, `mod download -json`. Le fils de télémétrie vient de `go version`, car le fichier `mode` n'est posé que dans le `HOME` jetable de `runGo`. Il écrit des compteurs dans le `HOME` de l'appelant (`.config/go/telemetry/local/…count`). GM32 (« sans fils de télémétrie ») n'était donc tenue que parce que le mode de cet hôte est déjà `off` |
| D4 | Banc : le faux go de `gomod_temoins.sh` applique son altération à chaque appel, `version` compris | le témoin `go-sum-change` ajoutait une ligne à un `go.sum` du dossier courant du banc. Deux fichiers en sont nés : à la racine du dépôt (2 lignes, rejeux 25 et 26, non suivi), et `banc/go.sum` (3 lignes, **commité par erreur** dans `93368e96`). Les autres altérations visaient `/cache/download`, car `GOMODCACHE` est vide chez l'appelant ; elles ont échoué sans effet (`/cache` absent). Les verdicts des témoins tenaient par le second appel (`mod download`), mais « sources intactes » ne regardait pas le dossier courant |

**Portée.** Le défaut joue dès qu'un `go.mod` est présent dans le dossier courant de closure ou dans un de ses parents, avec une
ligne `go` ou `toolchain` plus haute que la chaîne du `PATH`, ou que l'appelant fixe `GOTOOLCHAIN`. Le rejeu lance closure depuis
la racine du dépôt, sans `go.mod`. Le dossier courant de la tâche Konflux (kbc) n'est pas mesuré. Le téléchargement lui-même n'est
pas touché : il garde l'environnement de la section 2.

**Correction prévue (à sec).**
- `go version` tourne sous le même environnement que le téléchargement, `goEnv` : `HOME` jetable avec le fichier `mode` à `off`,
  `GOTOOLCHAIN=local`, `GOENV=off`, etc. Il est lancé depuis un dossier jetable, `<sortie>/tmp-go/version`, effacé ensuite.
- Son erreur n'est plus jetée : elle est écrite au journal à la place de la version. Le téléchargement suit quand même, puisqu'il
  garde `GOTOOLCHAIN=local`.
- La pose du `HOME` jetable (fichier `mode`) est mise en commun entre les deux appels.
- `banc/go.sum` est retiré de git, et le `go.sum` de la racine effacé.

**Banc.** Dans `gomod_temoins.sh`, chaque cas est lancé depuis un dossier courant à lui, d'abord vide, qui doit le rester. S'y ajoute
un témoin « appelant », lancé depuis un dossier qui contient un `go.mod` à `go 1.99` (relu après le passage), avec un `HOME` neuf,
sans `GOTOOLCHAIN` et avec `GOPROXY=off` chez l'appelant. Il passe si :
- la ligne de journal donne `go version go1.27.3` ;
- la trace ne montre aucun fils « ** telemetry ** » ;
- rien n'est écrit sous le `HOME` neuf ;
- le dossier courant ne contient que son `go.mod`, inchangé ;
- le code est 0.

| N° | Prédiction |
|---|---|
| GM39 | `gomod_temoins.sh` modifié, binaire `22fe8f30…` (avant correction) : `go-sum-change` **KO** (un `go.sum` apparaît dans son dossier courant), « appelant » **KO** (version vide, un fils de télémétrie, compteurs sous le `HOME` neuf), les 8 autres lignes OK |
| GM40 | Même banc, binaire corrigé : 10 OK sur 10. Tests unitaires : `go test ./...` passe, avec un test de `goVersion` lancé depuis un dossier à `go 1.99` |
| GM41 | Rejeu 27, complet : toutes les lignes du rejeu 26, sauf « témoins gomod de closure : 10 OK, 0 KO ». La ligne « gomod: go mod download by … (go version go1.27.3 linux/amd64) » de l'e2e est inchangée. Aucun `go.sum` hors des dossiers du rejeu |

## Mesures GM39 et GM40 (2026-12-07T10:18:55Z à 10:20:11Z, `banc/gomod_temoins.sh` modifié, journaux `gm39.txt`, `gm40.txt`)

| N° | Mesure | Verdict |
|---|---|---|
| GM39 | Binaire `22fe8f30…` : `go-sum-change` **KO** (un `go.sum` d'une ligne dans son dossier courant) ; « appelant » **KO** : journal « (…/go ()) », et 15 entrées sous le `HOME` neuf (compteurs de télémétrie `go@go1.27.3-…count` et verrou `go/pkg/mod/cache/download/golang.org/toolchain/@v/v0.0.1-go1.99.0.linux-amd64.lock`). Pas de fils « ** telemetry ** » dans ce cas, contrairement à la prédiction : `go version` s'arrête sur l'échec du téléchargement de chaîne. Les 8 autres lignes OK | **tenue** (deux KO), avec un détail faux : les compteurs viennent sans fils |
| GM40 | Binaire corrigé (`b5bbbb4a…`, construit par go 1.24.7 comme au rejeu) : 10 OK sur 10. « appelant » : « (go version go1.27.3 linux/amd64) », 0 fils, 0 entrée sous le `HOME` neuf, `go.mod` inchangé. `go test` passe, `TestGoVersion` compris | **tenue** |

Le `go test` lancé par go 1.27.3 avec le `GOROOT` de mise (1.24.7) hérité de l'environnement échoue (« version go1.24.7 does not
match go tool version go1.27.3 »). C'est un faux départ de la mesure, sans rapport avec closure : le rejeu construit et teste avec
go 1.24.7.

| N° | Prédiction du rejeu 27 (code corrigé) |
|---|---|
| GM41 | Inchangée (voir plus haut) : toutes les lignes du rejeu 26, sauf « témoins gomod de closure : 10 OK, 0 KO » |

## Précisions après la relecture du conseiller (après le rejeu 27)

- **D2 était mal décrit.** Les deux sondes ont lancé le `go` 1.27.3 seul, pas closure, dans le dossier de travail de la session :
  - `GOTOOLCHAIN=auto` dans un dossier à `go.mod` `go 1.99` ;
  - `GOTOOLCHAIN=go1.99.0` dans son dossier parent, **sans** `go.mod`.

  Les deux ont donné « go: downloading go1.99.0 », code 1. La seconde montre que le `GOTOOLCHAIN` de l'appelant suffit, sans
  aucun `go.mod`. C'est ce qui fonde la portée « ou que l'appelant fixe `GOTOOLCHAIN` ».
- **Dossiers effacés.** `defaut-goversion`, `gm39` et `gm40` sont effacés après la consignation. Restent `gm39.txt` et `gm40.txt`,
  sous `~/.cache/supply-chain-argo-l3/remplacant-go`.
- **D4, les fichiers égarés.** Une recherche sous tout `$HOME` (sans changer de système de fichiers, hors des dossiers de banc
  du remplaçant et des `node_modules`) et sous le dossier de travail de la session n'a trouvé aucun autre `go.sum` portant la ligne
  du témoin. Elle porte sur les fichiers plus récents que le journal du rejeu 24.
- **Autres processus lancés par closure** (relevé de `exec.Command` hors des tests) :
  - `git` (`internal/closure/git.go`) : environnement fixé (`PATH=/usr/bin:/bin`, `HOME` sous la sortie, configurations
    globale et système coupées), et `-C` vers un dossier jetable ;
  - `yarn` (façade, `internal/hermeto/yarn.go`) : `Dir` et `Env` fixés, avec `PATH` et `COREPACK_*` repris de l'appelant,
    comme décidé au chapitre yarn ;
  - aucun autre lancement n'hérite à la fois du dossier courant et de tout l'environnement.
