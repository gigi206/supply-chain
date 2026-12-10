# cargo par le vrai cargo : verdicts du rejeu 34

Le cadrage, les mesures d'avant code (CB, CB-M, CB-G, CB-S, D-C4 sur le vrai Nexus), les décisions (D-C1 à D-C4,
« Vrai cargo + porte »), la conception, les additifs et les prédictions sont dans
[cadrage-cargo-binaire.md](cadrage-cargo-binaire.md).

Rejeu 34 : `banc/rejeu_final.sh` sur `b435f388`, de 2026-12-08T13:38:20Z à 14:39:22Z, code 0, binaire `0d5ca1e4…`, vrai cargo
1.99.1 (`~/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin/cargo`), journal
[resultats/rejeu-final-34.log](resultats/rejeu-final-34.log). Il est comparé ligne à ligne au rejeu 33, dates, durées, chemins
temporaires et empreintes neutralisés. Témoin X5 `cargo-dl-hors` refait seul après correction du banc (`3bc1cfe5`) :
[resultats/konflux-mandataire-34b.txt](resultats/konflux-mandataire-34b.txt). Essais d'avant le rejeu : recapture
[resultats/nexus-capture-cargo-1.txt](resultats/nexus-capture-cargo-1.txt), témoins
[resultats/cargo-temoins-1-essai.txt](resultats/cargo-temoins-1-essai.txt).

## Verdicts des prédictions du rejeu

