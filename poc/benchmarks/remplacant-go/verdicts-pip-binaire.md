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
`~/.cache/supply-chain-argo-l3/remplacant-go/pip/phase3-2` (effacé après les verdicts, comme `phase3-1`). Copie **construite** du mandataire : 104 fichiers de captures pypi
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
| PI-14c | médiane ≤ 1,0 s (a) et ≤ 0,6 s (b) ; ≤ 6 min par variante | a : médiane 0,82 s, max 1,62 s, 329 s ; b : médiane 0,67 s, max 0,87 s, 223 s | a **tenue** ; b **écart** (médiane 0,67 s) ; bornes de 6 min **tenues**. Durées au pas de 0,05 s du harnais (`timeout`), cause relue en phase 3c |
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
- **Identifiants** : par netrc, rien n'est écrit dans la sortie de pip sous `-v` (PI-17a, PI-17c ; journaux courts, l'échec
  venant tôt ; `-vv` non mesuré). Dans l'URL d'index,
  le login est écrit, le mot de passe masqué (PI-17b).
- **TLS** : `SSL_CERT_FILE` ou `--cert` donnent l'autorité du mandataire (PI-14, PI-18b) ; sans elle, refus (PI-18a). truststore
  refuse un mandataire adressé par une adresse IP (passage 1).
- **pip 25.1.1 de Debian** se comporte comme pip 26.0.1 en variante b sur 26 roues ; avec un `PATH` réduit à un lien, il ne
  lance que l'interpréteur (PI-19).
- **Ce que la phase 3a ne couvre pas** : la forme des réponses du vrai Nexus pour les roues (copie construite ; recapture après
  le code) ; le réseau réel (phase 3b).

## Phase 3b : vrai PyPI, réseau ouvert, 26 roues (2026-12-10, 22:11:30Z → 22:12:09Z)

Script `banc/pip_binaire3b.py` (sur `ec99a903`) ; journal [resultats/pip-binaire-5.txt](resultats/pip-binaire-5.txt) ; dossier
`~/.cache/supply-chain-argo-l3/remplacant-go/pip/phase3b-1` (effacé après les verdicts). La plus petite roue de chaque exigence (26 roues, 11 597 992 octets
par variante).

| Id | Prédiction | Mesure | Verdict |
|---|---|---|---|
| PI-20a | 26 sur 26 | **26 sur 26**, empreintes égales à `nous-roues` | **tenue** |
| PI-20b | 26 sur 26 | **26 sur 26** | **tenue** |
| PI-20c | a : `pypi.org` et `files.pythonhosted.org` ; b : `files.pythonhosted.org` seul | a : les deux noms, dans les 26 invocations ; b : `files.pythonhosted.org` seul, dans les 26 | **tenue** |
| PI-20d | code ≠ 0, erreur de certificat (N) | **code 0**, roue écrite | **fausse** (cause ci-dessous) |
| PI-20e | b plus rapide que a par invocation | médianes égales (0,72 s) ; max 1,22 s (a) et 0,92 s (b) ; totaux 19,5 s (a) et 18,3 s (b) | **non départagée** : durées au pas de 0,05 s du harnais (cadrage, phase 3c) ; écart faible sur les totaux |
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
- La durée d'une invocation de pip est d'environ 0,7 s par roue, téléchargement compris, sur ce réseau. Ce n'est pas un
  surcoût : le client de closure n'a pas été mesuré sur ces 26 roues.
- `SSL_CERT_FILE` n'isole pas pip des racines du système : un mandataire signé par une autorité privée est admis en plus des
  racines publiques, pas à leur place.

## Phase 3c : altération, liens, redirections, marqueur, `--cert`, durées (2026-12-10, 22:16:58Z → 22:18:04Z)

Script `banc/pip_binaire3c.py` (sur `1aac9447`) ; journal [resultats/pip-binaire-6.txt](resultats/pip-binaire-6.txt) ; dossier
`~/.cache/supply-chain-argo-l3/remplacant-go/pip/phase3c-1` (effacé après les verdicts). Copie du mandataire : captures pypi
égales à leurs sommes, plus une **copie** de `rfc8785-0.1.4-py3-none-any.whl` ; un mandataire relancé par cas.

| Id | Prédiction | Mesure | Verdict |
|---|---|---|---|
| PI-21a | code ≠ 0, « DO NOT MATCH THE HASHES » ; sortie vide | code 1, message présent, sortie vide | **tenue** |
| PI-21b | idem | code 1, message présent, sortie vide | **tenue** |
| PI-22 | pip suit le lien hors du préfixe, avec les identifiants ; 404 ; code ≠ 0 | demandes : index, puis `404 /repository/hors/packages/…` **« juste »** ; code 1 | **tenue** : pip n'a aucune porte de préfixe, et envoie les identifiants hors du préfixe |
| PI-23a | 302 puis 200 `/hors-prefixe/…`, « juste » ; code 0 | 302 puis 200 `/hors-prefixe/…`, les deux « juste » ; roue juste | **tenue** |
| PI-23b | idem, variante a | index, 302, 200 `/hors-prefixe/…`, tous « juste » ; roue juste | **tenue** |
| PI-24 | 302 sur 18443, puis 200 sur 18444 « juste » ; code 0 | 302 sur 18443 ; **200 sur 18444 « juste »** ; roue juste | **tenue** : les identifiants partent vers un autre port du même hôte |
| PI-25 | code 0, sortie vide, « Ignoring », 0 demande | code 0 ; sortie vide ; `Ignoring rfc8785: markers 'sys_platform == "win32"' don't match your environment` ; 0 demande | **tenue** : un code 0 sans fichier |
| PI-26a | code 2, même `ValueError` ; 0 demande | code 2, `ValueError: check_hostname requires server_hostname` ; 0 demande | **tenue** : `--cert` ne lève pas la limite des adresses IP |
| PI-26b | code 0, roue juste (N, faible) | code 1 ; la connexion TLS passe (une demande reçue), mais **« sans »** identifiants, 401 | **fausse** sur le code : le netrc du banc porte `machine localhost`, pas `127.0.0.1` (défaut du banc). La partie TLS est établie : `--use-deprecated=legacy-certs` accepte l'adresse IP |
| PI-26c | code 0 | code 0, roue écrite (PyPI avec `--cert` sur la seule autorité du banc) | **tenue** : `--cert` s'ajoute aux racines du système |
| PI-27 | (2) − (1) ≤ 0,05 s ; l'écart de 0,30 s entre (1) et (3), porté par une option ; si (1) dure déjà 0,6 s, cause hors des options | (1) médiane 0,683 s ; (2) 0,715 s, valeurs au pas de 0,05 s (0,665 et 0,715 répétés) ; (3) 0,629 s ; chaque option seule : de 0,611 à 0,644 s ; (3) dans l'espace de noms du harnais : 0,645 s | (2) − (1) **tenue** (0,032 s) ; écart attendu entre (1) et (3) **faux** : (1) dure déjà 0,68 s, aucune option n'en porte. Cause du doublement depuis la phase 2 (0,30 s à 21:40Z) : **N**. Charge relevée à 22:17Z : moyenne 2,2, des VM qemu actives |

