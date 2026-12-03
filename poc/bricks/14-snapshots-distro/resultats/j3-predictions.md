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
