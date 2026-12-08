# Identifiants des mandataires pour tous les types, et mandataire dans `closure fetch` : cadrage à sec

Écrit le 2026-12-07 à partir de 21:48:09Z (`date -u`), avant tout code et toute mesure. Décisions du propriétaire du 07/12 :
« Chapitre mandataires » ; plus tôt, « Oui, il en faut » (identifiants) et « Les deux » (variable et fichier). Le cadrage a
été relu par le conseiller avant rédaction, et ses remarques sont intégrées.

Le chapitre a deux parts :
- les identifiants `proxy_login` et `proxy_password` pour gomod, yarn 2+, pip, cargo, bundler et pnpm, comme Hermeto, alors
  qu'aujourd'hui seul npm les accepte ;
- le mandataire et ses identifiants dans `closure fetch`, qui n'en a aucun aujourd'hui (forme à trancher, question Q1).

## 1. Lectures préalables (non prédites)

### Hermeto 0.64.0 (sources de `~/.cache/supply-chain-argo-l3/hermeto/src`, `hermeto/core/`)

Les références sont citées en fichier et ligne, sans code recopié.

- **Règles communes** (`config.py`:113-139) :
  - login et mot de passe vont ensemble ;
  - un login exige une URL de mandataire.
- **bundler** (`package_managers/bundler/main.py`:117-124, 138-140) : en-tête `Authorization: Basic` (aiohttp) sur toutes les
  URL de la liste, réécrites vers le mandataire.
- **pnpm** (`javascript/pnpm/main.py`:82-89, 98-107) : en-tête Basic sur les seules archives du registre réécrites vers le
  mandataire. Les autres partent sans en-tête.
- **pip** (`python/pip/main.py`:432-440, `_download_pypi_packages` l. 286-287) :
  - Basic seulement si l'index interrogé est le mandataire (`query_url == proxy_url`) ;
  - l'en-tête va alors à la résolution (requests) **et à toutes les URL de fichiers** rendues par l'index, quelle que soit
    leur origine.
- **yarn 2+** (`javascript/yarn/main.py`:354-362) : `npmAlwaysAuth: true` et `npmAuthIdent: "<login>:<mot de passe>"` en clair
  dans le `.yarnrc.yml` du projet, à côté de `npmRegistryServer` = mandataire.
- **gomod** (`gomod/main.py`:757-775, 1488-1503) :
  - si un login est posé, un fichier `NETRC` est écrit (`machine` = hôte et port de l'URL, `login`, `password` en clair) ;
  - `GOPROXY` doit alors être une URL seule, sinon refus « proxy_url must contain exactly one URL when login is present » ;
  - `GOAUTH` n'est pas posé : go lit `NETRC` par défaut.
- **cargo** (`cargo/config.py`:69-70, 169-186) :
  - le registre `cargo-proxy` reçoit `token = "Basic base64(login:mdp)"` ;
  - `global-credential-providers = ["cargo:token"]` est ajouté ;
  - le vrai `cargo vendor` télécharge.
- **npm** (`javascript/npm/resolver.py`:89-92) : Basic, chapitre clos.
- **konflux-build-cli 5cc0980d** (lu au chapitre mandataire, `cadrage-mandataire.md`) : ne transmet **aucun identifiant**,
  seulement les URL. Les identifiants ne servent donc que hors de la tâche Konflux standard (tâche maison, poste, CI).

### closure aujourd'hui

- **Qui télécharge** :
  - gomod : le vrai go (`gomod.go`, `goEnv` l. 392-396, avec `GOAUTH=off`) ;
  - yarn 2+ : le vrai yarn (`yarn.go`, `yarnSettings` l. 366-379). Le fichier de réglages est écrit en **0644** et nommé au
    hasard, sous `<sortie>/tmp-yarn/<n>`, effacé en fin de lancement ;
  - npm (package-lock) : le vrai npm, identifiants déjà donnés (chapitre clos) ;
  - pip, pnpm, bundler, cargo, ainsi que les entrées conditionnelles de yarn 2+ et les archives de yarn 1 : le client de
    closure (`network.Client`), à travers `network.Proxied`. Les règles `Rule{Base, Kind}` sont indexées par hôte de
    registre.
- **Client** (`network/network.go`:42-138) :
  - `AllowProxy` ajoute un préfixe ; `underProxy` rend le **premier** préfixe qui correspond ;
  - la façade appelle `AllowProxy` en parcourant une map (`hermeto/fetch.go`:145-148), donc l'ordre est aléatoire ;
  - une redirection depuis un mandataire doit rester sous le même préfixe.
- **Façade** :
  - `proxyPlan` (`hermeto/proxy.go`) : `registryUses` donne, par type demandé, les hôtes et le mandataire **par lequel** on
    passe (`via`). Une demande pip passe ses crates par le mandataire **cargo** ;
  - `npmCredentials` (`hermeto/config.go`:211-250) applique les règles de Hermeto, refuse les identifiants d'un type demandé
    autre que npm et ignore ceux d'un type non demandé ;
  - `proxyFor` (`config.go`:265-300) : une liste `GOPROXY` faite seulement d'entrées canoniques (`https://proxy.golang.org`,
    `direct`) vaut « pas de mandataire » ; sinon une URL seule est exigée.
- **`closure fetch`** (`cmd/closure/fetch.go`) : aucun mandataire. npm va à `https://registry.npmjs.org/`, yarn 2+ à son
  registre par défaut.
- **Banc** :
  - go 1.27.3 (`rejeu_final.sh` l. 16), yarn 4.18.0, npm 10, node 22 ;
  - `registre_tls.py --exige-auth` répond 401 sans le bon en-tête ;
  - les captures du vrai Nexus sont servies par `mandataire_banc.py` (`konflux_mandataire.sh`).

### go : lecture de la 1.27.3 du banc (`src/cmd/go/internal/auth`, `web/http.go`)

- `GOAUTH=off` coupe toute lecture de `NETRC` (`auth.go`, `AddCredentials`). Il faut donc `GOAUTH=netrc` pour que go envoie
  les identifiants.
- **Lecture du fichier** : `parseNetrc` découpe sur les blancs (`strings.Fields`). Un login ou un mot de passe à blanc ne
  peut pas s'écrire, et il n'y a pas de guillemets.
- **Portée** : l'identifiant est rangé sous `machine`, puis cherché par préfixes du chemin, en remontant jusqu'à
  « hôte[:port] ». C'est la différence avec la 1.24.7, qui ne tente que l'URL entière puis l'hôte. Il part donc vers **tout
  chemin** de cet hôte et port, pas seulement sous le préfixe du mandataire.
