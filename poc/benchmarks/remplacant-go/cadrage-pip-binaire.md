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
