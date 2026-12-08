# Mandataires et identifiants : verdicts du rejeu 32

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
| MT-url | refus avant toute demande, `***@`, aucun canari | **tenue** : code 8, aucune demande |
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
  - deux types sur un même hôte : mêmes identifiants exigés ;
  - préfixes emboîtés à identifiants différents refusés.
- **Prix mesurés** :
  - go envoie l'identifiant à tout chemin de l'hôte et du port du mandataire, et de nouveau après une redirection vers le
    même nom d'hôte sur un autre port (MG3a) ;
  - yarn, avec un mot de passe faux, fait environ 810 demandes refusées en un lancement ; closure ne le relance pas, mais
    ne peut pas l'arrêter.
- **Statut provisoire** : l'en-tête du client de closure (pip, pnpm, bundler, cargo) vit jusqu'au chapitre « vrai binaire » de
  chaque type.
- **Banc** : les identifiants sont mesurés sur les captures du vrai Nexus servies par le mandataire de banc qui exige
  l'en-tête, pas sur un vrai Nexus authentifié.

## Défauts trouvés en route

- **Outil** :
  - fuite préexistante d'une URL de mandataire à `login:mdp@` en clair dans un refus, mesurée, corrigée (`***@`), témoin
    MT-url ;
  - une phrase fausse du cadrage sur les marques SBOM, corrigée par un additif, puis Q2.
- **Tests** : le cas du mauvais type de `--hermeto-config` supposait qu'un `3` YAML n'est pas une chaîne ; corrigé sur le
  modèle de la façade.
- **Banc** :
  - passage 1 des témoins : comparaison sans neutraliser le chemin du dossier du cas (cargo, pip), corrigée ;
  - script des témoins : `strace` inséré avant les variables d'environnement, vu à la relecture, corrigé avant le premier
    lancement.

## Restes nommés, hors du chapitre

- Chapitres « vrai binaire » de pip, pnpm, bundler et cargo (ils devront donner les identifiants au vrai binaire).
- Vrai Nexus authentifié, si le propriétaire le veut.
