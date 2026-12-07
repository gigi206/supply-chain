# Brique 16, Debian 12, jalon L1 : liste du chroot bookworm par simulation locale (prédictions)

Écrit le 07/12/2026, à sec, après « on attend quoi ? » du propriétaire, lu comme un « continue » : il ne vaut que la préparation. Réponse « Hors ligne (Reco.) » (A1) du [dessin](d12-dessin.md). **Rien n'est lancé.** Le script sera écrit après l'accord de lancement, commité, relu par le conseiller, puis lancé.

## But

Écrire la liste des paquets que `prefetch-deb` (variante bookworm) tirera pour que mmdebstrap installe le chroot `buildd` de bookworm. Elle sera au format de [`builder/paquets.txt`](../../06-deb-sbuild/builder/paquets.txt) : nom, version, architecture, sha256, taille, chemin dans le pool.

La liste vient de `mmdebstrap --simulate` de la graine, sur l'index de bookworm déjà en cache. C'est le même apt (3.0.3, couche racine `999a0ae4`) qui résoudra le chroot au passage réel du jalon B.

## Témoin d'abord : trixie, dont le vrai chroot est connu

La simulation n'a jamais été comparée à une installation réelle dans le PoC. Le témoin la compare d'abord sur trixie :

- **simulation** : même commande, sur l'index de trixie du 05/11 (`InRelease` `0584fba3…`, celui de la pipeline signée du constructeur, lignes 18 à 21) ;
- **réel** : les paquets installés du chroot trixie de la graine `627a3614`, lus dans `var/lib/dpkg/status` de `opt/sbuild/trixie-amd64.tar`, dans la couche `afb00709…` en cache.

Si le témoin n'est pas égal, la liste de bookworm n'est **pas** écrite : la simulation ne prédit pas le passage réel, et c'est une décision avec le propriétaire.

## Gestes (tous sur l'hôte, sans réseau, sans sudo)

1. **Entrées, revérifiées par sha256** :
   - couche racine de la graine, blob `999a0ae4…` (le nom du blob est son sha256), sous `~/.cache/supply-chain-poc/08/telechargements/oci/graines/…` ;
   - couche du chroot, blob `afb00709…`, même dossier ;
   - trixie : `InRelease` (`0584fba3…`) et `Packages.xz`, copie de `~/.cache/supply-chain-poc/06/rejeu-entrees/s1-06/hote/` ; `Packages.xz` contrôlé par l'`InRelease` ;
   - bookworm : `InRelease` (`77737fa4…`) et `Packages.xz` (`9e0b5aab…`), sous `~/.cache/supply-chain-poc/16/d12/bookworm/`.
2. **Racine extraite** de la couche `999a0ae4` dans `~/.cache/supply-chain-poc/16/l1/racine`, avec deux miroirs locaux (`dists/<suite>/InRelease` et `main/binary-amd64/Packages.xz`) montés en lecture seule.
3. **Simulation**, dans `unshare --map-auto --map-root-user -n -m -p --fork` puis `chroot`, comme les scripts OpenPGP de la 07d et de la 16 : réseau coupé par l'espace de noms (`-n`), aucun privilège réel.
   - Commande, copiée de l'appel `mm chroot buildd` de `construire-builder` (ligne 134), sans crochets ni sortie tar : `mmdebstrap --simulate --mode=root --variant=buildd <suite> <dossier vide> "deb [check-valid-until=no] file:///miroir <suite> main"`.
   - Sortie d'apt lue en mode verbeux : les lignes `Inst <nom> (<version> …)`.
4. **Écriture** : liste triée par nom, chaque ligne rapprochée de `Packages` (nom, version, architecture) pour le sha256, la taille et le chemin.
5. **Nettoyage** : dossier `16/l1` effacé par `unshare --map-auto --map-root-user find <chemin littéral> -delete` (fichiers créés sous uid décalé, précédent `openpgp-repetition.sh`, ligne 68).

## Le crochet de `/usr` fusionné

Lu dans le dessin : dans bookworm, `init-system-helpers` dépend de `usrmerge | usr-is-merged`. En simulation, aucun crochet ne s'exécute (manuel, lignes 7894 à 7902).

