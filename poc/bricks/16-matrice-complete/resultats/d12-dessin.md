# Brique 16, Debian 12 : dessin à sec des variantes de tâches bookworm

Écrit le 07/12/2026 sur le « continue » du propriétaire (2026-12-07T10:13:21Z), qui ne vaut que la préparation à sec. **Lecture locale seulement** : dépôt, résultats archivés, cache de l'hôte. Aucune requête externe, aucun ssh, aucun `kubectl`, aucune lecture du vrai Zot. Direction relue par le conseiller avant l'écriture ; dessin relu après `8989169b`, puis retouché (voir la note en fin de fichier).

Il fait suite au [cadrage](d12-cadrage.md) et au [relevé de bookworm](d12-releve-predictions.md). Il ne lance rien : chaque jalon ci-dessous aura ses prédictions commitées et son propre accord.

## Lectures faites pour ce dessin

| Lecture | Ce qu'elle dit | Source |
|---|---|---|
| Tâches signées en service | `prefetch-deb` ne nomme la suite qu'aux lignes 69, 71, 73, 74, 75 et 88 ; `construire-deb` aux lignes 12 (image) et 68 (`--chroot`, `--dist`) ; `construire-builder` bâtit **la racine et le chroot depuis le même miroir trixie** (lignes 77 à 81, 112, 113, 124, 147, 148) | [`prefetch-deb.signee.yaml`](../auto-amorcage/taches/prefetch-deb.signee.yaml), [`construire-builder.signee.yaml`](../auto-amorcage/taches/construire-builder.signee.yaml), [`construire-deb.signee.yaml`](../../07d-deb-go126/deb/construire-deb.signee.yaml) |
| Pipeline `sample-app-deb` | `preparer-deb` (`588617b8`) prend fermeture, sources et packaging par digest, sans nommer la suite ; publication sous `builds/sample-app-deb` (ligne 67) | [`sample-app-deb-4.signee.yaml`](../../07d-deb-go126/deb/sample-app-deb-4.signee.yaml), lignes 21 à 67 |
| Porte | reconnaît les tâches par leur **nom** et leur bundle épinglé dans `taches.yml` : `construire-deb` (ligne 55), `prefetch-deb` (ligne 187), appariement `construire-deb` / `preparer-deb` (ligne 214) ; fermeture reconnue par le préfixe `builds/fermetures/` (ligne 164) | [`porte.rego`](../../08-trust-plane/politique/porte/porte.rego) |
| Zot | `builds/**` : `poc-ecriture` et `poc-build` ont `create` et `update` (lignes 81 à 95) ; un nouveau nom sous `builds/builders/` est donc couvert | [`zot.json`](../../08-trust-plane/stockage/zot.json) |
| Dépôt apt signé de la 09 | dans le script en service lu, un dépôt signé par deb : un seul deb (lignes 43, 44 et 48), pool `pool/main/s/sample-app`, suite `poc` (ligne 91) | [`openpgp-go-4.sh`](../../07d-deb-go126/openpgp-go-4.sh) |
| 07a | le CronJob `scan-sample-app-deb` vise **un** digest (commentaire de `g7-etat.sh`, ligne 35) ; scans et VSA rangés en référents par digest sous `builds/scan/sample-app-deb` et `builds/vsa/sample-app-deb` (lignes 74 à 78) | [`g7-etat.sh`](../../07a-sbom-grype/g7-etat.sh) |
| Épingle de Go amont | `go-sha256` de la pipeline signée du constructeur = `9849f4e0…` (lignes 239 et 475), égal au sha256 de l'archive en cache | [`builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml) |
| 20 | `recalcul.py` : produits fixés (ligne 41), **4 sujets attendus** (ligne 56), comparés à la ligne 331 ; au dernier seuil archivé (`e5-seuil-8.log`, 26/11, lignes 138 à 141) : 2 images, 1 deb (`60f25f5c`), 1 rpm ; état de Zot depuis le rejeu de zéro du 01/12 non relu ; l'exportateur reçoit la même liste par `kpi.service` (ligne 17) et `exportateur-zot.sh` (ligne 29) et étiquette ses séries par dépôt et digest (`tableau_temoins.py`, ligne 15) ; `releve-zot.sh` classe `builds/sample-app-deb` en produit, tout autre nom sous `builds/` en « autre » (lignes 29 à 35) ; alertes déployées : `KpiPassageEnRetard` et `KpiSignatureRefusee` seulement (`alertes-kpi.patch`, lignes 82 à 92). Lu dans le dépôt ; `kpi.service` en service non relu | [`recalcul.py`](../../20-kpi/recalcul.py), [`releve-zot.sh`](../../20-kpi/releve-zot.sh) |
| 08c | dans l'espace `builds`, seules les tâches `prefetch-*` sortent vers les adresses publiques (`builds-sans-internet`, `egressDeny` pour toute autre tâche) ; `prefetch-deb-sortie` ouvre le port 80 aux pods étiquetés `tekton.dev/task: prefetch-deb`. Les règles Kyverno du durcissement ne disent rien des pods privilégiés ; l'admission de sécurité des pods (PSA) de l'espace n'est pas lue. **Lu dans le dépôt, état en service non relu** (le cluster est configuré par une autre session) |
| 19b | Alloy collecte les journaux de **tous** les pods (`/var/log/pods/*/*/*.log`, étiquettes `espace`, `pod`, `conteneur`) ; l'audit de Zot a sa propre collecte. Les builds restent donc consultables dans Grafana quel que soit le dépôt de publication | [`pods.alloy`](../../19b-journalisation/config/alloy/noeud/pods.alloy), lignes 1 à 22 ; [`audit-zot.alloy`](../../19b-journalisation/config/alloy/stockage/audit-zot.alloy) | [`builds-sans-internet.yaml`](../../08c-durcissement/politiques/cilium-sortie/builds-sans-internet.yaml), [`prefetch-deb-sortie.yaml`](../../08c-durcissement/politiques/cilium-sortie/prefetch-deb-sortie.yaml), [`durcissement.yaml`](../../08c-durcissement/politiques/kyverno/durcissement.yaml) |
| `build.mjs` | n'emploie que `node:fs`, `node:path`, `createRequire` de `node:module` et `import.meta.url` ; `marked` est copié, jamais exécuté | [`build.mjs`](../../../sample-app/web/build.mjs), lignes 3 à 15 |

