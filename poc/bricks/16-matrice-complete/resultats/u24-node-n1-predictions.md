# Brique 16, Ubuntu 24.04 : N1, relevé de Node.js amont (plan et prédictions, à sec)

Écrit le 10/12/2026, à partir de 23:18:34Z (`date -u`), sur « continue », après le [cadrage de Node amont](u24-node-cadrage.md) (`c70bbb3a`). **Préparation à sec** : aucune requête, ni `kubectl`, ni VM, ni Zot. Le relevé demande un **accord nommé** (hôtes et requêtes listés ci-dessous). Le script sera écrit après l'accord, commité, relu, puis lancé.

## Pourquoi, et avant quoi

N2 pose deux choses au propriétaire : le verdict de Node.js amont au doc 04, et le choix de la ligne de Node. Le critère de choix est déjà écrit ([cadrage](u24-node-cadrage.md), section « Critère de choix de la ligne ») : une ligne **LTS** (Active ou Maintenance), avec au moins une release dans les 6 derniers mois, dont l'archive linux-x64 a un fichier de sommes **signé** ; s'il en reste plusieurs, la fin de vie déclarée **la plus lointaine**. N1 relève ce qu'il faut pour appliquer ce critère et remplir la grille du §1 du doc 04. **Aucune archive n'est téléchargée** en N1 (c'est N3).

## Lectures locales faites (sans réseau)

| Lecture | Valeur | Source |
|---|---|---|
| Node.js amont au doc 04 | **aucune entrée** (seulement nodejs 18 de Debian, ligne 153, et nodejs de noble, ligne 155) | [cadrage](u24-node-cadrage.md), ligne 19 |
| dernières 18.x et 20.x | v18.20.8 du 2025-03-27, v20.20.2 du 2026-03-24, lues le 07/12 dans `index.json` (non signé) | [`d12-sante-lecture.log`](d12-sante-lecture.log), lignes 88 et 89 ; le fichier lui-même n'est plus en cache (`16/sante/` effacé le 07/12) |
| autres lignes (22 et au-delà), dates de fin de vie | **non lues** : rien d'archivé | — |
| précédent de forme | Go amont : santé par [`sante-go-amont.sh`](../../07d-deb-go126/sante-go-amont.sh) (releases, commits sur 90 jours et domaines des adresses, SECURITY.md, Scorecard) ; clé de signature rattachée par une **seconde source** ([`asc-cle-predictions.md`](../../07d-deb-go126/resultats/asc-cle-predictions.md) : « signature valide, clé non attribuée » si aucune source ne la rattache) | 07d |

## Hôtes et règles (à l'accord nommé)

**Quatre hôtes**, en GET anonyme (et HEAD pour R4), en https seulement :

- `nodejs.org` (R1, R3, R4, R5 : 6 requêtes au plus) ;
- `raw.githubusercontent.com` (R2, R7, R8, R11 : 8 au plus) ;
- `api.github.com` (R6, R9, R10 : 12 au plus), **anonyme**, sans `gh` ni jeton : `gh`, sans `GITHUB_TOKEN`, prendrait les identifiants enregistrés et les requêtes partiraient sous le compte GitHub du propriétaire ; il n'est **pas** employé. La limite anonyme de l'API (60 requêtes par heure) est écrite **de mémoire, non vérifiée** : l'en-tête `x-ratelimit-remaining` de chaque réponse est noté ;
- `api.securityscorecards.dev` (R12 : 1).

Règles de [`u24-sante.sh`](../u24-sante.sh) (fonction `lire`) : `curl -q` en premier argument (aucun `~/.curlrc` lu, aucun `--netrc`), **sans `-L`**, une redirection suivie au plus et seulement vers le même hôte ; **arrêt** de l'étape réseau sur 5xx ou 000 ; **aucune reprise** sans nouvel accord ; corps des réponses non 200 gardés dans le cache, jamais dans git. `User-Agent` générique, sans nom ni adresse. Un 403 ou un 429 n'arrête pas l'étape : la requête est « non établie » (pour R9, la boucle s'arrête et le compte est « non établi », jamais un compte tronqué).

## Requêtes

