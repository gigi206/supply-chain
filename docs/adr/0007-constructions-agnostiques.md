# ADR 0007 : constructions indépendantes du langage et du format de sortie

- **Statut** : **Proposé**. L'exigence est décidée par le propriétaire ; sa mise en œuvre reste à concevoir.
- **Date** : 2026-11-10 (exigence formulée à 22:41:02 UTC)
- **Décideurs** : propriétaire du projet

## Contexte

L'exigence est apparue en préparant S4 de la brique 06 (deb dans Tekton). Le PoC ne traite aujourd'hui qu'un cas, `sample-app` (Go et npm), de façon propre à ce cas. État vérifié dans le dépôt le 10/11/2026 :

- **Go** : les dépendances passent par la plateforme. La tâche `prefetch-gomod` appelle Hermeto avec le seul type `gomod`. `publier-fermeture` publie la fermeture, et la règle `fermeture_plateforme` de `porte.rego` la contrôle (D6 de la brique 03).
- **npm** : il reste hors de la chaîne. `web/dist` est construit hors de la plateforme, puis poussé dans Zot par l'hôte (`construction.sh` de la 08 : « Node reste hors de la chaîne »). Pour le deb, `poc/packaging/sources.sh` embarque `node_modules` depuis l'hôte.
- **La porte** n'admet qu'une seule fermeture, et seulement si elle vient de `prefetch-gomod`. Ce nom est écrit en dur dans la règle.
- **Le packaging** (`debian/`, `sample-app.spec`) vit dans `poc/packaging`, hors du dépôt du projet. Le paquet source est assemblé sur l'hôte.

Résultat : pour un projet Go + npm, une partie des dépendances échappe déjà à la chaîne L3. Les autres langages ne sont pas prévus.

## Exigence du propriétaire (10/11/2026, 22:41:02 UTC)

> « on doit pouvoir build n'importe quel projet dans n'importe quel langage, avoir les binaires mais aussi pouvoir les packager en rpm, deb, docker, etc »
>
> « Et on ne doit jamais modifier le code source du projet, sauf branche ou tag custom »

## Décision

1. **N'importe quel projet, n'importe quel langage.** Un projet peut mêler plusieurs technologies, comme Go et npm. La chaîne ne suppose ni un langage ni un nombre de langages.
2. **Plusieurs sorties pour une même construction** : les binaires, puis leur packaging en rpm, deb, image OCI, et d'autres formats à venir.
3. **Le code source du projet n'est jamais modifié par la plateforme.** Seule exception : une branche ou un tag custom (voir le fork `workspace/sample-app-sync` de la brique 01). Tout ce que la plateforme ajoute vit hors du dépôt du projet : packaging, verrous de distribution, configuration de build.

## Conséquences

### Principes de conception (à mesurer, pas encore mesurés)

- **Un prefetch par écosystème, sans pipeline propre à un langage.** Chaque écosystème déclaré par le projet donne une fermeture produite par la plateforme : `gomod`, `npm`, `pip`, `cargo`, etc., et `deb` ou `rpm` pour les dépendances de packaging. Hermeto est le candidat pour les écosystèmes applicatifs. Restent **à vérifier** dans la version épinglée : les gestionnaires qu'il couvre, et s'il en traite plusieurs en un seul appel.
- **Une règle de porte générique.** Une construction déclare N fermetures. Chacune doit venir d'une tâche de prefetch inscrite dans la liste revue, au lieu d'un nom écrit en dur.
- **Les formats de sortie consomment les fermetures.** Image, deb et rpm se construisent depuis le commit et les fermetures, jamais depuis des sources assemblées sur l'hôte.
- **Le packaging reste hors du dépôt du projet.** C'est cohérent avec la décision « packaging hors du dépôt » de la 06 (22:12:03 UTC), et avec le verrou deb placé avec `debian/` (22:20:23 UTC).

### Décisions antérieures touchées (à rouvrir avec le propriétaire, rien n'est rouvert ici)

- **D6 de la brique 03** (« fermeture produite par la plateforme ») : le principe tient, mais la règle doit passer d'une fermeture `prefetch-gomod` à N fermetures d'écosystèmes approuvés.
- **« Node reste hors de la chaîne »** (voie image, brique 04 et 08) et **« web/dist par digest »** (brique 06, 10/11/2026) : ces choix contredisent l'exigence, puisque npm doit entrer dans la chaîne.
- **S4 de la brique 06** : son découpage du 10/11/2026 (22:14 et 22:21 UTC) suppose une fermeture gomod spécifique. Il est à revoir après cet ADR.
- **Option écartée** : publier par l'hôte le `.dsc` complet de `sources.sh`. Elle ferait entrer les dépendances par l'hôte.

### Plan de sortie

Les fermetures restent des artefacts OCI ordinaires dans Zot, avec un fichier par couche. Elles ne dépendent pas de l'outil de prefetch, qui peut être remplacé écosystème par écosystème, par Hermeto ou par le vendoring natif scripté (doc 04).

**Additif du 10/11/2026, 23:40 UTC : premier prefetch deb mesuré** (brique 06, S4a, [résultats](../../poc/bricks/06-deb-sbuild/resultats/s4a-predictions.md)).
- **Mesuré** : la tâche `prefetch-deb` tourne en runc restreint, sans root ni secret. Sa sortie se limite au DNS et au port 80 public. Elle télécharge par `apt-helper` une liste épinglée, contrôlée par l'InRelease (sha256 fixé par la pipeline signée), puis par les index et par le sha256 de chaque paquet. Elle sert ici à l'image de build ; sa provenance nomme l'InRelease.
- **Non mesuré** : le refus d'un hash faux (test négatif prévu en S5) et l'usage de la tâche pour une fermeture de construction (S4b).
- **La porte reste limitée à `prefetch-gomod`**, et la règle générique à N fermetures n'est pas écrite.

**Additif du 11/11/2026, 16:20 UTC : `marked` par la plateforme pour le deb** (brique 06, [README](../../poc/bricks/06-deb-sbuild/README.md)).
- **Décision du propriétaire** (16:19:27 UTC) : « npm par la plateforme », pour le deb. Elle remplace, pour le deb, « web/dist par digest » (10/11/2026, 22:30 UTC). La voie image de la 08 garde `web/dist` par digest : la dette reste ouverte.
- **Vérifié dans le code d'Hermeto 0.64.0** : le fetch npm ne lance aucune commande externe, donc ni `node` ni `npm`. Le point « gestionnaires couverts » est donc tranché pour npm. Hermeto traite gomod et npm en un seul appel, mesuré sur l'hôte (banc nix), pas encore dans la plateforme.
- **Non mesuré** : la fermeture npm produite par une tâche de la plateforme, et la règle de porte à N fermetures.

**Additif du 11/11/2026, 16:48 UTC : choix de S4b** (brique 06, [README](../../poc/bricks/06-deb-sbuild/README.md)).
- **Décision du propriétaire** (16:42:27 UTC) : « A, N1, combinée ».
- **Écart au principe « chaque écosystème déclaré par le projet donne une fermeture »** : gomod et npm donnent une seule fermeture applicative, en un seul appel à Hermeto. Le principe devient « une fermeture par appel de prefetch », avec un ou plusieurs écosystèmes.
- **Le verrou deb est lu par l'hôte** : la liste est inscrite dans la pipeline signée au rendu, et la plateforme ne lit pas l'artefact de packaging en S4b. La confrontation de la fermeture deb au verrou est reportée à S4d.
- **Le nom `prefetch-gomod` devient trompeur** : sa version 2 produit aussi npm. Le renommage est reporté à la règle de porte générique.
- **Non mesuré** : tout ce qui précède. Les prédictions de S4b seront commitées avant toute exécution.

