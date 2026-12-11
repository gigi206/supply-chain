# pip téléchargé par le vrai pip : cadrage et prédictions, à sec

Écrit le 2026-12-10, après la décision du propriétaire « pip (Reco.) » (réponse à « Chapitre « vrai binaire » suivant, après
pnpm » ; relevé `date -u` juste après la réponse : 2026-12-10T21:28:25Z), avant tout code et avant toute mesure.

**pip a déjà été lancé, sans isolement**, pendant les lectures qui ont précédé la question, depuis le dossier de travail et
sous le vrai `HOME` :
- `pip --version` (cale de mise) ;
- `mise which pip` ;
- `/usr/bin/python3 -m pip --version`.

Relevé après coup (`find -newermt 2026-12-10T21:25:00Z`, relevé `date -u` 21:30:55Z) : 0 fichier écrit sous `~/.cache/pip` et
sous `~/.local/share/mise/installs/python` ; sous `~/.local/state`, seuls deux fichiers de syncthing ; sous `~/.config`, aucun
fichier dont le nom porte `pip` ou `python`.

- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md). Chapitres clos : gomod, yarn 2+, npm,
  mandataires, cargo, pnpm ([etat-en-vigueur.md](etat-en-vigueur.md)).
- **Pas un type du service** : sample-app n'utilise que gomod et npm (`banc/rejeu_final.sh`:43). Ce chapitre est de la
  complétude, comme cargo et pnpm.
- **Code de Hermeto** (GPL) : lu, jamais copié ; seules des références fichier:ligne figurent ici (Hermeto 0.64.0,
  `hermeto/core/package_managers/python/pip/`).
- **Code de pip** (MIT) : lu dans le pip 26.0.1 installé par mise
  (`~/.local/share/mise/installs/python/3.13.12/lib/python3.13/site-packages/pip/_internal/`) ; références fichier:ligne
  relatives à ce dossier.

## 1. Lectures préalables (non prédites)

### Ce que fait Hermeto

- **Il ne lance pas pip** (aucun `run_cmd`, cadre général, section 2). Il télécharge lui-même chaque fichier
  (`main.py`:275-300 pour PyPI, :321 pour git, :351-379 pour les URL), et contrôle les empreintes (`main.py`:265).
- **sdists par défaut, roues sur option** : filtres `binary` (`main.py`:417-445, :465-476). Pour chaque sdist téléchargé,
  Hermeto vérifie seulement la présence de `PKG-INFO` dans l'archive (`main.py`:299-300, :702-736). Il n'exécute rien.
- **Crates Rust des sdists** : `filter_packages_with_rust_code` (`main.py`:640), puis téléchargement des crates (`rust.py`).
- Pour pip, le vrai binaire au téléchargement irait donc **plus loin que Hermeto**, comme pour npm et pnpm.

### Ce que fait closure aujourd'hui

- **Choix des fichiers** (`internal/closure/before.go`:394-527, `pypiFiles`) :
  - `requirements.txt` ne donne que des empreintes ;
  - l'index JSON de PyPI dit quel fichier porte chacune ;
  - closure prend **chaque fichier de l'index dont le sha256 est dans le verrou** ;
  - sdists toujours ; roues seulement sous `allow_binary` ou `binary`, filtrées par la cible quand elle est donnée
    (`WheelCompatible`, l. 361) ;
  - l'index n'est pas cru, l'empreinte l'est.
- **Téléchargement** : par le client de closure, à plat dans `deps/pip/`, chaque fichier contrôlé contre son sha256. Sous
  mandataire, le type pip a ses règles (`internal/regproxy`) et des liens d'index relatifs résolus sous le préfixe du
  mandataire (`before.go`:492-498).
- **Construction** : `closure env` écrit `PIP_NO_INDEX=1`, `PIP_FIND_LINKS=<sortie>/deps/pip` et
  `PIP_DISABLE_PIP_VERSION_CHECK=1` (`internal/environment/environment.go`:185-188).
- **Crates des sdists** : inchangées par le chapitre cargo (client de closure, `etat-en-vigueur.md`, section cargo).

### Cas pip du banc (`~/.cache/supply-chain-argo-l3/fermetures/reel`)

| Cas | Verrou | Oracle (`nous/fermeture.json`) | Hermeto (`hermeto/deps/pip`) |
|---|---|---|---|
| `pip-sigstore` | `install/requirements.txt` : 26 exigences, 356 `--hash` | 207 fichiers, 0 refus ; `deps/pip` : 26 sdists, 0 roue ; plus `deps/cargo` (crates des sdists) et `deps/git` | 26 sdists |
| `pip-sigstore`, avec roues (`nous-roues`) | idem | `deps/pip` : 356 fichiers, dont 330 roues et 26 sdists | — |
| `pip-certbot` | `tools/requirements.txt` : 214 exigences, 0 `--hash` | 0 fichier, 214 refus | 0 fichier |
| `pip-git` | `requirements.txt` : 1 exigence (git), 0 `--hash` ; `requirements-build.txt` : 1 exigence, 1 `--hash` | 2 fichiers ; `deps/pip` : 1 roue | — |

Pour 26 exigences, la fermeture avec roues compte **356 fichiers**, toutes plateformes du verrou confondues.

**Lecture des 330 noms de roues de `nous-roues`** (étiquettes du nom de fichier, relevé du 10/12) :
- familles de plateformes : manylinux 143, musllinux 57, win 55, macosx 46, `any` 22, iOS 6 (deux étiquettes), emscripten 1 ;
- 51 roues `abi3`, 22 `py3-none-any` ;
- les 26 exigences ont des roues ; une exigence en a jusqu'à 139 ;
- **collision** pour une cible cp313 manylinux x86_64 (filtre écrit pour ce relevé, proche de `WheelCompatible`) : une
  exigence, `cryptography` 50.0.2, a plusieurs roues admises à la fois (`cp311-abi3` en manylinux 2014, 2_28 et 2_34,
  `cp39-abi3` en manylinux 2014…). pip n'en prendrait qu'une.

### pip sur l'hôte (relevé du 10/12)

- `command -v pip` rend une **cale de mise** (`~/.local/share/mise/shims/pip`). `mise which pip` donne
  `~/.local/share/mise/installs/python/3.13.12/bin/pip`, un script `#!/bin/sh` qui relance `python3.13` du même dossier sur
  `pip._internal.cli.main`. Ce pip est en version 26.0.1, sous Python 3.13.12.
- `/usr/bin/python3` : Python 3.14.4, pip 25.1.1 (`/usr/lib/python3/dist-packages/pip`, paquet Debian `python3-pip`).
- Aucun `pip.conf` sur l'hôte (`/etc/pip.conf`, `/etc/xdg/pip`, `~/.config/pip`, `~/.pip` absents) ; aucune variable `PIP_*`
  dans l'environnement de la session.

### Ce que fait `pip download` (lecture du code de pip 26.0.1)

- **Ordre** : `commands/download.py`:132-140. pip **résout** d'abord toutes les exigences, prépare les restantes, puis
  seulement **écrit** les fichiers dans le dossier de sortie (`save_linked_requirement`).
- **Pas de lecture « métadonnées seules » sous empreintes** : `operations/prepare.py`:379-382. Avec `--require-hashes`, la
  voie PEP 658 et la lecture paresseuse des roues sont coupées. La préparation est complète.
- **Préparation d'un sdist** : `operations/prepare.py`:657-663, puis `_get_prepared_distribution` (l. 65-80), puis
  `distributions/sdist.py`:35-71 :
  - lecture de `pyproject.toml` ;
  - sous isolement de construction (par défaut), installation du backend de construction et de ses exigences dans un
    environnement isolé, prises à l'index ;
  - puis `prepare_metadata()`, qui appelle le backend de construction du paquet.

  **Lu, non mesuré** : `pip download` d'un sdist exécute le code du backend de construction déclaré par le paquet, avant même
  d'écrire le fichier. Avec `backend-path`, ce backend peut être du code du paquet lui-même. Ce serait hors de la règle du
  propriétaire (« il ne faut pas faire exécuter de script de fetch »). `--no-deps` ne change rien à ce chemin.
- **Roues** : les métadonnées viennent de la roue elle-même (`.dist-info`) ; aucun backend. **Lu, non mesuré** : `pip download`
  d'une roue n'exécute aucun code du paquet.
- **Un fichier par exigence** : le résolveur retient **un** candidat par exigence, pour **une** cible (l'interpréteur, ou
  `--platform`, `--python-version`, `--implementation`, `--abi`). Le verrou peut porter plusieurs fichiers par exigence
  (356 pour 26 dans `pip-sigstore`). **pip seul ne reproduit pas la fermeture d'aujourd'hui** : le contenu changerait, pas
  seulement la forme.
- **Configuration** (`configuration.py`) :
  - `PIP_CONFIG_FILE` égal à `os.devnull` coupe la lecture de **tous** les fichiers de configuration (l. 258) ;
    la variable est lue même en mode isolé (l. 351) ;
  - `--isolated` coupe les variables `PIP_*` (l. 127-128) et la configuration de l'utilisateur (l. 357), mais pas les fichiers
    global et site (l. 354, 365) ;
  - `require-virtualenv` (fichier ou `PIP_REQUIRE_VIRTUALENV`) fait refuser `download` hors d'un environnement virtuel
    (`cli/base_command.py`:219 ; `download` ne pose pas `ignore_require_venv`). C'est un canari de configuration **à effet**.
- **Programmes lancés par pip lui-même** : à la création de la session, même sous `--no-index`
  (`network/session.py`:352), le User-Agent est construit par `user_agent()` (l. 109) :
  - `distro` peut lancer `lsb_release -a` et `uname -rs` (`_vendor/distro/distro.py`:1164, 1201) ; les deux sont présents
    sous `/usr/bin` ;
  - `rustc --version` est lancé si `rustc` est dans le `PATH` (`network/session.py`:179-183).
- **Étiquettes forcées** : `--platform`, `--python-version`, `--implementation` et `--abi` exigent `--no-deps`, ou
  `--only-binary=:all:` (`cli/cmdoptions.py`, `check_dist_restriction`). Un `--platform` manylinux est élargi aux manylinux
  plus anciens (`utils/compatibility_tags.py`:78 et suivantes).

## 2. Points durs

- **PI-D1, sdists** : si la lecture se confirme, `pip download` ne télécharge pas un sdist sans lancer son backend. Or la
  fermeture par défaut (sans `allow_binary`) n'est faite **que** de sdists (26 sur 26 dans `pip-sigstore`).
- **PI-D2, plusieurs fichiers par exigence** : reproduire « chaque fichier du verrou » demanderait de lancer pip par fichier,
  avec les étiquettes de la roue (`--platform`, `--python-version`, `--implementation`, `--abi`, `--only-binary=:all:`), ou
  par référence directe au fichier. Faisabilité mesurée en phase 1 (PI-10) ; coût sur les 330 roues : **N**.

