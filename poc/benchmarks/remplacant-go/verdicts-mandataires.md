# Mandataires et identifiants : verdicts des rejeux 32 et 33

Le cadrage, les décisions (Q1 « (a') Sur option », Q2 « Sans marque (Reco.) »), les mesures d'avant code (MG, MY), la
conception, les additifs et les prédictions sont dans [cadrage-mandataires-identifiants.md](cadrage-mandataires-identifiants.md).

Rejeu 32 : `banc/rejeu_final.sh` sur `924d1115`, de 2026-12-08T09:01:40Z à 09:54:21Z, code 0, binaire `bee2eae2…`, journal
[resultats/rejeu-final-32.log](resultats/rejeu-final-32.log). Il est comparé ligne à ligne au rejeu 31, dates, durées, chemins
temporaires et empreintes neutralisés. Passage 1 des témoins (essai) :
[resultats/mandataires-temoins-1-essai.txt](resultats/mandataires-temoins-1-essai.txt).

## Verdicts des témoins MT (`banc/mandataires_temoins.sh`, captures du vrai Nexus exigeant l'en-tête des canaris)

| Témoin | Prédiction | Rejeu 32 |
|---|---|---|
| MT-juste, six types | code 0, toutes « juste », sortie égale à MT-base | **tenue** : gomod 109, pnpm 522, bundler 86, cargo 89, pip 233, yarn 622 demandes « juste » ; sorties égales (chemin du dossier du cas neutralisé, voir le passage 1) |
| MT-sans | refus, pas de `bom.json`, toutes « sans » ; gomod un passage (66) | **tenue** : gomod 66, pnpm 522, bundler 86, cargo 88, pip 1, yarn 809 |
| MT-faux, client | refus, au plus 8 « fausse » (cargo 1), raison au 401 | **tenue** : pnpm 8, bundler 8, cargo 1, pip 1 |
| MT-faux, gomod | un passage de go, 66 « fausse », raison `401 Unauthorized` | **tenue** |
| MT-faux, yarn | un lancement, de l'ordre de 810 « fausse » (prix nommé) | **tenue** : 810 |
| MT-canaris | aucun des cinq canaris (dont les deux base64) dans les sorties, les journaux ni les `execve` des enfants | **tenue** : 0 partout ; `execve` relus : gomod 3, pip 11, yarn 7 |
| MT-443 | gomod sur `127.0.0.1:443`, code 0, toutes « juste » | **tenue** : 109 « juste », `deps/` égal |
| MT-url | refus avant toute demande, `***@`, aucun canari | **tenue**, mais sur un seul mot de passe simple : le masquage se contournait (voir « Après le rejeu 32 ») |
| MT-fetch-0 | `closure fetch` sans option, variables posées : sortie identique, aucune demande au mandataire | **tenue** : 525 fichiers égaux, aucune demande |
| MT-fetch-1 | `closure fetch --hermeto-proxies` égal à la façade (gomod, pnpm, yarn) | **tenue** : `deps/`, `closure.json`, `bom.json` = `closure.bom.cdx.json`, `bom.spdx.json` = `closure.bom.spdx.json` ; la faible prédiction sur `closure.json` tient |
| MT-fetch-2 | `--hermeto-config` : code 0, égal à MT-fetch-1 pnpm, section `closure` journalisée | **tenue** |
| MT-fetch-3 | login seul refusé ; gomod non demandé ignoré et journalisé | **tenue** |

## Verdicts des prédictions du rejeu

| Partie | Prédiction | Rejeu 32 |
|---|---|---|
| tests go | 18 paquets ok | **tenue** |
| `diff_fermetures.py`, `temoins.py`, `temoins_suite.py` | identiques au rejeu 31 | **tenue** : 43 sur 43, tous tenus |
| `konflux_temoins.sh` | tous OK, `proxy-identifiant` refusé | **tenue** |
| `konflux_mandataire.sh` | identique, sauf X5 `url-identifiants` en `https://***@…` | **tenue** : seule ligne changée, celle-là |
| `npm_temoins.sh` | T1 à T10 conformes | **tenue** |
| reste | identique au rejeu 31 aux écarts connus près | **tenue**. Écarts relus : empreinte du binaire (YF0), commits datés, connexions de yarn au vrai registre (réseau), ordre de l'oracle sur `generic` (3 sorties sur 4 passages, contre 2 au rejeu 31), et deux lignes du **vrai Hermeto 0.64.0** : l'archive locale nommée dans son échec pnpm (`devlib` ou `prodlib`, alterne déjà entre les rejeux 28-29 et 30-31) et les fichiers laissés après son échec sur `fichier-dossier` (vide, comme au rejeu 29). Les lignes de closure sont identiques |

## Ce qui change pour l'utilisateur de closure

- **Identifiants de tout type demandé** : `HERMETO_<TYPE>__PROXY_LOGIN` et `__PROXY_PASSWORD` (ou le fichier), avec les règles
  de Hermeto et un « : » refusé dans le login pour tous les types. Ils ne sont jamais journalisés, ni écrits dans les
  sorties, ni passés en argument.
  - **gomod** : fichier `netrc` (0600) et `GOAUTH=netrc` ;
  - **yarn 2+** : `npmAuthIdent` en base64 (0600) ;
  - **npm** : inchangé (réglages de npm, 0600) ;
  - **pip, pnpm, bundler, cargo** : en-tête Basic du client de closure, sous le préfixe du mandataire seulement.
- **`closure fetch`** : `--hermeto-proxies` et `--hermeto-config <fichier>`. Sans ces options, rien n'est lu (mesuré).
  `--hermeto-config` ignore et journalise les clés qu'il n'utilise pas, là où la façade les refuse.
- **URL à identifiants** : une URL de mandataire qui porte `@` est refusée sans être montrée.
- **SBOM** : les SBOM propres de closure n'ont pas de marque de mandataire (Q2) ; le `bom.json` façon Hermeto de la façade
  la garde.

## Écarts et limites nommés

- **Écarts avec Hermeto** :
  - go n'est pas relancé après un 401 ou un 403 ;
  - le client de closure n'envoie plus rien avec les identifiants après un 401 ou un 403 ;
  - pip : pas d'en-tête sur un fichier joint en direct ;
  - cargo : en-tête Basic au lieu du jeton de cargo ;
  - yarn : forme base64 au lieu de la forme claire (qui casse sur `${`) ;
  - « : » refusé dans le login pour gomod, yarn et cargo ;
  - blancs refusés pour gomod ;
  - identifiants avec un `GOPROXY` canonique refusés ;
  - deux types sur un même hôte : mêmes identifiants exigés (npm avec identifiants et pnpm sans, sur
    `registry.npmjs.org`, est refusé ; Hermeto, qui lit les identifiants par type (`config.py`:113-139), l'accepterait :
    lu, non mesuré, N) ;
  - préfixes emboîtés à identifiants différents refusés.
- **Prix mesurés** :
  - go envoie l'identifiant à tout chemin de l'hôte et du port du mandataire, et de nouveau après une redirection vers le
    même nom d'hôte sur un autre port (MG3a) ;
  - avec un mot de passe faux, yarn fait environ 810 demandes refusées en un lancement, npm 482 ; closure ne les relance
    pas, mais ne peut pas les arrêter ;
  - le client de closure coupe toutes les demandes munies d'identifiants, tous mandataires confondus, après un seul 401 ou
    403, même quand le 403 vient d'une politique sur un seul artefact (la raison le nomme).
- **closure tué** : le `netrc` de go (sous `tmp-go`) et les réglages de yarn (sous `tmp-yarn`), qui portent les
  identifiants, restent dans le dossier de sortie, comme `.tmp-npm` pour npm.
- **Statut provisoire** : l'en-tête du client de closure (pip, pnpm, bundler, cargo) vit jusqu'au chapitre « vrai binaire » de
  chaque type.
- **Banc** : les identifiants sont mesurés sur les captures du vrai Nexus servies par le mandataire de banc qui exige
  l'en-tête, pas sur un vrai Nexus authentifié.

## Défauts trouvés en route

- **Outil** :
  - fuite préexistante d'une URL de mandataire à `login:mdp@` en clair dans un refus, mesurée ; un premier masquage
    (`***@`) se contournait (mots de passe à `/`, `@`, `,`, `|`, mesuré après le rejeu 32, relecture du conseiller) ; une
    URL qui porte `@` n'est désormais jamais montrée (rejeu 33, MT-url sur dix cas) ;
  - une phrase fausse du cadrage sur les marques SBOM, corrigée par un additif, puis Q2.
- **Tests** : le cas du mauvais type de `--hermeto-config` supposait qu'un `3` YAML n'est pas une chaîne ; corrigé sur le
  modèle de la façade.
- **Banc** :
  - passage 1 des témoins : comparaison sans neutraliser le chemin du dossier du cas (cargo, pip), corrigée ;
  - script des témoins : `strace` inséré avant les variables d'environnement, vu à la relecture, corrigé avant le premier
    lancement.

## Après le rejeu 32 (relecture du conseiller, additif de 09:59:08Z)

- **Masquage contourné** (mesuré) : avec un mot de passe à `/` ou `|`, l'URL sortait entière ; à `,`, aussi ; à `@`, la
  fin du mot de passe restait. Correction : une URL de mandataire qui porte `@` n'est jamais montrée.
- **Raison de l'arrêt du client** : un 403 peut venir d'une politique sur un seul artefact. L'arrêt reste, mais chaque
  demande non envoyée nomme l'URL et le code qui l'ont causé, sans accuser les identifiants.
- **npm par `closure fetch` avec identifiants** : ajouté aux témoins.

## Rejeu 33 (après ces corrections)

`banc/rejeu_final.sh` sur `5c155336`, de 2026-12-08T10:09:52Z à 11:01:38Z, code 0, binaire `d1936318…`, journal
[resultats/rejeu-final-33.log](resultats/rejeu-final-33.log). Essai des témoins :
[resultats/mandataires-temoins-2-essai.txt](resultats/mandataires-temoins-2-essai.txt). Comparé ligne à ligne au rejeu 32 :

| Partie | Prédiction | Rejeu 33 |
|---|---|---|
| MT du rejeu 32 | inchangés, sauf la raison de MT-faux cargo (message de l'arrêt) | **tenue** : lignes identiques, raisons comprises, sauf MT-faux cargo (« not sent with the proxy credentials, after …/config.json: 401 », relue entière) et la fin variable du message de yarn |
| MT-url, pnpm et gomod, cinq mots de passe | refus avant toute demande ; ni « canari » ni « mdp » au journal | **tenue** : dix cas, code 8, aucune demande, 0, raison « URL not shown: it holds "@" » |
| MT-403 | refus ; un 403 ; au plus 8 demandes après ; raisons qui nomment l'archive et 403 | **tenue** : 6 demandes après le 403 (7 à l'essai), 25 raisons qui la nomment, aucune qui accuse les identifiants |
| npm (MT et MT-fetch-1) | juste égal à la base et à la façade ; sans et faux : refus, aucun canari, nombre (N) | **tenue** : 504 « juste », égal ; MT-fetch-1 npm égal à la façade ; sans et faux : 482 demandes refusées, raison qui nomme `E401` |
| `konflux_mandataire.sh` X5 `url-identifiants` | « URL not shown » | **tenue** |
| reste | identique au rejeu 32 aux écarts connus près | **tenue** : 18 paquets, 43 sur 43 ; écarts relus : commits datés, empreinte du binaire, connexions de yarn, ordre de l'oracle sur deux cas `generic` (déjà variable), archive nommée par l'échec pnpm du vrai Hermeto (`prodlib`, alterne) |

## Restes nommés, hors du chapitre

- Chapitres « vrai binaire » de pip, pnpm, bundler et cargo (ils devront donner les identifiants au vrai binaire).
- Vrai Nexus authentifié, si le propriétaire le veut.
- Au prochain changement de l'outil (pour ne pas imposer un rejeu à un commentaire) : l'en-tête de
  `internal/hermeto/config.go` dit encore « honoured for npm… refused for another requested type until the chapter », et
  l'enveloppe `rules` de la façade n'est plus appelée (`grep`).

## Validation

**Validé** : « Je valide », relevé `date -u` juste après la réponse : 2026-12-08T11:27:50Z. Points dits avec la question :
- identifiants mesurés sur le banc (captures du vrai Nexus, mandataire de banc exigeant l'en-tête), pas sur un vrai Nexus
  authentifié ;
- arrêt du client pour tous les mandataires après un seul 401 ou 403, même d'une politique sur un artefact ;
- go non relancé après un 401 ou un 403 ;
- avec un mot de passe faux, 810 demandes refusées pour yarn et 482 pour npm ;
- deux types sur un même hôte : mêmes identifiants exigés ;
- `--hermeto-config` tolérant, là où la façade refuse ;
- premier masquage contourné, URL à `@` jamais montrée ;
- identifiants laissés dans le dossier de sortie si closure est tué.