- **Envoi** : avant la première demande (`web/http.go`:130), puis de nouveau sur une réponse 4xx (l. 161).
- **Redirections** : `net/http` recopie l'en-tête vers le même nom d'hôte, **quel que soit le port**, et vers ses
  sous-domaines (`shouldCopyHeaderOnRedirect`, client.go:1017-1038). Le chapitre gomod a mesuré que go suit les
  redirections de `GOPROXY`.

### yarn 4.18.0 (non relu à la ligne, à mesurer)

- Ce que `npmAuthIdent` accepte : « login:mdp » en clair, ou sa forme base64 ? Point à mesurer (MY2).
- Les valeurs du fichier de réglages passent-elles par le développement `${VAR}` ? À mesurer (MY2).
- **Autres registres** : `yarnrcAllowed` (`yarn.go`:80-85) n'admet ni `npmScopes`, ni `npmRegistries`, ni
  `npmRegistryServer` dans le projet. Le seul registre que yarn connaît est donc celui que closure pose.

## 2. Conception proposée (à sec, à revoir après les mesures)

### 2.1 Règles communes (façade, puis `closure fetch` selon Q1)

- `npmCredentials` devient `proxyCredentials`. Il rend, **par type de mandataire** (`via` de `registryUses`), la valeur
  base64 de « login:mdp » (UTF-8). Les règles de Hermeto sont gardées :
  - login et mot de passe ensemble ;
  - URL exigée ;
  - pas de « : » dans le login.
- **Type demandé** : un identifiant est gardé quand son type sert de `via` à un type demandé, donc ceux de cargo pour une
  demande pip. Sinon il est ignoré et journalisé, comme aujourd'hui.
- **yarn 1** : son mandataire n'est pas utilisé (Hermeto), ses identifiants sont donc ignorés et journalisés.
- **Même hôte, identifiants différents** : deux types qui partagent un hôte doivent avoir le même mandataire (`proxyPlan`,
  déjà) et désormais les mêmes identifiants (npm et pnpm sur `registry.npmjs.org`). Sinon la demande est refusée.
- **Journal** : les identifiants ne sont jamais écrits dans le journal, `closure.json`, les SBOM ni les raisons de refus, et
  ne passent jamais en argument d'un processus.

### 2.2 Client de closure (pip, pnpm, bundler, cargo, entrées conditionnelles de yarn 2+)

- **Pose de l'en-tête** : `Client.AllowProxyAuth(prefix, basic)`. `Client.Get` pose `Authorization: Basic …` sur une demande
  sous un préfixe muni d'identifiants, et sur elle seule.
- **Choix du préfixe** : `underProxy` prend le **plus long** préfixe qui correspond, au lieu du premier d'un ordre aléatoire.
  Deux préfixes égaux ou emboîtés avec des identifiants différents sont refusés au départ. C'est le cas d'un mandataire pip
  dont le `FilesPrefix` contient la base d'un autre type.
- **pip** :
  - l'en-tête va à l'index du mandataire et aux fichiers admis sous son `FilesPrefix`, **jamais aux fichiers joints en
    direct** (exigences à URL directe) ;
  - **écart nommé avec Hermeto**, qui l'envoie à tous les fichiers ;
  - le `FilesPrefix` (chemin du mandataire sans `simple/`) est plus large que l'URL du mandataire. L'en-tête y part, et c'est
    dit.
- **cargo** : l'en-tête va à `config.json` et aux crates sous `dl`. `dl` est déjà contraint à l'origine et au chemin du
  mandataire. Écart : Hermeto passe par le jeton de cargo, closure envoie un en-tête Basic direct.
- **Redirections** : elles restent sous le même préfixe, et l'en-tête suit, puisque c'est le même hôte.
- **Statut provisoire** : pour pip, pnpm, bundler et cargo, ce code vit jusqu'au chapitre « vrai binaire » du type. Ce
  chapitre-là devra donner les identifiants au vrai binaire, comme pour npm.

### 2.3 gomod (vrai go)

- **Quand un login est posé**, closure écrit `<tmp-go>/netrc` (0600). Son contenu est une ligne `machine <hôte[:port]> login
  <l> password <p>`, l'hôte et le port étant ceux de la base donnée à `GOPROXY`.
- **Environnement** : `NETRC=<ce fichier>` et `GOAUTH=netrc` à la place de `GOAUTH=off`. Sans login, rien ne change
  (`GOAUTH=off`).
- **Pas pour `go version`** : le fichier n'est pas écrit pour cet appel, qui garde `GOAUTH=off`.
- **Refus avant go** :
  - un login ou un mot de passe qui contient un blanc, car netrc ne peut pas l'écrire. C'est plus strict que Hermeto, qui
    écrirait un fichier faux ;
  - un login avec un `GOPROXY` fait seulement d'entrées canoniques. Hermeto refuse la liste à virgule, mais, sur
    `https://proxy.golang.org` seul, enverrait les identifiants à proxy.golang.org.
- **Prix nommés** :
  - go envoie l'identifiant à tout chemin de l'hôte et du port du mandataire ;
  - sur redirection, il le recopie vers le même nom d'hôte, à tout port, et vers ses sous-domaines (à mesurer, MG3) ;
  - `<tmp-go>` n'est pas effacé si closure est tué, comme `.tmp-npm`.

### 2.4 yarn 2+ (vrai yarn)

- **Réglages** : `npmAlwaysAuth: true` et `npmAuthIdent` sont ajoutés au fichier de réglages tiré au hasard, qui passe en
  **0600** dès qu'il porte un identifiant. Il est effacé avec `tmp-yarn` en fin de lancement.
- **Forme de `npmAuthIdent`** :
  - la **forme base64** si yarn l'accepte (MY2) : même en-tête, et aucun `${`, `"`, `\` ni `#` dans la valeur ;
  - sinon, la forme claire de Hermeto, et refus d'un mot de passe qui contient `${`.
- **Sortie de yarn** : sa fin entre dans les raisons de refus. Le canari ne doit pas y paraître (MY4).

### 2.5 `closure fetch` : selon la réponse à Q1

Dans tous les cas :
- le code du plan, des règles, des marques SBOM et des identifiants sort de `internal/hermeto` vers un paquet commun ;
- seule la lecture des réglages diffère entre la façade et `closure fetch`.

## 3. Question au propriétaire

**Q1. Forme du mandataire et de ses identifiants dans `closure fetch`**, sachant que le mot de passe ne passe jamais en
argument :

