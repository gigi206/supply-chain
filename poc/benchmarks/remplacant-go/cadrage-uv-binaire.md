# uv par le vrai uv : cadrage et prédictions, à sec

Écrit à partir de 2026-12-22T23:18:56Z (`date -u`), avant toute mesure et tout code.

**Mandat** : le propriétaire a répondu « continue » à une liste de trois restes (uv, « Bilan et Q7 », petits restes du banc).
Il n'a **pas nommé uv** : c'est un choix de session, pris comme premier reste cité. Ce texte est donc à sec. Aucun uv n'a été
lancé, aucun binaire n'a été extrait, et la suite est posée en question (section 6).

- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md) ; état : [etat-en-vigueur.md](etat-en-vigueur.md).
- **Code de Hermeto** (GPL), cité et jamais copié : 0.64.0, `hermeto/core/package_managers/python/uv/`. La copie lue est
  identique au module du paquet 0.64.0 installé (`diff -rq`, `__pycache__` à part).
- **Code d'uv** (Apache-2.0 ou MIT) : sdist `uv-0.13.8.tar.gz`, déjà en cache, sha256 `55c0b405…` égal à celui du
  `uv.lock` d'`uv-sigstore`. Les références sont relatives à son dossier `crates/`.
- **« Lu »** ne veut pas dire « mesuré » : sauf mention contraire, tout ce qui suit sur uv est lu, donc N.

## 1. Lectures préalables (non prédites)

### uv sur l'hôte : la mention « absent » était inexacte

- uv est absent du `PATH` et de mise, mais **uv 0.13.9 est dans le magasin Nix**
  (`/nix/store/4hiil2hm…-uv-0.13.9`). Le banc `cdx-temoins` des fermetures l'a déjà lancé le 30/11.
- `bin/uv` est une enveloppe qui pose `UV_SYSTEM_CERTS=1` ; le binaire est `.uv-wrapped` (sha256 `b310d0d9…`).
- `nix-store --query --roots` ne rend aucune racine : un ramasse-miettes de Nix peut l'effacer.
- Mesurer avec lui ne demande **ni installation ni téléchargement d'uv**.
- Les sources lues sont en 0.13.8 et le binaire en 0.13.9 : l'écart entre les deux n'est pas lu.
- La roue `uv-0.13.8` (manylinux x86_64) est aussi en cache, au sha256 du verrou. En extraire le binaire se demanderait.

### Ce que fait Hermeto

- **Il ne lance pas uv** : aucun `run_cmd` ni `subprocess` dans le module.
- **Sdists seulement** (`models.py`:445) ; un paquet du registre sans sdist est refusé (`models.py`:401-410). Une source `url`
  prend son seul fichier, qui peut être une roue.
- Empreintes contrôlées (`main.py`:160), git cloné en archive (`main.py`:237), dépendances de construction prises d'un
  `requirements-build.txt` par le code de pip (`build_deps.py`:16-19).
- `uv.lock` réécrit vers `deps/uv` (`main.py`:261), et quatre variables : `UV_OFFLINE`, `UV_FIND_LINKS`, `UV_FROZEN`,
  `UV_NO_BINARY` (`main.py`:374-377).

### Ce que fait closure aujourd'hui

- Le lecteur (`internal/lockfiles/python.go`, fonction `uv`) rend une entrée `pypi` par sdist et par roue du verrou.
- **Sans `--wheels`** : sdists seuls, par le client de closure, dans `deps/pip`.
- **Avec `--wheels`** : les roues partent au **vrai pip** (`before.go`, `pypiFiles` ; `sources.go`, `pypi`). C'est lu et non
  mesuré sur un `uv.lock` ; ce reste est nommé dans l'état, section pip.
- **Façade** : `x-uv` est refusé par son nom, car `env` n'écrit aucun réglage uv (`internal/hermeto/input.go`:167-170).

### Cas uv du banc (`~/.cache/supply-chain-argo-l3/fermetures/reel`)