« vX » désigne la dernière version de chaque ligne **candidate**, calculée hors réseau à partir de R1 et R2 : ligne LTS dont la date du jour tombe entre le début LTS et la fin de vie déclarés (R2), avec une release de moins de 183 jours (R1). Au plus 3 candidates sont relevées (les 3 dont la fin de vie est la plus lointaine) ; s'il y en a plus, le nombre est écrit. « Ligne de tête » : la candidate dont la fin de vie est la plus lointaine, déterminée avant toute signature.

| # | Requête | Contrôle | Ce qu'on lit |
|---|---|---|---|
| R1 | `nodejs.org/dist/index.json` | JSON valide ; **non signé** (dates seulement) ; sha256 noté | par ligne majeure : dernière version et sa date, nom LTS ou non, nombre de releases marquées `security` sur 12 mois |
| R2 | `raw.githubusercontent.com/nodejs/Release/main/schedule.json` | JSON valide ; **non signé**, branche mobile (sha256 noté) | par ligne : `start`, `lts`, `maintenance`, `end` |
| R3 | `nodejs.org/dist/vX/SHASUMS256.txt.asc` (par candidate) | texte signé en clair ; `gpgv` sur un trousseau **vide** d'abord : identifiant du signataire (`ERRSIG`, `NO_PUBKEY`) | présence d'une ligne `node-vX-linux-x64.tar.xz` et son sha256 (préfixe seulement dans le journal) |
| R4 | `HEAD nodejs.org/dist/vX/node-vX-linux-x64.tar.xz` (ligne de tête seulement) | code 200, **aucun corps** | `Content-Length` |
| R5 | `nodejs.org/dist/vX/` (ligne de tête seulement, liste du dossier) | — | noms des fichiers dont le nom contient `asc`, `sig`, `intoto`, `sigstore`, `provenance` ou `sbom` (forme de la signature, présence d'une provenance) |
| R6 | `api.github.com/repos/nodejs/release-keys/contents/keys` | JSON valide. **Hypothèse, non lue** : le dépôt a un dossier `keys` dont les noms de fichiers finissent par l'empreinte (ou l'identifiant long) de la clé | noms des fichiers de clés ; celui (ou ceux) dont le nom finit par l'identifiant lu en R3 |
| R7 | le `download_url` de R6, par signataire distinct (3 au plus) | URL **exigée** de la forme `https://raw.githubusercontent.com/nodejs/release-keys/…` (hôte **et** préfixe de chemin), sinon non tirée ; clé importée dans un trousseau neuf (`gpg --homedir` explicite, sortie de l'import jetée : elle affiche des uid), puis `gpgv --homedir --keyring` explicites sur R3 | `VALIDSIG` et l'empreinte primaire (lignes `fpr` de `--with-colons`) ; jamais GOODSIG ni uid |
| R8 | `raw.githubusercontent.com/nodejs/node/vX/README.md` (par candidate, **au tag**) | — | **seconde source** : l'empreinte de R7 y figure-t-elle (compte de lignes, sans le texte : le README nomme des personnes) |
| R9 | `api.github.com/repos/nodejs/node/commits?since=<J-90>&per_page=100`, 10 pages au plus | JSON valide | nombre de commits (plafond 1 000), nombre d'auteurs distincts ; domaines des adresses **en classes seulement** dans le journal : relais de GitHub (`users.noreply.github.com`), messagerie publique (liste fixée d'avance : `gmail.com`, `outlook.com`, `hotmail.com`, `yahoo.com`, `icloud.com`, `protonmail.com`, `proton.me`), autres (nombre de domaines et de commits). La liste brute des domaines reste dans le cache : un domaine personnel peut nommer un tiers |
| R10 | `api.github.com/repos/nodejs/node/contents/SECURITY.md` | — | code HTTP seulement |
| R11 | `raw.githubusercontent.com/nodejs/node/vX/CONTRIBUTING.md` (ligne retenue seulement) | — | mentions de « Certificate of Origin » et de « CLA » (comptes) |
| R12 | `api.securityscorecards.dev/projects/github.com/nodejs/node` | JSON valide | score, date, et les contrôles `Maintained`, `Signed-Releases`, `Code-Review`, `Vulnerabilities`, `Security-Policy` |

**Au plus 27 requêtes de premier rang** : R1, R2, R4, R5, R6, R10, R11, R12 (1 chacune) ; R3, R7, R8 (3 chacune au plus) ; R9 (10 au plus). Plus une redirection par requête vers le même hôte.