- **(a) Mêmes noms que la façade** (recommandée) :
  - `closure fetch` lit `HERMETO_<TYPE>__PROXY_URL`, `__PROXY_LOGIN` et `__PROXY_PASSWORD`, et un fichier de réglages au
    format de Hermeto (`--config-file`) ;
  - les règles sont les mêmes, et les marques SBOM aussi ;
  - une seule convention : un réglage Konflux ou une CI qui marche pour la façade marche pour `closure fetch`.
  - Noms : ceux de Hermeto, donc `GOMOD` et non `GO_MOD`. Mesuré le 07/12 (`resultats/mandataire-noms-1.txt`) :
    Hermeto 0.64.0 ignore `HERMETO_GO_MOD__PROXY_URL` sans avertir et reste sur `proxy.golang.org`. closure l'ignore aussi,
    mais avec un avertissement.
- **(b) Noms propres à closure** : `CLOSURE_<TYPE>_PROXY_URL`, `_LOGIN`, `_PASSWORD`, et les URL dans `--settings`. Deux
  conventions à tenir.
- **(c) Les deux** : (a) et (b), avec une règle de priorité à écrire.

## 4. Mesures avant le code, avec leurs prédictions

Les mesures se font sur le banc, avec les canaris seuls (`canari-login-7f3a`, `canari-mdp-91bd`, faux `canari-faux-2c5e`), sous
`unshare -rn` quand le banc sert en 443.

| Mesure | Ce qui est fait | Prédiction |
|---|---|---|
| MG1 | go 1.27.3, `go mod download` contre `registre_tls.py --exige-auth`, avec `GOAUTH=netrc` et `NETRC` | code 0 ; chaque demande porte le bon en-tête |
| MG1b | la même, avec `GOAUTH=off` et le même `NETRC` | échec 401 ; aucune demande avec en-tête |
| MG1c | la même, mot de passe faux | échec 401 ; aucun repli ailleurs (une URL seule) |
| MG2 | l'en-tête part dès la première demande | oui (`web/http.go`:130) |
| MG3 | redirection du mandataire vers le même hôte à un autre port, puis vers un autre hôte | en-tête recopié vers l'autre port, pas vers l'autre hôte |
| MG4 | identifiants dans l'environnement et les arguments de go (`strace -f -v`) | seul le chemin de `NETRC` paraît, jamais le login ni le mot de passe |
| MY1 | yarn 4.18.0, `npmAlwaysAuth` et `npmAuthIdent` en clair, registre `--exige-auth` | code 0 ; en-tête juste sur métadonnées et archives |
| MY2 | `npmAuthIdent` en base64, et un mot de passe à `"`, `\`, `#`, `:`, `${HOME}`, non-ASCII | (N) ; prédiction : base64 accepté avec le même en-tête ; en clair, `${HOME}` est développé |
| MY3 | redirection du registre vers un autre port et un autre hôte | (N) : à relever, sans prédiction ferme |
| MY4 | mot de passe faux : sortie de yarn et raison du refus | refus ; ni le login ni le mot de passe dans la sortie |
| MC1 | tests unitaires du client | en-tête sous le préfixe seul ; plus long préfixe ; emboîtement à identifiants différents refusé ; aucun en-tête sur un fichier pip direct ; `config.json` de cargo authentifié ; redirection sous le préfixe authentifiée |
| MC2 | pip, pnpm, bundler, cargo sur les captures du vrai Nexus, `mandataire_banc.py` exigeant l'en-tête (option à ajouter, comme `--exige-auth`) | code 0 ; sortie identique à celle sans identifiants, hors rien ; 401 sans identifiants ; aucune demande sans en-tête |

## 5. Prédictions générales du chapitre (à tenir au rejeu)

- **Témoins inversés** :
  - `proxy-identifiant` (`konflux_temoins.sh`) : refusé aujourd'hui par « Proxy password must be set », il le reste (login
    sans mot de passe) ;
  - un témoin neuf, avec login et mot de passe sur un autre type que npm, passe ;
  - le refus « supported for npm only » disparaît ;
  - `TestNpmCredentials` est réécrit en `TestProxyCredentials`.
- **Par type** (gomod, yarn 2+, pip, pnpm, bundler, cargo), pour un registre qui exige l'en-tête :
  - sans identifiants : refus (401) ;
  - mot de passe faux : refus, sans repli direct ;
  - identifiants justes : code 0 ;
  - aucun en-tête hors du préfixe (client de closure) ou hors de l'hôte (go, yarn : portée nommée).
- **Canaris** : absents de `closure.json`, des SBOM, des journaux, des raisons de refus, des arguments et de l'environnement
  des processus enfants (`strace -v`), et de la sortie après le lancement.