**Lectures ad hoc, non archivées en journal** (commandes locales, heures de `date -u` de la même commande) :

- **Go amont statique** (10:15:28Z) : `go`, `compile` et `link` extraits de l'archive en cache (`9849f4e0…`) n'ont ni interpréteur ELF ni bibliothèque `NEEDED` (`readelf -l` et `-d`). Ils ne dépendent donc pas de la glibc de bookworm. Dossier d'extraction effacé.
- **Clés apt de la graine** (10:18:50Z) : la couche racine `999a0ae4` de la graine porte, sous `etc/apt/trusted.gpg.d/`, les trois signataires de l'`InRelease` de bookworm : `B8B80B5B…` (bookworm automatic), `04B54C3C…` (trixie automatic) et `4D64FEC1…` (bookworm stable, la clé « release 12 »). Empreintes primaires relevées par `gpg --show-keys` dans un dossier jetable, effacé. **L'inconnue 2 du cadrage est donc levée pour l'apt extérieur de mmdebstrap.** Dans la plateforme, l'ancre reste le sha256 de l'`InRelease` fixé par la pipeline signée.
- **mmdebstrap 1.5.7 de la graine** (10:18:56Z) : il a `--simulate` (alias `--dry-run`), qui initialise le cache d'apt sans rien télécharger ni installer. Deux limites écrites dans le script (lignes 5811 à 5818 et 7894 à 7902) : en simulation, apt peut refuser une sélection que l'installation réelle accepte, et aucun crochet ne s'exécute.
- **`/usr` fusionné** (10:25:54Z et 10:26:05Z) : selon le manuel de mmdebstrap 1.5.7 (lignes 9021 à 9059), `--merged-usr` est sans effet ; à partir de bookworm, `/usr` est fusionné par le paquet `usrmerge`, ou par le crochet `merged-usr`, qui installe `usr-is-merged`. Dans l'index de bookworm en cache (intègre au relevé), `init-system-helpers` dépend de `usrmerge | usr-is-merged`, et `usrmerge` (37~deb12u1) tire `perl:any` et `libfile-find-rule-perl`. **La liste du chroot dépend donc du crochet choisi** : à fixer dans les prédictions de L1.