**Additif du 11/11/2026, 17:37 UTC : S4b mesuré** (brique 06, [résultats](../../poc/bricks/06-deb-sbuild/resultats/s4b-predictions.md)).
- **Mesuré** : une fermeture applicative gomod et npm, produite par un seul appel à Hermeto dans la plateforme (`prefetch-gomod` version 2, lockfile npm contrôlé avant Hermeto), et une fermeture deb, produite par `prefetch-deb` sur la liste du verrou. Toutes deux sont publiées par `publier-fermeture`, signées par Chains et reproductibles au digest près.
- **Le point « gestionnaires couverts » est mesuré pour npm** dans la plateforme, sans Node dans l'image d'outils.
- **Non mesuré** : la règle de porte à N fermetures, la confrontation de la fermeture deb au verrou à la construction (S4d), et le refus d'une archive altérée dans la plateforme (S5).

**Additif du 11/11/2026, 19:58 UTC : S4d1 mesuré** (brique 06, [résultats](../../poc/bricks/06-deb-sbuild/resultats/s4d-predictions.md)).
- **Mesuré** : la fermeture deb est confrontée au verrou dans la plateforme (`preparer-deb`), qui consomme deux fermetures (deb et applicative) et un artefact de packaging, tous tirés par digest et déclarés à Chains. La construction ne prend ses dépendances que dans ces fermetures, sans réseau, et rend le même deb que l'hôte et OBS.
- **Non mesuré** : la règle de porte à N fermetures (S4d2), le refus d'une archive altérée dans la plateforme (S5).

**Additif du 11/11/2026, 20:24 UTC : S4d2a mesuré** (brique 06, [résultats](../../poc/bricks/06-deb-sbuild/resultats/s4d2-predictions.md)).
- **Mesuré** : la porte de release juge une construction à plusieurs fermetures. Chaque fermeture est typée par le nom du résultat qui la déclare, et prouvée par la pipeline de prefetch de sa forme : `prefetch-deb` sans git pour le deb, `prefetch-gomod` avec le même dépôt Forgejo pour les sources. Chaque résultat attendu de la préparation est exigé.
- **Conséquence pour la règle générique** : une nouvelle forme de fermeture demande une entrée dans `_attendues` et une branche de `_forme` dans `porte.rego`. Le nom des tâches reste écrit en dur.
- **Non mesuré** : VSA et scan d'un deb (jalon séparé), le refus d'une archive altérée dans la plateforme (S5).

**Additif du 11/11/2026, 21:05 UTC : S4d3 mesuré** (brique 06, [résultats](../../poc/bricks/06-deb-sbuild/resultats/s4d3-predictions.md)).
- **Mesuré** : une seconde forme de construction s'ajoute aux déclencheurs sans toucher à ceux de la première, ni au code du rattrapage.
  - Un Trigger est sélectionné par label, avec ses propres intercepteurs.
  - Un gabarit est créé, avec les seuls paramètres `commit` et `depot`.
  - Un CronJob reprend le binaire du rattrapage, sous son propre compte.
- **Conséquence pour la règle générique** : chaque nouvelle forme apporte son gabarit, son Trigger et son CronJob. L'EventListener et `main.go` restent communs. Le CronJob doit reprendre les correctifs que la 08c pose par patch : les limites en sont un.
- **Non mesuré** : deux constructions simultanées d'un même push, VSA et scan d'un deb (jalon séparé), et le refus d'une archive altérée dans la plateforme (S5).


**Additif du 11/11/2026, 21:52 UTC : S5a mesuré** (brique 06, [résultats](../../poc/bricks/06-deb-sbuild/resultats/s5-predictions.md)).
- **Mesuré** : la construction deb refuse une archive altérée à chaque niveau.
  - Au téléchargement, `apt-helper` refuse un hash faux.
  - Dans le miroir, la tâche le revérifie, puis apt contrôle la signature de l'InRelease et le hash des paquets.
  - Dans la fermeture, la confrontation au verrou refuse un paquet modifié ou un fichier en trop.

  Sous sbuild unshare, la construction n'a aucun réseau. Hors Kata, la tâche privilégiée est refusée.
- **Conséquence pour la règle générique** : un gestionnaire dont l'outil de construction ne vérifie pas les hash (sbuild et `--extra-package`, comme les paquets natifs de yarn) doit être confronté à un verrou dans la tâche de préparation. Le tirage par digest ne suffit pas, puisqu'il accepte une fermeture cohérente mais différente.
- **Non mesuré** : le rejeu de zéro (S5b, jalon de plateforme), VSA et scan d'un deb (jalon séparé).

