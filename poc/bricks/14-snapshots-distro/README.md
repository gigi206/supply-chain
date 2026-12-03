# Brique 14 : snapshots-distro (cadrage)

Seuil (README racine, brique 14) : rebuild offline depuis un snapshot ; ADR 0002. Estimation : 2 pw (règle des 2× : 4 pw).

## Ouverture

Ouverte le 02/12/2026 (2026-12-02T21:59:27Z) sur « Brique 14 (snapshots) », verbatim, réponse du propriétaire à la question « Par quelle brique de 2c commence-t-on ? ». Cette réponse choisit la brique. Elle ne choisit ni l'outil (Pulp ou aptly : objet de l'[ADR 0002](../../../docs/adr/README.md)), ni une installation, ni un téléchargement, ni `pulp_go`. Chaque action suivante soumise à accord fera l'objet d'une question à part.

Le temps passé est relevé dans [`chrono.tsv`](resultats/chrono.tsv), pour que la règle des 2× puisse être jugée. La réponse du propriétaire est arrivée à 2026-12-02T21:56:01Z (heure du message dans le journal de la session, tronquée à la seconde) : la lecture de J0 a commencé là, avant la première ligne du chrono.

## Correction

En proposant cette brique, la session a écrit que Pulp est « Sain » au doc 04. C'est le verdict de synthèse ([doc 04](../../../docs/04-sante-projets.md), ligne 129). Mais la ligne du relevé (ligne 58) est vide : Scorecard « n/d », aucune colonne mesurée. Le [doc 00](../../../docs/00-etude-existant.md), §18, range ce score parmi les points non vérifiés. **Un relevé de santé est donc un préalable à toute installation.**

## Existant (lu, non mesuré ici)

- **05** (rpm) : la fermeture compte 235 fichiers, dont 222 rpm, pour 319 086 430 octets. Elle est poussée dans Zot. Deux builds `--hermetic-build` tournent sans réseau depuis la fermeture restaurée (M3). La source de résolution est `vault/rocky/9.7`, en `baseurl` fixes (D2 (a)) : un dépôt figé, mais sans durée de conservation garantie d'après le doc 00. L'outillage vient de Rocky 9.8 par digest (D4 (a)) ([README de la 05](../05-rpm-mock/README.md)).
- **06** (deb, Debian 13) : la résolution se fait contre l'instantané `snapshot.debian.org` `20261105T000000Z`, puis seule la fermeture compte ([README de la 06](../06-deb-sbuild/README.md)).
- **07d** : la chaîne deb en service (Go amont) garde le seul instantané `20261105T000000Z`. L'instantané de trixie-backports `20261121T080000Z` est le plan de sortie mesuré, pas la voie en service ([doc 04](../../../docs/04-sante-projets.md), ligne 219 ; [README de la 07d](../07d-deb-go126/README.md)).
- **Doc 00, §11**
  - Les snapshots publics servent **en secours seulement**.
  - Les vaults Rocky et Alma n'ont **pas de durée de conservation garantie**.
  - Pour CentOS Stream, un snapshot local est **obligatoire**.
  - En mode `on_demand`, un snapshot Pulp n'est pas une archive.

Le rebuild sans réseau depuis une fermeture est donc déjà mesuré. Ce qui manque : une **source de résolution locale et figée** dans la zone Stockage, à la place des sources publiques.

## Contraintes (lues)

- **Emplacement**
  - L'[ADR 0001](../../../docs/adr/0001-runtime-isolation.md), accepté le 02/12/2026, place les services de stockage en services systemd durcis sur `sc-stockage`, depuis les binaires vérifiés de `mise.toml`.
  - La forme d'installation de Pulp n'est pas relevée. Si elle sort de ce cadre, son emplacement touche un ADR accepté : c'est une décision du propriétaire.
- **Capacité**
  - `sc-stockage` : 2 vCPU, 6 Gi de mémoire ([définition libvirt](../08-trust-plane/libvirt/sc-stockage.xml)), 30 Go de disque ([`vm.sh`](../08-trust-plane/vm.sh), ligne 25 ; « Agrandir maintenant », 20/11/2026).
  - Hôte : mémoire totale 61,3 Gi, disponible 21,3 Gi ; disque `/` : 46 Gi libres (lu dans `/proc/meminfo` et par `statvfs`, 2026-12-02T21:59:27Z).
  - La taille d'un instantané local n'est pas connue. Un miroir partiel (les paquets des fermetures) et un miroir complet ne pèsent pas pareil.