### Ce que la phase 3c établit

- **Intégrité** : pip refuse une roue altérée dans les deux variantes (PI-21). Le contenu reste garanti par l'empreinte.
- **Portes perdues sous pip** (les deux variantes, pour le téléchargement des fichiers) :
  - pip suit une redirection hors du préfixe du mandataire (PI-23), et vers un autre port du même hôte en y envoyant les
    identifiants du netrc (PI-24) ;
  - en variante a, pip suit aussi un lien d'index hors du préfixe, identifiants compris (PI-22). En b, les liens sont lus par
    closure, dont les portes de préfixe restent en place.
- **Marqueurs** : en variante a, une exigence dont le marqueur est faux sur l'hôte rend un code 0 sans fichier (PI-25).
  closure devrait le détecter (sortie vide). En b, closure écrit la ligne sans marqueur.
- **TLS** : `SSL_CERT_FILE` comme `--cert` s'ajoutent aux racines du système (PI-20d, PI-26c). Sous truststore, un mandataire
  adressé par une adresse IP est refusé, `--cert` ou non (PI-26a) ; `--use-deprecated=legacy-certs` passe le TLS (PI-26b).
- **Durées** : les options de la phase 3 ne coûtent rien de mesurable ; le `timeout` du harnais arrondit au pas de 0,05 s. Les
  durées absolues ont doublé depuis la phase 2 sans cause établie : seules les comparaisons faites dans un même passage valent
  (a contre b, PI-14c).

## Code et essai (code `74dc4614` ; essai 2026-12-10T22:45:44Z à 22:46:55Z, `banc/pip_essai.sh` sur `c9697b81`, journal `resultats/pip-essai-1.txt`)

| Id | Prédiction | Mesure | Verdict |
|---|---|---|---|
| tests go | 19 paquets ok | 19 paquets ok ; le test de la garde échoue sous mutation (garde coupée : 3 lancements au lieu de 1) | **tenue** |
| essai, code et refus | code 0, 0 refus | code 0 en 66 s, 0 refus | **tenue** |
| essai, fichiers | 330 roues par pip, 26 sdists par le client ; `closure.json` égal à `nous-roues/fermeture.json` traduit | 537 fichiers, dont 356 sous `pip/` (330 roues) ; `closure.json` égal octet pour octet ; `deps/` égaux (537) | **tenue** |
| essai, invocations | 330 (hors sonde) ; au plus 10 min | 331 lancements du lien `python3`, sonde comprise ; 66 s en tout | **tenue** |
| essai, programmes | hors git : `python3.13` seul ; ni `lsb_release`, ni `uname`, ni `rustc`, ni `keyring` | lancés : closure 1, `python3` 331, git 9, `git-remote-https` 1 ; `lsb_release` et `uname` tentés 330 fois chacun, **introuvables** (execve en échec) | **tenue** |
| essai, écritures | 0 sous le dossier de Python de mise | 0 entrée modifiée ; `tmp-pip` retiré de la sortie | **tenue** |

**Relevé corrigé après le passage** : le banc comptait 277 lancements de `python3`. Les 54 manquants étaient des lignes
`execve(…) <unfinished ...>` de strace, que des processus parallèles coupent en deux, et que l'analyseur ne lisait pas. Les deux
nombres de la ligne « programmes » viennent du même `strace.txt`, relu en suivant ces lignes ; l'analyseur de `pip_essai.sh` est
corrigé pour les passages suivants.

## Témoins PW0 à PW15 (`banc/pip_temoins.py`, binaire de l'essai `c669dd19…`)

- **Passage 1** (2026-12-10T22:50Z) : lancé par la cale de mise au lieu de `/usr/bin/python3`, arrêté à la main à 22:50:40Z avant
  toute ligne de résultat ; aucun processus survivant ; dossier effacé (copie sans lien physique), journal vide retiré.
- **Passage 2** : 22:50:49Z à 22:52:45Z, sur `153bf788`, journal `resultats/pip-temoins-2.txt`.
- **Passage 3** : 22:53:24Z à 22:55:27Z, sur `09745cfc` (faux `python3` de PW11 réécrit), journal `resultats/pip-temoins-3.txt`.
  Identique au passage 2, sauf PW11 et les comptes de PW10.

