# Brique 14, J3 : prédictions (écrites le 2026-12-03T08:55:00Z, avant tout lancement)

Statut : **préparation**, rien n'est lancé. Chaque étape demande l'accord nommé du propriétaire.

1. **Banc sur extras** (vault 9.7, 58 rpm, 3,6 Mo), par Pulp puis par reposync. Mesures :
   - signature de Rocky : le repomd et son `.asc` servis tels quels, ou des métadonnées republiées ;
   - immuabilité : ce qui empêche la copie de changer ;
   - place et charge, sans valeur pour 74 Go.
2. **Passage « métadonnées seules » sur AppStream et CRB**, pour les deux outils, avant toute synchronisation complète. Il vise à voir passer les métadonnées de modules et la taille des index, sans tirer de rpm. Prédiction : aucune n'est faite, les deux outils n'ont jamais tourné ici.
3. **Synchronisation complète** (74,11 Go) par l'outil retenu seulement, sur le disque de données attaché à `sc-stockage` (accords : sudo, configuration de la VM, téléchargement).

## Prédictions du banc réseau de reposync (écrites le 2026-12-03T09:26:32Z, avant tout passage autorisé)

Un passage du banc a joint vault 9.7 extras sans accord ([incident](j3-incident.log)). Il a vu le chemin réseau aller jusqu'au bout et la copie contenir un `repomd.xml.asc`. Ce n'est pas une mesure : il fonde les prédictions ci-dessous, que le passage autorisé doit confirmer ou démentir.
- **P1, extras, condition 1** : repomd égal au relevé du 17/11 ; `.asc` présent, valide et identique à celui lu à 08:35. Prédit tenu.
- **P2, extras, comptes** : 58 rpm, chacun au sha256 du primary. Prédit tenu.
- **P3, AppStream et CRB, condition 1** : comme P1. Prédit tenu, par analogie avec extras.
- **P4, AppStream et CRB, condition 3** : chaque type cité par le repomd est copié à son checksum, fichier `modules` compris. Pas de pari : extras n'a pas de modules.
- **P5, transfert** : de l'ordre de 52 à 76 Mo pour l'ensemble.

## Résultats (2026-12-03T09:31:09Z)

P1, P2, P3 et P4 tenues. P5 tenue, bornée : entre 51 380 410 et 78 217 058 octets ([bornes](j3-transfert.log)). Journaux : [`j3-reposync-extras.log`](j3-reposync-extras.log), [`j3-reposync-metadonnees.log`](j3-reposync-metadonnees.log).

## Prédiction de J4 (écrite le 2026-12-03T09:36:02Z)

