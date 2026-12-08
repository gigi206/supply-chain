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