**Additif du 18/11/2026, 13:08 UTC : M4b de la brique 05 mesuré** (brique 05, [résultats](../../poc/bricks/05-rpm-mock/resultats/m4b-predictions.md)).
- **Mesuré** : une fermeture rpm produite par la plateforme. La tâche neuve `prefetch-rpm` (runc, sans root) prend la liste des 222 rpm du verrou, inscrite par l'hôte dans la pipeline signée, comme `prefetch-deb` en S4b. Elle contrôle chaque rpm (sha256, taille, signature de Rocky), bâtit `repodata` de façon reproductible et copie l'image de bootstrap de mock par digest.
- `publier-fermeture` est reprise sans changement. Deux PipelineRuns donnent la même fermeture au digest près. Tirée de Zot, elle est égale fichier par fichier à celle mesurée dans les pods d'essai. Chaque PipelineRun a une provenance signée par Chains, qui nomme les tâches, la liste et l'image de bootstrap.
- **Conséquence pour la règle générique** : le rpm suit le schéma du deb (liste lue par l'hôte, prefetch dans la plateforme, publication commune). Une troisième forme de fermeture demandera, d'après S4d2a, son entrée dans `_attendues` et sa branche de `_forme` dans `porte.rego`.
- **Non mesuré** : la construction rpm depuis cette fermeture dans la plateforme et sa confrontation au verrou (M4c), la porte sur une construction rpm, le refus d'une archive altérée dans la plateforme.

**Additif du 18/11/2026, 18:05 UTC : M4c de la brique 05 mesuré** (brique 05, [résultats](../../poc/bricks/05-rpm-mock/resultats/m4c-predictions.md)).
- **Mesuré** : la construction rpm suit le schéma du deb de la 06. `preparer-rpm` reprend le pas `sources` et le début du pas `assemblage` de `preparer-deb` à l'identique (journal de `prealables`) ; `construire-rpm` tourne sous Kata ; `publier-image` est la même tâche signée (`d21931f3…`) dans les provenances deb (`s4d-deb-1`) et rpm. Les deux provenances ont la même forme : pipeline, trois tâches, images des pas, commit git et trois entrées en `inputs/result` (journal de `provenance`, banc de cette étape).
- **Conséquence pour la règle générique** : une construction rpm demandera, comme le deb en S4d2, ses entrées dans `_constructions`, `_attendues` et `_appariement` de `porte.rego` avant tout déclencheur.
- **Non mesuré** : la porte sur une construction rpm ; les tests négatifs de M5.

**Additif du 18/11/2026, 19:04 UTC : M5a de la brique 05 tenu** ([détail](../../poc/bricks/05-rpm-mock/resultats/m5-predictions.md)).
- **Mesuré** : la confrontation au verrou de `construire-rpm` refuse un rpm substitué, un fichier en trop, un rpm absent et un `manifest.json` altéré. Elle laisse passer un payload altéré à en-tête intact, car le `sigmd5` qu'elle lit est stocké dans l'en-tête et n'est pas recalculé (mesure hors ligne). Ce cas est refusé plus loin, par dnf dans mock (somme de contrôle contre `primary`). Un blob altéré de l'image de bootstrap est refusé à la copie de l'image (digest).
- **Différence avec le deb** : `construire-deb` revérifie chaque sha256 de la fermeture. La voie rpm s'appuie sur `sigmd5` et sur `repodata/`, que la confrontation ne contrôle pas.
- **Non mesuré** : un payload altéré accompagné d'un `repodata/` refait ; la porte sur une construction rpm.

**Additif du 18/11/2026, 19:46 UTC : reproductibilité d'une racine rpm, banc hors ligne de M1b** ([détail](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)).
- **Mesuré** : deux `dnf --installroot` hors ligne des mêmes 222 rpm (rpm 4.16.1.3, dnf 4.14.0), à 15 s d'écart, donnent les mêmes paquets mais pas le même arbre. Dix fichiers diffèrent par leur contenu : la base rpm, l'historique et les journaux de dnf, `aux-cache` de ldconfig et `cacerts` de Java. Les mtimes de 3332 entrées sont posées pendant la transaction.
- **Différence avec le deb** : l'image sbuild de la 06 est reproductible au bit près (`749d746c`, deux passages et S5b), parce que mmdebstrap prend `SOURCE_DATE_EPOCH` (lecture du manuel en S4a de la 06). Pour la voie rpm, aucun moyen équivalent n'est mesuré.
- **Conséquence pour cet ADR** : aucune décision ne change. Construire les images rpm par la plateforme (décision « C » du 18/11/2026) demande d'abord de neutraliser ces écarts. Sinon, chaque rejeu donnera une image nouvelle, donc de nouvelles signatures.
- **Portée** : 222 rpm du buildroot de vault 9.7, rpm et dnf de l'image d'essai, sur l'hôte, hors de Kata, archivés avec le tar de l'hôte. Ce n'est ni l'outillage de M1b ni dnf de l'amorce 9.8 (note de portée du 2026-11-18T19:49:19Z).

**Additif du 18/11/2026, 20:05 UTC : second banc de M1b et sources de l'outillage** ([détail](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)).
- **Mesuré** : sur les deux arbres du premier banc, une archive aux mtimes bornées au plus grand `BUILDTIME`, sans les quatre journaux de dnf, son historique et `aux-cache`, ne diffère plus que par deux fichiers. Le premier est `rpmdb.sqlite`, où seules les étiquettes `Installtime` et `Installtid` diffèrent, avec leur table d'index. Le second est `cacerts`, où seuls l'horodatage de génération et l'empreinte finale diffèrent. La borne change aussi la mtime de 985 fichiers de `usr/include` livrés par rpm.
- **Mesuré aussi** : les 199 rpm de l'outillage du 17/11 sont servis à deux adresses figées. Les 190 de Rocky sont dans vault 9.8, avec des repomd signés identiques à ceux du 17/11. Les 9 d'EPEL sont dans `pub/archive/epel/9.8`, sans métadonnées signées.
- **Conséquence pour cet ADR** : aucune décision ne change. Tous les écarts lus viennent de l'heure de l'installation, et aucun moyen de les neutraliser n'est mesuré.
- **Portée** : ce sont un traitement de l'archive sur l'hôte et un relevé public. Ils ne disent rien de mock sans les fichiers retirés, ni de la tâche Kata, ni de la durée de conservation des archives.

**Additif du 18/11/2026, 20:17 UTC : troisième banc de M1b** ([détail](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)).
- **Mesuré** : sur l'hôte, hors ligne, deux `dnf --installroot` des mêmes 222 rpm, avec `SOURCE_DATE_EPOCH=S`, donnent la même archive octet à octet. L'archive est bornée à S et ne contient ni les journaux de dnf, ni son historique, ni `aux-cache`. S est le plus grand des `BUILDTIME` et des `FILEMTIMES`. rpm 4.16.1.3 pose alors `INSTALLTID` à S et `INSTALLTIME` à S plus le rang du paquet. p11-kit horodate `cacerts` à S.
- **Conséquence pour cet ADR** : aucune décision ne change. Une racine rpm reproductible paraît possible sans outil ajouté, mais ce n'est pas établi.
- **Portée** : il reste à mesurer un autre jour, les paquets de l'outillage et du bootstrap, le rpm de l'amorce et un miroir partiel au lieu de fichiers locaux.

**Correction du 18/11/2026, 20:20 UTC, à l'additif du troisième banc de M1b** : « `INSTALLTIME` à S plus le rang du paquet » dépasse la mesure. Le banc montre 222 valeurs consécutives, de S à S + 221, et la même suite dans les deux installations. Il ne montre pas le lien avec l'ordre de la transaction.

**Note du 18/11/2026, 20:21 UTC** : le lien avec l'ordre de la transaction est mesuré sur l'installation i3. Trier les paquets par `INSTALLTIME` redonne l'ordre des lignes « Installing » du journal de dnf. S se calcule aussi avant l'installation, par `rpm -qp` sur les fichiers rpm.

**Note du 18/11/2026, écrite à 20:50 UTC** : les listes complètes de l'outillage et du bootstrap sont retirées des bases rpm des racines archivées ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)). Deux formes restent à mesurer pour la reproductibilité : les gpg-pubkey importées par dnf, absentes du troisième banc, et le bootstrap, dont 143 entrées viennent de l'image de base. Aucune décision ne change.

**Note du 18/11/2026, écrite à 21:01 UTC, banc de l'outillage** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)) : sur un miroir partiel vérifié, deux installations de l'outillage sous SOURCE_DATE_EPOCH ne diffèrent que par `etc/machine-id`, aléatoire. Les gpg-pubkey sont fixées à S. La configuration des outils (langues installées, umask) change le contenu de la racine : les outils font partie de l'entrée de la construction. Aucune décision ne change.

**Correction du 18/11/2026, écrite à 21:03 UTC, à la note du banc de l'outillage** : « les outils font partie de l'entrée de la construction » est une hypothèse, pas une mesure. Le banc mesure des écarts de langues et de mode, mais ni l'amorce ni le umask n'ont été variés.

**Note du 18/11/2026, écrite à 21:09 UTC, outillage sans machine-id** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)) : `etc/machine-id` est écrit par le %post de systemd. Une fois ce membre exclu (machine-id exclu de l'archive), deux installations de l'outillage faites le même jour donnent la même archive. Le choix entre un fichier vide et un fichier absent n'est pas fait. Aucune décision ne change.

**Note du 18/11/2026, écrite à 21:13 UTC, lecture de l'amorce** ([lecture](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)) : l'amorce `ed654c69` est en local, contrairement à une note précédente. `%_install_langs` y vaut `en_US`, posé par `/etc/rpm/macros.image-language-conf`, contre `all` dans la racine d'outils de `99790c13`. L'hypothèse « configuration des outils » a donc une cause lisible, mais son lien avec les langues de S1 n'est pas encore mesuré. Aucune décision ne change.

**Note du 18/11/2026, écrite à 21:28 UTC, outils de l'amorce** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)) : avec les outils de l'amorce `ed654c69` sous `umask 022`, deux installations de l'outillage faites le même jour donnent la même archive (`06c289ad…`), avec les mêmes membres de langues que S1. Sur le banc, la macro `macros.image-language-conf` des outils décide des langues, et le umask décide du mode de `var/lib/dnf`. Les outils, leur umask et `SOURCE_DATE_EPOCH` font donc partie de l'entrée, sur le banc ; le pod Kata n'est pas mesuré. Aucune décision ne change.

**Note du 18/11/2026, écrite à 21:30 UTC, précision** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)) : macro de langue masquée et umask mis à part, les outils de l'amorce et ceux de `99790c13` donnent le même contenu d'archive sur le banc. Les entrées mesurées sont donc la macro `%_install_langs` des outils, le umask et `SOURCE_DATE_EPOCH` ; les valeurs à retenir reviennent à la carte de M1b. Aucune décision ne change.

