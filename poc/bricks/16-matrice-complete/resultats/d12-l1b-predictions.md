# Brique 16, Debian 12, jalon L1b : liste du chroot bookworm sur deux miroirs, `main` et `bookworm-security` (prédictions)

Écrit le 07/12/2026 à partir de 12:04:00Z, à sec, après « continue » du propriétaire : il ne vaut que la préparation. Suite de la réponse « Ajouter -security (Reco.) » (11:24:47Z ; [grille](verdict-d12.md), question 2). **Rien n'est lancé.** Le script sera écrit après l'accord, commité, relu par le conseiller, puis lancé.

## But

Refaire [L1](d12-l1-predictions.md) avec deux sources pour le chroot `buildd` de bookworm : `main` (instantané du 05/11, déjà lu) et `bookworm-security` (instantané `20261207T000000Z`, lu par le [relevé de santé](d12-sante-reseau.log)). apt prend, pour chaque paquet, la version la plus haute des deux sources : même priorité 500, aucune des deux `InRelease` ne porte `NotAutomatic` ni `ButAutomaticUpgrades` (lu le 07/12). La liste qui en sort remplace [`debian12/chroot-bookworm.txt`](../debian12/chroot-bookworm.txt) (version à une source : commit `63e9824d`, sha256 `d49db0fb…`).

## Ce qui change par rapport à L1

Le script de L1 reste tel quel (il refuse de réécrire son journal et sa liste). Un script frère, `d12-l1b.sh`, reprend ses gestes avec six différences :