| Partie | Prédiction | Rejeu 34 |
|---|---|---|
| tests go | 18 paquets ok | **tenue** |
| `diff_fermetures.py` | 43 sur 43 ; les six cas cargo égaux à l'oracle, crates téléchargées par le vrai cargo | **tenue** : 43 sur 43, écarts `[]` |
| `temoins.py`, `temoins_suite.py` | inchangés | **tenue** |
| `pieces_e.sh` | fd construit hors réseau, témoin de la crate modifiée inchangé | **tenue** : fd 10.5.2 construit ; témoin refusé (« the listed checksum has changed ») |
| `konflux_mandataire.sh` cargo | base code 0 ; mesure sur la capture anonyme code 0, X1 égal hors marque | **tenue** : base et mesure (`unshare -rn`) code 0 ; X1 88 fichiers, égal hors marque ; X2 176 demandes 200 (`config.json`, index et crates ; 89 au rejeu 33, quand le client de closure ne lisait pas l'index) ; X6 0 |
| `konflux_mandataire.sh` X5 `cargo-dl-hors` | refusé par la porte, « dl … is not on the proxy's origin » | **tenue après correction du banc** : au rejeu, refusé pour « cargo: not found in PATH » (le témoin lançait la façade avec `PATH=/usr/bin:/bin`, défaut du banc) ; refait seul sur le même binaire : « dl 'https://127.0.0.2:18443/repository/cargo-proxy/crates' is not on the proxy's origin » ; le reste du banc identique |
| `mandataires_temoins.sh` MT-base, MT-juste cargo | code 0 ; toutes « juste » pour MT-juste ; sortie égale | **tenue** : MT-base 176 demandes ; MT-juste 176 « juste » et 2 `config.json` 401 « sans » (la porte puis cargo lisent d'abord sans identifiants, comme cargo) ; sortie égale (8103 fichiers) |
| MT-sans cargo | refus de la porte, 1 demande « sans » | **tenue** : 1 demande ; « config.json requires credentials (401 or auth-required), and none are given: cargo not run » |
| MT-faux cargo | refus de la porte, 2 demandes (« sans » 401 puis « fausse » 401) | **tenue** : 1 « sans » et 1 « fausse » ; « config.json refused the credentials (401): cargo not run » |
| canaris (MT cargo) | aucun | **tenue** : 0 dans les fichiers ; 0 dans les `execve` des enfants (3 relus pour MT-juste, 2 pour MT-faux) |
| `cargo_temoins.sh` | CT0 à CT11 comme l'essai | **tenue** (table suivante) |
| reste | identique au rejeu 33 aux écarts connus près | **tenue** : MT hors cargo identiques (MT-403 : 7 demandes après le 403 et 24 raisons, contre 6 et 25 : concurrence, déjà vu entre l'essai et le rejeu 33) ; écarts relus : commits datés, empreinte du binaire, connexions de yarn, ordre de l'oracle sur `generic`, deux lignes du vrai Hermeto 0.64.0 (`devlib`/`prodlib`, fichiers laissés sur `fichier-dossier`) |

## Verdicts des témoins CT (`banc/cargo_temoins.sh`, rejeu 34)

| Témoin | Prédiction | Rejeu 34 |
|---|---|---|
| CT0 projet sain | code 0, 1 crate | **tenue** : 1 fichier, 0 refus |
| CT1 lien vers rustup (`~/.cargo/bin`) | refus, « rustup or mise shim » | **tenue** |
| CT1 cale de mise | refus, « rustup or mise shim » | **tenue** (le lien mène au binaire de mise) |
| CT1 copie de rustup nommée `cargo` | refus, « not the real cargo » | **tenue** : la sonde `RUSTUP_TOOLCHAIN=closure-sonde` échoue (« override toolchain 'closure-sonde' is not installed ») |
| CT2 parent à `.cargo/config.toml` | refus qui nomme le fichier | **tenue** |
| CT3 parent à `[workspace]`, paquet sans le sien | refus qui nomme le fichier | **tenue** |
| CT4 `rust-toolchain.toml` (1.80.0) | code 0 | **tenue** |
| CT5 `build.rs` canari | code 0, canari non créé | **tenue** |
| CT6 `.cargo/config.toml` à `credential-provider` canari | code 0, canari non créé | **tenue** |
| CT7 dépendance `path` hors du paquet | refus (sortie de cargo) | **tenue** : `cargo vendor` code 101 |
| CT8 verrou désaccordé | refus (`--locked`) | **tenue** : code 101 |
| CT9 cargo de banc qui altère la crate du cache | « sha256 differs from the checksum » | **tenue** |
| CT10 cargo de banc qui ajoute une archive | « not an archive of Cargo.lock » | **tenue** |
| CT11 lien hors du paquet | « leads outside the package » | **tenue** |

## Témoins CP de la porte, après les verdicts (relecture du conseiller)

Deux branches de la porte n'avaient qu'un test unitaire (`TestCargoGate`). Témoins ajoutés hors rejeu (l'outil ne change pas,
binaire `0d5ca1e4…` = celui du rejeu 34), prédictions commitées avant le script (`e85c945b`), journal
[resultats/cargo-porte-temoins-1.txt](resultats/cargo-porte-temoins-1.txt) :

| Témoin | Prédiction | Mesure |
|---|---|---|
| CP-1 : `config.json` sans `auth-required`, mandataire qui exige l'en-tête (cas MN2 du vrai Nexus) | refus qui nomme `auth-required`, 2 demandes, cargo non lancé | **tenue** : 401 « sans » puis 200 « juste » ; raison qui nomme `auth-required` et `requireAuthentication` ; `execve` : la façade et la sonde `cargo --version` seulement |
| CP-2 : `config.json` refusé 403 avec les identifiants | refus au 403, 2 demandes, cargo non lancé | **tenue** : 401 « sans » puis 403 « juste » ; « refused the credentials (403): cargo not run » ; même `execve` |

## Ce qui change pour l'utilisateur de closure

- **Le vrai cargo télécharge** les crates de registre d'un paquet `cargo`, dans `closure fetch` comme dans la façade :
  `cargo vendor --locked --versioned-dirs --respect-source-config` (D-C1, la commande de Hermeto sans `--no-delete`) vers un
  dossier jeté, puis closure relit les `.crate` d'origine du cache de cargo, contrôle chacun contre le `checksum` de
  `Cargo.lock` et les écrit à la même place qu'avant, `deps/cargo/<n>-<v>.crate` (D-C3, « Remettre la forme »). La sortie,
  l'oracle, `closure env` et la construction ne changent pas. Tout ou rien par paquet ; une archive absente ou en plus du
  verrou fait refuser.
- **Binaire** : `CLOSURE_CARGO` ou `cargo` du `PATH`. Une cale est refusée sans être lancée si son chemin résolu ne se nomme pas
  `cargo` (liens vers rustup ou mise), puis par une sonde `--version` sans réseau (`RUSTUP_TOOLCHAIN=closure-sonde`, `HOME`,
  `RUSTUP_HOME` et `CARGO_HOME` vides) : une copie de rustup échoue, le vrai cargo répond, sa version va au journal.
- **Copie et environnement** : copie jetable du paquet sous `<sortie>/tmp-cargo`, sans `.cargo/` ni `.git`, liens internes
  seulement ; `PATH` réduit à un lien vers cargo (plus un lien vers le git de closure s'il y a des dépendances git) ; `HOME` et
  `CARGO_HOME` neufs ; `CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow` comme Hermeto ; `SSL_CERT_FILE` de l'appelant ;
  vidages mémoire limités (`RLIMIT_CORE` à 0). rustc n'est pas lancé (CB-X, CB-X2 : `vendor` réussit sans rustc dans le `PATH`).
- **Dossiers parents** : refus avant cargo si un parent de la copie porte `.cargo/config` ou `.cargo/config.toml`, ou un
  `Cargo.toml` à `[workspace]` quand le paquet n'a pas le sien ; le message nomme le fichier.
- **Dépendances git** (D-C2) : clonées par closure comme avant (`deps/git`), puis dépôts nus reconstruits pour cargo, lus en
  `file://` seulement (`net.git-fetch-with-cli`, `gitconfig` de closure).
- **Mandataire cargo** : il devient le registre de cargo (`replace-with`, `sparse+<base>`, réglages de Hermeto dans
  `CARGO_HOME/config.toml`, 0600). Avant cargo, la **porte** lit `config.json` comme cargo, d'abord sans identifiants, puis avec
  s'il le demande (401 ou `auth-required`) ; elle applique la règle validée du `dl` (X5) :
  - identifiants refusés (401 ou 403) : refus, cargo non lancé, une demande « fausse » au lieu de 91 ;
  - identifiants demandés et absents : refus nommé, cargo non lancé ;
  - `config.json` lu avec identifiants sans `auth-required` : refus qui nomme `auth-required` (réglage Nexus
    `requireAuthentication`) (CP-1) ; 403 avec identifiants : refus (CP-2) ;
  - `config.json` anonyme sans `auth-required` : cargo n'enverra pas les identifiants ; le journal le dit (MN5).
- **`--cache`** n'est pas lu pour cargo (journal).
- **Inchangé** : les crates des sdists de pip passent par le client de closure (chapitre pip).

## Écarts et limites nommés

- **Écarts avec Hermeto** :
  - forme de sortie : `.crate` à plat au lieu du `vendor/` de `cargo vendor` (D-C3) ;
  - dépendances git : clones de closure lus en `file://`, là où le cargo de Hermeto les joint lui-même (D-C2) ;
  - `HOME` et `CARGO_HOME` neufs : le cargo de Hermeto, sans ces variables, lit et écrit le `~/.cargo` de l'utilisateur, et peut
    servir des crates d'un cache antérieur sans joindre le mandataire (mesuré au passage 1 de D-C4 ; constat, pas une faille) ;
  - `.cargo/` du projet non copié (Hermeto le réduit à `[registries]`) ; parents refusés (Hermeto les renomme le temps du
    lancement) ;
  - porte avant cargo sous mandataire ; cale refusée ; `SSL_CERT_FILE` transmis ;
  - pas de mode permissif (`cargo generate-lockfile`).
- **Prix mesurés** :
  - **mandataire à identifiants** : cargo n'envoie l'en-tête aux crates que si `config.json` déclare `auth-required`. Un dépôt
    Nexus doit donc avoir `cargo.requireAuthentication: true` (configuration des tests de Hermeto). Hermeto a la même limite
    (MN2-H, mesurée). Sans ce réglage, la porte refuse au lieu de laisser cargo planter (code 139, reproductible, CB-M1) ;
  - **revers** : un dépôt à `requireAuthentication` sert cargo avec identifiants seulement ; sans identifiants, cargo refuse
    (CB-A). konflux-build-cli n'en transmet aucun : un même dépôt ne sert pas les deux ;
  - **mot de passe faux** : sans la porte, cargo insistait jusqu'à se faire limiter par le Nexus (88 réponses 429), et le mot de
    passe juste recevait ensuite 429 un temps. Avec la porte, une seule demande « fausse » ; que cette demande seule ne fasse
    jamais limiter le compte : N ;
  - **refus des parents** : `~/.cargo/config.toml` est un parent de toute sortie sous `~` ; un poste qui en a un verra le refus
    (le banc n'en a pas) ; une sortie placée dans les sources d'un projet qui a un `.cargo/config.toml` est refusée ;
  - **`.cargo/` du projet ignoré** : un `[patch]` ou un `[source]` posé là change la résolution ; sans lui, `--locked` refusera ;
  - **hôtes** : sans mandataire, cargo joint `index.crates.io` en plus de `static.crates.io` ; la liste d'hôtes de closure est
    contournée, comme pour go, yarn et npm (les deux noms partagent les mêmes adresses Fastly, CB-H) ;
  - **vidages mémoire** : « limités », pas « coupés » : apport reste appelé par le tube `core_pattern` ; il a ignoré cargo,
    binaire hors paquet (relevé) ;
  - **cale par défaut** : sur une installation rustup, le `cargo` du `PATH` est une cale (`~/.cargo/bin/cargo`), et mise en
    pose une autre devant : closure refuse tant que `CLOSURE_CARGO` ou le `PATH` ne mène pas au binaire de la chaîne
    (`~/.rustup/toolchains/<chaîne>/bin`). Il a fallu ajouter ce dossier au `PATH` de chaque banc ; l'image de service devra
    le porter.
- **Banc** : les refus de la porte (sans identifiants, mot de passe faux, `auth-required` absent, 403, `dl` hors origine) sont
  mesurés sur les captures du vrai Nexus servies par le mandataire de banc. Sur le vrai Nexus, closure n'a été mesuré que dans
  des cas qui passent (RC-A, RC-B, MN5) ; MN1 à MN4 étaient le vrai cargo seul, sans closure.
- **Version** : seul cargo 1.99.1 est mesuré. Le comportement face à `auth-required`, la forme du cache
  (`registry/cache/<registre>/`) et le plantage (139) sur d'autres versions : N.
- **closure tué** : `<sortie>/tmp-cargo` reste, avec le `config.toml` de `CARGO_HOME` qui porte le jeton (0600), comme `tmp-go`
  et `.tmp-npm`.
- **N** : sous-modules git des dépendances git de cargo (non mesurés) ; mort de cargo par signal sur un refus autre que celui que
  la porte voit (un 403 de politique sur une crate) : closure en fait un refus du paquet portant la fin de la sortie, sans
  relance, mais ce cas n'a pas de témoin ; le réglage `requireAuthentication` du Nexus du propriétaire (question laissée sans
  réponse).

## Défauts trouvés en route

- **Mes affirmations** : « Hermeto a la même limite » écrit par déduction, puis mesuré (MN2-H) ; « vidages coupés » corrigé en
  « limités » ; « plantage vu une fois » devenu reproductible (CB-M1, CB-M1b, CB-M1f) ; argument « le mandataire » pour choisir
  cargo retourné par CB-M1 ; « sous-modules mesurés dans CB-G » faux, retiré ; la porte du premier dessin aurait refusé le cas
  anonyme ouvert (MN5), corrigée avant le code.
- **Outil** : recul trouvé à la relecture des témoins (le vrai cargo suit le `dl` de `config.json`, la règle validée X5 ne
  tenait plus) : la porte applique la règle du `dl` sous tout mandataire cargo ; `cargoCopy` ne copiait pas (ajout de
  `copyTreeExcept`) ; erreur de compilation dans `hasWorkspace`, vue au premier build.
- **Banc** :
  - mesure D-C4 : MN4 (mot de passe faux) lancée avant MN2 et MN3 a fait limiter le compte (429), passée en dernier ; Hermeto
    prenait le `~/.cargo` de l'hôte, puis `/root/.cargo` sous `unshare -r` : dossier vide monté sur `/root` ; dépôt recréé
    (403 au canari) : modifié en place ;
  - commentaire faux de `banc/mandataire_commun.sh`:19 sur l'environnement de cargo chez Hermeto, corrigé (CB-E) ;
  - X5 `cargo-dl-hors` lancé sans cargo dans le `PATH` (`3bc1cfe5`).

## Restes nommés, hors du chapitre

- Chapitres « vrai binaire » de pip, pnpm et bundler (et les crates des sdists de pip).
- Sous-modules git des dépendances git de cargo (N).
- Au prochain changement de l'outil : l'en-tête périmé de `internal/hermeto/config.go` et l'enveloppe `rules` inutilisée de la
  façade (restes du chapitre mandataires).

## Validation

**Validé** : « Je valide », relevé `date -u` juste après la réponse : 2026-12-10T15:49:34Z. Points dits avec la question :
- `auth-required` requis pour un mandataire cargo à identifiants (Nexus : `requireAuthentication`), même limite mesurée chez
  Hermeto ; revers : un dépôt sert cargo avec identifiants ou sans ;
- refus d'un parent à `.cargo/config*` (dont `~/.cargo/config.toml`) ou à `[workspace]` ; `.cargo/` du projet ignoré ;
- cale rustup par défaut : `CLOSURE_CARGO` ou `PATH` vers la chaîne ;
- `index.crates.io` joint en direct sans mandataire ;
- mot de passe faux : une demande refusée avec la porte (91 sans elle, puis compte limité) ; une seule qui ne limite jamais : N ;
- refus de la porte mesurés au banc seulement ; seul cargo 1.99.1 mesuré.

Seconde question, « Le dépôt cargo de ton Nexus a-t-il `cargo.requireAuthentication` activé ? » : « Je ne sais pas ». La
limite reste nommée (N) jusqu'à ce que le propriétaire le relève.
