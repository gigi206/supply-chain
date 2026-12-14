# Brique 16, Ubuntu 24.04 : question des voies, après BE1

Préparée à sec le 2026-12-11, après « Continue » (note commencée à 20:03:02Z, `date -u`). Base : BE1 fait ([prédictions et résultat](u24-be1-predictions.md), commits `205279bf` et `d41d75cd`). Rien n'a été lancé pour cette note : lectures de code seulement, dans `be1-lecture` (scratchpad de la session, copies de mmdebstrap 1.4.3 et 1.5.7 de BE1) et dans `06/lintian/chroot` (lecture seule).

## Ce que BE1 a établi

- La liste du chroot est la même pour 1.4.3 et pour 1.5.7 (132 paquets, `status` égal à la liste, trois fois).
- Le tar diffère par les seuls 15 en-têtes `./dev` que mmdebstrap écrit lui-même avant la sortie de `tar` : 68 octets, dans la somme, le champ magique et la version. Le reste est égal au bit près (`d14dc312…`, 10 318 entrées, 0 différente).
- 1.4.3 est reproductible sur ce banc (deux bâtis, même sha256 `bf53d4f0…`).
- Limites : banc sans `mknod`, 1.5.7 de substitution (chroot lintian de la 06, apt 3.0.3), ni la VM ni le pod, ni la couche OCI.

## Le levier `--skip=output/dev`, lu dans le code

**Lu dans les deux versions** (numéros de ligne des copies de BE1) :

| Point | 1.4.3 | 1.5.7 |
|---|---|---|
| Sans le levier, `tar` reçoit `--exclude=./dev` et les entrées `./dev` sont écrites à la main | l. 5942-5944, 6027-6031 | l. 7145-7148, 7232-7236 ; s'y ajoutent `--exclude=./servers` et `--exclude=./servers/*` |
| Avec le levier, pas d'en-têtes écrits à la main ; `./dev` vient de `tar` lui-même, tel que `base-files` le crée | idem | idem ; `./servers` n'est plus exclu |
| `run_cleanup`, bloc `cleanup/dev` : sous le levier et pour un tar, retrait des entrées `./dev` posées pendant la construction | l. 3212-3245, liste `@devfiles` | l. 4284-4325, liste `@linuxdevfiles` |
| Liste des 15 entrées (noms, modes, types, cibles des liens) | l. 86-103 | l. 92-109 : mêmes valeurs, autre forme des noms (`./dev/…`) |
| Texte du manuel sur `output/dev` et `output/mknod` | l. 7444-7451 | l. 8678-8685 : identique (`diff` vide) |

**Asymétries lues** :

- **Attente des processus restés en fond** : 1.5.7 attend les processus encore vivants avant le nettoyage (l. 2990-3006). Son commentaire explique pourquoi : un processus qui garde `/dev/null` ouvert empêche le démontage, et le retrait des entrées sous `--skip=output/dev` échoue. 1.4.3 n'a pas cette attente (l. 1935-1946). L'effet attendu est un **échec** de 1.4.3 (`error "failed to unlink …"`), et non une différence silencieuse dans les bits. Non mesuré.
- **`./servers`** : sous le levier, 1.5.7 ne l'exclut plus. BE1 montre qu'il n'existe pas dans le chroot noble (X4 : 0 entrée seulement dans a1). Sans effet ici.

**Le chemin dépend de `mknod`** :

