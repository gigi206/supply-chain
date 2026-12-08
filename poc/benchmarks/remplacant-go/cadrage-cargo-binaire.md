# cargo téléchargé par le vrai cargo : cadrage et prédictions, à sec

Écrit le 2026-12-08, après la décision du propriétaire « cargo (Reco.) » (relevé `date -u` juste après la réponse :
2026-12-08T11:32:15Z), **avant le premier lancement de cargo** et avant tout code.

- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md). Chapitres clos : gomod, yarn 2+, npm,
  mandataires ([etat-en-vigueur.md](etat-en-vigueur.md)).
- **Pourquoi cargo** (reco relue par le conseiller) : Hermeto lance déjà cargo, donc closure fait aujourd'hui moins que
  Hermeto sur ce type ; le binaire est sur l'hôte ; ce n'est pas un point dur. **Ce n'est pas un type du service** :
  sample-app n'utilise que gomod et npm (`banc/rejeu_final.sh`:43). Ce chapitre est de la complétude.
- **Code de Hermeto** (GPL) : lu, jamais copié ; seules des références fichier:ligne figurent ici (Hermeto 0.64.0,
  `hermeto/core/package_managers/cargo/`).

## 1. Lectures préalables (non prédites)

### Ce que fait Hermeto

- **Commande** : `cargo vendor --locked --versioned-dirs --no-delete --respect-source-config <sortie>/deps/cargo`, lancée dans
  le dossier du paquet (`main.py`:113-152). Sa sortie est donc un dossier `vendor/` **dépaqueté**, pas les `.crate`.
- **Environnement** : la seule variable `CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow`, « pour que cargo ne lance pas
  rustc » (`main.py`:144-145). `run_cmd` passe ce dictionnaire tel quel à `subprocess.run` (`utils.py`:33-55) : ni `PATH`, ni
  `HOME`, ni `CARGO_HOME` (ce que cargo en fait sans `HOME` : N).
- **Réglages du projet** : `.cargo/config` et `.cargo/config.toml` réduits à `[registries]` (`index`, `token`,
  `credential-provider` limité à `cargo:token`) pendant le lancement, puis remis (`config.py`:123-166, 189-248).
- **Dossiers parents** : leurs `.cargo/config*` sont **renommés** le temps du lancement, puis remis (`config.py`:79-120).
  Hermeto modifie donc des fichiers hors de la copie des sources.
- **Mandataire** : `source.crates-io.replace-with = "cargo-proxy"`, `registries.cargo-proxy.index = "sparse+<url>"`, et avec
  un login le jeton `Basic base64(login:mdp)` et `registry.global-credential-providers = ["cargo:token"]`
  (`config.py`:53-76, 169-186).
- **Verrou désaccordé** : refus en mode strict ; en mode permissif, `cargo generate-lockfile` puis nouvel essai
  (`main.py`:155-202). closure ne connaît que le mode strict.
- **Construction** : un fichier de projet pointe `source.vendored-sources.directory` vers `${output_dir}/deps/cargo`
  (`config.py`:251-265).

### Ce que fait closure aujourd'hui

- **Lecteur** : `Cargo.lock` version 3 ou 4 ; sources crates.io (`registry+…crates.io-index`, `sparse+https://index.crates.io/`)
  et git à commit entier ; toute autre source est refusée (`lockfiles/others.go`:208-312).
- **Téléchargement** : le client de closure joint `https://static.crates.io/crates/<n>/<n>-<v>.crate`, contrôle le sha256 du
  `checksum` de `Cargo.lock`, écrit `deps/cargo/<n>-<v>.crate` (`closure/sources.go`:124-131). Sous mandataire, la règle
  `cargo` passe par le `dl` du `config.json` du mandataire (`network/proxy.go`:211-248).
- **Dépendances git** : clonées par le vrai git, crochets coupés, références relevées dans `Cargo.lock` (`closure/git.go`:268-283).
- **Construction** (pièce E) : `closure env` dépaquette chaque `.crate` en `vendor/<n>-<v>/` avec son `.cargo-checksum.json`,
  et écrit un `config.toml` de `CARGO_HOME` (crates.io remplacé par ce dossier ; hors ligne, ou git par la ligne de commande
  vers les dépôts de la fermeture) (`environment/managers.go`:22-65).
- **Crates des sdists de pip** : par le client de closure (`CargoText`), hors de ce chapitre.

### Cas cargo du banc (`~/.cache/supply-chain-argo-l3/fermetures/reel`)

- `cargo-ripgrep` (64 paquets) et `cargo-fd` (89), sans dépendance git ; chacun a un `.cargo/config.toml` qui ne porte que des
  `rustflags` de cible.
- `git/cargo-rand`, `cargo-randr`, `cargo-uuid`, `cargo-yazi` : dépendances git (rand : 4 sources git ; yazi : 1).
- Comparaison à l'oracle gelé : `diff_fermetures.py` (cas `cargo-*`) ; construction hors réseau de fd : `pieces_e.sh`.

### cargo sur l'hôte (relevé du 08/12)

- `~/.cargo/bin/cargo` est un **lien vers rustup** ; mise ajoute ses cales devant (`~/.local/share/mise/shims/cargo`).
- Le vrai binaire : `~/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin/cargo`, `cargo 1.99.1 (5f94df478 2026-08-27)`.
- `CARGO_HOME/registry/cache/<registre>/` garde des `.crate` (relevé : `index.crates.io-1949cf8c6b5b557f`, et un dossier
  `127.0.0.1-…` d'un banc précédent).

## 2. Conception proposée (à sec, à revoir après les mesures)

1. **Binaire** : le vrai cargo, jamais une cale. Une cale rustup lit le `rust-toolchain.toml` du projet et peut aller
   chercher une autre chaîne (prédiction, CB-R) : c'est le `GOTOOLCHAIN` de cargo. closure le cherche comme go et node
   (`CLOSURE_CARGO` ou le `PATH`, cale refusée), et le journal donne sa version.
2. **Commande** : `cargo fetch --locked` plutôt que `cargo vendor` (D-C1). `fetch` laisse les `.crate` d'origine dans
   `CARGO_HOME/registry/cache` ; closure les relit, contrôle chacun contre `Cargo.lock` et les écrit à la même place
   qu'aujourd'hui (`deps/cargo/<n>-<v>.crate`), comme npm (« Remettre la forme »). La sortie, l'oracle et la construction ne
   changent pas.
3. **Copie et environnement** : copie jetable sous la sortie, **sans aucun `.cargo/`** du projet (closure refuse déjà toute
   source autre que crates.io et git : les `[registries]` que Hermeto garde ne servent à rien ici) ; environnement vidé :
   `PATH` du dossier de cargo, `HOME` et `CARGO_HOME` neufs, `CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow` comme Hermeto,
   `CARGO_TERM_COLOR=never`, et le `SSL_CERT_FILE` de l'appelant (comme go).
4. **Dossiers parents** : cargo lit les `.cargo/config*` de tous les dossiers parents (prédiction, CB-P). closure ne renomme
   rien (Hermeto le fait) : **refus** si un dossier parent de la copie en porte un.
5. **Dépendances git** (D-C2) : (a) cargo les joint lui-même ; (b) closure les clone comme aujourd'hui, et cargo les lit par
   `net.git-fetch-with-cli` et un `insteadOf` vers les dépôts de la fermeture, comme à la construction. Proposé : (b), qui
   garde les portes git validées (commit entier, crochets coupés, objets relus).
6. **Mandataire** : celui du type cargo devient le registre de cargo, par remplacement de source vers `sparse+<url>` dans le
   `config.toml` de `CARGO_HOME`, avec ses identifiants en jeton `Basic` (0600), comme Hermeto. Le chemin `dl` réécrit par
   closure ne sert plus qu'aux crates des sdists de pip.
7. **Hôtes** : cargo joint l'index (`index.crates.io`) en plus de `static.crates.io` : la liste d'hôtes est contournée, comme
   pour go, yarn et npm (écart nommé).
8. **Tout ou rien par paquet**, `--cache` non lu pour cargo, journal de la commande et de la version.

## 3. Décisions qui reviendront au propriétaire, après les mesures

- **D-C1, commande** : `cargo fetch --locked` (proposé) ou `cargo vendor` comme Hermeto.
- **D-C2, dépendances git** : (a) cargo ou (b) clones de closure (proposé).
- **D-C3, forme** : « Remettre la forme » (`.crate` à plat, proposé) ou le `vendor/` de Hermeto.

## 4. Mesures avant le code, avec leurs prédictions

Script `banc/cargo_binaire.sh` (à écrire), dossiers sous `~/.cache/supply-chain-argo-l3/remplacant-go/`, vrai cargo 1.99.1,
copies jetables, `env -i`, `CARGO_HOME` neuf, `strace -f -e trace=execve,connect` où c'est dit.

| Mesure | Prédiction |
|---|---|
| CB-R : cale rustup, projet à `rust-toolchain.toml` qui demande `1.80.0`, `unshare -rn` | la cale tente d'installer ou de lancer 1.80.0 et échoue sur le réseau ; le vrai cargo ignore le fichier (faible : N sur la forme exacte de l'échec) |
| CB-F : `cargo fetch --locked` sur ripgrep et fd, réseau | code 0 ; un `.crate` par entrée de registre de `Cargo.lock` dans `CARGO_HOME/registry/cache/index.crates.io-*/`, sha256 égal au `checksum` ; aucun de plus (faible pour les crates de plateforme : N) |
| CB-F2 : même chose, deuxième passage | les mêmes octets |
| CB-V : `cargo vendor --locked` sur ripgrep | code 0 ; les mêmes `.crate` dans le cache, en plus du `vendor/` |
| CB-X : `execve` pendant CB-F | cargo seul : ni rustc, ni `build.rs`, ni git (faible pour rustc : N) |
| CB-H : `connect` pendant CB-F | `index.crates.io` et `static.crates.io` seulement (et le DNS) |
| CB-P : `.cargo/config.toml` canari dans un dossier parent de la copie (`[http] proxy` vers un port mort) | lu : CB-F échoue vers le port mort |
| CB-K : `.cargo/config.toml` du projet laissé dans la copie, `credential-provider` canari | non mesuré dans le chemin proposé (pas de `.cargo/` copié) ; mesuré pour la preuve : `cargo fetch` ne lance pas le canari sans jeton demandé (N) |
| CB-G : cargo-rand et cargo-yazi, (b) : `net.git-fetch-with-cli`, `insteadOf` vers les dépôts nus de `nous/`, `unshare -rn` après les clones | code 0, aucune connexion |
| CB-D : `Cargo.lock` désaccordé (une version changée) | `--locked` refuse, code non nul, message « --locked » |