| Cas | Paquets | Du registre | Sdists | Roues au verrou | Sans empreinte | `deps/pip` de closure | `deps/uv` de Hermeto |
|---|---|---|---|---|---|---|---|
| `uv-docker` | 44 | 43 | 43 | 431 | 0 | 43 sdists | 43 sdists |
| `uv-sigstore` | 86 | 85 | 85 | 1004 | 0 | 85 sdists | 85 sdists |

Chaque paquet du registre a un sdist et au moins une roue. La racine est `editable = "."` dans les deux cas. Les scénarios de
Hermeto (`uv_e2e`, `uv_sdist_only_sources`) ajoutent les sources `git`, `url` et `path`. Ces deux vrais verrous portent des
groupes de développement et des extras, alors que le corpus de J1 n'en avait pas (P21, non tranchée).

### Ce que fait uv (lu en 0.13.8)

1. **Aucune commande ne se borne à télécharger** : ni `uv pip` ni les commandes de projet n'ont de `download`
   (`uv-cli/src/lib.rs`:788-855 et 859-1052). La plus proche est `uv sync --frozen`, qui installe.
2. **uv ne garde pas les fichiers du verrou** :
   - une roue est décompressée au fil du flux (`uv-distribution/src/distribution_database.rs`:837-905), ou passe par un fichier
     temporaire sans nom (:1204) ; seul l'arbre décompressé reste, et son `RECORD` peut être réparé (:924) ;
   - un sdist est extrait, et seul son arbre reste (`uv-distribution/src/source/mod.rs`:2833-2871).
   - **Observé pour un sdist**, dans le cache laissé par le banc du 30/11 (uv 0.13.9, `uv export` en ligne) :
     `packaging-25.0.tar.gz` y est dépaqueté sous `sdists-v11/url/…/src`. Le cache compte 87 fichiers, aucune archive, et
     aucun fichier n'a l'empreinte du verrou.
3. **uv contrôle lui-même l'empreinte** pendant le flux (`distribution_database.rs`:199-213).
4. **Pas de sdist téléchargé sans construction** : sous `--no-build`, le sdist n'est pas retenu et le paquet sans roue
   compatible est une erreur (`uv-lock/src/lock/mod.rs`:6845 et suivantes). Sans cette option, le sdist est construit, donc
   du code du paquet s'exécute.
5. **La racine est construite même sous `--no-build`** : un paquet éditable ou du projet échappe à la porte
   (`source/mod.rs`:2936-2946, `uv-installer/src/preparer.rs`:124-133). `--no-install-project`, `--no-install-workspace` et
   `--no-install-local` l'écartent de la liste (`uv-configuration/src/install_options.rs`).
6. **Une seule roue par paquet**, la meilleure pour la plateforme (`uv-lock/src/lock/mod.rs`:6722).

## 2. Ce que cela change

- **G3 ne tient pas** (« chaque fichier écrit par le binaire est contrôlé contre le verrou ») : closure n'a plus de fichier
  dont recalculer l'empreinte. Il ne resterait que la parole d'uv.
- **La forme `deps/pip` ne peut pas être refaite** depuis le cache d'uv, puisque les octets d'origine n'y sont plus.
- **Les sdists ne passent pas** par uv sans exécuter du code, ce que le propriétaire refuse.
- Les chapitres clos s'appuient sur un binaire qui laisse les octets du verrou, ou une forme que closure sait recontrôler
  (zips de yarn, `.crate`, cache de npm). uv ne laisse ni l'un ni l'autre.

## 3. Issues

| Issue | Qui télécharge | Contrôle par closure | Prix |
|---|---|---|---|
| **A. Maintenir** | roues par le vrai pip, sdists par closure | complet, fichier par fichier | pour un `uv.lock`, le binaire d'origine n'est pas uv : écart au principe, à accepter nommément |
| **B. Forme d'uv** | uv, dont le cache décompressé est livré tel quel | aucun sur les octets | une plateforme à la fois, aucun sdist, SBOM et consommateurs à refaire |
| **C. Refuser** `uv.lock` | personne | — | un type de Hermeto en moins ; contraire à « ne pas être bloqué » |