**Note du 18/11/2026, écrite à 21:44 UTC, bootstrap** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md), [`m1b-boot.sh`](../../poc/bricks/05-rpm-mock/resultats/m1b-boot.sh)) : sur le banc, la base `ee90dc0e` plus les dix lignes donne deux fois la même archive le même jour, avec `SOURCE_DATE_EPOCH`, la borne S et les exclusions du banc de l'outillage. Le mode de la racine de l'archive est une entrée de plus ; sa valeur revient à la carte de M1b. Aucune décision ne change.

**Note du 18/11/2026, écrite à 21:46 UTC, correction de la note sur le bootstrap** ([corrections](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md), [`m1b-boot-modes.log`](../../poc/bricks/05-rpm-mock/resultats/m1b-boot-modes.log)) : ces conditions suffisent sur le banc. Aucun témoin ne montre qu'elles sont nécessaires, sauf 8 exclusions (journaux de dnf, historique, `aux-cache`). Aucune décision ne change.

**Note du 19/11/2026, écrite à 00:07 UTC, autre jour** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md), [`m1b-autre-jour.log`](../../poc/bricks/05-rpm-mock/resultats/m1b-autre-jour.log)) : relancés le 19/11 UTC, à 140 à 229 min des passages du 18/11, les quatre bancs redonnent les mêmes archives sur cet hôte. Ce n'est mesuré ni à 24 h, ni dans le pod Kata, ni sur un autre hôte. Aucune décision ne change.

**Note du 19/11/2026, écrite à 08:41 UTC, valeurs de la carte de M1b** ([carte](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md), [`m1b-boot-0555.log`](../../poc/bricks/05-rpm-mock/resultats/m1b-boot-0555.log)) : `etc/machine-id` est absent des images de M1b (décision du propriétaire, « Absent »). `en_US`, umask 022 et la racine en 0555 sont fixés dans la tâche. La référence du bootstrap, refaite avec la racine en 0555, est `f2652169…`. Ce n'est mesuré ni dans le pod Kata, ni sur un autre hôte. Aucune décision de l'ADR ne change.

**Note du 19/11/2026, écrite à 08:49 UTC, version de tar** ([`m1b-tar-amorce-ecart.log`](../../poc/bricks/05-rpm-mock/resultats/m1b-tar-amorce-ecart.log)) : sur un même arbre, GNU tar 1.34 et 1.35 écrivent des archives différentes. Le contenu est égal ; seuls `devmajor` et `devminor` changent dans chaque en-tête. Une couche reproductible suppose donc d'épingler aussi l'outil qui archive, et pas seulement les entrées. Aucune décision de l'ADR ne change.

**Note du 19/11/2026, écrite à 10:46 UTC, dnf dans Kata** ([carte de M1b](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md)) : dans un pod Kata, la limite de fichiers ouverts vaut 2³⁰. Faute de `/proc` dans la racine installée, rpm 4.16 boucle jusqu'à cette limite avant chaque scriptlet : `dnf --installroot` prend 5 811 s, contre 40 s sous une limite à 1 024. L'archive est la même dans les deux cas. Une tâche qui installe une racine avec rpm doit donc fixer cette limite elle-même. Aucune décision de l'ADR ne change.

**Note du 19/11/2026, écrite à 12:25 UTC, `/proc` dans la racine installée** ([carte de M1b](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md)) : monter `/proc` dans la racine avant dnf supprime aussi la boucle (40 s), mais change le contenu : 20 chemins déclarés dans `tmpfiles.d` apparaissent, absents des racines de S1. Le contenu d'une racine installée par rpm dépend donc de la présence de `/proc`, entrée implicite de la construction. Une tâche agnostique doit la fixer explicitement, comme la langue, le umask et la limite de fichiers ouverts. Aucune décision de l'ADR ne change.

**Note du 19/11/2026, écrite à 12:27 UTC** : décision du propriétaire « Limite seule ». La tâche d'installation d'une racine rpm fixe la limite de fichiers ouverts à 1 024 autour de dnf, et ne monte pas `/proc` dans la racine installée. Aucune décision de l'ADR ne change.

**Note du 19/11/2026, écrite à 12:55 UTC, langue d'installation** ([carte de M1b](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md)) : la langue installée par rpm (`%_install_langs`) vient de l'image d'outils (`en_US` dans l'amorce, `all` sans `macros.image-language-conf`). C'est une entrée implicite : pour le bootstrap, elle change 87 fichiers, et elle seule distingue l'amorce des outils de S1. La tâche peut la poser elle-même sous `env -i`, par un `.rpmmacros` dans un `HOME` à elle ; c'est mesuré. Aucune décision de l'ADR ne change.

**Note du 19/11/2026, écrite à 13:58 UTC, tâches de construction rpm** ([carte de M1b](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md)) : la transposition de S4a pour le rpm est écrite et éprouvée sans Tekton. Elle comprend un prefetch runc sans root, qui vérifie les clés, `repomd.xml` (sha256 et gpgv), les métadonnées, les rpm (`primary`, puis `rpm -K`) et la couche de base. Le constructeur, en Kata sans réseau, installe par le dnf de l'amorce et écrit un layout OCI à la main. Sur un PVC, il redonne les racines au bit près, et chaque image a le même digest sur l'hôte et dans Kata. Rien n'est signé, et aucune signature n'est prévue avant la mesure d'un autre jour.

**Note du 19/11/2026, écrite à 14:21:39 UTC, base du bootstrap vérifiée** ([carte de M1b](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md)), sur décision du propriétaire.
- La tâche `construire-racine-rpm` garde l'arrêt quand la racine diffère du sha256 fixé.
- `prefetch-racine-rpm` lit et contrôle le manifeste de base dans Zot. Il le déclare à Chains par `BASE_ARTIFACT_INPUTS`, sur la forme de `prefetch-rpm`.
- Les essais sont rejoués sous `m1bt3` : mêmes digests. Le résultat déclaré mais non écrit de l'outillage est lu dans Tekton v1.15.5, sans être mesuré dans un TaskRun.