Go amont et nodejs 18.20.4 dans un chroot bookworm : **lus, non mesurés**.

## Ce qui n'est pas une question

### Les noms des tâches sont gardés

`porte.rego` s'accroche aux noms `prefetch-deb`, `construire-deb` et `preparer-deb`. Or la porte reste hors de cette brique. Les variantes gardent donc les noms et s'ajoutent sous les **mêmes clés de bundle** de `taches.yml`, comme C2 l'a fait.

**Limite** : la porte ne distingue pas la suite. Une tâche bookworm admise par sa liste l'est au même titre qu'une tâche trixie, et la porte ne vérifie pas qu'un deb « bookworm » a bien été construit dans un chroot bookworm. Seuls le nom et le digest du bundle sont jugés.

### Des copies figées de la suite, pas un paramètre

Chaque variante est une copie de la tâche en service, où seule la suite change, sur le modèle de C2. Les **noms des pipelines** sont gardés aussi, comme en C3 ; leur effet sur les lecteurs de la 20 n'est pas lu. Un paramètre `suite` ferait venir la suite d'une valeur de pipeline ; pour servir les deux suites, la chaîne trixie devrait aussi passer au nouveau bundle. Les copies laissent les bundles trixie intacts.

| Tâche | Variante | Diff prédit |
|---|---|---|
| `prefetch-deb` | `bookworm` au lieu de `trixie` | **6 lignes** (69, 71, 73, 74, 75, 88), image inchangée (graine) |
| `construire-builder` | deux miroirs : trixie pour la racine, bookworm pour le chroot | **non chiffré avant écriture** : un second workspace et trois paramètres (instantané, InRelease, liste) ; revérification du second miroir (copie des lignes 77 à 89) ; source et suite du chroot (lignes 112, 113, 124) ; chemin `opt/sbuild/bookworm-amd64.tar` (147, 148) |
| `construire-deb` | image du nouveau constructeur, chroot et suite bookworm | **2 lignes** (12 et 68) |

**Étiquette** : C2 et C3 ont poussé leurs bundles sous l'étiquette `16`, dans les mêmes dépôts. Les bundles bookworm prendront une étiquette distincte, `16-d12`. L'étiquette `16` n'est jamais déplacée.

`preparer-deb` et `publier-image` ne nomment pas la suite : elles servent telles quelles.

**Retouche du 07/12/2026 après la réponse « Ajouter -security (Reco.) » (11:24:47Z ; [grille](verdict-d12.md), question 2)** : les diffs prédits ci-dessus (6 et 2 lignes) ne tiennent plus. Les copies bookworm de `prefetch-deb`, `construire-deb` et du chroot de `construire-builder` prennent un second miroir `bookworm-security` : instantané, `InRelease`, chemins `pool/updates/main/` et second résultat d'instantané. Ces diffs sont à rechiffrer avant T.

**Correction du 07/12/2026, après L1b (relecture des trois tâches)** : la retouche ci-dessus se trompe sur `construire-deb`. Cette tâche ne lit aucun miroir. Elle prend la fermeture (lignes 42 à 50), admet déjà tout chemin `pool/*.deb` (ligne 43), donc `pool/updates/main/`, et vide `sources.list` (ligne 71). **Son diff reste de 2 lignes (12 et 68).** Le prix de `-security` porte sur `prefetch-deb`, sur `construire-builder` et sur le verrou (L2, P). Les diffs rechiffrés sont dans les [prédictions de T](d12-t-predictions.md).

La ligne 45 de `construire-deb` lit `fermeture/miroir/<chemin>` : les paquets de `-security` doivent donc être dans le **même arbre** `miroir/` que ceux de `main`. La variante de `prefetch-deb` écrit ainsi un seul arbre, avec `dists/bookworm`, `dists/bookworm-security`, `pool/main/` et `pool/updates/main/`. L1b a mesuré le choix d'apt sur deux dossiers distincts ; dans un seul arbre, ce choix est attendu identique, mais il n'est pas mesuré. La mesure est refaite à l'étape `sec` de T.

