# Brique 16, Debian 12, jalon L1b : liste du chroot bookworm sur deux miroirs, `main` et `bookworm-security` (prédictions)

Écrit le 07/12/2026 à partir de 12:04:00Z, à sec, après « continue » du propriétaire : il ne vaut que la préparation. Suite de la réponse « Ajouter -security (Reco.) » (11:24:47Z ; [grille](verdict-d12.md), question 2). **Rien n'est lancé.** Le script sera écrit après l'accord, commité, relu par le conseiller, puis lancé.

## But

Refaire [L1](d12-l1-predictions.md) avec deux sources pour le chroot `buildd` de bookworm : `main` (instantané du 05/11, déjà lu) et `bookworm-security` (instantané `20261207T000000Z`, lu par le [relevé de santé](d12-sante-reseau.log)). apt prend, pour chaque paquet, la version la plus haute des deux sources (même priorité 500). La liste qui en sort remplace [`debian12/chroot-bookworm.txt`](../debian12/chroot-bookworm.txt) (version à une source : commit `63e9824d`, sha256 `d49db0fb…`).

## Ce qui change par rapport à L1

Le script de L1 reste tel quel (il refuse de réécrire son journal et sa liste). Un script frère, `d12-l1b.sh`, reprend ses gestes avec quatre différences :

1. **Entrées en plus**, revérifiées par sha256 : `InRelease` de `bookworm-security` (`ae07932d…`, lu dans [`d12-sante-reseau.log`](d12-sante-reseau.log), ligne 20) et son `Packages.xz` (`47d7e382…`, 388 024 octets, contrôlé par l'`InRelease`), sous `~/.cache/supply-chain-poc/16/sante/sec/`. Relus le 07/12 à sec : sommes égales au relevé.
2. **Troisième miroir local** dans la racine, `miroir-bookworm-security/dists/bookworm-security/main/binary-amd64/`, avec la copie by-hash, comme les deux autres.
3. **Simulation de bookworm avec deux sources** : `"deb [check-valid-until=no] file:///miroir-bookworm bookworm main"` et `"deb [check-valid-until=no] file:///miroir-bookworm-security bookworm-security main"`. Le témoin trixie ne change pas.
4. **Rapprochement sur deux index** : chaque triplet simulé (nom, version, architecture) est cherché dans `main` puis dans `-security`.

Dossier de travail : `~/.cache/supply-chain-poc/16/l1b`, effacé à la fin comme en L1. Journal : `resultats/d12-l1b.log`.

## Choix de la session : versions égales dans les deux sources

Lu à sec le 07/12 dans les deux index : **8 paquets** de la liste ont la même version dans `main` et dans `-security`, avec le **même sha256** (`libfile-find-rule-perl`, `libgcrypt20`, `libgnutls30`, `libgssapi-krb5-2`, `libk5crypto3`, `libkrb5-3`, `libkrb5support0`, `libtasn1-6`). La simulation ne dit pas d'où apt les tirerait : elle ne télécharge rien.

- **Choix proposé : `main`** pour ces 8 lignes. Les octets sont les mêmes ; le diff de la liste se limite alors aux 18 paquets corrigés.
- **Autre choix : `-security`** pour ces 8 lignes (chemins `pool/updates/main/`). La liste dirait alors d'où vient chaque paquet présent dans `-security`, au prix de 8 lignes de diff en plus sans changement d'octets.
- Le propriétaire tranche ; les prédictions L1b-9 et L1b-10 sont écrites pour `main`, et la variante `-security` est donnée entre crochets.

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
| L1b-10 | Chaque triplet simulé est trouvé dans au moins un index ; quand il est dans les deux (8 cas), le sha256 et la taille sont égaux ; 18 lignes sous `pool/updates/main/`, 123 sous `pool/main/` [variante `-security` : 26 et 115], toutes en `.deb` | rapprochement : 0 manquant, 0 conflit ; comptes des chemins |
| L1b-11 | `usrmerge` présent, `usr-is-merged` absent (choix « Sans crochet » inchangé) | présence |
| L1b-12 | La liste écrite a le sha256 **`66cb6aec7e3036d6f5c7b94a50c75094d3846c177a2485de2989f16b34c7891f`** et pèse **107 382 124 octets** (174 308 de plus qu'à une source) [variante `-security` : sha256 non calculé, même poids] | sha256 et somme des tailles |
| L1b-13 | Rien n'est écrit hors de `16/l1b`, du journal et de la liste ; `16/l1b` est effacé à la fin ; `16/sante/sec` n'est pas modifié | `find` avant et après ; sha256 des deux fichiers de `16/sante/sec` |

L1b-12 est la prédiction forte : si la simulation tire un autre paquet, une autre version ou une autre source, la somme diffère.

## Écriture de la liste

Comme en L1, la liste n'est écrite que si le témoin (L1b-5), L1b-7 et le rapprochement (L1b-10, 0 manquant et 0 conflit) tiennent. Elle remplace alors `debian12/chroot-bookworm.txt` ; l'ancienne reste dans git (`63e9824d`). Un écart sur L1b-8, L1b-9 ou L1b-12 n'empêche pas l'écriture, mais il est un écart à expliquer avant T.

## Après le passage

- Effacement de `~/.cache/supply-chain-poc/16/sante/` après la consignation, par `find <chemin littéral> -delete` : P7 du relevé de santé sera jugée là (« gardé jusqu'aux questions de verdict, puis effacé » ; L1b en est le dernier lecteur).
- `16/d12` et `16/j2/d12-gnupg` restent gardés jusqu'à L2.
- Ensuite : rechiffrer les diffs des copies bookworm avec le second miroir (jalon T, [dessin](d12-dessin.md), ligne 54).

## Limites

- Les deux instantanés n'ont pas la même date : `main` au 05/11 (`InRelease` daté du 11/07/2026, version 12.15), `-security` au 07/12. Une nouvelle publication de `-security` change la liste : L1b est à refaire avec tout nouvel instantané.
- Le témoin égal vaut pour trixie, sur une source. Le passage à deux sources n'est pas exercé par un vrai chroot avant le jalon B, qui fait foi (liste égale au `dpkg/status` du chroot bâti).
- La lecture des `Depends` est faite à la main (python, à sec) et n'est pas archivée en journal ; la simulation la confirme ou non.
- `-updates` de bookworm reste hors de la liste.
