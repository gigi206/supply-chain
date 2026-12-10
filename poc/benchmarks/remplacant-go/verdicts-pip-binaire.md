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

## Phase 3a : mandataire de banc, hors ligne (passage 2, 2026-12-10, 22:01:32Z → 22:11:13Z)

Script `banc/pip_binaire3.py` (sur `ec99a903`) ; journal [resultats/pip-binaire-4.txt](resultats/pip-binaire-4.txt) ; dossier
`~/.cache/supply-chain-argo-l3/remplacant-go/pip/phase3-2`. Copie **construite** du mandataire : 104 fichiers de captures pypi
égaux à leurs sommes, plus les 330 roues de `nous-roues` aux chemins des index capturés (liens physiques, empreintes égales).
Mandataire adressé par `localhost` (correction du passage 1, ci-dessous). Roue des témoins : `rfc8785-0.1.4-py3-none-any.whl`.

**Passage 1** (21:59:58Z, arrêté à la main ; journal [resultats/pip-binaire-3.txt](resultats/pip-binaire-3.txt), tronqué) : tous
les cas par le mandataire ont échoué avant toute demande, `ValueError: check_hostname requires server_hostname`, levée par
truststore (pip 26.0.1 et 25.1.1). Mandataire adressé par `https://127.0.0.1:18443`. Défaut du banc ; constat à nommer à la
conception (voir le cadrage, section 5).

| Id | Prédiction | Mesure | Verdict |
|---|---|---|---|
| PI-12 | canari écrit ; code 0 ; sdist écrit | code 0 ; `canari_backend-1.0.tar.gz` écrit ; canari `sdist-backend` écrit 2 fois ; python3.13 lancé 3 fois | **tenue** : `--only-binary=:all:` ne protège pas d'un sdist en référence directe |
| PI-13a | code ≠ 0, « requires a different Python » | code 1, `requires a different Python: 3.13.0 not in '<3.13'` | **tenue** |
| PI-13b | code 0, roue écrite | code 0, roue écrite, aucun canari | **tenue** |
| PI-13c | code 0, roue écrite | code 0, roue écrite, aucun canari | **tenue** |
| PI-14a | 330 sur 330 ; 330 + 330 demandes « juste » | **330 sur 330** ; 330 index et 330 fichiers, tous 200 « juste » ; 0 autre | **tenue** |
| PI-14b | 330 sur 330 ; 330 demandes de fichier « juste », 0 d'index | **330 sur 330** ; 330 fichiers, 200 « juste » ; 0 index | **tenue** |
| PI-14c | médiane ≤ 1,0 s (a) et ≤ 0,6 s (b) ; ≤ 6 min par variante | a : médiane 0,82 s, max 1,62 s, 329 s ; b : médiane 0,67 s, max 0,87 s, 223 s | a **tenue** ; b **écart** (médiane 0,67 s) ; bornes de 6 min **tenues** |
| PI-14d | python3.13 seul ; 0 écriture | `env` du dispositif et python3.13, 330 fois chacun ; 0 fichier sous les `HOME` ; 0 entrée modifiée sous le dossier de Python de mise | **tenue** |
| PI-15a | une demande de plus, `simple/pip/`, 404 ; code 0 | code 0 ; demandes : index, fichier, et `404 /repository/pypi-proxy/simple/pip/` | **tenue** |
| PI-15b | aucune demande de plus | une seule demande (le fichier) | **tenue** |
| PI-16a | canari keyring écrit ; code ≠ 0 | code 1 ; le `keyring` canari lancé **2 fois** (`get <URL d'index> canari-login-7f3a`, puis `get localhost:18443 canari-login-7f3a`) ; 2 réponses 401 | **tenue** |
| PI-16b | canari absent ; code ≠ 0 | code 1 ; 0 lancement ; une seule réponse 401 | **tenue** |
| PI-16c | canari absent ; code ≠ 0 | code 1 ; 0 lancement ; 2 réponses 401 (nouvel essai au nom seul) | **tenue** |
| PI-17a | code ≠ 0 ; « fausse » ; 0 occurrence | code 1 ; 1 demande « fausse » ; 0 occurrence de `Basic `, du login, des deux mots de passe, des base64 et de leurs débuts | **tenue** |
| PI-17b | mot de passe faux : 0 ; login : au moins 1 | code 1 ; login : **1** (`Looking in indexes: https://canari-login-7f3a:****@localhost:18443/…`) ; mot de passe faux et base64 : 0 | **tenue** |
| PI-17c | comme PI-17a | code 1 ; 0 occurrence des canaris ; `authoriz` : 1, dans `401 Client Error: Unauthorized for url` (texte de l'erreur, pas un en-tête) | **tenue** |
| PI-18a | code ≠ 0, erreur de certificat ; 0 demande | code 2 ; `CERTIFICATE_VERIFY_FAILED`, sous forme de trace d'exception non rattrapée ; 0 demande | **tenue** |
| PI-18b | code 0 (N, faible) | code 0, roue écrite, 1 demande « juste » | **tenue** |
| PI-19 | 26 sur 26 ; python3.14 seul | **26 sur 26** (pip 25.1.1) ; programmes : `env` et le lien `python3` du dossier neuf, 26 fois chacun ; 26 demandes « juste » ; 0 fichier sous les `HOME` | **tenue** |

### Ce que la phase 3a établit

- **Garde nécessaire** : pip prépare, donc exécute, un sdist donné en référence directe, même sous `--only-binary=:all:`
  (PI-12). closure ne devra lui donner que des roues.
- **Requires-Python** : `--ignore-requires-python` comme une version admise calculée font passer la roue (PI-13b, PI-13c). Sur
  le corpus, l'option fait passer les 330 roues, cryptography cp39 comprise (PI-14a, PI-14b).
- **Sous mandataire, les deux variantes donnent les 330 roues**, avec les identifiants d'un fichier netrc (`NETRC`, 0600, hors
  du `HOME`) lus par hôte :
  - a relit l'index à chaque invocation : 330 demandes d'index de plus, médiane 0,82 s ;
  - b ne demande que les fichiers : médiane 0,67 s.