**Additif du 07/12/2026, après le banc de T** : l'apt du chroot bâti est **2.6.2**, pris dans `-security` (lu dans son `dpkg/status`), et non 2.6.1. Les mentions de 2.6.1 dans « Deux résolveurs » et à la ligne L2 du tableau des jalons se lisent donc « apt du chroot bâti (2.6.2) ».

### Le constructeur : racine trixie, chroot bookworm

`construire-builder` installe la racine (sbuild, mmdebstrap) et le chroot depuis le même miroir. La variante sépare les deux :

- **la racine reste trixie**, depuis le miroir trixie en service : même instantané, même liste, même `SOURCE_DATE_EPOCH`. Le `prefetch-deb` trixie en service (`0af5fd86`) la sert sans changement ;
- **le chroot est bookworm**, depuis un second miroir, tiré par la variante bookworm de `prefetch-deb`.

Le workspace `entrees` garde le miroir trixie, et le miroir bookworm arrive par un **nouveau workspace**. Le chemin de `entrees` entre dans la source de mmdebstrap (ligne 112) et dans ses crochets (ligne 123 : retrait des points de montage) : le changer ferait tomber le témoin ci-dessous.

**Témoin gratuit, à prédire** : la couche racine du nouveau constructeur doit être **égale à `999a0ae4`**. C'est un témoin de non-régression. Zot dédupliquant, le coût du nouveau constructeur se réduit à sa couche de chroot. Celle de `627a3614`, Go amont compris, pèse 696 924 160 octets (lue dans le manifeste en cache) ; celle de bookworm devrait être du même ordre (**extrapolation**, face à 14,09 Go de marge sous l'alerte).

Nom proposé : `builds/builders/sbuild-debian12`, couvert par les droits de `zot.json`.

**Option écartée** : une racine bookworm. Elle demanderait une nouvelle liste d'amorce, et mmdebstrap de bookworm, dont la version n'a pas été lue, à la place du 1.5.7 éprouvé. Elle n'apporte aucun gain : sbuild tourne déjà dans un chroot bookworm, isolé de la racine.

### Version du paquet

Proposition, que le propriétaire peut refuser : `1.0.0-4~deb12u1`, suite `bookworm`, dans un `debian/changelog` propre à la variante. Comme `~` trie avant tout, cette version est **inférieure** à `1.0.0-4` de trixie : une mise à niveau de bookworm vers trixie prendra le paquet de trixie. Le reste de `debian/` est inchangé. Le compat 13 est servi par debhelper 13.11.4 ; `Standards-Version` ne joue que pour lintian.

La version distincte n'est pas imposée par la 09, qui fait un dépôt signé par deb. Elle évite deux fichiers `sample-app_1.0.0-4_amd64.deb` de contenus différents.

## L'angle mort des listes

Deux listes sont à écrire pour bookworm :

- **la liste du chroot** : les paquets que `prefetch-deb` tire pour que mmdebstrap installe le chroot `buildd` ;
- **le verrou** : les paquets de la fermeture que `construire-deb` passe à sbuild par `--extra-package`.

**L'échec fermé ne couvre que les manques.** Un paquet absent fait échouer apt, hors ligne. Mais un paquet **en trop** passe : la fermeture le contiendrait sans qu'il serve, et rien ne le relève. Deux critères d'acceptation seront donc à prédire :

- **liste du chroot** égale aux paquets installés du chroot bâti (`var/lib/dpkg/status`, lu dans la couche) ;
- **verrou** égal aux `Installed-Build-Depends` du `.buildinfo`, que `construire-deb` affiche déjà (ligne 82).

**Le verrou n'est pas « chroot plus dépendances de build »** : c'en est un sous-ensemble. Le verrou trixie ne contient aucun de `apt`, `libapt-pkg7.0`, `gpgv`, `sqv` ou `debian-archive-keyring` (0 sur 5, lu dans `verrou-deb.txt`), alors que ces paquets sont dans le chroot. Un candidat bâti comme une union échouerait au critère d'égalité dès le premier passage.