| Id | Prédiction | Mesure (passage 3, sauf mention) | Verdict |
|---|---|---|---|
| PW0 | cale de mise : roues refusées, pip non lancé, sdist écrit | « …/shims/python3 leads to …/mise, which is not a python3 binary (mise shim?) » ; sdist écrit ; aucune demande de roue | **tenue** |
| PW1 | `CLOSURE_PYTHON` relatif refusé | « CLOSURE_PYTHON is not an absolute path » | **tenue** |
| PW2 | pip 25.1.1 refusé | « only pip 26 is admitted (measured: 26.0.1): pip 25.1.1 from /usr/lib/python3/dist-packages/pip (python 3.14) » | **tenue** |
| PW3 | code 0 ; `deps/pip` égal à l'essai (356) ; URL sous le préfixe des fichiers ; 330 roues « juste » | code 0 en 48 s ; `deps/pip` égal (356) ; 330 URL sous le préfixe ; journal : 330 roues, 26 index, 26 sdists, 181 crates, toutes « juste » | **tenue** |
| PW4a | refus du client à l'index ; 0 lancement de pip | code 1 ; une demande, `401 index fausse` ; 0 lancement de `python3` | **tenue** |
| PW4b | 1 seule demande de roue (401) ; 329 roues refusées par la garde | 1 demande de roue (401, « juste ») ; 329 roues « not run with the proxy credentials, after the failure of cffi-…s390x….whl » ; les sdists aussi refusés par le client (401 sur le premier, puis plus d'envoi avec identifiants) | **tenue** |
| PW5 | mot de passe limite : code 0, demandes « juste » | code 0 ; index, sdist et roue « juste » | **tenue** : l'échappement du netrc est lu par Python comme écrit |
| PW6 | retour à la ligne : refus avant pip ; valeur absente | code 1 ; pip non lancé ; valeur absente des sorties (0 occurrence) ; **mais une demande `401 index fausse`** : le client de closure envoie l'en-tête avant que la porte du netrc soit atteinte | **tenue sur pip, écart nommé** : la valeur part une fois au mandataire, dans l'en-tête du client de closure (règle des identifiants du chapitre « mandataires », inchangée) |
| PW7 | index menteur : le sdist au client, écrit sans exécution ; canari absent | code 0 ; `pip/canari_backend-1.0.tar.gz` écrit ; 0 roue ; canari absent | **tenue** |
| PW8 | `%0A` : refus avant pip | « unreadable wheel name 'rfc8785-0.1.4-py3-none-any.whl\n--pre x.whl' » ; sdist écrit | **tenue** |
| PW9 | mandataire par adresse IP : roues refusées, 0 demande de roue, sdists écrits | « a wheel host given by an IP address is refused » ; index et sdist demandés, aucune roue | **tenue** |
| PW10 | roue altérée refusée (« DO NOT MATCH THE HASHES ») ; la garde arrête la suite | refus de rfc8785 par pip (« Expected sha256 520d… Got 6709… ») ; garde : 2 roues refusées au passage 3 (1 au passage 2), 327 écrites (328) : la roue altérée a échoué tard, les autres étaient déjà passées | **tenue** ; comptes selon l'ordre (N) |
| PW11 | faux `python3` qui altère : « sha256 digest mismatch » | passage 2 : **défaut du banc**, « sed: not found » (le `PATH` de pip ne tient que le lien) ; passage 3 : « sha256 digest mismatch » | **tenue** (passage 3) |
| PW12 | canaris de l'appelant sans effet ; keyring absent ; lien `python3` seul | code 0 ; demandes « juste » (le `~/.netrc` faux n'est pas lu) ; canari keyring 0 ; lancés : closure 1, `python3` 2 (sonde et roue) ; `lsb_release` et `uname` tentés, introuvables | **tenue** |
| PW13 | redirection vers un autre nom : pip suit, code 0 ; seconde demande « sans » | code 0 ; `302 roue juste` sur 18443, puis `200 roue sans` sur `<nom>:18444` | **tenue** : vers un autre hôte, pip suit sans y porter les identifiants |
| PW14 | entrée `url` hors de la liste revue : refus avant pip | « URL outside the reviewed list » ; 0 lancement de `python3` | **tenue** |
| PW15 | sans `--wheels` : 0 lancement de pip ; 26 sdists | code 0 ; 26 sdists, 0 roue ; 0 lancement de `python3` | **tenue** |
| écritures | 0 sous le dossier de Python de mise | 0 entrée modifiée (passages 2 et 3) | **tenue** |

## Rejeu 36 (`banc/rejeu_final.sh` sur `3ec6a197`, 2026-12-10T22:56:06Z → 23:55:25Z, code 0)

Binaire `c669dd19…`, celui de l'essai et des témoins. `python3` de closure :
`~/.local/share/mise/installs/python/3.13.12/bin/python3`, pip 26.0.1.

Journal : [resultats/rejeu-final-36.log](resultats/rejeu-final-36.log). Il est comparé ligne à ligne au rejeu 35, dates, durées
et chemins temporaires neutralisés : 119 lignes diffèrent, toutes classées ci-dessous. Sortie entière des témoins pip :
[resultats/pip-temoins-36.txt](resultats/pip-temoins-36.txt).

### Verdicts des prédictions (cadrage-pip-binaire.md, « Prédictions du rejeu complet (rejeu 36) »)

| Banc | Prédiction | Rejeu 36 |
|---|---|---|
| `PATH` du rejeu | Python de mise en tête ; les bancs en Python inchangés | **tenue** : ligne « python3 de closure (pip) : …/3.13.12/bin/python3 ; pip 26.0.1 » ; aucune sortie de banc en Python changée hors pip |
| tests go | 19 paquets ok | **tenue** |
| `diff_fermetures.py` | 43 sur 43 ; `pip-git` : flit_core téléchargé par pip ; `closure.json` et `deps/` égaux (2 fichiers) | **tenue** : 43 sur 43, écarts `[]` ; `pip-git` : 2 fichiers, 291 354 octets des deux côtés (closure 1,6 s, oracle 0,7 s). Le banc ne garde pas le journal de closure ; il a été relevé après coup, même binaire et même commande (2026-12-10T23:56:47Z, [resultats/pip-git-releve-36.txt](resultats/pip-git-releve-36.txt)) : « wheels downloaded by the real pip (pip 26.0.1 …) » ; `closure.json` identique à celui du rejeu (`cmp`), `deps/` identiques (`diff -r`) : `pip/flit_core-3.12.0-py3-none-any.whl` et l'archive git |
| `pieces_e.sh` pip | `pip-git` installé | **tenue** : « Successfully installed itsdangerous-2.2.0 » |
| mandataires, Konflux, `local_racine.sh`, `pipfile_formes.sh`, `local_dev.py` | inchangés (sdists seulement) | **tenue** : lignes pip identiques au rejeu 35 (X1 : 206 fichiers marqués, 26 URL vers le mandataire ; MT-base et MT-juste pip : 233 demandes ; pipfile ; file-pypi) |
| `pip_temoins.py` | PW0 à PW15 comme prédit | **tenue** : lignes PW identiques au passage 3, durées à part ; dossier de Python de mise : 0 entrée modifiée |
| reste | identique au rejeu 35, aux écarts connus près | **tenue** : écarts classés ci-dessous |

