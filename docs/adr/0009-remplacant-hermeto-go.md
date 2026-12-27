# ADR 0009 : closure, remplaçant de Hermeto écrit en Go, et gel de `fermer.py`

- **Statut** : **Accepté** le 2026-12-23 (décision du propriétaire, verbatim : « Accepter avec ses réserves (Reco.) », relevée à 2026-12-23T19:41:41Z, à la question « Accepte-t-on l'ADR 0009 tel qu'il est rédigé ? »), avec ses réserves et son travail restant. closure est l'outil retenu pour remplacer Hermeto. Ce n'est **pas** une mise en service. Historique : Proposé (version définitive rédigée le 2026-12-23T19:38:22Z, commit `3c7714ec`).
- **Date** : 2026-12-03, réécrit le 2026-12-23
- **Décideurs** : propriétaire du projet
- **Références** : [état en vigueur](../../poc/benchmarks/remplacant-go/etat-en-vigueur.md), [revue](../../poc/benchmarks/remplacant-go/revue-adr-0009.md), [cadrage](../../poc/benchmarks/remplacant-go/README.md), [mode d'emploi de l'outil](../../poc/benchmarks/remplacant-go/fermeture/README.md)

Le texte d'origine et tous ses additifs, avec les mots exacts du propriétaire, suivent sans changement sous « Historique ». Ce corps est un **résumé** : pour le détail, les exceptions et les prix, l'historique et l'état en vigueur
font foi. Il ne remplace que quatre passages périmés de l'historique : « Décision : Aucune » ; « aucun gestionnaire de paquets exécuté » ; le refus des identifiants de mandataire ; « rubygems 3.6 ».

## Contexte

**La demande** : un outil à nous qui fasse mieux que Hermeto. Il récupère les dépendances d'après les verrous pour une construction hors réseau, contrôle chaque fichier, et écrit des SBOM avec arêtes, portée et licences, en SPDX et en CycloneDX.

**Ce qui manquait à Hermeto** 0.64.0 : aucune licence ni arête dans ses SBOM (lu dans son modèle pour tous les types, mesuré pour une partie) ; une entrée sans empreinte admise avec un simple avertissement pour plusieurs types ; des langages non couverts.

**Le critère du 27 novembre** freinait toute réécriture de Hermeto. Le propriétaire l'a levé par écrit pour ce remplaçant le 4 décembre (« je valide »).

**Le principe du 6 décembre**, qui gouverne le téléchargement : « je veux utiliser les vrais binaires d'origine pour être fiable, je ne veux en aucun cas me substitué au binaire d'origine. Et il ne faut pas faire exécuter de script de fetch […] ».

## Options

| Option | Issue |
|---|---|
| O1 : garder Hermeto et ajouter des contrôles | écartée : ni arêtes, ni licences |
| O2 : garder un récupérateur existant, écrire seulement les SBOM | écartée par le propriétaire : pas de lecteur ni de générateur tiers |
| **O3 : port complet en Go** | **retenue** le 2026-12-04 |
| O4 : étendre `fermer.py`, en Python | écartée : pas un binaire unique. `fermer.py` reste gelé et sert d'oracle |

## Décision

**closure est l'outil retenu pour remplacer Hermeto**, avec ces règles, toutes validées par le propriétaire.

**Récupérer et contrôler**
- Le **vrai binaire** de chaque gestionnaire télécharge. Aucun code d'un paquet ni du projet ne s'exécute pendant le téléchargement. closure contrôle ensuite les fichiers contre le verrou.
- **Trois exceptions validées à ce contrôle** : les `.info` de gomod, contrôlés par leur version seulement ; l'archive des paquets pnpm, contrôlée par pnpm seul (closure contrôle le magasin et son index) ; les zips conditionnels de yarn 2+, sans somme au verrou, contrôlés par un complément relu.
- Une entrée **sans empreinte forte est refusée**, sauf si un complément relu en donne une.
- Les mandataires de registres et leurs identifiants sont honorés sur option, et jamais journalisés.

| Type | Qui télécharge | Version admise |
|---|---|---|
| gomod | go, avec `GOTOOLCHAIN=local` | celle du `PATH` ; un projet plus récent est refusé |
| npm | npm | npm 10 avec node 22 |
| yarn 1 | yarn, par corepack | 1.22.22 |
| yarn 2+ | yarn, par corepack, face au vrai registre | yarn 4, à la version exacte du projet |
| pnpm | pnpm | pas de porte ; mesuré en 12.26.0 |
| cargo | cargo | pas de porte ; mesuré en 1.99.1 |
| pip | pip pour les roues, closure pour les sdists | pip 26 |
| bundler | gem | rubygems 4.0 |
| Maven | mvn et un greffon épinglé | Maven 3.10 |
| dépendances git | git | pas de porte |

**Écarts au principe, nommés et acceptés** : closure télécharge lui-même
- generic, rpm et deb ;
- les sdists de pip et d'uv. Pour uv, les roues passent par le vrai pip, et uv n'est pas lancé ;
- composer, NuGet, conan, meson, CMake, Gradle, poetry et Pipfile. Ces huit types restent **hors service** : chacun passe par son propre chapitre avant d'y entrer.

**Écrire les SBOM**
- closure écrit lui-même CycloneDX 1.6 et SPDX 2.3. Un outil tiers peut servir à les vérifier, pas à les produire.
- La commande compatible (`closure hermeto`) garde les PURL de Hermeto. Les SBOM propres de closure portent en plus le paquet source, pour deb et rpm.
- La distribution est écrite pour deb. Elle ne l'est **pas pour rpm** : celui qui scanne doit la donner.

**Construire l'image** : sur l'hôte, pour gomod et npm seulement, avec node et git d'un nixpkgs à jour et épinglé à part, et Go amont vérifié ([bilan](../../poc/benchmarks/remplacant-go/bilan-image-prefetch.md), sections 9 et 10).

**Noms et formats** : l'outil s'appelle `closure` ; le verrou deb est `debs.lock.yaml`.

## Mesures