- **Fichiers** : `netrc` et le fichier de réglages de yarn en 0600, effacés en fin de lancement.
- **Sans identifiants**, tout le reste est identique au rejeu 31 (rejeu complet, puisque l'outil change).

## 6. Ce que ce chapitre ne fait pas

- **Vrai Nexus authentifié** : il n'est pas mesuré, comme pour npm. Les identifiants sont mesurés sur des registres de banc
  qui exigent l'en-tête.
- **Jeton de cargo** : `cargo:token` est sans objet tant que closure télécharge les crates lui-même.
- **Autres schémas** : pas de jeton porteur ni d'authentification autre que Basic. Hermeto n'en a pas non plus.
- **Chapitres « vrai binaire »** : ceux de pip, pnpm, bundler et cargo ne sont pas ouverts ici.

## Additif après relecture du conseiller (relevé `date -u` : 2026-12-07T21:52:02Z), avant toute mesure et avant Q1

### Vérifié

- **yarn et un second registre** : `yarnGates` refuse avant yarn tout protocole autre que `npm:`, `workspace:` et le
  `patch:` intégré (`yarn.go`:188). Une entrée `jsr:` n'atteint donc pas le vrai yarn. Le seul registre de yarn reste celui
  que closure pose, mais la portée de l'identifiant est mesurée quand même (MY1b).
- **Témoins des identifiants** relus (grep de `banc/` et `fermeture/`) :
  - `proxy-identifiant` (`konflux_temoins.sh`:37) : gomod, login sans mot de passe. Il **reste refusé**, par « Proxy password
    must be set ». Ce n'est pas un témoin inversé, et la section 5 est corrigée ici ;
  - `identifiant` (`konflux_mandataire.sh`:94) : pnpm, login sans mot de passe. Il reste refusé, pour la même raison ;
  - `TestNpmCredentials` (`hermeto_test.go`:590) : le cas « autre type demandé » (gomod, `codeUnsupported`) **s'inverse**
    (accepté). Le cas « type non demandé, ignoré » reste ;
  - `fermeture/README.md`:185 dit « npm only » et doit être réécrit ;
  - aucun autre témoin n'attend le refus « npm only ».

### Corrections de la conception

- **Choix de l'identifiant (2.2)** :
  - `underProxy` sert aussi à `CheckRedirect` (`network.go`:57-61), qui compare l'identité du préfixe. Pour pip,
    `FilesPrefix` est ajouté avant `Base`, et une redirection de l'index vers un chemin sous `FilesPrefix` est admise
    aujourd'hui ;
  - passer `underProxy` au plus long préfixe la ferait refuser. **`underProxy` ne change donc pas** ;
  - l'identifiant est choisi par une recherche à part : le plus long préfixe muni d'identifiants ;
  - le refus des préfixes égaux ou emboîtés à identifiants différents reste ;
  - MC1 gagne un cas : une redirection de l'index pip vers `FilesPrefix` reste admise, avec l'en-tête.
- **« : » dans le login** : chez Hermeto, ce refus vient d'aiohttp, donc de bundler, pip, pnpm et npm seulement. closure le
  refuse aussi pour gomod, yarn 2+ et cargo : c'est **plus strict que Hermeto**, et c'est nommé.
- **MG1d (ajout)** : un mot de passe à `#`, `"`, `\` et non-ASCII dans `NETRC`. Prédiction : l'en-tête est juste, car netrc
  ne découpe que sur les blancs.
- **MY1b (ajout)** : l'identifiant est rangé sous `npmRegistries["<mandataire>"]` au lieu du premier niveau. On compare la
  portée des deux formes : quel en-tête part vers un autre hôte, ou un autre port, après redirection. C'est une prédiction
  (N), et la forme retenue suivra la mesure.

### Prix de l'option (a) de Q1, ajouté à la question

- **Aujourd'hui** : `closure fetch` ignore les variables `HERMETO_*`.
- **Avec (a)** : des variables présentes dans l'environnement changeraient ce qu'il écrit, à savoir l'URL pip du mandataire
  dans `closure.json` et les marques au SBOM. Elles le feraient aussi sans que l'appelant l'ait voulu, par exemple dans une
  CI qui les pose pour la façade.
- **Variante (a')** : les mêmes noms et le même fichier, mais lus **seulement sur option explicite** de `closure fetch`
  (par exemple `--proxies-hermeto`). Sans l'option, rien n'est lu, comme aujourd'hui.

## Décision du propriétaire (relevé `date -u` juste après la réponse : 2026-12-07T21:54:39Z)

- **Q1 : « (a') Sur option »**.
  - `closure fetch` lit les noms de la façade (`HERMETO_<TYPE>__PROXY_URL`, `__PROXY_LOGIN`, `__PROXY_PASSWORD`, et le
    fichier de réglages au format de Hermeto) **seulement sur option explicite**. Sans l'option, rien n'est lu, comme
    aujourd'hui.
  - Le nom exact de l'option sera fixé à la conception du code.
  - Les règles, les marques SBOM et les identifiants passent par le code commun avec la façade.

## Prédictions détaillées des mesures MG et MY (écrites avant les scripts et avant tout lancement)

- **Reclassement de MC1 et MC2** : elles mesurent le client de closure, qui n'envoie encore aucun en-tête. Elles deviennent
  des témoins après le code (section 5).
- **Communs aux mesures** :
  - canaris seuls : login `canari-login-7f3a`, mot de passe `canari-mdp-91bd`, mot de passe faux `canari-faux-2c5e` ;
  - « juste » veut dire `Basic base64(login:mdp)` octet pour octet ;
  - les journaux des serveurs de banc notent la présence de l'en-tête (« juste », « fausse » ou « sans »), jamais sa
    valeur.
- **MG (`banc/mandataires_go.sh`)** :
  - go 1.27.3, `go mod download -json` dans une copie de go-yq ;
  - environnement de `goEnv` (`gomod.go`:392-403), sauf `GOAUTH` et `NETRC` ;
  - `GOPROXY` = captures du vrai Nexus servies par `mandataire_banc.py` en mode copie, sous `unshare -rn`, avec l'option
    `--exige-auth` ajoutée au banc ;
  - cas :
    - MG1 (`GOAUTH=netrc`) : code 0, toutes les demandes « juste », aucune 401 ;
    - MG2 : la première ligne du journal est « juste » ;
    - MG1b (`GOAUTH=off`) : code non nul, que des « sans » ;
    - MG1c (mot de passe faux) : code non nul, que des « fausse » ;
    - MG1d (mot de passe `canari#"\é-91bd`) : code 0, toutes « juste » ;
    - MG3a : redirection d'un zip vers `https://127.0.0.1:18444/…` (même nom d'hôte, autre port), second serveur exigeant
      l'en-tête. Prédiction : l'en-tête est recopié, « juste », code 0 ;
    - MG3b : la même redirection vers `https://127.0.0.2:18443/…`. Prédiction : « sans », 401, code non nul ;
    - MG4 (`strace -f -v -e trace=execve`) : ni le login ni le mot de passe dans les arguments ou l'environnement d'un
      processus. Seul le chemin de `NETRC` paraît.
- **MY (`banc/mandataires_yarn.sh`)** :
  - yarn 4.18.0, copie de Traefik webui, réglages de `runYarn` comme `yarn_registre.sh` ;
  - `registre_tls.py --exige-auth` sur `127.0.0.1:18481` ;
  - cas :
    - MY0 (sans identifiant) : code non nul, que des 401 « sans » ;
    - MY1 (`npmAlwaysAuth` et `npmAuthIdent` en clair au premier niveau) : code 0, toutes « juste », 622 zips ;
    - MY1b (identifiant sous `npmRegistries["//127.0.0.1:18481"]`, sans rien au premier niveau) : code 0, toutes « juste » ;
    - MY2a (`npmAuthIdent` en base64) : code 0, toutes « juste » ;
    - MY2b (en clair, mot de passe `canari${HOME}#"\é`) : (N). Prédiction : « fausse » si yarn développe `${HOME}` ;
    - MY2c (le même mot de passe, en base64) : code 0, toutes « juste » ;
    - MY3a : redirection de react-icons vers `127.0.0.1:18482` (autre port), second registre exigeant l'en-tête : (N), à
      relever ;
    - MY3b : la même vers `127.0.0.2:18481` (autre hôte) : (N). Prédiction faible : « sans » ;
    - MY4 (mot de passe faux, `strace -f -v -e trace=execve`) : code non nul. Le login et le mot de passe n'apparaissent ni
      dans la sortie de yarn ni dans les arguments ou l'environnement des processus. MY1 est relu de la même façon.