**Écartée** : un frontal local qui capterait ce qu'uv demande. closure ferait alors le vrai téléchargement et uv ne serait
qu'un figurant, soit la substitution que le propriétaire refuse. **Écarté aussi** : lancer uv, puis tout retélécharger.

**Penchant de session** : A, si la mesure UV-1 confirme la lecture. C'est déjà la règle validée du chapitre pip : le binaire
pour les roues, closure pour les sdists.

## 4. Mesures proposées, avec leurs prédictions

Binaire : uv 0.13.9 du magasin Nix. Banc seul, outil inchangé, donc aucun rejeu complet.

**Garde-fous de chaque lancement** : `env -i`, copie neuve du projet, `HOME`, `UV_CACHE_DIR` et environnement virtuel neufs,
`UV_PYTHON_DOWNLOADS=never` (sinon uv peut installer un Python), `UV_NO_CONFIG=1`, `--frozen`. Réseau ouvert vers PyPI pour
UV-1, UV-2 et UV-4 ; UV-3 sous `unshare -rn`.

| N° | Mesure | Prédiction | Réfutée si |
|---|---|---|---|
| **UV-1** | `uv-docker`, `uv sync --frozen --no-build --no-install-project` : sha256 de chaque fichier du cache, face aux 474 empreintes du verrou (43 sdists et 431 roues) | code 0 ; **aucune** empreinte commune ; aucun `.whl` ni `.tar.gz`. Témoin : une roue du verrou posée dans le cache est bien trouvée | une seule empreinte commune |
| **UV-2** | canari dans un backend de construction posé dans la copie du projet, sous `--no-build` | se déclenche sans `--no-install-project`, jamais avec | se déclenche avec l'option, ou ne se déclenche dans aucun cas |
| **UV-3** | verrou où un paquet n'a plus de roue, `--no-build`, cache vide, sans réseau | échec qui nomme ce paquet et `--no-build`, sans erreur de réseau | erreur de réseau, ou code 0 |
| **UV-4** | roues tirées en UV-1, comptées dans le cache | au plus une par paquet, donc au plus 43 sur 431 | plus de 43 |

**UV-1 départage le chapitre** : réfutée, elle rouvre une voie où uv télécharge et closure recontrôle. Tenue, elle ne laisse
que A, B et C. Les trois autres documentent le prix de B et le risque d'exécution.

## 5. Ce que ce chapitre ne fait pas

- **La façade `x-uv`** : son refus vient de la construction (réglages `UV_*`, verrou réécrit), pas de qui télécharge. C'est une
  décision distincte.
- **Les fichiers de réglage lus par uv** (`uv.toml`, `[tool.uv]` de `pyproject.toml`, présent dans `uv-sigstore`) : N.
- **poetry** : `poetry.lock` suit aujourd'hui le même chemin que `uv.lock` (roues par pip). Le binaire poetry n'est pas étudié.
- **Q7** : sous A, l'image de prefetch n'a pas besoin d'uv ; sous B, si.

## 6. Question au propriétaire

Mesurer UV-1 à UV-4 avec l'uv du magasin Nix avant de choisir entre A, B et C, ou passer à « Bilan et Q7 ».

## Décision, et précisions avant la mesure (relevé `date -u` juste après la réponse : 2026-12-22T23:21:36Z)

- **Décision du propriétaire** : « Mesurer uv (Reco.) ». Le chapitre uv est donc ouvert par lui, pour les mesures UV-1 à UV-4.
  Le choix entre A, B et C reste à poser après elles.
- **Script** : [banc/uv_binaire.sh](banc/uv_binaire.sh), et [banc/uv_cache.py](banc/uv_cache.py) pour comparer les fichiers aux
  empreintes. Prédictions de la section 4 inchangées.