*(Additif du 2026-12-27T11:40:15Z : le binaire en vigueur est maintenant `da50a7cc3077ff8606faff275c2b1a2b52175a098db8ce49cbf57499797889f9`, avec les dix-sept corrections. [Rejeu 47](../../poc/benchmarks/remplacant-go/resultats/rejeu-final-47.log) du 2026-12-27, égal au 46 aux aléas et aux refus nommés par module près. L'image publiée et les tâches signées portent encore `a1f65bbb…`. Les mesures ci-dessous restent celles du rejeu 46.)*

Binaire en vigueur : `a1f65bbb128ff760af857ad50aa2e91f40cc1e4cf89eced30770fce62edc5be8`, compilé par Go 1.27.5, sans dépendance tierce. [Rejeu 46](../../poc/benchmarks/remplacant-go/resultats/rejeu-final-46.log) du 2026-12-23, sur l'hôte :

- **Fermetures** : 43 cas sur 43 égaux à leur référence (l'oracle Python, la sortie de Hermeto ou le verrou, selon le type). « Égal » ne veut pas dire « complet ».
- **rpm** : 222 PURL sur 222 égales à celles de Hermeto. dnf installe les 222 paquets hors réseau.
- **deb** : mmdebstrap installe hors réseau les 162 paquets du verrou.
- **Constructions hors réseau** depuis la seule fermeture, entre autres sample-app, cargo, bundler, yarn 1, Maven, meson, CMake et pnpm.
- **SBOM** : 68 SPDX et 90 CycloneDX valides. À part, avec un binaire antérieur, 21 SPDX sur 21 valides au [schéma officiel](../../poc/benchmarks/remplacant-go/resultats/spdx-schema-officiel.txt).
- **Failles vues par Grype**, à un seul dépôt, face aux paquets installés ([détail](../../poc/benchmarks/remplacant-go/cadrage-noms-sbom.md)) : deb 410 sur 410 ; rpm 634 sur 634 avec `--distro`, et 582 par la commande compatible.
- **Image**, à part ([journal](../../poc/benchmarks/remplacant-go/resultats/image-prefetch-a1f65bbb.txt)), avec son propre verrou Nix à jour : identique sur deux constructions, et mêmes fermetures dans l'image et sur l'hôte, pour gomod et npm, sur deux projets.

## Ce qui n'est pas tenu ou pas mesuré (réserves)

- **Le cluster** : ni pod d'essai, ni tâche Tekton, ni consommation par les briques 05 et 06 (témoin P-consommateurs, non joué). *(Additif du 2026-12-25 : pod et tâche Tekton essayés, voir Conséquences ; la consommation par les briques reste non jouée dans le cluster.)* *(Additif du 2026-12-25T20:00:58Z : jouée pour deb et rpm, digests identiques à ceux déjà publiés ; ni publication, ni passage de la porte, ni image de la 08. Voir [cadrage-consommateurs.md](../../poc/benchmarks/remplacant-go/cadrage-consommateurs.md).)* *(Additif du 2026-12-25T20:16:33Z : construction de l'image jouée à sec sur l'hôte, image en service retrouvée au bit près ; pipelines de publication et correctif de la liste revue préparés, ni signés ni appliqués.)* *(Additif du 2026-12-25T21:32:50Z : deb et rpm publiés avec closure dans des dépôts d'essai, identiques à ceux du service, sans refus d'`ec` avec une copie corrigée de la liste. Voir [cadrage-publication.md](../../poc/benchmarks/remplacant-go/cadrage-publication.md).)*
- **Les refus du code Go** n'ont pas été neutralisés un à un (témoin N-mutations, non joué). *(Additif du 2026-12-25T23:34:50Z : joué avec les essais unitaires et le corpus des lecteurs, sans les bancs de récupération. **Non tenu** : 306 refus sur 942 ont un essai qui verrait leur disparition. Aucun défaut de closure montré. Voir [cadrage-mutations.md](../../poc/benchmarks/remplacant-go/cadrage-mutations.md).)* *(Additif du 2026-12-26T10:25:34Z : essais ajoutés pour 55 des 59 refus sensibles, code et binaire inchangés, rejeu complet non joué. 362 refus sur 942 tenus : **toujours non tenu**.)* *(Additif du 2026-12-26T11:27:10Z : 25 des 39 refus atteints sans effet sont maintenant tenus. 387 refus sur 942 tenus : **toujours non tenu**. Un défaut mineur trouvé et non corrigé, sans fichier admis à tort : un `contentHash` NuGet avec quatre retours à la ligne est lu.)* *(Additif du 2026-12-26T12:50:54Z : 75 refus jamais atteints jusque-là sont tenus, 462 sur 942. N-mutations reste non tenu. Deux défauts mineurs de plus, consignés et non corrigés : plantage sur un rpm fabriqué, taille de `Release` Debian lue trop largement.)* *(Additif du 2026-12-26T13:27:41Z : 73 refus des lecteurs de formats sont tenus, 535 sur 942. N-mutations reste non tenu. Quatre défauts mineurs de plus, consignés et non corrigés : plantage sur une base SQLite fabriquée, arbre SQLite lu alors que SQLite le refuse, suite de blocs `xz` lue alors que xz la refuse, flux `xz` de plus de 4 Gio parfois refusé à tort.)* *(Additif du 2026-12-26T14:42:31Z : 591 refus sur 942 tenus, avec les lecteurs de verrous : **toujours non tenu**. Dix défauts mineurs consignés en tout, non corrigés ; les trois derniers font lire à closure des verrous mal formés que l'oracle refuse.)* *(Additif du 2026-12-26T15:38:44Z : 37 des 45 refus jamais atteints de la façade Hermeto sont tenus, code inchangé. 629 refus sur 942 tenus : **toujours non tenu**. Quatre défauts de plus, quatorze en tout, non corrigés ; le plus sérieux touche la façade Hermeto (`inject-files`), que les tâches signées n'appellent pas : `options.dnf.<dépôt>.baseurl` de la requête remplace l'adresse locale de la fermeture dans `hermeto.repo`, ce que Hermeto ne permet pas. La session recommande de le corriger avant d'employer la façade pour des rpm. Portée précisée le 2026-12-26T15:41:37Z.)* *(Additif du 2026-12-26T18:04:13Z : 62 refus de plus dans le cœur de closure ; 691 sur 942, toujours **non tenu**. Deux défauts mineurs de plus, non corrigés, seize en tout.)* *(Additif du 2026-12-26T19:21:23Z : 110 refus de plus, surtout autour des gestionnaires et de git, essayés avec de faux outils ; 801 sur 942, toujours **non tenu**. Un défaut mineur de plus, non corrigé, dix-sept en tout.)* *(Additif du 2026-12-26T20:12:38Z : les dix-sept défauts trouvés en chemin sont corrigés dans un candidat, `da50a7cc…`, 822 refus tenus sur 962. Le binaire en vigueur reste `a1f65bbb…` tant que le rejeu complet n'est pas joué. Voir [cadrage-dix-sept-defauts.md](../../poc/benchmarks/remplacant-go/cadrage-dix-sept-defauts.md).)*
- **Le corpus de Hermeto** n'est joué qu'en partie : pour gomod, 12 scénarios sur 19 égaux, les autres refusés ou écarts nommés.
- **Témoins Go non joués** : GD3, GD4C, GDP et trois réglages (revue, section 3).
- **Témoins sous une autre forme** que celle du cadrage : Traefik, hors réseau, une altération de yarn 4 (revue, section 3).
- **Une ligne « KO » aux rejeux 45 et 46**, `X5 KO pnpm-redirige`, est un résultat prévu : pnpm suit une redirection, recul accepté dans son chapitre. Le banc attend un refus et l'étiquette mal.
- **Greffon Maven** : pris en confiance au premier téléchargement, puis figé par empreintes. Ses signatures `.asc` ne sont pas vérifiées.
- **deb** : un verrou qui contient `trixie-backports` sans `trixie` ne remonte aucune faille pour ces paquets. Le SBOM et le journal nomment cette lacune.
- **Les versions de l'image** (go 1.27.5, node 22.24.0, npm 10.9.9) ne sont mesurées que sur deux projets ; le rejeu 46 fait exécuter go 1.27.3, node 22.22.0 et npm 10.9.4.
- **Un vrai Nexus avec ce binaire** : mesuré seulement avec des binaires antérieurs.
- **Les huit types hors service** : construction hors réseau mesurée pour meson et CMake seulement.
- **Les sous-modules git** : leur lecture est comparée à l'oracle, leur téléchargement (par le vrai git) n'est joué par aucun banc. Hors service, comme les huit types.
- **« Plus rapide que Hermeto »** : non mesuré.
- **Licences de Go** : closure n'en déclare aucune ; leur détection relève de la brique 13b, en attente.
- **Portée** : absente quand le verrou ne la donne pas. Pour Maven, elle n'est que dans le SPDX.
- **Redirections** : suivies par plusieurs vrais binaires, même hors du mandataire ; non mesuré pour Maven. Le contrôle du fichier contre le verrou reste le même.

## Décidé, pas encore fait

1. Trois retouches, groupées au prochain changement de l'outil et suivies d'un seul rejeu : liste des licences SPDX 3.29.0, relation `PROVIDED_DEPENDENCY_OF` pour Maven `provided`, Go 1.27.5. *(**Fait** le 2026-12-23T21:43:30Z : rejeu 46 égal au 45 aux aléas connus près, binaire `a1f65bbb…` en vigueur ; voir [cadrage-trois-retouches.md](../../poc/benchmarks/remplacant-go/cadrage-trois-retouches.md).)*
2. L'image avec son propre verrou Nix, à jour. *(**Construite et essayée sur l'hôte** le 2026-12-23T22:02:07Z, publiée dans Zot pour le pod d'essai le 2026-12-23T22:34:49Z, sans tag ni signature ; avant une signature, il était prévu d'attendre openssl 3.5.10 dans `nixos-26.11`, puis de monter le verrou ; relevé du 2026-12-23T22:56:16Z : la 3.5.10 n'y est pas, sans date, et deux failles demandent une 3.5.11 non publiée ; condition tranchée par le propriétaire, « Trier les avis (Reco.) » : **tri fait** le 2026-12-23T23:09:55Z, 168 avis dont 45 que Grype taisait, aucun KEV, 25 atteints ou non écartés plus un inconnu de Grype, effet : la demande échoue (mesuré pour deux archives npm, lu pour le reste) ; **validé par le propriétaire** (« Valider le tri (Reco.) », relevé 2026-12-23T23:35:00Z) : [tri](../../poc/benchmarks/remplacant-go/cadrage-tri-avis.md), [cadrage](../../poc/benchmarks/remplacant-go/cadrage-image-prefetch.md).)*
3. Avant tout service : donner au dossier des sources le nom du projet, car il devient la racine du SBOM (`depot` dans la tâche actuelle). *(**Fait dans la tâche d'essai**, jouée sur l'hôte puis dans un pod le 2026-12-23 : racine `sample-app` ; ni signée ni en service : [cadrage](../../poc/benchmarks/remplacant-go/cadrage-pod-closure.md).)*
4. Avant tout service deb : écrire `debs.lock.yaml` dans la chaîne. Seul un script de banc le tire aujourd'hui de `verrou-deb.txt`.

## Conséquences

- **En service, rien ne change** : `prefetch-gomod` garde Hermeto 0.64.0. Y mettre closure demande un pod d'essai réussi *(**fait** le 2026-12-23T22:44:06Z, gomod et npm, forme native `closure fetch`, hors de Tekton ; réserve : DNS refusé au pod pendant ses dix premières secondes, cause déduite et à revérifier au prochain pod ; additif du 2026-12-25 : revu à 10:26Z, dix minutes après le démarrage du réseau, mêmes octets et aucun refus DNS, un seul essai ; étape close le 2026-12-23T22:49:36Z, « Clore avec réserve (Reco.) » : [cadrage](../../poc/benchmarks/remplacant-go/cadrage-pod-closure.md))*, une image et une tâche signées *(additif du 2026-12-24 : la **tâche** est signée le 2026-12-24T09:01:24Z, sur accord du propriétaire ; l'image ne l'est pas, comme aucune image d'outils de la plateforme : la tâche signée l'épingle par digest ; son bundle n'est pas publié : [cadrage](../../poc/benchmarks/remplacant-go/cadrage-signature-tache.md))* *(additif du 2026-12-25 : `publier-fermeture` version 3, qui refuse une fermeture avec refus, est essayée en pod puis signée à 11:06:06Z, sur accord ; bundle non publié : [cadrage](../../poc/benchmarks/remplacant-go/cadrage-publier-fermeture.md))* *(additif du 2026-12-25 : les deux bundles et une pipeline d'essai signée sont publiés au tag `closure` ; un PipelineRun réussi à 12:54:29Z, provenance signée par Chains et horodatée, un seul run, gomod et npm : [cadrage](../../poc/benchmarks/remplacant-go/cadrage-tekton.md))*, une entrée dans la liste revue de la porte, et un accord du propriétaire à chaque étape.
- **Coût d'entretien, compté** : 27 990 lignes de Go hors tests et 7 247 de tests ; aucune relecture indépendante du code retrouvée ; un rejeu complet d'environ une heure et 60 Go à chaque changement. Juger ce coût acceptable revient au propriétaire.
- **Versions étroites** : une montée de npm, pip, rubygems ou Maven demande une mesure et un rejeu. Node 22 n'est plus maintenu après le 2027-04-30.
- **Un scan rpm sans `--distro` n'affiche aucune faille**, sans erreur. Le refuser relève de la décision D14 de la brique 07a, reportée au premier scan de rpm.
- **Hermeto reste à suivre** tant qu'il sert : au 2026-12-23, la 0.64.0 est dans les plages de trois avis publics corrigés en 0.65.1. Ils touchent bundler, pnpm et yarn, pas gomod ni npm.
- **Plan de sortie** : garder Hermeto, toujours en service. closure n'étant branché nulle part, y renoncer ne touche pas la plateforme.
- **À la fusion** : inscrire cet ADR dans l'index, sur la branche principale.

---

# Historique : texte d'origine et additifs, inchangés

# ADR 0009 : remplaçant de Hermeto écrit en Go, et gel de `fermer.py`

- **Statut** : **Proposé** *(additif du 2026-12-04T00:07:24Z : option O3 en Go retenue par le propriétaire, « je valide », avec l'état en vigueur ; le passage à « Accepté » n'est pas demandé, voir l'additif en fin de texte)*. Aucune décision n'était prise à la rédaction. Rien n'est modifié ailleurs : ni les autres ADR, ni l'index (`README.md` de ce dossier, comme pour l'ADR 0008), ni la plateforme en service. Faisable n'est pas adopté.
- **Date** : 2026-12-03, rédaction commencée à 23:09:23Z (`date -u`)
- **Décideurs** : propriétaire du projet
- **Cadrage** : [`poc/benchmarks/remplacant-go/README.md`](../../poc/benchmarks/remplacant-go/README.md) ; prédictions à part, [`predictions.md`](../../poc/benchmarks/remplacant-go/predictions.md)

## Contexte

Le propriétaire demande d'évaluer un remplaçant de Hermeto écrit en Go. Il récupère les dépendances hors réseau d'après les verrous, contrôle chaque paquet contre le verrou sans empreinte prise au premier téléchargement, et produit des SBOM CycloneDX avec l'arbre complet et les licences. Il couvre au moins les types de Hermeto.

**Le gel en vigueur.** Le 27/11, le propriétaire a fixé un critère : « ça vaut le coup si on sait reprendre un projet ou des briques open source, si c'est pour au final réécrire hermeto... ». Conséquence écrite : `fermer.py` n'est plus étendu ([`fermetures/README.md`](../../poc/benchmarks/fermetures/README.md), l. 2377 et 2378). Hermeto n'est pas écarté : il reste la référence et le repli (l. 2382).

**La lettre et la raison du gel.** La lettre vise `fermer.py`, en Python, qu'un outil en Go n'étend pas. La raison est le critère, qui vise toute réécriture de Hermeto. **C'est le critère que cet ADR demande de lever ou non**, pas seulement la lettre.

**Deux moitiés** (cadrage, section 2) :
- **R, récupérer et contrôler** : c'est la partie « réécrire Hermeto ». `fermer.py` la fait déjà, au code gelé `2c396824` : 21 clés pour 19 lecteurs de verrou, 177 refus tenus un à un (`mutations-11`). Il a été joué une fois dans la plateforme, en essai, sans entrer en service : PipelineRun `sans-hermeto-prefetch-1`, bundles `sans-hermeto` et fermeture `essai@51a822e6` dans Zot (l. 2187, 2370). La liste revue de la porte a été retirée (l. 2347).
- **S, SBOM** : générateur de chaque écosystème, contrôle que son SBOM n'est pas appauvri, sinon écriture depuis le verrou et les métadonnées. Le README la dit commune à tout candidat (l. 2714).

**Faits établis qui pèsent** :
- **Hermeto** écrit 0 licence et 0 arête pour chaque type mesuré (synthèse du 01/12, l. 5897). Il accepte avec un avertissement une entrée sans empreinte pour npm, pnpm, uv, bundler, et pip sans `--hash` (l. 2996 à 3003). Il est sous GPL-3.0-only (l. 2727). Le service est en 0.64.0, dans les plages de trois avis corrigés en 0.65.1 (l. 2743 à 2747).
- **Les générateurs de chaque écosystème** donnent l'arbre et les licences déclarées. Plusieurs se dégradent en code 0 hors de leur environnement (cadrage, section 4).
- **Le critère « au moins Hermeto »** et le refus de toute entrée sans empreinte se contredisent pour certains projets : K2 aurait refusé 2 SBOM gomod, 1 npm, 1 pip et 2 uv du corpus (l. 3136). Le cadrage lit « couvrir » comme « lire les mêmes types et formats de verrou » ; cette lecture revient au propriétaire.
- **Le motif du choix de Go** n'est pas écrit dans la demande. Cet ADR ne le suppose pas.
- **Nix** : la position provisoire « nixpkgs pour base, au plus nos recettes pour les logiciels livrés » n'est pas touchée. Nix comme récupérateur n'est pas une option de cet ADR ; il reste jugé dans le README des fermetures et sur la branche Nix. Si la chaîne d'outils ou les générateurs viennent de nixpkgs, les constats M2 et DC1 s'appliquent, avec la parade `hashedMirrors = []` (cadrage, section 1, contrainte C).
- **Classe 4 dans la moitié S** : lancer un générateur relance l'outil de l'écosystème sur le projet (Maven le construit). Le repli depuis le verrou ne lance rien (cadrage, section 4).

## Options

Les pièces sont comptées sur ce qui existe, jamais en heures (même règle que le chiffrage du 27/11, l. 3055 à 3061).

### O1 : gel tenu, « Hermeto + contrôles »

- **Lève** : les manques lus de b, par K2 (aucun format de verrou) et K3 (`pnpm-lock.yaml`, `Gemfile.lock`) ; les trois avis, par une montée en 0.65.1 (l. 3136 à 3150).
- **Ne lève pas** : l'arbre et les licences (but 2) ; les N de go, yarn 1, yarn 2+ et cargo ; R1 (`.pom` de Maven), R2 (`GOTOOLCHAIN=auto`), R3 (`cargo vendor`) ; la licence GPL ; la dépendance à l'amont.
- **Pièces** : K1 existe (58 lignes, tâche de la 06) ; K2 ; K3, 2 formats ; une montée de version, sans analogue mesuré (l. 3169).
- **Critère du 27/11** : respecté.

### O2 : gel tenu pour la moitié R ; moitié S seule

La moitié S est écrite autour d'un récupérateur existant (Hermeto aujourd'hui).
- **Lève** : l'arbre et les licences déclarées, là où le générateur tourne sur la fermeture de ce récupérateur. Pour `gomod`, le `run.sh` du propriétaire a fait tourner `cyclonedx-gomod` sur le cache de Hermeto, et le SBOM hors réseau sur la sortie de Nix lui est identique (l. 5911). Que ce passage du propriétaire ait été hors réseau n'est pas écrit : sur le cache de Hermeto, le hors réseau est **déduit**. **Démenti pour yarn 4** : le plugin échoue sur le cache de Hermeto (« Missing sources », C2, l. 3627 à 3635). Les autres types : N.
- **Ne lève pas** : tout ce que O1 ne lève pas pour la moitié R.
- **Pièces** : par type, un générateur à épingler, l'environnement qu'il exige, le contrôle d'appauvrissement (cadrage, section 5) et un repli. 11 types de langage, plus rpm selon la lecture retenue.
- **Critère du 27/11** : à juger par le propriétaire. La moitié S enveloppe des générateurs open source ; elle ne réécrit pas la récupération.

### O3 : port complet en Go (moitiés R et S)

- **Lève** : tous les buts, sous réserve des témoins ; le contrôle par paquet, avec refus ou complément relu ; la licence GPL ; la classe 4 hors yarn 4 (cadrage, section 3).
- **Ne lève pas** : yarn 4 reste ouvert (zip de yarn, registre, ou yarn lancé) ; R1 reste un complément à relire pour chaque `.pom`.
- **Pièces** :
  - **référence à porter** : 3 071 lignes de Python (`fermer.py` 1 434, `verrous/` 1 637), dont `au_dela.py` (250 lignes) sert des types hors de Hermeto ;
  - **177 refus** à reproduire ;
  - **bancs à réécrire** : `essai_fermer.py` (61 essais), `essai_lecteurs.py` (13), `reel.py` (13 projets réels), `hors_reseau.py`, `hors_reseau_git.py`, `vendor_go.py` et `sample_app.py` importent `fermer.py` comme module Python ; `mutations.py` modifie son code Python (relevé du 03/12). Aucun ne lance l'outil en boîte noire. Leurs cas, le corpus et les oracles se reprennent ;
  - **moitié S**, comme O2 ;
  - **place dans la plateforme** : analogue mesuré, 7 étapes, 7 scripts (2 336 lignes), 88 journaux (l. 3176, 3320).
- **Bibliothèques** : `golang.org/x/mod` v0.43.0 (h1 par `sumdb/dirhash`), `cyclonedx-go` v0.12.0 (écriture en 1.6 explicite, défaut 1.7), `packageurl-go` v0.1.7. Lecteurs de verrous existants en Go : Trivy, osv-scalibr, Syft, tous Apache-2.0 ; leurs empreintes, leurs arêtes et le poids de leurs dépendances sont N (cadrage, section 7).
- **Critère du 27/11** : c'est une réécriture de Hermeto. L'option demande de **lever le critère** pour la moitié R.

### O4 : dégel du Python

`fermer.py` est étendu pour la moitié S (et rpm selon la lecture retenue).
- **Lève** : comme O3. La moitié R existe et elle est mesurée.
- **Ne lève pas** : comme O3.
- **Pièces** : la moitié S, comme O2 ; aucun port.
- **Critère du 27/11** : lève la **lettre** du gel, et le critère pour la moitié R.

## Décision

**Aucune.** Le propriétaire choisit une option, ou aucune. Aucune option n'est préférée dans ce texte.

## Conséquences (y compris le plan de sortie)

- **Toutes les options** : Hermeto reste la référence et le repli (décision du 27/11). La tâche `prefetch-gomod` en service n'est pas touchée tant qu'un remplaçant n'a pas tenu les témoins du cadrage (section 6).
- **O2, O3, O4** : la moitié S doit écrire du CycloneDX 1.6 (Grype 0.104.1 refuse le 1.7) et ne jamais se fier au code 0 d'un générateur.
- **O3 et O4** : ce que le verrou ne porte pas (cadrage, section 3) demande une politique, type par type : refus, ou complément relu. L'option `--proposer` de `fermer.py` est un premier relevé et ne vaut pas complément.
- **Plan de sortie** : revenir à Hermeto, toujours en service. Pour O3 et O4, la sortie retire une tâche de la liste revue de la porte. Le 27/11, cette liste a été préparée puis retirée, sans avoir été posée (l. 2347).
- **Suite à sec possible quelle que soit l'option** : le relevé J1 du cadrage (section 9), sur les prédictions écrites avant lui.

## Additif du 2026-12-03T23:25:15Z : « mieux que Hermeto », langage ouvert

Le propriétaire précise le but (mots tels quels dans l'additif du cadrage) : faire **mieux** que Hermeto, ne pas être bloqué par les langages qu'il ne gère pas, des SBOM avec arêtes, **portée** (build, test, run…) et licences, en **SPDX ou CycloneDX**. Il doute que Go soit le meilleur langage.

- **Le titre « écrit en Go » n'est plus le cadre** : il est gardé tel quel, le langage est ouvert. Les options O1 à O4 restent valables ; O3 devient « port complet dans un autre langage ».
- **Règle de choix proposée, à trancher** : Go si un lecteur existant (osv-scalibr, Trivy ou Syft) rend, sans tirer tout son module, l'empreinte, les arêtes et la portée pour au moins N types ; sinon Python par O4, seul candidat dont la moitié R est mesurée. Rust : rien lu.
- **Formats** (lu dans les schémas, non mesuré) : SPDX 2.3 et 3.0.1 portent la portée sur la relation ; CycloneDX 1.6 et 1.7 seulement sur le composant (`required` ou `excluded`), sans séparer build et test. La lecture de SPDX 2.3 par Grype 0.104.1 est N.
- **Le gel et le critère du 27/11 ne sont pas levés** par cette précision : la question reste au propriétaire.

## Additif du 2026-12-03T23:51:53Z : outil à nous, sans lecteur ni générateur tiers

**Mots du propriétaire**, tels quels (après J1) :

> « non on developpe dans un langage qui télécharge les dépendances comme le fait hermeto et génère les depndances comme le fait hermeto
> on utilise pas syft ou autre »

**Lecture**, à confirmer par le propriétaire :
- **O1** (Hermeto + contrôles) et **O2** (moitié S autour de générateurs ou de lecteurs tiers) sont écartées : l'outil récupère et écrit le SBOM lui-même, comme Hermeto.
- **Restent O3** (port dans un autre langage) **et O4** (dégel de `fermer.py`, en Python). Le langage n'est pas choisi.
- **Le critère du 27/11** (« si c'est pour au final réécrire hermeto ») est levé de fait pour ce remplaçant : c'est une lecture de ce message, pas une décision écrite. La lettre du gel ne tombe que si O4 est retenue.
- **La règle de choix du langage** de l'additif de 23:25:15Z tombe : elle portait sur la reprise de lecteurs tiers.
- **La moitié S** devient le repli du cadrage (section 4) : arbre, portée et licences déclarées tirés du verrou, des manifestes et des métadonnées des paquets contrôlés. Aucun générateur n'est lancé : la classe 4 de la moitié S disparaît, sauf là où la portée ou l'arbre exigerait d'évaluer un fichier du projet (`Gemfile`, patchs intégrés et `resolutions` de yarn berry).

## Additif du 2026-12-04T00:00:07Z : le motif de Go, et la recommandation révisée

**Mots du propriétaire**, tels quels :

> « Go = un seul binaire et plus rapide
> Pourquoi python et pas rust ou go ?
> Et hermeto ne gère pas les licences, ni les arretes des sbom, ni leur type, etc »

> « en gros quel langage est le mieux à meme de remplir la tache pour le remplacement de hermeto ? »

**La recommandation Python (O4), donnée en séance le 03/12 et validée alors par le conseiller, n'est plus tenue.** Elle reposait sur un seul argument, l'existant : la pièce R mesurée de `fermer.py`. Ce n'est pas une qualité du langage, et « un seul binaire » est un critère que Python ne remplit pas (un interpréteur dans l'image).

**Recommandation révisée, relue par le conseiller : Go (O3).** Elle découle du critère du propriétaire et d'un contrôle des bibliothèques standard (03/12), pas de J1 :
- **Go** (`go list std`, go 1.24.7 du poste) : `net/http`, `crypto/tls`, `crypto/sha256`, `crypto/sha512`, `crypto/sha1`, `crypto/md5`, `archive/zip`, `archive/tar`, `compress/gzip`, `encoding/json`, `encoding/xml`, `os/exec`, `go/build`, `go/parser`. Manquent : TOML et YAML.
- **Rust** (sources de std 1.99.1 du poste) : `net` n'a que TCP, UDP et les adresses ; `hash` n'a que les fonctions des tables ; aucun HTTP, TLS, SHA, JSON, zip, tar ni gzip. Le socle de l'outil passe par des crates tierces. Rust n'est écarté que si les bibliothèques tierces le sont ; sinon, rien n'est lu.
- **Précédent** : l'attesteur de l'ADR 0008, en Go, bibliothèque standard seule, `CGO_ENABLED=0`, `GOPROXY=off`, construit hors réseau en un binaire (`poc/benchmarks/argo/construire-images.sh`, l. 9 et 12).
- **« Plus rapide »** : non mesuré (N).

**Prix de Go, en pièces comptées** :
- port de la pièce R : 3 071 lignes, 19 lecteurs, 177 refus ;
- à écrire faute de bibliothèque standard : un lecteur TOML (Python a `tomllib`), un lecteur YAML strict (281 lignes chez nous), le h1 de Go (une dizaine de lignes dans `fermer.py`) si `golang.org/x/mod` n'est pas permis ;
- essais et mutations à réécrire.
- Les pièces S (arbre, portée, licences) et E (environnement) sont à écrire dans tous les langages : Hermeto n'écrit ni licence, ni arête, ni type d'arête.

**Ce que Go garde de l'existant** :
- `fermer.py` reste **l'oracle**, gelé : il n'est pas étendu, la lettre du gel tient. Le point « dégel explicite » ne valait que pour O4.
- `empreintes.py`, `comparer_fermetures.py` et `comparer_boms.py` n'importent pas `fermer.py` (relevé du 04/12) : ils comparent la sortie d'un outil Go à celle de `fermer.py` sans réécriture.

**Ouvert** :
- **« ou autre »** : sans bibliothèque tierce, l'outil n'a aucune dépendance et se construit sans lui-même ni Hermeto, mais TOML, YAML et h1 sont à écrire ; avec `x/mod`, un lecteur TOML ou YAML, il lui faut une fermeture pour se construire ;
- **« comme le fait Hermeto »** : un binaire qui lance go, cargo ou yarn n'est plus seul ; même résultat, ou même méthode ;
- **l'image** : un binaire n'entre pas par la ConfigMap de la tâche (`tache.py` la mesure face à un plafond de 1 Mio), et le levier (c) du 10/11 refuse une image d'outils construite avec le réseau. Qui la construit (chaîne de la plateforme ou Nix) est ouvert.

## Additif du 2026-12-04T00:02:57Z : bibliothèques tierces admises

**Mots du propriétaire**, tels quels : « donc go te semble plus pertinent ? oui tierces admises ».

**Lecture** : « on utilise pas syft ou autre » vise les outils (lecteurs et générateurs tiers) ; les bibliothèques sont admises.

**Effets** :
- **Rust n'est plus écarté par sa bibliothèque standard** : HTTP, SHA, JSON et archives viennent de crates. La comparaison avec Go porte alors sur ce qui reste propre à chacun.
- **Ce qui reste propre à Go**, relevé le 03/12 et le 04/12 :
  - `golang.org/x/mod` v0.43.0, de l'équipe Go : h1 (`sumdb/dirhash`), règles des zips de modules (`zip`), `go.mod` (`modfile`), chemins (`module`). Côté Rust, aucun crate trouvé pour le h1 ou les règles des modules Go (crates.io, 4 recherches, 5 résultats chacune ; borne : recherche courte) ;
  - `go/build` et `go/parser` en standard : la séparation test et exécution des modules Go (l. 3600 du README des fermetures) se lit sans lancer go ;
  - le précédent de l'attesteur ; la préférence du propriétaire.
- **Formats** : `spdx/tools-golang` v0.5.7 couvre SPDX 2.1 à 2.3 (`spdx/v2/v2_1`, `v2_2`, `v2_3`), qui portent le type d'arête ; SPDX 3 n'y est pas à l'étiquette ; `cyclonedx-go` v0.12.0 écrit le 1.6.
- **Prix** : TOML, YAML et h1 ne sont plus à écrire *(corrigé à 00:05:08Z : aucune bibliothèque TOML ni YAML n'est choisie ni lue, N ; `encoding/json` accepte les clés en double, testé, donc ce refus reste à écrire ; licence de `spdx/tools-golang` lue : code sous Apache-2.0 ou GPL-2.0-or-later, au choix ; état consolidé : `poc/benchmarks/remplacant-go/etat-en-vigueur.md`)*. Reste le port de la pièce R (3 071 lignes, 19 lecteurs, 177 refus) et l'écriture de S et E.
- **Nouvelle contrainte** : l'outil a ses propres dépendances. Il lui faut une fermeture contrôlée pour se construire hors réseau (`go.sum` et dossier `vendor/` relu, ou fermeture produite par la plateforme), sans dépendre de lui-même au premier passage.
- **Toujours ouvert** : « comme le fait Hermeto » (résultat ou méthode) ; qui construit l'image ; « plus rapide » non mesuré.

## Additif du 2026-12-04T00:07:24Z : option retenue

**Décision du propriétaire** : « je valide », réponse à « Retenez-vous O3 en Go et validez-vous cet état ? ». Option **O3 en Go** retenue ; l'[état en vigueur](../../poc/benchmarks/remplacant-go/etat-en-vigueur.md) est validé ; le critère du 27/11 est levé par écrit pour ce remplaçant. `fermer.py` reste gelé et sert d'oracle ; Hermeto reste la référence et le repli en service. Le statut « Accepté » n'a pas été demandé : il reste à poser par le propriétaire. Questions 2 à 9 de l'état : ouvertes.

## Additif du 2026-12-04T15:57:56Z : yarn 2+ exécuté au prefetch, sans commande tierce

**Décisions du propriétaire** :
- « Exécuter yarn », réponse à « Pour yarn 2+, on garde le refus ou on exécute yarn au prefetch comme Hermeto ? ». La
  question faisait suite à deux mesures : yarn 4.18.0 refuse un registre `file:`, et un registre HTTP pendant la construction
  est écarté.
- « mais comme les autres gestionnaires de paquets il faut s'assurer de bloquer les commandes des paquets tiers ! »

**Effet** : la règle « aucun gestionnaire de paquets exécuté » (règle de `fermer.py`, reprise par l'outil) cède pour ce seul
type, au prefetch seulement. Ce qui l'encadre :
- `fetch` reste inchangé : il vérifie les archives contre le registre, avec la somme du verrou « différée ».
- yarn convertit ensuite lui-même ces archives en zips, et contrôle les sommes de `yarn.lock` (sha512 du zip : 619 sur 619,
  mesuré à 15:5xZ).
- yarn ne joint qu'un registre en boucle locale qui sert les fichiers recontrôlés, sur une copie jetable des sources.
- Aucune commande de paquet tiers : refus avant yarn des protocoles `exec:`, git, http, `file:`, `portal:`, `link:`, des
  greffons, de `yarnPath` et des clés de `.yarnrc.yml` hors liste blanche ; scripts, construction et contraintes coupés.
- Des canaris établissent chaque protection, avec un témoin qui montre que le canari se déclenche quand elle est coupée.

Statut inchangé : **Proposé**.

*Correction du 2026-12-04, 16:46Z, sur avis du conseiller* : « yarn ne joint qu'un registre en boucle locale » est trop fort.
yarn y est **dirigé** par son `.yarnrc.yml` réécrit ; rien ne l'empêche de joindre autre chose dans un pod, et corepack
télécharge yarn lui-même. Les 3 zips de paquets conditionnels n'ont pas de somme dans `yarn.lock` : leur preuve remonte à
l'empreinte de l'archive, donnée par le complément (premier usage), et yarn ne les contrôle pas à la construction. La porte
de `yarn.lock` lit désormais le verrou comme un document YAML et refuse toute entrée hors des formes exactes admises
(`npm:` sans suffixe, `workspace:`, correctifs intégrés à yarn). Statut inchangé : **Proposé**.

## Additif du 2026-12-04T19:38:20Z : mandataire de registres honoré

**Décisions du propriétaire** : « Les honorer » (mandataire `HERMETO_*__PROXY_URL`, cadrage Konflux), puis « Oui, le
mandataire ». **Effet** : la liste d'hôtes revue s'ouvre, pour une demande, à l'origine et au préfixe de chemin exacts du
mandataire configuré (https seul) ; ce n'est pas écrit dans `closure.json`. Chaque fichier reste contrôlé contre le verrou,
sans repli direct. Phase 1 : npm, pnpm, yarn 2+, bundler, gomod ; pip et cargo avec mandataire, identifiants et http sont
refusés (code 8). Détail et prédictions : [cadrage-mandataire.md](../../poc/benchmarks/remplacant-go/cadrage-mandataire.md).
Statut inchangé : **Proposé**.

## Additif du 2026-12-04T21:15:10Z : mandataire, phase 2 (pip et cargo)

**Décisions du propriétaire** : « Oui, phase 2 » ; « Vrai Nexus (Recommandé) » pour le banc (Nexus 3.94.0 tiré par son
digest, EULA acceptée, lecture anonyme). **Effet** : pip et cargo sont servis par leur mandataire. Le « préfixe exact » de
la phase 1 s'élargit pour pip aux fichiers que rend l'index du mandataire. Ils doivent être sur la même origine et sous le
chemin du mandataire privé de son `simple/` final, et seule une URL rendue par l'index y est admise, jamais une URL écrite
dans les sources. Pour pip, l'URL de fichier enregistrée est celle du mandataire. Cargo garde les URL de crates.io et
contrôle le `dl` du mandataire. Détail : [cadrage-mandataire-2.md](../../poc/benchmarks/remplacant-go/cadrage-mandataire-2.md).
Statut inchangé : **Proposé**.

*Validation du 2026-12-04 (relevé à 22:05:48Z)* : « Je valide », en réponse à « Tu valides les choix de session du mandataire
(https seul, dl même origine, préfixe pip) ? ». Choix validés :
- https seul ;
- `dl` de cargo sur l'origine du mandataire (un CDN est refusé) ;
- index pip renvoyant vers une autre origine refusé ;
- préfixe des fichiers pip élargi au chemin du mandataire privé de son `simple/` final ;
- `{sha256-checksum}` refusé ;
- identifiants du mandataire et listes gomod refusés.

Détail : [verdicts-mandataire-2.md](../../poc/benchmarks/remplacant-go/verdicts-mandataire-2.md). Statut inchangé : **Proposé**.

## Additif du 2026-12-04T22:42:36Z : entrées `file` restées dans la racine

**Décision du propriétaire** : « Entrées file racine », en réponse à « Que fait-on ensuite pour closure ? ».

**Effet** : une entrée `file` (npm `file:`, yarn 1, pnpm `tarball: file:`, uv `path`, poetry `file`) restée dans les sources
doit exister. Chaque empreinte que donne le verrou doit correspondre au fichier ; un dossier n'est admis que sans empreinte.
Sinon, toute la lecture est refusée (code 5 par la façade).

**Invariant** : une empreinte écrite dans le SBOM pour ces composants a été vérifiée sur les octets des sources.

**Écarts** : l'oracle et Hermeto 0.64.0 ne contrôlent ni existence ni empreinte. Ils rendent le code 0 sur une archive
absente ou altérée (mesuré), et Hermeto n'écrit pas d'empreinte pour ces composants.

Détail : [cadrage-file-racine.md](../../poc/benchmarks/remplacant-go/cadrage-file-racine.md) et
[verdicts-file-racine.md](../../poc/benchmarks/remplacant-go/verdicts-file-racine.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-04 (relevé à 23:13:22Z)* : « Je valide », en réponse à « Tu valides les deux choix de session des
entrées file ? ». Choix validés : un dossier qui porte une empreinte est refusé ; les empreintes faibles sont vérifiées, sans
en exiger une forte. Statut inchangé : **Proposé**.

## Additif du 2026-12-04T23:52:09Z : entrées `local` confinées aux sources

**Décision du propriétaire** : « Entrées local » (relevé à 23:16:27Z).

**Mesuré avant code** : closure admettait un chemin `local` hors des sources pour uv (`editable`, `directory`, `virtual`),
poetry `directory`, Pipfile `path`, composer `path` et bundler `PATH`, façade comprise pour bundler (code 0). Hermeto
0.64.0 le refuse pour x-uv et bundler. npm, pnpm et yarn 1 le refusaient déjà.

**Effet** : pour ces cinq types, une entrée `local` qui porte un chemin passe la forme et le confinement des entrées
`file`, avec les mêmes messages. `.` reste admis ; un chemin vide ou absolu est refusé. Un refus refuse toute la lecture :
code 5 par la façade. L'existence n'est pas contrôlée.

**Écarts** : l'oracle ne contrôle rien. Hermeto admet le chemin vide, que closure refuse.

Détail : [cadrage-local-racine.md](../../poc/benchmarks/remplacant-go/cadrage-local-racine.md) et
[verdicts-local-racine.md](../../poc/benchmarks/remplacant-go/verdicts-local-racine.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-05 (relevé à 09:29:38Z)* : « Oui », en réponse à « Tu valides les deux choix (pas de contrôle
d'existence, chemin vide refusé), ou tu veux qu'on vérifie aussi que le dossier existe ? », après l'avis du conseiller.
Choix validés : l'existence d'un dossier `local` n'est pas contrôlée ; le chemin vide est refusé. Statut inchangé :
**Proposé**.

## Additif du 2026-12-05T10:35:57Z : formes d'entrée de Pipfile.lock

**Décision du propriétaire** : « Oui pipfile d'abord » (relevé à 09:58:18Z).

**Mesuré avant code** : toute entrée de `Pipfile.lock` autre que `git` ou `version` devenait un composant interne sans URL,
code 0. C'était le cas d'une archive distante `file` (même avec son empreinte : rien de téléchargé ni de vérifié), d'un autre
VCS (`hg`), de `{}`, de `markers` ou d'`index` seuls.

**Effet** :
- `path` seul reste `local`.
- `file` seul devient une entrée `url` (URL `http` ou `https` avec un hôte), téléchargée et vérifiée, ou une entrée `file`,
  confinée et vérifiée par `checkFile`.
- Plusieurs empreintes d'un même algorithme sont refusées.
- Toute autre forme refuse la lecture : « unexpected form ».

**Écarts** : l'oracle garde l'ancien comportement. Hermeto ne lit pas Pipfile.

Détail : [cadrage-pipfile-formes.md](../../poc/benchmarks/remplacant-go/cadrage-pipfile-formes.md) et
[verdicts-pipfile-formes.md](../../poc/benchmarks/remplacant-go/verdicts-pipfile-formes.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-05 (relevé à 11:08:18Z)* : « Ok », en réponse à « Tu valides ces trois choix, ou tu préfères que `file` soit refusé lui aussi au lieu d'être téléchargé ? » Choix validés : une forme inconnue est refusée ; `file`
est servi ; plusieurs empreintes d'un même algorithme sont refusées. Statut inchangé : **Proposé**.

## Additif du 2026-12-05T12:54:48Z : entrées `local` de développement

**Décision du propriétaire** : « On corrige d'abord » (relevé à 11:58:42Z).

**Mesuré avant code** : les six lecteurs pour lesquels `dev` est lu dans le verrou (règle Q10) ne le donnaient jamais à
leurs entrées `local`. Une entrée `file` de poetry en groupe dev était même déclarée `required` dans le SBOM.

**Effet** : pour Pipfile, composer et poetry, les entrées `local` (et `file` de poetry) gardent `dev`. Dans le SBOM, elles
portent `supply-chain:dev` et la portée `excluded`.

**Hors du chapitre** : npm, pnpm et yarn, dont le `dev` est calculé par paquet ou par atteignabilité. Une entrée `local` de
production reste sans portée.

**Écarts** : l'oracle garde ces entrées sans `dev`.

Détail : [cadrage-local-dev.md](../../poc/benchmarks/remplacant-go/cadrage-local-dev.md) et
[verdicts-local-dev.md](../../poc/benchmarks/remplacant-go/verdicts-local-dev.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-05 (relevé à 13:10:16Z)* : « Oui je valide », en réponse à « Tu valides les trois choix tels quels, ou tu préfères qu'on ouvre ensuite le chapitre `required` pour les paquets internes de production ? » Choix validés : le périmètre Pipfile, composer
et poetry ; npm, pnpm et yarn hors du chapitre ; la règle de portée du modèle inchangée (une portée absente vaut `required`
d'après le schéma CycloneDX 1.6). Statut inchangé : **Proposé**.

## Additif du 2026-12-05T13:55:44Z : paquets locaux de développement de npm, pnpm et yarn

**Décision du propriétaire** : « On traite d'abord tous les autres » (relevé à 13:16:33Z).

**Mesuré avant code** : sur de vrais verrous écrits hors réseau par npm 10.9.4, pnpm 12.26.0 et yarn 4.18.0, aucun paquet
local de développement ne portait `dev`. Hermeto 0.64.0 marque pourtant celui de npm `cdx:npm:package:development`.

**Effet** : un paquet local pris comme dépendance reçoit le `dev` que son lecteur calcule pour ses autres entrées. La
racine et les espaces de travail ne le reçoivent jamais. Pour npm, la façade écrit maintenant la même propriété que Hermeto,
avec la portée `excluded`.

**Écarts** : c'est le premier écart voulu avec l'oracle sur les corpus.
- Une entrée change : react, `link:` en `devDependencies`.
- `diff_lecteurs.py` le compte à part : 1 cas, et 19 altérations, avec 0 ÉCART.

Détail : [cadrage-local-dev-js.md](../../poc/benchmarks/remplacant-go/cadrage-local-dev-js.md) et
[verdicts-local-dev-js.md](../../poc/benchmarks/remplacant-go/verdicts-local-dev-js.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-05 (relevé à 19:43:24Z)* : « Je valide », en réponse à « Tu valides que l'écart voulu soit compté à
part, ou tu préfères le laisser en ÉCART ? ». Choix validé : l'écart voulu est compté à part dans `diff_lecteurs.py`, sans
être masqué. Les valeurs attendues (1 sans altération, 19 en altérations) se lisent sur la ligne « total » du rejeu. Statut
inchangé : **Proposé**.

## Additif du 2026-12-05 : chapitre generic

**Décisions du propriétaire** :
- « On passe au chapitre generic » (relevé à 19:46:00Z) ;
- « (c) closure-1.0 » (20:07:11Z) pour l'emplacement des champs étendus ;
- « Refuser, compté à part » pour le volet 3 et « Refuser hors closure-1.0 » pour les champs étendus des autres versions
  (20:24:20Z).

**Effet** :
- **Façade** : elle range comme Hermeto sous `deps/generic/<nom>`, artefacts maven et sous-chemins compris, et refuse avant
  tout téléchargement un nom hors du dossier ou en double.
- **Format `closure-1.0`** : il déclare `purl`, `cpe`, `license` et `scope`. Le composant prend la forme que Grype lisait le 27/11
  (`library`, version, PURL typé ou CPE) : c'est la réponse à l'objection « on ne peut pas ajouter de version à généric ». La
  remontée des avis n'est pas mesurée (base de Grype absente du poste).
  L'identité est marquée déclarée, seule l'empreinte est vérifiée. Hermeto refuse ce format.
- **Classifier maven** : il entre dans le PURL.
- **Verrou sans liste `artifacts`** : il est refusé au lieu de donner une fermeture vide.

**Écarts avec l'oracle** : « artifacts absente », compté à part (15 en altérations). Le classifier et les champs hors
`closure-1.0` n'en ajoutent aucun.

Détail : [cadrage-generic.md](../../poc/benchmarks/remplacant-go/cadrage-generic.md) et
[verdicts-generic.md](../../poc/benchmarks/remplacant-go/verdicts-generic.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-05 (relevée à 21:01:48Z)* : les cinq choix de session du chapitre generic (champ `version` retiré,
`auth` refusé en `closure-1.0`, `purl` refusé sur maven, portée `dev` ou `build`, refus de la façade pour une adresse en double
et un nom non relié) sont validés. Le complément du rejeu 19 est accepté. Statut inchangé : **Proposé**.

## Additif du 2026-12-05 : chapitre C13

**Décisions du propriétaire** :
- « C13 (Recommandé) », en réponse à « Que fait-on ensuite pour closure ? » ;
- « Tous refusés » pour deux contenus et « Refuser les deux » pour un même contenu à deux adresses (relevé à 21:16:36Z).

**Effet** :
- **Chemins partagés** : des artefacts différents de `artifacts.lock.yaml` qui écrivent le même chemin de `deps/` sont tous
  refusés avant tout téléchargement. Avant, le premier téléchargement arrivé gagnait : la sortie native changeait d'un passage
  à l'autre, chez l'oracle comme chez closure.
- **Écriture d'un fichier**, tous types : la ligne de `closure.json` ne dépend plus de l'ordre d'arrivée, et un PURL ne peut
  plus s'y perdre.
- **Limite** : deux contenus pour un même chemin restent tranchés par l'ordre d'arrivée hors de `artifacts.lock.yaml`. Aucun
  cas n'est connu dans les corpus.
- **Constat C14** : le rangement natif ne garde que le nom final (`files/<nom>`). Deux `filename` `a/x.bin` et `b/x.bin`
  partagent donc un chemin : la façade refusait déjà ce verrou, valide pour Hermeto, et closure natif refuse maintenant aussi le
  cas du même contenu, qu'il admettait. À trancher par le propriétaire.

**Écarts avec l'oracle** : voulus et sans référence à égaler, puisque l'oracle n'a pas de sortie stable sur ces cas. Ni la
pièce R ni le banc des lecteurs ne changent. Le rejeu final 20 est sans KO.

Détail : [cadrage-c13.md](../../poc/benchmarks/remplacant-go/cadrage-c13.md) et
[verdicts-c13.md](../../poc/benchmarks/remplacant-go/verdicts-c13.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-05 (relevée à 22:01:26Z)* : les trois choix de session du chapitre C13 sont validés, ainsi que
l'absence de rejeu 21 (binaire inchangé). C14 ira dans un chapitre à part, non ouvert. Statut inchangé : **Proposé**.

## Additif du 2026-12-05 : chapitre C14

**Décisions du propriétaire** :
- « C14 (Recommandé) », en réponse à « Par quel chapitre du remplaçant closure continuer ? » (relevé à 22:15:29Z) ;
- « Tout sauf contrôle » pour les caractères admis sous `files/` (relevé à 22:50:35Z), après « un espace n'est pas un soucis,
  si ? ».

**Effet** :
- **Sous-dossiers** : un artefact par adresse de `artifacts.lock.yaml` est rangé sous `files/<filename>` avec ses
  sous-dossiers, comme Hermeto sous `deps/generic/`. Le nom et le PURL restent le nom final, comme chez Hermeto.
- **Refus avant téléchargement** : une même adresse donnée sous deux chemins (comme Hermeto), et un chemin qui est aussi le
  dossier d'un autre (Hermeto échoue à l'écriture ; la façade plantait, elle refuse maintenant).
- **Caractères** : sous `files/`, tout caractère sauf les caractères de contrôle ; les autres arbres gardent la liste de
  l'oracle. Hermeto admet aussi les caractères de contrôle.

**Écarts avec l'oracle**, voulus : l'oracle range sous le nom final et garde sa liste de caractères. Aucun des 61 noms des
43 verrous des corpus n'est touché : la pièce R et le banc des lecteurs ne changent pas. Le rejeu final 21 est sans KO.

Détail : [cadrage-c14.md](../../poc/benchmarks/remplacant-go/cadrage-c14.md) et
[verdicts-c14.md](../../poc/benchmarks/remplacant-go/verdicts-c14.md). Statut inchangé : **Proposé**.

*Validation du 2026-12-05 (relevée à 23:22:56Z)* : les choix de session du chapitre C14 sont validés (adresse partagée
refusée sur tous les paquets generic, vrai doublon admis en natif, caractère de contrôle refusé après téléchargement,
`closure read` sans le chemin). C14 est clos. Statut inchangé : **Proposé**.

## Additif du 2026-12-06 : chapitre C6 + C2, clé `lockfile` et annotation du backend

**Décisions du propriétaire** :
- « C6 + C2 (Recommandé) », en réponse à « Quel chapitre du remplaçant closure ouvrir maintenant ? » (relevé à 16:34:01Z) ;
- « SPDX + CycloneDX » pour le périmètre de C2 (relevé à 16:50:38Z).

**Effet** :
- **Clé `lockfile`** d'un paquet generic : suivie par le natif et la façade. Chemin relatif au dossier du paquet, en segments
  simples, qui doit y rester une fois les liens suivis (comme Hermeto), fichier régulier ; `null` vaut la valeur par défaut.
  Avant, le natif lisait `artifacts.lock.yaml` quelle que soit la clé (code 0 sur le mauvais verrou), et la façade refusait
  (code 8).
- **Annotation du backend** dans le `bom.json` de la façade : celle du backend d'origine (`pnpm`, `yarn`, `yarn-classic`,
  `generic` pour les maven d'`artifacts.lock.yaml`, `experimental:x-maven`…), une par backend, en SPDX et dans un bloc
  `annotations` du CycloneDX, sur le modèle de Hermeto (mesuré pour `npm`, `pnpm`, `generic`, `bundler` et
  `experimental:x-uv`, lu pour les autres noms). Avant, elle était tirée du type de PURL, en SPDX seulement.

**Écarts** : avec Hermeto, un chemin absolu est refusé (Hermeto le prend tel quel, même hors de la source), l'annotateur
CycloneDX est closure et non l'organisation de Hermeto, et is-number donné par npm et pnpm reste deux composants. Avec
l'oracle, qui ignore la clé, le natif la suit. Les octets natifs sont inchangés (mesuré). Le rejeu final 22 est sans KO.

Détail : [cadrage-c6-c2.md](../../poc/benchmarks/remplacant-go/cadrage-c6-c2.md) et
[verdicts-c6-c2.md](../../poc/benchmarks/remplacant-go/verdicts-c6-c2.md). Choix de session validés (ci-dessous). Statut inchangé :
**Proposé**.

*Validation du 2026-12-06 (relevée à 17:39:05Z)* : les choix de session du chapitre C6 + C2 sont validés (chemin absolu
refusé, segments simples, confinement au paquet, natif qui suit la clé, `null` par défaut et chaîne vide refusée, deux paquets
generic de même chemin admis au natif et refusés par la façade, annotateur CycloneDX closure, deux composants is-number gardés,
textes des refus partagés inchangés). C6 + C2 est clos. Statut inchangé : **Proposé**.

## Additif du 2026-12-06 : chapitre yarn 2+ workspaces

**Décisions du propriétaire** :
- « yarn 2+ workspaces (Recommandé) », en réponse à « Quel chapitre du remplaçant closure ouvrir maintenant ? » (relevé à
  17:48:10Z) ;
- « Suivre Hermeto (Recommandé) » pour la portée d'un espace de travail que l'option écarte, et « Oui, code-le (Recommandé) »
  (relevé à 19:35:07Z).

**Effet** :
- **Espaces de travail servis par la façade** : les portes « option `workspaces` » et « projet à espaces de travail » sont
  retirées. Sans option, `yarn install --immutable --mode skip-build` ; avec, `yarn workspaces focus <noms…>`, comme Hermeto.
- **Scripts** : la clé `scripts` est retirée de chaque `package.json` de la copie jetable avant yarn. Mesuré :
  `enableScripts: false` ne coupe pas les scripts des espaces de travail du projet.
- **Option** : noms en forme de nom de paquet, sans `-` ni `.` en tête (code 4) ; nom inconnu refusé avant téléchargement
  (code 5) ; `null` vaut l'absence ; liste vide refusée, au natif aussi (écart avec l'oracle).
- **Portée** : un espace de travail que l'option écarte et que seules des `devDependencies` atteignent reçoit `dev`, comme
  chez Hermeto ; sans option, rien ne change.

- **Porte `dependenciesMeta`** (après relecture du conseiller) : avec l'option, un paquet marqué `built: true` (verrou ou
  `package.json`) fait refuser le projet (code 8), car `workspaces focus` n'a pas de `--mode skip-build` et yarn lancerait ses
  scripts malgré `enableScripts: false` (mesuré). Le code `09085efe` et le rejeu 23 laissaient passer ce cas.

**Mesures** : façade égale à Hermeto 0.64.0 sur le scénario `yarn_e2e_workspace_focus` (changé sur quatre points), aux
`vcs_url` des paquets locaux près (écart antérieur) ; aucun canari ; construction hors réseau ; konflux-build-cli avec
l'option. Rejeu final 24 sans KO sur `147e8945` (binaire `4050f73d`). Verdicts :
`poc/benchmarks/remplacant-go/verdicts-yarn-workspaces.md`. Choix de session à valider. Statut inchangé : **Proposé**.

*Validation du 2026-12-06 (relevée à 20:53:09Z)* : les choix de session du chapitre yarn 2+ workspaces sont validés (retrait
des scripts de la copie, forme des noms, nom inconnu refusé avant téléchargement, `null` et liste vide, `yarnPath` refusé,
porte `dependenciesMeta` avec l'option, `package.json` illisible refusé, écart `vcs_url` et option ignorée sous yarn 1 hors
chapitre). Le chapitre est clos. Statut inchangé : **Proposé**.

## Additif du 2026-12-06T21:43:33Z : questions 2, 3 et 5 à 8 de l'état en vigueur

Réponses du propriétaire, relevées à 21:43:33Z. Le détail et les mots cités sont dans l'additif du même nom de
`poc/benchmarks/remplacant-go/etat-en-vigueur.md`.
- **Q5 et Q8** : tranchées comme elles s'appliquent (tous les formats et le repli `closure-1.0` ; refus sans empreinte forte,
  sauf complément relu).
- **Q7** (qui construit l'image) : laissée ouverte.
- **Q3** : l'outil écrit lui-même ses SBOM ; syft, cdxgen ou un autre outil peuvent servir à **vérifier** le résultat.
- **Q2 et Q6** : l'état proposé n'est pas confirmé. Le propriétaire veut « utiliser les vrais binaires d'origine », sans « me
  substitué au binaire d'origine », et sans faire exécuter de « script de fetch » par ces binaires. **La portée reste à
  préciser** (phase visée, sens de « script »). Aucune règle ni aucun code ne change d'ici là.

Statut inchangé : **Proposé**.

## Additif du 2026-12-06T22:23:02Z : vrais binaires d'origine, aussi au téléchargement

**Décisions du propriétaire** : « Aussi au téléchargement », en réponse à « Où veux-tu les vrais binaires ? ». Pour les
scripts : « hermeto applique dejà ce principe, tu peux regarder son travail ».

**Effet** : la règle « aucun gestionnaire de paquets exécuté » cède au-delà de yarn 2+. Le vrai binaire télécharge. Aucun code
d'un paquet ni du projet ne s'exécute pendant le téléchargement. closure garde ses portes avant le binaire, contrôle chaque
fichier contre le verrou et écrit le SBOM. Hermeto est le plancher, pas le plafond : il ne lance l'outil d'origine que pour
gomod, yarn 1, yarn 2+ et cargo. Cadrage général à sec, avec le tableau par type, les points durs et trois décisions ouvertes
(types sans binaire, registre de yarn 2+, forme de sortie) : `poc/benchmarks/remplacant-go/cadrage-binaires-origine.md`.
Aucun code ne change avant un chapitre cadré par type. Statut inchangé : **Proposé**.

*Décisions du 2026-12-06 (relevées à 22:32:42Z)* : gomod est le premier chapitre ; closure garde le téléchargement de
generic, rpm et deb ; yarn 2+ joindra le vrai registre, comme dans Hermeto (le chapitre validé sera rouvert). Statut
inchangé : **Proposé**.

*Chapitre gomod par le vrai go (cadrage `poc/benchmarks/remplacant-go/cadrage-gomod-binaire.md`)* : décisions du propriétaire,
relevées à 22:57:41Z et 23:13:02Z :
- `GOTOOLCHAIN=local`, sinon refus ;
- go décide de l'ensemble des modules ;
- fermeture en voie médiane : `.zip` et `.mod` contrôlés, `.info` à version contrôlée. Mesure à l'appui : `go mod download`
  échoue hors réseau sans `.info`.

Statut inchangé : **Proposé**.

*Chapitre gomod, décisions du 2026-12-07 (relevées à 08:10:11Z)*, après les mesures GM22 à GM29 du cadrage :
- **`--cache` avec un paquet gomod** : le cache sert les autres types, gomod passe par go, et le journal le dit ;
- **`SSL_CERT_FILE`** est transmis à go quand l'appelant l'a. C'est un écart nommé face à Hermeto, qui ne transmet rien ;
- **`GOSUMDB=off`** : go ne joint que le `GOPROXY`. Il refuse toujours un fichier contredit par `go.sum`, et closure refuse ce que
  `go.sum` ne couvre pas. Hermeto met `sum.golang.org`, qui est joint en direct, hors du mandataire, dès qu'une somme manque.
  *Correction du 2026-12-07 (GM36)* : « ne joint que le `GOPROXY` » est trop fort. Sous `GOSUMDB=off`, go ne consulte plus
  sum.golang.org, mais il suit les redirections du `GOPROXY` : proxy.golang.org renvoie les gros zips vers
  `storage.googleapis.com`, et une redirection d'un mandataire hors de son préfixe est suivie. Chaque fichier reste contrôlé
  contre `go.sum`.

Statut inchangé : **Proposé**.

*Chapitre gomod clos le 2026-12-07* (« Je valide », relevé à 09:59:56Z) : les choix de session sont validés, avec leurs
conséquences (`verdicts-gomod-binaire.md`, rejeu 26). Parmi eux :
- go est pris dans le `PATH` ;
- refus tout ou rien par paquet ;
- contrôle souple pour un paquet vendorisé ;
- 5 reprises ;
- télémétrie coupée ;
- redirections du `GOPROXY` suivies.

Statut inchangé : **Proposé**.

*Correction après la clôture (2026-12-07, `c9a832b2`, rejeu 27)* : jusqu'à ce commit, « télémétrie coupée » ne valait que pour
`go mod download`. L'appel à `go version`, qui sert au journal, héritait du dossier courant et de l'environnement de l'appelant :
- un `go.mod` à ligne `go` plus haute, ou un `GOTOOLCHAIN` de l'appelant, lui faisait chercher une autre chaîne ;
- il écrivait la télémétrie sous le `HOME` de l'appelant.

Il tourne désormais sous le même environnement que le téléchargement, dans un dossier jetable (`verdicts-gomod-binaire.md`, GM39
à GM41). Correction validée par le propriétaire (« Je valide », relevé 2026-12-07T11:03:45Z).

Statut inchangé : **Proposé**.

*Chapitre yarn 2+ par le vrai registre (2026-12-07, cadrage `poc/benchmarks/remplacant-go/cadrage-yarn-registre.md`, verdicts
`verdicts-yarn-registre.md`, rejeu 28)*. Décisions du propriétaire :
- **DY1 « Comme gomod »** : yarn télécharge dans le cœur et dans la façade. Fermeture en `deps/yarn/cache`, et `yarn-traefik`
  comparé à Hermeto ;
- **DY2 « Complément »** : un zip conditionnel sans somme entre si l'archive, contrôlée contre le complément, a le même
  contenu ;
- **autorité « Magasin système »** : `NODE_USE_SYSTEM_CA=1` et le `SSL_CERT_FILE` de l'appelant ;
- **choix réseau et de sortie validés** : registre fixé, `--cache` non lu pour yarn 2+, liste d'hôtes contournée par yarn,
  redirections suivies (écart nommé, comme GM36), 42 paquets sans fichier au SBOM ;
- **portes du cœur « Refuser »**.

Défaut du chapitre du 04/12 trouvé et corrigé : yarn lisait les réglages d'un dossier parent de la sortie (`yarnPath` exécuté
avant le refus, greffons chargés), et, quand la sortie est dans les sources, ceux que le projet y pose. Une première correction
par un nom fixe ne tenait pas (YP5, YP6). En vigueur depuis le rejeu 29 (`860dccba`) : `YARN_RC_FILENAME` tiré au hasard à
chaque lancement, `YARN_IGNORE_PATH`, `COREPACK_ENV_FILE=0` et `injectEnvironmentFiles` vide.

Chapitre validé par le propriétaire (« Je valide », relevé 2026-12-07T14:14:25Z). Statut inchangé : **Proposé**.

## Additif du 2026-12-08T11:30:59Z : chapitres npm par le vrai npm et mandataires (oubli de l'ADR réparé)

*Chapitre npm par le vrai npm (2026-12-07, cadrage `poc/benchmarks/remplacant-go/cadrage-npm-binaire.md`, verdicts
`verdicts-npm-binaire.md`, rejeux 30 et 31)*. Cet additif manquait à la clôture du chapitre ; il reprend les décisions telles
qu'elles sont relevées dans `etat-en-vigueur.md` :
- DN1 « npm ci par plateforme », DN2 « Remettre la forme » : le vrai npm 10 télécharge, closure contrôle chaque archive et la
  remet dans sa forme ;
- git « Archives locales », https « npm les télécharge » ; DN3 révisé « Sans, puis avec » (`--legacy-peer-deps` seulement
  après `ERESOLVE` ou `EUSAGE`) ; https sans `integrity` « Je confirme » (refus avant npm, sauf complément revu) ;
- identifiants du mandataire npm « Oui, il en faut » et « Les deux » (variables et fichier).

Chapitre validé par le propriétaire (« Je valide », relevé 2026-12-07T21:40:11Z). Statut inchangé : **Proposé**.

*Chapitre mandataires et identifiants (2026-12-08, cadrage `poc/benchmarks/remplacant-go/cadrage-mandataires-identifiants.md`,
verdicts `verdicts-mandataires.md`, rejeux 32 et 33)*. Il lève le refus des identifiants de l'additif du 2026-12-04T21:15:10Z.
Décisions du propriétaire :
- **Q1 « (a') Sur option »** (relevé 2026-12-07T21:54:39Z) : `closure fetch` lit les mandataires et leurs identifiants sous les
  noms de la façade, seulement avec `--hermeto-proxies` ou `--hermeto-config <fichier>` ;
- **Q2 « Sans marque (Reco.) »** (relevé 2026-12-08T08:52:20Z) : les SBOM propres de closure ne portent pas de marque de
  mandataire ; seul le `bom.json` façon Hermeto de la façade la porte.

**Effet** : les identifiants de tout type demandé sont honorés par un paquet commun à la façade et à `closure fetch` : gomod par
un `netrc` (`GOAUTH=netrc`), yarn 2+ par `npmAuthIdent` en base64, npm comme avant, pip, pnpm, bundler et cargo par l'en-tête
Basic du client de closure sous le préfixe du mandataire, jusqu'au chapitre « vrai binaire » de chacun. Ils ne sont jamais
journalisés, écrits ni passés en argument. Choix de session validés avec le chapitre : go non relancé et client de closure
arrêté après un 401 ou un 403 ; mêmes identifiants pour deux types sur un même hôte ; une URL de mandataire qui porte `@`
n'est jamais montrée (un premier masquage se contournait, mesuré et corrigé). Prix nommés : portée de go sur l'hôte et le port
du mandataire ; 810 (yarn) et 482 (npm) demandes refusées avec un mot de passe faux.

Chapitre validé par le propriétaire (« Je valide », relevé 2026-12-08T11:27:50Z). Statut inchangé : **Proposé**.

## Additif du 2026-12-08 : chapitre cargo par le vrai cargo

*Chapitre cargo (cadrage `poc/benchmarks/remplacant-go/cadrage-cargo-binaire.md`, verdicts `verdicts-cargo-binaire.md`,
rejeu 34)*. Décisions du propriétaire :
- **« cargo (Reco.) »** (relevé 2026-12-08T11:32:15Z) : cargo est le chapitre suivant ; ce n'est pas un type du service ;
- **D-C1 « cargo vendor (Reco.) »** (12:41:38Z) : `cargo vendor --locked --versioned-dirs --respect-source-config`, la commande
  de Hermeto, plutôt que `cargo fetch`, qui lance `rustc -vV` ;
- **D-C4 « Mesurer le vrai Nexus (Reco.) »** (12:41:38Z) : mesure sur un Nexus 3.94.0 de banc authentifié ;
- **D-C2 « Clones de closure (Reco.) »** et **D-C3 « Remettre la forme (Reco.) »** (12:45:27Z) : les dépendances git restent
  clonées par closure et lues par cargo en `file://` ; la sortie reste `deps/cargo/<n>-<v>.crate` ;
- **« Vrai cargo + porte »** (13:16:38Z) : sous mandataire, closure lit `config.json` avant cargo et refuse ce que cargo ferait
  échouer (identifiants refusés ou absents, `auth-required` manquant).

**Effet** : le vrai cargo télécharge, closure contrôle chaque `.crate` de son cache contre `Cargo.lock` ; cale rustup ou mise
refusée ; parents à `.cargo/config*` ou à `[workspace]` refusés ; rustc non lancé. Prix nommés : un mandataire cargo à
identifiants doit déclarer `auth-required` (Nexus : `requireAuthentication`), comme pour Hermeto (mesuré), et un dépôt sert
cargo avec identifiants ou sans ; `~/.cargo/config.toml` fait refuser.

Chapitre validé par le propriétaire (« Je valide », relevé 2026-12-10T15:49:34Z). Statut inchangé : **Proposé**.

## Additif du 2026-12-10 : chapitre pnpm par le vrai pnpm

*Chapitre pnpm (cadrage `poc/benchmarks/remplacant-go/cadrage-pnpm-binaire.md`, verdicts `verdicts-pnpm-binaire.md`,
rejeu 35)*. Hermeto ne lance pas pnpm : il télécharge lui-même. Décisions du propriétaire :
- **« pnpm »** (chapitre ouvert, 2026-12-10T15:50:33Z) ; pnpm n'est pas un type du service ;
- **D-P3 « Forme de pnpm (Reco.) »** (16:59:19Z), reconfirmée **« Garder forme pnpm »** (18:26:56Z) avec ses prix mesurés : le
  vrai pnpm télécharge et la fermeture devient son magasin, contrôlé par closure ;
- **D-P2 « pnpm de l'hôte »**, **D-P4 « Liste + retrait »**, **D-P5 « Refuser »**, **D-P6 « sha256 d'index.db »** (18:27:52Z) ;
- **SHA-256 d'archive « Accepter, nommé »** (19:16:47Z) ;
- **autorité TLS « Accepter, nommé »** (21:01:30Z) : pnpm prend `SSL_CERT_FILE` comme seules racines, écart avec Hermeto.

**Effet** : le magasin de pnpm 12 remplace les `.tgz` des paquets pnpm ; closure contrôle les fichiers (sha512 = nom) et les clés
de l'index (= `integrity` du verrou) ; `closure env` sert le magasin et le recontrôle. Prix nommés : archive contrôlée par pnpm
seul et non gardée (plus de SHA-256 d'archive au SBOM) ; `index.db` non reproductible ; par le chemin Konflux, un fichier
altéré à date remise est installé ; redirections suivies par pnpm ; entrées git et `tarball` distantes refusées ; un
`SSL_CERT_FILE` à une seule autorité fait échouer pnpm contre le registre public sans mandataire (Hermeto passe).

Chapitre validé par le propriétaire (« Je valide », relevé 2026-12-10T21:08:12Z). Statut inchangé : **Proposé**.

## Additif du 2026-12-11 : chapitre pip par le vrai pip

*Chapitre pip (cadrage `poc/benchmarks/remplacant-go/cadrage-pip-binaire.md`, verdicts `verdicts-pip-binaire.md`, rejeu 36,
recapture du vrai Nexus avec les roues et passage 36b des témoins)*. Hermeto ne lance pas pip : il télécharge lui-même.
Décisions du propriétaire :
- **« pip (Reco.) »** (chapitre ouvert, 2026-12-10T21:28:25Z) ; pip n'est pas un type du service ;
- **« (a) Partage (Reco.) »** (21:48:48Z) : le vrai pip télécharge les roues ; closure garde les sdists, que `pip download`
  ferait exécuter (backend de construction, mesuré), ainsi que leurs crates et les dépôts git ;
- **« Effacer (Reco.) »** (21:48:48Z) : les `.pyc` écrits par une mesure sous le Python de mise ont été effacés ;
- **« b : URL directe (Reco.) »** (22:23:12Z) : closure lit l'index comme avant, avec ses portes, puis donne à pip l'URL exacte
  et l'empreinte de chaque roue (`--no-index`, une roue par invocation) ; porte « `.whl` seulement » jugée sur l'URL.

**Effet** : pip 26, pris dans `CLOSURE_PYTHON` ou le `PATH` (cale de mise refusée), télécharge chaque roue dans un
environnement entier (configuration, `PIP_*` et `HTTPS_PROXY` de l'appelant écartés) ; closure recontrôle l'empreinte et écrit
le fichier sous `deps/pip` comme avant. Sous mandataire, les identifiants passent par un netrc 0600 ; après un échec de pip sous
identifiants, aucun autre lancement ne les porte. Face au vrai Nexus 3.94.0 de banc, les roues sont servies en
`200 application/zip`, avec ou sans identifiants, et la sortie est égale à la référence. Prix nommés : redirections suivies
par pip (identifiants portés vers un autre port du même hôte, pas vers un autre hôte) ; mandataire pip donné par une adresse
IP refusé pour les roues ; une invocation de pip par roue ; `SSL_CERT_FILE` ajouté aux racines du système, comme Hermeto ;
l'image de prefetch doit porter Python et pip 26 (Q7, ouverte). La façade passe par le même code, mais aucun banc ne l'a
lancée avec des roues.

Chapitre validé par le propriétaire (« Je valide », relevé 2026-12-11T09:31:31Z), choix de session compris. Statut
inchangé : **Proposé**.

Après la validation, la façade a été mesurée avec des roues (« Façade (Reco.) ») : `allow_binary: true` donne la même
fermeture que `closure fetch --wheels`, mais le filtre `binary` était ignoré pour pip et deux formes d'entrée étaient lues
autrement que par Hermeto (écarts antérieurs au chapitre). Décision **« Refuser (Reco.) »** (relevé 2026-12-11T09:59:55Z) : la
façade lit `allow_binary` comme Hermeto, admet `binary` seulement avec les trois `:all:`, refuse tout autre filtre (code 8),
toute forme invalide (code 4) et une demande où seuls certains paquets pip veulent des roues (code 8), avant tout
téléchargement. bundler lit `allow_binary` de même : `allow_binary: "true"`, accepté avant sans gemme binaire, est refusé
(code 8), et une forme invalide donne le code 4. Prix nommé : `binary: {}`, forme courante de Hermeto (74 roues), est
refusé ; la façade admet les trois `:all:` (même filtre que `allow_binary: true` chez Hermeto, PH7) ou `allow_binary`, que
Hermeto 0.64.0 déclare déprécié. Rejeu 37 (`55c64d32`, code 0) : prédictions tenues ; le témoin MT-403 bundler y a joué à
vide, et un contrôle de 20 passages par binaire montre ce mode avec le binaire d'avant la décision aussi
([verdicts-pip-binaire.md](../../poc/benchmarks/remplacant-go/verdicts-pip-binaire.md), « Rejeu 37 »). Réalisation
validée par le propriétaire (« Je valide », relevé 2026-12-11T11:53:43Z), choix de session et prix compris. Statut
inchangé : **Proposé**.

## Additif du 2026-12-11 : chapitre bundler par le vrai gem

*Chapitre bundler (cadrage `poc/benchmarks/remplacant-go/cadrage-bundler-binaire.md`, verdicts `verdicts-bundler-binaire.md`,
rejeu 38 sur `caa73a08`, captures d'un Nexus 3.94.0 de banc avec l'index rubygems)*. Hermeto ne lance ni `gem` ni `bundle` :
il télécharge lui-même et ne lance Ruby que pour lire `Gemfile.lock`. Décisions du propriétaire :
- **« bundler à sec (Reco.) »** (chapitre ouvert) et **« Nexus recréé (Reco.) »** (2026-12-11T13:08:57Z) ;
- **D-B1 « (a) gem fetch (Reco.) »** (13:58:25Z) : closure lit le verrou et passe `nom:version` au vrai `gem` ; `bundle` est
  écarté (il évalue le `Gemfile`, écrit dans les sources et change de version avant de lire le verrou) ;
- **« 1re seule puis groupes (Reco.) »** et **« Corriger dans ce rejeu (Reco.) »** (14:08:07Z) : garde des identifiants, et
  façade limitée aux gems `ruby` du verrou, comme Hermeto.

**Effet** : rubygems 3.6, pris dans `CLOSURE_GEM` et `CLOSURE_RUBY` ou le `PATH` (cale de mise refusée, `/etc/gemrc` refusé),
télécharge les gems par `gem fetch … --no-suggestions --config-file <gemrc>`, une invocation par plateforme, en série, dans
un environnement entier ; closure recontrôle les digests et écrit les fichiers sous `deps/gem` comme avant. Sous mandataire,
le gemrc (0600) porte la seule source et les identifiants échappés ; la première invocation porte une seule gem, et après un
échec aucune autre ne porte les identifiants (mot de passe faux : une demande). Rejeu 38 : 4 cas Ruby égaux à l'oracle,
façade et témoins sous mandataire comme prédit. Prix nommés : **recul** sur les redirections absolues (`gem` les suit vers
tout hôte https, sans identifiants ; closure garde le fichier au bon digest, alors que le client les refusait) ; 156 demandes
avec identifiants après un 403 de politique sur une spec en cours de groupe ; environ 10 s par invocation ; adresse
`downloads/` du verrou gardée dans `closure.json` alors que `gem` demande `gems/` ; l'image de prefetch doit porter ruby et
rubygems 3.6 (Q7, ouverte) ; identifiants mesurés sur le banc seul. Deux prédictions du rejeu 38 n'ont pas tenu : la durée
(10 min 23 s de plus, 4 prédites) et le témoin MT-403 du client, vide par construction ; porté sur un porteur pip de 15
sdists, il montre la garde du client après un 403 (4 refus, 7 demandes déjà en vol). Chapitre validé par le propriétaire (« Je valide »,
relevé 2026-12-11T15:59:35Z), prix et choix de session compris ; libellé des refus d'une invocation (`gem.go`:438) laissé
nommé. Statut inchangé : **Proposé**.

## Additif du 2026-12-11 : chapitre yarn 1 par le vrai yarn

*Chapitre yarn 1 (cadrage `poc/benchmarks/remplacant-go/cadrage-yarn1-binaire.md`, verdicts `verdicts-yarn1-binaire.md`,
rejeu 39 sur `1f3ef374`)*. Hermeto lance deux fois `yarn install` dans les sources mêmes, le second sans `--frozen-lockfile`,
et range le miroir sous `deps/yarn-classic` ; il ne recalcule aucun digest après yarn. Décisions du propriétaire :
- **« yarn 1 (Reco.) »** (chapitre ouvert, 2026-12-11T16:04:15Z) et **« corepack (Reco.) »** (17:09:48Z) : yarn 1.22.22 est
  pris dans le cache de corepack (`outils:yarn1`), signature et sha512 vérifiés par corepack ;
- **« closure clone (Reco.) »**, **« Refuser l'ancêtre (Reco.) »** et **« Forme actuelle (Reco.) »** (18:12:01Z).

**Effet** : le vrai yarn 1.22.22, lancé une fois par `node corepack.js yarn@1.22.22 install --frozen-lockfile --ignore-scripts
…` dans une copie jetable sans scripts, avec un environnement entier (`PATH` réduit à node, corepack sans réseau), télécharge
les entrées de registre et d'URL dans un miroir créé d'avance. closure clone les dépendances git et pose `git archive` du commit
dans ce miroir : yarn ne lance pas git. Avant yarn, tout refus arrête le paquet, dont un dossier ancêtre à `workspaces`. Après
yarn, chaque fichier du miroir est recontrôlé contre le verrou (tout ou rien), puis écrit dans la forme actuelle. Rejeu 39 :
trois scénarios yarn 1 égaux à l'oracle, témoins du contrôle après yarn conformes. Prix nommés : **recul possible**
sur les redirections (yarn les suit sans la porte de closure ; seule une redirection vers un hôte de la liste relue est
mesurée) ; tout ou rien par paquet ; node,
corepack et réseau exigés, `--cache` non lu ; sortie sous un monorepo à `workspaces` refusée ; dépendance git à `prepare`
réduite au dépôt brut ; l'image de prefetch doit porter un node qui fournit corepack (Node 24 au plus, sinon corepack
désigné par `CLOSURE_COREPACK`) et yarn 1.22.22 (Q7, ouverte). Correction jointe : le refus d'une invocation de `gem` nomme
ses gems. Chapitre validé par le propriétaire (« Je valide (Reco.) », relevé juste après la réponse :
2026-12-14T12:43:12Z), prix, recul possible et choix de session compris. Statut inchangé : **Proposé**.

## Additif du 2026-12-18 : chapitre Maven par le vrai mvn (validé)

*Chapitre Maven (cadrage `poc/benchmarks/remplacant-go/cadrage-maven-binaire.md`, verdicts `verdicts-maven-binaire.md`,
rejeu 40 sur `24ae02db`)*. Hermeto ne lance pas mvn pour `x-maven` : il télécharge lui-même les fichiers du verrou
`lockfile.json` et fabrique les `.pom` manquants sans les contrôler. Décisions du propriétaire :
- **« Maven à sec (Reco.) »** (chapitre ouvert, 2026-12-14T15:40:06Z) ;
- **« Outil d'origine »** et **« Mesurer (Reco.) »** (16:00:44Z) ;
- **« M-B' vrai mvn (Reco.) »** (16:18:53Z).

**Effet** : le vrai Maven 3.10, lancé une fois par paquet avec `maven-dependency-plugin` 3.11.0 épinglé (219 fichiers, liste
embarquée, copiés depuis `CLOSURE_MAVEN_PLUGINS` et contrôlés), télécharge les fichiers `https` du verrou et leurs `.pom`
dérivés. Il tourne sur un réacteur synthétique écrit par closure (exclusion `*:*`, `.mvn` vide), avec un miroir unique, un
dépôt local neuf, les sommes de confiance du verrou et du complément (`failIfMissing`), et un environnement entier
(`MAVEN_SKIP_RC`, `MAVEN_BASEDIR`, `HOME` neuf, `-Duser.home`). Avant mvn, tout refus arrête le paquet (coordonnées simples
et égales à l'adresse, SHA-256, un seul dépôt, chemin de sortie sans blanc ni virgule). Après mvn, chaque fichier est
recontrôlé (tout ou rien), puis écrit dans la forme actuelle. Rejeu 40 : `maven_e2e` égal à l'oracle (1008 fichiers,
complément donné aux deux côtés), Konflux Maven inchangé, banc du chapitre tenu ; mais `diff_fermetures` rend 41 cas égaux
sur 43 : l'hôte porte rubygems 4.0.18 depuis la mise à niveau de la distribution du 15/12 (Ubuntu 26.10), et tous les cas bundler s'arrêtent à la porte
« rubygems 3.6 seul » (même refus avec le binaire du rejeu 39). Rejeu 41 (sur `52e6134a`, avec la porte « rubygems 4.0
seul », additif suivant) : « 43 cas égaux sur 43 », lignes Maven égales au rejeu 40. Prix nommés : JDK, Maven et greffon dans
l'image de prefetch (Q7), greffon en confiance au premier usage ; fichiers servis par le greffon sous l'adresse du verrou ;
`SSL_CERT_FILE` non lu ; **recul possible, non mesuré**, sur les redirections suivies par Java ; durée : 51 s par mvn contre
18 s par l'ancien client de closure à l'essai du 14/12 (au rejeu 40, closure prend 23,4 s et l'oracle `fermer.py` 21,9 s, tous deux par le réseau). Deux défauts trouvés et corrigés avant le rejeu : `user.home`
(Java lisait `~/.m2/extensions.xml` de l'utilisateur) et chemin de sortie à blanc ou à virgule. Chapitre validé par le propriétaire (« Je valide (Reco.) », relevé juste après la réponse : 2026-12-18T14:54:12Z), prix et choix de session compris. Statut inchangé : **Proposé**.

## Additif du 2026-12-18 : bundler rouvert, rubygems 4.0 (validé)

*Réouverture du chapitre bundler (cadrage `poc/benchmarks/remplacant-go/cadrage-bundler-binaire.md`, sections du 18/12,
rejeu 41 sur `52e6134a`)*. Le 15/12, la mise à niveau de l'hôte en Ubuntu 26.10 a remplacé `ruby-rubygems` 3.6.7 par
4.0.18 ; la porte « rubygems 3.6 seul » validée le 11/12 refusait donc tous les cas bundler. Décisions du propriétaire :
- **« Mesurer rubygems 4.0 »** (relevé 2026-12-18T13:07:53Z) ;
- **« rubygems 4.0 seul (Reco.) »** (relevé 13:17:38Z).

**Mesures** : les bancs gem du chapitre rendent sur 4.0.18 les lignes de 3.6.7 (codes, fichiers, sha256, canaris,
demandes, aucune demande après un 403), durées mises à part. Le magasin TLS de gem, mesuré : sous closure, gem admet déjà
les racines du système par le dossier par défaut d'OpenSSL ; le `SSL_CERT_FILE` transmis s'y **ajoute**, il ne les
restreint pas (comme pour pip). **Effet** : la porte admet rubygems 4.0 seul (« measured: 4.0.18 ») ; le reste du chapitre
est inchangé. Rejeu 41 : « 43 cas égaux sur 43 », toutes les lignes bundler du rejeu 39 (dont l'installation de propshaft
par Bundler 2.5.22 sous rubygems 4.0.18), Maven égal au rejeu 40 ; durée 84 min 43 s, au-dessus de la fourchette prédite
(60 à 80 min), cause non mesurée. **Prix** : un hôte ou une image en rubygems 3.6 est désormais refusé ; l'image de
prefetch (Q7) doit porter rubygems 4.0 ; la porte n'est mesurée que sur 4.0.18 ; la phase 3 (vrai Nexus) n'est pas rejouée
sous rubygems 4.0. Réouverture validée par le propriétaire (« Je valide (Reco.) », relevé juste après la réponse : 2026-12-18T14:54:12Z). Statut inchangé : **Proposé**.

**Additif du 2026-12-18 (phase 3 de bundler sous rubygems 4.0)** : sur « Phase 3 bundler 4.0 (Reco.) », la phase 3 a été
rejouée face au vrai Nexus 3.94.0 sous rubygems 4.0.18 (`banc/nexus_gem.sh`, prédictions commitées avant). Le passage 1 a
été troublé par un échec DNS du conteneur Nexus : 4 invocations sur 183 en code 2, sans fichier. Le passage 2 tient les huit
prédictions : 183 gems au sha256 de l'oracle, dont 163 sur 163 au sha256 de `CHECKSUMS` (les 11 entrées de plateforme de
kamal et gemspec n'en ont pas), mêmes demandes et mêmes traces (rien lancé, rien joint hors
du frontal) qu'en 3.6.7. Le prix « phase 3 non rejouée sous rubygems 4.0 » est levé. Rien ne change dans l'outil. Statut
inchangé : **Proposé**.

## Additif du 2026-12-22 : uv, garder l'existant

*Chapitre uv (cadrage et mesures `poc/benchmarks/remplacant-go/cadrage-uv-binaire.md`)*. Décisions du propriétaire :
- **« Mesurer uv (Reco.) »** (relevé 2026-12-22T23:21:36Z) ;
- **« Garder l'existant »** (relevé 2026-12-22T23:28:32Z).

**Mesures** (uv 0.13.9, Python 3.13.12, projet `uv-docker`, prédictions commitées avant) : uv contrôle lui-même les
empreintes, mais ne laisse aucun fichier du verrou sur le disque (0 sur 474 empreintes), si bien que closure ne pourrait rien
recontrôler. Il ne tire qu'une roue par paquet, pour une plateforme et un Python (42 sur 431), n'a aucune commande de
téléchargement seul, et exécute le backend de construction du projet sous `--no-build` sans `--no-install-project`.
**Effet** : aucun changement de l'outil. Pour un `uv.lock`, closure télécharge les sdists et le vrai pip les roues ; mesuré ici
pour la première fois : 431 roues et 43 sdists, 474 empreintes sur 474. **Prix accepté** : un écart au principe « utiliser les
vrais binaires d'origine », car pour un `uv.lock` ce n'est pas uv qui télécharge. L'image de prefetch (Q7) n'a pas besoin d'uv.
La façade refuse toujours `x-uv`. Statut inchangé : **Proposé**.

## Additif du 2026-12-23 : essai d'image et binaire modernisé

*Essai d'image (cadrage `poc/benchmarks/remplacant-go/cadrage-image-prefetch.md`), puis modernisation
(`cadrage-modernisation.md`)*. Décisions du propriétaire : lancer l'essai d'image sur l'hôte, puis **« Moderniser closure »**.

**Mesures** (prédictions commitées avant) : une image sans base, construite sans réseau, avec closure, Go 1.27.3, node 22.22.2,
git et Python 3.13.12 du nixpkgs épinglé, a le même digest sur deux constructions. closure y donne, sans compte root, les mêmes fermetures que sur
l'hôte pour gomod et npm. Le binaire d'alors acceptait un serveur TLS qui ne signe qu'en SHA-1, à cause de la ligne `go 1.24` et quel que
soit le compilateur. **Effet** : `go.mod` passe à `go 1.27`, le binaire en vigueur est `8b5cb91b` (Go 1.27.3), et ce serveur est refusé. Rejeu 43
égal au rejeu 41, aux aléas connus près. **Prix** : un serveur interne limité à SHA-1 est désormais refusé ; Go 1.27 est exigé pour
compiler. **Non mesuré** : le cluster, le vrai Nexus avec ce binaire, les autres types dans une image. Q7 reste ouverte. Statut
inchangé : **Proposé**.

*Revue de l'ADR (2026-12-23T14:18:04Z)* : sur la demande du propriétaire, `poc/benchmarks/remplacant-go/revue-adr-0009.md` rejuge chaque témoin exigé, liste les
règles en vigueur et les passages périmés de cet ADR, et nomme les décisions qui restent. Le témoin P-Grype y est joué pour la première fois : les SBOM de
closure se lisent, mais ceux de deb et de rpm ne remontent **aucun avis**, à cause du nom écrit et de la distribution ; Hermeto, lui, en remonte avec `--distro`. Défaut de closure, non corrigé ;
gomod et npm ne sont pas touchés. Statut inchangé : **Proposé**.

*SBOM lisibles par les scanners (2026-12-23T16:02:14Z)*. Décision du propriétaire : **« Corriger d'abord les deux défauts »** (`cadrage-noms-sbom.md`). Les composants deb et rpm
perdent leur préfixe, le PURL deb porte la distribution de l'`InRelease` et le paquet source, le SBOM rpm propre porte le paquet source, la racine SPDX ne porte plus le nom
d'une dépendance. **Mesure**, face aux paquets installés lus par syft : 410 failles sur 410 en deb, 634 sur 634 en rpm avec `--distro`, contre 0 avant. La façade garde les PURL
de Hermeto et en montre 582. Rejeu 44 égal au 43, binaire `4d7f35bb`. **Prix** : pour rpm, celui qui scanne donne la distribution. **Rectifié le
2026-12-23T16:43:51Z** : closure refusait tout paquet de `trixie-security`, `-updates` et `-backports`, dont l'index n'existe qu'en `.xz` ; les verdicts deb de cet ADR ne valaient que
pour un verrou au seul dépôt principal. Corrigé sur « Oui corrige tout » (binaire `c32c4143`, en vigueur : rejeu 45 égal au 44). Mesuré à plusieurs dépôts : Debian 13 269 avis sur 269,
Debian 12 187 sur 187, Ubuntu 24.04 231 sur 231. Cinq choix de session validés par le propriétaire le 2026-12-23T18:22:01Z (« Valide »). Statut inchangé : **Proposé**.

*Q7 tranchée (réponse relevée le 2026-12-23T18:55:36Z)* : **« Sur l'hôte (Reco.) »**. L'image de closure se construit sur l'hôte, pour gomod et npm seulement, avec node et git d'un nixpkgs à jour
et épinglé à part, et Go amont vérifié. Prix accepté : aucune provenance signée ; une construction par la plateforme reste possible (`poc/benchmarks/remplacant-go/bilan-image-prefetch.md`,
sections 9 et 10). Les mentions « Q7 reste ouverte » plus haut sont closes. Statut inchangé : **Proposé**.

*Choix de session confirmés (réponse relevée le 2026-12-23T19:22:53Z)* : **« Confirmer et grouper (Reco.) »** : nom `closure`, `debs.lock.yaml`, dépendances conditionnelles de rpm en arêtes optionnelles. À faire
au prochain changement de l'outil, en un seul rejeu : liste SPDX 3.29.0, `PROVIDED_DEPENDENCY_OF` pour Maven `provided`, Go 1.27.5 (`verdicts-suite.md`, section 11). Statut inchangé : **Proposé**.

*Types jamais décidés (réponse relevée le 2026-12-23T19:36:18Z)* : **« Garder, hors service (Reco.) »**. closure garde le téléchargement de composer, NuGet, conan, meson, CMake, Gradle, poetry et Pipfile, écart nommé au
principe « vrais binaires ». Aucun n'entre en service sans son propre chapitre (`poc/benchmarks/remplacant-go/revue-adr-0009.md`, dernier additif). Statut inchangé : **Proposé**.
