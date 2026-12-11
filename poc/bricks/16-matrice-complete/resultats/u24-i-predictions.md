# Brique 16, Ubuntu 24.04 : jalon I, tirage de l'image `ubuntu:24.04` (prédictions, à sec)

Écrit le 11/12/2026, fin de l'écriture à 10:59:55Z (`date -u`), après la reprise de la cible (« Reprendre (Reco.) », réponse à 10:54:28Z). Jalon I du [dessin](u24-dessin.md) : « tirage de `ubuntu:24.04@168a88cc…` : copie par digest dans Zot (`amont/library/ubuntu`, sur le modèle de la 06) et dans le cache », puis deux contrôles (versions, outils). **Lecture locale seulement** : ni requête, ni Zot, ni VM, ni `kubectl`. Le conseiller a relu l'orientation avant l'écriture. Le script n'est **pas** écrit : il le sera après l'accord, puis commité et relu avant tout lancement.

## Ce qui est tiré, et sous quelle référence

- **Le manifeste amd64, pas l'index** : `sha256:b7521181b30c566b297c6b60a0a59124213353c05552c67c76285ffef2866486`, seul descripteur `linux/amd64` de l'index `168a88cc…` de l'étiquette `24.04` (relevé U15, [journal](u24-releve-image.log)). C'est le précédent de la 06, qui a copié le manifeste amd64 de son amorce (`s1.sh`, ligne 41). Le script lira ce digest dans le journal du relevé, jamais à la main.
- **Contenu lu dans le cache du relevé** (`16/u24/image/amd64.json`, sha256 égal au digest) : une seule couche `tar+gzip` de **29 793 821 octets** (`sha256:245c91b0…`), configuration `sha256:c847a562…`.
- **Dans Zot** : `amont/library/ubuntu@sha256:b7521181…`, **sans tag**, comme l'amorce de la 06. Les tâches noble le liront sous la référence `sc-stockage.poc.test:5000/amont/library/ubuntu@sha256:b7521181…`.
- **Tenue dans Zot** (configuration **versionnée**, `stockage/zot.json`) : la politique de rétention de `**` a `deleteUntagged: false`, donc un manifeste sans tag n'est pas retiré par la rétention. Le nettoyage (`gc`) ne retire que des blobs non référencés. La configuration **en service** n'est pas relue. Le rejeu de zéro, qui vide Zot, ne connaît pas cette image.
- **Signature** : aucune. `cosign tree` donnait 0 entrée le 04/12 ([verdict J3](verdict-j3.md), ligne 107). L'intégrité tient au **seul digest**, vérifié par `oras` à la copie et recalculé ensuite.

## Hôtes

Mesurés ailleurs, pas pour cette image :
- `auth.docker.io` et `registry-1.docker.io` pour `oras` 1.3.6 sur `docker.io` (brique 15, K1, [`kr-referrers.sh`](../../15-archive-worm/kr-referrers.sh), ligne 8) ;
- `production.cloudfront.docker.com`, où `docker.io` redirige les blobs (brique 15, README, ligne 248, relevé par cosign en mode verbeux).

