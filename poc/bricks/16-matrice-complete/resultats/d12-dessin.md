# Brique 16, Debian 12 : dessin à sec des variantes de tâches bookworm

Écrit le 07/12/2026 sur le « continue » du propriétaire (2026-12-07T10:13:21Z), qui ne vaut que la préparation à sec. **Lecture locale seulement** : dépôt, résultats archivés, cache de l'hôte. Aucune requête externe, aucun ssh, aucun `kubectl`, aucune lecture du vrai Zot. Direction relue par le conseiller avant l'écriture.

Il fait suite au [cadrage](d12-cadrage.md) et au [relevé de bookworm](d12-releve-predictions.md). Il ne lance rien : chaque jalon ci-dessous aura ses prédictions commitées et son propre accord.

## Lectures faites pour ce dessin

| Lecture | Ce qu'elle dit | Source |
|---|---|---|
| Tâches signées en service | `prefetch-deb` ne nomme la suite qu'aux lignes 69, 71, 73, 74, 75 et 88 ; `construire-deb` aux lignes 12 (image) et 68 (`--chroot`, `--dist`) ; `construire-builder` bâtit **la racine et le chroot depuis le même miroir trixie** (lignes 77 à 81, 112, 113, 124, 147, 148) | [`prefetch-deb.signee.yaml`](../auto-amorcage/taches/prefetch-deb.signee.yaml), [`construire-builder.signee.yaml`](../auto-amorcage/taches/construire-builder.signee.yaml), [`construire-deb.signee.yaml`](../../07d-deb-go126/deb/construire-deb.signee.yaml) |
| Pipeline `sample-app-deb` | `preparer-deb` (`588617b8`) prend fermeture, sources et packaging par digest, sans nommer la suite ; publication sous `builds/sample-app-deb` (ligne 67) | [`sample-app-deb-4.signee.yaml`](../../07d-deb-go126/deb/sample-app-deb-4.signee.yaml), lignes 21 à 67 |
| Porte | reconnaît les tâches par leur **nom** et leur bundle épinglé dans `taches.yml` : `construire-deb` (ligne 55), `prefetch-deb` (ligne 187), appariement `construire-deb` / `preparer-deb` (ligne 214) ; fermeture reconnue par le préfixe `builds/fermetures/` (ligne 164) | [`porte.rego`](../../08-trust-plane/politique/porte/porte.rego) |
| Zot | `builds/**` : `poc-ecriture` et `poc-build` ont `create` et `update` (lignes 81 à 95) ; un nouveau nom sous `builds/builders/` est donc couvert | [`zot.json`](../../08-trust-plane/stockage/zot.json) |
| Dépôt apt signé de la 09 | un dépôt par deb, suite `poc`, pool `pool/main/s/sample-app` (`openpgp-go-4.sh`, lignes 41 à 47) : deux debs ne partagent jamais un même dépôt signé | [`openpgp-go-4.sh`](../../07d-deb-go126/openpgp-go-4.sh) |
| 07a | le CronJob `scan-sample-app-deb` vise **un** digest (`g7-etat.sh`, ligne 35) ; scans et VSA rangés en référents par digest sous `builds/scan/sample-app-deb` et `builds/vsa/sample-app-deb` (lignes 74 à 78) | [`g7-etat.sh`](../../07a-sbom-grype/g7-etat.sh) |
| Épingle de Go amont | `go-sha256` de la pipeline signée du constructeur = `9849f4e0…` (lignes 239 et 475), égal au sha256 de l'archive en cache | [`builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml) |
| `build.mjs` | n'emploie que `node:fs`, `node:path`, `createRequire` de `node:module` et `import.meta.url` ; `marked` est copié, jamais exécuté | [`build.mjs`](../../../sample-app/web/build.mjs), lignes 3 à 15 |

**Lectures ad hoc, non archivées en journal** (commandes locales, heures de `date -u` de la même commande) :