**Deux résolveurs** : l'apt 3.0.3 de la graine résout le chroot (mmdebstrap, apt extérieur) ; l'apt 2.6.1 de bookworm résout les dépendances de build (sbuild, dans le chroot). Une simulation par un seul apt ne prédit pas l'autre à coup sûr.

**Additif du 07/12/2026, après L2** ([résultats](d12-l2-predictions.md)) : sur bookworm, le critère « verrou égal aux `Installed-Build-Depends` » ne tient plus tel quel. Le dpkg-dev du chroot (1.21.23) est antérieur à 1.22.12, donc sbuild joue une étape fakeroot (`Build.pm`, lignes 2544 à 2564), absente sur trixie. Le critère de D devient : verrou = `Installed-Build-Depends` ∪ F, où F est ce que cette étape installe hors de la clôture. Le premier passage de L2 a rendu F = {`pseudo`, `libpseudo`, `libsqlite3-0`}, mais il demandait `fakeroot:native`, alors que sbuild retire ce qualificatif en build natif (`ResolverBase.pm`, lignes 1384 à 1396). Le second passage, sans qualificatif, rend F = {`fakeroot`, `libfakeroot`}, et un verrou de 167 lignes. Le risque des deux résolveurs, lui, tombe pour le choix des paquets : au build, apt ne voit que la fermeture (`construire-deb`, lignes 70 et 71).

**Additif du 08/12/2026, après le banc de D** ([résultats](d12-d-predictions.md)) : le critère « verrou = `Installed-Build-Depends` ∪ F » est **tenu** au banc, sur un seul build : 165 `Installed-Build-Depends`, F = {`fakeroot`, `libfakeroot`}, étape fakeroot jouée par sbuild.

**Additif du 08/12/2026, après l'envoi 2 de D** ([résultats](d12-d2-predictions.md)) : le PipelineRun `d-16-d12-deb-1` redonne le manifeste du banc (`ca044da7`) et les mêmes 165 `Installed-Build-Depends`. Le critère « verrou = `Installed-Build-Depends` ∪ F » tient sur **deux** builds indépendants.

**Additif du 08/12/2026, après Q** ([résultats](d12-q-predictions.md)) : les deux préalables de Q sont levés. L'effet sur les rejeux est lu (aucun lecteur ne casse ; trois références mortes après un rejeu de zéro), et l'additif de constat est écrit dans l'ADR 0002. Q est fait : la liste `f09d666e` (24 références) est posée, et `ca044da7` passe de deux violations à « ec sans violation ».

## Jalons proposés (aucun lancé)

L'ordre suit le chantier d'auto-amorçage : tout est signé et bâti avant **une seule pose** de `taches.yml`, comme C6 et R avant C4+C5.

| Jalon | Contenu | Écrit dans | Accord |
|---|---|---|---|
| L1 | Liste du chroot, avant T, par l'apt de la graine (le résolveur du passage réel), crochet `/usr` fixé | dépôt, cache | selon A |
| T | Variantes de `prefetch-deb` et `construire-builder`, pod d'essai, puis signature ; pipeline du constructeur | Zot (bundles) | nommé |
| B | Build du constructeur, comme R : couche racine `999a0ae4`, liste du chroot comparée | cluster, Zot | nommé |
| L2 | Verrou, après B : à essayer, une simulation hors ligne par l'apt 2.6.1 du chroot bâti, sur l'index en cache ; si elle tient, l'écart des deux résolveurs tombe et D ne fait que confirmer | dépôt, cache | selon A |
| P | Artefact de packaging bookworm (changelog, verrou), fermeture bâtie comme C6 | Zot | nommé |
| D | Variante de `construire-deb` (image de B), pipeline signée, build du deb sous Kata, verrou comparé au `.buildinfo` | cluster, Zot | nommé |
| Q | Pose unique de `taches.yml` (bundles de T et D), puis la porte sur le deb | ConfigMap | accord de politique |
| S | Signature OpenPGP (09), cible du scan (07a), Grafana | Zot, cluster | nommés |

Les noms de PipelineRun créés par les déclencheurs (`sample-app-deb-<tête>`) entreraient en collision si un même commit lançait les deux suites. Les builds de B et D seront donc lancés à la main, comme R et C6. Le branchement aux déclencheurs est une décision à part.

