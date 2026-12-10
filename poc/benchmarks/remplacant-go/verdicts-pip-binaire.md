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