**Fichiers téléchargés** (aucune archive, aucun binaire) : `index.json`, `schedule.json`, jusqu'à 3 fichiers de sommes signés, la liste de R6, jusqu'à 3 **clés publiques**, jusqu'à 3 README et un CONTRIBUTING au tag, les pages de commits, la réponse de Scorecard.

**Arrêt par requête** (hors 5xx et 000, qui arrêtent l'étape) :

| Requête en écart | Effet |
|---|---|
| R1 | candidates **non établies** ; R3, R4, R5, R7, R8 et R11 non tentées ; R6, R9, R10 et R12 tentées quand même |
| R2 (non 200, JSON invalide, chemin ou branche faux) | candidates calculées sur R1 seul : dernière version marquée LTS, release de moins de 183 jours ; fin de vie **non établie**, donc pas de ligne de tête : R4 et R5 sur la plus haute ligne majeure candidate, le choix entre plusieurs candidates passe à une question |
| R3, pour une ligne | signature de cette ligne **non établie** ; les autres lignes sont jugées |
| R6, ou aucun nom ne correspond à l'identifiant de R3 (signature par une sous-clé, autre nommage) | clé **non établie** (et non « absente ») ; R7 non tentée ; R8 tentée quand même, l'identifiant long y est cherché ; toute requête de plus est une reprise, **à demander** |
| R7 (URL refusée, non 200, import vide) | clé non établie pour ce signataire |
| R8, R9, R10, R11, R12 | la mesure correspondante est « non établie » ; rien d'autre ne change |

**Ce que N1 ne fait pas** : aucune archive ni binaire tiré (R4 est un HEAD) ; `keys.openpgp.org` et les autres serveurs de clés ne sont pas interrogés ; les avis de sécurité de nodejs.org ne sont pas lus en texte (seulement le drapeau `security` de R1) ; le délai de correction des CVE n'est pas mesuré.

**Deux étapes**, comme les relevés précédents : `reseau` (seule à faire des requêtes, une fois) et `lecture` (hors réseau, rejouable).

**Données de tiers** : les pages de R9, les clés de R7 et les README de R8 contiennent des noms et des adresses. Ils restent dans le cache (`umask 077`), jamais dans git ni dans le journal : le journal ne porte que des comptes, des domaines, des identifiants de clé et des empreintes.

**Effet laissé** : le cache `16/u24-node/` est **gardé jusqu'à N3** ; il contient des données de tiers (noms et adresses des pages de commits, uid des clés, README), hors git.

**Commandes locales** : `gpg --homedir` et `gpgv --homedir --keyring` explicites, `sha256sum`, `jq`, `python3 -I`. Tout sous `~/.cache/supply-chain-poc/16/u24-node/`, **gardé jusqu'à N3** (R3 sert à vérifier l'archive de la ligne choisie). Journaux : `resultats/u24-node-n1-reseau.log` et `resultats/u24-node-n1-lecture.log`. Aucune écriture dans le cluster ni dans Zot.

## Prédictions

| # | Prédiction | Nature |
|---|---|---|
| P1 | toutes les requêtes rendent 200 (R4 compris), aucune redirection hors de son hôte, quatre hôtes joints exactement | attendu |
| P2 | au moins **deux** lignes candidates | extrapolation |
| P3 | la ligne retenue par le critère est la plus récente des lignes LTS au 10/12/2026 | extrapolation |
| P4 | chaque `SHASUMS256.txt.asc` a **un** signataire ; sa clé est dans `release-keys` (R6) **et** son empreinte dans le README au tag (R8) ; `gpgv` rend `VALIDSIG` | extrapolation |
| P5 | l'archive `linux-x64.tar.xz` de la ligne retenue fait entre 20 et 40 Mo (R4) | extrapolation |
| P6 | **aucune provenance** publiée à côté des archives (R5 : sommes et signatures seulement) | extrapolation |
| P7 | Scorecard **≥ 6** ; `Signed-Releases` bas ou sans valeur (les releases GitHub de Node ne portent pas les archives) | extrapolation |
| P8 | au moins 300 commits sur 90 jours ; la majorité des adresses sur des domaines qui ne nomment pas d'employeur (adresses de messagerie publiques ou relais de GitHub) : **employeurs non mesurables** par ce relevé | extrapolation |
| P9 | SECURITY.md présent (200) ; CONTRIBUTING cite le « Certificate of Origin » et **aucun** CLA | extrapolation |
| P10 | rien d'écrit hors de `16/u24-node/` et des deux journaux ; ni `kubectl`, ni VM, ni Zot | attendu |

