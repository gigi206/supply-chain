# Brique 15, J4 : prédictions (écrites avant la question)

Écrites le 04/12/2026, après la préparation à sec de l'essai, avant toute question sur J4 et avant le script. J4 n'est pas accordé. Le script (`j4-entrees.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Ce que J4 ferait, s'il est accordé

Sur l'hôte, sans VM ni installation : télécharger et vérifier les entrées de l'essai pour **Ceph 21.2.0** (défaut proposé), dans `~/.cache/supply-chain-poc/15/j4` (hors git). **Plafond de 50 Mo par fichier, imposé par le script** (`curl --max-filesize`) ; curl sans `-L`. Aucune image n'est téléchargée (l'image est épinglée par digest depuis J3 ; son chemin vers la VM est un choix de J5).

| Hôte | Fichier | Usage |
|---|---|---|
| `download.ceph.com` | `keys/release.asc` | clé du dépôt ; empreinte lue par `gpg --show-keys` dans un trousseau jetable |
| `download.ceph.com` | `debian-21.2.0/dists/trixie/InRelease` | index signé, vérifié par `gpgv` avec cette clé |
| `download.ceph.com` | l'index `Packages` de `main` pour `amd64` que nomme `InRelease` (forme compressée retenue d'après `InRelease`) | empreinte sha256 comparée à `InRelease` |
| `download.ceph.com` | le paquet `cephadm` que nomme `Packages` (chemin `Filename`) | empreinte sha256 comparée à `Packages` |
| `api.github.com` | arbre racine de `ceph/ceph` à `v21.2.0`, puis un fichier de clé trouvé par chemin, s'il existe | seconde source de l'empreinte de `release.asc` |

`gh` part sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire. Le script s'arrête si `cephadm` manque à l'index signé.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| T1 | `release.asc` est une clé publique OpenPGP unique, lisible par `gpg --show-keys` | haute |
| T2 | `InRelease` est vérifié par `gpgv` avec cette clé seule | haute |
| T3 | `InRelease` nomme un index `main/binary-amd64/Packages` (au moins une forme) avec son sha256 | haute |
| T4 | L'index nomme un paquet `cephadm` en version 21.2.0, d'architecture `amd64` ou `all`. **S'il manque, le script s'arrête** | moyenne |
| T5 | Le paquet téléchargé a le sha256 de l'index, et pèse moins de 50 Mo | haute |
| T6 | L'arbre de `ceph/ceph` à `v21.2.0` contient un fichier de clé dont l'empreinte est celle de `release.asc` | basse |
| T7 | `InRelease` ne porte pas de `Valid-Until` | basse |

**T2, T4 et T6 comptent le plus** : T2 et T4 disent si `cephadm` peut venir d'un chemin signé sur Debian 13 ; T6 dit si l'empreinte de la clé a une seconde source. Sinon, la clé ne repose que sur l'hôte qui sert le dépôt : réserve écrite.

## Ce que J4 ne mesure pas

- Rien n'est installé ni exécuté depuis le paquet ; aucune VM.
- L'image de Ceph n'est pas téléchargée.
- Les dépendances Debian de `cephadm` viendront de l'archive Debian dans la VM (J5).