Issues possibles, à trancher par le propriétaire **après** la phase 1 (aucune n'est recommandée ici) :
- **(a) Partage** : pip télécharge les roues (par fichier, étiquettes forcées). closure garde le téléchargement des sdists,
  issue « maintien » des points durs du cadre général (section 3).
- **(b) Maintien entier** : pip reste téléchargé par closure, mesures à l'appui, comme `generic` (D1). Le chapitre se clôt
  sur une limite nommée.
- **(c) Refus des sdists** : la fermeture par défaut ne passe plus (26 refus dans `pip-sigstore`).
- **Non proposée** : lancer pip sur les sdists dans un bac à sable. Le code du paquet s'exécuterait quand même, ce qui est
  contraire à la règle du propriétaire.

## 3. Phase 1 : mesures sans réseau (prédictions écrites avant le script)

**Dispositif commun** (sauf mention contraire dans le cas) :
- tout se passe sous `unshare -rn` (pas de réseau) ;
- `env -i`, avec `HOME`, `TMPDIR` et le dossier de sortie neufs par cas, sous
  `~/.cache/supply-chain-argo-l3/remplacant-go/pip/` ;
- `PATH` réduit au dossier de l'interpréteur, puis `/usr/bin:/bin` ;
- `PIP_CONFIG_FILE=/dev/null` ;
- la commande lancée est `<python3.13 de mise> -I -B -m pip --isolated download --no-deps --require-hashes --no-index
  --find-links <index local> --no-cache-dir -d <sortie> -r <verrou>` (`-B` : pas de `.pyc` écrit dans le dossier de mise,
  qui est inscriptible) ;
- `strace -f -e trace=execve` relève les programmes lancés ;
- `find -newermt` relève, après chaque cas, ce qui est écrit sous son `HOME` et sous
  `~/.local/share/mise/installs/python/3.13.12`.

**Paquets canaris**, écrits par un générateur du banc :
- **sdist à backend interne** : `backend-path = ["."]`, aucune exigence de construction. Son module écrit un fichier canari
  dès l'import.
- **sdist setuptools** : `requires = ["setuptools"]`, et un `setup.py` qui écrit un canari. setuptools est absent de l'index
  local.
- **roue canari** : un module qui écrit un canari à l'import, et un `.pth`.
- **trois roues d'une même exigence**, chacune hachée dans le verrou : cp313 manylinux x86_64, cp313 manylinux aarch64 et
  `py3-none-any`.
- **deux roues `abi3` d'une même exigence**, même plateforme (manylinux 2014 x86_64), `cp39-abi3` et `cp311-abi3`, comme
  `cryptography` dans `pip-sigstore`.

| Id | Cas | Prédiction |
|---|---|---|
| PI-1 | sdist à backend interne, isolement par défaut | canari **écrit** (backend importé) ; code 0 ; sdist écrit dans la sortie ; `execve` : python lancé plus d'une fois (sous-processus du backend) |
| PI-2 | idem, `--no-build-isolation` | canari **écrit** ; code 0 |
| PI-3 | sdist setuptools, setuptools absent de l'index | code ≠ 0 ; canari **absent** ; sortie vide (échec à l'installation du backend, avant `setup.py`). **Pas une voie sûre** : un vrai index servirait setuptools, et `setup.py` serait lancé |
| PI-4 | roue canari, `--only-binary=:all:` | code 0 ; roue écrite ; canari **absent** ; `execve` : python3.13, plus au plus `lsb_release` et `uname` (User-Agent) ; aucun autre programme |
| PI-4b | sdist à backend interne, `--only-binary=:all:` | code ≠ 0 (aucun fichier admis) ; canari **absent** ; sortie vide |
| PI-5 | trois roues d'une exigence, sans cible | **un seul** fichier écrit, la roue cp313 x86_64 |
| PI-6 | idem, `--only-binary=:all: --platform manylinux_2_17_aarch64 --python-version 3.13 --implementation cp --abi cp313` | un seul fichier écrit, la roue aarch64 |
| PI-7a | témoin : roue canari ; `HOME/.config/pip/pip.conf` avec `require-virtualenv = true` ; **sans** `--isolated` ni `PIP_CONFIG_FILE` | code ≠ 0 (refus hors environnement virtuel) ; sortie vide |
| PI-7b | même fichier, `--isolated` seul | code 0 (configuration de l'utilisateur coupée) |
| PI-7c | même fichier, `PIP_CONFIG_FILE=/dev/null` seul | code 0 (fichiers coupés) |
| PI-7d | témoin : `PIP_REQUIRE_VIRTUALENV=1`, sans `--isolated` | code ≠ 0 |
| PI-7e | `PIP_REQUIRE_VIRTUALENV=1`, avec `--isolated` | code 0 (variables coupées) |
| PI-7f | dispositif complet, avec le fichier et la variable | code 0 |
| PI-8 | après chaque cas | 0 fichier sous chaque `HOME` (hors le `pip.conf` posé par PI-7) ; 0 fichier sous le dossier de Python de mise |
| PI-9 | PI-4 et PI-5 avec le pip 25.1.1 de `/usr/bin/python3` (3.14.4, même dispositif) | PI-4 : comme pip 26.0.1. PI-5 : un seul fichier, la roue **`py3-none-any`** (cp313 n'est pas compatible avec Python 3.14) |
| PI-10a | deux roues `abi3`, `--only-binary=:all:`, étiquettes de la roue cp39 (`--python-version 3.9 --implementation cp --abi abi3 --platform manylinux2014_x86_64`) | un seul fichier écrit, la roue `cp39-abi3` |
| PI-10b | idem, étiquettes de la roue cp311 (`--python-version 3.11`) | un seul fichier écrit, la roue `cp311-abi3` (préférée à cp39 pour 3.11) |
| PI-10c | référence directe à la roue `cp39-abi3` (`nom @ file://…` avec `--hash`), étiquettes de PI-10b | un seul fichier écrit, la roue `cp39-abi3` |

**Lecture des issues, écrite avant** :
- si PI-1 ou PI-2 écrivent le canari, PI-D1 est **mesuré** : un sdist ne peut pas passer par `pip download` sans exécution.
  L'issue (a) ou (b) devient la question ;
- si PI-1 et PI-2 n'écrivent pas le canari, la lecture du code est fausse, et le chapitre est recadré avant toute question ;
- si PI-5 écrit plus d'un fichier, PI-D2 est à relire ;
- si PI-10a, PI-10b et PI-10c tiennent, une roue précise peut être demandée à pip ; le coût sur 330 roues reste à mesurer
  avant toute recommandation de (a).

Rien n'est codé dans closure avant la décision du propriétaire sur ces issues.

## 4. Phase 2 : coût et exactitude sur les 330 roues réelles, sans réseau (prédictions écrites avant le script)

Écrites après la phase 1 ([verdicts-pip-binaire.md](verdicts-pip-binaire.md)), avant le script de la phase 2.

**Dispositif** : celui de la phase 1, avec deux différences :
- l'index local est une copie, en lecture seule, des 356 fichiers de `pip-sigstore/nous-roues/deps/pip` ;
- `PATH` est réduit au seul dossier de l'interpréteur (sans `/usr/bin:/bin`).

Une invocation de `pip download --only-binary=:all:` est lancée par roue. Les étiquettes forcées sont lues dans le nom du
fichier :
- `--implementation` et `--python-version`, depuis l'étiquette d'interpréteur (`cp313` donne `cp` et `3.13`, `pp311` donne
  `pp` et `3.11`, `graalpy311` donne `graalpy` et `3.11`) ; `py3` et `py2.py3` donnent `cp` et `3.13` ;
- `--abi`, depuis l'étiquette d'ABI ;
- un `--platform` par étiquette de plateforme.

Le verrou est l'exigence réelle de `install/requirements.txt` : nom, version, marqueur, et **toutes** ses empreintes. Les
seuls marqueurs du verrou (`cffi`, `pycparser`) portent sur PyPy, et sont vrais sur l'hôte.

Lecture préalable : `distro` rend un résultat vide quand `lsb_release` ou `uname` sont introuvables (`except OSError`,
`_vendor/distro/distro.py`:1167, 1203).

| Id | Cas | Prédiction |
|---|---|---|
| PI-11a | une invocation par roue, exigence réelle, étiquettes forcées | **330 sur 330** : chaque invocation écrit un seul fichier, la roue visée (même nom, sha256 égal à la copie). Si un échec survient, il porte sur une étiquette d'interpréteur autre que `cp` et `py` (pp : 18 roues, graalpy : 7) |
| PI-11b | idem, par référence directe (`nom @ file://<copie>/<roue>`, la seule empreinte de la roue) | **330 sur 330**, même critère |
| PI-11c | durée | de 0,8 à 2 s par invocation ; au plus 11 min par variante |
| PI-11d | programmes lancés | python3.13 seul : `lsb_release` et `uname` introuvables dans le `PATH` réduit, sans effet sur le code de sortie |
| PI-11e | écritures | 0 fichier sous chaque `HOME` ; 0 sous le dossier de Python de mise |

**Lecture des issues, écrite avant** :
- si PI-11a ou PI-11b tiennent, l'issue (a) devient faisable sur le corpus, à son coût mesuré (PI-11c) ;
- les sdists restent hors de pip dans tous les cas (PI-D1).

### Complément PI-11f (écrit après PI-11a et PI-11b, avant sa mesure)

Les 13 échecs de PI-11a et PI-11b sont les roues `cryptography-50.0.2-cp39-abi3-*` : `--python-version 3.9` vaut 3.9.0 pour
pip, que le `Requires-Python` de cryptography (`!=3.9.0,!=3.9.1,>=3.9`) exclut. La version forcée vient du banc, pas de pip.

| Id | Cas | Prédiction |
|---|---|---|
| PI-11f | les 13 roues `cp39-abi3`, variantes a et b, `--python-version 3.9.2` (même dispositif) | 13 sur 13 justes dans chaque variante ; python3.13 seul lancé ; 0 écriture |

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-10T21:48:48Z)

- **Issue : « (a) Partage (Reco.) »**. Le vrai pip télécharge les roues ; closure garde le téléchargement des sdists, que
  `pip download` exécuterait (PI-1, PI-2).
  - Sans `allow_binary` ni `binary`, la fermeture n'a que des sdists, et pip n'est pas lancé.
  - **Restent N**, à prédire en phase 3 avant toute mesure :
    - le surcoût sur un vrai index (PyPI, puis mandataire) ; la variante « exigence et étiquettes » relit l'index à chaque
      invocation ;
    - le choix entre étiquettes forcées et référence directe ;
    - `--ignore-requires-python`, plutôt qu'une version de correctif calculée (cf. PI-11f) ;
    - ce que pip interroge sur le réseau dès qu'un index est actif (vérification de version de pip) ;
    - keyring, `.netrc` et écho des identifiants sous mandataire (pendant de CR-1) ;
    - les verrous `pip-git` et `requirements-build.txt` ;
    - l'image de prefetch, qui doit porter Python et pip (Q7).
- **Fichiers `.pyc` de PI-3 : « Effacer (Reco.) »**. Fait à la suite, depuis la liste relevée (`phase1-1/PI-3/mise-ecrits.txt`) :
  - 318 `.pyc` effacés ;
  - 47 dossiers `__pycache__` devenus vides retirés ;
  - les 49 autres entrées de la liste sont des dossiers qui existaient déjà (date changée seulement), laissés.

## 5. Phase 3 : index, mandataire et identifiants (prédictions écrites avant les scripts ; relevé `date -u` : 2026-12-10T21:56:47Z)

Plan relu par le conseiller avant écriture. Aucun code de closure n'est écrit avant la fin de cette phase.

### Lectures préalables (code de pip 26.0.1, non mesurées)

- **`--only-binary` ne filtre que l'index** : `format_control` n'est lu que par le chercheur de l'index
  (`index/package_finder.py`, `cli/req_command.py`:436, `req/req_file.py`:444) et par `build_env.py`. Une référence directe
  (`nom @ URL`) n'y passe pas. Un sdist en référence directe serait donc préparé, donc exécuté, même sous
  `--only-binary=:all:`.
- **Variables coupées, options requises** : `--isolated` coupe les `PIP_*` (PI-7e). La vérification de version, l'invite et
  keyring se règlent donc en options :
  - `--disable-pip-version-check`. La vérification est sautée d'elle-même sous `--no-index` (`cli/index_command.py`:181) et
    pour un Python « externally managed » (`self_outdated_check.py`, `check_externally_managed`). Le Python de Debian l'est
    (`/usr/lib/python3.14/EXTERNALLY-MANAGED`), celui de mise non. Sinon, elle demande `pip` à l'index configuré ;
  - `--no-input`, qui coupe l'invite ;
  - `--keyring-provider disabled`.
- **keyring** (`network/auth.py`:166-227, 482-507) :
  - `auto` essaie d'importer `keyring` (absent du Python de mise), puis cherche un exécutable `keyring` dans le `PATH` ;
  - **`/usr/bin/keyring` existe sur l'hôte** ;
  - keyring n'est consulté qu'après un 401, et seulement si l'invite est permise (`use_keyring`, l. 262) et qu'un nom
    d'utilisateur est connu (`get_auth_info`, l. 120-127) ;
  - le banc ne lancera jamais le keyring de l'hôte : le témoin utilise un exécutable canari.
- **Identifiants** (`_get_new_credentials`, l. 339-390) : dans l'ordre, ceux de l'URL, ceux de l'URL d'index, puis le fichier
  netrc (`get_netrc_auth` de requests, appelé par pip lui-même, donc **non coupé par `--isolated`**). Ce fichier est donné par
  `NETRC`, ou à défaut `~/.netrc`.
- **Fichier de configuration** : `PIP_CONFIG_FILE=<fichier>` est lu même sous `--isolated`, mais rouvre alors les fichiers
  global et site (`configuration.py`:354, 365). Seul `/dev/null` les coupe tous. Ce n'est donc pas une voie pour les
  identifiants.
- **Options venues du verrou** : un fichier `-r` peut porter `--index-url`, `--extra-index-url`, `--find-links`, `-c` ou
  `-r`. closure écrira son propre verrou par invocation et ne passera jamais le fichier de l'utilisateur à pip (comme le banc
  de la phase 2).