## Mesures MG (2026-12-07T21:57:26Z à 21:57:45Z, `banc/mandataires_go.sh` sur `4e8ee748`, banc non commité, journal `resultats/mandataires-go-2.txt`)

Le passage 1 (`resultats/mandataires-go-1-essai.txt`) a buté sur un défaut du banc : `strace` était cherché dans le `PATH`
réduit de `env -i`, et MG1 a fini en code 127, sans aucune demande. Le chemin complet est corrigé, puis toute la série est
rejouée dans un dossier neuf. Les cinq autres cas donnent le même résultat aux deux passages.

| Cas | Prédiction | Mesure |
|---|---|---|
| MG1 (`GOAUTH=netrc`) | code 0, toutes « juste », aucune 401 | **tenue** : code 0, 109 demandes, toutes 200 « juste » |
| MG2 | la première demande porte l'en-tête | **tenue** : première ligne 200 « juste » |
| MG1b (`GOAUTH=off`) | échec, que des « sans » | **tenue** : code 1, 66 demandes, toutes 401 « sans » |
| MG1c (mot de passe faux) | échec, que des « fausse » | **tenue** : code 1, 66 demandes, toutes 401 « fausse » |
| MG1d (`canari#"\é-91bd`) | code 0, toutes « juste » | **tenue** : code 0, 109 demandes « juste » |
| MG3a (redirection vers le même hôte, port 18444) | en-tête recopié, code 0 | **tenue** : le second serveur reçoit le zip avec l'en-tête « juste » |
| MG3b (redirection vers 127.0.0.2) | « sans », 401, échec | **tenue** : deux demandes « sans » au second serveur (go relance une fois), code 1, `401 Unauthorized` |
| MG4 (`strace -v`, MG1) | ni login ni mot de passe dans les arguments ou l'environnement | **tenue** : 2 `execve`, `NETRC=` vu deux fois, 0 canari |

Aucun canari n'apparaît dans la sortie de go, son erreur ni le journal des serveurs, dans aucun cas. La conception 2.3 tient :
`GOAUTH=netrc` et `NETRC` en 0600. Le prix nommé est mesuré : l'identifiant suit une redirection vers le même nom d'hôte à un
autre port (MG3a), comme npm (NB-ID ID3).

## Mesures MY (2026-12-07T21:58:38Z à 21:59:57Z, `banc/mandataires_yarn.sh` sur `4e8ee748`, banc non commité, journal `resultats/mandataires-yarn-1.txt`)

| Cas | Prédiction | Mesure |
|---|---|---|
| MY0 (sans identifiant) | échec, que des 401 « sans » | **tenue** : code 1, 809 demandes 401 « sans », `YN0041 Invalid authentication (as an anonymous user)` |
| MY1 (en clair, premier niveau) | code 0, toutes « juste », 622 zips | **tenue** : code 0, 619 demandes 200 « juste », 622 zips |
| MY1b (sous `npmRegistries["//127.0.0.1:18481"]`) | code 0, toutes « juste » | **tenue** : identique à MY1 |
| MY2a (base64) | code 0, toutes « juste » | **tenue** : identique à MY1 |
| MY2b (en clair, `canari${HOME}#"\é`) | (N) ; « fausse » si `${HOME}` est développé | code 1, 810 demandes 401 « fausse ». **La cause n'est pas séparée** : développement de `${HOME}` ou lecture des échappements, non mesuré (N) |
| MY2c (le même mot de passe en base64) | code 0, toutes « juste » | **tenue** : code 0, 619 « juste » |
| MY3a (redirection vers le même hôte, port 18482) | (N) | yarn **n'envoie pas** l'en-tête au second registre (401 « sans »). Après le 401, il demande `/-/whoami` au registre, avec l'en-tête (404). Code 1, 621 zips |
| MY3b (redirection vers 127.0.0.2) | (N), faible : « sans » | **tenue** : 401 « sans », même suite que MY3a |
| MY4 (mot de passe faux) | échec, aucun canari | **tenue** : code 1, 810 demandes 401 « fausse », 0 canari dans la sortie ni dans les `execve` (arguments et environnement) |

Dans tous les cas, aucun canari n'apparaît dans la sortie de yarn, ni dans les arguments ou l'environnement de ses trois
`execve`.

### Ce que les mesures fixent pour la conception 2.4

- **Forme** : `npmAuthIdent` est écrit en **base64** (MY2a, MY2c). Le même en-tête part, et un mot de passe à caractères
  spéciaux passe. La forme claire, celle de Hermeto, échoue sur ce mot de passe dans le banc (MY2b, réglages écrits à la main par
  le banc et non par Hermeto ; cause séparée par MY2d et MY2e).
- **Place** : au premier niveau, comme Hermeto. MY1b donne le même résultat, et les portes de yarn n'admettent aucun autre
  registre (additif). `npmRegistries` reste une parade connue, non retenue.
- **Redirections** : yarn ne recopie l'identifiant ni vers un autre port, ni vers un autre hôte. Une archive redirigée hors du
  registre échoue donc en 401 sous un mandataire authentifié. C'est le même refus que pour toute redirection hors du préfixe
  côté closure, mais par une autre voie, et c'est nommé. Comparé à go (MG3a), yarn est plus étroit.
- **Mode** : le fichier de réglages est écrit en 0600 dans le banc (`-rw-------` relu sur MY1). closure fera de même.

## Relecture du conseiller après MG et MY (relevé `date -u` : 2026-12-07T22:03:13Z), avant le code

### MY2b : séparation de la cause (avant lancement)

Deux cas de plus, avec le reste comme MY2b (en clair, premier niveau) :
- **MY2d**, mot de passe `canari${HOME}` : prédiction faible « fausse », si yarn développe `${HOME}` ;
- **MY2e**, mot de passe `canari#"\é` : prédiction faible « juste », la lecture YAML des échappements étant correcte.

Dans les deux cas, la conception reste la forme base64.

### gomod : relances sur 401 (choix de session, écart nommé)

- **Constat** : `runGo` relance toute la commande jusqu'à 5 fois (`gomod.go`:31, 505-508), comme Hermeto, qui relance sur tout
  échec (`gomod/go.py`:254-270).
