# npm par le vrai npm : verdicts du rejeu 30

Le cadrage, les décisions, les mesures d'avant code, la conception et les témoins sont dans
[cadrage-npm-binaire.md](cadrage-npm-binaire.md).

Rejeu 30 : `banc/rejeu_final.sh` sur `bebd5c56`, de 2026-12-07T20:10:10Z à 20:50:59Z, code 0, binaire `d278d0b7…`, journal
[resultats/rejeu-final-30.log](resultats/rejeu-final-30.log). Il est comparé ligne à ligne au rejeu 29, dates, durées, chemins
temporaires et empreintes neutralisés.

## Verdicts des prédictions du rejeu

| Partie | Prédiction | Rejeu 30 |
|---|---|---|
| tests go | 17 paquets ok | **tenue** : 17 |
| `diff_fermetures.py` | 43 sur 43, dont les 5 cas npm téléchargés par npm | **tenue** : 43 sur 43 ; npm-setup-node 474 fichiers, npm-cache 584, npm-chalk 11, npm-fecha 3, npm-positif 3, tous égaux à l'oracle (`deps/`, `closure.json` octet pour octet, `bom.json` hors ajouts) |
| `temoins.py` | tous tenus, deux témoins npm rejugés | **tenue** : 6 sur 6. « archive npm modifiée » : l'oracle refuse, closure ne refuse rien. « integrity modifiée » : les deux refusent, et le refus de l'oracle est inclus |
| `temoins_suite.py` | inchangé | **tenue** : 7 sur 7 (N-npm-1, E tgz-npm `EINTEGRITY` à la construction) |
| `konflux_e2e.sh` | prefetch et construction en code 0 | **tenue**, dans les deux formats |
| `konflux_temoins.sh` | tous OK ; `proxy-identifiant` refusé par « Proxy password must be set » | **tenue** |
| `konflux_mandataire.sh`, npm (NB-X) | code 0 sous `unshare -rn` par les captures du vrai Nexus ; X1 identique hors marque ; recapture possible (N) | **tenue sans recapture** : code 0, 504 demandes servies en 200, 474 fichiers marqués, sortie identique hors marque, aucune URL du mandataire dans ce que lit la construction. Les 504 demandes portent sur 474 chemins distincts, dont 14 demandés plusieurs fois (30 demandes de plus que le client de closure ; journal du mandataire relu) |
| `url-sources` (X5) | refusé, par « URL not https on port 443 » | **tenue, mais pour une raison du banc** (son port 18443). Sur un mandataire en 443, l'entrée aurait passé : recul trouvé par la relecture du conseiller, corrigé après ce rejeu (voir « Après le rejeu 30 ») |
| `c2_backends.sh` | même annotation | **tenue** |
| `npm_temoins.sh` | T1 à T8 conformes | **tenue** : identifiants sans fuite, refus sur mot de passe faux, `yarnpkg` réécrit, O3, https sans `integrity`, version, `http://`, `inBundle`, canaris |
| reste | identique au rejeu 29 | **tenue**. Les seuls autres écarts sont étrangers au chapitre : connexions de yarn au vrai registre (réseau), ordre d'arrivée de l'oracle et de Hermeto sur les cas `generic` (l'oracle variait déjà entre les rejeux 28 et 29, relu ; closure donne une seule sortie à chaque rejeu), empreintes de commits datés |

## Ce qui change pour l'utilisateur de closure

- **Téléchargement** :
  - les archives du registre et https d'un package-lock sont téléchargées par le vrai npm 10 (node 22), sur une copie
    sans scripts ni `.npmrc`, un `npm ci` par triplet de plateforme ;
  - closure relit ensuite le cache de npm, contrôle chaque archive contre le verrou et l'écrit à la même place qu'avant ;
  - sur les 5 cas réels, `deps/` et `closure.json` sont égaux à l'oracle octet pour octet, et `bom.json` l'est hors ajouts.
- **Entrées git** : closure les clone toujours (`deps/git`). Il empaquette chaque commit en archive locale pour npm.
- **`--legacy-peer-deps`** : npm tourne d'abord sans. Il est relancé avec si l'échec est `ERESOLVE` ou `EUSAGE`, et le
  journal le dit.
- **Tout ou rien par paquet** : une entrée refusée, une archive absente du cache ou un échec de npm font refuser le
  paquet. Ses entrées restent au SBOM, refusées avec la raison du paquet.
- **https sans `integrity`** : refusée avant npm, sauf complément revu, dont l'empreinte devient l'`integrity` de la copie.
- **Mandataire** : celui du type npm est le registre de npm. Ses identifiants (`HERMETO_NPM__PROXY_LOGIN` et
  `__PROXY_PASSWORD`, ou `npm.proxy_login` et `npm.proxy_password`) sont donnés à npm dans son propre fichier de réglages
  (0600), jamais journalisés. Ceux d'un autre type demandé restent refusés, ceux d'un type non demandé sont ignorés.
- **Cache** : `--cache` et `CLOSURE_CACHE` ne sont pas lus pour les package-locks.
- **Exigences** : node 22 dans le `PATH` (le binaire, pas une cale), npm 10 à côté, ou `CLOSURE_NPM_CLI`. L'image de
  service doit les porter.

## Écarts et limites nommés

- npm contourne la liste d'hôtes et suit les redirections.
- Les entrées https hors registre sont jointes en direct, même sous mandataire.
- Sur une redirection vers le même nom d'hôte que le mandataire, npm renvoie les identifiants, y compris hors de son
  préfixe (NB-ID ID3).
- Un optionnel sauté pour `engines` fait refuser.
- Les archives git locales n'ont ni `.git` ni sous-modules, et `.gitattributes` s'applique.
- O3 relance sur `EUSAGE`, code générique.
- `.tmp-npm` n'est pas effacé si closure est tué.
- npm ne joint pas le mandataire comme le client de closure : une demande par chemin de `node_modules`.
- Une URL https hors registre sous le préfixe du mandataire, donnée par les sources, n'est plus refusée par la liste
  d'hôtes. Seuls le schéma, l'identifiant et le port le sont (décision « npm les télécharge »).
- `peerDependencies` d'un espace de travail sous O3 : non mesurées (N).

## Défauts trouvés en route

- **Code, par l'essai** : les liens d'espace de travail étaient lus comme des URL. C'est corrigé avant le rejeu.
- **Code, par la relecture du conseiller** :
  - les entrées incluses étaient prises pour des archives ;
  - la règle de Hermeto sur les specs n'était appliquée qu'à la racine (alignée sur Hermeto ; la dépendance git d'un paquet
    installé est couverte par un test unitaire, sans témoin réel) ;
  - `npm --version` tournait sans `--prefix` ;
  - une URL en `http://` n'était plus refusée ;
  - la raison d'un refus contenait le journal daté de npm.

  Tout est corrigé avant le rejeu.
- **Banc** :
  - deux défauts au passage 1 des vrais cas (`--include` omis, contrôle des versions en erreur) ;
  - une apostrophe manquante dans `rejeu_final.sh` (incident `1decffba`, corrigé dans `12b0a7f7`).

## Restes nommés, hors du chapitre

- Chapitre « mandataires » (décisions du 07/12) : identifiants pour gomod, yarn 2+, pip, cargo, bundler et pnpm ; mandataire
  et identifiants dans `closure fetch`.
- Autres versions de npm et de node.
- `lockfileVersion` 1.
- Projet réel à espaces de travail sans entrée git.

## Après le rejeu 30 (relecture du conseiller)

- **Recul corrigé** : une entrée https des sources sur l'origine (hôte et port) du mandataire npm est refusée avant npm,
  comme le chapitre mandataire l'avait validé. Sinon, son adresse irait dans `closure.json`, et npm lui enverrait les
  identifiants (`auth.js` : même hôte et port que le registre). Code : `sameOrigin` dans `runNpm`, avec un témoin unitaire.
- **Témoins ajoutés** :
  - T1c : identifiants par `--config-file`, et la variable l'emporte ;
  - T9 : cette entrée, sur 127.0.0.1:443 ;
  - T10 : `bin` d'un espace de travail absent de la copie ;
  - T1 cherche aussi dans l'environnement des processus enfants (`strace -v`).
- Ce changement de l'outil demande un rejeu complet (rejeu 31).

## Rejeu 31 (après la correction de l'origine du mandataire)

`banc/rejeu_final.sh` sur `c3e531bd`, de 2026-12-07T20:57:23Z à 21:38:45Z, code 0, journal
[resultats/rejeu-final-31.log](resultats/rejeu-final-31.log). Comparé ligne à ligne au rejeu 30 :
- **identique**, plus les lignes des témoins ajoutés, toutes conformes :
  - T1c fichier seul, et fichier faux avec variable juste : code 0, en-tête juste ;
  - T10 : code 0 ;
  - T9 : refus avant npm, aucune demande ;
- **seuls autres écarts** : l'ordre d'arrivée de l'oracle et de Hermeto sur les cas `generic`, qui variait déjà entre les
  rejeux 28, 29 et 30, et les empreintes de commits datés de `c2_backends.sh`.

Toutes les prédictions du rejeu 31 sont tenues.

## Validation

**Validé** : « Je valide », relevé `date -u` juste après la réponse : 2026-12-07T21:40:11Z. Points dits avec la question :
- les identifiants du mandataire sont mesurés sur le registre de banc qui exige l'en-tête, pas sur le vrai Nexus
  authentifié ;
- l'image de service devra porter node 22 et npm 10.