- **Go amont statique** (10:15:28Z) : `go`, `compile` et `link` extraits de l'archive en cache (`9849f4e0…`) n'ont ni interpréteur ELF ni bibliothèque `NEEDED` (`readelf -l` et `-d`). Ils ne dépendent donc pas de la glibc de bookworm. Dossier d'extraction effacé.
- **Clés apt de la graine** (10:18:50Z) : la couche racine `999a0ae4` de la graine porte, sous `etc/apt/trusted.gpg.d/`, les trois signataires de l'`InRelease` de bookworm : `B8B80B5B…` (bookworm automatic), `04B54C3C…` (trixie automatic) et `4D64FEC1…` (bookworm stable, la clé « release 12 »). Empreintes primaires relevées par `gpg --show-keys` dans un dossier jetable, effacé. **L'inconnue 2 du cadrage est donc levée pour l'apt extérieur de mmdebstrap.** Dans la plateforme, l'ancre reste le sha256 de l'`InRelease` fixé par la pipeline signée.
- **mmdebstrap 1.5.7 de la graine** (10:18:56Z) : il a `--simulate` (alias `--dry-run`), qui initialise le cache d'apt sans rien télécharger ni installer. Deux limites écrites dans le script (lignes 5811 à 5818 et 7894 à 7902) : en simulation, apt peut refuser une sélection que l'installation réelle accepte, et aucun crochet ne s'exécute.

Go amont et nodejs 18.20.4 dans un chroot bookworm : **lus, non mesurés**.

## Ce qui n'est pas une question

### Les noms des tâches sont gardés

`porte.rego` s'accroche aux noms `prefetch-deb`, `construire-deb` et `preparer-deb`. Or la porte reste hors de cette brique. Les variantes gardent donc les noms et s'ajoutent sous les **mêmes clés de bundle** de `taches.yml`, comme C2 l'a fait.

**Limite** : la porte ne distingue pas la suite. Une tâche bookworm admise par sa liste l'est au même titre qu'une tâche trixie, et la porte ne vérifie pas qu'un deb « bookworm » a bien été construit dans un chroot bookworm. Seuls le nom et le digest du bundle sont jugés.

### Des copies figées de la suite, pas un paramètre

Chaque variante est une copie de la tâche en service, où seule la suite change, sur le modèle de C2. Un paramètre `suite` ferait venir la suite d'une valeur de pipeline ; pour servir les deux suites, la chaîne trixie devrait aussi passer au nouveau bundle. Les copies laissent les bundles trixie intacts.

| Tâche | Variante | Diff prédit |
|---|---|---|
| `prefetch-deb` | `bookworm` au lieu de `trixie` | **6 lignes** (69, 71, 73, 74, 75, 88), image inchangée (graine) |
| `construire-builder` | deux miroirs : trixie pour la racine, bookworm pour le chroot | **non chiffré avant écriture** : un second workspace et trois paramètres (instantané, InRelease, liste) ; revérification du second miroir (copie des lignes 77 à 89) ; source et suite du chroot (lignes 112, 113, 124) ; chemin `opt/sbuild/bookworm-amd64.tar` (147, 148) |
| `construire-deb` | image du nouveau constructeur, chroot et suite bookworm | **2 lignes** (12 et 68) |

`preparer-deb` et `publier-image` ne nomment pas la suite : elles servent telles quelles.

### Le constructeur : racine trixie, chroot bookworm

`construire-builder` installe la racine (sbuild, mmdebstrap) et le chroot depuis le même miroir. La variante sépare les deux :

- **la racine reste trixie**, depuis le miroir trixie en service : même instantané, même liste, même `SOURCE_DATE_EPOCH`. Le `prefetch-deb` trixie en service (`0af5fd86`) la sert sans changement ;
- **le chroot est bookworm**, depuis un second miroir, tiré par la variante bookworm de `prefetch-deb`.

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

**Deux résolveurs** : l'apt 3.0.3 de la graine résout le chroot (mmdebstrap, apt extérieur) ; l'apt 2.6.1 de bookworm résout les dépendances de build (sbuild, dans le chroot). Une simulation par un seul apt ne prédit pas l'autre à coup sûr.

## Jalons proposés (aucun lancé)

L'ordre suit le chantier d'auto-amorçage : tout est signé et bâti avant **une seule pose** de `taches.yml`, comme C6 et R avant C4+C5.

| Jalon | Contenu | Écrit dans | Accord |
|---|---|---|---|
| L | Listes du chroot et verrou (selon la question A) | dépôt, cache | selon A |
| T | Variantes de `prefetch-deb` et `construire-builder`, pod d'essai, puis signature ; pipeline du constructeur | Zot (bundles) | nommé |
| B | Build du constructeur, comme R : couche racine `999a0ae4`, liste du chroot comparée | cluster, Zot | nommé |
| P | Artefact de packaging bookworm (changelog, verrou), fermeture bâtie comme C6 | Zot | nommé |
| D | Variante de `construire-deb` (image de B), pipeline signée, build du deb sous Kata, verrou comparé au `.buildinfo` | cluster, Zot | nommé |
| Q | Pose unique de `taches.yml` (bundles de T et D), puis la porte sur le deb | ConfigMap | accord de politique |
| S | Signature OpenPGP (09), cible du scan (07a), Grafana | Zot, cluster | nommés |