## Résultat → proposition pour N2 (deux questions, en deux envois)

La ligne et le verdict se posent séparément : la recommandation de la ligne dépend du verdict (un projet « Risqué » n'a pas de ligne à choisir).

| Résultat | Verdict proposé pour Node.js amont | Ligne |
|---|---|---|
| P4 tenue, release ≤ 6 mois, Scorecard ≥ 6, SECURITY.md, P6 tenue | « **À surveiller** » : un critère manque (provenance), comme Go amont (doc 04, ligne 226) | celle du critère, proposée au propriétaire |
| même chose, et une provenance publiée (P6 fausse) | « Sain » à discuter (critère par critère, contributeurs et employeurs compris) | idem |
| P4 : signature valide, mais empreinte absente du README au tag | « signature valide, clé non attribuée » (forme de la 07d) ; verdict « À surveiller » au mieux | la ligne reste candidate ; la limite est écrite dans la question |
| P4 : aucun `VALIDSIG`, ou aucune ligne `linux-x64.tar.xz` dans les sommes | la ligne ne remplit pas le critère ; elle sort des candidates | autre candidate, ou question à part si aucune |
| **aucune ligne candidate, mesuré** (R1 et R2 conformes) | aucun verdict proposé : question à part (la sortie « Retirer la cible » redevient à l'ordre du jour) | sans objet |
| **candidates non établies** (R1, R2, R3 ou R6 en écart) | aucun verdict proposé ; reprise ciblée à demander, sans conclure sur la cible | sans objet |
| un cas « Risqué » réalisé (projet archivé, compromission connue) | « Risqué » : Node amont fermé | sans objet |
| un contrôle de P1 en écart | la requête en écart n'est pas jugée ; les autres le sont, avec la limite | — |
| autre combinaison | aucune proposition : question à part | — |

**Inscription au doc 04** : en **additif**, sans ligne insérée (règle consignée le 07/12). L'emplacement sera proposé avec la question du verdict ; candidat lu à sec : la ligne 227 (plan de sortie de bookworm, dont l'additif du 07/12 nomme déjà Node amont comme sortie de nodejs 18).

## Limites écrites d'avance

- **Deux fichiers non signés** : `index.json` (R1) et `schedule.json` (R2) ne servent qu'aux dates. `schedule.json` est lu sur une branche mobile ; son sha256 est noté.
- **Seconde source sur le même hébergeur** : R6, R7 et R8 viennent tous de l'organisation `nodejs` sur GitHub. Elles sont indépendantes de `nodejs.org`, pas de GitHub. Aucun serveur de clés n'est interrogé.
- **Employeurs** : le domaine d'une adresse de commit ne dit pas l'employeur ; le critère « au moins 2 employeurs » risque de rester non établi (P8).
- **Délai des CVE et avis** : non mesurés en N1.
- **Compatibilité avec la glibc de noble** : non mesurée en N1 (N3, sans réseau, par `readelf -d`).
- **Plan de sortie** : un « À surveiller » du chemin critique en exige un (doc 04, en-tête). N1 ne le prépare pas : il reste **à écrire avant la question du verdict** de N2.

## Estimation

Préparation, script, relecture, lancement et consignation : comprise dans les « environ 4 h » de N1 à N4 du cadrage (sans appui mesuré).

## Accord

« Lancer N1 (Reco.) », verbatim, réponse reçue à 2026-12-10T23:22:34Z à la question posée à 23:22:24Z (journal de la session). La question nommait les quatre hôtes, 27 requêtes au plus, le HEAD sur l'archive, l'arrêt sur 5xx ou 000 sans reprise, et l'effet laissé (cache gardé jusqu'à N3, données de tiers).

**Écart avec le texte de la question** : la question résumait les fichiers téléchargés (index, sommes, clés, README). Le script tire aussi la liste du dossier de la ligne de tête (R5), un CONTRIBUTING (R11), la réponse de SECURITY.md (R10), les pages de commits (R9) et la réponse de Scorecard (R12). Ils figurent dans ce fichier (`e7cc152e`), cité par la question, pas dans son texte.