### Écarts face au rejeu 35, hors pip

- **MT-fetch-0** : codes 2 et 2, « DIFFÉRENT », au rejeu 35 ; ici codes 0 et 0, « égal (10 525 fichiers, égal de pnpm) ».
  C'est attendu : le banc a été corrigé après le rejeu 35 (`60db6e6d`, magasin du système plus l'autorité du banc), et le
  second passage 35b le montrait déjà.
- **Comptes liés à l'ordre d'arrivée**, déjà nommés N au rejeu 35 ; leurs verdicts ne changent pas (raisons qui nomment
  l'archive et 403, aucune n'accuse les identifiants) :
  - MT-403 bundler : 7 → 12 demandes « 200 », et 78 → 73 refus qui nomment l'archive ;
  - MT-403 pnpm : 308 → 105 demandes « 200 », et 0 → 4 demandes après le 403 ;
  - MT-sans pnpm : 2 → 3 demandes « sans », comme MT-faux au passage 35b ;
  - X5 pnpm-altere : 511 → 501 demandes servies.
- **yarn, E1 par le vrai registre** : connexions au port 443, 73 → 46, pour 46 résolutions DNS dans les deux rejeux (rejeux 33
  et 34 : 50 et 52). Mêmes noms, aucune adresse hors de `registry.yarnpkg.com`. Variation du réseau, cause N.
- **Image `node:24` absente de docker au départ** : le `docker run` des pièces E (yarn 1) l'a tirée de Docker Hub (« Unable to
  find image 'node:24' locally »).
  - Image tirée : digest `sha256:2eff7bfe…`, image `39c2dd42…`, créée 2026-12-09T17:25:06Z.
  - Les bancs (`pieces_e.sh`, `konflux_e2e.sh`, `konflux_generic.sh`) nomment l'image par étiquette, pas par digest. C'est un
    prix des bancs, pas de l'outil.
  - Cause de l'absence : non relevée. Les événements de docker en mémoire ne remontent qu'à la fin du rejeu 36. Le journal de
    `dockerd` (niveau info), entre la fin du rejeu 35 et le début du 36, ne nomme aucun retrait. Aucune commande `docker rmi`
    ou `prune` dans les sessions de `~/.claude/projects` (seulement des `podman … image prune` du 06/12, sur d'autres
    stockages). Relevé 2026-12-10T23:59:54Z : 4 images docker. L'image Nexus de podman, épinglée par digest, est présente.
  - Résultats inchangés : 51 paquets installés, témoin refusé.
- **Lignes neuves ou propres au binaire** :
  - en-tête : commit, binaire `c669dd19…` (et YF0, qui le nomme), ligne `python3 de closure (pip)` ;
  - `code 0` final : ajouté par la commande de lancement du rejeu 36 ;
  - `PT16` : premier rejeu complet qui le porte (ajouté après le rejeu 35, joué seul au passage 35b) ; « refus, UnknownIssuer »,
    comme au passage 35b ;
  - PW0 à PW15 : table ci-dessus.
- **Fins de messages tronqués de pnpm et de yarn** : X5 pnpm-altere, X5 pnpm-sans-repli, MT-sans yarn, MT-faux yarn. Le
  banc coupe la raison à une longueur fixe, et la sortie de pnpm ou de yarn qui précède varie d'un passage à l'autre. Codes,
  comptes de demandes et verdicts inchangés.
- **Comme aux rejeux précédents** :
  - sources de banc recréées : commits `59a4cce` → `9160f17` et `5ee907f` → `9215143`, `vcs_url` de c2 ;
  - durées, chemins temporaires, horodatages de Hermeto et de la façade ;
  - paquet nommé par Hermeto pnpm (`devlib` ou `prodlib`), qui alterne d'un rejeu à l'autre depuis le rejeu 30.

## Recapture du vrai Nexus avec les roues (2026-12-11T00:04:52Z → 00:09:04Z, `banc/nexus_capture_pip.sh` sur `b6c295ae`, code 0)

Dispositif et prédictions : cadrage-pip-binaire.md, « Recapture du vrai Nexus avec les roues » (`fd12f500`).

- Nexus 3.94.0 neuf (`docker.io/sonatype/nexus3@sha256:2f5fe227…`). Binaire `c669dd19…`, pip 26.0.1.
- Journal : [resultats/nexus-capture-pip-1.txt](resultats/nexus-capture-pip-1.txt).
- Captures, 1 126 fichiers et 666 Mo chacune :
  - `nexus/captures-pip-roues-anonyme`, manifeste [banc/nexus-captures-pip-roues-anonyme.sha256](banc/nexus-captures-pip-roues-anonyme.sha256) ;
  - `nexus/captures-pip-roues-auth`, manifeste [banc/nexus-captures-pip-roues-auth.sha256](banc/nexus-captures-pip-roues-auth.sha256).