## 5. Prédictions générales du chapitre (à tenir au rejeu)

- `diff_fermetures.py` : 43 sur 43, les cas `cargo-*` égaux à l'oracle (`deps/`, `closure.json` octet pour octet).
- `pieces_e.sh` : fd construit hors réseau, témoin de la crate modifiée inchangé.
- Façade : sortie cargo inchangée face au rejeu 33, mandataire compris (MT cargo).
- Canaris : `build.rs`, `credential-provider`, `rust-toolchain.toml`, parent `.cargo/config.toml` : rien de lancé, refus nommés.

## 6. Ce que ce chapitre ne fait pas

- Les crates des sdists de pip (client de closure, jusqu'au chapitre pip).
- Les registres alternatifs (refusés par le lecteur, comme aujourd'hui).
- Le mode permissif de Hermeto (`cargo generate-lockfile`).

## Additif après relecture du conseiller (relevé `date -u` : 2026-12-08T11:37:41Z), avant le script

### Mandataire : les captures du vrai Nexus n'ont pas l'index

- `ls` des captures : `cargo-proxy/` ne contient que `config.json` et `crates/` (516 fichiers). Le client de closure ne lit
  jamais l'index ; le vrai cargo le lira sous le préfixe du mandataire, et le mode copie répondra 404.
- **La prédiction « MT cargo inchangé » de la section 5 est retirée** tant que l'index n'est pas capturé. Deux sources
  possibles : une recapture du vrai Nexus (`banc/nexus_capture.sh`, à demander au propriétaire, conteneur à relancer) ou le
  mode amont du mandataire de banc (qui joint `index.crates.io`, ce n'est donc plus le vrai Nexus). Choix après les mesures.
- **CB-M (ajoutée)** : cargo, mandataire de banc en mode amont exigeant l'en-tête (`--exige-auth`), jeton `Basic` dans
  `CARGO_HOME` et `cargo:token`. Prédiction : l'en-tête part vers l'index et vers les téléchargements. **Faible** : cargo
  n'envoie peut-être le jeton que si `config.json` déclare `auth-required` (N) ; si les crates partent « sans », le chapitre
  recule face aux 89 demandes « juste » validées au rejeu 33, et c'est une question de plus.

### Parents : `.cargo/config*` et racine d'espace de travail

- **CB-P2 (ajoutée)** : un `Cargo.toml` à `[workspace]` dans un dossier parent de la copie (sortie dans les sources).
  Prédiction : cargo remonte pour trouver la racine de l'espace de travail et échoue ou change de racine (N sur la forme).
- Le refus prévu (section 2, point 4) couvrira ce que CB-P et CB-P2 montrent.

### rustc : la mesure qui départage D-C1

- CB-X est faite sur `fetch` **et** sur `vendor`, puis avec un `PATH` sans rustc (CB-X2).
- Issues écrites avant le lancement :
  - aucun des deux ne lance rustc : D-C1 se joue sur la forme et le cache ;
  - `fetch` lance rustc et `vendor` non : la reco `fetch` a un prix (un binaire de plus lancé), à dire avec D-C1 ;
  - les deux le lancent : `CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow` ne suffit pas, à relire dans cargo.

### Points de conception à fixer

- **TLS** : la cale cargo de `banc/mandataire_commun.sh` pose `CARGO_HTTP_CAINFO` en plus de `SSL_CERT_FILE`. CB-T
  (ajoutée) : cargo, autorité de banc donnée par `SSL_CERT_FILE` seul, puis par `CARGO_HTTP_CAINFO` seul. Prédiction : N.
- **git pour (b)** : avec le seul dossier de cargo dans le `PATH`, `git` est introuvable. Proposé : `/usr/bin/git` (le git de
  closure, `CLOSURE_GIT`) mis dans un dossier de `PATH` à part, avec l'environnement git de `closure env`. Les sous-modules
  d'une dépendance git de cargo : N, mesurés dans CB-G.
- **Dossier du cache** : le nom `index.crates.io-<empreinte>` n'est pas figé ; il sera relevé (et sous mandataire,
  `<hôte>-<empreinte>`). closure lira tout `registry/cache/*/` et contrôlera chaque `.crate` contre `Cargo.lock`.
- **Copie** : tout l'arbre du paquet (ripgrep est un espace de travail à dépendances locales, `Cargo.toml`:37-58), sans
  `.cargo/` ni `.git/`.
- **`.cargo/` retiré** : un `[patch]` ou un `[source]` du projet posé dans `.cargo/config*` changerait la résolution ; sans
  lui, `--locked` refuserait. Nommé ; un `[patch]` dans `Cargo.toml` reste lu (N, CB-D2 si un cas le porte).

### D-C3 : une mesure plutôt qu'un principe

- **CB-V2 (ajoutée)** : le `vendor/` de `closure env` contre celui de `cargo vendor --versioned-dirs` sur fd, fichier par
  fichier, `.cargo-checksum.json` compris. Prédiction : mêmes fichiers de crates ; `.cargo-checksum.json` égaux (faible : N
  sur l'ordre et la forme JSON). Avec `fetch`, closure continue d'écrire ce dossier à la construction : la question D-C3 le
  dira, chiffres à l'appui.

### Sûreté des mesures

- CB-R lance la cale rustup : `~/.rustup` et `~/.cargo` sont relevés avant et après (`find -newer` sur un repère) ; rien ne
  doit y être écrit. Sous `unshare -rn`, avec `RUSTUP_HOME` et `CARGO_HOME` copiés dans le dossier de banc si la mesure le
  permet (sinon arrêt avant le lancement).
- **Environnement de cargo chez Hermeto** : le commentaire de `banc/mandataire_commun.sh`:19 (« PATH et HOME ») contredit la
  lecture de `main.py`:145. **N** : CB-E (ajoutée) relève par `strace -v` l'environnement de cargo lancé par Hermeto 0.64.0
  sur une copie de fd.

## Mesures CB (2026-12-08T11:39:45Z à 11:45:16Z, `banc/cargo_binaire.sh` sur `14d8aa5f`, journal `resultats/cargo-binaire-1.txt`)

| Mesure | Prédiction | Mesure |
|---|---|---|
| CB-R | la cale tente 1.80.0 et échoue ; rien d'écrit sous `~/.rustup` ni `~/.cargo` | **tenue** : la cale télécharge `channel-rust-1.80.0.toml.sha256` (échec DNS sous `unshare -rn`) ; 0 fichier écrit depuis le repère |
| CB-F | un `.crate` par entrée de registre, sha256 = `checksum`, aucun de plus | **tenue** : ripgrep 54/54, fd 88/88, dans `registry/cache/index.crates.io-1949cf8c6b5b557f/` |
| CB-F2 | mêmes octets | **tenue** |
| CB-V | mêmes `.crate` dans le cache, plus `vendor/` | **tenue** : 54 et 88, dossiers `vendor/` 54 et 88 |
| CB-X | cargo seul (faible pour rustc) | **fausse pour `fetch`** : `rustc` lancé 2 fois (ripgrep, fd) ; **tenue pour `vendor`** : cargo seul |
| CB-X2 | (issues écrites) | `fetch` sans rustc : code 101, « could not execute process `rustc -vV` », rien dans le cache ; `vendor` sans rustc : code 0. **Deuxième issue** : `fetch` lance rustc, `vendor` non |
| CB-H | `index.crates.io` et `static.crates.io` seulement, et le DNS | **tenue** : DNS local et les adresses Fastly communes aux deux noms (151.101.x.137, 2a04:4e42:…::649) ; les deux hôtes ne se distinguent pas par l'adresse |
| CB-P | `.cargo/config.toml` d'un parent lu | **tenue** : code 101, `config.json` injoignable par le mandataire mort du parent |
| CB-P2 | (N sur la forme) | un `Cargo.toml` à `[workspace]` dans un parent fait échouer cargo (code 101, « `workspace.members` ») : refus à prévoir aussi |
| CB-K | canari non lancé | **tenue** : code 0, canari non créé |
| CB-G | code 0, aucune connexion à github | **tenue** : code 0, 84/84 crates, dépôt git `rand-…` lu par `file://` ; processus : cargo, git (7), `git-upload-pack`, `sh` (transport local de git), rustc (2) ; connexions : DNS et Fastly seulement |
| CB-D | `--locked` refuse | **tenue** : code 101 (`aho-corasick` changé en 1.1.59) |
| CB-T | N | `SSL_CERT_FILE` seul **et** `CARGO_HTTP_CAINFO` seul suffisent ; cargo lit `config.json` (200) puis l'index (`/ah/o-/aho-corasick`, 404 en mode copie) : **l'index est nécessaire**, confirmé |
| CB-V2 | mêmes fichiers ; checksums égaux (faible) | **fausse en détail** : 7921 fichiers, 40 écarts, tous des `.gitignore` et `.gitattributes` présents chez `closure env`, omis par `cargo vendor` ; les 88 `.cargo-checksum.json` ont le même `package` et diffèrent par ces seules entrées |
| CB-E | N | Hermeto lance cargo avec **la seule variable** `CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow` (lecture de `main.py`:145 confirmée ; commentaire de `banc/mandataire_commun.sh`:19 corrigé) ; son échec ensuite (« NotAGitRepo ») vient de la copie de banc sans `.git` |

### Ce que les mesures changent à la conception (à relire avant les questions)

- **D-C1** : `fetch` lance rustc (`rustc -vV`), `vendor` non. Les deux laissent les mêmes `.crate` d'origine dans le cache,
  sha256 égaux au verrou. `cargo vendor` vers un dossier jetable, puis lecture du cache, ne lance que cargo (et git en voie
  (b)), et c'est la commande de Hermeto.
- **D-C3** : le `vendor/` de `closure env` garde `.gitignore` et `.gitattributes`, celui de cargo non ; le reste est égal.
- **Parents** : `.cargo/config*` et `Cargo.toml` à `[workspace]` sont lus : refus des deux avant cargo.
- **Mandataire** : l'index est nécessaire ; MT cargo demande une capture de l'index (recapture du vrai Nexus) ou un autre
  dispositif.

## Relecture du conseiller après les mesures CB, et prédictions des compléments (avant `banc/cargo_binaire2.sh`)

Relevé `date -u` : 2026-12-08T11:49:24Z. Lectures faites :
- le `config.json` capturé du vrai Nexus ne porte **pas** `auth-required` (`{"dl": …/crates, "api": …}`) ;
- le mode amont de `mandataire_banc.py` sert d'abord sa copie, puis va chercher à `index.crates.io` (l. 121-136) : l'index se
  remplit une fois, dans une **copie à part** des captures (le manifeste reste intact) ;
- le `gitconfig` de closure n'admet que `file` (`closure/git.go`:438), comme celui du banc.

| Mesure | Prédiction |
|---|---|
| CB-M1 : `cargo vendor --locked --versioned-dirs --respect-source-config` sur fd, réglages de Hermeto dans `CARGO_HOME/config.toml` (`[registries.cargo-proxy]` `index` et `token = "Basic …"`, `replace-with`, `cargo:token`), copie des captures avec index rempli, mode copie et `--exige-auth`, `unshare -rn`, `config.json` sans `auth-required` | N : cargo n'envoie peut-être l'en-tête ni à l'index ni aux crates. Si les crates partent « sans », recul face aux 89 « juste » du rejeu 33 (question D-C4) |
| CB-M2 : même chose, `config.json` avec `"auth-required": true` | toutes les demandes « juste » (config.json compris : N) ; code 0 ; 88 `.crate` dans le cache, sha256 égaux |
| CB-M3 : CB-M1 sans `--respect-source-config` | le remplacement de source est ignoré : cargo va à crates.io, échec réseau sous `unshare -rn` (faible : N) |
| CB-G2 : cargo-rand par `vendor`, voie (b), `PATH` = dossier de cargo seul + dossier de git | code 0 ; ni rustc ni connexion à github ; programmes : cargo, git, `git-upload-pack`, `sh` |
| CB-P3 : CB-P2 sur ripgrep, qui a son propre `[workspace]` | cargo s'arrête à la racine de ripgrep : code 0 (faible) |

Prix nommé dès maintenant pour le refus des parents : `~/.cargo/config.toml` est un parent de toute sortie sous `~`. L'hôte
n'en a pas, le banc ne le verra donc pas ; le refus touchera tout poste qui en a un, et son message nommera le fichier.

## Compléments (2026-12-08T11:50:17Z à 11:55:13Z, `banc/cargo_binaire2.sh` sur `00f3af97`, journal `resultats/cargo-binaire-2.txt`)

Index rempli une fois en mode amont (sans identifiants) : code 0, 1 `config.json`, 86 entrées d'index, 88 crates ; cache
`127.0.0.1-c844670a51129832`, 88 sha256 égaux.

| Mesure | Prédiction | Mesure |
|---|---|---|
| CB-M1 (`config.json` du vrai Nexus, sans `auth-required`) | N | `config.json` d'abord « sans » (401), puis « juste » ; 86 entrées d'index « juste » ; **crates « sans »** (7 demandes 401) : échec, puis **cargo plante** (code 139, erreur de segmentation, après son message d'erreur). **Recul** face aux 89 « juste » du rejeu 33 |
| CB-M2 (`auth-required: true`) | toutes « juste », code 0, 88 crates | **tenue** : 88 crates et 86 index « juste », code 0, 88 sha256 égaux ; `config.json` d'abord « sans » (401) puis « juste », comme M1 |
| CB-M3 (sans `--respect-source-config`) | remplacement ignoré, échec réseau | **tenue** : aucune demande au mandataire, code 101 (« unable to update registry `crates-io` ») |
| CB-G2 (vendor, (b), `PATH` = cargo + git) | code 0, ni rustc ni github | **tenue** : code 0, 84/84 ; processus : cargo, git (7), `git-upload-pack`, `sh` ; aucune connexion hors DNS et Fastly (12 `connect(AF_UNSPEC)` relus : déconnexions de sockets du résolveur) |
| CB-P3 (ripgrep, son `[workspace]`, sous un parent à `[workspace]`) | code 0 (faible) | **tenue** : cargo s'arrête à la racine de ripgrep |

### Ce que les compléments changent

- **Mandataire à identifiants** : avec le vrai cargo, les crates ne portent l'en-tête que si le `config.json` du mandataire
  déclare `auth-required`. Le `config.json` capturé du vrai Nexus (lecture anonyme) ne le déclare pas ; ce que rend un
  Nexus **authentifié** : N. Hermeto, qui lance cargo, a la même limite (déduction, non mesuré sur Hermeto).
- **`--respect-source-config`** est nécessaire : sans lui, cargo ignore le mandataire.
- **Refus des parents** : seulement un parent à `.cargo/config*`, ou à `[workspace]` quand le paquet n'a pas le sien
  (CB-P2 contre CB-P3).

## Relecture du conseiller après les compléments, et prédictions CB-M (fetch) et CB-G3 (relevé `date -u` : 2026-12-08T11:58:21Z)

- **Vidage mémoire** : le journal de CB-M1 dit « core dumped ». `core_pattern` envoie à apport, `ulimit -c` vaut 0, aucun
  rapport de cargo dans `/var/crash` : aucun vidage écrit, donc pas de jeton sur disque. Point de conception gardé : closure
  coupera les vidages (`RLIMIT_CORE` à 0) de ses processus enfants, pour cargo comme pour go, yarn et npm.
- **Nexus de banc** : l'image de `banc/nexus_capture.sh` est présente ; son volume et son conteneur ne le sont plus. Une
  mesure sur un vrai Nexus authentifié demanderait de le recréer et de le configurer (lecture anonyme coupée).
- **Mon argument d'hier pour cargo** (« c'est sous mandataire que closure réimplémente le plus ») est retourné par CB-M1 :
  avec le vrai cargo, le mandataire à identifiants dépend du `config.json` du mandataire. Ce sera dit avec les questions.

| Mesure | Prédiction |
|---|---|
| CB-M1f : `cargo fetch --locked` (rustc dans le `PATH`), même dispositif que CB-M1 (`config.json` sans `auth-required`) | N. Issues écrites avant : si les crates partent « juste », D-C1 devient un arbitrage (`vendor` sans rustc mais en échec ici, `fetch` avec rustc mais qui passe) ; si elles partent « sans », `vendor` reste la reco et la limite vaut pour les deux |
| CB-M2f : `fetch`, `auth-required` | toutes « juste », code 0, 88 crates |
| CB-M1b : CB-M1 (`vendor`) relancée | mêmes demandes (crates « sans ») ; le plantage : N (« vu une fois » s'il ne revient pas) |
| CB-G3 : cargo-randr (cosmic-protocols), cargo-uuid, cargo-yazi (`branch=`), `vendor`, voie (b), `PATH` = cargo + git | code 0 chacun, toutes les crates du verrou dans le cache, aucune connexion hors DNS et Fastly |

## Mesures CB-M1f, CB-M2f, CB-M1b et CB-G3 (2026-12-08T11:58:49Z à 11:59:31Z, `banc/cargo_binaire3.sh` sur `d0cb79b4`, journal `resultats/cargo-binaire-3.txt`)

| Mesure | Prédiction | Mesure |
|---|---|---|
| CB-M1f (`fetch`, sans `auth-required`) | N, deux issues écrites | **seconde issue** : crates « sans » (8 demandes 401), index « juste », code 139 (plantage). La limite vaut pour `fetch` comme pour `vendor` : **`vendor` reste la reco** |
| CB-M2f (`fetch`, `auth-required`) | toutes « juste », code 0 | **tenue** : 88 crates et 86 index « juste », 88 sha256 égaux |
| CB-M1b (CB-M1 relancée) | mêmes demandes ; plantage N | **tenue** : crates « sans » (6), code 139 ; **le plantage est reproductible** (CB-M1, CB-M1b, CB-M1f) : cargo 1.99.1 meurt par signal après un téléchargement refusé en 401 |
| CB-G3 (randr, uuid, yazi `branch=`, `vendor`, (b)) | code 0, toutes les crates, aucune connexion hors DNS et Fastly | **tenue** : 72/72, 1/1, 513/513 ; processus : cargo, git, `git-upload-pack`, `sh` ; aucune autre connexion |

## Questions au propriétaire (recos relues par le conseiller)

- **D-C1, commande** : `cargo vendor --locked --versioned-dirs --respect-source-config` vers un dossier jetable, puis lecture
  des `.crate` d'origine dans le cache de cargo (**reco**) ; ou `cargo fetch --locked`, qui lance `rustc -vV` (CB-X, CB-X2).
  Avec la reco, le `PATH` de cargo ne contient que cargo (et git pour les dépendances git) : un appel imprévu échoue.
- **D-C2, dépendances git** : (b) les clones de closure, lus par cargo en `file://` seulement (**reco**, comme les archives
  locales de npm ; mesuré sur les quatre cas git) ; ou (a) cargo les joint lui-même.
- **D-C3, forme** : « Remettre la forme » (**reco**, comme DN2) : `deps/cargo/<n>-<v>.crate` comme aujourd'hui, et `closure env`
  continue d'écrire le `vendor/` de la construction (il garde 40 `.gitignore` et `.gitattributes` que `cargo vendor` omet,
  CB-V2) ; ou le `vendor/` de cargo, comme Hermeto (sortie, oracle et façade à refaire).
- **D-C4, mandataire à identifiants** (recul mesuré) : avec le vrai cargo, les crates ne portent l'en-tête que si le
  `config.json` du mandataire déclare `auth-required` ; le `config.json` du Nexus capturé (lecture anonyme) ne le déclare pas,
  et ce que rend un Nexus authentifié est N. Hermeto a la même limite (déduction). Options :
  - (b) mesurer d'abord sur le vrai Nexus de banc, lecture anonyme coupée (**reco** : l'image est présente, rien à installer ;
    conteneur et volume à recréer) ;
  - (a) vrai cargo, limite nommée ;
  - (c) garder le client de closure pour cargo sous mandataire à identifiants (contraire au principe).
- **Prix nommés avec les questions** : refus d'un parent à `.cargo/config*` (dont `~/.cargo/config.toml` sur un poste de
  développeur, le message le nommera) ou à `[workspace]` quand le paquet n'a pas le sien ; cargo plante (code 139) après un
  téléchargement refusé : closure en fera un refus portant la fin de sa sortie, sans relance ; vidages mémoire coupés pour
  les processus enfants ; l'index du banc de mandataire vient d'`index.crates.io`, pas du Nexus.

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-08T12:41:38Z)