- **Choix de la session : sans crochet** (comportement par défaut de mmdebstrap 1.5.7 pour bookworm). apt prend la première alternative, `usrmerge`, qui fusionne `/usr` à l'installation. La simulation et le passage réel suivent alors le même chemin.
- **Écarté** : le crochet `merged-usr`, qui installe `usr-is-merged`. La simulation ne l'exécuterait pas, et la liste simulée ne serait pas celle du passage réel.
- Le propriétaire peut refuser ce choix.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| L1-1 | Aucune sortie réseau : l'espace de noms n'a que `lo`, et apt ne tente aucun hôte hors `file:` | interfaces vues dans l'espace ; lignes `http` de la sortie d'apt : 0 |
| L1-2 | Les entrées ont les sha256 attendus (4 fichiers d'index, 2 couches) | sha256 recalculés |
| L1-3 | apt de la racine accepte les deux `InRelease` avec son trousseau (`etc/apt/trusted.gpg.d/`, trois signataires présents pour bookworm) | code 0, aucune ligne `NO_PUBKEY` ni `not signed` |
| L1-4 | La simulation de trixie se termine avec le code 0 | code |
| L1-5 | **Témoin** : l'ensemble simulé pour trixie (nom, version, architecture) est **égal** aux paquets `install ok installed` du chroot de `627a3614` | différence symétrique : 0 |
| L1-6 | Ce chroot trixie compte **122** paquets, comme celui de S2 dans la 06 (README de la 06, ligne 838) | compte |
| L1-7 | La simulation de bookworm se termine avec le code 0 | code |
| L1-8 | La liste de bookworm contient `usrmerge`, `libfile-find-rule-perl` et `perl` ; elle ne contient pas `usr-is-merged` | présence |
| L1-9 | Chaque paquet de la liste de bookworm est dans le `Packages` de bookworm, à la version simulée ; aucun ne vient des rétroportages | rapprochement : 0 manquant |
| L1-10 | La liste de bookworm compte entre 110 et 140 paquets (**extrapolation** depuis les 122 de trixie, plus `usrmerge` et ses dépendances) | compte |
| L1-11 | Rien n'est écrit hors de `~/.cache/supply-chain-poc/16/l1`, du journal et de la liste ; le dossier `16/l1` est effacé à la fin | `find` avant et après |

## Ce qui en sortira

- `resultats/d12-l1.log` : journal, chemins personnels remplacés par `~`.
- `debian12/chroot-bookworm.txt` : la liste, seulement si L1-5 et L1-7 tiennent.
- Les dossiers `16/d12` et `16/j2/d12-gnupg` restent gardés : L2 lira encore l'index.

## Limites

- Le témoin égal dit que la simulation prédit le passage réel **sur trixie**. Sur bookworm, l'écart possible reste `usrmerge`, que trixie n'a pas exercé. Le vrai contrôle vient au jalon B : liste égale au `dpkg/status` du chroot bâti.
- En simulation, apt peut refuser une sélection que le passage réel accepte (manuel, lignes 5811 à 5818). Un refus se voit (code non nul) ; il ne donne pas de fausse liste.
- La partie trixie du miroir du constructeur (racine) reste la liste en service, sans changement : elle n'est pas recalculée ici.
- `-security` et `-updates` de bookworm restent hors de la liste.

## Accord et script

Question posée à 2026-12-07T10:38:35Z, sans recommandation (conseiller surchargé, prédictions non relues) ; réponse « **Sans crochet (usrmerge)** », verbatim, à 10:39:02Z. Elle vaut l'écriture du script, son commit, sa relecture par le conseiller, puis le lancement.

Script : [`d12-l1.sh`](../d12-l1.sh), écrit et commité ; shellcheck sans avertissement (deux notes SC2094 : le chemin du journal brut n'est que comparé). **Non relu, non lancé** : le conseiller n'a pas pu relire ce tour-ci, et le lancement attend sa relecture.

« **Relire puis lancer** », verbatim, à 2026-12-07T10:42:25Z. Relecture du conseiller après `71b97e83` (prédictions et script) : le dessin tient, cinq retouches avant le lancement, sans changer les prédictions. L'architecture est lue sans ancre de fin de ligne. Le journal garde le nombre de lignes `Inst` et les trois premières. `umask 022` et miroirs lisibles par tous. L1-1 porte sur les lignes `Get`, `Hit`, `Ign` ou `Err` en http(s). Lancement en arrière-plan. Deux retouches utiles en plus : L1-11 borné à `16/` et aux dossiers d'entrée ; le code de sortie fait foi pour L1-3. Retouches non relues.

## Passage 1 (2026-12-07T10:47:56Z à 10:48:05Z, code 1)

Journal : [`d12-l1-passage1.log`](d12-l1-passage1.log), 29 cas, 1 écart.

- **Le témoin tient** : 122 paquets simulés pour trixie, 122 installés dans le chroot de `627a3614`, différence symétrique 0 (L1-5 et L1-6).
- **La retouche de l'architecture était nécessaire** : la ligne `Inst` de `libc6` se termine par ` []`, après la parenthèse. Avec l'ancre de fin de ligne, l'architecture serait sortie vide.
- Entrées, absence de réseau, signatures et codes : L1-1 à L1-4, L1-7, L1-8, L1-9 et L1-11 tenues. `usrmerge`, `libfile-find-rule-perl` et `perl` sont dans la liste de bookworm ; `usr-is-merged` n'y est pas.
- **Écart L1-10** : 141 paquets pour bookworm, un de plus que la borne extrapolée (110 à 140). La prédiction n'est pas corrigée.
- **Défaut du script** : la liste n'a pas été écrite, parce que le script exigeait 0 écart. Les prédictions (section « Ce qui en sortira ») ne l'écrivent qu'à la condition de L1-5 et L1-7, et l'en-tête du script ajoute L1-9. La condition est ramenée à ces trois points ; L1-10 ne bloque plus. Dossier `16/l1` effacé, aucune trace ailleurs.

**Attendu du passage 2** (écrit avant son lancement, après la relecture du conseiller de `e3c2aac2`) : reprise de la même commande sous le même accord ; **code 1**, un seul écart (L1-10 à 141) ; liste écrite avec 141 lignes. Contrôles ad hoc ensuite : triplets égaux à ceux du passage 1, chemins sous `pool/main/` en `.deb`, somme des tailles, surplus de bookworm expliqué par les noms.

## Passage 2 (2026-12-07T10:50:01Z à 10:50:09Z, code 1) : conforme à l'attendu

Journal : [`d12-l1.log`](d12-l1.log), 29 cas, 1 écart (L1-10 à 141), comme attendu. Le témoin tient de nouveau (122 = 122).

**Liste écrite** : [`debian12/chroot-bookworm.txt`](../debian12/chroot-bookworm.txt), 141 lignes, sha256 `d49db0fb…` (lu dans le journal).

**Contrôles ad hoc** (commandes locales, 10:50:14Z et 10:50:30Z, non archivées en journal) :

- **Déterminisme** : les 141 triplets (nom, version, architecture) sont égaux à ceux du passage 1.
- **Chemins** : les 141 lignes sont sous `pool/main/` et finissent en `.deb` (condition de `prefetch-deb`, ligne 82).
- **Poids** : 107 207 816 octets pour le miroir bookworm du chroot. C'est le premier chiffre lu, utile aux prédictions de B.
- **L'écart L1-10, expliqué par les noms** (122 pour trixie, 141 pour bookworm, 95 communs ; 46 noms propres à bookworm, 27 à trixie) :
  - **`/usr` fusionné** : `usrmerge`, `libfile-find-rule-perl`, `libnumber-compare-perl`, `libtext-glob-perl`, soit 4 paquets (choix « Sans crochet ») ;
  - **vérification des signatures** : `gpgv`, `libgcrypt20` et `libgpg-error0` dans bookworm, à la place de `sqv` dans trixie ;
  - **bibliothèques de bookworm sans équivalent dans le chroot trixie** : la pile Kerberos et RPC (`libtirpc*`, `libnsl*`, `libkrb5-3`, `libgssapi-krb5-2`, `libk5crypto3`, `libkrb5support0`, `libkeyutils1`, `libcom-err2`) ; la pile GnuTLS (`libgnutls30`, `libnettle8`, `libhogweed6`, `libp11-kit0`, `libtasn1-6`, `libidn2-0`, `libunistring2`) ; `adduser`, `login`, `passwd`, `libsemanage*`, `libsepol2`, `util-linux-extra`, `libffi8` ;
  - **dans l'autre sens**, trixie découpe GCC 14 par triplet d'architecture (`*-x86-64-linux-gnu`, 7 noms) et renomme ses bibliothèques en `t64`.
  - Ces regroupements sont lus dans les noms. **Les chaînes de dépendance qui les tirent ne sont pas lues**, sauf celle d'`usrmerge`, lue dans l'index.
- **L'écart reste un écart** : la borne de L1-10 n'est pas corrigée.

**Limite** : le témoin égal vaut pour trixie. Pour bookworm, `usrmerge` reste non exercé dans un vrai passage, et le contrôle qui fait foi est celui du jalon B : liste égale au `dpkg/status` du chroot bâti.

**Relectures** : le conseiller a relu les prédictions et le script après `71b97e83`. Les retouches de `dd7d5453` n'ont pas été relues avant le passage 1, mais celle de l'architecture y a été confirmée (ligne `Inst` de `libc6` terminée par ` []`). Le correctif `e3c2aac2` a été relu ; la consignation de ces résultats ne l'est pas.