**Note du 19/11/2026, écrite à 16:00:25 UTC, fraîcheur de l'image d'outils des tâches** ([carte de M1b](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md), [mesure](../../poc/bricks/05-rpm-mock/resultats/m1b-amorce-fraicheur.log)) : une image d'outils figée par digest garde ses failles connues. L'amorce `rockylinux:9.8` des tâches rpm (D4 a), image du 25/05/2026, a 44 paquets sur 146 en retard sur sa distribution, soit 54 errata de sécurité, dont un « Critical » (`ca-certificates`), et des retards sur openssl, glibc, python et curl. Le contenu construit n'est pas touché, puisqu'il vient du miroir fixé par la pipeline. Le risque porte sur les pods qui exécutent ces outils. Pour tout format, l'image d'outils d'une tâche doit donc avoir une **règle de fraîcheur** : soit un rafraîchissement daté, qui refait les références, soit une réserve mesurée et acceptée. Le choix reste au propriétaire.

**Note du 19/11/2026, écrite à 16:15:18 UTC, décision sur la fraîcheur de l'image d'outils des tâches rpm** ([carte de M1b](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md)) : décision du propriétaire « (a) Figée ». Pour la première signature, l'amorce `rockylinux:9.8` reste figée par digest, en réserve mesurée et acceptée. La règle de fraîcheur demandée par la note précédente prend donc, pour ce format, la forme d'une réserve. Elle s'appuie sur les gardes mesurées (RZ, PX), sur une construction sans réseau et sur un contenu tiré du miroir fixé. Une exécution de code dans le pod de prefetch n'est pas couverte par ces mesures.

**Additif du 20/11/2026, écrit à 09:23 UTC : M1b de la brique 05 mesuré** (brique 05, [carte](../../poc/bricks/05-rpm-mock/resultats/m1b-carte.md)).
- **Mesuré** : les deux images d'outillage rpm (`mock-rocky9`, `rocky9-bootstrap`) sont construites par la plateforme, sur le schéma S4a de la 06 (décision « C »).
  - Le prefetch vérifie tout ce qu'il tire : sha256 fixés dans la pipeline signée, signature de `repomd.xml` par `gpgv`, puis `rpm -K` sur 199 et 10 rpm.
  - Le constructeur, hors ligne, installe la racine avec une époque fixée et l'archive par un `tar` borné. Il s'arrête si la racine diffère du sha256 fixé, puis écrit un layout OCI sans date.
  - `publier-image` est reprise sans changement.
  - Deux PipelineRuns par image donnent le même digest : `70f8c412…` et `6de899ac…`. C'est aussi celui du banc hors ligne et de la mesure d'un autre jour.
  - La provenance signée par Chains nomme la pipeline, les trois tâches, l'amorce et, pour le bootstrap, sa base.
- **Conséquence pour la règle générique** : un outillage de construction (image de builder) suit le même chemin qu'un artefact. Il passe par un prefetch vérifié, une construction sans réseau, une publication commune et une provenance. La reproductibilité d'une racine rpm demande une époque fixée et un `tar` borné, la limite de fichiers ouverts (dnf de Rocky dans Kata) et la langue posée par la tâche.
- **Réserves** :
  - l'amorce est figée par digest, en retard sur Rocky 9.8 ;
  - un seul nœud et un seul hôte ;
  - le prefetch est ouvert à toute adresse publique en 443 ;
  - l'outillage ne déclare pas sa base.
- **Non mesuré** :
  - l'usage de ces images par la construction rpm (la cascade M4a à M4c refaite, avant le rejeu M5b) ;
  - leur jugement par la porte.

**Additif du 20/11/2026, écrit à 09:45 UTC : premier usage des images de M1b** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)). Le verrou de la construction rpm a été refait hors de la plateforme, avec l'outillage et le bootstrap construits par la plateforme (`m1b-verrou.sh`, le 20/11/2026 de 09:42:35 à 09:44:05 UTC).
- **Mesuré** :
  - l'outillage `70f8c412…` démarre sous Kata ;
  - un pod tire le bootstrap `6de899ac…` anonymement dans Zot ;
  - mock le prend comme prêt ;
  - le buildroot résolu est identique à celui de M4a (222 rpm, champ par champ).

  Seule la référence du bootstrap change dans le verrou : image, digest du manifeste, configuration et `image_digest`.
- **Conséquence pour la règle générique** : remplacer l'image de builder par celle de la plateforme ne change pas les entrées résolues de la construction. Elle change la référence du bootstrap, que le verrou porte et que la construction hermétique contrôle.
- **Non mesuré** : la construction hermétique avec ce verrou (M4b et M4c refaits) et le jugement par la porte.

**Additif du 20/11/2026, écrit à 10:12 UTC : artefact de packaging republié** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)). L'artefact qui porte la spec et le verrou a été republié avec le verrou neuf, sous un tag neuf du même dépôt (`m1b-artefact.sh`, le 20/11/2026 à 10:11:50 UTC).
- **Mesuré** :
  - le manifeste ne diffère de l'ancien que par le digest et la taille de la couche du verrou ;
  - le digest est calculé hors ligne puis retrouvé dans Zot (`333b7322…`) ;
  - le tag de M4a reste en place.
- **Conséquence pour la règle générique** : changer d'image de builder change un artefact d'entrée versionné (le verrou), jamais la recette. Les consommateurs le citent par digest. L'ancien et le nouveau coexistent dans le registre.
- **Non mesuré** : les bundles de tâches qui citent l'outillage neuf, et la construction hermétique avec cet artefact (M4b et M4c refaits).

**Additif du 20/11/2026, écrit à 12:50 UTC : M4b refait tenu** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)). La fermeture rpm de sample-app est reproduite par la plateforme avec l'outillage et le bootstrap construits par la plateforme (M1b). Script frère `m1b-fermeture.sh`, le 20/11/2026 de 11:17 à 12:49 UTC.
- **Mesuré** :
  - la pipeline signée ne diffère de celle de M4b que par la référence de la tâche de prefetch et par celle du bootstrap ;
  - deux PipelineRuns publient la même fermeture, `09838980…`. Ce digest avait été calculé à sec depuis le manifeste de M4b, avant tout lancement ;
  - la fermeture tirée est égale à l'arbre d'un pod d'essai : les mêmes 222 rpm et le même `repomd.xml` qu'en M4b, avec un autre dossier de bootstrap ;
  - la provenance de Chains cite les références de la cascade.
- **Conséquence pour la règle générique** : changer d'images de builder change l'empreinte de la fermeture des dépendances, et seulement elle : la seule partie qui diffère est l'image de bootstrap qu'elle embarque. Les deux fermetures coexistent par digest dans le même dépôt (décision du propriétaire « Même dépôt, par digest »).
- **Non mesuré** : la construction hermétique avec cette fermeture (M4c refait), le contrôle de `image_digest` du bootstrap neuf, et le jugement par la porte.