| Étape | Prédiction | Mesure | Verdict |
|---|---|---|---|
| RP-A (anonyme, sans identifiants) | code 0, 0 refus ; `deps/pip` égal (356) ; 26 index, 26 sdists, 330 roues en 200 « sans », aucun 302 ; `cargo-proxy` en 200 « sans » ; 331 lancements de `python3` ; URL sous le préfixe des fichiers ; `tmp-pip` absent | code 0 en 71 s (Nexus froid), 0 refus ; `deps/pip` égal (356) ; 26 index, 26 sdists, 330 roues, 1 `config.json` et 180 crates, tous en 200 « sans », aucun 302 ; 331 lancements de `python3` ; 330 URL sous le préfixe ; `tmp-pip` absent | **tenue** |
| RP-B (anonyme coupé, `requireAuthentication` vrai, canaris) | code 0, `deps/pip` égal ; index, sdists et roues en 200 « juste », aucun « sans » ; cargo comme RC-B : `config.json` 401 « sans » puis 200 « juste » | code 0 en 60 s, 0 refus ; `deps/pip` égal (356) ; index, sdists et 330 roues en 200 « juste », aucun « sans » ; **`config.json` lu une seule fois, en 200 « juste », sans 401** ; 180 crates « juste » ; 331 lancements de `python3` ; `tmp-pip` absent | **tenue pour pip ; fausse pour cargo, par erreur de prédiction** (voir plus bas) |
| RP-C (copie de la capture RP-B, `--exige-auth`, Nexus retiré) | code 0 ; `deps/pip` égal ; 330 roues « 200 juste » servies depuis les captures | code 0 en 56 s ; `deps/pip` égal (356) ; journal identique à RP-B | **tenue** : les captures se rejouent |
| forme des roues | `.meta` : 200, `location` nul, une seule valeur de `Content-Type` (N) | 330 sur 330 dans chaque capture : `(200, application/zip, nul)` | **tenue** ; valeur relevée : `application/zip` |
| canaris | 0 fichier de capture ; mot de passe absent des journaux | 0 fichier ; 0 ligne (journaux de closure et sorties de strace) | **tenue** |
| durée | N ; bornes 1800 s et `--timeout 60` | 71 s, 60 s et 56 s ; aucune borne atteinte | relevée |

### Ce que la recapture établit

- **La forme des réponses du vrai Nexus pour les roues est celle que closure et pip attendent** : 200, `application/zip`,
  sans redirection. Avec ou sans identifiants, la sortie est égale à `nous-roues`. Le Nexus sert une roue dont il n'avait que
  l'index en cache : RP-A part d'un Nexus neuf, et ses 330 roues sont en 200. **Aucun changement de l'outil.**
- **pip porte bien les identifiants par le netrc face au vrai Nexus**, lecture anonyme coupée : 330 roues « juste », aucune
  demande « sans ».
- **Erreur de prédiction pour cargo dans RP-B** :
  - j'avais prédit le comportement du vrai cargo (RC-B). Or les crates des sdists de pip sont téléchargées par le **client de
    closure**, pas par cargo. C'était écrit dans cadrage-pip-binaire.md (« Crates des sdists », ligne 51) et dans
    cadrage-cargo-binaire.md (ligne 46) ;
  - la mesure le confirme : 0 lancement de cargo sous strace ; une seule lecture de `config.json`, avec l'en-tête d'emblée ;
    les crates sont lues directement, sans les entrées d'index ;
  - l'outil n'est pas en cause.
- **Incident sans effet** : podman a dû tuer le Nexus (« StopSignal SIGTERM failed … resorting to SIGKILL »). Conteneur,
  volume et mot de passe sont relevés absents juste après.

### Suite

- `pip_temoins.py` sert encore la copie construite. Le passer sur la capture authentifiée est un changement de banc, à
  prédire avant d'être fait, puis à rejouer seul. La forme mesurée étant celle de la copie construite (même chemin, 200, pas
  de redirection), seul le `Content-Type` diffère : la copie construite n'a pas de `.meta` pour les roues.
- Restent l'état en vigueur, l'additif de l'ADR 0009, Q7 (l'image de prefetch doit porter Python et pip 26) et la question de
  validation au propriétaire.

**Rectification (11/12)** : la phrase « seul le `Content-Type` diffère » est fausse. Les index d'`idna` et de `platformdirs`
portent deux fichiers de plus, `config.json` porte `"auth-required":true`, et `cargo-proxy` ne tient que les crates des sdists
de pip. Le détail et la lecture du code sont dans cadrage-pip-binaire.md, « Témoins pip sur la capture authentifiée ».

## Témoins pip sur la capture authentifiée (passage 36b)

Banc `21f4cf4d`, prédictions `b64764f7` (cadrage-pip-binaire.md). Lancé de 2026-12-11T08:30:17Z à 08:32:03Z, code 0, journal
`resultats/pip-temoins-36b.txt`. Comparaison faite au `diff` avec `resultats/pip-temoins-36.txt`, heures et durées neutralisées.

| N° | Prédiction | Mesure | Verdict |
|---|---|---|---|
| T36b-1 | binaire `c669dd19a5370fb9` | `c669dd19a5370fb9` | **tenue** |
| T36b-2 | une seule ligne change, celle de la copie entière | une seule ligne au `diff` : « 1126 fichiers de la capture authentifiée égaux aux sommes ; 330 roues de nous-roues égales aux roues capturées et aux empreintes des index » | **tenue** |
| T36b-3 | PW0 à PW15 identiques (comptes du journal, message de PW4b, PW10, PW12, PW13) | seize lignes identiques | **tenue** |
| T36b-4 | PW3 : `deps/pip` égal à `nous-roues` (356 fichiers), roues servies depuis la capture du vrai Nexus | `True (356 fichiers)` | **tenue** |
| T36b-5 | dossier de Python de mise : 0 entrée modifiée | 0 | **tenue** |

Contrôles après coup :

- La petite copie de `PW*` tient bien `rfc8785-0.1.4-py3-none-any.whl.meta` (`200, application/zip`, `location` nul).
- Le journal commité ne contient ni `canari-mdp` ni le chemin de `$HOME`.

Le dossier de travail (2,4 Go) est effacé après ces verdicts. Désormais, `nexus/captures-pip-roues-auth` est lue par
`pip_temoins.py`, donc par `rejeu_final.sh` : elle ne doit plus être effacée. `nexus/captures-pip-roues-anonyme` n'est lue par
aucun script.

**Conséquence** : les témoins PW servent la forme du vrai Nexus pour les roues. L'égalité de PW3 n'est plus en partie
circulaire, puisque les roues servies ne sont plus des copies de la référence. L'outil n'a pas changé : pas de rejeu 37.
Restent l'état en vigueur, l'additif de l'ADR 0009, Q7 et la question de validation au propriétaire.

