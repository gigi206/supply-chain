# pip téléchargé par le vrai pip : verdicts

Prédictions : [cadrage-pip-binaire.md](cadrage-pip-binaire.md) (commit `6839822b`, avant tout script).

## Phase 1 : mesures sans réseau (2026-12-10, 21:37:26Z → 21:37:54Z)

Script `banc/pip_binaire1.sh`, générateur `banc/pip_canaris.py` ; journal [resultats/pip-binaire-1.txt](resultats/pip-binaire-1.txt) ;
dossier de travail `~/.cache/supply-chain-argo-l3/remplacant-go/pip/phase1-1`. pip 26.0.1 sous Python 3.13.12 (mise),
pip 25.1.1 sous Python 3.14.4 (`/usr/bin/python3`).

| Id | Prédiction | Mesure | Verdict |
|---|---|---|---|
| PI-1 | canari écrit ; code 0 ; sdist écrit ; python plus d'une fois | code 0 ; sdist écrit ; canari `sdist-backend` **écrit deux fois** ; python3.13 lancé 3 fois (pip, puis `get_requires_for_build_wheel` et `prepare_metadata_for_build_wheel`, chacun dans son processus) | **tenue** |
| PI-2 | canari écrit ; code 0 | code 0 ; canari écrit une fois ; python3.13 lancé 2 fois | **tenue** |
| PI-3 | code ≠ 0 ; canari absent ; sortie vide | code 1 ; canari absent ; sortie vide. pip a lancé un **second pip** (`install --prefix … --no-index --find-links …`) pour installer setuptools, en vain | **tenue** pour le canari ; **écart** sur PI-8 (ci-dessous) |
| PI-4 | code 0 ; roue écrite ; canari absent ; python3.13, plus au plus `lsb_release` et `uname` | code 0 ; roue écrite ; aucun canari (ni import, ni `.pth`) ; programmes lancés : python3.13, `lsb_release`, `uname`, et **`getopt`, `cut` (×2), `tr` (×3)** | **écart** : `lsb_release` est un script shell (`file /usr/bin/lsb_release`), qui lance lui-même `getopt`, `cut` et `tr`. Ce sont des programmes de l'hôte, pas du code du paquet |
| PI-4b | code ≠ 0 ; canari absent ; sortie vide | code 1 (`Could not find a version that satisfies the requirement`) ; canari absent ; sortie vide | **tenue** |
| PI-5 | un seul fichier, cp313 x86_64 | `canari_plat-1.0-cp313-cp313-manylinux_2_17_x86_64.whl` seul | **tenue** |
| PI-6 | un seul fichier, aarch64 | `…-manylinux_2_17_aarch64.whl` seul | **tenue** |
| PI-7a | code ≠ 0 | code 3 (`Could not find an activated virtualenv (required).`) | **tenue** (témoin) |
| PI-7b | code 0 | code 0, roue écrite | **tenue** |
| PI-7c | code 0 | code 0, roue écrite | **tenue** |
| PI-7d | code ≠ 0 | code 3 | **tenue** (témoin) |
| PI-7e | code 0 | code 0, roue écrite | **tenue** |
| PI-7f | code 0 | code 0, roue écrite | **tenue** |
| PI-8 | 0 fichier sous chaque `HOME` ; 0 sous le dossier de Python de mise | `HOME` : 0 dans les 18 cas. Dossier de Python de mise : 0 dans 17 cas ; **414 entrées dans PI-3**, dont 318 fichiers `.pyc` (`pip/_vendor` 238 entrées, `pip/_internal` 158, et quelques modules de la bibliothèque standard) | **écart** : le second pip de PI-3 est lancé par pip **sans `-I` ni `-B`**, et écrit son code compilé dans le dossier d'installation. Liste gardée dans `phase1-1/PI-3/mise-ecrits.txt` (hors git) |
| PI-9 | PI-4 comme 26.0.1 ; PI-5 : `py3-none-any` | PI-9-4 : code 0, roue écrite, aucun canari ; PI-9-5 : `canari_plat-1.0-py3-none-any.whl` seul | **tenue** |
| PI-10a | roue cp39 | `canari_abi3-1.0-cp39-abi3-manylinux2014_x86_64.whl` seul | **tenue** |
| PI-10b | roue cp311 | `…-cp311-abi3-…` seul | **tenue** |
| PI-10c | roue cp39 (référence directe) | `…-cp39-abi3-…` seul | **tenue** |

### Ce que la phase 1 établit

- **PI-D1 est mesuré** : `pip download` d'un sdist exécute le code du paquet. Le backend interne a écrit son canari, avec
  isolement (PI-1) comme sans (PI-2), sous `--no-deps --require-hashes`, et avant que le fichier soit écrit. Un sdist ne passe
  donc pas par `pip download` sans exécution ; c'est hors de la règle du propriétaire.
- **PI-3 n'est pas une voie sûre** : l'échec vient seulement de l'absence de setuptools dans l'index local. Et même en
  échec, pip a lancé un second pip, qui a écrit dans le dossier d'installation de Python.