**Additif du 20/11/2026, écrit à 13:53 UTC : M4c refait tenu** ([résultat](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)). Script frère `m1b-construction.sh`, le 20/11/2026 de 13:14 à 13:52 UTC. Décision du propriétaire « Même dépôt » pour l'artefact.
- **Mesuré** :
  - avec l'outillage, le bootstrap, le verrou et la fermeture construits par la plateforme, la construction hermétique sous Kata redonne à l'octet le rpm de M3 et l'artefact de M4c (`07b7bd6f…`) : à l'essai, puis dans deux PipelineRuns ;
  - mock contrôle l'`image_digest` du bootstrap. Avec une valeur fausse d'un caractère, il s'arrête (rc 90) et donne le digest calculé, égal au verrou ;
  - les provenances des PipelineRuns refaits citent les références de la cascade, et s'ajoutent à celles de M4c sur le même sujet (8 enveloppes).
- **Conséquence pour la règle générique** : changer d'images de builder change la fermeture des dépendances, pas l'artefact construit. Un même artefact peut donc porter des provenances de chaînes différentes. D'après une lecture de `porte.rego`, non mesurée, la porte les juge ensemble (`some task in lib.tasks_from_pipelinerun`, sur toutes les provenances de PipelineRun du sujet). Une vérification qui veut isoler une chaîne doit passer par l'uid de l'invocation.
- **Non mesuré** : le jugement par la porte (ConfigMap `porte` encore en retard sur `taches.yml`) et le rejeu M5b.

**Additif du 20/11/2026, écrit à 2026-11-20T14:40:14Z UTC : R1 à R8 rejoués sur le bundle de la cascade de M1b** ([détail](../../poc/bricks/05-rpm-mock/resultats/m1b-predictions.md)).
- **Mesuré** : avec `construire-rpm@ca03f189…`, les entrées de la pipeline `sample-app-rpm@7d361cb1…` et le bootstrap de M1b, les altérations de M5a sont refusées par les mêmes barrières :
  - R1, R2, R3 et R5 par la confrontation au verrou ;
  - R4 par dnf ;
  - R6 par podman, qui vérifie à la copie le digest de la couche, désormais non compressée.

  Le témoin redonne le rpm de M3 et l'artefact `07b7bd6f…`.
- **Conséquence pour la règle générique** : changer d'images de builder ne change ni l'artefact ni les barrières mesurées. La cascade avant M5b est terminée.

**Précision de portée du 20/11/2026, écrite à 2026-11-20T14:42:23Z UTC** : l'additif précédent généralise un seul changement mesuré, des images d'essai aux images de M1b. Pour ce changement, l'artefact et les barrières mesurées sont restés les mêmes. Ce n'est pas une règle prouvée pour tout changement d'images de builder.

**Additif du 20/11/2026, écrit à 2026-11-20T16:28:59Z UTC : reproductibilité des bundles Tekton** ([détail](../../poc/bricks/05-rpm-mock/resultats/m5b-carte.md)).
- **Mesuré** sur un registre crane local, sans Zot : les 9 signatures versionnées de la 05, poussées par `bundle` (`commun.sh`), redonnent les digests de la liste revue, quel que soit le tag.
- **Mesuré** : le digest dépend du fuseau de l'hôte. tkn 0.46.2 écrit la date de création, l'époque 0, en heure locale. Sous `TZ=UTC`, les 9 digests changent.
- **Conséquence** : un bundle n'est reproductible qu'à fichier signé, version de tkn et fuseau égaux, avec `SOURCE_DATE_EPOCH` absente. Ce n'est mesuré ni dans Zot ni à l'admission.

**Précision du 20/11/2026, écrite à 2026-11-20T16:32:13Z UTC** : dans l'additif précédent, « version de tkn » n'est pas mesuré. La mesure est faite avec tkn 0.46.2 seulement. Un troisième passage, sous `TZ=Europe/Paris` posée, redonne les 9 digests de la liste revue.

**Suite du 20/11/2026, écrite à 2026-11-20T16:49:06Z UTC** : le remède est porté par l'étape de republication de la 05, [`m5b-republier.sh`](../../poc/bricks/05-rpm-mock/m5b-republier.sh). Elle exporte `TZ=Europe/Paris`, contrôle le décalage de l'époque 0, retire `SOURCE_DATE_EPOCH` et s'arrête au premier digest différent. Son banc, sur un registre local, redonne les 5 digests de la liste revue. `bundle` (`commun.sh`) reste inchangée : fixer `TZ` pour toute la plateforme est une décision ouverte.

**Précision du 20/11/2026, écrite à 2026-11-20T16:53:29Z UTC** : dans la suite précédente, « les 5 digests de la liste revue » se lit « les 5 digests attendus ». 3 sont des références de la liste revue (les tâches), et 2 sont les lignes `PIPELINE_REF` des scripts de mesure (les pipelines).

**Suite du 20/11/2026, écrite à 2026-11-20T17:50:11Z UTC** : le chemin du rejeu de la 05 est écrit, [`m5b-rejeu.sh`](../../poc/bricks/05-rpm-mock/m5b-rejeu.sh).
- Il réutilise les scripts de mesure sans les modifier, et retire les gardes qui renvoient à l'histoire (tags `m4a`, `m4b`, `m4c`, fermeture et artefact de M4b et M4c).
- Les pipelines rpm sont lues par digest. La fermeture `09838980…` et l'artefact de packaging `333b7322…`, cités par la pipeline signée, sont exigés à leur digest. L'artefact rpm est relevé seulement.
- Son banc sans cluster passe (103 OK).
- Le bloc de `rejeu.sh` reste à écrire.

**Précision du 20/11/2026, écrite à 2026-11-20T17:59:45Z UTC** : `vm.sh detruire` efface le dossier de travail de l'hôte.
- `m5b-rejeu.sh` copie donc avant le démontage les entrées de l'hôte que ses étapes lisent : le rendu des builders, la mesure d'un autre jour et le layout de M4a.
- Il rejoue aussi trois gardes de sûreté de la construction rpm : témoins réseau, construction hermétique, aucune URL.
- Le banc passe à 115 OK. Le bloc 05 de `rejeu.sh` est écrit, et pas encore rejoué.

**Additif du 24/11/2026, écrit à 2026-11-24T18:12:17Z UTC** : la brique 05 est close, seuil atteint avec réserves (décision du propriétaire « Avec ses réserves »). La voie rpm (mock en `--isolation=simple` dans Kata, amorce figée par digest, verrou de 222 rpm, fermeture servie par Zot) est reconstruite au bit près sur une plateforme recréée de zéro (M5b). Les réserves sont listées dans le [README de la 05](../../poc/bricks/05-rpm-mock/README.md) ; celles qui touchent cette ADR sont l'amorce figée, la barrière réseau unique et `TZ` laissé à l'hôte.

**Additif du 26/11/2026, écrit à 2026-11-26T20:05:55Z : variante Go amont de l'image sbuild (brique 07d, étape 5)** ([détail](../../poc/bricks/07d-deb-go126/resultats/pipeline-go-predictions.md)).
- **Mesuré** : la pipeline de la plateforme publie `sbuild-debian13@627a3614…`, digest égal à celui prédit par un pod d'essai indépendant (étape 4). La racine et le chroot de mmdebstrap sont identiques à ceux de la 06 ; Go amont est ajouté au chroot par `tar -r` à options fixées (propriétaires 0/0, tri, `--mtime=@0`).
- **Conséquence pour cet ADR** : aucune décision ne change. Ajouter un outillage hors paquet (une archive amont tirée par digest et déclarée à Chains) garde la reproductibilité au bit près de la voie deb.
- **Portée** : un seul passage par la pipeline, comparé à une prédiction ; l'image n'a pas encore servi à construire un deb (étape 6).


