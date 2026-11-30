# Témoin « yarn par Nix » : prédictions avant passage (2026-11-30T20:45:12Z)

Accord du propriétaire : « Oui, yarn par Nix ».

**Lu avant de prédire** :
- **nixpkgs `9de57ddb`** (`/nix/store/y4qwlnkq…-source`) fournit `yarn-berry_4` 4.19.0 (le projet épingle 4.18.1), `fetchYarnBerryDeps`, `yarnBerryConfigHook` et yarn-berry-fetcher 1.3.2 (source sur cyberchaos.dev, 1068 lignes de Rust, licence MIT). Tout vient du cache binaire, rien n'est compilé (9 chemins, 5,1 Mio).
- **Le patch hors ligne** (`berry-4-offline.patch`) fait échouer yarn s'il veut télécharger, n'accepte de dépendance git que fixée par un commit, et refuse une migration de verrou. Il ne touche pas au contrôle des empreintes.
- **`yarnBerryConfigHook`** :
  - il compare le `yarn.lock` de la source à celui du cache, et le `missingHashes` de la recette à celui du cache ;
  - il lance `yarn install --mode=skip-build`, puis `yarn install` une seconde fois, sauf si `YARN_ENABLE_SCRIPTS` vaut 0 ou false ;
  - le projet a `enableScripts: false` dans son `.yarnrc.yml`.
- **yarn-berry-fetcher `fetch`** :
  - il prend toutes les entrées réelles du verrou, sans filtre de plateforme (hors `workspace`, `patch` et `link`) ;
  - il contrôle chaque archive contre le `checksum` du verrou, ou contre `missingHashes`, et refuse sinon (« got wrong hash ») ;
  - un `missingHashes` incomplet ou en trop est refusé.
- **yarn-berry-fetcher `missing-hashes`** télécharge chaque entrée npm sans checksum, la convertit en zip et en calcule le sha512. Rien ne compare ce résultat à une référence : c'est une confiance au premier téléchargement, hors de toute dérivation, avec réseau.
- **Le verrou** : 666 entrées, dont 665 npm. 619 ont un checksum ; les 46 autres ont toutes des `conditions` de plateforme.
- **Le cache de Hermeto** : 622 zips. 619 correspondent aux checksums du verrou, les 3 autres non : `@rolldown/binding-linux-x64-gnu`, `@unrs/resolver-binding-linux-x64-gnu` et `lightningcss-linux-x64-gnu`. Le `nix-inputs/yarn-cache` du flake de test2 lui est identique, octet pour octet.

**Montage** :
- une expression séparée dans `~/.cache/supply-chain-argo-l3/test2-temoin/yarn-nix.nix` ; ni test2 ni git ne sont touchés ;
- même source (`iqip331m…`), `nodejs_24` de nixpkgs, `yarn build` (`vite build`, sortie `./static`).

**Prédictions** :
- **Y1** : `missing-hashes` donne 46 empreintes. Celles des 3 paquets linux-x64 sont égales au sha512 des 3 zips de Hermeto.
- **Y2** : la FOD échoue d'abord avec l'empreinte factice, puis aboutit. Le cache contient 665 zips, le `yarn.lock` et `missing-hashes.json`.
- **Y3** : les 619 zips à checksum ont les mêmes noms que ceux de Hermeto et sont identiques octet pour octet.
- **Y4** : les 3 zips linux-x64 sont identiques à ceux de Hermeto.
- **Y5** : `nix build --rebuild` de la FOD redonne la même empreinte.
- **Y6** : l'interface web construite avec yarn 4.19.0 est identique à `5y4fk35m…` (`diff -r` vide, 26 fichiers).
- **Y7** : le journal de construction montre yarn 4.19.0. La seconde installation tourne, mais aucun script de cycle de vie n'est lancé (`enableScripts: false`).
- **Y8** : le binaire `proxyVendor` reconstruit avec cette interface a le même SHA-256 que `8a6a8bf6…`.

## Verdicts (2026-11-30T20:52:12Z)

- **Y1 en partie** (20:45:25 à 20:45:29Z) :
  - 45 empreintes, pas 46. La 46e entrée sans checksum est `fsevents@patch:…` (macOS), un `patch:` que l'outil exclut.
  - Les 3 paquets linux-x64 ont l'empreinte des zips de Hermeto.
  - Le `yarn.lock` de la source Nix est celui du clone.
- **Y2 en partie** (20:46:11 à 20:46:30Z) :
  - la passe 1 échoue comme voulu ; la passe 2 aboutit (`sha256-T2h9gO4WU1idT5HcAOoC2zV5W2dgwUoT8QgTnagtHvo=`, `/nix/store/na1cpkz1…-offline`) ;
  - le cache compte **661** zips, pas 665, soit 691 Mo. Les 661 sha512 sont tous attendus : 616 checksums du verrou et 45 de `missing-hashes`.
  - 3 checksums du verrou n'ont pas de zip : les `patch:` intégrés à yarn (typescript 5.8.3, resolve 2.0.0-next.5, resolve 1.22.10), que yarn reconstruit à l'installation ;
  - `yarn.lock` et `missing-hashes.json` du cache sont égaux à ceux de la recette.
- **Y3 démentie sur les noms, tenue sur le contenu** :
  - les noms diffèrent : Nix termine par les 10 premiers caractères du sha512, yarn et Hermeto par `10c0` ;
  - par contenu, 619 sha512 sont communs à Nix et Hermeto. Comme le sha512 de chacun figure dans le verrou ou dans `missing-hashes`, les octets sont les mêmes.
  - Hermeto a seul les 3 zips `patch:`. Nix a seul 42 zips, tous des autres plateformes (dans `missing-hashes`).
- **Y4 tenue** : les 3 zips linux-x64 sont identiques (sha512 égaux).
- **Y5 tenue** : `--rebuild` aboutit (« checking outputs », code 0) : même empreinte.
- **Y6 tenue** (20:47:44Z) : `qhkv8q58…-traefik-webui-3.0.0-yarn-nix`, 26 fichiers, `diff -r` vide face à `5y4fk35m…`.
- **Y7 tenue** :
  - `yarn --version` donne 4.19.0 ;
  - le crochet valide `yarn.lock` et `missing-hashes.json` ;
  - la seconde installation tourne. YN0004 « all build scripts have been disabled » apparaît pour msw et unrs-resolver : aucun script lancé ;
  - `patchShebangs` réécrit des shebangs dans `node_modules`, dans le bac à sable seulement.
- **Y8 tenue** (fin à 20:51:40Z) : `x6fpg8fn…-traefik-3.0.0-nix-proxyvendor`, SHA-256 `8a6a8bf6…`, égal au binaire construit avec l'interface issue du cache de Hermeto.
