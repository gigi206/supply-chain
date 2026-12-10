# pnpm par le vrai pnpm : verdicts du rejeu 35

Le cadrage, les mesures d'avant code (phases 1 à 5, PB-*), les décisions (D-P2 à D-P6, D-P3 confirmée deux fois, SHA-256
« Accepter, nommé »), la conception, les additifs, l'essai, les contrôles d'avant rejeu et les prédictions sont dans
[cadrage-pnpm-binaire.md](cadrage-pnpm-binaire.md).

Rejeu 35 : `banc/rejeu_final.sh` sur `946caa34`, de 2026-12-10T19:47:39Z à 20:38:42Z, code 0, binaire `ba16a270…`, vrai pnpm
12.26.0 (`~/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm`, `95bf6454…`), journal
[resultats/rejeu-final-35.log](resultats/rejeu-final-35.log). Il est comparé ligne à ligne au rejeu 34, dates, durées, chemins
temporaires et empreintes neutralisés. Après le rejeu, sur le même binaire : `mandataires_temoins.sh` rejoué seul après
correction du banc MT-fetch-0 (`60db6e6d`), [resultats/mandataires-temoins-35b.txt](resultats/mandataires-temoins-35b.txt) ;
`c2_natif_identique.sh` (que `rejeu_final.sh` n'appelle pas) entre le binaire du rejeu 34 et celui du 35,
[resultats/c2-natif-35.txt](resultats/c2-natif-35.txt). Journaux des bancs touchés : `resultats/*-35.txt`.

## Verdicts des prédictions du rejeu

| Banc | Prédiction | Rejeu 35 |
|---|---|---|
| tests go | 19 paquets ok | **tenue** |
| `diff_fermetures.py` | 43 sur 43 ; pnpm-ni et pnpm-defu comparés au verrou : code 0, 0 refus, rien hors du magasin, clés = `integrity` (522, 500), sha512 = nom ; `bom.json` : écart limité aux SHA-256 (additif de 19:09) | **tenue** : 43 sur 43 ; 10 522 et 8 737 fichiers, 0 sha512 faux, clés 522 et 500 égales au verrou, `closure.json` égal au disque ; `bom.json` égal à l'oracle hors ajouts une fois retirés 522 et 500 SHA-256 ; licences 522 et 500 (ajouts) |
| `pieces_e_types.sh` pnpm | construit par env seul (+396) ; témoin : fichier du magasin altéré à date remise refusé par `closure env`, pnpm non lancé | **tenue** : +396, typescript@6.0.3 ; « sha256 differs from closure.json », pnpm non lancé |
| `konflux_pnpm.sh` | prefetch code 0, cinq variables ; +396 ; date neuve : refus ; date remise : installé (prix accepté) | **tenue** : prefetch code 0 (`pnpm_config_store_dir`, `_offline`, `PNPM_CONFIG_TRUST_LOCKFILE`, `_frozen_store`, `_manage_package_manager_versions`), aucun chemin d'écriture lu ; +396 ; date neuve : code 1, « snapshot not present » ; date remise : code 0, **fichier altéré installé** |
| `konflux_mandataire.sh` pnpm X1, X2 | X1 égal de pnpm ; 522 archives et 1 `/pnpm` (404) | **tenue** : 10 522 fichiers, égal de pnpm, 522 marqués avec mandataire ; X2 522 × 200 et 1 × 404 (`/repository/npm-proxy/pnpm`) |
| X5 `altere`, `redirige`, `sans-repli` (client de closure, sur bundler) | refus : empreinte, redirection hors liste, 404 sans repli | **tenue** : « sha256 digest mismatch » ; « redirect outside the reviewed list » ; 404, une seule demande |
| X5-pnpm `altere`, `redirige`, `sans-repli` | refus `ERR_PNPM_TARBALL_INTEGRITY` ; **code 0** (recul accepté) ; refus (404) | **tenue** : 523 lignes `ERR_PNPM_TARBALL_INTEGRITY` ; `redirige` code 0, bom.json écrit, pnpm a suivi le 302 ; refus, 404 sur `/pnpm` et sur l'archive |
| X5 `identifiant`, `url-identifiants`, `http`, `liste-gomod`, `pip-index-hors`, `url-sources` | inchangés | **tenue** |
| X5 `cargo-dl-hors` | refus par la porte | **tenue, et pour la bonne raison** : au rejeu 34 il refusait par « cargo: not found in PATH » (corrigé après coup), ici « dl … is not on the proxy's origin » dans le rejeu même |
| `pnpm SPDX` | 522 paquets avec `sourceInfo` | **tenue** (marque explicite) |
| MT-base, MT-juste pnpm | code 0 ; 522 « juste » (+1 `/pnpm` 404) ; égal de pnpm | **tenue** : égal (10 527 fichiers) ; canaris 0, 0 dans les `execve` des enfants (4 relus) |
| MT-sans, MT-faux pnpm | 2 demandes « sans » ; 2 « fausse » | **tenue** pour MT-sans (2) ; MT-faux : 2 au rejeu, **3** au second passage (cause N) ; canaris 0 |
| MT-403 bundler (client de closure) | raisons qui nomment l'archive et 403, aucune n'accuse les identifiants | **tenue** : au rejeu, 78 refus « after … : 403 » ; au second passage le 403 arrive en dernier : un seul refus, « …actionpack-8.1.3.gem: 403 », que le motif du banc ne compte pas (ordre d'arrivée) ; 0 accusant les identifiants |
| MT-403 pnpm | code non nul, raison de pnpm nommant l'archive et 403 | **tenue** : « Tarball server returned HTTP 403 for …typescript-6.0.3.tgz » ; 0 accusant les identifiants |
| MT-fetch-0 | égal de pnpm | **fausse au rejeu, changement de comportement de l'outil** : même commande et même environnement (`SSL_CERT_FILE` sur la seule autorité du banc, sans mandataire pnpm, vrai registre) : code 0 au rejeu 34, codes 2 et 2 au rejeu 35, « invalid peer certificate: UnknownIssuer » : pnpm prend `SSL_CERT_FILE` comme seules racines (cause du code 0 du client de closure au rejeu 34 : N). Avec un fichier qui réunit le magasin du système et l'autorité du banc (banc changé, `60db6e6d`) : codes 0 et 0, égal de pnpm (10 525 fichiers). Limite acceptée (« Accepter, nommé », cadrage) ; témoin PT16 |
| MT-fetch-1 pnpm, MT-fetch-2, MT-fetch-3, MT-url pnpm | égal de pnpm ; inchangés | **tenue** : deps égal de pnpm, `closure.json` égal (hors `index.db`), SBOM égaux ; MT-fetch-3 refus du login seul et gomod non demandé journalisé |
| `file_racine.sh` pnpm | closure : ok admis, absent, altéré, dossier refusés avant pnpm ; façade code 8 | **tenue** |
| `local_racine.sh` pnpm | dedans admis, hors refusé | **tenue** |
| `chemins_file.sh` pnpm | admis : « lecture passée » puis code 2 (pnpm sans réseau) ; refusé « path outside the sources » | **tenue, raison différente** (vue aux contrôles) : code 2 immédiat par D-P5, le verrou `pnpm_e2e_v10` de Hermeto portant une archive distante (`semver` depuis github) |
| `c2_backends.sh` | annotations inchangées | **tenue** (identique au rejeu 34 hors commit de la source) |
| `c2_natif_identique.sh` L8 | **écart prévu** pour la partie pnpm | **tenue** : `closure.json`, `bom.json`, `bom.spdx.json` de c2 diffèrent ; l'écart se limite à pnpm (l'archive `npm/is-number/-/…` de pnpm remplacée par 5 fichiers du magasin ; composant `pkg:npm/is-number@7.0.0` sans SHA-256) ; e2e identique |
| `pnpm_temoins.sh` | PT0 à PT15 | **tenue**, 16 sur 16 (table suivante) ; rejoué seul après la décision sur l'autorité TLS, avec PT16 : 17 sur 17 ([resultats/pnpm-temoins-35b.txt](resultats/pnpm-temoins-35b.txt)) |
| SPDX, CycloneDX | inchangés | **tenue** : 68 documents sans faute ; CycloneDX 90 valides sur 90 |
| reste | identique au rejeu 34 aux écarts connus près | **tenue** : hors pnpm, seuls diffèrent les outils de référence (sorties de l'oracle d'un passage à l'autre dans C13, `deps/` de Hermeto dans C14), des dates, des commits de sources de banc et des durées |

## Verdicts des témoins PT (`banc/pnpm_temoins.sh`, rejeu 35)

| Témoin | Prédiction | Rejeu 35 |
|---|---|---|
| PT0 projet de banc (archive locale) | code 0 | **tenue** : une clé, 5 fichiers |
| PT1 cale de mise | refus | **tenue** : « which is not a pnpm binary » |
| PT2 `patchedDependencies`, PT3 `configDependencies` | refus avant pnpm | **tenue** |
| PT4 entrée git, PT5 `tarball` distant | refus D-P5 | **tenue** |
| PT6 archive locale hors du paquet | refus | **tenue** : « outside the package » |
| PT7 `.pnpmfile.cjs` et `preinstall` canaris | non lancés | **tenue** : 0 canari |
| PT8 `.npmrc` à port mort | non lu | **tenue** : 0 connexion au port 9 ; `.npmrc` cherché dans la copie : ENOENT |
| PT9 parent à `pnpm-workspace.yaml` | code 0 | **tenue** |
| PT10 `overrides` gardé, accordé au verrou | code 0 | **tenue** |
| PT11 pnpm de banc qui altère un fichier du magasin | refus sha512 | **tenue** |
| PT12 `index.db` altéré après `closure fetch` | refus de `closure env` | **tenue** : « sha256 differs from closure.json » |
| PT13 `index.db-wal` ajouté | refus de `closure env` | **tenue** : « not listed in closure.json » |
| PT14 paquet optionnel altéré | refus par la porte de clés | **tenue** : « 1 missing (left out by pnpm …) » |
| PT15 projet épinglé (10.33.4) | aucune demande `/pnpm/-/` | **tenue** : 0 (une demande de métadonnées `/pnpm`) ; épinglage journalisé |
| PT16 `SSL_CERT_FILE` sur la seule autorité du banc, sans mandataire (ajouté après la décision) | refus, « UnknownIssuer » | **tenue** (second passage) |

## Prix et limites, nommés

- **Forme pnpm (D-P3)** : la fermeture des paquets pnpm est le magasin de pnpm 12 (`deps/pnpm/store/v11`), plus de `.tgz` ;
  l'archive est contrôlée contre le verrou **par pnpm seul** ; closure contrôle les fichiers (sha512 = nom) et les clés de
  l'index (= `integrity` du verrou, tout ou rien pour tous les paquets pnpm d'une demande).
- **SBOM** : plus de SHA-256 d'archive pour les composants pnpm (accepté, « Accepter, nommé ») ; SHA-512 du verrou et licences
  gardés (licences lues dans le `package.json` installé, lié au magasin par son sha512). Hermeto n'écrit ni empreinte ni licence.
- **Autorité TLS** (« Accepter, nommé », décision du propriétaire) : pnpm prend le `SSL_CERT_FILE` de l'appelant comme
  **seules** racines (MT-fetch-0, PT16) ; npm et yarn 2+ y ajoutent les racines de node (« Magasin système », YR-A3, YR-A6) ;
  Hermeto 0.64.0 passe dans ce cas (PB-T1) : **écart avec Hermeto**. Un appelant qui pose `SSL_CERT_FILE` pour une autorité
  d'entreprise, sans mandataire pnpm, voit `closure fetch` échouer là où il passait au rejeu 34 ; il doit donner un fichier qui
  réunit le magasin du système et son autorité. cargo et go reçoivent aussi le `SSL_CERT_FILE` de l'appelant : leur
  comportement dans cette configuration est N.
- **Licences** : relues pour pnpm-ni et pnpm-defu avec le binaire du rejeu 34 (`closure-rejeu34`, 2026-12-10T20:53:15Z) :
  licences identiques composant par composant (522 et 500).
- **Reproductibilité** : `index.db` change d'un lancement à l'autre ; `closure.json` aussi (taille et sha256 d'`index.db`) ;
  « égal » de pnpm défini et éprouvé (CR-2).
- **Construction par le chemin Konflux** (sans `closure env`) : un fichier du magasin altéré **à date remise** est installé par
  pnpm (`konflux_pnpm.sh`) ; par `closure env`, il est refusé (pièce E).
- **Liens durs** : pnpm lie le magasin dans `node_modules` à la construction (9 598 fichiers à `nlink` ≥ 2, CR-4) ; une
  construction qui écrit dans `node_modules` modifie la fermeture.
- **Redirections** : pnpm suit un 302 hors du préfixe du mandataire (X5-pnpm `redirige` code 0), sans renvoyer `Authorization`
  (PB-M) ; recul face à la règle du client de closure.
- **D-P5** : entrées git et `tarball` distantes refusées ; un scénario du corpus de Hermeto (`pnpm_e2e_v10`) est donc refusé par
  closure fetch ; la façade garde ses refus d'avant (code 8 pour toute entrée hors registre).
- **Version** : pnpm 12.26.0 seul mesuré ; la version épinglée par le projet est ignorée (bascule coupée, D-P2), au
  téléchargement comme à la construction.
- **Non mesurés** : espaces de travail à plusieurs projets ; plusieurs paquets pnpm dans une demande (magasin partagé, tout ou
  rien) ; jsr ; `requireAuthentication` du Nexus du propriétaire ;
  `nexus_capture.sh` (marques face à Hermeto sur le vrai Nexus, Z3 pnpm) non rejoué.
- **Écarts de forme** : `closure.json` écrit `"url": ""` pour les fichiers du magasin (la conception disait « sans `url` ») ;
  `closure env` garde `pnpm_config_registry` (registre `file:` sur `deps/npm`) dans le bloc npm, sans effet pour un projet
  pnpm seul.
- **Défaut de banc vu au rejeu** : le motif de MT-403 ne compte que les refus « after … : 403 ».
- **Binaire** : le binaire des contrôles (`76987c14`, `e59180c9`) et celui du rejeu (`ba16a270`, `946caa34`) diffèrent, bien que
  le seul changement de code entre eux soit un commentaire (`cf717acb`) : cause N ; le rejeu 35 couvre le binaire final.

## Validation

- **« Je valide »** (relevé `date -u` juste après la réponse : 2026-12-10T21:08:12Z) : chapitre pnpm clos ; état en vigueur et additif de
  l'ADR 0009 passés à validé (statut de l'ADR inchangé : Proposé).