- **TLS** : requests garde `trust_env` (seul `--proxy` le coupe, `cli/index_command.py`:132). `env -i` ne laisse aucune
  variable de mandataire. La prise de `SSL_CERT_FILE` comme seules racines est à mesurer (pendant du chapitre pnpm).
- **Mandataire de banc** : les captures pypi du vrai Nexus ont les 26 index (JSON, liens relatifs `../../packages/…`, roues
  comprises : 2044 roues sur 2124 fichiers pour `cffi`) et les 26 sdists, **aucune roue**.

### Dispositif commun

- Python 3.13.12 de mise, pip 26.0.1 ; `env -i`, `HOME` et `TMPDIR` neufs par cas, `PIP_CONFIG_FILE=/dev/null` ;
  `PATH` réduit au dossier de l'interpréteur ; stdin sur `/dev/null` ; `strace -f -e trace=execve`.
- Commande : `-I -B -m pip --isolated download --no-deps --require-hashes --only-binary=:all: --no-cache-dir
  --disable-pip-version-check --no-input --keyring-provider disabled --retries 0 --timeout 30 -d <sortie> -r <verrou>`, sauf
  dans les témoins, qui retirent chacun une seule option.
- Le verrou est écrit par le banc : une exigence par invocation, jamais le fichier de l'utilisateur.
- **Variante a** : exigence réelle et étiquettes forcées (`--index-url …`). **Variante b** : référence directe à l'URL du
  fichier, la seule empreinte de la roue, `--no-index`.
- `--ignore-requires-python` dans les cas du corpus (l'issue de PI-13 dira si closure le garde).

### Phase 3a, hors ligne (`unshare -rn`) : `banc/pip_binaire3.py`

**Copie du mandataire** :
- les captures pypi du vrai Nexus, contrôlées par leurs lignes de `banc/nexus-captures.sha256` (104 lignes) ;
- plus les 330 roues de `nous-roues/deps/pip`, posées aux chemins que donnent les index capturés, chaque empreinte égale à
  celle de l'index ;
- servie par `mandataire_banc.py` en mode « copie », TLS de `ac_banc.sh`, `--exige-auth` aux canaris justes
  (`canari-login-7f3a`, `canari-mdp-91bd`) ;
- identifiants donnés à pip par un fichier netrc 0600 hors du `HOME` (`NETRC=…`), `SSL_CERT_FILE` sur l'autorité du banc ;
- c'est une copie **construite**, pas une capture : elle ne dit rien de la forme des réponses du vrai Nexus pour les roues
  (recapture après le code, comme pour cargo).

| Id | Cas | Prédiction |
|---|---|---|
| PI-12 | sdist `canari-backend` en référence directe (`file://`), `--only-binary=:all:` | canari **écrit** ; code 0 ; sdist écrit. closure devra donc ne donner à pip que des `.whl`, avec un témoin |
| PI-13a | roue canari `py3-none-any`, `Requires-Python: <3.13`, index local, `--python-version 3.13` | code ≠ 0, « requires a different Python » ; sortie vide |
| PI-13b | idem, `--ignore-requires-python` | code 0, roue écrite |
| PI-13c | idem, `--python-version 3.12`, sans l'option | code 0, roue écrite |
| PI-14a | variante a, 330 roues, mandataire | **330 sur 330** justes (cryptography cp39 compris, par `--ignore-requires-python`). Journal : une demande d'index et une de fichier par invocation (330 + 330), toutes « juste » ; 0 « sans », 0 « fausse », 0 autre chemin |
| PI-14b | variante b, 330 roues, URL du mandataire | **330 sur 330** justes. Journal : 330 demandes de fichier, 0 d'index, toutes « juste » (netrc lu par hôte) |
| PI-14c | durées | médiane ≤ 1,0 s (a) et ≤ 0,6 s (b) ; au plus 6 min par variante |
| PI-14d | programmes et écritures | python3.13 seul ; 0 fichier sous les `HOME` ; 0 entrée modifiée sous le dossier de Python de mise |
| PI-15a | témoin : variante a, une roue, **sans** `--disable-pip-version-check` | code 0, roue écrite ; **une demande de plus**, `/repository/pypi-proxy/simple/pip/`, 404 |
| PI-15b | variante b, une roue, sans l'option | aucune demande de plus (`--no-index`) |
| PI-16a | témoin keyring : exécutable `keyring` canari dans un dossier ajouté au `PATH` ; variante a, une roue, URL d'index avec le seul nom (`https://canari-login-7f3a@…`), sans netrc, **sans** `--no-input` ni `--keyring-provider` | canari keyring **écrit** (après le 401) ; code ≠ 0 (401) ; pas d'invite lue |
| PI-16b | idem, avec `--no-input` | canari absent ; code ≠ 0 |
| PI-16c | idem, avec `--keyring-provider disabled`, sans `--no-input` | canari absent ; code ≠ 0 |
| PI-17a | écho (pendant de CR-1) : variante a, une roue, `-v`, netrc au mot de passe **faux** | code ≠ 0 ; journal « fausse » ; 0 occurrence dans la sortie de pip : `Basic `, login, mot de passe juste, mot de passe faux, base64 justes et faux, et leurs 4 premiers caractères |
| PI-17b | idem, identifiants faux dans l'URL d'index, écrite dans le verrou (0600) | code ≠ 0 ; mot de passe faux : 0 occurrence ; **login : au moins 1** (« Looking in indexes » masque le seul mot de passe) |
| PI-17c | variante b, `-v`, netrc faux | comme PI-17a |
| PI-18a | TLS : variante b, une roue, **sans** `SSL_CERT_FILE` | code ≠ 0, erreur de certificat ; 0 demande au journal |
| PI-18b | idem, `--cert <autorité du banc>` au lieu de `SSL_CERT_FILE` | code 0 (N, faible) |
| PI-19 | pip 25.1.1 de Debian (Python 3.14.4), variante b, la plus petite roue de chaque exigence (26), `PATH` réduit à un dossier neuf qui ne contient qu'un lien `python3` | 26 sur 26 justes ; python3.14 seul lancé (ni `lsb_release` ni `uname`, ni `keyring`) |

### Phase 3b, réseau ouvert, PyPI, échantillon : `banc/pip_binaire3b.py`

Pour ne pas tirer quatre fois les 626 Mo des roues, PyPI n'est mesuré que sur 26 roues : la plus petite de chaque exigence.
Les URL de la variante b viennent de `nous-roues/fermeture.json` (330 URL `files.pythonhosted.org`). Pas de `NETRC` ni de
`SSL_CERT_FILE`, sauf en PI-20d.

| Id | Cas | Prédiction |
|---|---|---|
| PI-20a | variante a, `--index-url https://pypi.org/simple/` | 26 sur 26, empreintes égales à `nous-roues` |
| PI-20b | variante b, URL `files.pythonhosted.org`, `--no-index` | 26 sur 26 |
| PI-20c | noms demandés au DNS (`pnpm_dns.py` sur une trace `sendto`/`sendmmsg`) | a : `pypi.org` et `files.pythonhosted.org` ; b : `files.pythonhosted.org` seul |
| PI-20d | variante b, une roue, `SSL_CERT_FILE` sur la seule autorité du banc | code ≠ 0, erreur de certificat (comme pnpm, PT16 ; N) |
| PI-20e | durées | b plus rapide que a par invocation (N sur l'écart) |
| PI-20f | programmes et écritures | python3.13 seul ; 0 fichier sous les `HOME` ; 0 sous le dossier de Python de mise |

### Hors mesure de pip (routage dans closure, prédit pour la conception)

- **`pip-git`** : l'exigence git ne va jamais à pip (comme un sdist, PI-D1). Elle reste au client git de closure. La roue
  `flit_core` de `requirements-build.txt` va à pip sous l'issue (a), si la demande admet les roues (N : à lire dans la demande
  du cas à la conception).
- **Image de prefetch (Q7)** : elle devra porter un Python et son pip. N, à la conception.
- **Choix entre a et b** : il revient à décider qui lit l'index, pip (a) ou closure (b, comme aujourd'hui). C'est au
  propriétaire, coûts mesurés à l'appui, sans recommandation avant les mesures.

### Phase 3a, passage 1 (2026-12-10T21:59:58Z, arrêté à la main ; arrêt relevé à 22:00:53Z ; `banc/pip_binaire3.py` sur `75e9fb5f`, journal `resultats/pip-binaire-3.txt`, tronqué par l'arrêt)

- Copie construite conforme : 104 fichiers de captures égaux aux sommes ; 330 roues posées, empreintes égales aux index capturés.
- PI-12 et PI-13a à PI-13c ont tourné sans mandataire (résultats repris au passage 2).
- **Tous les cas par le mandataire ont échoué avant toute demande** (code 2, 0 ligne au journal du mandataire), PI-19 compris
  (pip 25.1.1) : `ValueError: check_hostname requires server_hostname`, levée dans `pip/_vendor/truststore/_api.py`
  (`wrap_socket`). pip utilise truststore par défaut ; urllib3 ne passe pas de nom de serveur pour une adresse IP, et le
  contexte de truststore exige la vérification du nom. Le mandataire du banc était adressé par `https://127.0.0.1:18443`.
- **Défaut du banc, pas une prédiction** : un vrai mandataire est adressé par un nom. Le constat reste à nommer à la conception
  (closure devra refuser, ou signaler, un mandataire pip donné par une adresse IP ; N sur le comportement de Hermeto).
- Arrêté à la main avant les 660 invocations de PI-14, vouées au même échec.

**Correction pour le passage 2** (prédictions inchangées) : le mandataire est adressé par `localhost` (`/etc/hosts` :
`127.0.0.1 localhost`) ; son certificat est refait par la même autorité du banc, avec `DNS:localhost` en plus de
`IP:127.0.0.1` ; le netrc porte `machine localhost`. `ac_banc.sh` n'est pas modifié (il sert à d'autres bancs).

## Phase 3c : ce qui départage a et b, et durées (prédictions écrites avant le script ; relevé `date -u` : 2026-12-10T22:15:34Z)

Après la relecture des phases 3a et 3b par le conseiller : la question a/b n'est pas posée avant cette phase.

### Lectures et relevés faits avant (non prédits)

- **Cause du refus des adresses IP, lue** : urllib3 (`pip/_vendor/urllib3/util/ssl_.py`:436-462, 500-504) n'envoie pas de nom de
  serveur pour une adresse IP (RFC 3546) et appelle `wrap_socket(sock)` sans `server_hostname` ; le contexte de truststore
  exige la vérification du nom, d'où `check_hostname requires server_hostname`.
- **`--cert` ne retire pas truststore** (`cli/index_command.py`:100-115) : le contexte de truststore est passé à la session, et
  `--cert` devient `session.verify`. L'autorité s'ajoute donc aux racines du système (lu, non mesuré).