- **Options à poser en ligne de commande**, chacune avec son témoin :
  - sans `--disable-pip-version-check`, pip demande `pip` à l'index (PI-15a) ;
  - sans `--no-input` ni `--keyring-provider disabled`, pip lance un exécutable `keyring` trouvé dans le `PATH` après un 401
    (PI-16a). L'une ou l'autre option suffit (PI-16b, PI-16c).
- **Identifiants** : par netrc, rien n'est écrit dans la sortie de pip, même sous `-v` (PI-17a, PI-17c). Dans l'URL d'index,
  le login est écrit, le mot de passe masqué (PI-17b).
- **TLS** : `SSL_CERT_FILE` ou `--cert` donnent l'autorité du mandataire (PI-14, PI-18b) ; sans elle, refus (PI-18a). truststore
  refuse un mandataire adressé par une adresse IP (passage 1).
- **pip 25.1.1 de Debian** se comporte comme pip 26.0.1 en variante b sur 26 roues ; avec un `PATH` réduit à un lien, il ne
  lance que l'interpréteur (PI-19).
- **Ce que la phase 3a ne couvre pas** : la forme des réponses du vrai Nexus pour les roues (copie construite ; recapture après
  le code) ; le réseau réel (phase 3b).

## Phase 3b : vrai PyPI, réseau ouvert, 26 roues (2026-12-10, 22:11:30Z → 22:12:09Z)

Script `banc/pip_binaire3b.py` (sur `ec99a903`) ; journal [resultats/pip-binaire-5.txt](resultats/pip-binaire-5.txt) ; dossier
`~/.cache/supply-chain-argo-l3/remplacant-go/pip/phase3b-1`. La plus petite roue de chaque exigence (26 roues, 11 597 992 octets
par variante).

| Id | Prédiction | Mesure | Verdict |
|---|---|---|---|
| PI-20a | 26 sur 26 | **26 sur 26**, empreintes égales à `nous-roues` | **tenue** |
| PI-20b | 26 sur 26 | **26 sur 26** | **tenue** |
| PI-20c | a : `pypi.org` et `files.pythonhosted.org` ; b : `files.pythonhosted.org` seul | a : les deux noms, dans les 26 invocations ; b : `files.pythonhosted.org` seul, dans les 26 | **tenue** |
| PI-20d | code ≠ 0, erreur de certificat (N) | **code 0**, roue écrite | **fausse** (cause ci-dessous) |
| PI-20e | b plus rapide que a par invocation | médianes égales (0,72 s) ; max 1,22 s (a) et 0,92 s (b) ; totaux 19,5 s (a) et 18,3 s (b) | **fausse** sur la médiane ; écart faible sur les totaux |
| PI-20f | python3.13 seul ; 0 écriture | `env` et python3.13, 26 fois chacun par variante ; 0 fichier sous les `HOME` ; 0 entrée modifiée sous le dossier de Python de mise | **tenue** |

**Cause de PI-20d (lue, puis relevée)** : truststore (`pip/_vendor/truststore/_openssl.py`:25-46) appelle
`set_default_verify_paths()`, qui charge le fichier de `SSL_CERT_FILE` **et** le dossier par défaut d'OpenSSL. Relevé sous
`env -i` pour le Python de mise : `capath='/etc/ssl/certs'`. Les racines du système restent donc admises ; `SSL_CERT_FILE`
**ajoute** l'autorité du banc (PI-14), il ne remplace rien. C'est l'inverse de pnpm (PT16 : seules racines), et le même
résultat que Hermeto au PB-T1 (code 0).

### Ce que la phase 3b établit

- Sur le vrai PyPI, les deux variantes donnent les roues justes ; la variante b ne parle qu'à l'hôte des fichiers.
- Sur cet échantillon de petites roues, le surcoût de la variante a (lecture de l'index) ne se voit pas dans la médiane. Il se
  voit sous mandataire (0,82 s contre 0,67 s, PI-14c) et dans le nombre de demandes (une d'index par roue).
- Le surcoût total de pip est d'environ 0,7 s par roue, téléchargement compris, sur ce réseau.
- `SSL_CERT_FILE` n'isole pas pip des racines du système : un mandataire signé par une autorité privée est admis en plus des
  racines publiques, pas à leur place.