Résolution hors ligne contre les métadonnées copiées ([`j3-resolution.log`](j3-resolution.log)) : le témoin `protobuf-compiler` se résout (19 paquets, dont `protobuf-compiler` de CRB et `protobuf` d'AppStream hors de la fermeture), et `nodejs` en 1:16.20.2-8.el9_4 (modules appliqués). Prédiction : avec les rpm de l'instantané complet, la construction de sample-app avec `protobuf-compiler` en dépendance de build passe sans réseau.

## Ce qui ferait retenir Pulp plutôt que reposync (écrit le 2026-12-03T09:44:37Z, avant tout banc de Pulp ; proposition de la session)

Pulp sera mis au banc sur extras sous les mêmes conditions 1 à 4, avec le même témoin. **Pulp serait retenu**, et reposync écarté, seulement si, à la fois :
1. il tient les conditions 1 à 4 au moins aussi bien que reposync. Pour la condition 1 : le repomd de Rocky et son `.asc` sont servis à l'identique, ou bien des métadonnées republiées et signées par une clé du PoC sont acceptées par décision du propriétaire ;
2. le témoin `protobuf-compiler` se résout contre ce qu'il sert ;
3. il apporte une mesure que reposync n'a pas : des versions immuables de dépôt, ou une déduplication mesurée entre deux instantanés ;
4. sa charge mesurée (services, mémoire) tient dans `sc-stockage` (2 vCPU, 6 Gi).

Sinon, reposync est retenu, et Pulp est consigné comme mesuré et non retenu dans l'ADR 0002.

## Amendement des critères de retenue de Pulp (écrit le 2026-12-03T10:02:06Z, avant tout banc de Pulp, après relecture du conseiller)

- **Critère 4 (charge)** : sur l'hôte, une borne de 2 CPU et 6 Gi ne prouve pas que Pulp tient à côté de Forgejo et Zot. On relèvera donc le pic de mémoire de Pulp et de PostgreSQL, et on le comparera à la mémoire libre de `sc-stockage`, qui n'est pas relevée à ce jour. Sans ce relevé, le critère reste « non mesuré ».
- **Critère 2 (témoin) et condition 3 (modules)** : extras seul ne peut pas les tester. Le témoin est dans CRB, et les modules sont dans AppStream et CRB. Le banc de Pulp ajoutera donc AppStream et CRB en politique `on_demand` (métadonnées sans rpm). BaseOS sera servi par le cache de la 05, comme pour reposync.

## Prédictions du verrouillage des dépendances de Pulp (écrites le 2026-12-03T10:08:13Z, avant le passage)

- **V1** : la résolution aboutit sur des roues seules. Les quinze paquets relevés le 03/12 ont une roue pour CPython 3.13, mais les dépendances transitives n'ont pas été lues : pas de pari ferme. **Cas d'échec** : un paquet sans roue arrête la résolution, rien n'est installé, et il faudra un nouvel accord (compilation, ou autre version).
- **V2** : toutes les entrées viennent de `files.pythonhosted.org`, avec un sha256.
- **V3** : le nombre de paquets du verrou dépasse nettement les 49 dépendances directes (Django et ses dépendances, aiohttp…). Pas de chiffre parié.
- **V4** : peu de roues sont tirées en entier, la plupart des métadonnées étant servies à part. Le cache de pip borne le transfert.

### Résultat du premier passage (2026-12-03T10:10:38Z)

V1 : **cas d'échec**. La résolution s'arrête sur `drf-access-policy<1.5.1,>=1.1.2` : aucune version trouvée en roues seules (« from versions: none ») ; le paquet ne publie que des sources, la dernière déposée le 02/03/2023 ([relecture du cache](j3-verrou-cache.log)). Rien n'est installé. V2 à V4 ne sont pas jugées.

## Prédictions du passage réel sur BaseOS (écrites le 2026-12-03T10:45:04Z, avant tout lancement)

- **B1, passe 1** : code 124, coupée à 120 s, avec une partie des rpm présents. Si elle finit avant (code 0), la reprise n'est pas mesurée, et le journal le dira.
- **B2, passe 2** : code 0. Les fichiers complets de la passe 1 sont gardés à l'identique (même inode, même date) ; seuls le rpm en cours à la coupure et les métadonnées sont réécrits, comme au banc hors ligne.
- **B3, condition 1** : `repomd.xml` au sha256 `fa6d5054…` (relevé du 17/11), `.asc` valide (VALIDSIG 21CB256A…) et identique à celui du cache de la 05.
- **B4, condition 3** : chaque type cité par le repomd est copié à son checksum. BaseOS n'a pas de fichier `modules`.
- **B5, rpm** : 2 160 rpm, chacun au sha256 du primary, i686 compris. Si reposync écarte i686, le compte sera plus bas et le verdict KO. On lira alors combien, sans trancher ici.
- **B6, durée** : pas de pari. Le débit est relevé.

**Ce qu'un KO change pour « reposync retenu »** :
- Un KO de B3, de B4 ou de B5 (hors écart d'architecture) sur ce premier passage à l'échelle rouvre la question de l'outil avant AppStream et CRB. Le plan de sortie (curl et gpgv, non mesuré) deviendrait alors la voie à mesurer.
- Un écart d'architecture seul ne rouvre rien. Il change la taille à retenir (71,99 Go au lieu de 74,11 Go), et le témoin sera à rejouer.
- Un échec réseau ou un timeout ne juge pas l'outil. Le passage est repris sur la même sortie.

## Prédiction du compte hors ligne par `reposync --urls` (écrite le 2026-12-03T10:50:14Z, avant le passage)

- **U1** : sans réseau, contre les quatre jeux de métadonnées déjà sur disque, `reposync --urls` liste autant de rpm que le primary de chaque dépôt : BaseOS 2 160, AppStream 8 708, CRB 2 653, extras 58, soit **13 579**. Cela vaut i686 compris, et sans filtrage des modules : c'est la lecture du code (`IGNORE_MODULAR_EXCLUDES`, architecture filtrée seulement par `--arch`).
- **Écarts possibles** : un compte plus bas peut venir de chemins de téléchargement en double (reposync les saute), d'i686 écarté ou d'un filtrage des modules. Les noms manquants seront relevés et classés par architecture.

### Résultat (relevé le 2026-12-03T10:50:44Z)

U1 **tenue** ([journal](j3-reposync-compte.log), de 10:50:21Z à 10:50:32Z, sans réseau, `repo_gpgcheck=1`) : BaseOS 2 160, AppStream 8 708, CRB 2 653, extras 58, soit 13 579 rpm listés, égaux au primary et à la mesure de J2. Aucun ne manque, aucun n'est hors du primary.

## Prédictions du banc hors ligne de l'archive de l'utilisé (écrites le 2026-12-03T11:03:32Z, avant le passage)

Banc [`j3-archive-banc.sh`](../j3-archive-banc.sh), sans réseau et sans accord : Zot jetable sur 127.0.0.1, dnf de `b-all` en surcouche. Les sources sont déjà sur l'hôte : les 222 rpm de sample-app (copie à plat de la 05) et les métadonnées signées des quatre dépôts (BaseOS sans les 17,00 Mo absents).

- **R1, assemblage** : chaque rpm de `m4b-liste.txt` est replacé, sous son dépôt, au chemin de son URL. Ce chemin est le `location href` du primary signé, et le sha256 du primary est celui de la liste. Résultat attendu : 222 sur 222, BaseOS 129 et AppStream 93.
- **R2, aller et retour dans Zot** : un artefact de métadonnées par dépôt (4) et un artefact pour le verrou (222 rpm). Restaurés dans un dossier neuf, ils redonnent la même arborescence aux mêmes sha256.
- **R3, construction de la racine** : dnf, avec `repo_gpgcheck=1` et `gpgcheck=1`, contre l'archive restaurée, installe les 222 NEVRA épinglés dans une racine vide. La transaction compte 222 paquets, tous tirés de l'archive, signatures vérifiées. La racine finale porte 222 paquets, plus la clé `gpg-pubkey`.
- **R4, témoin hors fermeture** : `protobuf-compiler` est résolu contre l'archive en 19 paquets, comme dans `j3-resolution.log`. Le téléchargement échoue ensuite sur les 2 rpm absents, `protobuf` et `protobuf-compiler`.
- **R5, témoin inverse** : contre le repodata recalculé de la 05 (copie à plat, non signée), `protobuf-compiler` n'est pas résolu (« No match »). C'est ce qui sépare l'archive de M3.
- **R6, témoin d'altération** : un octet changé dans le `repomd.xml` restauré d'AppStream fait refuser à dnf la signature du dépôt.

**Ce que le banc ne montre pas** : la construction de sample-app. R3 donne « résolu et installé », pas « construit ». Le lieu et la forme de J4 sont une question à part.

**Ce qu'un KO change** :
- R1 en KO (chemin ou sha256 différent du primary) : l'archive ne peut pas reprendre les métadonnées signées telles quelles, et la forme est à revoir.
- R3 en KO à la résolution : le verrou ne suffit pas contre les métadonnées complètes. Il faudrait borner la résolution, par exemple par une liste d'exclusion.
- R3 en KO au déroulement d'un scriptlet seul : c'est une limite du banc sans privilège, pas de l'archive. Elle sera relevée et classée.
- R4 résolu et téléchargé : un rpm hors fermeture serait présent, et c'est le banc qui serait faux.

### Résultat (relevé le 2026-12-03T11:06:43Z)

Passage du 2026-12-03T11:05:30Z au 2026-12-03T11:06:02Z ([journal](j3-archive-banc.log)). Un premier passage, à 11:05:12Z, s'est arrêté à la partie dnf : le dossier de journal de dnf n'existait pas (« Failed to open log file »). Le script a été corrigé (création du dossier), le passage effacé puis rejoué ; R1 et R2 y étaient déjà tenues ([journal du premier passage](j3-archive-banc-passage1.log)).

- **R1 tenue** : 222 rpm sur 222 replacés au `location href` du primary signé (BaseOS 129, AppStream 93). Le sha256 du primary, celui de la liste et celui du fichier sont égaux.
- **R2 tenue** : 4 artefacts de métadonnées et 1 artefact de verrou (222 couches, manifeste de 57 863 octets), poussés et tirés en 1 s. 260 fichiers restaurés, mêmes chemins et mêmes sha256. Le stockage de Zot pèse 293 693 730 octets.
- **R3 tenue** : `makecache` tenu (signatures des quatre repomd vérifiées). La transaction compte 222 paquets (BaseOS 129, AppStream 93), installés en 18 s avec `gpgcheck=1` (code 0 de dnf ; aucun témoin de rpm altéré dans ce banc). La racine porte 223 entrées : les 222 paquets et `gpg-pubkey`. dnf rend le code 0, et aucune ligne d'erreur ni d'avertissement n'apparaît.
- **R4 tenue sur le fond, en KO à la lettre** : `protobuf-compiler` est résolu, puis refusé au téléchargement sur les deux seuls rpm absents (« Error opening /mnt/appstream/Packages/p/protobuf-3.14.0-17… » et « …/crb/Packages/p/protobuf-compiler-3.14.0-17… : No such file or directory »). La transaction compte **18 paquets, et non 19**. Cause mesurée : ce banc pose `install_weak_deps=0`, que `j3-resolution.sh` ne posait pas. La seule différence entre les deux transactions est `glibc-gconv-extra`, rangé par dnf sous « Installing weak dependencies » dans `j3-resolution.log`. La prédiction n'est pas réécrite.
- **R5 tenue** : contre le repodata recalculé de la 05, « No match for argument: protobuf-compiler ».
- **R6 tenue** : « repomd.xml GPG signature verification error: Bad GPG signature » sur le repomd.xml d'AppStream altéré d'un octet.

## Prédictions de J4 sur l'hôte (écrites le 2026-12-03T11:58:48Z, avant le passage)

Script [`j4-hote.sh`](../j4-hote.sh), sans réseau et sans accord. Il rejoue d'abord le banc de l'archive ([`j3-archive-banc.sh`](../j3-archive-banc.sh)), puis construit sample-app dans la racine que R3 installe depuis l'archive restaurée.

**Sources** : celles de `~/.cache/supply-chain-poc/packaging/`, contrôlées par son `SHA256SUMS` (`sample-app-1.0.0.tar.gz` `07521c1e…`, `sample-app.spec` `918a83f5…`). Ce sont celles que `s1.sh` livre à M3 (`PKG`, ligne 180). Les macros de mock de la 05 (`s1.sh`, lignes 467 à 470) sont passées à `rpmbuild` : `_buildhost`, `source_date_epoch_from_changelog`, `use_source_date_epoch_as_buildtime` et `clamp_mtime_to_source_date_epoch`.

- **H1, chaîne de l'archive** : R1 à R6 donnent les mêmes résultats qu'au banc de J3, R4 compris à 18 paquets.
- **H2, construction** : dans la racine installée depuis l'archive, sans réseau, `rpmbuild -bs` puis `rpmbuild --rebuild` rendent le code 0. On obtient `sample-app-1.0.0-2.el9.src.rpm` et `sample-app-1.0.0-2.el9.x86_64.rpm`, avec `BUILDHOST` à `reproducible` et `BUILDTIME` à 1794787200, comme M3.
- **H3, comparaison à M3** : pas de pari. Les sha256 du src.rpm, du rpm et du binaire `sample-app` qu'il contient sont relevés et comparés à ceux de M3 (`s1-m3_build1.log` : src.rpm `c802e60a…`, rpm `864d55f4…`).
- **H4, témoin négatif** : une copie du spec, avec `BuildRequires: protobuf-compiler` en plus, passée à `dnf builddep` contre l'archive dans la même racine. La résolution aboutit, puis le téléchargement est refusé sur `protobuf` et `protobuf-compiler`. `rpmbuild` sur cette copie s'arrête sur « Failed build dependencies ».

**Ce qu'un KO change** :
- H2 en KO à cause d'un paquet manquant dans la racine : le verrou de la 05 ne suffit pas sans mock. L'écart sera relevé et classé.
- H2 en KO sur une limite de l'espace de noms sans privilège : c'est une limite du banc, à classer comme telle.
- H3 n'a pas d'issue KO. Un écart sera expliqué, en premier par le diff des en-têtes rpm.

### Premier passage de J4 (2026-12-03T11:59:56Z à 12:00:44Z) et ajout écrit avant le second (le 2026-12-03T12:01:17Z)

[Journal du premier passage](j4-hote-passage1.log) :
- H1 et H2 sont tenues.
- H3 : le rpm diffère de M3 (`153ce6ca…` contre `864d55f4…`), mais les 7 fichiers de la charge utile ont les mêmes sha256, binaire `sample-app` compris, et `PAYLOADDIGEST` est égal. La comparaison des en-têtes (`rpm -qp --xml`) ne trouve qu'une balise de différence : `Cookie` (« reproducible 1794787200 »), présente chez nous et absente chez M3. Les autres écarts (`Sha1header`, `Sha256header`, `Sigmd5`, `Sigsize`) en découlent. Explication, lue et non mesurée : `rpmbuild --rebuild` pose `Cookie`, alors que mock installe le src.rpm puis construit le spec par `-bb`.
- H4 : `dnf builddep` résout `protobuf` et `protobuf-compiler`, puis le téléchargement est refusé, comme prédit. Mais `rpmbuild -bb` du spec témoin échoue sur « Bad source » et non sur les dépendances de build : `--rebuild` avait effacé les sources. **C'est une erreur du script**, et la vérification des dépendances par rpmbuild n'a pas été mesurée.

**Ajouts pour le second passage** :
- **H3b** : le src.rpm produit est installé (`rpm -i`) dans un second `_topdir`, puis construit par `rpmbuild -bb`, comme le fait mock. Le rpm obtenu est **égal à celui de M3** (`864d55f4…`).
- Le spec témoin reçoit de nouveau l'archive de sources avant `rpmbuild -bb`. H4 est inchangée.

### Résultat du second passage (relevé le 2026-12-03T12:02:51Z)

Passage du 2026-12-03T12:01:31Z au 2026-12-03T12:02:29Z ([journal](j4-hote.log)), sans réseau (garde-fou `lo` seul dans chaque espace de noms).

- **H1 tenue** : R1, R2, R3, R5 et R6 sont tenues, et R4 donne de nouveau 18 paquets (en KO à la lettre, comme au banc de J3).
- **H2 tenue** : `rpmbuild -bs` puis `--rebuild` rendent le code 0 (8 s pour la construction). `BUILDHOST` vaut `reproducible` et `BUILDTIME` 1794787200.
- **H3** : par `--rebuild`, le src.rpm (`d3c54cf6…`) et le rpm (`153ce6ca…`) diffèrent de M3. La charge utile est la même : 7 fichiers aux mêmes sha256, binaire `sample-app` compris, et le même `PAYLOADDIGEST`.
- **H3b tenue** : avec `rpm -i` du src.rpm puis `rpmbuild -bb`, le rpm est **égal à celui de M3, bit à bit** (`864d55f486f423ce…`). L'écart de H3 tenait donc à la balise `Cookie` posée par `--rebuild`.
- **H4 tenue** : `rpmbuild -bb` du spec témoin s'arrête avec le code 11 (« Failed build dependencies: protobuf-compiler is needed »). `dnf builddep` contre l'archive résout `protobuf-compiler` et `protobuf`, puis refuse le téléchargement des deux rpm absents.
- **src.rpm** : celui de H2 (`d3c54cf6…`) diffère de celui de M3 (`c802e60a…`), cause non établie. Le src.rpm de M3 est absent de l'hôte (recherche complète sous `~/.cache/supply-chain-poc/05` : quatre sha256 distincts, aucun égal), donc ses en-têtes ne sont pas comparés. Lecture : mock produit le sien par `rpmbuild -bs --noclean --target x86_64 --nodeps`, sans `--target` ici.

## Prédictions de la moitié positive du témoin (écrites le 2026-12-03T12:06:37Z, avant tout passage)

Script [`j4-temoin-positif.sh`](../j4-temoin-positif.sh) ; banc hors ligne tenu ([journal](j4-temoin-positif-banc.log)). La suite hors ligne (cumul et construction) sera écrite après le passage réseau, sur ces prédictions.

- **T1, passage réseau** : les 7 fichiers de la liste fermée (18 940 556 octets) arrivent de `dl.rockylinux.org`, sans redirection, à la taille et au sha256 du jeu signé.
- **T2, BaseOS complet** : avec les 5 fichiers ajoutés, les 9 fichiers cités par le repomd de BaseOS (`fa6d5054…`) sont présents, et `makecache` le vérifie comme avant.
- **T3, cumul** : deux artefacts de verrou dans un Zot jetable, le premier à 222 rpm, le second à 224 (les 222 et les 2 nouveaux), restaurés dans le même arbre. On obtient 224 rpm distincts, aux sha256 du primary signé ; les blobs communs sont dédupliqués.
- **T4, construction** : contre l'archive restaurée, `dnf builddep` du spec témoin installe `protobuf` et `protobuf-compiler` avec `gpgcheck=1`, sans réseau. `rpmbuild -bb` du spec témoin rend le code 0.
- **T5, empreinte** : le rpm binaire du spec témoin est **égal à celui de M3** (`864d55f4…`). Une `BuildRequires` ajoutée n'entre pas dans l'en-tête du rpm binaire (lecture, non mesurée).

### Résultat de la moitié positive du témoin (relevé le 2026-12-03T12:19:32Z)

- **T1 tenue** ([journal](j4-temoin-positif-reseau.log)) : passage réseau de 2026-12-03T12:17:26Z à 12:17:29Z, sur « Lance le témoin », verbatim, réponse reçue à 2026-12-03T12:17:17Z. Les 7 fichiers (18 940 556 octets) sont arrivés en 2 s, à la taille et au sha256 du jeu signé.
- **T2 tenue** ([journal](j4-cumul.log), de 12:18:38Z à 12:19:10Z, sans réseau) : les 9 fichiers cités par le repomd de BaseOS sont présents, et `makecache` rend le code 0. Contrôle ajouté après relecture : les 35 fichiers cités par les quatre repomd ont le sha256 déclaré ([contrôle](j4-metadonnees-controle.log)).
- **T3 tenue** : verrou 1 (222 rpm) puis verrou 2 (224 rpm) poussés, puis restaurés dans le même arbre. On obtient 224 rpm distincts, et l'arbre restauré (272 fichiers) est égal à la source. Le second verrou n'a ajouté que 1 994 519 octets au stockage de Zot (310 701 296 puis 312 695 815) : les blobs communs sont dédupliqués.
- **T4 tenue** : `dnf builddep` du spec témoin installe `protobuf-compiler` et `protobuf` depuis l'archive, avec `gpgcheck=1` et le code 0, sans témoin de rpm altéré dans ce passage. La racine compte 225 entrées : 222 paquets, `gpg-pubkey` et les 2 nouveaux. `rpmbuild -bs`, `rpm -i` et `rpmbuild -bb` rendent le code 0. Le src.rpm témoin déclare bien `protobuf-compiler` en dépendance de build. Le spec n'appelle pas `protoc` : la dépendance est installée et admise par rpmbuild, pas utilisée.
- **T5 tenue** : le rpm binaire du spec témoin est **égal à celui de M3** (`864d55f4…`). Son src.rpm (`c624e875…`) diffère, comme attendu, puisqu'il porte la dépendance ajoutée.
- Retouche faite avant ce passage, hors prédiction : le contrôle de la racine attendait 224 entrées et en compte 225, car `rpm -qa` liste aussi `gpg-pubkey`.