## Validation

- **« Je valide »** (relevé `date -u` juste après la réponse : 2026-12-11T09:31:31Z) : chapitre pip clos ; état en vigueur,
  choix de session et additif de l'ADR 0009 passés à validé (statut de l'ADR inchangé : Proposé).

## Façade avec des roues (après la validation, 2026-12-11)

Dispositif et prédictions : [cadrage-pip-binaire.md](cadrage-pip-binaire.md), « Façade avec des roues » (`638f0a61`), banc
`e7bc5222`. Lancé de 09:47:40Z à 09:52:39Z, avec le binaire du rejeu 36 `c669dd19a5370fb9` (outil inchangé) et le `PATH` du
rejeu. Journal : [resultats/pip-temoins-facade.txt](resultats/pip-temoins-facade.txt) (32 lignes ; ni canari ni `$HOME`).

| N° | Prédiction | Mesure | Verdict |
|---|---|---|---|
| PW16 | `allow_binary: true` : code 0 ; `deps/pip` et journal égaux à PW3 (356 fichiers) ; 331 `python3` ; `bom.json` présent, 0 marque `hermeto:pip:package:binary` | code 0 ; 330 roues, 26 sdists ; égaux à PW3 : `True`, `True` ; 331 ; présent, 0 | **tenue** |
| PW17 | `binary: {}` : comme PW16 | code 0 ; 330 roues ; égaux à PW3 : `True`, `True` | **tenue** |
| PW18 | `binary: {"packages": "rfc8785"}` : comme PW16 | code 0 ; 330 roues ; égaux à PW3 : `True`, `True` | **tenue** |
| PW19 | sans option : 26 sdists, 0 roue, 0 `python3` | code 0 ; 0 roue, 26 sdists ; 0 | **tenue** |
| PW20 | `binary: {"x": 1}` (petite) : code 0, 1 roue, 1 sdist | code 0 ; 1 roue, 1 sdist | **tenue** |
| PW21 | `allow_binary: "true"` (petite) : code 0, 0 roue, 1 sdist | code 0 ; 0 roue, 1 sdist | **tenue** |
| PW22 | roue altérée par le faux `python3` : code 5, `bom.json` absent, raison sur l'empreinte | code 5 ; absent ; « refused pkg:pypi/rfc8785@0.1.4: sha256 digest mismatch » | **tenue** |
| canaris | PW16 à PW22 : login, mot de passe et base64 absents de la sortie et du journal ; aucun `netrc` sous la sortie | 0 partout ; aucun | **tenue** |
| PH1 | filtre de Hermeto, comportement d'`allow_binary` : 330 | 330 (politique « roues de préférence » pour les 26 projets) | **tenue** |
| PH2 | `binary: {}` : 0 < n < 330 | **74** roues | **tenue** |
| PH3 | `packages: "rfc8785"` : sa seule roue ; 25 sdists et 1 roue | `rfc8785-0.1.4-py3-none-any.whl` ; politique : 25 projets sans roue, 1 en roues seules | **tenue** |
| non-régression | PW0 à PW15 égaux à 36b, aux heures et durées près ; binaire inchangé ; mise : 0 | binaire et mise conformes ; **deux lignes changent** (ci-dessous) | **tombée en partie** |

**Les deux lignes qui changent** viennent de l'ordonnancement, pas d'un changement de l'outil (cause lue dans le code) :
closure démarre 8 tâches à la fois (`internal/closure/closure.go`:293-299). Sous identifiants, la première tâche qui prend la
garde (`internal/closure/pip.go`:275-289) lance pip seule, et les autres attendent. Quelle tâche y arrive la première dépend
de l'ordonnanceur de Go, pas de l'ordre de la liste.

- PW4b : la roue nommée dans les 329 refus de la garde est `cffi-…-manylinux1_i686…` au lieu de `cffi-…-manylinux2014_s390x…`.
  C'est la roue de la tâche qui a pris la garde la première ; elle seule a été demandée (un 401). Le compte (329 refus, une
  seule demande de roue) ne change pas.
- PW10 : 326 roues et 4 refus, au lieu de 327 et 3. La garde a refusé 3 roues après l'échec, au lieu de 2. L'état en
  vigueur nomme déjà cette variation (« PW10 : 2 ou 1 roue refusée après l'échec ») : elle va ici jusqu'à 3.
- La prédiction T36b-3 du passage 36b avait tenu par chance sur ces deux lignes. Elle n'aurait pas dû compter comme ligne
  stable. Les verdicts de PW4b et PW10 ne changent pas : la garde arrête la suite et aucun lancement ne porte les identifiants
  après l'échec.

**Ce que la mesure établit** :

- La façade avec `allow_binary: true` donne la même fermeture que `closure fetch --wheels` (356 fichiers, mêmes demandes au
  mandataire). Le reste nommé « façade avec des roues non mesurée » est levé pour ce cas.
- **Écart 1, filtre `binary` ignoré pour pip** : `binary: {}` et `binary: {"packages": "rfc8785"}` donnent les 330 roues.
  Hermeto en retiendrait 74 pour `{}`, et pour `packages: "rfc8785"` une seule roue et aucun sdist de rfc8785 (filtre
  exécuté, politique lue ; Hermeto entier N). La fermeture de closure est alors plus large que celle de Hermeto. Chaque
  fichier reste contrôlé contre le verrou.
- **Écart 2, formes d'entrée** (mesuré par le modèle d'entrée de Hermeto, additif PH4 et PH5 du cadrage, `842abf50`) :

  | N° | Prédiction | Mesure | Verdict |
  |---|---|---|---|
  | PH4 | `allow_binary: "true"` acceptée, filtre de l'ancien `allow_binary`, avertissement | acceptée ; `arch`, `os`, `py_impl`, `abi` et `packages` à `:all:` ; « The 'allow_binary' field is deprecated » | **tenue** |
  | PH5 | `binary: {"x": 1}` refusée | refusée : `binary.x extra_forbidden` | **tenue** |

  Pour `allow_binary: "true"`, Hermeto prend toutes les roues, et la façade aucune (PW21) : c'est le seul cas où la façade
  écrit **moins** que demandé, sans le dire. Pour une clé inconnue, Hermeto refuse, et la façade accepte (PW20).