- **Couverture**
  - Le doc 00 décrit aptly comme « Snapshots deb simples ». La session en déduit qu'il ne gère pas les dépôts rpm, sans l'avoir vérifié (à confirmer en J1). Si c'est le cas, l'alternative « Pulp ou aptly » n'a pas de repli pour rpm.
  - Côté rpm, la session n'a cherché que deux outils au doc 04, sans le balayer en entier :
    - createrepo_c, « À surveiller, chemin critique » (ligne 137), cohérent avec [`projects.tsv`](../../../tools/health/projects.tsv) ; la mention « hors chemin critique » de la ligne 134 (28/10) était périmée ; elle est barrée le 02/12/2026 (correction du cadrage, qui plaçait l'écart avec `projects.tsv`) ;
    - dnf 4, « À surveiller » par décision du 18/11/2026.
  - Le greffon `reposync` n'a pas de verdict propre.

## Jalons proposés (chacun soumis à accord)

| Jalon | Contenu | Accord requis pour |
|---|---|---|
| J0 | Ce cadrage, à sec | (fait) |
| J1 | Relevé de santé de pulpcore, pulp_rpm, pulp_deb, aptly, createrepo_c et dnf-plugins-core, sur le modèle de `releve_depot` de la [05](../05-rpm-mock/sante.sh) et de [`scorecard.sh`](../../../tools/health/scorecard.sh) ; hôtes joints : `api.github.com` et `api.securityscorecards.dev` | requêtes externes |
| J2 | Choix de l'outil, de sa forme d'installation, de son emplacement, de la lecture mesurable du seuil et du sort de `pulp_go` | décision du propriétaire |
| J3 | Instantané local, d'abord partiel (paquets des fermetures de la 05 et de la 06) | téléchargements, installation |
| J4 | Résolution contre l'instantané local sans sortie Internet, avec témoin négatif, puis rebuild | pods et Jobs du cluster |
| J5 | ADR 0002 rédigé, à accepter | acceptation par le propriétaire |

**`pulp_go`, à trancher en J2** : l'exigence du propriétaire du 30/10/2026 ([doc 00](../../../docs/00-etude-existant.md), §11) dit que si Pulp est retenu, les plugins manquants sont écrits, comme `pulp_go`. La session en déduit que les 2 pw de l'estimation ne comptent pas ce travail, sans l'avoir vérifié. Brancher un GOPROXY toucherait aussi le prefetch Go, hors de cette brique.

**Lecture du seuil proposée pour J2, à trancher** : la résolution se fait contre l'instantané local, sans sortie Internet. Un témoin montre qu'elle échoue sans cet instantané. Le build qui suit donne les mêmes empreintes que celui de la brique d'origine.

## J1 : relevé de santé (note de 2026-12-02T22:05:20Z, retouchée à 2026-12-02T22:07:54Z après relecture du conseiller)

Lancé sur « Lancer J1 », verbatim, réponse du propriétaire à « Lance-t-on le relevé de santé J1 (requêtes vers GitHub et Scorecard) ? ». [Journal](resultats/sante-j1.log) et [complément](resultats/sante-j1-complement.log) ; aucune installation ni aucun téléchargement hors des réponses d'API. [Grille et verdicts proposés](resultats/verdict-j1.md), **non inscrits au doc 04** avant la décision du propriétaire.

- **Pulp** : pulpcore, pulp_rpm et pulp_deb sont actifs (releases du 26/11, du 28/10 et du 11/09/2026). Aucun n'a de Scorecard (API : HTTP 404) ni de SECURITY.md dans le dépôt (HTTP 404 sur trois chemins ; la politique éventuelle de l'organisation n'est pas mesurée). Pour pulp_rpm, 74 fusions sur 100 viennent d'une seule personne. Verdict proposé : **À surveiller** pour les trois.
- **aptly** : une release en un an, 100 fusions sur 100 par une seule personne, Scorecard 3,8 ; il se décrit comme un outil de dépôts Debian, et aucune ligne de son README ne cite rpm. Verdict **à trancher** : À surveiller (actuel) ou Risqué (« mainteneur unique sans soutien », à la lettre).
- **dnf-plugins-core** (`reposync`) : la dernière release date du 11/03/2025. C'est donc **Risqué à la lettre**. Or il est **déjà exécuté par la 05**, close : `python3-dnf-plugins-core` 4.3.0-24.el9_7 de Rocky est dans l'image de bootstrap dérivée de mock, et mock lance `dnf-3 builddep`. Le verdict de dnf 4 (18/11/2026) ne le nomme pas. Côté distribution, hors ligne : Rocky 9.8 le reconstruit en 4.3.0-26.el9 (16/02/2026), d'après le primary vérifié par la 05 le 18/11 ([grille](resultats/verdict-j1.md), additif). Question à part.

**Verdict de Pulp inscrit** (2026-12-02T22:11:06Z) : « À surveiller », verbatim, réponse reçue à 2026-12-02T22:10:44Z à la question « Quel verdict inscrit-on au doc 04 pour pulpcore, pulp_rpm et pulp_deb ? ». Inscrit au [doc 04](../../../docs/04-sante-projets.md) (Pulp retiré de « Sain », nouvelle ligne datée) ; pulp_rpm et pulp_deb ajoutés à [`projects.tsv`](../../../tools/health/projects.tsv). Reste proposé, non inscrit : dnf-plugins-core (question à part).

**Verdict d'aptly confirmé** (2026-12-02T22:22:41Z) : « À surveiller », verbatim, réponse reçue à 2026-12-02T22:22:12Z à la question « Quel verdict inscrit-on au doc 04 pour aptly ? ». Mention d'aptly au doc 04 complétée (mesures de J1, bus factor de 1, soutien non mesuré).

**Verdict de dnf-plugins-core inscrit** (2026-12-02T22:31:04Z) : « À surveiller », verbatim, réponse reçue à 2026-12-02T22:30:52Z à la question « Quel verdict inscrit-on au doc 04 pour dnf-plugins-core ? ». Nouvelle ligne datée au doc 04 (Risqué à la lettre, pondéré comme dnf 4, même condition de retour) ; ajouté à la ligne de dnf 4 du tableau des plans de sortie (plan non mesuré) et à `projects.tsv`. Le relevé réseau chez Rocky, d'abord annoncé, n'a pas été lancé : le primary vérifié par la 05 y répondait hors ligne.

## Préparation de J2 : lectures locales (note de 2026-12-03T08:24:10Z, retouchée à 2026-12-03T08:28:06Z après relecture du conseiller)

Lectures hors ligne, sans requête réseau ni connexion aux VM ([`j2-lectures.sh`](j2-lectures.sh), [journal](resultats/j2-lectures.log)). Chaque index lu est contrôlé contre une ancre déjà vérifiée par la 05 ou la 06.

**Résolution et téléchargement sont deux étapes distinctes.**
- La **résolution** est le calcul du verrou. Contre la source publique, elle s'est faite dans des étapes ponctuelles, hors pipeline signée :
  - rpm : mock dans un pod Kata lancé par `s1.sh` depuis l'hôte (étapes `verrou_brut` puis `verrou_derivee`, 17/11/2026), contre vault 9.7. Quatre dépôts sont actifs : BaseOS, AppStream, CRB et extras (relevé réel `m2-releve6.log`, lignes 1101-1102, et banc de la dérivée) ;
  - deb : verrou tiré des `Installed-Build-Depends` de S2 de la 06, contre l'instantané `20261105T000000Z`.
- La liste obtenue est ensuite figée sous signature. Les tâches de prefetch de la fermeture ne résolvent rien : elles **téléchargent** cette liste.
- **Une pipeline signée résout déjà sans réseau.** Pour les images de bootstrap et d'outillage de M1b, `prefetch-racine-rpm` copie toutes les métadonnées citées par le repomd, mais seulement les rpm de la liste. `construire-racine-rpm` lance ensuite `dnf install` sans réseau contre ce miroir partiel. Ce n'est pas le cas de la fermeture de sample-app.
- Le téléchargement n'admet que des URL publiques, par des motifs écrits dans les scripts signés : `dl.rockylinux.org/vault/rocky/9.x` (9.7 pour la fermeture), `pub/archive/epel/9.x`, `http://snapshot.debian.org/archive/debian/<instantané>`.
- Les politiques Cilium propres à ces tâches ouvrent `0.0.0.0/0` sauf les plages privées. Seul Zot (`192.168.161.13:5000`) est joignable en privé, et pour le rpm seulement.
- **Prix d'un J4 dans le cluster depuis un instantané local** : tâches réécrites et re-signées, pipelines re-signées, politiques Cilium modifiées.

**Tailles des dépôts complets** (somme des tailles de paquets dans les index) :

| Dépôt | Paquets | Taille | Lecture |
|---|---|---|---|
| vault 9.7 BaseOS (cible) | 2 160 | 12,86 Go (12,62 Go en x86_64 et noarch) | mesurée, repomd signé, ancre de la pipeline |
| vault 9.7 AppStream, CRB, extras (cible) | ? | ? | absents du cache, non mesurés |
| vault 9.8 BaseOS (outillage) | 3 689 | 23,25 Go (22,97 Go) | mesurée |
| vault 9.8 AppStream (outillage) | 11 212 | 35,18 Go (33,50 Go) | mesurée |
| archive/epel/9.8 (outillage) | 26 637 | 20,72 Go | mesurée, métadonnées non signées |
| Debian trixie main amd64 (06, 07d) | 68 825 | 119,50 Go | mesurée, sans sources, updates, security ni backports |

- BaseOS 9.7 ne pèse que 0,55 fois BaseOS 9.8 : la 9.8 ne remplace pas la mesure de la 9.7.
- La cible rpm (BaseOS et AppStream 9.7, x86_64 et noarch) ferait environ 31 Go si AppStream suivait le même rapport, environ 46 Go s'il égalait la 9.8. **Ce sont deux hypothèses, pas des bornes.** CRB et extras n'y sont pas comptés.
- L'outillage complet (9.8 et EPEL, x86_64 et noarch) pèse 77,19 Go.
- Pour comparaison, la fermeture rpm en service compte 222 rpm et 219,5 Mo (129 de BaseOS, 93 d'AppStream). La fermeture entière, image de bootstrap comprise, fait 319 Mo.

**EPEL** : la cible n'en utilise pas. L'outillage tire `pub/archive/epel/9.8`, figé (révision du 10/11/2026) mais sans métadonnées signées. `pub/epel/9`, qui bouge, ne figure plus dans les scripts du chemin en service (rejeu de la 05, M1b). Il reste cité dans `s1.sh`.

**Place libre** :
- `sc-stockage` : 30 Go de disque, dont 16,85 Go libres au dernier relevé archivé (rejeu du 01/12, avant les poussées ; aucune lecture depuis) ;
- hôte : 49,42 Go sur `/`, qui porte les disques des VM ; 146,42 Go sur `/home`.

**Conséquences (déduites, non mesurées)** :
- Le deb complet ne tient ni sur `sc-stockage` ni sur `/`.
- Le rpm complet de la cible ne tient pas dans les 16,85 Go libres de `sc-stockage`, même dans l'hypothèse basse.
- Le seul témoin qui sépare un instantané de M3 est une résolution **hors de la fermeture actuelle**, par exemple une dépendance de build ajoutée à sample-app. M3 échoue, un instantané complet réussit, un instantané partiel échoue. Rejouer la même fermeture donnerait le même résultat avec un instantané complet ou partiel.
- Doc 00, §11 : les instantanés publics servent « en secours uniquement », snapshot.debian.org comme les vaults de Rocky. Seuls les vaults y sont dits « sans durée de conservation garantie ». La 06 et la 07d tirent pourtant le deb de snapshot.debian.org en service : c'est un écart déjà présent, dont la 14 hérite.

**Question du seuil, posée au propriétaire** (« Quelle lecture du seuil retient-on pour la 14 ? ») :

Le témoin commun est une dépendance de build ajoutée à sample-app, hors de la fermeture actuelle, à résoudre puis à construire sans réseau.

| Option | rpm | deb | Témoin prédit | Prix |
|---|---|---|---|---|
| **A** (recommandée par la session) | instantané complet local de la cible : vault 9.7 BaseOS, AppStream, CRB et extras | inchangé : snapshot.debian.org, en service malgré le doc 00 | résolu et construit sans réseau | BaseOS seul prend 12,62 Go des 16,85 Go libres : `sc-stockage` à agrandir d'environ 15 à 30 Go, plus CRB et extras, sur les 49,42 Go libres de `/` de l'hôte (décision du propriétaire) ; ADR 0002 décidé sur le seul rpm ; aptly et pulp_deb jamais au banc |
| **B** | métadonnées complètes, rpm tirés à la demande | même forme possible | résolu sans réseau, puis échec au téléchargement, sauf rpm tirés d'avance | peu de disque ; forme déjà présente dans le miroir signé de M1b, servie par un nouvel outil ; doc 00 : un instantané à la demande n'est pas une archive |
| **C** | fermeture seule | fermeture seule | échec à la résolution, ou résultat égal à M3 | presque rien de neuf face à M3 |
| **D** | comme A | instantané complet de trixie main amd64 (119,50 Go) | résolu et construit sans réseau | plus de 150 Go : ni `sc-stockage` ni `/` de l'hôte, seulement `/home`, écart à l'ADR 0001 |

- **Prix de J4, quelle que soit l'option** :
  - résoudre à nouveau dans le pod de `s1.sh` demande une modification de Cilium, sans signature ;
  - télécharger par les tâches signées demande leurs re-signatures, celles des pipelines et une modification de Cilium ;
  - un banc sur l'hôte ne demande ni l'un ni l'autre.
- **Question suivante, pour A, B et D** : lire les métadonnées de vault 9.7 (AppStream, CRB, extras) pour mesurer la cible. C'est une requête externe, soumise à accord.

**Lecture du seuil retenue** (2026-12-03T08:29:53Z) : **A**, sur « A : rpm complet », verbatim, réponse reçue à 2026-12-03T08:29:09Z à la question « Quelle lecture du seuil retient-on pour la 14 ? ».
- Le seuil se lit ainsi : un instantané local complet de la cible rpm (vault 9.7 BaseOS, AppStream, CRB et extras), puis le témoin hors fermeture résolu et construit sans réseau.
- Le deb reste sur snapshot.debian.org : l'écart au doc 00 demeure. L'ADR 0002 sera décidé sur le seul rpm ; aptly et pulp_deb ne passeront pas au banc.
- Restent à trancher : l'outil (A n'implique pas Pulp), ce qu'on met au banc, la forme d'installation, l'emplacement et l'agrandissement du disque, le lieu de J4 (banc sur l'hôte, pod de `s1.sh` ou tâches signées) et `pulp_go`.
- Étape suivante : mesurer la cible par les métadonnées de vault 9.7, ce qui demande une requête externe soumise à accord.
- Lecture des métadonnées préparée à sec ([`j2-meta97.sh`](j2-meta97.sh)) : banc hors ligne tenu en `file://` sur le BaseOS 9.7 du cache, mesure égale à `j2-lectures.log`, primary repris du cache quand le repomd est égal au 17/11, refus avant tout téléchargement sur plafond et sur repomd altéré ([journal du banc](resultats/j2-meta97-banc.log)). L'étape `lecture` attend l'accord.

## J2 : mesure de la cible rpm (note de 2026-12-03T08:37:01Z, retouchée à 2026-12-03T08:39:38Z après relecture du conseiller)

Lecture externe faite sur « Lance la lecture », verbatim, réponse reçue à 2026-12-03T08:35:30Z, de 08:35:37Z à 08:35:44Z ([journal](resultats/j2-meta97-lecture.log)). Seul hôte joint : `dl.rockylinux.org`. Trois primary téléchargés (2,3 Mo, 0,66 Mo et 0,01 Mo) ; celui de BaseOS repris du cache ; aucun rpm téléchargé.
- Les quatre repomd sont signés par la clé de Rocky et **égaux à ceux du 17/11** : vault 9.7 n'a pas bougé depuis.
- Les quatre primary sont conformes à leur checksum.

| Dépôt vault 9.7 | Paquets | Taille | x86_64 et noarch | Dernière construction par nom et arch (approximation) |
|---|---|---|---|---|
| BaseOS | 2 160 | 12,86 Go | 12,62 Go | 1,58 Go |
| AppStream | 8 708 | 25,70 Go | 24,37 Go | 9,64 Go |
| CRB | 2 653 | 35,55 Go | 34,99 Go | 13,54 Go |
| extras | 58 | 3,6 Mo | 3,6 Mo | moins de 0,01 Go |
| **Cible complète** | **13 579** | **74,11 Go** | **71,99 Go** | **24,77 Go** |

- **CRB est le plus lourd**, à cause de dotnet (19,04 Go) et de java (12,84 Go). La fermeture en service n'en tire aucun rpm, mais mock l'active ([analyse](resultats/j2-meta97-analyse.log)).
- **L'essentiel du poids vient des versions successives** : les noyaux et linux-firmware dans BaseOS, java, dotnet et mysql ailleurs.
- **Filtre « dernière construction par nom et arch »**, mesuré naïvement par la date de construction : 24,77 Go. **C'est un plancher, pas la taille d'une variante utilisable**.
  - Sur les 222 rpm de la fermeture, 220 y survivent. Les deux autres sont `nodejs` et `nodejs-libs` 16, le flux par défaut, que la construction modulaire 22 remplace.
  - Un vrai filtre devrait donc respecter les flux de modules. Ce n'est pas mesuré.
- Les hypothèses de la note précédente (31 ou 46 Go) ne comptaient ni CRB ni extras. La mesure les remplace.

- La taille à retenir est **74,11 Go**. Les 71,99 Go ne valent que si l'outil écarte i686, ce qui n'est pas établi.

**Conséquences (déduites)** :
- La cible complète ne tient pas dans `sc-stockage` (30 Go de disque, 16,85 Go libres au 01/12).
- Elle ne tient pas non plus sur le `/` de l'hôte : il a 49,42 Go libres, et la marge réelle y est plus faible encore, car il porte les disques minces des VM (au moins 85 Go virtuels pour les trois VM du cluster). Le dossier du pool n'est pas lisible sans sudo : la place déjà allouée n'est pas lue ([analyse](resultats/j2-meta97-analyse.log)).
- `/home` a 146,42 Go libres. Un disque de données posé sur `/home` et attaché à `sc-stockage` garderait le service sur `sc-stockage` et en systemd. C'est la lecture de la session : l'ADR 0001 ne nomme que Forgejo et Zot. Ce serait un changement de configuration de la VM, soumis à accord.

**Témoin hors fermeture, fixé avant le choix du périmètre** : `protobuf-compiler`, une dépendance de build courante pour un service Go. Il vient de CRB et n'est pas dans la fermeture de la 05. Sa fermeture complète sera calculée en J4. Le dépôt de quelques autres candidats est relevé pour comparaison : `git` vient d'AppStream, `jq` de BaseOS.

**A est reposée au propriétaire** : la mesure (74,11 Go) dépasse de loin le prix annoncé quand A a été choisie (« environ 15 à 30 Go, plus CRB et extras »). Ce prix et le report de la lecture des métadonnées venaient de la session et du conseiller, pas d'une mesure.

**Question reposée au propriétaire** (« Quel périmètre de A retient-on, maintenant que la cible pèse 74 Go ? »). Toutes les tailles sont sur la même base (toutes architectures) :

| Option | Contenu | Où | Témoin prédit | Prix |
|---|---|---|---|---|
| **1. Complet** (recommandée par la session) | 74,11 Go, 13 579 rpm | disque de données sur `/home`, attaché à `sc-stockage` | `git` et `protobuf-compiler` résolus et construits | voir ci-dessous |
| **2. CRB en métadonnées seules** | 38,56 Go (BaseOS, AppStream, extras) | dépasse aussi le disque de 30 Go : même disque de données | `git` résolu et construit ; `protobuf-compiler` résolu, puis échec au téléchargement | presque tout le prix de 1, pour un instantané incomplet |
| **3. Dernière version par flux** | non mesuré, au moins 24,77 Go | probablement le même disque de données | prédit résolu et construit, sans garantie | lecture des métadonnées de modules (requête externe) et outil qui respecte les flux |
| **4. Retour à B** | métadonnées et rpm tirés à la demande | `sc-stockage` | résolu, puis échec au téléchargement sauf rpm tirés d'avance | pas une archive (doc 00) |

Prix de l'option 1 :
- **Téléchargement** de 13 579 rpm (74 Go) depuis `dl.rockylinux.org`, signatures rpm vérifiées, en J3 et sous accord nommé. « Lance la lecture » ne couvrait que les métadonnées, environ 3 Mo.
- **Disque** : `/home` appartient à root (755). Un pool hors du dossier personnel demande sudo ; l'attacher à `sc-stockage` change la configuration de la VM.
- **Place** : `/home` a 146,31 Go libres et porte aussi `~/.cache/supply-chain-poc` (139 Go en taille apparente). Il resterait environ 72 Go.
- **Surcoût de l'outil** : 74 Go, c'est le contenu seul. La base de données, l'espace de synchronisation et la mémoire de `sc-stockage` (6 Gi) ne sont pas mesurés.
- **Rejeu de zéro** : il retéléchargerait les 74 Go, à moins que le disque reste hors du rejeu.

**Périmètre de A retenu** (2026-12-03T08:47:55Z) : **1, complet**, sur « 1 : complet », verbatim, réponse reçue à 2026-12-03T08:47:39Z à la question « Quel périmètre de A retient-on, maintenant que la cible pèse 74 Go ? ».
- Instantané local complet de vault 9.7 (BaseOS, AppStream, CRB, extras) : 74,11 Go de contenu, 13 579 rpm.
- Il ira sur un disque de données posé sur `/home` et attaché à `sc-stockage`. Ce choix ouvre trois accords à venir : sudo, la configuration de la VM et le téléchargement de J3.
- Le témoin `protobuf-compiler` (CRB) doit être résolu et construit sans réseau.
- Restent à trancher : l'outil, ce qu'on met au banc, la forme d'installation, le lieu de J4 et `pulp_go`.

## J2 : choix de l'outil, préparé à sec (note de 2026-12-03T08:49:07Z)

Deux candidats passent le critère de santé de l'ADR 0000 (§1, point 4 : aucun verdict « Risqué »). aptly est hors jeu pour un périmètre rpm : il se décrit comme « Debian repository management tool » et son README ne cite pas rpm (relevé de J1).

**Pulp 3 (pulpcore et pulp_rpm)** : « À surveiller », hors chemin critique à ce jour. Ce que dit le doc 00, sans mesure ici :
- versions de dépôt immuables, déduplication ;
- pulp_deb pour plus tard ; c'est aussi le seul outil où `pulp_go` a sa place.

Ce qui n'est **ni lu ni mesuré** :
- la forme d'installation et les services qu'elle demande. La session pense que Pulp exige PostgreSQL, sans l'avoir vérifié ;
- le poids sur `sc-stockage` (2 vCPU, 6 Gi) ;
- ce que devient la signature du repomd de Rocky : Pulp publie ses propres métadonnées ;
- `~/pulp_go`, lu en local, ne donne qu'un environnement de CI, pas une forme de production.

**`dnf reposync`** (greffon de dnf-plugins-core, « À surveiller, chemin critique », déjà exécuté par la 05) :
- lu dans le rpm en cache ([`j2-outils.sh`](j2-outils.sh), [journal](resultats/j2-outils.log)) : `--download-metadata` (copie confiée à libdnf), `--gpgcheck`, `--delete`, `--newest-only` (qui tient compte des flux de modules) ;
- vault 9.7 étant figé, une copie complète datée est un instantané ;
- **non lu** : si le repomd signé par Rocky et son `.asc` sont gardés tels quels ;
- pas de versions ni de déduplication entre instantanés : pour une distribution continue comme CentOS Stream, chaque instantané serait une copie de plus ;
- il faut un serveur pour servir la copie (aucun n'est choisi) ; un banc sur l'hôte peut s'en passer.

**Question au propriétaire** (« Quel outil pour l'instantané rpm ? »), posée sans recommandation : le conseiller était indisponible (limite de débit) :
- **Banc des deux sur extras, puis complet avec le retenu** : extras compte 58 rpm (3,6 Mo). Les deux outils y sont comparés sur la signature de Rocky, l'immuabilité, la place et la charge ; les 74 Go ne sont tirés qu'une fois, par l'outil retenu. Prix : deux installations, chacune sous accord.
- **Pulp seul** : suit le doc 00 et l'énoncé de l'ADR 0002. Prix : un service lourd à installer avant toute mesure.
- **reposync seul** : aucun nouveau composant de synchronisation. Prix : l'ADR 0002 n'aurait pas d'outil de snapshots au sens du doc 00.

**Outil retenu pour la suite** (2026-12-03T08:50:45Z) : **banc des deux sur extras, puis complet avec le retenu**, sur « Banc des deux », verbatim, réponse reçue à 2026-12-03T08:50:31Z à la question « Quel outil pour l'instantané rpm ? ».
- Pulp 3 (pulpcore et pulp_rpm) et `dnf reposync` synchroniseront chacun vault 9.7 extras (58 rpm, 3,6 Mo).
- Ils seront comparés sur quatre points : la signature de Rocky, l'immuabilité, la place et la charge.
- Les 74 Go ne seront tirés qu'une fois, par l'outil retenu.
- Chaque installation passe par un accord.
- Restent à trancher : la forme d'installation de chacun, le lieu du banc, le lieu de J4 et `pulp_go`.

## J2 : formes d'installation, préparées à sec (note de 2026-12-03T08:51:40Z, réécrite à 2026-12-03T08:55:00Z après relecture du conseiller)

**reposync, sans rien installer : à prouver.** Constats ([`j2-outils.log`](resultats/j2-outils.log)) :
- la racine `b-all` du banc `m1b-boot-langue` de la 05 est en Rocky 9.7, avec dnf 4.14.0 et python3-dnf-plugins-core 4.3.0-24.el9_7 ;
- son `reposync.py` a le même sha256 que celui lu dans le rpm (`c0aa7f77…`) ;
- `dnf-3 reposync --help` y répond, sans réseau.

Il y manque toutefois `ca-bundle.crt` et `resolv.conf` : il faudra les monter depuis l'hôte. Une synchronisation réelle n'y a jamais tourné.

**Pulp : rien n'est lu sur ses formes d'installation.** [`j2-pulp-forme.sh`](j2-pulp-forme.sh) les lira par `api.github.com` seulement, avec l'identifiant GitHub enregistré du propriétaire (comme J1), sous accord nommé. Ce qu'il lira :
- pulpcore et pulp_rpm : dernière release, toutes les dépendances déclarées ;
- pulp-oci-images : images publiées, services embarqués. Les mots-clés de signature ne seront qu'un indice ;
- pulp-operator : dernière release seulement.

Chaque appel relève son code HTTP : 404 est noté comme une absence, tout autre échec arrête le script. Le banc hors ligne avec un `gh` factice est tenu ([journal](resultats/j2-pulp-forme-banc.log)). Le lieu du banc de Pulp (podman sans root sur l'hôte, ou `sc-stockage`) sera demandé après cette lecture.

**Limites du banc sur extras** (le choix « Banc des deux » tient) :
- 3,6 Mo ne disent rien de la place ni de la charge à 74 Go : deux des quatre points de comparaison ne seront pas départagés ;
- extras n'a ni CRB ni métadonnées de modules (`modules` présent dans AppStream et CRB seulement).

D'où un **passage « métadonnées seules » sur AppStream et CRB**, pour les deux outils, inscrit aux [prédictions de J3](resultats/j3-predictions.md) et soumis à son propre accord. Sans lui, un échec pendant la synchronisation complète coûterait un second téléchargement de 74 Go.

## J2 : formes d'installation de Pulp, lues (note de 2026-12-03T08:57:10Z, reprise à 2026-12-03T09:00:11Z après relecture du conseiller)

Lecture faite sur « Lance la lecture Pulp », verbatim, réponse reçue à 2026-12-03T08:56:25Z, de 08:56:33Z à 08:56:38Z, par `api.github.com` seulement ([journal](resultats/j2-pulp-forme-lecture.log)).

- **Versions** : pulpcore 3.125.1 du 26/11/2026, pulp_rpm 3.39.5 du 28/10/2026, pulp-operator 2.0.0 du 17/03/2026.
- **Dépendances de pulpcore** : 40 dépendances Python déclarées, dont `psycopg[binary]` (client PostgreSQL), `redis` et `pysequoia`. Python 3.11 au moins.
- **Dépendances de pulp_rpm** : 10 dépendances, dont `createrepo_c`, `solv` et `rpm-rs`, que la session lit comme des liaisons à des bibliothèques natives. Au total, 49 dépendances directes distinctes ; les dépendances transitives ne sont pas comptées.
- **pulp-oci-images** (README lu en local, non recopié) :
  - pas de release publiée (HTTP 404) ;
  - une image multi-processus `pulp`, qui fait tout tourner dans un seul conteneur, et des images mono-processus `pulp-minimal` et `pulp-web`, à assembler par compose ;
  - Pulp, ce sont trois services propres (`pulp-api`, `pulp-content`, `pulp-worker`) et trois services tiers. Le README nomme comme « backends » PostgreSQL et redis, ce dernier comme serveur de cache ; il ne dit pas si redis est obligatoire. nginx sert de frontal ;
  - ni le registre ni l'étiquette de l'image ne figurent dans les lignes lues ;
  - aucun des trois workflows ne cite cosign, sigstore ni attest. C'est un indice, pas la preuve que les images ne sont pas signées ;
  - lecture locale de `release.yml` en cache : il tourne chaque nuit (cron `0 1 * * *`), pousse `pulp`, `pulp-minimal` et `pulp-web` sur `ghcr.io/pulp/…`, puis passe des identifiants quay à une action non lue. Les étiquettes bougent donc chaque nuit : seul un digest épingle l'image ;
  - les versions de pulpcore et de pulp_rpm dans l'image ne sont pas connues : 3.125.1 est la release GitHub, pas forcément ce que l'image contient.

**Formes possibles pour le banc sur extras** :
- **Image multi-processus `pulp` sous podman sans root, sur l'hôte**, bornée à 2 CPU et 6 Gi comme `sc-stockage`. Rien n'est installé au niveau du système, et c'est réversible. Prix : une lecture du registre (digest, taille, signature) puis un téléchargement, chacun sous accord. Une signature n'est pas établie.
- **Paquets Python dans un venv, avec PostgreSQL, redis et nginx en systemd sur `sc-stockage`** : c'est la forme de l'ADR 0001 pour le stockage (lecture de la session). Prix : des installations système dans la VM avant le choix de l'outil, et 49 dépendances directes plus leurs dépendances transitives, épinglées par empreinte. Les roues disponibles pour le Python de Debian 13 ne sont pas lues.
- **pulp-minimal avec compose** : compose n'a jamais été mesuré dans le PoC.
- **pulp-operator** : il placerait le stockage dans des pods, ce que la session lit comme contraire à l'ADR 0001.

**Vérifications locales** :
- podman 5.7.0 est installé sur l'hôte, et le cgroup de l'utilisateur délègue `cpu` et `memory` : une limite à 2 CPU et 6 Gi tiendrait sans root.
- La règle « pas d'image d'outils construite avec le réseau » (10/11/2026) vise les tâches privilégiées du cluster, pas un conteneur de banc sur l'hôte.
- **Le doc 04 ne donne aucun verdict pour PostgreSQL, redis, nginx ni pulp-oci-images.** Les verdicts « À surveiller » de Pulp ne couvrent que pulpcore, pulp_rpm et pulp_deb. La licence du redis embarqué n'est pas lue (ADR 0000, §1, point 3). La session ajoutait que ces manques valaient pour les deux formes, « puisque les services sont les mêmes » : c'était une supposition, corrigée dans la note du relevé complémentaire.

**La question de la forme est donc reportée** après un relevé de santé complémentaire. L'étape `sante` de [`j2-pulp-forme.sh`](j2-pulp-forme.sh) le fera, sous accord nommé, par `api.github.com` et `api.securityscorecards.dev` :
- dépôts relevés : pulp-oci-images, redis, valkey (en comparaison), nginx, et postgres, qui n'est qu'un miroir ;
- pour chacun, avec son code HTTP : archivage, licence, releases, commits et auteurs sur 90 jours, SECURITY.md et Scorecard ;
- puis les fichiers de construction de pulp-oci-images, pour savoir quels redis, PostgreSQL et nginx l'image embarque.

Le banc hors ligne de cette étape est tenu, avec des doublures de `gh` et de `curl` ([journal](resultats/j2-pulp-sante-banc.log)).

## J2 : relevé de santé complémentaire (note de 2026-12-03T09:03:58Z, reprise à 2026-12-03T09:07:33Z après relecture du conseiller)

Relevé fait sur « Lance le relevé », verbatim, réponse reçue à 2026-12-03T09:02:37Z, de 09:02:44Z à 09:03:09Z, par `api.github.com` et `api.securityscorecards.dev` ([journal](resultats/j2-pulp-sante.log), [relecture hors ligne](resultats/j2-pulp-sante-analyse.log)). Fenêtres : commits depuis le 04/09/2026, releases depuis le 03/12/2025.

| Dépôt | Licence | Dernière release | Releases en un an | Auteurs humains (100 derniers commits sur 90 jours) | SECURITY.md | Scorecard |
|---|---|---|---|---|---|---|
| pulp/pulp-oci-images | **aucune** (pas de fichier de licence sur 256) | **aucune** (HTTP 404) | 0 | 4, dont 7 commits sur 11 par un seul | HTTP 404 aux deux emplacements | HTTP 404 |
| redis/redis | NOASSERTION (non lue) | 8.12.0 du 22/11/2026 | 58 | 42 | HTTP 200 | 6,5 |
| valkey-io/valkey | BSD-3-Clause | 9.2.1 du 26/11/2026 | 39 | 48 | HTTP 200 | 6,1 |
| nginx/nginx | BSD-2-Clause | release-1.31.10 du 23/11/2026 | 28 | 24 | HTTP 200 | 7,9 |
| postgres/postgres (miroir) | NOASSERTION (non lue) | sans portée (miroir) | sans portée | 17 | HTTP 200 dans `.github/` | 6,1 |

**Ce que l'image embarque** (fichiers de construction, lus hors ligne) :
- par défaut (arguments `ARG`, sans surcharge dans `release.yml`), `pulp` part de `pulp/pulp-ci-centos10:latest`, qui part de `pulp/base`, qui part de `quay.io/centos/centos:stream10` : une distribution continue ;
- PostgreSQL 16 vient du dépôt PGDG, installé par l'URL de son paquet `-latest` ; nginx et **valkey** sont installés par dnf. L'image n'utilise pas redis : valkey le remplace, avec des liens de compatibilité ;
- les étiquettes `latest` et l'image `docker.io/nginx:latest` (pour `pulp-web`) ne sont pas épinglées.

**Critères du doc 04 (§1) non lus par ce relevé**, pour les cinq dépôts :
- deux employeurs au moins parmi les contributeurs ;
- avis publiés ;
- releases signées avec provenance ;
- délai de correction des CVE ;
- CLA.

Aucun verdict « Sain » ne peut donc être proposé sur ces seules mesures. Pour PostgreSQL s'ajoutent deux trous : la licence n'est pas lue, et les releases d'un miroir n'ont pas de portée. Les verdicts de valkey, nginx et PostgreSQL viendront après la question de l'image, sur une grille complète.

**pulp-oci-images, deux lectures** ([relecture hors ligne](resultats/j2-pulp-sante-analyse.log)) :
- **à la lettre, « Risqué »** : aucune release ni étiquette GitHub, jamais. S'y ajoutent l'absence de SECURITY.md et de Scorecard, et un auteur qui fait 7 des 11 commits sur 90 jours ;
- **pondéré** : `release.yml` publie les images chaque nuit (le registre n'est pas lu), et ses trois auteurs du trimestre figurent tous parmi ceux de pulpcore relevés en J1. L'organisation Pulp le soutient, ce qui irait vers « À surveiller » ;
- **motif distinct, lecture de la session** : le dépôt ne déclare aucune licence (aucun fichier sur 256, aucune ligne du README). Ce n'est pas un critère du doc 04. Appliquer à un dépôt d'empaquetage la licence exigée par l'ADR 0000 (§1, point 3) est une lecture de la session.

**Services, s'il faut les installer soi-même** :
- seul PostgreSQL est établi comme nécessaire, par la dépendance `psycopg` ; le besoin de valkey et de nginx pour un banc en venv n'est pas lu ;
- Debian 13 (instantané `20261105T000000Z` de la 06) fournit `postgresql-17` 17.11, `valkey-server` 8.1.1, `redis-server` 8.0.2, `nginx` 1.26.3 et `python3` 3.13.5 (pulpcore demande au moins 3.11).

**Question au propriétaire** (« Quel verdict inscrit-on au doc 04 pour pulp-oci-images ? ») :
- **« Risqué »** (recommandé par la session) : l'image est écartée. Le banc de Pulp passe par un venv et des services installés par la session (au moins PostgreSQL), sur l'hôte ou sur `sc-stockage`. La forme rejoint celle de l'ADR 0001 pour le stockage. Prix : plus d'installations, et davantage de mise au point.
- **« À surveiller »** : l'image est admise pour le banc seulement, par digest, sans signature établie, avec le défaut de licence consigné. Suivraient une lecture du registre et les verdicts de ce qu'elle embarque (CentOS Stream 10, PGDG).

Les verdicts de valkey, nginx et PostgreSQL suivront, un par un. La question de la forme suivra aussi, et elle proposera de nouveau « reposync seul » : « Banc des deux » a été choisi avant que ce prix ne soit connu.

**Verdict de pulp-oci-images inscrit** (2026-12-03T09:12:50Z) : « Risqué », verbatim, réponse reçue à 2026-12-03T09:12:24Z à la question « Quel verdict inscrit-on au doc 04 pour pulp-oci-images ? ».
- Il est porté au doc 04 (§3, avec la lecture pondérée et le motif de licence) et ajouté à `projects.tsv`.
- L'image est écartée : si Pulp reste au banc, il passera par un venv et des services installés par la session.
- **Ordre changé** (après relecture du conseiller) : la forme est demandée avant les verdicts de valkey, nginx et PostgreSQL. Ces verdicts n'ont d'objet que si Pulp reste au banc.

## J2 : premier passage réel de reposync, hors ligne (note de 2026-12-03T09:16:51Z)

[`j2-reposync-banc.sh`](j2-reposync-banc.sh), sans accord : aucune requête réseau, rien d'installé ([journal](resultats/j2-reposync-banc.log)).
- **Conditions** : `dnf reposync --download-metadata --gpgcheck` dans la racine `b-all` de la 05, sous `unshare -n`. La source est le dépôt local du troisième banc de M1b (les 222 rpm de la fermeture, repodata de createrepo_c), montée en lecture seule. Rien n'est écrit dans l'arbre de la 05 (sortie et tmpfs dans l'espace de noms).
- **Résultat** : code 0 en 14 s. Le `repomd.xml` de la copie est **identique** à celui de la source. Les **222 rpm sont identiques**, et les trois fichiers de métadonnées sont copiés sous leur nom.
- **Non prouvé** : la conservation du `repomd.xml.asc`, absent de cette source ; le refus d'un rpm altéré par `--gpgcheck` (aucun témoin) ; le passage des métadonnées de modules. Tous trois relèvent du banc sur extras et du passage « métadonnées seules ».

**Question au propriétaire** (« Comment poursuit-on le banc des outils ? ») :
- **reposync d'abord, Pulp décidé sur son résultat** (recommandé par la session). Pulp reviendrait au banc si l'une de ces conditions, écrites avant le banc sur extras, se réalise :
  1. le `repomd.xml` et le `repomd.xml.asc` de Rocky ne sont pas copiés à l'identique ;
  2. un rpm altéré n'est pas écarté par `--gpgcheck` ;
  3. les métadonnées de modules d'AppStream ou de CRB ne passent pas dans le passage « métadonnées seules » ;
  4. la copie ne peut pas être figée par un manifeste sha256 de tous ses fichiers, vérifié avant J4.

  Prix : une question de plus plus tard, et Pulp ne serait jamais mesuré si reposync tient.
- **reposync seul** : prix, l'ADR 0002 est écrit sans mesure de Pulp, et `pulp_go` n'a pas de place.
- **Pulp gardé au banc dès maintenant** : prix, sous accord à chaque étape :
  - une lecture externe de ce qu'il faut pour l'installer hors conteneur, et des cinq critères du doc 04 non lus ;
  - un verdict par service établi comme nécessaire (PostgreSQL à ce jour) ;
  - des installations système.

**Suite retenue** (2026-12-03T09:22:20Z) : **reposync d'abord**, Pulp décidé sur son résultat, sur « reposync d'abord », verbatim, réponse reçue à 2026-12-03T09:17:54Z à la question « Comment poursuit-on le banc des outils ? ». Les quatre conditions de retour de Pulp sont celles écrites dans la note précédente, avant tout banc sur extras.

## J3 : conditions de retour de Pulp, témoins hors ligne (note de 2026-12-03T09:22:20Z)

**Conditions 2 et 4, tenues hors ligne** ([`j3-temoins.sh`](j3-temoins.sh), [journal](resultats/j3-temoins.log)) :
- **2a, rpm non signé** : le rpm de sample-app construit par la 05 (`864d55f4…`), ajouté à trois rpm de Rocky dans un dépôt témoin, est retiré par `reposync --gpgcheck` (« is not signed »), avec un code de sortie 1.
- **2b, rpm de Rocky altéré d'un octet** : il est retiré aussi (« Problem opening package »), avec un code 1, alors que le repodata du dépôt témoin avait été recalculé sur le fichier altéré.
- **4, manifeste sha256** : il couvre les 226 fichiers de la copie hors ligne et la valide ; une copie dont un rpm est altéré d'un octet est détectée.

**Conditions 1 et 3, préparées** ([`j3-reposync-reseau.sh`](j3-reposync-reseau.sh)) :
- reposync tourne dans `b-all` à travers une surcouche : `resolv.conf` est posé dans la couche haute, et rien n'est écrit dans `b-all`.
- Les certificats passent par l'option `sslcacert`. gpgme (`repo_gpgcheck`) demande un `/proc` neuf, donc un espace de noms de processus propre.
- Banc hors ligne tenu ([journal](resultats/j3-reposync-banc.log)) :
  - passe complète par `file://` : 222 rpm ;
  - passe « métadonnées seules » (`excludepkgs='*'`) : aucun rpm, métadonnées à leur checksum ;
  - `repo_gpgcheck=1` refuse un repomd sans `.asc` ;
  - sans réseau, la synchronisation https échoue (« Could not resolve host »).
- Volume annoncé par les repomd de vault 9.7 : extras complet, 3,6 Mo de rpm et 0,1 Mo de métadonnées ; métadonnées d'AppStream, 38,4 Mo ; de CRB, 9,4 Mo.

**Incident : deux passages du banc ont joint `dl.rockylinux.org` sans accord** (note reprise à 2026-12-03T09:26:32Z après relecture du conseiller ; [relevé](resultats/j3-incident.log)).
- **Cause** : dans les passages lancés à 09:20:39Z et 09:21:20Z, l'option « sans réseau » était écrite `$( … && echo -n )`. `echo` prend `-n` pour une option : rien n'était imprimé, donc l'espace de noms gardait le réseau de l'hôte. Le témoin « réseau coupé » a joint vault 9.7 extras, en plusieurs requêtes à chaque passage.
- **Premier passage** : il a tiré `repomd.xml` et son `.asc` (la vérification de signature a été atteinte), puis a échoué faute de moteur gpgme.
- **Second passage** : il a laissé dans la copie 8 fichiers, 72 614 octets (repomd, `.asc`, primary, filelists, other et leurs trois bases sqlite). Le cache de dnf en garde 21 364 octets de plus (repomd, `.asc`, primary, filelists). Le transfert va donc de 72 614 à 93 978 octets, selon que les fichiers communs ont été tirés une ou deux fois. Aucun rpm.
- **Ce que ce passage a montré malgré lui** : le chemin réseau va jusqu'au bout, et la copie contient un `repomd.xml.asc`. Ce n'est pas une mesure : le passage autorisé doit le confirmer ([prédictions](resultats/j3-predictions.md), écrites avant).
- **Ce qui en est fait** : rien n'est utilisé comme mesure, et les dossiers sont gardés comme trace (`~/.cache/supply-chain-poc/14/j3/reseau-banc-20261203T092039Z` et `…T092120Z`). Les journaux de ces deux passages ont été écrasés par le suivant ; le relevé les remplace.
- **Correction** :
  - l'option passe par un tableau, journalisé ;
  - un garde-fou indépendant de l'option arrête tout avant dnf si l'espace de noms voit une autre interface que `lo` ;
  - `extras` et `metadonnees` rendent un verdict OK ou KO par condition, et sortent avec un code non nul au moindre KO ;
  - l'empreinte de la clé de Rocky de `b-all` est comparée à celle vérifiée par la 05.

  Le banc repris est tenu ([journal](resultats/j3-reposync-banc.log)).
- Les autres scripts de la 14 écrivent `-n` en clair ; ils ne sont pas touchés.

**Question au propriétaire** (« J'autorise le banc réseau de reposync, extras et métadonnées ? ») :
- **Hôte** : `dl.rockylinux.org` seulement, dit par la configuration du dépôt. L'espace de noms a tout le réseau de l'hôte, et rien d'autre ne restreint dnf.
- **Contenu** : extras complet (58 rpm, 3,6 Mo, plus 0,1 Mo de métadonnées) et les métadonnées d'AppStream (38,4 Mo) et de CRB (9,4 Mo), soit environ 51,5 Mo.
- **Transfert** : jusqu'à environ 76 Mo, si primary et filelists sont tirés deux fois comme le cache le suggère. Aucun plafond n'est imposé.
- **Destination** : `~/.cache/supply-chain-poc/14/j3/`.

## J3 : banc réseau de reposync (note de 2026-12-03T09:31:09Z, reprise à 2026-12-03T09:36:02Z après relecture du conseiller)

Banc lancé sur « Lance le banc réseau », verbatim, réponse reçue à 2026-12-03T09:30:20Z ([extras](resultats/j3-reposync-extras.log), de 09:30:28Z à 09:30:32Z ; [métadonnées](resultats/j3-reposync-metadonnees.log), de 09:30:36Z à 09:30:48Z). Seul hôte visé par la configuration : `dl.rockylinux.org`. L'espace de noms avait le réseau de l'hôte (18 interfaces). La clé de Rocky de `b-all` a l'empreinte vérifiée par la 05.

| Prédiction | Résultat |
|---|---|
| P1, extras, condition 1 | **tenue** : repomd égal au relevé du 17/11, `.asc` valide (VALIDSIG 21CB256A…) et identique à celui lu à 08:35 ; `.asc` copié avec `repo_gpgcheck=1` |
| P2, extras, comptes | **tenue** : 58 rpm, chacun au sha256 du primary ; 6 types de métadonnées sur 6 à leur checksum ; manifeste de 66 fichiers (`9a715e5b…`) |
| P3, AppStream et CRB, condition 1 | **tenue**, pour les deux dépôts |
| P4, AppStream et CRB, condition 3 | **tenue** : 10 types sur 10 à leur checksum, `modules` compris ; aucun rpm |
| P5, transfert | **tenue, bornée** : entre 51 380 410 octets (les copies seules) et 78 217 058 (les copies plus les métadonnées téléchargées dans le cache de dnf) ; les `.solv` du cache sont calculés sur place ([bornes](resultats/j3-transfert.log)) |

**Aucune des quatre conditions de retour de Pulp, écrites avant le banc, ne s'est réalisée** : conditions 2 et 4 hors ligne ([témoins](resultats/j3-temoins.log)), conditions 1 et 3 ici.

**Résolution hors ligne contre les métadonnées copiées** (prédiction de J4, pas une cinquième condition ; [`j3-resolution.sh`](j3-resolution.sh), [journal](resultats/j3-resolution.log)) :
- **Conditions** : le dnf de `b-all`, sans réseau, contre les quatre dépôts de vault 9.7 par `file://`. BaseOS vient du cache de la 05 (repomd `fa6d5054…`) ; AppStream, CRB et extras viennent du banc réseau. `repo_gpgcheck=1` : les quatre repomd sont vérifiés par dnf.
- **Témoin `protobuf-compiler`** : résolu, 19 paquets dans une racine vide (17 de BaseOS, 1 d'AppStream, 1 de CRB). Deux sont hors de la fermeture de la 05 : `protobuf-compiler` (CRB) et `protobuf` (AppStream).
- **Modules** : `nodejs` se résout en 1:16.20.2-8.el9_4, la version de la fermeture. dnf applique donc le fichier `modules` copié ; sans lui, la construction modulaire 22 serait la plus haute.
- **Constat en chemin** : `--assumeno` refuse aussi l'import de la clé de Rocky, et dnf le rapporte comme « Bad GPG signature ». Le script fait donc d'abord un `makecache -y`.

**Ce que reposync n'a pas encore montré** :
- BaseOS n'est jamais passé par reposync (il vient du cache de la 05) ;
- rien n'est mesuré à 74 Go : ni la durée, ni la charge, ni la reprise après une interruption ;
- il n'y a ni versions ni déduplication entre instantanés.

**Plan de sortie de dnf-plugins-core** (le doc 04 l'exige pour un outil « À surveiller » du chemin critique ; il y est encore « non mesuré ») : un miroir par curl et gpgv sur le modèle de `prefetch-racine-rpm` (05) et de `lire_depot` ([`j2-meta97.sh`](j2-meta97.sh)). Il vérifierait le repomd signé, puis chaque fichier à son checksum, étendu à tous les rpm du primary. Ce plan n'est pas mesuré.

**Question au propriétaire** (« Pulp reste-t-il hors du banc ? ») :
- **Pulp reste hors du banc** (recommandé par la session) : l'ADR 0002 est écrit sans mesure de Pulp, et `pulp_go` n'a pas de place dans la 14 (lecture de la session de l'exigence du 30/10/2026). Les limites ci-dessus restent ouvertes, pour J3 et J4.
- **Pulp mesuré quand même** : prix connu, sous accord à chaque étape. Une lecture externe de son installation hors conteneur et des cinq critères du doc 04 non lus ; un verdict pour PostgreSQL ; des installations système.

Les questions suivantes porteront sur le lieu de la synchronisation complète et sur qui sert la copie.

**Pulp mesuré quand même** (2026-12-03T09:38:23Z) : « Mesurer Pulp quand même », verbatim, réponse reçue à 2026-12-03T09:37:56Z à la question « Pulp reste-t-il hors du banc ? ».
- Pulp revient au banc sur extras, avec un accord à chaque étape. L'image pulp-oci-images est écartée (« Risqué ») ; la forme d'installation reste à choisir.
- Étapes annoncées avec ce choix :
  - une lecture externe de son installation hors conteneur et des critères du doc 04 non lus ;
  - un verdict pour PostgreSQL ;
  - des installations système.
- reposync garde ses résultats de J3. Pulp sera comparé à lui sur les mêmes conditions 1 à 4 et sur le témoin.

**Lecture préparée** (2026-12-03T09:39:33Z, reprise à 2026-12-03T09:44:37Z après relecture du conseiller ; [`j3-pulp-lecture.sh`](j3-pulp-lecture.sh)), soumise à accord nommé. Trois hôtes, HTTPS seul ; une redirection n'est suivie qu'une fois, et seulement vers le même hôte.
- **`api.github.com`** (`gh`, avec l'identifiant GitHub enregistré du propriétaire) :
  - la documentation de pulpcore à 3.125.1 et de pulp_rpm à 3.39.5, sous `docs/` seulement, au plus 15 fichiers par dépôt (le nombre écarté est noté) ;
  - le module de réglages par défaut de pulpcore (cache, redis, base de données) ;
  - pour pulp_rpm, les pages de synchronisation, de miroir et de signature : elles disent si Pulp peut garder le repomd de Rocky et sa signature (condition 1).
- **`pypi.org`** :
  - pour pulpcore 3.125.1, pulp-rpm 3.39.5 et douze dépendances à code natif choisies à la main, la plus haute version admise par la plage déclarée, puis la plus haute qui a une roue utilisable pour CPython 3.13 sur Linux x86_64. Les étiquettes sont lues champ par champ ;
  - c'est un **indice** : les dépendances transitives ne sont pas suivies. Le comparateur de versions est minimal, car `packaging` n'est pas installé sur l'hôte ;
  - en dernier, l'attestation de provenance PyPI de leurs roues. Son code est noté, sans jamais arrêter le script.
- **`www.postgresql.org`** :
  - licence, liste des versions (`versions.json`, si servie), sécurité, politique de versions, contributeurs ;
  - on juge le projet amont, comme le doc 04 pour curl. Le paquet qui tournerait serait `postgresql-17` 17.11 de Debian 13 ; le suivi de sécurité de Debian n'est pas lu ;
  - le délai de correction des CVE et les employeurs ne sont pas mesurés par des comptes : ces cases resteront « non mesuré » si la lecture ne les donne pas.
- **Volume** : environ 55 requêtes. Au plus 20 Mo par fichier pour curl ; aucun plafond pour `gh`. Destination : `~/.cache/supply-chain-poc/14/`.

Chaque appel relève son code HTTP : 404 est noté, et tout autre échec arrête le script, sauf pour la provenance. Le banc à doublures est tenu, joué dans un espace de noms sans réseau vérifié ([journal](resultats/j3-pulp-lecture-banc.log)).

## J3 : installation de Pulp, lue (note de 2026-12-03T09:46:56Z, reprise à 2026-12-03T09:51:00Z après relecture du conseiller)

Lecture faite sur « Lance la lecture », verbatim, réponse reçue à 2026-12-03T09:45:23Z (postérieure à la réponse identique de 08:35:30Z), de 09:45:31Z à 09:45:45Z, par `api.github.com`, `pypi.org` et `www.postgresql.org` ([journal](resultats/j3-pulp-lecture-lecture.log)).

**Services** (documentation de pulpcore 3.125.1 et réglages par défaut) :
- **PostgreSQL est requis** : la documentation des réglages le dit seule base supportée, et le moteur par défaut est `django.db.backends.postgresql`.
- **redis est facultatif** : `CACHE_ENABLED = False` par défaut, et `WORKER_TYPE = "pulpcore"` coordonne les tâches par des verrous de PostgreSQL. redis n'est exigé que si le cache est activé.
- **nginx n'est pas établi comme nécessaire** : la documentation lue parle d'un mandataire inverse sans l'exiger.
- Pulp lui-même, ce sont trois processus : l'API, le serveur de contenu et le worker.

**Condition 1 pour Pulp** (documentation de pulp_rpm 3.39.5, paragraphe lu en entier dans la copie en cache) : la politique `mirror_complete` crée une publication qui doit être une copie exacte, « bit à bit », du dépôt synchronisé, et garde intactes les sommes de contrôle des métadonnées. **Elle n'est pas possible pour tous les dépôts** : certains emploient des fonctions incompatibles avec une copie exacte. Le texte ne parle pas du `.asc`. Il faudra donc mesurer au banc si le repomd de Rocky et sa signature sont servis tels quels. pulp_rpm sait aussi signer des métadonnées republiées, par un service de signature.

**Roues Python** (indice, versions les plus hautes admises par les plages déclarées) : pulpcore 3.125.1, pulp-rpm 3.39.5 et les douze dépendances à code natif relevées ont toutes une roue utilisable pour CPython 3.13 sur Linux x86_64 (cp313, abi3 ou pure Python). Aucune compilation ne serait donc nécessaire pour celles-là ; les dépendances transitives ne sont pas suivies. Pour pulp-rpm, les deux champs de licence lus sur PyPI sont vides (classifieurs non lus) ; son dépôt déclare GPL-2.0 (relevé de J1).

**Provenance** : l'API d'intégrité de PyPI sert une attestation de provenance (un lot) pour la roue de pulpcore 3.125.1 et pour celle de pulp-rpm 3.39.5. Elle n'est pas vérifiée ici.

**PostgreSQL, grille du doc 04 (§1)** : projet amont, comme pour curl ; les employeurs viennent de la page des contributeurs, relue hors ligne sans nom ni adresse ([employeurs](resultats/j3-pg-employeurs.log)).

| Critère | Mesure |
|---|---|
| Release ≤ 6 mois | oui : 15.20, 16.16, 17.12 et 18.7 du 12/11/2026, 19.0 du 19/11/2026 (`versions.json`, 5 branches maintenues) |
| Commits sur 90 jours | oui, mesuré sur le miroir GitHub : 17 auteurs humains dans les 100 derniers commits |
| ≥ 3 contributeurs, ≥ 2 employeurs | oui, par approximation : la Core Team (instance de gouvernance, prise ici pour les contributeurs actifs) compte 7 membres et 6 employeurs distincts (premiers mots, script) |
| Processus de sécurité | oui : page de sécurité (118 CVE citées, dont 96 de 2026), `SECURITY.md` dans `.github/` du miroir |
| Releases signées avec provenance | **non lu** |
| Délai de correction des CVE | **non mesuré** |
| CLA | **non lu** |
| Scorecard ≥ 6 | oui, sur le miroir : 6,1 |
| Licence | PostgreSQL License (page de licence lue) |

**Fait à joindre au verdict** ([relevé](resultats/j3-pg-employeurs.log)) : la page de sécurité compte 96 lignes de CVE de 2026, dont **47 corrigées en 17.12, publiée le 12/11/2026**. Si une forme d'installation prenait PostgreSQL 17 dans l'instantané Debian du 05/11 (`postgresql-17` 17.11), elle tournerait avant ces corrections. Le suivi de sécurité de Debian n'est pas lu. La forme est la question suivante ; l'hôte est en Ubuntu, pas en Debian.

**Verdict recommandé par la session : « À surveiller »** (lecture de la session : le doc 04 ne dit rien des critères non lus).
- Trois critères ne sont pas lus : signatures, délai de correction, CLA. Deux autres, commits et Scorecard, reposent sur un miroir.
- La ligne de curl au doc 04 (« À surveiller », chemin critique) donne ses critères manquants. Ici, ce sont des critères non lus, pas manquants.
- Prix : une lecture externe de plus (signature des sources amont, CLA, suivi de Debian) pourrait appuyer « Sain » plus tard.
- Criticité : hors chemin critique (lecture de la session : Pulp n'est pas retenu à ce jour).
- **« Sain » comme « À surveiller » laissent le banc continuer** ; seul « Risqué » l'arrêterait.

**Verdict de PostgreSQL inscrit** (2026-12-03T09:56:40Z) : « À surveiller », verbatim, réponse reçue à 2026-12-03T09:56:16Z à la question « Quel verdict inscrit-on au doc 04 pour PostgreSQL ? ». Il est porté au doc 04 (§4, projets hors GitHub, avec les critères non lus et le fait des 47 CVE) et ajouté à `projects.tsv` sans dépôt GitHub (« - », comme Forgejo : GitHub n'en a qu'un miroir).

## J3 : lieu du banc de Pulp, lectures locales (note de 2026-12-03T10:02:06Z)

Lectures sans accord ni réseau ([`j3-forme-lectures.sh`](j3-forme-lectures.sh), [journal](resultats/j3-forme-lectures.log)), faites sur relecture du conseiller **avant** l'écriture des options.

- **Aucune installation sans image n'est documentée** par pulpcore 3.125.1 : sous `docs/`, seuls deux tutoriels de développement (`quickstart`) citent l'installation. Toute forme de banc sera **assemblée par la session**.
  - Points d'entrée disponibles : `pulpcore-manager`, `pulpcore-api`, `pulpcore-content`, `pulpcore-worker`.
  - À créer : `SECRET_KEY` (seul réglage requis), une clé de chiffrement de la base (`DB_ENCRYPTION_KEY`) et un mot de passe d'administration. Les règles du propriétaire sur les secrets s'y appliquent.
  - Aucune version minimale de PostgreSQL n'est citée dans ce qui a été lu.
- **PostgreSQL sur l'hôte** (simulation `apt-get -s` sur les listes locales, mises à jour le 03/12 à 00:34) : 11 paquets, dont `postgresql-18` **18.6** d'Ubuntu 26.04. L'amont a publié 18.7 le 12/11 avec les correctifs de sécurité de ce jour-là, et Ubuntu ne la livre pas encore. Aucune voie sans sudo n'est prouvée.
- **sc-stockage** (dépôt seulement) : paquets installés par apt depuis les dépôts Debian signés, sortie NAT vers `deb.debian.org`. Restent **non lus** : la version de PostgreSQL proposée, la sortie de la VM vers `pypi.org` et `dl.rockylinux.org` (Cilium et pare-feu d'hôte posés par une autre session), et la mémoire déjà prise par Forgejo et Zot sur ses 6 Gi.
- **Provenance PyPI** : les attestations de pulpcore et de pulp-rpm nomment comme éditeur le workflow `publish.yml` de `pulp/pulpcore` et de `pulp/pulp_rpm` sur GitHub (environnement `pypi`). Elles ne sont pas vérifiées cryptographiquement : l'outil n'est pas installé.
- **Borne de ressources** : une unité `systemd-run --user` à `CPUQuota=200%` et `MemoryMax=6G` couvre tout l'arbre de processus (5 processus dans le même cgroup, `memory.max` 6 442 450 944, `cpu.max` 200000/100000).
- **pulp_rpm** documente la politique de téléchargement `on_demand` : elle permettrait de synchroniser AppStream et CRB sans rapatrier les rpm.

**Question au propriétaire** (« Où tourne le banc de Pulp ? »), sans recommandation de la session :
- **Hôte** :
  - Pulp dans un venv sous `~/.cache`, sans sudo. On le retire en effaçant le dossier.
  - PostgreSQL 18.6 d'Ubuntu, par une installation système (sudo, 11 paquets, retirée par `apt purge`), à l'écoute de `localhost` seulement.
  - L'ensemble est borné à 2 CPU et 6 Gi par `systemd-run`. Le critère 4 n'y mesure que le pic de Pulp, pas la cohabitation avec Forgejo et Zot.
  - Si Pulp est retenu, il faudra l'installer une seconde fois sur `sc-stockage`.
  - Prix : 18.6 tourne avant les correctifs du 12/11.
- **sc-stockage** :
  - Pulp dans un venv, PostgreSQL de Debian et services systemd : la forme de l'ADR 0001 (lecture de la session).
  - Le critère 4 y est mesuré en vrai, à côté de Forgejo et Zot.
  - Prix : des actions et des installations système dans la VM en service, une sortie vers PyPI non lue, et 16,85 Go libres. On défait par `apt purge` et en effaçant le venv. Un échec toucherait la VM de stockage en service.
- **Renoncer à Pulp** : reposync est retenu sur les résultats de J3, et Pulp est consigné comme non mesuré, avec le prix ci-dessus.

Chaque étape suivante aura son propre accord nommé : le fichier de verrouillage de pip (résolution en ligne), les téléchargements, l'installation, puis la synchronisation.

**Lieu du banc de Pulp retenu** (2026-12-03T10:03:11Z) : **sur l'hôte**, sur « Sur l'hôte », verbatim, réponse reçue à 2026-12-03T10:02:49Z à la question « Où tourne le banc de Pulp ? ».
- Pulp ira dans un venv sous `~/.cache`, sans sudo.
- PostgreSQL 18.6 d'Ubuntu demandera une installation système (sudo), à l'écoute de `localhost` seulement.
- L'ensemble sera borné à 2 CPU et 6 Gi par `systemd-run --user`.
- Prix annoncé dans la question : 18.6 tourne avant les correctifs du 12/11 ; la cohabitation avec Forgejo et Zot n'est pas mesurée ; Pulp serait installé une seconde fois sur `sc-stockage` s'il était retenu.
- Étapes suivantes, chacune sous accord nommé : le verrouillage des dépendances par pip, les téléchargements, l'installation de PostgreSQL (sudo), celle de Pulp, puis la synchronisation.

**Verrouillage des dépendances préparé** (note reprise à 2026-12-03T10:08:13Z après relecture du conseiller ; [`j3-pulp-verrou.sh`](j3-pulp-verrou.sh)) :
- **Méthode** : le résolveur de pip (`install --dry-run --report`), sur des roues seules et sans compilation. Rien n'est installé. Le résultat est un verrou « nom==version --hash=sha256:… » tiré du rapport, recopié dans `resultats/`.
- **Ce que le verrou garantit** : en essai à blanc, pip peut lire les métadonnées d'une roue sans la tirer. Le sha256 est alors celui que l'index déclare. **Le verrou épingle ; c'est l'étape de téléchargement qui vérifiera.**
- **Portée** : il vaut pour le Python 3.13.12 de mise et la glibc de cet hôte, pas pour `sc-stockage`.
- **Outil** : un venv sous `~/.cache/supply-chain-poc/14/j3/pip-outil`. Le banc l'a déjà créé, hors ligne, avec le pip 25.3 embarqué ; on le retire en effaçant le dossier.
- **Isolation** : `--isolated` écarte fichiers de configuration et variables d'environnement, et `--no-input` et `--disable-pip-version-check` sont passés en options. `pip config debug` ne trouve aucun fichier de configuration, et il n'y a pas de `~/.netrc` : pip n'envoie aucun identifiant.
- **Réseau et cache** : index explicite `https://pypi.org/simple`, cache sous le dossier de sortie (pas `~/.cache/pip`), `timeout` de 1 800 s.
- **Hôtes** : `pypi.org` (index) et `files.pythonhosted.org` (métadonnées des roues, ou roue entière quand l'index ne sert pas ses métadonnées à part). Aucun plafond ; le cache relevé après coup bornera le transfert.
- **Contrôles** : le verrou refuse toute entrée sans sha256, hors de `files.pythonhosted.org` ou qui n'est pas une roue.
- **Banc hors ligne tenu** ([journal](resultats/j3-pulp-verrou-banc.log)) :
  - la résolution échoue sans index ;
  - un vrai rapport de pip 25.3, produit hors ligne sur sa propre roue, est lu par la même fonction, avec le sha256 sous `archive_info.hashes` ;
  - trois rapports fabriqués fautifs sont refusés.
- **Avant l'installation** : le verrou sera la première liste complète de ce que Pulp fait tourner. Seuls pulpcore et pulp_rpm y ont un verdict au doc 04. Cette question sera posée avant l'accord d'installation.

## J3 : verrouillage des dépendances de Pulp, premier passage (note de 2026-12-03T10:10:38Z, reprise à 2026-12-03T10:14:31Z après relecture du conseiller)

Passage lancé sur « Lance le verrouillage », verbatim, réponse reçue à 2026-12-03T10:09:42Z, de 10:09:50Z à 10:09:52Z ([journal](resultats/j3-pulp-verrou-verrou.log)).
- **Ce qui a été tiré** : pip a lu les pages d'index de `pypi.org` et 16 fichiers de métadonnées de roue sur `files.pythonhosted.org` (de 1,9 à 14 Ko chacun). Aucune roue entière, rien d'installé. Le cache de pip fait 2 285 213 octets.
- **V1 tombe dans son cas d'échec**, écrit avant le passage. La résolution s'arrête sur `drf-access-policy<1.5.1,>=1.1.2`, demandé par pulpcore : aucune version trouvée en roues seules (« from versions: none »). Aucun verrou n'est écrit, et V2 à V4 ne sont pas jugées.
- **Cause, lue hors ligne dans le cache de pip** ([relecture](resultats/j3-verrou-cache.log)) : `drf-access-policy` ne publie **que des sources** (29 fichiers, aucune roue). Sa dernière version, 1.5.0, a été déposée le **02/03/2023**.
- **Premier échantillon de l'âge des dépendances** : les 17 pages d'index lues avant l'arrêt montrent quatre paquets sans dépôt depuis plus de 12 mois, soit « Risqué » à la lettre du doc 04 :

  | Paquet | Dernier dépôt |
  |---|---|
  | `drf-access-policy` | 02/03/2023, sources seules |
  | `asyncio-throttle` | 07/04/2021 |
  | `backoff` | 05/10/2022 |
  | `djangorestframework-queryfields` | 22/11/2023 |

  Les dépendances non atteintes avant l'arrêt, et toutes les dépendances transitives, ne sont pas lues. Par ailleurs, pulpcore 3.125.2 a été déposée le 03/12/2026.
- **Correction d'une note antérieure** : « aucune compilation ne serait donc nécessaire » ne valait que pour les quinze paquets choisis à la main.

**Question au propriétaire** (« Comment poursuit-on avec Pulp ? »), sans recommandation de la session :
- **Arrêter Pulp ici** :
  - reposync est retenu sur ses résultats de J3 ;
  - Pulp est consigné comme mesuré jusqu'au verrou : au moins quatre de ses dépendances sont « Risqué » à la lettre, dont une ne publie que des sources ;
  - « Renoncer à Pulp » revient dans les choix, car le prix annoncé pour « Mesurer Pulp quand même » ne comprenait ni compilation ni verdicts sur ses dépendances.
- **Poursuivre** :
  - d'abord, une lecture de l'âge et du type de publication des 49 dépendances directes (fonction `roues`, déjà au banc ; `pypi.org` seul ; rien d'exécuté ; dépendances transitives toujours non lues) ;
  - puis un verdict au doc 04 pour chaque dépendance « Risqué » à la lettre ;
  - puis l'admission de `drf-access-policy` en source. pip exécuterait alors son outil de construction, avec des dépendances de construction que le verrou ne couvre pas. L'autre voie : construire la roue une fois, sous accord, en relever le sha256 et épingler cette roue locale.

**Pulp arrêté** (2026-12-03T10:29:08Z) : « Arrêter Pulp ici », verbatim, réponse reçue à 2026-12-03T10:28:27Z à la question « Comment poursuit-on avec Pulp ? ».
- **reposync est retenu** pour l'instantané rpm, sur ses résultats de J3 : conditions 1 à 4, témoin résolu hors ligne, modules appliqués.
- **Pulp est consigné comme mesuré jusqu'au verrou** et non retenu :
  - aucune installation sans image n'est documentée ;
  - l'image est « Risqué » ;
  - le verrou s'arrête sur une dépendance en sources seules ;
  - au moins quatre dépendances sont « Risqué » à la lettre.
- **`pulp_go`** : l'exigence du 30/10/2026 vaut « si Pulp est retenu ». Pulp ne l'étant pas, elle ne s'applique pas à la 14 (lecture de la session).
- **Restes sur l'hôte**, sous `~/.cache/supply-chain-poc/14/j3/` : le venv d'outil `pip-outil` et le cache de pip du verrou. Ils sont gardés, car `j3-verrou-cache.sh` relit ce cache. On les retire en effaçant ces dossiers. PostgreSQL n'a pas été installé.
- **Restent pour la 14** : où tourne la synchronisation complète (74 Go) et qui sert la copie, le lieu de J4, puis l'ADR 0002 (J5).

## J3 : synchronisation complète et service de la copie, préparés (note de 2026-12-03T10:41:35Z)

Préparés à sec et par des bancs hors ligne, sans requête externe. Le conseiller a relu avant la rédaction, puis après le premier commit. Cette seconde relecture a corrigé deux faits, ajouté le banc de `signature_ok` pour BaseOS et fait écrire les prédictions (reprise à 2026-12-03T10:45:04Z).

**Ce qui n'est pas un choix** :
- **reposync tourne sur l'hôte**, dans `b-all` : c'est là que sont le dnf de Rocky et la place.
- **Le disque de données sur `/home`, attaché à `sc-stockage`, est déjà décidé** (« 1 : complet », 2026-12-03T08:47:39Z).

**Place** (lue par `df` à 2026-12-03T10:32:21Z) :
- `/home` a 143,09 Go libres. Deux copies (148,22 Go) n'y tiennent pas. Toute voie « synchroniser sur l'hôte, puis copier dans un disque de la VM » doit donc se faire par morceaux.
- Après une copie de 74,11 Go, il resterait 68,98 Go, avant le surcoût de l'outil. Les « environ 72 Go » du prix de l'option 1 dataient du 03/12 à 08:47 (146,31 Go libres).

**Pool de libvirt** (lu dans [`vm.sh`](../08-trust-plane/vm.sh), aucun pool créé) :
- `vm.sh` crée son pool en `qemu:///system`, sans sudo : c'est libvirtd qui crée le dossier `/var/lib/libvirt/supply-chain-poc`. Ce dossier est sur `/`, trop petit.
- Un pool sous le dossier personnel n'est pas mesuré. `libvirt-qemu` peut traverser le dossier personnel et `~/.cache` (ACL `--x` sur chacun). Il peut aussi lire `~/.cache/supply-chain-poc` et son dossier `14` (`r-x` pour les autres). Le prix « sudo » de l'option 1 ne vaut que pour un pool hors du dossier personnel. Pour un pool dans le dossier personnel, il n'est ni établi ni écarté.

**Consommateurs de J4** (lus dans le dépôt, état en service non relu) :
- `verrou_brut` et `verrou_derivee` de la [05](../05-rpm-mock/s1.sh) créent leur pod par `pod_spec`, qui pose le label `tekton.dev/task` à `$LABEL`. Ce label vaut `prefetch-rpm` (ligne 181). Seule une autre fonction le redéfinit en local (ligne 1665, pour M3).
- Leur politique, [`prefetch-rpm-sortie`](../05-rpm-mock/politiques/prefetch-rpm-sortie.yaml), refuse tout par défaut. Elle ne laisse sortir que le DNS, le port 443 des adresses publiques et Zot (`192.168.161.13:5000`). [`prefetch-racine-rpm-sortie`](../05-rpm-mock/politiques/prefetch-racine-rpm-sortie.yaml) fait de même.
- Les adresses de Rocky sont écrites dans les scripts signés de ces tâches. Toute voie demande donc de **nouvelles tâches signées**.

**Comment la copie arrive sur `sc-stockage`, sans doublon** (rien n'est mesuré) :
- **virtiofs** : la VM voit en lecture seule le dossier de l'hôte, et il n'y a qu'une copie.
  - `virtiofsd` 1.13.2 d'Ubuntu est déjà présent sur l'hôte, et son README documente `--readonly`.
  - Il change la définition de `sc-stockage` et impose son redémarrage. Les prérequis côté libvirt ne sont pas lus localement.
  - `virtiofsd` n'a pas de verdict au doc 04.
- **Disque attaché, copié dépôt par dépôt** : on synchronise un dépôt sur l'hôte, on le copie dans la VM, puis on l'efface de l'hôte.
  - Le pic est atteint au dernier dépôt, CRB : 74,11 + 35,55 = 109,66 Go sur `/home`, puis 74,11 Go pour le volume.
  - Le manifeste est revérifié dans la VM.

**Qui sert la copie** :
- **Un serveur HTTP sur `sc-stockage`** :
  - aucun n'a de verdict au doc 04 ;
  - il faut une épingle dans `mise.toml` et un port ouvert dans les deux politiques ci-dessus, ce qui est un changement de politique ;
  - le repomd et les rpm sont signés par Rocky, donc dnf vérifie de bout en bout, même en HTTP simple.
- **Zot** : il a un verdict, et son port est déjà ouvert à ces tâches.
  - dnf ne lit pas l'OCI. Il faut donc une étape d'extraction (`oras pull` vers un dossier, puis `file://`).
  - Écrire dans le vrai Zot demande un accord nommé.
  - Le stockage de Zot est sur le disque de 30 Go (16,85 Go libres au 01/12). Les métadonnées des quatre dépôts y tiennent : environ 72 Mo mesurés (BaseOS 24,19 Mo, incomplet car tiré du cache de la 05 ; AppStream 38,36 Mo ; CRB 9,36 Mo ; extras 0,07 Mo). La copie complète n'y tient pas.

**Banc hors ligne de la voie Zot** ([`j3-zot-banc.sh`](j3-zot-banc.sh), [journal](resultats/j3-zot-banc.log), de 10:38:40Z à 10:38:41Z) : Zot 2.1.22 et oras 1.3.6 de `mise.toml`, Zot jetable sur 127.0.0.1, espace de noms sans réseau. Ni le vrai Zot ni le cluster.
- Les 66 fichiers de la copie d'extras sont poussés, un par couche, avec leurs chemins relatifs. Ils reviennent par `oras pull` **avec les mêmes chemins et les mêmes sha256**.
- Le manifeste fait 17 469 octets, soit 265 octets par couche. Un dépôt entier en un seul artefact (13 579 couches pour les quatre) n'est pas mesuré, et la limite de taille de manifeste de Zot n'est pas lue.
- Pour les métadonnées seules, `repomd.xml` et `repomd.xml.asc` reviennent à l'identique.
- **Témoin** : un octet d'un blob de rpm est changé dans le stockage de Zot. `oras pull` refuse alors le fichier (« mismatched digest »).

**Banc hors ligne de la reprise** ([`j3-reposync-reseau.sh`](j3-reposync-reseau.sh) `banc_reprise`, contre le dépôt local de M1b, 222 rpm, sans réseau) :
- **Coupure à 1 s** ([journal](resultats/j3-reposync-banc-reprise-1s.log)) : la passe 1 est tuée en plein téléchargement, avec 108 rpm présents. La passe 2, sur la même sortie, garde 107 fichiers à l'identique (même inode, même date), en réécrit 5 et finit. Les 222 rpm sont à leur sha256.
- **Coupure à 2 s** ([journal](resultats/j3-reposync-banc-reprise.log)) : les 222 rpm sont déjà présents à la coupure. La passe 2 les saute (« Already downloaded »).
- Les deux passages donnent le même manifeste (`d897a6a2…`). Aucun processus ne reste après la coupure (`timeout`, puis `unshare --kill-child`).
- Ce banc ne mesure pas la reprise sur le réseau, ni la durée à 74 Go.

**Étape `baseos` préparée** (même script, non lancée) :
- Premier passage réel de reposync sur BaseOS : 2 160 paquets, 12,86 Go annoncés par le primary signé. Seul hôte visé : `dl.rockylinux.org`.
- Garde-fou : au moins 20 Go libres.
- La passe 1 est coupée à 120 s, puis la passe 2 reprend sur la même sortie, avec un timeout de 6 h.
- Verdicts ([prédictions](resultats/j3-predictions.md), écrites avant le lancement) :
  - condition 1 : le `.asc` est comparé à celui du cache BaseOS de la 05, car la lecture de 08:35 ne l'a pas tiré. La fonction est jouée hors ligne sur ce cache, puis sur une copie altérée, refusée deux fois ([journal](resultats/j3-reposync-banc-signature-baseos.log)) ;
  - condition 3 ;
  - 2 160 rpm à leur sha256, i686 compris : si reposync en écarte, le KO le dira ;
  - le manifeste.
- Relevés : les durées, le débit moyen, les fichiers gardés ou réécrits par la reprise, et la place occupée.
- La copie va sous `~/.cache/supply-chain-poc/14/j3/` (`/home`) et sert ensuite, quelle que soit la voie choisie. BaseOS n'est jamais passé par reposync jusqu'ici.
- La durée n'est pas mesurée : elle est bornée à 6 h. Le passage sera lancé en arrière-plan, sans sondage.
- **À mesurer avant AppStream et CRB** (sans objet pour BaseOS, qui n'a pas de fichier `modules`) : sur les métadonnées d'AppStream déjà copiées, le dnf de `b-all` voit-il autant de paquets que le primary, avec et sans `module_hotfixes` ? Si le filtrage des modules s'applique, reposync ne copiera pas les 13 579 rpm.

**Temps de la 14** : 2 h 57 min 47 s de session active jusqu'à 10:41:00Z, d'après les heures du chrono (35 min 3 s le 02/12, puis de 08:18:16Z à 10:41:00Z le 03/12), face aux 4 pw de la règle des 2×.

**Question au propriétaire** (« Lance-t-on le passage réel de reposync sur BaseOS ? ») :
- **Lance BaseOS** (recommandé par la session, après relecture du conseiller) : téléchargement de 12,86 Go depuis `dl.rockylinux.org`, sous accord nommé. Durée non mesurée, bornée à 6 h. Il donne la durée, le débit et la reprise sur le réseau avant le choix de la voie. La copie est gardée.
- **Choisir la voie d'abord** : la question « comment la copie arrive sur `sc-stockage`, et qui la sert » est posée sans cette mesure.

**Mesure préalable sur BaseOS retirée** (2026-12-03T10:49:41Z) : « c'est overkill, non ? pourquoi télécharger presque 13G ? », verbatim, message reçu à 2026-12-03T10:47:29Z. Ce message n'est ni un accord pour le passage, ni la réponse « Choisir la voie d'abord ».
- **Le propriétaire a raison sur la mesure préalable.** Aucun des choix à venir ne dépend du débit ni de la reprise sur le réseau : ni l'arrivée de la copie dans la VM, ni qui la sert. La recommandation « Lance BaseOS » venait de la session et du conseiller, pas d'un besoin. Elle est retirée, et rien n'a été lancé.
- **Les 12,86 Go ne sont pas un surcoût.** C'est BaseOS, une part des 74,11 Go de « 1 : complet ». Il sera téléchargé une seule fois, lors de la vraie synchronisation. L'étape `baseos` et les prédictions B1 à B6 sont gardées pour ce passage.
- **Ce que le passage devait apprendre** :
  - la durée : elle reste non mesurée, et le passage réel est borné par un timeout ;
  - la reprise sur le réseau : elle est éprouvée hors ligne seulement (`banc_reprise`) ;
  - le compte réel de rpm, i686 compris, et l'effet du filtrage des modules : ce compte se mesure hors ligne, par `reposync --urls` contre les métadonnées déjà copiées.
- **Lecture du code** de `reposync.py` dans `b-all` : la liste part d'une requête `IGNORE_MODULAR_EXCLUDES`, et l'architecture n'est filtrée qu'avec `--arch`. C'est une lecture, pas une mesure.
- **Suite** :
  1. le compte hors ligne par `--urls`, prédiction écrite avant ;
  2. la question « qui sert la copie », posée en premier. Il faut d'abord vérifier si, avec Zot, J4 exige la copie complète dans la VM. Si ce n'est pas le cas, l'arrivée dans la VM et le changement de VM peuvent attendre.

**Compte hors ligne par `reposync --urls`** (2026-12-03T10:50:44Z ; [étape `compte`](j3-reposync-reseau.sh), [journal](resultats/j3-reposync-compte.log), prédiction U1 écrite avant) :
- Sans réseau et sans rien télécharger, contre les quatre jeux de métadonnées déjà sur disque, avec `repo_gpgcheck=1`.
- reposync téléchargerait **13 579 rpm** : BaseOS 2 160, AppStream 8 708, CRB 2 653, extras 58. C'est le compte du primary de chaque dépôt, i686 compris, sans filtrage des modules. U1 est tenue.
- Les deux inconnues que devait lever le passage sur BaseOS sont donc levées sans téléchargement. **La taille à retenir est 74,11 Go**, et non 71,99 Go. Le contrôle des modules prévu « avant AppStream et CRB » est fait.
- Seules la durée et la reprise sur le réseau restent non mesurées. Elles le seront pendant la vraie synchronisation.

**Périmètre rouvert par le propriétaire** (note de 2026-12-03T10:56:45Z, relue par le conseiller avant le commit) : « oui à première vue ça me prait vraiment overkill en espace de stockage, hermeto lui ne télécharge que ce qu'il a besoin par exemple », verbatim, message reçu à 2026-12-03T10:53:53Z. Ce message n'est ni une décision ni un accord : il rouvre la lecture du seuil (« A : rpm complet ») et donc le périmètre « 1 : complet ».
- **Le modèle « ne télécharger que ce qui sert » est déjà en service dans la 05.** La liste signée de 222 rpm ([`m4b-liste.txt`](../05-rpm-mock/resultats/m4b-liste.txt)) est téléchargée, vérifiée, publiée comme fermeture dans Zot, et M3 construit sans réseau depuis cette fermeture. C'était l'option C de J2, écartée parce qu'elle n'apporte presque rien de neuf face à M3. Rien n'est affirmé ici sur Hermeto au-delà du message du propriétaire et du doc 00 : il n'a pas été mesuré dans la 14.
- **Taille des rpm de sample-app** : 219,5 Mo (BaseOS 129 rpm, 55,1 Mo ; AppStream 93 rpm, 164,4 Mo), somme de la troisième colonne de la liste. Ce n'est pas le poids de la fermeture dans Zot, et ce total grossit avec chaque paquet ajouté.
- **Ce qui manque à la fermeture de la 05** : son repodata est recalculé par `createrepo_c` sur les 222 rpm seuls ([`prefetch-rpm.yaml`](../05-rpm-mock/fermeture/prefetch-rpm.yaml), lignes 134 à 138). Il ne porte donc pas la signature de Rocky, et rien hors de la liste ne peut y être résolu.
- **Voie intermédiaire, « archive de l'utilisé »** : les métadonnées complètes et signées de Rocky (environ 72 Mo pour les quatre dépôts) et les rpm de chaque verrou, cumulés dans Zot.
  - Elle évite le disque de données sur `/home`, sudo et le changement de configuration de `sc-stockage`.
  - Elle perd ceci : `protobuf-compiler` est résolu sans réseau contre les métadonnées complètes ([`j3-resolution.log`](resultats/j3-resolution.log)), puis **refusé au téléchargement** tant qu'il n'a pas été tiré une fois en ligne. Une dépendance nouvelle exige donc encore le vault public, une fois.
  - Elle rouvre A. L'ADR 0002 consignerait le complet comme chiffré (74,11 Go, 13 579 rpm) mais non déployé.
- **La recommandation de la session s'inverse.** La session avait recommandé A, puis « 1 : complet ». Le prix annoncé pour A (15 à 30 Go) était faux : la cible pèse 74,11 Go. À ce prix, le complet n'achète qu'un témoin, la résolution et la construction sans réseau d'une dépendance jamais tirée, au prix de 74 Go, de sudo et d'un disque de VM. Sa taille est déjà mesurée hors ligne.
- **Question au propriétaire** (« Quel périmètre pour l'instantané rpm ? ») :
  - **Archive de l'utilisé** (recommandée par la session, après relecture du conseiller) ;
  - **Garder le complet** : 74,11 Go, comme décidé à 2026-12-03T08:47:39Z.

**Périmètre retenu** (2026-12-03T11:00:27Z) : **archive de l'utilisé**, sur « Archive de l'utilisé », verbatim, réponse reçue à 2026-12-03T10:59:18Z à la question « Quel périmètre pour l'instantané rpm ? ».
- **La lecture A du seuil (« rpm complet ») et le périmètre « 1 : complet » sont abandonnés.** Le complet reste chiffré (74,11 Go, 13 579 rpm, compte hors ligne) et sera consigné dans l'ADR 0002 comme non déployé.
- **Le seuil se lit désormais ainsi** (lecture de la session, la question portait sur le périmètre) : une archive locale des métadonnées signées de Rocky (vault 9.7 : BaseOS, AppStream, CRB, extras) et des rpm de chaque verrou, gardée dans Zot. sample-app doit se résoudre et se construire sans réseau depuis cette archive. Le témoin `protobuf-compiler` doit se résoudre sans réseau, puis être refusé au téléchargement tant qu'il n'a pas été tiré en ligne.
- **Abandonnés avec le complet** : le disque de données sur `/home`, sudo, le changement de configuration de `sc-stockage` et le téléchargement de 74 Go. L'étape `baseos` de [`j3-reposync-reseau.sh`](j3-reposync-reseau.sh) et les prédictions B1 à B6 restent dans le dépôt, sans usage prévu.
- **Ce qui est déjà sur l'hôte** (lectures locales de 2026-12-03T11:00:27Z) :
  - les 222 rpm de sample-app, sous `~/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine/m/depot`, **avec les mêmes noms et les mêmes sha256** que la liste signée [`m4b-liste.txt`](../05-rpm-mock/resultats/m4b-liste.txt) ;
  - les métadonnées complètes et signées d'AppStream (10 fichiers cités par le repomd, 38,35 Mo), de CRB (10 fichiers, 9,35 Mo) et d'extras (6 fichiers, 0,07 Mo), chacune avec son `repomd.xml.asc`, copiées par le banc réseau de 09:30 ;
  - pour BaseOS, le cache de la 05 (repomd `fa6d5054…` et son `.asc`), avec 4 des 9 fichiers cités : `primary`, `filelists`, `group`, `updateinfo`. Il manque 17,00 Mo sur 41,19 Mo : `other`, les trois bases sqlite et `group_xz`, dont dnf n'a pas eu besoin pour résoudre : [`j3-resolution.log`](resultats/j3-resolution.log) a tourné sur ce cache à quatre fichiers, signatures des repomd vérifiées.
- **Correction** : les métadonnées complètes des quatre dépôts pèsent **88,96 Mo**, et non environ 72 Mo. Le chiffre précédent comptait BaseOS incomplet (24,19 Mo).
- **Deux questions en attente sont fermées par ce choix** : l'arrivée de la copie dans la VM (plus de copie de 74 Go à y faire entrer) et « qui sert la copie » (Zot, déjà en service pour les fermetures). Elles ne seront plus posées.
- **Réserve** : les 17,00 Mo de métadonnées absents pour BaseOS ne sont pas tirés en préalable, car aucun choix n'en dépend. Ils seront joints au prochain accord réseau, s'il y en a un.

## J3 : banc hors ligne de l'archive de l'utilisé (note de 2026-12-03T11:06:43Z)

[Script](j3-archive-banc.sh), [journal](resultats/j3-archive-banc.log), prédictions R1 à R6 écrites avant le passage ([prédictions](resultats/j3-predictions.md)). Sans réseau et sans accord : Zot jetable sur 127.0.0.1, dnf de `b-all` en surcouche, garde-fou `lo` seul dans chaque espace de noms.

- **L'archive se forme sans rien retoucher** : les 222 rpm de sample-app sont replacés au chemin que cite le primary signé de Rocky. Avec les métadonnées signées, ils forment un dépôt que dnf lit avec `repo_gpgcheck=1` et `gpgcheck=1`.
- **Elle passe par Zot à l'identique** : un artefact de métadonnées par dépôt, étiqueté par le début du sha256 de son repomd, et un artefact par verrou, étiqueté par le début du sha256 de la liste.
- **Résolu et installé sans réseau** : les 222 NEVRA épinglés s'installent dans une racine vide depuis l'archive restaurée, avec `gpgcheck=1` et le code 0 de dnf. Aucun témoin de rpm altéré n'a été joué dans ce banc. C'est « résolu et installé », pas « construit » : la construction de sample-app relève de J4.
- **Le témoin sépare l'archive de M3** : contre l'archive, `protobuf-compiler` est résolu puis refusé au téléchargement, faute de ses deux rpm. Contre la fermeture de la 05, il n'est pas résolu du tout.
- **L'altération est refusée** : un octet changé dans un repomd fait refuser sa signature.
- **R4 en KO à la lettre** : 18 paquets au lieu de 19, à cause de `install_weak_deps=0` posé par ce banc (dépendance faible `glibc-gconv-extra`). Le fond tient.
- **Lecture du modèle public de Zot** (`08-trust-plane/stockage/zot.json`, non mesurée) : `gc` actif (délai 1 h, passage toutes les 24 h) ; un dépôt hors de `vulndb/grype` et de `builds/scan/**` tombe sous la règle `**` (`deleteUntagged` et `deleteReferrers` à faux, sans `keepTags`). Ce que Zot fait des étiquettes quand `keepTags` est absent n'a pas été lu. C'est à établir avant de pousser l'archive dans le vrai Zot.
- **Restes** : le dossier du banc a été effacé une fois les mesures archivées.

## J4 : lieu de la construction depuis l'archive, préparé à sec (note de 2026-12-03T11:12:59Z, relue par le conseiller avant le commit)

**Ce que J4 doit montrer** : jalon J4, « Résolution contre l'instantané local sans sortie Internet, avec témoin négatif, puis rebuild ». La lecture proposée en J2 (ligne 57) ajoutait « Le build qui suit donne les mêmes empreintes que celui de la brique d'origine ». Elle n'a jamais été retenue : c'est A qui l'a été, puis remplacée par l'archive de l'utilisé. Le banc de J3 a donné « résolu et installé », pas « construit ».

**Lectures faites dans la 05 (dépôt seul)** :
- `hermetic-build.cfg` de mock 6.9, égal à celui du tag ([`m2-releve.log`](../05-rpm-mock/resultats/m2-releve.log)) : **un seul dépôt**, `[offline]`, en `file://`, avec `gpgcheck=0` et sans `repo_gpgcheck`.
- `config.py` de mock, lignes 835 à 868 ([`m2-releve2.log`](../05-rpm-mock/resultats/m2-releve2.log)) :
  - le dossier donné à `--hermetic-build` doit porter un `repodata` ;
  - l'image de bootstrap est lue **dans ce même dossier** (`dir:` suivi du pullspec et du digest), sans repli possible ;
  - la racine de build est créée par `install *` : tous les paquets du dépôt.
- **Conséquence** : contre l'archive, qui cite 13 579 paquets dans ses métadonnées et n'en porte que 222, `install *` viserait des rpm absents. mock hermétique attend un dépôt à plat qui ne contient que le verrou, et l'image de bootstrap à côté. Remplacer sa configuration par quatre dépôts signés : faisabilité non lue, et `install *` y resterait.
- **Sources de sample-app** : `sample-app-1.0.0.tar.gz` (`a1ab6c08…`) et `sample-app.spec` (`085a149d…`) sont dans le cache de la 05 (par exemple `~/.cache/supply-chain-poc/05/banc-m3/pkg/`), avec les sha256 de `SHA256SUMS.s1` (contrôle hors ligne).

**Les trois lieux du README, prix revus** :

| Lieu | Ce qu'il mesure de neuf (ni M3 ni le banc ne l'ont) | Prix | Ce qu'il laisse en réserve |
|---|---|---|---|
| **Hôte** (recommandé par la session, après relecture du conseiller) | Les rpm sont, d'après R1, les octets que M3 a déjà utilisés. Seule la chaîne est neuve : archive signée, racine installée par dnf (comme R3), puis `rpmbuild` de sample-app sans réseau, avec les sources contrôlées | aucun accord : ni cluster, ni vrai Zot, ni signature | mock contre l'archive reste non mesuré, et la chaîne signée n'est pas en jeu ; comparaison aux sha256 de M3 non prédite |
| **Pod de `s1.sh`** (modèle de M3) | l'archive restaurée depuis le vrai Zot, signatures vérifiées, puis mise à plat du verrou pour mock (`createrepo_c`, comme la 05) : mock rejoue M3 sur des rpm venus de l'archive | archive poussée dans le vrai Zot (accord nommé ; avant cela, sémantique de `keepTags` absent à établir et banc hors ligne du cumul de deux verrous) ; image de bootstrap à tirer de la fermeture de la 05 dans Zot, car l'archive n'en a pas ; pod Kata (accord) ; une étape ajoutée à `s1.sh`. Cilium : Zot déjà ouvert à `prefetch-rpm` d'après le dépôt, état en service non relu | la mise à plat recalcule le repodata : mock ne lit pas la signature de Rocky ; hors de la chaîne signée |
| **Tâches signées** | le même enchaînement sur le chemin de production : tâche de prefetch qui tire l'archive de Zot, vérifie et met à plat | les prix du pod, plus tâches et pipelines réécrites et re-signées | la même mise à plat ; c'est le lieu le plus cher |

**Commun aux trois lieux** : la moitié positive du témoin (`protobuf-compiler` tiré une fois en ligne, puis installé ou construit sans réseau) demande les 2 rpm du vault, donc un accord nommé. Les 17,00 Mo de métadonnées absents pour BaseOS y seront joints.

**Question au propriétaire** (« Où se joue J4 ? ») : **Hôte** (recommandé : le seul lieu sans accord ; les deux autres ajoutent une écriture dans le vrai Zot et un pod pour rejouer M3 après une mise à plat), **Pod de `s1.sh`**, ou **Tâches signées**.

**Lieu de J4 retenu** (2026-12-03T11:57:45Z) : **Hôte**, sur « Hôte », verbatim, réponse reçue à 2026-12-03T11:57:27Z à la question « Où se joue J4 ? ».
- J4 se joue sur l'hôte, sans réseau et sans accord. La racine est installée depuis l'archive restaurée, puis sample-app y est construit par `rpmbuild`.
- Restent en réserve : mock contre l'archive, la chaîne signée et l'écriture dans le vrai Zot. Aucune comparaison aux sha256 de M3 n'est prédite.
- La moitié positive du témoin (2 rpm du vault, plus les 17,00 Mo de BaseOS) reste soumise à un accord nommé.

## J4 : construction sur l'hôte depuis l'archive (note de 2026-12-03T12:02:51Z)

[Script](j4-hote.sh), [journal](resultats/j4-hote.log), [premier passage](resultats/j4-hote-passage1.log), prédictions H1 à H4 et H3b écrites avant les passages ([prédictions](resultats/j3-predictions.md)). Sans réseau, sans accord, rien d'installé sur l'hôte.

- **La chaîne complète tient sans réseau** : archive assemblée et contrôlée contre les métadonnées signées de Rocky, aller et retour dans un Zot jetable, racine de 222 paquets installée par dnf avec `repo_gpgcheck=1` et `gpgcheck=1`, puis construction de sample-app dans cette racine.
- **Le rpm est identique bit à bit à celui de M3** (`864d55f4…`), si l'on construit comme mock : `rpm -i` du src.rpm, puis `rpmbuild -bb` avec les quatre macros de la 05. mock fait de même dans M3 : `rpmbuild -bs`, puis `rpmbuild -bb --noclean --target x86_64 --nodeps` sur le spec réinstallé depuis le src.rpm ([`s1-m3_build1-mock.log`](../05-rpm-mock/resultats/s1-m3_build1-mock.log), lignes 3298 à 3312). Avec `rpmbuild --rebuild`, seule la balise `Cookie` de l'en-tête diffère ; la charge utile est la même.
- **Le témoin négatif tient** : avec `protobuf-compiler` ajouté aux dépendances de build, rpmbuild refuse de construire. dnf le résout contre l'archive, puis refuse le téléchargement de ses deux rpm absents.
- **Premier passage** : H4 y avait échoué sur « Bad source », parce que `--rebuild` efface les sources. C'était une erreur du script, corrigée avant le second passage.
- **Correction d'une affirmation précédente** : les sources citées dans la préparation de J4 (`a1ab6c08…`, `085a149d…`, sous `banc-m3/pkg/`) sont des **fichiers factices de banc** (le spec contient « spec factice »). Leur contrôle par `SHA256SUMS.s1` ne portait que sur ces fichiers. Les vraies sources sont dans `~/.cache/supply-chain-poc/packaging/` (`07521c1e…`, `918a83f5…`), contrôlées par son `SHA256SUMS`. Ce sont celles que `s1.sh` livre à M3 (`PKG`, ligne 180), dont le journal relève « sources livrées : rc 0 ».
- **Ce qui reste en réserve** :
  - mock contre l'archive : mock hermétique exige un dépôt à plat (`install *`) ;
  - la chaîne signée et le vrai Zot ;
  - la moitié positive du témoin (2 rpm du vault, accord nommé, avec les 17,00 Mo de BaseOS) ;
  - le cumul de plusieurs verrous dans l'archive, et la rétention de Zot (`keepTags` absent).
- **Restes** : le dossier du passage a été effacé une fois les mesures archivées.
- **Réserve sur la durée de vie de l'archive** : le seuil dit « gardée dans Zot », mais l'archive n'existe encore nulle part de façon durable. Chaque passage la réassemble depuis les caches de la 05 et du banc réseau, puis la jette avec le Zot jetable. Le vrai Zot ne contient rien.
- **Relecture** : celle du conseiller a eu lieu après le commit `d4a7889b`. Il avait validé « Hôte » sous condition du contrôle des sources. Ce contrôle avait porté sur des fichiers factices, mais les vraies sources tiennent : le choix ne change pas.

## J4 : moitié positive du témoin, préparée (note de 2026-12-03T12:06:37Z)

[Script](j4-temoin-positif.sh), [banc hors ligne](resultats/j4-temoin-positif-banc.log), prédictions T1 à T5 écrites avant ([prédictions](resultats/j3-predictions.md)).

- **Liste fermée**, lue dans les métadonnées signées déjà sur disque (aucune résolution en ligne) : 7 fichiers, 18 940 556 octets, tous sous `https://dl.rockylinux.org/vault/rocky/9.7/` :
  - `AppStream/x86_64/os/Packages/p/protobuf-3.14.0-17.el9_7.x86_64.rpm`, 1 053 207 octets, sha256 `fa56a95f…` ;
  - `CRB/x86_64/os/Packages/p/protobuf-compiler-3.14.0-17.el9_7.x86_64.rpm`, 882 707 octets, sha256 `d5f5a321…` ;
  - 5 fichiers de `BaseOS/x86_64/os/repodata/` (`other`, trois bases sqlite, `group_xz`), 17,00 Mo. Ils servent seulement à compléter le jeu signé : dnf n'en a pas eu besoin pour résoudre.
- **Contrôles** : https seul, aucune redirection suivie, taille plafonnée à celle annoncée, sha256 comparé au jeu signé, hôte admis `dl.rockylinux.org`. Les signatures rpm seront vérifiées par dnf (`gpgcheck=1`) à l'installation hors ligne.
- **Banc hors ligne tenu** : le fichier juste est admis ; le fichier altéré, l'autre hôte et la taille dépassée sont refusés ; aucun fichier refusé ne reste sous son nom final.
- **Ce passage mesure aussi le cumul** : le second verrou (224 rpm) recouvre le premier (222).
- **Question au propriétaire** (« Joue-t-on la moitié positive du témoin ? ») :
  - **Lance le témoin** (recommandé par la session, après relecture du conseiller) : c'est la seule opération propre à l'archive encore non mesurée, pour 18,9 Mo. Accord nommé pour l'étape `reseau`, puis cumul et construction hors ligne.
  - **ADR 0002 sans** : la moitié positive et le cumul vont en réserve, sans nouveau banc.

## J4 : moitié positive du témoin et cumul (note de 2026-12-03T12:19:32Z)

Sur « Lance le témoin », verbatim, réponse reçue à 2026-12-03T12:17:17Z ([téléchargement](resultats/j4-temoin-positif-reseau.log), [cumul et construction](resultats/j4-cumul.log), [script du cumul](j4-cumul.sh)). T1 à T5 sont tenues.

- **Une dépendance nouvelle entre dans l'archive** : `protobuf` et `protobuf-compiler` ont été tirés une fois de vault 9.7 (2 s), contrôlés contre le jeu signé, puis ajoutés comme second verrou. Les métadonnées des quatre dépôts sont maintenant complètes : les 35 fichiers cités par les quatre repomd ont le sha256 déclaré, et chaque repomd a son `.asc` ([contrôle hors ligne](resultats/j4-metadonnees-controle.log)).
- **Le cumul fonctionne** : deux verrous qui se recouvrent sont restaurés dans le même arbre, et Zot ne stocke que la différence (environ 2 Mo).
- **Construit sans réseau** : contre l'archive cumulée, dnf installe les dépendances de build du spec témoin, avec `gpgcheck=1` et le code 0 (aucun témoin de rpm altéré dans ce passage). sample-app se construit, et son rpm est **égal bit à bit à celui de M3**. Le spec témoin n'appelle pas `protoc` : la dépendance est installée et admise par rpmbuild, pas utilisée.
- **Le témoin est complet** : hors ligne, la dépendance nouvelle est refusée (H4) ; tirée une fois puis archivée, elle se construit sans réseau (T4, T5).
- **Gardé sur l'hôte** : les 7 fichiers tirés, sous `~/.cache/supply-chain-poc/14/j4/temoin-20261203T121726Z/`, car `j4-cumul.sh` les relit. Le dossier du cumul a été effacé une fois les mesures archivées.
- **Réserves inchangées** : mock contre l'archive, la chaîne signée, le vrai Zot et la rétention (`keepTags` absent). L'archive n'existe toujours pas de façon durable.
- **Relecture** : celle du conseiller a eu lieu après le commit `9eadaf3b`. Ses retouches sont faites dans le commit suivant.

**Temps de la 14** (note de 2026-12-03T12:22:20Z) : 4 h 36 min 19 s, d'après les heures extrêmes du chrono de chaque jour (35 min 3 s le 02/12, de 21:56:01Z à 22:31:04Z ; 4 h 1 min 16 s le 03/12, de 08:18:16Z à 12:19:32Z). Les attentes des réponses du propriétaire sont comprises, comme dans le calcul précédent. La règle des 2× est à 4 pw.

**Suite** : J5, rédaction de l'ADR 0002.

## J5 : ADR 0002 rédigé (note de 2026-12-03T12:39:35Z)

[ADR 0002](../../../docs/adr/0002-snapshots-distro.md), statut **Proposé**. Le conseiller a relu le plan avant la rédaction.
- **Décision proposée, rpm seul** : archive de l'utilisé dans Zot, faite des métadonnées signées de Rocky (un artefact par dépôt) et des rpm de chaque verrou (un artefact par verrou, cumulés). Une dépendance nouvelle est tirée une fois du vault public, par une liste fermée contrôlée contre le jeu signé.
- **Candidats** : Pulp arrêté par décision, jamais installé ni comparé sur les conditions 1 à 4 ; aptly jamais au banc ; complet compté hors ligne (74,11 Go, 13 579 rpm), jamais téléchargé ; le rôle de reposync n'est pas tranché.
- **Pas de grille chiffrée** : l'ADR 0000 n'en fixe aucune pour ce choix.
- **Rien n'est en service**, et l'ADR le dit : vrai Zot vide, aucun script durable d'assemblage, mock et chaîne signée non joués.
- **Non fixés** : étiquette du verrou (deux schémas), rétention dans Zot, renouvellement des métadonnées, qui tire une dépendance nouvelle.
- **Questions ouvertes** : Athens ou `pulp_go` et devpi (doc 00, lignes 234 et 235) ; le schéma du doc 02 (ligne 40), non réécrit avant l'acceptation.
- **Retouches après relecture du conseiller** (après le commit `77dde720`) :
  - T2 est remise à ce que le journal mesure (BaseOS, 9 fichiers sur 9 ; verrous au sha256 du primary) ; le contrôle des 35 fichiers devient un complément, hors des prédictions ;
  - « égal bit à bit » ne vaut que pour le rpm binaire : le src.rpm diffère de M3, cause non établie ;
  - aptly « hors jeu pour le rpm » est marqué lecture de la session ; le point 4 de l'ADR 0000 nomme les composants employés, curl compris ;
  - le gain sur la 05 est la résolution hors liste et la signature de Rocky gardée, pas l'absence du vault pour les dépendances déjà tirées.
- **Correction** : les métadonnées pèsent **88,97 Mo** (88 965 656 octets cités par les quatre repomd), et non 88,96 Mo, qui venait d'une somme d'arrondis ([mesure](resultats/j5-metadonnees-taille.log)).
- **Suite** : acceptation par le propriétaire. Accepter l'ADR ne clôt pas la brique.

**ADR 0002 accepté** (note de 2026-12-03T12:42:55Z) : « Accepter l'ADR 0002 », verbatim, réponse reçue à 2026-12-03T12:42:35Z à la question « Accepte-t-on l'ADR 0002 tel qu'il est rédigé ? ».
- L'ADR passe à « Accepté » avec ses réserves, ses points non fixés et ses questions ouvertes. Recommandation de la session, après relecture du conseiller : le classement des options ne dépend pas du vrai Zot.
- **La brique 14 n'est pas close.** Restent en réserve : mock contre l'archive, la chaîne signée, le vrai Zot et sa rétention, l'archive sans existence durable.
- **Docs 00 et 02 mis à jour après l'acceptation** : nœud du schéma renommé (doc 02, ligne 40), additifs datés au tableau des ADR du doc 02 et aux lignes 234 et 235 du doc 00. Athens ou `pulp_go` et devpi restent ouverts, non tranchés.

**Temps de la 14** (note de 2026-12-03T12:45:22Z, calculé par commande depuis le chrono) : 5 h 2 min 9 s (35 min 3 s le 02/12, de 21:56:01Z à 22:31:04Z ; 4 h 27 min 6 s le 03/12, de 08:18:16Z à 12:45:22Z), attentes des réponses comprises. La règle des 2× est à 4 pw.

**Relecture** : celle du conseiller a eu lieu après le commit `cca1ea54` ; ses retouches (docs 00 et 02, README racine, temps) sont dans le commit suivant.

## Clôture (note de 2026-12-03T12:48:43Z)

**Brique 14 close avec réserves**, sur « Clore avec réserves », verbatim, réponse reçue à 2026-12-03T12:47:51Z à la question « Que fait-on de la brique 14 ? ». Choix recommandé par la session après relecture du conseiller.
- **Seuil atteint sur le laptop avec un écart accepté.** Le seuil racine, « rebuild offline depuis un snapshot », est mesuré sur l'hôte : sample-app construit sans réseau depuis l'archive de l'utilisé, rpm binaire égal à celui de M3 ; témoin négatif puis positif tenus.
- **Écart** : la lecture du seuil retenue par la session (« gardée dans Zot ») n'a pas été validée par l'acceptation de l'ADR, et le vrai Zot est vide. Tout s'est joué avec un Zot jetable sur 127.0.0.1.
- **Réserves** : mock contre l'archive ; la chaîne signée ; la rétention dans Zot (`keepTags` absent, sémantique non lue) ; l'archive n'existe nulle part de façon durable ; l'étiquette du verrou suit deux schémas ; R4 KO à la lettre.
- **Temps** : 5 h 2 min 9 s jusqu'à 12:45:22Z (attentes comprises), sous les 4 pw de la règle des 2×.
- **Nettoyage** : 19 dossiers et fichiers de banc qu'aucun script ne relit sont effacés sous `~/.cache/supply-chain-poc/14` (881 568 Kio d'après `du`, sous-dossiers d'espace de noms non comptés). Gardés : les caches relus par les scripts (`meta97-*`, `j2/banc-arbre`, `j2/dnfpc`, `j2/rocky.gpg`, `j2/reposync-banc-*`, `j3/reseau-meta-*`, `j3/reseau-extras-*`, `j3/pip-outil`, `j3/verrou-*`, `pulp-forme-*`, `pulp-sante-*`, `pulp-lecture-*`, `sante/`, `j4/temoin-*`) et les deux dossiers de l'incident (`j3/reseau-banc-20261203T092039Z` et `…T092120Z`). Reste : 856 Mio.