- **Risque** : avec un mot de passe faux, cela fait 5 passages d'environ 66 demandes refusées sur un vrai compte (MG1c), ce qui
  peut verrouiller le compte.
- **Choix** : closure **arrête les relances** quand la sortie de go dit `401 Unauthorized` ou `403 Forbidden`. C'est un écart
  avec Hermeto, nommé.
- **Prédiction du témoin** : un seul passage de go, environ 66 demandes « fausse » au journal, puis un refus qui nomme le 401.

### `closure fetch` : conception (décision (a'))

- **`--hermeto-proxies`** : lit les variables `HERMETO_<TYPE>__PROXY_URL`, `__PROXY_LOGIN` et `__PROXY_PASSWORD`, avec les
  règles de la façade (`environProxies`, `environCredentials`).
- **`--hermeto-config <fichier>`** : lit les sections de mandataire d'un fichier au format de Hermeto (`<type>.proxy_url`,
  `proxy_login`, `proxy_password`), puis les variables, qui l'emportent, comme dans la façade. Toute autre clé du fichier est
  ignorée par `closure fetch`.
- **Sans ces options** : rien n'est lu, comme aujourd'hui.
- **Commun** : plan, règles, identifiants et marques SBOM passent par le paquet commun, sorti de `internal/hermeto`. Une
  option `--…` sans mandataire posé ne change rien.

### Témoins ajoutés (section 5)

- **`closure fetch` sans option** :
  - variables `HERMETO_*` posées, mandataire injoignable ;
  - sortie identique octet pour octet à celle sans variables ;
  - aucune demande au mandataire.
- **`closure fetch --hermeto-proxies`** :
  - sur un même cas, mêmes `deps/`, `closure.json` et marques SBOM que la façade avec les mêmes variables ;
  - mêmes refus que la façade : login seul refusé, type non utilisé ignoré.
- **Forme base64 des canaris** : `base64(login:mdp)` est cherché en plus du login et du mot de passe, dans `closure.json`, les
  SBOM, les journaux, les raisons de refus et tout l'arbre de sortie après le lancement.
- **gomod sur 443 sans port** :
  - mandataire de banc en `https://127.0.0.1/…`, sous `unshare -rn` ;
  - `machine` tiré de la même base que `GOPROXY`, donc `127.0.0.1` sans port ;
  - prédiction : code 0, toutes les demandes « juste ».
- **Portée réduite au préfixe pour go** : non retenue. La remontée des préfixes de chemin dépend de la version de go (1.24.7
  contre 1.27.3), et Hermeto écrit l'hôte et le port. Le prix « tout chemin de l'hôte » reste nommé.

### Ordre du code

1. Déplacement seul, tests verts : plan, règles, marques et identifiants sortis de `internal/hermeto` vers un paquet commun,
   sans changement de comportement.
2. Client de closure : tests MC1 écrits d'abord.
3. gomod (`NETRC`, `GOAUTH`, arrêt des relances sur 401 et 403).
4. yarn 2+ (base64, 0600).
5. Options de `closure fetch`.
6. Témoins, puis rejeu complet.

## Mesures MY2d et MY2e (2026-12-07T22:03:29Z à 22:03:45Z, `banc/mandataires_yarn.sh` sur `c5260cb5`, journal `resultats/mandataires-yarn-2.txt`)

| Cas | Prédiction | Mesure |
|---|---|---|
| MY2d (en clair, `canari${HOME}`) | faible : « fausse » | **tenue** : code 1, 810 demandes 401 « fausse » |
| MY2e (en clair, `canari#"\é`) | faible : « juste » | **tenue** : code 0, 619 demandes 200 « juste », 622 zips |

- **Cause de MY2b** : `${HOME}`. yarn traite `${…}` dans la valeur, et la lecture YAML des échappements est juste.
- **Hermeto** : il écrit la forme claire, donc on en déduit qu'un mot de passe à `${` y échouerait de même. Ce n'est pas
  mesuré sur Hermeto (N).
- **Conception** : la forme base64 de closure n'a jamais de `${`, `"`, `\` ni `#`.
- Aucun canari dans la sortie de yarn ni dans les `execve`.

## Additif avant le code de `closure fetch` (relevé `date -u` : 2026-12-08T08:47:10Z, relecture du conseiller)

Fait depuis l'ordre du code : étapes 1 à 4 et identifiants communs de la façade (`4f87a7e3` à `3f6f2940`), tests écrits et
commités avant chaque code, deux mutations de gomod vues par les tests.

### Marques SBOM : une phrase du cadrage était fausse

- **État réel, lu dans le code** : le champ `Proxy` du modèle n'est écrit que par le format de Hermeto (`sbom/hermeto.go`,
  `model.go`:46). Dans la façade, `markProxied` passe après l'écriture des SBOM de `closure.Fetch` : `closure.bom.cdx.json`
  et `closure.bom.spdx.json` n'ont jamais porté de marque sous mandataire, et c'est l'état validé par les rejeux.
- **Ce qui était écrit** : « les marques SBOM aussi » (Q1, option (a)) et « mêmes marques SBOM que la façade » (témoin de
  `closure fetch --hermeto-proxies`). Pour `closure fetch`, qui n'écrit que ses propres SBOM, c'était faux.
- **Témoin réécrit** : `closure fetch --hermeto-proxies` contre la façade, mêmes variables, sur un même cas :
  - `deps/` et `closure.json` égaux octet pour octet ;
  - `bom.json` et `bom.spdx.json` de `closure fetch` égaux à `closure.bom.cdx.json` et `closure.bom.spdx.json` de la
    façade, dates neutralisées ;
  - le `bom.json` façon Hermeto (marques) reste propre à la façade.
- **Question Q2 posée au propriétaire** (ne bloque pas le code de l'étape 5, qui ne diffère que d'un appel ; bloque les
  prédictions des témoins et le rejeu).

### Lecture du fichier par `--hermeto-config`

- Le cadrage dit « toute autre clé du fichier est ignorée ». `ReadFile` refuse aujourd'hui les clés inconnues,
  `gomod.environment_variables` et la section `closure` (rôle de la façade). Pour `closure fetch` :
  - la section `closure` est ignorée et le journal le dit (les réglages de `closure fetch` viennent de `--settings`) ;
  - une clé inconnue et `gomod.environment_variables` sont ignorées et journalisées ;
  - une clé de mandataire lue (`proxy_url`, `proxy_login`, `proxy_password`, `goproxy_url`) d'un mauvais type reste refusée.