- **Roues** : aucun code du paquet exécuté (PI-4, PI-9-4). pip lance pourtant des programmes de l'hôte pour son User-Agent :
  `lsb_release`, avec les `getopt`, `cut` et `tr` de ce script, et `uname`. Avec un `PATH` réduit au seul interpréteur, ils
  ne seraient pas trouvés (N, mesuré en phase 2).
- **Une roue précise peut être demandée à pip** : par étiquettes forcées (PI-6, PI-10a, PI-10b) ou par référence directe
  (PI-10c), y compris dans le cas de deux roues `abi3` sur la même plateforme.
- **Configuration** : `--isolated` coupe la configuration de l'utilisateur (PI-7b) et les variables (PI-7e) ;
  `PIP_CONFIG_FILE=/dev/null` coupe les fichiers (PI-7c). Les deux témoins refusent (PI-7a, PI-7d).
- **Effet de bord à nommer** : 318 fichiers `.pyc` (et leurs dossiers `__pycache__`) ont été créés par PI-3 dans
  `~/.local/share/mise/installs/python/3.13.12/lib/python3.13/`. Ce sont des caches que Python recrée de lui-même ; ils ne
  sont pas effacés sans l'accord du propriétaire.

## Phase 2 : les 330 roues réelles de `pip-sigstore`, sans réseau (2026-12-10, 21:40:25Z → 21:43:58Z ; complément 21:44:25Z → 21:44:43Z)

Script `banc/pip_binaire2.py` ; journaux [resultats/pip-binaire-2.txt](resultats/pip-binaire-2.txt) et
[resultats/pip-binaire-2f.txt](resultats/pip-binaire-2f.txt) ; dossiers `~/.cache/supply-chain-argo-l3/remplacant-go/pip/phase2-1`
et `phase2-f`. Index local : copie en lecture seule des 356 fichiers de `nous-roues/deps/pip`.

| Id | Prédiction | Mesure | Verdict |
|---|---|---|---|
| PI-11a | 330 sur 330 ; échecs éventuels sur pp ou graalpy | **317 sur 330**. Les 13 échecs sont les roues `cryptography-50.0.2-cp39-abi3-*` : `Package 'cryptography' requires a different Python: 3.9.0 not in '!=3.9.0,!=3.9.1,>=3.9'`. Les 18 roues pp et les 7 graalpy sont justes | **écart** : la version forcée par le banc (`3.9`, lue 3.9.0 par pip) est exclue par le `Requires-Python` de la roue ; l'échec ne porte pas sur l'étiquette d'interpréteur |
| PI-11b | 330 sur 330 | **317 sur 330**, mêmes 13 échecs, même message | **écart**, même cause |
| PI-11c | 0,8 à 2 s par invocation ; au plus 11 min par variante | médiane 0,30 s (a) et 0,31 s (b), max 0,40 et 0,55 s ; 102 s et 107 s par variante | borne de 11 min **tenue** ; fourchette par invocation **fausse**, plus rapide que prévu |
| PI-11d | python3.13 seul | `env` (celui du dispositif) et python3.13, 330 fois chacun ; ni `lsb_release` ni `uname` | **tenue** |
| PI-11e | 0 écriture | 0 fichier sous les `HOME` ; 0 entrée modifiée sous le dossier de Python de mise | **tenue** |
| PI-11f | les 13 roues `cp39-abi3` avec `--python-version 3.9.2` : 13 sur 13 par variante | le filtre `cp39-abi3` a retenu **25** roues (les 13 de cryptography, et 12 autres déjà justes en PI-11a et PI-11b) : **25 sur 25** dans chaque variante ; python3.13 seul ; 0 écriture | **tenue** (sur un ensemble plus large que prévu) |

### Ce que la phase 2 établit

- Sur le corpus, **chaque roue du verrou peut être téléchargée par le vrai pip, une invocation par roue**, avec ses
  étiquettes forcées (a) ou par référence directe (b) :
  - 317 roues avec la version mineure seule ;
  - les 13 autres avec une version de correctif admise par le `Requires-Python` de la roue (PI-11f).
- Le choix de `--python-version` appartient donc au code qui lance pip. Il doit respecter le `Requires-Python` de chaque fichier
  (lu dans l'index, champ `requires-python` de l'API JSON, N).
- **Coût** : environ 0,3 s par roue sans réseau, soit environ 100 s pour les 330 roues de `pip-sigstore`, hors temps de
  téléchargement.
- Sans `/usr/bin` dans le `PATH`, pip ne lance que l'interpréteur. Rien n'est écrit sous les `HOME` ni sous le dossier de Python de mise (seuls endroits relevés hors de la sortie).
- **Ce que la phase 2 ne couvre pas** :
  - un vrai index (PyPI ou mandataire), et le réseau : N ;
  - les sdists, que PI-D1 laisse hors de pip dans tous les cas ;
  - les verrous `pip-git` (dépendance git) et les fichiers `requirements-build.txt`.