- **D-C1 : « cargo vendor (Reco.) »**.
- **D-C4 : « Mesurer le vrai Nexus (Reco.) »** : le Nexus de banc est recréé (image présente), la lecture anonyme coupée, son
  `config.json` et le comportement de cargo relevés, avant le code.
- **D-C2 et D-C3** : le propriétaire demande ce que fait Hermeto et ce que recommande le conseiller ; questions reposées.
  - Hermeto, D-C2 : aucun clone pour cargo (`cargo/resolver.py`:189 ne lit que l'URL du projet racine pour le SBOM) ;
    `cargo vendor` joint lui-même les dépôts git, avec l'environnement d'une seule variable (CB-E), donc sans le git de la
    ligne de commande (N sur le transport exact). C'est l'option (a).
  - Hermeto, D-C3 : la sortie est le `vendor/` de `cargo vendor` dans `deps/cargo` (`cargo/main.py`:115, 125-133).
  - Conseiller : (b) pour D-C2, comme les archives locales de npm ; « Remettre la forme » pour D-C3, comme DN2, chiffres de
    CB-V2 à l'appui.
- **D-C2 : « Clones de closure (Reco.) »** et **D-C3 : « Remettre la forme (Reco.) »** (relevé `date -u` juste après les
  réponses : 2026-12-08T12:45:27Z).
- **Suite** : la mesure du vrai Nexus authentifié (D-C4), cadrée et prédite avant son lancement, puis la conception du code.

## D-C4 : mesure sur le vrai Nexus authentifié, cadrage et prédictions (avant les scripts)

Relevé `date -u` : 2026-12-08T12:46:19Z. Lectures faites avant d'écrire :
- `banc/nexus_banc.py`:81-82 crée le dépôt cargo avec `cargo.requireAuthentication: False` et ouvre la lecture anonyme
  (l. 73) ; les tests de Hermeto posent `requireAuthentication: True` (`tests/nexusserver/repositories.py`:88), lecture
  anonyme ouverte (`tests/nexusserver/configure.py`:145-156) ;
- le frontal TLS du banc (`mandataire_banc.py`, mode relais) **ne transmet pas** l'en-tête `Authorization` au Nexus
  (`relayer`, l. 160-165) : il faut l'ajouter, et noter « juste » ou « sans » sans rien exiger lui-même (option à ajouter).

Dispositif (`banc/nexus_cargo.sh`, à écrire) : Nexus 3.94.0 de l'image présente, volume et conteneur neufs, configuré par
`nexus_banc.py` puis par un script qui règle la lecture anonyme et `requireAuthentication`, et crée l'utilisateur canari
(`canari-login-7f3a`, rôle de lecture du seul dépôt `cargo-proxy`). cargo 1.99.1 en `vendor --locked --versioned-dirs
--respect-source-config` sur fd, réglages de Hermeto (jeton `Basic`, `cargo:token`), derrière le frontal TLS du banc.
Réseau ouvert (le Nexus joint `index.crates.io`).

| Mesure | Prédiction |
|---|---|
| MN1 : lecture anonyme coupée, `requireAuthentication: True`, identifiants justes | `config.json` lu avec les identifiants porte `"auth-required": true` (faible : N) ; code 0 ; toutes les demandes « juste » ; 88 `.crate`, sha256 égaux au verrou |
| MN2 : lecture anonyme coupée, `requireAuthentication: False`, identifiants justes | `config.json` sans `auth-required` ; crates « sans », refusées 401 ; cargo échoue (et plante, code 139, comme CB-M1) |
| MN3 : lecture anonyme ouverte, `requireAuthentication: True` (la configuration des tests de Hermeto) | comme MN1 |
| MN4 : MN1 avec un mot de passe faux | refus ; aucun canari dans la sortie de cargo |
| MN1-H et MN2-H : Hermeto 0.64.0 (`HERMETO_CARGO__PROXY_*`) sur MN1 puis MN2 | MN1-H : code 0 ; MN2-H : échec au téléchargement des crates (vérifie la « même limite » donnée jusqu'ici par déduction) |

Si MN1 tient, la limite se dit ainsi : le mandataire cargo à identifiants doit avoir `requireAuthentication` (Nexus), comme
dans les tests de Hermeto. Sinon, la question D-C4 revient avec la mesure.

## Mesure D-C4, passage 1 (2026-12-08T12:47:52Z à 12:57:44Z, `banc/nexus_cargo.sh` sur `ac25d7f2`, journal `resultats/nexus-cargo-1.txt`)

| Mesure | Prédiction | Passage 1 |
|---|---|---|
| MN1 (anonyme coupé, `requireAuthentication: True`) | `auth-required` (faible), code 0, toutes « juste », 88 crates | **tenue** : `config.json` sans identifiants 401, avec identifiants 200 et `"auth-required": true` ; cargo : `config.json` d'abord « sans » (401) puis « juste », 86 index et 88 crates « juste », code 0, 88 sha256 égaux, aucun canari dans sa sortie |
| MN4 (mot de passe faux, lancée juste après MN1) | refus, aucun canari | **tenue**, et mesure en plus : 3 `config.json` « fausse » 401, puis **88 `config.json` refusés 429** : cargo insiste et le Nexus le **limite** (protection contre les essais de mots de passe) |
| MN2, MN3 | (voir les prédictions) | **invalides** : le compte canari est resté limité (429) après MN4. Défaut d'ordre du banc |
| MN1-H, MN2-H (Hermeto) | MN1-H code 0, MN2-H échec | **invalides** : code 0 sans **aucune** demande au frontal. Hermeto ne passe à cargo ni `HOME` ni `CARGO_HOME` (CB-E) : cargo a pris le `~/.cargo` de l'hôte, qui gardait un cache pour la même adresse de mandataire (`registry/cache/127.0.0.1-c844670a51129832`, d'un banc antérieur) ; seul `~/.cargo/.global-cache` a été réécrit pendant la mesure. Défaut du banc |

- **Constat sur Hermeto** (nommé, pas une faille) : son cargo lit et écrit le `CARGO_HOME` de l'utilisateur qui le lance, et peut
  servir des crates d'un cache antérieur sans joindre le mandataire.
- **Prix pour closure, à garder** : avec un mot de passe faux, cargo enchaîne les demandes jusqu'à se faire limiter par le
  Nexus (88 réponses 429) ; closure ne relance pas cargo, mais ne peut pas l'arrêter.

### Passage 2 (prédictions inchangées pour MN2, MN3 ; corrigées pour Hermeto), relevé `date -u` : 2026-12-08T12:58:31Z

- MN4 passe **en dernier** ; MN1, MN2, MN3 dans un Nexus neuf.
- Hermeto tourne sous `unshare -rm`, un `~/.cargo` **vide** monté par-dessus celui de l'hôte : MN1-H code 0, toutes les
  demandes « juste » ; MN2-H : échec au téléchargement des crates (« sans », 401).

## Mesure D-C4, passage 2 (2026-12-08T12:59:04Z à 13:04:07Z, `banc/nexus_cargo.sh` sur `0c896e78`, journal `resultats/nexus-cargo-2.txt`)

- **MN1 tenue de nouveau** (mêmes comptes qu'au passage 1) ; **MN4** de nouveau limitée (3 « fausse » 401 puis 88 réponses 429).
- **MN2 et MN3 invalides** : `config.json` avec les identifiants justes → **403** (MN3 sans identifiants → 200). Le seul changement
  entre MN1 et MN2 est le dépôt `cargo-proxy` **supprimé puis recréé** par `nexus_cargo.py` : le rôle du canari ne vaut plus
  pour le nouveau dépôt (cause probable, non prouvée : N). Défaut du banc.
- **MN1-H invalide** : sous `unshare -r`, Hermeto tourne en root de l'espace de noms ; son cargo prend `/root/.cargo`
  (« Permission denied » à l'écriture du cache), pas le `~/.cargo` masqué. 4 crates passent « juste » avant l'échec. Défaut du
  banc.

### Passage 3, relevé `date -u` : 2026-12-08T13:04:36Z

- `nexus_cargo.py` modifie le dépôt **en place** (`PUT`) au lieu de le recréer.
- Hermeto : un dossier vide est monté sur `/root` dans l'espace de montage à part.
- Prédictions inchangées (MN1 à MN4, MN1-H, MN2-H).

## Mesure D-C4, passage 3 (2026-12-08T13:05:14Z à 13:10:22Z, `banc/nexus_cargo.sh` sur `bcfdf2c9`, journal `resultats/nexus-cargo-3.txt`)

| Mesure | Prédiction | Passage 3 |
|---|---|---|
| MN1 (anonyme coupé, `requireAuthentication: True`) | `auth-required` (faible), code 0, toutes « juste » | **tenue** (troisième fois) : `"auth-required": true` ; 86 index et 88 crates « juste », code 0, 88 sha256 égaux |
| MN2 (anonyme coupé, `requireAuthentication: False`) | `config.json` sans `auth-required`, crates « sans » 401, échec (plantage) | **tenue** : `config.json` (avec identifiants, 200) sans `auth-required` ; 4 crates « sans » 401 ; code 139 |
| MN3 (anonyme ouvert, `requireAuthentication: True`) | comme MN1 | **tenue** : `config.json` lu « sans » (200, `auth-required`), puis 86 index et 88 crates « juste », code 0 |
| MN4 (mot de passe faux, en dernier) | refus, aucun canari | **tenue** : 3 « fausse » 401 puis 88 réponses 429 (limitation du Nexus) ; aucun canari |
| MN1-H (Hermeto 0.64.0) | code 0 | **tenue** : code 0, 88 crates écrites, 86 index et 88 crates « juste » |
| MN2-H (Hermeto 0.64.0) | échec au téléchargement des crates | **tenue** : code 16, 4 crates « sans » 401 : **Hermeto a la même limite** (mesurée, plus une déduction) |

- Le 403 du passage 2 venait bien du dépôt recréé : modifié en place, le dépôt vaut pour le rôle du canari (MN2 et MN3 à 200).
- **Conclusion de D-C4** : avec le vrai cargo, comme avec Hermeto, un mandataire Nexus à identifiants doit avoir
  `cargo.requireAuthentication: true` (c'est la configuration des tests de Hermeto). Sans lui, cargo envoie les crates sans
  en-tête et échoue (code 139, sans fuite). Le recul ne vaut que face au client de closure du rejeu 33, pas face à Hermeto.

## Relecture du conseiller après D-C4, et prédictions CB-A et CB-S (avant `banc/cargo_binaire4.sh`)

Relevé `date -u` : 2026-12-08T13:14:29Z. Points relevés :
- **Case manquante** : cargo **sans jeton** devant un `config.json` qui déclare `auth-required` (MN3 montre que Nexus le
  déclare même en lecture anonyme). Si cargo refuse, un dépôt Nexus sert cargo avec identifiants ou sans, pas les deux.
- **Blocage du compte** : au passage 1, après MN4, le mot de passe **juste** recevait 429 : un lancement avec un mot de passe
  faux bloque le compte un temps.
- **Sous-modules** des dépendances git de cargo : non mesurés (la phrase « mesurés dans CB-G » de l'additif est fausse) : N.
- **Les 810 demandes de yarn et 482 de npm** ont été mesurées sur un banc qui ne limite pas.
- **Cale rustup** : rustup peut poser ses cales en liens durs ou en copies ; la détection ne doit pas se fier au seul lien.

| Mesure | Prédiction |
|---|---|
| CB-A : `cargo vendor --respect-source-config` sur fd, réglages sans jeton, `config.json` avec `auth-required` (copie des captures, index rempli en amont), frontal sans exigence | cargo refuse avant toute crate (« no token found », code 101) ; aucune demande de crate |
| CB-S : `<bin> --version` lancé dans un dossier vide sous `env -i`, `RUSTUP_HOME` et `CARGO_HOME` vides, pour le vrai cargo et pour une **copie** de `rustup` nommée `cargo` | vrai cargo : `cargo 1.99.1 …`, code 0 ; copie : échec (« rustup could not choose a version… » ou équivalent, N sur le texte), code non nul ; détection possible sans réseau |

## Mesures CB-A et CB-S (2026-12-08T13:14:45Z à 13:14:55Z, `banc/cargo_binaire4.sh` sur `a9dfbec5`, journal `resultats/cargo-binaire-4.txt`)

| Mesure | Prédiction | Mesure |
|---|---|---|
| CB-A (sans jeton, `auth-required`) | refus avant toute crate, code 101 | **tenue** : une seule demande (`config.json`, 200, « sans »), code 101, « authenticated registries require a credential-provider to be configured » |
| CB-S (copie de rustup nommée `cargo`) | vrai cargo : version, code 0 ; copie : échec, code non nul | **tenue** : vrai cargo `cargo 1.99.1 …` code 0 ; copie : code 1, « rustup could not choose a version of cargo to run » |

- **Revers de la condition** : un dépôt Nexus à `requireAuthentication` sert cargo **avec** identifiants seulement ; sans
  identifiants (konflux-build-cli n'en transmet aucun), cargo refuse. Un dépôt sert l'un ou l'autre, comme pour Hermeto.
  Au banc, X1 cargo (sans identifiants) et MT cargo (avec) ne partageront pas un même `config.json`.
- **Détection de la cale** : `<bin> --version` dans un dossier vide, `RUSTUP_HOME` et `CARGO_HOME` vides, sans réseau : un lien
  comme une copie de rustup échouent, le vrai cargo répond.

## Question au propriétaire après D-C4 (recos relues par le conseiller)

- **(a) Vrai cargo, avec une porte avant cargo (reco)** : closure lit le `config.json` du mandataire avec les identifiants, par
  son client existant (il lit un fichier que cargo relira, il ne télécharge rien à sa place) :
  - 401 ou 403 : refus, une seule demande au lieu de 91, et pas de limitation 429 qui bloquerait le compte ;
  - 200 sans `auth-required` : refus qui nomme `requireAuthentication`, au lieu du plantage de cargo (code 139).
  Prédiction du témoin : chacun des quatre cas MN tranché par une seule demande à `config.json`.
- **(a') Vrai cargo sans porte** : cargo seul décide ; prix : 91 demandes refusées puis 429 avec un mot de passe faux, plantage
  sans `requireAuthentication`.
- **(c) Client de closure** pour cargo sous mandataire à identifiants (contraire au principe).
- **Prix à dire** : condition `requireAuthentication` (et son revers) ; blocage du compte un temps après un mot de passe faux ;
  refus d'un parent à `.cargo/config*`, dont `~/.cargo/config.toml` sur un poste de développeur ; l'argument « le mandataire »
  pour choisir cargo était faux.

## Décision du propriétaire après D-C4 (relevé `date -u` juste après la réponse : 2026-12-08T13:16:38Z)

- **« Vrai cargo + porte »** : le vrai cargo télécharge ; sous mandataire à identifiants, closure lit d'abord le `config.json`
  du mandataire avec les identifiants (401 ou 403 : refus ; sans `auth-required` : refus qui nomme `requireAuthentication`).
- Question laissée sans réponse : le dépôt cargo du Nexus du propriétaire a-t-il `requireAuthentication` ? (N)
- **Suite** : conception du code et prédictions des témoins, écrites et commitées avant le code.

## Conception du code (à relire par le conseiller avant tout code)

1. **Binaire** (`FindCargo`, sur le modèle de `FindGo` et `FindNode`) : `CLOSURE_CARGO` ou `cargo` du `PATH`, chemin résolu ; refus
   d'un chemin qui mène à `rustup` ; puis `<bin> --version` lancé dans un dossier vide, `env -i`, `RUSTUP_HOME` et `CARGO_HOME`
   vides : une cale (lien ou copie, CB-S) échoue, le vrai cargo répond `cargo X.Y.Z …`, version écrite au journal. Une cale de
   mise est refusée de la même façon (N : à vérifier au témoin).
2. **Entrées** : les entrées de registre d'un paquet `cargo` (pas celles des sdists de pip) sont mises de côté par `launch`,
   comme celles de npm (`IsNpmByNpm`). Toute entrée refusée avant (sans `checksum`, source autre) fait refuser le paquet
   avant cargo (tout ou rien).
3. **Copie** : tout l'arbre du paquet, sans aucun `.cargo/` ni `.git/`, sous `<sortie>/tmp-cargo/<n>/src` ; effacée après.
   Une dépendance `path` hors du paquet fait échouer cargo : refus nommé.
4. **Parents** : refus avant cargo si un dossier parent de la copie (jusqu'à `/`) porte `.cargo/config` ou `.cargo/config.toml`
   (dont `~/.cargo/config.toml`), ou un `Cargo.toml` à `[workspace]` quand le paquet n'a pas le sien (CB-P, CB-P2, CB-P3). Le
   message nomme le fichier. Une sortie placée dans les sources d'un projet qui a un `.cargo/config.toml` est donc refusée.
5. **Environnement** : `env -i` ; `PATH` = un dossier jetable qui ne contient qu'un lien vers cargo, plus un dossier qui ne
   contient qu'un lien vers le git de closure s'il y a des dépendances git ; `HOME` et `CARGO_HOME` neufs ;
   `CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow` ; `CARGO_TERM_COLOR=never` ; le `SSL_CERT_FILE` de l'appelant ; pour git,
   `GIT_CONFIG_GLOBAL` (le `gitconfig` de closure, `file` seul, `insteadOf` vers les dépôts nus de `deps/git` déjà clonés par
   `launch`), `GIT_CONFIG_NOSYSTEM=1`, `CARGO_NET_GIT_FETCH_WITH_CLI=true`. Vidages mémoire coupés (`RLIMIT_CORE` à 0, hérité).
6. **Commande** : `cargo vendor --locked --versioned-dirs --respect-source-config <tmp>/vendor` (D-C1) ; le `vendor/` est jeté.
   Pas de relance. Une mort par signal (code 139 sous mandataire) est un refus du paquet qui porte la fin de la sortie.
7. **Mandataire** : `CARGO_HOME/config.toml` (0600) aux réglages de Hermeto (`[registries.cargo-proxy]` `index =
   "sparse+<base>"`, `token = "Basic …"` s'il y a des identifiants, `[source.crates-io] replace-with`, `cargo:token`). La
   **porte** (décision du 13:16:38Z), seulement avec des identifiants : closure lit `<base>config.json` avec l'en-tête par son
   client ; 401 ou 403 : refus du paquet, cargo non lancé ; 200 sans `"auth-required": true` : refus qui nomme
   `requireAuthentication` ; sinon, cargo. `regproxy.Wire` donne la base, les identifiants et la lecture de `config.json`.
8. **Après cargo** : closure lit `CARGO_HOME/registry/cache/*/<n>-<v>.crate` pour chaque entrée de registre du verrou, contrôle
   le sha256 contre le `checksum` par le chemin existant (`downloadVerify` sur les octets lus), puis `writeEntry` comme
   aujourd'hui : `deps/cargo/<n>-<v>.crate`, même URL `static.crates.io`, mêmes preuves (D-C3). Une archive absente, ou une
   archive en plus du verrou dans le cache, fait refuser le paquet.
9. **Inchangé** : crates des sdists de pip (client de closure) ; `--cache` non lu pour cargo (journal) ; `closure env` ;
   façade et `closure fetch` par le même cœur.
10. **Bancs** : le dossier du vrai cargo entre dans le `PATH` de `rejeu_final.sh`, de `kbc` (`mandataire_commun.sh`) et de
    `CHEMIN` (`mandataires_temoins.sh`) ; MT cargo et X1 cargo demandent une **recapture du vrai Nexus avec l'index**, dans un
    dossier et un manifeste à part (les captures validées ne bougent pas) : une capture en lecture anonyme (X1, Konflux sans
    identifiants) et une capture authentifiée (`requireAuthentication`, MT cargo), puisqu'un dépôt ne sert pas les deux (CB-A).

### Prédictions des témoins (au rejeu)

- `diff_fermetures.py` : 43 sur 43 ; les six cas cargo égaux à l'oracle, crates téléchargées par cargo (réseau).
- `pieces_e.sh` : fd construit hors réseau ; témoin de la crate modifiée inchangé.
- `konflux_mandataire.sh` cargo : X1 égal hors marque sur la capture anonyme avec index.
- MT cargo (capture authentifiée) : juste, code 0, toutes « juste », sortie égale à la base ; sans identifiants : refus par
  cargo (CB-A), aucune crate ; mot de passe faux : refus par la porte, **une seule** demande ; `config.json` sans
  `auth-required` avec identifiants : refus de la porte qui nomme `requireAuthentication`, une seule demande.
- Témoins cargo (script à écrire) : cale rustup (lien et copie) refusée ; parent `.cargo/config.toml` et parent `[workspace]`
  refusés, fichier nommé ; `rust-toolchain.toml` ignoré ; `build.rs` et `credential-provider` canaris non lancés ; dépendance
  `path` hors du paquet refusée ; verrou désaccordé refusé ; aucun canari dans les sorties ni les `execve` des enfants.

## Additif après relecture de la conception (relevé `date -u` : 2026-12-08T13:24:41Z), avant tout code

### 1. La porte doit faire comme cargo (corrige le point 7 et ses prédictions)

- Case manquante : lecture anonyme **ouverte**, `requireAuthentication` **faux**, identifiants posés (le Nexus capturé). D'après
  CB-M1, cargo n'y envoie aucun jeton et passe ; la porte du point 7 l'aurait refusé.
- **Porte corrigée** : comme cargo, closure lit d'abord `config.json` **sans** identifiants :
  - 200 sans `auth-required` : cargo n'enverra pas de jeton ; on continue (identifiants non utilisés par cargo, journalisé) ;
  - 401, ou 200 avec `auth-required` : closure relit avec les identifiants : 401 ou 403 → refus, cargo non lancé ; 200 sans
    `auth-required` → refus qui nomme le champ `auth-required` (réglage Nexus en exemple : `requireAuthentication`) ;
    200 avec → cargo.
- « Une seule demande » devient « au plus deux demandes à `config.json` ». La case manquante sera mesurée sur le Nexus de la
  recapture (MN5 : anonyme ouvert, `requireAuthentication` faux, identifiants : prédiction, code 0, crates « sans »).

### 2. Voie (b) : les dépôts de closure, pas ceux du banc

- CB-G, G2, G3 lisaient `depots-O` (clones d'origine). closure ne garde pas de dépôts nus : `deps/git` porte les objets, et
  `Unpack` (`closure/git.go`:377) reconstruit à la construction des dépôts nus (`HEAD` sur `refs/heads/closure-head`, références
  de `Cargo.lock`) et le `gitconfig` (`file` seul, l. 438). Le code devra les reconstruire avant cargo, pendant `fetch`.
- **CB-G4** (prédiction) : pour cargo-rand, cargo-randr, cargo-uuid et cargo-yazi, `closure fetch` (code actuel), puis
  `closure unpack`, puis `cargo vendor` avec ce `gitconfig` : code 0, toutes les crates, aucune connexion hors DNS et Fastly.
  Faible pour uuid et cosmic-protocols, sans `rev`, `branch` ni `tag` : cargo y suit `HEAD` (N).

### 3. Cale : discriminant indépendant du dossier

- CB-R montre que la cale suit un `rust-toolchain.toml` (elle tentait de télécharger 1.80.0) ; avec du réseau elle pourrait
  installer la chaîne puis répondre `cargo X.Y.Z` : la sonde `--version` seule ne suffit pas.
- **Contrôle de structure d'abord**, sans rien exécuter : le chemin résolu doit se nommer `cargo` (écarte les liens vers rustup
  et vers mise : la cale de mise est un lien vers `/home/linuxbrew/.linuxbrew/bin/mise`).
- **CB-S2** (prédiction) : sonde `--version` avec `RUSTUP_TOOLCHAIN=closure-sonde` (nom de chaîne qui n'existe pas), dans un dossier
  dont le parent porte un `rust-toolchain.toml` (1.80.0), **réseau ouvert**, `strace -e connect` : copie de rustup → échec
  (« toolchain … not installed » ou équivalent, N sur le texte), **aucune connexion** ; vrai cargo → version, code 0.
- Même environnement pour la sonde et pour `vendor` (leçon du défaut `go version`).

### 4. Règles sans témoin, et copie

- Tests unitaires à écrire d'abord pour la lecture du cache : sha256 contredit, archive absente, archive en plus.
- Une même crate dans deux paquets cargo : écrite une fois (même chemin, mêmes octets, contrôle commun comme aujourd'hui).
  Une crate d'un sdist de pip : par le client, comme aujourd'hui ; si elle est aussi dans un paquet cargo, même chemin et
  mêmes octets contrôlés (N : un témoin).
- Liens symboliques : ripgrep en porte un (`HomebrewFormula -> pkg/brew`, relatif, interne) ; la copie de closure les garde
  s'ils restent dans l'arbre, et refuse les autres (règle de `copyTree` à vérifier dans le code).

### 5. Corrections de mots

- « Vidages coupés » devient « limités » : `/var/log/apport.log` montre qu'apport est appelé malgré `core limit 0` (tube
  `core_pattern`) ; il a ignoré cargo, binaire hors paquet.
- `PATH` des bancs : chercher par `grep` tous les bancs qui lancent un cas cargo sous `env -i`.

## Mesures CB-G4 et CB-S2 (2026-12-08T13:25:10Z à 13:26:19Z, `banc/cargo_binaire5.sh` sur `161022d3`, journal `resultats/cargo-binaire-5.txt`)

| Mesure | Prédiction | Mesure |
|---|---|---|
| CB-G4 : dépôts et `gitconfig` de closure (`fetch` puis `unpack`), `cargo vendor` en voie (b) | code 0, toutes les crates, aucune connexion hors DNS et Fastly ; faible pour uuid et cosmic-protocols (`HEAD`) | **tenue** pour les quatre : rand 84/84, randr 72/72, uuid 1/1, yazi 513/513 ; 0 connexion ; uuid et cosmic-protocols passent par le `HEAD` (`closure-head`) |
| CB-S2 : `RUSTUP_TOOLCHAIN=closure-sonde`, parent à `rust-toolchain.toml`, réseau ouvert | copie : échec sans connexion ; vrai cargo : version | **tenue** : copie, code 1, « override toolchain 'closure-sonde' is not installed », 0 connexion, rien écrit ; vrai cargo, code 0, version |

La conception corrigée (porte comme cargo, dépôts reconstruits par closure avant cargo, structure puis sonde `RUSTUP_TOOLCHAIN`)
est portée par les mesures. MN5 reste à mesurer à la recapture.

## Code (2026-12-08, `9ec4371f`) et additif : le `dl` du mandataire (relevé `date -u` : 2026-12-08T13:32:35Z)

- Essai du binaire avant les témoins : `closure fetch` sur fd, ripgrep, cargo-rand (`rev`) et cargo-uuid (`HEAD`) : code 0,
  0 refus, `deps/` égal octet pour octet à la sortie de l'oracle (`nous/deps`). Tests go : 18 paquets.
- **Recul trouvé en relisant les témoins** : X5 `cargo-dl-hors` (validé le 04/12 : un `dl` du `config.json` hors de l'origine
  et du chemin du mandataire est refusé) ne tiendrait plus : c'était le client de closure qui lisait `dl` ; le vrai cargo le
  suit. **Correction** : sous tout mandataire cargo, la porte lit `config.json` (sans identifiants, puis avec s'il le faut) et
  applique la règle validée du `dl` (`network.Proxied.cargoDL`, sortie en fonction commune) avant cargo. Sans identifiants
  devant un `config.json` qui les demande (401 ou `auth-required`) : refus nommé, cargo non lancé (CB-A le refuserait aussi).
- **Bancs** : le dossier du vrai cargo n'est dans le `PATH` ni de `rejeu_final.sh` (le `cargo` trouvé serait la cale de mise
  ou de rustup, refusée) ni de `kbc` (`mandataire_commun.sh`) ni de `CHEMIN` (`mandataires_temoins.sh`) : à ajouter.

## Recapture du vrai Nexus pour cargo, et prédictions (avant `banc/nexus_capture_cargo.sh`)

Relevé `date -u` : 2026-12-08T13:34:19Z. Dispositif : Nexus 3.94.0 neuf (image présente), frontal du banc en
relais **avec capture**, binaire closure du commit courant, projet fd (celui de `konflux_mandataire.sh`). Captures dans deux
dossiers neufs, manifestes à part ; les captures validées (`nexus/captures`, `banc/nexus-captures.sha256`) ne bougent pas.

| Étape | Prédiction |
|---|---|
| RC-A : lecture anonyme ouverte, `requireAuthentication` faux ; `kbc` (konflux-build-cli, façade, sans identifiants) sur fd avec la plateforme du banc | code 0 ; capturés : `config.json`, 86 entrées d'index, 88 crates ; dossier `captures-cargo-anonyme`, manifeste `banc/nexus-captures-cargo-anonyme.sha256` |
| RC-B : lecture anonyme coupée, `requireAuthentication` vrai, identifiants canaris ; façade (`HERMETO_CARGO__PROXY_*`) sur fd | code 0 ; `config.json` lu « sans » (401) puis « juste » (200, `auth-required`) ; 86 index et 88 crates « juste » ; dossier `captures-cargo-auth`, manifeste à part |
| MN5 : lecture anonyme ouverte, `requireAuthentication` faux, identifiants posés ; façade sur fd, sans capture | code 0 ; `config.json` « sans » (200, pas d'`auth-required`) ; index et crates « sans » ; journal : « cargo sends no credentials » |

Témoins prédits ensuite (au rejeu) : `konflux_mandataire.sh` cargo sur `captures-cargo-anonyme` (X1 égal hors marque ; X5
`cargo-dl-hors` refusé par la porte, une demande) ; `mandataires_temoins.sh` MT cargo : MT-base sur la capture anonyme, MT-juste,
MT-sans et MT-faux sur la capture authentifiée (sans : refus de la porte, une demande « sans » ; faux : deux demandes, « sans » puis
« fausse » ; juste : code 0, toutes « juste », sortie égale à MT-base).

## Recapture (2026-12-08T13:34:52Z à 13:35:54Z, `banc/nexus_capture_cargo.sh` sur `edaa653d`, journal `resultats/nexus-capture-cargo-1.txt`)

| Étape | Prédiction | Mesure |
|---|---|---|
| RC-A | code 0 ; `config.json`, 86 index, 88 crates | **tenue** : code 0 ; 2 `config.json` (la porte, puis cargo), 86 index, 88 crates |
| MN5 | code 0 ; tout « sans » ; journal « cargo sends no credentials » | **tenue** : code 0 ; 2 `config.json`, 86 index, 88 crates « sans » ; la ligne au journal |
| RC-B | code 0 ; `config.json` « sans » 401 puis « juste » ; tout « juste » | **tenue** : code 0 ; 2 `config.json` 401 « sans » et 2 « juste » (porte puis cargo), 86 index et 88 crates « juste » |

- Captures : `nexus/captures-cargo-anonyme` et `nexus/captures-cargo-auth`, 350 fichiers chacune ; manifestes
  `banc/nexus-captures-cargo-anonyme.sha256` et `banc/nexus-captures-cargo-auth.sha256` ; aucun canari dans les captures ; le
  `config.json` capturé en dernier dans la capture authentifiée est la réponse 200 lue avec les identifiants.
- Bancs adaptés : `konflux_mandataire.sh` prend la capture anonyme pour cargo (X1 et X5 `cargo-dl-hors`) ;
  `mandataires_temoins.sh` la capture anonyme pour MT-base cargo et l'authentifiée pour MT-juste, MT-sans et MT-faux.

## Prédictions des témoins cargo (`banc/cargo_temoins.sh`, avant le script)

Projet du banc : un paquet à une dépendance de registre (`itoa`), verrou écrit une fois par le vrai cargo (`generate-lockfile`,
réseau) ; `closure fetch` du commit courant ; réseau ouvert (crates.io) sauf mention.

| Témoin | Prédiction |
|---|---|
| CT0 : projet sain | code 0, 1 crate, sha256 égal au verrou |
| CT1 : `PATH` où `cargo` est un lien vers rustup (`~/.cargo/bin`) ; puis la cale de mise ; puis une copie de rustup nommée `cargo` | refus du paquet, cargo non lancé : « rustup or mise shim » pour les liens, « not the real cargo » pour la copie |
| CT2 : sortie sous un dossier dont un parent porte `.cargo/config.toml` | refus qui nomme ce fichier |
| CT3 : sortie sous un dossier dont un parent porte un `Cargo.toml` à `[workspace]` (le paquet n'en a pas) | refus qui nomme ce fichier |
| CT4 : `rust-toolchain.toml` (1.80.0) dans le paquet | code 0 (le vrai cargo l'ignore) |
| CT5 : `build.rs` canari dans le paquet | code 0, canari non créé |
| CT6 : `.cargo/config.toml` du paquet à `credential-provider` canari | code 0, canari non créé (`.cargo/` non copié) |
| CT7 : dépendance `path` hors du paquet | refus (sortie de cargo) |
| CT8 : verrou désaccordé (version changée) | refus (`--locked`) |
| CT9 : cargo de banc (`CLOSURE_CARGO`) qui lance le vrai cargo puis altère la crate de son cache | refus « sha256 differs from the checksum » |
| CT10 : cargo de banc qui ajoute une archive hors du verrou au cache | refus « not an archive of Cargo.lock » |
| CT11 : lien symbolique du paquet vers un fichier hors du paquet | refus « leads outside the package » |

## Témoins CT, essai (2026-12-08T13:37:14Z, `banc/cargo_temoins.sh` sur `29be7840`, journal `resultats/cargo-temoins-1-essai.txt`)

Toutes les prédictions CT0 à CT11 tiennent : CT0 code 0 ; CT1 lien vers rustup, cale de mise et copie de rustup refusés
(messages prédits) ; CT2 et CT3 refusés, fichier nommé ; CT4 code 0 ; CT5 et CT6 code 0, canaris non créés ; CT7 refusé (« no
matching package named `dehors` ») ; CT8 refusé (`--locked`) ; CT9 « sha256 differs » ; CT10 « not an archive of Cargo.lock » ;
CT11 « leads outside the package ».

## Prédictions du rejeu complet (rejeu 34, avant lancement)

| Partie | Prédiction |
|---|---|
| tests go | 18 paquets ok |
| `diff_fermetures.py` | 43 sur 43 ; les six cas cargo égaux à l'oracle, crates téléchargées par le vrai cargo |
| `temoins.py`, `temoins_suite.py` | inchangés |
| `pieces_e.sh` | fd construit hors réseau, témoin de la crate modifiée inchangé |
| `konflux_mandataire.sh` | cargo : base code 0 ; mesure sur la capture anonyme, code 0, X1 égal hors marque ; X5 `cargo-dl-hors` refusé, désormais par la porte (même règle, raison « dl … is not on the proxy's origin ») ; le reste identique au rejeu 33 |
| `mandataires_temoins.sh` | cargo : MT-base et MT-juste code 0, toutes « juste » pour MT-juste, sortie égale ; MT-sans refusé par la porte, 1 demande « sans » ; MT-faux refusé par la porte, 2 demandes (« sans » 401 puis « fausse » 401) ; aucun canari ; le reste identique au rejeu 33 |
| `cargo_temoins.sh` | CT0 à CT11 comme l'essai |
| reste | identique au rejeu 33 aux écarts connus près |

## Rejeu 34 (2026-12-08T13:38:20Z à 14:39:22Z, `banc/rejeu_final.sh` sur `b435f388`, code 0, binaire `0d5ca1e4…`, journal `resultats/rejeu-final-34.log`)

Comparé ligne à ligne au rejeu 33 (dates, durées, chemins temporaires, empreintes neutralisés) :
- **Tenu** : 18 paquets ; 43 sur 43 ; fd construit, témoin de la crate modifiée inchangé ; `konflux_mandataire.sh` cargo : base et
  mesure code 0, X1 égal, X2 176 demandes (`config.json`, index et crates, contre 89) ; MT cargo : MT-base et MT-juste code 0,
  sortie égale, 176 « juste » et 2 `config.json` 401 « sans » ; MT-sans : 1 demande « sans », refus de la porte ; MT-faux :
  1 « sans » et 1 « fausse », refus de la porte ; aucun canari ; CT0 à CT11 comme l'essai ; MT hors cargo identiques (MT-403 :
  7 et 24 contre 6 et 25, concurrence, déjà vu).
- **Défaut du banc** : X5 `cargo-dl-hors` refusé pour « cargo: not found in PATH » (`temoin()` lançait la façade avec
  `PATH=/usr/bin:/bin`). Corrigé (`3bc1cfe5`) ; `konflux_mandataire.sh` relancé seul sur le binaire du rejeu 34
  (`resultats/konflux-mandataire-34b.txt`) : X5 refusé par la porte, « dl 'https://127.0.0.2:18443/…' is not on the proxy's
  origin » ; le reste identique.
- **Écarts connus** : commits datés, empreinte du binaire, connexions de yarn, ordre de l'oracle sur `generic`, deux lignes du
  vrai Hermeto (`devlib`/`prodlib`, fichiers laissés sur `fichier-dossier`).
- Reste : verdicts (`verdicts-cargo-binaire.md`), état en vigueur, additif de l'ADR 0009, validation.

## Témoins de la porte sans témoin au banc, prédictions (relevé `date -u` : 2026-12-08T14:51:45Z), avant `banc/cargo_porte_temoins.sh`

Relecture du conseiller après les verdicts : deux branches de la porte n'ont qu'un test unitaire (`TestCargoGate` : « 401, then
no auth-required » et « 401, then 403 »), aucun témoin au banc. Le rejeu 34 n'a mesuré que MT-sans, MT-faux et le `dl` (X5).
L'outil ne change pas : pas de rejeu complet. Dispositif de `banc/mandataires_temoins.sh` (façade, mandataire de banc en mode
copie sous `unshare -rn`, `--exige-auth`, identifiants canaris justes, `strace -e execve`), projet fd.

| Témoin | Prédiction |
|---|---|
| CP-1 : capture **anonyme** (`config.json` sans `auth-required`), `--exige-auth` (le banc exige l'en-tête, comme un Nexus à lecture anonyme coupée et `requireAuthentication` faux, MN2) | refus, code 5, pas de `bom.json` ; raison « has no "auth-required": true … requireAuthentication » ; journal : 1 `config.json` 401 « sans » puis 1 `config.json` 200 « juste », aucune autre demande ; aucun `execve` de `cargo vendor` ; aucun canari |
| CP-2 : capture authentifiée, `--exige-auth` et `--interdit config.json` (403 après le contrôle de l'en-tête) | refus, code 5 ; raison « config.json refused the credentials (403): cargo not run » ; journal : 1 401 « sans » puis 1 403 « juste » ; aucun `execve` de `cargo vendor` ; aucun canari |

## Témoins CP-1 et CP-2 (2026-12-08T14:52:22Z à 14:52:25Z, `banc/cargo_porte_temoins.sh` sur `7b711aed`, binaire `0d5ca1e4…` = celui du rejeu 34, journal `resultats/cargo-porte-temoins-1.txt`)

| Témoin | Prédiction | Mesure |
|---|---|---|
| CP-1 (capture anonyme, `--exige-auth`) | refus, code 5 ; raison qui nomme `auth-required` ; 1 « sans » 401 puis 1 « juste » 200 ; pas de `cargo vendor` ; aucun canari | **tenue** : code 5, pas de `bom.json` ; « config.json read with the credentials has no "auth-required": true … (Nexus: requireAuthentication on the cargo repository) » ; `config.json` 401 « sans » puis 200 « juste », rien d'autre ; `execve` : la façade et la sonde `cargo --version` seulement ; canaris 0 |
| CP-2 (capture authentifiée, `--interdit config.json`) | refus, code 5 ; « refused the credentials (403) » ; 1 401 « sans » puis 1 403 « juste » ; pas de `cargo vendor` ; aucun canari | **tenue** : code 5 ; « config.json refused the credentials (403): cargo not run » ; 401 « sans » puis 403 « juste » ; `execve` : la façade et la sonde ; canaris 0 |