**Additif du 26/11/2026, écrit à 2026-11-26T21:14:58Z : deb sur l'image Go amont (brique 07d, étape 6, en cours)** ([détail](../../poc/bricks/07d-deb-go126/resultats/fermeture-go-predictions.md)).
- **Mesuré** : la fermeture deb à 158 paquets, publiée deux fois par la pipeline de la plateforme (`e47f8719…`), est égale à celle
  prédite sur l'hôte en repoussant la fermeture en service sans les 4 paquets Go (témoin : `bb7599a2` reproduit). Dans un pod
  d'essai, `construire-deb` (seule l'image change) produit sur `627a3614` un binaire identique au banc.
- **Conséquence pour cet ADR** : aucune décision ne change. Changer de compilateur dans la voie deb ne touche que la liste de la
  fermeture, le packaging et l'image de la tâche ; les gabarits de la 06 servent tels quels.
- **Portée** : la construction par la pipeline et la porte restent à faire.

**Additif du 26/11/2026, écrit à 2026-11-26T21:53:54Z : deb sur l'image Go amont construit par la plateforme (brique 07d, étape 6, faite)** ([détail](../../poc/bricks/07d-deb-go126/resultats/construction-go-predictions.md)).
- **Mesuré** : deux PipelineRuns de `sample-app-deb` (gabarit de la 06, trois valeurs changées) publient `734e2abd…`, égal au digest
  prédit par un pod d'essai ; la provenance nomme la fermeture à 158, le packaging corrigé et l'image Go amont ; la porte applique
  les cinq règles du PoC sans violation.
- **Conséquence pour cet ADR** : aucune décision ne change. Le changement de compilateur traverse la voie deb sans toucher aux
  gabarits ni aux règles de la porte ; seule la liste revue reçoit la tâche re-signée.

**Additif du 27/11/2026, écrit à 2026-11-27T08:59:13Z : déclencheurs du deb portés sur la pipeline de la 07d (brique 07d, étape 7)** ([prédictions](../../poc/bricks/07d-deb-go126/resultats/declencheurs-go-predictions.md), [journal](../../poc/bricks/07d-deb-go126/resultats/declencheurs-go-reconstruire.log)).
- **Mesuré** : changer la pipeline d'une forme en service ne touche qu'une ligne, la valeur du bundle dans son gabarit. Le Trigger,
  le CronJob, `main.go` et les droits restent inchangés. Le rattrapage a reconstruit le deb depuis ce gabarit (`734e2abd`, spec
  égale à celle du PipelineRun manuel `s6-07d-deb-1`). Le rattrapage a lu le gabarit neuf sans
  redémarrage ; pour l'EventListener, ce n'est pas mesuré.
- **Conséquence pour la règle générique** : reconstruire un commit déjà construit demande de purger son PipelineRun, car le nom
  dérivé du commit sert d'anti-rejeu. La purge doit se faire CronJob suspendu, sinon le rattrapage peut recréer le PipelineRun
  pendant qu'il en reste des TaskRuns.
- **Non mesuré** : le chemin du webhook après la bascule (admis à blanc seulement) ; la porte sur la provenance du rattrapage.

**Additif du 29/12/2026, 16:40 UTC : la mise en œuvre commence par la brique 21** ([README](../../poc/bricks/21-applications/README.md)).
- **Décisions du propriétaire** : la déclaration d'une application vit dans un fichier de ce dépôt, appliqué par les scripts (14:18:29 UTC) ; la recette vit dans une tâche signée par application, choix à rouvrir à la deuxième application (15:49:50 UTC) ; première application : caddy, en image (16:35:48 UTC). Le statut de cet ADR ne change pas.
- **Mesuré sur l'hôte, au niveau des règles de la porte seulement** ([journal](../../poc/bricks/21-applications/resultats/choix2-porte.log)) : une seconde tâche `construire-image` est admise si elle est inscrite dans la liste revue, refusée sinon. La porte ne distingue pas les recettes approuvées : la source de caddy avec la recette de `sample-app` ne reçoit aucun refus, et l'inverse non plus.
- **Conséquence pour la règle générique** : elle devra aussi lier la recette à l'application jugée.
- **Non mesuré** : la construction de caddy, la porte sur une vraie image de caddy, son rejeu, et le coût d'une deuxième application.

**Additif du 29/12/2026, 16:48 UTC : première application réelle construite sur l'hôte** ([journal](../../poc/bricks/21-applications/resultats/caddy-construire.log)).
- **Mesuré** : caddy v2.11.9, sources non modifiées, donne deux fois la même image au bit près, sans réseau, depuis une fermeture `gomod` et l'image de build de la plateforme. La recette vit hors du dépôt de l'amont.
- **Conséquence pour la règle générique** : la version doit être un paramètre donné par la pipeline signée. Inscrite dans la recette, elle obligerait à signer une tâche par version de chaque application.
- **Non mesuré** : la même construction dans la plateforme, avec BuildKit v0.34.1 et sous Kata.

**Additif du 29/12/2026, 17:00 UTC : la version de l'application doit être visible au scan** ([essais](../../poc/bricks/21-applications/resultats/caddy-version-scan.log), [effet](../../poc/bricks/21-applications/resultats/caddy-grype.log)).
- **Mesuré** : un binaire Go construit depuis ses sources, sans version inscrite, sort `UNKNOWN` de Syft. Pour caddy v2.4.0, 15 avis seraient restés invisibles.
- **Conséquence pour la règle générique** : chaque recette doit rendre la version de l'application lisible dans le SBOM, et un contrôle doit le vérifier avant signature. L'image de caddy de l'additif précédent est remplacée par `df740531`, aussi reproductible ([passage 3](../../poc/bricks/21-applications/resultats/caddy-construire-passage3.log)).
- **Non mesuré** : les autres langages.

**Additif du 29/12/2026, 21:04 UTC : tâches de caddy préparées, non signées** ([note](../../poc/bricks/21-applications/README.md)).
- **Décision du propriétaire** (20:53:24 UTC) : la version est inscrite dans la recette de chaque application, à titre provisoire, à rouvrir à la deuxième application.
- **Mesuré sur l'hôte** : la tâche qui prend les sources refuse une version dont le tag n'est pas posé sur le commit construit ([journal](../../poc/bricks/21-applications/resultats/caddy-taches-sources-passage4.log)). Cette tâche ne nomme pas caddy ; seule la tâche de construction porte la recette.
- **Non mesuré** : les mêmes tâches dans la plateforme.

**Additif du 29/12/2026, 22:12 UTC : tâches de caddy essayées dans la plateforme** ([journal](../../poc/bricks/21-applications/resultats/caddy-plateforme-essai-passage3.log)).
- **Mesuré, en pods d'essai** : sous Kata et sans réseau, avec BuildKit v0.34.1, caddy donne la même image que sur l'hôte. Ses dépendances, téléchargées par la plateforme, sont identiques fichier par fichier.
- **Conséquence pour la règle générique** : les tailles de mémoire dépendent de l'application. Kata ne respecte pas la taille déclarée d'un dossier en mémoire ; la tâche doit la fixer et la relire elle-même.
- **Non mesuré** : la construction par une pipeline signée, la porte et le rejeu.