- **Sans `mknod`** (ce banc) : les entrées sont créées par liaison (fichiers vides montés, liens, répertoires) pendant la construction. Les tâches de nettoyage les démontent puis les retirent (1.4.3, l. 1149-1300 ; 1.5.7, l. 2205-2330, même logique). Un échec à ce stade n'est qu'un **avertissement** (`cannot unlink`, `umount … failed`). Sous le levier, ce qui reste est ensuite retiré par `run_cleanup`, où un échec est une **erreur**. BE1b joue donc aussi une partie de `run_cleanup`, et l'attente des processus en fond, absente de 1.4.3, concerne aussi le chemin du banc.
- **Avec `mknod`** (le pod de T, la VM) : les entrées sont créées pendant la mise en place, puis retirées par `run_cleanup`. Or le test `-e` de `run_cleanup` suit les liens : `fd`, `stdin`, `stdout` et `stderr` pointent vers `/proc/self/fd/…`, résolu **hors du chroot**, pour le processus de mmdebstrap. Si l'un de ses descripteurs 0, 1 ou 2 est fermé, le lien n'est pas retiré et entre dans le tar. Le résultat dépend donc de l'environnement (pod Tekton, VM), et non du seul code. Non mesuré.
- **Conséquence** : le banc local ne joue que le chemin sans `mknod`. Les deux vrais côtés ont `mknod`. Le contrôle « `./dev` vide dans le tar » devient donc un **critère nommé** du pod d'essai de T et de RV, et pas seulement de BE1b.

**`--skip=output/mknod` n'est pas un levier** : il ne saute que les entrées de type 3 (1.4.3, l. 5896). Les 7 autres entrées restent écrites à la main, avec le champ magique qui diffère.

## sbuild et le `./dev` du tar