- Test à écrire d'abord : le fichier de la façade, avec sa section `closure:`, passe `--hermeto-config`.

### Client de closure : arrêt après un 401 ou un 403 (choix de session, écart nommé)

- **Constat** : `Client.Get` ne relance pas sur un 4xx, mais rien n'arrête la série : avec un mot de passe faux, une
  demande refusée par entrée de pip, pnpm, bundler ou cargo, sur un vrai compte. C'est le risque nommé pour go.
- **Choix** : après un 401 ou un 403 reçu sous un préfixe muni d'identifiants, le client refuse toute demande suivante sous
  un préfixe muni d'identifiants, sans l'envoyer, avec une raison qui nomme le code reçu. Hermeto n'a pas cet arrêt.
- **Prédiction du témoin** (mot de passe faux, un cas pip ou pnpm) : au plus 8 demandes « fausse » (les téléchargements en
  vol, `closure.go`:258), code 2 ou refus, raisons qui nomment le 401, aucun canari.

### Fuite préexistante d'une URL à identifiants (mesurée)

- `regproxy.For` écrit l'URL brute dans son refus (`%q`). Mesuré à 08:47Z par un test jetable : avec
  `https://canari-login-7f3a:canari-mdp-91bd@n.example.org/x/`, les trois types (npm, gomod, cargo) écrivent le login et le
  mot de passe en clair dans la raison, qui va au journal de la façade, et désormais aussi à celui de `closure fetch`.
- **Correction** : la partie identifiant de l'URL est masquée dans tout refus de `For`, avec un test canari.

### Lignes de journal changées

- « proxy credentials of npm: given to npm in its own settings file » devient « proxy credentials of npm: kept, never
  logged », et les outils écrivent leur propre ligne (npm, yarn, go). `grep` dans `banc/` : aucun témoin ne cherche
  l'ancienne ligne.

### `closure fetch` : ordre des clients

- Comme la façade : un seul client, `regproxy.Wire` (qui pose `YarnNet`), puis le cache devant `opts.Net` seul. Sans option,
  le plan est vide et le comportement est celui d'aujourd'hui (un client de plus pour yarn n'avait pas d'état propre).
- Sans option, `EnvironProxies` et `EnvironCredentials` ne sont pas appelés. Avec une option, une variable d'un type inconnu
  est journalisée comme ignorée, comme dans la façade.

## Décision Q2 du propriétaire (relevé `date -u` juste après la réponse : 2026-12-08T08:52:20Z)

- **Q2 : « Sans marque (Reco.) »**. Les SBOM propres de closure (`bom.json` et `bom.spdx.json` de `closure fetch`,
  `closure.bom.cdx.json` et `closure.bom.spdx.json` de la façade) ne portent pas de marque de mandataire, comme aujourd'hui.
  Seul le `bom.json` façon Hermeto de la façade porte la marque. Le témoin réécrit de l'additif du 08/12 s'applique.

## Prédictions des témoins MT (écrites avant le script `banc/mandataires_temoins.sh`, relevé `date -u` : voir le commit)

Dispositif : la façade (`hermeto fetch-deps`, lien vers closure) et `closure fetch`, sur les sources de `konflux_mandataire.sh`
(go-yq, pnpm-ni, propshaft, cargo-fd, pip-sigstore, traefik webui), servies par les **captures du vrai Nexus** en mode copie
avec `--exige-auth` (en-tête `Basic base64(canari-login-7f3a:canari-mdp-91bd)`), sous `unshare -rn` ; pip réseau ouvert avec
`HTTPS_PROXY` mort, comme X1. `SOURCE_DATE_EPOCH` fixé. Identifiants posés pour le type demandé (et cargo pour pip).

| Témoin | Prédiction |
|---|---|
| MT-base, par type | façade sans identifiants, mandataire sans exigence : code 0 (référence) |
| MT-juste, par type (gomod, pnpm, bundler, cargo, pip, yarn) | code 0 ; toutes les demandes du journal « juste », aucune « sans » ni « fausse » ; **arbre de sortie identique octet pour octet** à MT-base |
| MT-sans, par type | façade sans identifiants, mandataire exigeant : code non nul, pas de `bom.json` ; toutes les demandes « sans » ; gomod : un seul passage de go (66 demandes, MG1b) |
| MT-faux, client (pnpm, bundler, cargo, pip) | refus ; au plus 8 demandes « fausse » (cargo : 1, `config.json`) ; la raison nomme le 401 |
| MT-faux, gomod | refus ; un seul passage de go : 66 demandes « fausse » (MG1c) ; la raison nomme `401 Unauthorized` |
| MT-faux, yarn | refus ; un seul lancement de yarn, de l'ordre de 810 demandes « fausse » (MY4) : **prix nommé**, yarn n'a pas d'arrêt et closure ne le relance pas |
| MT-canaris, par cas juste et faux | aucun des cinq canaris (login, mot de passe, mot de passe faux, `base64(login:mdp)`, `base64(login:faux)`) dans l'arbre de sortie, le journal de la façade ni le journal du mandataire ; aucun dans les `execve` des processus enfants (strace `-f -v -s 4096`), hors l'`execve` de closure qui reçoit les variables |
| MT-443 | gomod, mandataire sur `127.0.0.1:443`, `GOPROXY` sans port : code 0, toutes « juste » |
| MT-url | `HERMETO_PNPM__PROXY_URL=https://canari-login-7f3a:canari-mdp-91bd@…` : refus avant toute demande, raison avec `***@`, aucun canari au journal |
| MT-fetch-0 | `closure fetch` sans option, variables `HERMETO_*` posées (mandataire exigeant, identifiants justes), pnpm par le vrai registre (réseau) : sortie identique octet pour octet à `closure fetch` sans variables ; aucune demande au mandataire |
| MT-fetch-1, gomod, pnpm, yarn | `closure fetch --hermeto-proxies` contre la façade, mêmes variables, identifiants justes : code 0 ; `deps/` et `closure.json` égaux ; `bom.json` et `bom.spdx.json` égaux à `closure.bom.cdx.json` et `closure.bom.spdx.json` de la façade ; toutes les demandes « juste » |
| MT-fetch-2 | `closure fetch --hermeto-config f` (identifiants dans le fichier, section `closure` présente) pour pnpm : code 0, toutes « juste », sortie égale à MT-fetch-1 pnpm ; journal : section `closure` ignorée |
| MT-fetch-3 | `closure fetch --hermeto-proxies`, login seul : refus « Proxy password must be set » ; identifiants de gomod posés sur une demande pnpm : ignorés et journalisés, code 0 |