- **Second lien des roues de `nous-roues`** (relevé par `find -samefile`) : `pip-sigstore/altere/deps/pip`, antérieur à ce
  chapitre (contenu daté du 26/11). Le `chmod -R u+w` de l'effacement des dossiers de la phase 3 est passé par les liens
  physiques jusqu'à ces inodes : modes inchangés (664 avant, 664 après), contenus inchangés (aucun `mtime` après 21:59Z), mais
  `ctime` changé (22:12:42Z). Les bancs suivants **copient** au lieu de lier ce qu'ils effacent ainsi.
- **Durées** : toutes les durées de la phase 3 tombent sur un pas de 0,05 s. `subprocess.run(…, timeout=…)` attend par
  sondages, d'un pas d'au plus 0,05 s (lu dans `subprocess.py`, `_wait`). PI-13 dure 0,62 s sans réseau, contre 0,30 s en
  phase 2 : cause N, mesurée ci-dessous.

### Dispositif

Celui de la phase 3a (`banc/pip_binaire3c.py`, copie construite par **copie** des roues, mandataire par `localhost`,
`--exige-auth`, netrc). Roue des témoins : `rfc8785-0.1.4-py3-none-any.whl`.

| Id | Cas | Prédiction |
|---|---|---|
| PI-21a | `--altere` sur la roue, variante a | code ≠ 0, « THESE PACKAGES DO NOT MATCH THE HASHES » ; sortie vide |
| PI-21b | idem, variante b | idem |
| PI-22 | `--index-hors` (liens de l'index sortis du préfixe, vers `/repository/hors/packages/…`), variante a | pip suit le lien : une demande `/repository/hors/packages/…`, avec les identifiants (« juste », netrc lu par hôte) ; 404 ; code ≠ 0. Aucune porte de préfixe dans pip |
| PI-23a | `--redirige` sur la roue (302 vers `/hors-prefixe/…`, qui sert la vraie copie), variante b | pip suit : 302 puis 200 `/hors-prefixe/…`, les deux « juste » ; code 0, roue juste |
| PI-23b | idem, variante a | idem |
| PI-24 | `--redirige-vers https://localhost:18444` sur la roue, variante b ; second mandataire sur le port 18444, même copie, même `--exige-auth` | pip suit vers l'autre port : 302 sur 18443, puis 200 sur 18444 **« juste »** (requests retire l'en-tête au changement de port, puis remet celui du netrc, qui ne connaît pas les ports) ; code 0 |
| PI-25 | variante a, exigence `rfc8785==0.1.4 ; sys_platform == "win32"` (faux sur l'hôte), étiquettes de la roue | code 0 ; sortie vide ; « Ignoring rfc8785 » ; 0 demande (les marqueurs suivent l'interpréteur, pas les étiquettes forcées) |
| PI-26a | variante b par `https://127.0.0.1:18443`, `--cert <autorité du banc>`, sans `SSL_CERT_FILE` | code 2, même `ValueError` qu'au passage 1 ; 0 demande |
| PI-26b | idem, avec `--use-deprecated=legacy-certs` | code 0, roue juste (N, faible) |
| PI-26c | réseau ouvert : PyPI, variante b, une roue, `--cert <autorité du banc>` seul | code 0 (l'autorité s'ajoute aux racines) |
| PI-27 | durées, roue canari `canari-rp` (index local, `--ignore-requires-python`), 10 lancements par réglage, médiane ; réglages : (1) commande de la phase 2, sans `timeout` du harnais ; (2) = (1) avec `timeout` ; (3) = (1) plus les options ajoutées en phase 3 ; puis (1) avec chacune de ces options seule | (2) − (1) ≤ 0,05 s. L'écart de 0,30 s se retrouve entre (1) et (3) ; une seule option en porte l'essentiel (N sur laquelle). Si (1) dure déjà 0,6 s, la cause est hors des options (harnais, espace de noms), N |

## Bilan de la phase 3, avant la question a/b (relu par le conseiller ; relevé `date -u` : 2026-12-10T22:20:48Z)

### Correction de « Choix entre a et b » (section 5)

closure lit l'index **dans les deux variantes** : le verrou ne porte que des empreintes, et c'est l'index qui dit quel fichier
porte chacune (`pypiFiles`, `internal/closure/before.go`:461-462, relu). Pour lancer pip par roue, avec ses étiquettes, closure
doit déjà connaître ce fichier. La variante a ajoute donc une **seconde** lecture de l'index, par pip, à chaque roue ; la
variante b ne fait faire à pip que le téléchargement et le contrôle de l'empreinte.

### Faits mesurés qui départagent

| | a (exigence et étiquettes) | b (référence directe) |
|---|---|---|
| Demandes sous mandataire (330 roues) | 660 (index et fichier) | 330 (fichier) |
| Durée sous mandataire, même passage | médiane 0,82 s, 329 s | médiane 0,67 s, 223 s |
| Liens de l'index hors du préfixe | suivis, identifiants compris (PI-22) | lus par closure, portes en place |
| Marqueur faux sur l'hôte | code 0 sans fichier (PI-25) : closure doit détecter la sortie vide | ligne écrite par closure, sans marqueur |
| Raison d'un 401 | illisible (« from versions: none », PI-17a) | « HTTP error 401 » (PI-17c) |
| Porte propre | — | « `.whl` seulement » obligatoire (PI-12) |

**Coût, changé depuis la décision « (a) Partage »** : elle a été prise sur « environ 100 s pour 330 roues » (phase 2). Sous
mandataire, la mesure donne 223 s (b) et 329 s (a), et la même commande que la phase 2 dure désormais 0,68 s au lieu de 0,30 s,
sans cause établie (PI-27).

### Défauts nommés, sans question (précédents relus)

- **Redirections suivies par pip** (PI-23, PI-24), dans les deux variantes : comme go (« go suit les redirections du `GOPROXY`,
  même hors du préfixe d'un mandataire », validé, `etat-en-vigueur.md`), pnpm (X5 `redirige` : recul accepté) et npm (ID3 :
  identifiants vers un autre port du même hôte, écart nommé). Vers un **autre hôte** : non mesuré.
- **TLS** : `SSL_CERT_FILE` et `--cert` s'ajoutent aux racines du système, comme Hermeto (PB-T1) ; à l'inverse de pnpm.
- **Adresse IP** : un mandataire pip adressé par une adresse IP est refusé par truststore ; limite nommée,
  `--use-deprecated=legacy-certs` non retenu.
- **Choix du pip** (`CLOSURE_PIP`, sinon le `PATH`, comme pnpm) et `--ignore-requires-python` : défauts de la conception.

## Décision du propriétaire sur la variante (relevé `date -u` juste après la réponse : 2026-12-10T22:23:12Z)

- **« b : URL directe (Reco.) »** : closure lit l'index comme aujourd'hui (portes de préfixe comprises), puis donne au vrai pip,
  pour chaque roue, l'URL exacte du fichier et son empreinte (`nom @ URL --hash=sha256:…`, `--no-index`). pip télécharge et
  contrôle l'empreinte.
- Porte obligatoire : closure ne donne à pip que des `.whl` (PI-12), avec un témoin.
- Défauts nommés : voir « Bilan de la phase 3 ».
- Suite : conception du code et prédictions des témoins et du rejeu, à sec, avant tout code.

## Conception du code sous « b : URL directe », et prédictions (relevé `date -u` : 2026-12-10T22:38:09Z), avant tout code

Relue par le conseiller avant écriture (porte sur l'URL, garde des identifiants, bancs, interpréteur, version, netrc).

### Lectures faites pour la conception (non prédites)

- **Étiquettes forcées, aussi en variante b** : pip contrôle une roue en référence directe contre les étiquettes de la cible
  (`resolution/resolvelib/factory.py`:132-140, « is not a supported wheel on this platform »). Le banc de la phase 3 les passait
  (`vb()` de `banc/pip_binaire3.py`). Le texte de la décision ne les citait pas.
- **Nom du fichier écrit** : pip copie la roue dans le dossier `-d` sous `link.filename`, tiré de l'URL
  (`operations/prepare.py`:686-688). L'en-tête `Content-Disposition` ne nomme que le fichier temporaire, réduit à son dernier
  segment (`network/download.py`:98-138).
- **netrc** :
  - requests cherche l'hôte par `urlparse(url).hostname`, sans port, en minuscules (`_vendor/requests/utils.py`:231-235,
    même ligne dans le pip 25.1.1 de Debian) ;
  - un fichier illisible ou mal formé est ignoré en silence, et la demande part sans identifiants (l. 240-244) ;
  - le module `netrc` de Python 3.13.12 (identique à celui de 3.14 de Debian) coupe sur les blancs et lit `"…"` et `\` ; une
    valeur suivant `login` ou `password` n'est jamais prise pour un commentaire, même si elle commence par `#` ;
  - le contrôle des droits ne vaut que pour `~/.netrc`, pas pour un fichier donné par `NETRC`.
- **Cache** : sous `--cache`, closure peut lire l'index sans aucune demande au mandataire (`network/cache.go`). Avoir lu l'index
  ne prouve donc pas que les identifiants sont justes.
- **Rejeu** :
  - `pip-git` est le seul cas du rejeu qui demande des roues (`diff_fermetures.py`:82-84, `--wheels`) ;
  - il tourne réseau ouvert, puisque la dépendance git est clonée depuis github.com ;
  - les autres cas pip (`pip-sigstore`, `pip-certbot`, mandataires, Konflux) n'ont que des sdists : pip n'y est pas lancé ;
  - `python3` du `PATH` du rejeu est la cale de mise (`~/.local/share/mise/shims/python3`).

### Correction du bilan

« `CLOSURE_PIP` » (bilan de la phase 3) est remplacé par **`CLOSURE_PYTHON`**. Seul `<python> -I -B -m pip` a été mesuré,
jamais le script `pip`.

### Code