Le relevé de noble a joint `index.docker.io` avec crane, pas avec oras. Le script reprend la méthode de K1 de la 15 ([`k1-lecture.sh`](../../15-archive-worm/k1-lecture.sh), lignes 91 et 92) : la sortie de `oras --debug` passe **directement** dans `grep -oE 'https://[A-Za-z0-9.-]+' | sort -u`. Seuls les noms d'hôte sont écrits : **aucun fichier brut** n'existe, donc rien à effacer (les marques d'accès et les URL signées ne touchent pas le disque). Si l'extraction ne rend aucun nom, I1 sort « hôtes non établis », sans effet sur le tirage. Tout hôte hors de ces trois noms est un écart à dire, mais il ne peut pas être évité d'avance : `oras` suit seul la redirection des blobs.

## Étapes prévues

| Étape | Accord | Ce qu'elle fait |
|---|---|---|
| `reseau` | **nommé** ; une seule fois | `oras cp --debug docker.io/library/ubuntu@<digest>` vers un layout OCI neuf `~/.cache/supply-chain-poc/16/u24-i/oci` (anonyme : `--from-registry-config` sur un fichier `{}`) ; noms d'hôte extraits en tube. Refusée si `oci` existe déjà. Un tirage coupé laisse un layout partiel : rien n'est effacé, et une reprise (dossier neuf `oci-2`) se redemande |
| `lecture` | aucun (hors réseau, rejouable, sous-dossier neuf `lecture.XXXXXX`) | chaîne des digests ; couche lue **sans extraction** (python `tarfile` en flux) : versions de `var/lib/dpkg/status`, outils présents, trousseau d'apt |
| `publier` | **nommé** | GET anonyme de `amont/library/ubuntu` au digest (404 exigé, sinon arrêt sans écrire) ; `oras cp` du layout vers Zot par `poc-ecriture` (ÉCRITURE DÉFINITIVE) ; recopie depuis Zot dans un layout neuf, digests comparés ; copie d'authentification effacée, même en cas d'échec |
| `grafana` | **nommé** (même accord) | au moins 5 min après la ligne `# fin` de `publier` : compte des lignes d'audit de Zot sur `amont/library/ubuntu` et `poc-ecriture` |

`publier` exige que `lecture` ait tenu I2, I3 et I6 (chaîne des digests, clé de J2). Les lectures I4 et I5 ne bloquent pas la publication : l'image est l'amorce choisie (« Garder ubuntu:24.04 (A) »), et ces lectures servent la suite.

## Prédictions

| N° | Étape | Mesure | Prédiction |
|---|---|---|---|
| I1 | reseau | codes et hôtes | `oras cp` rend 0 ; hôtes parmi `auth.docker.io`, `registry-1.docker.io`, `production.cloudfront.docker.com` |
| I2 | lecture | manifeste du layout | sha256 égal à `b7521181…` ; contenu égal à `amd64.json` du relevé |
| I3 | lecture | configuration et couche | sha256 de chaque blob égal à son digest ; une couche de 29 793 821 octets |
| I4 | lecture | versions installées (`Status: install ok installed`), comparées par `dpkg --compare-versions` de l'hôte au **maximum** de `noble` et `noble-security` (`main` et `universe`) dans les index du cache `16/u24` à T | **non tranché**. Classes : égale ; plus ancienne ; **plus récente** (et, pour celles-ci, présente ou non dans `noble-updates` à T) ; nom absent des index. La classe « plus récente » règle les poches de l'amorce (question après I) |
| I5 | lecture | outils présents dans la couche (entrée `usr/bin/<nom>`, fichier ou lien, liens d'alternatives non suivis) | présents (noms de membres normalisés, `./` en tête ou non) : `bash`, `apt-get`, `awk`, `cat`, `chmod`, `cp`, `cut`, `date`, `du`, `find`, `grep`, `head`, `id`, `kill`, `mkdir`, `mv`, `nproc`, `rm`, `sha256sum`, `sleep`, `sort`, `stat`, `tail`, `tar`, `timeout`, `touch`, `wc`, `gzip` ; **`xz` non tranché** |
| I6 | lecture | trousseau d'apt de l'image (`usr/share/keyrings/ubuntu-archive-keyring.gpg` et `etc/apt/trusted.gpg.d/*`), empreintes par `gpg --homedir <vide> --no-default-keyring --with-colons --show-keys`, empreintes seules au journal (jamais d'uid) | contient `F6ECB3762474EDA9D21B7022871920D1991BC93C`, la clé de J2 ; le reste non tranché. **Si elle manque, `publier` ne part pas** et une question est posée : c'est le seul contrôle de `lecture` qui touche la confiance dans l'image |
| I7 | publier | GET anonyme de `/v2/amont/library/ubuntu/manifests/<digest>` | **404**. 200 : arrêt sans écrire (l'image y serait déjà). Tout autre code : arrêt sans écrire |
| I8 | publier | copie dans Zot, puis recopie depuis Zot | digest du manifeste égal à `b7521181…` ; digests de la couche et de la configuration égaux ; copie d'authentification effacée |
| I9 | grafana | lignes d'audit de Zot (`{noeud="sc-stockage", source="audit-zot"}`, filtrées sur `amont/library/ubuntu` et `poc-ecriture`) | au moins une ligne |

**Liste d'I5** : commandes des scripts des tâches bookworm [`prefetch-deb`](../debian12/taches/prefetch-deb.yaml) et [`construire-builder`](../debian12/taches/construire-builder.yaml), relevées par motif (relevé approximatif), plus `bash` (interpréteur des scripts), `gzip` (`tar -xzf` de Go) et `xz` (archive de Node, forme A). `mmdebstrap` n'y est pas : l'amorce l'installe hors ligne (L1).

**Si `xz` manque** : il entre dans la liste de l'amorce en L1 (`xz-utils` de noble), ou N5 prend le repli `node-v26.15.0-linux-x64.tar.gz` (somme dans le même fichier signé, nouveau téléchargement nommé, nouvelle écriture dans Zot). Le choix se posera alors en question.

## Commandes

Liste fermée ; rien d'autre ne part vers le réseau.

- **`reseau`** : `oras cp --debug --from-registry-config <fichier {}> docker.io/library/ubuntu@<digest> --to-oci-layout <cache>/oci@<digest> 2>&1 | grep -oE 'https://[A-Za-z0-9.-]+' | sort -u` (`mise exec`, oras 1.3.6 ; options `--debug`, `--from-registry-config` et `--to-oci-layout` lues dans `oras cp --help`).
- **`lecture`** (hôte, sans réseau) : `sha256sum` ; `jq` ; `python3 -I` (lecture en flux de la couche, `tarfile`, sans extraction ; seuls les membres du trousseau sont écrits dans le sous-dossier du passage) ; `dpkg --compare-versions` ; `gpg --homedir <vide> --no-default-keyring --with-colons --show-keys`.
- **`publier`** (vrai Zot, par l'hôte, adresse de `commun.sh`, CA `08/pki/ca-poc.crt`) : le GET d'I7 par `curl -q -sS --proto '=https' --cacert <CA>`, sans identifiants, sans `-L`, avec l'en-tête `Accept` du manifeste OCI (fonction de Q6 de N4) ; `oras cp --from-oci-layout <cache>/oci@<digest> <Zot>/amont/library/ubuntu@<digest> --to-ca-file <CA> --to-registry-config <copie d'authentification>` ; `oras cp` de Zot vers un layout neuf `tire.XXXXXX`, avec les identifiants de `poc-ecriture` (la recopie n'est pas anonyme).
- **`grafana`** : POST sur `/api/ds/query` de Grafana, auditeur, requête instantanée `sum(count_over_time({noeud="sc-stockage", source="audit-zot"} |= "amont/library/ubuntu" |= "poc-ecriture" [<fenêtre>]))` (fonction `graf` de N4). Seul le compte est lu.
- **Effet définitif** : la copie de `publier`.

## Ce qui n'est pas mesuré avant l'accord

- **État de sc-stockage et de Zot** : non lus. Zot a répondu à N4 (10:47Z).
- **Hôte des blobs pour cette image** : mesuré pour d'autres images de `docker.io` seulement.
- **Admission des pods** : non tranchée par la lecture. L'amorce de la 06 (`amont/library/debian@7378260c`, sans signature) a servi d'image de tâche et figure dans la liste de la porte ([`taches.yml`](../../08-trust-plane/politique/porte/taches.yml), ligne 51). Les politiques d'admission en service ne sont pas relues pour `amont/`. Une signature ou un horodatage de notre part, s'il est exigé, n'est pas couvert par I : ce sera vu au pod d'essai de T.
- **Données de tiers** : `var/lib/dpkg/status` porte des champs `Maintainer:`. Le journal ne garde que des noms de paquets, des versions, des comptes et des empreintes ; le cache `16/u24-i/` est rangé avec les données de tiers (jamais dans git).

## Effets laissés

- **Définitif** : le manifeste `b7521181…`, sa configuration et sa couche sous `amont/library/ubuntu` dans le vrai Zot.
- `~/.cache/supply-chain-poc/16/u24-i/` (environ 30 Mo par layout : `oci`, `tire.XXXXXX` ; passages `lecture.XXXXXX` avec les seuls fichiers du trousseau), hors git. Aucun fichier brut de débogage.
- Journaux `resultats/u24-i-<étape>.log` (jeton|token, `$HOME`, IPv4, adresses masqués).

## Accord et budget

- **Accord nommé** : téléchargement d'environ 30 Mo depuis `docker.io` (trois hôtes ci-dessus) ; écriture définitive dans Zot (`amont/library/ubuntu@b7521181…`, `poc-ecriture`) ; lectures de Zot (I7, I8) ; compte Grafana par l'auditeur (I9) ; lancement des quatre étapes après commit et relecture du script. Ni VM, ni `kubectl`, ni sudo, ni signature.
- **Budget** : dans la 16 (convention de la session). La borne calendaire de la 16 vaut 156,6 h au 11/12 10:37:05Z, face au seuil des 2× de 320 h.

## Erratum (11/12, relecture du script)

- `reseau` : si `oras cp` échoue, la cause n'est pas gardée (seuls les noms d'hôte sortent du tube). Le code et les blobs présents dans le layout partiel seront relevés par `ls`, puis une question sera posée, sans seconde tentative.
- Les noms d'hôte d'I1 sont des noms **vus** dans la sortie de débogage, pas des connexions prouvées.

## Réponse

« Autoriser I (Reco.) », verbatim, réponse reçue à 2026-12-11T11:53:32Z (question posée à 11:02:49Z) : les quatre étapes, arrêt sans reprise au premier écart. Script [`u24-i.sh`](../u24-i.sh) écrit ensuite, commité et relu avant tout lancement.

## Résultat (note du 11/12)

Script `u24-i.sh` `49f125c530f0848e`, relu après le commit `2261c424`, lancé tel quel pour les quatre étapes. **I1 à I9 tenues, 0 écart de mesure.**

- **`reseau`** ([journal](u24-i-reseau.log), 11:59:23Z à 11:59:27Z) : I1, `oras cp` code 0 ; hôtes vus : `auth.docker.io`, `production.cloudfront.docker.com`, `registry-1.docker.io`, rien d'autre.
- **`lecture`** ([journal](u24-i-lecture.log), 11:59:34Z à 11:59:41Z, passage `lecture.jBjFGc`) :
  - I2 et I3 : manifeste `b7521181…` égal à celui du relevé, configuration `c847a562…`, couche `245c91b0…` de 29 793 821 octets ;
  - **I4** (92 paquets installés) : 54 égaux au maximum de `noble` et `noble-security` ; **12 plus anciens** (dont `libc6` 2.39-0ubuntu8.12 contre 8.13, `libssl3t64`, `tar`, util-linux) ; **26 plus récents**, tous égaux à la version de **`noble-updates`** à T ; aucun absent des index ;
  - **I5** : les 28 outils listés sont présents ; **`xz` est absent** de l'image ;
  - I6 : trois membres de trousseau, trois clés principales, **les mêmes que celles de J2** (`790BC727…`, `843938DF…`, `F6ECB376…`).
- **`publier`** ([journal](u24-i-publier.log), 12:00:04Z à 12:00:06Z) : I7, **404** avant écriture ; I8, copie faite, recopie identique (manifeste, configuration, couche), copie d'authentification effacée. **`UBUNTU_AMORCE=sc-stockage.poc.test:5000/amont/library/ubuntu@sha256:b7521181b30c566b297c6b60a0a59124213353c05552c67c76285ffef2866486`**, **définitif**.
- **`grafana`** ([journal](u24-i-grafana.log), 12:05:21Z) : I9, **5 lignes d'audit** de Zot (`poc-ecriture` sous `amont/library/ubuntu`) dans la fenêtre de `publier`, ± 60 s ; le détail n'est pas lu.
- **Défaut du script, sans effet sur les mesures** : avec `set -e` rétabli avant `exit`, la trappe de sortie (`find …/auth -delete`) échoue quand le dossier `auth` n'existe pas, et le processus rend **1** alors que l'étape a rendu 0 (ligne `# fin`). Vu sur `lecture` (code 1, journal `code 0`) ; mesuré par un essai : `bash -c "set -e; trap '<find en échec>' EXIT; exit 0"` rend 1. Le même défaut touche `u24-node-n4.sh` (étape `local`, lancée avant toute création de `auth`). Aucune garde ne lit ce code : `publier` lit la ligne `bilan` du journal.
- **Ce que la lecture ouvre** : l'amorce noble porte des versions de `noble-updates` (26 paquets), et `xz` manque pour l'archive de Node (forme A). Ces deux points demandent un choix, posé à part.
- **Effets laissés** : l'image dans Zot ; `~/.cache/supply-chain-poc/16/u24-i/` (`oci`, `tire.*`, `lecture.jBjFGc` avec `status` et le trousseau : données de tiers), hors git.

## Relectures

- Orientation relue par le conseiller avant l'écriture.
- Texte relu **après** le commit `dbe79141`. Retouches faites ensuite : hôtes extraits en tube (méthode de K1), sans fichier brut ; fichier `{}` ; tirage coupé et reprise ; classes d'I4 contre le maximum de `noble` et `-security` ; noms de membres normalisés ; I6 bloque `publier` ; `--no-default-keyring` ; admission non tranchée. **Non relues.**