- **Interpréteur** : Python 3.13.12 de mise, et non le Python 3.14 du système. Au verrou d'`uv-docker`, `httptools` 0.6.4,
  `pydantic-core` 2.33.2 et `uvloop` 0.21.0 n'ont pas de roue pour cp314 : sous `--no-build`, UV-1 échouerait pour une raison
  étrangère à la question. Lu dans les noms de roues, avant tout lancement.
- **UV-1** : la recherche porte aussi sur `HOME`, `TMPDIR` et l'environnement virtuel, et sur tout zip ou tar, même précédé
  d'autres octets (un `.http` qui embarquerait le corps).
- **UV-2** : le canari est écrit par un backend local (`backend-path`), sans dépendance de construction, donc sans hatchling.
- **UV-3** : le paquet est `click`. Témoin ajouté : le même lancement sans réseau, avec le verrou intact. **Prédiction** : il
  échoue, lui, sur une erreur de réseau.
- **Programmes lancés** : relevés par `strace` (`execve`), sans prédiction, sauf une : sous `--no-build
  --no-install-project`, uv ne lance que l'interpréteur (et ce que celui-ci lance).

## Mesures UV-1 à UV-4 (2026-12-22T23:22:37Z à 23:22:45Z, `banc/uv_binaire.sh` sur `b29fa14c`, journal `resultats/uv-binaire-1.txt`)

Les quatre prédictions et les deux ajouts sont tenus. Portée : uv 0.13.9, Python 3.13.12, Linux x86_64, projet `uv-docker`.