- **Écart 3, SBOM** : `bom.json` ne porte pas `hermeto:pip:package:binary`, que Hermeto pose sur chaque composant dont une roue
  est téléchargée (lu). mobster `4e1b13c` ne lit pas cette marque (aucune occurrence de `package:binary` sous `src/mobster`).
  C'est une conséquence de la décision d'identité de la 06 : « seule la marque `hermeto:found_by` imite Hermeto »
  ([cadrage-konflux.md](cadrage-konflux.md), l. 104). Pas de décision nouvelle : l'écart est nommé.
- Le drapeau des roues vaut pour toute la demande, pas par paquet (lu, non mesuré : aucun cas à deux paquets pip).

Les écarts 1 et 2 existaient avant le chapitre pip (`5fafd8b1`, 04/12). Seuls les documents pip parlent d'`allow_binary`, et
aucun ne nomme ces écarts : le chapitre a été validé sans eux. Les corriger change l'outil : il faudra une décision du
propriétaire, puis une conception, des témoins et un rejeu complet.

Le dossier de travail est effacé après ces verdicts. `rejeu_final.sh` n'a pas changé : PW16 à PW22 et PH1 à PH3 entrent au
prochain rejeu par la ligne 118.

## Rejeu 37 (`banc/rejeu_final.sh` sur `55c64d32`, 2026-12-11T10:09:49Z → 11:11:23Z, code 0)

Décision « Refuser (Reco.) » appliquée (`7c01e4ee`), conception et prédictions dans cadrage-pip-binaire.md, « Décision :
refuser ce que la façade n'applique pas ». Binaire `954d30c1…`, celui de l'essai du banc. `python3` de closure :
`~/.local/share/mise/installs/python/3.13.12/bin/python3`, pip 26.0.1.

- Journal : [resultats/rejeu-final-37.log](resultats/rejeu-final-37.log). Le code 0 vient de la notification de fin de la
  tâche ; la commande de lancement ne l'a pas écrit au journal, contrairement au rejeu 36.
- Sortie entière des témoins pip : [resultats/pip-temoins-37.txt](resultats/pip-temoins-37.txt).
- Comparaison ligne à ligne au rejeu 36, dates, heures, durées et chemins temporaires neutralisés : 65 lignes du rejeu 36 et
  35 du rejeu 37 diffèrent, en 21 blocs, toutes classées ci-dessous.

### Verdicts des prédictions

| Banc | Prédiction | Rejeu 37 |
|---|---|---|
| PW0 à PW15 | égaux à `pip-temoins-36b.txt`, sauf PW4b et PW10 (invariants) | **tenue** : les 17 lignes sont égales à celles du 36b, PW4b et PW10 compris |
| PW4b | 329 refus de la garde qui nomment une seule roue ; une seule demande de roue en 401 | **tenue** : 329 refus « after the failure of cffi-2.1.1-…s390x.whl » ; `'401 roue juste': 1` |
| PW10 | roues et refus font 330, au moins un refus, 26 sdists | **tenue** : 327 roues et 3 refus, 26 sdists |
| PW16, PW19, PW22 | égaux à `pip-temoins-facade.txt` | **tenue** |
| PW17, PW18, PW24, PW25 | code 8, journal vide | **tenue** : code 8, journal `{}`, `bom.json` absent |
| PW20, PW26 | code 4, journal vide | **tenue** : « binary: unexpected key x » ; « allow_binary must be a boolean » |
| PW21, PW23 | code 0, 1 roue et 1 sdist | **tenue** |
| PW16 à PW26 | aucun canari, aucun `netrc` sous la sortie | **tenue** : 0 et « aucun » sur les 11 lignes |
| PH1 à PH3 | égaux à `pip-temoins-facade.txt` | **tenue** |
| PH4, PH5 | égaux à `pip-temoins-facade.txt` | **mal formulée** : ce fichier ne porte que PH1 à PH3 (PH4 et PH5 sont venus après, `842abf50`). Comparées aux mesures de la table de l'écart 2 ci-dessus : égales |
| PH6 et PH6b | comme mesurés | **tenue** |
| reste du rejeu | égal au rejeu 36, aux comptes liés à l'ordre d'arrivée près | **tenue** : écarts classés ci-dessous |
| témoins sans roues | inchangés | **tenue** hors comptes liés à l'ordre d'arrivée (MT-403 bundler, voir plus bas) |

La sortie pip du rejeu 37 est aussi égale, heures et durées neutralisées, à celle de l'essai du banc sur le même binaire.

### Écarts face au rejeu 36, hors pip