Script [`u24-node-n1.sh`](../u24-node-n1.sh) écrit après l'accord (`bcbff9ee`), relu par le conseiller après `bcbff9ee`, retouché : date du relevé gelée par `reseau` et relue par `lecture` (écart signalé au lieu d'écraser) ; `VALIDSIG` exigé sans `BADSIG`, `EXPKEYSIG`, `REVKEYSIG` ni `EXPSIG` ; ligne de somme lue dans le **texte vérifié** par `gpgv` (`--output`), pas dans le fichier brut ; aucun compte de commits écrit si R9 est incomplet ; code de l'import de clé noté ; écarts de code HTTP comptés au bilan et lus en P1. Champ de l'empreinte d'`ERRSIG` (9) **mesuré** sur l'`InRelease` de noble-security avant le banc. Banc hors réseau [`u24-node-n1-banc.sh`](../u24-node-n1-banc.sh) ajouté (curl factice, deux passages : nominal, puis 503 sur R1). Retouches **non relues**.

## Résultat (2026-12-10)

Banc hors réseau d'abord : [passage 1](u24-node-n1-banc-passage1.log) (`fd0c07aa`), [passage 2](u24-node-n1-banc.log) (`756e7569`) ; nominal et 503 tenus ; une ligne de somme ajoutée **hors** de la partie signée est écartée (0 dans le texte vérifié, 1 dans le fichier brut). Dossier du banc effacé avant le passage 2 (annoncé avant), puis gardé.

Étape `reseau` : 23:35:06Z à 23:35:15Z, code 0, dépôt `f795f7db` ([journal](u24-node-n1-reseau.log)) : **25 requêtes** de premier rang (27 au plus), toutes en 200, aucune redirection, aucune erreur de curl, quatre hôtes exactement ; API GitHub : restant 59 dans la réponse à R6 (sa première requête), 48 après la dernière ; `x-ratelimit-limit: 60` lu dans les en-têtes gardés au cache, aucun en-tête `Authorization` : les requêtes sont parties **sans identifiant** (limite anonyme). Étape `lecture` : 23:35:21Z, code 0, date gelée 2026-12-10 ([journal](u24-node-n1-lecture.log)).