| N° | Mesuré |
|---|---|
| **UV-1** | code 0. **0 fichier** au sha256 du verrou (474 empreintes), sur 1 879 fichiers du cache et 1 898 de l'environnement virtuel ; `HOME` vide ; `TMPDIR` : un fichier de verrou vide. Aucun zip ni tar, même précédé d'autres octets. Témoin : la roue `click` posée sous un autre nom est trouvée |
| **UV-2** | sous `--no-build` seul, **le canari se déclenche** (`get_requires_for_build_editable`, lancé par le Python d'un environnement de construction) ; avec `--no-install-project`, il ne se déclenche pas et le code est 0 |
| **UV-3** | code 2, message qui nomme `click==8.3.0` et `--no-build`, en 0,07 s. Témoin (verrou intact, sans réseau) : erreur DNS après trois reprises |
| **UV-4** | 42 roues, une par paquet, sur 431 ; `colorama` n'est pas tiré (marqueur `win32`) |
| **Programmes** | sous `--no-build --no-install-project`, uv ne lance que l'interpréteur, une fois |

- **G3 est donc fausse pour uv** : closure ne peut recontrôler aucune roue contre le verrou. Le point 2 de la section 1 n'est
  plus seulement lu.
- **Prix de B, en plus** : l'ensemble dépend aussi de l'interpréteur présent au prefetch (cp313 sert les 43 paquets, cp314 en
  laisserait trois sans roue).
- **Rien n'est écrit hors du banc** (`find -newermt` depuis 23:22:30Z) : 0 fichier dans le Python de mise, `~/.local/share/uv`,
  `~/.config/uv` et `~/.local/bin` ; `~/.cache/uv` n'existe pas.
- **Reste N** : le téléchargement par uv de dépendances de construction hors du verrou (le canari n'en déclare aucune).

## Compléments, prédictions (avant `banc/uv_binaire2.sh`)

La voie A est l'état actuel, mais closure n'a **jamais été lancé** sur un `uv.lock` avec `--wheels`. La recommander demande de la
mesurer.

- **UV-5, empreinte contrôlée par uv** (section 1, point 3, lu) : un chiffre de l'empreinte de la roue `click` est changé dans
  une copie du verrou. **Prédiction** : code non nul, message d'empreinte qui nomme `click`, et `click` absent de
  l'environnement virtuel et des arbres du cache. Réfutée si le code est 0.
- **UV-6, voie A** : `closure fetch` avec `--wheels` sur `uv-docker`, binaire recompilé depuis le dépôt, pip 26 de mise par
  `CLOSURE_PYTHON`, sans `--cache`. D'après `retain` et `pypiFiles` (`before.go`), sans cible, toutes les roues du verrou sont
  prises. **Prédictions** :
  - le binaire a le sha256 du rejeu 41 (`e282a404…`) ;
  - code 0, aucun refus ; 431 roues et 43 sdists dans `deps/pip`, 570 crates ;
  - les 474 empreintes du verrou sont toutes présentes, et `deps/pip` n'a aucun autre fichier ;
  - 432 lancements de `python3` par closure (431 roues et une sonde) ;
  - sdists et crates identiques à la fermeture de l'oracle (`uv-docker/nous`) ;
  - sans `--wheels` : aucun lancement de `python3`, 0 roue, 43 sdists.
- **UV-7, commandes d'uv 0.13.9** : ni `uv --help` ni `uv pip --help` ne liste `download` (l'absence n'est lue qu'en 0.13.8).

## Compléments UV-5 à UV-7 (2026-12-22T23:25:57Z à 23:27:24Z, `banc/uv_binaire2.sh` sur `3bf74e02`, journal `resultats/uv-binaire-2.txt`)

Toutes les prédictions sont tenues.

- **UV-5** : code 1, « Hash mismatch for `click==8.3.0` » ; `click` n'est ni dans l'environnement ni dans les arbres du cache.
  uv contrôle donc bien l'empreinte d'une roue. Il reste que closure ne peut pas le vérifier après lui.
- **UV-6, voie A** (binaire `e282a404…`, celui du rejeu 41 ; pip 26.0.1) :
  - avec `--wheels` : code 0, 0 refus, **431 roues par le vrai pip et 43 sdists par closure** ; les 474 empreintes du verrou
    sont présentes, sans fichier de trop ; 432 lancements de `python3` ; 638 Mo en 77,6 s sous `strace` ;
  - sans `--wheels` : 43 sdists, aucun `python3`, 6,1 s ;
  - dans les deux cas, 43 sdists et 570 crates identiques à l'oracle ;
  - le reste « roues d'un `uv.lock` par pip (lu, non mesuré) » est donc levé pour `uv.lock`. Il demeure pour `poetry.lock`.
- **UV-7** : ni `uv` ni `uv pip` n'ont de commande `download` en 0.13.9.

## Ce que les mesures laissent au choix du propriétaire

| | A. Maintenir | B. Forme d'uv | C. Refuser |
|---|---|---|---|
| Roues d'`uv-docker` | 431, toutes plateformes | 42, pour une plateforme et un Python | 0 |
| Sdists | 43 | 0 | 0 |
| Fichiers recontrôlés par closure | 474 sur 474 | 0 | — |
| Code à écrire | aucun | forme de sortie, SBOM, pièce E | un refus |
| Écart au principe | le binaire des roues est pip, pas uv ; celui des sdists est closure | aucun pour les roues | aucun |

**Recommandation de session : A.** Son prix est l'écart nommé : pour un `uv.lock`, le binaire d'origine ne serait pas uv. Rien
n'est décidé.

## Décision du propriétaire (relevé `date -u` juste après la réponse : 2026-12-22T23:28:32Z)

**« Garder l'existant »** : issue A. Pour un `uv.lock`, closure télécharge les sdists et le vrai pip les roues (`--wheels`) ;
uv n'est pas lancé. La question nommait l'écart au principe (le binaire d'origine n'est pas uv). Aucun code ne change, donc
aucun rejeu. Le chapitre uv est clos, avec trois restes nommés :
- la façade refuse toujours `x-uv` (réglages `UV_*` et verrou réécrit non écrits) : décision distincte, non posée ;
- les roues d'un `poetry.lock` par pip restent non mesurées ;
- le commentaire de `internal/hermeto/input.go`:169 (« uv not measured: not installed on the bench host ») est périmé, à corriger avec le prochain
  changement de l'outil.