Faible : l'égalité de `closure.json` entre la façade et `closure fetch` n'a jamais été mesurée (N) ; un écart serait relu
avant tout verdict.

## Témoins MT, passage 1 (essai, 08:55:38Z à 08:59:54Z, `resultats/mandataires-temoins-1-essai.txt`)

- Toutes les prédictions tiennent, sauf **MT-juste cargo et pip : « DIFFÉRENT »**. Relu : les seuls écarts sont le chemin
  absolu du dossier du cas (`cargo-base/output` contre `cargo-juste/output`) dans `.build-config.json`,
  `closure-env/cargo/home/config.toml` et `closure-env/git/gitconfig`. C'est un **défaut du banc** (prédiction « octet pour
  octet » sur deux dossiers de noms différents), pas de l'outil. La comparaison neutralise désormais ce chemin ; relancée sur
  les sorties du passage 1 : cargo, pip et gomod « égal ».
- Mesuré : arrêt du client à 8 demandes « fausse » (pnpm, bundler), 1 (cargo, `config.json` ; pip, premier index) ; go : un
  passage, 66 ; yarn : 810 « fausse » (prix nommé) ; `closure fetch` égal à la façade sur gomod, pnpm et yarn (`deps/`,
  `closure.json`, les deux SBOM) ; aucun canari dans les sorties, journaux ni `execve` des enfants.
- MT-sans pip : une seule demande (le premier index refusé arrête pip dans closure) ; MT-sans cargo : 88 « sans » (sans
  identifiants, pas d'arrêt du client, `config.json` redemandé par crate). Conformes à « toutes sans ».

## Prédictions du rejeu complet (rejeu 32, avant lancement)

| Partie | Prédiction |
|---|---|
| tests go | 18 paquets ok (`internal/regproxy` en plus) |
| `diff_fermetures.py`, `temoins.py`, `temoins_suite.py` | identiques au rejeu 31 |
| `konflux_temoins.sh` | tous OK ; `proxy-identifiant` refusé par « Proxy password must be set » |
| `konflux_mandataire.sh` | identique au rejeu 31, sauf la raison de X5 `url-identifiants`, qui affiche `https://***@…` au lieu de l'identifiant (correction de la fuite) ; X5 `identifiant` (login seul) refusé comme avant |
| `npm_temoins.sh` | T1 à T10 conformes |
| `mandataires_temoins.sh` | comme le passage 1, avec MT-juste « égal » pour les six types |
| reste | identique au rejeu 31, aux écarts connus près (ordre de l'oracle et de Hermeto sur `generic`, empreintes de commits datés, connexions de yarn au vrai registre) |

## Additif après le rejeu 32 (relevé `date -u` : 2026-12-08T09:59:08Z, relecture du conseiller)

### Le masquage de l'URL à identifiants se contourne (mesuré)

- Test jetable sur `regproxy.For` (npm et gomod), mot de passe canari variant :
  - `canari/mdp` et `canari|mdp` : « unreadable URL », **URL entière en clair** ;
  - `canari,mdp` : URL entière en clair (npm ; gomod par le message de liste) ;
  - `canari@mdp` : `https://***@mdp@…`, **la fin du mot de passe reste** ;
  - `canari%2Fmdp` : masqué.
- « Fuite corrigée » (verdicts du rejeu 32) était donc trop fort : le témoin MT-url n'essayait qu'un mot de passe simple.
- **Correction** : une URL de mandataire qui contient `@` n'est plus jamais affichée, ni dans un refus ni au journal ; le
  refus dit seulement qu'elle n'est pas montrée parce qu'elle porte un `@`.

### Arrêt du client : un 403 n'est pas toujours un refus des identifiants

- Un Nexus ou un Artifactory peut répondre 403 pour un seul artefact (politique). Le client coupe alors toutes les demandes
  munies d'identifiants, avec une raison qui accuse les identifiants, et `closure fetch` n'affiche que 20 refus triés : la
  vraie cause peut disparaître.
- **Correction** : l'arrêt reste (choix de session du 08/12), mais la raison de chaque demande non envoyée nomme l'URL qui a
  reçu le 401 ou le 403 et le code, sans accuser les identifiants.
- **Témoin MT-403** : pnpm, identifiants justes, le mandataire de banc répond 403 pour une archive (option `--interdit` à
  ajouter à `mandataire_banc.py`). Prédiction : refus ; une seule demande 403 au journal, au plus 8 demandes en tout après
  elle ; les raisons des demandes non envoyées nomment l'URL de l'archive interdite et 403.

### npm par `closure fetch` avec identifiants

- Chemin neuf, couvert seulement par la façade (`npm_temoins.sh`). npm entre dans les six types de MT (base, juste, sans,
  faux, canaris) et dans MT-fetch-1.
- Prédictions : MT-juste npm code 0, toutes « juste », sortie égale à MT-base ; MT-sans et MT-faux npm : refus, aucun canari,
  nombre de demandes non prédit (N : npm, pas closure, décide de ses relances) ; MT-fetch-1 npm égal à la façade.

### MT-url élargi

- Mots de passe `canari/mdp`, `canari@mdp`, `canari,mdp`, `canari|mdp` et le simple, pour pnpm et gomod. Prédiction : refus
  avant toute demande, aucun canari ni fragment de mot de passe (`mdp`) au journal.

### Prédictions du rejeu 33

- Comme le rejeu 32, plus les témoins ci-dessus ; `konflux_mandataire.sh` X5 `url-identifiants` (`u:p@`) affiche le message
  « URL not shown » au lieu de `***@`.

## Témoins, passage 2 (essai, 10:00:54Z à 10:08:52Z, `resultats/mandataires-temoins-2-essai.txt`)

- Toutes les prédictions de l'additif de 09:59:08Z tiennent : MT-url, dix cas (pnpm et gomod, cinq mots de passe), refus
  avant toute demande, ni « canari » ni « mdp » au journal ; MT-403, 7 demandes après le 403, 24 refus qui nomment l'archive
  et 403, aucun qui accuse les identifiants ; npm égal à MT-base et à `closure fetch`.
- **Mesuré (N)** : npm avec un mot de passe faux fait 482 demandes refusées (et autant sans identifiants) : prix nommé,
  comme yarn ; closure ne relance pas npm sur un refus d'authentification (la relance O3 ne vise que `ERESOLVE` et `EUSAGE`).