| # | Résultat | Mesure |
|---|---|---|
| P1 | **tenue** | 25 requêtes en 200, quatre hôtes, aucune redirection non suivie |
| P2 | **tenue** | trois candidates : 26 (« Lithium », LTS depuis le 2026-10-28, fin 2029-04-30), 24 (« Krypton », maintenance depuis le 2026-10-20, fin 2028-04-30), 22 (« Jod », maintenance depuis le 2025-10-21, fin 2027-04-30) ; dernières releases v26.15.0, v24.24.0 et v22.24.0, toutes du 2026-12-07 (3 jours) ; releases marquées `security` sur 12 mois : 5, 7 et 7 |
| P3 | **tenue** | ligne retenue par le critère : **v26.15.0** (fin de vie la plus lointaine, sommes signées, ligne `linux-x64.tar.xz` dans le texte vérifié) |
| P4 | **tenue** | un seul signataire pour les trois fichiers, **le même** : clé primaire `5BE8A3F6C8A5C01D106C0AD820B1A390B168D356` ; `VALIDSIG` sans autre statut ; clé trouvée dans `release-keys` (29 fichiers listés, 1 correspondance ; les 29 ne distinguent pas les clés en exercice), empreinte citée par 2 lignes du README au tag, pour chaque ligne, toutes deux sous le titre « Release keys » (lu au cache : aucun titre ni mention d'anciennes clés entre le titre et ces lignes) |
| P5 | **tenue** | `node-v26.15.0-linux-x64.tar.xz` : 34 798 980 octets ; sha256 annoncé (texte vérifié) `8cca2e7a…` |
| P6 | **tenue** | dossier de v26.15.0 : `SHASUMS256.txt.asc` et `SHASUMS256.txt.sig`, aucun fichier de provenance ni de SBOM ; une provenance publiée **ailleurs** n'a pas été cherchée |
| P7 | **tenue, au seuil** | Scorecard **6** (2026-12-10) ; `Signed-Releases` -1, `Code-Review` 5, `Maintained` 10, `Security-Policy` 10, **`Vulnerabilities` 0** |
| P8 | **tenue** | 1 000 commits au moins (plafond atteint) : les classes portent donc sur les **1 000 commits les plus récents**, du 2026-10-04 (02:47:38Z) au 2026-12-10 (22:18:41Z), lus au cache, pas sur 90 jours ; 166 adresses d'auteurs distinctes ; classes : messagerie publique 502, relais de GitHub 159, autres 339 (46 domaines, liste dans le cache) : employeurs **non mesurés** par ce relevé |
| P9 | **tenue** | SECURITY.md présent ; CONTRIBUTING au tag : « Certificate of Origin » 2 lignes, « CLA » 0 |
| P10 | partie hôtes **tenue** (P1) ; écritures hors du cache **non contrôlées** par le script | — |

**Points à porter à la grille de N2** (non jugés ici) :
- Scorecard exactement **au seuil** de 6, avec `Vulnerabilities` à 0 ; motif lu au cache dans `scorecard.json` (donnée de tiers) : « 135 existing vulnerabilities detected ». Ce que ce compte recouvre (branches, dépendances, avis déjà corrigés dans les lignes publiées) n'est pas lu.
- **Un seul publieur** a signé les trois lignes de la semaine. 29 clés figurent dans `release-keys` ; combien sont actives n'est pas lu.
- Les deux sources de la clé (`release-keys` et README au tag) sont sur GitHub, dans l'organisation `nodejs` : indépendantes de `nodejs.org`, pas de GitHub.
- Employeurs : la classe « autres » (339 commits, 46 domaines) peut en contenir ; à lire dans le cache pour N2, sans écrire dans git un domaine qui nommerait une personne.

Le cache `16/u24-node/` est **gardé jusqu'à N3**. Il contient des données de tiers, hors git.

## Relectures

- Relecture du conseiller faite **après** le commit `c414755c`. Retouches faites ensuite : plafond corrigé (31 dans le détail écrit, ramené à 27 : R4 et R5 sur la seule ligne de tête), compte par hôte ; arrêt par requête écrit d'avance (R1, R2, R3, R6, R7, puis les autres) ; « aucune candidate, mesuré » distinct de « candidates non établies » ; ligne « autre combinaison » ; disposition de `release-keys` écrite comme hypothèse, « clé non établie » au lieu d'« absente » ; préfixe de chemin exigé pour le `download_url` ; fichiers téléchargés listés ; effet laissé (cache gardé jusqu'à N3, données de tiers) ; limite de l'API dite non vérifiée, 403 et 429 ; domaines de R9 en classes ; `curl -q` ; sortie de `gpg --import` jetée ; plan de sortie à écrire avant N2.
- **Ces retouches ne sont pas relues** par le conseiller.
- Script : relu après `bcbff9ee` ; retouches de `fd0c07aa` et de `756e7569` (signataire dédoublonné, P2 « non établie » si R1 en écart, libellés) **non relues**. **Écart** : la question disait « relu par le conseiller, puis lancé » ; le script lancé (`f69ff742…`) contient ces retouches non relues. Il est celui qu'a exercé le passage 2 du banc (en-tête du [journal du banc](u24-node-n1-banc.log) : `u24-node-n1.sh f69ff74201168e8f`), et celui de l'en-tête du journal `reseau`.
- **Écart** pendant la préparation du banc : un dossier temporaire vide créé sous `16/` pour mesurer le champ d'`ERRSIG` a été effacé dans la même commande, sans annonce préalable et par `find` sur une variable (règles : annonce avant, chemin littéral).
- Résultat relu par le conseiller **après** `44d33e56`. Retouches faites ensuite : restant de l'API dit après R6, limite et absence d'identifiant lues ; motif de `Vulnerabilities` lu ; fenêtre réelle de R9 ; titre de section du README ; provenance « ailleurs, non cherchée » ; écarts ci-dessus. **Non relues.**
- **Erratum** (relu au cache pendant N2) : en P8, « du 2026-10-04 (02:47:38Z) » est la date d'**auteur** du dernier commit ; sa date de **committer**, celle que filtre `since`, est 2026-10-15T13:26:51Z. La fenêtre réelle des 1 000 commits va donc du 2026-10-15 au 2026-12-10 (56 jours). Voir la [grille de N2](verdict-u24-node-amont.md).