- **Comptes liés à l'ordre d'arrivée**, déjà nommés ; aucun verdict ne change (codes 5, aucun refus n'accuse les
  identifiants, canaris 0) :
  - MT-403 bundler : 12 → 85 demandes « 200 », 7 → 0 demandes après le 403, 73 → 0 refus « after … 403 ». L'archive
    interdite (`actionpack-8.1.3.gem`) est arrivée la dernière au mandataire, en 86e demande : aucune autre archive ne
    restait à refuser, et **le témoin a joué à vide** au rejeu 37 (la garde n'a rien eu à arrêter). Le refus de l'archive
    elle-même nomme l'adresse et 403 (`log`, ligne 3). Ce n'est pas la plage vue aux rejeux 35 et 36 (8e et 13e) : la
    position est mesurée par le contrôle ci-dessous, qui la rattache à l'ordre d'arrivée, avec les deux binaires ;
  - MT-403 pnpm : 105 → 222 demandes « 200 », 4 → 3 demandes après le 403 ; 523 lignes qui nomment l'archive et 403,
    comme avant ;
  - MT-sans pnpm 3 → 2 demandes « sans », MT-faux pnpm 2 → 3 demandes « fausse » ;
  - X5 pnpm-altere : 501 → 517 demandes servies.
- **yarn, E1 par le vrai registre** : connexions au port 443, 46 → 56 (50, 52 et 73 aux rejeux 33, 34 et 35), pour 50
  résolutions DNS (46 aux rejeux 35 et 36, 50 aux rejeux 33 et 34). Mêmes noms, aucune adresse hors de
  `registry.yarnpkg.com`. Variation du réseau, cause N.
- **Image `node:24`** : présente au départ, tirée au rejeu 36 ; les 39 lignes du tirage manquent donc.
- **Oracle Hermeto sur `generic`**, écarts connus (cadrage-cargo-binaire.md, l. 648-649) :
  - `meme-contenu` : 2 → 1 sortie distincte sur 4 passages, l'adresse gardée par Hermeto change (cadrage-c13.md, l. 17) ;
  - `fichier-dossier` : Hermeto, code 15, laisse `deps/generic/a/x.bin` (18 871 octets) ; rien au rejeu 36, la même
    chose au rejeu 34.
- **Lignes neuves ou propres au binaire** : en-tête (commit, binaire `954d30c1…`, et YF0, qui le nomme) ; PW16 à PW26 ;
  `code 0` final absent (voir plus haut).
- **Fins de messages tronqués** : X5 pnpm-altere, X5 pnpm-sans-repli, MT-sans yarn, MT-faux yarn, W6 (le numéro de
  processus de node change de longueur). Codes, comptes et verdicts inchangés.
- **Comme aux rejeux précédents** : sources de banc recréées (commits `9160f17` → `6d828aa` et `9215143` → `53272c9`,
  `vcs_url` de c2) ; nom temporaire de Hermeto npm hors ; horodatages de la façade.

### Contrôle de MT-403 bundler et PH7 (2026-12-11T11:18:49Z → 11:20:12Z, `banc/mt403_bundler.sh` sur `1e49206c`)

Prédictions : cadrage-pip-binaire.md, « Contrôle de MT-403 bundler et PH7 » (`ee831138`). Journal :
[resultats/mt403-bundler-1.txt](resultats/mt403-bundler-1.txt). 20 passages par binaire.

| Binaire | Position du 403 (position × passages) | Passages où la garde joue |
|---|---|---|
| `c669dd19…` (rejeu 36) | 1×1, 2×2, 3×3, 4×4, 5×2, 6×5, 7×1, 8×1, **86×1** | 19 sur 20 (6 ou 7 demandes après le 403, 71 à 78 refus « after … 403 ») |
| `954d30c1…` (rejeu 37) | 3×3, 4×2, 5×3, 6×5, 7×3, 8×1, **86×3** | 17 sur 20 (6 ou 7 demandes après le 403, 71 à 77 refus « after … 403 ») |

| N° | Verdict |
|---|---|
| MB1 | **tenue** : 40 passages en code 5, un seul 403, 0 refus qui accuse les identifiants, 0 fichier de canari |
| MB2 | **tenue** : la position varie pour chaque binaire |
| MB3 | **tenue** : la garde joue à 19 passages sur 20 avec l'ancien binaire et 17 sur 20 avec le neuf |
| MB4 | **tenue** : la position 86 (403 en dernier) apparaît avec les deux binaires, 1 et 3 fois ; les autres positions vont de 1 à 8 pour l'un, de 3 à 8 pour l'autre |

- La répartition a deux modes : le 403 arrive parmi les 8 premières demandes (les 8 tâches lancées à la fois), ou le
  dernier. Le second mode existe avec le binaire d'avant la décision : le rejeu 37 est tombé dessus, ce n'est pas un effet
  du changement. Cause du second mode : N ; son lieu (mandataire de banc ou client de l'outil) n'est pas établi. La mesure
  établit seulement qu'il ne dépend pas de la décision.
- 1 sur 20 contre 3 sur 20 : pas de conclusion sur une différence de fréquence, sur 20 passages.
- Le témoin MT-403 bundler de `mandataires_temoins.sh` peut donc jouer à vide, quel que soit le binaire. C'est nommé ici ;
  le banc n'est pas changé.

PH7 (`banc/pip_filtre_hermeto.py` lancé seul, 2026-12-11T11:18:56Z, [resultats/pip-filtre-ph7.txt](resultats/pip-filtre-ph7.txt)) :
`PipBinaryFilters(arch=":all:", os=":all:", py_impl=":all:")` retient les 330 roues, politique `PREFER_BINARY` pour les 26
projets, comme PH1. **Tenue** : chez Hermeto, le filtre que la façade admet équivaut à `allow_binary: true`. PH1 à PH6 du
même passage sont égales à celles du rejeu 37.

### Ce que le rejeu 37 établit

- La façade applique la décision « Refuser » : ce qu'elle ne sait pas appliquer est refusé avant tout téléchargement
  (code 8 pour un filtre `binary` autre que les trois `:all:`, et pour une demande mêlée ; code 4 pour une forme
  invalide). Ce qu'elle accepte, elle le fait comme Hermeto : `allow_binary` lu comme pydantic (PH6), `binary` à `:all:`
  équivalent à `allow_binary: true`.
- Les écarts 1 et 2 sont levés par refus, pas par une implémentation du filtre de Hermeto. Prix : `binary: {}`, que
  Hermeto accepte (74 roues), est refusé par la façade ; un utilisateur de Hermeto qui l'écrit doit passer aux trois
  `:all:` ou à `allow_binary: true`.
- L'écart 3 (marque `hermeto:pip:package:binary`) reste nommé, sans décision nouvelle (décision d'identité de la 06).
- Rien d'autre n'a bougé dans le rejeu.

### Validation

« Je valide » (relevé `date -u` juste après la réponse : 2026-12-11T11:53:43Z) : réalisation de la décision « Refuser »
validée, avec les choix de session (demande mêlée refusée ; bundler lu de même, `allow_binary: "true"` refusé et forme
invalide en code 4) et le prix (`binary: {}` refusé, alors qu'`allow_binary` est déprécié chez Hermeto 0.64.0).
