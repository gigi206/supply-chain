# Témoin « SBOM yarn depuis le cache de Nix » : prédictions avant passage (2026-11-30T21:00:04Z)

Accord du propriétaire : « Oui, lancer le plugin » (téléchargement et exécution d'un paquet).

**Lu avant de prédire** :
- **Le paquet** `@cyclonedx/yarn-plugin-cyclonedx` 3.4.0, téléchargé dans `plugin-dl/` :
  - 182 744 octets, sha512 égal à l'integrity du registre (tarball et métadonnées viennent du même registre) ;
  - 8 fichiers, aucune dépendance, licence Apache-2.0 ;
  - signature du registre et attestation de provenance présentes, non vérifiées.
- **Son point d'entrée** `bin/cyclonedx-yarn-cli.js` lance `yarn cyclonedx …` avec `YARN_PLUGINS` pointant vers `yarn-plugin-cyclonedx.cjs`. Le `yarn` est celui du `PATH`.
- **Le SBOM de référence** (`sbom-pipeline/out/yarn.cdx.json`) :
  - 661 composants, dont les 45 de `missing-hashes`, tous avec une licence déclarée (34 MIT, 11 MPL-2.0) ;
  - produit par yarn 4.18.1 et le plugin 3.4.0.
- **D'où viennent ces 45** : aucune trace locale. `hermeto-src/webui/.yarn/cache` a 622 zips, dont 0 darwin ; `node_modules` n'a que les paquets linux-x64 ; `~/.yarn/berry/cache` est absent. Le passage du propriétaire (`yarn dlx`, réseau ouvert) les a donc obtenus au moment du SBOM ; la manière exacte reste N.

**Montage** :
- **Copie de travail** : le dossier `webui` de la source Nix, copié dans `yarn-sbom/`, avec un `HOME` privé.
- **`PATH` réduit** : le yarn 4.19.0 hors ligne de nixpkgs (`qmvs1kxr…`), Node 24.22.3 du store, `/usr/bin` et `/bin`.
- **Réseau coupé** (`unshare -rn`) pendant l'installation et pendant le plugin.
- **Mêmes étapes que le crochet de nixpkgs** : `enableTelemetry false`, `enableGlobalCache false`, copie du cache de Nix (661 zips) dans `.yarn/cache`, puis `yarn install --mode=skip-build`.
- **Cas A** : le plugin tourne sur le cache tel que l'installation le laisse.
- **Cas B** : les 661 zips de Nix sont remis dans `.yarn/cache` (ajout des manquants), puis le plugin est relancé.
- **Comparaison** : documents entiers, triés par `jq -S`, sans `serialNumber`, `metadata.timestamp` ni `metadata.tools`. `metadata.tools` est comparé à part.

**Prédictions** :
- **Q1** : l'installation hors ligne aboutit. Le cache passe à 622 zips : 661 − 42 + 3 `patch:`.
- **Q2** (cas A) : le plugin échoue, ou bien son SBOM perd les 42 paquets d'autres plateformes, leurs manifestes étant absents et le réseau coupé.
- **Q3** (cas B) : le plugin aboutit. Son SBOM égale la référence : 661 composants, mêmes PURL, versions et licences, 1688 arêtes, 46 dépendances directes, diff vide hors champs retirés.
- **Q4** : le plugin n'ajoute aucun fichier dans `.yarn/cache`, dans aucun des deux cas.
- **Q5** : `metadata.tools` donne le même plugin 3.4.0, mais yarn 4.19.0 au lieu de 4.18.1.

## Verdicts (2026-11-30T21:01:32Z), passage de 21:00:25 à 21:00:54Z

- **Q1 tenue** :
  - installation code 0 (yarn 4.19.0, Node v24.22.3, réseau coupé) ;
  - journal : « 3 packages were added to the project, and 42 were removed » ;
  - 622 zips ensuite.
- **Q2 tenue, par échec** : le plugin s'arrête (code 1) sur « Missing sources for @rolldown/binding-android-arm-eabi@npm:1.2.15 ». C'est le refus de télécharger du yarn hors ligne : le plugin lit le manifeste de chaque paquet du verrou, y compris ceux des autres plateformes. Aucun SBOM n'est écrit.
- **Q3 tenue** :
  - le plugin aboutit (code 0) ;
  - 661 composants, 661 licences, 0 empreinte, 1688 arêtes, 46 directes ;
  - **0 ligne différente** sur le document entier, trié, sans `serialNumber`, `metadata.timestamp` ni `metadata.tools`.
- **Q4 en partie** :
  - le cas A a ajouté un fichier, `fsevents-patch-6b67494872-6a4a131166.zip`, que yarn a fabriqué sur place (`patch:` intégré ; aucun réseau) ;
  - le cas B n'a rien ajouté, et ce fichier était déjà présent (665 zips avant B, soit 622 + 1 + 42).
- **Q5 tenue** : plugin 3.4.0 et cyclonedx-library 10.1.0 des deux côtés ; yarn 4.19.0 contre 4.18.1.

**Conséquence** : le plugin a besoin des archives de toutes les plateformes.
- Le cache de Nix (661 zips) les contient, et le SBOM se fait alors hors réseau, à l'identique de la référence.
- Le cache de Hermeto (622) ne les contient pas. Le passage du propriétaire, réseau ouvert, a donc dû les obtenir au moment du SBOM, sans checksum dans le verrou pour les contrôler (manière exacte : N).
- Côté Nix, ces 45 paquets ne sont contrôlés que par `missing-hashes`, produit au premier téléchargement.

## Erratum et additif sur relecture du conseiller (2026-11-30T21:03:47Z)

- **Erratum** : le cas B n'a pas tourné sur « le cache de Nix (661 zips) ».
  - Il a tourné sur 665 zips : les 622 laissés par l'installation, plus le zip fsevents fabriqué au cas A, plus les 42 remis.
  - L'état d'installation et `node_modules` étaient présents.
  - Le SBOM sur le cache brut de Nix n'est donc pas encore mesuré. Le constat sur le pipeline du propriétaire est déduit, pas observé.
- **C1** : copie neuve de `webui` (source Nix) avec le cache brut de la FOD (661 zips), `enableGlobalCache false`, **sans installation**, réseau coupé, même plugin.
  - Prédiction : le plugin aboutit, et son SBOM égale la référence (0 ligne de diff).
  - Incertain : le plugin peut exiger un état d'installation, ou les 3 zips `patch:` absents de la FOD.
- **C2** : copie du projet de test2 `hermeto-src/webui` sans `node_modules`, soit ses 622 zips de Hermeto et son `install-state.gz`, avec `enableGlobalCache false`, réseau coupé, même plugin.
  - Prédiction : échec « Missing sources » sur un paquet d'une autre plateforme, comme au cas A.

## Verdicts de C1 et C2 (2026-11-30T21:04:13Z), passage de 21:03:47 à 21:03:58Z

- **C1 tenue** :
  - départ : 661 zips, ni état d'installation ni `node_modules` ;
  - le plugin aboutit (code 0) : 661 composants, 661 licences, 1688 arêtes, 46 directes ;
  - **0 ligne différente** face à la référence ;
  - yarn a fabriqué sur place 4 zips `patch:` (fsevents, resolve ×2, typescript) et écrit un `install-state.gz` ; `node_modules` n'a pas été créé et n'est pas nécessaire.
  - Le SBOM se fait donc directement sur la sortie de la FOD, hors réseau, sans passer par l'installation du crochet.
- **C2 tenue** :
  - départ : 622 zips de Hermeto, avec état d'installation ;
  - le plugin échoue (code 1) sur « Missing sources for @rolldown/binding-android-arm-eabi@npm:1.2.15 » ;
  - fichier ajouté : le zip `patch:` de fsevents ;
  - **observé** : le cache de Hermeto ne suffit pas au plugin hors réseau. Le passage du propriétaire, réseau ouvert, a obtenu ces paquets en ligne ; la manière exacte reste N.
- Copies de travail effacées ; test2 non modifié (0 fichier depuis 19:57Z).