1. **`internal/closure/pip.go`** (nouveau), sur le modèle de `cargo.go` et `pnpm.go`.
   - **`FindPython`** :
     - prend `CLOSURE_PYTHON` (chemin absolu, sinon refus), à défaut `python3` dans le `PATH` ;
     - refuse un chemin dont la cible résolue ne se nomme pas `python3` ou `python3.<n>` (la cale de mise mène à `mise`) ;
     - pose un lien `python3`, vers la cible résolue, dans un dossier neuf (forme de PI-19) ;
     - sonde `python3 -I -B -m pip --version` dans un dossier vide, dans l'environnement du téléchargement ;
     - n'admet que **pip 26** (mesuré partout ; 25.1.1 seulement en PI-19, nommé) ; un pip absent ou d'une autre version donne
       un refus de toutes les roues, avec la raison ;
     - journalise la ligne de la sonde, qui donne le chemin de pip ;
     - cherche une fois par lancement, à la première roue.
   - **Quelles entrées vont à pip** : une entrée `pypi` dont le **dernier segment du chemin de l'URL**, analysé et décodé, finit
     par `.whl`.
     - Cela vaut pour les liens de l'index (registre), les URL `files.pythonhosted.org` et les entrées `url`.
     - La porte juge l'URL donnée à pip, pas le champ `filename` de l'index : un index peut annoncer `x.whl` avec l'URL et le
       sha256 d'un sdist (PI-12).
     - Toute autre entrée reste au client de closure, sans changement : sdists, crates des sdists, git.
     - Sans `allow_binary` ni `binary`, aucune roue n'est retenue (`retain`, inchangé) et pip n'est pas lancé.
   - **Portes avant pip**, chacune un refus de la roue, sans lancer pip :
     - l'URL passe le contrôle du client de closure (`f.Net.Check` : liste revue, ou lien admis sous le préfixe du mandataire) ;
     - ni requête, ni fragment, ni identifiants, ni blanc, ni caractère de contrôle dans l'URL : la ligne du verrou est écrite
       à partir d'une donnée de l'index ;
     - **hôte donné par une adresse IP** : refus de la roue (truststore, phase 3a passage 1, PI-26a). La validation du
       mandataire ne change pas : les sdists sous un mandataire en `127.0.0.1` passent comme avant ;
     - **nom de roue illisible**, qui ne donne pas les étiquettes : refus ; aucune valeur devinée.
   - **Étiquettes** : celles de la phase 2, tirées du même segment (`--implementation`, `--python-version`, `--abi`, un
     `--platform` par étiquette de plateforme), avec `--ignore-requires-python` au lieu d'une version de correctif calculée
     (PI-13b, PI-11f).
   - **Lancement**, une invocation par roue :
     - commande : `python3 -I -B -m pip --isolated download --no-deps --require-hashes --only-binary=:all: --no-index
       --no-cache-dir --disable-pip-version-check --no-input --keyring-provider disabled --retries 1 --timeout 60
       --ignore-requires-python <étiquettes> -d <dossier neuf> -r <verrou>` ;
     - le verrou, écrit par closure (0600), tient une seule ligne : `<nom> @ <URL> --hash=sha256:<hex>` ;
     - `--retries 1` donne une borne connue, comme pnpm (0 mesuré ; 1 : N sur la durée) ;
     - environnement entier : `PATH` réduit au dossier du lien `python3`, `HOME` et `TMPDIR` neufs, `PIP_CONFIG_FILE=/dev/null`,
       `SSL_CERT_FILE` de l'appelant s'il est posé, et `NETRC` sous mandataire à identifiants ; rien d'autre (ni `PIP_*`, ni
       `HTTPS_PROXY`) ;
     - stdin sur `/dev/null` ; dossier courant neuf ; borne de 1800 s par invocation ;
     - jusqu'à 8 roues en même temps, comme le client de closure, sauf sous identifiants (garde ci-dessous).
   - **Identifiants** (mandataire pip à identifiants) :
     - fichier netrc 0600 dans le dossier temporaire du lancement, une ligne : `machine <hôte> login "<v>" password "<v>"` ;
     - `\` et `"` sont échappés par `\` ;
     - un retour à la ligne ou un caractère de contrôle dans une valeur donne un refus, qui ne montre jamais la valeur ;
     - le port n'entre pas dans le netrc (requests ne le lit pas) : écart nommé, PI-24 ;
     - aucun identifiant n'est écrit dans le verrou ni au journal.
   - **Garde des identifiants**, qui ne dépend pas du texte de pip :
     - sous identifiants, la **première roue passe seule** ;
     - **tout échec** d'une invocation de pip sous identifiants arrête les lancements suivants sous identifiants ;
     - les roues restantes sont refusées : « pip: not run with the proxy credentials, after the failure of <roue> » ;
     - borne : 1 demande à identifiants faux si la première roue échoue, au plus 8 en vol sinon (comme le client, `denied`).
   - **Après pip** :
     - le dossier `-d` doit contenir exactement un fichier, du nom attendu (dernier segment de l'URL), sinon refus ;
     - closure recalcule son sha256 et le compare au verrou ;
     - closure l'écrit lui-même sous `deps/pip/<nom>` (`writeEntry`, comme avant) ;
     - `closure.json` garde la forme d'avant : chemin, `url` (celle donnée à pip), taille, sha256, preuve `["sha256"]` ;
     - un échec de pip donne un refus de la roue, qui porte la fin de la sortie de pip (1500 caractères), puis le dossier
       temporaire est effacé.
   - **Cache** : `--cache` n'est pas lu pour les roues (journal), comme pour cargo et pnpm.
2. **`closure env`, SBOM, marque de mandataire** : inchangés. Les roues restent à plat sous `deps/pip`, avec la même `url`.
3. **Façade** : même chemin (`allow_binary`, `binary`).

### Écarts nommés à la conception

- **Redirections** : pip les suit, même hors du préfixe (PI-23, PI-24), alors que le client de closure les refuse.
  - Vers un autre port du même hôte, les identifiants du netrc suivent (PI-24).
  - Vers un **autre hôte** : non mesuré, témoin PW13.
- **`HTTPS_PROXY`** : suivi par le client de closure, mais pas passé à pip, comme pour pnpm.
- **TLS** : `SSL_CERT_FILE` s'ajoute aux racines du système (PI-20d, PI-26c), comme Hermeto.
- **Mandataire par adresse IP** : les roues y sont refusées (les sdists non).
- **pip 25** : refusé (mesuré en PI-19 seulement).
- **venv** : `CLOSURE_PYTHON` pointant dans un venv mène, une fois résolu, à l'interpréteur de base. N, journalisé.
- **Coût** : une invocation par roue, de 0,6 à 0,8 s de démarrage chacune (PI-27).

### Prédictions des tests et de l'essai

- **Tests go** : 19 paquets ok. Le nouveau `pip_test.go` couvre :
  - la porte sur l'URL (nom d'index menteur, URL avec requête, saut de ligne, adresse IP) ;
  - les étiquettes, et le nom illisible ;
  - l'échappement du netrc ;
  - la garde : un faux `python3` qui échoue au téléchargement ; pour 3 roues sous identifiants, une seule invocation de
    téléchargement (sonde mise à part).
- **Essai** (`banc/pip_essai.sh`, réseau ouvert, PyPI) : `closure fetch --wheels` sur `pip-sigstore`.
  - Code 0, 0 refus.
  - 330 roues par pip et 26 sdists par le client de closure.
  - `closure.json` égal à `nous-roues/fermeture.json` traduit (dont 356 fichiers sous `deps/pip` ; chemins, URL, tailles,
    sha256, preuves), crates et dépôts git des sdists compris.
  - 330 invocations de pip (hors sonde) ; durée N, au plus 10 min.
  - Programmes lancés (strace), hors git et ce que git lance pour les crates git : `python3.13` seul. Ni `lsb_release`, ni
    `uname`, ni `rustc`, ni `keyring`.

### Témoins (`banc/pip_temoins.sh`, nouveau)

Mandataire de banc par `localhost` (copie construite de la phase 3c, roues **copiées**), sous `unshare -rn`, `--exige-auth`,
`ignore_dependencies_crates` pour se passer des crates git.