1. **Entrées en plus**, revérifiées par sha256 : `InRelease` de `bookworm-security` (`ae07932d…`, lu dans [`d12-sante-reseau.log`](d12-sante-reseau.log), ligne 20) et son `Packages.xz` (`47d7e382…`, 388 024 octets, contrôlé par l'`InRelease`), sous `~/.cache/supply-chain-poc/16/sante/sec/`. Relus le 07/12 à sec : sommes égales au relevé.
2. **Troisième miroir local** dans la racine, `miroir-bookworm-security/dists/bookworm-security/main/binary-amd64/`, avec la copie by-hash, comme les deux autres.
3. **Simulation de bookworm avec deux sources** : `"deb [check-valid-until=no] file:///miroir-bookworm bookworm main"` et `"deb [check-valid-until=no] file:///miroir-bookworm-security bookworm-security main"`. Le témoin trixie ne change pas.
4. **Rapprochement sur deux index** : chaque triplet simulé (nom, version, architecture) est cherché dans `main` et dans `-security`.
5. **Source nommée par apt** : dans le même espace de noms, avec les deux mêmes sources dans le même ordre, `apt-get download --print-uris <nom>=<version>` pour les 141 triplets, sur un état apt à part (`Dir::State`, `Dir::Cache`, `Dir::Etc::SourceList` sous `/tmp` de la racine, statut vide) après un `apt-get update` sur les miroirs `file:`. La ligne de la liste prend le chemin du miroir que l'URI nomme.
6. **Base figée** : la liste à une source est lue par `git show 63e9824d:…/chroot-bookworm.txt`, sha256 contrôlé (`d49db0fb…`), et non dans le fichier de travail que L1b remplace : un second passage comparerait sinon la liste à elle-même.

Dossier de travail : `~/.cache/supply-chain-poc/16/l1b`, effacé à la fin comme en L1. Journal : `resultats/d12-l1b.log`.

## Versions égales dans les deux sources : la liste suit apt

Lu à sec le 07/12 dans les deux index : **8 paquets** de la liste ont la même version dans `main` et dans `-security`, avec le **même sha256** (`libfile-find-rule-perl`, `libgcrypt20`, `libgnutls30`, `libgssapi-krb5-2`, `libk5crypto3`, `libkrb5-3`, `libkrb5support0`, `libtasn1-6`). La simulation ne dit pas d'où apt les tirerait : elle ne télécharge rien.

Ce n'est pas un choix de présentation. Au jalon B, mmdebstrap lira deux miroirs `file:` remplis par `prefetch-deb`, et apt demandera chaque `.deb` à **une** des deux sources. Si la liste range un de ces paquets sous le miroir qu'apt ne lit pas, le passage hors ligne échoue sur un fichier absent. La règle est donc : **la ligne suit la source qu'apt nomme**, mesurée par le geste 5.

- **Prédiction** (non mesurée) : `main` pour les 8, parce que c'est la première source listée.
- Les deux issues ont leur valeur commitée (L1b-12).
- Si la mesure ne tenait pas (URI absente ou ambiguë), la seule voie sûre serait de servir ces 8 fichiers sous les deux chemins : 8 téléchargements de plus dans `prefetch-deb`. Ce serait un prix à présenter au propriétaire, pas une préférence de la session.
- Pour T : l'ordre des sources de l'appel réel de mmdebstrap doit être celui de la simulation et du geste 5.

## Prédictions

Base des chiffres : lecture à sec des deux index le 07/12, liste attendue recalculée par python (sans mmdebstrap). Les 18 paquets plus récents dans `-security` sont ceux de [`d12-sante-lecture.log`](d12-sante-lecture.log) (lignes 13 à 30). Leurs `Depends` et `Pre-Depends` ne diffèrent de `main` que par des bornes de version, toutes tenues par l'ensemble (par exemple `patch` : `libc6 (>= 2.34)` au lieu de `>= 2.17`) ; `Breaks`, `Conflicts`, `Provides` (hors numéro de version), `Priority` et `Essential` ne changent pas. D'où l'attente d'un ensemble de noms inchangé.

| N° | Prédiction | Mesure |
|---|---|---|
| L1b-1 | Aucune sortie réseau : l'espace de noms n'a que `lo` ; aucune ligne `Get`, `Hit`, `Ign` ou `Err` en http(s) | comme L1-1, pour les deux simulations |
| L1b-2 | Les 8 entrées ont les sha256 attendus (2 couches, 6 fichiers d'index) | sha256 recalculés |
| L1b-3 | apt de la racine accepte les trois `InRelease`. `bookworm-security` est signé par les clés primaires `05AB9034…` (bookworm-security) et `AC530D52…` (bullseye-security), toutes deux dans `etc/apt/trusted.gpg.d/` de la couche `999a0ae4` (lu le 07/12) | code 0 ; lignes `NO_PUBKEY` ou « not signed » : 0 |
| L1b-4 | Témoin : la simulation de trixie se termine avec le code 0 | code |
| L1b-5 | Témoin : ensemble simulé de trixie égal au chroot de `627a3614` | différence symétrique : 0 |
| L1b-6 | Ce chroot compte 122 paquets | compte |
| L1b-7 | La simulation de bookworm sur deux sources se termine avec le code 0 | code |
| L1b-8 | **Mêmes noms** : les 141 noms de la liste à une source, ni plus ni moins | différence symétrique des noms : 0 |
| L1b-9 | **18 triplets changent**, exactement les 18 paquets de la lecture de santé, aux versions de `-security` ; les 123 autres triplets sont inchangés | différence des triplets avec `d49db0fb…` : 18 retirés, 18 ajoutés, mêmes noms |
| L1b-10 | Chaque triplet simulé est trouvé dans au moins un index ; quand il est dans les deux (8 cas), le sha256 et la taille sont égaux | rapprochement : 0 manquant, 0 conflit |
| L1b-10a | Lignes `Inst` de bookworm : origine `Debian-Security` seule pour les 18, les deux origines pour les 8, `Debian` seule pour les 115 autres | origines lues entre la version et `[amd64]` |
| L1b-10b | apt nomme une seule URI par triplet ; le miroir `-security` pour les 18, le miroir `main` pour les 115, et **`main` pour les 8** (prédiction non mesurée). D'où 18 lignes sous `pool/updates/main/` et 123 sous `pool/main/` [si `-security` pour les 8 : 26 et 115], toutes en `.deb` | URI de `apt-get download --print-uris` ; comptes des chemins |
| L1b-11 | `usrmerge` présent, `usr-is-merged` absent (choix « Sans crochet » inchangé) | présence |
| L1b-12 | La liste écrite a le sha256 **`66cb6aec7e3036d6f5c7b94a50c75094d3846c177a2485de2989f16b34c7891f`** et pèse **107 382 124 octets** (174 308 de plus qu'à une source) [si apt nomme `-security` pour les 8 : sha256 **`e5c1ed862fc625c1688e7de4692ea94e9e786b7e47303a8f6038df5b9fab6f75`**, même poids] ; les deux valeurs sont calculées depuis la base `63e9824d` | sha256 et somme des tailles |
| L1b-13 | Rien n'est écrit hors de `16/l1b`, du journal et de la liste ; `16/l1b` est effacé à la fin ; `16/sante/sec` n'est pas modifié | `find` avant et après ; sha256 des deux fichiers de `16/sante/sec` |

L1b-12 est la prédiction forte : si la simulation tire un autre paquet, une autre version ou une autre source, la somme diffère.

## Écriture de la liste

La liste n'est écrite que si le témoin (L1b-5), L1b-7, le rapprochement (L1b-10, 0 manquant et 0 conflit) et le geste 5 (L1b-10b : code 0 d'apt-get, une URI par triplet, aucune URI hors des deux index) tiennent. Sans le geste 5, la source des 8 versions égales n'est pas connue, et la liste ne peut pas être écrite. Elle remplace alors `debian12/chroot-bookworm.txt` ; l'ancienne reste dans git (`63e9824d`). Un écart sur L1b-8, L1b-9 ou L1b-12 n'empêche pas l'écriture, mais il est un écart à expliquer avant T.

## Après le passage

- L2 résoudra le verrou « sur l'index en cache » ([dessin](d12-dessin.md), ligne 102) : il lira aussi `-security`. Après la consignation, `InRelease` et `Packages.xz` de `-security` sont donc copiés, sha256 contrôlés, dans `~/.cache/supply-chain-poc/16/d12/bookworm-security/`. Le reste de `16/sante/` est ensuite effacé par `find <chemin littéral> -delete`, et P7 du relevé de santé est jugée là.
- `16/d12` (avec cette copie) et `16/j2/d12-gnupg` restent gardés jusqu'à L2.
- À la consignation : poids et sha256 de la liste à corriger au README de la 16 (ligne 183) et à docs/03 (ligne 41). Une relance de l'étape `lecture` de `d12-sante.sh` lirait la nouvelle liste : elle n'est pas prévue.
- Ensuite : rechiffrer les diffs des copies bookworm avec le second miroir (jalon T, [dessin](d12-dessin.md), ligne 54).

## Limites

- Les deux instantanés n'ont pas la même date : `main` au 05/11 (`InRelease` daté du 11/07/2026, version 12.15), `-security` au 07/12. Une nouvelle publication de `-security` change la liste : L1b est à refaire avec tout nouvel instantané.
- Le témoin égal vaut pour trixie, sur une source. Le passage à deux sources n'est pas exercé par un vrai chroot avant le jalon B, qui fait foi (liste égale au `dpkg/status` du chroot bâti).
- La lecture des `Depends` est faite à la main (python, à sec) et n'est pas archivée en journal ; la simulation la confirme ou non.
- Le geste 5 mesure le choix d'apt pour `apt-get download`. Que l'installation réelle de mmdebstrap fasse le même choix est attendu (même logique d'acquisition d'apt), mais pas mesuré avant B.
- `-updates` de bookworm reste hors de la liste.

## Relecture et lancement

Le conseiller a relu ces prédictions après `8dc58b46`. Une retouche bloquante : les 8 versions égales n'étaient pas un choix de présentation (geste 5, L1b-10a et L1b-10b, sha256 de la seconde issue calculé). Trois autres : base figée par `git show` (geste 6), index de `-security` gardé pour L2, absence de `NotAutomatic` lue. Retouches faites à 12:08:13Z, non relues.

Relecture du script après `d2e6ded3` : deux retouches bloquantes, `Acquire::Languages=none` dans l'apt à part du geste 5 (les `InRelease` listent `Translation-en` ; mmdebstrap le règle lui-même, ligne 3147) et la condition d'écriture ci-dessus alignée sur le script ; une utile, les lignes brutes de `--print-uris` au journal. Retouches non relues.

Aucune question n'est plus en suspens : le lancement local (sans réseau, sans sudo, sans cluster) relève de l'accord permanent du 18/11. Ordre : script écrit, commité, relu par le conseiller, recommité, puis lancé en arrière-plan.

## Passage 1 (2026-12-07T12:16:12Z à 12:16:28Z, code 0) : toutes les prédictions tenues

Lancé sous l'accord permanent du 18/11, sur `cba3bb3b`. Journal : [`d12-l1b.log`](d12-l1b.log), **50 cas, 0 écart**.

- **Entrées et témoin** : les 8 entrées et la base `d49db0fb…` ont les sha256 attendus ; aucune `InRelease` ne porte `NotAutomatic`. Le témoin tient : 122 paquets simulés pour trixie, 122 dans le chroot de `627a3614`.
- **Réseau** : `lo` seul et 0 ligne http(s), pour les deux simulations et pour le geste 5 (L1b-1).
- **Simulation de bookworm sur deux sources** : code 0 (L1b-3, L1b-7). Mêmes 141 noms ; exactement les 18 triplets prévus changent, aux versions de `-security` (L1b-8, L1b-9). `usrmerge` présent, `usr-is-merged` absent (L1b-11).
- **Rapprochement** : 0 triplet manquant, 0 conflit ; 8 triplets dans les deux index, avec le même sha256 et la même taille (L1b-10).
- **Origines des lignes `Inst`** : 8 à deux origines, 115 `main` seul, 18 `-security` seul (L1b-10a). Exemple : `libgcrypt20 (1.10.1-3+deb12u1 Debian:12.15/oldstable, Debian-Security:12/oldstable-security [amd64])`.
- **Source nommée par apt** : une URI par triplet, 123 vers le miroir `main` et 18 vers `-security`. **Les 8 versions égales sont prises dans `main`**, comme prédit sans mesure ; les URI brutes sont au journal (L1b-10b).
- **URI** : apt code `+` en `%2b` et `~` en `%7e` dans les URI de `--print-uris` (lignes brutes du journal). Le décodage ajouté au script était donc nécessaire.
- **Liste écrite** : [`debian12/chroot-bookworm.txt`](../debian12/chroot-bookworm.txt), 141 lignes, sha256 **`66cb6aec…`** et **107 382 124 octets**, égaux à L1b-12. Elle remplace la base `63e9824d`, et le diff git ne porte que sur les 18 lignes.
- **Traces** : rien d'écrit hors de `16/l1b`, du journal et de la liste ; `16/sante/sec` inchangé ; `16/l1b` effacé (L1b-13).

**Après le passage** :

- À 12:16:39Z, `InRelease` et `Packages.xz` de `-security` sont copiés avec `integre` dans `~/.cache/supply-chain-poc/16/d12/bookworm-security/`. Leurs sha256 (`ae07932d…`, `47d7e382…`) sont égaux au relevé de santé.
- À 12:16:44Z, `~/.cache/supply-chain-poc/16/sante/` est effacé (57 fichiers, 4,0 Mo, aucun sous uid décalé) par `find <chemin littéral> -delete`, code 0.

**Limites** :

- Le geste 5 mesure le choix d'`apt-get download`. Le banc de T (07/12, T-12) a installé hors ligne un chroot égal à la liste, avec un arbre qui servait les deux chemins. C'est cohérent avec ce choix, mais cela ne l'établit pas : à version égale, apt peut se replier sur l'autre source.
- Pour T, l'ordre des sources de l'appel réel doit être le même : `main` d'abord, `-security` ensuite.

**Relectures** :

- Le conseiller a relu les prédictions après `8dc58b46` et le script après `d2e6ded3`.
- Les retouches de `b4ae112e` et de `cba3bb3b` n'ont pas été relues avant le lancement.
- Cette consignation n'est pas relue.