Les noms de PipelineRun créés par les déclencheurs (`sample-app-deb-<tête>`) entreraient en collision si un même commit lançait les deux suites. Les builds de B et D seront donc lancés à la main, comme R et C6. Le branchement aux déclencheurs est une décision à part.

## Questions au propriétaire

Les deux questions sont **indépendantes** : la première porte sur la manière d'obtenir les listes, la seconde sur le rangement des produits. Aucune réponse ne change la recommandation de l'autre. Elles peuvent partir dans un même envoi.

### A. D'où viennent les listes ?

| Option | Comment | Prix |
|---|---|---|
| **A1 : résolution hors ligne, corrigée par les builds** | `mmdebstrap --simulate` de la graine, réseau coupé, sur les index de bookworm déjà en cache (`16/d12`) : liste du chroot, et candidat du verrou en ajoutant les `Build-Depends` ; puis comparaison stricte après B et D | aucune requête externe, aucun pod en réseau. Le candidat du verrou vient de l'apt 3.0.3 ; l'apt 2.6.1 de sbuild peut choisir autrement. Chaque correction après un build coûte une nouvelle fermeture et une pipeline re-signée. Lieu de la simulation à fixer dans les prédictions (`podman --network=none` sur l'hôte, ou pod sans sortie) |
| **A2 : build en réseau, précédent S1/S2 de la 06** | un pod Kata privilégié, avec une sortie vers `snapshot.debian.org`, bâtit le chroot et le deb en réseau ; listes tirées du `dpkg/status` et du `.buildinfo` réels | listes exactes du premier coup, pour les deux résolveurs. Mais des requêtes externes (sur trixie : 199 paquets pour le constructeur et 158 pour le verrou, ordre de grandeur lu, non transposé), un pod en réseau dans le cluster, et un build de plus (S3 avait duré environ 12 à 13 min) |

### B. Où ranger les produits bookworm ?

| Option | Comment | Prix |
|---|---|---|
| **B1 : mêmes dépôts, par digest** | `builds/sample-app-deb`, `builds/fermetures/sample-app-deb`, `signes/…`, scans et VSA en référents, distingués par digest et étiquette | rien à changer dans la 09 ni dans la 20. Mais la 20 (`recalcul.py`, ligne 41) compte un seul produit `sample-app-deb`, où les deux suites se mêlent. Les attendus de `releve-zot.sh` (lignes 32 à 34) bougent. Le scan demande un CronJob de plus ou une cible de plus |
| **B2 : nouveaux dépôts** (`sample-app-deb12`) | produits séparés de bout en bout | un produit distinct dans les KPI, mais la 20 et la 09 ne le voient pas sans additif (`recalcul.py`, ligne 41 ; `o5-signes.py`, lignes 46 à 49), deux briques closes. La fermeture reste sous le préfixe `builds/fermetures/`, que la porte reconnaît |

Les recommandations seront écrites au moment de poser l'envoi, après la relecture du conseiller.

## Limites et points ouverts

- **`-security` et `-updates` de bookworm non lus** : la variante ne prend que `main` au 05/11.
- **Doc 04** : aucun verdict pour bookworm, aujourd'hui `oldstable`, dont la durée du support n'est pas lue, ni pour nodejs 18. Que le point 2 demande un verdict pour la distribution elle-même reste à dire avec le propriétaire, avant le premier build.
- **Rejeu de zéro et rejeu indépendant (10)** : ils ne connaissent que trixie. La variante en reste d'abord hors ; étendre l'un ou l'autre est une décision à part.
- **Additif à l'ADR 0002**, qui ne couvre ni Debian ni Ubuntu (cadrage) : à écrire avant la pose.
- **Dossiers gardés** : `~/.cache/supply-chain-poc/16/d12` (index de bookworm) sert à A1 ; il reste gardé jusqu'au jalon L, puis sera effacé. `16/j2/d12-gnupg` aussi.