| Id | Cas | Prédiction |
|---|---|---|
| PW0 | `python3` du `PATH` = cale de mise | refus de toutes les roues, « not a python3 binary (mise shim?) » ; pip non lancé ; sdists écrits |
| PW1 | `CLOSURE_PYTHON` relatif | refus des roues, « not an absolute path » |
| PW2 | `CLOSURE_PYTHON` = `/usr/bin/python3` (pip 25.1.1) | refus des roues, « only pip 26 » |
| PW3 | mandataire, identifiants justes, 330 roues | code 0 ; fichiers de `deps/pip` égaux à ceux de l'essai (356, octets et noms) ; URL des roues sous le préfixe des fichiers du mandataire ; journal : 330 demandes de roue, toutes « juste », 0 « sans », 0 « fausse » |
| PW4a | identifiants faux partout | refus par le client de closure à la lecture de l'index ; pip non lancé (0 invocation) ; code ≠ 0 |
| PW4b | identifiants justes pour l'index, fichiers `packages/` refusés en 401 (option ajoutée à `mandataire_banc.py`) | 1 seule demande de roue au journal (401) ; les 329 autres roues refusées par la garde ; code ≠ 0 |
| PW5 | mot de passe limite (blanc, `"`, `\`, `#` en tête), servi par le mandataire | code 0 ; demandes « juste » (échappement du netrc) |
| PW6 | mot de passe avec un retour à la ligne | refus avant pip ; la valeur n'apparaît ni au journal ni dans les refus |
| PW7 | index au `filename` menteur : `x.whl` annoncé, URL et sha256 du sdist canari à backend interne | refus avant pip (le segment de l'URL finit par `.tar.gz`) ; le sdist part au client de closure, qui l'écrit sans l'exécuter ; canari **absent** |
| PW8 | lien d'index dont l'URL porte un `%0A` | refus avant pip |
| PW9 | mandataire par `https://127.0.0.1:18443` | roues refusées avant pip (« IP address ») ; 0 demande de roue ; sdists écrits |
| PW10 | `--altere` sur une roue | cette roue est refusée (fin de la sortie de pip : « DO NOT MATCH THE HASHES ») ; la garde arrête la suite (sous identifiants) |
| PW11 | faux `python3` (nommé `python3`, répond `--version` comme pip 26) qui écrit une roue altérée | refus par closure : « sha256 differs » |
| PW12 | canaris de l'appelant : `PIP_INDEX_URL` sur un port mort, `PIP_REQUIRE_VIRTUALENV=1`, `~/.config/pip/pip.conf` (`require-virtualenv`), `~/.netrc` faux, `keyring` canari dans le `PATH` | code 0 ; aucun effet ; canari keyring absent ; strace : `python3.13` seul sous closure |
| PW13 | `--redirige-vers` un **autre nom** de la boucle locale (second mandataire, certificat à ce nom) | pip suit (code 0, recul nommé) ; seconde demande **« sans »** (requests retire l'en-tête au changement d'hôte, et le netrc ne connaît pas ce nom). N, faible |
| PW14 | roue en entrée `url` sur un hôte hors de la liste revue | refus avant pip |
| PW15 | demande sans `allow_binary` | pip non lancé (0 invocation) ; 26 sdists |

### Prédictions du rejeu complet (rejeu 36)

| Banc | Prédiction |
|---|---|
| `PATH` du rejeu | `PY_FERMETURE=~/.local/share/mise/installs/python/3.13.12/bin` en tête : `python3` est ce Python, celui où mène la cale ; les bancs écrits en Python n'en sont pas changés |
| tests go | 19 paquets ok |
| `diff_fermetures.py` | 43 sur 43 ; `pip-git` : flit_core téléchargé par pip ; `closure.json` égal octet pour octet à `fermeture.json` traduit, `deps/` égaux (2 fichiers) ; le reste inchangé |
| `pieces_e.sh` pip | `pip-git` installé (inchangé : la roue reste sous `deps/pip`) |
| mandataires, Konflux, `local_racine.sh`, `pipfile_formes.sh`, `local_dev.py` | inchangés : sdists seulement, pip non lancé |
| `pip_temoins.sh` | PW0 à PW15 comme prédit |
| reste | identique au rejeu 35, aux écarts connus près |

Restent ensuite :
- la recapture du vrai Nexus avec des roues (forme des réponses pour les fichiers `.whl`) ;
- les verdicts, l'état en vigueur et l'additif de l'ADR ;
- la question Q7 (l'image de prefetch doit porter Python et pip 26).

## Additif avant `banc/pip_temoins.sh` : dispositif des témoins (relevé `date -u` : 2026-12-10T22:47:54Z), après l'essai, avant le script

### Constat en préparant le banc

- **`ignore_dependencies_crates` n'a pas d'effet** dans closure : la clé est seulement acceptée (`regproxy/settings.go`:38, aucun
  autre usage). Les crates des sdists de `pip-sigstore`, dont une crate git (github.com), restent à télécharger. Le passage
  sous `unshare -rn` prévu ne peut donc pas donner « code 0 » sur la demande entière.

### Dispositif retenu

Celui des bancs de mandataire pip déjà en place (`mandataires_temoins.sh`, `konflux_mandataire.sh`) :
- **réseau ouvert**, `HTTPS_PROXY` et `HTTP_PROXY` morts (`http://127.0.0.1:9`) pour le client de closure, qui ne joint donc que
  le mandataire (Go ne passe jamais `localhost` par un mandataire HTTP) ; git joint github.com en direct ;
- **mandataire de banc** sur `localhost:18443`, servant une **copie** des captures du vrai Nexus (pypi et cargo, contrôlées par
  `nexus-captures.sha256`), plus les 330 roues de `nous-roues`, **copiées** aux chemins des index capturés ; `--exige-auth` aux
  canaris justes ;
- certificat de la même autorité du banc, au nom de `localhost`, de `127.0.0.1` et du nom de `127.0.1.1` (PW13 ; ce nom est
  remplacé par `<nom>` dans le journal) ;
- identifiants donnés par `HERMETO_PIP__PROXY_*` et `HERMETO_CARGO__PROXY_*` (`closure fetch --hermeto-proxies`) ;
- mandataire pip donné par `https://localhost:18443/…`, mandataire cargo par `https://127.0.0.1:18443/…` (même serveur) : le
  `dl` du `config.json` cargo capturé vise `https://127.0.0.1:18443/repository/cargo-proxy/crates`, et closure exige qu'il
  soit sur l'origine du mandataire cargo (`CheckCargoDL`) ;
- `SSL_CERT_FILE` sur l'autorité du banc ; `PATH` = dossier du Python de mise, puis `/usr/bin:/bin`, sauf mention contraire.

**Deux demandes** :
- **entière** (`pip-sigstore`, `install/requirements.txt`) : PW3, PW4a, PW4b, PW10, PW15 ;
- **petite** : une exigence, `rfc8785==0.1.4` avec ses deux empreintes du verrou réel (roue et sdist, sans crate) : les autres
  cas. « sdists écrits » s'y lit « le sdist de rfc8785 écrit ».

### Précisions des prédictions (avant le script)

- **PW4b** : nouvelle option `--non-autorise SOUS-CHAÎNE` de `mandataire_banc.py` : 401 pour tout chemin qui la contient, après
  le contrôle de `--exige-auth` ; ici `/pypi-proxy/packages/`. Les crates passent par `/cargo-proxy/`, non touché.
- **PW11** : la raison attendue est celle de `digest.Verify`, « sha256 digest mismatch » (lue dans le code), et non
  « sha256 differs ».
- **PW12** : strace, hors git et ce que git lance (la petite demande n'en a pas) : le lien `python3` seul.
- **PW13** : le second mandataire écoute sur `127.0.1.1:18444` avec `--note-auth` (il note sans exiger) ; la redirection vise
  `https://<nom>:18444`.
- **PW15** : demande entière sans `--wheels`, 0 lancement de `python3` (strace) ; 26 sdists sous `pip/`.

## Recapture du vrai Nexus avec les roues : dispositif et prédictions (relevé `date -u` : 2026-12-11T00:02:32Z), avant le script

Le rejeu 36 a tenu (verdicts-pip-binaire.md). Les témoins PW servent une copie **construite** : captures pypi du 07/12 (index
et sdists), plus les 330 roues de `nous-roues` copiées aux chemins des index. Elle ne dit rien de la forme des réponses du vrai
Nexus pour les fichiers `.whl`. Cette recapture la mesure, sur le modèle de la recapture cargo du 08/12
(`banc/nexus_capture_cargo.sh`, cadrage-cargo-binaire.md).

### État relevé avant d'écrire

- Image podman `docker.io/sonatype/nexus3@sha256:2f5fe227…` présente (Nexus 3.94.0, celle des captures précédentes) ; aucun
  conteneur `closure-nexus`, aucun volume `closure-nexus-data` (relevé 2026-12-10T23:59:54Z et suivants).
- Le certificat de `ac_banc.sh` ne porte que `IP:127.0.0.1`. pip refuse un hôte de roue donné par adresse IP (PW9). Le
  frontal de cette recapture a donc son propre certificat (`DNS:localhost`, `IP:127.0.0.1`), comme celui des témoins PW.
  `ac_banc.sh` n'est pas modifié.
- Volume attendu : environ 626 Mo de roues par capture (taille de `nous-roues/deps/pip`), deux captures, plus le volume du
  Nexus. 106 Go libres sous `/home`. Tout sous `~/.cache/supply-chain-argo-l3/remplacant-go/nexus/`, rien dans `/tmp`.

### Dispositif (`banc/nexus_capture_pip.sh`, avec `banc/nexus_pip.py`)

- **Nexus neuf** : `podman run` par le digest, configuré par `nexus_banc.py` (cinq dépôts, lecture anonyme). Le script
  s'arrête si un conteneur, un volume ou `nexus/admin.secret` existe déjà. À la fin, conteneur, volume et mot de passe sont
  effacés.
- **Frontal** : `mandataire_banc.py` en mode relais vers `http://127.0.0.1:18081`, sur le port 18443, avec `--capture` et
  `--note-auth` (canaris justes).
- **closure** : binaire du commit courant, outil inchangé depuis `c669dd19…`. Commande : `closure fetch <pip-sigstore>/depot
  <sortie> '[{"type": "pip", "path": "install"}]' --wheels --hermeto-proxies`.
- **Environnement de closure** : `HERMETO_PIP__PROXY_URL=https://localhost:18443/repository/pypi-proxy/simple/` et
  `HERMETO_CARGO__PROXY_URL=https://127.0.0.1:18443/repository/cargo-proxy/` (l'origine du `dl` de cargo, `CheckCargoDL`).
  `HTTPS_PROXY` et `HTTP_PROXY` sont morts (`http://127.0.0.1:9`), `SSL_CERT_FILE` vise l'autorité du banc, et le `PATH` est le
  Python de mise, puis `/usr/bin:/bin`. Le réseau est ouvert : le Nexus joint PyPI et crates.io, et git joint github.com en
  direct. Lancé sous `strace -f -e trace=execve`, sans `-v`.
- **`nexus_pip.py`** (nouveau, modèle `nexus_cargo.py`) :
  - lecture anonyme ouverte ou coupée ;
  - `cargo-proxy` recréé, `requireAuthentication` vrai ou faux ;
  - rôle `canari-pip`, lecture et parcours de `pypi-proxy` et de `cargo-proxy` ;
  - utilisateur `canari-login-7f3a` (mot de passe canari).

  Le mot de passe administrateur est lu dans son fichier 0600 et n'est jamais affiché.

### Étapes et prédictions

| Étape | Dispositif | Prédiction |
|---|---|---|
| RP-A | lecture anonyme ouverte, `requireAuthentication` faux, **sans** identifiants ; capture dans `nexus/captures-pip-roues-anonyme` | code 0, 0 refus. `deps/pip` égal à `nous-roues/deps/pip` : 356 fichiers, 330 roues et 26 sdists. Journal du frontal : 26 index, 26 sdists et 330 roues, toutes en 200 et « sans », aucun 302 ; demandes `cargo-proxy` en 200 et « sans ». Lancements de `python3` : 331 (330 roues et la sonde). Les 330 URL de roues sont sous le préfixe des fichiers du mandataire (`/repository/pypi-proxy/packages/`). `tmp-pip` absent à la fin |
| RP-B | lecture anonyme coupée, `requireAuthentication` vrai, identifiants canaris ; capture dans `nexus/captures-pip-roues-auth` | code 0, 0 refus, `deps/pip` égal. Index, sdists et roues en 200 et « juste », sans aucun « sans » : le client de closure envoie l'en-tête d'emblée, et pip le porte par le netrc d'emblée (requests). Pour cargo, comme RC-B : `config.json` d'abord 401 « sans », puis 200 « juste » ; index et crates « juste ». 331 lancements de `python3`, `tmp-pip` absent |
| RP-C | frontal en mode **copie** sur `captures-pip-roues-auth`, `--exige-auth` (canaris justes), Nexus déjà retiré ; même commande que RP-B | code 0 ; `deps/pip` égal ; 330 roues « 200 juste » servies depuis les captures. Ce sont la preuve que les captures se rejouent |
| forme des roues | fichiers `.meta` des 330 roues, dans les deux captures | code 200, `location` nul, une seule valeur de `Content-Type` pour les 330 (valeur N ; les sdists capturés portent `application/x-gzip`) |
| canaris | captures, journaux de closure, sortie de strace | 0 fichier de capture contenant le login, le mot de passe ou leur base64 ; mot de passe absent des journaux de closure |
| durée | RP-A, Nexus froid | N ; chaque pip est borné à 1800 s, et `--timeout 60` par lecture |

### Suite et conséquences

- **Manifestes** : `banc/nexus-captures-pip-roues-anonyme.sha256` et `banc/nexus-captures-pip-roues-auth.sha256`. Les captures
  validées (`nexus/captures`, `banc/nexus-captures.sha256`) ne bougent pas.
- **Si les prédictions tiennent**, passer `pip_temoins.py` sur la capture authentifiée au lieu de la copie construite est un
  **changement de banc**. Il aura ses propres prédictions, puis le banc sera rejoué seul, comme au passage 35b.
- **Si la forme des réponses `.whl` du vrai Nexus fait échouer closure ou pip**, c'est un constat à nommer :
  - si l'outil doit changer, il faudra une conception, un essai, des témoins et un rejeu 37 complet ;
  - le frontal ne répond qu'à `GET` : si pip y envoie une autre méthode, c'est un constat, pas un défaut à contourner.

## Témoins pip sur la capture authentifiée : dispositif et prédictions (relevé `date -u` : 2026-12-11T08:29:06Z), avant le code

La recapture a tenu (verdicts-pip-binaire.md, « Recapture du vrai Nexus avec les roues »). `pip_temoins.py` sert encore la
copie construite. Ce passage le fait servir `nexus/captures-pip-roues-auth`. C'est un **changement de banc**, pas de l'outil :
le banc est rejoué seul (passage 36b), sans rejeu 37.

### Rectification de la « Suite » des verdicts de la recapture

Les verdicts disent que seul le `Content-Type` diffère entre la copie construite et la capture authentifiée. C'est faux. Les
écarts relevés le 11/12 entre `nexus/captures` (pypi et cargo) et `nexus/captures-pip-roues-auth` sont :

- **Index** : 26 projets des deux côtés, 24 index identiques. Ceux d'`idna` et de `platformdirs` portent chacun deux fichiers de
  plus (`idna-3.22`, `platformdirs-4.14.10`, roue et sdist), absents de l'index capturé le 07/12 (fichier daté
  2026-12-07T13:26:20). Les `.meta` des index sont identiques.
- **`cargo-proxy/config.json`** : la capture authentifiée porte `"auth-required":true` (`requireAuthentication` vrai en RP-B).
- **`cargo-proxy`** : 362 fichiers contre 516. La capture authentifiée ne tient que les 180 crates des sdists de pip et
  `config.json` (corps et `.meta`). `nexus/captures` tient aussi des crates du chapitre cargo.
- **Roues** : 330 `.whl.corps` et 330 `.whl.meta` (`200, application/zip`, `location` nul). La copie construite copiait les
  roues de `nous-roues`, sans `.meta`, donc sans `Content-Type`.

Le champ `auth-required` n'est lu que par la porte du type cargo (`internal/regproxy/plan.go`, « cargo (a cargo package, not a
pip sdist's crates) », et `internal/closure/cargo.go`). Les crates des sdists de pip n'y passent pas : aucun effet n'est attendu,
et RP-B comme RP-C l'ont confirmé (un seul `config.json`, en 200 « juste »).

### Dispositif

Ce qui change dans `banc/pip_temoins.py` :

- **Capture servie** : la capture `nexus/captures-pip-roues-auth` remplace `nexus/captures`. Elle est contrôlée contre
  `banc/nexus-captures-pip-roues-auth.sha256` (1 126 fichiers) avant tout lancement, et le banc s'arrête sur tout écart.
- **`copie_entiere()`** : elle ne copie plus de roue. Elle contrôle les 330 roues de `nous-roues/deps/pip`. Chacune doit être
  présente dans la copie, au chemin de l'index capturé, avec un sha256 égal à celui de l'index et à celui du `.corps` capturé.
  Le banc s'arrête sinon, ou si le compte n'est pas 330.
- **`copie_petite()`** : elle copie aussi `rfc8785-0.1.4-py3-none-any.whl.meta`. Sans lui, les témoins sur la petite copie
  (PW0 à PW2, PW5 à PW9 et PW11 à PW13) serviraient encore la roue sans `Content-Type`, sans que rien ne le signale.
- **Docstring** : `nous-roues` ne sert plus que de contrôle des roues capturées et de référence de PW3.

Ce qui ne change pas :

- Le mandataire, les options et l'ordre des témoins. Dans `mandataire_banc.py`, `--exige-auth`, `--non-autorise` et
  `--redirige-vers` répondent **avant** la lecture du `.meta`. `--altere` ne modifie que le corps, et le `.meta` reste servi.
  PW4b, PW10 et PW13 ne voient donc pas l'écart de forme. Seule la réponse 200 d'une roue porte désormais
  `Content-Type: application/zip`.
- `rejeu_final.sh`, ligne 118 : les arguments sont les mêmes. `nexus/captures-pip-roues-auth` devient une entrée lue par un
  script : elle ne doit plus être effacée. `nexus/captures-pip-roues-anonyme` n'est lue par aucun script.

Lancement :

- `closure` est construit du commit courant, avec la commande de `rejeu_final.sh`, dans
  `~/.cache/supply-chain-argo-l3/remplacant-go/bin-36b/`.
- Le banc est lancé par `/usr/bin/python3 -I -B banc/pip_temoins.py <closure> ~/.cache/supply-chain-argo-l3/remplacant-go/pip-temoins-36b <pip-sigstore>/nous-roues`,
  avec le même `PATH` que le rejeu.
- Le journal est écrit dans `resultats/pip-temoins-36b.txt`, avec `$HOME` remplacé par `~`.
- Le dossier de travail (environ 3 Go) est effacé après les verdicts.

### Prédictions

La prédiction porte sur le `diff` entre `resultats/pip-temoins-36b.txt` et `resultats/pip-temoins-36.txt`, une fois les heures
de début et de fin et les durées (« en N s ») neutralisées.

| N° | Prédiction |
|---|---|
| T36b-1 | le binaire reste `c669dd19a5370fb9` (outil inchangé depuis le rejeu 36) |
| T36b-2 | une seule ligne change : « copie entière : 1126 fichiers de la capture authentifiée égaux aux sommes ; 330 roues de `nous-roues` égales aux roues capturées et aux empreintes des index » (libellé exact fixé par le code) |
| T36b-3 | les seize lignes PW0 à PW15 sont identiques à celles du rejeu 36, y compris : les comptes du journal (PW3, PW10 et PW15 : 26 index, 26 sdists, 181 demandes `cargo-proxy` et 330 ou 328 roues, toutes « juste ») ; le message de PW4b, qui nomme `cffi-2.1.1-cp310-cp310-manylinux2014_s390x…` ; les 327 roues et 3 refus de PW10 ; `python3: 2` en PW12 ; le 302 de PW13 et sa roue « 200 sans » sur le second mandataire |
| T36b-4 | PW3 : `deps/pip` égal à `nous-roues` (356 fichiers). Ce n'est plus une égalité en partie circulaire : les roues servies sont celles du vrai Nexus, pas des copies de la référence |
| T36b-5 | dossier de Python de mise : 0 entrée modifiée |

Tout autre écart est un constat à expliquer, pas à absorber. Si une prédiction tombe à cause de l'outil (et non du banc ou de
la prédiction), il faudra une conception, un essai, des témoins et un rejeu 37 complet.

## Validation du chapitre (relevé `date -u` juste après la réponse : 2026-12-11T09:31:31Z)

- **« Je valide »** : chapitre pip clos (verdicts : [verdicts-pip-binaire.md](verdicts-pip-binaire.md)).

## Façade avec des roues : dispositif et prédictions (relevé `date -u` : 2026-12-11T09:45:33Z)

Reste nommé du chapitre : aucun banc ne lance la façade (`closure` appelé `hermeto`) avec `allow_binary` ou `binary` pour pip.
Choix du propriétaire : « Façade (Reco.) ». C'est un changement de banc : on rejoue ce banc seul. L'outil ne change pas
(dernier commit sous `fermeture/` : `74dc4614`, binaire du rejeu 36 `c669dd19a5370fb9`).

### Ce que dit la lecture du code, avant la mesure

- **Façade** (`internal/hermeto/input.go`:178-186 et 265-271) : pour pip, `allow_binary: true` (booléen seulement) ou une
  clé `binary` non nulle, quel qu'en soit le contenu, posent `Wheels`. Ce drapeau vaut pour toute la demande (`Request.Wheels`,
  l. 46), pas par paquet. Les champs du filtre ne sont lus nulle part. closure prend alors chaque roue dont le sha256 est dans
  le verrou, filtrée seulement par la cible `closure.wheels` du fichier de configuration quand elle est donnée.
  Ce comportement date de `5fafd8b1` (04/12), avant le chapitre. Il n'était nommé dans aucun document : le chapitre a été
  validé sans ce prix.
- **Pour comparaison, dans le même fichier** : rpm refuse un filtre autre que `:all:` (l. 225-230, code 8), et bundler refuse
  toute demande binaire (l. 187-190, code 8). pip est le seul type qui accepte un filtre sans l'appliquer.
- **Hermeto 0.64.0** (lu, non mesuré) :
  - `allow_binary: true` devient un filtre `arch`, `os` et `py_impl` à `:all:` (`models/input.py`:28-59 et 264-271) ;
  - `binary: {}` garde les défauts `arch=x86_64`, `os=linux`, `py_impl=cp` et `abi=:all:` (`models/input.py`:195-209) ;
  - les clés inconnues de `binary` sont refusées (`extra="forbid"`, l. 195) ;
  - `packages` met les paquets nommés en roues seules, sans sdist, et les autres en sdists seuls
    (`python/pip/package_distributions.py`:193-206, 235-240 et 406-414) ;
  - sans `packages`, la politique est « roues de préférence » : roues filtrées, plus le meilleur sdist (l. 260-279) ;
  - chaque composant pip dont une roue est téléchargée porte la propriété `hermeto:pip:package:binary` = `true`
    (`python/pip/packages.py`:35, `models/property_semantics.py`:21 et 109-110) ;
  - `allow_binary` donné en chaîne (`"true"`) : la validation booléenne de pydantic en mode souple l'accepterait comme vrai
    (N, non lu dans pydantic).
- **closure** n'écrit pas `hermeto:pip:package:binary` : aucune occurrence sous `fermeture/internal` ; les propriétés d'un
  composant viennent du modèle SBOM (`internal/sbom/model.go`:150-273), toutes en `supply-chain:`.

### Dispositif

- Les cas sont **ajoutés à `banc/pip_temoins.py`**, après PW15 : même copie de la capture authentifiée, même mandataire, même
  `PATH` (interpréteur de mise en tête). Les 21 lignes déjà produites servent de témoin de non-régression.
- La façade est lancée par un lien `hermeto` vers le binaire, dans le dossier de travail :
  `hermeto fetch-deps '<entrée>' --source <src> --output <out>`. Elle lit elle-même `HERMETO_PIP__PROXY_URL`,
  `HERMETO_CARGO__PROXY_URL` et les identifiants : pas de `--hermeto-proxies`.
- **Côté Hermeto**, un petit script de banc exécute le seul `WheelsFilter` de Hermeto 0.64.0 (son interpréteur, son
  paquet installé) sur les noms des 330 roues de `nous-roues`. Aucun code de Hermeto n'est copié dans git. Ce n'est pas une
  mesure de l'outil entier : les sdists retenus se déduisent de la politique lue ci-dessus.
- `rejeu_final.sh` ne change pas : la ligne 118 lance déjà `pip_temoins.py`.

### Prédictions

Façade, demande entière (pip-sigstore), mandataire de banc, identifiants justes :

| N° | Entrée | Prédiction |
|---|---|---|
| PW16 | `allow_binary: true` | code 0 ; `deps/pip` égal à celui de PW3 et à `nous-roues` (356 fichiers : 330 roues, 26 sdists) ; journal du mandataire égal à celui de PW3 ; 331 lancements de `python3` sous strace (une sonde de version, puis un par roue) ; `bom.json` présent, 0 composant avec `hermeto:pip:package:binary` |
| PW17 | `binary: {}` | comme PW16 (356 fichiers) : le filtre n'est pas appliqué |
| PW18 | `binary: {"packages": "rfc8785"}` | comme PW16 (356 fichiers) |
| PW19 | sans option | code 0 ; 26 sdists, 0 roue ; 0 lancement de `python3` (comme PW15) |

Façade, demande petite (rfc8785 seul) :

| N° | Entrée | Prédiction |
|---|---|---|
| PW20 | `binary: {"x": 1}` | code 0 ; 1 roue et 1 sdist (clé inconnue acceptée) |
| PW21 | `allow_binary: "true"` | code 0 ; 0 roue, 1 sdist (la chaîne n'est pas lue comme vrai) |
| PW22 | `allow_binary: true`, faux `python3` de PW11 qui écrit une roue altérée | code 5 ; `bom.json` absent ; la raison nomme l'empreinte |

Pour PW16 à PW22 : aucune occurrence du login, du mot de passe ni de leur forme base64 `login:mdp` dans l'arbre de sortie ni
dans le journal ; aucun fichier `netrc` laissé sous la sortie.

Filtre de Hermeto exécuté sur les 330 noms (`WheelsFilter`, PH) :

| N° | Filtre | Prédiction |
|---|---|---|
| PH1 | comportement de `allow_binary: true` | 330 roues retenues |
| PH2 | `binary: {}` | sous-ensemble strict, ni vide ni égal : 0 < n < 330 |
| PH3 | `packages: "rfc8785"` | la seule roue de rfc8785 est retenue par le filtre ; avec la politique lue, Hermeto écrirait 25 sdists et 1 roue (26 fichiers) |

Non-régression : les lignes PW0 à PW15 sont celles de `resultats/pip-temoins-36b.txt`, aux heures et durées près ; le binaire
reste `c669dd19a5370fb9` ; le dossier de Python de mise n'a aucune entrée modifiée.

Si PW17, PW18, PW20 ou PW21 tiennent, ce sont des **écarts avec Hermeto** sur la forme de l'entrée : l'ensemble écrit est plus
large (PW17, PW18, PW20) ou plus étroit (PW21) que celui de Hermeto. Chaque fichier reste contrôlé contre le verrou.
Le choix d'une correction (appliquer les filtres, refuser les filtres comme pour rpm, ou garder en nommant) revient au
propriétaire. Toute correction change l'outil et demande un rejeu complet.

### Additif après les verdicts : formes d'entrée chez Hermeto (relevé `date -u` : 2026-12-11T09:56:55Z)

Pour lever le N de PW20 et PW21 côté Hermeto, le modèle d'entrée de Hermeto 0.64.0 (`PipPackageInput`, `models/input.py`:335)
est exécuté par son interpréteur sur deux entrées, sans lancer l'outil. Prédictions, écrites avant :

| N° | Entrée | Prédiction |
|---|---|---|
| PH4 | `{"type": "pip", "allow_binary": "true"}` | acceptée ; `binary` devient le filtre de l'ancien `allow_binary` (`arch`, `os` et `py_impl` à `:all:`) ; avertissement de dépréciation |
| PH5 | `{"type": "pip", "binary": {"x": 1}}` | refusée par la validation (clé `x` interdite) |

Verdicts : PH4 et PH5 tenues ([verdicts-pip-binaire.md](verdicts-pip-binaire.md)).

## Décision : refuser ce que la façade n'applique pas (relevé `date -u` juste après la réponse : 2026-12-11T09:59:55Z)

- **Réponse** : « Refuser (Reco.) », à « Que fait-on des filtres `binary` et des formes d'entrée de pip dans la façade ? ».
- **Sens** : la façade n'accepte une demande de roues pip que si elle prend exactement ce que Hermeto prendrait, c'est-à-dire
  toutes les roues du verrou. Tout autre filtre est refusé (code 8), comme rpm et bundler dans le même fichier. Une entrée que
  Hermeto refuse à la validation est refusée (code 4). Prix accepté : `binary: {}`, la forme que Hermeto conseille, est refusé,
  car ses défauts (`x86_64`, `linux`, `cp`) filtrent.
- C'est un changement de l'outil : conception et prédictions commitées avant le code, tests, témoins, puis rejeu 37 complet.

### Règles de Hermeto à reproduire (lues, `models/input.py` et `binary_filters.py`)

- `allow_binary` et `binary` ensemble : `binary` l'emporte, `allow_binary` est ignoré après validation (avertissement,
  `models/input.py`:41-59).
- Une valeur de filtre est une chaîne ; ses éléments séparés par des virgules sont rognés, et une chaîne vide après rognage est
  refusée (`models/input.py`:172-189). Un élément `:all:` parmi d'autres vaut « tout » (`binary_filters.py`:13-27).
- `packages` : un élément commençant par `!` exclut ce paquet même avec `:all:` (`package_distributions.py`:314-325) ;
  inclus et exclus à la fois : refusé (`models/input.py`:211-236).
- `py_version` (entier) et `platform` (expression rationnelle) restreignent dès qu'ils ne sont pas nuls.
- `allow_binary` est un booléen pydantic : les formes souples admises ne sont pas lues, d'où la mesure PH6.

### PH6 : formes d'`allow_binary` admises par Hermeto (prédiction, avant la mesure)

Le modèle d'entrée de Hermeto est exécuté par son interpréteur sur `allow_binary` valant : `true`, `false`, `1`, `0`, `2`,
`1.0`, `0.0`, `null`, et les chaînes `"true"`, `"True"`, `"TRUE"`, `"false"`, `"1"`, `"0"`, `"yes"`, `"no"`, `"on"`,
`"off"`, `"t"`, `"f"`, `"y"`, `"n"`, `""`, `"x"`, `" true"`.

Prédiction (mode souple de pydantic 2) : vrai pour `true`, `1`, `1.0`, `"true"`, `"True"`, `"TRUE"`, `"1"`, `"yes"`, `"on"`,
`"t"`, `"y"` ; faux pour `false`, `0`, `0.0`, `"false"`, `"0"`, `"no"`, `"off"`, `"f"`, `"n"` ; refusé pour `2`, `null`, `""`,
`"x"`. `" true"` (espace en tête) : N, sans prédiction.

**Mesure PH6** (relevé 2026-12-11T10:00Z, `banc/pip_filtre_hermeto.py`) : vrai `True, 1, 1.0, 'true', 'True', 'TRUE', '1',
'yes', 'on', 't', 'y'` ; faux `False, 0, 0.0, 'false', '0', 'no', 'off', 'f', 'n'` ; refusé `2, None, '', 'x', ' true'`.
**Tenue** ; `" true"` est refusé (pas de rognage).

### Conception (relevé `date -u` : 2026-12-11T10:01:05Z)

Seul `internal/hermeto/input.go` change (la façade). `closure fetch`, son option `--wheels` et le cœur ne changent pas.

1. **`allow_binary`** (pip) : lu comme pydantic, d'après PH6. Booléen JSON ; nombre entier 1 ou 0 (`1.0` compris, par
   `Number.Integer`) ; chaîne dont la forme en minuscules est `true`, `1`, `yes`, `on`, `t`, `y` (vrai) ou `false`, `0`, `no`,
   `off`, `f`, `n` (faux), sans rognage. Toute autre valeur, `null` compris : **code 4**. Les casses autres que celles
   mesurées (`"Yes"`, `"OFF"`) suivent la mise en minuscules : PH6b ci-dessous les mesure.
2. **`binary`** (pip), absent ou `null` : sans effet, la demande de roues vient d'`allow_binary`. Présent et non nul :
   - ce doit être un objet, sinon code 4 ;
   - clés admises : `packages`, `arch`, `os`, `py_version`, `py_impl`, `abi` et `platform` ; toute autre clé : code 4 ;
   - `packages`, `arch`, `os`, `py_impl` et `abi`, quand ils sont présents : une chaîne qui garde au moins un élément non vide
     après découpe aux virgules et rognage, sinon code 4 ;
   - **ordre** : toute la forme de l'objet est contrôlée d'abord (code 4), puis seulement le contenu du filtre (code 8) ;
     `{"x": 1, "arch": "x86_64"}` donne donc code 4 ;
   - **appliqué** (toutes les roues du verrou) seulement si : `arch`, `os` et `py_impl` sont présents et valent `:all:` ;
     `abi` et `packages` sont absents ou valent `:all:` ; `py_version` et `platform` sont absents ou nuls. « Vaut `:all:` » :
     chaque élément non vide après découpe aux virgules et rognage est exactement `:all:` (`" :all: "` et `":all:,:all:"`
     admis). Une liste qui mêle `:all:` et autre chose (`"x86_64,:all:"`, `":all:,!cffi"`) n'est pas mesurée chez
     Hermeto : code 8 ;
   - sinon : **code 8**, « pip: binary filters other than :all: are not supported by closure: write allow_binary: true, or
     binary with arch, os and py_impl at :all: (every wheel of the lockfile, within the closure.wheels target when one is
     set) ». Le message dit quoi écrire, puisque l'avertissement de Hermeto oriente vers `binary: {}` ;
   - `binary` présent et non nul l'emporte sur `allow_binary` (comme Hermeto) : `allow_binary: true` avec `binary: {}` donne
     code 8. `allow_binary` reste validé (point 1) même quand `binary` l'emporte.
   - Écart de code assumé : un `py_version` ou un `platform` de type invalide, un nom invalide après `!`, ou un paquet à la
     fois inclus et exclu donnent code 8 chez closure, code 4 chez Hermeto. Les deux refusent.
3. **Demande mêlée** : le drapeau des roues vaut pour toute la demande (`Request.Wheels`). Si des paquets pip d'une même
   demande ne demandent pas tous la même chose après lecture (roues pour l'un, pas pour l'autre ; `allow_binary: true` et un
   `binary` aux trois `:all:` demandent la même chose), **code 8**, « pip: wheels requested for
   some pip packages only; closure fetches the wheels for the whole request ». Sinon la façade écrirait, pour le paquet sans
   roues, des roues que Hermeto ne prendrait pas.
4. **bundler** : toute demande binaire reste refusée (code 8), mais `allow_binary` y est lu comme pour pip (point 1). Sans
   cela, `allow_binary: "true"` ou `1` serait ignoré sans rien dire, comme PW21 avant, alors que Hermeto prendrait les gemmes
   binaires. Une valeur hors de PH6 : code 4.
   **Choix de session**, au-delà de la question posée : la demande mêlée (point 3) et bundler (point 4), à confirmer à la
   validation.
5. **Tests unitaires** (`internal/hermeto/hermeto_test.go`), écrits et commités avant le code : chaque ligne de PH6, les
   formes de `binary` (admises, code 8, code 4, ordre des contrôles), la préséance de `binary`, la demande mêlée (refusée, et
   admise pour `allow_binary: true` avec les trois `:all:`), bundler (`"true"` : code 8 ; `"x"` : code 4), et le témoin rpm
   inchangé.

### Prédictions

PH6b (mesure du modèle de Hermeto, comme PH6) : `"Yes"`, `"ON"`, `"T"` vrais ; `"No"`, `"OFF"`, `"F"` faux.

Témoins de la façade dans `pip_temoins.py` (rejeu 37) :

| N° | Entrée | Avant (rejeu 36, passage façade) | Prédiction |
|---|---|---|---|
| PW16 | `allow_binary: true` | 356 fichiers | inchangé : 356 fichiers, égal à PW3 |
| PW17 | `binary: {}` | 330 roues | **code 8**, rien téléchargé : journal du mandataire vide, pas de `closure.json` |
| PW18 | `binary: {"packages": "rfc8785"}` | 330 roues | **code 8**, journal vide |
| PW19 | sans option | 26 sdists | inchangé |
| PW20 | `binary: {"x": 1}` | 1 roue, 1 sdist | **code 4**, journal vide |
| PW21 | `allow_binary: "true"` | 0 roue | **code 0, 1 roue et 1 sdist** |
| PW22 | roue altérée | code 5 | inchangé |
| PW23 | `binary: {"arch": ":all:", "os": ":all:", "py_impl": ":all:"}` (petite) | — | code 0, 1 roue et 1 sdist |
| PW24 | `allow_binary: true` et `binary: {}` (petite) | — | code 8, journal vide |
| PW25 | deux paquets pip (`a` avec `allow_binary: true`, `b` sans), rfc8785 chacun | — | code 8, journal vide |
| PW26 | `allow_binary: "x"` (petite) | — | code 4, journal vide |

Pour PW16 à PW26 : aucun canari, aucun `netrc` sous la sortie (comme avant).

Rejeu 37 (`rejeu_final.sh` complet, binaire neuf), par rapport aux références :

- PW0 à PW15 : égaux à `resultats/pip-temoins-36b.txt`, heures et durées neutralisées, sauf PW4b et PW10, qui dépendent de
  la tâche qui prend la garde la première. Pour ces deux lignes, invariants : PW4b, 329 refus de la garde qui nomment une
  seule roue, et une seule demande de roue (401) ; PW10, roues écrites et refus font 330, avec au moins un refus, et les 26
  sdists écrits ;
- PW16, PW19 et PW22 : égaux à `resultats/pip-temoins-facade.txt` ; PH1 à PH5 aussi ; PH6 comme mesuré ci-dessus ;
- le reste du rejeu : égal au rejeu 36 par la même comparaison neutralisée qu'entre les rejeux 35 et 36 ; les comptes déjà
  nommés comme liés à l'ordre d'arrivée (MT-403, MT-sans, X5 pnpm-altere) ne sont pas prédits ;
- les témoins de la façade sans roues (`konflux_*`, `mandataires_temoins.sh`) ne changent pas.

## Contrôle de MT-403 bundler et PH7, après le rejeu 37 (relevé `date -u` : 2026-12-11T11:17:43Z), avant le script

Au rejeu 37, l'archive interdite (`actionpack-8.1.3.gem`) est arrivée la dernière au mandataire (86e demande sur 86) : la garde
des identifiants n'a pas joué (0 demande après le 403). Aux rejeux 35 et 36, elle arrivait parmi les premières (8e et 13e). La
lecture du code donne une cause hors de l'outil (la décision ne change que la lecture de l'entrée, avant tout téléchargement),
mais rien ne l'a mesurée.