## Questions au propriétaire

Les deux questions sont **indépendantes** : la première porte sur la manière d'obtenir les listes, la seconde sur le rangement des produits. La recommandation de B ne dépend pas du nombre de debs produits. Seul le prix de B1 grandirait si les corrections d'A1 produisaient plusieurs debs ; une correction du verrou seul ne change pas le digest du deb si l'ensemble installé reste le même (lu, non mesuré). Elles peuvent partir dans un même envoi.

**La réponse à B vaut précédent pour la matrice** : Ubuntu 24.04 est aussi un deb, et AlmaLinux 9 et CentOS Stream 10 des rpm. Le rangement choisi ici servira aux trois autres cibles.

### A. D'où viennent les listes ?

| Option | Comment | Prix |
|---|---|---|
| **A1 : résolution hors ligne, en deux temps** | L1 : `mmdebstrap --simulate` de la graine, réseau coupé, sur l'index de bookworm en cache (`16/d12`), pour la liste du chroot. L2, après B : le verrou, résolu par l'apt 2.6.1 du chroot bâti, si sa simulation hors ligne tient. Comparaison stricte après B et D | aucune requête externe, aucun pod en réseau. Si L2 ne tient pas, le verrou vient de l'apt 3.0.3, qui peut choisir autrement que sbuild. Chaque correction après un build coûte une nouvelle fermeture et une pipeline re-signée. Lieu de la simulation à fixer dans les prédictions (`podman --network=none` sur l'hôte, ou pod sans sortie) |
| **A2 : build en réseau, précédent S1/S2 de la 06** | un pod Kata privilégié, avec une sortie vers `snapshot.debian.org`, bâtit le chroot et le deb en réseau ; listes tirées du `dpkg/status` et du `.buildinfo` réels | listes exactes du premier coup, pour les deux résolveurs. Mais des requêtes externes (sur trixie : 199 paquets pour le constructeur et 158 pour le verrou, ordre de grandeur lu, non transposé) et un build de plus (S3 avait duré environ 12 à 13 min). Le reste dépend du lieu. **Dans le cluster**, comme S1/S2 : d'après les fichiers du dépôt (état en service non relu), dans `builds` seules les tâches `prefetch-*` sortent, en runc restreint ; un pod privilégié avec sortie demande un changement de politique de la 08c (ou l'emprunt de l'étiquette `prefetch-deb`, qui revient au même), donc un accord de politique de plus. **Sur l'hôte** (podman, réseau ouvert vers `snapshot.debian.org` seul) : ni pod ni politique, mais un build hors de la plateforme et un téléchargement à accord nommé |

### B. Où ranger les produits bookworm ?

| Option | Comment | Prix |
|---|---|---|
| **B1 : mêmes dépôts, par digest** | `builds/sample-app-deb`, `builds/fermetures/sample-app-deb`, `signes/…`, scans et VSA en référents, distingués par digest et étiquette | le deb bookworm entre **aussitôt** dans les KPI. Mais le seuil de la 20 passe en **écart** (4 sujets attendus, ligne 56) jusqu'à un additif dans une brique close. Zot n'ayant pas de droit de suppression, **chaque deb bookworm distinct reste un sujet** jusqu'au prochain rejeu de zéro : un correctif de packaging en ajoute un. Les taux par sujet **baissent durablement** : la variante reste hors du rejeu indépendant, donc sans VSA. Dans les KPI, la suite ne se lit que par digest ou étiquette. Aucune des deux alertes déployées n'est concernée par un sujet bien signé (lu, non mesuré). Le scan demande un CronJob de plus ou une cible de plus |
| **B2 : nouveaux dépôts** (`sample-app-deb12`) | produits séparés de bout en bout | ni écart ni changement de taux ; les briques closes restent intactes jusqu'à un additif voulu. Mais le produit est **hors des KPI** (liste fixée dans `recalcul.py`, `kpi.service` et `exportateur-zot.sh`), classé « autre » par `releve-zot.sh`, absent de `o5-signes.py` (lignes 46 à 49) de la 09. Ses builds et ses écritures dans Zot restent consultables dans Grafana (19b). L'entrer dans les KPI demande des additifs dans deux briques closes et un changement de configuration sur `sc-stockage` (`kpi.service`). La fermeture reste sous le préfixe `builds/fermetures/`, que la porte reconnaît |