**Additif du 29/12/2026, 22:50 UTC : première application déclarée construite par la plateforme** ([journal](../../poc/bricks/21-applications/resultats/caddy-plateforme-construire.log)).
- **Mesuré** : caddy, projet tiers au code non modifié, est construit par une pipeline signée. L'image est celle de l'hôte, sa provenance est signée et horodatée.
- **Mesuré sur l'hôte, règles seules** : la porte refuse cette provenance tant que les deux tâches ne sont pas inscrites, et ne la refuse plus ensuite ([journal](../../poc/bricks/21-applications/resultats/caddy-porte.log)).
- **Non mesuré** : scan, rejeu, VSA et porte réelle. L'ADR reste Proposé.

**Additif du 29/12/2026, 23:15 UTC : rejeu de caddy préparé sur l'hôte** ([journal](../../poc/bricks/21-applications/resultats/caddy-rejeu-banc-rebuild.log)).
- **Mesuré sur l'hôte** : avec le Go officiel et une autre image de build, la recette signée redonne la même image. Une source modifiée donne une autre image.
- **Conséquence pour la règle générique** : les outils du rejeu sont propres à chaque application. Ceux de caddy sont générés par remplacements depuis ceux de `sample-app` ; une deuxième application en demanderait d'autres. À traiter quand le choix 2 sera rouvert.
- **Non mesuré** : le rejeu dans le domaine indépendant, le scan, la VSA et la porte réelle. L'ADR reste Proposé.

**Additif du 30/12/2026, 09:20 UTC : rejeu de caddy répété dans le domaine indépendant** ([journal](../../poc/bricks/21-applications/resultats/caddy-rv-repetition.log)).
- **Mesuré dans la VM de rejeu** : signatures et horodatage de la provenance de caddy vérifiés, sources tirées de Forgejo, même image au bit près que celle de la plateforme.
- **Ne compte pas comme rejeu** : le lien réseau était établi et les 24 h n'étaient pas écoulées. La décision a été refusée pour ces motifs, comme prévu.
- **Non mesuré** : le rejeu lien coupé, le scan, la VSA et la porte réelle. L'ADR reste Proposé.

**Additif du 30/12/2026, 12:36 UTC : tâches de caddy inscrites dans la liste revue du dépôt** ([journal](../../poc/bricks/21-applications/resultats/caddy-liste-inscrire-appliquer.log)).
- La porte acceptera ces deux tâches dans toute provenance, sans distinguer les applications : le lien entre une image et sa source passe par la déclaration seule.
- **Pas encore vrai dans le cluster**, qui garde la liste précédente. L'ADR reste Proposé.

**Additif du 30/12/2026, 12:55 UTC : première application déclarée** ([journal](../../poc/bricks/21-applications/resultats/caddy-declaration-apres.log)).
- **Mesuré sur l'hôte** : la déclaration de caddy est conforme, et la provenance signée porte la même source et la même tâche de construction.
- **Ce qui manque** : elle a été écrite après la construction, et le script de lancement ne la lit pas. Rien n'impose donc encore de construire depuis une déclaration ; la porte peut seulement comparer après coup. L'ADR reste Proposé.

**Additif du 30/12/2026, 13:34 UTC : le lancement lit la déclaration** ([banc](../../poc/bricks/21-applications/resultats/caddy-lanceur-banc-passage3.log)).
- **Décidé** par le propriétaire (« Oui », verbatim, 2026-12-30T13:28:55Z) : caddy sera reconstruit depuis sa déclaration.
- **Mesuré sur l'hôte** : le script de lancement prend le dépôt et le commit dans la déclaration enregistrée. Il refuse une déclaration absente, non enregistrée, ou dont la recette n'est pas celle de la pipeline signée.
- **Limite** : c'est une discipline du script, pas une règle de la plateforme. La provenance ne cite pas la déclaration. **Non fait** : la construction. L'ADR reste Proposé.

**Additif du 30/12/2026, 16:49 UTC : caddy reconstruit depuis sa déclaration, liste posée** ([construction](../../poc/bricks/21-applications/resultats/caddy-plateforme-construire-passage2.log), [pose](../../poc/bricks/21-applications/resultats/caddy-pose-pose.log)).
- **Mesuré dans la plateforme** : construction lancée depuis la déclaration, enregistrée avant ; même image qu'à la première construction.
- **Mesuré à la vraie porte** : avec la liste posée et la source déclarée, plus aucune violation des règles de provenance pour caddy. La porte le refuse encore, faute de scan et de VSA.
- **Limite inchangée** : la provenance ne cite pas la déclaration. **Non fait** : le rejeu compté, le scan, la VSA et le refus d'une autre source par la vraie porte. L'ADR reste Proposé.

**Additif du 30/12/2026, 22:01 UTC : caddy rejoué dans le domaine indépendant, attestation signée** ([rejeu](../../poc/bricks/21-applications/resultats/caddy-rv-rebuild.log), [signature](../../poc/bricks/21-applications/resultats/caddy-rv-vsa.log)).
- **Mesuré dans la VM de rejeu** : réseau coupé, un projet tiers au code non modifié redonne la même image au bit près que la plateforme.
- **Dérogation** : 23 h 07 min après la construction, et non 24 h, sur décision du propriétaire pour cette image. La règle du projet ne change pas.
- **Non fait** : la publication de l'attestation, le scan, et la vraie porte avec son refus d'une autre source. L'ADR reste Proposé.

**Additif du 30/12/2026, 22:36 UTC : caddy admis par la vraie porte, refusé pour une autre source** ([admission](../../poc/bricks/21-applications/resultats/caddy-rv-porte-porte.log), [refus](../../poc/bricks/21-applications/resultats/caddy-rv-porte-refus.log)).
- **Mesuré dans le cluster** : un projet tiers, au code non modifié, passe tous les contrôles de la porte (politique, horodatage, attestation de rejeu, scan). La même image est refusée si la source attendue est un autre dépôt ou un autre commit.
- **Limite** : la porte reçoit la source déclarée d'un script. La provenance ne cite pas la déclaration. Le refus a été obtenu en changeant la source attendue ; aucune image n'a été construite depuis une autre source.
- **Non fait** : construire la source de caddy avec la recette d'une autre application, scan planifié, rpm et deb. L'ADR reste Proposé.

**Additif du 30/12/2026, 22:46 UTC : la porte ne lie pas la recette à l'application** ([journal](../../poc/bricks/21-applications/resultats/choix2-recette-passage2.log)).
- **Mesuré sur l'hôte** : la source de caddy construite avec la recette de `sample-app` donne une image inutilisable, sans erreur de construction. Les règles de la porte, jouées sur une provenance artificielle, ne refusent rien.
- **Conséquence** : une recette par application, dans une tâche signée, ne suffit pas à garantir que la bonne recette a servi. Il y faudrait une règle qui compare la recette à la déclaration.
- **Non fait** : l'essai dans la plateforme. L'ADR reste Proposé.