Dispositif : `banc/mt403_bundler.sh`, sur les dossiers des rejeux 36 (binaire `c669dd19…`) et 37 (`954d30c1…`). Pour chaque
binaire, 20 passages du cas MT-403 bundler seul, comme `mandataires_temoins.sh` (source copiée du cas, mandataire de banc en mode
copie sur les captures, `--exige-auth` et `--interdit /downloads/actionpack-8.1.3.gem`, `unshare -rn`, identifiants canaris). Par
passage : code, nombre de demandes, position du 403, demandes après le 403, refus « after … 403 », refus qui accusent les
identifiants.

Prédictions :

| N° | Prédiction |
|---|---|
| MB1 | chaque passage, les deux binaires : code 5, un seul 403, 0 refus qui accuse les identifiants |
| MB2 | la position du 403 varie d'un passage à l'autre, pour chaque binaire |
| MB3 | pour chaque binaire, au moins un passage où la garde joue (au moins une demande après le 403 et au moins un refus « after … 403 ») |
| MB4 | aucun des deux binaires n'a le 403 en dernier à tous ses passages ; les plages de positions se recouvrent (pas de test statistique : 20 passages) |

Si MB3 ou MB4 tombe pour le seul binaire neuf, l'ordre vient de l'outil, et il faut le comprendre avant toute validation.

PH7 (ajouté à `banc/pip_filtre_hermeto.py`, banc lancé seul sur les 330 roues) : le filtre de Hermeto
`PipBinaryFilters(arch=":all:", os=":all:", py_impl=":all:")`, celui que la façade admet, retient les 330 roues, avec la
politique `PREFER_BINARY` pour les 26 projets, comme PH1 (`with_allow_binary_behavior()`).

## Validation de la décision « Refuser » (relevé `date -u` juste après la réponse : 2026-12-11T11:53:43Z)

- **« Je valide »** : réalisation validée, choix de session et prix compris (verdicts : [verdicts-pip-binaire.md](verdicts-pip-binaire.md),
  « Rejeu 37 »).