- **sbuild 0.89.3** (celui de la VM ; lu dans `06/lintian/chroot`, `libsbuild-perl 0.89.3+deb13u4`, la révision de la VM n'est pas relue) :
  - à l'extraction, il écarte les entrées de type 3 et 4 du tar (`ChrootUnshare.pm`, l. 640-673) ; son test du champ magique lit 5 octets (`ustar`) et accepte donc les deux formes ;
  - à chaque session, `sbuild-usernsexec` crée lui-même ce qui manque sous `/dev` : fichiers montés par liaison (`null`, `zero`, `full`, `random`, `urandom`, `tty`, `console`), liens `fd`, `stdin`, `stdout`, `stderr` et `ptmx`, puis `pts` et `shm` (l. 394-495).
  - **Lu** : 0.89.3 n'a pas besoin des entrées `./dev` du tar.
- **sbuild 0.85.7** (celui de T et de D, dans la racine noble) : **absent des caches, non lu**. Ce qu'il faudrait y lire : s'il écarte `./dev` à l'extraction et s'il recrée les entrées. Deux façons :
  - télécharger `libsbuild-perl_0.85.7` depuis `snapshot.ubuntu.com` (accord nommé, un `.deb` de la liste de la racine relevée en L1) et lire son code ;
  - attendre la première construction de deb dans la racine noble (banc de D, BE2), où un échec serait visible.
- **Prix si 0.85.7 refuse un chroot sans entrées `./dev`** : l'échec n'apparaît qu'au banc de D, après la signature de T, B, L2 et P. Il faudrait alors retoucher la recette de T et resigner la chaîne. La lecture par téléchargement sera demandée **dans un second envoi**, après la réponse à cette question, si le levier est retenu.

## Prix d'un échec tardif

Sans mesure de plus, **la première mesure de 1.5.7 avec `mknod` sous le levier arrive à RV**, après la signature de T, B, L2, P et D. Si le chroot de la VM diffère alors (liens `/proc/self/fd` restés, par exemple), il faut retoucher la recette de T et resigner la chaîne, ou basculer sur la comparaison sans `./dev`. Pour mesurer plus tôt le côté 1.5.7 avec `mknod`, il faudrait un pod d'essai avec mmdebstrap 1.5.7 dans le cluster : la graine `sbuild-debian13@627a3614` dans Zot est la seule image lue qui le porte. **Sa présence dans Zot n'est pas relue** (lecture du vrai Zot sous accord nommé). Ce pod n'est pas proposé ici.

## Voies proposées

| Option (libellé) | Contenu | Ce que la réponse lance | Prix lu |
|---|---|---|---|
| **« Levier ./dev (Reco.) »** | Voie 1 avec `--skip=output/dev` dans la recette du chroot de T (non signée) et dans le script du rejeu. La politique garde l'égalité de couche, comme pour Debian 12. Repli nommé : avant la signature de T, l'option suivante ; après, une comparaison qui écarte les entrées sous `./dev` (`prefixe` et `reste` ne s'appliquent plus : il n'y a plus de préfixe fixe), ou une nouvelle signature | **BE1b**, banc local sans réseau ni sudo, sur le cache `16/u24-be1` (miroir et `.deb` de BE1) : trois bâtis (1.4.3 deux fois, 1.5.7 une fois) avec le levier. Script à écrire après l'accord, commité et relu avant lancement ; effets dans la section BE1b ci-dessous | Lu, non mesuré. Chemin avec `mknod` non joué avant le pod de T (1.4.3) et RV (1.5.7). sbuild 0.85.7 non lu : échec possible au banc de D |
| **« Comparer sans ./dev »** | Voie 1 sans levier. La politique de noble écarte les 15 en-têtes `./dev` et compare le reste au bit près (outil `u24-be1-outils.py`, sous-commandes `prefixe` et `reste`) | rien | **Changement de politique** par rapport à Debian 12. Mesuré par BE1 sur le substitut, sans `mknod` |
| **« Liste des paquets »** | Voie 3 : la politique lie le chroot par sa liste (noms, versions, sha256 des `.deb`), et non par ses bits | rien | Changement de politique plus large : deux chroots de même liste mais d'octets différents seraient admis |
| **« Racine noble en VM »** | Voie 2 : rebâtir dans la VM une racine noble, puis lancer mmdebstrap 1.4.3 et sbuild 0.85.7 depuis cette racine | rien | Le plus cher : outillage neuf dans la VM, avec le trousseau d'Ubuntu et sudo |

**Recommandation : « Levier ./dev (Reco.) »**. C'est la seule voie qui garde la politique d'égalité de couche de Debian 12 sans outillage neuf dans la VM. Son repli, la comparaison sans `./dev`, reste ouvert si BE1b ou RV échouent. BE1b ne coûte qu'un banc local sur un cache déjà là.

**La graine** n'est pas une option. BE1 est un fait mesuré pour 1.5.7 vers noble, mais la graine est absente du cache local, et la session ne la repropose pas (« Garder ubuntu:24.04 (A) », 10/12).

**BE2 reste à faire dans toutes les voies** : l'égalité du deb entre sbuild 0.85.7 et 0.89.3 n'est pas lue.

## Prédictions de BE1b (si « Levier ./dev (Reco.) »)

Mêmes entrées et même méthode que l'étape `local` de BE1 (`unshare --map-auto --map-root-user -n -m -p --fork`, puis `chroot`, `--mode=root`, sans `mknod`). Seul ajout aux deux commandes : `--skip=output/dev`. Sortie sous `16/u24-be1b/`, le cache de BE1 lu sans écriture.

**Ce que lance la réponse « Levier ./dev (Reco.) »**, et rien d'autre :
- écrire `u24-be1b.sh` (copie de l'étape `local` de `u24-be1.sh`, plus le levier), le commiter, le faire relire, recommiter, puis le lancer **en arrière-plan** ;
- aucun réseau (espace de noms réduit à `lo`), ni sudo, ni cluster, ni Zot, ni VM, ni signature, ni téléchargement ;
- **racines transitoires**, sous `16/u24-be1b/`, effacées en fin d'étape par `find … -delete` : la racine de l'image extraite deux fois (3 443 entrées chacune) et **une copie neuve** de `06/lintian/chroot` (434 423 559 octets, `du -sb`), jamais ce dossier lui-même ;
- **place laissée** : trois tars d'environ 386 Mo (1 158 167 040 octets pour ceux de BE1, `du -sb`), plus les journaux ; au plus 1,6 Go pendant l'étape (**chiffre faux, voir l'écart ci-dessous**) ;
- **reprises après erreur : non comprises**. Un arrêt du script se rapporte, et la reprise se demande.

| Repère | Prédiction | Confiance |
|---|---|---|
| V1 | Les trois bâtis réussissent (code 0) | haute |
| V2 | Aucun des 15 en-têtes écrits à la main : la première entrée du tar est `./` (que `tarfile` lit « . »), et non `./dev` comme dans les deux tars de BE1 ; la ligne « skipping output/dev as requested » est au journal de chaque bâti | haute (lu) |
| V3 | `./dev` est présent, en répertoire, et **vide** dans les trois tars | moyenne-haute : chemin sans `mknod`, retrait par les tâches de nettoyage |
| V4 | sha256 de a1 = sha256 de a2 | haute (BE1) |
| V5 | **sha256 de a1 = sha256 de b** | moyenne : même `tar` amont (1.35) mais révisions différentes (Ubuntu et Debian) ; le reste était déjà égal en BE1 |
| V6 | `status` égal à la liste (132), `/usr` fusionné, dans les trois | haute (BE1) |
| V7 | Diff par entrée (`u24-be1-outils.py diff`) entre a1 de BE1 et a1 de BE1b : les 14 entrées sous `./dev/` ne sont que dans BE1, et l'entrée `./dev` peut différer (en-tête écrit à la main contre en-tête de GNU tar). **Aucune différence hors de `./dev`** : le levier ne change rien d'autre | moyenne-haute |
| V8 | Aucun fichier écrit hors de `16/u24-be1b/` et du journal ; `06/lintian/chroot` inchangé | haute |

**Lecture écrite d'avance** :
- V5 tenue : le levier rend la voie 1 possible pour le chroot sur ce banc, sans changement de politique. Restent le chemin avec `mknod` (pod de T, RV) et sbuild 0.85.7.
- V5 échouée, V3 tenue : l'écart vient de `tar` lui-même ou de l'entrée `./dev` ; on lit le premier octet différent avant toute conclusion.
- V3 échouée : des entrées restent sous `./dev` sans `mknod`, ce que le code lu n'explique pas ; le levier n'est pas recommandable en l'état.

**Effets laissés** : `16/u24-be1b/` (trois tars d'environ 386 Mo, données de tiers, hors de git), gardé jusqu'à BE2 comme `16/u24-be1/`.

## Accord

Question posée le 2026-12-11 à 20:07:47Z, réponse le 2026-12-14 à 15:27:52Z (journal de la session, tronqué à la seconde) : « **Levier ./dev (Reco.)** », verbatim. La voie 1 avec `--skip=output/dev` est retenue ; la politique garde l'égalité de couche. La réponse lance BE1b tel que décrit plus haut, reprises non comprises. Script : [`u24-be1b.sh`](../u24-be1b.sh), écrit après l'accord. La lecture de sbuild 0.85.7 (téléchargement) sera demandée dans un second envoi, après BE1b.

## Écarts après la réponse

- **Place au pic, chiffre extrapolé faux** : la question disait « ~1,6 Go au plus ». Les racines ne sont effacées qu'en fin d'étape, comme en BE1. Pendant le bâti de b coexistent : a1 et a2 (environ 772 Mo), la copie lintian (434 Mo), les deux racines de l'image, l'arbre du chroot en cours (environ 380 Mo) et `b.tar` en écriture (386 Mo). Le pic recalculé dépasse 2 Go, de l'ordre de 2,3 Go : c'est un **calcul**, pas une mesure, et la même empreinte que BE1. La place laissée reste d'environ 1,2 Go. Le script relève la place libre au début et à la fin.
- **V2 et V7 reformulées après la réponse**, dans le commit du script (`a819c8c9`), après un essai de la fonction de lecture sur les tars de BE1. La réponse portait sur les formulations de `d7693894`.
- **Contrôles ajoutés après relecture** : sha256 de la couche de l'image, et sorties de version égales à celles de BE1 (E2), car V7 compare deux lancements à trois jours d'écart.

## Constats annexes

- **Place libre de `/home` en baisse de 34 Go** : 154 Go à 20:03Z (`df -h`), contre 188 Go à 19:14Z, et 223 Go avant l'étape `local` de BE1. Aucune tâche de la session ne tournait entre-temps ; la baisse n'est pas attribuée. BE1b prendrait au plus 1,6 Go.
- **Budget** : 166,0 h de calendrier à 20:03Z depuis 2026-12-04T22:00:45Z, pour 160 h estimées. Le seuil des 2× (320 h) n'est pas atteint.

## Résultat de BE1b

Lancé sur `88841f58` le 2026-12-14 de 15:33:54Z à 15:34:39Z ([journal](u24-be1b.log)) : **49 cas, 0 écart**.

- **Entrées et outils** : miroir de BE1 relu (InRelease et 132 `.deb`), couche `245c91b0…` revérifiée, trousseau égal à I6 ; sorties de version égales octet pour octet à celles de BE1 pour a1, a2 et b (E2).
- **V1** : les trois bâtis réussissent ; la ligne « skipping output/dev as requested » est au journal de chacun.
- **V2 et V3** : la première entrée des trois tars est `./` ; `./dev` est un dossier (mode 755, 0:0, `mtime` = SDE) **vide**.
- **V4 et V5** : les trois tars font 386 048 000 octets et ont **le même sha256 `835c2f4a…`**. 1.4.3 et 1.5.7 donnent le même chroot au bit près sous le levier.
- **V6** : `status` égal à la liste (132) et `/usr` fusionné dans les trois.
- **V7** : face au a1 de BE1, 10 304 entrées contre 10 318 : seules les 14 entrées sous `./dev/` manquent ; l'entrée `./dev` elle-même est égale pour `tarfile` ; aucune autre différence.
- **V8** : racines effacées ; aucun fichier écrit sous `16/` hors de `16/u24-be1b/` ; `06/lintian/chroot` sans chemin plus récent que le repère. Place occupée : 1 158 194 723 octets ; place libre de `/home` : 225 102 639 104 octets au début, 223 942 565 888 à la fin (le pic n'est pas mesuré).
- Seul avertissement, côté 1.5.7 comme en BE1 : `mount --make-rprivate / failed`.

**Lecture** : sur ce banc, le levier supprime le seul écart de BE1. La voie 1 avec égalité de couche est possible pour le chroot, **sans changement de politique**. Restent non joués : le chemin avec `mknod` (critère « `./dev` vide » au pod d'essai de T et à RV), le vrai 1.5.7 de la VM (apt 3.0.4), sbuild 0.85.7 (lecture à demander), BE2 et la couche OCI.

**Suite** : question de téléchargement de `libsbuild-perl_0.85.7_all.deb` (85 926 octets) et `sbuild_0.85.7_all.deb` (86 884 octets) depuis `snapshot.ubuntu.com` (sommes dans [`racine-noble.txt`](../ubuntu2404/racine-noble.txt)), pour lire leur traitement de `./dev`, puis T.

## Relectures

- Avant l'écriture du script, deux prédictions ont été reformulées (V2 et V7) : un essai de la fonction de lecture sur les tars de BE1 a montré que le premier bloc de b (1.5.7) est déjà de forme POSIX, et que `tarfile` voit l'entrée `./dev` des deux côtés. Le contrôle du champ magique ne départageait rien pour b.
- Script relu par le conseiller sur `a819c8c9` ; lancé sur `88841f58`, dont les retouches (sha256 de la couche, sorties de version comparées, en-tête, écarts écrits) ne sont pas relues.
- Note relue par le conseiller sur `4155b699`, après le commit. Retouches qui ont suivi : effets de BE1b listés, prix de sbuild 0.85.7, chemin sans `mknod` lu en entier dans les deux versions, repli après signature, V2 et V7 reformulées, contrôle « `./dev` vide » nommé pour T et RV. **Ces retouches ne sont pas relues.**