### Recommandations de la session

- **A1**, parce qu'il ne demande ni requête externe, ni pod en réseau, ni changement de politique de la 08c. Les deux critères d'égalité attrapent aussi les paquets en trop. A2 donnerait des listes exactes, mais au prix d'un accord de politique sur la 08c.
- **B2**, parce que B1 coûte un sujet de plus par deb bookworm distinct, sans retrait possible, et une baisse durable des taux, et qu'il fixerait ce rangement pour toute la matrice. B2 donne un produit par cible et laisse les briques closes intactes. Les builds restent consultables dans Grafana (19b) ; seule l'entrée dans les KPI attend un additif voulu. *Note* : une première version de ce dessin (`37f0fdf9`) recommandait B1 ; la relecture du conseiller et les lectures de la 20 et de la 19b l'ont fait changer.

## Limites et points ouverts

- **`-security` et `-updates` de bookworm non lus** : la variante ne prend que `main` au 05/11.
- **Doc 04** : aucun verdict pour bookworm, aujourd'hui `oldstable`, dont la durée du support n'est pas lue, ni pour nodejs 18. Que le point 2 demande un verdict pour la distribution elle-même reste à dire avec le propriétaire, **avant T** : T signe et écrit dans Zot avant tout build.
- **Pose Q** : `taches.yml` listera des bundles que le rejeu de zéro ne sait pas republier. Effet non lu, à lire avant Q.
- **Rejeu de zéro et rejeu indépendant (10)** : ils ne connaissent que trixie. La variante en reste d'abord hors ; étendre l'un ou l'autre est une décision à part.
- **Additif à l'ADR 0002**, qui ne couvre ni Debian ni Ubuntu (cadrage) : à écrire avant la pose.
- **Dossiers gardés** : `~/.cache/supply-chain-poc/16/d12` (index de bookworm) sert à A1 ; il reste gardé jusqu'au jalon L, puis sera effacé. `16/j2/d12-gnupg` aussi.

## Note de relecture

Le conseiller a relu ce dessin après `8989169b`. Le conseiller a relu de nouveau après `37f0fdf9` : A1 validée ; B1 non validée en l'état, B2 à recommander si les trois prix de B1 se confirmaient (ils se sont confirmés). Retouches faites après `8989169b`, relues après `37f0fdf9` : table B refaite après lecture de la 20 (l'option B1 crée un écart de seuil, B2 rend le produit invisible) ; A2 soumis à un changement de politique de la 08c ; jalon L scindé en L1 et L2 ; `/usr` fusionné ; étiquette `16-d12` ; noms des pipelines ; workspace `entrees` gardé ; verrou sous-ensemble ; citations de la 09 et de la 07a corrigées ; question du doc 04 placée avant T ; effet de Q sur le rejeu de zéro.

Retouches faites après `37f0fdf9`, **non relues** : prix de B1 complétés (un sujet par deb, baisse durable des taux, précédent pour la matrice), lecture de la 19b, recommandation passée de B1 à B2 ; A2 aux deux lieux (cluster ou hôte) ; « lu dans le dépôt, état en service non relu » pour la 08c et `kpi.service` ; phrase d'indépendance.

## Réponses du propriétaire

Question posée à 2026-12-07T10:32:15Z, réponses reçues à 10:32:58Z (heures du journal de la session, tronquées à la seconde) :

- **Listes** : « **Hors ligne (Reco.)** », verbatim, soit A1. Préparation à sec seulement : la simulation de L1 aura ses prédictions, son script relu et son propre accord.
- **Dépôts** : « **Nouveaux dépôts (Reco.)** », verbatim, soit B2. Préparation à sec seulement. Ce rangement vaut précédent pour les trois autres cibles. Nom proposé : `sample-app-deb12` (deb, fermeture, signés, scans), à confirmer dans les prédictions.

Suite à sec : la question du verdict du doc 04 pour bookworm et nodejs 18 (avant T), puis les prédictions de L1.
